extends RefCounted
## Wild creature discoveries that become part of a character.
##
## A character keeps its own discoveries in its saved character dictionary
## under "discoveries": {"wild creature 1": {"seen": true, "beaten": true,
## "reward": 2}, ...}. A kind is recorded once as seen when the character first
## starts a real fight with it, and once as beaten when the character first
## wins against it. Each first event gives one small reward through the existing
## fight skill experience path in progress/skills.gd. All reward numbers and the
## rewarded skill id live only in progress/discoveries.json, so Jermont can tune
## them without touching this script.

const PATH := "res://progress/discoveries.json"
const FIELD := "discoveries"
const EVENTS := ["seen", "beaten"]
const Progress := preload("res://progress/skills.gd")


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


static func reward_skill(config := {}) -> String:
	return String(_cfg(config).get("reward_skill", ""))


static func first_seen_reward(config := {}) -> int:
	return maxi(0, int(_cfg(config).get("first_seen_reward", 0)))


static func first_win_reward(config := {}) -> int:
	return maxi(0, int(_cfg(config).get("first_win_reward", 0)))


## The most discovery experience one character can earn across all kinds.
## Zero means no cap. The cap number comes from the data file only.
static func reward_cap(config := {}) -> int:
	return maxi(0, int(_cfg(config).get("reward_cap", 0)))


## What is wrong with the data file. An empty list means the file can be used.
static func validate(config: Dictionary, progress_config := {}) -> Array:
	var errors: Array = []
	if config.is_empty():
		errors.append("discovery config is missing or invalid: " + PATH)
		return errors
	if not String(config.get("note", "")).begins_with("PLACEHOLDER:"):
		errors.append("discovery config note is not a placeholder")
	for key: String in ["first_seen_reward", "first_win_reward", "reward_cap"]:
		if not config.has(key) or int(config.get(key, -1)) < 0:
			errors.append("discovery config has a bad " + key)
	var skill := reward_skill(config)
	if skill.is_empty() or Progress.entry_of(skill, progress_config).is_empty():
		errors.append("discovery config reward_skill is not a fight skill: " + skill)
	return errors


## The saved discovery rows of one character, with old or malformed data
## cleaned to plain booleans and a whole reward count.
static func state_of(character: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	var raw: Variant = character.get(FIELD, {})
	if typeof(raw) != TYPE_DICTIONARY:
		return out
	for raw_id: Variant in raw:
		var kind_id := String(raw_id)
		if kind_id.is_empty():
			continue
		var raw_row: Variant = (raw as Dictionary)[raw_id]
		if typeof(raw_row) != TYPE_DICTIONARY:
			continue
		var row: Dictionary = raw_row
		var seen := bool(row.get("seen", false))
		var beaten := bool(row.get("beaten", false))
		var reward := maxi(0, int(row.get("reward", 0)))
		if not seen and not beaten and reward == 0:
			continue
		out[kind_id] = {"seen": seen, "beaten": beaten, "reward": reward}
	return out


## Total discovery experience this character has been given so far.
static func rewarded_total(character: Dictionary) -> int:
	var total := 0
	var state := state_of(character)
	for raw_id: Variant in state:
		total += int((state[raw_id] as Dictionary).get("reward", 0))
	return total


## Records one first meet ("seen") or first win ("beaten") for one kind on one
## character. The first event for a kind records once and gives its reward once;
## a repeated event changes nothing and gives nothing. The reward goes through
## progress/skills.gd only and is capped by reward_cap from the data file.
static func record(
	character: Dictionary, kind_id: String, event: String, config := {}, progress_config := {}
) -> Dictionary:
	if kind_id.is_empty() or not EVENTS.has(event):
		return {"ok": false, "changed": false, "kind": kind_id, "event": event, "reward": 0}
	var cfg := _cfg(config)
	var state := state_of(character)
	var row: Dictionary = state.get(kind_id, {"seen": false, "beaten": false, "reward": 0})
	if bool(row.get(event, false)):
		return {"ok": true, "changed": false, "kind": kind_id, "event": event, "reward": 0}
	var total := 0
	for raw_id: Variant in state:
		total += int((state[raw_id] as Dictionary).get("reward", 0))
	row[event] = true
	var want := first_seen_reward(cfg) if event == "seen" else first_win_reward(cfg)
	var cap := reward_cap(cfg)
	var amount := want
	if cap > 0:
		amount = clampi(want, 0, maxi(0, cap - total))
	var skill := reward_skill(cfg)
	if amount > 0 and not skill.is_empty():
		var award: Dictionary = Progress.award(character, skill, amount, progress_config)
		if not bool(award.get("ok", false)):
			amount = 0
		else:
			row["reward"] = int(row.get("reward", 0)) + amount
	state[kind_id] = row
	character[FIELD] = state
	return {"ok": true, "changed": true, "kind": kind_id, "event": event, "reward": amount}
