class_name CompanionBot
extends Node

const GAP_DETECT_X_MIN: float = -5.5
const GAP_DETECT_X_MAX: float = -1.8
const IDLE_SPEED_THRESHOLD: float = 0.6
const BRIDGE_TRIGGER_DELAY: float = 0.35
const FOLLOW_DISTANCE: float = 2.4

var body: PlayerCharacter
var nav_agent: NavigationAgent3D
var leader: PlayerCharacter
var chalk_ref: ChalkSystem
var level_ref: CanyonLevel

var gap_wait_timer: float = 0.0
var bridge_requested_for_gap: bool = false

func setup(p_body: PlayerCharacter, p_leader: PlayerCharacter, p_chalk: ChalkSystem, p_level: CanyonLevel) -> void:
	body = p_body
	leader = p_leader
	chalk_ref = p_chalk
	level_ref = p_level

	nav_agent = NavigationAgent3D.new()
	nav_agent.name = "BotNavAgent"
	nav_agent.path_desired_distance = 0.6
	nav_agent.target_desired_distance = 1.0
	body.add_child(nav_agent)

func _physics_process(delta: float) -> void:
	if not multiplayer.is_server() or body == null or leader == null:
		return

	_evaluate_gap_assist(delta)
	_steer_toward_leader()

func _evaluate_gap_assist(delta: float) -> void:
	var has_bridge: bool = chalk_ref != null and chalk_ref.get_bridges().size() > 0
	if has_bridge:
		gap_wait_timer = 0.0
		bridge_requested_for_gap = false
		return

	var lx: float = leader.global_position.x
	var near_west_ledge: bool = lx >= GAP_DETECT_X_MIN and lx <= GAP_DETECT_X_MAX and absf(leader.global_position.z) <= 5.5
	var horizontal_speed: float = Vector2(leader.velocity.x, leader.velocity.z).length()

	if near_west_ledge and horizontal_speed <= IDLE_SPEED_THRESHOLD:
		gap_wait_timer += delta
		if gap_wait_timer >= BRIDGE_TRIGGER_DELAY and not bridge_requested_for_gap:
			bridge_requested_for_gap = true
			var z_align: float = clampf(leader.global_position.z, -4.0, 4.0)
			var start_p := Vector3(-2.6, 0.0, z_align)
			var end_p := Vector3(2.6, 0.0, z_align)
			chalk_ref.request_bridge(start_p, end_p)
	else:
		gap_wait_timer = 0.0

func _steer_toward_leader() -> void:
	var target_pos: Vector3 = leader.global_position + Vector3(-1.5, 0.0, 1.5)
	var dist_to_leader: float = body.global_position.distance_to(leader.global_position)
	if dist_to_leader <= FOLLOW_DISTANCE:
		body.override_input = {"move": Vector2.ZERO, "jump": false, "interact": false, "yaw": 0.0}
		return

	nav_agent.target_position = target_pos
	var next_pos: Vector3 = nav_agent.get_next_path_position()
	var to_next: Vector3 = next_pos - body.global_position
	to_next.y = 0.0

	if to_next.length_squared() < 0.04:
		body.override_input = {"move": Vector2.ZERO, "jump": false, "interact": false, "yaw": 0.0}
		return

	var dir: Vector3 = to_next.normalized()
	# Convert world XZ direction into PlayerCharacter local input space (yaw=0 -> +X right, -Z forward)
	var move_2d := Vector2(dir.x, -dir.z)
	body.override_input = {
		"move": move_2d,
		"jump": false,
		"interact": false,
		"yaw": 0.0
	}
