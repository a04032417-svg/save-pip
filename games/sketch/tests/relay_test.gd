extends Node
## SS-F11a: SketchBridgePeer over a fake relay (random 20-120 ms delays, order kept per sender):
## handshake, targeting, order, large packets, the message budget, duplicates, unclean and clean
## departures, a closed room, and Godot's own SceneMultiplayer RPCs through it.

const FakeRelay := preload("res://tests/fake_relay.gd")

var failures := 0
var _t := {"now": 0.0}

func _ready() -> void:
	_run.call_deferred()

func _check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok:
		failures += 1

func _run() -> void:
	_handshake_and_targets()
	_large_packet_and_budget()
	_fast_frame_budget()
	_fragment_budget()
	_stress_and_cut_parts()
	_duplicates_and_damage()
	_departures()
	_closed_room()
	await _scene_multiplayer()
	await _auth_timeout()
	print("[RELAY] %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	get_tree().quit(0 if failures == 0 else 1)

func _peer(endpoint: SketchRelay, host: bool) -> SketchBridgePeer:
	var peer := SketchBridgePeer.new()
	peer.clock = func() -> float: return float(_t.now)
	peer.start(endpoint, host)
	return peer

## Advances fake time: deliver, then poll every peer.
func _step(hub, peers: Array, seconds: float, each_frame: Callable = Callable(), fps: float = 60.0) -> void:
	var frames := int(round(seconds * fps))
	for i in frames:
		_t.now = float(_t.now) + 1.0 / fps
		hub.tick(_t.now)
		if each_frame.is_valid():
			each_frame.call()
		for p: SketchBridgePeer in peers:
			p.poll()

func _drain(peer: SketchBridgePeer) -> Array:
	var got := []
	while peer.get_available_packet_count() > 0:
		var from := peer.get_packet_peer()
		var channel := peer.get_packet_channel()
		got.append([from, channel, peer.get_packet()])
	return got

func _room(count: int) -> Array:
	_t.now = 100.0
	var hub := FakeRelay.new()
	var peers := [_peer(hub.join("h0st"), true)]
	for i in count:
		peers.append(_peer(hub.join("guest-%d" % i), false))
	return [hub, peers]

func _handshake_and_targets() -> void:
	var room := _room(2)
	var hub = room[0]
	var peers: Array = room[1]
	var host: SketchBridgePeer = peers[0]
	var joined := []
	host.peer_connected.connect(func(id): joined.append(id))
	var g1: SketchBridgePeer = peers[1]
	var g2: SketchBridgePeer = peers[2]
	var g1_saw := []
	g1.peer_connected.connect(func(id): g1_saw.append(id))
	_check(g1.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTING, "a guest waits for the host's answer")
	_step(hub, peers, 0.5)
	var ids := [g1.get_unique_id(), g2.get_unique_id()]
	_check(g1.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED and g2.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED, "both guests connect within half a second")
	_check(joined.size() == 2 and joined.has(ids[0]) and joined.has(ids[1]), "the host sees both guests with the ids they gave themselves")
	_check(g1_saw == [1] and ids[0] > 1 and ids[0] != ids[1], "a guest sees the host as peer 1")
	# 30 numbered packets, mixed targets, in one burst: order kept, each guest gets only its own.
	for i in 30:
		var target: int = [0, ids[0], -ids[0]][i % 3]
		host.set_target_peer(target)
		host.transfer_channel = i % 2
		host.put_packet(PackedByteArray([i]))
	_step(hub, peers, 0.4)
	var a := _drain(g1)
	var b := _drain(g2)
	var a_numbers := a.map(func(p): return int(p[2][0]))
	var b_numbers := b.map(func(p): return int(p[2][0]))
	var want_a := range(30).filter(func(i): return i % 3 != 2)
	var want_b := range(30).filter(func(i): return i % 3 != 1)
	_check(a_numbers == want_a, "guest 1 gets broadcasts and its own packets, in order")
	_check(b_numbers == want_b, "guest 2 gets broadcasts and the all-but-guest-1 packets, in order")
	_check(a.all(func(p): return p[0] == 1) and int(a[1][1]) == 1, "packets come from peer 1 on the channel they were sent on")
	# Guest to host.
	g2.set_target_peer(1)
	g2.put_packet("hello".to_utf8_buffer())
	_step(hub, peers, 0.3)
	var at_host := _drain(host)
	_check(at_host.size() == 1 and at_host[0][0] == ids[1] and at_host[0][2].get_string_from_utf8() == "hello", "a guest's packet reaches the host from that guest's id")

func _large_packet_and_budget() -> void:
	var room := _room(1)
	var hub = room[0]
	var peers: Array = room[1]
	var host: SketchBridgePeer = peers[0]
	var guest: SketchBridgePeer = peers[1]
	_step(hub, peers, 0.5)
	var big := PackedByteArray()
	big.resize(100_000)
	for i in big.size():
		big[i] = (i * 31 + 7) % 256
	guest.set_target_peer(1)
	var bytes_before := guest.sent_bytes
	guest.put_packet(big)
	_step(hub, peers, 0.5)
	var got := _drain(host)
	_check(got.size() == 1 and got[0][2] == big, "a 100 KB packet arrives whole, in parts under the relay's message size")
	_check(guest.sent_bytes - bytes_before < big.size() / 2, "a repetitive multipart packet uses less than half its raw bytes on the relay")
	# A busy raid: the host sends 3 packets every frame at 60 fps for 4 s.
	var before := host.sent_messages
	var start := float(_t.now)
	_step(hub, peers, 4.0, func():
		for k in 3:
			host.set_target_peer(0)
			host.put_packet(PackedByteArray([k, 1, 2, 3])))
	var per_second := (host.sent_messages - before) / (float(_t.now) - start)
	_check(per_second <= SketchBridgePeer.FLUSH_HZ + 1.0, "at most %d relay messages a second however many packets (%.1f)" % [SketchBridgePeer.FLUSH_HZ, per_second])
	_check(_drain(guest).size() >= 3 * 230, "every packet of the busy stretch arrives")
	# Quiet: keepalives only, about one a second.
	before = host.sent_messages
	_step(hub, peers, 5.0)
	_check(host.sent_messages - before <= 6 and guest.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED, "a quiet room sends only keepalives and stays connected")

func _fast_frame_budget() -> void:
	var room := _room(3)
	var hub = room[0]
	var peers: Array = room[1]
	var before := PackedInt32Array()
	var duration := 10.0
	var packet := PackedByteArray([1, 2, 3, 4])
	for fps in [60.0, 95.0, 144.0]:
		_step(hub, peers, 0.5)
		before.clear()
		for peer: SketchBridgePeer in peers:
			before.append(peer.sent_messages)
		var frame := func():
			for peer: SketchBridgePeer in peers:
				peer.set_target_peer(0)
				peer.put_packet(packet)
				_drain(peer)
		_step(hub, peers, duration, frame, fps)
		for seat in peers.size():
			var calls: int = peers[seat].sent_messages - before[seat]
			_check(calls <= int(30 * duration) + 1, "seat %d at %d fps stays under 30 sends/s (%d calls)" % [seat, int(fps), calls])

func _fragment_budget() -> void:
	var room := _room(3)
	var hub = room[0]
	hub.enforce_budget = true
	var peers: Array = room[1]
	var host: SketchBridgePeer = peers[0]
	var rng := RandomNumberGenerator.new()
	rng.seed = 31415
	var edges: Array[PackedByteArray] = []
	for length in [SketchBridgePeer.CHUNK - SketchBridgePeer.FRAME_HEADER - 1, 100000]:
		var packet := PackedByteArray()
		packet.resize(length)
		for i in length:
			packet[i] = rng.randi_range(0, 255)
		edges.append(packet)
	var repeated := PackedByteArray()
	repeated.resize(SketchBridgePeer.CHUNK)
	edges.append(repeated)
	_step(hub, peers, 0.5)
	host.set_target_peer(0)
	for packet in edges:
		_check(host.put_packet(packet) == OK, "relay queues the complete packet")
	_step(hub, peers, 4.0)
	var endpoint = hub.players[0]
	_check(endpoint.refused == 0, "large reliable bursts stay within both SDK buckets")
	_check(endpoint.largest_raw > 0 and endpoint.largest_raw <= 65536, "raw frames fit the SDK envelope")
	_check(endpoint.largest_compressed > 0 and endpoint.largest_compressed <= 65536, "compressed frames fit the SDK envelope")
	for i in range(1, peers.size()):
		var got := _drain(peers[i])
		var delivered := got.size() == edges.size()
		for j in range(mini(got.size(), edges.size())):
			delivered = delivered and got[j][2] == edges[j]
		_check(delivered, "guest %d gets all queued packets in order" % i)

## Gemini on #57: a flood of packets keeps order and the message bound; a host cut off in the
## middle of a large packet leaves the guest with nothing half-read, and the guest gives up.
func _stress_and_cut_parts() -> void:
	var room := _room(1)
	var hub = room[0]
	var peers: Array = room[1]
	var host: SketchBridgePeer = peers[0]
	var guest: SketchBridgePeer = peers[1]
	_step(hub, peers, 0.5)
	var before := host.sent_messages
	var start := float(_t.now)
	var sent := [0]
	_step(hub, peers, 2.0, func():
		for k in 200:
			var packet := PackedByteArray()
			packet.resize(200)
			packet.encode_u32(0, sent[0])
			sent[0] += 1
			host.set_target_peer(0)
			host.put_packet(packet))
	_step(hub, peers, 0.5)
	var got := _drain(guest)
	var in_order: bool = got.size() == sent[0]
	for i in got.size():
		in_order = in_order and (got[i][2] as PackedByteArray).decode_u32(0) == i
	_check(in_order, "a flood of %d packets (40 KB a frame) arrives complete and in order" % sent[0])
	var seconds := float(_t.now) - start
	var bound: float = SketchBridgePeer.FLUSH_HZ * seconds + sent[0] * 211.0 / SketchBridgePeer.CHUNK + 2.0
	_check(host.sent_messages - before <= bound, "messages stay within 30 a second plus one per full batch (%d <= %d)" % [host.sent_messages - before, int(bound)])
	var big := PackedByteArray()
	big.resize(100_000)
	host.set_target_peer(0)
	host.put_packet(big) # two full parts go at once; the last waits for the host's next poll
	# The first two parts arrive, then the host's tab vanishes before its next frame.
	_t.now = float(_t.now) + 0.2
	hub.tick(_t.now)
	hub.cut("h0st")
	_step(hub, [guest], 0.5)
	_check(guest.get_available_packet_count() == 0, "a packet cut off half-way is never handed to the game")
	_step(hub, [guest], SketchBridgePeer.SILENCE)
	_check(guest.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED and guest._parts.is_empty() and guest.end_reason == "The host disconnected.", "and the guest gives up on the silent host with nothing half-read kept")

func _duplicates_and_damage() -> void:
	var room := _room(1)
	var hub = room[0]
	var peers: Array = room[1]
	var host: SketchBridgePeer = peers[0]
	var guest: SketchBridgePeer = peers[1]
	_step(hub, peers, 0.5)
	host.set_target_peer(0)
	host.put_packet(PackedByteArray([9]))
	_step(hub, peers, 0.3)
	_drain(guest)
	var frame := StreamPeerBuffer.new()
	for f in [[0, 0, 0, 0, 1]]:
		frame.put_32(f[0]); frame.put_u8(f[1]); frame.put_u8(f[2]); frame.put_u8(f[3]); frame.put_u32(f[4]); frame.put_u8(42)
	var endpoint = hub.players[1]
	endpoint.message.emit("h0st", "p", {"s": 1, "b": Marshalls.raw_to_base64(frame.data_array)})
	_check(guest.get_available_packet_count() == 0, "a batch number seen before is a duplicate and is dropped")
	var damaged := StreamPeerBuffer.new()
	damaged.put_32(0); damaged.put_u8(0); damaged.put_u8(0); damaged.put_u8(0); damaged.put_u32(5000); damaged.put_u8(1)
	endpoint.message.emit("h0st", "p", {"s": 99, "b": Marshalls.raw_to_base64(damaged.data_array)})
	_check(guest.get_available_packet_count() == 0, "a frame longer than its batch is not read")
	endpoint.message.emit("stranger", "p", {"s": 100, "b": Marshalls.raw_to_base64(frame.data_array)})
	_check(guest.get_available_packet_count() == 0, "a guest ignores anyone but its host")
	endpoint.message.emit("h0st", "p", {"s": 100, "b": false})
	_check(guest.get_available_packet_count() == 0, "a non-string batch body is rejected")
	endpoint.message.emit("h0st", "p", {"s": 100, "b": Marshalls.raw_to_base64(frame.data_array)})
	_check(_drain(guest).size() == 1, "a rejected body leaves valid retry sequencing intact")
	# Parts that never end: the host drops that guest instead of growing a packet without limit.
	var gone := []
	host.peer_disconnected.connect(func(id): gone.append(id))
	var guest_relay = hub.players[1]
	var chunk := PackedByteArray()
	chunk.resize(SketchBridgePeer.CHUNK)
	var endless := StreamPeerBuffer.new()
	endless.put_32(1); endless.put_u8(0); endless.put_u8(0); endless.put_u8(SketchBridgePeer.PART_MORE)
	endless.put_u32(chunk.size()); endless.put_data(chunk)
	var batch := Marshalls.raw_to_base64(endless.data_array)
	var host_endpoint = hub.players[0]
	for i in SketchBridgePeer.MAX_PACKET / SketchBridgePeer.CHUNK + 2:
		host_endpoint.message.emit(guest_relay.id, "p", {"s": 1000 + i, "b": batch})
	_check(gone == [guest.get_unique_id()] and host.guest_ids().is_empty(), "a guest whose packet parts never end is dropped (no unbounded memory)")

func _departures() -> void:
	var room := _room(2)
	var hub = room[0]
	var peers: Array = room[1]
	var host: SketchBridgePeer = peers[0]
	var g1: SketchBridgePeer = peers[1]
	var g2: SketchBridgePeer = peers[2]
	_step(hub, peers, 0.5)
	var gone := []
	host.peer_disconnected.connect(func(id): gone.append(id))
	var cut_at := float(_t.now)
	hub.cut("guest-1")
	var waited := 0.0
	while gone.is_empty() and waited < 12.0:
		_step(hub, peers, 0.25)
		waited += 0.25
	_check(gone == [g2.get_unique_id()] and float(_t.now) - cut_at <= 10.0, "a vanished guest (no player_left) is timed out in %.1f s, within 10" % (float(_t.now) - cut_at))
	_check(g1.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED, "the other guest plays on")
	var g1_lost := []
	g1.peer_disconnected.connect(func(id): g1_lost.append(id))
	host.close()
	_step(hub, [g1], 0.5)
	_check(g1.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED and g1_lost == [1], "when the host leaves, the guest loses peer 1")
	_check(g1.end_reason == "The host disconnected.", "and is told the host disconnected")
	_check(hub.players[0].left and hub.players[1].left, "both left the relay room")

func _closed_room() -> void:
	var room := _room(0)
	var hub = room[0]
	var peers: Array = room[1]
	var host: SketchBridgePeer = peers[0]
	host.refuse_new_connections = true
	var late := _peer(hub.join("late"), false)
	peers.append(late)
	_step(hub, peers, 0.6)
	_check(late.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED and late.end_reason == "The room is full.", "a room closed to new players turns a guest away with a reason")
	var lonely := _room(0)
	var nobody := _peer(lonely[0].join("guest-x"), false)
	lonely[0].host = "missing-host"
	_step(lonely[0], [nobody], SketchBridgePeer.SILENCE + 0.5)
	_check(nobody.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED, "a guest whose host never answers gives up")

## Two SceneMultiplayer instances in one tree, one per subtree: Godot's real RPC path.
func _scene_multiplayer() -> void:
	_t.now = 0.0
	var hub := FakeRelay.new()
	var a := Node.new()
	a.name = "A"
	var b := Node.new()
	b.name = "B"
	add_child(a)
	add_child(b)
	for side: Node in [a, b]:
		var echo := Node.new()
		echo.name = "Echo"
		echo.set_script(preload("res://tests/relay_echo.gd"))
		side.add_child(echo)
	var host_api := SceneMultiplayer.new()
	var guest_api := SceneMultiplayer.new()
	get_tree().set_multiplayer(host_api, a.get_path())
	get_tree().set_multiplayer(guest_api, b.get_path())
	var host := SketchBridgePeer.new()
	var guest := SketchBridgePeer.new()
	host.start(hub.join("h0st"), true)
	guest.start(hub.join("g"), false)
	host_api.multiplayer_peer = host
	guest_api.multiplayer_peer = guest
	var connected := [false]
	guest_api.connected_to_server.connect(func(): connected[0] = true)
	var start := Time.get_ticks_msec()
	while not connected[0] and Time.get_ticks_msec() - start < 5000:
		hub.tick(Time.get_ticks_msec() / 1000.0)
		await get_tree().process_frame
	_check(connected[0], "SceneMultiplayer reports connected_to_server through the relay")
	var guest_echo := b.get_node("Echo")
	var host_echo := a.get_node("Echo")
	guest_echo.shout.rpc_id(1, "ahoy")
	start = Time.get_ticks_msec()
	while guest_echo.heard.is_empty() and Time.get_ticks_msec() - start < 5000:
		hub.tick(Time.get_ticks_msec() / 1000.0)
		await get_tree().process_frame
	_check(host_echo.heard == ["ahoy"], "a guest's RPC runs on the host")
	_check(guest_echo.heard == ["ahoy!"], "and the host's answer RPC runs on the guest")
	var lost := [false]
	guest_api.server_disconnected.connect(func(): lost[0] = true)
	host_api.multiplayer_peer.close()
	start = Time.get_ticks_msec()
	while not lost[0] and Time.get_ticks_msec() - start < 5000:
		hub.tick(Time.get_ticks_msec() / 1000.0)
		await get_tree().process_frame
	_check(lost[0], "the guest's SceneMultiplayer reports server_disconnected when the host closes")
	guest_api.multiplayer_peer = null
	host_api.multiplayer_peer = null
	get_tree().set_multiplayer(null, a.get_path())
	get_tree().set_multiplayer(null, b.get_path())

## A guest that never finishes authenticating: the host times it out once, for that guest only.
## (Disconnecting during SceneMultiplayer's walk of its pending peers used to corrupt that walk.)
func _auth_timeout() -> void:
	var hub := FakeRelay.new()
	var a := Node.new()
	a.name = "AuthA"
	var b := Node.new()
	b.name = "AuthB"
	add_child(a)
	add_child(b)
	var host_api := SceneMultiplayer.new()
	var guest_api := SceneMultiplayer.new()
	get_tree().set_multiplayer(host_api, a.get_path())
	get_tree().set_multiplayer(guest_api, b.get_path())
	host_api.auth_callback = func(_id: int, _data: PackedByteArray) -> void: pass
	host_api.auth_timeout = 0.6
	guest_api.auth_callback = func(_id: int, _data: PackedByteArray) -> void: pass # never completes
	guest_api.auth_timeout = 30.0
	var failed: Array = []
	host_api.peer_authentication_failed.connect(func(id: int) -> void: failed.append(id))
	var host := SketchBridgePeer.new()
	var guest := SketchBridgePeer.new()
	host.start(hub.join("h0st"), true)
	guest.start(hub.join("slow"), false)
	host_api.multiplayer_peer = host
	guest_api.multiplayer_peer = guest
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < 2500:
		hub.tick(Time.get_ticks_msec() / 1000.0)
		await get_tree().process_frame
	_check(failed == [guest.get_unique_id()], "an unfinished authentication fails once, for that guest only (%s)" % [failed])
	guest_api.multiplayer_peer = null
	host_api.multiplayer_peer = null
	get_tree().set_multiplayer(null, a.get_path())
	get_tree().set_multiplayer(null, b.get_path())
