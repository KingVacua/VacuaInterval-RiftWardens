extends SceneTree
## Saves the style sheet sample at both sizes into game/shots/.
##
##   godot --headless --path game --script res://art/save_sample.gd
##
## The picture is made by the Image API, so it needs no display and no renderer.

const Sample := preload("res://art/sample.gd")
const OUT := "res://shots"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	var sample := Sample.new()
	var one := sample.render(1)
	var two := sample.render(2)
	var ok := one.save_png(OUT + "/art-sample.png") == OK
	ok = two.save_png(OUT + "/art-sample-2x.png") == OK and ok
	if not sample.errors.is_empty():
		printerr("ART SAVE: " + str(sample.errors))
		quit(1)
		return
	print(
		"ART SAVED ",
		one.get_width(),
		"x",
		one.get_height(),
		" and ",
		two.get_width(),
		"x",
		two.get_height()
	)
	quit(0 if ok else 1)
