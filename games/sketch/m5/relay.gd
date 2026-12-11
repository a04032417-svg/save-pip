class_name SketchRelay
extends RefCounted
## SS-F11a (owner #4, #5): the room service a SketchBridgePeer talks through.
## This class wraps the Playgama Bridge relay (Bridge.mp). The relay is a WebSocket service:
## its messages arrive reliably and in order, so the peer adds no resend layer (Gemini on #55).
## tests/fake_relay.gd stands in for it in headless tests, with the same small surface.

signal message(from: String, type: String, data: Dictionary)
signal player_left(id: String)
signal host_changed(id: String)
signal room_left

const HOST := "host"
const OTHERS := "others"

var _mp: Object
var _attached := false

func _init(mp: Object = null) -> void:
	_mp = mp
	if _mp == null:
		return
	_mp.message_received.connect(_on_message)
	_mp.player_left.connect(_on_player_left)
	_mp.host_changed.connect(_on_host_changed)
	_mp.room_left.connect(_on_room_left)
	_attached = true

func my_id() -> String:
	return str(_mp.player_id) if _mp != null and _mp.player_id != null else ""

func host_id() -> String:
	return str(_mp.host_id) if _mp != null and _mp.host_id != null else ""

func room_id() -> String:
	return str(_mp.room_id) if _mp != null and _mp.room_id != null else ""

## to: HOST, OTHERS or one player id. data: a flat Dictionary of strings and numbers.
func send(type: String, data: Dictionary, to: String) -> void:
	if _mp != null:
		_mp.send(type, data, {"to": to})

## Leaves the room and stops listening. Safe to call more than once.
func leave() -> void:
	if not _attached:
		return
	_attached = false
	_mp.message_received.disconnect(_on_message)
	_mp.player_left.disconnect(_on_player_left)
	_mp.host_changed.disconnect(_on_host_changed)
	_mp.room_left.disconnect(_on_room_left)
	if _mp.is_in_room:
		_mp.leave_room()

func _on_message(value: Variant) -> void:
	if typeof(value) != TYPE_DICTIONARY:
		return
	var data: Variant = value.get("data", {})
	message.emit(str(value.get("from", "")), str(value.get("type", "")), data if data is Dictionary else {})

func _on_player_left(player: Variant) -> void:
	if player is Dictionary:
		player_left.emit(str(player.get("id", "")))

func _on_host_changed(player: Variant) -> void:
	host_changed.emit(str(player.get("id", "")) if player is Dictionary else "")

func _on_room_left(_reason: Variant = null) -> void:
	room_left.emit()
