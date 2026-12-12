extends Control

const SAVED_PATH := "user://rooms.cfg"

var _save := ConfigFile.new()
var _address: LineEdit
var _saved: ItemList
var _port: SpinBox
var _roster: Label
var _workbench: VBoxContainer
var _map_table: VBoxContainer
var _wardrobe: VBoxContainer
var _trim_buttons: Dictionary = {}
## SS-M5.2: the map table lists the 9 stages as a compact 3x3 grid, with the chosen stage's goal below.
var _stage_buttons: Array[Button] = []
var _stage_goal: Label
var _play: Button
## SS-M5.2 (Gemini on #32): the airship panel shows one section at a time behind three tabs.
var _tab_bar: HBoxContainer
var _tab_buttons := {}
var _tab_pages := {}
var _tab := "stages"
var _upgrade_buttons: Dictionary = {}
var _status: Label
var _connect_panel: VBoxContainer
var _room_actions: HBoxContainer
var _ready_button: Button
var _start: Button
var _leave: Button
var _backdrop: ColorRect
var _hero_row: HBoxContainer
var _logo: TextureRect
var _hero_buttons: Array[Button] = []
var _how_to: Label
var _online: VBoxContainer
var _sound: Button
var _practice: Button
var _hero_note: Label
var _left_gap: Control
var _right_gap: Control
var _rejoin: Button
var _daily: Button
var _daily_note: Label
var _daily_top: Array = []
## SS-F11a: web rooms on the Playgama relay.
var _web_buttons: Array[Button] = []
var _room_field: LineEdit
var _code_row: HBoxContainer
var _code_label: Label
var _invite: Button

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layout_direction = Control.LAYOUT_DIRECTION_APPLICATION_LOCALE # SS-F10b: the title mirrors in Arabic
	_backdrop = ColorRect.new()
	_backdrop.color = Color("#172c3e")
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_backdrop)
	# Centered while connecting; pushed to the right edge once the room gathers, so the airship
	# deck stays visible on the left.
	var center := HBoxContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	_left_gap = Control.new()
	_left_gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.add_child(_left_gap)
	var panel := PanelContainer.new()
	panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	panel.custom_minimum_size.x = 420
	# Gemini's title critique (Chalk-Pop Craft): a cream papercraft card with a navy ink edge, navy
	# text, navy secondary buttons with chalk-white letters, the chosen hero in cyan chalk.
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#FFF7E6")
	style.border_color = NAVY
	style.set_border_width_all(4)
	style.set_corner_radius_all(20)
	for side in [SIDE_LEFT, SIDE_RIGHT, SIDE_TOP, SIDE_BOTTOM]:
		style.set_content_margin(side, 14)
	panel.add_theme_stylebox_override("panel", style)
	panel.theme = _card_theme()
	center.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 3)
	panel.add_child(column)
	_right_gap = Control.new()
	_right_gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.add_child(_right_gap)

	# Gemini's logo, one per language (Chalk-Pop Craft: every screen shows one language).
	_logo = TextureRect.new()
	_logo.name = "Logo"
	_logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_logo.custom_minimum_size = Vector2(0, 86)
	_logo.tooltip_text = "Sketch & Scavenge"
	_set_logo()
	column.add_child(_logo)
	# SS-M5.1: the adventurer you play, on the title and between raids (saved on this device).
	_hero_row = HBoxContainer.new()
	column.add_child(_hero_row)
	for i in SketchSettings.HEROES.size():
		var hero := i
		var pick := _button(_hero_row, SketchSettings.HEROES[i], func(): _pick_hero(hero))
		pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_hero_buttons.append(pick)
	# SS-F8a (owner #12): what the chosen hero does differently.
	_hero_note = Label.new()
	_hero_note.add_theme_font_size_override("font_size", 13)
	_hero_note.add_theme_color_override("font_color", Color("#D6304F"))
	_hero_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hero_note.custom_minimum_size.x = 380
	column.add_child(_hero_note)
	_connect_panel = VBoxContainer.new()
	_connect_panel.add_theme_constant_override("separation", 8)
	column.add_child(_connect_panel)
	var tagline := Label.new()
	tagline.text = "Grab the treasure, draw your way past the monsters,\nand sail home before the tide."
	tagline.add_theme_font_size_override("font_size", 14)
	_connect_panel.add_child(tagline)
	# One click to fun: straight into Sunbreak Cove with three bot friends (plan Q1, Gemini and Codex).
	var play := _button(_connect_panel, "Play", func(): Lobby.start_solo_raid(SketchSettings.hero(), _title_stage()))
	_play = play
	play.add_theme_font_size_override("font_size", 22)
	play.custom_minimum_size.y = 46
	# The one action that matters on the title gets the accent color (Gemini on #30).
	for state_name in ["normal", "hover", "pressed", "focus"]:
		var accent := _flat(Color("#FFC72C") if state_name != "hover" else Color("#FFD65C"), 15, NAVY, 3)
		play.add_theme_stylebox_override(state_name, accent)
	play.add_theme_color_override("font_color", NAVY)
	play.add_theme_color_override("font_hover_color", NAVY)
	# SS-16 (owner #16): back into a raid the connection dropped, for two minutes.
	_rejoin = _button(_connect_panel, "Rejoin raid", Lobby.rejoin)
	_rejoin.name = "RejoinButton"
	var extras := HBoxContainer.new()
	_connect_panel.add_child(extras)
	var more := HBoxContainer.new()
	_connect_panel.add_child(more)
	# SS-F7c (owner #41): the practice cove: every chalk shape, no monsters, no tide, nothing saved.
	_practice = _button(more, "Practice", func(): Lobby.start_practice(SketchSettings.hero()))
	# SS-F8a (owner #11): the feats earned on this device.
	var feats := _button(more, "Feats", func():
		if get_node_or_null("Feats") == null:
			var feats_panel := SketchFeatsPanel.new()
			feats_panel.name = "Feats"
			add_child(feats_panel))
	feats.name = "FeatsButton"
	feats.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_practice.name = "Practice"
	_practice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# SS-F8b (owner #11): today's daily raid, with this device's best and streak (and the platform's
	# daily top 5 where the portal has boards).
	_daily = _button(_connect_panel, "", func(): Lobby.start_daily(SketchSettings.hero()))
	_daily.name = "DailyButton"
	_daily_note = Label.new()
	_daily_note.name = "DailyNote"
	_daily_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_daily_note.add_theme_font_size_override("font_size", 12)
	_connect_panel.add_child(_daily_note)
	SketchDaily.fetch_top(func(rows: Array) -> void:
		_daily_top = rows
		_refresh.call_deferred()) # may answer at once, before the rest of the menu exists
	_button(extras, "How to play", func():
		_how_to.text = SketchSettings.HOW_TO # re-read: key names learned since (Codex P2 on #43)
		_how_to.visible = not _how_to.visible).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# Browsers cannot open ENet sockets: the web build offers solo play only (co-op online is v1.1).
	_sound = _button(extras, "", func():
		SketchSound.set_muted(not SketchSound.muted())
		_refresh())
	_sound.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# SS-F4b (owner #24, #38): volume, picture quality, fullscreen and keys.
	_button(extras, "Settings", func():
		if get_node_or_null("Settings") == null:
			var settings := SketchSettingsPanel.new()
			settings.name = "Settings"
			add_child(settings)).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# SS-F11a (owner #4): the web build offers friends too, through the Playgama relay.
	var friends := _button(extras, "Play with friends", func(): _online.visible = not _online.visible)
	friends.name = "FriendsButton"
	friends.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_how_to = Label.new()
	_how_to.visible = false
	_how_to.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_how_to.add_theme_font_size_override("font_size", 13)
	_how_to.text = SketchSettings.HOW_TO
	_connect_panel.add_child(_how_to)
	var online := VBoxContainer.new()
	online.visible = false
	_online = online
	_connect_panel.add_child(online)
	if OS.has_feature("web"):
		_build_web_online(online)
	else:
		_build_ip_online(online)

	_roster = Label.new()
	_roster.add_theme_font_size_override("font_size", 14)
	column.add_child(_roster)
	# SS-F11a: the room's own id, to copy and share as-is (Gemini on #55), and the portal's invite.
	_code_row = HBoxContainer.new()
	column.add_child(_code_row)
	_code_label = Label.new()
	_code_label.name = "RoomCode"
	_code_row.add_child(_code_label)
	_button(_code_row, "Copy room id", func():
		DisplayServer.clipboard_set(Lobby.room_code)
		_status.text = tr("Room id copied.")).name = "CopyRoomId"
	_invite = _button(_code_row, "Invite friends", SketchOnline.invite)
	_room_actions = HBoxContainer.new()
	column.add_child(_room_actions)
	_ready_button = _button(_room_actions, "Ready", func(): Lobby.set_ready(not Lobby.seats.get(Net.my_id(), false)))
	_start = _button(_room_actions, "Start round", _start_raid)
	_leave = _button(_room_actions, "Leave", Lobby.leave)
	_tab_bar = HBoxContainer.new()
	column.add_child(_tab_bar)
	for tab: String in ["stages", "workbench", "wardrobe"]:
		var name := tab
		var tab_button := _button(_tab_bar, tab.capitalize(), func():
			_tab = name
			_refresh())
		tab_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_tab_buttons[tab] = tab_button
		var page := VBoxContainer.new()
		column.add_child(page)
		_tab_pages[tab] = page
	_map_table = VBoxContainer.new()
	_tab_pages["stages"].add_child(_map_table)
	var grid := GridContainer.new()
	grid.columns = 3
	_map_table.add_child(grid)
	for i in SketchStages.count():
		var index := i
		var pin := _button(grid, "", func(): Lobby.choose_stage(index))
		pin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pin.autowrap_mode = TextServer.AUTOWRAP_OFF
		_stage_buttons.append(pin)
	_stage_goal = Label.new()
	_stage_goal.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_stage_goal.add_theme_font_size_override("font_size", 13)
	_map_table.add_child(_stage_goal)
	_wardrobe = VBoxContainer.new()
	_tab_pages["wardrobe"].add_child(_wardrobe)
	_trim_buttons[""] = _button(_wardrobe, "No trim", func(): Lobby.choose_trim(""))
	for row: Dictionary in SketchWardrobe.ROWS:
		var trim_id: String = row["id"]
		_trim_buttons[trim_id] = _button(_wardrobe, row["name"], func(): Lobby.choose_trim(trim_id))
	_workbench = VBoxContainer.new()
	_tab_pages["workbench"].add_child(_workbench)
	for row: Dictionary in SketchUpgrades.ROWS:
		var id: String = row["id"]
		_upgrade_buttons[id] = _button(_workbench, row["name"], func(): Lobby.request_upgrade(id))
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_status)
	Lobby.changed.connect(_refresh)
	_refresh()

## Desktop: ENet rooms by IP and port, with saved addresses.
func _build_ip_online(online: VBoxContainer) -> void:
	var host_row := HBoxContainer.new()
	online.add_child(host_row)
	_port = SpinBox.new()
	_port.min_value = 1024
	_port.max_value = 65535
	_port.value = Net.DEFAULT_PORT
	_port.prefix = "Port"
	host_row.add_child(_port)
	_button(host_row, "Host room", func(): Lobby.host(int(_port.value)))
	_address = LineEdit.new()
	_address.placeholder_text = "127.0.0.1:24567"
	_address.text_submitted.connect(func(value): Lobby.join(value))
	online.add_child(_address)
	var address_row := HBoxContainer.new()
	online.add_child(address_row)
	_button(address_row, "Join", func(): Lobby.join(_address.text))
	_button(address_row, "Save address", _save_address)
	_button(address_row, "Remove saved", _remove_address)
	_saved = ItemList.new()
	_saved.custom_minimum_size.y = 90
	_saved.item_selected.connect(func(index): _address.text = _saved.get_item_text(index))
	online.add_child(_saved)
	_save.load(SAVED_PATH)
	for endpoint: String in _save.get_value("rooms", "addresses", PackedStringArray()):
		_saved.add_item(endpoint)

## SS-F11a (owner #4, #5): web rooms. Without the relay (anywhere but Playgama with the game's token)
## the panel says so in one line and the web game stays solo.
func _build_web_online(online: VBoxContainer) -> void:
	if not SketchOnline.supported():
		var note := Label.new()
		note.name = "NoRelay"
		note.text = "Playing with friends opens on Playgama. Here you raid with three bots."
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		note.add_theme_font_size_override("font_size", 13)
		online.add_child(note)
		return
	var row := HBoxContainer.new()
	online.add_child(row)
	_web_buttons.append(_button(row, "Quick match", SketchOnline.quick_match))
	_web_buttons.append(_button(row, "Make a room", SketchOnline.make_room))
	var join_row := HBoxContainer.new()
	online.add_child(join_row)
	_room_field = LineEdit.new()
	_room_field.name = "RoomField"
	_room_field.placeholder_text = "Room id"
	_room_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_room_field.text_submitted.connect(SketchOnline.join)
	join_row.add_child(_room_field)
	_web_buttons.append(_button(join_row, "Join room", func(): SketchOnline.join(_room_field.text)))
	for button in _web_buttons:
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_web_buttons[0].name = "QuickMatch"
	_web_buttons[1].name = "MakeRoom"
	_web_buttons[2].name = "JoinRoom"
	# A friend's invite link opens the game straight into their room.
	SketchOnline.join_from_invite.call_deferred()

const NAVY := Color("#1D2440")
const CHALK_WHITE := Color("#FFF7E6")
const CHALK_CYAN := Color("#00E5FF")

static func _flat(fill: Color, radius: int, border: Color = Color("#1D2440"), width: int = 2) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(width)
	box.set_corner_radius_all(radius)
	box.content_margin_left = 8
	box.content_margin_right = 8
	box.content_margin_top = 3
	box.content_margin_bottom = 3
	return box

static func _card_theme() -> Theme:
	var theme := Theme.new()
	theme.set_color("font_color", "Label", NAVY)
	theme.set_stylebox("normal", "Button", _flat(NAVY, 11))
	theme.set_stylebox("hover", "Button", _flat(Color("#2E3A66"), 11))
	theme.set_stylebox("pressed", "Button", _flat(CHALK_CYAN, 11))
	theme.set_stylebox("focus", "Button", _flat(Color(0, 0, 0, 0), 11, CHALK_CYAN, 2))
	theme.set_stylebox("disabled", "Button", _flat(Color("#9AA0B5", 0.55), 11, Color("#9AA0B5", 0.8))) # SS-N24: plainly off
	for key in ["font_color", "font_hover_color", "font_focus_color"]:
		theme.set_color(key, "Button", CHALK_WHITE)
	theme.set_color("font_pressed_color", "Button", NAVY)
	theme.set_color("font_disabled_color", "Button", Color(NAVY, 0.5))
	return theme

func _button(parent: Control, label: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = label
	button.pressed.connect(func(): SketchSound.play("click"))
	button.add_theme_font_size_override("font_size", 13)
	button.custom_minimum_size.y = 24
	# Long requirement texts wrap instead of widening the panel over the deck (rows only; the
	# Ready/Start/Leave buttons share a line and keep their width).
	if parent is VBoxContainer:
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.pressed.connect(action)
	parent.add_child(button)
	return button

func _save_address() -> void:
	var endpoint := _address.text.strip_edges()
	if Lobby.parse_address(endpoint).is_empty():
		_status.text = "Enter a valid IP and port to save the address."
		return
	var selected := _saved.get_selected_items()
	if selected.is_empty():
		_saved.add_item(endpoint)
	else:
		_saved.set_item_text(selected[0], endpoint)
		_saved.deselect_all()
	_write_addresses()

func _remove_address() -> void:
	var selected := _saved.get_selected_items()
	if not selected.is_empty():
		_saved.remove_item(selected[0])
		_write_addresses()

func _write_addresses() -> void:
	var addresses := PackedStringArray()
	for i in _saved.item_count:
		addresses.append(_saved.get_item_text(i))
	_save.set_value("rooms", "addresses", addresses)
	if _save.save(SAVED_PATH) != OK:
		_status.text = "Could not save the address list."

## The stage the title's Play continues at, from this device's own airship save.
func _title_stage() -> int:
	return SketchStages.next_stage(Lobby.local_airship.get("stages", {}), Lobby.local_airship.get("upgrades", []))

## Solo rooms have nobody to wait for: Start readies you and sets off.
func _start_raid() -> void:
	if SketchRaidOverlay.is_solo():
		Lobby.set_ready(true)
	Lobby.start_round()

func _pick_hero(hero: int) -> void:
	SketchSettings.set_value("hero", hero)
	if Lobby.is_gathering():
		Lobby.choose_hero(hero)
	else:
		Lobby.changed.emit() # the title deck shows the new adventurer

## SS-F10b: a new language from Settings re-labels everything built from code.
func _set_logo() -> void:
	if _logo != null:
		var arabic := TranslationServer.get_locale().begins_with("ar")
		_logo.texture = load("res://art/gemini/logo/logo_ar.png" if arabic else "res://art/gemini/logo/logo_en.png")

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		_set_logo()
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_refresh()

func _refresh() -> void:
	# The title screen stands on the airship deck too (SS-M5.1), so the panel always docks to the side.
	var on_deck := Lobby.is_gathering() or Lobby.state == Lobby.State.OFFLINE
	_hero_row.visible = on_deck
	_hero_note.visible = on_deck
	var title := Lobby.state == Lobby.State.OFFLINE
	var workbench_open := title or Lobby.state == Lobby.State.HUB
	if title:
		_play.disabled = Lobby.local_save_loading
		var next := _title_stage()
		_play.text = tr("Play · Stage %d") % (next + 1)
	_sound.text = tr("Sound: off") if SketchSound.muted() else tr("Sound: on")
	_rejoin.visible = Lobby.can_rejoin()
	if title:
		_daily.text = SketchDaily.label()
		_daily.disabled = Lobby.local_save_loading
		var daily_status := SketchDaily.status()
		var notes := PackedStringArray()
		if int(daily_status["best"]) >= 0:
			notes.append(tr("Best today %d") % int(daily_status["best"]))
		if int(daily_status["streak"]) > 0:
			notes.append(tr("Streak %d days") % int(daily_status["streak"]))
		for row: Dictionary in _daily_top:
			notes.append("%d. %s %d" % [int(row["rank"]), str(row["name"]), int(row["score"])])
		_daily_note.text = "   ·   ".join(notes)
		_daily_note.visible = not notes.is_empty()
	var mine := int(Lobby.heroes.get(Net.my_id(), SketchSettings.hero())) if Lobby.is_gathering() else SketchSettings.hero()
	for i in _hero_buttons.size():
		var taken := false
		for id: int in Lobby.heroes:
			taken = taken or (id != Net.my_id() and int(Lobby.heroes[id]) == i)
		_hero_buttons[i].text = tr(SketchSettings.HEROES[i]) + (tr(" (you)") if i == mine else (tr(" · taken") if taken else ""))
		_hero_buttons[i].tooltip_text = SketchHeroes.describe(i) # SS-F8a: each hero's passive
		_hero_buttons[i].disabled = i == mine or taken
		if i == mine:
			_hero_buttons[i].add_theme_stylebox_override("disabled", _flat(CHALK_CYAN, 11))
			_hero_buttons[i].add_theme_color_override("font_disabled_color", NAVY)
		else:
			_hero_buttons[i].remove_theme_stylebox_override("disabled")
			_hero_buttons[i].remove_theme_color_override("font_disabled_color")
	_hero_note.text = SketchHeroes.describe(mine) if mine >= 0 else ""
	_backdrop.visible = not on_deck
	_right_gap.size_flags_stretch_ratio = 0.04 if on_deck else 1.0
	# The airship (HUB) gathers players for the next raid exactly like the first lobby.
	var solo := SketchRaidOverlay.is_solo()
	_roster.visible = (Lobby.is_gathering() or Lobby.state == Lobby.State.STARTING) and not solo
	_ready_button.visible = Lobby.is_gathering()
	_ready_button.text = tr("Unready") if Lobby.seats.get(Net.my_id(), false) else tr("Ready")
	_start.visible = Net.is_server_active() and Lobby.is_gathering()
	_start.disabled = not Lobby.can_start() and not (solo and Lobby.is_gathering())
	if solo:
		_ready_button.visible = false
		_start.text = "Start raid"
	if (_tab == "workbench" and not workbench_open) or (title and _tab == "wardrobe"):
		_tab = "stages"
	_tab_bar.visible = on_deck
	_tab_buttons["stages"].text = tr("Home") if title else tr("Stages")
	_tab_buttons["wardrobe"].visible = not title
	_tab_buttons["workbench"].visible = workbench_open
	for tab: String in _tab_pages:
		(_tab_pages[tab] as Control).visible = on_deck and tab == _tab
		(_tab_buttons[tab] as Button).disabled = tab == _tab
	_connect_panel.visible = title and _tab != "workbench"
	_room_actions.visible = not title
	# The map table: the host picks the next island; everyone sees the choice.
	_map_table.visible = Lobby.is_gathering()
	var unlocked_with: Array = Lobby.airship.get("upgrades", [])
	var best: Dictionary = Lobby.airship.get("stages", {})
	for i in _stage_buttons.size():
		var open := SketchStages.is_unlocked(i, best, unlocked_with)
		var stars := int(best.get(SketchStages.row(i)["id"], 0))
		_stage_buttons[i].text = (tr("Stage %d · %d/3") % [i + 1, stars]) if open else (tr("Stage %d · locked") % (i + 1))
		_stage_buttons[i].tooltip_text = SketchStages.goal_text(i) + ("" if open else " · " + SketchStages.lock_reason(i, best, unlocked_with))
		_stage_buttons[i].disabled = not open or not Net.is_server_active() or Lobby.stage == i
	var island_row := SketchIslands.resolve(Lobby.island)
	var best_times: Dictionary = Lobby.airship.get("best_times", {})
	for i in _stage_buttons.size():
		var best_time := float(best_times.get(SketchStages.row(i)["id"], -1.0))
		if best_time >= 0.0:
			_stage_buttons[i].tooltip_text += tr(" · Best time %s") % SketchStages.clock(best_time)
	_stage_goal.text = tr("Next: %s · %s · %d salvage per chest") % [SketchStages.goal_text(Lobby.stage), tr(island_row["name"]), int(island_row["salvage_per_chest"])] \
		+ "\n" + SketchStages.star_rules_text()
	# The wardrobe: trims earned by bringing treasure home; each player picks their own.
	# Also in the first lobby: trims earned in earlier sessions can be worn on the first raid (Codex P2).
	_wardrobe.visible = Lobby.is_gathering()
	var shelf: Dictionary = Lobby.airship.get("trophies", {})
	var wearing: String = Lobby.trims.get(Net.my_id(), "")
	_trim_buttons[""].text = tr("No trim") + (tr(" · wearing") if wearing.is_empty() else "")
	_trim_buttons[""].disabled = wearing.is_empty()
	for row: Dictionary in SketchWardrobe.ROWS:
		var trim_button: Button = _trim_buttons[row["id"]]
		var earned := SketchWardrobe.is_unlocked(row["id"], shelf)
		var note := tr("wearing") if wearing == row["id"] else ("" if earned else SketchWardrobe.missing(row["id"], shelf))
		trim_button.text = tr(row["name"]) + ("" if note.is_empty() else " · " + note)
		trim_button.disabled = not earned or wearing == row["id"]
	# The airship workbench: shared salvage buys upgrades between raids.
	_workbench.visible = workbench_open
	var profile := Lobby.local_airship if title else Lobby.airship
	var owned: Array = profile.get("upgrades", [])
	var salvage := int(profile.get("salvage", 0))
	for row: Dictionary in SketchUpgrades.ROWS:
		var button: Button = _upgrade_buttons[row["id"]]
		var refusal := SketchUpgrades.refusal(row["id"], owned, salvage)
		var label := tr("%s · %d salvage") % [tr(row["name"]), int(row["cost"])]
		button.text = label + (tr(" · built") if owned.has(row["id"]) else ("" if refusal.is_empty() else " · " + refusal))
		button.disabled = (title and Lobby.local_save_loading) or not refusal.is_empty()
	_leave.text = tr("Cancel") if Lobby.state == Lobby.State.CONNECTING else tr("Leave")
	for button in _web_buttons:
		button.disabled = SketchOnline.busy or Lobby.local_save_loading
	_code_row.visible = not Lobby.room_code.is_empty() and not title
	_code_label.text = tr("Room id: %s") % Lobby.room_code
	_invite.visible = SketchOnline.can_invite()
	var lines := PackedStringArray()
	for id: int in Lobby.seats:
		var name := tr("Host") if id == 1 else tr("Player %d") % (lines.size() + 1)
		if id == Net.my_id():
			name += tr(" (you)")
		lines.append("%s · %s" % [name, tr("ready") if Lobby.seats[id] else tr("waiting")])
	for vacancy in Lobby.ROOM_SIZE - Lobby.seats.size():
		lines.append(tr("Open seat"))
	_roster.text = "\n".join(lines)
	_status.text = tr("Loading the island…") if Lobby.state == Lobby.State.STARTING else tr(Lobby.message)
	if workbench_open and profile.has("salvage"):
		if not _status.text.is_empty():
			_status.text += "\n"
		_status.text += tr("Airship salvage: %d") % salvage + tr(" · spend it at the Workbench")
