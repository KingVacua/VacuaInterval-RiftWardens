extends SceneTree
## Headless check of the character sheet panel: open, close, pause, rebind,
## first-run and empty-bag lines, a full bag, and the fight item line matching
## the odds code for none, one common item and one rare item.
##
##   godot --headless --path game --script res://tests/character_sheet_check.gd
##
## Prints "CHARACTER SHEET OK" and exits 0, or lists the failures and exits 1.

const Rules := preload("res://rpg/rules.gd")
const Skills := preload("res://rpg/skills.gd")
const Odds := preload("res://fight/odds.gd")
const OddsReader := preload("res://tables/odds_reader.gd")
const WorldGround := preload("res://server/world_ground.gd")
const PanelScene := preload("res://rpg/character_sheet_panel.tscn")
const ControlsScript := preload("res://controls/controls.gd")
const TownScene := preload("res://world/town.tscn")

## game/rpg/rare_limits.json is not in the repo today, so the two existing
## placeholder items stand in for the common and rare sets.
const COMMON_ITEM := "item-might"
const RARE_ITEM := "item-wits"

class FakeHost extends Control:
	var controls
	var skills: Dictionary = {}
	var view: Dictionary = {}

	func town_visible() -> bool:
		return true

	func game_visible() -> bool:
		return true

	func fight_visible() -> bool:
		return false

	func options_open() -> bool:
		return false


var roles: Array = []
var skills: Dictionary = {}
var items: Dictionary = {}
var fight_items: Dictionary = {}
var failures: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	roles = Rules.load_roles()
	skills = Skills.load_skills()
	items = Rules.load_items()
	fight_items = _load_fight_items()
	if roles.is_empty():
		_fail("rpg/characters.json is missing or empty")
	if skills.is_empty():
		_fail("rpg/skills.json is missing or empty")
	if items.is_empty():
		_fail("rpg/items.json is missing or empty")
	if fight_items.is_empty():
		_fail("fight/items.json is missing or empty")
	if failures.is_empty():
		_test_new_character_and_empty_bag()
		_test_empty_save_is_plain()
		_test_full_bag()
		_test_fight_line_matches_odds_for_three_item_sets()
		_test_item_lines_come_from_item_data()
		await _test_open_close_and_pause()
		await _test_key_button_and_rebind()
		await _test_client_host_wiring()
		await _test_town_host_wiring()
		_test_host_sources()
	_finish()


func _finish() -> void:
	paused = false
	if failures.is_empty():
		print("CHARACTER SHEET OK")
		quit(0)
		return
	for failure: String in failures:
		printerr("CHARACTER SHEET FAIL: " + failure)
	quit(1)


func _fail(line: String) -> void:
	failures.append(line)


func _load_fight_items() -> Dictionary:
	return _json_items("res://fight/items.json")


func _json_items(path: String) -> Dictionary:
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


func _new_panel():
	var panel = PanelScene.instantiate()
	root.add_child(panel)
	return panel


func _new_party() -> Dictionary:
	return Rules.new_party(["vanguard"], roles, {})


func _test_new_character_and_empty_bag() -> void:
	var panel = _new_panel()
	var party := _new_party()
	panel.show_party(party, "vanguard", skills, [])
	if panel.stat_line() != "Stats: might 3, wits 2, nerve 3.":
		_fail("the new character stats line is wrong: " + panel.stat_line())
	if panel.experience_line() != "Experience: 0 to spend, 0 in total.":
		_fail("the new character experience line is wrong: " + panel.experience_line())
	if panel.skill_lines().size() != skills.size():
		_fail(
			"the new character shows "
			+ str(panel.skill_lines().size())
			+ " skills, not "
			+ str(skills.size())
		)
	for id: String in skills:
		var want: String = Skills.line({}, skills, id)
		if not panel.skill_lines().has(want):
			_fail("the new character is missing the skill line for " + id + ": " + want)
	if panel.item_lines() != ["PLACEHOLDER: No items carried."]:
		_fail("an empty bag does not show the plain no-items line: " + str(panel.item_lines()))
	var want_fight := _expected_fight_line([])
	if panel.fight_effect_line() != want_fight:
		_fail(
			"the empty bag fight line is wrong: "
			+ panel.fight_effect_line()
			+ " expected "
			+ want_fight
		)
	if not panel.notice_text().begins_with("PLACEHOLDER:"):
		_fail("the panel does not plainly say names and numbers are placeholders: " + panel.notice_text())
	if not panel.notice_text().contains("placeholder"):
		_fail("the panel notice does not use the word placeholder: " + panel.notice_text())
	var text: String = panel.text_now()
	for needle: String in [
		"Character sheet",
		"Stats: might 3, wits 2, nerve 3.",
		"Experience: 0 to spend, 0 in total.",
		"PLACEHOLDER: Run: level 1 (4 uses to next level)",
		"PLACEHOLDER: No items carried.",
		"PLACEHOLDER: Fight carry",
	]:
		if not text.contains(needle):
			_fail("the new character panel text is missing: " + needle)
	if text.strip_edges().is_empty():
		_fail("the new character panel is blank")
	if panel.line_labels().is_empty():
		_fail("the new character panel drew no content labels")
	if not panel.line_labels().has("PLACEHOLDER: No items carried."):
		_fail("the drawn labels do not show the empty bag line")
	panel.queue_free()


func _test_empty_save_is_plain() -> void:
	var panel = _new_panel()
	panel.show_save({}, skills)
	if panel.stat_line() != "PLACEHOLDER: Stats are not set yet for this new character.":
		_fail("an empty save does not show the plain no-stats line: " + panel.stat_line())
	if panel.experience_line() != "Experience: 0 to spend, 0 in total.":
		_fail("an empty save experience line is wrong: " + panel.experience_line())
	if panel.skill_lines().size() != skills.size():
		_fail("an empty save did not show every skill")
	if panel.item_lines() != ["PLACEHOLDER: No items carried."]:
		_fail("an empty save does not show the no-items line")
	if panel.text_now().strip_edges().is_empty():
		_fail("an empty save gives a blank character sheet")
	panel.queue_free()


func _test_full_bag() -> void:
	var panel = _new_panel()
	var party := _new_party()
	var bag: Array = []
	for _i in 7:
		bag.append("item-might")
	for _i in 7:
		bag.append("item-wits")
	for _i in 6:
		bag.append("item-rest")
	if bag.size() != WorldGround.MAX_HELD_ITEMS:
		_fail("the full bag test does not fill the held item limit")
	panel.show_party(party, "vanguard", skills, bag)
	if panel.item_lines().size() != 3:
		_fail(
			"a full bag with three item kinds shows "
			+ str(panel.item_lines().size())
			+ " lines, not 3"
		)
	var joined := "\n".join(PackedStringArray(panel.item_lines()))
	for needle: String in [" x7 - ", " x6 - ", String(items["item-might"].get("name", "")), String(items["item-wits"].get("name", "")), String(items["item-rest"].get("name", ""))]:
		if not joined.contains(needle):
			_fail("a full bag item line is missing: " + needle)
	if joined.contains("No items carried"):
		_fail("a full bag wrongly says no items are carried")
	var want_fight := _expected_fight_line(["item-might", "item-wits", "item-rest"])
	if panel.fight_effect_line() != want_fight:
		_fail("the full bag fight line is wrong: " + panel.fight_effect_line() + " expected " + want_fight)
	if panel.text_now().strip_edges().is_empty():
		_fail("a full bag gives a blank character sheet")
	panel.queue_free()


func _test_fight_line_matches_odds_for_three_item_sets() -> void:
	var cases := [
		{"label": "none", "items": []},
		{"label": "one common", "items": [COMMON_ITEM]},
		{"label": "one rare", "items": [RARE_ITEM]},
	]
	var panel = _new_panel()
	var party := _new_party()
	for entry: Dictionary in cases:
		var carried: Array = (entry.get("items", []) as Array).duplicate()
		var label := String(entry.get("label", ""))
		panel.show_party(party, "vanguard", skills, carried)
		var want := _expected_fight_line(carried)
		if panel.fight_effect_line() != want:
			_fail(
				"the panel line differs from the odds code for "
				+ label
				+ ": "
				+ panel.fight_effect_line()
				+ " expected "
				+ want
			)
		var pct: Dictionary = _odds_with_items(carried)
		var base: Dictionary = _odds_with_items([])
		if not panel.fight_effect_line().contains("land %d%%, block %d%%" % [int(pct.get("land", -1)), int(pct.get("block", -1))]):
			_fail("the panel line does not show the odds code land and block for " + label)
		var land_delta := int(pct.get("land", 0)) - int(base.get("land", 0))
		var block_delta := int(pct.get("block", 0)) - int(base.get("block", 0))
		if not panel.fight_effect_line().contains("change land %s%%, block %s%%" % [_signed(land_delta), _signed(block_delta)]):
			_fail("the panel line does not show the odds code change for " + label)
	panel.queue_free()


func _test_item_lines_come_from_item_data() -> void:
	var panel = _new_panel()
	var party := _new_party()
	for item_id: String in [COMMON_ITEM, RARE_ITEM, "item-rest"]:
		panel.show_party(party, "vanguard", skills, [item_id])
		var lines: Array = panel.item_lines()
		if lines.size() != 1:
			_fail("one carried " + item_id + " does not show one item line: " + str(lines))
			continue
		var line := String(lines[0])
		var item_name := String(items.get(item_id, {}).get("name", item_id))
		var fight_def: Dictionary = fight_items.get(item_id, {})
		for needle: String in [
			item_name,
			" x1 - ",
			String(fight_def.get("label", "")),
			String(fight_def.get("effect", "")),
		]:
			if needle.is_empty():
				continue
			if not line.contains(needle):
				_fail("the item line for " + item_id + " is missing item data: " + needle + " in " + line)
		if not line.begins_with("PLACEHOLDER:"):
			_fail("the item line for " + item_id + " does not plainly mark placeholders: " + line)
	panel.queue_free()


func _test_open_close_and_pause() -> void:
	var panel = _new_panel()
	panel.show_party(_new_party(), "vanguard", skills, [])
	panel.open()
	if not panel.is_open():
		_fail("the character sheet panel did not open")
	if not paused:
		_fail("the character sheet panel did not stop the world while open")
	panel.close()
	if panel.is_open():
		_fail("the character sheet panel did not close")
	if paused:
		_fail("closing the character sheet panel did not start the world again")
	panel.open()
	panel.toggle()
	if panel.is_open():
		_fail("the character sheet toggle did not close an open panel")
	panel.queue_free()
	paused = false


func _test_key_button_and_rebind() -> void:
	var controls_path := "user://character_sheet_controls.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(controls_path))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(controls_path + ".bak"))
	var controls = ControlsScript.new(controls_path)
	var key_v := InputEventKey.new()
	key_v.keycode = KEY_V
	key_v.pressed = true
	if controls.action_for_event(key_v, ["town"]) != "character_sheet":
		_fail("the default town key V does not open the character sheet")
	var pad_up := InputEventJoypadMotion.new()
	pad_up.axis = JOY_AXIS_RIGHT_Y
	pad_up.axis_value = -1.0
	if controls.action_for_event(pad_up, ["town"]) != "character_sheet":
		_fail("the default controller right stick up does not open the character sheet")
	var host := FakeHost.new()
	host.controls = controls
	host.skills = skills
	host.view = {
		"role": "vanguard",
		"party": _new_party(),
		"inventory": [RARE_ITEM],
	}
	root.add_child(host)
	var panel = PanelScene.instantiate()
	host.add_child(panel)
	await process_frame
	panel._input(key_v)
	if not panel.is_open():
		_fail("the character sheet panel did not open from its key")
	if not paused:
		_fail("the open character sheet did not stop the world")
	if not panel.text_now().contains(" x1 - "):
		_fail("the opened character sheet did not read the client inventory: " + panel.text_now())
	if not panel.fight_effect_line().contains("1 carried item"):
		_fail("the opened character sheet did not show one carried item: " + panel.fight_effect_line())
	panel._input(key_v)
	if panel.is_open():
		_fail("the character sheet key did not close the panel")
	if paused:
		_fail("closing the character sheet from its key did not start the world again")
	panel.open()
	panel._input(pad_up)
	if panel.is_open():
		_fail("the character sheet controller button did not close the panel")
	var rebound := {"kind": "key", "code": KEY_L}
	if not controls.set_binding("character_sheet", ControlsScript.DEVICE_KEYBOARD, rebound):
		_fail("the character sheet key could not be rebound: " + controls.last_error)
	var key_l := InputEventKey.new()
	key_l.keycode = KEY_L
	key_l.pressed = true
	if controls.action_for_event(key_l, ["town"]) != "character_sheet":
		_fail("the rebound key L does not open the character sheet")
	panel._input(key_v)
	if panel.is_open():
		_fail("the old key still opened the character sheet after a rebind")
	panel._input(key_l)
	if not panel.is_open():
		_fail("the rebound key L did not open the character sheet")
	panel._input(key_l)
	if panel.is_open():
		_fail("the rebound key L did not close the character sheet")
	var pad_rebound := {"kind": "joy_button", "button": JOY_BUTTON_GUIDE}
	if not controls.set_binding("character_sheet", ControlsScript.DEVICE_CONTROLLER, pad_rebound):
		_fail("the character sheet controller button could not be rebound: " + controls.last_error)
	var pad_new := InputEventJoypadButton.new()
	pad_new.button_index = JOY_BUTTON_GUIDE
	pad_new.pressed = true
	if controls.action_for_event(pad_new, ["town"]) != "character_sheet":
		_fail("the rebound controller button does not open the character sheet")
	if controls.action_for_event(pad_up, ["town"]) == "character_sheet":
		_fail("the old controller button still opens the character sheet after a rebind")
	panel._input(pad_new)
	if not panel.is_open():
		_fail("the rebound controller button did not open the character sheet")
	panel._input(pad_new)
	if panel.is_open():
		_fail("the rebound controller button did not close the character sheet")
	host.queue_free()
	await process_frame
	paused = false
	DirAccess.remove_absolute(ProjectSettings.globalize_path(controls_path))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(controls_path + ".bak"))


func _test_client_host_wiring() -> void:
	var controls_path := "user://character_sheet_client_controls.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(controls_path))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(controls_path + ".bak"))
	var controls = ControlsScript.new(controls_path)
	var host := FakeHost.new()
	host.controls = controls
	host.skills = skills
	var party := _new_party()
	party["experience"] = 3
	party["total_experience"] = 9
	host.view = {
		"role": "vanguard",
		"party": party,
		"inventory": [COMMON_ITEM, COMMON_ITEM],
	}
	root.add_child(host)
	var panel = PanelScene.instantiate()
	host.add_child(panel)
	await process_frame
	var key_v := InputEventKey.new()
	key_v.keycode = KEY_V
	key_v.pressed = true
	panel._input(key_v)
	if not panel.is_open():
		_fail("the panel did not open from the client host key")
	if not panel.experience_line().contains("3 to spend, 9 in total"):
		_fail("the client host panel did not read the server experience: " + panel.experience_line())
	if panel.item_lines().size() != 1 or not String(panel.item_lines()[0]).contains(" x2 - "):
		_fail("the client host panel did not count two carried items: " + str(panel.item_lines()))
	if not panel.fight_effect_line().contains("1 carried item"):
		_fail("two copies of one item should count once in the fight carry line: " + panel.fight_effect_line())
	panel._input(key_v)
	if panel.is_open():
		_fail("the client host panel did not close from its key")
	host.queue_free()
	await process_frame
	paused = false
	DirAccess.remove_absolute(ProjectSettings.globalize_path(controls_path))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(controls_path + ".bak"))


func _test_town_host_wiring() -> void:
	var controls_path := "user://character_sheet_town_controls.json"
	var settings_path := "user://character_sheet_town_settings.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(controls_path))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(controls_path + ".bak"))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(settings_path))
	var town = TownScene.instantiate()
	town.controls_path = controls_path
	town.settings_path = settings_path
	root.add_child(town)
	await process_frame
	var key_v := InputEventKey.new()
	key_v.keycode = KEY_V
	key_v.pressed = true
	town._unhandled_input(key_v)
	await process_frame
	if not town.character_sheet_open():
		_fail("the town did not open the character sheet from its key")
	var town_panel = town.get_node_or_null("CharacterSheet")
	if town_panel == null:
		_fail("the town scene has no CharacterSheet")
	else:
		if not town_panel.text_now().contains("PLACEHOLDER: Run: level 1"):
			_fail("the town character sheet did not show the new-character lines")
		var pad_up := InputEventJoypadMotion.new()
		pad_up.axis = JOY_AXIS_RIGHT_Y
		pad_up.axis_value = -1.0
		town_panel._input(pad_up)
		if town.character_sheet_open():
			_fail("the town character sheet did not close from its controller button")
	town.queue_free()
	await process_frame
	paused = false
	DirAccess.remove_absolute(ProjectSettings.globalize_path(controls_path))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(controls_path + ".bak"))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(settings_path))


func _test_host_sources() -> void:
	var panel_source := FileAccess.get_file_as_string("res://rpg/character_sheet_panel.gd")
	for needle: String in ["_sync_client_view", "town_visible", "show_view", "baseline_preview"]:
		if panel_source.find(needle) < 0:
			_fail("rpg/character_sheet_panel.gd is missing the host or odds wiring: " + needle)
	var town_source := FileAccess.get_file_as_string("res://world/town.gd")
	for needle: String in ["character_sheet", "CharacterSheet", "show_party"]:
		if town_source.find(needle) < 0:
			_fail("world/town.gd is missing the character sheet wiring: " + needle)
	if FileAccess.get_file_as_string("res://server/client.tscn").find("CharacterSheet") < 0:
		_fail("server/client.tscn has no CharacterSheet node")
	if FileAccess.get_file_as_string("res://world/town.tscn").find("CharacterSheet") < 0:
		_fail("world/town.tscn has no CharacterSheet node")
	var controls_source := FileAccess.get_file_as_string("res://controls/controls.gd")
	if controls_source.find("\"character_sheet\"") < 0:
		_fail("controls.gd has no character_sheet action")
	var controls_doc := FileAccess.get_file_as_string(
		ProjectSettings.globalize_path("res://").path_join("../docs/CONTROLS.md").simplify_path()
	)
	if controls_doc.find("Character sheet") < 0:
		_fail("docs/CONTROLS.md does not list the Character sheet action")


func _odds_with_items(item_ids: Array) -> Dictionary:
	var moves_doc := _json_doc("res://fight/moves.json")
	var rules: Dictionary = moves_doc.get("rules", {}) if typeof(moves_doc.get("rules", null)) == TYPE_DICTIONARY else {}
	var defs_by_id := {}
	var first_press: Dictionary = {}
	var raw_moves: Variant = moves_doc.get("moves", [])
	if typeof(raw_moves) == TYPE_ARRAY:
		for raw: Variant in raw_moves:
			if typeof(raw) != TYPE_DICTIONARY:
				continue
			var entry: Dictionary = raw
			var mid := String(entry.get("id", ""))
			if not mid.is_empty():
				defs_by_id[mid] = entry
			if String(entry.get("kind", "")) == "press" and first_press.is_empty():
				first_press = entry
	if first_press.is_empty():
		return {}
	var attacker := _baseline_attacker()
	attacker["items"] = item_ids.duplicate()
	var opponent := _baseline_opponent()
	var defs: Dictionary = {}
	for def_id: Variant in defs_by_id:
		defs[String(def_id)] = defs_by_id[def_id]
	var state := {
		"band": "close",
		"distance": 0,
		"env": {"hit": 0, "block": 0, "parry": 0},
		"env_tags": [],
		"progress_striking": 0,
		"progress_guarding": 0,
		"reading_bonus": 0,
		"creature_mode": false,
		"clock": 0,
		"rules": rules,
		"table_defs": defs,
		"own_ring": "press",
		"posture": "press",
	}
	return Odds.preview(OddsReader.table_move_info(first_press), attacker, opponent, state)


func _expected_fight_line(item_ids: Array) -> String:
	var with_items: Dictionary = _odds_with_items(item_ids)
	var none: Dictionary = _odds_with_items([])
	if with_items.is_empty() or none.is_empty():
		return ""
	var land := int(with_items.get("land", 0))
	var block := int(with_items.get("block", 0))
	var base_land := int(none.get("land", 0))
	var base_block := int(none.get("block", 0))
	var noun := "item" if item_ids.size() == 1 else "items"
	return (
		"PLACEHOLDER: Fight carry (baseline press vs press, %d carried %s): land %d%%, block %d%%; change land %s%%, block %s%%."
		% [
			item_ids.size(),
			noun,
			land,
			block,
			_signed(land - base_land),
			_signed(block - base_block),
		]
	)


func _signed(value: int) -> String:
	if value > 0:
		return "+" + str(value)
	return str(value)


func _json_doc(path: String) -> Dictionary:
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		return {}
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	return parsed


func _baseline_attacker() -> Dictionary:
	return {
		"id": "you",
		"stamina": 5,
		"items": [],
		"used_items": [],
		"stance": "normal",
		"guard_defence": 0,
		"read_edge": 0,
		"read_against": "",
		"last_move": {},
		"phase": "idle",
		"phase_start": 0,
		"phase_end": 0,
		"move": {},
		"ring_choice": "",
		"ring_late": false,
		"ring_chosen_clock": -1,
		"move_started": -1,
	}


func _baseline_opponent() -> Dictionary:
	return {
		"id": "opponent",
		"stamina": 5,
		"items": [],
		"used_items": [],
		"stance": "normal",
		"guard_defence": 0,
		"read_edge": 0,
		"read_against": "",
		"last_move": {},
		"phase": "windup",
		"phase_start": 0,
		"phase_end": 1,
		"move": {},
		"ring_choice": "",
		"ring_late": false,
		"ring_chosen_clock": -1,
		"move_started": -1,
	}
