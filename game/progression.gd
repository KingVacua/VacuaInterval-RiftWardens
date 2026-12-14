extends Node
## Opens game content as issues of the graphic novel come out.
##
## Loaded at startup as the "Progression" autoload, so the plan is read before
## any chapter is chosen. A chapter opens when its issue is released.
##
## The plan is res://progression.json. The rule is small on purpose: a chapter
## with requires_issue 0 is always open, and a chapter with requires_issue N
## opens when issue N is released. Story facts come from Canon, never from here.

signal chapters_changed(open_ids: Array)

const PLAN_PATH := "res://progression.json"
const ALWAYS_OPEN := 0

var plan: Dictionary = {}
var open_chapters: Array = []
var open_content: Array = []


func _ready() -> void:
	reload()


func reload(path: String = PLAN_PATH) -> void:
	plan = _read_plan(path)
	_refresh()


func _read_plan(path: String) -> Dictionary:
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		push_error("progression: cannot read " + path)
		return {}
	var data: Variant = JSON.parse_string(text)
	if typeof(data) != TYPE_DICTIONARY:
		push_error("progression: " + path + " is not a JSON object")
		return {}
	return data


func released_issues() -> Array:
	var out: Array = []
	for issue: Dictionary in plan.get("issues", []):
		if bool(issue.get("released", false)):
			out.append(int(issue.get("number", 0)))
	return out


func is_open(chapter: Dictionary, released: Array) -> bool:
	var need := int(chapter.get("requires_issue", ALWAYS_OPEN))
	return need == ALWAYS_OPEN or released.has(need)


## True when the plan says the issue is out. Issue 0 is always open.
func is_issue_released(number: int) -> bool:
	return number == ALWAYS_OPEN or released_issues().has(number)


## The name of an issue, for a locked chapter to show. Never empty.
func issue_title(number: int) -> String:
	if number == ALWAYS_OPEN:
		return "always"
	for issue: Dictionary in plan.get("issues", []):
		if int(issue.get("number", 0)) == number:
			return String(issue.get("title", "Issue %d" % number))
	return "Issue %d" % number


## The plan chapter with this id, or {} when the plan has no such chapter.
func chapter_by_id(chapter_id: String) -> Dictionary:
	for chapter: Dictionary in plan.get("chapters", []):
		if String(chapter.get("id", "")) == chapter_id:
			return chapter
	return {}


func _refresh() -> void:
	var released := released_issues()
	open_chapters = []
	open_content = []
	for chapter: Dictionary in plan.get("chapters", []):
		if is_open(chapter, released):
			open_chapters.append(String(chapter.get("id", "")))
			for item: Variant in chapter.get("unlocks", []):
				open_content.append(String(item))
	chapters_changed.emit(open_chapters)


func is_unlocked(content_id: String) -> bool:
	return open_content.has(content_id)


func next_chapter() -> String:
	## The first chapter that is still closed. Empty when the game is up to date.
	var released := released_issues()
	for chapter: Dictionary in plan.get("chapters", []):
		if not is_open(chapter, released):
			return String(chapter.get("id", ""))
	return ""
