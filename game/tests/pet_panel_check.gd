extends SceneTree
## Standalone headless check for the pet panel.
##
##   godot --headless --path game --script res://tests/pet_panel_check.gd
##
## Prints "PET PANEL OK" and exits 0, or lists failures and exits 1.

const PetPanelSelfTest := preload("res://tests/pet_panel_selftest.gd")

var failures: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	await PetPanelSelfTest.run(root, Callable(self, "_fail"))
	if failures.is_empty():
		print("PET PANEL OK")
		quit(0)
		return
	for failure: String in failures:
		printerr("PET PANEL FAIL: " + failure)
	quit(1)


func _fail(line: String) -> void:
	failures.append(line)
