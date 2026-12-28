# gdlint: disable=max-file-lines, max-returns, max-line-length
extends SceneTree
## Headless check for pet pairing at the pet house and created hybrid animals.
## It proves one valid pair makes exactly one hybrid with the stated
## inheritance, every refusal reason fires with no state change, no hybrid is
## made when the cost is not paid, the same pair inside either cooldown is
## refused, the maker tames a created hybrid more easily than anyone else, the
## panel only asks and shows the server answer, and a deliberately wrong
## expected value fails while the restored check passes. The hybrid bloodline
## case set proves paired hybrids can be parents, depth grows one per
## generation to bloodline_limit, two generation inheritance follows the
## stated rule, every bloodline refusal fires, and removing the depth cap in
## a test copy fails then is restored.
##
##   godot --headless --path game --script res://tests/hybrid_check.gd
##
## Prints one line per case and finishes with
## "HYBRID BLOODLINE OK (<cases> cases, <refusals> refusals, self-break failed then restored)"
## and "HYBRID CHECK OK (<cases> cases, <refusals> refusals)".

const WorldRules := preload("res://server/world_rules.gd")
const RpgMethod := preload("res://rpg/method.gd")
const PetPanelScene := preload("res://rpg/pet_panel.tscn")
const CHAPTER := "res://chapters/chapter_01.json"

var failures: Array = []
var case_count := 0
var refusal_count := 0
var bloodline_case_count := 0
var bloodline_refusal_count := 0


class FakeHost extends Node:
	var controls = {}
	var view: Dictionary = {}
	var sent: Array = []

	func town_visible() -> bool:
		return true

	func game_visible() -> bool:
		return false

	func send(action: String, payload: Dictionary) -> void:
		sent.append({"action": action, "payload": payload.duplicate(true)})


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var valid := _test_valid_pair_and_inheritance()
	if not valid.is_empty():
		await _test_panel_asks_server(valid["rules"], valid["a"], valid["b"], valid["hybrid_pet_id"])
		_test_maker_tames_easier(valid["rules"], valid["hybrid"], valid["role"])
		_test_self_break_expected_value(valid["hybrid"], valid["rules"])
		_test_cooldown_refusals(valid["rules"], valid["a"], valid["b"])
	_test_refusal_not_owned()
	_test_refusal_same_pet()
	_test_refusal_actor_too_far()
	_test_refusal_pet_not_at_house()
	_test_refusal_cost_not_met()
	_test_hybrid_bloodline()
	if failures.is_empty():
		print(
			"HYBRID BLOODLINE OK (%d cases, %d refusals, self-break failed then restored)"
			% [bloodline_case_count, bloodline_refusal_count]
		)
		print("HYBRID CHECK OK (%d cases, %d refusals)" % [case_count, refusal_count])
		quit(0)
		return
	for failure: String in failures:
		printerr("HYBRID CHECK FAIL: " + failure)
	quit(1)


func _case(name: String, ok: bool, detail := "") -> bool:
	case_count += 1
	if ok:
		print("HYBRID CHECK CASE " + name + ": PASS")
		return true
	print("HYBRID CHECK CASE " + name + ": FAIL")
	failures.append(name + ": " + detail)
	printerr("HYBRID CHECK FAIL: " + name + ": " + detail)
	return false


func _refusal_case(name: String, ok: bool, detail := "") -> void:
	if _case(name, ok, detail):
		refusal_count += 1


func _bloodline_case(name: String, ok: bool, detail := "") -> bool:
	bloodline_case_count += 1
	return _case("hybrid_bloodline " + name, ok, detail)


func _bloodline_refusal(name: String, ok: bool, detail := "") -> void:
	if _bloodline_case("refusal " + name, ok, detail):
		refusal_count += 1
		bloodline_refusal_count += 1


func _test_valid_pair_and_inheritance() -> Dictionary:
	var setup := _new_world(["hearth_hound", "bramble_cat"])
	if setup.is_empty():
		_case("valid pair makes one hybrid", false, "world setup failed")
		return {}
	var rules = setup["rules"]
	var role := String(setup["role"])
	var a: Dictionary = setup["pets"][0]
	var b: Dictionary = setup["pets"][1]
	var a_id := String(a.get("id", ""))
	var b_id := String(b.get("id", ""))
	var tun: Dictionary = rules.hybrids.tuning
	var cost := int(tun.get("cost", 0))
	var wallet_before: int = rules.shop.wallet_of("Ash")
	var before_count := (rules.pets.ensure_state(_character(rules, "Ash")).get("list", []) as Array).size()
	var ans := _handle(rules, "Ash", "pet_pair", {"pet_a": a_id, "pet_b": b_id}, 100.0)
	var state: Dictionary = rules.pets.ensure_state(_character(rules, "Ash"))
	var list: Array = state.get("list", [])
	var hybrids: Array = []
	for raw: Variant in list:
		if typeof(raw) == TYPE_DICTIONARY and bool((raw as Dictionary).get("is_hybrid", false)):
			hybrids.append(raw)
	var hybrid: Dictionary = hybrids[0] if hybrids.size() == 1 else {}
	var wallet_after: int = rules.shop.wallet_of("Ash")
	var name_ok := String(hybrid.get("name", "")) == "Hearth Hound x Bramble Cat"
	var count_ok := bool(ans.get("ok", false)) and bool(ans.get("changed", false)) and list.size() == before_count + 1 and hybrids.size() == 1
	_case(
		"valid pair makes one hybrid",
		count_ok and name_ok and wallet_after == wallet_before - cost and int(ans.get("cost", 0)) == cost,
		"ans=%s list=%d hybrids=%d name=%s wallet=%d->%d cost=%d" % [
			str(ans.get("line", "")), list.size(), hybrids.size(), String(hybrid.get("name", "")), wallet_before, wallet_after, cost
		]
	)
	if hybrid.is_empty():
		return {}
	var inheritance_ok := _inheritance_ok(hybrid, rules.hybrids)
	_case(
		"inheritance follows the stated higher lower rule",
		inheritance_ok,
		"traits=" + str(hybrid.get("traits", []))
	)
	# Every line of the hybrid data names a parent, or names the new trait as
	# coming from neither parent.
	var lines: Array = hybrid.get("lines", [])
	var lines_ok := not lines.is_empty()
	for raw_line: Variant in lines:
		if typeof(raw_line) != TYPE_DICTIONARY:
			lines_ok = false
			continue
		var line: Dictionary = raw_line
		if String(line.get("parent", "")).is_empty():
			lines_ok = false
	var parents: Array = hybrid.get("parents", [])
	var parents_ok := parents.size() == 2
	for raw_parent: Variant in parents:
		var parent: Dictionary = raw_parent
		for key: String in ["pet_id", "name", "species", "species_name"]:
			if String(parent.get(key, "")).is_empty():
				parents_ok = false
	_case(
		"a parent is listed on every line of hybrid data",
		lines_ok and parents_ok and hybrid.get("parent_lines", []).size() == 2,
		"lines=%s parents=%s" % [str(lines), str(parents)]
	)
	var new_trait: Dictionary = hybrid.get("new_trait", {})
	_case(
		"one new trait comes from neither parent",
		not new_trait.is_empty()
			and String(new_trait.get("parent", "")) == "neither"
			and bool(new_trait.get("neither_parent_has", false))
			and not _parent_trait_ids(rules.hybrids, String(a.get("species", ""))).has(String(new_trait.get("trait", "")))
			and not _parent_trait_ids(rules.hybrids, String(b.get("species", ""))).has(String(new_trait.get("trait", ""))),
		"new_trait=" + str(new_trait)
	)
	var view: Dictionary = rules.view("Ash")
	var pet_facts: Dictionary = view.get("pets", {})
	var row_found := false
	for raw_row: Variant in pet_facts.get("pets", []):
		if typeof(raw_row) == TYPE_DICTIONARY and String((raw_row as Dictionary).get("id", "")) == String(hybrid.get("id", "")):
			var row: Dictionary = raw_row
			row_found = (
				bool(row.get("hybrid", false))
				and not (row.get("parent_lines", []) as Array).is_empty()
				and int(row.get("depth", 0)) == 1
				and not String(row.get("lineage_line", "")).is_empty()
			)
	var pairing: Dictionary = pet_facts.get("pairing", {})
	var view_ok := (
		row_found
		and bool(pairing.get("enabled", false))
		and int(pairing.get("cost", 0)) == cost
		and bool(pairing.get("hybrids_can_be_paired", false))
		and not bool(pairing.get("hybrids_cannot_be_paired", true))
		and not pairing.has("now")
	)
	_case("view shows the hybrid, parent lines and pairing settings", view_ok, "row=%s pairing=%s" % [str(row_found), str(pairing)])
	return {
		"rules": rules,
		"a": a_id,
		"b": b_id,
		"hybrid": hybrid,
		"hybrid_pet_id": String(hybrid.get("id", "")),
		"role": role,
	}


func _test_refusal_not_owned() -> void:
	var setup := _new_world(["hearth_hound", "bramble_cat"])
	if setup.is_empty():
		_refusal_case("refusal pet not owned", false, "setup failed")
		return
	var rules = setup["rules"]
	var a: Dictionary = setup["pets"][0]
	var birch_role := String(rules.players["Birch"].get("role", ""))
	var birch_char := _character(rules, "Birch")
	var birch_pet := _capture_pet(rules, birch_char, "mire_troll", "Birch", birch_role)
	if birch_pet.is_empty():
		_refusal_case("refusal pet not owned", false, "could not make a Birch pet")
		return
	# Pet ids start fresh for each character, so give this other player's pet
	# an id that is not in Ash's own pet list.
	birch_pet["id"] = "pet-900001"
	var before_count := (rules.pets.ensure_state(_character(rules, "Ash")).get("list", []) as Array).size()
	var wallet_before: int = rules.shop.wallet_of("Ash")
	var ans := _handle(rules, "Ash", "pet_pair", {"pet_a": String(a.get("id", "")), "pet_b": String(birch_pet.get("id", ""))}, 100.0)
	var after_count := (rules.pets.ensure_state(_character(rules, "Ash")).get("list", []) as Array).size()
	_refusal_case(
		"refusal pet not owned",
		bool(ans.get("refused", false)) and String(ans.get("line", "")).find("do not own") >= 0
			and after_count == before_count and rules.shop.wallet_of("Ash") == wallet_before,
		"ans=" + str(ans)
	)


func _test_refusal_same_pet() -> void:
	var setup := _new_world(["hearth_hound", "bramble_cat"])
	if setup.is_empty():
		_refusal_case("refusal same pet twice", false, "setup failed")
		return
	var rules = setup["rules"]
	var a_id := String((setup["pets"][0] as Dictionary).get("id", ""))
	var before_count := (rules.pets.ensure_state(_character(rules, "Ash")).get("list", []) as Array).size()
	var ans := _handle(rules, "Ash", "pet_pair", {"pet_a": a_id, "pet_b": a_id}, 100.0)
	var after_count := (rules.pets.ensure_state(_character(rules, "Ash")).get("list", []) as Array).size()
	_refusal_case(
		"refusal same pet twice",
		bool(ans.get("refused", false)) and String(ans.get("line", "")).find("two different pets") >= 0 and after_count == before_count,
		"ans=" + str(ans)
	)


func _test_refusal_actor_too_far() -> void:
	var setup := _new_world(["hearth_hound", "bramble_cat"])
	if setup.is_empty():
		_refusal_case("refusal actor too far from pet house", false, "setup failed")
		return
	var rules = setup["rules"]
	var a_id := String((setup["pets"][0] as Dictionary).get("id", ""))
	var b_id := String((setup["pets"][1] as Dictionary).get("id", ""))
	rules.players["Ash"]["map"] = "town"
	rules.players["Ash"]["x"] = 1
	rules.players["Ash"]["y"] = 1
	rules.players["Ash"]["path"] = []
	var ans := _handle(rules, "Ash", "pet_pair", {"pet_a": a_id, "pet_b": b_id}, 100.0)
	_refusal_case(
		"refusal actor too far from pet house",
		bool(ans.get("refused", false)) and String(ans.get("line", "")).find("too far from the pet house") >= 0,
		"ans=" + str(ans)
	)


func _test_refusal_pet_not_at_house() -> void:
	var setup := _new_world(["hearth_hound", "bramble_cat"])
	if setup.is_empty():
		_refusal_case("refusal pet not at the pet house", false, "setup failed")
		return
	var rules = setup["rules"]
	var a_id := String((setup["pets"][0] as Dictionary).get("id", ""))
	var b: Dictionary = setup["pets"][1]
	b["state"] = "wandering"
	b["x"] = rules.pets.wander_tile.x
	b["y"] = rules.pets.wander_tile.y
	var before_count := (rules.pets.ensure_state(_character(rules, "Ash")).get("list", []) as Array).size()
	var ans := _handle(rules, "Ash", "pet_pair", {"pet_a": a_id, "pet_b": String(b.get("id", ""))}, 100.0)
	var after_count := (rules.pets.ensure_state(_character(rules, "Ash")).get("list", []) as Array).size()
	_refusal_case(
		"refusal pet not at pet house",
		bool(ans.get("refused", false)) and String(ans.get("line", "")).find("kept at home at the pet house") >= 0 and after_count == before_count,
		"ans=" + str(ans)
	)


func _test_refusal_cost_not_met() -> void:
	var setup := _new_world(["hearth_hound", "bramble_cat"])
	if setup.is_empty():
		_refusal_case("refusal pairing cost not met", false, "setup failed")
		return
	var rules = setup["rules"]
	var cost := int(rules.hybrids.tuning.get("cost", 0))
	rules.shop.set_wallet("Ash", maxi(0, cost - 1))
	var wallet_before: int = rules.shop.wallet_of("Ash")
	var a_id := String((setup["pets"][0] as Dictionary).get("id", ""))
	var b_id := String((setup["pets"][1] as Dictionary).get("id", ""))
	var before_count := (rules.pets.ensure_state(_character(rules, "Ash")).get("list", []) as Array).size()
	var ans := _handle(rules, "Ash", "pet_pair", {"pet_a": a_id, "pet_b": b_id}, 100.0)
	var state: Dictionary = rules.pets.ensure_state(_character(rules, "Ash"))
	var hybrids := 0
	for raw: Variant in state.get("list", []):
		if typeof(raw) == TYPE_DICTIONARY and bool((raw as Dictionary).get("is_hybrid", false)):
			hybrids += 1
	_refusal_case(
		"refusal pairing cost not met",
		bool(ans.get("refused", false)) and String(ans.get("line", "")).find("cost is not met") >= 0,
		"ans=" + str(ans)
	)
	_case(
		"no hybrid is made when no cost is paid",
		hybrids == 0
			and (state.get("list", []) as Array).size() == before_count
			and rules.shop.wallet_of("Ash") == wallet_before
			and state.get("hybrids", {}) == {"paired_at": {}, "made_at": {}},
		"hybrids=%d count=%d wallet=%d state=%s" % [hybrids, (state.get("list", []) as Array).size(), rules.shop.wallet_of("Ash"), str(state.get("hybrids", {}))]
	)


func _test_cooldown_refusals(rules, a_id: String, b_id: String) -> void:
	var tun: Dictionary = rules.hybrids.tuning
	var pet_cooldown := float(tun.get("pairing_cooldown_seconds", 60.0))
	var pair_cooldown := float(tun.get("pair_hybrid_cooldown_seconds", 180.0))
	if pair_cooldown <= pet_cooldown + 1.0:
		failures.append("placeholder pair cooldown must be longer than the pet pairing cooldown for separate reason checks")
	# Same pet twice is refused before cooldown.
	var same_ans := _handle(rules, "Ash", "pet_pair", {"pet_a": a_id, "pet_b": a_id}, 900.0)
	_refusal_case(
		"refusal same pet twice",
		bool(same_ans.get("refused", false)) and String(same_ans.get("line", "")).find("two different pets") >= 0,
		"ans=" + str(same_ans)
	)
	# Same pair inside pet cooldown is refused.
	var pet_ans := _handle(rules, "Ash", "pet_pair", {"pet_a": a_id, "pet_b": b_id}, 100.0 + pet_cooldown - 1.0)
	_refusal_case(
		"refusal pet paired this cooldown",
		bool(pet_ans.get("refused", false)) and String(pet_ans.get("line", "")).find("That pet was paired too recently") >= 0,
		"ans=" + str(pet_ans)
	)
	var pair_ans := _handle(rules, "Ash", "pet_pair", {"pet_a": a_id, "pet_b": b_id}, 100.0 + pet_cooldown + 1.0)
	_refusal_case(
		"refusal pair hybrid made this cooldown",
		bool(pair_ans.get("refused", false)) and String(pair_ans.get("line", "")).find("already made from this pair too recently") >= 0,
		"ans=" + str(pair_ans)
	)


func _test_hybrid_bloodline() -> void:
	_test_bloodline_depth_and_two_generation_inheritance()
	_test_bloodline_refusals()
	_test_bloodline_self_break()


func _test_bloodline_depth_and_two_generation_inheritance() -> void:
	var setup := _new_world(["reed_wisp", "bramble_cat", "mire_troll", "hearth_hound"])
	if setup.is_empty():
		_bloodline_case("setup", false, "world setup failed")
		return
	var rules = setup["rules"]
	rules.hybrids.tuning["trait_count"] = 6
	var base_a: Dictionary = setup["pets"][0]
	var base_b: Dictionary = setup["pets"][1]
	var base_c: Dictionary = setup["pets"][2]
	var extra: Dictionary = setup["pets"][3]
	var limit := int(rules.hybrids.tuning.get("bloodline_limit", 0))
	var first_ans := _handle(
		rules,
		"Ash",
		"pet_pair",
		{"pet_a": String(base_a.get("id", "")), "pet_b": String(base_b.get("id", ""))},
		100.0
	)
	var gen1: Dictionary = first_ans.get("hybrid", {}) if typeof(first_ans.get("hybrid", {})) == TYPE_DICTIONARY else {}
	var gen1_parent_depths_ok := (gen1.get("parents", []) as Array).size() == 2
	for raw_parent: Variant in gen1.get("parents", []):
		if typeof(raw_parent) != TYPE_DICTIONARY or int((raw_parent as Dictionary).get("depth", -1)) != 0:
			gen1_parent_depths_ok = false
	_bloodline_case(
		"first generation depth is one and records parent depth zero",
		bool(first_ans.get("ok", false))
			and int(first_ans.get("depth", 0)) == 1
			and int(gen1.get("depth", 0)) == 1
			and gen1_parent_depths_ok,
		"ans=%s" % str(first_ans)
	)
	if gen1.is_empty():
		return
	_bloodline_case(
		"first generation inherits the stated higher and lower traits",
		_inheritance_from_records(gen1, rules.hybrids, base_a, base_b),
		"traits=" + str(gen1.get("traits", []))
	)
	# Client supplied traits, new trait and depth are ignored on the second pair.
	var second_ans := _handle(
		rules,
		"Ash",
		"pet_pair",
		{
			"pet_a": String(gen1.get("id", "")),
			"pet_b": String(base_c.get("id", "")),
			"depth": 99,
			"traits": [{"trait": "speed", "value": 999}],
			"new_trait": {"trait": "night_eyes"},
		},
		400.0
	)
	var gen2: Dictionary = second_ans.get("hybrid", {}) if typeof(second_ans.get("hybrid", {})) == TYPE_DICTIONARY else {}
	var gen2_parent_depths: Array = []
	for raw_parent: Variant in gen2.get("parents", []):
		if typeof(raw_parent) == TYPE_DICTIONARY:
			gen2_parent_depths.append(int((raw_parent as Dictionary).get("depth", -1)))
	var gen2_new_trait: Dictionary = gen2.get("new_trait", {}) if typeof(gen2.get("new_trait", {})) == TYPE_DICTIONARY else {}
	_bloodline_case(
		"second generation depth is one deeper than its deepest parent",
		bool(second_ans.get("ok", false))
			and int(second_ans.get("depth", 0)) == 2
			and int(gen2.get("depth", 0)) == 2
			and gen2_parent_depths.has(1)
			and gen2_parent_depths.has(0),
		"ans=%s" % str(second_ans)
	)
	_bloodline_case(
		"server owns child traits new trait and depth over client values",
		not gen2.is_empty()
			and int(gen2.get("depth", 0)) == 2
			and String(gen2_new_trait.get("trait", "")) != "night_eyes"
			and _inheritance_from_records(gen2, rules.hybrids, gen1, base_c),
		"traits=%s new_trait=%s" % [str(gen2.get("traits", [])), str(gen2_new_trait)]
	)
	var before_count := (rules.pets.ensure_state(_character(rules, "Ash")).get("list", []) as Array).size()
	var wallet_before: int = rules.shop.wallet_of("Ash")
	var over_ans := _handle(
		rules,
		"Ash",
		"pet_pair",
		{"pet_a": String(gen2.get("id", "")), "pet_b": String(extra.get("id", ""))},
		800.0
	)
	var after_count := (rules.pets.ensure_state(_character(rules, "Ash")).get("list", []) as Array).size()
	var line := String(over_ans.get("line", ""))
	_bloodline_refusal(
		"depth over limit names the limit and depth with no creation or charge",
		bool(over_ans.get("refused", false))
			and line.find("depth %d" % (limit + 1)) >= 0
			and line.find("limit of %d" % limit) >= 0
			and after_count == before_count
			and rules.shop.wallet_of("Ash") == wallet_before
			and String(gen2.get("paired_with", "")).is_empty()
			and String(extra.get("paired_with", "")).is_empty(),
		"refused=%s depth_text=%s limit_text=%s count=%s wallet=%s gen2_paired=%s extra_paired=%s ans_line=%s limit=%d" % [
			str(bool(over_ans.get("refused", false))),
			str(line.find("depth %d" % (limit + 1)) >= 0),
			str(line.find("limit of %d" % limit) >= 0),
			str(after_count == before_count),
			str(rules.shop.wallet_of("Ash") == wallet_before),
			str(String(gen2.get("paired_with", "")).is_empty()),
			str(String(extra.get("paired_with", "")).is_empty()),
			line,
			limit,
		]
	)


func _test_bloodline_refusals() -> void:
	# Parent and own child.
	var related_setup := _new_world(["hearth_hound", "bramble_cat", "mire_troll"])
	if not related_setup.is_empty():
		var rules = related_setup["rules"]
		var a: Dictionary = related_setup["pets"][0]
		var b: Dictionary = related_setup["pets"][1]
		var made := _handle(rules, "Ash", "pet_pair", {"pet_a": String(a.get("id", "")), "pet_b": String(b.get("id", ""))}, 100.0)
		var child: Dictionary = made.get("hybrid", {}) if typeof(made.get("hybrid", {})) == TYPE_DICTIONARY else {}
		var before_count := (rules.pets.ensure_state(_character(rules, "Ash")).get("list", []) as Array).size()
		var wallet_before: int = rules.shop.wallet_of("Ash")
		var ans := _handle(rules, "Ash", "pet_pair", {"pet_a": String(child.get("id", "")), "pet_b": String(a.get("id", ""))}, 400.0)
		var after_count := (rules.pets.ensure_state(_character(rules, "Ash")).get("list", []) as Array).size()
		_bloodline_refusal(
			"parent and own child are too closely related",
			bool(made.get("ok", false))
				and bool(ans.get("refused", false))
				and String(ans.get("line", "")).find("parent and its own child") >= 0
				and after_count == before_count
				and rules.shop.wallet_of("Ash") == wallet_before,
			"ans=" + str(ans)
		)
	else:
		_bloodline_refusal("parent and own child are too closely related", false, "setup failed")
	# Same pet twice.
	var same_setup := _new_world(["hearth_hound", "bramble_cat"])
	if not same_setup.is_empty():
		var rules = same_setup["rules"]
		var a_id := String((same_setup["pets"][0] as Dictionary).get("id", ""))
		var before_count := (rules.pets.ensure_state(_character(rules, "Ash")).get("list", []) as Array).size()
		var wallet_before: int = rules.shop.wallet_of("Ash")
		var ans := _handle(rules, "Ash", "pet_pair", {"pet_a": a_id, "pet_b": a_id}, 100.0)
		_bloodline_refusal(
			"same pet twice",
			bool(ans.get("refused", false))
				and String(ans.get("line", "")).find("two different pets") >= 0
				and (rules.pets.ensure_state(_character(rules, "Ash")).get("list", []) as Array).size() == before_count
				and rules.shop.wallet_of("Ash") == wallet_before,
			"ans=" + str(ans)
		)
	else:
		_bloodline_refusal("same pet twice", false, "setup failed")
	# Pet already in another pairing.
	var paired_setup := _new_world(["hearth_hound", "bramble_cat", "mire_troll"])
	if not paired_setup.is_empty():
		var rules = paired_setup["rules"]
		var a: Dictionary = paired_setup["pets"][0]
		var b: Dictionary = paired_setup["pets"][1]
		var c: Dictionary = paired_setup["pets"][2]
		var first := _handle(rules, "Ash", "pet_pair", {"pet_a": String(a.get("id", "")), "pet_b": String(b.get("id", ""))}, 100.0)
		var before_count := (rules.pets.ensure_state(_character(rules, "Ash")).get("list", []) as Array).size()
		var wallet_before: int = rules.shop.wallet_of("Ash")
		var ans := _handle(rules, "Ash", "pet_pair", {"pet_a": String(a.get("id", "")), "pet_b": String(c.get("id", ""))}, 400.0)
		_bloodline_refusal(
			"pet already in another pairing",
			bool(first.get("ok", false))
				and bool(ans.get("refused", false))
				and String(ans.get("line", "")).find("already in another pairing") >= 0
				and (rules.pets.ensure_state(_character(rules, "Ash")).get("list", []) as Array).size() == before_count
				and rules.shop.wallet_of("Ash") == wallet_before,
			"ans=" + str(ans)
		)
	else:
		_bloodline_refusal("pet already in another pairing", false, "setup failed")
	# Strayed pet.
	var stray_setup := _new_world(["hearth_hound", "bramble_cat"])
	if not stray_setup.is_empty():
		var rules = stray_setup["rules"]
		var a_id := String((stray_setup["pets"][0] as Dictionary).get("id", ""))
		var b: Dictionary = stray_setup["pets"][1]
		b["state"] = "strayed"
		b["map"] = rules.pets.house_map
		b["x"] = rules.pets.stray_tile.x
		b["y"] = rules.pets.stray_tile.y
		var before_count := (rules.pets.ensure_state(_character(rules, "Ash")).get("list", []) as Array).size()
		var wallet_before: int = rules.shop.wallet_of("Ash")
		var ans := _handle(rules, "Ash", "pet_pair", {"pet_a": a_id, "pet_b": String(b.get("id", ""))}, 100.0)
		_bloodline_refusal(
			"strayed pet is refused",
			bool(ans.get("refused", false))
				and String(ans.get("line", "")).find("kept at home at the pet house") >= 0
				and (rules.pets.ensure_state(_character(rules, "Ash")).get("list", []) as Array).size() == before_count
				and rules.shop.wallet_of("Ash") == wallet_before,
			"ans=" + str(ans)
		)
	else:
		_bloodline_refusal("strayed pet is refused", false, "setup failed")
	# Captive pet caught by another player.
	var captive_setup := _new_world(["hearth_hound", "bramble_cat"])
	if not captive_setup.is_empty():
		var rules = captive_setup["rules"]
		var a: Dictionary = captive_setup["pets"][0]
		var b_id := String((captive_setup["pets"][1] as Dictionary).get("id", ""))
		var role := String(captive_setup["role"])
		var birch_role := String(rules.players["Birch"].get("role", ""))
		var stray_tile: Vector2i = rules.pets.stray_tile
		rules.players["Ash"]["online"] = false
		rules.players["Birch"]["map"] = rules.pets.house_map
		rules.players["Birch"]["x"] = stray_tile.x
		rules.players["Birch"]["y"] = stray_tile.y
		rules.players["Birch"]["path"] = []
		a["state"] = "strayed"
		a["map"] = rules.pets.house_map
		a["x"] = stray_tile.x
		a["y"] = stray_tile.y
		rules.set_pet_seed(41)
		var catch_approach := String(rules.pets._intel_of(String(a.get("species", ""))).get("catch_approach", "quiet"))
		var caught := false
		for attempt in 100:
			var catch_ans: Dictionary = rules.pets.catch_stray(
				rules.party,
				_character(rules, "Birch"),
				birch_role,
				"Birch",
				rules.pets.house_map,
				stray_tile,
				String(a.get("id", "")),
				catch_approach,
				300.0,
				{role: false}
			)
			if bool(catch_ans.get("changed", false)):
				caught = true
				break
		var before_count := (rules.pets.ensure_state(_character(rules, "Ash")).get("list", []) as Array).size()
		var wallet_before: int = rules.shop.wallet_of("Ash")
		var ans := _handle(rules, "Ash", "pet_pair", {"pet_a": String(a.get("id", "")), "pet_b": b_id}, 500.0)
		_bloodline_refusal(
			"captive pet is refused",
			caught
				and bool(ans.get("refused", false))
				and String(ans.get("line", "")).find("do not own") >= 0
				and (rules.pets.ensure_state(_character(rules, "Ash")).get("list", []) as Array).size() == before_count
				and rules.shop.wallet_of("Ash") == wallet_before,
			"caught=%s ans=%s" % [str(caught), str(ans)]
		)
	else:
		_bloodline_refusal("captive pet is refused", false, "setup failed")
	# Pet whose owner is not the requester.
	var owner_setup := _new_world(["hearth_hound", "bramble_cat"])
	if not owner_setup.is_empty():
		var rules = owner_setup["rules"]
		var a_id := String((owner_setup["pets"][0] as Dictionary).get("id", ""))
		var b: Dictionary = owner_setup["pets"][1]
		b["owner"] = "Birch"
		var before_count := (rules.pets.ensure_state(_character(rules, "Ash")).get("list", []) as Array).size()
		var wallet_before: int = rules.shop.wallet_of("Ash")
		var ans := _handle(rules, "Ash", "pet_pair", {"pet_a": a_id, "pet_b": String(b.get("id", ""))}, 100.0)
		_bloodline_refusal(
			"pet owner is not the requester",
			bool(ans.get("refused", false))
				and String(ans.get("line", "")).find("do not own") >= 0
				and (rules.pets.ensure_state(_character(rules, "Ash")).get("list", []) as Array).size() == before_count
				and rules.shop.wallet_of("Ash") == wallet_before,
			"ans=" + str(ans)
		)
	else:
		_bloodline_refusal("pet owner is not the requester", false, "setup failed")
	# Missing or unknown parent.
	var missing_setup := _new_world(["hearth_hound", "bramble_cat"])
	if not missing_setup.is_empty():
		var rules = missing_setup["rules"]
		var a_id := String((missing_setup["pets"][0] as Dictionary).get("id", ""))
		var before_count := (rules.pets.ensure_state(_character(rules, "Ash")).get("list", []) as Array).size()
		var wallet_before: int = rules.shop.wallet_of("Ash")
		var missing_ans := _handle(rules, "Ash", "pet_pair", {"pet_a": a_id, "pet_b": ""}, 100.0)
		var unknown_ans := _handle(rules, "Ash", "pet_pair", {"pet_a": a_id, "pet_b": "pet-999999"}, 100.0)
		var missing_ok := bool(missing_ans.get("refused", false)) and String(missing_ans.get("line", "")).find("Choose two pets") >= 0
		var unknown_ok := bool(unknown_ans.get("refused", false)) and String(unknown_ans.get("line", "")).find("do not own") >= 0
		_bloodline_refusal(
			"missing or unknown parent",
			missing_ok
				and unknown_ok
				and (rules.pets.ensure_state(_character(rules, "Ash")).get("list", []) as Array).size() == before_count
				and rules.shop.wallet_of("Ash") == wallet_before,
			"missing=%s unknown=%s" % [str(missing_ans), str(unknown_ans)]
		)
	else:
		_bloodline_refusal("missing or unknown parent", false, "setup failed")


func _depth_cap_world(limit: int) -> Dictionary:
	var setup := _new_world(["reed_wisp", "bramble_cat", "mire_troll", "hearth_hound"])
	if setup.is_empty():
		return {}
	var rules = setup["rules"]
	rules.hybrids.tuning["bloodline_limit"] = limit
	var a: Dictionary = setup["pets"][0]
	var b: Dictionary = setup["pets"][1]
	var c: Dictionary = setup["pets"][2]
	var d: Dictionary = setup["pets"][3]
	var one := _handle(rules, "Ash", "pet_pair", {"pet_a": String(a.get("id", "")), "pet_b": String(b.get("id", ""))}, 100.0)
	var gen1: Dictionary = one.get("hybrid", {}) if typeof(one.get("hybrid", {})) == TYPE_DICTIONARY else {}
	if gen1.is_empty():
		return {}
	var two := _handle(rules, "Ash", "pet_pair", {"pet_a": String(gen1.get("id", "")), "pet_b": String(c.get("id", ""))}, 400.0)
	var gen2: Dictionary = two.get("hybrid", {}) if typeof(two.get("hybrid", {})) == TYPE_DICTIONARY else {}
	if gen2.is_empty():
		return {}
	return {"rules": rules, "parent": gen2, "other": d}


func _depth_hold_detail(setup: Dictionary, now: float) -> String:
	if setup.is_empty():
		return "empty setup"
	var rules = setup["rules"]
	var parent: Dictionary = setup["parent"]
	var other: Dictionary = setup["other"]
	var before_count := (rules.pets.ensure_state(_character(rules, "Ash")).get("list", []) as Array).size()
	var wallet_before: int = rules.shop.wallet_of("Ash")
	var ans := _handle(rules, "Ash", "pet_pair", {"pet_a": String(parent.get("id", "")), "pet_b": String(other.get("id", ""))}, now)
	var after_count := (rules.pets.ensure_state(_character(rules, "Ash")).get("list", []) as Array).size()
	var limit := int(rules.hybrids.tuning.get("bloodline_limit", 0))
	var line := String(ans.get("line", ""))
	return "refused=%s depth_text=%s limit_text=%s count=%s wallet=%s line=%s limit=%d" % [
		str(bool(ans.get("refused", false))),
		str(line.find("depth %d" % (limit + 1)) >= 0),
		str(line.find("limit of %d" % limit) >= 0),
		str(after_count == before_count),
		str(rules.shop.wallet_of("Ash") == wallet_before),
		line,
		limit,
	]


func _depth_refusal_holds(setup: Dictionary, now: float) -> bool:
	if setup.is_empty():
		return false
	var rules = setup["rules"]
	var parent: Dictionary = setup["parent"]
	var other: Dictionary = setup["other"]
	var before_count := (rules.pets.ensure_state(_character(rules, "Ash")).get("list", []) as Array).size()
	var wallet_before: int = rules.shop.wallet_of("Ash")
	var ans := _handle(rules, "Ash", "pet_pair", {"pet_a": String(parent.get("id", "")), "pet_b": String(other.get("id", ""))}, now)
	var after_count := (rules.pets.ensure_state(_character(rules, "Ash")).get("list", []) as Array).size()
	var limit := int(rules.hybrids.tuning.get("bloodline_limit", 0))
	var line := String(ans.get("line", ""))
	return (
		bool(ans.get("refused", false))
		and line.find("depth %d" % (limit + 1)) >= 0
		and line.find("limit of %d" % limit) >= 0
		and after_count == before_count
		and rules.shop.wallet_of("Ash") == wallet_before
	)


func _test_bloodline_self_break() -> void:
	var capped := _depth_cap_world(2)
	var capped_ok := _depth_refusal_holds(capped, 800.0)
	var uncapped := _depth_cap_world(999)
	var uncapped_ok := _depth_refusal_holds(uncapped, 800.0)
	var capped_detail := _depth_hold_detail(capped, 800.0)
	_bloodline_case(
		"self-break removing the depth cap fails",
		capped_ok and not uncapped_ok,
		"capped=%s uncapped=%s detail=%s" % [str(capped_ok), str(uncapped_ok), capped_detail]
	)
	var restored := _depth_cap_world(2)
	_bloodline_case(
		"self-break restored depth cap passes",
		capped_ok and _depth_refusal_holds(restored, 800.0),
		"restored=%s" % str(_depth_refusal_holds(restored, 800.0))
	)


func _test_maker_tames_easier(rules, hybrid: Dictionary, maker_role: String) -> void:
	var pets = rules.pets
	var maker_char: Dictionary = RpgMethod.new_character()
	var other_char: Dictionary = RpgMethod.new_character()
	var map_id: String = pets.house_map
	var tile: Vector2i = pets.house_tile
	var maker_ans: Dictionary = pets.tame(
		maker_char, map_id, tile, "created_hybrid", "maker_method", 500.0, "Ash", maker_role, hybrid
	)
	var other_ans: Dictionary = pets.tame(
		other_char, map_id, tile, "created_hybrid", "maker_method", 500.0, "Birch", "other_role", hybrid
	)
	var nums: Dictionary = rules.hybrids.tame_numbers(maker_char, hybrid, maker_role, "maker_method")
	var other_nums: Dictionary = rules.hybrids.tame_numbers(other_char, hybrid, "other_role", "maker_method")
	var ok := (
		bool(maker_ans.get("maker", false))
		and not bool(other_ans.get("maker", true))
		and int(maker_ans.get("steps_needed", 0)) < int(other_ans.get("steps_needed", 0))
		and int(maker_ans.get("chance", 0)) > int(other_ans.get("chance", 0))
		and int(nums.get("steps", 0)) < int(other_nums.get("steps", 0))
		and int(nums.get("chance", 0)) > int(other_nums.get("chance", 0))
		and bool(nums.get("approach_ok", false))
	)
	_case(
		"maker tames a created hybrid more easily than anyone else",
		ok,
		"maker=%s other=%s nums=%s other_nums=%s" % [str(maker_ans), str(other_ans), str(nums), str(other_nums)]
	)


func _test_self_break_expected_value(hybrid: Dictionary, rules) -> void:
	var good := _inheritance_ok(hybrid, rules.hybrids)
	var broken := _inheritance_ok(hybrid, rules.hybrids, "strength", 999999)
	_case("self-break wrong expected value fails", good and not broken, "good=%s broken=%s" % [str(good), str(broken)])
	_case("self-break restored expected value passes", good and _inheritance_ok(hybrid, rules.hybrids), "restored=%s" % str(good))


func _test_panel_asks_server(rules, a_id: String, b_id: String, hybrid_id: String) -> void:
	await process_frame
	var host := FakeHost.new()
	root.add_child(host)
	var view: Dictionary = rules.view("Ash")
	host.view = view
	var panel = PetPanelScene.instantiate()
	host.add_child(panel)
	await process_frame
	panel.setup(null)
	panel.show_pets(view.get("pets", {}), "")
	panel.open("pair")
	panel.select_pair(a_id, b_id)
	await process_frame
	var text: String = panel.panel_text()
	var button: Button = panel.action_button("pet_pair")
	var ok_text := (
		text.find("Pair Pets") >= 0
		and text.find("Pair these pets") >= 0
		and text.find("Pairing cooldown") >= 0
		and text.find("can be paired") >= 0
		and text.find("cannot be paired") < 0
	)
	var sent_ok := false
	if button != null:
		host.sent.clear()
		button.pressed.emit()
		await process_frame
		sent_ok = host.sent.size() == 1
		if sent_ok:
			var sent: Dictionary = host.sent[0]
			var payload: Dictionary = sent.get("payload", {})
			sent_ok = (
				String(sent.get("action", "")) == "pet_pair"
				and String(payload.get("pet_a", "")) == a_id
				and String(payload.get("pet_b", "")) == b_id
			)
	_case("panel only asks the server and shows the answer", ok_text and button != null and sent_ok, "text_snip=%s sent=%s" % [text.substr(0, 400), str(host.sent)])
	var lineage_line := ""
	var lineage_row_count := 0
	for raw_row: Variant in view.get("pets", {}).get("pets", []):
		if typeof(raw_row) == TYPE_DICTIONARY and String((raw_row as Dictionary).get("id", "")) == hybrid_id:
			lineage_line = String((raw_row as Dictionary).get("lineage_line", ""))
	panel.set_tab("pets")
	panel.select_pet(hybrid_id)
	await process_frame
	var pet_text: String = panel.panel_text()
	for child: Node in panel.find_children("HybridLineageLine*", "Label", true, false):
		lineage_row_count += 1
	_bloodline_case(
		"panel shows one lineage row with depth parents and limit",
		not lineage_line.is_empty()
			and pet_text.find(lineage_line) >= 0
			and lineage_line.find("depth 1") >= 0
			and lineage_line.find("limit") >= 0
			and lineage_row_count == 1,
		"lineage=%s rows=%d text_snip=%s" % [lineage_line, lineage_row_count, pet_text.substr(0, 400)]
	)
	panel.queue_free()
	host.queue_free()
	await process_frame


func _traits_of_record(hybrids, record: Dictionary) -> Dictionary:
	if bool(record.get("is_hybrid", false)):
		var out: Dictionary = {}
		for raw: Variant in record.get("traits", []):
			if typeof(raw) == TYPE_DICTIONARY:
				out[String((raw as Dictionary).get("trait", ""))] = int((raw as Dictionary).get("value", 0))
		return out
	var species_id := String(record.get("species", ""))
	if hybrids.species_traits.has(species_id) and typeof(hybrids.species_traits[species_id]) == TYPE_DICTIONARY:
		return hybrids.species_traits[species_id]
	return {}


func _inheritance_from_records(hybrid: Dictionary, hybrids, first_record: Dictionary, second_record: Dictionary) -> bool:
	var tun: Dictionary = hybrids.tuning
	var count := int(tun.get("trait_count", 0))
	var rows: Array = hybrid.get("traits", [])
	if rows.size() != count:
		return false
	var first := first_record
	var second := second_record
	if String(second.get("id", "")) < String(first.get("id", "")):
		first = second_record
		second = first_record
	var traits_a := _traits_of_record(hybrids, first)
	var traits_b := _traits_of_record(hybrids, second)
	if traits_a.is_empty() or traits_b.is_empty():
		return false
	var species_a := String(first.get("species", ""))
	var species_b := String(second.get("species", ""))
	for index in rows.size():
		var row: Dictionary = rows[index]
		var definition: Dictionary = hybrids.traits[index]
		var tid := String(definition.get("id", ""))
		if String(row.get("trait", "")) != tid:
			return false
		var higher_better := bool(definition.get("higher_is_better", true))
		var value_a := int(traits_a.get(tid, 0))
		var value_b := int(traits_b.get(tid, 0))
		var pick_first := value_a >= value_b if higher_better else value_a <= value_b
		var expected := value_a if pick_first else value_b
		if int(row.get("value", -1)) != expected:
			return false
		var expected_parent := species_a if pick_first else species_b
		if String(row.get("parent", "")) != expected_parent:
			return false
	var blocked: Dictionary = {}
	for parent: Dictionary in [first, second]:
		var raw_new: Variant = parent.get("new_trait", {})
		if typeof(raw_new) == TYPE_DICTIONARY:
			var parent_new := String((raw_new as Dictionary).get("trait", ""))
			if not parent_new.is_empty():
				blocked[parent_new] = true
	var best_id := ""
	var best_score := -1
	for raw: Variant in hybrids.new_traits:
		var candidate: Dictionary = raw
		if blocked.has(String(candidate.get("id", ""))):
			continue
		var score := int(candidate.get("weight", 0)) * int(tun.get("trait_weight", 1))
		if score > best_score or (score == best_score and String(candidate.get("id", "")) < best_id):
			best_score = score
			best_id = String(candidate.get("id", ""))
	var new_trait: Dictionary = hybrid.get("new_trait", {})
	return String(new_trait.get("trait", "")) == best_id


func _inheritance_ok(hybrid: Dictionary, hybrids, override_trait := "", override_value := 0) -> bool:
	var tun: Dictionary = hybrids.tuning
	var count := int(tun.get("trait_count", 0))
	var rows: Array = hybrid.get("traits", [])
	if rows.size() != count:
		return false
	var parents: Array = hybrid.get("parents", [])
	if parents.size() != 2:
		return false
	var species_a := String((parents[0] as Dictionary).get("species", ""))
	var species_b := String((parents[1] as Dictionary).get("species", ""))
	if not hybrids.species_traits.has(species_a) or not hybrids.species_traits.has(species_b):
		return false
	var traits_a: Dictionary = hybrids.species_traits[species_a]
	var traits_b: Dictionary = hybrids.species_traits[species_b]
	for index in rows.size():
		var row: Dictionary = rows[index]
		var definition: Dictionary = hybrids.traits[index]
		var tid := String(definition.get("id", ""))
		if String(row.get("trait", "")) != tid:
			return false
		var higher_better := bool(definition.get("higher_is_better", true))
		var value_a := int(traits_a.get(tid, 0))
		var value_b := int(traits_b.get(tid, 0))
		var pick_first := value_a >= value_b if higher_better else value_a <= value_b
		var expected := value_a if pick_first else value_b
		if tid == override_trait:
			expected = override_value
		if int(row.get("value", -1)) != expected:
			return false
		var expected_parent := species_a if pick_first else species_b
		if String(row.get("parent", "")) != expected_parent:
			return false
		var expected_rule := "higher" if higher_better else "lower"
		if String(row.get("rule", "")) != expected_rule:
			return false
	var new_trait: Dictionary = hybrid.get("new_trait", {})
	var best_id := ""
	var best_score := -1
	for raw: Variant in hybrids.new_traits:
		var candidate: Dictionary = raw
		var score := int(candidate.get("weight", 0)) * int(tun.get("trait_weight", 1))
		if score > best_score or (score == best_score and String(candidate.get("id", "")) < best_id):
			best_score = score
			best_id = String(candidate.get("id", ""))
	return String(new_trait.get("trait", "")) == best_id


func _parent_trait_ids(hybrids, species_id: String) -> Array:
	var out: Array = []
	if hybrids.species_traits.has(species_id):
		for raw_key: Variant in (hybrids.species_traits[species_id] as Dictionary):
			out.append(String(raw_key))
	return out


func _new_world(species_list: Array) -> Dictionary:
	var rules = WorldRules.new()
	if not rules.start(CHAPTER):
		failures.append("world did not start: " + str(rules.errors))
		return {}
	rules.join("Ash", 1)
	rules.join("Birch", 2)
	_at_house(rules, "Ash")
	_at_house(rules, "Birch")
	rules.set_pet_seed(17)
	var role := String(rules.players["Ash"].get("role", ""))
	var character := _character(rules, "Ash")
	var own: Array = []
	for raw_species: Variant in species_list:
		var pet := _capture_pet(rules, character, String(raw_species), "Ash", role)
		if pet.is_empty():
			failures.append("could not capture " + String(raw_species))
			return {}
		own.append(pet)
	var tun: Dictionary = rules.hybrids.tuning
	rules.shop.set_wallet("Ash", int(tun.get("cost", 0)) * (int(tun.get("bloodline_limit", 2)) + 2))
	return {"rules": rules, "role": role, "pets": own}


func _capture_pet(rules, character: Dictionary, species_id: String, actor_name: String, actor_role: String) -> Dictionary:
	var pets = rules.pets
	var map_id: String = pets.house_map
	var tile: Vector2i = pets.house_tile
	var intel: Dictionary = pets._intel_of(species_id)
	var approach := String(intel.get("capture_approach", "calm"))
	var state: Dictionary = pets.ensure_state(character)
	var before := (state.get("list", []) as Array).size()
	for attempt in 160:
		pets.capture_wild(character, map_id, tile, species_id, approach, 1.0, actor_name, actor_role)
		var list: Array = state.get("list", [])
		if list.size() > before:
			var pet: Dictionary = list[list.size() - 1]
			pet["state"] = "home"
			pet["map"] = map_id
			pet["x"] = tile.x
			pet["y"] = tile.y
			pet["away_seconds"] = 0.0
			return pet
	return {}


func _at_house(rules, who: String) -> void:
	rules.players[who]["map"] = rules.pets.house_map
	rules.players[who]["x"] = rules.pets.house_tile.x
	rules.players[who]["y"] = rules.pets.house_tile.y
	rules.players[who]["path"] = []


func _character(rules, who: String) -> Dictionary:
	var role := String(rules.players[who].get("role", ""))
	return RpgMethod.character(rules.party, role)


func _handle(rules, who: String, action: String, payload: Dictionary, now: float) -> Dictionary:
	rules.now_time = now
	var seq := int(rules.players[who].get("seq", 0)) + 1
	return rules.handle(who, action, payload, seq)
