extends Node3D

const COVER := preload("res://m2/ground_cover.gdshader")
const KENNEY_GRASS := preload("res://assets/kenney/grass-small.glb")
const SURFACE := preload("res://m2/surface.gdshader")

func scatter(outlines: Array[PackedVector2Array], desktop: bool) -> void:
	var random := RandomNumberGenerator.new()
	random.seed = 57129
	var grass_random := RandomNumberGenerator.new()
	grass_random.seed = 57130
	var neighbors_per_clump := 3 if desktop else 2
	var grass: Array[Transform3D] = []
	var ferns: Array[Transform3D] = []
	var tufts: Array[Transform3D] = []
	var stone: Array[Transform3D] = []
	for attempt in (3400 if desktop else 1900):
		var p := Vector2(random.randf_range(-22.4, 31), random.randf_range(-9.1, 8.7))
		if absf(p.y) < 1.68 or not _contains(outlines, p):
			continue
		var cluster := sin(p.x * 1.25 + p.y * 0.35) * sin(p.y * 1.87 - p.x * 0.35)
		if random.randf() < 0.33 - cluster * 0.44:
			continue
		var size := random.randf_range(0.50, 1.37)
		var transform := Transform3D(Basis(Vector3.UP, random.randf() * TAU).scaled(Vector3.ONE * size),
			Vector3(p.x, 0.016, p.y))
		if attempt % 23 == 0 and absf(p.y) > 2.05:
			ferns.append(transform)
		elif attempt % 9 == 0:
			stone.append(transform)
		elif attempt % 7 == 0:
			tufts.append(transform.scaled_local(Vector3.ONE * 1.7))
		else:
			grass.append(transform)
			# Add nearby blades without moving stones, ferns, or the clear route.
			for neighbor in neighbors_per_clump:
				var angle := (float(neighbor) + grass_random.randf_range(0.0, 0.8)) * TAU / neighbors_per_clump
				var point := p + Vector2.from_angle(angle) * grass_random.randf_range(0.14, 0.66)
				if absf(point.y) < 1.68 or not _contains(outlines, point):
					continue
				var blade_size := grass_random.randf_range(0.37, 1.12)
				var blade_yaw := grass_random.randf_range(0.0, TAU)
				var blade_basis := Basis(Vector3.UP, blade_yaw).scaled(Vector3.ONE * blade_size)
				grass.append(Transform3D(blade_basis, Vector3(point.x, 0.016, point.y)))
	for outline in outlines:
		for edge in outline.size():
			var a := outline[edge]
			var b := outline[(edge + 1) % outline.size()]
			var inner := (b - a).orthogonal().normalized()
			for spot in int(a.distance_to(b) * 2.4):
				var point := a.lerp(b, random.randf()) + inner * random.randf_range(0.06, 0.73)
				if not _contains(outlines, point):
					continue
				var size := random.randf_range(0.38, 1.34)
				stone.append(Transform3D(Basis(Vector3.UP, random.randf() * TAU).scaled(Vector3.ONE * size),
					Vector3(point.x, 0.044, point.y)))

	var grass_material := ShaderMaterial.new()
	grass_material.shader = COVER
	grass_material.set_shader_parameter("root_color", Color("#447a40"))
	grass_material.set_shader_parameter("tip_color", Color("#9cbb51"))
	var fern_material := ShaderMaterial.new()
	fern_material.shader = COVER
	fern_material.set_shader_parameter("root_color", Color("#245e49"))
	fern_material.set_shader_parameter("tip_color", Color("#74ac64"))
	var rock_material := ShaderMaterial.new()
	rock_material.shader = SURFACE
	rock_material.set_shader_parameter("pigment", Color("#d2a881"))
	var pebble := SphereMesh.new()
	pebble.radius = 0.123
	pebble.height = 0.108
	pebble.radial_segments = 5
	pebble.rings = 3
	var source := KENNEY_GRASS.instantiate()
	var grass_node := source as MeshInstance3D
	if grass_node == null:
		grass_node = source.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var imported_grass := grass_node.mesh
	source.free()
	_instances("Wind Grass", _grass_mesh(), grass_material, grass, false)
	_instances("Grass Tufts", imported_grass, grass_material, tufts, false)
	_instances("Ferns", _fern_mesh(), fern_material, ferns, desktop)
	_instances("Shore Pebbles", pebble, rock_material, stone, false)

func _grass_mesh() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 6:
		var direction := Vector3(cos(i * 2.399), 0, sin(i * 2.399))
		var root := direction * 0.065
		var side := direction.cross(Vector3.UP) * 0.038
		var mid := root + direction * 0.06 + Vector3.UP * (0.17 + 0.015 * i)
		var tip := root + direction * (0.08 + i * 0.013) + Vector3.UP * (0.26 + i * 0.037)
		_triangle(surface, root - side, root + side, mid + side * 0.53)
		_triangle(surface, root - side, mid + side * 0.53, mid - side * 0.53)
		_triangle(surface, mid - side * 0.53, mid + side * 0.53, tip)
	surface.generate_normals()
	return surface.commit()

func _fern_mesh() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 6:
		var axis := Vector3(cos(i * TAU / 6.0), 0, sin(i * TAU / 6.0))
		var side := axis.cross(Vector3.UP)
		for j in 5:
			var t := (j + 1.0) / 6.0
			var root := axis * 0.57 * t + Vector3.UP * sin(t * 2.03) * 0.46
			var width := 0.21 * sin(t * PI)
			for flip: float in [-1.0, 1.0]:
				var edge := root + side * width * flip + axis * 0.09
				_triangle(surface, root - axis * 0.06, edge, root + axis * 0.084 + Vector3.UP * 0.047)
	surface.generate_normals()
	return surface.commit()

func _triangle(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	surface.add_vertex(a)
	surface.add_vertex(b)
	surface.add_vertex(c)

func _contains(outlines: Array[PackedVector2Array], point: Vector2) -> bool:
	for outline in outlines:
		if Geometry2D.is_point_in_polygon(point, outline):
			return true
	return false

func _instances(label: String, mesh: Mesh, material: Material, transforms: Array[Transform3D], shadows: bool) -> void:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = mesh
	batch.instance_count = transforms.size()
	for index in transforms.size():
		batch.set_instance_transform(index, transforms[index])
	var instance := MultiMeshInstance3D.new()
	instance.name = label
	instance.multimesh = batch
	instance.material_override = material
	instance.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	if not shadows:
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
