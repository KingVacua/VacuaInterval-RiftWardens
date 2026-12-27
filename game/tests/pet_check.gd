extends SceneTree
## Standalone headless check for the server-side pet system.
##
##   godot --headless --path game --script res://tests/pet_check.gd
##
## Prints "PET OK" and exits 0, or lists failures and exits 1.

const PetSelfTest := preload("res://tests/pet_selftest.gd")

var failures: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	await PetSelfTest.run(root, Callable(self, "_fail"))
	if failures.is_empty():
		print("PET OK")
		quit(0)
		return
	for failure: String in failures:
		printerr("PET FAIL: " + failure)
	quit(1)


func _fail(line: String) -> void:
	failures.append(line)
