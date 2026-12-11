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
var tags := {} # chest -> Label3D over its beacon
const TAG_HEIGHT := 1.7
const NAME_RANGE := 9.0
var raft_ring: MeshInstance3D
var raft_label: Label3D
var monster_rings := {} # monster node -> MeshInstance3D
var _monster_sprites := {} # monster node -> its Sprite3D doodles (SS-N19 fade)
var arrow: Polygon2D
var arrow_label: Label

func _ready() -> void:
	var round: SketchRound = game.island_round
	for chest: TreasureChest in round.chests:
		var beacon := Node3D.new()
		add_child(beacon)
		var column := MeshInstance3D.new()
		var mesh := CylinderMesh.new()
		mesh.top_radius = 0.08 # SS-N5 (owner's negatives #5, Gemini): shorter and fainter, less clutter
		mesh.bottom_radius = 0.22
		mesh.height = 2.6
		mesh.radial_segments = 12
		column.mesh = mesh
		column.material_override = _glow(Color(chest.loot_color, 0.2))
		column.position = Vector3(0, 1.3, 0)
		column.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		beacon.add_child(column)
		var tag := Label3D.new()
		tag.text = chest.loot_label
		tag.position = Vector3(0, TAG_HEIGHT, 0)
		tag.pixel_size = 0.011
		tag.font_size = 48
		tag.outline_size = 12
		tag.modulate = Color("#fff6df")
		tag.outline_modulate = Color("#2a1d14")
		tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tag.no_depth_test = true
		beacon.add_child(tag)
		beacons[chest] = beacon
		tags[chest] = tag
	raft_ring = _ring(1.7, Color(0.65, 1.0, 0.95, 0.55))
	raft_label = Label3D.new()
	# Read from across the cove (Gemini on #34): larger, and tinted like its ring.
	# Same size on screen at any distance, so it never shrinks to micro-text across the cove.
	raft_label.fixed_size = true
	raft_label.pixel_size = 0.0009
	raft_label.font_size = 48
	raft_label.modulate = Color("#c9fff4")
	raft_label.outline_modulate = Color("#0f2f33")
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
	# SS-N5: a chest's name shows only within NAME_RANGE of me, or on the nearest open chest.
	var nearest: TreasureChest = null
	for chest: TreasureChest in beacons:
		if (beacons[chest] as Node3D).visible and me != null and (nearest == null \
				or me.global_position.distance_to(chest.global_position) < me.global_position.distance_to(nearest.global_position)):
			nearest = chest
	for chest: TreasureChest in tags:
		(tags[chest] as Label3D).visible = me == null or chest == nearest \
			or me.global_position.distance_to(chest.global_position) <= NAME_RANGE
	var raft_spot := SketchIsland.RAFT_CENTER + Vector3(0, -0.76, 0)
	# Codex on #34: on the drawn raft the ring sits on the deck (planks top out at RAFT_CENTER.y + 0.30);
	# before that it floats on the water and rises with the tide instead of going under.
	var sea_y: float = round.island.ocean.global_position.y if round.island and round.island.ocean else raft_spot.y
	raft_ring.global_position = Vector3(raft_spot.x, SketchIsland.RAFT_CENTER.y + 0.38 if round.raft_drawn else sea_y + 0.06, raft_spot.z)
	raft_ring.visible = not over and (not round.raft_drawn or carrying or not aboard.is_empty())
	raft_label.visible = raft_ring.visible
	raft_label.global_position = Vector3(raft_spot.x, raft_ring.global_position.y + 2.4, raft_spot.z)
	raft_label.text = "Draw the raft here" if not round.raft_drawn else "Raft: step aboard"
	_declutter_tags()
	_update_rings()
	_update_arrow(me, carrying, open_positions, raft_spot, over)

## Gemini on #34: neighbouring chests' names touched. Whatever the layout or camera angle, a name whose
## on-screen box would overlap a name already placed is lifted just above it (eased, so nothing jumps).
func _declutter_tags() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var boxes := []
	var order := []
	for chest: TreasureChest in tags:
		if (beacons[chest] as Node3D).visible:
			order.append(chest)
	order.sort_custom(func(a: TreasureChest, b: TreasureChest) -> bool:
		return cam.global_position.distance_to(a.global_position) < cam.global_position.distance_to(b.global_position))
	for chest: TreasureChest in order:
		var tag: Label3D = tags[chest]
		var base: Vector3 = chest.global_position + Vector3(0, TAG_HEIGHT, 0)
		if cam.is_position_behind(base):
			continue
		var size := tag.get_aabb().size
		var center := cam.unproject_position(base)
		var up_px := center.distance_to(cam.unproject_position(base + cam.global_basis.y * size.y))
		var half_w := center.distance_to(cam.unproject_position(base + cam.global_basis.x * size.x * 0.5))
		var box := Rect2(center - Vector2(half_w, up_px * 0.5), Vector2(half_w * 2.0, up_px)).grow(3.0)
		var lift_px := 0.0
		for i in boxes.size() * 2:
			var hit := false
			for other: Rect2 in boxes:
				if box.intersects(other):
					var step: float = box.end.y - other.position.y
					box.position.y -= step
					lift_px += step
					hit = true
			if not hit:
				break
		boxes.append(box)
		var lift := lift_px * size.y / maxf(up_px, 0.001)
		tag.position.y = lerpf(tag.position.y, TAG_HEIGHT + lift, 0.25)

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
			_fade_if_blocking(monster as Node3D)

## SS-N19 (owner's negatives #19, Gemini): a monster between the camera and my hero fades to 45% so
## it never hides the hero (the phone camera sits close).
func _fade_if_blocking(monster: Node3D) -> void:
	var cam := get_viewport().get_camera_3d()
	var me := game.players_root.get_node_or_null("Player_%d" % Net.my_id()) as Node3D
	var alpha := 1.0
	if cam != null and me != null and not cam.is_position_behind(monster.global_position):
		var nearer := cam.global_position.distance_to(monster.global_position) + 1.0 < cam.global_position.distance_to(me.global_position)
		var gap_px := cam.unproject_position(monster.global_position + Vector3(0, 0.8, 0)).distance_to(
			cam.unproject_position(me.global_position + Vector3(0, 0.9, 0)))
		if nearer and gap_px < get_viewport().get_visible_rect().size.y * 0.16:
			alpha = 0.45
	if not _monster_sprites.has(monster):
		_monster_sprites[monster] = monster.find_children("*", "Sprite3D", true, false) # once, not per frame
	for sprite in _monster_sprites[monster]:
		if is_instance_valid(sprite):
			(sprite as Sprite3D).modulate.a = alpha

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
