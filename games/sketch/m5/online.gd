class_name SketchOnline
extends RefCounted
## SS-F11a (owner #4, #5): playing together in the browser, through the Playgama relay (Bridge.mp).
## Quick match, a room of your own (its id shared as-is, Gemini on #55), or a friend's room id.
## The relay only works where Playgama runs it with the game's public token (Codex P2 on #55);
## anywhere else the web game stays solo and the title says so in one line. Desktop keeps ENet.

const WAIT_SECONDS := 15.0
const ERRORS := {
	"MULTIPLAYER_ROOM_NOT_FOUND": "No room with that id. Check it with your friend.",
	"MULTIPLAYER_ROOM_FULL": "That room is full.",
	"MULTIPLAYER_ROOM_CLOSED": "That crew is mid-raid. Quick match finds an open crew, or try this code again in a few minutes.",
	"MULTIPLAYER_ALREADY_IN_ROOM": "Still leaving the last room. Try again in a moment.",
}

## True while a room request is out; the title buttons wait.
static var busy := false
static var _attempt := 0

static func supported() -> bool:
	return OS.has_feature("web") and Bridge.mp != null and bool(Bridge.mp.is_supported)

static func can_invite() -> bool:
	return supported() and bool(Bridge.mp.is_invite_supported) and not Lobby.room_code.is_empty()

static func quick_match() -> void:
	_enter("quick", "")

static func make_room() -> void:
	_enter("make", "")

static func join(code: String) -> void:
	var id := code.strip_edges()
	if id.is_empty():
		Lobby.title_note("Type the room id your friend shared.")
		return
	_enter("join", id)

## A friend's invite link carries the room: join it once, as soon as the title is up.
static var _invite_used := false

static func join_from_invite() -> void:
	if _invite_used or not supported():
		return
	_invite_used = true
	var code: Variant = Bridge.mp.launch_room_id
	if code != null and not str(code).is_empty():
		join(str(code))

## Host: quick match fills open rooms only; a room in a raid or with four players is closed to it.
static var _open := true

static func keep_open(value: bool) -> void:
	if value != _open and supported() and bool(Bridge.mp.is_in_room):
		_open = value
		Bridge.mp.set_room_open(value)

static func invite() -> void:
	if can_invite():
		Bridge.mp.invite_to_room()

static func _enter(kind: String, code: String) -> void:
	if busy or Lobby.state != Lobby.State.OFFLINE or not supported():
		return
	busy = true
	_attempt += 1
	var attempt := _attempt
	Lobby.title_note({"quick": "Finding a room…", "make": "Making a room…"}.get(kind, "Joining the room…"))
	var options := {"maxPlayers": Lobby.ROOM_SIZE}
	match kind:
		"quick":
			Bridge.mp.join_or_create_room(options, func(ok: bool, _room: Variant) -> void: _entered(attempt, ok))
		"make":
			Bridge.mp.create_room(options, func(ok: bool, _room: Variant) -> void: _entered(attempt, ok))
		_:
			Bridge.mp.join_room(code, null, func(ok: bool) -> void: _entered(attempt, ok))
	var tree := Engine.get_main_loop() as SceneTree
	tree.create_timer(WAIT_SECONDS).timeout.connect(func() -> void: _give_up(attempt))

static func _entered(attempt: int, ok: bool) -> void:
	if attempt != _attempt:
		if ok:
			Bridge.mp.leave_room() # an answer after we gave up: do not stay in that room
		return
	busy = false
	if not ok:
		Lobby.title_note(ERRORS.get(str(Bridge.mp.last_error), "Could not reach the room. Try again."))
		return
	if Lobby.state != Lobby.State.OFFLINE:
		Bridge.mp.leave_room()
		return
	_open = true # a new room starts open
	var relay := SketchRelay.new(Bridge.mp)
	if bool(Bridge.mp.is_host):
		Lobby.host_online(relay)
	else:
		Lobby.join_online(relay)

static func _give_up(attempt: int) -> void:
	if not busy or attempt != _attempt:
		return
	_attempt += 1
	busy = false
	Lobby.title_note("Could not reach the room service. Try again.")
