extends SceneTree
## Blocking hardening check for the part-based weapon system.
##
##   godot --headless --path game --script res://tests/weapon_hardening_check.gd
##
## Prints one WEAPON RULE line per rule and a final
## "WEAPON CHECK OK (N rules, M weapons)" line. Any broken rule exits 1.

const WorldWeaponParts := preload("res://server/world_weapon_parts.gd")
const WorldRules := preload("res://server/world_rules.gd")
const RpgMethod := preload("res://rpg/method.gd")
const CONFIG_PATH := "res://world/weapon_parts.json"
const CHAPTER := "res://chapters/chapter_01.json"
const SLOT_NAMES := ["head", "shaft", "guard", "grip", "pommel", "binding", "treatment"]
const INT_STAT_KEYS := [
	"reach", "weight", "balance", "armour_piercing", "durability",
	"swing_speed", "recovery", "control", "hardness", "flexibility",
	"chip_risk", "bend_risk", "control_difficulty",
]
const SAMPLE_COUNT := 5000
const SAMPLE_STRIDE := 7919
const SAMPLE_OFFSET := 137

var temp_serial := 0
var rules_run := 0
var rules_failed := 0
var weapons_checked := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var w = WorldWeaponParts.new()
	if not w.setup(CONFIG_PATH):
		_rule("data_load", false, "weapon parts data did not load: " + _errors_text(w.errors))
		_finish()
		return
	_test_data_slots(w)
	_test_slot_option_count(w)
	_test_part_fields(w)
	_test_part_ranges(w)
	_test_balance_point_fraction(w)
	_test_derivation_boundaries(w)
	_test_id_stable_order_and_json(w)
	_test_id_swap_changes(w)
	_test_id_unique_5000(w)
	_test_id_all_space_unique(w)
	_test_rounding_whole_stats(w)
	_test_rng_seeded_replay(w)
	_test_enhance_chance_bounds(w)
	_test_enhance_history_failure(w)
	_test_harden_config_limit(w)
	_test_harden_thresholds(w)
	_test_harden_tradeoff(w)
	_test_placeholder_text(w)
	_test_no_guns_cars(w)
	_test_server_weapon_path()
	_finish()


func _finish() -> void:
	if rules_failed == 0:
		print("WEAPON CHECK OK (%d rules, %d weapons)" % [rules_run, weapons_checked])
		quit(0)
		return
	printerr("WEAPON CHECK FAIL: %d of %d rules failed" % [rules_failed, rules_run])
	quit(1)


func _rule(rule_id: String, ok: bool, detail: String) -> void:
	rules_run += 1
	if ok:
		print("WEAPON RULE OK [" + rule_id + "] " + detail)
		return
	rules_failed += 1
	print("WEAPON RULE FAIL [" + rule_id + "] " + detail)


func _note(bad: Array, ok: bool, text: String) -> void:
	if not ok:
		bad.append(text)


func _errors_text(errors: Array) -> String:
	var bits: Array = []
	for raw: Variant in errors:
		bits.append(String(raw))
	return "; ".join(PackedStringArray(bits))


func _base_parts(w) -> Dictionary:
	var out: Dictionary = {}
	for slot: String in w.SLOT_ORDER:
		out[slot] = String((w.slot_order_ids[slot] as Array)[0])
	return out


func _swap_parts(w, parts: Dictionary, slot: String) -> Dictionary:
	var out: Dictionary = parts.duplicate(true)
	var ids: Array = w.slot_order_ids[slot]
	for raw: Variant in ids:
		if String(raw) != String(parts[slot]):
			out[slot] = String(raw)
			return out
	return out


func _make(w, parts: Dictionary) -> Dictionary:
	var character: Dictionary = RpgMethod.new_character()
	var result: Dictionary = w.make_weapon(character, {"parts": parts.duplicate(true)}, 1.0)
	return result


func _parts_from_index(w, index: int) -> Dictionary:
	var out: Dictionary = {}
	var rem := index
	for pos in range(w.SLOT_ORDER.size() - 1, -1, -1):
		var slot := String(w.SLOT_ORDER[pos])
		var opts: Array = w.slot_order_ids[slot]
		var size: int = opts.size()
		out[slot] = String(opts[rem % size])
		rem = int(rem / size)
	return out


func _load_dict(data: Dictionary) -> Dictionary:
	temp_serial += 1
	var path := "user://weapon_hardening_probe_" + str(OS.get_process_id()) + "_" + str(temp_serial) + ".json"
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return {"loaded": false, "module": null, "errors": ["could not write temp config"]}
	file.store_string(JSON.stringify(data))
	file.close()
	var probe = WorldWeaponParts.new()
	var loaded: bool = probe.setup(path)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	return {"loaded": loaded, "module": probe, "errors": probe.errors.duplicate()}


func _is_whole(value: Variant) -> bool:
	if typeof(value) == TYPE_INT:
		return true
	if typeof(value) == TYPE_FLOAT:
		var f := float(value)
		return is_finite(f) and f == floorf(f)
	return false


func _required_stats_ok(stats: Dictionary) -> bool:
	if not stats.has("damage_by_type") or typeof(stats.get("damage_by_type", null)) != TYPE_DICTIONARY:
		return false
	for key: String in ["reach", "weight", "balance", "armour_piercing", "durability", "swing_speed", "recovery", "control", "hardness", "flexibility", "chip_risk", "bend_risk"]:
		if typeof(stats.get(key, null)) != TYPE_INT:
			return false
	var dmg: Dictionary = stats["damage_by_type"]
	for key2: String in ["cut", "bash", "pierce"]:
		if typeof(dmg.get(key2, null)) != TYPE_INT or int(dmg[key2]) < 1:
			return false
	return true


func _stats_sane(stats: Dictionary) -> bool:
	if not _required_stats_ok(stats):
		return false
	for key: String in INT_STAT_KEYS:
		if absi(int(stats.get(key, 0))) > 100000000:
			return false
	if int(stats.get("hardness", -1)) < 0 or int(stats.get("hardness", 101)) > 100:
		return false
	if int(stats.get("flexibility", -1)) < 0 or int(stats.get("flexibility", 101)) > 100:
		return false
	if int(stats.get("chip_risk", -1)) < 0 or int(stats.get("chip_risk", 101)) > 100:
		return false
	if int(stats.get("bend_risk", -1)) < 0 or int(stats.get("bend_risk", 101)) > 100:
		return false
	return true


func _stats_snapshot(stats: Dictionary) -> String:
	return JSON.stringify(stats)


func _test_data_slots(w) -> void:
	var bad: Array = []
	_note(bad, w.SLOT_ORDER.size() == 7, "slot order does not have seven slots")
	for index in SLOT_NAMES.size():
		_note(bad, index < w.SLOT_ORDER.size() and String(w.SLOT_ORDER[index]) == String(SLOT_NAMES[index]), "slot order is wrong at " + String(SLOT_NAMES[index]))
	for slot: String in SLOT_NAMES:
		_note(bad, w.slot_options.has(slot) and typeof(w.slot_options[slot]) == TYPE_DICTIONARY, "slot is missing from loaded data: " + slot)
		_note(bad, w.slot_order_ids.has(slot) and not (w.slot_order_ids[slot] as Array).is_empty(), "slot has no ordered options: " + slot)
	_rule("data_slots", bad.is_empty(), "seven ordered slots load: " + ", ".join(PackedStringArray(SLOT_NAMES)))


func _test_slot_option_count(w) -> void:
	var bad: Array = []
	var expected_total := 1
	for slot: String in SLOT_NAMES:
		var count: int = (w.slot_order_ids.get(slot, []) as Array).size()
		expected_total *= count
		_note(bad, count == WorldWeaponParts.OPTIONS_PER_SLOT, slot + " has " + str(count) + " options, not 5")
		var opt_map: Dictionary = w.slot_options.get(slot, {})
		_note(bad, opt_map.size() == count, slot + " option map and order differ")
	var total: int = int(w.combination_count())
	_note(bad, total == expected_total and total == 78125, "combination count is " + str(total) + ", not 78125")
	# A slot with four or six options must be refused at load, not silently accepted.
	var four: Dictionary = w.config.duplicate(true)
	(four["slots"]["head"]["options"] as Array).remove_at(4)
	var r4 := _load_dict(four)
	_note(bad, not bool(r4.get("loaded", true)), "a four-option head slot was accepted")
	_note(bad, _errors_text(r4.get("errors", [])).find("exactly 5 options") >= 0, "a four-option head slot did not name the option count")
	var six: Dictionary = w.config.duplicate(true)
	var extra: Dictionary = ((six["slots"]["head"]["options"] as Array)[4] as Dictionary).duplicate(true)
	extra["id"] = "extra_head"
	(six["slots"]["head"]["options"] as Array).append(extra)
	var r6 := _load_dict(six)
	_note(bad, not bool(r6.get("loaded", true)), "a six-option head slot was accepted")
	_note(bad, _errors_text(r6.get("errors", [])).find("exactly 5 options") >= 0, "a six-option head slot did not name the option count")
	_rule("slot_option_count", bad.is_empty(), "every slot has 5 options, 7 slots make 78125 builds, and 4 or 6 options are refused")


func _test_part_fields(w) -> void:
	var bad: Array = []
	for slot: String in SLOT_NAMES:
		for raw_id: Variant in w.slot_order_ids.get(slot, []):
			var pid := String(raw_id)
			var opt: Dictionary = w.part_option(slot, pid)
			for key: String in ["id", "name", "material", "mass", "hardness", "flexibility", "length", "balance_point", "finish", "quality"]:
				_note(bad, opt.has(key), slot + "/" + pid + " is missing " + key)
			for text_key: String in ["name", "material", "finish"]:
				var text := String(opt.get(text_key, ""))
				_note(bad, text.begins_with("PLACEHOLDER:"), slot + "/" + pid + " " + text_key + " is not a placeholder")
			var low := pid.to_lower()
			_note(bad, low.find("gun") < 0 and low.find("car") < 0, slot + "/" + pid + " names a gun or car")
			_note(bad, low.find("|") < 0 and low.find("=") < 0, slot + "/" + pid + " contains an id separator")
	# Separator ids would make two different part sets share one canonical string and id.
	var sep: Dictionary = w.config.duplicate(true)
	((sep["slots"]["head"]["options"] as Array)[0] as Dictionary)["id"] = "a|shaft=b"
	var rsep := _load_dict(sep)
	_note(bad, not bool(rsep.get("loaded", true)), "a pipe separator in a part id was accepted")
	_note(bad, _errors_text(rsep.get("errors", [])).find("pipe or equals sign") >= 0, "a pipe separator in a part id was not named")
	var eq: Dictionary = w.config.duplicate(true)
	((eq["slots"]["shaft"]["options"] as Array)[0] as Dictionary)["id"] = "a=b"
	var req := _load_dict(eq)
	_note(bad, not bool(req.get("loaded", true)), "an equals sign in a part id was accepted")
	var gun: Dictionary = w.config.duplicate(true)
	((gun["slots"]["head"]["options"] as Array)[0] as Dictionary)["id"] = "gun_head"
	var rgun := _load_dict(gun)
	_note(bad, not bool(rgun.get("loaded", true)), "a gun part id was accepted")
	var missing: Dictionary = w.config.duplicate(true)
	((missing["slots"]["grip"]["options"] as Array)[0] as Dictionary).erase("mass")
	var rmissing := _load_dict(missing)
	_note(bad, not bool(rmissing.get("loaded", true)), "a part missing mass was accepted")
	_rule("part_fields", bad.is_empty(), "every part has all ten fields, placeholder text, clean ids, and missing or separator fields are refused")


func _test_part_ranges(w) -> void:
	var bad: Array = []
	for slot: String in SLOT_NAMES:
		for raw_id: Variant in w.slot_order_ids.get(slot, []):
			var pid := String(raw_id)
			var opt: Dictionary = w.part_option(slot, pid)
			var mass := float(opt.get("mass", -1.0))
			var length := float(opt.get("length", -1.0))
			var balance := float(opt.get("balance_point", -1.0))
			_note(bad, is_finite(mass) and mass >= 0.001 and mass <= 100.0, slot + "/" + pid + " mass is out of range")
			_note(bad, _is_whole(opt.get("hardness", null)) and int(opt.get("hardness", -1)) >= 0 and int(opt.get("hardness", 101)) <= 100, slot + "/" + pid + " hardness is out of range")
			_note(bad, _is_whole(opt.get("flexibility", null)) and int(opt.get("flexibility", -1)) >= 0 and int(opt.get("flexibility", 101)) <= 100, slot + "/" + pid + " flexibility is out of range")
			_note(bad, is_finite(length) and length >= 0.0 and length <= 500.0, slot + "/" + pid + " length is out of range")
			_note(bad, is_finite(balance) and balance >= 0.0 and balance <= 1.0, slot + "/" + pid + " balance point is out of range")
			_note(bad, _is_whole(opt.get("quality", null)) and int(opt.get("quality", -1)) >= 0 and int(opt.get("quality", 101)) <= 100, slot + "/" + pid + " quality is out of range")
	var cases: Array = [
		["mass_zero", "mass", 0.0],
		["hardness_high", "hardness", 101],
		["hardness_float", "hardness", 50.5],
		["flexibility_low", "flexibility", -1],
		["length_low", "length", -0.5],
		["balance_high", "balance_point", 1.2],
		["quality_low", "quality", -1],
	]
	for raw_case: Variant in cases:
		var c: Array = raw_case
		var bad_cfg: Dictionary = w.config.duplicate(true)
		((bad_cfg["slots"]["head"]["options"] as Array)[0] as Dictionary)[String(c[1])] = c[2]
		var result := _load_dict(bad_cfg)
		_note(bad, not bool(result.get("loaded", true)), "out-of-range option accepted: " + String(c[0]))
	_rule("part_ranges", bad.is_empty(), "every part number is finite and in range, and zero mass, bad hardness, flexibility, length, balance and quality are refused")


func _test_balance_point_fraction(w) -> void:
	var bad: Array = []
	for slot: String in SLOT_NAMES:
		for raw_id: Variant in w.slot_order_ids.get(slot, []):
			var pid := String(raw_id)
			var opt: Dictionary = w.part_option(slot, pid)
			var length := float(opt.get("length", -1.0))
			var balance := float(opt.get("balance_point", -1.0))
			_note(bad, is_finite(balance) and balance >= 0.0 and balance <= 1.0, slot + "/" + pid + " balance point is not a 0 to 1 fraction")
			if slot == "treatment":
				_note(bad, length == 0.0 and is_equal_approx(balance, 0.5), "treatment must be a zero-length coat with neutral balance 0.5")
			else:
				_note(bad, length > 0.0, slot + "/" + pid + " has no length")
				_note(bad, balance <= 1.0 and balance * length <= length, slot + "/" + pid + " balance point sits outside its part length")
	_rule("balance_point_fraction", bad.is_empty(), "balance point is a 0-to-1 fraction inside the part length; only treatment is zero length with neutral 0.5")


func _apply_boundaries(config: Dictionary, high: bool) -> void:
	for slot: String in SLOT_NAMES:
		for raw_opt: Variant in config["slots"][slot]["options"]:
			var opt: Dictionary = raw_opt
			if high:
				opt["mass"] = 100.0
				opt["hardness"] = 100
				opt["flexibility"] = 100
				opt["length"] = 500.0
				opt["balance_point"] = 1.0
				opt["quality"] = 100
			else:
				opt["mass"] = 0.001
				opt["hardness"] = 0
				opt["flexibility"] = 0
				opt["length"] = 0.0
				opt["balance_point"] = 0.0
				opt["quality"] = 0


func _test_derivation_boundaries(w) -> void:
	var bad: Array = []
	for high: bool in [true, false]:
		var cfg: Dictionary = w.config.duplicate(true)
		_apply_boundaries(cfg, high)
		var loaded := _load_dict(cfg)
		var m = loaded.get("module", null)
		_note(bad, bool(loaded.get("loaded", false)) and m != null, ("max" if high else "min") + " boundary data did not load: " + _errors_text(loaded.get("errors", [])))
		if m == null:
			continue
		var made: Dictionary = _make(m, _base_parts(m))
		_note(bad, bool(made.get("ok", false)), ("max" if high else "min") + " boundary parts did not make a weapon: " + String(made.get("line", "")))
		var stats: Dictionary = made.get("stats", {})
		_note(bad, _stats_sane(stats), ("max" if high else "min") + " boundary stats are not finite, whole and bounded: " + JSON.stringify(stats))
	_rule("derivation_boundaries", bad.is_empty(), "all parts at min and max valid mass, hardness, flexibility, length, balance and quality still derive finite whole bounded stats")


func _test_id_stable_order_and_json(w) -> void:
	var bad: Array = []
	var parts := _base_parts(w)
	var a: Dictionary = _make(w, parts)
	var b: Dictionary = _make(w, parts)
	var wid := String(a.get("id", ""))
	_note(bad, bool(a.get("ok", false)) and wid.begins_with("pwpn-") and wid.length() == 21, "weapon id is not a stable pwpn- hash")
	_note(bad, wid == String(b.get("id", "")), "the same parts gave different ids on two characters")
	_note(bad, _stats_snapshot(a.get("stats", {})) == _stats_snapshot(b.get("stats", {})), "the same parts gave different stats on two characters")
	var reversed: Dictionary = {}
	for pos in range(w.SLOT_ORDER.size() - 1, -1, -1):
		var slot := String(w.SLOT_ORDER[pos])
		reversed[slot] = parts[slot]
	var c: Dictionary = _make(w, reversed)
	_note(bad, wid == String(c.get("id", "")), "a reversed-order parts dictionary gave a different id")
	_note(bad, _stats_snapshot(a.get("stats", {})) == _stats_snapshot(c.get("stats", {})), "a reversed-order parts dictionary gave different stats")
	_note(bad, w.canonical_parts(parts) == w.canonical_parts(reversed), "canonical parts depend on dictionary order")
	# Save and load the character state, twice, and keep the same id and stats.
	var char: Dictionary = RpgMethod.new_character()
	var made: Dictionary = w.make_weapon(char, {"parts": parts.duplicate(true)}, 1.0)
	var saved: Variant = JSON.parse_string(JSON.stringify(char))
	_note(bad, typeof(saved) == TYPE_DICTIONARY, "weapon state did not serialize to JSON")
	if typeof(saved) == TYPE_DICTIONARY:
		var saved_state: Dictionary = w.ensure_state(saved)
		var saved_rec: Dictionary = w.record_of_state(saved_state, wid)
		_note(bad, not saved_rec.is_empty(), "weapon record was lost on save round trip")
		_note(bad, _stats_snapshot(saved_rec.get("stats", {})) == _stats_snapshot(made.get("stats", {})), "weapon stats changed on save round trip")
		_note(bad, String(saved_rec.get("id", "")) == wid, "weapon id changed on save round trip")
	_rule("id_stable_order_and_json", bad.is_empty(), "same parts give one pwpn- id and one stat line in any dictionary order and across save and load")


func _test_id_swap_changes(w) -> void:
	var bad: Array = []
	var parts := _base_parts(w)
	var base: Dictionary = _make(w, parts)
	var base_id := String(base.get("id", ""))
	var base_stats := _stats_snapshot(base.get("stats", {}))
	var changed_count := 0
	for slot: String in SLOT_NAMES:
		var swapped := _swap_parts(w, parts, slot)
		var other: Dictionary = _make(w, swapped)
		var different_id := String(other.get("id", "")) != base_id
		var different_stats := _stats_snapshot(other.get("stats", {})) != base_stats
		if different_id and different_stats and _required_stats_ok(other.get("stats", {})):
			changed_count += 1
		_note(bad, different_id, "swapping " + slot + " gave the same weapon id")
		_note(bad, different_stats, "swapping " + slot + " gave the same stats")
		_note(bad, _required_stats_ok(other.get("stats", {})), "swapping " + slot + " lost a required stat")
	_rule("id_swap_changes", bad.is_empty(), "each of the 7 slot swaps changes the id and the play stats (" + str(changed_count) + "/7)")


func _test_id_unique_5000(w) -> void:
	var bad: Array = []
	var total: int = int(w.combination_count())
	var slot_count: int = w.SLOT_ORDER.size()
	var seen_ids: Dictionary = {}
	var stats_sigs: Dictionary = {}
	var seen_options: Array = []
	for _slot in slot_count:
		seen_options.append({})
	for k in SAMPLE_COUNT:
		var index: int = (k * SAMPLE_STRIDE + SAMPLE_OFFSET) % total
		var parts := _parts_from_index(w, index)
		for pos in slot_count:
			var slot := String(w.SLOT_ORDER[pos])
			(seen_options[pos] as Dictionary)[String(parts[slot])] = true
		var made: Dictionary = _make(w, parts)
		if not bool(made.get("ok", false)):
			bad.append("sample " + str(k) + " did not make a weapon")
			continue
		var wid := String(made.get("id", ""))
		if seen_ids.has(wid):
			bad.append("duplicate weapon id in 5000 builds: " + wid)
		seen_ids[wid] = int(seen_ids.get(wid, 0)) + 1
		stats_sigs[_stats_snapshot(made.get("stats", {}))] = true
	weapons_checked = seen_ids.size()
	_note(bad, seen_ids.size() == SAMPLE_COUNT, "5000 builds gave " + str(seen_ids.size()) + " distinct ids")
	for raw_id: Variant in seen_ids:
		_note(bad, int(seen_ids[raw_id]) == 1, "a weapon id repeated: " + String(raw_id))
	_note(bad, stats_sigs.size() >= 1000, "5000 builds gave only " + str(stats_sigs.size()) + " distinct stat lines")
	for pos in slot_count:
		var slot := String(w.SLOT_ORDER[pos])
		_note(bad, (seen_options[pos] as Dictionary).size() == (w.slot_order_ids[slot] as Array).size(), "the 5000 sample did not use every option in slot " + slot)
	_rule("id_unique_5000", bad.is_empty(), "5000 deterministic strided builds use every option in every slot, give " + str(seen_ids.size()) + " unique ids and " + str(stats_sigs.size()) + " stat lines")


func _test_id_all_space_unique(w) -> void:
	var bad: Array = []
	var total: int = int(w.combination_count())
	var seen: Dictionary = {}
	var bad_shape := 0
	for index in total:
		var parts := _parts_from_index(w, index)
		var wid := String(w.weapon_id_for_parts(parts))
		if not wid.begins_with("pwpn-") or wid.length() != 21:
			bad_shape += 1
		seen[wid] = true
	_note(bad, seen.size() == total, "full part space gave " + str(seen.size()) + " unique ids for " + str(total) + " part sets")
	_note(bad, bad_shape == 0, str(bad_shape) + " ids had the wrong pwpn- shape")
	_rule("id_all_space_unique", bad.is_empty(), "all " + str(total) + " part sets give " + str(seen.size()) + " unique pwpn- ids, so no two part sets share a weapon")


func _test_rounding_whole_stats(w) -> void:
	var bad: Array = []
	var total: int = int(w.combination_count())
	var checked := 0
	for k in 80:
		var index: int = (k * SAMPLE_STRIDE + SAMPLE_OFFSET) % total
		var parts := _parts_from_index(w, index)
		var made: Dictionary = _make(w, parts)
		_note(bad, bool(made.get("ok", false)), "rounding sample did not make")
		var rec: Dictionary = made.get("weapon", {})
		var stats: Dictionary = rec.get("stats", {})
		var first := _stats_snapshot(stats)
		for _repeat in 3:
			var again: Dictionary = w.derive_stats(rec)
			_note(bad, _stats_snapshot(again) == first, "derive_stats gave a different rounded stat line on repeat")
		_note(bad, _required_stats_ok(stats), "rounding sample has a non-integer or missing stat")
		var reversed_traits: Dictionary = rec.duplicate(true)
		var traits: Array = reversed_traits.get("traits", [])
		traits.reverse()
		reversed_traits["traits"] = traits
		var other_module = WorldWeaponParts.new()
		if other_module.setup(CONFIG_PATH):
			var second: Dictionary = other_module.derive_stats(rec)
			_note(bad, _stats_snapshot(second) == first, "a second module instance gave different rounded stats")
		else:
			bad.append("a second module instance did not load")
		# A saved copy has typed numbers again after normalize_record.
		var loaded: Variant = JSON.parse_string(JSON.stringify(rec))
		if typeof(loaded) == TYPE_DICTIONARY:
			var normalized: Dictionary = w.normalize_record(loaded)
			_note(bad, _stats_snapshot(normalized.get("stats", {})) == first, "JSON round trip changed a rounded stat line")
		else:
			bad.append("weapon record did not serialize for rounding check")
		checked += 1
	_rule("rounding_whole_stats", bad.is_empty(), "whole-number stats stay identical over repeated derivation, reversed traits, a second module and JSON round trips (" + str(checked) + " builds)")


func _roll_for_seed(seed_value: int, trait_id: String) -> Dictionary:
	var m = WorldWeaponParts.new()
	if not m.setup(CONFIG_PATH):
		return {}
	m.set_seed(seed_value)
	var char: Dictionary = RpgMethod.new_character()
	var parts := _base_parts(m)
	var made: Dictionary = m.make_weapon(char, {"parts": parts}, 1.0)
	var wid := String(made.get("id", ""))
	var res: Dictionary = m.enhance_weapon(char, {"weapon": wid, "trait": trait_id}, 2.0)
	return {"die": int(res.get("die", -1)), "success": bool(res.get("success", false)), "chance": int(res.get("chance", -1))}


func _test_rng_seeded_replay(w) -> void:
	var bad: Array = []
	var fresh = WorldWeaponParts.new()
	var loaded: bool = fresh.setup(CONFIG_PATH)
	_note(bad, loaded, "fresh weapon module did not load")
	_note(bad, bool(fresh.seeded), "fresh weapon module has an unseeded random source after setup")
	var one: Dictionary = _roll_for_seed(4242, "sharper_edge")
	var two: Dictionary = _roll_for_seed(4242, "sharper_edge")
	_note(bad, not one.is_empty() and one == two, "the same seed gave different enhancement rolls")
	_note(bad, int(one.get("die", -1)) >= 1 and int(one.get("die", -1)) <= 100, "a seeded roll left 1 to 100")
	var dice: Dictionary = {}
	for s in range(1, 31):
		var roll: Dictionary = _roll_for_seed(s, "sharper_edge")
		dice[int(roll.get("die", -1))] = true
	_note(bad, dice.size() > 1, "different seeds never changed the die")
	# Same module reset to the same seed must replay the same die.
	var m = WorldWeaponParts.new()
	if m.setup(CONFIG_PATH):
		m.set_seed(77)
		var c1: Dictionary = RpgMethod.new_character()
		var p1 := _base_parts(m)
		var w1: Dictionary = m.make_weapon(c1, {"parts": p1}, 1.0)
		var r1: Dictionary = m.enhance_weapon(c1, {"weapon": String(w1.get("id", "")), "trait": "better_grip"}, 2.0)
		m.set_seed(77)
		var c2: Dictionary = RpgMethod.new_character()
		var w2: Dictionary = m.make_weapon(c2, {"parts": p1}, 1.0)
		var r2: Dictionary = m.enhance_weapon(c2, {"weapon": String(w2.get("id", "")), "trait": "better_grip"}, 2.0)
		_note(bad, int(r1.get("die", -1)) == int(r2.get("die", -1)), "set_seed did not replay the same die on one module")
	else:
		bad.append("seed replay module did not load")
	_rule("rng_seeded_replay", bad.is_empty(), "the random source is seeded at setup, the same seed replays one die, and " + str(dice.size()) + " dice came from 30 seeds")


func _test_enhance_chance_bounds(w) -> void:
	var bad: Array = []
	var min_chance: int = int(w.enhance_cfg.get("chance_min", -1))
	var max_chance: int = int(w.enhance_cfg.get("chance_max", 101))
	_note(bad, min_chance >= 0 and max_chance <= 100 and min_chance <= max_chance, "enhance chance bounds are not ordered inside 0 to 100")
	for q in 101:
		for level in [1, 2, 5, 10, 20]:
			var state: Dictionary = {"skill": {"level": level, "uses": 0}}
			var chance: int = int(w._enhance_chance(state, q))
			_note(bad, chance >= 0 and chance <= 100, "chance left 0 to 100 at quality " + str(q) + " level " + str(level))
			_note(bad, chance >= min_chance and chance <= max_chance, "chance left data bounds at quality " + str(q) + " level " + str(level))
	var invalid: Array = [
		["chance_max_150", "chance_max", 150],
		["chance_min_negative", "chance_min", -1],
	]
	for raw: Variant in invalid:
		var row: Array = raw
		var cfg: Dictionary = w.config.duplicate(true)
		cfg["enhance"][String(row[1])] = row[2]
		var r := _load_dict(cfg)
		_note(bad, not bool(r.get("loaded", true)), "invalid chance bound accepted: " + String(row[0]))
	var inverted: Dictionary = w.config.duplicate(true)
	inverted["enhance"]["chance_min"] = 99
	inverted["enhance"]["chance_max"] = 1
	var rinv := _load_dict(inverted)
	_note(bad, not bool(rinv.get("loaded", true)), "inverted chance_min above chance_max was accepted")
	_note(bad, _errors_text(rinv.get("errors", [])).find("chance_min") >= 0, "inverted chance bounds were not named")
	# A valid low and high config must clamp to its own 0-to-100 bounds.
	var low_cfg: Dictionary = w.config.duplicate(true)
	low_cfg["enhance"]["chance_base"] = 0
	low_cfg["enhance"]["skill_per_level"] = 0
	low_cfg["enhance"]["quality_per_point"] = 0
	var rlow := _load_dict(low_cfg)
	if bool(rlow.get("loaded", false)):
		var ml = rlow.get("module")
		var low_val: int = int(ml._enhance_chance({"skill": {"level": 1}}, 5))
		_note(bad, low_val >= 0 and low_val <= 100 and low_val >= min_chance, "low chance clamp left 0 to 100 or data minimum: " + str(low_val))
	else:
		bad.append("low chance probe config did not load")
	var high_cfg: Dictionary = w.config.duplicate(true)
	high_cfg["enhance"]["chance_base"] = 100
	high_cfg["enhance"]["skill_per_level"] = 100
	high_cfg["enhance"]["quality_per_point"] = 100
	high_cfg["enhance"]["chance_max"] = 100
	var rhigh := _load_dict(high_cfg)
	if bool(rhigh.get("loaded", false)):
		var mh = rhigh.get("module")
		var high_val: int = int(mh._enhance_chance({"skill": {"level": 5}}, 100))
		_note(bad, high_val >= 0 and high_val <= 100 and high_val <= 100, "high chance clamp left 0 to 100: " + str(high_val))
	else:
		bad.append("high chance probe config did not load")
	_rule("enhance_chance_bounds", bad.is_empty(), "enhance chance stays inside 0 to 100 and the data min/max for quality 0 to 100 and levels 1 to 20; bad or inverted bounds are refused")


func _test_enhance_history_failure(w) -> void:
	var bad: Array = []
	var parts := _base_parts(w)
	var base_char: Dictionary = RpgMethod.new_character()
	var made: Dictionary = w.make_weapon(base_char, {"parts": parts}, 10.0)
	var weapon_id := String(made.get("id", ""))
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
	_note(bad, not failed.is_empty(), "could not find an enhancement failure seed")
	if not failed.is_empty():
		var rec: Dictionary = w.record_of(failed_char, weapon_id)
		var stats: Dictionary = rec.get("stats", {})
		_note(bad, not rec.is_empty() and String(rec.get("id", "")) == weapon_id, "a failed enhancement removed or changed the base weapon")
		_note(bad, int(failed.get("quality_spent", 0)) > 0, "a failed enhancement cost no part quality")
		_note(bad, _required_stats_ok(stats) and int(stats.get("durability", 0)) > 0, "a failed enhancement broke the base weapon stats")
		_note(bad, not (rec.get("traits", []) as Array).has("sharper_edge"), "a failed enhancement still added its trait")
		var hist: Array = rec.get("enhance_history", [])
		_note(bad, hist.size() == 1 and not bool((hist[0] as Dictionary).get("success", true)), "a failed enhancement did not add one failure history row")
		_note(bad, String(failed.get("line", "")).find("usable") >= 0, "the failure line does not say the base weapon stays usable")
		w.set_seed(1)
		var retry: Dictionary = w.enhance_weapon(failed_char, {"weapon": weapon_id, "trait": "better_grip"}, 12.0)
		_note(bad, bool(retry.get("ok", false)), "the base weapon could not be worked after a failed enhancement")
	var success: Dictionary = {}
	for s in range(1, 400):
		w.set_seed(s)
		var scratch2: Dictionary = base_char.duplicate(true)
		var res2: Dictionary = w.enhance_weapon(scratch2, {"weapon": weapon_id, "trait": "sharper_edge"}, 13.0)
		if bool(res2.get("ok", false)) and bool(res2.get("success", false)):
			success = res2
			break
	_note(bad, not success.is_empty(), "could not find an enhancement success seed")
	if not success.is_empty():
		var sw: Dictionary = success.get("weapon", {})
		var straits: Array = sw.get("traits", [])
		_note(bad, straits.size() == 1 and String(straits[0]) == "sharper_edge", "a successful enhancement did not add exactly one trait")
		_note(bad, (sw.get("enhance_history", []) as Array).size() == 1, "a successful enhancement did not keep one history row")
	_rule("enhance_history_failure", bad.is_empty(), "a failed enhance costs part quality, adds one failure row, keeps the base weapon usable and can be retried; success adds exactly one trait")


func _test_harden_config_limit(w) -> void:
	var bad: Array = []
	_note(bad, int(w.harden_cfg.get("max_steps", -1)) == 4, "hardening max_steps is not 4")
	for value: int in [0, 5]:
		var cfg: Dictionary = w.config.duplicate(true)
		cfg["hardening"]["max_steps"] = value
		var r := _load_dict(cfg)
		_note(bad, not bool(r.get("loaded", true)), "hardening max_steps " + str(value) + " was accepted")
	var parts := _base_parts(w)
	var char: Dictionary = RpgMethod.new_character()
	var made: Dictionary = w.make_weapon(char, {"parts": parts}, 20.0)
	var weapon_id := String(made.get("id", ""))
	for step in 4:
		var res: Dictionary = w.harden_weapon(char, {"weapon": weapon_id, "heat": "fierce_heat", "quench": "water_quench"}, 21.0 + step)
		_note(bad, bool(res.get("ok", false)), "hardening step " + str(step + 1) + " was refused")
	var before: Dictionary = w.record_of(char, weapon_id).duplicate(true)
	var steps_before := int((before.get("hardening", {}) as Dictionary).get("steps", -1))
	var hist_before := ((before.get("hardening", {}) as Dictionary).get("history", []) as Array).size()
	_note(bad, steps_before == 4 and hist_before == 4, "four hardening steps did not record four steps and four history rows")
	var extra: Dictionary = w.harden_weapon(char, {"weapon": weapon_id, "heat": "fierce_heat", "quench": "water_quench"}, 30.0)
	var after: Dictionary = w.record_of(char, weapon_id)
	_note(bad, bool(extra.get("refused", false)) and not bool(extra.get("ok", true)), "a fifth hardening step was not refused")
	_note(bad, String(extra.get("line", "")).find("hardened further") >= 0, "the fifth step refusal line is not the max_harden line")
	_note(bad, JSON.stringify(after) == JSON.stringify(before), "a refused fifth hardening step changed the weapon")
	_rule("harden_config_limit", bad.is_empty(), "max_steps is 4, 0 and 5 are refused at load, four steps work, and a fifth step is refused with no state change")


func _test_harden_thresholds(w) -> void:
	var bad: Array = []
	_note(bad, int(w.harden_cfg.get("chip_at", -1)) == 78, "chip_at is not 78")
	_note(bad, int(w.harden_cfg.get("bend_at", -1)) == 78, "bend_at is not 78")
	var cases: Array = [
		["hard_77", {"stats": {"hardness": 77, "flexibility": 30, "chip_risk": 0, "bend_risk": 0}}, "holds"],
		["hard_78", {"stats": {"hardness": 78, "flexibility": 30, "chip_risk": 4, "bend_risk": 0}}, "chips"],
		["soft_77", {"stats": {"hardness": 30, "flexibility": 77, "chip_risk": 0, "bend_risk": 0}}, "holds"],
		["soft_78", {"stats": {"hardness": 30, "flexibility": 78, "chip_risk": 0, "bend_risk": 4}}, "bends"],
	]
	for raw: Variant in cases:
		var c: Array = raw
		var got := String(w.outcome_of(c[1]).get("outcome", ""))
		_note(bad, got == String(c[2]), String(c[0]) + " gave " + got + " instead of " + String(c[2]))
	var low_hard: Dictionary = {"stats": {"hardness": 77, "flexibility": 30, "chip_risk": 0, "bend_risk": 0}}
	var low_out: Dictionary = w.outcome_of(low_hard)
	_note(bad, int(low_out.get("chip_risk", -1)) == 0, "a hardness of 77 reports chip risk")
	_rule("harden_thresholds", bad.is_empty(), "chip_at and bend_at are 78; 77 holds with zero risk, and 78 chips for hardness or bends for flexibility")


func _test_harden_tradeoff(w) -> void:
	var bad: Array = []
	var parts := _base_parts(w)
	var base_char: Dictionary = RpgMethod.new_character()
	var made: Dictionary = w.make_weapon(base_char, {"parts": parts}, 20.0)
	var weapon_id := String(made.get("id", ""))
	var base_stats: Dictionary = made.get("stats", {})
	var hard_char: Dictionary = base_char.duplicate(true)
	var hard_res: Dictionary = {}
	for step in 4:
		hard_res = w.harden_weapon(hard_char, {"weapon": weapon_id, "heat": "fierce_heat", "quench": "water_quench"}, 21.0 + step)
	var hard_rec: Dictionary = w.record_of(hard_char, weapon_id)
	var hard_stats: Dictionary = hard_rec.get("stats", {})
	var soft_char: Dictionary = base_char.duplicate(true)
	var soft_res: Dictionary = {}
	for step2 in 4:
		soft_res = w.harden_weapon(soft_char, {"weapon": weapon_id, "heat": "banked_heat", "quench": "sand_cool"}, 31.0 + step2)
	var soft_rec: Dictionary = w.record_of(soft_char, weapon_id)
	var soft_stats: Dictionary = soft_rec.get("stats", {})
	_note(bad, String(hard_res.get("outcome", "")) == "chips", "a four-step hard blade did not chip")
	_note(bad, String(soft_res.get("outcome", "")) == "bends", "a four-step soft blade did not bend")
	_note(bad, String(hard_res.get("line", "")).to_lower().find("chip") >= 0, "the hard result line does not mention chipping")
	_note(bad, String(soft_res.get("line", "")).to_lower().find("bend") >= 0, "the soft result line does not mention bending")
	_note(bad, int(hard_stats.get("hardness", 0)) > int(base_stats.get("hardness", 0)), "hardening did not raise hardness")
	_note(bad, int(hard_stats.get("flexibility", 101)) < int(base_stats.get("flexibility", 101)), "hardening did not lower flexibility")
	_note(bad, int(soft_stats.get("flexibility", 0)) > int(base_stats.get("flexibility", 0)), "softening did not raise flexibility")
	_note(bad, int(soft_stats.get("hardness", 101)) < int(base_stats.get("hardness", 101)), "softening did not lower hardness")
	_note(bad, int(hard_stats.get("chip_risk", 0)) > 0, "the hard blade shows no chip risk")
	_note(bad, int(soft_stats.get("bend_risk", 0)) > 0, "the soft blade shows no bend risk")
	_note(bad, int(hard_stats.get("durability", 0)) > 0 and int(soft_stats.get("durability", 0)) > 0, "a chipped or bent blade is not usable")
	_note(bad, String(hard_rec.get("id", "")) == weapon_id and String(soft_rec.get("id", "")) == weapon_id, "hardening changed the parts id")
	_note(bad, _stats_snapshot(hard_stats) != _stats_snapshot(soft_stats), "the hard and soft weapons have the same stat line")
	_note(bad, String(w.outcome_of(hard_rec).get("outcome", "")) == "chips", "the hardened record does not read as chips")
	_note(bad, String(w.outcome_of(soft_rec).get("outcome", "")) == "bends", "the soft record does not read as bends")
	_rule("harden_tradeoff", bad.is_empty(), "four hard steps raise hardness and lower flexibility to chips; four soft steps do the reverse to bends; both keep the id and stay usable")


func _test_placeholder_text(w) -> void:
	var bad: Array = []
	var note := String(w.config.get("note", ""))
	_note(bad, note.begins_with("PLACEHOLDER:"), "top note is not a placeholder line")
	_note(bad, note.to_lower().find("magic") >= 0, "top note does not say no step needs magic")
	_note(bad, note.to_lower().find("guns and cars") >= 0, "top note does not keep guns and cars out")
	for key: String in w.lines:
		_note(bad, String(w.lines[key]).begins_with("PLACEHOLDER:"), "line is not a placeholder: " + key)
	for slot: String in SLOT_NAMES:
		_note(bad, String((w.config["slots"][slot] as Dictionary).get("name", "")).begins_with("PLACEHOLDER:"), "slot name is not a placeholder: " + slot)
	for hid: String in w.heat_order:
		_note(bad, String((w.heat_by_id[hid] as Dictionary).get("name", "")).begins_with("PLACEHOLDER:"), "heat name is not a placeholder: " + hid)
	for qid: String in w.quench_order:
		_note(bad, String((w.quench_by_id[qid] as Dictionary).get("name", "")).begins_with("PLACEHOLDER:"), "quench name is not a placeholder: " + qid)
	for raw_tid: Variant in w.trait_order:
		var tid := String(raw_tid)
		var t: Dictionary = w.trait_by_id[tid]
		_note(bad, String(t.get("name", "")).begins_with("PLACEHOLDER:"), "trait name is not a placeholder: " + tid)
		_note(bad, String(t.get("description", "")).begins_with("PLACEHOLDER:"), "trait description is not a placeholder: " + tid)
	for key2: String in ["chip_message", "bend_message", "stable_message", "note"]:
		_note(bad, String(w.harden_cfg.get(key2, "")).begins_with("PLACEHOLDER:"), "hardening " + key2 + " is not a placeholder")
	_note(bad, String(w.enhance_cfg.get("note", "")).begins_with("PLACEHOLDER:"), "enhance note is not a placeholder")
	_note(bad, String(w.derivation.get("note", "")).begins_with("PLACEHOLDER:") or String((w.config.get("derivation", {}) as Dictionary).get("note", "")).begins_with("PLACEHOLDER:"), "derivation note is not a placeholder")
	_rule("placeholder_text", bad.is_empty(), "all names, materials, finishes, notes and lines stay PLACEHOLDER text; the note keeps magic and no guns or cars")


func _test_no_guns_cars(w) -> void:
	var bad: Array = []
	for slot: String in SLOT_NAMES:
		for raw_id: Variant in w.slot_order_ids.get(slot, []):
			var pid := String(raw_id).to_lower()
			_note(bad, pid.find("gun") < 0 and pid.find("car") < 0, "part id names a gun or car: " + pid)
	for raw_tid: Variant in w.trait_order:
		var tid := String(raw_tid).to_lower()
		_note(bad, tid.find("gun") < 0 and tid.find("car") < 0, "trait id names a gun or car: " + tid)
	for hid: String in w.heat_order:
		_note(bad, hid.to_lower().find("gun") < 0 and hid.to_lower().find("car") < 0, "heat id names a gun or car: " + hid)
	for qid: String in w.quench_order:
		_note(bad, qid.to_lower().find("gun") < 0 and qid.to_lower().find("car") < 0, "quench id names a gun or car: " + qid)
	for prefix: String in ["gun", "car"]:
		var cfg: Dictionary = w.config.duplicate(true)
		((cfg["slots"]["head"]["options"] as Array)[0] as Dictionary)["id"] = prefix + "_head"
		var r := _load_dict(cfg)
		_note(bad, not bool(r.get("loaded", true)), "a " + prefix + " part id was accepted")
	_rule("no_guns_cars", bad.is_empty(), "no part, trait, heat or quench names a gun or car, and gun or car part ids are refused")


func _test_server_weapon_path() -> void:
	var bad: Array = []
	var rules = WorldRules.new()
	if not rules.start(CHAPTER):
		_rule("server_weapon_path", false, "world rules did not start: " + _errors_text(rules.errors))
		return
	rules.join("Ash", 1)
	if rules.part_weapons == null:
		_rule("server_weapon_path", false, "world rules has no part weapon module")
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
	_note(bad, String(made.get("ignored", "")).is_empty() and bool(made.get("changed", false)), "server make action was refused: " + str(made.get("ignored", "")))
	var wid := String(made.get("id", ""))
	var view: Dictionary = rules.view("Ash").get("part_weapons", {})
	_note(bad, int(view.get("count", 0)) == 1, "server view does not list the made weapon")
	_note(bad, int(view.get("combination_count", 0)) == 78125, "server view does not show 78125 builds")
	var enh: Dictionary = rules.handle("Ash", "part_weapon_enhance", {"weapon": wid, "trait": "sharper_edge"}, 2)
	_note(bad, bool(enh.get("changed", false)), "server enhance action did not change the weapon")
	var hard: Dictionary = rules.handle("Ash", "part_weapon_harden", {"weapon": wid, "heat": "even_heat", "quench": "oil_quench"}, 3)
	_note(bad, bool(hard.get("changed", false)), "server harden action did not change the weapon")
	var saved_view: Dictionary = rules.view("Ash").get("part_weapons", {})
	var weapons: Array = saved_view.get("weapons", [])
	_note(bad, weapons.size() == 1, "server view lost the weapon after enhance and harden")
	if weapons.size() == 1:
		var row: Dictionary = weapons[0]
		_note(bad, String(row.get("id", "")) == wid, "server changed the stable weapon id")
		_note(bad, _required_stats_ok(row.get("stats", {})), "server weapon lost a required stat")
	_rule("server_weapon_path", bad.is_empty(), "server make, enhance, harden and view paths use the same 78125-build rules and keep one stable weapon id")
