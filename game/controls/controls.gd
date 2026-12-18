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
		"description": "Walk one tile up.",
		"section": "Movement",
		"contexts": ["town"],
		"keyboard": [{"kind": "key", "code": KEY_W}],
		"controller": [{"kind": "joy_axis", "axis": JOY_AXIS_LEFT_Y, "value": -1.0}],
	},
	{
		"id": "move_down",
		"name": "Move down",
		"description": "Walk one tile down.",
		"section": "Movement",
		"contexts": ["town"],
		"keyboard": [{"kind": "key", "code": KEY_S}],
		"controller": [{"kind": "joy_axis", "axis": JOY_AXIS_LEFT_Y, "value": 1.0}],
	},
	{
		"id": "move_left",
		"name": "Move left",
		"description": "Walk one tile left.",
		"section": "Movement",
		"contexts": ["town"],
		"keyboard": [{"kind": "key", "code": KEY_A}],
		"controller": [{"kind": "joy_axis", "axis": JOY_AXIS_LEFT_X, "value": -1.0}],
	},
	{
		"id": "move_right",
		"name": "Move right",
		"description": "Walk one tile right.",
		"section": "Movement",
		"contexts": ["town"],
		"keyboard": [{"kind": "key", "code": KEY_D}],
		"controller": [{"kind": "joy_axis", "axis": JOY_AXIS_LEFT_X, "value": 1.0}],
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
		"name": "Options",
		"description": "Open or close the controls options panel.",
		"section": "Menus",
		"contexts": ["town", "fight", "menu"],
		"keyboard": [{"kind": "key", "code": KEY_O}],
		"controller": [{"kind": "joy_button", "button": JOY_BUTTON_START}],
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


func load_from_disk() -> void:
	bindings = default_bindings()
	load_status = "defaults"
	if not FileAccess.file_exists(save_path):
		load_status = "missing"
		apply_to_input_map()
		return
	var text := FileAccess.get_file_as_string(save_path)
	var parser := JSON.new()
	if text.is_empty() or parser.parse(text) != OK:
		load_status = "broken"
		apply_to_input_map()
		return
	var raw: Variant = parser.data
	if typeof(raw) != TYPE_DICTIONARY:
		load_status = "broken"
		apply_to_input_map()
		return
	var data: Dictionary = raw
	if _whole(data.get("version", -1)) != SAVE_VERSION:
		load_status = "old"
		apply_to_input_map()
		return
	var raw_bindings: Variant = data.get("bindings", null)
	if typeof(raw_bindings) != TYPE_DICTIONARY:
		load_status = "broken"
		apply_to_input_map()
		return
	var saved: Dictionary = raw_bindings
	for action: Dictionary in actions():
		var action_id := String(action.get("id", ""))
		var raw_row: Variant = saved.get(action_id, null)
		if typeof(raw_row) != TYPE_DICTIONARY:
			continue
		var row: Dictionary = raw_row
		for device: String in [DEVICE_KEYBOARD, DEVICE_CONTROLLER]:
			var decoded := _decode_bindings(row.get(device, null), device)
			if not decoded.is_empty():
				bindings[action_id][device] = decoded
	load_status = "loaded"
	apply_to_input_map()


func save_to_disk() -> bool:
	var data := {"version": SAVE_VERSION, "bindings": {}}
	for action: Dictionary in actions():
		var action_id := String(action.get("id", ""))
		data["bindings"][action_id] = {
			"keyboard": bindings.get(action_id, {}).get("keyboard", []),
			"controller": bindings.get(action_id, {}).get("controller", []),
		}
	var file := FileAccess.open(save_path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(data, "  "))
	file.close()
	return true


func reset_action(action_id: String) -> void:
	var defaults := default_bindings()
	if not defaults.has(action_id):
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
func set_binding(action_id: String, device: String, binding: Dictionary, replace := false) -> bool:
	if not default_bindings().has(action_id):
		return false
	if device != DEVICE_KEYBOARD and device != DEVICE_CONTROLLER:
		return false
	if not _is_valid_binding(binding, device):
		return false
	var conflict := conflicting_action(action_id, device, binding)
	if not conflict.is_empty() and not replace:
		return false
	var old: Array = get_binding(action_id, device)
	bindings[action_id][device] = [binding.duplicate(true)]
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
		return OS.get_keycode_string(int(binding.get("code", 0)))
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
		return int(raw)
	if typeof(raw) == TYPE_FLOAT:
		var number := float(raw)
		if is_finite(number) and number == floor(number):
			return int(number)
	return -1


static func _is_valid_binding(binding: Variant, device: String) -> bool:
	if typeof(binding) != TYPE_DICTIONARY:
		return false
	var row: Dictionary = binding
	var kind := String(row.get("kind", ""))
	if device == DEVICE_KEYBOARD:
		if kind == "key":
			return _whole(row.get("code", 0)) > 0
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


static func _decode_bindings(raw: Variant, device: String) -> Array:
	if typeof(raw) != TYPE_ARRAY:
		return []
	var out: Array = []
	for entry: Variant in raw:
		if not _is_valid_binding(entry, device):
			return []
		out.append(_normal_binding(entry))
	return out
