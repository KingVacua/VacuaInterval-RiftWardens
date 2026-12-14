extends SceneTree
## Saves the six chapter pictures that PLAYTEST.md shows and the three town
## pictures: the town by day, a walk in the town, and the town at dusk.
##
## Run it through game/tools/take_shots.sh, which starts a virtual display. It
## needs a real renderer, so `--headless` cannot take these: the window is drawn
## to a 1280x720 viewport and the viewport is copied to game/shots/.
##
##   GODOT=/path/to/godot-4.4 sh game/tools/take_shots.sh

const ListScene := preload("res://chapters/chapter_list.tscn")
const RunnerScene := preload("res://chapters/chapter_runner.tscn")
const TownScene := preload("res://world/town.tscn")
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
	await _offer()
	await _reflection()
	await _town("world-town", "day", Vector2i(-1, -1))
	await _town("world-walk", "day", Vector2i(10, 13))
	await _town("world-dusk", "dusk", Vector2i(-1, -1))
	print("SHOTS saved ", shots)
	quit(0 if shots == 9 else 1)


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
	var runner := _start_runner()
	if runner == null:
		return
	for i in steps:
		runner.advance()
	await _save(name)
	runner.queue_free()


## Path A reaches the last page with six points on strike, so an offer opens.
func _offer() -> void:
	var runner := _start_runner()
	if runner == null:
		return
	runner.fixed_die = 6
	runner.advance()
	runner.choose(0)
	runner.advance()
	runner.advance()
	await _save("offer")
	runner.queue_free()


## The same path, with the offer taken, then the end of the chapter.
func _reflection() -> void:
	var runner := _start_runner()
	if runner == null:
		return
	runner.fixed_die = 6
	runner.advance()
	runner.choose(0)
	runner.advance()
	runner.advance()
	if not runner.pending_offer().is_empty():
		runner.take_offer("")
	runner.advance()
	await _save("reflection")
	runner.queue_free()


## The town at an hour. A target tile walks the character part of the way, so
## the picture shows the path dots and a character mid walk.
func _town(name: String, hour: String, target: Vector2i) -> void:
	var town: Control = TownScene.instantiate()
	town.hour = hour
	root.add_child(town)
	await process_frame
	if target.x >= 0 and town.walk_to(target):
		for i in 4:
			town._process(1.0)
	await _save(name)
	town.queue_free()
	await process_frame


func _start_runner() -> Control:
	var runner: Control = RunnerScene.instantiate()
	runner.chapter_path = ""
	root.add_child(runner)
	if not runner.start(CHAPTER):
		push_error("shots: the runner cannot start the chapter: " + runner.error_text())
		runner.queue_free()
		return null
	return runner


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
