extends SceneTree
## Headless check of the Settings screen: defaults, save and reload, refused
## duplicates, reset, quality presets, tabs, Server text, title screen opening
## and the docs/settings.md defaults table.
##
##   godot --headless --path game --script res://tests/settings_check.gd
##
## Prints "SETTINGS OK" and exits 0, or lists the failures and exits 1.

const SettingsSelfTest := preload("res://tests/settings_selftest.gd")

var failures: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	await SettingsSelfTest.run(root, _fail)
	if failures.is_empty():
		print("SETTINGS OK")
		quit(0)
		return
	for failure: String in failures:
		printerr("SETTINGS FAIL: " + failure)
	quit(1)


func _fail(line: String) -> void:
	failures.append(line)
