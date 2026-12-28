extends RefCounted
## Server-owned wild creatures. Every creature comes from one # creature: line
## in the wild map file and one kind in game/world/creatures.json. The server
## keeps them only in memory: a defeat hides the creature until its own
## respawn delay passes, and a server restart puts every creature back. No
## creature ever stands on the town map.

const CONFIG_PATH := "res://world/creatures.json"
const PETS_PATH := "res://world/pets.json"
const WILD_MAP := "wild"
const DEFAULT_RESPAWN_SECONDS := 45.0
const DEFAULT_ENCOUNTER_INTERVAL := 900.0
const RING_KINDS := ["press", "hold", "give_ground"]
const TIER_ORDER := ["normal", "monster", "cryptid", "fabled", "ancient", "hybrid"]
const HABITAT_NAMES := ["wild", "wood", "shore", "town edge"]
const HABITAT_ALIASES := {"town edge": "wild"}
const STATE_FIELD := "creature_encounters"
const REACTION_BANDS := ["low", "middle", "high"]
const Awareness := preload("res://fight/awareness.gd")
const Progress := preload("res://progress/skills.gd")
const RpgSkills := preload("res://rpg/skills.gd")
const Tiers := preload("res://rpg/skill_tiers.gd")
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
## Six-tier intelligence ladder and the ladder creature entries.
var intelligence_ladder: Array = []
var ladder_by_id: Dictionary = {}
var ladder_creatures: Dictionary = {}
var ladder_order: Array = []
var encounter_interval := DEFAULT_ENCOUNTER_INTERVAL
var awareness_bands: Dictionary = {}
var encounter_progress_skill := "guarding"
var encounter_lines: Dictionary = {}
var action_lines: Dictionary = {}
var rng := RandomNumberGenerator.new()
var seeded := false
var _encounter_clocks: Dictionary = {}

## Old single-map entry point kept for callers that still pass one map.
func setup(source_map) -> bool:
	if source_map == null:
		return setup_areas([], {})
	var area_id := String(source_map.name)
	var map_table: Dictionary = {area_id: source_map}
	for habitat: String in ["wild", "wood", "shore"]:
		if not map_table.has(habitat):
			map_table[habitat] = source_map
	return setup_areas(
		[
			{
				"id": area_id,
				"safe": false,
				"creature_spawns": source_map.creature_spawns,
			}
		],
		map_table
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
	intelligence_ladder = []
	ladder_by_id = {}
	ladder_creatures = {}
	ladder_order = []
	encounter_interval = DEFAULT_ENCOUNTER_INTERVAL
	awareness_bands = {}
	encounter_progress_skill = "guarding"
	encounter_lines = {}
	action_lines = {}
	rng = RandomNumberGenerator.new()
	seeded = false
	_encounter_clocks = {}
	var text := FileAccess.get_file_as_string(CONFIG_PATH)
	if text.is_empty():
		errors.append("no creature data at " + CONFIG_PATH)
		return false
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		errors.append("creature data at " + CONFIG_PATH + " is not a JSON object")
		return false
	config = parsed
	var pets_doc: Dictionary = {}
	var pets_text := FileAccess.get_file_as_string(PETS_PATH)
	if not pets_text.is_empty():
		var pets_parsed: Variant = JSON.parse_string(pets_text)
		if typeof(pets_parsed) == TYPE_DICTIONARY:
			pets_doc = pets_parsed
	var ladder_errors: Array = validate_config(config, map_table, pets_doc)
	errors.append_array(ladder_errors)
	respawn_seconds = maxf(0.0, float(config.get("respawn_seconds", DEFAULT_RESPAWN_SECONDS)))
	encounter_interval = maxf(1.0, float(config.get("encounter_interval_seconds", DEFAULT_ENCOUNTER_INTERVAL)))
	var raw_bands: Variant = config.get("awareness_bands", {})
	if typeof(raw_bands) == TYPE_DICTIONARY:
		awareness_bands = raw_bands
	encounter_progress_skill = String(config.get("progress_skill", "guarding"))
	var raw_lines: Variant = config.get("lines", {})
	if typeof(raw_lines) == TYPE_DICTIONARY:
		encounter_lines = raw_lines
	var raw_actions: Variant = config.get("action_lines", {})
	if typeof(raw_actions) == TYPE_DICTIONARY:
		action_lines = raw_actions
	_load_ladder()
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

# --- Six-tier intelligence ladder and awareness encounters -----------------

static func display_name(raw: String) -> String:
	var text := raw.strip_edges()
	if text.begins_with("PLACEHOLDER:"):
		text = text.substr("PLACEHOLDER:".length()).strip_edges()
	return text


static func _has_placeholder_text(value: Variant) -> bool:
	if typeof(value) != TYPE_STRING:
		return false
	var text := String(value).strip_edges()
	return text.begins_with("PLACEHOLDER:") and text.length() > "PLACEHOLDER:".length()


static func _pets_intelligence(pets: Dictionary) -> Array:
	var raw: Variant = pets.get("intelligence", [])
	if typeof(raw) == TYPE_ARRAY:
		return raw
	return []


## Checks every rule the creature ladder and the per-creature fields must keep.
## An empty list means the document can be loaded. Used by world load and by the
## blocking creature ladder check with both real and deliberately broken data.
static func validate_config(doc: Dictionary, maps: Dictionary, pets: Dictionary = {}) -> Array:
	var out: Array = []
	if doc.is_empty():
		out.append("creature data is empty")
		return out
	var note := String(doc.get("note", ""))
	if not note.begins_with("PLACEHOLDER:"):
		out.append("creature note is not placeholder data")
	if not note.contains("Jermont"):
		out.append("creature note does not name Jermont as the tuner")
	if float(doc.get("respawn_seconds", 0.0)) <= 0.0:
		out.append("creature data has no positive respawn delay")
	if float(doc.get("encounter_interval_seconds", 0.0)) <= 0.0:
		out.append("creature data has no positive encounter interval")
	var raw_bands: Variant = doc.get("awareness_bands", null)
	if typeof(raw_bands) != TYPE_DICTIONARY:
		out.append("creature data has no awareness_bands object")
	else:
		var bands: Dictionary = raw_bands
		var middle_at := int(bands.get("middle_at", 0))
		var high_at := int(bands.get("high_at", 0))
		if middle_at <= 0 or high_at <= middle_at:
			out.append("awareness_bands needs positive low/middle/high thresholds in order")
	if String(doc.get("progress_skill", "")).is_empty():
		out.append("creature data has no progress_skill")
	var action_table: Dictionary = {}
	var raw_actions_doc: Variant = doc.get("action_lines", null)
	if typeof(raw_actions_doc) != TYPE_DICTIONARY:
		out.append("creature data has no action_lines object")
	else:
		action_table = raw_actions_doc
		for raw_action_key: Variant in action_table:
			if not _has_placeholder_text(action_table[raw_action_key]):
				out.append("a tier action line is not a placeholder: " + String(raw_action_key))
	var raw_ladder: Variant = doc.get("intelligence_ladder", null)
	var ladder_rows: Array = []
	if typeof(raw_ladder) != TYPE_ARRAY or (raw_ladder as Array).size() != 6:
		out.append("intelligence_ladder does not hold the six tiers in order")
	else:
		ladder_rows = raw_ladder as Array
	var pets_ranks := _pets_intelligence(pets)
	for index in TIER_ORDER.size():
		if index >= ladder_rows.size():
			break
		var raw_row: Variant = ladder_rows[index]
		if typeof(raw_row) != TYPE_DICTIONARY:
			out.append("an intelligence ladder tier is not an object at rank " + str(index + 1))
			continue
		var row: Dictionary = raw_row
		var tier_id := String(row.get("id", ""))
		if tier_id != String(TIER_ORDER[index]):
			out.append("intelligence ladder tier is outside the six or out of order: " + tier_id)
		if int(row.get("rank", 0)) != index + 1:
			out.append("intelligence ladder rank is wrong for " + tier_id)
		if not _has_placeholder_text(row.get("name", "")):
			out.append("intelligence ladder tier has no placeholder name: " + tier_id)
		if not _has_placeholder_text(row.get("behaviour", "")):
			out.append("intelligence ladder tier has no placeholder behaviour: " + tier_id)
		for key: String in [
			"rarity", "appearance_chance", "notice_penalty", "fight_strength",
			"progress_multiplier", "encounter_cooldown_seconds", "once_per_character",
			"awareness_range", "flee_or_fight", "group_behaviour", "group_size",
			"tame_difficulty", "tame_approach", "tier_actions",
		]:
			if not row.has(key):
				out.append("intelligence ladder tier is missing field " + key + ": " + tier_id)
		var chance := float(row.get("appearance_chance", -1.0))
		if chance <= 0.0 or chance > 100.0:
			out.append("intelligence ladder tier has a bad appearance chance: " + tier_id)
		if int(row.get("notice_penalty", -1)) < 0:
			out.append("intelligence ladder tier has a bad notice penalty: " + tier_id)
		if int(row.get("fight_strength", 0)) <= 0:
			out.append("intelligence ladder tier has no fight strength: " + tier_id)
		if int(row.get("progress_multiplier", 0)) <= 0:
			out.append("intelligence ladder tier has no progress multiplier: " + tier_id)
		if float(row.get("encounter_cooldown_seconds", -1.0)) < 0.0:
			out.append("intelligence ladder tier has a bad encounter cooldown: " + tier_id)
		if typeof(row.get("once_per_character", null)) != TYPE_BOOL:
			out.append("intelligence ladder tier has no once_per_character flag: " + tier_id)
		var raw_range: Variant = row.get("awareness_range", null)
		if typeof(raw_range) != TYPE_DICTIONARY:
			out.append("intelligence ladder tier has no awareness_range: " + tier_id)
		else:
			var range_row: Dictionary = raw_range
			if int(range_row.get("middle_at", 0)) <= 0 or int(range_row.get("high_at", 0)) <= int(range_row.get("middle_at", 0)):
				out.append("intelligence ladder tier awareness_range is out of order: " + tier_id)
		var raw_ff: Variant = row.get("flee_or_fight", null)
		if typeof(raw_ff) != TYPE_DICTIONARY:
			out.append("intelligence ladder tier has no flee_or_fight choice: " + tier_id)
		else:
			var ff_row: Dictionary = raw_ff
			for band: String in REACTION_BANDS:
				if not ["flee", "fight", "ignore"].has(String(ff_row.get(band, ""))):
					out.append("intelligence ladder tier flee_or_fight is bad for " + band + ": " + tier_id)
		if not _has_placeholder_text(row.get("group_behaviour", "")):
			out.append("intelligence ladder tier has no placeholder group_behaviour: " + tier_id)
		if int(row.get("group_size", 0)) <= 0:
			out.append("intelligence ladder tier has no positive group_size: " + tier_id)
		if int(row.get("tame_difficulty", 0)) <= 0:
			out.append("intelligence ladder tier has no tame_difficulty: " + tier_id)
		if String(row.get("tame_approach", "")).is_empty():
			out.append("intelligence ladder tier has no tame_approach: " + tier_id)
		var raw_actions: Variant = row.get("tier_actions", null)
		if typeof(raw_actions) != TYPE_DICTIONARY:
			out.append("intelligence ladder tier has no tier_actions: " + tier_id)
		else:
			var action_row: Dictionary = raw_actions
			for band2: String in REACTION_BANDS:
				var action_id := String(action_row.get(band2, ""))
				if action_id.is_empty():
					out.append("intelligence ladder tier has no " + band2 + " action: " + tier_id)
				elif not action_table.has(action_id) or not _has_placeholder_text(action_table.get(action_id, "")):
					out.append("intelligence ladder tier action has no placeholder line: " + tier_id + " " + action_id)
		if index < pets_ranks.size() and typeof(pets_ranks[index]) == TYPE_DICTIONARY:
			var pet_row: Dictionary = pets_ranks[index]
			if String(pet_row.get("id", "")) != tier_id:
				out.append("intelligence ladder tier does not match the pet rank id: " + tier_id)
			if String(pet_row.get("name", "")) != String(row.get("name", "")):
				out.append("intelligence ladder tier name does not match the pet rank name: " + tier_id)
			if int(pet_row.get("tame_difficulty", 0)) != int(row.get("tame_difficulty", 0)):
				out.append("intelligence ladder tier tame difficulty does not match the pet rank: " + tier_id)
			if String(pet_row.get("tame_approach", "")) != String(row.get("tame_approach", "")):
				out.append("intelligence ladder tier tame approach does not match the pet rank: " + tier_id)
	if ladder_rows.size() == 6:
		for index in range(1, 6):
			var prev: Dictionary = ladder_rows[index - 1]
			var row2: Dictionary = ladder_rows[index]
			var id2 := String(row2.get("id", ""))
			if float(row2.get("appearance_chance", 0.0)) > float(prev.get("appearance_chance", 0.0)):
				out.append("higher tier appears more often than a lower tier: " + id2)
			if int(row2.get("notice_penalty", 0)) < int(prev.get("notice_penalty", 0)):
				out.append("higher tier is not harder to notice: " + id2)
			if int(row2.get("fight_strength", 0)) <= int(prev.get("fight_strength", 0)):
				out.append("higher tier is not harder to fight: " + id2)
			if int(row2.get("progress_multiplier", 0)) <= int(prev.get("progress_multiplier", 0)):
				out.append("higher tier is not worth more progress: " + id2)
			if int(row2.get("tame_difficulty", 0)) <= int(prev.get("tame_difficulty", 0)):
				out.append("higher tier is not harder to tame: " + id2)
			if String(row2.get("tame_approach", "")) == String(prev.get("tame_approach", "")):
				out.append("higher tier reuses the low tier taming strategy: " + id2)
			var acts2: Variant = row2.get("tier_actions", {})
			var prev_acts: Variant = prev.get("tier_actions", {})
			if typeof(acts2) == TYPE_DICTIONARY and typeof(prev_acts) == TYPE_DICTIONARY:
				for band3: String in REACTION_BANDS:
					if String((acts2 as Dictionary).get(band3, "")) == String((prev_acts as Dictionary).get(band3, "")):
						out.append("higher tier makes the same " + band3 + " choice as the tier below: " + id2)
		var common_chance := float((ladder_rows[0] as Dictionary).get("appearance_chance", 0.0))
		for index in range(2, 6):
			var rare_row: Dictionary = ladder_rows[index]
			var rare_id := String(rare_row.get("id", ""))
			var rare_chance := float(rare_row.get("appearance_chance", 0.0))
			if rare_chance * 4.0 > common_chance:
				out.append("rare tier appears at a common rate: " + rare_id)
		var ancient: Dictionary = ladder_rows[4]
		if float(ancient.get("appearance_chance", 100.0)) > 2.0:
			out.append("ancient beast appearance chance is too high")
		if not bool(ancient.get("once_per_character", false)):
			out.append("ancient beast is not limited to one meeting per character")
	var all_creatures: Array = []
	var raw_creatures: Variant = doc.get("creatures", null)
	if typeof(raw_creatures) != TYPE_ARRAY or (raw_creatures as Array).is_empty():
		out.append("creature list is missing or empty")
	else:
		all_creatures.append_array(raw_creatures as Array)
	var raw_ladder_creatures: Variant = doc.get("ladder_creatures", null)
	if typeof(raw_ladder_creatures) != TYPE_ARRAY:
		out.append("ladder_creatures list is missing")
	else:
		if (raw_ladder_creatures as Array).is_empty():
			out.append("ladder_creatures list is empty")
		all_creatures.append_array(raw_ladder_creatures as Array)
	var ids: Dictionary = {}
	var tier_counts: Dictionary = {}
	for raw_creature: Variant in all_creatures:
		if typeof(raw_creature) != TYPE_DICTIONARY:
			out.append("a creature entry is not an object")
			continue
		var creature: Dictionary = raw_creature
		var cid := String(creature.get("id", ""))
		var label := cid if not cid.is_empty() else "unknown"
		for key2: String in [
			"id", "name", "description", "colour", "tier", "habitat",
			"visible_in_daylight", "reactions", "can_fight", "can_catch_as_pet",
			"teaches", "progress", "health", "respawn_seconds", "timing", "damage",
			"drop", "drop_count", "intents",
		]:
			if not creature.has(key2):
				out.append("creature is missing field " + key2 + ": " + label)
		if cid.is_empty():
			out.append("a creature entry has no id")
		elif ids.has(cid):
			out.append("two creatures share id " + cid)
		else:
			ids[cid] = true
		if not _has_placeholder_text(creature.get("name", "")):
			out.append("creature name is not a placeholder: " + label)
		if not _has_placeholder_text(creature.get("description", "")):
			out.append("creature description is not a placeholder: " + label)
		if String(creature.get("colour", "")).is_empty():
			out.append("creature has no palette colour: " + label)
		var tier := String(creature.get("tier", ""))
		if not TIER_ORDER.has(tier):
			out.append("creature uses a tier outside the six: " + label + " " + tier)
		else:
			tier_counts[tier] = int(tier_counts.get(tier, 0)) + 1
		var raw_habitat: Variant = creature.get("habitat", null)
		if typeof(raw_habitat) != TYPE_ARRAY or (raw_habitat as Array).is_empty():
			out.append("creature has no habitat list: " + label)
		else:
			for raw_place: Variant in raw_habitat:
				var place := String(raw_place)
				if not HABITAT_NAMES.has(place):
					out.append("creature habitat is not an existing map: " + label + " " + place)
					continue
				var resolved := String(HABITAT_ALIASES.get(place, place))
				if not maps.has(resolved):
					out.append("creature sits on a map that does not exist: " + label + " " + place)
		if typeof(creature.get("visible_in_daylight", null)) != TYPE_BOOL:
			out.append("creature has no visible_in_daylight flag: " + label)
		var raw_reactions: Variant = creature.get("reactions", null)
		if typeof(raw_reactions) != TYPE_DICTIONARY:
			out.append("creature has no reactions object: " + label)
		else:
			var reactions: Dictionary = raw_reactions
			for band: String in REACTION_BANDS:
				if not _has_placeholder_text(reactions.get(band, "")):
					out.append("creature reactions missing placeholder " + band + ": " + label)
		if typeof(creature.get("can_fight", null)) != TYPE_BOOL:
			out.append("creature has no can_fight flag: " + label)
		if typeof(creature.get("can_catch_as_pet", null)) != TYPE_BOOL:
			out.append("creature has no can_catch_as_pet flag: " + label)
		if tier == "hybrid":
			if not _has_placeholder_text(creature.get("copies", "")):
				out.append("a created hybrid creature has no placeholder copies habit: " + label)
			if not _has_placeholder_text(creature.get("wrong_move", "")):
				out.append("a created hybrid creature has no placeholder wrong move: " + label)
		if not _has_placeholder_text(creature.get("teaches", "")):
			out.append("creature teaches is not a placeholder: " + label)
		var progress := int(creature.get("progress", 0))
		if progress <= 0:
			out.append("creature progress is not positive: " + label)
		var tier_index := TIER_ORDER.find(tier)
		if tier_index >= 0 and ladder_rows.size() == 6 and tier_index < ladder_rows.size():
			var ladder_row: Dictionary = ladder_rows[tier_index]
			if progress < int(ladder_row.get("progress_multiplier", 1)):
				out.append("creature progress is below its tier worth: " + label)
		if int(creature.get("health", 0)) <= 0:
			out.append("creature health is not positive: " + label)
		if float(creature.get("respawn_seconds", 0.0)) <= 0.0:
			out.append("creature respawn delay is not positive: " + label)
		var timing: Variant = creature.get("timing", null)
		if typeof(timing) != TYPE_DICTIONARY:
			out.append("creature timing is not an object: " + label)
		else:
			for key3: String in ["windup", "active", "recovery"]:
				if int((timing as Dictionary).get(key3, 0)) <= 0:
					out.append("creature timing has no " + key3 + ": " + label)
		var damage: Variant = creature.get("damage", null)
		if typeof(damage) != TYPE_DICTIONARY:
			out.append("creature damage is not an object: " + label)
		else:
			var dmg_min := int((damage as Dictionary).get("min", 0))
			var dmg_max := int((damage as Dictionary).get("max", 0))
			if dmg_min <= 0 or dmg_max < dmg_min:
				out.append("creature damage range is bad: " + label)
		if String(creature.get("drop", "")).is_empty():
			out.append("creature drop is empty: " + label)
		if int(creature.get("drop_count", 0)) <= 0:
			out.append("creature drop count is not positive: " + label)
		var intents: Variant = creature.get("intents", null)
		if typeof(intents) != TYPE_ARRAY or (intents as Array).is_empty():
			out.append("creature has no intents: " + label)
		else:
			for raw_intent: Variant in intents:
				if typeof(raw_intent) != TYPE_DICTIONARY:
					out.append("creature intent is not an object: " + label)
					continue
				var intent: Dictionary = raw_intent
				if not RING_KINDS.has(String(intent.get("kind", ""))):
					out.append("creature intent has no ring kind: " + label)
				if String(intent.get("tell", "")).is_empty() or String(intent.get("vague_tell", "")).is_empty():
					out.append("creature intent lacks a clear or vague tell: " + label)
	for tier_id2: String in TIER_ORDER:
		if int(tier_counts.get(tier_id2, 0)) == 0:
			out.append("no creature uses intelligence tier: " + tier_id2)
	return out


func _load_ladder() -> void:
	intelligence_ladder = []
	ladder_by_id = {}
	ladder_creatures = {}
	ladder_order = []
	var raw_ladder: Variant = config.get("intelligence_ladder", [])
	if typeof(raw_ladder) == TYPE_ARRAY:
		for raw_row: Variant in raw_ladder:
			if typeof(raw_row) != TYPE_DICTIONARY:
				continue
			var row: Dictionary = raw_row
			var tier_id := String(row.get("id", ""))
			if tier_id.is_empty() or ladder_by_id.has(tier_id):
				continue
			ladder_by_id[tier_id] = row
			intelligence_ladder.append(row)
	for key: String in ["creatures", "ladder_creatures"]:
		var raw_list: Variant = config.get(key, [])
		if typeof(raw_list) != TYPE_ARRAY:
			continue
		for raw_creature: Variant in raw_list:
			if typeof(raw_creature) != TYPE_DICTIONARY:
				continue
			var creature: Dictionary = raw_creature
			var cid := String(creature.get("id", ""))
			if cid.is_empty() or ladder_creatures.has(cid):
				continue
			ladder_creatures[cid] = creature.duplicate(true)
			ladder_order.append(cid)


func set_seed(value: int) -> void:
	rng = RandomNumberGenerator.new()
	rng.seed = value
	seeded = true


func _unit() -> float:
	if not seeded:
		rng.randomize()
		seeded = true
	return rng.randf()


func _roll_100() -> int:
	return int(floor(_unit() * 100.0)) + 1


func ladder_tiers() -> Array:
	return intelligence_ladder.duplicate(true)


func ladder_plain_kinds() -> Array:
	var out: Array = []
	for cid_v: Variant in ladder_order:
		var creature: Dictionary = ladder_creatures.get(String(cid_v), {})
		out.append({
			"id": String(creature.get("id", "")),
			"name": String(creature.get("name", "")),
			"tier": String(creature.get("tier", "")),
		})
	return out


func creature_def(creature_id: String) -> Dictionary:
	return ladder_creatures.get(creature_id, {})


func tier_of(creature_id: String) -> Dictionary:
	var creature := creature_def(creature_id)
	return ladder_by_id.get(String(creature.get("tier", "")), {})


func _habitat_has(creature: Dictionary, map_id: String) -> bool:
	var raw: Variant = creature.get("habitat", [])
	if typeof(raw) != TYPE_ARRAY:
		return false
	for item: Variant in raw:
		var place := String(item)
		if place == map_id:
			return true
		if String(HABITAT_ALIASES.get(place, "")) == map_id:
			return true
	return false


static func awareness_state(character: Dictionary, progress_config := {}, tiers_config := {}) -> Dictionary:
	var stats_raw: Variant = character.get("stats", {})
	var stats: Dictionary = stats_raw if typeof(stats_raw) == TYPE_DICTIONARY else {}
	var wits := maxi(1, int(stats.get("wits", 1)))
	var progress_cfg: Dictionary = progress_config if not progress_config.is_empty() else Progress.load_config()
	var tier_cfg: Dictionary = tiers_config if not tiers_config.is_empty() else Tiers.load_config()
	var skills_raw: Variant = character.get("skills", {})
	var skills: Dictionary = skills_raw if typeof(skills_raw) == TYPE_DICTIONARY else {}
	var notice_row: Variant = skills.get("notice", {})
	var notice_uses := 0
	if typeof(notice_row) == TYPE_DICTIONARY:
		notice_uses = int((notice_row as Dictionary).get("uses", 0))
	var notice_level := clampi(int(RpgSkills.level_for(notice_uses, RpgSkills.load_rules())), 1, 5)
	var defend_level := clampi(Progress.level_of(character, "guarding", progress_cfg), 1, 5)
	var notice_tier := clampi(Tiers.tier_of(character, "notice", tier_cfg), 1, 5)
	var defend_tier := clampi(Tiers.tier_of(character, "guarding", tier_cfg), 1, 5)
	return {
		"balance": 4,
		"wits": wits,
		"combat_level": notice_level,
		"defend_level": defend_level,
		"defend_tier": defend_tier,
		"notice_tier": notice_tier,
	}


static func awareness_band(defender_state: Dictionary, bands := {}) -> String:
	var cfg: Dictionary = bands
	var middle_at := int(cfg.get("middle_at", 7))
	var high_at := int(cfg.get("high_at", 12))
	var score := (
		clampi(int(defender_state.get("notice_tier", 1)), 1, 5)
		+ clampi(int(defender_state.get("combat_level", 1)), 1, 5)
		+ maxi(0, int(defender_state.get("wits", 0)))
	)
	if score >= high_at:
		return "high"
	if score >= middle_at:
		return "middle"
	return "low"


func env_state_for(minute: int, weather: String, map_id: String) -> Dictionary:
	var hour := int(posmod(minute, 1440) / 60)
	var light := "night"
	if hour >= 6 and hour < 18:
		light = "day"
	elif hour >= 18 and hour < 20:
		light = "dusk"
	var weather_key := "rain" if weather == "rain" else "clear"
	return {
		"weather": weather_key,
		"light": light,
		"footing": "wet" if weather_key == "rain" else "dry",
		"space": "open_road",
		"cover": 1 if map_id == "wood" else 0,
		"walls": 0,
		"distance": "near",
		"timing": "idle",
	}


func _resolve_env(map_id: String, env_input: Variant) -> Dictionary:
	if typeof(env_input) == TYPE_DICTIONARY:
		var input: Dictionary = env_input
		if input.has("light") and input.has("weather"):
			return input.duplicate(true)
		var minute := int(input.get("minute", int(input.get("total_minutes", 400))))
		var weather := String(input.get("weather", "clear"))
		return env_state_for(minute, weather, map_id)
	return env_state_for(400, "clear", map_id)


## The awareness range of one tier. Each tier carries its own thresholds, so
## the same player awareness can fall in a different band for a different tier.
func tier_band(defender_state: Dictionary, tier: Dictionary) -> String:
	var raw: Variant = tier.get("awareness_range", null)
	var bands: Dictionary = raw if typeof(raw) == TYPE_DICTIONARY else awareness_bands
	return awareness_band(defender_state, bands)


## The tier's server-decided behaviour under the player's current awareness.
## Nothing here reads a menu choice or a key press. The action, flee or fight
## decision, group behaviour and line all come from the tier and creature data.
func behaviour_choice(creature_id: String, defender_state: Dictionary, env_state: Variant, roll := 50) -> Dictionary:
	var creature := creature_def(creature_id)
	if creature.is_empty():
		return {"ok": false}
	var tier := tier_of(creature_id)
	if tier.is_empty():
		return {"ok": false}
	var reading := notice_read(defender_state, creature_id, env_state, roll)
	var band := String(reading.get("band", "low"))
	var actions_raw: Variant = tier.get("tier_actions", {})
	var actions: Dictionary = actions_raw if typeof(actions_raw) == TYPE_DICTIONARY else {}
	var action_id := String(actions.get(band, ""))
	var ff_raw: Variant = tier.get("flee_or_fight", {})
	var ff: Dictionary = ff_raw if typeof(ff_raw) == TYPE_DICTIONARY else {}
	var line_template := String(action_lines.get(action_id, "PLACEHOLDER: It acts on its tier."))
	var copy_line := ""
	if String(tier.get("id", "")) == "hybrid":
		if action_id == "copy_habit":
			copy_line = String(creature.get("copies", ""))
		elif action_id == "wrong_move":
			copy_line = String(creature.get("wrong_move", ""))
	if not copy_line.is_empty():
		line_template += " " + copy_line
	return {
		"ok": true,
		"creature": creature_id,
		"tier": String(tier.get("id", "")),
		"band": band,
		"action": action_id,
		"flee_or_fight": String(ff.get(band, "")),
		"group_behaviour": String(tier.get("group_behaviour", "")),
		"group_size": int(tier.get("group_size", 1)),
		"line": line_template,
		"copy": copy_line,
		"noticed": bool(reading.get("noticed", false)),
		"chance": int(reading.get("chance", 0)),
		"reaction": String(reading.get("reaction", "")),
		"awareness": reading,
	}


## One awareness read for noticing a creature. It calls the shared awareness
## rule in game/fight/awareness.gd, then shifts the chance by the tier's
## placeholder notice penalty so every higher tier is harder to notice.
func notice_read(
	defender_state: Dictionary,
	creature_id: String,
	env_state: Variant,
	roll: int,
	awareness_cfg := {}
) -> Dictionary:
	var creature := creature_def(creature_id)
	if creature.is_empty():
		return {"ok": false, "noticed": false}
	var tier := tier_of(creature_id)
	if tier.is_empty():
		return {"ok": false, "noticed": false}
	var cfg: Dictionary = awareness_cfg if not awareness_cfg.is_empty() else Awareness.load_config()
	var env: Dictionary = _resolve_env("", env_state)
	var attacker_state := {
		"skill_level": clampi(int(tier.get("fight_strength", 1)), 1, 5),
		"tier_strength": clampi(int(tier.get("fight_strength", 1)), 1, 5),
	}
	var base: Dictionary = Awareness.read(defender_state, attacker_state, env, roll, cfg)
	if base.is_empty():
		return {"ok": false, "noticed": false}
	var penalty := maxi(0, int(tier.get("notice_penalty", 0)))
	var chance := maxi(0, int(base.get("chance", 0)) - penalty)
	var noticed := roll <= chance
	if not bool(creature.get("visible_in_daylight", true)) and String(env.get("light", "day")) == "day":
		noticed = false
		chance = 0
	var band := tier_band(defender_state, tier)
	var reactions_raw: Variant = creature.get("reactions", {})
	var reactions: Dictionary = reactions_raw if typeof(reactions_raw) == TYPE_DICTIONARY else {}
	var clarity := "none"
	if noticed:
		clarity = "clear" if roll <= maxi(0, chance - 20) else "faint"
	return {
		"ok": true,
		"chance": chance,
		"base_chance": int(base.get("chance", 0)),
		"roll": roll,
		"noticed": noticed,
		"clarity": clarity,
		"outcome": String(base.get("outcome", "take")),
		"band": band,
		"reaction": String(reactions.get(band, "")),
		"reason_line": String(base.get("reason_line", "")),
		"awareness": base,
	}


static func _empty_state() -> Dictionary:
	return {"records": [], "seen": {}, "cooldowns": {}, "clock": 0.0}


## The saved meeting records of one character, cleaned from an old or broken
## save. Records survive relog and restart because they live on the character.
static func state_of(character: Dictionary) -> Dictionary:
	var raw: Variant = character.get(STATE_FIELD, {})
	if typeof(raw) != TYPE_DICTIONARY:
		return _empty_state()
	var source: Dictionary = raw
	var out := _empty_state()
	out["clock"] = maxf(0.0, float(source.get("clock", 0.0)))
	var raw_records: Variant = source.get("records", [])
	if typeof(raw_records) == TYPE_ARRAY:
		for raw_rec: Variant in raw_records:
			if typeof(raw_rec) != TYPE_DICTIONARY:
				continue
			var rec: Dictionary = raw_rec
			var cid := String(rec.get("creature", ""))
			if cid.is_empty():
				continue
			(out["records"] as Array).append({
				"creature": cid,
				"name": String(rec.get("name", "")),
				"tier": String(rec.get("tier", "")),
				"map": String(rec.get("map", "")),
				"at": float(rec.get("at", 0.0)),
				"noticed": bool(rec.get("noticed", false)),
				"outcome": String(rec.get("outcome", "")),
				"awareness": String(rec.get("awareness", "")),
				"reaction": String(rec.get("reaction", "")),
				"action": String(rec.get("action", "")),
				"flee_or_fight": String(rec.get("flee_or_fight", "")),
				"group_behaviour": String(rec.get("group_behaviour", "")),
				"chance": int(rec.get("chance", 0)),
				"progress": int(rec.get("progress", 0)),
				"first": bool(rec.get("first", false)),
			})
	var raw_seen: Variant = source.get("seen", {})
	if typeof(raw_seen) == TYPE_DICTIONARY:
		for raw_id: Variant in raw_seen:
			var sid := String(raw_id)
			var raw_row: Variant = (raw_seen as Dictionary)[raw_id]
			if sid.is_empty() or typeof(raw_row) != TYPE_DICTIONARY:
				continue
			var row: Dictionary = raw_row
			(out["seen"] as Dictionary)[sid] = {
				"name": String(row.get("name", "")),
				"tier": String(row.get("tier", "")),
				"map": String(row.get("map", "")),
				"count": maxi(1, int(row.get("count", 1))),
				"first_at": float(row.get("first_at", 0.0)),
				"last_at": float(row.get("last_at", 0.0)),
				"noticed": bool(row.get("noticed", false)),
				"reaction": String(row.get("reaction", "")),
				"action": String(row.get("action", "")),
				"flee_or_fight": String(row.get("flee_or_fight", "")),
				"group_behaviour": String(row.get("group_behaviour", "")),
				"progress": maxi(0, int(row.get("progress", 0))),
			}
	var raw_cooldowns: Variant = source.get("cooldowns", {})
	if typeof(raw_cooldowns) == TYPE_DICTIONARY:
		for raw_key: Variant in raw_cooldowns:
			var key := String(raw_key)
			var until := float((raw_cooldowns as Dictionary)[raw_key])
			if not key.is_empty() and until > 0.0:
				(out["cooldowns"] as Dictionary)[key] = until
	return out


func ensure_state(character: Dictionary) -> Dictionary:
	var state := state_of(character)
	character[STATE_FIELD] = state
	return state


## Creatures that may appear on this map right now for this character. A rare
## creature already met once is never offered again, and a creature in its
## cooldown is skipped.
func eligible_creatures(
	map_id: String, state: Dictionary, env_state: Dictionary, now := -1.0
) -> Array:
	var out: Array = []
	var light := String(env_state.get("light", "day"))
	var seen: Dictionary = state.get("seen", {})
	var cooldowns: Dictionary = state.get("cooldowns", {})
	for raw_id: Variant in ladder_order:
		var cid := String(raw_id)
		var creature: Dictionary = ladder_creatures.get(cid, {})
		if creature.is_empty():
			continue
		if not _habitat_has(creature, map_id):
			continue
		var tier: Dictionary = ladder_by_id.get(String(creature.get("tier", "")), {})
		if tier.is_empty():
			continue
		if light == "day" and not bool(creature.get("visible_in_daylight", true)):
			continue
		if bool(tier.get("once_per_character", false)) and seen.has(cid):
			continue
		if now >= 0.0 and cooldowns.has(cid) and float(cooldowns.get(cid, -1.0)) > now:
			continue
		out.append(creature)
	return out


func _encounter_line(key: String, creature: Dictionary) -> String:
	var fallback := "PLACEHOLDER: You meet %s."
	if key == "unnoticed":
		fallback = "PLACEHOLDER: Something passes nearby without being seen."
	var template := String(encounter_lines.get(key, fallback))
	var display := display_name(String(creature.get("name", creature.get("id", ""))))
	if template.contains("%s"):
		return template % display
	return template


## One server chance roll for a meeting. Nothing is chosen from a menu: the
## server picks the creature by chance, checks its tier rate, reads awareness,
## applies the creature reaction for the player's band and saves the record.
## `rolls` may carry fixed selection/chance/notice rolls for deterministic tests.
func try_encounter(
	character: Dictionary,
	map_id: String,
	env_input: Variant,
	now: float,
	rolls := {},
	progress_config := {}
) -> Dictionary:
	var state := state_of(character)
	var env := _resolve_env(map_id, env_input)
	var candidates := eligible_creatures(map_id, state, env, now)
	if candidates.is_empty():
		return {"ok": false, "met": false, "reason": "no_candidate"}
	var total_weight := 0.0
	for raw_c: Variant in candidates:
		var c: Dictionary = raw_c
		var t: Dictionary = ladder_by_id.get(String(c.get("tier", "")), {})
		total_weight += maxf(0.0, float(t.get("appearance_chance", 0.0)))
	if total_weight <= 0.0:
		return {"ok": false, "met": false, "reason": "no_weight"}
	var selection_roll := float(rolls.get("selection", -1.0))
	if selection_roll < 0.0:
		selection_roll = _unit() * 100.0
	var threshold := clampf(selection_roll / 100.0, 0.0, 1.0) * total_weight
	var picked: Dictionary = {}
	var running := 0.0
	for raw_c2: Variant in candidates:
		var c2: Dictionary = raw_c2
		var t2: Dictionary = ladder_by_id.get(String(c2.get("tier", "")), {})
		running += maxf(0.0, float(t2.get("appearance_chance", 0.0)))
		if threshold <= running:
			picked = c2
			break
	if picked.is_empty():
		picked = candidates[candidates.size() - 1]
	var cid := String(picked.get("id", ""))
	var tier: Dictionary = ladder_by_id.get(String(picked.get("tier", "")), {})
	var chance_roll := float(rolls.get("chance", -1.0))
	if chance_roll < 0.0:
		chance_roll = _unit() * 100.0
	if chance_roll >= float(tier.get("appearance_chance", 0.0)):
		return {
			"ok": true,
			"met": false,
			"reason": "chance",
			"creature": cid,
			"chance_roll": chance_roll,
		}
	var notice_roll := int(rolls.get("notice", 0))
	if notice_roll <= 0:
		notice_roll = _roll_100()
	var defender := awareness_state(character, progress_config)
	var reading := notice_read(defender, cid, env, notice_roll)
	var behavior := behaviour_choice(cid, defender, env, notice_roll)
	var noticed := bool(reading.get("noticed", false))
	var first_meet := not (state.get("seen", {}) as Dictionary).has(cid)
	var awarded := 0
	var skill_id := encounter_progress_skill
	if noticed and first_meet and not skill_id.is_empty():
		var amount := maxi(1, int(picked.get("progress", 1)))
		var award: Dictionary = Progress.award(character, skill_id, amount, progress_config)
		if bool(award.get("ok", false)) and bool(award.get("changed", false)):
			awarded = amount
	var seen: Dictionary = state.get("seen", {})
	var old_row: Dictionary = seen.get(cid, {}) if typeof(seen.get(cid, {})) == TYPE_DICTIONARY else {}
	var row := {
		"name": String(picked.get("name", "")),
		"tier": String(picked.get("tier", "")),
		"map": map_id,
		"count": int(old_row.get("count", 0)) + 1,
		"first_at": float(old_row.get("first_at", now)),
		"last_at": now,
		"noticed": bool(old_row.get("noticed", false)) or noticed,
		"reaction": String(reading.get("reaction", "")),
		"action": String(behavior.get("action", "")),
		"flee_or_fight": String(behavior.get("flee_or_fight", "")),
		"group_behaviour": String(behavior.get("group_behaviour", "")),
		"progress": int(old_row.get("progress", 0)) + awarded,
	}
	seen[cid] = row
	state["seen"] = seen
	var cooldown := maxf(0.0, float(tier.get("encounter_cooldown_seconds", 0.0)))
	var cooldowns: Dictionary = state.get("cooldowns", {})
	if cooldown > 0.0:
		cooldowns[cid] = now + cooldown
	state["cooldowns"] = cooldowns
	var record := {
		"creature": cid,
		"name": String(picked.get("name", "")),
		"tier": String(picked.get("tier", "")),
		"map": map_id,
		"at": now,
		"noticed": noticed,
		"outcome": String(reading.get("outcome", "")),
		"awareness": String(reading.get("band", "")),
		"reaction": String(reading.get("reaction", "")),
		"action": String(behavior.get("action", "")),
		"flee_or_fight": String(behavior.get("flee_or_fight", "")),
		"group_behaviour": String(behavior.get("group_behaviour", "")),
		"chance": int(reading.get("chance", 0)),
		"progress": awarded,
		"first": first_meet,
	}
	(state["records"] as Array).append(record)
	character[STATE_FIELD] = state
	var line := _encounter_line("met" if noticed else "unnoticed", picked)
	return {
		"ok": true,
		"met": true,
		"creature": cid,
		"tier": String(picked.get("tier", "")),
		"noticed": noticed,
		"clarity": String(reading.get("clarity", "none")),
		"awareness": String(reading.get("band", "")),
		"reaction": String(reading.get("reaction", "")),
		"action": String(behavior.get("action", "")),
		"flee_or_fight": String(behavior.get("flee_or_fight", "")),
		"group_behaviour": String(behavior.get("group_behaviour", "")),
		"chance": int(reading.get("chance", 0)),
		"notice_chance": int(reading.get("chance", 0)),
		"awareness_read": reading,
		"progress": awarded,
		"first": first_meet,
		"record": record,
		"line": line,
	}


## Moves the meeting clock for every online player on a wild map. When the
## interval passes, one chance encounter is rolled for that player only.
func advance_encounters(
	party: Dictionary,
	players: Dictionary,
	world_env: Variant,
	delta: float,
	now: float,
	progress_config := {}
) -> bool:
	if delta <= 0.0 or typeof(party) != TYPE_DICTIONARY or typeof(players) != TYPE_DICTIONARY:
		return false
	var chars_raw: Variant = party.get("characters", {})
	if typeof(chars_raw) != TYPE_DICTIONARY:
		return false
	var chars: Dictionary = chars_raw
	var changed := false
	for raw_name: Variant in players:
		var name := String(raw_name)
		var raw_player: Variant = players[raw_name]
		if typeof(raw_player) != TYPE_DICTIONARY:
			continue
		var player: Dictionary = raw_player
		if not bool(player.get("online", true)):
			continue
		if not String(player.get("fight_id", "")).is_empty():
			continue
		var role := String(player.get("role", ""))
		var raw_char: Variant = chars.get(role, null)
		if typeof(raw_char) != TYPE_DICTIONARY:
			continue
		var character: Dictionary = raw_char
		var key := role if not role.is_empty() else name
		var clock := float(_encounter_clocks.get(key, 0.0)) + delta
		if clock < encounter_interval:
			_encounter_clocks[key] = clock
			continue
		clock = fmod(clock, encounter_interval)
		_encounter_clocks[key] = clock
		var map_id := String(player.get("map", ""))
		var result := try_encounter(character, map_id, world_env, now, {}, progress_config)
		if bool(result.get("met", false)):
			player["line"] = String(result.get("line", ""))
			changed = true
	return changed


func encounters_of(character: Dictionary) -> Array:
	return (state_of(character).get("records", []) as Array).duplicate(true)


func encounters_view(character: Dictionary) -> Dictionary:
	var state := state_of(character)
	var seen_rows: Array = []
	var lines: Array = []
	for raw_id: Variant in ladder_order:
		var cid := String(raw_id)
		if not (state.get("seen", {}) as Dictionary).has(cid):
			continue
		var row: Dictionary = (state["seen"] as Dictionary)[cid]
		var creature := creature_def(cid)
		var tier := tier_of(cid)
		seen_rows.append({
			"id": cid,
			"name": String(creature.get("name", row.get("name", cid))),
			"display_name": display_name(String(creature.get("name", row.get("name", cid)))),
			"tier": String(creature.get("tier", row.get("tier", ""))),
			"tier_name": String(tier.get("name", "")),
			"map": String(row.get("map", "")),
			"count": int(row.get("count", 1)),
			"noticed": bool(row.get("noticed", false)),
			"reaction": String(row.get("reaction", "")),
			"action": String(row.get("action", "")),
			"flee_or_fight": String(row.get("flee_or_fight", "")),
			"group_behaviour": String(row.get("group_behaviour", "")),
			"progress": int(row.get("progress", 0)),
		})
		lines.append(String(creature.get("name", cid)) + ": met " + str(int(row.get("count", 1))) + " time(s)")
	return {
		"records": (state.get("records", []) as Array).duplicate(true),
		"seen": seen_rows,
		"lines": lines,
		"text": "\n".join(PackedStringArray(lines)),
	}


func ladder_view(character: Dictionary) -> Dictionary:
	var tiers: Array = []
	for raw_tier: Variant in intelligence_ladder:
		var tier: Dictionary = raw_tier
		tiers.append({
			"id": String(tier.get("id", "")),
			"rank": int(tier.get("rank", 0)),
			"name": String(tier.get("name", "")),
			"display_name": display_name(String(tier.get("name", ""))),
			"behaviour": String(tier.get("behaviour", "")),
			"rarity": String(tier.get("rarity", "")),
			"appearance_chance": float(tier.get("appearance_chance", 0.0)),
			"notice_penalty": int(tier.get("notice_penalty", 0)),
			"fight_strength": int(tier.get("fight_strength", 1)),
			"progress_multiplier": int(tier.get("progress_multiplier", 1)),
			"once_per_character": bool(tier.get("once_per_character", false)),
		})
	var facts := encounters_view(character)
	return {
		"tiers": tiers,
		"creatures": ladder_plain_kinds(),
		"records": facts.get("records", []),
		"seen": facts.get("seen", []),
		"lines": facts.get("lines", []),
		"text": String(facts.get("text", "")),
	}
