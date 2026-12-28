# gdlint: disable=max-file-lines, max-returns, max-line-length
extends SceneTree
## Headless check for every numeric and enum value in the play block of
## game/world/hybrids.json. Each value is set only in an in-memory test copy at
## its floor and ceiling, then a real server action runs twice and the outcome
## must move in the expected direction. A value that changes nothing fails and
## names the value.
##
##   godot --headless --path game --script res://tests/hybrid_play_values_check.gd
##
## Prints one HYBRID PLAY VALUES COVER line per value and finishes with
## "HYBRID PLAY VALUES OK (<values> values covered, <cases> cases, self-break failed then restored, hybrid playthrough swing restored)".

const WorldRules := preload("res://server/world_rules.gd")
const RpgMethod := preload("res://rpg/method.gd")
const CHAPTER := "res://chapters/chapter_01.json"

var failures: Array = []
var case_count := 0
var value_count := 0

var _rules = null
var _role := ""
var _hybrid9: Dictionary = {}
var _hybrid8: Dictionary = {}
var _hybrid4: Dictionary = {}
var _stitched: Dictionary = {}
var _night_eyes: Dictionary = {}
var _catch_seed_a := 1
var _catch_seed_b := 1


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_rules = _new_world(6)
	if _rules == null:
		_case("world setup", false, "world setup failed")
		_finish()
		return
	_role = String(_rules.players["Ash"].get("role", ""))
	if not _build_hybrids():
		_case("hybrid setup", false, "could not make the test hybrids")
		_finish()
		return
	_catch_seed_a = _find_seed_between(8.0, 12.0)
	_catch_seed_b = _find_seed_between(15.0, 24.0)
	var specs := _specs()
	var values := _play_values(_rules)
	var seen: Dictionary = {}
	for item: Dictionary in values:
		var key := String(item.get("key", ""))
		seen[key] = true
		if not specs.has(key):
			_case("play value " + key + " covered", false, "new numeric or enum play value has no driver in this check")
			continue
		var spec: Dictionary = specs[key]
		var res := _prove_value(_rules, key, spec, false)
		print(
			"HYBRID PLAY VALUES COVER %s %s -> %s : %s -> %s : %s"
			% [
				key,
				str(spec.get("low")),
				str(spec.get("high")),
				String(res.get("low_text", "")),
				String(res.get("high_text", "")),
				"PASS" if bool(res.get("ok", false)) else "FAIL",
			]
		)
		if _case("play value " + key + " changes play", bool(res.get("ok", false)), String(res.get("detail", ""))):
			value_count += 1
	for key: String in specs:
		if not seen.has(key):
			_case("play value " + key + " present", false, "the driver names a value that is missing from the play block")
	_self_break(specs)
	_test_playthrough()
	_finish()


func _finish() -> void:
	if failures.is_empty():
		print(
			"HYBRID PLAY VALUES OK (%d values covered, %d cases, self-break failed then restored, hybrid playthrough swing restored)"
			% [value_count, case_count]
		)
		quit(0)
		return
	for failure: String in failures:
		printerr("HYBRID PLAY VALUES FAIL: " + failure)
	quit(1)


func _case(name: String, ok: bool, detail := "") -> bool:
	case_count += 1
	if ok:
		print("HYBRID PLAY VALUES CASE " + name + ": PASS")
		return true
	print("HYBRID PLAY VALUES CASE " + name + ": FAIL")
	failures.append(name + ": " + detail)
	printerr("HYBRID PLAY VALUES FAIL: " + name + ": " + detail)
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
	rules.shop.set_wallet("Ash", 10000)
	return rules


func _build_hybrids() -> bool:
	var reed := _add_pet(_rules, "Ash", "reed_wisp")
	var bramble := _add_pet(_rules, "Ash", "bramble_cat")
	var hearth := _add_pet(_rules, "Ash", "hearth_hound")
	var bramble2 := _add_pet(_rules, "Ash", "bramble_cat")
	var mire := _add_pet(_rules, "Ash", "mire_troll")
	var boar := _add_pet(_rules, "Ash", "old_stone_boar")
	var first := _pair(_rules, reed, bramble, 100.0)
	var second := _pair(_rules, hearth, bramble2, 200.0)
	var third := _pair(_rules, mire, boar, 300.0)
	_hybrid9 = first.get("hybrid", {})
	_hybrid8 = second.get("hybrid", {})
	_hybrid4 = third.get("hybrid", {})
	if _hybrid9.is_empty() or _hybrid8.is_empty() or _hybrid4.is_empty():
		failures.append("pairing did not make all three focus test hybrids: %s / %s / %s" % [str(first), str(second), str(third)])
		return false
	if _trait_value(_hybrid9, "focus") != 9 or _trait_value(_hybrid8, "focus") != 8 or _trait_value(_hybrid4, "focus") != 4:
		failures.append("paired hybrids did not inherit focus 9, 8 and 4")
		return false
	_stitched = _add_bare_hybrid(_rules, {"appetite": 8}, "stitched_coat")
	_night_eyes = _add_bare_hybrid(_rules, {"focus": 9}, "night_eyes")
	return true


func _add_pet(rules, who: String, species_id: String) -> Dictionary:
	var role := String(rules.players[who].get("role", ""))
	var character := _character(rules, who)
	var state: Dictionary = rules.pets.ensure_state(character)
	var record: Dictionary = rules.pets._new_pet(state, species_id, who, role, 1.0, 20, 10)
	_reset_pet(record, rules, 20, 10, "home")
	return record


func _add_bare_hybrid(rules, traits: Dictionary, new_trait_id: String) -> Dictionary:
	var role := String(rules.players["Ash"].get("role", ""))
	var character := _character(rules, "Ash")
	var state: Dictionary = rules.pets.ensure_state(character)
	var record: Dictionary = rules.pets._new_pet(state, "created_hybrid", "Ash", role, 2.0, 20, 10)
	record["is_hybrid"] = true
	record["maker"] = "Ash"
	record["maker_role"] = role
	var trait_rows: Array = []
	for raw_tid: Variant in traits:
		var tid := String(raw_tid)
		trait_rows.append({"trait": tid, "value": int(traits[raw_tid])})
	record["traits"] = trait_rows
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


func _trait_value(record: Dictionary, trait_id: String) -> int:
	for raw: Variant in record.get("traits", []):
		if typeof(raw) == TYPE_DICTIONARY and String((raw as Dictionary).get("trait", "")) == trait_id:
			return int((raw as Dictionary).get("value", 0))
	return 0


func _play_values(rules) -> Array:
	var play: Dictionary = rules.hybrids.config.get("play", {})
	var keys: Array = []
	for raw_key: Variant in play:
		var key := String(raw_key)
		var value: Variant = play[raw_key]
		if typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT:
			keys.append(key)
		elif typeof(value) == TYPE_STRING and ["ignore", "flee", "fight"].has(String(value)):
			keys.append(key)
	keys.sort()
	var out: Array = []
	for key: String in keys:
		out.append({"key": key, "value": play.get(key)})
	return out


func _specs() -> Dictionary:
	return {
		"speed_step_seconds_saved_per_point": {"low": 0.0, "high": 3.0},
		"speed_step_seconds_floor": {"low": 5.0, "high": 25.0},
		"strength_catch_chance_per_point": {"low": 0, "high": 5},
		"strength_catch_chance_floor": {"low": 0, "high": 25},
		"upkeep_call_cost_saved_per_point": {"low": 0, "high": 3},
		"appetite_baseline": {"low": 0, "high": 10},
		"appetite_feed_loyalty_bonus_per_point": {"low": 0, "high": 2},
		"appetite_feed_bond_bonus_every_points": {"low": 1, "high": 6},
		"hardiness_hit_reduction_percent_per_point": {"low": 0, "high": 10},
		"hardiness_hit_reduction_max_percent": {"low": 0, "high": 50},
		"focus_notice_chance_at": {"low": 0, "high": 100},
		"focus_awareness_middle_at": {"low": 20, "high": 42},
		"focus_awareness_high_at": {"low": 40, "high": 60},
		"focus_notice_seconds_base": {"low": 0.0, "high": 100.0},
		"focus_notice_seconds_saved_per_point": {"low": 0.0, "high": 5.0},
		"focus_notice_seconds_floor": {"low": 0.0, "high": 50.0},
		"focus_low_action": {"low": "ignore", "high": "flee"},
		"focus_middle_action": {"low": "ignore", "high": "flee"},
		"focus_high_action": {"low": "flee", "high": "fight"},
		"stitched_coat_feed_bond_bonus": {"low": 0, "high": 3},
		"night_eyes_focus_bonus": {"low": 0, "high": 5},
	}


func _prove_value(rules, key: String, spec: Dictionary, force_noop: bool) -> Dictionary:
	var low_value: Variant = spec.get("low")
	var high_value: Variant = spec.get("high")
	if force_noop:
		high_value = low_value
	var low := _measure(rules, key, low_value)
	var high := _measure(rules, key, high_value)
	var ok := _judge(key, low, high)
	var detail := "%s: low=%s (%s) high=%s (%s)" % [
		key, str(low_value), String(low.get("text", "")),
		str(high_value), String(high.get("text", "")),
	]
	if not ok:
		detail += " did not move in the expected direction"
	return {
		"ok": ok,
		"low_text": String(low.get("text", "")),
		"high_text": String(high.get("text", "")),
		"detail": detail,
	}


func _measure(rules, key: String, value: Variant) -> Dictionary:
	var play: Dictionary = rules.hybrids.play
	var old: Variant = play.get(key, null)
	play[key] = value
	var observed := _observe(rules, key)
	play[key] = old
	return observed


func _observe(rules, key: String) -> Dictionary:
	match key:
		"speed_step_seconds_saved_per_point":
			return _time_observe(rules, _hybrid9, 10.0)
		"speed_step_seconds_floor":
			return _time_observe(rules, _hybrid9, 22.0)
		"strength_catch_chance_per_point":
			return _catch_observe(rules, 4, _catch_seed_a)
		"strength_catch_chance_floor":
			return _catch_observe(rules, 4, _catch_seed_b)
		"upkeep_call_cost_saved_per_point":
			return _upkeep_observe(rules, _hybrid9)
		"appetite_baseline", "appetite_feed_loyalty_bonus_per_point", "appetite_feed_bond_bonus_every_points":
			return _feed_observe(rules, _hybrid9)
		"hardiness_hit_reduction_percent_per_point", "hardiness_hit_reduction_max_percent":
			return _hit_observe(rules, _hybrid9)
		"focus_notice_chance_at", "focus_notice_seconds_base", "focus_notice_seconds_saved_per_point", "focus_notice_seconds_floor", "focus_high_action":
			return _focus_observe(rules, _hybrid9, _focus_delta(key), {"light": "day"})
		"focus_awareness_middle_at", "focus_middle_action":
			return _focus_observe(rules, _hybrid8, 45.0, {"light": "day"})
		"focus_awareness_high_at":
			return _focus_observe(rules, _hybrid9, 43.0, {"light": "day"})
		"focus_low_action":
			return _focus_observe(rules, _hybrid4, 53.0, {"light": "day"})
		"stitched_coat_feed_bond_bonus":
			return _feed_observe(rules, _stitched)
		"night_eyes_focus_bonus":
			return _focus_observe(rules, _night_eyes, 35.0, {"light": "night"})
	return {"text": "unhandled", "ok": false}


func _focus_delta(key: String) -> float:
	match key:
		"focus_notice_chance_at", "focus_high_action":
			return 43.0
		"focus_notice_seconds_base":
			return 50.0
		"focus_notice_seconds_saved_per_point":
			return 30.0
		"focus_notice_seconds_floor":
			return 45.0
	return 43.0


func _judge(key: String, low: Dictionary, high: Dictionary) -> bool:
	match key:
		"speed_step_seconds_saved_per_point":
			return int(high.get("gain", 0)) > int(low.get("gain", 0))
		"speed_step_seconds_floor":
			return int(high.get("gain", 0)) < int(low.get("gain", 0))
		"strength_catch_chance_per_point":
			return int(low.get("caught", 0)) == 1 and int(high.get("caught", 0)) == 0 and int(low.get("chance", 0)) > int(high.get("chance", 0))
		"strength_catch_chance_floor":
			return int(low.get("caught", 0)) == 0 and int(high.get("caught", 0)) == 1 and int(high.get("chance", 0)) > int(low.get("chance", 0))
		"upkeep_call_cost_saved_per_point":
			return int(high.get("cost", 0)) < int(low.get("cost", 0))
		"appetite_baseline", "appetite_feed_loyalty_bonus_per_point":
			return int(high.get("loyalty", 0)) > int(low.get("loyalty", 0))
		"appetite_feed_bond_bonus_every_points":
			return int(high.get("bond", 0)) < int(low.get("bond", 0))
		"hardiness_hit_reduction_percent_per_point", "hardiness_hit_reduction_max_percent":
			return int(high.get("loyalty_loss", 0)) < int(low.get("loyalty_loss", 0))
		"stitched_coat_feed_bond_bonus":
			return int(high.get("bond", 0)) > int(low.get("bond", 0))
		"focus_notice_chance_at":
			return String(low.get("action", "")) == "fight" and String(high.get("action", "")) == "ignore"
		"focus_notice_seconds_base", "focus_notice_seconds_floor":
			return bool(low.get("noticed", false)) and not bool(high.get("noticed", false))
		"focus_notice_seconds_saved_per_point", "night_eyes_focus_bonus":
			return not bool(low.get("noticed", false)) and bool(high.get("noticed", false))
		"focus_awareness_middle_at":
			return String(low.get("action", "")) == "flee" and String(low.get("state", "")) == "wandering" and String(high.get("action", "")) == "ignore" and String(high.get("state", "")) == "home"
		"focus_middle_action":
			return String(low.get("action", "")) == "ignore" and String(low.get("state", "")) == "home" and String(high.get("action", "")) == "flee" and String(high.get("state", "")) == "wandering"
		"focus_awareness_high_at":
			return String(low.get("action", "")) == "fight" and String(low.get("state", "")) == "home" and String(high.get("action", "")) == "flee" and String(high.get("state", "")) == "wandering"
		"focus_low_action":
			return String(low.get("action", "")) == "ignore" and String(low.get("state", "")) == "home" and String(high.get("action", "")) == "flee" and String(high.get("state", "")) == "wandering"
		"focus_high_action":
			return String(low.get("action", "")) == "flee" and String(low.get("state", "")) == "wandering" and String(high.get("action", "")) == "fight" and String(high.get("state", "")) == "home"
	return false


func _time_observe(rules, record: Dictionary, delta: float) -> Dictionary:
	_reset_pet(record, rules, 20, 10, "home")
	var place := {"map": rules.pets.house_map, "x": rules.pets.house_tile.x, "y": rules.pets.house_tile.y}
	rules.pets.advance_pets(rules.party, {_role: true}, delta, 100.0, {_role: place}, {"light": "day"})
	var gain := int(record.get("loyalty", 0)) - 20
	var bond := int(record.get("bond", 0)) - 10
	return {"gain": gain, "bond": bond, "text": "loyalty_gain=%d bond_gain=%d" % [gain, bond]}


func _catch_observe(rules, strength_value: int, seed_value: int) -> Dictionary:
	var record := _add_bare_hybrid(rules, {"strength": strength_value}, "")
	_set_strayed(record, rules, 50, 20)
	_at_house(rules, "Ash")
	rules.players["Birch"]["map"] = rules.pets.house_map
	rules.players["Birch"]["x"] = rules.pets.stray_tile.x
	rules.players["Birch"]["y"] = rules.pets.stray_tile.y
	rules.players["Birch"]["path"] = []
	var birch_char := _character(rules, "Birch")
	var birch_state: Dictionary = rules.pets.ensure_state(birch_char)
	birch_state["skill"] = {"uses": 0}
	var birch_role := String(rules.players["Birch"].get("role", ""))
	rules.pets.set_seed(seed_value)
	var ans: Dictionary = rules.pets.catch_stray(
		rules.party, birch_char, birch_role, "Birch", rules.pets.house_map,
		rules.pets.stray_tile, String(record.get("id", "")), "quiet", 200.0, {}
	)
	var caught := 1 if bool(ans.get("ok", false)) else 0
	var chance := int(ans.get("chance", -1))
	return {"caught": caught, "chance": chance, "text": "caught=%s chance=%d" % [str(caught == 1), chance]}


func _upkeep_observe(rules, record: Dictionary) -> Dictionary:
	_set_strayed(record, rules, 50, 20)
	var ash_char := _character(rules, "Ash")
	var ans: Dictionary = rules.pets.call_pet(ash_char, String(record.get("id", "")), 300.0, "not_maker")
	var cost := int(ans.get("loyalty_cost", -1))
	return {"cost": cost, "loyalty": int(record.get("loyalty", 0)), "text": "cost=%d loyalty=%d" % [cost, int(record.get("loyalty", 0))]}


func _feed_observe(rules, record: Dictionary) -> Dictionary:
	_reset_pet(record, rules, 20, 10, "home")
	var ash_char := _character(rules, "Ash")
	rules.pets.feed_pet(ash_char, String(record.get("id", "")), rules.pets.house_map, rules.pets.house_tile, 400.0)
	var loyalty := int(record.get("loyalty", 0)) - 20
	var bond := int(record.get("bond", 0)) - 10
	return {"loyalty": loyalty, "bond": bond, "text": "loyalty_gain=%d bond_gain=%d" % [loyalty, bond]}


func _hit_observe(rules, record: Dictionary) -> Dictionary:
	_reset_pet(record, rules, 50, 30, "home")
	var ash_char := _character(rules, "Ash")
	rules.pets.hit_pet(ash_char, String(record.get("id", "")), 0.0, 1)
	var loyalty_loss := 50 - int(record.get("loyalty", 0))
	var bond_loss := 30 - int(record.get("bond", 0))
	return {"loyalty_loss": loyalty_loss, "bond_loss": bond_loss, "text": "loyalty_loss=%d bond_loss=%d" % [loyalty_loss, bond_loss]}


func _focus_observe(rules, record: Dictionary, delta: float, env: Dictionary) -> Dictionary:
	_reset_pet(record, rules, 90, 40, "home")
	rules.pets.advance_pets(rules.party, {}, delta, 500.0, {}, env)
	var noticed := bool(record.get("threat_noticed", false))
	var action := String(record.get("threat_action", ""))
	var band := String(record.get("threat_band", ""))
	var state_name := String(record.get("state", ""))
	return {
		"noticed": noticed,
		"action": action,
		"band": band,
		"state": state_name,
		"text": "noticed=%s band=%s action=%s state=%s" % [str(noticed), band, action, state_name],
	}


func _self_break(specs: Dictionary) -> void:
	var spec: Dictionary = specs["stitched_coat_feed_bond_bonus"]
	var broken := _prove_value(_rules, "stitched_coat_feed_bond_bonus", spec, true)
	print(
		"HYBRID PLAY VALUES SELF-BREAK stitched_coat_feed_bond_bonus no-op: "
		+ ("FAIL as expected: " + String(broken.get("detail", "")) if not bool(broken.get("ok", false)) else "UNEXPECTED PASS")
	)
	_case(
		"self-break no-op value fails and names the value",
		not bool(broken.get("ok", false)) and String(broken.get("detail", "")).contains("stitched_coat_feed_bond_bonus"),
		String(broken.get("detail", ""))
	)
	var restored := _prove_value(_rules, "stitched_coat_feed_bond_bonus", spec, false)
	_case("self-break restored value passes", bool(restored.get("ok", false)), String(restored.get("detail", "")))


func _test_playthrough() -> void:
	var full := _focus_observe(_rules, _hybrid9, 100.0, {"light": "day"})
	var saved_traits: Array = (_hybrid9.get("traits", []) as Array).duplicate(true)
	var kept: Array = []
	for raw: Variant in saved_traits:
		if typeof(raw) == TYPE_DICTIONARY and String((raw as Dictionary).get("trait", "")) != "focus":
			kept.append(raw)
	_hybrid9["traits"] = kept
	var no_focus := _focus_observe(_rules, _hybrid9, 100.0, {"light": "day"})
	_hybrid9["traits"] = saved_traits
	var focus_back := _focus_observe(_rules, _hybrid9, 100.0, {"light": "day"})
	var inherit_ok: bool = (
		String(full.get("state", "")) == "home"
		and String(full.get("action", "")) == "fight"
		and String(no_focus.get("state", "")) == "wandering"
		and String(no_focus.get("action", "")) == ""
		and String(focus_back.get("state", "")) == "home"
		and String(focus_back.get("action", "")) == "fight"
	)
	var saved_new: Dictionary = (_hybrid9.get("new_trait", {}) as Dictionary).duplicate(true)
	var full_call := _call_handle(_rules, _hybrid9, 700.0)
	_hybrid9["new_trait"] = {}
	var no_new := _call_handle(_rules, _hybrid9, 710.0)
	_hybrid9["new_trait"] = saved_new
	var new_back := _call_handle(_rules, _hybrid9, 720.0)
	var new_ok: bool = (
		String(saved_new.get("trait", "")) == "maker_ear"
		and bool((full_call.get("ans", {}) as Dictionary).get("ok", false))
		and int((full_call.get("ans", {}) as Dictionary).get("loyalty_cost", -1)) == 0
		and int(full_call.get("loyalty", -1)) == 50
		and int((no_new.get("ans", {}) as Dictionary).get("loyalty_cost", -1)) == 3
		and int(no_new.get("loyalty", -1)) == 47
		and int((new_back.get("ans", {}) as Dictionary).get("loyalty_cost", -1)) == 0
		and int(new_back.get("loyalty", -1)) == 50
	)
	var detail := "focus full=%s removed=%s back=%s | maker_ear full=%s removed=%s back=%s" % [
		String(full.get("text", "")), String(no_focus.get("text", "")), String(focus_back.get("text", "")),
		str(full_call.get("ans", {})), str(no_new.get("ans", {})), str(new_back.get("ans", {})),
	]
	_case("hybrid playthrough inherited focus and new maker ear swing outcome then removal restores", inherit_ok and new_ok, detail)


func _call_handle(rules, record: Dictionary, now: float) -> Dictionary:
	_set_strayed(record, rules, 50, 20)
	var ans := _handle(rules, "Ash", "pet_call", {"pet": String(record.get("id", ""))}, now)
	return {
		"ans": ans,
		"loyalty": int(record.get("loyalty", -1)),
		"state": String(record.get("state", "")),
	}


func _handle(rules, who: String, action: String, payload: Dictionary, now: float) -> Dictionary:
	rules.now_time = now
	var seq := int(rules.players[who].get("seq", 0)) + 1
	return rules.handle(who, action, payload, seq)


func _find_seed_between(low: float, high: float) -> int:
	for seed_value in range(1, 5000):
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_value
		var roll := rng.randf() * 100.0
		if roll >= low and roll < high:
			return seed_value
	return 1


func _at_house(rules, who: String) -> void:
	rules.players[who]["map"] = rules.pets.house_map
	rules.players[who]["x"] = rules.pets.house_tile.x
	rules.players[who]["y"] = rules.pets.house_tile.y
	rules.players[who]["path"] = []


func _character(rules, who: String) -> Dictionary:
	var role := String(rules.players[who].get("role", ""))
	return RpgMethod.character(rules.party, role)
