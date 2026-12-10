class_name ChalkHookRope
extends Node3D
## Short-lived chalk line from the drawer to the anchor, so every peer sees the hook fire.

const LIFETIME := 0.7

var from := Vector3.ZERO
var to := Vector3.ONE
var time_left := LIFETIME

func configure(p_from: Vector3, p_to: Vector3) -> void:
	from = p_from
	to = p_to

func _ready() -> void:
	var span := to - from
	position = (from + to) * 0.5
	if span.length_squared() > 0.0001:
		look_at(position + span, Vector3.UP if absf(span.normalized().y) < 0.99 else Vector3.FORWARD)
	var line := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.06, 0.06, span.length())
	line.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1, 1, 1)
	mat.emission_enabled = true
	mat.emission = Color(0.9, 0.95, 1.0)
	line.material_override = mat
	add_child(line)

func _process(delta: float) -> void:
	if not Net.is_server_active():
		return
	time_left -= delta
	if time_left <= 0.0:
		queue_free()
