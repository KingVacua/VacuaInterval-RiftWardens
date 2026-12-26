extends SceneTree
## Headless check of the 3D world.
##
##   godot --headless --path game --script res://tests/world3d_check.gd
##
## Prints "WORLD3D OK" and exits 0, or lists the failures and exits 1.

const World3DSelfTest := preload("res://tests/world3d_selftest.gd")

var failures: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	await World3DSelfTest.run(root, _fail)
	if failures.is_empty():
		print("WORLD3D OK")
		quit(0)
		return
	for failure: String in failures:
		printerr("WORLD3D FAIL: " + failure)
	quit(1)


func _fail(line: String) -> void:
	failures.append(line)
