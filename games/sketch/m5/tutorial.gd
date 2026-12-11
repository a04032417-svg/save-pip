class_name SketchTutorial
extends Node3D
## SS-M5.1 first-minute lessons, in the world instead of a text wall. Three steps, each shown until the
## player succeeds, then never again on this device:
##   1. bridge — a glowing ghost line across the first gap shows where to draw;
##   2. shield — when the bees come close (or after a while), draw a ring around yourself;
##   3. raft — once carrying treasure, a ghost ring on the water by the dock shows where to draw the raft.
## "Skip tips" ends the lessons; finishing a raid also ends them.

const STEPS := ["bridge", "shield", "raft"]
## SS-F4a (owner #33): short enough for two lines in the pill; keys named for this keyboard (#25).
## Built when shown, so a key learned mid-session (web, AZERTY) is named right (Gemini on #43).
static func text_for(step: String) -> String:
	if SketchSettings.touch_wording: # SS-F5b: fingers, not mouse buttons and keys
		return {
			"bridge": SketchLang.t("Draw a line across the gap with your finger: it becomes a bridge."),
			"shield": SketchLang.t("Bees! Draw a ring around yourself: it becomes a shield."),
			"raft": SketchLang.t("At the dock, draw a loop on the water: a raft. Step on with treasure to sail (Grab sets a chest down)."),
		}.get(step, "")
	return {
		"bridge": SketchLang.t("Hold the left mouse button and draw a line across the gap: it becomes a bridge."),
		"shield": SketchLang.t("Bees! Draw a ring around yourself: it becomes a shield."),
		"raft": SketchLang.t("At the dock, draw a loop on the water: a raft. Step on with treasure to sail (%s sets a chest down).") % SketchKeys.label("interact"),
	}.get(step, "")
const SHIELD_AFTER := 25.0 # seconds after the bridge, if the bees have not come close yet
const BEE_NEAR := 9.0

var game: Node3D
var step := ""
var banner: PanelContainer
var banner_text: Label
var _ghost_line: MeshInstance3D
var _ghost_ring: MeshInstance3D
var _since_bridge := 0.0
var _pulse := 0.0

## While the bridge lesson is up, the bots leave the first gap to the player (Codex P2 on #30):
## otherwise a bot builds it and the lesson ends without the player ever drawing.
static var holding_first_gap := false

static func lessons_done() -> bool:
	return bool(SketchSettings.get_value("lessons_done", false))

func _ready() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 10
	layer.add_to_group("hidden_by_menu") # no half-covered lesson under the pause menu (Gemini on #44)
	add_child(layer)
	var anchor := Control.new()
	anchor.layout_direction = Control.LAYOUT_DIRECTION_APPLICATION_LOCALE # the lesson reads right to left in Arabic
	anchor.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	anchor.offset_top -= 64 # the pill's bottom edge sits just above the controls bar (an offset: holds on resize)
	anchor.offset_bottom -= 64
	layer.add_child(anchor)
	banner = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#fff3d6")
	style.border_color = Color("#f2a93b")
	style.set_border_width_all(3)
	style.set_corner_radius_all(14)
	for side in [SIDE_LEFT, SIDE_RIGHT]:
		style.set_content_margin(side, 14)
	for side in [SIDE_TOP, SIDE_BOTTOM]:
		style.set_content_margin(side, 7)
	style.set_corner_radius_all(22) # SS-F4a (owner #33): a compact pill instead of a wide box
	banner.add_theme_stylebox_override("panel", style)
	anchor.add_child(banner)
	_fit_banner.call_deferred()
	get_viewport().size_changed.connect(_fit_banner)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	banner.add_child(row)
	banner_text = Label.new()
	banner_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	banner_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	banner_text.add_theme_color_override("font_color", Color("#3a2a17"))
	banner_text.add_theme_font_size_override("font_size", 16)
	# Two lines at normal widths; narrow embeds wrap to more lines instead of cutting the lesson off.
	row.add_child(banner_text)
	var skip := Button.new()
	skip.text = "Skip"
	skip.flat = true
	skip.add_theme_font_size_override("font_size", 15)
	skip.add_theme_color_override("font_color", Color("#8a5a1c"))
	skip.pressed.connect(finish)
	row.add_child(skip)
	_ghost_line = _ghost_mesh(_line_mesh(SketchIsland.GAPS[0][0], SketchIsland.GAPS[0][1]))
	_ghost_ring = _ghost_mesh(_ring_mesh(SketchIsland.RAFT_CENTER + Vector3(0, -0.78, 0), 1.6))
	_set_step("bridge")

## SS-F4a (owner #22, #33): about 46% of the window wide (300-560 px), centred above the controls bar.
func _fit_banner() -> void:
	if banner == null or not is_inside_tree():
		return
	var width := clampf(get_viewport().get_visible_rect().size.x * 0.46, 300.0, 560.0)
	width = minf(width, get_viewport().get_visible_rect().size.x - 24.0)
	banner.custom_minimum_size.x = width
	banner_text.custom_minimum_size.x = width - 90.0 # wrap width known up front, so the height is right
	banner.reset_size()
	banner.size.x = width
	# Grows upward from just above the controls bar, whatever its line count. SS-F5b: on touch, above
	# the stick and buttons instead (they are taller than the key bar).
	var lift := maxf(0.0, Touch.reserved_bottom() - 64.0)
	banner.position = Vector2(-width * 0.5, -banner.size.y - lift)

func finish() -> void:
	SketchSettings.set_value("lessons_done", true)
	_set_step("")

## SS-F10b: a new language from Settings re-words the lesson on screen.
func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and banner_text != null and not step.is_empty():
		banner_text.text = text_for(step)
		_fit_banner.call_deferred()

func _set_step(next: String) -> void:
	step = next
	holding_first_gap = step == "bridge"
	banner.visible = not step.is_empty() and step != "flooded"
	banner_text.text = text_for(step)
	_fit_banner.call_deferred()
	_ghost_line.visible = step == "bridge"
	_ghost_ring.visible = step == "raft"
	if step.is_empty():
		set_process(false)

func _process(delta: float) -> void:
	if not is_instance_valid(game) or game.island_round == null:
		return
	var round: SketchRound = game.island_round
	if round.phase == SketchRound.Phase.ESCAPED:
		finish() # sailing home needs the raft, so the basics are known
		return
	if round.phase == SketchRound.Phase.FLOODED:
		# SS-F1 (Codex #17): running out of tide is not learning; hide the tips for this raid only.
		if step != "flooded":
			_set_step("flooded")
		return
	if step == "flooded":
		_set_step("bridge") # the same island raided again (Retry): the tips start over (Codex P2 on #36)
	_pulse += delta
	var glow := 0.55 + 0.45 * sin(_pulse * 4.0)
	for ghost: MeshInstance3D in [_ghost_line, _ghost_ring]:
		(ghost.material_override as StandardMaterial3D).albedo_color.a = glow
	var me := game.players_root.get_node_or_null("Player_%d" % Net.my_id()) as PlayerCharacter
	match step:
		"bridge":
			if game.chalk.get_bridges().size() > 0:
				_set_step("waiting")
		"waiting", "shield":
			_since_bridge += delta
			if game.chalk.get_shields().size() > 0:
				_set_step("waiting_raft")
			elif step == "waiting" and (_since_bridge > SHIELD_AFTER or (me != null and game.bees != null
					and me.global_position.distance_to(game.bees.global_position) < BEE_NEAR)):
				_set_step("shield")
		"waiting_raft":
			if round.raft_drawn:
				finish()
			elif me != null and me.is_carrying:
				_set_step("raft")
		"raft":
			if round.raft_drawn:
				finish()
	# "waiting" steps have no banner but keep watching.
	if step == "waiting" or step == "waiting_raft":
		banner.visible = false

func _exit_tree() -> void:
	holding_first_gap = false

func _ghost_mesh(mesh: Mesh) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1.0, 0.95, 0.6, 0.8)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.no_depth_test = true
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node

## A dashed ribbon a little above the ground between two points.
static func _line_mesh(a: Vector3, b: Vector3) -> Mesh:
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var dir := (b - a).normalized()
	var side := dir.cross(Vector3.UP).normalized() * 0.16
	var length := a.distance_to(b)
	var dash := 0.45
	var t := 0.0
	while t < length:
		var p0 := a + dir * t + Vector3(0, 0.12, 0)
		var p1 := a + dir * minf(t + dash, length) + Vector3(0, 0.12, 0)
		for v: Vector3 in [p0 - side, p0 + side, p1 + side, p0 - side, p1 + side, p1 - side]:
			mesh.surface_add_vertex(v)
		t += dash * 1.8
	mesh.surface_end()
	return mesh

static func _ring_mesh(center: Vector3, radius: float) -> Mesh:
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var segments := 28
	for i in segments:
		if i % 2:
			continue
		var a0 := TAU * i / segments
		var a1 := TAU * (i + 1) / segments
		var in0 := center + Vector3(cos(a0), 0, sin(a0)) * (radius - 0.12)
		var out0 := center + Vector3(cos(a0), 0, sin(a0)) * (radius + 0.12)
		var in1 := center + Vector3(cos(a1), 0, sin(a1)) * (radius - 0.12)
		var out1 := center + Vector3(cos(a1), 0, sin(a1)) * (radius + 0.12)
		for v: Vector3 in [in0, out0, out1, in0, out1, in1]:
			mesh.surface_add_vertex(v)
	mesh.surface_end()
	return mesh
