class_name SketchWardrobe
extends RefCounted
## Airship wardrobe (SS-M4): rim-light trims earned only by bringing treasure home. Nothing is for
## sale and nothing is random; a trim unlocks when the shared trophy shelf holds what it asks for.

const ROWS := [
	{"id": "sun_trim", "name": "Sun-gold trim", "requires": {"Sun Coin": 1}, "color": Color("#ffb932")},
	{"id": "jade_trim", "name": "River-jade trim", "requires": {"River Jade": 2}, "color": Color("#1bbeaa")},
	{"id": "hive_trim", "name": "Hive-violet trim", "requires": {"Hive Idol": 3}, "color": Color("#a47be0")},
	{"id": "hoard_trim", "name": "Treasure-hoard trim", "requires": {"Sun Coin": 2, "River Jade": 2, "Hive Idol": 2}, "color": Color("#fff1c2")},
]

static func row(id: String) -> Dictionary:
	for r: Dictionary in ROWS:
		if r["id"] == id:
			return r
	return {}

static func is_unlocked(id: String, trophies: Dictionary) -> bool:
	var r := row(id)
	if r.is_empty():
		return false
	var needs: Dictionary = r["requires"]
	for item: String in needs:
		if int(trophies.get(item, 0)) < int(needs[item]):
			return false
	return true

## What is still missing, e.g. "2 more River Jade" ("" when unlocked).
static func missing(id: String, trophies: Dictionary) -> String:
	var r := row(id)
	var gaps := PackedStringArray()
	var needs: Dictionary = r.get("requires", {})
	for item: String in needs:
		var short := int(needs[item]) - int(trophies.get(item, 0))
		if short > 0:
			gaps.append(SketchLang.t("%d more %s") % [short, SketchLang.t(item)])
	return ", ".join(gaps)

## Rim colour for a trim; alpha 0 means "no trim" so the shader keeps its own rim.
static func trim_color(id: String) -> Color:
	var r := row(id)
	return r["color"] if not r.is_empty() else Color(0, 0, 0, 0)
