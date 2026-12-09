extends Node

const HOST_LINGER_SECONDS: float = 3.0

var game: Node3D
var max_duration: float = 30.0
var elapsed: float = 0.0
var finished: bool = false

# Host test stage milestones
enum Stage {
	WAIT_CLIENT,
	GO_TO_TREASURE,
	PICKUP_TREASURE,
	APPROACH_GAP,
	WAIT_FOR_BOT_BRIDGE,
	DROP_DECOY,
	VERIFY_BEE_RETARGET,
	CROSS_AND_EXTRACT,
	DONE
}

var stage: Stage = Stage.WAIT_CLIENT
var stage_timer: float = 0.0
var decoy_dropped: bool = false
var bees_retargeted_to_decoy: bool = false
var bot_built_bridge: bool = false
var connected_to_host: bool = false
var bridge_replicated_with_collision: bool = false
var treasure_extraction_replicated: bool = false

func start_test(p_game: Node3D, p_duration: float) -> void:
	game = p_game
	max_duration = maxf(5.0, p_duration)

func _physics_process(delta: float) -> void:
	if finished or game == null:
		return

	elapsed += delta
	if Net.is_server_active():
		_step_host_script(delta)
	elif not Net.is_host:
		_step_client_check()

	if elapsed >= max_duration and not finished:
		_finalize_and_exit()

func _step_host_script(delta: float) -> void:
	var host_player: PlayerCharacter = game.players_root.get_node_or_null("Player_1") as PlayerCharacter
	if host_player == null:
		return

	stage_timer += delta

	match stage:
		Stage.WAIT_CLIENT:
			# Give client up to 3.0s to connect, then proceed regardless
			if multiplayer.get_peers().size() > 0 or stage_timer >= 3.0:
				stage = Stage.GO_TO_TREASURE
				stage_timer = 0.0

		Stage.GO_TO_TREASURE:
			var target: Vector3 = game.treasure.global_position
			if _steer_player_toward(host_player, target, 1.2):
				stage = Stage.PICKUP_TREASURE
				stage_timer = 0.0

		Stage.PICKUP_TREASURE:
			host_player.override_input = {"move": Vector2.ZERO, "jump": false, "interact": true, "yaw": 0.0}
			if host_player.is_carrying:
				host_player.override_input = {"move": Vector2.ZERO, "jump": false, "interact": false, "yaw": 0.0}
				stage = Stage.APPROACH_GAP
				stage_timer = 0.0

		Stage.APPROACH_GAP:
			# Stop on west ledge inside bot's gap-assist trigger window (x in [-5.5, -1.8])
			var ledge_spot := Vector3(-3.3, 0.0, 0.0)
			if _steer_player_toward(host_player, ledge_spot, 0.45):
				host_player.override_input = {"move": Vector2.ZERO, "jump": false, "interact": false, "yaw": 0.0}
				stage = Stage.WAIT_FOR_BOT_BRIDGE
				stage_timer = 0.0

		Stage.WAIT_FOR_BOT_BRIDGE:
			host_player.override_input = {"move": Vector2.ZERO, "jump": false, "interact": false, "yaw": 0.0}
			if game.chalk.get_bridges().size() > 0:
				bot_built_bridge = true
				stage = Stage.DROP_DECOY
				stage_timer = 0.0

		Stage.DROP_DECOY:
			if not decoy_dropped:
				game.chalk.request_decoy(host_player.global_position + Vector3(-1.5, 0.0, 1.5))
				decoy_dropped = true
			if game.chalk.get_decoys().size() > 0:
				stage = Stage.VERIFY_BEE_RETARGET
				stage_timer = 0.0

		Stage.VERIFY_BEE_RETARGET:
			if game.bees.target_kind == "decoy":
				bees_retargeted_to_decoy = true
				stage = Stage.CROSS_AND_EXTRACT
				stage_timer = 0.0

		Stage.CROSS_AND_EXTRACT:
			var extract_goal: Vector3 = game.level.extract_pos
			_steer_player_toward(host_player, extract_goal, 0.6)
			if game.treasure.is_extracted:
				host_player.override_input = {"move": Vector2.ZERO, "jump": false, "interact": false, "yaw": 0.0}
				stage = Stage.DONE
				_finalize_and_exit()

		Stage.DONE:
			pass

func _steer_player_toward(player: PlayerCharacter, goal: Vector3, stop_radius: float) -> bool:
	var diff: Vector3 = goal - player.global_position
	diff.y = 0.0
	if diff.length() <= stop_radius:
		player.override_input = {"move": Vector2.ZERO, "jump": false, "interact": false, "yaw": 0.0}
		return true
	var dir: Vector3 = diff.normalized()
	player.override_input = {
		"move": Vector2(dir.x, dir.z),
		"jump": false,
		"interact": false,
		"yaw": 0.0
	}
	return false

func _step_client_check() -> void:
	connected_to_host = connected_to_host or Net.peer_active()
	bridge_replicated_with_collision = bridge_replicated_with_collision or _check_bridge_with_collision()
	treasure_extraction_replicated = treasure_extraction_replicated or game.treasure.is_extracted
	if connected_to_host and bridge_replicated_with_collision and treasure_extraction_replicated:
		_finalize_and_exit()

func _check_bridge_with_collision() -> bool:
	var bridges: Array[ChalkBridge] = game.chalk.get_bridges()
	if bridges.is_empty():
		return false
	var b: ChalkBridge = bridges[0]
	var col: CollisionShape3D = b.get_node_or_null("BridgeCollider") as CollisionShape3D
	return col != null and col.shape != null and not col.disabled

func _finalize_and_exit() -> void:
	if finished:
		return
	finished = true

	var assertions: Dictionary = {}
	var role: String = "host" if Net.is_host else "client"

	if Net.is_host:
		var host_player := game.players_root.get_node_or_null("Player_1") as PlayerCharacter
		var bridge_ok: bool = _check_bridge_with_collision()
		assertions = {
			"bot_spawned": game.players_root.get_node_or_null("Bot_9001") != null,
			"bot_drew_bridge": bot_built_bridge,
			"bridge_exists_with_collision": bridge_ok,
			"nav_link_enabled": game.level.gap_nav_link != null and game.level.gap_nav_link.enabled,
			"decoy_spawned": decoy_dropped,
			"bees_retargeted_to_decoy": bees_retargeted_to_decoy,
			"carrier_not_stunned": host_player != null and host_player.stun_count == 0,
			"treasure_extracted": game.treasure.is_extracted
		}
	else:
		assertions = {
			"connected_to_host": connected_to_host,
			"bridge_replicated_with_collision": bridge_replicated_with_collision,
			"treasure_extraction_replicated": treasure_extraction_replicated
		}

	var all_passed: bool = true
	for key in assertions.keys():
		if not bool(assertions[key]):
			all_passed = false

	var report: Dictionary = {
		"role": role,
		"elapsed_sec": snappedf(elapsed, 0.01),
		"all_passed": all_passed,
		"debug": {"stage": Stage.keys()[stage], "stage_timer": snappedf(stage_timer, 0.01), "peer_active": Net.peer_active(),
			"player_pos": str((game.players_root.get_node_or_null("Player_1") as Node3D).global_position) if game.players_root.get_node_or_null("Player_1") != null else "none",
			"treasure_pos": str(game.treasure.global_position), "bees_target": str(game.bees.target_kind), "stuns": (game.players_root.get_node_or_null("Player_1") as PlayerCharacter).stun_count if game.players_root.get_node_or_null("Player_1") != null else -1, "net_status": multiplayer.multiplayer_peer.get_connection_status() if multiplayer.multiplayer_peer != null else -1},
		"assertions": assertions
	}

	var out_path: String = "user://m1_result_%s.json" % role
	var f := FileAccess.open(out_path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(report, "\t"))
		f.close()

	# Also write canonical user://m1_result.json on host (or active process)
	var canonical := FileAccess.open("user://m1_result.json", FileAccess.WRITE)
	if canonical != null:
		canonical.store_string(JSON.stringify(report, "\t"))
		canonical.close()

	print("[M1_TEST_%s] %s" % [role.to_upper(), JSON.stringify(report)])
	if Net.is_host:
		await get_tree().create_timer(HOST_LINGER_SECONDS).timeout
	get_tree().quit(0 if all_passed else 1)
