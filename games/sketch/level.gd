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
