class_name HookAnchor
extends Node3D
## A marked post a Hook stroke can end on. The ring is where the player is pulled to.

const GROUP := "hook_anchor"
const RING_HEIGHT := 1.6
const SNAP := 0.9

func _ready() -> void:
	add_to_group(GROUP)
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color("#9b5750")
	var chalk := StandardMaterial3D.new()
	chalk.albedo_color = Color("#fff4cd")
	chalk.emission_enabled = true
	chalk.emission = Color(0.9, 0.85, 0.6)
	chalk.emission_energy_multiplier = 0.4
	var post := MeshInstance3D.new()
	var stick := CylinderMesh.new()
	stick.top_radius = 0.09
	stick.bottom_radius = 0.12
	stick.height = RING_HEIGHT + 0.3
	post.mesh = stick
	post.position.y = (RING_HEIGHT + 0.3) * 0.5
	post.material_override = wood
	add_child(post)
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.22
	torus.outer_radius = 0.34
	ring.mesh = torus
	ring.rotation_degrees.x = 90.0
	ring.position.y = RING_HEIGHT
	ring.material_override = chalk
	add_child(ring)

func ring_position() -> Vector3:
	return global_position + Vector3.UP * RING_HEIGHT
