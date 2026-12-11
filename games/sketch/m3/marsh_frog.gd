class_name MarshFrog
extends Node3D
## Marsh frog (SS-M3). Host-simulated and rooted in place. It inflates its throat and paints an
## aim line, locks the aim for the last moment (so a sidestep dodges), then shoots its tongue.
## The first player hit is pulled toward the frog and drops any loot where they stood; nobody dies.
## A Shield blocks the tongue and breaks; a Decoy draws the aim.

enum State { IDLE, INFLATE, RECOVER }

const RANGE := 7.0
const INFLATE_SECONDS := 0.9
const AIM_LOCK_SECONDS := 0.25
const RECOVER_SECONDS := 2.0
const TONGUE_WIDTH := 0.7
## The pull stops this far from the frog so a dropped or carried prize stays reachable (Gemini).
const PULL_STOP := 1.5

@export var sync_position := Vector3.ZERO
@export var state: int = State.IDLE
@export var aim_dir := Vector3.FORWARD
@export var inflate_left := 0.0
## Bumped on every tongue so all peers flash the tongue along aim_dir for tongue_reach metres.
@export var tongue_flash := 0
@export var tongue_reach := RANGE

var players_root: Node3D
var chalk_ref: ChalkSystem
var loot_root: Node
var timer := 0.0
var tongues := 0
var pulls := 0
var blocked := 0
var decoy_hits := 0
var _sac: MeshInstance3D
var _aim_line: MeshInstance3D
var _tongue: MeshInstance3D
var _seen_flash := 0
var _tongue_left := 0.0
var _target: Node3D

func _ready() -> void:
	_build_visuals()
	var sync := MultiplayerSynchronizer.new()
	sync.name = "FrogSync"
	var config := SceneReplicationConfig.new()
	for field in ["sync_position", "state", "aim_dir", "inflate_left", "tongue_flash", "tongue_reach"]:
		config.add_property(NodePath(".:" + field))
	sync.replication_config = config
	sync.set_multiplayer_authority(1)
	add_child(sync)
	sync_position = global_position

func reset_for_replay(spawn: Vector3) -> void:
	global_position = spawn
	sync_position = spawn
	state = State.IDLE
	timer = 0.0
	inflate_left = 0.0
	aim_dir = Vector3.ZERO
	_target = null
	_tongue_left = 0.0

func _build_visuals() -> void:
	# Orange skin so the frog stands apart from the marsh grass (M3 visual gate).
	var skin := M3Look.toon(Color("#ef7f2a"))
	var belly := M3Look.toon(Color("#ffe38a"))
	var body := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.7
	sphere.height = 1.0
	body.mesh = sphere
	body.material_override = skin
	body.position.y = 0.5
	add_child(body)
	_sac = MeshInstance3D.new()
	var sac := SphereMesh.new()
	sac.radius = 0.3
	sac.height = 0.6
	_sac.mesh = sac
	_sac.material_override = belly
	_sac.position = Vector3(0, 0.35, -0.55)
	add_child(_sac)
	_aim_line = MeshInstance3D.new()
	var line := BoxMesh.new()
	line.size = Vector3(TONGUE_WIDTH * 0.7, 0.02, RANGE)
	_aim_line.mesh = line
	# Floats 0.15 m above the ground so terrain bumps cannot bury it, but keeps the depth test
	# so it still passes behind players instead of painting over them.
	_aim_line.material_override = _overlay_material(Color(1.0, 0.33, 0.28, 0.55), 1)
	# Chevrons along the band point where the tongue will go: one mesh, one draw call.
	var chevrons := MeshInstance3D.new()
	chevrons.mesh = _chevron_mesh()
	chevrons.material_override = _overlay_material(Color(1.0, 0.92, 0.6), 2)
	_aim_line.add_child(chevrons)
	_aim_line.visible = false
	add_child(_aim_line)
	_tongue = MeshInstance3D.new()
	var tongue := BoxMesh.new()
	tongue.size = Vector3(0.16, 0.16, 1.0)
	_tongue.mesh = tongue
	var pink := StandardMaterial3D.new()
	pink.albedo_color = Color("#ff7f9e")
	_tongue.material_override = pink
	_tongue.visible = false
	add_child(_tongue)

func _process(delta: float) -> void:
	if tongue_flash != _seen_flash:
		_seen_flash = tongue_flash
		_tongue_left = 0.25
	_tongue_left -= delta
	_tongue.visible = _tongue_left > 0.0 and aim_dir.length_squared() > 0.0001
	if _tongue.visible:
		_tongue.scale = Vector3(1, 1, maxf(tongue_reach, 0.1))
		_tongue.global_position = global_position + aim_dir * tongue_reach * 0.5 + Vector3.UP * 0.5
		_tongue.look_at(_tongue.global_position + aim_dir, Vector3.UP)
	# Readable telegraph on every peer: the throat swells and the aim line shows where it will hit.
	var swelling := state == State.INFLATE
	_sac.scale = Vector3.ONE * (1.0 + 1.4 * (1.0 - inflate_left / INFLATE_SECONDS) if swelling else 1.0)
	_aim_line.visible = swelling
	if swelling and aim_dir.length_squared() > 0.0001:
		_aim_line.global_position = global_position + aim_dir * RANGE * 0.5 + Vector3.UP * 0.15
		_aim_line.look_at(_aim_line.global_position + aim_dir, Vector3.UP)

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
	match state:
		State.IDLE:
			var target := _pick_target()
			if target == null:
				return
			state = State.INFLATE
			inflate_left = INFLATE_SECONDS
			_target = target
			_aim_at(target)
		State.INFLATE:
			inflate_left -= delta
			if inflate_left > AIM_LOCK_SECONDS or not is_instance_valid(_target):
				var target := _pick_target()
				if target != null:
					# A lure that vanished hands the aim to someone new: give them the full warning.
					if not is_instance_valid(_target) or (_target is ChalkDecoy and not target is ChalkDecoy and _target.is_queued_for_deletion()):
						inflate_left = INFLATE_SECONDS
					_target = target
					_aim_at(target)
			if inflate_left <= 0.0:
				_shoot()
				state = State.RECOVER
				timer = RECOVER_SECONDS / SketchRound.pace
		State.RECOVER:
			timer -= delta
			if timer <= 0.0:
				state = State.IDLE

## Decoys within range draw the aim before players do.
func _pick_target() -> Node3D:
	if chalk_ref != null:
		for decoy in chalk_ref.get_decoys():
			if _flat(decoy.global_position) <= RANGE:
				return decoy
	if players_root == null:
		return null
	var best: Node3D = null
	var best_d := RANGE
	for child in players_root.get_children():
		var p := child as PlayerCharacter
		if p == null or p.is_stunned:
			continue
		var d := _flat(p.global_position)
		if d <= best_d:
			best_d = d
			best = p
	return best

func _aim_at(target: Node3D) -> void:
	var to := target.global_position - global_position
	to.y = 0.0
	if to.length() > 0.01:
		aim_dir = to.normalized()

## SS-F1b (Codex #50): solid ground or rock between the frog and a target stops the tongue.
func _clear_line(node: Node3D) -> bool:
	if not is_inside_tree():
		return true
	var from := global_position + Vector3.UP * 0.6
	var to := node.global_position + Vector3.UP * 0.8
	var query := PhysicsRayQueryParameters3D.create(from, to, 1) # world only
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()

func _shoot() -> void:
	tongues += 1
	var hit: Node3D = null
	var hit_along := RANGE + 1.0
	var candidates: Array[Node3D] = []
	if chalk_ref != null:
		for decoy in chalk_ref.get_decoys():
			candidates.append(decoy)
	if players_root != null:
		for child in players_root.get_children():
			if child is PlayerCharacter and not (child as PlayerCharacter).is_stunned:
				candidates.append(child)
	for node in candidates:
		var rel := node.global_position - global_position
		rel.y = 0.0
		var along := rel.dot(aim_dir)
		if along < 0.0 or along > RANGE:
			continue
		if (rel - aim_dir * along).length() <= TONGUE_WIDTH and along < hit_along and _clear_line(node):
			hit = node
			hit_along = along
	tongue_reach = hit_along if hit != null else RANGE
	# The tongue itself stops at the first rock along its path (Gemini on #39), so it never
	# visibly passes through a wall it cannot hit through.
	if is_inside_tree():
		var from := global_position + Vector3.UP * 0.6
		var query := PhysicsRayQueryParameters3D.create(from, from + aim_dir * tongue_reach, 1)
		var wall: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
		if not wall.is_empty():
			tongue_reach = minf(tongue_reach, Vector2(wall.position.x - from.x, wall.position.z - from.z).length())
	# A shield anywhere along the tongue's path stops it there.
	if chalk_ref != null:
		for shield in chalk_ref.get_shields():
			var rel := shield.position - global_position
			rel.y = 0.0
			var along := clampf(rel.dot(aim_dir), 0.0, tongue_reach)
			if (rel - aim_dir * along).length() <= shield.radius + 0.2:
				blocked += 1
				tongue_reach = along
				tongue_flash += 1
				shield.queue_free()
				return
	tongue_flash += 1
	if hit == null:
		return
	if hit is ChalkDecoy:
		decoy_hits += 1
		hit.queue_free()
		return
	var player := hit as PlayerCharacter
	if chalk_ref != null and chalk_ref.absorb_catch(player.global_position):
		blocked += 1
		return
	_drop_loot(player)
	pulls += 1
	var away := player.global_position - global_position
	away.y = 0.0
	var stop := global_position + (away.normalized() if away.length() > 0.01 else aim_dir) * PULL_STOP
	stop.y = player.global_position.y
	player.begin_hook(stop)

func _drop_loot(player: PlayerCharacter) -> void:
	if not player.is_carrying or loot_root == null:
		return
	for chest in _chests(loot_root):
		if chest.carrier_path == player.get_path():
			chest.drop()
			chest.global_position = player.global_position + Vector3(0, -0.4, 0)
			chest.sync_position = chest.global_position

func _chests(node: Node) -> Array[TreasureChest]:
	var out: Array[TreasureChest] = []
	if node is TreasureChest:
		out.append(node)
	for child in node.get_children():
		out.append_array(_chests(child))
	return out

func _flat(point: Vector3) -> float:
	return Vector2(point.x - global_position.x, point.z - global_position.z).length()


static func _overlay_material(color: Color, priority: int) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.render_priority = priority
	return mat

static func _chevron_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 4:
		var tip := Vector3(0, 0.02, -RANGE * 0.5 + 0.8 + i * 1.5)
		for side: float in [-1.0, 1.0]:
			# One arm of the chevron: a flat bar from the tip back and out to the side.
			var back := tip + Vector3(side * 0.22, 0, 0.3)
			var across := (back - tip).normalized().cross(Vector3.UP) * 0.04
			var quad := [tip - across, tip + across, back + across, back - across]
			for idx in [0, 2, 1, 0, 3, 2, 0, 1, 2, 0, 2, 3]:
				st.add_vertex(quad[idx])
	return st.commit()
