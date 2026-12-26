extends SceneTree
## Headless check of the in-game manual: every action in the manual exists in
## the input map, every input action appears in the manual, the required topics
## are covered, scrolling works with keyboard, mouse wheel and gamepad, and
## docs/manual.md matches.
##
##   godot --headless --path game --script res://tests/manual_check.gd
##
## Prints "MANUAL OK" and exits 0, or lists the failures and exits 1.

const ManualSelfTest := preload("res://tests/manual_selftest.gd")

var failures: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	await ManualSelfTest.run(root, _fail)
	if failures.is_empty():
		print("MANUAL OK")
		quit(0)
		return
	for failure: String in failures:
		printerr("MANUAL FAIL: " + failure)
	quit(1)


func _fail(line: String) -> void:
	failures.append(line)
