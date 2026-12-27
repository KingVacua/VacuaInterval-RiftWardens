extends PanelContainer
## The skills panel: every skill from rpg/skills.json, the three fight skills,
## magic knowledge and the forge skill. Each line shows the tier by name, the
## percent toward the next tier and the legacy level detail. All tier names and
## numbers come from rpg/skill_tiers.json. The panel pauses the world while it
## is open and refreshes on every frame, so a rise shows without a reopen.

const Skills := preload("res://rpg/skills.gd")
const Progress := preload("res://progress/skills.gd")
const Tiers := preload("res://rpg/skill_tiers.gd")
const TOP_FALLBACK := 5

var skill_table: Dictionary = {}
var _tiers_config: Dictionary = {}
var _controls
var _save: Dictionary = {}
var _source: Dictionary = {}
var _lines: Array = []
var _training_lines: Array = []
var _built := false
var _was_paused := false
var _pause_owned := false
var _host: Node = null

@onready var _title: Label = $Margin/Rows/Header/Title
@onready var _hint: Label = $Margin/Rows/Hint
@onready var _list: VBoxContainer = $Margin/Rows/Scroll/List
@onready var _top_level: Label = $Margin/Rows/TopLevel
@onready var _close_button: Button = $Margin/Rows/Footer/Close


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visibility_changed.connect(_on_visibility_changed)
	if _close_button != null:
		_close_button.pressed.connect(close)
	if _hint != null:
		_hint.text = _hint_text()
	if _top_level != null:
		_top_level.text = top_level_text()
	if skill_table.is_empty():
		skill_table = Skills.load_skills()
	if _tiers_config.is_empty():
		_tiers_config = Tiers.load_config()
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
	var party_view: Dictionary = {}
	var raw_party: Variant = view_now.get("party", null)
	if typeof(raw_party) == TYPE_DICTIONARY:
		party_view = raw_party
	var role := String(view_now.get("role", ""))
	var table_raw: Variant = _host.get("skills")
	var table: Dictionary = (
		table_raw
		if typeof(table_raw) == TYPE_DICTIONARY and not (table_raw as Dictionary).is_empty()
		else skill_table
	)
	show_save(party_view, table, role)
	show_training(view_now.get("training", {}) if typeof(view_now.get("training", null)) == TYPE_DICTIONARY else {})


func setup(controls_manager = null) -> void:
	_controls = controls_manager


## Adds the server training skill lines (Melee and Toughness) below the
## standard skill rows. A missing or malformed training object clears them,
## so a panel without training data keeps its usual row count.
func show_training(training: Dictionary) -> void:
	var out: Array = []
	if typeof(training) == TYPE_DICTIONARY:
		var raw_lines: Variant = training.get("skill_lines", null)
		if typeof(raw_lines) == TYPE_ARRAY:
			for line: Variant in raw_lines:
				if typeof(line) == TYPE_STRING and not String(line).is_empty():
					out.append(String(line))
		elif typeof(training.get("skills", null)) == TYPE_ARRAY:
			for raw_row: Variant in training.get("skills", []):
				if typeof(raw_row) == TYPE_DICTIONARY:
					var line := String((raw_row as Dictionary).get("line", ""))
					if not line.is_empty():
						out.append(line)
	if out != _training_lines:
		_training_lines = out
		_lines = []
		refresh()


## Shows one saved character. A plain character dictionary with a "skills"
## row is enough; an old or partial save starts the missing skills at level 1.
func show_character(character: Dictionary, table := {}) -> void:
	_save = character if typeof(character) == TYPE_DICTIONARY else {}
	_source = _save
	_use_table(table)
	refresh()


## Shows the character of one party for this role, or the first character when
## the role is empty.
func show_party(party: Dictionary, role := "", table := {}) -> void:
	show_save(party, table, role)


## Shows the viewing player's character from a save or party dictionary. A
## whole save with "characters", a party with "party.characters", or one
## character with "skills" all work. Unknown skill ids are skipped.
func show_save(save: Dictionary, table := {}, role := "") -> void:
	_save = save if typeof(save) == TYPE_DICTIONARY else {}
	_use_table(table)
	_source = _character_from(_save, role)
	refresh()


func _use_table(table: Variant) -> void:
	if typeof(table) == TYPE_DICTIONARY and not (table as Dictionary).is_empty():
		skill_table = table
	elif skill_table.is_empty():
		skill_table = Skills.load_skills()


func _character_from(save: Dictionary, role: String) -> Dictionary:
	var scope: Dictionary = save
	var raw_party: Variant = save.get("party", null)
	if typeof(raw_party) == TYPE_DICTIONARY:
		scope = raw_party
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
	return save


## A clean copy holding only known skills with whole, non-negative uses and a
## level of at least 1. Unknown and malformed rows never reach Skills.line.
func _safe_character() -> Dictionary:
	var out: Dictionary = {"skills": {}}
	if typeof(_source) != TYPE_DICTIONARY:
		return out
	# Keep tier state and magic state, but never trust the raw skill rows.
	out = _source.duplicate(true)
	out["skills"] = {}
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


func refresh() -> void:
	if not is_node_ready():
		return
	var table: Dictionary = skill_table if not skill_table.is_empty() else Skills.load_skills()
	if _tiers_config.is_empty():
		_tiers_config = Tiers.load_config()
	var clean := _safe_character()
	var out: Array = []
	for raw_id: Variant in table:
		var id := String(raw_id)
		if id.is_empty() or Tiers.skill_def(id, _tiers_config).is_empty():
			continue
		var level := Skills.level_of(clean, id, table)
		var left := Skills.to_next(clean, id, table)
		var tail := "top level" if left <= 0 else str(left) + " uses to next level"
		out.append(
			Tiers.tier_line(clean, id, _tiers_config, "level %d, %s" % [level, tail])
		)
	var progress_config := Progress.load_config()
	for entry: Dictionary in Progress.entries(progress_config):
		var fid := String(entry.get("id", ""))
		if fid.is_empty() or Tiers.skill_def(fid, _tiers_config).is_empty():
			continue
		var flevel := Progress.level_of(clean, fid, progress_config)
		var fleft := Progress.to_next(clean, fid, progress_config)
		var ftail := "top level" if fleft <= 0 else str(fleft) + " experience to next level"
		out.append(
			Tiers.tier_line(clean, fid, _tiers_config, "level %d, %s" % [flevel, ftail])
		)
	if Tiers.skill_def("magic", _tiers_config).size() > 0:
		var magic_raw: Variant = clean.get("magic", {})
		var known := 0
		if typeof(magic_raw) == TYPE_DICTIONARY:
			var known_raw: Variant = (magic_raw as Dictionary).get("known", [])
			if typeof(known_raw) == TYPE_ARRAY:
				known = (known_raw as Array).size()
		out.append(
			Tiers.tier_line(clean, "magic", _tiers_config, "%d spells" % known)
		)
	if Tiers.skill_def("weapon_smithing", _tiers_config).size() > 0:
		out.append(Tiers.tier_line(clean, "weapon_smithing", _tiers_config, "forge"))
	out.append_array(_training_lines)
	if _built and out == _lines:
		return
	_lines = out
	_built = true
	_rebuild_labels()
	if _top_level != null:
		_top_level.text = top_level_text()
	if _hint != null:
		_hint.text = _hint_text()


func _rebuild_labels() -> void:
	if _list == null:
		return
	for child: Node in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	for index in _lines.size():
		var label := Label.new()
		label.name = "SkillLine" + str(index + 1)
		label.text = String(_lines[index])
		label.add_theme_font_size_override("font_size", 15)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_list.add_child(label)


func top_level_text() -> String:
	var names := Tiers.tier_names(_tiers_config)
	var top := "PLACEHOLDER: Mastery"
	if not names.is_empty():
		top = String(names[names.size() - 1])
	return "%s is the top tier." % top


func _hint_text() -> String:
	return "Every skill has five tiers. Each use adds a small percent; a tier needs proof in play."


func skill_lines() -> Array:
	return _lines.duplicate()


func line_labels() -> Array:
	var out: Array = []
	if _list == null:
		return out
	for child: Node in _list.get_children():
		var label := child as Label
		if label != null:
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
	if _top_level != null:
		parts.append(_top_level.text)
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
		if open_action == "skills_panel":
			_sync_client_view()
			open()
			var opened_viewport := get_viewport()
			if opened_viewport != null:
				opened_viewport.set_input_as_handled()
		return
	var action: String = _controls.action_for_event(event, ["town", "menu"])
	if action == "skills_panel" or action == "cancel":
		close()
		var viewport := get_viewport()
		if viewport != null:
			viewport.set_input_as_handled()
