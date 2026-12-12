extends Node
## SS-M4 save and settlement: loot is credited exactly once and survives restarts.

const DIR := "user://save_test"
var failures := 0

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	_fresh()
	_restart_before_settlement()
	_settle_then_restart()
	_settle_twice()
	_interrupted_write()
	_damaged_main_file()
	_web_backup_failure()
	_migrate_v0()
	_future_schema()
	_snapshot_hides_bookkeeping()
	_workbench()
	_tuning()
	_islands()
	_wardrobe()
	_stage_stars()
	_key_names()
	_prefs()
	_heroes_and_feats()
	_languages()
	_clarity()
	_simultaneous_stores()
	await _journal_restart()
	_stage_times()
	_daily()
	await _cloud()
	print("[SAVE] %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	get_tree().quit(0 if failures == 0 else 1)

## SS-F8a (owner #11, #12): hero passives and device feats.
func _heroes_and_feats() -> void:
	_check(SketchHeroes.describe(SketchHeroes.MAGE).contains("Quick chalk") and SketchHeroes.PASSIVES.size() == 4, "every hero has a passive")
	_check(is_equal_approx(SketchHeroes.cooldown(null, 1, 8.0), 8.0), "no players, no passive")
	SketchSettings.set_value("feats", [])
	SketchSettings.set_value("drawn_gadgets", [])
	_check(SketchFeats.earn("first_escape") and not SketchFeats.earn("first_escape") and SketchFeats.has("first_escape"), "a feat is earned once")
	for kind: String in SketchFeats.GADGETS.slice(0, 7):
		SketchFeats.drew(kind)
	SketchFeats.drew("bridge")
	var almost := not SketchFeats.has("chalk_master")
	SketchFeats.drew(SketchFeats.GADGETS[7])
	_check(almost and SketchFeats.has("chalk_master"), "Chalk Master needs all 8 gadgets")
	_check(SketchFeats.LIST.size() == 14, "fourteen feats (ten + two daily, SS-F8b + chapters 4-5, SS-N9)")
	SketchSettings.set_value("feats", [])
	SketchSettings.set_value("drawn_gadgets", [])

## SS-F8b (owner #11): the daily raid's pick, score, best of the day and streak; it records no stars.
func _daily() -> void:
	var a := SketchDaily.pick("2026-12-11")
	_check(a == SketchDaily.pick("2026-12-11"), "the daily pick is the same all day")
	var days := {}
	var twists_ok := true
	for d in 30:
		var date := Time.get_date_string_from_unix_time(Time.get_unix_time_from_datetime_string("2026-12-01T00:00:00") + d * 86400)
		var p := SketchDaily.pick(date)
		days[str(p["stage"]) + str(p["twist"])] = true
		twists_ok = twists_ok and not (SketchStages.row(p["stage"])["mods"] as Array).has(p["twist"])
	_check(days.size() >= 12 and twists_ok, "30 days give varied raids (%d kinds), never a twist the stage already has" % days.size())
	_check(SketchDaily.score(2, 61.9) == 2061 and SketchDaily.score(1, 299.0) < SketchDaily.score(2, 0.0), "treasure outweighs any tide left")
	_check(SketchDaily.yesterday("2026-03-01") == "2026-02-28", "yesterday crosses months")
	SketchSettings.set_value("daily", {})
	SketchSettings.set_value("feats", [])
	var first := SketchDaily.record("2026-12-10", 1050)
	var again := SketchDaily.record("2026-12-10", 900)
	var next := SketchDaily.record("2026-12-11", 2100)
	var third := SketchDaily.record("2026-12-12", 10)
	_check(first["streak"] == 1 and again["best"] == 1050 and not again["new_best"] and again["streak"] == 1, "a second try the same day keeps the best and the streak")
	_check(next["streak"] == 2 and third["streak"] == 3 and SketchFeats.has("daily_raider") and SketchFeats.has("daily_streak"), "three days in a row: streak 3 and both daily feats")
	_check(SketchDaily.record("2026-12-14", 5)["streak"] == 1, "a missed day starts the streak again")
	_check(SketchDaily.status("2026-12-16")["streak"] == 0 and SketchDaily.status("2026-12-14")["best"] == 5, "the title shows a broken streak as 0 and today's best")
	_check(SketchDaily.board_type() == "not_available", "no leaderboard off the portal")
	SketchStages.daily_twist = "night"
	var night := SketchStages.has_mod(0, "night")
	SketchStages.daily_twist = ""
	_check(night and not SketchStages.has_mod(0, "night"), "the twist applies only while a daily raid runs")
	SketchSettings.set_value("daily", {})
	SketchSettings.set_value("feats", [])

## SS-27 (owner #27): the portal copy wins only when it is further along; off the web nothing happens.
func _cloud() -> void:
	var fresh := SketchSave.defaults()
	var played := SketchSave.defaults()
	played["receipts"] = {"r1": {"loot": 10, "bonus": 0, "total": 10}}
	played["salvage"] = 10
	var more := played.duplicate(true)
	more["upgrades"] = ["extra_bridge"]
	_check(SketchCloud.progress(fresh) == 0 and SketchCloud.progress(played) == 1 and SketchCloud.progress(more) == 2, "save progress counts receipts and upgrades")
	_check(SketchCloud.should_adopt(fresh, played) and SketchCloud.should_adopt(played, more), "a portal copy further along is taken")
	_check(not SketchCloud.should_adopt(more, played) and not SketchCloud.should_adopt(played, played), "never a downgrade or a same-progress swap")
	var future := more.duplicate(true)
	future["schema"] = SketchSave.SCHEMA + 1
	_check(not SketchCloud.should_adopt(fresh, future) and not SketchCloud.should_adopt(fresh, {}), "a newer-version or empty portal copy is ignored")
	var broken := {"schema": 1, "receipts": null, "upgrades": "x", "settled_rounds": 7}
	_check(SketchCloud.progress(broken) == 0 and not SketchCloud.should_adopt(fresh, broken), "a malformed portal copy counts as empty and never stops loading")
	_check(not (await SketchCloud.pull())["ok"], "off the web a read is never 'ok' (uploads stay off)")
	_check(SketchCloud.may_replace({"ok": true, "save": {}}, played) and SketchCloud.may_replace({"ok": true, "save": played}, more),
		"an empty or older portal copy may be replaced")
	_check(not SketchCloud.may_replace({"ok": false}, more) and not SketchCloud.may_replace({"ok": true, "save": more}, played)
		and not SketchCloud.may_replace({"ok": true, "save": future}, more), "a failed read, more progress or a newer version is never overwritten")
	var store := SketchSave.new("user://save_test/cloud.json")
	_check(not await store.adopt(more), "desktop saves never adopt a portal copy")

func _check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok:
		failures += 1

func _store(name: String) -> SketchSave:
	var p := DIR.path_join(name + ".json")
	for suffix in ["", ".bak", ".tmp"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p + suffix))
	return SketchSave.new(p)

func _fresh() -> void:
	var s := _store("fresh")
	_check(not s.load_save() and s.data == SketchSave.defaults(), "a missing save starts from defaults")

func _restart_before_settlement() -> void:
	var s := _store("before")
	s.load_save()
	# The round ended but the host quit before settle(): nothing may be credited.
	var again := SketchSave.new(s.path)
	again.load_save()
	_check(int(again.data["salvage"]) == 0 and again.data["trophies"].is_empty(), "restart before settlement credits nothing")

func _settle_then_restart() -> void:
	var s := _store("after")
	s.load_save()
	var rid := SketchSave.new_round_id()
	_check(s.settle(rid, 40, {"gold_idol": 1}), "settle credits a new round")
	var again := SketchSave.new(s.path)
	_check(again.load_save(), "settled save reloads")
	_check(int(again.data["salvage"]) == 40 and int(again.data["trophies"]["gold_idol"]) == 1, "restart after settlement keeps the loot once")
	_check(not again.settle(rid, 40, {"gold_idol": 1}) and int(again.data["salvage"]) == 40, "retrying a settled round after restart awards nothing")

func _settle_twice() -> void:
	var s := _store("twice")
	s.load_save()
	var rid := SketchSave.new_round_id()
	s.settle(rid, 25, {"pearl": 2})
	_check(not s.settle(rid, 25, {"pearl": 2}), "second settle of the same round is refused")
	_check(int(s.data["salvage"]) == 25 and int(s.data["trophies"]["pearl"]) == 2, "salvage and trophies credited once")
	_check(not s.settle("", 10, {}) and not s.settle(SketchSave.new_round_id(), -5, {}), "empty round id and negative salvage are refused")
	_check(s.settle(SketchSave.new_round_id(), 5, {"pearl": 1}) and int(s.data["salvage"]) == 30 and int(s.data["trophies"]["pearl"]) == 3, "a different round adds on top")

func _interrupted_write() -> void:
	var s := _store("tmp")
	s.load_save()
	s.settle(SketchSave.new_round_id(), 12, {})
	# A crash mid-write leaves a partial temp file; it must never be loaded.
	var tmp := FileAccess.open(s.path + ".tmp", FileAccess.WRITE)
	tmp.store_string("{\"schema\": 1, \"salvage\": 99999")
	tmp.close()
	var again := SketchSave.new(s.path)
	_check(again.load_save() and int(again.data["salvage"]) == 12, "a partial temp file is ignored and the last save is kept")

func _damaged_main_file() -> void:
	var s := _store("damaged")
	s.load_save()
	s.settle(SketchSave.new_round_id(), 7, {})
	s.settle(SketchSave.new_round_id(), 3, {})
	var main := FileAccess.open(s.path, FileAccess.WRITE)
	main.store_string("not json")
	main.close()
	var again := SketchSave.new(s.path)
	_check(again.load_save() and int(again.data["salvage"]) == 7, "a damaged main file restores the previous version")
	_check(not again.load_note.is_empty(), "the fallback is reported")
	# Settling after a recovery must not copy the damaged main file over the good backup.
	_check(again.settle(SketchSave.new_round_id(), 5, {}), "a recovered save can settle")
	var bak: Variant = JSON.parse_string(FileAccess.get_file_as_string(s.path + ".bak"))
	_check(bak is Dictionary and int(bak["salvage"]) == 7, "the good backup survives the first write after recovery")
	var third := SketchSave.new(s.path)
	_check(third.load_save() and int(third.data["salvage"]) == 12 and third.load_note.is_empty(), "the next restart loads the new main file")

## SS-M5.4 (Codex release blocker): on the web the main file is truncated in place, so it may only be
## overwritten after its backup copy succeeded and reads back as a save.
func _web_backup_failure() -> void:
	var s := _store("webbak")
	s.force_direct = true
	s.load_save()
	_check(s.settle(SketchSave.new_round_id(), 9, {"pearl": 1}), "web path: first settle writes the main file")
	var before := FileAccess.get_file_as_string(s.path)
	var bak_abs := ProjectSettings.globalize_path(s.path + ".bak")
	DirAccess.remove_absolute(bak_abs)
	DirAccess.make_dir_absolute(bak_abs) # the backup cannot be written: its path is taken by a folder
	var rid := SketchSave.new_round_id()
	_check(not s.settle(rid, 50, {"pearl": 1}), "web path: a write whose backup failed is refused")
	_check(FileAccess.get_file_as_string(s.path) == before, "web path: the main file is untouched when the backup failed")
	_check(int(s.data["salvage"]) == 9 and not s.is_settled(rid), "web path: nothing is credited when the write is refused")
	var again := SketchSave.new(s.path)
	_check(again.load_save() and int(again.data["salvage"]) == 9 and again.load_note.is_empty(), "web path: the untouched main file still loads")
	DirAccess.remove_absolute(bak_abs)
	_check(s.settle(rid, 50, {"pearl": 1}) and int(s.data["salvage"]) == 59, "web path: the retry pays once the backup works again")
	var bak: Variant = JSON.parse_string(FileAccess.get_file_as_string(s.path + ".bak"))
	_check(bak is Dictionary and int(bak["salvage"]) == 9, "web path: the backup holds the last good save")

## SS-F4a (owner #25): key names follow the player's layout; on the web it is learned from real presses.
func _key_names() -> void:
	_check(SketchKeys.move_label() == "WASD" and SketchKeys.label("interact") == "E", "keys default to the QWERTY names here")
	var z := InputEventKey.new()
	z.physical_keycode = KEY_W
	z.key_label = KEY_Z
	var q := InputEventKey.new()
	q.physical_keycode = KEY_A
	q.key_label = KEY_Q
	_check(SketchKeys.learn(z) and SketchKeys.learn(q) and not SketchKeys.learn(z), "a pressed key teaches its printed name once")
	_check(SketchKeys.move_label() == "ZQSD", "an AZERTY player sees ZQSD (%s)" % SketchKeys.move_label())
	_check(SketchSettings.HOW_TO.begins_with("Move: ZQSD") and SketchTutorial.text_for("raft").contains("(E sets"),
		"How to play (and the lessons) follow the learned names")
	SketchKeys.learned.clear()
	SketchSettings.HOW_TO = SketchSettings._how_to()

## SS-F4b (owner #24): keys can be rebound (never onto a reserved or used key) and reset; volumes
## and quality are kept.
## SS-F10b (owner #26): Arabic is a table, a font and a direction; automatic falls back to English here.
func _languages() -> void:
	SketchPrefs.set_language("ar")
	var arabic := RegEx.create_from_string("[\\x{0600}-\\x{06FF}]")
	_check(SketchLang.current() == "ar" and SketchLang.is_rtl(), "Arabic is the locale")
	_check(arabic.search(TranslationServer.translate("Play")) != null and arabic.search(SketchSettings.HOW_TO) != null,
		"menu words and the how-to text are in Arabic")
	_check(TranslationServer.translate("Stage %d · %s · bring %s").count("%") == 3, "placeholders survive the translation")
	_check(SketchLang.list("Sun Coin, River Jade").contains("، "), "a loot list from the host is shown in Arabic")
	# Every Arabic line keeps the English line's placeholders, in order (String % Array would fail otherwise).
	var marks := RegEx.create_from_string("%(?:\\.\\d+)?0?\\d*[sdf%]")
	var broken := []
	for key: String in SketchLangAr.STRINGS:
		var want := marks.search_all(key).map(func(m: RegExMatch) -> String: return m.get_string())
		var got := marks.search_all(SketchLangAr.STRINGS[key]).map(func(m: RegExMatch) -> String: return m.get_string())
		if want != got:
			broken.append(key)
	_check(broken.is_empty() and SketchLangAr.STRINGS.size() > 250, "Arabic placeholders match the English ones %s" % [broken])
	_check(ThemeDB.fallback_font.fallbacks.size() >= 1, "an Arabic fallback font is under the default font")
	SketchPrefs.set_language("en")
	_check(SketchLang.current() == "en" and TranslationServer.translate("Play") == "Play", "back to English")
	_check(SketchLang.resolve("fr-FR") == "en" and SketchLang.resolve("ar_SA") == "ar", "unknown languages fall back to English")
	SketchSettings.set_value("language", "")

func _prefs() -> void:
	SketchPrefs.ensure_buses()
	_check(SketchPrefs.rebind("interact", KEY_ESCAPE) != "" and SketchPrefs.rebind("interact", KEY_W) != "", "reserved and used keys are refused")
	_check(SketchPrefs.rebind("interact", KEY_NONE) != "" and SketchKeys.label("interact") == "E", "a key with no physical code is refused")
	_check(SketchPrefs.rebind("interact", KEY_T) == "" and SketchKeys.label("interact") == "T" and SketchSettings.HOW_TO.contains("Pick up / use: T"),
		"a free key rebinds the action and the help follows (%s)" % SketchKeys.label("interact"))
	_check(int(SketchSettings.get_value("bind_interact", 0)) == KEY_T, "the new key is saved")
	# Codex P2 on #44: a fresh start with saved keys shows them in the help text at once.
	SketchSettings.HOW_TO = "stale"
	get_node("/root/Prefs")._ready()
	_check(SketchSettings.HOW_TO.contains("Pick up / use: T"), "restored keys are in the help text from the start")
	SketchPrefs.reset_bindings()
	_check(SketchKeys.label("interact") == "E" and int(SketchSettings.get_value("bind_interact", 0)) == KEY_NONE, "Reset keys restores the defaults")
	SketchPrefs.set_volume("Effects", 0.5)
	_check(is_equal_approx(SketchPrefs.volume("Effects"), 0.5) and AudioServer.get_bus_index("Effects") >= 0, "the Effects volume is kept")
	SketchPrefs.set_volume("Effects", 1.0)
	# Codex P2 on #44: High restores this platform's MSAA (the web build overrides it in project.godot).
	SketchPrefs.set_quality("high")
	_check(get_tree().root.msaa_3d == int(ProjectSettings.get_setting_with_override("rendering/anti_aliasing/quality/msaa_3d")), "High uses this platform's MSAA")
	SketchPrefs.set_quality("low")
	var low := get_tree().root.scaling_3d_scale
	SketchPrefs.set_quality("high")
	_check(is_equal_approx(low, 0.75) and is_equal_approx(get_tree().root.scaling_3d_scale, 1.0) and SketchPrefs.quality() == "high", "quality switches the 3D resolution")

func _migrate_v0() -> void:
	var s := _store("v0")
	var old := FileAccess.open(s.path, FileAccess.WRITE)
	old.store_string(JSON.stringify({"salvage": 18, "trophies": {"crown": 1}}))
	old.close()
	_check(s.load_save(), "a v0 save loads")
	_check(int(s.data["schema"]) == SketchSave.SCHEMA and int(s.data["salvage"]) == 18 and s.data["settled_rounds"] == [], "v0 migrates to the current schema and keeps its loot")
	_check(s.settle(SketchSave.new_round_id(), 2, {}) and int(s.data["salvage"]) == 20, "a migrated save can settle")

func _future_schema() -> void:
	var s := _store("future")
	var f := FileAccess.open(s.path, FileAccess.WRITE)
	f.store_string(JSON.stringify({"schema": SketchSave.SCHEMA + 1, "salvage": 5}))
	f.close()
	_check(not s.load_save() and s.read_only, "a save from a newer version is not loaded")
	_check(not s.settle(SketchSave.new_round_id(), 1, {}), "and is never overwritten")
	var kept: Variant = JSON.parse_string(FileAccess.get_file_as_string(s.path))
	_check(kept is Dictionary and int(kept["schema"]) == SketchSave.SCHEMA + 1, "the newer file is left untouched")

func _snapshot_hides_bookkeeping() -> void:
	var s := _store("snap")
	s.load_save()
	s.settle(SketchSave.new_round_id(), 1, {})
	var view := s.snapshot()
	_check(not view.has("settled_rounds") and not view.has("receipts") and int(view["salvage"]) == 1, "client snapshot omits settlement bookkeeping")
	view["salvage"] = 999
	_check(int(s.data["salvage"]) == 1, "editing a snapshot cannot change the host save")

func _workbench() -> void:
	var s := _store("bench")
	s.load_save()
	_check(s.buy("extra_bridge") == "needs 20 salvage", "cannot overspend")
	s.settle(SketchSave.new_round_id(), 25, {})
	_check(s.buy("quick_hook").begins_with("needs Spare"), "prerequisite enforced")
	_check(s.buy("no_such") == "unknown upgrade", "unknown upgrade refused")
	_check(s.buy("extra_bridge") == "" and int(s.data["salvage"]) == 5, "buying spends the cost")
	_check(s.buy("extra_bridge") == "already built", "an upgrade is built once")
	var again := SketchSave.new(s.path)
	again.load_save()
	_check(again.data["upgrades"] == ["extra_bridge"] and int(again.data["salvage"]) == 5, "the purchase survives a restart")
	# Two buyers with salvage for one purchase: the first spends, the second is refused, nothing goes negative.
	var rush := _store("bench_rush")
	rush.load_save()
	rush.settle(SketchSave.new_round_id(), 30, {})
	_check(rush.buy("lantern_oil") == "" and int(rush.data["salvage"]) == 0, "the first buyer spends the salvage")
	_check(rush.buy("extra_bridge") == "needs 20 salvage" and int(rush.data["salvage"]) == 0, "the second buyer is refused, salvage stays at zero")
	_check(rush.data["upgrades"] == ["lantern_oil"], "only the first purchase is recorded")
	var future := _store("bench_future")
	var f := FileAccess.open(future.path, FileAccess.WRITE)
	f.store_string(JSON.stringify({"schema": SketchSave.SCHEMA + 1, "salvage": 500}))
	f.close()
	future.load_save()
	_check(not future.buy("extra_bridge").is_empty(), "a newer-version save cannot be spent")

func _tuning() -> void:
	var base := SketchUpgrades.tuning([])
	_check(base == SketchUpgrades.BASE, "no upgrades means base tuning")
	var t := SketchUpgrades.tuning(["extra_bridge", "lantern_oil", "quick_hook", "spare_shield", "from_a_newer_game"])
	_check(t["max_bridges"] == ChalkSystem.MAX_BRIDGES + 1 and t["max_shields"] == ChalkSystem.MAX_SHIELDS + 1, "caps add up")
	_check(is_equal_approx(t["lantern_lifetime"], ChalkLantern.LIFETIME + 7.5) and is_equal_approx(t["hook_cooldown"], ChalkSystem.HOOK_COOLDOWN - 1.5), "timers add up; unknown ids ignored")
	for r: Dictionary in SketchUpgrades.ROWS:
		_check(int(r["cost"]) > 0 and (String(r["requires"]).is_empty() or not SketchUpgrades.row(r["requires"]).is_empty()), "row %s is valid" % r["id"])

func _islands() -> void:
	_check(SketchIslands.resolve("nowhere")["id"] == SketchIslands.DEFAULT, "an unknown island falls back to the default")
	_check(SketchIslands.is_unlocked(SketchIslands.DEFAULT, []), "the default island is always open")
	_check(not SketchIslands.is_unlocked("ram_ridge", []) and SketchIslands.is_unlocked("ram_ridge", ["extra_bridge"]), "Ram Ridge unlocks with the spare plank")
	_check(not SketchIslands.has_monster("ram_ridge", "ghost") and SketchIslands.has_monster("lantern_marsh", "ghost"), "variants change the monster mix")
	var known := ["bees", "ram", "ghost", "frog"]
	for r: Dictionary in SketchIslands.ROWS:
		var ok := float(r["tide"]) > 0.0 and int(r["salvage_per_chest"]) > 0 \
			and (String(r["requires"]).is_empty() or not SketchUpgrades.row(r["requires"]).is_empty())
		for m in r["monsters"]:
			ok = ok and known.has(m)
		_check(ok, "island row %s is valid" % r["id"])

func _wardrobe() -> void:
	_check(SketchWardrobe.is_unlocked("sun_trim", {"Sun Coin": 1}) and not SketchWardrobe.is_unlocked("sun_trim", {}), "a trim unlocks from the trophy shelf")
	_check(SketchWardrobe.missing("hoard_trim", {"Sun Coin": 2, "River Jade": 1}) == "1 more River Jade, 2 more Hive Idol", "the wardrobe says what is missing")
	_check(SketchWardrobe.trim_color("").a == 0.0 and SketchWardrobe.trim_color("sun_trim").a == 1.0, "no trim keeps the default rim")
	for r: Dictionary in SketchWardrobe.ROWS:
		var ok := not (r["requires"] as Dictionary).is_empty()
		for item: String in r["requires"]:
			ok = ok and SketchRound.LOOT.has(item)
		_check(ok, "trim %s asks only for real loot" % r["id"])


func _stage_stars() -> void:
	# SS-M5.2: stars rule (treasures + time), unlocks, and the star bonus paid exactly once with the loot.
	_check(SketchStages.stars(0, 0, 300.0, 360.0) == 0, "no stars below the goal")
	_check(SketchStages.stars(0, 1, 60.0, 360.0) == 1, "the goal alone is one star")
	_check(SketchStages.stars(0, 1, 200.0, 360.0) == 2 and SketchStages.stars(1, 3, 10.0, 360.0) == 2, "fast, or a treasure beyond the goal, is two stars")
	_check(SketchStages.stars(2, 3, 200.0, 330.0) == 3, "all three and fast is three stars")
	_check(SketchStages.is_unlocked(0, {}, []) and not SketchStages.is_unlocked(1, {}, []), "stage 2 opens after stage 1")
	_check(not SketchStages.is_unlocked(3, {}, []) and SketchStages.is_unlocked(3, {}, ["extra_bridge"]), "chapter 2 opens with the plank")
	_check(SketchStages.lock_reason(6, {}, []).begins_with("needs"), "a locked chapter names its upgrade")
	_check(SketchStages.next_stage({"s1": 2}, []) == 1 and SketchStages.next_stage({}, []) == 0, "Play continues at the first uncleared stage")
	# SS-N9 (owner's negatives #3): chapters 4-5 open in order, after the last stage before them.
	var first_nine := {}
	for i in 9:
		first_nine[SketchStages.row(i)["id"]] = 1
	var owned := ["extra_bridge", "lantern_oil"]
	_check(SketchStages.count() == 15 and not SketchStages.is_unlocked(9, {}, owned) and SketchStages.is_unlocked(9, first_nine, owned), "chapter 4 opens only after stage 9")
	_check(SketchStages.lock_reason(9, {}, owned) == "clear stage 9" and not SketchStages.is_unlocked(12, first_nine, owned), "chapter 5 waits for stage 12")
	_check(SketchStages.has_mod(9, "crabs") and SketchStages.has_mod(14, "crabs") and not SketchStages.has_mod(8, "crabs"), "chapters 4-5 bring the Snapper Crab")
	for i in SketchStages.count():
		var row := SketchStages.row(i)
		_check(SketchStages.chests(i).size() == 3 and int(row["goal"]) in [1, 2, 3] and float(row["tide"]) > 0.0
			and SketchIslands.row(row["island"]).size() > 0, "stage %d row is valid" % (i + 1))
	var s := _store("stars")
	s.load_save()
	_check(s.settle(SketchSave.new_round_id(), 10, {}, "s1", 2) and int(s.data["salvage"]) == 20 and s.last_bonus == 10, "two new stars pay 10 with the loot")
	_check(s.settle(SketchSave.new_round_id(), 10, {}, "s1", 2) and int(s.data["salvage"]) == 30 and s.last_bonus == 0, "the same stars again pay nothing")
	_check(s.settle(SketchSave.new_round_id(), 10, {}, "s1", 3) and int(s.data["salvage"]) == 45 and int(s.data["stages"]["s1"]) == 3, "one better star pays only its own bonus")
	var again := SketchSave.new(s.path)
	again.load_save()
	_check(int(again.data["stages"]["s1"]) == 3, "stars survive a restart")

func _clarity() -> void:
	# SS-M5.3: 2x MSAA on the web build only (Viewport.MSAA_2X == 1; Codex P2), and the objective rule.
	_check(int(ProjectSettings.get_setting("rendering/anti_aliasing/quality/msaa_3d.web", -1)) == Viewport.MSAA_2X, "web build uses 2x MSAA")
	_check(SketchMarkers.objective_for(Vector3.ZERO, false, [Vector3(9, 0, 0), Vector3(-3, 0, 1)], Vector3(35, 0, 0)) == Vector3(-3, 0, 1), "the arrow points at the nearest open chest")
	_check(SketchMarkers.objective_for(Vector3.ZERO, true, [Vector3(1, 0, 0)], Vector3(35, 0, 0)) == Vector3(35, 0, 0), "carrying, the arrow points at the raft")
	_check(SketchMarkers.objective_for(Vector3.ZERO, false, [], Vector3(35, 0, 0)) == Vector3(35, 0, 0), "nothing left: the arrow points at the raft")
	_check(SketchStages.star_reason(1, 1, 300.0, 360.0).begins_with("the goal is 2"), "the card says what the goal was")


func _simultaneous_stores() -> void:
	var a := _store("concurrent")
	var b := SketchSave.new(a.path)
	a.load_save()
	b.load_save()
	var ready := Semaphore.new()
	var threads: Array[Thread] = [Thread.new(), Thread.new()]
	threads[0].start(func():
		ready.wait()
		return a.settle("a", 10, {"pearl": 1}, "s1", 1))
	threads[1].start(func():
		ready.wait()
		return b.settle("b", 20, {"pearl": 1}, "s1", 2))
	ready.post(2)
	for thread in threads:
		_check(bool(thread.wait_to_finish()), "each concurrent store credits its own round")
	var fresh := SketchSave.new(a.path)
	fresh.load_save()
	_check(int(fresh.data["salvage"]) == 40 and int(fresh.data["trophies"]["pearl"]) == 2,
		"simultaneous stores keep both deltas and pay each new star once")
	_check(not a.settle("b", 20, {}), "a stale store cannot credit a committed round a second time")
	_check(a.buy("lantern_oil").is_empty() and b.buy("extra_bridge") == "needs 20 salvage",
		"purchases use the latest balance even in a stale store")

func _journal_restart() -> void:
	var s := _store("journal")
	var award := SketchSave.settlement(20, {"pearl": 2}, "s1", 2, 25.0)
	_check(await s.queue_settlement("interrupted", award), "the award is durable before credit is attempted")
	var fresh := SketchSave.new(s.path)
	var pending := await fresh.refresh()
	_check(pending.has("interrupted") and int(fresh.data["salvage"]) == 0, "restart discovers the unapplied award")
	var blocked := ProjectSettings.globalize_path(s.path)
	DirAccess.make_dir_absolute(blocked)
	var failed := await fresh.commit_settlement("interrupted")
	_check(failed.is_empty() and int(fresh.data["salvage"]) == 0, "write failure keeps the pending award uncredited")
	DirAccess.remove_absolute(blocked)
	var applied := await fresh.commit_settlement("interrupted")
	var receipt: Dictionary = applied.get("receipt", {})
	_check(applied.get("credited", false) and int(receipt.get("total", 0)) == 30 and int(receipt.get("bonus", 0)) == 10,
		"replay credits loot and star bonus in the same receipt")
	var again := SketchSave.new(s.path)
	_check((await again.refresh()).is_empty(), "committed work is removed from the journal")
	var duplicate := await again.commit_settlement("interrupted")
	_check(not duplicate.get("credited", true) and duplicate.get("receipt") == receipt and int(again.data["salvage"]) == 30,
		"a replay after credit returns the original receipt without paying again")

func _stage_times() -> void:
	var s := _store("times")
	s.settle("fast-miss", 10, {}, "s2", 0, 1.0)
	s.settle("first", 20, {}, "s2", 2, 35.0)
	s.settle("slower", 30, {}, "s2", 3, 45.0)
	s.settle("faster", 20, {}, "s2", 1, 25.0)
	s.settle("other", 10, {}, "s1", 1, 12.0)
	s.load_save()
	_check(s.data["best_times"] == {"s1": 12.0, "s2": 25.0} and int(s.data["stages"]["s2"]) == 3,
		"each stage keeps its own fastest qualifying time independently of best stars")
	_check(not SketchStages.star_reason(2, 3, 1.0, 330.0).contains("more treasure")
		and SketchStages.star_reason(2, 3, 1.0, 330.0).contains("tide left"), "a three-chest clear only asks for a faster escape")
