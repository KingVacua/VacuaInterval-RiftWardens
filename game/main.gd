extends Node
## The game entry point.
##
## It reads the progression plan at startup, so a released issue has its chapter
## open before the first menu. The title screen comes first: Play opens the 3D
## world, Settings opens the Settings screen, and Manual opens the in-game
## manual.
##
## START_MARKER is for CI. It prints only when the plan gave at least one open
## chapter, so the check does not name a chapter and a rename cannot break it.

const GameSettings := preload("res://controls/game_settings.gd")
const World3DScene := preload("res://world3d/world_3d.tscn")
const TitleScreenScene := preload("res://title_screen.tscn")
const START_MARKER := "START OK"


func _arg(prefix: String) -> String:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(prefix):
			return arg.trim_prefix(prefix)
	return ""


func _ready() -> void:
	var cli_problem := GameSettings.cli_error(OS.get_cmdline_user_args())
	if not cli_problem.is_empty():
		printerr(cli_problem)
		get_tree().quit(2)
		return
	if OS.get_cmdline_user_args().has("--reset-options"):
		GameSettings.reset_saved_file()
	if not _arg("--connect=").is_empty():
		get_tree().change_scene_to_file("res://server/client.tscn")
		return
	var open: Array = Progression.open_chapters
	print("Unacceptable Online starting. Open chapters: " + ", ".join(open))
	if open.is_empty():
		push_error("progression: no chapter is open. Gate one chapter at 0.")
		return
	print(START_MARKER)
	# The game opens on the title screen. Play adds the 3D world below. The
	# server client is loaded only with --connect= above; solo play stays here.
	var title := TitleScreenScene.instantiate()
	title.play_pressed.connect(_start_world)
	add_child(title)
	var next: String = Progression.next_chapter()
	if next.is_empty():
		print("The game is up to date with the book.")
	else:
		print("Next chapter waits for its issue: " + next)


func _start_world() -> void:
	var title := get_node_or_null("TitleScreen")
	if title != null:
		title.queue_free()
	add_child(World3DScene.instantiate())
