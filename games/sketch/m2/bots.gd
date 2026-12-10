extends Node

var game: Node3D

func _physics_process(_delta: float) -> void:
	if not Net.is_server_active() or Net.island_test or not Net.shot_path.is_empty():
		return
	var bots: Array[PlayerCharacter] = []
	var leader: PlayerCharacter
	for player in game.players_root.get_children():
		if player.is_bot:
			bots.append(player)
		elif leader == null or player.is_carrying:
			leader = player
	if leader == null:
		return

	for i in bots.size():
		var bot := bots[i]
		if game.island_round.phase >= SketchRound.Phase.ESCAPED:
			steer(bot, bot.global_position)
			continue
		var goal := leader.global_position + Vector3(-1.25, 0, (1 if i == 0 else -1) * 1.6)
		for gap in SketchIsland.GAPS:
			var a: Vector3 = gap[0]
			var b: Vector3 = gap[1]
			if leader.global_position.x >= a.x - 2.25 and bot.global_position.x < b.x + 0.8:
				var lesson_gap: bool = SketchTutorial.holding_first_gap and gap == SketchIsland.GAPS[0]
				if i == 0 and not lesson_gap and absf(leader.global_position.z) < 2.6 and not bridge_at(game.chalk, a):
					game.chalk.request_bridge(a, b)
				goal.z = 0.0
				if not bridge_at(game.chalk, a):
					goal.x = minf(goal.x, a.x - 0.65)
		steer(bot, goal)

static func bridge_at(chalk: ChalkSystem, anchor: Vector3) -> bool:
	for bridge in chalk.get_bridges():
		# SS-F1 (Codex #18): a bridge drawn from the far bank counts too.
		if bridge.start_point.distance_to(anchor) < 1.0 or bridge.end_point.distance_to(anchor) < 1.0:
			return true
	return false

static func steer(player: PlayerCharacter, goal: Vector3, stop: float = 0.28) -> bool:
	var offset := Vector2(goal.x - player.global_position.x, goal.z - player.global_position.z)
	var arrived := offset.length() <= stop
	player.override_input = {
		"move": Vector2.ZERO if arrived else offset.normalized(),
		"jump": false,
		"interact": false,
		"yaw": 0.0
	}
	return arrived
