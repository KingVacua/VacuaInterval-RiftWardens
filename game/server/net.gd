extends Node
## The one node both ends share. Its script is the same on the server and on the
## client, so the RPC checksum matches and a call reaches the right method.
##
## The server listens on `hello_received` and `message_received`. The client
## listens on `view_received` and `login_received`. Nothing here decides a rule.

signal hello_received(peer: int, name: String)
signal message_received(peer: int, action: String, payload: Dictionary, seq: int)
signal view_received(view: Dictionary)
signal login_received(result: Dictionary)

@rpc("any_peer", "call_remote", "reliable")
func hello(name: String) -> void:
	if not multiplayer.is_server():
		return
	hello_received.emit(multiplayer.get_remote_sender_id(), name)


@rpc("any_peer", "call_remote", "reliable")
func submit(action: String, payload: Dictionary, seq: int) -> void:
	if not multiplayer.is_server():
		return
	message_received.emit(multiplayer.get_remote_sender_id(), action, payload, seq)


@rpc("authority", "call_remote", "reliable")
func receive_view(view: Dictionary) -> void:
	view_received.emit(view)


## The answer to a login, a new account, a new character or a seat request.
@rpc("authority", "call_remote", "reliable")
func receive_login(result: Dictionary) -> void:
	login_received.emit(result)
