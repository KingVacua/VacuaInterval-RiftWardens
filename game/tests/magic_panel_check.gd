extends SceneTree
## Standalone headless check for the magic panel.
##
##   godot --headless --path game --script res://tests/magic_panel_check.gd
##
## Prints "MAGIC PANEL OK" and exits 0, or lists failures and exits 1.

const MagicPanelSelfTest := preload("res://tests/magic_panel_selftest.gd")

var failures: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	await MagicPanelSelfTest.run(root, Callable(self, "_fail"))
	if failures.is_empty():
		print("MAGIC PANEL OK")
		quit(0)
		return
	for failure: String in failures:
		printerr("MAGIC PANEL FAIL: " + failure)
	quit(1)


func _fail(line: String) -> void:
	failures.append(line)
