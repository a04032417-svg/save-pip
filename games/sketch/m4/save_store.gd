class_name SketchSave
extends RefCounted
## Host-owned airship progression. A settlement receipt is committed with the loot and is also
## the idempotency record for journal replay. Clients see the public snapshot and their raid receipt.

const SCHEMA := 1
static var _native_mutex := Mutex.new()
static var _web_database: JavaScriptObject

# IndexedDB serializes read/write transactions across tabs, including their initial read. Godot's
# IDBFS files are per-tab snapshots, so only read them when importing a profile for the first time.
const WEB_DATABASE := """
globalThis.sketchAirshipDatabase = (() => {
	let connection;
	function connect() {
		connection ??= new Promise((resolve, reject) => {
			const open = indexedDB.open('sketch-airship', 1);
			open.onupgradeneeded = () => open.result.createObjectStore('profiles');
			open.onsuccess = () => {
				const db = open.result;
				db.onversionchange = () => {
					db.close();
					connection = null;
				};
				resolve(db);
			};
			open.onerror = open.onblocked = () => reject();
		}).catch(error => {
			connection = null;
			throw error;
		});
		return connection;
	}
	return {
		run(key, apply, done) {
			connect().then(db => {
				const tx = db.transaction('profiles', 'readwrite', { durability: 'strict' });
				const store = tx.objectStore('profiles');
				const request = store.get(key);
				tx.oncomplete = () => done(true);
				tx.onabort = () => done(false);
				request.onsuccess = () => {
					const record = { current: request.result ?? '', next: null };
					try {
						apply(record);
						if (record.next !== null) store.put(record.next, key);
					} catch (_) {
						tx.abort();
					}
				};
			}).catch(() => done(false));
		}
	};
})()
"""

class WebRequest:
	signal completed(ok: bool)

var path: String
var data: Dictionary = {}
## Why the last load fell back ("" when the main file loaded cleanly).
var load_note := ""
## Star bonus paid by the last successful settle (for the "new stars" notice).
var last_bonus := 0
## A profile from a newer build must remain untouched.
var read_only := false
var available := true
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
		"settled_rounds": [], # legacy settlement IDs
		"receipts": {},
		"best_times": {}, # stage id -> fastest qualifying escape, in seconds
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
	return data["receipts"].has(round_id) or data["settled_rounds"].has(round_id)

func receipt(round_id: String) -> Dictionary:
	var saved: Dictionary = data["receipts"].get(round_id, {})
	if saved.is_empty():
		return {}
	return {"loot": int(saved["loot"]), "bonus": int(saved["bonus"]), "total": int(saved["total"])}

## Synchronous file-store operations used on desktop.
func settle(round_id: String, salvage: int, trophies: Dictionary, stage_id: String = "", stars: int = 0, seconds: float = -1.0) -> bool:
	if OS.has_feature("web") or not _valid_round_id(round_id) or salvage < 0:
		return false
	_native_mutex.lock()
	load_save()
	var result := _commit(round_id, settlement(salvage, trophies, stage_id, stars, seconds), _write_atomic)
	var credited: bool = result.get("credited", false)
	last_bonus = int(result["receipt"]["bonus"]) if credited else 0
	_native_mutex.unlock()
	return credited

func buy(upgrade_id: String) -> String:
	if OS.has_feature("web"):
		return "could not write the save"
	_native_mutex.lock()
	load_save()
	var refusal := _purchase(upgrade_id)
	if refusal.is_empty() and not _write_atomic(data):
		load_save()
		refusal = "could not write the save"
	_native_mutex.unlock()
	return refusal

func _purchase(upgrade_id: String) -> String:
	if read_only:
		return "save is from a newer version"
	var why := SketchUpgrades.refusal(upgrade_id, data["upgrades"], int(data["salvage"]))
	if not why.is_empty():
		return why
	data["salvage"] = int(data["salvage"]) - int(SketchUpgrades.row(upgrade_id)["cost"])
	(data["upgrades"] as Array).append(upgrade_id)
	return ""

static func settlement(salvage: int, trophies: Dictionary, stage_id: String, stars: int, seconds: float) -> Dictionary:
	return {"loot": salvage, "trophies": trophies.duplicate(), "stage": stage_id, "stars": stars, "seconds": seconds}

func _credit(round_id: String, award: Dictionary) -> Dictionary:
	if read_only or is_settled(round_id):
		return {}
	var next := data.duplicate(true)
	var loot := int(award["loot"])
	var stage_id := String(award["stage"])
	var stars := clampi(int(award["stars"]), 0, 3)
	var seconds := float(award["seconds"])
	var bonus := 0
	if not stage_id.is_empty() and stars > 0:
		var best := int(next["stages"].get(stage_id, 0))
		if stars > best:
			next["stages"][stage_id] = stars
			bonus = (stars - best) * SketchStages.STAR_BONUS
		if is_finite(seconds) and seconds >= 0.0 and seconds < float(next["best_times"].get(stage_id, INF)):
			next["best_times"][stage_id] = seconds
	next["salvage"] = int(next["salvage"]) + loot + bonus
	var shelf: Dictionary = next["trophies"]
	for item: String in award["trophies"]:
		shelf[item] = int(shelf.get(item, 0)) + maxi(int(award["trophies"][item]), 0)
	next["receipts"][round_id] = {"loot": loot, "bonus": bonus, "total": loot + bonus}
	return next

## Load the committed profile and discover durable work left by a previous session.
func refresh() -> Dictionary:
	if OS.has_feature("web"):
		return await _web_transaction(func(store: SketchSave, record: Dictionary) -> Dictionary:
			return record["pending"].duplicate(true))
	_native_mutex.lock()
	load_save()
	var pending := {}
	var directory := path + ".pending"
	var journal := DirAccess.open(directory)
	if journal != null:
		for name: String in journal.get_files():
			if name.get_extension() == "json":
				var award := _read(directory.path_join(name))
				if _valid_award(award):
					pending[name.get_basename()] = award
	_native_mutex.unlock()
	return pending

## Persist an immutable award before attempting to credit it. The caller retains an in-memory
## retry if writing the journal itself fails.
func queue_settlement(round_id: String, award: Dictionary) -> bool:
	if not _valid_round_id(round_id) or not _valid_award(award):
		return false
	if OS.has_feature("web"):
		var result := await _web_transaction(func(store: SketchSave, record: Dictionary) -> Dictionary:
			if not store.is_settled(round_id) and not record["pending"].has(round_id):
				record["pending"][round_id] = award
			return {"queued": true})
		return result.has("queued")
	_native_mutex.lock()
	var target := _pending_path(round_id)
	var ok := FileAccess.file_exists(target)
	if not ok:
		var directory := _abs(target.get_base_dir())
		var exists := DirAccess.dir_exists_absolute(directory)
		if exists or DirAccess.make_dir_absolute(directory) == OK:
			ok = _replace_file(target, award)
	_native_mutex.unlock()
	return ok

## Apply a previously queued award. IndexedDB commits the receipt and journal deletion together.
## On desktop, commit before unlinking; a crash between the two is safe to replay.
func commit_settlement(round_id: String) -> Dictionary:
	if not _valid_round_id(round_id):
		return {}
	if OS.has_feature("web"):
		return await _web_transaction(func(store: SketchSave, record: Dictionary) -> Dictionary:
			var award: Dictionary = record["pending"].get(round_id, {})
			var result := store._commit(round_id, award, func(next: Dictionary) -> bool:
				return store._write_web_record(record, next))
			if result.has("receipt"):
				record["pending"].erase(round_id)
			return result)
	_native_mutex.lock()
	load_save()
	var target := _pending_path(round_id)
	var result := _commit(round_id, _read(target), _write_atomic)
	if result.has("receipt") and FileAccess.file_exists(target):
		DirAccess.remove_absolute(_abs(target))
	_native_mutex.unlock()
	return result

func _commit(round_id: String, award: Dictionary, write: Callable) -> Dictionary:
	if is_settled(round_id):
		return {"receipt": receipt(round_id), "credited": false}
	if not _valid_award(award):
		return {}
	var next := _credit(round_id, award)
	if next.is_empty() or not write.call(next):
		return {}
	data = next
	return {"receipt": receipt(round_id), "credited": true}

## SS-27: take the portal's copy (web only) when it is further along than this browser's save. The
## pending journal of this browser is kept, so its unsettled raids are still credited afterwards.
func adopt(remote: Dictionary) -> bool:
	if not OS.has_feature("web") or not SketchCloud.should_adopt(data, remote):
		return false
	var result := await _web_transaction(func(store: SketchSave, record: Dictionary) -> Dictionary:
		if store.read_only or not SketchCloud.should_adopt(store.data, remote):
			return {}
		var incoming := migrate(remote)
		if not store._write_web_record(record, incoming):
			return {}
		store.data = incoming
		return {"adopted": true})
	return result.has("adopted")

func purchase(upgrade_id: String) -> String:
	if not OS.has_feature("web"):
		return buy(upgrade_id)
	var result := await _web_transaction(func(store: SketchSave, record: Dictionary) -> Dictionary:
		var refusal := store._purchase(upgrade_id)
		if refusal.is_empty() and not store._write_web_record(record, store.data):
			store._load_web_record(record)
			refusal = "could not write the save"
		return {"refusal": refusal})
	return result.get("refusal", "could not write the save")

func _pending_path(round_id: String) -> String:
	return (path + ".pending").path_join(round_id + ".json")

static func _valid_round_id(round_id: String) -> bool:
	return not round_id.is_empty() and round_id.is_valid_filename() and round_id != "." and round_id != ".."

static func _valid_award(award: Dictionary) -> bool:
	return int(award.get("loot", -1)) >= 0 and award.get("trophies") is Dictionary \
		and award.get("stage") is String and award.has("stars") and award.has("seconds")

func _web_transaction(action: Callable) -> Dictionary:
	if _web_database == null:
		JavaScriptBridge.eval(WEB_DATABASE, true)
		_web_database = JavaScriptBridge.get_interface("sketchAirshipDatabase")
	if _web_database == null:
		available = false
		return {}
	var worker := SketchSave.new(path)
	var request := WebRequest.new()
	var result := {}
	var loaded := [false]
	var wrote := [false]
	var apply := JavaScriptBridge.create_callback(func(args: Array):
		var bridge: JavaScriptObject = args[0]
		var current := String(bridge.current)
		var parsed: Variant = JSON.parse_string(current) if not current.is_empty() else null
		if not current.is_empty() and (not parsed is Dictionary or not parsed.get("pending") is Dictionary):
			return # malformed profiles must never be replaced implicitly
		var record: Dictionary = parsed if parsed is Dictionary else {
			"main": _read(worker.path), "bak": _read(worker.path + ".bak"), "pending": {}}
		worker._load_web_record(record)
		loaded[0] = true
		result.merge(action.call(worker, record))
		var next := JSON.stringify(record)
		if next != current:
			wrote[0] = true
			bridge.next = next)
	var finish := JavaScriptBridge.create_callback(func(args: Array): request.completed.emit(bool(args[0])))
	_web_database.run(_abs(worker.path), apply, finish)
	var ok: bool = await request.completed
	# Keep both callbacks alive until the JavaScript transaction has completed.
	available = ok and loaded[0] and apply != null and finish != null
	if not available:
		return {}
	data = worker.data
	read_only = worker.read_only
	load_note = worker.load_note
	if wrote[0] and not read_only:
		SketchCloud.push(data) # SS-27: the portal's copy follows every committed change
	last_bonus = int(result.get("receipt", {}).get("bonus", 0)) if result.get("credited", false) else 0
	return result

func _load_web_record(record: Dictionary) -> void:
	for key: String in ["main", "bak"]:
		var raw: Variant = record.get(key)
		if not raw is Dictionary or raw.is_empty():
			continue
		var migrated := migrate(raw)
		if migrated.is_empty():
			read_only = true
			load_note = "unsupported schema in browser save"
			continue
		data = migrated
		if key == "bak" and load_note.is_empty():
			load_note = "main save unreadable; restored the previous version"
		return
	data = defaults()

func _write_web_record(record: Dictionary, next: Dictionary) -> bool:
	var main: Variant = record.get("main")
	if main is Dictionary and not main.is_empty() and not migrate(main).is_empty():
		record["bak"] = main.duplicate(true)
		# The verified previous snapshot and the new main commit in the same transaction.
		if migrate(record["bak"]).is_empty():
			return false
	record["main"] = next
	return true

## What clients may see: everything except the settlement bookkeeping.
func snapshot() -> Dictionary:
	var view := data.duplicate(true)
	view.erase("settled_rounds")
	view.erase("receipts")
	return view

static func new_round_id() -> String:
	var bytes := Crypto.new().generate_random_bytes(16)
	return bytes.hex_encode()

## Tests set this to run the web write path (_write_direct) on the desktop.
var force_direct := false

func _write_atomic(next: Dictionary) -> bool:
	if OS.has_feature("web") or force_direct:
		return _write_direct(next)
	if not _replace_file(path, next, _main_valid):
		return false
	_main_valid = true
	return true

static func _replace_file(target: String, value: Dictionary, keep_backup: bool = false) -> bool:
	var tmp := target + ".tmp"
	var file := FileAccess.open(tmp, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(value, "\t"))
	file.flush()
	var ok := file.get_error() == OK
	file.close()
	if ok:
		# Keep the previous version so a damaged main file can still be restored.
		if keep_backup and FileAccess.file_exists(target):
			DirAccess.copy_absolute(_abs(target), _abs(target + ".bak"))
		if DirAccess.rename_absolute(_abs(tmp), _abs(target)) == OK:
			return true
	DirAccess.remove_absolute(_abs(tmp))
	return false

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
