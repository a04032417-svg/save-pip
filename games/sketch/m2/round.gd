class_name SketchRound
extends Node3D

enum Phase { SCAVENGE, BOARDING, ESCAPED, FLOODED }

const TIDE_SECONDS := 360.0
const TEST_TIDE_SECONDS := 45.0
const DEPARTURE_SECONDS := 5.0
const CREW_WAIT_SECONDS := 15.0
const LOOT := ["Sun Coin", "River Jade", "Hive Idol"]
const LOOT_COLORS := [Color("#ffb932"), Color("#1bbeaa"), Color("#a47be0")]
const WEIGHTS := [1.0, 0.89, 0.75]
const RAFT_SIZE := Vector2(4.1, 3.4)

@export var phase: int = Phase.SCAVENGE
@export var seconds_left: float = TIDE_SECONDS
## SS-F7b (owner #44): with 40% of the tide left the tide surges: monsters move and recover 25% faster
## (host-side; no new loot, the economy is untouched). Replicated so every player sees the banner.
@export var surge := false
const SURGE_SHARE := 0.4
const SURGE_PACE := 1.25
## The pace monsters run at right now (1.0, or SURGE_PACE during a surge). One raid per process.
static var pace := 1.0
@export var boarding_left: float = 0.0
## SS-F1: crew members still carrying treasure on the island, and how long the raft has waited for them.
@export var waiting_for: int = 0
@export var crew_wait: float = 0.0
@export var elapsed: float = 0.0
@export var raft_drawn: bool = false
@export var extracted_count: int = 0
@export var extracted_loot: String = ""
## Host-only identity of this raid; settlement is keyed by it so loot is credited once (SS-M4).
var round_id := ""

signal extracted(round_id: String, loot: PackedStringArray)

var island: SketchIsland
var game: Node3D
var chests: Array[TreasureChest] = []
var raft: StaticBody3D
var raft_collider: CollisionShape3D
var full_duration: float = TIDE_SECONDS
var hud: CanvasLayer

func setup(p_game: Node3D) -> void:
	game = p_game
	island = game.level
	full_duration = TEST_TIDE_SECONDS if Net.island_test else TIDE_SECONDS
	if Net.lobby_enabled and not Net.island_test:
		full_duration = float(SketchStages.row(Lobby.stage)["tide"])
	seconds_left = full_duration
	round_id = SketchSave.new_round_id()
	for i in LOOT.size():
		var chest := TreasureChest.new()
		chest.name = "Loot%d" % i
		chest.position = chest_positions()[i]
		chest.sync_position = chest.position
		chest.home_position = chest.position
		chest.players_root = game.players_root
		chest.loot_label = LOOT[i]
		chest.loot_color = LOOT_COLORS[i]
		chest.carry_speed_factor = WEIGHTS[i]
		chests.append(chest)
		add_child(chest)
	_build_raft()
	_build_synchronizer()
	if DisplayServer.get_name() != "headless":
		hud = preload("res://m2/hud.gd").new()
		hud.round = self
		add_child(hud)

func _build_synchronizer() -> void:
	var sync := MultiplayerSynchronizer.new()
	sync.name = "RoundSync"
	var config := SceneReplicationConfig.new()
	for field in ["surge", "phase", "seconds_left", "boarding_left", "elapsed", "raft_drawn", "extracted_count", "extracted_loot",
			"waiting_for", "crew_wait"]:
		config.add_property(NodePath(".:" + field))
	sync.replication_config = config
	add_child(sync)

func _build_raft() -> void:
	raft = StaticBody3D.new()
	raft.name = "ChalkRaft"
	raft.position = SketchIsland.RAFT_CENTER
	raft.collision_layer = 8
	raft.collision_mask = 0
	add_child(raft)
	raft_collider = CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(RAFT_SIZE.x, 0.6, RAFT_SIZE.y)
	raft_collider.shape = shape
	raft_collider.disabled = true
	raft.add_child(raft_collider)
	for i in 9:
		_raft_piece(Vector3(-1.82 + i * 0.455, 0.18, 0), Vector3(0.43, 0.24, 3.39),
			Color("#ffdc8a") if i % 2 else Color("#fff1b4"))
	for z: float in [-1.37, 1.37]:
		_raft_piece(Vector3(0, -0.48, z), Vector3(4.08, 0.83, 0.48), Color("#64d6c4"))
	for x: float in [-1.68, 1.68]:
		_raft_piece(Vector3(x, 0.34, 0), Vector3(0.14, 0.11, 3.39), Color("#fff9e2"))
	raft.visible = false

func _raft_piece(local: Vector3, size: Vector3, color: Color) -> void:
	var instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	instance.mesh = mesh
	instance.material_override = island.material(color)
	instance.position = local
	raft.add_child(instance)

func _physics_process(delta: float) -> void:
	var high_tide := 1.0 - smoothstep(0.0, full_duration * 0.25, seconds_left)
	island.ocean.position.y = lerpf(-1.22, 0.36, high_tide)
	if raft.visible != raft_drawn:
		raft.visible = raft_drawn
		raft_collider.set_deferred("disabled", not raft_drawn)
	if not Net.is_server_active() or phase >= Phase.ESCAPED:
		if Net.is_server_active():
			SketchRound.pace = 1.0
		return
	if not (Net.lobby_enabled and Lobby.practice): # SS-F7c: the practice cove has no tide
		elapsed += delta
	seconds_left = maxf(0.0, full_duration - elapsed)
	surge = seconds_left <= full_duration * SURGE_SHARE
	SketchRound.pace = SURGE_PACE if surge else 1.0
	if seconds_left <= 0.0:
		phase = Phase.FLOODED
		return

	var cargo := _boarded_cargo()
	waiting_for = _carriers_ashore() if raft_drawn else 0
	if cargo.is_empty() or not _crew_aboard():
		phase = Phase.SCAVENGE
		boarding_left = 0.0
		crew_wait = 0.0
	elif waiting_for > 0 and crew_wait < CREW_WAIT_SECONDS and seconds_left > DEPARTURE_SECONDS + 2.0:
		# (never so long that the tide would flood the raft before it sails — Codex on #36)
		# Hold the departure while teammates still bring treasure (bounded, so a stuck bot cannot
		# keep the raft in port until the tide floods it).
		crew_wait += delta
		phase = Phase.SCAVENGE
		boarding_left = 0.0
	elif phase == Phase.SCAVENGE:
		phase = Phase.BOARDING
		boarding_left = DEPARTURE_SECONDS
	else:
		boarding_left = maxf(0.0, boarding_left - delta)
		if boarding_left <= 0.0:
			var names := PackedStringArray()
			for chest in cargo:
				names.append(chest.loot_label)
				chest.extract_from_raft()
			escape_with(names)

func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("interact") or not Net.peer_active() or SketchRaidOverlay.menu_open:
		return
	if Net.is_server_active():
		_interact_for_peer(1)
	else:
		_submit_interact.rpc_id(1)

@rpc("any_peer", "reliable")
func _submit_interact() -> void:
	if Net.is_server_active():
		_interact_for_peer(multiplayer.get_remote_sender_id())

func _interact_for_peer(peer: int) -> void:
	var player := game.players_root.get_node_or_null("Player_%d" % peer) as PlayerCharacter
	if player != null:
		interact(player)

func interact(player: PlayerCharacter) -> void:
	if player.is_stunned or phase >= Phase.ESCAPED:
		return
	var closest: TreasureChest
	var best := 2.25
	for chest in chests:
		if chest.carrier_path == player.get_path():
			chest.drop()
			# SS-F1 (Codex #9): set down while standing on the raft, the chest lands on the deck (it used
			# to drop 0.55 m toward world -Z and could miss the cargo area from the raft's edge).
			if raft_drawn and _on_raft(player.global_position, 0.65, 1.65):
				var offset := chest.global_position - raft.global_position
				chest.global_position = raft.global_position + Vector3(clampf(offset.x, -1.6, 1.6), 0.55,
					clampf(offset.z, -1.2, 1.2))
				chest.sync_position = chest.global_position
			return
		if not chest.is_extracted and chest.carrier_path.is_empty():
			var dist := chest.global_position.distance_to(player.global_position)
			if dist < best:
				best = dist
				closest = chest
	if closest != null:
		closest.pickup(player)

## SS-M5.2 (Codex P1 on #32): treasure set down on the raft (E) stays aboard as cargo, so one player can
## ferry several chests before sailing; the raft only leaves while someone is aboard.
func _on_raft(point: Vector3, low: float, high: float) -> bool:
	var offset := point - raft.global_position
	return absf(offset.x) < 1.93 and absf(offset.z) < 1.55 and offset.y > low and offset.y < high

## SS-F1 (Codex #15): the raft does not sail while a crew member who is not stunned still carries
## treasure on the island; one player can no longer end the raid for teammates bringing loot.
## (The tide still ends the raid, and dropping the chest with E releases the raft.)
func _carriers_ashore() -> int:
	var count := 0
	for chest in chests:
		if chest.carrier_path.is_empty() or chest.is_extracted:
			continue
		var carrier := get_node_or_null(chest.carrier_path) as PlayerCharacter
		if carrier != null and not carrier.is_stunned and not _on_raft(carrier.global_position, 0.65, 1.65):
			count += 1
	return count

func _crew_aboard() -> bool:
	# A player aboard, or anyone (a bot too) standing aboard with treasure in hand as before.
	for node in game.players_root.get_children():
		var player := node as PlayerCharacter
		if player != null and not player.is_stunned and (not player.is_bot or player.is_carrying) \
				and _on_raft(player.global_position, 0.65, 1.65):
			return true
	return false

func _boarded_cargo() -> Array[TreasureChest]:
	var cargo: Array[TreasureChest] = []
	if raft_drawn:
		for chest in chests:
			if chest.carrier_path.is_empty():
				if not chest.is_extracted and _on_raft(chest.global_position, 0.0, 2.6):
					cargo.append(chest) # stowed on the raft
				continue
			var carrier := get_node_or_null(chest.carrier_path) as PlayerCharacter
			if carrier == null or carrier.is_stunned:
				continue
			var offset := carrier.global_position - raft.global_position
			if absf(offset.x) < 1.93 and absf(offset.z) < 1.55 and absf(offset.y - 1.15) < 0.5:
				cargo.append(chest)
	return cargo

func request_raft(points: PackedVector3Array) -> void:
	if Net.is_server_active():
		try_draw_raft(points)
	elif Net.peer_active():
		_submit_raft.rpc_id(1, points)

@rpc("any_peer", "reliable")
func _submit_raft(points: PackedVector3Array) -> void:
	if Net.is_server_active():
		var player := game.players_root.get_node_or_null("Player_%d" % multiplayer.get_remote_sender_id()) as PlayerCharacter
		if player != null and player.global_position.distance_to(SketchIsland.DOCK_CENTER) <= 8.0:
			try_draw_raft(points)

func try_draw_raft(points: PackedVector3Array) -> bool:
	if raft_drawn or phase != Phase.SCAVENGE or points.size() < 7 or points.size() > ChalkSystem.MAX_RAFT_POINTS:
		return false
	if points[0].distance_to(points[-1]) > 0.95:
		return false
	var polygon := PackedVector2Array()
	var signed_twice_area := 0.0
	for point in points:
		var offset := point - SketchIsland.RAFT_CENTER
		if not point.is_finite() or absf(offset.x) > 3.1 or absf(offset.z) > 2.6 or absf(point.y + 1.1) > 0.2:
			return false
		polygon.append(Vector2(offset.x, offset.z))
	for i in polygon.size():
		signed_twice_area += polygon[i].cross(polygon[(i + 1) % polygon.size()])
	if absf(signed_twice_area) < 5.0 or not Geometry2D.is_point_in_polygon(Vector2.ZERO, polygon):
		return false
	raft_drawn = true
	return true

## Host: the raft left with this loot. Settlement listens to `extracted`.
func escape_with(names: PackedStringArray) -> void:
	if not Net.is_server_active() or phase >= Phase.ESCAPED:
		return
	extracted_count = names.size()
	extracted_loot = ", ".join(names)
	phase = Phase.ESCAPED
	extracted.emit(round_id, names)

## SS-M5.2: the stage decides where the three chests lie (outside rooms: the original layout).
static func chest_positions() -> Array:
	return SketchStages.chests(Lobby.stage) if Net.lobby_enabled else SketchIsland.CHEST_POSITIONS

## SS-F4b (owner #40): the host restarts the stage mid-raid from the pause menu (a new round id, so
## nothing from the abandoned attempt can ever be settled).
func restart() -> void:
	if Net.is_server_active() and phase < Phase.ESCAPED:
		_reset_round()

func request_replay() -> void:
	if Net.is_server_active() and phase >= Phase.ESCAPED:
		_reset_round()

func _exit_tree() -> void:
	SketchRound.pace = 1.0

func _reset_round() -> void:
	for who in game.players_root.get_children():
		if who is PlayerCharacter:
			(who as PlayerCharacter).steady_used = false # SS-F8a: a new raid, a fresh "Steady"
	for i in chests.size():
		chests[i].reset_at(chest_positions()[i])
	for bridge in game.chalk.get_bridges():
		bridge.queue_free()
	for decoy in game.chalk.get_decoys():
		decoy.queue_free()
	for shield in game.chalk.get_shields():
		shield.queue_free()
	for ramp in game.chalk.get_ramps():
		ramp.queue_free()
	for gadget in game.chalk.get_ground_gadgets():
		gadget.queue_free()
	for lantern in game.chalk.get_lanterns():
		lantern.queue_free()
	game.chalk.cooldowns.clear()
	island.gap_nav_link.enabled = false
	for child in game.players_root.get_children():
		var player := child as PlayerCharacter
		player.respawn_at_checkpoint()
	game.bees.reset_swarm(island.bee_spawn)
	if game.extra_bees != null:
		game.extra_bees.reset_swarm(game.EXTRA_BEE_SPAWN)
	if game.ram != null:
		game.ram.reset_ram(SketchIsland.RAM_SPAWN)
	game.reset_m3_monsters()
	raft_drawn = false
	extracted_count = 0
	extracted_loot = ""
	boarding_left = 0.0
	waiting_for = 0
	crew_wait = 0.0
	elapsed = 0.0
	seconds_left = full_duration
	phase = Phase.SCAVENGE
	round_id = SketchSave.new_round_id() # a replay is a new raid
