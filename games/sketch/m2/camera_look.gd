extends RefCounted

static func set_distant_blur(camera: Camera3D, distance: float) -> void:
	if RenderingServer.get_current_rendering_method() != "forward_plus" or DisplayServer.get_name() == "headless":
		return
	var look := CameraAttributesPractical.new()
	look.dof_blur_far_enabled = true
	look.dof_blur_far_distance = distance
	look.dof_blur_far_transition = 23.0
	look.dof_blur_amount = 0.10
	camera.attributes = look
