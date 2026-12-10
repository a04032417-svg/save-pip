extends Node

const SHOTS := [
	["gameplay-gap", Vector3(-9.65, 5.40, 4.65), Vector3(-0.65, 0.90, -0.15), 61.0],
	["island-overview", Vector3(12, 25, 36), Vector3(5.3, 0.4, -0.7), 50.0],
	["character-closeup", Vector3(-7.68, 1.94, 4.08), Vector3(-8.90, 1.27, 0.02), 44.0]
]

const M3_GAMEPLAY := ["gameplay-gap", Vector3(-9.5, 8.8, 8.4), Vector3(-7.05, 0.5, -0.55), 58.0]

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
	game.bees.global_position = Vector3(-3.9, 1.52, -2.65)
	if Net.m3_shots:
		_stage_m3_features()
	var cam := Camera3D.new()
	add_child(cam)
	cam.make_current()
	for legacy_shot in SHOTS:
		var shot: Array = M3_GAMEPLAY if Net.m3_shots and legacy_shot[0] == "gameplay-gap" else legacy_shot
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
		if Net.m3_shots and shot[0] == "gameplay-gap" and not _m3_telegraphs_ready(cam):
			push_error("M3 gameplay view is missing a staged monster or telegraph")
			get_tree().quit(1)
			return
		var frame := get_viewport().get_texture().get_image()
		var target := path.path_join(shot[0] + ".png")
		if frame.get_size() != Vector2i(1280, 720) or frame.save_png(target) != OK:
			push_error("Could not save 1280x720 image at " + target)
			get_tree().quit(1)
			return
		print("[SKETCH_SHOT] ", target)
	# Let async pipeline compiles for the M3 materials drain before quitting: quitting while they are
	# queued deadlocks lavapipe teardown (main thread waits on idle WorkerThreadPool workers).
	for i in 60:
		await RenderingServer.frame_post_draw
	get_tree().quit()

func _stage_m3_features() -> void:
	# Freeze actors at readable stages of their normal telegraphs.
	var ram: RollingRam = game.ram
	var ghost: BogGhost = game.ghost
	var frog: MarshFrog = game.frog
	ram.set_physics_process(false)
	ram.global_position = Vector3(-7.3, 0.10, -2.0)
	ram.rotation.y = PI
	ram.state = RollingRam.State.WINDUP
	ghost.set_physics_process(false)
	ghost.global_position = Vector3(-8.4, 1.18, -4.5)
	ghost.state = BogGhost.State.RUSTLE
	frog.set_physics_process(false)
	frog.global_position = Vector3(-11.65, 0.12, -3.55)
	frog.state = MarshFrog.State.INFLATE
	frog.inflate_left = 0.36
	frog.aim_dir = Vector3(1.0, 0.0, 0.03).normalized()

	# Use the same spawned nodes and materials as a playable round.
	var spawner: MultiplayerSpawner = game.chalk.spawner
	var layouts: Array[Dictionary] = [
		{"kind": "slick", "name": "CaptureSlick", "center": Vector3(-6.0, 0.02, -1.8), "radii": Vector2(1.32, 0.58), "axis": Vector2.RIGHT},
		{"kind": "spring", "name": "CaptureSpring", "center": Vector3(-5.6, 0.02, 1.4), "radii": Vector2(0.62, 0.62), "axis": Vector2.RIGHT},
		{"kind": "lantern", "name": "CaptureLantern", "center": Vector3(-9.5, 0.02, 0.8)},
		{"kind": "shield", "name": "CaptureShield", "center": Vector3(-4.7, 0.02, 0.1), "radius": 1.35},
		{"kind": "hook", "name": "CaptureHook", "from": Vector3(-5.7, 0.87, -0.2), "anchor": Vector3(-3.9, 1.0, 0.95)},
	]
	for layout in layouts:
		var gadget := spawner.spawn(layout)
		gadget.set_physics_process(false)
		gadget.set_process(false)

func _m3_telegraphs_ready(cam: Camera3D) -> bool:
	var ram: RollingRam = game.ram
	var frog: MarshFrog = game.frog
	var ghost: BogGhost = game.ghost
	# At render time, check that the running visual update has exposed the markers.
	if not ram._warning.is_visible_in_tree() or not frog._aim_line.is_visible_in_tree():
		return false
	if ghost.state != BogGhost.State.RUSTLE:
		return false
	for point: Vector3 in [
		ram.global_position + Vector3.UP,
		frog.global_position + Vector3.UP,
		ghost.global_position,
		frog._aim_line.global_position,
		ram.global_position - ram.global_basis.z * 3.0,
	]:
		if not cam.is_position_in_frustum(point):
			return false
	return true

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
