extends SceneTree
## Headless check of the options catalog, save fallback, presets, tabbed panel,
## live UI/graphics/performance application, layout at extra-large text and the
## docs/OPTIONS.md drift check.
##
##   godot --headless --path game --script res://tests/options_check.gd
##
## Prints "OPTIONS OK" and exits 0, or lists the failures and exits 1.

const OptionsSelfTest := preload("res://controls/options_selftest.gd")

var failures: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	await OptionsSelfTest.run(root, _fail)
	if failures.is_empty():
		print("OPTIONS OK")
		quit(0)
		return
	for failure: String in failures:
		printerr("OPTIONS FAIL: " + failure)
	quit(1)


func _fail(line: String) -> void:
	failures.append(line)
