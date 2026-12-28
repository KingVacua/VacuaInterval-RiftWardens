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
const TAB_NAMES := ["pets", "pair", "tame", "capture", "strays"]
const TAB_LABELS := {
	"pets": "My Pets",
	"pair": "Pair Pets",
	"tame": "Tame",
	"capture": "Capture",
	"strays": "Catch Stray",
}

var _controls
var _settings
var _host: Node = null
var _built := false
const FAIL_NOT_HOME := "Pet not home. Values unchanged."
const FAIL_WANDERING := "Pet out wandering. Values unchanged."
const FAIL_CAPTURED := "Pet captured by another player. Values unchanged."
const FAIL_SERVER := "Server error. Values unchanged."

var _pets_view: Dictionary = {}
var _server_line := ""
var _feedback := ""
var _pending_action := ""
var _confirm_action := ""
var _pending_before: Dictionary = {}
var _tab := "pets"
var _active := false
var _signature := ""
var _species := ""
var _approach := ""
var _familiar := ""
var _stray := ""
var _pet := ""
var _pair_a := ""
var _pair_b := ""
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
	var next_view: Dictionary = pets_view.duplicate(true) if typeof(pets_view) == TYPE_DICTIONARY else {}
	if not _pending_action.is_empty():
		_finish_from_view(next_view, line)
		return
	_pets_view = next_view
	_server_line = line
	_feedback = line
	_ensure_selections()
	refresh()


## Applies one server action result directly. Tests and probes use this with a
## fake server answer. A refusal or a server error leaves the shown values as
## they were and shows one short line.
func handle_server_result(result: Dictionary, pets_view: Dictionary = {}) -> void:
	var action := _pending_action
	var before := _pending_before.duplicate(true)
	var refused := bool(result.get("refused", false))
	var ok := bool(result.get("ok", false)) and not refused and not result.has("error")
	var line := String(result.get("line", result.get("error", "")))
	if not ok:
		_pending_action = ""
		_confirm_action = ""
		_pending_before = {}
		if result.has("error") or (not refused and line.is_empty()):
			_feedback = FAIL_SERVER
		else:
			_feedback = _failure_feedback_for(
				action, line, pets_view, String(before.get("id", _pet))
			)
		refresh()
		return
	var next_view: Dictionary = _view_from_result(result, before) if pets_view.is_empty() else pets_view.duplicate(true)
	var pet_id := String(result.get("pet_id", before.get("id", _pet)))
	var after_row := _find_own_pet(next_view, pet_id)
	if after_row.is_empty():
		after_row = before.duplicate(true)
		after_row["loyalty"] = int(result.get("loyalty", before.get("loyalty", 0)))
		after_row["bond"] = int(result.get("bond", before.get("bond", 0)))
		if result.has("loyalty_word"):
			after_row["loyalty_word"] = String(result.get("loyalty_word", ""))
		if result.has("bond_word"):
			after_row["bond_word"] = String(result.get("bond_word", ""))
	_pets_view = next_view
	_server_line = line
	_feedback = _success_feedback(action, before, after_row, line)
	_pending_action = ""
	_confirm_action = ""
	_pending_before = {}
	_ensure_selections()
	refresh()


func pending_action() -> String:
	return _pending_action


func awaiting_confirm() -> String:
	return _confirm_action


func feedback_line() -> String:
	return _feedback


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
	for raw: Variant in _approach_source():
		if typeof(raw) == TYPE_DICTIONARY:
			out.append(String((raw as Dictionary).get("id", "")))
	return out


func _approach_source() -> Array:
	var raw: Variant = _pets_view.get("taming_approaches", []) if _tab == "tame" else _pets_view.get("strategies", [])
	return raw if typeof(raw) == TYPE_ARRAY else []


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
			_confirm_action = ""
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


func select_pair(first_id: String, second_id: String) -> bool:
	var ids: Array = []
	for raw: Variant in _pets_view.get("pets", []):
		if typeof(raw) == TYPE_DICTIONARY:
			ids.append(String((raw as Dictionary).get("id", "")))
	if not ids.has(first_id) or not ids.has(second_id):
		return false
	_pair_a = first_id
	_pair_b = second_id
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


func _find_own_pet(pets_view: Dictionary, pet_id: String) -> Dictionary:
	for raw: Variant in pets_view.get("pets", []):
		if typeof(raw) == TYPE_DICTIONARY and String((raw as Dictionary).get("id", "")) == pet_id:
			return raw
	return {}


func _find_other_pet(pets_view: Dictionary, pet_id: String) -> bool:
	for raw: Variant in pets_view.get("all_pets", []):
		if typeof(raw) == TYPE_DICTIONARY and String((raw as Dictionary).get("id", "")) == pet_id:
			return not bool((raw as Dictionary).get("mine", false))
	return false


func _line_looks_like_failure(line: String) -> bool:
	if line.is_empty():
		return false
	var lower := line.to_lower()
	for needle: String in [
		"no pet", "no such", "too far", "strayed", "already full", "nothing to feed",
		"caught by another", "captured by another", "wandering", "not at home",
		"not here", "could not", "server error", "the server",
	]:
		if lower.find(needle) >= 0:
			return true
	return false


func _failure_feedback_for(action: String, line: String, pets_view: Dictionary, pet_id: String) -> String:
	var lower := line.to_lower()
	if lower.find("another player") >= 0 or lower.find("caught by") >= 0 or lower.find("captured") >= 0:
		return FAIL_CAPTURED
	if lower.find("wander") >= 0:
		return FAIL_WANDERING
	if (
		lower.find("no pet") >= 0
		or lower.find("not home") >= 0
		or lower.find("strayed") >= 0
		or lower.find("too far") >= 0
		or lower.find("not here") >= 0
		or lower.find("no such") >= 0
	):
		return FAIL_NOT_HOME
	if not pets_view.is_empty() and _find_own_pet(pets_view, pet_id).is_empty():
		return FAIL_CAPTURED if _find_other_pet(pets_view, pet_id) else FAIL_NOT_HOME
	if line.is_empty():
		return FAIL_SERVER
	return line


func _view_from_result(result: Dictionary, before: Dictionary) -> Dictionary:
	var out: Dictionary = _pets_view.duplicate(true)
	var pet_id := String(result.get("pet_id", before.get("id", _pet)))
	for raw: Variant in out.get("pets", []):
		if typeof(raw) != TYPE_DICTIONARY or String((raw as Dictionary).get("id", "")) != pet_id:
			continue
		var row: Dictionary = raw
		if result.has("loyalty"):
			row["loyalty"] = int(result.get("loyalty", row.get("loyalty", 0)))
		if result.has("bond"):
			row["bond"] = int(result.get("bond", row.get("bond", 0)))
		if result.has("loyalty_word"):
			row["loyalty_word"] = String(result.get("loyalty_word", ""))
		if result.has("bond_word"):
			row["bond_word"] = String(result.get("bond_word", ""))
		row["loyalty_line"] = "Loyalty: %s (%d)" % [String(row.get("loyalty_word", "")), int(row.get("loyalty", 0))]
		row["bond_line"] = "Bond: %s (%d)" % [String(row.get("bond_word", "")), int(row.get("bond", 0))]
		break
	return out


func _finish_from_view(next_view: Dictionary, line: String) -> void:
	var action := _pending_action
	var before := _pending_before.duplicate(true)
	var pet_id := String(before.get("id", _pet))
	var after_row := _find_own_pet(next_view, pet_id)
	var failed := _line_looks_like_failure(line)
	var changed := not after_row.is_empty() and (
		int(after_row.get("loyalty", 0)) != int(before.get("loyalty", 0))
		or int(after_row.get("bond", 0)) != int(before.get("bond", 0))
	)
	_pending_action = ""
	_confirm_action = ""
	_pending_before = {}
	if failed or after_row.is_empty() or (line.is_empty() and not changed):
		_feedback = _failure_feedback_for(action, line, next_view, pet_id)
		refresh()
		return
	_pets_view = next_view
	_server_line = line
	_feedback = _success_feedback(action, before, after_row, line)
	_ensure_selections()
	refresh()


func _success_feedback(action: String, before: Dictionary, after: Dictionary, server_line: String) -> String:
	var pet_name := _plain(String(before.get("name", after.get("name", "your pet"))))
	var before_word := _plain(String(before.get("loyalty_word", "")))
	var after_word := _plain(String(after.get("loyalty_word", before_word)))
	var before_bond_word := _plain(String(before.get("bond_word", "")))
	var after_bond_word := _plain(String(after.get("bond_word", before_bond_word)))
	var b_l := int(before.get("loyalty", 0))
	var a_l := int(after.get("loyalty", b_l))
	var b_b := int(before.get("bond", 0))
	var a_b := int(after.get("bond", b_b))
	var lead := ("Fed %s" % pet_name) if action == "pet_feed" else ("Trust loss on %s" % pet_name)
	var trust_part := "trust %d -> %d" % [b_l, a_l] if before_word.is_empty() and after_word.is_empty() else "trust %s -> %s" % [before_word, after_word]
	var bond_part := "bond %s -> %s (%d -> %d)" % [before_bond_word, after_bond_word, b_b, a_b]
	if before_bond_word.is_empty() and after_bond_word.is_empty():
		bond_part = "bond %d -> %d" % [b_b, a_b]
	var out := "%s: %s, loyalty %d -> %d, %s." % [lead, trust_part, b_l, a_l, bond_part]
	if not server_line.is_empty():
		out += " " + server_line
	return out


func _precheck_failure(pet_id: String, action: String) -> String:
	var row := _find_own_pet(_pets_view, pet_id)
	if row.is_empty():
		return FAIL_CAPTURED if _find_other_pet(_pets_view, pet_id) else FAIL_NOT_HOME
	var state := String(row.get("state", "home"))
	if action == "pet_feed":
		if state == "wandering":
			return FAIL_WANDERING
		if state != "home":
			return FAIL_NOT_HOME
	return ""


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
	var signature := JSON.stringify([_pets_view, _server_line, _feedback, _pending_action, _confirm_action, _tab, _species, _approach, _stray, _pet, _pair_a, _pair_b])
	if signature == _signature and _content.get_child_count() != 0:
		return
	_signature = signature
	_title_label.text = _title_text()
	_hint_label.text = _hint_text()
	var shown_line := _feedback if not _feedback.is_empty() else _server_line
	_status_label.text = shown_line
	_status_label.visible = not shown_line.is_empty()
	for tab_key: String in TAB_NAMES:
		var button: Button = _tab_buttons.get(tab_key, null)
		if button != null:
			button.button_pressed = tab_key == _tab
	_clear_content()
	match _tab:
		"pets":
			_build_pets_tab()
		"pair":
			_build_pair_tab()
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
	if pet_ids.is_empty():
		_pair_a = ""
		_pair_b = ""
		_familiar = ""
	else:
		if not pet_ids.has(_pair_a):
			_pair_a = String(pet_ids[0])
		if not pet_ids.has(_pair_b):
			_pair_b = String(pet_ids[1]) if pet_ids.size() > 1 else String(pet_ids[0])
		if not _familiar.is_empty() and not pet_ids.has(_familiar):
			_familiar = ""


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
		"familiar":
			_familiar = picked
		"stray":
			_stray = picked
		"pet":
			_pet = picked
			_confirm_action = ""
		"pair_a":
			_pair_a = picked
		"pair_b":
			_pair_b = picked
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
	for raw: Variant in _pets_view.get("taming_approaches", []):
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
	for raw: Variant in _approach_source():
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
	_add_line(
		"Name: %s (%s)" % [
			_plain(String(chosen.get("name", ""))),
			_plain(String(chosen.get("intelligence_name", ""))),
		],
		16,
		"PetNameLine"
	)
	_add_line("Trust: " + _plain(String(chosen.get("loyalty_word", ""))), 15, "TrustLine")
	_add_line(String(chosen.get("loyalty_line", "")), 15, "LoyaltyLine")
	_add_line(String(chosen.get("bond_line", "")), 15, "BondLine")
	var time_line := String(chosen.get("time_together_line", ""))
	if time_line.is_empty():
		var gain_l := int(chosen.get("time_gain_loyalty", 0))
		var gain_b := int(chosen.get("time_gain_bond", 0))
		if gain_l > 0 or gain_b > 0:
			time_line = "Time together: loyalty up %d, bond up %d." % [gain_l, gain_b]
	if not time_line.is_empty():
		_add_line(_plain(time_line), 14, "TimeTogetherLine")
	_add_line("State: " + _plain(String(chosen.get("state_word", ""))), 15, "StateLine")
	_add_line(
		"Stray timer: %s seconds away." % str(float(chosen.get("away_seconds", 0.0))),
		14,
		"StrayTimerLine"
	)
	var species_row := _species_row(String(chosen.get("species", "")))
	if not species_row.is_empty():
		_add_line(_plain(String(species_row.get("behaviour", ""))), 14)
	if bool(chosen.get("hybrid", false)):
		_add_line("Created hybrid animal, made by %s." % _plain(String(chosen.get("maker", ""))), 15, "HybridLine")
		var lineage_line := _plain(String(chosen.get("lineage_line", "")))
		if not lineage_line.is_empty():
			_add_line(lineage_line, 14, "HybridLineageLine")
		for raw_parent: Variant in chosen.get("parent_lines", []):
			_add_line(_plain(String(raw_parent)), 14, "HybridParentLine")
		for raw_trait: Variant in chosen.get("trait_lines", []):
			_add_line(_plain(String(raw_trait)), 14, "HybridTraitLine")
		for raw_effect: Variant in chosen.get("trait_effect_lines", []):
			_add_line(_plain(String(raw_effect)), 14, "HybridTraitEffectLine")
		var new_line := _plain(String(chosen.get("new_trait_line", "")))
		if not new_line.is_empty():
			_add_line(new_line, 14, "HybridNewTraitLine")
		var new_effect := _plain(String(chosen.get("new_trait_effect_line", "")))
		if not new_effect.is_empty():
			_add_line(new_effect, 14, "HybridNewTraitEffectLine")
		var threat_line := _plain(String(chosen.get("threat_line", "")))
		if not threat_line.is_empty():
			_add_line(threat_line, 14, "HybridThreatLine")
	var busy := not _pending_action.is_empty()
	var confirming := _confirm_action == "pet_hit"
	_add_action_button("pet_feed", "Feed this pet", busy or confirming, _on_feed_pressed)
	_add_action_button("pet_hit", "Trust loss (discipline)", busy or confirming, _on_hit_pressed)
	if confirming:
		_add_line("Confirm trust loss? This lowers your pet's loyalty and bond.", 15, "ConfirmLine")
		_add_action_button("pet_hit_confirm", "Confirm trust loss", busy, _on_hit_confirm)
		_add_action_button("pet_hit_cancel", "Cancel", false, _on_hit_cancel)
	if busy:
		_add_line("Sending...", 14, "PendingLine")
	_add_action_button("pet_time", "Spend time with this pet", busy, _on_spend_time)
	_add_action_button("pet_call", "Call this pet back", busy, _on_call_pet)
	if _action_buttons.has("pet_call"):
		(_action_buttons["pet_call"] as Button).disabled = busy or String(chosen.get("state", "home")) == "home"


func _build_pair_tab() -> void:
	_add_heading("Pair two pets at the pet house", 18)
	var raw_pairing: Variant = _pets_view.get("pairing", {})
	var pairing: Dictionary = raw_pairing if typeof(raw_pairing) == TYPE_DICTIONARY else {}
	_add_line("Pair two pets you own and keep at home to make one created hybrid animal. The server decides the result.", 14, "PairHintLine")
	if not pairing.is_empty():
		_add_line(
			"Cost: %d %s. Pairing cooldown: %s seconds. Pair cooldown: %s seconds. Bloodline limit: %d."
			% [
				int(pairing.get("cost", 0)),
				_plain(String(pairing.get("cost_currency", ""))),
				str(float(pairing.get("pairing_cooldown_seconds", 0.0))),
				str(float(pairing.get("pair_hybrid_cooldown_seconds", 0.0))),
				int(pairing.get("bloodline_limit", 0)),
			],
			14,
			"PairCostLine"
		)
		_add_line(_plain(String(pairing.get("rule_line", ""))), 14, "PairRuleLine")
		_add_line("A created hybrid can be paired with a base pet or another created hybrid, up to the bloodline limit.", 14, "PairHybridRuleLine")
		if not bool(pairing.get("at_house", false)):
			_add_line("You are too far from the pet house to pair pets.", 14, "PairFarLine")
	var pets: Array = _pets_view.get("pets", [])
	if pets.size() < 2:
		_add_line("You need two pets you own at the pet house to pair.", 15, "PairFewPetsLine")
		return
	var entries: Array = []
	for raw: Variant in pets:
		var row: Dictionary = raw
		var suffix := " (hybrid)" if bool(row.get("hybrid", false)) else ""
		entries.append(
			{
				"id": String(row.get("id", "")),
				"text": "%s — %s%s" % [_plain(String(row.get("name", ""))), _plain(String(row.get("intelligence_name", ""))), suffix],
			}
		)
	_add_option_row("pair_a", "First pet", entries, _pair_a)
	_add_option_row("pair_b", "Second pet", entries, _pair_b)
	var chosen_a := _find_own_pet(_pets_view, _pair_a)
	var chosen_b := _find_own_pet(_pets_view, _pair_b)
	if not chosen_a.is_empty():
		_add_line(
			"First: %s, %s." % [_plain(String(chosen_a.get("name", ""))), _plain(String(chosen_a.get("state_word", "")))],
			15,
			"PairFirstLine"
		)
	if not chosen_b.is_empty():
		_add_line(
			"Second: %s, %s." % [_plain(String(chosen_b.get("name", ""))), _plain(String(chosen_b.get("state_word", "")))],
			15,
			"PairSecondLine"
		)
	_add_action_button("pet_pair", "Pair these pets", false, _on_pair)


func _on_pair() -> void:
	_send("pet_pair", {"pet_a": _pair_a, "pet_b": _pair_b})


func _build_tame_tab() -> void:
	var row := _species_row(_species)
	_add_heading("Tame a creature", 18)
	_add_line("A tame needs the right approach for that creature. Each approach has its own difficulty and risk. Each step needs time. A bonded familiar pet at home adds a bond chance bonus.", 14, "TameHintLine")
	_add_option_row("species", "Creature", _species_entries(), _species)
	_add_option_row("approach", "Approach", _approach_entries(), _approach)
	var familiar_entries: Array = [{"id": "", "text": "None"}]
	for raw: Variant in _pets_view.get("pets", []):
		if typeof(raw) == TYPE_DICTIONARY:
			var pet_row: Dictionary = raw
			familiar_entries.append(
				{
					"id": String(pet_row.get("id", "")),
					"text": "%s (bond %d)" % [_plain(String(pet_row.get("name", ""))), int(pet_row.get("bond", 0))],
				}
			)
	_add_option_row("familiar", "Familiar (optional)", familiar_entries, _familiar)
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
		var allowed_text := _plain(String(row.get("tame_allowed_names", "")))
		if not allowed_text.is_empty():
			_add_line("Approaches that can work: " + allowed_text + ".", 14, "TameAllowedLine")
		var reason_text := _plain(String(row.get("tame_tier_reason", "")))
		if not reason_text.is_empty():
			_add_line(reason_text, 14, "TameReasonLine")
		var gate_taming := int(row.get("tame_gate_taming", 0))
		var gate_awareness := int(row.get("tame_gate_awareness", 0))
		if gate_taming > 0 or gate_awareness > 0:
			_add_line("Needs taming skill level %d or awareness level %d." % [gate_taming, gate_awareness], 14, "TameGateLine")
		var picked := _strategy_row(_approach)
		if not picked.is_empty():
			_add_line(_plain(String(picked.get("line", ""))), 14, "ApproachLine")
			var good_for := _plain(String(picked.get("good_for", "")))
			if not good_for.is_empty():
				_add_line("Good for: " + good_for, 14, "ApproachGoodLine")
			var risk := _plain(String(picked.get("risk", "")))
			if not risk.is_empty():
				_add_line("Risk: " + risk, 14, "ApproachRiskLine")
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


func _on_feed_pressed() -> void:
	if not _pending_action.is_empty():
		return
	_start_action("pet_feed")


func _on_hit_pressed() -> void:
	if not _pending_action.is_empty():
		return
	_confirm_action = "pet_hit"
	_feedback = "Confirm trust loss: this lowers your pet's loyalty and bond."
	refresh()


func _on_hit_confirm() -> void:
	if _pending_action.is_empty() and _confirm_action == "pet_hit":
		_start_action("pet_hit")


func _on_hit_cancel() -> void:
	_confirm_action = ""
	_feedback = "Trust loss cancelled. Nothing changed."
	refresh()


func _start_action(action: String) -> void:
	var failure := _precheck_failure(_pet, action)
	if not failure.is_empty():
		_confirm_action = ""
		_feedback = failure
		refresh()
		return
	var row := _find_own_pet(_pets_view, _pet)
	_pending_before = row.duplicate(true)
	_pending_action = action
	_confirm_action = ""
	_feedback = ""
	refresh()
	_send(action, {"pet": _pet})


func _on_tame() -> void:
	var payload := {"species": _species, "approach": _approach}
	if not _familiar.is_empty():
		payload["pet"] = _familiar
	_send("pet_tame", payload)


func _on_capture_wild() -> void:
	_send("pet_capture", {"species": _species, "approach": _approach})


func _on_catch_stray() -> void:
	_send("pet_catch", {"pet": _stray, "approach": "quiet"})
