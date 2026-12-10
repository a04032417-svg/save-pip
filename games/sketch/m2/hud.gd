extends CanvasLayer

const FRAME := preload("res://assets/ui/ribbon-frame.png")
const INK := Color("#183140")
const CREAM := Color("#fff2d3")
const GOLD := Color("#ffd57d")
const SEAFOAM := Color("#a4ead5")

var round: SketchRound
var timer: Label
var objective: Label
var prompt: Label
var summary: PanelContainer
var result: Label
var replay: Button
var stroke: Line2D
var clock: Control
var keys: Control
var title_font := FontVariation.new()

func _ready() -> void:
	title_font.base_font = ThemeDB.fallback_font
	title_font.variation_embolden = 1.0
	title_font.variation_transform = Transform2D(Vector2(0.96, 0), Vector2(-0.16, 1), Vector2.ZERO)
	# SS-M5.3: the crest names the island actually raided (and no glyph the web font lacks).
	var island_name := String(SketchIslands.resolve(Lobby.island)["name"]).to_upper() if Net.lobby_enabled else "SUNBREAK COVE"
	var crest := _label(island_name, 25, INK, true)
	var title := _badge(crest, GOLD, Vector2(26, 25), Vector2(maxf(286.0, 40.0 + island_name.length() * 17.0), 45))
	title.rotation = -0.025

	objective = _label("", 20, CREAM)
	_panel(Vector2(26, 79), objective)
	timer = _label("", 28, INK, true)
	clock = _badge(timer, SEAFOAM, Vector2.ZERO, Vector2(175, 51))
	clock.rotation = 0.026

	var controls := "WASD  Move     RMB drag / Q R  Camera     Wheel  Zoom     E  Interact     LMB  Chalk     F  Decoy"
	if Net.lobby_enabled:
		controls += "     Oval  Slick     V  Spring"
	var hint := _label(controls, 14, CREAM)
	keys = _panel(Vector2.ZERO, hint)
	_layout()
	get_viewport().size_changed.connect(_layout)

	stroke = Line2D.new()
	stroke.width = 5.0
	stroke.default_color = SEAFOAM
	stroke.joint_mode = Line2D.LINE_JOINT_ROUND
	add_child(stroke)

	prompt = _label("", 17, CREAM, true)
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt.add_theme_color_override("font_outline_color", INK)
	prompt.add_theme_constant_override("outline_size", 8)
	add_child(prompt)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	summary = PanelContainer.new()
	summary.add_theme_stylebox_override("panel", _frame(25.0))
	center.add_child(summary)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	summary.add_child(column)
	result = _label("", 26, CREAM, true)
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
	objective.text = SketchStages.goal_text(Lobby.stage) if Net.lobby_enabled else "Carry treasure to Tidebreak Dock"
	var player := round.game.players_root.get_node_or_null("Player_%d" % Net.my_id()) as PlayerCharacter
	# SS-F1 (Codex #20): at the dock the stage goal stays on screen, with what is already aboard.
	var goal := int(SketchStages.row(Lobby.stage)["goal"]) if Net.lobby_enabled else 1
	var aboard := round._boarded_cargo().size() if round.raft_drawn else 0
	if player != null and player.global_position.x > 27:
		objective.text = ("Chalk a closed loop in the shallows   ·   goal: %d treasure" % goal) if not round.raft_drawn \
			else ("Board with your loot   ·   on the raft: %d / %d" % [aboard, goal])
	if round.waiting_for > 0 and round.phase == SketchRound.Phase.SCAVENGE and aboard > 0:
		objective.text = "Waiting for %d crew with treasure (%d s)   ·   on the raft: %d / %d" % [round.waiting_for,
			ceili(SketchRound.CREW_WAIT_SECONDS - round.crew_wait), aboard, goal]
	if round.phase == SketchRound.Phase.BOARDING:
		objective.text = "Raft departs in %d   ·   on the raft: %d / %d" % [ceili(round.boarding_left), aboard, goal]
	# SS-F1: the last minute of tide is shown, not only heard (players who muted the game see it too).
	var urgent := round.seconds_left <= 60.0 and round.phase < SketchRound.Phase.ESCAPED
	timer.add_theme_color_override("font_color", Color("#b3261e") if urgent and int(round.seconds_left * 2.0) % 2 == 0 else INK)
	clock.scale = Vector2.ONE * (1.08 if urgent else 1.0)

	var cam := get_viewport().get_camera_3d()
	var projected := PackedVector2Array()
	if cam != null:
		for point in round.game.chalk.raft_stroke:
			projected.append(cam.unproject_position(point))
	stroke.points = projected
	summary.visible = round.phase >= SketchRound.Phase.ESCAPED
	_update_prompt(player, cam)
	replay.visible = Net.is_host
	if summary.visible:
		var heading := "ISLAND ESCAPED" if round.phase == SketchRound.Phase.ESCAPED else "THE TIDE CAME IN"
		var loot := round.extracted_loot if round.extracted_count > 0 else "No loot extracted"
		result.text = "%s\n%d extracted  •  %s\n%.1f seconds" % [heading, round.extracted_count, loot, round.elapsed]

func _update_prompt(player: PlayerCharacter, camera: Camera3D) -> void:
	prompt.hide()
	if player == null or camera == null or summary.visible:
		return
	var anchor := Vector3.ZERO
	var action := ""
	if player.global_position.x > 29 and player.global_position.x < 37:
		anchor = SketchIsland.RAFT_CENTER + Vector3.UP * 0.8
		action = "BOARD THE RAFT" if round.raft_drawn else "LMB   DRAW A LOOP"
	elif not player.is_carrying:
		var nearest := 2.25
		for chest in round.chests:
			if chest.is_extracted or not chest.carrier_path.is_empty():
				continue
			var distance := player.global_position.distance_to(chest.global_position)
			if distance < nearest:
				nearest = distance
				anchor = chest.global_position + Vector3.UP * 0.95
				action = "E   " + chest.loot_label.to_upper()
	if action.is_empty() or camera.is_position_behind(anchor):
		return
	var pixel := camera.unproject_position(anchor)
	if not get_viewport().get_visible_rect().grow(-28.0).has_point(pixel):
		return
	prompt.text = action
	prompt.reset_size()
	prompt.position = pixel - prompt.size * Vector2(0.5, 1.0)
	prompt.show()

func _layout() -> void:
	var size := get_viewport().get_visible_rect().size
	clock.position = Vector2(size.x - 204, 29)
	keys.position = Vector2(26, size.y - 57)
	keys.visible = size.x >= 640.0

func _label(caption: String, points: int, color: Color, display: bool = false) -> Label:
	var label := Label.new()
	label.text = caption
	label.add_theme_font_size_override("font_size", points)
	label.add_theme_color_override("font_color", color)
	if display:
		label.add_theme_font_override("font", title_font)
	return label

func _badge(label: Label, color: Color, at: Vector2, size: Vector2) -> Control:
	var badge := Control.new()
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.position = at
	add_child(badge)
	for layer in 2:
		var polygon := Polygon2D.new()
		var points := PackedVector2Array([Vector2(13, 0), Vector2(size.x, 0),
			Vector2(size.x - 10, size.y), Vector2(0, size.y)])
		polygon.polygon = points
		polygon.antialiased = true
		polygon.color = color if layer == 1 else INK
		polygon.position = Vector2.ZERO if layer == 1 else Vector2(2, 5)
		badge.add_child(polygon)
	label.position = Vector2(16, 3)
	badge.add_child(label)
	return badge

func _panel(at: Vector2, content: Control) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.position = at
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", _frame(11.0))
	panel.add_child(content)
	add_child(panel)
	return panel

func _frame(padding: float) -> StyleBoxTexture:
	var style := StyleBoxTexture.new()
	style.texture = FRAME
	style.set_texture_margin_all(15.0)
	style.content_margin_left = padding + 4
	style.content_margin_right = padding + 7
	style.content_margin_top = padding * 0.56
	style.content_margin_bottom = padding * 0.71
	return style
