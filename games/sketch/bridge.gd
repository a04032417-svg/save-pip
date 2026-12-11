class_name ChalkBridge
extends StaticBody3D

@export var start_point: Vector3 = Vector3(-2.5, 0.0, 0.0)
@export var end_point: Vector3 = Vector3(2.5, 0.0, 0.0)
@export var width: float = 2.4

var built: bool = false

func _ready() -> void:
	collision_layer = 8 # Bridge layer
	collision_mask = 0
	if not built:
		rebuild_geometry()

func configure(p_start: Vector3, p_end: Vector3, p_width: float = 2.4) -> void:
	start_point = p_start
	end_point = p_end
	width = p_width
	if is_node_ready():
		rebuild_geometry()

func rebuild_geometry() -> void:
	for child in get_children():
		child.queue_free()

	var span: Vector3 = end_point - start_point
	var length: float = maxf(span.length(), 1.0)
	var mid: Vector3 = (start_point + end_point) * 0.5
	global_position = Vector3(mid.x, mid.y - 0.12, mid.z)

	if Vector2(span.x, span.z).length_squared() > 0.001:
		look_at(Vector3(end_point.x, global_position.y, end_point.z), Vector3.UP)

	var box_size := Vector3(width, 0.24, length)

	var mesh_inst := MeshInstance3D.new()
	mesh_inst.name = "BridgeMesh"
	var box_mesh := BoxMesh.new()
	box_mesh.size = box_size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.96, 0.96, 1.0)
	mat.emission_enabled = true
	mat.emission = Color(0.75, 0.85, 1.0)
	mat.emission_energy_multiplier = 0.5
	mesh_inst.mesh = box_mesh
	if Net.island_mode:
		var chalk := ShaderMaterial.new()
		chalk.shader = preload("res://m2/chalk_surface.gdshader")
		chalk.set_shader_parameter("planks", preload("res://art/gemini/ground/bridge.png"))
		chalk.set_shader_parameter("width", width)
		mesh_inst.material_override = chalk
	else:
		mesh_inst.material_override = mat
	add_child(mesh_inst)

	var col := CollisionShape3D.new()
	col.name = "BridgeCollider"
	var box_shape := BoxShape3D.new()
	box_shape.size = box_size
	col.shape = box_shape
	add_child(col)

	built = true
