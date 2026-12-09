extends Node

const SHOTS := [
	["gameplay-gap", Vector3(-8.5, 3.7, 2.9), Vector3(0.1, 0.75, -0.12), 63.0],
	["island-overview", Vector3(7, 25, 38), Vector3(6, -0.1, -2.1), 49.0],
	["character-closeup", Vector3(-6.65, 1.91, 4.22), Vector3(-5.9, 1.31, 0.0), 43.0]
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
	var positions := [Vector3(-5.9, 0.86, 0.0), Vector3(-2.4, 0.86, 0.13), Vector3(1.2, 0.86, -0.35)]
	var actors: Array[Node] = game.players_root.get_children()
	for i in actors.size():
		var actor := actors[i] as PlayerCharacter
		actor.set_physics_process(false)
		actor.global_position = positions[i]
		actor.rotation.y = [2.96, -1.15, -2.4][i]
		actor.set_process(false)
		actor.avatar.update_pose("idle" if i == 0 else "run")
		var animation: AnimationPlayer = actor.avatar.animation
		if animation != null:
			animation.seek(0.24 + i * 0.11, true)
			animation.pause()
	game.bees.set_physics_process(false)
	game.bees.global_position = Vector3(-3.9, 1.52, -2.65)
	var cam := Camera3D.new()
	add_child(cam)
	cam.make_current()
	for shot in SHOTS:
		round.hud.visible = shot[0] == "gameplay-gap"
		cam.position = shot[1]
		cam.look_at(shot[2], Vector3.UP)
		cam.fov = shot[3]
		for i in 4:
			await RenderingServer.frame_post_draw
		var frame := get_viewport().get_texture().get_image()
		var target := path.path_join(shot[0] + ".png")
		if frame.get_size() != Vector2i(1280, 720) or frame.save_png(target) != OK:
			push_error("Could not save 1280x720 image at " + target)
			get_tree().quit(1)
			return
		print("[M2_SHOT] ", target)
	get_tree().quit()
