extends Node3D

const MODELS: Array[PackedScene] = [
	preload("res://assets/kaykit/Knight.glb"),
	preload("res://assets/kaykit/Mage.glb"),
	preload("res://assets/kaykit/Rogue.glb"),
	preload("res://assets/kaykit/Barbarian.glb")
]

var animation: AnimationPlayer
var current_clip: StringName
var contact_shadow: MeshInstance3D
var carry_anchor: Node3D
var carry_pose: SkeletonModifier3D

func setup(slot: int, trim: String = "") -> void:
	var model := MODELS[posmod(slot, MODELS.size())].instantiate() as Node3D
	model.rotation.y = PI
	model.scale = Vector3.ONE * 1.05
	add_child(model)
	_apply_toon_materials(model, slot == 0)
	set_trim(trim)
	_build_contact_shadow()
	_build_carry_anchor(model)
	for node in model.find_children("*", "BoneAttachment3D", true, false):
		var attachment := node as BoneAttachment3D
		if attachment.bone_name.begins_with("handslot") or attachment.name.begins_with("handslot"):
			attachment.hide()
	animation = model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	for clip in [&"Unarmed_Idle", &"Running_A", &"Walking_A"]:
		if animation != null and animation.has_animation(clip):
			animation.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	update_pose("idle")

## Recolour the rim light with an earned wardrobe trim ("" restores the default rim).
func set_trim(trim: String) -> void:
	var color := SketchWardrobe.trim_color(trim)
	for node in find_children("*", "MeshInstance3D", true, false):
		var part := node as MeshInstance3D
		var mat := part.get_surface_override_material(0) as ShaderMaterial
		if mat != null:
			mat.set_shader_parameter("trim_color", color)

func update_pose(state: String, carrying: bool = false) -> void:
	if carry_pose != null:
		carry_pose.active = carrying and state != "cover_head"
	var clip: StringName = &"Unarmed_Idle"
	match state:
		"run":
			clip = &"Running_A"
		"carry_run":
			clip = &"Walking_A"
		"jump":
			clip = &"Jump_Idle"
		"cover_head":
			clip = &"Blocking"
	if animation != null and clip != current_clip and animation.has_animation(clip):
		current_clip = clip
		animation.play(clip, 0.16)

func _apply_toon_materials(model: Node3D, navy_armor: bool) -> void:
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var part := node as MeshInstance3D
		var source := part.get_active_material(0) as StandardMaterial3D
		if source == null:
			continue
		var toon := ShaderMaterial.new()
		toon.shader = preload("res://m2/adventurer.gdshader")
		toon.set_shader_parameter("base_color", source.albedo_color)
		toon.set_shader_parameter("navy_armor", navy_armor)
		if source.albedo_texture != null:
			toon.set_shader_parameter("palette", source.albedo_texture)
		part.set_surface_override_material(0, toon)

func _build_carry_anchor(model: Node3D) -> void:
	for node in model.find_children("*", "Skeleton3D", true, false):
		var skeleton := node as Skeleton3D
		if skeleton.find_bone("chest") >= 0:
			carry_anchor = Node3D.new()
			carry_anchor.position = Vector3(0, 0.88, -0.63)
			add_child(carry_anchor)
			carry_pose = preload("res://m2/carry_pose.gd").new()
			carry_pose.setup(skeleton, carry_anchor)
			carry_pose.active = false
			skeleton.add_child(carry_pose)
			return

func _build_contact_shadow() -> void:
	contact_shadow = MeshInstance3D.new()
	contact_shadow.name = "AvatarContactShadow"
	var patch := PlaneMesh.new()
	patch.size = Vector2(1.55, 1.18)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://m2/contact.gdshader")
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
