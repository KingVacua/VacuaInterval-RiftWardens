extends PanelContainer
# gdlint: disable=max-public-methods,max-file-lines
## The Settings screen: Controls, Display, Quality and Server. It opens from the
## title screen or while you play with the Open settings action (O or Start by
## default), and its Manual button opens the in-game manual. Every change is
## saved at once to controls.json or options.json and loaded on start. Settings
## only change what the client draws or how it reads input; the server stays
## authoritative and the client never sends a hit, harm, roll or position value
## because of a setting.

const ControlsScript := preload("res://controls/controls.gd")
const GameSettings := preload("res://controls/game_settings.gd")
const ManualScene := preload("res://controls/manual_panel.tscn")
const UiStyle := preload("res://controls/ui_style.gd")
const NetScript := preload("res://server/net.gd")

const TAB_ORDER := ["Controls", "Display", "Quality", "Server"]
const DISPLAY_SETTINGS := ["interface_scale", "window_mode", "vsync", "render_distance"]
const PRESET_VALUES := {"low": "low", "normal": "medium", "high": "high"}
const PRESET_LABELS := {"low": "Low", "normal": "Normal", "high": "High"}
const SERVER_NAME := "Unacceptable Online server"
const QUALITY_CLAIM := {
	"low": {"shadows": "off", "anti_aliasing": "off", "render_distance": "near"},
	"normal": {"shadows": "low", "anti_aliasing": "2x", "render_distance": "normal"},
	"high": {"shadows": "high", "anti_aliasing": "4x", "render_distance": "far"},
}

var controls
var settings
var _built := false
var _waiting_action := ""
var _waiting_device := ""
var _active_tab := "Controls"
var _syncing := false
var _title: Label
var _help: Label
var _status: Label
var _tab_buttons: Dictionary = {}
var _tab_panels: Dictionary = {}
var _action_rows: Dictionary = {}
var _setting_rows: Dictionary = {}
var _preset_buttons: Dictionary = {}
var _shadows_toggle: CheckButton
var _quality_summary: Label
var _server_text := ""
var _manual_panel
var _settings_margin: MarginContainer
var _manual_return_to_settings := false
var _manual_button: Button
var _reset_all_button: Button
var _close_button: Button
var _focus_buttons: Array = []


func _ready() -> void:
	if not _built:
		_build()
	visible = false
	if controls != null:
		refresh()


func _build() -> void:
	_built = true
	var margin := MarginContainer.new()
	margin.name = "SettingsMargin"
	_settings_margin = margin
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 20)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_bottom", 16)
	add_child(margin)
	var rows := VBoxContainer.new()
	rows.name = "SettingsRows"
	rows.add_theme_constant_override("separation", 10)
	margin.add_child(rows)
	var header := HBoxContainer.new()
	header.name = "SettingsHeader"
	header.add_theme_constant_override("separation", 12)
	rows.add_child(header)
	_title = Label.new()
	_title.name = "SettingsTitle"
	_title.text = "Settings"
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.add_theme_font_size_override("font_size", 28)
	header.add_child(_title)
	var device := Label.new()
	device.name = "SettingsDevice"
	device.text = "Keyboard, mouse and standard gamepad"
	device.add_theme_font_size_override("font_size", 14)
	header.add_child(device)
	_help = Label.new()
	_help.name = "SettingsHelp"
	_help.add_theme_font_size_override("font_size", 14)
	_help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rows.add_child(_help)
	var tabs := HBoxContainer.new()
	tabs.name = "SettingsTabs"
	tabs.add_theme_constant_override("separation", 8)
	rows.add_child(tabs)
	for tab_name: String in TAB_ORDER:
		var tab := Button.new()
		tab.name = "Tab" + tab_name
		tab.text = tab_name
		tab.toggle_mode = true
		tab.custom_minimum_size = Vector2(110, 36)
		tab.pressed.connect(show_tab.bind(tab_name))
		tabs.add_child(tab)
		_tab_buttons[tab_name] = tab
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tabs.add_child(spacer)
	_manual_button = Button.new()
	_manual_button.name = "ManualButton"
	_manual_button.text = "Manual"
	_manual_button.custom_minimum_size = Vector2(110, 36)
	_manual_button.pressed.connect(open_manual)
	tabs.add_child(_manual_button)
	for tab_name: String in TAB_ORDER:
		var panel := VBoxContainer.new()
		panel.name = "TabPanel" + tab_name
		panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
		panel.add_theme_constant_override("separation", 8)
		rows.add_child(panel)
		_tab_panels[tab_name] = panel
		if tab_name == "Controls" or tab_name == "Display":
			var scroll := ScrollContainer.new()
			scroll.name = "Scroll" + tab_name
			scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
			scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
			scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
			panel.add_child(scroll)
			var list := VBoxContainer.new()
			list.name = "List" + tab_name
			list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			list.add_theme_constant_override("separation", 8)
			scroll.add_child(list)
	_status = Label.new()
	_status.name = "SettingsStatus"
	_status.text = ""
	_status.add_theme_font_size_override("font_size", 14)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rows.add_child(_status)
	var footer := HBoxContainer.new()
	footer.name = "SettingsFooter"
	footer.add_theme_constant_override("separation", 12)
	rows.add_child(footer)
	_reset_all_button = Button.new()
	_reset_all_button.name = "ResetAll"
	_reset_all_button.text = "Reset to defaults"
	_reset_all_button.custom_minimum_size = Vector2(190, 38)
	_reset_all_button.pressed.connect(reset_all)
	footer.add_child(_reset_all_button)
	var footer_spacer := Control.new()
	footer_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(footer_spacer)
	_close_button = Button.new()
	_close_button.name = "Close"
	_close_button.text = "Close"
	_close_button.custom_minimum_size = Vector2(110, 38)
	_close_button.pressed.connect(close)
	footer.add_child(_close_button)
	_manual_panel = ManualScene.instantiate()
	_manual_panel.name = "ManualPanel"
	add_child(_manual_panel)
	_manual_panel.closed.connect(_on_manual_closed)
	_build_display_rows()
	_build_quality_tab()
	_build_server_tab()


func setup(manager, settings_manager = null) -> void:
	if controls != null and controls.has_signal("changed"):
		if controls.changed.is_connected(_on_controls_changed):
			controls.changed.disconnect(_on_controls_changed)
	if settings != null and settings.has_signal("changed"):
		if settings.changed.is_connected(_on_settings_changed):
			settings.changed.disconnect(_on_settings_changed)
	controls = manager
	settings = settings_manager
	if settings == null:
		settings = GameSettings.new("", false)
	if controls != null:
		controls.changed.connect(_on_controls_changed)
	settings.changed.connect(_on_settings_changed)
	if is_node_ready():
		if not _built:
			_build()
		refresh()


func open(tab_name := "Controls") -> void:
	if not _built:
		_build()
	visible = true
	if not TAB_ORDER.has(tab_name):
		tab_name = "Controls"
	refresh()
	show_tab(tab_name)
	if not _focus_buttons.is_empty() and _focus_buttons[0] != null:
		_focus_buttons[0].grab_focus()


func close() -> void:
	_waiting_action = ""
	_waiting_device = ""
	if _manual_panel != null:
		_manual_panel.close()
	visible = false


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


func manual_panel():
	return _manual_panel


func manual_button() -> Button:
	return _manual_button


func reset_button() -> Button:
	return _reset_all_button


func open_manual() -> void:
	if _manual_panel == null:
		return
	var already_open := visible
	if not visible:
		open(_active_tab)
	_manual_return_to_settings = already_open
	if _settings_margin != null:
		_settings_margin.visible = false
	_manual_panel.setup(controls, settings)
	_manual_panel.open()


func _on_manual_closed() -> void:
	if _settings_margin != null:
		_settings_margin.visible = true
	if not _manual_return_to_settings:
		visible = false


func show_tab(tab_name: String) -> void:
	if not TAB_ORDER.has(tab_name):
		return
	_active_tab = tab_name
	if not is_node_ready() or not _built:
		return
	for name: String in _tab_panels:
		(_tab_panels[name] as Control).visible = name == _active_tab
	for name: String in _tab_buttons:
		(_tab_buttons[name] as Button).set_pressed_no_signal(name == _active_tab)
	_help.text = _tab_help_text(_active_tab)
	_refresh_focus_buttons()
	_apply_style()


func _tab_help_text(tab_name: String) -> String:
	match tab_name:
		"Display":
			return (
				"Change the interface scale, the window mode, vertical sync and "
				+ "how far the 3D world draws. Every change saves at once."
			)
		"Quality":
			return (
				"Pick Low, Normal or High to set shadows, anti-aliasing and render "
				+ "distance together. The advanced toggle turns shadows off alone."
			)
		"Server":
			return (
				"Read only. The server owns its name and the protocol number, and "
				+ "there is nothing to set here."
			)
	return (
		"Press an action row, then press the new key or gamepad button. "
		+ "A duplicate is refused and names the action that already holds it. "
		+ "Reset to defaults restores every shipped default."
	)


func refresh() -> void:
	if not is_node_ready() or not _built:
		return
	if controls == null:
		controls = ControlsScript.new("")
		controls.changed.connect(_on_controls_changed)
	if settings == null:
		settings = GameSettings.new("", false)
		settings.changed.connect(_on_settings_changed)
	_build_action_rows()
	_sync_settings_controls()
	_sync_quality_controls()
	if _manual_panel != null:
		_manual_panel.setup(controls, settings)
	show_tab(_active_tab)
	_apply_style()


func _build_action_rows() -> void:
	var list: VBoxContainer = _tab_panels["Controls"].get_node_or_null("ScrollControls/ListControls")
	if list == null:
		return
	for child: Node in list.get_children():
		list.remove_child(child)
		child.queue_free()
	_action_rows.clear()
	for section: String in ControlsScript.SECTION_ORDER:
		var section_actions: Array = []
		for action: Dictionary in ControlsScript.actions():
			if String(action.get("section", "")) == section:
				section_actions.append(action)
		if section_actions.is_empty():
			continue
		var heading := Label.new()
		heading.add_theme_font_size_override("font_size", 19)
		heading.text = section
		list.add_child(heading)
		for action: Dictionary in section_actions:
			var action_id := String(action.get("id", ""))
			var row := Button.new()
			row.name = "ActionRow_" + action_id
			row.custom_minimum_size = Vector2(0, 38)
			row.alignment = HORIZONTAL_ALIGNMENT_LEFT
			row.text = _action_row_text(action_id)
			row.tooltip_text = "Press this row, then press the new key or gamepad button"
			row.pressed.connect(begin_rebind.bind(action_id))
			list.add_child(row)
			_action_rows[action_id] = row


func _action_row_text(action_id: String) -> String:
	var key := ""
	var pad := ""
	if controls != null:
		key = controls.binding_text(action_id, ControlsScript.DEVICE_KEYBOARD)
		pad = controls.binding_text(action_id, ControlsScript.DEVICE_CONTROLLER)
	return (
		ControlsScript.action_name(action_id)
		+ "    Key: "
		+ (key if not key.is_empty() else "Unbound")
		+ "    Gamepad: "
		+ (pad if not pad.is_empty() else "Unbound")
	)


func _update_action_rows() -> void:
	for action_id: String in _action_rows:
		var row: Button = _action_rows[action_id]
		row.text = _action_row_text(action_id)


func action_row(action_id: String) -> Button:
	return _action_rows.get(action_id, null)


func row_binding_text(action_id: String) -> String:
	var row: Button = action_row(action_id)
	return row.text if row != null else ""


func row_count() -> int:
	return _action_rows.size()


func begin_rebind(action_id: String) -> void:
	if controls == null or ControlsScript.action_def(action_id).is_empty():
		return
	_waiting_action = action_id
	_waiting_device = ""
	_status.text = (
		"Press a new key or gamepad button for "
		+ ControlsScript.action_name(action_id)
		+ ". Escape cancels."
	)
	var row: Button = action_row(action_id)
	if row != null:
		row.grab_focus()


func waiting_action() -> String:
	return _waiting_action


func status_text() -> String:
	return _status.text if _status != null else ""


func _build_display_rows() -> void:
	var list: VBoxContainer = _tab_panels["Display"].get_node_or_null("ScrollDisplay/ListDisplay")
	if list == null:
		return
	for setting_id: String in DISPLAY_SETTINGS:
		var definition: Dictionary = GameSettings.definition(setting_id)
		if definition.is_empty():
			continue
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
		var box := HBoxContainer.new()
		box.add_theme_constant_override("separation", 8)
		row.add_child(box)
		var kind := String(definition.get("type", ""))
		var control: Control = null
		var value_label: Label = null
		if kind == "choice":
			var option := OptionButton.new()
			option.name = "Option_" + setting_id
			option.custom_minimum_size = Vector2(200, 34)
			option.fit_to_longest_item = true
			for raw: Variant in definition.get("choices", []):
				option.add_item(GameSettings.choice_label(setting_id, raw))
			option.item_selected.connect(_on_choice_selected.bind(setting_id))
			box.add_child(option)
			control = option
		elif kind == "bool":
			var check := CheckButton.new()
			check.name = "Check_" + setting_id
			check.custom_minimum_size = Vector2(100, 34)
			check.toggled.connect(_on_bool_toggled.bind(setting_id))
			box.add_child(check)
			control = check
		elif kind == "range":
			var slider := HSlider.new()
			slider.name = "Slider_" + setting_id
			slider.custom_minimum_size = Vector2(200, 28)
			slider.min_value = float(definition.get("min", 0.0))
			slider.max_value = float(definition.get("max", 1.0))
			slider.step = float(definition.get("step", 0.05))
			slider.value_changed.connect(_on_range_changed.bind(setting_id))
			box.add_child(slider)
			value_label = Label.new()
			value_label.name = "Value_" + setting_id
			value_label.custom_minimum_size = Vector2(56, 0)
			value_label.add_theme_font_size_override("font_size", 13)
			box.add_child(value_label)
			control = slider
		_setting_rows[setting_id] = {
			"control": control,
			"value": value_label,
			"definition": definition,
		}


func _build_quality_tab() -> void:
	var panel: VBoxContainer = _tab_panels["Quality"]
	var heading := Label.new()
	heading.text = "Quality preset"
	heading.add_theme_font_size_override("font_size", 19)
	panel.add_child(heading)
	var buttons := HBoxContainer.new()
	buttons.name = "PresetButtons"
	buttons.add_theme_constant_override("separation", 8)
	panel.add_child(buttons)
	for key: String in ["low", "normal", "high"]:
		var button := Button.new()
		button.name = "Preset_" + key
		button.text = String(PRESET_LABELS[key])
		button.toggle_mode = true
		button.custom_minimum_size = Vector2(130, 38)
		button.pressed.connect(_on_preset_pressed.bind(key))
		buttons.add_child(button)
		_preset_buttons[key] = button
	_quality_summary = Label.new()
	_quality_summary.name = "QualitySummary"
	_quality_summary.add_theme_font_size_override("font_size", 14)
	_quality_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	panel.add_child(_quality_summary)
	var advanced_heading := Label.new()
	advanced_heading.text = "Advanced"
	advanced_heading.add_theme_font_size_override("font_size", 19)
	panel.add_child(advanced_heading)
	_shadows_toggle = CheckButton.new()
	_shadows_toggle.name = "ShadowsOff"
	_shadows_toggle.text = "Turn shadows off"
	_shadows_toggle.tooltip_text = "Turn shadows off alone without changing the ready preset buttons"
	_shadows_toggle.toggled.connect(_on_shadows_toggled)
	panel.add_child(_shadows_toggle)
	var note := Label.new()
	note.text = "Low, Normal and High each set shadows, anti-aliasing and render distance together."
	note.add_theme_font_size_override("font_size", 13)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	panel.add_child(note)


func _build_server_tab() -> void:
	var panel: VBoxContainer = _tab_panels["Server"]
	var heading := Label.new()
	heading.text = "Server"
	heading.add_theme_font_size_override("font_size", 19)
	panel.add_child(heading)
	_server_text = (
		"Server: " + SERVER_NAME + "\nProtocol: " + str(int(NetScript.PROTOCOL_VERSION))
	)
	var body := Label.new()
	body.name = "ServerInfo"
	body.text = _server_text
	body.add_theme_font_size_override("font_size", 16)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	panel.add_child(body)
	var note := Label.new()
	note.name = "ServerNote"
	note.text = "Read only. There is nothing to set here."
	note.add_theme_font_size_override("font_size", 14)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	panel.add_child(note)


func setting_control(setting_id: String) -> Control:
	if not _setting_rows.has(setting_id):
		return null
	return _setting_rows[setting_id].get("control", null)


func setting_value_label(setting_id: String) -> Label:
	if not _setting_rows.has(setting_id):
		return null
	return _setting_rows[setting_id].get("value", null)


func preset_button(name: String) -> Button:
	return _preset_buttons.get(name, null)


func shadows_toggle() -> CheckButton:
	return _shadows_toggle


func quality_summary_text() -> String:
	return _quality_summary.text if _quality_summary != null else ""


func server_text() -> String:
	return _server_text


func _on_preset_pressed(key: String) -> void:
	if settings == null or not PRESET_VALUES.has(key):
		return
	var value := String(PRESET_VALUES[key])
	if settings.set_value("quality", value):
		_status.text = "Quality preset: " + String(PRESET_LABELS[key]) + "."
	else:
		_status.text = settings.last_error
	_sync_settings_controls()
	_sync_quality_controls()


func _on_shadows_toggled(pressed: bool) -> void:
	if _syncing or settings == null:
		return
	settings.set_value("shadows", "off" if pressed else "high")
	_status.text = "Shadows: " + ("Off" if pressed else "On")
	_sync_settings_controls()
	_sync_quality_controls()


func _on_choice_selected(index: int, setting_id: String) -> void:
	if _syncing or settings == null:
		return
	var choices: Array = GameSettings.definition(setting_id).get("choices", [])
	if index < 0 or index >= choices.size():
		return
	settings.set_value(setting_id, choices[index])
	_status.text = (
		GameSettings.setting_name(setting_id)
		+ ": "
		+ GameSettings.value_label(setting_id, settings.get_value(setting_id))
	)
	_sync_settings_controls()
	_sync_quality_controls()


func _on_bool_toggled(pressed: bool, setting_id: String) -> void:
	if _syncing or settings == null:
		return
	settings.set_value(setting_id, pressed)
	_status.text = (
		GameSettings.setting_name(setting_id)
		+ ": "
		+ GameSettings.value_label(setting_id, pressed)
	)
	_sync_settings_controls()
	_sync_quality_controls()


func _on_range_changed(value: float, setting_id: String) -> void:
	if _syncing or settings == null:
		return
	settings.set_value(setting_id, value)
	var current = settings.get_value(setting_id)
	var label := setting_value_label(setting_id)
	if label != null:
		label.text = GameSettings.value_label(setting_id, current)
	_status.text = (
		GameSettings.setting_name(setting_id)
		+ ": "
		+ GameSettings.value_label(setting_id, current)
	)


func _sync_settings_controls() -> void:
	if settings == null:
		return
	_syncing = true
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
	_syncing = false


func _sync_quality_controls() -> void:
	if settings == null:
		return
	_syncing = true
	var current_quality := String(settings.get_value("quality"))
	for key: String in _preset_buttons:
		var button: Button = _preset_buttons[key]
		button.set_pressed_no_signal(String(PRESET_VALUES[key]) == current_quality)
	if _shadows_toggle != null:
		_shadows_toggle.set_pressed_no_signal(String(settings.get_value("shadows")) == "off")
	_syncing = false
	if _quality_summary != null:
		_quality_summary.text = (
			"Now: preset "
			+ GameSettings.choice_label("quality", current_quality)
			+ ", shadows "
			+ GameSettings.choice_label("shadows", settings.get_value("shadows"))
			+ ", anti-aliasing "
			+ GameSettings.choice_label("anti_aliasing", settings.get_value("anti_aliasing"))
			+ ", render distance "
			+ GameSettings.choice_label("render_distance", settings.get_value("render_distance"))
			+ "."
		)


func _on_controls_changed() -> void:
	if is_node_ready() and _built:
		_update_action_rows()


func _on_settings_changed(_id: Variant = null, _value: Variant = null) -> void:
	if is_node_ready() and _built:
		_sync_settings_controls()
		_sync_quality_controls()
		_apply_style()


func reset_all() -> void:
	if controls != null:
		controls.reset_all()
	if settings != null:
		settings.reset_all()
	_waiting_action = ""
	_waiting_device = ""
	_status.text = "All controls and settings reset to defaults."
	refresh()


func _try_bind(device: String, binding: Dictionary) -> void:
	var action_id := _waiting_action
	_waiting_action = ""
	_waiting_device = ""
	if controls == null or action_id.is_empty():
		return
	if controls.set_binding(action_id, device, binding, false):
		_status.text = (
			"Saved "
			+ ControlsScript.action_name(action_id)
			+ ": "
			+ ControlsScript.binding_label(binding)
			+ "."
		)
	else:
		_status.text = controls.last_error
	_update_action_rows()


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
	if _manual_button != null:
		_focus_buttons.append(_manual_button)
	if _active_tab == "Controls":
		for action_id: String in _action_rows:
			_focus_buttons.append(_action_rows[action_id])
	elif _active_tab == "Display":
		for setting_id: String in DISPLAY_SETTINGS:
			if _setting_rows.has(setting_id):
				var control: Control = _setting_rows[setting_id].get("control", null)
				if control != null:
					_focus_buttons.append(control)
	elif _active_tab == "Quality":
		for key: String in _preset_buttons:
			_focus_buttons.append(_preset_buttons[key])
		if _shadows_toggle != null:
			_focus_buttons.append(_shadows_toggle)
	if _reset_all_button != null:
		_focus_buttons.append(_reset_all_button)
	if _close_button != null:
		_focus_buttons.append(_close_button)


# gdlint: disable=max-returns
func _input(event: InputEvent) -> void:
	if not visible or controls == null:
		return
	if _manual_panel != null and _manual_panel.is_open():
		return
	if not _waiting_action.is_empty():
		if event is InputEventKey and event.pressed and not event.echo:
			if (event as InputEventKey).keycode == KEY_ESCAPE:
				_waiting_action = ""
				_waiting_device = ""
				_status.text = "Change canceled."
				_update_action_rows()
				_mark_handled()
				return
		var device := _device_for_event(event)
		if device.is_empty():
			return
		var binding: Dictionary = controls.binding_for_event(event, device)
		if binding.is_empty():
			return
		_try_bind(device, binding)
		_mark_handled()
		return
	var action: String = controls.action_for_event(event, ["menu"])
	if action.is_empty():
		return
	if action == "cancel" or action == "options":
		close()
		_mark_handled()
		return
	if action == "manual":
		open_manual()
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


func _device_for_event(event: InputEvent) -> String:
	if event is InputEventKey:
		var key := event as InputEventKey
		if not key.pressed or key.echo:
			return ""
		return ControlsScript.DEVICE_KEYBOARD
	if event is InputEventMouseButton:
		if not (event as InputEventMouseButton).pressed:
			return ""
		return ControlsScript.DEVICE_KEYBOARD
	if event is InputEventJoypadButton:
		if not (event as InputEventJoypadButton).pressed:
			return ""
		return ControlsScript.DEVICE_CONTROLLER
	if event is InputEventJoypadMotion:
		if absf((event as InputEventJoypadMotion).axis_value) < 0.5:
			return ""
		return ControlsScript.DEVICE_CONTROLLER
	return ""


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


func _mark_handled() -> void:
	var viewport := get_viewport()
	if viewport != null:
		viewport.set_input_as_handled()
