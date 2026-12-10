extends Node
## Commands for web_save.py, loaded only by the CI-only Web Smoke export.

var entry: Node
var _command: JavaScriptObject

func _ready() -> void:
	# The concurrency fixture reads controls and storage without drawing two 3D scenes at once.
	RenderingServer.render_loop_enabled = false
	while Lobby.local_save_loading:
		await get_tree().process_frame
	_command = JavaScriptBridge.create_callback(func(args: Array):
		_run.call_deferred(String(args[0]), String(args[1]), String(args[2]), int(args[3])))
	JavaScriptBridge.get_interface("window").sketchSaveCommand = _command

func _run(token: String, command: String, id: String, amount: int) -> void:
	var store: SketchSave = entry.airship
	var result: Dictionary
	match command:
		"queue", "settle":
			var award := SketchSave.settlement(amount, {"Sun Coin": 1}, "s1", 1, 45.0)
			var queued := await store.queue_settlement(id, award)
			result = {"queued": queued}
			if queued and command == "settle":
				result.merge(await store.commit_settlement(id))
		"buy":
			result = {"refusal": await store.purchase(id)}
		"profile":
			result = {"pending": await store.refresh(), "receipt": store.receipt(id), "view": store.snapshot()}
		"legacy":
			var legacy := SketchSave.new("user://f2-legacy.json")
			var file := FileAccess.open(legacy.path, FileAccess.WRITE)
			file.store_string(JSON.stringify({"schema": 1, "salvage": amount, "settled_rounds": ["old"]}))
			file.close()
			await legacy.refresh()
			result = {"view": legacy.snapshot(), "settled": legacy.is_settled("old")}
		"card", "card-text":
			if command == "card":
				Lobby.start_solo_raid(0)
				entry.game.island_round.escape_with(PackedStringArray(["Sun Coin"]))
			while not entry._saving.is_empty() or not entry.overlay.card.visible:
				await get_tree().process_frame
			result = {"text": entry.overlay.card_body.text}
	JavaScriptBridge.get_interface("window").sketchSaveReply(token, JSON.stringify(result))
