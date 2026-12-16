extends RefCounted
## Fight skills that rise by use. See progress/skills.json for the names, the
## one plain line that raises each skill, and the whole experience curve.
##
## A character keeps its fight skills in the same plain Dictionary that holds
## its other saved fields, under "progress_skills":
## {"striking": {"level": 1, "experience": 0}, ...}.
## The curve lives only in the JSON file, so Jermont can change any number there
## without touching this script. Rising never falls, and the top level is 60.

const PATH := "res://progress/skills.json"
const FIELD := "progress_skills"


static func load_config(path := PATH) -> Dictionary:
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		return {}
	var data: Variant = JSON.parse_string(text)
	if typeof(data) != TYPE_DICTIONARY:
		return {}
	return data


static func _cfg(config: Dictionary) -> Dictionary:
	if not config.is_empty():
		return config
	return load_config()


static func entries(config := {}) -> Array:
	var cfg := _cfg(config)
	var raw: Variant = cfg.get("skills", [])
	if typeof(raw) != TYPE_ARRAY:
		return []
	var out: Array = []
	for entry: Variant in raw:
		if (
			typeof(entry) == TYPE_DICTIONARY
			and not String((entry as Dictionary).get("id", "")).is_empty()
		):
			out.append(entry)
	return out


static func entry_of(id: String, config := {}) -> Dictionary:
	for entry: Dictionary in entries(config):
		if String(entry.get("id", "")) == id:
			return entry
	return {}


static func min_level(config := {}) -> int:
	return maxi(1, int(_cfg(config).get("level_min", 1)))


static func max_level(config := {}) -> int:
	return maxi(min_level(config), int(_cfg(config).get("level_max", 60)))


## The experience needed for each level step, in order. The curve is read from
## the JSON file only and is never written into this script.
static func curve(config := {}) -> Array:
	var raw: Variant = _cfg(config).get("experience_to_next", [])
	if typeof(raw) != TYPE_ARRAY:
		return []
	var out: Array = []
	for value: Variant in raw:
		out.append(maxi(1, int(value)))
	return out


static func experience_per_action(config := {}) -> int:
	return maxi(1, int(_cfg(config).get("experience_per_action", 1)))


## Experience needed from this level to the next. Zero at the top level.
static func need_for(level: int, config := {}) -> int:
	var cfg := _cfg(config)
	if level < min_level(cfg) or level >= max_level(cfg):
		return 0
	var levels := curve(cfg)
	var index := level - min_level(cfg)
	if index < 0 or index >= levels.size():
		return 0
	return int(levels[index])


static func new_state(config := {}) -> Dictionary:
	var cfg := _cfg(config)
	var out: Dictionary = {}
	for entry: Dictionary in entries(cfg):
		out[String(entry.get("id", ""))] = {"level": min_level(cfg), "experience": 0}
	return out


static func _normalize_state(raw: Variant, cfg: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	var low := min_level(cfg)
	var high := max_level(cfg)
	for entry: Dictionary in entries(cfg):
		var id := String(entry.get("id", ""))
		var level := low
		var experience := 0
		if typeof(raw) == TYPE_DICTIONARY and (raw as Dictionary).has(id):
			var saved: Variant = (raw as Dictionary)[id]
			if typeof(saved) == TYPE_DICTIONARY:
				var row: Dictionary = saved
				level = clampi(int(row.get("level", low)), low, high)
				experience = maxi(0, int(row.get("experience", 0)))
		if level >= high:
			level = high
			experience = 0
		else:
			var need := need_for(level, cfg)
			if need > 0:
				experience = clampi(experience, 0, need - 1)
			else:
				experience = 0
		out[id] = {"level": level, "experience": experience}
	return out


## The full fight-skill state of a character or fighter. A missing field or an
## old save gives all three skills at level 1 with 0 experience.
static func skills_of(holder: Dictionary, config := {}) -> Dictionary:
	var cfg := _cfg(config)
	var raw: Variant = holder.get(FIELD, {})
	return _normalize_state(raw, cfg)


static func level_in(state: Dictionary, id: String, config := {}) -> int:
	var cfg := _cfg(config)
	var row: Variant = state.get(id, {})
	var level := min_level(cfg)
	if typeof(row) == TYPE_DICTIONARY:
		level = int((row as Dictionary).get("level", level))
	return clampi(level, min_level(cfg), max_level(cfg))


static func experience_in(state: Dictionary, id: String, config := {}) -> int:
	var cfg := _cfg(config)
	var row: Variant = state.get(id, {})
	if typeof(row) != TYPE_DICTIONARY:
		return 0
	var level := level_in(state, id, cfg)
	if level >= max_level(cfg):
		return 0
	var need := need_for(level, cfg)
	return clampi(maxi(0, int((row as Dictionary).get("experience", 0))), 0, maxi(0, need - 1))


static func level_of(holder: Dictionary, id: String, config := {}) -> int:
	var cfg := _cfg(config)
	return level_in(skills_of(holder, cfg), id, cfg)


static func experience_of(holder: Dictionary, id: String, config := {}) -> int:
	var cfg := _cfg(config)
	return experience_in(skills_of(holder, cfg), id, cfg)


## What one level adds to the skill's effect: one less than the level.
static func bonus_in(state: Dictionary, id: String, config := {}) -> int:
	var cfg := _cfg(config)
	return maxi(0, level_in(state, id, cfg) - min_level(cfg))


static func bonus_of(holder: Dictionary, id: String, config := {}) -> int:
	var cfg := _cfg(config)
	return bonus_in(skills_of(holder, cfg), id, cfg)


static func to_next_in(state: Dictionary, id: String, config := {}) -> int:
	var cfg := _cfg(config)
	var level := level_in(state, id, cfg)
	var need := need_for(level, cfg)
	if need <= 0:
		return 0
	return maxi(0, need - experience_in(state, id, cfg))


static func to_next(holder: Dictionary, id: String, config := {}) -> int:
	var cfg := _cfg(config)
	return to_next_in(skills_of(holder, cfg), id, cfg)


static func level_line(name: String, level: int) -> String:
	return "%s is now level %d." % [name, level]


## Adds experience to one skill and returns what changed. A level opens when
## the saved experience reaches the curve number for that level. One action
## raises at most one level with the default amount of 1.
static func award(holder: Dictionary, id: String, amount := -1, config := {}) -> Dictionary:
	var cfg := _cfg(config)
	var add := experience_per_action(cfg) if amount < 0 else amount
	var state := skills_of(holder, cfg)
	if not state.has(id) or add <= 0:
		return {
			"ok": false,
			"id": id,
			"changed": false,
			"rose": false,
			"level": level_in(state, id, cfg),
			"before_level": level_in(state, id, cfg),
			"experience": experience_in(state, id, cfg),
			"to_next": to_next_in(state, id, cfg),
			"lines": [],
			"line": "",
		}
	var entry := entry_of(id, cfg)
	var name := String(entry.get("name", id))
	var row: Dictionary = (state[id] as Dictionary).duplicate(true)
	var before_level := int(row.get("level", min_level(cfg)))
	var before_experience := int(row.get("experience", 0))
	var level := before_level
	var experience := before_experience + add
	var lines: Array = []
	var high := max_level(cfg)
	while level < high:
		var need := need_for(level, cfg)
		if need <= 0 or experience < need:
			break
		experience -= need
		level += 1
		lines.append(level_line(name, level))
	if level >= high:
		level = high
		experience = 0
	row["level"] = level
	row["experience"] = experience
	state[id] = row
	holder[FIELD] = state
	var changed := level != before_level or experience != before_experience
	return {
		"ok": true,
		"id": id,
		"name": name,
		"changed": changed,
		"rose": level > before_level,
		"level": level,
		"before_level": before_level,
		"experience": experience,
		"to_next": to_next_in(state, id, cfg),
		"lines": lines,
		"line": String(lines[lines.size() - 1]) if not lines.is_empty() else "",
	}


## Writes the earned fight-skill state back into a saved character.
static func commit(character: Dictionary, state: Dictionary, config := {}) -> void:
	character[FIELD] = _normalize_state(state, _cfg(config))


static func public_state(holder: Dictionary, config := {}) -> Dictionary:
	var cfg := _cfg(config)
	var state := skills_of(holder, cfg)
	var out: Dictionary = {}
	for entry: Dictionary in entries(cfg):
		var id := String(entry.get("id", ""))
		var level := level_in(state, id, cfg)
		var experience := experience_in(state, id, cfg)
		out[id] = {
			"id": id,
			"name": String(entry.get("name", id)),
			"level_min": min_level(cfg),
			"level_max": max_level(cfg),
			"level": level,
			"experience": experience,
			"to_next": to_next_in(state, id, cfg),
			"raises": String(entry.get("raises", "")),
		}
	return out


static func status_line(holder: Dictionary, config := {}) -> String:
	var state := public_state(holder, config)
	var bits: Array = []
	for id: Variant in state:
		var row: Dictionary = state[id]
		var tail := (
			"top"
			if int(row.get("level", 1)) >= int(row.get("level_max", 60))
			else "%d to go" % int(row.get("to_next", 0))
		)
		bits.append(
			"%s level %d (%s)" % [String(row.get("name", id)), int(row.get("level", 1)), tail]
		)
	if bits.is_empty():
		return ""
	return "PLACEHOLDER: Skills: " + ", ".join(PackedStringArray(bits)) + "."
