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
const MAX_FILE_BYTES := 262144
const MAX_ENTRIES := 512
const MAX_ID_LENGTH := 80
const MAX_LABEL_LENGTH := 200
const MAX_DESCRIPTION_LENGTH := 1000
const MAX_TAKE_COUNT := 999
const MAX_REST_HEALTH := 1000
const MAX_LIGHT_RADIUS := 64
## Same reach rule as the shop: the sum of the x and y tile gaps, at most 4.
const INTERACTIVE_DISTANCE := 4
const KINDS := ["sign", "door", "chest", "well", "campfire", "lever", "gate", "landmark"]
const EFFECT_KINDS := ["read_text", "open_close", "open", "close", "take_once", "rest_bonus", "light", "discover"]
const KIND_EFFECTS := {
	"sign": ["read_text"],
	"door": ["open_close", "open", "close"],
	"gate": ["open_close", "open", "close"],
	"lever": ["open_close", "open", "close"],
	"chest": ["take_once"],
	"well": ["rest_bonus"],
	"campfire": ["rest_bonus", "light"],
	"landmark": ["discover"],
}
const TOP_KEYS := ["note", "interactives"]
const ENTRY_KEYS := ["id", "kind", "map", "x", "y", "label", "description", "effect"]
const EFFECT_KEYS := {
	"read_text": ["kind"],
	"open_close": ["kind", "mode", "starts_open"],
	"open": ["kind", "mode", "starts_open"],
	"close": ["kind", "mode", "starts_open"],
	"take_once": ["kind", "item", "count"],
	"rest_bonus": ["kind", "health"],
	"light": ["kind", "radius", "starts_lit"],
	"discover": ["kind", "discovery"],
}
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
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		errors.append("cannot read interactive data at " + path)
		return false
	if file.get_length() > MAX_FILE_BYTES:
		file.close()
		errors.append("interactive data at " + path + " is too large")
		return false
	var text := file.get_as_text()
	file.close()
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
	_check_keys(config, TOP_KEYS, "interactive")
	var raw_note: Variant = config.get("note", null)
	if typeof(raw_note) != TYPE_STRING or String(raw_note).length() > 4000 or not String(raw_note).begins_with("PLACEHOLDER"):
		errors.append("the interactive note is not a PLACEHOLDER line")
	var raw_entries: Variant = config.get("interactives", null)
	if typeof(raw_entries) != TYPE_ARRAY:
		errors.append("interactive data has no interactives array")
		return false
	var list: Array = raw_entries
	if list.is_empty():
		errors.append("interactive data has no interactive entries")
		return false
	if list.size() > MAX_ENTRIES:
		errors.append("interactive data has too many interactive entries: " + str(list.size()))
	var used_tiles: Dictionary = {}
	for raw_index in list.size():
		_load_entry(list[raw_index], areas, maps, items, used_tiles, raw_index)
	if entries.is_empty() and errors.is_empty():
		errors.append("interactive data has no valid interactive entry")
	if not errors.is_empty():
		entries = []
		by_id = {}
		states = {}
		return false
	return true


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


func _is_whole_in_range(raw: Variant, low: int, high: int) -> bool:
	if typeof(raw) == TYPE_INT:
		return int(raw) >= low and int(raw) <= high
	if typeof(raw) == TYPE_FLOAT:
		var value := float(raw)
		return is_finite(value) and value == floorf(value) and value >= float(low) and value <= float(high)
	return false


func _is_whole(raw: Variant) -> bool:
	return _is_whole_in_range(raw, -1023, 1023)


func _load_entry(
	raw_entry: Variant,
	areas,
	maps: Dictionary,
	items: Dictionary,
	used_tiles: Dictionary,
	index: int = 0
) -> void:
	if typeof(raw_entry) != TYPE_DICTIONARY:
		errors.append("interactive entry #" + str(index) + " is not an object")
		return
	var data: Dictionary = raw_entry
	var raw_id: Variant = data.get("id", null)
	if typeof(raw_id) != TYPE_STRING:
		errors.append("interactive entry #" + str(index) + " has no id")
		return
	var entry_id := String(raw_id).strip_edges()
	if entry_id.is_empty() or not _plain_text(entry_id, MAX_ID_LENGTH):
		errors.append("interactive entry #" + str(index) + " has a bad id")
		return
	if by_id.has(entry_id):
		errors.append("the interactive id is repeated: " + entry_id)
		return
	_check_keys(data, ENTRY_KEYS, "interactive " + entry_id)
	var raw_kind: Variant = data.get("kind", null)
	var kind := String(raw_kind).strip_edges() if typeof(raw_kind) == TYPE_STRING else ""
	if not KINDS.has(kind):
		errors.append("interactive kind is unknown: " + entry_id + " " + kind)
	var raw_map: Variant = data.get("map", null)
	var map_id := String(raw_map).strip_edges() if typeof(raw_map) == TYPE_STRING else ""
	if map_id.is_empty() or not _plain_text(map_id, 64) or not maps.has(map_id):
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
	var raw_label: Variant = data.get("label", null)
	var label := String(raw_label) if typeof(raw_label) == TYPE_STRING else ""
	if typeof(raw_label) != TYPE_STRING or not _plain_text(label, MAX_LABEL_LENGTH) or not label.begins_with("PLACEHOLDER"):
		errors.append("interactive label is not a placeholder: " + entry_id)
	var raw_description: Variant = data.get("description", null)
	var description := String(raw_description) if typeof(raw_description) == TYPE_STRING else ""
	if typeof(raw_description) != TYPE_STRING or not _plain_text(description, MAX_DESCRIPTION_LENGTH) or not description.begins_with("PLACEHOLDER"):
		errors.append("interactive description is not a placeholder: " + entry_id)
	var raw_effect: Variant = data.get("effect", null)
	if typeof(raw_effect) != TYPE_DICTIONARY:
		errors.append("interactive has no effect object: " + entry_id)
		return
	var effect: Dictionary = raw_effect
	var raw_effect_kind: Variant = effect.get("kind", null)
	var effect_kind := String(raw_effect_kind).strip_edges() if typeof(raw_effect_kind) == TYPE_STRING else ""
	if not EFFECT_KINDS.has(effect_kind):
		errors.append("interactive effect kind is unknown: " + entry_id + " " + effect_kind)
		return
	_check_keys(effect, EFFECT_KEYS[effect_kind], "interactive effect " + entry_id)
	if KIND_EFFECTS.has(kind) and not (KIND_EFFECTS[kind] as Array).has(effect_kind):
		errors.append("interactive kind " + kind + " cannot use effect " + effect_kind + ": " + entry_id)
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
			var raw_item: Variant = effect.get("item", null)
			var item_id := String(raw_item).strip_edges() if typeof(raw_item) == TYPE_STRING else ""
			if item_id.is_empty() or not _plain_text(item_id, 80) or not items.has(item_id):
				errors.append("interactive take_once item is unknown: " + entry_id + " " + item_id)
			if not _is_whole_in_range(effect.get("count", null), 1, MAX_TAKE_COUNT):
				errors.append("interactive take_once needs a positive whole count up to " + str(MAX_TAKE_COUNT) + ": " + entry_id)
			clean_effect["item"] = item_id
			clean_effect["count"] = maxi(1, mini(MAX_TAKE_COUNT, int(effect.get("count", 1))))
		"rest_bonus":
			if not _is_whole_in_range(effect.get("health", null), 1, MAX_REST_HEALTH):
				errors.append("interactive rest_bonus needs positive whole health up to " + str(MAX_REST_HEALTH) + ": " + entry_id)
			clean_effect["health"] = maxi(1, mini(MAX_REST_HEALTH, int(effect.get("health", 1))))
		"light":
			if effect.has("radius"):
				if not _is_whole_in_range(effect.get("radius", null), 1, MAX_LIGHT_RADIUS):
					errors.append("interactive light radius must be a positive whole number up to " + str(MAX_LIGHT_RADIUS) + ": " + entry_id)
			var starts_lit := false
			if effect.has("starts_lit"):
				if typeof(effect.get("starts_lit", null)) != TYPE_BOOL:
					errors.append("interactive starts_lit is not true or false: " + entry_id)
				else:
					starts_lit = bool(effect.get("starts_lit", false))
			clean_effect["radius"] = maxi(1, mini(MAX_LIGHT_RADIUS, int(effect.get("radius", 3))))
			clean_effect["starts_lit"] = starts_lit
		"discover":
			var raw_discovery: Variant = effect.get("discovery", null)
			var discovery_id := String(raw_discovery).strip_edges() if typeof(raw_discovery) == TYPE_STRING else ""
			if discovery_id.is_empty() or not _plain_text(discovery_id, 80):
				errors.append("interactive discover needs a discovery id: " + entry_id)
			clean_effect["discovery"] = discovery_id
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
	for raw_entry: Variant in entries:
		var entry: Dictionary = raw_entry
		var entry_id := String(entry.get("id", ""))
		if not saved.has(entry_id) or typeof(saved[entry_id]) != TYPE_BOOL:
			continue
		var effect: Dictionary = entry.get("effect", {})
		var effect_kind := String(effect.get("kind", ""))
		if effect_kind in ["open_close", "open", "close", "light"]:
			states[entry_id] = bool(saved[entry_id])
