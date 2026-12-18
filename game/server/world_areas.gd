extends RefCounted
## Server-owned playable area list from game/world/areas.json.
##
## Every area names its plain map text file, display name, size, safe or wild
## setting, creature spawns and exits. The whole file is checked before the
## server starts: a missing map, wrong size, blocked exit, exit with no return
## exit, creature on a safe area or blocked spawn refuses start with clear
## errors instead of loading half the world.

const CONFIG_PATH := "res://world/areas.json"
const MapLoader := preload("res://world/map.gd")

var config: Dictionary = {}
var area_order: Array = []
var areas: Dictionary = {}
var maps: Dictionary = {}
var errors: Array = []


func setup(path := CONFIG_PATH) -> bool:
	config = {}
	area_order = []
	areas = {}
	maps = {}
	errors = []
	if not FileAccess.file_exists(path):
		errors.append("no areas data at " + path)
		return false
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		errors.append("no areas data at " + path)
		return false
	var json := JSON.new()
	if json.parse(text) != OK:
		errors.append("areas data at " + path + " is not valid JSON: " + json.get_error_message())
		return false
	var parsed: Variant = json.data
	if typeof(parsed) != TYPE_DICTIONARY:
		errors.append("areas data at " + path + " is not a JSON object")
		return false
	config = parsed
	if not String(config.get("note", "")).begins_with("PLACEHOLDER:"):
		errors.append("the areas note is not a PLACEHOLDER line")
	var raw_areas: Variant = config.get("areas", null)
	if typeof(raw_areas) != TYPE_ARRAY:
		errors.append("areas data has no areas array")
		return false
	var list: Array = raw_areas
	if list.is_empty():
		errors.append("areas data has no area entries")
		return false
	for raw_area: Variant in list:
		_load_area(raw_area)
	if areas.is_empty() and errors.is_empty():
		errors.append("areas data has no valid area entry")
	if not areas.has("town"):
		errors.append("areas data has no town area")
	if not areas.has("wild"):
		errors.append("areas data has no wild area")
	if errors.is_empty():
		_validate_exits_and_spawns()
	if not errors.is_empty():
		area_order = []
		areas = {}
		maps = {}
		return false
	return true


func _is_whole(raw: Variant) -> bool:
	if typeof(raw) == TYPE_INT:
		return true
	if typeof(raw) == TYPE_FLOAT:
		var value := float(raw)
		return value == floorf(value)
	return false


func _load_area(raw_area: Variant) -> void:
	if typeof(raw_area) != TYPE_DICTIONARY:
		errors.append("an area entry is not an object")
		return
	var area: Dictionary = raw_area
	var area_id := String(area.get("id", "")).strip_edges()
	if area_id.is_empty():
		errors.append("an area entry has no id")
		return
	if areas.has(area_id):
		errors.append("the area id is repeated: " + area_id)
		return
	var display := String(area.get("name", ""))
	if not display.begins_with("PLACEHOLDER:"):
		errors.append("the area name is not a placeholder: " + area_id)
	if typeof(area.get("safe", null)) != TYPE_BOOL:
		errors.append("the area needs a true or false safe field: " + area_id)
		return
	var safe := bool(area.get("safe", false))
	var size: Variant = area.get("size", null)
	if typeof(size) != TYPE_DICTIONARY:
		errors.append("the area has no size object: " + area_id)
		return
	var size_dict: Dictionary = size
	if not _is_whole(size_dict.get("width", null)) or int(size_dict.get("width", 0)) <= 0:
		errors.append("the area needs a positive whole width: " + area_id)
	if not _is_whole(size_dict.get("height", null)) or int(size_dict.get("height", 0)) <= 0:
		errors.append("the area needs a positive whole height: " + area_id)
	var width := int(size_dict.get("width", 0))
	var height := int(size_dict.get("height", 0))
	var file_path := String(area.get("file", "")).strip_edges()
	if file_path.is_empty():
		errors.append("the area has no map file path: " + area_id)
		return
	var map = MapLoader.new()
	if not map.load_file(file_path):
		for problem: Variant in map.errors:
			errors.append("area " + area_id + ": " + String(problem))
		return
	if String(map.name) != area_id:
		errors.append("the area id and map name differ: " + area_id + " vs " + String(map.name))
	if int(map.width) != width or int(map.height) != height:
		errors.append(
			(
				"the area size does not match its map: "
				+ area_id
				+ " wants "
				+ str(width)
				+ "x"
				+ str(height)
				+ " map is "
				+ str(map.width)
				+ "x"
				+ str(map.height)
			)
		)
	var raw_exits: Variant = area.get("exits", null)
	if typeof(raw_exits) != TYPE_ARRAY or (raw_exits as Array).is_empty():
		errors.append("the area has no exits array: " + area_id)
		return
	var clean_exits: Array = []
	for raw_exit: Variant in raw_exits:
		if typeof(raw_exit) != TYPE_DICTIONARY:
			errors.append("an area exit is not an object: " + area_id)
			continue
		var exit: Dictionary = raw_exit
		if not _is_whole(exit.get("x", null)) or not _is_whole(exit.get("y", null)):
			errors.append("an area exit needs whole x and y tiles: " + area_id)
			continue
		var to_id := String(exit.get("to", "")).strip_edges()
		if to_id.is_empty():
			errors.append("an area exit has no destination: " + area_id)
			continue
		clean_exits.append({"x": int(exit.get("x", -1)), "y": int(exit.get("y", -1)), "to": to_id})
	var raw_spawns: Variant = area.get("creature_spawns", null)
	if typeof(raw_spawns) != TYPE_ARRAY:
		errors.append("the area has no creature_spawns array: " + area_id)
		return
	var clean_spawns: Array = []
	for raw_spawn: Variant in raw_spawns:
		if typeof(raw_spawn) != TYPE_DICTIONARY:
			errors.append("an area creature spawn is not an object: " + area_id)
			continue
		var spawn: Dictionary = raw_spawn
		if not _is_whole(spawn.get("x", null)) or not _is_whole(spawn.get("y", null)):
			errors.append("an area creature spawn needs whole x and y tiles: " + area_id)
			continue
		var kind_id := String(spawn.get("kind", "")).strip_edges()
		if kind_id.is_empty():
			errors.append("an area creature spawn has no kind: " + area_id)
			continue
		clean_spawns.append({"kind": kind_id, "x": int(spawn.get("x", -1)), "y": int(spawn.get("y", -1))})
	areas[area_id] = {
		"id": area_id,
		"name": display,
		"safe": safe,
		"width": width,
		"height": height,
		"file": file_path,
		"creature_spawns": clean_spawns,
		"exits": clean_exits,
	}
	maps[area_id] = map
	area_order.append(area_id)


func _validate_exits_and_spawns() -> void:
	for area_id: String in area_order:
		var area: Dictionary = areas[area_id]
		var map = maps[area_id]
		var seen_exits: Dictionary = {}
		for exit: Dictionary in area.get("exits", []):
			var tile := Vector2i(int(exit.get("x", -1)), int(exit.get("y", -1)))
			var to_id := String(exit.get("to", ""))
			if tile.x < 0 or tile.y < 0 or tile.x >= int(area["width"]) or tile.y >= int(area["height"]):
				errors.append("area exit is out of bounds: " + area_id + " " + str(tile))
			elif not map.walkable(tile.x, tile.y) or map.tile_at(tile.x, tile.y) == "void":
				errors.append("area exit is on a blocked tile: " + area_id + " " + str(tile))
			if seen_exits.has(tile):
				errors.append("two exits share tile " + str(tile) + " in " + area_id)
			seen_exits[tile] = to_id
			if not areas.has(to_id):
				errors.append("area exit names an unknown destination: " + area_id + " -> " + to_id)
				continue
			if to_id == area_id:
				errors.append("area exit returns to its own area: " + area_id)
				continue
			var found_return := false
			for back: Dictionary in (areas[to_id] as Dictionary).get("exits", []):
				if String(back.get("to", "")) == area_id:
					found_return = true
					break
			if not found_return:
				errors.append("area exit has no matching return exit: " + area_id + " -> " + to_id)
		var spawns: Array = area.get("creature_spawns", [])
		if bool(area.get("safe", true)) and not spawns.is_empty():
			errors.append("safe area has creature spawns: " + area_id)
		var seen_spawns: Dictionary = {}
		for spawn: Dictionary in spawns:
			var tile := Vector2i(int(spawn.get("x", -1)), int(spawn.get("y", -1)))
			if tile.x < 0 or tile.y < 0 or tile.x >= int(area["width"]) or tile.y >= int(area["height"]):
				errors.append("area creature spawn is out of bounds: " + area_id + " " + str(tile))
			elif not map.walkable(tile.x, tile.y) or map.tile_at(tile.x, tile.y) == "void":
				errors.append("area creature spawn is on a blocked tile: " + area_id + " " + str(tile))
			if seen_exits.has(tile):
				errors.append("area creature spawn is on an exit tile: " + area_id + " " + str(tile))
			if seen_spawns.has(tile):
				errors.append("two creature spawns share tile " + str(tile) + " in " + area_id)
			seen_spawns[tile] = true


func area(area_id: String) -> Dictionary:
	if areas.has(area_id):
		return areas[area_id]
	return {}


func area_ids() -> Array:
	return area_order.duplicate()


func all_areas() -> Array:
	var out: Array = []
	for area_id: String in area_order:
		out.append(areas[area_id])
	return out


func map_of(area_id: String):
	return maps.get(area_id, null)


func display_name(area_id: String) -> String:
	var entry := area(area_id)
	if entry.is_empty():
		return area_id
	return String(entry.get("name", area_id))


func is_safe(area_id: String) -> bool:
	var entry := area(area_id)
	return bool(entry.get("safe", true))


func exit_at(area_id: String, tile: Vector2i) -> Dictionary:
	var entry := area(area_id)
	for raw_exit: Variant in entry.get("exits", []):
		if typeof(raw_exit) != TYPE_DICTIONARY:
			continue
		var exit: Dictionary = raw_exit
		if int(exit.get("x", -1)) == tile.x and int(exit.get("y", -1)) == tile.y:
			return exit.duplicate(true)
	return {}


func return_exit(dest_id: String, from_id: String) -> Dictionary:
	var dest := area(dest_id)
	for raw_exit: Variant in dest.get("exits", []):
		if typeof(raw_exit) != TYPE_DICTIONARY:
			continue
		var exit: Dictionary = raw_exit
		if String(exit.get("to", "")) == from_id:
			return exit.duplicate(true)
	return {}


func exits_of(area_id: String) -> Array:
	var entry := area(area_id)
	var out: Array = []
	for raw_exit: Variant in entry.get("exits", []):
		if typeof(raw_exit) == TYPE_DICTIONARY:
			out.append((raw_exit as Dictionary).duplicate(true))
	return out
