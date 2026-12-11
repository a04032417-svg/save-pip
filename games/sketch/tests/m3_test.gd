extends Node

const LOBBY_WAIT := 4.8
const SYNC_WAIT := 4.0 # 2.5 s flaked under CI netem (45 ms delay, 2% loss) on busy runners
var entry: Node
var role: String
var root: String
var port: int

func _ready() -> void:
	root = OS.get_environment("SKETCH_M3_DIR")
	port = int(OS.get_environment("SKETCH_M3_PORT"))
	_run.call_deferred()

func _mark(name: String) -> void:
	var file := FileAccess.open(root.path_join(name), FileAccess.WRITE)
	file.store_string("ok")

func _marked(name: String) -> bool:
	return FileAccess.file_exists(root.path_join(name))

func _until(predicate: Callable, seconds: float) -> bool:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000)
	while not predicate.call() and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	return predicate.call()

func _finish(ok: bool, detail: String) -> void:
	print("[M3] ", role, " ", "PASS " if ok else "FAIL ", detail)
	get_tree().quit(0 if ok else 1)

func _run() -> void:
	match role:
		"host":
			await _host()
		"stall-host":
			await _stall_host()
		"stall-client":
			await _stall_client()
		"hub-host":
			await _hub_host()
		"hub-client":
			await _hub_client()
		"hub-late":
			await _hub_late()
		"solo":
			await _solo()
		"bots":
			await _bots()
		"daily":
			await _daily()
		"rejoin-host":
			await _rejoin_host()
		"rejoin-client":
			await _rejoin_client()
		"rejoin-stranger":
			await _rejoin_stranger()
		"race-host":
			await _race_host()
		"race-client":
			await _race_client()
		"overflow":
			Lobby.join("127.0.0.1:%d" % port)
			var rejected := await _until(func(): return Lobby.state == Lobby.State.OFFLINE, LOBBY_WAIT)
			_finish(rejected and Lobby.message == "The room is full.", Lobby.message)
		"errors":
			Lobby.join("127.0.0.1:broken")
			var bad_address := Lobby.state == Lobby.State.OFFLINE and Lobby.message.begins_with("Enter an IP")
			Lobby.join("127.0.0.1:%d" % (port + 1))
			var timed_out := await _until(func(): return Lobby.state == Lobby.State.OFFLINE, LOBBY_WAIT)
			_finish(bad_address and timed_out and not Lobby.message.is_empty(), Lobby.message)
		_:
			await _client()

func _stall_host() -> void:
	Lobby.host(port)
	Lobby.set_ready(true)
	_mark("stall-listening")
	if not await _until(func(): return Lobby.seats.size() == 2 and Lobby.can_start(), LOBBY_WAIT):
		_finish(false, "timeout fixture did not reach ready")
		return
	_mark("stall-ready")
	if not await _until(func(): return _marked("stall-suspended"), SYNC_WAIT):
		_finish(false, "timeout fixture client was not suspended")
		return
	var started := Time.get_ticks_msec()
	Lobby.start_round()
	if Lobby.state != Lobby.State.STARTING:
		_finish(false, "host must await a client scene acknowledgement")
		return
	var returned := await _until(func(): return Lobby.state == Lobby.State.OFFLINE, Lobby.RECOVERY_SECONDS + 0.25)
	var ms := Time.get_ticks_msec() - started
	var reason_ok := Lobby.message == "Round start timed out."
	var api := multiplayer as SceneMultiplayer
	var teardown_ok := Lobby.seats.is_empty() and entry.game == null and not api.auth_callback.is_valid() \
		and api.peer_authenticating.get_connections().is_empty() and api.peer_authentication_failed.get_connections().is_empty()
	# STARTING sets an absolute deadline. Allow one process frame to observe it.
	_finish(returned and reason_ok and teardown_ok and ms <= int(Lobby.RECOVERY_SECONDS * 1000.0) + 25,
		"start timeout %d ms: %s" % [ms, Lobby.message])

func _stall_client() -> void:
	Lobby.join("127.0.0.1:%d" % port)
	if not await _until(func(): return Lobby.state == Lobby.State.WAITING, LOBBY_WAIT):
		_finish(false, "timeout fixture could not join")
		return
	Lobby.set_ready(true)
	await get_tree().create_timer(12.0).timeout
	_finish(false, "timeout fixture should have been suspended")

func _host() -> void:
	Lobby.host(port)
	if Lobby.state != Lobby.State.WAITING:
		_finish(false, Lobby.message)
		return
	Lobby.set_ready(true)
	_mark("listening")
	if not await _until(func(): return Lobby.seats.size() == 4, 8.0):
		_finish(false, "four-seat roster")
		return
	Lobby.start_round()
	if Lobby.state != Lobby.State.WAITING:
		_finish(false, "unready player must block start")
		return
	_mark("full")
	if not await _until(func(): return _marked("overflow-checked"), 8.0):
		_finish(false, "overflow test did not complete")
		return
	_mark("release-hold")
	if not await _until(func(): return Lobby.seats.size() == 3 and Lobby.can_start(), SYNC_WAIT):
		_finish(false, "ready state or seat release failed to sync")
		return
	Lobby.start_round()
	if not await _until(func(): return Lobby.state == Lobby.State.PLAYING, SYNC_WAIT):
		_finish(false, "round start failed to sync")
		return
	_mark("started")
	if not await _until(func(): return is_instance_valid(entry.game) and entry.game.players_root.has_node("Bot_9002"), 8.0):
		_finish(false, "bot refill timeout")
		return
	var players: Node = entry.game.players_root
	if players.get_child_count() != 4 or not players.has_node("Bot_9001") or Lobby.seats.size() != 2:
		_finish(false, "refilled roster or orphaned player")
		return
	if not _replay_resets_monsters():
		_finish(false, "round replay retained monster chase or attack state")
		return
	_mark("refilled")
	# The orchestrator kills this process without sending an ENet disconnect.
	await get_tree().create_timer(15.0).timeout
	_finish(false, "host should have been stopped")

func _replay_resets_monsters() -> bool:
	var round: SketchRound = entry.game.island_round
	var ghost: BogGhost = entry.game.ghost
	var frog: MarshFrog = entry.game.frog
	ghost.global_position += Vector3(4.0, 0.0, 0.0)
	ghost.state = BogGhost.State.LUNGE
	ghost.timer = 0.25
	frog.state = MarshFrog.State.INFLATE
	frog.inflate_left = 0.25
	frog.aim_dir = Vector3.RIGHT
	frog._tongue_left = 0.2
	# A player mid-pull (frog tongue or chalk hook) must land back at the checkpoint, not keep flying.
	var pulled := entry.game.players_root.get_child(0) as PlayerCharacter
	pulled.hook_target = pulled.global_position + Vector3(5.0, 0.0, 0.0)
	round.phase = SketchRound.Phase.ESCAPED
	round.request_replay()
	return round.phase == SketchRound.Phase.SCAVENGE \
		and ghost.state == BogGhost.State.IDLE and is_zero_approx(ghost.timer) \
		and ghost.global_position.is_equal_approx(entry.game.M3_GHOST_START) \
		and frog.global_position.is_equal_approx(entry.game.M3_FROG_START) \
		and is_zero_approx(frog._tongue_left) and not pulled.is_hooking() \
		and ghost.sync_position.is_equal_approx(ghost.global_position) \
		and frog.state == MarshFrog.State.IDLE and is_zero_approx(frog.inflate_left) \
		and frog.aim_dir == Vector3.ZERO

func _client() -> void:
	Lobby.join("127.0.0.1:%d" % port)
	if not await _until(func(): return Lobby.state == Lobby.State.WAITING, LOBBY_WAIT):
		_finish(false, "join failed: " + Lobby.message)
		return
	if role == "hold":
		if not await _until(func(): return _marked("release-hold"), 12.0):
			_finish(false, "hold was not released")
			return
		Lobby.leave()
		_finish(Lobby.state == Lobby.State.OFFLINE, "left a lobby seat")
		return
	Lobby.set_ready(true)
	if not await _until(func(): return Lobby.state == Lobby.State.PLAYING, 12.0):
		_finish(false, "start did not sync: " + Lobby.message)
		return
	if not await _until(func(): return is_instance_valid(entry.game) and entry.game.players_root.get_child_count() == 4, SYNC_WAIT):
		_finish(false, "round seats did not replicate")
		return
	var chalk: ChalkSystem = entry.game.chalk
	if role == "drop":
		var oval := PackedVector3Array()
		for i in 17:
			var a := TAU * i / 16.0
			oval.append(Vector3(-13.0 + cos(a) * 1.6, 0, 3.4 + sin(a) * 0.52))
		if chalk.validate_and_spawn_stroke(Net.my_id(), oval).spawned:
			_finish(false, "client placed a gadget locally")
			return
		# Submit the bad spring first so a valid placement's cooldown cannot
		# account for the rejection.
		chalk.request_stroke(PackedVector3Array([Vector3(29, 0, -1.0), Vector3(30, 0, 0), Vector3(29, 0, 1.0)]))
		chalk.request_stroke(oval)
		chalk.request_stroke(PackedVector3Array([Vector3(-19, 0, -2.9), Vector3(-18, 0, -2.0), Vector3(-19, 0, -1.1)]))
	if not await _until(func(): return chalk.get_ground_gadgets("slick").size() == 1 and chalk.get_ground_gadgets("spring").size() == 1, SYNC_WAIT):
		_finish(false, "valid client gadgets were not replicated")
		return
	var pad: ChalkGroundGadget = chalk.get_ground_gadgets("spring")[0]
	if not pad.global_position.is_equal_approx(Vector3(-18, 0, -2.0)):
		_finish(false, "host accepted the out-of-range spring")
		return
	_mark(role + "-playing")
	if role == "drop":
		if not await _until(func(): return _marked("survivor-playing"), SYNC_WAIT):
			_finish(false, "remaining client never received the starting roster")
			return
		Lobby.leave()
		_finish(true, "left during the round")
		return
	if not await _until(func(): return _marked("host-killed"), 12.0):
		_finish(false, "host stop was not signaled")
		return
	var stopped_at := FileAccess.get_file_as_string(root.path_join("host-killed")).to_float()
	var recovered := await _until(func(): return Lobby.state == Lobby.State.OFFLINE and entry.game == null, LOBBY_WAIT)
	var elapsed := Time.get_unix_time_from_system() - stopped_at
	var message_ok := Lobby.message.contains("host") and Lobby.seats.is_empty() and not entry.has_node("Main")
	Lobby.host(port + 2)
	var reusable := Lobby.state == Lobby.State.WAITING and Lobby.seats.size() == 1
	Lobby.leave()
	_finish(recovered and elapsed < 5.0 and message_ok and reusable, "host-loss recovery %.2f s" % elapsed)


## SS-M4: two raids in a row in one session. Extraction settles once, every peer drops its island
## on the airship, and the second raid starts fresh through the normal ready/start.
func _hub_host() -> void:
	Lobby.host(port)
	Lobby.set_ready(true)
	_mark("hub-listening")
	# The client process is only launched after this host listens, so its boot time counts here.
	if not await _until(func(): return Lobby.seats.size() == 2 and Lobby.can_start(), LOBBY_WAIT * 3):
		_finish(false, "client never readied for raid 1")
		return
	var orphans_before := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	if entry.deck == null or entry.deck.summary().get("crew", 0) != 2:
		_finish(false, "the first lobby has no deck with both players")
		return
	Lobby.start_round()
	if not await _until(func(): return Lobby.state == Lobby.State.PLAYING and is_instance_valid(entry.game), LOBBY_WAIT):
		_finish(false, "raid 1 did not start")
		return
	if not await _until(func(): return entry.deck == null, SYNC_WAIT):
		_finish(false, "the deck stayed up during a raid")
		return
	if not await _until(func(): return _marked("hub-client-raid1"), LOBBY_WAIT):
		_finish(false, "client never entered raid 1")
		return
	var first: SketchRound = entry.game.island_round
	# SS-F6 (owner #43): a ping on a chest reads "Treasure!" for everyone; near nothing it reads "Here!".
	var feel := get_node("/root/Feel")
	feel.request_ping(first.chests[0].global_position)
	await get_tree().process_frame
	var ping_text := ""
	if feel.pings.size() == 1:
		for child in feel.pings[0].get_children():
			if child is Label3D:
				ping_text = child.text
	var ram_label := SketchFeel.ping_label(entry.game, entry.game.ram.global_position) if entry.game.get("ram") != null else "Danger!"
	if ping_text != "Treasure!" or SketchFeel.ping_label(entry.game, Vector3(200, 0, 200)) != "Here!" or ram_label != "Danger!":
		_finish(false, "ping on a chest: %d markers, text %s" % [feel.pings.size(), ping_text])
		return
	var first_id := first.round_id
	# The disk refuses the first write: the loot must be kept and retried, never dropped.
	var save_path: String = entry.airship.path
	entry.airship.path = "user://no_such_dir/airship.json"
	first.escape_with(PackedStringArray(["Sun Coin", "River Jade"]))
	if int(entry.airship.data["salvage"]) != 0 or not entry.pending_settlements.has(first_id) or not Lobby.message.contains("retrying"):
		_finish(false, "failed write was not kept for retry: %s / %s" % [entry.pending_settlements, Lobby.message])
		return
	entry.airship.path = save_path
	if not await _until(func(): return entry.pending_settlements.is_empty(), SYNC_WAIT * 2):
		_finish(false, "pending settlement never retried")
		return
	# A duplicate signal (retry) must not pay twice.
	var paid_again: bool = await entry.settle(first_id, PackedStringArray(["Sun Coin", "River Jade"]))
	if int(entry.airship.data["salvage"]) != 30 or paid_again:
		_finish(false, "raid 1 settled %s, retry paid=%s" % [entry.airship.data["salvage"], paid_again])
		return
	if not await _until(func(): return _marked("hub-client-save-card"), SYNC_WAIT * 2):
		_finish(false, "client never saw a saved result for the current raid")
		return
	Lobby.return_to_hub()
	if not await _until(func(): return entry.game == null and Lobby.state == Lobby.State.HUB and _marked("hub-client-on-airship"), SYNC_WAIT * 2):
		_finish(false, "room did not reach the airship")
		return
	# The host is the judge of the wardrobe: an unearned trim never replaces an earned one.
	var guest := -1
	for id: int in Lobby.seats:
		if id != 1:
			guest = id
	Lobby._record_trim(guest, "hive_trim")
	if Lobby.trims.get(guest, "") != "sun_trim":
		_finish(false, "host accepted an unearned trim: %s" % Lobby.trims)
		return
	if not await _until(func(): return entry.deck != null and entry.deck.summary().get("built", []) == ["extra_bridge"] and entry.deck.summary().get("crates", -1) == 1 and entry.deck.summary().get("lit_trims", []) == ["sun_trim"], SYNC_WAIT):
		_finish(false, "the host deck does not mirror the airship: %s" % (entry.deck.summary() if entry.deck != null else "no deck"))
		return
	_mark("hub-airship-open")
	if not await _until(func(): return _marked("hub-late-done") and Lobby.seats.size() == 2, LOBBY_WAIT * 2):
		_finish(false, "late joiner did not board and leave the airship (seats %d)" % Lobby.seats.size())
		return
	var menu := _airship_menu()
	await get_tree().process_frame
	menu._refresh()
	if not (menu._ready_button.visible and menu._start.visible and menu._roster.visible):
		_finish(false, "airship menu hides ready/start/roster")
		return
	# Map table: the new plank unlocks Ram Ridge; the marsh stays locked without lantern oil.
	menu._refresh()
	var ridge: Button = menu._stage_buttons[3] # stage 4 opens chapter 2 (Ram Ridge) once the plank is built
	if ridge.disabled or not menu._stage_buttons[6].disabled or Lobby.choose_island("lantern_marsh"):
		_finish(false, "map table rows: %s / %s" % [ridge.text, menu._stage_buttons[6].text])
		return
	ridge.pressed.emit()
	if Lobby.island != "ram_ridge" or not await _until(func(): return _marked("hub-client-sees-ridge"), SYNC_WAIT * 2):
		_finish(false, "the client never saw the chosen island")
		return
	menu._ready_button.pressed.emit()
	if not await _until(func(): return Lobby.can_start(), LOBBY_WAIT):
		_finish(false, "client never readied for raid 2")
		return
	menu._refresh()
	# The client spent 20 of the 30 salvage (20 loot + 10 for two new stars) on the workbench while on the airship.
	if entry.airship.data["upgrades"] != ["extra_bridge"] or menu._start.disabled or not menu._status.text.contains("Airship salvage: 10"):
		_finish(false, "start disabled or salvage missing: %s" % menu._status.text)
		return
	menu._start.pressed.emit()
	if not await _until(func(): return Lobby.state == Lobby.State.PLAYING and is_instance_valid(entry.game), LOBBY_WAIT):
		_finish(false, "raid 2 did not start from the airship")
		return
	if entry.deck != null:
		_finish(false, "the deck stayed up during raid 2")
		return
	var second: SketchRound = entry.game.island_round
	if second == first or second.round_id == first_id or second.phase != SketchRound.Phase.SCAVENGE or second.extracted_count != 0:
		_finish(false, "raid 2 reused raid 1 state")
		return
	if entry.game.ghost != null or entry.game.frog != null or entry.game.ram == null or not is_equal_approx(second.full_duration, 300.0):
		_finish(false, "Ram Ridge built the wrong island (ghost %s frog %s ram %s tide %s)" % [entry.game.ghost, entry.game.frog, entry.game.ram, second.full_duration])
		return
	var client_id := -1
	for id: int in Lobby.seats:
		if id != 1:
			client_id = id
	var client_player := entry.game.players_root.get_node_or_null("Player_%d" % client_id) as PlayerCharacter
	if client_player == null or client_player.trim != "sun_trim" or (entry.game.players_root.get_node("Player_1") as PlayerCharacter).trim != "":
		_finish(false, "trims in raid 2: client %s" % (client_player.trim if client_player else "missing"))
		return
	if entry.game.chalk.max_bridges != ChalkSystem.MAX_BRIDGES + 1:
		_finish(false, "the bought upgrade did not reach raid 2 (max_bridges %d)" % entry.game.chalk.max_bridges)
		return
	second.escape_with(PackedStringArray(["Hive Idol"]))
	if int(entry.airship.data["salvage"]) != 35:
		_finish(false, "raid 2 settled to %s" % entry.airship.data["salvage"])
		return
	if not await _until(func(): return _marked("hub-client-raid2"), SYNC_WAIT * 2):
		_finish(false, "client did not see raid 2 settle")
		return
	Lobby.return_to_hub()
	await _until(func(): return entry.game == null, SYNC_WAIT)
	for i in 3:
		await get_tree().process_frame
	# Stay up until the client has seen the airship: quitting first would turn its last check into a
	# host-loss under packet loss, where the reliable return-to-hub notice can still be in flight.
	await _until(func(): return _marked("hub-client-back"), LOBBY_WAIT)
	var reloaded := SketchSave.new(entry.airship.path)
	reloaded.load_save()
	var orphans := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) - orphans_before
	# SS-F12 (Gemini on #42): the upgrade bought between raids is reported once, by its fixed id.
	var bought: Array = get_node("/root/Portal").tracked.filter(func(t): return t["event"] == "upgrade_bought")
	if bought.size() != 1 or bought[0]["data"]["id"] != "extra_bridge":
		_finish(false, "analytics upgrade_bought: %s" % [bought])
		return
	_finish(int(reloaded.data["salvage"]) == 35 and reloaded.data["upgrades"] == ["extra_bridge"] and int(reloaded.data["trophies"]["Sun Coin"]) == 1 and orphans <= 0,
		"two raids, one upgrade, Ram Ridge, salvage %s on disk, orphan delta %d" % [reloaded.data["salvage"], orphans])

func _hub_client() -> void:
	Lobby.join("127.0.0.1:%d" % port)
	if not await _until(func(): return Lobby.state == Lobby.State.WAITING, LOBBY_WAIT):
		_finish(false, "could not join the hub test room")
		return
	var first_lobby := _airship_menu()
	await get_tree().process_frame
	first_lobby._refresh()
	if not first_lobby._wardrobe.visible:
		_finish(false, "the first lobby hides the wardrobe")
		return
	first_lobby.queue_free()
	Lobby.set_ready(true)
	if not await _until(func(): return Lobby.state == Lobby.State.PLAYING and is_instance_valid(entry.game), LOBBY_WAIT):
		_finish(false, "client raid 1 did not start")
		return
	var first: int = entry.game.get_instance_id() # an id, not the node: the node is freed on the airship
	_mark("hub-client-raid1")
	if not await _until(func(): return entry.overlay.card_body.text.contains("Saved · Salvage +30"), SYNC_WAIT * 3):
		_finish(false, "client card did not show the committed receipt: %s" % entry.overlay.card_body.text)
		return
	_mark("hub-client-save-card")
	if not await _until(func(): return Lobby.state == Lobby.State.HUB and entry.game == null, SYNC_WAIT * 2):
		_finish(false, "client kept its island on the airship")
		return
	if int(Lobby.airship.get("salvage", -1)) != 30 or Lobby.airship.has("settled_rounds"):
		_finish(false, "client airship view %s" % Lobby.airship)
		return
	var menu := _airship_menu()
	await get_tree().process_frame
	menu._refresh()
	if not menu._ready_button.visible or menu._start.visible or not menu._workbench.visible:
		_finish(false, "client airship menu: ready %s start %s workbench %s" % [menu._ready_button.visible, menu._start.visible, menu._workbench.visible])
		return
	# Locked rows explain themselves; the affordable one builds through the host.
	var hook_row: Button = menu._upgrade_buttons["quick_hook"]
	var plank_row: Button = menu._upgrade_buttons["extra_bridge"]
	if not hook_row.disabled or plank_row.disabled:
		_finish(false, "workbench rows: hook %s plank %s" % [hook_row.text, plank_row.text])
		return
	plank_row.pressed.emit()
	if not await _until(func(): return Lobby.airship.get("upgrades", []) == ["extra_bridge"] and Lobby.message == "Upgrade built.", SYNC_WAIT * 2):
		_finish(false, "upgrade not built: %s / %s" % [Lobby.airship, Lobby.message])
		return
	menu._refresh()
	if not plank_row.disabled or not plank_row.text.ends_with("built"):
		_finish(false, "built row still offered: %s" % plank_row.text)
		return
	var mirrors := func() -> bool:
		return entry.deck != null and entry.deck.summary().get("built", []) == ["extra_bridge"] and entry.deck.summary().get("crew", 0) >= 2 and entry.deck.summary().get("lit_trims", []) == ["sun_trim"]
	if not await _until(mirrors, SYNC_WAIT * 2):
		_finish(false, "the client deck does not mirror the workbench: %s" % (entry.deck.summary() if entry.deck != null else "no deck"))
		return
	# Wardrobe: one Sun Coin earned the sun trim; the hive trim still needs three Hive Idols.
	var sun: Button = menu._trim_buttons["sun_trim"]
	if sun.disabled or not menu._trim_buttons["hive_trim"].disabled or not menu._trim_buttons["hive_trim"].text.ends_with("3 more Hive Idol"):
		_finish(false, "wardrobe rows: %s / %s" % [sun.text, menu._trim_buttons["hive_trim"].text])
		return
	Lobby.choose_trim("hive_trim") # refused by the host: not earned
	sun.pressed.emit()
	if not await _until(func(): return Lobby.trims.get(Net.my_id(), "") == "sun_trim", SYNC_WAIT * 2):
		_finish(false, "sun trim not recorded: %s" % Lobby.trims)
		return
	# Heroes are unique in a room: the host already plays hero 0, so asking for it is refused (Gemini on #29).
	# A guest always has a real hero, never the host's (both installs default to the Knight).
	if not Lobby.heroes.has(Net.my_id()) or int(Lobby.heroes[Net.my_id()]) == int(Lobby.heroes.get(1, -1)):
		_finish(false, "guest has no authoritative hero: %s" % Lobby.heroes)
		return
	Lobby.choose_hero(int(Lobby.heroes.get(1, 0)))
	Lobby.choose_hero(3)
	if not await _until(func(): return int(Lobby.heroes.get(Net.my_id(), -1)) == 3, SYNC_WAIT * 2) or int(Lobby.heroes.get(1, -1)) == 3:
		_finish(false, "hero choice in a room: %s" % Lobby.heroes)
		return
	_mark("hub-client-on-airship")
	# The host first waits for the late joiner to board and leave, which is slow under netem.
	if not await _until(func(): return Lobby.island == "ram_ridge", LOBBY_WAIT * 3):
		_finish(false, "client never saw Ram Ridge chosen")
		return
	menu._refresh()
	if not menu._stage_buttons[3].disabled or Lobby.stage != 3:
		_finish(false, "client map row: %s" % menu._stage_buttons[3].text)
		return
	_mark("hub-client-sees-ridge")
	menu._ready_button.pressed.emit()
	if not await _until(func(): return Lobby.state == Lobby.State.PLAYING and is_instance_valid(entry.game) and entry.game.get_instance_id() != first, LOBBY_WAIT):
		_finish(false, "client raid 2 did not start")
		return
	if entry.game.ghost != null or entry.game.frog != null or entry.game.ram == null:
		_finish(false, "client built the wrong island for Ram Ridge")
		return
	if not await _until(func(): return int(Lobby.airship.get("salvage", -1)) == 35, SYNC_WAIT * 2):
		_finish(false, "client never saw raid 2 settle")
		return
	_mark("hub-client-raid2")
	var back := await _until(func(): return Lobby.state == Lobby.State.HUB and entry.game == null, SYNC_WAIT * 2)
	if back:
		_mark("hub-client-back")
	_finish(back, "two raids from one airship")

## The real lobby menu, driven through its buttons (headless runs do not create it on their own).
func _airship_menu() -> Control:
	var menu: Control = load("res://m3/lobby_menu.gd").new()
	add_child(menu)
	return menu

## SS-M4: a friend can board the airship between raids and sees the shared progress at once.
func _hub_late() -> void:
	Lobby.join("127.0.0.1:%d" % port)
	if not await _until(func(): return Lobby.state == Lobby.State.HUB and Lobby.seats.size() == 3, LOBBY_WAIT):
		_finish(false, "could not board the airship (state %d, message %s)" % [Lobby.state, Lobby.message])
		return
	if not await _until(func(): return int(Lobby.airship.get("salvage", -1)) >= 0 and Lobby.airship.has("upgrades"), SYNC_WAIT):
		_finish(false, "late joiner got no airship view")
		return
	var ok: bool = entry.game == null and not Lobby.seats.get(Net.my_id(), true) and Lobby.heroes.has(Net.my_id())
	_mark("hub-late-done")
	Lobby.leave()
	_finish(ok, "boarded the airship between raids")


## SS-M4: a purchase races a disconnect and a second buyer. The workbench must spend once, never go
## negative, keep the room alive on the airship, and match what is on disk.
func _race_host() -> void:
	Lobby.host(port)
	Lobby.set_ready(true)
	_mark("race-listening")
	if not await _until(func(): return Lobby.seats.size() == 2 and Lobby.can_start(), LOBBY_WAIT * 3):
		_finish(false, "client never readied for the race raid")
		return
	Lobby.start_round()
	if not await _until(func(): return Lobby.state == Lobby.State.PLAYING and is_instance_valid(entry.game) and _marked("race-client-raid"), LOBBY_WAIT):
		_finish(false, "race raid did not start")
		return
	entry.game.island_round.escape_with(PackedStringArray(["Sun Coin", "River Jade"]))
	if int(entry.airship.data["salvage"]) != 30:
		_finish(false, "race raid settled to %s" % entry.airship.data["salvage"])
		return
	Lobby.return_to_hub()
	if not await _until(func(): return Lobby.state == Lobby.State.HUB and entry.game == null and _marked("race-client-airship"), SYNC_WAIT * 2):
		_finish(false, "race room did not reach the airship")
		return
	var guest := -1
	for id: int in Lobby.seats:
		if id != 1:
			guest = id
	if Lobby.trims.get(guest, "") != "sun_trim":
		_finish(false, "client trim was not recorded before the race: %s" % Lobby.trims)
		return
	_mark("race-go")
	# Both the host and the departing client ask for the same 20-salvage plank.
	Lobby.request_upgrade("extra_bridge")
	if not await _until(func(): return not Lobby.seats.has(guest), LOBBY_WAIT):
		_finish(false, "the departed client still holds a seat")
		return
	for i in 20:
		await get_tree().process_frame
	var data: Dictionary = entry.airship.data
	var disk := SketchSave.new(entry.airship.path)
	disk.load_save()
	if data["upgrades"] != ["extra_bridge"] or int(data["salvage"]) != 10:
		_finish(false, "plank spent wrongly: %s salvage %s" % [data["upgrades"], data["salvage"]])
		return
	if disk.data["upgrades"] != ["extra_bridge"] or int(disk.data["salvage"]) != 10:
		_finish(false, "disk disagrees with memory: %s salvage %s" % [disk.data["upgrades"], disk.data["salvage"]])
		return
	if Lobby.state != Lobby.State.HUB or Lobby.trims.has(guest) or Lobby.seats.size() != 1:
		_finish(false, "room after the departure: state %d trims %s seats %s" % [Lobby.state, Lobby.trims, Lobby.seats])
		return
	# The host can raid again alone, with the plank applied.
	Lobby.set_ready(true)
	if not Lobby.can_start():
		_finish(false, "the host could not ready alone on the airship")
		return
	Lobby.start_round()
	if not await _until(func(): return Lobby.state == Lobby.State.PLAYING and is_instance_valid(entry.game), LOBBY_WAIT):
		_finish(false, "solo raid did not start after the departure")
		return
	_finish(entry.game.chalk.max_bridges == ChalkSystem.MAX_BRIDGES + 1, "one plank spent once, room alive after the departure, solo raid started")

func _race_client() -> void:
	Lobby.join("127.0.0.1:%d" % port)
	if not await _until(func(): return Lobby.state == Lobby.State.WAITING, LOBBY_WAIT):
		_finish(false, "could not join the race room")
		return
	Lobby.set_ready(true)
	if not await _until(func(): return Lobby.state == Lobby.State.PLAYING and is_instance_valid(entry.game), LOBBY_WAIT):
		_finish(false, "client race raid did not start")
		return
	_mark("race-client-raid")
	if not await _until(func(): return Lobby.state == Lobby.State.HUB and entry.game == null and int(Lobby.airship.get("salvage", -1)) == 30, SYNC_WAIT * 2):
		_finish(false, "client never saw the settled airship")
		return
	Lobby.choose_trim("sun_trim")
	if not await _until(func(): return Lobby.trims.get(Net.my_id(), "") == "sun_trim", SYNC_WAIT * 2):
		_finish(false, "client trim never confirmed: %s" % Lobby.trims)
		return
	_mark("race-client-airship")
	if not await _until(func(): return _marked("race-go"), SYNC_WAIT * 2):
		_finish(false, "race was never started")
		return
	Lobby.request_upgrade("extra_bridge")
	Lobby.leave()
	_finish(Lobby.state == Lobby.State.OFFLINE, "asked for the plank and left in the same frame")


## SS-M5: solo play (the web build's only mode) runs the full loop with no network: three bots fill the
## room, extraction settles to the save, the room returns to the airship deck, and a second raid starts.
## SS-F10b (owner #26): visible text under `root` that is still English (key names and the game's name allowed).
func _untranslated(root: Node) -> Array:
	var allowed := ["Sketch & Scavenge", "English", "LMB", "RMB", "WASD", "Esc", "Space"]
	for action: String in SketchPrefs.REBINDABLE:
		if InputMap.has_action(action):
			allowed.append(SketchKeys.label(action))
	var latin := RegEx.create_from_string("[A-Za-z]{2,}")
	var found := []
	for node in root.find_children("*", "", true, false):
		var text := ""
		if node is Label or node is Button:
			text = node.atr(node.text) # what is drawn: static text is translated by auto translate
		else:
			continue
		if node is CanvasItem and not (node as CanvasItem).is_visible_in_tree():
			continue
		for word: String in allowed:
			if word.length() > 1: # single letters never match the two-letter test below
				text = text.replace(word, "")
		if latin.search(text) != null:
			found.append(text.left(40))
	return found

func _solo() -> void:
	# SS-F4b (Gemini on #44): game sounds really go through the Effects bus (the Settings slider), not Master.
	if SketchSound.instance == null or SketchSound.instance._voices[0].bus != &"Effects" or SketchSound.instance._ambience.bus != &"Effects":
		_finish(false, "sounds are not on the Effects bus")
		return
	# SS-F10 (owner #23): the title has the hub music.
	if not await _until(func(): return Music.scene == "hub" and Music.gain("hub") > 0.5, 5.0):
		_finish(false, "title music: scene %s hub gain %.2f" % [Music.scene, Music.gain("hub")])
		return
	SketchSettings.set_value("feats", []) # SS-F8a: feats are per device; this run starts with none
	# SS-F10b (owner #26): the title in Arabic, nothing left in English but key names and the game's name.
	SketchPrefs.set_language("ar")
	await get_tree().process_frame
	var title_left := _untranslated(get_tree().root)
	SketchPrefs.set_language("en")
	if not title_left.is_empty():
		_finish(false, "title text not translated: %s" % [title_left])
		return
	# The title's Play button: one call from the title straight into Sunbreak Cove as the Scout.
	Lobby.start_solo_raid(2)
	if not await _until(func(): return Lobby.state == Lobby.State.PLAYING and is_instance_valid(entry.game) and entry.game.players_root.get_child_count() == 4, SYNC_WAIT):
		_finish(false, "solo raid did not start with three bots: state %d seats %s" % [Lobby.state, Lobby.seats])
		return
	var slots := []
	for p: PlayerCharacter in entry.game.players_root.get_children():
		slots.append(p.visual_slot)
	var me := entry.game.players_root.get_node("Player_1") as PlayerCharacter
	slots.sort()
	if Lobby.island != SketchIslands.DEFAULT or me.visual_slot != 2 or slots != [0, 1, 2, 3]:
		_finish(false, "hero or island wrong: island %s, mine %d, all %s" % [Lobby.island, me.visual_slot, slots])
		return
	var first: SketchRound = entry.game.island_round
	# SS-F6 (#35): later checks compare by id; capturing the freed round made Godot print "Lambda capture ... freed".
	var solo_first_id := first.get_instance_id()
	# SS-F6: a ping works in solo too (no network peer to relay through), and the hitstop always ends.
	var solo_feel := get_node("/root/Feel")
	solo_feel.request_ping(first.chests[1].global_position)
	await get_tree().process_frame
	solo_feel.hitstop()
	await get_tree().create_timer(0.2, true, false, true).timeout
	if solo_feel.pings.is_empty() or not is_equal_approx(Engine.time_scale, 1.0):
		_finish(false, "solo ping %d markers, time scale %.2f" % [solo_feel.pings.size(), Engine.time_scale])
		return
	# SS-M5.3: a beacon over each of the three chests, the raft spot marked, rings under the monsters.
	var markers := entry.game.get_node_or_null("Markers") as SketchMarkers
	for i in 3:
		await get_tree().process_frame
	if markers == null or markers.beacons.values().filter(func(b): return b.visible).size() != 3 or not markers.raft_ring.visible or markers.monster_rings.is_empty():
		_finish(false, "objective markers missing: %s beacons %s raft %s rings %d" % [markers != null,
			markers.beacons.values().map(func(b): return b.visible) if markers else [], markers.raft_ring.visible if markers else false, markers.monster_rings.size() if markers else -1])
		return
	first.chests[0].pickup(entry.game.players_root.get_node("Player_1") as PlayerCharacter)
	for i in 3:
		await get_tree().process_frame
	if markers.beacons[first.chests[0]].visible or markers.beacons.values().filter(func(b): return b.visible).size() != 2:
		_finish(false, "a carried chest kept its beacon")
		return
	first.chests[0].drop()
	# First-minute lessons: the bridge tip shows first and moves on once a bridge stands.
	var lessons := entry.game.get_node_or_null("Tutorial") as SketchTutorial
	if lessons == null or lessons.step != "bridge" or not lessons.banner.visible:
		_finish(false, "no bridge lesson at the start of the first raid")
		return
	# The bots leave the first gap to the player while the lesson is up (Codex P2 on #30).
	me.global_position = SketchIsland.GAPS[0][0] + Vector3(-1.2, 0.9, 0)
	for i in 40:
		await get_tree().physics_frame
	if entry.game.chalk.get_bridges().size() != 0:
		_finish(false, "a bot built the lesson bridge")
		return
	entry.game.chalk.request_bridge(SketchIsland.GAPS[0][0], SketchIsland.GAPS[0][1])
	if not await _until(func(): return lessons.step == "waiting" and not lessons.banner.visible, SYNC_WAIT):
		_finish(false, "the bridge lesson did not end after a bridge (step %s)" % lessons.step)
		return
	# Pause really stops a solo raid; Esc opens it, Resume closes it.
	var esc := InputEventAction.new()
	esc.action = "ui_cancel"
	esc.pressed = true
	entry.overlay._unhandled_input(esc)
	if not (get_tree().paused and entry.overlay.pause_panel.visible):
		_finish(false, "Esc did not pause the solo raid")
		return
	entry.overlay.set_paused(false)
	if get_tree().paused:
		_finish(false, "Resume left the tree paused")
		return
	first.escape_with(PackedStringArray(["Sun Coin"]))
	if int(entry.airship.data["salvage"]) != 20:
		_finish(false, "solo extraction settled %s" % entry.airship.data["salvage"])
		return
	# The end-of-raid card: result, loot and salvage, and the host's two choices.
	await get_tree().process_frame
	await get_tree().process_frame
	var card: SketchRaidOverlay = entry.overlay
	if not card.card.visible or not card.card_title.text.begins_with("Stage 1 cleared") or not card.card_body.text.contains("Sun Coin") \
			or not card.card_body.text.contains("Saved · Salvage +20 (10 loot + 10 star bonus)") or not card.card_buttons.visible:
		_finish(false, "end-of-raid card: %s / %s" % [card.card_title.text, card.card_body.text])
		return
	if not SketchTutorial.lessons_done():
		_finish(false, "a finished raid did not end the lessons")
		return
	if not card.next_button.visible:
		_finish(false, "clearing stage 1 did not offer the next stage")
		return
	# Raid again on the same island, then escape again and take the airship button.
	(card.card_buttons.get_child(1) as Button).pressed.emit()
	if not await _until(func(): return first.phase == SketchRound.Phase.SCAVENGE and not card.card.visible, SYNC_WAIT):
		_finish(false, "Raid again did not reset the island")
		return
	first.escape_with(PackedStringArray(["River Jade"]))
	if not await _until(func(): return card.card.visible, SYNC_WAIT):
		_finish(false, "no card after the second escape")
		return
	(card.card_buttons.get_child(0) as Button).pressed.emit()
	if not await _until(func(): return Lobby.state == Lobby.State.HUB and entry.game == null and entry.deck != null and entry.deck.summary().get("crates", -1) == 3, SYNC_WAIT):
		_finish(false, "solo room did not reach the airship deck")
		return
	if Lobby.stage != 1:
		_finish(false, "the map table did not move on to stage 2 after clearing stage 1 (stage %d)" % Lobby.stage)
		return
	# Stage 2 is open now; stage 3 is not (stage 2 not cleared); stage 4 needs the plank.
	if Lobby.choose_stage(2) or Lobby.choose_stage(3) or not Lobby.choose_stage(1) or Lobby.stage != 1:
		_finish(false, "stage choice on the map table: stage %d" % Lobby.stage)
		return
	Lobby._record_hero(1, 7) # out of range: refused
	Lobby.choose_hero(0)
	if Lobby.heroes != {1: 0}:
		_finish(false, "hero change between raids: %s" % Lobby.heroes)
		return
	Lobby.set_ready(true)
	Lobby.start_round()
	if not await _until(func(): return Lobby.state == Lobby.State.PLAYING and is_instance_valid(entry.game) and is_instance_valid(entry.game.island_round) and entry.game.island_round.get_instance_id() != solo_first_id, SYNC_WAIT):
		_finish(false, "second solo raid did not start")
		return
	if (entry.game.players_root.get_node("Player_1") as PlayerCharacter).visual_slot != 0:
		_finish(false, "the new hero was not used in raid 2")
		return
	var spots := []
	for chest: TreasureChest in entry.game.island_round.chests:
		spots.append(chest.position)
	# A real two-treasure clear with no help (Codex P1 on #32): stow one chest on the raft, fetch another,
	# step aboard; the raft must not leave while nobody is aboard.
	var raid2: SketchRound = entry.game.island_round
	# SS-F4b (owner #40, #55, #19): Restart stage from the pause menu starts a fresh raid (new id);
	# Leave asks first; the menu flag is up only while the menu is open.
	var before_restart := raid2.round_id
	entry.overlay.set_paused(true)
	var flag_open := SketchRaidOverlay.menu_open
	(entry.overlay.pause_panel.find_child("Leave", true, false) as Button).pressed.emit()
	var asks: bool = entry.overlay._leave_confirm.visible and Lobby.state == Lobby.State.PLAYING
	entry.overlay._restart()
	if not flag_open or not asks or SketchRaidOverlay.menu_open or raid2.round_id == before_restart or raid2.phase != SketchRound.Phase.SCAVENGE:
		_finish(false, "pause menu: flag %s, leave asks %s, flag after %s, new id %s" % [flag_open, asks, SketchRaidOverlay.menu_open, raid2.round_id != before_restart])
		return
	# SS-F10 (owner #23): the raid music crossfades in; the tide layer joins in the last minute, in step.
	var elapsed_before := raid2.elapsed
	raid2.elapsed = raid2.full_duration - 50.0 # the clock is derived from elapsed
	if not await _until(func(): return Music.scene == "raid" and is_equal_approx(Music.gain("raid"), SketchMusic.RAID_UNDER_TIDE) and Music.gain("tide") >= 1.0 \
			and Music.gain("hub") <= 0.0, 6.0):
		_finish(false, "raid music: scene %s raid %.2f tide %.2f hub %.2f" % [Music.scene, Music.gain("raid"),
			Music.gain("tide"), Music.gain("hub")])
		return
	var music_raid: AudioStreamPlayer = Music.get_node("Music_raid")
	var music_tide: AudioStreamPlayer = Music.get_node("Music_tide")
	if absf(music_raid.get_playback_position() - music_tide.get_playback_position()) > 0.1:
		_finish(false, "the tide layer is out of step: %.2f vs %.2f" % [music_raid.get_playback_position(), music_tide.get_playback_position()])
		return
	# SS-F7b (owner #44): with 50 s of tide left the surge is on: faster monsters, a banner for everyone.
	if not raid2.surge or not is_equal_approx(SketchRound.pace, SketchRound.SURGE_PACE):
		_finish(false, "tide surge: surge %s pace %.2f" % [raid2.surge, SketchRound.pace])
		return
	raid2.elapsed = elapsed_before
	await get_tree().physics_frame
	await get_tree().physics_frame
	if raid2.surge or not is_equal_approx(SketchRound.pace, 1.0):
		_finish(false, "the surge did not end with the tide reset: surge %s pace %.2f" % [raid2.surge, SketchRound.pace])
		return
	# SS-F10b: the raid screens in Arabic: HUD, pause menu, settings.
	SketchPrefs.set_language("ar")
	for i in 3:
		await get_tree().process_frame
	entry.overlay.set_paused(true)
	entry.overlay._open_settings()
	await get_tree().process_frame
	var raid_left := _untranslated(get_tree().root)
	entry.overlay._settings.close()
	entry.overlay.set_paused(false)
	SketchPrefs.set_language("en")
	await get_tree().process_frame
	if not raid_left.is_empty():
		_finish(false, "raid text not translated: %s" % [raid_left])
		return
	var player := entry.game.players_root.get_node("Player_1") as PlayerCharacter
	var deck_spot := raid2.raft.global_position + Vector3(0, 1.15, 0)
	# SS-F9: the chest rules below are checked with the bots standing still (the Hauler would fetch chests).
	entry.game.island_bots.process_mode = Node.PROCESS_MODE_DISABLED
	for chest in raid2.chests:
		var carrier := chest.get_node_or_null(chest.carrier_path) as PlayerCharacter
		if carrier != null and carrier.is_bot:
			chest.drop()
			chest.global_position = chest.home_position
			chest.sync_position = chest.home_position
	raid2.raft_drawn = true
	# SS-F1b (Codex #51): a carrier who falls off the island leaves the chest where the raid put it.
	raid2.chests[0].pickup(player)
	player.global_position = Vector3(-20.0, -7.5, 0.0)
	for i in 3:
		await get_tree().physics_frame
	if not raid2.chests[0].carrier_path.is_empty() or raid2.chests[0].global_position.distance_to(raid2.chests[0].home_position) > 0.05:
		_finish(false, "a chest followed its falling carrier: carried %s at %s home %s" % [not raid2.chests[0].carrier_path.is_empty(), raid2.chests[0].global_position, raid2.chests[0].home_position])
		return
	raid2.chests[0].pickup(player)
	# SS-F1 (Codex #9): set down from the raft's -Z edge, where the old 0.55 m drop missed the cargo area.
	player.global_position = deck_spot + Vector3(0, 0, -1.4)
	for i in 3:
		await get_tree().physics_frame
	raid2.interact(player) # set it down on the raft
	player.global_position = Vector3(-7.0, 0.9, 1.5)
	for i in 10:
		await get_tree().physics_frame
	if raid2.phase != SketchRound.Phase.SCAVENGE or raid2._boarded_cargo().size() != 1:
		_finish(false, "stowed cargo: phase %d cargo %d" % [raid2.phase, raid2._boarded_cargo().size()])
		return
	raid2.chests[1].pickup(player)
	player.global_position = deck_spot + Vector3(0.6, 0, 0)
	# SS-F1 (Codex #15): a teammate still carrying treasure ashore holds the raft (bounded wait).
	var mate: PlayerCharacter
	for p: PlayerCharacter in entry.game.players_root.get_children():
		if p.is_bot and not p.is_carrying:
			mate = p
	mate.global_position = Vector3(-7.0, 0.9, 1.5)
	raid2.chests[2].pickup(mate)
	for i in 12:
		await get_tree().physics_frame
	if raid2.phase != SketchRound.Phase.SCAVENGE or raid2.waiting_for != 1 or raid2.crew_wait <= 0.0:
		_finish(false, "the raft did not wait for a carrying teammate: phase %d waiting %d wait %.2f" % [raid2.phase, raid2.waiting_for, raid2.crew_wait])
		return
	# The wait is bounded: a teammate stuck with treasure cannot keep the raft in port (Gemini on #36).
	raid2.crew_wait = SketchRound.CREW_WAIT_SECONDS - 0.05
	if not await _until(func(): return raid2.phase == SketchRound.Phase.ESCAPED, SketchRound.DEPARTURE_SECONDS + 3.0):
		_finish(false, "the raft never left with the crew aboard (phase %d)" % raid2.phase)
		return
	if raid2.extracted_count < 2 or int((entry.airship.data["stages"] as Dictionary).get("s2", 0)) < 1:
		_finish(false, "two-treasure clear: extracted %d, stages %s" % [raid2.extracted_count, entry.airship.data["stages"]])
		return
	if spots != SketchStages.chests(1) or not is_equal_approx(entry.game.island_round.full_duration, float(SketchStages.row(1)["tide"])):
		_finish(false, "stage 2 layout or tide: %s / %s" % [spots, entry.game.island_round.full_duration])
		return
	# SS-F3a: the web portal heard every raid start and end (Playgama Bridge lifecycle messages).
	for i in 3:
		await get_tree().process_frame
	var portal_log: Array = get_node("/root/Portal").sent
	for message: String in ["gameplay_started", "level_started", "level_completed", "gameplay_stopped"]:
		if not portal_log.has(message):
			_finish(false, "portal message %s missing: %s" % [message, portal_log])
			return
	if portal_log.count("gameplay_started") < 3 or portal_log.count("gameplay_started") != portal_log.count("gameplay_stopped"):
		_finish(false, "portal raid starts/stops do not pair up: %s" % [portal_log])
		return
	# SS-F12 (owner #13): anonymous analytics for each raid, numbers and fixed names only.
	var tracked: Array = get_node("/root/Portal").tracked
	var events: Array = tracked.map(func(t): return t["event"])
	var ends: Array = tracked.filter(func(t): return t["event"] == "raid_end")
	var clean := ends.all(func(t): return ["cleared", "short", "flooded"].has(t["data"]["result"]) \
		and t["data"]["stage"] is int and t["data"]["treasures"] is int and t["data"]["gadgets"] is Dictionary)
	if not events.has("raid_start") or ends.size() < 3 or not clean:
		_finish(false, "analytics: %s" % [tracked])
		return
	# SS-AD (owner's negatives #2): the solo card offers one rewarded ad, saved once; interstitials
	# come only when the crew is back on the airship deck after a real raid.
	var ads := get_node("/root/Portal")
	ads.simulate_ads = true
	await _until(func(): return Lobby.receipt_round == raid2.round_id, 3.0)
	await get_tree().process_frame
	var ad_button: Button = entry.overlay._ad_button
	if not ads.can_offer_reward(raid2) or not ad_button.is_visible_in_tree():
		_finish(false, "solo card offers no rewarded ad (offer %s, shown %s)" % [ads.can_offer_reward(raid2), ad_button.is_visible_in_tree()])
		return
	var ad_salvage_start := int(entry.airship.data["salvage"])
	ad_button.pressed.emit()
	ads._on_ad_state("opened", "rewarded")
	var muted_during_ad := AudioServer.is_bus_mute(0)
	ads._on_ad_state("rewarded", "rewarded")
	ads._on_ad_state("closed", "rewarded")
	await _until(func(): return int(entry.airship.data["salvage"]) >= ad_salvage_start + Portal.AD_REWARD_SALVAGE, 3.0)
	await get_tree().process_frame
	ad_button.pressed.emit() # already paid: no second ad
	ads._on_ad_state("rewarded", "rewarded") # a stray event pays nothing
	for i in 3:
		await get_tree().process_frame
	var ad_paid := int(entry.airship.data["salvage"]) - ad_salvage_start
	if ad_paid != Portal.AD_REWARD_SALVAGE or ads.ad_log.count("rewarded:result") != 1 or not ad_button.disabled \
			or ads.can_offer_reward(raid2) or not muted_during_ad:
		_finish(false, "rewarded ad: paid %d, asked %d, button off %s, muted %s" % [ad_paid, ads.ad_log.count("rewarded:result"), ad_button.disabled, muted_during_ad])
		return
	ads._real_raid_ended = true
	ads._lobby_moved(Lobby.State.PLAYING, Lobby.State.HUB)
	ads._lobby_moved(Lobby.State.PLAYING, Lobby.State.HUB) # no raid since the last ad: none
	if ads.ad_log.count("interstitial:airship") != 1:
		_finish(false, "interstitials on the deck: %s" % [ads.ad_log])
		return
	ads.simulate_ads = false
	# A portal pause (ad) and the player's pause menu combine: the raid runs only when both resumed.
	var portal := get_node("/root/Portal")
	var states := []
	portal._on_portal_pause(true)
	states.append(get_tree().paused)
	entry.overlay.set_paused(true)
	portal._on_portal_pause(false)
	states.append(get_tree().paused)
	entry.overlay.set_paused(false)
	states.append(get_tree().paused)
	portal._on_portal_pause(true)
	entry.overlay.set_paused(true)
	entry.overlay.set_paused(false)
	states.append(get_tree().paused)
	portal._on_portal_pause(false)
	states.append(get_tree().paused)
	if states != [true, true, false, true, false]:
		_finish(false, "portal and player pause do not combine: %s" % [states])
		return
	# Leaving during a portal pause, then the portal resumes: the title must not stay frozen.
	portal._on_portal_pause(true)
	Lobby.leave()
	portal._on_portal_pause(false)
	if get_tree().paused:
		_finish(false, "the title stayed frozen after leaving during a portal pause")
		return
	await get_tree().process_frame
	var title_menu := preload("res://m3/lobby_menu.gd").new()
	add_child(title_menu)
	title_menu._tab_buttons["workbench"].pressed.emit()
	var plank: Button = title_menu._upgrade_buttons["extra_bridge"]
	if not plank.is_visible_in_tree() or plank.disabled:
		_finish(false, "title workbench does not offer the affordable plank")
		return
	var salvage := int(entry.airship.data["salvage"])
	plank.pressed.emit()
	var bought: bool = entry.airship.data["upgrades"].has("extra_bridge") \
		and int(entry.airship.data["salvage"]) == salvage - 20 and plank.disabled
	# SS-F12 (Codex P2 on #42): a purchase on the title (this device's own save) is reported once.
	await _until(func(): return Lobby.local_airship.get("upgrades", []).has("extra_bridge"), 3.0)
	await get_tree().process_frame
	var title_bought: Array = get_node("/root/Portal").tracked.filter(func(t): return t["event"] == "upgrade_bought")
	if title_bought.size() != 1 or title_bought[0]["data"]["id"] != "extra_bridge":
		_finish(false, "analytics for a title purchase: %s" % [title_bought])
		return
	var title_ok: bool = Lobby.state == Lobby.State.OFFLINE and entry.game == null and bought
	# SS-F8a (owner #11): a solo escape earned "First Escape" on this device.
	if not SketchFeats.has("first_escape"):
		_finish(false, "no First Escape feat after a solo escape: %s" % [SketchFeats.earned()])
		return
	title_menu.queue_free()
	# SS-F7c (owner #41): the practice cove: alone, no monsters, no tide, instant chalk, signs, nothing saved.
	var salvage_before := int(entry.airship.data["salvage"])
	Lobby.start_practice(0)
	if not await _until(func(): return Lobby.state == Lobby.State.PLAYING and is_instance_valid(entry.game) and entry.game.island_round != null, SYNC_WAIT):
		_finish(false, "the practice cove did not start: state %d" % Lobby.state)
		return
	var cove_game: Node3D = entry.game
	await get_tree().create_timer(0.6).timeout
	var cove := cove_game.get_node_or_null("PracticeCove")
	var signs := cove.find_children("Sign_*", "Label3D", true, false).size() if cove != null else 0
	var cove_round: SketchRound = cove_game.island_round
	# Two bridges back to back: chalk really recharges at once here (the host's cooldown, not just the preview).
	cove_game.chalk.request_bridge(SketchIsland.GAPS[0][0], SketchIsland.GAPS[0][1])
	cove_game.chalk.request_bridge(SketchIsland.GAPS[1][0], SketchIsland.GAPS[1][1])
	var instant_chalk: bool = cove_game.chalk.get_bridges().size() == 2
	var practice_ok: bool = Lobby.practice and cove_game.players_root.get_child_count() == 1 and cove_game.ram == null \
		and cove_game.ghost == null and cove_game.frog == null and not cove_game.bees.can_process() \
		and is_equal_approx(cove_round.seconds_left, cove_round.full_duration) and cove_game.chalk.cooldown_for("bridge") == 0.0 \
		and signs >= 20 and cove_game.get_node_or_null("Tutorial") == null and instant_chalk
	var detail := "instant chalk %s players %d ram %s ghost %s frog %s bees %s tide %.1f/%.1f signs %d" % [instant_chalk,
		cove_game.players_root.get_child_count(), cove_game.ram != null, cove_game.ghost != null, cove_game.frog != null,
		cove_game.bees.can_process(), cove_round.seconds_left, cove_round.full_duration, signs]
	Lobby.leave()
	await get_tree().process_frame
	if not practice_ok or Lobby.practice or int(entry.airship.data.get("salvage", salvage_before)) != salvage_before:
		_finish(false, "practice cove: %s (practice after leave %s)" % [detail, Lobby.practice])
		return
	_finish(title_ok, "solo: raid, settle, airship, raid again, buy an upgrade on the title, practice cove")

## SS-F9 (owner #29): in a stage-2 solo raid (goal 2) where the player picks up one chest and stands, the
## Hauler fetches a chest, the Builder bridges the gaps it needs and draws the raft, the chest goes
## aboard (after a fall that costs it the chest once); the Guard shields the player when the bees close
## in, and not again within 8 s.
func _bots() -> void:
	SketchSettings.set_value("lessons_done", true)
	Lobby.start_solo_raid(0, 1)
	if not await _until(func(): return Lobby.state == Lobby.State.PLAYING and is_instance_valid(entry.game) and entry.game.players_root.get_child_count() == 4, SYNC_WAIT * 2):
		_finish(false, "no stage-2 solo raid with three bots")
		return
	var game: Node3D = entry.game
	var round: SketchRound = game.island_round
	var me := game.players_root.get_node("Player_1") as PlayerCharacter
	var brain: Node = game.island_bots
	var hauler := game.players_root.get_node("Bot_9003") as PlayerCharacter
	var guard_id := 9002
	# The Guard: bees next to the player.
	var bees: Node3D = game.bees
	bees.global_position = me.global_position + Vector3(2.0, 0.4, 0)
	bees.set("sync_position", bees.global_position)
	var shielded := await _until(func(): return game.chalk.cooldowns.has("shield_%d" % guard_id), 3.0)
	if not shielded:
		_finish(false, "the Guard did not shield the player from the bees (shields %d)" % game.chalk.get_shields().size())
		return
	var first_shield_at: float = brain.clock
	var shields_seen := {}
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < 6000:
		for shield in game.chalk.get_shields():
			shields_seen[shield.get_instance_id()] = true
		bees.global_position = me.global_position + Vector3(1.5, 0.4, 0)
		await get_tree().physics_frame
	if shields_seen.size() > 1 or brain._guard_ready_at < first_shield_at + 7.9:
		_finish(false, "the Guard shielded again within 8 s (%d shields)" % shields_seen.size())
		return
	bees.global_position = Vector3(-30, 1, 12) # out of the way for the haul
	bees.process_mode = Node.PROCESS_MODE_DISABLED
	for monster in [game.get("ram"), game.get("ghost"), game.get("frog"), game.get("extra_bees")]:
		if monster is Node:
			monster.process_mode = Node.PROCESS_MODE_DISABLED # the player stands still: no catches
	# The Hauler waits while nobody has the first chest; once the player carries one, it fetches another.
	for i in 60:
		await get_tree().physics_frame
	if hauler.is_carrying:
		_finish(false, "the Hauler took the first chest before the player")
		return
	var nearest: TreasureChest
	for chest in round.chests:
		if nearest == null or chest.global_position.distance_to(me.global_position) < nearest.global_position.distance_to(me.global_position):
			nearest = chest
	await _until(func(): return not me.is_stunned, 6.0) # the bees may have caught the player above
	nearest.pickup(me)
	for i in 5:
		await get_tree().physics_frame
	if not me.is_carrying:
		_finish(false, "the player could not pick up the first chest")
		return
	var carried := await _until(func(): return brain.picked >= 1, 25.0)
	if not carried:
		var info := []
		for chest in round.chests:
			info.append("%s carried=%s extracted=%s" % [chest.global_position, not chest.carrier_path.is_empty(), chest.is_extracted])
		_finish(false, "the Hauler never picked a chest up (at %s, me %s carrying %s, target %s, wait %.1f/%.1f, chests %s)" % [hauler.global_position, me.global_position, me.is_carrying, brain._haul_chest, brain._wait_until, brain.clock, info])
		return
	# Gemini on #58: a Hauler that falls with its chest loses it, waits, and goes for a chest again.
	await _until(func(): return hauler.global_position.x > -6.0, 15.0)
	hauler.global_position = Vector3(hauler.global_position.x, -7.5, 6.0)
	if not await _until(func(): return not hauler.is_carrying, 3.0):
		_finish(false, "the Hauler kept its chest through a fall")
		return
	if not await _until(func(): return brain.picked >= 2, 30.0):
		_finish(false, "the Hauler did not go back for a chest after its fall (at %s)" % [hauler.global_position])
		return
	var aboard := await _until(func():
		for chest in round.chests:
			if chest.is_extracted:
				return true
		for chest in round._boarded_cargo():
			if chest.carrier_path == hauler.get_path():
				return true
		return false, 60.0)
	_finish(aboard and round.raft_drawn, "hauler aboard %s, raft %s, bridges %d, hauler at %s" % [aboard, round.raft_drawn, game.chalk.get_bridges().size(), hauler.global_position])

## SS-16 (owner #16): a guest that loses a running raid takes its seat back (same hero, a bot makes
## room); a stranger is still turned away mid-raid; kept seats end with the raid.
func _rejoin_host() -> void:
	Lobby.host(port)
	Lobby.set_ready(true)
	_mark("rejoin-listening")
	if not await _until(func(): return Lobby.seats.size() == 2 and Lobby.can_start(), 8.0):
		_finish(false, "the guest did not get ready")
		return
	Lobby.start_round()
	if not await _until(func(): return Lobby.state == Lobby.State.PLAYING and is_instance_valid(entry.game), SYNC_WAIT * 2):
		_finish(false, "raid did not start")
		return
	var guest_id: int = Lobby.seats.keys().filter(func(id): return id != 1)[0]
	var guest_hero := int(Lobby.heroes[guest_id])
	_mark("rejoin-started")
	if not await _until(func(): return Lobby.seats.size() == 1 and entry.game.players_root.get_child_count() == 4, 8.0):
		_finish(false, "the drop was not noticed or no bot took the seat")
		return
	_mark("rejoin-dropped")
	if not await _until(func(): return _marked("stranger-refused"), 15.0):
		_finish(false, "the stranger check did not finish")
		return
	_mark("rejoin-open")
	if not await _until(func(): return Lobby.seats.size() == 2, 15.0):
		_finish(false, "the guest did not come back")
		return
	var back: int = Lobby.seats.keys().filter(func(id): return id != 1)[0]
	if not await _until(func(): return _marked("rejoin-playing"), 10.0):
		_finish(false, "the returning guest never saw its raid")
		return
	var players: Node = entry.game.players_root
	var avatar := players.get_node_or_null("Player_%d" % back) as PlayerCharacter
	var same_seat := int(Lobby.heroes.get(back, -1)) == guest_hero and avatar != null and avatar.visual_slot == guest_hero
	var bots := players.get_children().filter(func(p): return p.is_bot).size()
	if not same_seat or players.get_child_count() != 4 or bots != 2 or not Lobby._kept_seats.is_empty():
		_finish(false, "rejoin seat: hero %s (was %d), avatar %s, crew %d, bots %d, kept %d, seats %s heroes %s players %s" % [Lobby.heroes.get(back), guest_hero, avatar != null, players.get_child_count(), bots, Lobby._kept_seats.size(), Lobby.seats, Lobby.heroes, players.get_children().map(func(p): return p.name)])
		return
	_mark("rejoin-checked")
	_finish(true, "guest back in the same seat (hero %d), a bot made room, stranger refused" % guest_hero)

func _rejoin_client() -> void:
	if not await _until(func(): return _marked("rejoin-listening"), 8.0):
		_finish(false, "no host")
		return
	Lobby.join("127.0.0.1:%d" % port)
	if not await _until(func(): return Lobby.state == Lobby.State.WAITING, LOBBY_WAIT):
		_finish(false, "could not join: %s" % Lobby.message)
		return
	Lobby.choose_hero(3)
	Lobby.set_ready(true)
	if not await _until(func(): return Lobby.state == Lobby.State.PLAYING and is_instance_valid(entry.game), SYNC_WAIT * 3):
		_finish(false, "raid did not start for the guest")
		return
	# The connection drops (as when Wi-Fi goes): not a Leave, so the title offers Rejoin.
	Net.close_session()
	Lobby._return_to_lobby("Lost connection to the host.")
	if not Lobby.can_rejoin() or Lobby.rejoin_endpoint != "127.0.0.1:%d" % port:
		_finish(false, "no rejoin offer after losing the raid (%s)" % Lobby.rejoin_endpoint)
		return
	if not await _until(func(): return _marked("rejoin-open"), 20.0):
		_finish(false, "host never opened for the rejoin")
		return
	Lobby.rejoin()
	if not await _until(func(): return Lobby.state == Lobby.State.PLAYING and is_instance_valid(entry.game) and entry.game.players_root.has_node("Player_%d" % Net.my_id()), SYNC_WAIT * 4):
		_finish(false, "rejoin failed: state %s, %s" % [Lobby.State.keys()[Lobby.state], Lobby.message])
		return
	await get_tree().create_timer(0.5).timeout
	if entry.game.players_root.get_child_count() != 4 or entry.game.island_round == null:
		_finish(false, "the returning guest's raid is incomplete (crew %d)" % entry.game.players_root.get_child_count())
		return
	_mark("rejoin-playing")
	if not await _until(func(): return _marked("rejoin-checked"), 10.0):
		_finish(false, "the host did not confirm the seat")
		return
	_finish(true, "rejoined the running raid as id %d" % Net.my_id())

func _rejoin_stranger() -> void:
	if not await _until(func(): return _marked("rejoin-dropped"), 20.0):
		_finish(false, "no dropped seat to try")
		return
	Lobby.join("127.0.0.1:%d" % port)
	var refused := await _until(func(): return Lobby.state == Lobby.State.OFFLINE, LOBBY_WAIT * 2)
	_mark("stranger-refused")
	_finish(refused and Lobby.message == "This round has already started.", "stranger: %s" % Lobby.message)

## SS-F8b (owner #11): the daily raid starts today's stage with its twist, pays salvage, records the
## score and streak, and leaves the campaign's stars and times alone.
func _daily() -> void:
	SketchSettings.set_value("lessons_done", true)
	SketchSettings.set_value("daily", {})
	if not await _until(func(): return not Lobby.local_save_loading, 5.0):
		_finish(false, "save never loaded")
		return
	var today := SketchDaily.pick(SketchDaily.today())
	var stars_before: Dictionary = entry.airship.data["stages"].duplicate()
	var salvage_before := int(entry.airship.data["salvage"])
	Lobby.start_daily(1)
	if not await _until(func(): return Lobby.state == Lobby.State.PLAYING and is_instance_valid(entry.game) and entry.game.island_round != null, SYNC_WAIT * 2):
		_finish(false, "the daily raid did not start")
		return
	var twist := str(today["twist"])
	if not Lobby.daily or Lobby.stage != int(today["stage"]) or (not twist.is_empty() and not SketchStages.has_mod(Lobby.stage, twist)):
		_finish(false, "daily stage %d (want %d), twist %s on: %s" % [Lobby.stage, today["stage"], twist, SketchStages.has_mod(Lobby.stage, twist)])
		return
	var round: SketchRound = entry.game.island_round
	var credited: bool = await entry.settle(round.round_id, PackedStringArray(["Sun Coin"]))
	var result := Lobby.daily_result
	var expect := SketchDaily.score(1, round.seconds_left)
	if not credited or result.is_empty() or absi(int(result["score"]) - expect) > 2 or int(result["streak"]) != 1:
		_finish(false, "daily settle: credited %s result %s (want about %d)" % [credited, result, expect])
		return
	if entry.airship.data["stages"] != stars_before or int(entry.airship.data["salvage"]) <= salvage_before:
		_finish(false, "the daily raid touched the campaign (stars %s) or paid nothing" % [entry.airship.data["stages"]])
		return
	Lobby.leave()
	await get_tree().process_frame
	_finish(not Lobby.daily and SketchStages.daily_twist.is_empty() and SketchDaily.status()["best"] == int(result["score"]),
		"daily: stage %d + %s, score %d, salvage +%d, campaign untouched" % [int(today["stage"]) + 1, twist, int(result["score"]), int(entry.airship.data["salvage"]) - salvage_before])
