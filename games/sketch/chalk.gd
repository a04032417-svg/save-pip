class_name ChalkSystem
extends Node

const MAX_RAFT_POINTS: int = 64
const RAFT_POINT_SPACING: float = 0.16
const MAX_BRIDGES: int = 3
const MAX_DECOYS: int = 2
const BRIDGE_COOLDOWN: float = 1.0
const DECOY_COOLDOWN: float = 1.5
const MIN_BRIDGE_SPAN: float = 2.0
const MAX_BRIDGE_SPAN: float = 9.0

var spawner: MultiplayerSpawner
var bridge_container: Node3D
var decoy_container: Node3D
var level_ref: CanyonLevel

var is_dragging_bridge: bool = false
var drag_start_world: Vector3 = Vector3.ZERO
var cooldowns: Dictionary = {}
var island_round: Node3D
var raft_stroke := PackedVector3Array()

func setup(p_level: CanyonLevel) -> void:
	level_ref = p_level
	bridge_container = Node3D.new()
	bridge_container.name = "Bridges"
	add_child(bridge_container)

	decoy_container = Node3D.new()
	decoy_container.name = "Decoys"
	add_child(decoy_container)

	spawner = MultiplayerSpawner.new()
	spawner.name = "ChalkSpawner"
	spawner.spawn_path = NodePath("..")
	spawner.spawn_function = _custom_spawn
	add_child(spawner)

func _custom_spawn(data: Variant) -> Node:
	var dict: Dictionary = data
	var kind: String = dict.get("kind", "")
	if kind == "bridge":
		var b := ChalkBridge.new()
		b.name = dict.get("name", "Bridge_%d" % Time.get_ticks_usec())
		b.configure(dict["start"], dict["end"], 2.4)
		if level_ref != null:
			level_ref.set_gap_bridge_active(true, dict["start"], dict["end"])
		return b
	elif kind == "decoy":
		var d := ChalkDecoy.new()
		d.name = dict.get("name", "Decoy_%d" % Time.get_ticks_usec())
		d.position = dict["pos"]
		return d
	return Node3D.new()

func _process(delta: float) -> void:
	for k in cooldowns.keys():
		cooldowns[k] = maxf(0.0, float(cooldowns[k]) - delta)

	if Net.is_test_mode or Net.island_test or not Net.shot_path.is_empty():
		return
	if island_round != null and island_round.phase >= island_round.Phase.ESCAPED:
		is_dragging_bridge = false
		raft_stroke.clear()
		return

	if Input.is_action_just_pressed("draw_bridge"):
		var water_hit := _dock_water_cursor()
		if water_hit.is_finite() and not island_round.raft_drawn:
			_sample_raft_point(water_hit)
			return
		var hit: Dictionary = _raycast_mouse()
		if not hit.is_empty():
			is_dragging_bridge = true
			drag_start_world = hit["position"]

	if not raft_stroke.is_empty():
		var released := Input.is_action_just_released("draw_bridge")
		_sample_raft_point(_dock_water_cursor(), released)
		if released:
			island_round.request_raft(raft_stroke)
			raft_stroke.clear()

	if Input.is_action_just_released("draw_bridge") and is_dragging_bridge:
		is_dragging_bridge = false
		var hit_end: Dictionary = _raycast_mouse()
		if not hit_end.is_empty():
			request_bridge(drag_start_world, hit_end["position"])

	if Input.is_action_just_pressed("deploy_decoy"):
		var hit_decoy: Dictionary = _raycast_mouse()
		if not hit_decoy.is_empty():
			request_decoy(hit_decoy["position"])

func _sample_raft_point(point: Vector3, released: bool = false) -> void:
	if not point.is_finite():
		return
	if not raft_stroke.is_empty():
		var distance := raft_stroke[-1].distance_to(point)
		if distance == 0.0 or (not released and distance <= RAFT_POINT_SPACING):
			return
	if raft_stroke.size() == MAX_RAFT_POINTS:
		# Preserve the start and free room for the rest of the trace.
		var reduced := PackedVector3Array()
		for i in range(0, raft_stroke.size() - 1, 2):
			reduced.append(raft_stroke[i])
		reduced.append(raft_stroke[-1])
		raft_stroke = reduced
	raft_stroke.append(point)

func _dock_water_cursor() -> Vector3:
	var cam := get_viewport().get_camera_3d()
	if island_round == null or cam == null:
		return Vector3.INF
	var cursor := get_viewport().get_mouse_position()
	var local_player := island_round.game.players_root.get_node_or_null("Player_%d" % Net.my_id()) as PlayerCharacter
	if local_player == null or local_player.global_position.distance_to(SketchIsland.DOCK_CENTER) > 8.0:
		return Vector3.INF
	var hit: Variant = Plane(Vector3.UP, -1.1).intersects_ray(cam.project_ray_origin(cursor), cam.project_ray_normal(cursor))
	if hit == null or absf(hit.x - SketchIsland.RAFT_CENTER.x) > 3.1 or absf(hit.z) > 2.6:
		return Vector3.INF
	return hit

func _raycast_mouse() -> Dictionary:
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null:
		return {}
	var mouse_pos: Vector2 = get_viewport().get_mouse_position()
	var origin: Vector3 = cam.project_ray_origin(mouse_pos)
	var end: Vector3 = origin + cam.project_ray_normal(mouse_pos) * 60.0
	var space: PhysicsDirectSpaceState3D = cam.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(origin, end, 1)
	return space.intersect_ray(query)

func request_bridge(start_pos: Vector3, end_pos: Vector3) -> void:
	if Net.is_server_active():
		_validate_and_spawn_bridge(1, start_pos, end_pos)
	else:
		_rpc_request_bridge.rpc_id(1, start_pos, end_pos)

func request_decoy(world_pos: Vector3) -> void:
	if Net.is_server_active():
		_validate_and_spawn_decoy(1, world_pos)
	else:
		_rpc_request_decoy.rpc_id(1, world_pos)

@rpc("any_peer", "reliable")
func _rpc_request_bridge(start_pos: Vector3, end_pos: Vector3) -> void:
	if not Net.is_server_active():
		return
	_validate_and_spawn_bridge(multiplayer.get_remote_sender_id(), start_pos, end_pos)

@rpc("any_peer", "reliable")
func _rpc_request_decoy(world_pos: Vector3) -> void:
	if not Net.is_server_active():
		return
	_validate_and_spawn_decoy(multiplayer.get_remote_sender_id(), world_pos)

func _validate_and_spawn_bridge(peer_id: int, start_pos: Vector3, end_pos: Vector3) -> void:
	var cd_key: String = "bridge_%d" % peer_id
	if float(cooldowns.get(cd_key, 0.0)) > 0.0:
		return
	var dist: float = start_pos.distance_to(end_pos)
	if dist < MIN_BRIDGE_SPAN or dist > MAX_BRIDGE_SPAN:
		return

	var existing: Array[ChalkBridge] = get_bridges()
	if existing.size() >= MAX_BRIDGES:
		existing[0].queue_free()

	cooldowns[cd_key] = BRIDGE_COOLDOWN
	var bridge_name: String = "Bridge_%d" % (existing.size() + 1)
	spawner.spawn({
		"kind": "bridge",
		"name": bridge_name,
		"start": start_pos,
		"end": end_pos
	})

func _validate_and_spawn_decoy(peer_id: int, world_pos: Vector3) -> void:
	var cd_key: String = "decoy_%d" % peer_id
	if float(cooldowns.get(cd_key, 0.0)) > 0.0:
		return

	var existing: Array[ChalkDecoy] = get_decoys()
	if existing.size() >= MAX_DECOYS:
		existing[0].queue_free()

	cooldowns[cd_key] = DECOY_COOLDOWN
	var decoy_name: String = "Decoy_%d" % (existing.size() + 1)
	spawner.spawn({
		"kind": "decoy",
		"name": decoy_name,
		"pos": world_pos
	})

func get_bridges() -> Array[ChalkBridge]:
	var out: Array[ChalkBridge] = []
	for child in get_children():
		if child is ChalkBridge and not child.is_queued_for_deletion():
			out.append(child)
	return out

func get_decoys() -> Array[ChalkDecoy]:
	var out: Array[ChalkDecoy] = []
	for child in get_children():
		if child is ChalkDecoy and not child.is_queued_for_deletion():
			out.append(child)
	return out
