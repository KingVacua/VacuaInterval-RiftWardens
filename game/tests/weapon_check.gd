extends SceneTree
## Standalone headless check for the server-side weapon system.
##
##   godot --headless --path game --script res://tests/weapon_check.gd
##
## Prints "WEAPON OK" and exits 0, or lists failures and exits 1.

const WeaponSelfTest := preload("res://tests/weapon_selftest.gd")

var failures: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	await WeaponSelfTest.run(root, Callable(self, "_fail"))
	if failures.is_empty():
		print("WEAPON OK")
		quit(0)
		return
	for failure: String in failures:
		printerr("WEAPON FAIL: " + failure)
	quit(1)


func _fail(line: String) -> void:
	failures.append(line)
