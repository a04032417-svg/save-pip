class_name RollingRam
extends Node3D
## The host picks a target, fixes the heading at windup, and resolves all movement and catches.

enum State { IDLE, WINDUP, ROLLING, SKIDDING, BOUNCING, RECOVERING }

const WINDUP_TIME := 0.85
const ROLL_TIME := 0.92
const SKID_TIME := 0.46
const RECOVERY_TIME := 1.25
const SIGHT_RANGE := 7.0
const CATCH_RADIUS := 1.15

@export var sync_position := Vector3.ZERO
@export var sync_yaw := 0.0
@export var state := State.IDLE

var chalk: ChalkSystem
var players_root: Node3D
var _remaining := 0.0
var _heading := Vector3.FORWARD
var _vertical_speed := 0.0
var _last_floor := 0.0
var _body: Node3D
var _warning: Node3D

func _ready() -> void:
	sync_position = global_position
	var replication := SceneReplicationConfig.new()
	for key in ["sync_position", "sync_yaw", "state"]:
		replication.add_property(NodePath(".:" + key))
	var sync := MultiplayerSynchronizer.new()
	sync.name = "RamSync"
	sync.replication_config = replication
	add_child(sync)
	if DisplayServer.get_name() != "headless":
		_build_visuals()

func reset_ram(spawn: Vector3) -> void:
	global_position = spawn
	sync_position = spawn
	rotation.y = 0.0
	sync_yaw = 0.0
	_heading = Vector3.FORWARD
	_vertical_speed = 0.0
	_remaining = 0.0
	state = State.IDLE

func _physics_process(delta: float) -> void:
	if not Net.is_server_active():
		global_position = global_position.lerp(sync_position, minf(1.0, delta * 16.0))
		rotation.y = lerp_angle(rotation.y, sync_yaw, minf(1.0, delta * 16.0))
		return
	if not Net.shot_path.is_empty() or (chalk.island_round != null and chalk.island_round.phase >= chalk.island_round.Phase.ESCAPED):
		return
	_remaining -= delta
	match state:
		State.IDLE:
			var target := _nearest_player(SIGHT_RANGE)
			if target != null:
				_heading = (target.global_position - global_position).slide(Vector3.UP).normalized()
				if _heading != Vector3.ZERO:
					rotation.y = atan2(-_heading.x, -_heading.z)
					_enter(State.WINDUP, WINDUP_TIME)
		State.WINDUP:
			if _remaining <= 0.0:
				_enter(State.ROLLING, ROLL_TIME)
		State.ROLLING, State.SKIDDING:
			_roll(delta)
		State.BOUNCING:
			_bounce(delta)
		State.RECOVERING:
			if _remaining <= 0.0:
				_enter(State.IDLE, 0.0)
	sync_position = global_position
	sync_yaw = rotation.y

## SS-M5.2 "fast ram" stages: wind-up, skid and recovery run faster (the roll itself keeps its length).
var tempo := 1.0

func _enter(next: State, seconds: float) -> void:
	state = next
	_remaining = seconds if next == State.ROLLING else seconds / (tempo * SketchRound.pace) # the surge shortens windup and recovery

func _roll(delta: float) -> void:
	var rolling := state == State.ROLLING
	var next := global_position + _heading * (11.0 if rolling else 7.0) * delta
	var floor_hit := _floor_at(next)
	if _remaining <= 0.0 or floor_hit.is_empty() or _wall_between(next):
		_enter(State.RECOVERING, RECOVERY_TIME)
		return
	next.y = floor_hit.position.y
	if absf(next.y - global_position.y) > 0.36:
		_enter(State.RECOVERING, RECOVERY_TIME)
		return
	global_position = next
	if not rolling:
		return
	for pad in chalk.get_ground_gadgets("spring"):
		if pad.covers_feet(global_position):
			var impulse := pad.forward_impulse()
			_heading = impulse.slide(Vector3.UP).normalized()
			rotation.y = atan2(-_heading.x, -_heading.z)
			_vertical_speed = impulse.y * 0.82
			_last_floor = global_position.y
			_enter(State.BOUNCING, 0.0)
			return
	for slick in chalk.get_ground_gadgets("slick"):
		if slick.covers_feet(global_position):
			_heading = _heading.rotated(Vector3.UP, 0.84)
			_enter(State.SKIDDING, SKID_TIME)
			return
	var player := _nearest_player(CATCH_RADIUS)
	if player != null:
		if not chalk.absorb_catch(player.global_position):
			player.trigger_monster_catch()
		_enter(State.RECOVERING, RECOVERY_TIME)

func _bounce(delta: float) -> void:
	var step := _heading * 7.0 * delta
	var ahead := global_position + step
	var hit := _floor_at(Vector3(ahead.x, _last_floor, ahead.z))
	if not hit.is_empty() and absf(float(hit.position.y) - _last_floor) < 0.36 and not _wall_between(ahead):
		global_position += step
		_last_floor = hit.position.y
	_vertical_speed -= PlayerCharacter.GRAVITY * delta
	global_position.y += _vertical_speed * delta
	if global_position.y <= _last_floor:
		global_position.y = _last_floor
		_enter(State.RECOVERING, RECOVERY_TIME)

func _floor_at(point: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 0.65, point - Vector3.UP * 0.65, 1 | 8)
	return get_world_3d().direct_space_state.intersect_ray(query)

func _wall_between(next: Vector3) -> bool:
	var lift := Vector3.UP * 0.55
	var query := PhysicsRayQueryParameters3D.create(global_position + lift, next + lift, 1)
	return not get_world_3d().direct_space_state.intersect_ray(query).is_empty()

func _nearest_player(limit: float) -> PlayerCharacter:
	var nearest: PlayerCharacter
	for child in players_root.get_children():
		var player := child as PlayerCharacter
		if player == null or player.is_stunned or player.is_queued_for_deletion():
			continue
		var offset := player.global_position - global_position
		var distance := Vector2(offset.x, offset.z).length()
		if absf(offset.y - PlayerCharacter.FEET_OFFSET) <= 0.8 and distance <= limit:
			limit = distance
			nearest = player
	return nearest

func _process(delta: float) -> void:
	if _body == null:
		return
	_warning.visible = state == State.WINDUP
	if state == State.ROLLING or state == State.SKIDDING or state == State.BOUNCING:
		_body.rotation.x += delta * (15.0 if state == State.ROLLING else 10.0)
		_body.rotation.z = 0.32 if state == State.SKIDDING else 0.0
	else:
		_body.rotation.x = lerp_angle(_body.rotation.x, -0.20 if state == State.WINDUP else 0.0, minf(delta * 8.0, 1.0))
		_body.rotation.z = lerp_angle(_body.rotation.z, 0.44 if state == State.RECOVERING else 0.0, minf(delta * 7.0, 1.0))

func _build_visuals() -> void:
	_body = Node3D.new()
	_body.position.y = 0.92
	add_child(_body)
	var wool := _material(Color("#f2cf9c"))
	var face := _material(Color("#80545b"))
	var horn := _material(Color("#dca75f"))
	var eye := _material(Color("#fffae8"))
	var pupil := _material(Color("#30253d"))
	_piece(_body, SphereMesh.new(), Vector3.ZERO, Vector3(1.55, 1.34, 1.78), wool)
	for side: float in [-1.0, 1.0]:
		for i in 3:
			var tuft := Vector3(side * (0.45 + 0.04 * i), 0.22, 0.54 - 0.46 * i)
			_piece(_body, SphereMesh.new(), tuft, Vector3(0.72, 0.82, 0.77), wool)
		for z: float in [-0.51, 0.54]:
			_piece(_body, SphereMesh.new(), Vector3(side * 0.43, -0.62, z), Vector3(0.33, 0.56, 0.35), face)
	_piece(_body, SphereMesh.new(), Vector3(0, 0.08, -0.77), Vector3(0.84, 0.79, 0.72), face)
	for side: float in [-1.0, 1.0]:
		var coil := TorusMesh.new()
		coil.inner_radius = 0.18
		coil.outer_radius = 0.38
		coil.rings = 18
		coil.ring_segments = 10
		var piece := _piece(_body, coil, Vector3(side * 0.47, 0.18, -0.71), Vector3(0.72, 1.0, 1.03), horn)
		piece.rotation.z = PI * 0.41 * side
		_piece(_body, SphereMesh.new(), Vector3(side * 0.19, 0.13, -1.06), Vector3(0.25, 0.23, 0.12), eye)
		_piece(_body, SphereMesh.new(), Vector3(side * 0.19, 0.13, -1.11), Vector3(0.10, 0.12, 0.06), pupil)
	_warning = Node3D.new()
	add_child(_warning)
	_warning.hide()
	var danger := StandardMaterial3D.new()
	danger.albedo_color = Color("#e8401c") # saturated so it does not wash out on bright sand
	danger.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for i in 9:
		# Wide, bright dashes so the charge lane reads from the gameplay camera (M3 visual gate).
		_piece(_warning, BoxMesh.new(), Vector3(0, 0.055, -1.1 - i * 0.63), Vector3(0.62, 0.022, 0.4), danger)

func _material(color: Color) -> Material:
	return M3Look.toon(color)

func _piece(parent: Node3D, mesh: PrimitiveMesh, p: Vector3, dimensions: Vector3, mat: Material) -> MeshInstance3D:
	if mesh is SphereMesh:
		mesh.radial_segments = 14
		mesh.rings = 7
	var piece := MeshInstance3D.new()
	piece.mesh = mesh
	piece.material_override = mat
	piece.position = p
	piece.scale = dimensions
	parent.add_child(piece)
	return piece
