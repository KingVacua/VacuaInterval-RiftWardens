extends SceneTree
## Headless check of the skill tiers piece: five tiers with large gaps, magic
## with the longest gaps, small practice gain with falloff, server-owned proof
## in play, tier claim refusal, capabilities, the strong enemy profile, the
## skills panel line, and the three fight balance outcomes on a strong enemy:
## a basic user loses, a mastery user with good reads wins, and a careless
## mastery user still loses.
##
##   godot --headless --path game --script res://tests/skill_tiers_check.gd
##
## Prints "SKILL_TIERS OK" and exits 0, or lists the failures and exits 1.

const Fight := preload("res://fight/fight.gd")
const Rules := preload("res://rpg/rules.gd")
const Skills := preload("res://rpg/skills.gd")
const Tiers := preload("res://rpg/skill_tiers.gd")
const Method := preload("res://rpg/method.gd")
const WorldRulesScript := preload("res://server/world_rules.gd")
const WorldScene := preload("res://server/world.tscn")
const CHAPTER := "res://chapters/chapter_01.json"

var failures: Array = []
var roles: Array = []
var rpg_skills: Dictionary = {}
var tiers: Dictionary = {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	roles = Rules.load_roles()
	rpg_skills = Skills.load_skills()
	tiers = Tiers.load_config()
	_test_config()
	_test_practice_and_falloff()
	_test_proof_gate_and_rise()
	_test_capabilities()
	_test_growth_inside_tier()
	_test_panel_line()
	await _test_server_owned_and_hooks()
	_test_strong_enemy_profile()
	_test_three_fight_outcomes()
	if failures.is_empty():
		print("SKILL_TIERS OK")
		quit(0)
		return
	for failure: String in failures:
		printerr("SKILL_TIERS FAIL: " + failure)
	quit(1)


func _fail(line: String) -> void:
	failures.append(line)


func _check(condition: bool, line: String) -> void:
	if not condition:
		_fail(line)


func _test_config() -> void:
	if tiers.is_empty():
		_fail("rpg/skill_tiers.json is missing or invalid")
		return
	var names := Tiers.tier_names(tiers)
	_check(names.size() == 5, "there must be five tier names, not " + str(names.size()))
	for index in names.size():
		_check(
			String(names[index]).begins_with("PLACEHOLDER:"),
			"a tier name is not placeholder data: " + String(names[index])
		)
	for id: String in Skills.load_skills():
		_check(not Tiers.skill_def(id, tiers).is_empty(), "a chapter skill has no tier row: " + id)
	for id: String in ["striking", "guarding", "enduring", "magic", "weapon_smithing"]:
		_check(not Tiers.skill_def(id, tiers).is_empty(), "a special skill has no tier row: " + id)
	var magic_sum := Tiers.tier_gap_sum("magic", tiers)
	for id: String in Tiers.skill_ids(tiers):
		if id == "magic":
			continue
		var other := Tiers.track_def(id, tiers)
		var magic := Tiers.track_def("magic", tiers)
		_check(
			float(magic.get("base_gain_percent", 1.0))
			<= float(other.get("base_gain_percent", 0.0)),
			"magic practice gain is not the smallest: " + id
		)
		_check(magic_sum > Tiers.tier_gap_sum(id, tiers), "magic does not have the longest gaps: " + id)
		for tier: int in range(1, Tiers.MAX_TIER):
			_check(
				Tiers.gap_for(tier, magic) > Tiers.gap_for(tier, other),
				"magic gap %d is not longer than %s" % [tier, id]
			)
	for raw_id: Variant in Tiers.skill_ids(tiers):
		var id := String(raw_id)
		var def := Tiers.skill_def(id, tiers)
		var unlocks: Variant = def.get("unlocks", [])
		_check(
			typeof(unlocks) == TYPE_ARRAY and (unlocks as Array).size() == 4,
			"a skill does not name four tier capabilities: " + id
		)
		if typeof(unlocks) == TYPE_ARRAY:
			for entry: Variant in unlocks:
				if not String(entry).begins_with("PLACEHOLDER:"):
					_fail("a tier capability is not placeholder data: " + id)


func _test_practice_and_falloff() -> void:
	var easy_character := {"skills": {}, "skill_tiers": {}}
	var first := Tiers.practice(easy_character, "run", {"action_tier": 1}, tiers)
	_check(bool(first.get("ok", false)), "a fresh practice was refused")
	_check(
		float(first.get("applied_percent", 0.0)) > 0.0
		and float(first.get("applied_percent", 0.0)) < 2.0,
		"one small practice does not add a small percent: " + str(first)
	)
	_check(
		is_equal_approx(float(Tiers.raw_progress(easy_character, "run", tiers)), float(first.get("applied_percent", 0.0))),
		"practice progress does not match the small percent"
	)
	var hard := Tiers.practice(easy_character, "run", {"action_tier": 5}, tiers)
	_check(
		float(hard.get("applied_percent", 0.0)) > float(first.get("applied_percent", 0.0)),
		"a hard act does not move the bar faster than an easy act"
	)
	var tier_two := {"skills": {}, "skill_tiers": {"run": {"tier": 2, "progress": 0.0, "proof": []}}}
	var easy_after := Tiers.practice(tier_two, "run", {"action_tier": 1}, tiers)
	_check(
		float(easy_after.get("applied_percent", 0.0)) < float(first.get("applied_percent", 0.0)),
		"gain does not fall off when the action becomes easy for the player"
	)
	var capped := {"skills": {}, "skill_tiers": {"run": {"tier": 5, "progress": 0.0, "proof": []}}}
	var top := Tiers.practice(capped, "run", {"action_tier": 5}, tiers)
	_check(not bool(top.get("changed", false)), "mastery still gained practice progress")
	_check(
		not String(tiers.get("lines", {}).get("tier_up", "")).is_empty()
		and String(tiers.get("lines", {}).get("tier_up", "")).begins_with("PLACEHOLDER:"),
		"the tier up line is not placeholder data"
	)


func _test_proof_gate_and_rise() -> void:
	var character := {"skills": {}, "skill_tiers": {}}
	var last := {}
	for _i in 500:
		last = Tiers.practice(character, "run", {"action_tier": 1}, tiers)
		if bool(last.get("awaiting_proof", false)):
			break
	_check(bool(last.get("awaiting_proof", false)), "filling the gap never reached the proof gate")
	_check(Tiers.tier_of(character, "run", tiers) == 1, "a tier rose from a count without proof in play")
	_check(
		Tiers.tier_line(character, "run", tiers).contains("proof needed"),
		"a full bar without proof does not say proof needed: " + Tiers.tier_line(character, "run", tiers)
	)
	var wrong := Tiers.note_proof(character, "run", "land_hit", {"action_tier": 5}, tiers)
	_check(not bool(wrong.get("rose", false)), "the wrong proof event raised the tier")
	_check(Tiers.tier_of(character, "run", tiers) == 1, "wrong proof raised the tier")
	var good := Tiers.note_proof(character, "run", "pass_check", {"action_tier": 1}, tiers)
	_check(bool(good.get("rose", false)), "server proof in play did not raise the tier: " + str(good))
	_check(Tiers.tier_of(character, "run", tiers) == 2, "the tier is not 2 after proof")


func _test_capabilities() -> void:
	var character := {"skills": {}, "skill_tiers": {}}
	var start := Tiers.capability_lines(character, "run", tiers)
	_check((start.get("unlocked", []) as Array).is_empty(), "a basic user already has an unlocked capability")
	_check(
		String(start.get("next", "")).begins_with("PLACEHOLDER:"),
		"the next capability is missing or not placeholder data"
	)
	Tiers.commit(character, {"run": {"tier": 5, "progress": 0.0, "proof": []}}, tiers)
	var top := Tiers.capability_lines(character, "run", tiers)
	_check((top.get("unlocked", []) as Array).size() == 4, "mastery does not unlock all four capabilities")
	_check(String(top.get("next", "")).is_empty(), "mastery still promises a next capability")


func _test_growth_inside_tier() -> void:
	var gap4 := Tiers.gap_for(4, Tiers.track_def("striking", tiers))
	var low := {"skills": {}, "skill_tiers": {"striking": {"tier": 4, "progress": 0.0, "proof": []}}}
	var high := {"skills": {}, "skill_tiers": {"striking": {"tier": 4, "progress": gap4 - 0.01, "proof": []}}}
	var low_growth := Tiers.combat_growth(low, tiers)
	var high_growth := Tiers.combat_growth(high, tiers)
	_check(
		int(high_growth.get("hit_bonus", 0)) > int(low_growth.get("hit_bonus", 0)),
		"repeated use inside a tier does not raise accuracy"
	)
	_check(
		int(high_growth.get("damage_bonus", 0)) > int(low_growth.get("damage_bonus", 0)),
		"repeated use inside a tier does not raise the top step"
	)
	_check(
		int(high_growth.get("repeat_relief", 0)) > int(low_growth.get("repeat_relief", 0)),
		"repeated use inside a tier does not raise uniqueness"
	)
	var basic := Tiers.combat_growth({}, tiers)
	var master := {"skills": {}, "skill_tiers": {}}
	var mastery_state := {}
	for id: String in Tiers.skill_ids(tiers):
		mastery_state[id] = {"tier": 5, "progress": 0.0, "proof": []}
	Tiers.commit(master, mastery_state, tiers)
	var master_growth := Tiers.combat_growth(master, tiers)
	_check(int(basic.get("damage_bonus", 0)) == 0, "a basic user has a damage bonus")
	_check(int(master_growth.get("damage_bonus", 0)) > int(basic.get("damage_bonus", 0)), "mastery does not raise damage")
	_check(int(master_growth.get("hit_bonus", 0)) > int(basic.get("hit_bonus", 0)), "mastery does not raise accuracy")
	_check(int(master_growth.get("guard_bonus", 0)) > int(basic.get("guard_bonus", 0)), "mastery does not raise guard")
	_check(int(master_growth.get("windup_cut", 0)) > int(basic.get("windup_cut", 0)), "mastery does not raise speed")
	_check(int(master_growth.get("miss_cut", 0)) > int(basic.get("miss_cut", 0)), "mastery does not soften a miss")


func _test_panel_line() -> void:
	var character := {"skills": {}, "skill_tiers": {"run": {"tier": 2, "progress": 0.0, "proof": []}}}
	var line := Tiers.tier_line(character, "run", tiers, "level 2, 6 uses to next level")
	_check(line.contains(Tiers.tier_name(2, tiers)), "the panel line has no tier name: " + line)
	_check(line.contains("% to " + Tiers.tier_name(3, tiers)), "the panel line has no progress to the next tier: " + line)
	_check(line.contains("level 2"), "the panel line dropped the legacy level detail: " + line)


func _test_server_owned_and_hooks() -> void:
	var party: Dictionary = Rules.new_party(["vanguard"], roles, {})
	var character: Dictionary = Method.character(party, "vanguard")
	var before := JSON.stringify(character.get("skill_tiers", {}))
	WorldRulesScript.note_tag(party, character, "sneak", 1, {}, {}, rpg_skills)
	for id: String in Skills.for_tag(rpg_skills, "sneak"):
		_check(
			Tiers.raw_progress(character, id, tiers) > 0.0,
			"an accepted chapter act did not add tier practice: " + id
		)
	for id: String in Tiers.skill_ids(tiers):
		if Skills.for_tag(rpg_skills, "sneak").has(id):
			continue
		_check(
			is_equal_approx(Tiers.raw_progress(character, id, tiers), 0.0),
			"an unrelated skill gained practice from a sneak act: " + id
		)
	# A passing check with the gap full gives server proof and raises the tier.
	var gap := Tiers.gap_for(1, Tiers.track_def("run", tiers))
	Tiers.commit(character, {"run": {"tier": 1, "progress": gap, "proof": []}}, tiers)
	var result: Dictionary = WorldRulesScript.apply_check(
		party,
		"vanguard",
		{},
		{"stat": "might", "skill": "run", "skill_level": 1, "target": 0},
		rpg_skills,
		{},
		6
	)
	_check(bool(result.get("pass", false)), "a fixed passing check did not pass: " + str(result))
	_check(
		Tiers.tier_of(character, "run", tiers) == 2,
		"a passing check did not record proof and raise the tier: " + str(character.get("skill_tiers", {}))
	)
	var world = WorldScene.instantiate()
	world.listen = false
	world.store_data = false
	world.chapter_path = CHAPTER
	root.add_child(world)
	if world.rules == null:
		_fail("the world did not start for the tier claim refusal")
		return
	world.rules.join("tester", 0)
	var role := String(world.rules.players["tester"]["role"])
	var online: Dictionary = Method.character(world.rules.party, role)
	Tiers.commit(online, {}, tiers)
	var before_claim := JSON.stringify(online.get("skill_tiers", {}))
	var answer: Dictionary = world.rules.handle(
		"tester",
		"set_skill_tiers",
		{"skill_tiers": {"run": {"tier": 5, "progress": 0.0, "proof": []}}},
		0
	)
	_check(not bool(answer.get("changed", true)), "a client tier claim changed the world")
	_check(
		String(answer.get("ignored", "")) == Fight.SERVER_OWNS,
		"a client tier claim was not refused as server owned: " + str(answer)
	)
	_check(
		JSON.stringify(online.get("skill_tiers", {})) == before_claim,
		"a client tier claim changed the character tier state"
	)
	_check(before != JSON.stringify(online.get("skill_tiers", {})), "the earlier hooks did not touch tier state")
	world.queue_free()
	await process_frame


func _test_strong_enemy_profile() -> void:
	var profile := Tiers.strong_enemy(tiers)
	_check(not profile.is_empty(), "strong_enemy profile is missing")
	var party: Dictionary = Rules.new_party(["vanguard"], roles, {})
	var f := Fight.new()
	f.start_training(7, "you", "vanguard", party, roles, rpg_skills, {}, 3)
	f.make_strong_enemy()
	var right: Dictionary = f.fighters["right"]
	_check(int(right.get("health_max", 0)) == int(profile.get("health", -1)), "strong enemy health does not use the profile")
	_check(int(right.get("strong_damage_bonus", 0)) == int(profile.get("damage_bonus", -1)), "strong enemy damage bonus does not use the profile")
	_check(int(right.get("tier_strength", 0)) == int(profile.get("tier_strength", -1)), "strong enemy tier strength does not use the profile")
	for stat: String in ["might", "wits", "nerve"]:
		_check(
			int(right.get("stats", {}).get(stat, 0)) == int(profile.get("stats", {}).get(stat, -1)),
			"strong enemy stat does not use the profile: " + stat
		)


func _test_three_fight_outcomes() -> void:
	var basic := _fight_with_tier(1, true, 7)
	_check(
		String(basic.get("result", {}).get("winner", "")) == "right",
		"a basic user did not lose to the strong enemy: " + str(_summary(basic))
	)
	var good := _fight_with_tier(5, true, 7)
	_check(
		String(good.get("result", {}).get("winner", "")) == "left",
		"a mastery user with good reads did not beat the strong enemy: " + str(_summary(good))
	)
	_check(
		String(good.get("result", {}).get("reason", "")) == "health",
		"a mastery user with good reads did not win by health: " + str(_summary(good))
	)
	var careless := _fight_with_tier(5, false, 7)
	_check(
		String(careless.get("result", {}).get("winner", "")) == "right",
		"a careless mastery user still beat the strong enemy: " + str(_summary(careless))
	)
	_check(int(basic.get("tier_damage", -1)) == 0, "a basic user had a tier damage bonus")
	_check(int(good.get("tier_damage", 0)) > 0, "a mastery user had no tier damage bonus")
	_check(int(good.get("tier_damage", 0)) == int(careless.get("tier_damage", -1)), "the two mastery runs did not start alike")


func _fight_with_tier(tier: int, good: bool, seed_in: int) -> Dictionary:
	var party: Dictionary = Rules.new_party(["vanguard"], roles, {})
	var character: Dictionary = Method.character(party, "vanguard")
	var state := {}
	for id: String in Tiers.skill_ids(tiers):
		state[id] = {"tier": tier, "progress": 0.0, "proof": []}
	Tiers.commit(character, state, tiers)
	var f := Fight.new()
	f.start_training(seed_in, "you", "vanguard", party, roles, rpg_skills, {}, 3)
	f.make_strong_enemy()
	f.auto_npc = true
	var guard := 0
	while not f.finished and guard < 1200:
		guard += 1
		var left: Dictionary = f.fighters["left"]
		var right: Dictionary = f.fighters["right"]
		if (
			String(left["phase"]) == "idle"
			and not bool(left["staggered"])
			and not bool(left["down"])
		):
			var wanted_ring := "press"
			# Careless: one fixed move and one fixed ring, never a read.
			var wanted_move := "m6"
			if good:
				var desired := String(right.get("move", {}).get("table_id", ""))
				if desired.is_empty():
					desired = f._trainer_desired_move_id()
				wanted_move = String(f.table_move_def(desired).get("beaten_by", "m1"))
				var right_ring := String(right.get("ring_choice", "press"))
				for ring: String in Fight.RING_CHOICES:
					if String(Fight.RING_BEATS.get(ring, "")) == right_ring:
						wanted_ring = ring
			if String(left.get("ring_choice", "")) != wanted_ring or bool(left.get("ring_late", false)):
				f.choose_ring("left", wanted_ring)
			var started := false
			if f.band() != "close":
				started = bool(f.begin_move("left", "close").get("ok", false))
			if not started:
				started = bool(f.begin_move("left", "table:" + wanted_move).get("ok", false))
			if not started and good:
				for mid: String in ["m1", "m6", "m2", "m5", "m3", "m4"]:
					if bool(f.begin_move("left", "table:" + mid).get("ok", false)):
						started = true
						break
			if not started:
				f.begin_move("left", "brace")
		f._advance_one()
	return {
		"result": f.result.duplicate(true),
		"tier_damage": int(f.fighters["left"].get("tier_growth", {}).get("damage_bonus", -1)),
		"left_health": int(f.fighters["left"].get("health", 0)),
		"right_health": int(f.fighters["right"].get("health", 0)),
		"clock": f.clock,
	}


func _summary(fight: Dictionary) -> String:
	return (
		"winner=%s reason=%s left_hp=%d right_hp=%d clock=%d"
		% [
			String(fight.get("result", {}).get("winner", "")),
			String(fight.get("result", {}).get("reason", "")),
			int(fight.get("left_health", 0)),
			int(fight.get("right_health", 0)),
			int(fight.get("clock", 0)),
		]
	)
