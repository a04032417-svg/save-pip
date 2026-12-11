class_name PlayerCharacter
extends CharacterBody3D

var stun_count: int = 0
## SS-F8a: the Knight's "Steady" was used this raid (host).
var steady_used := false
var visual_slot: int = 0
## Earned airship wardrobe trim for this player ("" for none); chosen on the airship.
var trim: String = ""
var carry_speed_factor: float = 1.0
var avatar: Node3D

const BASE_SPEED: float = 6.5
const CARRY_SLOWDOWN: float = 0.65 # 35% slower when carrying treasure
const JUMP_VELOCITY: float = 6.8
const GRAVITY: float = 18.0
const FEET_OFFSET := 0.85
const COYOTE_TIME: float = 0.12
const JUMP_BUFFER_TIME: float = 0.14

@export var peer_id: int = 1
@export var is_bot: bool = false
@export var sync_position: Vector3 = Vector3.ZERO
@export var sync_yaw: float = 0.0
@export var anim_state: String = "idle"
@export var is_carrying: bool = false
@export var is_stunned: bool = false

## Host-side hook pull (SS-M3): gravity is off and the pull ends at the anchor or on a wall.
const HOOK_SECONDS: float = 0.6
const HOOK_MAX_SPEED: float = 26.0
var hook_target := Vector3.INF
var hook_time_left: float = 0.0
var hook_speed: float = 0.0
var hook_best: float = INF

var coyote_timer: float = 0.0
var jump_buffer_timer: float = 0.0
var _spring_launch := Vector3.ZERO
var _spring_push := Vector3.ZERO
var spawn_point: Vector3 = Vector3(-9.0, 1.2, 0.0)

var spring_arm: SpringArm3D
var camera: Camera3D
var camera_phase: float = 0.0
var body_mesh: MeshInstance3D
var hands_mesh: MeshInstance3D
var body_mat: StandardMaterial3D
var synchronizer: MultiplayerSynchronizer

# External override for bot or scripted test steering
var override_input: Dictionary = {}
## SS-46: the last jump count seen from this player's input stream (-1: none yet).
var _last_jump_seq := -1

## Facing follows the movement direction at this rate (1/s); high enough to feel instant on a tap.
const TURN_RATE := 16.0
## SS-M5.1 camera: hold the right mouse button and drag to orbit; the wheel zooms within these limits.
const ORBIT_SPEED := 0.006
const PITCH_LIMITS := Vector2(-62.0, -14.0)
const ZOOM_LIMITS := Vector2(6.5, 15.0)
const JOYPAD_DEADZONE := 0.24
var _joypad := -1
var _joy_aim := Vector2.INF
var _aim_mark: Label

func _ready() -> void:
	collision_layer = 2
	collision_mask = 1 | 8 # World + Bridges
	_build_visuals()
	_build_synchronizer()
	if not is_bot and peer_id == Net.my_id():
		_build_camera()

func _build_visuals() -> void:
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = FEET_OFFSET * 2.0
	col.shape = cap
	add_child(col)

	if Net.island_mode:
		if DisplayServer.get_name() != "headless":
			avatar = load("res://m2/avatar.gd").new()
			avatar.position.y = -FEET_OFFSET
			add_child(avatar)
			avatar.setup(visual_slot, trim)
		return

	body_mesh = MeshInstance3D.new()
	var cap_mesh := CapsuleMesh.new()
	cap_mesh.radius = 0.4
	cap_mesh.height = 1.7
	body_mat = StandardMaterial3D.new()
	if is_bot:
		body_mat.albedo_color = Color(0.25, 0.72, 0.92)
	elif peer_id == 1:
		body_mat.albedo_color = Color(0.95, 0.65, 0.20)
	else:
		body_mat.albedo_color = Color(0.45, 0.88, 0.35)
	body_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	body_mesh.mesh = cap_mesh
	body_mesh.material_override = body_mat
	add_child(body_mesh)

	hands_mesh = MeshInstance3D.new()
	var hands_box := BoxMesh.new()
	hands_box.size = Vector3(0.7, 0.2, 0.35)
	hands_mesh.mesh = hands_box
	hands_mesh.position = Vector3(0.0, 0.15, -0.35)
	add_child(hands_mesh)

func _build_camera() -> void:
	spring_arm = SpringArm3D.new()
	spring_arm.position = Vector3(0.0, 2.05 if Net.island_mode else 1.3, 0.0)
	spring_arm.spring_length = 10.25 if Net.island_mode else 6.5
	spring_arm.rotation_degrees = Vector3(-35.0, -60.0, 0.0) if Net.island_mode else Vector3(-24.0, 0.0, 0.0)
	if Net.island_mode:
		spring_arm.collision_mask = 1 | 32
		var probe := SphereShape3D.new()
		probe.radius = 0.29
		spring_arm.shape = probe
		spring_arm.margin = 0.16
		spring_arm.add_excluded_object(get_rid())
	add_child(spring_arm)

	camera = Camera3D.new()
	camera.current = true
	spring_arm.add_child(camera)
	if Net.island_mode:
		camera.fov = 65.0
		preload("res://m2/camera_look.gd").set_distant_blur(camera, 32.0)

func _build_synchronizer() -> void:
	synchronizer = MultiplayerSynchronizer.new()
	synchronizer.name = "PlayerSync"
	var config := SceneReplicationConfig.new()
	config.add_property(NodePath(".:sync_position"))
	config.add_property(NodePath(".:sync_yaw"))
	config.add_property(NodePath(".:anim_state"))
	config.add_property(NodePath(".:is_carrying"))
	config.add_property(NodePath(".:is_stunned"))
	synchronizer.replication_config = config
	synchronizer.set_multiplayer_authority(1)
	add_child(synchronizer)

func _process(delta: float) -> void:
	if not is_bot and peer_id == Net.my_id() and override_input.is_empty():
		# SS-F4b (owner #19): the hero stands still behind a menu while the online raid keeps running.
		var live := not SketchRaidOverlay.menu_open
		var move_vec := Vector2.ZERO
		if live:
			move_vec = (Input.get_vector("move_left", "move_right", "move_forward", "move_back")
				+ Touch.move_vector).limit_length()
		var jump_pressed := live and Input.is_action_just_pressed("jump")
		var interact_pressed := live and Input.is_action_just_pressed("interact")
		var yaw: float = spring_arm.rotation.y if spring_arm != null else 0.0
		if Net.island_mode and spring_arm != null:
			if live:
				_update_camera_input(delta)
			else:
				_update_aim_mark(false)
			yaw = spring_arm.rotation.y
			var motion := move_vec.length()
			camera_phase += delta * lerpf(2.2, 7.3, motion)
			var smoothing := 1.0 - exp(-delta * 7.0)
			camera.fov = lerpf(camera.fov, 65.0 + motion * 2.0, smoothing)
			camera.v_offset = lerpf(camera.v_offset, sin(camera_phase) * 0.052 * motion, smoothing)
			camera.h_offset = lerpf(camera.h_offset, cos(camera_phase * 0.5) * 0.086 * motion, smoothing)
		Net.send_input_state(move_vec, jump_pressed, interact_pressed, yaw)

	_apply_animation_visuals()

func _input(event: InputEvent) -> void:
	if spring_arm == null or not Net.island_mode or SketchRaidOverlay.menu_open:
		return
	if event is InputEventJoypadButton and event.pressed:
		_joypad = event.device
	elif event is InputEventJoypadMotion and absf(event.axis_value) > JOYPAD_DEADZONE:
		_joypad = event.device
	elif (event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION) 			or (event is InputEventScreenTouch and event.pressed):
		_joypad = -1
		_joy_aim = Vector2.INF

func _update_camera_input(delta: float) -> void:
	var turn := Input.get_axis("camera_left", "camera_right")
	var pitch := 0.0
	var bounds := get_viewport().get_visible_rect()
	var controller_active := _joypad in Input.get_connected_joypads()
	if controller_active:
		var right_y := Input.get_joy_axis(_joypad, JOY_AXIS_RIGHT_Y)
		pitch = signf(right_y) * inverse_lerp(JOYPAD_DEADZONE, 1.0, maxf(absf(right_y), JOYPAD_DEADZONE))
		var stick := Vector2(turn, pitch).limit_length()
		var game := get_parent().get_parent()
		var chalk := game.get("chalk") as ChalkSystem
		if chalk != null and chalk.is_joypad_stroke():
			_joy_aim = (joypad_aim() + stick * delta * 500.0).clamp(bounds.position, bounds.end)
			turn = 0.0
			pitch = 0.0
		elif stick != Vector2.ZERO:
			_joy_aim = Vector2.INF
	var orbit := Touch.take_orbit()
	var rotation_delta := orbit * ORBIT_SPEED + Vector2(turn, pitch * 0.8) * delta * 1.95
	if rotation_delta != Vector2.ZERO:
		_orbit_camera(rotation_delta)
	_update_aim_mark(controller_active)

func joypad_aim() -> Vector2:
	var viewport := get_viewport()
	if not is_instance_valid(viewport):
		return Vector2.ZERO
	var bounds := viewport.get_visible_rect()
	return _joy_aim.clamp(bounds.position, bounds.end) if _joy_aim.is_finite() else bounds.get_center()

func _update_aim_mark(show_mark: bool) -> void:
	if show_mark and _aim_mark == null:
		var layer := CanvasLayer.new()
		layer.layer = 8
		add_child(layer)
		_aim_mark = Label.new()
		_aim_mark.text = "+"
		_aim_mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_aim_mark.add_theme_color_override("font_color", Color("#fff2d3"))
		_aim_mark.add_theme_color_override("font_outline_color", Color("#183140"))
		_aim_mark.add_theme_constant_override("outline_size", 4)
		layer.add_child(_aim_mark)
	if _aim_mark != null:
		_aim_mark.visible = show_mark
		_aim_mark.position = joypad_aim() - _aim_mark.size * 0.5

func _orbit_camera(rotation_delta: Vector2) -> void:
	spring_arm.rotation.y -= rotation_delta.x
	spring_arm.rotation_degrees.x = clampf(spring_arm.rotation_degrees.x - rad_to_deg(rotation_delta.y),
		PITCH_LIMITS.x, PITCH_LIMITS.y)

func _unhandled_input(event: InputEvent) -> void:
	if spring_arm == null or not Net.island_mode or SketchRaidOverlay.menu_open:
		return
	if event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_RIGHT):
		_orbit_camera(event.relative * ORBIT_SPEED)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		var step := -0.8 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 0.8
		spring_arm.spring_length = clampf(spring_arm.spring_length + step, ZOOM_LIMITS.x, ZOOM_LIMITS.y)
		get_viewport().set_input_as_handled()

func _consume_jump_presses() -> void:
	var inp: Dictionary = override_input if not override_input.is_empty() else Net.get_peer_input(peer_id)
	if inp.has("jump_seq"):
		_last_jump_seq = maxi(_last_jump_seq, int(inp["jump_seq"]))

## SS-46: (jump now? 1/0, count to remember) for a press count from a player's input stream; a Vector2i,
## so nothing is allocated per physics frame (Gemini on #50). The first packet seen (a new or rejoined
## player) only sets the baseline, jumping if it carries the press itself. An older count is a late
## packet and is ignored (Gemini on #50: no double jump on reordering); only a big drop means the
## sender restarted its counter, which is a new baseline.
const JUMP_RESTART_GAP := 64

static func jump_edge(last_seq: int, seq: int, pressed: bool) -> Vector2i:
	if last_seq < 0 or seq < last_seq - JUMP_RESTART_GAP:
		return Vector2i(1 if pressed else 0, seq)
	if seq <= last_seq:
		return Vector2i(0, last_seq)
	return Vector2i(1, seq)

func _physics_process(delta: float) -> void:
	if Net.is_server_active():
		_simulate_host_physics(delta)
		sync_position = global_position
		sync_yaw = rotation.y
	else:
		global_position = global_position.lerp(sync_position, 0.35)
		rotation.y = lerp_angle(rotation.y, sync_yaw, 0.35)

func _simulate_host_physics(delta: float) -> void:
	if global_position.y < -8.0:
		respawn_at_checkpoint()
		return

	# SS-46 (Codex P2 on #50): presses made while the player cannot jump (stunned, pulled by the hook)
	# are used up now, so they never turn into a late jump afterwards.
	if is_stunned or hook_target.is_finite():
		_consume_jump_presses()

	if is_stunned:
		_spring_launch = Vector3.ZERO
		_spring_push = Vector3.ZERO
		velocity = Vector3.ZERO
		hook_target = Vector3.INF
		anim_state = "cover_head"
		return

	if hook_target.is_finite():
		_step_hook(delta)
		return

	var inp: Dictionary = override_input if not override_input.is_empty() else Net.get_peer_input(peer_id)
	var move_2d: Vector2 = inp.get("move", Vector2.ZERO)
	var wants_jump: bool = inp.get("jump", false)
	if inp.has("jump_seq"): # a human's stream: jump once per new press count, even if the press packet was lost
		var edge := PlayerCharacter.jump_edge(_last_jump_seq, int(inp["jump_seq"]), wants_jump)
		wants_jump = edge.x == 1
		_last_jump_seq = edge.y
	var cam_yaw: float = inp.get("yaw", 0.0)

	if is_on_floor():
		coyote_timer = COYOTE_TIME
	else:
		coyote_timer = maxf(0.0, coyote_timer - delta)

	if wants_jump:
		jump_buffer_timer = JUMP_BUFFER_TIME
		if not override_input.is_empty():
			override_input["jump"] = false
	else:
		jump_buffer_timer = maxf(0.0, jump_buffer_timer - delta)

	if not is_on_floor():
		velocity.y -= GRAVITY * delta

	if jump_buffer_timer > 0.0 and coyote_timer > 0.0:
		velocity.y = JUMP_VELOCITY
		jump_buffer_timer = 0.0
		coyote_timer = 0.0

	var basis_rot := Basis(Vector3.UP, cam_yaw)
	var forward: Vector3 = basis_rot * Vector3.FORWARD
	var right: Vector3 = basis_rot * Vector3.RIGHT
	var dir: Vector3 = (right * move_2d.x - forward * move_2d.y)
	if dir.length() > 1.0:
		dir = dir.normalized()

	var speed: float = BASE_SPEED * (CARRY_SLOWDOWN * carry_speed_factor if is_carrying else 1.0)
	# SS-F8a (owner #12): the Barbarian carries at full speed, the Rogue is quicker empty-handed.
	if is_carrying and visual_slot == SketchHeroes.BARBARIAN:
		speed = BASE_SPEED
	elif not is_carrying and visual_slot == SketchHeroes.ROGUE:
		speed = BASE_SPEED * SketchHeroes.LIGHT_FEET
	if _spring_launch != Vector3.ZERO:
		velocity.y = _spring_launch.y
		_spring_push = Vector3(_spring_launch.x, 0, _spring_launch.z)
		_spring_launch = Vector3.ZERO
		coyote_timer = 0.0
		jump_buffer_timer = 0.0
	velocity.x = dir.x * speed + _spring_push.x
	velocity.z = dir.z * speed + _spring_push.z
	_spring_push = _spring_push.move_toward(Vector3.ZERO, 15.0 * delta)

	if dir.length_squared() > 0.01:
		# Turn smoothly instead of snapping to the new direction (SS-M5.1 motion pass).
		rotation.y = lerp_angle(rotation.y, atan2(-dir.x, -dir.z), 1.0 - exp(-delta * TURN_RATE))

	move_and_slide()

	if not is_on_floor():
		anim_state = "jump"
	elif dir.length_squared() > 0.05:
		anim_state = "carry_run" if is_carrying else "run"
	else:
		anim_state = "carry_idle" if is_carrying else "idle"

func queue_spring_launch(impulse: Vector3) -> bool:
	if not Net.is_server_active() or is_stunned or not is_on_floor() or _spring_launch != Vector3.ZERO:
		return false
	_spring_launch = impulse
	return true

func begin_hook(target: Vector3) -> void:
	if not Net.is_server_active() or is_stunned:
		return
	hook_target = target
	hook_time_left = HOOK_SECONDS
	# Constant pull speed for a smooth, readable flight (no speed-up at the end).
	hook_speed = minf(global_position.distance_to(target) / HOOK_SECONDS, HOOK_MAX_SPEED)
	hook_best = INF

func is_hooking() -> bool:
	return hook_target.is_finite()

func _step_hook(delta: float) -> void:
	var to := hook_target - global_position
	hook_time_left -= delta
	if to.length() < 0.45:
		_end_hook(true)
		return
	if hook_time_left <= -0.2:
		_end_hook(false)
		return
	velocity = to.normalized() * maxf(hook_speed, 4.0)
	anim_state = "jump"
	move_and_slide()
	# Any collision that stops progress (flat or slanted wall, ledge lip) ends the pull,
	# instead of trusting the post-slide velocity.
	var left := hook_target.distance_to(global_position)
	if left > hook_best - 0.02 and get_slide_collision_count() > 0:
		_end_hook(false)
		return
	hook_best = minf(hook_best, left)

func _end_hook(arrived: bool) -> void:
	var flat := Vector3(hook_target.x - global_position.x, 0.0, hook_target.z - global_position.z)
	hook_target = Vector3.INF
	hook_time_left = 0.0
	# On arrival keep a little forward drift so the player lands on the ledge instead of dropping.
	velocity = flat.normalized() * 2.5 if arrived and flat.length() > 0.01 else Vector3.ZERO

func _apply_animation_visuals() -> void:
	if avatar != null:
		avatar.update_pose(anim_state, is_carrying)
		return
	if hands_mesh == null:
		return
	match anim_state:
		"cover_head":
			hands_mesh.position = Vector3(0.0, 0.72, -0.1)
			hands_mesh.scale = Vector3(1.1, 1.4, 1.1)
		"carry_run", "carry_idle":
			hands_mesh.position = Vector3(0.0, 0.35, -0.45)
			hands_mesh.scale = Vector3(1.2, 1.0, 1.2)
		_:
			hands_mesh.position = Vector3(0.0, 0.15, -0.35)
			hands_mesh.scale = Vector3.ONE

func trigger_bee_catch() -> void:
	trigger_monster_catch()

func trigger_monster_catch() -> void:
	if not Net.is_server_active() or is_stunned:
		return
	if Net.lobby_enabled and visual_slot == SketchHeroes.KNIGHT and not steady_used:
		# SS-F8a: the Knight shrugs off the first catch of each raid (a short stagger, no trip back).
		steady_used = true
		_rpc_steady.rpc()
		return
	is_stunned = true
	stun_count += 1
	anim_state = "cover_head"
	_rpc_fade_and_respawn.rpc()
	await get_tree().create_timer(0.3).timeout
	respawn_at_checkpoint()
	is_stunned = false

@rpc("authority", "call_local", "reliable")
func _rpc_steady() -> void:
	SketchSound.play("hit", -6.0, 1.3)
	if body_mat != null:
		var flash := create_tween()
		flash.tween_property(self, "scale", Vector3.ONE * 1.12, 0.08)
		flash.tween_property(self, "scale", Vector3.ONE, 0.18)

@rpc("authority", "call_local", "reliable")
func _rpc_fade_and_respawn() -> void:
	if body_mat == null:
		return
	var tw: Tween = create_tween()
	tw.tween_property(body_mat, "albedo_color:a", 0.15, 0.15)
	tw.tween_property(body_mat, "albedo_color:a", 1.0, 0.15)

func respawn_at_checkpoint() -> void:
	hook_target = Vector3.INF
	global_position = spawn_point
	sync_position = spawn_point
	_spring_launch = Vector3.ZERO
	_spring_push = Vector3.ZERO
	velocity = Vector3.ZERO
