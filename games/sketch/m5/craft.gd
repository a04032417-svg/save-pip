class_name SketchCraft
## Helpers for Gemini's Chalk-Pop Craft art (art/ART_BIBLE.md): billboards cut from its atlases.

const PROPS := "res://art/gemini/props/p_atlas.png"
const MONSTERS := "res://art/gemini/monsters/m_atlas.png"
const PROPS2 := "res://art/gemini/props/p2_atlas.png"
# props2 atlas: 0 ruin pillar, 1 lighthouse, 2 signpost (blank card), 3 flag, 4 bee hive, 5 rowboat
# props atlas: 0 chest, 1 chest_open, 2 spring, 3 spring_up, 4 shield, 5 tree, 6 rock, 7 bush
# monsters atlas: 0 bee, 1 ram, 2 ghost, 3 frog, 4 bee attack, 5 ram charge, 6 ghost fade, 7 frog jump

## A camera-facing doodle whose feet stand on the node's origin, `height` metres tall for a whole frame.
static func billboard(atlas: String, index: int, height: float) -> Sprite3D:
	var frames: Array = preload("res://m2/avatar.gd").frames_for(atlas)
	var sprite := Sprite3D.new()
	sprite.texture = frames[index]
	sprite.set_meta("frames", frames)
	sprite.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	sprite.shaded = false
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_OPAQUE_PREPASS
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sprite.pixel_size = height / sprite.texture.get_height()
	sprite.offset = Vector2(0, sprite.texture.get_height() * 0.5 - 8)
	return sprite

static func show_frame(sprite: Sprite3D, index: int) -> void:
	var frames: Array = sprite.get_meta("frames")
	if index < frames.size() and sprite.texture != frames[index]:
		sprite.texture = frames[index]

## Gemini drew the monsters facing lower-left; mirror them when `node` looks to the screen's right.
static func face(sprite: Sprite3D, node: Node3D) -> void:
	var cam := node.get_viewport().get_camera_3d() if node.is_inside_tree() else null
	if cam != null:
		sprite.flip_h = (-node.global_basis.z).dot(cam.global_basis.x) > 0.05
