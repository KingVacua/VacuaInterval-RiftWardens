extends PanelContainer
# gdlint: disable=max-public-methods,max-file-lines
signal action_sent(action: String, payload: Dictionary)

## The pet panel in the style of the forge panel: your pets, loyalty and bond
## in plain words, the pet house, the wild creatures with their intelligence
## rank and strategy, and the separate Tame, Capture and Catch Stray actions
## with a plain refusal line when a capture cannot work.
##
## Every name, word, strategy, species and number comes from the server view.
## Nothing here rolls a die or decides a rule: each action goes to the server
## and the server answer comes back in the view.

const UiStyle := preload("res://controls/ui_style.gd")
const TAB_NAMES := ["pets", "tame", "capture", "strays"]
const TAB_LABELS := {
	"pets": "My Pets",
	"tame": "Tame",
	"capture": "Capture",
	"strays": "Catch Stray",
}

var _controls
var _settings
var _host: Node = null
var _built := false
var _pets_view: Dictionary = {}
var _server_line := ""
var _tab := "pets"
var _active := false
var _signature := ""
var _species := ""
var _approach := ""
var _stray := ""
var _pet := ""
var _section_nodes: Dictionary = {}
var _option_nodes: Dictionary = {}
var _action_buttons: Dictionary = {}
var _sent_actions: Array = []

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
	refresh()


func _exit_tree() -> void:
	_active = false


func _process(_delta: float) -> void:
	_bind_host()
	_sync_host_view()
	if visible:
		refresh()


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
	var raw_pets: Variant = view_now.get("pets", null)
	if typeof(raw_pets) != TYPE_DICTIONARY:
		return
	var next_view: Dictionary = raw_pets
	var next_line := String(view_now.get("line", ""))
	if JSON.stringify(next_view) == JSON.stringify(_pets_view) and next_line == _server_line:
		return
	show_pets(next_view, next_line)


func setup(controls_manager = null, settings_manager = null) -> void:
	_controls = controls_manager
	_settings = settings_manager
	if _settings != null and is_inside_tree() and _built:
		UiStyle.apply_tree(self, _settings.values)


## Shows one pets view and optional server line. This is the only data input;
## every label is rebuilt from it.
func show_pets(pets_view: Dictionary, line: String = "") -> void:
	_pets_view = pets_view.duplicate(true) if typeof(pets_view) == TYPE_DICTIONARY else {}
	_server_line = line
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


func species_ids() -> Array:
	var out: Array = []
	for raw: Variant in _pets_view.get("species", []):
		if typeof(raw) == TYPE_DICTIONARY:
			out.append(String((raw as Dictionary).get("id", "")))
	return out


func approach_ids() -> Array:
	var out: Array = []
	for raw: Variant in _pets_view.get("strategies", []):
		if typeof(raw) == TYPE_DICTIONARY:
			out.append(String((raw as Dictionary).get("id", "")))
	return out


func select_species(species_id: String) -> bool:
	if not species_ids().has(species_id):
		return false
	_species = species_id
	refresh()
	return true


func select_pet(pet_id: String) -> bool:
	for raw: Variant in _pets_view.get("pets", []):
		if typeof(raw) == TYPE_DICTIONARY and String((raw as Dictionary).get("id", "")) == pet_id:
			_pet = pet_id
			refresh()
			return true
	return false


func select_stray(pet_id: String) -> bool:
	for raw: Variant in _pets_view.get("strays", []):
		if typeof(raw) == TYPE_DICTIONARY and String((raw as Dictionary).get("id", "")) == pet_id:
			_stray = pet_id
			refresh()
			return true
	return false


func set_approach(approach_id: String) -> bool:
	if not approach_ids().has(approach_id):
		return false
	_approach = approach_id
	refresh()
	return true


func option_for(key: String) -> OptionButton:
	return _option_nodes.get(key, null)


func action_button(action_id: String) -> Button:
	return _action_buttons.get(action_id, null)


func sent_actions() -> Array:
	return _sent_actions.duplicate(true)


func clear_sent() -> void:
	_sent_actions = []


func status_line() -> String:
	if _status_label == null:
		return ""
	return _status_label.text


func panel_text() -> String:
	var parts := PackedStringArray()
	_collect_static_text(self, parts)
	return "\n".join(parts)


static func _collect_static_text(node: Node, parts: PackedStringArray) -> void:
	if not node is Control or not (node as Control).visible:
		return
	if node is Label:
		var label := node as Label
		if not label.text.is_empty():
			parts.append(label.text)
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
	_title_label.text = "The Pet House"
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
	var signature := JSON.stringify([_pets_view, _server_line, _tab, _species, _approach, _stray, _pet])
	if signature == _signature and _content.get_child_count() != 0:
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
		"pets":
			_build_pets_tab()
		"tame":
			_build_tame_tab()
		"capture":
			_build_capture_tab()
		"strays":
			_build_strays_tab()
	if _settings != null:
		UiStyle.apply_tree(self, _settings.values)


func _clear_content() -> void:
	for child: Node in _content.get_children():
		_content.remove_child(child)
		child.queue_free()
	_section_nodes.clear()
	_option_nodes.clear()
	_action_buttons.clear()


func _title_text() -> String:
	var raw_house: Variant = _pets_view.get("house", {})
	var house: Dictionary = raw_house if typeof(raw_house) == TYPE_DICTIONARY else {}
	var house_name := _plain(String(house.get("name", "")))
	return house_name if not house_name.is_empty() else "The Pet House"


func _hint_text() -> String:
	var house: Dictionary = _pets_view.get("house", {}) if typeof(_pets_view.get("house", {})) == TYPE_DICTIONARY else {}
	var where := "here" if bool(house.get("at_house", false)) else "outside town"
	var skill := _plain(String(_pets_view.get("skill", "")))
	if skill.is_empty():
		return "Your pets live at the pet house " + where + "."
	return skill + " · pet house " + where


func _ensure_selections() -> void:
	var species := species_ids()
	if species.is_empty():
		_species = ""
	elif not species.has(_species):
		_species = String(species[0])
	var approaches := approach_ids()
	if approaches.is_empty():
		_approach = ""
	elif not approaches.has(_approach):
		_approach = String(approaches[0])
	var strays: Array = _pets_view.get("strays", [])
	var stray_ids: Array = []
	for raw: Variant in strays:
		if typeof(raw) == TYPE_DICTIONARY:
			stray_ids.append(String((raw as Dictionary).get("id", "")))
	if stray_ids.is_empty():
		_stray = ""
	elif not stray_ids.has(_stray):
		_stray = String(stray_ids[0])
	var pets: Array = _pets_view.get("pets", [])
	var pet_ids: Array = []
	for raw: Variant in pets:
		if typeof(raw) == TYPE_DICTIONARY:
			pet_ids.append(String((raw as Dictionary).get("id", "")))
	if pet_ids.is_empty():
		_pet = ""
	elif not pet_ids.has(_pet):
		_pet = String(pet_ids[0])


func _add_heading(text: String, size: int = 18) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_child(label)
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


func _add_option_row(key: String, label_text: String, entries: Array, selected_id: String) -> OptionButton:
	var row := HBoxContainer.new()
	row.name = "Row_" + key
	row.add_theme_constant_override("separation", 10)
	_content.add_child(row)
	var label := Label.new()
	label.text = label_text
	label.custom_minimum_size = Vector2(132, 0)
	label.add_theme_font_size_override("font_size", 15)
	row.add_child(label)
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
	option.item_selected.connect(_on_option_selected.bind(key))
	_option_nodes[key] = option
	return option


func _on_option_selected(index: int, key: String) -> void:
	var option: OptionButton = _option_nodes.get(key, null)
	if option == null:
		return
	var picked := String(option.get_item_metadata(index))
	match key:
		"species":
			_species = picked
		"approach":
			_approach = picked
		"stray":
			_stray = picked
		"pet":
			_pet = picked
	refresh()


func _add_action_button(action_id: String, text: String, disabled: bool, callback: Callable) -> Button:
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


func _species_row(species_id: String) -> Dictionary:
	for raw: Variant in _pets_view.get("species", []):
		if typeof(raw) == TYPE_DICTIONARY and String((raw as Dictionary).get("id", "")) == species_id:
			return raw
	return {}


func _strategy_row(strategy_id: String) -> Dictionary:
	for raw: Variant in _pets_view.get("strategies", []):
		if typeof(raw) == TYPE_DICTIONARY and String((raw as Dictionary).get("id", "")) == strategy_id:
			return raw
	return {}


func _species_entries() -> Array:
	var out: Array = []
	for raw: Variant in _pets_view.get("species", []):
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var row: Dictionary = raw
		var text := "%s — %s (rank %d)" % [
			_plain(String(row.get("name", ""))),
			_plain(String(row.get("intelligence_name", ""))),
			int(row.get("rank", 1)),
		]
		out.append({"id": String(row.get("id", "")), "text": text})
	return out


func _approach_entries() -> Array:
	var out: Array = []
	for raw: Variant in _pets_view.get("strategies", []):
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var row: Dictionary = raw
		out.append({"id": String(row.get("id", "")), "text": _plain(String(row.get("name", row.get("id", ""))))})
	return out


func _build_pets_tab() -> void:
	var house: Dictionary = _pets_view.get("house", {}) if typeof(_pets_view.get("house", {})) == TYPE_DICTIONARY else {}
	var house_name := _plain(String(house.get("name", "")))
	_add_heading("Pet house", 18)
	_add_line(
		"%s on the %s map, at %d,%d. Door at %d,%d. Pen tiles: %d." % [
			house_name,
			String(house.get("map", "")),
			int(house.get("x", 0)),
			int(house.get("y", 0)),
			int(house.get("door_x", 0)),
			int(house.get("door_y", 0)),
			(house.get("pen", []) as Array).size(),
		],
		14,
		"HouseLine"
	)
	if bool(house.get("at_house", false)):
		_add_line("You are at the pet house.", 14, "HouseHereLine")
	else:
		_add_line("Walk to the pet house on the wild map to tame, capture or spend time.", 14, "HouseFarLine")
	var pets: Array = _pets_view.get("pets", [])
	_add_heading("Your pets", 18)
	if pets.is_empty():
		_add_line("You have no pets yet. Tame a creature or capture one at the pet house.", 15, "NoPetsLine")
		return
	var pet_entries: Array = []
	for raw: Variant in pets:
		var row: Dictionary = raw
		pet_entries.append(
			{
				"id": String(row.get("id", "")),
				"text": "%s — %s" % [_plain(String(row.get("name", ""))), _plain(String(row.get("intelligence_name", "")))],
			}
		)
	_add_option_row("pet", "Pet", pet_entries, _pet)
	var chosen: Dictionary = {}
	for raw: Variant in pets:
		if typeof(raw) == TYPE_DICTIONARY and String((raw as Dictionary).get("id", "")) == _pet:
			chosen = raw
			break
	if chosen.is_empty():
		return
	_add_line("%s: %s" % [_plain(String(chosen.get("name", ""))), _plain(String(chosen.get("intelligence_name", "")))], 16, "PetNameLine")
	_add_line(String(chosen.get("loyalty_line", "")), 15, "LoyaltyLine")
	_add_line(String(chosen.get("bond_line", "")), 15, "BondLine")
	_add_line("State: " + _plain(String(chosen.get("state_word", ""))), 15, "StateLine")
	_add_line(
		"Stray timer: %s seconds away." % str(float(chosen.get("away_seconds", 0.0))),
		14,
		"StrayTimerLine"
	)
	var species_row := _species_row(String(chosen.get("species", "")))
	if not species_row.is_empty():
		_add_line(_plain(String(species_row.get("behaviour", ""))), 14)
	_add_action_button("pet_time", "Spend time with this pet", false, _on_spend_time)
	_add_action_button("pet_call", "Call this pet back", false, _on_call_pet)
	if _action_buttons.has("pet_call"):
		(_action_buttons["pet_call"] as Button).disabled = String(chosen.get("state", "home")) == "home"


func _build_tame_tab() -> void:
	var row := _species_row(_species)
	_add_heading("Tame a creature", 18)
	_add_line("A tame needs the right approach for that creature. Each step needs time.", 14, "TameHintLine")
	_add_option_row("species", "Creature", _species_entries(), _species)
	_add_option_row("approach", "Approach", _approach_entries(), _approach)
	if not row.is_empty():
		_add_line(
			"%s — %s (rank %d)" % [
				_plain(String(row.get("name", ""))),
				_plain(String(row.get("intelligence_name", ""))),
				int(row.get("rank", 1)),
			],
			16,
			"SpeciesLine"
		)
		_add_line(_plain(String(row.get("behaviour", ""))), 14, "BehaviourLine")
		_add_line(
			"Tame difficulty %d. Steps needed %d. Each step needs %s seconds." % [
				int(row.get("tame_difficulty", 1)),
				int(row.get("tame_steps", 1)),
				str(float(row.get("tame_step_seconds", 10.0))),
			],
			14,
			"TameDetailLine"
		)
		_add_line(
			"Tame progress: step %d of %d, trust %d." % [
				int(row.get("tame_steps_done", 0)),
				int(row.get("tame_steps", 1)),
				int(row.get("tame_trust", 0)),
			],
			14,
			"TameProgressLine"
		)
		var wait := float(row.get("tame_ready_in", 0.0))
		if wait > 0.0:
			_add_line("Give the creature time: %s seconds before the next step." % str(wait), 14, "TameWaitLine")
		var picked := _strategy_row(_approach)
		if not picked.is_empty():
			_add_line(_plain(String(picked.get("line", ""))), 14, "ApproachLine")
	_add_action_button("tame", "Tame with this approach", false, _on_tame)


func _build_capture_tab() -> void:
	var row := _species_row(_species)
	_add_heading("Capture a wild creature", 18)
	_add_line("A capture needs it worn down or calm first. Pick the approach its kind calls for.", 14, "CaptureHintLine")
	_add_option_row("species", "Creature", _species_entries(), _species)
	_add_option_row("approach", "Approach", _approach_entries(), _approach)
	if not row.is_empty():
		_add_line(
			"%s — %s (rank %d). Capture difficulty %d." % [
				_plain(String(row.get("name", ""))),
				_plain(String(row.get("intelligence_name", ""))),
				int(row.get("rank", 1)),
				int(row.get("capture_difficulty", 1)),
			],
			15,
			"CaptureDetailLine"
		)
		_add_line(
			"The right capture approach is %s." % _plain(String(row.get("capture_approach_name", ""))),
			14,
			"CaptureApproachLine"
		)
	_add_action_button("capture", "Capture with this approach", false, _on_capture_wild)


func _build_strays_tab() -> void:
	var capture_raw: Variant = _pets_view.get("capture", {})
	var capture: Dictionary = capture_raw if typeof(capture_raw) == TYPE_DICTIONARY else {}
	_add_heading("Catch a stray pet", 18)
	_add_line("Catching a stray needs you to be close and quiet, and its owner away.", 14, "StrayHintLine")
	var targets: Array = capture.get("targets", [])
	if targets.is_empty():
		_add_line(String(capture.get("refusal", "")), 15, "CaptureRefusalLine")
		return
	var entries: Array = []
	for raw: Variant in targets:
		var row: Dictionary = raw
		entries.append(
			{
				"id": String(row.get("id", "")),
				"text": "%s — %s" % [_plain(String(row.get("name", ""))), _plain(String(row.get("owner", "")))],
			}
		)
	_add_option_row("stray", "Stray", entries, _stray)
	var chosen: Dictionary = {}
	for raw: Variant in targets:
		if typeof(raw) == TYPE_DICTIONARY and String((raw as Dictionary).get("id", "")) == _stray:
			chosen = raw
			break
	if chosen.is_empty():
		return
	_add_line("State: " + _plain(String(chosen.get("state_word", ""))), 15, "StrayStateLine")
	_add_line(
		"Owner %s is %s. Timer: %s seconds away." % [
			_plain(String(chosen.get("owner", ""))),
			"online" if bool(chosen.get("owner_online", false)) else "away",
			str(float(chosen.get("away_seconds", 0.0))),
		],
		14,
		"StrayOwnerLine"
	)
	var refusal := String(chosen.get("catch_refusal", ""))
	if refusal.is_empty():
		refusal = String(capture.get("refusal", ""))
	if not refusal.is_empty():
		_add_line(refusal, 15, "CaptureRefusalLine")
	else:
		_add_line("Close and quiet: the stray can be caught now.", 14, "CaptureReadyLine")
	_add_action_button("catch", "Catch the stray, close and quiet", false, _on_catch_stray)


func _on_spend_time() -> void:
	_send("pet_spend_time", {"pet": _pet})


func _on_call_pet() -> void:
	_send("pet_call", {"pet": _pet})


func _on_tame() -> void:
	_send("pet_tame", {"species": _species, "approach": _approach})


func _on_capture_wild() -> void:
	_send("pet_capture", {"species": _species, "approach": _approach})


func _on_catch_stray() -> void:
	_send("pet_catch", {"pet": _stray, "approach": "quiet"})
