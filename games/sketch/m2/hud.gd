extends CanvasLayer

# Chalk-Pop Craft (Gemini, art/ART_BIBLE.md): its papercraft card, navy ink, chalk white, cyan chalk.
const FRAME := preload("res://art/gemini/ui/panel_card.png")
const INK := Color("#1D2440")
const CREAM := Color("#FFF7E6")
const GOLD := Color("#FFF7E6")
const SEAFOAM := Color("#FFF7E6")
const CHALK_CYAN := Color("#00E5FF")
const CORAL_TEXT := Color("#E0352F")

var round: SketchRound
var timer: Label
var objective: Label
## SS-N13 (owner's negatives #13, Gemini): this player's hero and what its passive does, under the goal.
const PASSIVE_SHORT := ["first catch shrugged off", "chalk recharges faster", "faster empty-handed", "full speed with treasure"]
var passive: Label
var _passive_panel: PanelContainer
var prompt: Label
## SS-F7b (owner #44): "The tide surges" banner, shown for a few seconds when the surge starts.
var surge_banner: Label
var _surge_seen := false
var _surge_left := 0.0
const SURGE_BANNER_SECONDS := 4.0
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
	var island_name := SketchLang.t(String(SketchIslands.resolve(Lobby.island)["name"])).to_upper() if Net.lobby_enabled else SketchLang.t("Sunbreak Cove").to_upper()
	var crest := _label(island_name, 25, CORAL_TEXT, true)
	var title := _badge(crest, GOLD, Vector2(26, 25), Vector2(maxf(286.0, 40.0 + island_name.length() * 17.0), 45))
	title.rotation = -0.025

	objective = _label("", 20, INK)
	_panel(Vector2(26, 79), objective)
	passive = _label("", 15, INK)
	_passive_panel = _panel(Vector2(26, 128), passive)
	_passive_panel.visible = false
	timer = _label("", 28, INK, true)
	clock = _badge(timer, SEAFOAM, Vector2.ZERO, Vector2(175, 51))
	clock.rotation = 0.026

	# SS-F4a (owner #33, #25): five essentials as key caps, named for this player's keyboard; the rest
	# (zoom, decoy, slick, spring) lives in How to play.
	_key_row = HBoxContainer.new()
	_key_row.add_theme_constant_override("separation", 14)
	_key_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fill_keys()
	keys = _panel(Vector2.ZERO, _key_row)
	keys.add_to_group("hidden_by_menu") # the pause menu lists every key; the bar would sit under it (Gemini on #44)
	add_to_group("key_hints") # rebinding in Settings refreshes the bar (Codex P2 on #44)
	_layout()
	get_viewport().size_changed.connect(_layout)

	stroke = Line2D.new()
	stroke.width = 5.0
	stroke.default_color = CHALK_CYAN
	stroke.joint_mode = Line2D.LINE_JOINT_ROUND
	add_child(stroke)

	surge_banner = _label("The tide surges — monsters are restless!", 24, Color("#ffb347"), true)
	surge_banner.layout_direction = Control.LAYOUT_DIRECTION_LTR
	surge_banner.add_theme_color_override("font_outline_color", INK)
	surge_banner.add_theme_constant_override("outline_size", 9)
	surge_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	surge_banner.visible = false
	add_child(surge_banner)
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

## SS-N9: a short heads-up in the surge banner's place (the first Snapper Crab warning of a raid).
func flash(text: String) -> void:
	if _surge_left > 0.0:
		return
	surge_banner.text = tr(text)
	_surge_left = SURGE_BANNER_SECONDS

func _process(_delta: float) -> void:
	# SS-F5b: on a touch screen the stick and buttons replace the key bar (they sat on top of it).
	keys.visible = not Touch.visible and not SketchRaidOverlay.menu_open
	if round.surge and not _surge_seen:
		surge_banner.text = tr("The tide surges — monsters are restless!")
		_surge_left = SURGE_BANNER_SECONDS
	_surge_seen = round.surge
	_surge_left = maxf(0.0, _surge_left - _delta)
	surge_banner.visible = _surge_left > 0.0 and round.phase < SketchRound.Phase.ESCAPED
	if surge_banner.visible:
		surge_banner.reset_size()
		surge_banner.position = Vector2((get_viewport().get_visible_rect().size.x - surge_banner.size.x) * 0.5, 132)
		surge_banner.modulate.a = clampf(_surge_left, 0.0, 1.0)
	if passive.text.is_empty() and round.game != null:
		var hero := SketchHeroes.of_peer(round.game.players_root, Net.my_id())
		if hero >= 0:
			passive.text = "%s · %s" % [tr(SketchSettings.HEROES[hero]), tr(PASSIVE_SHORT[hero])]
			_passive_panel.reset_size()
	_passive_panel.visible = not passive.text.is_empty() and round.phase < SketchRound.Phase.ESCAPED
	var seconds := ceili(round.seconds_left)
	timer.text = tr("TIDE   %d:%02d") % [seconds / 60, seconds % 60]
	objective.text = SketchStages.goal_text(Lobby.stage) if Net.lobby_enabled else tr("Carry treasure to Tidebreak Dock")
	var practicing := Net.lobby_enabled and Lobby.practice
	clock.visible = not practicing # SS-F7c: no tide in the practice cove
	var player := round.game.players_root.get_node_or_null("Player_%d" % Net.my_id()) as PlayerCharacter
	# SS-F1 (Codex #20): at the dock the stage goal stays on screen, with what is already aboard.
	var goal := int(SketchStages.row(Lobby.stage)["goal"]) if Net.lobby_enabled else 1
	var aboard := round._boarded_cargo().size() if round.raft_drawn else 0
	if player != null and player.global_position.x > 27:
		objective.text = (tr("Chalk a closed loop in the shallows   ·   goal: %d treasure") % goal) if not round.raft_drawn \
			else (tr("Board with your loot   ·   on the raft: %d / %d") % [aboard, goal])
	if round.waiting_for > 0 and round.phase == SketchRound.Phase.SCAVENGE and aboard > 0:
		objective.text = tr("Waiting for %d crew with treasure (%d s)   ·   on the raft: %d / %d") % [round.waiting_for,
			ceili(SketchRound.CREW_WAIT_SECONDS - round.crew_wait), aboard, goal]
	if round.phase == SketchRound.Phase.BOARDING:
		objective.text = tr("Raft departs in %d   ·   on the raft: %d / %d") % [ceili(round.boarding_left), aboard, goal]
	if practicing and round.phase == SketchRound.Phase.SCAVENGE:
		objective.text = tr("Practice cove · try every chalk shape · nothing is saved")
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
		var loot := SketchLang.list(round.extracted_loot) if round.extracted_count > 0 else tr("No loot extracted")
		result.text = tr("%s\n%d extracted  •  %s\n%.1f seconds") % [tr(heading), round.extracted_count, loot, round.elapsed]

func _update_prompt(player: PlayerCharacter, camera: Camera3D) -> void:
	prompt.hide()
	if player == null or camera == null or summary.visible:
		return
	var anchor := Vector3.ZERO
	var action := ""
	if player.global_position.x > 29 and player.global_position.x < 37:
		anchor = SketchIsland.RAFT_CENTER + Vector3.UP * 0.8
		# SS-F5b (Gemini on #56): touch players have no mouse buttons or keys to read about.
		action = "BOARD THE RAFT" if round.raft_drawn else ("DRAW A LOOP" if SketchSettings.touch_wording else "LMB   DRAW A LOOP")
	elif not player.is_carrying:
		var nearest := 2.25
		for chest in round.chests:
			if chest.is_extracted or not chest.carrier_path.is_empty():
				continue
			var distance := player.global_position.distance_to(chest.global_position)
			if distance < nearest:
				nearest = distance
				anchor = chest.global_position + Vector3.UP * 0.95
				var grab := tr("Grab").to_upper() if SketchSettings.touch_wording else SketchKeys.label("interact")
				action = grab + "   " + tr(chest.loot_label).to_upper()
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
	# Centred along the bottom; on narrow embeds (from 360 px wide) it scales down instead of hiding.
	keys.reset_size()
	var fit := clampf((size.x - 24.0) / maxf(keys.size.x, 1.0), 0.62, 1.0)
	keys.scale = Vector2.ONE * fit
	keys.position = Vector2((size.x - keys.size.x * fit) * 0.5, size.y - (keys.size.y + 14.0) * fit)

var _key_row: HBoxContainer

func _fill_keys() -> void:
	for child in _key_row.get_children():
		_key_row.remove_child(child) # out of the row now, so the new size is measured right away
		child.queue_free()
	var essentials := [[SketchKeys.move_label(), "Move"], ["RMB", "Orbit"], [SketchKeys.label("draw_bridge"), "Draw"],
		[SketchKeys.label("interact"), "Grab"]]
	if InputMap.has_action("ping"):
		essentials.append([SketchKeys.label("ping"), "Ping"])
	for pair: Array in essentials:
		_key_row.add_child(_key_cap(str(pair[0]), str(pair[1])))

func refresh_keys() -> void:
	if _key_row != null:
		_fill_keys()
		_layout.call_deferred()

## On the web the layout is learned from real presses: an AZERTY player's first Z shows "ZQSD" here.
func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and SketchKeys.learn(event as InputEventKey) and _key_row != null:
		_fill_keys()
		_layout.call_deferred()

## A small framed key ("[E]") followed by its one-word action ("Grab").
func _key_cap(key: String, action: String) -> Control:
	var pair := HBoxContainer.new()
	pair.add_theme_constant_override("separation", 6)
	pair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cap := PanelContainer.new()
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#fff3d6")
	style.border_color = Color("#2a1d14")
	style.set_border_width_all(2)
	style.border_width_bottom = 4
	style.set_corner_radius_all(6)
	style.content_margin_left = 7
	style.content_margin_right = 7
	style.content_margin_top = 1
	style.content_margin_bottom = 1
	cap.add_theme_stylebox_override("panel", style)
	cap.add_child(_label(key, 15, INK, true))
	pair.add_child(cap)
	pair.add_child(_label(action, 16, INK))
	return pair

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
	badge.layout_direction = Control.LAYOUT_DIRECTION_LTR # SS-F10b: placed by hand, never mirrored (set before the position)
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
	panel.layout_direction = Control.LAYOUT_DIRECTION_LTR # SS-F10b: placed by hand, never mirrored
	panel.position = at
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", _frame(11.0))
	panel.add_child(content)
	add_child(panel)
	return panel

func _frame(padding: float) -> StyleBoxTexture:
	var style := StyleBoxTexture.new()
	style.texture = FRAME
	style.set_texture_margin_all(22.0)
	style.content_margin_left = padding + 10
	style.content_margin_right = padding + 12
	style.content_margin_top = padding * 0.95
	style.content_margin_bottom = padding * 1.05
	return style
