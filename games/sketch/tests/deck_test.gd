extends Node
## SS-M4 airship deck: the props mirror the save and the room, and rebuilding leaks nothing.

var failures := 0

func _ready() -> void:
	_run.call_deferred()

func _check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok:
		failures += 1

func _run() -> void:
	var deck := SketchDeck.new()
	add_child(deck)
	await get_tree().process_frame
	_fresh_ship(deck)
	_lived_in_ship(deck)
	_unknown_island(deck)
	await _no_leaks(deck)
	print("[DECK] %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	get_tree().quit(0 if failures == 0 else 1)

func _fresh_ship(deck: SketchDeck) -> void:
	deck.refresh({"salvage": 0, "upgrades": [], "trophies": {}}, {1: true, 7: false}, {}, "sunbreak_cove", 1)
	var s := deck.summary()
	_check(s["built"].is_empty() and s["crates"] == 0 and s["lit_trims"].is_empty(), "a fresh airship shows nothing built, no crates and no lit trims")
	_check(s["crew"] == 2 and deck.get_node("Crew").get_children().filter(func(n): return n.name.begins_with("Crew_")).size() == 2, "one avatar per seat")
	_check(s["unlocked_islands"] == ["sunbreak_cove"], "only the first island is open on the map")
	deck.refresh({}, {1: true, 900: true, 100: false}, {}, "sunbreak_cove", 1)
	var labels := deck.get_node("Crew").get_children().filter(func(n): return n is Label3D).map(func(n): return n.text)
	_check(labels == ["Host (you)\nready", "Player 2\nready", "Player 3\nwaiting"], "deck numbers players in roster order, like the menu: %s" % [labels])

func _lived_in_ship(deck: SketchDeck) -> void:
	var view := {"salvage": 35, "upgrades": ["extra_bridge", "lantern_oil"], "trophies": {"Sun Coin": 3, "River Jade": 2, "Hive Idol": 1}}
	deck.refresh(view, {1: true, 4: true, 9: false}, {4: "sun_trim"}, "ram_ridge", 4)
	var s := deck.summary()
	_check(s["built"] == ["extra_bridge", "lantern_oil"], "built upgrades stand on the bench")
	_check(s["crates"] == 3, "one salvage crate per 10 (35 salvage)")
	_check(s["affordable"].is_empty(), "nothing else is affordable with 35 salvage (hook needs 40, shield needs 50)")
	_check(s["chosen"] == "ram_ridge" and s["unlocked_islands"] == ["sunbreak_cove", "ram_ridge", "lantern_marsh"], "the map shows the chosen island and the unlocked ones")
	_check(s["lit_trims"] == ["sun_trim", "jade_trim"], "earned trims glow on the rack (Sun Coin x1, River Jade x2)")
	_check(s["shelf"] == {"Sun Coin": 3, "River Jade": 2, "Hive Idol": 1}, "the trophy shelf holds what was brought home")
	var crew := deck.get_node("Crew")
	_check(crew.get_child_count() == 6, "3 avatars and 3 name labels")
	view["salvage"] = 40
	deck.refresh(view, {1: true}, {}, "ram_ridge", 1)
	_check(deck.summary()["affordable"] == ["quick_hook"], "the hook becomes affordable at 40 salvage with the plank built")
	view["salvage"] = 5000
	deck.refresh(view, {1: true}, {}, "ram_ridge", 1)
	_check(deck.summary()["crates"] == SketchDeck.MAX_CRATES, "crates are capped so a huge stash cannot fill the deck")
	view["trophies"] = {"Sun Coin": 99}
	deck.refresh(view, {1: true}, {}, "ram_ridge", 1)
	_check(deck.summary()["shelf"]["Sun Coin"] == SketchDeck.MAX_SHELF, "the shelf shows at most %d of one kind" % SketchDeck.MAX_SHELF)

func _unknown_island(deck: SketchDeck) -> void:
	deck.refresh({}, {1: false}, {}, "no_such_island", 1)
	_check(deck.summary()["chosen"] == SketchIslands.DEFAULT, "an unknown island falls back to the default one")

func _no_leaks(deck: SketchDeck) -> void:
	var before := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	var view := {"salvage": 120, "upgrades": ["extra_bridge", "lantern_oil", "quick_hook"], "trophies": {"Sun Coin": 2, "River Jade": 2, "Hive Idol": 3}}
	for i in 40:
		deck.refresh(view, {1: true, 2: i % 2 == 0, 3: false, 4: true}, {2: "jade_trim"}, "lantern_marsh", 1)
	await get_tree().process_frame
	var delta := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) - before
	_check(delta <= 0, "40 rebuilds leave no orphan nodes (delta %d)" % delta)
