extends Node
## Renders the airship deck with a lived-in save for the visual gate:
## godot --path games/sketch res://tests/deck_shots.tscn -- <output dir>

func _ready() -> void:
	_capture.call_deferred()

func _capture() -> void:
	var args := OS.get_cmdline_user_args()
	var dir: String = args[0] if args.size() > 0 else "user://deck-shots"
	DirAccess.make_dir_recursive_absolute(dir)
	var deck := SketchDeck.new()
	add_child(deck)
	var states := {
		"deck-fresh": [{"salvage": 0, "upgrades": [], "trophies": {}}, {1: true, 2: false}, {}, "sunbreak_cove"],
		"deck-progress": [{"salvage": 35, "upgrades": ["extra_bridge", "lantern_oil"], "trophies": {"Sun Coin": 3, "River Jade": 2, "Hive Idol": 1}},
			{1: true, 2: true, 3: false, 4: false}, {1: "sun_trim", 3: "jade_trim"}, "ram_ridge"],
	}
	Lobby.set_process(false) # a faked airship has no host; keep the lobby from timing it out
	var menu: Control = load("res://m3/lobby_menu.gd").new()
	add_child(menu)
	for shot: String in states:
		var s: Array = states[shot]
		deck.refresh(s[0], s[1], s[2], s[3], 1)
		# The real menu over the deck, as a player sees the airship between raids.
		Lobby.state = Lobby.State.HUB
		Lobby.airship = s[0]
		Lobby.seats = s[1]
		Lobby.trims = s[2]
		Lobby.island = s[3]
		Lobby.message = "Loot saved to the airship."
		Lobby.changed.emit()
		for i in 8:
			await get_tree().process_frame
		var image := get_viewport().get_texture().get_image()
		image.save_png(dir.path_join(shot + ".png"))
		print("[DECK_SHOT] ", shot, " ", deck.summary())
	get_tree().quit(0)
