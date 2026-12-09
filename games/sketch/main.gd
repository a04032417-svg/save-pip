extends Node3D

var level: CanyonLevel
var chalk: ChalkSystem
var players_root: Node3D
var player_spawner: MultiplayerSpawner
var bees: BeeSwarm
var treasure: TreasureChest
var bot_controller: CompanionBot
var m1_test_runner: Node

func _ready() -> void:
	level = CanyonLevel.new()
	level.name = "CanyonLevel"
	add_child(level)

	chalk = ChalkSystem.new()
	chalk.name = "ChalkSystem"
	add_child(chalk)
	chalk.setup(level)

	players_root = Node3D.new()
	players_root.name = "Players"
	add_child(players_root)

	player_spawner = MultiplayerSpawner.new()
	player_spawner.name = "PlayerSpawner"
	player_spawner.spawn_path = NodePath("../Players")
	player_spawner.spawn_function = _spawn_player_node
	add_child(player_spawner)

	bees = BeeSwarm.new()
	bees.name = "BeeSwarm"
	bees.position = level.bee_spawn
	bees.players_root = players_root
	bees.chalk_ref = chalk
	add_child(bees)

	treasure = TreasureChest.new()
	treasure.name = "TreasureChest"
	treasure.position = level.treasure_spawn
	treasure.players_root = players_root
	treasure.extract_zone = level.extract_zone
	treasure.extracted.connect(_on_treasure_extracted)
	add_child(treasure)

	Net.peer_joined.connect(_on_peer_joined)
	Net.peer_left.connect(_on_peer_left)

	if multiplayer.is_server():
		_spawn_player_entity(1, false)
		if Net.spawn_bot:
			_spawn_player_entity(9001, true)

	if Net.is_test_mode:
		var test_script: GDScript = load("res://tests/m1_test.gd")
		m1_test_runner = test_script.new()
		m1_test_runner.name = "M1TestRunner"
		add_child(m1_test_runner)
		m1_test_runner.start_test(self, Net.test_duration)

func _spawn_player_node(data: Variant) -> Node:
	var dict: Dictionary = data
	var p := PlayerCharacter.new()
	p.peer_id = dict["peer_id"]
	p.is_bot = dict["is_bot"]
	p.name = "Bot_%d" % p.peer_id if p.is_bot else "Player_%d" % p.peer_id
	p.spawn_point = dict["spawn"]
	p.position = dict["spawn"]
	return p

func _spawn_player_entity(peer_id: int, is_bot: bool) -> PlayerCharacter:
	var spawn_pos: Vector3 = level.bot_spawn if is_bot else level.left_ledge_spawn
	var p: PlayerCharacter = player_spawner.spawn({
		"peer_id": peer_id,
		"is_bot": is_bot,
		"spawn": spawn_pos
	}) as PlayerCharacter

	if is_bot:
		var host_player: PlayerCharacter = players_root.get_node_or_null("Player_1") as PlayerCharacter
		bot_controller = CompanionBot.new()
		bot_controller.name = "CompanionBot"
		add_child(bot_controller)
		bot_controller.setup(p, host_player, chalk, level)

	return p

func _on_peer_joined(id: int) -> void:
	if multiplayer.is_server() and id != 1:
		_spawn_player_entity(id, false)

func _on_peer_left(id: int) -> void:
	if multiplayer.is_server():
		var node: Node = players_root.get_node_or_null("Player_%d" % id)
		if node != null:
			node.queue_free()

func _on_treasure_extracted() -> void:
	level.extracted_count += 1
