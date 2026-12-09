class_name SketchIsland
extends CanyonLevel

const GAPS := [
	[Vector3(-2.68, 0, 0), Vector3(2.68, 0, 0)],
	[Vector3(12.82, 0, 0), Vector3(17.18, 0, 0)]
]
const CHEST_POSITIONS := [
	Vector3(-7.4, 1, 0), Vector3(-7.8, 1, -3.2), Vector3(-10.2, 1, -4.5)
]
const DOCK_CENTER := Vector3(31.4, -0.46, 0)
const RAFT_CENTER := Vector3(35, -0.30, 0)
const GRASS := Color("#83ce55")
const SOIL := Color("#e69755")
const SAND := Color("#ffd58a")
const ROCK := Color("#b27273")
const TIMBER := Color("#9b5750")
const WHITE := Color("#fff4cd")

const GRASS_MODEL := preload("res://assets/kenney/grass-small.glb")
const FLAG_MODEL := preload("res://assets/kenney/flag.glb")

var materials: Dictionary = {}
var facet_meshes: Dictionary = {}
var block_mesh := BoxMesh.new()
var ocean: MeshInstance3D
var rng := RandomNumberGenerator.new()

func _init() -> void:
	left_ledge_spawn = Vector3(-15.3, 1.2, 0)
	bot_spawn = Vector3(-14, 1.2, 2.1)
	treasure_spawn = CHEST_POSITIONS[0]
	bee_spawn = Vector3(-13, 2.5, -7)
	extract_pos = RAFT_CENTER

func _build_environment() -> void:
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color("#329ade")
	sky_material.sky_horizon_color = Color("#b7f7ee")
	sky_material.ground_horizon_color = Color("#b7f7ee")
	sky_material.ground_bottom_color = Color("#4786b8")
	sky_material.sun_angle_max = 10.0
	var sky := Sky.new()
	sky.sky_material = sky_material
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#c5e8ff")
	environment.ambient_light_energy = 0.50
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, -36, 0)
	sun.light_color = Color("#fff0c9")
	sun.light_energy = 1.12
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 78.0
	add_child(sun)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-19, 145, 0)
	rim.light_color = Color("#b6d6ff")
	rim.light_energy = 0.28
	add_child(rim)

func _build_canyon_geometry() -> void:
	rng.seed = 1513
	_terrain("SunbreakBeach", Vector3(-11.75, 0, 0), Vector2(18.5, 17), GRASS)
	_terrain("PaintedCliffs", Vector3(7.75, 0, 0), Vector2(10.5, 15.5), Color("#a4d252"))
	_terrain("RiverMouth", Vector3(22.4, 0, 0), Vector2(10.8, 16.5), GRASS)
	_terrain("Sandbar", Vector3(28.2, 0, 0), Vector2(4.8, 12), SAND)
	block(Vector3(-18.5, 0.016, 0), Vector3(4.5, 0.045, 16.6), SAND)
	for pair in [Vector2(-11.4, 11), Vector2(7.7, 10), Vector2(22.2, 10)]:
		block(Vector3(pair.x, 0.018, 0), Vector3(pair.y, 0.045, 2.55), Color("#efbf7b"))
	_rock_spires()
	_hive_grove()
	_ruins()
	_dock()
	_clouds()
	var water := PlaneMesh.new()
	water.size = Vector2(360, 360)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://m2/water.gdshader")
	ocean = MeshInstance3D.new()
	ocean.mesh = water
	ocean.material_override = mat
	ocean.position = Vector3(5, -1.22, 0)
	add_child(ocean)

func _build_navigation() -> void:
	nav_region = NavigationRegion3D.new()
	var mesh := NavigationMesh.new()
	var vertices := PackedVector3Array()
	for bounds in [Vector2(-21, -2.5), Vector2(2.5, 13), Vector2(17, 30.5)]:
		var i := vertices.size()
		vertices.append_array(PackedVector3Array([
			Vector3(bounds.x, 0, -7), Vector3(bounds.y, 0, -7),
			Vector3(bounds.y, 0, 7), Vector3(bounds.x, 0, 7)
		]))
		mesh.add_polygon(PackedInt32Array([i, i + 1, i + 2, i + 3]))
	mesh.vertices = vertices
	nav_region.navigation_mesh = mesh
	add_child(nav_region)
	gap_nav_link = NavigationLink3D.new()
	gap_nav_link.enabled = false
	add_child(gap_nav_link)

func _build_extract_zone() -> void:
	pass

func _terrain(title: String, center: Vector3, size: Vector2, top: Color) -> void:
	_create_platform(title, center + Vector3(0, -1.65, 0), Vector3(size.x, 3.3, size.y), material(SOIL))
	block(center + Vector3(0, -0.106, 0), Vector3(size.x + 0.10, 0.25, size.y + 0.08), top)
	var cliff_colors := [ROCK, SOIL, Color("#cb835f"), Color("#f5ac64")]
	for side: int in [-1, 1]:
		for j in 4:
			var x := center.x + (j - 1.5) * size.x * 0.23
			var z := center.z + side * (size.y * 0.5 - 0.7)
			var width := rng.randf_range(1.45, 2.25)
			var shelf := Vector3(x, -0.87, z)
			facet(shelf, Vector3(width, 1.7, 2.5), SOIL, 7, j)
			facet(shelf + Vector3(0, 0.86, 0), Vector3(width, 0.18, 2.5), top, 7, j)
		for i in int(size.x / 1.32):
			var x := center.x - size.x * 0.5 + 0.85 + i * 1.32
			var far_edge := center.z + side * size.y * 0.5
			var depth := rng.randf_range(1.5, 3.15)
			facet(Vector3(x, -depth * 0.55 - 0.14, far_edge), Vector3(0.84, depth, 0.72),
				cliff_colors[rng.randi_range(0, 3)], 5, rng.randf_range(0, TAU))
		for i in int(size.y / 1.5):
			var z := center.z - size.y * 0.5 + 0.72 + i * 1.5
			if absf(z) < 1.15:
				continue
			facet(Vector3(center.x + side * size.x * 0.5, -1.72, z), Vector3(0.75, 2.8, 0.8),
				cliff_colors[rng.randi_range(0, 3)], 5, rng.randf_range(0, TAU))

func _rock_spires() -> void:
	for location in [Vector3(-21, -2.2, -10), Vector3(-8, -2.4, 10), Vector3(1, -2.5, -11),
			Vector3(18, -2.1, 11), Vector3(26, -2.3, -10), Vector3(30, -2.4, 9)]:
		facet(location, Vector3(1.9, 2.5, 1.55), ROCK, 5, rng.randf_range(0, TAU))
		facet(location + Vector3(0, 1, 0), Vector3(1.36, 1.0, 1.17), SOIL, 5, rng.randf_range(0, TAU))
	for p in [Vector3(-32, -0.7, -20), Vector3(41, -0.74, -23), Vector3(-35, -0.8, 20)]:
		facet(p, Vector3(5.5, 1.35, 3.8), SOIL, 7, rng.randf_range(0, TAU))
		facet(p + Vector3(0, 0.66, 0), Vector3(4.9, 0.30, 3.5), SAND, 7, 0)
		_tree(p + Vector3(0, 0.78, 0), 0.76)
	for location in [Vector3(-4.4, 0.4, 4.8), Vector3(5.5, 0.5, -4), Vector3(10.2, 0.5, 5.3),
			Vector3(19.8, 0.3, -3.8), Vector3(22.8, 0.75, -5.5), Vector3(27, 0.5, 4.3)]:
		facet(location, Vector3(0.96, 1.5, 0.95), ROCK, 5, rng.randf_range(0, TAU))

func _hive_grove() -> void:
	for p in [Vector3(-17.3, 0, -5.8), Vector3(-14.6, 0, -6.6), Vector3(-11.8, 0, -6.9),
			Vector3(-12.4, 0, 5.6), Vector3(-16.8, 0, 5), Vector3(-7.1, 0, 5.5),
			Vector3(5.4, 0, 5.6), Vector3(9.8, 0, -5.3), Vector3(20.3, 0, 4.8),
			Vector3(24.8, 0, -5.7), Vector3(25, 0, 5.7)]:
		_tree(p, rng.randf_range(0.72, 1.18))
	for i in 60:
		var x := rng.randf_range(-20.0, 29.4)
		var z := rng.randf_range(2.7, 6.6) * (-1 if i % 2 else 1)
		if (x > -2.7 and x < 2.7) or (x > 12.8 and x < 17.3):
			continue
		var p := Vector3(x, 0.14, z)
		if i % 3 == 0:
			var grass := GRASS_MODEL.instantiate() as Node3D
			grass.position = Vector3(x, 0, z)
			grass.rotation.y = i
			grass.scale = Vector3.ONE * 0.42
			add_child(grass)
		var bloom: Color = [Color("#ff6c83"), Color("#fff07a"), Color("#bc8dff")][i % 3]
		facet(p, Vector3(0.17, 0.31, 0.17), Color("#438e56"), 4, 0)
		facet(p + Vector3(0, 0.18, 0), Vector3(0.16, 0.13, 0.16), bloom, 5, i)
	for i in 4:
		facet(bee_spawn + Vector3(0, (i - 1) * 0.32, 0), Vector3(0.74 - absf(i - 1.5) * 0.17, 0.37, 0.63),
			Color("#ffba40") if i % 2 == 0 else Color("#ea843b"), 7, 0)
	_sign(Vector3(-16.7, 0, 2.05), "SUNBREAK COVE", Color("#2c7995"))
	_sign(Vector3(-4.15, 0, 2.05), "CHALK CROSSING", Color("#4a60a8"))
	_sign(Vector3(11.4, 0, 2.05), "TIDEBREAK RIVER", Color("#2c7995"))

func _tree(p: Vector3, scale_factor: float) -> void:
	var s := scale_factor
	facet(p + Vector3(0, 1.0 * s, 0), Vector3(0.32, 2.1, 0.3) * s, Color("#a96748"), 5, 0.5)
	var foliage := SphereMesh.new()
	foliage.radial_segments = 7
	foliage.rings = 3
	for i in 4:
		var crown := p + Vector3(cos(i * 1.9) * 0.68, 2.24 + i * 0.28, sin(i * 1.9) * 0.63) * s
		mesh_at(foliage, crown, Vector3(1.9, 2.14, 1.78) * s,
			[Color("#29a770"), Color("#55bc62"), Color("#82c751"), Color("#55be70")][i])

func _ruins() -> void:
	var stone := Color("#ead1ac")
	var shade := Color("#bf9191")
	for p in [Vector3(-10.7, 0, -2), Vector3(-5.6, 0, -2), Vector3(-10.7, 0, -5.1), Vector3(-5.6, 0, -5.1)]:
		block(p + Vector3(0, 0.12, 0), Vector3(1.42, 0.24, 1.42), shade)
		for j in 4:
			var column := block(p + Vector3(0, 0.56 + j * 0.62, 0), Vector3(0.92 - j * 0.04, 0.61, 0.92), stone)
			column.rotation.y = j * 0.08
		block(p + Vector3(0, 2.93, 0), Vector3(1.22, 0.36, 1.22), shade)
	block(Vector3(-8.15, 2.97, -5.1), Vector3(5.2, 0.52, 1.05), stone)
	for x: float in [-8.9, -8.17, -7.44]:
		block(Vector3(x, 3.29, -5.1), Vector3(0.50, 0.22, 0.81), Color("#55bead"))
	for p in CHEST_POSITIONS:
		block(Vector3(p.x, 0.10, p.z), Vector3(1.58, 0.18, 1.53), shade)

func _dock() -> void:
	_create_platform("Boardwalk", DOCK_CENTER, Vector3(4.0, 0.92, 3.4), material(TIMBER))
	for i in 11:
		block(Vector3(29.51 + i * 0.37, 0.035, 0), Vector3(0.34, 0.10, 3.48),
			Color("#cc8553") if i % 2 else Color("#eeac66"))
	for x: float in [29.5, 31.2, 32.9]:
		for z: float in [-1.61, 1.61]:
			facet(Vector3(x, -1.14, z), Vector3(0.17, 3.8, 0.17), TIMBER, 6, 0)
			block(Vector3(x, 0.72, z), Vector3(0.38, 0.14, 0.38), WHITE)
	for i in 12:
		var angle := i * TAU / 12.0
		var tip := Vector3(cos(angle) * 2.15, 0, sin(angle) * 1.69)
		var marker := block(Vector3(RAFT_CENTER.x, -1.15, 0) + tip, Vector3(0.56, 0.05, 0.18), Color("#baf9d7"))
		marker.rotation.y = -angle + PI * 0.5
	var flag := FLAG_MODEL.instantiate() as Node3D
	flag.position = Vector3(32.6, 0.1, -1.64)
	add_child(flag)
	_sign(Vector3(29.2, 0, 2.0), "RAFT DOCK", Color("#2c7995"))

func _clouds() -> void:
	for center in [Vector3(-17, 9.7, -25), Vector3(10, 11.8, -32), Vector3(30, 8.7, -22),
			Vector3(-24, 12, 19), Vector3(28, 10.5, 22)]:
		for i in 4:
			var puff := SphereMesh.new()
			puff.radial_segments = 10
			puff.rings = 5
			var cloud := mesh_at(puff, center + Vector3(i * 1.55, sin(i * 1.1) * 0.7, 0),
				Vector3(3.55, 1.34, 2.5), Color("#fff7e2"))
			cloud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _sign(p: Vector3, title: String, color: Color) -> void:
	block(p + Vector3(0, 0.75, 0), Vector3(0.14, 1.5, 0.14), TIMBER)
	block(p + Vector3(0, 1.43, 0), Vector3(2.05, 0.55, 0.13), color)
	var label := Label3D.new()
	label.text = title
	label.font_size = 34
	label.pixel_size = 0.0068
	label.outline_size = 2
	label.modulate = WHITE
	label.position = p + Vector3(0, 1.43, 0.077)
	add_child(label)

func block(p: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	return mesh_at(block_mesh, p, size, color)

func facet(p: Vector3, dimensions: Vector3, color: Color, sides: int, angle: float) -> MeshInstance3D:
	if not facet_meshes.has(sides):
		var mesh := CylinderMesh.new()
		mesh.height = 1.0
		mesh.radial_segments = sides
		mesh.rings = 0
		mesh.top_radius = 0.52
		mesh.bottom_radius = 1.0
		facet_meshes[sides] = mesh
	var instance := mesh_at(facet_meshes[sides], p, dimensions, color)
	instance.rotation.y = angle
	return instance

func mesh_at(mesh: Mesh, p: Vector3, dimensions: Vector3, color: Color) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material(color)
	instance.position = p
	instance.scale = dimensions
	add_child(instance)
	return instance

func material(color: Color) -> StandardMaterial3D:
	if not materials.has(color):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.roughness = 0.86
		materials[color] = mat
	return materials[color]
