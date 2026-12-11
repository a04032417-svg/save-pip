extends SceneTree
## Vertical slice of the "living chalk drawing" identity: the island and everything on it are chalk
## drawings on a slate that came alive. Run:
##   godot --path . --resolution 1280x720 --script res://tests/look/slice.gd -- --shot <png> [--ar] [--title]

const ART := "res://art/doodle/"
const SLATE := Color("#2F4A40")
const CHALK := Color("#F1EEE4")
const YELLOW := Color("#F3D98B")

var shot := ""
var arabic := false
var title := false
var frames := 0
var _shadow: ImageTexture

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	for i in args.size():
		if args[i] == "--shot":
			shot = args[i + 1]
		arabic = arabic or args[i] == "--ar"
		title = title or args[i] == "--title"
	var world := Node3D.new()
	root.add_child(world)
	_world(world)
	var hud := CanvasLayer.new()
	root.add_child(hud)
	if title:
		_title(hud)
	else:
		_hud(hud)

func _process(_delta: float) -> bool:
	frames += 1
	if frames == 8 and shot != "":
		root.get_texture().get_image().save_png(shot)
		print("SLICE_SHOT ", shot)
		quit()
	return false

static func tex(name: String) -> ImageTexture:
	var image := Image.load_from_file(ART + name)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)

static func flat(texture: Texture2D, tile := Vector2.ONE, color := Color.WHITE) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_texture = texture
	mat.albedo_color = color
	mat.uv1_scale = Vector3(tile.x, tile.y, 1)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat.alpha_scissor_threshold = 0.25
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return mat

func decal(parent: Node3D, texture: Texture2D, size: Vector2, pos: Vector3, tile := Vector2.ONE, yaw := 0.0) -> MeshInstance3D:
	var mesh := PlaneMesh.new()
	mesh.size = size
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = flat(texture, tile)
	node.position = pos
	node.rotation.y = yaw
	parent.add_child(node)
	return node

func doodle(parent: Node3D, texture: Texture2D, height: float, pos: Vector3, frames_h := 1, frames_v := 1, frame := 0) -> Sprite3D:
	var sprite := Sprite3D.new()
	sprite.texture = texture
	sprite.hframes = frames_h
	sprite.vframes = frames_v
	sprite.frame = frame
	sprite.pixel_size = height / (texture.get_height() / float(frames_v))
	sprite.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	sprite.shaded = false
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	sprite.offset = Vector2(0, texture.get_height() / float(frames_v) * 0.5)
	sprite.position = pos
	parent.add_child(sprite)
	if pos.y < 1.0:
		var width := height * texture.get_width() / float(frames_h) / (texture.get_height() / float(frames_v))
		var under := decal(parent, _shadow, Vector2(width * 0.85, width * 0.34), pos + Vector3(0, 0.025, 0))
		var soft := under.material_override as StandardMaterial3D
		soft.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		soft.albedo_color = Color(1, 1, 1, 0.55)
	return sprite

func _world(world: Node3D) -> void:
	_shadow = tex("shadow.png")
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = SLATE.lightened(0.04)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color.WHITE
	world.add_child(env)
	# the slate itself is the sea; chalk ripples scribbled on it
	var sea := decal(world, tex("sea.png"), Vector2(240, 240), Vector3(0, -0.02, 0), Vector2(30, 30))
	var ripple := ShaderMaterial.new()
	ripple.shader = Shader.new()
	ripple.shader.code = """shader_type spatial;
render_mode unshaded;
uniform sampler2D ripples : source_color, filter_linear_mipmap, repeat_enable;
void fragment() {
	vec2 uv = UV * 30.0;
	uv += vec2(TIME * 0.05, sin(TIME * 0.7 + uv.x * 0.8) * 0.03);
	vec4 c = texture(ripples, uv);
	if (c.a < 0.25) { discard; }
	ALBEDO = c.rgb;
}"""
	ripple.set_shader_parameter("ripples", tex("sea.png"))
	sea.material_override = ripple
	decal(world, tex("island.png"), Vector2(26, 26), Vector3(0, 0, -2))
	decal(world, tex("island.png"), Vector2(15, 15), Vector3(6, 0.01, -25), Vector2.ONE, 1.2)
	decal(world, tex("island.png"), Vector2(9, 9), Vector3(-17, 0.01, -18), Vector2.ONE, 2.4)
	var bridge := decal(world, tex("bridge.png"), Vector2(8, 2.2), Vector3(4.2, 0.03, -15), Vector2.ONE, deg_to_rad(76))
	(bridge.material_override as StandardMaterial3D).albedo_color = Color(1.25, 1.22, 1.1)
	var tree := tex("tree.png")
	var tree_b := tex("tree_b.png")
	for p: Vector3 in [Vector3(-6, 0, -6), Vector3(-8.5, 0, -1), Vector3(7, 0, -7), Vector3(8.5, 0, 2), Vector3(5, 0, -25), Vector3(8, 0, -27), Vector3(-17, 0, -19)]:
		doodle(world, tree if int(p.x) % 2 == 0 else tree_b, 4.0, p)
	var rock := tex("rock.png")
	for p: Vector3 in [Vector3(-3.5, 0, -8), Vector3(4.5, 0, 3.5), Vector3(-9, 0, -11)]:
		doodle(world, rock, 1.3, p)
	doodle(world, tex("chest.png"), 1.2, Vector3(-3.2, 0, 1.5))
	doodle(world, tex("chest.png"), 1.2, Vector3(6.4, 0, -23))
	doodle(world, tex("knight_atlas.png"), 2.3, Vector3(0.6, 0, 3.2), 4, 8, 7 * 4)
	doodle(world, tex("friend.png"), 2.3, Vector3(3.4, 0, -0.6))
	var cloud := tex("cloud.png")
	for p: Vector3 in [Vector3(-30, 9, -70), Vector3(12, 12, -80), Vector3(40, 8, -66)]:
		doodle(world, cloud, 7.0, p)
	var cam := Camera3D.new()
	cam.fov = 48
	world.add_child(cam)
	if title:
		cam.position = Vector3(0, 7, 15)
		cam.look_at_from_position(cam.position, Vector3(0, 0, -6))
	else:
		cam.position = Vector3(0.6, 5.0, 10.0)
		cam.look_at_from_position(cam.position, Vector3(1.4, 0.8, -5))

func _font(path: String) -> FontFile:
	var font := FontFile.new()
	font.load_dynamic_font(path)
	return font

func _chalk_text() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	var shader := Shader.new()
	shader.code = """shader_type canvas_item;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void fragment() {
	vec4 c = texture(TEXTURE, UV) * COLOR;
	float tooth = h(floor(FRAGCOORD.xy)) * 0.55 + h(floor(FRAGCOORD.xy / 3.0)) * 0.45;
	c.a *= smoothstep(0.08, 0.42, tooth) * 0.35 + 0.65;
	COLOR = c;
}"""
	mat.shader = shader
	return mat

func _panel() -> StyleBoxTexture:
	var style := StyleBoxTexture.new()
	style.texture = tex("panel.png")
	style.set_texture_margin_all(18)
	style.set_content_margin_all(12)
	style.content_margin_left = 18
	style.content_margin_right = 18
	return style

func _label(text: String, size: int, color: Color, latin: FontFile, ar: FontFile) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_override("font", ar if arabic else latin)
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.material = _chalk_text()
	return label

func _boxed(parent: Control, label: Label) -> PanelContainer:
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", _panel())
	box.add_child(label)
	parent.add_child(box)
	return box

func _hud(hud: CanvasLayer) -> void:
	var latin := _font("res://art/CaveatBrush-Regular.ttf")
	var ar := _font("res://art/Marhey-Bold.ttf")
	var view := Vector2(DisplayServer.window_get_size())
	var phone := view.y > view.x
	var k := 1.5 if phone else 1.0
	var frame := MarginContainer.new()
	frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	frame.layout_direction = Control.LAYOUT_DIRECTION_RTL if arabic else Control.LAYOUT_DIRECTION_LTR
	for side in ["left", "right", "top", "bottom"]:
		frame.add_theme_constant_override("margin_" + side, 18)
	hud.add_child(frame)
	var column := VBoxContainer.new()
	frame.add_child(column)
	var top := HBoxContainer.new()
	column.add_child(top)
	var info := VBoxContainer.new()
	info.add_theme_constant_override("separation", 8)
	top.add_child(info)
	_boxed(info, _label("خليج الشروق" if arabic else "Sunbreak Cove", int(34 * k), YELLOW, latin, ar)).size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_boxed(info, _label("احمل الكنز إلى مرسى كاسر المد" if arabic else "Carry treasure to Tidebreak Dock", int(24 * k), CHALK, latin, ar)).size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(gap)
	var tide := _boxed(top if not phone else info, _label("المد   6:00" if arabic else "TIDE   6:00", int(32 * k), Color("#A9DCC6"), latin, ar))
	tide.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	tide.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var fill := Control.new()
	fill.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(fill)
	var keys := HBoxContainer.new()
	keys.add_theme_constant_override("separation", 22)
	var pairs := [["تحرّك", "WASD"], ["ارسم", "LMB"], ["التقط", "E"], ["إشارة", "G"]] if arabic else [["Move", "WASD"], ["Draw", "LMB"], ["Grab", "E"], ["Ping", "G"]]
	if phone:
		pairs = [["اسحب للرسم", ""], ["التقط", ""], ["إشارة", ""]] if arabic else [["Swipe to draw", ""], ["Grab", ""], ["Ping", ""]]
	for pair: Array in pairs:
		var text: String = pair[0] if pair[1] == "" else ("%s  %s" % [pair[1], pair[0]])
		keys.add_child(_label(text, int(24 * k), CHALK, latin, ar))
	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", _panel())
	bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	bar.add_child(keys)
	column.add_child(bar)

func _title(hud: CanvasLayer) -> void:
	var latin := _font("res://art/CaveatBrush-Regular.ttf")
	var ar := _font("res://art/Marhey-Bold.ttf")
	var view := Vector2(DisplayServer.window_get_size())
	var shade := ColorRect.new()
	shade.color = Color(SLATE, 0.35)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud.add_child(shade)
	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	centre.offset_bottom = -view.y * 0.35
	hud.add_child(centre)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	centre.add_child(box)
	var logo := Label.new()
	logo.text = "Sketch & Scavenge"
	logo.add_theme_font_override("font", latin)
	logo.add_theme_font_size_override("font_size", 132)
	logo.add_theme_color_override("font_color", CHALK)
	logo.add_theme_color_override("font_shadow_color", Color("#F2A7A0"))
	logo.add_theme_constant_override("shadow_offset_x", 6)
	logo.add_theme_constant_override("shadow_offset_y", 6)
	logo.add_theme_color_override("font_outline_color", SLATE.darkened(0.3))
	logo.add_theme_constant_override("outline_size", 14)
	logo.material = _chalk_text()
	logo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(logo)
	var sub := Label.new()
	sub.text = "ارسم الجسور، اغنم الكنز، وأبحر قبل المد"
	sub.add_theme_font_override("font", ar)
	sub.add_theme_font_size_override("font_size", 40)
	sub.add_theme_color_override("font_color", YELLOW)
	sub.material = _chalk_text()
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(sub)
	var play := _boxed(box, _label("Play  ·  العب", 46, CHALK, latin, ar))
	play.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	(play.get_child(0) as Label).add_theme_font_override("font", ar)
