class_name SnapperCrab
extends Node3D
## SS-N9 (owner's 28 negatives #3 and #9, agreed with Gemini 2026-12-11): the Snapper Crab lives in the
## sea channel of one gap. It never catches anyone; it goes after the drawings. Every SNIP_EVERY seconds
## it climbs to the bridge over its gap, raises its claws for WARN_SECONDS (red ring, horn) and snips the
## bridge away, unless a player is on that bridge or guards the crossing (then it ducks for DUCK_SECONDS).
## Host-simulated. Only one crab warns at a time (Gemini: guarding must not become a chore), and chalk
## recharges as usual, so a snipped bridge can always be drawn again.

enum State { WAIT, WARN, DUCK, CHEER }

const SNIP_EVERY := 22.0
const FIRST_SNIP := 14.0 # the first warning comes a little sooner, so players meet the crab early
const WARN_SECONDS := 2.5
const DUCK_SECONDS := 5.0
const CHEER_SECONDS := 1.2
const GUARD_RADIUS := 3.6 # flat metres from the gap's middle: a player at either bank's edge guards it
const GAP_REACH := 3.0 # a bridge belongs to this gap when its middle is this close to the gap's middle
const WATER_Y := -0.15
const ATLAS := "res://art/gemini/crab/crab_atlas.png"
const GROUP := "snapper_crabs"
enum Frame { IDLE, SCUTTLE_A, SCUTTLE_B, WARN, SNIP, PEEK, HAPPY, DIZZY }

@export var sync_position := Vector3.ZERO
@export var state: int = State.WAIT

var gap_a := Vector3.ZERO
var gap_b := Vector3.ZERO
var players_root: Node3D
var chalk_ref: ChalkSystem
var timer := FIRST_SNIP
var snips := 0
var ducks := 0
var target: ChalkBridge
var _home := Vector3.ZERO
var _sprite: Sprite3D
var _ring: MeshInstance3D
var _announced := false # this raid's first warning was shown on the HUD
var _heard := -1 # the state whose sound already played (on every peer; Gemini critic on #63)

func setup(a: Vector3, b: Vector3) -> void:
	gap_a = a
	gap_b = b
	var mid := (a + b) * 0.5
	_home = Vector3(mid.x, WATER_Y, mid.z + 1.8)
	position = _home
	sync_position = _home

func _ready() -> void:
	add_to_group(GROUP)
	_sprite = SketchCraft.billboard(ATLAS, Frame.PEEK, 1.6)
	_sprite.name = "CrabDoodle"
	add_child(_sprite)
	_ring = MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 0.75
	ring.outer_radius = 0.95
	_ring.mesh = ring
	var red := StandardMaterial3D.new()
	red.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	red.albedo_color = Color("#FF4B72")
	_ring.material_override = red
	_ring.position.y = 0.08
	_ring.visible = false
	add_child(_ring)
	var sync := MultiplayerSynchronizer.new()
	sync.name = "CrabSync"
	var config := SceneReplicationConfig.new()
	config.add_property(NodePath(".:sync_position"))
	config.add_property(NodePath(".:state"))
	sync.replication_config = config
	sync.set_multiplayer_authority(1)
	add_child(sync)

func reset_for_replay() -> void:
	position = _home
	sync_position = _home
	state = State.WAIT
	timer = FIRST_SNIP
	target = null
	_announced = false

func _process(_delta: float) -> void:
	var t := Time.get_ticks_msec() * 0.001
	var frame: int = Frame.PEEK
	match state:
		State.WARN:
			frame = Frame.WARN if fmod(t, 0.4) < 0.3 else Frame.IDLE
			_sprite.position.x = sin(t * 40.0) * 0.05
		State.DUCK:
			frame = Frame.DIZZY if timer > DUCK_SECONDS - 0.8 else Frame.PEEK
		State.CHEER:
			frame = Frame.SNIP if timer > CHEER_SECONDS - 0.4 else Frame.HAPPY
		_:
			frame = Frame.SCUTTLE_A if fmod(t, 0.5) < 0.25 else Frame.SCUTTLE_B
			if global_position.distance_to(_home) < 0.3:
				frame = Frame.PEEK
	if state != State.WARN:
		_sprite.position.x = 0.0
	SketchCraft.show_frame(_sprite, frame)
	if state != _heard:
		if state == State.WARN:
			SketchSound.play("horn", -8.0, 1.6)
		elif state == State.CHEER:
			SketchSound.play("hit", -4.0, 1.3)
		_heard = state
	_ring.visible = state == State.WARN
	if _ring.visible and not _announced:
		_announced = true
		var hud: Variant = chalk_ref.island_round.get("hud") if chalk_ref != null and chalk_ref.island_round != null else null
		if hud != null and is_instance_valid(hud):
			hud.flash("Snapper Crab! Stand by the crossing or it snips the bridge.")
	if _ring.visible:
		_ring.scale = Vector3.ONE * (1.0 + 0.15 * sin(t * 12.0))

func _physics_process(delta: float) -> void:
	if not Net.is_server_active():
		global_position = global_position.lerp(sync_position, 0.35)
		return
	if chalk_ref != null and chalk_ref.island_round != null \
			and int(chalk_ref.island_round.phase) >= SketchRound.Phase.ESCAPED:
		return
	step(delta)
	sync_position = global_position

func step(delta: float) -> void:
	timer -= delta
	match state:
		State.WAIT:
			global_position = global_position.move_toward(_home, 2.0 * delta)
			if timer > 0.0:
				return
			target = bridge_over_gap()
			if target == null or _other_crab_warning():
				timer = 2.0 # nothing to snip yet (or another crab is busy): look again soon
				return
			state = State.WARN
			timer = WARN_SECONDS
		State.WARN:
			if not is_instance_valid(target) or target.is_queued_for_deletion():
				_back_to_wait(SNIP_EVERY)
				return
			var mid := (target.start_point + target.end_point) * 0.5
			global_position = global_position.move_toward(Vector3(mid.x, mid.y, mid.z + 1.0), 4.0 * delta) # up on the deck's edge
			if guarded():
				state = State.DUCK
				timer = DUCK_SECONDS
				ducks += 1
				return
			if timer <= 0.0:
				target.queue_free()
				target = null
				snips += 1
				state = State.CHEER
				timer = CHEER_SECONDS
		State.DUCK:
			global_position = global_position.move_toward(_home, 3.0 * delta)
			if timer <= 0.0:
				_back_to_wait(SNIP_EVERY * 0.5)
		State.CHEER:
			if timer <= 0.0:
				_back_to_wait(SNIP_EVERY)

func _back_to_wait(after: float) -> void:
	state = State.WAIT
	timer = after
	target = null

## The newest bridge spanning this crab's gap, or null.
func bridge_over_gap() -> ChalkBridge:
	if chalk_ref == null:
		return null
	var mid := (gap_a + gap_b) * 0.5
	var best: ChalkBridge = null
	for bridge in chalk_ref.get_bridges():
		var centre := (bridge.start_point + bridge.end_point) * 0.5
		if Vector2(centre.x - mid.x, centre.z - mid.z).length() <= GAP_REACH:
			best = bridge
	return best

## A player on the bridge, or standing by the crossing, keeps the crab away.
func guarded() -> bool:
	if is_instance_valid(target) and chalk_ref != null and chalk_ref._someone_on_bridge(target):
		return true
	if players_root == null:
		return false
	var mid := (gap_a + gap_b) * 0.5
	for child in players_root.get_children():
		var p := child as Node3D
		if p != null and p.global_position.y > -1.0 \
				and Vector2(p.global_position.x - mid.x, p.global_position.z - mid.z).length() <= GUARD_RADIUS:
			return true
	return false

func _other_crab_warning() -> bool:
	for node in get_tree().get_nodes_in_group(GROUP):
		if node != self and int(node.get("state")) == State.WARN:
			return true
	return false
