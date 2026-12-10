extends Node
## Headless check of host-side stroke recognition and validation (SS-M3 slice 2).
## Run: godot --headless --path games/sketch res://tests/stroke_test.tscn

var failures: Array[String] = []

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

func _run() -> void:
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
	_check(StrokeShape.classify(_line(Vector3(-6, 0, 0), Vector3(6, 0, 0), 8), gap_tags).kind == "", "bridge longer than the span limit is rejected")
	_check(StrokeShape.classify(_circle(Vector3.ZERO, 1.2, 16), floor_tags).kind == "shield", "round loop is a shield")
	var squashed := PackedVector3Array()
	for p in _circle(Vector3.ZERO, 1.2, 16):
		squashed.append(Vector3(p.x * 2.2, 0, p.z * 0.4))
	_check(StrokeShape.classify(squashed, floor_tags).kind == "", "flat oval is not a shield")
	_check(StrokeShape.classify(PackedVector3Array([Vector3.ZERO, Vector3(0.2, 0, 0)]), floor_tags).kind == "decoy", "tap on ground is a decoy")
	_check(StrokeShape.classify(PackedVector3Array([Vector3.ZERO, Vector3(0.2, 0, 0)]), {"start": "gap"}).kind == "", "tap over a gap is rejected")
	var zig := PackedVector3Array()
	for i in 8:
		zig.append(Vector3(i * 0.5, 0, 0.8 if i % 2 else -0.8))
	_check(StrokeShape.classify(zig, floor_tags).kind == "", "zigzag is rejected")
	var too_many := PackedVector3Array()
	too_many.resize(StrokeShape.MAX_POINTS + 1)
	_check(StrokeShape.classify(too_many, floor_tags).kind == "", "more than 64 points is rejected")
	_check(StrokeShape.classify(PackedVector3Array([Vector3(NAN, 0, 0), Vector3.ONE]), floor_tags).kind == "", "non-finite points are rejected")
	var noisy := _line(Vector3(-3, 0, 0), Vector3(3, 0, 0), 40)
	for i in noisy.size():
		noisy[i].z += 0.03 * sin(i)
	var simple := StrokeShape.simplify(noisy)
	_check(simple.size() <= 4 and simple[0] == noisy[0] and simple[-1] == noisy[-1], "simplify keeps the ends and drops jitter")

func _host_checks() -> void:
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
	var shield := chalk.validate_and_spawn_stroke(1, _circle(Vector3(-6, 0, -3), 1.2, 16))
	_check(shield.kind == "shield" and shield.spawned, "host builds a shield from a loop")
	var decoy := chalk.validate_and_spawn_stroke(1, PackedVector3Array([Vector3(-5, 0, -5), Vector3(-5.2, 0, -5)]))
	_check(decoy.kind == "decoy" and decoy.spawned, "host places a decoy from a tap")
	var flat := chalk.validate_and_spawn_stroke(1, _line(Vector3(-12, 0, -4), Vector3(-7, 0, -4), 6))
	_check(flat.kind == "" and not flat.spawned, "flat line on solid ground builds nothing")
	await get_tree().process_frame

	_check(chalk.get_bridges().size() == 1, "one bridge in the world")
	_check(chalk.get_ramps().size() == 1, "one ramp in the world")
	_check(chalk.get_shields().size() == 1, "one shield in the world")
	_check(chalk.get_decoys().size() == 1, "one decoy in the world")
	_check(chalk.absorb_catch(Vector3(-6, 0.5, -3)), "shield absorbs a catch inside it")
	_check(not chalk.absorb_catch(Vector3(-6, 0.5, -3)), "a broken shield absorbs nothing more")
	await get_tree().process_frame
	_check(chalk.get_shields().is_empty(), "broken shield is removed")
	world.queue_free()
	await get_tree().process_frame
