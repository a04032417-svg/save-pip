class_name ChalkShield
extends Node3D
## A chalk ring that absorbs one catch for the players standing inside it, then breaks.

const LIFETIME := 10.0
const SEGMENTS := 14
const HEIGHT := 1.5

var radius := 1.2
var time_left := LIFETIME

func configure(p_center: Vector3, p_radius: float) -> void:
	position = p_center
	radius = p_radius

func _ready() -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.86, 0.95, 1.0, 0.55)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = Color(0.6, 0.85, 1.0)
	mat.emission_energy_multiplier = 0.6
	var arc := TAU * radius / SEGMENTS
	for i in SEGMENTS:
		var angle := TAU * i / SEGMENTS
		var piece := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(arc * 0.92, HEIGHT, 0.08)
		piece.mesh = box
		piece.material_override = mat
		piece.position = Vector3(cos(angle) * radius, HEIGHT * 0.5, sin(angle) * radius)
		piece.rotation.y = -angle + PI * 0.5
		add_child(piece)

func covers(point: Vector3) -> bool:
	if point.y < position.y - 0.5 or point.y > position.y + HEIGHT + 0.5:
		return false
	return Vector2(point.x - position.x, point.z - position.z).length() <= radius + 0.2

func _process(delta: float) -> void:
	if not Net.is_server_active():
		return
	time_left -= delta
	if time_left <= 0.0:
		queue_free()
