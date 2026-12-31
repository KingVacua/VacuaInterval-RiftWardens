extends PanelContainer
# gdlint: disable=max-public-methods,max-file-lines
signal action_sent(action: String, payload: Dictionary)

## The magic panel in the style of the forge and pet panels. It opens only at a
## hidden way in. Ways shows the hidden place at hand and any way already
## opened. Study shows the rank gate, progress, proof and price. Spells shows
## the learned spells with their effect, price and limit.
##
## Every name, line, cost and number comes from the server view. Nothing here
## rolls a die or decides a rule: every action goes to the server and the
## server answer comes back in the view.

const UiStyle := preload("res://controls/ui_style.gd")
const TAB_NAMES := ["ways", "study", "spells"]
const TAB_LABELS := {"ways": "Ways", "study": "Study", "spells": "Spells"}

var _controls
var _settings
var _host: Node = null
var _built := false
var _magic_view: Dictionary = {}
var _server_line := ""
var _tab := "ways"
var _active := false
var _signature := ""
var _way := ""
var _spell := ""
var _part := ""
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
	if _host != null or not is_inside_tree():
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
	var raw_magic: Variant = view_now.get("magic", null)
	if typeof(raw_magic) != TYPE_DICTIONARY:
		return
	var next_view: Dictionary = raw_magic
	var next_line := String(view_now.get("line", ""))
	if JSON.stringify(next_view) == JSON.stringify(_magic_view) and next_line == _server_line:
		return
	show_magic(next_view, next_line)


func setup(controls_manager = null, settings_manager = null) -> void:
	_controls = controls_manager
	_settings = settings_manager
	if _settings != null and is_inside_tree() and _built:
		UiStyle.apply_tree(self, _settings.values)


## Shows one magic view and optional server line. This is the only data input.
func show_magic(magic_view: Dictionary, line: String = "") -> void:
	_magic_view = magic_view.duplicate(true) if typeof(magic_view) == TYPE_DICTIONARY else {}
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


func way_ids() -> Array:
	var out: Array = []
	for raw: Variant in _magic_view.get("near", []):
		if typeof(raw) == TYPE_DICTIONARY:
			var way_id := String((raw as Dictionary).get("id", ""))
			if not out.has(way_id):
				out.append(way_id)
	for raw: Variant in _magic_view.get("ways", []):
		if typeof(raw) == TYPE_DICTIONARY:
			var way_id := String((raw as Dictionary).get("id", ""))
			if not out.has(way_id):
				out.append(way_id)
	return out


func spell_ids() -> Array:
	var out: Array = []
	for raw: Variant in _magic_view.get("spells", []):
		if typeof(raw) == TYPE_DICTIONARY:
			out.append(String((raw as Dictionary).get("id", "")))
	return out


func part_ids(spell_id: String = "") -> Array:
	var out: Array = []
	var row := _spell_row(spell_id if not spell_id.is_empty() else _spell)
	for raw: Variant in row.get("parts", []):
		if typeof(raw) == TYPE_DICTIONARY:
			out.append(String((raw as Dictionary).get("id", "")))
	return out


func select_part(part_id: String) -> bool:
	if not part_ids().has(part_id):
		return false
	_part = part_id
	refresh()
	return true


func select_way(way_id: String) -> bool:
	if not way_ids().has(way_id):
		return false
	_way = way_id
	refresh()
	return true


func select_spell(spell_id: String) -> bool:
	if not spell_ids().has(spell_id):
		return false
	_spell = spell_id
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
	_title_label.text = "Magic"
	_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_label.add_theme_font_size_override("font_size", 26)
	_title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	header.add_child(_title_label)
	_hint_label = Label.new()
	_hint_label.name = "Hint"
	_hint_label.add_theme_font_size_override("font_size", 13)
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rows.add_child(_hint_label)
	var tab_bar := HBoxContainer.new()
	tab_bar.name = "Tabs"
	tab_bar.add_theme_constant_override("separation", 6)
	rows.add_child(tab_bar)
	for tab_key: String in TAB_NAMES:
		var tab_button := Button.new()
		tab_button.name = "Tab_" + tab_key
		tab_button.text = String(TAB_LABELS[tab_key])
		tab_button.toggle_mode = true
		tab_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab_button.custom_minimum_size = Vector2(0, 34)
		tab_button.add_theme_font_size_override("font_size", 16)
		tab_button.pressed.connect(_on_tab_pressed.bind(tab_key))
		tab_bar.add_child(tab_button)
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
	var signature := JSON.stringify([_magic_view, _server_line, _tab, _way, _spell, _part])
	if signature == _signature and _content.get_child_count() != 0:
		return
	_signature = signature
	_title_label.text = "Magic"
	var skill := _plain(String(_magic_view.get("skill", "")))
	var unlocked := int(_magic_view.get("ways_unlocked", 0))
	_hint_label.text = skill + " · " + str(unlocked) + " way(s) in · magic is rare knowledge"
	_status_label.text = _server_line
	_status_label.visible = not _server_line.is_empty()
	for tab_key: String in TAB_NAMES:
		var button: Button = _tab_buttons.get(tab_key, null)
		if button != null:
			button.button_pressed = tab_key == _tab
	_clear_content()
	match _tab:
		"ways":
			_build_ways_tab()
		"study":
			_build_study_tab()
		"spells":
			_build_spells_tab()
	if _settings != null:
		UiStyle.apply_tree(self, _settings.values)


func _clear_content() -> void:
	for child: Node in _content.get_children():
		_content.remove_child(child)
		child.queue_free()
	_option_nodes.clear()
	_action_buttons.clear()


func _ensure_selections() -> void:
	var ways := way_ids()
	if ways.is_empty():
		_way = ""
	elif not ways.has(_way):
		var pick := ""
		for raw: Variant in _magic_view.get("near", []):
			if typeof(raw) == TYPE_DICTIONARY and bool((raw as Dictionary).get("here", false)):
				pick = String((raw as Dictionary).get("id", ""))
				if bool((raw as Dictionary).get("unlocked", false)):
					break
		if pick.is_empty():
			pick = String(ways[0])
		_way = pick
	var spells := spell_ids()
	if spells.is_empty():
		_spell = ""
	elif not spells.has(_spell):
		var next_spell := String(_magic_view.get("next_spell", ""))
		_spell = next_spell if spells.has(next_spell) else String(spells[0])
	var parts := part_ids()
	if parts.is_empty():
		_part = ""
	elif not parts.has(_part):
		var pick_part := String(parts[0])
		var row := _spell_row(_spell)
		for raw_part: Variant in row.get("parts", []):
			if typeof(raw_part) == TYPE_DICTIONARY and not bool((raw_part as Dictionary).get("met", false)):
				pick_part = String((raw_part as Dictionary).get("id", ""))
				break
		_part = pick_part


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
		"way":
			_way = picked
		"spell", "cast_spell":
			_spell = picked
			_part = ""
			if key == "cast_spell":
				_tab = "spells"
			else:
				_tab = "study"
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


func _way_row(way_id: String) -> Dictionary:
	for key: String in ["near", "ways"]:
		for raw: Variant in _magic_view.get(key, []):
			if typeof(raw) == TYPE_DICTIONARY and String((raw as Dictionary).get("id", "")) == way_id:
				return raw
	return {}


func _spell_row(spell_id: String) -> Dictionary:
	for raw: Variant in _magic_view.get("spells", []):
		if typeof(raw) == TYPE_DICTIONARY and String((raw as Dictionary).get("id", "")) == spell_id:
			return raw
	return {}


func _part_row(part_id: String) -> Dictionary:
	for raw: Variant in _spell_row(_spell).get("parts", []):
		if typeof(raw) == TYPE_DICTIONARY and String((raw as Dictionary).get("id", "")) == part_id:
			return raw
	return {}


func _self_spell_row(spell_id: String) -> Dictionary:
	var raw_self: Variant = _magic_view.get("self", null)
	if typeof(raw_self) != TYPE_DICTIONARY:
		return {}
	for raw: Variant in (raw_self as Dictionary).get("spells", []):
		if typeof(raw) == TYPE_DICTIONARY and String((raw as Dictionary).get("id", "")) == spell_id:
			return raw
	return {}


## Shows only the numbers the server sent in the magic view self object: the
## four parts with their value and next threshold, the daily casts used and the
## wait time left. When the server sends no self object, no block is built.
func _build_self_knowledge() -> void:
	var raw_self: Variant = _magic_view.get("self", null)
	if typeof(raw_self) != TYPE_DICTIONARY:
		return
	var self_view: Dictionary = raw_self
	if self_view.is_empty():
		return
	var row := _self_spell_row(_spell)
	if row.is_empty():
		return
	_add_heading("Your magic knowledge", 16)
	for raw_part: Variant in row.get("parts", []):
		if typeof(raw_part) != TYPE_DICTIONARY:
			continue
		var part: Dictionary = raw_part
		_add_line(
			"%s: %d, next threshold %d." % [
				String(part.get("name", "")),
				int(part.get("value", 0)),
				int(part.get("next_threshold", 0)),
			],
			14,
			"SelfPartLine_" + String(part.get("id", ""))
		)
	_add_line(
		"Daily casts used: %d of %d. Wait time left: %s seconds." % [
			int(self_view.get("daily_casts_used", 0)),
			int(self_view.get("daily_cast_limit", 0)),
			str(float(self_view.get("wait_seconds_left", 0.0))),
		],
		14,
		"SelfCastLine"
	)


func _part_entries() -> Array:
	var out: Array = []
	for raw: Variant in _spell_row(_spell).get("parts", []):
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var row: Dictionary = raw
		out.append(
			{
				"id": String(row.get("id", "")),
				"text": "%s (%d of %d)" % [String(row.get("name", "")), int(row.get("value", 0)), int(row.get("required", 0))],
			}
		)
	return out


func _way_entries() -> Array:
	var out: Array = []
	for raw_id: Variant in way_ids():
		var way_id := String(raw_id)
		var row := _way_row(way_id)
		if row.is_empty():
			continue
		var state_text := "opened" if bool(row.get("unlocked", false)) else "hidden here"
		out.append(
			{
				"id": way_id,
				"text": "%s (%s, %s)" % [_plain(String(row.get("name", ""))), _plain(String(row.get("kind", ""))), state_text],
			}
		)
	return out


func _spell_entries() -> Array:
	var out: Array = []
	for raw: Variant in _magic_view.get("spells", []):
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var row: Dictionary = raw
		var state_text := "learned" if bool(row.get("learned", false)) else str(int(row.get("progress", 0))) + "%"
		out.append(
			{
				"id": String(row.get("id", "")),
				"text": "%d. %s — %s" % [int(row.get("rank", 1)), _plain(String(row.get("name", ""))), state_text],
			}
		)
	return out


func _build_ways_tab() -> void:
	var near: Array = _magic_view.get("near", [])
	_add_heading("Ways into magic", 18)
	_add_line(
		"Ways in are few and hidden: a discovery in a hard-to-reach place, a teacher who agrees to take a student, or an old text. There is no trainer in town and no menu.",
		14,
		"WaysHintLine"
	)
	if near.is_empty():
		_add_line("No hidden way in is close enough to use here.", 15, "NearNoneLine")
	var entries := _way_entries()
	if entries.is_empty():
		_add_line("You have not found a way into magic yet.", 15, "NoWaysLine")
		return
	_add_option_row("way", "Place", entries, _way)
	var chosen := _way_row(_way)
	if chosen.is_empty():
		return
	_add_line("%s — %s" % [_plain(String(chosen.get("name", ""))), _plain(String(chosen.get("kind", "")))], 16, "WayNameLine")
	_add_line(String(chosen.get("line", "")), 14, "WayLine")
	_add_line(String(chosen.get("hours_text", "")), 14, "WayHoursLine")
	if bool(chosen.get("in_hours", false)):
		_add_line("The hour fits now.", 14, "WayHourFitLine")
	else:
		_add_line(String(chosen.get("hour_line", "")), 14, "WayHourRefusalLine")
	_add_line("Price for this way in: " + String(chosen.get("price_text", "")), 14, "WayPriceLine")
	if bool(chosen.get("unlocked", false)):
		_add_line("This way is open. You can study here at the fitting hour.", 15, "WayOpenLine")
	else:
		_add_line(String(chosen.get("price_line", "")), 15, "WayPriceNoteLine")
	var verb := _plain(String(chosen.get("verb", "")))
	var name := _plain(String(chosen.get("name", "")))
	_add_action_button("way", verb + " " + name, bool(chosen.get("unlocked", false)), _on_use_way)


func _build_study_tab() -> void:
	var row := _spell_row(_spell)
	_add_heading("Study and rank gates", 18)
	var step := int(_magic_view.get("tune", {}).get("practice_step_percent", 2))
	_add_line(
		"A small practice raises progress by %d%%. A failed lesson burns the effort and can cost health. Each rank needs proof you understand, shown in play." % step,
		14,
		"StudyHintLine"
	)
	if row.is_empty():
		_add_line("No spell data is here.", 15, "NoSpellLine")
		return
	_add_option_row("spell", "Lesson", _spell_entries(), _spell)
	var learned := bool(row.get("learned", false))
	_add_line(
		"%d. %s — %s" % [
			int(row.get("rank", 1)),
			_plain(String(row.get("name", ""))),
			"learned" if learned else str(int(row.get("progress", 0))) + "% progress",
		],
		16,
		"SpellNameLine"
	)
	_add_line(_plain(String(row.get("effect_name", ""))), 14, "SpellEffectLine")
	_add_line(_plain(String(row.get("line", ""))), 14, "SpellLine")
	_add_line(
		"Progress: %d of %d percent. Practice step: %d percent." % [
			int(row.get("progress", 0)),
			int(_magic_view.get("tune", {}).get("max_progress", 100)),
			step,
		],
		15,
		"ProgressLine"
	)
	_add_line(
		"Proof: %s. Proof needs %d percent progress." % [
			"shown" if bool(row.get("proof_done", false)) else "not shown",
			int(row.get("proof_at", 0)),
		],
		14,
		"ProofLine"
	)
	var prereq := _plain(String(row.get("prereq_name", "")))
	if not prereq.is_empty():
		_add_line(
			"Earlier spell: %s (%s). Proof needs %d use(s) of it in play; used %d." % [
				prereq,
				"known" if bool(row.get("prereq_known", false)) else "not known",
				int(row.get("proof_casts", 0)),
				int(row.get("casts", 0)),
			],
			14,
			"PrereqLine"
		)
	_add_line(
		"Study time: %s of %s seconds needed for this rank." % [
			str(float(row.get("study_time", 0.0))),
			str(float(row.get("min_study_time", 0.0))),
		],
		14,
		"StudyTimeLine"
	)
	_add_line("Learning price: " + String(row.get("price_text", "")), 14, "LearnPriceLine")
	_add_line("Limit when cast: " + String(row.get("limit_text", "")), 14, "SpellLimitLine")
	_build_self_knowledge()
	_add_heading("Four parts of this spell", 16)
	_add_line(
		"A spell needs theory, form, word and feel at their own level before it can be cast. Each action gives a small gain. The feel part is rare and comes only from a teacher or a real cast.",
		14,
		"PartsHintLine"
	)
	for raw_part: Variant in row.get("parts", []):
		if typeof(raw_part) != TYPE_DICTIONARY:
			continue
		var part_row: Dictionary = raw_part
		_add_line(
			"%s: %d of %d (%s). Earn it: %s" % [
				String(part_row.get("name", "")),
				int(part_row.get("value", 0)),
				int(part_row.get("required", 0)),
				"met" if bool(part_row.get("met", false)) else "missing",
				String(part_row.get("way_line", "")),
			],
			14,
			"PartLine_" + String(part_row.get("id", ""))
		)
	if not part_ids().is_empty():
		_add_option_row("part", "Part", _part_entries(), _part)
	var missing_line := String(row.get("missing_part_line", ""))
	if not missing_line.is_empty():
		_add_line(missing_line, 14, "MissingPartLine")
	var wait := float(_magic_view.get("ready_in", 0.0))
	if wait > 0.0:
		_add_line("Give the lesson time: " + str(wait) + " seconds before the next step.", 14, "WaitLine")
	var part_wait := float(_magic_view.get("part_ready_in", 0.0))
	if part_wait > 0.0:
		_add_line("Give the last part lesson time: " + str(part_wait) + " seconds.", 14, "PartWaitLine")
	_add_action_button("study", "Study the lesson", false, _on_study)
	_add_action_button("practice", "Practice a little", false, _on_practice)
	_add_action_button("part_here", "Study or learn the chosen part here", false, _on_part_here)
	_add_action_button("part_practice", "Practise the chosen part without casting", false, _on_part_practice)
	_add_action_button("prove", "Show you understand", false, _on_prove)
	_add_action_button("learn", "Learn this spell", false, _on_learn)


func _build_spells_tab() -> void:
	var row := _spell_row(_spell)
	_add_heading("Known spells", 18)
	_add_line(
		"No starting character knows any magic. A spell bends one rule of the world for a moment and charges a real price with a real limit.",
		14,
		"SpellsHintLine"
	)
	var entries := _spell_entries()
	if entries.is_empty():
		return
	_add_option_row("cast_spell", "Spell", entries, _spell)
	if row.is_empty():
		return
	var learned := bool(row.get("learned", false))
	_add_line(
		"%d. %s — %s" % [
			int(row.get("rank", 1)),
			_plain(String(row.get("name", ""))),
			"learned" if learned else "not learned yet",
		],
		16,
		"CastSpellLine"
	)
	_add_line(_plain(String(row.get("effect_name", ""))), 14, "CastEffectLine")
	_add_line(_plain(String(row.get("line", ""))), 14, "CastLine")
	_add_line("Price: " + String(row.get("price_text", "")), 14, "CastPriceLine")
	_add_line("Limit: " + String(row.get("limit_text", "")), 14, "CastLimitLine")
	_add_line("Cast chance: " + str(int(_magic_view.get("cast_chance", 0))) + " percent. Failed casts today: " + str(int(_magic_view.get("failed_casts_today", 0))) + " of " + str(int(_magic_view.get("failed_cast_daily_limit", 0))) + ".", 14, "CastChanceLine")
	var missing_cast := String(row.get("missing_part_line", ""))
	if not missing_cast.is_empty():
		_add_line(missing_cast, 14, "CastMissingPartLine")
	var active: Array = _magic_view.get("active", [])
	if active.is_empty():
		_add_line("No spell is bending the world right now.", 14, "NoActiveLine")
	else:
		for raw: Variant in active:
			var effect: Dictionary = raw
			_add_line(
				"%s is bending the world for %s more seconds at %d,%d." % [
					_plain(String(effect.get("name", ""))),
					str(float(effect.get("remaining", 0.0))),
					int(effect.get("x", 0)),
					int(effect.get("y", 0)),
				],
				14,
				"ActiveEffectLine"
			)
	var wait := float(_magic_view.get("cast_ready_in", 0.0))
	if wait > 0.0:
		_add_line("The price is not ready yet: " + str(wait) + " seconds.", 14, "CastWaitLine")
	_add_action_button("cast", "Cast this spell", not learned or not bool(row.get("parts_met", true)), _on_cast)


func _on_use_way() -> void:
	_send("magic_way", {"way": _way})


func _on_study() -> void:
	_send("magic_study", {"spell": _spell, "way": _way})


func _on_practice() -> void:
	_send("magic_practice", {"spell": _spell, "way": _way})


func _part_source_here() -> String:
	var way := _way_row(_way)
	var kind := String(way.get("kind", ""))
	if kind == "teacher":
		return "teacher"
	if kind == "old_text":
		return "book"
	return "study"


func _on_part_here() -> void:
	_send("magic_part", {"spell": _spell, "part": _part, "way": _way, "source": _part_source_here()})


func _on_part_practice() -> void:
	_send("magic_part", {"spell": _spell, "part": _part, "way": _way, "source": "practice"})


func _on_prove() -> void:
	_send("magic_prove", {"spell": _spell, "way": _way})


func _on_learn() -> void:
	_send("magic_learn", {"spell": _spell, "way": _way})


func _on_cast() -> void:
	_send("magic_cast", {"spell": _spell})
