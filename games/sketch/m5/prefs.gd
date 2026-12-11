class_name SketchPrefs
extends Node
## SS-F4b (owner list #24): player settings applied at start and changed from the Settings panel.
## - volume per bus: Master, Effects (all sounds), Music (for the soundtrack);
## - quality: High (2x MSAA on the web / as the project says, full resolution) or Low (no MSAA, 75%
##   3D resolution); shadows stay on in both (Gemini: they ground the platforms and gaps);
## - keyboard rebinding for the play actions; joypad and touch events are never touched (Codex F5).
## Everything is kept in user://settings.cfg through SketchSettings.

const BUSES := ["Master", "Effects", "Music"]
const REBINDABLE := ["move_forward", "move_left", "move_back", "move_right", "jump", "interact",
	"deploy_decoy", "ping", "camera_left", "camera_right"]
const NAMES := {"move_forward": "Forward", "move_left": "Left", "move_back": "Back", "move_right": "Right",
	"jump": "Jump", "interact": "Grab / use", "deploy_decoy": "Decoy", "ping": "Ping",
	"camera_left": "Camera left", "camera_right": "Camera right"}
## Keys the game or the browser needs for itself (pause, fullscreen, focus, confirm).
const RESERVED := [KEY_ESCAPE, KEY_P, KEY_F11, KEY_F12, KEY_TAB, KEY_ENTER, KEY_KP_ENTER]

static var _defaults := {} # action -> physical keycode from the project

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# SS-F10b (owner #26): the saved language (or the portal's / system's). The game world and HUD are
	# placed by hand and never mirror; the menus (title, pause, settings) mirror for Arabic themselves.
	get_tree().root.set_layout_direction(Window.LAYOUT_DIRECTION_LTR)
	SketchLang.apply(language())
	SketchSettings.HOW_TO = SketchSettings._how_to()
	for action: String in REBINDABLE:
		if InputMap.has_action(action) and not _defaults.has(action):
			_defaults[action] = _physical(action)
	ensure_buses()
	for bus: String in BUSES:
		set_volume(bus, volume(bus), false)
	set_quality(quality(), false)
	for action: String in REBINDABLE:
		var saved := int(SketchSettings.get_value("bind_" + action, KEY_NONE))
		if saved != KEY_NONE:
			_assign(action, saved)
	_keys_changed() # the help text shows the restored keys from the start (Codex P2 on #44)

static func ensure_buses() -> void:
	for bus: String in ["Effects", "Music"]:
		if AudioServer.get_bus_index(bus) < 0:
			AudioServer.add_bus()
			var index := AudioServer.bus_count - 1
			AudioServer.set_bus_name(index, bus)
			AudioServer.set_bus_send(index, "Master")

# --- volume -------------------------------------------------------------------------------------

static func volume(bus: String) -> float:
	return clampf(float(SketchSettings.get_value("volume_" + bus.to_lower(), 0.8 if bus == "Music" else 1.0)), 0.0, 1.0)

static func set_volume(bus: String, value: float, save := true) -> void:
	value = clampf(value, 0.0, 1.0)
	var index := AudioServer.get_bus_index(bus)
	if index >= 0:
		AudioServer.set_bus_volume_db(index, linear_to_db(maxf(value, 0.0001)))
		# Master mute stays owned by SketchSound (the Sound on/off switch and the portal's audio).
		if bus != "Master":
			AudioServer.set_bus_mute(index, value <= 0.001)
	if save:
		SketchSettings.set_value("volume_" + bus.to_lower(), value)

# --- quality ------------------------------------------------------------------------------------

static func quality() -> String:
	return str(SketchSettings.get_value("quality", "high"))

static func set_quality(level: String, save := true) -> void:
	level = "low" if level == "low" else "high"
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		var root := tree.root
		if level == "low":
			root.msaa_3d = Viewport.MSAA_DISABLED
			root.scaling_3d_scale = 0.75
		else:
			# The value for this platform (project.godot overrides it for the web; Codex P2 on #44).
			root.msaa_3d = int(ProjectSettings.get_setting_with_override("rendering/anti_aliasing/quality/msaa_3d")) as Viewport.MSAA
			root.scaling_3d_scale = 1.0
	if save:
		SketchSettings.set_value("quality", level)

# --- key rebinding ------------------------------------------------------------------------------

## Returns "" when bound, or why the key was refused (reserved, or already used by another action).
static func rebind(action: String, physical: Key) -> String:
	if not REBINDABLE.has(action) or not InputMap.has_action(action):
		return SketchLang.t("This action cannot be changed.")
	if physical == KEY_NONE:
		return SketchLang.t("That key cannot be used.") # some layouts and browsers report no physical key (Gemini on #44)
	if RESERVED.has(physical):
		return SketchLang.t("%s is kept for the game or the browser.") % OS.get_keycode_string(physical)
	for other: String in REBINDABLE:
		if other != action and InputMap.has_action(other) and _physical(other) == physical:
			return SketchLang.t("%s is already used for %s.") % [OS.get_keycode_string(physical), SketchLang.t(NAMES.get(other, other))]
	_assign(action, physical)
	SketchSettings.set_value("bind_" + action, int(physical))
	_keys_changed()
	return ""

## "" means automatic (the portal's or the system's language).
static func language() -> String:
	return str(SketchSettings.get_value("language", ""))

static func set_language(code: String) -> void:
	SketchSettings.set_value("language", code)
	SketchLang.apply(code)
	SketchSettings.HOW_TO = SketchSettings._how_to()

## The help text and any HUD key bar on screen show the new keys at once (Codex P2 on #44).
static func _keys_changed() -> void:
	SketchSettings.HOW_TO = SketchSettings._how_to()
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null:
		tree.call_group("key_hints", "refresh_keys")

static func reset_bindings() -> void:
	for action: String in REBINDABLE:
		if _defaults.has(action) and InputMap.has_action(action):
			_assign(action, _defaults[action])
		SketchSettings.set_value("bind_" + action, KEY_NONE)
	_keys_changed()

static func _physical(action: String) -> Key:
	for event in InputMap.action_get_events(action):
		if event is InputEventKey:
			return (event as InputEventKey).physical_keycode
	return KEY_NONE

## Swaps the keyboard key of an action; mouse, joypad and touch events stay as they are.
static func _assign(action: String, physical: Key) -> void:
	for event in InputMap.action_get_events(action):
		if event is InputEventKey:
			InputMap.action_erase_event(action, event)
	var key := InputEventKey.new()
	key.physical_keycode = physical
	InputMap.action_add_event(action, key)
