class_name SketchKeys
extends RefCounted
## SS-F4a (owner list #25): key names as printed on THIS player's keyboard. Movement is bound to
## physical key positions (W A S D on QWERTY), so an AZERTY player is shown Z Q S D, and so on.
## Falls back to the QWERTY name when the layout gives nothing usable (e.g. some web browsers).

const MOUSE := {MOUSE_BUTTON_LEFT: "LMB", MOUSE_BUTTON_RIGHT: "RMB", MOUSE_BUTTON_MIDDLE: "MMB"}
## Desktop display servers can name a physical key for the current layout; the web one cannot, so there
## the names are learned from the player's own key presses (the browser reports what the key prints).
const LAYOUT_AWARE := ["Windows", "macOS", "X11", "Wayland"]
static var learned := {} # physical keycode -> printed name

## Remembers what a pressed key prints. Returns true when a shown name changes (HUD redraws then).
static func learn(event: InputEventKey) -> bool:
	if event.physical_keycode == KEY_NONE or event.key_label == KEY_NONE:
		return false
	var printed := OS.get_keycode_string(event.key_label)
	if printed.length() != 1 or learned.get(event.physical_keycode, "") == printed.to_upper():
		return false
	learned[event.physical_keycode] = printed.to_upper()
	SketchSettings.HOW_TO = SketchSettings._how_to() # menus opened from now on use the new names
	return true

## The first key (or mouse button) bound to an action, as the player sees it.
static func label(action: String) -> String:
	if not InputMap.has_action(action):
		return "?"
	for event in InputMap.action_get_events(action):
		if event is InputEventKey:
			return key_name(event as InputEventKey)
	for event in InputMap.action_get_events(action):
		if event is InputEventMouseButton:
			return MOUSE.get((event as InputEventMouseButton).button_index, "Mouse")
	return "?"

static func key_name(event: InputEventKey) -> String:
	var fallback := OS.get_keycode_string(event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode)
	if event.physical_keycode == KEY_NONE:
		return fallback
	if learned.has(event.physical_keycode):
		return learned[event.physical_keycode]
	if not LAYOUT_AWARE.has(DisplayServer.get_name()):
		return fallback
	var local := DisplayServer.keyboard_get_label_from_physical(event.physical_keycode)
	var shown := OS.get_keycode_string(local) if local != KEY_NONE else ""
	# Only a single printable character (or a known named key) is trusted; anything else falls back.
	if shown.length() == 1 or shown == fallback:
		return shown.to_upper()
	return fallback

## The four movement keys as one cap, e.g. "WASD" or "ZQSD".
static func move_label() -> String:
	var out := ""
	for action: String in ["move_forward", "move_left", "move_back", "move_right"]:
		out += label(action)
	return out if out.length() == 4 else "WASD"
