extends RefCounted
## Headless checks for the server-side weapon system.
##
## Called from world_check.gd and from weapon_check.gd. Covers the combination
## count, two different weapons from one design, stat derivation from parts,
## the waste on a failed make, a failed enhance never beating a success, the
## hardening trade-off, discovery designs, skill growth, the gun rule and open
## carry refusal, save across reconnect and restart, and a bad data file.

const WorldRules := preload("res://server/world_rules.gd")
const StoreScript := preload("res://server/store.gd")
const RpgMethod := preload("res://rpg/method.gd")
const RpgSkills := preload("res://rpg/skills.gd")
const Discoveries := preload("res://progress/discoveries.gd")
const CHAPTER := "res://chapters/chapter_01.json"
const CHARACTER_ID := "char-0000000000000001"
const STAT_KEYS := ["weight", "reach", "speed", "edge", "damage_min", "damage_max", "poise", "wear", "repair_need"]
const BENEFICIAL := ["edge", "damage_min", "damage_max", "speed", "poise", "wear", "reach"]


static func run(root: Node, fail: Callable) -> void:
	_test_config_and_combination_count(fail)
	_test_two_weapons_from_one_design_and_derivation(fail)
	_test_failed_make_waste(fail)
	_test_enhance_failure_never_beats_success(fail)
	_test_hardening_tradeoff(fail)
	_test_discovery_designs_and_skill(fail)
	_test_gun_rule_and_refusal(fail)
	_test_save_reconnect_and_restart(fail)
	_test_malformed_config_refuses_start(fail)


static func _new_rules():
	var rules = WorldRules.new()
	if not rules.start(CHAPTER):
		return null
	rules.join("Ash", 1)
	return rules


static func _join_ready(rules, fail: Callable, label: String) -> bool:
	if rules == null:
		fail.call("weapon rules did not start for " + label)
		return false
	if not rules.players.has("Ash"):
		fail.call("weapon player Ash did not join for " + label)
		return false
	if rules.weapons == null:
		fail.call("the server has no weapons module for " + label)
		return false
	return true


static func _at_forge(rules, who := "Ash") -> void:
	if rules == null or rules.weapons == null:
		return
	rules.players[who]["x"] = rules.weapons.forge_tile.x
	rules.players[who]["y"] = rules.weapons.forge_tile.y
	rules.players[who]["path"] = []
	rules.players[who]["map"] = WorldRules.TOWN_MAP


static func _character(rules, who := "Ash") -> Dictionary:
	var role := String(rules.players[who].get("role", ""))
	return RpgMethod.character(rules.party, role)


static func _send(rules, who: String, action: String, payload: Dictionary) -> Dictionary:
	var seq := int(rules.players[who].get("seq", 0)) + 1
	return rules.handle(who, action, payload, seq)


static func _make_payload(
	design: String,
	head: String,
	guard: String,
	grip: String,
	head_mat: String,
	guard_mat: String,
	grip_mat: String,
	heat: String,
	quench: String
) -> Dictionary:
	return {
		"design": design,
		"parts": {"head": head, "guard": guard, "grip": grip},
		"materials": {"head": head_mat, "guard": guard_mat, "grip": grip_mat},
		"heat": heat,
		"quench": quench,
	}


static func _fill_materials(rules, character: Dictionary) -> void:
	var counts: Dictionary = {}
	for mid: String in rules.weapons.material_order:
		counts[mid] = 30
	rules.weapons.add_materials(character, counts)


static func _find_make_seed(rules, payload: Dictionary, want: String) -> int:
	for s in range(1, 800):
		var scratch := RpgMethod.new_character()
		_fill_materials(rules, scratch)
		rules.weapons.set_seed(s)
		var res: Dictionary = rules.weapons.make_weapon(scratch, payload, 0.0)
		if bool(res.get("ok", false)) and String(res.get("outcome", "")) == want:
			return s
	return -1


static func _find_enhance_seed(rules, base_character: Dictionary, payload: Dictionary, want_success: bool) -> int:
	for s in range(1, 800):
		var scratch := base_character.duplicate(true)
		rules.weapons.set_seed(s)
		var res: Dictionary = rules.weapons.enhance_weapon(scratch, payload, 0.0)
		if bool(res.get("ok", false)) and bool(res.get("success", false)) == want_success:
			return s
	return -1


static func _config_by_id(list: Array, id: String) -> Dictionary:
	for raw: Variant in list:
		if String((raw as Dictionary).get("id", "")) == id:
			return raw
	return {}


static func _add_raw_mods(stats: Dictionary, mods: Variant) -> void:
	if typeof(mods) != TYPE_DICTIONARY:
		return
	for key: String in STAT_KEYS:
		if (mods as Dictionary).has(key):
			stats[key] = int(stats.get(key, 0)) + int((mods as Dictionary)[key])


## Independent stat sum straight from the data file, used to prove the module's
## stat derivation from the parts, materials, process, marks, traits and roll.
static func _expected_stats(rules, record: Dictionary) -> Dictionary:
	var cfg: Dictionary = rules.weapons.config
	var stats: Dictionary = {}
	for key: String in STAT_KEYS:
		stats[key] = int((cfg.get("base_stats", {}) as Dictionary).get(key, 0))
	var design := _config_by_id(cfg.get("designs", []), String(record.get("design", "")))
	_add_raw_mods(stats, design.get("base", {}))
	var parts_cfg: Dictionary = cfg.get("parts", {})
	var parts: Dictionary = record.get("parts", {})
	var mats: Dictionary = record.get("materials", {})
	for slot: String in ["head", "guard", "grip"]:
		var option := _config_by_id(parts_cfg.get(slot, []), String(parts.get(slot, "")))
		_add_raw_mods(stats, option.get("mods", {}))
		var material := _config_by_id(cfg.get("materials", []), String(mats.get(slot, "")))
		_add_raw_mods(stats, material.get("mods", {}))
	var process: Dictionary = record.get("process", {})
	var heat := _config_by_id(cfg.get("heats", []), String(process.get("heat", "")))
	var quench := _config_by_id(cfg.get("quenches", []), String(process.get("quench", "")))
	_add_raw_mods(stats, heat.get("mods", {}))
	_add_raw_mods(stats, quench.get("mods", {}))
	var roll: Dictionary = record.get("roll", {})
	if String(roll.get("outcome", "good")) == "poor":
		_add_raw_mods(stats, (cfg.get("roll", {}) as Dictionary).get("poor", {}))
	for raw_mid: Variant in record.get("marks", []):
		var mark := _config_by_id(cfg.get("marks", []), String(raw_mid))
		_add_raw_mods(stats, mark.get("mods", {}))
	var per_point: Dictionary = (cfg.get("craft_quality", {}) as Dictionary).get("per_point", {})
	for _i in int(record.get("craft_quality", 0)):
		_add_raw_mods(stats, per_point)
	for raw_tid: Variant in record.get("traits", []):
		var trait_def := _config_by_id(cfg.get("traits", []), String(raw_tid))
		_add_raw_mods(stats, trait_def.get("mods", {}))
	var enhance: Dictionary = record.get("enhance", {})
	_add_raw_mods(stats, enhance.get("bonus", {}))
	stats["repair_need"] = int(stats.get("repair_need", 0)) + int(enhance.get("repair_extra", 0))
	stats["wear"] = int(stats.get("wear", 0)) - int(enhance.get("wear_loss", 0))
	stats["weight"] = maxi(1, int(stats.get("weight", 1)))
	stats["reach"] = maxi(1, int(stats.get("reach", 1)))
	stats["speed"] = maxi(1, int(stats.get("speed", 1)))
	stats["edge"] = maxi(0, int(stats.get("edge", 0)))
	stats["damage_min"] = maxi(1, int(stats.get("damage_min", 1)))
	stats["damage_max"] = maxi(int(stats["damage_min"]), int(stats.get("damage_max", int(stats["damage_min"]))))
	stats["poise"] = maxi(0, int(stats.get("poise", 0)))
	stats["wear"] = maxi(1, int(stats.get("wear", 1)))
	stats["repair_need"] = maxi(0, int(stats.get("repair_need", 0)))
	return stats


static func _last_record(rules, character: Dictionary) -> Dictionary:
	var state: Dictionary = rules.weapons.ensure_state(character)
	var list: Array = state.get("list", [])
	if list.is_empty():
		return {}
	return (list[list.size() - 1] as Dictionary).duplicate(true)


static func _test_config_and_combination_count(fail: Callable) -> void:
	var rules = _new_rules()
	if not _join_ready(rules, fail, "the config check"):
		return
	if not rules.weapons.errors.is_empty():
		fail.call("the weapons data reported errors: " + str(rules.weapons.errors))
	var town_map = rules._map_of(WorldRules.TOWN_MAP)
	var tile: Vector2i = rules.weapons.forge_tile
	if town_map == null or not town_map.walkable(tile.x, tile.y):
		fail.call("the forge tile is not walkable town ground: " + str(tile))
	if rules._blocked_tiles(WorldRules.TOWN_MAP, "Ash").has(tile):
		fail.call("the forge tile is blocked by another town thing: " + str(tile))
	var b: Dictionary = rules.weapons.combination_breakdown()
	var count := int(b.get("forgeable_builds", 0))
	print("WEAPON COMBINATIONS: ", count)
	if count < 1000:
		fail.call("the forgeable weapon combinations do not reach thousands: " + str(count))
	var product := (
		int(b.get("designs", 0))
		* int(b.get("heads", 0))
		* int(b.get("guards", 0))
		* int(b.get("grips", 0))
		* int(b.get("material_triples", 0))
		* int(b.get("heats", 0))
		* int(b.get("quenches", 0))
		* int(b.get("hardening_steps", 0))
		* int(b.get("mark_sets", 0))
		* int(b.get("forge_qualities", 0))
	)
	if product != count:
		fail.call("the combination count does not match its breakdown: " + str(count) + " vs " + str(product))
	if int(rules.weapons.combination_count()) != count:
		fail.call("combination_count and combination_breakdown disagree")
	_at_forge(rules)
	var view: Dictionary = rules.view("Ash")
	var weapons_view: Dictionary = view.get("weapons", {})
	for key: String in [
		"forge", "skill", "designs", "materials", "weapons", "carried", "combination_count", "gun_rule", "text"
	]:
		if not weapons_view.has(key):
			fail.call("the view weapons object is missing " + key)
	var forge_view: Dictionary = weapons_view.get("forge", {})
	if not bool(forge_view.get("here", false)):
		fail.call("standing on the forge tile does not show the forge as here")
	var designs: Array = weapons_view.get("designs", [])
	if designs.is_empty():
		fail.call("the weapons view lists no designs")
	var road_found := false
	var locked_found := false
	for raw: Variant in designs:
		var row: Dictionary = raw
		if String(row.get("id", "")) == "road_pattern":
			road_found = bool(row.get("available", false))
		elif not String(row.get("requires_discovery", "")).is_empty() and not bool(row.get("available", true)):
			locked_found = true
	if not road_found:
		fail.call("the starting road pattern is not available to a fresh character")
	if not locked_found:
		fail.call("a discovery design is not locked for a fresh character")
	if (weapons_view.get("materials", []) as Array).is_empty():
		fail.call("the weapons view lists no materials")


static func _test_two_weapons_from_one_design_and_derivation(fail: Callable) -> void:
	var rules = _new_rules()
	if not _join_ready(rules, fail, "the two-weapon check"):
		return
	_at_forge(rules)
	var character := _character(rules)
	_fill_materials(rules, character)
	var payload_a: Dictionary = _make_payload(
		"road_pattern", "straight_blade", "cross_guard", "short_grip",
		"bog_iron", "old_bronze", "black_wood", "low_heat", "oil_quench"
	)
	var payload_b: Dictionary = _make_payload(
		"road_pattern", "broad_head", "cross_guard", "short_grip",
		"folded_steel", "folded_steel", "folded_steel", "fierce_heat", "water_quench"
	)
	rules.weapons.set_seed(21)
	var ans_a: Dictionary = _send(rules, "Ash", "weapon_make", payload_a)
	if String(ans_a.get("ignored", "")) != "" or not bool(ans_a.get("changed", false)):
		fail.call("the first weapon make was refused: " + str(ans_a.get("ignored", "")))
		return
	var first_rec: Dictionary = _last_record(rules, character)
	var second_seed := -1
	for s in range(22, 200):
		var scratch_char: Dictionary = character.duplicate(true)
		rules.weapons.set_seed(s)
		var res: Dictionary = rules.weapons.make_weapon(scratch_char, payload_b, 0.0)
		if not bool(res.get("ok", false)):
			continue
		var candidate: Dictionary = res.get("weapon", {})
		var all_stats_differ := true
		for key: String in STAT_KEYS:
			if int((candidate.get("stats", {}) as Dictionary).get(key, 0)) == int((first_rec.get("stats", {}) as Dictionary).get(key, 0)):
				all_stats_differ = false
		if all_stats_differ and str(candidate.get("traits", [])) != str(first_rec.get("traits", [])):
			second_seed = s
			break
	if second_seed < 0:
		fail.call("could not find a second weapon from the same design that differs in every listed stat and trait")
		return
	rules.weapons.set_seed(second_seed)
	var ans_b: Dictionary = _send(rules, "Ash", "weapon_make", payload_b)
	if String(ans_b.get("ignored", "")) != "" or not bool(ans_b.get("changed", false)):
		fail.call("the second weapon make was refused: " + str(ans_b.get("ignored", "")))
		return
	var view: Dictionary = rules.view("Ash")
	var rows: Array = (view.get("weapons", {}) as Dictionary).get("weapons", [])
	if rows.size() != 2:
		fail.call("two makes did not leave two weapons: " + str(rows.size()))
		return
	var a: Dictionary = rows[0]
	var b: Dictionary = rows[1]
	if String(a.get("design", "")) != "road_pattern" or String(b.get("design", "")) != "road_pattern":
		fail.call("the two test weapons did not share the same design")
	if String(a.get("id", "")) == String(b.get("id", "")) or String(a.get("build_key", "")) == String(b.get("build_key", "")):
		fail.call("two weapons from one design share an id or build key")
	for key: String in STAT_KEYS:
		var av := int((a.get("stats", {}) as Dictionary).get(key, 0))
		var bv := int((b.get("stats", {}) as Dictionary).get(key, 0))
		if av == bv:
			fail.call("two weapons from one design share the stat " + key + ": " + str(av))
	if str(a.get("traits", [])) == str(b.get("traits", [])):
		fail.call("two weapons from one design share the same traits: " + str(a.get("traits", [])))
	if (a.get("traits", []) as Array).is_empty() or (a.get("traits", []) as Array).size() > rules.weapons.trait_limit:
		fail.call("a weapon trait set is empty or over the limit: " + str(a.get("traits", [])))
	# Exact derivation from every part, material, process, mark, quality and trait.
	for raw_rec: Variant in [a, b]:
		var rec: Dictionary = raw_rec
		var expected: Dictionary = _expected_stats(rules, rec)
		var actual: Dictionary = rec.get("stats", {})
		for key: String in STAT_KEYS:
			if int(actual.get(key, -9999)) != int(expected.get(key, -9998)):
				fail.call("weapon stat derivation drifted for %s on %s: %d vs %d" % [String(rec.get("id", "")), key, int(actual.get(key, 0)), int(expected.get(key, 0))])
	# Swapping one part's material moves exactly that material's data modifiers.
	var swapped: Dictionary = a.duplicate(true)
	swapped["materials"]["head"] = "folded_steel"
	var after_swap: Dictionary = rules.weapons.derive_stats(swapped, a.get("traits", []))
	var before_stats: Dictionary = a.get("stats", {})
	var head_before := _config_by_id(rules.weapons.config.get("materials", []), "bog_iron")
	var head_after := _config_by_id(rules.weapons.config.get("materials", []), "folded_steel")
	for key: String in STAT_KEYS:
		var want_delta := int((head_after.get("mods", {}) as Dictionary).get(key, 0)) - int((head_before.get("mods", {}) as Dictionary).get(key, 0))
		var got_delta := int(after_swap.get(key, 0)) - int(before_stats.get(key, 0))
		if got_delta != want_delta:
			fail.call("swapping the head material did not move %s by the data modifier: %d vs %d" % [key, got_delta, want_delta])


static func _test_failed_make_waste(fail: Callable) -> void:
	var rules = _new_rules()
	if not _join_ready(rules, fail, "the failed make check"):
		return
	_at_forge(rules)
	var character := _character(rules)
	_fill_materials(rules, character)
	var payload: Dictionary = _make_payload(
		"road_pattern", "straight_blade", "cross_guard", "short_grip",
		"bog_iron", "old_bronze", "black_wood", "even_heat", "oil_quench"
	)
	# A client-sent roll, stat or record is refused as server-owned and changes nothing.
	var owned_payload: Dictionary = payload.duplicate(true)
	owned_payload["roll"] = 100
	var owned_mats: Dictionary = (rules.weapons.ensure_state(character).get("materials", {}) as Dictionary).duplicate(true)
	var owned_ans: Dictionary = _send(rules, "Ash", "weapon_make", owned_payload)
	if String(owned_ans.get("ignored", "")) != "the server owns the forge rolls":
		fail.call("a client-sent make roll was not refused as server-owned: " + str(owned_ans.get("ignored", "")))
	if JSON.stringify(rules.weapons.ensure_state(character).get("materials", {})) != JSON.stringify(owned_mats):
		fail.call("a refused client-owned make spent materials")
	if not (rules.weapons.ensure_state(character).get("list", []) as Array).is_empty():
		fail.call("a refused client-owned make left a weapon record")
	var good_seed := _find_make_seed(rules, payload, "good")
	var poor_seed := _find_make_seed(rules, payload, "poor")
	if good_seed < 0 or poor_seed < 0:
		fail.call("could not find both a good and a poor make seed")
		return
	var reserve := int((rules.weapons.config.get("roll", {}) as Dictionary).get("waste_reserve", 0))
	# Good roll: base materials spent, waste reserve refunded, weapon kept.
	var before_good: Dictionary = (rules.weapons.ensure_state(character).get("materials", {}) as Dictionary).duplicate(true)
	rules.weapons.set_seed(good_seed)
	var good_ans: Dictionary = _send(rules, "Ash", "weapon_make", payload)
	if String(good_ans.get("ignored", "")) != "" or not bool(good_ans.get("changed", false)):
		fail.call("the good make was refused: " + str(good_ans.get("ignored", "")))
		return
	var good_rec: Dictionary = _last_record(rules, character)
	var good_roll: Dictionary = good_rec.get("roll", {})
	if String(good_roll.get("outcome", "")) != "good" or int(good_roll.get("wasted", -1)) != 0:
		fail.call("the good roll was not recorded without waste: " + str(good_roll))
	var after_good: Dictionary = rules.weapons.ensure_state(character).get("materials", {})
	if int(after_good.get("bog_iron", 0)) != int(before_good.get("bog_iron", 0)) - 1:
		fail.call("a good make did not spend exactly one head material after refunding the reserve")
	if int(after_good.get("old_bronze", 0)) != int(before_good.get("old_bronze", 0)) - 1:
		fail.call("a good make did not spend one guard material")
	if int(after_good.get("black_wood", 0)) != int(before_good.get("black_wood", 0)) - 1:
		fail.call("a good make did not spend one grip material")
	# Poor roll: extra head material is wasted and a poor weapon is still made.
	var before_poor: Dictionary = (rules.weapons.ensure_state(character).get("materials", {}) as Dictionary).duplicate(true)
	rules.weapons.set_seed(poor_seed)
	var poor_ans: Dictionary = _send(rules, "Ash", "weapon_make", payload)
	if String(poor_ans.get("ignored", "")) != "" or not bool(poor_ans.get("changed", false)):
		fail.call("the poor make was refused instead of making a poor weapon: " + str(poor_ans.get("ignored", "")))
		return
	var poor_rec: Dictionary = _last_record(rules, character)
	var poor_roll: Dictionary = poor_rec.get("roll", {})
	if String(poor_roll.get("outcome", "")) != "poor":
		fail.call("the poor seed did not record a poor weapon: " + str(poor_roll))
	if int(poor_roll.get("wasted", -1)) != reserve or reserve <= 0:
		fail.call("a poor make did not waste the reserve: " + str(poor_roll) + " reserve " + str(reserve))
	var after_poor: Dictionary = rules.weapons.ensure_state(character).get("materials", {})
	if int(after_poor.get("bog_iron", 0)) != int(before_poor.get("bog_iron", 0)) - 1 - reserve:
		fail.call("a poor make did not keep the waste reserve out of the stock: " + str(after_poor))
	if int(after_poor.get("old_bronze", 0)) != int(before_poor.get("old_bronze", 0)) - 1 or int(after_poor.get("black_wood", 0)) != int(before_poor.get("black_wood", 0)) - 1:
		fail.call("a poor make did not consume the ordinary guard and grip materials")
	var state: Dictionary = rules.weapons.ensure_state(character)
	if (state.get("list", []) as Array).size() != 2:
		fail.call("the poor make did not leave a weapon record behind")


static func _test_enhance_failure_never_beats_success(fail: Callable) -> void:
	var rules = _new_rules()
	if not _join_ready(rules, fail, "the enhance check"):
		return
	_at_forge(rules)
	var character := _character(rules)
	_fill_materials(rules, character)
	var payload: Dictionary = _make_payload(
		"road_pattern", "straight_blade", "cross_guard", "wrapped_grip",
		"bog_iron", "old_bronze", "black_wood", "even_heat", "oil_quench"
	)
	rules.weapons.set_seed(41)
	var made: Dictionary = _send(rules, "Ash", "weapon_make", payload)
	if String(made.get("ignored", "")) != "":
		fail.call("the enhance test could not make a base weapon: " + str(made.get("ignored", "")))
		return
	var base_state: Dictionary = character.duplicate(true)
	var base_rec: Dictionary = _last_record(rules, character)
	var weapon_id := String(base_rec.get("id", ""))
	if weapon_id.is_empty():
		fail.call("the enhance test base weapon has no id")
		return
	var enhance_payload := {"weapon": weapon_id, "mode": "stat", "stat": "edge"}
	var success_seed := _find_enhance_seed(rules, base_state, enhance_payload, true)
	var failure_seed := _find_enhance_seed(rules, base_state, enhance_payload, false)
	if success_seed < 0 or failure_seed < 0:
		fail.call("could not find both a success and a failure enhance seed")
		return
	# Run both on identical copies through the server module.
	var succ_char: Dictionary = base_state.duplicate(true)
	rules.weapons.set_seed(success_seed)
	var succ: Dictionary = rules.weapons.enhance_weapon(succ_char, enhance_payload, 0.0)
	var fail_char: Dictionary = base_state.duplicate(true)
	rules.weapons.set_seed(failure_seed)
	var fail_res: Dictionary = rules.weapons.enhance_weapon(fail_char, enhance_payload, 0.0)
	if not bool(succ.get("ok", false)) or not bool(succ.get("success", false)):
		fail.call("the success enhance seed did not succeed: " + str(succ))
		return
	if not bool(fail_res.get("ok", false)) or bool(fail_res.get("success", true)):
		fail.call("the failure enhance seed did not fail as an ordinary attempt: " + str(fail_res))
		return
	var succ_rec: Dictionary = succ.get("weapon", {})
	var fail_rec: Dictionary = fail_res.get("weapon", {})
	var succ_stats: Dictionary = succ_rec.get("stats", {})
	var fail_stats: Dictionary = fail_rec.get("stats", {})
	var succ_enh: Dictionary = succ_rec.get("enhance", {})
	var fail_enh: Dictionary = fail_rec.get("enhance", {})
	var succ_gain := String(succ.get("raised_stat", "")) + String(succ.get("added_trait", ""))
	var fail_gain := String(fail_res.get("raised_stat", "")) + String(fail_res.get("added_trait", ""))
	if succ_gain.is_empty() or not fail_gain.is_empty():
		fail.call("a success did not add a stat or trait, or a failure added one: " + succ_gain + " / " + fail_gain)
	if int(fail_enh.get("damage", 0)) <= 0 or int(fail_enh.get("failed", 0)) != 1 or int(fail_enh.get("succeeded", 0)) != 0:
		fail.call("a failed enhance did not damage the weapon or counted as a success: " + str(fail_enh))
	if int(succ_enh.get("damage", 0)) != 0:
		fail.call("a successful enhance damaged the weapon: " + str(succ_enh))
	if int(succ_stats.get("edge", 0)) <= int((base_rec.get("stats", {}) as Dictionary).get("edge", 0)):
		fail.call("a successful edge enhance did not raise edge: " + str(succ_stats))
	if not (fail_enh.get("bonus", {}) as Dictionary).is_empty() or not (fail_enh.get("traits", []) as Array).is_empty():
		fail.call("a failed enhance left a bonus or trait behind: " + str(fail_enh))
	for key: String in BENEFICIAL:
		if int(fail_stats.get(key, 0)) > int(succ_stats.get(key, 0)):
			fail.call("a failed enhance beat a success on " + key + ": " + str(fail_stats.get(key, 0)) + " > " + str(succ_stats.get(key, 0)))
	if int(fail_stats.get("repair_need", 0)) < int(succ_stats.get("repair_need", 0)):
		fail.call("a failed enhance needed less repair than a success: " + str(fail_stats) + " vs " + str(succ_stats))
	if int(fail_stats.get("repair_need", 0)) <= int((base_rec.get("stats", {}) as Dictionary).get("repair_need", 0)):
		fail.call("a failed enhance did not raise the repair need: " + str(fail_stats))
	# The real handler spends material and time, and a second immediate enhance waits.
	rules.weapons.set_seed(success_seed)
	var before_mats: Dictionary = (rules.weapons.ensure_state(character).get("materials", {}) as Dictionary).duplicate(true)
	var ans: Dictionary = _send(rules, "Ash", "weapon_enhance", enhance_payload)
	if String(ans.get("ignored", "")) != "" or not bool(ans.get("changed", false)):
		fail.call("the real enhance handler refused the success seed: " + str(ans.get("ignored", "")))
		return
	var after_mats: Dictionary = rules.weapons.ensure_state(character).get("materials", {})
	var cost_mid := String((rules.weapons.config.get("enhance", {}) as Dictionary).get("material", ""))
	if int(after_mats.get(cost_mid, 0)) != int(before_mats.get(cost_mid, 0)) - 1:
		fail.call("enhancing did not spend one enhancement material")
	var view: Dictionary = rules.view("Ash")
	var ready_in := float((view.get("weapons", {}) as Dictionary).get("ready_in", 0.0))
	if ready_in <= 0.0:
		fail.call("enhancing did not cost time: ready_in " + str(ready_in))
	var again: Dictionary = _send(rules, "Ash", "weapon_enhance", enhance_payload)
	if String(again.get("ignored", "")) != "the weapon is not ready for another enhancement yet":
		fail.call("a second immediate enhance was not refused for time: " + str(again.get("ignored", "")))
	# Trait mode adds a missing trait on a weapon below the trait limit.
	var trait_make: Dictionary = _make_payload(
		"road_pattern", "straight_blade", "cross_guard", "wrapped_grip",
		"river_bone", "old_bronze", "black_wood", "low_heat", "oil_quench"
	)
	rules.weapons.set_seed(43)
	_send(rules, "Ash", "weapon_make", trait_make)
	var trait_char: Dictionary = character.duplicate(true)
	var trait_rec: Dictionary = _last_record(rules, character)
	var trait_id := String(trait_rec.get("id", ""))
	var trait_payload := {"weapon": trait_id, "mode": "trait"}
	trait_char["weapons"]["ready_at"] = 0.0
	var trait_success_seed := _find_enhance_seed(rules, trait_char, trait_payload, true)
	if trait_success_seed < 0:
		fail.call("could not find a trait-mode enhance success seed")
	else:
		rules.weapons.set_seed(trait_success_seed)
		var trait_res: Dictionary = rules.weapons.enhance_weapon(trait_char, trait_payload, 0.0)
		if bool(trait_res.get("success", false)):
			if String(trait_res.get("added_trait", "")).is_empty():
				# The trait pool may be full; then the success must raise a stat instead.
				if String(trait_res.get("raised_stat", "")).is_empty():
					fail.call("a trait-mode success neither added a trait nor raised a stat")
			else:
				var new_traits: Array = (trait_res.get("weapon", {}) as Dictionary).get("traits", [])
				if new_traits.size() <= (trait_rec.get("traits", []) as Array).size():
					fail.call("a trait-mode success did not add a trait to the weapon")


static func _test_hardening_tradeoff(fail: Callable) -> void:
	var rules = _new_rules()
	if not _join_ready(rules, fail, "the hardening check"):
		return
	_at_forge(rules)
	var character := _character(rules)
	_fill_materials(rules, character)
	rules.weapons.set_seed(51)
	var made: Dictionary = _send(
		rules,
		"Ash",
		"weapon_make",
		_make_payload(
			"road_pattern", "straight_blade", "cross_guard", "short_grip",
			"bog_iron", "old_bronze", "black_wood", "even_heat", "oil_quench"
		)
	)
	if String(made.get("ignored", "")) != "":
		fail.call("the hardening test could not make a base weapon: " + str(made.get("ignored", "")))
		return
	var fresh: Dictionary = _last_record(rules, character)
	var weapon_id := String(fresh.get("id", ""))
	var fresh_stats: Dictionary = fresh.get("stats", {})
	var max_steps := int((rules.weapons.config.get("hardening", {}) as Dictionary).get("max_steps", 0))
	if max_steps < 1:
		fail.call("the hardening data has no steps")
		return
	var previous_stats: Dictionary = fresh_stats.duplicate(true)
	for step in max_steps:
		var ans: Dictionary = _send(rules, "Ash", "weapon_harden", {"weapon": weapon_id})
		if String(ans.get("ignored", "")) != "" or not bool(ans.get("changed", false)):
			fail.call("a hardening step was refused: " + str(ans.get("ignored", "")))
			return
		var now_rec: Dictionary = rules.weapons.record_of(character, weapon_id)
		var now_stats: Dictionary = now_rec.get("stats", {})
		if int(now_stats.get("edge", 0)) <= int(previous_stats.get("edge", 0)):
			fail.call("hardening step " + str(step + 1) + " did not raise edge")
		if int(now_stats.get("wear", 0)) <= int(previous_stats.get("wear", 0)):
			fail.call("hardening step " + str(step + 1) + " did not raise wear")
		if int(now_stats.get("poise", 0)) <= int(previous_stats.get("poise", 0)):
			fail.call("hardening step " + str(step + 1) + " did not raise poise")
		if not (
			int(now_stats.get("speed", 0)) < int(previous_stats.get("speed", 0))
			or int(now_stats.get("repair_need", 0)) > int(previous_stats.get("repair_need", 0))
		):
			fail.call("hardening step " + str(step + 1) + " took nothing back in speed or repair ease")
		previous_stats = now_stats.duplicate(true)
	var hardened: Dictionary = rules.weapons.record_of(character, weapon_id)
	var hardened_stats: Dictionary = hardened.get("stats", {})
	if int(hardened.get("hardening", 0)) != max_steps:
		fail.call("hardening count did not reach the data maximum: " + str(hardened.get("hardening", 0)))
	if int(hardened_stats.get("speed", 0)) >= int(fresh_stats.get("speed", 0)):
		fail.call("fully hardened weapon lost no speed, so there is no trade-off")
	if int(hardened_stats.get("repair_need", 0)) <= int(fresh_stats.get("repair_need", 0)):
		fail.call("fully hardened weapon takes no extra repair need, so there is no trade-off")
	if int(hardened_stats.get("edge", 0)) <= int(fresh_stats.get("edge", 0)) or int(hardened_stats.get("wear", 0)) <= int(fresh_stats.get("wear", 0)) or int(hardened_stats.get("poise", 0)) <= int(fresh_stats.get("poise", 0)):
		fail.call("fully hardened weapon did not raise edge, wear and poise over fresh: " + str(hardened_stats))
	var refused: Dictionary = _send(rules, "Ash", "weapon_harden", {"weapon": weapon_id})
	if String(refused.get("ignored", "")) != "this weapon cannot be hardened further":
		fail.call("hardening past the data maximum was not refused: " + str(refused.get("ignored", "")))
	if JSON.stringify(rules.weapons.record_of(character, weapon_id).get("stats", {})) != JSON.stringify(hardened_stats):
		fail.call("a refused extra hardening changed the weapon stats")


static func _test_discovery_designs_and_skill(fail: Callable) -> void:
	var rules = _new_rules()
	if not _join_ready(rules, fail, "the discovery design check"):
		return
	_at_forge(rules)
	var character := _character(rules)
	_fill_materials(rules, character)
	var locked_payload: Dictionary = _make_payload(
		"standing_stone_pattern", "straight_blade", "cross_guard", "short_grip",
		"bog_iron", "old_bronze", "black_wood", "even_heat", "oil_quench"
	)
	var before_mats: Dictionary = (rules.weapons.ensure_state(character).get("materials", {}) as Dictionary).duplicate(true)
	var refused: Dictionary = _send(rules, "Ash", "weapon_make", locked_payload)
	if String(refused.get("ignored", "")) != "that design has not been discovered yet":
		fail.call("a locked discovery design was not refused: " + str(refused.get("ignored", "")))
	var after_mats: Dictionary = rules.weapons.ensure_state(character).get("materials", {})
	if JSON.stringify(before_mats) != JSON.stringify(after_mats):
		fail.call("a refused locked design spent materials")
	# Record the shore discovery through the existing discovery state.
	Discoveries.record(character, "shore standing stone", "seen", rules.discoveries_config, rules.progress_config)
	var unlocked := false
	for raw: Variant in (rules.view("Ash").get("weapons", {}) as Dictionary).get("designs", []):
		var row: Dictionary = raw
		if String(row.get("id", "")) == "standing_stone_pattern":
			unlocked = bool(row.get("available", false))
	if not unlocked:
		fail.call("the shore standing stone discovery did not unlock its design")
	rules.weapons.set_seed(61)
	var made: Dictionary = _send(rules, "Ash", "weapon_make", locked_payload)
	if String(made.get("ignored", "")) != "":
		fail.call("the discovered design still could not be forged: " + str(made.get("ignored", "")))
	var record: Dictionary = _last_record(rules, character)
	if String(record.get("design", "")) != "standing_stone_pattern":
		fail.call("the discovered design make produced another design: " + str(record.get("design", "")))
	# Designs never appear in the shop data.
	var shop_text := FileAccess.get_file_as_string("res://world/shop.json")
	for did: String in rules.weapons.design_order:
		if shop_text.find(did) >= 0:
			fail.call("a weapon design appears in shop.json: " + did)
	if shop_text.find("sidearm_pattern") >= 0:
		fail.call("the gun pattern appears in shop.json")
	# Skill rises by use on the same rules curve as the other skills.
	var skill_before: Dictionary = (rules.view("Ash").get("weapons", {}) as Dictionary).get("skill", {})
	var uses_before := int(skill_before.get("uses", 0))
	if uses_before < 1:
		fail.call("forging did not raise the weapon skill uses: " + str(skill_before))
	var info_before := RpgSkills.level_and_bonus(uses_before, RpgSkills.load_rules())
	if int(skill_before.get("level", 0)) != int(info_before.get("level", 0)):
		fail.call("the weapon skill level is not the shared skill rules curve: " + str(skill_before))
	# Four hardening steps on a second weapon cross the shared first level line.
	rules.weapons.set_seed(62)
	_send(
		rules, "Ash", "weapon_make",
		_make_payload(
			"road_pattern", "straight_blade", "cross_guard", "short_grip",
			"bog_iron", "old_bronze", "black_wood", "even_heat", "oil_quench"
		)
	)
	var second_id := String(_last_record(rules, character).get("id", ""))
	for _step in rules.weapons.config.get("hardening", {}).get("max_steps", 0):
		_send(rules, "Ash", "weapon_harden", {"weapon": second_id})
	var skill_after: Dictionary = (rules.view("Ash").get("weapons", {}) as Dictionary).get("skill", {})
	var uses_after := int(skill_after.get("uses", 0))
	var info_after := RpgSkills.level_and_bonus(uses_after, RpgSkills.load_rules())
	if uses_after <= uses_before:
		fail.call("hardening did not raise the weapon skill uses")
	if int(skill_after.get("level", 0)) != int(info_after.get("level", 0)):
		fail.call("the weapon skill level drifted from the shared curve after more uses")
	if int(skill_after.get("level", 1)) <= int(skill_before.get("level", 1)):
		fail.call("the weapon skill did not rise by use: " + str(skill_before) + " to " + str(skill_after))
	if String(skill_after.get("line", "")).find("level") < 0:
		fail.call("the weapon skill view has no plain line: " + str(skill_after))


static func _test_gun_rule_and_refusal(fail: Callable) -> void:
	var rules = _new_rules()
	if not _join_ready(rules, fail, "the gun rule check"):
		return
	_at_forge(rules)
	var gun_id := "sidearm_pattern"
	if rules.weapons.gun_design_order.is_empty() or not rules.weapons.gun_designs_by_id.has(gun_id):
		fail.call("the gun rule has no gun pattern")
		return
	# Owner eligibility: only rare elite, high villain and the few underground.
	var cases: Array = [
		["elite", {"kind": "elite", "rank": 2}, true],
		["elite", {"kind": "elite", "rank": 1}, false],
		["elite", {"kind": "townsman", "rank": 9}, false],
		["villain", {"kind": "villain", "level": 3}, true],
		["villain", {"kind": "villain", "level": 2}, false],
		["villain", {"kind": "elite", "level": 9}, false],
		["underground", {"kind": "underground", "rank": 1, "few": true}, true],
		["underground", {"kind": "underground", "rank": 1, "few": false}, false],
		["underground", {"kind": "commoner", "rank": 9, "few": true}, false],
		["shop", {"kind": "shop", "rank": 9}, false],
		["elite", null, false],
	]
	for raw_case: Variant in cases:
		var row: Array = raw_case
		var got: bool = rules.weapons.may_own_gun(String(row[0]), row[1])
		if got != bool(row[2]):
			fail.call("gun owner eligibility wrong for " + str(row))
	# Guns are not normal items, shop stock or common drops.
	var gun_name := String((rules.weapons.gun_designs_by_id[gun_id] as Dictionary).get("name", ""))
	for path: String in [
		"res://rpg/items.json",
		"res://world/shop.json",
		"res://world/creatures.json",
		"res://world/interactives.json",
		"res://world/events.json",
		"res://world/training.json",
	]:
		var text := FileAccess.get_file_as_string(path)
		if text.find(gun_id) >= 0 or (not gun_name.is_empty() and text.find(gun_name) >= 0):
			fail.call("a gun pattern leaks into ordinary item or drop data: " + path)
	# Forging a gun is refused through the normal make command.
	var gun_make: Dictionary = _make_payload(
		gun_id, "straight_blade", "cross_guard", "short_grip",
		"bog_iron", "old_bronze", "black_wood", "even_heat", "oil_quench"
	)
	var refused_make: Dictionary = _send(rules, "Ash", "weapon_make", gun_make)
	if String(refused_make.get("ignored", "")) != "guns are never forged here":
		fail.call("the forge accepted a gun pattern instead of refusing it: " + str(refused_make.get("ignored", "")))
	var character := _character(rules)
	# A bad source cannot hand out a gun.
	var bad_source: Dictionary = rules.grant_gun("Ash", gun_id, "elite", {"kind": "elite", "rank": 1})
	if bool(bad_source.get("ok", false)) or bool(bad_source.get("found", false)):
		fail.call("a low elite source handed out a gun")
	# The rare roll is rare but reachable.
	var grants := 0
	var found_seed := -1
	for s in range(1, 120):
		var scratch := RpgMethod.new_character()
		rules.weapons.set_seed(s)
		var res: Dictionary = rules.weapons.grant_gun(scratch, gun_id, "elite", {"kind": "elite", "rank": 2}, 0.0)
		if bool(res.get("ok", false)):
			grants += 1
			if found_seed < 0:
				found_seed = s
	if grants <= 0 or grants >= 60:
		fail.call("the gun rarity roll is not rare but reachable: " + str(grants) + " grants in 119 seeds")
	if found_seed < 0:
		fail.call("could not find a seed for a rare gun grant")
		return
	rules.weapons.set_seed(found_seed)
	var granted: Dictionary = rules.grant_gun("Ash", gun_id, "elite", {"kind": "elite", "rank": 2})
	if not bool(granted.get("ok", false)) or not bool(granted.get("found", false)):
		fail.call("a qualifying rare elite source did not grant a gun: " + str(granted))
		return
	var gun_record: Dictionary = granted.get("weapon", {})
	var gun_weapon_id := String(gun_record.get("id", ""))
	if String(gun_record.get("kind", "")) != "gun":
		fail.call("the granted gun record is not a gun: " + str(gun_record))
	if String((gun_record.get("source", {}) as Dictionary).get("path", "")) != "elite":
		fail.call("the granted gun did not remember its source path: " + str(gun_record.get("source", {})))
	if rules.weapons.record_of(character, gun_weapon_id).is_empty():
		fail.call("the granted gun did not reach the character's weapon list")
	# Open carry is refused by both the guard check and the law check.
	var carry_open: Dictionary = _send(rules, "Ash", "weapon_carry", {"weapon": gun_weapon_id, "concealed": false})
	if String(carry_open.get("ignored", "")) != "" or not bool(carry_open.get("changed", false)):
		fail.call("the character could not carry the granted gun: " + str(carry_open.get("ignored", "")))
	var refusal_line := String((rules.weapons.config.get("gun_rule", {}) as Dictionary).get("open_carry_refusal", ""))
	for action: String in ["guard_check", "law_check"]:
		var checked: Dictionary = _send(rules, "Ash", action, {})
		if String(checked.get("ignored", "")) != refusal_line:
			fail.call(action + " did not refuse an open gun with the data line: " + str(checked.get("ignored", "")))
		if bool(checked.get("changed", true)):
			fail.call(action + " changed state when refusing an open gun")
	# A concealed gun passes the same check, and open again is refused again.
	var hidden: Dictionary = _send(rules, "Ash", "weapon_carry", {"weapon": gun_weapon_id, "concealed": true})
	if String(hidden.get("ignored", "")) != "":
		fail.call("the character could not conceal the gun: " + str(hidden.get("ignored", "")))
	var hidden_check: Dictionary = _send(rules, "Ash", "guard_check", {})
	if String(hidden_check.get("ignored", "")) != "":
		fail.call("a concealed gun was refused by the guard: " + str(hidden_check.get("ignored", "")))
	if bool((rules.view("Ash").get("weapons", {}) as Dictionary).get("carried", {}).get("gun_open", true)):
		fail.call("a concealed gun still shows as open")
	var open_again: Dictionary = _send(rules, "Ash", "weapon_carry", {"weapon": gun_weapon_id, "concealed": false})
	if String(open_again.get("ignored", "")) != "":
		fail.call("the gun could not be carried open again: " + str(open_again.get("ignored", "")))
	var refused_again: Dictionary = _send(rules, "Ash", "law_check", {})
	if String(refused_again.get("ignored", "")) != refusal_line:
		fail.call("the law check lost the open gun refusal on a second try: " + str(refused_again.get("ignored", "")))


static func _test_save_reconnect_and_restart(fail: Callable) -> void:
	var dir := "user://weapon_check_" + str(Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(dir)
	var store = StoreScript.new(dir)
	var rules = _new_rules()
	if not _join_ready(rules, fail, "the save check"):
		return
	rules.store = store
	rules.players["Ash"]["character"] = CHARACTER_ID
	_at_forge(rules)
	var character := _character(rules)
	_fill_materials(rules, character)
	var payload: Dictionary = _make_payload(
		"road_pattern", "curved_blade", "ring_guard", "long_grip",
		"old_bronze", "folded_steel", "river_bone", "fierce_heat", "water_quench"
	)
	var good_seed := _find_make_seed(rules, payload, "good")
	if good_seed < 0:
		fail.call("the save check could not seed a good make")
		store._remove_tree(ProjectSettings.globalize_path(dir))
		return
	rules.weapons.set_seed(good_seed)
	var made: Dictionary = _send(rules, "Ash", "weapon_make", payload)
	if String(made.get("ignored", "")) != "":
		fail.call("the save check make failed: " + str(made.get("ignored", "")))
		store._remove_tree(ProjectSettings.globalize_path(dir))
		return
	rules.now_time = 1000.0
	var record_before: Dictionary = _last_record(rules, character)
	var weapon_id := String(record_before.get("id", ""))
	var harden_ans: Dictionary = _send(rules, "Ash", "weapon_harden", {"weapon": weapon_id})
	if String(harden_ans.get("ignored", "")) != "":
		fail.call("the save check harden failed: " + str(harden_ans.get("ignored", "")))
	character = _character(rules)
	var enhance_seed := _find_enhance_seed(
		rules, character.duplicate(true), {"weapon": weapon_id, "mode": "stat", "stat": "speed"}, true
	)
	if enhance_seed >= 0:
		rules.weapons.set_seed(enhance_seed)
		var enhance_ans: Dictionary = _send(
			rules, "Ash", "weapon_enhance", {"weapon": weapon_id, "mode": "stat", "stat": "speed"}
		)
		if String(enhance_ans.get("ignored", "")) != "":
			fail.call("the save check enhance failed: " + str(enhance_ans.get("ignored", "")))
	var saved_view: Dictionary = rules.view("Ash")
	var saved_row: Dictionary = _row_by_id((saved_view.get("weapons", {}) as Dictionary).get("weapons", []), weapon_id)
	var saved_weapon_state: Dictionary = (rules.weapons.ensure_state(character) as Dictionary).duplicate(true)
	var saved_materials: Dictionary = (saved_weapon_state.get("materials", {}) as Dictionary).duplicate(true)
	var saved_skill: Dictionary = (saved_view.get("weapons", {}) as Dictionary).get("skill", {})
	rules.save_all()
	var doc: Dictionary = store.load_character(CHARACTER_ID)
	if doc.is_empty() or not doc.has("weapons"):
		fail.call("the saved character document has no top-level weapons state")
		store._remove_tree(ProjectSettings.globalize_path(dir))
		return
	var doc_record: Dictionary = _row_by_id((doc.get("weapons", {}) as Dictionary).get("list", []), weapon_id)
	if doc_record.is_empty():
		fail.call("the saved character's top-level weapons state lost the weapon")
	elif not _same_weapon_row(rules.weapons.normalize_record(doc_record), saved_row):
		fail.call("the saved top-level weapon drifted from the live weapon")
	var role := String(rules.players["Ash"].get("role", ""))
	var party_char: Dictionary = ((doc.get("party", {}) as Dictionary).get("characters", {}) as Dictionary).get(role, {})
	var party_record: Dictionary = _row_by_id((party_char.get("weapons", {}) as Dictionary).get("list", []), weapon_id)
	if party_record.is_empty():
		fail.call("the weapon did not save inside the party character")
	# Reconnect: leave and join get the same character and the same weapon.
	rules.leave("Ash")
	var rejoined: Dictionary = rules.join("Ash", 2)
	if rejoined.is_empty():
		fail.call("the saved character could not reconnect")
	else:
		var relog_row: Dictionary = _row_by_id((rejoined.get("weapons", {}) as Dictionary).get("weapons", []), weapon_id)
		if relog_row.is_empty():
			fail.call("reconnect lost the saved weapon")
		elif not _same_weapon_row(relog_row, saved_row):
			fail.call("reconnect changed the saved weapon")


		var relog_mats: Dictionary = rules.weapons.ensure_state(_character(rules)).get("materials", {})
		if JSON.stringify(relog_mats) != JSON.stringify(saved_materials):
			fail.call("reconnect changed the saved weapon materials")
	# Another player sees none of this character's weapons.
	rules.join("Bob", 3)
	var bob_view: Dictionary = rules.view("Bob")
	if int((bob_view.get("weapons", {}) as Dictionary).get("count", -1)) != 0:
		fail.call("another player sees the first player's weapons: " + str((bob_view.get("weapons", {}) as Dictionary).get("weapons", [])))
	# Server restart with a fresh rules object, while Bob is online so Ash takes a fresh seat.
	var doc_again: Dictionary = store.load_character(CHARACTER_ID)
	var restarted = WorldRules.new()
	restarted.store = store
	if not restarted.start(CHAPTER):
		fail.call("the restarted weapon world did not start: " + str(restarted.errors))
		store._remove_tree(ProjectSettings.globalize_path(dir))
		return
	restarted.join("Bob", 4)
	var resumed: Dictionary = restarted.resume(doc_again, 5)
	if resumed.is_empty():
		fail.call("the restarted world refused the saved character")
		store._remove_tree(ProjectSettings.globalize_path(dir))
		return
	var restart_row: Dictionary = _row_by_id((resumed.get("weapons", {}) as Dictionary).get("weapons", []), weapon_id)
	if restart_row.is_empty():
		fail.call("server restart lost the saved weapon")
	elif not _same_weapon_row(restart_row, saved_row):
		fail.call("server restart changed the saved weapon")
	var restart_mats: Dictionary = restarted.weapons.ensure_state(_character(restarted)).get("materials", {})
	if JSON.stringify(restart_mats) != JSON.stringify(saved_materials):
		fail.call("server restart changed the saved weapon materials")
	var restart_skill: Dictionary = (resumed.get("weapons", {}) as Dictionary).get("skill", {})
	if int(restart_skill.get("uses", -1)) != int(saved_skill.get("uses", -2)):
		fail.call("server restart lost the weapon skill uses: " + str(restart_skill) + " vs " + str(saved_skill))
	if int(restart_skill.get("level", -1)) != int(saved_skill.get("level", -2)):
		fail.call("server restart lost the weapon skill level")
	store._remove_tree(ProjectSettings.globalize_path(dir))


static func _same_weapon_row(a: Dictionary, b: Dictionary) -> bool:
	if a.is_empty() or b.is_empty():
		return false
	for key: String in ["build_key", "marks", "traits"]:
		if JSON.stringify(a.get(key, null)) != JSON.stringify(b.get(key, null)):
			return false
	if int(a.get("hardening", -1)) != int(b.get("hardening", -2)):
		return false
	var sa: Dictionary = a.get("stats", {})
	var sb: Dictionary = b.get("stats", {})
	for key: String in STAT_KEYS:
		if int(sa.get(key, -9999)) != int(sb.get(key, -9998)):
			return false
	return true


static func _row_by_id(list: Variant, id: String) -> Dictionary:
	if typeof(list) != TYPE_ARRAY:
		return {}
	for raw: Variant in list:
		if typeof(raw) == TYPE_DICTIONARY and String((raw as Dictionary).get("id", "")) == id:
			return (raw as Dictionary).duplicate(true)
	return {}


static func _test_malformed_config_refuses_start(fail: Callable) -> void:
	var rules = _new_rules()
	if not _join_ready(rules, fail, "the malformed weapon config check"):
		return
	var raw_text := FileAccess.get_file_as_string("res://world/weapons.json")
	var parsed: Variant = JSON.parse_string(raw_text)
	if typeof(parsed) != TYPE_DICTIONARY:
		fail.call("weapons.json did not parse for the malformed config test")
		return
	var bad: Dictionary = (parsed as Dictionary).duplicate(true)
	bad["note"] = "not a placeholder"
	bad["hardening"] = {"max_steps": 4, "per_step": {"edge": 2, "wear": 2, "poise": 1, "speed": 1, "repair_need": 0}}
	var path := "user://weapons_bad_" + str(Time.get_ticks_usec()) + ".json"
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		fail.call("could not write the malformed weapons temp file")
		return
	file.store_string(JSON.stringify(bad))
	file.close()
	var probe = WorldRules.new()
	probe.weapons_path = path
	probe.start(CHAPTER)
	var found := false
	for raw_err: Variant in probe.errors:
		if String(raw_err).find("weapons.json") >= 0:
			found = true
	if not found:
		fail.call("a bad weapons data file did not refuse start with a weapons.json error: " + str(probe.errors))
	# The module itself also refuses a hardening trade-off that takes nothing back.
	var map = rules._map_of(WorldRules.TOWN_MAP)
	var w = rules.weapons.get_script().new()
	w.setup(map, path, rules._weapon_known_discoveries())
	if w.errors.is_empty():
		fail.call("the weapons module accepted a bad data file")
	if not w.setup(map, "res://world/weapons.json", rules._weapon_known_discoveries()):
		fail.call("the weapons module did not load the good data after a bad load: " + str(w.errors))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
