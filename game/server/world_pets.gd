extends RefCounted
# gdlint: disable=max-file-lines,max-public-methods
## Server-owned pet house, pets, loyalty and bond, stray timers, taming,
## capturing wild creatures and catching another player's strayed pet.
##
## All names, words, tiles, species, intelligence ranks and numbers live in
## game/world/pets.json. The server owns every roll, record and timer. Pet state
## lives on the character under "pets" and saves with the character. No car is
## ever part of this data or this world.

const CONFIG_PATH := "res://world/pets.json"
const CREATURES_PATH := "res://world/creatures.json"
const STATE_FIELD := "pets"
const MAX_FILE_BYTES := 262144
const TAME_STEPS_MIN := 1
const TAME_STEPS_MAX := 12

const RpgSkills := preload("res://rpg/skills.gd")

var config: Dictionary = {}
var errors: Array = []
var rng := RandomNumberGenerator.new()
var seeded := false
var house: Dictionary = {}
var house_map := ""
var house_tile := Vector2i(-1, -1)
var house_radius := 0
var house_name := ""
var door_tile := Vector2i(-1, -1)
var pen_tiles: Array = []
var stray_tile := Vector2i(-1, -1)
var wander_tile := Vector2i(-1, -1)
var skill_id := ""
var skill_name := ""
var wild_map
## Server-owned hybrid trait play rules. The world sets this as a WeakRef after
## hybrids load so pets and hybrids do not hold each other forever.
var hybrids = null
var intelligence_by_id: Dictionary = {}
var intelligence_order: Array = []
var species_by_id: Dictionary = {}
var species_order: Array = []
var strategies_by_id: Dictionary = {}
var strategy_order: Array = []
var taming_cfg: Dictionary = {}
var approaches_by_id: Dictionary = {}
var approach_order: Array = []
var tier_rules_by_id: Dictionary = {}
var tier_rule_order: Array = []
var creature_tiers_by_id: Dictionary = {}
var legacy_aliases: Dictionary = {}
var legacy_allow: Dictionary = {}
var gate_exempt_approaches: Array = []
var words: Dictionary = {}
var _lines: Dictionary = {}


func _hybrid_rules():
	if hybrids == null:
		return null
	return hybrids.get_ref()


func setup(map_for_house, path := CONFIG_PATH) -> bool:
	_reset()
	if map_for_house == null:
		errors.append("pets need the map the pet house stands on")
		return false
	if not FileAccess.file_exists(path):
		errors.append("no pets data at " + path)
		return false
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		errors.append("cannot read pets data at " + path)
		return false
	if file.get_length() > MAX_FILE_BYTES:
		file.close()
		errors.append("pets data at " + path + " is too large")
		return false
	var text := file.get_as_text()
	file.close()
	var json := JSON.new()
	if json.parse(text) != OK:
		errors.append("pets data at " + path + " is not valid JSON")
		return false
	var parsed: Variant = json.data
	if typeof(parsed) != TYPE_DICTIONARY:
		errors.append("pets data at " + path + " is not a JSON object")
		return false
	config = parsed
	wild_map = map_for_house
	_read_config()
	if not errors.is_empty():
		return false
	if house_map.is_empty() or not _tile_ok(house_tile):
		errors.append("pets house tile is out of the map or not walkable")
		return false
	if not _tile_ok(door_tile):
		errors.append("pets house door tile is out of the map or not walkable")
		return false
	for raw: Variant in pen_tiles:
		var tile: Vector2i = raw
		if not _tile_ok(tile):
			errors.append("pets pen tile is out of the map or not walkable")
			return false
	if stray_tile.x < 0 or not _tile_ok(stray_tile):
		stray_tile = _clamp_tile(house_tile + Vector2i(5, 5))
	if wander_tile.x < 0 or not _tile_ok(wander_tile):
		wander_tile = _clamp_tile(house_tile + Vector2i(2, 3))
	if species_order.is_empty():
		errors.append("pets data has no species")
		return false
	return true


func _reset() -> void:
	config = {}
	errors = []
	rng = RandomNumberGenerator.new()
	seeded = false
	house = {}
	house_map = ""
	house_tile = Vector2i(-1, -1)
	house_radius = 0
	house_name = ""
	door_tile = Vector2i(-1, -1)
	pen_tiles = []
	stray_tile = Vector2i(-1, -1)
	wander_tile = Vector2i(-1, -1)
	skill_id = ""
	skill_name = ""
	wild_map = null
	intelligence_by_id = {}
	intelligence_order = []
	species_by_id = {}
	species_order = []
	strategies_by_id = {}
	strategy_order = []
	taming_cfg = {}
	approaches_by_id = {}
	approach_order = []
	tier_rules_by_id = {}
	tier_rule_order = []
	creature_tiers_by_id = {}
	legacy_aliases = {}
	legacy_allow = {}
	gate_exempt_approaches = []
	words = {}
	_lines = {}


func _read_creature_tiers() -> void:
	creature_tiers_by_id = {}
	if not FileAccess.file_exists(CREATURES_PATH):
		errors.append("no creature data at " + CREATURES_PATH)
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(CREATURES_PATH))
	if typeof(parsed) != TYPE_DICTIONARY:
		errors.append("creature data at " + CREATURES_PATH + " is not valid JSON")
		return
	var raw_ladder: Variant = (parsed as Dictionary).get("intelligence_ladder", [])
	if typeof(raw_ladder) != TYPE_ARRAY:
		errors.append("creature data has no intelligence_ladder")
		return
	for raw: Variant in raw_ladder:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var row: Dictionary = raw
		var tid := String(row.get("id", ""))
		if tid.is_empty():
			continue
		creature_tiers_by_id[tid] = row
	if creature_tiers_by_id.is_empty():
		errors.append("creature data has no intelligence tiers")


func _index_taming_cfg() -> void:
	approaches_by_id = {}
	approach_order = []
	tier_rules_by_id = {}
	tier_rule_order = []
	legacy_aliases = {}
	legacy_allow = {}
	gate_exempt_approaches = []
	var raw_approaches: Variant = taming_cfg.get("approaches", [])
	if typeof(raw_approaches) == TYPE_ARRAY:
		for raw: Variant in raw_approaches:
			if typeof(raw) != TYPE_DICTIONARY:
				continue
			var row: Dictionary = raw
			var aid := String(row.get("id", ""))
			if aid.is_empty():
				continue
			approaches_by_id[aid] = row
			approach_order.append(aid)
	var raw_tiers: Variant = taming_cfg.get("tiers", [])
	if typeof(raw_tiers) == TYPE_ARRAY:
		for raw: Variant in raw_tiers:
			if typeof(raw) != TYPE_DICTIONARY:
				continue
			var row: Dictionary = raw
			var tid := String(row.get("id", ""))
			if tid.is_empty():
				continue
			tier_rules_by_id[tid] = row
			tier_rule_order.append(tid)
	var raw_aliases: Variant = taming_cfg.get("legacy_aliases", {})
	if typeof(raw_aliases) == TYPE_DICTIONARY:
		legacy_aliases = raw_aliases
	var raw_allow: Variant = taming_cfg.get("legacy_allow", {})
	if typeof(raw_allow) == TYPE_DICTIONARY:
		legacy_allow = raw_allow
	var raw_exempt: Variant = taming_cfg.get("gate_exempt_approaches", [])
	if typeof(raw_exempt) == TYPE_ARRAY:
		gate_exempt_approaches = raw_exempt


func _read_taming_config() -> void:
	taming_cfg = {}
	var raw: Variant = config.get("taming_approaches", null)
	if typeof(raw) != TYPE_DICTIONARY:
		errors.append("pets data needs taming_approaches")
		return
	taming_cfg = (raw as Dictionary).duplicate(true)
	_index_taming_cfg()
	if approach_order.size() < 4:
		errors.append("taming_approaches needs at least four approaches")
	var raw_tuning: Variant = taming_cfg.get("tuning", {})
	var tuning: Dictionary = raw_tuning if typeof(raw_tuning) == TYPE_DICTIONARY else {}
	for key: String in ["difficulty_chance_penalty", "bond_chance_divisor", "max_bond_chance_bonus", "failure_wait_seconds"]:
		if not tuning.has(key):
			errors.append("taming_approaches tuning is missing " + key)
	for aid: String in approach_order:
		var row: Dictionary = approaches_by_id[aid]
		for key: String in ["name", "line", "good_for", "risk"]:
			if String(row.get(key, "")).is_empty():
				errors.append("taming approach " + aid + " is missing " + key)
		for key: String in ["difficulty", "chance_bonus", "risk_trust_loss_multiplier", "bond_bonus_per_point"]:
			if not row.has(key):
				errors.append("taming approach " + aid + " is missing " + key)
	for iid: String in intelligence_order:
		if not creature_tiers_by_id.has(iid):
			errors.append("intelligence " + iid + " is missing from creatures.json")
		if not tier_rules_by_id.has(iid):
			errors.append("taming_approaches has no tier rule for " + iid)
	for tid: String in tier_rule_order:
		if not intelligence_by_id.has(tid):
			errors.append("taming tier rule " + tid + " is not an intelligence rank")
		var row: Dictionary = tier_rules_by_id[tid]
		var allowed: Variant = row.get("allowed", [])
		if typeof(allowed) != TYPE_ARRAY or (allowed as Array).is_empty():
			errors.append("taming tier " + tid + " needs allowed approaches")
		else:
			for aid_v: Variant in allowed:
				if not approaches_by_id.has(String(aid_v)):
					errors.append("taming tier " + tid + " names an unknown approach")
		for key: String in ["required_taming_level", "required_awareness_level"]:
			if not row.has(key):
				errors.append("taming tier " + tid + " is missing " + key)
		if String(row.get("reason", "")).is_empty():
			errors.append("taming tier " + tid + " needs a plain reason")
	if String(taming_cfg.get("awareness_skill", "")).is_empty():
		errors.append("taming_approaches needs awareness_skill")
	for alias: Variant in legacy_aliases:
		if not approaches_by_id.has(String((legacy_aliases as Dictionary).get(alias, ""))):
			errors.append("taming legacy alias " + String(alias) + " names an unknown approach")


func _read_config() -> void:
	_read_creature_tiers()
	var raw_house: Variant = config.get("house", {})
	if typeof(raw_house) != TYPE_DICTIONARY:
		errors.append("pets data needs a house object")
		return
	house = raw_house
	house_map = String(house.get("map", ""))
	house_tile = Vector2i(int(house.get("x", -1)), int(house.get("y", -1)))
	house_radius = maxi(0, int(house.get("radius", 0)))
	house_name = String(house.get("name", "Pet House"))
	door_tile = Vector2i(int(house.get("door_x", -1)), int(house.get("door_y", -1)))
	var raw_pen: Variant = house.get("pen", [])
	if typeof(raw_pen) == TYPE_ARRAY:
		for raw: Variant in raw_pen:
			if typeof(raw) == TYPE_DICTIONARY:
				pen_tiles.append(
					Vector2i(int((raw as Dictionary).get("x", -1)), int((raw as Dictionary).get("y", -1)))
				)
	var raw_stray: Variant = house.get("stray_tile", {})
	if typeof(raw_stray) == TYPE_DICTIONARY:
		stray_tile = Vector2i(int((raw_stray as Dictionary).get("x", -1)), int((raw_stray as Dictionary).get("y", -1)))
	var raw_skill: Variant = config.get("skill", {})
	if typeof(raw_skill) == TYPE_DICTIONARY:
		skill_id = String((raw_skill as Dictionary).get("id", ""))
		skill_name = String((raw_skill as Dictionary).get("name", skill_id))
	if skill_id.is_empty():
		errors.append("pets data needs a skill id")
	var raw_stray_tuning: Variant = config.get("stray", {})
	if typeof(raw_stray_tuning) == TYPE_DICTIONARY:
		var stray_cfg: Dictionary = raw_stray_tuning
		var raw_wander_tile: Variant = stray_cfg.get("wander_tile", {})
		if typeof(raw_wander_tile) == TYPE_DICTIONARY:
			wander_tile = Vector2i(
				int((raw_wander_tile as Dictionary).get("x", -1)),
				int((raw_wander_tile as Dictionary).get("y", -1))
			)
	var raw_strategies: Variant = config.get("strategies", [])
	if typeof(raw_strategies) == TYPE_ARRAY:
		for raw: Variant in raw_strategies:
			if typeof(raw) != TYPE_DICTIONARY:
				continue
			var entry: Dictionary = raw
			var sid := String(entry.get("id", ""))
			if sid.is_empty():
				continue
			strategies_by_id[sid] = entry
			strategy_order.append(sid)
	var raw_intel: Variant = config.get("intelligence", [])
	if typeof(raw_intel) == TYPE_ARRAY:
		for raw: Variant in raw_intel:
			if typeof(raw) != TYPE_DICTIONARY:
				continue
			var entry: Dictionary = raw
			var iid := String(entry.get("id", ""))
			if iid.is_empty():
				continue
			intelligence_by_id[iid] = entry
			intelligence_order.append(iid)
	if intelligence_order.is_empty():
		errors.append("pets data needs intelligence ranks")
	_read_taming_config()
	var raw_species: Variant = config.get("species", [])
	if typeof(raw_species) == TYPE_ARRAY:
		for raw: Variant in raw_species:
			if typeof(raw) != TYPE_DICTIONARY:
				continue
			var entry: Dictionary = raw
			var sid := String(entry.get("id", ""))
			if sid.is_empty():
				continue
			var intel := String(entry.get("intelligence", ""))
			if not intelligence_by_id.has(intel):
				errors.append("species " + sid + " names an unknown intelligence rank")
				continue
			var tame_approach := String((intelligence_by_id[intel] as Dictionary).get("tame_approach", ""))
			var capture_approach := String((intelligence_by_id[intel] as Dictionary).get("capture_approach", ""))
			var catch_approach := String((intelligence_by_id[intel] as Dictionary).get("catch_approach", ""))
			for approach: String in [tame_approach, capture_approach, catch_approach]:
				if not strategies_by_id.has(approach):
					errors.append("species " + sid + " names an unknown strategy")
			var steps := int((intelligence_by_id[intel] as Dictionary).get("tame_steps", 1))
			if steps < TAME_STEPS_MIN or steps > TAME_STEPS_MAX:
				errors.append("species " + sid + " has out-of-range tame steps")
			species_by_id[sid] = entry
			species_order.append(sid)
	for key: String in ["words", "loyalty", "taming", "capture", "tune", "stray", "feed", "time_together"]:
		var raw: Variant = config.get(key, {})
		if typeof(raw) == TYPE_DICTIONARY and key == "words":
			words = raw
		elif typeof(raw) == TYPE_DICTIONARY:
			_lines[key] = raw
	if _lines.is_empty():
		_lines = {}


static func display_name(raw: String) -> String:
	var text := raw.strip_edges()
	if text.begins_with("PLACEHOLDER:"):
		text = text.substr("PLACEHOLDER:".length()).strip_edges()
	return text


## Adds one server-owned species entry outside the wild species list. Created
## hybrid animals use this so their saved pets load after a restart while they
## stay out of the wild creature lists and the tame choices.
func register_species(species_id: String, entry: Dictionary) -> void:
	if species_id.is_empty() or entry.is_empty():
		return
	species_by_id[species_id] = entry.duplicate(true)


func _tile_ok(tile: Vector2i) -> bool:
	if wild_map == null:
		return false
	if tile.x < 0 or tile.y < 0 or tile.x >= int(wild_map.width) or tile.y >= int(wild_map.height):
		return false
	return bool(wild_map.walkable(tile.x, tile.y))


func _clamp_tile(tile: Vector2i) -> Vector2i:
	if wild_map == null:
		return tile
	var x := clampi(tile.x, 0, maxi(0, int(wild_map.width) - 1))
	var y := clampi(tile.y, 0, maxi(0, int(wild_map.height) - 1))
	var out := Vector2i(x, y)
	for step: Vector2i in [Vector2i(0, 0), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, -1), Vector2i(1, 1)]:
		var candidate := Vector2i(clampi(x + step.x, 0, int(wild_map.width) - 1), clampi(y + step.y, 0, int(wild_map.height) - 1))
		if bool(wild_map.walkable(candidate.x, candidate.y)):
			return candidate
	return out


func set_seed(value: int) -> void:
	rng = RandomNumberGenerator.new()
	rng.seed = value
	seeded = true


func _roll(chance: int) -> bool:
	if not seeded:
		rng.randomize()
	return rng.randf() * 100.0 < float(chance)


func _line(key: String, fallback := "") -> String:
	for group: String in ["taming", "loyalty", "stray", "feed", "time_together"]:
		var table: Variant = _lines.get(group, {})
		if typeof(table) == TYPE_DICTIONARY and (table as Dictionary).has(key):
			return String((table as Dictionary).get(key, fallback))
	return fallback


func _tuning(group: String) -> Dictionary:
	var raw: Variant = _lines.get(group, {})
	if typeof(raw) == TYPE_DICTIONARY:
		return raw
	var direct: Variant = config.get(group, {})
	if typeof(direct) == TYPE_DICTIONARY:
		return direct
	return {}


func new_state() -> Dictionary:
	return {"list": [], "next_serial": 1, "taming": {}, "skill": {"uses": 0}, "time_with": 0.0}


func ensure_state(character: Dictionary) -> Dictionary:
	var raw: Variant = character.get(STATE_FIELD, null)
	var state: Dictionary = {}
	if typeof(raw) == TYPE_DICTIONARY:
		state = raw
	else:
		state = new_state()
	var records: Array = []
	var raw_list: Variant = state.get("list", [])
	if typeof(raw_list) == TYPE_ARRAY:
		for raw_rec: Variant in raw_list:
			if typeof(raw_rec) != TYPE_DICTIONARY:
				continue
			var rec: Dictionary = raw_rec
			if String(rec.get("id", "")).is_empty() or not species_by_id.has(String(rec.get("species", ""))):
				continue
			rec["serial"] = int(rec.get("serial", 0))
			rec["loyalty"] = clampi(int(rec.get("loyalty", 0)), 0, _max_loyalty())
			rec["bond"] = clampi(int(rec.get("bond", 0)), 0, _max_bond())
			rec["away_seconds"] = maxf(0.0, float(rec.get("away_seconds", 0.0)))
			rec["away_loss_acc"] = maxf(0.0, float(rec.get("away_loss_acc", 0.0)))
			rec["time_with"] = maxf(0.0, float(rec.get("time_with", 0.0)))
			rec["time_acc"] = maxf(0.0, float(rec.get("time_acc", 0.0)))
			rec["time_hour"] = int(rec.get("time_hour", -1))
			rec["time_hour_loyalty"] = maxi(0, int(rec.get("time_hour_loyalty", 0)))
			rec["time_hour_bond"] = maxi(0, int(rec.get("time_hour_bond", 0)))
			rec["time_gain_loyalty"] = maxi(0, int(rec.get("time_gain_loyalty", 0)))
			rec["time_gain_bond"] = maxi(0, int(rec.get("time_gain_bond", 0)))
			rec["state"] = String(rec.get("state", "home"))
			if not ["home", "wandering", "strayed"].has(String(rec["state"])):
				rec["state"] = "home"
			rec["map"] = house_map
			rec["x"] = int(rec.get("x", house_tile.x))
			rec["y"] = int(rec.get("y", house_tile.y))
			records.append(rec)
	state["list"] = records
	var raw_taming: Variant = state.get("taming", {})
	var clean_taming: Dictionary = {}
	if typeof(raw_taming) == TYPE_DICTIONARY:
		for raw_id: Variant in raw_taming:
			var sid := String(raw_id)
			if not species_by_id.has(sid):
				continue
			var raw_row: Variant = (raw_taming as Dictionary)[raw_id]
			if typeof(raw_row) != TYPE_DICTIONARY:
				continue
			var row: Dictionary = raw_row
			clean_taming[sid] = {
				"steps": maxi(0, int(row.get("steps", 0))),
				"trust": clampi(int(row.get("trust", 0)), 0, 100),
				"ready_at": maxf(0.0, float(row.get("ready_at", 0.0))),
			}
	state["taming"] = clean_taming
	var raw_skill: Variant = state.get("skill", {})
	var skill_row: Dictionary = raw_skill if typeof(raw_skill) == TYPE_DICTIONARY else {}
	state["skill"] = {"uses": maxi(0, int(skill_row.get("uses", 0)))}
	state["time_with"] = maxf(0.0, float(state.get("time_with", 0.0)))
	var max_serial := 0
	for raw_rec: Variant in records:
		max_serial = maxi(max_serial, int((raw_rec as Dictionary).get("serial", 0)))
	state["next_serial"] = maxi(maxi(1, int(state.get("next_serial", 1))), max_serial + 1)
	character[STATE_FIELD] = state
	return state


func _max_loyalty() -> int:
	return maxi(1, int(_tuning("loyalty").get("max_loyalty", 100)))


func _max_bond() -> int:
	return maxi(1, int(_tuning("loyalty").get("max_bond", 100)))


func _species_name(species_id: String) -> String:
	return display_name(String((species_by_id.get(species_id, {}) as Dictionary).get("name", species_id)))


func _intel_of(species_id: String) -> Dictionary:
	var species: Dictionary = species_by_id.get(species_id, {})
	return intelligence_by_id.get(String(species.get("intelligence", "")), {})


func _house_tile_for(species_id: String) -> Vector2i:
	var species: Dictionary = species_by_id.get(species_id, {})
	var raw: Variant = species.get("pen_tile", {})
	if typeof(raw) == TYPE_DICTIONARY:
		var tile := Vector2i(int((raw as Dictionary).get("x", house_tile.x)), int((raw as Dictionary).get("y", house_tile.y)))
		if _tile_ok(tile):
			return tile
	if not pen_tiles.is_empty():
		return pen_tiles[0]
	return house_tile


func _skill_info(state: Dictionary) -> Dictionary:
	var uses := int((state.get("skill", {}) as Dictionary).get("uses", 0))
	return RpgSkills.level_and_bonus(uses, RpgSkills.load_rules())


func _skill_line(state: Dictionary) -> String:
	var info := _skill_info(state)
	var level := int(info.get("level", 1))
	var to_next := int(info.get("to_next", 0))
	var tail := "top level" if to_next == 0 else str(to_next) + " uses to next level"
	return "%s: level %d (%s)" % [display_name(skill_name), level, tail]


func _skill_use(state: Dictionary) -> Dictionary:
	var info := _skill_info(state)
	var before := int(info.get("level", 1))
	var uses := int((state.get("skill", {}) as Dictionary).get("uses", 0)) + 1
	state["skill"] = {"uses": uses}
	var after := RpgSkills.level_and_bonus(uses, RpgSkills.load_rules())
	var out: Dictionary = (after as Dictionary).duplicate(true)
	out["level_up"] = int(after.get("level", 1)) > before
	return out


func _skill_chance_bonus(state: Dictionary, per_level: int) -> int:
	var info := _skill_info(state)
	return maxi(0, int(info.get("level", 1)) - 1) * per_level


func _tame_tuning() -> Dictionary:
	var raw: Variant = taming_cfg.get("tuning", {})
	return raw if typeof(raw) == TYPE_DICTIONARY else {}


func _taming_line(key: String, fallback := "") -> String:
	return String(taming_cfg.get(key, fallback))


func _awareness_level(character: Dictionary) -> int:
	var skill := String(taming_cfg.get("awareness_skill", "guarding"))
	var uses := 0
	var raw_skills: Variant = character.get("skills", {})
	if typeof(raw_skills) == TYPE_DICTIONARY:
		var raw_row: Variant = (raw_skills as Dictionary).get(skill, {})
		if typeof(raw_row) == TYPE_DICTIONARY:
			uses = maxi(0, int((raw_row as Dictionary).get("uses", 0)))
	return int(RpgSkills.level_and_bonus(uses, RpgSkills.load_rules()).get("level", 1))


func _creature_tier_of(species_id: String) -> Dictionary:
	var species: Dictionary = species_by_id.get(species_id, {})
	var tier_id := String(species.get("intelligence", ""))
	return creature_tiers_by_id.get(tier_id, {})


func _resolve_tame_approach(raw_approach: String, tier_id: String) -> String:
	var key := String(raw_approach)
	if legacy_aliases.has(key):
		var allow: Variant = legacy_allow.get(key, [])
		if typeof(allow) == TYPE_ARRAY and (allow as Array).has(tier_id):
			return String(legacy_aliases.get(key, ""))
		return ""
	if approaches_by_id.has(key):
		return key
	return ""


func _approach_display_name(approach_id: String) -> String:
	if approaches_by_id.has(approach_id):
		return display_name(String((approaches_by_id[approach_id] as Dictionary).get("name", approach_id)))
	if strategies_by_id.has(approach_id):
		return display_name(String((strategies_by_id[approach_id] as Dictionary).get("name", approach_id)))
	return display_name(approach_id)


func _wrong_approach_line(approach_id: String, tier_id: String, tier_rule: Dictionary) -> String:
	var approach_name := _approach_display_name(approach_id)
	var tier_name := display_name(String((intelligence_by_id.get(tier_id, {}) as Dictionary).get("name", tier_id)))
	var reason := display_name(String(tier_rule.get("reason", "")))
	var template := _taming_line("wrong_approach_line", "%s is wrong for a %s. %s")
	if template.find("%s") >= 0:
		return display_name(template % [approach_name, tier_name, reason])
	return display_name(template)


func _gate_refusal_line(approach_id: String, tier_id: String) -> String:
	var approach_name := _approach_display_name(approach_id)
	var tier_name := display_name(String((intelligence_by_id.get(tier_id, {}) as Dictionary).get("name", tier_id)))
	var template := _taming_line("gate_refusal_line", "%s needs high awareness or taming skill to tame a %s.")
	if template.find("%s") >= 0:
		return display_name(template % [approach_name, tier_name])
	return display_name(template)


func _word_for(kind: String, value: int) -> String:
	var rows: Variant = words.get(kind, [])
	var best := ""
	if typeof(rows) == TYPE_ARRAY:
		for raw: Variant in rows:
			if typeof(raw) != TYPE_DICTIONARY:
				continue
			var row: Dictionary = raw
			if value >= int(row.get("at", 0)):
				best = String(row.get("word", ""))
	return display_name(best)


func _state_word(state_name: String) -> String:
	var table: Variant = words.get("state", {})
	if typeof(table) == TYPE_DICTIONARY:
		return display_name(String((table as Dictionary).get(state_name, state_name)))
	return state_name


func _new_pet(state: Dictionary, species_id: String, owner: String, owner_role: String, now: float, loyalty: int, bond: int) -> Dictionary:
	var serial := maxi(1, int(state.get("next_serial", 1)))
	state["next_serial"] = serial + 1
	var species: Dictionary = species_by_id.get(species_id, {})
	var tile := _house_tile_for(species_id)
	var record := {
		"id": "pet-%06d" % serial,
		"serial": serial,
		"species": species_id,
		"name": _species_name(species_id),
		"owner": owner,
		"owner_role": owner_role,
		"intelligence": String(species.get("intelligence", "normal")),
		"colour": String(species.get("colour", "vanguard")),
		"shape": String(species.get("shape", "dog")),
		"loyalty": clampi(loyalty, 0, _max_loyalty()),
		"bond": clampi(bond, 0, _max_bond()),
		"state": "home",
		"map": house_map,
		"x": tile.x,
		"y": tile.y,
		"away_seconds": 0.0,
		"time_with": 0.0,
		"time_acc": 0.0,
		"time_hour": -1,
		"time_hour_loyalty": 0,
		"time_hour_bond": 0,
		"time_gain_loyalty": 0,
		"time_gain_bond": 0,
		"created_at": now,
	}
	var list: Array = state.get("list", [])
	list.append(record)
	state["list"] = list
	return record


func _find_pet(state: Dictionary, pet_id: String) -> Dictionary:
	for raw: Variant in state.get("list", []):
		if typeof(raw) == TYPE_DICTIONARY and String((raw as Dictionary).get("id", "")) == pet_id:
			return raw
	return {}


func _at_house(map_id: String, tile: Vector2i) -> bool:
	if map_id != house_map:
		return false
	return absi(tile.x - house_tile.x) + absi(tile.y - house_tile.y) <= house_radius


func _wander_after(record: Dictionary) -> float:
	var cfg: Dictionary = _tuning("stray")
	var base := maxf(1.0, float(cfg.get("wander_after_seconds", 60.0)))
	var low := int(_tuning("loyalty").get("low_loyalty_below", 30))
	var high := int(_tuning("loyalty").get("high_loyalty_at", 70))
	if int(record.get("loyalty", 0)) < low:
		return base * 0.5
	if int(record.get("loyalty", 0)) >= high:
		return base * 1.5
	return base


func _stray_after() -> float:
	return maxf(1.0, float(_tuning("stray").get("stray_after_seconds", 180.0)))


## Advances every pet in the party. While the owner is away the stray timer
## grows and the pet goes from home to wandering to strayed. While the owner
## is online and near the pet on the same map, a pet at home or wandering
## gains a small amount of loyalty and bond from the server clock, up to the
## hourly cap for that pet. A strayed pet or a pet on another map gains
## nothing. Returns true when any record changed.
func advance_pets(
	party: Dictionary,
	online_roles: Dictionary,
	delta: float,
	now := 0.0,
	owner_places: Dictionary = {},
	env_state: Dictionary = {}
) -> bool:
	if delta <= 0.0 or typeof(party) != TYPE_DICTIONARY:
		return false
	var changed := false
	var chars: Variant = party.get("characters", {})
	if typeof(chars) != TYPE_DICTIONARY:
		return false
	var tt := _tuning("time_together")
	var step_seconds := maxf(1.0, float(tt.get("seconds_per_step", 30.0)))
	var loyalty_step := maxi(1, int(tt.get("loyalty_per_step", 1)))
	var bond_step := maxi(1, int(tt.get("bond_per_step", 1)))
	var max_l_hour := maxi(0, int(tt.get("max_loyalty_per_hour", 4)))
	var max_b_hour := maxi(0, int(tt.get("max_bond_per_hour", 2)))
	var near_tiles := maxi(0, int(tt.get("near_tiles", 3)))
	var hour_index := int(floor(now / 3600.0))
	var hybrid_rules = _hybrid_rules()
	for raw_role: Variant in chars:
		var role := String(raw_role)
		var raw_char: Variant = (chars as Dictionary)[raw_role]
		if typeof(raw_char) != TYPE_DICTIONARY:
			continue
		var character: Dictionary = raw_char
		if not character.has(STATE_FIELD):
			continue
		var state := ensure_state(character)
		var owner_online := bool(online_roles.get(role, false)) or bool(online_roles.get(String(role), false))
		for raw_rec: Variant in state.get("list", []):
			if typeof(raw_rec) != TYPE_DICTIONARY:
				continue
			var record: Dictionary = raw_rec
			var species_id := String(record.get("species", ""))
			if not species_by_id.has(species_id):
				continue
			var intel := _intel_of(species_id)
			var pet_step_seconds := step_seconds
			if hybrid_rules != null and hybrid_rules.is_hybrid_record(record):
				pet_step_seconds = maxf(1.0, hybrid_rules.speed_step_seconds(record, step_seconds))
			if owner_online:
				if bool(record.get("threat_noticed", false)) or not String(record.get("threat_action", "")).is_empty():
					_clear_threat(record)
					changed = true
				var pet_state := String(record.get("state", "home"))
				if pet_state == "strayed":
					continue
				if pet_state == "wandering":
					record["state"] = "home"
					var tile := _house_tile_for(species_id)
					record["x"] = tile.x
					record["y"] = tile.y
					record["away_seconds"] = 0.0
					pet_state = "home"
					changed = true
				elif float(record.get("away_seconds", 0.0)) > 0.0:
					record["away_seconds"] = 0.0
					record["away_loss_acc"] = 0.0
					changed = true
				var raw_place: Variant = owner_places.get(role, {}) if typeof(owner_places) == TYPE_DICTIONARY else {}
				var place: Dictionary = raw_place if typeof(raw_place) == TYPE_DICTIONARY else {}
				var owner_map := String(place.get("map", house_map))
				var owner_x := int(place.get("x", house_tile.x))
				var owner_y := int(place.get("y", house_tile.y))
				var pet_map := String(record.get("map", house_map))
				var gap := absi(owner_x - int(record.get("x", house_tile.x))) + absi(owner_y - int(record.get("y", house_tile.y)))
				var together := owner_map == pet_map and gap <= near_tiles and (pet_state == "home" or pet_state == "wandering")
				if not together:
					continue
				record["time_with"] = float(record.get("time_with", 0.0)) + delta
				if int(record.get("time_hour", -1)) != hour_index:
					record["time_hour"] = hour_index
					record["time_hour_loyalty"] = 0
					record["time_hour_bond"] = 0
				record["time_acc"] = float(record.get("time_acc", 0.0)) + delta
				while float(record.get("time_acc", 0.0)) >= pet_step_seconds:
					record["time_acc"] = float(record.get("time_acc", 0.0)) - pet_step_seconds
					var l_gain := maxi(1, int(round(float(loyalty_step) * float(intel.get("loyalty_step_percent", 100)) / 100.0)))
					var b_gain := maxi(1, int(round(float(bond_step) * float(intel.get("bond_step_percent", 100)) / 100.0)))
					var room_l := maxi(0, max_l_hour - int(record.get("time_hour_loyalty", 0)))
					var room_b := maxi(0, max_b_hour - int(record.get("time_hour_bond", 0)))
					var old_l := int(record.get("loyalty", 0))
					var old_b := int(record.get("bond", 0))
					record["loyalty"] = mini(_max_loyalty(), old_l + mini(l_gain, room_l))
					record["bond"] = mini(_max_bond(), old_b + mini(b_gain, room_b))
					var got_l := int(record["loyalty"]) - old_l
					var got_b := int(record["bond"]) - old_b
					record["time_hour_loyalty"] = int(record.get("time_hour_loyalty", 0)) + got_l
					record["time_hour_bond"] = int(record.get("time_hour_bond", 0)) + got_b
					if got_l > 0 or got_b > 0:
						record["time_gain_loyalty"] = got_l
						record["time_gain_bond"] = got_b
						changed = true
					var no_more_l := int(record["loyalty"]) >= _max_loyalty() or room_l <= 0
					var no_more_b := int(record["bond"]) >= _max_bond() or room_b <= 0
					if no_more_l and no_more_b:
						record["time_acc"] = 0.0
						break
			else:
				record["away_seconds"] = float(record.get("away_seconds", 0.0)) + delta
				var away_every := maxf(1.0, float(_tuning("loyalty").get("away_loyalty_loss_every_seconds", 60.0)))
				var away_loss := maxi(1, int(_tuning("loyalty").get("away_loyalty_loss", 1)))
				record["away_loss_acc"] = float(record.get("away_loss_acc", 0.0)) + delta
				while float(record.get("away_loss_acc", 0.0)) >= away_every:
					record["away_loss_acc"] = float(record.get("away_loss_acc", 0.0)) - away_every
					var before_away_l := int(record.get("loyalty", 0))
					record["loyalty"] = maxi(0, before_away_l - away_loss)
					if int(record["loyalty"]) != before_away_l:
						changed = true
				if hybrid_rules != null and hybrid_rules.is_hybrid_record(record):
					var threat: Dictionary = hybrid_rules.focus_threat_choice(record, env_state)
					if (
						not threat.is_empty()
						and not bool(record.get("threat_noticed", false))
						and float(record["away_seconds"]) >= float(threat.get("notice_seconds", 0.0))
					):
						record["threat_noticed"] = true
						record["threat_band"] = String(threat.get("band", "low"))
						record["threat_action"] = String(threat.get("action", "ignore"))
						record["threat_chance"] = int(threat.get("chance", 0))
						record["threat_notice_seconds"] = float(threat.get("notice_seconds", 0.0))
						record["threat_line"] = hybrid_rules.threat_line(threat)
						changed = true
						if String(record["threat_action"]) == "flee" and String(record.get("state", "home")) == "home":
							record["state"] = "wandering"
							var flee_tile := wander_tile if _tile_ok(wander_tile) else _clamp_tile(house_tile + Vector2i(2, 3))
							record["x"] = flee_tile.x
							record["y"] = flee_tile.y
				var current := String(record.get("state", "home"))
				var fighting: bool = (
					hybrid_rules != null
					and hybrid_rules.is_hybrid_record(record)
					and String(record.get("threat_action", "")) == "fight"
				)
				if current == "home" and float(record["away_seconds"]) >= _wander_after(record) and not fighting:
					record["state"] = "wandering"
					var somewhere := wander_tile if _tile_ok(wander_tile) else _clamp_tile(house_tile + Vector2i(2, 3))
					record["x"] = somewhere.x
					record["y"] = somewhere.y
					changed = true
				if current != "strayed" and float(record["away_seconds"]) >= _stray_after() and not fighting:
					record["state"] = "strayed"
					var far := stray_tile if _tile_ok(stray_tile) else _clamp_tile(house_tile + Vector2i(5, 5))
					record["x"] = far.x
					record["y"] = far.y
					changed = true
	return changed


## Feeds one of your own pets at the pet house. Loyalty and bond grow from the
## feed data. A strayed pet must be caught before it can be fed again.
func _clear_threat(record: Dictionary) -> void:
	for key: String in ["threat_noticed", "threat_band", "threat_action", "threat_chance", "threat_notice_seconds", "threat_line"]:
		record.erase(key)


func feed_pet(character: Dictionary, pet_id: String, map_id: String, tile: Vector2i, now: float) -> Dictionary:
	var state := ensure_state(character)
	if String(pet_id).is_empty():
		for raw: Variant in state.get("list", []):
			if typeof(raw) == TYPE_DICTIONARY:
				pet_id = String((raw as Dictionary).get("id", ""))
				break
	if String(pet_id).is_empty():
		return _refuse(_line("no_pet_line", "You have no pet here to feed."))
	var record := _find_pet(state, pet_id)
	if record.is_empty():
		return _refuse(_line("no_pet_line", "You have no pet here to feed."))
	if not _at_house(map_id, tile):
		return _refuse(_line("too_far_line", "You are too far from the pet house to feed it."))
	if String(record.get("state", "home")) == "strayed":
		return _refuse(_line("strayed_line", "Your pet has strayed too far to feed. Catch it first."))
	if int(record.get("loyalty", 0)) >= _max_loyalty() and int(record.get("bond", 0)) >= _max_bond():
		return _refuse(_line("max_line", "Your pet is already full and content."))
	var cfg: Dictionary = _tuning("feed")
	var species_id := String(record.get("species", ""))
	var intel := _intel_of(species_id)
	var l_gain := maxi(1, int(round(float(cfg.get("loyalty_gain", 8)) * float(intel.get("loyalty_step_percent", 100)) / 100.0)))
	var b_gain := maxi(1, int(round(float(cfg.get("bond_gain", 3)) * float(intel.get("bond_step_percent", 100)) / 100.0)))
	var hybrid_rules = _hybrid_rules()
	if hybrid_rules != null and hybrid_rules.is_hybrid_record(record):
		var gains: Dictionary = hybrid_rules.appetite_feed_gains(record, l_gain, b_gain)
		l_gain = int(gains.get("loyalty", l_gain))
		b_gain = int(gains.get("bond", b_gain)) + hybrid_rules.new_trait_feed_bond_bonus(record)
	record["loyalty"] = mini(_max_loyalty(), int(record.get("loyalty", 0)) + l_gain)
	record["bond"] = mini(_max_bond(), int(record.get("bond", 0)) + b_gain)
	var line := _line("feed_line", "You feed your pet. Its loyalty grows.")
	return {
		"ok": true,
		"refused": false,
		"changed": true,
		"line": line,
		"pet_id": pet_id,
		"loyalty": int(record["loyalty"]),
		"bond": int(record["bond"]),
		"loyalty_word": _word_for("loyalty", int(record["loyalty"])),
		"bond_word": _word_for("bond", int(record["bond"])),
	}


## A blow lands on one of your pets. Loyalty and bond drop by the hit tuning.
## A pet that is hit loses trust even while it is away or strayed.
func hit_pet(character: Dictionary, pet_id: String, now := 0.0, hits := 1) -> Dictionary:
	var state := ensure_state(character)
	var record := _find_pet(state, pet_id)
	if record.is_empty():
		return _refuse(_line("no_such_pet_line", "No such pet."))
	var count := maxi(1, hits)
	var cfg: Dictionary = _tuning("loyalty")
	var l_loss := maxi(1, int(cfg.get("hit_loyalty_loss", 10)) * count)
	var b_loss := maxi(0, int(cfg.get("hit_bond_loss", 6)) * count)
	var hybrid_rules = _hybrid_rules()
	if hybrid_rules != null and hybrid_rules.is_hybrid_record(record):
		var losses: Dictionary = hybrid_rules.hardiness_hit_losses(record, l_loss, b_loss)
		l_loss = int(losses.get("loyalty", l_loss))
		b_loss = int(losses.get("bond", b_loss))
	var old_l := int(record.get("loyalty", 0))
	var old_b := int(record.get("bond", 0))
	record["loyalty"] = maxi(0, old_l - l_loss)
	record["bond"] = maxi(0, old_b - b_loss)
	return {
		"ok": true,
		"refused": false,
		"changed": int(record["loyalty"]) != old_l or int(record["bond"]) != old_b,
		"line": _line("hit_loss_line", "Your pet flinches from the blow and trusts you less."),
		"pet_id": pet_id,
		"loyalty": int(record["loyalty"]),
		"bond": int(record["bond"]),
		"loyalty_word": _word_for("loyalty", int(record["loyalty"])),
		"bond_word": _word_for("bond", int(record["bond"])),
	}


## Spends quiet time with one of your own pets at the pet house. Raises loyalty,
## bond and the pet skill by use. Returns an action result.
func spend_time(character: Dictionary, pet_id: String, map_id: String, tile: Vector2i, now: float) -> Dictionary:
	var state := ensure_state(character)
	var record := _find_pet(state, pet_id)
	if record.is_empty():
		return _refuse(_line("time_no_pet_line", "You have no pet here to spend time with."))
	if not _at_house(map_id, tile):
		return _refuse(_line("too_far_house_line", "You are too far from the pet house."))
	if String(record.get("state", "home")) == "strayed":
		return _refuse(_line("not_strayed_line", "This pet has wandered too far."))
	if int(record.get("loyalty", 0)) >= _max_loyalty() and int(record.get("bond", 0)) >= _max_bond():
		return _refuse(_line("max_line", "Your pet could not be more loyal or closer to you."))
	var species_id := String(record.get("species", ""))
	var intel := _intel_of(species_id)
	var cfg: Dictionary = _tuning("loyalty")
	var l_step := maxi(1, int(round(float(cfg.get("loyalty_per_step", 2)) * float(intel.get("loyalty_step_percent", 100)) / 100.0)))
	var b_step := maxi(1, int(round(float(cfg.get("bond_per_step", 1)) * float(intel.get("bond_step_percent", 100)) / 100.0)))
	record["loyalty"] = mini(_max_loyalty(), int(record.get("loyalty", 0)) + l_step)
	record["bond"] = mini(_max_bond(), int(record.get("bond", 0)) + b_step)
	record["time_with"] = float(record.get("time_with", 0.0)) + float(cfg.get("time_action_seconds", 20.0))
	var before_level := int(_skill_info(state).get("level", 1))
	var skill_result := _skill_use(state)
	var line := _line("time_line", "You spend quiet time with your pet. Its loyalty and bond grow.")
	if bool(skill_result.get("level_up", false)):
		line += " " + _skill_line(state)
	return {
		"ok": true,
		"refused": false,
		"changed": true,
		"line": line,
		"pet_id": pet_id,
		"loyalty": int(record["loyalty"]),
		"bond": int(record["bond"]),
		"level_up": int(skill_result.get("level", 1)) > before_level,
	}


## Calls one of your own pets back to the pet house from wandering or strayed.
func call_pet(character: Dictionary, pet_id: String, now: float, actor_role := "") -> Dictionary:
	var state := ensure_state(character)
	if String(pet_id).is_empty():
		for raw: Variant in state.get("list", []):
			if typeof(raw) == TYPE_DICTIONARY and String((raw as Dictionary).get("state", "home")) != "home":
				pet_id = String((raw as Dictionary).get("id", ""))
				break
	if String(pet_id).is_empty():
		return _refuse(_line("call_no_pet_line", "You have no pet to call back."))
	var record := _find_pet(state, pet_id)
	if record.is_empty():
		return _refuse(_line("call_no_pet_line", "You have no pet to call back."))
	if String(record.get("state", "home")) == "home":
		return _refuse(_line("already_home_line", "Your pet is already at the pet house."))
	var cost := maxi(0, int(_tuning("loyalty").get("call_loyalty_cost", 5)))
	var hybrid_rules = _hybrid_rules()
	if hybrid_rules != null and hybrid_rules.is_hybrid_record(record):
		cost = hybrid_rules.call_loyalty_cost(record, actor_role, cost)
	record["loyalty"] = maxi(0, int(record.get("loyalty", 0)) - cost)
	record["state"] = "home"
	record["away_seconds"] = 0.0
	record["time_acc"] = 0.0
	var tile := _house_tile_for(String(record.get("species", "")))
	record["x"] = tile.x
	record["y"] = tile.y
	return {
		"ok": true,
		"refused": false,
		"changed": true,
		"line": _line("call_line", "You call your pet back. It returns to the pet house.") + " " + String(record.get("name", "")),
		"pet_id": pet_id,
		"loyalty_cost": cost,
	}


## One taming step for a wild creature at the pet house. The creature's
## intelligence tier comes from creatures.json; its tier rule picks the allowed
## approaches, the plain refusal reason and any high-skill gate. Each approach
## has its own difficulty, chance bonus, trust risk and familiar bond factor.
## The server owns the gate, trust loss, wait and roll. Returns an action result.
func tame(character: Dictionary, map_id: String, tile: Vector2i, species_id: String, approach: String, now: float, actor_name := "", actor_role := "", hybrid: Dictionary = {}, familiar_id := "") -> Dictionary:
	var state := ensure_state(character)
	if not species_by_id.has(species_id):
		return _refuse(_line("no_such_species_line", "No such creature."))
	if map_id != house_map:
		return _refuse(_line("not_at_house_line", "The pet house is not here."))
	if not _at_house(map_id, tile):
		return _refuse(_line("too_far_house_line", "You are too far from the pet house."))
	var intel := _intel_of(species_id)
	var creature_tier := _creature_tier_of(species_id)
	if creature_tier.is_empty():
		return _refuse(_line("no_such_species_line", "No such creature."))
	var tier_id := String(creature_tier.get("id", intel.get("id", "")))
	var tier_rule: Dictionary = tier_rules_by_id.get(tier_id, {})
	if tier_rule.is_empty():
		return _refuse(_line("wrong_approach_line", "That approach will not tame this creature."))
	var raw_approach := String(approach)
	if raw_approach.strip_edges().is_empty():
		return _refuse(_taming_line("unknown_approach_line", "That is not a taming approach."))
	var approach_id := _resolve_tame_approach(raw_approach, tier_id)
	if approach_id.is_empty():
		return _refuse(_wrong_approach_line(raw_approach, tier_id, tier_rule))
	var allowed: Variant = tier_rule.get("allowed", [])
	if typeof(allowed) != TYPE_ARRAY or not (allowed as Array).has(approach_id):
		return _refuse(_wrong_approach_line(approach_id, tier_id, tier_rule))
	var gate_exempt := gate_exempt_approaches.has(raw_approach)
	if not gate_exempt:
		var req_skill := maxi(0, int(tier_rule.get("required_taming_level", 0)))
		var req_aw := maxi(0, int(tier_rule.get("required_awareness_level", 0)))
		var taming_level := int(_skill_info(state).get("level", 1))
		var awareness_level := _awareness_level(character)
		var gate_ok := true
		if req_skill > 0 and req_aw > 0:
			gate_ok = taming_level >= req_skill or awareness_level >= req_aw
		elif req_skill > 0:
			gate_ok = taming_level >= req_skill
		elif req_aw > 0:
			gate_ok = awareness_level >= req_aw
		if not gate_ok:
			return _refuse(_gate_refusal_line(approach_id, tier_id))
	var tuning := _tame_tuning()
	var familiar_bonus := 0
	if not String(familiar_id).is_empty():
		var familiar := _find_pet(state, familiar_id)
		if familiar.is_empty():
			return _refuse(_taming_line("familiar_missing_line", "That familiar pet is not yours."))
		if String(familiar.get("state", "home")) != "home":
			return _refuse(_taming_line("familiar_home_line", "Your familiar pet must be at home in the pet house."))
		var divisor := maxi(1, int(tuning.get("bond_chance_divisor", 10)))
		var max_bonus := maxi(0, int(tuning.get("max_bond_chance_bonus", 20)))
		var factor := float((approaches_by_id.get(approach_id, {}) as Dictionary).get("bond_bonus_per_point", 1))
		familiar_bonus = mini(max_bonus, int(floor(float(familiar.get("bond", 0)) / float(divisor) * factor)))
	var taming_cfg_tame: Dictionary = _tuning("tame")
	var taming: Dictionary = state.get("taming", {})
	var entry: Dictionary = taming.get(species_id, {"steps": 0, "trust": 0, "ready_at": 0.0})
	if now < float(entry.get("ready_at", 0.0)):
		return _refuse(_line("wait_line", "Give the creature time before the next step."))
	var step_seconds := maxf(0.0, float(intel.get("tame_step_seconds", 10.0)))
	var maker_match := not hybrid.is_empty() and not actor_role.is_empty() and actor_role == String(hybrid.get("maker_role", ""))
	var maker_bonus := int(hybrid.get("maker_tame_chance_bonus", 0)) if maker_match else 0
	var app_row: Dictionary = approaches_by_id.get(approach_id, {})
	var chance := _clamp_chance(
		int(intel.get("tame_chance_base", 50))
		+ _skill_chance_bonus(state, int(taming_cfg_tame.get("skill_per_level", 6)))
		- maxi(0, int(creature_tier.get("tame_difficulty", intel.get("tame_difficulty", 1))) - 1) * int(taming_cfg_tame.get("difficulty_per_rank", 7))
		+ int(entry.get("trust", 0)) / 10
		+ maker_bonus
		+ int(app_row.get("chance_bonus", 0))
		- maxi(0, int(app_row.get("difficulty", 1))) * maxi(0, int(tuning.get("difficulty_chance_penalty", 0)))
		+ familiar_bonus,
		int(taming_cfg_tame.get("chance_min", 10)),
		int(taming_cfg_tame.get("chance_max", 92))
	)
	var passed := _roll(chance)
	var step_reduction := int(hybrid.get("maker_tame_step_reduction", 0)) if maker_match else 0
	var success_steps := maxi(1, int(intel.get("tame_steps", 1)) - step_reduction)
	if passed:
		entry["steps"] = mini(success_steps, int(entry.get("steps", 0)) + 1)
		entry["trust"] = mini(100, int(entry.get("trust", 0)) + int(taming_cfg_tame.get("trust_gain", 10)))
		entry["ready_at"] = now + step_seconds
		var line := _line("tame_step_line", "The creature accepts one more step.")
		if int(entry["steps"]) >= success_steps:
			var loyalty_cfg: Dictionary = _tuning("loyalty")
			var holder := actor_name if not actor_name.is_empty() else String(character.get("name", ""))
			var record := _new_pet(
				state,
				species_id,
				holder,
				actor_role if not actor_role.is_empty() else String(character.get("role", "")),
				now,
				int(loyalty_cfg.get("start_loyalty", 20)),
				int(loyalty_cfg.get("start_bond", 8))
			)
			record["loyalty"] = mini(_max_loyalty(), int(record["loyalty"]) + int(entry.get("trust", 0)) / 10)
			taming.erase(species_id)
			state["taming"] = taming
			var skill_result := _skill_use(state)
			return {
				"ok": true,
				"refused": false,
				"changed": true,
				"line": _line("tame_success_line", "The creature accepts you.") + " " + String(record.get("name", "")),
				"pet_id": String(record.get("id", "")),
				"species": species_id,
				"approach": approach_id,
				"tamed": true,
				"chance": chance,
				"familiar_bonus": familiar_bonus,
				"maker": maker_match,
				"steps_needed": success_steps,
				"skill_line": _skill_line(state),
				"level_up": bool(skill_result.get("level_up", false)),
			}
		taming[species_id] = entry
		state["taming"] = taming
		return {
			"ok": true,
			"refused": false,
			"changed": true,
			"line": line,
			"species": species_id,
			"approach": approach_id,
			"steps": int(entry.get("steps", 0)),
			"steps_needed": success_steps,
			"trust": int(entry.get("trust", 0)),
			"ready_in": step_seconds,
			"chance": chance,
			"familiar_bonus": familiar_bonus,
			"maker": maker_match,
		}
	var failure_wait := maxf(step_seconds, maxf(0.0, float(tuning.get("failure_wait_seconds", 0.0))))
	var loss_multiplier := maxf(0.0, float(app_row.get("risk_trust_loss_multiplier", 1.0)))
	var trust_loss := maxi(1, int(round(float(maxi(0, int(intel.get("tame_trust_loss", 5)))) * loss_multiplier)))
	entry["trust"] = maxi(0, int(entry.get("trust", 0)) - trust_loss)
	entry["ready_at"] = now + failure_wait
	taming[species_id] = entry
	state["taming"] = taming
	return {
		"ok": false,
		"refused": false,
		"changed": true,
		"line": _line("tame_fail_line", "The creature pulls away and loses some trust."),
		"species": species_id,
		"approach": approach_id,
		"steps": int(entry.get("steps", 0)),
		"steps_needed": success_steps,
		"trust": int(entry.get("trust", 0)),
		"trust_lost": trust_loss,
		"ready_in": failure_wait,
		"chance": chance,
		"familiar_bonus": familiar_bonus,
		"maker": maker_match,
	}


## Captures a wild creature at the pet house with the approach its intelligence
## rank calls for: worn down, calm or the other capture strategies. Returns an
## action result.
func capture_wild(character: Dictionary, map_id: String, tile: Vector2i, species_id: String, approach: String, now: float, actor_name := "", actor_role := "") -> Dictionary:
	var state := ensure_state(character)
	if not species_by_id.has(species_id):
		return _refuse(_line("no_such_species_line", "No such creature."))
	if map_id != house_map:
		return _refuse(_line("not_at_house_line", "The pet house is not here."))
	if not _at_house(map_id, tile):
		return _refuse(_line("too_far_house_line", "You are too far from the pet house."))
	var intel := _intel_of(species_id)
	var needed := String(intel.get("capture_approach", ""))
	if approach != needed:
		return _refuse(_line("wrong_capture_approach_line", "This creature must be worn down or calmed first."))
	var cfg: Dictionary = _tuning("capture")
	var chance := _clamp_chance(
		int(cfg.get("chance_base", 55))
		+ _skill_chance_bonus(state, int(cfg.get("skill_per_level", 6)))
		- maxi(0, int(intel.get("rank", 1)) - 1) * int(cfg.get("difficulty_per_rank", 7)),
		int(cfg.get("chance_min", 15)),
		int(cfg.get("chance_max", 90))
	)
	if not _roll(chance):
		return {
			"ok": false,
			"refused": false,
			"changed": false,
			"line": _line("capture_fail_line", "The pet dodges your hands and stays loose."),
			"species": species_id,
			"chance": chance,
		}
	var loyalty_cfg: Dictionary = _tuning("loyalty")
	var holder := actor_name if not actor_name.is_empty() else String(character.get("name", ""))
	var record := _new_pet(
		state,
		species_id,
		holder,
		actor_role if not actor_role.is_empty() else String(character.get("role", "")),
		now,
		int(loyalty_cfg.get("start_loyalty", 20)) / 2,
		int(loyalty_cfg.get("start_bond", 8)) / 2
	)
	var skill_result := _skill_use(state)
	return {
		"ok": true,
		"refused": false,
		"changed": true,
		"line": _line("capture_step_line", "The creature calms in your hands.") + " " + String(record.get("name", "")),
		"pet_id": String(record.get("id", "")),
		"species": species_id,
		"captured": true,
		"chance": chance,
		"skill_line": _skill_line(state),
		"level_up": bool(skill_result.get("level_up", false)),
	}


## Checks whether a strayed pet can be caught by this actor right now. Returns
## an empty string when the catch may go ahead, or one plain refusal line.
func catch_refusal(
	party: Dictionary, actor_role: String, map_id: String, tile: Vector2i, pet_id: String, online_roles: Dictionary
) -> String:
	var found := _find_pet_anywhere(party, pet_id)
	if found.is_empty():
		return _line("no_such_pet_line", "No such pet.")
	var owner_role := String(found.get("owner_role", ""))
	if owner_role == actor_role:
		return _line("own_pet_line", "That is your own pet.")
	if bool(online_roles.get(owner_role, false)):
		return _line("owner_present_line", "The owner is here and calls the pet back.")
	var record: Dictionary = found.get("record", {})
	if String(record.get("state", "home")) != "strayed":
		return _line("not_strayed_line", "This pet has not strayed far enough to catch.")
	if String(record.get("map", house_map)) != map_id:
		return _line("wrong_map_line", "The stray is not on this map.")
	var radius := maxi(0, int(_tuning("stray").get("capture_radius", 2)))
	var gap := absi(tile.x - int(record.get("x", 0))) + absi(tile.y - int(record.get("y", 0)))
	if gap > radius:
		return _line("too_far_line", "You are too far from the stray to catch it.")
	return ""


func _find_pet_anywhere(party: Dictionary, pet_id: String) -> Dictionary:
	if String(pet_id).is_empty() or typeof(party) != TYPE_DICTIONARY:
		return {}
	var chars: Variant = party.get("characters", {})
	if typeof(chars) != TYPE_DICTIONARY:
		return {}
	for raw_role: Variant in chars:
		var role := String(raw_role)
		var raw_char: Variant = (chars as Dictionary)[raw_role]
		if typeof(raw_char) != TYPE_DICTIONARY:
			continue
		var state := ensure_state(raw_char)
		for raw_rec: Variant in state.get("list", []):
			if typeof(raw_rec) == TYPE_DICTIONARY and String((raw_rec as Dictionary).get("id", "")) == pet_id:
				return {"role": role, "owner_role": role, "character": raw_char, "state": state, "record": raw_rec}
	return {}


## Catches another player's strayed pet. The actor must be close and quiet, on
## the same map, and the owner must be away. Success transfers the pet to the
## actor and writes a plain journal line for the old owner. Returns an action
## result.
func catch_stray(
	party: Dictionary,
	actor_character: Dictionary,
	actor_role: String,
	actor_name: String,
	map_id: String,
	tile: Vector2i,
	pet_id: String,
	approach: String,
	now: float,
	online_roles: Dictionary
) -> Dictionary:
	var found := _find_pet_anywhere(party, pet_id)
	if found.is_empty():
		return _refuse(_line("no_such_pet_line", "No such pet."))
	var owner_character: Dictionary = found.get("character", {})
	var old_state: Dictionary = found.get("state", {})
	var record: Dictionary = found.get("record", {})
	var owner_role := String(found.get("role", ""))
	if owner_role == actor_role:
		return _refuse(_line("own_pet_line", "That is your own pet."))
	if bool(online_roles.get(owner_role, false)):
		return _refuse(_line("owner_present_line", "The owner is here and calls the pet back."))
	var refusal := catch_refusal(party, actor_role, map_id, tile, pet_id, online_roles)
	if not refusal.is_empty():
		return _refuse(refusal)
	var species_id := String(record.get("species", ""))
	var intel := _intel_of(species_id)
	var needed := String(intel.get("catch_approach", "quiet"))
	if approach != needed:
		return _refuse(_line("wrong_catch_approach_line", "A stray is caught only when you are close and quiet."))
	var cfg: Dictionary = _tuning("capture")
	var state := ensure_state(actor_character)
	var chance := _clamp_chance(
		int(cfg.get("chance_base", 55))
		+ _skill_chance_bonus(state, int(cfg.get("skill_per_level", 6)))
		- maxi(0, int(intel.get("rank", 1)) - 1) * int(cfg.get("difficulty_per_rank", 7)),
		int(cfg.get("chance_min", 15)),
		int(cfg.get("chance_max", 90))
	)
	var hybrid_rules = _hybrid_rules()
	if hybrid_rules != null and hybrid_rules.is_hybrid_record(record):
		chance = hybrid_rules.strength_catch_chance(record, chance)
	if not _roll(chance):
		return {
			"ok": false,
			"refused": false,
			"changed": false,
			"line": _line("catch_fail_line", "The stray slips away into the brush."),
			"pet_id": pet_id,
			"chance": chance,
		}
	# Move the pet from the old owner to the actor.
	var old_list: Array = []
	for raw: Variant in old_state.get("list", []):
		if typeof(raw) == TYPE_DICTIONARY and String((raw as Dictionary).get("id", "")) == pet_id:
			continue
		old_list.append(raw)
	old_state["list"] = old_list
	var old_owner_name := String(record.get("owner", ""))
	var pet_name := String(record.get("name", ""))
	var stray_cfg: Dictionary = _tuning("stray")
	var new_record := _new_pet(
		state,
		species_id,
		actor_name,
		actor_role,
		now,
		int(stray_cfg.get("capture_loyalty_start", 10)),
		int(stray_cfg.get("capture_bond_start", 4))
	)
	new_record["name"] = pet_name
	var journal_line := (
		String(pet_name)
		+ ": "
		+ _line("capture_changed_owner_line", "Your pet was caught by another player and now lives with them.")
		+ " ("
		+ actor_name
		+ ")"
	)
	var journal: Array = owner_character.get("journal", [])
	if typeof(journal) != TYPE_ARRAY:
		journal = []
	journal.append(
		{
			"act": journal_line,
			"became": String(pet_name) + " now lives with " + actor_name,
			"kind": "pet",
			"id": String(new_record.get("id", "")),
		}
	)
	owner_character["journal"] = journal
	var skill_result := _skill_use(state)
	return {
		"ok": true,
		"refused": false,
		"changed": true,
		"line": _line("catch_success_line", "You catch the stray and bring it into your care.") + " " + pet_name,
		"pet_id": String(new_record.get("id", "")),
		"old_pet_id": pet_id,
		"old_owner": old_owner_name,
		"old_owner_role": owner_role,
		"new_owner": actor_name,
		"old_owner_line": journal_line,
		"chance": chance,
		"skill_line": _skill_line(state),
		"level_up": bool(skill_result.get("level_up", false)),
	}


func _clamp_chance(value: int, low: int, high: int) -> int:
	return clampi(value, low, high)


func _refuse(line: String) -> Dictionary:
	return {
		"ok": false,
		"refused": true,
		"changed": false,
		"line": line,
		"refusal": line,
		"capture_refusal": line,
	}


## Builds the pets view for the panel and the 3D world. It lists the actor's
## pets and every other pet in the party, the pet house, the species with their
## intelligence rank and strategies, the tame progress, and a plain refusal
## line when a capture cannot work.
func build_view(
	party: Dictionary,
	character: Dictionary,
	actor_role: String,
	map_id: String,
	tile: Vector2i,
	now: float,
	online_roles: Dictionary = {}
) -> Dictionary:
	var state := ensure_state(character)
	var pet_rows: Array = []
	var mine: Array = []
	var strays: Array = []
	var my_species: Dictionary = {}
	var all_pets: Array = []
	var chars: Variant = party.get("characters", {}) if typeof(party) == TYPE_DICTIONARY else {}
	if typeof(chars) == TYPE_DICTIONARY:
		for raw_role: Variant in chars:
			var role := String(raw_role)
			var raw_char: Variant = (chars as Dictionary)[raw_role]
			if typeof(raw_char) != TYPE_DICTIONARY:
				continue
			var char_state := ensure_state(raw_char)
			for raw_rec: Variant in char_state.get("list", []):
				if typeof(raw_rec) != TYPE_DICTIONARY:
					continue
				var rec: Dictionary = raw_rec
				var species_id := String(rec.get("species", ""))
				if role == actor_role and species_by_id.has(species_id):
					my_species[species_id] = true
				var species: Dictionary = species_by_id.get(species_id, {})
				var intel := _intel_of(species_id)
				var row := _pet_row(rec, role, actor_role, species, intel, map_id, tile, online_roles)
				all_pets.append(row)
				if bool(row.get("mine", false)):
					pet_rows.append(row)
					mine.append(row)
	var capture_targets: Array = []
	var first_refusal := ""
	for row_v: Variant in all_pets:
		var row: Dictionary = row_v
		if bool(row.get("mine", false)):
			continue
		var pet_id := String(row.get("id", ""))
		var refusal := catch_refusal(party, actor_role, map_id, tile, pet_id, online_roles)
		row["catch_refusal"] = refusal
		row["can_catch"] = refusal.is_empty()
		row["refusal"] = refusal
		if first_refusal.is_empty():
			first_refusal = refusal
		if String(row.get("state", "home")) == "strayed":
			capture_targets.append(row)
	var capture_refusal := first_refusal
	if capture_targets.is_empty():
		capture_refusal = _line("no_stray_line", "No strayed pet is nearby to catch.")
	var species_rows: Array = []
	var taming: Dictionary = state.get("taming", {}) if typeof(state.get("taming", {})) == TYPE_DICTIONARY else {}
	for sid: String in species_order:
		var sp: Dictionary = species_by_id[sid]
		var intel := _intel_of(sid)
		var tier_id := String(sp.get("intelligence", ""))
		var tier_rule: Dictionary = tier_rules_by_id.get(tier_id, {})
		var allowed_ids: Array = tier_rule.get("allowed", []) if typeof(tier_rule.get("allowed", [])) == TYPE_ARRAY else []
		var allowed_names: Array = []
		for aid_v: Variant in allowed_ids:
			allowed_names.append(_approach_display_name(String(aid_v)))
		var trow: Dictionary = taming.get(sid, {}) if typeof(taming.get(sid, {})) == TYPE_DICTIONARY else {}
		var steps_needed := maxi(1, int(intel.get("tame_steps", 1)))
		var ready_in := maxf(0.0, float(trow.get("ready_at", 0.0)) - now)
		species_rows.append(
			{
				"id": sid,
				"name": _species_name(sid),
				"intelligence": String(sp.get("intelligence", "")),
				"intelligence_name": display_name(String(intel.get("name", ""))),
				"rank": int(intel.get("rank", 1)),
				"behaviour": display_name(String(intel.get("behaviour", ""))),
				"colour": String(sp.get("colour", "vanguard")),
				"shape": String(sp.get("shape", "dog")),
				"tame_difficulty": int(intel.get("tame_difficulty", 1)),
				"capture_difficulty": int(intel.get("capture_difficulty", 1)),
				"tame_approach": String(intel.get("tame_approach", "")),
				"tame_approach_name": display_name(String((strategies_by_id.get(String(intel.get("tame_approach", "")), {}) as Dictionary).get("name", ""))),
				"tame_allowed_approaches": allowed_ids,
				"tame_allowed_names": ", ".join(allowed_names),
				"tame_tier_reason": display_name(String(tier_rule.get("reason", ""))),
				"tame_gate_taming": int(tier_rule.get("required_taming_level", 0)),
				"tame_gate_awareness": int(tier_rule.get("required_awareness_level", 0)),
				"capture_approach": String(intel.get("capture_approach", "")),
				"capture_approach_name": display_name(String((strategies_by_id.get(String(intel.get("capture_approach", "")), {}) as Dictionary).get("name", ""))),
				"catch_approach": String(intel.get("catch_approach", "")),
				"catch_approach_name": display_name(String((strategies_by_id.get(String(intel.get("catch_approach", "")), {}) as Dictionary).get("name", ""))),
				"tame_steps": steps_needed,
				"tame_step_seconds": float(intel.get("tame_step_seconds", 10.0)),
				"owned": my_species.has(sid),
				"tame_steps_done": int(trow.get("steps", 0)),
				"tame_trust": int(trow.get("trust", 0)),
				"tame_ready_in": ready_in,
			}
		)
	var strategy_rows: Array = []
	for sid: String in strategy_order:
		var st: Dictionary = strategies_by_id[sid]
		strategy_rows.append(
			{
				"id": sid,
				"name": display_name(String(st.get("name", sid))),
				"line": String(st.get("line", "")),
			}
		)
	var approach_rows: Array = []
	for aid: String in approach_order:
		var app: Dictionary = approaches_by_id[aid]
		approach_rows.append(
			{
				"id": aid,
				"name": display_name(String(app.get("name", aid))),
				"line": display_name(String(app.get("line", ""))),
				"good_for": display_name(String(app.get("good_for", ""))),
				"risk": display_name(String(app.get("risk", ""))),
				"difficulty": int(app.get("difficulty", 1)),
				"chance_bonus": int(app.get("chance_bonus", 0)),
			}
		)
	var house_here := map_id == house_map
	var gap_house := absi(tile.x - house_tile.x) + absi(tile.y - house_tile.y)
	var at_house := house_here and gap_house <= house_radius
	var house_view := {
		"id": String(house.get("id", "")),
		"name": display_name(house_name),
		"map": house_map,
		"x": house_tile.x,
		"y": house_tile.y,
		"radius": house_radius,
		"door_x": door_tile.x,
		"door_y": door_tile.y,
		"pen": _tiles_json(pen_tiles),
		"here": house_here,
		"at_house": at_house,
		"gap": gap_house,
	}
	var alive_lines: Array = []
	for row_v: Variant in mine:
		var row: Dictionary = row_v
		alive_lines.append(
			"%s (%s): loyalty %s, bond %s, %s"
			% [
				String(row.get("name", "")),
				String(row.get("intelligence_name", "")),
				String(row.get("loyalty_word", "")),
				String(row.get("bond_word", "")),
				String(row.get("state_word", "")),
			]
		)
	var text_lines: Array = []
	text_lines.append(display_name(house_name) + ": " + ("here" if at_house else "not here"))
	text_lines.append(_skill_line(state))
	for raw: Variant in alive_lines:
		text_lines.append(String(raw))
	if not mine.is_empty():
		text_lines.append(capture_refusal)
	var low_cfg: Dictionary = _tuning("loyalty")
	return {
		"house": house_view,
		"skill": _skill_line(state),
		"skill_id": skill_id,
		"skill_name": display_name(skill_name),
		"pets": pet_rows,
		"all_pets": all_pets,
		"strays": capture_targets,
		"species": species_rows,
		"strategies": strategy_rows,
		"taming_approaches": approach_rows,
		"capture": {
			"targets": capture_targets,
			"can_catch": first_refusal.is_empty() and not capture_targets.is_empty(),
			"refusal": capture_refusal,
			"target_refusal": first_refusal,
		},
		"tune": {
			"wander_after_seconds": float(_tuning("stray").get("wander_after_seconds", 60.0)),
			"stray_after_seconds": _stray_after(),
			"capture_radius": int(_tuning("stray").get("capture_radius", 2)),
			"low_loyalty_below": int(low_cfg.get("low_loyalty_below", 30)),
			"high_loyalty_at": int(low_cfg.get("high_loyalty_at", 70)),
			"max_loyalty": _max_loyalty(),
			"max_bond": _max_bond(),
		},
		"lines": alive_lines,
		"text": "\n".join(text_lines),
		"refusal": capture_refusal if not capture_targets.is_empty() else "",
	}


func _pet_row(
	record: Dictionary,
	owner_role: String,
	actor_role: String,
	species: Dictionary,
	intel: Dictionary,
	map_id: String,
	tile: Vector2i,
	online_roles: Dictionary
) -> Dictionary:
	var state_name := String(record.get("state", "home"))
	var mine := owner_role == actor_role
	var owner_online := bool(online_roles.get(owner_role, false))
	var gap_house := absi(int(record.get("x", 0)) - house_tile.x) + absi(int(record.get("y", 0)) - house_tile.y)
	var gain_l := int(record.get("time_gain_loyalty", 0))
	var gain_b := int(record.get("time_gain_bond", 0))
	var time_together_line := ""
	if gain_l > 0 or gain_b > 0:
		var raw_gain_line := _line("time_together_line", "PLACEHOLDER: Time together: loyalty up %d, bond up %d.")
		if raw_gain_line.find("%d") >= 0:
			time_together_line = display_name(raw_gain_line % [gain_l, gain_b])
		else:
			time_together_line = display_name(raw_gain_line)
	return {
		"id": String(record.get("id", "")),
		"name": String(record.get("name", _species_name(String(record.get("species", ""))))),
		"species": String(record.get("species", "")),
		"species_name": _species_name(String(record.get("species", ""))),
		"intelligence": String(record.get("intelligence", species.get("intelligence", "normal"))),
		"intelligence_name": display_name(String(intel.get("name", ""))),
		"rank": int(intel.get("rank", 1)),
		"colour": String(record.get("colour", species.get("colour", "vanguard"))),
		"shape": String(record.get("shape", species.get("shape", "dog"))),
		"owner": String(record.get("owner", "")),
		"owner_role": owner_role,
		"owner_online": owner_online,
		"mine": mine,
		"loyalty": int(record.get("loyalty", 0)),
		"bond": int(record.get("bond", 0)),
		"loyalty_word": _word_for("loyalty", int(record.get("loyalty", 0))),
		"bond_word": _word_for("bond", int(record.get("bond", 0))),
		"loyalty_line": "Loyalty: %s (%d)" % [_word_for("loyalty", int(record.get("loyalty", 0))), int(record.get("loyalty", 0))],
		"bond_line": "Bond: %s (%d)" % [_word_for("bond", int(record.get("bond", 0))), int(record.get("bond", 0))],
		"state": state_name,
		"state_word": _state_word(state_name),
		"state_line": _state_word(state_name),
		"away_seconds": roundf(float(record.get("away_seconds", 0.0)) * 10.0) / 10.0,
		"time_with": roundf(float(record.get("time_with", 0.0)) * 10.0) / 10.0,
		"map": String(record.get("map", house_map)),
		"x": int(record.get("x", house_tile.x)),
		"y": int(record.get("y", house_tile.y)),
		"house_gap": gap_house,
		"near_house": mine and map_id == house_map and gap_house <= house_radius,
		"time_gain_loyalty": gain_l,
		"time_gain_bond": gain_b,
		"time_together_line": time_together_line,
		"threat_line": String(record.get("threat_line", "")),
		"threat_action": String(record.get("threat_action", "")),
		"threat_band": String(record.get("threat_band", "")),
		"can_catch": false,
		"catch_refusal": "",
	}


func _tiles_json(tiles: Array) -> Array:
	var out: Array = []
	for raw: Variant in tiles:
		var tile: Vector2i = raw
		out.append({"x": tile.x, "y": tile.y})
	return out


## View rows for the 3D world: every pet in the party at its server tile.
func world_pets(view: Dictionary) -> Array:
	var out: Array = []
	var raw: Variant = view.get("all_pets", [])
	if typeof(raw) != TYPE_ARRAY:
		return out
	for item: Variant in raw:
		if typeof(item) == TYPE_DICTIONARY:
			out.append(item)
	return out
