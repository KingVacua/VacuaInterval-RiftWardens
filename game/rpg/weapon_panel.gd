extends PanelContainer
# gdlint: disable=max-public-methods,max-file-lines
signal action_sent(action: String, payload: Dictionary)

## The forge and weapon panel: forge a weapon from the server view, read each
## weapon in plain words, see every trait, enhance or harden a weapon with its
## cost and risk shown first, and read the law refusal on a gun item.
##
## Names, counts, designs, parts, materials, traits and the gun rule come from
## the server view. The forge costs, heat and quench names and effect words
## come from game/world/weapons.json. Nothing here rolls a die or decides a
## rule: every action goes to the server and the server answer comes back in
## the view.

const CONFIG_PATH := "res://world/weapons.json"
const UiStyle := preload("res://controls/ui_style.gd")
const TAB_NAMES := ["forge", "weapons", "enhance", "harden"]
const TAB_LABELS := {
	"forge": "Forge",
	"weapons": "Weapons",
	"enhance": "Enhance",
	"harden": "Harden",
}
const SLOTS := ["head", "guard", "grip"]
const SLOT_LABELS := {"head": "Head", "guard": "Guard", "grip": "Grip"}
const STAT_LABELS := {
	"edge": "Edge",
	"damage_min": "Low damage",
	"damage_max": "High damage",
	"speed": "Speed",
	"poise": "Poise",
	"wear": "Wear",
	"reach": "Reach",
	"weight": "Weight",
	"repair_need": "Repair need",
}

var _controls
var _settings
var _host: Node = null
var _built := false
var _config: Dictionary = {}
var _weapons_view: Dictionary = {}
var _server_line := ""
var _tab := "forge"
var _active := false
var _signature := ""
var _pending_scroll := ""
var _section_nodes: Dictionary = {}
var _option_nodes: Dictionary = {}
var _action_buttons: Dictionary = {}
var _sent_actions: Array = []
var _forge := {
	"design": "",
	"parts": {"head": "", "guard": "", "grip": ""},
	"materials": {"head": "", "guard": "", "grip": ""},
	"heat": "",
	"quench": "",
}
var _selected_weapon := ""
var _harden_weapon := ""
var _enhance_mode := "stat"
var _enhance_stat := ""

var _title_label: Label
var _hint_label: Label
var _status_label: Label
var _scroll: ScrollContainer
var _content: VBoxContainer
var _close_button: Button
var _tab_buttons: Dictionary = {}
var _tab_bar: HBoxContainer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visibility_changed.connect(_on_visibility_changed)
	if not _built:
		_build()
	if _config.is_empty():
		_config = _load_config()
	refresh()


func _exit_tree() -> void:
	_active = false


func _process(_delta: float) -> void:
	_bind_host()
	_sync_host_view()
	if visible:
		refresh()


## The online client holds the server view and controls. Bind to it when this
## panel is a child of the client, so the client scene needs no extra wiring.
func _bind_host() -> void:
	if _host != null:
		return
	if not is_inside_tree():
		return
	var parent := get_parent()
	if parent == null or not parent.has_method("town_visible"):
		return
	var host_controls: Variant = parent.get("controls")
	if host_controls == null:
		return
	_host = parent
	if _controls == null:
		_controls = host_controls


func _sync_host_view() -> void:
	if _host == null:
		return
	if _controls == null:
		_controls = _host.get("controls")
	if visible and not _host.town_visible() and not _host.game_visible():
		close()
	var view_raw: Variant = _host.get("view")
	var view_now: Dictionary = view_raw if typeof(view_raw) == TYPE_DICTIONARY else {}
	var raw_weapons: Variant = view_now.get("weapons", null)
	if typeof(raw_weapons) != TYPE_DICTIONARY:
		return
	var next_view: Dictionary = raw_weapons
	var next_line := String(view_now.get("line", ""))
	if next_line == String(next_view.get("text", "")) or next_line.find("\n") >= 0:
		next_line = ""
	if JSON.stringify(next_view) == JSON.stringify(_weapons_view) and next_line == _server_line:
		return
	show_weapons(next_view, next_line)


func _load_config() -> Dictionary:
	if not FileAccess.file_exists(CONFIG_PATH):
		return {}
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(CONFIG_PATH)) != OK:
		return {}
	if typeof(json.data) != TYPE_DICTIONARY:
		return {}
	return json.data as Dictionary


func setup(controls_manager = null, settings_manager = null) -> void:
	_controls = controls_manager
	_settings = settings_manager
	if _settings != null and is_inside_tree() and _built:
		UiStyle.apply_tree(self, _settings.values)


## Shows one weapons view and optional server line. This is the only data
## input; every label is rebuilt from it.
func show_weapons(weapons_view: Dictionary, line: String = "", config_override := {}) -> void:
	_weapons_view = (
		weapons_view.duplicate(true)
		if typeof(weapons_view) == TYPE_DICTIONARY
		else {}
	)
	_server_line = line
	if typeof(config_override) == TYPE_DICTIONARY and not (config_override as Dictionary).is_empty():
		_config = (config_override as Dictionary).duplicate(true)
	elif _config.is_empty():
		_config = _load_config()
	_ensure_selections()
	refresh()


func open(tab_name: String = "") -> void:
	if TAB_NAMES.has(tab_name):
		_tab = tab_name
	_bind_host()
	_sync_host_view()
	_active = true
	visible = true
	refresh()
	if _close_button != null:
		_close_button.grab_focus()


func close() -> void:
	visible = false
	_active = false


func toggle() -> void:
	if visible:
		close()
	else:
		open()


func is_open() -> bool:
	return visible


func active_tab() -> String:
	return _tab


func set_tab(tab_name: String) -> void:
	if TAB_NAMES.has(tab_name):
		_tab = tab_name
	refresh()


## Selects one forge choice by its option key and item id. Returns false when
## the id is not in the current server view.
func select_option(key: String, option_id: String) -> bool:
	var option := option_for(key)
	if option == null:
		return false
	for index in option.item_count:
		if String(option.get_item_metadata(index)) == option_id:
			option.select(index)
			_apply_choice(key, option_id)
			return true
	return false


func select_weapon(weapon_id: String) -> void:
	_selected_weapon = weapon_id
	refresh()


func set_harden_weapon(weapon_id: String) -> void:
	_harden_weapon = weapon_id
	refresh()


func set_enhance_mode(mode: String) -> void:
	if mode == "stat" or mode == "trait":
		_enhance_mode = mode
	refresh()


func set_enhance_stat(stat_id: String) -> void:
	_enhance_stat = stat_id
	refresh()


func option_for(key: String) -> OptionButton:
	var raw: Variant = _option_nodes.get(key, null)
	if raw == null or not is_instance_valid(raw):
		return null
	return raw as OptionButton


func action_button(action_id: String) -> Button:
	var raw: Variant = _action_buttons.get(action_id, null)
	if raw == null or not is_instance_valid(raw):
		return null
	return raw as Button


func sent_actions() -> Array:
	return _sent_actions.duplicate(true)


func scroll_to_section(section: String) -> void:
	_pending_scroll = section
	_apply_scroll.call_deferred()


func forge_payload() -> Dictionary:
	return {
		"design": String(_forge.get("design", "")),
		"parts": (_forge.get("parts", {}) as Dictionary).duplicate(),
		"materials": (_forge.get("materials", {}) as Dictionary).duplicate(),
		"heat": String(_forge.get("heat", "")),
		"quench": String(_forge.get("quench", "")),
	}


func panel_text() -> String:
	var parts := PackedStringArray()
	for label: Label in _all_labels(self):
		if label.visible and not label.text.is_empty():
			parts.append(label.text)
	for key: String in _option_nodes:
		var option: OptionButton = _option_nodes[key]
		if option.visible and option.item_count > 0 and option.selected >= 0:
			parts.append(option.get_item_text(option.selected))
	for child: Node in _content.get_children():
		_collect_static_text(child, parts)
	return "\n".join(parts)


func _collect_static_text(node: Node, parts: PackedStringArray) -> void:
	if node is Label:
		return
	if node is OptionButton:
		var option := node as OptionButton
		if option.item_count > 0 and option.selected >= 0:
			parts.append(option.get_item_text(option.selected))
		return
	if node is Button:
		var button := node as Button
		if not button.text.is_empty():
			parts.append(button.text)
		return
	for child: Node in node.get_children():
		_collect_static_text(child, parts)


static func _plain(raw: String) -> String:
	var text := raw.strip_edges()
	if text.begins_with("PLACEHOLDER:"):
		text = text.substr("PLACEHOLDER:".length()).strip_edges()
	return text


func _all_labels(node: Node) -> Array:
	var out: Array = []
	if node is Label:
		out.append(node)
	for child: Node in node.get_children():
		out.append_array(_all_labels(child))
	return out


func _build() -> void:
	_built = true
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.115, 0.13, 0.15, 0.985)
	style.border_color = Color(0.32, 0.36, 0.4, 1.0)
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	add_theme_stylebox_override("panel", style)
	var margin := MarginContainer.new()
	margin.name = "Margin"
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 20)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_bottom", 10)
	add_child(margin)
	var rows := VBoxContainer.new()
	rows.name = "Rows"
	rows.add_theme_constant_override("separation", 5)
	margin.add_child(rows)
	var header := HBoxContainer.new()
	header.name = "Header"
	header.add_theme_constant_override("separation", 12)
	rows.add_child(header)
	_title_label = Label.new()
	_title_label.name = "Title"
	_title_label.text = "The Forge"
	_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_label.add_theme_font_size_override("font_size", 26)
	_title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	header.add_child(_title_label)
	_hint_label = Label.new()
	_hint_label.name = "Hint"
	_hint_label.add_theme_font_size_override("font_size", 13)
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rows.add_child(_hint_label)
	_tab_bar = HBoxContainer.new()
	_tab_bar.name = "Tabs"
	_tab_bar.add_theme_constant_override("separation", 6)
	rows.add_child(_tab_bar)
	for tab_key: String in TAB_NAMES:
		var tab_button := Button.new()
		tab_button.name = "Tab_" + tab_key
		tab_button.text = String(TAB_LABELS[tab_key])
		tab_button.toggle_mode = true
		tab_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab_button.custom_minimum_size = Vector2(0, 34)
		tab_button.add_theme_font_size_override("font_size", 16)
		tab_button.pressed.connect(_on_tab_pressed.bind(tab_key))
		_tab_bar.add_child(tab_button)
		_tab_buttons[tab_key] = tab_button
	_status_label = Label.new()
	_status_label.name = "StatusLine"
	_status_label.add_theme_font_size_override("font_size", 15)
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rows.add_child(_status_label)
	_scroll = ScrollContainer.new()
	_scroll.name = "Scroll"
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	rows.add_child(_scroll)
	_content = VBoxContainer.new()
	_content.name = "Content"
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", 4)
	_scroll.add_child(_content)
	var footer := HBoxContainer.new()
	footer.name = "Footer"
	footer.add_theme_constant_override("separation", 12)
	rows.add_child(footer)
	var spacer := Control.new()
	spacer.name = "Spacer"
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(spacer)
	_close_button = Button.new()
	_close_button.name = "Close"
	_close_button.text = "Close"
	_close_button.custom_minimum_size = Vector2(110, 38)
	_close_button.add_theme_font_size_override("font_size", 16)
	_close_button.pressed.connect(close)
	footer.add_child(_close_button)


func _on_tab_pressed(tab_key: String) -> void:
	_tab = tab_key
	refresh()


func _on_visibility_changed() -> void:
	if visible:
		refresh()


func _input(event: InputEvent) -> void:
	if not visible or _controls == null:
		return
	var action: String = _controls.action_for_event(event, ["town", "menu"])
	if action == "cancel":
		close()
		var viewport := get_viewport()
		if viewport != null:
			viewport.set_input_as_handled()


func refresh() -> void:
	if not _built or not is_node_ready():
		return
	_ensure_selections()
	var signature := JSON.stringify([
		_weapons_view,
		_server_line,
		_tab,
		_forge,
		_selected_weapon,
		_harden_weapon,
		_enhance_mode,
		_enhance_stat,
	])
	if signature == _signature and not _content.get_child_count() == 0:
		return
	_signature = signature
	_title_label.text = _title_text()
	_hint_label.text = _hint_text()
	_status_label.text = _server_line
	_status_label.visible = not _server_line.is_empty()
	for tab_key: String in TAB_NAMES:
		var button: Button = _tab_buttons.get(tab_key, null)
		if button != null:
			button.button_pressed = tab_key == _tab
	_clear_content()
	match _tab:
		"forge":
			_build_forge_tab()
		"weapons":
			_build_weapons_tab()
		"enhance":
			_build_enhance_tab()
		"harden":
			_build_harden_tab()
	if _settings != null:
		UiStyle.apply_tree(self, _settings.values)
	if not _pending_scroll.is_empty():
		_apply_scroll.call_deferred()


func _apply_scroll() -> void:
	if _pending_scroll.is_empty() or _scroll == null:
		return
	var node: Variant = _section_nodes.get(_pending_scroll, null)
	if node is Control and is_instance_valid(node):
		_scroll.ensure_control_visible(node as Control)
	_pending_scroll = ""


func _clear_content() -> void:
	for child: Node in _content.get_children():
		_content.remove_child(child)
		child.queue_free()
	_section_nodes.clear()
	_option_nodes.clear()
	_action_buttons.clear()


func _title_text() -> String:
	var raw_forge: Variant = _weapons_view.get("forge", {})
	var forge: Dictionary = raw_forge if typeof(raw_forge) == TYPE_DICTIONARY else {}
	var forge_name := _plain(String(forge.get("name", "")))
	if forge_name.is_empty():
		forge_name = _plain(String((_config.get("forge", {}) as Dictionary).get("name", "")))
	if forge_name.is_empty():
		forge_name = "The Forge"
	return forge_name


func _hint_text() -> String:
	var raw_skill: Variant = _weapons_view.get("skill", {})
	if typeof(raw_skill) == TYPE_DICTIONARY and not (raw_skill as Dictionary).is_empty():
		var line := _plain(String((raw_skill as Dictionary).get("line", "")))
		if not line.is_empty():
			return line
	return "Pick parts, materials, heat and quench, then make a weapon."


func _ensure_selections() -> void:
	var designs := _design_rows()
	if designs.is_empty():
		_forge["design"] = ""
	else:
		var design := String(_forge.get("design", ""))
		if _find_row(designs, design).is_empty():
			_forge["design"] = String(designs[0].get("id", ""))
			for raw: Variant in designs:
				var row: Dictionary = raw
				if bool(row.get("available", false)):
					_forge["design"] = String(row.get("id", ""))
					break
	for slot: String in SLOTS:
		var parts := _part_rows(slot)
		var parts_map: Dictionary = _forge.get("parts", {})
		var part_id := String(parts_map.get(slot, ""))
		if parts.is_empty():
			parts_map[slot] = ""
		elif _find_row(parts, part_id).is_empty():
			parts_map[slot] = String(parts[0].get("id", ""))
		_forge["parts"] = parts_map
		var mats := _material_rows()
		var mats_map: Dictionary = _forge.get("materials", {})
		var mat_id := String(mats_map.get(slot, ""))
		if mats.is_empty():
			mats_map[slot] = ""
		elif _find_row(mats, mat_id).is_empty():
			var picked := String(mats[0].get("id", ""))
			for raw: Variant in mats:
				var row: Dictionary = raw
				if int(row.get("count", 0)) > 0:
					picked = String(row.get("id", ""))
					break
			mats_map[slot] = picked
		_forge["materials"] = mats_map
	var heats := _process_rows("heats")
	if heats.is_empty():
		_forge["heat"] = ""
	elif _find_row(heats, String(_forge.get("heat", ""))).is_empty():
		_forge["heat"] = String(heats[0].get("id", ""))
	var quenches := _process_rows("quenches")
	if quenches.is_empty():
		_forge["quench"] = ""
	elif _find_row(quenches, String(_forge.get("quench", ""))).is_empty():
		_forge["quench"] = String(quenches[0].get("id", ""))
	var records := _weapon_rows()
	if records.is_empty():
		_selected_weapon = ""
		_harden_weapon = ""
	else:
		if _weapon_by_id(_selected_weapon).is_empty():
			_selected_weapon = String(records[0].get("id", ""))
		if _weapon_by_id(_harden_weapon).is_empty():
			_harden_weapon = String(records[0].get("id", ""))
	var stats := _enhance_stats()
	if stats.is_empty():
		_enhance_stat = ""
	elif not stats.has(_enhance_stat):
		_enhance_stat = String(stats[0])


func _apply_choice(key: String, option_id: String) -> void:
	match key:
		"design":
			_forge["design"] = option_id
		"head", "guard", "grip":
			var parts: Dictionary = _forge.get("parts", {})
			parts[key] = option_id
			_forge["parts"] = parts
		"head_material", "guard_material", "grip_material":
			var slot := key.trim_suffix("_material")
			var mats: Dictionary = _forge.get("materials", {})
			mats[slot] = option_id
			_forge["materials"] = mats
		"heat":
			_forge["heat"] = option_id
		"quench":
			_forge["quench"] = option_id
		"enhance_weapon":
			_selected_weapon = option_id
		"enhance_mode":
			_enhance_mode = option_id
		"enhance_stat":
			_enhance_stat = option_id
		"harden_weapon":
			_harden_weapon = option_id
	refresh()


func _on_option_selected(index: int, key: String) -> void:
	var option := option_for(key)
	if option == null or index < 0 or index >= option.item_count:
		return
	_apply_choice(key, String(option.get_item_metadata(index)))


func _add_heading(text: String, size: int = 18, section: String = "") -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_child(label)
	if not section.is_empty():
		_section_nodes[section] = label
	return label


func _add_line(text: String, size: int = 15, line_name: String = "") -> Label:
	var label := Label.new()
	if not line_name.is_empty():
		label.name = line_name
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_child(label)
	return label


func _add_part_row(
	key: String,
	label_text: String,
	part_entries: Array,
	part_selected: String,
	material_entries: Array,
	material_selected: String
) -> void:
	var row := HBoxContainer.new()
	row.name = "Row_" + key
	row.add_theme_constant_override("separation", 8)
	_content.add_child(row)
	var label := Label.new()
	label.text = label_text
	label.custom_minimum_size = Vector2(54, 0)
	label.add_theme_font_size_override("font_size", 15)
	row.add_child(label)
	row.add_child(_make_option(key, part_entries, part_selected, false))
	row.add_child(_make_option(key + "_material", material_entries, material_selected, false))


func _make_option(
	key: String, entries: Array, selected_id: String, disabled: bool
) -> OptionButton:
	var option := OptionButton.new()
	option.name = "Option_" + key
	option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	option.custom_minimum_size = Vector2(0, 30)
	option.add_theme_font_size_override("font_size", 15)
	option.fit_to_longest_item = false
	for raw: Variant in entries:
		var entry: Dictionary = raw
		option.add_item(String(entry.get("text", "")))
		var index := option.item_count - 1
		option.set_item_metadata(index, String(entry.get("id", "")))
		if String(entry.get("id", "")) == selected_id:
			option.select(index)
	option.disabled = disabled
	option.item_selected.connect(_on_option_selected.bind(key))
	_option_nodes[key] = option
	return option


func _add_option_row(
	key: String,
	label_text: String,
	entries: Array,
	selected_id: String,
	disabled: bool = false
) -> OptionButton:
	var row := HBoxContainer.new()
	row.name = "Row_" + key
	row.add_theme_constant_override("separation", 10)
	_content.add_child(row)
	var label := Label.new()
	label.text = label_text
	label.custom_minimum_size = Vector2(132, 0)
	label.add_theme_font_size_override("font_size", 15)
	row.add_child(label)
	var option := _make_option(key, entries, selected_id, disabled)
	row.add_child(option)
	return option


func _add_action_button(
	action_id: String, text: String, disabled: bool, callback: Callable
) -> Button:
	var button := Button.new()
	button.name = "Action_" + action_id
	button.text = text
	button.custom_minimum_size = Vector2(0, 36)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_font_size_override("font_size", 16)
	button.disabled = disabled
	button.pressed.connect(callback)
	_content.add_child(button)
	_action_buttons[action_id] = button
	return button


func _send(action: String, payload: Dictionary) -> void:
	_sent_actions.append({"action": action, "payload": payload.duplicate(true)})
	action_sent.emit(action, payload)
	if _host != null and _host.has_method("send"):
		_host.call("send", action, payload)


func _build_forge_tab() -> void:
	var design_id := String(_forge.get("design", ""))
	var design_entries: Array = []
	for raw: Variant in _design_rows():
		var row: Dictionary = raw
		var text := _plain(String(row.get("name", row.get("id", ""))))
		text += " — ready" if bool(row.get("available", false)) else " — not yet discovered"
		design_entries.append({"id": String(row.get("id", "")), "text": text})
	_add_heading("Design", 18)
	_add_option_row("design", "Design", design_entries, design_id)
	var design_row := _find_row(_design_rows(), design_id)
	if not design_row.is_empty():
		var description := _plain(String(design_row.get("description", "")))
		if not description.is_empty():
			_add_line(description, 14, "DesignDescription")
		if not bool(design_row.get("available", false)):
			_add_line(
				"Not yet discovered. This design cannot be made until you find it.",
				15,
				"DesignLockedLine"
			)
		else:
			var requires := String(design_row.get("requires_discovery", ""))
			if not requires.is_empty():
				_add_line("Discovery found: " + requires + ".", 14, "DesignFoundLine")
	_add_heading("Parts and materials", 18)
	var material_entries: Array = []
	for raw: Variant in _material_rows():
		var row: Dictionary = raw
		var count := int(row.get("count", 0))
		var stock := "have %d" % count if count > 0 else "none in stock"
		material_entries.append(
			{
				"id": String(row.get("id", "")),
				"text": "%s — %s" % [_plain(String(row.get("name", row.get("id", "")))), stock],
			}
		)
	for slot: String in SLOTS:
		var part_entries: Array = []
		for raw: Variant in _part_rows(slot):
			var row: Dictionary = raw
			part_entries.append(
				{
					"id": String(row.get("id", "")),
					"text": _plain(String(row.get("name", row.get("id", "")))),
				}
			)
		var parts_map: Dictionary = _forge.get("parts", {})
		var mats_map: Dictionary = _forge.get("materials", {})
		_add_part_row(
			slot,
			String(SLOT_LABELS[slot]),
			part_entries,
			String(parts_map.get(slot, "")),
			material_entries,
			String(mats_map.get(slot, ""))
		)
	_add_line(_stock_line(), 15, "StockLine")
	_add_heading("Heat and quench", 18)
	var heat_entries: Array = []
	for raw: Variant in _process_rows("heats"):
		var row: Dictionary = raw
		heat_entries.append(
			{
				"id": String(row.get("id", "")),
				"text": _plain(String(row.get("name", row.get("id", "")))),
			}
		)
	_add_option_row("heat", "Heat", heat_entries, String(_forge.get("heat", "")))
	var heat_effect := _mods_words(_process_mods("heats", String(_forge.get("heat", ""))))
	if not heat_effect.is_empty():
		_add_line("Heat effect: " + heat_effect + ".", 14, "HeatEffectLine")
	var quench_entries: Array = []
	for raw: Variant in _process_rows("quenches"):
		var row: Dictionary = raw
		quench_entries.append(
			{
				"id": String(row.get("id", "")),
				"text": _plain(String(row.get("name", row.get("id", "")))),
			}
		)
	_add_option_row("quench", "Quench", quench_entries, String(_forge.get("quench", "")))
	var quench_effect := _mods_words(_process_mods("quenches", String(_forge.get("quench", ""))))
	if not quench_effect.is_empty():
		_add_line("Quench effect: " + quench_effect + ".", 14, "QuenchEffectLine")
	_add_line(_forge_cost_line(), 15, "CostLine")
	var block_line := _forge_block_line()
	if not block_line.is_empty():
		_add_line(block_line, 15, "ForgeBlockLine")
	_add_action_button("make", "Make the weapon", not block_line.is_empty(), _on_make_pressed)


func _on_make_pressed() -> void:
	if not _forge_block_line().is_empty():
		return
	_send("weapon_make", forge_payload())


func _build_weapons_tab() -> void:
	var records := _weapon_rows()
	if records.is_empty():
		_add_line("You have no weapons yet.", 16, "NoWeaponsLine")
	else:
		for raw: Variant in records:
			var record: Dictionary = raw
			_add_weapon_card(record)
	_add_heading("Trait list", 18, "traits")
	_add_line(
		"Every trait the server can put on a weapon, in plain words.",
		14,
		"TraitListHint"
	)
	for raw: Variant in _trait_rows():
		var row: Dictionary = raw
		var trait_id := String(row.get("id", ""))
		var trait_name := _plain(String(row.get("name", trait_id)))
		var effect := _mods_words(_trait_mods(trait_id))
		var text := trait_name if effect.is_empty() else trait_name + " — " + effect
		_add_line(text, 14, "TraitRow_" + trait_id)


func _add_weapon_card(record: Dictionary) -> void:
	var weapon_id := String(record.get("id", ""))
	var design_name := _plain(String(record.get("design_name", record.get("design", ""))))
	_add_heading(design_name, 18)
	for line: Variant in _weapon_stat_lines(record):
		_add_line(String(line), 14, "WeaponStat_" + weapon_id)
	if String(record.get("kind", "melee")) == "gun":
		_add_line("Law refusal: " + _gun_refusal_text(), 15, "WeaponLaw_" + weapon_id)
		if _carried_gun_open(record):
			_add_line("This gun is carried in the open, so the guard refuses it.", 15, "GunOpenLine")
	var carried_raw: Variant = _weapons_view.get("carried", {})
	var carried: Dictionary = carried_raw if typeof(carried_raw) == TYPE_DICTIONARY else {}
	var is_carried := String(carried.get("id", "")) == weapon_id
	if is_carried:
		var concealed := bool((_weapons_view.get("carried", {}) as Dictionary).get("concealed", false))
		_add_line(
			"You carry this weapon concealed." if concealed else "You carry this weapon in the open.",
			14,
			"CarriedLine_" + weapon_id
		)


func _build_enhance_tab() -> void:
	_add_heading("Enhance a weapon", 18)
	var records := _weapon_rows()
	if records.is_empty():
		_add_line("You have no weapons to enhance.", 16, "NoWeaponsLine")
		_add_action_button("enhance", "Enhance the weapon", true, _on_enhance_pressed)
		return
	var weapon_entries: Array = []
	for raw: Variant in records:
		var record: Dictionary = raw
		weapon_entries.append(
			{"id": String(record.get("id", "")), "text": _weapon_option_text(record)}
		)
	_add_option_row("enhance_weapon", "Weapon", weapon_entries, _selected_weapon)
	var record := _weapon_by_id(_selected_weapon)
	if record.is_empty():
		_add_line("Pick a weapon to enhance.", 15, "EnhanceBlockLine")
		_add_action_button("enhance", "Enhance the weapon", true, _on_enhance_pressed)
		return
	for line: Variant in _weapon_stat_lines(record):
		_add_line(String(line), 14, "EnhanceWeaponStat")
	if String(record.get("kind", "melee")) == "gun":
		_add_line("Law refusal: " + _gun_refusal_text(), 15, "LawLine")
		_add_action_button("enhance", "Enhance the weapon", true, _on_enhance_pressed)
		return
	_add_option_row(
		"enhance_mode",
		"Enhance",
		[
			{"id": "stat", "text": "Raise a stat"},
			{"id": "trait", "text": "Add a trait"},
		],
		_enhance_mode
	)
	var stat_entries: Array = []
	for stat_id: Variant in _enhance_stats():
		stat_entries.append(
			{
				"id": String(stat_id),
				"text": _plain(String(STAT_LABELS.get(String(stat_id), String(stat_id)))),
			}
		)
	_add_option_row(
		"enhance_stat",
		"Stat to raise",
		stat_entries,
		_enhance_stat,
		_enhance_mode == "trait"
	)
	_add_line(_enhance_cost_line(), 15, "CostLine")
	_add_line(_enhance_risk_line(), 15, "RiskLine")
	var ready_line := _enhance_ready_line()
	if not ready_line.is_empty():
		_add_line(ready_line, 15, "ReadyLine")
	var lack_line := _enhance_lack_line()
	if not lack_line.is_empty():
		_add_line(lack_line, 15, "LackLine")
	var disabled := (
		not lack_line.is_empty() or not ready_line.is_empty() or _enhance_stats().is_empty()
	)
	_add_action_button("enhance", "Enhance the weapon", disabled, _on_enhance_pressed)


func _on_enhance_pressed() -> void:
	var record := _weapon_by_id(_selected_weapon)
	if record.is_empty() or String(record.get("kind", "melee")) == "gun":
		return
	if not _enhance_lack_line().is_empty() or not _enhance_ready_line().is_empty():
		return
	var payload := {"weapon": _selected_weapon, "mode": _enhance_mode}
	if _enhance_mode == "stat":
		payload["stat"] = _enhance_stat
	_send("weapon_enhance", payload)


func _build_harden_tab() -> void:
	_add_heading("Harden a weapon", 18)
	var records := _weapon_rows()
	if records.is_empty():
		_add_line("You have no weapons to harden.", 16, "NoWeaponsLine")
		_add_action_button("harden", "Harden the weapon", true, _on_harden_pressed)
		return
	var weapon_entries: Array = []
	for raw: Variant in records:
		var record: Dictionary = raw
		weapon_entries.append(
			{"id": String(record.get("id", "")), "text": _weapon_option_text(record)}
		)
	_add_option_row("harden_weapon", "Weapon", weapon_entries, _harden_weapon)
	var record := _weapon_by_id(_harden_weapon)
	if record.is_empty():
		_add_line("Pick a weapon to harden.", 15, "HardenBlockLine")
		_add_action_button("harden", "Harden the weapon", true, _on_harden_pressed)
		return
	for line: Variant in _weapon_stat_lines(record):
		_add_line(String(line), 15, "HardenWeaponStat")
	if String(record.get("kind", "melee")) == "gun":
		_add_line("Law refusal: " + _gun_refusal_text(), 15, "LawLine")
		_add_action_button("harden", "Harden the weapon", true, _on_harden_pressed)
		return
	var max_steps := maxi(0, int((_config.get("hardening", {}) as Dictionary).get("max_steps", 0)))
	var steps := int(record.get("hardening", 0))
	var full := steps >= max_steps
	if full:
		_add_line("This weapon cannot be hardened further.", 15, "HardenBlockLine")
	else:
		_add_line("Hardening step %d of %d." % [steps + 1, max_steps], 15, "StepLine")
	_add_line(_harden_cost_line(), 15, "CostLine")
	_add_line(_harden_risk_line(), 15, "RiskLine")
	_add_action_button("harden", "Harden the weapon", full, _on_harden_pressed)


func _on_harden_pressed() -> void:
	var record := _weapon_by_id(_harden_weapon)
	if record.is_empty() or String(record.get("kind", "melee")) == "gun":
		return
	var max_steps := maxi(0, int((_config.get("hardening", {}) as Dictionary).get("max_steps", 0)))
	if int(record.get("hardening", 0)) >= max_steps:
		return
	_send("weapon_harden", {"weapon": _harden_weapon})


func _design_rows() -> Array:
	var raw: Variant = _weapons_view.get("designs", [])
	if typeof(raw) != TYPE_ARRAY:
		return []
	var gun_ids := _gun_ids()
	var out: Array = []
	for entry: Variant in raw:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var row: Dictionary = entry
		var row_id := String(row.get("id", ""))
		if row_id.is_empty() or gun_ids.has(row_id):
			continue
		out.append(row)
	return out


func _gun_ids() -> Dictionary:
	var out: Dictionary = {}
	var raw_rule: Variant = _weapons_view.get("gun_rule", {})
	if typeof(raw_rule) == TYPE_DICTIONARY:
		var designs: Variant = (raw_rule as Dictionary).get("designs", [])
		if typeof(designs) == TYPE_ARRAY:
			for entry: Variant in designs:
				if typeof(entry) == TYPE_DICTIONARY:
					out[String((entry as Dictionary).get("id", ""))] = true
	var raw_cfg: Variant = _config.get("gun_rule", {})
	if typeof(raw_cfg) == TYPE_DICTIONARY:
		var cfg_designs: Variant = (raw_cfg as Dictionary).get("designs", [])
		if typeof(cfg_designs) == TYPE_ARRAY:
			for entry: Variant in cfg_designs:
				if typeof(entry) == TYPE_DICTIONARY:
					out[String((entry as Dictionary).get("id", ""))] = true
	return out


func _part_rows(slot: String) -> Array:
	var raw_parts: Variant = _weapons_view.get("parts", {})
	if typeof(raw_parts) != TYPE_DICTIONARY:
		return []
	var raw: Variant = (raw_parts as Dictionary).get(slot, [])
	return raw if typeof(raw) == TYPE_ARRAY else []


func _material_rows() -> Array:
	var raw: Variant = _weapons_view.get("materials", [])
	return raw if typeof(raw) == TYPE_ARRAY else []


func _trait_rows() -> Array:
	var raw: Variant = _weapons_view.get("traits", [])
	return raw if typeof(raw) == TYPE_ARRAY else []


func _weapon_rows() -> Array:
	var raw: Variant = _weapons_view.get("weapons", [])
	return raw if typeof(raw) == TYPE_ARRAY else []


func _process_rows(key: String) -> Array:
	var raw: Variant = _config.get(key, [])
	return raw if typeof(raw) == TYPE_ARRAY else []


func _process_mods(key: String, process_id: String) -> Dictionary:
	var row := _find_row(_process_rows(key), process_id)
	var raw_mods: Variant = row.get("mods", {})
	return raw_mods if typeof(raw_mods) == TYPE_DICTIONARY else {}


func _find_row(rows: Array, row_id: String) -> Dictionary:
	if row_id.is_empty():
		return {}
	for raw: Variant in rows:
		if typeof(raw) == TYPE_DICTIONARY and String((raw as Dictionary).get("id", "")) == row_id:
			return raw as Dictionary
	return {}


func _weapon_by_id(weapon_id: String) -> Dictionary:
	return _find_row(_weapon_rows(), weapon_id)


func _material_row(material_id: String) -> Dictionary:
	return _find_row(_material_rows(), material_id)


func _material_name(material_id: String) -> String:
	var row := _material_row(material_id)
	if not row.is_empty():
		return _plain(String(row.get("name", material_id)))
	var cfg_row := _find_row(
		_config.get("materials", []) if typeof(_config.get("materials", [])) == TYPE_ARRAY else [],
		material_id
	)
	if not cfg_row.is_empty():
		return _plain(String(cfg_row.get("name", material_id)))
	return material_id


func _material_count(material_id: String) -> int:
	var row := _material_row(material_id)
	return int(row.get("count", 0)) if not row.is_empty() else 0


func _material_quality(material_id: String) -> int:
	var row := _material_row(material_id)
	return int(row.get("quality", 0)) if not row.is_empty() else 0


func _trait_name(trait_id: String) -> String:
	var row := _find_row(_trait_rows(), trait_id)
	if not row.is_empty():
		return _plain(String(row.get("name", trait_id)))
	var raw_cfg: Variant = _config.get("traits", [])
	var cfg_row := _find_row(raw_cfg if typeof(raw_cfg) == TYPE_ARRAY else [], trait_id)
	if not cfg_row.is_empty():
		return _plain(String(cfg_row.get("name", trait_id)))
	return trait_id


func _trait_mods(trait_id: String) -> Dictionary:
	var raw_cfg: Variant = _config.get("traits", [])
	var row := _find_row(raw_cfg if typeof(raw_cfg) == TYPE_ARRAY else [], trait_id)
	var raw_mods: Variant = row.get("mods", {})
	return raw_mods if typeof(raw_mods) == TYPE_DICTIONARY else {}


func _stock_line() -> String:
	var parts := PackedStringArray()
	for raw: Variant in _material_rows():
		var row: Dictionary = raw
		var count := int(row.get("count", 0))
		var name := _plain(String(row.get("name", row.get("id", ""))))
		parts.append(name + (": %d in stock" % count if count > 0 else ": none in stock"))
	if parts.is_empty():
		return "Forge stock is empty."
	return "Forge stock: " + ", ".join(parts) + "."


func _forge_cost_counts() -> Dictionary:
	var counts: Dictionary = {}
	var mats: Dictionary = _forge.get("materials", {})
	for slot: String in SLOTS:
		var mid := String(mats.get(slot, ""))
		if mid.is_empty():
			continue
		counts[mid] = int(counts.get(mid, 0)) + 1
	var head_mid := String(mats.get("head", ""))
	var roll_cfg: Dictionary = (
		_config.get("roll", {}) if typeof(_config.get("roll", {})) == TYPE_DICTIONARY else {}
	)
	var reserve := maxi(0, int(roll_cfg.get("waste_reserve", 0)))
	if not head_mid.is_empty() and reserve > 0:
		counts[head_mid] = int(counts.get(head_mid, 0)) + reserve
	return counts


func _forge_cost_line() -> String:
	var counts := _forge_cost_counts()
	if counts.is_empty():
		return "Cost: pick a material for each part."
	var parts := PackedStringArray()
	for raw_mid: Variant in counts:
		var mid := String(raw_mid)
		parts.append("%d %s" % [int(counts[mid]), _material_name(mid)])
	return "Cost: " + ", ".join(parts) + "."


func _forge_lack_line() -> String:
	var lacks := PackedStringArray()
	var counts := _forge_cost_counts()
	for raw_mid: Variant in counts:
		var mid := String(raw_mid)
		if int(counts[mid]) > _material_count(mid):
			lacks.append(_material_name(mid))
	if lacks.is_empty():
		return ""
	return "You lack " + ", ".join(lacks) + " for this build."


# gdlint: disable=max-returns
func _forge_block_line() -> String:
	var design_row := _find_row(_design_rows(), String(_forge.get("design", "")))
	if design_row.is_empty():
		return "Pick a design first."
	if not bool(design_row.get("available", false)):
		return "Not yet discovered. This design cannot be made until you find it."
	var parts: Dictionary = _forge.get("parts", {})
	var mats: Dictionary = _forge.get("materials", {})
	for slot: String in SLOTS:
		if _find_row(_part_rows(slot), String(parts.get(slot, ""))).is_empty():
			return "Pick a %s part first." % String(SLOT_LABELS[slot]).to_lower()
		if _find_row(_material_rows(), String(mats.get(slot, ""))).is_empty():
			return "Pick a material for the %s first." % String(SLOT_LABELS[slot]).to_lower()
	if _find_row(_process_rows("heats"), String(_forge.get("heat", ""))).is_empty():
		return "Pick a heat first."
	if _find_row(_process_rows("quenches"), String(_forge.get("quench", ""))).is_empty():
		return "Pick a quench first."
	return _forge_lack_line()


func _weapon_name(record: Dictionary) -> String:
	var design_name := _plain(String(record.get("design_name", record.get("design", ""))))
	if design_name.is_empty():
		design_name = "Weapon"
	return design_name


func _weapon_option_text(record: Dictionary) -> String:
	var label := _weapon_name(record)
	if String(record.get("kind", "melee")) == "gun":
		label += " — gun"
	return label


func _weapon_stat_lines(record: Dictionary) -> Array:
	var stats_raw: Variant = record.get("stats", {})
	var stats: Dictionary = stats_raw if typeof(stats_raw) == TYPE_DICTIONARY else {}
	return [
		"Weight: " + _weight_word(int(stats.get("weight", 0))),
		"Reach: " + _reach_word(int(stats.get("reach", 0))),
		"Speed: " + _speed_word(int(stats.get("speed", 0))),
		"Damage: " + _damage_word(int(stats.get("damage_min", 0)), int(stats.get("damage_max", 0))),
		"Poise: " + _poise_word(int(stats.get("poise", 0))),
		"Wear: " + _wear_word(int(stats.get("wear", 0))),
		"Repair need: " + _repair_word(int(stats.get("repair_need", 0))),
		"Traits: " + _weapon_trait_names(record),
	]


func _weapon_trait_names(record: Dictionary) -> String:
	var raw_ids: Variant = record.get("traits", [])
	var names := PackedStringArray()
	if typeof(raw_ids) == TYPE_ARRAY:
		for raw_id: Variant in raw_ids:
			var name := _trait_name(String(raw_id))
			if not name.is_empty():
				names.append(name)
	if names.is_empty():
		var raw_names: Variant = record.get("trait_names", [])
		if typeof(raw_names) == TYPE_ARRAY:
			for raw_name: Variant in raw_names:
				var name := _plain(String(raw_name))
				if not name.is_empty():
					names.append(name)
	if names.is_empty():
		return "none"
	return ", ".join(names)


func _weight_word(value: int) -> String:
	if value <= 95:
		return "light"
	if value <= 125:
		return "steady"
	return "heavy"


func _reach_word(value: int) -> String:
	if value < 98:
		return "short"
	if value <= 125:
		return "medium"
	return "long"


func _speed_word(value: int) -> String:
	if value < 45:
		return "slow"
	if value <= 60:
		return "steady"
	return "quick"


func _damage_word(low: int, high: int) -> String:
	var top := maxi(low, high)
	if top <= 4:
		return "light"
	if top <= 7:
		return "solid"
	if top <= 10:
		return "heavy"
	return "severe"


func _poise_word(value: int) -> String:
	if value <= 2:
		return "low"
	if value <= 5:
		return "steady"
	return "high"


func _wear_word(value: int) -> String:
	if value <= 18:
		return "light"
	if value <= 28:
		return "steady"
	return "heavy"


func _repair_word(value: int) -> String:
	if value <= 2:
		return "rarely"
	if value <= 4:
		return "now and then"
	return "often"


func _gun_refusal_text() -> String:
	var raw_rule: Variant = _weapons_view.get("gun_rule", {})
	if typeof(raw_rule) == TYPE_DICTIONARY:
		var line := _plain(String((raw_rule as Dictionary).get("open_carry_refusal", "")))
		if not line.is_empty():
			return line
	var raw_cfg: Variant = _config.get("gun_rule", {})
	if typeof(raw_cfg) == TYPE_DICTIONARY:
		var line := _plain(String((raw_cfg as Dictionary).get("open_carry_refusal", "")))
		if not line.is_empty():
			return line
	return "The law refuses a gun carried in the open."


func _carried_gun_open(record: Dictionary) -> bool:
	var raw_carried: Variant = _weapons_view.get("carried", {})
	if typeof(raw_carried) != TYPE_DICTIONARY:
		return false
	var carried: Dictionary = raw_carried
	return (
		bool(carried.get("gun_open", false))
		and String(carried.get("id", "")) == String(record.get("id", ""))
	)


func _enhance_stats() -> Array:
	var raw_enh: Variant = _config.get("enhance", {})
	var raw_choices: Variant = (
		(raw_enh as Dictionary).get("stat_choices", []) if typeof(raw_enh) == TYPE_DICTIONARY else []
	)
	return raw_choices if typeof(raw_choices) == TYPE_ARRAY else []


func _skill_level() -> int:
	var raw_skill: Variant = _weapons_view.get("skill", {})
	if typeof(raw_skill) == TYPE_DICTIONARY:
		return maxi(1, int((raw_skill as Dictionary).get("level", 1)))
	return 1


func _enhance_chance() -> int:
	var raw_enh: Variant = _config.get("enhance", {})
	var enh: Dictionary = raw_enh if typeof(raw_enh) == TYPE_DICTIONARY else {}
	var material_id := String(enh.get("material", ""))
	var chance := (
		int(enh.get("chance_base", 0))
		+ (_skill_level() - 1) * int(enh.get("skill_per_level", 0))
		+ _material_quality(material_id) * int(enh.get("quality_per_point", 0))
	)
	return clampi(chance, int(enh.get("chance_min", 0)), int(enh.get("chance_max", 100)))


func _enhance_cost_line() -> String:
	var raw_enh: Variant = _config.get("enhance", {})
	var enh: Dictionary = raw_enh if typeof(raw_enh) == TYPE_DICTIONARY else {}
	var material_id := String(enh.get("material", ""))
	var units := maxi(1, int(enh.get("units", 1)))
	var seconds := int(round(float(enh.get("time_seconds", 0.0))))
	var cost := "%d %s" % [units, _material_name(material_id)]
	if seconds > 0:
		cost += " and about %d seconds of work" % seconds
	return "Cost: " + cost + "."


func _enhance_risk_line() -> String:
	var raw_enh: Variant = _config.get("enhance", {})
	var enh: Dictionary = raw_enh if typeof(raw_enh) == TYPE_DICTIONARY else {}
	var parts := PackedStringArray()
	parts.append("%d%% chance to succeed." % _enhance_chance())
	var on_success := ""
	if _enhance_mode == "trait":
		on_success = "adds a new trait if there is room"
	else:
		var stat_name := _plain(String(STAT_LABELS.get(_enhance_stat, _enhance_stat)))
		var gain := maxi(1, int(enh.get("stat_gain", 1)))
		on_success = "raises %s by %d" % [stat_name.to_lower(), gain]
	parts.append("On success it " + on_success + ".")
	parts.append(
		"On failure the weapon takes %d damage, needs %d more repair and loses %d wear."
		% [
			maxi(0, int(enh.get("failure_damage", 0))),
			maxi(0, int(enh.get("failure_repair_need", 0))),
			maxi(0, int(enh.get("failure_wear", 0))),
		]
	)
	return "Risk: " + " ".join(parts)


func _enhance_lack_line() -> String:
	var raw_enh: Variant = _config.get("enhance", {})
	var enh: Dictionary = raw_enh if typeof(raw_enh) == TYPE_DICTIONARY else {}
	var material_id := String(enh.get("material", ""))
	var units := maxi(1, int(enh.get("units", 1)))
	if _material_count(material_id) >= units:
		return ""
	return "You lack %s for the enhancement." % _material_name(material_id)


func _enhance_ready_line() -> String:
	var ready := float(_weapons_view.get("ready_in", 0.0))
	if ready <= 0.0:
		return ""
	return "Not ready yet: wait about %d seconds." % int(ceil(ready))


func _harden_cost_line() -> String:
	var raw_skill: Variant = _weapons_view.get("skill", {})
	var skill_name := "Weapon Smithing"
	if typeof(raw_skill) == TYPE_DICTIONARY and not (raw_skill as Dictionary).is_empty():
		var from_view := _plain(String((raw_skill as Dictionary).get("name", "")))
		if not from_view.is_empty():
			skill_name = from_view
	else:
		var raw_cfg_skill: Variant = _config.get("skill", {})
		if typeof(raw_cfg_skill) == TYPE_DICTIONARY:
			skill_name = _plain(String((raw_cfg_skill as Dictionary).get("name", skill_name)))
	return "Cost: no materials; one use of " + skill_name + "."


func _harden_risk_line() -> String:
	var raw_harden: Variant = _config.get("hardening", {})
	var harden: Dictionary = raw_harden if typeof(raw_harden) == TYPE_DICTIONARY else {}
	var raw_step: Variant = harden.get("per_step", {})
	var per_step: Dictionary = raw_step if typeof(raw_step) == TYPE_DICTIONARY else {}
	var words := _mods_words(per_step)
	if words.is_empty():
		return "Risk: each step is permanent."
	return "Risk: each step is permanent and changes the weapon: " + words + "."


func _mods_words(mods: Dictionary) -> String:
	var words := PackedStringArray()
	var seen: Dictionary = {}
	var order := [
		["weight", "heavier", "lighter"],
		["reach", "longer reach", "shorter reach"],
		["speed", "quicker", "slower"],
		["edge", "sharper edge", "duller edge"],
		["damage_min", "more damage", "less damage"],
		["damage_max", "more damage", "less damage"],
		["poise", "more poise", "less poise"],
		["wear", "more wear", "less wear"],
		["repair_need", "needs repair sooner", "needs repair less"],
	]
	for row: Variant in order:
		var entry: Array = row
		var key := String(entry[0])
		var value := int(mods.get(key, 0))
		if value == 0:
			continue
		var word := String(entry[1]) if value > 0 else String(entry[2])
		if seen.has(word):
			continue
		seen[word] = true
		words.append(word)
	return ", ".join(words)
