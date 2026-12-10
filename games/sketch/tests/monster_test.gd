extends Node
## Headless check of SS-M3 slice 4: Lantern, Hook and the lantern-shy bog ghost, all host-side.
## Run: godot --headless --path games/sketch res://tests/monster_test.tscn

var failures: Array[String] = []
var world: Node3D
var chalk: ChalkSystem
var players: Node3D
var player: PlayerCharacter

func _ready() -> void:
	_run.call_deferred()

func _check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		failures.append(label)

func _line(a: Vector3, b: Vector3, steps: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in steps + 1:
		out.append(a.lerp(b, float(i) / steps))
	return out

func _circle(center: Vector3, radius: float, steps: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in steps + 1:
		var t := TAU * i / steps
		out.append(center + Vector3(cos(t) * radius, 0, sin(t) * radius))
	return out

func _frames(seconds: float) -> void:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		await get_tree().physics_frame

func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

func _run() -> void:
	_check(Net.start_host(24612), "test host is listening")
	world = Node3D.new()
	add_child(world)
	var level := CanyonLevel.new()
	world.add_child(level)
	chalk = ChalkSystem.new()
	world.add_child(chalk)
	chalk.setup(level)
	players = Node3D.new()
	world.add_child(players)
	chalk.players_root = players
	player = PlayerCharacter.new()
	player.name = "Player_1"
	player.peer_id = 1
	player.spawn_point = Vector3(-6, 1.0, 0)
	players.add_child(player)
	player.global_position = player.spawn_point
	var anchor: HookAnchor = load("res://m3/hook_anchor.gd").new()
	level.add_child(anchor)
	anchor.global_position = Vector3(-10, 0, -6)
	await _frames(0.5)

	await _hook_checks(anchor)
	await _ghost_checks()
	await _lantern_checks()
	await _shield_checks()

	world.queue_free()
	Net.close_session()
	await get_tree().process_frame
	print("[MONSTER] %s (%d failures)" % ["PASS" if failures.is_empty() else "FAIL", failures.size()])
	get_tree().quit(0 if failures.is_empty() else 1)

func _hook_checks(anchor: HookAnchor) -> void:
	var feet := Vector3(player.global_position.x, 0, player.global_position.z)
	var hook := chalk.validate_and_spawn_stroke(1, _line(feet, Vector3(-10, 0, -6), 6))
	_check(hook.kind == "hook" and hook.spawned, "a line ending on an anchor fires a hook")
	_check(player.is_hooking(), "the drawer is being pulled")
	await _frames(1.0)
	_check(not player.is_hooking(), "the pull ends")
	_check(_flat(player.global_position, anchor.global_position) < 1.0, "the drawer arrives at the anchor")
	var again := chalk.validate_and_spawn_stroke(1, _line(Vector3(-6, 0, -6), Vector3(-10, 0, -6), 4))
	_check(again.kind == "hook" and not again.spawned, "hook cooldown blocks an immediate second hook")
	_check(chalk.validate_and_spawn_stroke(1, _line(Vector3(-9, 0, -4), Vector3(-6, 0, -4), 4)).kind != "hook", "a line that does not end on an anchor is not a hook")

	# A wall between the drawer and the anchor stops the pull instead of tunnelling through it.
	chalk.cooldowns.clear()
	player.global_position = Vector3(-6, 1.0, 2)
	await _frames(0.3)
	var wall := StaticBody3D.new()
	wall.collision_layer = 1
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(8, 4, 0.4)
	shape.shape = box
	wall.add_child(shape)
	world.add_child(wall)
	wall.global_position = Vector3(-8, 2, -2)
	await get_tree().physics_frame
	chalk.validate_and_spawn_stroke(1, _line(Vector3(-6, 0, 2), Vector3(-10, 0, -6), 6))
	await _frames(1.0)
	_check(not player.is_hooking() and player.global_position.z > -2.0, "a wall ends the pull without passing through")
	# A slanted wall also ends the pull.
	chalk.cooldowns.clear()
	player.global_position = Vector3(-6, 1.0, 2)
	wall.rotation_degrees.y = 35.0
	await _frames(0.3)
	chalk.validate_and_spawn_stroke(1, _line(Vector3(-6, 0, 2), Vector3(-10, 0, -6), 6))
	await _frames(1.0)
	_check(not player.is_hooking(), "a slanted wall ends the pull too")
	wall.queue_free()
	# Being caught mid-pull cancels the hook.
	chalk.cooldowns.clear()
	player.global_position = Vector3(-6, 1.0, 2)
	await _frames(0.3)
	chalk.validate_and_spawn_stroke(1, _line(Vector3(-6, 0, 2), Vector3(-10, 0, -6), 6))
	player.trigger_bee_catch()
	await _frames(0.1)
	_check(not player.is_hooking(), "a catch during the pull cancels the hook")
	await _frames(0.4)
	player.global_position = player.spawn_point
	await _frames(0.4)

func _make_ghost(at: Vector3) -> BogGhost:
	var ghost: BogGhost = load("res://m3/bog_ghost.gd").new()
	ghost.players_root = players
	ghost.chalk_ref = chalk
	world.add_child(ghost)
	ghost.global_position = at
	return ghost

func _ghost_checks() -> void:
	var ghost := _make_ghost(player.global_position + Vector3(7, 0, 0))
	var stuns_before := player.stun_count
	var rustle_at := -1
	var catch_at := -1
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < 6000 and catch_at < 0:
		await get_tree().physics_frame
		if ghost.state == BogGhost.State.RUSTLE and rustle_at < 0:
			rustle_at = Time.get_ticks_msec()
		if player.stun_count > stuns_before:
			catch_at = Time.get_ticks_msec()
	_check(rustle_at >= 0, "the ghost rustles before attacking")
	_check(catch_at >= 0, "an unprotected player is caught")
	_check(catch_at < 0 or rustle_at < 0 or catch_at - rustle_at >= int(BogGhost.RUSTLE_SECONDS * 1000.0) - 40, "the rustle gives the full warning time before the catch")
	ghost.queue_free()
	await _frames(0.5)

func _lantern_checks() -> void:
	chalk.cooldowns.clear()
	var here := Vector3(player.global_position.x, 0, player.global_position.z)
	var lit := chalk.validate_and_spawn_stroke(1, _circle(here + Vector3(0.8, 0, 0), 0.5, 14))
	_check(lit.kind == "lantern" and lit.spawned, "a small loop places a lantern")
	await get_tree().physics_frame
	_check(chalk.is_lit(player.global_position), "the lantern lights the player")
	var ghost := _make_ghost(player.global_position + Vector3(9, 0, 0))
	var stuns_before := player.stun_count
	var closest := INF
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < 4000:
		await get_tree().physics_frame
		closest = minf(closest, _flat(ghost.global_position, player.global_position))
	_check(player.stun_count == stuns_before and ghost.catches == 0, "a player inside lantern light is not caught")
	var lantern_pos: Vector3 = chalk.get_lanterns()[0].position
	_check(_flat(ghost.global_position, lantern_pos) > ChalkLantern.LIGHT_RADIUS, "the ghost stays out of the light")
	# A lantern drawn right on top of the ghost makes it flee past the light's edge.
	var bold := _make_ghost(lantern_pos + Vector3(2, 0, 0))
	await _frames(1.5)
	_check(bold.state != BogGhost.State.LUNGE and _flat(bold.global_position, lantern_pos) > ChalkLantern.LIGHT_RADIUS, "a ghost caught inside new light flees out of it")
	bold.queue_free()
	_check(closest > BogGhost.CATCH_RADIUS + 0.5, "the ghost never reaches the lit player")
	var flips := 0
	var last := ghost.state
	var settle := Time.get_ticks_msec()
	while Time.get_ticks_msec() - settle < 1500:
		await get_tree().physics_frame
		if ghost.state != last:
			flips += 1
			last = ghost.state
	_check(flips <= 2, "the ghost lurks at the light's edge instead of jittering (%d state flips in 1.5 s)" % flips)
	for lantern in chalk.get_lanterns():
		lantern.time_left = 0.05
	var resumed := false
	var after := Time.get_ticks_msec()
	while Time.get_ticks_msec() - after < 3000 and not resumed:
		await get_tree().physics_frame
		resumed = ghost.state == BogGhost.State.RUSTLE or ghost.state == BogGhost.State.LUNGE
	_check(chalk.get_lanterns().is_empty() and resumed, "when the lantern burns out the ghost hunts again")
	ghost.queue_free()
	for lantern in chalk.get_lanterns():
		lantern.free()
	await _frames(0.3)

func _shield_checks() -> void:
	chalk.cooldowns.clear()
	var here := Vector3(player.global_position.x, 0, player.global_position.z)
	var shield := chalk.validate_and_spawn_stroke(1, _circle(here, 1.2, 16))
	_check(shield.kind == "shield" and shield.spawned, "a large loop still makes a shield")
	await get_tree().physics_frame
	var ghost := _make_ghost(player.global_position + Vector3(6, 0, 0))
	var stuns_before := player.stun_count
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < 4000 and not chalk.get_shields().is_empty():
		await get_tree().physics_frame
	_check(chalk.get_shields().is_empty(), "the ghost's lunge breaks the shield")
	_check(player.stun_count == stuns_before, "the shield saves the player from that lunge")
	ghost.queue_free()
