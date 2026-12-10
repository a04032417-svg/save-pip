class_name SketchSettings
extends RefCounted
## Per-device player settings (SS-M5.1): the chosen hero, sound, and whether the first-minute lessons
## were finished. Kept apart from the airship save, which belongs to whoever hosts the room.

const PATH := "user://settings.cfg"
const HEROES := ["Knight", "Mage", "Rogue", "Barbarian"] # the order of SketchAvatar.MODELS

const HOW_TO := ("Move: W A S D   ·   Jump: Space   ·   Pick up / use: E\n"
	+ "Camera: hold the right mouse button and drag (or Q / R)   ·   Zoom: mouse wheel\n"
	+ "Chalk: hold the left mouse button and draw.\n"
	+ "  A line across a gap = bridge.   A ring around you = shield.\n"
	+ "  A loop on the water by the dock = raft. Step onto it with treasure and it sails.\n"
	+ "  More treasure? Press E on the raft to set a chest down, fetch the next, then step aboard.\n"
	+ "Decoy: F (at the mouse pointer)   ·   Spring: V   ·   Oval on the ground = slippery patch\n"
	+ "Pause: Esc or P\n"
	+ "Carry treasure to the dock and sail before the tide. Bring it home to build airship upgrades.")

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
