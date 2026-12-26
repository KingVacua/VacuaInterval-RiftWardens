extends RefCounted
## The one input map for Unacceptable Online. Every action the game uses lives here:
## its plain name, its short description, its keyboard and mouse defaults and
## its controller defaults. The options panel, the manuals and the headless
## checks all read this same list.
##
## Bindings are saved as plain JSON under user://controls.json. A missing, old
## or broken file falls back to the defaults without a crash. The manager also
## installs every action into Godot's InputMap, so keyboard, mouse and joypad
## events for one action stay together.
##
## Buttons may do different jobs on different screens, the way most games work:
## X is the town attack and fight move 1, LB is the bag in town and fight move 3
## in a fight. Each action names the screen contexts where it is active, and a
## conflict check only warns when two actions can be active on the same screen.

signal changed
signal device_changed(device: String)

const SAVE_PATH := "user://controls.json"
const SAVE_VERSION := 1
const MAX_SAVE_BYTES := 65536
const MAX_WHOLE := 1000000000
const MAX_KEY_CODE := 2147483647
const MAX_BINDINGS_PER_DEVICE := 4
const MAX_LOAD_ENTRIES := 64
const MAX_LOAD_NOTES := 32
const BACKUP_SUFFIX := ".bak"
const TEMP_SUFFIX := ".tmp"
const DEVICE_KEYBOARD := "keyboard"
const DEVICE_CONTROLLER := "controller"
const SECTION_ORDER := ["Movement", "Town", "Fight", "Menus"]
const FIGHT_MOVE_KEYS := [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9, KEY_0]
const FIGHT_MOVE_CONTROLLERS := [
	{"kind": "joy_button", "button": JOY_BUTTON_X},
	{"kind": "joy_button", "button": JOY_BUTTON_Y},
	{"kind": "joy_button", "button": JOY_BUTTON_LEFT_SHOULDER},
	{"kind": "joy_button", "button": JOY_BUTTON_RIGHT_SHOULDER},
	{"kind": "joy_axis", "axis": JOY_AXIS_TRIGGER_LEFT, "value": 1.0},
	{"kind": "joy_axis", "axis": JOY_AXIS_TRIGGER_RIGHT, "value": 1.0},
	{"kind": "joy_axis", "axis": JOY_AXIS_RIGHT_X, "value": -1.0},
	{"kind": "joy_axis", "axis": JOY_AXIS_RIGHT_Y, "value": -1.0},
	{"kind": "joy_axis", "axis": JOY_AXIS_RIGHT_Y, "value": 1.0},
	{"kind": "joy_axis", "axis": JOY_AXIS_RIGHT_X, "value": 1.0},
]

const BASE_ACTIONS := [
	{
		"id": "move_up",
		"name": "Move up",
		"description": "Move the character up.",
		"section": "Movement",
		"contexts": ["town"],
		"keyboard": [{"kind": "key", "code": KEY_W}],
		"controller": [{"kind": "joy_axis", "axis": JOY_AXIS_LEFT_Y, "value": -1.0}],
	},
	{
		"id": "move_down",
		"name": "Move down",
		"description": "Move the character down.",
		"section": "Movement",
		"contexts": ["town"],
		"keyboard": [{"kind": "key", "code": KEY_S}],
		"controller": [{"kind": "joy_axis", "axis": JOY_AXIS_LEFT_Y, "value": 1.0}],
	},
	{
		"id": "move_left",
		"name": "Move left",
		"description": "Move the character left.",
		"section": "Movement",
		"contexts": ["town"],
		"keyboard": [{"kind": "key", "code": KEY_A}],
		"controller": [{"kind": "joy_axis", "axis": JOY_AXIS_LEFT_X, "value": -1.0}],
	},
	{
		"id": "move_right",
		"name": "Move right",
		"description": "Move the character right.",
		"section": "Movement",
		"contexts": ["town"],
		"keyboard": [{"kind": "key", "code": KEY_D}],
		"controller": [{"kind": "joy_axis", "axis": JOY_AXIS_LEFT_X, "value": 1.0}],
	},
	{
		"id": "camera_zoom_in",
		"name": "Camera zoom in",
		"description": "Move the third-person camera closer to the player.",
		"section": "Movement",
		"contexts": ["town"],
		"keyboard": [{"kind": "key", "code": KEY_BRACKETRIGHT}],
		"controller": [{"kind": "joy_axis", "axis": JOY_AXIS_RIGHT_X, "value": 1.0}],
	},
	{
		"id": "camera_zoom_out",
		"name": "Camera zoom out",
		"description": "Move the third-person camera farther from the player.",
		"section": "Movement",
		"contexts": ["town"],
		"keyboard": [{"kind": "key", "code": KEY_BRACKETLEFT}],
		"controller": [{"kind": "joy_axis", "axis": JOY_AXIS_RIGHT_X, "value": -1.0}],
	},
	{
		"id": "interact",
		"name": "Use / interact",
		"description": "Use the tile under you, open the marked chapter, or use a service spot.",
		"section": "Town",
		"contexts": ["town"],
		"keyboard": [
			{"kind": "key", "code": KEY_E},
			{"kind": "mouse", "button": MOUSE_BUTTON_MIDDLE},
		],
		"controller": [{"kind": "joy_button", "button": JOY_BUTTON_A}],
	},
	{
		"id": "pick",
		"name": "Pick / click",
		"description": "Click a tile or card to pick it. With a controller, pick the tile under you.",
		"section": "Town",
		"contexts": ["town"],
		"keyboard": [
			{"kind": "key", "code": KEY_SPACE},
			{"kind": "mouse", "button": MOUSE_BUTTON_LEFT},
		],
		"controller": [{"kind": "joy_button", "button": JOY_BUTTON_Y}],
	},
	{
		"id": "attack",
		"name": "Attack / fight",
		"description": "Start a fight with the training partner when you stand next to them.",
		"section": "Town",
		"contexts": ["town"],
		"keyboard": [{"kind": "key", "code": KEY_F}],
		"controller": [{"kind": "joy_button", "button": JOY_BUTTON_X}],
	},
	{
		"id": "talk",
		"name": "Talk",
		"description": "Open the chat line with say ready to talk to nearby players.",
		"section": "Town",
		"contexts": ["town"],
		"keyboard": [{"kind": "key", "code": KEY_T}],
		"controller": [{"kind": "joy_button", "button": JOY_BUTTON_LEFT_STICK}],
	},
	{
		"id": "chat",
		"name": "Chat",
		"description": "Put the cursor in the chat line to type a message or command.",
		"section": "Town",
		"contexts": ["town"],
		"keyboard": [{"kind": "key", "code": KEY_ENTER}],
		"controller": [{"kind": "joy_button", "button": JOY_BUTTON_RIGHT_STICK}],
	},
	{
		"id": "inventory",
		"name": "Inventory / bag",
		"description": "Open or close your bag and character sheet.",
		"section": "Town",
		"contexts": ["town"],
		"keyboard": [{"kind": "key", "code": KEY_I}],
		"controller": [{"kind": "joy_button", "button": JOY_BUTTON_LEFT_SHOULDER}],
	},
	{
		"id": "character",
		"name": "Character / skills",
		"description": "Open your character sheet and skills.",
		"section": "Town",
		"contexts": ["town"],
		"keyboard": [{"kind": "key", "code": KEY_C}],
		"controller": [{"kind": "joy_button", "button": JOY_BUTTON_RIGHT_SHOULDER}],
	},
	{
		"id": "map",
		"name": "Map",
		"description": "Show the map name and where you are.",
		"section": "Town",
		"contexts": ["town"],
		"keyboard": [{"kind": "key", "code": KEY_M}],
		"controller": [{"kind": "joy_button", "button": JOY_BUTTON_BACK}],
	},
	{
		"id": "shop",
		"name": "Shop",
		"description": "Ask the shop for its stock and your wallet.",
		"section": "Town",
		"contexts": ["town"],
		"keyboard": [{"kind": "key", "code": KEY_P}],
		"controller": [{"kind": "joy_axis", "axis": JOY_AXIS_TRIGGER_LEFT, "value": 1.0}],
	},
	{
		"id": "bank",
		"name": "Bank",
		"description": "Ask the bank for your stored items.",
		"section": "Town",
		"contexts": ["town"],
		"keyboard": [{"kind": "key", "code": KEY_B}],
		"controller": [{"kind": "joy_axis", "axis": JOY_AXIS_TRIGGER_RIGHT, "value": 1.0}],
	},
	{
		"id": "work",
		"name": "Work",
		"description": "Do a work shift at the work spot.",
		"section": "Town",
		"contexts": ["town"],
		"keyboard": [{"kind": "key", "code": KEY_G}],
		"controller": [{"kind": "joy_button", "button": JOY_BUTTON_DPAD_UP}],
	},
	{
		"id": "rest",
		"name": "Rest",
		"description": "Rest at the rest spot to get your health back.",
		"section": "Town",
		"contexts": ["town"],
		"keyboard": [{"kind": "key", "code": KEY_R}],
		"controller": [{"kind": "joy_button", "button": JOY_BUTTON_DPAD_DOWN}],
	},
	{
		"id": "join_event",
		"name": "Join event",
		"description": "Take part in the world event active in this place.",
		"section": "Town",
		"contexts": ["town"],
		"keyboard": [{"kind": "key", "code": KEY_J}],
		"controller": [{"kind": "joy_button", "button": JOY_BUTTON_DPAD_LEFT}],
	},
	{
		"id": "skills_panel",
		"name": "Skills panel",
		"description": "Open or close the skills panel.",
		"section": "Town",
		"contexts": ["town"],
		"keyboard": [{"kind": "key", "code": KEY_K}],
		"controller": [{"kind": "joy_button", "button": JOY_BUTTON_DPAD_RIGHT}],
	},
	{
		"id": "character_sheet",
		"name": "Character sheet",
		"description": "Open or close the character sheet panel.",
		"section": "Town",
		"contexts": ["town"],
		"keyboard": [{"kind": "key", "code": KEY_V}],
		"controller": [{"kind": "joy_axis", "axis": JOY_AXIS_RIGHT_Y, "value": -1.0}],
	},
	{
		"id": "fight_parry",
		"name": "Parry",
		"description": "Press in the open window to parry the next hit.",
		"section": "Fight",
		"contexts": ["fight"],
		"keyboard": [{"kind": "key", "code": KEY_SPACE}],
		"controller": [{"kind": "joy_button", "button": JOY_BUTTON_LEFT_STICK}],
	},
	{
		"id": "menu_up",
		"name": "Menu up",
		"description": "Move the menu focus up.",
		"section": "Menus",
		"contexts": ["menu"],
		"keyboard": [{"kind": "key", "code": KEY_UP}],
		"controller": [{"kind": "joy_button", "button": JOY_BUTTON_DPAD_UP}],
	},
	{
		"id": "menu_down",
		"name": "Menu down",
		"description": "Move the menu focus down.",
		"section": "Menus",
		"contexts": ["menu"],
		"keyboard": [{"kind": "key", "code": KEY_DOWN}],
		"controller": [{"kind": "joy_button", "button": JOY_BUTTON_DPAD_DOWN}],
	},
	{
		"id": "menu_left",
		"name": "Menu left",
		"description": "Move the menu focus left.",
		"section": "Menus",
		"contexts": ["menu"],
		"keyboard": [{"kind": "key", "code": KEY_LEFT}],
		"controller": [{"kind": "joy_button", "button": JOY_BUTTON_DPAD_LEFT}],
	},
	{
		"id": "menu_right",
		"name": "Menu right",
		"description": "Move the menu focus right.",
		"section": "Menus",
		"contexts": ["menu"],
		"keyboard": [{"kind": "key", "code": KEY_RIGHT}],
		"controller": [{"kind": "joy_button", "button": JOY_BUTTON_DPAD_RIGHT}],
	},
	{
		"id": "confirm",
		"name": "Confirm",
		"description": "Press the focused button or pick a card.",
		"section": "Menus",
		"contexts": ["menu", "fight"],
		"keyboard": [{"kind": "key", "code": KEY_ENTER}],
		"controller": [{"kind": "joy_button", "button": JOY_BUTTON_A}],
	},
	{
		"id": "cancel",
		"name": "Cancel / close",
		"description": "Close a panel, leave a menu, or stop walking.",
		"section": "Menus",
		"contexts": ["town", "fight", "menu"],
		"keyboard": [
			{"kind": "key", "code": KEY_ESCAPE},
			{"kind": "mouse", "button": MOUSE_BUTTON_RIGHT},
		],
		"controller": [{"kind": "joy_button", "button": JOY_BUTTON_B}],
	},
	{
		"id": "options",
		"name": "Open settings",
		"description": "Open or close the settings screen.",
		"section": "Menus",
		"contexts": ["town", "fight", "menu"],
		"keyboard": [{"kind": "key", "code": KEY_O}],
		"controller": [{"kind": "joy_button", "button": JOY_BUTTON_START}],
	},
	{
		"id": "manual",
		"name": "Open manual",
		"description": "Open or close the in-game manual.",
		"section": "Menus",
		"contexts": ["town", "menu"],
		"keyboard": [{"kind": "key", "code": KEY_F1}],
		"controller": [{"kind": "joy_button", "button": JOY_BUTTON_MISC1}],
	},
]

## Where bindings are loaded and saved. Tests give a temporary path.
var save_path := SAVE_PATH
## The device of the last input event: "keyboard" or "controller".
var active_device := DEVICE_KEYBOARD
## action id -> {"keyboard": [binding...], "controller": [binding...]}
var bindings: Dictionary = {}
## What the last load did, for plain diagnostics and tests.
var load_status := "defaults"
## Plain one-line notes naming each dropped or recovered bad binding.
var load_notes: Array = []
## Plain one-line error from the last failed argument or save.
var last_error := ""


func _init(path := "") -> void:
	if not path.is_empty():
		save_path = path
	bindings = default_bindings()
	load_from_disk()


## The full ordered action list: the base actions plus the ten fight moves.
static func actions() -> Array:
	var out: Array = BASE_ACTIONS.duplicate(true)
	for i in range(FIGHT_MOVE_KEYS.size()):
		out.append(
			{
				"id": "fight_move_" + str(i + 1),
				"name": "Fight move " + str(i + 1),
				"description": "Use fight move " + str(i + 1) + ".",
				"section": "Fight",
				"contexts": ["fight"],
				"keyboard": [{"kind": "key", "code": int(FIGHT_MOVE_KEYS[i])}],
				"controller": [(FIGHT_MOVE_CONTROLLERS[i] as Dictionary).duplicate(true)],
			}
		)
	return out


static func action_ids() -> Array:
	var ids: Array = []
	for action: Dictionary in actions():
		ids.append(String(action.get("id", "")))
	return ids


static func action_def(action_id: String) -> Dictionary:
	for action: Dictionary in actions():
		if String(action.get("id", "")) == action_id:
			return action
	return {}


static func action_name(action_id: String) -> String:
	return String(action_def(action_id).get("name", action_id))


static func action_contexts(action_id: String) -> Array:
	return action_def(action_id).get("contexts", [])


static func default_bindings() -> Dictionary:
	var out: Dictionary = {}
	for action: Dictionary in actions():
		var action_id := String(action.get("id", ""))
		out[action_id] = {
			"keyboard": (action.get("keyboard", []) as Array).duplicate(true),
			"controller": (action.get("controller", []) as Array).duplicate(true),
		}
	return out


static func _plain_key(raw: Variant) -> String:
	var text := String(raw)
	var out := ""
	for i in range(mini(text.length(), 32)):
		var code := text.unicode_at(i)
		if code >= 32 and code != 127:
			out += text.substr(i, 1)
	if text.length() > 32:
		out += "..."
	return out if not out.is_empty() else "(empty)"


func _add_note(line: String) -> void:
	var clean := line.replace("\n", " ").replace("\r", " ").replace("\t", " ")
	if load_notes.size() < MAX_LOAD_NOTES:
		load_notes.append(clean)
	elif load_notes.size() == MAX_LOAD_NOTES:
		load_notes.append("More bad bindings were ignored.")


func _read_doc(path: String) -> Dictionary:
	var out := {"state": "missing", "raw": { }}
	if path.is_empty() or not FileAccess.file_exists(path):
		return out
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		out["state"] = "broken"
		return out
	if file.get_length() <= 0 or file.get_length() > MAX_SAVE_BYTES:
		file.close()
		out["state"] = "broken"
		return out
	var text := file.get_as_text()
	file.close()
	if text.is_empty():
		out["state"] = "broken"
		return out
	var parser := JSON.new()
	if parser.parse(text) != OK:
		out["state"] = "broken"
		return out
	var raw: Variant = parser.data
	if typeof(raw) != TYPE_DICTIONARY:
		out["state"] = "broken"
		return out
	var data: Dictionary = raw
	if _whole(data.get("version", -1)) != SAVE_VERSION:
		out["state"] = "old"
		return out
	var raw_bindings: Variant = data.get("bindings", null)
	if typeof(raw_bindings) != TYPE_DICTIONARY:
		out["state"] = "broken"
		return out
	out["state"] = "ok"
	out["raw"] = raw_bindings
	return out


func _apply_loaded_bindings(saved: Dictionary) -> void:
	var known: Dictionary = {}
	for action: Dictionary in actions():
		var action_id := String(action.get("id", ""))
		known[action_id] = true
		var raw_row: Variant = saved.get(action_id, null)
		if raw_row == null:
			continue
		if typeof(raw_row) != TYPE_DICTIONARY:
			_add_note("Ignored " + action_id + ": action row is not an object; defaults used.")
			continue
		var row: Dictionary = raw_row
		for raw_device: Variant in row:
			var device_name := String(raw_device)
			if device_name != DEVICE_KEYBOARD and device_name != DEVICE_CONTROLLER:
				_add_note(
					"Ignored "
					+ action_id
					+ "/"
					+ _plain_key(device_name)
					+ ": unknown device."
				)
		for device: String in [DEVICE_KEYBOARD, DEVICE_CONTROLLER]:
			if not row.has(device):
				continue
			var raw_list: Variant = row.get(device)
			if typeof(raw_list) != TYPE_ARRAY:
				_add_note("Ignored " + action_id + "/" + device + ": not a list; default used.")
				continue
			if (raw_list as Array).is_empty():
				_add_note("Ignored " + action_id + "/" + device + ": empty list; default used.")
				continue
			var decoded := _decode_bindings(raw_list, device, action_id)
			if not decoded.is_empty():
				bindings[action_id][device] = decoded
	for raw_key: Variant in saved:
		var key_text := String(raw_key)
		if not known.has(key_text):
			_add_note("Ignored unknown action: " + _plain_key(key_text) + ".")


func _arrays_equal(a: Array, b: Array) -> bool:
	if a.size() != b.size():
		return false
	for i in range(a.size()):
		if typeof(a[i]) != TYPE_DICTIONARY or typeof(b[i]) != TYPE_DICTIONARY:
			return false
		if not bindings_equal(a[i], b[i]):
			return false
	return true


func _drop_conflicting_binding(
	action_id: String, device: String, binding: Dictionary, defaults: Dictionary
) -> void:
	var list: Array = bindings.get(action_id, {}).get(device, [])
	var kept: Array = []
	for raw: Variant in list:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		if bindings_equal(raw, binding):
			continue
		kept.append(raw)
	if kept.is_empty():
		kept = (defaults[action_id][device] as Array).duplicate(true)
	bindings[action_id][device] = kept


func _resolve_loaded_conflicts() -> void:
	var defaults := default_bindings()
	var all_actions := actions()
	var guard := 0
	while guard < 1024:
		guard += 1
		var changed := false
		for i in range(all_actions.size()):
			var action_a := String((all_actions[i] as Dictionary).get("id", ""))
			var contexts_a: Array = (all_actions[i] as Dictionary).get("contexts", [])
			for j in range(i + 1, all_actions.size()):
				var action_b := String((all_actions[j] as Dictionary).get("id", ""))
				if action_a.is_empty() or action_b.is_empty():
					continue
				if not contexts_overlap(
					contexts_a, (all_actions[j] as Dictionary).get("contexts", [])
				):
					continue
				for device: String in [DEVICE_KEYBOARD, DEVICE_CONTROLLER]:
					var b_list: Array = bindings.get(action_b, {}).get(device, [])
					var conflict_index := -1
					for index in range(b_list.size()):
						var raw_b: Variant = b_list[index]
						if typeof(raw_b) != TYPE_DICTIONARY:
							continue
						for raw_a: Variant in bindings.get(action_a, {}).get(device, []):
							if (
								typeof(raw_a) == TYPE_DICTIONARY
								and bindings_equal(raw_a, raw_b)
							):
								conflict_index = index
								break
						if conflict_index >= 0:
							break
					if conflict_index < 0:
						continue
					var b_is_default := _arrays_equal(b_list, defaults[action_b][device])
					var drop_action := action_a if b_is_default else action_b
					var other_action := action_b if drop_action == action_a else action_a
					var drop_binding: Dictionary = {}
					if drop_action == action_b:
						drop_binding = (b_list[conflict_index] as Dictionary).duplicate(true)
					else:
						for raw_a: Variant in bindings[action_a][device]:
							if (
								typeof(raw_a) == TYPE_DICTIONARY
								and bindings_equal(raw_a, b_list[conflict_index])
							):
								drop_binding = (raw_a as Dictionary).duplicate(true)
								break
					_drop_conflicting_binding(drop_action, device, drop_binding, defaults)
					_add_note(
						"Dropped "
						+ drop_action
						+ "/"
						+ device
						+ ": conflict with "
						+ other_action
						+ "."
					)
					changed = true
					break
				if changed:
					break
			if changed:
				break
		if not changed:
			break


func load_from_disk() -> void:
	bindings = default_bindings()
	load_status = "defaults"
	load_notes = []
	last_error = ""
	if save_path.is_empty():
		load_status = "missing"
		apply_to_input_map()
		return
	var primary := _read_doc(save_path)
	var primary_state := String(primary.get("state", "broken"))
	if primary_state == "ok":
		_apply_loaded_bindings(primary.get("raw", {}))
		load_status = "loaded"
		_resolve_loaded_conflicts()
		apply_to_input_map()
		return
	if primary_state == "old":
		load_status = "old"
		apply_to_input_map()
		return
	var backup := _read_doc(save_path + BACKUP_SUFFIX)
	if String(backup.get("state", "broken")) == "ok":
		_apply_loaded_bindings(backup.get("raw", {}))
		load_status = "recovered"
		_add_note(
			"Loaded controls from backup because the main file was " + primary_state + "."
		)
		_resolve_loaded_conflicts()
		apply_to_input_map()
		return
	if primary_state == "missing" and String(backup.get("state", "broken")) == "missing":
		load_status = "missing"
	else:
		load_status = "broken"
	apply_to_input_map()


func _write_temp(temp: String, text: String) -> bool:
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(text)
	file.flush()
	if file.get_error() != OK:
		file.close()
		DirAccess.remove_absolute(temp)
		return false
	file.close()
	return true


func _copy_atomic(from_path: String, to_path: String) -> bool:
	if not FileAccess.file_exists(from_path):
		return false
	var file := FileAccess.open(from_path, FileAccess.READ)
	if file == null:
		return false
	if file.get_length() <= 0 or file.get_length() > MAX_SAVE_BYTES:
		file.close()
		return false
	var text := file.get_as_text()
	file.close()
	var temp := to_path + TEMP_SUFFIX
	if not _write_temp(temp, text):
		return false
	if DirAccess.rename_absolute(temp, to_path) != OK:
		DirAccess.remove_absolute(temp)
		return false
	return true


func _clean_bindings_for_save() -> Dictionary:
	var defaults := default_bindings()
	var clean: Dictionary = {}
	for action: Dictionary in actions():
		var action_id := String(action.get("id", ""))
		clean[action_id] = {"keyboard": [], "controller": []}
		for device: String in [DEVICE_KEYBOARD, DEVICE_CONTROLLER]:
			var source: Variant = bindings.get(action_id, {}).get(device, [])
			var out: Array = []
			if typeof(source) == TYPE_ARRAY:
				for raw: Variant in source:
					if not _is_valid_binding(raw, device):
						continue
					var normal := _normal_binding(raw)
					var duplicate := false
					for existing: Variant in out:
						if bindings_equal(existing, normal):
							duplicate = true
							break
					if duplicate:
						continue
					if out.size() >= MAX_BINDINGS_PER_DEVICE:
						break
					out.append(normal)
			if out.is_empty():
				out = (defaults[action_id][device] as Array).duplicate(true)
			clean[action_id][device] = out
	return clean


func save_to_disk() -> bool:
	last_error = ""
	if save_path.is_empty():
		return false
	var data := {"version": SAVE_VERSION, "bindings": _clean_bindings_for_save()}
	var text := JSON.stringify(data, "  ")
	if text.to_utf8_buffer().size() > MAX_SAVE_BYTES:
		last_error = "Controls file is too large to save."
		return false
	var temp := save_path + TEMP_SUFFIX
	if not _write_temp(temp, text):
		last_error = "Could not write the controls file."
		return false
	var backup := save_path + BACKUP_SUFFIX
	if FileAccess.file_exists(save_path) and String(_read_doc(save_path).get("state", "broken")) == "ok":
		if not _copy_atomic(save_path, backup):
			DirAccess.remove_absolute(temp)
			last_error = "Could not update the controls backup."
			return false
	if DirAccess.rename_absolute(temp, save_path) != OK:
		DirAccess.remove_absolute(temp)
		last_error = "Could not replace the controls file."
		return false
	if not FileAccess.file_exists(backup):
		if not _copy_atomic(save_path, backup):
			last_error = "Could not create the controls backup."
			return false
	return true


func reset_action(action_id: String) -> void:
	last_error = ""
	var defaults := default_bindings()
	if not defaults.has(action_id):
		last_error = "Unknown action: " + _plain_key(action_id) + "."
		return
	bindings[action_id] = defaults[action_id]
	# A swap may have given another action this action's default button. Put that
	# action back on its own default so resetting one row never makes a clash.
	for device: String in [DEVICE_KEYBOARD, DEVICE_CONTROLLER]:
		for raw: Variant in bindings[action_id][device]:
			if typeof(raw) != TYPE_DICTIONARY:
				continue
			var conflict := conflicting_action(action_id, device, raw)
			if not conflict.is_empty():
				bindings[conflict][device] = defaults[conflict][device]
	apply_to_input_map()
	save_to_disk()
	changed.emit()


func reset_all() -> void:
	last_error = ""
	bindings = default_bindings()
	apply_to_input_map()
	save_to_disk()
	changed.emit()


func binding_text(action_id: String, device: String) -> String:
	var labels := PackedStringArray()
	for raw: Variant in bindings.get(action_id, {}).get(device, []):
		if typeof(raw) == TYPE_DICTIONARY:
			labels.append(binding_label(raw))
	return " / ".join(labels)


func get_binding(action_id: String, device: String) -> Array:
	return (bindings.get(action_id, {}).get(device, []) as Array).duplicate(true)


func conflicting_action(action_id: String, device: String, binding: Dictionary) -> String:
	var mine := action_contexts(action_id)
	for action: Dictionary in actions():
		var other := String(action.get("id", ""))
		if other == action_id:
			continue
		if not contexts_overlap(mine, action.get("contexts", [])):
			continue
		for raw: Variant in bindings.get(other, {}).get(device, []):
			if typeof(raw) == TYPE_DICTIONARY and bindings_equal(raw, binding):
				return other
	return ""


## Changes one device binding for one action. A conflict is refused unless
## `replace` is true; replace gives the other action this action's old binding,
## so both actions keep a working default and nothing is left unbound.
func set_binding(action_id: String, device: String, binding: Variant, replace := false) -> bool:
	last_error = ""
	if not default_bindings().has(action_id):
		last_error = "Unknown action: " + _plain_key(action_id) + "."
		return false
	if device != DEVICE_KEYBOARD and device != DEVICE_CONTROLLER:
		last_error = "Unknown device: " + _plain_key(device) + "."
		return false
	if not _is_valid_binding(binding, device):
		last_error = "Binding is not valid for " + device + "."
		return false
	var clean_binding: Dictionary = _normal_binding(binding)
	var conflict := conflicting_action(action_id, device, clean_binding)
	if not conflict.is_empty() and not replace:
		last_error = (
			binding_label(clean_binding)
			+ " is already used by "
			+ action_name(conflict)
			+ "."
		)
		return false
	var old: Array = get_binding(action_id, device)
	bindings[action_id][device] = [clean_binding]
	if not conflict.is_empty():
		var fallback: Array = default_bindings()[conflict][device]
		bindings[conflict][device] = old if not old.is_empty() else fallback
	apply_to_input_map()
	save_to_disk()
	changed.emit()
	return true


# gdlint: disable=max-returns
func binding_for_event(event: InputEvent, device: String) -> Dictionary:
	if device == DEVICE_KEYBOARD:
		if event is InputEventKey:
			var key := event as InputEventKey
			if not key.pressed or key.echo:
				return {}
			var code := int(key.keycode)
			if code == 0:
				code = int(key.physical_keycode)
			if code == 0:
				return {}
			return {"kind": "key", "code": code}
		if event is InputEventMouseButton:
			var mouse := event as InputEventMouseButton
			if not mouse.pressed:
				return {}
			return {"kind": "mouse", "button": int(mouse.button_index)}
		return {}
	if device == DEVICE_CONTROLLER:
		if event is InputEventJoypadButton:
			var pad := event as InputEventJoypadButton
			if not pad.pressed:
				return {}
			return {"kind": "joy_button", "button": int(pad.button_index)}
		if event is InputEventJoypadMotion:
			var motion := event as InputEventJoypadMotion
			if absf(motion.axis_value) < 0.5:
				return {}
			return {
				"kind": "joy_axis",
				"axis": int(motion.axis),
				"value": 1.0 if motion.axis_value > 0.0 else -1.0,
			}
		return {}
	return {}


## Returns the action whose binding matches a key, mouse or controller release.
## Training melee uses the attack press and release: quick press light, held
## press heavy. A press still goes through action_for_event.
func release_for_event(event: InputEvent) -> String:
	for action: Dictionary in actions():
		var action_id := String(action.get("id", ""))
		for device: String in [DEVICE_KEYBOARD, DEVICE_CONTROLLER]:
			for raw: Variant in bindings.get(action_id, {}).get(device, []):
				if typeof(raw) == TYPE_DICTIONARY and event_matches_release(raw, event):
					return action_id
	return ""


func action_for_event(event: InputEvent, active_contexts: Array = []) -> String:
	for action: Dictionary in actions():
		if (
			not active_contexts.is_empty()
			and not contexts_overlap(action.get("contexts", []), active_contexts)
		):
			continue
		var action_id := String(action.get("id", ""))
		for device: String in [DEVICE_KEYBOARD, DEVICE_CONTROLLER]:
			for raw: Variant in bindings.get(action_id, {}).get(device, []):
				if typeof(raw) == TYPE_DICTIONARY and event_matches(raw, event):
					return action_id
	return ""


## Sets the active device from an event and reports a change through the
## signal. A release or a tiny stick twitch does not switch the label.
func note_event(event: InputEvent) -> String:
	var device := ""
	if event is InputEventKey or event is InputEventMouseButton or event is InputEventMouseMotion:
		device = DEVICE_KEYBOARD
	elif event is InputEventJoypadButton:
		device = DEVICE_CONTROLLER
	elif event is InputEventJoypadMotion:
		if absf((event as InputEventJoypadMotion).axis_value) >= 0.5:
			device = DEVICE_CONTROLLER
	if device.is_empty() or device == active_device:
		return active_device
	active_device = device
	device_changed.emit(active_device)
	return active_device


func device_line_text() -> String:
	return "Input: " + ("Controller" if active_device == DEVICE_CONTROLLER else "Keyboard and mouse")


func apply_to_input_map() -> void:
	for action: Dictionary in actions():
		var action_id := String(action.get("id", ""))
		if InputMap.has_action(action_id):
			InputMap.erase_action(action_id)
		InputMap.add_action(action_id, 0.5)
		for device: String in [DEVICE_KEYBOARD, DEVICE_CONTROLLER]:
			for raw: Variant in bindings.get(action_id, {}).get(device, []):
				if typeof(raw) == TYPE_DICTIONARY:
					var event := binding_to_event(raw)
					if event != null:
						InputMap.action_add_event(action_id, event)


static func binding_to_event(binding: Dictionary) -> InputEvent:
	var kind := String(binding.get("kind", ""))
	if kind == "key":
		var key := InputEventKey.new()
		key.keycode = int(binding.get("code", 0)) as Key
		return key
	if kind == "mouse":
		var mouse := InputEventMouseButton.new()
		mouse.button_index = int(binding.get("button", 0)) as MouseButton
		return mouse
	if kind == "joy_button":
		var pad := InputEventJoypadButton.new()
		pad.button_index = int(binding.get("button", 0)) as JoyButton
		return pad
	if kind == "joy_axis":
		var motion := InputEventJoypadMotion.new()
		motion.axis = int(binding.get("axis", 0)) as JoyAxis
		motion.axis_value = float(binding.get("value", 0.0))
		return motion
	return null


static func event_matches(binding: Dictionary, event: InputEvent) -> bool:
	var kind := String(binding.get("kind", ""))
	if kind == "key":
		if not event is InputEventKey:
			return false
		var key := event as InputEventKey
		if not key.pressed or key.echo:
			return false
		var code := int(binding.get("code", 0))
		return key.keycode == code or key.physical_keycode == code
	if kind == "mouse":
		if not event is InputEventMouseButton:
			return false
		var mouse := event as InputEventMouseButton
		return mouse.pressed and int(mouse.button_index) == int(binding.get("button", 0))
	if kind == "joy_button":
		if not event is InputEventJoypadButton:
			return false
		var pad := event as InputEventJoypadButton
		return pad.pressed and int(pad.button_index) == int(binding.get("button", 0))
	if kind == "joy_axis":
		if not event is InputEventJoypadMotion:
			return false
		var motion := event as InputEventJoypadMotion
		if int(motion.axis) != int(binding.get("axis", 0)):
			return false
		if float(binding.get("value", 0.0)) < 0.0:
			return motion.axis_value <= -0.5
		return motion.axis_value >= 0.5
	return false


static func event_matches_release(binding: Dictionary, event: InputEvent) -> bool:
	var kind := String(binding.get("kind", ""))
	if kind == "key":
		if not event is InputEventKey:
			return false
		var key := event as InputEventKey
		if key.pressed:
			return false
		var code := int(binding.get("code", 0))
		return key.keycode == code or key.physical_keycode == code
	if kind == "mouse":
		if not event is InputEventMouseButton:
			return false
		var mouse := event as InputEventMouseButton
		return not mouse.pressed and int(mouse.button_index) == int(binding.get("button", 0))
	if kind == "joy_button":
		if not event is InputEventJoypadButton:
			return false
		var pad := event as InputEventJoypadButton
		return not pad.pressed and int(pad.button_index) == int(binding.get("button", 0))
	if kind == "joy_axis":
		if not event is InputEventJoypadMotion:
			return false
		var motion := event as InputEventJoypadMotion
		if int(motion.axis) != int(binding.get("axis", 0)):
			return false
		return absf(motion.axis_value) < 0.2
	return false


static func contexts_overlap(a: Array, b: Array) -> bool:
	for raw: Variant in a:
		if b.has(raw):
			return true
	return false


static func bindings_equal(a: Dictionary, b: Dictionary) -> bool:
	if String(a.get("kind", "")) != String(b.get("kind", "")):
		return false
	var kind := String(a.get("kind", ""))
	if kind == "key":
		return int(a.get("code", 0)) == int(b.get("code", 0))
	if kind == "mouse":
		return int(a.get("button", 0)) == int(b.get("button", 0))
	if kind == "joy_button":
		return int(a.get("button", 0)) == int(b.get("button", 0))
	if kind == "joy_axis":
		if int(a.get("axis", 0)) != int(b.get("axis", 0)):
			return false
		return signf(float(a.get("value", 0.0))) == signf(float(b.get("value", 0.0)))
	return false


static func binding_label(binding: Dictionary) -> String:
	var kind := String(binding.get("kind", ""))
	if kind == "key":
		var code := int(binding.get("code", 0))
		match code:
			KEY_BRACKETRIGHT:
				return "]"
			KEY_BRACKETLEFT:
				return "["
			KEY_UP:
				return "Up arrow"
			KEY_DOWN:
				return "Down arrow"
			KEY_LEFT:
				return "Left arrow"
			KEY_RIGHT:
				return "Right arrow"
		return OS.get_keycode_string(code)
	if kind == "mouse":
		match int(binding.get("button", 0)):
			MOUSE_BUTTON_LEFT:
				return "Left click"
			MOUSE_BUTTON_RIGHT:
				return "Right click"
			MOUSE_BUTTON_MIDDLE:
				return "Middle click"
			MOUSE_BUTTON_WHEEL_UP:
				return "Wheel up"
			MOUSE_BUTTON_WHEEL_DOWN:
				return "Wheel down"
			_:
				return "Mouse button " + str(int(binding.get("button", 0)))
	if kind == "joy_button":
		match int(binding.get("button", 0)):
			JOY_BUTTON_A:
				return "A"
			JOY_BUTTON_B:
				return "B"
			JOY_BUTTON_X:
				return "X"
			JOY_BUTTON_Y:
				return "Y"
			JOY_BUTTON_BACK:
				return "Back"
			JOY_BUTTON_GUIDE:
				return "Guide"
			JOY_BUTTON_MISC1:
				return "Share"
			JOY_BUTTON_START:
				return "Start"
			JOY_BUTTON_LEFT_STICK:
				return "L3"
			JOY_BUTTON_RIGHT_STICK:
				return "R3"
			JOY_BUTTON_LEFT_SHOULDER:
				return "LB"
			JOY_BUTTON_RIGHT_SHOULDER:
				return "RB"
			JOY_BUTTON_DPAD_UP:
				return "D-pad up"
			JOY_BUTTON_DPAD_DOWN:
				return "D-pad down"
			JOY_BUTTON_DPAD_LEFT:
				return "D-pad left"
			JOY_BUTTON_DPAD_RIGHT:
				return "D-pad right"
			_:
				return "Button " + str(int(binding.get("button", 0)))
	if kind == "joy_axis":
		var axis := int(binding.get("axis", 0))
		var positive := float(binding.get("value", 0.0)) >= 0.0
		if axis == JOY_AXIS_LEFT_X:
			return "Left stick right" if positive else "Left stick left"
		if axis == JOY_AXIS_LEFT_Y:
			return "Left stick down" if positive else "Left stick up"
		if axis == JOY_AXIS_RIGHT_X:
			return "Right stick right" if positive else "Right stick left"
		if axis == JOY_AXIS_RIGHT_Y:
			return "Right stick down" if positive else "Right stick up"
		if axis == JOY_AXIS_TRIGGER_LEFT:
			return "LT"
		if axis == JOY_AXIS_TRIGGER_RIGHT:
			return "RT"
	return "Unbound"


static func _whole(raw: Variant) -> int:
	if typeof(raw) == TYPE_INT:
		var whole := int(raw)
		return whole if whole >= -MAX_WHOLE and whole <= MAX_WHOLE else -1
	if typeof(raw) == TYPE_FLOAT:
		var number := float(raw)
		if (
			is_finite(number)
			and number == floor(number)
			and number >= -float(MAX_WHOLE)
			and number <= float(MAX_WHOLE)
		):
			return int(number)
	return -1


static func _is_valid_binding(binding: Variant, device: String) -> bool:
	if typeof(binding) != TYPE_DICTIONARY:
		return false
	var row: Dictionary = binding
	var kind := String(row.get("kind", ""))
	if device == DEVICE_KEYBOARD:
		if kind == "key":
			var code := _whole(row.get("code", 0))
			return code > 0 and code <= MAX_KEY_CODE
		if kind == "mouse":
			var button := _whole(row.get("button", 0))
			return button >= 1 and button <= 9
		return false
	if device == DEVICE_CONTROLLER:
		if kind == "joy_button":
			var button := _whole(row.get("button", -1))
			return button >= 0 and button <= 20
		if kind == "joy_axis":
			var axis := _whole(row.get("axis", -1))
			if axis < 0 or axis > 5:
				return false
			var value: Variant = row.get("value", null)
			if typeof(value) != TYPE_FLOAT and typeof(value) != TYPE_INT:
				return false
			return is_finite(float(value)) and absf(float(value)) > 0.1
		return false
	return false


static func _normal_binding(binding: Dictionary) -> Dictionary:
	var kind := String(binding.get("kind", ""))
	if kind == "key":
		return {"kind": "key", "code": _whole(binding.get("code", 0))}
	if kind == "mouse":
		return {"kind": "mouse", "button": _whole(binding.get("button", 0))}
	if kind == "joy_button":
		return {"kind": "joy_button", "button": _whole(binding.get("button", 0))}
	if kind == "joy_axis":
		return {
			"kind": "joy_axis",
			"axis": _whole(binding.get("axis", 0)),
			"value": 1.0 if float(binding.get("value", 0.0)) >= 0.0 else -1.0,
		}
	return {}


func _decode_bindings(raw: Variant, device: String, action_id: String) -> Array:
	if typeof(raw) != TYPE_ARRAY:
		return []
	var list: Array = raw
	if list.size() > MAX_LOAD_ENTRIES:
		_add_note(
			"Ignored "
			+ action_id
			+ "/"
			+ device
			+ ": too many bindings; extra entries dropped."
		)
	var out: Array = []
	for i in range(mini(list.size(), MAX_LOAD_ENTRIES)):
		var entry: Variant = list[i]
		if not _is_valid_binding(entry, device):
			_add_note("Dropped " + action_id + "/" + device + ": bad binding.")
			continue
		var normal := _normal_binding(entry)
		var duplicate := false
		for existing: Variant in out:
			if bindings_equal(existing, normal):
				duplicate = true
				break
		if duplicate:
			_add_note("Dropped " + action_id + "/" + device + ": duplicate binding.")
			continue
		if out.size() >= MAX_BINDINGS_PER_DEVICE:
			_add_note(
				"Dropped "
				+ action_id
				+ "/"
				+ device
				+ ": extra binding over the cap."
			)
			continue
		out.append(normal)
	return out
