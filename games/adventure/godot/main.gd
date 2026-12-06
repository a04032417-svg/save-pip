extends Node3D
# Look test: builds a meadow from CC0 Poly Haven assets at runtime (assets/ph/<id>/...) and lets
# Movie Maker write frames, so the visual quality of Godot's Forward+ renderer can be judged from CI.
const PH := "res://assets/ph/"

func tex(path: String) -> Texture2D:
	var img := Image.load_from_file(ProjectSettings.globalize_path(path))
	if img == null: push_error("missing " + path); return null
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

func first(dir: String, needle: String) -> String:
	var d := DirAccess.open(dir)
	if d == null: return ""
	for f in d.get_files():
		if f.findn(needle) >= 0: return dir + "/" + f
	return ""

func gltf(path: String) -> Node3D:
	var doc := GLTFDocument.new(); var st := GLTFState.new()
	if doc.append_from_file(ProjectSettings.globalize_path(path), st) != OK: push_error("gltf " + path); return Node3D.new()
	return doc.generate_scene(st)

func _ready() -> void:
	# sky + light
	var env := Environment.new()
	var sky_mat := PanoramaSkyMaterial.new(); sky_mat.panorama = tex(first(PH + "meadow_2", ".hdr"))
	var sky := Sky.new(); sky.sky_material = sky_mat; sky.radiance_size = Sky.RADIANCE_SIZE_256
	env.background_mode = Environment.BG_SKY; env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY; env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX; env.tonemap_exposure = 1.0
	env.sdfgi_enabled = true; env.ssao_enabled = true; env.ssil_enabled = true; env.ssr_enabled = true
	env.glow_enabled = true; env.glow_intensity = 0.35
	env.volumetric_fog_enabled = true; env.volumetric_fog_density = 0.0025; env.volumetric_fog_albedo = Color(0.9, 0.95, 1.0)
	env.adjustment_enabled = true; env.adjustment_saturation = 1.05; env.adjustment_contrast = 1.05
	var we := WorldEnvironment.new(); we.environment = env; add_child(we)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-28, -35, 0); sun.light_energy = 2.2
	sun.light_color = Color(1.0, 0.95, 0.86); sun.shadow_enabled = true; sun.light_angular_distance = 0.6
	sun.directional_shadow_max_distance = 60; add_child(sun)
	# ground
	var gm := StandardMaterial3D.new(); var g := PH + "aerial_grass_rock/textures"
	gm.albedo_texture = tex(first(g, "_diff")); gm.normal_enabled = true; gm.normal_texture = tex(first(g, "nor_gl"))
	gm.roughness_texture = tex(first(g, "_rough")); gm.uv1_scale = Vector3(60, 60, 1); gm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var plane := PlaneMesh.new(); plane.size = Vector2(160, 160); plane.subdivide_width = 64; plane.subdivide_depth = 64
	var ground := MeshInstance3D.new(); ground.mesh = plane; ground.material_override = gm; add_child(ground)
	# props
	var rng := RandomNumberGenerator.new(); rng.seed = 7
	var spots := [["island_tree_01", Vector3(-9, 0, -18), 1.0], ["tree_small_02", Vector3(7, 0, -14), 1.3], ["island_tree_01", Vector3(18, 0, -30), 1.2],
		["boulder_01", Vector3(3.5, 0, -6), 1.0], ["rock_moss_set_01", Vector3(-4, 0, -5), 1.0], ["shrub_01", Vector3(-2, 0, -9), 1.4], ["shrub_01", Vector3(5, 0, -10), 1.1]]
	for s in spots:
		var f := first(PH + s[0], ".gltf")
		if f == "": continue
		var n := gltf(f); n.position = s[1]; n.scale = Vector3.ONE * s[2]; n.rotation.y = rng.randf() * TAU; add_child(n)
	var df := first(PH + "dandelion_01", ".gltf")
	if df != "":
		for i in 40:
			var d := gltf(df); d.position = Vector3(rng.randf_range(-8, 8), 0, rng.randf_range(-12, -2)); d.rotation.y = rng.randf() * TAU; add_child(d)
	var cam := Camera3D.new(); cam.position = Vector3(0, 1.4, 2.5); cam.rotation_degrees = Vector3(-4, 0, 0); cam.fov = 55
	var ca := CameraAttributesPractical.new(); ca.dof_blur_far_enabled = true; ca.dof_blur_far_distance = 35; ca.dof_blur_amount = 0.06
	cam.attributes = ca; add_child(cam); cam.make_current()
