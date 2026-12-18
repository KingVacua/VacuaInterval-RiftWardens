extends PanelContainer
## The controls options panel. It lists every action from controls.gd with its
## plain name, description, keyboard or mouse binding and controller binding.
## A player can pick a binding, press the new key, mouse button or controller
## button, reset one action or reset all actions. If the new binding is already
## used by another action on the same screen, the panel warns and offers Replace
## or Cancel. Every change is saved by controls.gd at once.

const Controls := preload("res://controls/controls.gd")
const MENU_HINT := (
	"Pick a binding, then press a new key, mouse button or controller button. "
	+ "Escape cancels."
)

var controls
var _waiting_action := ""
var _waiting_device := ""
var _pending_binding: Dictionary = {}
var _conflict_action := ""
var _row_buttons: Dictionary = {}
var _focus_buttons: Array = []

@onready var _title: Label = $Margin/Rows/Title
@onready var _help: Label = $Margin/Rows/Help
@onready var _device_line: Label = $Margin/Rows/DeviceLine
@onready var _warning: HBoxContainer = $Margin/Rows/Warning
@onready var _warning_label: Label = $Margin/Rows/Warning/WarningLabel
@onready var _replace: Button = $Margin/Rows/Warning/Replace
@onready var _cancel_warning: Button = $Margin/Rows/Warning/CancelWarning
@onready var _scroll: ScrollContainer = $Margin/Rows/Scroll
@onready var _list: VBoxContainer = $Margin/Rows/Scroll/List
@onready var _status: Label = $Margin/Rows/Status
@onready var _reset_all_button: Button = $Margin/Rows/Footer/ResetAll
@onready var _close_button: Button = $Margin/Rows/Footer/Close


func _ready() -> void:
	_replace.pressed.connect(_on_replace)
	_cancel_warning.pressed.connect(_on_cancel_warning)
	_reset_all_button.pressed.connect(reset_all)
	_close_button.pressed.connect(close)
	visible = false
	if controls != null:
		refresh()


func setup(manager) -> void:
	if controls != null:
		if controls.changed.is_connected(_on_controls_changed):
			controls.changed.disconnect(_on_controls_changed)
		if controls.device_changed.is_connected(_on_device_changed):
			controls.device_changed.disconnect(_on_device_changed)
	controls = manager
	if controls != null:
		controls.changed.connect(_on_controls_changed)
		controls.device_changed.connect(_on_device_changed)
	if is_node_ready():
		refresh()


func open() -> void:
	visible = true
	refresh()
	if not _focus_buttons.is_empty():
		_focus_buttons[0].grab_focus()


func close() -> void:
	if not _waiting_action.is_empty():
		_clear_waiting()
	visible = false
	_hide_warning()


func toggle() -> void:
	if visible:
		close()
	else:
		open()


func is_open() -> bool:
	return visible


func _on_controls_changed() -> void:
	if visible:
		refresh()


func _on_device_changed(_device: String) -> void:
	if not is_node_ready():
		return
	_refresh_device_line()


func _refresh_device_line() -> void:
	if _device_line != null and controls != null:
		_device_line.text = controls.device_line_text()
	if _title != null:
		_title.text = "Controls and options"


func refresh() -> void:
	if not is_node_ready():
		return
	_refresh_device_line()
	_help.text = MENU_HINT
	if _list == null:
		return
	for child: Node in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	_row_buttons.clear()
	_focus_buttons.clear()
	var all_actions: Array = Controls.actions()
	for section: String in Controls.SECTION_ORDER:
		var section_actions: Array = []
		for action: Dictionary in all_actions:
			if String(action.get("section", "")) == section:
				section_actions.append(action)
		if section_actions.is_empty():
			continue
		var heading := Label.new()
		heading.text = section
		heading.add_theme_font_size_override("font_size", 19)
		_list.add_child(heading)
		for action: Dictionary in section_actions:
			_add_action_row(action)
	_focus_buttons.append(_reset_all_button)
	_focus_buttons.append(_close_button)


func _add_action_row(action: Dictionary) -> void:
	var action_id := String(action.get("id", ""))
	var row := HBoxContainer.new()
	row.name = "Row_" + action_id
	row.add_theme_constant_override("separation", 12)
	_list.add_child(row)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(words)
	var name_label := Label.new()
	name_label.text = String(action.get("name", action_id))
	name_label.add_theme_font_size_override("font_size", 15)
	words.add_child(name_label)
	var description := Label.new()
	description.text = String(action.get("description", ""))
	description.add_theme_font_size_override("font_size", 12)
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.add_child(description)
	var key_button := _binding_button(action_id, Controls.DEVICE_KEYBOARD)
	row.add_child(key_button)
	var pad_button := _binding_button(action_id, Controls.DEVICE_CONTROLLER)
	row.add_child(pad_button)
	var reset_button := Button.new()
	reset_button.name = "Reset_" + action_id
	reset_button.text = "Reset"
	reset_button.tooltip_text = "Reset " + String(action.get("name", action_id)) + " to its default"
	reset_button.custom_minimum_size = Vector2(92, 34)
	reset_button.pressed.connect(reset_action.bind(action_id))
	row.add_child(reset_button)
	_row_buttons[action_id] = {
		"keyboard": key_button,
		"controller": pad_button,
		"reset": reset_button,
	}
	_focus_buttons.append(key_button)
	_focus_buttons.append(pad_button)
	_focus_buttons.append(reset_button)
	_update_row(action_id)


func _binding_button(action_id: String, device: String) -> Button:
	var button := Button.new()
	button.name = ("Key_" if device == Controls.DEVICE_KEYBOARD else "Pad_") + action_id
	button.text = _binding_button_text(action_id, device)
	button.tooltip_text = "Change this binding by pressing a new key or button"
	button.custom_minimum_size = Vector2(190, 34)
	button.add_theme_font_size_override("font_size", 12)
	button.pressed.connect(begin_rebind.bind(action_id, device))
	return button


func _binding_button_text(action_id: String, device: String) -> String:
	if controls == null:
		return "Unbound"
	var prefix := "Keyboard: " if device == Controls.DEVICE_KEYBOARD else "Controller: "
	var text: String = controls.binding_text(action_id, device)
	return prefix + (text if not text.is_empty() else "Unbound")


func _update_row(action_id: String) -> void:
	if not _row_buttons.has(action_id) or controls == null:
		return
	_row_buttons[action_id]["keyboard"].text = _binding_button_text(
		action_id, Controls.DEVICE_KEYBOARD
	)
	_row_buttons[action_id]["controller"].text = _binding_button_text(
		action_id, Controls.DEVICE_CONTROLLER
	)


func binding_button(action_id: String, device: String) -> Button:
	if not _row_buttons.has(action_id):
		return null
	return _row_buttons[action_id].get(device, null)


func reset_button(action_id: String) -> Button:
	if not _row_buttons.has(action_id):
		return null
	return _row_buttons[action_id].get("reset", null)


func row_count() -> int:
	return _row_buttons.size()


func warning_visible() -> bool:
	return _warning.visible


func warning_text() -> String:
	return _warning_label.text


func waiting_action() -> String:
	return _waiting_action


func begin_rebind(action_id: String, device: String) -> void:
	if controls == null or Controls.action_def(action_id).is_empty():
		return
	if device != Controls.DEVICE_KEYBOARD and device != Controls.DEVICE_CONTROLLER:
		return
	if not _waiting_action.is_empty():
		_clear_waiting()
		refresh()
	_waiting_action = action_id
	_waiting_device = device
	_pending_binding = {}
	_conflict_action = ""
	_hide_warning()
	var button: Button = binding_button(action_id, device)
	if button != null:
		button.text = (
			"Press a key or click..."
			if device == Controls.DEVICE_KEYBOARD
			else "Press a controller button..."
		)
		button.grab_focus()
	_status.text = "Press a new binding for " + Controls.action_name(action_id) + "."


# gdlint: disable=max-returns
func _input(event: InputEvent) -> void:
	if not visible or controls == null:
		return
	if not _waiting_action.is_empty():
		if _is_escape_press(event):
			_status.text = "Change canceled."
			_clear_waiting()
			refresh()
			_mark_handled()
			return
		var binding: Dictionary = controls.binding_for_event(event, _waiting_device)
		if binding.is_empty():
			return
		_try_bind(binding)
		_mark_handled()
		return
	var action: String = controls.action_for_event(event, ["menu"])
	if action.is_empty():
		return
	if _warning.visible:
		if action == "cancel":
			_on_cancel_warning()
			_mark_handled()
		return
	if action == "cancel" or action == "options":
		close()
		_mark_handled()
		return
	if action == "menu_up" or action == "menu_left":
		_move_focus(-1)
		_mark_handled()
		return
	if action == "menu_down" or action == "menu_right":
		_move_focus(1)
		_mark_handled()
		return
	if action == "confirm":
		_activate_focus()
		_mark_handled()


func _is_escape_press(event: InputEvent) -> bool:
	if not event is InputEventKey:
		return false
	var key := event as InputEventKey
	return key.pressed and not key.echo and key.keycode == KEY_ESCAPE


func _try_bind(binding: Dictionary) -> void:
	var conflict: String = controls.conflicting_action(_waiting_action, _waiting_device, binding)
	if conflict.is_empty():
		controls.set_binding(_waiting_action, _waiting_device, binding)
		_status.text = "Saved " + Controls.action_name(_waiting_action) + "."
		_clear_waiting()
		refresh()
		return
	_pending_binding = binding.duplicate(true)
	_conflict_action = conflict
	_warning_label.text = (
		controls.binding_label(binding)
		+ " is already used by "
		+ Controls.action_name(conflict)
		+ ". Replace it or cancel?"
	)
	_warning.show()
	_replace.grab_focus()


func _on_replace() -> void:
	if _waiting_action.is_empty() or _pending_binding.is_empty() or _conflict_action.is_empty():
		_on_cancel_warning()
		return
	var action_name: String = Controls.action_name(_waiting_action)
	controls.set_binding(_waiting_action, _waiting_device, _pending_binding, true)
	_status.text = "Replaced the old binding on " + action_name + "."
	_clear_waiting()
	refresh()


func _on_cancel_warning() -> void:
	_status.text = "Change canceled. Nothing changed."
	_clear_waiting()
	refresh()


func reset_action(action_id: String) -> void:
	if controls == null:
		return
	controls.reset_action(action_id)
	_status.text = "Reset " + Controls.action_name(action_id) + " to its default."
	_clear_waiting()
	refresh()


func reset_all() -> void:
	if controls == null:
		return
	controls.reset_all()
	_status.text = "All controls reset to defaults."
	_clear_waiting()
	refresh()


func _activate_focus() -> void:
	var focused: Control = get_viewport().gui_get_focus_owner()
	if focused is Button and not (focused as Button).disabled:
		(focused as Button).pressed.emit()


func _move_focus(direction: int) -> void:
	if _focus_buttons.is_empty():
		return
	var current: Control = get_viewport().gui_get_focus_owner()
	var index := _focus_buttons.find(current)
	if index < 0:
		index = 0 if direction > 0 else _focus_buttons.size() - 1
	else:
		index = wrapi(index + direction, 0, _focus_buttons.size())
	var button: Button = _focus_buttons[index] as Button
	if button != null and not button.disabled:
		button.grab_focus()


func _clear_waiting() -> void:
	_waiting_action = ""
	_waiting_device = ""
	_pending_binding = {}
	_conflict_action = ""
	_hide_warning()


func _hide_warning() -> void:
	if _warning != null:
		_warning.hide()


func _mark_handled() -> void:
	var viewport := get_viewport()
	if viewport != null:
		viewport.set_input_as_handled()
