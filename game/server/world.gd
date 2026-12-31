extends Node
# gdlint: disable=max-file-lines
## The headless world server. It holds one chapter and one party, and it is the
## only place a rule runs.
##
##   godot --headless --path game res://server/world.tscn --port=7777
##
## A player logs in with an email and a password, picks a character, and plays.
## A client sends a request with a sequence number and gets a view back. The
## server never reads a die from a message: it rolls its own.
##
## The transport is WebSocket. A plain `ws://` run is for a local network. Add
## `--tls-cert=` and `--tls-key=` (or RIFT_TLS_CERT and RIFT_TLS_KEY) to serve
## `wss://`, so passwords and reset tokens are encrypted on the wire.
##
## Every character is saved under one data folder, through game/server/store.gd.
## The folder is `--data=path`, and by default it is `server_data/` next to the
## game folder, never inside `game/`.

const WorldRules := preload("res://server/world_rules.gd")
const Store := preload("res://server/store.gd")
const Accounts := preload("res://server/accounts.gd")
const Mail := preload("res://server/mail.gd")
const Limits := preload("res://server/limits.gd")
const NetScript := preload("res://server/net.gd")
const WorldTrade := preload("res://server/world_trade.gd")
## One tile a step, for every character on a path.
const STEP_SECONDS := 0.15
## A claim whose last-seen time is older than this is free again.
const LOCK_SECONDS := 60.0
## A touched last-seen time is written to the character file at most this often.
const SEEN_SAVE_SECONDS := 15.0
## A session that sends nothing for this long is ended.
const SESSION_IDLE_SECONDS := 3600.0
## Account actions that check a password or a token allow this many tries in
## ACCOUNT_WINDOW seconds from one connection, and a login also from one email.
const ACCOUNT_TRIES := 10
const ACCOUNT_WINDOW := 60.0
const THROTTLE_LINE := "Too many tries. Wait a minute and try again."
const SESSION_ENDED_LINE := "Your session ended. Log in again."
const TAKEOVER_LINE := "Your character is now in play elsewhere. Log in again."
## Commands one connection may send in one window before extras are dropped.
const COMMAND_RATE_LIMIT := 20
const COMMAND_RATE_WINDOW := 1.0
## More commands than this in one window is a flood; the connection is closed.
const COMMAND_FLOOD_LIMIT := 200
## The most bytes one command may hold.
const COMMAND_MAX_BYTES := 4096
## The deepest nesting one command may hold before it is refused as bad shape.
const COMMAND_MAX_DEPTH := 32
## The default cap on open connections. Set it with `--max-connections=`.
const MAX_CONNECTIONS := 64
const RATE_LIMIT_LINE := "Too many commands. Slow down."
const FLOOD_CLOSE_LINE := "Too many commands. Connection closed."
const CONNECTION_CAP_LINE := "The server is full. Try again later."
const EMPTY_COMMAND_LINE := "that command is empty"
const BAD_COMMAND_LINE := "that command is not valid"
const LONG_COMMAND_LINE := "that command is too large"
## Plain event line when a live connection closes without a seated player.
const CONNECTION_CLOSED_LINE := "connection closed"
## Actions that stay on the current page, so the client keeps its place and
## shows the line in the status text.
const STAY_ACTIONS := [
	"change_password",
	"rename_character",
	"delete_character",
	"change_account_email",
	"confirm_email_change",
]
## Actions that ask the server the client talks to for an account action.
const ACCOUNT_ACTIONS := [
	"login",
	"create_account",
	"create_character",
	"enter",
	"logout",
	"request_reset",
	"reset_password",
	"set_email",
	"change_password",
	"rename_character",
	"delete_character",
	"delete_account",
	"change_account_email",
	"confirm_email_change",
]
## The bucket of each action that has a try limit.
const LIMITED := {
	"login": "login",
	"create_account": "create",
	"request_reset": "reset",
	"reset_password": "reset",
	"change_password": "password",
	"delete_account": "password",
	"change_account_email": "password",
	"confirm_email_change": "email",
}

@export var port := 7777
@export var chapter_path := "res://chapters/chapter_01.json"
@export var listen := true
@export var max_players := WorldRules.MAX_PLAYERS
@export var max_connections := MAX_CONNECTIONS
## Where the accounts and the characters live. Empty means the default folder.
@export var data_path := ""
## A test turns this off to run with no accounts and no files, as before.
@export var store_data := true
## A new account needs this code when it is not empty. It is never printed.
var invite := ""
## Tests set this to a fixed time in seconds. Negative uses the system clock.
var now_override := -1.0

var rules: WorldRules
var store: Store
var accounts: Accounts
## The try counters. Null when the server keeps no accounts.
var limits: Limits
## The mail sender. Null when the server keeps no accounts.
var mail: Mail
## When true, password hashing runs on a worker thread so the main loop keeps
## serving other players. A listening server turns it on; a test leaves it off
## unless it checks the off-loop path on purpose.
var offload_hashing := false
## name -> Callable, for a test that runs the server and its clients in one
## process. Empty in a real run, where the RPC below carries the view.
var links := {}
## peer -> Callable, the same for a login answer.
var login_links := {}
## peer -> Callable, the same for the handshake world state.
var handshake_links := {}
## peer -> {account, character}
var sessions := {}
## peer -> network address. A test sets this to stand in for a real connection.
var peer_addresses := {}
## Plain event lines for this run, shared with store.events when a store is open.
var events: Array = []
## One plain line for every refused message or account request, with one
## lowercase reason word the checks can assert on. Kept separate from the
## event lines so existing event counts stay unchanged.
var refusals: Array = []
## Peers closed by a flood or a connection cap, kept for tests.
var closed_peers: Array = []
## peer -> Callable that closes a test connection; empty in a real run.
var peer_close_links := {}
var _peers := {}
var _connections := {}
var _command_times := {}
var _rate_notice_at := {}
var _flood_notice_at := {}
var _step_time := 0.0
## character id -> last-seen time not yet written to the character file.
var _seen := {}
var _seen_save_time := 0.0
## Hashing jobs waiting for the one worker thread, and the one running now.
var _jobs: Array = []
var _job_thread: Thread
var _job: Dictionary = {}
var _job_peer := 0
var _job_action := ""
## Peers that sent a valid version hello on this connection.
var _hello_peers := {}
## peer -> last time the connection sent traffic, for the idle timeout.
var _peer_last_seen := {}
## Peers whose running hash job must be ignored when it finishes.
var _gone_peers := {}

@onready var _net: Node = $Net


func _ready() -> void:
	port = _arg_int("--port=", port)
	max_connections = maxi(1, _arg_int("--max-connections=", max_connections))
	chapter_path = _arg("--chapter=", chapter_path)
	data_path = _arg("--data=", data_path)
	invite = _arg("--invite=", OS.get_environment("RIFT_INVITE"))
	offload_hashing = listen
	var backup_path := ""
	if store_data:
		if data_path.is_empty():
			data_path = default_data_path()
		store = Store.new(data_path)
		events = store.events
		if not store.acquire_lock():
			push_error("world: the data folder is in use")
			store = null
			return
		backup_path = store.backup()
		accounts = Accounts.new(store)
		limits = Limits.new(store, ACCOUNT_WINDOW, ACCOUNT_TRIES)
		accounts.invite = invite
	rules = WorldRules.new()
	rules.store = store
	if not rules.start(chapter_path):
		push_error("world: the chapter cannot start: " + str(rules.errors))
		return
	rules.owner_name = _arg("--owner=", OS.get_environment("RIFT_OWNER")).strip_edges()
	_net.hello_received.connect(_on_hello)
	_net.message_received.connect(_on_message)
	_setup_mail()
	if accounts != null and not invite.is_empty():
		print("WORLD INVITE on")
	if not listen:
		return
	var peer := WebSocketMultiplayerPeer.new()
	peer.inbound_buffer_size = NetScript.MAX_FRAME_BYTES
	peer.max_queued_packets = NetScript.MAX_QUEUED_PACKETS
	peer.handshake_timeout = NetScript.HANDSHAKE_TIMEOUT_SECONDS
	var tls: TLSOptions = null
	var cert_path := _arg("--tls-cert=", OS.get_environment("RIFT_TLS_CERT"))
	var key_path := _arg("--tls-key=", OS.get_environment("RIFT_TLS_KEY"))
	if not cert_path.is_empty() or not key_path.is_empty():
		tls = _make_tls(cert_path, key_path)
		if tls == null:
			return
		print("WORLD TLS on")
	var err: Error = peer.create_server(port, "*", tls)
	if err != OK:
		push_error("world: cannot listen on port " + str(port))
		return
	multiplayer.multiplayer_peer = peer
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	print("WORLD READY " + str(port))
	if store != null:
		print("WORLD DATA " + data_path)
		if not backup_path.is_empty():
			print("WORLD BACKUP " + backup_path)
	if rules.map != null:
		print(
			"WORLD MAP " + rules.map_name + " " + str(rules.map.width) + "x" + str(rules.map.height)
		)


## Reads the mail sender settings. The key is never printed.
func _setup_mail() -> void:
	if accounts == null:
		return
	mail = Mail.new()
	var url := _arg("--mail-url=", OS.get_environment("RIFT_MAIL_URL"))
	mail.url = url if not url.is_empty() else Mail.DEFAULT_URL
	mail.key = _arg("--mail-key=", OS.get_environment("RIFT_MAIL_KEY"))
	mail.from = _arg("--mail-from=", OS.get_environment("RIFT_MAIL_FROM"))
	add_child(mail)
	if mail.ready_to_send():
		accounts.mail_sender = mail.send
		print("WORLD MAIL on")


## Builds the server TLS options from a certificate and a key file. Both are
## needed. A missing or broken file stops the server instead of falling back to
## an unencrypted listen.
func _make_tls(cert_path: String, key_path: String) -> TLSOptions:
	if cert_path.is_empty() or key_path.is_empty():
		push_error("world: TLS needs both --tls-cert= and --tls-key=")
		return null
	var cert := X509Certificate.new()
	if cert.load(cert_path) != OK:
		push_error("world: the TLS certificate cannot be loaded")
		return null
	var key := CryptoKey.new()
	if key.load(key_path) != OK:
		push_error("world: the TLS key cannot be loaded")
		return null
	return TLSOptions.server(key, cert)


## Moves every character on a path one tile, then tells every client.
func _process(delta: float) -> void:
	var now := clock_now()
	_finish_hash_job()
	if limits != null:
		limits.flush(now)
	_flush_last_seen(now)
	_expire_idle_sessions(now)
	if listen and rules != null:
		advance_world(delta)
		advance_fights(delta)
	if rules == null or not listen:
		return
	_step_time += delta
	if _step_time < STEP_SECONDS:
		return
	_step_time = 0.0
	rules.now_time = clock_now()
	var moved := rules.step()
	var expired := rules.expire_challenges()
	var trade_expired := rules.expire_trades()
	if moved or expired:
		_broadcast()
	_flush_trade_deliver(trade_expired)
	_flush_trade_pending()


## The folder next to the game folder, so nothing is written inside `game/`.
func default_data_path() -> String:
	var game := ProjectSettings.globalize_path("res://").trim_suffix("/")
	return game.get_base_dir().path_join("server_data")


## Seconds on the server clock. A test may fix it with `now_override`.
func clock_now() -> float:
	if now_override >= 0.0:
		return now_override
	return Time.get_unix_time_from_system()


## Moves the world clock, town life, townspeople and board by real seconds and
## sends the new state to every player when something changed. A test calls
## this directly. When the board clear hour empties the board, the board goes
## out once with that state and not on later ticks.
func advance_world(delta: float) -> bool:
	if rules == null or rules.env == null:
		return false
	var changed: bool = rules.advance_world(delta)
	_flush_event_announcements()
	if rules.take_board_cleared():
		_broadcast_board()
	elif changed:
		_broadcast()
	return changed


## Advances every live fight on the server's fixed tick and sends the same tick
## and shown percents to every player in the fight.
func advance_fights(delta: float) -> bool:
	if rules == null:
		return false
	var changed: bool = rules.advance_fights(delta)
	if rules.take_fight_tick_recorded():
		rules.save_all()
	if changed:
		_broadcast()
	return changed


## Sends event schedule and start lines through the existing say/chat path to
## every online player.
func _flush_event_announcements() -> void:
	if rules == null:
		return
	var announcements: Array = rules.take_event_announcements()
	if announcements.is_empty():
		return
	for name: String in rules.players:
		if bool(rules.players[name].get("online", false)):
			_send_to(name, _view_with(name, {"events": announcements.duplicate(true)}))


## Checks the challenge clock now, as a test or a quiet server can do.
func expire_now() -> bool:
	if rules == null:
		return false
	rules.now_time = clock_now()
	var expired := rules.expire_challenges()
	var trade_expired := rules.expire_trades()
	if expired:
		_broadcast()
	_flush_trade_deliver(trade_expired)
	_flush_trade_pending()
	return expired or not trade_expired.is_empty()


## One message from one peer. Account actions come first; everything else goes
## to the character that peer is playing. Bad shape, size, rate or a flood is
## refused here before any rule runs.
# gdlint: disable=max-returns
func request(peer: int, message) -> Dictionary:
	if rules == null:
		return {}
	if closed_peers.has(peer):
		return {"view": {}, "changed": false, "ignored": FLOOD_CLOSE_LINE}
	_touch_peer(peer)
	var rate_line := _rate_guard(peer, "peer:" + str(peer), "")
	if not rate_line.is_empty():
		return {"view": {}, "changed": false, "ignored": rate_line}
	var problem := _message_problem(message)
	if not problem.is_empty():
		return _refuse_peer(peer, problem)
	var msg: Dictionary = message
	_gone_peers.erase(peer)
	rules.now_time = clock_now()
	if sessions.has(peer):
		sessions[peer]["last_seen"] = rules.now_time
	var action := String(msg.get("action", ""))
	if action == "ping":
		_touch_lock(_name_of_peer(peer))
		return {"ok": true}
	if action in ACCOUNT_ACTIONS:
		return _account(peer, action, msg.get("payload", {}))
	var name := _name_of_peer(peer)
	if name.is_empty() or not rules.players.has(name):
		return _refuse_peer(peer, "unknown command")
	return _receive_checked(name, msg)


## One message from one player, by name. Returns the answer, so a test can read
## it. This is the path a world with no accounts uses.
func receive(name: String, message) -> Dictionary:
	if rules == null:
		return {}
	var rate_line := _rate_guard(0, "name:" + name, name)
	if not rate_line.is_empty():
		return {"view": {}, "changed": false, "ignored": rate_line}
	var problem := _message_problem(message)
	if not problem.is_empty():
		return _refuse_name(name, problem)
	var msg: Dictionary = message
	return _receive_checked(name, msg)


func _receive_checked(name: String, message: Dictionary) -> Dictionary:
	rules.now_time = clock_now()
	_touch_lock(name)
	var answer := rules.handle(
		name,
		String(message.get("action", "")),
		message.get("payload", {}),
		int(message.get("seq", 0))
	)
	var trade_log := String(answer.get("trade_log", ""))
	if not trade_log.is_empty():
		_note_event(trade_log)
	elif String(answer.get("view", {}).get("trade_line", "")) == WorldTrade.COMPLETE_LINE:
		_note_event("trade completed")
	var event_log: Variant = answer.get("event_log", [])
	if typeof(event_log) == TYPE_ARRAY:
		for raw_line: Variant in event_log:
			_note_event(String(raw_line))
	var ignored := String(answer.get("ignored", ""))
	if not ignored.is_empty() and ignored != "repeat" and ignored != "stale":
		_note_refusal(String(message.get("action", "")), ignored)
		_note_event("line refused")
	var deliver: Variant = answer.get("deliver", {})
	if typeof(deliver) == TYPE_DICTIONARY and not (deliver as Dictionary).is_empty():
		var sent: Array = []
		for target: Variant in deliver:
			var who := String(target)
			if rules.players.has(who):
				_send_to(who, _view_with(who, deliver[target]))
				sent.append(who)
		if bool(answer.get("changed", false)):
			_broadcast_except(sent)
		_flush_trade_pending()
		return answer
	if bool(answer.get("changed", false)):
		_broadcast()
	else:
		var out: Dictionary = answer.get("view", {})
		var refused := String(answer.get("ignored", ""))
		if not refused.is_empty() and not out.is_empty():
			out = out.duplicate()
			out["refused"] = refused
		_send_to(name, out)
	_flush_trade_pending()
	return answer


# gdlint: disable=max-returns


func _account(peer: int, action: String, payload: Dictionary) -> Dictionary:
	if accounts == null:
		return _reply(peer, _stay(action, {"ok": false, "line": "This server keeps no accounts."}))
	if action == "logout":
		return _logout(peer)
	if action == "enter":
		return _enter(peer, String(payload.get("character", "")))
	var blocked := _throttled(peer, action, payload)
	if not blocked.is_empty():
		return _reply(peer, blocked)
	if action in Accounts.HASH_ACTIONS:
		var job := accounts.prepare_job(action, _job_args(peer, action, payload))
		if job.has("answer"):
			return _account_finished(peer, action, job)
		if offload_hashing:
			_jobs.append({"peer": peer, "action": action, "job": job})
			_start_next_job()
			return {}
		accounts.run_job(job)
		return _account_finished(peer, action, job)
	if action == "request_reset":
		return _reply(
			peer,
			accounts.request_reset(
				String(payload.get("name", "")), String(payload.get("email", ""))
			)
		)
	if action == "confirm_email_change":
		var confirmed := accounts.confirm_email_change(
			String(sessions.get(peer, {}).get("account", "")), String(payload.get("token", ""))
		)
		return _reply(peer, _with_characters(peer, _stay(action, confirmed)))
	var account_id := String(sessions.get(peer, {}).get("account", ""))
	if action == "set_email":
		var saved := (
			accounts
			. set_email(
				account_id,
				String(payload.get("character", "")),
				String(payload.get("email", "")),
			)
		)
		return _reply(peer, _with_characters(peer, saved))
	if action == "rename_character":
		var renamed := _rename_character(
			account_id, String(payload.get("character", "")), String(payload.get("name", ""))
		)
		return _reply(peer, _with_characters(peer, _stay(action, renamed)))
	if action == "delete_character":
		var removed_character := _delete_character(account_id, String(payload.get("character", "")))
		return _reply(peer, _with_characters(peer, _stay(action, removed_character)))
	if action == "create_character":
		var made := accounts.create_character(
			account_id, String(payload.get("name", "")), String(payload.get("email", ""))
		)
		return _reply(peer, _with_characters(peer, made))
	return _reply(peer, _with_characters(peer, {"ok": false, "line": "Unknown action."}))


## The arguments one hashing action needs, from the message and the session.
func _job_args(peer: int, action: String, payload: Dictionary) -> Dictionary:
	var account_id := String(sessions.get(peer, {}).get("account", ""))
	match action:
		"login":
			return {
				"email": String(payload.get("email", "")),
				"password": String(payload.get("password", "")),
			}
		"create_account":
			return {
				"email": String(payload.get("email", "")),
				"password": String(payload.get("password", "")),
				"code": String(payload.get("invite", "")),
			}
		"reset_password":
			return {
				"token": String(payload.get("token", "")),
				"password": String(payload.get("password", "")),
			}
		"change_password":
			return {
				"account_id": account_id,
				"current": String(payload.get("current", "")),
				"password": String(payload.get("password", "")),
			}
		"change_account_email":
			return {
				"account_id": account_id,
				"password": String(payload.get("password", "")),
				"email": String(payload.get("email", "")),
			}
		"delete_account":
			return {"account_id": account_id, "password": String(payload.get("password", ""))}
	return {}


## Applies a finished account job on the main thread: session changes, notices
## and the reply. Shared by the sync path and the worker-thread path.
# gdlint: disable=max-returns
func _account_finished(peer: int, action: String, job: Dictionary) -> Dictionary:
	var answer := accounts.finish_job(job)
	var account_id := String(sessions.get(peer, {}).get("account", ""))
	if action in ["login", "create_account"]:
		if bool(answer.get("ok", false)):
			if sessions.has(peer):
				_release_claim(peer)
			sessions[peer] = {
				"account": String(answer["id"]),
				"character": "",
				"session": _new_session_id(),
				"last_seen": clock_now(),
			}
		return _reply(peer, _with_characters(peer, answer))
	if action == "reset_password":
		if bool(answer.get("ok", false)):
			_end_sessions_for_account(String(answer.get("account", "")), peer)
		return _reply(peer, answer)
	if action == "change_password":
		if bool(answer.get("ok", false)):
			_end_other_sessions(account_id, peer)
		return _reply(peer, _with_characters(peer, _stay(action, answer)))
	if action == "change_account_email":
		return _reply(peer, _with_characters(peer, _stay(action, answer)))
	if action == "delete_account":
		if not bool(answer.get("ok", false)):
			return _reply(peer, answer)
		_end_sessions_for_account(account_id, peer)
		var removed := accounts.delete_account_data(account_id)
		if bool(removed.get("ok", false)):
			removed["deleted"] = true
		return _reply(peer, removed)
	return _reply(peer, answer)


## Starts the next queued hashing job on the one worker thread.
func _start_next_job() -> void:
	if _job_thread != null or _jobs.is_empty():
		return
	var next: Dictionary = _jobs.pop_front()
	_job_peer = int(next.get("peer", 0))
	_job_action = String(next.get("action", ""))
	_job = next.get("job", {})
	_job_thread = Thread.new()
	_job_thread.start(accounts.run_job.bind(_job))


## Collects a finished hashing job on the main thread and sends its reply. The
## main loop is never blocked while the worker runs the PBKDF2 rounds.
func _finish_hash_job() -> void:
	if _job_thread == null or _job_thread.is_alive():
		return
	_job_thread.wait_to_finish()
	_job_thread = null
	var peer := _job_peer
	var action := _job_action
	var job := _job
	_job = {}
	_job_peer = 0
	_job_action = ""
	if _gone_peers.has(peer):
		_gone_peers.erase(peer)
	else:
		_account_finished(peer, action, job)
	_start_next_job()


## Adds `stay` so the client keeps its page and shows the line in place.
func _stay(action: String, answer: Dictionary) -> Dictionary:
	if action in STAY_ACTIONS:
		var out := answer.duplicate()
		out["stay"] = true
		return out
	return answer


## True when the peer has spent its tries for this action in the window. A try
## counts the connection, the network address and the account, so a new
## connection or a restart does not reset the count for one account.
func _throttled(peer: int, action: String, payload: Dictionary) -> Dictionary:
	if not LIMITED.has(action) or limits == null:
		return {}
	var bucket := String(LIMITED[action])
	var now := clock_now()
	var keys: Array = ["peer:" + str(peer) + ":" + bucket]
	var address := _address_of(peer)
	if not address.is_empty():
		keys.append(limits.key("addr", address, bucket))
	var identity := _identity(action, peer, payload)
	if not identity.is_empty():
		keys.append(limits.key(String(identity[0]), String(identity[1]), bucket))
	if not limits.allowed(keys, now):
		var out := {"ok": false, "line": THROTTLE_LINE}
		if action in ["request_reset", "reset_password"]:
			out["reset"] = true
		if action in STAY_ACTIONS:
			out["stay"] = true
		return out
	limits.record(keys, now)
	limits.flush(now)
	return {}


## The account a limited action is about, as [kind, value]. Empty when the
## action has no account yet, as a reset token does not.
func _identity(action: String, peer: int, payload: Dictionary) -> Array:
	if action in ["login", "create_account"]:
		return ["email", String(payload.get("email", "")).strip_edges().to_lower()]
	if action == "request_reset":
		return ["name", String(payload.get("name", "")).strip_edges().to_lower()]
	if (
		action
		in [
			"create_character",
			"change_password",
			"delete_account",
			"change_account_email",
			"confirm_email_change",
		]
	):
		return ["account", String(sessions.get(peer, {}).get("account", ""))]
	return []


## The network address of one peer. A test sets `peer_addresses` to stand in for
## a real connection. Empty when the address is not known.
func _address_of(peer: int) -> String:
	if peer_addresses.has(peer):
		return String(peer_addresses[peer])
	if not listen or not multiplayer.has_multiplayer_peer():
		return ""
	var mp := multiplayer.multiplayer_peer
	if mp is WebSocketMultiplayerPeer:
		var ws := (mp as WebSocketMultiplayerPeer).get_peer(peer)
		if ws != null:
			return ws.get_connected_host()
	return ""


func _new_session_id() -> String:
	return "sess-" + Crypto.new().generate_random_bytes(8).hex_encode()


## Ends every live session of one account after a password reset or an account
## delete, so every character of the account and every idle login lose their
## seat. Every ended peer gets a line that says so, except `notice_skip` (the
## peer that asked for the reset or the delete and gets its own reply).
func _end_sessions_for_account(account_id: String, notice_skip := 0) -> void:
	if account_id.is_empty():
		return
	var ended: Array = []
	for peer: int in sessions.keys():
		if String(sessions[peer].get("account", "")) == account_id:
			ended.append(peer)
	for peer: int in ended:
		_release_claim(peer)
		if peer != notice_skip:
			_reply(peer, {"ok": false, "ended": true, "line": SESSION_ENDED_LINE})
	_broadcast()


## Ends every live session of one account except `keep_peer`, and tells each
## ended peer why. The peer that stays keeps its character in play.
func _end_other_sessions(account_id: String, keep_peer: int) -> void:
	if account_id.is_empty():
		return
	var ended: Array = []
	for peer: int in sessions.keys():
		if peer != keep_peer and String(sessions[peer].get("account", "")) == account_id:
			ended.append(peer)
	for peer: int in ended:
		_release_claim(peer)
		_reply(peer, {"ok": false, "ended": true, "line": SESSION_ENDED_LINE})
	_broadcast()


func _enter(peer: int, character_id: String) -> Dictionary:
	var account := String(sessions.get(peer, {}).get("account", ""))
	var doc := store.load_character(character_id)
	if doc.is_empty():
		if store != null and not store.last_refusal.is_empty():
			return _reply(
				peer,
				{"ok": false, "line": "The character save was refused: " + store.last_refusal}
			)
		return _reply(peer, {"ok": false, "line": "That character is not yours."})
	if String(doc.get("account", "")) != account:
		return _reply(peer, {"ok": false, "line": "That character is not yours."})
	if not sessions.has(peer):
		return _reply(peer, {"ok": false, "line": "Log in first."})
	var session_id := String(sessions[peer].get("session", ""))
	if session_id.is_empty():
		session_id = _new_session_id()
		sessions[peer]["session"] = session_id
	var now := clock_now()
	var held_session := String(doc.get("session_id", ""))
	# The in-memory time is fresher than the file between batched saves, so a
	# live claim is never freed because its last-seen write is still waiting.
	var held_seen := float(_seen.get(character_id, doc.get("last_seen", 0.0)))
	if (
		not held_session.is_empty()
		and held_session != session_id
		and now - held_seen <= LOCK_SECONDS
	):
		return _reply(peer, {"ok": false, "line": "this character is already in play"})
	var name := String(doc.get("name", ""))
	# A taken-over expired claim leaves the old peer without a seat, so tell it
	# after the seat moves.
	var taken: Array = []
	for other: int in _peers.keys():
		if other != peer and String(_peers[other]) == name:
			taken.append(other)
	for other: int in taken:
		_release_claim(other)
	var had_player := rules.players.has(name) and bool(rules.players[name].get("online", false))
	var view := rules.resume(doc, peer)
	if view.is_empty():
		return _reply(peer, {"ok": false, "line": "The party is full. Try again later."})
	sessions[peer]["character"] = character_id
	sessions[peer]["login_time"] = now
	sessions[peer]["last_seen"] = now
	_seen.erase(character_id)
	_peers[peer] = name
	doc["session_id"] = session_id
	doc["login_time"] = now
	doc["last_seen"] = now
	store.save_character(doc)
	rules.save_all()
	if not had_player:
		_note_event("player joined")
	for other: int in taken:
		_reply(other, {"ok": false, "ended": true, "line": TAKEOVER_LINE})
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
	return _reply(peer, {"ok": true, "logged_out": true, "line": "You are logged out."})


## Gives one character a new name after checking that no peer plays it.
func _rename_character(account_id: String, character_id: String, new_name: String) -> Dictionary:
	var doc: Dictionary = store.load_character(character_id) if store != null else {}
	if not doc.is_empty() and String(doc.get("account", "")) == account_id:
		var old_name := String(doc.get("name", ""))
		if rules != null and rules.players.has(old_name):
			return {"ok": false, "line": "That character is in play. Log out first."}
	return accounts.rename_character(account_id, character_id, new_name)


## Deletes one character file after checking that no peer plays it.
func _delete_character(account_id: String, character_id: String) -> Dictionary:
	var doc: Dictionary = store.load_character(character_id) if store != null else {}
	if not doc.is_empty() and String(doc.get("account", "")) == account_id:
		var name := String(doc.get("name", ""))
		if rules != null and rules.players.has(name):
			return {"ok": false, "line": "That character is in play. Log out first."}
	return accounts.delete_character(account_id, character_id)


## Frees the claim a peer holds, saves the character and drops the seat.
func _release_claim(peer: int) -> void:
	var session: Dictionary = sessions.get(peer, {})
	var session_id := String(session.get("session", ""))
	var character_id := String(session.get("character", ""))
	var name := String(_peers.get(peer, ""))
	if name.is_empty() and rules != null:
		name = _name_of_peer(peer)
	if not character_id.is_empty() and store != null:
		var doc: Dictionary = store.load_character(character_id)
		if not doc.is_empty():
			var held := String(doc.get("session_id", ""))
			if held.is_empty() or session_id.is_empty() or held == session_id:
				doc["session_id"] = ""
				doc["login_time"] = 0
				doc["last_seen"] = 0
				_seen.erase(character_id)
				store.save_character(doc)
	if not name.is_empty():
		var was_seated := (
			rules != null
			and rules.players.has(name)
			and bool(rules.players[name].get("online", true))
		)
		_peers.erase(peer)
		if rules != null:
			rules.leave(name)
		if was_seated:
			_note_event("player left")
	sessions.erase(peer)


## Refreshes the last-seen time on every request a player makes. The time is
## kept in memory and written to the character file in batches, so a busy
## player does not write the file on every step.
func _touch_lock(name: String) -> void:
	if store == null or rules == null:
		return
	var character_id := String(rules.players.get(name, {}).get("character", ""))
	if character_id.is_empty():
		return
	var doc: Dictionary = store.load_character(character_id)
	if doc.is_empty() or String(doc.get("session_id", "")).is_empty():
		return
	if _seen.is_empty():
		_seen_save_time = clock_now()
	_seen[character_id] = clock_now()


## Writes the touched last-seen times at most once every SEEN_SAVE_SECONDS.
## `force` writes now, on a test, or before a claim is dropped.
func _flush_last_seen(now: float, force := false) -> void:
	if store == null or _seen.is_empty():
		return
	if not force and now - _seen_save_time < SEEN_SAVE_SECONDS:
		return
	for character_id: String in _seen.keys():
		var doc: Dictionary = store.load_character(character_id)
		if doc.is_empty() or String(doc.get("session_id", "")).is_empty():
			_seen.erase(character_id)
			continue
		doc["last_seen"] = float(_seen[character_id])
		store.save_character(doc)
	_seen.clear()
	_seen_save_time = now


## Writes pending last-seen times now. A test uses this instead of waiting.
func flush_last_seen() -> void:
	_flush_last_seen(clock_now(), true)


## Ends every session that sent nothing for SESSION_IDLE_SECONDS and tells its
## peer. Also closes a connection with no session that sent nothing for the
## same time, so a drip or a partial frame cannot hold a slot forever.
## Returns the number of ended sessions and closed idle connections.
func _expire_idle_sessions(now: float) -> int:
	var ended: Array = []
	for peer: int in sessions.keys():
		if now - float(sessions[peer].get("last_seen", 0.0)) > SESSION_IDLE_SECONDS:
			ended.append(peer)
	for peer: int in ended:
		_release_claim(peer)
		_reply(peer, {"ok": false, "ended": true, "line": SESSION_ENDED_LINE})
	if not ended.is_empty():
		_broadcast()
	var idle: Array = []
	for peer: int in _connections.keys():
		if sessions.has(peer):
			continue
		if now - float(_peer_last_seen.get(peer, now)) > SESSION_IDLE_SECONDS:
			idle.append(peer)
	for peer: int in idle:
		_note_event(CONNECTION_CLOSED_LINE)
		_reply(peer, {"ok": false, "ended": true, "line": CONNECTION_CLOSED_LINE})
		_close_peer(peer)
	return ended.size() + idle.size()


## Ends idle sessions now. A test can call this after moving the clock.
func expire_idle_sessions() -> void:
	_expire_idle_sessions(clock_now())


## Checks one command shape and byte size. A huge or malformed command gets a
## plain line and never reaches a rule or another player. The depth and size
## walk runs before JSON.stringify so deep JSON cannot reach the engine
## stringify stack or print an engine error.
# gdlint: disable=max-returns
func _message_problem(message: Variant) -> String:
	if typeof(message) != TYPE_DICTIONARY:
		return BAD_COMMAND_LINE
	var msg: Dictionary = message
	if msg.is_empty():
		return EMPTY_COMMAND_LINE
	var action_value: Variant = msg.get("action", null)
	if typeof(action_value) != TYPE_STRING:
		return BAD_COMMAND_LINE
	if String(action_value).strip_edges().is_empty():
		return EMPTY_COMMAND_LINE
	var payload_value: Variant = msg.get("payload", {})
	if typeof(payload_value) != TYPE_DICTIONARY:
		return BAD_COMMAND_LINE
	if msg.has("seq"):
		var seq_value: Variant = msg.get("seq", 0)
		if typeof(seq_value) != TYPE_INT and typeof(seq_value) != TYPE_FLOAT:
			return BAD_COMMAND_LINE
		if typeof(seq_value) == TYPE_FLOAT and not is_finite(float(seq_value)):
			return BAD_COMMAND_LINE
	var walk := _message_walk(msg, 0, [0])
	if not walk.is_empty():
		return walk
	var text := JSON.stringify(msg)
	if text.to_utf8_buffer().size() > COMMAND_MAX_BYTES:
		return LONG_COMMAND_LINE
	return ""


## Bounds one command tree before JSON.stringify: depth, JSON value types,
## finite numbers and an approximate UTF-8 size that stops a huge body early.
# gdlint: disable=max-returns
func _message_walk(value: Variant, depth: int, size: Array) -> String:
	if depth > COMMAND_MAX_DEPTH:
		return BAD_COMMAND_LINE
	match typeof(value):
		TYPE_NIL:
			size[0] += 4
		TYPE_BOOL:
			size[0] += 5
		TYPE_INT:
			size[0] += str(value).length()
		TYPE_FLOAT:
			if not is_finite(float(value)):
				return BAD_COMMAND_LINE
			size[0] += str(value).length()
		TYPE_STRING:
			size[0] += String(value).to_utf8_buffer().size() + 2
		TYPE_DICTIONARY:
			var dict: Dictionary = value
			size[0] += 2
			for key: Variant in dict:
				if typeof(key) != TYPE_STRING:
					return BAD_COMMAND_LINE
				size[0] += String(key).to_utf8_buffer().size() + 3
				var child := _message_walk(dict[key], depth + 1, size)
				if not child.is_empty():
					return child
				if size[0] > COMMAND_MAX_BYTES:
					return LONG_COMMAND_LINE
		TYPE_ARRAY:
			var arr: Array = value
			size[0] += 2
			for item: Variant in arr:
				var child := _message_walk(item, depth + 1, size)
				if not child.is_empty():
					return child
				if size[0] > COMMAND_MAX_BYTES:
					return LONG_COMMAND_LINE
		_:
			return BAD_COMMAND_LINE
	if size[0] > COMMAND_MAX_BYTES:
		return LONG_COMMAND_LINE
	return ""


## Counts one command for a connection in the one second window. Over the
## limit the extra command is dropped with one plain line; a flood is closed.
# gdlint: disable=max-returns
func _rate_guard(peer: int, key: String, name: String) -> String:
	var now := clock_now()
	var kept: Array = []
	for entry: Variant in _command_times.get(key, []):
		if now - float(entry) < COMMAND_RATE_WINDOW:
			kept.append(float(entry))
	kept.append(now)
	_command_times[key] = kept
	if kept.size() > COMMAND_FLOOD_LIMIT:
		if now - float(_flood_notice_at.get(key, -1000000.0)) >= COMMAND_RATE_WINDOW:
			_flood_notice_at[key] = now
			_note_event("line refused")
			_notify_rate(peer, name, FLOOD_CLOSE_LINE)
			if peer > 0:
				_close_peer(peer)
			else:
				_close_flooded_name(name)
		return FLOOD_CLOSE_LINE
	if kept.size() > COMMAND_RATE_LIMIT:
		if now - float(_rate_notice_at.get(key, -1000000.0)) >= COMMAND_RATE_WINDOW:
			_rate_notice_at[key] = now
			_note_event("line refused")
			_notify_rate(peer, name, RATE_LIMIT_LINE)
		return RATE_LIMIT_LINE
	return ""


func _notify_rate(peer: int, name: String, line: String) -> void:
	if peer > 0:
		_notify_peer(peer, line)
	elif not name.is_empty() and rules != null and rules.players.has(name):
		_send_to(name, _view_with(name, {"refused": line}))


func _notify_peer(peer: int, line: String) -> void:
	var name := _name_of_peer(peer)
	if not name.is_empty() and rules != null and rules.players.has(name):
		_send_to(name, _view_with(name, {"refused": line}))
	else:
		_reply(peer, {"ok": false, "line": line})


func _name_of_peer(peer: int) -> String:
	if _peers.has(peer):
		return String(_peers[peer])
	if rules != null:
		for name: String in rules.players:
			if int(rules.players[name].get("peer", 0)) == peer:
				return name
	return ""


func _refuse_peer(peer: int, line: String) -> Dictionary:
	_note_event("line refused")
	var name := _name_of_peer(peer)
	var out := {"view": {}, "changed": false, "ignored": line}
	if not name.is_empty() and rules != null and rules.players.has(name):
		_note_refusal("", line)
		var shown := _view_with(name, {"refused": line})
		out["view"] = shown
		_send_to(name, shown)
	else:
		_reply(peer, {"ok": false, "line": line})
	return out


func _refuse_name(name: String, line: String) -> Dictionary:
	_note_event("line refused")
	_note_refusal("", line)
	var out := {"view": {}, "changed": false, "ignored": line}
	if rules != null and rules.players.has(name):
		var shown := _view_with(name, {"refused": line})
		out["view"] = shown
		_send_to(name, shown)
	return out


## Logs one refusal line in one place, with a stable lowercase reason word.
## The reason word names the rule that refused the message. Refusal logging
## never changes game state or the existing event lines.
func _note_refusal(action: String, line: String) -> void:
	if line.is_empty():
		return
	var reason := _refusal_reason(action, line)
	var who := "request" if action.is_empty() else action
	var entry := "refused action=" + who + " reason=" + reason + " line=" + line
	refusals.append(entry)
	print(entry)


## One stable reason word for a refusal line, shared by the server log and
## the headless trust checks. The words stay short and lowercase.
func _refusal_reason(action: String, line: String) -> String:
	var lower := line.to_lower()
	if lower.contains("not yours"):
		return "owner"
	if lower.contains("already in play"):
		return "session"
	if lower.contains("is over"):
		return "over"
	if lower.contains("no such target"):
		return "target"
	if line == "the server moves you":
		return "move"
	if line == WorldRules.SERVER_OWNS_AREAS:
		return "map"
	if line == WorldTrade.SERVER_OWNS_ITEMS:
		return "items"
	if line == WorldRules.SERVER_OWNS_EXPERIENCE:
		return "experience"
	if line == WorldRules.SERVER_OWNS_SKILL:
		return "skill"
	if line == "the server rolls and keeps every number":
		return "number"
	if lower == "no work here" or lower.contains("not at the work spot"):
		return "work"
	if lower == "unknown command":
		return "unknown"
	if not action.is_empty():
		return action
	return "refused"


## Adds one plain log line with no account name, email or private path.
func _note_event(line: String) -> void:
	if line.is_empty():
		return
	if store != null:
		store.event(line)
		return
	events.append(line)
	print(line)


## Closes one connection and drops its character before the socket is gone,
## so a flood or a close never leaves the other fighter locked in a fight.
func _close_peer(peer: int) -> void:
	if closed_peers.has(peer):
		return
	closed_peers.append(peer)
	_connections.erase(peer)
	_drop_peer(peer)
	if peer_close_links.has(peer):
		(peer_close_links[peer] as Callable).call()
		return
	if listen and peer != 0 and multiplayer.has_multiplayer_peer():
		_disconnect_peer_later(peer)


## A flooded name on the old no-account path has no peer id. Close the real
## peer when one is known; otherwise drop the seat and end any fight.
func _close_flooded_name(name: String) -> void:
	if rules == null or name.is_empty() or not rules.players.has(name):
		return
	var peer := int(rules.players[name].get("peer", 0))
	if peer > 0:
		_close_peer(peer)
		return
	var was_online := bool(rules.players[name].get("online", true))
	rules.leave(name)
	if was_online:
		_broadcast()


func _disconnect_peer_later(peer: int) -> void:
	var tree := get_tree()
	if tree != null:
		await tree.create_timer(0.05).timeout
	_disconnect_real_peer(peer)


func _disconnect_real_peer(peer: int) -> void:
	if not listen or not multiplayer.has_multiplayer_peer():
		return
	var mp := multiplayer.multiplayer_peer
	if mp != null and mp.has_method("disconnect_peer"):
		mp.call("disconnect_peer", peer)


func _on_peer_connected(id: int) -> void:
	if id == 0:
		return
	if _connections.size() >= max_connections:
		_note_event("line refused")
		_reply(id, {"ok": false, "ended": true, "line": CONNECTION_CAP_LINE})
		_close_peer(id)
		return
	closed_peers.erase(id)
	_connections[id] = true
	_peer_last_seen[id] = clock_now()


func _with_characters(peer: int, answer: Dictionary) -> Dictionary:
	var out := answer.duplicate()
	var account := String(sessions.get(peer, {}).get("account", ""))
	out["characters"] = accounts.characters(account) if not account.is_empty() else []
	return out


func _reply(peer: int, result: Dictionary) -> Dictionary:
	if result.has("ok") and not bool(result.get("ok", true)):
		var line := String(result.get("line", ""))
		if not line.is_empty():
			_note_refusal("", line)
	if login_links.has(peer):
		(login_links[peer] as Callable).call(result)
		return result
	if listen and peer != 0 and multiplayer.has_multiplayer_peer():
		_net.receive_login.rpc_id(peer, result)
	return result


func _broadcast() -> void:
	for name: String in rules.players:
		_send_to(name, rules.view(name))
	_flush_trade_pending()


## Sends the current view to every player not already given a targeted view.
func _broadcast_except(skip: Array) -> void:
	for name: String in rules.players:
		if skip.has(name):
			continue
		_send_to(name, rules.view(name))


## Sends any trade notices queued by a leave or a step out of range.
func _flush_trade_pending() -> void:
	if rules == null:
		return
	for line: Variant in rules.take_trade_logs():
		_note_event(String(line))
	_flush_trade_deliver(rules.take_trade_pending())


## Sends one-shot extra fields to the named players.
func _flush_trade_deliver(extra: Dictionary) -> void:
	if rules == null or extra.is_empty():
		return
	for target: Variant in extra:
		var who := String(target)
		if rules.players.has(who):
			_send_to(who, _view_with(who, extra[target]))


## Sends one view with extra one-shot fields merged in. Used for speech events
## and for the board when it changes or is read.
func _view_with(name: String, extra: Dictionary) -> Dictionary:
	var out: Dictionary = rules.view(name)
	for key: Variant in extra:
		out[key] = extra[key]
	return out


## Sends the changed board with the world state one time to every player.
func _broadcast_board() -> void:
	if rules == null or rules.talk == null:
		return
	var board: Dictionary = rules.board_view()
	for name: String in rules.players:
		if rules._map_of_player(name) != rules.TOWN_MAP:
			continue
		_send_to(name, _view_with(name, {"board": board.duplicate(true)}))


func _send_to(name: String, view: Dictionary) -> void:
	if view.is_empty():
		return
	if links.has(name):
		(links[name] as Callable).call(view)
		return
	var peer := int(rules.players.get(name, {}).get("peer", 0))
	if listen and peer != 0 and multiplayer.has_multiplayer_peer():
		_net.receive_view.rpc_id(peer, view)


func _on_hello(peer: int, name, version) -> void:
	if peer == 0:
		return
	_touch_peer(peer)
	var rate_line := _rate_guard(peer, "hello:" + str(peer), "")
	if not rate_line.is_empty():
		return
	if typeof(version) != TYPE_INT and typeof(version) != TYPE_FLOAT:
		_refuse_peer(peer, BAD_COMMAND_LINE)
		return
	if not is_finite(float(version)) or int(version) != NetScript.PROTOCOL_VERSION:
		_reply(peer, {"ok": false, "ended": true, "line": NetScript.OUTDATED_LINE})
		return
	if typeof(name) != TYPE_STRING:
		_refuse_peer(peer, BAD_COMMAND_LINE)
		return
	_hello_peers[peer] = true
	_gone_peers.erase(peer)
	_send_handshake(peer)
	var clean := String(name).strip_edges().substr(0, WorldRules.MAX_NAME)
	if rules.talk != null:
		clean = rules.talk.clean_text(String(name)).substr(0, WorldRules.MAX_NAME)
	if clean.is_empty():
		return
	var had_player := rules.players.has(clean) and bool(rules.players[clean].get("online", false))
	if rules.join(clean, peer).is_empty():
		return
	_peers[peer] = clean
	if not had_player:
		_note_event("player joined")
	_broadcast()


## Sends the handshake answer: the server world clock and weather.
func _send_handshake(peer: int) -> void:
	if rules == null or rules.env == null:
		return
	var world: Dictionary = rules.env.state()
	if handshake_links.has(peer):
		(handshake_links[peer] as Callable).call(world)
		return
	if listen and peer != 0 and multiplayer.has_multiplayer_peer():
		_net.receive_handshake.rpc_id(peer, world)


func _on_message(peer: int, action, payload, seq) -> void:
	if peer == 0:
		return
	_touch_peer(peer)
	if not _hello_peers.has(peer):
		var rate_line := _rate_guard(peer, "peer:" + str(peer), "")
		if not rate_line.is_empty():
			return
		_refuse_peer(peer, BAD_COMMAND_LINE)
		return
	request(peer, {"action": action, "payload": payload, "seq": seq})


## Records that a live connection sent something, so the idle timeout spares it.
func _touch_peer(peer: int) -> void:
	if peer > 0 and _connections.has(peer):
		_peer_last_seen[peer] = clock_now()


## Releases one peer: frees the character claim, ends any open fight for both
## players and tells the rest of the world. Safe to call more than once.
## Returns true when the peer held a player or a session. Only a running hash
## job keeps a gone-peer marker, so the map cannot grow with closed sockets.
func _drop_peer(peer: int) -> bool:
	var had_peer := _peers.has(peer) or sessions.has(peer)
	if not had_peer and rules != null:
		had_peer = not _name_of_peer(peer).is_empty()
	peer_addresses.erase(peer)
	_peer_last_seen.erase(peer)
	_hello_peers.erase(peer)
	for prefix: String in ["peer:", "hello:"]:
		var key := prefix + str(peer)
		_command_times.erase(key)
		_rate_notice_at.erase(key)
		_flood_notice_at.erase(key)
	if limits != null:
		limits.forget_peer(peer)
	var kept: Array = []
	for entry: Dictionary in _jobs:
		if int(entry.get("peer", 0)) != peer:
			kept.append(entry)
	_jobs = kept
	if _job_thread != null and _job_peer == peer:
		_gone_peers[peer] = true
	_release_claim(peer)
	if had_peer:
		_broadcast()
	return had_peer


func _on_peer_disconnected(id: int) -> void:
	var was_connected: bool = _connections.has(id)
	_connections.erase(id)
	closed_peers.erase(id)
	var had_peer: bool = _drop_peer(id)
	if was_connected and not had_peer:
		_note_event(CONNECTION_CLOSED_LINE)


## A clean stop drops every live claim, so a restart never locks a player out.
func _exit_tree() -> void:
	if _job_thread != null:
		_job_thread.wait_to_finish()
		_job_thread = null
	_jobs.clear()
	_seen.clear()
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
	if limits != null:
		limits.flush(clock_now(), true)
	if rules != null:
		rules.save_all()
	if store != null:
		store.release_lock()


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
