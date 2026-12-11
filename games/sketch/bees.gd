class_name BeeSwarm
extends Area3D

const CHASE_SPEED: float = 4.4
const CATCH_RADIUS: float = 1.25
const SPAWN_GRACE_SECONDS: float = 3.0

@export var sync_position: Vector3 = Vector3(-12.0, 2.5, -4.0)
@export var target_kind: String = "none" # "player", "decoy", "none"
@export var target_name: String = ""

var players_root: Node3D
var chalk_ref: ChalkSystem
var synchronizer: MultiplayerSynchronizer
var spawn_grace_remaining: float = SPAWN_GRACE_SECONDS
var locked_decoy: ChalkDecoy

func _ready() -> void:
	collision_layer = 0
	collision_mask = 2 | 16
	_build_visuals()
	_build_synchronizer()

func _build_visuals() -> void:
	var col := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = CATCH_RADIUS
	col.shape = sphere
	add_child(col)
	if Net.island_mode:
		_build_island_swarm()
		return

	var mesh_inst := MeshInstance3D.new()
	var sphere_mesh := SphereMesh.new()
	sphere_mesh.radius = 0.85
	sphere_mesh.height = 1.1
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.98, 0.78, 0.08)
	mat.emission_enabled = true
	mat.emission = Color(0.9, 0.65, 0.0)
	mesh_inst.mesh = sphere_mesh
	mesh_inst.material_override = mat
	add_child(mesh_inst)

func _build_island_swarm() -> void:
	var black := StandardMaterial3D.new()
	black.albedo_color = Color("#593952")
	var yellow := StandardMaterial3D.new()
	yellow.albedo_color = Color("#ffbf36")
	var white := StandardMaterial3D.new()
	white.albedo_color = Color("#dcf8ec")
	for i in 5:
		var offset := Vector3(cos(i * TAU / 5.0) * 0.64, sin(i * 1.2) * 0.26, sin(i * TAU / 5.0) * 0.58)
		_bee_piece(offset, Vector3(0.38, 0.25, 0.32), yellow)
		_bee_piece(offset, Vector3(0.15, 0.267, 0.332), black)
		_bee_piece(offset + Vector3(0, 0.17, 0.135), Vector3(0.23, 0.08, 0.24), white)
		_bee_piece(offset + Vector3(0, 0.17, -0.135), Vector3(0.23, 0.08, 0.24), white)

func _bee_piece(p: Vector3, dimensions: Vector3, mat: Material) -> void:
	var instance := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radial_segments = 8
	mesh.rings = 4
	instance.mesh = mesh
	instance.material_override = mat
	instance.position = p
	instance.scale = dimensions
	add_child(instance)

func _build_synchronizer() -> void:
	synchronizer = MultiplayerSynchronizer.new()
	synchronizer.name = "BeeSync"
	var config := SceneReplicationConfig.new()
	config.add_property(NodePath(".:sync_position"))
	config.add_property(NodePath(".:target_kind"))
	config.add_property(NodePath(".:target_name"))
	synchronizer.replication_config = config
	synchronizer.set_multiplayer_authority(1)
	add_child(synchronizer)

func _physics_process(delta: float) -> void:
	if not Net.is_server_active():
		global_position = global_position.lerp(sync_position, 0.35)
		return

	spawn_grace_remaining = maxf(0.0, spawn_grace_remaining - delta)
	var target_node: Node3D = _acquire_target()
	if target_node == null:
		target_kind = "none"
		target_name = ""
		sync_position = global_position
		return

	var goal: Vector3 = target_node.global_position + Vector3(0.0, 0.9, 0.0)
	var to_goal: Vector3 = goal - global_position
	var dist: float = to_goal.length()
	if dist > 0.05:
		global_position += to_goal.normalized() * CHASE_SPEED * SketchRound.pace * delta

	sync_position = global_position

	if dist <= CATCH_RADIUS and target_node is PlayerCharacter:
		var p: PlayerCharacter = target_node as PlayerCharacter
		if chalk_ref != null and chalk_ref.absorb_catch(p.global_position):
			# The shield breaks and knocks the swarm back instead of catching the player.
			var away := global_position - p.global_position
			away.y = 0.0
			global_position = p.global_position + (away.normalized() if away.length() > 0.01 else Vector3.BACK) * 4.0 + Vector3.UP * 0.9
			sync_position = global_position
			return
		p.trigger_bee_catch()

func _acquire_target() -> Node3D:
	if is_instance_valid(locked_decoy) and not locked_decoy.is_queued_for_deletion():
		return locked_decoy

	# Priority 1: Active chalk decoys within attraction radius
	if chalk_ref != null:
		var best_decoy: ChalkDecoy = null
		var best_decoy_dist: float = INF
		for decoy in chalk_ref.get_decoys():
			var d: float = global_position.distance_to(decoy.global_position)
			if d <= decoy.attraction_radius and d < best_decoy_dist:
				best_decoy_dist = d
				best_decoy = decoy
		if best_decoy != null:
			locked_decoy = best_decoy
			target_kind = "decoy"
			target_name = best_decoy.name
			return best_decoy

	if spawn_grace_remaining > 0.0:
		return null

	# Priority 2: Nearest non-stunned player
	if players_root != null:
		var best_player: PlayerCharacter = null
		var best_player_dist: float = INF
		for child in players_root.get_children():
			if child is PlayerCharacter and not child.is_stunned:
				var d: float = global_position.distance_to(child.global_position)
				if d < best_player_dist:
					best_player_dist = d
					best_player = child
		if best_player != null:
			target_kind = "player"
			target_name = best_player.name
			return best_player

	return null

func reset_swarm(spawn: Vector3) -> void:
	global_position = spawn
	sync_position = spawn
	target_kind = "none"
	target_name = ""
	locked_decoy = null
	spawn_grace_remaining = SPAWN_GRACE_SECONDS
