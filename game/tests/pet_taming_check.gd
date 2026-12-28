extends SceneTree
# gdlint: disable=max-file-lines, max-returns
## Headless check for data-driven pet taming approaches.
##
## Covers one case per approach against all six intelligence tiers, plain
## refusal reasons, the high-skill gate for ancient and created hybrids, a
## trust drop with a forced wait, a bond boost from a familiar pet, a taming
## skill boost, unchanged time-together bond growth, the server view fields and
## a self-break that fails on purpose then passes when restored.
##
##   godot --headless --path game --script res://tests/pet_taming_check.gd
##
## Prints one PET TAMING CASE line per case and finishes with
## "PET TAMING OK (<cases> cases, <refusals> refusals, <approaches> approaches, self-break failed then restored)".

const WorldRules := preload("res://server/world_rules.gd")
const RpgMethod := preload("res://rpg/method.gd")
const CHAPTER := "res://chapters/chapter_01.json"
const PETS_PATH := "res://world/pets.json"
const APPROACHES := ["slow_approach", "bait_wait", "track_follow", "familiar_lure"]
const TIERS := ["normal", "monster", "cryptid", "fabled", "ancient", "hybrid"]
const SPECIES := {
	"normal": "hearth_hound",
	"monster": "mire_troll",
	"cryptid": "reed_wisp",
	"fabled": "ember_stag",
	"ancient": "old_stone_boar",
	"hybrid": "stitched_hare",
}

var failures: Array = []
var case_count := 0
var refusal_count := 0
var _rules = null


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	_rules = _new_world()
	if _rules == null:
		_case("world setup", false, "world setup failed")
		_finish()
		return
	_test_config_and_view()
	_test_approach_against_tiers()
	_test_plain_refusals()
	_test_trust_drop_and_wait()
	_test_bond_and_time_together()
	_test_skill_boost()
	_test_self_break()
	_finish()


func _finish() -> void:
	if failures.is_empty():
		print(
			"PET TAMING OK (%d cases, %d refusals, %d approaches, self-break failed then restored)"
			% [case_count, refusal_count, APPROACHES.size()]
		)
		quit(0)
		return
	for failure: String in failures:
		printerr("PET TAMING FAIL: " + failure)
	quit(1)


func _case(name: String, ok: bool, detail := "") -> bool:
	case_count += 1
	if ok:
		print("PET TAMING CASE " + name + ": PASS")
		return true
	print("PET TAMING CASE " + name + ": FAIL")
	failures.append(name + ": " + detail)
	printerr("PET TAMING FAIL: " + name + ": " + detail)
	return false


func _new_world():
	var rules = WorldRules.new()
	if not rules.start(CHAPTER):
		failures.append("world did not start: " + str(rules.errors))
		return null
	rules.join("Ash", 1)
	rules.players["Ash"]["map"] = rules.pets.house_map
	rules.players["Ash"]["x"] = rules.pets.house_tile.x
	rules.players["Ash"]["y"] = rules.pets.house_tile.y
	rules.players["Ash"]["path"] = []
	rules.set_pet_seed(17)
	return rules


func _fresh_character() -> Dictionary:
	return RpgMethod.new_character()


func _set_skills(character: Dictionary, high: bool, skill_name := "guarding") -> void:
	var state: Dictionary = _rules.pets.ensure_state(character)
	var uses := 1000 if high else 0
	state["skill"] = {"uses": uses}
	var raw_skills: Variant = character.get("skills", {})
	if typeof(raw_skills) != TYPE_DICTIONARY:
		character["skills"] = {}
	(character["skills"] as Dictionary)[skill_name] = {"uses": uses}


func _tame(character: Dictionary, species_id: String, approach: String, familiar_id := "", hybrid: Dictionary = {}) -> Dictionary:
	_rules.pets.set_seed(3)
	return _rules.pets.tame(
		character,
		_rules.pets.house_map,
		_rules.pets.house_tile,
		species_id,
		approach,
		100.0,
		"Ash",
		"role",
		hybrid,
		familiar_id
	)


func _test_config_and_view() -> void:
	var pets = _rules.pets
	var ids_ok: bool = pets.approach_order.size() >= 4 and pets.approach_order.size() == APPROACHES.size()
	for aid: String in APPROACHES:
		if not pets.approaches_by_id.has(aid):
			ids_ok = false
	var fields_ok := true
	for aid: String in pets.approach_order:
		var row: Dictionary = pets.approaches_by_id[aid]
		for key: String in ["difficulty", "risk_trust_loss_multiplier", "chance_bonus", "bond_bonus_per_point"]:
			if not row.has(key):
				fields_ok = false
		for key: String in ["name", "line", "good_for", "risk"]:
			if String(row.get(key, "")).is_empty():
				fields_ok = false
	_case("four approaches with own difficulty, risk and role", ids_ok and fields_ok, "approaches=" + str(pets.approach_order))
	var tiers_ok: bool = pets.tier_rules_by_id.size() == 6 and pets.creature_tiers_by_id.size() == 6
	for tid: String in TIERS:
		if not pets.tier_rules_by_id.has(tid) or not pets.creature_tiers_by_id.has(tid):
			tiers_ok = false
	_case("six tier rules read against creatures.json tiers", tiers_ok, "tiers=" + str(pets.tier_rule_order))
	var view: Dictionary = _rules.view("Ash").get("pets", {})
	var view_approaches: Array = view.get("taming_approaches", [])
	var species_rows: Array = view.get("species", [])
	var normal_row: Dictionary = {}
	for raw: Variant in species_rows:
		if typeof(raw) == TYPE_DICTIONARY and String((raw as Dictionary).get("id", "")) == "hearth_hound":
			normal_row = raw
	var view_ok: bool = view_approaches.size() == APPROACHES.size() and not normal_row.is_empty()
	if view_ok:
		for raw: Variant in view_approaches:
			var ap: Dictionary = raw
			if String(ap.get("good_for", "")).is_empty() or String(ap.get("risk", "")).is_empty():
				view_ok = false
		if (normal_row.get("tame_allowed_approaches", []) as Array).is_empty():
			view_ok = false
		if String(normal_row.get("tame_tier_reason", "")).is_empty():
			view_ok = false
	_case("view shows approaches, tier rule and plain reason", view_ok, "approaches=" + str(view_approaches.size()) + " species=" + str(species_rows.size()))


func _test_approach_against_tiers() -> void:
	var pets = _rules.pets
	for aid: String in APPROACHES:
		for tier: String in TIERS:
			var character := _fresh_character()
			_set_skills(character, true)
			var ans := _tame(character, String(SPECIES[tier]), aid)
			var rule: Dictionary = pets.tier_rules_by_id.get(tier, {})
			var allowed: bool = rule.has("allowed") and (rule.get("allowed", []) as Array).has(aid)
			var ok := false
			var detail := ""
			if allowed:
				ok = not bool(ans.get("refused", true)) and int(ans.get("chance", -1)) >= 0 and String(ans.get("approach", "")) == aid
				detail = "allowed answer=" + str(ans)
			else:
				refusal_count += 1
				var reason: String = pets.display_name(String(rule.get("reason", "")))
				var line := String(ans.get("line", ""))
				ok = (
					bool(ans.get("refused", false))
					and line.find("wrong for a") >= 0
					and line.find(reason) >= 0
					and (pets.ensure_state(character).get("list", []) as Array).is_empty()
					and (pets.ensure_state(character).get("taming", {}) as Dictionary).is_empty()
				)
				detail = "line=" + line + " reason=" + reason + " ans=" + str(ans)
			_case("%s on %s %s" % [aid, tier, "accepted" if allowed else "refused with reason"], ok, detail)


func _test_plain_refusals() -> void:
	var pets = _rules.pets
	var normal_char := _fresh_character()
	_set_skills(normal_char, true)
	var wrong_normal := _tame(normal_char, "hearth_hound", "track_follow")
	var normal_line := String(wrong_normal.get("line", ""))
	var normal_ok: bool = (
		bool(wrong_normal.get("refused", false))
		and normal_line.find("Track and follow") >= 0
		and normal_line.find("Normal creature") >= 0
		and normal_line.find("Normal creatures tame with patience alone") >= 0
	)
	refusal_count += 1
	_case("normal wrong approach says why in plain words", normal_ok, normal_line)
	var cryptid_char := _fresh_character()
	_set_skills(cryptid_char, true)
	var wrong_cryptid := _tame(cryptid_char, "reed_wisp", "slow_approach")
	var cryptid_line := String(wrong_cryptid.get("line", ""))
	var cryptid_ok: bool = (
		bool(wrong_cryptid.get("refused", false))
		and cryptid_line.find("Slow approach") >= 0
		and cryptid_line.find("Cryptids need tracking or the right lure") >= 0
	)
	refusal_count += 1
	_case("cryptid wrong approach refuses and says why", cryptid_ok, cryptid_line)
	var ancient_char := _fresh_character()
	_set_skills(ancient_char, false)
	var gate_ancient := _tame(ancient_char, "old_stone_boar", "familiar_lure")
	var ancient_line := String(gate_ancient.get("line", ""))
	var ancient_ok: bool = (
		bool(gate_ancient.get("refused", false))
		and ancient_line.find("high awareness or taming skill") >= 0
		and (pets.ensure_state(ancient_char).get("taming", {}) as Dictionary).is_empty()
	)
	refusal_count += 1
	_case("ancient low skill refuses the strongest approach with reason", ancient_ok, ancient_line)
	var hybrid_char := _fresh_character()
	_set_skills(hybrid_char, false)
	var gate_hybrid := _tame(hybrid_char, "stitched_hare", "familiar_lure")
	var hybrid_line := String(gate_hybrid.get("line", ""))
	var hybrid_ok: bool = bool(gate_hybrid.get("refused", false)) and hybrid_line.find("high awareness or taming skill") >= 0
	refusal_count += 1
	_case("created hybrid low skill refuses the strongest approach with reason", hybrid_ok, hybrid_line)
	var aware_char := _fresh_character()
	_set_skills(aware_char, false)
	(aware_char["skills"] as Dictionary)["guarding"] = {"uses": 1000}
	var ancient_aware := _tame(aware_char, "old_stone_boar", "familiar_lure")
	var aware_only_ok := not bool(ancient_aware.get("refused", true))
	var skill_char := _fresh_character()
	_set_skills(skill_char, false)
	(skill_char["skills"] as Dictionary)["guarding"] = {"uses": 0}
	var state_skill: Dictionary = pets.ensure_state(skill_char)
	state_skill["skill"] = {"uses": 1000}
	var ancient_skill := _tame(skill_char, "old_stone_boar", "familiar_lure")
	var skill_only_ok := not bool(ancient_skill.get("refused", true))
	_case("ancient passes with high awareness or high taming skill", aware_only_ok and skill_only_ok, "aware=" + str(ancient_aware) + " skill=" + str(ancient_skill))
	var empty_char := _fresh_character()
	var empty_ans := _tame(empty_char, "hearth_hound", "")
	var empty_ok := bool(empty_ans.get("refused", false)) and String(empty_ans.get("line", "")).find("not a taming approach") >= 0
	refusal_count += 1
	_case("empty approach refuses with plain line", empty_ok, str(empty_ans))
	var missing_char := _fresh_character()
	var missing_ans := _tame(missing_char, "hearth_hound", "slow_approach", "pet-999999")
	var missing_ok := bool(missing_ans.get("refused", false)) and String(missing_ans.get("line", "")).find("not yours") >= 0
	refusal_count += 1
	_case("unknown familiar refuses with plain line", missing_ok, str(missing_ans))
	var away_char := _fresh_character()
	var away_state: Dictionary = pets.ensure_state(away_char)
	var away_pet: Dictionary = pets._new_pet(away_state, "hearth_hound", "Ash", "role", 1.0, 20, 50)
	away_pet["state"] = "strayed"
	away_pet["away_seconds"] = 999.0
	var away_ans := _tame(away_char, "hearth_hound", "slow_approach", String(away_pet.get("id", "")))
	var away_ok := bool(away_ans.get("refused", false)) and String(away_ans.get("line", "")).find("must be at home") >= 0
	refusal_count += 1
	_case("strayed familiar refuses with plain line", away_ok, str(away_ans))


func _seed_for(ok_wanted: bool, approach := "slow_approach", species_id := "hearth_hound") -> int:
	var pets = _rules.pets
	for seed in range(1, 400):
		var probe := _fresh_character()
		_set_skills(probe, false)
		pets.set_seed(seed)
		var ans: Dictionary = pets.tame(probe, pets.house_map, pets.house_tile, species_id, approach, 100.0, "Ash", "role")
		var ok := bool(ans.get("ok", false))
		if ok == ok_wanted:
			return seed
	return 3


func _test_trust_drop_and_wait() -> void:
	var pets = _rules.pets
	var success_seed := _seed_for(true)
	var failure_seed := _seed_for(false)
	var character := _fresh_character()
	_set_skills(character, false)
	pets.set_seed(success_seed)
	var first: Dictionary = pets.tame(
		character,
		pets.house_map,
		pets.house_tile,
		"hearth_hound",
		"slow_approach",
		100.0,
		"Ash",
		"role"
	)
	var after_first_trust := int(first.get("trust", -1))
	pets.set_seed(failure_seed)
	var failed: Dictionary = pets.tame(
		character,
		pets.house_map,
		pets.house_tile,
		"hearth_hound",
		"slow_approach",
		110.0,
		"Ash",
		"role"
	)
	var after_fail_trust := int(failed.get("trust", -1))
	var failure_wait := float(pets._tame_tuning().get("failure_wait_seconds", 0.0))
	var drop_ok: bool = (
		bool(first.get("ok", false))
		and after_first_trust > 0
		and not bool(failed.get("ok", true))
		and not bool(failed.get("refused", true))
		and after_fail_trust < after_first_trust
		and int(failed.get("trust_lost", 0)) > 0
		and float(failed.get("ready_in", 0.0)) >= failure_wait
	)
	_case("failed approach lowers trust and sets a wait", drop_ok, "first=" + str(first) + " failed=" + str(failed))
	pets.set_seed(4)
	var early: Dictionary = pets.tame(
		character,
		pets.house_map,
		pets.house_tile,
		"hearth_hound",
		"slow_approach",
		110.0 + failure_wait - 1.0,
		"Ash",
		"role"
	)
	var early_ok := bool(early.get("refused", false)) and String(early.get("line", "")).find("time") >= 0
	_case("trust wait blocks an early brute-force attempt", early_ok, str(early))


func _test_bond_and_time_together() -> void:
	var pets = _rules.pets
	var low_char := _fresh_character()
	_set_skills(low_char, false)
	var low_state: Dictionary = pets.ensure_state(low_char)
	var low_pet: Dictionary = pets._new_pet(low_state, "hearth_hound", "Ash", "role", 1.0, 20, 10)
	var low_ans := _tame(low_char, "hearth_hound", "slow_approach", String(low_pet.get("id", "")))
	var high_char := _fresh_character()
	_set_skills(high_char, false)
	var high_state: Dictionary = pets.ensure_state(high_char)
	var high_pet: Dictionary = pets._new_pet(high_state, "hearth_hound", "Ash", "role", 1.0, 20, 80)
	var high_ans := _tame(high_char, "hearth_hound", "slow_approach", String(high_pet.get("id", "")))
	var expected_high := mini(
		int(pets._tame_tuning().get("max_bond_chance_bonus", 20)),
		int(floor(80.0 / float(maxi(1, int(pets._tame_tuning().get("bond_chance_divisor", 10)))) * float((pets.approaches_by_id["slow_approach"] as Dictionary).get("bond_bonus_per_point", 1))))
	)
	var bond_ok: bool = (
		int(high_ans.get("chance", 0)) > int(low_ans.get("chance", 0))
		and int(high_ans.get("familiar_bonus", 0)) == expected_high
		and int(low_ans.get("familiar_bonus", 0)) < expected_high
	)
	_case("higher familiar bond raises taming chance", bond_ok, "low=" + str(low_ans) + " high=" + str(high_ans) + " expected=" + str(expected_high))
	var before_bond := int(high_pet.get("bond", 0))
	var before_loyalty := int(high_pet.get("loyalty", 0))
	var time_ans: Dictionary = pets.spend_time(high_char, String(high_pet.get("id", "")), pets.house_map, pets.house_tile, 100.0)
	var time_ok: bool = (
		bool(time_ans.get("changed", false))
		and int(high_pet.get("bond", 0)) > before_bond
		and int(high_pet.get("loyalty", 0)) > before_loyalty
	)
	_case("time together still raises bond and loyalty", time_ok, str(time_ans))


func _test_skill_boost() -> void:
	var pets = _rules.pets
	var low_char := _fresh_character()
	_set_skills(low_char, false)
	var low_ans := _tame(low_char, "hearth_hound", "slow_approach")
	var high_char := _fresh_character()
	_set_skills(high_char, true)
	(high_char["skills"] as Dictionary)["guarding"] = {"uses": 0}
	var high_ans := _tame(high_char, "hearth_hound", "slow_approach")
	var skill_ok: bool = int(high_ans.get("chance", 0)) > int(low_ans.get("chance", 0)) and int(high_ans.get("familiar_bonus", -1)) == 0
	_case("higher taming skill raises taming chance", skill_ok, "low=" + str(low_ans) + " high=" + str(high_ans))


func _wrong_normal_refused(pets) -> bool:
	var character := _fresh_character()
	_set_skills(character, true)
	pets.set_seed(3)
	var ans: Dictionary = pets.tame(
		character,
		pets.house_map,
		pets.house_tile,
		"hearth_hound",
		"track_follow",
		100.0,
		"Ash",
		"role"
	)
	return bool(ans.get("refused", false)) and String(ans.get("line", "")).find("wrong for a") >= 0


func _test_self_break() -> void:
	var pets = _rules.pets
	var good := _wrong_normal_refused(pets)
	var backup: Dictionary = pets.taming_cfg.duplicate(true)
	var tiers: Array = pets.taming_cfg.get("tiers", [])
	if not tiers.is_empty() and typeof(tiers[0]) == TYPE_DICTIONARY:
		(tiers[0] as Dictionary)["allowed"] = ["track_follow"]
	pets._index_taming_cfg()
	var broken := _wrong_normal_refused(pets)
	pets.taming_cfg = backup
	pets._index_taming_cfg()
	var restored := _wrong_normal_refused(pets)
	_case("self-break broken tier rule fails", good and not broken, "good=%s broken=%s" % [str(good), str(broken)])
	_case("self-break restored tier rule passes", good and restored, "good=%s restored=%s" % [str(good), str(restored)])
