extends RefCounted
## Headless checks for the P28g Settings screen: defaults for every action,
## saved and reloaded bindings and settings, refused duplicates, reset to
## defaults, quality preset mapping, the four tabs, the Server read-only text,
## the title screen opening, and docs/settings.md drift.

const Controls := preload("res://controls/controls.gd")
const GameSettings := preload("res://controls/game_settings.gd")
const SettingsScreenScene := preload("res://controls/settings_screen.tscn")
const SettingsScreen := preload("res://controls/settings_screen.gd")
const TitleScene := preload("res://title_screen.tscn")
const NetScript := preload("res://server/net.gd")

const REQUIRED_ACTIONS := [
	"move_up",
	"move_down",
	"move_left",
	"move_right",
	"attack",
	"pick",
	"interact",
	"inventory",
	"chat",
	"options",
	"manual",
]


static func run(root: Node, fail: Callable) -> void:
	_test_defaults_for_every_action(fail)
	_test_rebind_round_trip(fail)
	_test_duplicate_refused(fail)
	_test_reset_restores_defaults(fail)
	_test_quality_presets(fail)
	await _test_settings_screen(root, fail)
	await _test_title_screen(root, fail)
	_test_settings_docs(fail)


static func _temp_path(tag: String) -> String:
	return "user://settings_selftest_" + str(OS.get_process_id()) + "_" + tag + ".json"


static func _remove_file(path: String) -> void:
	for one: String in [path, path + ".bak", path + ".bak.tmp", path + ".tmp"]:
		if FileAccess.file_exists(one):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(one))


static func _key_event(code: int) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	return event


static func _pad_event(button: int) -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = true
	return event


static func _test_defaults_for_every_action(fail: Callable) -> void:
	var path := _temp_path("defaults")
	_remove_file(path)
	var manager = Controls.new(path)
	var defaults: Dictionary = Controls.default_bindings()
	var seen: Dictionary = {}
	for action: Dictionary in Controls.actions():
		var action_id := String(action.get("id", ""))
		seen[action_id] = true
		if not InputMap.has_action(action_id):
			fail.call("the Settings input map is missing an action: " + action_id)
		var key_list: Array = defaults.get(action_id, {}).get(Controls.DEVICE_KEYBOARD, [])
		var pad_list: Array = defaults.get(action_id, {}).get(Controls.DEVICE_CONTROLLER, [])
		if key_list.is_empty():
			fail.call("an action has no default key or mouse button: " + action_id)
		if pad_list.is_empty():
			fail.call("an action has no default gamepad button or stick: " + action_id)
		for raw: Variant in key_list:
			if not Controls._is_valid_binding(raw, Controls.DEVICE_KEYBOARD):
				fail.call("an action has an invalid default key binding: " + action_id)
			if Controls.binding_label(raw).is_empty():
				fail.call("an action default key has no plain label: " + action_id)
		for raw: Variant in pad_list:
			if not Controls._is_valid_binding(raw, Controls.DEVICE_CONTROLLER):
				fail.call("an action has an invalid default gamepad binding: " + action_id)
			if Controls.binding_label(raw).is_empty():
				fail.call("an action default gamepad binding has no plain label: " + action_id)
		if InputMap.action_get_events(action_id).is_empty():
			fail.call("an action has no events installed in the InputMap: " + action_id)
		if String(Controls.action_name(action_id)).is_empty():
			fail.call("an action has no menu label: " + action_id)
	for wanted: String in REQUIRED_ACTIONS:
		if not seen.has(wanted):
			fail.call("the input map is missing a required Settings action: " + wanted)
	_remove_file(path)


static func _test_rebind_round_trip(fail: Callable) -> void:
	var controls_path := _temp_path("rebind_controls")
	var settings_path := _temp_path("rebind_settings")
	_remove_file(controls_path)
	_remove_file(settings_path)
	var controls = Controls.new(controls_path)
	if not controls.set_binding(
		"move_up", Controls.DEVICE_KEYBOARD, {"kind": "key", "code": KEY_Z}
	):
		fail.call("a new key binding was refused: " + controls.last_error)
	var controller_ok: bool = controls.set_binding(
		"attack", Controls.DEVICE_CONTROLLER, {"kind": "joy_button", "button": JOY_BUTTON_GUIDE}
	)
	if not controller_ok:
		fail.call("a new gamepad binding was refused: " + controls.last_error)
	var reloaded = Controls.new(controls_path)
	if reloaded.load_status != "loaded":
		fail.call("the saved controls file did not load: " + reloaded.load_status)
	var key_bound: Array = reloaded.get_binding("move_up", Controls.DEVICE_KEYBOARD)
	if key_bound.size() != 1 or int(key_bound[0].get("code", 0)) != KEY_Z:
		fail.call("the rebound key did not round-trip through save and reload")
	var pad_bound: Array = reloaded.get_binding("attack", Controls.DEVICE_CONTROLLER)
	if pad_bound.size() != 1 or int(pad_bound[0].get("button", -1)) != JOY_BUTTON_GUIDE:
		fail.call("the rebound gamepad button did not round-trip through save and reload")
	var found_z := false
	for event: InputEvent in InputMap.action_get_events("move_up"):
		if event is InputEventKey and (event as InputEventKey).keycode == KEY_Z:
			found_z = true
	if not found_z:
		fail.call("the reloaded key was not installed back into the InputMap")
	var settings = GameSettings.new(settings_path)
	settings.set_value("interface_scale", 1.25)
	settings.set_value("window_mode", "borderless_fullscreen")
	settings.set_value("vsync", false)
	settings.set_value("render_distance", "near")
	settings.set_value("quality", "low")
	var settings_again = GameSettings.new(settings_path)
	if not is_equal_approx(float(settings_again.get_value("interface_scale")), 1.25):
		fail.call("the UI scale did not round-trip through save and reload")
	if String(settings_again.get_value("window_mode")) != "borderless_fullscreen":
		fail.call("the window mode did not round-trip through save and reload")
	if bool(settings_again.get_value("vsync")):
		fail.call("vertical sync off did not round-trip through save and reload")
	if String(settings_again.get_value("render_distance")) != "near":
		fail.call("the render distance did not round-trip through save and reload")
	if String(settings_again.get_value("quality")) != "low":
		fail.call("the quality preset did not round-trip through save and reload")
	_remove_file(controls_path)
	_remove_file(settings_path)


static func _test_duplicate_refused(fail: Callable) -> void:
	var path := _temp_path("duplicate")
	_remove_file(path)
	var manager = Controls.new(path)
	if not manager.set_binding(
		"move_up", Controls.DEVICE_KEYBOARD, {"kind": "key", "code": KEY_Z}
	):
		fail.call("could not set the first binding for the duplicate check")
	if manager.set_binding("move_down", Controls.DEVICE_KEYBOARD, {"kind": "key", "code": KEY_Z}):
		fail.call("a duplicate key binding was accepted")
	if manager.last_error.find("Move up") < 0:
		fail.call("a duplicate refusal does not name the action that holds it: " + manager.last_error)
	var down_keys: Array = manager.get_binding("move_down", Controls.DEVICE_KEYBOARD)
	if down_keys.size() != 1 or int(down_keys[0].get("code", 0)) != KEY_S:
		fail.call("a refused duplicate changed the other action")
	if manager.set_binding("attack", Controls.DEVICE_CONTROLLER, {"kind": "joy_button", "button": JOY_BUTTON_Y}):
		fail.call("a duplicate gamepad button was accepted")
	if manager.last_error.find("Pick / click") < 0:
		fail.call("a duplicate gamepad refusal does not name the action: " + manager.last_error)
	var reloaded = Controls.new(path)
	var saved_down: Array = reloaded.get_binding("move_down", Controls.DEVICE_KEYBOARD)
	if saved_down.size() != 1 or int(saved_down[0].get("code", 0)) != KEY_S:
		fail.call("a refused duplicate was written to the save file")
	_remove_file(path)


static func _test_reset_restores_defaults(fail: Callable) -> void:
	var path := _temp_path("reset")
	_remove_file(path)
	var manager = Controls.new(path)
	manager.set_binding("move_up", Controls.DEVICE_KEYBOARD, {"kind": "key", "code": KEY_Z})
	manager.set_binding("attack", Controls.DEVICE_CONTROLLER, {"kind": "joy_button", "button": JOY_BUTTON_GUIDE})
	manager.reset_all()
	var defaults: Dictionary = Controls.default_bindings()
	for action_id: String in Controls.action_ids():
		for device: String in [Controls.DEVICE_KEYBOARD, Controls.DEVICE_CONTROLLER]:
			var now: Array = manager.get_binding(action_id, device)
			var want: Array = defaults[action_id][device]
			if now.size() != want.size():
				fail.call("Reset to defaults did not restore " + action_id + "/" + device)
				continue
			for i in range(now.size()):
				if not Controls.bindings_equal(now[i], want[i]):
					fail.call("Reset to defaults did not restore " + action_id + "/" + device)
	var settings_path := _temp_path("reset_settings")
	_remove_file(settings_path)
	var settings = GameSettings.new(settings_path)
	settings.set_value("interface_scale", 1.5)
	settings.set_value("render_distance", "near")
	settings.set_value("shadows", "off")
	settings.reset_all()
	var defaults_settings: Dictionary = GameSettings.defaults()
	for setting_id: String in GameSettings.ids():
		if not GameSettings._values_equal(
			settings.get_value(setting_id), defaults_settings[setting_id]
		):
			fail.call("Reset to defaults did not restore the setting: " + setting_id)
	_remove_file(path)
	_remove_file(settings_path)


static func _test_quality_presets(fail: Callable) -> void:
	var manager = GameSettings.new("", false)
	var seen_sets: Array = []
	for key: String in ["low", "normal", "high"]:
		var value := String(SettingsScreen.PRESET_VALUES[key])
		if not manager.set_value("quality", value):
			fail.call("quality preset was refused: " + key)
			continue
		if String(manager.get_value("quality")) != value:
			fail.call("quality preset did not stick: " + key)
		var claim: Dictionary = SettingsScreen.QUALITY_CLAIM[key]
		for field: String in claim:
			if not GameSettings._values_equal(manager.get_value(field), claim[field]):
				fail.call(
					"quality preset " + key + " did not set " + field + " to " + str(claim[field])
				)
			var source: Dictionary = GameSettings.PRESETS[value]
			if not GameSettings._values_equal(source.get(field), claim[field]):
				fail.call("the preset table drifted from the claim for " + key + "/" + field)
		seen_sets.append(
			[
				String(manager.get_value("shadows")),
				String(manager.get_value("anti_aliasing")),
				String(manager.get_value("render_distance")),
			]
		)
	# Low, Normal and High each set shadows, anti-aliasing and render distance.
	if seen_sets[0] == seen_sets[1] or seen_sets[1] == seen_sets[2] or seen_sets[0] == seen_sets[2]:
		fail.call("two quality presets map to the same three values: " + str(seen_sets))
	if GameSettings.render_far_distance("near") >= GameSettings.render_far_distance("normal"):
		fail.call("render distance near is not closer than normal")
	if GameSettings.render_far_distance("normal") >= GameSettings.render_far_distance("far"):
		fail.call("render distance normal is not closer than far")
	if GameSettings.msaa_mode("off") == GameSettings.msaa_mode("4x"):
		fail.call("anti-aliasing off and 4x apply the same mode")
	if GameSettings.msaa_mode("2x") == GameSettings.msaa_mode("4x"):
		fail.call("anti-aliasing 2x and 4x apply the same mode")
	# The advanced toggle turns shadows off alone.
	manager.set_value("quality", "high")
	manager.set_value("shadows", "off")
	if String(manager.get_value("shadow" + "s")) != "off":
		fail.call("the shadows toggle did not turn shadows off")
	if String(manager.get_value("anti_aliasing")) != "4x":
		fail.call("turning shadows off alone changed anti-aliasing")
	if String(manager.get_value("render_distance")) != "far":
		fail.call("turning shadows off alone changed render distance")


static func _test_settings_screen(root: Node, fail: Callable) -> void:
	var controls_path := _temp_path("screen_controls")
	var settings_path := _temp_path("screen_settings")
	_remove_file(controls_path)
	_remove_file(settings_path)
	var controls = Controls.new(controls_path)
	var settings = GameSettings.new(settings_path)
	var screen = SettingsScreenScene.instantiate()
	root.add_child(screen)
	screen.setup(controls, settings)
	screen.open("Controls")
	await root.get_tree().process_frame
	if not screen.is_open():
		fail.call("the Settings screen did not open")
	if screen.tabs() != ["Controls", "Display", "Quality", "Server"]:
		fail.call("Settings tabs are not Controls, Display, Quality, Server: " + str(screen.tabs()))
	if screen.active_tab() != "Controls":
		fail.call("the Controls tab is not first by default")
	for tab_name: String in ["Controls", "Display", "Quality", "Server"]:
		if screen.tab_button(tab_name) == null:
			fail.call("no Settings tab button for " + tab_name)
	for action: Dictionary in Controls.actions():
		var action_id := String(action.get("id", ""))
		var row: Button = screen.action_row(action_id)
		if row == null:
			fail.call("the Settings Controls tab has no row for " + action_id)
			continue
		var key_text: String = controls.binding_text(action_id, Controls.DEVICE_KEYBOARD)
		var pad_text: String = controls.binding_text(action_id, Controls.DEVICE_CONTROLLER)
		if not row.text.contains("Key:") or not row.text.contains("Gamepad:"):
			fail.call("a Settings action row does not show both bindings: " + row.text)
		if not key_text.is_empty() and not row.text.contains(key_text):
			fail.call("a Settings row does not show the current key for " + action_id)
		if not pad_text.is_empty() and not row.text.contains(pad_text):
			fail.call("a Settings row does not show the current gamepad button for " + action_id)
	if screen.row_count() != Controls.action_ids().size():
		fail.call("the Settings Controls tab does not show one row per action")
	# Rebind by pressing the row, then the new key.
	screen.begin_rebind("move_up")
	screen._input(_key_event(KEY_Z))
	var up_keys: Array = controls.get_binding("move_up", Controls.DEVICE_KEYBOARD)
	if up_keys.size() != 1 or int(up_keys[0].get("code", 0)) != KEY_Z:
		fail.call("pressing a row then Z did not bind move up")
	if not screen.row_binding_text("move_up").contains("Z"):
		fail.call("the row did not update to show the new key")
	if not FileAccess.file_exists(controls_path):
		fail.call("the Settings screen did not save the new binding")
	if not screen.status_text().contains("Saved"):
		fail.call("the saved status line is missing: " + screen.status_text())
	# Duplicate is refused and the line names the holder.
	screen.begin_rebind("move_down")
	screen._input(_key_event(KEY_Z))
	var down_keys: Array = controls.get_binding("move_down", Controls.DEVICE_KEYBOARD)
	if down_keys.size() != 1 or int(down_keys[0].get("code", 0)) != KEY_S:
		fail.call("the Settings screen accepted a duplicate key")
	if not screen.status_text().contains("Move up"):
		fail.call("the duplicate line does not name the action that holds the key: " + screen.status_text())
	if not screen.status_text().contains("already used"):
		fail.call("the duplicate line is not clear: " + screen.status_text())
	# A gamepad button rebinds the same way.
	screen.begin_rebind("attack")
	screen._input(_pad_event(JOY_BUTTON_Y))
	var attack_pad: Array = controls.get_binding("attack", Controls.DEVICE_CONTROLLER)
	if attack_pad.size() == 1 and int(attack_pad[0].get("button", -1)) == JOY_BUTTON_Y:
		fail.call("the Settings screen accepted a duplicate gamepad button")
	if not screen.status_text().contains("Pick / click"):
		fail.call("the gamepad duplicate line does not name the holder: " + screen.status_text())
	screen.begin_rebind("attack")
	screen._input(_pad_event(JOY_BUTTON_GUIDE))
	attack_pad = controls.get_binding("attack", Controls.DEVICE_CONTROLLER)
	if attack_pad.size() != 1 or int(attack_pad[0].get("button", -1)) != JOY_BUTTON_GUIDE:
		fail.call("pressing a row then a gamepad button did not bind attack")
	# Reset to defaults restores bindings and settings.
	settings.set_value("interface_scale", 1.25)
	if screen.reset_button().text != "Reset to defaults":
		fail.call("the Reset to defaults button is mislabeled: " + screen.reset_button().text)
	screen.reset_button().pressed.emit()
	var defaults: Dictionary = Controls.default_bindings()
	var up_again: Array = controls.get_binding("move_up", Controls.DEVICE_KEYBOARD)
	if up_again.size() != 1 or int(up_again[0].get("code", 0)) != KEY_W:
		fail.call("Reset to defaults did not restore move up")
	if not is_equal_approx(float(settings.get_value("interface_scale")), 1.0):
		fail.call("Reset to defaults did not restore the UI scale")
	# Display tab.
	screen.tab_button("Display").pressed.emit()
	if screen.active_tab() != "Display":
		fail.call("the Display tab button did not switch tabs")
	var scale_slider := screen.setting_control("interface_scale") as HSlider
	if scale_slider == null:
		fail.call("Display has no UI scale slider")
	else:
		if not is_equal_approx(scale_slider.min_value, 0.75) or not is_equal_approx(scale_slider.max_value, 1.5):
			fail.call("the UI scale range is not 75 to 150 percent")
		scale_slider.value = 1.25
		if not is_equal_approx(float(settings.get_value("interface_scale")), 1.25):
			fail.call("moving the UI scale slider did not set interface_scale")
		if screen.setting_value_label("interface_scale").text != "125%":
			fail.call("the UI scale label is not 125%")
	var window_option := screen.setting_control("window_mode") as OptionButton
	if window_option == null or window_option.item_count < 2:
		fail.call("Display has no windowed or fullscreen control")
	else:
		window_option.select(1)
		window_option.item_selected.emit(1)
		if String(settings.get_value("window_mode")) != "borderless_fullscreen":
			fail.call("choosing fullscreen did not set window_mode")
	var vsync_check := screen.setting_control("vsync") as CheckButton
	if vsync_check == null:
		fail.call("Display has no vertical sync control")
	else:
		vsync_check.button_pressed = false
		if bool(settings.get_value("vsync")):
			fail.call("turning vertical sync off did not set the setting")
	var render_option := screen.setting_control("render_distance") as OptionButton
	if render_option == null or render_option.item_count != 3:
		fail.call("Display has no three-step render distance control")
	else:
		render_option.select(0)
		render_option.item_selected.emit(0)
		if String(settings.get_value("render_distance")) != "near":
			fail.call("choosing render distance Near did not set the setting")
	# Quality tab.
	screen.tab_button("Quality").pressed.emit()
	for key: String in ["low", "normal", "high"]:
		if screen.preset_button(key) == null:
			fail.call("Quality has no preset button: " + key)
	if screen.preset_button("normal") != null:
		screen.preset_button("normal").pressed.emit()
		if String(settings.get_value("quality")) != "medium":
			fail.call("the Normal preset button did not apply the normal preset")
		if String(settings.get_value("shadows")) != "low" or String(settings.get_value("anti_aliasing")) != "2x" or String(settings.get_value("render_distance")) != "normal":
			fail.call("the Normal preset button did not set shadows, anti-aliasing and render distance")
		screen.preset_button("high").pressed.emit()
		if String(settings.get_value("quality")) != "high":
			fail.call("the High preset button did not apply the high preset")
	var shadows_toggle = screen.shadows_toggle()
	if shadows_toggle == null:
		fail.call("Quality has no advanced shadows toggle")
	else:
		shadows_toggle.button_pressed = true
		if String(settings.get_value("shadows")) != "off":
			fail.call("the advanced toggle did not turn shadows off")
		if String(settings.get_value("anti_aliasing")) != "4x" or String(settings.get_value("render_distance")) != "far":
			fail.call("the advanced shadows toggle changed anti-aliasing or render distance")
	# Server tab is read only.
	screen.tab_button("Server").pressed.emit()
	var server_text: String = screen.server_text()
	if server_text.find(String(SettingsScreen.SERVER_NAME)) < 0:
		fail.call("the Server tab does not show the server name: " + server_text)
	if server_text.find("Protocol: " + str(int(NetScript.PROTOCOL_VERSION))) < 0:
		fail.call("the Server tab does not show the protocol number: " + server_text)
	for child: Node in screen._tab_panels["Server"].get_children():
		if child is LineEdit or child is OptionButton or child is CheckButton or child is HSlider:
			fail.call("the Server tab has an editable control: " + child.name)
	# The manual opens from Settings.
	screen.open_manual()
	if screen.manual_panel() == null or not screen.manual_panel().is_open():
		fail.call("the Manual button did not open the in-game manual from Settings")
	screen.manual_panel().close()
	screen.close()
	if screen.is_open():
		fail.call("the Settings screen did not close")
	screen.queue_free()
	await root.get_tree().process_frame
	_remove_file(controls_path)
	_remove_file(settings_path)


static func _test_title_screen(root: Node, fail: Callable) -> void:
	var controls_path := _temp_path("title_controls")
	var settings_path := _temp_path("title_settings")
	_remove_file(controls_path)
	_remove_file(settings_path)
	var title = TitleScene.instantiate()
	title.controls_path = controls_path
	title.settings_path = settings_path
	root.add_child(title)
	await root.get_tree().process_frame
	if title.title_text().find("Unacceptable Online") < 0:
		fail.call("the title screen does not show the game name")
	if title.play_button() == null or title.settings_button() == null or title.manual_button() == null:
		fail.call("the title screen is missing its Play, Settings or Manual button")
	title.settings_button().pressed.emit()
	if title.settings_screen() == null or not title.settings_screen().is_open():
		fail.call("the title screen Settings button did not open Settings")
	title.settings_screen().close()
	title.open_manual()
	if title.manual_panel() == null or not title.manual_panel().is_open():
		fail.call("the title screen Manual button did not open the manual")
	title.manual_panel().close()
	title.settings_screen().close()
	# The Settings key and gamepad button open Settings from the title screen.
	title._unhandled_input(_key_event(KEY_O))
	if not title.settings_screen().is_open():
		fail.call("the Settings key did not open Settings from the title screen")
	title.settings_screen().close()
	title._unhandled_input(_pad_event(JOY_BUTTON_START))
	if not title.settings_screen().is_open():
		fail.call("the gamepad Start button did not open Settings from the title screen")
	title.settings_screen().close()
	# The manual has its own key and gamepad button.
	title._unhandled_input(_key_event(KEY_F1))
	if title.manual_panel() == null or not title.manual_panel().is_open():
		fail.call("the manual key did not open the manual from the title screen")
	title.manual_panel().close()
	title.settings_screen().close()
	title._unhandled_input(_pad_event(JOY_BUTTON_MISC1))
	if title.manual_panel() == null or not title.manual_panel().is_open():
		fail.call("the manual gamepad button did not open the manual from the title screen")
	title.queue_free()
	await root.get_tree().process_frame
	_remove_file(controls_path)
	_remove_file(settings_path)


static func _test_settings_docs(fail: Callable) -> void:
	var path := ProjectSettings.globalize_path("res://").path_join(
		"../docs/settings.md"
	).simplify_path()
	if not FileAccess.file_exists(path):
		fail.call("docs/settings.md is missing")
		return
	var text := FileAccess.get_file_as_string(path)
	var start := text.find("<!-- DEFAULTS TABLE START -->")
	var end := text.find("<!-- DEFAULTS TABLE END -->")
	if start < 0 or end <= start:
		fail.call("docs/settings.md has no defaults table markers")
		return
	var block := text.substr(start, end - start)
	var rows: Dictionary = {}
	for raw_line: String in block.split("\n"):
		var line := raw_line.strip_edges()
		if not line.begins_with("|"):
			continue
		if line.begins_with("| ---") or line.begins_with("| Action "):
			continue
		var cells := line.split("|")
		if cells.size() < 6:
			fail.call("docs/settings.md has a malformed defaults row: " + line)
			continue
		var action_id := String(cells[1]).strip_edges().trim_prefix("`").trim_suffix("`")
		var key := String(cells[2]).strip_edges()
		var pad := String(cells[3]).strip_edges()
		var label := String(cells[4]).strip_edges()
		rows[action_id] = {"key": key, "pad": pad, "label": label}
	var defaults: Dictionary = Controls.default_bindings()
	for action: Dictionary in Controls.actions():
		var action_id := String(action.get("id", ""))
		if not rows.has(action_id):
			fail.call("docs/settings.md does not list the action: " + action_id)
			continue
		var key_text := ""
		for raw: Variant in defaults[action_id][Controls.DEVICE_KEYBOARD]:
			if not key_text.is_empty():
				key_text += " / "
			key_text += Controls.binding_label(raw)
		var pad_text := ""
		for raw: Variant in defaults[action_id][Controls.DEVICE_CONTROLLER]:
			if not pad_text.is_empty():
				pad_text += " / "
			pad_text += Controls.binding_label(raw)
		if String(rows[action_id]["key"]) != key_text:
			fail.call("docs/settings.md key drifted for " + action_id)
		if String(rows[action_id]["pad"]) != pad_text:
			fail.call("docs/settings.md gamepad button drifted for " + action_id)
		if String(rows[action_id]["label"]) != Controls.action_name(action_id):
			fail.call("docs/settings.md menu label drifted for " + action_id)
	if rows.size() != Controls.action_ids().size():
		fail.call("docs/settings.md lists a different number of actions than the controls catalog")
