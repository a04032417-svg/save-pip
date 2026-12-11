class_name SketchSettingsPanel
extends CanvasLayer
## SS-F4b (owner list #24, #38): one Settings panel, opened from the title and from the pause menu.
## Volume sliders, quality, fullscreen and keyboard keys (click a key, press the new one; Esc cancels).

signal closed

var panel: PanelContainer
var _quality_buttons := {}
var _fullscreen: Button
var _language_buttons := {} # "" (automatic) / "en" / "ar" -> Button
var _key_buttons := {} # action -> Button
var _waiting_for := "" # the action waiting for a key press
var _note: Label

func _ready() -> void:
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS
	# A dimmed backdrop makes it a modal: the title card behind stays readable as context, not clickable (Gemini on #44).
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.05, 0.08, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.layout_direction = Control.LAYOUT_DIRECTION_APPLICATION_LOCALE # right to left in Arabic
	add_child(center)
	panel = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.11, 0.21, 0.29, 0.97)
	style.set_corner_radius_all(16)
	for side in [SIDE_LEFT, SIDE_RIGHT, SIDE_TOP, SIDE_BOTTOM]:
		style.set_content_margin(side, 16)
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)
	# Title on top, buttons on the bottom, only the middle scrolls: Close is always in view (Gemini on #44).
	var view := get_viewport().get_visible_rect().size
	var wide := view.x >= 860.0 # two columns (sound + picture | keys) when there is room, one scrolling column on phones
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 8)
	panel.add_child(outer)
	_heading(outer, "Settings", 24)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(minf(780.0 if wide else 420.0, view.x - 40.0), minf(420.0 if wide else 440.0, view.y - 190.0))
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer.add_child(scroll)
	var body: BoxContainer = HBoxContainer.new() if wide else VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 24 if wide else 8)
	scroll.add_child(body)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 8)
	body.add_child(column)
	var keys_column := column
	if wide:
		keys_column = VBoxContainer.new()
		keys_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		keys_column.add_theme_constant_override("separation", 8)
		body.add_child(keys_column)

	_heading(column, "Volume", 17)
	for bus: String in SketchPrefs.BUSES:
		var row := HBoxContainer.new()
		var name_label := _text(row, {"Master": "All sound", "Effects": "Effects", "Music": "Music"}[bus])
		name_label.custom_minimum_size.x = 110
		var slider := HSlider.new()
		slider.name = "Volume" + bus
		slider.min_value = 0.0
		slider.max_value = 1.0
		slider.step = 0.05
		slider.value = SketchPrefs.volume(bus)
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.value_changed.connect(func(v: float): SketchPrefs.set_volume(bus, v))
		row.add_child(slider)
		column.add_child(row)

	_heading(column, "Picture", 17)
	var quality_row := HBoxContainer.new()
	for level: String in ["high", "low"]:
		var button := _button(quality_row, "High quality" if level == "high" else "Low (faster)", func():
			SketchPrefs.set_quality(level)
			_refresh())
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_quality_buttons[level] = button
	column.add_child(quality_row)
	_fullscreen = _button(column, "", _toggle_fullscreen)

	# SS-F10b (owner #26): the language, kept per device; "Automatic" follows the portal / the system.
	_heading(column, "Language", 17)
	var language_row := HBoxContainer.new()
	for code: String in [""] + SketchLang.LANGS.keys():
		var button := _button(language_row, "Automatic" if code.is_empty() else SketchLang.LANGS[code], func():
			SketchPrefs.set_language(code)
			_refresh())
		button.name = "Lang_" + (code if not code.is_empty() else "auto")
		button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED if not code.is_empty() else Node.AUTO_TRANSLATE_MODE_INHERIT # a language's own name is never translated
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_language_buttons[code] = button
	column.add_child(language_row)

	_heading(keys_column, "Keys", 17)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 4)
	for action: String in SketchPrefs.REBINDABLE:
		if not InputMap.has_action(action):
			continue
		var label := _text(grid, SketchPrefs.NAMES.get(action, action))
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var key := _button(grid, "", _listen.bind(action))
		key.name = "Key_" + action
		key.custom_minimum_size.x = 120
		_key_buttons[action] = key
	keys_column.add_child(grid)
	_note = _text(outer, "")
	_note.add_theme_color_override("font_color", Color("#ffcf8a"))
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var bottom := HBoxContainer.new()
	_button(bottom, "Reset keys", func():
		SketchPrefs.reset_bindings()
		_note.text = "Keys are back to the defaults."
		_refresh()).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button(bottom, "Close", close).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	outer.add_child(bottom)
	_refresh()

func close() -> void:
	_waiting_for = ""
	closed.emit()
	queue_free()

func _refresh() -> void:
	for level: String in _quality_buttons:
		(_quality_buttons[level] as Button).disabled = SketchPrefs.quality() == level
	# Re-read every time: the player may have left fullscreen with Esc or the browser's own control.
	for code: String in _language_buttons:
		(_language_buttons[code] as Button).disabled = SketchPrefs.language() == code
	_fullscreen.text = tr("Fullscreen: on") if _is_fullscreen() else tr("Fullscreen: off")
	for action: String in _key_buttons:
		var button: Button = _key_buttons[action]
		button.text = tr("Press a key...") if action == _waiting_for else SketchKeys.label(action)

## Called straight from the button press (a user gesture), as browsers require for fullscreen.
func _toggle_fullscreen() -> void:
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if _is_fullscreen() else DisplayServer.WINDOW_MODE_FULLSCREEN)
	_refresh.call_deferred()

## Both fullscreen modes count (exclusive is what some platforms report), so the button always toggles back.
static func _is_fullscreen() -> bool:
	var mode := DisplayServer.window_get_mode()
	return mode == DisplayServer.WINDOW_MODE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN

func _listen(action: String) -> void:
	_waiting_for = action
	_note.text = tr("Press the new key for %s (Esc cancels).") % tr(SketchPrefs.NAMES.get(action, action))
	_refresh()

func _input(event: InputEvent) -> void:
	if _waiting_for.is_empty() or not event is InputEventKey or not event.pressed or event.echo:
		return
	get_viewport().set_input_as_handled()
	var key := event as InputEventKey
	if key.physical_keycode == KEY_ESCAPE:
		_note.text = ""
	else:
		SketchKeys.learn(key)
		var refusal := SketchPrefs.rebind(_waiting_for, key.physical_keycode)
		_note.text = refusal if not refusal.is_empty() else "%s: %s" % [SketchPrefs.NAMES.get(_waiting_for, _waiting_for), SketchKeys.label(_waiting_for)]
	_waiting_for = ""
	_refresh()

## Esc closes the panel (on the title too); while waiting for a key, _input above takes Esc as "cancel".
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()

func _heading(parent: Control, caption: String, size: int) -> Label:
	var label := _text(parent, caption)
	label.add_theme_font_size_override("font_size", size)
	return label

func _text(parent: Control, caption: String) -> Label:
	var label := Label.new()
	label.text = caption
	label.add_theme_font_size_override("font_size", 15)
	label.add_theme_color_override("font_color", Color("#fff6df"))
	parent.add_child(label)
	return label

func _button(parent: Control, caption: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = caption
	button.add_theme_font_size_override("font_size", 15)
	button.pressed.connect(action)
	button.pressed.connect(func(): SketchSound.play("click"))
	parent.add_child(button)
	return button
