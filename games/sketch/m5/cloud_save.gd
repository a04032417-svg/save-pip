class_name SketchCloud
extends RefCounted
## SS-27 (owner #27): the web save also lives in the portal's storage (Playgama Bridge), which on
## portals with accounts follows the player across devices and private windows. IndexedDB stays the
## source of truth: the portal copy is written after every committed change and read once at launch,
## and it replaces the local save only when it is further along — never a downgrade, never a merge of
## two different saves (Gemini's guards: asynchronous, bounded wait, failures never block the game).

const KEY := "sketch_airship_v1"
const MAX_CHARS := 60000 # well under portal value limits; a save is a few kilobytes
const PULL_SECONDS := 3.0

## Off until this launch has compared the portal copy with the local save: a new device's empty
## first-launch save must never overwrite the portal copy before it is read (caught by web_save.py).
static var launch_checked := false
static var _sending := false
static var _queued := ""

## How far a save has come: every committed write adds a settlement receipt or an upgrade.
static func progress(save: Dictionary) -> int:
	return (save.get("receipts", {}) as Dictionary).size() + (save.get("upgrades", []) as Array).size() \
		+ (save.get("settled_rounds", []) as Array).size()

## True when the portal copy should replace the local save.
static func should_adopt(local: Dictionary, remote: Dictionary) -> bool:
	return not remote.is_empty() and not SketchSave.migrate(remote).is_empty() and progress(remote) > progress(local)

static func _storage() -> Object:
	if not OS.has_feature("web") or not Engine.get_main_loop() is SceneTree:
		return null
	var bridge := (Engine.get_main_loop() as SceneTree).root.get_node_or_null("Bridge")
	return bridge.get("storage") as Object if bridge != null else null

## Write the committed save to the portal (latest wins; a write in flight queues the next one).
static func push(save: Dictionary) -> void:
	var storage := _storage()
	if storage == null or not launch_checked or progress(save) == 0:
		return
	var text := JSON.stringify(save)
	if text.length() > MAX_CHARS:
		return
	if _sending:
		_queued = text
		return
	_sending = true
	storage.call("set", KEY, text, func(_ok: bool) -> void:
		_sending = false
		if not _queued.is_empty():
			var next := _queued
			_queued = ""
			push(JSON.parse_string(next)))

## The portal copy, or {} when there is none, on error, off the web, or after PULL_SECONDS.
static func pull() -> Dictionary:
	var storage := _storage()
	if storage == null:
		return {}
	var box := {"done": false, "value": {}}
	storage.call("get", KEY, func(ok: bool, value: Variant) -> void:
		if ok and value is String and not String(value).is_empty():
			var parsed: Variant = JSON.parse_string(value)
			if parsed is Dictionary:
				box["value"] = parsed
		box["done"] = true)
	var tree := Engine.get_main_loop() as SceneTree
	var deadline := Time.get_ticks_msec() + int(PULL_SECONDS * 1000.0)
	while not box["done"] and Time.get_ticks_msec() < deadline:
		await tree.process_frame
	return box["value"]
