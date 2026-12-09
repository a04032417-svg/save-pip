extends Node3D

const COVER := preload("res://m2/ground_cover.gdshader")
const SURFACE := preload("res://m2/surface.gdshader")

func scatter(outlines: Array[PackedVector2Array], desktop: bool) -> void:
	var random := RandomNumberGenerator.new()
	random.seed = 57129
	var grass_random := RandomNumberGenerator.new()
	grass_random.seed = 57130
	var neighbors_per_clump := 4 if desktop else 2
	var grass: Array[Transform3D] = []
	var ferns: Array[Transform3D] = []
	var tufts: Array[Transform3D] = []
	var stone: Array[Transform3D] = []
	for attempt in (5100 if desktop else 2500):
		var p := Vector2(random.randf_range(-22.4, 31), random.randf_range(-9.1, 8.7))
		if absf(p.y) < 1.68 or not _contains(outlines, p):
			continue
		var cluster := sin(p.x * 1.25 + p.y * 0.35) * sin(p.y * 1.87 - p.x * 0.35)
		if random.randf() < 0.24 - cluster * 0.42:
			continue
		var size := random.randf_range(0.50, 1.37)
		var transform := Transform3D(Basis(Vector3.UP, random.randf() * TAU).scaled(Vector3.ONE * size),
			Vector3(p.x, 0.016, p.y))
		if attempt % 23 == 0 and absf(p.y) > 2.05:
			ferns.append(transform)
		elif attempt % 9 == 0:
			stone.append(transform)
		elif attempt % 7 == 0:
			tufts.append(transform)
		else:
			grass.append(transform)
			# Add nearby blades without moving stones, ferns, or the clear route.
			for neighbor in neighbors_per_clump:
				var angle := (float(neighbor) + grass_random.randf_range(0.0, 0.8)) * TAU / neighbors_per_clump
				var point := p + Vector2.from_angle(angle) * grass_random.randf_range(0.14, 0.66)
				if absf(point.y) < 1.68 or not _contains(outlines, point):
					continue
				var blade_size := grass_random.randf_range(0.29, 0.91)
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
	var understory := ShaderMaterial.new()
	understory.shader = COVER
	understory.set_shader_parameter("root_color", Color("#276847"))
	understory.set_shader_parameter("tip_color", Color("#73aa51"))
	_instances("Wind Grass", _grass_mesh(), grass_material, grass, false)
	_instances("Broadleaf Ground Cover", _understory_mesh(), understory, tufts, false)
	_instances("Ferns", _fern_mesh(), fern_material, ferns, desktop)
	_instances("Shore Pebbles", pebble, rock_material, stone, false)

static func make_canopy() -> ArrayMesh:
	var random := RandomNumberGenerator.new()
	random.seed = 51282
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var colors := [Color("#126447"), Color("#207b4a"), Color("#3b8d43"), Color("#569d41"), Color("#75aa47")]
	for spray in 17:
		var heading := spray * 2.399
		var radius := 0.43 + 0.58 * sin(float(spray) / 16.0 * PI)
		var center := Vector3(cos(heading) * radius, 0.03 + spray * 0.079, sin(heading) * radius)
		for i in 36:
			var outward := Vector3(random.randf_range(-1.0, 1.0), random.randf_range(-0.52, 0.92),
				random.randf_range(-1.0, 1.0)).normalized()
			var root := center + outward * random.randf_range(0.03, 0.44)
			var direction := (outward + Vector3.UP * 0.35 + center.slide(Vector3.UP) * 0.40).normalized()
			var length := random.randf_range(0.30, 0.68)
			var color: Color = colors[clampi(int(root.y * 2.1) + random.randi_range(0, 2), 0, 4)]
			_leaf(surface, root, direction, length, color, 0.30)
	var material := ShaderMaterial.new()
	material.shader = preload("res://m2/canopy.gdshader")
	surface.set_material(material)
	return surface.commit()

func _understory_mesh() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 9:
		var angle := i * 2.399
		var direction := Vector3(cos(angle), 0.24 + 0.064 * i, sin(angle)).normalized()
		_leaf(surface, Vector3.UP * 0.018, direction, 0.22 + 0.027 * (i % 5), Color.WHITE)
	return surface.commit()

static func _leaf(surface: SurfaceTool, root: Vector3, axis: Vector3, length: float, tint: Color, width: float = 0.25) -> void:
	var side := axis.cross(Vector3.UP).normalized() * length * width
	var center := root + axis * length * 0.49
	var ridge := center + Vector3.UP * length * 0.11
	var tip := root + axis * length
	var normal := (Vector3.UP + axis * 0.55).normalized()
	for sign: float in [-1.0, 1.0]:
		var edge := center + side * sign
		surface.set_normal((normal + side.normalized() * sign * 0.39).normalized())
		for point in [root, edge, ridge, ridge, edge, tip]:
			surface.set_color(tint.darkened(0.25) if point == root or point == edge else tint)
			surface.add_vertex(point)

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
