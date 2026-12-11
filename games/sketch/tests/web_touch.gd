extends Node
## Browser fixture for the Web Smoke preset. The browser supplies every input gesture.

var entry: Node
var _at_crossing := false

func _process(_delta: float) -> void:
	if JavaScriptBridge.eval("Boolean(window.sketchTouchBlur)", true):
		JavaScriptBridge.eval("window.sketchTouchBlur = false", true)
		Touch.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	elif JavaScriptBridge.eval("Boolean(window.sketchTouchFocus)", true):
		JavaScriptBridge.eval("window.sketchTouchFocus = false", true)
		Touch.notification(NOTIFICATION_APPLICATION_FOCUS_IN)
	var game: Node = entry.game
	var data := {"ready": not Lobby.local_save_loading, "touch": Touch.visible}
	if game == null and entry.menu != null:
		var button: Button = entry.menu._play
		var center := button.get_global_rect().get_center() / get_viewport().get_visible_rect().size
		data["play"] = [center.x, center.y]
	elif game != null:
		var player := game.players_root.get_node_or_null("Player_1") as PlayerCharacter
		var camera := get_viewport().get_camera_3d()
		if player != null and camera != null:
			var viewport_size := get_viewport().get_visible_rect().size
			if not _at_crossing and JavaScriptBridge.eval("Boolean(window.sketchTouchCrossing)", true):
				# Frame a real stage-one crossing consistently after the browser verifies movement and orbit.
				game.bees.process_mode = Node.PROCESS_MODE_DISABLED
				if is_instance_valid(game.ram):
					game.ram.process_mode = Node.PROCESS_MODE_DISABLED
				player.spawn_point = Vector3(-7, 1.0, 0)
				player.global_position = player.spawn_point
				player.rotation.y = -PI * 0.5
				player.spring_arm.rotation.y = 0.36
				player.velocity = Vector3.ZERO
				_at_crossing = true
			var cross := []
			for z in [0.0, 0.7, -0.7, 1.4, -1.4, 2.1, -2.1]:
				var ends := []
				for x in [-3.12, 3.12]:
					var point := Vector3(x, 0, z)
					var p := camera.unproject_position(point) / viewport_size
					if not camera.is_position_behind(point) and player.position.distance_to(point) < ChalkSystem.DRAW_RANGE \
							and p.x >= 0.51 and p.x <= 0.97 and p.y >= 0.16 and p.y <= 0.80:
						ends.append([p.x, p.y])
				if ends.size() == 2:
					cross = ends
					break
			data["cross"] = cross if _at_crossing else []
			data["position"] = [player.position.x, player.position.y, player.position.z]
			data["yaw"] = player.spring_arm.rotation.y
			data["points"] = game.chalk.chalk_stroke.size()
			data["submitted_bridge"] = game.chalk._local_sent.has("bridge")
			data["bridges"] = game.chalk.get_bridges().size()
			data["decoys"] = game.chalk.get_decoys().size()
			data["pings"] = Feel.pings.size()
			data["note"] = game.chalk.last_note
			var stick: Vector2 = Touch._stick_center() / viewport_size
			data["stick"] = [stick.x, stick.y]
			data["stick_captured"] = Touch._stick >= 0
			for i in Touch.ACTIONS.size():
				var center: Vector2 = Touch._button_rect(i).get_center() / viewport_size
				data[String(Touch.ACTIONS[i])] = [center.x, center.y]
	JavaScriptBridge.eval("window.sketchTouchTest = " + JSON.stringify(data), true)
