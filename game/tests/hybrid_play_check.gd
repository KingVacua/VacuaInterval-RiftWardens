# gdlint: disable=max-file-lines, max-returns, max-line-length
extends SceneTree
## Headless check for created hybrid trait effects in play.
## It proves each inherited trait changes real server behaviour compared with
## a plain pet and the lower-trait parent in the same setup, each new trait
## effect fires, the pet panel rows match the server values, and a deliberately
## wrong expected value fails while the restored check passes.
##
##   godot --headless --path game --script res://tests/hybrid_play_check.gd
##
## Prints one line per case and finishes with
## "HYBRID PLAY CHECK OK (<cases> cases, <trait effects> trait effects, <new trait effects> new trait effects)".

const WorldRules := preload("res://server/world_rules.gd")
const RpgMethod := preload("res://rpg/method.gd")
const PetPanelScene := preload("res://rpg/pet_panel.tscn")
const CHAPTER := "res://chapters/chapter_01.json"

var failures: Array = []
var case_count := 0
var trait_effect_count := 0
var new_trait_effect_count := 0


class FakeHost extends Node:
	var controls = {}
	var view: Dictionary = {}

	func town_visible() -> bool:
		return true

	func game_visible() -> bool:
		return false

	func send(_action: String, _payload: Dictionary) -> void:
		pass


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var main := _make_main()
	if main.is_empty():
		_case("main world setup", false, "world setup failed")
	else:
		var rules = main["rules"]
		var hybrid: Dictionary = main["hybrid"]
		var role := String(main["role"])
		_test_speed(rules, hybrid, main["plain_reed"], role)
		_test_strength(rules, hybrid, main["plain_reed"])
		_test_upkeep(rules, hybrid, main["plain_bramble"], role)
		_test_appetite(rules, hybrid, main["plain_reed"])
		_test_hardiness(rules, hybrid, main["plain_reed"])
		_test_focus(rules, hybrid, main["plain_bramble"], role)
		_test_maker_ear(rules, hybrid, role)
		_test_stitched_coat(rules)
		_test_night_eyes(rules, hybrid)
		await _test_panel_rows(rules, hybrid)
		_test_self_break(rules, hybrid)
	_test_focus_flee_against_plain()
	if failures.is_empty():
		print(
			"HYBRID PLAY CHECK OK (%d cases, %d trait effects, %d new trait effects)"
			% [case_count, trait_effect_count, new_trait_effect_count]
		)
		quit(0)
		return
	for failure: String in failures:
		printerr("HYBRID PLAY CHECK FAIL: " + failure)
	quit(1)


func _case(name: String, ok: bool, detail := "") -> bool:
	case_count += 1
	if ok:
		print("HYBRID PLAY CHECK CASE " + name + ": PASS")
		return true
	print("HYBRID PLAY CHECK CASE " + name + ": FAIL")
	failures.append(name + ": " + detail)
	printerr("HYBRID PLAY CHECK FAIL: " + name + ": " + detail)
	return false


func _new_world(traits_count: int):
	var rules = WorldRules.new()
	if not rules.start(CHAPTER):
		failures.append("world did not start: " + str(rules.errors))
		return null
	rules.join("Ash", 1)
	rules.join("Birch", 2)
	_at_house(rules, "Ash")
	_at_house(rules, "Birch")
	rules.set_pet_seed(17)
	rules.hybrids.tuning["trait_count"] = traits_count
	var cost := int(rules.hybrids.tuning.get("cost", 0))
	rules.shop.set_wallet("Ash", cost * (int(rules.hybrids.tuning.get("bloodline_limit", 2)) + 10) + 100)
	return rules


func _make_main() -> Dictionary:
	var rules = _new_world(6)
	if rules == null:
		return {}
	var role := String(rules.players["Ash"].get("role", ""))
	var reed := _add_pet(rules, "Ash", "reed_wisp")
	var bramble := _add_pet(rules, "Ash", "bramble_cat")
	var plain_reed := _add_pet(rules, "Ash", "reed_wisp")
	var plain_bramble := _add_pet(rules, "Ash", "bramble_cat")
	var ans := _pair(rules, reed, bramble, 100.0)
	var hybrid: Dictionary = ans.get("hybrid", {})
	if hybrid.is_empty():
		failures.append("pairing did not make a hybrid: " + str(ans))
		return {}
	return {
		"rules": rules,
		"role": role,
		"hybrid": hybrid,
		"plain_reed": plain_reed,
		"plain_bramble": plain_bramble,
	}


func _add_pet(rules, who: String, species_id: String) -> Dictionary:
	var role := String(rules.players[who].get("role", ""))
	var character := _character(rules, who)
	var state: Dictionary = rules.pets.ensure_state(character)
	var record: Dictionary = rules.pets._new_pet(state, species_id, who, role, 1.0, 20, 10)
	_reset_pet(record, rules, 20, 10, "home")
	return record


func _add_bare_hybrid(rules, new_trait_id: String) -> Dictionary:
	var role := String(rules.players["Ash"].get("role", ""))
	var character := _character(rules, "Ash")
	var state: Dictionary = rules.pets.ensure_state(character)
	var record: Dictionary = rules.pets._new_pet(state, "created_hybrid", "Ash", role, 2.0, 20, 10)
	record["is_hybrid"] = true
	record["maker"] = "Ash"
	record["maker_role"] = role
	record["traits"] = []
	if new_trait_id.is_empty():
		record["new_trait"] = {}
	else:
		var cfg: Dictionary = rules.hybrids.new_trait_by_id.get(new_trait_id, {})
		record["new_trait"] = {
			"trait": new_trait_id,
			"name": rules.hybrids.plain(String(cfg.get("name", new_trait_id))),
			"line": rules.hybrids.plain(String(cfg.get("line", ""))),
			"parent": "neither",
			"neither_parent_has": true,
		}
	_reset_pet(record, rules, 20, 10, "home")
	return record


func _pair(rules, a: Dictionary, b: Dictionary, now: float) -> Dictionary:
	var character := _character(rules, "Ash")
	var role := String(rules.players["Ash"].get("role", ""))
	return rules.hybrids.pair(
		character,
		"Ash",
		role,
		rules.pets.house_map,
		rules.pets.house_tile,
		String(a.get("id", "")),
		String(b.get("id", "")),
		now,
		rules.shop.wallet_of("Ash"),
		rules.shop
	)


func _reset_pet(record: Dictionary, rules, loyalty: int, bond: int, state_name: String) -> void:
	record["state"] = state_name
	record["map"] = rules.pets.house_map
	record["x"] = rules.pets.house_tile.x
	record["y"] = rules.pets.house_tile.y
	record["away_seconds"] = 0.0
	record["away_loss_acc"] = 0.0
	record["time_with"] = 0.0
	record["time_acc"] = 0.0
	record["time_hour"] = -1
	record["time_hour_loyalty"] = 0
	record["time_hour_bond"] = 0
	record["time_gain_loyalty"] = 0
	record["time_gain_bond"] = 0
	record["loyalty"] = loyalty
	record["bond"] = bond
	for key: String in ["threat_noticed", "threat_band", "threat_action", "threat_chance", "threat_notice_seconds", "threat_line"]:
		record.erase(key)


func _set_strayed(record: Dictionary, rules, loyalty: int, bond: int) -> void:
	_reset_pet(record, rules, loyalty, bond, "strayed")
	record["x"] = rules.pets.stray_tile.x
	record["y"] = rules.pets.stray_tile.y
	record["away_seconds"] = 999.0


func _place(record: Dictionary, rules) -> Dictionary:
	_reset_pet(record, rules, int(record.get("loyalty", 20)), int(record.get("bond", 10)), "home")
	return {"map": rules.pets.house_map, "x": rules.pets.house_tile.x, "y": rules.pets.house_tile.y}


func _trait_value(record: Dictionary, trait_id: String) -> int:
	for raw: Variant in record.get("traits", []):
		if typeof(raw) == TYPE_DICTIONARY and String((raw as Dictionary).get("trait", "")) == trait_id:
			return int((raw as Dictionary).get("value", 0))
	return 0


func _test_speed(rules, hybrid: Dictionary, plain: Dictionary, role: String) -> void:
	var place := _place(hybrid, rules)
	_place(plain, rules)
	var base_step := float(rules.pets._tuning("time_together").get("seconds_per_step", 30.0))
	var expected_step: float = rules.hybrids.speed_step_seconds(hybrid, base_step)
	var value := _trait_value(hybrid, "speed")
	var before_h_l := int(hybrid.get("loyalty", 0))
	var before_h_b := int(hybrid.get("bond", 0))
	var before_p_l := int(plain.get("loyalty", 0))
	var changed: bool = rules.pets.advance_pets(
		rules.party,
		{role: true},
		expected_step + 0.1,
		100.0,
		{role: place}
	)
	var ok: bool = (
		value > 0
		and expected_step < base_step
		and absf(expected_step - maxf(5.0, base_step - float(value))) < 0.01
		and changed
		and int(hybrid.get("loyalty", 0)) > before_h_l
		and int(hybrid.get("bond", 0)) > before_h_b
		and int(plain.get("loyalty", 0)) == before_p_l
	)
	if _case(
		"higher speed hybrid settles faster than plain pet and lower parent",
		ok,
		"value=%d step=%s base=%s hybrid=%d/%d plain=%d" % [
			value, str(expected_step), str(base_step),
			int(hybrid.get("loyalty", 0)), int(hybrid.get("bond", 0)), int(plain.get("loyalty", 0))
		]
	):
		trait_effect_count += 1


func _test_strength(rules, hybrid: Dictionary, plain: Dictionary) -> void:
	_set_strayed(hybrid, rules, 50, 20)
	_set_strayed(plain, rules, 50, 20)
	rules.players["Birch"]["map"] = rules.pets.house_map
	rules.players["Birch"]["x"] = rules.pets.stray_tile.x
	rules.players["Birch"]["y"] = rules.pets.stray_tile.y
	rules.players["Birch"]["path"] = []
	var birch_char := _character(rules, "Birch")
	var birch_role := String(rules.players["Birch"].get("role", ""))
	var seed_value := _fail_seed(99.0)
	rules.pets.set_seed(seed_value)
	var h_ans: Dictionary = rules.pets.catch_stray(
		rules.party, birch_char, birch_role, "Birch", rules.pets.house_map, rules.pets.stray_tile,
		String(hybrid.get("id", "")), "quiet", 200.0, {}
	)
	rules.pets.set_seed(seed_value)
	var p_ans: Dictionary = rules.pets.catch_stray(
		rules.party, birch_char, birch_role, "Birch", rules.pets.house_map, rules.pets.stray_tile,
		String(plain.get("id", "")), "quiet", 200.0, {}
	)
	var value := _trait_value(hybrid, "strength")
	var play: Dictionary = rules.hybrids.play
	var rank_base := 20
	var expected_penalty := value * int(round(float(play.get("strength_catch_chance_per_point", 2))))
	var expected_hybrid := maxi(int(round(float(play.get("strength_catch_chance_floor", 5)))), rank_base - expected_penalty)
	var h_chance := int(h_ans.get("chance", -1))
	var p_chance := int(p_ans.get("chance", -1))
	var detail := "value=%d h=%d p=%d expected=%d seed=%d" % [value, h_chance, p_chance, expected_hybrid, seed_value]
	if _case(
		"higher strength hybrid lowers catch chance than plain pet and lower parent",
		value > 0 and not bool(h_ans.get("ok", true)) and not bool(p_ans.get("ok", true))
			and h_chance == expected_hybrid and p_chance == 41 and h_chance < p_chance,
		detail
	):
		trait_effect_count += 1


func _test_upkeep(rules, hybrid: Dictionary, plain: Dictionary, role: String) -> void:
	var saved_new: Dictionary = (hybrid.get("new_trait", {}) as Dictionary).duplicate(true)
	hybrid["new_trait"] = {}
	_set_strayed(hybrid, rules, 50, 20)
	_set_strayed(plain, rules, 50, 20)
	var ash_char := _character(rules, "Ash")
	var h_ans: Dictionary = rules.pets.call_pet(ash_char, String(hybrid.get("id", "")), 300.0, role)
	var p_ans: Dictionary = rules.pets.call_pet(ash_char, String(plain.get("id", "")), 300.0, role)
	hybrid["new_trait"] = saved_new
	var value := _trait_value(hybrid, "upkeep")
	var play: Dictionary = rules.hybrids.play
	var base_cost := maxi(0, int(rules.pets._tuning("loyalty").get("call_loyalty_cost", 5)))
	var expected_cost := maxi(0, base_cost - value * int(round(float(play.get("upkeep_call_cost_saved_per_point", 1)))))
	var h_cost := int(h_ans.get("loyalty_cost", -1))
	var p_cost := int(p_ans.get("loyalty_cost", -1))
	var ok := (
		value > 0 and h_cost == expected_cost and p_cost == base_cost and h_cost < p_cost
		and int(hybrid.get("loyalty", 0)) == 50 - h_cost and int(plain.get("loyalty", 0)) == 50 - p_cost
	)
	if _case(
		"lower upkeep hybrid costs less to call back than plain pet and lower parent",
		ok,
		"value=%d h_cost=%d p_cost=%d expected=%d" % [value, h_cost, p_cost, expected_cost]
	):
		trait_effect_count += 1


func _test_appetite(rules, hybrid: Dictionary, plain: Dictionary) -> void:
	_reset_pet(hybrid, rules, 20, 10, "home")
	_reset_pet(plain, rules, 20, 10, "home")
	var ash_char := _character(rules, "Ash")
	rules.pets.feed_pet(ash_char, String(hybrid.get("id", "")), rules.pets.house_map, rules.pets.house_tile, 400.0)
	rules.pets.feed_pet(ash_char, String(plain.get("id", "")), rules.pets.house_map, rules.pets.house_tile, 400.0)
	var h_l := int(hybrid.get("loyalty", 0)) - 20
	var h_b := int(hybrid.get("bond", 0)) - 10
	var p_l := int(plain.get("loyalty", 0)) - 20
	var p_b := int(plain.get("bond", 0)) - 10
	var value := _trait_value(hybrid, "appetite")
	var play: Dictionary = rules.hybrids.play
	var base_l := int(round(8.0 * 0.28))
	var base_b := int(round(3.0 * 0.32))
	var missing := maxi(0, int(round(float(play.get("appetite_baseline", 8)))) - value)
	var expected_l := base_l + missing * int(round(float(play.get("appetite_feed_loyalty_bonus_per_point", 1))))
	var every := maxi(1, int(round(float(play.get("appetite_feed_bond_bonus_every_points", 2)))))
	var expected_b := base_b + missing / every
	var ok: bool = value > 0 and h_l == expected_l and h_b == expected_b and h_l > p_l and h_b > p_b
	if _case(
		"lower appetite hybrid gains more from feed than plain pet and lower parent",
		ok,
		"value=%d h=%d/%d p=%d/%d expected=%d/%d" % [value, h_l, h_b, p_l, p_b, expected_l, expected_b]
	):
		trait_effect_count += 1


func _test_hardiness(rules, hybrid: Dictionary, plain: Dictionary) -> void:
	_reset_pet(hybrid, rules, 50, 30, "home")
	_reset_pet(plain, rules, 50, 30, "home")
	var ash_char := _character(rules, "Ash")
	rules.pets.hit_pet(ash_char, String(hybrid.get("id", "")), 0.0, 1)
	rules.pets.hit_pet(ash_char, String(plain.get("id", "")), 0.0, 1)
	var h_l := 50 - int(hybrid.get("loyalty", 0))
	var h_b := 30 - int(hybrid.get("bond", 0))
	var p_l := 50 - int(plain.get("loyalty", 0))
	var p_b := 30 - int(plain.get("bond", 0))
	var value := _trait_value(hybrid, "hardiness")
	var play: Dictionary = rules.hybrids.play
	var percent := mini(int(round(float(play.get("hardiness_hit_reduction_max_percent", 60)))), value * int(round(float(play.get("hardiness_hit_reduction_percent_per_point", 5)))))
	var expected_l := maxi(1, int(round(10.0 * float(100 - percent) / 100.0)))
	var expected_b := maxi(0, int(round(6.0 * float(100 - percent) / 100.0)))
	var ok: bool = value > 0 and h_l == expected_l and h_b == expected_b and h_l < p_l and h_b < p_b
	if _case(
		"higher hardiness hybrid loses less from a blow than plain pet and lower parent",
		ok,
		"value=%d h=%d/%d p=%d/%d expected=%d/%d" % [value, h_l, h_b, p_l, p_b, expected_l, expected_b]
	):
		trait_effect_count += 1


func _test_focus(rules, hybrid: Dictionary, plain: Dictionary, _role: String) -> void:
	var play: Dictionary = rules.hybrids.play
	var value := _trait_value(hybrid, "focus")
	var threat: Dictionary = rules.hybrids.focus_threat_choice(hybrid, {"light": "day"}, 50)
	var expected_notice := maxf(
		float(play.get("focus_notice_seconds_floor", 5.0)),
		float(play.get("focus_notice_seconds_base", 60.0)) - float(value) * float(play.get("focus_notice_seconds_saved_per_point", 2.0))
	)
	var threat_ok: bool = (
		value > 0
		and int(threat.get("effective_focus", 0)) == value
		and absf(float(threat.get("notice_seconds", 0.0)) - expected_notice) < 0.01
		and int(threat.get("chance", 0)) >= int(round(float(play.get("focus_awareness_high_at", 45))))
		and String(threat.get("band", "")) == "high"
		and String(threat.get("action", "")) == "fight"
	)
	# Same setup: the hybrid notices the threat early and fights. Its plain
	# lower-trait parent has no threat response and wanders at the base time.
	_reset_pet(hybrid, rules, 90, 40, "home")
	_reset_pet(plain, rules, 90, 40, "home")
	rules.pets.advance_pets(rules.party, {}, 102.0, 500.0, {}, {"light": "day"})
	var action_ok: bool = (
		String(hybrid.get("state", "")) == "home"
		and bool(hybrid.get("threat_noticed", false))
		and String(hybrid.get("threat_action", "")) == "fight"
		and String(hybrid.get("threat_band", "")) == "high"
		and String(plain.get("state", "")) == "wandering"
	)
	if _case(
		"higher focus hybrid notices early and fights where plain pet and lower parent wander",
		threat_ok and action_ok,
		"value=%d threat=%s hybrid_state=%s plain_state=%s" % [
			value, str(threat), String(hybrid.get("state", "")), String(plain.get("state", ""))
		]
	):
		trait_effect_count += 1


func _test_maker_ear(rules, hybrid: Dictionary, role: String) -> void:
	var new_id := String((hybrid.get("new_trait", {}) as Dictionary).get("trait", ""))
	_set_strayed(hybrid, rules, 50, 20)
	var ans := _handle(rules, "Ash", "pet_call", {"pet": String(hybrid.get("id", ""))}, 600.0)
	var maker_cost: int = rules.hybrids.call_loyalty_cost(hybrid, role, 5)
	var other_cost: int = rules.hybrids.call_loyalty_cost(hybrid, "other_role", 5)
	var ok: bool = (
		new_id == "maker_ear"
		and bool(ans.get("ok", false))
		and int(ans.get("loyalty_cost", -1)) == 0
		and int(hybrid.get("loyalty", 0)) == 50
		and String(hybrid.get("state", "")) == "home"
		and maker_cost == 0
		and other_cost == int(rules.hybrids.upkeep_call_cost(hybrid, 5))
	)
	if _case("new trait maker ear makes the maker's call free", ok, "new=%s ans=%s maker=%d other=%d" % [new_id, str(ans), maker_cost, other_cost]):
		new_trait_effect_count += 1


func _test_stitched_coat(rules) -> void:
	var with_trait := _add_bare_hybrid(rules, "stitched_coat")
	var without := _add_bare_hybrid(rules, "")
	var ash_char := _character(rules, "Ash")
	rules.pets.feed_pet(ash_char, String(with_trait.get("id", "")), rules.pets.house_map, rules.pets.house_tile, 700.0)
	rules.pets.feed_pet(ash_char, String(without.get("id", "")), rules.pets.house_map, rules.pets.house_tile, 700.0)
	var with_b := int(with_trait.get("bond", 0)) - 10
	var without_b := int(without.get("bond", 0)) - 10
	var expected_bonus := int(round(float(rules.hybrids.play.get("stitched_coat_feed_bond_bonus", 1))))
	var ok: bool = expected_bonus > 0 and with_b == without_b + expected_bonus
	if _case("new trait stitched coat adds bond on feed", ok, "with=%d without=%d bonus=%d" % [with_b, without_b, expected_bonus]):
		new_trait_effect_count += 1


func _test_night_eyes(rules, hybrid: Dictionary) -> void:
	var night_rec: Dictionary = hybrid.duplicate(true)
	night_rec["new_trait"] = {
		"trait": "night_eyes",
		"name": "Night eyes",
		"line": "Its eyes catch light in the dark.",
		"parent": "neither",
		"neither_parent_has": true,
	}
	var plain_rec: Dictionary = hybrid.duplicate(true)
	plain_rec["new_trait"] = {}
	var night_choice: Dictionary = rules.hybrids.focus_threat_choice(night_rec, {"light": "night"}, 50)
	var plain_choice: Dictionary = rules.hybrids.focus_threat_choice(plain_rec, {"light": "night"}, 50)
	var day_choice: Dictionary = rules.hybrids.focus_threat_choice(night_rec, {"light": "day"}, 50)
	var bonus := int(round(float(rules.hybrids.play.get("night_eyes_focus_bonus", 3))))
	var base_focus := _trait_value(hybrid, "focus")
	var ok: bool = (
		bonus > 0
		and int(night_choice.get("effective_focus", 0)) == base_focus + bonus
		and int(plain_choice.get("effective_focus", 0)) == base_focus
		and int(day_choice.get("effective_focus", 0)) == base_focus
		and float(night_choice.get("notice_seconds", 99.0)) < float(plain_choice.get("notice_seconds", 0.0))
		and int(night_choice.get("chance", 0)) > int(plain_choice.get("chance", 0))
	)
	if _case(
		"new trait night eyes raises focus in dusk or dark",
		ok,
		"base=%d night=%s plain=%s day=%s" % [base_focus, str(night_choice), str(plain_choice), str(day_choice)]
	):
		new_trait_effect_count += 1


func _test_panel_rows(rules, hybrid: Dictionary) -> void:
	await process_frame
	var view: Dictionary = rules.view("Ash")
	var pets_view: Dictionary = view.get("pets", {})
	var row := _pet_row(pets_view, String(hybrid.get("id", "")))
	var details: Dictionary = rules.hybrids.play_details(hybrid)
	var expected_effects: Array = details.get("trait_effects", [])
	var expected_lines: Array = details.get("trait_effect_lines", [])
	var expected_new_line := String(details.get("new_trait_effect_line", ""))
	var rows_ok: bool = (
		not row.is_empty()
		and bool(row.get("hybrid", false))
		and (row.get("parent_lines", []) as Array).size() == 2
		and (row.get("trait_effects", []) as Array).size() == expected_effects.size()
		and (row.get("trait_effects", []) as Array).size() == 6
		and (row.get("trait_effect_lines", []) as Array) == expected_lines
		and String(row.get("new_trait_effect_line", "")) == expected_new_line
		and not expected_new_line.is_empty()
		and _row_matches_server(rules, hybrid)
	)
	var host := FakeHost.new()
	root.add_child(host)
	host.view = view
	var panel = PetPanelScene.instantiate()
	host.add_child(panel)
	await process_frame
	panel.setup(null)
	panel.show_pets(pets_view, "")
	panel.open("pets")
	panel.select_pet(String(hybrid.get("id", "")))
	await process_frame
	var text: String = panel.panel_text()
	var text_ok: bool = text.find("PLACEHOLDER:") < 0 and text.find("Created hybrid animal") >= 0
	for raw_parent: Variant in row.get("parent_lines", []):
		text_ok = text_ok and text.find(_plain(String(raw_parent))) >= 0
	for raw_line: Variant in expected_lines:
		text_ok = text_ok and text.find(_plain(String(raw_line))) >= 0
	text_ok = text_ok and text.find(_plain(expected_new_line)) >= 0
	_case(
		"panel shows parent lines and each trait effect matching server values",
		rows_ok and text_ok,
		"rows_ok=%s text_ok=%s text=%s" % [str(rows_ok), str(text_ok), text]
	)
	panel.queue_free()
	host.queue_free()
	await process_frame


func _test_self_break(rules, hybrid: Dictionary) -> void:
	var good := _row_matches_server(rules, hybrid)
	var broken := _row_matches_server(rules, hybrid, "speed", 999.0)
	var restored := _row_matches_server(rules, hybrid)
	_case("self-break wrong expected value fails", good and not broken, "good=%s broken=%s" % [str(good), str(broken)])
	_case("self-break restored expected value passes", good and restored, "restored=%s" % str(restored))


func _test_focus_flee_against_plain() -> void:
	var rules = _new_world(6)
	if rules == null:
		_case("focus flee world setup", false, "world failed")
		return
	var hearth := _add_pet(rules, "Ash", "hearth_hound")
	var bramble := _add_pet(rules, "Ash", "bramble_cat")
	var plain := _add_pet(rules, "Ash", "bramble_cat")
	var ans := _pair(rules, hearth, bramble, 100.0)
	var hybrid: Dictionary = ans.get("hybrid", {})
	if hybrid.is_empty():
		_case("focus flee world setup", false, "pair failed: " + str(ans))
		return
	var play: Dictionary = rules.hybrids.play
	var value := _trait_value(hybrid, "focus")
	var threat: Dictionary = rules.hybrids.focus_threat_choice(hybrid, {"light": "day"}, 50)
	_reset_pet(hybrid, rules, 90, 40, "home")
	_reset_pet(plain, rules, 90, 40, "home")
	var notice := float(threat.get("notice_seconds", 0.0))
	rules.pets.advance_pets(rules.party, {}, notice + 0.1, 700.0, {}, {"light": "day"})
	var ok: bool = (
		value == 8
		and int(threat.get("chance", 0)) >= int(round(float(play.get("focus_awareness_middle_at", 32))))
		and String(threat.get("band", "")) == "middle"
		and String(threat.get("action", "")) == "flee"
		and String(hybrid.get("state", "")) == "wandering"
		and String(hybrid.get("threat_action", "")) == "flee"
		and String(plain.get("state", "")) == "home"
	)
	_case(
		"middle focus hybrid flees early where plain lower parent stays home",
		ok,
		"value=%d threat=%s hybrid=%s plain=%s" % [
			value, str(threat), String(hybrid.get("state", "")), String(plain.get("state", ""))
		]
	)


func _row_matches_server(rules, hybrid: Dictionary, override_trait := "", override_value: Variant = null) -> bool:
	var pets_view: Dictionary = rules.view("Ash").get("pets", {})
	var row := _pet_row(pets_view, String(hybrid.get("id", "")))
	if row.is_empty():
		return false
	var rows: Array = row.get("trait_effects", [])
	if rows.size() != int(rules.hybrids.tuning.get("trait_count", 0)):
		return false
	for raw: Variant in rows:
		if typeof(raw) != TYPE_DICTIONARY:
			return false
		var effect_row: Dictionary = raw
		var tid := String(effect_row.get("trait", ""))
		var expected: Variant = _expected_effect(rules, hybrid, tid)
		if tid == override_trait:
			expected = override_value
		if not _same_value(effect_row.get("effect_value", null), expected):
			return false
		if not _same_value(effect_row.get("effect_base", null), _expected_effect_base(rules, hybrid, tid)):
			return false
	return true


func _expected_effect(rules, hybrid: Dictionary, tid: String) -> Variant:
	var play: Dictionary = rules.hybrids.play
	var value := _trait_value(hybrid, tid)
	if tid == "speed":
		var base_step := float(rules.pets._tuning("time_together").get("seconds_per_step", 30.0))
		return maxf(float(play.get("speed_step_seconds_floor", 5.0)), base_step - float(value) * float(play.get("speed_step_seconds_saved_per_point", 1.0)))
	if tid == "strength":
		return value * int(round(float(play.get("strength_catch_chance_per_point", 2))))
	if tid == "upkeep":
		var base_cost := maxi(0, int(rules.pets._tuning("loyalty").get("call_loyalty_cost", 5)))
		return maxi(0, base_cost - value * int(round(float(play.get("upkeep_call_cost_saved_per_point", 1)))))
	if tid == "appetite":
		var base_gains := _base_feed_gains(rules)
		var missing := maxi(0, int(round(float(play.get("appetite_baseline", 8)))) - value)
		var every := maxi(1, int(round(float(play.get("appetite_feed_bond_bonus_every_points", 2)))))
		return {
			"loyalty": int(base_gains.get("loyalty", 0)) + missing * int(round(float(play.get("appetite_feed_loyalty_bonus_per_point", 1)))),
			"bond": int(base_gains.get("bond", 0)) + missing / every,
		}
	if tid == "hardiness":
		var percent := mini(int(round(float(play.get("hardiness_hit_reduction_max_percent", 60)))), value * int(round(float(play.get("hardiness_hit_reduction_percent_per_point", 5)))))
		return {
			"loyalty": maxi(1, int(round(10.0 * float(100 - percent) / 100.0))) if percent > 0 else 10,
			"bond": maxi(0, int(round(6.0 * float(100 - percent) / 100.0))) if percent > 0 else 6,
		}
	if tid == "focus":
		return maxf(
			float(play.get("focus_notice_seconds_floor", 5.0)),
			float(play.get("focus_notice_seconds_base", 60.0)) - float(value) * float(play.get("focus_notice_seconds_saved_per_point", 2.0))
		)
	return null


func _expected_effect_base(rules, hybrid: Dictionary, tid: String) -> Variant:
	var play: Dictionary = rules.hybrids.play
	var value := _trait_value(hybrid, tid)
	if tid == "speed":
		return float(rules.pets._tuning("time_together").get("seconds_per_step", 30.0))
	if tid == "strength":
		return int(round(float(play.get("strength_catch_chance_floor", 5))))
	if tid == "upkeep":
		return maxi(0, int(rules.pets._tuning("loyalty").get("call_loyalty_cost", 5)))
	if tid == "appetite":
		return _base_feed_gains(rules)
	if tid == "hardiness":
		return {"loyalty": 10, "bond": 6}
	if tid == "focus":
		var threat: Dictionary = rules.hybrids.focus_threat_choice(hybrid, {"light": "day"}, 50)
		return int(threat.get("chance", 0))
	return null


func _base_feed_gains(_rules) -> Dictionary:
	return {
		"loyalty": maxi(1, int(round(8.0 * 0.28))),
		"bond": maxi(1, int(round(3.0 * 0.32))),
	}


func _same_value(a: Variant, b: Variant) -> bool:
	if typeof(a) == TYPE_DICTIONARY and typeof(b) == TYPE_DICTIONARY:
		var da: Dictionary = a
		var db: Dictionary = b
		if da.size() != db.size():
			return false
		for key: Variant in da:
			if not db.has(key) or not _same_value(da[key], db[key]):
				return false
		return true
	if (typeof(a) == TYPE_INT or typeof(a) == TYPE_FLOAT) and (typeof(b) == TYPE_INT or typeof(b) == TYPE_FLOAT):
		return absf(float(a) - float(b)) < 0.01
	return a == b


func _pet_row(pets_view: Dictionary, pet_id: String) -> Dictionary:
	for raw: Variant in pets_view.get("pets", []):
		if typeof(raw) == TYPE_DICTIONARY and String((raw as Dictionary).get("id", "")) == pet_id:
			return raw
	return {}


func _fail_seed(threshold: float) -> int:
	for seed_value in range(1, 1000):
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_value
		if rng.randf() * 100.0 >= threshold:
			return seed_value
	return 1


func _character(rules, who: String) -> Dictionary:
	var role := String(rules.players[who].get("role", ""))
	return RpgMethod.character(rules.party, role)


func _at_house(rules, who: String) -> void:
	rules.players[who]["map"] = rules.pets.house_map
	rules.players[who]["x"] = rules.pets.house_tile.x
	rules.players[who]["y"] = rules.pets.house_tile.y
	rules.players[who]["path"] = []


func _handle(rules, who: String, action: String, payload: Dictionary, now: float) -> Dictionary:
	rules.now_time = now
	var seq := int(rules.players[who].get("seq", 0)) + 1
	return rules.handle(who, action, payload, seq)


func _plain(raw: String) -> String:
	var text := raw.strip_edges()
	if text.begins_with("PLACEHOLDER:"):
		text = text.substr("PLACEHOLDER:".length()).strip_edges()
	return text
