class_name ChalkGroundGadget
extends Node3D

const LIFETIME := 12.0
const SPRING_IMPULSE := 8.4
const SPRING_LAUNCH_SPEED := 8.0

var kind: String
var radii: Vector2
var time_left := LIFETIME
var players_root: Node3D
var _used: Dictionary = {}

func configure(data: Dictionary, players: Node3D) -> void:
	kind = data["kind"]
	position = data["center"]
	radii = data["radii"]
	var axis: Vector2 = data["axis"]
	rotation.y = -axis.angle()
	players_root = players

func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var spring := kind == "spring"
	var tile := MeshInstance3D.new()
	var disk := CylinderMesh.new()
	disk.top_radius = 1.0
	disk.bottom_radius = 1.0
	disk.height = 0.11 if spring else 0.021
	disk.radial_segments = 24
	tile.mesh = disk
	tile.scale = Vector3(radii.x, 1, radii.y)
	tile.position.y = disk.height * 0.5 + 0.018
	tile.material_override = _chalk_color(Color("#FF4B72") if spring else Color("#00E5FF"))
	add_child(tile)
	if spring:
		var coil := SketchCraft.billboard(SketchCraft.PROPS, 2, 1.5) # Gemini's chalk spring
		coil.name = "SpringDoodle"
		coil.position.y = disk.height
		add_child(coil)
	var mark := _chalk_color(Color("#FFC72C") if spring else Color("#FFF7E6"))
	for side: float in [-1.0, 1.0]:
		var stripe := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.58, 0.018, 0.095) if spring else Vector3(radii.x, 0.009, 0.065)
		stripe.mesh = box
		stripe.position = Vector3(0, disk.height + 0.035, side * radii.y * 0.36)
		stripe.rotation.y = side * (-PI * 0.22 if spring else PI * 0.04)
		stripe.material_override = mark
		add_child(stripe)

func _chalk_color(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.56
	mat.emission_enabled = true
	mat.emission = color * 0.16
	return mat

func covers_feet(feet: Vector3) -> bool:
	var p := to_local(feet)
	return absf(p.y) <= 0.32 and Vector2(p.x / radii.x, p.z / radii.y).length_squared() <= 1.0

func forward_impulse() -> Vector3:
	return global_basis.x.normalized() * SPRING_LAUNCH_SPEED + Vector3.UP * SPRING_IMPULSE

func _physics_process(delta: float) -> void:
	if not Net.is_server_active():
		return
	time_left -= delta
	if time_left <= 0.0:
		queue_free()
		return
	if kind != "spring" or players_root == null:
		return
	var present := {}
	for child in players_root.get_children():
		var player := child as PlayerCharacter
		if player != null and covers_feet(player.global_position - Vector3.UP * PlayerCharacter.FEET_OFFSET):
			var id := player.get_instance_id()
			# A passing airborne player can still trigger the pad on landing.
			if _used.has(id) or player.queue_spring_launch(forward_impulse()):
				present[id] = true
	_used = present
