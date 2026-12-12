extends Node

signal changed
signal prepare_round
## Host only, just before the room goes to the airship: drop the island first so its despawns
## reach clients while their spawners still exist.
signal round_ending
## Host only: a seated player asked the airship workbench for an upgrade.
signal upgrade_requested(peer_id: int, upgrade_id: String)

## HUB (SS-M4) is appended so the values already sent over the wire keep their meaning.
enum State { OFFLINE, CONNECTING, WAITING, STARTING, PLAYING, HUB }

const ROOM_SIZE := 4
const RECOVERY_SECONDS := 3.8
const HEARTBEAT_SECONDS := 0.45

var state := State.OFFLINE
var seats: Dictionary = {}
## Read-only view of the host airship save (salvage, trophies, upgrades), refreshed on join and after
## every settlement.
var airship: Dictionary = {}
var local_airship: Dictionary = {}
var local_save_loading := false
var receipt_round := ""
var raid_receipt: Dictionary = {}
## Island variant chosen at the airship map table (SS-M4); every peer builds the same one.
var island := SketchIslands.DEFAULT
## peer id -> wardrobe trim id, validated by the host against the shared trophy shelf.
var trims: Dictionary = {}
## Seat -> chosen hero (0..3, SketchSettings.HEROES). Host-validated: two players never share a hero.
var heroes: Dictionary = {}
## SS-M5.2: the stage the room raids next (SketchStages.ROWS index); it also decides the island.
var stage := 0
## SS-F7c (owner #41): this solo raid is the practice cove (no monsters, no tide, nothing saved).
var practice := false
## SS-F8b (owner #11): a daily raid is running (solo); its result for the end card.
var daily := false
var daily_result: Dictionary = {}
var message := ""
## SS-F11a: the relay room's own id while in a web room, shown to share as-is (Gemini on #55).
var room_code := ""
var _authenticating: Dictionary = {}
## SS-16 (owner #16): a guest who drops mid-raid may take its seat back. Host: the token each guest
## sent (never replicated), the seats kept for this raid by token, and admissions that are rejoins.
const KEEP_SEAT_MSEC := 120000
var _tokens: Dictionary = {}
var _kept_seats: Dictionary = {}
var _rejoining: Dictionary = {}
## Guest: where to go back to after losing a raid ("" when there is nothing to rejoin).
var rejoin_endpoint := ""
var _rejoin_until := 0
var _loading: Dictionary = {}
var _deadline: int = 0
var _heartbeat_time: float = 0.0
var _scene_api: SceneMultiplayer

func _ready() -> void:
	set_process(Net.lobby_enabled)
	if not Net.lobby_enabled:
		return
	_scene_api = multiplayer as SceneMultiplayer
	Net.peer_joined.connect(_peer_joined)
	Net.peer_left.connect(_peer_left)
	Net.connected_ok.connect(_renew_deadline)
	Net.connection_failed.connect(_connection_failed)
	Net.host_disconnected.connect(_host_lost)

func _open_admission() -> void:
	_scene_api.auth_callback = _receive_admission
	# 2.8 s was enough to say OK; a returning guest builds the island before it completes (SS-16).
	_scene_api.auth_timeout = 8.0
	_scene_api.peer_authenticating.connect(_authorize_peer)
	_scene_api.peer_authentication_failed.connect(_authentication_failed)

func _close_admission() -> void:
	_scene_api.auth_callback = Callable()
	if _scene_api.peer_authenticating.is_connected(_authorize_peer):
		_scene_api.peer_authenticating.disconnect(_authorize_peer)
		_scene_api.peer_authentication_failed.disconnect(_authentication_failed)

func host(port: int) -> void:
	if state != State.OFFLINE:
		return
	if port < 1024 or port > 65535:
		_set_message("Could not host on that port.")
		return
	_open_admission()
	if not Net.start_host(port):
		_return_to_lobby("Could not host on that port.")
		return
	seats = {1: false}
	heroes = {1: SketchSettings.hero()}
	state = State.WAITING
	_set_message(SketchLang.t("Hosting on port %d.") % port)

## SS-F11a (owner #4, #5): host a web room. SketchOnline already put the relay in the room as its host.
func host_online(relay: SketchRelay) -> void:
	if state != State.OFFLINE:
		relay.leave()
		return
	_open_admission()
	Net.start_relay(relay, true)
	room_code = relay.room_id()
	seats = {1: false}
	heroes = {1: SketchSettings.hero()}
	state = State.WAITING
	_set_message("Share the room id with your friends.")

## SS-F11a: join a web room as a guest; the same admission as an IP join follows.
func join_online(relay: SketchRelay) -> void:
	if state != State.OFFLINE:
		relay.leave()
		return
	_open_admission()
	room_code = relay.room_id()
	_last_endpoint = "room:" + room_code # SS-16b: a lost web raid is rejoined by its room id
	state = State.CONNECTING
	_renew_deadline()
	_set_message("Connecting…")
	Net.start_relay(relay, false)

## SS-M5: play alone with three bots. Same room states, deck, save and settlement as online play.
func play_solo() -> void:
	if state != State.OFFLINE:
		return
	Net.start_solo()
	seats = {1: true}
	state = State.WAITING
	_set_message("Solo raid: three bots join you.")
	_publish_room()

static func parse_address(value: String) -> Dictionary:
	var endpoint := value.strip_edges()
	var split := endpoint.rfind(":")
	if split < 1:
		return {}
	var address := endpoint.left(split)
	if address.begins_with("[") and address.ends_with("]"):
		address = address.substr(1, address.length() - 2)
	elif address.contains(":"):
		return {}
	var port_text := endpoint.substr(split + 1)
	if not address.is_valid_ip_address() or not port_text.is_valid_int():
		return {}
	var port := port_text.to_int()
	if port < 1 or port > 65535:
		return {}
	return {"address": address, "port": port}

func join(endpoint: String) -> void:
	if state != State.OFFLINE:
		return
	var target := parse_address(endpoint)
	if target.is_empty():
		_set_message("Enter an IP and port, for example 127.0.0.1:24567.")
		return
	_open_admission()
	state = State.CONNECTING
	_renew_deadline()
	_set_message("Connecting…")
	_last_endpoint = endpoint.strip_edges()
	if not Net.start_client(target.address, target.port):
		_return_to_lobby("Could not connect to that address.")

var _last_endpoint := ""

## SS-16: the title offers this for two minutes after a raid was lost to the connection.
func can_rejoin() -> bool:
	return state == State.OFFLINE and not rejoin_endpoint.is_empty() and Time.get_ticks_msec() < _rejoin_until

func rejoin() -> void:
	if can_rejoin():
		var endpoint := rejoin_endpoint
		rejoin_endpoint = ""
		if endpoint.begins_with("room:"):
			SketchOnline.join(endpoint.trim_prefix("room:")) # SS-16b: the web room, by its id
		else:
			join(endpoint)

## SS-16b: a seat kept for a dropped player keeps the web room joinable by id (quick match may land a
## stranger meanwhile; the admission turns them away).
func _has_kept_seats() -> bool:
	for kept: Dictionary in _kept_seats.values():
		if Time.get_ticks_msec() < int(kept.get("until", 0)):
			return true
	return false

## A random 128-bit token kept on this device; only ever sent to a host in the admission exchange.
static func player_token() -> String:
	var token := str(SketchSettings.get_value("player_token", ""))
	if token.length() != 32:
		token = Crypto.new().generate_random_bytes(16).hex_encode()
		SketchSettings.set_value("player_token", token)
	return token

func leave() -> void:
	_return_to_lobby("Left the room.")

func _return_to_lobby(reason: String) -> void:
	# SS-16: a guest that lost a running raid (not one that left) may go back to it.
	var lost_raid := not Net.is_host and (state == State.PLAYING or state == State.STARTING) and reason != "Left the room."
	rejoin_endpoint = _last_endpoint if lost_raid else ""
	_rejoin_until = Time.get_ticks_msec() + KEEP_SEAT_MSEC
	_tokens.clear()
	_kept_seats.clear()
	_rejoining.clear()
	state = State.OFFLINE
	practice = false
	_end_daily()
	seats.clear()
	airship.clear()
	_clear_receipt()
	island = SketchIslands.DEFAULT
	stage = 0
	trims.clear()
	heroes.clear()
	_authenticating.clear()
	_loading.clear()
	_deadline = 0
	_close_admission()
	room_code = ""
	Net.close_session()
	_set_message(reason)

## SS-F11a: a line on the title while SketchOnline looks for a room (the title only).
func title_note(value: String) -> void:
	if state == State.OFFLINE:
		_set_message(value)

func _set_message(value: String) -> void:
	message = value
	changed.emit()

func _process(delta: float) -> void:
	if state == State.OFFLINE:
		return
	if Net.is_server_active():
		_heartbeat_time += delta
		if _heartbeat_time >= HEARTBEAT_SECONDS:
			_heartbeat_time = 0.0
			_heartbeat.rpc()
			if not room_code.is_empty():
				SketchOnline.keep_open((is_gathering() or _has_kept_seats()) and seats.size() + _authenticating.size() < ROOM_SIZE)
		if state == State.STARTING and Time.get_ticks_msec() >= _deadline:
			_return_to_lobby("Round start timed out.")
	elif Time.get_ticks_msec() >= _deadline:
		var reason := "Connection timed out." if state == State.CONNECTING else "Lost connection to the host."
		_return_to_lobby(reason)

func _renew_deadline() -> void:
	_deadline = Time.get_ticks_msec() + int(RECOVERY_SECONDS * 1000.0)

@rpc("authority", "unreliable_ordered")
func _heartbeat() -> void:
	if state != State.CONNECTING and state != State.OFFLINE:
		_renew_deadline()

## SS-16: the guest speaks first with its token; the host decides once it has it.
func _authorize_peer(id: int) -> void:
	if not Net.is_server_active():
		if id == 1 and state == State.CONNECTING:
			_scene_api.send_auth(1, ("HELLO " + player_token()).to_utf8_buffer())
		return

func _admit(id: int, token: String) -> void:
	var reply := "OK"
	var kept: Dictionary = _kept_seats.get(token, {})
	var returning := not kept.is_empty() and Time.get_ticks_msec() < int(kept.get("until", 0))
	if not is_gathering():
		# The first lobby and the airship take anyone; a running raid only its own dropped players.
		reply = "REJOIN %d %s" % [stage, island] if state == State.PLAYING and returning else "This round has already started."
	if reply != "This round has already started." and seats.size() + _authenticating.size() >= ROOM_SIZE:
		reply = "The room is full."
	_scene_api.send_auth(id, reply.to_utf8_buffer())
	if reply == "OK" or reply.begins_with("REJOIN"):
		_authenticating[id] = true
		_tokens[id] = token
		if reply.begins_with("REJOIN"):
			_rejoining[id] = kept
			_kept_seats.erase(token) # single use
		_scene_api.complete_auth(id)

func _receive_admission(id: int, data: PackedByteArray) -> void:
	var text := data.get_string_from_utf8()
	if Net.is_server_active():
		if text.begins_with("HELLO ") and not _authenticating.has(id) and text.length() <= 64:
			_admit(id, text.trim_prefix("HELLO "))
		return
	if id != 1 or state != State.CONNECTING:
		return
	if text == "OK":
		_scene_api.complete_auth(id)
	elif text.begins_with("REJOIN "):
		# Build the raid's island first: the host's spawners replicate to us the moment both sides
		# complete, so every node must already have its place.
		var parts := text.split(" ")
		if parts.size() >= 3:
			stage = clampi(int(parts[1]), 0, SketchStages.count() - 1)
			island = parts[2]
		_set_message("Rejoining the raid…")
		prepare_round.emit()
		_renew_deadline()
		_scene_api.complete_auth(id)
	else:
		_return_to_lobby.call_deferred(text)

func _authentication_failed(id: int) -> void:
	_authenticating.erase(id)
	if id == 1 and state == State.CONNECTING:
		_return_to_lobby.call_deferred("Room authentication timed out.")

func _connection_failed() -> void:
	if state == State.CONNECTING:
		_return_to_lobby.call_deferred(_relay_reason("Could not connect to that room."))

func _host_lost() -> void:
	if not Net.is_host and state != State.OFFLINE:
		_return_to_lobby.call_deferred(_relay_reason("The host disconnected."))

## SS-F11a: a relay room says why it ended (full, host gone); ENet rooms keep the old line.
func _relay_reason(fallback: String) -> String:
	var reason := Net.relay_end_reason()
	return reason if not reason.is_empty() else fallback

func _peer_joined(id: int) -> void:
	if Net.is_server_active() and _authenticating.erase(id):
		seats[id] = false
		# Every seat gets a real hero at once (Codex P2 on #29); the guest's saved choice replaces it
		# when that hero is free.
		heroes[id] = _free_hero()
		var kept: Dictionary = _rejoining.get(id, {})
		_rejoining.erase(id)
		if not kept.is_empty():
			# SS-16: the same seat: hero (unless someone took it meanwhile) and trim.
			var hero := int(kept.get("hero", -1))
			if hero >= 0 and not heroes.values().has(hero):
				heroes[id] = hero
			if not str(kept.get("trim", "")).is_empty():
				trims[id] = str(kept["trim"])
		_publish_room()
		if not airship.is_empty():
			publish_airship(airship, id)

func _peer_left(id: int) -> void:
	# SS-16: a guest lost during a raid keeps its seat for two minutes, by token.
	if Net.is_server_active() and seats.has(id) and (state == State.PLAYING or state == State.STARTING) and _tokens.has(id):
		_kept_seats[_tokens[id]] = {"hero": int(heroes.get(id, -1)), "trim": str(trims.get(id, "")),
			"until": Time.get_ticks_msec() + KEEP_SEAT_MSEC}
	_tokens.erase(id)
	_rejoining.erase(id)
	if Net.is_server_active() and seats.erase(id):
		trims.erase(id)
		heroes.erase(id)
		_loading.erase(id)
		_publish_room()
		_finish_start_if_loaded()

func is_gathering() -> bool:
	return state == State.WAITING or state == State.HUB

func set_ready(ready: bool) -> void:
	if not is_gathering():
		return
	if Net.is_server_active():
		_record_ready(1, ready)
	else:
		_request_ready.rpc_id(1, ready)

@rpc("any_peer", "reliable")
func _request_ready(ready: bool) -> void:
	if Net.is_server_active():
		_record_ready(multiplayer.get_remote_sender_id(), ready)

func _record_ready(id: int, ready: bool) -> void:
	if is_gathering() and seats.has(id):
		seats[id] = ready
		_publish_room()

func can_start() -> bool:
	return Net.is_server_active() and is_gathering() and _authenticating.is_empty() and not seats.values().has(false)

func start_round() -> void:
	if not can_start():
		return
	_loading = seats.duplicate()
	_loading.erase(1)
	state = State.STARTING
	_renew_deadline()
	_publish_room()
	_finish_start_if_loaded()

## Host: end the raid and bring every seat back to the airship. Each peer disposes its island
## scene when it sees HUB; the next raid starts through the usual ready/start.
func return_to_hub() -> void:
	if not Net.is_server_active() or state != State.PLAYING:
		return
	practice = false # the airship is the real game again
	_end_daily()
	_kept_seats.clear() # SS-16: kept seats belong to the raid that just ended
	round_ending.emit()
	for id in seats:
		seats[id] = false
	state = State.HUB
	_clear_receipt()
	# SS-M5.2: after clearing a stage the map table moves on to the next uncleared open stage.
	var best: Dictionary = airship.get("stages", {})
	if int(best.get(SketchStages.row(stage)["id"], 0)) > 0:
		stage = SketchStages.next_stage(best, airship.get("upgrades", []))
		island = SketchStages.row(stage)["island"]
	_publish_room()

## Ask the host to build a workbench upgrade. Only on the airship, between raids.
func request_upgrade(upgrade_id: String) -> void:
	if state == State.OFFLINE and not local_save_loading:
		upgrade_requested.emit(1, upgrade_id)
		return
	if state != State.HUB:
		return
	if Net.is_server_active():
		upgrade_requested.emit(1, upgrade_id)
	else:
		_ask_upgrade.rpc_id(1, upgrade_id)

@rpc("any_peer", "reliable")
func _ask_upgrade(upgrade_id: String) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if Net.is_server_active() and state == State.HUB and seats.has(sender):
		upgrade_requested.emit(sender, upgrade_id)

## Host: tell the player who asked whether the upgrade was built ("" means built).
func report_upgrade(peer_id: int, refusal: String) -> void:
	if peer_id == 1:
		_upgrade_reply(refusal)
	else:
		_upgrade_reply.rpc_id(peer_id, refusal)

@rpc("authority", "reliable")
func _upgrade_reply(refusal: String) -> void:
	_set_message(SketchLang.t("Upgrade built.") if refusal.is_empty() else SketchLang.t("Cannot build: %s") % refusal)

## Host: show a short notice to every peer (e.g. whether the loot was saved).
func announce(text: String) -> void:
	if not Net.is_server_active():
		return
	_set_message(text)
	_receive_notice.rpc(text)

@rpc("authority", "reliable")
func _receive_notice(text: String) -> void:
	_set_message(text)

## Host: share the airship snapshot with everyone (or one peer that just joined).
func publish_airship(view: Dictionary, peer: int = 0) -> void:
	if not Net.is_server_active():
		return
	airship = view.duplicate(true)
	if peer == 0:
		_receive_airship.rpc(airship)
	else:
		_receive_airship.rpc_id(peer, airship)
	changed.emit()

@rpc("authority", "reliable")
func _receive_airship(view: Dictionary) -> void:
	airship = view
	changed.emit()

## A committed settlement belongs to the raid ID, including when the same stage is replayed.
func publish_receipt(round_id: String, receipt: Dictionary) -> void:
	_receive_receipt(round_id, receipt)
	_receive_receipt.rpc(round_id, receipt)

@rpc("authority", "reliable")
func _receive_receipt(round_id: String, receipt: Dictionary) -> void:
	if state == State.PLAYING:
		receipt_round = round_id
		raid_receipt = receipt

func _clear_receipt() -> void:
	receipt_round = ""
	raid_receipt = {}

## Host: pick the next island at the map table. Only while gathering, and only unlocked variants.
func choose_island(id: String) -> bool:
	if not Net.is_server_active() or not is_gathering():
		return false
	if not SketchIslands.is_unlocked(id, airship.get("upgrades", [])):
		return false
	# SS-M5.2: an island is raided through its chapter's first stage.
	for i in SketchStages.count():
		if SketchStages.row(i)["island"] == id:
			_set_stage(i)
			return true
	island = id
	_publish_room()
	return true

## Wear an earned trim on the next raid ("" for none). Only while gathering.
## SS-M5.1: pick the adventurer you play (between raids or before the first one).
func choose_hero(hero: int) -> void:
	if not is_gathering():
		return
	if Net.is_server_active():
		_record_hero(1, hero)
	else:
		_ask_hero.rpc_id(1, hero)

@rpc("any_peer", "reliable")
func _ask_hero(hero: int) -> void:
	if Net.is_server_active():
		_record_hero(multiplayer.get_remote_sender_id(), hero)

func _record_hero(id: int, hero: int) -> void:
	if not is_gathering() or not seats.has(id) or hero < 0 or hero >= SketchSettings.HEROES.size():
		return
	for other: int in heroes:
		if other != id and int(heroes[other]) == hero:
			return # taken by a friend
	heroes[id] = hero
	_publish_room()

func _free_hero() -> int:
	var taken := heroes.values()
	for hero in SketchSettings.HEROES.size():
		if not taken.has(hero):
			return hero
	return 0

## SS-M5.1 title screen: one click from the title into the next stage with three bots (SS-M5.2: the host's
## own save decides which stage that is).
## SS-F7c: the practice cove from the title: Sunbreak Cove alone, to try every chalk shape.
func start_practice(hero: int) -> void:
	if state != State.OFFLINE or local_save_loading:
		return
	play_solo()
	if state != State.WAITING:
		return
	practice = true
	_record_hero(1, hero)
	_set_stage(0)
	_set_message("Practice cove: no tide, no monsters, nothing is saved.")
	start_round()

## SS-F8b: today's daily raid, solo, from the title (open whatever the campaign has unlocked).
func start_daily(hero: int) -> void:
	if state != State.OFFLINE or local_save_loading:
		return
	var today := SketchDaily.pick(SketchDaily.today())
	daily = true
	daily_result = {}
	SketchStages.daily_twist = str(today["twist"])
	start_solo_raid(hero, int(today["stage"]))
	if state == State.OFFLINE:
		_end_daily()

func _end_daily() -> void:
	daily = false
	daily_result = {}
	SketchStages.daily_twist = ""

func start_solo_raid(hero: int, next_stage: int = 0) -> void:
	if state != State.OFFLINE or local_save_loading:
		return
	play_solo()
	if state != State.WAITING:
		return
	_record_hero(1, hero)
	_set_stage(next_stage)
	start_round()

## Host: pick the next stage on the map table; refused when the stage is still locked for this airship.
func choose_stage(index: int) -> bool:
	if not Net.is_server_active() or not is_gathering():
		return false
	if not SketchStages.is_unlocked(index, airship.get("stages", {}), airship.get("upgrades", [])):
		return false
	_set_stage(index)
	return true

func _set_stage(index: int) -> void:
	stage = clampi(index, 0, SketchStages.count() - 1)
	island = SketchStages.row(stage)["island"]
	_publish_room()

func choose_trim(trim: String) -> void:
	if not is_gathering():
		return
	if Net.is_server_active():
		_record_trim(1, trim)
	else:
		_ask_trim.rpc_id(1, trim)

@rpc("any_peer", "reliable")
func _ask_trim(trim: String) -> void:
	if Net.is_server_active():
		_record_trim(multiplayer.get_remote_sender_id(), trim)

func _record_trim(id: int, trim: String) -> void:
	if not is_gathering() or not seats.has(id):
		return
	if not trim.is_empty() and not SketchWardrobe.is_unlocked(trim, airship.get("trophies", {})):
		return
	if trim.is_empty():
		trims.erase(id)
	else:
		trims[id] = trim
	_publish_room()

func _publish_room() -> void:
	_receive_room.rpc(seats, state, island, trims, heroes, stage)
	changed.emit()

@rpc("authority", "reliable")
func _receive_room(roster: Dictionary, room_state: State, room_island: String, room_trims: Dictionary, room_heroes: Dictionary, room_stage: int) -> void:
	if state == State.OFFLINE:
		return
	var previous := state
	seats = roster
	island = room_island
	trims = room_trims
	heroes = room_heroes
	stage = room_stage
	state = room_state
	if state != State.PLAYING:
		_clear_receipt()
	_renew_deadline()
	if state == State.WAITING:
		message = "Connected to the room."
	elif state == State.HUB:
		message = "Back on the airship."
	if previous == State.CONNECTING and is_gathering():
		_ask_hero.rpc_id(1, SketchSettings.hero()) # bring the adventurer chosen on the title (WAITING or HUB)
	if state == State.STARTING and previous != State.STARTING:
		prepare_round.emit()
		_round_loaded.rpc_id(1)
	changed.emit()

@rpc("any_peer", "reliable")
func _round_loaded() -> void:
	if Net.is_server_active() and state == State.STARTING:
		_loading.erase(multiplayer.get_remote_sender_id())
		_finish_start_if_loaded()

func _finish_start_if_loaded() -> void:
	if state == State.STARTING and _loading.is_empty():
		state = State.PLAYING
		prepare_round.emit()
		_publish_room()
