extends RefCounted
## Server-owned wild creatures. Every creature comes from one # creature: x y
## line in the map file and one kind in game/world/creatures.json. The server
## keeps them only in memory: a defeat hides the creature until its respawn
## delay passes, and a server restart puts every creature back. No creature
## ever stands on the town map.

const CONFIG_PATH := "res://world/creatures.json"
const WILD_MAP := "wild"
const DEFAULT_RESPAWN_SECONDS := 45.0

var config: Dictionary = {}
var creatures: Array = []
var respawn_seconds := DEFAULT_RESPAWN_SECONDS
var elapsed := 0.0
var map_id := WILD_MAP
var errors: Array = []


## Reads the one creature kind and places one creature on each map spawn tile.
func setup(source_map) -> bool:
	config = {}
	creatures = []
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
	var kinds: Array = []
	var raw: Variant = config.get("creatures", null)
	if typeof(raw) == TYPE_ARRAY:
		kinds = raw
	elif config.has("id"):
		kinds = [config]
	if kinds.is_empty() or typeof(kinds[0]) != TYPE_DICTIONARY:
		errors.append("creature data has no creature entry")
		return false
	var kind: Dictionary = kinds[0]
	var kind_id := String(kind.get("id", "")).strip_edges()
	if kind_id.is_empty():
		errors.append("the creature entry has no id")
		return false
	var display := String(kind.get("name", ""))
	if not display.begins_with("PLACEHOLDER:"):
		errors.append("the creature display name is not a placeholder: " + display)
	if String(kind.get("colour", "")).is_empty():
		errors.append("the creature entry has no palette colour")
	var timing: Variant = kind.get("timing", {})
	var damage: Variant = kind.get("damage", {})
	if typeof(timing) != TYPE_DICTIONARY or typeof(damage) != TYPE_DICTIONARY:
		errors.append("the creature entry has no timing or damage numbers")
		return false
	var intents: Variant = kind.get("intents", [])
	if typeof(intents) != TYPE_ARRAY or (intents as Array).is_empty():
		errors.append("the creature entry has no intents")
		return false
	if source_map == null:
		errors.append("no wild map for creature spawns")
		return false
	map_id = String(source_map.name)
	if map_id.is_empty():
		map_id = WILD_MAP
	var spawns: Array = source_map.creature_spawns if source_map.get("creature_spawns") != null else []
	for raw_spawn: Variant in spawns:
		var tile: Vector2i = raw_spawn
		if not source_map.walkable(tile.x, tile.y):
			errors.append("creature spawn at " + str(tile.x) + "," + str(tile.y) + " is blocked")
			continue
		if source_map.gate.x >= 0 and tile == source_map.gate:
			errors.append("creature spawn at " + str(tile.x) + "," + str(tile.y) + " is on the gate")
			continue
		creatures.append(
			{
				"id": kind_id + "@" + str(tile.x) + "," + str(tile.y),
				"kind": kind_id,
				"name": display,
				"colour": String(kind.get("colour", "cipher")),
				"x": tile.x,
				"y": tile.y,
				"spawn_x": tile.x,
				"spawn_y": tile.y,
				"health": maxi(1, int(kind.get("health", 6))),
				"health_max": maxi(1, int(kind.get("health", 6))),
				"alive": true,
				"engaged": false,
				"engaged_by": "",
				"respawn_at": -1.0,
				"kind_def": kind.duplicate(true),
			}
		)
	return errors.is_empty()


## Moves the respawn clock. Returns true when a defeated creature came back.
func advance(delta: float) -> bool:
	elapsed += maxf(0.0, delta)
	var changed := false
	for creature: Dictionary in creatures:
		if bool(creature.get("alive", true)):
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
	if not wanted_map.is_empty() and wanted_map != map_id:
		return out
	if wanted_map.is_empty() and map_id != WILD_MAP:
		return out
	for creature: Dictionary in creatures:
		if not bool(creature.get("alive", true)):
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
	if wanted_map != map_id:
		return {}
	for creature: Dictionary in creatures:
		if not bool(creature.get("alive", true)):
			continue
		var gap := absi(int(creature.get("x", 0)) - x) + absi(int(creature.get("y", 0)) - y)
		if gap <= 1:
			return creature
	return {}


func by_id(id: String) -> Dictionary:
	for creature: Dictionary in creatures:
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


## Removes a defeated creature from the map and starts its respawn delay.
func mark_defeated(id: String) -> Dictionary:
	var creature := by_id(id)
	if creature.is_empty():
		return {}
	creature["alive"] = false
	creature["health"] = 0
	creature["engaged"] = false
	creature["engaged_by"] = ""
	creature["respawn_at"] = elapsed + respawn_seconds
	return creature
