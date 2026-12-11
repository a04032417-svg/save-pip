class_name BogGhost
extends Node3D
## Lantern-shy bog ghost (SS-M3). Host-simulated: it drifts toward the nearest player, rustles
## visibly before it lunges (readable counterplay), and will not stay inside lantern light.

enum State { IDLE, STALK, RUSTLE, LUNGE, RECOVER, FLEE }

const SENSE_RANGE := 18.0
const STALK_SPEED := 2.4
const RUSTLE_RANGE := 3.5
const RUSTLE_SECONDS := 0.8
const LUNGE_SPEED := 9.0
const LUNGE_SECONDS := 0.45
const RECOVER_SECONDS := 1.2
const FLEE_SPEED := 3.6
const CATCH_RADIUS := 1.0
const HOVER := 0.9
const VERTICAL_REACH := 1.2
## Hysteresis around lantern light: once fleeing, keep going until this far outside the light,
## and never step back inside it while stalking, so the ghost lurks at the edge instead of jittering.
const LIGHT_MARGIN := 1.5

@export var sync_position := Vector3.ZERO
@export var state: int = State.IDLE

var players_root: Node3D
var chalk_ref: ChalkSystem
var timer := 0.0
var lunge_dir := Vector3.ZERO
var rustles := 0
var catches := 0
var _body: MeshInstance3D

func _ready() -> void:
	_build_visuals()
	var sync := MultiplayerSynchronizer.new()
	sync.name = "GhostSync"
	var config := SceneReplicationConfig.new()
	config.add_property(NodePath(".:sync_position"))
	config.add_property(NodePath(".:state"))
	sync.replication_config = config
	sync.set_multiplayer_authority(1)
	add_child(sync)
	sync_position = global_position

func reset_for_replay(spawn: Vector3) -> void:
	global_position = spawn
	sync_position = spawn
	state = State.IDLE
	timer = 0.0
	lunge_dir = Vector3.ZERO

func _build_visuals() -> void:
	var mat := M3Look.spirit(Color(0.62, 0.93, 0.84, 0.5), Color(0.75, 1.0, 0.92), 1.8)
	_body = MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.55
	capsule.height = 1.55
	_body.mesh = capsule
	_body.material_override = mat
	add_child(_body)
	var eye_mat := StandardMaterial3D.new()
	eye_mat.albedo_color = Color("#183140")
	for side: float in [-0.16, 0.16]:
		var eye := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = 0.08
		sphere.height = 0.16
		eye.mesh = sphere
		eye.material_override = eye_mat
		eye.position = Vector3(side, 0.25, -0.4)
		add_child(eye)

func _process(_delta: float) -> void:
	if _body == null:
		return
	# Readable telegraph on every peer: shiver while rustling, stretch while lunging.
	match state:
		State.RUSTLE:
			_body.position.x = sin(Time.get_ticks_msec() * 0.06) * 0.08
			_body.scale = Vector3.ONE * 1.12 # puffs up while it warns
		State.LUNGE:
			_body.position.x = 0.0
			_body.scale = Vector3(0.8, 0.8, 1.35)
		State.FLEE:
			_body.position.x = 0.0
			_body.scale = Vector3(0.85, 0.85, 0.85)
		_:
			_body.position.x = 0.0
			_body.scale = Vector3.ONE

func _physics_process(delta: float) -> void:
	if not Net.is_server_active():
		global_position = global_position.lerp(sync_position, 0.35)
		return
	# SS-F1b (Codex #52): nothing hunts behind the result card once the raid is over (as the ram).
	if chalk_ref != null and chalk_ref.island_round != null \
			and int(chalk_ref.island_round.phase) >= SketchRound.Phase.ESCAPED:
		return
	step(delta)
	sync_position = global_position

func step(delta: float) -> void:
	var lantern := _lantern_over(global_position, 0.0)
	if lantern != null and state != State.RECOVER:
		state = State.FLEE
	match state:
		State.FLEE:
			var near := _lantern_over(global_position, LIGHT_MARGIN)
			if near == null:
				state = State.STALK
				return
			var away := global_position - near.position
			away.y = 0.0
			global_position += (away.normalized() if away.length() > 0.01 else Vector3.BACK) * FLEE_SPEED * delta
		State.IDLE, State.STALK:
			var target := _nearest_player()
			if target == null:
				state = State.IDLE
				return
			state = State.STALK
			var to := target.global_position - global_position
			to.y = 0.0
			if to.length() <= RUSTLE_RANGE:
				state = State.RUSTLE
				timer = RUSTLE_SECONDS
				rustles += 1
				lunge_dir = to.normalized() if to.length() > 0.01 else Vector3.FORWARD
				return
			var next := global_position + to.normalized() * STALK_SPEED * SketchRound.pace * delta
			if _lantern_over(next, LIGHT_MARGIN * 0.5) != null:
				return # Lurk at the edge of the light.
			global_position = next
			global_position.y = lerpf(global_position.y, target.global_position.y + HOVER, 0.1)
		State.RUSTLE:
			timer -= delta
			var target := _nearest_player()
			if target != null:
				var to := target.global_position - global_position
				to.y = 0.0
				if to.length() > 0.01:
					lunge_dir = to.normalized()
			if timer <= 0.0:
				state = State.LUNGE
				timer = LUNGE_SECONDS
		State.LUNGE:
			timer -= delta
			global_position += lunge_dir * LUNGE_SPEED * delta
			var hit := _player_within(CATCH_RADIUS)
			if hit != null:
				if chalk_ref != null and chalk_ref.absorb_catch(hit.global_position):
					global_position -= lunge_dir * 2.5
				else:
					catches += 1
					hit.trigger_bee_catch()
				_recover()
			elif timer <= 0.0:
				_recover()
		State.RECOVER:
			timer -= delta
			if timer <= 0.0:
				state = State.STALK

func _recover() -> void:
	state = State.RECOVER
	timer = RECOVER_SECONDS

func _lantern_over(point: Vector3, margin: float) -> ChalkLantern:
	if chalk_ref == null:
		return null
	for lantern in chalk_ref.get_lanterns():
		if Vector2(point.x - lantern.position.x, point.z - lantern.position.z).length() <= ChalkLantern.LIGHT_RADIUS + margin:
			return lantern
	return null

func _nearest_player() -> Node3D:
	if players_root == null:
		return null
	var best: Node3D = null
	var best_d := SENSE_RANGE
	for child in players_root.get_children():
		var p := child as Node3D
		if p == null or (p is PlayerCharacter and (p as PlayerCharacter).is_stunned):
			continue
		var d := Vector2(p.global_position.x - global_position.x, p.global_position.z - global_position.z).length()
		if d < best_d:
			best_d = d
			best = p
	return best

func _player_within(radius: float) -> PlayerCharacter:
	if players_root == null:
		return null
	for child in players_root.get_children():
		var p := child as PlayerCharacter
		if p == null or p.is_stunned:
			continue
		var d := Vector2(p.global_position.x - global_position.x, p.global_position.z - global_position.z).length()
		# SS-F1b (Codex #49): a player on a ledge above or below (or in the air) is out of its reach.
		var feet_gap := absf(p.global_position.y - (global_position.y - HOVER))
		if d <= radius and feet_gap <= VERTICAL_REACH:
			return p
	return null
