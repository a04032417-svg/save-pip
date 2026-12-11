class_name SketchIsland
extends CanyonLevel

const RAM_SPAWN := Vector3(8.4, 0, 2.0)
const GAPS := [
	[Vector3(-2.68, 0, 0), Vector3(2.68, 0, 0)],
	[Vector3(12.82, 0, 0), Vector3(17.18, 0, 0)]
]
const CHEST_POSITIONS := [
	Vector3(-7.4, 0.49, 0), Vector3(-7.8, 0.49, -3.2), Vector3(-10.2, 0.49, -4.5)
]
const DOCK_CENTER := Vector3(31.4, -0.46, 0)
## SS-F7a (owner #10, #45): each island has its own coastline, colours, props and landmark. The play
## spine is shared so every stage stays fair: the two chalk gaps (x -2.5..2.5 and 13..17, z -1.7..1.6),
## the dock edge at x 31, and every chest, monster, hook anchor and spawn spot (see REQUIRED_SPOTS).
## Ram Ridge: long jagged north-south ridges, stone colours, boulder fields, a ram-horn arch beside the path.
## Lantern Marsh: low scalloped lobes and a crescent, dusk greens, reeds, still pools, lanterns, a lantern shrine.
const SHAPES := {
	"ram_ridge": [
		[Vector2(-20, -3), Vector2(-19.5, -8), Vector2(-17, -11.5), Vector2(-15.5, -9.5), Vector2(-13.5, -12),
			Vector2(-11, -9.8), Vector2(-8.5, -11.2), Vector2(-6.2, -8.0), Vector2(-3.4, -7.0), Vector2(-2.5, -1.75),
			Vector2(-2.5, 1.55), Vector2(-3.8, 5.2), Vector2(-5.5, 8.6), Vector2(-8.0, 10.8), Vector2(-10.6, 8.9),
			Vector2(-13.2, 11.4), Vector2(-15.8, 9.0), Vector2(-18.6, 10.2), Vector2(-20.6, 6.0), Vector2(-21.2, 2.0)],
		[Vector2(2.5, -1.7), Vector2(3.0, -5.5), Vector2(4.2, -9.5), Vector2(6.4, -12.2), Vector2(8.4, -10.0),
			Vector2(10.8, -11.6), Vector2(12.4, -8.0), Vector2(13.8, -4.6), Vector2(13, -1.48), Vector2(13, 1.56),
			Vector2(14.0, 5.0), Vector2(12.6, 8.6), Vector2(10.6, 11.8), Vector2(8.2, 9.6), Vector2(5.8, 11.2),
			Vector2(3.8, 7.8), Vector2(2.9, 4.6), Vector2(2.5, 1.45)],
		[Vector2(17, -1.68), Vector2(17.6, -6.0), Vector2(19.4, -10.4), Vector2(21.8, -8.2), Vector2(24.2, -11.0),
			Vector2(26.6, -7.4), Vector2(29.0, -5.6), Vector2(30.6, -3.2), Vector2(31.0, -1.7), Vector2(31.0, 1.7),
			Vector2(30.4, 4.4), Vector2(28.0, 6.6), Vector2(25.6, 10.6), Vector2(22.8, 8.2), Vector2(20.4, 10.8),
			Vector2(18.4, 6.4), Vector2(17, 1.62)],
	],
	"lantern_marsh": [
		[Vector2(-21.5, -1.5), Vector2(-20.8, -5.0), Vector2(-18.6, -7.8), Vector2(-15.2, -9.4), Vector2(-11.6, -9.6),
			Vector2(-8.2, -8.6), Vector2(-5.2, -8.0), Vector2(-3.0, -6.6), Vector2(-2.5, -1.75), Vector2(-2.5, 1.55),
			Vector2(-3.2, 4.4), Vector2(-5.0, 6.4), Vector2(-7.6, 7.9), Vector2(-10.8, 8.6), Vector2(-14.2, 8.4),
			Vector2(-17.4, 7.2), Vector2(-19.8, 5.0), Vector2(-21.3, 2.2)],
		[Vector2(2.5, -1.7), Vector2(2.9, -4.0), Vector2(4.0, -5.6), Vector2(5.6, -5.2), Vector2(6.8, -3.6),
			Vector2(8.6, -3.9), Vector2(10.2, -5.8), Vector2(12.2, -6.0), Vector2(13.6, -3.6), Vector2(13, -1.48),
			Vector2(13, 1.56), Vector2(13.4, 4.6), Vector2(12.0, 7.0), Vector2(9.6, 7.6), Vector2(7.8, 6.4),
			Vector2(6.2, 7.8), Vector2(4.0, 7.0), Vector2(2.8, 4.4), Vector2(2.5, 1.45)],
		[Vector2(17, -1.68), Vector2(17.2, -4.4), Vector2(18.8, -6.4), Vector2(21.0, -6.0), Vector2(22.6, -7.8),
			Vector2(25.0, -7.2), Vector2(26.4, -5.4), Vector2(28.8, -5.0), Vector2(30.4, -3.4), Vector2(31, -1.7),
			Vector2(31, 1.7), Vector2(30.2, 3.6), Vector2(28.4, 4.4), Vector2(27.0, 6.4), Vector2(24.6, 6.8),
			Vector2(22.8, 5.4), Vector2(20.6, 6.6), Vector2(18.4, 5.2), Vector2(17, 1.62)],
	],
}
## Per island: landmass titles, top colours, cliff colours, path colour and the three signs.
const LOOKS := {
	"sunbreak_cove": {"titles": ["Sunbreak Cove", "Painted Cliffs", "Tidebreak Point"],
		"tops": [Color("#65b85c"), Color("#88be55"), Color("#79b85c")],
		"cliffs": [Color("#ae745c"), Color("#c58c64"), Color("#ba7d60"), Color("#92636b")], "path": Color("#ecc38c"),
		"signs": ["SUNBREAK COVE", "CHALK CROSSING", "TIDEBREAK RIVER"]},
	"ram_ridge": {"titles": ["Ram Ridge", "Horn Pass", "Boulder Run"],
		"tops": [Color("#a7a35c"), Color("#b5a560"), Color("#9c9a5a")],
		"cliffs": [Color("#8d7f74"), Color("#a3938a"), Color("#7c6e66"), Color("#6d6370")], "path": Color("#dcc095"),
		"signs": ["RAM RIDGE", "HORN PASS", "BOULDER RUN"]},
	"lantern_marsh": {"titles": ["Lantern Marsh", "Reed Crossing", "Glow Hollow"],
		"tops": [Color("#5f9e6e"), Color("#6aa877"), Color("#58956b")],
		"cliffs": [Color("#5f6d5a"), Color("#6f7d63"), Color("#56614f"), Color("#4c5a56")], "path": Color("#cdbb8f"),
		"signs": ["LANTERN MARSH", "REED CROSSING", "GLOW HOLLOW"]},
}
## Spots every island must keep on land (x, z): chests of all layouts, monsters (the ghost floats), hook anchors,
## spawns, signs.
const REQUIRED_SPOTS := [Vector2(-7.4, 0), Vector2(-7.8, -3.2), Vector2(-10.2, -4.5), Vector2(8.0, -2.6),
	Vector2(7.6, 4.0), Vector2(-14.0, 1.8), Vector2(22.0, -1.6), Vector2(26.0, 1.9), Vector2(8.4, 2.0),
	Vector2(5.7, -2.6), Vector2(19.7, -2.6), Vector2(-11.0, 6.0), Vector2(-13.0, -7.0),
	Vector2(-15.3, 0), Vector2(-14.0, 2.1), Vector2(-16.7, 2.05), Vector2(-4.8, -2.62), Vector2(11.4, 2.05),
	Vector2(29.2, 2.0), Vector2(6.5, -1.5)]

## The island to build: set by tests, else the room's island.
var variant := ""
var cliff_colors: Array = LOOKS["sunbreak_cove"]["cliffs"]
const RAFT_CENTER := Vector3(35, -0.30, 0)
const GRASS := Color("#65b85c")
const SOIL := Color("#c48063")
const SAND := Color("#eec380")
const ROCK := Color("#b27273")
const TIMBER := Color("#9b5750")
const WHITE := Color("#fff4cd")

const SURFACE := preload("res://m2/surface.gdshader")
const OCEAN := preload("res://m2/ocean.gd")
const FLAG_MODEL := preload("res://assets/kenney/flag.glb")

var outlines: Array[PackedVector2Array] = []
var offshore_waterlines: Array[PackedVector2Array] = []
var materials: Dictionary = {}
var facet_meshes: Dictionary = {}
var block_mesh: ArrayMesh
var canopy_mesh: ArrayMesh
var ocean: MeshInstance3D
var rng := RandomNumberGenerator.new()
var desktop_effects := RenderingServer.get_current_rendering_method() == "forward_plus" and DisplayServer.get_name() != "headless"

func _init() -> void:
	left_ledge_spawn = Vector3(-15.3, 1.2, 0)
	bot_spawn = Vector3(-14, 1.2, 2.1)
	treasure_spawn = CHEST_POSITIONS[0]
	bee_spawn = Vector3(-13, 2.5, -7)
	extract_pos = RAFT_CENTER

func _build_environment() -> void:
	if DisplayServer.get_name() != "headless" and RenderingServer.get_current_rendering_method() != "gl_compatibility":
		get_viewport().screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	var compatibility := RenderingServer.get_current_rendering_method() == "gl_compatibility"
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color("#357fbd")
	sky_material.sky_horizon_color = Color("#b9dfef")
	sky_material.ground_horizon_color = Color("#b9dfef")
	sky_material.ground_bottom_color = Color("#4786b8")
	sky_material.sun_angle_max = 10.0
	var sky := Sky.new()
	sky.sky_material = sky_material
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#a9ceff")
	environment.ambient_light_energy = 0.35 if desktop_effects else 0.39
	environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	environment.tonemap_exposure = 0.82 if compatibility else 1.00
	environment.fog_enabled = true
	environment.fog_light_color = Color("#accddd")
	environment.fog_density = 0.0042
	environment.fog_sky_affect = 0.0
	if desktop_effects:
		environment.glow_enabled = true
		environment.glow_intensity = 0.22
		environment.glow_hdr_threshold = 1.15
		environment.sdfgi_enabled = true
		environment.sdfgi_cascades = 3
		environment.sdfgi_min_cell_size = 0.45
		if not Net.shot_path.is_empty():
			# Keep the coverage on software Vulkan while reducing the per-frame probe cost.
			environment.sdfgi_cascades = 2
			environment.sdfgi_min_cell_size = 0.75
			RenderingServer.environment_set_sdfgi_ray_count(RenderingServer.ENV_SDFGI_RAY_COUNT_4)
			RenderingServer.environment_set_sdfgi_frames_to_converge(RenderingServer.ENV_SDFGI_CONVERGE_IN_5_FRAMES)
		environment.sdfgi_energy = 0.56
		environment.ssao_enabled = true
		environment.ssao_radius = 1.25
		environment.ssao_intensity = 2.1
		environment.ssao_power = 1.44
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-44, -126, 0)
	sun.light_color = Color("#ffdeb0")
	sun.light_energy = 0.80 if compatibility else 1.20
	sun.shadow_enabled = true
	sun.shadow_blur = 2.0
	sun.directional_shadow_split_1 = 0.18
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 78.0
	add_child(sun)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-31, 35, 0)
	rim.light_color = Color("#86b7ff")
	rim.light_energy = 0.14 if compatibility else 0.23
	add_child(rim)

func _build_canyon_geometry() -> void:
	rng.seed = 1513
	if variant.is_empty():
		# Outside a room (the M2 tests and screenshots) SKETCH_ISLAND picks the island to look at.
		variant = String(SketchIslands.resolve(Lobby.island if Net.lobby_enabled else OS.get_environment("SKETCH_ISLAND"))["id"])
	var look: Dictionary = LOOKS.get(variant, LOOKS["sunbreak_cove"])
	cliff_colors = look["cliffs"]
	if SHAPES.has(variant):
		var shapes: Array = SHAPES[variant]
		for i in 3:
			_landmass(look["titles"][i], PackedVector2Array(shapes[i]), look["tops"][i])
		for lane: Array in [[-21.0, -2.52], [2.52, 12.98], [17.02, 30.94]]:
			_ground_ribbon([Vector2(lane[0], 0), Vector2(lerpf(lane[0], lane[1], 0.35), 0.35),
				Vector2(lerpf(lane[0], lane[1], 0.7), -0.25), Vector2(lane[1], 0)], [0.94, 1.3, 1.15, 0.94], look["path"])
		_rock_spires()
		_hive_grove()
		_ruins()
		_dock()
		if variant == "ram_ridge":
			_ridge_dressing()
		else:
			_marsh_dressing()
		_clouds()
		_finish_terrain()
		return
	var west := PackedVector2Array([
		Vector2(-22, -2), Vector2(-21, -5), Vector2(-17.8, -8.6), Vector2(-13.5, -9.1),
		Vector2(-8.9, -8.5), Vector2(-5.7, -7.4), Vector2(-3.5, -5.4), Vector2(-2.5, -1.75),
		Vector2(-2.5, 1.55), Vector2(-3.6, 4.1), Vector2(-6.9, 6.9), Vector2(-11.6, 8.7),
		Vector2(-16.3, 8.25), Vector2(-20.3, 6.4), Vector2(-22.2, 3.4)
	])
	var middle := PackedVector2Array([
		Vector2(2.5, -1.7), Vector2(3.2, -4.6), Vector2(5.0, -7.2), Vector2(8.2, -8.25),
		Vector2(11.8, -6.7), Vector2(13.6, -4.1), Vector2(13, -1.48), Vector2(13, 1.56),
		Vector2(11.9, 4.8), Vector2(9.0, 7.0), Vector2(6.0, 7.2), Vector2(3.2, 4.9), Vector2(2.5, 1.45)
	])
	var east := PackedVector2Array([
		Vector2(17, -1.68), Vector2(17.5, -4.8), Vector2(20.4, -7.8), Vector2(24.4, -8.9),
		Vector2(28.2, -7.6), Vector2(30.4, -4.0), Vector2(31.0, -1.7), Vector2(31.0, 1.7),
		Vector2(30.3, 4.9), Vector2(27.4, 7.0), Vector2(23.8, 8.25), Vector2(20.2, 7.0),
		Vector2(18.2, 4.7), Vector2(17, 1.62)
	])
	_landmass("Sunbreak Cove", west, GRASS)
	_landmass("Painted Cliffs", middle, Color("#88be55"))
	_landmass("Tidebreak Point", east, Color("#79b85c"))
	_ground_ribbon([Vector2(-21, -2.3), Vector2(-19.3, -0.3), Vector2(-17.3, 0.3),
		Vector2(-13.7, 0.58), Vector2(-10, 0.13), Vector2(-5.3, 0.09), Vector2(-2.52, 0)],
		[0.42, 1.3, 1.62, 1.22, 1.03, 0.95, 0.94], Color("#ecc38c"))
	_ground_ribbon([Vector2(2.52, 0), Vector2(5.0, 0.12), Vector2(7.6, 0.68), Vector2(10.7, 0.2), Vector2(12.98, 0)],
		[0.94, 1.05, 1.47, 1.11, 0.94], Color("#f1c581"))
	_ground_ribbon([Vector2(17.02, 0), Vector2(20, 0.45), Vector2(23.3, 0.83), Vector2(26.4, 0.25), Vector2(30.94, 0)],
		[0.94, 1.0, 1.55, 2.0, 1.72], Color("#efc48c"))
	_ground_ribbon([Vector2(-15.1, 8.18), Vector2(-18.2, 6.75), Vector2(-20.45, 4.42),
		Vector2(-21.35, 2.17), Vector2(-21.35, -1.01), Vector2(-20.08, -4.41)],
		[0.22, 0.65, 1.25, 0.70, 0.56, 0.29], SAND)
	_rock_spires()
	_hive_grove()
	_ruins()
	_dock()
	_landmark()
	_clouds()
	_finish_terrain()

func _finish_terrain() -> void:
	if DisplayServer.get_name() != "headless":
		var detail := preload("res://m2/foliage.gd").new()
		add_child(detail)
		detail.scatter(outlines, desktop_effects)
		ocean = OCEAN.build(outlines, offshore_waterlines, desktop_effects)
	else:
		ocean = MeshInstance3D.new()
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

func _landmass(title: String, outline: PackedVector2Array, top: Color) -> void:
	outlines.append(outline)
	var body := StaticBody3D.new()
	body.name = title
	body.collision_layer = 1
	body.collision_mask = 0
	add_child(body)

	var center := Vector2.ZERO
	for point in outline:
		center += point
	center /= outline.size()
	var ground := SurfaceTool.new()
	ground.begin(Mesh.PRIMITIVE_TRIANGLES)
	var surface := Geometry2D.triangulate_polygon(outline)
	var collision_faces := PackedVector3Array()
	for i in range(0, surface.size(), 3):
		var tint := top.lerp(Color("#b2c261"), rng.randf_range(0.0, 0.15))
		for corner in 3:
			var p := _at(outline[surface[i + corner]], 0.0)
			collision_faces.append(p)
			_corner(ground, p, Vector3.UP, tint)

	var collider := CollisionShape3D.new()
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(collision_faces)
	shape.backface_collision = true
	collider.shape = shape
	body.add_child(collider)

	var cliff_palette := cliff_colors
	for i in outline.size():
		var a := outline[i]
		var b := outline[(i + 1) % outline.size()]
		var shoulder_a := a + (a - center).normalized() * 0.33
		var shoulder_b := b + (b - center).normalized() * 0.33
		var foot_a := a + (a - center).normalized() * 0.89
		var foot_b := b + (b - center).normalized() * 0.89
		var normal := Vector3(b.y - a.y, 0, a.x - b.x).normalized()
		var face: Color = cliff_palette[i % cliff_palette.size()]
		_quad(ground, _at(a, 0), _at(b, 0), _at(shoulder_b, -0.25), _at(shoulder_a, -0.25),
			normal.lerp(Vector3.UP, 0.45).normalized(), top.darkened(0.12))
		_quad(ground, _at(shoulder_a, -0.25), _at(shoulder_b, -0.25), _at(foot_b, -1.37), _at(foot_a, -1.37),
			normal, face)
		_quad(ground, _at(foot_a, -1.37), _at(foot_b, -1.37), _at(b, -2.46), _at(a, -2.46),
			normal, face.darkened(0.15))
		var line_height := -0.72 - 0.07 * sin(i * 1.3)
		var line_a := shoulder_a.lerp(foot_a, 0.45)
		var line_b := shoulder_b.lerp(foot_b, 0.45)
		_quad(ground, _at(line_a, line_height), _at(line_b, line_height + 0.07),
			_at(line_b + (line_b - center).normalized() * 0.09, line_height - 0.05),
			_at(line_a + (line_a - center).normalized() * 0.09, line_height - 0.11),
			normal, face.lightened(0.18))
	_add_surface(ground)

func _ground_ribbon(points: Array, widths: Array, color: Color) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(points.size() - 1):
		var a: Vector2 = points[i]
		var b: Vector2 = points[i + 1]
		var tangent_a: Vector2 = (b - points[maxi(0, i - 1)]).normalized()
		var tangent_b: Vector2 = (points[mini(i + 2, points.size() - 1)] - a).normalized()
		var side_a := tangent_a.orthogonal() * float(widths[i])
		var side_b := tangent_b.orthogonal() * float(widths[i + 1])
		var corners := [a + side_a, b + side_b, b - side_b, a - side_a]
		for corner in [0, 1, 2, 0, 2, 3]:
			surface.set_uv(Vector2(0.0 if corner < 2 else 1.0, 0.0))
			_corner(surface, _at(corners[corner], 0.012), Vector3.UP, color)
	_add_surface(surface, true)

func _add_surface(surface: SurfaceTool, path: bool = false) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = SURFACE
	mat.set_shader_parameter("terrain", true)
	mat.set_shader_parameter("path", path)
	var instance := MeshInstance3D.new()
	instance.mesh = surface.commit()
	instance.material_override = mat
	instance.gi_mode = GeometryInstance3D.GI_MODE_STATIC
	add_child(instance)

func _quad(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, normal: Vector3, tint: Color) -> void:
	for p in [a, b, c, a, c, d]:
		_corner(surface, p, normal, tint)

func _corner(surface: SurfaceTool, p: Vector3, normal: Vector3, tint: Color) -> void:
	surface.set_normal(normal)
	surface.set_color(tint)
	surface.add_vertex(p)

func _on_land(p: Vector2) -> bool:
	for outline in outlines:
		if Geometry2D.is_point_in_polygon(p, outline):
			return true
	return false

func _at(point: Vector2, y: float) -> Vector3:
	return Vector3(point.x, y, point.y)

func _rock_spires() -> void:
	for location in [Vector3(-21, -2.2, -10), Vector3(-8, -2.4, 10), Vector3(1, -2.5, -11),
			Vector3(18, -2.1, 11), Vector3(26, -2.3, -10), Vector3(30, -2.4, 9)]:
		if _on_land(Vector2(location.x, location.z)):
			continue # this island's coast reaches here
		var base := facet(location, Vector3(1.9, 2.5, 1.55), ROCK, 5, rng.randf_range(0, TAU))
		var cap := facet(location + Vector3(0, 1, 0), Vector3(1.36, 1.0, 1.17), SOIL, 5, rng.randf_range(0, TAU))
		offshore_waterlines.append(OCEAN.rock_waterline([base, cap]))
	for p in [Vector3(-32, -0.7, -20), Vector3(41, -0.74, -23), Vector3(-35, -0.8, 20)]:
		var base := facet(p, Vector3(5.5, 1.35, 3.8), SOIL, 7, rng.randf_range(0, TAU))
		offshore_waterlines.append(OCEAN.rock_waterline([base]))
		facet(p + Vector3(0, 0.66, 0), Vector3(4.9, 0.30, 3.5), SAND, 7, 0)
		_tree(p + Vector3(0, 0.78, 0), 0.76)
	for location in [Vector3(-4.4, 0.4, 4.8), Vector3(5.5, 0.5, -4), Vector3(10.2, 0.5, 5.3),
			Vector3(19.8, 0.3, -3.8), Vector3(22.8, 0.75, -5.5), Vector3(27, 0.5, 4.3)]:
		if _on_land(Vector2(location.x, location.z)):
			facet(location, Vector3(0.96, 1.5, 0.95), ROCK, 5, rng.randf_range(0, TAU))

func _hive_grove() -> void:
	for p in [Vector3(-17.3, 0, -5.8), Vector3(-14.6, 0, -6.6), Vector3(-11.8, 0, -6.9),
			Vector3(-12.4, 0, 5.6), Vector3(-16.8, 0, 5), Vector3(-7.1, 0, 5.5),
			Vector3(5.4, 0, 5.6), Vector3(9.8, 0, -5.3), Vector3(20.3, 0, 4.8),
			Vector3(24.8, 0, -5.7), Vector3(25, 0, 5.7)]:
		var size := rng.randf_range(0.72, 1.18)
		if _on_land(Vector2(p.x, p.z)) and (variant != "ram_ridge" or int(p.x * 10) % 3 == 0):
			_tree(p, size) # the ridge is mostly bare stone
	for i in 60:
		var x := rng.randf_range(-20.0, 29.4)
		var z := rng.randf_range(2.7, 6.6) * (-1 if i % 2 else 1)
		if not _on_land(Vector2(x, z)):
			continue
		var p := Vector3(x, 0.14, z)
		var bloom: Color = [Color("#ff6c83"), Color("#fff07a"), Color("#bc8dff")][i % 3]
		facet(p, Vector3(0.17, 0.31, 0.17), Color("#438e56"), 4, 0)
		facet(p + Vector3(0, 0.18, 0), Vector3(0.16, 0.13, 0.16), bloom, 5, i)
	for i in 4:
		facet(bee_spawn + Vector3(0, (i - 1) * 0.32, 0), Vector3(0.74 - absf(i - 1.5) * 0.17, 0.37, 0.63),
			Color("#ffba40") if i % 2 == 0 else Color("#ea843b"), 7, 0)
	var signs: Array = LOOKS.get(variant, LOOKS["sunbreak_cove"])["signs"]
	_sign(Vector3(-16.7, 0, 2.05), signs[0], Color("#2c7995"))
	_sign(Vector3(-4.8, 0, -2.62), signs[1], Color("#4a60a8"))
	_sign(Vector3(11.4, 0, 2.05), signs[2], Color("#2c7995"))

func _tree(p: Vector3, scale_factor: float) -> void:
	var s := scale_factor
	facet(p + Vector3(0, 1.0 * s, 0), Vector3(0.32, 2.1, 0.3) * s, Color("#a96748"), 5, 0.5)
	for branch in 3:
		var heading := branch * TAU / 3.0 + p.x
		var direction := Vector3(cos(heading) * 0.69, 0.86, sin(heading) * 0.69)
		var limb := facet(p + (Vector3.UP * 1.45 + direction * 0.5) * s,
			Vector3(0.13, direction.length(), 0.13) * s, Color("#8e6042"), 5, 0)
		limb.quaternion = Quaternion(Vector3.UP, direction.normalized())
	if canopy_mesh == null:
		canopy_mesh = preload("res://m2/foliage.gd").make_canopy()
	var crown := MeshInstance3D.new()
	crown.mesh = canopy_mesh
	crown.position = p + Vector3.UP * 2.1 * s
	crown.scale = Vector3.ONE * s
	crown.rotation.y = fposmod(p.x + p.z, TAU)
	crown.gi_mode = GeometryInstance3D.GI_MODE_STATIC
	add_child(crown)

func _ruins() -> void:
	var stone := Color("#ead1ac")
	var shade := Color("#bf9191")
	for p in [Vector3(-10.7, 0, -2), Vector3(-5.6, 0, -2), Vector3(-10.7, 0, -5.1), Vector3(-5.6, 0, -5.1)]:
		block(p + Vector3(0, 0.12, 0), Vector3(1.42, 0.24, 1.42), shade)
		for j in 4:
			var column := block(p + Vector3(0, 0.56 + j * 0.62, 0), Vector3(0.92 - j * 0.04, 0.61, 0.92), stone)
			column.rotation.y = j * 0.08
		block(p + Vector3(0, 2.93, 0), Vector3(1.22, 0.36, 1.22), shade)
		_camera_obstacle(p + Vector3(0, 1.56, 0), Vector3(1.22, 3.12, 1.22))
		for height: float in [0.36, 2.66]:
			block(p + Vector3(0, height, 0), Vector3(1.03, 0.14, 1.03), Color("#d7ab84"))
	block(Vector3(-8.15, 2.97, -5.1), Vector3(5.2, 0.52, 1.05), stone)
	for x: float in [-8.9, -8.17, -7.44]:
		block(Vector3(x, 3.29, -5.1), Vector3(0.50, 0.22, 0.81), Color("#55bead"))
	for p in CHEST_POSITIONS:
		_chest_slab(Vector3(p.x, 0, p.z), shade)

func _chest_slab(p: Vector3, tint: Color) -> void:
	var outline := PackedVector2Array([Vector2(-0.82, -0.59), Vector2(-0.62, -0.79),
		Vector2(0.62, -0.79), Vector2(0.82, -0.59), Vector2(0.82, 0.59),
		Vector2(0.62, 0.79), Vector2(-0.62, 0.79), Vector2(-0.82, 0.59)])
	var hull := PackedVector3Array()
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in outline.size():
		var a := outline[i]
		var b := outline[(i + 1) % outline.size()]
		var low_a := _at(a, -0.014)
		var low_b := _at(b, -0.014)
		var top_a := _at(a * 0.68, 0.17)
		var top_b := _at(b * 0.68, 0.17)
		hull.append(low_a)
		hull.append(top_a)
		var normal := (top_a - low_a).cross(low_b - low_a).normalized()
		_quad(surface, low_a, low_b, top_b, top_a, normal, Color.WHITE)
		for point in [Vector3(0, 0.17, 0), top_b, top_a]:
			_corner(surface, point, Vector3.UP, Color.WHITE)
	mesh_at(surface.commit(), p, Vector3.ONE, tint)
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = p
	var collider := CollisionShape3D.new()
	var shape := ConvexPolygonShape3D.new()
	shape.points = hull
	collider.shape = shape
	body.add_child(collider)
	add_child(body)

func _camera_obstacle(p: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 32
	body.collision_mask = 0
	body.position = p
	var collision := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	collision.shape = box
	body.add_child(collision)
	add_child(body)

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

func _landmark() -> void:
	var p := Vector3(28.3, 0, -4.25)
	var red := Color("#eb6355")
	var blue := Color("#23567b")
	facet(p + Vector3(0, 0.31, 0), Vector3(1.67, 0.62, 1.67), ROCK, 9, 0)
	for i in 5:
		var width := 1.2 - i * 0.09
		facet(p + Vector3(0, 0.9 + i * 0.65, 0), Vector3(width, 0.69, width),
			WHITE if i % 2 == 0 else red, 9, 0)
	facet(p + Vector3(0, 4.0, 0), Vector3(1.02, 0.39, 1.02), blue, 9, 0)
	facet(p + Vector3(0, 4.51, 0), Vector3(0.72, 0.70, 0.72), Color("#ffeaa6"), 8, 0)
	facet(p + Vector3(0, 5.01, 0), Vector3(1.03, 0.49, 1.03), blue, 8, 0)
	facet(p + Vector3(0, 5.37, 0), Vector3(0.13, 0.40, 0.13), red, 7, 0)
	for banner in [Vector3(-4.8, 0, -3.45), Vector3(4.45, 0, -2.68)]:
		facet(banner + Vector3(0, 1.47, 0), Vector3(0.089, 2.94, 0.089), TIMBER, 6, 0)
		block(banner + Vector3(0.51, 2.48, 0), Vector3(1.1, 0.59, 0.075), Color("#f0a549"))
		block(banner + Vector3(0.96, 2.48, 0.04), Vector3(0.16, 0.59, 0.05), WHITE)

## SS-F7a: Ram Ridge — boulder fields off the lane and a ram-horn arch north of Horn Pass (clear of the
## lane, both gaps and the camera's view of the path, as Gemini asked).
func _ridge_dressing() -> void:
	var stone := [Color("#9b8d82"), Color("#b3a294"), Color("#857a72")]
	for i in 60:
		var spot := Vector2(rng.randf_range(-20.0, 30.0), rng.randf_range(-11.0, 11.0))
		var size := rng.randf_range(0.35, 1.05)
		var turn := rng.randf_range(0, TAU)
		if absf(spot.y) < 2.6 or not _on_land(spot) or _near_spine(spot):
			continue
		facet(Vector3(spot.x, size * 0.35, spot.y), Vector3(size * 1.3, size * 0.9, size * 1.1), stone[i % 3], 5 + i % 3, turn)
	var center := Vector3(8.2, 0, -8.2)
	for k in 15:
		var t := float(k) / 14.0
		var angle := lerpf(PI, 0.0, t)
		var p := center + Vector3(cos(angle) * 2.6, sin(angle) * 3.3, 0)
		var thick := lerpf(1.15, 0.62, 1.0 - absf(t - 0.5) * 2.0)
		var ring := facet(p, Vector3(thick, 0.62, thick * 0.9), Color("#e2d0ad") if k % 2 == 0 else Color("#bda482"), 7, 0)
		ring.rotation.z = angle - PI * 0.5 # each band follows the curve of the horn
	for side: float in [-1.0, 1.0]:
		facet(center + Vector3(side * 2.6, 0.22, 0), Vector3(1.6, 0.44, 1.4), Color("#857a72"), 6, 0) # footings

## SS-F7a: Lantern Marsh — still pools and reeds off the lane (decoration only: no collision, never near a
## gap, the dock or the raft), lanterns along the path and a lantern shrine as the landmark.
func _marsh_dressing() -> void:
	var placed := 0
	for i in 40:
		var spot := Vector2(rng.randf_range(-20.0, 29.0), rng.randf_range(-8.5, 8.5))
		var radius := rng.randf_range(0.9, 1.7)
		if placed >= 7 or absf(spot.y) < 2.8 + radius or not _on_land(spot) or _near_spine(spot):
			continue
		placed += 1
		facet(Vector3(spot.x, 0.02, spot.y), Vector3(radius * 2.0 + 0.3, 0.03, radius * 1.6 + 0.3), Color("#7f9a6a"), 10, i)
		facet(Vector3(spot.x, 0.035, spot.y), Vector3(radius * 2.0, 0.03, radius * 1.6), Color("#2f6f73"), 10, i)
		for r in 5:
			var a := r * TAU / 5.0 + i
			var base := Vector3(spot.x + cos(a) * radius * 1.05, 0, spot.y + sin(a) * radius * 0.85)
			for blade in 3:
				var reed := facet(base + Vector3(blade * 0.09, 0.45 + blade * 0.08, 0), Vector3(0.05, 0.9 + blade * 0.16, 0.05),
					Color("#8a9a52") if blade % 2 == 0 else Color("#b7a35d"), 4, 0)
				reed.rotation.z = (blade - 1) * 0.12
	var lamp := _glow(Color("#ffd27a"))
	for x in range(-19, 30, 4):
		for z: float in [-1.95, 1.95]:
			var spot := Vector2(x + (0.0 if z > 0 else 2.0), z)
			if not _on_land(spot) or (spot.x > 27.5):
				continue
			facet(Vector3(spot.x, 0.6, spot.y), Vector3(0.08, 1.2, 0.08), TIMBER, 6, 0)
			facet(Vector3(spot.x, 1.3, spot.y), Vector3(0.24, 0.26, 0.24), Color("#ffd27a"), 6, 0).material_override = lamp
	var shrine := Vector3(24.6, 0, -4.6)
	var teal := Color("#2f5d63")
	facet(shrine + Vector3(0, 0.3, 0), Vector3(1.9, 0.6, 1.9), Color("#6f7d63"), 8, 0)
	for tier in 3:
		var y := 0.6 + tier * 1.45
		var width := 1.35 - tier * 0.22
		facet(shrine + Vector3(0, y + 0.45, 0), Vector3(width * 0.62, 0.9, width * 0.62), Color("#ffd27a"), 8, 0).material_override = lamp
		facet(shrine + Vector3(0, y + 1.08, 0), Vector3(width * 1.25, 0.32, width * 1.25), teal, 8, tier * 0.2)
	facet(shrine + Vector3(0, 5.25, 0), Vector3(0.16, 0.8, 0.16), Color("#d9b46a"), 6, 0)

## Keeps decoration off the shared play spine: the lane, both chalk gaps and the dock.
func _near_spine(spot: Vector2) -> bool:
	return absf(spot.y) < 2.2 or (absf(spot.x) < 3.6 or absf(spot.x - 15.0) < 3.6) and absf(spot.y) < 4.0 or spot.x > 27.0 and absf(spot.y) < 3.5

func _glow(color: Color) -> StandardMaterial3D:
	var glow := StandardMaterial3D.new()
	glow.albedo_color = color
	glow.emission_enabled = true
	glow.emission = color
	glow.emission_energy_multiplier = 1.8
	return glow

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
			cloud.gi_mode = GeometryInstance3D.GI_MODE_DISABLED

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
	if block_mesh == null:
		block_mesh = _chamfered_block()
	return mesh_at(block_mesh, p, size, color)

func _chamfered_block() -> ArrayMesh:
	var profile := [
		Vector2(-0.43, -0.5), Vector2(0.43, -0.5), Vector2(0.5, -0.43), Vector2(0.5, 0.43),
		Vector2(0.43, 0.5), Vector2(-0.43, 0.5), Vector2(-0.5, 0.43), Vector2(-0.5, -0.43)
	]
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var height: Array[float] = [-0.50, -0.43, 0.43, 0.50]
	var radius: Array[float] = [0.85, 1.0, 1.0, 0.85]
	for i in profile.size():
		var a: Vector2 = profile[i]
		var b: Vector2 = profile[(i + 1) % profile.size()]
		var out := Vector3(b.y - a.y, 0, a.x - b.x).normalized()
		for band in 3:
			var face := (out + Vector3.UP * (band - 1) * 0.82).normalized()
			_box_face(surface, _at(a * radius[band], height[band]), _at(b * radius[band], height[band]),
				_at(b * radius[band + 1], height[band + 1]), _at(a * radius[band + 1], height[band + 1]), face)
		for plane in [0, 3]:
			var normal := Vector3.UP if plane == 3 else Vector3.DOWN
			var cap: float = height[plane]
			for point in [Vector2.ZERO, a * radius[plane], b * radius[plane]]:
				surface.set_uv(point + Vector2(0.5, 0.5))
				_corner(surface, _at(point, cap), normal, Color.WHITE)
	return surface.commit()

func _box_face(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, normal: Vector3) -> void:
	var points := [a, b, c, d]
	var uvs := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
	for index in [0, 1, 2, 0, 2, 3]:
		surface.set_uv(uvs[index])
		_corner(surface, points[index], normal, Color.WHITE)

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
	instance.gi_mode = GeometryInstance3D.GI_MODE_STATIC
	instance.position = p
	instance.scale = dimensions
	add_child(instance)
	return instance

func material(color: Color) -> Material:
	if not materials.has(color):
		var mat := ShaderMaterial.new()
		mat.shader = SURFACE
		mat.set_shader_parameter("pigment", color)
		materials[color] = mat
	return materials[color]
