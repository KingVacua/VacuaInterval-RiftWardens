extends RefCounted
## The one settings catalog for Unacceptable Online: display (UI), graphics and
## performance. Every setting has a plain name, a short description, a safe
## default, and a list or range of allowed values. The options panel, the live
## game and the docs/OPTIONS.md drift check all read this same list.
##
## Settings are saved as plain JSON under user://options.json. A missing, old
## or broken file falls back to defaults without a crash. Client settings never
## change server rules, the shared beat or the server tick.

signal changed
signal setting_changed(setting_id: String, value: Variant)

const SAVE_PATH := "user://options.json"
const SAVE_VERSION := 1
const MAX_SAVE_BYTES := 65536
const MAX_WHOLE := 1000000000
const MAX_LOAD_NOTES := 32
const BACKUP_SUFFIX := ".bak"
const TEMP_SUFFIX := ".tmp"
const MIN_WINDOW_SIZE := Vector2i(960, 540)
const MAX_WINDOW_SIZE := Vector2i(1920, 1080)
const TABS := ["Controls", "Display", "Graphics", "Performance"]
const DISPLAY_WARNING := (
	"Changing window mode or window size may resize or restart the display."
)
const QUALITY_WARNING := "Lowering quality can make the picture simpler."
const SCREEN_WRONG_NOTE := (
	"If the screen looks wrong, delete options.json in your game data folder, "
	+ "or start the game with --reset-options."
)
const CPU_WARNING := (
	"Full speed, high frame rates, and extra effects can raise heat, "
	+ "use more battery, and make fans louder."
)
const SERVER_TIMING_NOTE := (
	"Server timing is set by the server. The shared beat and server tick "
	+ "do not change from this panel."
)
const VIEW_DISTANCE_NOTE := (
	"Map zoom changes the 2D town map view. "
	+ "In the 3D world, the camera distance sets how far the third-person camera "
	+ "sits behind the player."
)
const PRESETS := {
	"low": {
		"shadows": "off",
		"effects": "low",
		"texture_filter": "nearest",
		"pixel_snap": true,
		"anti_aliasing": "off",
		"render_distance": "near",
	},
	"medium": {
		"shadows": "low",
		"effects": "medium",
		"texture_filter": "linear",
		"pixel_snap": false,
		"anti_aliasing": "2x",
		"render_distance": "normal",
	},
	"high": {
		"shadows": "high",
		"effects": "high",
		"texture_filter": "linear",
		"pixel_snap": false,
		"anti_aliasing": "4x",
		"render_distance": "far",
	},
}
const RENDER_FAR_DISTANCE := {
	"near": 45.0,
	"normal": 90.0,
	"far": 180.0,
}
const MSAA_MODES := {
	"off": Viewport.MSAA_DISABLED,
	"2x": Viewport.MSAA_2X,
	"4x": Viewport.MSAA_4X,
}
const DEFINITIONS := [
	{
		"id": "text_size",
		"name": "Text size",
		"description": (
			"Change the size of text in the HUD, town line, fight labels, "
			+ "options panel and chapter screens."
		),
		"tab": "Display",
		"type": "choice",
		"default": "normal",
		"choices": ["small", "normal", "large", "extra_large"],
	},
	{
		"id": "interface_scale",
		"name": "Interface scale",
		"description": "Scale interface space and text together. 100% keeps the current layout.",
		"tab": "Display",
		"type": "range",
		"default": 1.0,
		"min": 0.75,
		"max": 1.5,
		"step": 0.05,
	},
	{
		"id": "high_contrast",
		"name": "High contrast text",
		"description": "Use a brighter text color so words stand out on dark panels.",
		"tab": "Display",
		"type": "bool",
		"default": false,
	},
	{
		"id": "reduce_motion",
		"name": "Reduce motion and flashing",
		"description": "Turn off rain motion and stop flash effects.",
		"tab": "Display",
		"type": "bool",
		"default": false,
	},
	{
		"id": "colorblind_safe",
		"name": "Colorblind-safe fight tells",
		"description": "Add a plain word marker to fight tells so color is not the only clue.",
		"tab": "Display",
		"type": "bool",
		"default": false,
	},
	{
		"id": "render_distance",
		"name": "Render distance",
		"description": "Draw the 3D world near, normal or far. Far shows more of the town at once.",
		"tab": "Display",
		"type": "choice",
		"default": "far",
		"choices": ["near", "normal", "far"],
	},
	{
		"id": "quality",
		"name": "Quality preset",
		"description": (
			"Set shadows, effects, texture filtering and pixel snap at once. "
			+ "Any manual graphics change switches this to Custom."
		),
		"tab": "Graphics",
		"type": "choice",
		"default": "high",
		"choices": ["low", "medium", "high", "custom"],
	},
	{
		"id": "window_mode",
		"name": "Window mode",
		"description": (
			"Choose a normal window or borderless fullscreen. "
			+ "Changes can resize or restart the display."
		),
		"tab": "Graphics",
		"type": "choice",
		"default": "windowed",
		"choices": ["windowed", "borderless_fullscreen"],
	},
	{
		"id": "window_size",
		"name": "Window size",
		"description": "Set the window size when in windowed mode. 1280 x 720 keeps the current frame.",
		"tab": "Graphics",
		"type": "choice",
		"default": "1280x720",
		"choices": ["960x540", "1280x720", "1600x900", "1920x1080"],
	},
	{
		"id": "vsync",
		"name": "Vertical sync",
		"description": "Match frame draws to the display to reduce screen tearing.",
		"tab": "Graphics",
		"type": "bool",
		"default": true,
	},
	{
		"id": "fps_cap",
		"name": "Frame rate cap",
		"description": "Limit frames per second to save power or keep a steady pace.",
		"tab": "Graphics",
		"type": "choice",
		"default": "unlimited",
		"choices": ["30", "60", "120", "unlimited"],
	},
	{
		"id": "shadows",
		"name": "Shadows",
		"description": "Draw no shadows, simple shadows, or full shadows.",
		"tab": "Graphics",
		"type": "choice",
		"default": "high",
		"choices": ["off", "low", "high"],
	},
	{
		"id": "effects",
		"name": "Particle and effect level",
		"description": "Set the amount of rain and extra picture effects.",
		"tab": "Graphics",
		"type": "choice",
		"default": "high",
		"choices": ["low", "medium", "high"],
	},
	{
		"id": "texture_filter",
		"name": "Texture filtering",
		"description": "Draw pixels sharp or smooth.",
		"tab": "Graphics",
		"type": "choice",
		"default": "linear",
		"choices": ["nearest", "linear"],
	},
	{
		"id": "pixel_snap",
		"name": "Pixel snap",
		"description": "Snap drawn pixels to the screen grid.",
		"tab": "Graphics",
		"type": "bool",
		"default": false,
	},
	{
		"id": "anti_aliasing",
		"name": "Anti-aliasing",
		"description": "Smooth jagged 3D edges with no anti-aliasing, 2x or 4x.",
		"tab": "Graphics",
		"type": "choice",
		"default": "4x",
		"choices": ["off", "2x", "4x"],
	},
	{
		"id": "view_zoom",
		"name": "Map zoom and view range",
		"description": "Zoom the 2D town map in or out. The 3D world uses the camera distance instead.",
		"tab": "Graphics",
		"type": "range",
		"default": 1.0,
		"min": 0.75,
		"max": 1.5,
		"step": 0.05,
	},
	{
		"id": "camera_distance",
		"name": "Camera distance",
		"description": "How far the third-person camera sits behind the player, from 6 to 20 metres.",
		"tab": "Graphics",
		"type": "range",
		"default": 12.0,
		"min": 6.0,
		"max": 20.0,
		"step": 1.0,
	},
	{
		"id": "camera_pitch",
		"name": "Camera pitch",
		"description": "Tilt the follow camera to one of two fixed angles: low (35 degrees) or high (55 degrees).",
		"tab": "Graphics",
		"type": "choice",
		"default": "low",
		"choices": ["low", "high"],
	},
	{
		"id": "world_light",
		"name": "Town lighting",
		"description": (
			"Choose the warm bright day look, an orange dusk, or a dark blue night "
			+ "with warm lamp pools and long shadows."
		),
		"tab": "Graphics",
		"type": "choice",
		"default": "day",
		"choices": ["day", "dusk", "night"],
	},
	{
		"id": "background_behavior",
		"name": "Background updates",
		"description": "Run full speed in the background, or update less when the window is not focused.",
		"tab": "Performance",
		"type": "choice",
		"default": "full_speed",
		"choices": ["full_speed", "lower_background"],
	},
	{
		"id": "performance_readout",
		"name": "Performance readout",
		"description": "Show frames per second, frame time and memory use on screen.",
		"tab": "Performance",
		"type": "bool",
		"default": false,
	},
]

var save_path := SAVE_PATH
var save_enabled := true
var values: Dictionary = {}
var load_status := "defaults"
## Plain one-line notes naming each dropped or recovered bad value.
var load_notes: Array = []
## Plain one-line error from the last failed argument or save.
var last_error := ""


func _init(path := SAVE_PATH, enabled := true) -> void:
	save_path = path
	save_enabled = enabled
	if save_path == SAVE_PATH and OS.get_cmdline_user_args().has("--reset-options"):
		reset_saved_file(save_path)
	values = defaults()
	load_from_disk()
	apply_engine(true)


static func definitions() -> Array:
	return DEFINITIONS.duplicate(true)


static func ids() -> Array:
	var out: Array = []
	for definition: Dictionary in DEFINITIONS:
		out.append(String(definition.get("id", "")))
	return out


static func definition(setting_id: String) -> Dictionary:
	for row: Dictionary in DEFINITIONS:
		if String(row.get("id", "")) == setting_id:
			return row
	return {}


static func setting_name(setting_id: String) -> String:
	return String(definition(setting_id).get("name", setting_id))


static func defaults() -> Dictionary:
	var out: Dictionary = {}
	for row: Dictionary in DEFINITIONS:
		out[String(row.get("id", ""))] = row.get("default", null)
	return out


static func is_valid_value(setting_id: String, value: Variant) -> bool:
	var row := definition(setting_id)
	if row.is_empty():
		return false
	var kind := String(row.get("type", ""))
	if kind == "bool":
		return typeof(value) == TYPE_BOOL
	if kind == "choice":
		return typeof(value) == TYPE_STRING and (row.get("choices", []) as Array).has(String(value))
	if kind == "range":
		if typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT:
			return false
		var number := float(value)
		if not is_finite(number):
			return false
		return (
			number >= float(row.get("min", 0.0)) - 0.0001
			and number <= float(row.get("max", 0.0)) + 0.0001
		)
	return false


static func normalize_value(setting_id: String, value: Variant) -> Variant:
	var row := definition(setting_id)
	if row.is_empty() or not is_valid_value(setting_id, value):
		return null
	if String(row.get("type", "")) == "range":
		return clampf(float(value), float(row.get("min", 0.0)), float(row.get("max", 0.0)))
	return value


static func choice_label(setting_id: String, value: Variant) -> String:
	if setting_id == "text_size":
		match String(value):
			"small":
				return "Small"
			"normal":
				return "Normal"
			"large":
				return "Large"
			"extra_large":
				return "Extra large"
	if setting_id == "quality":
		match String(value):
			"low":
				return "Low"
			"medium":
				return "Normal"
			"high":
				return "High"
			"custom":
				return "Custom"
	if setting_id == "render_distance":
		match String(value):
			"near":
				return "Near"
			"normal":
				return "Normal"
			_:
				return "Far"
	if setting_id == "anti_aliasing":
		match String(value):
			"off":
				return "Off"
			"2x":
				return "2x"
			_:
				return "4x"
	if setting_id == "window_mode":
		return "Borderless fullscreen" if String(value) == "borderless_fullscreen" else "Windowed"
	if setting_id == "window_size":
		return String(value).replace("x", " x ")
	if setting_id == "fps_cap":
		return "Unlimited" if String(value) == "unlimited" else String(value) + " FPS"
	if setting_id == "shadows":
		match String(value):
			"off":
				return "Off"
			"low":
				return "Low"
			"high":
				return "High"
	if setting_id == "effects":
		match String(value):
			"low":
				return "Low"
			"medium":
				return "Medium"
			"high":
				return "High"
	if setting_id == "texture_filter":
		return "Nearest (sharp pixels)" if String(value) == "nearest" else "Linear (smooth)"
	if setting_id == "camera_pitch":
		return "High (55 degrees)" if String(value) == "high" else "Low (35 degrees)"
	if setting_id == "world_light":
		match String(value):
			"dusk":
				return "Dusk"
			"night":
				return "Night"
			_:
				return "Day"
	if setting_id == "background_behavior":
		return "Run full speed" if String(value) == "full_speed" else "Lower updates in background"
	if typeof(value) == TYPE_BOOL:
		return "On" if bool(value) else "Off"
	return String(value)


static func value_label(setting_id: String, value: Variant) -> String:
	var row := definition(setting_id)
	if row.is_empty():
		return String(value)
	if String(row.get("type", "")) == "range":
		if setting_id == "interface_scale":
			return str(int(round(float(value) * 100.0))) + "%"
		if setting_id == "camera_distance":
			return str(int(round(float(value)))) + " m"
		return "%.2fx" % float(value)
	return choice_label(setting_id, value)


static func cli_error(args: Array) -> String:
	for raw: Variant in args:
		var arg := String(raw)
		if arg.begins_with("--reset-options") and arg != "--reset-options":
			return "Error: --reset-options takes no value."
	return ""


static func reset_saved_file(path := SAVE_PATH) -> bool:
	if path.is_empty():
		return false
	var removed := false
	for one: String in [
		path,
		path + BACKUP_SUFFIX,
		path + TEMP_SUFFIX,
		path + BACKUP_SUFFIX + TEMP_SUFFIX,
	]:
		if FileAccess.file_exists(one):
			if DirAccess.remove_absolute(ProjectSettings.globalize_path(one)) == OK:
				removed = true
	return removed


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


static func _bad_value_reason(setting_id: String, value: Variant) -> String:
	var row := definition(setting_id)
	var kind := String(row.get("type", ""))
	if kind == "bool":
		return "use On or Off"
	if kind == "choice":
		return "not an allowed choice"
	if kind == "range":
		if typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT:
			return "must be a number"
		if not is_finite(float(value)):
			return "must be finite"
		return "out of range"
	return "not allowed"


func _add_note(line: String) -> void:
	var clean := line.replace("\n", " ").replace("\r", " ").replace("\t", " ")
	if load_notes.size() < MAX_LOAD_NOTES:
		load_notes.append(clean)
	elif load_notes.size() == MAX_LOAD_NOTES:
		load_notes.append("More bad settings were ignored.")


func _read_doc(path: String) -> Dictionary:
	var out := {"state": "missing", "raw": {} }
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
	var raw_values: Variant = data.get("values", null)
	if typeof(raw_values) != TYPE_DICTIONARY:
		out["state"] = "broken"
		return out
	out["state"] = "ok"
	out["raw"] = raw_values
	return out


func _apply_loaded_values(saved: Dictionary) -> void:
	var known: Dictionary = {}
	for row: Dictionary in DEFINITIONS:
		var setting_id := String(row.get("id", ""))
		known[setting_id] = true
		if not saved.has(setting_id):
			continue
		var raw: Variant = saved.get(setting_id)
		var value: Variant = normalize_value(setting_id, raw)
		if value != null:
			values[setting_id] = value
		else:
			_add_note(
				"Dropped "
				+ _plain_key(setting_id)
				+ ": "
				+ _bad_value_reason(setting_id, raw)
				+ "."
			)
	for raw_key: Variant in saved:
		var key_text := String(raw_key)
		if not known.has(key_text):
			_add_note("Ignored unknown setting: " + _plain_key(key_text) + ".")
	_normalize_quality()


func load_from_disk() -> void:
	values = defaults()
	load_status = "defaults"
	load_notes = []
	last_error = ""
	if save_path.is_empty():
		load_status = "missing"
		return
	var primary := _read_doc(save_path)
	var primary_state := String(primary.get("state", "broken"))
	if primary_state == "ok":
		_apply_loaded_values(primary.get("raw", {}))
		load_status = "loaded"
		return
	if primary_state == "old":
		load_status = "old"
		return
	var backup := _read_doc(save_path + BACKUP_SUFFIX)
	if String(backup.get("state", "broken")) == "ok":
		_apply_loaded_values(backup.get("raw", {}))
		load_status = "recovered"
		_add_note(
			"Loaded options from backup because the main file was " + primary_state + "."
		)
		return
	if primary_state == "missing" and String(backup.get("state", "broken")) == "missing":
		load_status = "missing"
	else:
		load_status = "broken"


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


func save_to_disk() -> bool:
	last_error = ""
	if not save_enabled or save_path.is_empty():
		return false
	var clean := defaults()
	for row: Dictionary in DEFINITIONS:
		var setting_id := String(row.get("id", ""))
		var raw: Variant = values.get(setting_id, row.get("default", null))
		var value: Variant = normalize_value(setting_id, raw)
		clean[setting_id] = value if value != null else row.get("default", null)
	_normalize_quality_in(clean)
	var data := {"version": SAVE_VERSION, "values": clean}
	var text := JSON.stringify(data, "  ")
	if text.to_utf8_buffer().size() > MAX_SAVE_BYTES:
		last_error = "Options file is too large to save."
		return false
	var temp := save_path + TEMP_SUFFIX
	if not _write_temp(temp, text):
		last_error = "Could not write the options file."
		return false
	var backup := save_path + BACKUP_SUFFIX
	if FileAccess.file_exists(save_path) and String(_read_doc(save_path).get("state", "broken")) == "ok":
		if not _copy_atomic(save_path, backup):
			DirAccess.remove_absolute(temp)
			last_error = "Could not update the options backup."
			return false
	if DirAccess.rename_absolute(temp, save_path) != OK:
		DirAccess.remove_absolute(temp)
		last_error = "Could not replace the options file."
		return false
	if not FileAccess.file_exists(backup):
		if not _copy_atomic(save_path, backup):
			last_error = "Could not create the options backup."
			return false
	return true


func get_value(setting_id: String) -> Variant:
	var row := definition(setting_id)
	if row.is_empty():
		return null
	var raw: Variant = values.get(setting_id, row.get("default", null))
	var clean: Variant = normalize_value(setting_id, raw)
	if clean == null:
		return row.get("default", null)
	return clean


func set_value(setting_id: String, value: Variant) -> bool:
	last_error = ""
	var row := definition(setting_id)
	if row.is_empty():
		last_error = "Unknown setting: " + _plain_key(setting_id) + "."
		return false
	if not is_valid_value(setting_id, value):
		last_error = (
			String(row.get("name", setting_id))
			+ ": "
			+ _bad_value_reason(setting_id, value)
			+ "."
		)
		return false
	var clean: Variant = normalize_value(setting_id, value)
	if setting_id == "quality":
		if not _set_quality(String(clean)):
			last_error = "Quality preset: not an allowed choice."
			return false
		_after_change(setting_id)
		return true
	if _values_equal(values.get(setting_id, null), clean):
		return true
	values[setting_id] = clean
	if String(definition(setting_id).get("tab", "")) == "Graphics":
		values["quality"] = "custom"
	_after_change(setting_id)
	return true


func reset_setting(setting_id: String) -> void:
	last_error = ""
	var row := definition(setting_id)
	if row.is_empty():
		last_error = "Unknown setting: " + _plain_key(setting_id) + "."
		return
	if setting_id == "quality":
		_set_quality(String(row.get("default", "high")))
	else:
		values[setting_id] = row.get("default", null)
		if String(row.get("tab", "")) == "Graphics":
			values["quality"] = "custom"
	_after_change(setting_id)


func reset_all() -> void:
	last_error = ""
	values = defaults()
	_after_change("")


func _after_change(setting_id: String) -> void:
	apply_engine(true)
	if save_enabled:
		save_to_disk()
	changed.emit()
	if not setting_id.is_empty():
		setting_changed.emit(setting_id, values.get(setting_id, null))


func _set_quality(preset: String) -> bool:
	if not PRESETS.has(preset):
		if preset != "custom":
			return false
		values["quality"] = "custom"
		return true
	var preset_values: Dictionary = PRESETS[preset]
	for key: String in preset_values:
		values[key] = preset_values[key]
	values["quality"] = preset
	return true


func _normalize_quality() -> void:
	_normalize_quality_in(values)


static func _normalize_quality_in(target: Dictionary) -> void:
	var preset := String(target.get("quality", "high"))
	if not PRESETS.has(preset):
		target["quality"] = "custom" if preset == "custom" else "high"
		return
	var preset_values: Dictionary = PRESETS[preset]
	for key: String in preset_values:
		if not _values_equal(target.get(key, null), preset_values[key]):
			target["quality"] = "custom"
			return


static func _values_equal(a: Variant, b: Variant) -> bool:
	if typeof(a) == TYPE_FLOAT or typeof(b) == TYPE_FLOAT:
		if typeof(a) == TYPE_BOOL or typeof(b) == TYPE_BOOL:
			return false
		if (typeof(a) == TYPE_INT or typeof(a) == TYPE_FLOAT) and (
			typeof(b) == TYPE_INT or typeof(b) == TYPE_FLOAT
		):
			return is_equal_approx(float(a), float(b))
	if typeof(a) != typeof(b):
		return false
	return a == b


static func _whole(raw: Variant) -> int:
	if typeof(raw) == TYPE_INT:
		var whole := int(raw)
		return whole if whole >= -MAX_WHOLE and whole <= MAX_WHOLE else -1
	if typeof(raw) == TYPE_FLOAT:
		var number := float(raw)
		if is_finite(number) and number == floor(number) and number >= -float(MAX_WHOLE) and number <= float(MAX_WHOLE):
			return int(number)
	return -1


static func render_far_distance(value: Variant) -> float:
	return float(RENDER_FAR_DISTANCE.get(String(value), RENDER_FAR_DISTANCE["far"]))


static func msaa_mode(value: Variant) -> int:
	return int(MSAA_MODES.get(String(value), Viewport.MSAA_4X))


func apply_engine(focused := true, viewport: Viewport = null) -> void:
	var cap := String(get_value("fps_cap"))
	Engine.max_fps = 0 if cap == "unlimited" else int(cap)
	if DisplayServer.get_name() != "headless":
		var mode := String(get_value("window_mode"))
		if mode == "borderless_fullscreen":
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		else:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			var size := _parse_window_size(String(get_value("window_size")))
			if size.x > 0 and size.y > 0:
				DisplayServer.window_set_size(size)
		var vsync_on := bool(get_value("vsync"))
		DisplayServer.window_set_vsync_mode(
			DisplayServer.VSYNC_ENABLED if vsync_on else DisplayServer.VSYNC_DISABLED
		)
	apply_background_behavior(focused)
	if viewport != null:
		var snap := bool(get_value("pixel_snap"))
		viewport.snap_2d_transforms_to_pixel = snap
		viewport.snap_2d_vertices_to_pixel = snap
		viewport.msaa_3d = msaa_mode(get_value("anti_aliasing"))


func apply_background_behavior(focused: bool) -> void:
	if String(get_value("background_behavior")) == "lower_background":
		OS.low_processor_usage_mode = not focused
	else:
		OS.low_processor_usage_mode = false


static func _parse_window_size(text: String) -> Vector2i:
	var parts := text.split("x")
	if parts.size() != 2:
		return Vector2i.ZERO
	var w := _whole_text(String(parts[0]))
	var h := _whole_text(String(parts[1]))
	if w <= 0 or h <= 0:
		return Vector2i.ZERO
	return Vector2i(
		clampi(w, MIN_WINDOW_SIZE.x, MAX_WINDOW_SIZE.x),
		clampi(h, MIN_WINDOW_SIZE.y, MAX_WINDOW_SIZE.y),
	)


static func _whole_text(text: String) -> int:
	var clean := text.strip_edges()
	if clean.is_empty() or not clean.is_valid_int():
		return -1
	return int(clean)


static func graphics_info() -> Dictionary:
	var driver := String(RenderingServer.get_current_rendering_driver_name())
	var method := String(RenderingServer.get_current_rendering_method())
	var adapter := String(RenderingServer.get_video_adapter_name())
	var vendor := String(RenderingServer.get_video_adapter_vendor())
	var driver_version := String(RenderingServer.get_video_adapter_api_version())
	if driver.is_empty():
		driver = "Unknown"
	if method.is_empty():
		method = "Unknown"
	if adapter.is_empty():
		adapter = "Not reported on this display"
	if vendor.is_empty():
		vendor = "Unknown vendor"
	if driver_version.is_empty():
		driver_version = "Not reported on this display"
	return {
		"backend": driver,
		"method": method,
		"adapter": adapter,
		"vendor": vendor,
		"driver_version": driver_version,
		"fps": int(round(Engine.get_frames_per_second())),
	}


static func graphics_info_text() -> String:
	var info := graphics_info()
	return (
		"Graphics backend: "
		+ String(info.backend)
		+ " ("
		+ String(info.method)
		+ ").\nAdapter: "
		+ String(info.adapter)
		+ " ("
		+ String(info.vendor)
		+ ").\nDriver version: "
		+ String(info.driver_version)
		+ ".\nCurrent FPS: "
		+ str(int(info.fps))
		+ "."
	)


static func performance_info_text() -> String:
	var cores := OS.get_processor_count()
	var cpu := OS.get_processor_name().strip_edges()
	if cpu.is_empty():
		cpu = "Unknown CPU"
	return (
		"Worker threads: the engine uses up to "
		+ str(cores)
		+ " CPU threads (CPU: "
		+ cpu
		+ ").\nProcess priority: normal (engine default).\nClient physics tick (read only): "
		+ str(Engine.physics_ticks_per_second)
		+ " Hz.\n"
		+ SERVER_TIMING_NOTE
	)


static func performance_readout_text() -> String:
	var fps := int(round(Engine.get_frames_per_second()))
	var frame_ms := float(Performance.get_monitor(Performance.TIME_PROCESS)) * 1000.0
	if frame_ms <= 0.0 and fps > 0:
		frame_ms = 1000.0 / float(fps)
	var memory_mb := float(OS.get_static_memory_usage()) / 1048576.0
	return "FPS: %d. Frame time: %.1f ms. Memory: %.1f MB." % [fps, frame_ms, memory_mb]
