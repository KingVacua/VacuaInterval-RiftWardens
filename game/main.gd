extends Node
## The game entry point.
##
## It reads the progression plan at startup, so a released issue has its chapter
## open before the first menu. Replace the print with the chapter menu when that
## menu exists. The signal is ready for it: Progression.chapters_changed.
##
## START_MARKER is for CI. It prints only when the plan gave at least one open
## chapter, so the check does not name a chapter and a rename cannot break it.

const START_MARKER := "START OK"


func _ready() -> void:
	var open: Array = Progression.open_chapters
	print("Rift Wardens starting. Open chapters: " + ", ".join(open))
	if open.is_empty():
		push_error("progression: no chapter is open. Gate one chapter at 0.")
		return
	print(START_MARKER)
	var next: String = Progression.next_chapter()
	if next.is_empty():
		print("The game is up to date with the book.")
	else:
		print("Next chapter waits for its issue: " + next)
