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

var skills: Dictionary = {}
var failures: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	skills = Skills.load_skills()
	_test_a_use_raises_the_count()
	_test_thresholds_open_the_right_level()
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
