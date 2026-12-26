extends SceneTree
## Standalone headless check for the P28f training yard and skill loop.
##
##   godot --headless --path game --script res://tests/training_check.gd
##
## Prints "TRAINING OK" and exits 0, or lists failures and exits 1.

const TrainingSelfTest := preload("res://tests/training_selftest.gd")

var failures: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	await TrainingSelfTest.run(root, Callable(self, "_fail"))
	if failures.is_empty():
		print("TRAINING OK")
		quit(0)
		return
	for failure: String in failures:
		printerr("TRAINING FAIL: " + failure)
	quit(1)


func _fail(line: String) -> void:
	failures.append(line)
