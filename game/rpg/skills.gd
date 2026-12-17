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

const PATH := "res://rpg/skills.json"
const BODIES := ["body", "hands", "head", "voice", "odd"]
const CAPS := [4, 10, 20, 35, 60]
const MAX_LEVEL := 5
## A check above the player's level may still be tried, at this penalty.
const PENALTY := 2
const RISE_ACT := "PLACEHOLDER: You kept at it."


## The entries in the data file, by id. Empty when the file cannot be read.
static func load_skills(path := PATH) -> Dictionary:
	var data := _read(path)
	var out := {}
	for entry: Variant in data.get("skills", []):
		if typeof(entry) == TYPE_DICTIONARY and not String(entry.get("id", "")).is_empty():
			out[String(entry["id"])] = entry
	return out


static func _read(path: String) -> Dictionary:
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		return {}
	var data: Variant = JSON.parse_string(text)
	if typeof(data) != TYPE_DICTIONARY:
		return {}
	return data


## The skills one tag raises. A tag with no skill returns an empty list.
static func for_tag(skills: Dictionary, tag: String) -> Array:
	var out: Array = []
	for id: String in skills:
		if String(skills[id].get("tag", "")) == tag:
			out.append(id)
	return out


static func caps_of(skills: Dictionary, id: String) -> Array:
	var caps: Variant = skills.get(id, {}).get("cap", CAPS)
	if typeof(caps) != TYPE_ARRAY or caps.is_empty():
		return CAPS
	return caps


## Level 1 at 0 uses. Each cap passed opens one level, up to 5.
static func level_for(uses: int, caps: Array = CAPS) -> int:
	var level := 1
	for cap: Variant in caps:
		if uses >= int(cap):
			level += 1
	return mini(level, MAX_LEVEL)


static func uses_of(character: Dictionary, id: String) -> int:
	return int(character.get("skills", {}).get(id, {}).get("uses", 0))


static func stored_level(character: Dictionary, id: String) -> int:
	return int(character.get("skills", {}).get(id, {}).get("level", 1))


## The level from the uses, never below the level already saved.
static func level_of(character: Dictionary, id: String, skills := {}) -> int:
	var caps: Array = caps_of(skills, id) if not skills.is_empty() else CAPS
	return maxi(stored_level(character, id), level_for(uses_of(character, id), caps))


## Uses still needed for the next level. 0 at level 5.
static func to_next(character: Dictionary, id: String, skills := {}) -> int:
	var caps: Array = caps_of(skills, id) if not skills.is_empty() else CAPS
	var level := level_of(character, id, skills)
	if level >= MAX_LEVEL:
		return 0
	return maxi(0, int(caps[level - 1]) - uses_of(character, id))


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
	var table: Dictionary = character.get("skills", {})
	var row: Dictionary = table.get(id, {"uses": 0, "level": 1})
	var caps := caps_of(skills, id)
	var before := maxi(int(row.get("level", 1)), level_for(int(row.get("uses", 0)), caps))
	var uses := int(row.get("uses", 0)) + 1
	var level := maxi(before, level_for(uses, caps))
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


## What a level adds to a roll: one less than the level.
static func bonus(character: Dictionary, id: String, skills := {}) -> int:
	return level_of(character, id, skills) - 1


## True when the check asks for a level the character does not have.
static func short_of(character: Dictionary, id: String, need: int, skills := {}) -> bool:
	return level_of(character, id, skills) < need


## One plain line for the sheet: name, level, uses to the next level.
static func line(character: Dictionary, skills: Dictionary, id: String) -> String:
	var name := String(skills.get(id, {}).get("name", id))
	var level := level_of(character, id, skills)
	var left := to_next(character, id, skills)
	var tail := "top" if left == 0 else str(left) + " to go"
	return name + ": level " + str(level) + ", " + tail
