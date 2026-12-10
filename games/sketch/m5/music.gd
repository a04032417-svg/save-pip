extends Node
class_name SketchMusic
## SS-F10 (owner #23): the soundtrack. Our own pieces from tools/make_music.py, on the "Music" bus.
## - "hub" on the title and airship; "raid" on an island; the "tide" layer (same tempo and length as
##   "raid", started with it so they stay in step) fades in over the last minute of tide.
## - Crossfades, never cuts; the music ducks while the pause menu or settings are open.
## - Volume is the Music slider in Settings; Sound off and the portal's pause mute the Master bus.

const TRACKS := {
	"hub": "res://assets/music/hub.ogg",
	"raid": "res://assets/music/raid.ogg",
	"tide": "res://assets/music/tide.ogg",
}
const FADE_SECONDS := 1.5
const LEVEL_DB := -7.0 # sits under the sound effects
const MENU_DUCK := 0.5
const RAID_UNDER_TIDE := 0.6 # the raid bed steps back so the tide layer pushes through clean (Gemini)
const TIDE_SECONDS := 60.0 # matches the red TIDE badge
## Tracks that belong to each scene. raid and tide share one grid, so they always run together.
const SCENES := {"hub": ["hub"], "raid": ["raid", "tide"]}

var _players := {} # track name -> AudioStreamPlayer
var _gain := {} # track name -> current linear gain (0..1)
var scene := "" # "hub" or "raid": what is playing now (tests read it)
var tide_on := false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS # keeps fading while the game is paused
	SketchPrefs.ensure_buses()
	for track: String in TRACKS:
		var stream := load(TRACKS[track]) as AudioStreamOggVorbis
		if stream == null:
			push_warning("music: %s did not load" % TRACKS[track])
			continue
		stream.loop = true
		var player := AudioStreamPlayer.new()
		player.name = "Music_" + track
		player.stream = stream
		player.bus = "Music"
		player.process_mode = Node.PROCESS_MODE_ALWAYS
		player.volume_db = -80.0
		add_child(player)
		_players[track] = player
		_gain[track] = 0.0
	if OS.has_feature("web"):
		# The CI start test on the slim web template checks this line: the Vorbis decoder is in the build.
		print("[MUSIC] loaded %d tracks" % _players.size())

func _process(delta: float) -> void:
	var round := _find_round()
	var want := "raid" if round != null else "hub"
	tide_on = round != null and round.seconds_left <= TIDE_SECONDS and round.phase < SketchRound.Phase.ESCAPED
	if want != scene:
		scene = want
		_start_together(SCENES[want])
	var duck := MENU_DUCK if SketchRaidOverlay.menu_open else 1.0
	var targets := {"hub": 1.0 if scene == "hub" else 0.0, "raid": (RAID_UNDER_TIDE if tide_on else 1.0) if scene == "raid" else 0.0,
		"tide": 1.0 if scene == "raid" and tide_on else 0.0}
	var step := delta / FADE_SECONDS
	for track: String in _players:
		var player: AudioStreamPlayer = _players[track]
		_gain[track] = move_toward(float(_gain[track]), float(targets[track]), step)
		player.volume_db = LEVEL_DB + linear_to_db(maxf(float(_gain[track]) * duck, 0.0001))
		if _gain[track] <= 0.0 and player.playing and not track in SCENES[scene]:
			player.stop() # faded out of an old scene: no decoding for silence

## A scene's tracks start on the same frame, from the top, unless all of them are still playing
## (back to a scene that was fading out: it just fades in again, still in step).
func _start_together(tracks: Array) -> void:
	var all_playing := true
	for track: String in tracks:
		var player: AudioStreamPlayer = _players.get(track)
		all_playing = all_playing and player != null and player.playing
	if all_playing:
		return
	for track: String in tracks:
		var player: AudioStreamPlayer = _players.get(track)
		if player != null:
			player.play()

## How loud a track is right now (0..1, before the menu duck). For tests.
func gain(track: String) -> float:
	return float(_gain.get(track, 0.0))

func _find_round() -> SketchRound:
	if Lobby.state != Lobby.State.PLAYING and Lobby.state != Lobby.State.STARTING:
		return null
	var entry := get_tree().current_scene
	var game: Variant = entry.get("game") if entry != null else null
	if game == null or not is_instance_valid(game):
		return null
	return (game as Node).get("island_round") as SketchRound
