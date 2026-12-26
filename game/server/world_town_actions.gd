extends RefCounted
## Server-owned actions in the 3D town: talk to the townsperson, drink at the
## well on the square marker, read the sign, enter a building and come back out.
##
## The data lives in game/world/town_actions.json. The server checks the whole
## file before start. The two building doors come from the town map door tiles,
## the well sits on the town map mark tile (the square marker) and the sign
## sits on the town map sign tile, so every action is tied to an object already
## in the map. The townsperson stands on one walkable tile near the square.
##
## The server owns the reach, the answer line, the well cooldown and the
## interior room. A client only sends the action name and draws the answer.

const MapLoader := preload("res://world/map.gd")
const CONFIG_PATH := "res://world/town_actions.json"
const INTERIOR_MAP_ID := "interior"
const INTERIOR_MAP_PATH := "res://world/interior.txt"
const PERIODS := ["morning", "day", "evening", "night"]
const KINDS := ["door", "well", "sign", "talk", "exit"]
const MAX_FILE_BYTES := 131072
const MAX_RADIUS := 8
const MAX_COOLDOWN := 3600
const MAX_HEAL := 100
const MAX_LINES_PER_PERIOD := 8
const MAX_LINE_LENGTH := 140
const MAX_NAME_LENGTH := 200
const MAX_ID_LENGTH := 80
const TOP_KEYS := ["note", "radius", "well_cooldown", "well_health", "townsperson", "well", "sign", "door_name", "interior"]
const PERSON_KEYS := ["id", "name", "x", "y", "lines"]
const NAMED_KEYS := ["id", "name"]
const INTERIOR_KEYS := ["map", "name", "file", "enter_x", "enter_y", "door_x", "door_y"]
## Plain refusal lines.
const WRONG_MAP_LINE := "that is not on this map"
const SERVER_OWNS_LINE := "the server owns the town actions"
const TOO_FAR_TALK_LINE := "too far to talk"
const TOO_FAR_DRINK_LINE := "too far to drink"
const TOO_FAR_SIGN_LINE := "too far to read the sign"
const TOO_FAR_DOOR_LINE := "too far to enter"
const TOO_FAR_EXIT_LINE := "too far to leave"
const WELL_WAIT_LINE := "the well needs a moment"
const ENTER_LINE := "you enter the building"
## The line when the door back out returns the player to the street.
const LEAVE_LINE := "you step back into the street"
const TOWN_SIGN_PREFIX := "The sign reads: "
const SQUARE_MARKER_TEXT := " The square marker is at "

var radius := 2
var well_cooldown := 20
var well_health := 1
var person_id := ""
var person_name := ""
var person_tile := Vector2i(-1, -1)
var lines_by_period: Dictionary = {}
var well_id := ""
var well_name := ""
var sign_id := ""
var sign_name := ""
var door_name := ""
## One entry per town action: {id, kind, name, map, x, y}.
var actions: Array = []
var by_id: Dictionary = {}
var interior_name := ""
var interior_map = null
var interior_enter := Vector2i(-1, -1)
var interior_door := Vector2i(-1, -1)
var errors: Array = []


func setup(town_map, path := CONFIG_PATH) -> bool:
	radius = 2
	well_cooldown = 20
	well_health = 1
	person_id = ""
	person_name = ""
	person_tile = Vector2i(-1, -1)
	lines_by_period = {}
	well_id = ""
	well_name = ""
	sign_id = ""
	sign_name = ""
	door_name = ""
	actions = []
	by_id = {}
	interior_name = ""
	interior_map = null
	interior_enter = Vector2i(-1, -1)
	interior_door = Vector2i(-1, -1)
	errors = []
	if town_map == null:
		errors.append("town actions need the town map")
		return false
	if not FileAccess.file_exists(path):
		errors.append("no town action data at " + path)
		return false
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		errors.append("cannot read town action data at " + path)
		return false
	if file.get_length() > MAX_FILE_BYTES:
		file.close()
		errors.append("town action data at " + path + " is too large")
		return false
	var text := file.get_as_text()
	file.close()
	var json := JSON.new()
	if json.parse(text) != OK:
		errors.append("town action data at " + path + " is not valid JSON")
		return false
	var parsed: Variant = json.data
	if typeof(parsed) != TYPE_DICTIONARY:
		errors.append("town action data at " + path + " is not a JSON object")
		return false
	var data: Dictionary = parsed
	_check_keys(data, TOP_KEYS, "town action")
	var raw_note: Variant = data.get("note", null)
	if typeof(raw_note) != TYPE_STRING or String(raw_note).length() > 4000 or not String(raw_note).begins_with("PLACEHOLDER"):
		errors.append("the town action note is not a PLACEHOLDER line")
	if not _whole_in_range(data.get("radius", null), 1, MAX_RADIUS):
		errors.append("town action radius must be a whole number from 1 to " + str(MAX_RADIUS))
	else:
		radius = int(data.get("radius", 2))
	if not _whole_in_range(data.get("well_cooldown", null), 1, MAX_COOLDOWN):
		errors.append("town action well_cooldown must be a whole number from 1 to " + str(MAX_COOLDOWN))
	else:
		well_cooldown = int(data.get("well_cooldown", 20))
	if not _whole_in_range(data.get("well_health", null), 1, MAX_HEAL):
		errors.append("town action well_health must be a whole number from 1 to " + str(MAX_HEAL))
	else:
		well_health = int(data.get("well_health", 1))
	_load_person(data.get("townsperson", null), town_map)
	_load_named(data.get("well", null), "well", town_map.mark, town_map)
	_load_named(data.get("sign", null), "sign", _first_tile(town_map, "sign"), town_map)
	var raw_door_name: Variant = data.get("door_name", null)
	if typeof(raw_door_name) != TYPE_STRING or not _plain(String(raw_door_name), MAX_NAME_LENGTH) or not String(raw_door_name).begins_with("PLACEHOLDER:"):
		errors.append("town action door_name is not a placeholder name")
	else:
		door_name = String(raw_door_name)
	_load_interior(data.get("interior", null))
	_build_actions(town_map)
	if not errors.is_empty():
		actions = []
		by_id = {}
		interior_map = null
		return false
	return true


func _check_keys(data: Dictionary, allowed: Array, context: String) -> void:
	for raw_key: Variant in data:
		if not allowed.has(String(raw_key)):
			errors.append("unknown " + context + " key: " + String(raw_key))


func _plain(text: String, max_length: int) -> bool:
	if text.is_empty() or text.length() > max_length or text.strip_edges() != text:
		return false
	for i in text.length():
		var code := text.unicode_at(i)
		if code < 32 or code == 127:
			return false
	return true


func _whole_in_range(raw: Variant, low: int, high: int) -> bool:
	if typeof(raw) == TYPE_INT:
		return int(raw) >= low and int(raw) <= high
	if typeof(raw) == TYPE_FLOAT:
		var value := float(raw)
		return is_finite(value) and value == floorf(value) and value >= float(low) and value <= float(high)
	return false


func _first_tile(map, tile_name: String) -> Vector2i:
	var tiles: Array = map.tiles_of(tile_name)
	if tiles.is_empty():
		return Vector2i(-1, -1)
	return tiles[0]


func _load_person(raw: Variant, town_map) -> void:
	if typeof(raw) != TYPE_DICTIONARY:
		errors.append("town actions have no townsperson object")
		return
	var data: Dictionary = raw
	_check_keys(data, PERSON_KEYS, "townsperson")
	var raw_id: Variant = data.get("id", null)
	if typeof(raw_id) != TYPE_STRING or not _plain(String(raw_id), MAX_ID_LENGTH):
		errors.append("townsperson id is missing or bad")
	else:
		person_id = String(raw_id)
	var raw_name: Variant = data.get("name", null)
	if typeof(raw_name) != TYPE_STRING or not _plain(String(raw_name), MAX_NAME_LENGTH) or not String(raw_name).begins_with("PLACEHOLDER:"):
		errors.append("townsperson name is not a placeholder name")
	else:
		person_name = String(raw_name)
	if not _whole_in_range(data.get("x", null), 0, 1023) or not _whole_in_range(data.get("y", null), 0, 1023):
		errors.append("townsperson needs whole x and y tiles")
		return
	var tile := Vector2i(int(data.get("x", -1)), int(data.get("y", -1)))
	if not town_map.walkable(tile.x, tile.y):
		errors.append("townsperson tile is not walkable: " + str(tile))
	if town_map.mark.x >= 0 and candidate_gap(tile, town_map.mark) > 4:
		errors.append("townsperson is not near the square: " + str(tile))
	person_tile = tile
	var raw_lines: Variant = data.get("lines", null)
	if typeof(raw_lines) != TYPE_DICTIONARY:
		errors.append("townsperson has no lines object")
		return
	var line_data: Dictionary = raw_lines
	_check_keys(line_data, PERIODS, "townsperson lines")
	for period: String in PERIODS:
		var raw_list: Variant = line_data.get(period, null)
		if typeof(raw_list) != TYPE_ARRAY or (raw_list as Array).is_empty():
			errors.append("townsperson has no lines for " + period)
			continue
		var list: Array = raw_list
		if list.size() > MAX_LINES_PER_PERIOD:
			errors.append("townsperson has too many lines for " + period)
		var clean: Array = []
		for raw_line: Variant in list:
			if typeof(raw_line) != TYPE_STRING or not _plain(String(raw_line), MAX_LINE_LENGTH):
				errors.append("townsperson line is missing or too long for " + period)
				continue
			clean.append(String(raw_line))
		if clean.is_empty():
			errors.append("townsperson has no plain lines for " + period)
			continue
		lines_by_period[period] = clean


func _load_named(raw: Variant, context: String, tile: Vector2i, town_map) -> void:
	if typeof(raw) != TYPE_DICTIONARY:
		errors.append("town actions have no " + context + " object")
		return
	var data: Dictionary = raw
	_check_keys(data, NAMED_KEYS, "town action " + context)
	var raw_id: Variant = data.get("id", null)
	var raw_name: Variant = data.get("name", null)
	if typeof(raw_id) != TYPE_STRING or not _plain(String(raw_id), MAX_ID_LENGTH):
		errors.append("town action " + context + " id is missing or bad")
	if typeof(raw_name) != TYPE_STRING or not _plain(String(raw_name), MAX_NAME_LENGTH) or not String(raw_name).begins_with("PLACEHOLDER:"):
		errors.append("town action " + context + " name is not a placeholder name")
	if context == "well":
		well_id = String(raw_id) if typeof(raw_id) == TYPE_STRING else ""
		well_name = String(raw_name) if typeof(raw_name) == TYPE_STRING else ""
		if tile.x < 0 or not town_map.walkable(tile.x, tile.y):
			errors.append("the town map has no walkable mark tile for the well")
	elif context == "sign":
		sign_id = String(raw_id) if typeof(raw_id) == TYPE_STRING else ""
		sign_name = String(raw_name) if typeof(raw_name) == TYPE_STRING else ""
		if tile.x < 0:
			errors.append("the town map has no sign tile for the sign")


func _load_interior(raw: Variant) -> void:
	if typeof(raw) != TYPE_DICTIONARY:
		errors.append("town actions have no interior object")
		return
	var data: Dictionary = raw
	_check_keys(data, INTERIOR_KEYS, "town interior")
	var raw_map: Variant = data.get("map", null)
	if typeof(raw_map) != TYPE_STRING or String(raw_map).strip_edges() != INTERIOR_MAP_ID:
		errors.append("the interior map id must be " + INTERIOR_MAP_ID)
	var raw_name: Variant = data.get("name", null)
	if typeof(raw_name) != TYPE_STRING or not _plain(String(raw_name), MAX_NAME_LENGTH) or not String(raw_name).begins_with("PLACEHOLDER:"):
		errors.append("the interior name is not a placeholder name")
	else:
		interior_name = String(raw_name)
	var raw_file: Variant = data.get("file", null)
	var file_path := String(raw_file).strip_edges() if typeof(raw_file) == TYPE_STRING else ""
	if file_path.is_empty() or not file_path.begins_with("res://world/") or not file_path.ends_with(".txt") or file_path.contains(".."):
		errors.append("the interior map file path is outside world data: " + file_path)
		return
	for key: String in ["enter_x", "enter_y", "door_x", "door_y"]:
		if not _whole_in_range(data.get(key, null), 0, 1023):
			errors.append("the interior needs whole " + key)
			return
	var map_loader = MapLoader.new()
	if not map_loader.load_file(file_path):
		for problem: Variant in map_loader.errors:
			errors.append("interior map: " + String(problem))
		return
	if String(map_loader.name) != INTERIOR_MAP_ID:
		errors.append("the interior map name is not " + INTERIOR_MAP_ID)
	var enter := Vector2i(int(data.get("enter_x", -1)), int(data.get("enter_y", -1)))
	var door := Vector2i(int(data.get("door_x", -1)), int(data.get("door_y", -1)))
	if not map_loader.walkable(enter.x, enter.y):
		errors.append("the interior enter tile is not walkable: " + str(enter))
	if not map_loader.walkable(door.x, door.y):
		errors.append("the interior door tile is not walkable: " + str(door))
	if candidate_gap(enter, door) > radius:
		errors.append("the interior door is out of reach from the enter tile")
	interior_map = map_loader
	interior_enter = enter
	interior_door = door


func _build_actions(town_map) -> void:
	var doors: Array = town_map.tiles_of("door")
	if doors.size() < 2:
		errors.append("the town map needs a door tile on each building")
	var used_ids: Dictionary = {}
	for i in doors.size():
		var tile: Vector2i = doors[i]
		var action_id := "town_door_%d" % (i + 1)
		_add_action(action_id, "door", door_name, tile, used_ids)
	_add_action(well_id, "well", well_name, town_map.mark, used_ids)
	var sign_tile := _first_tile(town_map, "sign")
	_add_action(sign_id, "sign", sign_name, sign_tile, used_ids)
	_add_action("town_talk", "talk", display_name(person_name), person_tile, used_ids)


func _add_action(action_id: String, kind: String, action_name: String, tile: Vector2i, used_ids: Dictionary) -> void:
	if action_id.is_empty():
		errors.append("town action " + kind + " has no id")
		return
	if used_ids.has(action_id):
		errors.append("the town action id is repeated: " + action_id)
		return
	used_ids[action_id] = true
	var entry := {
		"id": action_id,
		"kind": kind,
		"name": action_name,
		"map": "town",
		"x": tile.x,
		"y": tile.y,
	}
	actions.append(entry)
	by_id[action_id] = entry


## The plain display name with the placeholder prefix removed.
static func display_name(raw: String) -> String:
	var text := raw.strip_edges()
	if text.begins_with("PLACEHOLDER:"):
		text = text.substr("PLACEHOLDER:".length()).strip_edges()
	return text


func entry_of(action_id: String) -> Dictionary:
	if by_id.has(action_id):
		return by_id[action_id]
	return {}


func actions_of_kind(kind: String) -> Array:
	var out: Array = []
	for raw: Variant in actions:
		var entry: Dictionary = raw
		if String(entry.get("kind", "")) == kind:
			out.append(entry)
	return out


func action_of_kind(kind: String) -> Dictionary:
	for raw: Variant in actions:
		var entry: Dictionary = raw
		if String(entry.get("kind", "")) == kind:
			return entry
	return {}


static func candidate_gap(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)


func is_interior_map(map_id: String) -> bool:
	return map_id == INTERIOR_MAP_ID


## The plain action text shown after the key label in the prompt. Empty for an
## unknown kind.
static func action_text(kind: String, action_name: String) -> String:
	match kind:
		"talk":
			return "Talk to " + action_name
		"well":
			return "Drink at the well"
		"sign":
			return "Read the sign"
		"door":
			return "Enter the building"
		"exit":
			return "Go back to the street"
	return ""


## The public action list the server sends in the view for one map. Only the
## id, kind, name and tile go out; no rules or hidden state.
func view_actions(map_id: String) -> Array:
	var out: Array = []
	if map_id == INTERIOR_MAP_ID:
		out.append(
			{
				"id": "town_door_out",
				"kind": "exit",
				"name": "street",
				"x": interior_door.x,
				"y": interior_door.y,
			}
		)
		return out
	if map_id != "town":
		return []
	for raw: Variant in actions:
		var entry: Dictionary = raw
		out.append(
			{
				"id": String(entry.get("id", "")),
				"kind": String(entry.get("kind", "")),
				"name": String(entry.get("name", "")),
				"x": int(entry.get("x", 0)),
				"y": int(entry.get("y", 0)),
			}
		)
	return out


## The time of day period for a server clock total in minutes from day 1, 00:00.
static func period_at(total_minutes: int) -> String:
	var minute := posmod(total_minutes, 1440)
	if minute >= 6 * 60 and minute < 12 * 60:
		return "morning"
	if minute >= 12 * 60 and minute < 18 * 60:
		return "day"
	if minute >= 18 * 60 and minute < 22 * 60:
		return "evening"
	return "night"


## The townsperson line for the current place name and time of day. The line is
## picked from the person's own period list by the person name and the period.
func line_for(total_minutes: int) -> String:
	var period := period_at(total_minutes)
	if not lines_by_period.has(period):
		return ""
	var list: Array = lines_by_period[period]
	if list.is_empty():
		return ""
	var pick := absi(hash(display_name(person_name) + "|" + period)) % list.size()
	return String(list[pick])


## The plain sign line: the town name and the square marker tile.
func sign_line(town_display_name: String, square_marker: Vector2i) -> String:
	return (
		TOWN_SIGN_PREFIX
		+ town_display_name
		+ "."
		+ SQUARE_MARKER_TEXT
		+ str(square_marker.x)
		+ ", "
		+ str(square_marker.y)
		+ "."
	)


static func drink_line(gain: int, health: int, health_max: int) -> String:
	return "you drink from the well: health +" + str(gain) + ", now " + str(health) + " of " + str(health_max)
