extends Control
## The thin client. It draws what the server says and asks for what the player
## wants. It never rolls a die, never adds a bonus and never decides a pass or a
## fail: the server does all of that and sends the result back.
##
##   godot --path game -- --connect=127.0.0.1:7777 --name=Jermont
##
## The name is how a player comes back to the same character after a drop.

const Rules := preload("res://rpg/rules.gd")
const Method := preload("res://rpg/method.gd")
const Skills := preload("res://rpg/skills.gd")

@export var address := ""
@export var player_name := "player"
@export var port := 7777

## The last view the server sent. Nothing here is computed.
var view: Dictionary = {}
## The client's own message counter. The server ignores a repeat.
var seq := 0
## A test sets this to reach a server in the same process. Empty in a real run.
var link: Callable

var roles: Array = []
var items: Dictionary = {}
var traits: Dictionary = {}
var skills: Dictionary = {}

@onready var _net: Node = $Net
@onready var _title: Label = $Margin/Rows/Main/Title
@onready var _text: Label = $Margin/Rows/Main/Text
@onready var _offer: Label = $Margin/Rows/Main/Offer
@onready var _buttons: VBoxContainer = $Margin/Rows/Main/Buttons
@onready var _status: Label = $Margin/Rows/Main/Status
@onready var _sheet: Control = $Margin/Rows/Sheet
@onready var _reflection: Control = $Margin/Rows/Main/Reflection


func _ready() -> void:
	roles = Rules.load_roles()
	items = Rules.load_items()
	traits = Method.load_traits()
	skills = Skills.load_skills()
	_net.view_received.connect(receive_view)
	address = _arg("--connect=", address)
	player_name = _arg("--name=", player_name)
	if address.is_empty():
		return
	var parts := address.split(":")
	if parts.size() > 1:
		port = int(parts[1])
	var peer := ENetMultiplayerPeer.new()
	var err: Error = peer.create_client(parts[0], port)
	if err != OK:
		_status.text = "Cannot reach the server at " + address + "."
		return
	multiplayer.multiplayer_peer = peer
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_failed)
	multiplayer.server_disconnected.connect(_on_disconnected)
	_status.text = "Connecting to " + address + "..."


## Sends one request. The server decides what it means.
func send(action: String, payload: Dictionary) -> void:
	seq += 1
	if link.is_valid():
		link.call({"action": action, "payload": payload, "seq": seq})
		return
	if multiplayer.has_multiplayer_peer():
		_net.submit.rpc_id(1, action, payload, seq)


## Draws one view. The server sends it after every change.
func receive_view(data: Dictionary) -> void:
	view = data
	if is_inside_tree():
		_show_view()


func reflection_text() -> String:
	return _reflection.text_now()


func _show_view() -> void:
	if view.is_empty():
		return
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


func _on_connected() -> void:
	_status.text = "Connected. Waiting for the world."
	_net.hello.rpc_id(1, player_name)


func _on_failed() -> void:
	_status.text = "The server did not answer at " + address + "."


func _on_disconnected() -> void:
	_status.text = "The server closed the connection. Start the client again with the same name."


func _arg(prefix: String, fallback: String) -> String:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(prefix):
			return arg.trim_prefix(prefix)
	return fallback
