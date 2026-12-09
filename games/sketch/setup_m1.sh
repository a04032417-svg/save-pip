#!/usr/bin/env bash
set -euo pipefail

mkdir -p games/sketch/tests .github/workflows

cat > games/sketch/project.godot <<'EOF'
; Engine configuration file.
; It's best edited using the editor UI and not directly,
; since the parameters that go here are not all obvious.
;
; Format:
;   [section] ; section goes between []
;   param=value ; assign values to parameters

config_version=5

[application]

config/name="Sketch & Scavenge"
run/main_scene="res://main.tscn"
config/features=PackedStringArray("4.7", "Forward Plus")

[autoload]

Net="*res://net.gd"

[input]

move_forward={
"deadzone": 0.5,
"events": [Object(InputEventKey,"resource_local_to_scene":false,"resource_name":"","device":-1,"window_id":0,"alt_pressed":false,"shift_pressed":false,"ctrl_pressed":false,"meta_pressed":false,"pressed":false,"keycode":0,"physical_keycode":87,"key_label":0,"unicode":119,"location":0,"echo":false,"script":null)
]
}
move_back={
"deadzone": 0.5,
"events": [Object(InputEventKey,"resource_local_to_scene":false,"resource_name":"","device":-1,"window_id":0,"alt_pressed":false,"shift_pressed":false,"ctrl_pressed":false,"meta_pressed":false,"pressed":false,"keycode":0,"physical_keycode":83,"key_label":0,"unicode":115,"location":0,"echo":false,"script":null)
]
}
move_left={
"deadzone": 0.5,
"events": [Object(InputEventKey,"resource_local_to_scene":false,"resource_name":"","device":-1,"window_id":0,"alt_pressed":false,"shift_pressed":false,"ctrl_pressed":false,"meta_pressed":false,"pressed":false,"keycode":0,"physical_keycode":65,"key_label":0,"unicode":97,"location":0,"echo":false,"script":null)
]
}
move_right={
"deadzone": 0.5,
"events": [Object(InputEventKey,"resource_local_to_scene":false,"resource_name":"","device":-1,"window_id":0,"alt_pressed":false,"shift_pressed":false,"ctrl_pressed":false,"meta_pressed":false,"pressed":false,"keycode":0,"physical_keycode":68,"key_label":0,"unicode":100,"location":0,"echo":false,"script":null)
]
}
jump={
"deadzone": 0.5,
"events": [Object(InputEventKey,"resource_local_to_scene":false,"resource_name":"","device":-1,"window_id":0,"alt_pressed":false,"shift_pressed":false,"ctrl_pressed":false,"meta_pressed":false,"pressed":false,"keycode":0,"physical_keycode":32,"key_label":0,"unicode":32,"location":0,"echo":false,"script":null)
]
}
draw_bridge={
"deadzone": 0.5,
"events": [Object(InputEventMouseButton,"resource_local_to_scene":false,"resource_name":"","device":-1,"window_id":0,"alt_pressed":false,"shift_pressed":false,"ctrl_pressed":false,"meta_pressed":false,"button_mask":0,"position":Vector2(0, 0),"global_position":Vector2(0, 0),"factor":1.0,"button_index":1,"canceled":false,"pressed":false,"double_click":false,"script":null)
]
}
deploy_decoy={
"deadzone": 0.5,
"events": [Object(InputEventMouseButton,"resource_local_to_scene":false,"resource_name":"","device":-1,"window_id":0,"alt_pressed":false,"shift_pressed":false,"ctrl_pressed":false,"meta_pressed":false,"button_mask":0,"position":Vector2(0, 0),"global_position":Vector2(0, 0),"factor":1.0,"button_index":2,"canceled":false,"pressed":false,"double_click":false,"script":null)
]
}
interact={
"deadzone": 0.5,
"events": [Object(InputEventKey,"resource_local_to_scene":false,"resource_name":"","device":-1,"window_id":0,"alt_pressed":false,"shift_pressed":false,"ctrl_pressed":false,"meta_pressed":false,"pressed":false,"keycode":0,"physical_keycode":69,"key_label":0,"unicode":101,"location":0,"echo":false,"script":null)
]
}

[physics]

common/physics_ticks_per_second=60
EOF

cat > games/sketch/main.tscn <<'EOF'
[gd_scene load_steps=2 format=3]

[ext_resource type="Script" path="res://main.gd" id="1_main"]

[node name="Main" type="Node3D"]
script = ExtResource("1_main")
EOF

cat > games/sketch/net.gd <<'EOF'
extends Node

signal peer_joined(id: int)
signal peer_left(id: int)
signal connected_ok
signal connection_failed

const DEFAULT_PORT: int = 24567
const MAX_CLIENTS: int = 4

enum TransportType { ENET, STEAM_STUB }

var active_transport: TransportType = TransportType.ENET
var is_host: bool = false
var spawn_bot: bool = false
var test_duration: float = 0.0
var is_test_mode: bool = false

# Client input buffer stored on host: peer_id -> Dictionary
var client_inputs: Dictionary = {}

func _ready() -> void:
	_parse_args()
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)

func _parse_args() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var wants_host: bool = false
	var wants_join: bool = false
	var i: int = 0
	while i < args.size():
		match args[i]:
			"--host":
				wants_host = true
			"--join":
				wants_join = true
			"--bot":
				spawn_bot = true
			"--test":
				is_test_mode = true
				if i + 1 < args.size() and args[i + 1].is_valid_float():
					test_duration = float(args[i + 1])
					i += 1
				else:
					test_duration = 30.0
		i += 1

	if wants_join:
		start_client("127.0.0.1", DEFAULT_PORT)
	elif wants_host:
		start_host(DEFAULT_PORT)
	else:
		# Default interactive fallback: host solo with bot
		spawn_bot = true
		start_host(DEFAULT_PORT)

func create_transport_peer(host_mode: bool, address: String = "127.0.0.1", port: int = DEFAULT_PORT) -> MultiplayerPeer:
	match active_transport:
		TransportType.ENET:
			var peer := ENetMultiplayerPeer.new()
			var err: Error = peer.create_server(port, MAX_CLIENTS) if host_mode else peer.create_client(address, port)
			if err != OK:
				push_error("ENet transport failed: %s" % error_string(err))
				return null
			return peer
		TransportType.STEAM_STUB:
			push_warning("SteamMultiplayerPeer not loaded in M1; falling back to ENet.")
			active_transport = TransportType.ENET
			return create_transport_peer(host_mode, address, port)
	return null

func start_host(port: int = DEFAULT_PORT) -> void:
	var peer: MultiplayerPeer = create_transport_peer(true, "", port)
	if peer == null:
		return
	multiplayer.multiplayer_peer = peer
	is_host = true
	client_inputs[1] = _default_input()

func start_client(address: String = "127.0.0.1", port: int = DEFAULT_PORT) -> void:
	var peer: MultiplayerPeer = create_transport_peer(false, address, port)
	if peer == null:
		return
	multiplayer.multiplayer_peer = peer
	is_host = false

func _default_input() -> Dictionary:
	return {
		"move": Vector2.ZERO,
		"jump": false,
		"interact": false,
		"yaw": 0.0
	}

func send_input_state(move_vec: Vector2, jump_pressed: bool, interact_pressed: bool, cam_yaw: float) -> void:
	var payload: Dictionary = {
		"move": move_vec,
		"jump": jump_pressed,
		"interact": interact_pressed,
		"yaw": cam_yaw
	}
	if multiplayer.is_server():
		client_inputs[1] = payload
	elif multiplayer.has_multiplayer_peer() and multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		_rpc_submit_input.rpc_id(1, payload)

@rpc("any_peer", "unreliable_ordered")
func _rpc_submit_input(payload: Dictionary) -> void:
	if not multiplayer.is_server():
		return
	var sender: int = multiplayer.get_remote_sender_id()
	client_inputs[sender] = payload

func get_peer_input(peer_id: int) -> Dictionary:
	if client_inputs.has(peer_id):
		return client_inputs[peer_id]
	return _default_input()

func _on_peer_connected(id: int) -> void:
	if multiplayer.is_server():
		client_inputs[id] = _default_input()
	peer_joined.emit(id)

func _on_peer_disconnected(id: int) -> void:
	client_inputs.erase(id)
	peer_left.emit(id)

func _on_connected_to_server() -> void:
	connected_ok.emit()

func _on_connection_failed() -> void:
	connection_failed.emit()
EOF

cat > games/sketch/level.gd <<'EOF'
class_name CanyonLevel
extends Node3D

var nav_region: NavigationRegion3D
var gap_nav_link: NavigationLink3D
var extract_zone: Area3D
var left_ledge_spawn: Vector3 = Vector3(-9.0, 1.2, 0.0)
var bot_spawn: Vector3 = Vector3(-10.5, 1.2, 2.0)
var treasure_spawn: Vector3 = Vector3(-7.0, 1.0, -1.5)
var bee_spawn: Vector3 = Vector3(-12.0, 2.5, -4.0)
var extract_pos: Vector3 = Vector3(11.0, 1.0, 0.0)
var gap_start: Vector3 = Vector3(-2.5, 0.0, 0.0)
var gap_end: Vector3 = Vector3(2.5, 0.0, 0.0)

var extracted_count: int = 0

func _ready() -> void:
	_build_environment()
	_build_canyon_geometry()
	_build_navigation()
	_build_extract_zone()

func _build_environment() -> void:
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-48.0, 32.0, 0.0)
	sun.light_energy = 1.2
	add_child(sun)

	var world_env := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.55, 0.78, 0.95)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.45, 0.48, 0.55)
	world_env.environment = env
	add_child(world_env)

func _build_canyon_geometry() -> void:
	var rock_mat := StandardMaterial3D.new()
	rock_mat.albedo_color = Color(0.82, 0.52, 0.34)
	rock_mat.roughness = 0.85

	var abyss_mat := StandardMaterial3D.new()
	abyss_mat.albedo_color = Color(0.16, 0.14, 0.20)

	# West plateau: X from -17.5 to -2.5 (width 15, depth 16, height 4)
	_create_platform("WestPlateau", Vector3(-10.0, -2.0, 0.0), Vector3(15.0, 4.0, 16.0), rock_mat)

	# East plateau: X from 2.5 to 17.5 (gap is 5m wide: X in [-2.5, 2.5])
	_create_platform("EastPlateau", Vector3(10.0, -2.0, 0.0), Vector3(15.0, 4.0, 16.0), rock_mat)

	# Canyon floor far below
	_create_platform("CanyonFloor", Vector3(0.0, -12.0, 0.0), Vector3(45.0, 2.0, 30.0), abyss_mat)

func _create_platform(node_name: String, pos: Vector3, size: Vector3, mat: Material) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = pos
	body.collision_layer = 1
	body.collision_mask = 0

	var mesh_inst := MeshInstance3D.new()
	var box_mesh := BoxMesh.new()
	box_mesh.size = size
	mesh_inst.mesh = box_mesh
	mesh_inst.material_override = mat
	body.add_child(mesh_inst)

	var col := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = size
	col.shape = box_shape
	body.add_child(col)

	add_child(body)
	return body

func _build_navigation() -> void:
	nav_region = NavigationRegion3D.new()
	nav_region.name = "NavRegion"

	var nav_mesh := NavigationMesh.new()
	nav_mesh.agent_radius = 0.45
	nav_mesh.agent_height = 1.8

	# Deterministic manual polygon baking for the two plateaus
	var verts := PackedVector3Array([
		# West plateau top (y = 0)
		Vector3(-17.5, 0.0, -8.0),
		Vector3(-2.5, 0.0, -8.0),
		Vector3(-2.5, 0.0, 8.0),
		Vector3(-17.5, 0.0, 8.0),
		# East plateau top (y = 0)
		Vector3(2.5, 0.0, -8.0),
		Vector3(17.5, 0.0, -8.0),
		Vector3(17.5, 0.0, 8.0),
		Vector3(2.5, 0.0, 8.0)
	])
	nav_mesh.vertices = verts
	nav_mesh.add_polygon(PackedInt32Array([0, 1, 2, 3]))
	nav_mesh.add_polygon(PackedInt32Array([4, 5, 6, 7]))
	nav_region.navigation_mesh = nav_mesh
	add_child(nav_region)

	gap_nav_link = NavigationLink3D.new()
	gap_nav_link.name = "GapNavLink"
	gap_nav_link.start_position = Vector3(-2.6, 0.0, 0.0)
	gap_nav_link.end_position = Vector3(2.6, 0.0, 0.0)
	gap_nav_link.bidirectional = true
	gap_nav_link.enabled = false
	add_child(gap_nav_link)

func set_gap_bridge_active(active: bool, start_pos: Vector3 = Vector3(-2.6, 0.0, 0.0), end_pos: Vector3 = Vector3(2.6, 0.0, 0.0)) -> void:
	if gap_nav_link != null:
		gap_nav_link.start_position = start_pos
		gap_nav_link.end_position = end_pos
		gap_nav_link.enabled = active

func _build_extract_zone() -> void:
	extract_zone = Area3D.new()
	extract_zone.name = "ExtractZone"
	extract_zone.position = extract_pos
	extract_zone.collision_layer = 0
	extract_zone.collision_mask = 2 | 4

	var col := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 2.2
	cyl.height = 2.0
	col.shape = cyl
	extract_zone.add_child(col)

	var ring := MeshInstance3D.new()
	var cyl_mesh := CylinderMesh.new()
	cyl_mesh.top_radius = 2.2
	cyl_mesh.bottom_radius = 2.2
	cyl_mesh.height = 0.08
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.2, 0.95, 0.45, 0.85)
	mat.emission_enabled = true
	mat.emission = Color(0.2, 0.9, 0.4)
	ring.mesh = cyl_mesh
	ring.material_override = mat
	ring.position.y = -0.95
	extract_zone.add_child(ring)

	add_child(extract_zone)
EOF

cat > games/sketch/player.gd <<'EOF'
class_name PlayerCharacter
extends CharacterBody3D

const BASE_SPEED: float = 6.5
const CARRY_SLOWDOWN: float = 0.65 # 35% slower when carrying treasure
const JUMP_VELOCITY: float = 6.8
const GRAVITY: float = 18.0
const COYOTE_TIME: float = 0.12
const JUMP_BUFFER_TIME: float = 0.14

@export var peer_id: int = 1
@export var is_bot: bool = false
@export var sync_position: Vector3 = Vector3.ZERO
@export var sync_yaw: float = 0.0
@export var anim_state: String = "idle"
@export var is_carrying: bool = false
@export var is_stunned: bool = false

var coyote_timer: float = 0.0
var jump_buffer_timer: float = 0.0
var spawn_point: Vector3 = Vector3(-9.0, 1.2, 0.0)

var spring_arm: SpringArm3D
var camera: Camera3D
var body_mesh: MeshInstance3D
var hands_mesh: MeshInstance3D
var body_mat: StandardMaterial3D
var synchronizer: MultiplayerSynchronizer

# External override for bot or scripted test steering
var override_input: Dictionary = {}

func _ready() -> void:
	collision_layer = 2
	collision_mask = 1 | 8 # World + Bridges
	_build_visuals()
	_build_synchronizer()
	if not is_bot and peer_id == multiplayer.get_unique_id():
		_build_camera()

func _build_visuals() -> void:
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.7
	col.shape = cap
	add_child(col)

	body_mesh = MeshInstance3D.new()
	var cap_mesh := CapsuleMesh.new()
	cap_mesh.radius = 0.4
	cap_mesh.height = 1.7
	body_mat = StandardMaterial3D.new()
	if is_bot:
		body_mat.albedo_color = Color(0.25, 0.72, 0.92)
	elif peer_id == 1:
		body_mat.albedo_color = Color(0.95, 0.65, 0.20)
	else:
		body_mat.albedo_color = Color(0.45, 0.88, 0.35)
	body_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	body_mesh.mesh = cap_mesh
	body_mesh.material_override = body_mat
	add_child(body_mesh)

	hands_mesh = MeshInstance3D.new()
	var hands_box := BoxMesh.new()
	hands_box.size = Vector3(0.7, 0.2, 0.35)
	hands_mesh.mesh = hands_box
	hands_mesh.position = Vector3(0.0, 0.15, -0.35)
	add_child(hands_mesh)

func _build_camera() -> void:
	spring_arm = SpringArm3D.new()
	spring_arm.position = Vector3(0.0, 1.3, 0.0)
	spring_arm.spring_length = 6.5
	spring_arm.rotation_degrees = Vector3(-24.0, 0.0, 0.0)
	add_child(spring_arm)

	camera = Camera3D.new()
	camera.current = true
	spring_arm.add_child(camera)

func _build_synchronizer() -> void:
	synchronizer = MultiplayerSynchronizer.new()
	synchronizer.name = "PlayerSync"
	var config := SceneReplicationConfig.new()
	config.add_property(NodePath(".:sync_position"))
	config.add_property(NodePath(".:sync_yaw"))
	config.add_property(NodePath(".:anim_state"))
	config.add_property(NodePath(".:is_carrying"))
	config.add_property(NodePath(".:is_stunned"))
	synchronizer.replication_config = config
	synchronizer.set_multiplayer_authority(1)
	add_child(synchronizer)

func _process(_delta: float) -> void:
	if not is_bot and peer_id == multiplayer.get_unique_id() and override_input.is_empty():
		var move_vec: Vector2 = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		var jump_pressed: bool = Input.is_action_just_pressed("jump")
		var interact_pressed: bool = Input.is_action_just_pressed("interact")
		var yaw: float = spring_arm.rotation.y if spring_arm != null else 0.0
		Net.send_input_state(move_vec, jump_pressed, interact_pressed, yaw)

	_apply_animation_visuals()

func _physics_process(delta: float) -> void:
	if multiplayer.is_server():
		_simulate_host_physics(delta)
		sync_position = global_position
		sync_yaw = rotation.y
	else:
		global_position = global_position.lerp(sync_position, 0.35)
		rotation.y = lerp_angle(rotation.y, sync_yaw, 0.35)

func _simulate_host_physics(delta: float) -> void:
	if global_position.y < -8.0:
		respawn_at_checkpoint()
		return

	if is_stunned:
		velocity = Vector3.ZERO
		anim_state = "cover_head"
		return

	var inp: Dictionary = override_input if not override_input.is_empty() else Net.get_peer_input(peer_id)
	var move_2d: Vector2 = inp.get("move", Vector2.ZERO)
	var wants_jump: bool = inp.get("jump", false)
	var cam_yaw: float = inp.get("yaw", 0.0)

	if is_on_floor():
		coyote_timer = COYOTE_TIME
	else:
		coyote_timer = maxf(0.0, coyote_timer - delta)

	if wants_jump:
		jump_buffer_timer = JUMP_BUFFER_TIME
		if not override_input.is_empty():
			override_input["jump"] = false
	else:
		jump_buffer_timer = maxf(0.0, jump_buffer_timer - delta)

	if not is_on_floor():
		velocity.y -= GRAVITY * delta

	if jump_buffer_timer > 0.0 and coyote_timer > 0.0:
		velocity.y = JUMP_VELOCITY
		jump_buffer_timer = 0.0
		coyote_timer = 0.0

	var basis_rot := Basis(Vector3.UP, cam_yaw)
	var forward: Vector3 = basis_rot * Vector3.FORWARD
	var right: Vector3 = basis_rot * Vector3.RIGHT
	var dir: Vector3 = (right * move_2d.x - forward * move_2d.y)
	if dir.length() > 1.0:
		dir = dir.normalized()

	var speed: float = BASE_SPEED * (CARRY_SLOWDOWN if is_carrying else 1.0)
	velocity.x = dir.x * speed
	velocity.z = dir.z * speed

	if dir.length_squared() > 0.01:
		rotation.y = atan2(-dir.x, -dir.z)

	move_and_slide()

	if not is_on_floor():
		anim_state = "jump"
	elif dir.length_squared() > 0.05:
		anim_state = "carry_run" if is_carrying else "run"
	else:
		anim_state = "carry_idle" if is_carrying else "idle"

func _apply_animation_visuals() -> void:
	if hands_mesh == null:
		return
	match anim_state:
		"cover_head":
			hands_mesh.position = Vector3(0.0, 0.72, -0.1)
			hands_mesh.scale = Vector3(1.1, 1.4, 1.1)
		"carry_run", "carry_idle":
			hands_mesh.position = Vector3(0.0, 0.35, -0.45)
			hands_mesh.scale = Vector3(1.2, 1.0, 1.2)
		_:
			hands_mesh.position = Vector3(0.0, 0.15, -0.35)
			hands_mesh.scale = Vector3.ONE

func trigger_bee_catch() -> void:
	if not multiplayer.is_server() or is_stunned:
		return
	is_stunned = true
	anim_state = "cover_head"
	_rpc_fade_and_respawn.rpc()
	await get_tree().create_timer(0.3).timeout
	respawn_at_checkpoint()
	is_stunned = false

@rpc("authority", "call_local", "reliable")
func _rpc_fade_and_respawn() -> void:
	if body_mat == null:
		return
	var tw: Tween = create_tween()
	tw.tween_property(body_mat, "albedo_color:a", 0.15, 0.15)
	tw.tween_property(body_mat, "albedo_color:a", 1.0, 0.15)

func respawn_at_checkpoint() -> void:
	global_position = spawn_point
	sync_position = spawn_point
	velocity = Vector3.ZERO
EOF

cat > games/sketch/bridge.gd <<'EOF'
class_name ChalkBridge
extends StaticBody3D

@export var start_point: Vector3 = Vector3(-2.5, 0.0, 0.0)
@export var end_point: Vector3 = Vector3(2.5, 0.0, 0.0)
@export var width: float = 2.4

var built: bool = false

func _ready() -> void:
	collision_layer = 8 # Bridge layer
	collision_mask = 0
	if not built:
		rebuild_geometry()

func configure(p_start: Vector3, p_end: Vector3, p_width: float = 2.4) -> void:
	start_point = p_start
	end_point = p_end
	width = p_width
	rebuild_geometry()

func rebuild_geometry() -> void:
	for child in get_children():
		child.queue_free()

	var span: Vector3 = end_point - start_point
	var length: float = maxf(span.length(), 1.0)
	var mid: Vector3 = (start_point + end_point) * 0.5
	global_position = Vector3(mid.x, mid.y - 0.12, mid.z)

	if Vector2(span.x, span.z).length_squared() > 0.001:
		look_at(Vector3(end_point.x, global_position.y, end_point.z), Vector3.UP)

	var box_size := Vector3(width, 0.24, length)

	var mesh_inst := MeshInstance3D.new()
	mesh_inst.name = "BridgeMesh"
	var box_mesh := BoxMesh.new()
	box_mesh.size = box_size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.96, 0.96, 1.0)
	mat.emission_enabled = true
	mat.emission = Color(0.75, 0.85, 1.0)
	mat.emission_energy_multiplier = 0.5
	mesh_inst.mesh = box_mesh
	mesh_inst.material_override = mat
	add_child(mesh_inst)

	var col := CollisionShape3D.new()
	col.name = "BridgeCollider"
	var box_shape := BoxShape3D.new()
	box_shape.size = box_size
	col.shape = box_shape
	add_child(col)

	built = true
EOF

cat > games/sketch/decoy.gd <<'EOF'
class_name ChalkDecoy
extends Area3D

@export var lifetime: float = 8.0
@export var attraction_radius: float = 16.0

func _ready() -> void:
	collision_layer = 16
	collision_mask = 0
	_build_visuals()

func _build_visuals() -> void:
	var col := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.75
	col.shape = sphere
	add_child(col)

	var mesh_inst := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.55
	cyl.bottom_radius = 0.7
	cyl.height = 1.4
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.92, 0.35)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.85, 0.2)
	mesh_inst.mesh = cyl
	mesh_inst.material_override = mat
	mesh_inst.position.y = 0.7
	add_child(mesh_inst)

func _process(delta: float) -> void:
	if not multiplayer.is_server():
		return
	lifetime -= delta
	if lifetime <= 0.0:
		queue_free()
EOF

cat > games/sketch/chalk.gd <<'EOF'
class_name ChalkSystem
extends Node

const MAX_BRIDGES: int = 3
const MAX_DECOYS: int = 2
const BRIDGE_COOLDOWN: float = 1.0
const DECOY_COOLDOWN: float = 1.5
const MIN_BRIDGE_SPAN: float = 2.0
const MAX_BRIDGE_SPAN: float = 9.0

var spawner: MultiplayerSpawner
var bridge_container: Node3D
var decoy_container: Node3D
var level_ref: CanyonLevel

var is_dragging_bridge: bool = false
var drag_start_world: Vector3 = Vector3.ZERO
var cooldowns: Dictionary = {}

func setup(p_level: CanyonLevel) -> void:
	level_ref = p_level
	bridge_container = Node3D.new()
	bridge_container.name = "Bridges"
	add_child(bridge_container)

	decoy_container = Node3D.new()
	decoy_container.name = "Decoys"
	add_child(decoy_container)

	spawner = MultiplayerSpawner.new()
	spawner.name = "ChalkSpawner"
	spawner.spawn_path = NodePath("..")
	spawner.spawn_function = _custom_spawn
	add_child(spawner)

func _custom_spawn(data: Variant) -> Node:
	var dict: Dictionary = data
	var kind: String = dict.get("kind", "")
	if kind == "bridge":
		var b := ChalkBridge.new()
		b.name = dict.get("name", "Bridge_%d" % Time.get_ticks_usec())
		b.configure(dict["start"], dict["end"], 2.4)
		if level_ref != null:
			level_ref.set_gap_bridge_active(true, dict["start"], dict["end"])
		return b
	elif kind == "decoy":
		var d := ChalkDecoy.new()
		d.name = dict.get("name", "Decoy_%d" % Time.get_ticks_usec())
		d.position = dict["pos"]
		return d
	return Node3D.new()

func _process(delta: float) -> void:
	for k in cooldowns.keys():
		cooldowns[k] = maxf(0.0, float(cooldowns[k]) - delta)

	if Net.is_test_mode:
		return

	if Input.is_action_just_pressed("draw_bridge"):
		var hit: Dictionary = _raycast_mouse()
		if not hit.is_empty():
			is_dragging_bridge = true
			drag_start_world = hit["position"]

	if Input.is_action_just_released("draw_bridge") and is_dragging_bridge:
		is_dragging_bridge = false
		var hit_end: Dictionary = _raycast_mouse()
		if not hit_end.is_empty():
			request_bridge(drag_start_world, hit_end["position"])

	if Input.is_action_just_pressed("deploy_decoy"):
		var hit_decoy: Dictionary = _raycast_mouse()
		if not hit_decoy.is_empty():
			request_decoy(hit_decoy["position"])

func _raycast_mouse() -> Dictionary:
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null:
		return {}
	var mouse_pos: Vector2 = get_viewport().get_mouse_position()
	var origin: Vector3 = cam.project_ray_origin(mouse_pos)
	var end: Vector3 = origin + cam.project_ray_normal(mouse_pos) * 60.0
	var space: PhysicsDirectSpaceState3D = cam.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(origin, end, 1)
	return space.intersect_ray(query)

func request_bridge(start_pos: Vector3, end_pos: Vector3) -> void:
	if multiplayer.is_server():
		_validate_and_spawn_bridge(1, start_pos, end_pos)
	else:
		_rpc_request_bridge.rpc_id(1, start_pos, end_pos)

func request_decoy(world_pos: Vector3) -> void:
	if multiplayer.is_server():
		_validate_and_spawn_decoy(1, world_pos)
	else:
		_rpc_request_decoy.rpc_id(1, world_pos)

@rpc("any_peer", "reliable")
func _rpc_request_bridge(start_pos: Vector3, end_pos: Vector3) -> void:
	if not multiplayer.is_server():
		return
	_validate_and_spawn_bridge(multiplayer.get_remote_sender_id(), start_pos, end_pos)

@rpc("any_peer", "reliable")
func _rpc_request_decoy(world_pos: Vector3) -> void:
	if not multiplayer.is_server():
		return
	_validate_and_spawn_decoy(multiplayer.get_remote_sender_id(), world_pos)

func _validate_and_spawn_bridge(peer_id: int, start_pos: Vector3, end_pos: Vector3) -> void:
	var cd_key: String = "bridge_%d" % peer_id
	if float(cooldowns.get(cd_key, 0.0)) > 0.0:
		return
	var dist: float = start_pos.distance_to(end_pos)
	if dist < MIN_BRIDGE_SPAN or dist > MAX_BRIDGE_SPAN:
		return

	var existing: Array[ChalkBridge] = get_bridges()
	if existing.size() >= MAX_BRIDGES:
		existing[0].queue_free()

	cooldowns[cd_key] = BRIDGE_COOLDOWN
	var bridge_name: String = "Bridge_%d" % (existing.size() + 1)
	spawner.spawn({
		"kind": "bridge",
		"name": bridge_name,
		"start": start_pos,
		"end": end_pos
	})

func _validate_and_spawn_decoy(peer_id: int, world_pos: Vector3) -> void:
	var cd_key: String = "decoy_%d" % peer_id
	if float(cooldowns.get(cd_key, 0.0)) > 0.0:
		return

	var existing: Array[ChalkDecoy] = get_decoys()
	if existing.size() >= MAX_DECOYS:
		existing[0].queue_free()

	cooldowns[cd_key] = DECOY_COOLDOWN
	var decoy_name: String = "Decoy_%d" % (existing.size() + 1)
	spawner.spawn({
		"kind": "decoy",
		"name": decoy_name,
		"pos": world_pos
	})

func get_bridges() -> Array[ChalkBridge]:
	var out: Array[ChalkBridge] = []
	for child in get_children():
		if child is ChalkBridge and not child.is_queued_for_deletion():
			out.append(child)
	return out

func get_decoys() -> Array[ChalkDecoy]:
	var out: Array[ChalkDecoy] = []
	for child in get_children():
		if child is ChalkDecoy and not child.is_queued_for_deletion():
			out.append(child)
	return out
EOF

cat > games/sketch/bees.gd <<'EOF'
class_name BeeSwarm
extends Area3D

const CHASE_SPEED: float = 4.4
const CATCH_RADIUS: float = 1.25

@export var sync_position: Vector3 = Vector3(-12.0, 2.5, -4.0)
@export var target_kind: String = "none" # "player", "decoy", "none"
@export var target_name: String = ""

var players_root: Node3D
var chalk_ref: ChalkSystem
var synchronizer: MultiplayerSynchronizer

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
	if not multiplayer.is_server():
		global_position = global_position.lerp(sync_position, 0.35)
		return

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
		global_position += to_goal.normalized() * CHASE_SPEED * delta

	sync_position = global_position

	if dist <= CATCH_RADIUS and target_node is PlayerCharacter:
		var p: PlayerCharacter = target_node as PlayerCharacter
		p.trigger_bee_catch()

func _acquire_target() -> Node3D:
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
			target_kind = "decoy"
			target_name = best_decoy.name
			return best_decoy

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
EOF

cat > games/sketch/treasure.gd <<'EOF'
class_name TreasureChest
extends Area3D

signal extracted

@export var sync_position: Vector3 = Vector3(-7.0, 1.0, -1.5)
@export var carrier_path: NodePath = NodePath("")
@export var is_extracted: bool = false

var players_root: Node3D
var extract_zone: Area3D
var synchronizer: MultiplayerSynchronizer
var mesh_inst: MeshInstance3D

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

func _physics_process(_delta: float) -> void:
	if not multiplayer.is_server():
		global_position = global_position.lerp(sync_position, 0.4)
		visible = not is_extracted
		return

	if is_extracted:
		visible = false
		return

	_handle_interact_requests()

	if not carrier_path.is_empty():
		var carrier: PlayerCharacter = get_node_or_null(carrier_path) as PlayerCharacter
		if carrier == null or carrier.is_stunned:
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
	if not multiplayer.is_server() or is_extracted:
		return
	carrier_path = player.get_path()
	player.is_carrying = true

func drop() -> void:
	if not carrier_path.is_empty():
		var carrier: PlayerCharacter = get_node_or_null(carrier_path) as PlayerCharacter
		if carrier != null:
			carrier.is_carrying = false
	carrier_path = NodePath("")

func _complete_extraction() -> void:
	drop()
	is_extracted = true
	visible = false
	extracted.emit()
EOF

cat > games/sketch/bot.gd <<'EOF'
class_name CompanionBot
extends Node

const GAP_DETECT_X_MIN: float = -5.5
const GAP_DETECT_X_MAX: float = -1.8
const IDLE_SPEED_THRESHOLD: float = 0.6
const BRIDGE_TRIGGER_DELAY: float = 0.35
const FOLLOW_DISTANCE: float = 2.4

var body: PlayerCharacter
var nav_agent: NavigationAgent3D
var leader: PlayerCharacter
var chalk_ref: ChalkSystem
var level_ref: CanyonLevel

var gap_wait_timer: float = 0.0
var bridge_requested_for_gap: bool = false

func setup(p_body: PlayerCharacter, p_leader: PlayerCharacter, p_chalk: ChalkSystem, p_level: CanyonLevel) -> void:
	body = p_body
	leader = p_leader
	chalk_ref = p_chalk
	level_ref = p_level

	nav_agent = NavigationAgent3D.new()
	nav_agent.name = "BotNavAgent"
	nav_agent.path_desired_distance = 0.6
	nav_agent.target_desired_distance = 1.0
	body.add_child(nav_agent)

func _physics_process(delta: float) -> void:
	if not multiplayer.is_server() or body == null or leader == null:
		return

	_evaluate_gap_assist(delta)
	_steer_toward_leader()

func _evaluate_gap_assist(delta: float) -> void:
	var has_bridge: bool = chalk_ref != null and chalk_ref.get_bridges().size() > 0
	if has_bridge:
		gap_wait_timer = 0.0
		bridge_requested_for_gap = false
		return

	var lx: float = leader.global_position.x
	var near_west_ledge: bool = lx >= GAP_DETECT_X_MIN and lx <= GAP_DETECT_X_MAX and absf(leader.global_position.z) <= 5.5
	var horizontal_speed: float = Vector2(leader.velocity.x, leader.velocity.z).length()

	if near_west_ledge and horizontal_speed <= IDLE_SPEED_THRESHOLD:
		gap_wait_timer += delta
		if gap_wait_timer >= BRIDGE_TRIGGER_DELAY and not bridge_requested_for_gap:
			bridge_requested_for_gap = true
			var z_align: float = clampf(leader.global_position.z, -4.0, 4.0)
			var start_p := Vector3(-2.6, 0.0, z_align)
			var end_p := Vector3(2.6, 0.0, z_align)
			chalk_ref.request_bridge(start_p, end_p)
	else:
		gap_wait_timer = 0.0

func _steer_toward_leader() -> void:
	var target_pos: Vector3 = leader.global_position + Vector3(-1.5, 0.0, 1.5)
	var dist_to_leader: float = body.global_position.distance_to(leader.global_position)
	if dist_to_leader <= FOLLOW_DISTANCE:
		body.override_input = {"move": Vector2.ZERO, "jump": false, "interact": false, "yaw": 0.0}
		return

	nav_agent.target_position = target_pos
	var next_pos: Vector3 = nav_agent.get_next_path_position()
	var to_next: Vector3 = next_pos - body.global_position
	to_next.y = 0.0

	if to_next.length_squared() < 0.04:
		body.override_input = {"move": Vector2.ZERO, "jump": false, "interact": false, "yaw": 0.0}
		return

	var dir: Vector3 = to_next.normalized()
	# Convert world XZ direction into PlayerCharacter local input space (yaw=0 -> +X right, -Z forward)
	var move_2d := Vector2(dir.x, -dir.z)
	body.override_input = {
		"move": move_2d,
		"jump": false,
		"interact": false,
		"yaw": 0.0
	}
EOF

cat > games/sketch/main.gd <<'EOF'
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
EOF

cat > games/sketch/tests/m1_test.gd <<'EOF'
extends Node

var game: Node3D
var max_duration: float = 30.0
var elapsed: float = 0.0
var finished: bool = false

# Host test stage milestones
enum Stage {
	WAIT_CLIENT,
	GO_TO_TREASURE,
	PICKUP_TREASURE,
	APPROACH_GAP,
	WAIT_FOR_BOT_BRIDGE,
	DROP_DECOY,
	VERIFY_BEE_RETARGET,
	CROSS_AND_EXTRACT,
	DONE
}

var stage: Stage = Stage.WAIT_CLIENT
var stage_timer: float = 0.0
var decoy_dropped: bool = false
var bees_retargeted_to_decoy: bool = false
var bot_built_bridge: bool = false

func start_test(p_game: Node3D, p_duration: float) -> void:
	game = p_game
	max_duration = maxf(5.0, p_duration)

func _physics_process(delta: float) -> void:
	if finished or game == null:
		return

	elapsed += delta
	if multiplayer.is_server():
		_step_host_script(delta)
	else:
		_step_client_check()

	if elapsed >= max_duration and not finished:
		_finalize_and_exit()

func _step_host_script(delta: float) -> void:
	var host_player: PlayerCharacter = game.players_root.get_node_or_null("Player_1") as PlayerCharacter
	if host_player == null:
		return

	stage_timer += delta

	match stage:
		Stage.WAIT_CLIENT:
			# Give client up to 3.0s to connect, then proceed regardless
			if multiplayer.get_peers().size() > 0 or stage_timer >= 3.0:
				stage = Stage.GO_TO_TREASURE
				stage_timer = 0.0

		Stage.GO_TO_TREASURE:
			var target: Vector3 = game.treasure.global_position
			if _steer_player_toward(host_player, target, 1.2):
				stage = Stage.PICKUP_TREASURE
				stage_timer = 0.0

		Stage.PICKUP_TREASURE:
			host_player.override_input = {"move": Vector2.ZERO, "jump": false, "interact": true, "yaw": 0.0}
			if host_player.is_carrying:
				host_player.override_input = {"move": Vector2.ZERO, "jump": false, "interact": false, "yaw": 0.0}
				stage = Stage.APPROACH_GAP
				stage_timer = 0.0

		Stage.APPROACH_GAP:
			# Stop on west ledge inside bot's gap-assist trigger window (x in [-5.5, -1.8])
			var ledge_spot := Vector3(-3.3, 0.0, 0.0)
			if _steer_player_toward(host_player, ledge_spot, 0.45):
				host_player.override_input = {"move": Vector2.ZERO, "jump": false, "interact": false, "yaw": 0.0}
				stage = Stage.WAIT_FOR_BOT_BRIDGE
				stage_timer = 0.0

		Stage.WAIT_FOR_BOT_BRIDGE:
			host_player.override_input = {"move": Vector2.ZERO, "jump": false, "interact": false, "yaw": 0.0}
			if game.chalk.get_bridges().size() > 0:
				bot_built_bridge = true
				stage = Stage.DROP_DECOY
				stage_timer = 0.0

		Stage.DROP_DECOY:
			if not decoy_dropped:
				game.chalk.request_decoy(host_player.global_position + Vector3(-1.5, 0.0, 1.5))
				decoy_dropped = true
			if game.chalk.get_decoys().size() > 0:
				stage = Stage.VERIFY_BEE_RETARGET
				stage_timer = 0.0

		Stage.VERIFY_BEE_RETARGET:
			if game.bees.target_kind == "decoy":
				bees_retargeted_to_decoy = true
				stage = Stage.CROSS_AND_EXTRACT
				stage_timer = 0.0

		Stage.CROSS_AND_EXTRACT:
			var extract_goal: Vector3 = game.level.extract_pos
			_steer_player_toward(host_player, extract_goal, 0.6)
			if game.treasure.is_extracted:
				host_player.override_input = {"move": Vector2.ZERO, "jump": false, "interact": false, "yaw": 0.0}
				stage = Stage.DONE
				_finalize_and_exit()

		Stage.DONE:
			pass

func _steer_player_toward(player: PlayerCharacter, goal: Vector3, stop_radius: float) -> bool:
	var diff: Vector3 = goal - player.global_position
	diff.y = 0.0
	if diff.length() <= stop_radius:
		player.override_input = {"move": Vector2.ZERO, "jump": false, "interact": false, "yaw": 0.0}
		return true
	var dir: Vector3 = diff.normalized()
	player.override_input = {
		"move": Vector2(dir.x, -dir.z),
		"jump": false,
		"interact": false,
		"yaw": 0.0
	}
	return false

func _step_client_check() -> void:
	# Exit early once client verifies bridge replicated with valid collision AND treasure extracted
	var bridge_ok: bool = _check_bridge_with_collision()
	if bridge_ok and game.treasure.is_extracted and elapsed >= 4.0:
		_finalize_and_exit()

func _check_bridge_with_collision() -> bool:
	var bridges: Array[ChalkBridge] = game.chalk.get_bridges()
	if bridges.is_empty():
		return false
	var b: ChalkBridge = bridges[0]
	var col: CollisionShape3D = b.get_node_or_null("BridgeCollider") as CollisionShape3D
	return col != null and col.shape != null and not col.disabled

func _finalize_and_exit() -> void:
	if finished:
		return
	finished = true

	var assertions: Dictionary = {}
	var role: String = "host" if multiplayer.is_server() else "client"

	if multiplayer.is_server():
		var bridge_ok: bool = _check_bridge_with_collision()
		assertions = {
			"bot_spawned": game.players_root.get_node_or_null("Bot_9001") != null,
			"bot_drew_bridge": bot_built_bridge,
			"bridge_exists_with_collision": bridge_ok,
			"nav_link_enabled": game.level.gap_nav_link != null and game.level.gap_nav_link.enabled,
			"decoy_spawned": decoy_dropped,
			"bees_retargeted_to_decoy": bees_retargeted_to_decoy,
			"treasure_extracted": game.treasure.is_extracted
		}
	else:
		var bridge_ok: bool = _check_bridge_with_collision()
		assertions = {
			"connected_to_host": multiplayer.multiplayer_peer != null and multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED,
			"bridge_replicated_with_collision": bridge_ok,
			"treasure_extraction_replicated": game.treasure.is_extracted
		}

	var all_passed: bool = true
	for key in assertions.keys():
		if not bool(assertions[key]):
			all_passed = false

	var report: Dictionary = {
		"role": role,
		"elapsed_sec": snappedf(elapsed, 0.01),
		"all_passed": all_passed,
		"assertions": assertions
	}

	var out_path: String = "user://m1_result_%s.json" % role
	var f := FileAccess.open(out_path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(report, "\t"))
		f.close()

	# Also write canonical user://m1_result.json on host (or active process)
	var canonical := FileAccess.open("user://m1_result.json", FileAccess.WRITE)
	if canonical != null:
		canonical.store_string(JSON.stringify(report, "\t"))
		canonical.close()

	print("[M1_TEST_%s] %s" % [role.to_upper(), JSON.stringify(report)])
	get_tree().quit(0 if all_passed else 1)
EOF

cat > .github/workflows/sketch-m1.yml <<'EOF'
name: Sketch & Scavenge M1 Headless Co-op Test

on:
  push:
    paths:
      - 'games/sketch/**'
      - '.github/workflows/sketch-m1.yml'
  workflow_dispatch:

jobs:
  m1-coop-test:
    runs-on: ubuntu-latest
    timeout-minutes: 10
    steps:
      - name: Checkout repository
        uses: actions/checkout@v4

      - name: Download latest Godot stable Linux x86_64
        env:
          GH_TOKEN: ${{ secrets.GITHUB_TOKEN }}
        run: |
          mkdir -p "$HOME/godot"
          gh release download -R godotengine/godot -p "*_linux.x86_64.zip" -D "$HOME/godot"
          unzip -q "$HOME/godot/"*_linux.x86_64.zip -d "$HOME/godot"
          GODOT_BIN=$(find "$HOME/godot" -maxdepth 1 -type f -name "Godot_v*_linux.x86_64" | head -n 1)
          chmod +x "$GODOT_BIN"
          echo "GODOT_BIN=$GODOT_BIN" >> "$GITHUB_ENV"

      - name: Run headless Host + Bot and Client in parallel (30s)
        run: |
          mkdir -p /tmp/godot_host_home /tmp/godot_client_home

          HOME=/tmp/godot_host_home "$GODOT_BIN" --headless --path games/sketch -- --host --bot --test 30 &
          HOST_PID=$!

          sleep 1.5

          HOME=/tmp/godot_client_home "$GODOT_BIN" --headless --path games/sketch -- --join --test 30 &
          CLIENT_PID=$!

          set +e
          wait $HOST_PID
          HOST_EXIT=$?
          wait $CLIENT_PID
          CLIENT_EXIT=$?
          set -e

          echo "=== HOST RESULT ==="
          HOST_JSON=$(find /tmp/godot_host_home -name "m1_result.json" | head -n 1)
          if [ -n "$HOST_JSON" ]; then
            cat "$HOST_JSON"
          else
            echo "Missing host m1_result.json"
            HOST_EXIT=1
          fi

          echo ""
          echo "=== CLIENT RESULT ==="
          CLIENT_JSON=$(find /tmp/godot_client_home -name "m1_result.json" | head -n 1)
          if [ -n "$CLIENT_JSON" ]; then
            cat "$CLIENT_JSON"
          else
            echo "Missing client m1_result.json"
            CLIENT_EXIT=1
          fi

          echo ""
          echo "Host exit code: $HOST_EXIT | Client exit code: $CLIENT_EXIT"
          if [ "$HOST_EXIT" -ne 0 ] || [ "$CLIENT_EXIT" -ne 0 ]; then
            exit 1
          fi
EOF

chmod +x "$0" 2>/dev/null || true
echo "Setup complete: games/sketch/ and .github/workflows/sketch-m1.yml created."
