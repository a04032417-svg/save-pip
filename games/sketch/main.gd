extends Node3D

var level: CanyonLevel
var chalk: ChalkSystem
var players_root: Node3D
var player_spawner: MultiplayerSpawner
var bees: BeeSwarm
## SS-M5.2 "extra bees" stages: a second swarm guards Painted Cliffs.
var extra_bees: BeeSwarm
const EXTRA_BEE_SPAWN := Vector3(6.5, 2.5, -1.5)
var ram: RollingRam
var treasure: TreasureChest
var bot_controller: CompanionBot
var m1_test_runner: Node
var island_round: SketchRound
var island_bots: Node

func _ready() -> void:
	level = SketchIsland.new() if Net.island_mode else CanyonLevel.new()
	level.name = "CanyonLevel"
	add_child(level)

	chalk = ChalkSystem.new()
	chalk.name = "ChalkSystem"
	add_child(chalk)
	chalk.setup(level)

	players_root = Node3D.new()
	players_root.name = "Players"
	add_child(players_root)
	chalk.players_root = players_root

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
	if Net.lobby_enabled and Lobby.practice:
		# SS-F7c: no monsters in the practice cove; the swarm sleeps far below so code that expects it stays happy.
		bees.process_mode = Node.PROCESS_MODE_DISABLED
		bees.visible = false
		bees.position = Vector3(0, -80, 0)

	if Net.lobby_enabled:
		_build_m3_marsh(Lobby.island)
		_apply_stage_mods()

	if Net.island_mode:
		island_round = SketchRound.new()
		island_round.name = "IslandRound"
		add_child(island_round)
		island_round.setup(self)
		chalk.island_round = island_round
		if not Net.island_test and (not Net.lobby_enabled or SketchIslands.has_monster(Lobby.island, "ram") and not Lobby.practice):
			ram = RollingRam.new()
			ram.name = "RollingRam"
			ram.position = SketchIsland.RAM_SPAWN
			ram.chalk = chalk
			ram.players_root = players_root
			if Net.lobby_enabled and SketchStages.has_mod(Lobby.stage, "fast_ram"):
				ram.tempo = 1.8
			add_child(ram)
	else:
		treasure = TreasureChest.new()
		treasure.name = "TreasureChest"
		treasure.position = level.treasure_spawn
		treasure.home_position = level.treasure_spawn # where it returns if its carrier falls (Codex P2 on #39)
		treasure.players_root = players_root
		treasure.extract_zone = level.extract_zone
		treasure.extracted.connect(_on_treasure_extracted)
		add_child(treasure)

	Net.peer_joined.connect(_on_peer_joined)
	Net.peer_left.connect(_on_peer_left)

	if Net.is_server_active():
		if Net.island_mode:
			if Net.lobby_enabled:
				for id: int in Lobby.seats:
					_spawn_player_entity(id, false)
			elif not Net.island_test:
				_spawn_player_entity(1, false)
			if not (Net.lobby_enabled and Lobby.practice): # the practice cove is yours alone
				_fill_island_bots()
			island_bots = load("res://m2/bots.gd").new()
			island_bots.game = self
			add_child(island_bots)
			if Net.island_test:
				var runner: Node = load("res://tests/m2_test.gd").new()
				runner.game = self
				add_child(runner)
			if not Net.shot_path.is_empty():
				var shots: Node = load("res://tests/m2_shots.gd").new()
				shots.game = self
				add_child(shots)
		else:
			_spawn_player_entity(1, false)
		if Net.spawn_bot and not Net.island_mode:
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
	p.visual_slot = dict.get("slot", 0)
	p.trim = dict.get("trim", "")
	p.name = "Bot_%d" % p.peer_id if p.is_bot else "Player_%d" % p.peer_id
	p.spawn_point = dict["spawn"]
	p.position = dict["spawn"]
	return p

func _spawn_player_entity(peer_id: int, is_bot: bool) -> PlayerCharacter:
	var spawn_pos: Vector3 = level.bot_spawn if is_bot else level.left_ledge_spawn
	var slot := 0
	if Net.island_mode:
		slot = int(Lobby.heroes.get(peer_id, -1)) if Net.lobby_enabled and not is_bot else -1
		if slot < 0:
			slot = _available_visual_slot()
		if is_bot and peer_id == 9002:
			spawn_pos += Vector3(-1.9, 0, 1.0)
	var p: PlayerCharacter = player_spawner.spawn({
		"peer_id": peer_id,
		"is_bot": is_bot,
		"spawn": spawn_pos,
		"slot": slot,
		"trim": Lobby.trims.get(peer_id, "") if Net.lobby_enabled else "",
	}) as PlayerCharacter

	if is_bot and not Net.island_mode:
		var host_player: PlayerCharacter = players_root.get_node_or_null("Player_1") as PlayerCharacter
		bot_controller = CompanionBot.new()
		bot_controller.name = "CompanionBot"
		add_child(bot_controller)
		bot_controller.setup(p, host_player, chalk, level)

	return p

func _on_peer_joined(id: int) -> void:
	if Net.is_server_active() and id != 1:
		if Net.island_mode and players_root.get_child_count() >= 4:
			var bot := players_root.get_node_or_null("Bot_9002")
			if bot == null:
				bot = players_root.get_node_or_null("Bot_9001")
			if bot != null:
				bot.free()
		_spawn_player_entity(id, false)

func _on_peer_left(id: int) -> void:
	if Net.is_server_active():
		var node: Node = players_root.get_node_or_null("Player_%d" % id)
		if node != null:
			if Net.island_mode:
				node.tree_exited.connect(func(): _fill_island_bots.call_deferred(), CONNECT_ONE_SHOT)
			node.queue_free()

func _available_visual_slot() -> int:
	var taken: Array[int] = []
	for player in players_root.get_children():
		taken.append(player.visual_slot)
	if Net.lobby_enabled:
		for hero in Lobby.heroes.values(): # a chosen hero is never handed to a bot or another player
			taken.append(int(hero))
	for i in 4:
		if i not in taken:
			return i
	return 0

func _fill_island_bots() -> void:
	var bot_ids := [9001, 9002, 9003] if Net.lobby_enabled else [9001, 9002]
	for id in bot_ids:
		if players_root.get_child_count() < 4 and not players_root.has_node("Bot_%d" % id):
			_spawn_player_entity(id, true)

func _on_treasure_extracted() -> void:
	level.extracted_count += 1

## SS-M3 additions that exist on every peer: hook anchors past each gap and the lantern-shy bog ghost.
const M3_ANCHORS := [Vector3(5.7, 0.0, -2.6), Vector3(19.7, 0.0, -2.6)]
const M3_GHOST_START := Vector3(-4.0, 1.2, -6.5)
const M3_FROG_START := Vector3(-11.0, 0.3, 6.0)
var ghost: BogGhost
var frog: MarshFrog
var crabs: Array[SnapperCrab] = [] # SS-N9: one per gap on "crabs" stages

func _apply_stage_mods() -> void:
	if SketchStages.has_mod(Lobby.stage, "extra_bees"):
		extra_bees = BeeSwarm.new()
		extra_bees.name = "BeeSwarm2"
		extra_bees.position = EXTRA_BEE_SPAWN
		extra_bees.players_root = players_root
		extra_bees.chalk_ref = chalk
		add_child(extra_bees)
	if SketchStages.has_mod(Lobby.stage, "crabs") and not Lobby.practice:
		# SS-N9: a Snapper Crab in the sea channel of each gap, after the bridges.
		for i in SketchIsland.GAPS.size():
			var crab: SnapperCrab = load("res://m3/snapper_crab.gd").new()
			crab.name = "SnapperCrab%d" % (i + 1)
			crab.setup(SketchIsland.GAPS[i][0], SketchIsland.GAPS[i][1])
			crab.players_root = players_root
			crab.chalk_ref = chalk
			add_child(crab)
			crabs.append(crab)
	if SketchStages.has_mod(Lobby.stage, "night"):
		# Moonlit raid: a deep blue sky and ambient, a dim cool key light; lanterns and chalk carry the scene.
		for node in level.find_children("*", "WorldEnvironment", true, false):
			var env := (node as WorldEnvironment).environment
			var sky := env.sky.sky_material as ProceduralSkyMaterial
			if sky != null:
				sky.sky_top_color = Color("#0c1a3a")
				sky.sky_horizon_color = Color("#2b3f6e")
				sky.ground_horizon_color = Color("#2b3f6e")
				sky.ground_bottom_color = Color("#0d1a33")
			env.ambient_light_color = Color("#5e7bc4")
			env.fog_light_color = Color("#30446e")
			env.tonemap_exposure *= 0.82
		for node in level.find_children("*", "DirectionalLight3D", true, false):
			var light := node as DirectionalLight3D
			light.light_color = Color("#9fb6ff")
			light.light_energy *= 0.45

func reset_m3_monsters() -> void:
	for crab in crabs:
		crab.reset_for_replay()
	if ghost != null:
		ghost.reset_for_replay(M3_GHOST_START)
	if frog != null:
		frog.reset_for_replay(M3_FROG_START)

func _build_m3_marsh(variant: String) -> void:
	for i in M3_ANCHORS.size():
		var anchor: HookAnchor = load("res://m3/hook_anchor.gd").new()
		anchor.name = "HookAnchor%d" % i
		anchor.position = M3_ANCHORS[i]
		level.add_child(anchor)
	if Lobby.practice:
		var cove := SketchPractice.new()
		cove.island = level
		add_child(cove)
		return
	# The map table's island variant decides which marsh monsters are out tonight.
	if SketchIslands.has_monster(variant, "ghost"):
		_add_ghost()
	if SketchIslands.has_monster(variant, "frog"):
		_add_frog()

func _add_ghost() -> void:
	ghost = load("res://m3/bog_ghost.gd").new()
	ghost.name = "BogGhost"
	ghost.position = M3_GHOST_START
	ghost.players_root = players_root
	ghost.chalk_ref = chalk
	add_child(ghost)

func _add_frog() -> void:
	frog = load("res://m3/marsh_frog.gd").new()
	frog.name = "MarshFrog"
	frog.position = M3_FROG_START
	frog.players_root = players_root
	frog.chalk_ref = chalk
	frog.loot_root = self
	add_child(frog)
