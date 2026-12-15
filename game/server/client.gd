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
## In the world a click on the ground sends `walk` with a tile and nothing else.
## The server checks the tile, moves the character and sends every position.
## Pressing E on the marked tile opens the chapter page for this player.
##
## Solo play never loads this scene: game/main.gd opens it only with --connect=.

const Rules := preload("res://rpg/rules.gd")
const Method := preload("res://rpg/method.gd")
const Skills := preload("res://rpg/skills.gd")

@export var address := ""
@export var port := 7777

## The last view the server sent. Nothing here is computed.
var view: Dictionary = {}
## The client's own message counter. The server ignores a repeat.
var seq := 0
## A test sets this to reach a server in the same process. Empty in a real run.
var link: Callable
## The last answer to a login, a new account, a new character or a seat.
var login_result: Dictionary = {}
## The characters this account holds, as the server sent them.
var characters: Array = []

var roles: Array = []
var items: Dictionary = {}
var traits: Dictionary = {}
var skills: Dictionary = {}

@onready var _net: Node = $Net
@onready var _login: VBoxContainer = $Margin/Rows/Main/Login
@onready var _email: LineEdit = $Margin/Rows/Main/Login/Email
@onready var _password: LineEdit = $Margin/Rows/Main/Login/Password
@onready var _log_in: Button = $Margin/Rows/Main/Login/LogIn
@onready var _make_account: Button = $Margin/Rows/Main/Login/CreateAccount
@onready var _reset_name: LineEdit = $Margin/Rows/Main/Login/ResetName
@onready var _reset_email: LineEdit = $Margin/Rows/Main/Login/ResetEmail
@onready var _forgot: Button = $Margin/Rows/Main/Login/Forgot
@onready var _reset_token: LineEdit = $Margin/Rows/Main/Login/ResetToken
@onready var _reset_password: LineEdit = $Margin/Rows/Main/Login/ResetPassword
@onready var _reset: Button = $Margin/Rows/Main/Login/Reset
@onready var _login_status: Label = $Margin/Rows/Main/Login/LoginStatus
@onready var _characters: VBoxContainer = $Margin/Rows/Main/Characters
@onready var _list: VBoxContainer = $Margin/Rows/Main/Characters/List
@onready var _new_name: LineEdit = $Margin/Rows/Main/Characters/Name
@onready var _make_character: Button = $Margin/Rows/Main/Characters/CreateCharacter
@onready var _email_name: LineEdit = $Margin/Rows/Main/Characters/EmailName
@onready var _email_value: LineEdit = $Margin/Rows/Main/Characters/Email
@onready var _save_email: Button = $Margin/Rows/Main/Characters/SaveEmail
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
@onready var _back: Button = $Margin/Rows/Main/Game/Back
@onready var _fight = $Margin/Rows/Main/Fight


func _ready() -> void:
	roles = Rules.load_roles()
	items = Rules.load_items()
	traits = Method.load_traits()
	skills = Skills.load_skills()
	_net.view_received.connect(receive_view)
	_net.login_received.connect(receive_login)
	_log_in.pressed.connect(_on_log_in)
	_make_account.pressed.connect(_on_make_account)
	_forgot.pressed.connect(_on_forgot)
	_reset.pressed.connect(_on_reset)
	_make_character.pressed.connect(_on_make_character)
	_save_email.pressed.connect(_on_save_email)
	_town.clicked.connect(_on_town_clicked)
	_town.cancelled.connect(_on_town_cancel)
	_back.pressed.connect(send.bind("close", {}))
	_fight.picked.connect(_on_fight_pick)
	_fight.moved.connect(_on_fight_move)
	_fight.pressed.connect(_on_fight_press)
	_fight.ticked.connect(_on_fight_tick)
	_fight.closed.connect(_on_fight_close)
	_town.load_town()
	_show_login()
	address = _arg("--connect=", address)
	if address.is_empty():
		return
	var parts := address.split(":")
	if parts.size() > 1:
		port = int(parts[1])
	var peer := ENetMultiplayerPeer.new()
	var err: Error = peer.create_client(parts[0], port)
	if err != OK:
		_login_status.text = "Cannot reach the server at " + address + "."
		return
	multiplayer.multiplayer_peer = peer
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_failed)
	multiplayer.server_disconnected.connect(_on_disconnected)
	_login_status.text = "Connecting to " + address + "..."


## Sends one request. The server decides what it means.
func send(action: String, payload: Dictionary) -> void:
	seq += 1
	if link.is_valid():
		link.call({"action": action, "payload": payload, "seq": seq})
		return
	if multiplayer.has_multiplayer_peer():
		_net.submit.rpc_id(1, action, payload, seq)


## The answer to a login, a new account, a new character or a seat request.
func receive_login(result: Dictionary) -> void:
	login_result = result
	if bool(result.get("reset", false)):
		_show_login()
		_login_status.text = String(result.get("line", ""))
		return
	if not bool(result.get("ok", false)):
		var line := String(result.get("line", "The server said no."))
		if _characters.visible:
			_character_status.text = line
		else:
			_login_status.text = line
		return
	characters = result.get("characters", [])
	var view_now: Dictionary = result.get("view", {})
	if not view_now.is_empty():
		receive_view(view_now)
		return
	_show_characters()
	var line := String(result.get("line", ""))
	if not line.is_empty():
		_character_status.text = line


## Draws one view. The server sends it after every change.
func receive_view(data: Dictionary) -> void:
	view = data
	# A resumed character keeps its own counter, so this client carries on from
	# the number the server holds. A repeat is still a repeat.
	seq = maxi(seq, int(data.get("seq", 0)))
	if is_inside_tree():
		_show_game()
		_show_view()


func login_visible() -> bool:
	return _login.visible


## True once the client has left the login page: the town or the chapter page.
func game_visible() -> bool:
	return _game.visible or _town.visible


## True when the chapter page is the one on screen, not the town.
func page_visible() -> bool:
	return _game.visible and not _town.visible


func town_visible() -> bool:
	return _town.visible


## True when the fight scene is the one on screen.
func fight_visible() -> bool:
	return _fight.visible


func reflection_text() -> String:
	return _reflection.text_now()


func _show_login() -> void:
	_login.show()
	_characters.hide()
	_game.hide()
	_town.hide()
	_town_line.hide()
	_fight.hide()


func _show_characters() -> void:
	_login.hide()
	_characters.show()
	_game.hide()
	_town.hide()
	_town_line.hide()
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


func _show_game() -> void:
	_login.hide()
	_characters.hide()
	_town.show()


func _show_view() -> void:
	if view.is_empty():
		return
	var page := bool(view.get("page", false))
	var fight: Dictionary = view.get("fight", {})
	var in_fight := not fight.is_empty()
	_login.hide()
	_characters.hide()
	_fight.visible = in_fight
	_game.visible = page and not in_fight
	_town.visible = not page and not in_fight
	_town_line.visible = not page and not in_fight
	_sheet.visible = not in_fight
	if in_fight:
		_fight.show_state(fight)
		return
	_town.set_view(view)
	if not page:
		var line := String(view.get("line", ""))
		_town_line.text = (
			line
			if not line.is_empty()
			else (
				"PLACEHOLDER: Click the ground to walk. Press E on the marked tile for the chapter. "
				+ "Press F on the marked tile for a fight."
			)
		)
	_title.text = String(view.get("title", ""))
	_text.text = String(view.get("text", ""))
	var line := String(view.get("check_line", ""))
	if not line.is_empty():
		_text.text += "\n\n" + line
	var offer: Dictionary = view.get("offer", {})
	_offer.text = ""
	if not offer.is_empty():
		_offer.text = String(offer.get("hint", "")) + "\nCost: " + String(offer.get("cost", ""))
	_sheet.show_party(
		view.get("party", {}), roles, items, traits, String(view.get("role", "")), skills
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


func _status_line() -> String:
	var parts := PackedStringArray()
	parts.append("You are " + String(view.get("role", "")) + ".")
	var turn := String(view.get("turn", ""))
	if not turn.is_empty():
		parts.append("Turn: " + turn + ".")
	var here := String(view.get("players", ""))
	if not here.is_empty():
		parts.append("Here: " + here + ".")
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


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if event.keycode == KEY_E and _town.visible:
		send("press", {})
		get_viewport().set_input_as_handled()
	elif event.keycode == KEY_F and _town.visible:
		send("start_fight", {})
		get_viewport().set_input_as_handled()


func _on_fight_pick(id: String) -> void:
	send("fight_pick", {"id": id})


func _on_fight_move(id: String, parts: Dictionary) -> void:
	if id.begins_with("move:") and not parts.is_empty():
		send("fight_move", {"id": id, "parts": parts})
	else:
		send("fight_move", {"id": id})


func _on_fight_press() -> void:
	send("fight_press", {})


func _on_fight_tick() -> void:
	send("fight_tick", {})


func _on_fight_close() -> void:
	send("fight_close", {})


func _on_town_clicked(tile: Vector2i) -> void:
	send("walk", {"to": {"x": tile.x, "y": tile.y}})


func _on_town_cancel() -> void:
	send("stop", {})


func _on_log_in() -> void:
	send("login", {"email": _email.text, "password": _password.text})


func _on_make_account() -> void:
	send("create_account", {"email": _email.text, "password": _password.text})


func _on_forgot() -> void:
	send("request_reset", {"name": _reset_name.text, "email": _reset_email.text})


func _on_reset() -> void:
	send("reset_password", {"token": _reset_token.text, "password": _reset_password.text})


func _on_make_character() -> void:
	send("create_character", {"name": _new_name.text})


func _on_save_email() -> void:
	var wanted := _email_name.text.strip_edges().to_lower()
	for entry: Dictionary in characters:
		if String(entry.get("name", "")).to_lower() == wanted:
			send(
				"set_email", {"character": String(entry.get("id", "")), "email": _email_value.text}
			)
			return
	_character_status.text = "No character with that name."


func _on_connected() -> void:
	_login_status.text = "Connected. Log in."


func _on_failed() -> void:
	_login_status.text = "The server did not answer at " + address + "."


func _on_disconnected() -> void:
	_login_status.text = "The server closed the connection. Start the client again."


func _arg(prefix: String, fallback: String) -> String:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(prefix):
			return arg.trim_prefix(prefix)
	return fallback
