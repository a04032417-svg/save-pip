extends Node
## SS-F11a: one RPC each way for relay_test.gd.

var heard: Array = []

@rpc("any_peer", "reliable")
func shout(text: String) -> void:
	heard.append(text)
	if multiplayer.is_server():
		answer.rpc_id(multiplayer.get_remote_sender_id(), text + "!")

@rpc("authority", "reliable")
func answer(text: String) -> void:
	heard.append(text)
