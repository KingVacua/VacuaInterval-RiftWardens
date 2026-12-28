extends SceneTree
## Headless check of the part-based weapon making, enhancing and hardening rules.
##
##   godot --headless --path game --script res://tests/weapon_parts_check.gd
##
## Prints "WEAPON PARTS OK" and exits 0, or lists the failures and exits 1.

const WorldWeaponParts := preload("res://server/world_weapon_parts.gd")
const WorldRules := preload("res://server/world_rules.gd")
const RpgMethod := preload("res://rpg/method.gd")
const CHAPTER := "res://chapters/chapter_01.json"
const CONFIG_PATH := "res://world/weapon_parts.json"

var failures: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var w = WorldWeaponParts.new()
	if not w.setup(CONFIG_PATH):
		_fail("weapon parts data did not load: " + str(w.errors))
		_finish()
		return
	_test_data(w)
	_test_determinism_and_part_swaps(w)
	_test_five_thousand_distinct_weapons(w)
	_test_enhance(w)
	_test_hardening(w)
	_test_broken_data(w)
	_test_server_actions(w)
	_finish()


func _finish() -> void:
	if failures.is_empty():
		print("WEAPON PARTS OK")
		quit(0)
		return
	for line: String in failures:
		printerr("WEAPON PARTS FAIL: " + line)
	quit(1)


func _fail(line: String) -> void:
	failures.append(line)


func _check(condition: bool, line: String) -> void:
	if not condition:
		_fail(line)


func _base_parts(w) -> Dictionary:
	var out: Dictionary = {}
	for slot: String in w.SLOT_ORDER:
		out[slot] = String((w.slot_order_ids[slot] as Array)[0])
	return out


func _swap_parts(w, parts: Dictionary, slot: String) -> Dictionary:
	var out := parts.duplicate(true)
	var ids: Array = w.slot_order_ids[slot]
	for raw: Variant in ids:
		if String(raw) != String(parts[slot]):
			out[slot] = String(raw)
			break
	return out


func _make(w, parts: Dictionary, now := 0.0) -> Dictionary:
	var character: Dictionary = RpgMethod.new_character()
	var result: Dictionary = w.make_weapon(character, {"parts": parts.duplicate(true)}, now)
	if not bool(result.get("ok", false)):
		_fail("make_weapon refused a valid part set: " + String(result.get("line", "")))
	return result


func _required_stats_ok(stats: Dictionary) -> bool:
	for key: String in ["reach", "weight", "balance", "armour_piercing", "durability", "swing_speed", "recovery", "control"]:
		if not stats.has(key):
			return false
	if not stats.has("damage_by_type") or typeof(stats.get("damage_by_type", null)) != TYPE_DICTIONARY:
		return false
	var dmg: Dictionary = stats["damage_by_type"]
	for key2: String in ["cut", "bash", "pierce"]:
		if not dmg.has(key2):
			return false
	return true


func _test_data(w) -> void:
	_check(w.SLOT_ORDER.size() == 7, "the part set does not have seven slots")
	for slot: String in ["head", "shaft", "guard", "grip", "pommel", "binding", "treatment"]:
		_check(w.slot_options.has(slot) and not (w.slot_options[slot] as Dictionary).is_empty(), "slot has no parts: " + slot)
		for raw_id: Variant in w.slot_order_ids.get(slot, []):
			var pid := String(raw_id)
			var opt: Dictionary = w.part_option(slot, pid)
			for key: String in ["material", "mass", "hardness", "flexibility", "length", "balance_point", "finish"]:
				_check(opt.has(key), "part is missing " + key + ": " + pid)
			_check(String(opt.get("material", "")).begins_with("PLACEHOLDER:"), "part material is not placeholder: " + pid)
			_check(String(opt.get("finish", "")).begins_with("PLACEHOLDER:"), "part finish is not placeholder: " + pid)
			_check(String(pid).to_lower().find("gun") < 0 and String(pid).to_lower().find("car") < 0, "a gun or car is in the part tree: " + pid)
	_check(w.combination_count() >= 5000, "the part set has fewer than 5,000 builds")
	_check(w.trait_by_id.size() == 5, "the enhance tree does not have five traits")
	for tid: String in w.REQUIRED_TRAITS:
		_check(w.trait_by_id.has(tid), "required trait is missing: " + tid)
	for hid: String in w.heat_order:
		_check(String(hid).to_lower().find("gun") < 0 and String(hid).to_lower().find("car") < 0, "a gun or car is in the heat tree: " + hid)
	for qid: String in w.quench_order:
		_check(String(qid).to_lower().find("gun") < 0 and String(qid).to_lower().find("car") < 0, "a gun or car is in the quench tree: " + qid)
	_check(String(w.config.get("note", "")).find("magic") >= 0, "weapon parts data does not say no step needs magic")


func _test_determinism_and_part_swaps(w) -> void:
	var parts := _base_parts(w)
	var first_char: Dictionary = RpgMethod.new_character()
	var first: Dictionary = w.make_weapon(first_char, {"parts": parts}, 1.0)
	_check(bool(first.get("ok", false)), "the base make failed")
	var first_id := String(first.get("id", ""))
	var first_stats: Dictionary = first.get("stats", {})
	_check(_required_stats_ok(first_stats), "the made weapon is missing a required stat")
	# Making the same parts again, on the same character and on another, gives the same weapon.
	var again_char: Dictionary = RpgMethod.new_character()
	var again: Dictionary = w.make_weapon(again_char, {"parts": parts}, 2.0)
	_check(String(again.get("id", "")) == first_id, "the same parts gave a different id on another character")
	_check(JSON.stringify(again.get("stats", {})) == JSON.stringify(first_stats), "the same parts gave different stats on another character")
	var repeat: Dictionary = w.make_weapon(first_char, {"parts": parts}, 3.0)
	_check(String(repeat.get("id", "")) == first_id, "the same parts gave a different id on the same character")
	_check(bool(repeat.get("existing", false)), "making the same parts again did not keep the one weapon")
	_check((w.ensure_state(first_char).get("list", []) as Array).size() == 1, "the same parts made a duplicate weapon record")
	# Every slot swap gives a new id and a different play read.
	var base_sig := JSON.stringify(first_stats)
	for slot: String in w.SLOT_ORDER:
		var swapped := _swap_parts(w, parts, slot)
		var other: Dictionary = _make(w, swapped)
		_check(String(other.get("id", "")) != first_id, "swapping " + slot + " gave the same weapon id")
		_check(JSON.stringify(other.get("stats", {})) != base_sig, "swapping " + slot + " gave the same stats")
		_check(_required_stats_ok(other.get("stats", {})), "swapping " + slot + " lost a required stat")
	# Two weapons of the same kind from different heads read differently in several play stats.
	var other_head_parts := parts.duplicate(true)
	other_head_parts["head"] = "curved_head"
	var other_head: Dictionary = _make(w, other_head_parts)
	var a: Dictionary = first_stats
	var b: Dictionary = other_head.get("stats", {})
	var diff_keys := 0
	for key: String in ["reach", "weight", "balance", "armour_piercing", "durability", "swing_speed", "recovery", "control"]:
		if int(a.get(key, 0)) != int(b.get(key, 0)):
			diff_keys += 1
	_check(diff_keys >= 4, "two heads do not read differently enough in play stats: " + str(diff_keys))
	# Saved state keeps the same id, stats and history.
	var loaded: Variant = JSON.parse_string(JSON.stringify(first_char))
	if typeof(loaded) == TYPE_DICTIONARY:
		var saved_state: Dictionary = w.ensure_state(loaded)
		var saved_rec: Dictionary = w.record_of_state(saved_state, first_id)
		_check(not saved_rec.is_empty(), "the made weapon did not survive a save round trip")
		_check(JSON.stringify(saved_rec.get("stats", {})) == base_sig, "the saved weapon stats changed after load")
	else:
		_fail("the made weapon state did not serialize")


func _test_five_thousand_distinct_weapons(w) -> void:
	var slots: Array = w.SLOT_ORDER
	var option_lists: Array = []
	for slot: String in slots:
		option_lists.append((w.slot_order_ids[slot] as Array).duplicate())
	var total: int = int(w.combination_count())
	var target: int = mini(5000, total)
	var ids: Dictionary = {}
	var sigs: Dictionary = {}
	var indices: Array = []
	for _i in slots.size():
		indices.append(0)
	for _n in target:
		var parts: Dictionary = {}
		for s in slots.size():
			parts[String(slots[s])] = String((option_lists[s] as Array)[indices[s]])
		var made: Dictionary = _make(w, parts)
		var wid := String(made.get("id", ""))
		ids[wid] = int(ids.get(wid, 0)) + 1
		sigs[JSON.stringify(made.get("stats", {}))] = true
		var overflow := true
		for pos in range(slots.size() - 1, -1, -1):
			indices[pos] = int(indices[pos]) + 1
			if int(indices[pos]) < (option_lists[pos] as Array).size():
				overflow = false
				break
			indices[pos] = 0
		if overflow:
			break
	_check(ids.size() == target, "5,000 builds did not give 5,000 distinct weapon ids: " + str(ids.size()))
	for raw_id: Variant in ids:
		_check(int(ids[raw_id]) == 1, "a weapon id repeated in the 5,000 builds: " + String(raw_id))
	_check(sigs.size() >= 1000, "the 5,000 builds give too few distinct stat reads: " + str(sigs.size()))


func _test_enhance(w) -> void:
	var parts := _base_parts(w)
	var base_char: Dictionary = RpgMethod.new_character()
	var made: Dictionary = w.make_weapon(base_char, {"parts": parts}, 10.0)
	var weapon_id := String(made.get("id", ""))
	var base_record: Dictionary = w.record_of(base_char, weapon_id)
	var base_stats: Dictionary = base_record.get("stats", {})
	# Find a seed that fails the enhancement, then prove the base weapon stays usable.
	var failed: Dictionary = {}
	var failed_char: Dictionary = {}
	for s in range(1, 400):
		w.set_seed(s)
		var scratch: Dictionary = base_char.duplicate(true)
		var res: Dictionary = w.enhance_weapon(scratch, {"weapon": weapon_id, "trait": "sharper_edge"}, 11.0)
		if bool(res.get("ok", false)) and not bool(res.get("success", true)):
			failed = res
			failed_char = scratch
			break
	_check(not failed.is_empty(), "could not find an enhancement failure seed")
	if not failed.is_empty():
		var failed_rec: Dictionary = w.record_of(failed_char, weapon_id)
		_check(not failed_rec.is_empty(), "a failed enhancement removed the base weapon")
		_check(String(failed_rec.get("id", "")) == weapon_id, "a failed enhancement changed the base weapon id")
		_check(int(failed_res_quality(failed)) > 0, "a failed enhancement cost no part quality")
		var fstats: Dictionary = failed_rec.get("stats", {})
		_check(_required_stats_ok(fstats), "a failed enhancement broke the base weapon stats")
		_check(int(fstats.get("durability", 0)) > 0, "a failed enhancement left no durability")
		var dmg: Dictionary = fstats.get("damage_by_type", {})
		for dk: String in ["cut", "bash", "pierce"]:
			_check(int(dmg.get(dk, 0)) > 0, "a failed enhancement removed damage type " + dk)
		_check(not (failed_rec.get("traits", []) as Array).has("sharper_edge"), "a failed enhancement still added the trait")
		var hist: Array = failed_rec.get("enhance_history", [])
		_check(hist.size() == 1 and not bool((hist[0] as Dictionary).get("success", true)), "a failed enhancement did not add a history entry")
		_check(String(failed.get("line", "")).find("usable") >= 0, "the failure line does not say the base weapon stays usable")
		# The failed weapon can be worked again.
		w.set_seed(1)
		var retry: Dictionary = w.enhance_weapon(failed_char, {"weapon": weapon_id, "trait": "better_grip"}, 12.0)
		_check(bool(retry.get("ok", false)), "the base weapon could not be worked after a failed enhancement")
	# Find a success and check it adds one trait and carries history.
	var success: Dictionary = {}
	for s in range(1, 400):
		w.set_seed(s)
		var scratch2: Dictionary = base_char.duplicate(true)
		var res2: Dictionary = w.enhance_weapon(scratch2, {"weapon": weapon_id, "trait": "sharper_edge"}, 13.0)
		if bool(res2.get("ok", false)) and bool(res2.get("success", false)):
			success = res2
			break
	_check(not success.is_empty(), "could not find an enhancement success seed")
	if not success.is_empty():
		var sw: Dictionary = success.get("weapon", {})
		var straits: Array = sw.get("traits", [])
		_check(straits.size() == 1 and String(straits[0]) == "sharper_edge", "a successful enhancement did not add exactly one trait")
		_check(int(success.get("quality_spent", 0)) > 0, "a successful enhancement cost no part quality")
		_check((sw.get("enhance_history", []) as Array).size() == 1, "a successful enhancement did not carry its history")
		var new_stats: Dictionary = sw.get("stats", {})
		_check(int((new_stats.get("damage_by_type", {}) as Dictionary).get("cut", 0)) >= int((base_stats.get("damage_by_type", {}) as Dictionary).get("cut", 0)), "sharper edge lowered cut")
	_check(w.trait_by_id.has("heavier_head") and w.trait_by_id.has("longer_reach") and w.trait_by_id.has("better_grip") and w.trait_by_id.has("hardened_spine"), "the five named enhancement traits are not all present")


func failed_res_quality(res: Dictionary) -> int:
	return int(res.get("quality_spent", 0))


func _test_hardening(w) -> void:
	var parts := _base_parts(w)
	var base_char: Dictionary = RpgMethod.new_character()
	var made: Dictionary = w.make_weapon(base_char, {"parts": parts}, 20.0)
	var weapon_id := String(made.get("id", ""))
	var base_stats: Dictionary = made.get("stats", {})
	# One hardened copy of the parts.
	var hard_char: Dictionary = base_char.duplicate(true)
	var hard_res: Dictionary = {}
	for step in int(w.harden_cfg.get("max_steps", 4)):
		hard_res = w.harden_weapon(hard_char, {"weapon": weapon_id, "heat": "fierce_heat", "quench": "water_quench"}, 21.0 + step)
		_check(bool(hard_res.get("ok", false)), "a hardening step was refused: " + String(hard_res.get("line", "")))
	var hard_rec: Dictionary = w.record_of(hard_char, weapon_id)
	var hard_stats: Dictionary = hard_rec.get("stats", {})
	_check(String(hard_res.get("outcome", "")) == "chips", "a too-hard blade did not chip: " + String(hard_res.get("outcome", "")))
	_check(String(hard_res.get("line", "")).to_lower().find("chip") >= 0, "the too-hard failure line does not mention chipping")
	_check(int(hard_stats.get("hardness", 0)) > int(base_stats.get("hardness", 0)), "hardening did not raise hardness")
	_check(int(hard_stats.get("flexibility", 0)) < int(base_stats.get("flexibility", 0)), "hardening did not lower flexibility")
	_check(int(hard_stats.get("chip_risk", 0)) > 0, "the too-hard weapon shows no chip risk")
	_check(int(hard_stats.get("durability", 0)) > 0, "the chipped weapon is not usable")
	var extra: Dictionary = w.harden_weapon(hard_char, {"weapon": weapon_id, "heat": "fierce_heat", "quench": "water_quench"}, 30.0)
	_check(bool(extra.get("refused", false)), "hardening past the step limit was not refused")
	# One soft copy of the same parts.
	var soft_char: Dictionary = base_char.duplicate(true)
	var soft_res: Dictionary = {}
	for step2 in int(w.harden_cfg.get("max_steps", 4)):
		soft_res = w.harden_weapon(soft_char, {"weapon": weapon_id, "heat": "banked_heat", "quench": "sand_cool"}, 31.0 + step2)
		_check(bool(soft_res.get("ok", false)), "a softening step was refused: " + String(soft_res.get("line", "")))
	var soft_rec: Dictionary = w.record_of(soft_char, weapon_id)
	var soft_stats: Dictionary = soft_rec.get("stats", {})
	_check(String(soft_res.get("outcome", "")) == "bends", "a too-soft blade did not bend: " + String(soft_res.get("outcome", "")))
	_check(String(soft_res.get("line", "")).to_lower().find("bend") >= 0, "the too-soft failure line does not mention bending")
	_check(int(soft_stats.get("flexibility", 0)) > int(base_stats.get("flexibility", 0)), "softening did not raise flexibility")
	_check(int(soft_stats.get("hardness", 0)) < int(base_stats.get("hardness", 0)), "softening did not lower hardness")
	_check(int(soft_stats.get("bend_risk", 0)) > 0, "the too-soft weapon shows no bend risk")
	_check(int(soft_stats.get("durability", 0)) > 0, "the bent weapon is not usable")
	_check(String(soft_rec.get("id", "")) == String(hard_rec.get("id", "")), "hardening changed the parts id")
	_check(String(w.outcome_of(hard_rec).get("outcome", "")) == "chips", "the hardened weapon record does not read as chips")
	_check(String(w.outcome_of(soft_rec).get("outcome", "")) == "bends", "the soft weapon record does not read as bends")
	_check(String(hard_res.get("outcome", "")) != String(soft_res.get("outcome", "")), "the hardened and soft weapons share the same outcome")
	_check(JSON.stringify(hard_stats) != JSON.stringify(soft_stats), "the hardened and soft weapons share the same stats")


func _test_broken_data(w) -> void:
	var base: Dictionary = w.config.duplicate(true)
	var gun: Dictionary = base.duplicate(true)
	(gun["slots"]["head"]["options"][0] as Dictionary)["id"] = "gun_head"
	var path := "user://weapon_parts_bad_" + str(Time.get_ticks_usec()) + ".json"
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		_fail("could not write the malformed weapon parts file")
		return
	file.store_string(JSON.stringify(gun))
	file.close()
	var probe = WorldWeaponParts.new()
	var loaded: bool = probe.setup(path)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	_check(not loaded, "a gun part in the crafting tree did not fail validation")
	var found_gun := false
	for raw_err: Variant in probe.errors:
		if String(raw_err).to_lower().find("gun") >= 0 or String(raw_err).to_lower().find("car") >= 0:
			found_gun = true
	_check(found_gun, "a gun part in the crafting tree was not named in the error")
	var missing: Dictionary = base.duplicate(true)
	(missing["slots"]["grip"]["options"][0] as Dictionary).erase("mass")
	var path2 := "user://weapon_parts_bad2_" + str(Time.get_ticks_usec()) + ".json"
	var file2 := FileAccess.open(path2, FileAccess.WRITE)
	if file2 != null:
		file2.store_string(JSON.stringify(missing))
		file2.close()
		var probe2 = WorldWeaponParts.new()
		var loaded2: bool = probe2.setup(path2)
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path2))
		_check(not loaded2, "a part missing mass did not fail validation")


func _test_server_actions(_w) -> void:
	var rules = WorldRules.new()
	if not rules.start(CHAPTER):
		_fail("world rules did not start for the weapon parts action check: " + str(rules.errors))
		return
	rules.join("Ash", 1)
	if rules.part_weapons == null:
		_fail("world rules has no part weapon module")
		return
	if rules.weapons != null:
		rules.players["Ash"]["map"] = rules.weapons.forge_map
		rules.players["Ash"]["x"] = rules.weapons.forge_tile.x
		rules.players["Ash"]["y"] = rules.weapons.forge_tile.y
		rules.players["Ash"]["path"] = []
	var parts: Dictionary = {}
	for slot: String in rules.part_weapons.SLOT_ORDER:
		parts[slot] = String((rules.part_weapons.slot_order_ids[slot] as Array)[0])
	rules.set_part_weapon_seed(5)
	var made: Dictionary = rules.handle("Ash", "part_weapon_make", {"parts": parts}, 1)
	_check(String(made.get("ignored", "")) == "" and bool(made.get("changed", false)), "the server part weapon make action was refused: " + str(made.get("ignored", "")))
	var wid := String(made.get("id", ""))
	var weapons_view: Dictionary = rules.view("Ash").get("part_weapons", {})
	_check(int(weapons_view.get("count", 0)) == 1, "the part weapons view does not list the made weapon")
	_check(int(weapons_view.get("combination_count", 0)) >= 5000, "the part weapons view does not show 5,000+ builds")
	var enh: Dictionary = rules.handle("Ash", "part_weapon_enhance", {"weapon": wid, "trait": "sharper_edge"}, 2)
	_check(bool(enh.get("changed", false)), "the server part weapon enhance action did not change the weapon")
	var hard: Dictionary = rules.handle("Ash", "part_weapon_harden", {"weapon": wid, "heat": "even_heat", "quench": "oil_quench"}, 3)
	_check(bool(hard.get("changed", false)), "the server part weapon harden action did not change the weapon")
	var saved_view: Dictionary = rules.view("Ash").get("part_weapons", {})
	_check((saved_view.get("weapons", []) as Array).size() == 1, "the server part weapons view lost the weapon after enhance and harden")
	var row: Dictionary = (saved_view.get("weapons", []) as Array)[0]
	_check(String(row.get("id", "")) == wid, "the server changed the stable weapon id")
	_check(_required_stats_ok(row.get("stats", {})), "the server weapon lost a required stat")
	var log_lines: Array = rules.party.get("log", [])
	_check(not log_lines.is_empty(), "the server part weapon action wrote no log line")
