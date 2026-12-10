class_name StrokeShape
extends RefCounted
## Host-side recognition of a simplified chalk stroke.
## The client only sends points; the host reads the surfaces under them and decides the gadget.

const GROUND_SHAPE := preload("res://m3/ground_shape.gd")

const MAX_POINTS := 64
const SIMPLIFY_EPSILON := 0.12
const DECOY_MAX_LENGTH := 0.6
const STRAIGHTNESS := 0.85
const CLOSURE := 0.25
const ROUNDNESS := 0.45
const LOOP_LENGTH := Vector2(1.8, 10.5)
## Lantern and shield loops are told apart by size, with a dead zone between them so a hurried
## shield is never misread as a lantern (Gemini critique).
const LANTERN_RADIUS := Vector2(0.35, 0.65)
const SHIELD_RADIUS := Vector2(0.95, 1.6)
const HOOK_MAX_LENGTH := 12.0
const BRIDGE_SPAN := Vector2(2.0, 9.0)
const BRIDGE_MAX_RISE := 0.8
const RAMP_RISE := Vector2(0.6, 2.6)
const RAMP_RUN := Vector2(1.5, 6.0)
## Stay under the player's default 45 degree floor_max_angle so the ramp is walkable, not a wall.
const RAMP_MAX_SLOPE_DEG := 40.0
const BELOW_START := 0.6
## Ghost-line tint while drawing. The host still decides; this is only a hint.
const PREVIEW_COLORS := {
	"bridge": Color(0.85, 0.93, 1.0, 0.9),
	"ramp": Color(0.55, 0.95, 0.55, 0.9),
	"shield": Color(0.45, 0.95, 1.0, 0.9),
	"decoy": Color(1.0, 0.88, 0.3, 0.9),
	"cooling": Color(0.75, 0.75, 0.8, 0.55),
	"": Color(0.6, 0.6, 0.65, 0.45),
}
const PREVIEW_NAMES := {"bridge": "Bridge", "ramp": "Ramp", "shield": "Shield", "decoy": "Decoy", "cooling": "Recharging", "": ""}

## Where a cursor sample lands while drawing. Hits that fall into a gap (walls or a floor far
## below the stroke start) are replaced by the cursor ray's crossing with the start's height, so a
## straight gesture over a gap stays straight. Hits on higher ground (ledges) are kept, and so is
## upward-facing ground within ramp reach below the start, so ramps can be drawn downhill.
static func drawing_point(hit: Dictionary, start: Vector3, ray_origin: Vector3, ray_normal: Vector3) -> Vector3:
	if not hit.is_empty():
		var p: Vector3 = hit["position"]
		if p.y >= start.y - BELOW_START:
			return p
		var facing: Vector3 = hit.get("normal", Vector3.ZERO)
		if facing.y > 0.7 and p.y >= start.y - RAMP_RISE.y:
			return p
	var crossing: Variant = Plane(Vector3.UP, start.y).intersects_ray(ray_origin, ray_normal)
	return crossing if crossing != null else Vector3.INF

## Returns the points if they are usable, or an empty array.
static func sanitize(points: PackedVector3Array) -> PackedVector3Array:
	if points.is_empty() or points.size() > MAX_POINTS:
		return PackedVector3Array()
	for p in points:
		if not p.is_finite():
			return PackedVector3Array()
	return points

## Ramer-Douglas-Peucker simplification, run on the client before sending.
static func simplify(points: PackedVector3Array, epsilon: float = SIMPLIFY_EPSILON) -> PackedVector3Array:
	if points.size() < 3:
		return points
	var keep := PackedByteArray()
	keep.resize(points.size())
	keep.fill(0)
	keep[0] = 1
	keep[points.size() - 1] = 1
	var stack: Array[Vector2i] = [Vector2i(0, points.size() - 1)]
	while not stack.is_empty():
		var span: Vector2i = stack.pop_back()
		var best := -1.0
		var index := -1
		for i in range(span.x + 1, span.y):
			var d := _segment_distance(points[i], points[span.x], points[span.y])
			if d > best:
				best = d
				index = i
		if index != -1 and best > epsilon:
			keep[index] = 1
			stack.append(Vector2i(span.x, index))
			stack.append(Vector2i(index, span.y))
	var out := PackedVector3Array()
	for i in points.size():
		if keep[i] == 1:
			out.append(points[i])
	return out

## Length along the ground plan (XZ). Climbing a ledge wall adds no plan length, so a straight
## gesture toward a ledge stays straight even though the cursor traces ground, wall and top.
static func plan_length(points: PackedVector3Array) -> float:
	var total := 0.0
	for i in range(1, points.size()):
		total += Vector2(points[i].x - points[i - 1].x, points[i].z - points[i - 1].z).length()
	return total

static func path_length(points: PackedVector3Array) -> float:
	var total := 0.0
	for i in range(1, points.size()):
		total += points[i - 1].distance_to(points[i])
	return total

static func centroid(points: PackedVector3Array) -> Vector3:
	var sum := Vector3.ZERO
	for p in points:
		sum += p
	return sum / maxf(1.0, float(points.size()))

## tags: {"start", "mid", "end", "center"} -> "floor" | "gap" | "none", read by the host.
## Returns {"kind": ..., ...} or {"kind": "", "reason": ...}.
static func classify(points: PackedVector3Array, tags: Dictionary) -> Dictionary:
	var clean := sanitize(points)
	if clean.is_empty():
		return _reject("invalid points")
	var start := clean[0]
	var end := clean[-1]
	var length := path_length(clean)
	if length < DECOY_MAX_LENGTH:
		if tags.get("start") == "floor":
			return {"kind": "decoy", "pos": start}
		return _reject("tap needs ground")
	var plan := plan_length(clean)
	var chord := Vector2(end.x - start.x, end.z - start.z).length()
	if plan <= 0.0:
		return _reject("stroke has no ground extent")
	if chord / plan < CLOSURE and clean.size() >= 4:
		if _flat_floor(tags, start, end):
			var slick := GROUND_SHAPE.slick(clean, plan)
			if not slick.is_empty():
				return slick
		return _classify_loop(clean, length, tags)
	if chord / plan < STRAIGHTNESS:
		if _flat_floor(tags, start, end):
			var spring := GROUND_SHAPE.spring(clean, plan)
			if not spring.is_empty():
				return spring
		return _reject("stroke is neither straight nor closed")
	if tags.get("end_anchor", false):
		if tags.get("start") != "floor":
			return _reject("hook needs ground to start from")
		if start.distance_to(end) > HOOK_MAX_LENGTH:
			return _reject("hook anchor out of reach")
		return {"kind": "hook", "from": start, "anchor": tags.get("anchor_position", end)}
	if tags.get("start") != "floor" or tags.get("end") != "floor":
		return _reject("both ends need ground")
	var rise := absf(end.y - start.y)
	var run := Vector2(end.x - start.x, end.z - start.z).length()
	if tags.get("mid") == "gap":
		if rise > BRIDGE_MAX_RISE:
			return _reject("bridge ends are uneven")
		if chord < BRIDGE_SPAN.x or chord > BRIDGE_SPAN.y:
			return _reject("bridge span out of range")
		return {"kind": "bridge", "start": start, "end": end}
	if rise >= RAMP_RISE.x and rise <= RAMP_RISE.y and run >= RAMP_RUN.x and run <= RAMP_RUN.y:
		if rad_to_deg(atan2(rise, run)) > RAMP_MAX_SLOPE_DEG:
			return _reject("ramp is too steep to walk")
		var low := start if start.y < end.y else end
		var high := end if start.y < end.y else start
		return {"kind": "ramp", "low": low, "high": high}
	return _reject("line needs a gap below or a ledge to climb")

static func _flat_floor(tags: Dictionary, start: Vector3, end: Vector3) -> bool:
	return tags.get("start") == "floor" and tags.get("end") == "floor" \
		and tags.get("center") == "floor" and absf(start.y - end.y) <= 0.25

static func _classify_loop(points: PackedVector3Array, length: float, tags: Dictionary) -> Dictionary:
	if length < LOOP_LENGTH.x or length > LOOP_LENGTH.y:
		return _reject("loop size out of range")
	if tags.get("center") != "floor":
		return _reject("loop needs ground")
	var center := centroid(points)
	var near := INF
	var far := 0.0
	var mean := 0.0
	for p in points:
		var r := Vector2(p.x - center.x, p.z - center.z).length()
		near = minf(near, r)
		far = maxf(far, r)
		mean += r
	mean /= float(points.size())
	if far <= 0.0 or near / far < ROUNDNESS:
		return _reject("loop is not round enough")
	# A real loop turns once around its centre; scattered points jump back and forth.
	var turned := 0.0
	var travelled := 0.0
	for i in range(1, points.size()):
		var a := Vector2(points[i - 1].x - center.x, points[i - 1].z - center.z)
		var b := Vector2(points[i].x - center.x, points[i].z - center.z)
		var step := a.angle_to(b)
		turned += step
		travelled += absf(step)
	if absf(turned) < TAU * 0.8 or travelled > TAU * 1.3:
		return _reject("loop does not go around once")
	if mean >= LANTERN_RADIUS.x and mean <= LANTERN_RADIUS.y:
		return {"kind": "lantern", "center": center}
	if mean >= SHIELD_RADIUS.x and mean <= SHIELD_RADIUS.y:
		return {"kind": "shield", "center": center, "radius": mean}
	return _reject("loop size is between a lantern and a shield")

static func _reject(reason: String) -> Dictionary:
	return {"kind": "", "reason": reason}

static func _segment_distance(p: Vector3, a: Vector3, b: Vector3) -> float:
	var ab := b - a
	var t := 0.0 if ab.length_squared() == 0.0 else clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
	return p.distance_to(a + ab * t)
