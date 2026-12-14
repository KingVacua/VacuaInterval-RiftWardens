extends SceneTree
## Headless check of the progression rule. No game window, no network.
##
##   godot --headless --path game --script res://tests/progression_check.gd
##
## Prints "PROGRESSION OK" and exits 0, or lists the failures and exits 1.
## The checks build small plans, so they do not depend on the names in
## progression.json.

const Progression := preload("res://progression.gd")

var failures: Array = []


func _initialize() -> void:
	_check_always_open()
	_check_gate_waits_for_its_issue()
	_check_a_later_issue_opens_its_own_chapter()
	_check_releasing_never_closes()
	_check_real_plan_loads()
	if failures.is_empty():
		print("PROGRESSION OK")
		quit(0)
		return
	for failure: String in failures:
		printerr("PROGRESSION FAIL: " + failure)
	quit(1)


func _sample_plan(released: Array) -> Dictionary:
	var issues: Array = []
	for number: int in [1, 2]:
		issues.append({"number": number, "released": released.has(number)})
	return {
		"issues": issues,
		"chapters":
		[
			{"id": "always", "requires_issue": 0, "unlocks": ["a"]},
			{"id": "one", "requires_issue": 1, "unlocks": ["b"]},
			{"id": "two", "requires_issue": 2, "unlocks": ["c"]},
		],
	}


func _open_for(released: Array) -> Array:
	var progression := Progression.new()
	progression.plan = _sample_plan(released)
	progression._refresh()
	return progression.open_chapters


func _expect(name: String, got: Array, want: Array) -> void:
	if got != want:
		failures.append(name + ": got " + str(got) + ", want " + str(want))


func _check_always_open() -> void:
	_expect("gate 0 is open with nothing released", _open_for([]), ["always"])


func _check_gate_waits_for_its_issue() -> void:
	_expect("issue 1 opens its chapter", _open_for([1]), ["always", "one"])


func _check_a_later_issue_opens_its_own_chapter() -> void:
	_expect("issue 2 opens only its own chapter", _open_for([2]), ["always", "two"])


func _check_releasing_never_closes() -> void:
	var before := _open_for([])
	for released: Array in [[1], [2], [1, 2]]:
		var now := _open_for(released)
		for id: String in before:
			if not now.has(id):
				failures.append("releasing " + str(released) + " closed " + id)


func _check_real_plan_loads() -> void:
	var progression := Progression.new()
	progression.reload()
	if progression.plan.is_empty():
		failures.append("the real plan did not load")
		return
	if progression.open_chapters.is_empty():
		failures.append("no chapter is open, not even the prologue")
	if progression.open_chapters.size() > progression.plan.get("chapters", []).size():
		failures.append("more chapters open than the plan holds")
