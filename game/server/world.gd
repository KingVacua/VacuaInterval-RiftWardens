extends Node
## The headless world server. It holds one chapter and one party, and it is the
## only place a rule runs.
##
##   godot --headless --path game res://server/world.tscn --port=7777
##
## A client sends a request with a sequence number and gets a view back. The
## server never reads a die from a message: it rolls its own. A player who drops
## out keeps the character, so the same name comes back to the same character.
##
## The state is in memory only. There is no account, no password and no database.

const WorldRules := preload("res://server/world_rules.gd")

@export var port := 7777
@export var chapter_path := "res://chapters/chapter_01.json"
@export var listen := true
@export var max_players := WorldRules.MAX_PLAYERS

var rules: WorldRules
## name -> Callable, for a test that runs the server and its clients in one
## process. Empty in a real run, where the RPC below carries the view.
var links := {}
var _peers := {}

@onready var _net: Node = $Net


func _ready() -> void:
	port = _arg_int("--port=", port)
	chapter_path = _arg("--chapter=", chapter_path)
	rules = WorldRules.new()
	if not rules.start(chapter_path):
		push_error("world: the chapter cannot start: " + str(rules.errors))
		return
	_net.hello_received.connect(_on_hello)
	_net.message_received.connect(_on_message)
	if not listen:
		return
	var peer := ENetMultiplayerPeer.new()
	var err: Error = peer.create_server(port, max_players)
	if err != OK:
		push_error("world: cannot listen on port " + str(port))
		return
	multiplayer.multiplayer_peer = peer
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	print("WORLD READY " + str(port))


## One message from one player. Returns the answer, so a test can read it.
func receive(name: String, message: Dictionary) -> Dictionary:
	if rules == null:
		return {}
	var answer := rules.handle(
		name,
		String(message.get("action", "")),
		message.get("payload", {}),
		int(message.get("seq", 0))
	)
	if bool(answer.get("changed", false)):
		_broadcast()
	else:
		_send_to(name, answer.get("view", {}))
	return answer


func _broadcast() -> void:
	for name: String in rules.players:
		_send_to(name, rules.view(name))


func _send_to(name: String, view: Dictionary) -> void:
	if view.is_empty():
		return
	if links.has(name):
		(links[name] as Callable).call(view)
		return
	var peer := int(rules.players.get(name, {}).get("peer", 0))
	if peer != 0:
		_net.receive_view.rpc_id(peer, view)


func _on_hello(peer: int, name: String) -> void:
	if peer == 0:
		return
	var clean := name.strip_edges().substr(0, WorldRules.MAX_NAME)
	if clean.is_empty():
		return
	if rules.join(clean, peer).is_empty():
		return
	_peers[peer] = clean
	_broadcast()


func _on_message(peer: int, action: String, payload: Dictionary, seq: int) -> void:
	var name := String(_peers.get(peer, ""))
	if name.is_empty():
		return
	receive(name, {"action": action, "payload": payload, "seq": seq})


func _on_peer_disconnected(id: int) -> void:
	var name := String(_peers.get(id, ""))
	if name.is_empty():
		return
	_peers.erase(id)
	rules.leave(name)
	_broadcast()


func _arg(prefix: String, fallback: String) -> String:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(prefix):
			return arg.trim_prefix(prefix)
	return fallback


func _arg_int(prefix: String, fallback: int) -> int:
	var text := _arg(prefix, "")
	if text.is_empty():
		return fallback
	return int(text)
