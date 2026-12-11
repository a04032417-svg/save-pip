extends Node
## SS-F3a (owner list #2): the web portals' lifecycle through Playgama Bridge (Playgama, YouTube Playables,
## CrazyGames and the rest of its network).
## - "game_ready" once the title is on screen (the portal hides its own loader then);
## - gameplay_started / gameplay_stopped and level_started / level_completed / level_failed per raid;
## - when the portal pauses the game (an ad, a hidden tab) a solo raid freezes, and the portal's audio
##   switch silences the game on top of the player's own Sound on/off.
## Outside a portal (desktop, headless tests, a plain web page) Bridge answers with safe defaults.

const BRIDGE_PATH := "/root/Bridge"

var _bridge: Node
var _ready_sent := false
var _round: SketchRound
var _round_phase := -1
var paused_by_portal := false
var sent: Array[String] = [] # the messages sent, newest last (tests read it)
## SS-F12 (owner #13): anonymous gameplay analytics through Playgama Bridge, numbers and fixed names
## only (no personal data, no free text). Outside a portal they are only recorded here (tests read it).
var tracked: Array[Dictionary] = []
var _gadgets := {}
var _seen_gadgets := {} # instance id -> true, this raid
var _tutorial_step := ""
var _upgrades := -1
var _cosmetics := -1
var _purchase_source := "" # "local" (title), "room", or "" (no save yet)
var _last_seconds := 0
## SS-AD (owner's 28 negatives, #2; agreed with Gemini 2026-12-11): ads only at natural breaks. No
## banners. One interstitial when this player is back on the airship deck after a real raid (never
## after practice, never mid-raid, never before ADS_AFTER_RAIDS raids were finished on this device; the
## portal's own minimum delay still applies). One optional rewarded ad on the SOLO result card only
## (hidden in co-op, so nobody gains over a teammate): +AD_REWARD_SALVAGE, once per raid, saved as a
## settlement of its own.
const AD_REWARD_SALVAGE := 25
const ADS_AFTER_RAIDS := 2
var ad_log: Array[String] = [] # ad requests made, newest last (tests read it)
var simulate_ads := false # tests: ads count as supported and nothing reaches the Bridge
var rewarded_paid := {} # raid id -> true once its reward was asked to be saved
var _rewarded_round := "" # the raid whose rewarded ad is showing
var _real_raid_ended := false
var _lobby_state := -1
var _ad_playing := false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_bridge = get_node_or_null(BRIDGE_PATH)
	if _bridge == null or _bridge.platform == null:
		return
	_bridge.platform.pause_state_changed.connect(_on_portal_pause)
	_bridge.platform.audio_state_changed.connect(_on_portal_audio)
	if _bridge.get("advertisement") != null:
		_bridge.advertisement.interstitial_state_changed.connect(_on_ad_state.bind("interstitial"))
		_bridge.advertisement.rewarded_state_changed.connect(_on_ad_state.bind("rewarded"))
	_on_portal_audio(bool(_bridge.platform.is_audio_enabled))

func _process(_delta: float) -> void:
	if not _ready_sent and Lobby.state == Lobby.State.OFFLINE and get_tree().current_scene != null \
			and get_tree().get_frame() > 2:
		_ready_sent = true
		_send("game_ready")
		track("load_ready", {"elapsed_ms": Time.get_ticks_msec(), "renderer": RenderingServer.get_current_rendering_method()})
	_watch_purchases()
	if int(Lobby.state) != _lobby_state:
		_lobby_moved(_lobby_state, int(Lobby.state))
		_lobby_state = int(Lobby.state)
	var round := _find_round()
	if round != _round:
		if _round != null and _round_phase < SketchRound.Phase.ESCAPED:
			_send("gameplay_stopped") # left mid-raid
			track("quit_mid_raid", {"stage": Lobby.stage + 1, "seconds": _raid_seconds()})
		_round = round
		_round_phase = -1
	if _round == null:
		return
	var phase := int(_round.phase)
	if phase == _round_phase:
		_watch_raid() # resets and raid_start below come first on a new raid (Codex P2 on #42)
		return
	var level := not (Net.lobby_enabled and Lobby.practice) # SS-F7c: the practice cove is gameplay, not a level
	if phase < SketchRound.Phase.ESCAPED and (_round_phase < 0 or _round_phase >= SketchRound.Phase.ESCAPED):
		# A new raid, or the same island raided again from the card's Retry.
		_send("gameplay_started")
		if level:
			_send("level_started", {"level": str(Lobby.stage + 1)})
		_gadgets.clear()
		_seen_gadgets.clear()
		_tutorial_step = ""
		_last_seconds = 0
		track("raid_start" if level else "practice_start", {"stage": Lobby.stage + 1})
	if phase == SketchRound.Phase.ESCAPED:
		# Cleared means the stage goal was met (a star), not just any treasure (Codex P2 on #37).
		var cleared := _round.extracted_count > 0
		if Net.lobby_enabled:
			cleared = SketchStages.stars(Lobby.stage, _round.extracted_count, _round.seconds_left, _round.full_duration) > 0
		if level:
			_send("level_completed" if cleared else "level_failed", {"level": str(Lobby.stage + 1)})
		_send("gameplay_stopped")
		_track_raid_end("cleared" if cleared else "short")
		if level:
			_count_real_raid()
	elif phase == SketchRound.Phase.FLOODED:
		if level:
			_send("level_failed", {"level": str(Lobby.stage + 1)})
		_send("gameplay_stopped")
		_track_raid_end("flooded")
		if level:
			_count_real_raid()
	_round_phase = phase
	_watch_raid()

func track(event: String, data: Dictionary) -> void:
	tracked.append({"event": event, "data": data})
	if _bridge != null and OS.has_feature("web") and _bridge.get("analytics") != null:
		_bridge.analytics.send(event, data)

## The last known raid time: still right after the round node is freed (left mid-raid, Gemini on #42).
func _raid_seconds() -> int:
	if is_instance_valid(_round):
		_last_seconds = int(_round.elapsed)
	return _last_seconds

func _track_raid_end(result: String) -> void:
	var stars := 0
	if Net.lobby_enabled:
		stars = SketchStages.stars(Lobby.stage, _round.extracted_count, _round.seconds_left, _round.full_duration)
	track("raid_end", {"stage": Lobby.stage + 1, "result": result, "treasures": _round.extracted_count,
		"seconds": _raid_seconds(), "stars": stars, "gadgets": _gadgets.duplicate()})

## Counts each gadget kind drawn this raid (sent once, with raid_end) and the lesson steps reached.
func _watch_raid() -> void:
	_last_seconds = int(_round.elapsed)
	var game: Node = _round.get("game")
	if game == null or not is_instance_valid(game):
		return
	var chalk: ChalkSystem = game.get("chalk")
	if chalk != null:
		# Counted by identity: a replacement drawn at a cap (count unchanged) still counts (Codex P2 on #42).
		var lists := {"bridge": chalk.get_bridges(), "ramp": chalk.get_ramps(), "shield": chalk.get_shields(),
			"slick": chalk.get_ground_gadgets("slick"), "spring": chalk.get_ground_gadgets("spring"),
			"lantern": chalk.get_lanterns(), "decoy": chalk.get_decoys()} # slick and spring apart (Codex P2 on #42)
		for kind: String in lists:
			for thing in lists[kind]:
				if not is_instance_valid(thing):
					continue
				var id: int = thing.get_instance_id()
				if not _seen_gadgets.has(id):
					_seen_gadgets[id] = true
					_gadgets[kind] = int(_gadgets.get(kind, 0)) + 1
	var lessons := game.get_node_or_null("Tutorial")
	var step: String = str(lessons.get("step")) if lessons != null and lessons.get("step") != null else ""
	if step != _tutorial_step:
		_tutorial_step = step
		if not step.is_empty() and step != "flooded":
			track("tutorial_step", {"step": step})

## Workbench upgrades and wardrobe trims bought (ids are the game's own fixed names).
func _watch_purchases() -> void:
	# Codex P2s on #42: on the title the save is this device's own (Lobby.local_airship); in a room it is
	# the host's. Switching between them (or to another host via the title) only sets a new baseline,
	# so a different save's existing upgrades are never reported as purchases.
	var local := Lobby.state == Lobby.State.OFFLINE
	var save: Dictionary = Lobby.local_airship if local else Lobby.airship
	var source := ("local" if local else "room") if not save.is_empty() else ""
	var upgrades: Array = save.get("upgrades", [])
	var cosmetics: Array = save.get("cosmetics", [])
	if source != _purchase_source:
		_purchase_source = source
		_upgrades = upgrades.size() if not source.is_empty() else -1
		_cosmetics = cosmetics.size() if not source.is_empty() else -1
		return
	# Every new one is reported, even when several arrive in one snapshot (Gemini on #42).
	if _upgrades >= 0:
		for i in range(_upgrades, upgrades.size()):
			track("upgrade_bought", {"id": str(upgrades[i])})
	if _cosmetics >= 0:
		for i in range(_cosmetics, cosmetics.size()):
			track("trim_bought", {"id": str(cosmetics[i])})
	if not source.is_empty():
		_upgrades = upgrades.size()
		_cosmetics = cosmetics.size()

func _find_round() -> SketchRound:
	if is_instance_valid(_round) and _round.is_inside_tree():
		return _round
	if Lobby.state != Lobby.State.PLAYING and Lobby.state != Lobby.State.STARTING:
		return null
	var entry := get_tree().current_scene
	var game: Variant = entry.get("game") if entry != null else null
	if game == null or not is_instance_valid(game):
		return null
	return (game as Node).get("island_round") as SketchRound

func _send(message: String, options: Variant = null) -> void:
	sent.append(message)
	if _bridge != null and _bridge.platform != null and OS.has_feature("web"):
		_bridge.platform.send_message(message, options)
		print("[PORTAL] ", message) # the CI start test on the distributable checks these

func _on_portal_pause(is_paused: bool) -> void:
	# Only a solo raid can freeze; a shared online raid keeps running for the others. The raid runs
	# again only when the portal AND the player's own pause menu have both resumed (Codex P2 on #37).
	if not SketchRaidOverlay.is_solo():
		# Left the solo raid while the portal had it paused (Codex P2 on #37): release our pause so the
		# title is not left frozen with nobody owning the pause.
		if paused_by_portal and not is_paused:
			get_tree().paused = false
		paused_by_portal = false
		return
	paused_by_portal = is_paused
	get_tree().paused = is_paused or _player_paused()

func _player_paused() -> bool:
	var entry := get_tree().current_scene
	var overlay: Variant = entry.get("overlay") if entry != null else null
	return overlay != null and is_instance_valid(overlay) and (overlay as SketchRaidOverlay).pause_panel.visible

func _on_portal_audio(is_enabled: bool) -> void:
	SketchSound.portal_silenced = not is_enabled
	if SketchSound.instance != null:
		SketchSound.instance.apply_settings()
	else:
		AudioServer.set_bus_mute(0, SketchSound.muted() or SketchSound.portal_silenced)
	if _ad_playing:
		AudioServer.set_bus_mute(0, true) # an ad that is showing stays silent until it closes

func _count_real_raid() -> void:
	_real_raid_ended = true
	SketchSettings.set_value("raids_finished", int(SketchSettings.get_value("raids_finished", 0)) + 1)

## Back on the airship deck after a real raid: the one natural break for an interstitial.
func _lobby_moved(from: int, to: int) -> void:
	if to == Lobby.State.HUB and from == Lobby.State.PLAYING and _real_raid_ended:
		show_interstitial("airship")
	if to != Lobby.State.PLAYING:
		_real_raid_ended = false

func show_interstitial(placement: String) -> bool:
	if int(SketchSettings.get_value("raids_finished", 0)) < ADS_AFTER_RAIDS or not _supported("interstitial"):
		return false
	ad_log.append("interstitial:" + placement)
	if not simulate_ads:
		_bridge.advertisement.show_interstitial(placement)
	return true

## The solo result card's offer: a saved raid, not practice, no co-op teammates, once per raid.
func can_offer_reward(round: SketchRound) -> bool:
	return round != null and round.phase == SketchRound.Phase.ESCAPED and Net.lobby_enabled \
		and not Lobby.practice and SketchRaidOverlay.is_solo() and Lobby.receipt_round == round.round_id \
		and not rewarded_paid.has(round.round_id) and _rewarded_round.is_empty() and _supported("rewarded")

func request_reward(round: SketchRound) -> bool:
	if not can_offer_reward(round):
		return false
	_rewarded_round = round.round_id
	ad_log.append("rewarded:result")
	if not simulate_ads:
		_bridge.advertisement.show_rewarded("result")
	return true

func _supported(kind: String) -> bool:
	if simulate_ads:
		return true
	if _bridge == null or not OS.has_feature("web") or _bridge.get("advertisement") == null:
		return false
	return bool(_bridge.advertisement.is_interstitial_supported if kind == "interstitial" else _bridge.advertisement.is_rewarded_supported)

func _on_ad_state(state: String, kind: String) -> void:
	if ["opened", "closed", "failed", "rewarded"].has(state):
		track("ad_" + kind, {"state": state})
	if state == "opened":
		_ad_playing = true
		AudioServer.set_bus_mute(0, true)
	elif state == "closed" or state == "failed":
		_ad_playing = false
		_on_portal_audio(not SketchSound.portal_silenced)
	if kind != "rewarded":
		return
	if state == "rewarded" and not _rewarded_round.is_empty() and not rewarded_paid.has(_rewarded_round):
		rewarded_paid[_rewarded_round] = true
		var entry := get_tree().current_scene
		if entry != null and entry.has_method("settle_bonus"):
			entry.settle_bonus(_rewarded_round + "-ad", AD_REWARD_SALVAGE)
	if state == "rewarded" or state == "closed" or state == "failed":
		_rewarded_round = ""
