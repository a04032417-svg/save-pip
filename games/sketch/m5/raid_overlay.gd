class_name SketchRaidOverlay
extends CanvasLayer
## SS-M5.1 in-raid screens: the pause menu (Esc or P) and the end-of-raid card. A solo raid really
## pauses; an online room keeps running (the host cannot stop everyone's game). The card replaces the
## silent auto-return: the host picks "Back to the airship" or "Raid again"; guests see the result.

var entry: Node
var pause_panel: PanelContainer
var card: PanelContainer
var card_title: Label
var card_body: Label
var card_buttons: HBoxContainer
var card_wait: Label
var next_button: Button
var _sound_button: Button
var _restart_button: Button
var _leave_confirm: VBoxContainer
var _settings: SketchSettingsPanel
## SS-F4b (owner #19): true while the pause menu or the settings panel is open, in any mode; local
## play input (move, draw, grab, ping) reads it, so an online raid keeps running for others but the
## player's own keys do nothing behind the menu.
static var menu_open := false
var _retry_button: Button
var _ad_button: Button # SS-AD: the solo card's optional rewarded ad
var _dim: ColorRect

func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Paused = a modal: the island dims behind the menu (Gemini visual gate on #44).
	_dim = ColorRect.new()
	_dim.color = Color(0.02, 0.05, 0.08, 0.5)
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.visible = false
	add_child(_dim)
	pause_panel = _panel()
	var column := pause_panel.get_child(0) as VBoxContainer
	_heading(column, "Paused")
	_button(column, "Resume", func(): set_paused(false))
	# SS-F4b (owner #40): restart the stage from the pause menu (solo, or the host of an online room).
	_restart_button = _button(column, "Restart stage", _restart)
	_button(column, "Settings", _open_settings)
	_sound_button = _button(column, "", _toggle_sound)
	var how := Label.new()
	how.name = "HowTo"
	how.text = SketchSettings.HOW_TO
	how.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	how.add_theme_font_size_override("font_size", 12)
	how.add_theme_constant_override("line_spacing", -1)
	column.add_child(how)
	# SS-F4b (owner #55): leaving loses this raid's loot, so it asks first.
	var leave := _button(column, "Leave the raid", func():
		_leave_confirm.visible = true)
	_leave_confirm = VBoxContainer.new()
	_leave_confirm.visible = false
	var warning := Label.new()
	warning.text = "Leave? Treasure from this raid is lost."
	warning.add_theme_color_override("font_color", Color("#C8324F"))
	_leave_confirm.add_child(warning)
	var answers := HBoxContainer.new()
	_button(answers, "Leave", func():
		_leave_confirm.visible = false
		set_paused(false)
		Lobby.leave()).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button(answers, "Stay", func(): _leave_confirm.visible = false).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_leave_confirm.add_child(answers)
	column.add_child(_leave_confirm)
	leave.name = "Leave"
	card = _panel()
	var card_column := card.get_child(0) as VBoxContainer
	card_title = _heading(card_column, "")
	card_body = Label.new()
	card_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	card_column.add_child(card_body)
	_ad_button = _button(card_column, "", func():
		var game: Node3D = entry.game if entry != null and is_instance_valid(entry.game) else null
		if game != null:
			Portal.request_reward(game.island_round))
	_ad_button.visible = false
	card_buttons = HBoxContainer.new()
	card_column.add_child(card_buttons)
	_button(card_buttons, "Back to the airship", func(): Lobby.return_to_hub()).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_retry_button = _button(card_buttons, "Retry stage", _raid_again)
	_retry_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	next_button = _button(card_buttons, "Next stage", _next_stage)
	next_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card_wait = Label.new()
	card_wait.text = "The host chooses what happens next."
	card_column.add_child(card_wait)
	_refresh_sound()

## True when this game has no network peers to keep in step (solo or the web build).
static func is_solo() -> bool:
	return Lobby.state != Lobby.State.OFFLINE and Net.multiplayer.multiplayer_peer is OfflineMultiplayerPeer

func set_paused(value: bool) -> void:
	pause_panel.visible = value
	_dim.visible = value
	_set_menu_open(value or is_instance_valid(_settings))
	if not value and _leave_confirm != null:
		_leave_confirm.visible = false
	if _restart_button != null:
		_restart_button.visible = Net.is_server_active()
	var how := pause_panel.find_child("HowTo", true, false) as Label
	if how != null:
		how.text = SketchSettings.HOW_TO # key names learned during the raid (Codex P2 on #43)
	if is_solo():
		# SS-F3a (Codex P2 on #37): a portal pause (an ad, a hidden tab) keeps the raid frozen even
		# when the player closes the pause menu; it ends only when both have resumed.
		var portal := get_node_or_null("/root/Portal")
		get_tree().paused = value or (portal != null and bool(portal.get("paused_by_portal")))
	_refresh_sound()

func _unhandled_input(event: InputEvent) -> void:
	if Lobby.state != Lobby.State.PLAYING or card.visible:
		return
	var pause_key: bool = event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).physical_keycode == KEY_P
	if event.is_action_pressed("ui_cancel") or pause_key:
		if is_instance_valid(_settings):
			_settings.close() # Esc closes the settings first, then the pause menu
		else:
			set_paused(not pause_panel.visible)
		get_viewport().set_input_as_handled()

func _process(_delta: float) -> void:
	var game: Node3D = entry.game if entry != null and is_instance_valid(entry.game) else null
	var round: SketchRound = game.island_round if game != null else null
	if round == null or Lobby.state != Lobby.State.PLAYING:
		if pause_panel.visible:
			set_paused(false)
		card.visible = false
		return
	var over := round.phase >= SketchRound.Phase.ESCAPED
	# The island HUD's own escape banner would show through the card; the card tells the result.
	if round.hud != null:
		round.hud.visible = not over
	if not over:
		card.visible = false
		return
	if pause_panel.visible:
		set_paused(false)
	card.visible = true
	_fill_card(round)

func _fill_card(round: SketchRound) -> void:
	if round.phase == SketchRound.Phase.ESCAPED:
		var stage_row := SketchStages.row(Lobby.stage)
		var stars := SketchStages.stars(Lobby.stage, round.extracted_count, round.seconds_left, round.full_duration)
		var best_stars := int((Lobby.airship.get("stages", {}) as Dictionary).get(stage_row["id"], 0))
		card_title.text = (tr("Stage %d cleared!") % (Lobby.stage + 1)) if stars > 0 else tr("Escaped, but short of the goal")
		var receipt := Lobby.raid_receipt if Lobby.receipt_round == round.round_id else {}
		var progress := tr("Not saved yet")
		if not receipt.is_empty():
			progress = tr("Saved · Salvage +%d (%d loot + %d star bonus)") % [
				int(receipt["total"]), int(receipt["loot"]), int(receipt["bonus"])]
		var best_time := float(Lobby.airship.get("best_times", {}).get(stage_row["id"], -1.0))
		card_body.text = tr("%s   ·   best %s   (%s)\nBrought home: %s\n%s\nTide left: %s   ·   Best stage time: %s") % [
			SketchStages.star_text(stars), SketchStages.star_text(best_stars),
			SketchStages.star_reason(Lobby.stage, round.extracted_count, round.seconds_left, round.full_duration),
			SketchLang.list(round.extracted_loot), progress, SketchStages.clock(round.seconds_left),
			SketchStages.clock(best_time) if best_time >= 0.0 else "—"]
	else:
		card_title.text = tr("Washed out by the tide")
		card_body.text = tr("The island went under with the treasure.\nDraw the raft earlier next time: a loop on the water by the dock, then step onto it with the treasure.")
	var host := Net.is_server_active()
	card_buttons.visible = host
	card_wait.visible = not host
	next_button.visible = _next_index() >= 0
	_retry_button.visible = true
	if Net.lobby_enabled and Lobby.daily:
		# SS-F8b: the daily raid's score instead of stars; no next stage from here.
		var result := Lobby.daily_result
		card_title.text = tr("Daily raid") + " · " + SketchDaily.label().trim_prefix(tr("Daily · "))
		var line := tr("Washed out: no daily score.") if result.is_empty() else tr("Daily score %d   ·   best today %d   ·   streak %d days") % [int(result["score"]), int(result["best"]), int(result["streak"])]
		if round.phase == SketchRound.Phase.ESCAPED:
			var paid := Lobby.raid_receipt if Lobby.receipt_round == round.round_id else {}
			var saved := tr("Not saved yet") if paid.is_empty() else tr("Saved · Salvage +%d") % int(paid["total"])
			line += "\n" + tr("Brought home: %s") % SketchLang.list(round.extracted_loot) + "\n" + saved
		card_body.text = line
		next_button.visible = false
	if Net.lobby_enabled and Lobby.practice:
		# SS-F7c: the practice cove has no stage result, no stars and saves nothing.
		card_title.text = tr("Practice cove")
		card_body.text = tr("Nothing is saved here. Practise again, or go back to the airship for a real raid.")
		next_button.visible = false
	var paid: bool = Portal.rewarded_paid.has(round.round_id)
	_ad_button.visible = paid or Portal.can_offer_reward(round)
	_ad_button.disabled = paid
	_ad_button.text = (tr("Reward added: +%d salvage") if paid else tr("Watch an ad: +%d salvage")) % Portal.AD_REWARD_SALVAGE

## The next stage if this airship has it open (after the result is recorded), else -1.
func _next_index() -> int:
	var next := Lobby.stage + 1
	if next >= SketchStages.count():
		return -1
	var best: Dictionary = Lobby.airship.get("stages", {})
	return next if SketchStages.is_unlocked(next, best, Lobby.airship.get("upgrades", [])) else -1

func _next_stage() -> void:
	var next := _next_index()
	if next < 0:
		return
	Lobby.return_to_hub()
	Lobby.choose_stage(next)
	if is_solo():
		Lobby.set_ready(true)
		Lobby.start_round()

func _restart() -> void:
	var game: Node3D = entry.game if entry != null and is_instance_valid(entry.game) else null
	if game != null and game.island_round != null:
		game.island_round.restart()
	set_paused(false)

func _open_settings() -> void:
	if is_instance_valid(_settings):
		return
	_settings = SketchSettingsPanel.new()
	_settings.closed.connect(func():
		_settings = null
		(pause_panel.find_child("HowTo", true, false) as Label).text = SketchSettings.HOW_TO # a new language or key
		_set_menu_open(pause_panel.visible))
	add_child(_settings)
	_set_menu_open(true)

## The flag local input reads, plus the HUD pieces that would sit half-covered under the menu
## (the key bar and the lesson pill, group "hidden_by_menu") — hidden while it is open.
func _set_menu_open(value: bool) -> void:
	menu_open = value
	for node in get_tree().get_nodes_in_group("hidden_by_menu"):
		if node is CanvasItem or node is CanvasLayer:
			node.visible = not value

func _raid_again() -> void:
	var game: Node3D = entry.game if entry != null and is_instance_valid(entry.game) else null
	if game != null and game.island_round != null:
		game.island_round.request_replay()

func _toggle_sound() -> void:
	SketchSound.set_muted(not SketchSound.muted())
	_refresh_sound()

func _refresh_sound() -> void:
	if _sound_button != null:
		_sound_button.text = "Sound: off" if SketchSound.muted() else "Sound: on"

func _panel() -> PanelContainer:
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.layout_direction = Control.LAYOUT_DIRECTION_APPLICATION_LOCALE # menus read right to left in Arabic
	add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(460, 0)
	# SS-N10 (owner's negatives #10, Gemini): the same cream card with a navy border as the title menu.
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#FFF7E6")
	style.border_color = Color("#1D2440")
	style.set_border_width_all(4)
	style.set_corner_radius_all(18)
	for side in [SIDE_LEFT, SIDE_RIGHT, SIDE_TOP, SIDE_BOTTOM]:
		style.set_content_margin(side, 18)
	panel.add_theme_stylebox_override("panel", style)
	panel.theme = preload("res://m3/lobby_menu.gd")._card_theme()
	panel.visible = false
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	panel.add_child(column)
	center.add_child(panel)
	return panel

func _heading(parent: Control, text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 26)
	parent.add_child(label)
	return label

func _button(parent: Control, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = 36
	button.pressed.connect(func(): SketchSound.play("click"))
	button.pressed.connect(action)
	parent.add_child(button)
	return button
