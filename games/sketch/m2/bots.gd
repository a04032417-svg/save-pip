extends Node
## SS-F9 (owner #29): bots that play. Plan in F9_BOTS.md, critiqued by Gemini on #58. Roles go by bot
## seat order, in solo and in online rooms with empty seats alike:
##   Builder - bridges each gap ahead of a crewmate who needs it (both banks count), then the raft;
##   Guard   - a shield around a crewmate the bees close in on, rarely, so bees stay a threat;
##   Hauler  - once a player has the first chest, carries one more the stage still needs to the raft,
##             never one a player is going for.
## Otherwise every bot follows the leader, as before. The host runs this; bots have no input.

const BUILDER := 0
const GUARD := 1
const HAULER := 2
## The Builder waits this long after a carrier reaches the dock: the players get the first try.
const RAFT_WAIT := 3.0
const RAFT_SIZE := Vector2(1.7, 1.35)
## The Guard: bees this close to a crewmate, at most one bot shield this often (Gemini on #58).
const GUARD_RANGE := 4.0
const GUARD_EVERY := 8.0
const GUARD_RETRY := 1.0
const SHIELD_RADIUS := 1.2
## The Hauler leaves a chest to a human this close to it, or this much closer than the bot.
const KEEP_CLEAR := 4.0
const CLOSER_BY := 2.0
const PICKUP_REACH := 1.6
## No progress toward the goal for this long: set the chest down, wait, and skip that chest a while.
const STUCK_SECONDS := 6.0
const REPLAN_WAIT := 2.0
const SKIP_SECONDS := 20.0

var game: Node3D
var clock := 0.0
var _raft_due := -1.0
var _guard_ready_at := 0.0
var _haul_chest: TreasureChest
var _was_carrying := false
var _best := INF
var _progress_at := 0.0
var _wait_until := 0.0
var _skipped := {} # chest instance id -> clock until it may be chosen again
## Chests the Hauler has picked up this raid (tests read it).
var picked := 0
var _hauler: PlayerCharacter

func _physics_process(delta: float) -> void:
	if not Net.is_server_active() or Net.island_test or not Net.shot_path.is_empty():
		return
	clock += delta
	var round: SketchRound = game.island_round
	var bots: Array[PlayerCharacter] = []
	var crew: Array[PlayerCharacter] = []
	var leader: PlayerCharacter
	for player in game.players_root.get_children():
		if not player is PlayerCharacter:
			continue
		crew.append(player)
		if player.is_bot:
			bots.append(player)
		elif leader == null or player.is_carrying:
			leader = player
	if leader == null or round == null:
		return
	_hauler = bots[HAULER] if bots.size() > HAULER else null
	for i in bots.size():
		var bot := bots[i]
		if round.phase >= SketchRound.Phase.ESCAPED:
			steer(bot, bot.global_position)
			continue
		var goal := leader.global_position + Vector3(-1.25, 0, (1 if i % 2 == 0 else -1) * 1.6)
		if i == HAULER and _haul(bot, crew, round):
			continue
		steer(bot, route(game.chalk, bot.global_position, goal))
		if i == BUILDER:
			_build(crew, leader)
			_raft(crew, round)
		elif i == GUARD:
			_guard(bot, crew)

# --- Builder ---

## A bridge for every gap a crewmate stands before and needs to cross; never the lesson gap. A player
## at the near (west) edge always wants across, as before; a bot wants across when where it is going
## (the leader, the Hauler's chest or the dock) lies on the other bank.
func _build(crew: Array[PlayerCharacter], leader: PlayerCharacter) -> void:
	for gap in SketchIsland.GAPS:
		var a: Vector3 = gap[0]
		var b: Vector3 = gap[1]
		if bridge_at(game.chalk, a):
			continue
		if SketchTutorial.holding_first_gap and gap == SketchIsland.GAPS[0]:
			continue
		for mate in crew:
			var p := mate.global_position
			if absf(p.z) >= 2.6:
				continue
			var west := p.x >= a.x - 2.25 and p.x < a.x + 0.5
			var east := p.x > b.x - 0.5 and p.x <= b.x + 2.25
			var bound := INF if not mate.is_bot else _heading_x(mate, leader)
			if (west and bound > b.x) or (east and mate.is_bot and bound < a.x):
				game.chalk.request_bridge(a, b)
				return

## Where a bot is going along the island: the dock with treasure, the Hauler's chest, else the leader.
func _heading_x(bot: PlayerCharacter, leader: PlayerCharacter) -> float:
	if bot.is_carrying:
		return SketchIsland.DOCK_CENTER.x
	if bot == _hauler and is_instance_valid(_haul_chest):
		return _haul_chest.global_position.x
	return leader.global_position.x

## The raft ring, once a carrier has waited RAFT_WAIT seconds at the dock and no raft lesson shows.
func _raft(crew: Array[PlayerCharacter], round: SketchRound) -> void:
	if round.raft_drawn or round.phase != SketchRound.Phase.SCAVENGE:
		_raft_due = -1.0
		return
	var lessons := game.get_node_or_null("Tutorial") as SketchTutorial
	if lessons != null and lessons.step == "raft":
		_raft_due = -1.0
		return
	var carrier_at_dock := false
	for mate in crew:
		carrier_at_dock = carrier_at_dock or (mate.is_carrying and mate.global_position.distance_to(SketchIsland.DOCK_CENTER) <= 8.0)
	if not carrier_at_dock:
		_raft_due = -1.0
	elif _raft_due < 0.0:
		_raft_due = clock + RAFT_WAIT
	elif clock >= _raft_due:
		round.try_draw_raft(raft_ring())
		_raft_due = -1.0

static func raft_ring() -> PackedVector3Array:
	var ring := PackedVector3Array()
	for k in 17:
		var t := TAU * k / 16.0
		ring.append(Vector3(SketchIsland.RAFT_CENTER.x + cos(t) * RAFT_SIZE.x, -1.1, sin(t) * RAFT_SIZE.y))
	return ring

# --- Guard ---

func _guard(bot: PlayerCharacter, crew: Array[PlayerCharacter]) -> void:
	if clock < _guard_ready_at:
		return
	var swarms: Array[Node3D] = []
	for swarm in [game.get("bees"), game.get("extra_bees")]:
		if swarm is Node3D and is_instance_valid(swarm):
			swarms.append(swarm)
	# Carriers first, then players, then bots.
	var order := crew.duplicate()
	order.sort_custom(func(x: PlayerCharacter, y: PlayerCharacter) -> bool:
		return _guard_rank(x) < _guard_rank(y))
	for mate: PlayerCharacter in order:
		if mate.is_stunned or _shielded(mate.global_position):
			continue
		if mate.peer_id == Net.my_id() and game.chalk.is_dragging_bridge:
			continue # the host is drawing: their own shield may be on its way
		var near := false
		for swarm in swarms:
			near = near or swarm.global_position.distance_to(mate.global_position) <= GUARD_RANGE
		if not near:
			continue
		var at := Vector3(mate.global_position.x, 0, mate.global_position.z)
		var result: Dictionary = game.chalk.validate_and_spawn_stroke(bot.peer_id, ring(at, SHIELD_RADIUS))
		_guard_ready_at = clock + (GUARD_EVERY if result.get("spawned", false) else GUARD_RETRY)
		return

static func _guard_rank(mate: PlayerCharacter) -> int:
	return 0 if mate.is_carrying else (1 if not mate.is_bot else 2)

func _shielded(point: Vector3) -> bool:
	for shield in game.chalk.get_shields():
		if shield.covers(point):
			return true
	return false

static func ring(center: Vector3, radius: float, steps: int = 16) -> PackedVector3Array:
	var out := PackedVector3Array()
	for k in steps + 1:
		var t := TAU * k / steps
		out.append(center + Vector3(cos(t) * radius, 0, sin(t) * radius))
	return out

# --- Hauler ---

## True when the Hauler has a job this frame (carrying, or on its way to a chest).
func _haul(bot: PlayerCharacter, crew: Array[PlayerCharacter], round: SketchRound) -> bool:
	if _was_carrying and not bot.is_carrying:
		_wait_until = clock + REPLAN_WAIT # it fell, was caught, or set the chest down
		if is_instance_valid(_haul_chest):
			_skipped[_haul_chest.get_instance_id()] = clock + REPLAN_WAIT
		_haul_chest = null
	_was_carrying = bot.is_carrying
	if bot.is_stunned or clock < _wait_until:
		return false
	var target: Vector3
	if bot.is_carrying:
		target = SketchIsland.RAFT_CENTER + Vector3(0, 1.0, 0) if round.raft_drawn else SketchIsland.DOCK_CENTER + Vector3(-1.4, 0.9, 1.4)
	else:
		if not is_instance_valid(_haul_chest) or not _free(_haul_chest, round):
			_haul_chest = _choose(bot, crew, round)
			_best = INF
			_progress_at = clock
		if _haul_chest == null:
			return false
		target = _haul_chest.global_position
		if bot.global_position.distance_to(target) <= PICKUP_REACH:
			_haul_chest.pickup(bot)
			_was_carrying = bot.is_carrying
			if bot.is_carrying:
				picked += 1
			_best = INF
			_progress_at = clock
			return true
	# Stuck: no step closer for STUCK_SECONDS (a gap that will not be bridged, a rock in the way).
	var distance := Vector2(target.x - bot.global_position.x, target.z - bot.global_position.z).length()
	if distance < 1.0 or distance < _best - 0.5: # arrived (waiting at the dock or aboard) counts as progress
		_best = distance
		_progress_at = clock
	elif clock - _progress_at > STUCK_SECONDS:
		if bot.is_carrying:
			for chest in round.chests:
				if chest.carrier_path == bot.get_path():
					chest.drop()
		if is_instance_valid(_haul_chest):
			_skipped[_haul_chest.get_instance_id()] = clock + SKIP_SECONDS
		_haul_chest = null
		_was_carrying = false
		_wait_until = clock + REPLAN_WAIT
		return false
	steer(bot, route(game.chalk, bot.global_position, target))
	return true

## Only while the stage still needs treasure that no player is carrying or has stowed.
func _choose(bot: PlayerCharacter, crew: Array[PlayerCharacter], round: SketchRound) -> TreasureChest:
	var goal := int(SketchStages.row(Lobby.stage)["goal"]) if Net.lobby_enabled else 1
	var secured := round._boarded_cargo().size()
	for mate in crew:
		if mate.is_carrying and not mate.is_bot:
			secured += 1
	# The first chest is always a player's (Gemini on #58: the player stays the hero); the Hauler only
	# helps with what the stage needs beyond it.
	if secured == 0 or secured >= goal:
		return null
	var best: TreasureChest
	var best_distance := INF
	for chest in round.chests:
		if not _free(chest, round) or clock < float(_skipped.get(chest.get_instance_id(), -1.0)):
			continue
		var mine := bot.global_position.distance_to(chest.global_position)
		var taken := false
		for mate in crew:
			if not mate.is_bot:
				# A player with empty hands may be heading for any chest nearer to them; one already
				# carrying is not, so only standing right by a chest keeps it.
				var theirs := mate.global_position.distance_to(chest.global_position)
				taken = taken or theirs <= KEEP_CLEAR or (not mate.is_carrying and theirs + CLOSER_BY <= mine)
		if not taken and mine < best_distance:
			best = chest
			best_distance = mine
	return best

func _free(chest: TreasureChest, round: SketchRound) -> bool:
	return is_instance_valid(chest) and not chest.is_extracted and chest.carrier_path.is_empty() \
		and not round._boarded_cargo().has(chest)

# --- movement ---

## Toward `goal`, but over a gap only on a bridge: without one, wait at the near edge, lined up.
static func route(chalk: ChalkSystem, from: Vector3, goal: Vector3) -> Vector3:
	var out := goal
	for gap in SketchIsland.GAPS:
		var a: Vector3 = gap[0]
		var b: Vector3 = gap[1]
		var ahead := goal.x > a.x - 2.25 and from.x < b.x + 0.8
		var behind := goal.x < b.x + 2.25 and from.x > a.x - 0.8
		if from.x < a.x and ahead:
			out.z = 0.0
			if not bridge_at(chalk, a):
				out.x = minf(out.x, a.x - 0.65)
		elif from.x > b.x and behind:
			out.z = 0.0
			if not bridge_at(chalk, a):
				out.x = maxf(out.x, b.x + 0.65)
		elif from.x >= a.x and from.x <= b.x:
			out.z = 0.0 # on the bridge: straight across
	return out

static func bridge_at(chalk: ChalkSystem, anchor: Vector3) -> bool:
	for bridge in chalk.get_bridges():
		# SS-F1 (Codex #18): a bridge drawn from the far bank counts too.
		if bridge.start_point.distance_to(anchor) < 1.0 or bridge.end_point.distance_to(anchor) < 1.0:
			return true
	return false

static func steer(player: PlayerCharacter, goal: Vector3, stop: float = 0.28) -> bool:
	var offset := Vector2(goal.x - player.global_position.x, goal.z - player.global_position.z)
	var arrived := offset.length() <= stop
	player.override_input = {
		"move": Vector2.ZERO if arrived else offset.normalized(),
		"jump": false,
		"interact": false,
		"yaw": 0.0
	}
	return arrived
