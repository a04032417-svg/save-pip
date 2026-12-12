extends RefCounted
## SS-F11a test double for the Playgama relay: one room, delivered by tick(now). Each message is
## delayed 20-120 ms at random but, like the real WebSocket relay, never overtakes an earlier one
## from the same sender to the same receiver. cut() drops a player silently (an unclean
## disconnect: no player_left); leave() is a clean exit.

var players: Array[Endpoint] = []
var host := ""
var jitter := true
var enforce_budget := false
var _queue: Array = [] # [due, receiver, from, type, data]
var _last_due := {} # "from>to" -> due
var _now := 0.0
var _rng := RandomNumberGenerator.new()

class Endpoint extends SketchRelay:
	var hub
	var id := ""
	var alive := true
	var left := false
	var sent := 0
	var refused := 0
	var largest_raw := 0
	var largest_compressed := 0
	var _message_tokens := 30.0
	var _byte_tokens := 71680.0
	var _credit_at := 0.0

	func my_id() -> String:
		return id

	func host_id() -> String:
		return hub.host

	func room_id() -> String:
		return "TESTROOM"

	func send(type: String, data: Dictionary, to: String) -> void:
		if alive and not left:
			var bytes := JSON.stringify(data).to_utf8_buffer().size()
			if data.has("b"):
				largest_raw = maxi(largest_raw, bytes)
			elif data.has("z"):
				largest_compressed = maxi(largest_compressed, bytes)
			if hub.enforce_budget:
				var now: float = hub._now
				var elapsed := maxf(now - _credit_at, 0.0)
				_credit_at = now
				_message_tokens = minf(30.0, _message_tokens + elapsed * 50.0)
				_byte_tokens = minf(71680.0, _byte_tokens + elapsed * 65536.0)
				if bytes > 65536 or _message_tokens < 1.0 or _byte_tokens < bytes:
					refused += 1
					return
				_message_tokens -= 1.0
				_byte_tokens -= bytes
			sent += 1
			hub.post(id, type, data, to)

	func leave() -> void:
		if not left:
			left = true
			hub.depart(id)

func _init(seed_value: int = 7) -> void:
	_rng.seed = seed_value

func join(id: String) -> Endpoint:
	var endpoint := Endpoint.new()
	endpoint.hub = self
	endpoint.id = id
	if players.is_empty():
		host = id
	players.append(endpoint)
	return endpoint

func post(from: String, type: String, data: Dictionary, to: String) -> void:
	for player in players:
		if player.id == from or player.left:
			continue
		var wanted := to == SketchRelay.OTHERS or (to == SketchRelay.HOST and player.id == host) or to == player.id
		if not wanted:
			continue
		var key := from + ">" + player.id
		var due := _now + (_rng.randf_range(0.02, 0.12) if jitter else 0.0)
		due = maxf(due, float(_last_due.get(key, 0.0)))
		_last_due[key] = due
		_queue.append([due, player, from, type, JSON.parse_string(JSON.stringify(data))])

func tick(now: float) -> void:
	_now = now
	var due_now := _queue.filter(func(m): return m[0] <= now)
	_queue = _queue.filter(func(m): return m[0] > now)
	due_now.sort_custom(func(a, b): return a[0] < b[0])
	for m in due_now:
		var player: Endpoint = m[1]
		if player.alive and not player.left:
			var data: Dictionary = m[4]
			for key: String in data:
				if data[key] is float and data[key] == floorf(data[key]):
					data[key] = int(data[key]) # as the Bridge wrapper restores whole numbers
			player.message.emit(m[2], m[3], data)

## The browser tab vanished: no more messages either way, and the room is not told.
func cut(id: String) -> void:
	for player in players:
		if player.id == id:
			player.alive = false

func depart(id: String) -> void:
	for player in players:
		if player.id != id and player.alive and not player.left:
			player.player_left.emit(id)
	if id == host:
		host = ""
		for player in players:
			if player.alive and not player.left:
				host = player.id
				break
		for player in players:
			if player.alive and not player.left:
				player.host_changed.emit(host)
