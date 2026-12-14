extends SceneTree
## Saves the four chapter pictures that PLAYTEST.md shows.
##
## Run it through game/tools/take_shots.sh, which starts a virtual display. It
## needs a real renderer, so `--headless` cannot take these: the window is drawn
## to a 1280x720 viewport and the viewport is copied to game/shots/.
##
##   GODOT=/path/to/godot-4.4 sh game/tools/take_shots.sh

const ListScene := preload("res://chapters/chapter_list.tscn")
const RunnerScene := preload("res://chapters/chapter_runner.tscn")
const CHAPTER := "res://chapters/chapter_01.json"
const LOCKED_PLAN := "res://progression.json"
const OPEN_PLAN := "res://tests/fixtures/plan_issue_1_open.json"
const OUT_DIR := "res://shots"
const SIZE := Vector2i(1280, 720)

var shots := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	_set_window()
	await process_frame
	await _list("chapter-list-locked", LOCKED_PLAN)
	await _list("chapter-list-open", OPEN_PLAN)
	await _runner("chapter-runner-text", 0)
	await _runner("chapter-runner-choice", 1)
	print("SHOTS saved ", shots)
	quit(0 if shots == 4 else 1)


func _set_window() -> void:
	DisplayServer.window_set_size(SIZE)
	root.size = SIZE


func _list(name: String, plan: String) -> void:
	var list: Control = ListScene.instantiate()
	root.add_child(list)
	list.scan(plan)
	await _save(name)
	list.queue_free()


func _runner(name: String, steps: int) -> void:
	var runner: Control = RunnerScene.instantiate()
	runner.chapter_path = ""
	root.add_child(runner)
	if not runner.start(CHAPTER):
		push_error("shots: the runner cannot start the chapter: " + runner.error_text())
		return
	for i in steps:
		runner.advance()
	await _save(name)
	runner.queue_free()


func _save(name: String) -> void:
	for i in 3:
		await process_frame
	var image: Image = root.get_texture().get_image()
	if image == null:
		push_error("shots: no image for " + name)
		return
	var path := OUT_DIR.path_join(name + ".png")
	var err := image.save_png(path)
	if err != OK:
		push_error("shots: cannot save " + path + " (error " + str(err) + ")")
		return
	shots += 1
	print("SHOTS ", path, " ", image.get_size())
