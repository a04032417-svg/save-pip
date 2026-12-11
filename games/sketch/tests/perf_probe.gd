extends Node
## SS-N27 (owner's negatives #27): where the CPU goes in a solo raid. Runs the real title, starts a solo
## raid with the three bot friends, then switches off one node at a time and measures how much CPU time
## per frame (process + physics) that saves. Headless: the renderer costs nothing here, so only scripts
## and physics are measured. Usage: godot --headless --path games/sketch res://tests/perf_probe.tscn

const FRAMES := 240

var entry: Node

func _ready() -> void:
	Engine.max_fps = 60
	entry = load("res://m3/entry.tscn").instantiate()
	add_child(entry)
	_run.call_deferred()

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func _measure() -> Vector2:
	var p := 0.0
	var q := 0.0
	for i in FRAMES:
		await get_tree().process_frame
		p += Performance.get_monitor(Performance.TIME_PROCESS)
		q += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)
	return Vector2(p, q) * (1000.0 / FRAMES)

func _run() -> void:
	while Lobby.local_save_loading:
		await get_tree().process_frame
	Lobby.start_solo_raid(0, 0)
	var start := Time.get_ticks_msec()
	while (entry.game == null or not is_instance_valid(entry.game) or entry.game.get("island_round") == null) and Time.get_ticks_msec() - start < 20000:
		await get_tree().process_frame
	await _frames(240) # let the bots get going
	var base := await _measure()
	print("[PERF] base process %.2f ms, physics %.2f ms" % [base.x, base.y])
	var candidates: Array[Node] = []
	for child in entry.game.get_children():
		candidates.append(child)
	for child in entry.get_children():
		if child != entry.game:
			candidates.append(child)
	for name in ["Touch", "Feel", "Music", "Portal", "Feats", "Prefs"]:
		var auto := get_node_or_null("/root/" + name)
		if auto != null:
			candidates.append(auto)
	var rows := []
	for node in candidates:
		if not is_instance_valid(node):
			continue
		var before := node.process_mode
		node.process_mode = Node.PROCESS_MODE_DISABLED
		var without := await _measure()
		node.process_mode = before
		rows.append([base.x + base.y - without.x - without.y, node.name, node.get_class()])
	rows.sort_custom(func(a, b): return a[0] > b[0])
	for row in rows.slice(0, 12):
		print("[PERF] %-22s %-16s saves %.2f ms/frame" % [row[1], row[2], row[0]])
	get_tree().quit(0)
