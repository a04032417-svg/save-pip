extends CanvasLayer
class_name SketchFeats
## SS-F8a (owner #11): ten feats (twelve with the SS-F8b daily ones), kept per device (co-op guests earn their own), each announced once
## with a short toast; toasts queue so two never overlap. No leaderboards, no daily tasks.

const LIST := [
	["first_escape", "First Escape", "Sail home from any raid."],
	["full_raft", "Full Raft", "Bring all 3 treasures home in one raid."],
	["three_stars", "Three Stars", "Earn 3 stars on any stage."],
	["chapter_1", "Chapter 1", "Clear every stage of chapter 1."],
	["chapter_2", "Chapter 2", "Clear every stage of chapter 2."],
	["chapter_3", "Chapter 3", "Clear every stage of chapter 3."],
	["chapter_4", "Chapter 4", "Clear every stage of chapter 4."],
	["chapter_5", "Chapter 5", "Clear every stage of chapter 5."],
	["shipwright", "Shipwright", "Build every airship upgrade."],
	["chalk_master", "Chalk Master", "Draw all 8 chalk gadgets (practice counts)."],
	["surge_runner", "Surge Runner", "Escape after the tide surge began."],
	["untouched", "Untouched", "Escape without being caught once."],
	["daily_raider", "Daily Raider", "Finish a daily raid."],
	["daily_streak", "Three in a Row", "Play the daily raid 3 days in a row."],
]
const GADGETS := ["bridge", "ramp", "shield", "decoy", "lantern", "hook", "spring", "slick"]
const TOAST_SECONDS := 3.2

static var instance: SketchFeats
var _queue: Array[String] = []
var _toast: PanelContainer
var _toast_text: Label
var _left := 0.0
var _showing := "" # the feat on the toast now
var _watched_round: SketchRound
var _round_phase := -1

static func earned() -> Array:
	return (SketchSettings.get_value("feats", []) as Array).duplicate()

static func has(id: String) -> bool:
	return earned().has(id)

## Marks a feat earned (once) and queues its toast. Returns true the first time.
static func earn(id: String) -> bool:
	var list := earned()
	if list.has(id):
		return false
	list.append(id)
	SketchSettings.set_value("feats", list)
	if instance != null:
		instance._queue.append(id)
	return true

## The chalk gadgets this device has drawn (Chalk Master).
static func drew(kind: String) -> void:
	if not GADGETS.has(kind):
		return
	var drawn: Array = (SketchSettings.get_value("drawn_gadgets", []) as Array).duplicate()
	if not drawn.has(kind):
		drawn.append(kind)
		SketchSettings.set_value("drawn_gadgets", drawn)
	if drawn.size() >= GADGETS.size():
		earn("chalk_master")

static func title(id: String) -> String:
	for row: Array in LIST:
		if row[0] == id:
			return TranslationServer.translate(row[1])
	return id

func _ready() -> void:
	instance = self
	layer = 25
	process_mode = Node.PROCESS_MODE_ALWAYS
	_toast = PanelContainer.new()
	_toast.layout_direction = Control.LAYOUT_DIRECTION_APPLICATION_LOCALE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.11, 0.21, 0.29, 0.94)
	style.border_color = Color("#f2b544")
	style.set_border_width_all(2)
	style.set_corner_radius_all(12)
	for side in [SIDE_LEFT, SIDE_RIGHT, SIDE_TOP, SIDE_BOTTOM]:
		style.set_content_margin(side, 12)
	_toast.add_theme_stylebox_override("panel", style)
	_toast_text = Label.new()
	_toast_text.add_theme_font_size_override("font_size", 18)
	_toast.add_child(_toast_text)
	_toast.visible = false
	add_child(_toast)
	Lobby.changed.connect(_check_airship)

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _toast_text != null and not _showing.is_empty():
		_toast_text.text = tr("Feat earned: %s") % title(_showing) # a new language re-words the toast

func _exit_tree() -> void:
	if instance == self:
		instance = null

func _process(delta: float) -> void:
	_watch_raid()
	if _left > 0.0:
		_left -= delta
		_toast.modulate.a = clampf(_left / 0.4, 0.0, 1.0)
		if _left <= 0.0:
			_toast.visible = false
		return
	if _queue.is_empty():
		return
	_showing = _queue.pop_front()
	_toast_text.text = tr("Feat earned: %s") % title(_showing)
	_toast.reset_size()
	_toast.position = Vector2((get_viewport().get_visible_rect().size.x - _toast.size.x) * 0.5, 186)
	_toast.modulate.a = 1.0
	_toast.visible = true
	_left = TOAST_SECONDS
	SketchSound.play("success", -8.0, 1.25)

## Raid feats, judged on this device when its raid ends (the practice cove earns none of these).
func _watch_raid() -> void:
	var round := _find_round()
	if round != _watched_round:
		_watched_round = round
		_round_phase = int(round.phase) if round != null else -1
		return
	if round == null:
		return
	var phase := int(round.phase)
	if phase == _round_phase:
		return
	_round_phase = phase
	if phase != SketchRound.Phase.ESCAPED or Lobby.practice:
		return
	earn("first_escape")
	if round.extracted_count >= 3:
		earn("full_raft")
	if SketchStages.stars(Lobby.stage, round.extracted_count, round.seconds_left, round.full_duration) >= 3:
		earn("three_stars")
	if round.seconds_left <= round.full_duration * SketchRound.SURGE_SHARE:
		earn("surge_runner")
	var me := round.game.players_root.get_node_or_null("Player_%d" % Net.my_id()) as PlayerCharacter
	if me != null and me.stun_count == 0:
		earn("untouched")

## Airship feats from the room's airship (the host's progress, as everyone in the room sees it).
func _check_airship() -> void:
	var stages: Dictionary = Lobby.airship.get("stages", {})
	for chapter in [1, 2, 3, 4, 5]:
		var all_cleared := true
		for i in SketchStages.count():
			var row := SketchStages.row(i)
			if int(row["chapter"]) == chapter and int(stages.get(row["id"], 0)) <= 0:
				all_cleared = false
		if all_cleared:
			earn("chapter_%d" % chapter)
	var built: Array = Lobby.airship.get("upgrades", [])
	if not built.is_empty() and SketchUpgrades.ROWS.all(func(row: Dictionary) -> bool: return built.has(row["id"])):
		earn("shipwright")

func _find_round() -> SketchRound:
	if Lobby.state != Lobby.State.PLAYING:
		return null
	var entry := get_tree().current_scene
	var game: Variant = entry.get("game") if entry != null else null
	if game == null or not is_instance_valid(game):
		return null
	return (game as Node).get("island_round") as SketchRound
