extends Control
## The thin client. It draws what the server says and asks for what the player
## wants. It never rolls a die, never adds a bonus and never decides a pass or a
## fail: the server does all of that and sends the result back.
##
##   godot --path game -- --connect=127.0.0.1:7777
##
## It starts on a login page: email, password, then the character list, then a
## new character. The server keeps the character, so a player comes back to the
## same one after a drop or a restart.
##
## The transport is WebSocket. `--connect=host:port` uses `ws://`; use
## `--connect=wss://host:port` for an encrypted server. `--ca=path` trusts one
## extra certificate file, for a server with a self-signed certificate.
##
## While a character is in play the client sends a quiet ping every 20 seconds,
## so the server keeps the claim fresh and does not take the character away
## from a connected player who is only reading the page.
##
## In the world a click on the ground sends `walk` with a tile and nothing else.
## The server checks the tile, moves the character and sends every position.
## Pressing E on the marked tile opens the chapter page for this player.
##
## Solo play never loads this scene: game/main.gd opens it only with --connect=.

const Rules := preload("res://rpg/rules.gd")
const Method := preload("res://rpg/method.gd")
const Skills := preload("res://rpg/skills.gd")
const NetScript := preload("res://server/net.gd")
const TownView := preload("res://world/town_view.gd")
const World3DScene := preload("res://world3d/world_3d.tscn")
const ControlsScript := preload("res://controls/controls.gd")
const GameSettings := preload("res://controls/game_settings.gd")
const UiStyle := preload("res://controls/ui_style.gd")
const ManualScene := preload("res://controls/manual_panel.tscn")
const KEEP_ALIVE_SECONDS := 20.0

@export var address := ""
@export var port := 7777
## One extra certificate file to trust for `wss://`. Empty uses the system store.
var ca_path := ""
## Empty uses the normal controls save file. Tests set a temporary one.
var controls_path := ""
## Empty uses the normal options save file. Tests set a temporary one.
var settings_path := ""

## The last view the server sent. Nothing here is computed.
var view: Dictionary = {}
## The client's own message counter. The server ignores a repeat.
var seq := 0
## A test sets this to reach a server in the same process. Empty in a real run.
var link: Callable
## The last answer to a login, a new account, a new character or a seat.
var login_result: Dictionary = {}
## The world clock and weather from the handshake. Empty until the server sends it.
var server_world: Dictionary = {}
## The characters this account holds, as the server sent them.
var characters: Array = []
## Nearby speech lines from server events only: [{from, text}].
var speech: Array = []
## Character names from the last who reply, from the server only.
var nearby_names: Array = []
## The last board the server sent, when it changed or was read.
var has_board := false
var board_tile := Vector2i(-1, -1)
var board_notices: Array = []
## The last clear refusal line from the server or from a bad command.
var last_refusal := ""
## The general event schedule from the last server view: active, next and lead.
var event_schedule: Dictionary = {}
## The open trade from the server, or {} after it closes.
var trade: Dictionary = {}
## This character's own items, as the server sent them in the view.
var own_inventory: Array = []
## The last plain trade notice from the server.
var last_trade_line := ""
## The server lines from the last fight action, as sent.
var last_fight_lines: Array = []
## The open fight challenge from the server that names this player, or {}.
var challenge: Dictionary = {}
## The controls manager: loaded bindings, device label and InputMap install.
var controls
## The options manager: UI, graphics and performance settings.
var settings
## The in-game manual panel, opened with the Open manual action.
var _manual_panel
var _sheet_hidden := false
var _map_open := false
## Training melee press state: press starts the timer, release chooses light or
## heavy. The server owns every roll after the client sends the beat name.
const TRAINING_HEAVY_HOLD_MS := 350
var _attack_pending := false
var _attack_press_ms := 0.0
var _attack_target := ""
## Input hold clock in milliseconds, advanced by the engine process delta. The
## client never reads wall time or a random number; the server owns the fight
## and training rolls.
var _input_clock_ms := 0.0
var _perf_readout_timer := 0.0
## The shared 3D world scene. Connected play uses the same scene as solo play.
var _world3d = null

var roles: Array = []
var items: Dictionary = {}
var traits: Dictionary = {}
var skills: Dictionary = {}
var _keep_alive_time := 0.0

@onready var _net: Node = $Net
@onready var _login: VBoxContainer = $Margin/Rows/Main/Login
@onready var _login_form: VBoxContainer = $Margin/Rows/Main/Login/LoginForm
@onready var _email: LineEdit = $Margin/Rows/Main/Login/LoginForm/Email
@onready var _password: LineEdit = $Margin/Rows/Main/Login/LoginForm/Password
@onready var _invite: LineEdit = $Margin/Rows/Main/Login/LoginForm/Invite
@onready var _log_in: Button = $Margin/Rows/Main/Login/LoginForm/LogIn
@onready var _make_account: Button = $Margin/Rows/Main/Login/LoginForm/CreateAccount
@onready var _forgot: Button = $Margin/Rows/Main/Login/Forgot
@onready var _reset_form: VBoxContainer = $Margin/Rows/Main/Login/ResetForm
@onready var _reset_name: LineEdit = $Margin/Rows/Main/Login/ResetForm/ResetName
@onready var _reset_email: LineEdit = $Margin/Rows/Main/Login/ResetForm/ResetEmail
@onready var _send_reset: Button = $Margin/Rows/Main/Login/ResetForm/SendReset
@onready var _reset_token: LineEdit = $Margin/Rows/Main/Login/ResetForm/ResetToken
@onready var _reset_password: LineEdit = $Margin/Rows/Main/Login/ResetForm/ResetPassword
@onready var _reset_pw2: LineEdit = $Margin/Rows/Main/Login/ResetForm/ResetPassword2
@onready var _reset: Button = $Margin/Rows/Main/Login/ResetForm/Reset
@onready var _back_to_login: Button = $Margin/Rows/Main/Login/ResetForm/BackToLogin
@onready var _login_status: Label = $Margin/Rows/Main/Login/LoginStatus
@onready var _characters: VBoxContainer = $Margin/Rows/Main/Characters
@onready var _list: VBoxContainer = $Margin/Rows/Main/Characters/List
@onready var _new_name: LineEdit = $Margin/Rows/Main/Characters/Name
@onready var _make_character: Button = $Margin/Rows/Main/Characters/CreateCharacter
@onready var _email_name: LineEdit = $Margin/Rows/Main/Characters/EmailName
@onready var _email_value: LineEdit = $Margin/Rows/Main/Characters/Email
@onready var _save_email: Button = $Margin/Rows/Main/Characters/SaveEmail
@onready var _rename_name: LineEdit = $Margin/Rows/Main/Characters/RenameName
@onready var _rename_to: LineEdit = $Margin/Rows/Main/Characters/RenameTo
@onready var _rename: Button = $Margin/Rows/Main/Characters/Rename
@onready var _delete_name: LineEdit = $Margin/Rows/Main/Characters/DeleteName
@onready var _delete_character: Button = $Margin/Rows/Main/Characters/DeleteCharacter
@onready var _current_pw: LineEdit = $Margin/Rows/Main/Characters/CurrentPassword
@onready var _new_pw: LineEdit = $Margin/Rows/Main/Characters/NewPassword
@onready var _new_pw2: LineEdit = $Margin/Rows/Main/Characters/NewPassword2
@onready var _change_password: Button = $Margin/Rows/Main/Characters/ChangePassword
@onready var _account_email: LineEdit = $Margin/Rows/Main/Characters/AccountEmail
@onready var _account_pw: LineEdit = $Margin/Rows/Main/Characters/AccountPassword
@onready var _change_email: Button = $Margin/Rows/Main/Characters/ChangeEmail
@onready var _confirm_email: LineEdit = $Margin/Rows/Main/Characters/ConfirmEmail
@onready var _confirm_email_change: Button = $Margin/Rows/Main/Characters/ConfirmEmailChange
@onready var _delete_account: Button = $Margin/Rows/Main/Characters/DeleteAccount
@onready var _character_status: Label = $Margin/Rows/Main/Characters/CharacterStatus
@onready var _game: VBoxContainer = $Margin/Rows/Main/Game
@onready var _title: Label = $Margin/Rows/Main/Game/Title
@onready var _text: Label = $Margin/Rows/Main/Game/Text
@onready var _offer: Label = $Margin/Rows/Main/Game/Offer
@onready var _buttons: VBoxContainer = $Margin/Rows/Main/Game/Buttons
@onready var _status: Label = $Margin/Rows/Main/Game/Status
@onready var _sheet: Control = $Margin/Rows/Sheet
@onready var _reflection: Control = $Margin/Rows/Main/Game/Reflection
@onready var _town = $Margin/Rows/Main/Town
@onready var _town_line: Label = $Margin/Rows/Main/TownLine
@onready var _event_button: Button = $Margin/Rows/Main/EventButton
@onready var _shop_line: Label = $Margin/Rows/Main/ShopLine
@onready var _map_line: Label = $Margin/Rows/Main/MapLine
@onready var _command: LineEdit = $Margin/Rows/Main/Command
@onready var _command_status: Label = $Margin/Rows/Main/CommandStatus
@onready var _talk_line: Label = $Margin/Rows/Main/TalkLine
@onready var _trade_label: Label = $Margin/Rows/Main/TradeLine
@onready var _back: Button = $Margin/Rows/Main/Game/Back
@onready var _fight = $Margin/Rows/Main/Fight
@onready var _device_line: Label = $Margin/Rows/Main/InputDeviceLine
@onready var _log_out: Button = $Margin/Rows/Main/LogOut
@onready var _perf_readout: Label = $Margin/Rows/Main/PerfReadout
@onready var _options = $Options
@onready var _weapon_panel = $WeaponPanel
@onready var _pet_panel = $PetPanel
@onready var _magic_panel = $MagicPanel


func _ready() -> void:
	if _weapon_panel != null:
		_weapon_panel.visibility_changed.connect(_on_weapon_panel_visibility_changed)
	if _pet_panel != null:
		_pet_panel.visibility_changed.connect(_on_pet_panel_visibility_changed)
	if _magic_panel != null:
		_magic_panel.visibility_changed.connect(_on_magic_panel_visibility_changed)
	roles = Rules.load_roles()
	items = Rules.load_items()
	traits = Method.load_traits()
	skills = Skills.load_skills()
	controls = ControlsScript.new(controls_path)
	controls.device_changed.connect(_on_device_changed)
	settings = GameSettings.new(
		GameSettings.SAVE_PATH if settings_path.is_empty() else settings_path
	)
	settings.changed.connect(_on_settings_changed)
	_options.setup(controls, settings)
	_refresh_device_line()
	_net.handshake_received.connect(receive_handshake)
	_net.view_received.connect(receive_view)
	_net.login_received.connect(receive_login)
	_log_in.pressed.connect(_on_log_in)
	_make_account.pressed.connect(_on_make_account)
	_forgot.pressed.connect(_on_forgot)
	_send_reset.pressed.connect(_on_send_reset)
	_back_to_login.pressed.connect(_on_back_to_login)
	_reset.pressed.connect(_on_reset)
	_make_character.pressed.connect(_on_make_character)
	_save_email.pressed.connect(_on_save_email)
	_rename.pressed.connect(_on_rename_character)
	_delete_character.pressed.connect(_on_delete_character)
	_change_password.pressed.connect(_on_change_password)
	_change_email.pressed.connect(_on_change_account_email)
	_confirm_email_change.pressed.connect(_on_confirm_email_change)
	_delete_account.pressed.connect(_on_delete_account)
	_log_out.pressed.connect(_on_log_out)
	_town.clicked.connect(_on_town_clicked)
	_town.cancelled.connect(_on_town_cancel)
	_command.text_submitted.connect(_on_command_submitted)
	_event_button.pressed.connect(_on_event_pressed)
	_back.pressed.connect(send.bind("close", {}))
	_fight.picked.connect(_on_fight_pick)
	_fight.moved.connect(_on_fight_move)
	_fight.ring_chosen.connect(_on_fight_ring)
	_fight.pressed.connect(_on_fight_press)
	_fight.ticked.connect(_on_fight_tick)
	_fight.closed.connect(_on_fight_close)
	_town.awaiting_clock = true
	_town.load_town()
	_show_login()
	_apply_settings()
	address = _arg("--connect=", address)
	ca_path = _arg("--ca=", ca_path)
	if address.is_empty():
		return
	var url := _server_url(address, port)
	var peer := WebSocketMultiplayerPeer.new()
	var tls: TLSOptions = null
	if url.begins_with("wss://") and not ca_path.is_empty():
		var cert := X509Certificate.new()
		if cert.load(ca_path) != OK:
			_login_status.text = "The certificate file cannot be loaded."
			return
		tls = TLSOptions.client(cert)
	var err: Error = peer.create_client(url, tls)
	if err != OK:
		_login_status.text = "Cannot reach the server at " + address + "."
		return
	multiplayer.multiplayer_peer = peer
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_failed)
	multiplayer.server_disconnected.connect(_on_disconnected)
	_login_status.text = "Connecting to " + address + "..."


## The WebSocket URL for a server address. A full URL stays as it is; a bare
## `host:port` becomes `ws://host:port`.
static func _server_url(given: String, default_port: int) -> String:
	if given.begins_with("ws://") or given.begins_with("wss://"):
		return given
	if given.contains(":"):
		return "ws://" + given
	return "ws://" + given + ":" + str(default_port)


## Counts time in play for the quiet ping and refreshes the optional readout.
func _process(delta: float) -> void:
	_input_clock_ms += maxf(0.0, delta) * 1000.0
	_keep_alive(delta)
	if settings != null:
		settings.apply_background_behavior(_window_focused())
	if _perf_readout != null and _perf_readout.visible:
		_perf_readout_timer += delta
		if _perf_readout_timer >= 0.25:
			_perf_readout_timer = 0.0
			_refresh_perf_readout()


func _notification(what: int) -> void:
	if settings == null or not is_node_ready():
		return
	if what == NOTIFICATION_WM_WINDOW_FOCUS_IN or what == NOTIFICATION_APPLICATION_FOCUS_IN:
		settings.apply_background_behavior(true)
	elif what == NOTIFICATION_WM_WINDOW_FOCUS_OUT or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		settings.apply_background_behavior(false)


func _window_focused() -> bool:
	if not is_inside_tree():
		return true
	var window := get_window()
	return window == null or window.has_focus()


func _on_settings_changed(_id: Variant = null, _value: Variant = null) -> void:
	_apply_settings()


func _apply_settings() -> void:
	if settings == null:
		return
	settings.apply_engine(_window_focused(), get_viewport() if is_inside_tree() else null)
	UiStyle.apply_tree(self, settings.values)
	if _town != null:
		_town.apply_visual_settings(settings.values)
	if _fight != null:
		_fight.apply_visual_settings(settings.values)
	_refresh_perf_readout()


func _refresh_perf_readout() -> void:
	if _perf_readout == null or settings == null:
		return
	var show_it := bool(settings.get_value("performance_readout"))
	_perf_readout.visible = show_it
	if show_it:
		_perf_readout.text = GameSettings.performance_readout_text()


## Sends a quiet ping while a character is in play, so the server keeps the
## claim fresh. The server drops a claim whose last-seen time is 60 seconds old.
func _keep_alive(delta: float) -> void:
	if not (game_visible() or fight_visible()):
		_keep_alive_time = 0.0
		return
	_keep_alive_time += delta
	if _keep_alive_time >= KEEP_ALIVE_SECONDS:
		_keep_alive_time = 0.0
		send("ping", {})


## Sends one request. The server decides what it means.
func send(action: String, payload: Dictionary) -> void:
	seq += 1
	if link.is_valid():
		link.call({"action": action, "payload": payload, "seq": seq})
		return
	if multiplayer.has_multiplayer_peer():
		_net.submit.rpc_id(1, action, payload, seq)


## The answer to a login, a new account, a new character, a seat request or a
## page that stays open.
# gdlint: disable=max-returns
func receive_login(result: Dictionary) -> void:
	login_result = result
	var line := String(result.get("line", ""))
	if bool(result.get("reset", false)):
		_show_login()
		_login_status.text = line
		if bool(result.get("ok", false)):
			_clear_secrets()
		return
	if bool(result.get("logged_out", false)):
		_show_login()
		_login_status.text = line if not line.is_empty() else "You are logged out."
		_clear_secrets()
		return
	if bool(result.get("ended", false)):
		_show_login()
		_login_status.text = (line if not line.is_empty() else "Your session ended. Log in again.")
		_clear_secrets()
		return
	if bool(result.get("deleted", false)):
		_show_login()
		_login_status.text = line
		_clear_secrets()
		return
	if bool(result.get("stay", false)):
		characters = result.get("characters", characters)
		_character_status.text = line
		if bool(result.get("ok", false)):
			_clear_secrets()
		return
	if not bool(result.get("ok", false)):
		var denial := line if not line.is_empty() else "The server said no."
		if _characters.visible:
			_character_status.text = denial
		else:
			_login_status.text = denial
		return
	characters = result.get("characters", [])
	var view_now: Dictionary = result.get("view", {})
	if not view_now.is_empty():
		receive_view(view_now)
		return
	_clear_secrets()
	_show_characters()
	if not line.is_empty():
		_character_status.text = line


## The first answer to a hello. The server owns the world clock and weather.
func receive_handshake(world: Dictionary) -> void:
	server_world = world.duplicate(true) if typeof(world) == TYPE_DICTIONARY else {}
	if is_inside_tree() and _town != null:
		_town.apply_world(world)


## Draws one view. The server sends it after every change.
func receive_view(data: Dictionary) -> void:
	view = data
	# A resumed character keeps its own counter, so this client carries on from
	# the number the server holds. A repeat is still a repeat.
	seq = maxi(seq, int(data.get("seq", 0)))
	_apply_events(data)
	if is_inside_tree():
		_show_game()
		_show_view()
		if _world3d != null and is_instance_valid(_world3d):
			_world3d.apply_server_view(data)


## Turns a typed plain command into a server action. The server cleans, checks
## and answers; the client never decides a line, a name or a board change.
func submit_command(line: String) -> void:
	var clean := line.strip_edges()
	if clean.is_empty():
		_refuse_command(
			(
				"Type say <text>, who, board, board add <text>, board remove <number>, "
				+ "trade <name> <item>, bank, bank deposit <item> [count], "
				+ "bank withdraw <item> [count], drop <item> [count], take <item> [count], "
				+ "shop, talk shopkeeper, buy <item> [count], sell <item> [count], use <id>, "
				+ "work, rest, skills, discoveries, fight <name>, fight accept, fight decline, "
				+ "fight creature, party <name>, party accept, party decline, party leave or "
				+ "party kick <name>."
			)
		)
		return
	var split := clean.find(" ")
	var word := clean if split < 0 else clean.substr(0, split)
	var rest := "" if split < 0 else clean.substr(split + 1).strip_edges()
	var key := word.to_lower()
	if key == "say":
		send("say", {"text": rest})
		return
	if key == "who" or key == "nearby":
		send("who", {})
		return
	if key == "board":
		_board_command(rest)
		return
	if key == "trade":
		_trade_command(rest)
		return
	if key == "bank":
		_bank_command(rest)
		return
	if key == "drop" or key == "take":
		_ground_command(key, rest)
		return
	if key == "work":
		if not rest.is_empty():
			_refuse_command("Use work.")
			return
		send("work", {})
		return
	if key == "rest":
		if not rest.is_empty():
			_refuse_command("Use rest.")
			return
		send("rest", {})
		return
	if key == "skills":
		if not rest.is_empty():
			_refuse_command("Use skills.")
			return
		send("skills", {})
		return
	if key == "discoveries":
		if not rest.is_empty():
			_refuse_command("Use discoveries.")
			return
		send("discoveries", {})
		return
	if key == "shop":
		if not rest.is_empty():
			_refuse_command("Use shop.")
			return
		send("shop", {})
		return
	if key == "talk" or key == "speak":
		var target := rest.to_lower()
		if not target.is_empty() and target != "shopkeeper" and target != "shop keeper" and target != "keeper":
			_refuse_command("Use talk shopkeeper.")
			return
		send("talk", {"target": "shopkeeper"})
		return
	if key == "waterskin":
		if not rest.is_empty():
			_refuse_command("Use waterskin.")
			return
		send("use_waterskin", {})
		return
	if key == "drink":
		if rest.to_lower() != "waterskin":
			_refuse_command("Use drink waterskin.")
			return
		send("use_waterskin", {})
		return
	if key == "use" or key == "interact":
		if rest.is_empty():
			_refuse_command("Use use <id>.")
			return
		if rest.to_lower() == "waterskin" or rest == "item-waterskin":
			send("use_waterskin", {})
			return
		send("use", {"id": rest})
		return
	if key == "buy" or key == "sell":
		var parts := rest.split(" ", false)
		if parts.is_empty() or parts.size() > 2:
			_refuse_command("Use buy <item> or sell <item>.")
			return
		var payload: Dictionary = {"item": parts[0]}
		if parts.size() == 2:
			if not parts[1].is_valid_int():
				_refuse_command("Use buy <item> or sell <item>.")
				return
			payload["count"] = int(parts[1])
		send(key, payload)
		return
	if key == "fight":
		_fight_command(rest)
		return
	if key == "party":
		_party_command(rest)
		return
	if key == "exit" or key == "travel" or key == "use_exit":
		if not rest.is_empty():
			_refuse_command("Use exit.")
			return
		send("use_exit", {})
		return
	_refuse_command(
		(
			"Unknown command. Use say <text>, who, board, board add <text>, "
			+ "board remove <number>, trade <name> <item>, bank, "
			+ "bank deposit <item> [count], bank withdraw <item> [count], "
			+ "drop <item> [count], take <item> [count], shop, talk shopkeeper, "
			+ "buy <item> [count], sell <item> [count], use <id>, work, rest, "
			+ "skills, discoveries, fight <name>, "
			+ "fight accept, fight decline, fight creature, party <name>, party accept, "
			+ "party decline, party leave or party kick <name>."
		)
	)


func _board_command(rest: String) -> void:
	if rest.is_empty():
		send("board", {})
		return
	var split := rest.find(" ")
	var word := rest if split < 0 else rest.substr(0, split)
	var arg := "" if split < 0 else rest.substr(split + 1).strip_edges()
	var key := word.to_lower()
	if key == "add" or key == "post":
		send("board_add", {"text": arg})
		return
	if key == "remove" or key == "delete":
		var index := -1
		if arg.is_valid_int():
			index = int(arg)
		send("board_remove", {"index": index})
		return
	_refuse_command("Use board, board add <text> or board remove <number>.")


## Plain trade commands: trade <name> <item> [item] [coins <number>], trade
## accept, trade decline, or trade change <item> [item] [coins <number>].
func _trade_command(rest: String) -> void:
	if rest.is_empty():
		if _command_status != null:
			_command_status.text = trade_text()
		return
	var parts := rest.split(" ", false)
	if parts.is_empty():
		return
	var first := String(parts[0]).to_lower()
	if first == "accept":
		send("trade_accept", {"accept": true})
		return
	if first == "decline":
		send("trade_accept", {"accept": false})
		return
	var items: Array = []
	var coins: Variant = 0
	var i := 1
	while i < parts.size():
		var part := String(parts[i])
		if part.to_lower() == "coins":
			if i + 1 >= parts.size():
				_refuse_command("Use coins <number> after the items.")
				return
			var raw_coins := String(parts[i + 1])
			if raw_coins.is_valid_int():
				coins = int(raw_coins)
			else:
				coins = raw_coins
			i += 2
			continue
		items.append(part)
		i += 1
	if first == "change":
		send("trade_change", {"items": items, "coins": coins})
		return
	if items.is_empty() and int(coins) == 0 and str(coins) == "0":
		_refuse_command(
			(
				"Use trade <name> <item> [item] [coins <number>], trade accept, "
				+ "trade decline or trade change <item> [item] [coins <number>]."
			)
		)
		return
	send("trade_offer", {"target": String(parts[0]), "items": items, "coins": coins})


## Plain bank commands: bank, bank deposit <item> [count] or bank withdraw
## <item> [count]. The server checks the bank tile, counts and every refusal.
func _bank_command(rest: String) -> void:
	var clean := rest.strip_edges()
	if clean.is_empty():
		send("bank", {})
		return
	var parts := clean.split(" ", false)
	if parts.size() < 2 or parts.size() > 3:
		_refuse_command("Use bank, bank deposit <item> [count] or bank withdraw <item> [count].")
		return
	var op := String(parts[0]).to_lower()
	if op != "deposit" and op != "withdraw":
		_refuse_command("Use bank, bank deposit <item> [count] or bank withdraw <item> [count].")
		return
	var payload := {"item": String(parts[1])}
	if parts.size() == 3:
		payload["count"] = String(parts[2])
	send("bank_" + op, payload)


## Plain ground commands: drop <item> [count] and take <item> [count]. The
## server checks counts, the tile, the held limit and every refusal.
func _ground_command(op: String, rest: String) -> void:
	var clean := rest.strip_edges()
	var parts := clean.split(" ", false) if not clean.is_empty() else PackedStringArray()
	if parts.size() < 1 or parts.size() > 2:
		_refuse_command("Use drop <item> [count] or take <item> [count].")
		return
	var payload := {"item": String(parts[0])}
	if parts.size() == 2:
		payload["count"] = String(parts[1])
	send(op, payload)


## Plain fight commands: fight <name> challenges a nearby player, fight accept
## and fight decline answer an open challenge, and fight creature starts a
## fight with a wild creature on your own or an adjacent tile. The server
## decides every rule.
func _fight_command(rest: String) -> void:
	var clean := rest.strip_edges()
	if clean.is_empty():
		_refuse_command("Use fight <name>, fight accept, fight decline or fight creature.")
		return
	var lower := clean.to_lower()
	if lower == "accept":
		send("fight_answer", {"accept": true})
		return
	if lower == "decline":
		send("fight_answer", {"accept": false})
		return
	if lower == "creature" or lower == "wild creature" or lower == "wild":
		send("fight_creature", {})
		return
	send("fight_challenge", {"target": clean})


## Plain party commands: party <name> invites a nearby player, party accept,
## party decline and party leave answer or leave a party, and party kick <name>
## removes one member while the caller is leader. The server decides every rule.
func _party_command(rest: String) -> void:
	var clean := rest.strip_edges()
	if clean.is_empty():
		_refuse_command(
			"Use party <name>, party accept, party decline, party leave or party kick <name>."
		)
		return
	var lower := clean.to_lower()
	if lower == "accept":
		send("party_accept", {})
		return
	if lower == "decline":
		send("party_decline", {})
		return
	if lower == "leave":
		send("party_leave", {})
		return
	var split := clean.find(" ")
	if split >= 0:
		var word := clean.substr(0, split).to_lower()
		var arg := clean.substr(split + 1).strip_edges()
		if word == "kick" or word == "remove":
			if arg.is_empty():
				_refuse_command("Use party kick <name>.")
				return
			send("party_kick", {"target": arg})
			return
		if word == "invite":
			if arg.is_empty():
				_refuse_command("Use party <name>.")
				return
			send("party_invite", {"target": arg})
			return
	send("party_invite", {"target": clean})


func _on_command_submitted(text: String) -> void:
	submit_command(text)
	_command.clear()


func _refuse_command(line: String) -> void:
	last_refusal = line
	if _command_status != null:
		_command_status.text = line


## Reads one-shot server events, nearby names, board state and refusal lines.
## Anything missing or malformed is ignored; the client never invents state.
func _apply_events(data: Dictionary) -> void:
	var refused := String(data.get("refused", ""))
	if not refused.is_empty():
		_refuse_command(refused)
	var challenge_raw: Variant = data.get("challenge", null)
	if typeof(challenge_raw) == TYPE_DICTIONARY:
		var ch: Dictionary = challenge_raw
		var cid := String(ch.get("id", ""))
		var from_name := String(ch.get("from", ""))
		var to_name := String(ch.get("to", ""))
		if cid.is_empty() or from_name.is_empty() or to_name.is_empty():
			challenge = {}
		else:
			challenge = {
				"id": cid,
				"from": from_name,
				"to": to_name,
				"remaining": float(ch.get("remaining", 0.0)),
			}
	var fight_lines_raw: Variant = data.get("fight_lines", null)
	if typeof(fight_lines_raw) == TYPE_ARRAY:
		last_fight_lines = []
		for entry: Variant in fight_lines_raw:
			if typeof(entry) == TYPE_STRING:
				last_fight_lines.append(String(entry))
	var own: Variant = data.get("inventory", null)
	if typeof(own) == TYPE_ARRAY:
		own_inventory = []
		for entry: Variant in own:
			if typeof(entry) == TYPE_STRING:
				own_inventory.append(String(entry))
	if typeof(data.get("trade_line", null)) == TYPE_STRING:
		var trade_line := String(data.get("trade_line", ""))
		if not trade_line.is_empty():
			last_trade_line = trade_line
	var trade_raw: Variant = data.get("trade", null)
	if typeof(trade_raw) == TYPE_DICTIONARY:
		_apply_trade(trade_raw)
	var events: Variant = data.get("events", null)
	if typeof(events) == TYPE_ARRAY:
		for entry: Variant in events:
			if typeof(entry) != TYPE_DICTIONARY:
				continue
			var event: Dictionary = entry
			if String(event.get("type", "")) != "say":
				continue
			var from := String(event.get("from", ""))
			var text := String(event.get("text", ""))
			if from.is_empty() or text.is_empty():
				continue
			speech.append({"from": from, "text": text})
			while speech.size() > 20:
				speech.pop_front()
			_refresh_talk_line()
	else:
		# The same top-level events key carries the general schedule object.
		var schedule: Dictionary = events if typeof(events) == TYPE_DICTIONARY else {}
		var active_clean: Array = []
		if typeof(schedule.get("active", null)) == TYPE_ARRAY:
			for raw_active: Variant in schedule.get("active", []):
				if typeof(raw_active) != TYPE_DICTIONARY:
					continue
				var active_entry: Dictionary = raw_active
				var effects_clean: Array = []
				if typeof(active_entry.get("effects", null)) == TYPE_ARRAY:
					for raw_effect: Variant in active_entry.get("effects", []):
						if typeof(raw_effect) == TYPE_DICTIONARY:
							effects_clean.append((raw_effect as Dictionary).duplicate(true))
				var spans_clean: Array = []
				if typeof(active_entry.get("spans", null)) == TYPE_ARRAY:
					for raw_span: Variant in active_entry.get("spans", []):
						if typeof(raw_span) == TYPE_DICTIONARY:
							spans_clean.append({
								"from": int((raw_span as Dictionary).get("from", 0)),
								"to": int((raw_span as Dictionary).get("to", 0)),
							})
				active_clean.append({
					"id": String(active_entry.get("id", "")),
					"name": String(active_entry.get("name", "")),
					"description": String(active_entry.get("description", "")),
					"kind": String(active_entry.get("kind", "")),
					"place": String(active_entry.get("place", "")),
					"line": String(active_entry.get("line", "")),
					"hour": int(active_entry.get("hour", 0)),
					"minute": int(active_entry.get("minute", 0)),
					"length": int(active_entry.get("length", 0)),
					"effects": effects_clean,
					"spans": spans_clean,
				})
		var next_clean: Dictionary = {}
		if typeof(schedule.get("next", null)) == TYPE_DICTIONARY and not (schedule.get("next", {}) as Dictionary).is_empty():
			var next_src: Dictionary = schedule.get("next", {})
			next_clean = {
				"id": String(next_src.get("id", "")),
				"name": String(next_src.get("name", "")),
				"description": String(next_src.get("description", "")),
				"kind": String(next_src.get("kind", "")),
				"place": String(next_src.get("place", "")),
				"line": String(next_src.get("line", "")),
				"hour": int(next_src.get("hour", 0)),
				"minute": int(next_src.get("minute", 0)),
				"length": int(next_src.get("length", 0)),
				"start_day": int(next_src.get("start_day", 0)),
				"start_minute": int(next_src.get("start_minute", 0)),
				"starts_at": String(next_src.get("starts_at", "")),
				"in_minutes": int(next_src.get("in_minutes", 0)),
			}
		if typeof(events) == TYPE_DICTIONARY:
			event_schedule = {
				"active": active_clean,
				"next": next_clean,
				"announce_before_minutes": int(schedule.get("announce_before_minutes", 0)),
			}
		else:
			event_schedule = {}
	var nearby: Variant = data.get("nearby", null)
	if typeof(nearby) == TYPE_ARRAY:
		nearby_names = []
		for entry: Variant in nearby:
			if typeof(entry) == TYPE_STRING:
				nearby_names.append(String(entry))
		var names := PackedStringArray(nearby_names)
		if _command_status != null:
			_command_status.text = (
				"Nearby: " + (", ".join(names) if not names.is_empty() else "no one")
			)
	var board: Variant = data.get("board", null)
	if typeof(board) == TYPE_DICTIONARY and _apply_board(board):
		if _command_status != null:
			_command_status.text = board_text()


func _refresh_talk_line() -> void:
	if _talk_line == null or speech.is_empty():
		return
	var lines := PackedStringArray()
	var start := maxi(0, speech.size() - 6)
	for i in range(start, speech.size()):
		var item: Dictionary = speech[i]
		lines.append(String(item.get("from", "")) + ": " + String(item.get("text", "")))
	_talk_line.text = "\n".join(lines)


func _apply_board(data: Dictionary) -> bool:
	if typeof(data.get("notices", null)) != TYPE_ARRAY:
		return false
	var clean_notices: Array = []
	for entry: Variant in data["notices"]:
		if typeof(entry) != TYPE_STRING:
			return false
		clean_notices.append(String(entry))
	if typeof(data.get("tile", null)) != TYPE_DICTIONARY:
		return false
	var tile: Dictionary = data["tile"]
	if not tile.has("x") or not tile.has("y"):
		return false
	var x := int(tile.get("x", -1))
	var y := int(tile.get("y", -1))
	if x < 0 or y < 0:
		return false
	has_board = true
	board_tile = Vector2i(x, y)
	board_notices = clean_notices
	return true


func board_text() -> String:
	if board_notices.is_empty():
		return "Board: no notices."
	var lines := PackedStringArray(["Board:"])
	for i in board_notices.size():
		lines.append(str(i + 1) + ". " + String(board_notices[i]))
	return "\n".join(lines)


func _apply_trade(raw: Dictionary) -> void:
	if not bool(raw.get("open", false)):
		trade = {}
		_refresh_trade_line()
		return
	var id := String(raw.get("id", ""))
	var from := String(raw.get("from", ""))
	var to := String(raw.get("to", ""))
	if id.is_empty() or from.is_empty() or to.is_empty():
		return
	var preview := {}
	if typeof(raw.get("preview", null)) == TYPE_DICTIONARY:
		preview = (raw.get("preview", {}) as Dictionary).duplicate(true)
	trade = {
		"id": id,
		"from": from,
		"to": to,
		"give": _name_list(raw.get("give", [])),
		"want": _name_list(raw.get("want", [])),
		"coins_give": maxi(0, int(raw.get("coins_give", 0))),
		"coins_want": maxi(0, int(raw.get("coins_want", 0))),
		"preview": preview,
		"from_accepted": bool(raw.get("from_accepted", false)),
		"to_accepted": bool(raw.get("to_accepted", false)),
		"changed": bool(raw.get("changed", false)),
		"remaining": float(raw.get("remaining", 0.0)),
		"open": true,
	}
	_refresh_trade_line()


func _name_list(raw: Variant) -> Array:
	var out: Array = []
	if typeof(raw) != TYPE_ARRAY:
		return out
	for entry: Variant in raw:
		if typeof(entry) == TYPE_STRING:
			out.append(String(entry))
	return out


## One plain line for an open fight challenge, or empty when none is open.
func challenge_line() -> String:
	if challenge.is_empty():
		return ""
	var me := String(view.get("name", ""))
	var from_name := String(challenge.get("from", ""))
	var to_name := String(challenge.get("to", ""))
	if not me.is_empty() and to_name == me and not from_name.is_empty():
		return from_name + " challenges you to a fight. Type fight accept or fight decline."
	if not me.is_empty() and from_name == me and not to_name.is_empty():
		return "Waiting for " + to_name + " to answer your fight challenge."
	return ""


func trade_text() -> String:
	if trade.is_empty():
		return "Trade: none."
	var give := ", ".join(PackedStringArray(trade.get("give", [])))
	var want := ", ".join(PackedStringArray(trade.get("want", [])))
	if give.is_empty():
		give = "nothing"
	if want.is_empty():
		want = "nothing"
	var from := String(trade.get("from", ""))
	var to := String(trade.get("to", ""))
	var coins_give := int(trade.get("coins_give", 0))
	var coins_want := int(trade.get("coins_want", 0))
	var line := (
		"Trade %s: %s gives %s and %s coins; %s gives %s and %s coins."
		% [
			String(trade.get("id", "")),
			from,
			give,
			str(coins_give),
			to,
			want,
			str(coins_want),
		]
	)
	line += (
		" Accepted: %s %s, %s %s."
		% [
			from,
			"yes" if bool(trade.get("from_accepted", false)) else "no",
			to,
			"yes" if bool(trade.get("to_accepted", false)) else "no",
		]
	)
	if bool(trade.get("changed", false)):
		line += " Changed."
	var preview: Variant = trade.get("preview", {})
	if typeof(preview) == TYPE_DICTIONARY:
		for side: String in ["from", "to"]:
			var raw_row: Variant = (preview as Dictionary).get(side, null)
			if typeof(raw_row) != TYPE_DICTIONARY:
				continue
			var row: Dictionary = raw_row
			line += (
				" %s: weight %s%% to %s%% (%s), coins %s."
				% [
					String(row.get("name", "")),
					str(int(row.get("weight_percent_before", 0))),
					str(int(row.get("weight_percent_after", 0))),
					_signed_percent(int(row.get("weight_change_percent", 0))),
					_signed_percent(int(row.get("coins_percent", 0))),
				]
			)
	return line


func _signed_percent(value: int) -> String:
	if value > 0:
		return "+" + str(value) + "%"
	return str(value) + "%"


func _refresh_trade_line() -> void:
	if _trade_label == null:
		return
	var lines := PackedStringArray()
	if not trade.is_empty():
		lines.append(trade_text())
	if not last_trade_line.is_empty():
		lines.append(last_trade_line)
	_trade_label.text = "\n".join(lines)


func login_visible() -> bool:
	return _login.visible


## True once the client has left the login page: the town or the chapter page.
func game_visible() -> bool:
	return _game.visible or _town.visible or _world_visible()


## True when the chapter page is the one on screen, not the town.
func page_visible() -> bool:
	return _game.visible and not _town.visible


func town_visible() -> bool:
	return _town.visible or _world_visible()


func _world_visible() -> bool:
	return _world3d != null and is_instance_valid(_world3d) and bool(_world3d.visible)


## True when the fight scene is the one on screen.
func fight_visible() -> bool:
	return _fight.visible


func reflection_text() -> String:
	return _reflection.text_now()


func _show_login() -> void:
	_show_command_ui(false)
	_map_open = false
	_sheet_hidden = false
	_hide_world()
	_map_line.hide()
	_sheet.show()
	_login.show()
	_login_form.show()
	_reset_form.hide()
	_forgot.show()
	_log_out.hide()
	_characters.hide()
	_game.hide()
	_town.hide()
	_town_line.hide()
	_shop_line.hide()
	_fight.hide()


func _show_characters() -> void:
	_show_command_ui(false)
	_map_open = false
	_sheet_hidden = false
	_hide_world()
	_map_line.hide()
	_sheet.show()
	_login.hide()
	_characters.show()
	_log_out.show()
	_game.hide()
	_town.hide()
	_town_line.hide()
	_shop_line.hide()
	_fight.hide()
	_character_status.text = "Pick a character, or make one."
	for child: Node in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	for entry: Dictionary in characters:
		var button := Button.new()
		var role := String(entry.get("role", ""))
		button.text = String(entry.get("name", ""))
		if not role.is_empty():
			button.text += " (" + role + ")"
		button.custom_minimum_size = Vector2(0, 44)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.add_theme_font_size_override("font_size", 18)
		button.pressed.connect(send.bind("enter", {"character": String(entry.get("id", ""))}))
		_list.add_child(button)
	if settings != null:
		UiStyle.apply_tree(self, settings.values)


func _show_game() -> void:
	_login.hide()
	_characters.hide()
	_log_out.show()
	_ensure_world3d()
	_town.hide()


## Creates the shared 3D world once and gives it the same controls and
## settings as the client, so connected play and solo play use one world and
## the Camera distance option works in both.
func _ensure_world3d() -> void:
	if _world3d != null and is_instance_valid(_world3d):
		return
	var world = World3DScene.instantiate()
	world.name = "World3D"
	world.controls = controls
	world.settings = settings
	world.controls_path = controls_path
	world.settings_path = settings_path
	world.server_controlled = true
	add_child(world)
	move_child(world, 0)
	_world3d = world


func _hide_world() -> void:
	if _world3d != null and is_instance_valid(_world3d):
		_world3d.visible = false


func _show_view() -> void:
	if view.is_empty():
		return
	var page := bool(view.get("page", false))
	var fight: Dictionary = view.get("fight", {})
	var in_fight := not fight.is_empty()
	if not in_fight and _fight != null:
		_fight.close_view()
	_show_command_ui(not in_fight)
	_login.hide()
	_characters.hide()
	_log_out.show()
	_ensure_world3d()
	_fight.visible = in_fight
	_game.visible = page and not in_fight
	# Connected play draws the shared world in 3D. The older 2D town view is
	# kept up to date for its hints and map panel, but it is not drawn.
	_town.visible = false
	if _world3d != null and is_instance_valid(_world3d):
		_world3d.visible = not page and not in_fight
	_town_line.visible = not page and not in_fight
	var event_here: Dictionary = (
		view.get("event_here", {}) if typeof(view.get("event_here", null)) == TYPE_DICTIONARY else {}
	)
	var has_event := not event_here.is_empty() and not String(event_here.get("id", "")).is_empty()
	_event_button.visible = not page and not in_fight and has_event
	if has_event:
		var event_joined := bool(event_here.get("joined", false))
		_event_button.disabled = event_joined
		_event_button.text = "Event joined" if event_joined else "Take part"
	var shop_text := shop_panel_text()
	_shop_line.text = shop_text
	_shop_line.visible = not page and not in_fight and not shop_text.is_empty()
	_map_line.text = map_panel_text()
	_map_line.visible = not page and not in_fight and _map_open
	_sheet.visible = not in_fight and not _sheet_hidden
	if in_fight:
		_fight.show_server_message(view)
		if settings != null:
			UiStyle.apply_tree(_fight, settings.values)
		return
	_town.set_view(view)
	if not page:
		if not _town.has_clock:
			_town_line.text = TownView.NO_CLOCK_LINE
		else:
			var line := String(view.get("line", ""))
			var tip := line
			if tip.is_empty() and has_event:
				tip = String(event_here.get("line", ""))
			elif tip.is_empty() and bool(view.get("resting", false)):
				tip = (
					"Resting: health "
					+ str(int(view.get("health", 0)))
					+ " of "
					+ str(int(view.get("health_max", 0)))
					+ "."
				)
			elif tip.is_empty():
				var hint: String = _town.service_hint()
				if not hint.is_empty():
					tip = hint
				elif String(view.get("map", "")) in ["wild", "wood", "shore"]:
					tip = (
						"PLACEHOLDER: Click the ground to walk. "
						+ "Type fight creature next to a wild creature. "
						+ "Step on an exit to travel. "
						+ "Type fight <name> to challenge a nearby player."
					)
				else:
					tip = (
						"PLACEHOLDER: Click the ground to walk. Press E on the marked tile for the chapter. "
						+ "Press F next to the training partner for a fight. "
						+ "Press J to join an event here. "
						+ "Type fight <name> to challenge a nearby player."
					)
			var challenge_text := challenge_line()
			if not challenge_text.is_empty():
				tip = (
					challenge_text
					if line.is_empty()
					else tip + " " + challenge_text
				)
			_town_line.text = _town.clock_line() + ". " + tip
	_title.text = String(view.get("title", ""))
	_text.text = String(view.get("text", ""))
	var line := String(view.get("check_line", ""))
	if not line.is_empty():
		_text.text += "\n\n" + line
	var offer: Dictionary = view.get("offer", {})
	_offer.text = ""
	if not offer.is_empty():
		_offer.text = String(offer.get("hint", "")) + "\nCost: " + String(offer.get("cost", ""))
	var sheet_items: Dictionary = items.duplicate()
	var training_now: Variant = view.get("training", null)
	if typeof(training_now) == TYPE_DICTIONARY:
		var defs_raw: Variant = (training_now as Dictionary).get("items", null)
		if typeof(defs_raw) == TYPE_DICTIONARY:
			for def_key: Variant in (defs_raw as Dictionary):
				var def_entry: Variant = (defs_raw as Dictionary)[def_key]
				if typeof(def_entry) == TYPE_DICTIONARY and not sheet_items.has(String(def_key)):
					sheet_items[String(def_key)] = (def_entry as Dictionary).duplicate(true)
	_sheet.show_party(
		view.get("party", {}),
		roles,
		sheet_items,
		traits,
		String(view.get("role", "")),
		skills,
		view.get("skills", {})
	)
	_reflection.show_journal(view.get("journal", []), traits)
	_status.text = _status_line()
	_clear()
	for button: Dictionary in view.get("buttons", []):
		_add_button(
			String(button.get("label", "")),
			String(button.get("action", "")),
			button.get("payload", {}),
			bool(button.get("disabled", false))
		)
	if settings != null:
		UiStyle.apply_tree(self, settings.values)


func _show_command_ui(show_it: bool) -> void:
	if _command != null:
		_command.visible = show_it
	if _command_status != null:
		_command_status.visible = show_it
	if _talk_line != null:
		_talk_line.visible = show_it
	if _trade_label != null:
		_trade_label.visible = show_it


## The plain line for the viewing player's own wallet and the current shop
## stock, built only from the server view fields. Empty until a valid view has
## both fields. It never reads another player's wallet.
func shop_panel_text() -> String:
	var shop_raw: Variant = view.get("shop", null)
	if typeof(shop_raw) != TYPE_DICTIONARY:
		return ""
	var shop: Dictionary = shop_raw
	for key: String in ["currency", "stock", "max_stock"]:
		if not shop.has(key):
			return ""
	if typeof(shop.get("currency", null)) != TYPE_STRING:
		return ""
	var stock_raw: Variant = shop.get("stock", null)
	var max_raw: Variant = shop.get("max_stock", null)
	if (
		(typeof(stock_raw) != TYPE_INT and typeof(stock_raw) != TYPE_FLOAT)
		or (typeof(max_raw) != TYPE_INT and typeof(max_raw) != TYPE_FLOAT)
	):
		return ""
	var wallet_raw: Variant = view.get("wallet", null)
	if typeof(wallet_raw) == TYPE_NIL:
		wallet_raw = shop.get("wallet", null)
	if typeof(wallet_raw) != TYPE_INT and typeof(wallet_raw) != TYPE_FLOAT:
		return ""
	var currency := String(shop.get("currency", ""))
	var wallet := int(wallet_raw)
	var stock := int(stock_raw)
	var maximum := int(max_raw)
	if currency.is_empty() or wallet < 0 or stock < 0 or maximum < 0 or stock > maximum:
		return ""
	return (
		"Wallet: "
		+ str(wallet)
		+ " "
		+ currency
		+ ". Shop stock: "
		+ str(stock)
		+ " of "
		+ str(maximum)
		+ "."
	)


func _status_line() -> String:
	var parts := PackedStringArray()
	parts.append("You are " + String(view.get("role", "")) + ".")
	var turn := String(view.get("turn", ""))
	if not turn.is_empty():
		parts.append("Turn: " + turn + ".")
	var here := String(view.get("players", ""))
	if not here.is_empty():
		parts.append("Here: " + here + ".")
	if view.has("health") and view.has("health_max"):
		parts.append(
			"Health: " + str(int(view.get("health", 0))) + " of " + str(int(view.get("health_max", 0))) + "."
		)
	if bool(view.get("resting", false)):
		parts.append("Resting.")
	if bool(view.get("finished", false)):
		parts.append("End of chapter.")
	return " ".join(parts)


func _add_button(label: String, action: String, payload: Dictionary, disabled: bool) -> void:
	var button := Button.new()
	button.text = label
	button.disabled = disabled
	button.custom_minimum_size = Vector2(0, 44)
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.add_theme_font_size_override("font_size", 18)
	button.pressed.connect(send.bind(action, payload))
	_buttons.add_child(button)


func _clear() -> void:
	for child: Node in _buttons.get_children():
		_buttons.remove_child(child)
		child.queue_free()


func _input(event: InputEvent) -> void:
	if controls != null:
		controls.note_event(event)


func _on_device_changed(_device: String) -> void:
	_refresh_device_line()


func _refresh_device_line() -> void:
	if _device_line != null and controls != null:
		_device_line.text = controls.device_line_text()


## The plain map line shown by the Map action. It reads only the view fields.
func map_panel_text() -> String:
	var map_id := String(view.get("map", ""))
	if map_id.is_empty():
		map_id = "town"
	var map_name := String(view.get("map_name", ""))
	if map_name.is_empty():
		map_name = map_id
	var line := "Map: " + map_name + " (" + map_id + ")."
	var you_raw: Variant = view.get("you", null)
	if typeof(you_raw) == TYPE_DICTIONARY:
		var you: Dictionary = you_raw
		if typeof(you.get("x", null)) == TYPE_INT and typeof(you.get("y", null)) == TYPE_INT:
			line += " You are at " + str(int(you.get("x", 0))) + ", " + str(int(you.get("y", 0))) + "."
	var exits_raw: Variant = view.get("exits", null)
	if typeof(exits_raw) == TYPE_ARRAY and not (exits_raw as Array).is_empty():
		var parts := PackedStringArray()
		for raw_entry: Variant in exits_raw:
			if typeof(raw_entry) != TYPE_DICTIONARY:
				continue
			var entry: Dictionary = raw_entry
			var to_id := String(entry.get("to", ""))
			var to_name := String(entry.get("to_name", to_id))
			if to_name.is_empty():
				to_name = to_id
			parts.append(
				to_name
				+ " at "
				+ str(int(entry.get("x", 0)))
				+ ", "
				+ str(int(entry.get("y", 0)))
			)
		if not parts.is_empty():
			line += " Exits: " + "; ".join(parts) + "."
	var near_raw: Variant = view.get("interactives", null)
	if typeof(near_raw) == TYPE_ARRAY and not (near_raw as Array).is_empty():
		var near_parts := PackedStringArray()
		for raw_entry: Variant in near_raw:
			if typeof(raw_entry) != TYPE_DICTIONARY:
				continue
			var entry: Dictionary = raw_entry
			var label := String(entry.get("label", ""))
			if label.is_empty():
				continue
			var state := String(entry.get("state", ""))
			near_parts.append(label + (" (" + state + ")" if not state.is_empty() else ""))
		if not near_parts.is_empty():
			line += " Nearby: " + "; ".join(near_parts) + "."
	return line


func input_device_text() -> String:
	if controls != null:
		return controls.device_line_text()
	return _device_line.text if _device_line != null else ""


func options_open() -> bool:
	return _options != null and _options.is_open()


func manual_open() -> bool:
	return _manual_panel != null and _manual_panel.is_open()


## Builds the manual only when a player opens it, so headless test clients do
## not pay for the manual text nodes.
func _ensure_manual_panel():
	if _manual_panel == null:
		_manual_panel = ManualScene.instantiate()
		_manual_panel.name = "ManualPanel"
		add_child(_manual_panel)
		_manual_panel.setup(controls, settings)
	return _manual_panel


func _control_contexts() -> Array:
	if _options != null and _options.is_open():
		return ["menu"]
	if _fight != null and _fight.visible:
		return ["fight"]
	if town_visible():
		return ["town"]
	return ["menu"]


func _unhandled_input(event: InputEvent) -> void:
	if controls == null:
		return
	if _manual_panel != null and _manual_panel.is_open():
		return
	controls.note_event(event)
	if _options != null and _options.is_open():
		var menu_action: String = controls.action_for_event(event, ["menu"])
		if menu_action == "options" or menu_action == "cancel":
			_options.close()
			get_viewport().set_input_as_handled()
		return
	if _attack_pending and controls.release_for_event(event) == "attack":
		finish_attack_press(_input_clock_ms - _attack_press_ms)
		get_viewport().set_input_as_handled()
		return
	var action: String = controls.action_for_event(event, _control_contexts())
	if action.is_empty():
		return
	if _handle_control_action(action, event):
		get_viewport().set_input_as_handled()


## Quick press is a light strike, held press is a heavy strike. The threshold
## is a client input choice only; the server owns the hit, miss and harm.
static func training_beat_for_press(elapsed_ms: int) -> String:
	return "heavy" if elapsed_ms >= TRAINING_HEAVY_HOLD_MS else "light"


func _training_target_here() -> Dictionary:
	if not _world_visible() or _world3d == null:
		return {}
	return _world3d.training_target_in_reach()


## Ends a held attack press and sends the chosen beat to the server. The
## elapsed hold time is in milliseconds from the engine delta clock. A quick
## press sends light, a held press sends heavy. Any error leaves it to the
## server to refuse with a plain line.
func finish_attack_press(elapsed_ms: float) -> bool:
	if not _attack_pending:
		return false
	_attack_pending = false
	var beat := training_beat_for_press(int(elapsed_ms))
	var target_id := _attack_target
	if target_id.is_empty():
		var target: Dictionary = _training_target_here()
		target_id = String(target.get("id", ""))
	if target_id.is_empty():
		return false
	send("training_strike", {"beat": beat, "target": target_id})
	return true


func _handle_control_action(action: String, event: InputEvent) -> bool:
	if action == "options":
		if _options == null:
			return false
		_options.open()
		return true
	if action == "manual":
		_ensure_manual_panel().open()
		return true
	if town_visible():
		return _handle_town_action(action, event)
	if _fight != null and _fight.visible:
		return _handle_fight_action(action)
	return _handle_menu_action(action)


func _handle_town_action(action: String, event: InputEvent) -> bool:
	match action:
		"move_up":
			return _walk_step(Vector2i(0, -1))
		"move_down":
			return _walk_step(Vector2i(0, 1))
		"move_left":
			return _walk_step(Vector2i(-1, 0))
		"move_right":
			return _walk_step(Vector2i(1, 0))
		"interact":
			if _world_visible() and _world3d != null:
				var interaction: Dictionary = _world3d.current_interaction()
				if not interaction.is_empty():
					if String(interaction.get("kind", "")) == "forge":
						_open_weapon_panel("forge")
						return true
					if String(interaction.get("kind", "")) == "pet_house":
						_open_pet_panel("pets")
						return true
					if String(interaction.get("kind", "")) == "magic_site":
						_open_magic_panel("ways")
						return true
					send(
						String(interaction.get("action", "")),
						interaction.get("payload", {})
					)
					return true
			send("press", {})
			return true
		"pick":
			var sweep_target := _training_target_here()
			if not sweep_target.is_empty():
				send("training_strike", {"beat": "sweep", "target": String(sweep_target.get("id", ""))})
				return true
			if event is InputEventMouseButton:
				return false
			send("press", {})
			return true
		"attack":
			var held_target := _training_target_here()
			if not held_target.is_empty():
				_attack_pending = true
				_attack_press_ms = _input_clock_ms
				_attack_target = String(held_target.get("id", ""))
				return true
			_attack_pending = false
			send("start_fight", {})
			return true
		"talk":
			_focus_command(true)
			return true
		"chat":
			_focus_command(false)
			return true
		"inventory":
			_toggle_bag()
			return true
		"character":
			_open_character()
			return true
		"map":
			_toggle_map()
			return true
		"shop":
			send("shop", {})
			return true
		"bank":
			send("bank", {})
			return true
		"work":
			send("work", {})
			return true
		"rest":
			send("rest", {})
			return true
		"join_event":
			send("join_event", {})
			return true
		"cancel":
			_on_town_cancel()
			return true
	return false


func _handle_fight_action(action: String) -> bool:
	if action.begins_with("fight_move_"):
		var number := int(action.trim_prefix("fight_move_"))
		return _fight.trigger_number(number)
	if action == "fight_parry":
		return _fight.try_parry()
	if action == "confirm":
		return _fight.trigger_number(1)
	if action == "cancel":
		_on_fight_close()
		return true
	return false


## Opens the forge and weapon panel on the requested tab and asks the server
## for the current weapons view. The panel reads every line from that view.
func _open_weapon_panel(tab_name := "forge") -> void:
	if _weapon_panel == null:
		return
	_weapon_panel.open(tab_name)
	if _world3d != null and is_instance_valid(_world3d):
		_world3d.set_prompt_suppressed(true)
	send("weapons", {})


func _on_weapon_panel_visibility_changed() -> void:
	if _world3d == null or not is_instance_valid(_world3d):
		return
	_world3d.set_prompt_suppressed(
		(_weapon_panel != null and _weapon_panel.visible)
		or (_pet_panel != null and _pet_panel.visible)
		or (_magic_panel != null and _magic_panel.visible)
	)


func weapon_panel():
	return _weapon_panel


## Opens the pet panel on the requested tab and asks the server for the pets
## view. The panel reads every line from that view.
func _open_pet_panel(tab_name := "pets") -> void:
	if _pet_panel == null:
		return
	_pet_panel.open(tab_name)
	if _world3d != null and is_instance_valid(_world3d):
		_world3d.set_prompt_suppressed(true)
	send("pets", {})


func _on_pet_panel_visibility_changed() -> void:
	if _world3d == null or not is_instance_valid(_world3d):
		return
	_world3d.set_prompt_suppressed(
		(_pet_panel != null and _pet_panel.visible)
		or (_weapon_panel != null and _weapon_panel.visible)
		or (_magic_panel != null and _magic_panel.visible)
	)


func pet_panel():
	return _pet_panel


## Opens the magic panel on the requested tab and asks the server for the
## magic view. The panel reads every line from that view.
func _open_magic_panel(tab_name := "ways") -> void:
	if _magic_panel == null:
		return
	_magic_panel.open(tab_name)
	if _world3d != null and is_instance_valid(_world3d):
		_world3d.set_prompt_suppressed(true)
	send("magic", {})


func _on_magic_panel_visibility_changed() -> void:
	if _world3d == null or not is_instance_valid(_world3d):
		return
	_world3d.set_prompt_suppressed(
		(_magic_panel != null and _magic_panel.visible)
		or (_pet_panel != null and _pet_panel.visible)
		or (_weapon_panel != null and _weapon_panel.visible)
	)


func magic_panel():
	return _magic_panel


func _handle_menu_action(action: String) -> bool:
	if action == "cancel" and _game.visible:
		send("close", {})
		return true
	return false


func _walk_step(step: Vector2i) -> bool:
	var tile := Vector2i(-1, -1)
	var you_raw: Variant = view.get("you", null)
	if typeof(you_raw) == TYPE_DICTIONARY:
		var you: Dictionary = you_raw
		tile = Vector2i(int(you.get("x", -1)), int(you.get("y", -1)))
	if tile.x < 0 or tile.y < 0:
		tile = _town.you
	if tile.x < 0 or tile.y < 0:
		return false
	var target := tile + step
	send("walk", {"to": {"x": target.x, "y": target.y}})
	return true


func _focus_command(talk_mode: bool) -> void:
	if _command == null:
		return
	_command.show()
	if talk_mode and _command.text.strip_edges().is_empty():
		_command.text = "say "
	_command.grab_focus()
	if talk_mode:
		_command.caret_column = _command.text.length()


func _toggle_bag() -> void:
	_sheet_hidden = not _sheet_hidden
	if _sheet != null:
		_sheet.visible = not _fight.visible and not _sheet_hidden


func _open_character() -> void:
	_sheet_hidden = false
	if _sheet != null:
		_sheet.visible = not _fight.visible
	send("skills", {})


func _toggle_map() -> void:
	_map_open = not _map_open
	if _map_line != null:
		_map_line.text = map_panel_text()
		_map_line.visible = _map_open and town_visible()



func _on_fight_pick(id: String) -> void:
	send("fight_pick", {"id": id})


func _on_fight_move(id: String, parts: Dictionary) -> void:
	if id.begins_with("move:") and not parts.is_empty():
		send("fight_move", {"id": id, "parts": parts})
	else:
		send("fight_move", {"id": id})


func _on_fight_ring(choice: String) -> void:
	send("fight_ring", {"choice": choice})


func _on_fight_press() -> void:
	send("fight_press", {})


func _on_fight_tick() -> void:
	# The server runs the fight clock on its fixed tick. The client sends no tick.
	pass


func _on_fight_close() -> void:
	send("fight_close", {})


func _on_town_clicked(tile: Vector2i) -> void:
	send("walk", {"to": {"x": tile.x, "y": tile.y}})


func _on_town_cancel() -> void:
	send("stop", {})


func _on_log_in() -> void:
	send("login", {"email": _email.text, "password": _password.text})


func _on_make_account() -> void:
	send(
		"create_account",
		{"email": _email.text, "password": _password.text, "invite": _invite.text},
	)


func _on_forgot() -> void:
	_login_form.hide()
	_forgot.hide()
	_reset_form.show()
	_login_status.text = "Type the character name, then ask for a reset token."


func _on_back_to_login() -> void:
	_login_form.show()
	_forgot.show()
	_reset_form.hide()
	_login_status.text = ""


func _on_send_reset() -> void:
	send("request_reset", {"name": _reset_name.text, "email": _reset_email.text})


func _on_reset() -> void:
	if _reset_password.text != _reset_pw2.text:
		_login_status.text = "The two passwords do not match."
		return
	send("reset_password", {"token": _reset_token.text, "password": _reset_password.text})


func _on_make_character() -> void:
	send("create_character", {"name": _new_name.text})


func _on_save_email() -> void:
	var id := _character_id_by_name(_email_name.text)
	if id.is_empty():
		_character_status.text = "No character with that name."
		return
	send("set_email", {"character": id, "email": _email_value.text})


func _on_rename_character() -> void:
	var id := _character_id_by_name(_rename_name.text)
	if id.is_empty():
		_character_status.text = "No character with that name."
		return
	send("rename_character", {"character": id, "name": _rename_to.text})


func _on_delete_character() -> void:
	var id := _character_id_by_name(_delete_name.text)
	if id.is_empty():
		_character_status.text = "No character with that name."
		return
	send("delete_character", {"character": id})


func _on_change_password() -> void:
	if _new_pw.text != _new_pw2.text:
		_character_status.text = "The two passwords do not match."
		return
	send("change_password", {"current": _current_pw.text, "password": _new_pw.text})


func _on_change_account_email() -> void:
	send("change_account_email", {"password": _account_pw.text, "email": _account_email.text})


func _on_confirm_email_change() -> void:
	send("confirm_email_change", {"token": _confirm_email.text})


func _on_delete_account() -> void:
	send("delete_account", {"password": _account_pw.text})


func _on_event_pressed() -> void:
	send("join_event", {})


func _on_log_out() -> void:
	send("logout", {})


func _character_id_by_name(name: String) -> String:
	var wanted := name.strip_edges().to_lower()
	for entry: Dictionary in characters:
		if String(entry.get("name", "")).to_lower() == wanted:
			return String(entry.get("id", ""))
	return ""


func _clear_secrets() -> void:
	_password.text = ""
	_invite.text = ""
	_reset_token.text = ""
	_reset_password.text = ""
	_reset_pw2.text = ""
	_current_pw.text = ""
	_new_pw.text = ""
	_new_pw2.text = ""
	_account_pw.text = ""
	_confirm_email.text = ""


func _on_connected() -> void:
	_net.hello.rpc_id(1, "", NetScript.PROTOCOL_VERSION)
	_login_status.text = "Connected. Log in."


func _on_failed() -> void:
	_show_login()
	_clear_secrets()
	_login_status.text = "The server did not answer at " + address + "."


## A closed server sends the player back to the login page and clears every
## typed secret, so nothing stays on screen after the connection is gone.
func _on_disconnected() -> void:
	_show_login()
	_clear_secrets()
	_login_status.text = "The server closed the connection. Start the client again."


func _arg(prefix: String, fallback: String) -> String:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(prefix):
			return arg.trim_prefix(prefix)
	return fallback
