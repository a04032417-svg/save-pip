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
var long_stroke_preserved: bool = false
var bot_seat_refilled: bool = false

func _ready() -> void:
	set_physics_process(false)
	_check_bot_refill.call_deferred()

func _check_bot_refill() -> void:
	for id in [101, 102, 103]:
		game._on_peer_joined(id)
	var players := game.players_root as Node3D
	var was_full := players.get_child_count() == 4 and not players.has_node("Bot_9002")
	game._on_peer_left(103)
	await get_tree().process_frame
	await get_tree().process_frame
	bot_seat_refilled = was_full and players.get_child_count() == 4 and players.has_node("Bot_9002")
	for id in [101, 102]:
		players.get_node("Player_%d" % id).free()
	set_physics_process(true)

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
				_trace_raft(round, game.chalk)
		stage += 1

	var helper_goal := runner.global_position - Vector3(1.65, 0, 0)
	if stage < 2:
		helper_goal.x = minf(helper_goal.x, -4.0)
	BOTS.steer(helper, helper_goal)

func _trace_raft(round: SketchRound, chalk: ChalkSystem) -> void:
	const FPS := 60
	const FRAMES := 8 * FPS
	var center := Vector3(SketchIsland.RAFT_CENTER.x, -1.1, SketchIsland.RAFT_CENTER.z)
	var start := center + Vector3(2.15, 0, 0)
	for frame in FRAMES:
		var angle := frame * TAU / FRAMES
		chalk._sample_raft_point(center + Vector3(cos(angle) * 2.15, 0, sin(angle) * 1.69))
		if frame == 6 * FPS:
			open_stroke_rejected = not round.try_draw_raft(chalk.raft_stroke)
	chalk._sample_raft_point(start, true)
	long_stroke_preserved = chalk.raft_stroke[0] == start and chalk.raft_stroke[-1] == start \
		and chalk.raft_stroke.size() <= ChalkSystem.MAX_RAFT_POINTS
	round.request_raft(chalk.raft_stroke)
	loop_accepted = round.raft_drawn
	chalk.raft_stroke.clear()

func _report(round: SketchRound, runner: PlayerCharacter, helper: PlayerCharacter) -> void:
	var bridges: Array[ChalkBridge] = game.chalk.get_bridges()
	var colliders := 0
	for bridge in bridges:
		var collider := bridge.get_node_or_null("BridgeCollider") as CollisionShape3D
		if collider != null and collider.shape != null and not collider.disabled:
			colliders += 1
	var assertions := {
		"bot_seat_refilled_after_disconnect": bot_seat_refilled,
		"two_bots_no_humans": game.players_root.get_child_count() == 2 and runner.is_bot and helper.is_bot,
		"weighted_loot": round.chests[0].carry_speed_factor > round.chests[1].carry_speed_factor and round.chests[1].carry_speed_factor > round.chests[2].carry_speed_factor,
		"treasure_carried": cargo_acquired,
		"crossings_built_with_collision": colliders == 2,
		"open_stroke_rejected": open_stroke_rejected,
		"long_stroke_preserved": long_stroke_preserved,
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
