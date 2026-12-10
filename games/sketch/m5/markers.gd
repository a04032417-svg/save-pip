class_name SketchMarkers
extends Node3D
## SS-M5.3 clarity (plan #33): what to go for and what to avoid, readable from the high camera.
## - A soft light column and a small name over every chest still on the island (not carried, not aboard).
## - A ring on the water where the raft goes until it is drawn, then a ring on the raft while you carry.
## - An arrow at the screen edge toward the nearest objective when it is off screen.
## - A subtle colored ground ring under each monster (bees amber, ram red, ghost violet, frog green).
## Every peer builds its own from replicated state; nothing here changes gameplay.

const RING_COLORS := {"bees": Color("#ffb347"), "ram": Color("#ff5a4e"), "ghost": Color("#b48cff"), "frog": Color("#6ee07a")}

var game: Node3D
var beacons := {} # chest -> Node3D
var raft_ring: MeshInstance3D
var raft_label: Label3D
var monster_rings := {} # monster node -> MeshInstance3D
var arrow: Polygon2D
var arrow_label: Label

func _ready() -> void:
	var round: SketchRound = game.island_round
	for chest: TreasureChest in round.chests:
		var beacon := Node3D.new()
		add_child(beacon)
		var column := MeshInstance3D.new()
		var mesh := CylinderMesh.new()
		mesh.top_radius = 0.12
		mesh.bottom_radius = 0.32
		mesh.height = 5.0
		mesh.radial_segments = 12
		column.mesh = mesh
		column.material_override = _glow(Color(chest.loot_color, 0.32))
		column.position = Vector3(0, 2.5, 0)
		column.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		beacon.add_child(column)
		var tag := Label3D.new()
		tag.text = chest.loot_label
		tag.position = Vector3(0, 1.7, 0)
		tag.pixel_size = 0.011
		tag.font_size = 48
		tag.outline_size = 12
		tag.modulate = Color("#fff6df")
		tag.outline_modulate = Color("#2a1d14")
		tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tag.no_depth_test = true
		beacon.add_child(tag)
		beacons[chest] = beacon
	raft_ring = _ring(1.7, Color(0.65, 1.0, 0.95, 0.55))
	raft_label = Label3D.new()
	raft_label.pixel_size = 0.011
	raft_label.font_size = 48
	raft_label.outline_size = 12
	raft_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	raft_label.no_depth_test = true
	add_child(raft_label)
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	arrow = Polygon2D.new()
	arrow.polygon = PackedVector2Array([Vector2(18, 0), Vector2(-12, -13), Vector2(-6, 0), Vector2(-12, 13)])
	arrow.color = Color("#ffd57d")
	arrow.antialiased = true
	layer.add_child(arrow)
	arrow_label = Label.new()
	arrow_label.add_theme_font_size_override("font_size", 14)
	arrow_label.add_theme_color_override("font_outline_color", Color("#183140"))
	arrow_label.add_theme_constant_override("outline_size", 6)
	layer.add_child(arrow_label)

## A chest is an objective while it lies on the island: not extracted, not carried, not stowed on the raft.
static func chest_is_open(chest: TreasureChest, aboard: Array) -> bool:
	return not chest.is_extracted and chest.carrier_path.is_empty() and not aboard.has(chest)

## Where the player should head: the raft spot when carrying (or when nothing is left), else the nearest
## open chest. Pure, so it can be tested without a scene.
static func objective_for(player_pos: Vector3, carrying: bool, open_chests: Array, raft_pos: Vector3) -> Vector3:
	if carrying or open_chests.is_empty():
		return raft_pos
	var best: Vector3 = open_chests[0]
	for p: Vector3 in open_chests:
		if player_pos.distance_to(p) < player_pos.distance_to(best):
			best = p
	return best

func _process(delta: float) -> void:
	if not is_instance_valid(game) or game.island_round == null:
		return
	var round: SketchRound = game.island_round
	var over := round.phase >= SketchRound.Phase.ESCAPED
	var aboard: Array = round._boarded_cargo()
	var open_positions := []
	for chest: TreasureChest in beacons:
		var show := not over and chest_is_open(chest, aboard)
		var beacon: Node3D = beacons[chest]
		beacon.visible = show
		if show:
			beacon.global_position = chest.global_position
			open_positions.append(chest.global_position)
	var me := game.players_root.get_node_or_null("Player_%d" % Net.my_id()) as PlayerCharacter
	var carrying := me != null and me.is_carrying
	var raft_spot := SketchIsland.RAFT_CENTER + Vector3(0, -0.76, 0)
	raft_ring.global_position = raft_spot + (Vector3(0, 0.62, 0) if round.raft_drawn else Vector3.ZERO)
	raft_ring.visible = not over and (not round.raft_drawn or carrying or not aboard.is_empty())
	raft_label.visible = raft_ring.visible
	raft_label.global_position = raft_spot + Vector3(0, 2.0, 0)
	raft_label.text = "Draw the raft here" if not round.raft_drawn else "Raft: step aboard"
	_update_rings()
	_update_arrow(me, carrying, open_positions, raft_spot, over)

func _update_rings() -> void:
	var monsters := {"bees": [game.bees, game.get("extra_bees")], "ram": [game.get("ram")],
		"ghost": [game.get("ghost")], "frog": [game.get("frog")]}
	for kind: String in monsters:
		for monster in monsters[kind]:
			if monster == null or not is_instance_valid(monster):
				continue
			if not monster_rings.has(monster):
				monster_rings[monster] = _ring(1.25, Color(RING_COLORS[kind], 0.45))
			var ring: MeshInstance3D = monster_rings[monster]
			var at: Vector3 = (monster as Node3D).global_position
			ring.global_position = Vector3(at.x, 0.06 if at.y > -0.5 else at.y + 0.06, at.z)
			ring.visible = (monster as Node3D).is_visible_in_tree()

func _update_arrow(me: PlayerCharacter, carrying: bool, open_positions: Array, raft_spot: Vector3, over: bool) -> void:
	arrow.visible = false
	arrow_label.visible = false
	var cam := get_viewport().get_camera_3d()
	if me == null or cam == null or over or get_viewport().get_visible_rect().size.x < 200.0:
		return
	var target := objective_for(me.global_position, carrying, open_positions, raft_spot)
	var rect := get_viewport().get_visible_rect()
	var behind := cam.is_position_behind(target)
	var pixel := cam.unproject_position(target)
	if not behind and rect.grow(-40.0).has_point(pixel):
		return # on screen: the beacon is enough
	var center := rect.size * 0.5
	var dir := (pixel - center).normalized()
	if behind:
		dir = -dir
	if dir == Vector2.ZERO:
		dir = Vector2.DOWN
	var reach := minf((rect.size.x * 0.5 - 56.0) / maxf(absf(dir.x), 0.001), (rect.size.y * 0.5 - 70.0) / maxf(absf(dir.y), 0.001))
	arrow.position = center + dir * reach
	arrow.rotation = dir.angle()
	arrow.visible = true
	arrow_label.text = "%d m" % int(me.global_position.distance_to(target))
	arrow_label.position = arrow.position - dir * 34.0 - Vector2(14, 10)
	arrow_label.visible = true

func _ring(radius: float, color: Color) -> MeshInstance3D:
	var ring := MeshInstance3D.new()
	var mesh := TorusMesh.new()
	mesh.inner_radius = radius - 0.09
	mesh.outer_radius = radius + 0.09
	mesh.rings = 32
	mesh.ring_segments = 6
	ring.mesh = mesh
	ring.scale = Vector3(1, 0.15, 1)
	ring.material_override = _glow(color)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)
	ring.top_level = true
	return ring

static func _glow(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = color
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.no_depth_test = false
	return mat
