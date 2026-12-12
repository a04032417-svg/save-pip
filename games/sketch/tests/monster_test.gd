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

## SS-F7a (owner #10): every island keeps the shared play spine on its own coastline.
## SS-F8a (owner #12): the Knight shrugs off the first catch of a raid, not the second.
func _knight_checks() -> void:
	var stuns := player.stun_count
	player.visual_slot = SketchHeroes.KNIGHT
	player.steady_used = false
	player.trigger_monster_catch()
	var shrugged := player.stun_count == stuns and player.steady_used and not player.is_stunned
	player.trigger_monster_catch()
	await get_tree().create_timer(0.5).timeout
	_check(shrugged and player.stun_count == stuns + 1, "the Knight shrugs off the first catch only (%d -> %d)" % [stuns, player.stun_count])
	player.visual_slot = SketchHeroes.MAGE

func _island_shape_checks() -> void:
	var outlines := {}
	for id: String in ["sunbreak_cove", "ram_ridge", "lantern_marsh"]:
		var island := SketchIsland.new()
		island.variant = id
		add_child(island)
		await get_tree().process_frame
		var off := []
		for spot: Vector2 in SketchIsland.REQUIRED_SPOTS:
			if not island._on_land(spot):
				off.append(spot)
		_check(off.is_empty(), "%s: every chest, monster, anchor, spawn and sign spot is on land %s" % [id, off])
		_check(not island._on_land(Vector2(0, 0)) and not island._on_land(Vector2(15, 0)), "%s: both chalk gaps are open water" % id)
		_check(island._on_land(Vector2(-2.7, 0)) and island._on_land(Vector2(2.7, 0)) and island._on_land(Vector2(12.8, 0))
			and island._on_land(Vector2(17.2, 0)) and island._on_land(Vector2(30.8, 0)), "%s: both gap edges and the dock edge are land" % id)
		outlines[id] = island.outlines.duplicate()
		island.queue_free()
		await get_tree().process_frame
	_check(outlines["ram_ridge"] != outlines["sunbreak_cove"] and outlines["lantern_marsh"] != outlines["sunbreak_cove"]
		and outlines["ram_ridge"] != outlines["lantern_marsh"], "the three islands have different coastlines")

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
	player.visual_slot = SketchHeroes.MAGE # SS-F8a: a Knight would shrug off the first catch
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
	await _frog_checks()
	await _crab_checks()
	await _island_shape_checks()
	await _knight_checks()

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
	# SS-F1b (Codex #49): the catch reaches players on the ghost's own level only.
	var wait_start := Time.get_ticks_msec()
	while player.is_stunned and Time.get_ticks_msec() - wait_start < 4000:
		await get_tree().physics_frame
	ghost.set_physics_process(false)
	ghost.global_position = Vector3(player.global_position.x + 0.5, player.global_position.y + BogGhost.HOVER, player.global_position.z)
	var same_level: Variant = ghost._player_within(BogGhost.CATCH_RADIUS)
	ghost.global_position.y += 2.5
	var below: Variant = ghost._player_within(BogGhost.CATCH_RADIUS)
	_check(same_level == player and below == null, "the ghost cannot catch a player on another level (%s / %s)" % [same_level, below])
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

func _make_frog(at: Vector3) -> MarshFrog:
	var frog: MarshFrog = load("res://m3/marsh_frog.gd").new()
	frog.players_root = players
	frog.chalk_ref = chalk
	frog.loot_root = world
	world.add_child(frog)
	frog.global_position = at
	return frog

func _wait_tongue(frog: MarshFrog, seconds: float) -> int:
	var before := frog.tongues
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < int(seconds * 1000.0) and frog.tongues == before:
		await get_tree().physics_frame
	return frog.tongues - before

func _frog_checks() -> void:
	chalk.cooldowns.clear()
	for s in chalk.get_shields():
		s.free()
	player.global_position = Vector3(-6, 1.0, 0)
	await _frames(0.4)
	var frog := _make_frog(Vector3(-11, 0.3, 0))
	# Telegraph, then a direct hit pulls the player in without a catch.
	var stuns := player.stun_count
	var inflate_at := -1
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < 3000 and frog.tongues == 0:
		await get_tree().physics_frame
		if frog.state == MarshFrog.State.INFLATE and inflate_at < 0:
			inflate_at = Time.get_ticks_msec()
	var tongue_at := Time.get_ticks_msec()
	_check(inflate_at >= 0 and tongue_at - inflate_at >= int(MarshFrog.INFLATE_SECONDS * 1000.0) - 40, "the frog inflates for the full warning time before its tongue")
	_check(frog.pulls == 1, "the tongue hits a player standing in its line")
	await _frames(0.8)
	_check(player.stun_count == stuns, "the tongue pulls but does not catch")
	var gap := _flat(player.global_position, frog.global_position)
	_check(gap >= MarshFrog.PULL_STOP - 0.6 and gap <= MarshFrog.PULL_STOP + 0.8, "the pull stops short of the frog (%.2f m)" % gap)

	# SS-F1b (Codex #50): rock between the frog and the player stops the tongue.
	player.global_position = Vector3(-6, 1.0, 0)
	var los_wall := StaticBody3D.new()
	los_wall.collision_layer = 1
	var los_shape := CollisionShape3D.new()
	var los_box := BoxShape3D.new()
	los_box.size = Vector3(0.6, 3.0, 3.0)
	los_shape.shape = los_box
	los_wall.add_child(los_shape)
	world.add_child(los_wall)
	los_wall.global_position = Vector3(-8.5, 1.0, 0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var blocked := not frog._clear_line(player)
	los_wall.queue_free()
	await get_tree().physics_frame
	await get_tree().physics_frame
	_check(blocked and frog._clear_line(player), "a wall between the frog and the player blocks the tongue")

	# A sidestep during the locked last moment dodges the tongue.
	frog.queue_free()
	await _frames(0.2)
	player.global_position = Vector3(-6, 1.0, 0)
	await _frames(0.3)
	frog = _make_frog(Vector3(-11, 0.3, 0))
	var locked := false
	start = Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < 3000 and frog.tongues == 0:
		await get_tree().physics_frame
		if frog.state == MarshFrog.State.INFLATE and frog.inflate_left <= MarshFrog.AIM_LOCK_SECONDS - 0.05 and not locked:
			locked = true
			player.global_position = Vector3(-6, 1.0, 2.5)
	_check(locked and frog.tongues == 1 and frog.pulls == 0, "a sidestep during the aim lock dodges the tongue")
	frog.queue_free()
	await _frames(0.2)

	# A shield blocks the tongue and breaks.
	player.global_position = Vector3(-6, 1.0, 0)
	await _frames(0.3)
	chalk.cooldowns.clear()
	chalk.validate_and_spawn_stroke(1, _circle(Vector3(-6, 0, 0), 1.2, 16))
	await get_tree().physics_frame
	frog = _make_frog(Vector3(-11, 0.3, 0))
	await _wait_tongue(frog, 3.0)
	_check(frog.blocked == 1 and frog.pulls == 0 and chalk.get_shields().is_empty(), "a shield blocks the tongue and breaks")
	frog.queue_free()
	await _frames(0.2)

	# A decoy draws the aim away from the player.
	chalk.cooldowns.clear()
	chalk.validate_and_spawn_stroke(1, PackedVector3Array([Vector3(-11, 0, 4), Vector3(-11.2, 0, 4)]))
	await get_tree().physics_frame
	frog = _make_frog(Vector3(-11, 0.3, 0))
	await _wait_tongue(frog, 3.0)
	_check(frog.decoy_hits == 1 and frog.pulls == 0, "a decoy draws the tongue away from the player")
	frog.queue_free()
	await _frames(0.2)

	# A shield placed between the frog and the player blocks the tongue on its way.
	player.global_position = Vector3(-6, 1.0, 0)
	await _frames(0.3)
	chalk.cooldowns.clear()
	chalk.validate_and_spawn_stroke(1, _circle(Vector3(-8.5, 0, 0), 1.0, 16))
	await get_tree().physics_frame
	frog = _make_frog(Vector3(-11, 0.3, 0))
	var flashes := frog.tongue_flash
	await _wait_tongue(frog, 3.0)
	_check(frog.blocked == 1 and frog.pulls == 0 and frog.tongue_flash == flashes + 1, "a shield between frog and player stops the tongue on its path")
	frog.queue_free()
	await _frames(0.2)

	# Out of range or behind the frog: no tongue hit.
	player.global_position = Vector3(-3, 1.0, 0)
	await _frames(0.3)
	frog = _make_frog(Vector3(-11, 0.3, 0))
	await _frames(1.5)
	_check(frog.tongues == 0 and frog.pulls == 0, "a player beyond the tongue's range is ignored")
	frog.queue_free()
	await _frames(0.2)

	# A decoy that vanishes mid-inflate hands the aim on with the full warning again.
	player.global_position = Vector3(-6, 1.0, 0)
	await _frames(0.3)
	chalk.cooldowns.clear()
	chalk.validate_and_spawn_stroke(1, PackedVector3Array([Vector3(-11, 0, 4), Vector3(-11.2, 0, 4)]))
	await get_tree().physics_frame
	frog = _make_frog(Vector3(-11, 0.3, 0))
	await _frames(0.4)
	for d in chalk.get_decoys():
		d.queue_free()
	var swapped := Time.get_ticks_msec()
	await _wait_tongue(frog, 3.0)
	_check(Time.get_ticks_msec() - swapped >= int(MarshFrog.INFLATE_SECONDS * 1000.0) - 60, "when the lure vanishes the player still gets the full warning")
	frog.queue_free()
	await _frames(2.2)

	# A wall between the player and the stop point ends the pull safely.
	player.global_position = Vector3(-5, 1.0, 0)
	await _frames(0.3)
	var wall := StaticBody3D.new()
	wall.collision_layer = 1
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.4, 4, 3)
	shape.shape = box
	wall.add_child(shape)
	world.add_child(wall)
	wall.global_position = Vector3(-8, 2, 0)
	await get_tree().physics_frame
	frog = _make_frog(Vector3(-11, 0.3, 0))
	await _wait_tongue(frog, 3.0)
	await _frames(1.0)
	_check(not player.is_hooking() and player.global_position.x > -8.0, "a wall ends the tongue pull without passing through")
	wall.queue_free()
	frog.queue_free()
	player.global_position = Vector3(-6, 1.0, 0)
	await _frames(0.4)

	# A carried prize is dropped where the player stood, then the player is pulled.
	for d in chalk.get_decoys():
		d.free()
	var chest := TreasureChest.new()
	world.add_child(chest)
	chest.global_position = player.global_position
	chest.pickup(player)
	await _frames(0.2)
	var stood := player.global_position
	frog = _make_frog(Vector3(-11, 0.3, 0))
	await _wait_tongue(frog, 3.0)
	await _frames(0.6)
	_check(frog.pulls == 1 and not player.is_carrying and chest.carrier_path.is_empty(), "the pulled player drops the prize")
	_check(_flat(chest.global_position, stood) < 1.0, "the prize stays where the player stood, within reach")
	frog.queue_free()
	chest.queue_free()

## SS-N9: the Snapper Crab warns, then snips an unguarded bridge; a guard makes it duck; one at a time.
func _crab_bridge(gap: int) -> ChalkBridge:
	var bridge := ChalkBridge.new()
	chalk.add_child(bridge)
	bridge.configure(SketchIsland.GAPS[gap][0] + Vector3(-0.3, 0, 0), SketchIsland.GAPS[gap][1] + Vector3(0.3, 0, 0))
	return bridge

func _make_crab(gap: int) -> SnapperCrab:
	var crab: SnapperCrab = load("res://m3/snapper_crab.gd").new()
	crab.setup(SketchIsland.GAPS[gap][0], SketchIsland.GAPS[gap][1])
	crab.players_root = players
	crab.chalk_ref = chalk
	world.add_child(crab)
	crab.set_physics_process(false) # driven by hand below
	return crab

func _crab_checks() -> void:
	for old in chalk.get_bridges():
		old.free()
	var bridge := _crab_bridge(0)
	var crab := _make_crab(0)
	player.global_position = Vector3(-10, 1.0, 6) # far from the crossing
	crab.timer = 0.0
	crab.step(0.016)
	_check(crab.state == SnapperCrab.State.WARN and crab.target == bridge, "the crab goes for the unguarded bridge over its gap")
	crab.step(SnapperCrab.WARN_SECONDS - 0.2)
	_check(not bridge.is_queued_for_deletion(), "the crab warns for the whole warning time first")
	crab.step(0.3)
	_check(bridge.is_queued_for_deletion() and crab.snips == 1, "an unguarded bridge is snipped")
	await get_tree().process_frame
	var guarded := _crab_bridge(0)
	crab._back_to_wait(0.0)
	crab.step(0.016)
	player.global_position = SketchIsland.GAPS[0][0] + Vector3(-0.5, 1.0, 0) # at the bank by the crossing
	crab.step(0.1)
	crab.step(SnapperCrab.WARN_SECONDS)
	_check(crab.state == SnapperCrab.State.DUCK and crab.ducks == 1 and not guarded.is_queued_for_deletion(), "a player by the crossing makes the crab duck and the bridge stays")
	player.global_position = Vector3(-10, 1.0, 6)
	crab.state = SnapperCrab.State.WARN
	var other_bridge := _crab_bridge(1)
	var other := _make_crab(1)
	other.timer = 0.0
	other.step(0.016)
	_check(other.state == SnapperCrab.State.WAIT and not other_bridge.is_queued_for_deletion(), "only one crab warns at a time")
	crab.queue_free()
	other.queue_free()
	for b in chalk.get_bridges():
		b.queue_free()
	await get_tree().process_frame
