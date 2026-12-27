extends SceneTree
## Standalone headless check for the forge and weapon panel.
##
##   godot --headless --path game --script res://tests/weapon_panel_check.gd
##
## Prints "WEAPON PANEL OK" and exits 0, or lists failures and exits 1.

const WeaponPanelSelfTest := preload("res://tests/weapon_panel_selftest.gd")

var failures: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	await WeaponPanelSelfTest.run(root, Callable(self, "_fail"))
	if failures.is_empty():
		print("WEAPON PANEL OK")
		quit(0)
		return
	for failure: String in failures:
		printerr("WEAPON PANEL FAIL: " + failure)
	quit(1)


func _fail(line: String) -> void:
	failures.append(line)
