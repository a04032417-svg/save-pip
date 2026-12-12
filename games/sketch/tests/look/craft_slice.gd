extends SceneTree
## In-engine check of Gemini's Chalk-Pop Craft assets (art/gemini/*), assembled per art/ART_BIBLE.md.
## godot --path . --resolution 1344x756 --script res://tests/look/craft_slice.gd -- --shot <png> [--ar]

const G := "res://art/gemini/"
const NAVY := Color("#1D2440")
const CORAL := Color("#FF4B72")
const CYAN := Color("#00E5FF")
const GOLD := Color("#FFC72C")
const CHALK := Color("#FFF7E6")
const DIRS := ["S", "SE", "E", "NE", "N", "NW", "W", "SW"]

var shot := ""
var arabic := false
var frames := 0
var blob: Texture2D

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	for i in args.size():
		if args[i] == "--shot":
			shot = args[i + 1]
		arabic = arabic or args[i] == "--ar"
	var world := Node3D.new()
	root.add_child(world)
	_world(world)
	var hud := CanvasLayer.new()
	root.add_child(hud)
	_hud(hud)

func _process(_delta: float) -> bool:
	frames += 1
	if frames == 8 and shot != "":
		root.get_texture().get_image().save_png(shot)
		print("CRAFT_SHOT ", shot)
		quit()
	return false

static func tex(path: String) -> ImageTexture:
	var image := Image.load_from_file(G + path)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)

static func frame(atlas: String, index: int) -> ImageTexture:
	var image := Image.load_from_file(G + atlas)
	var cell := image.get_width()
	var part := image.get_region(Rect2i(0, index * cell, cell, cell))
	part.generate_mipmaps()
	return ImageTexture.create_from_image(part)

static func cropped(atlas: String, index: int) -> ImageTexture:
	var image := Image.load_from_file(G + atlas)
	var cell := image.get_width()
	var part := image.get_region(Rect2i(0, index * cell, cell, cell))
	part = part.get_region(part.get_used_rect())
	return ImageTexture.create_from_image(part)

static func flat(texture: Texture2D, color := Color.WHITE, tile := 1.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_texture = texture
	mat.albedo_color = color
	mat.uv1_scale = Vector3(tile, tile, 1)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return mat

func sprite(parent: Node3D, texture: Texture2D, height: float, pos: Vector3, flip := false) -> Sprite3D:
	var node := Sprite3D.new()
	node.texture = texture
	node.pixel_size = height / texture.get_height()
	node.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	node.shaded = false
	node.alpha_cut = SpriteBase3D.ALPHA_CUT_OPAQUE_PREPASS
	node.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	node.offset = Vector2(0, texture.get_height() * 0.5 - 8)
	node.flip_h = flip
	node.position = pos
	parent.add_child(node)
	# blob shadow
	var shadow := MeshInstance3D.new()
	var quad := PlaneMesh.new()
	quad.size = Vector2(height * 0.62, height * 0.3)
	shadow.mesh = quad
	var mat := flat(blob, Color(0.05, 0.07, 0.15, 0.55))
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shadow.material_override = mat
	shadow.position = Vector3(pos.x, pos.y + 0.03 if pos.y < 0.5 else 0.0, pos.z)
	if pos.y < 0.5:
		parent.add_child(shadow)
	return node

func island(parent: Node3D, pos: Vector3, radius: float, height := 1.6, seed := 1) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var n := 22
	var rim: Array[Vector2] = []
	var phase := rng.randf() * TAU
	for i in n:
		var a := TAU * i / n
		var r := radius * (1.0 + 0.12 * sin(a * 3.0 + phase) + 0.06 * sin(a * 5.0 + phase * 2.0) + rng.randf_range(-0.03, 0.03))
		rim.append(Vector2(cos(a), sin(a)) * r)
	var top := SurfaceTool.new()
	top.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in n:
		var a := rim[i]
		var b := rim[(i + 1) % n]
		for v: Vector2 in [Vector2.ZERO, b, a]:
			top.set_uv(v * 0.2)
			top.add_vertex(Vector3(v.x, 0.0, v.y))
	var top_node := MeshInstance3D.new()
	top_node.mesh = top.commit()
	top_node.material_override = flat(tex("ground/grass.png"))
	(top_node.material_override as StandardMaterial3D).cull_mode = BaseMaterial3D.CULL_DISABLED
	top_node.position = pos + Vector3(0, 0.1, 0)
	parent.add_child(top_node)
	# cliff: Gemini's papercraft rock band wrapped around the rim
	var side := SurfaceTool.new()
	side.begin(Mesh.PRIMITIVE_TRIANGLES)
	var around := 0.0
	var per := height * 1095.0 / 208.0
	for i in n:
		var a: Vector2 = rim[i]
		var b: Vector2 = rim[(i + 1) % n]
		var u0 := around / per
		around += a.distance_to(b)
		var u1 := around / per
		var bottom := 0.93
		for c: Array in [[a, 0.1, u0, 0.0], [b, 0.1, u1, 0.0], [b * bottom, -height, u1, 1.0], [a, 0.1, u0, 0.0], [b * bottom, -height, u1, 1.0], [a * bottom, -height, u0, 1.0]]:
			var v: Vector2 = c[0]
			side.set_uv(Vector2(c[2], c[3]))
			side.add_vertex(Vector3(v.x, c[1], v.y))
	var side_node := MeshInstance3D.new()
	side_node.mesh = side.commit()
	var rock := flat(tex("ground/cliff.png"))
	rock.cull_mode = BaseMaterial3D.CULL_DISABLED
	side_node.material_override = rock
	side_node.position = pos
	parent.add_child(side_node)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	# dark ink rim line around the grass, papercraft cut edge
	var ink := SurfaceTool.new()
	ink.begin(Mesh.PRIMITIVE_TRIANGLES)
	ink.set_color(Color("#2B1E2E"))
	for i in n:
		var a: Vector2 = rim[i]
		var b: Vector2 = rim[(i + 1) % n]
		for v: Vector3 in [Vector3(a.x, 0.11, a.y), Vector3(b.x, 0.11, b.y), Vector3(b.x, 0.0, b.y), Vector3(a.x, 0.11, a.y), Vector3(b.x, 0.0, b.y), Vector3(a.x, 0.0, a.y)]:
			ink.add_vertex(v * Vector3(1.012, 1, 1.012))
	var ink_node := MeshInstance3D.new()
	ink_node.mesh = ink.commit()
	ink_node.material_override = mat
	ink_node.position = pos
	parent.add_child(ink_node)

func strip(parent: Node3D, texture: Texture2D, length: float, width: float, pos: Vector3, yaw: float, glow := 1.0) -> void:
	var node := MeshInstance3D.new()
	var quad := PlaneMesh.new()
	quad.size = Vector2(length, width)
	node.mesh = quad
	var mat := flat(texture, Color(glow, glow, glow))
	mat.uv1_scale = Vector3((length / width) / (texture.get_width() / float(texture.get_height())), 1, 1)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat.alpha_scissor_threshold = 0.4
	node.material_override = mat
	node.position = pos
	node.rotation.y = yaw
	parent.add_child(node)

func plank(parent: Node3D, size: Vector3, pos: Vector3, color: Color, yaw := 0.0) -> void:
	var node := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	node.mesh = box
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	if color.a < 1.0:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	node.material_override = mat
	node.position = pos
	node.rotation.y = yaw
	parent.add_child(node)

func _world(world: Node3D) -> void:
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var radial := GradientTexture2D.new()
	radial.gradient = g
	radial.fill = GradientTexture2D.FILL_RADIAL
	radial.fill_from = Vector2(0.5, 0.5)
	radial.fill_to = Vector2(1.0, 0.5)
	blob = radial
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = NAVY
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.85, 0.85, 0.9)
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, -35, 0)
	sun.light_energy = 0.6
	world.add_child(sun)
	var sea := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(160, 160)
	sea.mesh = plane
	sea.material_override = flat(tex("ground/ocean.png"), Color.WHITE, 14.0)
	sea.position = Vector3(0, -1.0, 0)
	world.add_child(sea)
	island(world, Vector3(-6.2, 0, 1.6), 5.0, 1.6, 3)
	island(world, Vector3(6.4, 0, -2.6), 5.3, 1.6, 7)
	island(world, Vector3(-2.0, 0, -11.5), 3.4, 1.6, 11)
	# sand paths (Gemini's path strip)
	var path_tex := tex("ground/path.png")
	strip(world, path_tex, 7.5, 1.5, Vector3(-5.0, 0.13, 2.1), deg_to_rad(22.0))
	strip(world, path_tex, 7.5, 1.5, Vector3(5.0, 0.13, -2.9), deg_to_rad(22.0))
	# the chalk bridge (Gemini's bridge strip), the brightest thing on screen
	strip(world, tex("ground/bridge.png"), 4.6, 1.9, Vector3(0.0, 0.14, -0.2), deg_to_rad(22.0), 1.18)
	# heroes carrying the chest across
	var heroes := [["knight", 2, Vector3(-1.35, 0.16, 0.35)], ["mage", 1, Vector3(-0.55, 0.16, 0.95)], ["ranger", 1, Vector3(0.35, 0.16, -0.95)], ["smith", 1, Vector3(1.2, 0.16, -0.35)]]
	for h: Array in heroes:
		sprite(world, frame("%s/%s_atlas.png" % [h[0], h[0]], h[1]), 2.0, h[2])
	sprite(world, frame("props/p_atlas.png", 0), 1.2, Vector3(0.0, 1.85, 0.05))
	# props and monsters
	for t: Vector3 in [Vector3(-9.5, 0.14, -0.5), Vector3(-8.0, 0.14, 4.6), Vector3(9.0, 0.14, -5.5), Vector3(10.4, 0.14, 0.4), Vector3(-2.5, 0.14, -12.0)]:
		sprite(world, frame("props/p_atlas.png", 5), 3.6, t)
	for r: Vector3 in [Vector3(-4.0, 0.14, 4.5), Vector3(8.6, 0.14, -2.0)]:
		sprite(world, frame("props/p_atlas.png", 6), 1.4, r)
	for b: Vector3 in [Vector3(-7.6, 0.14, -1.4), Vector3(4.2, 0.14, 1.2)]:
		sprite(world, frame("props/p_atlas.png", 7), 1.1, b)
	sprite(world, frame("props/p_atlas.png", 2), 1.2, Vector3(-3.4, 0.14, 3.6))
	sprite(world, frame("monsters/m_atlas.png", 0), 1.1, Vector3(-4.6, 1.3, 0.4))
	sprite(world, frame("monsters/m_atlas.png", 1), 1.7, Vector3(5.0, 0.14, -5.2))
	sprite(world, frame("props/p_atlas.png", 4), 2.3, Vector3(5.0, 0.14, -5.15))
	sprite(world, frame("monsters/m_atlas.png", 2), 1.5, Vector3(7.6, 0.9, -3.6))
	sprite(world, frame("monsters/m_atlas.png", 3), 1.2, Vector3(7.8, 0.14, 0.8))
	var cam := Camera3D.new()
	cam.fov = 40
	world.add_child(cam)
	cam.look_at_from_position(Vector3(-1.0, 8.0, 9.0), Vector3(0.4, 0.4, -1.4))

func _font(path: String) -> FontFile:
	var font := FontFile.new()
	font.load_dynamic_font(path)
	return font

func _hud(hud: CanvasLayer) -> void:
	var font := _font("res://art/fonts/BalooBhaijaan2-ExtraBold.ttf" if arabic else "res://art/fonts/Fredoka-Bold.ttf")
	var view := Vector2(DisplayServer.window_get_size())
	var frame_box := MarginContainer.new()
	frame_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	frame_box.layout_direction = Control.LAYOUT_DIRECTION_RTL if arabic else Control.LAYOUT_DIRECTION_LTR
	for side in ["left", "right", "top", "bottom"]:
		frame_box.add_theme_constant_override("margin_" + side, 32)
	hud.add_child(frame_box)
	var column := VBoxContainer.new()
	frame_box.add_child(column)
	var top := HBoxContainer.new()
	column.add_child(top)
	var card := PanelContainer.new()
	var panel := StyleBoxTexture.new()
	panel.texture = cropped("ui/ui_atlas.png", 0)
	panel.set_texture_margin_all(26)
	panel.content_margin_left = 30
	panel.content_margin_right = 30
	panel.content_margin_top = 18
	panel.content_margin_bottom = 22
	card.add_theme_stylebox_override("panel", panel)
	card.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var info := VBoxContainer.new()
	info.add_theme_constant_override("separation", -6)
	card.add_child(info)
	info.add_child(_text("خليج الشروق" if arabic else "SUNBREAK COVE", 34, Color("#E0352F"), font))
	info.add_child(_text("احمل الكنز إلى مرسى كاسر المد" if arabic else "Carry treasure to Tidebreak Dock", 21, NAVY, font))
	top.add_child(card)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(gap)
	var tide := HBoxContainer.new()
	tide.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var tide_card := PanelContainer.new()
	tide_card.add_theme_stylebox_override("panel", panel)
	tide_card.add_child(_text("المد  6:00" if arabic else "TIDE  6:00", 30, NAVY, font))
	tide.add_child(tide_card)
	tide.add_child(_icon(frame("ui/ui_atlas.png", 3), 84))
	top.add_child(tide)
	var fill := Control.new()
	fill.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(fill)
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 14)
	column.add_child(bottom)
	var stick := Control.new()
	stick.custom_minimum_size = Vector2(150, 150)
	var ring := _icon(frame("ui/ui_atlas.png", 1), 150)
	ring.modulate = Color(1, 1, 1, 0.55)
	stick.add_child(ring)
	var knob := _icon(frame("ui/ui_atlas.png", 2), 70)
	knob.position = Vector2(40, 40)
	stick.add_child(knob)
	bottom.add_child(stick)
	var gap2 := Control.new()
	gap2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom.add_child(gap2)
	for pair: Array in [[6, "إشارة" if arabic else "PING", 108], [5, "التقط" if arabic else "GRAB", 108], [4, "ارسم" if arabic else "DRAW", 140]]:
		var button := VBoxContainer.new()
		button.alignment = BoxContainer.ALIGNMENT_END
		button.add_theme_constant_override("separation", -18)
		button.add_child(_icon(frame("ui/ui_atlas.png", pair[0]), pair[2]))
		var cap := _text(pair[1], 22, CHALK, font)
		cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cap.add_theme_color_override("font_outline_color", NAVY)
		cap.add_theme_constant_override("outline_size", 10)
		button.add_child(cap)
		bottom.add_child(button)

func _text(text: String, size: int, color: Color, font: Font) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label

func _icon(texture: Texture2D, size: float) -> TextureRect:
	var rect := TextureRect.new()
	rect.texture = texture
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.custom_minimum_size = Vector2(size, size)
	rect.size = Vector2(size, size)
	return rect
