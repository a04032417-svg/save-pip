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

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_bridge = get_node_or_null(BRIDGE_PATH)
	if _bridge == null or _bridge.platform == null:
		return
	_bridge.platform.pause_state_changed.connect(_on_portal_pause)
	_bridge.platform.audio_state_changed.connect(_on_portal_audio)
	_on_portal_audio(bool(_bridge.platform.is_audio_enabled))

func _process(_delta: float) -> void:
	if not _ready_sent and Lobby.state == Lobby.State.OFFLINE and get_tree().current_scene != null \
			and get_tree().get_frame() > 2:
		_ready_sent = true
		_send("game_ready")
	var round := _find_round()
	if round != _round:
		if _round != null and _round_phase < SketchRound.Phase.ESCAPED:
			_send("gameplay_stopped") # left mid-raid
		_round = round
		_round_phase = -1
	if _round == null:
		return
	var phase := int(_round.phase)
	if phase == _round_phase:
		return
	var level := not (Net.lobby_enabled and Lobby.practice) # SS-F7c: the practice cove is gameplay, not a level
	if phase < SketchRound.Phase.ESCAPED and (_round_phase < 0 or _round_phase >= SketchRound.Phase.ESCAPED):
		# A new raid, or the same island raided again from the card's Retry.
		_send("gameplay_started")
		if level:
			_send("level_started", {"level": str(Lobby.stage + 1)})
	if phase == SketchRound.Phase.ESCAPED:
		# Cleared means the stage goal was met (a star), not just any treasure (Codex P2 on #37).
		var cleared := _round.extracted_count > 0
		if Net.lobby_enabled:
			cleared = SketchStages.stars(Lobby.stage, _round.extracted_count, _round.seconds_left, _round.full_duration) > 0
		if level:
			_send("level_completed" if cleared else "level_failed", {"level": str(Lobby.stage + 1)})
		_send("gameplay_stopped")
	elif phase == SketchRound.Phase.FLOODED:
		if level:
			_send("level_failed", {"level": str(Lobby.stage + 1)})
		_send("gameplay_stopped")
	_round_phase = phase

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
