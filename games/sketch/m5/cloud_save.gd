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
static var _send_token := 0
static var _send_seq := 0
const SET_SECONDS := 10.0

## How far a save has come: every committed write adds a settlement receipt or an upgrade. Fields of
## the wrong type count as empty, so a malformed portal copy can never stop the game loading (Codex P2).
static func progress(save: Dictionary) -> int:
	return _count(save.get("receipts")) + _count(save.get("upgrades")) + _count(save.get("settled_rounds"))

static func _count(value: Variant) -> int:
	return (value as Dictionary).size() if value is Dictionary else ((value as Array).size() if value is Array else 0)

## True when the portal copy should replace the local save (judged on the migrated, repaired copy).
static func should_adopt(local: Dictionary, remote: Dictionary) -> bool:
	if remote.is_empty():
		return false
	var readable := SketchSave.migrate(remote)
	return not readable.is_empty() and progress(readable) > progress(local)

static func _storage() -> Object:
	if not OS.has_feature("web") or not Engine.get_main_loop() is SceneTree:
		return null
	var bridge := (Engine.get_main_loop() as SceneTree).root.get_node_or_null("Bridge")
	return bridge.get("storage") as Object if bridge != null else null

## Write the committed save to the portal. Writes go one at a time; before each, the portal copy is
## read and the write is skipped if the portal already holds more progress (another tab or device got
## there first: an older snapshot never replaces a newer one; Codex P2 on #51).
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
	var read: Dictionary = await pull()
	if not may_replace(read, save):
		_finish_send()
		return
	_send_seq += 1 # a counter, never a clock reading: two sends can never share a token (Gemini on #51)
	var token := _send_seq
	_send_token = token
	storage.call("set", KEY, text, func(_ok: bool) -> void:
		if _send_token == token:
			_finish_send())
	# A portal that never answers must not stall uploads for the rest of the session (Gemini on #51).
	await (Engine.get_main_loop() as SceneTree).create_timer(SET_SECONDS, true, false, true).timeout
	if _sending and _send_token == token:
		_finish_send()

## True when the portal copy in `read` may be replaced by `save`: the read worked, and the portal holds
## neither more progress nor a save this build cannot read (a newer version is never overwritten;
## Gemini on #51).
static func may_replace(read: Dictionary, save: Dictionary) -> bool:
	if not bool(read.get("ok", false)):
		return false
	var remote: Dictionary = read.get("save", {})
	if remote.is_empty():
		return true
	var readable := SketchSave.migrate(remote)
	return not readable.is_empty() and progress(readable) <= progress(save)

static func _finish_send() -> void:
	_sending = false
	_send_token = 0
	if not _queued.is_empty():
		var next: Variant = JSON.parse_string(_queued)
		_queued = ""
		if next is Dictionary:
			push(next)

## {"ok": true, "save": portal copy or {}} after a successful read (an empty portal is ok too);
## {"ok": false} on error, off the web, or after PULL_SECONDS (Codex P1 on #51: a failed read must
## never look like an empty portal, or the next upload would erase real progress).
static func pull() -> Dictionary:
	var storage := _storage()
	if storage == null:
		return {"ok": false}
	var box := {"done": false, "ok": false, "save": {}}
	storage.call("get", KEY, func(ok: bool, value: Variant) -> void:
		box["ok"] = ok
		if ok and value is String and not String(value).is_empty():
			var parsed: Variant = JSON.parse_string(value)
			if parsed is Dictionary:
				box["save"] = parsed
			else:
				box["ok"] = false # unreadable: treat like a failed read, never overwrite it blindly
		box["done"] = true)
	var tree := Engine.get_main_loop() as SceneTree
	var deadline := Time.get_ticks_msec() + int(PULL_SECONDS * 1000.0)
	while not box["done"] and Time.get_ticks_msec() < deadline:
		await tree.process_frame
	if not box["done"]:
		return {"ok": false}
	return {"ok": box["ok"], "save": box["save"]}
