extends SceneTree
## Headless check of the skills panel: tier name and progress lines for a
## fresh player, a level 5 player, a fake save with an unknown old skill, live
## refresh on the next frame, the world pause, the rebindable key and
## controller button, and the host wiring.
##
##   godot --headless --path game --script res://tests/skill_panel_check.gd
##
## Prints "SKILL PANEL OK" and exits 0, or lists the failures and exits 1.

const Skills := preload("res://rpg/skills.gd")
const Tiers := preload("res://rpg/skill_tiers.gd")
const PanelScene := preload("res://rpg/skills_panel.tscn")
const ControlsScript := preload("res://controls/controls.gd")
const TownScene := preload("res://world/town.tscn")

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


var skills: Dictionary = {}
var tiers: Dictionary = {}
var failures: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	skills = Skills.load_skills()
	tiers = Tiers.load_config()
	if skills.is_empty():
		_fail("rpg/skills.json is missing or empty")
	else:
		_test_fresh_player()
		_test_level_five_player()
		_test_unknown_skill_in_old_save()
		await _test_live_refresh_and_pause()
		_test_key_button_and_rebind()
		await _test_town_host_wiring()
		await _test_client_host_wiring()
		_test_host_sources()
	_finish()


func _finish() -> void:
	paused = false
	if failures.is_empty():
		print("SKILL PANEL OK")
		quit(0)
		return
	for failure: String in failures:
		printerr("SKILL PANEL FAIL: " + failure)
	quit(1)


func _fail(line: String) -> void:
	failures.append(line)


func _new_panel():
	var panel = PanelScene.instantiate()
	root.add_child(panel)
	return panel


func _test_fresh_player() -> void:
	var rules_text := FileAccess.get_file_as_string("res://rpg/skill_rules.json")
	var raw_rules: Variant = JSON.parse_string(rules_text)
	if typeof(raw_rules) != TYPE_DICTIONARY:
		_fail("game/rpg/skill_rules.json is missing or invalid")
		return
	var rules: Dictionary = raw_rules
	if int(rules.get("level_min", 0)) != 1 or int(rules.get("level_cap", 0)) != 5:
		_fail("skill_rules.json no longer starts at level 1 and caps at level 5: " + str(rules))
	var panel = _new_panel()
	var fresh := {}
	panel.show_save(fresh, skills)
	# Every skill: rpg/skills.json, the three fight skills, magic and the forge.
	var expected_count: int = Skills.load_skills().size() + Tiers.skill_ids(tiers).size() - Skills.load_skills().size()
	expected_count = Tiers.skill_ids(tiers).size()
	if panel.skill_lines().size() != expected_count:
		_fail(
			"the panel shows "
			+ str(panel.skill_lines().size())
			+ " skill lines, not "
			+ str(expected_count)
		)
	if panel.line_labels().size() != expected_count:
		_fail("the panel draws " + str(panel.line_labels().size()) + " labels, not " + str(expected_count))
	if panel.line_labels() != panel.skill_lines():
		_fail("the panel labels do not match the skill lines")
	var full_uses: int = int(rules.get("uses_per_level", 0)) + int((rules.get("growth_curve", [0]) as Array)[0])
	for id: String in skills:
		var want: String = Tiers.tier_line(
			fresh, id, tiers, "level 1, %d uses to next level" % full_uses
		)
		if not panel.skill_lines().has(want):
			_fail("the fresh panel is missing the line for " + id + ": " + want)
		if not want.contains("level 1"):
			_fail("a fresh skill is not level 1: " + want)
		if not want.contains(str(full_uses) + " uses to next level"):
			_fail("a fresh skill does not show its full uses to level 2: " + want)
		if not want.contains(Tiers.tier_name(1, tiers)):
			_fail("a fresh skill does not show the first tier name: " + want)
		if not want.contains("to " + Tiers.tier_name(2, tiers)):
			_fail("a fresh skill does not show progress to the next tier: " + want)
		if want.contains("level 0") or want.contains("(-") or want.contains("()"):
			_fail("a fresh skill line has an empty or negative number: " + want)
	for line: String in panel.skill_lines():
		if line.strip_edges().is_empty():
			_fail("the panel has an empty skill line")
		if line.find(" -") >= 0 or line.find("level 0") >= 0:
			_fail("the panel shows a negative or zero number: " + line)
	var top_line := Tiers.tier_name(Tiers.MAX_TIER, tiers) + " is the top tier."
	if panel.top_level_text() != top_line:
		_fail("the panel does not name the top tier: " + panel.top_level_text())
	if not panel.text_now().contains(top_line):
		_fail("the panel text does not show the top level line")
	panel.queue_free()


func _test_level_five_player() -> void:
	var panel = _new_panel()
	var capped := {"skills": {}, "skill_tiers": {}}
	for id: String in skills:
		capped["skills"][id] = {"uses": 35, "level": 5}
		capped["skill_tiers"][id] = {"tier": 5, "progress": 0.0, "proof": []}
	panel.show_character(capped, skills)
	if panel.skill_lines().size() != Tiers.skill_ids(tiers).size():
		_fail("the level 5 panel does not show every skill")
	for id: String in skills:
		var want: String = Tiers.tier_line(capped, id, tiers, "level 5, top level")
		if not panel.skill_lines().has(want):
			_fail("the level 5 panel is missing the line for " + id + ": " + want)
		if not want.contains("level 5, top level"):
			_fail("a level 5 skill is not shown at the top level: " + want)
		if not want.contains(Tiers.tier_name(Tiers.MAX_TIER, tiers)):
			_fail("a level 5 skill does not show the mastery tier: " + want)
		if want.contains("uses to next level"):
			_fail("a level 5 skill still shows uses to the next level: " + want)
	var mixed := {"skills": {"run": {"uses": 4, "level": 2}}}
	panel.show_character(mixed, skills)
	var run_line: String = Tiers.tier_line(mixed, "run", tiers, "level 2, 6 uses to next level")
	if not run_line.begins_with("PLACEHOLDER: Run: "):
		_fail("the level 2 mix line is wrong: " + run_line)
	if not panel.skill_lines().has(run_line):
		_fail("the panel does not show the mixed level 2 line: " + run_line)
	panel.queue_free()


func _test_unknown_skill_in_old_save() -> void:
	var panel = _new_panel()
	var old_save := {
		"skills":
		{
			"run": {"uses": 4, "level": 2},
			"unknown old skill": {"uses": 99, "level": 5},
			"broken row": "not a skill row",
		}
	}
	panel.show_save(old_save, skills)
	if panel.skill_lines().size() != Tiers.skill_ids(tiers).size():
		_fail(
			"an unknown old skill changed the line count: "
			+ str(panel.skill_lines().size())
			+ " not "
			+ str(Tiers.skill_ids(tiers).size())
		)
	for line: Variant in panel.skill_lines():
		if String(line).find("unknown old skill") >= 0 or String(line).find("broken row") >= 0:
			_fail("an unknown old skill was shown in the panel: " + String(line))
	if not panel.skill_lines().has(Tiers.tier_line(old_save, "run", tiers, "level 2, 6 uses to next level")):
		_fail("the known skill was lost beside an unknown old skill: " + str(panel.skill_lines()))
	var party_save := {"characters": {"vanguard": old_save}}
	panel.show_save(party_save, skills, "vanguard")
	if panel.skill_lines().size() != Tiers.skill_ids(tiers).size():
		_fail("a full party save with an unknown skill did not keep the line count")
	if panel.skill_lines().has(Tiers.tier_line({}, "run", tiers, "level 1, 4 uses to next level")):
		_fail("the party save did not load the saved Run level")
	panel.queue_free()


func _test_live_refresh_and_pause() -> void:
	var panel = _new_panel()
	var character := {"skills": {"run": {"uses": 0, "level": 1}}}
	panel.show_character(character, skills)
	panel.open()
	if not panel.is_open():
		_fail("the skills panel did not open")
	if not paused:
		_fail("the skills panel did not stop the world while open")
	if not panel.text_now().contains(Tiers.tier_line(character, "run", tiers, "level 1, 4 uses to next level")):
		_fail("the panel did not start at level 1 with four uses: " + panel.text_now())
	character["skills"]["run"] = {"uses": 10, "level": 3}
	var updated := false
	for _i in 4:
		await process_frame
		if panel.text_now().contains(Tiers.tier_line(character, "run", tiers, "level 3, 10 uses to next level")):
			updated = true
			break
	if not updated:
		_fail("the open panel did not show the risen level on the next frame: " + panel.text_now())
	panel.close()
	if panel.is_open():
		_fail("the skills panel did not close")
	if paused:
		_fail("closing the skills panel did not start the world again")
	panel.queue_free()


func _test_key_button_and_rebind() -> void:
	var controls_path := "user://skill_panel_controls.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(controls_path))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(controls_path + ".bak"))
	var controls = ControlsScript.new(controls_path)
	var panel = _new_panel()
	panel.setup(controls)
	panel.show_save({}, skills)
	var key_k := InputEventKey.new()
	key_k.keycode = KEY_K
	key_k.pressed = true
	if controls.action_for_event(key_k, ["town"]) != "skills_panel":
		_fail("the default town key K does not open the skills panel")
	var pad_right := InputEventJoypadButton.new()
	pad_right.button_index = JOY_BUTTON_DPAD_RIGHT
	pad_right.pressed = true
	if controls.action_for_event(pad_right, ["town"]) != "skills_panel":
		_fail("the default controller D-pad right does not open the skills panel")
	panel.open()
	panel._input(key_k)
	if panel.is_open():
		_fail("the skills panel key did not close the panel")
	panel.open()
	panel._input(pad_right)
	if panel.is_open():
		_fail("the skills panel controller button did not close the panel")
	var rebound := {"kind": "key", "code": KEY_L}
	if not controls.set_binding("skills_panel", ControlsScript.DEVICE_KEYBOARD, rebound):
		_fail("the skills panel key could not be rebound: " + controls.last_error)
	var key_l := InputEventKey.new()
	key_l.keycode = KEY_L
	key_l.pressed = true
	if controls.action_for_event(key_l, ["town"]) != "skills_panel":
		_fail("the rebound key L does not open the skills panel")
	panel.open()
	panel._input(key_k)
	if not panel.is_open():
		_fail("the old hard-coded key still closed the panel after a rebind")
	panel._input(key_l)
	if panel.is_open():
		_fail("the rebound key did not close the panel")
	var pad_rebound := {"kind": "joy_button", "button": JOY_BUTTON_GUIDE}
	if not controls.set_binding("skills_panel", ControlsScript.DEVICE_CONTROLLER, pad_rebound):
		_fail("the skills panel controller button could not be rebound: " + controls.last_error)
	var pad_new := InputEventJoypadButton.new()
	pad_new.button_index = JOY_BUTTON_GUIDE
	pad_new.pressed = true
	if controls.action_for_event(pad_new, ["town"]) != "skills_panel":
		_fail("the rebound controller button does not open the skills panel")
	if controls.action_for_event(pad_right, ["town"]) == "skills_panel":
		_fail("the old controller button still opens the skills panel after a rebind")
	panel.queue_free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(controls_path))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(controls_path + ".bak"))


func _test_town_host_wiring() -> void:
	var controls_path := "user://skill_panel_town_controls.json"
	var settings_path := "user://skill_panel_town_settings.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(controls_path))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(controls_path + ".bak"))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(settings_path))
	var town = TownScene.instantiate()
	town.controls_path = controls_path
	town.settings_path = settings_path
	root.add_child(town)
	await process_frame
	var key_k := InputEventKey.new()
	key_k.keycode = KEY_K
	key_k.pressed = true
	town._unhandled_input(key_k)
	await process_frame
	if not town.skills_panel_open():
		_fail("the town did not open the skills panel from its key")
	var town_panel = town.get_node_or_null("SkillsPanel")
	if town_panel == null:
		_fail("the town scene has no SkillsPanel")
	else:
		var pad_right := InputEventJoypadButton.new()
		pad_right.button_index = JOY_BUTTON_DPAD_RIGHT
		pad_right.pressed = true
		town_panel._input(pad_right)
		if town.skills_panel_open():
			_fail("the town skills panel did not close from its controller button")
	town.queue_free()
	await process_frame
	paused = false
	DirAccess.remove_absolute(ProjectSettings.globalize_path(controls_path))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(controls_path + ".bak"))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(settings_path))


func _test_client_host_wiring() -> void:
	var controls_path := "user://skill_panel_client_controls.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(controls_path))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(controls_path + ".bak"))
	var controls = ControlsScript.new(controls_path)
	var host := FakeHost.new()
	host.controls = controls
	host.skills = skills
	host.view = {
		"role": "vanguard",
		"party": {"characters": {"vanguard": {"skills": {"run": {"uses": 4, "level": 2}}}}},
	}
	root.add_child(host)
	var panel = PanelScene.instantiate()
	host.add_child(panel)
	await process_frame
	var key_k := InputEventKey.new()
	key_k.keycode = KEY_K
	key_k.pressed = true
	panel._input(key_k)
	if not panel.is_open():
		_fail("the panel did not open from the client host key")
	if not paused:
		_fail("the client host panel did not stop the world")
	var host_run := {"skills": {"run": {"uses": 4, "level": 2}}}
	if not panel.text_now().contains(Tiers.tier_line(host_run, "run", tiers, "level 2, 6 uses to next level")):
		_fail("the client host panel did not read the client view: " + panel.text_now())
	host.view["party"]["characters"]["vanguard"]["skills"]["run"] = {"uses": 10, "level": 3}
	var updated := false
	for _i in 4:
		await process_frame
		if panel.text_now().contains(Tiers.tier_line({"skills": {"run": {"uses": 10, "level": 3}}}, "run", tiers, "level 3, 10 uses to next level")):
			updated = true
			break
	if not updated:
		_fail("the open client host panel did not show the risen level: " + panel.text_now())
	panel._input(key_k)
	if panel.is_open():
		_fail("the client host panel did not close from its key")
	host.queue_free()
	await process_frame
	paused = false
	DirAccess.remove_absolute(ProjectSettings.globalize_path(controls_path))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(controls_path + ".bak"))


func _test_host_sources() -> void:
	var panel_source := FileAccess.get_file_as_string("res://rpg/skills_panel.gd")
	for needle: String in ["_sync_client_view", "town_visible", "show_save"]:
		if panel_source.find(needle) < 0:
			_fail("rpg/skills_panel.gd is missing the client host wiring: " + needle)
	var town_source := FileAccess.get_file_as_string("res://world/town.gd")
	for needle: String in ["skills_panel", "SkillsPanel", "show_save"]:
		if town_source.find(needle) < 0:
			_fail("world/town.gd is missing the skills panel wiring: " + needle)
	if FileAccess.get_file_as_string("res://server/client.tscn").find("SkillsPanel") < 0:
		_fail("server/client.tscn has no SkillsPanel node")
	if FileAccess.get_file_as_string("res://world/town.tscn").find("SkillsPanel") < 0:
		_fail("world/town.tscn has no SkillsPanel node")
