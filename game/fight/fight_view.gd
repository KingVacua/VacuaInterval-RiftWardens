extends Control
## The fight scene. It shows the picture made by FightDraw from the server's
## state, the numbers the server sent, the log, and one button per action.
## A button that cannot work is greyed out with its reason in one line.
##
## The scene never rolls, never adds a bonus and never decides a result. The
## client and the solo town send an action id and show the state that comes
## back. Every colour in the picture and the picture's HUD comes from the
## palette through FightDraw.

signal action(id: String)
signal closed

const FightDraw := preload("res://fight/fight_draw.gd")

var state: Dictionary = {}

@onready var _picture: TextureRect = $Picture
@onready var _title: Label = $Panel/Margin/Rows/Title
@onready var _status: Label = $Panel/Margin/Rows/Status
@onready var _result: Label = $Panel/Margin/Rows/Result
@onready var _log: Label = $Panel/Margin/Rows/Scroll/Log
@onready var _buttons: GridContainer = $Panel/Margin/Rows/Buttons
@onready var _back: Button = $Panel/Margin/Rows/Back


func _ready() -> void:
	_back.pressed.connect(func() -> void: closed.emit())


## Shows one state from Fight.state_for. The server sends this state.
func show_state(new_state: Dictionary) -> void:
	state = new_state
	if not is_node_ready():
		return
	var draw := FightDraw.new()
	_picture.texture = ImageTexture.create_from_image(draw.render(state))
	_title.text = "PLACEHOLDER: Fight"
	var left: Dictionary = state.get("fighters", {}).get("left", {})
	var right: Dictionary = state.get("fighters", {}).get("right", {})
	_status.text = _status_text(state, left, right)
	_result.text = _result_text(state)
	_log.text = "\n".join(PackedStringArray(state.get("log", [])))
	_back.visible = bool(state.get("finished", false))
	_clear_buttons()
	for button: Dictionary in state.get("buttons", []):
		var text := String(button.get("label", ""))
		if bool(button.get("disabled", false)):
			var reason := String(button.get("reason", ""))
			if not reason.is_empty():
				text += " - " + reason
		var node := Button.new()
		node.text = text
		node.disabled = bool(button.get("disabled", false))
		node.custom_minimum_size = Vector2(0, 34)
		node.add_theme_font_size_override("font_size", 13)
		node.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var action_id := String(button.get("id", ""))
		node.pressed.connect(func() -> void: action.emit(action_id))
		_buttons.add_child(node)


func button_texts() -> Array:
	var out: Array = []
	for child: Node in _buttons.get_children():
		var button := child as Button
		if button != null:
			out.append(button.text)
	return out


func log_text() -> String:
	return _log.text


func _status_text(state: Dictionary, left: Dictionary, right: Dictionary) -> String:
	var you: Dictionary = left
	var foe: Dictionary = right
	if String(state.get("you", "left")) == "right":
		you = right
		foe = left
	return (
		(
			"PLACEHOLDER: Round %d of %d. Distance %d (%s).\n"
			+ "%s: health %d of %d, poise %d of %d.\n"
			+ "%s: health %d of %d, poise %d of %d."
		)
		% [
			int(state.get("round", 1)),
			int(state.get("max_rounds", 20)),
			int(state.get("distance", 0)),
			String(state.get("band", "close")),
			String(you.get("name", "")),
			int(you.get("health", 0)),
			int(you.get("health_max", 10)),
			int(you.get("poise", 0)),
			int(you.get("poise_max", 6)),
			String(foe.get("name", "")),
			int(foe.get("health", 0)),
			int(foe.get("health_max", 10)),
			int(foe.get("poise", 0)),
			int(foe.get("poise_max", 6)),
		]
	)


func _result_text(state: Dictionary) -> String:
	if not bool(state.get("finished", false)):
		return ""
	var result: Dictionary = state.get("result", {})
	var winner := String(result.get("winner", ""))
	var line := "PLACEHOLDER: The fight is a draw."
	if not winner.is_empty():
		if winner == String(state.get("you", "left")):
			line = "PLACEHOLDER: You win."
		else:
			line = "PLACEHOLDER: You lose."
	if String(result.get("reason", "")) == "rounds":
		line += " PLACEHOLDER: The fight ends after 20 rounds."
	else:
		line += " PLACEHOLDER: The fight ends at 0 health."
	return line


func _clear_buttons() -> void:
	for child: Node in _buttons.get_children():
		_buttons.remove_child(child)
		child.queue_free()
