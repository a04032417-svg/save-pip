class_name ChalkRamp
extends StaticBody3D
## A walkable chalk slope from a low floor point up to a ledge.

const WIDTH := 1.8
const THICKNESS := 0.2

var low := Vector3.ZERO
var high := Vector3(0, 1, 2)

func configure(p_low: Vector3, p_high: Vector3) -> void:
	low = p_low
	high = p_high

func _ready() -> void:
	collision_layer = 8 # Walkable chalk, same layer as bridges
	collision_mask = 0
	var span := high - low
	position = (low + high) * 0.5
	var flat := Vector3(span.x, 0.0, span.z)
	if flat.length_squared() > 0.0001:
		look_at(position + flat, Vector3.UP)
	rotation.x = atan2(span.y, flat.length())
	var size := Vector3(WIDTH, THICKNESS, span.length())
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	if Net.island_mode:
		var chalk := ShaderMaterial.new()
		chalk.shader = preload("res://m2/chalk_surface.gdshader")
		chalk.set_shader_parameter("planks", preload("res://art/gemini/ground/bridge.png"))
		chalk.set_shader_parameter("width", WIDTH)
		mesh.material_override = chalk
	add_child(mesh)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	add_child(col)
