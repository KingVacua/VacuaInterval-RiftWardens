extends RefCounted
# gdlint: disable=max-file-lines
## The headless options checks. They cover the settings catalog, save/load and
## fallback, presets, the tabbed panel, live HUD/fight/chapter styling, map
## zoom, client performance settings, the 1280 x 720 extra-large layout and the
## docs/OPTIONS.md drift check. options_check.gd and world_check.gd both run
## this one suite.

const GameSettings := preload("res://controls/game_settings.gd")
const UiStyle := preload("res://controls/ui_style.gd")
const Controls := preload("res://controls/controls.gd")
const OptionsScene := preload("res://controls/options_panel.tscn")
const ClientScene := preload("res://server/client.tscn")
const TownScene := preload("res://world/town.tscn")
const ChapterRunnerScene := preload("res://chapters/chapter_runner.tscn")
const FightViewScene := preload("res://fight/fight_view.tscn")
const FightDraw := preload("res://fight/fight_draw.gd")
const Fight := preload("res://fight/fight.gd")
const Rules := preload("res://rpg/rules.gd")
const Skills := preload("res://rpg/skills.gd")
const CameraRig := preload("res://world/camera_rig.gd")
const MapLoader := preload("res://world/map.gd")


static func run(root: Node, fail: Callable) -> void:
	_test_defaults_and_catalog(fail)
	_test_save_reload_reset_and_fallbacks(fail)
	_test_settings_hardening(fail)
	_test_camera_settings_and_occlusion(fail)
	_test_map_depth_and_occlusion(fail)
	_test_camera_sharpness_and_zoom(fail)
	_test_presets_and_custom(fail)
	_test_engine_info_text(fail)
	_test_cpu_settings_never_touch_server_tick(fail)
	_test_panel_tabs_controls_and_reset(root, fail)
	await _test_live_ui_and_fight_labels(root, fail)
	await _test_colorblind_marks(root, fail)
	await _test_town_zoom_changes_drawn_area(root, fail)
	await _test_chapter_screen_style(root, fail)
	_test_manual_lists_every_setting(fail)
	await _test_extra_large_layout_on_1280x720(root, fail)


static func _temp_path(tag: String) -> String:
	return "user://options_selftest_" + str(OS.get_process_id()) + "_" + tag + ".json"


static func _remove_file(path: String) -> void:
	for one: String in [path, path + ".bak", path + ".bak.tmp", path + ".tmp"]:
		if FileAccess.file_exists(one):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(one))


static func _plain_line(text: String) -> bool:
	return (
		not text.strip_edges().is_empty()
		and not text.contains("\n")
		and not text.contains("\r")
	)


static func _notes_text(notes: Array) -> String:
	var joined := ""
	for raw: Variant in notes:
		if not joined.is_empty():
			joined += " | "
		joined += String(raw)
	return joined


static func _test_settings_hardening(fail: Callable) -> void:
	var path := _temp_path("harden")
	_remove_file(path)
	var missing = _manager(path)
	if missing.load_status != "missing" or not missing.load_notes.is_empty():
		fail.call("hardening: missing options file did not start clean and quiet")
	_write_text(path, "")
	var empty = _manager(path)
	if empty.load_status != "broken" or empty.get_value("text_size") != "normal":
		fail.call("hardening: empty options file did not fall back to defaults")
	_write_text(path, "[1, 2, 3]")
	var wrong_shape = _manager(path)
	if wrong_shape.load_status != "broken" or wrong_shape.get_value("quality") != "high":
		fail.call("hardening: wrong-shape options file did not fall back to defaults")
	var huge_text := (
		"{\"version\": 1, \"values\": {\"text_size\": \"large\"}, \"pad\": \""
		+ "x".repeat(GameSettings.MAX_SAVE_BYTES + 1)
		+ "\"}"
	)
	_write_text(path, huge_text)
	var huge = _manager(path)
	if huge.load_status != "broken" or huge.get_value("text_size") != "normal":
		fail.call("hardening: huge options file did not fall back to defaults")
	var hostile := JSON.stringify(
		{
			"version": 1,
			"values": {
				"text_size": "huge",
				"high_contrast": "yes",
				"view_zoom": 99,
				"interface_scale": {"x": 3},
				"evil\nkey": true,
			}
		}
	)
	_write_text(path, hostile)
	var named = _manager(path)
	if named.load_status != "loaded":
		fail.call("hardening: a file with bad fields was not loaded as partial: " + named.load_status)
	if named.get_value("text_size") != "normal" or bool(named.get_value("high_contrast")):
		fail.call("hardening: bad choice or bool did not fall back to default")
	if not is_equal_approx(float(named.get_value("view_zoom")), 1.0):
		fail.call("hardening: out-of-range zoom did not fall back to default")
	if not is_equal_approx(float(named.get_value("interface_scale")), 1.0):
		fail.call("hardening: wrong-type interface scale did not fall back to default")
	var notes := _notes_text(named.load_notes)
	for needed: String in ["text_size", "high_contrast", "view_zoom", "interface_scale"]:
		if not notes.contains(needed):
			fail.call("hardening: bad setting was dropped without a note naming " + needed)
	for note: Variant in named.load_notes:
		if not _plain_line(String(note)):
			fail.call("hardening: load note is not one plain line: " + str(note))
	if notes.contains("evil\nkey"):
		fail.call("hardening: a bad key put a newline in the load notes")
	# Partial file: every absent setting gets its safe default.
	_write_text(path, JSON.stringify({"version": 1, "values": {"text_size": "large"}}))
	var partial = _manager(path)
	if partial.load_status != "loaded" or partial.get_value("text_size") != "large":
		fail.call("hardening: valid partial file did not load its valid value")
	for row: Dictionary in GameSettings.definitions():
		var setting_id := String(row.get("id", ""))
		if setting_id == "text_size":
			continue
		if partial.get_value(setting_id) != row.get("default", null):
			fail.call("hardening: absent setting did not use its default: " + setting_id)
	# A save keeps a good backup, recovers it, and never grows past the cap.
	var save_path := _temp_path("harden_save")
	_remove_file(save_path)
	var saver = _manager(save_path)
	if not saver.set_value("text_size", "large") or not saver.set_value("view_zoom", 1.25):
		fail.call("hardening: valid save for backup test failed")
	var first_text := FileAccess.get_file_as_string(save_path)
	if first_text.to_utf8_buffer().size() > GameSettings.MAX_SAVE_BYTES:
		fail.call("hardening: options save grew past the cap")
	if not FileAccess.file_exists(save_path + ".bak"):
		fail.call("hardening: first save made no backup")
	if FileAccess.file_exists(save_path + ".tmp") or FileAccess.file_exists(save_path + ".bak.tmp"):
		fail.call("hardening: a good save left a temporary file")
	var backup_doc: Variant = JSON.parse_string(FileAccess.get_file_as_string(save_path + ".bak"))
	if typeof(backup_doc) != TYPE_DICTIONARY:
		fail.call("hardening: options backup is not valid JSON")
	if not saver.set_value("text_size", "small"):
		fail.call("hardening: second valid save failed")
	var previous = _manager(save_path + ".bak")
	if previous.load_status != "loaded" or previous.get_value("text_size") != "large":
		fail.call("hardening: backup did not keep the previous good values")
	# Corrupt main with a good backup recovers and keeps the backup.
	_write_text(save_path, "{ not json")
	var recovered = _manager(save_path)
	if recovered.load_status != "recovered":
		fail.call("hardening: corrupt options main did not recover from backup: " + recovered.load_status)
	if recovered.get_value("text_size") != "large":
		fail.call("hardening: recovered options did not use backup values")
	if not _notes_text(recovered.load_notes).contains("backup"):
		fail.call("hardening: backup recovery was not named in one plain note")
	for note: Variant in recovered.load_notes:
		if not _plain_line(String(note)):
			fail.call("hardening: recovery note is not one plain line: " + str(note))
	var kept_backup := FileAccess.get_file_as_string(save_path + ".bak")
	if not recovered.set_value("text_size", "extra_large"):
		fail.call("hardening: save over a corrupt main failed")
	if FileAccess.get_file_as_string(save_path + ".bak") != kept_backup:
		fail.call("hardening: save over a corrupt main replaced the good backup")
	var repaired = _manager(save_path)
	if repaired.load_status != "loaded" or repaired.get_value("text_size") != "extra_large":
		fail.call("hardening: repaired options did not reload cleanly: " + repaired.load_status)
	# Reset removes the main, backup, and temporary files.
	_write_text(save_path + ".tmp", "junk")
	GameSettings.reset_saved_file(save_path)
	for one: String in [save_path, save_path + ".bak", save_path + ".tmp", save_path + ".bak.tmp"]:
		if FileAccess.file_exists(one):
			fail.call("hardening: reset_saved_file left a side file behind")
	_remove_file(save_path)
	_write_text(save_path, "{ bad")
	var no_backup = _manager(save_path)
	if no_backup.load_status != "broken" or no_backup.get_value("text_size") != "normal":
		fail.call("hardening: corrupt file without backup did not fall back to defaults")
	_remove_file(save_path)
	# Unknown padded keys and hostile values cannot grow the saved file.
	var grow_path := _temp_path("harden_grow")
	_remove_file(grow_path)
	var bounded = _manager(grow_path, false)
	bounded.values["unknown_pad"] = "x".repeat(GameSettings.MAX_SAVE_BYTES + 100)
	bounded.values["view_zoom"] = 99
	bounded.save_enabled = true
	if not bounded.save_to_disk():
		fail.call("hardening: save with an unknown padded key failed instead of dropping it")
	elif FileAccess.get_file_as_string(grow_path).to_utf8_buffer().size() > GameSettings.MAX_SAVE_BYTES:
		fail.call("hardening: padded unknown key grew the saved options file")
	elif FileAccess.get_file_as_string(grow_path).contains("unknown_pad"):
		fail.call("hardening: an unknown setting key was saved")
	var grown = _manager(grow_path)
	if grown.load_status != "loaded" or not is_equal_approx(float(grown.get_value("view_zoom")), 1.0):
		fail.call("hardening: saved hostile value was not cleaned on reload")
	_remove_file(grow_path)
	# A failed atomic write returns false with one plain line and no crash.
	var bad_path := "user://options_selftest_missing_" + str(OS.get_process_id()) + "/options.json"
	var unwritable = _manager(bad_path, false)
	unwritable.save_enabled = true
	if unwritable.save_to_disk():
		fail.call("hardening: save into a missing folder succeeded")
	if not _plain_line(unwritable.last_error):
		fail.call("hardening: failed save did not set one plain error line: " + unwritable.last_error)
	# A failed atomic save over a good file keeps the good main and backup.
	var atomic_path := _temp_path("harden_atomic")
	_remove_file(atomic_path)
	var atomic = _manager(atomic_path)
	atomic.set_value("text_size", "large")
	var old_main := FileAccess.get_file_as_string(atomic_path)
	var old_backup := FileAccess.get_file_as_string(atomic_path + ".bak")
	DirAccess.make_dir_absolute(ProjectSettings.globalize_path(atomic_path + ".tmp"))
	atomic.values["text_size"] = "small"
	if atomic.save_to_disk():
		fail.call("hardening: save over a blocked temp path succeeded")
	if not _plain_line(atomic.last_error):
		fail.call("hardening: blocked save did not set one plain line: " + atomic.last_error)
	if FileAccess.get_file_as_string(atomic_path) != old_main:
		fail.call("hardening: failed save changed the good options main")
	if FileAccess.get_file_as_string(atomic_path + ".bak") != old_backup:
		fail.call("hardening: failed save changed the good options backup")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(atomic_path + ".tmp"))
	# Tampered in-memory values are dropped by get_value and did not escape limits.
	atomic.values["view_zoom"] = 999
	atomic.values["window_size"] = "99999x99999"
	if not is_equal_approx(float(atomic.get_value("view_zoom")), 1.0):
		fail.call("hardening: tampered zoom in memory was not dropped by get_value")
	if String(atomic.get_value("window_size")) != "1280x720":
		fail.call("hardening: tampered window size in memory was not dropped by get_value")
	_remove_file(atomic_path)
	# Display and view limits stay in safe ranges.
	if GameSettings._parse_window_size("99999x99999") != GameSettings.MAX_WINDOW_SIZE:
		fail.call("hardening: huge window size was not clamped to the safe maximum")
	if GameSettings._parse_window_size("1x1") != GameSettings.MIN_WINDOW_SIZE:
		fail.call("hardening: tiny window size was not clamped to the safe minimum")
	if GameSettings._parse_window_size("bad") != Vector2i.ZERO:
		fail.call("hardening: bad window size did not return zero")
	var view := GameSettings.definition("view_zoom")
	if float(view.get("min", 0.0)) < 0.75 or float(view.get("max", 0.0)) > 1.5:
		fail.call("hardening: view zoom limits left the safe 0.75 to 1.5 range")
	var bad_args = _manager("", false)
	for entry: Array in [
		["no_such_setting", 1],
		["text_size", "huge"],
		["high_contrast", "yes"],
		["view_zoom", "wide"],
		["view_zoom", NAN],
		["view_zoom", INF],
		["view_zoom", 9.0],
		["window_size", "99999x99999"],
	]:
		var before: Variant = bad_args.get_value(entry[0])
		if bad_args.set_value(entry[0], entry[1]):
			fail.call("hardening: bad argument was accepted: " + String(entry[0]) + " " + str(entry[1]))
		if not _plain_line(bad_args.last_error):
			fail.call("hardening: bad argument did not set one plain line: " + bad_args.last_error)
		if before != null and bad_args.get_value(entry[0]) != before:
			fail.call("hardening: bad argument changed the setting: " + String(entry[0]))
	bad_args.reset_setting("no_such_setting")
	if not _plain_line(bad_args.last_error):
		fail.call("hardening: unknown reset did not set one plain line: " + bad_args.last_error)
	if bad_args.set_value("text_size", "large") and not bad_args.last_error.is_empty():
		fail.call("hardening: a good set_value left an error line")
	var cli_line := GameSettings.cli_error(["--reset-options=bad"])
	if not _plain_line(cli_line) or GameSettings.cli_error([]) != "":
		fail.call("hardening: bad CLI argument did not return one plain line: " + cli_line)
	_remove_file(path)
	_remove_file(save_path)
	_remove_file(grow_path)


static func _write_text(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file != null:
		file.store_string(text)
		file.close()


static func _manager(path: String, enabled := true):
	return GameSettings.new(path, enabled)


static func _test_defaults_and_catalog(fail: Callable) -> void:
	var defs: Array = GameSettings.definitions()
	var seen: Array = []
	for row: Dictionary in defs:
		var setting_id := String(row.get("id", ""))
		if setting_id.is_empty() or seen.has(setting_id):
			fail.call("a setting has no key or repeats a key: " + setting_id)
		seen.append(setting_id)
		if String(row.get("name", "")).strip_edges().is_empty():
			fail.call("a setting has no plain name: " + setting_id)
		if String(row.get("description", "")).strip_edges().is_empty():
			fail.call("a setting has no plain description: " + setting_id)
		if not GameSettings.TABS.has(String(row.get("tab", ""))):
			fail.call("a setting has no options tab: " + setting_id)
		if String(row.get("tab", "")) == "Controls":
			fail.call("a setting is on the Controls tab: " + setting_id)
		var default_value: Variant = row.get("default", null)
		if not GameSettings.is_valid_value(setting_id, default_value):
			fail.call("a setting default is outside its allowed range: " + setting_id)
		if not GameSettings.value_label(setting_id, default_value).is_empty():
			pass
		else:
			fail.call("a setting default has no plain label: " + setting_id)
		if String(row.get("type", "")) == "choice":
			var choices: Array = row.get("choices", [])
			if choices.size() < 2:
				fail.call("a choice setting has fewer than two choices: " + setting_id)
			for raw: Variant in choices:
				if not GameSettings.is_valid_value(setting_id, raw):
					fail.call("a choice is not allowed: " + setting_id + " " + str(raw))
		if String(row.get("type", "")) == "range":
			var low := float(row.get("min", 0.0))
			var high := float(row.get("max", 0.0))
			if low >= high:
				fail.call("a range has min not below max: " + setting_id)
			if float(row.get("step", 0.0)) <= 0.0:
				fail.call("a range has no positive step: " + setting_id)
	var defaults: Dictionary = GameSettings.defaults()
	if defaults.size() != defs.size():
		fail.call("defaults do not cover the full catalog")
	for tab_name: String in GameSettings.TABS:
		if tab_name != "Controls":
			var any := false
			for row: Dictionary in defs:
				if String(row.get("tab", "")) == tab_name:
					any = true
			if not any:
				fail.call("an options tab has no settings: " + tab_name)


static func _test_save_reload_reset_and_fallbacks(fail: Callable) -> void:
	var path := _temp_path("save")
	_remove_file(path)
	var manager = _manager(path)
	if manager.load_status != "missing":
		fail.call("missing options file did not report missing: " + manager.load_status)
	for row: Dictionary in GameSettings.definitions():
		var setting_id := String(row.get("id", ""))
		if manager.get_value(setting_id) != row.get("default", null):
			fail.call("missing options file did not use the default for " + setting_id)
	var changed := {
		"text_size": "extra_large",
		"interface_scale": 1.25,
		"high_contrast": true,
		"reduce_motion": true,
		"colorblind_safe": true,
		"window_mode": "borderless_fullscreen",
		"window_size": "1600x900",
		"vsync": false,
		"fps_cap": "60",
		"view_zoom": 1.35,
		"quality": "low",
		"background_behavior": "lower_background",
		"performance_readout": true,
	}
	for setting_id: String in changed:
		if not manager.set_value(setting_id, changed[setting_id]):
			fail.call("saving a valid value failed: " + setting_id)
	if not FileAccess.file_exists(path):
		fail.call("the options file was not saved")
		return
	var loaded = _manager(path)
	if loaded.load_status != "loaded":
		fail.call("a saved options file did not load: " + loaded.load_status)
	for setting_id: String in changed:
		if not GameSettings._values_equal(loaded.get_value(setting_id), changed[setting_id]):
			fail.call(
				"a saved setting did not reload: " + setting_id + " got " + str(loaded.get_value(setting_id))
			)
	# Reset one row restores only that setting and saves it.
	loaded.reset_setting("text_size")
	if loaded.get_value("text_size") != "normal":
		fail.call("reset one did not restore text size")
	var after_one = _manager(path)
	if after_one.get_value("text_size") != "normal" or not bool(after_one.get_value("high_contrast")):
		fail.call("reset one did not save only the one setting")
	# Reset all restores every setting and saves the defaults.
	after_one.reset_all()
	for row: Dictionary in GameSettings.definitions():
		var setting_id := String(row.get("id", ""))
		if after_one.get_value(setting_id) != row.get("default", null):
			fail.call("reset all did not restore " + setting_id)
	var after_all = _manager(path)
	if after_all.get_value("quality") != "high" or bool(after_all.get_value("high_contrast")):
		fail.call("reset all did not save defaults")
	# Broken, wrong-shape, old and partially bad files fall back without a crash.
	_remove_file(path)
	_write_text(path, "{ not json")
	var broken = _manager(path)
	if broken.load_status != "broken":
		fail.call("broken JSON was not reported broken: " + broken.load_status)
	if broken.get_value("text_size") != "normal":
		fail.call("broken JSON did not fall back to defaults")
	_write_text(path, "[1, 2, 3]")
	var wrong_shape = _manager(path)
	if wrong_shape.get_value("quality") != "high":
		fail.call("wrong-shape JSON did not fall back to defaults")
	_write_text(path, JSON.stringify({"version": 0, "values": {"text_size": "large"}}))
	var old = _manager(path)
	if old.load_status != "old" or old.get_value("text_size") != "normal":
		fail.call("old version did not fall back to defaults: " + old.load_status)
	var partial := JSON.stringify(
		{
			"version": 1,
			"values": {
				"text_size": "large",
				"view_zoom": 99,
				"high_contrast": "yes",
				"unknown_key": true,
			},
		}
	)
	_write_text(path, partial)
	var mixed = _manager(path)
	if mixed.load_status != "loaded":
		fail.call("a version 1 file with one bad field was rejected: " + mixed.load_status)
	if mixed.get_value("text_size") != "large":
		fail.call("a valid value in a partial file did not load")
	if mixed.get_value("view_zoom") != 1.0 or bool(mixed.get_value("high_contrast")):
		fail.call("invalid values in a partial file did not fall back to defaults")
	if not mixed.set_value("text_size", "normal"):
		fail.call("normalizing a partial file value failed")
	if mixed.set_value("view_zoom", 9.0) or mixed.set_value("text_size", "huge"):
		fail.call("an out-of-range or unknown choice was accepted")
	# Huge or hostile files fall back to defaults without a crash.
	_remove_file(path)
	_write_text(path, "{\"version\": 1, \"values\": {\"text_size\": \"large\"}, \"pad\": \"" + "x".repeat(GameSettings.MAX_SAVE_BYTES + 1) + "\"}")
	var huge = _manager(path)
	if huge.load_status != "broken":
		fail.call("a huge options file was not reported broken: " + huge.load_status)
	if huge.get_value("text_size") != "normal":
		fail.call("a huge options file did not fall back to defaults")
	_write_text(path, "{\"version\": 1e300, \"values\": {\"text_size\": \"large\"}}")
	var wild_version = _manager(path)
	if wild_version.load_status == "loaded" or wild_version.get_value("text_size") != "normal":
		fail.call("a huge version number was accepted: " + wild_version.load_status)
	# Saving is atomic: a clean save leaves no temporary file behind.
	_write_text(path, "{ not json")
	var repaired = _manager(path)
	if repaired.load_status != "broken" or not repaired.set_value("text_size", "large"):
		fail.call("a broken options file could not be repaired by a save")
	if FileAccess.file_exists(path + ".tmp"):
		fail.call("an options save left a temporary file behind")
	var reloaded = _manager(path)
	if reloaded.load_status != "loaded" or reloaded.get_value("text_size") != "large":
		fail.call("an options save after a broken file did not reload cleanly: " + reloaded.load_status)
	# Hostile UI style values fall back safely instead of failing a conversion.
	if UiStyle.interface_scale({"interface_scale": {"x": 1}}) != 1.0:
		fail.call("a dictionary interface scale did not fall back to 1.0")
	if UiStyle.interface_scale({"interface_scale": "wide"}) != 1.0:
		fail.call("a text interface scale did not fall back to 1.0")
	if UiStyle.interface_scale({"interface_scale": NAN}) != 1.0 or UiStyle.interface_scale({"interface_scale": 9.0}) != 1.5:
		fail.call("a non-finite or huge interface scale was not bounded")
	if UiStyle.text_size_multiplier({"text_size": {"x": 1}}) != 1.0:
		fail.call("a dictionary text size did not fall back to 1.0")
	# The command-line reset helper deletes the save file.
	if not GameSettings.reset_saved_file(path) or FileAccess.file_exists(path):
		fail.call("reset_saved_file did not remove the saved options")
	_remove_file(path)


static func _test_camera_settings_and_occlusion(fail: Callable) -> void:
	if not is_equal_approx(CameraRig.DISTANCE_MIN, 6.0):
		fail.call("camera min distance is not 6")
	if not is_equal_approx(CameraRig.DISTANCE_MAX, 20.0):
		fail.call("camera max distance is not 20")
	if not is_equal_approx(CameraRig.clamp_distance(2.0), 6.0):
		fail.call("camera distance 2 was not clamped to 6")
	if not is_equal_approx(CameraRig.clamp_distance(99.0), 20.0):
		fail.call("camera distance 99 was not clamped to 20")
	if not is_equal_approx(CameraRig.clamp_distance(NAN), CameraRig.DISTANCE_DEFAULT):
		fail.call("camera distance NAN did not fall back to default")
	if String(CameraRig.clamp_pitch("low")) != "low" or String(CameraRig.clamp_pitch("high")) != "high":
		fail.call("camera pitch did not keep its two fixed angles")
	if String(CameraRig.clamp_pitch("sideways")) != CameraRig.PITCH_DEFAULT:
		fail.call("bad camera pitch did not fall back to default")
	if String(CameraRig.clamp_pitch(10.0)) != "low" or String(CameraRig.clamp_pitch(80.0)) != "high":
		fail.call("numeric camera pitch was not clamped to a fixed angle")
	if is_equal_approx(CameraRig.pitch_degrees("low"), CameraRig.pitch_degrees("high")):
		fail.call("the two camera pitch angles are the same")
	var manager = _manager("", false)
	if not is_equal_approx(float(manager.get_value("camera_distance")), CameraRig.DISTANCE_DEFAULT):
		fail.call("camera_distance default is not the camera default")
	if String(manager.get_value("camera_pitch")) != CameraRig.PITCH_DEFAULT:
		fail.call("camera_pitch default is not the camera default")
	var view := Vector2(640.0, 360.0)
	var map_size := Vector2i(40, 30)
	for raw: Variant in [Vector2(0, 0), Vector2(39, 29), Vector2(16, 14), Vector2(0.01, 29.0)]:
		var player_pos: Vector2 = raw
		var origin := CameraRig.follow_origin(player_pos, 32.0, view, map_size)
		if origin != origin.floor():
			fail.call("follow camera origin is not pixel-snapped: " + str(origin))
		var on_screen := (player_pos + Vector2(0.5, 0.5)) * 32.0 + origin
		if on_screen.x < -0.01 or on_screen.y < -0.01 or on_screen.x > view.x + 0.01 or on_screen.y > view.y + 0.01:
			fail.call("follow camera did not keep the player in view: " + str(on_screen))
	var edge_a := CameraRig.follow_origin(Vector2(16.999, 14.5), 32.0, view, map_size)
	var edge_b := CameraRig.follow_origin(Vector2(17.001, 14.5), 32.0, view, map_size)
	if absi(int(edge_a.x) - int(edge_b.x)) > 1 or absi(int(edge_a.y) - int(edge_b.y)) > 0:
		fail.call("follow camera jitters at a tile edge: " + str(edge_a) + " vs " + str(edge_b))
	var wall := Vector2i(5, 5)
	var player_at := Vector2(5, 4)
	var cases := [
		[Vector2(5, 7), [wall]],
		[Vector2(5, 2), []],
		[Vector2(7, 5), []],
		[Vector2(3, 5), []],
	]
	for raw_case: Variant in cases:
		var case: Array = raw_case
		var camera_pos: Vector2 = case[0]
		var want: Array = case[1]
		var got: Array = CameraRig.occluded_tiles(camera_pos, player_at, [wall])
		if got.size() != want.size():
			fail.call("occlusion from " + str(camera_pos) + " returned " + str(got))
		elif not want.is_empty() and got[0] != wall:
			fail.call("occlusion did not hide the one wall from " + str(camera_pos))
	var path := _temp_path("camera")
	_remove_file(path)
	var saver = _manager(path)
	if not saver.set_value("camera_distance", 18) or not saver.set_value("camera_pitch", "high"):
		fail.call("valid camera settings were refused")
	var restored = _manager(path)
	if restored.load_status != "loaded":
		fail.call("camera settings did not save and load: " + restored.load_status)
	if not is_equal_approx(float(restored.get_value("camera_distance")), 18.0):
		fail.call("camera distance did not survive save and load")
	if String(restored.get_value("camera_pitch")) != "high":
		fail.call("camera pitch did not survive save and load")
	_write_text(path, JSON.stringify({"version": 1, "values": {"camera_distance": 99, "camera_pitch": "upside_down"}}))
	var bad = _manager(path)
	if bad.load_status != "loaded":
		fail.call("a file with bad camera values was not loaded as partial: " + bad.load_status)
	if not is_equal_approx(float(bad.get_value("camera_distance")), CameraRig.DISTANCE_DEFAULT):
		fail.call("bad camera distance did not fall back to default")
	if String(bad.get_value("camera_pitch")) != CameraRig.PITCH_DEFAULT:
		fail.call("bad camera pitch did not fall back to default")
	var notes := _notes_text(bad.load_notes)
	if not notes.contains("camera_distance") or not notes.contains("camera_pitch"):
		fail.call("bad camera value fallback did not name the setting in one plain line")
	if bad.load_notes.size() != 2:
		fail.call("bad camera values did not each get one plain fallback line: " + str(bad.load_notes))
	for note: Variant in bad.load_notes:
		if not _plain_line(String(note)):
			fail.call("camera fallback note is not one plain line: " + str(note))
	_remove_file(path)


static func _test_map_depth_and_occlusion(fail: Callable) -> void:
	var map = MapLoader.new()
	if not map.load_file("res://world/maps/town.txt"):
		fail.call("the town map with depth fields did not load: " + str(map.errors))
		return
	for tile_name: String in ["wall", "wall_top", "roof", "tree"]:
		if not map.tile_heights.has(tile_name):
			fail.call("the town map has no height field for " + tile_name)
		elif int(map.tile_heights.get(tile_name, 0)) <= 0:
			fail.call("the town map height for " + tile_name + " is not above zero")
	if map.count("roof") == 0 or map.count("tree") == 0:
		fail.call("the town map has no roof or tree tiles for occlusion")
	var tall_cells := 0
	for y in map.height:
		for x in map.width:
			var cell_name: String = map.tile_at(x, y)
			if ["wall", "wall_top", "roof", "tree"].has(cell_name):
				tall_cells += 1
	if map.occluders.size() != tall_cells:
		fail.call("the town map occluders do not match its tall cells: " + str(map.occluders.size()) + " vs " + str(tall_cells))
	for raw: Variant in map.occluders:
		var entry: Dictionary = raw
		var x := int(entry.get("x", -1))
		var y := int(entry.get("y", -1))
		var tile_name: String = map.tile_at(x, y)
		if not ["wall", "wall_top", "roof", "tree"].has(tile_name):
			fail.call("a town occluder is not on a tall tile: " + str(entry))
		if int(entry.get("height", 0)) <= 0 or int(entry.get("height", 0)) != int(map.tile_heights.get(tile_name, -1)):
			fail.call("a town occluder has the wrong height: " + str(entry))
		if map.walkable(x, y):
			fail.call("a town occluder stands on a walkable tile: " + str(x) + "," + str(y))
	# The depth data keeps the old town walkable set, doors, rest and gate.
	var walkable_count := 0
	for y in map.height:
		for x in map.width:
			if map.walkable(x, y):
				walkable_count += 1
	if walkable_count != 1043:
		fail.call("the town walkable tile count changed: " + str(walkable_count))
	if map.tile_at(9, 10) != "door" or map.tile_at(29, 10) != "door":
		fail.call("the town door tiles changed")
	if map.rest != Vector2i(14, 14) or map.gate != Vector2i(19, 29) or map.mark != Vector2i(16, 13):
		fail.call("the town service tiles changed")
	# A real wall, a real roof and a real tree hide the player from the camera.
	_assert_occluder_case(map, Vector2i(7, 12), Vector2i(7, 9), 6.0, "low", "wall low 6", fail)
	_assert_occluder_case(map, Vector2i(7, 12), Vector2i(7, 9), 6.0, "high", "wall high 6", fail)
	_assert_occluder_case(map, Vector2i(7, 12), Vector2i(7, 9), 20.0, "low", "wall low 20", fail)
	_assert_occluder_case(map, Vector2i(7, 12), Vector2i(7, 9), 20.0, "high", "wall high 20", fail)
	_assert_occluder_case(map, Vector2i(9, 10), Vector2i(9, 4), 12.0, "low", "roof low 12", fail)
	_assert_occluder_case(map, Vector2i(9, 10), Vector2i(9, 4), 12.0, "high", "roof high 12", fail)
	_assert_occluder_case(map, Vector2i(9, 10), Vector2i(9, 4), 20.0, "low", "roof low 20", fail)
	_assert_occluder_case(map, Vector2i(9, 10), Vector2i(9, 4), 20.0, "high", "roof high 20", fail)
	_assert_occluder_case(map, Vector2i(8, 21), Vector2i(8, 20), 6.0, "low", "tree low 6", fail)
	_assert_occluder_case(map, Vector2i(8, 21), Vector2i(8, 20), 6.0, "high", "tree high 6", fail)
	_assert_occluder_case(map, Vector2i(8, 21), Vector2i(8, 20), 20.0, "low", "tree low 20", fail)
	_assert_occluder_case(map, Vector2i(8, 21), Vector2i(8, 20), 20.0, "high", "tree high 20", fail)
	# A height of zero is not an occluder.
	var zero: Array = [{"x": 7, "y": 9, "tile": "wall", "height": 0}]
	if not CameraRig.occluded_tiles(Vector2(7, 1), Vector2(7, 12), zero).is_empty():
		fail.call("a tall tile with height zero still hid the player")
	# A map with a tall tile and no height field is refused with a plain error.
	var missing_cases := [["wall", "#"], ["roof", "R"], ["tree", "T"]]
	for raw_case: Variant in missing_cases:
		var case: Array = raw_case
		var tile_name := String(case[0])
		var ch := String(case[1])
		var path := _temp_path("map_no_height_" + tile_name) + ".txt"
		_write_text(
			path,
			"# name: bad\n# legend: . ground\n# legend: " + ch + " " + tile_name + "\n# map\n." + ch + "\n..\n"
		)
		var loader = MapLoader.new()
		if loader.load_file(path):
			fail.call("a map with a tall " + tile_name + " and no height loaded clean")
		else:
			var joined := " ".join(PackedStringArray(loader.errors))
			if not joined.contains(tile_name) or not joined.contains("height"):
				fail.call("the missing height error for " + tile_name + " is not clear: " + joined)
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var good_path := _temp_path("map_with_height") + ".txt"
	_write_text(
		good_path,
		"# name: depot\n# legend: . ground\n# legend: # wall\n# legend: R roof\n# legend: T tree\n# height: wall 2\n# height: roof 2\n# height: tree 3\n# map\n.#RT\n....\n"
	)
	var good = MapLoader.new()
	if not good.load_file(good_path):
		fail.call("a map with all tall heights did not load: " + str(good.errors))
	else:
		var seen_heights := {}
		for raw: Variant in good.occluders:
			var entry: Dictionary = raw
			seen_heights[String(entry.get("tile", ""))] = int(entry.get("height", 0))
		if int(seen_heights.get("wall", 0)) != 2 or int(seen_heights.get("roof", 0)) != 2 or int(seen_heights.get("tree", 0)) != 3:
			fail.call("the depth fields did not reach the map occluders: " + str(good.occluders))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(good_path))


static func _assert_occluder_case(
	map,
	player: Vector2i,
	target: Vector2i,
	distance: float,
	pitch: String,
	label: String,
	fail: Callable
) -> void:
	var camera_pos := CameraRig.camera_position(Vector2(player), distance, pitch)
	var hidden: Array = CameraRig.occluded_tiles(camera_pos, Vector2(player), map.occluders)
	if not hidden.has(target):
		fail.call(label + ": occlusion missed " + str(target) + ", got " + str(hidden))


static func _test_camera_sharpness_and_zoom(fail: Callable) -> void:
	var view := Vector2(1280.0, 720.0)
	var map_size := Vector2i(40, 30)
	var fit := minf(view.x / float(map_size.x), view.y / float(map_size.y))
	if not is_equal_approx(CameraRig.whole_tile_size(24.9), 24.0):
		fail.call("whole tile size did not round down to a whole pixel: " + str(CameraRig.whole_tile_size(24.9)))
	if not is_equal_approx(CameraRig.whole_tile_size(3.0), 4.0):
		fail.call("whole tile size went below 4 pixels")
	for raw_player: Variant in [Vector2(16, 14), Vector2(0, 0), Vector2(39, 29)]:
		var player: Vector2 = raw_player
		for pitch: String in ["low", "high"]:
			var previous := 100000.0
			var previous_rect := Rect2()
			var has_previous := false
			for distance in range(6, 21):
				var raw_size := fit * CameraRig.distance_scale(float(distance))
				var tile_size := CameraRig.whole_tile_size(raw_size)
				if tile_size <= 0.0 or tile_size != floor(tile_size):
					fail.call("camera tile size is not a whole pixel at " + str(distance) + ": " + str(tile_size))
				if tile_size > previous + 0.0001:
					fail.call("camera tile size grew while stepping out at " + str(distance))
				if absf(tile_size - raw_size) >= 1.0 and raw_size >= 4.0:
					fail.call("camera tile size jumped away from its zoom step at " + str(distance) + ": " + str(tile_size) + " vs " + str(raw_size))
				previous = tile_size
				var origin := CameraRig.follow_origin(player, tile_size, view, map_size)
				if origin != origin.floor():
					fail.call("camera origin is not pixel-snapped at " + str(distance) + " " + pitch + ": " + str(origin))
				var player_rect := CameraRig.player_screen_rect(player, origin, tile_size)
				var safe := CameraRig.safe_screen_rect(view)
				if not safe.encloses(player_rect):
					fail.call("player left the safe screen area at " + str(distance) + " " + pitch + ": " + str(player_rect))
				if has_previous:
					var jump := maxf(
						absf(player_rect.position.x - previous_rect.position.x),
						absf(player_rect.position.y - previous_rect.position.y)
					)
					if jump > maxf(tile_size * 3.0, 64.0):
						fail.call("the view jumped between distance steps at " + str(distance) + " " + pitch + ": " + str(jump))
				previous_rect = player_rect
				has_previous = true
				# Every visible tile is a whole-pixel rect, never split at a half pixel.
				for y in map_size.y:
					for x in map_size.x:
						var rect := CameraRig.tile_screen_rect(origin, Vector2i(x, y), tile_size)
						if not rect.intersects(Rect2(Vector2.ZERO, view)):
							continue
						if rect.position != rect.position.floor() or rect.size != rect.size.floor():
							fail.call("a visible tile is not whole-pixel at " + str(distance) + " " + pitch + ": " + str(rect))
							break


static func _test_presets_and_custom(fail: Callable) -> void:
	var manager = _manager("", false)
	for preset: String in ["low", "medium", "high"]:
		if not manager.set_value("quality", preset):
			fail.call("quality preset was refused: " + preset)
			continue
		if manager.get_value("quality") != preset:
			fail.call("quality preset did not stick: " + preset)
		var expected: Dictionary = GameSettings.PRESETS[preset]
		for key: String in expected:
			if not GameSettings._values_equal(manager.get_value(key), expected[key]):
				fail.call("preset " + preset + " did not set " + key)
	if not manager.set_value("quality", "custom"):
		fail.call("custom preset was refused")
	if manager.get_value("quality") != "custom":
		fail.call("custom preset did not stick")
	for row: Dictionary in GameSettings.definitions():
		if String(row.get("tab", "")) != "Graphics":
			continue
		var setting_id := String(row.get("id", ""))
		if setting_id == "quality":
			continue
		if not manager.set_value("quality", "low"):
			fail.call("could not reset quality to low for the custom check")
			return
		_tweak_graphics_setting(manager, row)
		if manager.get_value("quality") != "custom":
			fail.call("editing " + setting_id + " did not move quality to custom")
	# Editing a display setting leaves the quality preset alone.
	manager.set_value("quality", "high")
	manager.set_value("text_size", "small")
	if manager.get_value("quality") != "high":
		fail.call("editing a display setting changed the quality preset")


static func _tweak_graphics_setting(manager, row: Dictionary) -> void:
	var setting_id := String(row.get("id", ""))
	var kind := String(row.get("type", ""))
	if kind == "choice":
		var current := String(manager.get_value(setting_id))
		var choices: Array = row.get("choices", [])
		var next_choice: Variant = current
		for raw: Variant in choices:
			if String(raw) != current:
				next_choice = raw
				break
		manager.set_value(setting_id, next_choice)
	elif kind == "bool":
		manager.set_value(setting_id, not bool(manager.get_value(setting_id)))
	elif kind == "range":
		var low := float(row.get("min", 0.0))
		var high := float(row.get("max", 0.0))
		var next_value := high if float(manager.get_value(setting_id)) <= low + 0.0001 else low
		manager.set_value(setting_id, next_value)


static func _test_engine_info_text(fail: Callable) -> void:
	var manager = _manager("", false)
	var graphics := GameSettings.graphics_info_text()
	for needed: String in [
		"Graphics backend:",
		"Adapter:",
		"Driver version:",
		"Current FPS:",
	]:
		if not graphics.contains(needed):
			fail.call("graphics info is missing: " + needed)
	var info: Dictionary = GameSettings.graphics_info()
	var driver := String(RenderingServer.get_current_rendering_driver_name())
	if not driver.is_empty() and not String(info.get("backend", "")).begins_with(driver):
		fail.call("graphics backend is not read from the engine")
	if not graphics.contains(String(info.get("adapter", ""))):
		fail.call("graphics info does not show the engine adapter name")
	if not graphics.contains(String(info.get("driver_version", ""))):
		fail.call("graphics info does not show the engine driver version")
	var perf := GameSettings.performance_info_text()
	for needed: String in [
		"Worker threads:",
		"Process priority:",
		"Client physics tick (read only):",
		"Server timing is set by the server.",
	]:
		if not perf.contains(needed):
			fail.call("performance info is missing: " + needed)
	var readout := GameSettings.performance_readout_text()
	for needed: String in ["FPS:", "Frame time:", "Memory:"]:
		if not readout.contains(needed):
			fail.call("performance readout is missing: " + needed)
	if not GameSettings.SERVER_TIMING_NOTE.contains("Server timing is set by the server"):
		fail.call("the server timing note does not state who sets timing")
	if not GameSettings.VIEW_DISTANCE_NOTE.contains("third-person camera"):
		fail.call("the view distance note does not mention the 3D third-person camera")
	if not GameSettings.VIEW_DISTANCE_NOTE.contains("3D world"):
		fail.call("the view distance note does not mention the 3D world")
	for row: Dictionary in GameSettings.definitions():
		var setting_id := String(row.get("id", ""))
		if setting_id.contains("physics") or setting_id.contains("tick"):
			fail.call("an unsafe physics or tick setting is in the catalog: " + setting_id)
	# fps cap changes the client frame limit, not the physics or server tick.
	var before_ticks := Engine.physics_ticks_per_second
	manager.set_value("fps_cap", "60")
	if Engine.max_fps != 60:
		fail.call("frame rate cap did not set Engine.max_fps")
	manager.set_value("fps_cap", "unlimited")
	if Engine.max_fps != 0:
		fail.call("unlimited frame rate cap did not clear Engine.max_fps")
	if Engine.physics_ticks_per_second != before_ticks:
		fail.call("frame rate cap changed the physics tick")


static func _test_cpu_settings_never_touch_server_tick(fail: Callable) -> void:
	var manager = _manager("", false)
	var ticks_before := Engine.physics_ticks_per_second
	var max_steps_before := Engine.max_physics_steps_per_frame
	var was_low := OS.low_processor_usage_mode
	var cpu_before := OS.get_processor_count()
	manager.set_value("fps_cap", "30")
	manager.set_value("background_behavior", "lower_background")
	manager.apply_background_behavior(false)
	if not OS.low_processor_usage_mode:
		fail.call("lower updates in background did not turn on low processor mode")
	manager.apply_background_behavior(true)
	if OS.low_processor_usage_mode:
		fail.call("returning to the foreground did not clear low processor mode")
	manager.set_value("background_behavior", "full_speed")
	manager.apply_background_behavior(false)
	if OS.low_processor_usage_mode:
		fail.call("full speed did not clear low processor mode in the background")
	manager.set_value("performance_readout", true)
	manager.set_value("view_zoom", 1.5)
	manager.set_value("quality", "low")
	manager.reset_all()
	if Engine.physics_ticks_per_second != ticks_before:
		fail.call("client settings changed Engine.physics_ticks_per_second")
	if Engine.max_physics_steps_per_frame != max_steps_before:
		fail.call("client settings changed Engine.max_physics_steps_per_frame")
	if OS.get_processor_count() != cpu_before:
		fail.call("client settings changed the engine CPU count")
	OS.low_processor_usage_mode = was_low
	Engine.max_fps = 0
	# The local test server keeps its own 20 Hz beat, untouched by client settings.
	var before_rate := Engine.physics_ticks_per_second
	for row: Dictionary in GameSettings.definitions():
		var setting_id := String(row.get("id", ""))
		if String(row.get("type", "")) == "choice":
			for raw: Variant in row.get("choices", []):
				manager.set_value(setting_id, raw)
				if Engine.physics_ticks_per_second != before_rate:
					fail.call("setting " + setting_id + " touched the server tick")
		elif String(row.get("type", "")) == "bool":
			manager.set_value(setting_id, true)
			manager.set_value(setting_id, false)
			if Engine.physics_ticks_per_second != before_rate:
				fail.call("setting " + setting_id + " touched the server tick")
	manager.reset_all()
	OS.low_processor_usage_mode = was_low
	Engine.max_fps = 0


static func _test_panel_tabs_controls_and_reset(root: Node, fail: Callable) -> void:
	var controls_path := _temp_path("panel_controls")
	var settings_path := _temp_path("panel_settings")
	_remove_file(controls_path)
	_remove_file(settings_path)
	var controls = Controls.new(controls_path)
	var manager = _manager(settings_path)
	var panel = OptionsScene.instantiate()
	root.add_child(panel)
	panel.setup(controls, manager)
	panel.open()
	if panel.tabs() != ["Controls", "Display", "Graphics", "Performance"]:
		fail.call("options tabs are not Controls, Display, Graphics, Performance")
	if panel.active_tab() != "Controls":
		fail.call("the Controls tab is not first by default")
	for tab_name: String in ["Controls", "Display", "Graphics", "Performance"]:
		if panel.tab_button(tab_name) == null:
			fail.call("no tab button for " + tab_name)
	for setting_id: String in GameSettings.ids():
		if panel.setting_control(setting_id) == null:
			fail.call("the panel has no control for " + setting_id)
		if panel.setting_reset_button(setting_id) == null:
			fail.call("the panel has no Reset row for " + setting_id)
	# Switch tabs with the real tab buttons and check the setting control works.
	panel.tab_button("Display").pressed.emit()
	if panel.active_tab() != "Display":
		fail.call("the Display tab button did not switch tabs")
	var text_size_control := panel.setting_control("text_size") as OptionButton
	if text_size_control == null:
		fail.call("text size is not an option list")
	else:
		text_size_control.select(3)
		text_size_control.item_selected.emit(3)
		if manager.get_value("text_size") != "extra_large":
			fail.call("choosing Extra large in the panel did not set text_size")
	var contrast := panel.setting_control("high_contrast") as CheckButton
	if contrast == null:
		fail.call("high contrast is not a check box")
	else:
		contrast.button_pressed = true
		if not bool(manager.get_value("high_contrast")):
			fail.call("ticking high contrast in the panel did not set the setting")
	panel.tab_button("Graphics").pressed.emit()
	var quality := panel.setting_control("quality") as OptionButton
	if quality == null:
		fail.call("quality is not an option list")
	else:
		quality.select(0)
		quality.item_selected.emit(0)
		if manager.get_value("quality") != "low":
			fail.call("choosing Low in the panel did not apply the preset")
		if manager.get_value("shadows") != "off" or manager.get_value("effects") != "low":
			fail.call("choosing Low in the panel did not change the preset values")
	var shadows := panel.setting_control("shadows") as OptionButton
	if shadows != null:
		shadows.select(2)
		shadows.item_selected.emit(2)
		if manager.get_value("quality") != "custom":
			fail.call("editing shadows in the panel did not switch quality to custom")
		if shadows == null or quality == null or quality.selected != 3:
			fail.call("the quality list did not show Custom after a manual graphics change")
	var zoom := panel.setting_control("view_zoom") as HSlider
	if zoom == null:
		fail.call("view zoom is not a slider")
	else:
		zoom.value = 1.25
		if not is_equal_approx(float(manager.get_value("view_zoom")), 1.25):
			fail.call("moving the zoom slider in the panel did not set view_zoom")
		if panel.setting_value_label("view_zoom").text != GameSettings.value_label("view_zoom", 1.25):
			fail.call("the zoom value label did not update")
	if not panel.graphics_info_text().contains("Graphics backend:"):
		fail.call("the Graphics tab does not show the backend")
	if not panel.graphics_info_text().contains("Current FPS:"):
		fail.call("the Graphics tab does not show current FPS")
	for needed: String in [
		GameSettings.DISPLAY_WARNING,
		GameSettings.QUALITY_WARNING,
		GameSettings.VIEW_DISTANCE_NOTE,
		GameSettings.SCREEN_WRONG_NOTE,
	]:
		if not panel.graphics_notes_text().contains(needed):
			fail.call("the Graphics tab is missing a plain warning or note")
	panel.tab_button("Performance").pressed.emit()
	if not panel.performance_info_text().contains("Server timing is set by the server."):
		fail.call("the Performance tab does not say the server sets timing")
	if not panel.performance_notes_text().contains(GameSettings.CPU_WARNING):
		fail.call("the Performance tab is missing the heat and battery warning")
	var readout := panel.setting_control("performance_readout") as CheckButton
	if readout != null:
		readout.button_pressed = true
		if not bool(manager.get_value("performance_readout")):
			fail.call("the panel readout check did not turn on the readout")
	if not panel.performance_info_text().contains("FPS:"):
		fail.call("the Performance tab does not show the live readout")
	panel.tab_button("Graphics").pressed.emit()
	panel.setting_reset_button("view_zoom").pressed.emit()
	if not is_equal_approx(float(manager.get_value("view_zoom")), 1.0):
		fail.call("the row Reset did not restore view_zoom")
	controls.set_binding(
		"move_up", Controls.DEVICE_KEYBOARD, {"kind": "key", "code": KEY_Z}, true
	)
	panel._reset_all_button.pressed.emit()
	if manager.get_value("text_size") != "normal" or bool(manager.get_value("high_contrast")):
		fail.call("Reset all did not restore every setting")
	if controls.get_binding("move_up", Controls.DEVICE_KEYBOARD)[0].get("code", 0) != KEY_W:
		fail.call("Reset all did not restore the controls")
	panel.close()
	panel.queue_free()
	_remove_file(controls_path)
	_remove_file(settings_path)


static func _test_live_ui_and_fight_labels(root: Node, fail: Callable) -> void:
	var controls_path := _temp_path("live_controls")
	var settings_path := _temp_path("live_settings")
	_remove_file(controls_path)
	_remove_file(settings_path)
	var client = ClientScene.instantiate()
	client.address = ""
	client.controls_path = controls_path
	client.settings_path = settings_path
	root.add_child(client)
	await _frame(root)
	var base_town: int = client._town_line.get_theme_font_size("font_size")
	var base_fight: int = client._fight._status.get_theme_font_size("font_size")
	var base_title: int = client._title.get_theme_font_size("font_size")
	var base_color: Color = client._town_line.get_theme_color("font_color")
	client.settings.set_value("text_size", "extra_large")
	client.settings.set_value("high_contrast", true)
	await _frame(root)
	var big_town: int = client._town_line.get_theme_font_size("font_size")
	var big_fight: int = client._fight._status.get_theme_font_size("font_size")
	var big_title: int = client._title.get_theme_font_size("font_size")
	if big_town <= base_town or big_fight <= base_fight or big_title <= base_title:
		fail.call("extra large text size did not reach the HUD, town line and fight labels")
	var high_color := UiStyle.HIGH_CONTRAST_COLOR
	if client._town_line.get_theme_color("font_color") != high_color:
		fail.call("high contrast color did not reach the town line")
	if client._fight._status.get_theme_color("font_color") != high_color:
		fail.call("high contrast color did not reach the fight labels")
	if client._title.get_theme_color("font_color") != high_color:
		fail.call("high contrast color did not reach the chapter page HUD")
	client.settings.set_value("text_size", "normal")
	client.settings.set_value("high_contrast", false)
	await _frame(root)
	if client._town_line.get_theme_font_size("font_size") != base_town:
		fail.call("returning to normal text size did not restore the town line size")
	if client._town_line.get_theme_color("font_color") != base_color:
		fail.call("turning off high contrast did not restore the town line color")
	# Texture filtering reaches the real fight picture.
	client.settings.set_value("texture_filter", "nearest")
	if client._fight._picture.texture_filter != CanvasItem.TEXTURE_FILTER_NEAREST:
		fail.call("nearest texture filtering did not reach the fight picture")
	client.settings.set_value("texture_filter", "linear")
	if client._fight._picture.texture_filter != CanvasItem.TEXTURE_FILTER_LINEAR:
		fail.call("linear texture filtering did not restore the fight picture")
	# A real training state fills the fight percent status line and obeys styling.
	var fight = Fight.new()
	var roles: Array = Rules.load_roles()
	var party := Rules.new_party(["vanguard"], roles, {})
	if fight.start_training(424242, "you", "vanguard", party, roles, Skills.load_skills()):
		var state: Dictionary = fight.state_for("you")
		client._fight.show_state(state)
		if not client._fight._status.text.contains("Percent:"):
			fail.call("the fight status line does not show the percent line")
		if client.settings.get_value("text_size") != "extra_large":
			client.settings.set_value("text_size", "extra_large")
		if client._fight._status.get_theme_font_size("font_size") <= base_fight:
			fail.call("the fight percent label did not take the text size setting")
	# The performance readout can be turned on and shows FPS, frame time and memory.
	var readout: Label = client._perf_readout
	if readout == null or readout.visible:
		fail.call("the performance readout is not hidden by default")
	client.settings.set_value("performance_readout", true)
	await _frame(root)
	if not readout.visible or not readout.text.contains("FPS:"):
		fail.call("the performance readout did not show on screen")
	client.settings.set_value("performance_readout", false)
	if readout.visible:
		fail.call("the performance readout did not hide again")
	client.queue_free()
	await _frame(root)
	_remove_file(controls_path)
	_remove_file(settings_path)


static func _test_colorblind_marks(root: Node, fail: Callable) -> void:
	var settings_path := _temp_path("colorblind")
	_remove_file(settings_path)
	var manager = _manager(settings_path)
	var draw_plain = FightDraw.new()
	draw_plain.colorblind = false
	var draw_marked = FightDraw.new()
	draw_marked.colorblind = true
	var state := {
		"fighters": {
			"left": {"tell": "HEAD", "phase": "idle", "colour": "vanguard"},
			"right": {"tell": "BODY", "phase": "idle", "colour": "weaver"},
		},
		"tells": {"left": "HEAD", "right": "BODY"},
		"percent": {"hit": 50, "block": 40, "parry": 30},
	}
	var plain_img: Image = draw_plain.render(state)
	var marked_img: Image = draw_marked.render(state)
	if plain_img.get_data() == marked_img.get_data():
		fail.call("the colorblind-safe tell marker did not change the fight picture")
	if not UiStyle.tell_marker("HEAD").contains("ROUND"):
		fail.call("HEAD has no round marker word")
	if not UiStyle.tell_marker("LEGS").contains("POINT"):
		fail.call("LEGS has no point marker word")
	manager.set_value("colorblind_safe", true)
	if not bool(manager.get_value("colorblind_safe")):
		fail.call("the colorblind-safe setting did not save")
	var controls_path := _temp_path("colorblind_controls")
	_remove_file(controls_path)
	var client = ClientScene.instantiate()
	client.address = ""
	client.controls_path = controls_path
	client.settings_path = settings_path
	root.add_child(client)
	await _frame(root)
	var status: String = client._fight._status_text(
		state,
		{"tell": "HEAD"},
		{"tell": "BODY"}
	)
	if not status.contains("HEAD (ROUND marker)") or not status.contains("BODY (BOX marker)"):
		fail.call("the colorblind-safe marker did not reach the fight status line: " + status)
	client.queue_free()
	await _frame(root)
	_remove_file(settings_path)
	_remove_file(controls_path)


static func _test_town_zoom_changes_drawn_area(root: Node, fail: Callable) -> void:
	var controls_path := _temp_path("zoom_controls")
	var settings_path := _temp_path("zoom_settings")
	_remove_file(controls_path)
	_remove_file(settings_path)
	var old_size: Vector2i = root.size
	root.size = Vector2i(1280, 720)
	await _frame(root)
	var town = TownScene.instantiate()
	town.controls_path = controls_path
	town.settings_path = settings_path
	root.add_child(town)
	town.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await _frame(root)
	town.settings.set_value("view_zoom", 1.0)
	await _frame(root)
	var base_size: float = town._view.tile_size()
	var base_area: Vector2 = town._view.drawn_area_tiles()
	town.settings.set_value("view_zoom", 0.75)
	await _frame(root)
	var wide_size: float = town._view.tile_size()
	var wide_area: Vector2 = town._view.drawn_area_tiles()
	if wide_size >= base_size or wide_area.x <= base_area.x or wide_area.y <= base_area.y:
		fail.call("zooming out did not draw more of the map")
	if town._view.clip_contents:
		fail.call("zooming out clipped the map unnecessarily")
	town.settings.set_value("view_zoom", 1.5)
	await _frame(root)
	var close_size: float = town._view.tile_size()
	var close_area: Vector2 = town._view.drawn_area_tiles()
	if close_size <= base_size or close_area.x >= base_area.x:
		fail.call("zooming in did not draw less of the map")
	if not town._view.clip_contents:
		fail.call("zooming in did not clip the map view")
	# Sharp pixels: nearest filtering, whole-pixel scale, snapped origin at 6, 12 and 20.
	if town._view.texture_filter != CanvasItem.TEXTURE_FILTER_NEAREST:
		fail.call("the town view is not using nearest-neighbour texture filtering")
	town.settings.set_value("texture_filter", "linear")
	if town._view.texture_filter != CanvasItem.TEXTURE_FILTER_NEAREST:
		fail.call("linear filtering reached the town view and blurred the tiles")
	for pitch: String in ["low", "high"]:
		town.settings.set_value("camera_pitch", pitch)
		for distance in range(6, 21):
			town.settings.set_value("camera_distance", float(distance))
			var sharp_size: float = town._view.tile_size()
			if sharp_size != floor(sharp_size) or sharp_size <= 0.0:
				fail.call("the town tile size is not whole pixels at " + str(distance) + " " + pitch + ": " + str(sharp_size))
			var sharp_origin: Vector2 = town._view._origin()
			if sharp_origin != sharp_origin.floor():
				fail.call("the town camera origin is not snapped at " + str(distance) + " " + pitch + ": " + str(sharp_origin))
			var player_tile := Vector2(town._view.you)
			if town._view.you.x < 0:
				player_tile = Vector2(16, 14)
			var player_rect := CameraRig.player_screen_rect(player_tile, sharp_origin, sharp_size)
			var safe := CameraRig.safe_screen_rect(town._view.get_size())
			if not safe.encloses(player_rect):
				fail.call("the town player left the safe area at " + str(distance) + " " + pitch + ": " + str(player_rect))
			for y in town._view.map.height:
				for x in town._view.map.width:
					var rect: Rect2 = town._view._rect(sharp_origin, x, y)
					if not rect.intersects(Rect2(Vector2.ZERO, town._view.get_size())):
						continue
					if rect.position != rect.position.floor() or rect.size != rect.size.floor():
						fail.call("a town tile is not whole-pixel at " + str(distance) + " " + pitch + ": " + str(rect))
						break
	# The real town view fades the wall, roof and tree from the map data.
	var old_you: Vector2i = town._view.you
	town._view.you = Vector2i(7, 12)
	town.settings.set_value("camera_distance", 12.0)
	town.settings.set_value("camera_pitch", "low")
	if not town._view._hidden_occluders().has(Vector2i(7, 9)):
		fail.call("the town view did not fade the wall between camera and player")
	town.settings.set_value("camera_pitch", "high")
	if not town._view._hidden_occluders().has(Vector2i(7, 9)):
		fail.call("the town view did not fade the wall at high pitch")
	town._view.you = Vector2i(9, 10)
	town.settings.set_value("camera_distance", 12.0)
	town.settings.set_value("camera_pitch", "low")
	if not town._view._hidden_occluders().has(Vector2i(9, 4)):
		fail.call("the town view did not fade the roof over the player")
	town._view.you = Vector2i(8, 21)
	town.settings.set_value("camera_distance", 6.0)
	town.settings.set_value("camera_pitch", "high")
	if not town._view._hidden_occluders().has(Vector2i(8, 20)):
		fail.call("the town view did not fade the tree next to the player")
	town._view.you = old_you
	town.settings.set_value("camera_distance", 12.0)
	town.settings.set_value("camera_pitch", "low")
	town.settings.set_value("texture_filter", "linear")
	town.settings.set_value("view_zoom", 1.0)
	await _frame(root)
	if not is_equal_approx(town._view.tile_size(), base_size):
		fail.call("returning zoom to 1.0 did not restore the town view size")
	# Shadows, effects and motion reach the real town view.
	town.settings.set_value("shadows", "off")
	if town._view.palette.shadow_scale > 0.01:
		fail.call("shadows off did not reach the town view palette")
	if town._view.palette.faded("shadow", 0.5).a > 0.01:
		fail.call("shadows off did not fade the town shadows")
	town.settings.set_value("shadows", "low")
	if town._view.palette.faded("shadow", 0.5).a >= 0.5:
		fail.call("shadows low did not lower the town shadow alpha")
	town.settings.set_value("shadows", "high")
	if not is_equal_approx(town._view.palette.faded("shadow", 0.5).a, 0.5):
		fail.call("shadows high did not restore the town shadow alpha")
	town.settings.set_value("effects", "low")
	var low_drops: int = town._view.rain_drop_count()
	town.settings.set_value("effects", "medium")
	var mid_drops: int = town._view.rain_drop_count()
	town.settings.set_value("effects", "high")
	var high_drops: int = town._view.rain_drop_count()
	if not (low_drops < mid_drops and mid_drops < high_drops):
		fail.call("effect levels did not change the rain drawing")
	town.settings.set_value("reduce_motion", true)
	if town._view.rain_drop_count() != 0:
		fail.call("reduce motion did not stop rain drawing")
	# Pixel snap and frame cap reach the real viewport and engine.
	town.settings.set_value("pixel_snap", true)
	if not town.get_viewport().snap_2d_transforms_to_pixel:
		fail.call("pixel snap did not reach the real viewport")
	town.settings.set_value("pixel_snap", false)
	if town.get_viewport().snap_2d_transforms_to_pixel:
		fail.call("pixel snap off did not clear the viewport")
	# The performance readout lives in the solo town too.
	town.settings.set_value("performance_readout", true)
	await _frame(root)
	if not town._perf_readout.visible or not town._perf_readout.text.contains("FPS:"):
		fail.call("the town performance readout did not show")
	OS.low_processor_usage_mode = false
	town.settings.reset_all()
	town.queue_free()
	await _frame(root)
	root.size = old_size
	_remove_file(controls_path)
	_remove_file(settings_path)


static func _test_chapter_screen_style(root: Node, fail: Callable) -> void:
	var controls_path := _temp_path("chapter_controls")
	var settings_path := _temp_path("chapter_settings")
	var save_path := _temp_path("chapter_save")
	_remove_file(settings_path)
	_remove_file(save_path)
	var manager = _manager(settings_path)
	var runner = ChapterRunnerScene.instantiate()
	runner.chapter_path = ""
	runner.save_path = save_path
	runner.settings = manager
	root.add_child(runner)
	await _frame(root)
	runner.start("res://chapters/chapter_01.json")
	await _frame(root)
	var base_title: int = runner._title.get_theme_font_size("font_size")
	var base_text: int = runner._text.get_theme_font_size("font_size")
	manager.set_value("text_size", "extra_large")
	manager.set_value("high_contrast", true)
	await _frame(root)
	if runner._title.get_theme_font_size("font_size") <= base_title:
		fail.call("extra large text size did not reach the chapter title")
	if runner._text.get_theme_font_size("font_size") <= base_text:
		fail.call("extra large text size did not reach the chapter text")
	if runner._title.get_theme_color("font_color") != UiStyle.HIGH_CONTRAST_COLOR:
		fail.call("high contrast color did not reach the chapter screen")
	var button := _first_button(runner._choices)
	if button == null:
		fail.call("the chapter screen has no choice button to style")
	elif button.get_theme_font_size("font_size") <= 18:
		fail.call("extra large text size did not reach the chapter choices")
	manager.reset_all()
	runner.queue_free()
	await _frame(root)
	_remove_file(controls_path)
	_remove_file(settings_path)
	_remove_file(save_path)


static func _first_button(node: Node) -> Button:
	if node == null:
		return null
	for child: Node in node.get_children():
		if child is Button and child.visible:
			return child as Button
	return null


static func _allowed_text(row: Dictionary) -> String:
	var kind := String(row.get("type", ""))
	var setting_id := String(row.get("id", ""))
	if kind == "bool":
		return "On, Off"
	if kind == "range":
		if setting_id == "interface_scale":
			return "75% to 150% (step 5%)"
		if setting_id == "camera_distance":
			return "6 to 20 metres (step 1)"
		return "0.75x to 1.50x (step 0.05x)"
	var labels: Array = []
	for raw: Variant in row.get("choices", []):
		labels.append(GameSettings.choice_label(setting_id, raw))
	return ", ".join(PackedStringArray(labels))


static func _test_manual_lists_every_setting(fail: Callable) -> void:
	var doc_path := ProjectSettings.globalize_path("res://").path_join(
		"../docs/OPTIONS.md"
	).simplify_path()
	if not FileAccess.file_exists(doc_path):
		fail.call("docs/OPTIONS.md is missing")
		return
	var text := FileAccess.get_file_as_string(doc_path)
	for phrase: String in [
		"Reset all to defaults",
		"--reset-options",
		"options.json",
		"Server timing is set by the\nserver",
		"raise heat",
		"Map zoom changes the 2D town map view",
		"third-person camera",
	]:
		if not text.contains(phrase):
			fail.call("docs/OPTIONS.md is missing a required plain note: " + phrase)
	var start := text.find("<!-- SETTINGS TABLE START -->")
	var end := text.find("<!-- SETTINGS TABLE END -->")
	if start < 0 or end <= start:
		fail.call("docs/OPTIONS.md has no settings table markers")
		return
	var block := text.substr(start, end - start)
	var seen: Array = []
	for raw_line: String in block.split("\n"):
		var line := raw_line.strip_edges()
		if not line.begins_with("|"):
			continue
		if line.begins_with("| ---") or line.begins_with("| Setting "):
			continue
		var cells := line.split("|")
		if cells.size() < 6:
			fail.call("docs/OPTIONS.md has a malformed settings row: " + line)
			continue
		var name := String(cells[1]).strip_edges()
		var key := String(cells[2]).strip_edges().trim_prefix("`").trim_suffix("`")
		var tab_name := String(cells[3]).strip_edges()
		var default_label := String(cells[4]).strip_edges()
		var allowed := String(cells[5]).strip_edges()
		seen.append(key)
		var row := GameSettings.definition(key)
		if row.is_empty():
			fail.call("docs/OPTIONS.md lists a key not in code: " + key)
			continue
		if name != String(row.get("name", "")):
			fail.call("docs/OPTIONS.md name drifted for " + key + ": " + name)
		if tab_name != String(row.get("tab", "")):
			fail.call("docs/OPTIONS.md tab drifted for " + key + ": " + tab_name)
		var expected_default := GameSettings.value_label(key, row.get("default", null))
		if default_label != expected_default:
			fail.call(
				"docs/OPTIONS.md default drifted for "
				+ key
				+ ": "
				+ default_label
				+ " expected "
				+ expected_default
			)
		var expected_allowed := _allowed_text(row)
		if allowed != expected_allowed:
			fail.call(
				"docs/OPTIONS.md allowed values drifted for "
				+ key
				+ ": "
				+ allowed
				+ " expected "
				+ expected_allowed
			)
	for setting_id: String in GameSettings.ids():
		if not seen.has(setting_id):
			fail.call("docs/OPTIONS.md does not list setting: " + setting_id)
	if seen.size() != GameSettings.ids().size():
		fail.call("docs/OPTIONS.md lists a different number of settings than code")


static func _frame(root: Node) -> void:
	await root.get_tree().process_frame


## Layout check at the largest text size on a 1280 x 720 window. The options
## panel content may scroll vertically, but no row, button or label may spill
## sideways, clip its own text, or overlap a sibling.
static func _test_extra_large_layout_on_1280x720(root: Node, fail: Callable) -> void:
	var controls_path := _temp_path("layout_controls")
	var settings_path := _temp_path("layout_settings")
	_remove_file(controls_path)
	_remove_file(settings_path)
	var old_size: Vector2i = root.size
	root.size = Vector2i(1280, 720)
	var controls = Controls.new(controls_path)
	var manager = _manager(settings_path)
	manager.set_value("text_size", "extra_large")
	var panel = OptionsScene.instantiate()
	root.add_child(panel)
	panel.setup(controls, manager)
	panel.open()
	await _frame(root)
	await _frame(root)
	var panel_rect: Rect2 = panel.get_global_rect()
	if panel_rect.size.x < 1100.0 or panel_rect.size.y < 600.0:
		fail.call("the options panel is not using the 1280 x 720 window: " + str(panel_rect))
	if panel._title.get_theme_font_size("font_size") <= 28:
		fail.call("extra large text size did not reach the options panel title")
	manager.set_value("high_contrast", true)
	await _frame(root)
	if panel._help.get_theme_color("font_color") != UiStyle.HIGH_CONTRAST_COLOR:
		fail.call("high contrast color did not reach the options panel text")
	manager.set_value("high_contrast", false)
	for tab_name: String in ["Controls", "Display", "Graphics", "Performance"]:
		panel.tab_button(tab_name).pressed.emit()
		await _frame(root)
		await _frame(root)
		_check_panel_tab(panel, panel_rect, tab_name, fail)
	# Also check with the maximum interface scale together with extra large text.
	manager.set_value("interface_scale", 1.5)
	await _frame(root)
	await _frame(root)
	for tab_name: String in ["Controls", "Display", "Graphics", "Performance"]:
		panel.tab_button(tab_name).pressed.emit()
		await _frame(root)
		await _frame(root)
		_check_panel_tab(panel, panel_rect, tab_name, fail)
	manager.reset_all()
	panel.queue_free()
	await _frame(root)
	# Other real screens at the largest text size in the same 1280 x 720 window.
	var window_rect := Rect2(Vector2.ZERO, Vector2(1280, 720))
	var settings_path2 := _temp_path("layout_screen_settings")
	var controls_path2 := _temp_path("layout_screen_controls")
	var save_path2 := _temp_path("layout_screen_save")
	_remove_file(settings_path2)
	_remove_file(controls_path2)
	_remove_file(save_path2)
	var big = _manager(settings_path2)
	big.set_value("text_size", "extra_large")
	var town = TownScene.instantiate()
	town.controls_path = controls_path2
	town.settings_path = settings_path2
	root.add_child(town)
	town.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await _frame(root)
	await _frame(root)
	_check_screen_layout(town, window_rect, "Town bar", fail)
	town.queue_free()
	await _frame(root)
	var chapter = ChapterRunnerScene.instantiate()
	chapter.chapter_path = ""
	chapter.save_path = save_path2
	chapter.settings = big
	root.add_child(chapter)
	chapter.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await _frame(root)
	chapter.start("res://chapters/chapter_01.json")
	await _frame(root)
	await _frame(root)
	_check_screen_layout(chapter, window_rect, "Chapter screen", fail)
	chapter.queue_free()
	await _frame(root)
	var fight_view = FightViewScene.instantiate()
	fight_view.apply_visual_settings(big.values)
	root.add_child(fight_view)
	fight_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var fight = Fight.new()
	var roles: Array = Rules.load_roles()
	var party := Rules.new_party(["vanguard"], roles, {})
	if fight.start_training(13579, "you", "vanguard", party, roles, Skills.load_skills()):
		fight_view.show_state(fight.state_for("you"))
		UiStyle.apply_tree(fight_view, big.values)
	await _frame(root)
	await _frame(root)
	_check_screen_layout(fight_view, window_rect, "Fight view", fail)
	fight_view.queue_free()
	await _frame(root)
	big.reset_all()
	root.size = old_size
	_remove_file(controls_path)
	_remove_file(settings_path)
	_remove_file(controls_path2)
	_remove_file(settings_path2)
	_remove_file(save_path2)


static func _check_screen_layout(
	screen: Control, window_rect: Rect2, label: String, fail: Callable
) -> void:
	var controls := _visible_controls(screen)
	for node: Control in controls:
		var rect := node.get_global_rect()
		if rect.size.x <= 0.0 or rect.size.y <= 0.0:
			continue
		if rect.position.x < window_rect.position.x - 1.0 or rect.end.x > window_rect.end.x + 1.0:
			fail.call(
				"layout check: "
				+ label
				+ " control spills sideways: "
				+ node.name
				+ " "
				+ str(rect)
			)
		if not _inside_scroll(node, screen):
			if rect.position.y < window_rect.position.y - 1.0 or rect.end.y > window_rect.end.y + 1.0:
				fail.call(
					"layout check: "
					+ label
					+ " control spills vertically: "
					+ node.name
					+ " "
					+ str(rect)
				)
		_check_control_text(node, label, fail)
	_check_sibling_overlaps(screen, label, fail)


static func _inside_scroll(node: Node, stop_at: Node) -> bool:
	var parent := node.get_parent()
	while parent != null and parent != stop_at:
		if parent is ScrollContainer:
			return true
		parent = parent.get_parent()
	return false


static func _check_panel_tab(
	panel: Control, panel_rect: Rect2, tab_name: String, fail: Callable
) -> void:
	var tab: Control = null
	match tab_name:
		"Controls":
			tab = panel._controls_tab
		"Display":
			tab = panel._display_tab
		"Graphics":
			tab = panel._graphics_tab
		"Performance":
			tab = panel._performance_tab
	if tab == null or not tab.visible:
		fail.call("layout check: tab is not visible: " + tab_name)
		return
	var controls := _visible_controls(tab)
	for node: Control in controls:
		var rect := node.get_global_rect()
		if rect.size.x <= 0.0 or rect.size.y <= 0.0:
			continue
		# Every control must fit horizontally inside the panel and the window.
		if rect.position.x < panel_rect.position.x - 1.0 or rect.end.x > panel_rect.end.x + 1.0:
			fail.call(
				"layout check: "
				+ tab_name
				+ " control spills sideways: "
				+ node.name
				+ " "
				+ str(rect)
			)
		_check_control_text(node, tab_name, fail)
	_check_sibling_overlaps(tab, tab_name, fail)


static func _visible_controls(node: Node) -> Array:
	var out: Array = []
	for child: Node in node.get_children():
		if not child is Control:
			continue
		var control := child as Control
		if not control.visible:
			continue
		out.append(control)
		out.append_array(_visible_controls(control))
	return out


static func _check_control_text(node: Control, tab_name: String, fail: Callable) -> void:
	if node is Label:
		var label := node as Label
		if label.text.strip_edges().is_empty():
			return
		var font := label.get_theme_font("font")
		var font_size := label.get_theme_font_size("font_size")
		if font == null or font_size <= 0:
			return
		var rect := label.get_global_rect()
		if label.autowrap_mode == TextServer.AUTOWRAP_OFF:
			var width := font.get_string_size(
				label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size
			).x
			if width > rect.size.x + 2.0:
				fail.call(
					"layout check: "
					+ tab_name
					+ " label text is cut off: "
					+ label.name
					+ " needs "
					+ str(width)
					+ " has "
					+ str(rect.size.x)
				)
		else:
			var needed := font.get_multiline_string_size(
				label.text, HORIZONTAL_ALIGNMENT_LEFT, rect.size.x, font_size
			)
			if needed.y > rect.size.y + 4.0:
				fail.call(
					"layout check: "
					+ tab_name
					+ " wrapped label is clipped: "
					+ label.name
					+ " needs "
					+ str(needed.y)
					+ " has "
					+ str(rect.size.y)
				)
	elif node is Button or node is OptionButton or node is CheckButton:
		var button := node as Button
		if button.text.strip_edges().is_empty():
			return
		var minimum := button.get_combined_minimum_size()
		var rect := button.get_global_rect()
		if minimum.x > rect.size.x + 2.0 or minimum.y > rect.size.y + 2.0:
			fail.call(
				"layout check: "
				+ tab_name
				+ " button text is cut off: "
				+ button.name
				+ " min "
				+ str(minimum)
				+ " size "
				+ str(rect.size)
			)
	elif node is LineEdit:
		var edit := node as LineEdit
		var minimum := edit.get_combined_minimum_size()
		var rect := edit.get_global_rect()
		if minimum.x > rect.size.x + 2.0 or minimum.y > rect.size.y + 2.0:
			fail.call("layout check: " + tab_name + " input is clipped: " + edit.name)


static func _check_sibling_overlaps(node: Node, tab_name: String, fail: Callable) -> void:
	var children: Array = []
	for child: Node in node.get_children():
		if child is Control and (child as Control).visible:
			children.append(child as Control)
	# Only container-managed children must not overlap. Overlay layers such as
	# the town view, runner layer, bar and fight picture/panel sit on top of each
	# other on purpose.
	if node is BoxContainer or node is GridContainer:
		for i in children.size():
			var first: Control = children[i]
			for j in range(i + 1, children.size()):
				var second: Control = children[j]
				var a := first.get_global_rect()
				var b := second.get_global_rect()
				var overlap := a.intersection(b)
				if overlap.size.x > 2.0 and overlap.size.y > 2.0:
					fail.call(
						"layout check: "
						+ tab_name
						+ " controls overlap: "
						+ first.name
						+ " and "
						+ second.name
					)
	for child: Control in children:
		_check_sibling_overlaps(child, tab_name, fail)
