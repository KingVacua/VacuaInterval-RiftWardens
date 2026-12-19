extends RefCounted
## The daily routine and opening hours read from game/world/routine.json.
##
## One place entry has a neutral id, placeholder name, kind, town map tile and
## optional opening hours and door tile. One person entry has a neutral id, a
## sleep place and a full-day schedule of place and state. The loader checks the
## whole file before start: missing person, unknown place, backwards hours,
## overlapping or gapped schedule and overlapping sleep all stop start with one
## plain error line that names the file and entry.
##
## The same server clock drives every schedule and every opening hour. A place
## with hours is open from an open minute to its close minute, closed at the
## close minute and outside the window. A closed place with a door tile blocks
## movement on that tile like a closed interactive door.

const PathFinder := preload("res://world/path.gd")

const CONFIG_PATH := "res://world/routine.json"
const MAX_FILE_BYTES := 262144
const MAX_PLACES := 128
const MAX_PEOPLE := 64
const MAX_SCHEDULE := 32
const MAX_HOURS := 4
const MINUTES_PER_DAY := 1440
const TOP_KEYS := ["note", "places", "people"]
const PLACE_KEYS := ["id", "name", "kind", "map", "x", "y", "hours", "door"]
const PERSON_KEYS := ["id", "sleep", "schedule"]
const SLOT_KEYS := ["start", "end", "place", "state"]
const PLACE_KINDS := ["home", "rest", "work", "shop", "eating"]
const SCHEDULE_STATES := ["working", "resting", "eating", "closed"]
const REQUIRED_PEOPLE := [
	"townsperson 1",
	"townsperson 2",
	"townsperson 3",
	"townsperson 4",
	"townsperson 5",
	"training partner",
]
const SHOP_CLOSED_LINE := "the shop is closed"
const WORK_CLOSED_LINE := "the workplace is closed"
const ROUTINE_MAP := "town"

var note := ""
var places: Array = []
var people: Array = []
var place_by_id: Dictionary = {}
var person_by_id: Dictionary = {}
var errors: Array = []


## Reads and checks the whole routine file against the town map. Returns false
## with `errors` on any missing or malformed field instead of keeping a partial
## file.
func setup(path := CONFIG_PATH, town_map = null) -> bool:
	note = ""
	places = []
	people = []
	place_by_id = {}
	person_by_id = {}
	errors = []
	if not FileAccess.file_exists(path):
		errors.append("no routine data at " + path)
		return false
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		errors.append("cannot read routine data at " + path)
		return false
	if file.get_length() > MAX_FILE_BYTES:
		file.close()
		errors.append("routine data at " + path + " is too large")
		return false
	var text := file.get_as_text()
	file.close()
	if text.is_empty():
		errors.append("no routine data at " + path)
		return false
	var json := JSON.new()
	if json.parse(text) != OK:
		errors.append("routine data at " + path + " is not valid JSON: " + json.get_error_message())
		return false
	var parsed: Variant = json.data
	if typeof(parsed) != TYPE_DICTIONARY:
		errors.append("routine data at " + path + " is not a JSON object")
		return false
	var config: Dictionary = parsed
	_check_keys(config, TOP_KEYS, "routine")
	var raw_note: Variant = config.get("note", null)
	if (
		typeof(raw_note) != TYPE_STRING
		or String(raw_note).length() > 4000
		or not String(raw_note).begins_with("PLACEHOLDER:")
	):
		errors.append("the routine note is not a PLACEHOLDER line")
	if town_map == null:
		errors.append("routine data has no town map")
		return false
	var raw_places: Variant = config.get("places", null)
	if typeof(raw_places) != TYPE_ARRAY:
		errors.append("routine data has no places array")
		return false
	var place_list: Array = raw_places
	if place_list.is_empty():
		errors.append("routine data has no place entries")
	if place_list.size() > MAX_PLACES:
		errors.append("routine data has too many place entries: " + str(place_list.size()))
	var used_tiles: Dictionary = {}
	for index in place_list.size():
		_load_place(place_list[index], index, town_map, used_tiles)
	if not errors.is_empty():
		places = []
		place_by_id = {}
		return false
	var has_shop := false
	var has_work := false
	for place: Dictionary in places:
		if String(place["kind"]) == "shop":
			has_shop = true
		if String(place["kind"]) == "work":
			has_work = true
	if not has_shop:
		errors.append("routine data has no shop place")
	if not has_work:
		errors.append("routine data has no work place")
	var raw_people: Variant = config.get("people", null)
	if typeof(raw_people) != TYPE_ARRAY:
		errors.append("routine data has no people array")
		return false
	var people_list: Array = raw_people
	if people_list.is_empty():
		errors.append("routine data has no people entries")
	if people_list.size() > MAX_PEOPLE:
		errors.append("routine data has too many people entries: " + str(people_list.size()))
	for index in people_list.size():
		_load_person(people_list[index], index, town_map)
	if errors.is_empty():
		for wanted: String in REQUIRED_PEOPLE:
			if not person_by_id.has(wanted):
				errors.append("person " + wanted + " is missing from routine data")
	if not errors.is_empty():
		places = []
		people = []
		place_by_id = {}
		person_by_id = {}
		return false
	note = String(raw_note)
	return true


func _load_place(raw: Variant, index: int, town_map, used_tiles: Dictionary) -> void:
	if typeof(raw) != TYPE_DICTIONARY:
		errors.append("place entry #" + str(index) + " is not an object")
		return
	var entry: Dictionary = raw
	var raw_id: Variant = entry.get("id", null)
	if typeof(raw_id) != TYPE_STRING or String(raw_id).strip_edges().is_empty():
		errors.append("place entry #" + str(index) + " is missing a place id")
		return
	var place_id := String(raw_id).strip_edges()
	if not _plain_text(place_id, 64):
		errors.append("place entry #" + str(index) + " has a bad place id: " + place_id)
		return
	if place_by_id.has(place_id):
		errors.append("place id is repeated: " + place_id)
		return
	_check_keys(entry, PLACE_KEYS, "place " + place_id)
	var raw_name: Variant = entry.get("name", null)
	if (
		typeof(raw_name) != TYPE_STRING
		or not _plain_text(String(raw_name), 200)
		or not String(raw_name).begins_with("PLACEHOLDER:")
	):
		errors.append("place " + place_id + " has no placeholder name")
	var raw_kind: Variant = entry.get("kind", null)
	var kind := String(raw_kind).strip_edges() if typeof(raw_kind) == TYPE_STRING else ""
	if kind.is_empty() or not PLACE_KINDS.has(kind):
		errors.append("place " + place_id + " has an unknown kind: " + kind)
	var raw_map: Variant = entry.get("map", null)
	var map_id := String(raw_map).strip_edges() if typeof(raw_map) == TYPE_STRING else ""
	if map_id != ROUTINE_MAP:
		errors.append("place " + place_id + " must be on the town map")
	var x := _whole(entry.get("x", null))
	var y := _whole(entry.get("y", null))
	if x < 0 or y < 0:
		errors.append("place " + place_id + " has a bad tile")
		return
	var tile := Vector2i(x, y)
	if not town_map.walkable(x, y):
		errors.append("place " + place_id + " is on a blocked tile: " + str(x) + "," + str(y))
		return
	if used_tiles.has(tile):
		errors.append("place " + place_id + " uses the tile of " + String(used_tiles[tile]))
		return
	used_tiles[tile] = place_id
	var hours: Array = []
	if entry.has("hours"):
		hours = _load_hours(entry.get("hours", null), place_id)
	var door := Vector2i(-1, -1)
	if entry.has("door"):
		door = _load_door(entry.get("door", null), place_id, town_map)
	places.append(
		{
			"id": place_id,
			"name": String(raw_name) if typeof(raw_name) == TYPE_STRING else "",
			"kind": kind,
			"map": map_id,
			"x": x,
			"y": y,
			"tile": tile,
			"hours": hours,
			"door": door,
		}
	)
	place_by_id[place_id] = places[places.size() - 1]


func _load_hours(raw: Variant, place_id: String) -> Array:
	var out: Array = []
	if typeof(raw) != TYPE_ARRAY:
		errors.append("place " + place_id + " has bad hours")
		return out
	var list: Array = raw
	if list.is_empty() or list.size() > MAX_HOURS:
		errors.append("place " + place_id + " has bad hour windows")
		return out
	var last_close := -1
	for raw_window: Variant in list:
		if typeof(raw_window) != TYPE_DICTIONARY:
			errors.append("place " + place_id + " has a bad hour window")
			continue
		var window: Dictionary = raw_window
		_check_keys(window, ["open", "close"], "place " + place_id + " hour window")
		var open := _parse_time(window.get("open", null), false)
		var close := _parse_time(window.get("close", null), true)
		if open < 0 or close < 0:
			errors.append("place " + place_id + " has a bad hour time")
			continue
		if close <= open:
			errors.append(
				"place " + place_id + " has backwards hours: " + String(window.get("open", "")) + " to " + String(window.get("close", ""))
			)
			continue
		if open < last_close:
			errors.append("place " + place_id + " has overlapping hours")
			continue
		last_close = close
		out.append({"open": open, "close": close, "open_text": String(window["open"]), "close_text": String(window["close"])})
	return out


func _load_door(raw: Variant, place_id: String, town_map) -> Vector2i:
	if typeof(raw) != TYPE_DICTIONARY:
		errors.append("place " + place_id + " has a bad door tile")
		return Vector2i(-1, -1)
	var door: Dictionary = raw
	_check_keys(door, ["x", "y"], "place " + place_id + " door")
	var x := _whole(door.get("x", null))
	var y := _whole(door.get("y", null))
	if x < 0 or y < 0 or not town_map.walkable(x, y):
		errors.append("place " + place_id + " has a bad door tile")
		return Vector2i(-1, -1)
	return Vector2i(x, y)


func _load_person(raw: Variant, index: int, town_map) -> void:
	if typeof(raw) != TYPE_DICTIONARY:
		errors.append("person entry #" + str(index) + " is not an object")
		return
	var entry: Dictionary = raw
	var raw_id: Variant = entry.get("id", null)
	if typeof(raw_id) != TYPE_STRING or String(raw_id).strip_edges().is_empty():
		errors.append("person entry #" + str(index) + " is missing a person id")
		return
	var person_id := String(raw_id).strip_edges()
	if not _plain_text(person_id, 64):
		errors.append("person entry #" + str(index) + " has a bad person id: " + person_id)
		return
	if not REQUIRED_PEOPLE.has(person_id):
		errors.append("person " + person_id + " is not a known person")
		return
	if person_by_id.has(person_id):
		errors.append("person id is repeated: " + person_id)
		return
	_check_keys(entry, PERSON_KEYS, "person " + person_id)
	var raw_sleep: Variant = entry.get("sleep", null)
	var sleep_place := String(raw_sleep).strip_edges() if typeof(raw_sleep) == TYPE_STRING else ""
	if sleep_place.is_empty() or not place_by_id.has(sleep_place):
		errors.append("person " + person_id + " names an unknown sleep place: " + sleep_place)
	var raw_schedule: Variant = entry.get("schedule", null)
	if typeof(raw_schedule) != TYPE_ARRAY or (raw_schedule as Array).is_empty():
		errors.append("person " + person_id + " has no schedule")
		return
	var slots: Array = raw_schedule
	if slots.size() > MAX_SCHEDULE:
		errors.append("person " + person_id + " has too many schedule entries")
		return
	var clean: Array = []
	for slot_index in slots.size():
		var loaded: Dictionary = _load_slot(slots[slot_index], slot_index, person_id)
		if loaded.is_empty():
			return
		clean.append(loaded)
	if errors.size() > 0:
		return
	clean.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["start"]) < int(b["start"]))
	var cursor := 0
	var previous_state := ""
	var previous_place := ""
	for index_slot in clean.size():
		var slot: Dictionary = clean[index_slot]
		var start: int = int(slot["start"])
		var end: int = int(slot["end"])
		var place_id := String(slot["place"])
		var state := String(slot["state"])
		if start < cursor:
			if (state == "resting" and place_id == sleep_place) or (previous_state == "resting" and previous_place == sleep_place):
				errors.append(
					"person " + person_id + " has overlapping sleep at " + _time_text(start)
				)
			else:
				errors.append(
					"person " + person_id + " schedule overlaps at " + _time_text(start)
				)
			return
		if start > cursor:
			errors.append(
				"person " + person_id + " schedule has a gap at " + _time_text(cursor)
			)
			return
		var place: Dictionary = place_by_id[place_id]
		if not _place_open_during(place, start, end):
			errors.append(
				"person " + person_id + " schedules closed place " + place_id + " at " + _time_text(start)
			)
			return
		cursor = end
		previous_state = state
		previous_place = place_id
	if cursor != MINUTES_PER_DAY:
		errors.append(
			"person " + person_id + " schedule does not cover the day"
		)
		return
	for i in clean.size():
		var here_slot: Dictionary = clean[i]
		var next_slot: Dictionary = clean[(i + 1) % clean.size()]
		var from_place: Dictionary = place_by_id[String(here_slot["place"])]
		var to_place: Dictionary = place_by_id[String(next_slot["place"])]
		var from_tile: Vector2i = from_place["tile"]
		var to_tile: Vector2i = to_place["tile"]
		if from_tile == to_tile:
			continue
		if PathFinder.find(town_map, from_tile, to_tile).is_empty():
			errors.append(
				"person " + person_id + " has no route from " + String(here_slot["place"]) + " to " + String(next_slot["place"])
			)
			return
	person_by_id[person_id] = {
		"id": person_id,
		"sleep": sleep_place,
		"schedule": clean,
	}
	people.append(person_by_id[person_id])


func _load_slot(raw: Variant, index: int, person_id: String) -> Dictionary:
	if typeof(raw) != TYPE_DICTIONARY:
		errors.append("person " + person_id + " schedule entry #" + str(index) + " is not an object")
		return {}
	var slot: Dictionary = raw
	_check_keys(slot, SLOT_KEYS, "person " + person_id + " schedule entry #" + str(index))
	var start := _parse_time(slot.get("start", null), false)
	var end := _parse_time(slot.get("end", null), true)
	if start < 0 or end < 0:
		errors.append("person " + person_id + " schedule entry #" + str(index) + " has a bad time")
		return {}
	if end <= start:
		errors.append(
			"person " + person_id + " has backwards hours: " + String(slot.get("start", "")) + " to " + String(slot.get("end", ""))
		)
		return {}
	var raw_place: Variant = slot.get("place", null)
	var place_id := String(raw_place).strip_edges() if typeof(raw_place) == TYPE_STRING else ""
	if place_id.is_empty() or not place_by_id.has(place_id):
		errors.append("person " + person_id + " names an unknown place: " + place_id)
		return {}
	var raw_state: Variant = slot.get("state", null)
	var state := String(raw_state).strip_edges() if typeof(raw_state) == TYPE_STRING else ""
	if state.is_empty() or not SCHEDULE_STATES.has(state):
		errors.append("person " + person_id + " has an unknown state: " + state)
		return {}
	return {"start": start, "end": end, "place": place_id, "state": state}


func _place_open_during(place: Dictionary, start: int, end: int) -> bool:
	var hours: Array = place.get("hours", [])
	if hours.is_empty():
		return true
	for raw_window: Variant in hours:
		var window: Dictionary = raw_window
		if start >= int(window["open"]) and end <= int(window["close"]):
			return true
	return false


func _check_keys(data: Dictionary, allowed: Array, context: String) -> void:
	for raw_key: Variant in data:
		var key := String(raw_key)
		if not allowed.has(key):
			errors.append("unknown " + context + " key: " + key)


func _plain_text(text: String, max_length: int) -> bool:
	if text.is_empty() or text.length() > max_length:
		return false
	for i in text.length():
		var code := text.unicode_at(i)
		if code < 32 or code == 127:
			return false
	return true


func _whole(raw: Variant) -> int:
	if typeof(raw) == TYPE_INT:
		return int(raw) if int(raw) >= 0 and int(raw) <= 1000000 else -1
	if typeof(raw) == TYPE_FLOAT:
		var value := float(raw)
		if not is_finite(value) or value != floorf(value) or value < 0.0 or value > 1000000.0:
			return -1
		return int(value)
	return -1


func _parse_time(raw: Variant, allow_end_of_day: bool) -> int:
	if typeof(raw) != TYPE_STRING:
		return -1
	var text := String(raw)
	if text.length() != 5 or text[2] != ":":
		return -1
	var hour_text := text.substr(0, 2)
	var minute_text := text.substr(3, 2)
	if not hour_text.is_valid_int() or not minute_text.is_valid_int():
		return -1
	var hour_value := int(hour_text)
	var minute_value := int(minute_text)
	if minute_value < 0 or minute_value > 59:
		return -1
	if hour_value == 24 and minute_value == 0 and allow_end_of_day:
		return MINUTES_PER_DAY
	if hour_value < 0 or hour_value > 23:
		return -1
	return hour_value * 60 + minute_value


func _time_text(minutes: int) -> String:
	var clean := clampi(minutes, 0, MINUTES_PER_DAY)
	return str(clean / 60).pad_zeros(2) + ":" + str(clean % 60).pad_zeros(2)


func place_ids() -> Array:
	var out: Array = []
	for place: Dictionary in places:
		out.append(String(place["id"]))
	return out


func person_ids() -> Array:
	var out: Array = []
	for person: Dictionary in people:
		out.append(String(person["id"]))
	return out


func place(place_id: String) -> Dictionary:
	return place_by_id.get(place_id, {})


func place_tile(place_id: String) -> Vector2i:
	var entry: Dictionary = place_by_id.get(place_id, {})
	if entry.is_empty():
		return Vector2i(-1, -1)
	return entry["tile"]


## The schedule entry active at one game clock minute of the day.
func schedule_for(person_id: String, total_minutes: int) -> Dictionary:
	var person: Dictionary = person_by_id.get(person_id, {})
	if person.is_empty():
		return {}
	var minute_of_day := posmod(int(total_minutes), MINUTES_PER_DAY)
	for raw_slot: Variant in person.get("schedule", []):
		var slot: Dictionary = raw_slot
		if minute_of_day >= int(slot["start"]) and minute_of_day < int(slot["end"]):
			return {
				"place": String(slot["place"]),
				"state": String(slot["state"]),
				"start": int(slot["start"]),
				"end": int(slot["end"]),
				"key": String(slot["place"]) + ":" + String(slot["state"]) + ":" + str(int(slot["start"])),
			}
	var first: Dictionary = (person.get("schedule", []) as Array)[0]
	return {
		"place": String(first["place"]),
		"state": String(first["state"]),
		"start": int(first["start"]),
		"end": int(first["end"]),
		"key": String(first["place"]) + ":" + String(first["state"]) + ":" + str(int(first["start"])),
	}


func is_open(place_id: String, total_minutes: int) -> bool:
	var entry: Dictionary = place(place_id)
	if entry.is_empty():
		return false
	var hours: Array = entry.get("hours", [])
	if hours.is_empty():
		return true
	var minute_of_day := posmod(int(total_minutes), MINUTES_PER_DAY)
	for raw_window: Variant in hours:
		var window: Dictionary = raw_window
		if minute_of_day >= int(window["open"]) and minute_of_day < int(window["close"]):
			return true
	return false


func first_place_of_kind(kind: String) -> String:
	for place_entry: Dictionary in places:
		if String(place_entry.get("kind", "")) == kind:
			return String(place_entry["id"])
	return ""


func closed_door_tiles(total_minutes: int) -> Dictionary:
	var out: Dictionary = {}
	for place_entry: Dictionary in places:
		var hours: Array = place_entry.get("hours", [])
		if hours.is_empty():
			continue
		if is_open(String(place_entry["id"]), total_minutes):
			continue
		var door: Vector2i = place_entry.get("door", Vector2i(-1, -1))
		if door.x >= 0 and door.y >= 0:
			out[door] = true
	return out


func uses_hours(place_id: String) -> bool:
	var entry: Dictionary = place(place_id)
	return not (entry.get("hours", []) as Array).is_empty()
