extends Node

const GAME := preload("res://main.tscn")
const MENU := preload("res://m3/lobby_menu.gd")
## Online rooms fall back to the airship this long after a raid ends if the host picks nothing (the
## end-of-raid card waits for the host; a solo raid waits for the player).
const ONLINE_HUB_FALLBACK := 20.0
## How often the host retries a settlement whose save write failed (Codex P2 on #17).
const SETTLE_RETRY := 2.0

var game: Node
var menu: Control
## The airship deck (SS-M4): shown wherever the room gathers (first lobby and between raids).
var deck: SketchDeck
var sound: SketchSound
var overlay: SketchRaidOverlay
## Host-owned airship save; clients only ever see Lobby.airship.
var airship := SketchSave.new()
var _hub_timer := 0.0
## In-memory fallback for awards whose journal write failed, and durable awards awaiting credit.
var pending_settlements: Dictionary = {}
## SS-27: the portal copy is checked once per launch.
var _cloud_checked := false
var _retry_timer := 0.0
var _saving: Dictionary = {}
var _refreshing := false

func _ready() -> void:
	if not Net.lobby_enabled:
		prepare_round()
		return
	Lobby.changed.connect(func(): _update_lobby.call_deferred())
	Lobby.prepare_round.connect(prepare_round)
	Lobby.round_ending.connect(_drop_game)
	Lobby.upgrade_requested.connect(_build_upgrade)
	Lobby.local_save_loading = OS.has_feature("web")
	_refresh_progress()
	sound = SketchSound.new()
	add_child(sound)
	overlay = SketchRaidOverlay.new()
	overlay.entry = self
	add_child(overlay)
	if DisplayServer.get_name() != "headless":
		menu = MENU.new()
		add_child(menu)
		_update_lobby.call_deferred() # show the title deck at once
	# SS-M5 CI smoke test: the web page opened with ?smoke starts a solo raid by itself and reports
	# in the browser console, so a headless browser can check the real export.
	# SS-M5.4 (Codex release blocker): it settles a synthetic raid, so it exists only in the CI-only
	# "Web Smoke" export (custom feature "smoke"); the distributable "Web" export ignores ?smoke.
	var query := str(JavaScriptBridge.eval("location.search", true)) \
		if OS.has_feature("web") and OS.has_feature("smoke") else ""
	if query.contains("smoke=save"):
		var test: Node = load("res://tests/web_save.gd").new()
		test.entry = self
		add_child(test)
	elif query.contains("smoke=touch"):
		# The browser drives the normal title and raid input in the smoke build.
		var test: Node = load("res://tests/web_touch.gd").new()
		test.entry = self
		add_child(test)
	elif query.contains("smoke=online"):
		# SS-F11a: two tabs play a web room over tests/fake_relay.js; the browser clicks the title.
		var test: Node = load("res://tests/web_online.gd").new()
		test.entry = self
		add_child(test)
	elif query.contains("smoke=check"):
		_web_smoke_check.call_deferred()
	elif query.contains("smoke"):
		_web_smoke.call_deferred()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--m3-test="):
			var test: Node = load("res://tests/m3_test.gd").new()
			test.entry = self
			test.role = arg.trim_prefix("--m3-test=")
			add_child(test)

func prepare_round() -> void:
	if is_instance_valid(game):
		return
	game = GAME.instantiate()
	add_child(game)
	# One console line per raid: the CI start test on the distributable web build waits for it.
	print("[RAID] started stage %d (%s)" % [Lobby.stage + 1, Lobby.State.keys()[Lobby.state]])
	if sound != null:
		sound.game = game
	# SS-M5.3: objective beacons, the raft spot, an edge arrow and monster rings (every peer, view only).
	if Net.lobby_enabled and game.island_round != null:
		var markers := SketchMarkers.new()
		markers.name = "Markers"
		markers.game = game
		game.add_child(markers)
	# SS-M5.1: first-minute lessons until this device has finished (or skipped) them once.
	if Net.lobby_enabled and game.island_round != null and not SketchTutorial.lessons_done() and not Lobby.practice:
		var lessons := SketchTutorial.new()
		lessons.name = "Tutorial"
		lessons.game = game
		game.add_child(lessons)
	if Net.lobby_enabled and game.island_round != null:
		# Match the host's receipt to the replicated raid, even after an in-place replay.
		var sync: MultiplayerSynchronizer = game.island_round.get_node("RoundSync")
		var round_id_path := NodePath(".:round_id")
		if not sync.replication_config.has_property(round_id_path):
			sync.replication_config.add_property(round_id_path)
	if Net.lobby_enabled and Net.is_server_active() and game.island_round != null and not Lobby.practice:
		game.island_round.extracted.connect(settle) # practice raids are never settled
		game.chalk.apply_tuning(SketchUpgrades.tuning(airship.data["upgrades"]))

## Freeze the award at extraction so returning to the title or retrying cannot change its value.
func settle(round_id: String, loot: PackedStringArray, per_chest: int = -1, stage_id: String = "", stars: int = -1) -> bool:
	if not Net.is_server_active() or round_id.is_empty() or airship.is_settled(round_id):
		return false
	var trophies := {}
	for item in loot:
		trophies[item] = int(trophies.get(item, 0)) + 1
	if per_chest < 0:
		per_chest = int(SketchIslands.resolve(Lobby.island)["salvage_per_chest"])
	var seconds := -1.0
	if stars < 0:
		stars = 0
		if is_instance_valid(game) and game.island_round != null:
			var round: SketchRound = game.island_round
			stage_id = SketchStages.row(Lobby.stage)["id"]
			stars = SketchStages.stars(Lobby.stage, loot.size(), round.seconds_left, round.full_duration)
			seconds = maxf(round.full_duration - round.seconds_left, 0.0)
	if Lobby.daily and is_instance_valid(game) and game.island_round != null and game.island_round.round_id == round_id:
		# SS-F8b: a daily raid pays salvage but records no stars, best time or unlock; its score is
		# this device's (and the platform board's).
		stage_id = ""
		stars = 0
		if Lobby.daily_result.is_empty():
			var points := SketchDaily.score(loot.size(), game.island_round.seconds_left)
			Lobby.daily_result = SketchDaily.record(SketchDaily.today(), points)
			SketchDaily.submit(points)
	if not pending_settlements.has(round_id):
		pending_settlements[round_id] = SketchSave.settlement(loot.size() * per_chest, trophies, stage_id, stars, seconds)
	return await _save_settlement(round_id)

## SS-AD: the solo rewarded ad's salvage, a settlement of its own (raid id + "-ad"), so it is saved
## exactly once like the raid itself and never touches the raid's stars, best time or trophies.
func settle_bonus(bonus_id: String, salvage: int) -> bool:
	if not Net.is_server_active() or salvage <= 0 or airship.is_settled(bonus_id):
		return false
	if not pending_settlements.has(bonus_id):
		pending_settlements[bonus_id] = SketchSave.settlement(salvage, {}, "", 0, -1.0)
	var saved := await _save_settlement(bonus_id)
	if saved:
		Lobby.announce(SketchLang.t("Ad reward: +%d salvage") % salvage)
	return saved

func _save_settlement(round_id: String) -> bool:
	if _saving.has(round_id):
		return false
	_saving[round_id] = true
	var result := {}
	if await airship.queue_settlement(round_id, pending_settlements[round_id]):
		result = await airship.commit_settlement(round_id)
	_saving.erase(round_id)
	if not result.has("receipt"):
		if Net.is_server_active():
			Lobby.announce("Could not save the loot yet; retrying.")
		return false
	pending_settlements.erase(round_id)
	_share_progress()
	if Net.is_server_active() and is_instance_valid(game) and is_instance_valid(game.island_round) \
			and game.island_round.round_id == round_id:
		Lobby.publish_receipt(round_id, result["receipt"])
		Lobby.announce("Loot saved to the airship.")
	return result.get("credited", false)

func _build_upgrade(peer_id: int, upgrade_id: String) -> void:
	var refusal := await airship.purchase(upgrade_id)
	if _owns_save():
		_share_progress()
		Lobby.report_upgrade(peer_id, refusal)

func _owns_save() -> bool:
	return Lobby.state == Lobby.State.OFFLINE or Net.is_server_active()

func _share_progress() -> void:
	if not _owns_save():
		return
	Lobby.local_airship = airship.snapshot()
	if Lobby.state == Lobby.State.OFFLINE:
		Lobby.changed.emit()
	else:
		Lobby.publish_airship(Lobby.local_airship)

func _refresh_progress() -> void:
	if _refreshing or not _owns_save():
		return
	_refreshing = true
	var pending := await airship.refresh()
	if not _cloud_checked and OS.has_feature("web"):
		# SS-27: once per launch, before the first raid (Lobby.local_save_loading is still on).
		_cloud_checked = true
		var read: Dictionary = await SketchCloud.pull()
		var remote: Dictionary = read.get("save", {})
		var unreadable := not remote.is_empty() and SketchSave.migrate(remote).is_empty()
		if bool(read.get("ok", false)) and not unreadable:
			if SketchCloud.should_adopt(airship.data, remote):
				await airship.adopt(remote)
			# Uploads start only after a real read (Codex P1 on #51): a failed or slow read, or a portal copy
			# from a newer version (Gemini on #51), leaves them off for this launch.
			SketchCloud.launch_checked = true
			if airship.available and SketchCloud.progress(airship.data) > 0 and SketchCloud.may_replace(read, airship.data):
				SketchCloud.push(airship.data) # the portal copy starts from this browser's progress
	pending_settlements.merge(pending)
	for round_id: String in pending:
		await _save_settlement(round_id)
	_refreshing = false
	Lobby.local_save_loading = false
	if not airship.available and Lobby.state == Lobby.State.OFFLINE:
		Lobby.message = "Browser storage is unavailable. Progress may not be saved."
	_share_progress()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_IN and is_node_ready() and Net.lobby_enabled:
		_refresh_progress()

func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventJoypadButton or not event.is_action_pressed("jump"):
		return
	if menu == null or Lobby.state != Lobby.State.OFFLINE or SketchRaidOverlay.menu_open:
		return
	if get_viewport().gui_get_focus_owner() != null:
		return
	var play: Button = menu._play
	if play != null and not play.disabled:
		play.grab_focus()
		play.pressed.emit()
		get_viewport().set_input_as_handled()

func _retry_settlements(delta: float) -> void:
	if pending_settlements.is_empty() or not _owns_save():
		_retry_timer = 0.0
		return
	_retry_timer += delta
	if _retry_timer < SETTLE_RETRY:
		return
	_retry_timer = 0.0
	for round_id: String in pending_settlements.keys():
		_save_settlement(round_id)

func _process(delta: float) -> void:
	if Net.lobby_enabled:
		_retry_settlements(delta)
	if not Net.lobby_enabled or not Net.is_server_active() or Lobby.state != Lobby.State.PLAYING:
		_hub_timer = 0.0
		return
	var round: SketchRound = game.island_round if is_instance_valid(game) else null
	if round == null or round.phase < SketchRound.Phase.ESCAPED:
		_hub_timer = 0.0
		return
	if SketchRaidOverlay.is_solo():
		_hub_timer = 0.0
		return # the end-of-raid card waits for the player
	_hub_timer += delta
	if _hub_timer >= ONLINE_HUB_FALLBACK:
		_hub_timer = 0.0
		Lobby.return_to_hub()

func _update_lobby() -> void:
	if Net.is_server_active() and Lobby.airship.is_empty() and Lobby.is_gathering():
		Lobby.publish_airship(airship.snapshot())
	if Lobby.state == Lobby.State.OFFLINE or Lobby.state == Lobby.State.HUB:
		_drop_game() # every peer drops its island when the room goes back to the airship
	_sync_deck()
	if menu != null:
		menu.visible = Lobby.state != Lobby.State.PLAYING

## The deck exists exactly while the room gathers, and always mirrors the room and the save.
func _sync_deck() -> void:
	# The title screen (SS-M5.1) stands on the same deck: your own airship save and your adventurer.
	var title := Lobby.state == Lobby.State.OFFLINE and menu != null
	if Lobby.is_gathering() or title:
		if deck == null:
			deck = SketchDeck.new()
			add_child(deck)
		if title:
			var best: Dictionary = airship.data["stages"]
			var next := SketchStages.next_stage(best, airship.data["upgrades"])
			deck.refresh(airship.snapshot(), {0: false}, {}, SketchStages.row(next)["island"], 0, {0: SketchSettings.hero()}, next)
		else:
			deck.refresh(Lobby.airship, Lobby.seats, Lobby.trims, Lobby.island, Net.my_id(), Lobby.heroes, Lobby.stage)
	elif deck != null:
		remove_child(deck)
		deck.free()
		deck = null

func _drop_game() -> void:
	if is_instance_valid(game):
		remove_child(game)
		game.queue_free()
	game = null

func _web_smoke() -> void:
	while Lobby.local_save_loading:
		await get_tree().process_frame
	Lobby.play_solo()
	# CI captures can open a given stage (e.g. a night stage) with ?smoke=1&stage=N.
	var query := str(JavaScriptBridge.eval("location.search", true))
	if query.contains("stage="):
		Lobby._set_stage(query.get_slice("stage=", 1).get_slice("&", 0).to_int())
	await get_tree().process_frame
	Lobby.start_round()
	for i in 600:
		if is_instance_valid(game) and game.players_root.get_child_count() == 4:
			break
		await get_tree().process_frame
	var ok: bool = Lobby.state == Lobby.State.PLAYING and is_instance_valid(game) and game.players_root.get_child_count() == 4
	var crew: int = game.players_root.get_child_count() if is_instance_valid(game) else 0
	# Persistence through the real browser file system (Codex P2): settle once, refuse the duplicate,
	# then the page is reloaded with ?smoke=check and must read the same airship back.
	var round_id := ""
	var settled := false
	var duplicate := true
	if ok:
		round_id = game.island_round.round_id
		game.island_round.escape_with(PackedStringArray(["Sun Coin", "River Jade"]))
		for i in 600:
			if not _saving.has(round_id):
				break
			await get_tree().process_frame
		settled = airship.is_settled(round_id) and int(airship.data["salvage"]) == 30 # 20 loot + 10 for two new stars
		duplicate = await settle(round_id, PackedStringArray(["Sun Coin", "River Jade"]))
	ok = ok and settled and not duplicate and OS.is_userfs_persistent()
	print("[WEB_SMOKE] %s solo raid with %d crew, salvage %d, duplicate paid %s, persistent %s, renderer %s, round %s" % [
		"PASS" if ok else "FAIL", crew, int(airship.data["salvage"]), duplicate, OS.is_userfs_persistent(),
		ProjectSettings.get_setting_with_override("rendering/renderer/rendering_method"), round_id])

func _web_smoke_check() -> void:
	var fresh := SketchSave.new()
	await fresh.refresh()
	var query := str(JavaScriptBridge.eval("location.search", true))
	var round_id := query.get_slice("round=", 1).get_slice("&", 0)
	var ok := int(fresh.data["salvage"]) == 30 and not round_id.is_empty() and fresh.is_settled(round_id)
	print("[WEB_CHECK] %s after reload: salvage %d, round %s settled %s" % ["PASS" if ok else "FAIL",
		int(fresh.data["salvage"]), round_id, fresh.is_settled(round_id)])

# Esc during a raid opens the pause menu (SketchRaidOverlay); leaving is a button there.
