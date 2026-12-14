extends Control
## The town, alone. Click the ground and the character walks there. Press E on
## the marked tile and the chapter opens. No server and no login: it is the same
## chapter as before, with a world in front of it.
##
##   godot --path game res://world/town.tscn
##   godot --path game res://world/town.tscn -- --time=dusk
##
## Walking never changes the chapter: the runner is the same scene the chapter
## list opens, and the town only shows it.

const PathFinder := preload("res://world/path.gd")
const RunnerScene := preload("res://chapters/chapter_runner.tscn")
const CHAPTER := "res://chapters/chapter_01.json"

const STEP_TIME := 0.12

## Empty means the hour the map names. "dusk" overrides it.
@export var hour := ""
@export var start := Vector2i(16, 14)

var map
var you := Vector2i(-1, -1)
var path: Array = []
var role := "vanguard"
var who := "you"
var _step := 0.0
var _runner: Control

@onready var _view = $TownView
@onready var _holder: Control = $Runner
@onready var _line: Label = $Bar/Row/Line
@onready var _back: Button = $Bar/Row/Back


func _ready() -> void:
	hour = _arg("--time=", hour)
	_view.hour = hour
	_view.load_town()
	map = _view.map
	for line: String in map.errors:
		push_error("town: " + line)
	you = start if map.walkable(start.x, start.y) else _first_walkable()
	_view.clicked.connect(_on_clicked)
	_view.cancelled.connect(stop)
	_back.pressed.connect(_on_back)
	_refresh()


func _process(delta: float) -> void:
	if path.is_empty() or _runner != null:
		return
	_step += delta
	if _step < STEP_TIME:
		return
	_step = 0.0
	you = path.pop_front()
	_refresh()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if event.keycode == KEY_E:
		press()
		get_viewport().set_input_as_handled()
	elif event.keycode == KEY_ESCAPE:
		stop()


## Walks to a tile over walkable tiles. A blocked tile is refused, and a new
## click re-paths from where the character is now. Returns true when the walk
## was accepted.
func walk_to(tile: Vector2i) -> bool:
	if map == null or _runner != null:
		return false
	if not map.walkable(tile.x, tile.y):
		_say("PLACEHOLDER: That tile is blocked.")
		return false
	var route: Array = PathFinder.find(map, you, tile)
	if route.is_empty():
		_say("PLACEHOLDER: No way there.")
		return false
	path = route
	_step = 0.0
	_say("PLACEHOLDER: Walking.")
	_refresh()
	return true


## Right click or a second click stops the walk. The next click re-paths.
func stop() -> void:
	path = []
	_say("PLACEHOLDER: Walking stopped.")
	_refresh()


## The key: a door says which door it is, the marked tile opens the chapter.
func press() -> void:
	if _runner != null or map == null:
		return
	var tile: String = map.tile_at(you.x, you.y)
	if tile == "door":
		_say("PLACEHOLDER: This is the door at " + str(you.x) + ", " + str(you.y) + ".")
	elif you == map.mark:
		_open_chapter()
	else:
		_say("PLACEHOLDER: Nothing here. Stand on the marked tile to open the chapter.")


func line_text() -> String:
	return _line.text


func chapter_open() -> bool:
	return _runner != null


func _open_chapter() -> void:
	var runner: Control = RunnerScene.instantiate()
	runner.chapter_path = ""
	_holder.add_child(runner)
	if not runner.start(CHAPTER):
		runner.queue_free()
		_say("PLACEHOLDER: The chapter cannot start.")
		return
	_runner = runner
	_back.show()
	_say("PLACEHOLDER: The chapter is open.")


func _on_back() -> void:
	if _runner != null:
		_runner.queue_free()
		_runner = null
	_back.hide()
	_say("")


func _on_clicked(tile: Vector2i) -> void:
	walk_to(tile)


func _refresh() -> void:
	_view.players = [{"name": who, "role": role, "x": you.x, "y": you.y, "now": you == map.mark}]
	_view.you = you
	_view.path = path
	_view.queue_redraw()


func _say(text: String) -> void:
	_line.text = text


func _first_walkable() -> Vector2i:
	for y in map.height:
		for x in map.width:
			if map.walkable(x, y):
				return Vector2i(x, y)
	return Vector2i(0, 0)


func _arg(prefix: String, fallback: String) -> String:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(prefix):
			return arg.trim_prefix(prefix)
	return fallback
