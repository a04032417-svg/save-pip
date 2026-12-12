class_name ChalkSystem
extends Node

const MAX_RAFT_POINTS: int = 64
const RAFT_POINT_SPACING: float = 0.16
const MAX_BRIDGES: int = 3
const MAX_DECOYS: int = 2
const BRIDGE_COOLDOWN: float = 1.0
const DECOY_COOLDOWN: float = 1.5
const MIN_BRIDGE_SPAN: float = 2.0
const MAX_BRIDGE_SPAN: float = 9.0
const MAX_SHIELDS: int = 2
const MAX_RAMPS: int = 2
const SHIELD_COOLDOWN: float = 3.0
const RAMP_COOLDOWN: float = 1.5
const STROKE_POINT_SPACING: float = 0.2
const DRAW_RANGE: float = 14.0
const SURFACE_SNAP: float = 0.35
const SHIELD_SCRIPT := preload("res://m3/shield.gd")
const RAMP_SCRIPT := preload("res://m3/ramp.gd")
const GROUND_GADGET := preload("res://m3/ground_gadget.gd")
const GROUND_GADGET_CAP := 2
const GROUND_GADGET_COOLDOWN := 2.0
const LANTERN_SCRIPT := preload("res://m3/lantern.gd")
const ROPE_SCRIPT := preload("res://m3/hook_rope.gd")
const MAX_LANTERNS: int = 2
const LANTERN_COOLDOWN: float = 4.0
## Hooks are a strong escape, so they recharge slowly (Gemini critique).
const HOOK_COOLDOWN: float = 4.0

var spawner: MultiplayerSpawner
var bridge_container: Node3D
var decoy_container: Node3D
var level_ref: CanyonLevel
var players_root: Node3D

enum StrokeInput { NONE, POINTER, TOUCH, JOYPAD }
var _stroke_input := StrokeInput.NONE
var is_dragging_bridge: bool = false
var chalk_stroke := PackedVector3Array()
var _ghost: MeshInstance3D
var _ghost_label: Label
var preview_kind := ""
var _preview_dirty := false
## The hint depends on time (cooldowns) and on where the drawer stands, so it is also refreshed
## at a bounded rate while the stroke is held still; the simplified geometry is cached.
const PREVIEW_REFRESH := 0.2
var _preview_age := 0.0
var _preview_points := PackedVector3Array()
## kind -> Time.get_ticks_msec() when this client last asked the host for it (local cooldown hint only).
var _local_sent: Dictionary = {}
var cooldowns: Dictionary = {}
## Host-side gadget tuning for this round (SS-M4 airship upgrades); starts at the base constants.
var max_bridges := MAX_BRIDGES
var max_shields := MAX_SHIELDS
var lantern_lifetime := ChalkLantern.LIFETIME
var hook_cooldown := HOOK_COOLDOWN
var island_round: Node3D
var raft_stroke := PackedVector3Array()
## SS-F1b: why the last stroke built nothing (host side, for the drawer) and the note on screen.
const NOTE_SECONDS := 1.8
var last_refusal := ""
var last_note := ""
var _note_time := 0.0
var _note_label: Label

func setup(p_level: CanyonLevel) -> void:
	level_ref = p_level
	bridge_container = Node3D.new()
	bridge_container.name = "Bridges"
	add_child(bridge_container)

	decoy_container = Node3D.new()
	decoy_container.name = "Decoys"
	add_child(decoy_container)

	spawner = MultiplayerSpawner.new()
	spawner.name = "ChalkSpawner"
	spawner.spawn_path = NodePath("..")
	spawner.spawn_function = _custom_spawn
	add_child(spawner)

func _custom_spawn(data: Variant) -> Node:
	var dict: Dictionary = data
	var kind: String = dict.get("kind", "")
	if kind == "bridge":
		var b := ChalkBridge.new()
		b.name = dict.get("name", "Bridge_%d" % Time.get_ticks_usec())
		b.configure(dict["start"], dict["end"], 2.4)
		if level_ref != null:
			level_ref.set_gap_bridge_active(true, dict["start"], dict["end"])
		return b
	elif kind == "decoy":
		var d := ChalkDecoy.new()
		d.name = dict.get("name", "Decoy_%d" % Time.get_ticks_usec())
		d.position = dict["pos"]
		return d
	elif kind == "shield":
		var shield: ChalkShield = SHIELD_SCRIPT.new()
		shield.name = dict.get("name", "Shield_%d" % Time.get_ticks_usec())
		shield.configure(dict["center"], dict["radius"])
		return shield
	elif kind == "ramp":
		var ramp: ChalkRamp = RAMP_SCRIPT.new()
		ramp.name = dict.get("name", "Ramp_%d" % Time.get_ticks_usec())
		ramp.configure(dict["low"], dict["high"])
		return ramp
	elif kind == "slick" or kind == "spring":
		var gadget: ChalkGroundGadget = GROUND_GADGET.new()
		gadget.name = dict["name"]
		gadget.configure(dict, players_root)
		return gadget
	elif kind == "lantern":
		var lantern: ChalkLantern = LANTERN_SCRIPT.new()
		lantern.name = dict.get("name", "Lantern_%d" % Time.get_ticks_usec())
		lantern.configure(dict["center"])
		lantern.time_left = float(dict.get("lifetime", ChalkLantern.LIFETIME))
		return lantern
	elif kind == "hook":
		var rope: ChalkHookRope = ROPE_SCRIPT.new()
		rope.name = dict.get("name", "Hook_%d" % Time.get_ticks_usec())
		rope.configure(dict["from"], dict["anchor"])
		return rope
	return Node3D.new()

func _process(delta: float) -> void:
	for k in cooldowns.keys():
		cooldowns[k] = maxf(0.0, float(cooldowns[k]) - delta)
	if _note_time > 0.0:
		_note_time -= delta
		if _note_label != null:
			_note_label.modulate.a = clampf(_note_time / 0.5, 0.0, 1.0)
			_note_label.visible = _note_time > 0.0

	if not _can_sample():
		# An online menu leaves the raid live. Discard any in-progress local stroke.
		_cancel_input_stroke()
		return
	if _stroke_input == StrokeInput.POINTER or _stroke_input == StrokeInput.JOYPAD:
		_sample_input_stroke(_input_cursor(_stroke_input == StrokeInput.JOYPAD))
	if is_dragging_bridge:
		tick_preview(delta, _drawer_position(Net.my_id()), Time.get_ticks_msec())
		_update_ghost()

func _can_sample() -> bool:
	if Net.is_test_mode or Net.island_test or not Net.shot_path.is_empty():
		return false
	if island_round != null and island_round.phase >= island_round.Phase.ESCAPED:
		return false
	return not SketchRaidOverlay.menu_open

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_PAUSED:
		_cancel_input_stroke()

func _input(event: InputEvent) -> void:
	if _stroke_input not in [StrokeInput.POINTER, StrokeInput.JOYPAD] or event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	var joypad := event is InputEventJoypadButton or event is InputEventJoypadMotion
	if joypad != is_joypad_stroke() or not event.is_action_released("draw_bridge"):
		return
	# Finish a captured stroke even if the pointer was released over a HUD control.
	if _can_sample() and not event.is_canceled():
		_end_input_stroke(_input_cursor(joypad))
	else:
		_cancel_input_stroke()
	get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	if not _can_sample() or event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	var joypad := event is InputEventJoypadButton or event is InputEventJoypadMotion
	if event.is_action_pressed("draw_bridge"):
		var source := StrokeInput.JOYPAD if joypad else StrokeInput.POINTER
		_begin_input_stroke(source, _input_cursor(joypad))
	elif event.is_action_pressed("deploy_decoy"):
		_deploy_decoy_at(_input_cursor(joypad))
	elif joypad and event.is_action_pressed("ping"):
		_ping_at(_input_cursor(true))
		get_viewport().set_input_as_handled()

func use_touch_action(action: StringName) -> void:
	if not _can_sample():
		return
	var cursor := get_viewport().get_visible_rect().get_center()
	if action == &"deploy_decoy":
		_deploy_decoy_at(cursor)
	elif action == &"ping":
		_ping_at(cursor)

func _input_cursor(joypad: bool) -> Vector2:
	if joypad and players_root != null:
		var me := players_root.get_node_or_null("Player_%d" % Net.my_id()) as PlayerCharacter
		if me != null and Net.island_mode:
			return me.joypad_aim()
	if joypad:
		return get_viewport().get_visible_rect().get_center()
	return get_viewport().get_mouse_position()

func _deploy_decoy_at(cursor: Vector2) -> void:
	var hit := _raycast_cursor(cursor)
	if not hit.is_empty():
		request_decoy(hit["position"])
		SketchFeats.drew("decoy")

# SS-F6 owns the ping and its replication. Give it the same ground hit and snap target
# it uses for mouse pings, with a screen position suitable for touch or a controller.
func _ping_at(cursor: Vector2) -> void:
	if island_round == null:
		return
	var hit := _raycast_cursor(cursor, 120.0)
	if not hit.is_empty():
		var camera := get_viewport().get_camera_3d()
		Feel.request_ping(Feel.snap_target(island_round.game, camera.project_ray_origin(cursor), hit.position))

func is_joypad_stroke() -> bool:
	return _stroke_input == StrokeInput.JOYPAD

func begin_touch_stroke(cursor: Vector2) -> void:
	_begin_input_stroke(StrokeInput.TOUCH, cursor)

func drag_touch_stroke(cursor: Vector2) -> void:
	if _stroke_input == StrokeInput.TOUCH:
		_sample_input_stroke(cursor)

func end_touch_stroke(cursor: Vector2) -> void:
	if _stroke_input == StrokeInput.TOUCH:
		_end_input_stroke(cursor)

func cancel_touch_stroke() -> void:
	if _stroke_input == StrokeInput.TOUCH:
		_cancel_input_stroke()

func _begin_input_stroke(source: StrokeInput, cursor: Vector2) -> void:
	if _stroke_input != StrokeInput.NONE or not _can_sample():
		return
	var water_hit := _dock_water_cursor(cursor)
	if water_hit.is_finite() and not island_round.raft_drawn:
		_stroke_input = source
		_sample_raft_point(water_hit)
		return
	var hit := _raycast_cursor(cursor)
	if not hit.is_empty():
		_stroke_input = source
		is_dragging_bridge = true
		chalk_stroke.clear()
		reset_preview()
		_sample_stroke_point(hit["position"])

func _sample_input_stroke(cursor: Vector2, released: bool = false) -> void:
	if not raft_stroke.is_empty():
		_sample_raft_point(_dock_water_cursor(cursor), released)
	elif is_dragging_bridge:
		var point := _stroke_cursor(cursor)
		if point.is_finite():
			_sample_stroke_point(point, released)

func _end_input_stroke(cursor: Vector2) -> void:
	_sample_input_stroke(cursor, true)
	if not raft_stroke.is_empty():
		# The host uses its reference height, while the live stroke follows the rising water.
		var outline := PackedVector3Array()
		for point in raft_stroke:
			outline.append(Vector3(point.x, -1.1, point.z))
		island_round.request_raft(outline)
	elif not chalk_stroke.is_empty():
		var simple := StrokeShape.simplify(chalk_stroke)
		var drawer := _drawer_position(Net.my_id())
		var guess := preview_stroke(simple, drawer, Time.get_ticks_msec())
		if guess == "cooling":
			show_note("Recharging...")
		elif guess != "":
			_local_sent[guess] = Time.get_ticks_msec()
			SketchFeats.drew(guess) # SS-F8a: Chalk Master
		else:
			var why := stroke_note(classify_stroke(simple, drawer))
			if not why.is_empty():
				show_note(why)
		request_stroke(simple)
	_cancel_input_stroke()

func _cancel_input_stroke() -> void:
	if _stroke_input == StrokeInput.NONE:
		return
	_stroke_input = StrokeInput.NONE
	is_dragging_bridge = false
	chalk_stroke.clear()
	raft_stroke.clear()
	reset_preview()
	_update_ghost()

func _sample_raft_point(point: Vector3, released: bool = false) -> void:
	if not point.is_finite():
		return
	if not raft_stroke.is_empty():
		var distance := raft_stroke[-1].distance_to(point)
		if distance == 0.0 or (not released and distance <= RAFT_POINT_SPACING):
			return
	if raft_stroke.size() == MAX_RAFT_POINTS:
		# Preserve the start and free room for the rest of the trace.
		var reduced := PackedVector3Array()
		for i in range(0, raft_stroke.size() - 1, 2):
			reduced.append(raft_stroke[i])
		reduced.append(raft_stroke[-1])
		raft_stroke = reduced
	raft_stroke.append(point)

func _stroke_cursor(cursor: Vector2) -> Vector3:
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null or chalk_stroke.is_empty():
		return Vector3.INF
	return StrokeShape.drawing_point(_raycast_cursor(cursor), chalk_stroke[0],
		cam.project_ray_origin(cursor), cam.project_ray_normal(cursor))

func _sample_stroke_point(point: Vector3, released: bool = false) -> void:
	if not chalk_stroke.is_empty():
		var distance := chalk_stroke[-1].distance_to(point)
		if distance == 0.0 or (not released and distance <= STROKE_POINT_SPACING):
			return
	if chalk_stroke.size() == StrokeShape.MAX_POINTS:
		var reduced := PackedVector3Array()
		for i in range(0, chalk_stroke.size() - 1, 2):
			reduced.append(chalk_stroke[i])
		reduced.append(chalk_stroke[-1])
		chalk_stroke = reduced
	chalk_stroke.append(point)
	_preview_dirty = true

## Clears every cached piece of the hint when a stroke ends, is cancelled or starts over.
func reset_preview() -> void:
	preview_kind = ""
	_preview_age = 0.0
	_preview_points = PackedVector3Array()
	_preview_dirty = false

## Recomputes the hint when the stroke changed, or every PREVIEW_REFRESH seconds otherwise.
func tick_preview(delta: float, drawer: Vector3, now_msec: int) -> String:
	_preview_age += delta
	if _preview_dirty:
		_preview_points = StrokeShape.simplify(chalk_stroke)
	if _preview_dirty or _preview_age >= PREVIEW_REFRESH:
		preview_kind = preview_stroke(_preview_points, drawer, now_msec)
		_preview_age = 0.0
	_preview_dirty = false
	return preview_kind

## SS-F1 (Codex #14): every gadget the host can build has a cooldown here, so lantern, hook, slick
## and spring strokes get the same live recognition and "recharging" feedback as the others.
## The recharge the host gives a gadget a peer just built: none in the practice cove (SS-F7c).
func _recharge(peer_id: int, seconds: float) -> float:
	if Net.lobby_enabled and Lobby.practice:
		return 0.0
	return SketchHeroes.cooldown(players_root, peer_id, seconds) # SS-F8a: the Mage recharges faster

func cooldown_for(kind: String) -> float:
	if Net.lobby_enabled and Lobby.practice:
		return 0.0 # SS-F7c: chalk recharges at once in the practice cove
	var cooldowns := {"bridge": BRIDGE_COOLDOWN, "decoy": DECOY_COOLDOWN, "shield": SHIELD_COOLDOWN,
		"ramp": RAMP_COOLDOWN, "slick": GROUND_GADGET_COOLDOWN, "spring": GROUND_GADGET_COOLDOWN,
		"lantern": LANTERN_COOLDOWN, "hook": hook_cooldown}
	return float(cooldowns.get(kind, 0.0))

## Client-side guess of what the host will build, using the same rules on the local copy of the level.
## Returns a gadget kind, "cooling" if this client asked for that kind too recently, or "" if invalid.
func preview_stroke(points: PackedVector3Array, drawer: Vector3, now_msec: int) -> String:
	var result := classify_stroke(points, drawer)
	var kind: String = result.kind
	if kind == "":
		return ""
	var cooldown := cooldown_for(kind)
	if _local_sent.has(kind) and now_msec - int(_local_sent[kind]) < int(cooldown * 1000.0):
		return "cooling"
	return kind

## Local ghost line and gadget name only. The host decides what the stroke becomes.
func _update_ghost() -> void:
	if DisplayServer.get_name() == "headless":
		return
	if _ghost == null:
		_ghost = MeshInstance3D.new()
		_ghost.name = "StrokeGhost"
		_ghost.mesh = ImmediateMesh.new()
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(1, 1, 1, 0.8)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED # ramp strokes are also seen from the side
		_ghost.material_override = mat
		add_child(_ghost)
		var layer := CanvasLayer.new()
		layer.name = "StrokeHint"
		add_child(layer)
		_ghost_label = Label.new()
		_ghost_label.add_theme_font_size_override("font_size", 18)
		_ghost_label.add_theme_constant_override("outline_size", 6)
		_ghost_label.add_theme_color_override("font_outline_color", Color(0.09, 0.19, 0.25))
		layer.add_child(_ghost_label)
	var color: Color = StrokeShape.PREVIEW_COLORS.get(preview_kind, StrokeShape.PREVIEW_COLORS[""])
	(_ghost.material_override as StandardMaterial3D).albedo_color = color
	_ghost_label.text = StrokeShape.PREVIEW_NAMES.get(preview_kind, "") if chalk_stroke.size() >= 1 else ""
	_ghost_label.add_theme_color_override("font_color", color)
	_ghost_label.position = get_viewport().get_mouse_position() + Vector2(18, -26)
	var mesh := _ghost.mesh as ImmediateMesh
	mesh.clear_surfaces()
	if chalk_stroke.size() < 2:
		return
	# A flat chalk ribbon (one-pixel lines vanish at play distance).
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(1, chalk_stroke.size()):
		var a := chalk_stroke[i - 1] + Vector3.UP * 0.1
		var b := chalk_stroke[i] + Vector3.UP * 0.1
		var along := b - a
		along.y = 0.0
		if along.length_squared() < 0.0001:
			continue
		var side := along.normalized().cross(Vector3.UP) * 0.09
		# Clockwise seen from above, which Godot treats as the front face.
		for v in [a - side, b + side, a + side, a - side, b - side, b + side]:
			mesh.surface_add_vertex(v)
	mesh.surface_end()

func _dock_water_cursor(cursor: Vector2) -> Vector3:
	var cam := get_viewport().get_camera_3d()
	if island_round == null or cam == null:
		return Vector3.INF
	var local_player := island_round.game.players_root.get_node_or_null("Player_%d" % Net.my_id()) as PlayerCharacter
	if local_player == null or local_player.global_position.distance_to(SketchIsland.DOCK_CENTER) > 8.0:
		return Vector3.INF
	# SS-F1 (Codex #8): the water (and the raft guide) rise with the tide, so the loop is traced on the
	# water as it is now, not on its starting height.
	var water_y := -1.1
	if island_round.island != null and island_round.island.ocean != null:
		water_y = island_round.island.ocean.global_position.y + 0.12
	var hit: Variant = Plane(Vector3.UP, water_y).intersects_ray(cam.project_ray_origin(cursor), cam.project_ray_normal(cursor))
	if hit == null or absf(hit.x - SketchIsland.RAFT_CENTER.x) > 3.1 or absf(hit.z) > 2.6:
		return Vector3.INF
	return hit

func _raycast_cursor(cursor: Vector2, distance: float = 60.0) -> Dictionary:
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null:
		return {}
	var origin: Vector3 = cam.project_ray_origin(cursor)
	var end: Vector3 = origin + cam.project_ray_normal(cursor) * distance
	var space: PhysicsDirectSpaceState3D = cam.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(origin, end, 1)
	return space.intersect_ray(query)

func request_stroke(points: PackedVector3Array) -> void:
	if Net.is_server_active():
		validate_and_spawn_stroke(1, points)
	else:
		_rpc_request_stroke.rpc_id(1, points)

@rpc("any_peer", "reliable")
func _rpc_request_stroke(points: PackedVector3Array) -> void:
	if not Net.is_server_active():
		return
	validate_and_spawn_stroke(multiplayer.get_remote_sender_id(), points)

## Shared by the host check and the client preview: reach, surface tags, then shape.
func classify_stroke(points: PackedVector3Array, drawer: Vector3) -> Dictionary:
	var clean := StrokeShape.sanitize(points)
	if clean.is_empty():
		return {"kind": "", "reason": "invalid points"}
	if not drawer.is_finite():
		return {"kind": "", "reason": "stroke out of reach"}
	for p in clean:
		if drawer.distance_to(p) > DRAW_RANGE:
			return {"kind": "", "reason": "stroke out of reach"}
	# Ends and loop centre must sit on a surface; the midpoint only asks whether a gap lies below.
	var tags := {
		"start": surface_tag(clean[0], SURFACE_SNAP),
		"end": surface_tag(clean[-1], SURFACE_SNAP),
		"mid": surface_tag((clean[0] + clean[-1]) * 0.5),
		"center": surface_tag(StrokeShape.centroid(clean), SURFACE_SNAP),
	}
	var anchor := anchor_near(clean[-1])
	if anchor != null:
		tags["end_anchor"] = true
		tags["anchor_position"] = anchor.ring_position()
	var result := StrokeShape.classify(clean, tags)
	if result.kind == "ramp":
		# Pull the top of the ramp back to the ledge rim so the slope lands on the ledge
		# instead of running into the ledge's front face.
		var high: Vector3 = _ledge_rim(result.low, result.high)
		var run := Vector2(high.x - result.low.x, high.z - result.low.z).length()
		var rise := high.y - float(result.low.y)
		if run < StrokeShape.RAMP_RUN.x or rad_to_deg(atan2(rise, run)) > StrokeShape.RAMP_MAX_SLOPE_DEG:
			return {"kind": "", "reason": "ramp is too steep to walk"}
		result.high = high
	elif result.kind == "slick" or result.kind == "spring":
		if not _supports_ground_gadget(clean, result):
			return {"kind": "", "reason": "gadget needs level ground"}
	return result

func _supports_ground_gadget(points: PackedVector3Array, gadget: Dictionary) -> bool:
	var center: Vector3 = gadget.center
	if surface_tag(center, SURFACE_SNAP) != "floor":
		return false
	var axis: Vector2 = gadget.axis
	var forward := Vector3(axis.x, 0, axis.y)
	var side := forward.cross(Vector3.UP)
	var radii: Vector2 = gadget.radii
	for point in points:
		if absf(point.y - center.y) > SURFACE_SNAP or surface_tag(point, SURFACE_SNAP) != "floor":
			return false
	for i in 8:
		var angle := i * TAU / 8.0
		var edge := center + forward * cos(angle) * radii.x + side * sin(angle) * radii.y
		if surface_tag(edge, SURFACE_SNAP) != "floor":
			return false
	return true

## Walks from the ramp's top point back toward its foot and returns the last point still on the ledge top.
func _ledge_rim(low: Vector3, high: Vector3) -> Vector3:
	var flat := Vector3(low.x - high.x, 0.0, low.z - high.z)
	var length := flat.length()
	if length < 0.01:
		return high
	var step := flat / length * 0.1
	var rim := high
	var probe := high
	for i in int(length / 0.1):
		probe += step
		if surface_tag(probe, SURFACE_SNAP) != "floor":
			break
		rim = probe
	return rim

## Host only. Recomputes the gadget from the points and the surfaces under them; the client's guess is never trusted.
func validate_and_spawn_stroke(peer_id: int, points: PackedVector3Array) -> Dictionary:
	if not Net.is_server_active():
		return {"kind": "", "reason": "host required", "spawned": false}
	last_refusal = ""
	var result := classify_stroke(points, _drawer_position(peer_id))
	var spawned := false
	match result.kind:
		"bridge":
			spawned = _validate_and_spawn_bridge(peer_id, result.start, result.end)
		"decoy":
			spawned = _validate_and_spawn_decoy(peer_id, result.pos)
		"shield":
			spawned = _spawn_capped(peer_id, "shield", SHIELD_COOLDOWN, get_shields(), max_shields,
				{"center": result.center, "radius": result.radius})
		"ramp":
			spawned = _spawn_capped(peer_id, "ramp", RAMP_COOLDOWN, get_ramps(), MAX_RAMPS,
				{"low": result.low, "high": result.high})
		"slick", "spring":
			spawned = _spawn_capped(peer_id, result.kind, GROUND_GADGET_COOLDOWN,
				get_ground_gadgets(result.kind), GROUND_GADGET_CAP, result)

		"lantern":
			spawned = _spawn_capped(peer_id, "lantern", LANTERN_COOLDOWN, get_lanterns(), MAX_LANTERNS,
				{"center": result.center, "lifetime": lantern_lifetime})
		"hook":
			spawned = _fire_hook(peer_id, result.anchor)
	result["spawned"] = spawned
	# Shape and reach rejections are already explained on the drawer's own screen at release; the host
	# only reports what the drawer cannot know (a cap it cannot clear, a cooldown it did not see).
	if not spawned and str(result.get("kind", "")) != "":
		var note := stroke_note(result, last_refusal)
		if not note.is_empty():
			if peer_id == Net.my_id():
				show_note(note)
			elif peer_id > 1 and multiplayer.get_peers().has(peer_id): # bots have no screen (SS-F9)
				_rpc_stroke_note.rpc_id(peer_id, note)
	last_refusal = ""
	return result

## SS-F1b (Codex #48): a short, player-facing reason for a stroke that built nothing.
static func stroke_note(result: Dictionary, refusal: String = "") -> String:
	if not refusal.is_empty():
		return "Can't remove it: " + refusal
	var reason := str(result.get("reason", ""))
	if str(result.get("kind", "")) != "":
		return "Recharging..." if reason.is_empty() else ""
	if reason.is_empty() or reason == "host required":
		return ""
	return {
		"invalid points": "Draw a longer stroke",
		"stroke out of reach": "Too far away: draw closer to you",
		"ramp is too steep to walk": "Too steep for a ramp",
		"gadget needs level ground": "Needs level ground",
		"loop is not round enough": "Make the loop rounder",
		"loop does not go around once": "Go around once, then close the loop",
		"loop size is between a lantern and a shield": "Draw a smaller loop (lantern) or a bigger one (shield)",
		"loop size out of range": "That loop is too small or too big",
		"loop needs ground": "Draw the loop on the ground",
		"tap needs ground": "Tap on the ground",
		"both ends need ground": "Start and end the bridge on solid ground",
		"bridge ends are uneven": "The two ends must be at about the same height",
		"bridge span out of range": "Too short or too long for a bridge",
		"line needs a gap below or a ledge to climb": "Draw across a gap, or up to a ledge",
		"hook anchor out of reach": "Draw the hook to a ring you can reach",
		"hook needs ground to start from": "Start the hook from the ground",
		"stroke has no ground extent": "Draw on the ground",
		"stroke is neither straight nor closed": "Draw a straight line or a closed loop",
	}.get(reason, "Not a gadget: try a line across a gap or a loop")

@rpc("authority", "reliable")
func _rpc_stroke_note(note: String) -> void:
	show_note(note)

## Shown next to the pointer for a moment.
func show_note(note: String) -> void:
	last_note = note # English (it may have come from the host); shown in this player's language below
	_note_time = NOTE_SECONDS
	if _note_label == null and is_inside_tree():
		var layer := CanvasLayer.new()
		layer.name = "StrokeNote"
		layer.layer = 6
		add_child(layer)
		_note_label = Label.new()
		_note_label.add_theme_font_size_override("font_size", 17)
		_note_label.add_theme_constant_override("outline_size", 7)
		_note_label.add_theme_color_override("font_outline_color", Color(0.12, 0.06, 0.05))
		_note_label.add_theme_color_override("font_color", Color("#ffb4a8"))
		layer.add_child(_note_label)
	if _note_label != null:
		_note_label.text = SketchLang.t(note)
		_note_label.position = get_viewport().get_mouse_position() + Vector2(18, 4)
		_note_label.modulate.a = 1.0
		_note_label.visible = true

## SS-F1b: is a player standing on (or crossing) this bridge / ramp right now?
func _someone_on_bridge(bridge: ChalkBridge) -> bool:
	return _someone_on_segment(bridge.start_point, bridge.end_point)

func _someone_on_ramp(ramp: ChalkRamp) -> bool:
	return _someone_on_segment(ramp.low, ramp.high)

func _someone_on_segment(a: Vector3, b: Vector3) -> bool:
	if players_root == null:
		return false
	var flat_a := Vector2(a.x, a.z)
	var flat_b := Vector2(b.x, b.z)
	for child in players_root.get_children():
		var p := child as Node3D
		if p == null:
			continue
		var at := Vector2(p.global_position.x, p.global_position.z)
		var closest := Geometry2D.get_closest_point_to_segment(at, flat_a, flat_b)
		var y_floor := minf(a.y, b.y) - 0.6
		var y_top := maxf(a.y, b.y) + 2.2
		if at.distance_to(closest) <= 1.2 and p.global_position.y > y_floor and p.global_position.y < y_top:
			return true
	return false

## The hook anchor whose base is within reach of the point, if any.
func anchor_near(point: Vector3) -> HookAnchor:
	if level_ref == null or not level_ref.is_inside_tree():
		return null
	for node in level_ref.get_tree().get_nodes_in_group(HookAnchor.GROUP):
		var anchor := node as HookAnchor
		if anchor == null:
			continue
		var base := anchor.global_position
		if Vector2(point.x - base.x, point.z - base.z).length() <= HookAnchor.SNAP and absf(point.y - base.y) <= HookAnchor.RING_HEIGHT + 0.5:
			return anchor
	return null

## Host only. Pulls the drawer to the anchor ring and shows the rope to everyone.
func _fire_hook(peer_id: int, anchor_pos: Vector3) -> bool:
	var cd_key := "hook_%d" % peer_id
	if float(cooldowns.get(cd_key, 0.0)) > 0.0:
		return false
	var drawer := players_root.get_node_or_null("Player_%d" % peer_id) as Node3D if players_root != null else null
	if drawer == null:
		return false
	cooldowns[cd_key] = _recharge(peer_id, hook_cooldown)
	if drawer is PlayerCharacter:
		(drawer as PlayerCharacter).begin_hook(anchor_pos)
	spawner.spawn({"kind": "hook", "name": "Hook_%d_%d" % [peer_id, Time.get_ticks_usec()],
		"from": drawer.global_position + Vector3.UP * 0.9, "anchor": anchor_pos})
	return true

## True if any lantern lights the point.
func is_lit(point: Vector3) -> bool:
	for lantern in get_lanterns():
		if lantern.lights(point):
			return true
	return false

func _drawer_position(peer_id: int) -> Vector3:
	if players_root == null:
		return Vector3.INF
	var player := players_root.get_node_or_null("Player_%d" % peer_id) as Node3D
	if player == null:
		player = players_root.get_node_or_null("Bot_%d" % peer_id) as Node3D # SS-F9: the Guard draws too
	return player.global_position if player != null else Vector3.INF

## "floor" if ground or chalk lies under the point, otherwise "gap".
## With snap > 0 the surface must also be within snap metres of the point, so floating points do not count.
func surface_tag(point: Vector3, snap: float = 0.0) -> String:
	if level_ref == null or not level_ref.is_inside_tree():
		return "none"
	var space := level_ref.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(point + Vector3.UP, point + Vector3.DOWN * 2.5, 1 | 8)
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return "gap"
	if snap > 0.0 and absf(float(hit.position.y) - point.y) > snap:
		return "none"
	return "floor"

func _spawn_capped(peer_id: int, kind: String, cooldown: float, existing: Array, cap: int, data: Dictionary) -> bool:
	var cd_key := "%s_%d" % [kind, peer_id]
	if float(cooldowns.get(cd_key, 0.0)) > 0.0:
		return false
	if existing.size() >= cap:
		var oldest: Node3D = existing[0]
		if kind == "ramp":
			oldest = null
			for ramp: ChalkRamp in existing:
				if not _someone_on_ramp(ramp):
					oldest = ramp
					break
			if oldest == null:
				last_refusal = "someone is on every ramp"
				return false
		oldest.queue_free()
	cooldowns[cd_key] = _recharge(peer_id, cooldown)
	data["kind"] = kind
	data["name"] = "%s_%d_%d" % [kind.capitalize(), peer_id, Time.get_ticks_usec()]
	spawner.spawn(data)
	return true

## Host only. A shield around the point eats this catch and breaks.
func absorb_catch(point: Vector3) -> bool:
	for shield in get_shields():
		if shield.covers(point):
			shield.queue_free()
			return true
	return false

## Host-side helpers for bots and tests. Clients go through the validated stroke path.
func request_bridge(start_pos: Vector3, end_pos: Vector3) -> void:
	if Net.is_server_active():
		_validate_and_spawn_bridge(1, start_pos, end_pos)
	else:
		request_stroke(PackedVector3Array([start_pos, end_pos]))

func request_decoy(world_pos: Vector3) -> void:
	if Net.is_server_active():
		_validate_and_spawn_decoy(1, world_pos)
	else:
		request_stroke(PackedVector3Array([world_pos]))

func _validate_and_spawn_bridge(peer_id: int, start_pos: Vector3, end_pos: Vector3) -> bool:
	var cd_key: String = "bridge_%d" % peer_id
	if float(cooldowns.get(cd_key, 0.0)) > 0.0:
		return false
	var dist: float = start_pos.distance_to(end_pos)
	if dist < MIN_BRIDGE_SPAN or dist > MAX_BRIDGE_SPAN:
		return false

	var existing: Array[ChalkBridge] = get_bridges()
	if existing.size() >= max_bridges:
		# SS-F1b (Codex #47): the oldest bridge nobody is crossing makes room; if every bridge is in
		# use the new one is refused instead of dropping a crewmate (maybe carrying treasure).
		var free_one: ChalkBridge = null
		for bridge in existing:
			if not _someone_on_bridge(bridge):
				free_one = bridge
				break
		if free_one == null:
			last_refusal = "someone is on every bridge"
			return false
		free_one.queue_free()

	cooldowns[cd_key] = _recharge(peer_id, BRIDGE_COOLDOWN)
	var bridge_name: String = "Bridge_%d" % (existing.size() + 1)
	spawner.spawn({
		"kind": "bridge",
		"name": bridge_name,
		"start": start_pos,
		"end": end_pos
	})
	return true

func _validate_and_spawn_decoy(peer_id: int, world_pos: Vector3) -> bool:
	var cd_key: String = "decoy_%d" % peer_id
	if float(cooldowns.get(cd_key, 0.0)) > 0.0:
		return false

	var existing: Array[ChalkDecoy] = get_decoys()
	if existing.size() >= MAX_DECOYS:
		existing[0].queue_free()

	cooldowns[cd_key] = _recharge(peer_id, DECOY_COOLDOWN)
	var decoy_name: String = "Decoy_%d" % (existing.size() + 1)
	spawner.spawn({
		"kind": "decoy",
		"name": decoy_name,
		"pos": world_pos
	})
	return true

func get_bridges() -> Array[ChalkBridge]:
	var out: Array[ChalkBridge] = []
	for child in get_children():
		if child is ChalkBridge and not child.is_queued_for_deletion():
			out.append(child)
	return out

func get_decoys() -> Array[ChalkDecoy]:
	var out: Array[ChalkDecoy] = []
	for child in get_children():
		if child is ChalkDecoy and not child.is_queued_for_deletion():
			out.append(child)
	return out

func get_shields() -> Array[ChalkShield]:
	var out: Array[ChalkShield] = []
	for child in get_children():
		if child is ChalkShield and not child.is_queued_for_deletion():
			out.append(child)
	return out

func get_ramps() -> Array[ChalkRamp]:
	var out: Array[ChalkRamp] = []
	for child in get_children():
		if child is ChalkRamp and not child.is_queued_for_deletion():
			out.append(child)
	return out


func get_ground_gadgets(kind: String = "") -> Array[ChalkGroundGadget]:
	var gadgets: Array[ChalkGroundGadget] = []
	for child in get_children():
		if child is ChalkGroundGadget and not child.is_queued_for_deletion() and (kind.is_empty() or child.kind == kind):
			gadgets.append(child)
	return gadgets

func get_lanterns() -> Array[ChalkLantern]:
	var out: Array[ChalkLantern] = []
	for child in get_children():
		if child is ChalkLantern and not child.is_queued_for_deletion():
			out.append(child)
	return out

## Host: apply the airship's upgrade tuning before the round starts.
func apply_tuning(tuning: Dictionary) -> void:
	max_bridges = int(tuning.get("max_bridges", MAX_BRIDGES))
	max_shields = int(tuning.get("max_shields", MAX_SHIELDS))
	lantern_lifetime = float(tuning.get("lantern_lifetime", ChalkLantern.LIFETIME))
	hook_cooldown = float(tuning.get("hook_cooldown", HOOK_COOLDOWN))
