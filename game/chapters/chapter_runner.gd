extends Control
## Plays one chapter: shows each beat, offers its choices, ends the chapter.
##
## The host holds the chapter state, so both players see the same beat. A choice
## a client makes goes to the host, and the host sends the new state to every
## player. With no network peer the same code runs locally, so one player takes
## the same path as two.
##
## A broken chapter is shown as a message, never as a crash.

signal beat_shown(beat: Dictionary)
signal choice_made(peer_id: int, text: String)
signal chapter_finished(state: Dictionary)

const ChapterLoader := preload("res://chapters/chapter_loader.gd")

## Empty means "wait for start()"; the chapter list sets that.
@export var chapter_path := "res://chapters/chapter_01.json"

var chapter: Dictionary = {}
var beats: Dictionary = {}
var errors: Array = []
var state := {"beat": "", "log": [], "last": {}, "finished": false}

var _announced := false

@onready var _title: Label = $Margin/Rows/Title
@onready var _notice: Label = $Margin/Rows/Notice
@onready var _text: Label = $Margin/Rows/Text
@onready var _choices: VBoxContainer = $Margin/Rows/Choices
@onready var _status: Label = $Margin/Rows/Status
@onready var _end: Label = $Margin/Rows/End


func _ready() -> void:
	if not chapter_path.is_empty():
		start(chapter_path)


## Loads a chapter and shows its first beat. Returns false and shows why not.
func start(path: String) -> bool:
	beats = {}
	var loader := ChapterLoader.new()
	chapter = loader.load_file(path)
	errors = loader.errors
	if not chapter.is_empty() and chapter.has("beats"):
		for beat: Dictionary in chapter["beats"]:
			beats[String(beat["id"])] = beat
	if not errors.is_empty() or beats.is_empty():
		_show_errors()
		return false
	state = {"beat": "", "log": [], "last": {}, "finished": false}
	_announced = false
	_title.text = String(chapter["title"])
	_notice.visible = String(chapter["text_status"]) == "placeholder"
	_notice.text = "PLACEHOLDER TEXT. The story text comes from VacuaInterval-Canon."
	_show_beat(String(chapter["start"]))
	return true


## One player picks a choice. Only the host writes the state.
func choose(index: int) -> void:
	if _is_client():
		_request_choice.rpc_id(1, index)
		_status.text = "Waiting for the host."
		return
	_apply_choice(_local_id(), index)


## Moves on from a beat that is not a choice.
func advance() -> void:
	if _is_client():
		return
	var beat := current_beat()
	if beat.is_empty():
		return
	var new_state := snapshot()
	new_state["beat"] = String(beat.get("next", ""))
	_publish(new_state)


func current_beat() -> Dictionary:
	var beat: Dictionary = beats.get(String(state.get("beat", "")), {})
	return beat


func is_finished() -> bool:
	return bool(state.get("finished", false))


func snapshot() -> Dictionary:
	return state.duplicate(true)


func status_text() -> String:
	return _status.text


func error_text() -> String:
	var lines := PackedStringArray(errors)
	return "\n".join(lines)


## Sets the state every player shows. The host is the only writer; a client
## reaches this through _sync.
func apply_state(snapshot: Dictionary) -> void:
	state = snapshot.duplicate(true)
	_show_beat(String(state.get("beat", "")))


@rpc("any_peer", "call_remote", "reliable")
func _request_choice(index: int) -> void:
	if not multiplayer.is_server():
		return
	_apply_choice(multiplayer.get_remote_sender_id(), index)


@rpc("authority", "call_local", "reliable")
func _sync(new_state: Dictionary) -> void:
	apply_state(new_state)


func _apply_choice(peer_id: int, index: int) -> void:
	var beat := current_beat()
	if String(beat.get("kind", "")) != "choice":
		return
	var choices: Array = beat["choices"]
	if index < 0 or index >= choices.size():
		return
	var text := String(choices[index]["text"])
	var new_state := snapshot()
	new_state["log"].append({"beat": String(state["beat"]), "choice": index, "text": text})
	new_state["last"] = {"by": peer_id, "text": text}
	new_state["beat"] = String(choices[index]["next"])
	choice_made.emit(peer_id, text)
	_publish(new_state)


func _publish(new_state: Dictionary) -> void:
	if multiplayer.has_multiplayer_peer() and multiplayer.get_peers().size() > 0:
		_sync.rpc(new_state)
		return
	apply_state(new_state)


func _show_beat(beat_id: String) -> void:
	_clear_choices()
	_end.text = ""
	var beat: Dictionary = beats.get(beat_id, {})
	if beat.is_empty():
		if beat_id.is_empty():
			_finish()
			return
		_show_errors(["beat \"" + beat_id + "\" is not in this chapter"])
		return
	state["beat"] = beat_id
	_text.text = String(beat["text"])
	_show_last_choice()
	beat_shown.emit(beat)
	if String(beat["kind"]) == "choice":
		var choices: Array = beat["choices"]
		for i in choices.size():
			_add_button(String(choices[i]["text"]), choose.bind(i))
		return
	var next := String(beat.get("next", ""))
	_add_button("End the chapter" if next.is_empty() else "Continue", advance)


func _finish() -> void:
	state["beat"] = ""
	state["finished"] = true
	_text.text = ""
	_clear_choices()
	_end.text = "End of chapter."
	if _announced:
		return
	_announced = true
	chapter_finished.emit(snapshot())


func _show_last_choice() -> void:
	var last: Dictionary = state.get("last", {})
	if last.is_empty():
		_status.text = ""
		return
	_status.text = _player_name(int(last["by"])) + " chose: " + String(last["text"])


func _player_name(peer_id: int) -> String:
	if peer_id == _local_id():
		return "You"
	var net: Variant = get_node_or_null("/root/NetworkManager")
	if net != null and net.player_roles.has(peer_id):
		return String(net.player_roles[peer_id]).capitalize()
	return "The other player"


func _add_button(label: String, on_press: Callable) -> void:
	var button := Button.new()
	button.text = label
	button.custom_minimum_size = Vector2(640, 44)
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	button.alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.add_theme_font_size_override("font_size", 18)
	button.pressed.connect(on_press)
	_choices.add_child(button)


func _clear_choices() -> void:
	for child: Node in _choices.get_children():
		_choices.remove_child(child)
		child.queue_free()


func _show_errors(extra: Array = []) -> void:
	var lines: Array = errors.duplicate()
	lines.append_array(extra)
	var text := ""
	for line: String in lines:
		text += line + "\n"
	_title.text = "This chapter cannot be played"
	_notice.visible = false
	_text.text = text.strip_edges()
	_status.text = ""
	_end.text = ""
	_clear_choices()


func _is_client() -> bool:
	return multiplayer.has_multiplayer_peer() and not multiplayer.is_server()


func _local_id() -> int:
	if multiplayer.has_multiplayer_peer():
		return multiplayer.get_unique_id()
	return 1
