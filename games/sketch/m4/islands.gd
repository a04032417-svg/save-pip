class_name SketchIslands
extends RefCounted
## Airship map table (SS-M4): island variants as data rows. A variant changes the monster mix, the
## tide and what each chest is worth; new variants unlock through workbench upgrades, so progress
## opens new places to raid instead of only bigger numbers.

const DEFAULT := "sunbreak_cove"

const ROWS := [
	{"id": "sunbreak_cove", "name": "Sunbreak Cove", "requires": "", "tide": 360.0,
		"monsters": ["bees", "ram", "ghost", "frog"], "salvage_per_chest": 10},
	{"id": "ram_ridge", "name": "Ram Ridge", "requires": "extra_bridge", "tide": 300.0,
		"monsters": ["bees", "ram"], "salvage_per_chest": 15},
	{"id": "lantern_marsh", "name": "Lantern Marsh at dusk", "requires": "lantern_oil", "tide": 300.0,
		"monsters": ["bees", "ghost", "frog"], "salvage_per_chest": 15},
]

static func row(id: String) -> Dictionary:
	for r: Dictionary in ROWS:
		if r["id"] == id:
			return r
	return {}

## The variant a room will actually raid: unknown ids fall back to the default island.
static func resolve(id: String) -> Dictionary:
	var r := row(id)
	return r if not r.is_empty() else row(DEFAULT)

static func is_unlocked(id: String, owned_upgrades: Array) -> bool:
	var r := row(id)
	return not r.is_empty() and (String(r["requires"]).is_empty() or owned_upgrades.has(r["requires"]))

static func has_monster(id: String, monster: String) -> bool:
	return (resolve(id)["monsters"] as Array).has(monster)
