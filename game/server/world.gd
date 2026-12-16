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
## A claim whose last-seen time is older than this is free again.
const LOCK_SECONDS := 60.0

@export var port := 7777
@export var chapter_path := "res://chapters/chapter_01.json"
@export var listen := true
@export var max_players := WorldRules.MAX_PLAYERS
## Where the accounts and the characters live. Empty means the default folder.
@export var data_path := ""
## A test turns this off to run with no accounts and no files, as before.
@export var store_data := true
## Tests set this to a fixed time in seconds. Negative uses the system clock.
var now_override := -1.0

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
	rules.now_time = clock_now()
	var moved := rules.step()
	var expired := rules.expire_challenges()
	if moved or expired:
		_broadcast()


## The folder next to the game folder, so nothing is written inside `game/`.
func default_data_path() -> String:
	var game := ProjectSettings.globalize_path("res://").trim_suffix("/")
	return game.get_base_dir().path_join("server_data")


## Seconds on the server clock. A test may fix it with `now_override`.
func clock_now() -> float:
	if now_override >= 0.0:
		return now_override
	return Time.get_unix_time_from_system()


## Checks the challenge clock now, as a test or a quiet server can do.
func expire_now() -> bool:
	if rules == null:
		return false
	rules.now_time = clock_now()
	var expired := rules.expire_challenges()
	if expired:
		_broadcast()
	return expired


## One message from one peer. Account actions come first; everything else goes
## to the character that peer is playing.
func request(peer: int, message: Dictionary) -> Dictionary:
	if rules == null:
		return {}
	if rules != null:
		rules.now_time = clock_now()
	var action := String(message.get("action", ""))
	if (
		action
		in [
			"login",
			"create_account",
			"create_character",
			"enter",
			"logout",
			"request_reset",
			"reset_password",
			"set_email",
		]
	):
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
	rules.now_time = clock_now()
	_touch_lock(name)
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


# gdlint: disable=max-returns
func _account(peer: int, action: String, payload: Dictionary) -> Dictionary:
	if accounts == null:
		return _reply(peer, {"ok": false, "line": "This server keeps no accounts."})
	if action == "logout":
		return _logout(peer)
	if action == "enter":
		return _enter(peer, String(payload.get("character", "")))
	if action == "request_reset":
		return _reply(
			peer,
			accounts.request_reset(
				String(payload.get("name", "")), String(payload.get("email", ""))
			)
		)
	if action == "reset_password":
		var reset := accounts.reset_password(
			String(payload.get("token", "")), String(payload.get("password", ""))
		)
		if bool(reset.get("ok", false)):
			_end_sessions_for_account(String(reset.get("account", "")))
		return _reply(peer, reset)
	if action == "set_email":
		var account_id := String(sessions.get(peer, {}).get("account", ""))
		var saved := (
			accounts
			. set_email(
				account_id,
				String(payload.get("character", "")),
				String(payload.get("email", "")),
			)
		)
		return _reply(peer, _with_characters(peer, saved))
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
			answer = accounts.create_character(
				account, String(payload.get("name", "")), String(payload.get("email", ""))
			)
	if bool(answer.get("ok", false)) and action in ["login", "create_account"]:
		if sessions.has(peer):
			_release_claim(peer)
		sessions[peer] = {
			"account": String(answer["id"]), "character": "", "session": _new_session_id()
		}
	return _reply(peer, _with_characters(peer, answer))


func _new_session_id() -> String:
	return "sess-" + Crypto.new().generate_random_bytes(8).hex_encode()


## Ends every live session of one account after a password reset, so every
## character of the account and every idle login lose their seat.
func _end_sessions_for_account(account_id: String) -> void:
	if account_id.is_empty():
		return
	for peer: int in sessions.keys():
		if String(sessions[peer].get("account", "")) == account_id:
			_release_claim(peer)
	_broadcast()


func _enter(peer: int, character_id: String) -> Dictionary:
	var account := String(sessions.get(peer, {}).get("account", ""))
	var doc := store.load_character(character_id)
	if doc.is_empty() or String(doc.get("account", "")) != account:
		return _reply(peer, {"ok": false, "line": "That character is not yours."})
	if not sessions.has(peer):
		return _reply(peer, {"ok": false, "line": "Log in first."})
	var session_id := String(sessions[peer].get("session", ""))
	if session_id.is_empty():
		session_id = _new_session_id()
		sessions[peer]["session"] = session_id
	var now := clock_now()
	var held_session := String(doc.get("session_id", ""))
	var held_seen := float(doc.get("last_seen", 0.0))
	if (
		not held_session.is_empty()
		and held_session != session_id
		and now - held_seen <= LOCK_SECONDS
	):
		return _reply(peer, {"ok": false, "line": "this character is already in play"})
	var view := rules.resume(doc, peer)
	if view.is_empty():
		return _reply(peer, {"ok": false, "line": "The party is full. Try again later."})
	var name := String(doc.get("name", ""))
	# A taken-over expired claim leaves the old peer without a seat.
	for other: int in _peers.keys():
		if other != peer and String(_peers[other]) == name:
			_peers.erase(other)
			if sessions.has(other):
				sessions[other]["character"] = ""
	sessions[peer]["character"] = character_id
	sessions[peer]["login_time"] = now
	sessions[peer]["last_seen"] = now
	_peers[peer] = name
	doc["session_id"] = session_id
	doc["login_time"] = now
	doc["last_seen"] = now
	store.save_character(doc)
	rules.save_all()
	_broadcast()
	return _reply(
		peer,
		{
			"ok": true,
			"line": "",
			"view": view,
			"lock": {"session_id": session_id, "login_time": now, "last_seen": now},
		}
	)


func _logout(peer: int) -> Dictionary:
	_release_claim(peer)
	_broadcast()
	return _reply(peer, {"ok": true, "line": ""})


## Frees the claim a peer holds, saves the character and drops the seat.
func _release_claim(peer: int) -> void:
	var session: Dictionary = sessions.get(peer, {})
	var session_id := String(session.get("session", ""))
	var character_id := String(session.get("character", ""))
	var name := String(_peers.get(peer, ""))
	if not character_id.is_empty() and store != null:
		var doc: Dictionary = store.load_character(character_id)
		if not doc.is_empty():
			var held := String(doc.get("session_id", ""))
			if held.is_empty() or session_id.is_empty() or held == session_id:
				doc["session_id"] = ""
				doc["login_time"] = 0
				doc["last_seen"] = 0
				store.save_character(doc)
	if not name.is_empty():
		_peers.erase(peer)
		if rules != null:
			rules.leave(name)
	sessions.erase(peer)


## Refreshes the last-seen time on every request a player makes.
func _touch_lock(name: String) -> void:
	if store == null or rules == null:
		return
	var character_id := String(rules.players.get(name, {}).get("character", ""))
	if character_id.is_empty():
		return
	var doc: Dictionary = store.load_character(character_id)
	if doc.is_empty() or String(doc.get("session_id", "")).is_empty():
		return
	doc["last_seen"] = clock_now()
	store.save_character(doc)


func _with_characters(peer: int, answer: Dictionary) -> Dictionary:
	var out := answer.duplicate()
	var account := String(sessions.get(peer, {}).get("account", ""))
	out["characters"] = accounts.characters(account) if not account.is_empty() else []
	return out


func _reply(peer: int, result: Dictionary) -> Dictionary:
	if login_links.has(peer):
		(login_links[peer] as Callable).call(result)
		return result
	if listen and peer != 0 and multiplayer.has_multiplayer_peer():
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
	if listen and peer != 0 and multiplayer.has_multiplayer_peer():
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
	var had_peer := _peers.has(id) or sessions.has(id)
	_release_claim(id)
	if had_peer:
		_broadcast()


## A clean stop drops every live claim, so a restart never locks a player out.
func _exit_tree() -> void:
	if store != null:
		for peer: int in sessions.keys():
			var session: Dictionary = sessions[peer]
			var character_id := String(session.get("character", ""))
			if character_id.is_empty():
				continue
			var doc: Dictionary = store.load_character(character_id)
			if doc.is_empty():
				continue
			var held := String(doc.get("session_id", ""))
			if held.is_empty() or held == String(session.get("session", "")):
				doc["session_id"] = ""
				doc["login_time"] = 0
				doc["last_seen"] = 0
				store.save_character(doc)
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
