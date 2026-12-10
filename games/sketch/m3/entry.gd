extends Node

const GAME := preload("res://main.tscn")
const MENU := preload("res://m3/lobby_menu.gd")
## After an escape or a flood the host brings everyone back to the airship unless someone
## asked to replay the same island first.
const HUB_DELAY := 6.0
## How often the host retries a settlement whose save write failed (Codex P2 on #17).
const SETTLE_RETRY := 2.0

var game: Node
var menu: Control
## The airship deck (SS-M4): shown wherever the room gathers (first lobby and between raids).
var deck: SketchDeck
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
	if DisplayServer.get_name() != "headless":
		menu = MENU.new()
		add_child(menu)
	# SS-M5 CI smoke test: the web page opened with ?smoke starts a solo raid by itself and reports
	# in the browser console, so a headless browser can check the real export.
	if OS.has_feature("web") and str(JavaScriptBridge.eval("location.search", true)).contains("smoke"):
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
	if Net.lobby_enabled and Net.is_server_active() and game.island_round != null:
		game.island_round.extracted.connect(settle)
		game.chalk.apply_tuning(SketchUpgrades.tuning(airship.data["upgrades"]))

## Host: make an extraction durable exactly once, then share the new airship view.
## `per_chest` is fixed at extraction time (the island raided), so a later retry pays the same.
func settle(round_id: String, loot: PackedStringArray, per_chest: int = -1) -> bool:
	if not Net.is_server_active():
		return false
	if airship.data == SketchSave.defaults() and airship.load_note.is_empty():
		airship.load_save()
	var trophies := {}
	for item in loot:
		trophies[item] = int(trophies.get(item, 0)) + 1
	if per_chest < 0:
		per_chest = int(SketchIslands.resolve(Lobby.island)["salvage_per_chest"])
	var ok := airship.settle(round_id, loot.size() * per_chest, trophies)
	if ok:
		pending_settlements.erase(round_id)
		Lobby.publish_airship(airship.snapshot())
		if pending_settlements.is_empty():
			Lobby.announce("Loot saved to the airship.")
	elif not airship.is_settled(round_id) and not round_id.is_empty():
		pending_settlements[round_id] = [loot, per_chest]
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
		settle(round_id, entry_data[0], entry_data[1])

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
	_hub_timer += delta
	if _hub_timer >= HUB_DELAY:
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
	if Lobby.is_gathering():
		if deck == null:
			deck = SketchDeck.new()
			add_child(deck)
		deck.refresh(Lobby.airship, Lobby.seats, Lobby.trims, Lobby.island, Net.my_id())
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
	await get_tree().process_frame
	Lobby.start_round()
	for i in 600:
		if is_instance_valid(game) and game.players_root.get_child_count() == 4:
			break
		await get_tree().process_frame
	var ok: bool = Lobby.state == Lobby.State.PLAYING and is_instance_valid(game) and game.players_root.get_child_count() == 4
	print("[WEB_SMOKE] %s solo raid with %d crew, renderer %s" % ["PASS" if ok else "FAIL",
		game.players_root.get_child_count() if is_instance_valid(game) else 0,
		ProjectSettings.get_setting_with_override("rendering/renderer/rendering_method")])

func _unhandled_input(event: InputEvent) -> void:
	if Net.lobby_enabled and Lobby.state == Lobby.State.PLAYING and event.is_action_pressed("ui_cancel"):
		Lobby.leave()
		get_viewport().set_input_as_handled()
