extends Node3D
## A hero drawn by Gemini (Chalk-Pop Craft, art/ART_BIBLE.md): a billboard that shows one of eight
## facings from the hero's atlas (S, SE, E, NE, N, NW, W, SW), picked from where the hero looks
## relative to the camera, with a bouncy toy step instead of a skeleton.

const ATLASES: Array[String] = [
	"res://art/gemini/knight/knight_atlas.png",
	"res://art/gemini/mage/mage_atlas.png",
	"res://art/gemini/ranger/ranger_atlas.png",
	"res://art/gemini/smith/smith_atlas.png",
]
## SS-N4 (owner's negatives #4, agreed with Gemini): a mid-stride pose for the same eight facings, drawn
## by Gemini to match each turnaround. Walking alternates stand and stride every step, and the step's
## lean alternates sides, so the cycle reads stand-left-stand-right instead of a sliding cut-out.
const STRIDES: Array[String] = [
	"res://art/gemini/knight/knight_stride.png",
	"res://art/gemini/mage/mage_stride.png",
	"res://art/gemini/ranger/ranger_stride.png",
	"res://art/gemini/smith/smith_stride.png",
]
const HEIGHT := 2.45 # metres covered by one 320 px frame (~90% figure); SS-N18: was 2.15, too small from above
const SHADOW_TINT := Color(0.05, 0.07, 0.16, 0.5)

static var _frames := {} # atlas path -> Array[ImageTexture], shared by every hero

var animation: AnimationPlayer # kept for callers that pause a clip; heroes have none now
var current_clip: StringName
var contact_shadow: MeshInstance3D
var carry_anchor: Node3D
var carry_pose: Node
var sprite: Sprite3D
var _state := "idle"
var _carrying := false
var _clock := 0.0
var _trim := Color(0, 0, 0, 0)

func setup(slot: int, trim: String = "") -> void:
	sprite = Sprite3D.new()
	sprite.name = "Hero"
	sprite.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	sprite.shaded = false
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_OPAQUE_PREPASS
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sprite.set_meta("frames", frames_for(ATLASES[posmod(slot, ATLASES.size())]))
	sprite.texture = (sprite.get_meta("frames") as Array)[0]
	var stride_path := STRIDES[posmod(slot, STRIDES.size())]
	sprite.set_meta("stride", frames_for(stride_path) if ResourceLoader.exists(stride_path) else [])
	sprite.pixel_size = HEIGHT / sprite.texture.get_height()
	sprite.offset = Vector2(0, sprite.texture.get_height() * 0.5 - 8)
	add_child(sprite)
	carry_anchor = Node3D.new()
	carry_anchor.name = "CarryAnchor"
	carry_anchor.position = Vector3(0, HEIGHT * 0.86, 0)
	add_child(carry_anchor)
	_build_contact_shadow()
	set_trim(trim)
	update_pose("idle")

## Every frame of one hero atlas (one 320 px square per facing, stacked top to bottom).
static func frames_for(path: String) -> Array:
	if _frames.has(path):
		return _frames[path]
	var image := Image.load_from_file(path) if not ResourceLoader.exists(path) else (load(path) as Texture2D).get_image()
	var cell := image.get_width()
	var list: Array = []
	for i in image.get_height() / cell:
		var part := image.get_region(Rect2i(0, i * cell, cell, cell))
		part.generate_mipmaps()
		list.append(ImageTexture.create_from_image(part))
	_frames[path] = list
	return list

## Earned wardrobe trim tints the ring the hero stands on ("" restores the plain shadow).
func set_trim(trim: String) -> void:
	_trim = SketchWardrobe.trim_color(trim) if trim != "" else Color(0, 0, 0, 0)
	if contact_shadow != null:
		var mat := contact_shadow.material_override as StandardMaterial3D
		mat.albedo_color = SHADOW_TINT if _trim.a <= 0.0 else Color(_trim.r, _trim.g, _trim.b, 0.55)

func update_pose(state: String, carrying: bool = false) -> void:
	_state = state
	_carrying = carrying
	current_clip = StringName(state)

## 0..7 = S, SE, E, NE, N, NW, W, SW as seen from the camera that renders this hero.
func facing_index() -> int:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null:
		return 0
	var look := -global_basis.z
	var toward_viewer := cam.global_basis.z
	var right := cam.global_basis.x
	var angle := atan2(look.dot(right), look.dot(toward_viewer))
	return posmod(roundi(angle / (PI / 4.0)), 8)

func _process(delta: float) -> void:
	if sprite == null:
		return
	_clock += delta
	var moving := _state == "run" or _state == "carry_run"
	var rate := 11.0 if _state == "run" else 8.0
	var list: Array = sprite.get_meta("frames")
	var stride: Array = sprite.get_meta("stride", [])
	if moving and stride.size() == list.size() and fmod(_clock * rate / PI, 1.0) < 0.5:
		list = stride # the first half of every hop is the stride
	var index := facing_index()
	if index < list.size():
		sprite.texture = list[index]
	var hop := absf(sin(_clock * rate)) * (0.09 if moving else 0.0)
	var breathe := sin(_clock * 2.4) * 0.012
	var squash := 1.0 + (0.05 * cos(_clock * rate * 2.0) if moving else breathe)
	if _state == "jump":
		squash = 1.08
	elif _state == "cover_head":
		squash = 0.9
	sprite.position.y = hop
	sprite.scale = Vector3(1.0 / sqrt(squash), squash, 1.0)
	sprite.rotation.z = (sin(_clock * rate) * 0.05) if moving else 0.0
	if carry_anchor != null:
		carry_anchor.position.y = HEIGHT * 0.86 + hop

func _build_contact_shadow() -> void:
	contact_shadow = MeshInstance3D.new()
	contact_shadow.name = "AvatarContactShadow"
	var patch := PlaneMesh.new()
	patch.size = Vector2(1.25, 0.62)
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var radial := GradientTexture2D.new()
	radial.gradient = g
	radial.fill = GradientTexture2D.FILL_RADIAL
	radial.fill_from = Vector2(0.5, 0.5)
	radial.fill_to = Vector2(1.0, 0.5)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_texture = radial
	mat.albedo_color = SHADOW_TINT
	contact_shadow.mesh = patch
	contact_shadow.material_override = mat
	contact_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	contact_shadow.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	contact_shadow.position.y = 0.025
	add_child(contact_shadow)

func _physics_process(_delta: float) -> void:
	if contact_shadow == null or not is_inside_tree():
		return
	var origin := global_position + Vector3.UP * 0.58
	var probe := PhysicsRayQueryParameters3D.create(origin, origin - Vector3.UP * 2.8, 1 | 8)
	var ground := get_world_3d().direct_space_state.intersect_ray(probe)
	contact_shadow.visible = not ground.is_empty()
	if contact_shadow.visible:
		contact_shadow.global_position.y = ground.position.y + 0.024
		var spread := 1.0 + maxf(0.0, global_position.y - ground.position.y) * 0.28
		contact_shadow.scale = Vector3(spread, 1.0, spread)
		# the shadow ring stays flat on the ground whatever way the hero turns
		contact_shadow.global_rotation = Vector3.ZERO
