extends RefCounted
## Reads one chapter file and checks its shape.
##
## A chapter is data: game/chapters/<id>.json. This file holds the rules, never
## the story. Story text comes from KingVacua/VacuaInterval-Canon, so this repo
## ships placeholder text only, and every placeholder starts with PLACEHOLDER:.
##
## Bad data never crashes the game. A load collects its problems in `errors` and
## returns an empty chapter; the caller shows the messages.

const PLACEHOLDER := "PLACEHOLDER:"
const KINDS := ["text", "choice", "combat", "rest"]
const TEXT_STATUS := ["placeholder", "canon"]
const REQUIRED := ["id", "title", "issue", "text_status", "beats"]

var errors: Array = []


## Reads `path`. Returns the checked chapter, or {} when it cannot be played.
func load_file(path: String) -> Dictionary:
	errors = []
	if not FileAccess.file_exists(path):
		_fail("cannot reach the chapter file: " + path)
		return {}
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		_fail("the chapter file is empty: " + path)
		return {}
	var data: Variant = JSON.parse_string(text)
	if typeof(data) != TYPE_DICTIONARY:
		_fail("the chapter file is not a JSON object: " + path)
		return {}
	return check(data, path.get_file())


## Checks a chapter that is already in memory. `name` appears in the messages.
func check(data: Dictionary, name := "chapter") -> Dictionary:
	errors = []
	for field: String in REQUIRED:
		if not data.has(field):
			_fail(name + ": missing required field \"" + field + "\"")
	if not errors.is_empty():
		return {}
	var status := String(data["text_status"])
	if not TEXT_STATUS.has(status):
		_fail(name + ": text_status must be \"placeholder\" or \"canon\", not \"" + status + "\"")
	if typeof(data["beats"]) != TYPE_ARRAY:
		_fail(name + ": \"beats\" must be a list")
	if not errors.is_empty():
		return {}
	var beats: Array = data["beats"]
	if beats.is_empty():
		_fail(name + ": no beats. A chapter needs at least one beat.")
		return {}
	_check_beats(beats, name, status)
	if not errors.is_empty():
		return {}
	_check_links(data, beats, name)
	if not errors.is_empty():
		return {}
	var out: Dictionary = data.duplicate(true)
	out["id"] = String(data["id"])
	out["issue"] = int(data["issue"])
	var start := String(data.get("start", ""))
	out["start"] = start if not start.is_empty() else String(beats[0]["id"])
	return out


func _fail(message: String) -> void:
	errors.append(message)


func _check_beats(beats: Array, name: String, status: String) -> void:
	var seen := {}
	for i in beats.size():
		var where := name + ": beat " + str(i + 1)
		if typeof(beats[i]) != TYPE_DICTIONARY:
			_fail(where + " is not an object")
			continue
		var beat: Dictionary = beats[i]
		var id := String(beat.get("id", ""))
		if id.is_empty():
			_fail(where + " has no \"id\"")
		elif seen.has(id):
			_fail(where + " repeats the id \"" + id + "\"")
		else:
			seen[id] = true
			where = name + ": beat \"" + id + "\""
		var kind := String(beat.get("kind", ""))
		if not KINDS.has(kind):
			_fail(where + " has kind \"" + kind + "\"; use text, choice, combat or rest")
		_check_text(String(beat.get("text", "")), where, status)
		_check_way_on(beat, kind, where, status)


func _check_text(text: String, where: String, status: String) -> void:
	if text.is_empty():
		_fail(where + " has no text")
		return
	var marked := text.begins_with(PLACEHOLDER)
	if status == "placeholder" and not marked:
		_fail(where + " text is not marked PLACEHOLDER:; this repo holds no story text")
	if status == "canon" and marked:
		_fail(where + " still holds placeholder text; remove the PLACEHOLDER: marker")


func _check_way_on(beat: Dictionary, kind: String, where: String, status: String) -> void:
	if not beat.has("next"):
		_fail(where + " has no \"next\" (use \"\" to end the chapter)")
		return
	if kind == "choice":
		if not String(beat["next"]).is_empty():
			_fail(where + " is a choice, so each choice names the way on; leave its own \"next\" empty")
		_check_choices(beat, where, status)


func _check_choices(beat: Dictionary, where: String, status: String) -> void:
	if typeof(beat.get("choices")) != TYPE_ARRAY:
		_fail(where + " is a choice but has no \"choices\" list")
		return
	var choices: Array = beat["choices"]
	if choices.is_empty():
		_fail(where + " has an empty \"choices\" list")
	for i in choices.size():
		var spot := where + ", choice " + str(i + 1)
		if typeof(choices[i]) != TYPE_DICTIONARY:
			_fail(spot + " is not an object")
			continue
		var choice: Dictionary = choices[i]
		_check_text(String(choice.get("text", "")), spot, status)
		if not choice.has("next"):
			_fail(spot + " has no \"next\" (use \"\" to end the chapter)")


func _check_links(data: Dictionary, beats: Array, name: String) -> void:
	var ids := {}
	for item: Variant in beats:
		var beat: Dictionary = item
		ids[String(beat["id"])] = true
	var start := String(data.get("start", ""))
	if not start.is_empty() and not ids.has(start):
		_fail(name + ": \"start\" names beat \"" + start + "\", which is not in this chapter")
	for item: Variant in beats:
		var beat: Dictionary = item
		var from := "beat \"" + String(beat["id"]) + "\""
		_check_link(beat.get("next"), ids, name, from)
		if typeof(beat.get("choices")) != TYPE_ARRAY:
			continue
		var choices: Array = beat["choices"]
		for i in choices.size():
			var choice: Dictionary = choices[i]
			_check_link(choice.get("next"), ids, name, from + ", choice " + str(i + 1))


func _check_link(target: Variant, ids: Dictionary, name: String, where: String) -> void:
	if target == null:
		return
	var next := String(target)
	if next.is_empty():
		return
	if not ids.has(next):
		_fail(name + ": " + where + " goes to \"" + next + "\", which is not a beat in this chapter")
