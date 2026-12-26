extends Control
# gdlint: disable=max-public-methods
## The title screen. Play opens the 3D world, Settings opens the Settings
## screen (also O or the Start button), Manual opens the in-game manual (also
## F1 or the Share button), and Quit closes the game. Keyboard, mouse and a
## standard gamepad all work with no setup.

signal play_pressed

const ControlsScript := preload("res://controls/controls.gd")
const GameSettings := preload("res://controls/game_settings.gd")
const SettingsScreenScene := preload("res://controls/settings_screen.tscn")
const UiStyle := preload("res://controls/ui_style.gd")

@export var controls_path := ""
@export var settings_path := ""

var controls
var settings
var _settings_screen
var _play_button: Button
var _settings_button: Button
var _manual_button: Button
var _quit_button: Button
var _title: Label
var _status: Label


func _ready() -> void:
	if controls == null:
		controls = ControlsScript.new(controls_path)
	if settings == null:
		settings = GameSettings.new(
			GameSettings.SAVE_PATH if settings_path.is_empty() else settings_path
		)
	_build()
	_settings_screen.setup(controls, settings)
	settings.changed.connect(_on_settings_changed)
	_apply_style()
	_play_button.grab_focus()


func _build() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var background := ColorRect.new()
	background.name = "Background"
	background.color = Color(0.08, 0.09, 0.12, 1.0)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	var center := CenterContainer.new()
	center.name = "Center"
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	panel.name = "TitlePanel"
	panel.custom_minimum_size = Vector2(460, 0)
	center.add_child(panel)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 32)
	margin.add_theme_constant_override("margin_top", 28)
	margin.add_theme_constant_override("margin_right", 32)
	margin.add_theme_constant_override("margin_bottom", 28)
	panel.add_child(margin)
	var rows := VBoxContainer.new()
	rows.name = "TitleRows"
	rows.add_theme_constant_override("separation", 12)
	margin.add_child(rows)
	_title = Label.new()
	_title.name = "TitleLabel"
	_title.text = "Unacceptable Online"
	_title.add_theme_font_size_override("font_size", 34)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rows.add_child(_title)
	var subtitle := Label.new()
	subtitle.name = "TitleSubtitle"
	subtitle.text = "PLACEHOLDER: A shared town beside the wilds."
	subtitle.add_theme_font_size_override("font_size", 15)
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rows.add_child(subtitle)
	_play_button = _make_button("PlayButton", "Play")
	_play_button.pressed.connect(func() -> void: play_pressed.emit())
	rows.add_child(_play_button)
	_settings_button = _make_button("SettingsButton", "Settings")
	_settings_button.pressed.connect(open_settings)
	rows.add_child(_settings_button)
	_manual_button = _make_button("ManualButton", "Manual")
	_manual_button.pressed.connect(open_manual)
	rows.add_child(_manual_button)
	_quit_button = _make_button("QuitButton", "Quit")
	_quit_button.pressed.connect(func() -> void: get_tree().quit())
	rows.add_child(_quit_button)
	_status = Label.new()
	_status.name = "TitleStatus"
	_status.text = "O or Start: Settings. F1 or Share: manual."
	_status.add_theme_font_size_override("font_size", 13)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rows.add_child(_status)
	_settings_screen = SettingsScreenScene.instantiate()
	_settings_screen.name = "SettingsScreen"
	add_child(_settings_screen)


func _make_button(node_name: String, text: String) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = text
	button.custom_minimum_size = Vector2(0, 44)
	button.add_theme_font_size_override("font_size", 18)
	return button


func open_settings() -> void:
	if _settings_screen != null:
		_settings_screen.open("Controls")


func open_manual() -> void:
	if _settings_screen != null:
		_settings_screen.open_manual()


func settings_screen():
	return _settings_screen


func manual_panel():
	return _settings_screen.manual_panel() if _settings_screen != null else null


func play_button() -> Button:
	return _play_button


func settings_button() -> Button:
	return _settings_button


func manual_button() -> Button:
	return _manual_button


func quit_button() -> Button:
	return _quit_button


func title_text() -> String:
	return _title.text if _title != null else ""


func _on_settings_changed(_id: Variant = null, _value: Variant = null) -> void:
	_apply_style()


func _apply_style() -> void:
	if settings != null and is_node_ready():
		UiStyle.apply_tree(self, settings.values)


func _unhandled_input(event: InputEvent) -> void:
	if controls == null:
		return
	if _settings_screen != null and _settings_screen.is_open():
		return
	controls.note_event(event)
	var action: String = controls.action_for_event(event, ["menu"])
	if action == "options":
		open_settings()
		get_viewport().set_input_as_handled()
	elif action == "manual":
		open_manual()
		get_viewport().set_input_as_handled()
