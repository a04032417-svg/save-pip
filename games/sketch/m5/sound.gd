class_name SketchSound
extends Node
## Sound for SS-M5.1. Every peer hears its own copy of the raid by watching replicated state (gadget
## counts, the round phase and tide, its own player's carry/stun flags), so no gameplay code or RPC
## changes are needed. The sounds are synthesized by tools/make_sfx.py.

const NAMES := ["chalk", "bridge", "pickup", "hit", "horn", "success", "fail", "click", "ocean"]
const VOICES := 6
const TIDE_WARNING := 60.0

static var instance: SketchSound

var game: Node3D
var _streams := {}
var _voices: Array[AudioStreamPlayer] = []
var _next := 0
var _ambience: AudioStreamPlayer
var _last := {}

func _ready() -> void:
	instance = self
	process_mode = Node.PROCESS_MODE_ALWAYS
	for sound: String in NAMES:
		_streams[sound] = load("res://assets/sfx/%s.wav" % sound)
	var surf := _streams["ocean"] as AudioStreamWAV
	surf.loop_mode = AudioStreamWAV.LOOP_FORWARD
	surf.loop_end = surf.data.size() / 2 # 16-bit mono frames
	SketchPrefs.ensure_buses() # the Effects bus exists before any voice is routed to it (Gemini on #44)
	for i in VOICES:
		var voice := AudioStreamPlayer.new()
		voice.bus = "Effects" # SS-F4b: the Effects volume slider (SketchPrefs makes the bus)
		add_child(voice)
		_voices.append(voice)
	_ambience = AudioStreamPlayer.new()
	_ambience.bus = "Effects"
	_ambience.stream = surf
	_ambience.volume_db = -14.0
	add_child(_ambience)
	apply_settings()

static func play(sound: String, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	if instance != null:
		instance._play(sound, volume_db, pitch)

static func muted() -> bool:
	return bool(SketchSettings.get_value("muted", false))

static func set_muted(value: bool) -> void:
	SketchSettings.set_value("muted", value)
	if instance != null:
		instance.apply_settings()

## SS-F3a: a web portal can silence the game (e.g. during an ad) on top of the player's own switch.
static var portal_silenced := false

func apply_settings() -> void:
	AudioServer.set_bus_mute(0, muted() or portal_silenced)

func _play(sound: String, volume_db: float, pitch: float = 1.0) -> void:
	if not _streams.has(sound):
		return
	var voice := _voices[_next]
	_next = (_next + 1) % _voices.size()
	voice.stream = _streams[sound]
	voice.volume_db = volume_db
	voice.pitch_scale = pitch
	voice.play()

func _process(_delta: float) -> void:
	var raid := is_instance_valid(game) and game.island_round != null
	if raid != _ambience.playing:
		if raid:
			_ambience.play()
		else:
			_ambience.stop()
	if not raid:
		_last.clear()
		return
	var chalk: ChalkSystem = game.chalk
	var bridges := chalk.get_bridges().size()
	var others := chalk.get_ramps().size() + chalk.get_shields().size() + chalk.get_decoys().size() \
		+ chalk.get_ground_gadgets().size() + chalk.get_lanterns().size()
	var round: SketchRound = game.island_round
	var me := game.players_root.get_node_or_null("Player_%d" % Net.my_id()) as PlayerCharacter
	var now := {
		"bridges": bridges, "others": others, "phase": round.phase,
		"warned": round.seconds_left <= TIDE_WARNING, "surge": round.surge,
		"carrying": me != null and me.is_carrying, "stunned": me != null and me.is_stunned,
	}
	if not _last.is_empty():
		if now.bridges > _last.bridges:
			play("bridge")
		if now.others > _last.others:
			play("chalk", -3.0)
		if now.carrying and not _last.carrying:
			play("pickup")
		if now.stunned and not _last.stunned:
			play("hit")
		if now.warned and not _last.warned and round.phase < SketchRound.Phase.ESCAPED:
			play("horn")
		if now.surge and not _last.surge and round.phase < SketchRound.Phase.ESCAPED:
			play("horn", -1.0, 0.68) # SS-F7b: the surge is a deep horn, unlike the last-minute horn
		if now.phase != _last.phase:
			match now.phase:
				SketchRound.Phase.BOARDING:
					play("horn", -6.0)
				SketchRound.Phase.ESCAPED:
					play("success")
				SketchRound.Phase.FLOODED:
					play("fail")
	_last = now
