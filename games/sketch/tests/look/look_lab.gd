extends RefCounted
## Visual identity mockups (owner: «أرني نماذج أولًا»): three candidate looks applied to the real raid for
## captures only (tests/m2_shots.gd with SKETCH_LOOK=chalk|paper|toon). Nothing here ships.

const POST := preload("res://tests/look/post.gdshader")
const OUTLINE := preload("res://tests/look/outline.gdshader")
const STYLES := {
	"chalk": {"index": 0, "grain": 0.0, "ink": Color("#2a2138"), "width": 0.028, "font": "res://tests/look/CaveatBrush-Regular.ttf",
		"panel": Color("#2f4a40"), "border": Color("#f1eee4"), "text": Color("#f6f2e6"), "badge_a": Color("#f3d98b"), "badge_b": Color("#a9dcc6"), "badge_ink": Color("#2a2138"), "badge_text": Color("#2a2138")},
	"paper": {"index": 1, "grain": 0.0, "ink": Color("#fffaf0"), "width": 0.045, "font": "res://tests/look/Kalam-Bold.ttf",
		"panel": Color("#f6eedc"), "border": Color("#8a6a4a"), "text": Color("#3b2f2f"), "badge_a": Color("#f29e4c"), "badge_b": Color("#4fb0a5"), "badge_ink": Color("#5b4636"), "badge_text": Color("#fffaf0")},
	"toon": {"index": 2, "grain": 0.0, "ink": Color("#0d0a14"), "width": 0.04, "font": "res://tests/look/Fredoka-VF.ttf",
		"panel": Color("#3b6ff5"), "border": Color("#ffffff"), "text": Color("#ffffff"), "badge_a": Color("#ffd23f"), "badge_b": Color("#ff5d8f"), "badge_ink": Color("#0d0a14"), "badge_text": Color("#0d0a14")},
}

static func apply(style: String, game: Node3D, hud: CanvasLayer) -> void:
	var look: Dictionary = STYLES[style]
	RenderingServer.global_shader_parameter_set("sketch_grain", float(look["grain"]))
	# The pass over the 3D picture, under the HUD.
	var layer := CanvasLayer.new()
	layer.layer = -1
	var rect := ColorRect.new()
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var post := ShaderMaterial.new()
	post.shader = POST
	post.set_shader_parameter("style", int(look["index"]))
	var ink: Color = look["ink"]
	post.set_shader_parameter("ink", Vector3(ink.r, ink.g, ink.b))
	rect.material = post
	layer.add_child(rect)
	game.add_child(layer)
	# Outlines on everything that moves or can be picked up.
	var outline := ShaderMaterial.new()
	outline.shader = OUTLINE
	outline.set_shader_parameter("ink", look["ink"])
	outline.set_shader_parameter("width", float(look["width"]))
	var subjects: Array[Node] = [game.players_root]
	for key in ["bees", "ram", "ghost", "frog"]:
		var node: Variant = game.get(key)
		if node is Node:
			subjects.append(node)
	for chest in game.island_round.chests:
		subjects.append(chest)
	for subject in subjects:
		for mesh: MeshInstance3D in subject.find_children("*", "MeshInstance3D", true, false):
			_outline(mesh, outline)
	# World labels in the look's font.
	var font: Font = load(look["font"]) as Font
	if look["index"] == 2:
		var bold := FontVariation.new()
		bold.base_font = font
		bold.variation_opentype = {"wght": 650}
		font = bold
	for label: Label3D in game.find_children("*", "Label3D", true, false):
		label.font = font
		label.outline_modulate = look["badge_ink"]
	_restyle_hud(hud, look, font)

static func _outline(mesh: MeshInstance3D, outline: ShaderMaterial) -> void:
	if mesh.mesh == null:
		return
	for i in mesh.mesh.get_surface_count():
		var base := mesh.get_active_material(i)
		if base == null:
			continue
		var copy := base.duplicate() as Material
		copy.next_pass = outline
		mesh.set_surface_override_material(i, copy)

static func _restyle_hud(hud: CanvasLayer, look: Dictionary, font: Font) -> void:
	var frame := StyleBoxFlat.new()
	frame.bg_color = look["panel"]
	frame.border_color = look["border"]
	frame.set_border_width_all(3)
	frame.set_corner_radius_all(10 if look["index"] != 2 else 16)
	frame.set_content_margin_all(10)
	frame.shadow_color = Color(0, 0, 0, 0.25)
	frame.shadow_size = 4
	for panel: PanelContainer in hud.find_children("*", "PanelContainer", true, false):
		panel.add_theme_stylebox_override("panel", frame)
	for label: Label in hud.find_children("*", "Label", true, false):
		label.add_theme_font_override("font", font)
		var in_badge := label.get_parent() != null and not (label.get_parent() is Container) and label.get_parent().get_child_count() >= 3
		label.add_theme_color_override("font_color", look["badge_text"] if in_badge else look["text"])
	var badges := 0
	for polygon: Polygon2D in hud.find_children("*", "Polygon2D", true, false):
		if polygon.position == Vector2.ZERO:
			polygon.color = look["badge_a"] if badges == 0 else look["badge_b"]
			badges += 1
		else:
			polygon.color = look["badge_ink"]
