extends RefCounted

const WATER_HEIGHT := -1.22
const SHORE_BOUNDS := Rect2(-45, -30, 99, 59)
const FIELD_SIZE := Vector2i(512, 304)
const SHORE_RANGE := 7.0

static func build(outlines: Array[PackedVector2Array], offshore: Array[PackedVector2Array], desktop: bool) -> MeshInstance3D:
	var plane := PlaneMesh.new()
	plane.size = Vector2(360, 360)
	var material := ShaderMaterial.new()
	material.shader = load("res://art/craft_water.gdshader") # Gemini's Chalk-Pop Craft sea
	material.set_shader_parameter("ocean", load("res://art/gemini/ground/ocean.png"))
	material.set_shader_parameter("shore_distance", _shore_field(outlines, offshore))
	material.set_shader_parameter("shore_bounds", Vector4(SHORE_BOUNDS.position.x, SHORE_BOUNDS.position.y,
		SHORE_BOUNDS.size.x, SHORE_BOUNDS.size.y))
	var noise := FastNoiseLite.new()
	noise.frequency = 0.032
	noise.fractal_octaves = 2
	var waves := NoiseTexture2D.new()
	waves.width = 128
	waves.height = 128
	waves.seamless = true
	waves.as_normal_map = true
	waves.bump_strength = 4.0
	waves.noise = noise
	material.set_shader_parameter("waves_normal", waves)
	var ocean := MeshInstance3D.new()
	ocean.name = "TidalWater"
	ocean.mesh = plane
	ocean.material_override = material
	ocean.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ocean.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	ocean.position = Vector3(5, WATER_HEIGHT, 0)
	return ocean

static func _shore_field(outlines: Array[PackedVector2Array], offshore: Array[PackedVector2Array]) -> ImageTexture:
	var waterlines := offshore.duplicate()
	for outline in outlines:
		var center := Vector2.ZERO
		for point in outline:
			center += point
		center /= outline.size()
		var waterline := PackedVector2Array()
		for point in outline:
			waterline.append(point + (point - center).normalized() * 0.815)
		waterlines.append(waterline)
	var bounds: Array[Rect2] = []
	for outline in waterlines:
		var rect := Rect2(outline[0], Vector2.ZERO)
		for point in outline:
			rect = rect.expand(point)
		bounds.append(rect.grow(SHORE_RANGE))
	var field := Image.create_empty(FIELD_SIZE.x, FIELD_SIZE.y, false, Image.FORMAT_R8)
	for y in FIELD_SIZE.y:
		for x in FIELD_SIZE.x:
			var uv := (Vector2(x, y) + Vector2(0.5, 0.5)) / Vector2(FIELD_SIZE)
			var point := SHORE_BOUNDS.position + uv * SHORE_BOUNDS.size
			var distance_squared := SHORE_RANGE * SHORE_RANGE
			for i in waterlines.size():
				if not bounds[i].has_point(point):
					continue
				var outline: PackedVector2Array = waterlines[i]
				for edge in outline.size():
					var nearest := Geometry2D.get_closest_point_to_segment(point, outline[edge], outline[(edge + 1) % outline.size()])
					distance_squared = minf(distance_squared, nearest.distance_squared_to(point))
			field.set_pixel(x, y, Color(sqrt(distance_squared) / SHORE_RANGE, 0, 0))
	return ImageTexture.create_from_image(field)

static func rock_waterline(parts: Array[MeshInstance3D]) -> PackedVector2Array:
	var points := PackedVector2Array()
	for part in parts:
		var mesh := part.mesh as CylinderMesh
		var height := (WATER_HEIGHT - part.position.y) / part.scale.y + 0.5
		if height < 0.0 or height > 1.0:
			continue
		var radius := lerpf(mesh.bottom_radius, mesh.top_radius, height)
		for i in mesh.radial_segments:
			var angle := TAU * i / mesh.radial_segments
			var point := part.transform * Vector3(sin(angle) * radius, height - 0.5, cos(angle) * radius)
			points.append(Vector2(point.x, point.z))
	var hull := Geometry2D.convex_hull(points)
	hull.resize(hull.size() - 1)
	return hull
