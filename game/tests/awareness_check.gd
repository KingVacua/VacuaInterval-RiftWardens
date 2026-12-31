extends SceneTree
## Headless check of awareness defense: evade and block come from what the
## character reads, never from a button. The server decides slip, catch,
## half-catch or take from surroundings, weather, light, footing, balance,
## distance, timing, chance, combat knowledge, the defending skill and the
## attacker's skill. Every number and line is placeholder data in
## game/fight/awareness.json.
##
##   godot --headless --path game --script res://tests/awareness_check.gd
##
## Prints "AWARENESS OK" and exits 0, or lists the failures and exits 1.

const Fight := preload("res://fight/fight.gd")
const Awareness := preload("res://fight/awareness.gd")
const Rules := preload("res://rpg/rules.gd")
const Skills := preload("res://rpg/skills.gd")
const Tiers := preload("res://rpg/skill_tiers.gd")
const Method := preload("res://rpg/method.gd")
const Controls := preload("res://controls/controls.gd")
const WorldRulesScript := preload("res://server/world_rules.gd")
const WorldScene := preload("res://server/world.tscn")
const CHAPTER := "res://chapters/chapter_01.json"
const FIGHT_RES := "res://fight/fight.gd"

var failures: Array = []
var roles: Array = []
var rpg_skills: Dictionary = {}
var tiers: Dictionary = {}
var awareness: Dictionary = {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	roles = Rules.load_roles()
	rpg_skills = Skills.load_skills()
	tiers = Tiers.load_config()
	awareness = Awareness.load_config()
	_test_config()
	_test_all_factors_move_the_read()
	_test_good_footing_clear_weather_slips()
	_test_mud_and_dark_takes_even_weak()
	_test_strong_attacker_lowers_read()
	_test_direction_rates()
	_test_plain_log_lines()
	_test_fight_wiring_and_skill_use()
	_test_no_input_commands_block_or_evade()
	await _test_server_refuses_block_and_evade_lines()
	if failures.is_empty():
		print("AWARENESS OK")
		quit(0)
		return
	for failure: String in failures:
		printerr("AWARENESS FAIL: " + failure)
	quit(1)


func _fail(line: String) -> void:
	failures.append(line)


func _check(condition: bool, line: String) -> void:
	if not condition:
		_fail(line)


func _high_defender() -> Dictionary:
	return {
		"balance": 6,
		"wits": 6,
		"combat_level": 5,
		"defend_level": 5,
		"defend_tier": 5,
		"notice_tier": 5,
	}


func _low_defender() -> Dictionary:
	return {
		"balance": 1,
		"wits": 1,
		"combat_level": 1,
		"defend_level": 1,
		"defend_tier": 1,
		"notice_tier": 1,
	}


func _weak_attacker() -> Dictionary:
	return {"skill_level": 1, "tier_strength": 1}


func _strong_attacker() -> Dictionary:
	return {"skill_level": 5, "tier_strength": 5}


func _good_env() -> Dictionary:
	return {
		"weather": "clear",
		"light": "day",
		"footing": "dry",
		"space": "open_road",
		"cover": 0,
		"walls": 0,
		"distance": "near",
		"timing": "windup",
	}


func _bad_env() -> Dictionary:
	return {
		"weather": "rain",
		"light": "night",
		"footing": "mud",
		"space": "cornered",
		"cover": 0,
		"walls": 1,
		"distance": "close",
		"timing": "active",
	}


func _test_config() -> void:
	if awareness.is_empty():
		_fail("fight/awareness.json is missing or invalid")
		return
	var note := String(awareness.get("note", ""))
	_check(note.begins_with("PLACEHOLDER:"), "the awareness note is not placeholder data")
	_check(note.contains("Jermont"), "the awareness note does not name Jermont as the tuner")
	for key: String in ["base_score", "min_chance", "max_chance", "weights", "outcomes", "practice", "words", "lines"]:
		_check(awareness.has(key), "awareness data is missing: " + key)
	var outcomes: Dictionary = awareness.get("outcomes", {})
	for key: String in ["slip", "catch", "half", "take"]:
		_check(outcomes.has(key), "awareness data is missing the outcome: " + key)
	if outcomes.has("slip") and outcomes.has("catch") and outcomes.has("half") and outcomes.has("take"):
		_check(
			int(outcomes["slip"].get("margin", 0)) > int(outcomes["catch"].get("margin", 0))
			and int(outcomes["catch"].get("margin", 0)) > int(outcomes["half"].get("margin", 0)),
			"the awareness outcome margins are not in slip, catch, half order"
		)
		_check(
			int(outcomes["slip"].get("damage_percent", -1)) == 0
			and int(outcomes["catch"].get("damage_percent", -1)) == 0
			and int(outcomes["half"].get("damage_percent", -1)) > 0
			and int(outcomes["take"].get("damage_percent", -1)) == 100,
			"the awareness damage shares do not match the four outcomes"
		)
	var words: Dictionary = awareness.get("words", {})
	for group: Variant in words:
		if typeof(words[group]) == TYPE_DICTIONARY:
			for item: Variant in (words[group] as Dictionary):
				var text := String((words[group] as Dictionary)[item])
				if not text.begins_with("PLACEHOLDER:"):
					_fail("an awareness word is not placeholder data: " + text)
		elif not String(words[group]).begins_with("PLACEHOLDER:"):
			_fail("an awareness word is not placeholder data: " + String(words[group]))
	var lines: Dictionary = awareness.get("lines", {})
	for key: Variant in lines:
		var text := String(lines[key])
		if not text.begins_with("PLACEHOLDER:"):
			_fail("an awareness log line is not placeholder data: " + text)
	_check(
		Awareness.defending_skill("fight hand to hand", awareness) == "guarding",
		"the defending skill for a melee strike is not guarding"
	)
	var practice: Dictionary = awareness.get("practice", {})
	var practice_skills: Variant = practice.get("skills", [])
	_check(
		typeof(practice_skills) == TYPE_ARRAY and (practice_skills as Array).has("guarding")
		and (practice_skills as Array).has("notice"),
		"the practice block does not name the skills that shape awareness"
	)


func _test_all_factors_move_the_read() -> void:
	var defender := _high_defender()
	var attacker := _weak_attacker()
	var env := _good_env()
	var base := Awareness.read(defender, attacker, env, 50, awareness)
	_check(bool(base.get("ok", false)), "a plain awareness read was refused")
	_check(
		int(base.get("chance", 0)) > 0 and int(base.get("chance", 0)) <= int(awareness.get("max_chance", 150)),
		"the awareness chance leaves its bounds: " + str(base.get("chance", 0))
	)
	# Surroundings: cover, walls, open ground.
	var cover := env.duplicate(true)
	cover["cover"] = 3
	_check(
		int(Awareness.read(defender, attacker, cover, 50, awareness)["score"]) > int(base["score"]),
		"cover did not raise awareness"
	)
	var walls := env.duplicate(true)
	walls["walls"] = 2
	_check(
		int(Awareness.read(defender, attacker, walls, 50, awareness)["score"]) > int(base["score"]),
		"a wall at your back did not raise awareness"
	)
	var cornered := env.duplicate(true)
	cornered["space"] = "cornered"
	_check(
		int(Awareness.read(defender, attacker, cornered, 50, awareness)["score"]) < int(base["score"]),
		"no room to move did not lower awareness"
	)
	# Weather, light and footing.
	var rain := env.duplicate(true)
	rain["weather"] = "rain"
	_check(
		int(Awareness.read(defender, attacker, rain, 50, awareness)["score"]) < int(base["score"]),
		"rain did not lower awareness"
	)
	var night := env.duplicate(true)
	night["light"] = "night"
	_check(
		int(Awareness.read(defender, attacker, night, 50, awareness)["score"]) < int(base["score"]),
		"dark did not lower awareness"
	)
	var mud := env.duplicate(true)
	mud["footing"] = "mud"
	_check(
		int(Awareness.read(defender, attacker, mud, 50, awareness)["score"]) < int(base["score"]),
		"mud did not lower awareness"
	)
	# Balance, distance and timing.
	var off_balance := defender.duplicate(true)
	off_balance["balance"] = 1
	_check(
		int(Awareness.read(off_balance, attacker, env, 50, awareness)["score"]) < int(base["score"]),
		"poor balance did not lower awareness"
	)
	var far := env.duplicate(true)
	far["distance"] = "far"
	_check(
		int(Awareness.read(defender, attacker, far, 50, awareness)["score"]) < int(base["score"]),
		"poor distance did not lower awareness"
	)
	var caught := env.duplicate(true)
	caught["timing"] = "active"
	_check(
		int(Awareness.read(defender, attacker, caught, 50, awareness)["score"]) < int(base["score"]),
		"being caught mid-step did not lower awareness"
	)
	# Combat knowledge, defending skill and attacker skill.
	var low_wits := defender.duplicate(true)
	low_wits["wits"] = 1
	_check(
		int(Awareness.read(low_wits, attacker, env, 50, awareness)["score"]) < int(base["score"]),
		"low wits did not lower awareness"
	)
	var low_combat := defender.duplicate(true)
	low_combat["combat_level"] = 1
	_combat_reduced(base, low_combat, attacker, env, "combat knowledge")
	var low_notice := defender.duplicate(true)
	low_notice["notice_tier"] = 1
	_combat_reduced(base, low_notice, attacker, env, "notice tier")
	var low_defend := defender.duplicate(true)
	low_defend["defend_tier"] = 1
	_combat_reduced(base, low_defend, attacker, env, "defending skill")
	var low_defend_level := defender.duplicate(true)
	low_defend_level["defend_level"] = 1
	_combat_reduced(base, low_defend_level, attacker, env, "defending level")
	var strong := Awareness.read(defender, _strong_attacker(), env, 50, awareness)
	_check(
		int(strong["score"]) < int(base["score"]),
		"a stronger attacker did not lower awareness"
	)
	# Chance: the same read changes with the server roll.
	var low_roll := Awareness.read(_high_defender(), attacker, env, 1, awareness)
	var high_roll := Awareness.read(_high_defender(), attacker, env, 100, awareness)
	_check(String(low_roll["outcome"]) != String(high_roll["outcome"]), "the chance roll did not change the read")
	_check(
		String(low_roll["outcome"]) == "slip",
		"a high awareness read with a low roll did not slip: " + str(low_roll)
	)
	_check(
		String(high_roll["outcome"]) == "take",
		"a high awareness read with a high roll did not take: " + str(high_roll)
	)


func _combat_reduced(base: Dictionary, defender: Dictionary, attacker: Dictionary, env: Dictionary, label: String) -> void:
	var lower := Awareness.read(defender, attacker, env, 50, awareness)
	_check(int(lower["score"]) < int(base["score"]), label + " did not lower awareness")


func _test_good_footing_clear_weather_slips() -> void:
	var read := Awareness.read(_high_defender(), _weak_attacker(), _good_env(), 10, awareness)
	_check(String(read.get("outcome", "")) == "slip", "high awareness in clear weather and dry footing did not slip a weak attack: " + str(read))
	_check(int(read.get("damage_percent", 100)) == 0, "a slip still dealt damage")
	_check(int(read.get("poise_percent", 100)) == 0, "a slip still took poise")
	var reasons: Array = read.get("reasons", [])
	var saw_clear := false
	var saw_dry := false
	var saw_open := false
	for raw: Variant in reasons:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var item: Dictionary = raw
		if String(item.get("kind", "")) == "weather" and String(item.get("text", "")).contains("clear"):
			saw_clear = true
		if String(item.get("kind", "")) == "footing" and String(item.get("text", "")).contains("dry"):
			saw_dry = true
		if String(item.get("kind", "")) == "surroundings" and String(item.get("text", "")).contains("open ground"):
			saw_open = true
	_check(saw_clear and saw_dry and saw_open, "the read reasons do not name the clear weather, dry footing and open ground: " + str(reasons))


func _test_mud_and_dark_takes_even_weak() -> void:
	var read := Awareness.read(_low_defender(), _weak_attacker(), _bad_env(), 1, awareness)
	_check(
		String(read.get("outcome", "")) == "take",
		"low awareness on mud in the dark did not take the hit: " + str(read)
	)
	_check(int(read.get("damage_percent", 0)) == 100, "a failed read did not take full damage")
	_check(
		int(read.get("chance", 0)) <= int(awareness.get("min_chance", 5)),
		"low awareness did not fall to its floor: " + str(read.get("chance", 0))
	)
	var bad_reasons := JSON.stringify(read.get("reasons", []))
	_check(bad_reasons.contains("mud footing"), "the failed read does not name the mud: " + bad_reasons)
	_check(bad_reasons.contains("dark"), "the failed read does not name the dark: " + bad_reasons)
	_check(bad_reasons.contains("unsteady balance"), "the failed read does not name the poor balance: " + bad_reasons)
	_check(bad_reasons.contains("no room to move"), "the failed read does not name the lack of room: " + bad_reasons)
	_check(bad_reasons.contains("caught mid-step"), "the failed read does not name the timing: " + bad_reasons)


func _test_strong_attacker_lowers_read() -> void:
	var defender := _high_defender()
	var env := _good_env()
	var weak := Awareness.read(defender, _weak_attacker(), env, 30, awareness)
	var strong := Awareness.read(defender, _strong_attacker(), env, 30, awareness)
	_check(
		int(strong["score"]) < int(weak["score"]),
		"a strong attacker's skill did not lower the read: " + str(weak["score"]) + " vs " + str(strong["score"])
	)
	_check(String(weak["outcome"]) == "slip", "the high awareness weak attack did not slip: " + str(weak))
	_check(
		String(strong["outcome"]) == "take",
		"the same high awareness read still slipped a strong attacker: " + str(strong)
	)
	var strong_reasons := JSON.stringify(strong.get("reasons", []))
	_check(strong_reasons.contains("attacker skill"), "the strong read does not name the attacker skill: " + strong_reasons)


func _outcome_counts(defender: Dictionary, attacker: Dictionary, env: Dictionary) -> Dictionary:
	var counts := {"slip": 0, "catch": 0, "half": 0, "take": 0, "lands": 0, "avoided": 0}
	for roll in range(1, 101):
		var read := Awareness.read(defender, attacker, env, roll, awareness)
		var outcome := String(read.get("outcome", ""))
		counts[outcome] = int(counts.get(outcome, 0)) + 1
		if outcome == "half" or outcome == "take":
			counts["lands"] = int(counts["lands"]) + 1
		if outcome == "slip" or outcome == "catch":
			counts["avoided"] = int(counts["avoided"]) + 1
	return counts


## The direction Jermont asked for, measured over all 100 chance rolls with
## the same attack and environment: low awareness takes more blows than high
## awareness, and a stronger attacker is harder to evade and block.
func _test_direction_rates() -> void:
	var high := _outcome_counts(_high_defender(), _weak_attacker(), _good_env())
	var low := _outcome_counts(_low_defender(), _weak_attacker(), _good_env())
	var strong := _outcome_counts(_high_defender(), _strong_attacker(), _good_env())
	print(
		(
			"AWARENESS DIRECTION: high awareness lands %d/100 (slip %d, catch %d, half %d, take %d); low awareness lands %d/100 (slip %d, catch %d, half %d, take %d)"
			% [
				int(high["lands"]),
				int(high["slip"]),
				int(high["catch"]),
				int(high["half"]),
				int(high["take"]),
				int(low["lands"]),
				int(low["slip"]),
				int(low["catch"]),
				int(low["half"]),
				int(low["take"]),
			]
		)
	)
	print(
		(
			"AWARENESS ATTACKER: weak skill lands %d/100 (evaded %d, blocked %d); strong skill lands %d/100 (evaded %d, blocked %d)"
			% [
				int(high["lands"]),
				int(high["slip"]),
				int(high["catch"]),
				int(strong["lands"]),
				int(strong["slip"]),
				int(strong["catch"]),
			]
		)
	)
	_check(
		int(low["lands"]) > int(high["lands"]),
		"low awareness did not land more often than high awareness: %d vs %d"
		% [int(low["lands"]), int(high["lands"])]
	)
	_check(
		int(strong["slip"]) < int(high["slip"])
		or int(strong["avoided"]) < int(high["avoided"]),
		"a stronger attacker was not harder to evade: %d vs %d avoided"
		% [int(strong["avoided"]), int(high["avoided"])]
	)
	_check(
		int(strong["lands"]) > int(high["lands"]),
		"a stronger attacker did not land more often: %d vs %d"
		% [int(strong["lands"]), int(high["lands"])]
	)


func _test_plain_log_lines() -> void:
	var read := Awareness.read(_high_defender(), _weak_attacker(), _good_env(), 10, awareness)
	var line := Awareness.outcome_line(
		awareness, "slip", true, "you", "Rook", "Move One", String(read.get("reason_line", ""))
	)
	_check(line.begins_with("PLACEHOLDER:"), "the slip log line is not placeholder data: " + line)
	_check(line.contains("step aside"), "the slip log line does not say the player steps aside: " + line)
	_check(line.contains("clear weather"), "the slip log line does not say why the read went well: " + line)
	var take := Awareness.outcome_line(
		awareness, "take", true, "you", "Rook", "Move One", "PLACEHOLDER: Read 5% (roll 80)."
	)
	_check(take.contains("take it on the arm"), "the take log line does not say the blow landed: " + take)
	var other := Awareness.outcome_line(
		awareness, "catch", false, "Foe", "you", "Move One", "PLACEHOLDER: Read 60% (roll 10)."
	)
	_check(other.contains("Foe catches it cleanly"), "the other-side log line does not name the defender: " + other)


func _table_fight() -> Fight:
	var party: Dictionary = Rules.new_party(["vanguard"], roles, {})
	var f := Fight.new()
	f.start_training(7, "you", "vanguard", party, roles, rpg_skills, {}, 3)
	f.auto_npc = false
	f.env = {
		"ground": {"base": "road", "condition": "dry"},
		"light": "day",
		"cover": [],
		"weather": "clear",
		"space": "open_road",
		"crowd": "quiet",
	}
	f.set_distance(2)
	return f


func _set_high_left(f: Fight) -> void:
	var left: Dictionary = f.fighters["left"]
	left["stats"]["wits"] = 6
	left["balance"] = 6
	left["skills"]["fight hand to hand"] = 5
	var state := {}
	for id: String in Tiers.skill_ids(tiers):
		state[id] = {"tier": 4, "progress": 0.0, "proof": []}
	Tiers.commit(left, state, tiers)
	f._refresh_tier_growth("left", left)


func _set_weak_right(f: Fight) -> void:
	var right: Dictionary = f.fighters["right"]
	right["skills"]["fight hand to hand"] = 1
	right["tier_strength"] = 1
	right["stats"]["wits"] = 1


func _set_strong_right(f: Fight) -> void:
	var right: Dictionary = f.fighters["right"]
	right["skills"]["fight hand to hand"] = 5
	right["tier_strength"] = 5
	right["stats"]["wits"] = 6


func _test_fight_wiring_and_skill_use() -> void:
	var f := _table_fight()
	_set_high_left(f)
	_set_weak_right(f)
	f.fighters["right"]["phase"] = "windup"
	var move: Dictionary = f._table_move_from_def(f.table_move_def("m1"))
	var slip := f.awareness_read("left", "right", move, 10)
	_check(
		String(slip.get("outcome", "")) == "slip",
		"the server fight did not slip a weak attack at high awareness: " + str(slip)
	)
	var strong_f := _table_fight()
	_set_high_left(strong_f)
	_set_strong_right(strong_f)
	strong_f.fighters["right"]["phase"] = "windup"
	var strong_move: Dictionary = strong_f._table_move_from_def(strong_f.table_move_def("m1"))
	var strong_read := strong_f.awareness_read("left", "right", strong_move, 10)
	_check(
		int(strong_read.get("score", 0)) < int(slip.get("score", 0)),
		"the fight did not lower the read for a strong attacker"
	)
	_check(
		String(strong_read.get("outcome", "")) == "take",
		"the fight let a strong attacker's blow slip at the same roll: " + str(strong_read)
	)
	# The same high-awareness body on mud in the dark takes the weak attack.
	var bad_f := _table_fight()
	_set_high_left(bad_f)
	_set_weak_right(bad_f)
	bad_f.fighters["right"]["phase"] = "active"
	bad_f.env = {
		"ground": {"base": "road", "condition": "mud"},
		"light": "night",
		"cover": [],
		"weather": "rain",
		"space": "cornered",
		"crowd": "quiet",
		"walls": 1,
	}
	bad_f.set_distance(0)
	var bad_move: Dictionary = bad_f._table_move_from_def(bad_f.table_move_def("m1"))
	var bad_read := bad_f.awareness_read("left", "right", bad_move, 1)
	_check(
		String(bad_read.get("outcome", "")) == "take",
		"the fight let a good fighter read cleanly on mud in the dark: " + str(bad_read)
	)
	# A successful read raises the skills that shape awareness and writes a
	# plain line with its reasons. The fight draws the roll from its own stream.
	var apply_f := _table_fight()
	_set_high_left(apply_f)
	_set_weak_right(apply_f)
	apply_f.fighters["right"]["phase"] = "windup"
	var left: Dictionary = apply_f.fighters["left"]
	var before_health := int(left["health"])
	var before_guard := Tiers.raw_progress(left, "guarding", tiers)
	var before_notice := Tiers.raw_progress(left, "notice", tiers)
	var chosen_seed := 1
	for seed_try in 500:
		var probe := RandomNumberGenerator.new()
		probe.seed = seed_try * 15485863 + 977
		if probe.randi_range(1, 100) <= 15:
			chosen_seed = seed_try
			break
	apply_f.awareness_rng.seed = chosen_seed * 15485863 + 977
	var applied := apply_f._awareness_defend("right", "left", move, "Move One")
	_check(
		String(applied.get("outcome", "")) == "slip" and bool(applied.get("handled", false)),
		"the server fight did not apply a slip: " + str(applied)
	)
	_check(int(left["health"]) == before_health, "a slip changed the defender's health")
	var log_text := JSON.stringify(apply_f.log)
	_check(log_text.contains("step aside"), "the fight log does not say the defender stepped aside: " + log_text)
	_check(log_text.contains("clear weather"), "the fight log does not give the reason for the read: " + log_text)
	_check(
		Tiers.raw_progress(left, "guarding", tiers) > before_guard,
		"a successful read did not add guarding tier practice"
	)
	_check(
		Tiers.raw_progress(left, "notice", tiers) > before_notice,
		"a successful read did not add notice tier practice"
	)
	# A failed read takes the hit and does not claim a skill gain.
	var weak_f := Fight.new()
	var weak_party: Dictionary = Rules.new_party(["vanguard"], roles, {})
	weak_f.start_npc(7, "you", "vanguard", weak_party, roles, rpg_skills)
	weak_f.auto_npc = false
	weak_f.env = bad_f.env.duplicate(true)
	weak_f.set_distance(0)
	weak_f.fighters["right"]["phase"] = "active"
	var low_left: Dictionary = weak_f.fighters["left"]
	low_left["stats"]["wits"] = 1
	low_left["balance"] = 1
	var low_state := {}
	for id: String in Tiers.skill_ids(tiers):
		low_state[id] = {"tier": 1, "progress": 0.0, "proof": []}
	Tiers.commit(low_left, low_state, tiers)
	var low_move: Dictionary = weak_f._table_move_from_def(weak_f.table_move_def("m1"))
	var low_before := Tiers.raw_progress(low_left, "guarding", tiers)
	var taken := weak_f._awareness_defend("right", "left", low_move, "Move One")
	_check(
		String(taken.get("outcome", "")) == "take" and not bool(taken.get("handled", false)),
		"the server fight did not leave a low-awareness hit to land: " + str(taken)
	)
	var take_note := String(taken.get("note", ""))
	_check(take_note.contains("take it on the arm"), "the failed read note does not say the blow landed: " + take_note)
	_check(take_note.contains("mud footing"), "the failed read note does not name the mud: " + take_note)
	_check(
		Tiers.raw_progress(low_left, "guarding", tiers) <= low_before,
		"a failed read added guarding tier practice"
	)


func _test_no_input_commands_block_or_evade() -> void:
	var controls = Controls.new("")
	_check(Controls.actions().size() > 0, "the controls list is empty")
	for action: Dictionary in Controls.actions():
		var action_id := String(action.get("id", ""))
		for text: String in [
			action_id,
			String(action.get("name", "")),
			String(action.get("description", "")),
		]:
			var low := text.to_lower()
			_check(
				not low.contains("block") and not low.contains("evade"),
				"an input action names block or evade: " + text
			)
		_check(
			not InputMap.has_action("block") and not InputMap.has_action("evade"),
			"the InputMap has a block or evade action"
		)
	var f := _table_fight()
	for fid: String in ["left", "right"]:
		for raw: Variant in f.button_defs(fid):
			if typeof(raw) != TYPE_DICTIONARY:
				continue
			var button: Dictionary = raw
			for text: String in [String(button.get("id", "")), String(button.get("label", ""))]:
				var low := text.to_lower()
				_check(
					not low.contains("block") and not low.contains("evade"),
					"a fight button names block or evade: " + text
				)
	var state: Dictionary = f.state_for("you")
	for raw: Variant in state.get("buttons", []):
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var button: Dictionary = raw
		var text := (String(button.get("id", "")) + " " + String(button.get("label", ""))).to_lower()
		_check(
			not text.contains("block") and not text.contains("evade"),
			"a fight state button names block or evade: " + text
		)
	for raw: Variant in state.get("picks", {}).get("offers", []):
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var card: Dictionary = raw
		var text := (String(card.get("id", "")) + " " + String(card.get("label", ""))).to_lower()
		_check(
			not text.contains("block") and not text.contains("evade"),
			"a fight pick card names block or evade: " + text
		)
	# The fight's player answers are still only ring, pick and move. No ring
	# choice is block or evade.
	for raw: Variant in Fight.RING_CHOICES:
		var choice := String(raw).to_lower()
		_check(not choice.contains("block") and not choice.contains("evade"), "a ring choice is block or evade: " + choice)
	var source := FileAccess.get_file_as_string(FIGHT_RES).to_lower()
	for action_key: String in ["\"id\": \"block\"", "\"id\": \"evade\"", "action_id == \"block\"", "action_id == \"evade\""]:
		_check(not source.contains(action_key), "fight.gd has a command named block or evade: " + action_key)
	var controls_source := FileAccess.get_file_as_string("res://controls/controls.gd").to_lower()
	_check(
		not controls_source.contains("fight_block") and not controls_source.contains("fight_evade"),
		"controls.gd has a block or evade input action"
	)
	var view_source := FileAccess.get_file_as_string("res://fight/fight_view.gd").to_lower()
	_check(
		not view_source.contains("block_button") and not view_source.contains("evade_button")
		and not view_source.contains("try_block") and not view_source.contains("try_evade"),
		"fight_view.gd has a block or evade control"
	)


func _test_server_refuses_block_and_evade_lines() -> void:
	var world = WorldScene.instantiate()
	world.listen = false
	world.store_data = false
	world.chapter_path = CHAPTER
	root.add_child(world)
	if world.rules == null:
		_fail("the world did not start for the block and evade refusal check")
		return
	world.rules.join("tester", 0)
	var before := JSON.stringify(world.rules.view("tester"))
	for pair: Array in [
		["block", {}],
		["evade", {}],
		["fight_block", {}],
		["fight_evade", {}],
		["fight_move", {"id": "block"}],
		["fight_move", {"id": "evade"}],
		["fight_move", {"id": "table:block"}],
		["fight_move", {"id": "table:evade"}],
	]:
		var answer: Dictionary = world.rules.handle("tester", String(pair[0]), pair[1], 0)
		_check(
			not bool(answer.get("changed", true)),
			"the block or evade command changed the world: " + str(pair)
		)
		_check(
			not String(answer.get("ignored", "")).is_empty(),
			"the block or evade command was not refused with one plain line: " + str(pair)
		)
	_check(
		JSON.stringify(world.rules.view("tester")) == before,
		"a block or evade command changed the player view"
	)
	for phrase: String in ["block", "evade"]:
		for action: Dictionary in Controls.actions():
			_check(
				not String(action.get("id", "")).to_lower().contains(phrase),
				"a command or key binding exists for " + phrase
			)
	world.queue_free()
	await process_frame
