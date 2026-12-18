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
	"In this 2D game, map zoom changes how much of the map fits on screen. "
	+ "True 3D view distance comes later."
)
const PRESETS := {
	"low": {
		"shadows": "off",
		"effects": "low",
		"texture_filter": "nearest",
		"pixel_snap": true,
	},
	"medium": {
		"shadows": "low",
		"effects": "medium",
		"texture_filter": "linear",
		"pixel_snap": false,
	},
	"high": {
		"shadows": "high",
		"effects": "high",
		"texture_filter": "linear",
		"pixel_snap": false,
	},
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
		"id": "view_zoom",
		"name": "Map zoom and view range",
		"description": "Zoom the 2D map in or out. True 3D view distance comes later.",
		"tab": "Graphics",
		"type": "range",
		"default": 1.0,
		"min": 0.75,
		"max": 1.5,
		"step": 0.05,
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
				return "Medium"
			"high":
				return "High"
			"custom":
				return "Custom"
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
		return "%.2fx" % float(value)
	return choice_label(setting_id, value)


static func reset_saved_file(path := SAVE_PATH) -> bool:
	if path.is_empty() or not FileAccess.file_exists(path):
		return false
	return DirAccess.remove_absolute(ProjectSettings.globalize_path(path)) == OK


func load_from_disk() -> void:
	values = defaults()
	load_status = "defaults"
	if save_path.is_empty():
		load_status = "missing"
		return
	if not FileAccess.file_exists(save_path):
		load_status = "missing"
		return
	var file := FileAccess.open(save_path, FileAccess.READ)
	if file == null:
		load_status = "broken"
		return
	if file.get_length() <= 0 or file.get_length() > MAX_SAVE_BYTES:
		file.close()
		load_status = "broken"
		return
	var text := file.get_as_text()
	file.close()
	var parser := JSON.new()
	if text.is_empty() or parser.parse(text) != OK:
		load_status = "broken"
		return
	var raw: Variant = parser.data
	if typeof(raw) != TYPE_DICTIONARY:
		load_status = "broken"
		return
	var data: Dictionary = raw
	if _whole(data.get("version", -1)) != SAVE_VERSION:
		load_status = "old"
		return
	var raw_values: Variant = data.get("values", null)
	if typeof(raw_values) != TYPE_DICTIONARY:
		load_status = "broken"
		return
	var saved: Dictionary = raw_values
	for row: Dictionary in DEFINITIONS:
		var setting_id := String(row.get("id", ""))
		if not saved.has(setting_id):
			continue
		var value: Variant = normalize_value(setting_id, saved.get(setting_id))
		if value != null:
			values[setting_id] = value
	_normalize_quality()
	load_status = "loaded"


func save_to_disk() -> bool:
	if not save_enabled or save_path.is_empty():
		return false
	var data := {"version": SAVE_VERSION, "values": values}
	var temp := save_path + ".tmp"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(data, "  "))
	file.close()
	if DirAccess.rename_absolute(temp, save_path) != OK:
		DirAccess.remove_absolute(temp)
		return false
	return true


func get_value(setting_id: String) -> Variant:
	return values.get(setting_id, definition(setting_id).get("default", null))


func set_value(setting_id: String, value: Variant) -> bool:
	if not is_valid_value(setting_id, value):
		return false
	var clean: Variant = normalize_value(setting_id, value)
	if setting_id == "quality":
		if not _set_quality(String(clean)):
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
	var row := definition(setting_id)
	if row.is_empty():
		return
	if setting_id == "quality":
		_set_quality(String(row.get("default", "high")))
	else:
		values[setting_id] = row.get("default", null)
		if String(row.get("tab", "")) == "Graphics":
			values["quality"] = "custom"
	_after_change(setting_id)


func reset_all() -> void:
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
	var preset := String(values.get("quality", "high"))
	if not PRESETS.has(preset):
		values["quality"] = "custom" if preset == "custom" else "high"
		return
	var preset_values: Dictionary = PRESETS[preset]
	for key: String in preset_values:
		if not _values_equal(values.get(key, null), preset_values[key]):
			values["quality"] = "custom"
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
	return Vector2i(w, h)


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
