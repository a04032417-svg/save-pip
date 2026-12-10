extends RefCounted
## Plan-view shape fitting for floor gadgets, after the host reads the stroke's surface tags.

static func slick(points: PackedVector3Array, length: float) -> Dictionary:
	if length < 4.0 or length > 12.5:
		return {}
	var axis := Vector2.RIGHT
	var longest := 0.0
	for i in points.size() - 1:
		for j in range(i + 1, points.size()):
			var span := _flat(points[j] - points[i])
			if span.length_squared() > longest:
				longest = span.length_squared()
				axis = span.normalized()
	var side := axis.orthogonal()
	var origin := _flat(points[0])
	var low := Vector2(INF, INF)
	var high := Vector2(-INF, -INF)
	for p in points:
		var offset := _flat(p) - origin
		var sample := Vector2(offset.dot(axis), offset.dot(side))
		low = low.min(sample)
		high = high.max(sample)
	var radii := (high - low) * 0.5
	if radii.x < 0.95 or radii.x > 2.2 or radii.y < 0.35 or radii.y / radii.x > 0.53:
		return {}
	var middle := (low + high) * 0.5
	var center := origin + axis * middle.x + side * middle.y
	var turned := 0.0
	var swept := 0.0
	var occupied := 0
	for i in points.size():
		var a := _flat(points[i]) - center
		var b := _flat(points[(i + 1) % points.size()]) - center
		var unit := Vector2(a.dot(axis) / radii.x, a.dot(side) / radii.y)
		if unit.length() < 0.58:
			return {}
		var step := a.angle_to(b)
		turned += step
		swept += absf(step)
		occupied |= 1 << (int(floor(fposmod(unit.angle(), TAU) / (PI * 0.5))) % 4)
	if absf(turned) < TAU * 0.8 or swept > TAU * 1.25 or occupied != 15:
		return {}
	return {"kind": "slick", "center": Vector3(center.x, points[0].y, center.y),
		"axis": axis, "radii": radii}

static func spring(points: PackedVector3Array, plan: float) -> Dictionary:
	if points.size() < 3 or plan < 1.8 or plan > 5.0:
		return {}
	var start := _flat(points[0])
	var end := _flat(points[-1])
	var span := end - start
	if span.length() < 0.7:
		return {}
	var apex_index := 0
	var depth := 0.0
	var across := span.normalized().orthogonal()
	for i in range(1, points.size() - 1):
		var distance := absf((_flat(points[i]) - start).dot(across))
		if distance > depth:
			depth = distance
			apex_index = i
	if depth < 0.55:
		return {}
	var apex := _flat(points[apex_index])
	var a := start - apex
	var b := end - apex
	if a.length() < 0.8 or b.length() < 0.8:
		return {}
	if absf(a.angle_to(b)) < deg_to_rad(42.0) or absf(a.angle_to(b)) > deg_to_rad(108.0):
		return {}
	if minf(a.length(), b.length()) / maxf(a.length(), b.length()) < 0.65:
		return {}
	if plan > (a.length() + b.length()) * 1.16:
		return {}
	for i in points.size():
		var tail := start if i <= apex_index else end
		var p := _flat(points[i])
		if p.distance_to(Geometry2D.get_closest_point_to_segment(p, tail, apex)) > 0.23:
			return {}
	var heading := (apex - (start + end) * 0.5).normalized()
	return {"kind": "spring", "center": points[apex_index], "axis": heading, "radii": Vector2.ONE * 0.94}

static func _flat(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)
