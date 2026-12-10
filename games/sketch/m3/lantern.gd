class_name ChalkLantern
extends Node3D
## A small chalk lantern. Its light reveals the way and the bog ghost will not stay inside it.

const LIFETIME := 15.0
const LIGHT_RADIUS := 6.0

var time_left := LIFETIME

func configure(p_center: Vector3) -> void:
	position = p_center

func _ready() -> void:
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color(1.0, 0.93, 0.62)
	glow.emission_enabled = true
	glow.emission = Color(1.0, 0.82, 0.38)
	glow.emission_energy_multiplier = 2.2
	var orb := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.22
	sphere.height = 0.44
	orb.mesh = sphere
	orb.material_override = glow
	orb.position.y = 0.9
	add_child(orb)
	var post := MeshInstance3D.new()
	var stick := CylinderMesh.new()
	stick.top_radius = 0.04
	stick.bottom_radius = 0.05
	stick.height = 0.8
	post.mesh = stick
	post.position.y = 0.4
	post.material_override = M3Look.toon(Color("#9b5750"))
	add_child(post)
	# Faint ring on the ground showing the safe radius, so players can read the ghost's limit.
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = LIGHT_RADIUS - 0.08
	torus.outer_radius = LIGHT_RADIUS
	torus.rings = 48
	torus.ring_segments = 4
	ring.mesh = torus
	ring.scale = Vector3(1, 0.05, 1)
	ring.position.y = 0.04
	var ring_mat := StandardMaterial3D.new()
	ring_mat.albedo_color = Color(1.0, 0.9, 0.55, 0.55)
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring.material_override = ring_mat
	add_child(ring)
	if DisplayServer.get_name() != "headless":
		var light := OmniLight3D.new()
		light.light_color = Color(1.0, 0.85, 0.55)
		light.omni_range = LIGHT_RADIUS
		light.light_energy = 2.4
		light.position.y = 1.0
		add_child(light)

## Pure distance check so the ghost logic works the same headless and rendered.
func lights(point: Vector3) -> bool:
	return Vector2(point.x - position.x, point.z - position.z).length() <= LIGHT_RADIUS

func _process(delta: float) -> void:
	if not Net.is_server_active():
		return
	time_left -= delta
	if time_left <= 0.0:
		queue_free()
