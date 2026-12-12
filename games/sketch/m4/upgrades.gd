class_name SketchUpgrades
extends RefCounted
## Airship workbench upgrades (SS-M4). Each row is data: balance changes need no code. Every
## upgrade changes how a gadget plays (more of it, longer, sooner), never a hidden stat, and each
## costs salvage that was earned by extracting loot.

const ROWS := [
	{"id": "extra_bridge", "name": "Spare plank chalk", "cost": 20, "requires": "", "effect": {"max_bridges": 1}},
	{"id": "lantern_oil", "name": "Lantern oil", "cost": 30, "requires": "", "effect": {"lantern_lifetime": 7.5}},
	{"id": "quick_hook", "name": "Greased hook", "cost": 40, "requires": "extra_bridge", "effect": {"hook_cooldown": -1.5}},
	{"id": "spare_shield", "name": "Second shield ring", "cost": 50, "requires": "lantern_oil", "effect": {"max_shields": 1}},
]

## The values an island round starts from before any upgrade.
const BASE := {
	"max_bridges": ChalkSystem.MAX_BRIDGES,
	"max_shields": ChalkSystem.MAX_SHIELDS,
	"lantern_lifetime": ChalkLantern.LIFETIME,
	"hook_cooldown": ChalkSystem.HOOK_COOLDOWN,
}

static func row(id: String) -> Dictionary:
	for r: Dictionary in ROWS:
		if r["id"] == id:
			return r
	return {}

## Why `owned` cannot buy `id` with `salvage`, or "" when it can.
static func refusal(id: String, owned: Array, salvage: int) -> String:
	var r := row(id)
	if r.is_empty():
		return SketchLang.t("unknown upgrade")
	if owned.has(id):
		return SketchLang.t("already built")
	if not String(r["requires"]).is_empty() and not owned.has(r["requires"]):
		return SketchLang.t("needs %s") % SketchLang.t(String(row(r["requires"]).get("name", r["requires"])))
	if salvage < int(r["cost"]):
		return SketchLang.t("needs %d salvage") % int(r["cost"])
	return ""

## Gadget tuning for a round, from the upgrades the airship owns. Unknown ids are ignored so an
## older game can still read a newer save's list.
static func tuning(owned: Array) -> Dictionary:
	var out := BASE.duplicate()
	for id in owned:
		var r := row(String(id))
		if r.is_empty():
			continue
		var effect: Dictionary = r["effect"]
		for key: String in effect:
			out[key] = out[key] + effect[key]
	out["hook_cooldown"] = maxf(float(out["hook_cooldown"]), 1.0)
	return out
