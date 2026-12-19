extends RefCounted
## The headless controls checks. The standalone controls_check.gd and the world
## check both run this one suite, so the default build covers controls too.

const Controls := preload("res://controls/controls.gd")
const ClientScene := preload("res://server/client.tscn")
const OptionsScene := preload("res://controls/options_panel.tscn")
const FightViewScene := preload("res://fight/fight_view.tscn")


static func run(root: Node, fail: Callable) -> void:
	_test_every_action_has_both_defaults(fail)
	_test_no_two_defaults_collide_on_same_device(fail)
	_test_input_map_is_installed(fail)
	_test_rebinding_changes_only_one_action(fail)
	_test_conflict_detection(fail)
	_test_reset_one_and_all(fail)
	_test_missing_old_and_broken_saves_fall_back(fail)
	_test_controls_hardening(fail)
	_test_keyboard_and_controller_trigger_same_action(fail)
	_test_client_movement_and_actions(root, fail)
	_test_fight_actions_wired(root, fail)
	_test_options_panel(root, fail)
	_test_manual_lists_every_action(fail)


static func _temp_path(tag: String) -> String:
	return "user://controls_selftest_" + str(OS.get_process_id()) + "_" + tag + ".json"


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


static func _has_same_context_conflict(manager) -> bool:
	for action: Dictionary in Controls.actions():
		var action_id := String(action.get("id", ""))
		for device: String in [Controls.DEVICE_KEYBOARD, Controls.DEVICE_CONTROLLER]:
			for raw: Variant in manager.get_binding(action_id, device):
				if typeof(raw) != TYPE_DICTIONARY:
					return true
				if not manager.conflicting_action(action_id, device, raw).is_empty():
					return true
	return false


static func _test_controls_hardening(fail: Callable) -> void:
	var path := _temp_path("harden")
	_remove_file(path)
	_write_text(path, "")
	var empty = Controls.new(path)
	if empty.load_status != "broken" or not _all_defaults(empty):
		fail.call("controls hardening: empty file did not fall back to defaults")
	_write_text(path, "{ not json")
	var bad_json = Controls.new(path)
	if bad_json.load_status != "broken" or not _all_defaults(bad_json):
		fail.call("controls hardening: corrupt file did not fall back to defaults")
	_write_text(path, JSON.stringify({"version": 1, "pad": "x".repeat(Controls.MAX_SAVE_BYTES + 1)}))
	var huge_text = Controls.new(path)
	if huge_text.load_status != "broken" or not _all_defaults(huge_text):
		fail.call("controls hardening: huge file did not fall back to defaults")
	_write_text(path, "[1, 2, 3]")
	var wrong_shape = Controls.new(path)
	if wrong_shape.load_status != "broken" or not _all_defaults(wrong_shape):
		fail.call("controls hardening: wrong-shape controls file did not fall back to defaults")
	_write_text(path, JSON.stringify({"version": 1, "bindings": []}))
	var wrong_bindings = Controls.new(path)
	if wrong_bindings.load_status != "broken" or not _all_defaults(wrong_bindings):
		fail.call("controls hardening: wrong-shape bindings did not fall back to defaults")
	# Bad, out-of-range, duplicate, and unknown entries are dropped and named.
	_write_text(
		path,
		JSON.stringify(
			{
				"version": 1,
				"bindings": {
					"move_up": {
						"keyboard": [
							{"kind": "key", "code": KEY_Z},
							{"kind": "key", "code": "bad"},
							{"kind": "key", "code": -1},
							{"kind": "key", "code": 999999999999},
							{"kind": "key", "code": KEY_Z},
							{"kind": "mouse", "button": 99},
						],
						"controller": "not a list",
					},
					"move_down": {
						"keyboard": [{"kind": "key", "code": KEY_S}],
						"controller": [{"kind": "joy_button", "button": 999}],
					},
					"evil\naction": {"keyboard": [{"kind": "key", "code": KEY_Q}]},
				},
			}
		)
	)
	var named = Controls.new(path)
	if named.load_status != "loaded":
		fail.call("controls hardening: bad partial file was not loaded: " + named.load_status)
	var up_keys: Array = named.get_binding("move_up", Controls.DEVICE_KEYBOARD)
	if up_keys.size() != 1 or not Controls.bindings_equal(up_keys[0], {"kind": "key", "code": KEY_Z}):
		fail.call("controls hardening: duplicate or bad keys were not cleaned: " + str(up_keys))
	if not _arrays_match(
		named.get_binding("move_down", Controls.DEVICE_CONTROLLER),
		Controls.default_bindings()["move_down"][Controls.DEVICE_CONTROLLER],
	):
		fail.call("controls hardening: out-of-range controller button did not fall back to default")
	var notes := _notes_text(named.load_notes)
	for needed: String in ["move_up", "move_down", "keyboard", "controller"]:
		if not notes.contains(needed):
			fail.call("controls hardening: dropped binding was not named with " + needed)
	for note: Variant in named.load_notes:
		if not _plain_line(String(note)):
			fail.call("controls hardening: load note is not one plain line: " + str(note))
	if notes.contains("evil\naction"):
		fail.call("controls hardening: a bad action key put a newline in the load notes")
	# Conflicting saved bindings resolve to a clean, fully bound map.
	_write_text(
		path,
		JSON.stringify(
			{
				"version": 1,
				"bindings": {
					"move_up": {"keyboard": [{"kind": "key", "code": KEY_Z}]},
					"move_down": {"keyboard": [{"kind": "key", "code": KEY_Z}]},
				},
			}
		)
	)
	var clash = Controls.new(path)
	if _has_same_context_conflict(clash):
		fail.call("controls hardening: conflicting saved bindings stayed in the map")
	var clash_notes := _notes_text(clash.load_notes)
	if not clash_notes.contains("move_down") or not clash_notes.contains("conflict"):
		fail.call("controls hardening: binding conflict was not dropped and named: " + clash_notes)
	for action_id: String in Controls.action_ids():
		for device: String in [Controls.DEVICE_KEYBOARD, Controls.DEVICE_CONTROLLER]:
			if clash.get_binding(action_id, device).is_empty():
				fail.call("controls hardening: conflict cleanup left an unbound row: " + action_id + "/" + device)
	if not _arrays_match(clash.get_binding("move_up", Controls.DEVICE_KEYBOARD), [{"kind": "key", "code": KEY_Z}]):
		fail.call("controls hardening: first saved binding did not win the conflict")
	if not _arrays_match(
		clash.get_binding("move_down", Controls.DEVICE_KEYBOARD),
		Controls.default_bindings()["move_down"][Controls.DEVICE_KEYBOARD],
	):
		fail.call("controls hardening: clashing row did not return to its default")
	# A saved swap is not a conflict just because the defaults use those keys.
	_write_text(
		path,
		JSON.stringify(
			{
				"version": 1,
				"bindings": {
					"move_up": {"keyboard": [{"kind": "key", "code": KEY_S}]},
					"move_down": {"keyboard": [{"kind": "key", "code": KEY_W}]},
				},
			}
		)
	)
	var swapped = Controls.new(path)
	if _has_same_context_conflict(swapped):
		fail.call("controls hardening: saved key swap was reported as a conflict")
	if not _arrays_match(swapped.get_binding("move_up", Controls.DEVICE_KEYBOARD), [{"kind": "key", "code": KEY_S}]):
		fail.call("controls hardening: saved swap did not keep move up on S")
	if not _arrays_match(swapped.get_binding("move_down", Controls.DEVICE_KEYBOARD), [{"kind": "key", "code": KEY_W}]):
		fail.call("controls hardening: saved swap did not keep move down on W")
	# A saved row that clashes with another row's untouched default is cleaned.
	_write_text(
		path,
		JSON.stringify(
			{
				"version": 1,
				"bindings": {"move_down": {"keyboard": [{"kind": "key", "code": KEY_W}]}},
			}
		)
	)
	var default_clash = Controls.new(path)
	if _has_same_context_conflict(default_clash) or not _all_defaults(default_clash):
		fail.call("controls hardening: saved clash with a default was not cleaned")
	# Save is atomic, bounded, keeps a good backup, and recovers from it.
	var save_path := _temp_path("harden_save")
	_remove_file(save_path)
	var saver = Controls.new(save_path)
	if not saver.set_binding("move_up", Controls.DEVICE_KEYBOARD, {"kind": "key", "code": KEY_Z}):
		fail.call("controls hardening: first binding save failed")
	if FileAccess.get_file_as_string(save_path).to_utf8_buffer().size() > Controls.MAX_SAVE_BYTES:
		fail.call("controls hardening: controls save grew past the cap")
	if not FileAccess.file_exists(save_path + ".bak"):
		fail.call("controls hardening: first controls save made no backup")
	if FileAccess.file_exists(save_path + ".tmp") or FileAccess.file_exists(save_path + ".bak.tmp"):
		fail.call("controls hardening: a good controls save left a temporary file")
	if not saver.set_binding("move_down", Controls.DEVICE_KEYBOARD, {"kind": "key", "code": KEY_H}):
		fail.call("controls hardening: second binding save failed")
	var previous = Controls.new(save_path + ".bak")
	if previous.load_status != "loaded" or not _arrays_match(
		previous.get_binding("move_up", Controls.DEVICE_KEYBOARD),
		[{"kind": "key", "code": KEY_Z}],
	):
		fail.call("controls hardening: backup did not keep the previous good bindings")
	if not _arrays_match(
		previous.get_binding("move_down", Controls.DEVICE_KEYBOARD),
		Controls.default_bindings()["move_down"][Controls.DEVICE_KEYBOARD],
	):
		fail.call("controls hardening: backup did not keep the previous move down binding")
	_write_text(save_path, "{ not json")
	var recovered = Controls.new(save_path)
	if recovered.load_status != "recovered":
		fail.call("controls hardening: corrupt controls main did not use backup: " + recovered.load_status)
	if not _notes_text(recovered.load_notes).contains("backup"):
		fail.call("controls hardening: controls backup recovery was not named in one plain note")
	for note: Variant in recovered.load_notes:
		if not _plain_line(String(note)):
			fail.call("controls hardening: recovery note is not one plain line: " + str(note))
	if not _arrays_match(
		recovered.get_binding("move_down", Controls.DEVICE_KEYBOARD),
		Controls.default_bindings()["move_down"][Controls.DEVICE_KEYBOARD],
	):
		fail.call("controls hardening: recovered controls did not use backup values")
	var kept_backup := FileAccess.get_file_as_string(save_path + ".bak")
	if not recovered.set_binding("move_up", Controls.DEVICE_KEYBOARD, {"kind": "key", "code": KEY_Q}):
		fail.call("controls hardening: save over corrupt main failed")
	if FileAccess.get_file_as_string(save_path + ".bak") != kept_backup:
		fail.call("controls hardening: save over corrupt main replaced the good backup")
	var repaired = Controls.new(save_path)
	if repaired.load_status != "loaded" or not _arrays_match(
		repaired.get_binding("move_up", Controls.DEVICE_KEYBOARD),
		[{"kind": "key", "code": KEY_Q}],
	):
		fail.call("controls hardening: repaired controls did not reload cleanly: " + repaired.load_status)
	# Oversized in-memory data cannot grow the saved controls file.
	var grow_path := _temp_path("harden_grow")
	_remove_file(grow_path)
	var bounded = Controls.new(grow_path)
	var many: Array = []
	for i in range(200):
		many.append({"kind": "key", "code": KEY_A + i})
	bounded.bindings["move_up"][Controls.DEVICE_KEYBOARD] = many
	bounded.bindings["unknown_action"] = {"keyboard": [{"kind": "key", "code": KEY_Q}]}
	bounded.bindings["move_up"]["bad_device"] = [{"kind": "key", "code": KEY_Q}]
	if not bounded.save_to_disk():
		fail.call("controls hardening: bounded controls save failed")
	elif FileAccess.get_file_as_string(grow_path).to_utf8_buffer().size() > Controls.MAX_SAVE_BYTES:
		fail.call("controls hardening: controls save grew past the cap")
	elif FileAccess.get_file_as_string(grow_path).contains("unknown_action"):
		fail.call("controls hardening: unknown action was saved")
	var loaded_bounded = Controls.new(grow_path)
	if loaded_bounded.get_binding("move_up", Controls.DEVICE_KEYBOARD).size() > Controls.MAX_BINDINGS_PER_DEVICE:
		fail.call("controls hardening: saved binding list was not capped")
	# Failed save returns false with one plain line and no crash.
	var bad_path := "user://controls_selftest_missing_" + str(OS.get_process_id()) + "/controls.json"
	var unwritable = Controls.new(bad_path)
	if unwritable.save_to_disk():
		fail.call("controls hardening: save into a missing folder succeeded")
	if not _plain_line(unwritable.last_error):
		fail.call("controls hardening: failed controls save did not set one plain line: " + unwritable.last_error)
	# A failed atomic save over a good file keeps the good main and backup.
	var atomic_path := _temp_path("harden_atomic")
	_remove_file(atomic_path)
	var atomic = Controls.new(atomic_path)
	atomic.set_binding("move_up", Controls.DEVICE_KEYBOARD, {"kind": "key", "code": KEY_Z})
	var old_main := FileAccess.get_file_as_string(atomic_path)
	var old_backup := FileAccess.get_file_as_string(atomic_path + ".bak")
	DirAccess.make_dir_absolute(ProjectSettings.globalize_path(atomic_path + ".tmp"))
	atomic.bindings["move_up"][Controls.DEVICE_KEYBOARD] = [{"kind": "key", "code": KEY_Q}]
	if atomic.save_to_disk():
		fail.call("controls hardening: save over a blocked temp path succeeded")
	if not _plain_line(atomic.last_error):
		fail.call("controls hardening: blocked save did not set one plain line: " + atomic.last_error)
	if FileAccess.get_file_as_string(atomic_path) != old_main:
		fail.call("controls hardening: failed save changed the good controls main")
	if FileAccess.get_file_as_string(atomic_path + ".bak") != old_backup:
		fail.call("controls hardening: failed save changed the good controls backup")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(atomic_path + ".tmp"))
	_remove_file(atomic_path)
	# Key and controller binding bounds and bad arguments.
	var keyboard := Controls.DEVICE_KEYBOARD
	var controller := Controls.DEVICE_CONTROLLER
	for bad_binding: Dictionary in [
		{"kind": "key", "code": 0},
		{"kind": "key", "code": -5},
		{"kind": "key", "code": "bad"},
		{"kind": "key", "code": 999999999999},
		{"kind": "mouse", "button": 0},
		{"kind": "mouse", "button": 10},
	]:
		if Controls._is_valid_binding(bad_binding, keyboard):
			fail.call("controls hardening: bad keyboard binding was accepted: " + str(bad_binding))
	for bad_binding: Dictionary in [
		{"kind": "joy_button", "button": -1},
		{"kind": "joy_button", "button": 21},
		{"kind": "joy_axis", "axis": -1, "value": 1.0},
		{"kind": "joy_axis", "axis": 6, "value": 1.0},
		{"kind": "joy_axis", "axis": 0, "value": 0.0},
		{"kind": "joy_axis", "axis": 0, "value": NAN},
		{"kind": "joy_axis", "axis": 0, "value": "up"},
	]:
		if Controls._is_valid_binding(bad_binding, controller):
			fail.call("controls hardening: bad controller binding was accepted: " + str(bad_binding))
	for bad_call: Array in [
		["no_such_action", keyboard, {"kind": "key", "code": KEY_Z}],
		["move_up", "no_device", {"kind": "key", "code": KEY_Z}],
		["move_up", keyboard, {"kind": "key", "code": -1}],
		["move_up", keyboard, {"kind": "key", "code": "bad"}],
		["move_up", keyboard, {"kind": "mouse", "button": 99}],
		["move_up", controller, "not a binding"],
	]:
		var before_keys: Array = bounded.get_binding("move_up", keyboard)
		if bounded.set_binding(String(bad_call[0]), String(bad_call[1]), bad_call[2]):
			fail.call("controls hardening: bad set_binding argument was accepted: " + str(bad_call))
		if not _plain_line(bounded.last_error):
			fail.call("controls hardening: bad binding call did not set one plain line: " + bounded.last_error)
		if not _arrays_match(bounded.get_binding("move_up", keyboard), before_keys):
			fail.call("controls hardening: bad set_binding argument changed bindings")
	if bounded.set_binding("move_up", keyboard, {"kind": "key", "code": KEY_S}, false):
		fail.call("controls hardening: conflict without replace was accepted")
	if not _plain_line(bounded.last_error):
		fail.call("controls hardening: conflict refusal did not set one plain line: " + bounded.last_error)
	bounded.reset_action("no_such_action")
	if not _plain_line(bounded.last_error):
		fail.call("controls hardening: unknown reset did not set one plain line: " + bounded.last_error)
	if bounded.set_binding("move_up", keyboard, {"kind": "key", "code": KEY_Z}):
		if not bounded.last_error.is_empty():
			fail.call("controls hardening: a good set_binding left an error line")
	_remove_file(path)
	_remove_file(save_path)
	_remove_file(grow_path)


static func _write_text(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file != null:
		file.store_string(text)
		file.close()


static func _binding_key(binding: Dictionary) -> String:
	var kind := String(binding.get("kind", ""))
	if kind == "key":
		return "key:" + str(int(binding.get("code", 0)))
	if kind == "mouse":
		return "mouse:" + str(int(binding.get("button", 0)))
	if kind == "joy_button":
		return "joy_button:" + str(int(binding.get("button", 0)))
	if kind == "joy_axis":
		var sign := "+" if float(binding.get("value", 0.0)) >= 0.0 else "-"
		return "joy_axis:" + str(int(binding.get("axis", 0))) + ":" + sign
	return kind


static func _arrays_match(a: Array, b: Array) -> bool:
	if a.size() != b.size():
		return false
	for i in range(a.size()):
		if typeof(a[i]) != TYPE_DICTIONARY or typeof(b[i]) != TYPE_DICTIONARY:
			return false
		if not Controls.bindings_equal(a[i], b[i]):
			return false
	return true


static func _all_defaults(manager) -> bool:
	var defaults: Dictionary = Controls.default_bindings()
	for action_id: String in Controls.action_ids():
		for device: String in [Controls.DEVICE_KEYBOARD, Controls.DEVICE_CONTROLLER]:
			if not _arrays_match(
				manager.get_binding(action_id, device), defaults[action_id][device]
			):
				return false
	return true


static func _test_every_action_has_both_defaults(fail: Callable) -> void:
	var seen_ids: Array = []
	for action: Dictionary in Controls.actions():
		var action_id := String(action.get("id", ""))
		if action_id.is_empty() or seen_ids.has(action_id):
			fail.call("an action has no id or repeats an id: " + action_id)
		seen_ids.append(action_id)
		if String(action.get("name", "")).strip_edges().is_empty():
			fail.call("an action has no plain name: " + action_id)
		if String(action.get("description", "")).strip_edges().is_empty():
			fail.call("an action has no description: " + action_id)
		if String(action.get("description", "")).contains("PLACEHOLDER"):
			fail.call("an action description is still a placeholder: " + action_id)
		if not Controls.SECTION_ORDER.has(String(action.get("section", ""))):
			fail.call("an action has no options section: " + action_id)
		var contexts: Array = action.get("contexts", [])
		if contexts.is_empty():
			fail.call("an action has no active screen context: " + action_id)
		var keys: Array = action.get("keyboard", [])
		var pads: Array = action.get("controller", [])
		if keys.is_empty():
			fail.call("an action has no keyboard or mouse default: " + action_id)
		if pads.is_empty():
			fail.call("an action has no controller default: " + action_id)
		var has_key := false
		for raw: Variant in keys:
			if typeof(raw) != TYPE_DICTIONARY:
				fail.call("a keyboard default is not a binding: " + action_id)
				continue
			if String(raw.get("kind", "")) == "key":
				has_key = true
			if Controls.binding_label(raw).is_empty():
				fail.call("a keyboard binding has no plain label: " + action_id)
		if not has_key:
			fail.call("an action has no keyboard key default, only a mouse button: " + action_id)
		var has_pad := false
		for raw: Variant in pads:
			if typeof(raw) != TYPE_DICTIONARY:
				fail.call("a controller default is not a binding: " + action_id)
				continue
			var kind := String(raw.get("kind", ""))
			if kind == "joy_button" or kind == "joy_axis":
				has_pad = true
			if Controls.binding_label(raw).is_empty():
				fail.call("a controller binding has no plain label: " + action_id)
		if not has_pad:
			fail.call("an action has no controller button or stick default: " + action_id)
	# The action list covers the asks for movement, town services, fight and panels.
	for wanted: String in [
		"move_up",
		"move_down",
		"move_left",
		"move_right",
		"interact",
		"confirm",
		"cancel",
		"inventory",
		"character",
		"map",
		"talk",
		"chat",
		"shop",
		"bank",
		"work",
		"rest",
		"join_event",
		"options",
		"fight_parry",
		"fight_move_1",
		"fight_move_10",
	]:
		if not seen_ids.has(wanted):
			fail.call("the input map is missing a needed action: " + wanted)


static func _test_no_two_defaults_collide_on_same_device(fail: Callable) -> void:
	var all_actions: Array = Controls.actions()
	for context: String in ["town", "fight", "menu"]:
		var used: Dictionary = {}
		for action: Dictionary in all_actions:
			if not (action.get("contexts", []) as Array).has(context):
				continue
			var action_id := String(action.get("id", ""))
			for device: String in [Controls.DEVICE_KEYBOARD, Controls.DEVICE_CONTROLLER]:
				for raw: Variant in action.get(device, []):
					if typeof(raw) != TYPE_DICTIONARY:
						continue
					var key := context + ":" + device + ":" + _binding_key(raw)
					if used.has(key):
						fail.call(
							(
								"two defaults collide on "
								+ key
								+ ": "
								+ String(used[key])
								+ " and "
								+ action_id
							)
						)
					else:
						used[key] = action_id
	# A shared button across screens is meant, for example X in town and fight.
	var town_x := {"kind": "joy_button", "button": JOY_BUTTON_X}
	var manager = Controls.new(_temp_path("collide"))
	if (
		manager.conflicting_action("attack", Controls.DEVICE_CONTROLLER, town_x)
		!= "fight_move_1"
	):
		# They are on different screens, so there is no conflict.
		pass
	if not manager.conflicting_action("attack", Controls.DEVICE_CONTROLLER, town_x).is_empty():
		fail.call("a town button wrongly conflicts with a fight-only action")
	if not manager.conflicting_action("attack", Controls.DEVICE_CONTROLLER, town_x).is_empty():
		fail.call("the town attack check changed")


static func _test_input_map_is_installed(fail: Callable) -> void:
	var path := _temp_path("inputmap")
	_remove_file(path)
	var manager = Controls.new(path)
	for action_id: String in Controls.action_ids():
		if not InputMap.has_action(action_id):
			fail.call("the InputMap has no action: " + action_id)
			continue
		var events: Array = InputMap.action_get_events(action_id)
		var has_keyboard := false
		var has_controller := false
		for event: InputEvent in events:
			if event is InputEventKey or event is InputEventMouseButton:
				has_keyboard = true
			if event is InputEventJoypadButton or event is InputEventJoypadMotion:
				has_controller = true
		if not has_keyboard:
			fail.call("the InputMap action has no keyboard or mouse event: " + action_id)
		if not has_controller:
			fail.call("the InputMap action has no controller event: " + action_id)
	if manager != null:
		pass


static func _test_rebinding_changes_only_one_action(fail: Callable) -> void:
	var path := _temp_path("rebind")
	_remove_file(path)
	var manager = Controls.new(path)
	var defaults: Dictionary = Controls.default_bindings()
	var new_binding := {"kind": "key", "code": KEY_Z}
	if not manager.conflicting_action("move_up", Controls.DEVICE_KEYBOARD, new_binding).is_empty():
		fail.call("the new key Z was already used on the town screen")
	if not manager.set_binding("move_up", Controls.DEVICE_KEYBOARD, new_binding):
		fail.call("rebinding move up to Z failed")
	var move_up_keys: Array = manager.get_binding("move_up", Controls.DEVICE_KEYBOARD)
	if move_up_keys.size() != 1 or not Controls.bindings_equal(move_up_keys[0], new_binding):
		fail.call("rebinding did not change move up to Z")
	for action_id: String in Controls.action_ids():
		if action_id == "move_up":
			continue
		for device: String in [Controls.DEVICE_KEYBOARD, Controls.DEVICE_CONTROLLER]:
			if not _arrays_match(manager.get_binding(action_id, device), defaults[action_id][device]):
				fail.call("rebinding move up changed another action: " + action_id + "/" + device)
	if not FileAccess.file_exists(path):
		fail.call("the rebinding was not saved to disk")
	var loaded = Controls.new(path)
	if loaded.load_status != "loaded":
		fail.call("the saved controls file did not load: " + loaded.load_status)
	var loaded_keys: Array = loaded.get_binding("move_up", Controls.DEVICE_KEYBOARD)
	if loaded_keys.size() != 1 or not Controls.bindings_equal(loaded_keys[0], new_binding):
		fail.call("the saved key Z did not load at start")
	var new_pad := {"kind": "joy_button", "button": JOY_BUTTON_GUIDE}
	if not loaded.set_binding("move_up", Controls.DEVICE_CONTROLLER, new_pad):
		fail.call("rebinding move up to a controller button failed")
	var pad_bindings: Array = loaded.get_binding("move_up", Controls.DEVICE_CONTROLLER)
	if pad_bindings.size() != 1 or not Controls.bindings_equal(pad_bindings[0], new_pad):
		fail.call("rebinding move up did not change its controller button")
	var loaded_again = Controls.new(path)
	var reloaded_pad: Array = loaded_again.get_binding("move_up", Controls.DEVICE_CONTROLLER)
	if reloaded_pad.size() != 1 or not Controls.bindings_equal(reloaded_pad[0], new_pad):
		fail.call("the saved controller binding did not load at start")
	_remove_file(path)


static func _test_conflict_detection(fail: Callable) -> void:
	var path := _temp_path("conflict")
	_remove_file(path)
	var manager = Controls.new(path)
	var key_s := {"kind": "key", "code": KEY_S}
	var conflict: String = manager.conflicting_action("move_up", Controls.DEVICE_KEYBOARD, key_s)
	if conflict != "move_down":
		fail.call("binding move up to S did not report a clash with move down: " + conflict)
	if manager.set_binding("move_up", Controls.DEVICE_KEYBOARD, key_s, false):
		fail.call("a clashing binding was accepted without replace")
	var keys_after: Array = manager.get_binding("move_up", Controls.DEVICE_KEYBOARD)
	if keys_after.size() != 1 or int(keys_after[0].get("code", 0)) != KEY_W:
		fail.call("a refused clash changed move up")
	if not manager.set_binding("move_up", Controls.DEVICE_KEYBOARD, key_s, true):
		fail.call("replacing a clashing binding failed")
	var moved_w: Array = manager.get_binding("move_down", Controls.DEVICE_KEYBOARD)
	if moved_w.size() != 1 or int(moved_w[0].get("code", 0)) != KEY_W:
		fail.call("replace did not give move down the old move up key")
	var pad_a := {"kind": "joy_button", "button": JOY_BUTTON_A}
	if manager.conflicting_action("move_up", Controls.DEVICE_CONTROLLER, pad_a) != "interact":
		fail.call("controller conflict detection missed the shared A button in town")
	_remove_file(path)


static func _test_reset_one_and_all(fail: Callable) -> void:
	var path := _temp_path("reset")
	_remove_file(path)
	var manager = Controls.new(path)
	manager.set_binding("move_up", Controls.DEVICE_KEYBOARD, {"kind": "key", "code": KEY_Z})
	manager.set_binding("move_down", Controls.DEVICE_KEYBOARD, {"kind": "key", "code": KEY_H})
	manager.reset_action("move_up")
	var defaults: Dictionary = Controls.default_bindings()
	if not _arrays_match(
		manager.get_binding("move_up", Controls.DEVICE_KEYBOARD),
		defaults["move_up"][Controls.DEVICE_KEYBOARD],
	):
		fail.call("reset one did not restore move up")
	var down_keys: Array = manager.get_binding("move_down", Controls.DEVICE_KEYBOARD)
	if down_keys.size() != 1 or int(down_keys[0].get("code", 0)) != KEY_H:
		fail.call("reset one changed an unrelated action")
	manager.reset_all()
	if not _all_defaults(manager):
		fail.call("reset all did not restore every action to defaults")
	var loaded = Controls.new(path)
	if not _all_defaults(loaded):
		fail.call("reset all was not saved to disk")
	_remove_file(path)


static func _test_missing_old_and_broken_saves_fall_back(fail: Callable) -> void:
	var path := _temp_path("broken")
	_remove_file(path)
	var missing = Controls.new(path)
	if missing.load_status != "missing" or not _all_defaults(missing):
		fail.call("a missing save file did not start from defaults")
	_write_text(path, "{ not valid json")
	var broken = Controls.new(path)
	if broken.load_status != "broken" or not _all_defaults(broken):
		fail.call("a broken save file did not fall back to defaults cleanly")
	_write_text(path, JSON.stringify({"version": 0, "bindings": {"move_up": {}}}))
	var old = Controls.new(path)
	if old.load_status != "old" or not _all_defaults(old):
		fail.call("an old save file did not fall back to defaults")
	_write_text(
		path,
		JSON.stringify(
			{
				"version": 1,
				"bindings": {
					"move_up": {
						"keyboard": [{"kind": "key", "code": "not a key"}],
						"controller": "not a list",
					}
				},
			}
		)
	)
	var bad_row = Controls.new(path)
	if not _all_defaults(bad_row):
		fail.call("a malformed binding row did not fall back to defaults")
	_write_text(
		path,
		JSON.stringify(
			{
				"version": 1,
				"bindings": {
					"move_up": {"keyboard": [{"kind": "key", "code": KEY_Z}]},
					"old_removed_action": {"keyboard": [{"kind": "key", "code": KEY_Q}]},
				},
			}
		)
	)
	var partial = Controls.new(path)
	var partial_keys: Array = partial.get_binding("move_up", Controls.DEVICE_KEYBOARD)
	if partial_keys.size() != 1 or int(partial_keys[0].get("code", 0)) != KEY_Z:
		fail.call("a valid saved binding in a partial file was not loaded")
	if not _arrays_match(
		partial.get_binding("move_down", Controls.DEVICE_KEYBOARD),
		Controls.default_bindings()["move_down"][Controls.DEVICE_KEYBOARD],
	):
		fail.call("a missing action in a partial save did not use its default")
	_remove_file(path)


static func _test_keyboard_and_controller_trigger_same_action(fail: Callable) -> void:
	var path := _temp_path("sameaction")
	_remove_file(path)
	var manager = Controls.new(path)
	var key_e := InputEventKey.new()
	key_e.keycode = KEY_E
	key_e.pressed = true
	var joy_a := InputEventJoypadButton.new()
	joy_a.button_index = JOY_BUTTON_A
	joy_a.pressed = true
	var key_action: String = manager.action_for_event(key_e, ["town"])
	var pad_action: String = manager.action_for_event(joy_a, ["town"])
	if key_action != "interact" or pad_action != "interact" or key_action != pad_action:
			fail.call(
				"key E and controller A did not trigger the same action: "
				+ key_action
				+ "/"
				+ pad_action
			)
	if not InputMap.event_is_action(key_e, "interact"):
		fail.call("InputMap did not match key E to interact")
	if not InputMap.event_is_action(joy_a, "interact"):
		fail.call("InputMap did not match controller A to interact")
	var key_w := InputEventKey.new()
	key_w.keycode = KEY_W
	key_w.pressed = true
	var stick_up := InputEventJoypadMotion.new()
	stick_up.axis = JOY_AXIS_LEFT_Y
	stick_up.axis_value = -1.0
	if (
		manager.action_for_event(key_w, ["town"]) != "move_up"
		or manager.action_for_event(stick_up, ["town"]) != "move_up"
	):
		fail.call("key W and left stick up did not trigger move up")
	var key_space := InputEventKey.new()
	key_space.keycode = KEY_SPACE
	key_space.pressed = true
	var pad_l3 := InputEventJoypadButton.new()
	pad_l3.button_index = JOY_BUTTON_LEFT_STICK
	pad_l3.pressed = true
	if (
		manager.action_for_event(key_space, ["fight"]) != "fight_parry"
		or manager.action_for_event(pad_l3, ["fight"]) != "fight_parry"
	):
		fail.call("key Space and controller L3 did not trigger parry")
	var key_1 := InputEventKey.new()
	key_1.keycode = KEY_1
	key_1.pressed = true
	var pad_x := InputEventJoypadButton.new()
	pad_x.button_index = JOY_BUTTON_X
	pad_x.pressed = true
	if (
		manager.action_for_event(key_1, ["fight"]) != "fight_move_1"
		or manager.action_for_event(pad_x, ["fight"]) != "fight_move_1"
	):
		fail.call("key 1 and controller X did not trigger fight move 1")
	_remove_file(path)


static func _minimal_view(extra: Dictionary = {}) -> Dictionary:
	var out := {
		"title": "",
		"text": "",
		"page": false,
		"party": {"roles": [], "stats": {}, "health": {}, "items": [], "characters": {}},
		"journal": [],
		"buttons": [],
		"map": "town",
		"you": {"x": 16, "y": 14},
	}
	for key: Variant in extra:
		out[key] = extra[key]
	return out


static func _press_key(client, code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	client._unhandled_input(event)


static func _press_joy(client, button: JoyButton) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = true
	client._unhandled_input(event)


static func _press_axis(client, axis: JoyAxis, value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.axis = axis
	event.axis_value = value
	client._unhandled_input(event)


static func _last_sent(sent: Array) -> Dictionary:
	if sent.is_empty():
		return {}
	return sent[sent.size() - 1]


static func _expect_action(
	sent: Array, action: String, fail: Callable, label: String
) -> Dictionary:
	var last := _last_sent(sent)
	if String(last.get("action", "")) != action:
		fail.call(label + " did not send " + action + "; sent " + str(last))
	return last


static func _test_client_movement_and_actions(root: Node, fail: Callable) -> void:
	var path := _temp_path("client")
	_remove_file(path)
	var client = ClientScene.instantiate()
	client.address = ""
	client.controls_path = path
	root.add_child(client)
	var sent: Array = []
	client.link = func(message: Dictionary) -> void: sent.append(message)
	client.receive_view(_minimal_view())
	if not client.town_visible():
		fail.call("the client town did not show for the controls test")
		return
	if client.input_device_text() != "Input: Keyboard and mouse":
		fail.call("the device label did not start on keyboard and mouse: " + client.input_device_text())
	sent.clear()
	_press_key(client, KEY_W)
	var walked := _expect_action(sent, "walk", fail, "keyboard W")
	var to: Dictionary = walked.get("payload", {}).get("to", {})
	if int(to.get("x", -1)) != 16 or int(to.get("y", -1)) != 13:
		fail.call("keyboard W did not walk one tile up: " + str(to))
	sent.clear()
	_press_axis(client, JOY_AXIS_LEFT_Y, -1.0)
	var walked_pad := _expect_action(sent, "walk", fail, "controller left stick up")
	var to_pad: Dictionary = walked_pad.get("payload", {}).get("to", {})
	if int(to_pad.get("x", -1)) != 16 or int(to_pad.get("y", -1)) != 13:
		fail.call("controller left stick up did not walk one tile up: " + str(to_pad))
	if client.input_device_text() != "Input: Controller":
		fail.call("the device label did not switch to controller: " + client.input_device_text())
	sent.clear()
	_press_joy(client, JOY_BUTTON_A)
	_expect_action(sent, "press", fail, "controller A")
	sent.clear()
	_press_key(client, KEY_E)
	_expect_action(sent, "press", fail, "key E")
	if client.input_device_text() != "Input: Keyboard and mouse":
		fail.call("the device label did not switch back to keyboard and mouse")
	sent.clear()
	_press_joy(client, JOY_BUTTON_X)
	_expect_action(sent, "start_fight", fail, "controller X attack")
	sent.clear()
	_press_axis(client, JOY_AXIS_TRIGGER_LEFT, 1.0)
	_expect_action(sent, "shop", fail, "controller LT shop")
	sent.clear()
	_press_axis(client, JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_expect_action(sent, "bank", fail, "controller RT bank")
	sent.clear()
	_press_joy(client, JOY_BUTTON_DPAD_UP)
	_expect_action(sent, "work", fail, "controller D-pad up work")
	sent.clear()
	_press_joy(client, JOY_BUTTON_DPAD_DOWN)
	_expect_action(sent, "rest", fail, "controller D-pad down rest")
	sent.clear()
	_press_joy(client, JOY_BUTTON_RIGHT_SHOULDER)
	_expect_action(sent, "skills", fail, "controller RB character")
	if not client._sheet.visible:
		fail.call("the character action did not show the sheet")
	_press_joy(client, JOY_BUTTON_LEFT_SHOULDER)
	if client._sheet.visible:
		fail.call("the bag action did not hide the sheet")
	_press_joy(client, JOY_BUTTON_BACK)
	if not client._map_line.visible or not client._map_line.text.contains("Map: town"):
		fail.call("the map action did not show the map line: " + client._map_line.text)
	_press_joy(client, JOY_BUTTON_LEFT_STICK)
	if not client._command.text.begins_with("say "):
		fail.call("the talk action did not prepare the say line: " + client._command.text)
	_press_joy(client, JOY_BUTTON_RIGHT_STICK)
	if not client._command.has_focus():
		fail.call("the chat action did not focus the chat line")
	sent.clear()
	_press_joy(client, JOY_BUTTON_B)
	_expect_action(sent, "stop", fail, "controller B cancel")
	_press_joy(client, JOY_BUTTON_START)
	if not client.options_open():
		fail.call("controller Start did not open the options panel")
	_press_joy(client, JOY_BUTTON_START)
	if client.options_open():
		fail.call("controller Start did not close the options panel")
	sent.clear()
	_press_key(client, KEY_O)
	if not client.options_open():
		fail.call("key O did not open the options panel")
	_press_key(client, KEY_ESCAPE)
	if client.options_open():
		fail.call("Escape did not close the options panel")
	client.queue_free()
	_remove_file(path)


static func _test_fight_actions_wired(root: Node, fail: Callable) -> void:
	var path := _temp_path("fight")
	_remove_file(path)
	var fight_view = FightViewScene.instantiate()
	root.add_child(fight_view)
	var moved: Array = []
	fight_view.moved.connect(
		func(id: String, parts: Dictionary) -> void: moved.append({"id": id, "parts": parts})
	)
	fight_view.state = {
		"finished": false,
		"picks": {},
		"buttons": [
			{"id": "table:m1", "parts": {"distance": "close"}, "disabled": false},
		],
	}
	if not fight_view.trigger_number(1):
		fail.call("fight move 1 did not trigger the table move")
	elif moved.is_empty() or String(moved[0].get("id", "")) != "table:m1":
		fail.call("fight move 1 emitted the wrong move: " + str(moved))
	var picked: Array = []
	fight_view.picked.connect(func(id: String) -> void: picked.append(id))
	fight_view.state = {
		"finished": false,
		"picks": {
			"stage": "start",
			"offers": [{"id": "m3", "disabled": false}],
		},
		"buttons": [],
	}
	if not fight_view.trigger_number(1) or picked != ["m3"]:
		fail.call("fight move 1 did not pick the first offered card: " + str(picked))
	var parried: Array = []
	fight_view.pressed.connect(func() -> void: parried.append(true))
	fight_view.state = {"finished": false, "parry": {"windup": true}, "buttons": [], "picks": {}}
	if not fight_view.try_parry() or parried.is_empty():
		fail.call("the parry action did not press the fight parry")
	fight_view.queue_free()
	var client = ClientScene.instantiate()
	client.address = ""
	client.controls_path = path
	root.add_child(client)
	var sent: Array = []
	client.link = func(message: Dictionary) -> void: sent.append(message)
	client._fight.state = {
		"finished": false,
		"picks": {},
		"buttons": [
			{"id": "table:m2", "parts": {"distance": "near"}, "disabled": false},
		],
	}
	if not client._handle_fight_action("fight_move_2"):
		fail.call("the client did not handle fight move 2")
	var sent_action := _expect_action(sent, "fight_move", fail, "fight move 2")
	if String(sent_action.get("payload", {}).get("id", "")) != "table:m2":
		fail.call("fight move 2 sent the wrong move: " + str(sent_action))
	client.queue_free()
	_remove_file(path)


static func _test_options_panel(root: Node, fail: Callable) -> void:
	var path := _temp_path("panel")
	_remove_file(path)
	var manager = Controls.new(path)
	var panel = OptionsScene.instantiate()
	root.add_child(panel)
	panel.setup(manager)
	panel.open()
	if not panel.is_open():
		fail.call("the options panel did not open")
	if panel.row_count() != Controls.action_ids().size():
		fail.call("the options panel does not show every action")
	for action_id: String in Controls.action_ids():
		var key_button: Button = panel.binding_button(action_id, Controls.DEVICE_KEYBOARD)
		var pad_button: Button = panel.binding_button(action_id, Controls.DEVICE_CONTROLLER)
		var reset_button: Button = panel.reset_button(action_id)
		if key_button == null or pad_button == null or reset_button == null:
			fail.call("the options panel is missing a row control for " + action_id)
			continue
		if not key_button.text.begins_with("Keyboard:"):
			fail.call("a keyboard button does not name its binding: " + key_button.text)
		if not pad_button.text.begins_with("Controller:"):
			fail.call("a controller button does not name its binding: " + pad_button.text)
	panel.begin_rebind("move_up", Controls.DEVICE_KEYBOARD)
	var key_z := InputEventKey.new()
	key_z.keycode = KEY_Z
	key_z.pressed = true
	panel._input(key_z)
	var up_keys: Array = manager.get_binding("move_up", Controls.DEVICE_KEYBOARD)
	if up_keys.size() != 1 or int(up_keys[0].get("code", 0)) != KEY_Z:
		fail.call("pressing Z in the options panel did not bind move up")
	if not panel.binding_button("move_up", Controls.DEVICE_KEYBOARD).text.contains("Z"):
		fail.call("the options row did not show the new Z binding")
	if not FileAccess.file_exists(path):
		fail.call("the options panel did not save the new binding")
	# Pressing a key used by another action warns; cancel keeps both bindings.
	panel.begin_rebind("move_down", Controls.DEVICE_KEYBOARD)
	panel._input(key_z)
	if not panel.warning_visible():
		fail.call("the options panel did not warn on a used key")
	if not panel.warning_text().contains("Move up"):
		fail.call("the options warning does not name the other action: " + panel.warning_text())
	panel._cancel_warning.pressed.emit()
	if panel.warning_visible():
		fail.call("cancel warning did not hide the warning")
	var down_keys: Array = manager.get_binding("move_down", Controls.DEVICE_KEYBOARD)
	if down_keys.size() != 1 or int(down_keys[0].get("code", 0)) != KEY_S:
		fail.call("cancel warning changed move down")
	# Same clash, then Replace swaps the old binding to the other action.
	panel.begin_rebind("move_down", Controls.DEVICE_KEYBOARD)
	panel._input(key_z)
	if not panel.warning_visible():
		fail.call("the options panel did not warn again on the same key")
	panel._replace.pressed.emit()
	if panel.warning_visible():
		fail.call("replace did not hide the warning")
	down_keys = manager.get_binding("move_down", Controls.DEVICE_KEYBOARD)
	if down_keys.size() != 1 or int(down_keys[0].get("code", 0)) != KEY_Z:
		fail.call("replace did not bind move down to Z")
	var swapped_up: Array = manager.get_binding("move_up", Controls.DEVICE_KEYBOARD)
	if swapped_up.size() != 1 or int(swapped_up[0].get("code", 0)) != KEY_S:
		fail.call("replace did not give move up the old move down key")
	var reset_button: Button = panel.reset_button("move_down")
	reset_button.pressed.emit()
	var defaults: Dictionary = Controls.default_bindings()
	if not _arrays_match(
		manager.get_binding("move_down", Controls.DEVICE_KEYBOARD),
		defaults["move_down"][Controls.DEVICE_KEYBOARD],
	):
		fail.call("the Reset row button did not restore move down")
	if not _arrays_match(
		manager.get_binding("move_up", Controls.DEVICE_KEYBOARD),
		defaults["move_up"][Controls.DEVICE_KEYBOARD],
	):
		fail.call("resetting move down left a clash on move up")
	panel.begin_rebind("move_up", Controls.DEVICE_KEYBOARD)
	panel._input(key_z)
	panel._reset_all_button.pressed.emit()
	if not _all_defaults(manager):
		fail.call("Reset all to defaults in the panel did not restore every action")
	# Keyboard Arrow and controller D-pad move the menu focus.
	panel.open()
	var first_focus: Control = panel.get_viewport().gui_get_focus_owner()
	var arrow_down := InputEventKey.new()
	arrow_down.keycode = KEY_DOWN
	arrow_down.pressed = true
	panel._input(arrow_down)
	var after_arrow: Control = panel.get_viewport().gui_get_focus_owner()
	if after_arrow == null or after_arrow == first_focus:
		fail.call("the menu down key did not move the options focus")
	var dpad_down := InputEventJoypadButton.new()
	dpad_down.button_index = JOY_BUTTON_DPAD_DOWN
	dpad_down.pressed = true
	panel._input(dpad_down)
	var after_dpad: Control = panel.get_viewport().gui_get_focus_owner()
	if after_dpad == null or after_dpad == after_arrow:
		fail.call("controller D-pad down did not move the options focus")
	panel.close()
	if panel.is_open():
		fail.call("the options panel did not close")
	panel.queue_free()
	_remove_file(path)


static func _test_manual_lists_every_action(fail: Callable) -> void:
	var doc_path := ProjectSettings.globalize_path("res://").path_join(
		"../docs/CONTROLS.md"
	).simplify_path()
	var text := FileAccess.get_file_as_string(doc_path)
	if text.is_empty():
		fail.call("docs/CONTROLS.md is missing or empty at " + doc_path)
		return
	for action: Dictionary in Controls.actions():
		var plain_name := String(action.get("name", ""))
		if text.find(plain_name) < 0:
			fail.call("docs/CONTROLS.md does not list the action: " + plain_name)
	for phrase: String in [
		"Keyboard and mouse defaults",
		"Controller defaults",
		"What each button does",
		"Change a binding",
		"Replace",
		"Reset all",
		"broken",
	]:
		if text.find(phrase) < 0:
			fail.call("docs/CONTROLS.md is missing the section or word: " + phrase)
