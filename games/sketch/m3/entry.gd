extends Node

const GAME := preload("res://main.tscn")
const MENU := preload("res://m3/lobby_menu.gd")

var game: Node
var menu: Control

func _ready() -> void:
	if not Net.lobby_enabled:
		prepare_round()
		return
	Lobby.changed.connect(func(): _update_lobby.call_deferred())
	Lobby.prepare_round.connect(prepare_round)
	if DisplayServer.get_name() != "headless":
		menu = MENU.new()
		add_child(menu)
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

func _update_lobby() -> void:
	if Lobby.state == Lobby.State.OFFLINE and is_instance_valid(game):
		remove_child(game)
		game.queue_free()
		game = null
	if menu != null:
		menu.visible = Lobby.state != Lobby.State.PLAYING

func _unhandled_input(event: InputEvent) -> void:
	if Net.lobby_enabled and Lobby.state == Lobby.State.PLAYING and event.is_action_pressed("ui_cancel"):
		Lobby.leave()
		get_viewport().set_input_as_handled()
