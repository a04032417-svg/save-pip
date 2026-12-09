extends Node3D

const COVER := preload("res://m2/ground_cover.gdshader")
const SURFACE := preload("res://m2/surface.gdshader")

func scatter(outlines: Array[PackedVector2Array], desktop: bool) -> void:
	var random := RandomNumberGenerator.new()
	random.seed = 57129
	var verge := FastNoiseLite.new()
	verge.seed = 57130
	verge.frequency = 0.33
	var grass: Array[Transform3D] = []
	var ferns: Array[Transform3D] = []
	var tufts: Array[Transform3D] = []
	var stone: Array[Transform3D] = []
	for attempt in (1120 if desktop else 660):
		var p := Vector2(random.randf_range(-22.4, 31), random.randf_range(-9.1, 8.7))
		if not _in_meadow(outlines, p, verge):
			continue
		var size := random.randf_range(0.63, 1.48)
		var yaw := random.randf_range(0.0, TAU)
		var transform := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * size), Vector3(p.x, 0.016, p.y))
		if attempt % 6 == 0:
			ferns.append(transform)
		elif attempt % 5 == 0:
			tufts.append(transform)
		elif attempt % 11 == 0:
			stone.append(transform)
		else:
			var footprint := Vector2(random.randf_range(0.36, 1.18), random.randf_range(0.26, 0.72))
			var blades := random.randi_range(12, 28) if desktop else random.randi_range(7, 16)
			for blade in blades:
				var offset := Vector2.from_angle(random.randf_range(0.0, TAU)) * sqrt(random.randf())
				var point := p + (offset * footprint).rotated(yaw)
				if not _in_meadow(outlines, point, verge):
					continue
				var height := size * lerpf(1.08, 0.42, offset.length()) * random.randf_range(0.64, 1.30)
				var spread := random.randf_range(0.50, 1.21)
				var blade_basis := Basis(Vector3.UP, random.randf_range(0.0, TAU))
				blade_basis = blade_basis.scaled_local(Vector3(spread, height, spread))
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
	var noise := FastNoiseLite.new()
	noise.seed = 51283
	noise.frequency = 1.7
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 18
	sphere.rings = 11
	var template := sphere.get_mesh_arrays()
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var palette := [Color("#256e44"), Color("#357f43"), Color("#499443"), Color("#70aa48")]
	for cluster in 16:
		var angle := cluster * 2.399
		var tier := cluster / 5.0
		var radius := 0.88 - 0.13 * tier
		var center := Vector3(cos(angle) * radius, 0.04 + 0.34 * tier, sin(angle) * radius)
		var size := Vector3(random.randf_range(0.53, 0.84), random.randf_range(0.46, 0.72),
			random.randf_range(0.56, 0.83))
		if cluster == 15:
			center = Vector3(0, 0.56, 0)
			size = Vector3(1.04, 0.86, 1.04)
		var tint: Color = palette[mini(int(tier) + cluster % 2, palette.size() - 1)]
		var offset := vertices.size()
		for axis: Vector3 in template[Mesh.ARRAY_VERTEX]:
			var p := center + axis * size
			var swell := noise.get_noise_3dv(p * 1.4) * 0.23 + noise.get_noise_3dv(p * 4.1) * 0.07
			vertices.append(p + axis * swell)
			normals.append((axis / size + Vector3.UP * 0.24).normalized())
			colors.append(tint.lerp(Color("#82b54e"), smoothstep(0.35, 1.85, p.y) * 0.38))
		for index: int in template[Mesh.ARRAY_INDEX]:
			indices.append(offset + index)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var crown := ArrayMesh.new()
	crown.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var material := ShaderMaterial.new()
	material.shader = preload("res://m2/canopy.gdshader")
	crown.surface_set_material(0, material)
	return crown

func _understory_mesh() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 9:
		var angle := i * 2.399
		var direction := Vector3(cos(angle), 0.24 + 0.064 * i, sin(angle)).normalized()
		_leaf(surface, Vector3.UP * 0.018, direction, 0.22 + 0.027 * (i % 5), Color.WHITE)
	return surface.commit()

static func _leaf(surface: SurfaceTool, root: Vector3, axis: Vector3, length: float, tint: Color) -> void:
	var side := axis.cross(Vector3.UP).normalized() * length * 0.25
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
		var mid := root + direction * 0.09 + Vector3.UP * (0.15 + 0.017 * i)
		var tip := root + direction * (0.19 + i * 0.015) + Vector3.UP * (0.22 + i * 0.043)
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

func _in_meadow(outlines: Array[PackedVector2Array], point: Vector2, verge: FastNoiseLite) -> bool:
	var drift := verge.get_noise_1d(point.x * 2.1)
	var clear_width := 1.42 + verge.get_noise_1d(point.x + 38.0) * 0.62
	return absf(point.y - drift * 0.46) > clear_width and _contains(outlines, point)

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
