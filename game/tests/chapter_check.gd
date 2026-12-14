extends SceneTree
## Headless check of chapters: loading, broken data, the gate and a full run.
##
##   godot --headless --path game --script res://tests/chapter_check.gd
##
## Prints "CHAPTERS OK" and exits 0, or lists the failures and exits 1.
## The plans are copies, so neither state of the gate needs a release.

const ChapterListScene := preload("res://chapters/chapter_list.tscn")
const RunnerScene := preload("res://chapters/chapter_runner.tscn")
const ChapterLoader := preload("res://chapters/chapter_loader.gd")

const CHAPTER := "res://chapters/chapter_01.json"
const LOCKED_PLAN := "res://progression.json"
const OPEN_PLAN := "res://tests/fixtures/plan_issue_1_open.json"

var failures: Array = []


func _initialize() -> void:
	# Nodes added here become ready on the first frame, so check after it.
	_run.call_deferred()


func _run() -> void:
	await process_frame
	_check_a_good_chapter_loads()
	_check_a_beat_that_points_nowhere_is_reported()
	_check_a_missing_field_is_reported()
	_check_an_unreachable_chapter_is_reported()
	_check_a_locked_chapter_cannot_be_entered()
	_check_an_open_chapter_plays_to_the_end()
	_check_two_players_reach_the_same_end()
	if failures.is_empty():
		print("CHAPTERS OK")
		quit(0)
		return
	for failure: String in failures:
		printerr("CHAPTERS FAIL: " + failure)
	quit(1)


func _check_a_good_chapter_loads() -> void:
	var loader := ChapterLoader.new()
	var chapter := loader.load_file(CHAPTER)
	if not loader.errors.is_empty():
		failures.append("the real chapter reported: " + str(loader.errors))
		return
	if chapter.is_empty():
		failures.append("the real chapter did not load")
		return
	if String(chapter["id"]).is_empty():
		failures.append("the real chapter has no id")
	if int(chapter["issue"]) <= 0:
		failures.append("the real chapter has no issue")
	if chapter["beats"].is_empty():
		failures.append("the real chapter has no beats")
	if beats_in(chapter).is_empty():
		failures.append("the real chapter has no beats by id")


func _check_a_beat_that_points_nowhere_is_reported() -> void:
	var loader := loader_for("broken_link.json", _sample("beat-99"))
	if loader.errors.is_empty():
		failures.append("a beat that points nowhere was accepted")
		return
	if not _mentions(loader.errors, "beat-99"):
		failures.append("the message does not name the missing beat: " + str(loader.errors))


func _check_a_missing_field_is_reported() -> void:
	var data := _sample("")
	data.erase("issue")
	var loader := loader_for("missing_field.json", data)
	if not _mentions(loader.errors, "issue"):
		failures.append("a missing field is not reported: " + str(loader.errors))


func _check_an_unreachable_chapter_is_reported() -> void:
	var loader := ChapterLoader.new()
	var chapter := loader.load_file("res://chapters/no_such_chapter.json")
	if not chapter.is_empty():
		failures.append("a chapter that cannot be reached still loaded")
	if not _mentions(loader.errors, "cannot reach"):
		failures.append("an unreachable chapter is not reported: " + str(loader.errors))


func _check_a_locked_chapter_cannot_be_entered() -> void:
	var list := _list()
	var entry: Dictionary = list.get_entry("chapter-01")
	if entry.is_empty():
		failures.append("the chapter list has no chapter-01")
		return
	if bool(entry["open"]):
		failures.append("chapter-01 is open while issue 1 is not released")
	if list.can_enter("chapter-01"):
		failures.append("the list lets a locked chapter be entered")
	var answer: Variant = list.start("chapter-01")
	if not (answer is Dictionary):
		failures.append("a locked chapter gave a path to play: " + str(answer))
	if not String(entry["issue_name"]).contains("Issue 1"):
		failures.append("the locked chapter does not name its issue")
	if not _ui_has(list, "It opens when Issue 1 is released"):
		failures.append("the locked row does not say it is locked with its issue")
	if _ui_has(list, String(entry["title"]) + ". It opens when"):
		failures.append("the locked row repeats the chapter title in its message")
	if _count_buttons(list) != 0:
		failures.append("the locked row still offers a way in")

	list.scan(OPEN_PLAN)
	var open_entry: Dictionary = list.get_entry("chapter-01")
	if open_entry.is_empty():
		failures.append("the chapter list is empty with the open plan")
		return
	if not bool(open_entry["open"]):
		failures.append("chapter-01 is locked while issue 1 is released")
	if not list.can_enter("chapter-01"):
		failures.append("the list refuses an open chapter")
	if not (list.start("chapter-01") is String):
		failures.append("an open chapter gave no path to play")
	if _count_buttons(list) != 1:
		failures.append("the open row does not offer one way in")


func _check_an_open_chapter_plays_to_the_end() -> void:
	var runner := _runner()
	if runner.is_finished():
		failures.append("the chapter was finished before the first beat")
		return
	var steps := _play_to_end(runner, 0)
	if not runner.is_finished():
		failures.append("the chapter did not end")
		return
	if steps < 4:
		failures.append("the chapter ended after only " + str(steps) + " steps")
	if int(runner.snapshot()["log"].size()) != 1:
		failures.append("the chapter did not record the one choice")
	if not _ui_has(runner, "End of chapter."):
		failures.append("the end of the chapter is not shown")


func _check_two_players_reach_the_same_end() -> void:
	var host := _runner()
	var guest := _runner()
	var steps := 0
	while not host.is_finished() and steps < 50:
		steps += 1
		var beat: Dictionary = host.current_beat()
		if beat.is_empty():
			failures.append("the host lost the beat at step " + str(steps))
			return
		if String(beat["kind"]) == "choice":
			host.choose(1)
		else:
			host.advance()
		guest.apply_state(host.snapshot())
		if _same(guest.snapshot(), host.snapshot()) == false:
			failures.append("the players hold different state at step " + str(steps))
			return
	if not host.is_finished() or not guest.is_finished():
		failures.append("the two players did not reach the end")
		return
	if not _same(host.snapshot(), guest.snapshot()):
		failures.append("the two players ended in different states")
	if not guest.status_text().contains("chose:"):
		failures.append("the guest cannot see the choice: " + guest.status_text())
	var chosen := String(host.snapshot()["log"][0]["text"])
	if not _ui_has(guest, chosen):
		failures.append("the guest cannot see the chosen line")
	if not guest.is_finished():
		failures.append("the guest is not at the end")


func beats_in(chapter: Dictionary) -> Dictionary:
	var out := {}
	for beat: Variant in chapter["beats"]:
		out[String(beat["id"])] = true
	return out


func _sample(point_to: String) -> Dictionary:
	return {
		"id": "sample",
		"title": "PLACEHOLDER: sample title",
		"issue": 1,
		"text_status": "placeholder",
		"start": "beat-01",
		"beats":
		[
			{"id": "beat-01", "kind": "text", "text": "PLACEHOLDER: one", "next": point_to},
		],
	}


func loader_for(file: String, data: Dictionary) -> RefCounted:
	var path := "user://" + file
	var handle := FileAccess.open(path, FileAccess.WRITE)
	if handle == null:
		failures.append("the check cannot write " + path)
		return ChapterLoader.new()
	handle.store_string(JSON.stringify(data))
	handle.close()
	var loader := ChapterLoader.new()
	loader.load_file(path)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	return loader


func _list() -> Control:
	var list: Control = ChapterListScene.instantiate()
	root.add_child(list)
	list.scan(LOCKED_PLAN)
	return list


func _runner() -> Control:
	var runner: Control = RunnerScene.instantiate()
	runner.chapter_path = ""
	root.add_child(runner)
	if not runner.start(CHAPTER):
		failures.append("the runner cannot start the chapter: " + runner.error_text())
	return runner


func _play_to_end(runner: Control, choice: int) -> int:
	var steps := 0
	while not runner.is_finished() and steps < 50:
		steps += 1
		var beat: Dictionary = runner.current_beat()
		if beat.is_empty():
			failures.append("the runner lost the beat at step " + str(steps))
			return steps
		if String(beat["kind"]) == "choice":
			runner.choose(choice)
		else:
			runner.advance()
	return steps


func _mentions(errors: Array, needle: String) -> bool:
	for error: String in errors:
		if error.contains(needle):
			return true
	return false


func _ui_has(node: Node, needle: String) -> bool:
	if node is Label and (node as Label).text.contains(needle):
		return true
	if node is Button and (node as Button).text.contains(needle):
		return true
	for child: Node in node.get_children():
		if _ui_has(child, needle):
			return true
	return false


func _count_buttons(node: Node) -> int:
	var count := 1 if node is Button else 0
	for child: Node in node.get_children():
		count += _count_buttons(child)
	return count


func _same(one: Dictionary, other: Dictionary) -> bool:
	return JSON.stringify(one) == JSON.stringify(other)
