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
const Fight := preload("res://fight/fight.gd")
const FightViewScene := preload("res://fight/fight_view.tscn")
const Rules := preload("res://rpg/rules.gd")
const Skills := preload("res://rpg/skills.gd")
const ControlsScript := preload("res://controls/controls.gd")
const GameSettings := preload("res://controls/game_settings.gd")
const UiStyle := preload("res://controls/ui_style.gd")
const CHAPTER := "res://chapters/chapter_01.json"

const STEP_TIME := 0.12

## Empty means the hour the map names. "dusk" overrides it.
@export var hour := ""
@export var start := Vector2i(16, 14)
## Empty uses the normal controls save file. Tests set a temporary one.
var controls_path := ""
## Empty uses the normal options save file. Tests set a temporary one.
var settings_path := ""

var map
var you := Vector2i(-1, -1)
var path: Array = []
var role := "vanguard"
var who := "you"
var _step := 0.0
var _runner: Control
var _fight_view: Control
var _fight
var controls
var settings
var _perf_readout_timer := 0.0

@onready var _view = $TownView
@onready var _holder: Control = $Runner
@onready var _line: Label = $Bar/Row/Line
@onready var _device_line: Label = $Bar/Row/DeviceLine
@onready var _back: Button = $Bar/Row/Back
@onready var _perf_readout: Label = $Bar/Row/PerfReadout
@onready var _options = $Options
@onready var _skills_panel = $SkillsPanel
@onready var _character_sheet = $CharacterSheet


func _ready() -> void:
	hour = _arg("--time=", hour)
	controls = ControlsScript.new(controls_path)
	controls.device_changed.connect(_on_device_changed)
	settings = GameSettings.new(
		GameSettings.SAVE_PATH if settings_path.is_empty() else settings_path
	)
	settings.changed.connect(_on_settings_changed)
	_options.setup(controls, settings)
	_skills_panel.setup(controls)
	_character_sheet.setup(controls)
	_refresh_device_line()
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
	_apply_settings()


func _process(delta: float) -> void:
	if settings != null:
		settings.apply_background_behavior(_window_focused())
	if _perf_readout != null and _perf_readout.visible:
		_perf_readout_timer += delta
		if _perf_readout_timer >= 0.25:
			_perf_readout_timer = 0.0
			_refresh_perf_readout()
	if skills_panel_open() or character_sheet_open() or path.is_empty() or _runner != null or _fight_view != null:
		return
	_step += delta
	if _step < STEP_TIME:
		return
	_step = 0.0
	you = path.pop_front()
	_refresh()


func _input(event: InputEvent) -> void:
	if controls != null:
		controls.note_event(event)


func _notification(what: int) -> void:
	if settings == null or not is_node_ready():
		return
	if what == NOTIFICATION_WM_WINDOW_FOCUS_IN or what == NOTIFICATION_APPLICATION_FOCUS_IN:
		settings.apply_background_behavior(true)
	elif what == NOTIFICATION_WM_WINDOW_FOCUS_OUT or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		settings.apply_background_behavior(false)


func _window_focused() -> bool:
	if not is_inside_tree():
		return true
	var window := get_window()
	return window == null or window.has_focus()


func _on_settings_changed(_id: Variant = null, _value: Variant = null) -> void:
	_apply_settings()


func _apply_settings() -> void:
	if settings == null:
		return
	settings.apply_engine(_window_focused(), get_viewport() if is_inside_tree() else null)
	UiStyle.apply_tree(self, settings.values)
	if _view != null:
		_view.apply_visual_settings(settings.values)
	if _fight_view != null:
		_fight_view.apply_visual_settings(settings.values)
		UiStyle.apply_tree(_fight_view, settings.values)
	_refresh_perf_readout()


func _refresh_perf_readout() -> void:
	if _perf_readout == null or settings == null:
		return
	var show_it := bool(settings.get_value("performance_readout"))
	_perf_readout.visible = show_it
	if show_it:
		_perf_readout.text = GameSettings.performance_readout_text()


func _on_device_changed(_device: String) -> void:
	_refresh_device_line()


func _refresh_device_line() -> void:
	if _device_line != null and controls != null:
		_device_line.text = controls.device_line_text()


func input_device_text() -> String:
	if controls != null:
		return controls.device_line_text()
	return _device_line.text if _device_line != null else ""


func _unhandled_input(event: InputEvent) -> void:
	if controls == null:
		return
	controls.note_event(event)
	if _skills_panel != null and _skills_panel.is_open():
		return
	if _character_sheet != null and _character_sheet.is_open():
		return
	if _options != null and _options.is_open():
		var menu_action: String = controls.action_for_event(event, ["menu"])
		if menu_action == "options" or menu_action == "cancel":
			_options.close()
			get_viewport().set_input_as_handled()
		return
	var contexts: Array = ["menu"] if _runner != null else ["town"]
	var action: String = controls.action_for_event(event, contexts)
	if action.is_empty():
		return
	var handled := true
	match action:
		"options":
			if _options != null:
				_options.open()
			else:
				handled = false
		"move_up":
			handled = _walk_step(Vector2i(0, -1))
		"move_down":
			handled = _walk_step(Vector2i(0, 1))
		"move_left":
			handled = _walk_step(Vector2i(-1, 0))
		"move_right":
			handled = _walk_step(Vector2i(1, 0))
		"interact":
			press()
		"pick":
			if event is InputEventMouseButton:
				return
			press()
		"attack":
			start_fight()
		"skills_panel":
			if _skills_panel != null:
				_open_skills_panel()
			else:
				handled = false
		"character_sheet":
			if _character_sheet != null:
				_open_character_sheet()
			else:
				handled = false
		"cancel":
			stop()
		_:
			handled = false
	if handled:
		get_viewport().set_input_as_handled()


func _walk_step(step: Vector2i) -> bool:
	if map == null or _runner != null or _fight_view != null:
		return false
	return walk_to(you + step)


## Walks to a tile over walkable tiles. A blocked tile is refused, and a new
## click re-paths from where the character is now. Returns true when the walk
## was accepted.
func walk_to(tile: Vector2i) -> bool:
	if _fight_view != null:
		_on_fight_close()
	if map == null or _runner != null or _fight_view != null:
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
	if _fight_view != null:
		_on_fight_close()
	path = []
	_say("PLACEHOLDER: Walking stopped.")
	_refresh()


## The key: a door says which door it is, the marked tile opens the chapter.
func press() -> void:
	if _runner != null or map == null or _fight_view != null:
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


func fight_open() -> bool:
	return _fight_view != null


func skills_panel_open() -> bool:
	return _skills_panel != null and _skills_panel.is_open()


func character_sheet_open() -> bool:
	return _character_sheet != null and _character_sheet.is_open()


func _open_character_sheet() -> void:
	if _character_sheet == null:
		return
	var table: Dictionary = Skills.load_skills()
	if _runner != null and _runner.has_method("party_state"):
		var party: Dictionary = _runner.party_state()
		var role := ""
		var roles: Array = party.get("roles", [])
		if not roles.is_empty():
			role = String(roles[0])
		_character_sheet.show_party(party, role, table, [])
	else:
		var save: Dictionary = Rules.read_save()
		var roles: Array = Rules.load_roles()
		var role := "vanguard"
		var party: Dictionary = save
		var stats_raw: Variant = save.get("stats", null)
		if (
			typeof(stats_raw) != TYPE_DICTIONARY
			or not (stats_raw as Dictionary).has(role)
		):
			party = Rules.new_party([role], roles, save)
		_character_sheet.show_party(party, role, table, [])
	_character_sheet.open()


func _open_skills_panel() -> void:
	if _skills_panel == null:
		return
	var table: Dictionary = Skills.load_skills()
	if _runner != null and _runner.has_method("party_state"):
		var party: Dictionary = _runner.party_state()
		var role := ""
		var roles: Array = party.get("roles", [])
		if not roles.is_empty():
			role = String(roles[0])
		_skills_panel.show_save(party, table, role)
	else:
		_skills_panel.show_save(Rules.read_save(), table)
	_skills_panel.open()


## F near the training partner: one fight against the figure in trainer.json,
## played in this process with the same fight engine the server uses. The
## chapter path (E) is unchanged.
func start_fight() -> bool:
	if _runner != null or _fight_view != null or map == null:
		return false
	if you != map.mark:
		_say("PLACEHOLDER: Stand next to the training partner to start a fight.")
		return false
	var roles: Array = Rules.load_roles()
	var party := Rules.new_party([role], roles, {})
	_fight = Fight.new()
	if not _fight.start_training(
		randi_range(1, 999999999), "you", role, party, roles, Skills.load_skills()
	):
		_say("PLACEHOLDER: The fight cannot start.")
		_fight = null
		return false
	_fight_view = FightViewScene.instantiate()
	add_child(_fight_view)
	_fight_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if settings != null:
		_fight_view.apply_visual_settings(settings.values)
		UiStyle.apply_tree(_fight_view, settings.values)
	_fight_view.picked.connect(_on_fight_pick)
	_fight_view.moved.connect(_on_fight_move)
	_fight_view.ring_chosen.connect(_on_fight_ring)
	_fight_view.pressed.connect(_on_fight_press)
	_fight_view.ticked.connect(_on_fight_tick)
	_fight_view.closed.connect(_on_fight_close)
	_fight_view.show_state(_fight.state_for("you"))
	_say("PLACEHOLDER: A fight starts.")
	return true


func _on_fight_pick(id: String) -> void:
	if _fight == null:
		return
	_fight.pick_move(_fight.fighter_of("you"), id)
	_fight_view.show_state(_fight.state_for("you"))


func _on_fight_move(id: String, _parts: Dictionary) -> void:
	if _fight == null:
		return
	_fight.begin_move(_fight.fighter_of("you"), id)
	_fight_view.show_state(_fight.state_for("you"))


func _on_fight_ring(choice: String) -> void:
	if _fight == null:
		return
	_fight.choose_ring(_fight.fighter_of("you"), choice)
	_fight_view.show_state(_fight.state_for("you"))


func _on_fight_press() -> void:
	if _fight == null:
		return
	_fight.timed_press(_fight.fighter_of("you"))
	_fight_view.show_state(_fight.state_for("you"))


func _on_fight_tick() -> void:
	if _fight == null:
		return
	_fight.advance(1)
	_fight_view.show_state(_fight.state_for("you"))


func _on_fight_close() -> void:
	if _fight_view != null:
		_fight_view.queue_free()
		_fight_view = null
	_fight = null
	_say("")


func _open_chapter() -> void:
	var runner: Control = RunnerScene.instantiate()
	runner.chapter_path = ""
	runner.settings = settings
	_holder.add_child(runner)
	if not runner.start(CHAPTER):
		runner.queue_free()
		_say("PLACEHOLDER: The chapter cannot start.")
		return
	_runner = runner
	if settings != null:
		UiStyle.apply_tree(runner, settings.values)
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
