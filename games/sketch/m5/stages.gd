class_name SketchStages
extends RefCounted
## SS-M5.2 stage campaign: 9 stages in 3 chapters (15 in 5 since SS-N9) as data rows on the existing island (plan #31, agreed by
## Gemini and Codex). A row picks the island variant, where the three chests lie, how many treasures the
## goal asks for, the tide, and up to three modifiers (fast ram, extra bees, night).

## Chest layouts, all on land and clear of rocks, ruins and trees:
## A = the original three by the ruins; B = one by the ruins, one past the ram's lane on Painted Cliffs, one
## on the far side of the cliffs; C = spread wide: the west beach and both flanks of Tidebreak Point.
const LAYOUTS := {
	"A": [Vector3(-7.4, 0.49, 0), Vector3(-7.8, 0.49, -3.2), Vector3(-10.2, 0.49, -4.5)],
	"B": [Vector3(-7.4, 0.49, 0), Vector3(8.0, 0.49, -2.6), Vector3(7.6, 0.49, 4.0)],
	"C": [Vector3(-14.0, 0.49, 1.8), Vector3(22.0, 0.49, -1.6), Vector3(26.0, 0.49, 1.9)],
	# SS-N9 (owner's negatives #3): new mixes made only of the spots above, already checked on every island.
	"D": [Vector3(-10.2, 0.49, -4.5), Vector3(8.0, 0.49, -2.6), Vector3(26.0, 0.49, 1.9)],
	"E": [Vector3(-14.0, 0.49, 1.8), Vector3(7.6, 0.49, 4.0), Vector3(-7.8, 0.49, -3.2)],
}

const ROWS := [
	# Chapter 1 — Sunbreak Cove
	{"id": "s1", "chapter": 1, "name": "First Light", "island": "sunbreak_cove", "layout": "A", "goal": 1, "tide": 360.0, "mods": []},
	{"id": "s2", "chapter": 1, "name": "Over the River", "island": "sunbreak_cove", "layout": "B", "goal": 2, "tide": 360.0, "mods": []},
	{"id": "s3", "chapter": 1, "name": "Buzzing Ruins", "island": "sunbreak_cove", "layout": "A", "goal": 3, "tide": 330.0, "mods": ["extra_bees"]},
	# Chapter 2 — Ram Ridge (needs the spare plank)
	{"id": "s4", "chapter": 2, "name": "Ram's Lane", "island": "ram_ridge", "layout": "B", "goal": 1, "tide": 300.0, "mods": []},
	{"id": "s5", "chapter": 2, "name": "Thunder Hooves", "island": "ram_ridge", "layout": "B", "goal": 2, "tide": 300.0, "mods": ["fast_ram"]},
	{"id": "s6", "chapter": 2, "name": "Far Point", "island": "ram_ridge", "layout": "C", "goal": 3, "tide": 300.0, "mods": ["fast_ram", "extra_bees"]},
	# Chapter 3 — Lantern Marsh (needs lantern oil)
	{"id": "s7", "chapter": 3, "name": "Dusk Marsh", "island": "lantern_marsh", "layout": "A", "goal": 1, "tide": 300.0, "mods": ["night"]},
	{"id": "s8", "chapter": 3, "name": "Frog Shallows", "island": "lantern_marsh", "layout": "C", "goal": 2, "tide": 300.0, "mods": ["night"]},
	{"id": "s9", "chapter": 3, "name": "The Long Night", "island": "lantern_marsh", "layout": "B", "goal": 3, "tide": 280.0, "mods": ["night", "extra_bees"]},
	# SS-N9 (owner's negatives #3 and #9, agreed with Gemini): two more chapters on the same islands, with
	# the Snapper Crab. "after" = the stage that must be cleared before this chapter opens.
	# Chapter 4 — Crab Tides (Sunbreak Cove, opens after s9)
	{"id": "s10", "chapter": 4, "name": "Snip Shore", "island": "sunbreak_cove", "layout": "D", "goal": 1, "tide": 330.0, "mods": ["crabs"], "after": "s9"},
	{"id": "s11", "chapter": 4, "name": "Broken Bridges", "island": "sunbreak_cove", "layout": "E", "goal": 2, "tide": 320.0, "mods": ["crabs", "fast_ram"]},
	{"id": "s12", "chapter": 4, "name": "Claw Point", "island": "sunbreak_cove", "layout": "C", "goal": 3, "tide": 310.0, "mods": ["crabs", "extra_bees"]},
	# Chapter 5 — Storm Night (Lantern Marsh at night, opens after s12)
	{"id": "s13", "chapter": 5, "name": "Gathering Storm", "island": "lantern_marsh", "layout": "D", "goal": 2, "tide": 300.0, "mods": ["night", "crabs"], "after": "s12"},
	{"id": "s14", "chapter": 5, "name": "Thunder Tide", "island": "lantern_marsh", "layout": "E", "goal": 2, "tide": 280.0, "mods": ["night", "crabs", "extra_bees"]},
	{"id": "s15", "chapter": 5, "name": "Eye of the Storm", "island": "lantern_marsh", "layout": "B", "goal": 3, "tide": 260.0, "mods": ["night", "crabs", "extra_bees"]},
]

## A clear with this share of the tide left (or one treasure beyond the goal) earns a second star.
const FAST_SHARE := 0.35
## Salvage paid once for each new star (exactly once: only the improvement over the best is paid).
const STAR_BONUS := 5

static func index_of(id: String) -> int:
	for i in ROWS.size():
		if ROWS[i]["id"] == id:
			return i
	return -1

static func count() -> int:
	return ROWS.size()

static func row(index: int) -> Dictionary:
	return ROWS[clampi(index, 0, ROWS.size() - 1)]

static func chests(index: int) -> Array:
	return LAYOUTS[row(index)["layout"]]

## SS-F8b: today's daily raid adds one twist to its stage (set only while a daily raid runs).
static var daily_twist := ""

static func has_mod(index: int, mod: String) -> bool:
	return (row(index)["mods"] as Array).has(mod) or (not daily_twist.is_empty() and mod == daily_twist)

## Stars for one escape: 0 below the goal; 1 = goal; 2 = goal and fast, or a treasure beyond the goal;
## 3 = all three and fast (Gemini Q3: treasures + time, so rushing alone never earns 3).
static func stars(index: int, extracted: int, seconds_left: float, tide: float) -> int:
	var goal := int(row(index)["goal"])
	if extracted < goal:
		return 0
	var fast := tide > 0.0 and seconds_left / tide >= FAST_SHARE
	if extracted >= 3 and fast:
		return 3
	if fast or extracted > goal:
		return 2
	return 1

## A stage is open when its island is unlocked and it opens its chapter or the stage before it was cleared,
## so an upgrade that opens an island opens that chapter at once.
static func is_unlocked(index: int, best: Dictionary, owned_upgrades: Array) -> bool:
	if index < 0 or index >= ROWS.size():
		return false
	if not SketchIslands.is_unlocked(row(index)["island"], owned_upgrades):
		return false
	if row(index).has("after") and int(best.get(row(index)["after"], 0)) <= 0:
		return false
	return _opens_chapter(index) or int(best.get(row(index - 1)["id"], 0)) > 0

static func _opens_chapter(index: int) -> bool:
	return index == 0 or int(row(index - 1)["chapter"]) != int(row(index)["chapter"])

## Why a stage is closed, e.g. "clear stage 3" or "needs Spare plank chalk" ("" when open).
static func lock_reason(index: int, best: Dictionary, owned_upgrades: Array) -> String:
	var island: Dictionary = SketchIslands.row(row(index)["island"])
	if not SketchIslands.is_unlocked(island["id"], owned_upgrades):
		return SketchLang.t("needs %s") % SketchLang.t(String(SketchUpgrades.row(island["requires"]).get("name", island["requires"])))
	if row(index).has("after") and int(best.get(row(index)["after"], 0)) <= 0:
		return SketchLang.t("clear stage %d") % (index_of(String(row(index)["after"])) + 1)
	if not _opens_chapter(index) and int(best.get(row(index - 1)["id"], 0)) <= 0:
		return SketchLang.t("clear stage %d") % index
	return ""

## Where Play continues: the first open stage not yet cleared, else the last open one.
static func next_stage(best: Dictionary, owned_upgrades: Array) -> int:
	var last_open := 0
	for i in ROWS.size():
		if not is_unlocked(i, best, owned_upgrades):
			continue
		last_open = i
		if int(best.get(row(i)["id"], 0)) <= 0:
			return i
	return last_open

static func goal_text(index: int) -> String:
	var goal := int(row(index)["goal"])
	return SketchLang.t("Stage %d · %s · bring %s") % [index + 1, SketchLang.t(row(index)["name"]),
		SketchLang.t("1 treasure") if goal == 1 else (SketchLang.t("%d treasures") % goal if goal < 3 else SketchLang.t("all 3 treasures"))]

## SS-M5.3 clarity: why this many stars, and what the next star needs.
static func star_reason(index: int, extracted: int, seconds_left: float, tide: float) -> String:
	var goal := int(row(index)["goal"])
	var got := stars(index, extracted, seconds_left, tide)
	match got:
		0:
			return SketchLang.t("the goal is 1 treasure") if goal == 1 else SketchLang.t("the goal is %d treasures") % goal
		1:
			var fast := SketchLang.t("escape with %d%% of the tide left") % int(FAST_SHARE * 100)
			return SketchLang.t("next star: %s") % fast + (SketchLang.t(", or bring one more treasure") if goal < chests(index).size() else "")
		2:
			return SketchLang.t("third star: all three treasures with %d%% of the tide left") % int(FAST_SHARE * 100)
	return SketchLang.t("perfect run")

## SS-N7 (owner's negatives #7): the star rules, shown before the raid.
static func star_rules_text() -> String:
	return SketchLang.t("2 stars: fast (%d%% of the tide left) or one treasure beyond the goal · 3 stars: all 3 treasures, fast") % int(FAST_SHARE * 100)

static func star_text(count_stars: int) -> String:
	return SketchLang.t("%d/3 stars") % count_stars


static func clock(seconds: float) -> String:
	var rounded := int(ceil(maxf(seconds, 0.0)))
	return "%d:%02d" % [rounded / 60, rounded % 60]
