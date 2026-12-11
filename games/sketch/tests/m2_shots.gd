extends Node

const SHOTS := [
	["gameplay-gap", Vector3(-9.65, 5.40, 4.65), Vector3(-0.65, 0.90, -0.15), 61.0],
	["island-overview", Vector3(12, 25, 36), Vector3(5.3, 0.4, -0.7), 50.0],
	["character-closeup", Vector3(-7.68, 1.94, 4.08), Vector3(-8.90, 1.27, 0.02), 44.0]
]

var game: Node3D

func _ready() -> void:
	_capture.call_deferred()

func _capture() -> void:
	var path := Net.shot_path
	if DirAccess.make_dir_recursive_absolute(path) != OK:
		push_error("Could not create screenshot directory")
		get_tree().quit(1)
		return

	var round: SketchRound = game.island_round
	game.chalk.request_bridge(SketchIsland.GAPS[0][0], SketchIsland.GAPS[0][1])
	game.chalk.cooldowns.clear()
	game.chalk.request_bridge(SketchIsland.GAPS[1][0], SketchIsland.GAPS[1][1])
	game.chalk.request_decoy(Vector3(-3.9, 0.05, -2.7))
	round.raft_drawn = true
	var positions := [Vector3(-5.65, 0.86, -0.23), Vector3(-1.55, 0.86, 0.53), Vector3(1.35, 0.86, -0.55)]
	var actors: Array[Node] = game.players_root.get_children()
	for i in actors.size():
		var actor := actors[i] as PlayerCharacter
		actor.set_physics_process(false)
		actor.set_process(false)
		actor.global_position = positions[i]
		actor.rotation.y = [-2.32, -1.22, -1.74][i]
		_pose(actor, "run", 0.14 + i * 0.11)
	round.chests[0].pickup(actors[0] as PlayerCharacter)
	_pose(actors[0] as PlayerCharacter, "carry_run", 0.24)
	game.bees.set_physics_process(false)
	if OS.get_environment("SKETCH_CRAB") == "1":
		# SS-N9 look check: a Snapper Crab warning beside the first bridge.
		var crab: SnapperCrab = load("res://m3/snapper_crab.gd").new()
		crab.setup(SketchIsland.GAPS[0][0], SketchIsland.GAPS[0][1])
		crab.chalk_ref = game.chalk
		crab.players_root = game.players_root
		game.add_child(crab)
		crab.set_physics_process(false)
		crab.state = SnapperCrab.State.WARN
		var first: ChalkBridge = game.chalk.get_bridges()[0]
		var mid := (first.start_point + first.end_point) * 0.5
		crab.global_position = Vector3(mid.x, mid.y, mid.z + 1.0)
	game.bees.global_position = Vector3(-3.9, 1.52, -2.65)
	# Visual identity mockups: SKETCH_LOOK=chalk|paper|toon renders the same shots in a candidate look.
	var look := OS.get_environment("SKETCH_LOOK")
	if not look.is_empty():
		load("res://tests/look/look_lab.gd").apply(look, game, round.hud)
	var cam := Camera3D.new()
	add_child(cam)
	cam.make_current()
	for shot in SHOTS:
		round.hud.visible = shot[0] == "gameplay-gap"
		if shot[0] == "character-closeup":
			var hero := actors[0] as PlayerCharacter
			hero.global_position = Vector3(-8.90, 0.86, 0.02)
			hero.rotation.y = 3.06
			_pose(hero, "carry_idle", 0.24)
		cam.position = _clear_camera_position(cam, shot[2], shot[1])
		cam.look_at(shot[2], Vector3.UP)
		cam.fov = shot[3]
		var blur_start := 58.0 if shot[0] == "island-overview" else (13.0 if shot[0] == "character-closeup" else 32.0)
		preload("res://m2/camera_look.gd").set_distant_blur(cam, blur_start)
		for i in (6 if shot[0] == "gameplay-gap" else 3):
			await RenderingServer.frame_post_draw
		var frame := get_viewport().get_texture().get_image()
		var target := path.path_join(shot[0] + ("" if look.is_empty() else "-" + look) + ".png")
		if frame.get_size() != Vector2i(1280, 720) or frame.save_png(target) != OK:
			push_error("Could not save 1280x720 image at " + target)
			get_tree().quit(1)
			return
		print("[M2_SHOT] ", target)
	get_tree().quit()

func _clear_camera_position(cam: Camera3D, target: Vector3, position: Vector3) -> Vector3:
	var probe := SphereShape3D.new()
	probe.radius = 0.32
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = probe
	query.transform = Transform3D(Basis.IDENTITY, target)
	query.motion = position - target
	query.collision_mask = 1 | 32 # Use the same world and stage layers as the gameplay spring arm.
	var travel := cam.get_world_3d().direct_space_state.cast_motion(query)
	if travel.size() == 2 and travel[0] < 1.0:
		return target.lerp(position, maxf(0.0, travel[0] - 0.02))
	return position

func _pose(actor: PlayerCharacter, state: String, moment: float) -> void:
	actor.avatar.update_pose(state, actor.is_carrying)
	var animation: AnimationPlayer = actor.avatar.animation
	if animation != null:
		animation.seek(moment, true)
		animation.pause()
