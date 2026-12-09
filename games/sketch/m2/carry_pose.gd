extends SkeletonModifier3D

var mount: Node3D
var arms: Array[Vector3i] = []

func setup(skeleton: Skeleton3D, carry_mount: Node3D) -> void:
	mount = carry_mount
	for side in [".l", ".r"]:
		arms.append(Vector3i(skeleton.find_bone("upperarm" + side),
			skeleton.find_bone("lowerarm" + side), skeleton.find_bone("hand" + side)))

func _process_modification() -> void:
	var skeleton := get_skeleton()
	var chest := skeleton.get_bone_global_pose(skeleton.find_bone("chest")).origin
	var chest_height := mount.get_parent_node_3d().to_local(skeleton.to_global(chest)).y
	mount.position.y = clampf(chest_height - 0.07, 0.78, 1.0)
	for i in arms.size():
		var side := -1.0 if i == 0 else 1.0
		var grip := mount.to_global(Vector3(side * 0.415, -0.10, -0.12))
		_pose_arm(skeleton, arms[i], skeleton.to_local(grip), side)

func _pose_arm(skeleton: Skeleton3D, bones: Vector3i, target: Vector3, side: float) -> void:
	var shoulder := skeleton.get_bone_global_pose(bones.x).origin
	var elbow := skeleton.get_bone_global_pose(bones.y).origin
	var wrist := skeleton.get_bone_global_pose(bones.z).origin
	var upper := shoulder.distance_to(elbow)
	var lower := elbow.distance_to(wrist)
	var axis := (target - shoulder).normalized()
	var distance := clampf(shoulder.distance_to(target), absf(upper - lower) + 0.01, upper + lower - 0.01)
	var along := (upper * upper - lower * lower + distance * distance) / (2.0 * distance)
	var bend := sqrt(maxf(0.0, upper * upper - along * along))
	# The model faces +Z and is turned around by its parent avatar.
	var pole := Vector3(-side * 0.42, -1.0, -0.1).slide(axis).normalized()
	var upper_direction := axis * along + pole * bend
	_aim_bone(skeleton, bones.x, elbow - shoulder, upper_direction)
	elbow = skeleton.get_bone_global_pose(bones.y).origin
	wrist = skeleton.get_bone_global_pose(bones.z).origin
	_aim_bone(skeleton, bones.y, wrist - elbow, shoulder + axis * distance - elbow)
	var hand := skeleton.get_bone_global_pose(bones.z).basis.y
	_aim_bone(skeleton, bones.z, hand, Vector3(side * 0.40, 0.24, 1.0))

func _aim_bone(skeleton: Skeleton3D, bone: int, from: Vector3, to: Vector3) -> void:
	var current := skeleton.get_bone_global_pose(bone)
	var delta := Quaternion(from.normalized(), to.normalized())
	current.basis = Basis(delta) * current.basis
	skeleton.set_bone_global_pose(bone, current)
