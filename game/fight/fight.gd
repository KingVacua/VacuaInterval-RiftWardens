extends RefCounted
## The fight engine. Pure rules: no node, no renderer, no network.
##
## A fight is two fighters on a line, 0 to 6 steps apart, in four bands:
## close (0), near (1 to 2), mid (3 to 4) and far (5 to 6). One fighter acts,
## then the other. Every round rolls who goes first as notice + 1d6 (plus any
## bonus); a tie is re-rolled. A round is one action each. After 20 rounds the
## fighter with more health left wins.
##
## Every roll and every number comes from this file. A client sends an action
## id (and a target only when it needs one); it never sends a die, a health
## value, a position or a result.
##
## The setup (time of day and two props) and every roll come from one seed, so
## the same seed and the same actions always give the same fight.
##
## The engine has two modes: "npc", one player against the opponent in
## npc.json, and "pvp", two players. The server refuses a pvp fight this job;
## the engine already holds both sides and both owners, so piece 3 can use it.

const Rules := preload("res://rpg/rules.gd")
const Skills := preload("res://rpg/skills.gd")

const ITEMS_PATH := "res://fight/items.json"
const SKILLS_PATH := "res://fight/skills.json"
const PROPS_PATH := "res://fight/props.json"
const PLACES_PATH := "res://fight/places.json"
const NPC_PATH := "res://fight/npc.json"

const MODES := ["npc", "pvp"]
const PVP_REFUSED := "two players cannot fight yet"
const SERVER_OWNS := "the server rolls and keeps every number"

const BANDS := ["close", "near", "mid", "far"]
const BAND_DEFENCE := {"close": 0, "near": 1, "mid": 2, "far": 3}
const STANCE_MOD := {"normal": 0, "brace": 2, "open": -2}
const STRIKE_BANDS := ["close", "near"]
const STRIKE_SKILL := "fight hand to hand"
const START_DISTANCE := 4
const MAX_DISTANCE := 6
const MAX_ROUNDS := 20
const POISE_START := 6
const POISE_MAX := 6
const POISE_REFILL := 3
const STRONG_MARGIN := 2
const OPEN_MARGIN := -3
const STATS := ["might", "wits", "nerve"]

var seed_value := 1
var mode := "npc"
var setup: Dictionary = {}
var distance := START_DISTANCE
var round := 1
var turn := ""
var acted_this_round := 0
var order: Array = []
var initiative: Dictionary = {}
## "left" is always you on the left of the picture, "right" the enemy.
var fighters: Dictionary = {}
## One plain line per action, in order: who, what, the roll, the result.
var log: Array = []
## The lines written by the latest call, so the server sends the new line too.
var last_lines: Array = []
var finished := false
var result: Dictionary = {}
## Tests push dice here to force rolls. Normal play leaves it empty.
var dice: Array = []
var items_data: Dictionary = {}
var skills_data: Dictionary = {}
var props_data: Dictionary = {}
var places_data: Dictionary = {}
var npc_data: Dictionary = {}
var errors: Array = []

var _rng := RandomNumberGenerator.new()
var _loaded := false


## Starts a fight against the opponent in npc.json. `owner` is the player's
## name, `role` is the role id, `party` the character party.
func start_npc(
	seed_in: int,
	owner: String,
	role: String,
	party: Dictionary,
	roles: Array,
	rpg_skills: Dictionary
) -> bool:
	_load_data()
	if not errors.is_empty():
		return false
	seed_value = seed_in
	mode = "npc"
	_rng = RandomNumberGenerator.new()
	_rng.seed = seed_value
	dice = []
	setup = _pick_setup()
	fighters = {}
	fighters["left"] = _player_fighter("left", owner, role, party, roles, rpg_skills)
	fighters["right"] = _npc_fighter("right", "", owner)
	_begin()
	return true


## Starts a fight between two players. The engine holds both sides; this job
## uses only start_npc, because the server refuses a pvp fight.
func start_pvp(
	seed_in: int,
	owner_a: String,
	role_a: String,
	party_a: Dictionary,
	owner_b: String,
	role_b: String,
	party_b: Dictionary,
	roles: Array,
	rpg_skills: Dictionary
) -> bool:
	_load_data()
	if not errors.is_empty():
		return false
	seed_value = seed_in
	mode = "pvp"
	_rng = RandomNumberGenerator.new()
	_rng.seed = seed_value
	dice = []
	setup = _pick_setup()
	fighters = {}
	fighters["left"] = _player_fighter("left", owner_a, role_a, party_a, roles, rpg_skills)
	fighters["right"] = _player_fighter("right", owner_b, role_b, party_b, roles, rpg_skills)
	_begin()
	return true


func _load_data() -> void:
	if _loaded:
		return
	_loaded = true
	errors = []
	items_data = _read(ITEMS_PATH)
	skills_data = _read(SKILLS_PATH)
	props_data = _read(PROPS_PATH)
	places_data = _read(PLACES_PATH)
	npc_data = _read(NPC_PATH)
	for path: String in [ITEMS_PATH, SKILLS_PATH, PROPS_PATH, PLACES_PATH, NPC_PATH]:
		if not FileAccess.file_exists(path):
			errors.append("no fight data at " + path)


func _read(path: String) -> Dictionary:
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		return {}
	var data: Variant = JSON.parse_string(text)
	if typeof(data) != TYPE_DICTIONARY:
		return {}
	return data


## The setup one seed makes: the time of day and two different props near the
## ground line. The place is where the first prop stands in the town.
func _pick_setup() -> Dictionary:
	var times: Array = places_data.get("times", ["day", "dusk", "night"])
	var prop_ids: Array = []
	for prop: Dictionary in props_data.get("props", []):
		prop_ids.append(String(prop.get("id", "")))
	if times.is_empty() or prop_ids.is_empty():
		return {"time": "day", "props": [], "place": {}}
	var time := String(times[_rng.randi_range(0, times.size() - 1)])
	var first := _rng.randi_range(0, prop_ids.size() - 1)
	var second := first
	while second == first and prop_ids.size() > 1:
		second = _rng.randi_range(0, prop_ids.size() - 1)
	var chosen: Array = [prop_ids[first], prop_ids[second]]
	var places: Dictionary = places_data.get("props", {})
	var here: Dictionary = places.get(chosen[0], {})
	var at: Array = here.get("town_at", [0, 0])
	return {
		"time": time,
		"props": chosen,
		"place":
		{
			"x": int(at[0]) if at.size() > 0 else 0,
			"y": int(at[1]) if at.size() > 1 else 0,
			"ground": String(here.get("ground", "ground")),
		},
	}


func _player_fighter(
	id: String, owner: String, role: String, party: Dictionary, roles: Array, rpg_skills: Dictionary
) -> Dictionary:
	var stats := {}
	for stat: String in STATS:
		var value := 0
		if party.get("stats", {}).has(role):
			value = Rules.stat_of(party, role, stat)
		else:
			value = int(Rules.role_by_id(roles, role).get("stats", {}).get(stat, 0))
		stats[stat] = value
	var character: Dictionary = party.get("characters", {}).get(role, {})
	var skills := {}
	for entry: Dictionary in skills_data.get("skills", []):
		var sid := String(entry.get("id", ""))
		skills[sid] = Skills.level_of(character, sid, rpg_skills)
	var table: Dictionary = items_data.get("items", {})
	var held: Array = []
	for item: String in party.get("items", []):
		if table.has(item) and not held.has(item):
			held.append(item)
	return {
		"id": id,
		"owner": owner,
		"npc": false,
		"name": role,
		"colour": role,
		"health": Rules.start_health(),
		"health_max": Rules.HEALTH_MAX,
		"poise": POISE_START,
		"poise_max": POISE_MAX,
		"notice": int(stats.get("wits", 0)),
		"init_bonus": 0,
		"stats": stats,
		"skills": skills,
		"talk_level": Skills.level_of(character, "talk", rpg_skills),
		"items": held,
		"used_items": [],
		"stance": "normal",
		"guard_defence": 0,
		"defence_bonus": 0,
		"next_attack_bonus": 0,
		"staggered": false,
	}


func _npc_fighter(id: String, owner: String, _owner_name: String) -> Dictionary:
	var stats := {}
	for stat: String in STATS:
		stats[stat] = int(npc_data.get("stats", {}).get(stat, 0))
	var skills := {}
	var skill_count := 0
	for entry: Dictionary in npc_data.get("skills", []):
		if skill_count >= 1:
			break
		skills[String(entry.get("id", ""))] = int(entry.get("level", 1))
		skill_count += 1
	var items: Array = []
	var item_id := String(npc_data.get("item", ""))
	if not item_id.is_empty():
		items.append(item_id)
	return {
		"id": id,
		"owner": owner,
		"npc": true,
		"name": String(npc_data.get("name", "PLACEHOLDER: Foe")),
		"colour": String(npc_data.get("colour", "sentinel")),
		"health": int(npc_data.get("health", 8)),
		"health_max": Rules.HEALTH_MAX,
		"poise": int(npc_data.get("poise", POISE_START)),
		"poise_max": POISE_MAX,
		"notice": int(npc_data.get("notice", 0)),
		"init_bonus": 0,
		"stats": stats,
		"skills": skills,
		"talk_level": 1,
		"items": items,
		"used_items": [],
		"stance": "normal",
		"guard_defence": 0,
		"defence_bonus": 0,
		"next_attack_bonus": 0,
		"staggered": false,
	}


func _begin() -> void:
	distance = START_DISTANCE
	round = 1
	acted_this_round = 0
	log = []
	last_lines = []
	finished = false
	result = {}
	order = ["left", "right"]
	initiative = {}
	_roll_initiative()
	for fid: String in fighters:
		if bool(fighters[fid]["staggered"]):
			fighters[fid]["staggered"] = false
	_skip_staggered()


static func band_of(value: int) -> String:
	if value <= 0:
		return "close"
	if value <= 2:
		return "near"
	if value <= 4:
		return "mid"
	return "far"


static func band_defence(band: String) -> int:
	return int(BAND_DEFENCE.get(band, 0))


func opponent_of(fid: String) -> String:
	return "right" if fid == "left" else "left"


## The fighter this owner controls, or "" for the opponent with no owner.
func fighter_of(owner: String) -> String:
	if owner.is_empty():
		return ""
	for fid: String in fighters:
		if String(fighters[fid].get("owner", "")) == owner:
			return fid
	return ""


func defence_of(fid: String) -> int:
	var f: Dictionary = fighters[fid]
	return (
		band_defence(band_of(distance))
		+ int(STANCE_MOD.get(String(f.get("stance", "normal")), 0))
		+ int(f.get("guard_defence", 0))
		+ int(f.get("defence_bonus", 0))
	)


func _die() -> int:
	if not dice.is_empty():
		return int(dice.pop_front())
	return _rng.randi_range(1, 6)


func _roll_initiative() -> void:
	var left := 0
	var right := 0
	var guard := 0
	while guard < 1000:
		left = int(fighters["left"]["notice"]) + int(fighters["left"]["init_bonus"]) + _die()
		right = int(fighters["right"]["notice"]) + int(fighters["right"]["init_bonus"]) + _die()
		guard += 1
		if left != right:
			break
	initiative = {"left": left, "right": right}
	var first := "left"
	if right > left:
		first = "right"
	order = [first, opponent_of(first)]
	turn = first


func _bands_text(bands: Array) -> String:
	if bands.size() >= 4:
		return "any band"
	if bands.is_empty():
		return "no band"
	if bands.size() == 1:
		return String(bands[0])
	var head := PackedStringArray()
	for i in bands.size() - 1:
		head.append(String(bands[i]))
	return ", ".join(head) + " or " + String(bands[bands.size() - 1])


func _skill_def(sid: String) -> Dictionary:
	for entry: Dictionary in skills_data.get("skills", []):
		if String(entry.get("id", "")) == sid:
			return entry
	return {}


func _prop_def(pid: String) -> Dictionary:
	for entry: Dictionary in props_data.get("props", []):
		if String(entry.get("id", "")) == pid:
			return entry
	return {}


## What one action would do for one fighter now. Returns {ok, reason}.
# gdlint: disable=max-returns
func action_check(fid: String, action_id: String) -> Dictionary:
	if fighters.is_empty():
		return {"ok": false, "reason": "no fight"}
	var f: Dictionary = fighters[fid]
	if action_id == "close":
		if band_of(distance) == "close":
			return {"ok": false, "reason": "already close"}
		return {"ok": true, "reason": ""}
	if action_id == "back_off":
		if band_of(distance) == "far":
			return {"ok": false, "reason": "already far"}
		return {"ok": true, "reason": ""}
	if action_id == "strike":
		if not STRIKE_BANDS.has(band_of(distance)):
			return {"ok": false, "reason": "needs close or near"}
		return {"ok": true, "reason": ""}
	if action_id == "brace" or action_id == "talk":
		return {"ok": true, "reason": ""}
	if action_id.begins_with("skill:"):
		var sid := action_id.trim_prefix("skill:")
		if not f["skills"].has(sid):
			return {"ok": false, "reason": "unknown skill"}
		var def := _skill_def(sid)
		if def.is_empty():
			return {"ok": false, "reason": "unknown skill"}
		var bands: Array = def.get("bands", BANDS)
		if not bands.has(band_of(distance)):
			return {"ok": false, "reason": "needs " + _bands_text(bands)}
		return {"ok": true, "reason": ""}
	if action_id.begins_with("item:"):
		var iid := action_id.trim_prefix("item:")
		if f["used_items"].has(iid):
			return {"ok": false, "reason": "already used this fight"}
		if not f["items"].has(iid):
			return {"ok": false, "reason": "not held"}
		var table: Dictionary = items_data.get("items", {})
		if not table.has(iid):
			return {"ok": false, "reason": "unknown item"}
		var bands: Array = table[iid].get("bands", BANDS)
		if not bands.has(band_of(distance)):
			return {"ok": false, "reason": "needs " + _bands_text(bands)}
		return {"ok": true, "reason": ""}
	if action_id.begins_with("prop:"):
		var pid := action_id.trim_prefix("prop:")
		var def := _prop_def(pid)
		if def.is_empty():
			return {"ok": false, "reason": "unknown prop"}
		if not setup.get("props", []).has(pid):
			return {"ok": false, "reason": "that prop is not in this setup"}
		var bands: Array = def.get("bands", BANDS)
		if not bands.has(band_of(distance)):
			return {"ok": false, "reason": "needs " + _bands_text(bands)}
		return {"ok": true, "reason": ""}
	return {"ok": false, "reason": "unknown action"}


func _button_def(fid: String, action_id: String, label: String) -> Dictionary:
	var check := action_check(fid, action_id)
	return {
		"id": action_id,
		"label": label,
		"action": "fight_action",
		"payload": {"id": action_id},
		"disabled": not bool(check.get("ok", false)),
		"reason": String(check.get("reason", "")),
	}


## Every button this fighter can have now. A prop not in the setup has no
## button at all. An action that cannot work is greyed with its reason.
func button_defs(fid: String) -> Array:
	var out: Array = []
	if not fighters.has(fid):
		return out
	var f: Dictionary = fighters[fid]
	out.append(_button_def(fid, "close", "Close"))
	out.append(_button_def(fid, "back_off", "Back off"))
	out.append(_button_def(fid, "strike", "Strike"))
	for entry: Dictionary in skills_data.get("skills", []):
		var sid := String(entry.get("id", ""))
		if f["skills"].has(sid):
			out.append(_button_def(fid, "skill:" + sid, String(entry.get("name", sid))))
	var table: Dictionary = items_data.get("items", {})
	for item_id: String in f["items"]:
		var label := String(table.get(item_id, {}).get("label", "PLACEHOLDER: Use " + item_id))
		out.append(_button_def(fid, "item:" + item_id, label))
	for prop_id: String in setup.get("props", []):
		var def := _prop_def(prop_id)
		if def.is_empty():
			continue
		out.append(_button_def(fid, "prop:" + prop_id, String(def.get("action", prop_id))))
	out.append(_button_def(fid, "brace", "Brace"))
	out.append(_button_def(fid, "talk", "Talk"))
	return out


## One action. Returns {ok, line, lines, state} or {ok: false, line: why}.
# gdlint: disable=max-returns
func act(fid: String, action_id: String, target := "") -> Dictionary:
	if fighters.is_empty():
		return {"ok": false, "line": "no fight"}
	if finished:
		return {"ok": false, "line": "the fight is over"}
	if not fighters.has(fid):
		return {"ok": false, "line": "no such fighter"}
	if fid != turn:
		return {"ok": false, "line": "not your turn"}
	var check := action_check(fid, action_id)
	if not bool(check.get("ok", false)):
		return {"ok": false, "line": String(check.get("reason", "the action cannot work"))}
	if not target.is_empty():
		var other_id := opponent_of(fid)
		if target != other_id and target != String(fighters[other_id]["name"]):
			return {"ok": false, "line": "no such target"}
	var before := log.size()
	var attacker: Dictionary = fighters[fid]
	var defender: Dictionary = fighters[opponent_of(fid)]
	# The stance from the last turn protects until this action starts.
	attacker["stance"] = "normal"
	attacker["guard_defence"] = 0
	var line := ""
	if action_id == "close":
		distance = maxi(0, distance - 2)
		line = _plain_line(
			attacker, "close", "Distance is now %d (%s)." % [distance, band_of(distance)]
		)
	elif action_id == "back_off":
		distance = mini(MAX_DISTANCE, distance + 2)
		line = _plain_line(
			attacker, "back off", "Distance is now %d (%s)." % [distance, band_of(distance)]
		)
	elif action_id == "brace":
		attacker["stance"] = "brace"
		line = _plain_line(attacker, "brace", "Stance is brace, defence +2 until the next action.")
	elif action_id == "talk":
		var talk_level := int(attacker.get("talk_level", 1))
		line = _roll_line(attacker, defender, "nerve", talk_level, 0, 0, 0, 0, "talk", true, 0)
	elif action_id == "strike":
		var level := int(attacker["skills"].get(STRIKE_SKILL, 1))
		line = _roll_line(attacker, defender, "might", level, 0, 1, 0, 0, "strike", false, 0)
	elif action_id.begins_with("skill:"):
		var sid := action_id.trim_prefix("skill:")
		var def := _skill_def(sid)
		var level := int(attacker["skills"].get(sid, 1))
		var verb := "skill " + sid
		if String(def.get("effect", "strike")) == "mend":
			line = _roll_line(
				attacker,
				defender,
				String(def.get("stat", "wits")),
				level,
				0,
				0,
				0,
				0,
				verb,
				false,
				int(def.get("heal", 1))
			)
		else:
			line = _roll_line(
				attacker,
				defender,
				String(def.get("stat", "might")),
				level,
				0,
				int(def.get("damage", 1)),
				0,
				0,
				verb,
				false,
				0
			)
	elif action_id.begins_with("item:"):
		var iid := action_id.trim_prefix("item:")
		attacker["used_items"].append(iid)
		var def: Dictionary = items_data.get("items", {}).get(iid, {})
		if String(def.get("effect", "")) == "throw":
			line = _roll_line(
				attacker,
				defender,
				String(def.get("stat", "might")),
				1,
				int(def.get("bonus", 0)),
				int(def.get("damage", 1)),
				0,
				0,
				"throw " + iid,
				false,
				0
			)
		else:
			var before_health := int(attacker["health"])
			var before_poise := int(attacker["poise"])
			attacker["health"] = mini(
				int(attacker["health_max"]), before_health + int(def.get("health", 0))
			)
			attacker["poise"] = mini(
				int(attacker["poise_max"]), before_poise + int(def.get("poise", 0))
			)
			line = _plain_line(
				attacker,
				"use " + iid,
				"Health is %d, poise is %d." % [int(attacker["health"]), int(attacker["poise"])]
			)
	elif action_id.begins_with("prop:"):
		var pid := action_id.trim_prefix("prop:")
		var def := _prop_def(pid)
		var verb := String(def.get("action", pid))
		if String(def.get("effect", "strike")) == "guard":
			attacker["guard_defence"] = int(def.get("defence", 2))
			line = _plain_line(
				attacker, verb, "Defence +%d until the next action." % int(def.get("defence", 2))
			)
		else:
			line = _roll_line(
				attacker,
				defender,
				String(def.get("stat", "might")),
				1,
				int(def.get("bonus", 0)),
				int(def.get("damage", 1)),
				int(def.get("poise", 0)),
				int(def.get("push", 0)),
				verb,
				false,
				0
			)
	log.append(line)
	_advance_after_action(attacker, defender)
	last_lines = log.slice(before)
	return {"ok": true, "line": line, "lines": last_lines.duplicate(), "state": {}}


func _plain_line(who: Dictionary, what: String, result_text: String) -> String:
	return "%s: %s. No roll. %s" % [String(who["name"]), what, result_text]


## Resolves one roll. `is_talk` is a social check; `heal` above 0 mends.
# gdlint: disable=function-arguments-number
func _roll_line(
	attacker: Dictionary,
	defender: Dictionary,
	stat: String,
	skill_level: int,
	bonus_extra: int,
	base_damage: int,
	extra_poise: int,
	push: int,
	verb: String,
	is_talk: bool,
	heal: int
) -> String:
	var bonus := bonus_extra
	if not is_talk:
		bonus += int(attacker.get("next_attack_bonus", 0))
		attacker["next_attack_bonus"] = 0
	var stat_value := int(attacker["stats"].get(stat, 0))
	var die := _die()
	var skill_bonus := skill_level - 1
	var total := stat_value + die + skill_bonus + bonus
	var defence := defence_of(String(defender["id"]))
	var target_number := 9 + defence
	var margin := total - target_number
	var hit := false
	var strong := false
	if die == 1:
		hit = false
	elif die == 6:
		hit = true
		strong = margin >= STRONG_MARGIN
	else:
		hit = margin >= 0
		strong = margin >= STRONG_MARGIN
	var roll_text := "Roll: %s %d + die %d + skill %d" % [stat, stat_value, die, skill_bonus]
	if bonus != 0:
		roll_text += " + bonus %d" % bonus
	roll_text += " = %d against %d." % [total, target_number]
	var result_text := ""
	if is_talk:
		if hit:
			defender["stance"] = "open"
			result_text = "Success. The defender is open: defence -2 until their next action."
		else:
			result_text = "Miss (natural 1)." if die == 1 else "Miss."
			if margin <= OPEN_MARGIN:
				attacker["stance"] = "open"
				defender["next_attack_bonus"] = int(defender.get("next_attack_bonus", 0)) + 2
				result_text += (
					" The attacker is open: defence -2 and "
					+ "the defender gets +2 on the next attack."
				)
		return "%s: %s. %s %s" % [String(attacker["name"]), verb, roll_text, result_text]
	if heal > 0:
		if hit:
			var before := int(attacker["health"])
			attacker["health"] = mini(int(attacker["health_max"]), before + heal)
			result_text = (
				"Success. Mends %d health. Health is %d."
				% [int(attacker["health"]) - before, int(attacker["health"])]
			)
		else:
			result_text = "Miss (natural 1)." if die == 1 else "Miss."
			if margin <= OPEN_MARGIN:
				attacker["stance"] = "open"
				defender["next_attack_bonus"] = int(defender.get("next_attack_bonus", 0)) + 2
				result_text += (
					" The attacker is open: defence -2 and "
					+ "the defender gets +2 on the next attack."
				)
		return "%s: %s. %s %s" % [String(attacker["name"]), verb, roll_text, result_text]
	if hit:
		var damage := base_damage + (1 if strong else 0)
		defender["health"] = clampi(
			int(defender["health"]) - damage, 0, int(defender["health_max"])
		)
		var poise_loss := 1 + maxi(margin, 0) + (2 if strong else 0) + extra_poise
		defender["poise"] = int(defender["poise"]) - poise_loss
		var staggered := false
		if int(defender["poise"]) <= 0:
			defender["poise"] = POISE_REFILL
			defender["staggered"] = true
			staggered = true
		if push != 0:
			distance = clampi(distance + push, 0, MAX_DISTANCE)
		result_text = ("Strong hit" if strong else "Hit") + " for %d damage." % damage
		if die == 6:
			result_text = "Natural 6: " + result_text
		result_text += (
			" Health is %d, poise is %d." % [int(defender["health"]), int(defender["poise"])]
		)
		if staggered:
			result_text += " Staggered: the next action is lost."
		if push != 0:
			result_text += " Distance is now %d (%s)." % [distance, band_of(distance)]
		if int(defender["health"]) <= 0:
			result_text += " %s wins." % String(attacker["name"])
	else:
		result_text = "Miss (natural 1)." if die == 1 else "Miss."
		if margin <= OPEN_MARGIN:
			attacker["stance"] = "open"
			defender["next_attack_bonus"] = int(defender.get("next_attack_bonus", 0)) + 2
			result_text += (
				" The attacker is open: defence -2 and "
				+ "the defender gets +2 on the next attack."
			)
	return "%s: %s. %s %s" % [String(attacker["name"]), verb, roll_text, result_text]


func _advance_after_action(attacker: Dictionary, defender: Dictionary) -> void:
	if int(defender["health"]) <= 0:
		_finish(String(attacker["id"]), String(defender["id"]), "health")
		return
	acted_this_round += 1
	if acted_this_round >= 2:
		round += 1
		acted_this_round = 0
		if round > MAX_ROUNDS:
			_finish_by_rounds()
			return
		_roll_initiative()
	else:
		turn = opponent_of(String(attacker["id"]))
	_skip_staggered()


func _skip_staggered() -> void:
	var guard := 0
	while not finished and guard < 10:
		var f: Dictionary = fighters[turn]
		if not bool(f["staggered"]):
			return
		f["staggered"] = false
		f["poise"] = maxi(int(f["poise"]), POISE_REFILL)
		log.append(
			(
				"%s: staggered. No roll. The next action is lost. Poise is %d."
				% [String(f["name"]), int(f["poise"])]
			)
		)
		guard += 1
		acted_this_round += 1
		if acted_this_round >= 2:
			round += 1
			acted_this_round = 0
			if round > MAX_ROUNDS:
				_finish_by_rounds()
				return
			_roll_initiative()
		else:
			turn = opponent_of(turn)


func _finish(winner_id: String, loser_id: String, reason: String) -> void:
	finished = true
	result = {
		"winner": winner_id,
		"loser": loser_id,
		"reason": reason,
		"rounds": mini(round, MAX_ROUNDS),
		"health":
		{
			"left": int(fighters["left"]["health"]),
			"right": int(fighters["right"]["health"]),
		},
		"seed": seed_value,
		"mode": mode,
		"setup": setup.duplicate(true),
	}


func _finish_by_rounds() -> void:
	finished = true
	var left_health := int(fighters["left"]["health"])
	var right_health := int(fighters["right"]["health"])
	var winner := ""
	var loser := ""
	if left_health > right_health:
		winner = "left"
		loser = "right"
	elif right_health > left_health:
		winner = "right"
		loser = "left"
	result = {
		"winner": winner,
		"loser": loser,
		"reason": "rounds",
		"rounds": MAX_ROUNDS,
		"health": {"left": left_health, "right": right_health},
		"seed": seed_value,
		"mode": mode,
		"setup": setup.duplicate(true),
	}


## The opponent's simple brain. Only the npc.json opponent uses it.
# gdlint: disable=max-returns
func brain_choice() -> String:
	if fighters.is_empty() or finished:
		return ""
	var fid := turn
	var f: Dictionary = fighters.get(fid, {})
	if f.is_empty() or not bool(f.get("npc", false)):
		return ""
	var brain: Dictionary = npc_data.get("brain", {})
	var health := int(f["health"])
	var item_id := String(npc_data.get("item", ""))
	if (
		health <= int(brain.get("item_health", 5))
		and not item_id.is_empty()
		and not f["used_items"].has(item_id)
		and bool(action_check(fid, "item:" + item_id).get("ok", false))
	):
		return "item:" + item_id
	if health <= int(brain.get("hurt_health", 5)):
		for prop_id: String in setup.get("props", []):
			var prop_action := "prop:" + prop_id
			if bool(action_check(fid, prop_action).get("ok", false)):
				return prop_action
	if (
		health <= int(brain.get("back_off_health", 3))
		and bool(action_check(fid, "back_off").get("ok", false))
	):
		return "back_off"
	if band_of(distance) == "far" and bool(action_check(fid, "close").get("ok", false)):
		return "close"
	if band_of(distance) in STRIKE_BANDS:
		if bool(action_check(fid, "strike").get("ok", false)):
			return "strike"
	if bool(action_check(fid, "close").get("ok", false)):
		return "close"
	return "brace"


## Runs the opponent's turns until it is the player's turn again or the fight
## ends. Returns every log line written along the way.
func run_brain_turns() -> Array:
	var lines: Array = []
	var guard := 0
	while not finished and guard < 100:
		var f: Dictionary = fighters.get(turn, {})
		if not bool(f.get("npc", false)):
			break
		var choice := brain_choice()
		if choice.is_empty():
			break
		var answer := act(turn, choice)
		if not bool(answer.get("ok", false)):
			break
		lines.append_array(answer.get("lines", []))
		guard += 1
	return lines


func _public_fighter(f: Dictionary, mine: String) -> Dictionary:
	return {
		"id": String(f["id"]),
		"name": String(f["name"]),
		"colour": String(f["colour"]),
		"npc": bool(f["npc"]),
		"mine": String(f["id"]) == mine,
		"health": int(f["health"]),
		"health_max": int(f["health_max"]),
		"poise": int(f["poise"]),
		"poise_max": int(f["poise_max"]),
		"staggered": bool(f["staggered"]),
		"stance": String(f["stance"]),
		"next_attack_bonus": int(f["next_attack_bonus"]),
	}


## What one client may see. It holds the state and the buttons, never a die.
func state_for(owner: String) -> Dictionary:
	var me := fighter_of(owner)
	if me.is_empty() and not fighters.is_empty():
		me = "left"
	var buttons: Array = []
	if not me.is_empty():
		buttons = button_defs(me)
		for button: Dictionary in buttons:
			if finished:
				button["disabled"] = true
				button["reason"] = "the fight is over"
			elif turn != me:
				button["disabled"] = true
				button["reason"] = "not your turn"
	var view_fighters := {}
	for fid: String in fighters:
		view_fighters[fid] = _public_fighter(fighters[fid], me)
	return {
		"mode": mode,
		"seed": seed_value,
		"setup": setup.duplicate(true),
		"round": round,
		"max_rounds": MAX_ROUNDS,
		"distance": distance,
		"band": band_of(distance),
		"you": me,
		"turn": turn,
		"finished": finished,
		"result": result.duplicate(true),
		"log": log.duplicate(),
		"last_log": last_lines.duplicate(),
		"fighters": view_fighters,
		"buttons": buttons,
	}
