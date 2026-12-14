extends Control
## The chapter list: the chapter files in game/chapters, and which ones are open.
##
## A chapter is open only when game/progression.json says its issue is released.
## A closed chapter is still listed, with the issue name, and no code path plays
## it: `can_enter` is false and `start` says why not.
##
## Story text comes from KingVacua/VacuaInterval-Canon. This file holds none.

const ChapterLoader := preload("res://chapters/chapter_loader.gd")
const ChapterRunner := preload("res://chapters/chapter_runner.tscn")
const Progression := preload("res://progression.gd")
const Rules := preload("res://rpg/rules.gd")
const CHAPTER_DIR := "res://chapters"
const DEFAULT_PLAN := "res://progression.json"
const DIM := Color(0.72, 0.72, 0.72)
const WARN := Color(1.0, 0.78, 0.25)
const GOOD := Color(0.55, 0.85, 0.55)

var progression: Progression = Progression.new()
var plan_path := DEFAULT_PLAN
var save_path := "user://rpg_save.json"
var entries: Array = []

@onready var _plan: Label = $Margin/Rows/Plan
@onready var _experience: Label = $Margin/Rows/Experience
@onready var _rows: VBoxContainer = $Margin/Rows/Entries


func _ready() -> void:
	plan_path = _plan_arg()
	_setup_network()
	scan()


## Reads the plan and every chapter file, then builds the rows.
## Pass another plan path to check a copy, such as a test fixture.
func scan(path := "") -> Array:
	if not path.is_empty():
		plan_path = path
	progression.reload(plan_path)
	entries = []
	for file: String in _chapter_files():
		entries.append(_entry(CHAPTER_DIR.path_join(file)))
	_plan.text = "Release plan: game/" + plan_path.trim_prefix("res://")
	_show_experience()
	_build_rows()
	return entries


## The experience total from the last run, so a player sees it on the list.
func _show_experience() -> void:
	var saved := Rules.read_save(save_path)
	var total := int(saved.get("total", 0))
	var unspent := int(saved.get("experience", 0))
	_experience.text = (
		"Experience: "
		+ str(total)
		+ " in total, "
		+ str(unspent)
		+ " to spend. Three points raise one stat by one."
	)


func get_entry(chapter_id: String) -> Dictionary:
	for entry: Dictionary in entries:
		if String(entry["id"]) == chapter_id:
			return entry
	return {}


func can_enter(chapter_id: String) -> bool:
	var entry := get_entry(chapter_id)
	return not entry.is_empty() and bool(entry["open"])


## The path to play, or a Dictionary with "error" that says why not.
func start(chapter_id: String) -> Variant:
	var entry := get_entry(chapter_id)
	if entry.is_empty():
		return {"error": 'There is no chapter called "' + chapter_id + '".'}
	var why := locked_reason(entry)
	if not why.is_empty():
		return {"error": why}
	return String(entry["path"])


## Why the chapter cannot be entered. Empty when it is open.
func locked_reason(entry: Dictionary) -> String:
	var errors: Array = entry["errors"]
	if not errors.is_empty():
		return String(errors[0])
	if not String(entry["gate"]).is_empty():
		return String(entry["gate"])
	if not bool(entry["open"]):
		return "Locked. It opens when " + String(entry["issue_name"]) + " is released."
	return ""


func _chapter_files() -> Array:
	var out: Array = []
	var dir := DirAccess.open(CHAPTER_DIR)
	if dir == null:
		push_error("chapters: cannot open " + CHAPTER_DIR)
		return out
	for file: String in dir.get_files():
		if file.ends_with(".json"):
			out.append(file)
	out.sort()
	return out


func _entry(path: String) -> Dictionary:
	var loader := ChapterLoader.new()
	var chapter := loader.load_file(path)
	var entry := {
		"path": path,
		"id": path.get_file().get_basename(),
		"title": path.get_file(),
		"issue": 0,
		"issue_name": "",
		"open": false,
		"gate": "",
		"errors": loader.errors,
	}
	if chapter.is_empty():
		return entry
	entry["id"] = String(chapter["id"])
	entry["title"] = String(chapter["title"])
	entry["issue"] = int(chapter["issue"])
	entry["issue_name"] = progression.issue_title(int(chapter["issue"]))
	var gate := _gate(chapter)
	entry["open"] = bool(gate["open"])
	entry["gate"] = String(gate["error"])
	return entry


## The gate follows the plan, not the chapter file. A mismatch is reported.
func _gate(chapter: Dictionary) -> Dictionary:
	var id := String(chapter["id"])
	var issue := int(chapter["issue"])
	var planned: Dictionary = progression.chapter_by_id(id)
	if planned.is_empty():
		return {"open": false, "error": 'The release plan has no chapter called "' + id + '".'}
	var need := int(planned.get("requires_issue", 0))
	if need != issue:
		return {
			"open": false,
			"error":
			(
				'"'
				+ id
				+ '" is gated at issue '
				+ str(need)
				+ " in the plan, but this chapter file says issue "
				+ str(issue)
				+ "."
			),
		}
	return {"open": progression.is_issue_released(need), "error": ""}


func _build_rows() -> void:
	for child: Node in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	for entry: Dictionary in entries:
		var why := locked_reason(entry)
		if why.is_empty():
			_add_button(String(entry["title"]), _play.bind(entry))
			var open_note := _add_label(
				"Open. " + String(entry["issue_name"]) + " is released.", 15
			)
			open_note.add_theme_color_override("font_color", GOOD)
			continue
		var title := _add_label(String(entry["title"]))
		title.add_theme_color_override("font_color", DIM)
		var note := _add_label(why, 15)
		note.add_theme_color_override("font_color", WARN)


func _add_button(label: String, on_press: Callable) -> void:
	var button := Button.new()
	button.text = label
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.custom_minimum_size = Vector2(0, 48)
	button.add_theme_font_size_override("font_size", 20)
	button.pressed.connect(on_press)
	_rows.add_child(button)


func _add_label(text: String, font_size := 20) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	_rows.add_child(label)
	return label


## Only the host opens a chapter, so both trees carry it at the same path.
func _play(entry: Dictionary) -> void:
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		return
	if multiplayer.has_multiplayer_peer() and multiplayer.get_peers().size() > 0:
		_open_chapter.rpc(String(entry["path"]))
		return
	_open_chapter(String(entry["path"]))


@rpc("authority", "call_local", "reliable")
func _open_chapter(path: String) -> void:
	_rows.visible = false
	var runner: Control = ChapterRunner.instantiate()
	runner.name = "ChapterRunner"
	runner.chapter_path = ""
	add_child(runner)
	runner.start(path)


func _plan_arg() -> String:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--plan="):
			return arg.trim_prefix("--plan=")
	return DEFAULT_PLAN


## --host and --join=<address> are for a two-player playtest.
func _setup_network() -> void:
	var net: Variant = get_node_or_null("/root/NetworkManager")
	if net == null:
		return
	for arg: String in OS.get_cmdline_user_args():
		if arg == "--host":
			for role: String in ["vanguard", "weaver"]:
				net.role_queue.append(role)
			net.host()
		elif arg.begins_with("--join="):
			net.join(arg.trim_prefix("--join="))
