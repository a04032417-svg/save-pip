class_name SketchDaily
extends RefCounted
## SS-F8b (owner #11): one daily raid, the same for everyone on a UTC day (plan F8B_DAILY.md, #60).
## The date picks a stage and a twist the stage does not already have. It pays salvage like any raid
## but records no stars, best times or unlocks. This device keeps today's best score and a day streak;
## with the platform's in-game leaderboards (Playgama, once the public token is set) the score also
## goes to the daily board. Changing the device clock only fools this device's own streak.

const TWISTS := ["extra_bees", "fast_ram", "night"]
const TWIST_NAMES := {"extra_bees": "more bees", "fast_ram": "fast ram", "night": "night"}
const BOARD := "daily_raid"
const STREAK_FEAT := 3

static func today() -> String:
	return Time.get_date_string_from_system(true)

static func pick(date: String) -> Dictionary:
	var value := date.hash() & 0x7FFFFFFF
	var stage := value % SketchStages.count()
	var own: Array = SketchStages.row(stage)["mods"]
	var options := TWISTS.filter(func(t: String) -> bool: return not own.has(t))
	var twist: String = options[(value / SketchStages.count()) % options.size()] if not options.is_empty() else ""
	return {"stage": stage, "twist": twist, "date": date}

static func label(date: String = today()) -> String:
	var today_pick := pick(date)
	var name := TranslationServer.translate(SketchStages.row(today_pick["stage"])["name"])
	var twist := str(today_pick["twist"])
	if twist.is_empty():
		return TranslationServer.translate("Daily · %s") % name
	return TranslationServer.translate("Daily · %s · %s") % [name, TranslationServer.translate(TWIST_NAMES[twist])]

## Treasure first, then speed: every chest home outweighs any amount of tide left.
static func score(extracted: int, seconds_left: float) -> int:
	return maxi(extracted, 0) * 1000 + int(floor(maxf(seconds_left, 0.0)))

static func yesterday(date: String) -> String:
	var unix := Time.get_unix_time_from_datetime_string(date + "T00:00:00")
	return Time.get_date_string_from_unix_time(unix - 86400)

## Records a finished daily raid on this device. Returns {score, best, streak, new_best}.
static func record(date: String, points: int) -> Dictionary:
	var kept: Dictionary = SketchSettings.get_value("daily", {})
	var best := int(kept.get("best", -1)) if str(kept.get("best_date", "")) == date else -1
	var streak := int(kept.get("streak", 0))
	var last := str(kept.get("last", ""))
	if last != date:
		streak = streak + 1 if last == yesterday(date) else 1
	var new_best := points > best
	best = maxi(best, points)
	SketchSettings.set_value("daily", {"best": best, "best_date": date, "streak": streak, "last": date})
	SketchFeats.earn("daily_raider")
	if streak >= STREAK_FEAT:
		SketchFeats.earn("daily_streak")
	return {"score": points, "best": best, "streak": streak, "new_best": new_best}

## Today's best and the streak as this device knows them (best -1: not played today).
static func status(date: String = today()) -> Dictionary:
	var kept: Dictionary = SketchSettings.get_value("daily", {})
	var streak := int(kept.get("streak", 0))
	var last := str(kept.get("last", ""))
	if last != date and last != yesterday(date):
		streak = 0 # the streak broke
	return {"best": int(kept.get("best", -1)) if str(kept.get("best_date", "")) == date else -1, "streak": streak}

## "in_game", "native", "native_popup" or "not_available" (anywhere but a portal with boards set up).
static func board_type() -> String:
	if not OS.has_feature("web") or Bridge.leaderboards == null:
		return "not_available"
	return str(Bridge.leaderboards.type)

static func submit(points: int) -> void:
	if board_type() in ["in_game", "native", "native_popup"]:
		Bridge.leaderboards.set_score(BOARD, points)

## Today's top entries from the in-game board; `done` gets an Array of {name, score, rank}.
static func fetch_top(done: Callable) -> void:
	if board_type() != "in_game":
		done.call([])
		return
	Bridge.leaderboards.get_entries(BOARD, func(ok: bool, entries: Variant = null) -> void:
		var rows := []
		if ok and entries is Array:
			for entry: Variant in (entries as Array).slice(0, 5):
				if entry is Dictionary:
					rows.append({"name": str(entry.get("name", "?")), "score": int(entry.get("score", 0)), "rank": int(entry.get("rank", rows.size() + 1))})
		done.call(rows), Bridge.LeaderboardPeriod.DAILY)
