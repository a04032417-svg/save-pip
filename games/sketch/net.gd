extends Node

signal peer_joined(id: int)
signal peer_left(id: int)
signal connected_ok
signal connection_failed
signal host_disconnected

const DEFAULT_PORT: int = 24567
const MAX_CLIENTS: int = 4

enum TransportType { ENET, STEAM_STUB }

var active_transport: TransportType = TransportType.ENET
var is_host: bool = false
var spawn_bot: bool = false
var test_duration: float = 0.0
var is_test_mode: bool = false
var island_mode: bool = true
var island_test: bool = false
var shot_path: String = ""
var lobby_enabled: bool = false

# Client input buffer stored on host: peer_id -> Dictionary
var client_inputs: Dictionary = {}

func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(func(): host_disconnected.emit())
	_parse_args()

func _parse_args() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var wants_host: bool = false
	var wants_join: bool = false
	var join_address: String = "127.0.0.1"
	var i: int = 0
	while i < args.size():
		match args[i]:
			"--host":
				wants_host = true
			"--join":
				wants_join = true
				if i + 1 < args.size() and not args[i + 1].begins_with("--"):
					i += 1
					join_address = args[i]
			"--bot":
				spawn_bot = true
			"--m1":
				island_mode = false
			"--m2-test":
				island_test = true
				wants_host = true
			"--m2-shots":
				wants_host = true
				if i + 1 < args.size():
					i += 1
					shot_path = args[i]
			"--test":
				island_mode = false
				is_test_mode = true
				if i + 1 < args.size() and args[i + 1].is_valid_float():
					test_duration = float(args[i + 1])
					i += 1
				else:
					test_duration = 30.0
		i += 1

	if not shot_path.is_empty():
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
		is_host = true
	elif wants_join:
		start_client(join_address, DEFAULT_PORT)
	elif wants_host or is_test_mode or not island_mode or spawn_bot:
		if not wants_host and not is_test_mode:
			spawn_bot = true
		start_host(DEFAULT_PORT)
	else:
		lobby_enabled = true

func create_transport_peer(host_mode: bool, address: String = "127.0.0.1", port: int = DEFAULT_PORT) -> MultiplayerPeer:
	match active_transport:
		TransportType.ENET:
			var peer := ENetMultiplayerPeer.new()
			# Lobby authentication reserves four seats and can explain a full room before admitting a peer.
			var capacity := 6 if lobby_enabled else (MAX_CLIENTS - 1 if island_mode else MAX_CLIENTS)
			var err := peer.create_server(port, capacity) if host_mode else peer.create_client(address, port)
			if err != OK:
				push_error("ENet transport failed: %s" % error_string(err))
				return null
			return peer
		TransportType.STEAM_STUB:
			push_warning("SteamMultiplayerPeer not loaded in M1; falling back to ENet.")
			active_transport = TransportType.ENET
			return create_transport_peer(host_mode, address, port)
	return null

## SS-M5: a room with no network at all (the web build cannot open ENet sockets). The host owns
## seat 1 and the island bots fill the other three seats, exactly as in an online room.
func start_solo() -> void:
	is_host = true
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	client_inputs[1] = _default_input()
	print("[NET] solo room (no network)")

## SS-F11a (owner #4, #5): a web room on the Playgama relay. The relay is already in the room and
## says who hosts; the game traffic then runs exactly as over ENet.
## Synchronized state goes out 20 times a second over the relay (F11 plan): the players already
## ease toward the synced position, and the host's upload stays under 24 KB/s at any frame rate.
const RELAY_SYNC_INTERVAL := 0.05

func start_relay(relay: SketchRelay, host: bool) -> void:
	if not get_tree().node_added.is_connected(_pace_synchronizer):
		get_tree().node_added.connect(_pace_synchronizer)
	for node in get_tree().root.find_children("*", "MultiplayerSynchronizer", true, false):
		_pace_synchronizer(node)
	var peer := SketchBridgePeer.new()
	peer.start(relay, host)
	is_host = host
	multiplayer.multiplayer_peer = peer
	if host:
		client_inputs[1] = _default_input()
	print("[NET] relay room %s as %s, id %d" % [relay.room_id(), "host" if host else "guest", peer.get_unique_id()])

## Why a relay room ended ("" for ENet or an open room), so the lobby can say it plainly.
func relay_end_reason() -> String:
	var peer := multiplayer.multiplayer_peer as SketchBridgePeer
	return peer.end_reason if peer != null else ""

func start_host(port: int = DEFAULT_PORT) -> bool:
	var peer: MultiplayerPeer = create_transport_peer(true, "", port)
	if peer == null:
		return false
	is_host = true
	multiplayer.multiplayer_peer = peer
	print("[NET] host listening on %d" % port)
	client_inputs[1] = _default_input()
	return true

var _client_addr: String = "127.0.0.1"
var _client_port: int = DEFAULT_PORT
var _client_retries: int = 0
const CLIENT_MAX_RETRIES: int = 20

func peer_active() -> bool:
	return multiplayer.has_multiplayer_peer() and multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED

func is_server_active() -> bool:
	return is_host and peer_active()

func my_id() -> int:
	return multiplayer.get_unique_id() if peer_active() else 0

func start_client(address: String = "127.0.0.1", port: int = DEFAULT_PORT) -> bool:
	_client_addr = address
	_client_port = port
	var peer: MultiplayerPeer = create_transport_peer(false, address, port)
	if peer == null:
		return false
	is_host = false
	multiplayer.multiplayer_peer = peer
	print("[NET] client connecting to %s:%d" % [address, port])
	return true

func _pace_synchronizer(node: Node) -> void:
	if node is MultiplayerSynchronizer:
		node.replication_interval = RELAY_SYNC_INTERVAL
		node.delta_interval = RELAY_SYNC_INTERVAL

func close_session() -> void:
	if get_tree().node_added.is_connected(_pace_synchronizer):
		get_tree().node_added.disconnect(_pace_synchronizer)
	is_host = false
	client_inputs.clear()
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = null

func _default_input() -> Dictionary:
	return {
		"move": Vector2.ZERO,
		"jump": false,
		"interact": false,
		"yaw": 0.0
	}

## SS-46 (owner #46): input packets are unreliable, so a jump press can be lost. Every packet now also
## carries how many jumps this player has pressed so far: if the press's own packet is lost, the next
## packet (a frame later) still brings the new count, and the host jumps once per new count.
var _jump_presses := 0

func send_input_state(move_vec: Vector2, jump_pressed: bool, interact_pressed: bool, cam_yaw: float) -> void:
	if jump_pressed:
		_jump_presses += 1
	var payload: Dictionary = {
		"move": move_vec,
		"jump": jump_pressed,
		"jump_seq": _jump_presses,
		"interact": interact_pressed,
		"yaw": cam_yaw
	}
	if multiplayer.is_server():
		client_inputs[1] = payload
	elif multiplayer.has_multiplayer_peer() and multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		_rpc_submit_input.rpc_id(1, payload)

@rpc("any_peer", "unreliable_ordered")
func _rpc_submit_input(payload: Dictionary) -> void:
	if not multiplayer.is_server():
		return
	var sender: int = multiplayer.get_remote_sender_id()
	client_inputs[sender] = payload

func get_peer_input(peer_id: int) -> Dictionary:
	if client_inputs.has(peer_id):
		return client_inputs[peer_id]
	return _default_input()

func _on_peer_connected(id: int) -> void:
	print("[NET] peer connected %d (host=%s)" % [id, str(is_host)])
	if multiplayer.is_server():
		client_inputs[id] = _default_input()
	peer_joined.emit(id)

func _on_peer_disconnected(id: int) -> void:
	client_inputs.erase(id)
	peer_left.emit(id)

func _on_connected_to_server() -> void:
	print("[NET] client connected, id %d" % multiplayer.get_unique_id())
	connected_ok.emit()

func _on_connection_failed() -> void:
	# retry only after a confirmed failure (e.g. the host was not listening yet)
	if not lobby_enabled and not is_host and _client_retries < CLIENT_MAX_RETRIES:
		_client_retries += 1
		print("[NET] connection failed, retry %d" % _client_retries)
		multiplayer.multiplayer_peer = null
		get_tree().create_timer(1.0).timeout.connect(func() -> void: start_client(_client_addr, _client_port))
		return
	connection_failed.emit()
