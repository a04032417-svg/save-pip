extends Node

const BOTS := preload("res://m2/bots.gd")
const WAYPOINTS := [
	Vector3(-7.4, 1, 0), Vector3(-3.4, 0, 0), Vector3(3.5, 0, 0),
	Vector3(12, 0, 0), Vector3(18.2, 0, 0), Vector3(31.3, 0, 0), Vector3(35, 0, 0)
]

var game: Node3D
var stage: int = 0
var cargo_acquired: bool = false
var open_stroke_rejected: bool = false
var loop_accepted: bool = false

func _physics_process(_delta: float) -> void:
	var round: SketchRound = game.island_round
	var runner := game.players_root.get_node("Bot_9001") as PlayerCharacter
	var helper := game.players_root.get_node("Bot_9002") as PlayerCharacter
	if round.phase >= SketchRound.Phase.ESCAPED:
		_report(round, runner, helper)
		return

	if stage < WAYPOINTS.size() and BOTS.steer(runner, WAYPOINTS[stage]):
		match stage:
			0:
				round.interact(runner)
				cargo_acquired = runner.is_carrying
			1, 3:
				var gap: Array = SketchIsland.GAPS[0 if stage == 1 else 1]
				game.chalk.request_bridge(gap[0], gap[1])
				if stage == 1:
					game.chalk.request_decoy(Vector3(-6.4, 0, -2.3))
			5:
				var loop := PackedVector3Array()
				for i in 12:
					var angle := i * TAU / 12.0
					loop.append(Vector3(35 + cos(angle) * 2.0, -1.1, sin(angle) * 1.70))
				open_stroke_rejected = not round.try_draw_raft(loop.slice(0, 8))
				loop.append(loop[0])
				loop_accepted = round.try_draw_raft(loop)
		stage += 1

	var helper_goal := runner.global_position - Vector3(1.65, 0, 0)
	if stage < 2:
		helper_goal.x = minf(helper_goal.x, -4.0)
	BOTS.steer(helper, helper_goal)

func _report(round: SketchRound, runner: PlayerCharacter, helper: PlayerCharacter) -> void:
	var bridges: Array[ChalkBridge] = game.chalk.get_bridges()
	var colliders := 0
	for bridge in bridges:
		var collider := bridge.get_node_or_null("BridgeCollider") as CollisionShape3D
		if collider != null and collider.shape != null and not collider.disabled:
			colliders += 1
	var assertions := {
		"two_bots_no_humans": game.players_root.get_child_count() == 2 and runner.is_bot and helper.is_bot,
		"weighted_loot": round.chests[0].carry_speed_factor > round.chests[1].carry_speed_factor and round.chests[1].carry_speed_factor > round.chests[2].carry_speed_factor,
		"treasure_carried": cargo_acquired,
		"crossings_built_with_collision": colliders == 2,
		"open_stroke_rejected": open_stroke_rejected,
		"closed_loop_spawned_raft": loop_accepted and round.raft.visible and not round.raft_collider.disabled,
		"extracted_before_tide": round.phase == SketchRound.Phase.ESCAPED and round.extracted_count >= 1 and round.seconds_left > 0.0
	}
	var report := {
		"all_passed": not assertions.values().has(false),
		"assertions": assertions,
		"elapsed_sec": snappedf(round.elapsed, 0.01),
		"extracted_count": round.extracted_count,
		"loot": round.extracted_loot,
		"tide_sec": round.full_duration
	}
	var json := JSON.stringify(report, "\t")
	var file := FileAccess.open("user://m2_result.json", FileAccess.WRITE)
	if file != null:
		file.store_string(json)
		file.close()
	print("[M2_TEST] ", JSON.stringify(report))
	set_physics_process(false)
	get_tree().quit(0 if report.all_passed else 1)
