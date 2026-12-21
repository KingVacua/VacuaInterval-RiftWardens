extends RefCounted
## The role-playing rules: stats, checks, health, items and experience.
##
## Story text never lives here. These functions hold only the numbers a chapter
## plays with: three stats, one six-sided die, health, items and experience.
## Bad data returns a line in "error" and never crashes the game.
##
## A party is a plain Dictionary, so the host can send it to every player as
## JSON. Nothing here knows about a scene, a node or the network.

const Skills := preload("res://rpg/skills.gd")
const STATS := ["might", "wits", "nerve"]
const DIE := 6
const HEALTH_MAX := 10
const HEALTH_START := 8
const RAISE_COST := 3
const ROLES_PATH := "res://rpg/characters.json"
const ITEMS_PATH := "res://rpg/items.json"
const SAVE_PATH := "user://rpg_save.json"
const LOG_LINES := 5


## The roles in the data file. An empty list when the file cannot be read.
static func load_roles(path := ROLES_PATH) -> Array:
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		return []
	var data: Variant = JSON.parse_string(text)
	if typeof(data) != TYPE_DICTIONARY:
		return []
	var out: Array = []
	for role: Variant in data.get("roles", []):
		if typeof(role) == TYPE_DICTIONARY and not String(role.get("id", "")).is_empty():
			out.append(role)
	return out


## The items in the data file, by id. An empty Dictionary when the file cannot be read.
static func load_items(path := ITEMS_PATH) -> Dictionary:
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		return {}
	var data: Variant = JSON.parse_string(text)
	if typeof(data) != TYPE_DICTIONARY:
		return {}
	var out := {}
	for item: Variant in data.get("items", []):
		if typeof(item) == TYPE_DICTIONARY and not String(item.get("id", "")).is_empty():
			out[String(item["id"])] = item
	return out


static func role_by_id(roles: Array, role_id: String) -> Dictionary:
	for role: Dictionary in roles:
		if String(role.get("id", "")) == role_id:
			return role
	return {}


static func start_health() -> int:
	return HEALTH_START


## A new party for one chapter. `saved` is the file from the last run.
static func new_party(role_ids: Array, roles: Array, saved: Dictionary) -> Dictionary:
	var party := {
		"roles": [],
		"stats": {},
		"health": {},
		"items": [],
		"experience": int(saved.get("experience", 0)),
		"total_experience": int(saved.get("total", 0)),
		"raises": {},
		"rested": false,
		"used_items": [],
		"used_roles": [],
		"turn": 0,
		"check_bonus": {},
		"save_path": SAVE_PATH,
		"log": [],
		"characters": {},
		"pool": [],
		"discoveries": [],
	}
	var raises: Dictionary = saved.get("raises", {})
	party["raises"] = raises.duplicate(true)
	var characters: Variant = saved.get("characters", {})
	if typeof(characters) == TYPE_DICTIONARY:
		party["characters"] = characters.duplicate(true)
	for role_id: String in role_ids:
		var role := role_by_id(roles, role_id)
		if role.is_empty() or party["roles"].has(role_id):
			continue
		party["roles"].append(role_id)
		var stats: Dictionary = {}
		var role_stats: Dictionary = role.get("stats", {})
		for stat: String in STATS:
			stats[stat] = int(role_stats.get(stat, 0)) + int(raises.get(role_id, {}).get(stat, 0))
		party["stats"][role_id] = stats
		party["health"][role_id] = start_health()
		party["raises"][role_id] = {}
		for stat: String in STATS:
			party["raises"][role_id][stat] = int(raises.get(role_id, {}).get(stat, 0))
	return party


## The role whose turn it is. Empty when the party has no role.
static func current_role(party: Dictionary) -> String:
	var ids: Array = party.get("roles", [])
	if ids.is_empty():
		return ""
	return String(ids[int(party.get("turn", 0)) % ids.size()])


## The roles that may roll this check. The role whose turn it is always may. In
## a two-role party, a role that has not rolled yet may roll instead, so the
## player picks, and the log says which role and stat were used.
static func can_roll_with(party: Dictionary) -> Array:
	var ids: Array = party.get("roles", [])
	var used: Array = party.get("used_roles", [])
	var out: Array = []
	var turn := current_role(party)
	if not turn.is_empty():
		out.append(turn)
	for role_id: String in ids:
		if role_id != turn and not used.has(role_id):
			out.append(role_id)
	return out


static func stat_of(party: Dictionary, role_id: String, stat: String) -> int:
	var stats: Dictionary = party.get("stats", {}).get(role_id, {})
	return int(stats.get(stat, 0))


static func health_of(party: Dictionary, role_id: String) -> int:
	return int(party.get("health", {}).get(role_id, 0))


## The bonus waiting for the next check of this stat. 0 when none matches.
static func item_bonus(party: Dictionary, stat: String) -> int:
	var bonus: Dictionary = party.get("check_bonus", {})
	if String(bonus.get("stat", "")) == stat:
		return int(bonus.get("amount", 0))
	return 0


## One check: the stat, one six-sided die, the item bonus, the skill bonus and
## any penalty, against the target. Pass `die` to force a roll; leave it out to
## roll one. The skill bonus is the skill level minus one. The penalty is 2 when
## the check asks for a level the player does not have.
static func roll_check(
	party: Dictionary, role_id: String, check: Dictionary, die := -1, skill_bonus := 0, penalty := 0
) -> Dictionary:
	var stat := String(check.get("stat", ""))
	if not STATS.has(stat):
		return {"error": 'the check names stat "' + stat + '", which is not might, wits or nerve'}
	if not party.get("stats", {}).has(role_id):
		return {"error": 'the check names role "' + role_id + '", which is not in the party'}
	if die < 1 or die > DIE:
		die = randi_range(1, DIE)
	var stat_value := stat_of(party, role_id, stat)
	var bonus := item_bonus(party, stat)
	var total := stat_value + die + bonus + skill_bonus - penalty
	return {
		"role": role_id,
		"stat": stat,
		"die": die,
		"stat_value": stat_value,
		"bonus": bonus,
		"skill": String(check.get("skill", "")),
		"skill_bonus": skill_bonus,
		"penalty": penalty,
		"total": total,
		"target": int(check.get("target", 0)),
		"pass": total >= int(check.get("target", 0)),
		"pass_beat": String(check.get("pass", "")),
		"fail_beat": String(check.get("fail", "")),
	}


## What the player reads after a roll: the die, the stat, the bonus and the target.
static func check_line(result: Dictionary) -> String:
	var line := (
		"%s rolls %s: die %d + %d"
		% [
			String(result["role"]),
			String(result["stat"]),
			int(result["die"]),
			int(result["stat_value"])
		]
	)
	if int(result["bonus"]) != 0:
		line += " + item %d" % int(result["bonus"])
	if int(result.get("skill_bonus", 0)) != 0:
		line += " + skill %d" % int(result["skill_bonus"])
	if int(result.get("penalty", 0)) != 0:
		line += " - %d (level too low)" % int(result["penalty"])
	line += (
		" = %d against %d. %s."
		% [int(result["total"]), int(result["target"]), "Pass" if bool(result["pass"]) else "Fail"]
	)
	return line


static func clamp_health(value: int) -> int:
	return clampi(value, 0, HEALTH_MAX)


static func damage(party: Dictionary, role_id: String, amount: int) -> int:
	var health: Dictionary = party.get("health", {})
	health[role_id] = clamp_health(health_of(party, role_id) - amount)
	party["health"] = health
	return int(health[role_id])


static func heal(party: Dictionary, role_id: String, amount: int) -> int:
	return damage(party, role_id, -amount)


## Rest gives health back once per chapter. The second call changes nothing.
static func rest(party: Dictionary, amount: int) -> Dictionary:
	if bool(party.get("rested", false)):
		var line := "Rest was already used this chapter, so nothing is given back."
		add_log(party, line)
		return {"ok": false, "line": line}
	party["rested"] = true
	var given := 0
	for role_id: String in party.get("roles", []):
		var before := health_of(party, role_id)
		heal(party, role_id, amount)
		given = maxi(given, health_of(party, role_id) - before)
	var answer := "Rest: +%d health, once this chapter." % given
	add_log(party, answer)
	return {"ok": true, "line": answer}


static func give_item(party: Dictionary, item_id: String) -> void:
	if item_id.is_empty():
		return
	if not party.get("items", []).has(item_id):
		party["items"].append(item_id)
	add_log(party, "Item gained: " + item_id + ".")


static func take_item(party: Dictionary, item_id: String) -> void:
	if item_id.is_empty():
		return
	if party.get("items", []).has(item_id):
		party["items"].erase(item_id)
		add_log(party, "Item taken: " + item_id + ".")
		return
	add_log(party, "Item " + item_id + " is not held, so nothing was taken.")


## A player uses one item per chapter. A health item heals the acting role. A
## bonus item waits for the next check of its stat.
static func use_item(
	party: Dictionary, items: Dictionary, item_id: String, role_id: String
) -> Dictionary:
	var used: Array = party.get("used_items", [])
	if not used.is_empty():
		var done: String = "One item per chapter. " + String(used[0]) + " was already used."
		add_log(party, done)
		return {"ok": false, "line": done}
	if not party.get("items", []).has(item_id):
		var missing := "The party does not hold " + item_id + "."
		add_log(party, missing)
		return {"ok": false, "line": missing}
	if not items.has(item_id):
		var unknown := "There is no item called " + item_id + "."
		add_log(party, unknown)
		return {"ok": false, "line": unknown}
	var item: Dictionary = items[item_id]
	party["items"].erase(item_id)
	used.append(item_id)
	party["used_items"] = used
	var line := "Used " + item_id + "."
	var health := int(item.get("health", 0))
	if health > 0:
		heal(party, role_id, health)
		line += " Health is now %d of %d." % [health_of(party, role_id), HEALTH_MAX]
	var bonus: Dictionary = item.get("bonus", {})
	if not String(bonus.get("stat", "")).is_empty():
		party["check_bonus"] = {
			"stat": String(bonus["stat"]),
			"amount": int(bonus.get("amount", 0)),
			"item": item_id,
		}
		line += " +%d to the next %s check." % [int(bonus.get("amount", 0)), String(bonus["stat"])]
	add_log(party, line)
	return {"ok": true, "line": line}


## A finished chapter gives points, and the total is saved for the next run.
static func award(party: Dictionary, points: int) -> int:
	party["experience"] = int(party.get("experience", 0)) + points
	party["total_experience"] = int(party.get("total_experience", 0)) + points
	write_save(party)
	add_log(party, "Experience: +" + str(points) + ". " + str(party["experience"]) + " to spend.")
	return int(party["experience"])


## Three points raise one stat by one. The player picks the stat.
static func raise_stat(party: Dictionary, role_id: String, stat: String) -> Dictionary:
	if not STATS.has(stat):
		return {"ok": false, "line": 'A stat is might, wits or nerve, not "' + stat + '".'}
	if not party.get("stats", {}).has(role_id):
		return {"ok": false, "line": "The party has no role " + role_id + "."}
	if int(party.get("experience", 0)) < RAISE_COST:
		return {
			"ok": false,
			"line":
			(
				"A raise costs %d points. The party has %d."
				% [RAISE_COST, int(party.get("experience", 0))]
			)
		}
	party["experience"] = int(party["experience"]) - RAISE_COST
	party["stats"][role_id][stat] = int(party["stats"][role_id][stat]) + 1
	party["raises"][role_id][stat] = int(party["raises"].get(role_id, {}).get(stat, 0)) + 1
	write_save(party)
	var line := (
		"%s %s is now %d. %d points left."
		% [role_id, stat, int(party["stats"][role_id][stat]), int(party["experience"])]
	)
	add_log(party, line)
	return {"ok": true, "line": line}


static func add_log(party: Dictionary, line: String) -> void:
	var log: Array = party.get("log", [])
	log.append(_plain_level_line(line))
	while log.size() > LOG_LINES:
		log.pop_front()
	party["log"] = log


## Turns the old level line into one plain line with the next uses, so every
## place that logs a risen skill shows the same words to the player.
static func _plain_level_line(line: String) -> String:
	var marker := " is now level "
	var at := line.find(marker)
	if at <= 0 or not line.ends_with("."):
		return line
	var name := line.substr(0, at)
	var level_text := line.substr(at + marker.length(), line.length() - at - marker.length() - 1)
	if not level_text.is_valid_int():
		return line
	var level := int(level_text)
	var rules: Dictionary = Skills.load_rules()
	var cap := int(rules.get("level_cap", 5))
	if level >= cap:
		return "%s: level %d (top level)" % [name, level]
	var next_at: int = Skills.next_at_for_level(level, rules)
	if next_at <= 0:
		return line
	return "%s: level %d (next at %d uses)" % [name, level, next_at]


## The saved totals from the last run. Defaults when the file is missing or bad.
static func read_save(path := SAVE_PATH) -> Dictionary:
	var empty := {"experience": 0, "total": 0, "raises": {}}
	if not FileAccess.file_exists(path):
		return empty
	var text := FileAccess.get_file_as_string(path)
	var data: Variant = JSON.parse_string(text)
	if typeof(data) != TYPE_DICTIONARY:
		return empty
	return data


static func write_save(party: Dictionary) -> bool:
	var path := String(party.get("save_path", SAVE_PATH))
	var data := {
		"experience": int(party.get("experience", 0)),
		"total": int(party.get("total_experience", 0)),
		"raises": party.get("raises", {}),
		"characters": party.get("characters", {}),
	}
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(data, "  "))
	file.close()
	return true
