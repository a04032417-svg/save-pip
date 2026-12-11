class_name SketchDeck
extends Node3D
## Airship deck (SS-M4): the shared save shown as a place instead of a menu. The workbench, the map
## table and the wardrobe are props that mirror the save and the room, so progress can be seen:
## built upgrades stand on the bench, the chosen island carries a flag, earned trims glow on the
## rack, the trophy shelf holds what was brought home, and the crew stands on deck in their trims.
## Everything is derived from the same data the menu reads; the menu stays the way to act.

const AVATAR := preload("res://m2/avatar.gd")

# Chalk-Pop Craft palette (Gemini, art/ART_BIBLE.md): warm papercraft wood, chalk white, navy ink.
## SS-N11 (owner's negatives #11, Gemini chose "restyle the 3D deck"): the deck is painted like the
## islands (Chalk-Pop Craft flat pigment, no toon shading). Gemini's only plank texture is the cyan chalk
## bridge, which read as ice on the deck, so the planks stay painted wood.
const CRAFT_PAINT := preload("res://art/craft_terrain.gdshader")
static var _paints := {}

static func _paint(color: Color) -> Material:
	var key := color.to_html()
	if not _paints.has(key):
		var mat := ShaderMaterial.new()
		mat.shader = CRAFT_PAINT
		mat.set_shader_parameter("pigment", color)
		_paints[key] = mat
	return _paints[key]

const PLANK := Color("#D9A46C")
const PLANK_DARK := Color("#9C6338")
const CHALK := Color("#FFF7E6")
const STEEL := Color("#9aa6b2")
const DIM := Color("#6d7885")
const AMBER := Color("#ffb347")
const SHIELD := Color("#7fd7e8")
const CAMERA_AT := Vector3(0.0, 7.0, 8.4)
const CAMERA_LOOK := Vector3(0.0, 0.7, -0.6)
const BENCH_X := -3.9
const MAP_X := -0.3
const RACK_X := 3.4
const STATION_Z := -1.7
const CREW_Z := 2.0
const MAX_CRATES := 9
const MAX_SHELF := 6
## Island map tokens: id -> [offset on the map, colour].
const TOKENS := {
	"sunbreak_cove": [Vector2(-0.55, 0.25), Color("#e8c26b")],
	"ram_ridge": [Vector2(0.5, 0.3), Color("#b08a6a")],
	"lantern_marsh": [Vector2(0.0, -0.42), Color("#4fa093")],
}

var camera: Camera3D
var _props: Node3D
var _crew: Node3D
var _summary := {}
var _stage := -1

func _ready() -> void:
	_build_stage()
	_props = Node3D.new()
	_props.name = "Props"
	add_child(_props)
	_crew = Node3D.new()
	_crew.name = "Crew"
	add_child(_crew)

## What is on deck right now, for tests and for the menu to agree with.
func summary() -> Dictionary:
	return _summary

## Rebuild every prop from the airship view, the seats ("id -> ready"), worn trims and the chosen
## island. Cheap enough to run on every room change.
func refresh(view: Dictionary, seats: Dictionary, trims: Dictionary, island: String, my_id: int, heroes: Dictionary = {}, stage: int = -1) -> void:
	_stage = stage
	for holder: Node3D in [_props, _crew]:
		for child in holder.get_children():
			holder.remove_child(child)
			child.free()
	var owned: Array = view.get("upgrades", [])
	var salvage := int(view.get("salvage", 0))
	var shelf: Dictionary = view.get("trophies", {})
	_summary = {
		"built": [],
		"affordable": [],
		"crates": 0,
		"chosen": SketchIslands.resolve(island)["id"],
		"unlocked_islands": [],
		"lit_trims": [],
		"shelf": {},
		"crew": 0,
	}
	_build_workbench(owned, salvage)
	_build_map(owned, island)
	_build_wardrobe(shelf)
	_build_crew(seats, trims, my_id, heroes)
	# SS-M5.3 (Gemini on #33/#34): on the title the station labels are hidden so the title card reads alone;
	# the crew labels ("You") stay.
	for node in _props.find_children("*", "Label3D", true, false):
		(node as Label3D).visible = my_id != 0

# --- stage -------------------------------------------------------------------------------------

func _build_stage() -> void:
	var sky_material := ProceduralSkyMaterial.new()
	# Gemini (title critique): navy sky fading to a soft chalk-white horizon.
	sky_material.sky_top_color = Color("#1D2440")
	sky_material.sky_horizon_color = Color("#BFE9F0")
	sky_material.ground_horizon_color = Color("#BFE9F0")
	sky_material.ground_bottom_color = Color("#1D2440")
	var sky := Sky.new()
	sky.sky_material = sky_material
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#c9c2b8")
	environment.ambient_light_energy = 0.55
	environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	if RenderingServer.get_current_rendering_method() == "gl_compatibility":
		# WebGL2 renders the toon planks hotter (orange); calm the grading on the web build.
		environment.adjustment_enabled = true
		environment.adjustment_saturation = 0.78
		environment.tonemap_exposure = 0.9
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, -32, 0)
	sun.light_color = Color("#ffe2b8")
	sun.light_energy = 0.85
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 24.0
	add_child(sun)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-25, 150, 0)
	rim.light_color = Color("#9cc3ff")
	rim.light_energy = 0.25
	add_child(rim)
	camera = Camera3D.new()
	camera.position = CAMERA_AT
	camera.fov = 52.0
	# The menu takes the right third of the screen; shift the view so the stations stay in the rest.
	camera.h_offset = 2.6
	# SS-F4a (owner #34): frame a little higher so the balloon's crown is not cut by the top edge.
	camera.v_offset = 0.9
	add_child(camera)
	camera.look_at_from_position(CAMERA_AT, CAMERA_LOOK, Vector3.UP)
	camera.make_current()
	# Deck planks, a hull lip, rails and a mast: a treehouse airship, not a hall.
	for i in 12:
		var tint := PLANK if i % 2 == 0 else PLANK.lerp(PLANK_DARK, 0.35)
		_box(self, Vector3(12.6, 0.28, 0.5), Vector3(0, -0.14, -3.0 + i * 0.5 + 0.25), tint)
	_box(self, Vector3(13.0, 0.5, 0.3), Vector3(0, -0.45, 3.1), PLANK_DARK)
	_box(self, Vector3(0.3, 0.5, 6.4), Vector3(-6.5, -0.45, 0.0), PLANK_DARK)
	_box(self, Vector3(0.3, 0.5, 6.4), Vector3(6.5, -0.45, 0.0), PLANK_DARK)
	_box(self, Vector3(13.0, 0.12, 0.14), Vector3(0, 1.05, -3.1), PLANK_DARK)
	for x in [-6.4, -3.2, 0.0, 3.2, 6.4]:
		_box(self, Vector3(0.14, 1.1, 0.14), Vector3(x, 0.5, -3.1), PLANK_DARK)
	_box(self, Vector3(0.18, 3.6, 0.18), Vector3(-6.0, 1.7, -2.6), PLANK_DARK)
	_box(self, Vector3(1.0, 0.55, 0.05), Vector3(-5.5, 3.1, -2.6), Color("#d9534f"))
	_build_airship_frame()
	# A sea of cloud far below.
	for spot: Vector3 in [Vector3(-9, -5, -4), Vector3(8, -6, -7), Vector3(-3, -8, -12), Vector3(12, -4, 2), Vector3(-12, -7, 6)]:
		var puff := _ball(self, 3.4, spot, Color("#f4f9fb"))
		puff.scale = Vector3(1.8, 0.45, 1.2)

## SS-M5.1 look pass (Gemini on #30): make the deck read as a treehouse airship, not a slab — a striped
## balloon above and behind, ropes down to the hull, a full low railing with posts, a stern propeller,
## lanterns on the rail, and the sea far below for depth.
func _build_airship_frame() -> void:
	# Low and far enough back that its lower half shows above the stations from the deck camera.
	var balloon_at := Vector3(-0.6, 4.5, -10.5)
	var balloon := _ball(self, 1.0, balloon_at, Color("#FF4B72"))
	balloon.scale = Vector3(9.0, 2.7, 3.2)
	for i in 5:
		var band := _ball(self, 1.0, balloon_at + Vector3((i - 2) * 3.2, 0, 0.02), Color("#FFF7E6") if i % 2 else Color("#FF4B72"))
		band.scale = Vector3(0.55, 2.68 - absf(i - 2) * 0.42, 3.22 - absf(i - 2) * 0.45)
	for x: float in [-5.6, -1.9, 1.9, 5.6]:
		_rope(Vector3(x, 1.05, -3.1), Vector3(x * 0.85 - 0.6, 2.6, -9.0))
	# A low railing all round with posts and a top rail, kept below the crew's eye line at the front.
	for z: float in [-3.1, 3.15]:
		var rail_height := 1.05 if z < 0 else 0.55
		_box(self, Vector3(13.0, 0.1, 0.12), Vector3(0, rail_height, z), PLANK_DARK)
		for k in 14:
			_box(self, Vector3(0.1, rail_height, 0.1), Vector3(-6.4 + k * (12.8 / 13.0), rail_height * 0.5, z), PLANK_DARK)
	for x: float in [-6.55, 6.55]:
		_box(self, Vector3(0.12, 0.1, 6.3), Vector3(x, 0.8, 0.02), PLANK_DARK)
	# Stern propeller and rail lanterns.
	var hub := _cyl(self, 0.18, 0.4, Vector3(-6.95, 0.55, 0.0), STEEL)
	hub.rotation_degrees = Vector3(0, 0, 90)
	for k in 3:
		var blade := _box(self, Vector3(0.06, 1.5, 0.22), Vector3(-7.18, 0.55, 0.0), PLANK)
		blade.rotation_degrees = Vector3(k * 60.0, 0, 0)
	for x: float in [-6.4, 6.4]:
		_ball(self, 0.16, Vector3(x, 1.25, -3.1), Color("#ffd27a"))
		var lamp := OmniLight3D.new()
		lamp.light_color = Color("#ffc46b")
		lamp.light_energy = 0.6
		lamp.omni_range = 3.0
		lamp.position = Vector3(x, 1.3, -2.9)
		add_child(lamp)
	var sea := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(600, 600)
	sea.mesh = plane
	sea.material_override = _paint(Color("#1D2440"))
	sea.position = Vector3(0, -38, 0)
	add_child(sea)

func _rope(a: Vector3, b: Vector3) -> void:
	var rope := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.03
	mesh.bottom_radius = 0.03
	mesh.height = a.distance_to(b)
	mesh.radial_segments = 6
	rope.mesh = mesh
	rope.material_override = _paint(Color("#d9c39a"))
	add_child(rope)
	rope.look_at_from_position((a + b) * 0.5, b, Vector3.RIGHT if absf((b - a).normalized().dot(Vector3.UP)) > 0.99 else Vector3.UP)
	rope.rotate_object_local(Vector3.RIGHT, PI * 0.5)

# --- workbench ---------------------------------------------------------------------------------

func _build_workbench(owned: Array, salvage: int) -> void:
	var table := Node3D.new()
	table.position = Vector3(BENCH_X, 0.0, STATION_Z)
	_props.add_child(table)
	_contact(table, Vector3.ZERO, 1.15)
	_box(table, Vector3(2.7, 0.14, 1.1), Vector3(0, 0.8, 0), PLANK)
	for corner: Vector2 in [Vector2(-1.2, -0.4), Vector2(1.2, -0.4), Vector2(-1.2, 0.4), Vector2(1.2, 0.4)]:
		_box(table, Vector3(0.14, 0.8, 0.14), Vector3(corner.x, 0.4, corner.y), PLANK_DARK)
	_label(table, "Workbench", Vector3(0, 1.75, 0), 0.4)
	var slot_x := -0.93
	for row: Dictionary in SketchUpgrades.ROWS:
		var id: String = row["id"]
		var slot := Node3D.new()
		slot.position = Vector3(slot_x, 0.88, 0)
		table.add_child(slot)
		slot_x += 0.62
		if owned.has(id):
			(_summary["built"] as Array).append(id)
			_upgrade_prop(slot, id)
			continue
		var affordable := SketchUpgrades.refusal(id, owned, salvage).is_empty()
		if affordable:
			(_summary["affordable"] as Array).append(id)
		_cyl(slot, 0.2, 0.03, Vector3(0, 0.0, 0), AMBER if affordable else DIM)
	# Salvage: one crate per 10, stacked beside the bench.
	var crates := mini(salvage / 10, MAX_CRATES)
	_summary["crates"] = crates
	for i in crates:
		var column := i % 3
		var level := i / 3
		_box(_props, Vector3(0.46, 0.42, 0.46), Vector3(BENCH_X - 0.5 + column * 0.5, 0.21 + level * 0.43, STATION_Z + 1.35 + (level % 2) * 0.05), PLANK_DARK.lerp(PLANK, 0.3 * float(level)), 0.1 * float(i))
	_label(_props, tr("Salvage %d") % salvage, Vector3(BENCH_X - 0.7, 0.95, STATION_Z + 1.9), 0.34)

func _upgrade_prop(slot: Node3D, id: String) -> void:
	match id:
		"extra_bridge":
			for i in 3:
				_box(slot, Vector3(0.52, 0.05, 0.16), Vector3(0, 0.03 + i * 0.06, 0), CHALK, 0.12 * float(i))
		"lantern_oil":
			_cyl(slot, 0.1, 0.24, Vector3(0, 0.12, 0), AMBER)
			_ball(slot, 0.085, Vector3(0, 0.3, 0), Color("#ffe39a"))
			var glow := OmniLight3D.new()
			glow.light_color = Color("#ffc46b")
			glow.light_energy = 0.9
			glow.omni_range = 3.2
			glow.position = Vector3(0, 0.36, 0)
			slot.add_child(glow)
		"quick_hook":
			var ring := MeshInstance3D.new()
			var torus := TorusMesh.new()
			torus.inner_radius = 0.07
			torus.outer_radius = 0.17
			ring.mesh = torus
			ring.material_override = _paint(STEEL)
			ring.position = Vector3(0, 0.18, 0)
			ring.rotation_degrees = Vector3(90, 0, 0)
			slot.add_child(ring)
			_box(slot, Vector3(0.06, 0.2, 0.06), Vector3(0, 0.08, 0), PLANK_DARK)
		"spare_shield":
			for i in 2:
				var ring := MeshInstance3D.new()
				var torus := TorusMesh.new()
				torus.inner_radius = 0.12
				torus.outer_radius = 0.2
				ring.mesh = torus
				ring.material_override = _paint(SHIELD)
				ring.position = Vector3(0, 0.05 + i * 0.1, 0)
				slot.add_child(ring)

# --- map table ---------------------------------------------------------------------------------

func _build_map(owned: Array, island: String) -> void:
	var table := Node3D.new()
	table.position = Vector3(MAP_X, 0.0, STATION_Z)
	_props.add_child(table)
	_contact(table, Vector3.ZERO, 1.05)
	_cyl(table, 0.25, 0.8, Vector3(0, 0.4, 0), PLANK_DARK)
	_cyl(table, 1.25, 0.1, Vector3(0, 0.85, 0), PLANK)
	_cyl(table, 1.12, 0.04, Vector3(0, 0.92, 0), Color("#e9dcb8"))
	var chosen: String = _summary["chosen"]
	for id: String in TOKENS:
		var spec: Array = TOKENS[id]
		var offset: Vector2 = spec[0]
		var open := SketchIslands.is_unlocked(id, owned)
		var token_color: Color = spec[1] if open else DIM
		var height := 0.34 if open else 0.14
		var token := _cyl(table, 0.0 if open else 0.12, height, Vector3(offset.x, 0.94 + height * 0.5, offset.y), token_color, 0.18 if open else 0.2)
		token.name = "Token_" + id
		if open:
			(_summary["unlocked_islands"] as Array).append(id)
		if id == chosen:
			_box(table, Vector3(0.04, 0.7, 0.04), Vector3(offset.x + 0.22, 1.3, offset.y), PLANK_DARK)
			_box(table, Vector3(0.34, 0.2, 0.03), Vector3(offset.x + 0.4, 1.55, offset.y), Color("#d9534f"))
	_label(table, tr("Map table"), Vector3(0, 1.75, 0), 0.4)
	var next_text := (tr("Next: Stage %d · %s") % [_stage + 1, tr(SketchStages.row(_stage)["name"])]) if _stage >= 0 else tr("Next raid: %s") % tr(SketchIslands.resolve(island)["name"])
	_label(table, next_text, Vector3(0, 2.25, 0), 0.3)

# --- wardrobe and trophy shelf ----------------------------------------------------------------

func _build_wardrobe(shelf: Dictionary) -> void:
	var rack := Node3D.new()
	rack.position = Vector3(RACK_X, 0.0, STATION_Z)
	_props.add_child(rack)
	for x in [-1.25, 1.25]:
		_box(rack, Vector3(0.12, 2.0, 0.12), Vector3(x, 1.0, 0), PLANK_DARK)
	_box(rack, Vector3(2.7, 0.12, 0.12), Vector3(0, 2.0, 0), PLANK_DARK)
	var x := -0.9
	for row: Dictionary in SketchWardrobe.ROWS:
		var earned := SketchWardrobe.is_unlocked(row["id"], shelf)
		var ring := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = 0.2
		torus.outer_radius = 0.3
		ring.mesh = torus
		var color: Color = row["color"] if earned else DIM
		ring.material_override = _paint(color)
		ring.position = Vector3(x, 1.5, 0)
		ring.rotation_degrees = Vector3(90, 0, 0)
		rack.add_child(ring)
		_box(rack, Vector3(0.04, 0.3, 0.04), Vector3(x, 1.82, 0), PLANK_DARK)
		if earned:
			(_summary["lit_trims"] as Array).append(row["id"])
			var glow := OmniLight3D.new()
			glow.light_color = color
			glow.light_energy = 0.45
			glow.omni_range = 1.6
			glow.position = Vector3(x, 1.5, 0.35)
			rack.add_child(glow)
		x += 0.6
	_label(rack, "Wardrobe", Vector3(0, 2.55, 0), 0.4)
	# The trophy shelf: what the crew brought home, one small stack per kind (shown up to MAX_SHELF).
	_contact(rack, Vector3(0, 0, 0.6), 1.1)
	_box(rack, Vector3(2.7, 0.6, 0.7), Vector3(0, 0.3, 0.9), PLANK)
	var spots := {"Sun Coin": -0.85, "River Jade": 0.0, "Hive Idol": 0.85}
	var colors := {"Sun Coin": Color("#ffc83d"), "River Jade": Color("#2bc5ae"), "Hive Idol": Color("#a47be0")}
	for item: String in spots:
		var count := mini(int(shelf.get(item, 0)), MAX_SHELF)
		(_summary["shelf"] as Dictionary)[item] = count
		for i in count:
			match item:
				"Sun Coin":
					_cyl(rack, 0.2, 0.05, Vector3(spots[item], 0.63 + i * 0.055, 0.9), colors[item])
				"River Jade":
					_box(rack, Vector3(0.22, 0.12, 0.22), Vector3(spots[item], 0.66 + i * 0.125, 0.9), colors[item], 0.4 * float(i))
				_:
					_ball(rack, 0.12, Vector3(spots[item] + (i % 2) * 0.16 - 0.08, 0.72 + (i / 2) * 0.2, 0.9), colors[item])
	# (no "Trophy shelf" label: the stacks speak for themselves; Gemini asked for less label clutter)

# --- crew --------------------------------------------------------------------------------------

func _build_crew(seats: Dictionary, trims: Dictionary, my_id: int, heroes: Dictionary = {}) -> void:
	# Roster order, exactly as the side-panel menu lists it, so "Player 2" is the same person on both (Codex P2).
	var ids := seats.keys()
	_summary["crew"] = ids.size()
	for i in ids.size():
		var id: int = ids[i]
		var avatar: Node3D = AVATAR.new()
		avatar.name = "Crew_%d" % id
		avatar.position = Vector3((i - (ids.size() - 1) * 0.5) * 1.7, 0.0, CREW_Z)
		avatar.rotation.y = PI
		avatar.scale = Vector3.ONE * 0.82
		_crew.add_child(avatar)
		avatar.call("setup", int(heroes.get(id, i)), trims.get(id, ""))
		var who := tr("Host") if id == 1 else tr("Player %d") % (i + 1)
		if id == my_id:
			who += tr(" (you)")
		var status := tr("ready") if seats[id] else tr("waiting")
		if id == 0 or (SketchRaidOverlay.is_solo() and id == my_id): # the title or a solo airship: you and your adventurer
			who = tr("You")
			status = tr(SketchSettings.HEROES[int(heroes.get(id, 0))])
		var tag := _label(_crew, "%s\n%s" % [who, status], avatar.position + Vector3(0, 0.1, 0.95), 0.26)
		tag.no_depth_test = true # never hidden by the front railing

# --- small builders ----------------------------------------------------------------------------

## A soft dark disc under a prop so it sits on the deck instead of floating (Gemini Q6; WebGL2 has no SSAO).
func _contact(parent: Node3D, pos: Vector3, radius: float) -> void:
	var disc := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = 0.01
	mesh.radial_segments = 24
	disc.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.12, 0.07, 0.03, 0.16)
	disc.material_override = mat
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	disc.position = pos + Vector3(0, 0.006, 0)
	parent.add_child(disc)

func _box(parent: Node3D, size: Vector3, pos: Vector3, color: Color, turn: float = 0.0) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	node.mesh = mesh
	node.material_override = _paint(color)
	node.position = pos
	node.rotation.y = turn
	parent.add_child(node)
	return node

func _cyl(parent: Node3D, radius: float, height: float, pos: Vector3, color: Color, bottom_radius: float = -1.0) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius if bottom_radius < 0.0 else bottom_radius
	mesh.height = height
	mesh.radial_segments = 24
	node.mesh = mesh
	node.material_override = _paint(color)
	node.position = pos
	parent.add_child(node)
	return node

func _ball(parent: Node3D, radius: float, pos: Vector3, color: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	node.mesh = mesh
	node.material_override = _paint(color)
	node.position = pos
	parent.add_child(node)
	return node

func _label(parent: Node3D, text: String, pos: Vector3, size: float) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.position = pos
	label.pixel_size = 0.005 * size / 0.3
	label.font_size = 48
	label.outline_size = 14
	label.modulate = Color("#fff6df")
	label.outline_modulate = Color("#2a1d14")
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = false
	parent.add_child(label)
	return label
