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
## round_id -> loot of extractions whose write failed. Kept outside the island scene, so going back
## to the airship never discards earned loot; retried until the write succeeds.
var pending_settlements: Dictionary = {}
var _retry_timer := 0.0

func _ready() -> void:
	if not Net.lobby_enabled:
		prepare_round()
		return
	Lobby.changed.connect(func(): _update_lobby.call_deferred())
	Lobby.prepare_round.connect(prepare_round)
	Lobby.round_ending.connect(_drop_game)
	Lobby.upgrade_requested.connect(_build_upgrade)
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
	if query.contains("smoke=check"):
		_web_smoke_check.call_deferred()
	elif query.contains("smoke"):
		_web_smoke.call_deferred()
	# A browser that cannot keep files (e.g. a private window) is told so before anyone plays.
	if OS.has_feature("web") and not OS.is_userfs_persistent():
		Lobby.message = "This browser cannot keep your airship save (private window or storage blocked)."
		Lobby.changed.emit.call_deferred()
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
	if Net.lobby_enabled and game.island_round != null and not SketchTutorial.lessons_done():
		var lessons := SketchTutorial.new()
		lessons.name = "Tutorial"
		lessons.game = game
		game.add_child(lessons)
	if Net.lobby_enabled and Net.is_server_active() and game.island_round != null:
		game.island_round.extracted.connect(settle)
		game.chalk.apply_tuning(SketchUpgrades.tuning(airship.data["upgrades"]))

## Host: make an extraction durable exactly once, then share the new airship view.
## `per_chest` is fixed at extraction time (the island raided), so a later retry pays the same.
## SS-M5.2: the stage stars are fixed at extraction too and saved in the same atomic write as the loot,
## so a retried settlement pays the star bonus exactly once with it.
func settle(round_id: String, loot: PackedStringArray, per_chest: int = -1, stage_id: String = "", stars: int = -1) -> bool:
	if not Net.is_server_active():
		return false
	if airship.data == SketchSave.defaults() and airship.load_note.is_empty():
		airship.load_save()
	var trophies := {}
	for item in loot:
		trophies[item] = int(trophies.get(item, 0)) + 1
	if per_chest < 0:
		per_chest = int(SketchIslands.resolve(Lobby.island)["salvage_per_chest"])
	if stars < 0:
		stars = 0
		if is_instance_valid(game) and game.island_round != null and Net.lobby_enabled:
			var round: SketchRound = game.island_round
			stage_id = SketchStages.row(Lobby.stage)["id"]
			stars = SketchStages.stars(Lobby.stage, loot.size(), round.seconds_left, round.full_duration)
	var ok := airship.settle(round_id, loot.size() * per_chest, trophies, stage_id, stars)
	if ok:
		pending_settlements.erase(round_id)
		Lobby.publish_airship(airship.snapshot())
		if pending_settlements.is_empty():
			Lobby.announce("Loot saved to the airship." if airship.last_bonus <= 0
				else "Loot saved. New stars: +%d salvage bonus." % airship.last_bonus)
	elif not airship.is_settled(round_id) and not round_id.is_empty():
		pending_settlements[round_id] = [loot, per_chest, stage_id, stars]
		Lobby.announce("Could not save the loot yet; retrying.")
	return ok

## Host: the workbench. Shared salvage pays; every seat sees the result.
func _build_upgrade(peer_id: int, upgrade_id: String) -> void:
	var refusal := airship.buy(upgrade_id)
	Lobby.report_upgrade(peer_id, refusal)
	if refusal.is_empty():
		Lobby.publish_airship(airship.snapshot())

func _retry_settlements(delta: float) -> void:
	if pending_settlements.is_empty() or not Net.is_server_active():
		_retry_timer = 0.0
		return
	_retry_timer += delta
	if _retry_timer < SETTLE_RETRY:
		return
	_retry_timer = 0.0
	for round_id: String in pending_settlements.keys():
		var entry_data: Array = pending_settlements[round_id]
		settle(round_id, entry_data[0], entry_data[1], entry_data[2], entry_data[3])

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
		airship.load_save()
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
			if airship.load_note.is_empty() and airship.data == SketchSave.defaults():
				airship.load_save()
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
		settled = airship.is_settled(round_id) and int(airship.data["salvage"]) == 30 # 20 loot + 10 for two new stars
		duplicate = settle(round_id, PackedStringArray(["Sun Coin", "River Jade"]))
	ok = ok and settled and not duplicate and OS.is_userfs_persistent()
	print("[WEB_SMOKE] %s solo raid with %d crew, salvage %d, duplicate paid %s, persistent %s, renderer %s, round %s" % [
		"PASS" if ok else "FAIL", crew, int(airship.data["salvage"]), duplicate, OS.is_userfs_persistent(),
		ProjectSettings.get_setting_with_override("rendering/renderer/rendering_method"), round_id])

func _web_smoke_check() -> void:
	var fresh := SketchSave.new()
	fresh.load_save()
	var query := str(JavaScriptBridge.eval("location.search", true))
	var round_id := query.get_slice("round=", 1).get_slice("&", 0)
	var ok := int(fresh.data["salvage"]) == 30 and not round_id.is_empty() and fresh.is_settled(round_id)
	print("[WEB_CHECK] %s after reload: salvage %d, round %s settled %s" % ["PASS" if ok else "FAIL",
		int(fresh.data["salvage"]), round_id, fresh.is_settled(round_id)])

# Esc during a raid opens the pause menu (SketchRaidOverlay); leaving is a button there.
