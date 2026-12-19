extends RefCounted
## Server-owned wild creatures. Every creature comes from one # creature: line
## in the wild map file and one kind in game/world/creatures.json. The server
## keeps them only in memory: a defeat hides the creature until its own
## respawn delay passes, and a server restart puts every creature back. No
## creature ever stands on the town map.

const CONFIG_PATH := "res://world/creatures.json"
const WILD_MAP := "wild"
const DEFAULT_RESPAWN_SECONDS := 45.0
const RING_KINDS := ["press", "hold", "give_ground"]

var config: Dictionary = {}
## Kept as the original wild map creature list for existing callers.
var creatures: Array = []
## Creatures in the other wild areas (wood, shore and any later area).
var extra_creatures: Array = []
## Default respawn delay from the top-level JSON field.
var respawn_seconds := DEFAULT_RESPAWN_SECONDS
## Every configured kind by id, with its own respawn delay.
var kinds: Dictionary = {}
var kind_order: Array = []
var elapsed := 0.0
var map_id := WILD_MAP
var errors: Array = []


## Old single-map entry point kept for callers that still pass one map.
func setup(source_map) -> bool:
	if source_map == null:
		return setup_areas([], {})
	var area_id := String(source_map.name)
	return setup_areas(
		[
			{
				"id": area_id,
				"safe": false,
				"creature_spawns": source_map.creature_spawns,
			}
		],
		{area_id: source_map}
	)


## Reads every creature kind and places one creature on each spawn tile of
## every wild area in the server area list. Safe areas never get creatures.
func setup_areas(area_list: Array, map_table: Dictionary) -> bool:
	config = {}
	creatures = []
	extra_creatures = []
	kinds = {}
	kind_order = []
	errors = []
	elapsed = 0.0
	respawn_seconds = DEFAULT_RESPAWN_SECONDS
	map_id = WILD_MAP
	var text := FileAccess.get_file_as_string(CONFIG_PATH)
	if text.is_empty():
		errors.append("no creature data at " + CONFIG_PATH)
		return false
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		errors.append("creature data at " + CONFIG_PATH + " is not a JSON object")
		return false
	config = parsed
	respawn_seconds = maxf(0.0, float(config.get("respawn_seconds", DEFAULT_RESPAWN_SECONDS)))
	var entries: Array = []
	var raw: Variant = config.get("creatures", null)
	if typeof(raw) == TYPE_ARRAY:
		entries = raw
	elif config.has("id"):
		entries = [config]
	if entries.is_empty():
		errors.append("creature data has no creature entry")
		return false
	for raw_kind: Variant in entries:
		if typeof(raw_kind) != TYPE_DICTIONARY:
			errors.append("a creature entry is not an object")
			continue
		var kind: Dictionary = raw_kind
		var kind_id := String(kind.get("id", "")).strip_edges()
		if kind_id.is_empty():
			errors.append("a creature entry has no id")
			continue
		if kinds.has(kind_id):
			errors.append("the creature id is repeated: " + kind_id)
			continue
		var display := String(kind.get("name", ""))
		if not display.begins_with("PLACEHOLDER:"):
			errors.append("the creature display name is not a placeholder: " + display)
		var description := String(kind.get("description", ""))
		if not description.begins_with("PLACEHOLDER:"):
			errors.append("the creature description is not a placeholder: " + kind_id)
		if String(kind.get("colour", "")).is_empty():
			errors.append("the creature entry has no palette colour: " + kind_id)
		if int(kind.get("health", 0)) <= 0:
			errors.append("the creature entry has no health: " + kind_id)
		var timing: Variant = kind.get("timing", {})
		var damage: Variant = kind.get("damage", {})
		if typeof(timing) != TYPE_DICTIONARY or typeof(damage) != TYPE_DICTIONARY:
			errors.append("the creature entry has no timing or damage numbers: " + kind_id)
			continue
		for key: String in ["windup", "active", "recovery"]:
			if int((timing as Dictionary).get(key, 0)) <= 0:
				errors.append("the creature entry has no " + key + " timing: " + kind_id)
		var damage_min := int((damage as Dictionary).get("min", 0))
		var damage_max := int((damage as Dictionary).get("max", 0))
		if damage_min <= 0 or damage_max < damage_min:
			errors.append("the creature entry has a bad damage range: " + kind_id)
		var intents: Variant = kind.get("intents", [])
		if typeof(intents) != TYPE_ARRAY or (intents as Array).is_empty():
			errors.append("the creature entry has no intents: " + kind_id)
			continue
		for raw_intent: Variant in intents:
			if typeof(raw_intent) != TYPE_DICTIONARY:
				errors.append("the creature entry has an intent that is not an object: " + kind_id)
				continue
			var intent: Dictionary = raw_intent
			var ring_kind := String(intent.get("kind", ""))
			if not RING_KINDS.has(ring_kind):
				errors.append("the creature intent has no ring kind: " + kind_id + " " + ring_kind)
			if String(intent.get("tell", "")).is_empty():
				errors.append("the creature intent has no clear tell: " + kind_id)
			if String(intent.get("vague_tell", "")).is_empty():
				errors.append("the creature intent has no vague tell: " + kind_id)
		var delay := maxf(0.0, float(kind.get("respawn_seconds", respawn_seconds)))
		if delay <= 0.0:
			errors.append("the creature entry has no respawn delay: " + kind_id)
		kinds[kind_id] = {"def": kind.duplicate(true), "respawn_seconds": delay}
		kind_order.append(kind_id)
	if kind_order.is_empty():
		errors.append("creature data has no valid creature entry")
		return false
	if area_list.is_empty():
		errors.append("no areas for creature spawns")
		return false
	for raw_area: Variant in area_list:
		if typeof(raw_area) != TYPE_DICTIONARY:
			errors.append("a creature area entry is not an object")
			continue
		var area: Dictionary = raw_area
		var area_id := String(area.get("id", "")).strip_edges()
		if area_id.is_empty():
			errors.append("a creature area entry has no id")
			continue
		if bool(area.get("safe", true)):
			continue
		var source_map = map_table.get(area_id, null)
		if source_map == null:
			errors.append("no wild map for creature spawns: " + area_id)
			continue
		var spawns: Array = area.get("creature_spawns", [])
		var seen_tiles: Dictionary = {}
		for raw_spawn: Variant in spawns:
			if typeof(raw_spawn) != TYPE_DICTIONARY:
				errors.append("a creature spawn entry is not an object on " + area_id)
				continue
			var spawn: Dictionary = raw_spawn
			var tile := Vector2i(int(spawn.get("x", 0)), int(spawn.get("y", 0)))
			var kind_id := String(spawn.get("kind", "")).strip_edges()
			if kind_id.is_empty():
				kind_id = String(kind_order[0])
			if not kinds.has(kind_id):
				errors.append(
					"unknown creature kind at " + area_id + " " + str(tile.x) + "," + str(tile.y) + ": " + kind_id
				)
				continue
			if seen_tiles.has(tile):
				errors.append(
					"two creature spawns share tile on " + area_id + ": " + str(tile.x) + "," + str(tile.y)
				)
				continue
			seen_tiles[tile] = true
			if not source_map.walkable(tile.x, tile.y):
				errors.append(
					"creature spawn at " + area_id + " " + str(tile.x) + "," + str(tile.y) + " is blocked"
				)
				continue
			if source_map.gate.x >= 0 and tile == source_map.gate:
				errors.append(
					"creature spawn at " + area_id + " " + str(tile.x) + "," + str(tile.y) + " is on the gate"
				)
				continue
			var entry: Dictionary = kinds[kind_id]
			var kind: Dictionary = entry.get("def", {})
			var creature_id := (
				kind_id + "@" + str(tile.x) + "," + str(tile.y)
				if area_id == WILD_MAP
				else kind_id + "@" + area_id + ":" + str(tile.x) + "," + str(tile.y)
			)
			var record := {
				"id": creature_id,
				"map": area_id,
					"kind": kind_id,
					"name": String(kind.get("name", "")),
					"colour": String(kind.get("colour", "")),
					"x": tile.x,
					"y": tile.y,
					"spawn_x": tile.x,
					"spawn_y": tile.y,
					"health": maxi(1, int(kind.get("health", 1))),
					"health_max": maxi(1, int(kind.get("health", 1))),
					"respawn_seconds": float(entry.get("respawn_seconds", respawn_seconds)),
					"alive": true,
					"engaged": false,
					"engaged_by": "",
				"respawn_at": -1.0,
				"kind_def": kind.duplicate(true),
			}
			if area_id == WILD_MAP:
				creatures.append(record)
			else:
				extra_creatures.append(record)
	return errors.is_empty()


func _all_creatures() -> Array:
	var out: Array = []
	out.append_array(creatures)
	out.append_array(extra_creatures)
	return out


## Replaces the creatures added by active world events. Ids start with
## event:, so fixed map spawns and their respawn state stay untouched. An
## event creature never respawns inside its occurrence, and a defeated event
## creature key is restored by the server store after a restart.
func set_event_creatures(event_entries: Array, dead_keys: Dictionary = {}) -> void:
	var kept: Array = []
	for creature: Dictionary in creatures:
		if not String(creature.get("id", "")).begins_with("event:"):
			kept.append(creature)
	creatures = kept
	for raw_entry: Variant in event_entries:
		if typeof(raw_entry) != TYPE_DICTIONARY:
			continue
		var event_entry: Dictionary = raw_entry
		var kind_id := String(event_entry.get("creature_kind", ""))
		if not kinds.has(kind_id):
			continue
		var entry: Dictionary = kinds[kind_id]
		var kind: Dictionary = entry.get("def", {})
		var x := int(event_entry.get("x", 0))
		var y := int(event_entry.get("y", 0))
		var occurrence := String(event_entry.get("occurrence", ""))
		var cid := "event:" + String(event_entry.get("event", kind_id)) + "@" + str(x) + "," + str(y)
		var dead := dead_keys.has(occurrence + "|" + cid)
		creatures.append(
			{
				"id": cid,
				"map": WILD_MAP,
				"kind": kind_id,
				"name": String(kind.get("name", "")),
				"colour": String(kind.get("colour", "")),
				"x": x,
				"y": y,
				"spawn_x": x,
				"spawn_y": y,
				"health": 0 if dead else maxi(1, int(kind.get("health", 1))),
				"health_max": maxi(1, int(kind.get("health", 1))),
				"respawn_seconds": float(entry.get("respawn_seconds", respawn_seconds)),
				"alive": not dead,
				"engaged": false,
				"engaged_by": "",
				"respawn_at": -1.0,
				"no_respawn": true,
				"occurrence": occurrence,
				"kind_def": kind.duplicate(true),
			}
		)


## True when a plain command target names a generic creature or one loaded kind.
func matches_target(target: String) -> bool:
	var lower := target.to_lower()
	for kind_id: String in kind_order:
		if lower == kind_id.to_lower():
			return true
		var kind: Dictionary = kinds.get(kind_id, {}).get("def", {})
		if lower == String(kind.get("name", "")).to_lower():
			return true
	return false


func kind_ids() -> Array:
	return kind_order.duplicate()


## Plain kind entries in data order: id and display name only.
func plain_kinds() -> Array:
	var out: Array = []
	for kind_id: String in kind_order:
		var entry: Dictionary = kinds.get(kind_id, {})
		var def: Dictionary = entry.get("def", {})
		out.append({"id": kind_id, "name": String(def.get("name", kind_id))})
	return out


func respawn_for_kind(kind_id: String) -> float:
	if not kinds.has(kind_id):
		return respawn_seconds
	return float(kinds[kind_id].get("respawn_seconds", respawn_seconds))


## Moves the respawn clock. Returns true when a defeated creature came back.
func advance(delta: float) -> bool:
	elapsed += maxf(0.0, delta)
	var changed := false
	for creature: Dictionary in _all_creatures():
		if bool(creature.get("alive", true)):
			continue
		if bool(creature.get("no_respawn", false)):
			continue
		var when := float(creature.get("respawn_at", -1.0))
		if when >= 0.0 and elapsed >= when:
			creature["alive"] = true
			creature["health"] = int(creature.get("health_max", 1))
			creature["engaged"] = false
			creature["engaged_by"] = ""
			creature["respawn_at"] = -1.0
			changed = true
	return changed


## Plain list for the view: only creatures alive on the requested map.
func view_list(wanted_map := "") -> Array:
	var out: Array = []
	for creature: Dictionary in _all_creatures():
		if not bool(creature.get("alive", true)):
			continue
		var creature_map := String(creature.get("map", map_id))
		if not wanted_map.is_empty() and creature_map != wanted_map:
			continue
		if wanted_map.is_empty() and creature_map != WILD_MAP:
			continue
		var kind: Dictionary = creature.get("kind_def", {})
		var timing: Dictionary = kind.get("timing", {})
		var damage: Dictionary = kind.get("damage", {})
		out.append(
			{
				"id": String(creature.get("id", "")),
				"kind": String(creature.get("kind", "")),
				"name": String(creature.get("name", "")),
				"colour": String(creature.get("colour", "")),
				"x": int(creature.get("x", 0)),
				"y": int(creature.get("y", 0)),
				"health": int(creature.get("health", 0)),
				"health_max": int(creature.get("health_max", 0)),
				"windup": int(timing.get("windup", 0)),
				"active": int(timing.get("active", 0)),
				"recovery": int(timing.get("recovery", 0)),
				"damage_min": int(damage.get("min", 1)),
				"damage_max": int(damage.get("max", 1)),
			}
		)
	return out


## The living creature on this map tile or one adjacent tile, or {}.
func at_or_adjacent(wanted_map: String, x: int, y: int) -> Dictionary:
	for creature: Dictionary in _all_creatures():
		if not bool(creature.get("alive", true)):
			continue
		if String(creature.get("map", map_id)) != wanted_map:
			continue
		var gap := absi(int(creature.get("x", 0)) - x) + absi(int(creature.get("y", 0)) - y)
		if gap <= 1:
			return creature
	return {}


func by_id(id: String) -> Dictionary:
	for creature: Dictionary in _all_creatures():
		if String(creature.get("id", "")) == id:
			return creature
	return {}


## Marks one creature as being fought so two players cannot fight it at once.
func engage(id: String, owner: String) -> void:
	var creature := by_id(id)
	if creature.is_empty():
		return
	creature["engaged"] = true
	creature["engaged_by"] = owner


func release(id: String) -> void:
	var creature := by_id(id)
	if creature.is_empty():
		return
	if String(creature.get("engaged_by", "")) == "":
		return
	creature["engaged"] = false
	creature["engaged_by"] = ""


## Removes a defeated creature from the map and starts its own respawn delay.
func mark_defeated(id: String) -> Dictionary:
	var creature := by_id(id)
	if creature.is_empty():
		return {}
	creature["alive"] = false
	creature["health"] = 0
	creature["engaged"] = false
	creature["engaged_by"] = ""
	var delay := maxf(0.0, float(creature.get("respawn_seconds", respawn_seconds)))
	creature["respawn_at"] = elapsed + delay
	return creature
