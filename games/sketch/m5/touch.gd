extends CanvasLayer
## Gameplay fingers have fixed roles until lifted. Stick and button fingers never count toward orbit.

## SS-F5b: not -2. That is InputEvent.DEVICE_ID_INTERNAL, whose events update the action state but
## never reach any node: Grab could not set a chest down (round.gd listens for the event) and the
## pause button's Esc press was lost. Any other id is delivered like a key press.
const ACTION_DEVICE := 64
const ACTIONS := [&"ping", &"deploy_decoy", &"interact", &"jump"]
const CAPTIONS := ["Ping", "Decoy", "Grab", "Jump"]
## SS-F5b: the pause button's index in _buttons (after the four actions). Without a keyboard it is
## the only way to the pause menu, settings and restart.
const PAUSE := 4
const PAUSE_SIZE := 44.0
## Content pixels from the top: below the tide clock, inside the notch-free area.
const PAUSE_TOP := 92.0
const BUTTON_SIZE := Vector2(55, 48)
const STICK_RADIUS := 49.0
const STICK_TRAVEL := 36.0
const INK := Color(0.114, 0.141, 0.251, 0.93) # Chalk-Pop Craft navy #1D2440
const CHALK := Color("#FFF7E6")
## Gemini's UI kit (art/gemini/ui): 1 round button, 2 pressed, 5 grab hand, 6 ping, 8 decoy, 9 jump.
const UI_ATLAS := "res://art/gemini/ui/ui_atlas.png"
const BUTTON_ICONS := [6, 8, 5, 9]

var move_vector := Vector2.ZERO
var _orbit := Vector2.ZERO
var _chalk: Node
var _surface := Control.new()
var _stick := -1
var _drawing := -1
var _orbiting := false
var _free_fingers: Dictionary = {}
var _buttons: Dictionary = {}
var _focused := true
var _touch_device := false

func _ready() -> void:
	layer = 12
	process_mode = Node.PROCESS_MODE_ALWAYS
	_surface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_surface)
	_surface.draw.connect(_draw_controls)
	_surface.resized.connect(_surface.queue_redraw)
	if DisplayServer.get_name() != "headless":
		var device: Variant = Bridge.device
		_touch_device = DisplayServer.is_touchscreen_available() or (device != null and device.type in ["mobile", "tablet"])
		if _touch_device:
			get_window().size_changed.connect(_resize.call_deferred)
			_resize.call_deferred()
	# SS-F5b: touch players read touch words in How to play and the lessons.
	SketchSettings.touch_wording = _touch_device
	SketchSettings.HOW_TO = SketchSettings._how_to()
	hide()

## SS-F5b: content pixels the stick and buttons take at the bottom of the screen (0 without touch),
## so the lesson pill can sit above them.
func reserved_bottom() -> float:
	return (78.0 + STICK_RADIUS + 10.0) * _control_scale() if _touch_device else 0.0

func _process(_delta: float) -> void:
	var chalk := _active_chalk()
	if chalk != _chalk:
		_reset()
		_chalk = chalk
	visible = is_instance_valid(_chalk)

func _resize() -> void:
	var window := get_window()
	# Fit the title, raid HUD and result card on portrait phones without changing their layouts.
	window.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	window.content_scale_size = Vector2i(maxi(int(_css_width()), 540), 1)
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS

func _active_chalk() -> Node:
	if not _touch_device or not _focused or get_tree().paused or SketchRaidOverlay.menu_open or Lobby.state != Lobby.State.PLAYING:
		return null
	var entry := get_tree().current_scene
	var game: Node = entry.get("game") if entry != null else null
	if not is_instance_valid(game) or not game.is_inside_tree():
		return null
	var round: SketchRound = game.island_round
	if round == null or round.phase >= SketchRound.Phase.ESCAPED:
		return null
	return game.chalk

func take_orbit() -> Vector2:
	var motion := _orbit
	_orbit = Vector2.ZERO
	return motion

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_focused = false
		_reset()
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_focused = true

func _input(event: InputEvent) -> void:
	if not (event is InputEventScreenTouch or event is InputEventScreenDrag):
		return
	var chalk := _active_chalk()
	if chalk == null:
		return
	if chalk != _chalk:
		_reset()
		_chalk = chalk
	if event is InputEventScreenTouch:
		if event.pressed:
			_press(event.index, event.position)
		else:
			_release(event.index, event.position, event.canceled)
	else:
		_drag(event.index, event.position)
	_surface.queue_redraw()
	get_viewport().set_input_as_handled()

func _press(index: int, at: Vector2) -> void:
	if _pause_rect().has_point(at):
		if not _buttons.values().has(PAUSE):
			_buttons[index] = PAUSE
			_pause()
		return
	for i in ACTIONS.size():
		if _button_rect(i).has_point(at):
			if not _buttons.values().has(i):
				_buttons[index] = i
				_send_action(i, true)
			return
	if _stick == -1 and at.distance_to(_stick_center()) <= (STICK_RADIUS + 10.0) * _control_scale():
		_stick = index
		_move_stick(at)
		return

	_free_fingers[index] = at
	if _free_fingers.size() >= 2:
		_orbiting = true
		if _drawing != -1:
			_chalk.cancel_touch_stroke()
			_drawing = -1
	elif not _orbiting and at.x >= _surface.size.x * 0.5:
		_drawing = index
		_chalk.begin_touch_stroke(at)

func _release(index: int, at: Vector2, canceled: bool) -> void:
	if _buttons.has(index):
		var button: int = _buttons[index]
		_buttons.erase(index)
		_send_action(button, false)
	elif index == _stick:
		_stick = -1
		move_vector = Vector2.ZERO
	else:
		_free_fingers.erase(index)
		if index == _drawing:
			_drawing = -1
			if canceled:
				_chalk.cancel_touch_stroke()
			else:
				_chalk.end_touch_stroke(at)
		if _free_fingers.is_empty():
			_orbiting = false

func _drag(index: int, at: Vector2) -> void:
	if index == _stick:
		_move_stick(at)
	elif _free_fingers.has(index):
		var previous: Vector2 = _free_fingers[index]
		_free_fingers[index] = at
		if index == _drawing:
			_chalk.drag_touch_stroke(at)
		elif _orbiting and _free_fingers.size() >= 2:
			_orbit += (at - previous) / float(_free_fingers.size())

func _reset() -> void:
	if is_instance_valid(_chalk):
		_chalk.cancel_touch_stroke()
	for button: int in _buttons.values():
		_send_action(button, false)
	_buttons.clear()
	_free_fingers.clear()
	_stick = -1
	_drawing = -1
	_orbiting = false
	move_vector = Vector2.ZERO
	_orbit = Vector2.ZERO
	_surface.queue_redraw()

## The same press Esc makes, released at once (Gemini on #56: no action left held down). The pause
## menu then takes over, and the touch controls hide while it is open.
func _pause() -> void:
	for pressed in [true, false]:
		var event := InputEventAction.new()
		event.device = ACTION_DEVICE
		event.action = &"ui_cancel"
		event.pressed = pressed
		event.strength = 1.0 if pressed else 0.0
		Input.parse_input_event(event)

func _send_action(button: int, pressed: bool) -> void:
	if button == PAUSE:
		return
	var action: StringName = ACTIONS[button]
	if action == &"ping" or action == &"deploy_decoy":
		if pressed:
			_chalk.use_touch_action(action)
		return
	var event := InputEventAction.new()
	event.device = ACTION_DEVICE
	event.action = action
	event.pressed = pressed
	event.strength = 1.0 if pressed else 0.0
	Input.parse_input_event(event)

func _move_stick(at: Vector2) -> void:
	var offset := (at - _stick_center()) / (STICK_TRAVEL * _control_scale())
	var strength := clampf((offset.length() - 0.12) / 0.88, 0.0, 1.0)
	move_vector = offset.normalized() * strength

func _control_scale() -> float:
	return _surface.size.x / maxf(_css_width(), 1.0)

## SS-F5b: the window's width in CSS pixels. A DPR-3 phone's window is 1170 device pixels wide but 390
## CSS pixels; sizing by device pixels drew the HUD and the controls at a third of their size.
func _css_width() -> float:
	# Every platform (Gemini on #56): the web reports devicePixelRatio, native phones their density.
	return get_window().size.x / maxf(DisplayServer.screen_get_scale(), 1.0)

func _stick_center() -> Vector2:
	var offset := Vector2(67.0, 78.0) * _control_scale() # SS-N16: clear of the bottom edge (was 62)
	return Vector2(offset.x, _surface.size.y - offset.y)

func _button_rect(index: int) -> Rect2:
	var scale_factor := _control_scale()
	var offset := Vector2(69 + (ACTIONS.size() - 1 - index) * 61, 74) # SS-N16: captions inside the screen (was 54)
	return Rect2(_surface.size - offset * scale_factor, BUTTON_SIZE * scale_factor)

## Top right, under the tide clock and inside the display's safe area (notches, Gemini on #56).
func _pause_rect() -> Rect2:
	var scale_factor := _control_scale()
	var size := Vector2.ONE * PAUSE_SIZE * scale_factor
	var right := _surface.size.x - 24.0 * scale_factor # SS-N16: inset from the edge (was 14)
	var top := PAUSE_TOP * scale_factor
	var window := get_window()
	var safe := Rect2(DisplayServer.get_display_safe_area())
	if window != null and safe.has_area() and window.size.x > 0:
		var to_surface := _surface.size.x / float(window.size.x)
		var local := Rect2((safe.position - Vector2(window.position)) * to_surface, safe.size * to_surface)
		if local.size.x > size.x * 4.0 and local.size.y > size.y * 4.0:
			right = minf(right, local.end.x - 24.0 * scale_factor)
			top = maxf(top, local.position.y + 12.0 * scale_factor)
	return Rect2(Vector2(right - size.x, top), size)

func _draw_controls() -> void:
	if not visible:
		return
	var center := _stick_center()
	var scale_factor := _control_scale()
	var stick_radius := STICK_RADIUS * scale_factor
	var kit: Array = preload("res://m2/avatar.gd").frames_for(UI_ATLAS)
	var ring := stick_radius * 1.12
	# SS-N20 (Gemini): a navy disc at 70% and a cream rim, so the stick reads over grass and sand.
	_surface.draw_circle(center, ring * 0.94, Color(INK, 0.7))
	_surface.draw_texture_rect(kit[1], Rect2(center - Vector2(ring, ring), Vector2(ring, ring) * 2.0), false, Color(1, 1, 1, 0.6))
	_surface.draw_arc(center, ring * 0.94, 0, TAU, 48, CHALK, 3.0 * scale_factor, true)
	var knob := 24.0 * scale_factor
	_surface.draw_texture_rect(kit[2], Rect2(center + move_vector * STICK_TRAVEL * scale_factor - Vector2(knob, knob), Vector2(knob, knob) * 2.0), false)
	# Decoy and ping target the centre of the view, so the button finger never changes their aim.
	_surface.draw_arc(_surface.size * 0.5, 5.0, 0, TAU, 16, CHALK, 1.5, true)
	var font := ThemeDB.fallback_font
	for i in ACTIONS.size():
		var rect := _button_rect(i)
		var pressed := _buttons.values().has(i)
		var side := maxf(rect.size.x, rect.size.y) * 1.08
		var disc := Rect2(rect.get_center() - Vector2(side, side) * 0.5, Vector2(side, side))
		_surface.draw_texture_rect(kit[BUTTON_ICONS[i]], disc, false, Color(0.75, 0.75, 0.8) if pressed else Color.WHITE)
		var caption := tr(CAPTIONS[i]) # SS-F5b: in the player's language
		var points := int(14 * scale_factor)
		var width := font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x
		var at := Vector2(rect.get_center().x - width * 0.5, disc.end.y + points * 0.2)
		_surface.draw_string_outline(font, at, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, points, int(6 * scale_factor), INK)
		_surface.draw_string(font, at, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, points, CHALK)
	# The pause button: two bars, drawn (no font has to carry the glyph).
	var pause := _pause_rect()
	var pause_style := StyleBoxFlat.new()
	pause_style.bg_color = INK
	pause_style.border_color = CHALK
	pause_style.set_border_width_all(2)
	pause_style.set_corner_radius_all(12)
	_surface.draw_style_box(pause_style, pause)
	var bar := Vector2(pause.size.x * 0.13, pause.size.y * 0.42)
	for side in [-1.0, 1.0]:
		var bar_center := pause.get_center() + Vector2(side * pause.size.x * 0.14, 0)
		_surface.draw_rect(Rect2(bar_center - bar * 0.5, bar), CHALK)
