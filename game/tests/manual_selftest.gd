extends RefCounted
## Headless checks for the in-game manual: every action named in the manual
## exists in the input map, every input action appears in the manual, the
## required topics are covered in plain words, the panel is readable and
## scrolls with keyboard, mouse wheel and gamepad, and docs/manual.md matches.

const Controls := preload("res://controls/controls.gd")
const GameSettings := preload("res://controls/game_settings.gd")
const ManualText := preload("res://controls/manual_text.gd")
const ManualScene := preload("res://controls/manual_panel.tscn")


static func run(root: Node, fail: Callable) -> void:
	_test_manual_text_and_docs(fail)
	await _test_manual_panel(root, fail)


static func _temp_path(tag: String) -> String:
	return "user://manual_selftest_" + str(OS.get_process_id()) + "_" + tag + ".json"


static func _remove_file(path: String) -> void:
	for one: String in [path, path + ".bak", path + ".bak.tmp", path + ".tmp"]:
		if FileAccess.file_exists(one):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(one))


static func _action_by_name(name: String) -> String:
	for action: Dictionary in Controls.actions():
		if String(action.get("name", "")) == name:
			return String(action.get("id", ""))
	return ""


static func _test_manual_text_and_docs(fail: Callable) -> void:
	var controls = Controls.new("")
	var plain: String = ManualText.plain_text(controls)
	for phrase: String in [
		"Move",
		"camera",
		"Light strike",
		"Heavy strike",
		"Sweep",
		"reach",
		"open window",
		"straw dummy",
		"sparring post",
		"Melee",
		"Toughness",
		"health",
		"well",
		"waterskin",
		"Pick",
		"bag",
		"chat",
		"Settings",
		"manual",
		"pet house",
		"loyalty",
		"bond",
		"stray",
		"Tame",
		"capture",
		"no trainer in town",
		"way in",
		"rank gate",
		"proof",
		"failed lesson",
		"practice",
		"camera distance",
		"five tiers",
		"Mastery",
		"Skills panel",
		"proof in play",
		"longest gaps",
		"never presses Block or Evade",
		"step aside",
		"take it on the arm",
		"press beats hold",
		"game/fight/awareness.json",
		"Pair Pets",
		"created hybrid animal",
		"made by craft",
		"bloodline depth",
		"deepest parent",
		"bloodline limit",
		"lineage row",
		"another pairing",
		"captive or strayed",
		"pairing cost",
		"game/world/hybrids.json",
		"Speed: time together",
		"Strength: another player's chance",
		"Upkeep: calling it back",
		"Appetite: a smaller appetite",
		"Hardiness: a blow",
		"Focus: the hybrid reads a threat",
		"Maker's ear",
		"Stitched coat",
		"Night eyes",
		"untuned placeholder",
		"Taming has four approaches",
		"Slow approach",
		"Bait and wait",
		"Track and follow",
		"familiar creature or food",
		"wrong approach",
		"bond chance bonus",
		"docs/TAMING.md",
		"The four parts are theory, form, word and feel",
		"The feel part is rare",
		"A failed cast gives a little knowledge",
		"daily limit on failed casts",
		"docs/MAGIC.md",
	]:
		if plain.find(phrase) < 0:
			fail.call("the in-game manual does not cover the topic: " + phrase)
	var doc_path := ProjectSettings.globalize_path("res://").path_join(
		"../docs/manual.md"
	).simplify_path()
	if not FileAccess.file_exists(doc_path):
		fail.call("docs/manual.md is missing")
		return
	var doc := FileAccess.get_file_as_string(doc_path)
	for phrase: String in [
		"Light strike",
		"Heavy strike",
		"Sweep",
		"straw dummy",
		"sparring post",
		"Melee",
		"Toughness",
		"waterskin",
		"Open settings",
		"Open manual",
		"pet house",
		"loyalty",
		"stray",
		"no trainer in town",
		"rank gate",
		"failed lesson",
		"five tiers",
		"Mastery",
		"Skills panel",
		"proof in play",
		"longest gaps",
		"never presses Block or Evade",
		"step aside",
		"take it on the arm",
		"press beats hold",
		"game/fight/awareness.json",
		"Pair Pets",
		"created hybrid animal",
		"made by craft",
		"bloodline depth",
		"deepest parent",
		"bloodline limit",
		"lineage row",
		"another pairing",
		"captive or strayed",
		"pairing cost",
		"game/world/hybrids.json",
		"Speed: time together",
		"Strength: another player's chance",
		"Upkeep: calling it back",
		"Appetite: a smaller appetite",
		"Hardiness: a blow",
		"Focus: the hybrid reads a threat",
		"Maker's ear",
		"Stitched coat",
		"Night eyes",
		"untuned placeholder",
		"Taming has four approaches",
		"Slow approach",
		"Bait and wait",
		"Track and follow",
		"familiar creature or food",
		"wrong approach",
		"bond chance bonus",
		"docs/TAMING.md",
		"The four parts are theory, form, word and feel",
		"The feel part is rare",
		"A failed cast gives a little knowledge",
		"daily limit on failed casts",
		"docs/MAGIC.md",
	]:
		if doc.find(phrase) < 0:
			fail.call("docs/manual.md is missing the manual phrase: " + phrase)
	var start := doc.find("<!-- ACTION_TABLE_START -->")
	var end := doc.find("<!-- ACTION_TABLE_END -->")
	if start < 0 or end <= start:
		fail.call("docs/manual.md has no action table markers")
		return
	var block := doc.substr(start, end - start)
	var named_in_manual: Array = []
	for raw_line: String in block.split("\n"):
		var line := raw_line.strip_edges()
		if not line.begins_with("|"):
			continue
		if line.begins_with("| ---") or line.begins_with("| Action name "):
			continue
		var cells := line.split("|")
		if cells.size() < 5:
			fail.call("docs/manual.md has a malformed action row: " + line)
			continue
		var name := String(cells[1]).strip_edges()
		named_in_manual.append(name)
		var action_id := _action_by_name(name)
		if action_id.is_empty():
			fail.call("the manual names an action that is not in the input map: " + name)
		elif not InputMap.has_action(action_id):
			fail.call("the manual names an action missing from the InputMap: " + name)
	for action: Dictionary in Controls.actions():
		var name := String(action.get("name", ""))
		var action_id := String(action.get("id", ""))
		if not InputMap.has_action(action_id):
			fail.call("an input action is missing from the InputMap: " + action_id)
		if plain.find(name) < 0:
			fail.call("the in-game manual does not list the action: " + name)
		if doc.find(name) < 0:
			fail.call("docs/manual.md does not list the action: " + name)
		if not named_in_manual.has(name):
			fail.call("the manual action table does not list the action: " + name)
	if named_in_manual.size() != Controls.action_ids().size():
		fail.call("the manual action table lists a different number of actions than the input map")


static func _test_manual_panel(root: Node, fail: Callable) -> void:
	var controls_path := _temp_path("controls")
	var settings_path := _temp_path("settings")
	_remove_file(controls_path)
	_remove_file(settings_path)
	var old_size: Vector2i = root.size
	root.size = Vector2i(1280, 720)
	var controls = Controls.new(controls_path)
	var settings = GameSettings.new(settings_path)
	if not is_equal_approx(float(settings.get_value("interface_scale")), 1.0):
		fail.call("the manual check did not start at the default UI scale")
	var panel = ManualScene.instantiate()
	root.add_child(panel)
	panel.setup(controls, settings)
	panel.open()
	for i in 4:
		await root.get_tree().process_frame
	if not panel.is_open():
		fail.call("the manual panel did not open")
	if panel.manual_title().find("manual") < 0:
		fail.call("the manual panel has no plain title: " + panel.manual_title())
	if panel.scroll_container() == null:
		fail.call("the manual panel has no scroll container")
	if panel.close_button() == null or panel.close_button().text != "Close":
		fail.call("the manual panel has no Close button")
	for action: Dictionary in Controls.actions():
		var action_id := String(action.get("id", ""))
		if panel.action_line(action_id) == null:
			fail.call("the manual panel does not list every action: " + action_id)
	var text: String = panel.manual_text()
	if text.length() < 1500:
		fail.call("the manual text is too short to be a useful manual")
	if panel.max_scroll() <= 0:
		fail.call("the manual page does not scroll: content " + str(panel.max_scroll()))
	# Mouse wheel down scrolls.
	panel.scroll_by(-10000.0)
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.pressed = true
	panel._input(wheel)
	if panel.scroll_value() <= 0:
		fail.call("the mouse wheel did not scroll the manual")
	# Keyboard Arrow down scrolls.
	panel.scroll_by(-10000.0)
	var arrow := InputEventKey.new()
	arrow.keycode = KEY_DOWN
	arrow.pressed = true
	panel._input(arrow)
	if panel.scroll_value() <= 0:
		fail.call("the keyboard down arrow did not scroll the manual")
	# Page Down scrolls.
	panel.scroll_by(-10000.0)
	var page := InputEventKey.new()
	page.keycode = KEY_PAGEDOWN
	page.pressed = true
	panel._input(page)
	if panel.scroll_value() <= 0:
		fail.call("Page Down did not scroll the manual")
	# Gamepad D-pad down scrolls.
	panel.scroll_by(-10000.0)
	var dpad := InputEventJoypadButton.new()
	dpad.button_index = JOY_BUTTON_DPAD_DOWN
	dpad.pressed = true
	panel._input(dpad)
	if panel.scroll_value() <= 0:
		fail.call("the gamepad D-pad did not scroll the manual")
	# Gamepad left stick scrolls.
	panel.scroll_by(-10000.0)
	var stick := InputEventJoypadMotion.new()
	stick.axis = JOY_AXIS_LEFT_Y
	stick.axis_value = 1.0
	panel._input(stick)
	if panel.scroll_value() <= 0:
		fail.call("the gamepad left stick did not scroll the manual")
	# Escape closes the manual.
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	panel._input(escape)
	if panel.is_open():
		fail.call("Escape did not close the manual")
	panel.open()
	if not panel.is_open():
		fail.call("the manual did not reopen")
	panel.close_button().pressed.emit()
	if panel.is_open():
		fail.call("the Close button did not close the manual")
	# Readable at default UI scale: body text is at least 15 pixels high.
	var body_size := 0
	for child: Node in panel._content.get_children():
		if child is Label:
			var size := (child as Label).get_theme_font_size("font_size")
			if String(child.name).begins_with("ActionLine_"):
				body_size = size
	if body_size < 15:
		fail.call("the manual action lines are too small at the default UI scale: " + str(body_size))
	panel.queue_free()
	await root.get_tree().process_frame
	root.size = old_size
	_remove_file(controls_path)
	_remove_file(settings_path)
