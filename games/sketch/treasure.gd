class_name TreasureChest
extends Area3D

signal extracted

const CARRY_SCALE := 0.76
const CHEST_MATERIAL := preload("res://m2/chest.gdshader")

@export var sync_position: Vector3 = Vector3(-7.0, 1.0, -1.5)
@export var carrier_path: NodePath = NodePath("")
@export var is_extracted: bool = false

var carry_speed_factor: float = 1.0
## SS-F1b (Codex #51): where the chest lies when the raid starts; it goes back there if its carrier
## falls off the island (it used to ride the carrier back to the starting checkpoint).
var home_position := Vector3.INF
var loot_label: String = ""
var loot_color: Color = Color("#f3bb41")
var players_root: Node3D
var extract_zone: Area3D
var synchronizer: MultiplayerSynchronizer
var mesh_inst: MeshInstance3D
var island_visual: Node3D

func _ready() -> void:
	collision_layer = 4
	collision_mask = 2
	_build_visuals()
	_build_synchronizer()

func _build_visuals() -> void:
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.1, 0.9, 0.8)
	col.shape = box
	add_child(col)

	if not loot_label.is_empty():
		_build_island_chest()
		return

	mesh_inst = MeshInstance3D.new()
	var box_mesh := BoxMesh.new()
	box_mesh.size = Vector3(0.95, 0.75, 0.7)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.95, 0.80, 0.15)
	mat.metallic = 0.6
	mat.roughness = 0.25
	mesh_inst.mesh = box_mesh
	mesh_inst.material_override = mat
	add_child(mesh_inst)

func _build_island_chest() -> void:
	island_visual = Node3D.new()
	add_child(island_visual)
	var ironwood := Color("#8e5234").lerp(loot_color, 0.21)
	var brass := Color("#f5c56e")
	_chest_box(Vector3(1.02, 0.57, 0.70), Vector3(0, -0.035, 0), ironwood)
	for row in 3:
		var wood := ironwood.lerp(loot_color, 0.27 + row * 0.08)
		_chest_box(Vector3(1.04, 0.15, 0.72), Vector3(0, -0.23 + row * 0.17, 0), wood)
	_chest_box(Vector3(1.10, 0.14, 0.79), Vector3(0, 0.29, 0), ironwood.lerp(loot_color, 0.44))
	_chest_box(Vector3(1.03, 0.10, 0.72), Vector3(0, 0.40, 0), ironwood.lerp(loot_color, 0.56))
	for x: float in [-0.36, 0.36]:
		_chest_box(Vector3(0.088, 0.07, 0.76), Vector3(x, 0.458, 0), brass, true)
		for face: float in [-1.0, 1.0]:
			_chest_box(Vector3(0.088, 0.68, 0.038), Vector3(x, 0.015, face * 0.372), brass, true)
			for y: float in [-0.23, 0.08, 0.31]:
				_chest_box(Vector3(0.04, 0.04, 0.036), Vector3(x, y, face * 0.40), brass.lightened(0.25), true)
	for side: float in [-1.0, 1.0]:
		_chest_box(Vector3(0.09, 0.065, 0.31), Vector3(side * 0.55, -0.13, -0.16), brass, true)
	_chest_box(Vector3(0.18, 0.18, 0.07), Vector3(0, 0.22, -0.405), brass, true)
	_chest_box(Vector3(0.035, 0.067, 0.018), Vector3(0, 0.21, -0.448), Color("#322620"))

func _chest_box(size: Vector3, p: Vector3, color: Color, brass: bool = false) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var instance := MeshInstance3D.new()
	var mat := ShaderMaterial.new()
	mat.shader = CHEST_MATERIAL
	mat.set_shader_parameter("pigment", color)
	mat.set_shader_parameter("brass", brass)
	instance.mesh = mesh
	instance.position = p
	instance.material_override = mat
	island_visual.add_child(instance)

func _build_synchronizer() -> void:
	synchronizer = MultiplayerSynchronizer.new()
	synchronizer.name = "TreasureSync"
	var config := SceneReplicationConfig.new()
	config.add_property(NodePath(".:sync_position"))
	config.add_property(NodePath(".:carrier_path"))
	config.add_property(NodePath(".:is_extracted"))
	synchronizer.replication_config = config
	synchronizer.set_multiplayer_authority(1)
	add_child(synchronizer)

func _process(_delta: float) -> void:
	if island_visual == null:
		return
	var carrier := get_node_or_null(carrier_path) as PlayerCharacter if not carrier_path.is_empty() else null
	if carrier == null or carrier.avatar == null:
		island_visual.transform = Transform3D.IDENTITY
		return
	var anchor := carrier.avatar.get("carry_anchor") as Node3D
	if anchor != null:
		island_visual.global_transform = anchor.global_transform.scaled_local(Vector3.ONE * CARRY_SCALE)

func _physics_process(_delta: float) -> void:
	if not Net.is_server_active():
		global_position = global_position.lerp(sync_position, 0.4)
		visible = not is_extracted
		return

	if is_extracted:
		visible = false
		return

	if loot_label.is_empty():
		_handle_interact_requests()

	if not carrier_path.is_empty():
		var carrier: PlayerCharacter = get_node_or_null(carrier_path) as PlayerCharacter
		if carrier != null and carrier.global_position.y < -7.0:
			# Checked first: a carrier stunned while falling must not leave the chest below the map.
			drop()
			if home_position.is_finite():
				global_position = home_position
				sync_position = home_position
		elif carrier == null or carrier.is_stunned:
			drop()
		else:
			global_position = carrier.global_position + Vector3(0.0, 0.65, -0.55)
			sync_position = global_position

	if extract_zone != null and global_position.distance_to(extract_zone.global_position) <= 2.3:
		_complete_extraction()

func _handle_interact_requests() -> void:
	if players_root == null:
		return
	for child in players_root.get_children():
		if child is PlayerCharacter and not child.is_bot:
			var inp: Dictionary = child.override_input if not child.override_input.is_empty() else Net.get_peer_input(child.peer_id)
			if inp.get("interact", false):
				if not child.override_input.is_empty():
					child.override_input["interact"] = false
				if carrier_path == child.get_path():
					drop()
				elif carrier_path.is_empty() and global_position.distance_to(child.global_position) <= 2.4:
					pickup(child)

func pickup(player: PlayerCharacter) -> void:
	if not Net.is_server_active() or is_extracted or not carrier_path.is_empty() or player.is_carrying:
		return
	carrier_path = player.get_path()
	player.is_carrying = true
	player.carry_speed_factor = carry_speed_factor

func drop() -> void:
	if not carrier_path.is_empty():
		var carrier: PlayerCharacter = get_node_or_null(carrier_path) as PlayerCharacter
		if carrier != null:
			carrier.is_carrying = false
			carrier.carry_speed_factor = 1.0
	carrier_path = NodePath("")

func _complete_extraction() -> void:
	drop()
	is_extracted = true
	visible = false
	extracted.emit()

func reset_at(spawn: Vector3) -> void:
	home_position = spawn
	drop()
	is_extracted = false
	global_position = spawn
	sync_position = spawn
	visible = true

func extract_from_raft() -> void:
	if Net.is_server_active() and not is_extracted:
		_complete_extraction()
