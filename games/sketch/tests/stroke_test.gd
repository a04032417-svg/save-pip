extends Node
## Headless check of host-side stroke recognition and validation (SS-M3 slice 2).
## Run: godot --headless --path games/sketch res://tests/stroke_test.tscn

var failures: Array[String] = []

func _ready() -> void:
	_run.call_deferred()

## SS-46 (owner #46): a guest's jump survives a lost packet and never fires twice.
func _jump_loss_checks() -> void:
	# The guest's packets: idle (count 0), the press packet (count 1) is LOST, then two packets carrying
	# count 1 without the press flag, then a second press (count 2) that arrives.
	_check(_jumps([[0, false], [1, false], [1, false], [2, true], [2, false]]) == [false, true, false, true, false],
		"a lost jump press arrives with the next packet, once")
	# Gemini on #50: a late packet (count 1 after 2) neither jumps nor rewinds the count.
	_check(_jumps([[0, false], [2, true], [1, true], [2, false]]) == [false, true, false, false], "a reordered late packet never double-jumps")
	_check(PlayerCharacter.jump_edge(-1, 7, true) == Vector2i(1, 7) and PlayerCharacter.jump_edge(-1, 7, false) == Vector2i(0, 7),
		"a rejoining player's first packet sets the count and keeps its own press")
	_check(PlayerCharacter.jump_edge(900, 0, false) == Vector2i(0, 0), "a restarted counter becomes the new baseline without a jump")

func _jumps(stream: Array) -> Array:
	var last := -1
	var out := []
	for packet: Array in stream:
		var edge := PlayerCharacter.jump_edge(last, packet[0], packet[1])
		out.append(edge.x == 1)
		last = edge.y
	return out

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

func _oval(center: Vector3, yaw: float = 0.0) -> PackedVector3Array:
	var points := PackedVector3Array()
	for i in 25:
		var angle := TAU * i / 24.0
		points.append(center + Vector3(cos(angle) * 1.65, 0, sin(angle) * 0.53).rotated(Vector3.UP, yaw))
	return StrokeShape.simplify(points)

func _chevron(center: Vector3) -> PackedVector3Array:
	return PackedVector3Array([center + Vector3(-1.05, 0, -0.82), center, center + Vector3(-1.05, 0, 0.82)])

func _run() -> void:
	_jump_loss_checks()
	_unit_checks()
	await _host_checks()
	print("[STROKE] %s (%d failures)" % ["PASS" if failures.is_empty() else "FAIL", failures.size()])
	get_tree().quit(0 if failures.is_empty() else 1)

func _unit_checks() -> void:
	var floor_tags := {"start": "floor", "end": "floor", "mid": "floor", "center": "floor"}
	var gap_tags := {"start": "floor", "end": "floor", "mid": "gap", "center": "gap"}
	_check(StrokeShape.classify(_line(Vector3(-3, 0, 0), Vector3(3, 0, 0), 8), gap_tags).kind == "bridge", "straight line over a gap is a bridge")
	_check(StrokeShape.classify(_line(Vector3(-3, 0, 0), Vector3(3, 0, 0), 8), floor_tags).kind == "", "flat line without a gap is rejected")
	_check(StrokeShape.classify(_line(Vector3(0, 0, 0), Vector3(0, 1.2, 3), 8), floor_tags).kind == "ramp", "rising line onto a ledge is a ramp")
	_check(StrokeShape.classify(_line(Vector3(0, 0, 0), Vector3(0, 3.5, 3), 8), floor_tags).kind == "", "ledge too high for a ramp is rejected")
	var toward_ledge := PackedVector3Array([Vector3(-8, 0, 9), Vector3(-8, 0, 8), Vector3(-8, 0, 7), Vector3(-8, 0, 6.5),
		Vector3(-8, 0.6, 6.5), Vector3(-8, 1.2, 6.5), Vector3(-8, 1.2, 6.0), Vector3(-8, 1.2, 5.5)])
	_check(StrokeShape.classify(toward_ledge, floor_tags).kind == "ramp", "straight drag that traces ground, wall and ledge top is still a ramp")
	var steep := StrokeShape.classify(_line(Vector3(0, 0, 0), Vector3(0, 2.6, 1.5), 8), floor_tags)
	_check(steep.kind == "" and steep.reason == "ramp is too steep to walk", "ramp steeper than the walkable floor angle is rejected")
	_check(StrokeShape.classify(_line(Vector3(-6, 0, 0), Vector3(6, 0, 0), 8), gap_tags).kind == "", "bridge longer than the span limit is rejected")
	_check(StrokeShape.classify(_circle(Vector3.ZERO, 1.2, 16), floor_tags).kind == "shield", "round loop is a shield")
	var oval := _oval(Vector3.ZERO, PI * 0.41)
	var slick := StrokeShape.classify(oval, floor_tags)
	_check(slick.kind == "slick" and slick.radii.x > slick.radii.y * 2.0, "rotated oval makes an oriented slick")
	_check(StrokeShape.classify(oval, gap_tags).kind == "", "slick without a floor is rejected")
	var spring := StrokeShape.classify(_chevron(Vector3.ZERO), floor_tags)
	_check(spring.kind == "spring" and spring.axis.is_equal_approx(Vector2.RIGHT), "V makes a spring aimed at its tip")
	_check(StrokeShape.classify(_chevron(Vector3.ZERO), gap_tags).kind == "", "spring without a floor is rejected")
	_check(StrokeShape.classify(_circle(Vector3.ZERO, 0.5, 14), floor_tags).kind == "lantern", "small round loop is a lantern")
	var between := StrokeShape.classify(_circle(Vector3.ZERO, 0.8, 16), floor_tags)
	_check(between.kind == "" and between.reason == "loop size is between a lantern and a shield", "loop between lantern and shield size is rejected, not guessed")
	var anchor_tags := {"start": "floor", "end": "floor", "mid": "floor", "end_anchor": true, "anchor_position": Vector3(6, 1.6, 0)}
	var hook := StrokeShape.classify(_line(Vector3(0, 0, 0), Vector3(6, 0, 0), 6), anchor_tags)
	_check(hook.kind == "hook" and hook.anchor == Vector3(6, 1.6, 0), "straight line ending on an anchor is a hook to its ring")
	_check(StrokeShape.classify(_line(Vector3(0, 0, 0), Vector3(13, 0, 0), 6), anchor_tags).kind == "", "hook longer than its reach is rejected")
	var squashed := PackedVector3Array()
	for p in _circle(Vector3.ZERO, 1.2, 16):
		squashed.append(Vector3(p.x * 2.2, 0, p.z * 0.4))
	_check(StrokeShape.classify(squashed, floor_tags).kind == "", "flat oval is not a shield")
	_check(StrokeShape.classify(PackedVector3Array([Vector3.ZERO, Vector3(0.2, 0, 0)]), floor_tags).kind == "decoy", "tap on ground is a decoy")
	_check(StrokeShape.classify(PackedVector3Array([Vector3.ZERO, Vector3(0.2, 0, 0)]), {"start": "gap"}).kind == "", "tap over a gap is rejected")
	var scattered := PackedVector3Array()
	for i in 17:
		var t := TAU * float((i * 7) % 16) / 16.0
		scattered.append(Vector3(cos(t) * 1.2, 0, sin(t) * 1.2))
	scattered[-1] = scattered[0]
	_check(StrokeShape.classify(scattered, floor_tags).kind == "", "scattered points around a centre are not a shield")
	var zig := PackedVector3Array()
	for i in 8:
		zig.append(Vector3(i * 0.5, 0, 0.8 if i % 2 else -0.8))
	_check(StrokeShape.classify(zig, floor_tags).kind == "", "zigzag is rejected")
	var too_many := PackedVector3Array()
	too_many.resize(StrokeShape.MAX_POINTS + 1)
	_check(StrokeShape.classify(too_many, floor_tags).kind == "", "more than 64 points is rejected")
	_check(StrokeShape.classify(PackedVector3Array([Vector3(NAN, 0, 0), Vector3.ONE]), floor_tags).kind == "", "non-finite points are rejected")
	var start := Vector3(-2.7, 0, 0)
	var eye := Vector3(-6, 6, 0)
	var toward_gap := (Vector3(0, 0, 0) - eye).normalized()
	var wall_hit := {"position": Vector3(2.5, -3, -3.7)}
	var over_gap := StrokeShape.drawing_point(wall_hit, start, eye, toward_gap)
	_check(over_gap.is_equal_approx(Vector3(0, 0, 0)), "a sample that falls into the gap is projected to the start height")
	_check(StrokeShape.drawing_point({}, start, eye, toward_gap).is_equal_approx(Vector3(0, 0, 0)), "a sample with no hit is projected to the start height")
	var ledge_hit := {"position": Vector3(-8, 1.2, 4.5)}
	_check(StrokeShape.drawing_point(ledge_hit, start, eye, toward_gap) == ledge_hit.position, "a sample on higher ground is kept")
	var ledge_top := Vector3(-8, 1.2, 5)
	var below := {"position": Vector3(-8, 0, 1.5), "normal": Vector3.UP}
	_check(StrokeShape.drawing_point(below, ledge_top, eye, toward_gap) == below.position, "ground below a ledge is kept so ramps can be drawn downhill")
	var deep_floor := {"position": Vector3(0, -11, 0), "normal": Vector3.UP}
	_check(StrokeShape.drawing_point(deep_floor, start, eye, toward_gap).is_equal_approx(Vector3(0, 0, 0)), "a floor far below the start is still treated as a gap")
	var wall := {"position": Vector3(2.5, -1, 0), "normal": Vector3.LEFT}
	_check(StrokeShape.drawing_point(wall, start, eye, toward_gap).is_equal_approx(Vector3(0, 0, 0)), "a wall below the start is projected, not kept")
	var drawn := PackedVector3Array([start])
	for x: float in [-1.0, 0.0, 1.0]:
		var dir := (Vector3(x, 0, 0) - eye).normalized()
		drawn.append(StrokeShape.drawing_point({"position": Vector3(x, -9, 0)}, start, eye, dir))
	drawn.append(Vector3(2.7, 0, 0))
	_check(StrokeShape.classify(StrokeShape.simplify(drawn), {"start": "floor", "end": "floor", "mid": "gap"}).kind == "bridge", "a drag across the gap with deep cursor hits still makes a bridge")
	var noisy := _line(Vector3(-3, 0, 0), Vector3(3, 0, 0), 40)
	for i in noisy.size():
		noisy[i].z += 0.03 * sin(i)
	var simple := StrokeShape.simplify(noisy)
	_check(simple.size() <= 4 and simple[0] == noisy[0] and simple[-1] == noisy[-1], "simplify keeps the ends and drops jitter")
	# SS-N28 (owner's negatives #28): a thumb on a small phone wobbles, bows the line and misses the
	# ends a little; such a stroke over the gap must still be a bridge (fixed seed, 30 tries).
	var rng := RandomNumberGenerator.new()
	rng.seed = 28
	var thumb_ok := 0
	for attempt in 30:
		var from := Vector3(-3.0 + rng.randf_range(-0.3, 0.3), 0, rng.randf_range(-0.3, 0.3))
		var to := Vector3(3.0 + rng.randf_range(-0.3, 0.3), 0, rng.randf_range(-0.3, 0.3))
		var bow := rng.randf_range(-0.45, 0.45)
		var thumb := _line(from, to, 24)
		for i in thumb.size():
			var t := float(i) / (thumb.size() - 1)
			thumb[i].z += bow * sin(t * PI) + rng.randf_range(-0.12, 0.12)
		if StrokeShape.classify(StrokeShape.simplify(thumb), gap_tags).kind == "bridge":
			thumb_ok += 1
	_check(thumb_ok == 30, "a wobbly, bowed thumb stroke over the gap is still a bridge (%d/30)" % thumb_ok)

func _host_checks() -> void:
	# Run as a real ENet host so host-only timers (shield and decoy lifetimes) tick.
	_check(Net.start_host(24611), "test host is listening")
	var world := Node3D.new()
	add_child(world)
	var level := CanyonLevel.new()
	world.add_child(level)
	var ledge := StaticBody3D.new()
	ledge.collision_layer = 1
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(3, 1.2, 3)
	shape.shape = box
	ledge.add_child(shape)
	ledge.position = Vector3(-8, 0.6, 5)
	world.add_child(ledge)
	var chalk := ChalkSystem.new()
	world.add_child(chalk)
	chalk.setup(level)
	var players := Node3D.new()
	world.add_child(players)
	chalk.players_root = players
	var drawer := Node3D.new()
	drawer.name = "Player_1"
	players.add_child(drawer)
	drawer.position = Vector3(-4, 0.5, 0)
	for i in 3:
		await get_tree().physics_frame

	var here := drawer.global_position
	_check(chalk.preview_stroke(_line(Vector3(-2.7, 0, 0), Vector3(2.7, 0, 0), 6), here, 1000) == "bridge", "preview shows a bridge before release")
	_check(chalk.preview_stroke(_circle(Vector3(-6, 0, -3), 1.2, 16), here, 1000) == "shield", "preview shows a shield for a loop")
	_check(chalk.preview_stroke(_line(Vector3(-8, 0, -6), Vector3(-17, 0, -6), 6), here, 1000) == "", "preview marks an out-of-reach stroke invalid")
	chalk._local_sent["bridge"] = 1000
	_check(chalk.preview_stroke(_line(Vector3(-2.7, 0, 0), Vector3(2.7, 0, 0), 6), here, 1500) == "cooling", "preview shows recharging inside the bridge cooldown")
	_check(chalk.preview_stroke(_line(Vector3(-2.7, 0, 0), Vector3(2.7, 0, 0), 6), here, 2100) == "bridge", "preview clears after the cooldown")
	var missing := []
	for kind: String in ["bridge", "decoy", "shield", "ramp", "slick", "spring", "lantern", "hook"]:
		if chalk.cooldown_for(kind) <= 0.0:
			missing.append(kind)
	_check(missing.is_empty(), "SS-F1: the stroke preview knows the cooldown of every gadget (missing: %s)" % [missing])
	# Holding still: the hint must still clear when the cooldown runs out, and follow the drawer's reach.
	chalk.chalk_stroke = _line(Vector3(-2.7, 0, 0), Vector3(2.7, 0, 0), 6)
	chalk._preview_dirty = true
	chalk._local_sent["bridge"] = 1000
	_check(chalk.tick_preview(0.016, here, 1500) == "cooling", "held stroke shows recharging during the cooldown")
	_check(chalk.tick_preview(0.016, here, 2100) == "cooling", "hint is not recomputed every frame")
	_check(chalk.tick_preview(0.25, here, 2400) == "bridge", "held stroke flips to bridge when the cooldown ends without new points")
	_check(chalk.tick_preview(0.25, Vector3(-30, 0.5, 0), 2600) == "", "held stroke turns invalid when the drawer walks out of reach")
	chalk.chalk_stroke.clear()
	chalk.reset_preview()
	_check(chalk.preview_kind == "" and chalk._preview_points.is_empty() and chalk._preview_age == 0.0, "ending a stroke clears the cached hint")
	_check(chalk.tick_preview(0.25, here, 2700) == "", "no stale hint after the stroke ends")
	chalk._local_sent.clear()
	_check(chalk.surface_tag(Vector3(-6, 0, 0)) == "floor", "plateau reads as floor")
	_check(chalk.surface_tag(Vector3(0, 0, 0)) == "gap", "canyon gap reads as gap")
	_check(chalk.surface_tag(Vector3(-8, 1.2, 5)) == "floor", "ledge top reads as floor")

	var bridge := chalk.validate_and_spawn_stroke(1, _line(Vector3(-2.7, 0, 0), Vector3(2.7, 0, 0), 6))
	_check(bridge.kind == "bridge" and bridge.spawned, "host builds a bridge across the gap")
	var again := chalk.validate_and_spawn_stroke(1, _line(Vector3(-2.7, 0, 1), Vector3(2.7, 0, 1), 6))
	_check(again.kind == "bridge" and not again.spawned, "bridge cooldown blocks a second bridge")
	var far := chalk.validate_and_spawn_stroke(1, _line(Vector3(12, 0, 0), Vector3(15, 0, 0), 4))
	_check(far.kind == "" and far.reason == "stroke out of reach", "host rejects a stroke far from the drawer")
	var stranger := chalk.validate_and_spawn_stroke(7, _line(Vector3(-2.7, 0, 0), Vector3(2.7, 0, 0), 6))
	_check(stranger.kind == "" and not stranger.spawned, "host rejects a peer without a player")
	var ramp := chalk.validate_and_spawn_stroke(1, _line(Vector3(-8, 0, 1), Vector3(-8, 1.2, 4.5), 6))
	_check(ramp.kind == "ramp" and ramp.spawned, "host builds a ramp onto the ledge")
	_check(absf(float(ramp.high.z) - 3.5) <= 0.11 and is_equal_approx(float(ramp.high.y), 1.2), "ramp top is pulled back to the ledge rim")
	var rim_slope := rad_to_deg(atan2(float(ramp.high.y - ramp.low.y), Vector2(ramp.high.x - ramp.low.x, ramp.high.z - ramp.low.z).length()))
	_check(rim_slope <= StrokeShape.RAMP_MAX_SLOPE_DEG, "ramp to the rim stays walkable")
	var traced := chalk.classify_stroke(PackedVector3Array([Vector3(-3, 0, 5), Vector3(-4.5, 0, 5), Vector3(-6.5, 0, 5),
		Vector3(-6.5, 1.2, 5), Vector3(-7.5, 1.2, 5)]), drawer.global_position)
	_check(traced.kind == "ramp" and absf(float(traced.high.x) + 6.5) <= 0.11, "ramp drawn from another side snaps to that rim")
	var downhill := chalk.classify_stroke(_line(Vector3(-8, 1.2, 5), Vector3(-8, 0, 1), 6), drawer.global_position)
	_check(downhill.kind == "ramp" and absf(float(downhill.high.z) - 3.5) <= 0.11, "ramp drawn downhill from the ledge is built to the rim")
	var short_ramp := chalk.classify_stroke(_line(Vector3(-8, 0, 2.6), Vector3(-8, 1.2, 5.5), 6), drawer.global_position)
	_check(short_ramp.kind == "" and short_ramp.reason == "ramp is too steep to walk", "ramp that would be too steep once pulled to the rim is rejected")
	var shield := chalk.validate_and_spawn_stroke(1, _circle(Vector3(-6, 0, -3), 1.2, 16))
	_check(shield.kind == "shield" and shield.spawned, "host builds a shield from a loop")
	var decoy := chalk.validate_and_spawn_stroke(1, PackedVector3Array([Vector3(-5, 0, -5), Vector3(-5.2, 0, -5)]))
	_check(decoy.kind == "decoy" and decoy.spawned, "host places a decoy from a tap")
	var long_tail := chalk.validate_and_spawn_stroke(1, _line(Vector3(-8, 0, -6), Vector3(-17, 0, -6), 6))
	_check(long_tail.reason == "stroke out of reach", "every point must be within reach, not just the first")
	var floating := chalk.validate_and_spawn_stroke(1, _line(Vector3(-2.7, 1.8, -2), Vector3(2.7, 1.8, -2), 6))
	_check(floating.kind == "" and not floating.spawned, "points floating above the ground build nothing")
	var flat := chalk.validate_and_spawn_stroke(1, _line(Vector3(-12, 0, -4), Vector3(-7, 0, -4), 6))
	_check(flat.kind == "" and not flat.spawned, "flat line on solid ground builds nothing")
	await get_tree().process_frame

	_check(chalk.get_bridges().size() == 1, "one bridge in the world")
	_check(chalk.get_ramps().size() == 1, "one ramp in the world")
	_check(chalk.get_shields().size() == 1, "one shield in the world")
	_check(chalk.get_decoys().size() == 1, "one decoy in the world")
	_check(not chalk.absorb_catch(Vector3(-6, 4.0, -3)), "shield ignores a catch high above it")
	chalk.cooldowns.clear()
	chalk.validate_and_spawn_stroke(1, _circle(Vector3(-9, 0, -3), 1.2, 16))
	chalk.cooldowns.clear()
	chalk.validate_and_spawn_stroke(1, _circle(Vector3(-12, 0, -3), 1.2, 16))
	await get_tree().process_frame
	var centers: Array[Vector3] = []
	for s in chalk.get_shields():
		centers.append(s.position)
	_check(centers.size() == 2 and not centers.has(Vector3(-6, 0, -3)), "third shield replaces the oldest one")
	var oldest := chalk.get_shields()[0]
	oldest.time_left = 0.01
	await get_tree().create_timer(0.1).timeout
	_check(not is_instance_valid(oldest) or oldest.is_queued_for_deletion(), "shield expires after its lifetime")
	for s in chalk.get_shields():
		s.free()
	chalk.cooldowns.clear()
	chalk.validate_and_spawn_stroke(1, _circle(Vector3(-6, 0, -3), 1.2, 16))
	await get_tree().process_frame
	_check(chalk.absorb_catch(Vector3(-6, 0.5, -3)), "shield absorbs a catch inside it")
	_check(not chalk.absorb_catch(Vector3(-6, 0.5, -3)), "a broken shield absorbs nothing more")
	await get_tree().process_frame
	_check(chalk.get_shields().is_empty(), "broken shield is removed")
	await _ground_gadget_checks(world, chalk, players, drawer)
	await _upgrade_checks(chalk)
	await _bridge_cap_checks(chalk, players)
	world.queue_free()
	Net.close_session()
	await get_tree().process_frame


func _ground_gadget_checks(world: Node3D, chalk: ChalkSystem, players: Node3D, drawer: Node3D) -> void:
	drawer.position = Vector3(-8, 0.85, -4)
	var across_edge := chalk.validate_and_spawn_stroke(1, _oval(Vector3(-2.85, 0, -4), PI * 0.5))
	_check(not across_edge.spawned, "host rejects an oval with part of its footprint over the gap")
	var on_slick := Vector3(-8.4, 0, -4)
	var slick := chalk.validate_and_spawn_stroke(1, _oval(on_slick))
	_check(slick.kind == "slick" and slick.spawned, "host places a valid slick")
	_check(not chalk.validate_and_spawn_stroke(1, _oval(on_slick + Vector3.BACK)).spawned, "slick cooldown is authoritative")
	var on_spring := Vector3(-8.4, 0, -1)
	var spring := chalk.validate_and_spawn_stroke(1, _chevron(on_spring))
	_check(spring.kind == "spring" and spring.spawned, "host places a valid spring")
	var raised := _chevron(Vector3(-6.5, 1.0, 1))
	_check(not chalk.validate_and_spawn_stroke(1, raised).spawned, "host rejects a floating spring")
	await get_tree().physics_frame
	_check(chalk.get_ground_gadgets().size() == 2, "only the two approved gadgets spawned")

	var target := PlayerCharacter.new()
	target.visual_slot = SketchHeroes.MAGE # SS-F8a: a Knight would shrug off the first catch
	target.is_bot = true
	target.peer_id = 501
	target.position = Vector3(-5, 0.85, -4)
	players.add_child(target)
	var ram := RollingRam.new()
	ram.chalk = chalk
	ram.players_root = players
	ram.position = Vector3(-12, 0, -4)
	world.add_child(ram)
	_check(await _wait_until(func(): return ram.state == RollingRam.State.WINDUP, 0.4), "ram telegraphs before rolling")
	_check(ram.global_position.is_equal_approx(Vector3(-12, 0, -4)), "ram does not move during windup")
	_check(await _wait_until(func(): return ram.state == RollingRam.State.SKIDDING, 2.0), "rolling ram skids on slick")
	_check(target.stun_count == 0, "slick prevents a direct catch")

	target.position = Vector3(-5, 0.85, -1)
	ram.reset_ram(Vector3(-12, 0, -1))
	_check(await _wait_until(func(): return ram.state == RollingRam.State.BOUNCING, 2.0), "rolling ram bounces on spring")
	_check(await _wait_until(func(): return ram.global_position.y > 0.4, 0.35), "ram visibly leaves the ground")
	_check(await _wait_until(func(): return ram.state == RollingRam.State.RECOVERING, 1.3), "ram recovers after landing")
	_check(target.stun_count == 0, "bouncing ram does not catch the target")

	ram.set_physics_process(false)
	target.position = on_spring + Vector3.UP * 1.02
	_check(await _wait_until(func(): return target.global_position.y > 1.40 and target.velocity.x > 1.0, 1.0),
		"spring launches the grounded player toward the tip")
	var gadget := chalk.get_ground_gadgets("slick")[0]
	gadget.time_left = 0.0
	_check(await _wait_until(func(): return chalk.get_ground_gadgets("slick").is_empty(), 0.4), "slick expires on the host")

	# Without gadgets a direct hit catches; a shield around the target absorbs it instead.
	# (Lane z = -6.5 keeps clear of the test ledge at z 3.5..6.5.)
	for g in chalk.get_ground_gadgets():
		g.free()
	target.global_position = Vector3(-5, 0.85, -6.5)
	target.velocity = Vector3.ZERO
	ram.reset_ram(Vector3(-11, 0, -6.5))
	ram.set_physics_process(true)
	var stuns := target.stun_count
	_check(await _wait_until(func(): return target.stun_count > stuns, 3.0), "an unprotected player in the ram's path is caught")
	await _wait_until(func(): return not target.is_stunned, 1.0)
	target.global_position = Vector3(-5, 0.85, -6.5)
	chalk.cooldowns.clear()
	chalk.validate_and_spawn_stroke(1, _circle(Vector3(-5, 0, -6.5), 1.2, 16))
	await get_tree().physics_frame
	_check(chalk.get_shields().size() == 1, "shield placed around the target")
	ram.reset_ram(Vector3(-11, 0, -6.5))
	stuns = target.stun_count
	_check(await _wait_until(func(): return chalk.get_shields().is_empty(), 3.0), "the ram's hit breaks the shield")
	_check(target.stun_count == stuns, "the shield saves the player from the ram")
	ram.set_physics_process(false)

## SS-F1b (Codex #47, #48): at the bridge cap the oldest FREE bridge makes room; a bridge somebody is
## crossing is never removed, and the drawer is told why nothing was built.
func _bridge_cap_checks(chalk: ChalkSystem, players: Node3D) -> void:
	for b in chalk.get_bridges():
		b.free()
	var spans := []
	for i in chalk.max_bridges:
		var z := 30.0 + 4.0 * i
		spans.append(z)
		chalk.cooldowns.clear()
		chalk._validate_and_spawn_bridge(1, Vector3(-2, 0, z), Vector3(2, 0, z))
		await get_tree().process_frame
	_check(chalk.get_bridges().size() == chalk.max_bridges, "bridge cap filled (%d)" % chalk.get_bridges().size())
	var crossers := []
	for z: float in spans:
		var someone := Node3D.new()
		someone.name = "Crosser_%d" % int(z)
		players.add_child(someone)
		someone.global_position = Vector3(0.3, 0.4, z)
		crossers.append(someone)
	chalk.cooldowns.clear()
	_check(not chalk._validate_and_spawn_bridge(1, Vector3(-2, 0, 60), Vector3(2, 0, 60)) and chalk.last_refusal != "",
		"no bridge is removed while somebody crosses each one")
	await get_tree().process_frame
	_check(chalk.get_bridges().size() == chalk.max_bridges, "all crossed bridges are still there")
	(crossers[1] as Node3D).global_position = Vector3(20, 0.4, 0) # the second bridge is free now
	chalk.cooldowns.clear()
	_check(chalk._validate_and_spawn_bridge(1, Vector3(-2, 0, 60), Vector3(2, 0, 60)), "the free bridge makes room")
	await get_tree().process_frame
	await get_tree().process_frame
	var left := []
	for b in chalk.get_bridges():
		left.append(int(round(b.start_point.z)))
	left.sort()
	_check(left == [int(spans[0]), int(spans[2]), 60], "the crossed bridges stayed, the free one went: %s" % [left])
	_check(ChalkSystem.stroke_note({"kind": "", "reason": "stroke out of reach"}) == "Too far away: draw closer to you", "a far stroke says why")
	_check(ChalkSystem.stroke_note({"kind": "bridge"}) == "Recharging...", "a recharging gadget says so")
	_check(ChalkSystem.stroke_note({"kind": "bridge"}, "someone is on every bridge").begins_with("Can't remove it"), "a refused bridge says why")
	_check(ChalkSystem.stroke_note({"kind": "", "reason": "host required"}) == "", "no note for a client-side miss")
	# Ramps follow the same rule (the ramp cap goes through _spawn_capped).
	var ramp := ChalkRamp.new()
	ramp.low = Vector3(-30, 0, 0)
	ramp.high = Vector3(-30, 1.2, 3)
	(crossers[0] as Node3D).global_position = Vector3(-30.2, 0.7, 1.5)
	var on_ramp := chalk._someone_on_ramp(ramp)
	(crossers[0] as Node3D).global_position = Vector3(-24, 0.7, 1.5)
	_check(on_ramp and not chalk._someone_on_ramp(ramp), "a ramp somebody is on counts as in use")
	ramp.free()
	for c in crossers:
		(c as Node).queue_free()

func _wait_until(predicate: Callable, timeout: float) -> bool:
	var deadline := Time.get_ticks_msec() + int(timeout * 1000.0)
	while not predicate.call() and Time.get_ticks_msec() < deadline:
		await get_tree().physics_frame
	return predicate.call()

## SS-M4: airship upgrades change the gadget they name on the host.
func _upgrade_checks(chalk: ChalkSystem) -> void:
	for s in chalk.get_shields():
		s.free()
	for l in chalk.get_lanterns():
		l.free()
	chalk.apply_tuning(SketchUpgrades.tuning(["lantern_oil", "spare_shield"]))
	for x in [-6.0, -9.0, -12.0]:
		chalk.cooldowns.clear()
		chalk.validate_and_spawn_stroke(1, _circle(Vector3(x, 0, -3), 1.2, 16))
	await get_tree().process_frame
	_check(chalk.get_shields().size() == ChalkSystem.MAX_SHIELDS + 1, "Second shield ring upgrade keeps one more shield")
	chalk.cooldowns.clear()
	var lit := chalk.validate_and_spawn_stroke(1, _circle(Vector3(-9, 0, -6), 0.5, 14))
	await get_tree().process_frame
	var lanterns := chalk.get_lanterns()
	_check(lit.get("spawned", false) and lanterns.size() == 1 and lanterns[0].time_left > ChalkLantern.LIFETIME + 7.0, "Lantern oil upgrade lengthens the lantern")
	chalk.apply_tuning(SketchUpgrades.tuning([]))
	_check(chalk.max_shields == ChalkSystem.MAX_SHIELDS and is_equal_approx(chalk.lantern_lifetime, ChalkLantern.LIFETIME), "base tuning restores the constants")
