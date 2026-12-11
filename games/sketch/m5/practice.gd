class_name SketchPractice
extends Node3D
## SS-F7c (owner #41): the practice cove. A solo raid on Sunbreak Cove with no monsters, no tide, chalk
## that recharges at once and nothing saved. Signposts by fitting spots name every chalk shape, in any
## order (a sandbox, as Gemini asked, not a checklist). Leave from the pause menu at any time.

## [title, how, x, z]: each sign stands beside the lane, at a spot where its shape works.
const SIGNS := [
	["PRACTICE COVE", "No tide, no monsters, chalk recharges at once. Nothing is saved.", -20.2, 3.4],
	["RAMP", "A line from the ground up onto this ledge.", -16.6, -2.7],
	["SHIELD", "A ring around yourself.", -13.2, 2.9],
	["LANTERN", "A small loop on the ground.", -10.4, 2.9],
	["SLIPPERY PATCH", "An oval on the ground.", -7.6, 2.9],
	["BRIDGE", "A line across the gap.", -4.4, 2.9],
	["DECOY", "%s at the mouse pointer.", 4.6, 2.9],
	["HOOK", "A line from the ground to the ring.", 7.6, -4.4],
	["SPRING", "V: a pad that bounces you up.", 8.4, 3.0],
	["RAFT", "A loop on the water by the dock. Step on with treasure.", 26.4, 2.9],
]
## A ledge to draw ramps onto (the island itself is flat), 1.2 m high like the ramp tests' ledge.
const LEDGE_CENTER := Vector3(-19.2, 0.6, -3.6)
const LEDGE_SIZE := Vector3(2.6, 1.2, 2.4)

var island: Node3D

func _ready() -> void:
	name = "PracticeCove"
	var ledge := StaticBody3D.new()
	ledge.name = "PracticeLedge"
	ledge.position = LEDGE_CENTER
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = LEDGE_SIZE
	shape.shape = box
	ledge.add_child(shape)
	var mesh := MeshInstance3D.new()
	var cube := BoxMesh.new()
	cube.size = LEDGE_SIZE
	mesh.mesh = cube
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color("#b9a184")
	mesh.material_override = stone
	ledge.add_child(mesh)
	add_child(ledge)
	for row: Array in SIGNS:
		_sign(Vector3(row[2], 0, row[3]), str(row[0]), str(row[1]))

func _sign(at: Vector3, title: String, how: String) -> void:
	var post := MeshInstance3D.new()
	var pole := BoxMesh.new()
	pole.size = Vector3(0.12, 1.5, 0.12)
	post.mesh = pole
	post.position = at + Vector3(0, 0.75, 0)
	post.material_override = _flat(Color("#9b5750"))
	add_child(post)
	# The board turns toward a player coming along the lane from the west (Gemini: readable signposts).
	var facing := atan2(-0.894, -0.447 if at.z > 0.0 else 0.447)
	var board := MeshInstance3D.new()
	var plank := BoxMesh.new()
	plank.size = Vector3(2.5, 0.95, 0.1)
	board.mesh = plank
	board.position = at + Vector3(0, 1.62, 0)
	board.rotation.y = facing
	board.material_override = _flat(Color("#2c5f7a"))
	add_child(board)
	var normal := Vector3(sin(facing), 0, cos(facing))
	for side: float in [1.0, -1.0]: # readable from both sides
		var label := Label3D.new()
		label.name = "Sign_%s_%s" % [title, "front" if side > 0 else "back"]
		label.font_size = 36
		label.pixel_size = 0.0058
		label.outline_size = 3
		label.width = 400.0
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.text = "%s\n%s" % [tr(title), tr(how) % SketchKeys.label("deploy_decoy") if how.contains("%s") else tr(how)]
		label.position = at + Vector3(0, 1.62, 0) + normal * 0.06 * side
		label.rotation.y = facing if side > 0 else facing + PI
		add_child(label)

func _flat(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	return material
