extends Control
## The offer, private to one player's screen. One hint line, the cost, take it or
## let it pass. No numbers, no comparison table.

signal taken(replace_id: String)
signal passed

const Method := preload("res://rpg/method.gd")

@onready var _hint: Label = $Center/Panel/Margin/Rows/Hint
@onready var _cost: Label = $Center/Panel/Margin/Rows/Cost
@onready var _choices: VBoxContainer = $Center/Panel/Margin/Rows/Choices
@onready var _note: Label = $Center/Panel/Margin/Rows/Note


func show_offer(pending: Dictionary, traits: Dictionary, character: Dictionary) -> void:
	var entry: Dictionary = traits.get(String(pending.get("id", "")), {})
	if entry.is_empty():
		hide()
		return
	_hint.text = String(entry.get("hint", ""))
	_cost.text = "Cost: " + Method.cost_text(entry.get("cost", {}))
	_note.text = ""
	_clear()
	var kind := String(entry.get("kind", ""))
	if Method.slot_full(character, kind):
		for id: String in character.get(Method.list_for(kind), []):
			var held: Dictionary = traits.get(id, {})
			_add_button("Take it, release " + String(held.get("name", id)), taken.emit.bind(id))
	else:
		_add_button("Take it", taken.emit.bind(""))
	_add_button("Let it pass", passed.emit)
	show()


func show_note(text: String) -> void:
	_note.text = text


func _add_button(label: String, on_press: Callable) -> void:
	var button := Button.new()
	button.text = label
	button.custom_minimum_size = Vector2(0, 44)
	button.add_theme_font_size_override("font_size", 18)
	button.pressed.connect(on_press)
	_choices.add_child(button)


func _clear() -> void:
	for child: Node in _choices.get_children():
		_choices.remove_child(child)
		child.queue_free()
