extends SceneTree
## Headless check of the skills: use, levels, the roll bonus, the penalty, the
## save, a tag with no skill, and the reflection.
##
##   godot --headless --path game --script res://tests/skill_check.gd
##
## Prints "SKILLS OK" and exits 0, or lists the failures and exits 1.

const Skills := preload("res://rpg/skills.gd")
const Method := preload("res://rpg/method.gd")
const Rules := preload("res://rpg/rules.gd")
const Loader := preload("res://chapters/chapter_loader.gd")
const RunnerScene := preload("res://chapters/chapter_runner.tscn")
const ReflectionScene := preload("res://rpg/reflection.tscn")
const SheetScene := preload("res://rpg/sheet.tscn")
const WorldRules := preload("res://server/world_rules.gd")
const Fight := preload("res://fight/fight.gd")
const Odds := preload("res://fight/odds.gd")
const OddsReader := preload("res://tables/odds_reader.gd")

var skills: Dictionary = {}
var failures: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	skills = Skills.load_skills()
	_test_a_use_raises_the_count()
	_test_thresholds_open_the_right_level()
	_test_pure_rules_and_cap()
	_test_save_load_keeps_uses_and_bonus()
	_test_level_up_line_prints_once_per_level()
	_test_odds_skill_bonus_clamped_and_shown_equals_rolled()
	_test_a_level_never_falls()
	_test_the_level_bonus_lands_on_the_roll()
	_test_a_check_above_the_level_is_offered_at_the_penalty()
	_test_a_missing_skill_in_an_old_save_loads_at_level_one()
	_test_an_unknown_tag_does_nothing_and_is_reported()
	_test_the_reflection_names_a_risen_skill()
	if failures.is_empty():
		print("SKILLS OK")
		quit(0)
		return
	for failure: String in failures:
		printerr("SKILLS FAIL: " + failure)
	quit(1)


func _fail(line: String) -> void:
	failures.append(line)


func _test_a_use_raises_the_count() -> void:
	var character := Method.new_character()
	var risen := Skills.use(character, skills, "strike")
	if Skills.uses_of(character, "fight hand to hand") != 1:
		_fail("one use on strike did not raise fight hand to hand")
	if Skills.uses_of(character, "shoot") != 1:
		_fail("one use on strike did not raise shoot")
	if Skills.uses_of(character, "run") != 0:
		_fail("one use on strike raised a skill on another tag")
	if not risen.is_empty():
		_fail("one use opened a level")
	for i in 3:
		Skills.use(character, skills, "strike")
	var party := Rules.new_party(["vanguard"], Rules.load_roles(), {})
	party["characters"] = {"vanguard": character}
	var sheet: Control = SheetScene.instantiate()
	root.add_child(sheet)
	sheet.show_party(party, Rules.load_roles(), {}, {}, "vanguard", skills)
	var text: String = sheet.text_now()
	if not text.contains("SKILLS"):
		_fail("the sheet has no skills list")
	if not text.contains("PLACEHOLDER: Fight Hand to Hand: level 2"):
		_fail("the sheet does not show the skill level: " + text)
	if not text.contains("uses to next level"):
		_fail("the skill panel does not show uses to the next level: " + text)
	sheet.queue_free()


func _test_thresholds_open_the_right_level() -> void:
	var cases := [
		[0, 1],
		[3, 1],
		[4, 2],
		[9, 2],
		[10, 3],
		[19, 3],
		[20, 4],
		[34, 4],
		[35, 5],
		[59, 5],
		[60, 5]
	]
	for pair: Array in cases:
		var level := Skills.level_for(int(pair[0]))
		if level != int(pair[1]):
			_fail("uses " + str(pair[0]) + " gave level " + str(level) + ", not " + str(pair[1]))
	var character := Method.new_character()
	character["skills"] = {"run": {"uses": 4, "level": 1}}
	if Skills.level_of(character, "run", skills) != 2:
		_fail("four uses did not open level 2")
	if Skills.to_next(character, "run", skills) != 6:
		_fail("the uses to the next level are wrong")


func _test_pure_rules_and_cap() -> void:
	var rules := Skills.load_rules()
	if rules.is_empty():
		_fail("game/rpg/skill_rules.json is missing or invalid")
		return
	for key: String in ["uses_per_level", "bonus_per_level", "level_cap", "growth_curve"]:
		if not rules.has(key):
			_fail("skill_rules.json has no " + key)
	var cases := [
		[-1, 1, 0],
		[0, 1, 0],
		[3, 1, 0],
		[4, 2, 1],
		[9, 2, 1],
		[10, 3, 2],
		[19, 3, 2],
		[20, 4, 3],
		[34, 4, 3],
		[35, 5, 4],
		[59, 5, 4],
		[60, 5, 4],
		[1000, 5, 4],
	]
	for pair: Array in cases:
		var got: Dictionary = Skills.level_and_bonus(int(pair[0]))
		if int(got.get("level", 0)) != int(pair[1]) or int(got.get("bonus", -1)) != int(pair[2]):
			_fail(
				"uses "
				+ str(pair[0])
				+ " gave level/bonus "
				+ str(got.get("level", 0))
				+ "/"
				+ str(got.get("bonus", -1))
				+ ", not "
				+ str(pair[1])
				+ "/"
				+ str(pair[2])
			)
		if int(got.get("cap", 0)) != 5:
			_fail("the skill cap is not 5: " + str(got))
	var again: Dictionary = Skills.level_and_bonus(10)
	if JSON.stringify(again) != JSON.stringify(Skills.level_and_bonus(10)):
		_fail("the pure skill function changed between two calls")
	var custom := {
		"level_min": 1,
		"level_cap": 3,
		"uses_per_level": 2,
		"growth_curve": [0, 1],
		"bonus_per_level": 2,
	}
	var low: Dictionary = Skills.level_and_bonus(0, custom)
	var mid: Dictionary = Skills.level_and_bonus(2, custom)
	var top: Dictionary = Skills.level_and_bonus(99, custom)
	if (
		int(low.get("level", 0)) != 1
		or int(low.get("bonus", -1)) != 0
		or int(mid.get("level", 0)) != 2
		or int(mid.get("bonus", -1)) != 2
		or int(top.get("level", 0)) != 3
		or int(top.get("bonus", -1)) != 4
	):
		_fail("the pure skill function did not read the passed rules: " + str([low, mid, top]))


func _test_save_load_keeps_uses_and_bonus() -> void:
	var path := "user://skill_rules_save.json"
	var party := Rules.new_party(["vanguard"], Rules.load_roles(), {})
	party["save_path"] = path
	var character := Method.character(party, "vanguard")
	for i in 10:
		Skills.use(character, skills, "strike")
	var before_uses := Skills.uses_of(character, "fight hand to hand")
	var before_level := Skills.level_of(character, "fight hand to hand", skills)
	var before_bonus := Skills.bonus(character, "fight hand to hand", skills)
	if before_uses != 10 or before_level != 3 or before_bonus != 2:
		_fail(
			"ten uses did not give level 3 and bonus 2: "
			+ str([before_uses, before_level, before_bonus])
		)
	if not Rules.write_save(party):
		_fail("the skill save could not be written")
		return
	var loaded_party := Rules.new_party(["vanguard"], Rules.load_roles(), Rules.read_save(path))
	var loaded := Method.character(loaded_party, "vanguard")
	if Skills.uses_of(loaded, "fight hand to hand") != before_uses:
		_fail("loaded save lost the skill uses")
	if Skills.level_of(loaded, "fight hand to hand", skills) != before_level:
		_fail("loaded save lost the skill level")
	if Skills.bonus(loaded, "fight hand to hand", skills) != before_bonus:
		_fail("loaded save gave a different skill bonus")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _test_level_up_line_prints_once_per_level() -> void:
	var party := Rules.new_party(["vanguard"], Rules.load_roles(), {})
	var character := Method.character(party, "vanguard")
	var expected_lines: Array = []
	var printed: Dictionary = {}
	for use_index: int in range(1, 41):
		var before_log := (party.get("log", []) as Array).size()
		WorldRules.note_tag(party, character, "tend", 1, {}, {}, skills)
		var log: Array = party.get("log", [])
		var added: Array = log.slice(before_log) if log.size() > before_log else []
		var level_added: Array = []
		for raw_line: Variant in added:
			if String(raw_line).contains("PLACEHOLDER: First Aid: level"):
				level_added.append(String(raw_line))
		var want_level := Skills.level_of(character, "first aid", skills)
		var rose := use_index in [4, 10, 20, 35]
		if rose:
			var line := Skills.level_up_line(character, skills, "first aid")
			expected_lines.append(line)
			if level_added.size() != 1 or String(level_added[0]) != line:
				_fail("a level up did not print one clear line at use " + str(use_index) + ": " + str(level_added))
			printed[line] = int(printed.get(line, 0)) + 1
		elif not level_added.is_empty():
			_fail("a level up line printed without a level rise at use " + str(use_index) + ": " + str(level_added))
		if want_level > 5:
			_fail("a skill passed the cap: " + str(want_level))
	if expected_lines.size() != 4:
		_fail("four level rises did not print four lines: " + str(expected_lines))
	for line: Variant in expected_lines:
		if int(printed.get(String(line), 0)) != 1:
			_fail("a level up line printed more than once: " + String(line))
		if not String(line).contains(": level ") or not (
			String(line).contains("next at ") or String(line).contains("(top level)")
		):
			_fail("the level up line is not plain words with the next uses: " + String(line))
	if not expected_lines.has("PLACEHOLDER: First Aid: level 2 (next at 10 uses)"):
		_fail("the level 2 level up line is wrong: " + str(expected_lines))
	if not expected_lines.has("PLACEHOLDER: First Aid: level 5 (top level)"):
		_fail("the cap level up line is wrong: " + str(expected_lines))
	if Skills.level_of(character, "first aid", skills) != 5:
		_fail("the cap did not hold after forty uses")


func _odds_fight() -> Fight:
	var party := Rules.new_party(["vanguard"], Rules.load_roles(), {})
	var f := Fight.new()
	f.start_npc(7, "you", "vanguard", party, Rules.load_roles(), skills)
	f.auto_npc = false
	f.env = {
		"ground": {"base": "road", "condition": "dry"},
		"light": "day",
		"cover": [],
		"weather": "clear",
		"space": "open_road",
		"crowd": "quiet",
	}
	f.set_distance(0)
	f.choose_ring("left", "press")
	f.choose_ring("right", "press")
	return f


func _test_odds_skill_bonus_clamped_and_shown_equals_rolled() -> void:
	var doc: Dictionary = OddsReader._moves_doc()
	if doc.is_empty():
		_fail("moves.json did not parse for the skill bonus odds test")
		return
	var rules: Dictionary = doc.get("rules", {})
	var defs := {}
	var first := {}
	for raw: Variant in doc.get("moves", []):
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = raw
		defs[String(entry.get("id", ""))] = entry
		var kind := String(entry.get("kind", ""))
		if not kind.is_empty() and not first.has(kind):
			first[kind] = entry
	var def: Dictionary = first.get("press", {})
	var state: Dictionary = OddsReader._baseline_state(rules, defs, "press", "press")
	var base_info: Dictionary = OddsReader.table_move_info(def)
	var before: Dictionary = Odds.preview(
		base_info, OddsReader._baseline_attacker(), OddsReader._baseline_opponent(), state
	)
	var raised_info: Dictionary = base_info.duplicate(true)
	raised_info["skill_bonus"] = 1
	var raised: Dictionary = Odds.preview(
		raised_info, OddsReader._baseline_attacker(), OddsReader._baseline_opponent(), state
	)
	if (
		int(raised.get("land", 0)) <= int(before.get("land", 0))
		or int(raised.get("block", 0)) <= int(before.get("block", 0))
		or int(raised.get("parry", 0)) <= int(before.get("parry", 0))
	):
		_fail("a skill bonus did not move the odds percent: " + str(before) + " vs " + str(raised))
	for bonus: int in [0, 1, 2, 4, 1000]:
		for env_value: int in [-1000, 0, 1000]:
			var state_one: Dictionary = state.duplicate(true)
			state_one["env"] = {"hit": env_value, "block": env_value, "parry": env_value}
			var info: Dictionary = base_info.duplicate(true)
			info["skill_bonus"] = bonus
			var pct: Dictionary = Odds.preview(
				info,
				OddsReader._baseline_attacker(),
				OddsReader._baseline_opponent(),
				state_one
			)
			for key: String in ["land", "block", "parry"]:
				var value := int(pct.get(key, -1))
				if value < 0 or value > 100:
					_fail(
						"skill bonus "
						+ str(bonus)
						+ " pushed "
						+ key
						+ " outside 0..100: "
						+ str(pct)
					)
	var low := _odds_fight()
	var high := _odds_fight()
	low.fighters["left"]["skills"]["fight hand to hand"] = 1
	high.fighters["left"]["skills"]["fight hand to hand"] = 4
	var low_pct: Dictionary = low.percent_for_action("left", "table:m1")
	var high_pct: Dictionary = high.percent_for_action("left", "table:m1")
	if (
		int(high_pct.get("hit", 0)) <= int(low_pct.get("hit", 0))
		and int(high_pct.get("block", 0)) <= int(low_pct.get("block", 0))
		and int(high_pct.get("parry", 0)) <= int(low_pct.get("parry", 0))
	):
		_fail("a higher skill level did not raise the shown fight percent: " + str(low_pct) + " vs " + str(high_pct))
	var action_id := "table:m1"
	var started: Dictionary = high.begin_move("left", action_id)
	if not bool(started.get("ok", false)):
		_fail("the bonus odds move did not start: " + str(started))
		return
	var shown := {}
	var guard := 0
	while not high.finished and guard < 20:
		guard += 1
		high.advance(1)
		var moment: Dictionary = high.state_for("you").get("moment", {})
		if String(moment.get("attacker", "")) == "left" and bool(moment.get("locked", false)):
			shown = moment.duplicate(true)
			break
	if shown.is_empty():
		_fail("no locked moment for the bonus odds move")
		return
	var before_log := high.log.size()
	var used := {}
	guard = 0
	while guard < 20 and used.is_empty() and not high.finished:
		guard += 1
		high.advance(1)
		for i in range(before_log, high.log.size()):
			var line := String(high.log[i])
			if line.contains(": vanguard: ") and line.contains("Chance: hit "):
				var at := line.find("Chance: hit ")
				var bits := line.substr(at).split("%")
				if bits.size() >= 3:
					used = {
						"hit": int(String(bits[0]).trim_prefix("Chance: hit ")),
						"block": int(String(bits[1]).trim_prefix(", block ")),
					}
	if used.is_empty():
		_fail("no rolled percent line for the bonus odds move")
		return
	if int(shown.get("hit", -1)) != int(used.get("hit", -2)) or int(shown.get("block", -1)) != int(used.get("block", -2)):
		_fail("the shown and rolled percent differ after a skill bonus: " + str(shown) + " vs " + str(used))


func _test_a_level_never_falls() -> void:
	var character := Method.new_character()
	character["skills"] = {"run": {"uses": 20, "level": 4}}
	if Skills.level_of(character, "run", skills) != 4:
		_fail("twenty uses did not hold level 4")
	character["skills"]["run"] = {"uses": 20, "level": 5}
	if Skills.level_of(character, "run", skills) != 5:
		_fail("a saved level 5 fell back")
	Method.decay(character)
	if Skills.level_of(character, "run", skills) != 5:
		_fail("the chapter-end decay lowered a skill level")
	character["skills"]["run"] = {"uses": 21, "level": 5}
	Skills.use(character, skills, "sneak")
	if Skills.level_of(character, "run", skills) != 5:
		_fail("a use lowered a skill level")


func _test_the_level_bonus_lands_on_the_roll() -> void:
	var party := Rules.new_party(["vanguard"], Rules.load_roles(), {})
	var check := {"stat": "might", "target": 9, "pass": "", "fail": ""}
	var plain := Rules.roll_check(party, "vanguard", check, 3)
	var raised := Rules.roll_check(party, "vanguard", check, 3, 2)
	if int(raised["total"]) != int(plain["total"]) + 2:
		_fail("the skill bonus did not land on the total")
	if not Rules.check_line(raised).contains("skill 2"):
		_fail("the roll line does not show the skill bonus: " + Rules.check_line(raised))


func _test_a_check_above_the_level_is_offered_at_the_penalty() -> void:
	var path := "user://skill_check_chapter.json"
	var data := {
		"id": "skill-check",
		"title": "PLACEHOLDER: skill check",
		"issue": 1,
		"text_status": "placeholder",
		"start": "beat-01",
		"beats":
		[
			{
				"id": "beat-01",
				"kind": "combat",
				"text": "PLACEHOLDER: one",
				"next": "",
				"tags": ["strike"],
				"check":
				{
					"stat": "might",
					"target": 9,
					"pass": "",
					"fail": "",
					"skill": "fight hand to hand",
					"skill_level": 2,
				},
			}
		],
	}
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()
	var runner: Control = RunnerScene.instantiate()
	runner.chapter_path = ""
	runner.save_path = "user://skill_check_save.json"
	root.add_child(runner)
	if not runner.start(path):
		_fail("the skill chapter cannot start: " + runner.error_text())
		runner.queue_free()
		return
	runner.fixed_die = 3
	var greyed := 0
	var anyway := 0
	for child: Node in runner.get_node("Margin/Rows/Main/Choices").get_children():
		var button := child as Button
		if button == null:
			continue
		if button.disabled and button.text.contains("needs level 2"):
			greyed += 1
		if button.text.begins_with("Try anyway"):
			anyway += 1
	if greyed != 1:
		_fail("the check above the level is not shown greyed with the level it needs")
	if anyway != 1:
		_fail("the check above the level has no way to try it")
	runner.roll_with("vanguard")
	var result: Dictionary = runner.check_result()
	if int(result.get("penalty", 0)) != 2:
		_fail("the try at a low level did not take the penalty of 2")
	if int(result.get("total", 0)) != 3 + 3 - 2:
		_fail("the penalty did not land on the total: " + str(result))
	if not Rules.check_line(result).contains("level too low"):
		_fail("the roll line does not say the level was too low")
	runner.queue_free()


func _test_a_missing_skill_in_an_old_save_loads_at_level_one() -> void:
	var old := {
		"talents": ["patient"],
		"weights": {"wait": 6},
		"journal": [{"act": "PLACEHOLDER: old", "became": "PLACEHOLDER: old", "kind": "trait"}],
	}
	var character := Method.new_character(old)
	if not character["skills"].is_empty():
		_fail("an old save grew skills it never had")
	for id: String in skills:
		if Skills.level_of(character, id, skills) != 1:
			_fail("an old save did not start " + id + " at level 1")
		if Skills.uses_of(character, id) != 0:
			_fail("an old save did not start " + id + " with no uses")
	if not character["talents"].has("patient"):
		_fail("an old save lost its talents")
	var saved := Method.new_character({"skills": {"run": {"uses": 10, "level": 3}}})
	if Skills.level_of(saved, "run", skills) != 3:
		_fail("a saved skill did not load at its level")


func _test_an_unknown_tag_does_nothing_and_is_reported() -> void:
	var data := {
		"id": "tag-check",
		"title": "PLACEHOLDER: tag check",
		"issue": 1,
		"text_status": "placeholder",
		"start": "beat-01",
		"beats":
		[
			{
				"id": "beat-01",
				"kind": "text",
				"text": "PLACEHOLDER: one",
				"next": "beat-02",
				"tags": ["take"],
			},
			{
				"id": "beat-02",
				"kind": "text",
				"text": "PLACEHOLDER: two",
				"next": "",
				"tags": ["take"],
			},
		],
	}
	var loader := Loader.new()
	var chapter := loader.check(data, "tag-check")
	if chapter.is_empty():
		_fail("a tag with no skill stopped the chapter: " + str(loader.errors))
	if not loader.errors.is_empty():
		_fail("a tag with no skill was reported as an error: " + str(loader.errors))
	if loader.notes.size() != 1:
		_fail("the loader did not say once that the tag has no skill: " + str(loader.notes))
	elif not String(loader.notes[0]).contains("take"):
		_fail("the note does not name the tag: " + str(loader.notes))
	var character := Method.new_character()
	if not Skills.use(character, skills, "take").is_empty():
		_fail("a tag with no skill raised a skill")
	if not character["skills"].is_empty():
		_fail("a tag with no skill wrote a skill")


func _test_the_reflection_names_a_risen_skill() -> void:
	var character := Method.new_character()
	for i in 4:
		Skills.use(character, skills, "strike")
	var journal := Method.reflection(character)
	var found := false
	for row: Dictionary in journal:
		if String(row.get("kind", "")) == "skill":
			found = true
	if not found:
		_fail("a risen skill is not in the journal")
	var reflection: Control = ReflectionScene.instantiate()
	root.add_child(reflection)
	reflection.show_journal(journal, {})
	var text: String = reflection.text_now()
	if not text.contains("SKILLS THAT ROSE"):
		_fail("the reflection has no line for the skills that rose: " + text)
	if not text.contains("PLACEHOLDER: Fight Hand to Hand"):
		_fail("the reflection does not name the risen skill: " + text)
	reflection.queue_free()
