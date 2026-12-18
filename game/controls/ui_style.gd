extends RefCounted
## Applies the display (UI) settings to real controls: text size, interface
## spacing, high contrast text, reduce motion helpers and colorblind markers are
## handled by the screens through this one helper. Default settings keep the
## existing look and size: the helper saves each node's original override and
## restores it when the setting returns to default.

const TEXT_MULTIPLIER := {
	"small": 0.85,
	"normal": 1.0,
	"large": 1.18,
	"extra_large": 1.4,
}
const HIGH_CONTRAST_COLOR := Color(1.0, 0.95, 0.35, 1.0)
const BUTTON_COLOR_NAMES := ["font_hover_color", "font_pressed_color", "font_focus_color"]


static func text_size_multiplier(values: Dictionary) -> float:
	var size := String(values.get("text_size", "normal"))
	return float(TEXT_MULTIPLIER.get(size, 1.0))


static func interface_scale(values: Dictionary) -> float:
	return clampf(float(values.get("interface_scale", 1.0)), 0.75, 1.5)


static func font_multiplier(values: Dictionary) -> float:
	return text_size_multiplier(values) * interface_scale(values)


static func apply_tree(root: Node, values: Dictionary) -> void:
	if root == null:
		return
	var font_mult := font_multiplier(values)
	var space_mult := interface_scale(values)
	var high_contrast := bool(values.get("high_contrast", false))
	_apply_node(root, font_mult, space_mult, high_contrast)
	for child: Node in root.get_children():
		apply_tree(child, values)


static func _apply_node(
	node: Node, font_mult: float, space_mult: float, high_contrast: bool
) -> void:
	if not node is Control:
		return
	var control := node as Control
	if control is Label or control is Button or control is LineEdit:
		_apply_font_size(control, font_mult)
		_apply_font_color(control, high_contrast)
	if control is MarginContainer:
		for side: String in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
			_apply_constant(control, side, space_mult)
	elif control is BoxContainer or control is GridContainer:
		_apply_constant(control, "separation", space_mult)


static func _apply_font_size(control: Control, multiplier: float) -> void:
	if not control.has_meta("_ui_base_font_size"):
		control.set_meta("_ui_base_font_size", control.get_theme_font_size("font_size"))
		control.set_meta("_ui_had_font_override", control.has_theme_font_size_override("font_size"))
	var base := int(control.get_meta("_ui_base_font_size"))
	if is_equal_approx(multiplier, 1.0):
		if bool(control.get_meta("_ui_had_font_override")):
			control.add_theme_font_size_override("font_size", base)
		else:
			control.remove_theme_font_size_override("font_size")
		return
	control.add_theme_font_size_override(
		"font_size", maxi(8, int(round(float(base) * multiplier)))
	)


static func _apply_font_color(control: Control, high_contrast: bool) -> void:
	if not control.has_meta("_ui_base_font_color"):
		control.set_meta("_ui_had_color_override", control.has_theme_color_override("font_color"))
		control.set_meta("_ui_base_font_color", control.get_theme_color("font_color"))
	if high_contrast:
		control.add_theme_color_override("font_color", HIGH_CONTRAST_COLOR)
		if control is Button:
			for color_name: String in BUTTON_COLOR_NAMES:
				control.add_theme_color_override(color_name, HIGH_CONTRAST_COLOR)
		return
	var base_color: Color = control.get_meta("_ui_base_font_color")
	if bool(control.get_meta("_ui_had_color_override")):
		control.add_theme_color_override("font_color", base_color)
	else:
		control.remove_theme_color_override("font_color")
	if control is Button:
		for color_name: String in BUTTON_COLOR_NAMES:
			control.remove_theme_color_override(color_name)


static func _apply_constant(control: Control, constant_name: String, multiplier: float) -> void:
	var key := "_ui_base_constant_" + constant_name
	if not control.has_meta(key):
		var resolved := control.get_theme_constant(constant_name)
		control.set_meta(key, resolved)
		control.set_meta(key + "_had", control.has_theme_constant_override(constant_name))
	var base := int(control.get_meta(key))
	if is_equal_approx(multiplier, 1.0):
		if bool(control.get_meta(key + "_had")):
			control.add_theme_constant_override(constant_name, base)
		else:
			control.remove_theme_constant_override(constant_name)
		return
	control.add_theme_constant_override(
		constant_name, maxi(0, int(round(float(base) * multiplier)))
	)


## The plain marker word for a fight tell when the colorblind-safe option is on.
static func tell_marker(tell: String) -> String:
	match tell.to_upper().strip_edges():
		"HEAD":
			return "ROUND"
		"BODY":
			return "BOX"
		"LEGS":
			return "POINT"
		_:
			return "MARK"
