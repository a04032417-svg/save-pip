extends Node3D

const MODELS: Array[PackedScene] = [
	preload("res://assets/kaykit/Knight.glb"),
	preload("res://assets/kaykit/Mage.glb"),
	preload("res://assets/kaykit/Rogue.glb"),
	preload("res://assets/kaykit/Barbarian.glb")
]

var animation: AnimationPlayer
var current_clip: StringName

func setup(slot: int) -> void:
	var model := MODELS[posmod(slot, MODELS.size())].instantiate() as Node3D
	model.rotation.y = PI
	model.scale = Vector3.ONE * 1.05
	add_child(model)
	_apply_toon_materials(model)
	for attachment in [&"handslot_l", &"handslot_r"]:
		var slot_attachment := model.find_child(attachment, true, false) as Node3D
		if slot_attachment != null:
			slot_attachment.hide()
	animation = model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	for clip in [&"Unarmed_Idle", &"Running_A", &"Walking_A"]:
		if animation != null and animation.has_animation(clip):
			animation.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	update_pose("idle")

func update_pose(state: String) -> void:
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

func _apply_toon_materials(model: Node3D) -> void:
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var part := node as MeshInstance3D
		var source := part.get_active_material(0) as StandardMaterial3D
		if source == null:
			continue
		var toon := ShaderMaterial.new()
		toon.shader = preload("res://m2/adventurer.gdshader")
		toon.set_shader_parameter("base_color", source.albedo_color)
		if source.albedo_texture != null:
			toon.set_shader_parameter("palette", source.albedo_texture)
		part.set_surface_override_material(0, toon)
