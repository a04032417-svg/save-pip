extends Node
class_name SketchFeel
## SS-F6 game feel (owner list #28, #42, #43; tuned with Gemini on the plan):
## - camera shake: short and crisp (0.10 s, fast decay); only real hits (a catch, a ram bump) shake;
## - hitstop: 60 ms freeze on a real hit, solo only (an online raid cannot freeze for others), 1 s cooldown;
## - landing squash on every avatar, and a pop + chalk dust when a bridge or gadget appears;
## - ping (G or the middle mouse button): marks the spot under the pointer for every player for 4 s with
##   "Treasure!" over a chest, "Danger!" over a monster, "Here!" otherwise;
## - occlusion: tree crowns between the camera and the local player are dithered away (canopy shader,
##   global uniforms occlusion_target / occlusion_on) so the player is never lost behind leaves.
## Everything here is client-side presentation except the ping, which the host relays to all peers.

const SHAKE_SECONDS := 0.10
const SHAKE_STRONG := 0.14
const HITSTOP_SECONDS := 0.06
const HITSTOP_COOLDOWN := 1.0
const PING_SECONDS := 4.0
const PING_COOLDOWN := 1.0
const SQUASH_SECONDS := 0.14
const POP_SECONDS := 0.16

var _shake_left := 0.0
var _shake_strength := 0.0
var _hitstop_ready_at := 0
var _hitstop_until := 0
var _last := {}
var _anim := {} # avatar instance id -> last anim_state
var _squash := {} # avatar node -> seconds left
var _pops := {} # mesh -> [seconds left, its own scale]
var _next_ping_at := 0
var pings: Array[Node3D] = [] # live ping markers (tests read it)
var shakes := 0 # how many shakes started (tests read it)
var _applied := Vector2.ZERO # the shake offset currently added on top of the camera's own bob

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

func _game() -> Node3D:
	var entry := get_tree().current_scene
	var game: Variant = entry.get("game") if entry != null else null
	return game as Node3D if game != null and is_instance_valid(game) else null

func _process(delta: float) -> void:
	_end_hitstop()
	var game := _game()
	var raid := game != null and game.get("island_round") != null
	RenderingServer.global_shader_parameter_set("occlusion_on", 1.0 if raid else 0.0)
	if not raid:
		_last.clear()
		_anim.clear()
		_shake_left = 0.0
		_update_shake(delta) # removes any shake left on the camera when a raid ends mid-shake
		return
	var me := game.players_root.get_node_or_null("Player_%d" % Net.my_id()) as PlayerCharacter
	if me != null:
		RenderingServer.global_shader_parameter_set("occlusion_target", me.global_position + Vector3.UP * 0.9)
	_watch_events(game, me)
	_update_squash(game, delta)
	_update_pops(delta)
	_update_shake(delta)
	_update_pings(delta)

## Real hits only: the local player being caught/stunned (bees, ghost, ram). Pickups and chalk never shake.
func _watch_events(game: Node3D, me: PlayerCharacter) -> void:
	var chalk: ChalkSystem = game.chalk
	var now := {"stunned": me != null and me.is_stunned}
	# Every drawn object is popped once, by identity: a replacement drawn at a cap (the oldest one is
	# freed in the same frame, so the counts do not grow) pops too (Codex P2 on #40).
	var drawn: Array = []
	drawn.append_array(chalk.get_bridges())
	drawn.append_array(chalk.get_ramps())
	drawn.append_array(chalk.get_shields())
	drawn.append_array(chalk.get_ground_gadgets())
	drawn.append_array(chalk.get_lanterns())
	drawn.append_array(chalk.get_decoys())
	for thing: Node3D in drawn:
		if not thing.get_meta("popped", false):
			if _last.is_empty():
				thing.set_meta("popped", true) # already there when we started watching: no pop
			else:
				pop(thing)
	if not _last.is_empty() and now.stunned and not _last.stunned:
		shake(SHAKE_STRONG)
		hitstop()
	_last = now

func shake(strength: float) -> void:
	shakes += 1
	_shake_left = SHAKE_SECONDS
	_shake_strength = maxf(_shake_strength if _shake_left > 0.0 else 0.0, strength)

## The shake is composed with the camera's own offsets (the walking bob in player.gd animates them too,
## Codex P2 on #40): last frame's shake is taken off before this frame's is added.
func _update_shake(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		_applied = Vector2.ZERO
		return
	cam.h_offset -= _applied.x
	cam.v_offset -= _applied.y
	_applied = Vector2.ZERO
	if _shake_left <= 0.0:
		return
	_shake_left = maxf(0.0, _shake_left - delta)
	var fade := _shake_left / SHAKE_SECONDS
	var amp := _shake_strength * fade * fade
	_applied = Vector2(randf_range(-amp, amp), randf_range(-amp, amp) * 0.7)
	cam.h_offset += _applied.x
	cam.v_offset += _applied.y

## A 60 ms freeze on a real hit, solo only, at most once a second.
func hitstop() -> void:
	if not SketchRaidOverlay.is_solo() or Time.get_ticks_msec() < _hitstop_ready_at:
		return
	_hitstop_ready_at = Time.get_ticks_msec() + int(HITSTOP_COOLDOWN * 1000.0)
	_hitstop_until = Time.get_ticks_msec() + int(HITSTOP_SECONDS * 1000.0)
	Engine.time_scale = 0.05
	# Real-time timer (ignores the time scale it just set), so the freeze always ends.
	get_tree().create_timer(HITSTOP_SECONDS, true, false, true).timeout.connect(_end_hitstop.bind(true))

func _end_hitstop(now: bool = false) -> void:
	if _hitstop_until > 0 and (now or Time.get_ticks_msec() >= _hitstop_until):
		_hitstop_until = 0
		Engine.time_scale = 1.0

func _update_squash(game: Node3D, delta: float) -> void:
	for node in game.players_root.get_children():
		var player := node as PlayerCharacter
		if player == null or player.avatar == null:
			continue
		var id := player.get_instance_id()
		var was: String = _anim.get(id, "")
		if was == "jump" and player.anim_state != "jump":
			_squash[player.avatar] = SQUASH_SECONDS
		_anim[id] = player.anim_state
	for avatar in _squash.keys(): # untyped: a freed avatar must not be assigned to a typed variable
		if not is_instance_valid(avatar):
			_squash.erase(avatar)
			continue
		var left: float = maxf(0.0, float(_squash[avatar]) - delta)
		var k := sin(PI * (1.0 - left / SQUASH_SECONDS)) # 0 -> 1 -> 0
		avatar.scale = Vector3(1.0 + 0.10 * k, 1.0 - 0.13 * k, 1.0 + 0.10 * k)
		if left <= 0.0:
			avatar.scale = Vector3.ONE
			_squash.erase(avatar)
		else:
			_squash[avatar] = left

## A short scale punch and a puff of chalk dust when something is drawn into the world.
func pop(node: Node3D) -> void:
	if node == null or not is_instance_valid(node):
		return
	node.set_meta("popped", true)
	# Only the meshes pop: colliders keep their size, so nobody standing on a new bridge is affected.
	for mesh_node in node.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := mesh_node as MeshInstance3D
		if not _pops.has(mesh_instance):
			_pops[mesh_instance] = [POP_SECONDS, mesh_instance.scale]
	var dust := CPUParticles3D.new()
	dust.one_shot = true
	dust.emitting = true
	dust.amount = 18
	dust.lifetime = 0.45
	dust.explosiveness = 0.95
	dust.direction = Vector3.UP
	dust.spread = 70.0
	dust.initial_velocity_min = 1.2
	dust.initial_velocity_max = 2.4
	dust.gravity = Vector3(0, -3.0, 0)
	dust.scale_amount_min = 0.05
	dust.scale_amount_max = 0.11
	var mesh := SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1.0
	mesh.radial_segments = 6
	mesh.rings = 3
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color("#fff6df")
	mesh.material = mat
	dust.mesh = mesh
	node.add_child(dust)
	get_tree().create_timer(0.8).timeout.connect(dust.queue_free)

func _update_pops(delta: float) -> void:
	for node in _pops.keys(): # untyped: the mesh may have been freed with its gadget
		if not is_instance_valid(node):
			_pops.erase(node)
			continue
		var entry: Array = _pops[node]
		var left: float = maxf(0.0, float(entry[0]) - delta)
		var base: Vector3 = entry[1]
		var k := 1.0 - left / POP_SECONDS
		node.scale = base * (0.86 + 0.14 * k + 0.06 * sin(PI * k))
		if left <= 0.0:
			node.scale = base
			_pops.erase(node)
		else:
			entry[0] = left

# --- ping ---------------------------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("ping") or SketchRaidOverlay.menu_open:
		return
	var game := _game()
	var cam := get_viewport().get_camera_3d()
	if game == null or game.get("island_round") == null or cam == null:
		return
	var mouse := get_viewport().get_mouse_position()
	var from := cam.project_ray_origin(mouse)
	var to := from + cam.project_ray_normal(mouse) * 120.0
	var hit := game.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1))
	if hit.is_empty():
		return
	# Snap onto a chest or monster the pointer is over (the ray itself only meets the ground behind it).
	request_ping(snap_target(game, from, hit.position))

func request_ping(at: Vector3) -> void:
	if Time.get_ticks_msec() < _next_ping_at:
		return
	_next_ping_at = Time.get_ticks_msec() + int(PING_COOLDOWN * 1000.0)
	if Net.is_server_active() or not multiplayer.has_multiplayer_peer():
		_host_ping(at, Net.my_id())
	else:
		_submit_ping.rpc_id(1, at)

@rpc("any_peer", "reliable")
func _submit_ping(at: Vector3) -> void:
	if Net.is_server_active():
		_host_ping(at, multiplayer.get_remote_sender_id())

func _host_ping(at: Vector3, from_id: int) -> void:
	var label := ping_label(_game(), at)
	if multiplayer.multiplayer_peer is OfflineMultiplayerPeer or not multiplayer.has_multiplayer_peer():
		_show_ping(at, label, from_id)
	else:
		_show_ping.rpc(at, label, from_id)

## The chest or monster closest to the pointer's ray (within 1.6 m of it), else the ground point.
static func snap_target(game: Node3D, from: Vector3, ground: Vector3) -> Vector3:
	var best := ground
	var best_d := 1.6
	var things: Array[Node3D] = []
	var round: SketchRound = game.get("island_round")
	if round != null:
		for chest in round.chests:
			if is_instance_valid(chest) and not chest.is_extracted:
				things.append(chest)
	for name: String in ["bees", "extra_bees", "ram", "ghost", "frog"]:
		var monster: Variant = game.get(name)
		if monster != null and is_instance_valid(monster) and (monster as Node3D).is_visible_in_tree():
			things.append(monster)
	for thing in things:
		var p := thing.global_position + Vector3.UP * 0.5
		var on_ray := Geometry3D.get_closest_point_to_segment(p, from, ground)
		var d := p.distance_to(on_ray)
		if d < best_d:
			best_d = d
			best = thing.global_position
	return best

## What a ping means, decided by the host from where it landed.
static func ping_label(game: Node3D, at: Vector3) -> String:
	if game == null:
		return "Here!"
	var round: SketchRound = game.get("island_round")
	if round != null:
		for chest in round.chests:
			if is_instance_valid(chest) and not chest.is_extracted and chest.global_position.distance_to(at) <= 2.5:
				return "Treasure!"
	for name: String in ["bees", "extra_bees", "ram", "ghost", "frog"]:
		var monster: Variant = game.get(name)
		if monster != null and is_instance_valid(monster) and (monster as Node3D).is_visible_in_tree() \
				and (monster as Node3D).global_position.distance_to(at) <= 3.0:
			return "Danger!"
	return "Here!"

@rpc("authority", "call_local", "reliable")
func _show_ping(at: Vector3, label: String, _from_id: int) -> void:
	var game := _game()
	if game == null:
		return
	var marker := Node3D.new()
	marker.name = "Ping"
	game.add_child(marker)
	marker.global_position = at
	var color := Color("#ffd57d") if label == "Treasure!" else (Color("#ff6b5e") if label == "Danger!" else Color("#a8f0ff"))
	var tag := Label3D.new()
	tag.text = label
	tag.fixed_size = true
	tag.pixel_size = 0.0011
	tag.font_size = 44
	tag.outline_size = 12
	tag.modulate = color
	tag.outline_modulate = Color("#1b1410")
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.no_depth_test = true
	tag.position = Vector3(0, 3.3, 0) # above a chest's name and beacon
	marker.add_child(tag)
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.55
	torus.outer_radius = 0.72
	ring.mesh = torus
	ring.scale = Vector3(1, 0.2, 1)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(color, 0.85)
	mat.no_depth_test = true
	ring.material_override = mat
	ring.position = Vector3(0, 0.08, 0)
	marker.add_child(ring)
	marker.set_meta("left", PING_SECONDS)
	pings.append(marker)
	SketchSound.play("click", -2.0)

func _update_pings(delta: float) -> void:
	# Markers freed with their raid are dropped without erase(): a typed array refuses freed objects.
	pings.assign(pings.filter(func(marker: Variant) -> bool: return is_instance_valid(marker)))
	for marker in pings.duplicate():
		var left: float = float(marker.get_meta("left")) - delta
		marker.set_meta("left", left)
		var fade := clampf(left / 0.6, 0.0, 1.0)
		for child in marker.get_children():
			if child is Label3D:
				(child as Label3D).modulate.a = fade
				(child as Label3D).outline_modulate.a = fade
			elif child is MeshInstance3D:
				child.scale = Vector3(1.0 + 0.25 * sin(left * 6.0), 0.2, 1.0 + 0.25 * sin(left * 6.0))
		if left <= 0.0:
			pings.erase(marker)
			marker.queue_free()
