extends RefCounted
## Server-owned world interactive objects from game/world/interactives.json.
##
## A sign, door, chest, well, campfire, lever or gate is plain data: an id, kind,
## map id, tile, placeholder label and description, and one small effect. The
## server checks the whole file before start, checks reach and map on every use,
## and owns every state change. Shared states (open/closed doors, gates and
## levers, lit light objects) are saved through the server store and survive a
## restart. Chest taken state belongs to one character and is saved beside the
## character, so another character can still take the same chest once.

const CONFIG_PATH := "res://world/interactives.json"
const STATE_NAME := "interactive_state.json"
## Same reach rule as the shop: the sum of the x and y tile gaps, at most 4.
const INTERACTIVE_DISTANCE := 4
const KINDS := ["sign", "door", "chest", "well", "campfire", "lever", "gate"]
const EFFECT_KINDS := ["read_text", "open_close", "open", "close", "take_once", "rest_bonus", "light"]
const BAD_TARGET_LINE := "no such interactive"
const WRONG_MAP_LINE := "that is not on this map"
const TOO_FAR_LINE := "too far to use"
const ALREADY_USED_LINE := "already used"
const ALREADY_OPEN_LINE := "already open"
const ALREADY_CLOSED_LINE := "already closed"
const ALREADY_LIT_LINE := "already lit"
const NO_INTERACTIVE_LINE := "no interactive here"
const SERVER_OWNS_LINE := "the server owns the world objects"

var config: Dictionary = {}
var entries: Array = []
var by_id: Dictionary = {}
## id -> bool for open_close/open/close (open) and light (lit).
var states: Dictionary = {}
var errors: Array = []


func setup(path := CONFIG_PATH, areas = null, maps: Dictionary = {}, items: Dictionary = {}) -> bool:
	config = {}
	entries = []
	by_id = {}
	states = {}
	errors = []
	if not FileAccess.file_exists(path):
		errors.append("no interactive data at " + path)
		return false
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		errors.append("no interactive data at " + path)
		return false
	var json := JSON.new()
	if json.parse(text) != OK:
		errors.append("interactive data at " + path + " is not valid JSON: " + json.get_error_message())
		return false
	var parsed: Variant = json.data
	if typeof(parsed) != TYPE_DICTIONARY:
		errors.append("interactive data at " + path + " is not a JSON object")
		return false
	config = parsed
	if not String(config.get("note", "")).begins_with("PLACEHOLDER"):
		errors.append("the interactive note is not a PLACEHOLDER line")
	var raw_entries: Variant = config.get("interactives", null)
	if typeof(raw_entries) != TYPE_ARRAY:
		errors.append("interactive data has no interactives array")
		return false
	var list: Array = raw_entries
	if list.is_empty():
		errors.append("interactive data has no interactive entries")
		return false
	var used_tiles: Dictionary = {}
	for raw_entry: Variant in list:
		_load_entry(raw_entry, areas, maps, items, used_tiles)
	if entries.is_empty() and errors.is_empty():
		errors.append("interactive data has no valid interactive entry")
	if not errors.is_empty():
		entries = []
		by_id = {}
		states = {}
		return false
	return true


func _is_whole(raw: Variant) -> bool:
	if typeof(raw) == TYPE_INT:
		return true
	if typeof(raw) == TYPE_FLOAT:
		var value := float(raw)
		return is_finite(value) and value == floorf(value)
	return false


func _load_entry(
	raw_entry: Variant, areas, maps: Dictionary, items: Dictionary, used_tiles: Dictionary
) -> void:
	if typeof(raw_entry) != TYPE_DICTIONARY:
		errors.append("an interactive entry is not an object")
		return
	var data: Dictionary = raw_entry
	var entry_id := String(data.get("id", "")).strip_edges()
	if entry_id.is_empty():
		errors.append("an interactive entry has no id")
		return
	if by_id.has(entry_id):
		errors.append("the interactive id is repeated: " + entry_id)
		return
	var kind := String(data.get("kind", "")).strip_edges()
	if not KINDS.has(kind):
		errors.append("interactive kind is unknown: " + entry_id + " " + kind)
	var map_id := String(data.get("map", "")).strip_edges()
	if map_id.is_empty() or not maps.has(map_id):
		errors.append("interactive map is unknown: " + entry_id + " " + map_id)
		return
	var map = maps[map_id]
	if not _is_whole(data.get("x", null)) or not _is_whole(data.get("y", null)):
		errors.append("interactive needs whole x and y tiles: " + entry_id)
		return
	var x := int(data.get("x", -1))
	var y := int(data.get("y", -1))
	var tile := Vector2i(x, y)
	if x < 0 or y < 0 or x >= int(map.width) or y >= int(map.height):
		errors.append("interactive tile is out of bounds: " + entry_id + " " + str(tile))
	elif map.tile_at(x, y) == "void" or not map.walkable(x, y):
		errors.append("interactive tile is blocked: " + entry_id + " " + str(tile))
	if areas != null and not areas.exit_at(map_id, tile).is_empty():
		errors.append("interactive tile is on an exit: " + entry_id + " " + str(tile))
	if areas != null:
		for raw_spawn: Variant in areas.area(map_id).get("creature_spawns", []):
			if typeof(raw_spawn) == TYPE_DICTIONARY:
				var spawn: Dictionary = raw_spawn
				if int(spawn.get("x", -1)) == x and int(spawn.get("y", -1)) == y:
					errors.append("interactive tile is on a creature spawn: " + entry_id + " " + str(tile))
	var tile_key := map_id + ":" + str(x) + "," + str(y)
	if used_tiles.has(tile_key):
		errors.append("two interactives share a tile: " + entry_id + " " + tile_key)
	used_tiles[tile_key] = true
	var label := String(data.get("label", ""))
	if not label.begins_with("PLACEHOLDER"):
		errors.append("interactive label is not a placeholder: " + entry_id)
	var description := String(data.get("description", ""))
	if not description.begins_with("PLACEHOLDER"):
		errors.append("interactive description is not a placeholder: " + entry_id)
	var raw_effect: Variant = data.get("effect", null)
	if typeof(raw_effect) != TYPE_DICTIONARY:
		errors.append("interactive has no effect object: " + entry_id)
		return
	var effect: Dictionary = raw_effect
	var effect_kind := String(effect.get("kind", "")).strip_edges()
	if not EFFECT_KINDS.has(effect_kind):
		errors.append("interactive effect kind is unknown: " + entry_id + " " + effect_kind)
		return
	var clean_effect: Dictionary = {"kind": effect_kind}
	match effect_kind:
		"read_text":
			pass
		"open_close", "open", "close":
			var mode := "toggle"
			if effect_kind == "open":
				mode = "open"
			elif effect_kind == "close":
				mode = "close"
			elif effect.has("mode"):
				if typeof(effect.get("mode", null)) != TYPE_STRING:
					errors.append("interactive open_close mode is not text: " + entry_id)
				else:
					mode = String(effect.get("mode", "")).strip_edges().to_lower()
			if not ["toggle", "open", "close"].has(mode):
				errors.append("interactive open_close mode is unknown: " + entry_id + " " + mode)
			clean_effect["mode"] = mode
			var starts_open := false
			if effect.has("starts_open"):
				if typeof(effect.get("starts_open", null)) != TYPE_BOOL:
					errors.append("interactive starts_open is not true or false: " + entry_id)
				else:
					starts_open = bool(effect.get("starts_open", false))
			clean_effect["starts_open"] = starts_open
		"take_once":
			var item_id := String(effect.get("item", "")).strip_edges()
			if item_id.is_empty() or not items.has(item_id):
				errors.append("interactive take_once item is unknown: " + entry_id + " " + item_id)
			if not _is_whole(effect.get("count", null)) or int(effect.get("count", 0)) <= 0:
				errors.append("interactive take_once needs a positive whole count: " + entry_id)
			clean_effect["item"] = item_id
			clean_effect["count"] = maxi(1, int(effect.get("count", 1)))
		"rest_bonus":
			if not _is_whole(effect.get("health", null)) or int(effect.get("health", 0)) <= 0:
				errors.append("interactive rest_bonus needs positive whole health: " + entry_id)
			clean_effect["health"] = maxi(1, int(effect.get("health", 1)))
		"light":
			if effect.has("radius"):
				if not _is_whole(effect.get("radius", null)) or int(effect.get("radius", 0)) <= 0:
					errors.append("interactive light radius must be a positive whole number: " + entry_id)
			var starts_lit := false
			if effect.has("starts_lit"):
				if typeof(effect.get("starts_lit", null)) != TYPE_BOOL:
					errors.append("interactive starts_lit is not true or false: " + entry_id)
				else:
					starts_lit = bool(effect.get("starts_lit", false))
			clean_effect["radius"] = maxi(1, int(effect.get("radius", 3)))
			clean_effect["starts_lit"] = starts_lit
	var entry := {
		"id": entry_id,
		"kind": kind,
		"map": map_id,
		"x": x,
		"y": y,
		"label": label,
		"description": description,
		"effect": clean_effect,
	}
	entries.append(entry)
	by_id[entry_id] = entry
	if effect_kind in ["open_close", "open", "close", "light"]:
		states[entry_id] = bool(clean_effect.get("starts_lit", clean_effect.get("starts_open", false)))


func entry_of(entry_id: String) -> Dictionary:
	if by_id.has(entry_id):
		return by_id[entry_id]
	return {}


func state_of(entry: Dictionary, taken: Dictionary) -> String:
	var entry_id := String(entry.get("id", ""))
	var effect: Dictionary = entry.get("effect", {})
	var effect_kind := String(effect.get("kind", ""))
	if effect_kind in ["open_close", "open", "close"]:
		return "open" if bool(states.get(entry_id, false)) else "closed"
	if effect_kind == "take_once":
		return "taken" if taken.has(entry_id) else "ready"
	if effect_kind == "light":
		return "lit" if bool(states.get(entry_id, false)) else "dark"
	return "ready"


func near_view(map_id: String, tile: Vector2i, taken: Dictionary) -> Array:
	var out: Array = []
	for raw_entry: Variant in entries:
		var entry: Dictionary = raw_entry
		if String(entry.get("map", "")) != map_id:
			continue
		var gap := absi(int(entry.get("x", 0)) - tile.x) + absi(int(entry.get("y", 0)) - tile.y)
		if gap > INTERACTIVE_DISTANCE:
			continue
		out.append(
			{
				"id": String(entry.get("id", "")),
				"kind": String(entry.get("kind", "")),
				"map": String(entry.get("map", "")),
				"x": int(entry.get("x", 0)),
				"y": int(entry.get("y", 0)),
				"label": String(entry.get("label", "")),
				"description": String(entry.get("description", "")),
				"state": state_of(entry, taken),
			}
		)
	return out


func is_open(entry_id: String) -> bool:
	return bool(states.get(entry_id, false))


func set_open(entry_id: String, value: bool) -> void:
	if by_id.has(entry_id):
		states[entry_id] = value


func is_lit(entry_id: String) -> bool:
	return bool(states.get(entry_id, false))


func set_lit(entry_id: String, value: bool) -> void:
	if by_id.has(entry_id):
		states[entry_id] = value


func snapshot() -> Dictionary:
	return {"states": states.duplicate(true)}


func load_snapshot(data: Dictionary) -> void:
	var raw: Variant = data.get("states", null)
	if typeof(raw) != TYPE_DICTIONARY:
		return
	var saved: Dictionary = raw
	for raw_id: Variant in saved:
		var entry_id := String(raw_id)
		if not by_id.has(entry_id) or typeof(saved[raw_id]) != TYPE_BOOL:
			continue
		var effect: Dictionary = (by_id[entry_id] as Dictionary).get("effect", {})
		var effect_kind := String(effect.get("kind", ""))
		if effect_kind in ["open_close", "open", "close", "light"]:
			states[entry_id] = bool(saved[raw_id])
