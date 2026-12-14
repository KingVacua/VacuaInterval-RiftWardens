extends RefCounted
## Opens game content as issues of the graphic novel come out.
##
## The plan is res://progression.json. A chapter opens when its issue is
## released. This script never invents story facts: content ids come from Canon.
## The Python test tests/test_progression.py checks the same rules on the plan.

const PLAN_PATH := "res://progression.json"

var plan: Dictionary = {}


func load_plan(path: String = PLAN_PATH) -> Dictionary:
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		push_error("progression: cannot read " + path)
		plan = {}
		return plan
	var data: Variant = JSON.parse_string(text)
	if typeof(data) != TYPE_DICTIONARY:
		push_error("progression: " + path + " is not a JSON object")
		plan = {}
		return plan
	plan = data
	return plan


func released_issues() -> Array:
	var out: Array = []
	for issue: Dictionary in plan.get("issues", []):
		if bool(issue.get("released", false)):
			out.append(int(issue.get("number", 0)))
	return out


func is_open(chapter: Dictionary, released: Array) -> bool:
	var need := int(chapter.get("requires_issue", 0))
	return need == 0 or released.has(need)


func open_chapters(released: Array) -> Array:
	var out: Array = []
	for chapter: Dictionary in plan.get("chapters", []):
		if is_open(chapter, released):
			out.append(String(chapter.get("id", "")))
	return out


func unlocked_content(released: Array = released_issues()) -> Array:
	var out: Array = []
	for chapter: Dictionary in plan.get("chapters", []):
		if is_open(chapter, released):
			for item: Variant in chapter.get("unlocks", []):
				out.append(String(item))
	return out
