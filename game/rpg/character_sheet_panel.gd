extends PanelContainer
## The character sheet panel: one place for a character's stats, experience,
## skills, carried items and what the carried items change in a fight.
##
## Every number comes from existing code: Rules for stats and experience,
## Skills.line for each skill, Rules.load_items and fight/items.json for the
## item lines, and tables/odds_reader.gd for the fight carry line, which calls
## the same fight/odds.gd preview the fight view uses. The panel pauses the
## world while it is open.

const Rules := preload("res://rpg/rules.gd")
const Skills := preload("res://rpg/skills.gd")
const WorldSkills := preload("res://server/world_skills.gd")
const OddsReader := preload("res://tables/odds_reader.gd")

const FIGHT_ITEMS_PATH := "res://fight/items.json"
const NOTICE := (
	"PLACEHOLDER: Names and numbers in this panel are placeholders until final values are set."
)
const NO_STATS_LINE := "PLACEHOLDER: Stats are not set yet for this new character."
const NO_ITEMS_LINE := "PLACEHOLDER: No items carried."
const NO_SKILLS_LINE := "PLACEHOLDER: No skills yet."
const NO_FIGHT_LINE := "PLACEHOLDER: Fight carry: the odds table is not available."
const BASELINE_MOVE := "press"
const BASELINE_POSTURE := "press"

var skill_table: Dictionary = {}
var item_table: Dictionary = {}
var fight_items: Dictionary = {}
var _controls
var _save: Dictionary = {}
var _source: Dictionary = {}
var _party: Dictionary = {}
var _role := ""
var _inventory: Array = []
var _training_items: Dictionary = {}
var _stat_line := ""
var _experience_line := ""
var _skill_lines: Array = []
var _item_lines: Array = []
var _fight_line := ""
var _notice := NOTICE
var _lines: Array = []
var _fight_cache_key := ""
var _fight_cache_line := ""
var _built := false
var _was_paused := false
var _pause_owned := false
var _host: Node = null

@onready var _title: Label = $Margin/Rows/Header/Title
@onready var _hint: Label = $Margin/Rows/Hint
@onready var _list: VBoxContainer = $Margin/Rows/Scroll/List
@onready var _close_button: Button = $Margin/Rows/Footer/Close


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visibility_changed.connect(_on_visibility_changed)
	if _close_button != null:
		_close_button.pressed.connect(close)
	_ensure_tables()
	if _hint != null:
		_hint.text = _notice
	refresh()


func _exit_tree() -> void:
	_release_pause()


func _process(_delta: float) -> void:
	_bind_host()
	_sync_client_view()
	if visible:
		refresh()


## The online client holds the server view and the controls manager. Bind to it
## when this panel is a child of the client, so the client scene needs no extra
## wiring code of its own.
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


func _sync_client_view() -> void:
	if _host == null:
		return
	if _controls == null:
		_controls = _host.get("controls")
	if visible and not _host.town_visible() and not _host.game_visible():
		close()
	var view_raw: Variant = _host.get("view")
	var view_now: Dictionary = view_raw if typeof(view_raw) == TYPE_DICTIONARY else {}
	var table_raw: Variant = _host.get("skills")
	var table: Dictionary = (
		table_raw
		if typeof(table_raw) == TYPE_DICTIONARY and not (table_raw as Dictionary).is_empty()
		else skill_table
	)
	show_view(view_now, table)


func setup(controls_manager = null) -> void:
	_controls = controls_manager


## Shows one saved character. A plain character dictionary with a "skills" row
## is enough; an old or partial save starts the missing skills at level 1.
func show_character(
	character: Dictionary,
	table := {},
	role := "",
	party := {},
	inventory: Array = []
) -> void:
	_ensure_tables()
	_use_table(table)
	_save = character if typeof(character) == TYPE_DICTIONARY else {}
	_source = _save
	_party = party if typeof(party) == TYPE_DICTIONARY and _looks_like_party(party) else {}
	_role = role
	_pick_role()
	_inventory = _clean_inventory(inventory)
	refresh()


## Shows the character of one party for this role, or the first character when
## the role is empty.
func show_party(party: Dictionary, role := "", table := {}, inventory: Array = []) -> void:
	show_save(party, table, role, inventory)


## Shows a viewing player's character from a save or party dictionary. A whole
## save with "party" or "characters", or one character with "skills", all work.
func show_save(save: Dictionary, table := {}, role := "", inventory: Array = []) -> void:
	_ensure_tables()
	_use_table(table)
	_save = save if typeof(save) == TYPE_DICTIONARY else {}
	var scope: Dictionary = _save
	var inv: Array = inventory
	var own_role := role
	var wrapped: Variant = _save.get("party", null)
	if typeof(wrapped) == TYPE_DICTIONARY:
		scope = wrapped
		if own_role.is_empty():
			own_role = String(_save.get("role", ""))
		if inv.is_empty():
			var raw_inv: Variant = _save.get("inventory", null)
			if typeof(raw_inv) == TYPE_ARRAY:
				inv = raw_inv
	_party = scope if _looks_like_party(scope) else {}
	_source = _character_from(scope, own_role)
	_role = own_role
	_pick_role()
	_inventory = _clean_inventory(inv)
	refresh()


## Shows the viewing player's character from one server view. The server owns
## the party, the role and the character's own inventory.
func show_view(view_now: Dictionary, table := {}) -> void:
	_ensure_tables()
	_use_table(table)
	_save = view_now if typeof(view_now) == TYPE_DICTIONARY else {}
	var raw_party: Variant = _save.get("party", null)
	_party = (
		raw_party
		if typeof(raw_party) == TYPE_DICTIONARY and _looks_like_party(raw_party)
		else {}
	)
	_role = String(_save.get("role", ""))
	_pick_role()
	_source = _character_from(_party, _role)
	var raw_inv: Variant = _save.get("inventory", null)
	_inventory = _clean_inventory(raw_inv if typeof(raw_inv) == TYPE_ARRAY else [])
	_training_items = {}
	var raw_training: Variant = _save.get("training", null)
	if typeof(raw_training) == TYPE_DICTIONARY:
		var raw_defs: Variant = (raw_training as Dictionary).get("items", null)
		if typeof(raw_defs) == TYPE_DICTIONARY:
			for key: Variant in (raw_defs as Dictionary):
				var def: Variant = (raw_defs as Dictionary)[key]
				if typeof(def) == TYPE_DICTIONARY:
					_training_items[String(key)] = (def as Dictionary).duplicate(true)
	refresh()


func _ensure_tables() -> void:
	if skill_table.is_empty():
		skill_table = Skills.load_skills()
	if item_table.is_empty():
		item_table = Rules.load_items()
	if fight_items.is_empty():
		fight_items = load_fight_items()


func _use_table(table: Variant) -> void:
	if typeof(table) == TYPE_DICTIONARY and not (table as Dictionary).is_empty():
		skill_table = table
	elif skill_table.is_empty():
		skill_table = Skills.load_skills()


func _looks_like_party(value: Dictionary) -> bool:
	for key: String in ["stats", "experience", "total_experience", "characters", "roles", "health"]:
		if value.has(key):
			return true
	return false


func _pick_role() -> void:
	if not _role.is_empty():
		return
	var raw_roles: Variant = _party.get("roles", [])
	if typeof(raw_roles) == TYPE_ARRAY and not (raw_roles as Array).is_empty():
		_role = String((raw_roles as Array)[0])
		return
	var raw_chars: Variant = _party.get("characters", null)
	if typeof(raw_chars) == TYPE_DICTIONARY:
		for key: Variant in (raw_chars as Dictionary):
			_role = String(key)
			return


func _character_from(scope: Dictionary, role: String) -> Dictionary:
	var raw_chars: Variant = scope.get("characters", null)
	if typeof(raw_chars) == TYPE_DICTIONARY and not (raw_chars as Dictionary).is_empty():
		var chars: Dictionary = raw_chars
		if not role.is_empty() and chars.has(role):
			var picked: Variant = chars[role]
			return picked if typeof(picked) == TYPE_DICTIONARY else {}
		for key: Variant in chars:
			var candidate: Variant = chars[key]
			if typeof(candidate) == TYPE_DICTIONARY:
				return candidate
		return {}
	if typeof(scope.get("skills", null)) == TYPE_DICTIONARY:
		return scope
	return {}


## A clean copy holding only known skills with whole, non-negative uses and a
## level of at least 1. Unknown and malformed rows never reach Skills.line.
func _safe_character() -> Dictionary:
	var out := {"skills": {}}
	if typeof(_source) != TYPE_DICTIONARY:
		return out
	var raw_skills: Variant = _source.get("skills", null)
	if typeof(raw_skills) != TYPE_DICTIONARY:
		return out
	var rows: Dictionary = raw_skills
	var table: Dictionary = skill_table if not skill_table.is_empty() else Skills.load_skills()
	var clean: Dictionary = {}
	for raw_id: Variant in rows:
		var id := String(raw_id)
		if id.is_empty() or not table.has(id):
			continue
		var raw_row: Variant = rows[raw_id]
		if typeof(raw_row) != TYPE_DICTIONARY:
			continue
		var row: Dictionary = raw_row
		clean[id] = {
			"uses": maxi(0, int(row.get("uses", 0))),
			"level": maxi(1, int(row.get("level", 1))),
		}
	out["skills"] = clean
	return out


func _clean_inventory(raw: Variant) -> Array:
	var out: Array = []
	if typeof(raw) != TYPE_ARRAY:
		return out
	for entry: Variant in raw:
		if typeof(entry) == TYPE_STRING and not String(entry).is_empty():
			out.append(String(entry))
	return out


func _stat_line_now() -> String:
	if _role.is_empty() or _party.is_empty():
		return NO_STATS_LINE
	var raw_stats: Variant = _party.get("stats", null)
	if typeof(raw_stats) != TYPE_DICTIONARY or not (raw_stats as Dictionary).has(_role):
		return NO_STATS_LINE
	var parts := PackedStringArray()
	for stat: String in Rules.STATS:
		parts.append("%s %d" % [stat, Rules.stat_of(_party, _role, stat)])
	return "Stats: " + ", ".join(parts) + "."


func _item_line(item_id: String, count: int) -> String:
	var item: Dictionary = item_table.get(item_id, {})
	if item.is_empty():
		item = _training_items.get(item_id, {})
	var fight_def: Dictionary = fight_items.get(item_id, {})
	var item_name := String(item.get("name", item_id))
	if item_name.is_empty():
		item_name = item_id
	if fight_def.is_empty():
		var description := String(item.get("description", ""))
		if not description.is_empty():
			return "%s x%d - %s" % [item_name, count, description]
		return "%s x%d - PLACEHOLDER: No fight effect in item data." % [item_name, count]
	var label := String(fight_def.get("label", item_id))
	var parts := PackedStringArray()
	var effect := String(fight_def.get("effect", ""))
	if not effect.is_empty():
		parts.append(effect)
	var stat := String(fight_def.get("stat", ""))
	if not stat.is_empty():
		parts.append("%s +%d" % [stat, int(fight_def.get("bonus", 0))])
	for key: String in ["health", "poise"]:
		var value := int(fight_def.get(key, 0))
		if value != 0:
			parts.append("%s +%d" % [key, value])
	var damage := int(fight_def.get("damage", 0))
	if damage != 0:
		parts.append("damage %d" % damage)
	var raw_bands: Variant = fight_def.get("bands", [])
	if typeof(raw_bands) == TYPE_ARRAY and not (raw_bands as Array).is_empty():
		var bands := PackedStringArray()
		for band: Variant in raw_bands:
			bands.append(String(band))
		parts.append("bands " + ", ".join(bands))
	var detail := ", ".join(parts)
	if detail.is_empty():
		return "%s x%d - %s." % [item_name, count, label]
	return "%s x%d - %s: %s." % [item_name, count, label, detail]


func _item_lines_now() -> Array:
	var order: Array = []
	var counts: Dictionary = {}
	for item_id: String in _inventory:
		if not counts.has(item_id):
			order.append(item_id)
			counts[item_id] = 0
		counts[item_id] = int(counts[item_id]) + 1
	if order.is_empty():
		return [NO_ITEMS_LINE]
	var out: Array = []
	for item_id: String in order:
		out.append(_item_line(item_id, int(counts[item_id])))
	return out


func _fight_effect_line_now() -> String:
	var ids: Array = []
	for item_id: String in _inventory:
		if item_id.is_empty() or ids.has(item_id):
			continue
		if not fight_items.is_empty() and not fight_items.has(item_id):
			continue
		ids.append(item_id)
	var cache_key := ",".join(PackedStringArray(ids))
	if cache_key == _fight_cache_key and not _fight_cache_line.is_empty():
		return _fight_cache_line
	var with_items: Dictionary = OddsReader.baseline_preview(ids, BASELINE_MOVE, BASELINE_POSTURE)
	var none: Dictionary = OddsReader.baseline_preview([], BASELINE_MOVE, BASELINE_POSTURE)
	if with_items.is_empty() or none.is_empty():
		_fight_cache_key = cache_key
		_fight_cache_line = NO_FIGHT_LINE
		return _fight_cache_line
	var land := int(with_items.get("land", 0))
	var block := int(with_items.get("block", 0))
	var base_land := int(none.get("land", 0))
	var base_block := int(none.get("block", 0))
	var noun := "item" if ids.size() == 1 else "items"
	var line := (
		"PLACEHOLDER: Fight carry (baseline %s vs %s, %d carried %s): land %d%%, block %d%%; change land %s%%, block %s%%."
		% [
			BASELINE_MOVE,
			BASELINE_POSTURE,
			ids.size(),
			noun,
			land,
			block,
			_signed(land - base_land),
			_signed(block - base_block),
		]
	)
	_fight_cache_key = cache_key
	_fight_cache_line = line
	return _fight_cache_line


static func _signed(value: int) -> String:
	if value > 0:
		return "+" + str(value)
	return str(value)


func refresh() -> void:
	if not is_node_ready():
		return
	_ensure_tables()
	var table: Dictionary = skill_table if not skill_table.is_empty() else Skills.load_skills()
	var clean := _safe_character()
	_stat_line = _stat_line_now()
	_experience_line = WorldSkills.experience_line(_party)
	_skill_lines = []
	for raw_id: Variant in table:
		var id := String(raw_id)
		if id.is_empty():
			continue
		_skill_lines.append(Skills.line(clean, table, id))
	if _skill_lines.is_empty():
		_skill_lines.append(NO_SKILLS_LINE)
	_item_lines = _item_lines_now()
	_fight_line = _fight_effect_line_now()
	_notice = NOTICE
	var flat: Array = []
	flat.append("Stats")
	flat.append(_stat_line)
	flat.append("Experience")
	flat.append(_experience_line)
	flat.append("Skills")
	flat.append_array(_skill_lines)
	flat.append("Carried items")
	flat.append_array(_item_lines)
	flat.append("Fight items")
	flat.append(_fight_line)
	if _built and flat == _lines:
		if _hint != null:
			_hint.text = _notice
		return
	_lines = flat
	_built = true
	_rebuild_labels()
	if _hint != null:
		_hint.text = _notice


func _section_rows() -> Array:
	return [
		{"heading": "Stats", "lines": [_stat_line]},
		{"heading": "Experience", "lines": [_experience_line]},
		{"heading": "Skills", "lines": _skill_lines},
		{"heading": "Carried items", "lines": _item_lines},
		{"heading": "Fight items", "lines": [_fight_line]},
	]


func _rebuild_labels() -> void:
	if _list == null:
		return
	for child: Node in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	var line_index := 0
	for raw_section: Variant in _section_rows():
		var section: Dictionary = raw_section
		var heading := Label.new()
		heading.name = "Heading_" + String(section.get("heading", ""))
		heading.text = String(section.get("heading", ""))
		heading.add_theme_font_size_override("font_size", 18)
		_list.add_child(heading)
		for raw_line: Variant in section.get("lines", []):
			var label := Label.new()
			line_index += 1
			label.name = "Line" + str(line_index)
			label.text = String(raw_line)
			label.add_theme_font_size_override("font_size", 15)
			label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_list.add_child(label)


func stat_line() -> String:
	return _stat_line


func experience_line() -> String:
	return _experience_line


func skill_lines() -> Array:
	return _skill_lines.duplicate()


func item_lines() -> Array:
	return _item_lines.duplicate()


func fight_effect_line() -> String:
	return _fight_line


func notice_text() -> String:
	return _notice


func line_labels() -> Array:
	var out: Array = []
	if _list == null:
		return out
	for child: Node in _list.get_children():
		var label := child as Label
		if label != null and label.name.begins_with("Line"):
			out.append(label.text)
	return out


func text_now() -> String:
	var parts := PackedStringArray()
	if _title != null:
		parts.append(_title.text)
	if _hint != null:
		parts.append(_hint.text)
	for line: Variant in _lines:
		parts.append(String(line))
	return "\n".join(parts)


## Opens the panel and stops the world. The panel remembers whether the tree
## was already paused, so closing restores the earlier state.
func open() -> void:
	if visible:
		refresh()
		return
	var tree := get_tree()
	if tree != null:
		_was_paused = tree.paused
		if not tree.paused:
			tree.paused = true
			_pause_owned = true
	visible = true
	refresh()
	if _close_button != null:
		_close_button.grab_focus()


func close() -> void:
	visible = false
	_release_pause()


func toggle() -> void:
	if visible:
		close()
	else:
		open()


func is_open() -> bool:
	return visible


func _on_visibility_changed() -> void:
	if not visible:
		_release_pause()
	elif is_node_ready():
		refresh()


func _release_pause() -> void:
	if not _pause_owned:
		return
	_pause_owned = false
	var tree := get_tree()
	if tree != null and not _was_paused:
		tree.paused = false


func _input(event: InputEvent) -> void:
	_bind_host()
	if _controls == null:
		return
	if not visible:
		if _host == null:
			return
		if not _host.town_visible() or _host.fight_visible():
			return
		if _host.has_method("options_open") and _host.options_open():
			return
		var open_action: String = _controls.action_for_event(event, ["town", "menu"])
		if open_action == "character_sheet":
			_sync_client_view()
			open()
			var opened_viewport := get_viewport()
			if opened_viewport != null:
				opened_viewport.set_input_as_handled()
		return
	var action: String = _controls.action_for_event(event, ["town", "menu"])
	if action == "character_sheet" or action == "cancel":
		close()
		var viewport := get_viewport()
		if viewport != null:
			viewport.set_input_as_handled()


static func load_fight_items(path := FIGHT_ITEMS_PATH) -> Dictionary:
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		return {}
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	var raw: Variant = (parsed as Dictionary).get("items", {})
	if typeof(raw) != TYPE_DICTIONARY:
		return {}
	var out: Dictionary = {}
	for key: Variant in (raw as Dictionary):
		var entry: Variant = (raw as Dictionary)[key]
		if typeof(entry) == TYPE_DICTIONARY:
			out[String(key)] = (entry as Dictionary).duplicate(true)
	return out
