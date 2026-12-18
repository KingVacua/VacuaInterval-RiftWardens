extends SceneTree
## Headless check of the controls map, saved bindings, rebinding conflicts,
## controller detection, real client actions and the player controls manual.
##
##   godot --headless --path game --script res://tests/controls_check.gd
##
## Prints "CONTROLS OK" and exits 0, or lists the failures and exits 1.

const ControlsSelfTest := preload("res://controls/controls_selftest.gd")

var failures: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	ControlsSelfTest.run(root, _fail)
	if failures.is_empty():
		print("CONTROLS OK")
		quit(0)
		return
	for failure: String in failures:
		printerr("CONTROLS FAIL: " + failure)
	quit(1)


func _fail(line: String) -> void:
	failures.append(line)
