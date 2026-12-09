extends Node3D
# Look test v2: rolling terrain, scanned grass clumps (thousands, MultiMesh), flowers, trees, rocks, golden-hour light.
# Built at runtime from CC0 Poly Haven assets (assets/ph/<id>/...); Movie Maker writes the frames in CI.
const PH := "res://assets/ph/"
var noise := FastNoiseLite.new()
var rng := RandomNumberGenerator.new()

func tex(path: String) -> Texture2D:
	if path == "": return null
	var img := Image.load_from_file(ProjectSettings.globalize_path(path))
	if img == null: push_error("missing " + path); return null
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

func first(dir: String, needle: String) -> String:
	for sub in ["", "/textures"]:
		var d := DirAccess.open(dir + sub)
		if d == null: continue
		for f in d.get_files():
			if f.findn(needle) >= 0: return dir + sub + "/" + f
	return ""

func gltf(id: String) -> Node3D:
	var f := first(PH + id, ".gltf")
	if f == "": push_warning("no model " + id); return null
	var doc := GLTFDocument.new(); var st := GLTFState.new()
	if doc.append_from_file(ProjectSettings.globalize_path(f), st) != OK: return null
	return doc.generate_scene(st)

func meshes_of(n: Node, out: Array) -> void:
	if n is MeshInstance3D: out.append(n)
	for c in n.get_children(): meshes_of(c, out)

func h(x: float, z: float) -> float:
	var hills := noise.get_noise_2d(x, z) * 3.2
	var flat := clampf((Vector2(x, z - 4.0).length() - 6.0) / 14.0, 0.0, 1.0)  # keep the play area near the camera gentle
	return hills * flat - 0.15

func terrain(size: float, n: int) -> MeshInstance3D:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var step := size / n
	for j in n:
		for i in n:
			var x0 := -size / 2 + i * step; var z0 := -size + 20 + j * step
			var q := [Vector2(x0, z0), Vector2(x0 + step, z0), Vector2(x0, z0 + step), Vector2(x0 + step, z0 + step)]
			for idx in [0, 1, 2, 1, 3, 2]:
				var p: Vector2 = q[idx]; st.set_uv(p * 0.25); st.add_vertex(Vector3(p.x, h(p.x, p.y), p.y))
	st.generate_normals(); st.generate_tangents()
	var mi := MeshInstance3D.new(); mi.mesh = st.commit(); return mi

func scatter(id: String, count: int, radius: float, center: Vector3, smin: float, smax: float, vis: float) -> void:
	var src := gltf(id)
	if src == null: return
	var ms: Array = []; meshes_of(src, ms)
	for m in ms:
		var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.mesh = m.mesh; mm.instance_count = count
		for k in count:
			var r := radius * sqrt(rng.randf()); var a := rng.randf() * TAU
			var x := center.x + cos(a) * r; var z := center.z + sin(a) * r
			var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(smin, smax))
			mm.set_instance_transform(k, Transform3D(b * m.transform.basis, Vector3(x, h(x, z), z)))
		var inst := MultiMeshInstance3D.new(); inst.multimesh = mm; inst.visibility_range_end = vis
		inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON; add_child(inst)

func place(id: String, pos: Vector3, s: float) -> void:
	var n := gltf(id)
	if n == null: return
	n.position = Vector3(pos.x, h(pos.x, pos.z), pos.z); n.scale = Vector3.ONE * s; n.rotation.y = rng.randf() * TAU; add_child(n)

func _ready() -> void:
	rng.seed = 11; noise.seed = 3; noise.frequency = 0.018; noise.fractal_octaves = 4
	var env := Environment.new()
	var sky_mat := PanoramaSkyMaterial.new(); sky_mat.panorama = tex(first(PH + "meadow_2", ".hdr"))
	var sky := Sky.new(); sky.sky_material = sky_mat; sky.radiance_size = Sky.RADIANCE_SIZE_256
	env.background_mode = Environment.BG_SKY; env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY; env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.ambient_light_sky_contribution = 1.0; env.ambient_light_energy = 1.4
	env.tonemap_mode = Environment.TONE_MAPPER_AGX; env.tonemap_exposure = 0.95
	env.sdfgi_enabled = true; env.ssao_enabled = true; env.ssao_intensity = 1.0; env.ssil_enabled = true
	env.glow_enabled = true; env.glow_intensity = 0.3; env.glow_bloom = 0.05
	env.volumetric_fog_enabled = true; env.volumetric_fog_density = 0.004; env.volumetric_fog_albedo = Color(1.0, 0.93, 0.82)
	env.volumetric_fog_sky_affect = 0.15
	env.adjustment_enabled = true; env.adjustment_saturation = 0.95; env.adjustment_contrast = 1.06
	var we := WorldEnvironment.new(); we.environment = env; add_child(we)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-30, 40, 0); sun.light_energy = 2.4
	sun.light_color = Color(1.0, 0.86, 0.68); sun.shadow_enabled = true; sun.light_angular_distance = 0.5
	sun.light_volumetric_fog_energy = 1.4; sun.directional_shadow_max_distance = 45; add_child(sun)
	# ground
	var gm := ShaderMaterial.new(); gm.shader = load("res://ground.gdshader")
	var A := PH + "leafy_grass"; var B := PH + "sparse_grass"
	if first(A, "_diff") == "": A = PH + "aerial_grass_rock"
	if first(B, "_diff") == "": B = PH + "forrest_ground_01"
	gm.set_shader_parameter("alb_a", tex(first(A, "_diff"))); gm.set_shader_parameter("nrm_a", tex(first(A, "nor_gl")))
	gm.set_shader_parameter("alb_b", tex(first(B, "_diff"))); gm.set_shader_parameter("nrm_b", tex(first(B, "nor_gl")))
	var nt := NoiseTexture2D.new(); nt.noise = FastNoiseLite.new(); nt.seamless = true; nt.width = 512; nt.height = 512
	gm.set_shader_parameter("macro", nt)
	var t := terrain(220.0, 220); t.material_override = gm; add_child(t)
	# vegetation (instanced scans)
	scatter("grass_medium_01", 9000, 26.0, Vector3(0, 0, -10), 0.8, 1.4, 40.0)
	scatter("grass_medium_02", 6000, 26.0, Vector3(0, 0, -10), 0.8, 1.3, 40.0)
	scatter("grass_bermuda_01", 6000, 14.0, Vector3(0, 0, -3), 0.9, 1.3, 25.0)
	scatter("flower_gazania", 350, 18.0, Vector3(0, 0, -8), 0.8, 1.2, 30.0)
	scatter("flower_ursinia", 350, 18.0, Vector3(0, 0, -8), 0.8, 1.2, 30.0)
	scatter("fern_02", 60, 22.0, Vector3(-6, 0, -16), 0.8, 1.2, 40.0)
	scatter("nettle_plant", 50, 20.0, Vector3(6, 0, -14), 0.8, 1.1, 40.0)
	for p in [[ "island_tree_01", Vector3(-11, 0, -22), 1.1], ["tree_small_02", Vector3(9, 0, -17), 1.4], ["island_tree_01", Vector3(22, 0, -38), 1.3],
			["island_tree_01", Vector3(-26, 0, -45), 1.5], ["boulder_01", Vector3(4.5, 0, -7), 1.0], ["rock_moss_set_01", Vector3(-4.5, 0, -6), 0.9],
			["shrub_01", Vector3(-2.5, 0, -11), 1.3], ["shrub_01", Vector3(6.5, 0, -12), 1.0]]:
		place(p[0], p[1], p[2])
	# third-person framing: low camera behind where the hero will stand
	var cam := Camera3D.new(); cam.position = Vector3(0.6, h(0.6, 1.8) + 1.25, 1.8); cam.rotation_degrees = Vector3(-6, 8, 0); cam.fov = 50
	var ca := CameraAttributesPractical.new(); ca.dof_blur_far_enabled = true; ca.dof_blur_far_distance = 40; ca.dof_blur_far_transition = 25; ca.dof_blur_amount = 0.05
	cam.attributes = ca; add_child(cam); cam.make_current()
