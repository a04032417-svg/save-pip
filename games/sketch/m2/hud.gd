extends CanvasLayer

var round: SketchRound
var timer: Label
var objective: Label
var controls: Label
var summary: PanelContainer
var result: Label
var replay: Button
var stroke: Line2D

const INK := Color("#162a4d")
const CREAM := Color("#fff6d9")
const MINT := Color("#88f0c8")

func _ready() -> void:
	var title := Label.new()
	title.text = "SKETCH & SCAVENGE"
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", CREAM)
	_add_panel(Vector2(27, 24), title, INK)

	timer = Label.new()
	timer.add_theme_font_size_override("font_size", 24)
	timer.add_theme_color_override("font_color", INK)
	var clock := _add_panel(Vector2(-197, 24), timer, MINT)
	clock.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	clock.position = get_viewport().get_visible_rect().size * Vector2(1, 0) + Vector2(-197, 24)
	get_viewport().size_changed.connect(func() -> void:
		clock.position.x = get_viewport().get_visible_rect().size.x - 197.0
	)

	objective = Label.new()
	objective.add_theme_font_size_override("font_size", 19)
	objective.add_theme_color_override("font_color", CREAM)
	_add_panel(Vector2(27, 87), objective, INK)

	controls = Label.new()
	controls.add_theme_font_size_override("font_size", 16)
	controls.add_theme_color_override("font_color", CREAM)
	var guide := _add_panel(Vector2(27, 0), controls, INK)
	get_viewport().size_changed.connect(func() -> void:
		guide.position.y = get_viewport().get_visible_rect().size.y - 61.0
	)
	guide.position.y = get_viewport().get_visible_rect().size.y - 61.0

	stroke = Line2D.new()
	stroke.width = 5.0
	stroke.default_color = CREAM
	stroke.joint_mode = Line2D.LINE_JOINT_ROUND
	add_child(stroke)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	summary = PanelContainer.new()
	summary.add_theme_stylebox_override("panel", _card(INK, 26.0))
	center.add_child(summary)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	summary.add_child(column)
	result = Label.new()
	result.add_theme_font_size_override("font_size", 27)
	result.add_theme_color_override("font_color", CREAM)
	result.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(result)
	replay = Button.new()
	replay.text = "Play again"
	replay.pressed.connect(round.request_replay)
	column.add_child(replay)
	summary.hide()

func _process(_delta: float) -> void:
	var seconds := ceili(round.seconds_left)
	timer.text = "TIDE   %d:%02d" % [seconds / 60, seconds % 60]
	objective.text = "Find loot in the ruins and chalk a path to the dock"
	controls.text = "WASD  Move    Q/R  Camera    E  Loot    LMB  Chalk    RMB  Decoy"
	var player := round.game.players_root.get_node_or_null("Player_%d" % Net.my_id()) as PlayerCharacter
	if player != null and player.global_position.x > 27:
		objective.text = "Draw a closed loop inside the dock markers" if not round.raft_drawn else "Board the raft with your loot"
	if round.phase == SketchRound.Phase.BOARDING:
		objective.text = "Raft departs in %d" % ceili(round.boarding_left)

	var cam := get_viewport().get_camera_3d()
	var projected := PackedVector2Array()
	if cam != null:
		for point in round.game.chalk.raft_stroke:
			projected.append(cam.unproject_position(point))
	stroke.points = projected
	summary.visible = round.phase >= SketchRound.Phase.ESCAPED
	replay.visible = Net.is_host
	if summary.visible:
		var heading := "ISLAND ESCAPED" if round.phase == SketchRound.Phase.ESCAPED else "THE TIDE CAME IN"
		var loot := round.extracted_loot if round.extracted_count > 0 else "Raft departed with no loot"
		if round.phase == SketchRound.Phase.FLOODED:
			loot = "No loot extracted"
		result.text = "%s\n%d extracted  •  %s\n%.1f seconds" % [heading, round.extracted_count, loot, round.elapsed]

func _add_panel(at: Vector2, content: Control, color: Color) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.position = at
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", _card(color, 13.0))
	panel.add_child(content)
	add_child(panel)
	return panel

func _card(color: Color, padding: float) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(11)
	style.content_margin_left = padding + 3
	style.content_margin_right = padding + 3
	style.content_margin_top = padding * 0.65
	style.content_margin_bottom = padding * 0.65
	style.shadow_size = 4
	style.shadow_offset = Vector2(0, 3)
	style.shadow_color = Color(0.025, 0.075, 0.13, 0.3)
	return style
