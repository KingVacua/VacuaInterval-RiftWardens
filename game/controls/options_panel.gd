extends PanelContainer
# gdlint: disable=max-public-methods
## The one options panel: Controls, Display, Graphics and Performance tabs.
## The Controls tab keeps the binding list from controls.gd. The other tabs
## show every setting from game_settings.gd, with plain descriptions, a reset
## for each row, and one Reset all button for both bindings and settings.
## Every change is saved at once and applied to the live game.

const Controls := preload("res://controls/controls.gd")
const GameSettings := preload("res://controls/game_settings.gd")
const UiStyle := preload("res://controls/ui_style.gd")
const MENU_HINT := (
	"Pick a binding, then press a new key, mouse button or controller button. "
	+ "Escape cancels."
)
const TAB_ORDER := ["Controls", "Display", "Graphics", "Performance"]

var controls
var settings
var _waiting_action := ""
var _waiting_device := ""
var _pending_binding: Dictionary = {}
var _conflict_action := ""
var _row_buttons: Dictionary = {}
var _setting_rows: Dictionary = {}
var _focus_buttons: Array = []
var _tab_buttons: Dictionary = {}
var _active_tab := "Controls"
var _syncing_settings := false
var _info_timer := 0.0

@onready var _title: Label = $Margin/Rows/Header/Title
@onready var _device_line: Label = $Margin/Rows/Header/DeviceLine
@onready var _help: Label = $Margin/Rows/Help
@onready var _warning: HBoxContainer = $Margin/Rows/TabHost/ControlsTab/Warning
@onready var _warning_label: Label = $Margin/Rows/TabHost/ControlsTab/Warning/WarningLabel
@onready var _replace: Button = $Margin/Rows/TabHost/ControlsTab/Warning/Replace
@onready var _cancel_warning: Button = $Margin/Rows/TabHost/ControlsTab/Warning/CancelWarning
@onready var _scroll: ScrollContainer = $Margin/Rows/TabHost/ControlsTab/Scroll
@onready var _list: VBoxContainer = $Margin/Rows/TabHost/ControlsTab/Scroll/List
@onready var _controls_tab: VBoxContainer = $Margin/Rows/TabHost/ControlsTab
@onready var _display_tab: VBoxContainer = $Margin/Rows/TabHost/DisplayTab
@onready var _graphics_tab: VBoxContainer = $Margin/Rows/TabHost/GraphicsTab
@onready var _performance_tab: VBoxContainer = $Margin/Rows/TabHost/PerformanceTab
@onready var _display_list: VBoxContainer = $Margin/Rows/TabHost/DisplayTab/Scroll/List
@onready var _graphics_list: VBoxContainer = $Margin/Rows/TabHost/GraphicsTab/Scroll/List
@onready var _performance_list: VBoxContainer = $Margin/Rows/TabHost/PerformanceTab/Scroll/List
@onready var _display_notes: Label = $Margin/Rows/TabHost/DisplayTab/Notes
@onready var _graphics_info: Label = $Margin/Rows/TabHost/GraphicsTab/Info
@onready var _graphics_notes: Label = $Margin/Rows/TabHost/GraphicsTab/Notes
@onready var _performance_info: Label = $Margin/Rows/TabHost/PerformanceTab/Info
@onready var _performance_notes: Label = $Margin/Rows/TabHost/PerformanceTab/Notes
@onready var _status: Label = $Margin/Rows/Status
@onready var _reset_all_button: Button = $Margin/Rows/Footer/ResetAll
@onready var _close_button: Button = $Margin/Rows/Footer/Close


func _ready() -> void:
	_tab_buttons = {
		"Controls": $Margin/Rows/Tabs/TabControls,
		"Display": $Margin/Rows/Tabs/TabDisplay,
		"Graphics": $Margin/Rows/Tabs/TabGraphics,
		"Performance": $Margin/Rows/Tabs/TabPerformance,
	}
	for tab_name: String in TAB_ORDER:
		_tab_buttons[tab_name].pressed.connect(_show_tab.bind(tab_name))
	_replace.pressed.connect(_on_replace)
	_cancel_warning.pressed.connect(_on_cancel_warning)
	_reset_all_button.pressed.connect(reset_all)
	_close_button.pressed.connect(close)
	visible = false
	if controls != null:
		refresh()


func setup(manager, settings_manager = null) -> void:
	if controls != null:
		if controls.changed.is_connected(_on_controls_changed):
			controls.changed.disconnect(_on_controls_changed)
		if controls.device_changed.is_connected(_on_device_changed):
			controls.device_changed.disconnect(_on_device_changed)
	if settings != null:
		if settings.changed.is_connected(_on_settings_changed):
			settings.changed.disconnect(_on_settings_changed)
	controls = manager
	if settings_manager != null:
		settings = settings_manager
	else:
		settings = GameSettings.new("", false)
	if controls != null:
		controls.changed.connect(_on_controls_changed)
		controls.device_changed.connect(_on_device_changed)
	settings.changed.connect(_on_settings_changed)
	if is_node_ready():
		refresh()


func _process(delta: float) -> void:
	if not visible or settings == null:
		return
	_info_timer += delta
	if _info_timer >= 0.5:
		_info_timer = 0.0
		_refresh_info_lines()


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


func active_tab() -> String:
	return _active_tab


func tabs() -> Array:
	return TAB_ORDER.duplicate()


func tab_button(tab_name: String) -> Button:
	return _tab_buttons.get(tab_name, null)


func show_tab(tab_name: String) -> void:
	if not TAB_ORDER.has(tab_name):
		return
	if tab_name != _active_tab and not _waiting_action.is_empty():
		_clear_waiting()
	_active_tab = tab_name
	if not is_node_ready():
		return
	_controls_tab.visible = _active_tab == "Controls"
	_display_tab.visible = _active_tab == "Display"
	_graphics_tab.visible = _active_tab == "Graphics"
	_performance_tab.visible = _active_tab == "Performance"
	for name: String in _tab_buttons:
		_tab_buttons[name].set_pressed_no_signal(name == _active_tab)
	_help.text = MENU_HINT if _active_tab == "Controls" else _tab_help_text(_active_tab)
	_refresh_focus_buttons()
	_refresh_tab_content()
	_apply_style()


func _show_tab(tab_name: String) -> void:
	show_tab(tab_name)


func _on_controls_changed() -> void:
	if visible:
		refresh()


func _on_settings_changed(_id: Variant = null, _value: Variant = null) -> void:
	if not is_node_ready() or settings == null:
		return
	_sync_setting_controls()
	_refresh_info_lines()
	_apply_style()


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
	if settings == null:
		settings = GameSettings.new("", false)
		settings.changed.connect(_on_settings_changed)
	_refresh_device_line()
	_help.text = MENU_HINT if _active_tab == "Controls" else _tab_help_text(_active_tab)
	if _list == null:
		return
	for child: Node in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	_row_buttons.clear()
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
	_build_settings_rows()
	_refresh_info_lines()
	show_tab(_active_tab)
	_refresh_focus_buttons()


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


func _tab_help_text(tab_name: String) -> String:
	match tab_name:
		"Display":
			return (
				"Text and accessibility settings apply to the HUD, town line, fight labels, "
				+ "this panel and chapter screens at once."
			)
		"Graphics":
			return (
				"Picture settings. The default High preset keeps today's look. "
				+ "Changing one value switches the preset to Custom."
			)
		"Performance":
			return (
				"Client performance settings only. Server timing and the shared beat "
				+ "are always set by the server."
			)
	return MENU_HINT


func _build_settings_rows() -> void:
	_clear_container(_display_list)
	_clear_container(_graphics_list)
	_clear_container(_performance_list)
	_setting_rows.clear()
	for row: Dictionary in GameSettings.definitions():
		var setting_id := String(row.get("id", ""))
		var tab_name := String(row.get("tab", ""))
		var list := _list_for_tab(tab_name)
		if list == null:
			continue
		_add_setting_row(list, row)
	_display_notes.text = (
		"Text size, interface scale and high contrast change the look right away. "
		+ "Reduce motion turns off rain motion and stop flashes."
	)
	_graphics_notes.text = (
		GameSettings.DISPLAY_WARNING
		+ "\n"
		+ GameSettings.QUALITY_WARNING
		+ "\n"
		+ GameSettings.VIEW_DISTANCE_NOTE
		+ "\n"
		+ GameSettings.SCREEN_WRONG_NOTE
	)
	_performance_notes.text = GameSettings.CPU_WARNING + "\n" + GameSettings.SCREEN_WRONG_NOTE


func _list_for_tab(tab_name: String) -> VBoxContainer:
	match tab_name:
		"Display":
			return _display_list
		"Graphics":
			return _graphics_list
		"Performance":
			return _performance_list
	return null


func _clear_container(container: Node) -> void:
	for child: Node in container.get_children():
		container.remove_child(child)
		child.queue_free()


func _add_setting_row(list: VBoxContainer, definition: Dictionary) -> void:
	var setting_id := String(definition.get("id", ""))
	var row := HBoxContainer.new()
	row.name = "SettingRow_" + setting_id
	row.add_theme_constant_override("separation", 12)
	list.add_child(row)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_theme_constant_override("separation", 2)
	row.add_child(words)
	var name_label := Label.new()
	name_label.text = String(definition.get("name", setting_id))
	name_label.add_theme_font_size_override("font_size", 15)
	words.add_child(name_label)
	var description := Label.new()
	description.text = String(definition.get("description", ""))
	description.add_theme_font_size_override("font_size", 12)
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.add_child(description)
	var control_box := HBoxContainer.new()
	control_box.add_theme_constant_override("separation", 8)
	row.add_child(control_box)
	var value_label: Label = null
	var control: Control = null
	var kind := String(definition.get("type", ""))
	if kind == "choice":
		var option := OptionButton.new()
		option.name = "Option_" + setting_id
		option.custom_minimum_size = Vector2(190, 34)
		option.fit_to_longest_item = true
		for raw: Variant in definition.get("choices", []):
			option.add_item(GameSettings.choice_label(setting_id, raw))
		var choices: Array = definition.get("choices", [])
		var current := choices.find(settings.get_value(setting_id))
		option.select(maxi(0, current))
		option.item_selected.connect(_on_choice_selected.bind(setting_id, option))
		control_box.add_child(option)
		control = option
	elif kind == "bool":
		var check := CheckButton.new()
		check.name = "Check_" + setting_id
		check.custom_minimum_size = Vector2(100, 34)
		check.text = GameSettings.choice_label(setting_id, bool(settings.get_value(setting_id)))
		check.button_pressed = bool(settings.get_value(setting_id))
		check.toggled.connect(_on_bool_toggled.bind(setting_id, check))
		control_box.add_child(check)
		control = check
	elif kind == "range":
		var slider := HSlider.new()
		slider.name = "Slider_" + setting_id
		slider.custom_minimum_size = Vector2(190, 28)
		slider.min_value = float(definition.get("min", 0.0))
		slider.max_value = float(definition.get("max", 1.0))
		slider.step = float(definition.get("step", 0.05))
		slider.value = float(settings.get_value(setting_id))
		slider.value_changed.connect(_on_range_changed.bind(setting_id, slider))
		control_box.add_child(slider)
		value_label = Label.new()
		value_label.name = "Value_" + setting_id
		value_label.custom_minimum_size = Vector2(56, 0)
		value_label.add_theme_font_size_override("font_size", 13)
		value_label.text = GameSettings.value_label(setting_id, settings.get_value(setting_id))
		control_box.add_child(value_label)
		control = slider
	var reset_button := Button.new()
	reset_button.name = "Reset_" + setting_id
	reset_button.text = "Reset"
	reset_button.tooltip_text = (
		"Reset " + String(definition.get("name", setting_id)) + " to its default"
	)
	reset_button.custom_minimum_size = Vector2(84, 34)
	reset_button.pressed.connect(reset_setting.bind(setting_id))
	control_box.add_child(reset_button)
	_setting_rows[setting_id] = {
		"row": row,
		"control": control,
		"value": value_label,
		"reset": reset_button,
		"definition": definition,
	}


func setting_control(setting_id: String) -> Control:
	if not _setting_rows.has(setting_id):
		return null
	return _setting_rows[setting_id].get("control", null)


func setting_value_label(setting_id: String) -> Label:
	if not _setting_rows.has(setting_id):
		return null
	return _setting_rows[setting_id].get("value", null)


func setting_reset_button(setting_id: String) -> Button:
	if not _setting_rows.has(setting_id):
		return null
	return _setting_rows[setting_id].get("reset", null)


func setting_row(setting_id: String) -> Control:
	if not _setting_rows.has(setting_id):
		return null
	return _setting_rows[setting_id].get("row", null)


func setting_ids_shown() -> Array:
	return _setting_rows.keys()


func graphics_info_text() -> String:
	return _graphics_info.text if _graphics_info != null else ""


func graphics_notes_text() -> String:
	return _graphics_notes.text if _graphics_notes != null else ""


func performance_info_text() -> String:
	return _performance_info.text if _performance_info != null else ""


func performance_notes_text() -> String:
	return _performance_notes.text if _performance_notes != null else ""


func _on_choice_selected(index: int, setting_id: String, option: OptionButton) -> void:
	if _syncing_settings or settings == null:
		return
	var row := GameSettings.definition(setting_id)
	var choices: Array = row.get("choices", [])
	if index < 0 or index >= choices.size():
		return
	settings.set_value(setting_id, choices[index])
	_status.text = GameSettings.setting_name(setting_id) + ": " + GameSettings.value_label(
		setting_id, settings.get_value(setting_id)
	)
	option.select(maxi(0, choices.find(settings.get_value(setting_id))))


func _on_bool_toggled(pressed: bool, setting_id: String, check: CheckButton) -> void:
	if _syncing_settings or settings == null:
		return
	settings.set_value(setting_id, pressed)
	check.text = GameSettings.choice_label(setting_id, pressed)
	_status.text = GameSettings.setting_name(setting_id) + ": " + GameSettings.value_label(
		setting_id, pressed
	)


func _on_range_changed(value: float, setting_id: String, _slider: HSlider) -> void:
	if _syncing_settings or settings == null:
		return
	settings.set_value(setting_id, value)
	var current = settings.get_value(setting_id)
	var label := setting_value_label(setting_id)
	if label != null:
		label.text = GameSettings.value_label(setting_id, current)
	_status.text = GameSettings.setting_name(setting_id) + ": " + GameSettings.value_label(
		setting_id, current
	)


func _sync_setting_controls() -> void:
	if settings == null:
		return
	_syncing_settings = true
	for setting_id: String in _setting_rows:
		var row: Dictionary = _setting_rows[setting_id]
		var control: Control = row.get("control", null)
		var definition: Dictionary = row.get("definition", {})
		var kind := String(definition.get("type", ""))
		var current: Variant = settings.get_value(setting_id)
		if kind == "choice" and control is OptionButton:
			var option := control as OptionButton
			var choices: Array = definition.get("choices", [])
			option.select(maxi(0, choices.find(current)))
		elif kind == "bool" and control is CheckButton:
			var check := control as CheckButton
			check.set_pressed_no_signal(bool(current))
			check.text = GameSettings.choice_label(setting_id, bool(current))
		elif kind == "range" and control is HSlider:
			var slider := control as HSlider
			slider.set_value_no_signal(float(current))
			var label: Label = row.get("value", null)
			if label != null:
				label.text = GameSettings.value_label(setting_id, current)
	_syncing_settings = false
	_refresh_focus_buttons()


func _refresh_tab_content() -> void:
	if _active_tab == "Display":
		_display_list.queue_sort()
	elif _active_tab == "Graphics":
		_graphics_list.queue_sort()
	elif _active_tab == "Performance":
		_performance_list.queue_sort()
	_refresh_info_lines()


func _refresh_info_lines() -> void:
	if _graphics_info != null:
		_graphics_info.text = GameSettings.graphics_info_text()
	if _performance_info != null:
		_performance_info.text = (
			GameSettings.performance_info_text()
			+ "\nReadout now: "
			+ GameSettings.performance_readout_text()
		)


func _apply_style() -> void:
	if settings != null and is_node_ready():
		UiStyle.apply_tree(self, settings.values)


func _refresh_focus_buttons() -> void:
	if not is_node_ready():
		return
	_focus_buttons.clear()
	for tab_name: String in TAB_ORDER:
		if _tab_buttons.has(tab_name):
			_focus_buttons.append(_tab_buttons[tab_name])
	if _active_tab == "Controls":
		for action_id: String in _row_buttons:
			var buttons: Dictionary = _row_buttons[action_id]
			_focus_buttons.append(buttons["keyboard"])
			_focus_buttons.append(buttons["controller"])
			_focus_buttons.append(buttons["reset"])
	else:
		for row: Dictionary in GameSettings.definitions():
			if String(row.get("tab", "")) != _active_tab:
				continue
			var setting_id := String(row.get("id", ""))
			if _setting_rows.has(setting_id):
				var control: Control = _setting_rows[setting_id].get("control", null)
				if control != null:
					_focus_buttons.append(control)
				var reset: Control = _setting_rows[setting_id].get("reset", null)
				if reset != null:
					_focus_buttons.append(reset)
	_focus_buttons.append(_reset_all_button)
	_focus_buttons.append(_close_button)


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


func reset_setting(setting_id: String) -> void:
	if settings == null or GameSettings.definition(setting_id).is_empty():
		return
	settings.reset_setting(setting_id)
	_status.text = "Reset " + GameSettings.setting_name(setting_id) + " to its default."
	_sync_setting_controls()
	_refresh_info_lines()
	_apply_style()


func reset_all() -> void:
	if controls == null and settings == null:
		return
	if controls != null:
		controls.reset_all()
	if settings != null:
		settings.reset_all()
	_status.text = "All controls and settings reset to defaults."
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
	var button: Control = _focus_buttons[index]
	if button != null and not (button is Button and (button as Button).disabled):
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
