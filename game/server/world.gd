extends Node
## The headless world server. It holds one chapter and one party, and it is the
## only place a rule runs.
##
##   godot --headless --path game res://server/world.tscn --port=7777
##
## A player logs in with an email and a password, picks a character, and plays.
## A client sends a request with a sequence number and gets a view back. The
## server never reads a die from a message: it rolls its own.
##
## Every character is saved under one data folder, through game/server/store.gd.
## The folder is `--data=path`, and by default it is `server_data/` next to the
## game folder, never inside `game/`.

const WorldRules := preload("res://server/world_rules.gd")
const Store := preload("res://server/store.gd")
const Accounts := preload("res://server/accounts.gd")
## One tile a step, for every character on a path.
const STEP_SECONDS := 0.15

@export var port := 7777
@export var chapter_path := "res://chapters/chapter_01.json"
@export var listen := true
@export var max_players := WorldRules.MAX_PLAYERS
## Where the accounts and the characters live. Empty means the default folder.
@export var data_path := ""
## A test turns this off to run with no accounts and no files, as before.
@export var store_data := true

var rules: WorldRules
var store: Store
var accounts: Accounts
## name -> Callable, for a test that runs the server and its clients in one
## process. Empty in a real run, where the RPC below carries the view.
var links := {}
## peer -> Callable, the same for a login answer.
var login_links := {}
## peer -> {account, character}
var sessions := {}
var _peers := {}
var _step_time := 0.0

@onready var _net: Node = $Net


func _ready() -> void:
	port = _arg_int("--port=", port)
	chapter_path = _arg("--chapter=", chapter_path)
	data_path = _arg("--data=", data_path)
	if store_data:
		if data_path.is_empty():
			data_path = default_data_path()
		store = Store.new(data_path)
		accounts = Accounts.new(store)
	rules = WorldRules.new()
	rules.store = store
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
	if store != null:
		print("WORLD DATA " + data_path)
	if rules.map != null:
		print(
			"WORLD MAP " + rules.map_name + " " + str(rules.map.width) + "x" + str(rules.map.height)
		)


## Moves every character on a path one tile, then tells every client.
func _process(delta: float) -> void:
	if rules == null or not listen:
		return
	_step_time += delta
	if _step_time < STEP_SECONDS:
		return
	_step_time = 0.0
	if rules.step():
		_broadcast()


## The folder next to the game folder, so nothing is written inside `game/`.
func default_data_path() -> String:
	var game := ProjectSettings.globalize_path("res://").trim_suffix("/")
	return game.get_base_dir().path_join("server_data")


## One message from one peer. Account actions come first; everything else goes
## to the character that peer is playing.
func request(peer: int, message: Dictionary) -> Dictionary:
	if rules == null:
		return {}
	var action := String(message.get("action", ""))
	if action in ["login", "create_account", "create_character", "enter"]:
		return _account(peer, action, message.get("payload", {}))
	var name := String(_peers.get(peer, ""))
	if name.is_empty():
		return {}
	return receive(name, message)


## One message from one player, by name. Returns the answer, so a test can read
## it. This is the path a world with no accounts uses.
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


func _account(peer: int, action: String, payload: Dictionary) -> Dictionary:
	if accounts == null:
		return _reply(peer, {"ok": false, "line": "This server keeps no accounts."})
	if action == "enter":
		return _enter(peer, String(payload.get("character", "")))
	var email := String(payload.get("email", ""))
	var password := String(payload.get("password", ""))
	var answer := {"ok": false, "line": "Unknown action."}
	match action:
		"login":
			answer = accounts.login(email, password)
		"create_account":
			answer = accounts.create(email, password)
		"create_character":
			var account := String(sessions.get(peer, {}).get("account", ""))
			answer = accounts.create_character(account, String(payload.get("name", "")))
	if bool(answer.get("ok", false)) and action != "create_character":
		sessions[peer] = {"account": String(answer["id"]), "character": ""}
	return _reply(peer, _with_characters(peer, answer))


func _enter(peer: int, character_id: String) -> Dictionary:
	var account := String(sessions.get(peer, {}).get("account", ""))
	var doc := store.load_character(character_id)
	if doc.is_empty() or String(doc.get("account", "")) != account:
		return _reply(peer, {"ok": false, "line": "That character is not yours."})
	var view := rules.resume(doc, peer)
	if view.is_empty():
		return _reply(peer, {"ok": false, "line": "The party is full. Try again later."})
	sessions[peer]["character"] = character_id
	_peers[peer] = String(doc.get("name", ""))
	_broadcast()
	return _reply(peer, {"ok": true, "line": "", "view": view})


func _with_characters(peer: int, answer: Dictionary) -> Dictionary:
	var out := answer.duplicate()
	var account := String(sessions.get(peer, {}).get("account", ""))
	out["characters"] = accounts.characters(account) if not account.is_empty() else []
	return out


func _reply(peer: int, result: Dictionary) -> Dictionary:
	if login_links.has(peer):
		(login_links[peer] as Callable).call(result)
		return result
	if peer != 0 and multiplayer.has_multiplayer_peer():
		_net.receive_login.rpc_id(peer, result)
	return result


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
	if peer != 0 and multiplayer.has_multiplayer_peer():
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
	request(peer, {"action": action, "payload": payload, "seq": seq})


func _on_peer_disconnected(id: int) -> void:
	var name := String(_peers.get(id, ""))
	sessions.erase(id)
	if name.is_empty():
		return
	_peers.erase(id)
	rules.leave(name)
	_broadcast()


## The server stops: every character is written one last time.
func _exit_tree() -> void:
	if rules != null:
		rules.save_all()


## Reads `--name=value` after the scene path, and after `--` too.
func _arg(prefix: String, fallback: String) -> String:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(prefix):
			return arg.trim_prefix(prefix)
	for arg: String in OS.get_cmdline_args():
		if arg.begins_with(prefix):
			return arg.trim_prefix(prefix)
	return fallback


func _arg_int(prefix: String, fallback: int) -> int:
	var text := _arg(prefix, "")
	if text.is_empty():
		return fallback
	return int(text)
