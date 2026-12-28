extends SceneTree
# gdlint: disable=max-file-lines, max-returns
## Headless check for every new numeric tuning value in the taming_approaches
## block of game/world/pets.json. Each value is set only in an in-memory test
## copy to two probe levels, then a real server taming call runs and the outcome
## must move. A value that changes nothing fails and names the value.
##
##   godot --headless --path game --script res://tests/pet_taming_values_check.gd
##
## Prints one PET TAMING VALUES COVER line per value and finishes with
## "PET TAMING VALUES OK (<values> values covered, <cases> cases, self-break failed then restored)".

const WorldRules := preload("res://server/world_rules.gd")
const RpgMethod := preload("res://rpg/method.gd")
const CHAPTER := "res://chapters/chapter_01.json"

const APPROACH_SPECIES := {
	"slow_approach": "normal",
	"bait_wait": "monster",
	"track_follow": "cryptid",
	"familiar_lure": "fabled",
}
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
var value_count := 0
var _rules = null
var _failure_seed_value := -1
var _failure_seed_ready := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	_rules = _new_world()
	if _rules == null:
		_case("world setup", false, "world setup failed")
		_finish()
		return
	var values := _collect_values(_rules.pets.taming_cfg)
	for key: String in values:
		var res := _probe_value(key)
		print(
			"PET TAMING VALUES COVER %s : %s -> %s : %s"
			% [
				key,
				String(res.get("low_text", "")),
				String(res.get("high_text", "")),
				"PASS" if bool(res.get("ok", false)) else "FAIL",
			]
		)
		if _case("value " + key + " changes outcome", bool(res.get("ok", false)), String(res.get("detail", ""))):
			value_count += 1
	_self_break()
	_finish()


func _finish() -> void:
	if failures.is_empty():
		print(
			"PET TAMING VALUES OK (%d values covered, %d cases, self-break failed then restored)"
			% [value_count, case_count]
		)
		quit(0)
		return
	for failure: String in failures:
		printerr("PET TAMING VALUES FAIL: " + failure)
	quit(1)


func _case(name: String, ok: bool, detail := "") -> bool:
	case_count += 1
	if ok:
		print("PET TAMING VALUES CASE " + name + ": PASS")
		return true
	print("PET TAMING VALUES CASE " + name + ": FAIL")
	failures.append(name + ": " + detail)
	printerr("PET TAMING VALUES FAIL: " + name + ": " + detail)
	return false


func _new_world():
	var rules = WorldRules.new()
	if not rules.start(CHAPTER):
		failures.append("world did not start: " + str(rules.errors))
		return null
	return rules


func _collect_values(cfg: Dictionary) -> Array:
	var keys: Array = []
	var tuning: Dictionary = cfg.get("tuning", {}) if typeof(cfg.get("tuning", {})) == TYPE_DICTIONARY else {}
	for raw: Variant in tuning:
		var value: Variant = tuning[raw]
		if typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT:
			keys.append("tuning." + String(raw))
	for raw: Variant in cfg.get("approaches", []):
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var row: Dictionary = raw
		var aid := String(row.get("id", ""))
		for raw_key: Variant in row:
			var key := String(raw_key)
			var value: Variant = row[raw_key]
			if typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT:
				keys.append("approach." + aid + "." + key)
	for raw: Variant in cfg.get("tiers", []):
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var row: Dictionary = raw
		var tid := String(row.get("id", ""))
		for raw_key: Variant in row:
			var key := String(raw_key)
			var value: Variant = row[raw_key]
			if typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT:
				keys.append("tier." + tid + "." + key)
	keys.sort()
	return keys


func _apply_override(path: Array, value: float) -> void:
	var node: Variant = _rules.pets.taming_cfg
	for index in range(path.size() - 1):
		var key := String(path[index])
		if typeof(node) == TYPE_ARRAY:
			var found: Dictionary = {}
			for raw: Variant in (node as Array):
				if typeof(raw) == TYPE_DICTIONARY and String((raw as Dictionary).get("id", "")) == key:
					found = raw
					break
			node = found
		elif typeof(node) == TYPE_DICTIONARY:
			node = (node as Dictionary).get(key, {})
		else:
			node = {}
	if typeof(node) == TYPE_DICTIONARY:
		(node as Dictionary)[String(path[path.size() - 1])] = value


func _restore(backup: Dictionary) -> void:
	_rules.pets.taming_cfg = backup
	_rules.pets._index_taming_cfg()


func _fresh_with_skills(taming_high: bool, awareness_high: bool) -> Dictionary:
	var character: Dictionary = RpgMethod.new_character()
	var state: Dictionary = _rules.pets.ensure_state(character)
	state["skill"] = {"uses": 1000 if taming_high else 0}
	var raw_skills: Variant = character.get("skills", {})
	if typeof(raw_skills) != TYPE_DICTIONARY:
		character["skills"] = {}
	(character["skills"] as Dictionary)["guarding"] = {"uses": 1000 if awareness_high else 0}
	return character


func _tame(character: Dictionary, species_id: String, approach_id: String, familiar_id := "") -> Dictionary:
	_rules.pets.set_seed(3)
	return _rules.pets.tame(
		character,
		_rules.pets.house_map,
		_rules.pets.house_tile,
		species_id,
		approach_id,
		100.0,
		"Ash",
		"role",
		{},
		familiar_id
	)


func _chance_for(path: Array, value: float, approach_id: String, tier_id: String, use_familiar: bool) -> int:
	var backup: Dictionary = _rules.pets.taming_cfg.duplicate(true)
	_apply_override(path, value)
	var character := _fresh_with_skills(false, false)
	var familiar_id := ""
	if use_familiar:
		var state: Dictionary = _rules.pets.ensure_state(character)
		var pet: Dictionary = _rules.pets._new_pet(state, "hearth_hound", "Ash", "role", 1.0, 20, 80)
		familiar_id = String(pet.get("id", ""))
	var ans := _tame(character, String(SPECIES[tier_id]), approach_id, familiar_id)
	_restore(backup)
	return int(ans.get("chance", -999))


func _failure_seed() -> int:
	if _failure_seed_ready:
		return _failure_seed_value
	for seed in range(1, 400):
		var probe := _fresh_with_skills(false, false)
		_rules.pets.set_seed(seed)
		var ans: Dictionary = _rules.pets.tame(probe, _rules.pets.house_map, _rules.pets.house_tile, "hearth_hound", "slow_approach", 100.0, "Ash", "role")
		if not bool(ans.get("ok", true)):
			_failure_seed_value = seed
			_failure_seed_ready = true
			return _failure_seed_value
	_failure_seed_value = 3
	_failure_seed_ready = true
	return _failure_seed_value


func _failed_tame(approach_id: String, tier_id: String) -> Dictionary:
	_rules.pets.set_seed(_failure_seed())
	return _rules.pets.tame(
		_fresh_with_skills(false, false),
		_rules.pets.house_map,
		_rules.pets.house_tile,
		String(SPECIES[tier_id]),
		approach_id,
		100.0,
		"Ash",
		"role"
	)


func _trust_loss_for(path: Array, value: float, approach_id: String, tier_id: String) -> int:
	var backup: Dictionary = _rules.pets.taming_cfg.duplicate(true)
	_apply_override(path, value)
	var ans := _failed_tame(approach_id, tier_id)
	_restore(backup)
	return int(ans.get("trust_lost", -999))


func _wait_for(path: Array, value: float, approach_id: String, tier_id: String) -> float:
	var backup: Dictionary = _rules.pets.taming_cfg.duplicate(true)
	_apply_override(path, value)
	var ans := _failed_tame(approach_id, tier_id)
	_restore(backup)
	return float(ans.get("ready_in", -1.0))


func _gate_refused(path: Array, value: float, tier_id: String, taming_high: bool, awareness_high: bool) -> bool:
	var backup: Dictionary = _rules.pets.taming_cfg.duplicate(true)
	_apply_override(path, value)
	var rule: Dictionary = _rules.pets.tier_rules_by_id.get(tier_id, {})
	var allowed: Array = rule.get("allowed", [])
	var approach_id := String(allowed[0]) if not allowed.is_empty() else "slow_approach"
	var ans := _tame(_fresh_with_skills(taming_high, awareness_high), String(SPECIES[tier_id]), approach_id)
	_restore(backup)
	return bool(ans.get("refused", false))


func _probe_value(key: String) -> Dictionary:
	var parts := key.split(".")
	var groups: Dictionary = _rules.pets.taming_cfg
	if parts.size() == 2 and String(parts[0]) == "tuning":
		return _probe_tuning(String(parts[1]))
	if parts.size() == 3 and String(parts[0]) == "approach":
		return _probe_approach(String(parts[1]), String(parts[2]))
	if parts.size() == 3 and String(parts[0]) == "tier":
		return _probe_tier(String(parts[1]), String(parts[2]))
	return {"ok": false, "detail": "unsupported value key " + key + " groups=" + str(groups.keys())}


func _probe_tuning(field: String) -> Dictionary:
	var path: Array = ["tuning", field]
	match field:
		"difficulty_chance_penalty":
			var low := _chance_for(path, 0.0, "slow_approach", "normal", false)
			var high := _chance_for(path, 10.0, "slow_approach", "normal", false)
			return {"ok": high < low, "low_text": str(low), "high_text": str(high), "detail": "chance low=%d high=%d" % [low, high]}
		"bond_chance_divisor":
			var low := _chance_for(path, 1.0, "slow_approach", "normal", true)
			var high := _chance_for(path, 100.0, "slow_approach", "normal", true)
			return {"ok": low > high, "low_text": str(low), "high_text": str(high), "detail": "chance low=%d high=%d" % [low, high]}
		"max_bond_chance_bonus":
			var low := _chance_for(path, 0.0, "slow_approach", "normal", true)
			var high := _chance_for(path, 40.0, "slow_approach", "normal", true)
			return {"ok": high > low, "low_text": str(low), "high_text": str(high), "detail": "chance low=%d high=%d" % [low, high]}
		"failure_wait_seconds":
			var low := _wait_for(path, 0.0, "slow_approach", "normal")
			var high := _wait_for(path, 100.0, "slow_approach", "normal")
			return {"ok": high > low, "low_text": str(low), "high_text": str(high), "detail": "ready_in low=%s high=%s" % [str(low), str(high)]}
	return {"ok": false, "detail": "no tuning driver for " + field}


func _probe_approach(approach_id: String, field: String) -> Dictionary:
	var path: Array = ["approaches", approach_id, field]
	var tier_id := String(APPROACH_SPECIES.get(approach_id, "normal"))
	match field:
		"difficulty":
			var low := _chance_for(path, 0.0, approach_id, tier_id, false)
			var high := _chance_for(path, 10.0, approach_id, tier_id, false)
			return {"ok": high < low, "low_text": str(low), "high_text": str(high), "detail": "chance low=%d high=%d" % [low, high]}
		"chance_bonus":
			var low := _chance_for(path, 0.0, approach_id, tier_id, false)
			var high := _chance_for(path, 40.0, approach_id, tier_id, false)
			return {"ok": high > low, "low_text": str(low), "high_text": str(high), "detail": "chance low=%d high=%d" % [low, high]}
		"risk_trust_loss_multiplier":
			var low := _trust_loss_for(path, 0.0, approach_id, tier_id)
			var high := _trust_loss_for(path, 10.0, approach_id, tier_id)
			return {"ok": high > low, "low_text": str(low), "high_text": str(high), "detail": "trust lost low=%d high=%d" % [low, high]}
		"bond_bonus_per_point":
			var low := _chance_for(path, 0.0, approach_id, tier_id, true)
			var high := _chance_for(path, 5.0, approach_id, tier_id, true)
			return {"ok": high > low, "low_text": str(low), "high_text": str(high), "detail": "chance low=%d high=%d" % [low, high]}
	return {"ok": false, "detail": "no approach driver for " + field}


func _probe_tier(tier_id: String, field: String) -> Dictionary:
	var path: Array = ["tiers", tier_id, field]
	var row: Dictionary = _rules.pets.tier_rules_by_id.get(tier_id, {})
	var actual := int(row.get(field, 0))
	if actual == 0:
		var low_refused := _gate_refused(path, 0.0, tier_id, false, false)
		var high_refused := _gate_refused(path, 5.0, tier_id, false, false)
		return {
			"ok": not low_refused and high_refused,
			"low_text": "refused" if low_refused else "accepted",
			"high_text": "refused" if high_refused else "accepted",
			"detail": "actual=%d low_refused=%s high_refused=%s" % [actual, str(low_refused), str(high_refused)],
		}
	var high_refused := false
	var low_refused := false
	if field == "required_taming_level":
		high_refused = _gate_refused(path, float(actual), tier_id, true, false)
		low_refused = _gate_refused(path, 0.0, tier_id, true, false)
	else:
		high_refused = _gate_refused(path, float(actual), tier_id, false, true)
		low_refused = _gate_refused(path, 0.0, tier_id, false, true)
	return {
		"ok": low_refused and not high_refused,
		"low_text": "refused" if low_refused else "accepted",
		"high_text": "refused" if high_refused else "accepted",
		"detail": "actual=%d low_refused=%s high_refused=%s" % [actual, str(low_refused), str(high_refused)],
	}


func _self_break() -> void:
	var good := _probe_approach("slow_approach", "chance_bonus")
	var backup: Dictionary = _rules.pets.taming_cfg.duplicate(true)
	for raw: Variant in _rules.pets.taming_cfg.get("approaches", []):
		if typeof(raw) == TYPE_DICTIONARY and String((raw as Dictionary).get("id", "")) == "slow_approach":
			(raw as Dictionary)["id"] = "broken_id"
			break
	_rules.pets._index_taming_cfg()
	var broken := _probe_approach("slow_approach", "chance_bonus")
	_restore(backup)
	var restored := _probe_approach("slow_approach", "chance_bonus")
	_case("self-break disconnected value probe fails", bool(good.get("ok", false)) and not bool(broken.get("ok", true)), "good=" + str(good) + " broken=" + str(broken))
	_case("self-break restored value probe passes", bool(good.get("ok", false)) and bool(restored.get("ok", false)), "restored=" + str(restored))
