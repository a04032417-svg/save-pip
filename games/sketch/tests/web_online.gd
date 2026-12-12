extends Node
## SS-F11a browser fixture for web_online.py, in the CI-only Web Smoke export. The browser clicks the
## real title buttons; this node only reports what it sees and runs two test commands:
##   gather (host): every crew member stands by the first gap;
##   bridge (guest): ask the host for the first-gap bridge, as a drawn line would.

var entry: Node

func _ready() -> void:
	# Two software-rendered tabs share two CI cores and ran at 1 fps, under the lobby's real-time
	# heartbeat timeout. This test checks the network, not the picture: no 3D drawing at all.
	get_tree().root.disable_3d = true
	var api := multiplayer as SceneMultiplayer
	api.peer_authenticating.connect(func(id): print("[ONLINE] authenticating %d" % id))
	api.peer_authentication_failed.connect(func(id): print("[ONLINE] authentication failed %d" % id))
	api.peer_disconnected.connect(func(id): print("[ONLINE] peer left %d" % id))

func _process(_delta: float) -> void:
	var command := str(JavaScriptBridge.eval("window.sketchOnlineCmd || ''", true))
	if not command.is_empty():
		JavaScriptBridge.eval("window.sketchOnlineCmd = ''", true)
		_run(command)
	var data := {
		"ready": not Lobby.local_save_loading,
		"state": Lobby.State.keys()[Lobby.state],
		"room": Lobby.room_code,
		"seats": Lobby.seats.size(),
		"message": Lobby.message,
		"id": Net.my_id(),
		"host": Net.is_host,
		"fps": Engine.get_frames_per_second(),
		"hero": int(Lobby.heroes.get(Net.my_id(), -1)),
		"can_rejoin": Lobby.can_rejoin(),
	}
	var peer := multiplayer.multiplayer_peer as SketchBridgePeer
	if peer != null:
		data["sent_messages"] = peer.sent_messages
		data["sent_bytes"] = peer.sent_bytes
		data["guests"] = peer.guest_ids()
		data["packets_out"] = peer.packets_out
		data["packets_in"] = peer.packets_in
	data["process_ms"] = Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	data["physics_ms"] = Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	data["objects"] = Performance.get_monitor(Performance.OBJECT_COUNT)
	var menu: Control = entry.menu
	if menu != null:
		for name in ["FriendsButton", "QuickMatch", "MakeRoom", "JoinRoom", "RoomField", "RoomCode", "NoRelay", "RejoinButton"]:
			var node := menu.find_child(name, true, false) as Control
			if node != null and node.is_visible_in_tree():
				data[name] = _center(node)
		for pair in [["PlayButton", menu._play], ["ReadyButton", menu._ready_button], ["StartButton", menu._start], ["LeaveButton", menu._leave]]:
			var button: Button = pair[1]
			if button.is_visible_in_tree() and not button.disabled:
				data[pair[0]] = _center(button)
		var field := menu.find_child("RoomField", true, false) as LineEdit
		if field != null:
			data["field"] = field.text
	var game: Node = entry.game
	if game != null and is_instance_valid(game) and game.chalk != null:
		data["bridges"] = game.chalk.get_bridges().size()
		data["cooldowns"] = game.chalk.cooldowns.keys()
		data["crew"] = game.players_root.get_child_count()
		data["note"] = game.chalk.last_note
		var me := game.players_root.get_node_or_null("Player_%d" % Net.my_id()) as Node3D
		if me != null:
			data["position"] = [me.global_position.x, me.global_position.y, me.global_position.z]
	JavaScriptBridge.eval("window.sketchOnlineTest = " + JSON.stringify(data), true)

func _center(node: Control) -> Array:
	var center := node.get_global_rect().get_center() / get_viewport().get_visible_rect().size
	return [center.x, center.y]

func _run(command: String) -> void:
	var game: Node = entry.game
	if game == null or not is_instance_valid(game):
		return
	match command:
		"gather":
			var z := -1.0
			for player in game.players_root.get_children():
				if player is PlayerCharacter:
					player.spawn_point = Vector3(-5.5, 1.0, z)
					player.global_position = player.spawn_point
					player.velocity = Vector3.ZERO
					z += 1.0
		"bridge":
			game.chalk.request_bridge(SketchIsland.GAPS[0][0], SketchIsland.GAPS[0][1])
