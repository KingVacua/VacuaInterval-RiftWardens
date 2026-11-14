extends Node

signal player_joined(id)
signal player_left(id)

const PORT := 7777
const MAX_PLAYERS := 4

enum Transport { ENET, WEBSOCKET }

var transport := Transport.ENET
var player_roles := {}  # peer_id -> game class (vanguard, weaver, sentinel, cipher)

func _make_peer() -> MultiplayerPeer:
	match transport:
		Transport.WEBSOCKET:
			return WebSocketMultiplayerPeer.new()
		_:
			return ENetMultiplayerPeer.new()

func host() -> void:
	var peer := _make_peer()
	peer.create_server(PORT, MAX_PLAYERS)
	multiplayer.multiplayer_peer = peer
	multiplayer.peer_connected.connect(func(id): player_joined.emit(id))
	multiplayer.peer_disconnected.connect(func(id):
		player_roles.erase(id)
		player_left.emit(id))

func join(address: String) -> void:
	var peer := _make_peer()
	peer.create_client(address, PORT)
	multiplayer.multiplayer_peer = peer

@rpc("any_peer", "call_remote", "reliable")
func request_action(action: String, payload: Dictionary) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	var role: String = player_roles.get(sender, "")
	if not Roles.allowed(role, action):
		return
	# Server applies the action, then replicates the result to clients.
