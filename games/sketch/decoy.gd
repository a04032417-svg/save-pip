class_name ChalkDecoy
extends Area3D

@export var lifetime: float = 8.0
@export var attraction_radius: float = 16.0

func _ready() -> void:
	collision_layer = 16
	collision_mask = 0
	_build_visuals()

func _build_visuals() -> void:
	var col := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.75
	col.shape = sphere
	add_child(col)

	var mesh_inst := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.55
	cyl.bottom_radius = 0.7
	cyl.height = 1.4
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.92, 0.35)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.85, 0.2)
	mesh_inst.mesh = cyl
	mesh_inst.material_override = mat
	mesh_inst.position.y = 0.7
	add_child(mesh_inst)

func _process(delta: float) -> void:
	if not multiplayer.is_server():
		return
	lifetime -= delta
	if lifetime <= 0.0:
		queue_free()
