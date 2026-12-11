extends CanvasLayer
class_name SketchFeatsPanel
## SS-F8a (owner #11): the list of feats on this device, earned ones lit. Esc or Close shuts it.

signal closed

func _ready() -> void:
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.05, 0.08, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.layout_direction = Control.LAYOUT_DIRECTION_APPLICATION_LOCALE
	add_child(center)
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.11, 0.21, 0.29, 0.97)
	style.set_corner_radius_all(16)
	for side in [SIDE_LEFT, SIDE_RIGHT, SIDE_TOP, SIDE_BOTTOM]:
		style.set_content_margin(side, 16)
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	panel.add_child(column)
	var earned := SketchFeats.earned()
	var heading := Label.new()
	heading.text = tr("Feats  %d / %d") % [earned.size(), SketchFeats.LIST.size()]
	heading.add_theme_font_size_override("font_size", 24)
	column.add_child(heading)
	for row: Array in SketchFeats.LIST:
		var done := earned.has(row[0])
		var line := Label.new()
		line.name = "Feat_" + String(row[0])
		line.text = "%s — %s%s" % [tr(row[1]), tr(row[2]), tr(" · earned") if done else ""] # no star glyphs: the web font lacks them
		line.add_theme_color_override("font_color", Color("#ffd27a") if done else Color("#9fb3c2"))
		line.add_theme_font_size_override("font_size", 15)
		column.add_child(line)
	var close_button := Button.new()
	close_button.text = "Close"
	close_button.custom_minimum_size.y = 36
	close_button.pressed.connect(close)
	column.add_child(close_button)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()

func close() -> void:
	closed.emit()
	queue_free()
