extends RefCounted
## Skills rise by use, from the same tags the method already counts.
##
## The skill count is kept apart from the hidden weight table on purpose.
## Weight answers "what is this character becoming?" and decides what the
## method offers. Skill use answers "what has this character done?" and decides
## the level. One never moves the other: an offer cannot raise a skill, and a
## skill cannot open an offer. The two numbers also move at different speeds:
## weight decays at chapter end, and a skill level never falls.
##
## A character is a plain Dictionary. Skills live in it as
## {"<id>": {"uses": n, "level": l}}, so the host sends them with the rest.
## All level and bonus numbers live in rpg/skill_rules.json.

const PATH := "res://rpg/skills.json"
const RULES_PATH := "res://rpg/skill_rules.json"
const BODIES := ["body", "hands", "head", "voice", "odd"]
## A check above the player's level may still be tried, at this penalty.
const PENALTY := 2
const RISE_ACT := "PLACEHOLDER: You kept at it."

static var _rules_cache: Dictionary = {}


## The entries in the data file, by id. Empty when the file cannot be read.
static func load_skills(path := PATH) -> Dictionary:
	var data := _read(path)
	var out := {}
	for entry: Variant in data.get("skills", []):
		if typeof(entry) == TYPE_DICTIONARY and not String(entry.get("id", "")).is_empty():
			out[String(entry["id"])] = entry
	return out


## The growth rules. The numbers live only in the JSON file.
static func load_rules(path := RULES_PATH) -> Dictionary:
	if path == RULES_PATH and not _rules_cache.is_empty():
		return _rules_cache.duplicate(true)
	var data := _read(path)
	if path == RULES_PATH and not data.is_empty():
		_rules_cache = data.duplicate(true)
	return data


static func _read(path: String) -> Dictionary:
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		return {}
	var data: Variant = JSON.parse_string(text)
	if typeof(data) != TYPE_DICTIONARY:
		return {}
	return data


static func _resolved_rules(rules: Variant) -> Dictionary:
	if typeof(rules) == TYPE_DICTIONARY and not (rules as Dictionary).is_empty():
		return rules
	return load_rules()


static func _min_level(cfg: Dictionary) -> int:
	return maxi(1, int(cfg.get("level_min", 1)))


static func _cap_level(cfg: Dictionary) -> int:
	return maxi(_min_level(cfg), int(cfg.get("level_cap", 5)))


static func _base_uses(cfg: Dictionary) -> int:
	return maxi(1, int(cfg.get("uses_per_level", 4)))


static func _curve(cfg: Dictionary) -> Array:
	var raw: Variant = cfg.get("growth_curve", [])
	if typeof(raw) != TYPE_ARRAY:
		return []
	var out: Array = []
	for value: Variant in raw:
		out.append(maxi(0, int(value)))
	return out


static func _step_uses(step_index: int, cfg: Dictionary) -> int:
	var curve := _curve(cfg)
	var extra := int(curve[step_index]) if step_index >= 0 and step_index < curve.size() else 0
	return _base_uses(cfg) + extra


## One pure function: a skill's use count becomes its level and its bonus.
## It reads only its arguments and the numbers in rpg/skill_rules.json, with
## no Godot imports, no nodes and no randomness. Same uses always give the
## same answer. The result also carries the uses needed for the next level.
static func level_and_bonus(uses: int, rules := {}) -> Dictionary:
	var cfg := _resolved_rules(rules)
	var low := _min_level(cfg)
	var cap := _cap_level(cfg)
	var bonus_step := int(cfg.get("bonus_per_level", 1))
	var left := maxi(0, uses)
	var level := low
	var next_at := 0
	while level < cap:
		var step := _step_uses(level - low, cfg)
		if left >= step:
			left -= step
			level += 1
		else:
			next_at = maxi(0, uses) + (step - left)
			break
	if level >= cap:
		next_at = 0
	var bonus := maxi(0, level - low) * bonus_step
	return {
		"uses": uses,
		"level": level,
		"bonus": bonus,
		"next_at": next_at,
		"to_next": 0 if next_at <= 0 else maxi(0, next_at - uses),
		"cap": cap,
	}


## The bonus a level adds to a roll or fight percent.
static func bonus_for_level(level: int, rules := {}) -> int:
	var cfg := _resolved_rules(rules)
	var low := _min_level(cfg)
	var cap := _cap_level(cfg)
	var bonus_step := int(cfg.get("bonus_per_level", 1))
	return maxi(0, clampi(level, low, cap) - low) * bonus_step


## Total uses needed to reach the next level from this level. 0 at the cap.
static func next_at_for_level(level: int, rules := {}) -> int:
	var cfg := _resolved_rules(rules)
	var low := _min_level(cfg)
	var cap := _cap_level(cfg)
	if level < low or level >= cap:
		return 0
	var total := 0
	for step_index: int in level - low + 1:
		total += _step_uses(step_index, cfg)
	return total


## The skills one tag raises. A tag with no skill returns an empty list.
static func for_tag(skills: Dictionary, tag: String) -> Array:
	var out: Array = []
	for id: String in skills:
		if String(skills[id].get("tag", "")) == tag:
			out.append(id)
	return out


## Use thresholds derived from the one rules file, for legacy readers.
static func caps_of(_skills: Dictionary = {}, _id: String = "") -> Array:
	var cfg := load_rules()
	var low := _min_level(cfg)
	var cap := _cap_level(cfg)
	var out: Array = []
	var total := 0
	for step_index: int in cap - low:
		total += _step_uses(step_index, cfg)
		out.append(total)
	return out


## Level 1 at 0 uses. Each threshold opens one level, up to the cap.
static func level_for(uses: int, rules := {}) -> int:
	# Old callers may pass a plain cap list; keep that form working.
	if typeof(rules) == TYPE_ARRAY:
		var level := 1
		for cap: Variant in rules:
			if uses >= int(cap):
				level += 1
		return mini(level, 5)
	return int(level_and_bonus(uses, rules).get("level", 1))


static func uses_of(character: Dictionary, id: String) -> int:
	return int(character.get("skills", {}).get(id, {}).get("uses", 0))


static func stored_level(character: Dictionary, id: String) -> int:
	return int(character.get("skills", {}).get(id, {}).get("level", 1))


## The level from the pure function, never below the level already saved and
## never above the cap in skill_rules.json.
static func level_of(character: Dictionary, id: String, _skills := {}) -> int:
	var cfg := load_rules()
	var low := _min_level(cfg)
	var cap := _cap_level(cfg)
	var made: Dictionary = level_and_bonus(uses_of(character, id), cfg)
	var level := maxi(stored_level(character, id), int(made.get("level", low)))
	return clampi(level, low, cap)


## Uses still needed for the next level. 0 at the cap.
static func to_next(character: Dictionary, id: String, skills := {}) -> int:
	var cfg := load_rules()
	var cap := _cap_level(cfg)
	var level := level_of(character, id, skills)
	if level >= cap:
		return 0
	return maxi(0, next_at_for_level(level, cfg) - uses_of(character, id))


## One use on one skill by id. Returns true when the level rose. The work spot
## uses this to raise one named skill through the same row, cap and journal
## rule as the tag path.
static func use_one(character: Dictionary, skills: Dictionary, id: String) -> bool:
	if not skills.has(id):
		return false
	return _add_use(character, skills, id)


## One use on every skill the tag names. Returns the ids that rose a level.
## A tag that names no skill changes nothing and returns an empty list.
static func use(character: Dictionary, skills: Dictionary, tag: String) -> Array:
	var risen: Array = []
	for id: String in for_tag(skills, tag):
		if _add_use(character, skills, id):
			risen.append(id)
	return risen


static func _add_use(character: Dictionary, skills: Dictionary, id: String) -> bool:
	var cfg := load_rules()
	var low := _min_level(cfg)
	var cap := _cap_level(cfg)
	var table: Dictionary = character.get("skills", {})
	var row: Dictionary = table.get(id, {"uses": 0, "level": low})
	var before := level_of(character, id, skills)
	var uses := int(row.get("uses", 0)) + 1
	var raised := int(level_and_bonus(uses, cfg).get("level", low))
	var level := clampi(maxi(before, raised), low, cap)
	table[id] = {"uses": uses, "level": level}
	character["skills"] = table
	if level <= before:
		return false
	(
		character["journal"]
		. append(
			{
				"act": RISE_ACT,
				"became": String(skills[id].get("name", id)) + " (level " + str(level) + ")",
				"kind": "skill",
				"id": id,
			}
		)
	)
	return true


## What a level adds to a roll or fight percent, from the one rules file.
static func bonus(character: Dictionary, id: String, skills := {}) -> int:
	return bonus_for_level(level_of(character, id, skills))


## True when the check asks for a level the character does not have.
static func short_of(character: Dictionary, id: String, need: int, skills := {}) -> bool:
	return level_of(character, id, skills) < need


## The one clear line when a skill levels up in play:
## "Name: level 3 (next at 20 uses)", or "Name: level 5 (top level)".
static func level_up_line(character: Dictionary, skills: Dictionary, id: String) -> String:
	var name := String(skills.get(id, {}).get("name", id))
	var level := level_of(character, id, skills)
	var left := to_next(character, id, skills)
	var tail := "top level"
	if left > 0:
		tail = "next at " + str(uses_of(character, id) + left) + " uses"
	return "%s: level %d (%s)" % [name, level, tail]


## One plain line for the sheet and skill panel: name, level, uses to the
## next level.
static func line(character: Dictionary, skills: Dictionary, id: String) -> String:
	var name := String(skills.get(id, {}).get("name", id))
	var level := level_of(character, id, skills)
	var left := to_next(character, id, skills)
	var tail := "top level" if left == 0 else str(left) + " uses to next level"
	return "%s: level %d (%s)" % [name, level, tail]
