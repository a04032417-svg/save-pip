extends RefCounted

const SHORE_BOUNDS := Rect2(-25, -11, 59, 22)
const FIELD_SIZE := Vector2i(232, 88)

static func build(outlines: Array[PackedVector2Array], desktop: bool) -> MeshInstance3D:
	var plane := PlaneMesh.new()
	plane.size = Vector2(360, 360)
	var material := ShaderMaterial.new()
	material.shader = load("res://m2/water_desktop.gdshader" if desktop else "res://m2/water.gdshader")
	material.set_shader_parameter("shore_distance", _shore_field(outlines))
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
	ocean.position = Vector3(5, -1.22, 0)
	return ocean

static func _shore_field(outlines: Array[PackedVector2Array]) -> ImageTexture:
	var waterlines: Array[PackedVector2Array] = []
	for outline in outlines:
		var center := Vector2.ZERO
		for point in outline:
			center += point
		center /= outline.size()
		var waterline := PackedVector2Array()
		for point in outline:
			waterline.append(point + (point - center).normalized() * 0.815)
		waterlines.append(waterline)
	var field := Image.create_empty(FIELD_SIZE.x, FIELD_SIZE.y, false, Image.FORMAT_R8)
	for y in FIELD_SIZE.y:
		for x in FIELD_SIZE.x:
			var uv := (Vector2(x, y) + Vector2(0.5, 0.5)) / Vector2(FIELD_SIZE)
			var point := SHORE_BOUNDS.position + uv * SHORE_BOUNDS.size
			var distance_squared := 49.0
			for outline in waterlines:
				for edge in outline.size():
					var nearest := Geometry2D.get_closest_point_to_segment(point, outline[edge], outline[(edge + 1) % outline.size()])
					distance_squared = minf(distance_squared, nearest.distance_squared_to(point))
			field.set_pixel(x, y, Color(sqrt(distance_squared) / 7.0, 0, 0))
	return ImageTexture.create_from_image(field)
