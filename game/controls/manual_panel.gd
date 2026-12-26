extends PanelContainer
# gdlint: disable=max-public-methods
## The in-game player manual: a scrollable plain-words page. It opens from the
## Settings screen or from the Open manual action (F1 or the Share button by
## default). It scrolls with the mouse wheel, arrow keys, Page Up and Page Down,
## and the D-pad or left stick on a gamepad.

const ControlsScript := preload("res://controls/controls.gd")
const ManualText := preload("res://controls/manual_text.gd")
const UiStyle := preload("res://controls/ui_style.gd")

signal closed

const SCROLL_STEP := 90.0
const PAGE_STEP := 360.0

var controls
var settings
var _built := false
var _scroll: ScrollContainer
var _content: VBoxContainer
var _title: Label
var _hint: Label
var _close_button: Button
var _action_lines: Dictionary = {}


func _ready() -> void:
	if not _built:
		_build()
	visible = false
	refresh()


func _build() -> void:
	_built = true
	var margin := MarginContainer.new()
	margin.name = "ManualMargin"
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_top", 20)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_bottom", 20)
	add_child(margin)
	var rows := VBoxContainer.new()
	rows.name = "ManualRows"
	rows.add_theme_constant_override("separation", 10)
	margin.add_child(rows)
	var header := HBoxContainer.new()
	header.name = "ManualHeader"
	header.add_theme_constant_override("separation", 12)
	rows.add_child(header)
	_title = Label.new()
	_title.name = "ManualTitle"
	_title.text = ManualText.TITLE
	_title.add_theme_font_size_override("font_size", 28)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_title)
	_close_button = Button.new()
	_close_button.name = "ManualClose"
	_close_button.text = "Close"
	_close_button.custom_minimum_size = Vector2(110, 38)
	_close_button.pressed.connect(close)
	header.add_child(_close_button)
	_hint = Label.new()
	_hint.name = "ManualHint"
	_hint.text = (
		"Scroll with the mouse wheel, the arrow keys, Page Up and Page Down, "
		+ "or the D-pad and left stick on a gamepad."
	)
	_hint.add_theme_font_size_override("font_size", 14)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rows.add_child(_hint)
	_scroll = ScrollContainer.new()
	_scroll.name = "ManualScroll"
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_scroll.focus_mode = Control.FOCUS_ALL
	rows.add_child(_scroll)
	_content = VBoxContainer.new()
	_content.name = "ManualContent"
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", 10)
	_scroll.add_child(_content)


func setup(manager, settings_manager = null) -> void:
	controls = manager
	settings = settings_manager
	if settings != null and is_inside_tree():
		UiStyle.apply_tree(self, settings.values)
	if is_node_ready():
		if not _built:
			_build()
		refresh()


func refresh() -> void:
	if not _built:
		return
	for child: Node in _content.get_children():
		_content.remove_child(child)
		child.queue_free()
	_action_lines.clear()
	for section: Dictionary in ManualText.SECTIONS:
		var heading := Label.new()
		heading.add_theme_font_size_override("font_size", 22)
		heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		heading.text = String(section.get("heading", ""))
		_content.add_child(heading)
		for raw: Variant in section.get("lines", []):
			var line := Label.new()
			line.add_theme_font_size_override("font_size", 16)
			line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			line.text = String(raw)
			_content.add_child(line)
	var controls_heading := Label.new()
	controls_heading.add_theme_font_size_override("font_size", 22)
	controls_heading.text = "All controls"
	_content.add_child(controls_heading)
	for raw: Variant in ManualText.action_lines(controls):
		var entry: Dictionary = raw
		var action_id := String(entry.get("id", ""))
		var line := Label.new()
		line.name = "ActionLine_" + action_id
		line.add_theme_font_size_override("font_size", 15)
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.text = (
			String(entry.get("name", action_id))
			+ " - Key: "
			+ String(entry.get("key", ""))
			+ " | Gamepad: "
			+ String(entry.get("pad", ""))
		)
		_content.add_child(line)
		_action_lines[action_id] = line
	if settings != null:
		UiStyle.apply_tree(self, settings.values)


func open() -> void:
	visible = true
	if _scroll != null:
		_scroll.scroll_vertical = 0
		_scroll.grab_focus()


func close() -> void:
	if not visible:
		return
	visible = false
	closed.emit()


func toggle() -> void:
	if visible:
		close()
	else:
		open()


func is_open() -> bool:
	return visible


func manual_title() -> String:
	return _title.text if _title != null else ""


func manual_text() -> String:
	return ManualText.plain_text(controls)


func scroll_container() -> ScrollContainer:
	return _scroll


func close_button() -> Button:
	return _close_button


func action_line(action_id: String) -> Label:
	return _action_lines.get(action_id, null)


func scroll_value() -> int:
	return _scroll.scroll_vertical if _scroll != null else 0


func max_scroll() -> int:
	if _scroll == null or _content == null:
		return 0
	return maxi(0, int(ceil(_content.size.y - _scroll.size.y)))


func scroll_by(amount: float) -> void:
	if _scroll == null:
		return
	_scroll.scroll_vertical = clampi(
		int(round(float(_scroll.scroll_vertical) + amount)), 0, maxi(0, max_scroll())
	)


func _process(delta: float) -> void:
	if not visible or not is_inside_tree():
		return
	var axis := Input.get_joy_axis(0, JOY_AXIS_LEFT_Y)
	if absf(axis) > 0.35:
		scroll_by(axis * 520.0 * delta)


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventMouseButton and event.pressed:
		var mouse := event as InputEventMouseButton
		if mouse.button_index == MOUSE_BUTTON_WHEEL_UP:
			scroll_by(-SCROLL_STEP)
			_mark_handled()
			return
		if mouse.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			scroll_by(SCROLL_STEP)
			_mark_handled()
			return
	if event is InputEventKey and event.pressed and not event.echo:
		var key := event as InputEventKey
		if key.keycode == KEY_PAGEUP:
			scroll_by(-PAGE_STEP)
			_mark_handled()
			return
		if key.keycode == KEY_PAGEDOWN or key.keycode == KEY_SPACE:
			scroll_by(PAGE_STEP)
			_mark_handled()
			return
		if key.keycode == KEY_HOME:
			scroll_by(-float(max_scroll()))
			_mark_handled()
			return
		if key.keycode == KEY_END:
			scroll_by(float(max_scroll()))
			_mark_handled()
			return
	if event is InputEventJoypadMotion:
		var motion := event as InputEventJoypadMotion
		if motion.axis == JOY_AXIS_LEFT_Y and absf(motion.axis_value) >= 0.5:
			scroll_by(120.0 if motion.axis_value > 0.0 else -120.0)
			_mark_handled()
			return
	if controls != null:
		var action: String = controls.action_for_event(event, ["menu"])
		if action == "cancel" or action == "manual":
			close()
			_mark_handled()
			return
		if action == "menu_down":
			scroll_by(SCROLL_STEP)
			_mark_handled()
			return
		if action == "menu_up":
			scroll_by(-SCROLL_STEP)
			_mark_handled()
			return
		if action == "confirm":
			scroll_by(PAGE_STEP)
			_mark_handled()


func _mark_handled() -> void:
	var viewport := get_viewport()
	if viewport != null:
		viewport.set_input_as_handled()
