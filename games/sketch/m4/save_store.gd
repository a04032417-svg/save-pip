class_name SketchSave
extends RefCounted
## Host-owned airship save (SS-M4). Loot becomes durable only through settle(), which credits a
## round's salvage and trophies and records its round_id in one atomic write, so a retry or a crash
## can never award the same round twice. Clients only ever see snapshot().

const SCHEMA := 1
const MAX_SETTLED := 512 # older round ids can no longer be retried, so the list stays bounded

var path: String
var data: Dictionary = {}
## Why the last load fell back ("" when the main file loaded cleanly).
var load_note := ""
## Set when the file on disk comes from a newer game version: never overwrite it.
## Star bonus paid by the last successful settle (for the "new stars" notice).
var last_bonus := 0
var read_only := false
## True when the main file is known to be valid (it loaded cleanly or we just wrote it). Only a
## valid main file may replace the backup, so a recovery never overwrites the good .bak.
var _main_valid := false

func _init(save_path: String = "user://airship.json") -> void:
	path = save_path
	data = defaults()

static func defaults() -> Dictionary:
	return {
		"schema": SCHEMA,
		"salvage": 0,
		"upgrades": [],
		"trophies": {},
		"cosmetics": [],
		"settled_rounds": [],
		"stages": {}, # SS-M5.2: stage id -> best stars
	}

## Loads the main file, then the previous version (.bak), then defaults. A leftover .tmp from an
## interrupted write is never trusted.
func load_save() -> bool:
	load_note = ""
	read_only = false
	_main_valid = false
	for candidate: String in [path, path + ".bak"]:
		var parsed := _read(candidate)
		if parsed.is_empty():
			continue
		var migrated := migrate(parsed)
		if migrated.is_empty():
			load_note = "unsupported schema in " + candidate
			read_only = true
			continue
		data = migrated
		_main_valid = candidate == path
		if candidate != path:
			load_note = "main save unreadable; restored the previous version"
		return true
	data = defaults()
	if load_note.is_empty():
		load_note = "no save yet" if not FileAccess.file_exists(path) else "save unreadable; started fresh"
	return false

## Upgrades an older save dictionary to SCHEMA. Returns {} for a schema from the future.
static func migrate(raw: Dictionary) -> Dictionary:
	var out := raw.duplicate(true)
	var version := int(out.get("schema", 0))
	if version > SCHEMA:
		return {}
	if version < 1:
		# v0 (prototype) had only salvage and trophies and no settlement record.
		out["schema"] = 1
		out["upgrades"] = out.get("upgrades", [])
		out["cosmetics"] = out.get("cosmetics", [])
		out["settled_rounds"] = []
	var base := defaults()
	for key: String in base:
		var value: Variant = out.get(key)
		# JSON numbers come back as floats; only containers must keep their exact type.
		var numeric := value is int or value is float
		if base[key] is int:
			out[key] = int(value) if numeric else base[key]
		elif typeof(value) != typeof(base[key]):
			out[key] = base[key]
	out["salvage"] = maxi(int(out["salvage"]), 0)
	return out

func is_settled(round_id: String) -> bool:
	return data["settled_rounds"].has(round_id)

## Credits one extraction exactly once. Returns false (and changes nothing) for an empty or
## already-settled round_id, or when the write fails.
func settle(round_id: String, salvage: int, trophies: Dictionary, stage_id: String = "", stars: int = 0) -> bool:
	last_bonus = 0
	if read_only or round_id.is_empty() or is_settled(round_id) or salvage < 0:
		return false
	var next := data.duplicate(true)
	next["salvage"] = int(next["salvage"]) + salvage
	# SS-M5.2: best stars per stage; each star above the old best pays STAR_BONUS once (same atomic write).
	var bonus := 0
	if not stage_id.is_empty() and stars > 0:
		var best := int((next["stages"] as Dictionary).get(stage_id, 0))
		if stars > best:
			(next["stages"] as Dictionary)[stage_id] = mini(stars, 3)
			bonus = (mini(stars, 3) - best) * SketchStages.STAR_BONUS
			next["salvage"] = int(next["salvage"]) + bonus
	var shelf: Dictionary = next["trophies"]
	for item: String in trophies:
		shelf[item] = int(shelf.get(item, 0)) + maxi(int(trophies[item]), 0)
	var settled: Array = next["settled_rounds"]
	settled.append(round_id)
	while settled.size() > MAX_SETTLED:
		settled.pop_front()
	if not _write_atomic(next):
		return false
	data = next
	last_bonus = bonus
	return true

## Spends salvage on a workbench upgrade in one atomic write. Returns "" on success or the reason
## it was refused (nothing changes then).
func buy(upgrade_id: String) -> String:
	if read_only:
		return "save is from a newer version"
	var why := SketchUpgrades.refusal(upgrade_id, data["upgrades"], int(data["salvage"]))
	if not why.is_empty():
		return why
	var next := data.duplicate(true)
	next["salvage"] = int(next["salvage"]) - int(SketchUpgrades.row(upgrade_id)["cost"])
	(next["upgrades"] as Array).append(upgrade_id)
	if not _write_atomic(next):
		return "could not write the save"
	data = next
	return ""

## What clients may see: everything except the settlement bookkeeping.
func snapshot() -> Dictionary:
	var view := data.duplicate(true)
	view.erase("settled_rounds")
	return view

static func new_round_id() -> String:
	var bytes := Crypto.new().generate_random_bytes(16)
	return bytes.hex_encode()

## Tests set this to run the web write path (_write_direct) on the desktop.
var force_direct := false

func _write_atomic(next: Dictionary) -> bool:
	if OS.has_feature("web") or force_direct:
		return _write_direct(next)
	var tmp := path + ".tmp"
	var file := FileAccess.open(tmp, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(next, "\t"))
	file.flush()
	var ok := file.get_error() == OK
	file.close()
	if not ok:
		DirAccess.remove_absolute(_abs(tmp))
		return false
	# Keep the previous version so a damaged main file can still be restored.
	if _main_valid and FileAccess.file_exists(path):
		DirAccess.copy_absolute(_abs(path), _abs(path + ".bak"))
	if DirAccess.rename_absolute(_abs(tmp), _abs(path)) != OK:
		return false
	_main_valid = true
	return true

## Web (SS-M5, Gemini): the browser file system (IndexedDB) does not promise an atomic rename, so the
## save is written in place and closed cleanly; a failed write leaves memory unchanged.
func _write_direct(next: Dictionary) -> bool:
	# Keep the last good save first, so a write cut short in the browser can still be restored from
	# .bak; a damaged main file never overwrites a good backup (Codex P1).
	# SS-M5.4 (Codex release blocker): the main file is truncated below, so a valid main is only
	# overwritten once its copy in .bak exists and reads back as a save. Otherwise the write is refused
	# (settle/buy report failure, the host retries) and the only good save stays untouched.
	if _main_valid and FileAccess.file_exists(path):
		var backup := path + ".bak"
		if DirAccess.copy_absolute(_abs(path), _abs(backup)) != OK or _read(backup).is_empty():
			return false
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(next, "\t"))
	file.flush()
	var ok := file.get_error() == OK
	file.close()
	_main_valid = ok
	return ok

static func _read(file_path: String) -> Dictionary:
	if not FileAccess.file_exists(file_path):
		return {}
	var json := JSON.new() # an instance reports errors to us instead of the engine log
	if json.parse(FileAccess.get_file_as_string(file_path)) != OK:
		return {}
	return json.data if json.data is Dictionary else {}

static func _abs(file_path: String) -> String:
	return ProjectSettings.globalize_path(file_path)
