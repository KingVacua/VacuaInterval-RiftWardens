extends Node

signal player_joined(id: int)
signal player_left(id: int)
signal action_verified(id: int, action: String, payload: Dictionary)

enum Transport { ENET, WEBSOCKET }

const PORT := 7777
const MAX_PLAYERS := 4
const ACTION_COOLDOWN_MS := 100
const MAX_ACTION_LENGTH := 32
const MAX_PAYLOAD_CHARS := 512

var transport := Transport.ENET

## peer_id -> role key from Roles.ABILITIES. Only the server writes this.
var player_roles: Dictionary = {}

## Roles handed out, in order, as peers connect. The server sets this before
## host(); a peer that joins after the queue is empty is disconnected.
var role_queue: Array[String] = []

var _last_action_ms: Dictionary = {}


func _make_peer() -> MultiplayerPeer:
	match transport:
		Transport.WEBSOCKET:
			return WebSocketMultiplayerPeer.new()
		_:
			return ENetMultiplayerPeer.new()


func host() -> Error:
	var peer := _make_peer()
	var err: Error = peer.create_server(PORT, MAX_PLAYERS)
	if err != OK:
		push_error("Unacceptable Online: create_server failed (%s)" % err)
		return err
	multiplayer.multiplayer_peer = peer
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	return OK


func join(address: String) -> Error:
	var peer := _make_peer()
	var err: Error = peer.create_client(address, PORT)
	if err != OK:
		push_error("Unacceptable Online: create_client failed (%s)" % err)
		return err
	multiplayer.multiplayer_peer = peer
	return OK


func _on_peer_connected(id: int) -> void:
	if not multiplayer.is_server():
		return
	var role := _next_role()
	if not assign_role(id, role):
		# Never keep a peer that can act on nothing. Close it and say so.
		push_warning("Unacceptable Online: no role for peer %s, disconnecting" % id)
		if multiplayer.multiplayer_peer is ENetMultiplayerPeer:
			multiplayer.multiplayer_peer.disconnect_peer(id, true)
		return
	player_joined.emit(id)


func _on_peer_disconnected(id: int) -> void:
	player_roles.erase(id)
	_last_action_ms.erase(id)
	player_left.emit(id)


func _next_role() -> String:
	if role_queue.is_empty():
		return ""
	return role_queue.pop_front()


## Server-side role assignment. Rejects unknown roles and non-server callers.
func assign_role(id: int, role: String) -> bool:
	if not multiplayer.is_server():
		return false
	if not Roles.has_role(role):
		return false
	player_roles[id] = role
	return true


func _rate_ok(id: int) -> bool:
	var now := Time.get_ticks_msec()
	var last := int(_last_action_ms.get(id, -ACTION_COOLDOWN_MS))
	if now - last < ACTION_COOLDOWN_MS:
		return false
	_last_action_ms[id] = now
	return true


## Prototype server gate. It checks who may act, how often, and how big the
## payload is. It does NOT resolve movement or combat yet; `action_verified`
## is the hook where the authoritative simulation goes.
@rpc("any_peer", "call_remote", "reliable")
func request_action(action: String, payload: Dictionary) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender == 0 or not player_roles.has(sender):
		return
	if not _rate_ok(sender):
		return
	if action.length() == 0 or action.length() > MAX_ACTION_LENGTH:
		return
	if not Roles.allowed(player_roles[sender], action):
		return
	if JSON.stringify(payload).length() > MAX_PAYLOAD_CHARS:
		return
	action_verified.emit(sender, action, payload)
