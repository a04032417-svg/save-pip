class_name SketchBridgePeer
extends MultiplayerPeerExtension
## SS-F11a (owner #4, #5): Godot's high-level multiplayer over a room relay (SketchRelay).
## The game's RPCs and synchronizers stay as they are; only the transport changes, like ENet.
##
## - The relay's host is Godot peer 1. A guest's Godot id comes from its relay id, so both sides
##   agree on it without a round trip. Guests talk to the host only; the host relays between
##   guests (server relay, as with ENet).
## - A guest says "hi" until the host answers "ok" (or "no" for a full or closed room).
## - Packets are batched: at most FLUSH_HZ relay messages per second per player, each one
##   message "p" = {s: batch number, b: base64 frames}. A frame is
##   [target i32][channel u8][mode u8][part u8][length u32][bytes]. The host sends one batch to
##   every guest; a guest keeps only the frames meant for it. A packet over CHUNK bytes is sent
##   in parts, which the relay's ordering puts back together.
## - The relay is reliable and ordered, so nothing is resent (Gemini on #55). A batch number at
##   or below the last one seen is a duplicate and is dropped.
## - Silence: every player sends at least every KEEPALIVE seconds; a player not heard from for
##   SILENCE seconds is gone, even when the relay never says so (an unclean disconnect).

const FLUSH_HZ := 30.0
const FLUSH_INTERVAL := 1.0 / FLUSH_HZ
const KEEPALIVE := 1.0
const SILENCE := 8.0
const HELLO_EVERY := 1.0
const CHUNK := 36000 # raw bytes per batch: about 48 KB of base64, under the relay's 64 KB message
const PART_WHOLE := 0
const PART_MORE := 1
const FRAME_HEADER := 11
const MAX_BATCH_BYTES := CHUNK + FRAME_HEADER
# Leave headroom for the SDK envelope and control traffic.
const SEND_BURST := 28.0
const SEND_REFILL := 50.0
const BYTE_BURST := 65000.0
const BYTE_REFILL := 65536.0
## A packet still arriving in parts may not grow past this (Gemini on #57): a peer sending parts that
## never end is dropped instead of filling memory. The game's largest packet is far smaller.
const MAX_PACKET := 1 << 22

## Seconds; tests replace it to drive time.
var clock: Callable = func() -> float: return Time.get_ticks_msec() / 1000.0
## Relay messages and payload bytes sent, for the CI budget (30 messages/s, 24 KB/s per peer).
## The rate cap holds while a player sends under CHUNK bytes per 1/FLUSH_HZ s; above that each full
## batch goes at once (a relay message must stay under 64 KB), so the count is at most
## FLUSH_HZ per second plus one per CHUNK bytes.
var sent_messages := 0
var sent_bytes := 0
## Game packets in and out, for the same budget report.
var packets_out := 0
var packets_in := 0
## Why the room ended, for the lobby message ("" while it is open).
var end_reason := ""

var relay: SketchRelay
var _host := false
var _status := MultiplayerPeer.CONNECTION_DISCONNECTED
var _id := 0
var _peers := {} # Godot id -> relay id (the host's guests, or {1: host} on a guest)
var _godot_ids := {} # relay id -> Godot id
var _heard := {} # Godot id -> clock() of the last message
var _last_batch := {} # relay id -> last batch number
var _parts := {} # Godot id -> bytes of a packet still arriving in parts
var _inbox: Array = [] # [from, channel, mode, bytes]
var _out := StreamPeerBuffer.new()
var _pending: Array[Dictionary] = []
var _pending_bytes := 0
var _send_credit := SEND_BURST
var _byte_credit := BYTE_BURST
var _budget_at := 0.0
var _batch := 0
var _next_flush_at := -INF
var _sent_at := -INF
var _hello_at := -INF
var _started_at := 0.0
var _target := 0
var _channel := 0
var _mode := MultiplayerPeer.TRANSFER_MODE_RELIABLE
var _refusing := false
var _dropped: Array[int] = [] # peers this side disconnected, announced on the next poll

## Both sides derive a guest's id from its relay id, so no round trip is needed. Two guests of one
## room sharing an id (odds about 1 in 700 million for a full room) are not merged: the host turns
## the second one away with "The room is full." (Gemini on #57).
static func peer_id_for(relay_id: String) -> int:
	var value := relay_id.hash() & 0x7FFFFFFF
	return value if value > 1 else value + 2

## The relay must already be in a room. host: whether the relay made this player its host.
func start(room: SketchRelay, host: bool) -> void:
	relay = room
	_host = host
	_started_at = clock.call()
	_budget_at = _started_at
	relay.message.connect(_on_message)
	relay.player_left.connect(_on_player_left)
	relay.host_changed.connect(_on_host_changed)
	relay.room_left.connect(_on_room_left)
	if host:
		_id = 1
		_status = MultiplayerPeer.CONNECTION_CONNECTED
	else:
		_id = peer_id_for(relay.my_id())
		_status = MultiplayerPeer.CONNECTION_CONNECTING
		_peers[1] = relay.host_id()
		_godot_ids[relay.host_id()] = 1

func guest_ids() -> Array:
	return _peers.keys() if _host else []

# --- MultiplayerPeer ---

func _get_unique_id() -> int:
	return _id

func _is_server() -> bool:
	return _host

func _is_server_relay_supported() -> bool:
	return true

func _get_connection_status() -> MultiplayerPeer.ConnectionStatus:
	return _status

func _get_max_packet_size() -> int:
	return 1 << 24

func _set_target_peer(peer: int) -> void:
	_target = peer

func _set_transfer_channel(channel: int) -> void:
	_channel = channel

func _get_transfer_channel() -> int:
	return _channel

func _set_transfer_mode(mode: MultiplayerPeer.TransferMode) -> void:
	_mode = mode

func _get_transfer_mode() -> MultiplayerPeer.TransferMode:
	return _mode

func _set_refuse_new_connections(enable: bool) -> void:
	_refusing = enable

func _is_refusing_new_connections() -> bool:
	return _refusing

func _get_available_packet_count() -> int:
	return _inbox.size()

# Godot asks for the sender, channel and mode of the next packet before taking it.
func _get_packet_peer() -> int:
	return int(_inbox[0][0]) if not _inbox.is_empty() else 0

func _get_packet_channel() -> int:
	return int(_inbox[0][1]) if not _inbox.is_empty() else 0

func _get_packet_mode() -> MultiplayerPeer.TransferMode:
	var mode := int(_inbox[0][2]) if not _inbox.is_empty() else int(MultiplayerPeer.TRANSFER_MODE_RELIABLE)
	return mode as MultiplayerPeer.TransferMode

func _get_packet_script() -> PackedByteArray:
	return _inbox.pop_front()[3] if not _inbox.is_empty() else PackedByteArray()

func _put_packet_script(buffer: PackedByteArray) -> Error:
	if _status != MultiplayerPeer.CONNECTION_CONNECTED:
		return ERR_UNCONFIGURED
	# Reject new work before accepting any of it if the waiting queue is full.
	if _pending_bytes + (_out.get_size() + buffer.size()) * 2 > MAX_PACKET * 3:
		return ERR_OUT_OF_MEMORY
	packets_out += 1
	var target := _target if _host else 1
	# One part per CHUNK bytes (at least one, for an empty packet): a bounded loop (Gemini on #57).
	var parts := maxi(1, ceili(buffer.size() / float(CHUNK)))
	for part in parts:
		var offset := part * CHUNK
		var length := mini(CHUNK, buffer.size() - offset)
		if _out.get_size() + FRAME_HEADER + length > MAX_BATCH_BYTES:
			_flush()
		_out.put_32(target)
		_out.put_u8(_channel)
		_out.put_u8(_mode)
		_out.put_u8(PART_WHOLE if part == parts - 1 else PART_MORE)
		_out.put_u32(length)
		_out.put_data(buffer.slice(offset, offset + length))
		# A full batch goes at once, whatever the rate: one relay message must stay under 64 KB.
		if _out.get_size() >= CHUNK:
			_flush()
	return OK

func _poll() -> void:
	while not _dropped.is_empty():
		peer_disconnected.emit(_dropped.pop_front())
	if relay == null or _status == MultiplayerPeer.CONNECTION_DISCONNECTED:
		return
	var now: float = clock.call()
	if _status == MultiplayerPeer.CONNECTION_CONNECTING:
		if now - _started_at > SILENCE:
			_end("Could not reach the room's host.")
		elif now - _hello_at >= HELLO_EVERY:
			_hello_at = now
			_send("hi", {}, SketchRelay.HOST)
		return
	_drain_pending(now)
	if _out.get_size() > 0 and now >= _next_flush_at:
		_flush(true)
	elif now - _sent_at >= KEEPALIVE:
		_send("k", {}, SketchRelay.OTHERS if _host else SketchRelay.HOST)
	for id: int in _heard.keys():
		if now - float(_heard[id]) > SILENCE:
			if _host:
				_drop(id)
			else:
				_end("The host disconnected.")
				return

func _close() -> void:
	if relay == null:
		return
	if _status != MultiplayerPeer.CONNECTION_DISCONNECTED:
		_flush()
		_send("bye", {}, SketchRelay.OTHERS if _host else SketchRelay.HOST)
	_status = MultiplayerPeer.CONNECTION_DISCONNECTED
	_release()

func _disconnect_peer(peer: int, _force: bool) -> void:
	if not _host:
		if peer == 1:
			_close()
		return
	if _peers.has(peer):
		_send("bye", {}, str(_peers[peer]))
		# Told on the next poll, like ENet: SceneMultiplayer calls this while walking its pending
		# peers, and an immediate peer_disconnected would change that list under its loop (it showed
		# up as authentication failures for peers 0, 2 and garbage ids).
		_drop(peer, false)
		_dropped.append(peer)

# --- relay side ---

func _flush(paced: bool = false) -> void:
	if _out.get_size() == 0:
		return
	_batch += 1
	var raw := _out.data_array
	var compressed := raw.compress(FileAccess.COMPRESSION_DEFLATE)
	var data := {"s": _batch}
	if not compressed.is_empty() and compressed.size() + 4 < raw.size():
		data["z"] = Marshalls.raw_to_base64(compressed)
	else:
		data["b"] = Marshalls.raw_to_base64(raw)
	_out.clear()
	var now: float = clock.call()
	if not _host or not _peers.is_empty():
		var charge := JSON.stringify(data).to_utf8_buffer().size() + 64
		_pending.append({"data": data, "charge": charge})
		_pending_bytes += charge
		_drain_pending(now)
	# Carry frame-rounding delay into the next interval without banking idle time.
	if paced and now - _next_flush_at < FLUSH_INTERVAL:
		_next_flush_at += FLUSH_INTERVAL
	else:
		_next_flush_at = now + FLUSH_INTERVAL

func _drain_pending(now: float) -> void:
	var elapsed := maxf(now - _budget_at, 0.0)
	_budget_at = now
	_send_credit = minf(SEND_BURST, _send_credit + elapsed * SEND_REFILL)
	_byte_credit = minf(BYTE_BURST, _byte_credit + elapsed * BYTE_REFILL)
	while not _pending.is_empty():
		var next := _pending[0]
		var charge: int = next["charge"]
		if _send_credit < 1.0 or _byte_credit < charge:
			return
		_pending.pop_front()
		_pending_bytes -= charge
		_send_credit -= 1.0
		_byte_credit -= charge
		_send("p", next["data"], SketchRelay.OTHERS if _host else SketchRelay.HOST)

func _send(type: String, data: Dictionary, to: String) -> void:
	if _host and to == SketchRelay.OTHERS and _peers.is_empty():
		return
	relay.send(type, data, to)
	sent_messages += 1
	# The JSON the relay carries (Gemini on #57: measured, not estimated).
	sent_bytes += type.length() + JSON.stringify(data).length()
	_sent_at = clock.call()

func _on_message(from: String, type: String, data: Dictionary) -> void:
	if _status == MultiplayerPeer.CONNECTION_DISCONNECTED or from == relay.my_id():
		return
	if _host:
		_host_message(from, type, data)
	elif from == str(_peers.get(1, "")):
		_guest_message(type, data)

func _host_message(from: String, type: String, data: Dictionary) -> void:
	var id := int(_godot_ids.get(from, 0))
	if type == "hi":
		if id == 0:
			id = peer_id_for(from)
			if _refusing or _peers.has(id):
				relay.send("no", {}, from) # closed to new players, or (vanishingly rare) a clashing id
				return
			_peers[id] = from
			_godot_ids[from] = id
			_heard[id] = clock.call()
			peer_connected.emit(id)
		relay.send("ok", {}, from)
		return
	if id == 0:
		return
	_heard[id] = clock.call()
	if type == "p":
		_read_batch(from, id, data)
	elif type == "bye":
		_drop(id)

func _guest_message(type: String, data: Dictionary) -> void:
	_heard[1] = clock.call()
	match type:
		"ok":
			if _status == MultiplayerPeer.CONNECTION_CONNECTING:
				_status = MultiplayerPeer.CONNECTION_CONNECTED
				peer_connected.emit(1)
		"no":
			_end("The room is full.")
		"bye":
			_end("The host disconnected.")
		"p":
			if _status == MultiplayerPeer.CONNECTION_CONNECTED:
				_read_batch(str(_peers[1]), 1, data)

func _read_batch(from: String, sender: int, data: Dictionary) -> void:
	var number := int(data.get("s", 0))
	if number <= int(_last_batch.get(from, 0)):
		return # a duplicate after the relay reconnected
	var packed := data.has("z")
	var encoded: Variant = data.get("z" if packed else "b")
	if not encoded is String or encoded.length() > ceili(MAX_BATCH_BYTES / 3.0) * 4:
		return
	var bytes := Marshalls.base64_to_raw(encoded)
	if packed:
		bytes = bytes.decompress_dynamic(MAX_BATCH_BYTES, FileAccess.COMPRESSION_DEFLATE)
	if bytes.is_empty() or bytes.size() > MAX_BATCH_BYTES:
		return
	_last_batch[from] = number
	var stream := StreamPeerBuffer.new()
	stream.data_array = bytes
	while stream.get_available_bytes() >= FRAME_HEADER:
		var target := stream.get_32()
		var channel := stream.get_u8()
		var mode := stream.get_u8()
		var part := stream.get_u8()
		var length := stream.get_u32()
		if length > stream.get_available_bytes():
			return # a damaged batch: never read past its end
		var payload: PackedByteArray = stream.get_data(length)[1]
		if not _host and not _for_me(target):
			continue
		var whole: PackedByteArray = _parts.get(sender, PackedByteArray()) + payload
		if whole.size() > MAX_PACKET:
			_parts.erase(sender)
			if _host:
				relay.send("bye", {}, from)
				_drop(sender)
			else:
				_end("The host disconnected.")
			return
		if part == PART_MORE:
			_parts[sender] = whole
			continue
		_parts.erase(sender)
		packets_in += 1
		_inbox.append([sender, channel, mode, whole])

func _for_me(target: int) -> bool:
	return target == 0 or target == _id or (target < 0 and -target != _id)

func _on_player_left(player: String) -> void:
	if _host and _godot_ids.has(player):
		_drop(int(_godot_ids[player]))
	elif not _host and player == str(_peers.get(1, "")):
		_end("The host disconnected.")

func _on_host_changed(player: String) -> void:
	# No host migration (F11 plan): the raid lives on the host, so a new host ends the room.
	if not _host and player != str(_peers.get(1, "")):
		_end("The host disconnected.")
	elif _host and player != relay.my_id():
		_end("The room moved to another player.")

func _on_room_left() -> void:
	_end("Left the room.")

func _drop(id: int, tell := true) -> void:
	var from := str(_peers.get(id, ""))
	_peers.erase(id)
	_godot_ids.erase(from)
	_heard.erase(id)
	_parts.erase(id)
	_last_batch.erase(from)
	if tell:
		peer_disconnected.emit(id)

func _end(reason: String) -> void:
	if _status == MultiplayerPeer.CONNECTION_DISCONNECTED:
		return
	end_reason = reason
	var was_connected := _status == MultiplayerPeer.CONNECTION_CONNECTED
	_status = MultiplayerPeer.CONNECTION_DISCONNECTED
	if _host:
		for id: int in _peers.keys():
			_drop(id)
	elif was_connected:
		peer_disconnected.emit(1)
	_release()

func _release() -> void:
	if relay == null:
		return
	relay.message.disconnect(_on_message)
	relay.player_left.disconnect(_on_player_left)
	relay.host_changed.disconnect(_on_host_changed)
	relay.room_left.disconnect(_on_room_left)
	relay.leave()
	relay = null
	_inbox.clear()
	_parts.clear()
	_out.clear()
	_pending.clear()
	_pending_bytes = 0
