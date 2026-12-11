class_name SketchSettings
extends RefCounted
## Per-device player settings (SS-M5.1): the chosen hero, sound, and whether the first-minute lessons
## were finished. Kept apart from the airship save, which belongs to whoever hosts the room.

const PATH := "user://settings.cfg"
const HEROES := ["Knight", "Mage", "Rogue", "Barbarian"] # the order of SketchAvatar.MODELS

## SS-F4a (owner #25): every key named for this player's keyboard (Z Q S D on AZERTY, and so on).
static var HOW_TO := _how_to()

## SS-F5b: set by Touch on phones and tablets; How to play and the lessons then name the touch
## controls instead of keys and mouse buttons.
static var touch_wording := false

static func _how_to() -> String:
	var k := func(action: String) -> String: return SketchKeys.label(action)
	var t := func(text: String) -> String: return TranslationServer.translate(text) # SS-F10b: in the player's language
	if touch_wording:
		return (t.call("Move: the stick at the bottom left   ·   Jump and Grab: the buttons at the bottom right") + "\n"
			+ t.call("Camera: drag with two fingers") + "\n"
			+ t.call("Chalk: draw with one finger on the right half of the screen.") + "\n"
			+ "  " + t.call("A line across a gap = bridge.   A ring around you = shield.") + "\n"
			+ "  " + t.call("A loop on the water by the dock = raft. Step onto it with treasure and it sails.") + "\n"
			+ "  " + t.call("More treasure? Tap Grab on the raft to set a chest down, fetch the next, then step aboard.") + "\n"
			+ t.call("Decoy and Ping buttons: they work at the middle of the screen   ·   Spring: draw a V   ·   Oval on the ground = slippery patch") + "\n"
			+ t.call("Pause: the button with two bars, top right") + "\n"
			+ t.call("Carry treasure to the dock and sail before the tide. Bring it home to build airship upgrades.") + "\n"
			+ t.call("Your hero: %s") % SketchHeroes.describe(hero()))
	return (t.call("Move: %s   ·   Jump: %s   ·   Pick up / use: %s") % [SketchKeys.move_label(), k.call("jump"), k.call("interact")] + "\n"
		+ t.call("Camera: hold the right mouse button and drag (or %s / %s)   ·   Zoom: mouse wheel") % [k.call("camera_left"), k.call("camera_right")] + "\n"
		+ t.call("Chalk: hold the left mouse button and draw.") + "\n"
		+ "  " + t.call("A line across a gap = bridge.   A ring around you = shield.") + "\n"
		+ "  " + t.call("A loop on the water by the dock = raft. Step onto it with treasure and it sails.") + "\n"
		+ "  " + t.call("More treasure? Press %s on the raft to set a chest down, fetch the next, then step aboard.") % k.call("interact") + "\n"
		+ t.call("Decoy: %s (at the mouse pointer)   ·   Spring: V   ·   Oval on the ground = slippery patch") % k.call("deploy_decoy") + "\n"
		+ (t.call("Ping: %s or the middle mouse button") % k.call("ping") + "   ·   " if InputMap.has_action("ping") else "")
		+ t.call("Pause: Esc or P") + "\n"
		+ t.call("Carry treasure to the dock and sail before the tide. Bring it home to build airship upgrades.") + "\n"
		+ t.call("Your hero: %s") % SketchHeroes.describe(hero()))

static var _cfg: ConfigFile

static func _file() -> ConfigFile:
	if _cfg == null:
		_cfg = ConfigFile.new()
		_cfg.load(PATH) # a missing file just means defaults
	return _cfg

static func get_value(key: String, fallback: Variant) -> Variant:
	return _file().get_value("player", key, fallback)

static func set_value(key: String, value: Variant) -> void:
	_file().set_value("player", key, value)
	_file().save(PATH)

static func hero() -> int:
	return clampi(int(get_value("hero", 0)), 0, HEROES.size() - 1)

static func reset_for_tests() -> void:
	_cfg = ConfigFile.new()
