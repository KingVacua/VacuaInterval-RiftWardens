extends SceneTree
## Headless check of the role-playing layer: checks, health, items, experience.
##
##   godot --headless --path game --script res://tests/rpg_check.gd
##
## Prints "RPG OK" and exits 0, or lists the failures and exits 1. A fixed die
## makes every roll repeatable. The save file is its own, so a real save is not
## touched.

const Rules := preload("res://rpg/rules.gd")
const ChapterLoader := preload("res://chapters/chapter_loader.gd")
const RunnerScene := preload("res://chapters/chapter_runner.tscn")
const SheetScene := preload("res://rpg/sheet.tscn")

const CHAPTER := "res://chapters/chapter_01.json"
const SAVE := "user://rpg_check_save.json"
const CHECK := {"stat": "might", "target": 9, "pass": "beat-05", "fail": "beat-04"}

var roles: Array = []
var items: Dictionary = {}
var failures: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	roles = Rules.load_roles()
	items = Rules.load_items()
	_remove_save()
	_check_the_data_loads()
	_check_a_roll_passes_and_fails()
	_check_a_failed_check_still_reaches_a_later_beat()
	_check_rest_gives_health_once()
	_check_an_item_changes_the_roll()
	_check_one_item_per_chapter()
	_check_experience_saves_and_raises_one_stat()
	_check_two_roles_roll_differently()
	_check_an_unknown_stat_is_reported()
	_check_an_unknown_beat_is_reported()
	_check_the_chapter_plays_to_the_end()
	_check_the_sheet_fits_two_roles()
	_remove_save()
	if failures.is_empty():
		print("RPG OK")
		quit(0)
		return
	for failure: String in failures:
		printerr("RPG FAIL: " + failure)
	quit(1)


func _check_the_data_loads() -> void:
	if roles.size() != 4:
		failures.append("characters.json holds " + str(roles.size()) + " roles, not 4")
	if items.size() < 3:
		failures.append("items.json holds " + str(items.size()) + " items, not 3 or more")
	for role: Dictionary in roles:
		var values: Array = []
		for stat: String in Rules.STATS:
			var value := int(role.get("stats", {}).get(stat, 0))
			values.append(value)
			if value < 2 or value > 3:
				failures.append(
					String(role["id"]) + " has " + stat + " " + str(value) + ", not 2 or 3"
				)
		values.sort()
		if values != [2, 3, 3]:
			failures.append(String(role["id"]) + " does not start at 2, 3, 3: " + str(values))


func _check_a_roll_passes_and_fails() -> void:
	var party := _party(["vanguard"])
	var passed := Rules.roll_check(party, "vanguard", CHECK, 6)
	var failed := Rules.roll_check(party, "vanguard", CHECK, 1)
	if failed.has("error") or passed.has("error"):
		failures.append("a plain roll returned an error: " + str(passed) + " " + str(failed))
		return
	if not bool(passed["pass"]):
		failures.append("might 3 plus a die of 6 is 9, which should pass against 9")
	if bool(failed["pass"]):
		failures.append("might 3 plus a die of 1 is 4, which should fail against 9")
	if int(passed["target"]) != 9:
		failures.append("the result does not carry its target")
	var line := Rules.check_line(passed)
	for part: String in ["die 6", "+ 3", "against 9", "Pass"]:
		if not line.contains(part):
			failures.append('the roll line does not show "' + part + '": ' + line)


func _check_a_failed_check_still_reaches_a_later_beat() -> void:
	var runner := _runner()
	if runner == null:
		return
	runner.fixed_die = 1
	runner.advance()
	runner.choose(0)
	if String(runner.snapshot()["beat"]) != "beat-03":
		failures.append("the first choice did not reach the combat beat")
		return
	runner.advance()
	var result: Dictionary = runner.check_result()
	if result.is_empty():
		failures.append("the check beat did not roll")
		return
	if bool(result["pass"]):
		failures.append("a die of 1 with might 3 should fail against 9")
	runner.advance()
	if String(runner.snapshot()["beat"]) != "beat-04":
		failures.append(
			"a failed check did not reach the fail beat: " + String(runner.snapshot()["beat"])
		)
		return
	runner.advance()
	if String(runner.snapshot()["beat"]) != "beat-05":
		failures.append("a failed check did not reach a later beat")
		return
	runner.advance()
	if not runner.is_finished():
		failures.append("the chapter did not end after a failed check")


func _check_rest_gives_health_once() -> void:
	var party := _party(["vanguard"])
	Rules.damage(party, "vanguard", 3)
	var first := Rules.rest(party, 3)
	var second := Rules.rest(party, 3)
	if not bool(first.get("ok", false)):
		failures.append("the first rest gave nothing back: " + str(first))
	if bool(second.get("ok", true)):
		failures.append("the second rest gave health back again")
	if Rules.health_of(party, "vanguard") != 8:
		failures.append(
			"rest left health at " + str(Rules.health_of(party, "vanguard")) + ", not 8"
		)


func _check_an_item_changes_the_roll() -> void:
	var party := _party(["vanguard"])
	Rules.give_item(party, "item-might")
	var plain := Rules.roll_check(party, "vanguard", CHECK, 5)
	var used := Rules.use_item(party, items, "item-might", "vanguard")
	if not bool(used.get("ok", false)):
		failures.append("the item was not used: " + str(used))
		return
	var boosted := Rules.roll_check(party, "vanguard", CHECK, 5)
	if bool(plain["pass"]):
		failures.append("a die of 5 with might 3 should fail against 9 without an item")
	if not bool(boosted["pass"]):
		failures.append("the item bonus did not change the result of the same roll")
	if int(boosted["bonus"]) != 2:
		failures.append("the item bonus is " + str(boosted["bonus"]) + ", not 2")
	if not String(boosted["role"]) == "vanguard":
		failures.append("the result does not name the role that rolled")


func _check_one_item_per_chapter() -> void:
	var party := _party(["vanguard"])
	Rules.give_item(party, "item-might")
	Rules.give_item(party, "item-rest")
	var first := Rules.use_item(party, items, "item-might", "vanguard")
	var second := Rules.use_item(party, items, "item-rest", "vanguard")
	var again := Rules.use_item(party, items, "item-might", "vanguard")
	if not bool(first.get("ok", false)):
		failures.append("the first item could not be used: " + str(first))
	if bool(second.get("ok", true)):
		failures.append("a second item was used in the same chapter")
	if bool(again.get("ok", true)):
		failures.append("an item that was already used was used again")
	if not str(party["log"]).contains("Used item-might"):
		failures.append("using an item does not show in the log: " + str(party["log"]))


func _check_experience_saves_and_raises_one_stat() -> void:
	_remove_save()
	var party := _party(["vanguard"])
	Rules.award(party, 3)
	var saved := Rules.read_save(SAVE)
	if int(saved.get("experience", 0)) != 3:
		failures.append("the save holds " + str(saved.get("experience", 0)) + " points, not 3")
	var answer := Rules.raise_stat(party, "vanguard", "might")
	if not bool(answer.get("ok", false)):
		failures.append("three points did not raise one stat: " + str(answer))
	if Rules.stat_of(party, "vanguard", "might") != 4:
		failures.append(
			"might is " + str(Rules.stat_of(party, "vanguard", "might")) + " after the raise, not 4"
		)
	if int(party["experience"]) != 0:
		failures.append("the raise did not spend the three points")
	var next := Rules.new_party(["vanguard"], roles, Rules.read_save(SAVE))
	if Rules.stat_of(next, "vanguard", "might") != 4:
		failures.append("the raised stat did not come back in the next run")
	if int(next["total_experience"]) != 3:
		failures.append("the total from the last run is not saved")


func _check_two_roles_roll_differently() -> void:
	var party := _party(["vanguard", "weaver"])
	var one := Rules.roll_check(party, "vanguard", CHECK, 6)
	var other := Rules.roll_check(party, "weaver", CHECK, 6)
	if int(one["total"]) == int(other["total"]):
		failures.append("two roles with different stats gave the same total on the same die")
	if not bool(one["pass"]) or bool(other["pass"]):
		failures.append("the two rolls did not pass and fail as their stats decide")
	var allowed := Rules.can_roll_with(party)
	if allowed.size() != 2:
		failures.append("a two-role party cannot roll with either role: " + str(allowed))


func _check_an_unknown_stat_is_reported() -> void:
	var loader := ChapterLoader.new()
	loader.check(
		_sample({"stat": "luck", "target": 9, "pass": "beat-02", "fail": "beat-02"}), "sample"
	)
	if loader.errors.is_empty():
		failures.append("a check with an unknown stat was accepted")
		return
	if not _mentions(loader.errors, "luck"):
		failures.append("the message does not name the unknown stat: " + str(loader.errors))


func _check_an_unknown_beat_is_reported() -> void:
	var loader := ChapterLoader.new()
	loader.check(
		_sample({"stat": "might", "target": 9, "pass": "beat-99", "fail": "beat-02"}), "sample"
	)
	if loader.errors.is_empty():
		failures.append("a check that points at a missing beat was accepted")
		return
	if not _mentions(loader.errors, "beat-99"):
		failures.append("the message does not name the missing beat: " + str(loader.errors))


func _check_the_chapter_plays_to_the_end() -> void:
	for choice: int in [0, 1]:
		var runner := _runner()
		if runner == null:
			return
		runner.fixed_die = 6
		var steps := 0
		while not runner.is_finished() and steps < 50:
			steps += 1
			var beat: Dictionary = runner.current_beat()
			if beat.is_empty():
				failures.append("the runner lost the beat at step " + str(steps))
				return
			if String(beat["kind"]) == "choice":
				runner.choose(choice)
			else:
				runner.advance()
		if not runner.is_finished():
			failures.append("the chapter did not end on choice " + str(choice))
			continue
		var party: Dictionary = runner.party_state()
		if int(party.get("experience", 0)) != 3:
			failures.append(
				"a finished chapter gave " + str(party.get("experience", 0)) + " points, not 3"
			)
		if int(party.get("total_experience", 0)) != 3:
			failures.append("the saved total after one chapter is not 3")
		if Rules.read_save(SAVE).is_empty():
			failures.append("the chapter did not save its experience")
		var sheet: String = runner.sheet_text()
		for part: String in ["vanguard", "might", "health", "ITEMS", "EXPERIENCE"]:
			if not sheet.contains(part):
				failures.append('the character sheet does not show "' + part + '"')


## The panel must stay readable at 1280x720: 15px text, about 34 lines fit.
func _check_the_sheet_fits_two_roles() -> void:
	var sheet: Control = SheetScene.instantiate()
	root.add_child(sheet)
	var party := _party(["vanguard", "weaver"])
	Rules.give_item(party, "item-might")
	Rules.add_log(party, "a line in the log")
	sheet.show_party(party, roles, items)
	var text: String = sheet.text_now()
	for part: String in ["vanguard", "weaver", "might", "health", "item-might", "EXPERIENCE"]:
		if not text.contains(part):
			failures.append('the character sheet does not show "' + part + '"')
	var lines := text.split("\n").size()
	if lines > 34:
		failures.append("the character sheet holds " + str(lines) + " lines; too long for 1280x720")
	sheet.queue_free()


func _party(ids: Array) -> Dictionary:
	var party := Rules.new_party(ids, roles, {})
	party["save_path"] = SAVE
	return party


func _runner() -> Control:
	_remove_save()
	var runner: Control = RunnerScene.instantiate()
	runner.chapter_path = ""
	runner.save_path = SAVE
	root.add_child(runner)
	if not runner.start(CHAPTER):
		failures.append("the runner cannot start the chapter: " + runner.error_text())
		return null
	return runner


func _sample(check: Dictionary) -> Dictionary:
	return {
		"id": "sample",
		"title": "PLACEHOLDER: sample title",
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
				"check": check,
				"health_cost": {"pass": 1, "fail": 3},
			},
			{"id": "beat-02", "kind": "text", "text": "PLACEHOLDER: two", "next": ""},
		],
	}


func _mentions(errors: Array, needle: String) -> bool:
	for error: String in errors:
		if error.contains(needle):
			return true
	return false


func _remove_save() -> void:
	if FileAccess.file_exists(SAVE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
