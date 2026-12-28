extends RefCounted
# gdlint: disable=max-file-lines
## Server-owned weapon making, enhancing and hardening from parts.
##
## Every part slot, part property, trait, heat, quench, balance number and
## message lives in game/world/weapon_parts.json. One set of rules turns the
## parts into many weapons. The weapon id is a stable hash of the parts, so the
## same parts always give the same weapon and any part swap gives a new one.
## No step needs magic. Guns and cars have no part or recipe in this system.

const CONFIG_PATH := "res://world/weapon_parts.json"
const STATE_FIELD := "part_weapons"
const MAX_FILE_BYTES := 524288
const OPTIONS_PER_SLOT := 5
const MAX_HARDEN_STEPS := 4
const FORBIDDEN_ID_SEPARATORS := ["|", "="]
const SLOT_ORDER := [
	"head", "shaft", "guard", "grip", "pommel", "binding", "treatment",
]
const REQUIRED_TRAITS := [
	"sharper_edge", "heavier_head", "longer_reach", "better_grip", "hardened_spine",
]
const TOP_KEYS := ["note", "slot_order", "slots", "derivation", "enhance", "hardening", "lines"]
const OPTION_KEYS := [
	"id", "name", "material", "mass", "hardness", "flexibility",
	"length", "balance_point", "finish", "quality",
]
const DERIVATION_KEYS := [
	"note", "grams_per_kg", "balance_scale", "max_balance",
	"quality_baseline", "quality_per_point",
	"reach_base", "reach_head", "reach_shaft", "reach_guard", "reach_grip", "reach_pommel",
	"cut_base", "cut_hardness", "cut_mass", "cut_length", "cut_binding",
	"bash_base", "bash_mass", "bash_head_mass", "bash_pommel_mass",
	"pierce_base", "pierce_hardness", "pierce_length", "pierce_binding_flex",
	"armour_base", "armour_head_hardness", "armour_head_length",
	"armour_treatment_hardness", "armour_flex",
	"durability_base", "durability_hardness", "durability_mass",
	"durability_binding_flex", "durability_weight",
	"swing_base", "swing_length", "swing_mass", "swing_balance", "swing_grip_flex",
	"recovery_base", "recovery_mass", "recovery_balance", "recovery_length",
	"recovery_grip_flex",
	"control_base", "control_mass", "control_length", "control_balance",
	"control_grip_len", "control_grip_flex", "control_hardness",
	"chip_risk_per_point", "bend_risk_per_point", "min_stat", "min_damage",
]
const ENHANCE_KEYS := [
	"note", "chance_base", "skill_per_level", "quality_per_point", "chance_min",
	"chance_max", "success_quality_cost", "failure_quality_cost", "traits",
]
const TRAIT_KEYS := ["id", "name", "description", "target", "stat_mods"]
const HARDENING_KEYS := [
	"note", "max_steps", "quality_cost", "chip_at", "bend_at",
	"heats", "quenches", "chip_message", "bend_message", "stable_message",
]
const PROCESS_KEYS := ["id", "name", "hardness_delta", "flexibility_delta", "quality_cost"]
const LINE_KEYS := [
	"made", "same", "enhance_success", "enhance_fail", "harden", "max_harden",
	"no_weapon", "bad_parts", "bad_slot", "no_parts", "bad_trait", "has_trait",
	"bad_heat", "bad_quench", "no_quality", "server_owns", "gun_refused", "not_at_forge",
]
const STAT_MOD_KEYS := [
	"cut", "bash", "pierce", "armour_piercing", "durability", "reach", "weight",
	"balance", "swing_speed", "recovery", "control", "hardness", "flexibility",
]
const LOOSE_DERIVATION_KEYS := [
	"quality_per_point", "cut_hardness", "cut_mass", "cut_length", "cut_binding",
	"bash_mass", "bash_head_mass", "bash_pommel_mass", "pierce_hardness",
	"pierce_length", "pierce_binding_flex", "armour_head_hardness",
	"armour_head_length", "armour_treatment_hardness", "armour_flex",
	"durability_hardness", "durability_mass", "durability_binding_flex",
	"durability_weight", "swing_length", "swing_mass", "swing_balance",
	"swing_grip_flex", "recovery_mass", "recovery_balance", "recovery_length",
	"recovery_grip_flex", "control_mass", "control_length", "control_balance",
	"control_grip_len", "control_grip_flex", "control_hardness",
	"reach_head", "reach_shaft", "reach_guard", "reach_grip", "reach_pommel",
]
const FORBIDDEN_ID_PARTS := ["gun", "car"]

const RpgSkills := preload("res://rpg/skills.gd")

var config: Dictionary = {}
var errors: Array = []
var rng := RandomNumberGenerator.new()
var seeded := false
var slot_options: Dictionary = {}
var slot_order_ids: Dictionary = {}
var trait_by_id: Dictionary = {}
var trait_order: Array = []
var heat_by_id: Dictionary = {}
var heat_order: Array = []
var quench_by_id: Dictionary = {}
var quench_order: Array = []
var lines: Dictionary = {}
var derivation: Dictionary = {}
var enhance_cfg: Dictionary = {}
var harden_cfg: Dictionary = {}


func setup(path := CONFIG_PATH) -> bool:
	_reset()
	if not FileAccess.file_exists(path):
		errors.append("no weapon parts data at " + path)
		return false
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		errors.append("cannot read weapon parts data at " + path)
		return false
	if file.get_length() > MAX_FILE_BYTES:
		file.close()
		errors.append("weapon parts data at " + path + " is too large")
		return false
	var text := file.get_as_text()
	file.close()
	var json := JSON.new()
	if json.parse(text) != OK:
		errors.append("weapon parts data at " + path + " is not valid JSON")
		return false
	var parsed: Variant = json.data
	if typeof(parsed) != TYPE_DICTIONARY:
		errors.append("weapon parts data at " + path + " is not a JSON object")
		return false
	config = parsed
	_check_keys(config, TOP_KEYS, "weapon parts")
	_placeholder(config.get("note", null), "weapon parts note")
	if String(config.get("note", "")).find("magic") < 0:
		errors.append("weapon parts note must say that no step needs magic")
	_load_slot_order(config.get("slot_order", null))
	_load_slots(config.get("slots", null))
	_load_derivation(config.get("derivation", null))
	_load_enhance(config.get("enhance", null))
	_load_hardening(config.get("hardening", null))
	_load_lines(config.get("lines", null))
	if not errors.is_empty():
		return false
	if not seeded:
		rng.randomize()
		seeded = true
	return true


func _reset() -> void:
	config = {}
	errors = []
	rng = RandomNumberGenerator.new()
	seeded = false
	slot_options = {}
	slot_order_ids = {}
	trait_by_id = {}
	trait_order = []
	heat_by_id = {}
	heat_order = []
	quench_by_id = {}
	quench_order = []
	lines = {}
	derivation = {}
	enhance_cfg = {}
	harden_cfg = {}


func set_seed(value: int) -> void:
	rng.seed = value
	seeded = true


static func display_name(raw: String) -> String:
	var text := raw.strip_edges()
	if text.begins_with("PLACEHOLDER:"):
		text = text.substr("PLACEHOLDER:".length()).strip_edges()
	return text


func _check_keys(data: Dictionary, allowed: Array, label: String) -> void:
	for raw_key: Variant in data:
		if not allowed.has(String(raw_key)):
			errors.append(label + " has an unknown field: " + String(raw_key))
	for key: String in allowed:
		if not data.has(key):
			errors.append(label + " is missing field: " + key)


func _placeholder(value: Variant, label: String) -> String:
	if typeof(value) != TYPE_STRING:
		errors.append(label + " must be a PLACEHOLDER string")
		return ""
	var text := String(value)
	if text.length() > 500 or not text.begins_with("PLACEHOLDER:"):
		errors.append(label + " is not a PLACEHOLDER line")
	return text


func _whole(value: Variant) -> bool:
	if typeof(value) == TYPE_INT:
		return true
	if typeof(value) == TYPE_FLOAT:
		var f := float(value)
		return is_finite(f) and f == floorf(f)
	return false


func _number(value: Variant, label: String, low: float, high: float) -> float:
	if typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT:
		errors.append(label + " must be a number")
		return 0.0
	var n := float(value)
	if not is_finite(n) or n < low or n > high:
		errors.append(label + " is out of range")
		return 0.0
	return n


func _int_in_range(value: Variant, label: String, low: int, high: int) -> int:
	if not _whole(value):
		errors.append(label + " must be a whole number")
		return 0
	var n := int(value)
	if n < low or n > high:
		errors.append(label + " is out of range")
		return low
	return n


func _id(value: Variant, label: String) -> String:
	if typeof(value) != TYPE_STRING:
		errors.append(label + " id must be a string")
		return ""
	var text := String(value).strip_edges()
	if text.is_empty() or text.length() > 64:
		errors.append(label + " id is missing or too long")
		return ""
	var low := text.to_lower()
	for bad: String in FORBIDDEN_ID_PARTS:
		if low.find(bad) >= 0:
			errors.append(label + " id may not name a gun or a car: " + text)
	for bad_sep: String in FORBIDDEN_ID_SEPARATORS:
		if text.find(bad_sep) >= 0:
			errors.append(label + " id may not contain a pipe or equals sign: " + text)
	return text


func _load_slot_order(raw: Variant) -> void:
	if typeof(raw) != TYPE_ARRAY or (raw as Array).size() != SLOT_ORDER.size():
		errors.append("weapon parts slot_order must list the seven slots")
		return
	for index in SLOT_ORDER.size():
		if typeof((raw as Array)[index]) != TYPE_STRING or String((raw as Array)[index]) != String(SLOT_ORDER[index]):
			errors.append("weapon parts slot_order is wrong at " + String(SLOT_ORDER[index]))


func _load_slots(raw: Variant) -> void:
	if typeof(raw) != TYPE_DICTIONARY:
		errors.append("weapon parts slots must be an object")
		return
	var data: Dictionary = raw
	for key: Variant in data:
		if not SLOT_ORDER.has(String(key)):
			errors.append("weapon parts has an unknown slot: " + String(key))
	for slot: String in SLOT_ORDER:
		if not data.has(slot) or typeof(data[slot]) != TYPE_DICTIONARY:
			errors.append("weapon parts is missing slot: " + slot)
			continue
		var slot_data: Dictionary = data[slot]
		_check_keys(slot_data, ["name", "options"], "weapon parts slot " + slot)
		_placeholder(slot_data.get("name", null), "weapon parts slot name " + slot)
		var raw_opts: Variant = slot_data.get("options", null)
		if typeof(raw_opts) != TYPE_ARRAY or (raw_opts as Array).size() != OPTIONS_PER_SLOT:
			errors.append("weapon parts slot needs exactly " + str(OPTIONS_PER_SLOT) + " options: " + slot)
			continue
		var options: Dictionary = {}
		var order: Array = []
		for raw_opt: Variant in raw_opts:
			if typeof(raw_opt) != TYPE_DICTIONARY:
				errors.append("a weapon part option is not an object in " + slot)
				continue
			var opt: Dictionary = raw_opt
			_check_keys(opt, OPTION_KEYS, "weapon part in " + slot)
			var pid := _id(opt.get("id", null), "weapon part " + slot)
			if pid.is_empty():
				continue
			if options.has(pid):
				errors.append("duplicate weapon part id: " + pid)
				continue
			var clean: Dictionary = {
				"id": pid,
				"name": _placeholder(opt.get("name", null), "weapon part name " + pid),
				"material": _placeholder(opt.get("material", null), "weapon part material " + pid),
				"mass": _number(opt.get("mass", null), "weapon part mass " + pid, 0.001, 100.0),
				"hardness": _int_in_range(opt.get("hardness", null), "weapon part hardness " + pid, 0, 100),
				"flexibility": _int_in_range(opt.get("flexibility", null), "weapon part flexibility " + pid, 0, 100),
				"length": _number(opt.get("length", null), "weapon part length " + pid, 0.0, 500.0),
				"balance_point": _number(opt.get("balance_point", null), "weapon part balance point " + pid, 0.0, 1.0),
				"finish": _placeholder(opt.get("finish", null), "weapon part finish " + pid),
				"quality": _int_in_range(opt.get("quality", null), "weapon part quality " + pid, 0, 100),
			}
			options[pid] = clean
			order.append(pid)
		slot_options[slot] = options
		slot_order_ids[slot] = order


func _load_derivation(raw: Variant) -> void:
	if typeof(raw) != TYPE_DICTIONARY:
		errors.append("weapon parts derivation must be an object")
		return
	var data: Dictionary = raw
	_check_keys(data, DERIVATION_KEYS, "weapon parts derivation")
	_placeholder(data.get("note", null), "weapon parts derivation note")
	var clean: Dictionary = {}
	for key: String in DERIVATION_KEYS:
		if key == "note":
			continue
		if LOOSE_DERIVATION_KEYS.has(key):
			clean[key] = _number(data.get(key, null), "weapon parts derivation " + key, -10000.0, 100000.0)
		else:
			clean[key] = _number(data.get(key, null), "weapon parts derivation " + key, 0.0, 100000.0)
	derivation = clean


func _load_enhance(raw: Variant) -> void:
	if typeof(raw) != TYPE_DICTIONARY:
		errors.append("weapon parts enhance must be an object")
		return
	var data: Dictionary = raw
	_check_keys(data, ENHANCE_KEYS, "weapon parts enhance")
	var clean: Dictionary = {"note": _placeholder(data.get("note", null), "weapon parts enhance note")}
	for key: String in ["chance_base", "skill_per_level", "quality_per_point", "chance_min", "chance_max"]:
		clean[key] = _int_in_range(data.get(key, null), "weapon parts enhance " + key, 0, 100)
	for key: String in ["success_quality_cost", "failure_quality_cost"]:
		clean[key] = _int_in_range(data.get(key, null), "weapon parts enhance " + key, 0, 100)
	if int(clean["chance_min"]) > int(clean["chance_max"]):
		errors.append("weapon parts enhance chance_min must not exceed chance_max")
	var raw_traits: Variant = data.get("traits", null)
	if typeof(raw_traits) != TYPE_ARRAY or (raw_traits as Array).size() != REQUIRED_TRAITS.size():
		errors.append("weapon parts enhance must list exactly the five traits")
	else:
		for raw_trait: Variant in raw_traits:
			if typeof(raw_trait) != TYPE_DICTIONARY:
				errors.append("a weapon trait is not an object")
				continue
			var t: Dictionary = raw_trait
			_check_keys(t, TRAIT_KEYS, "weapon trait")
			var tid := _id(t.get("id", null), "weapon trait")
			if tid.is_empty():
				continue
			if trait_by_id.has(tid):
				errors.append("duplicate weapon trait id: " + tid)
				continue
			if not REQUIRED_TRAITS.has(tid):
				errors.append("weapon trait is not one of the five required traits: " + tid)
			var target := String(t.get("target", ""))
			if not SLOT_ORDER.has(target):
				errors.append("weapon trait target is not a part slot: " + tid)
			var raw_mods: Variant = t.get("stat_mods", null)
			var mods: Dictionary = {}
			if typeof(raw_mods) != TYPE_DICTIONARY:
				errors.append("weapon trait stat_mods must be an object: " + tid)
			else:
				for raw_key: Variant in raw_mods:
					var key := String(raw_key)
					if not STAT_MOD_KEYS.has(key):
						errors.append("weapon trait has an unknown stat mod: " + key)
						continue
					mods[key] = _int_in_range(raw_mods[raw_key], "weapon trait mod " + tid + " " + key, -1000, 1000)
			trait_by_id[tid] = {
				"id": tid,
				"name": _placeholder(t.get("name", null), "weapon trait name " + tid),
				"description": _placeholder(t.get("description", null), "weapon trait description " + tid),
				"target": target,
				"stat_mods": mods,
			}
			trait_order.append(tid)
	for tid: String in REQUIRED_TRAITS:
		if not trait_by_id.has(tid):
			errors.append("weapon parts enhance is missing trait: " + tid)
	enhance_cfg = clean


func _load_process_list(raw: Variant, label: String, out_by_id: Dictionary, out_order: Array) -> void:
	if typeof(raw) != TYPE_ARRAY or (raw as Array).is_empty() or (raw as Array).size() > 16:
		errors.append("weapon parts " + label + " must list 1 to 16 options")
		return
	for raw_item: Variant in raw:
		if typeof(raw_item) != TYPE_DICTIONARY:
			errors.append("a weapon " + label + " option is not an object")
			continue
		var item: Dictionary = raw_item
		_check_keys(item, PROCESS_KEYS, "weapon " + label)
		var pid := _id(item.get("id", null), "weapon " + label)
		if pid.is_empty():
			continue
		if out_by_id.has(pid):
			errors.append("duplicate weapon " + label + " id: " + pid)
			continue
		out_by_id[pid] = {
			"id": pid,
			"name": _placeholder(item.get("name", null), "weapon " + label + " name " + pid),
			"hardness_delta": _int_in_range(item.get("hardness_delta", null), "weapon " + label + " hardness_delta " + pid, -100, 100),
			"flexibility_delta": _int_in_range(item.get("flexibility_delta", null), "weapon " + label + " flexibility_delta " + pid, -100, 100),
			"quality_cost": _int_in_range(item.get("quality_cost", null), "weapon " + label + " quality_cost " + pid, 0, 100),
		}
		out_order.append(pid)


func _load_hardening(raw: Variant) -> void:
	if typeof(raw) != TYPE_DICTIONARY:
		errors.append("weapon parts hardening must be an object")
		return
	var data: Dictionary = raw
	_check_keys(data, HARDENING_KEYS, "weapon parts hardening")
	var clean: Dictionary = {"note": _placeholder(data.get("note", null), "weapon parts hardening note")}
	clean["max_steps"] = _int_in_range(data.get("max_steps", null), "weapon parts hardening max_steps", 1, MAX_HARDEN_STEPS)
	clean["quality_cost"] = _int_in_range(data.get("quality_cost", null), "weapon parts hardening quality_cost", 0, 100)
	clean["chip_at"] = _int_in_range(data.get("chip_at", null), "weapon parts hardening chip_at", 1, 100)
	clean["bend_at"] = _int_in_range(data.get("bend_at", null), "weapon parts hardening bend_at", 1, 100)
	clean["chip_message"] = _placeholder(data.get("chip_message", null), "weapon parts hardening chip_message")
	clean["bend_message"] = _placeholder(data.get("bend_message", null), "weapon parts hardening bend_message")
	clean["stable_message"] = _placeholder(data.get("stable_message", null), "weapon parts hardening stable_message")
	_load_process_list(data.get("heats", null), "heat", heat_by_id, heat_order)
	_load_process_list(data.get("quenches", null), "quench", quench_by_id, quench_order)
	var has_hard := false
	var has_soft := false
	for hid: String in heat_order:
		var heat: Dictionary = heat_by_id[hid]
		for qid: String in quench_order:
			var quench: Dictionary = quench_by_id[qid]
			var hd := int(heat.get("hardness_delta", 0)) + int(quench.get("hardness_delta", 0))
			var fd := int(heat.get("flexibility_delta", 0)) + int(quench.get("flexibility_delta", 0))
			if hd > 0 and fd < 0:
				has_hard = true
			if hd < 0 and fd > 0:
				has_soft = true
	if not has_hard or not has_soft:
		errors.append("weapon parts hardening needs both a hardening and a softening heat and quench pair")
	harden_cfg = clean


func _load_lines(raw: Variant) -> void:
	if typeof(raw) != TYPE_DICTIONARY:
		errors.append("weapon parts lines must be an object")
		return
	var data: Dictionary = raw
	_check_keys(data, LINE_KEYS, "weapon parts lines")
	for key: String in LINE_KEYS:
		lines[key] = _placeholder(data.get(key, null), "weapon parts line " + key)


func _line(key: String) -> String:
	return String(lines.get(key, "PLACEHOLDER:"))


func _refuse(line: String) -> Dictionary:
	return {"ok": false, "changed": false, "refused": true, "line": line}


func part_option(slot: String, part_id: String) -> Dictionary:
	if not slot_options.has(slot):
		return {}
	return (slot_options[slot] as Dictionary).get(part_id, {})


func combination_count() -> int:
	var total := 1
	for slot: String in SLOT_ORDER:
		total *= (slot_order_ids.get(slot, []) as Array).size()
	return total


func canonical_parts(parts: Dictionary) -> String:
	var bits: Array = ["v1"]
	for slot: String in SLOT_ORDER:
		bits.append(slot + "=" + String(parts.get(slot, "")))
	return "|".join(PackedStringArray(bits))


func weapon_id_for_parts(parts: Dictionary) -> String:
	return "pwpn-" + canonical_parts(parts).sha256_text().substr(0, 16)


func _new_state() -> Dictionary:
	return {"list": [], "skill": {"uses": 0, "level": 1}, "next_serial": 1}


func ensure_state(character: Dictionary) -> Dictionary:
	var raw: Variant = character.get(STATE_FIELD, null)
	var state: Dictionary = (raw as Dictionary).duplicate(true) if typeof(raw) == TYPE_DICTIONARY else _new_state()
	var records: Array = []
	var raw_list: Variant = state.get("list", [])
	if typeof(raw_list) == TYPE_ARRAY:
		for raw_rec: Variant in raw_list:
			if typeof(raw_rec) != TYPE_DICTIONARY:
				continue
			var rec := normalize_record(raw_rec)
			if not rec.is_empty():
				records.append(rec)
	state["list"] = records
	var raw_skill: Variant = state.get("skill", {})
	var skill_data: Dictionary = raw_skill if typeof(raw_skill) == TYPE_DICTIONARY else {}
	var uses := maxi(0, int(skill_data.get("uses", 0)))
	var info := RpgSkills.level_and_bonus(uses, RpgSkills.load_rules())
	state["skill"] = {"uses": uses, "level": int(info.get("level", 1))}
	var max_serial := 0
	for raw_rec: Variant in records:
		max_serial = maxi(max_serial, int((raw_rec as Dictionary).get("serial", 0)))
	state["next_serial"] = maxi(maxi(1, int(state.get("next_serial", 1))), max_serial + 1)
	character[STATE_FIELD] = state
	return state


func state_of(character: Dictionary) -> Dictionary:
	return ensure_state(character).get("list", [])


func record_of_state(state: Dictionary, weapon_id: String) -> Dictionary:
	for raw: Variant in state.get("list", []):
		if typeof(raw) == TYPE_DICTIONARY and String((raw as Dictionary).get("id", "")) == weapon_id:
			return raw
	return {}


func record_of(character: Dictionary, weapon_id: String) -> Dictionary:
	return record_of_state(ensure_state(character), weapon_id)


func _clean_parts(raw: Variant) -> Dictionary:
	if typeof(raw) != TYPE_DICTIONARY:
		return {}
	var data: Dictionary = raw
	if data.size() != SLOT_ORDER.size():
		return {}
	var clean: Dictionary = {}
	for slot: String in SLOT_ORDER:
		if not data.has(slot) or typeof(data[slot]) != TYPE_STRING:
			return {}
		var pid := String(data[slot]).strip_edges()
		if not (slot_options.get(slot, {}) as Dictionary).has(pid):
			return {}
		clean[slot] = pid
	return clean


func _clean_hardening(raw: Variant) -> Dictionary:
	var data: Dictionary = raw if typeof(raw) == TYPE_DICTIONARY else {}
	var max_steps := int(harden_cfg.get("max_steps", 4))
	var history: Array = []
	var raw_hist: Variant = data.get("history", [])
	if typeof(raw_hist) == TYPE_ARRAY:
		for raw_h: Variant in raw_hist:
			if typeof(raw_h) != TYPE_DICTIONARY:
				continue
			var h: Dictionary = raw_h
			history.append({
				"step": maxi(0, int(h.get("step", 0))),
				"heat": String(h.get("heat", "")),
				"quench": String(h.get("quench", "")),
				"hardness_delta": int(h.get("hardness_delta", 0)),
				"flexibility_delta": int(h.get("flexibility_delta", 0)),
				"quality_spent": maxi(0, int(h.get("quality_spent", 0))),
				"outcome": String(h.get("outcome", "")),
			})
			if history.size() >= max_steps + 4:
				break
	return {
		"steps": clampi(int(data.get("steps", 0)), 0, max_steps),
		"hardness_delta": int(data.get("hardness_delta", 0)),
		"flexibility_delta": int(data.get("flexibility_delta", 0)),
		"heat": String(data.get("heat", "")),
		"quench": String(data.get("quench", "")),
		"condition": String(data.get("condition", "holds")),
		"history": history,
	}


func _clean_history(raw: Variant, limit := 64) -> Array:
	var out: Array = []
	if typeof(raw) != TYPE_ARRAY:
		return out
	for raw_row: Variant in raw:
		if typeof(raw_row) != TYPE_DICTIONARY:
			continue
		var row: Dictionary = raw_row
		out.append({
			"attempt": maxi(0, int(row.get("attempt", 0))),
			"trait": String(row.get("trait", "")),
			"success": bool(row.get("success", false)),
			"quality_spent": maxi(0, int(row.get("quality_spent", 0))),
			"quality_left": maxi(0, int(row.get("quality_left", 0))),
			"line": String(row.get("line", "")),
		})
		if out.size() >= limit:
			break
	return out


func normalize_record(raw: Dictionary) -> Dictionary:
	var record: Dictionary = raw.duplicate(true)
	if String(record.get("kind", "part_melee")) != "part_melee":
		return {}
	var parts := _clean_parts(record.get("parts", null))
	if parts.is_empty():
		return {}
	record["kind"] = "part_melee"
	record["parts"] = parts
	var raw_quality: Variant = record.get("part_quality", {})
	var quality_data: Dictionary = raw_quality if typeof(raw_quality) == TYPE_DICTIONARY else {}
	var part_quality: Dictionary = {}
	for slot: String in SLOT_ORDER:
		var base_q := int(part_option(slot, String(parts[slot])).get("quality", 0))
		part_quality[slot] = clampi(int(quality_data.get(slot, base_q)), 0, 100)
	record["part_quality"] = part_quality
	var raw_traits: Variant = record.get("traits", [])
	var traits: Array = []
	if typeof(raw_traits) == TYPE_ARRAY:
		for raw_tid: Variant in raw_traits:
			var tid := String(raw_tid)
			if trait_by_id.has(tid) and not traits.has(tid):
				traits.append(tid)
	record["traits"] = traits
	record["enhance_history"] = _clean_history(record.get("enhance_history", []))
	record["hardening"] = _clean_hardening(record.get("hardening", {}))
	record["serial"] = maxi(1, int(record.get("serial", 1)))
	record["created_at"] = float(record.get("created_at", 0.0))
	record["id"] = weapon_id_for_parts(parts)
	refresh_record(record)
	return record


func _effective_parts(record: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	var parts: Dictionary = record.get("parts", {}) if typeof(record.get("parts", {})) == TYPE_DICTIONARY else {}
	var part_quality: Dictionary = record.get("part_quality", {}) if typeof(record.get("part_quality", {})) == TYPE_DICTIONARY else {}
	var baseline := float(derivation.get("quality_baseline", 5.0))
	var per_point := float(derivation.get("quality_per_point", 0.04))
	for slot: String in SLOT_ORDER:
		var opt := part_option(slot, String(parts.get(slot, "")))
		if opt.is_empty():
			continue
		var q := float(part_quality.get(slot, int(opt.get("quality", 0))))
		var factor := clampf(1.0 + (q - baseline) * per_point, 0.25, 2.0)
		out[slot] = {
			"mass": float(opt.get("mass", 0.0)) * factor,
			"hardness": clampf(float(opt.get("hardness", 0)) * factor, 0.0, 100.0),
			"flexibility": clampf(float(opt.get("flexibility", 0)) * factor, 0.0, 100.0),
			"length": float(opt.get("length", 0.0)) * factor,
			"balance_point": float(opt.get("balance_point", 0.5)),
			"material": String(opt.get("material", "")),
			"finish": String(opt.get("finish", "")),
			"quality": int(round(q)),
		}
	return out


func derive_stats(record: Dictionary) -> Dictionary:
	var p := _effective_parts(record)
	var d := derivation
	if p.size() != SLOT_ORDER.size():
		return {}
	var head: Dictionary = p["head"]
	var shaft: Dictionary = p["shaft"]
	var guard: Dictionary = p["guard"]
	var grip: Dictionary = p["grip"]
	var pommel: Dictionary = p["pommel"]
	var binding: Dictionary = p["binding"]
	var treatment: Dictionary = p["treatment"]
	var total_mass := 0.0
	var total_length := 0.0
	var weighted_balance := 0.0
	var hardness_sum := 0.0
	var flexibility_sum := 0.0
	for slot: String in SLOT_ORDER:
		var part: Dictionary = p[slot]
		total_mass += float(part["mass"])
		total_length += float(part["length"])
		weighted_balance += float(part["mass"]) * (float(part["balance_point"]) - 0.5)
		hardness_sum += float(part["hardness"])
		flexibility_sum += float(part["flexibility"])
	var mass_safe := maxf(0.001, total_mass)
	var balance := clampi(
		roundi((weighted_balance / mass_safe) * float(d.get("balance_scale", 200.0))),
		-int(d.get("max_balance", 100.0)),
		int(d.get("max_balance", 100.0))
	)
	var reach := roundi(
		float(d.get("reach_base", 8.0))
		+ float(head["length"]) * float(d.get("reach_head", 1.0))
		+ float(shaft["length"]) * float(d.get("reach_shaft", 1.0))
		+ float(guard["length"]) * float(d.get("reach_guard", 0.5))
		+ float(grip["length"]) * float(d.get("reach_grip", 0.25))
		+ float(pommel["length"]) * float(d.get("reach_pommel", 0.1))
	)
	var cut := (
		float(d.get("cut_base", 2.0))
		+ float(head["hardness"]) * float(d.get("cut_hardness", 0.18))
		+ float(head["mass"]) * float(d.get("cut_mass", 2.0))
		+ float(head["length"]) * float(d.get("cut_length", 0.15))
		+ float(binding["hardness"]) * float(d.get("cut_binding", 0.05))
	)
	var bash := (
		float(d.get("bash_base", 1.0))
		+ total_mass * float(d.get("bash_mass", 2.2))
		+ float(head["mass"]) * float(d.get("bash_head_mass", 1.8))
		+ float(pommel["mass"]) * float(d.get("bash_pommel_mass", 2.5))
	)
	var pierce := (
		float(d.get("pierce_base", 2.0))
		+ float(head["hardness"]) * float(d.get("pierce_hardness", 0.14))
		+ float(head["length"]) * float(d.get("pierce_length", 0.18))
		+ float(binding["flexibility"]) * float(d.get("pierce_binding_flex", 0.04))
	)
	var hard_state: Dictionary = record.get("hardening", {}) if typeof(record.get("hardening", {})) == TYPE_DICTIONARY else {}
	var hardness := clampf(hardness_sum / float(SLOT_ORDER.size()) + float(hard_state.get("hardness_delta", 0)), 0.0, 100.0)
	var flexibility := clampf(flexibility_sum / float(SLOT_ORDER.size()) + float(hard_state.get("flexibility_delta", 0)), 0.0, 100.0)
	var armour_piercing := (
		float(d.get("armour_base", 1.0))
		+ float(head["hardness"]) * float(d.get("armour_head_hardness", 0.16))
		+ float(head["length"]) * float(d.get("armour_head_length", 0.12))
		+ float(treatment["hardness"]) * float(d.get("armour_treatment_hardness", 0.10))
		- flexibility * float(d.get("armour_flex", 0.05))
	)
	var durability := (
		float(d.get("durability_base", 30.0))
		+ hardness_sum * float(d.get("durability_hardness", 0.45))
		+ total_mass * float(d.get("durability_mass", 5.0))
		+ float(binding["flexibility"]) * float(d.get("durability_binding_flex", 0.25))
		- total_mass * float(d.get("durability_weight", 3.0))
	)
	var swing_speed := (
		float(d.get("swing_base", 105.0))
		- total_length * float(d.get("swing_length", 0.18))
		- total_mass * float(d.get("swing_mass", 2.0))
		- absf(float(balance)) * float(d.get("swing_balance", 0.12))
		+ float(grip["flexibility"]) * float(d.get("swing_grip_flex", 0.12))
	)
	var recovery := (
		float(d.get("recovery_base", 105.0))
		- total_mass * float(d.get("recovery_mass", 1.6))
		- absf(float(balance)) * float(d.get("recovery_balance", 0.20))
		- total_length * float(d.get("recovery_length", 0.12))
		+ float(grip["flexibility"]) * float(d.get("recovery_grip_flex", 0.18))
	)
	var control := (
		float(d.get("control_base", 8.0))
		+ total_mass * float(d.get("control_mass", 1.5))
		+ total_length * float(d.get("control_length", 0.10))
		+ absf(float(balance)) * float(d.get("control_balance", 0.22))
		- float(grip["length"]) * float(d.get("control_grip_len", 0.12))
		- float(grip["flexibility"]) * float(d.get("control_grip_flex", 0.10))
		+ hardness * float(d.get("control_hardness", 0.04))
	)
	# Trait bonuses from enhancement history.
	var bonus: Dictionary = {}
	var raw_traits: Variant = record.get("traits", [])
	if typeof(raw_traits) == TYPE_ARRAY:
		for raw_tid: Variant in raw_traits:
			var t: Dictionary = trait_by_id.get(String(raw_tid), {})
			var mods: Dictionary = t.get("stat_mods", {}) if typeof(t.get("stat_mods", {})) == TYPE_DICTIONARY else {}
			for raw_key: Variant in mods:
				var key := String(raw_key)
				bonus[key] = int(bonus.get(key, 0)) + int(mods[raw_key])
	cut += float(bonus.get("cut", 0))
	bash += float(bonus.get("bash", 0))
	pierce += float(bonus.get("pierce", 0))
	armour_piercing += float(bonus.get("armour_piercing", 0))
	durability += float(bonus.get("durability", 0))
	reach += int(bonus.get("reach", 0))
	balance = clampi(balance + int(bonus.get("balance", 0)), -int(d.get("max_balance", 100.0)), int(d.get("max_balance", 100.0)))
	swing_speed += float(bonus.get("swing_speed", 0))
	recovery += float(bonus.get("recovery", 0))
	control += float(bonus.get("control", 0))
	var min_stat := maxi(1, int(d.get("min_stat", 1)))
	var min_damage := maxi(1, int(d.get("min_damage", 1)))
	hardness = clampf(hardness + float(bonus.get("hardness", 0)), 0.0, 100.0)
	flexibility = clampf(flexibility + float(bonus.get("flexibility", 0)), 0.0, 100.0)
	var chip_at := float(harden_cfg.get("chip_at", 78))
	var bend_at := float(harden_cfg.get("bend_at", 78))
	var chip_risk := 0
	if hardness >= chip_at:
		chip_risk = clampi(roundi((hardness - chip_at + 1.0) * float(d.get("chip_risk_per_point", 4.0))), 0, 100)
	var bend_risk := 0
	if flexibility >= bend_at:
		bend_risk = clampi(roundi((flexibility - bend_at + 1.0) * float(d.get("bend_risk_per_point", 4.0))), 0, 100)
	var damage_types: Dictionary = {
		"cut": maxi(min_damage, roundi(cut)),
		"bash": maxi(min_damage, roundi(bash)),
		"pierce": maxi(min_damage, roundi(pierce)),
	}
	var durability_int := maxi(min_stat, roundi(durability))
	var stats: Dictionary = {
		"reach": maxi(min_stat, reach),
		"weight": maxi(min_stat, roundi(total_mass * float(d.get("grams_per_kg", 1000.0)) + float(bonus.get("weight", 0)))),
		"balance": balance,
		"damage_by_type": damage_types,
		"armour_piercing": maxi(0, roundi(armour_piercing)),
		"durability": durability_int,
		"swing_speed": maxi(min_stat, roundi(swing_speed)),
		"recovery": maxi(min_stat, roundi(recovery)),
		"control": maxi(min_stat, roundi(control)),
		"hardness": int(round(hardness)),
		"flexibility": int(round(flexibility)),
		"chip_risk": chip_risk,
		"bend_risk": bend_risk,
	}
	stats["damage"] = damage_types.duplicate(true)
	stats["control_difficulty"] = int(stats["control"])
	return stats


func outcome_of(record: Dictionary) -> Dictionary:
	var stats: Dictionary = record.get("stats", {}) if typeof(record.get("stats", {})) == TYPE_DICTIONARY else derive_stats(record)
	var hardness := int(stats.get("hardness", 0))
	var flexibility := int(stats.get("flexibility", 0))
	var chip_at := int(harden_cfg.get("chip_at", 78))
	var bend_at := int(harden_cfg.get("bend_at", 78))
	if hardness >= chip_at:
		return {
			"outcome": "chips",
			"line": String(harden_cfg.get("chip_message", "")),
			"chip_risk": int(stats.get("chip_risk", 0)),
			"bend_risk": int(stats.get("bend_risk", 0)),
		}
	if flexibility >= bend_at:
		return {
			"outcome": "bends",
			"line": String(harden_cfg.get("bend_message", "")),
			"chip_risk": int(stats.get("chip_risk", 0)),
			"bend_risk": int(stats.get("bend_risk", 0)),
		}
	return {
		"outcome": "holds",
		"line": String(harden_cfg.get("stable_message", "")),
		"chip_risk": int(stats.get("chip_risk", 0)),
		"bend_risk": int(stats.get("bend_risk", 0)),
	}


func refresh_record(record: Dictionary) -> void:
	var raw_traits: Variant = record.get("traits", [])
	var traits: Array = []
	if typeof(raw_traits) == TYPE_ARRAY:
		for raw_tid: Variant in raw_traits:
			var tid := String(raw_tid)
			if trait_by_id.has(tid) and not traits.has(tid):
				traits.append(tid)
	record["traits"] = traits
	var stats := derive_stats(record)
	record["stats"] = stats
	var parts: Dictionary = record.get("parts", {}) if typeof(record.get("parts", {})) == TYPE_DICTIONARY else {}
	record["build_key"] = canonical_parts(parts)
	record["id"] = weapon_id_for_parts(parts)
	var names: Array = []
	for raw_tid: Variant in traits:
		names.append(String((trait_by_id.get(String(raw_tid), {}) as Dictionary).get("name", String(raw_tid))))
	record["trait_names"] = names
	var hard: Dictionary = record.get("hardening", {}) if typeof(record.get("hardening", {})) == TYPE_DICTIONARY else {}
	if int(hard.get("steps", 0)) > 0:
		record["condition"] = String(outcome_of(record).get("outcome", "holds"))
	else:
		record["condition"] = "holds"


func _bump_skill(state: Dictionary) -> Dictionary:
	var raw: Dictionary = state.get("skill", {}) if typeof(state.get("skill", {})) == TYPE_DICTIONARY else {}
	var before := int(raw.get("level", 1))
	var uses := maxi(0, int(raw.get("uses", 0))) + 1
	var info := RpgSkills.level_and_bonus(uses, RpgSkills.load_rules())
	state["skill"] = {"uses": uses, "level": int(info.get("level", 1))}
	return {"uses": uses, "level": int(info.get("level", 1)), "level_up": int(info.get("level", 1)) > before}


func _skill_level(state: Dictionary) -> int:
	var raw: Dictionary = state.get("skill", {}) if typeof(state.get("skill", {})) == TYPE_DICTIONARY else {}
	return maxi(1, int(raw.get("level", 1)))


func make_weapon(character: Dictionary, payload: Dictionary, now := 0.0) -> Dictionary:
	var state := ensure_state(character)
	if typeof(payload) != TYPE_DICTIONARY:
		return _refuse(_line("server_owns"))
	for raw_key: Variant in payload:
		if String(raw_key) != "parts":
			return _refuse(_line("server_owns"))
	var raw_parts: Variant = payload.get("parts", null)
	if typeof(raw_parts) != TYPE_DICTIONARY:
		return _refuse(_line("bad_parts"))
	var parts_data: Dictionary = raw_parts
	if parts_data.size() != SLOT_ORDER.size():
		return _refuse(_line("bad_parts"))
	var parts: Dictionary = {}
	for slot: String in SLOT_ORDER:
		if not parts_data.has(slot):
			return _refuse(_line("bad_parts"))
		if typeof(parts_data[slot]) != TYPE_STRING:
			return _refuse(_line("server_owns"))
		var pid := String(parts_data[slot]).strip_edges()
		if pid.is_empty():
			return _refuse(_line("bad_parts"))
		if not (slot_options.get(slot, {}) as Dictionary).has(pid):
			return _refuse(_line("no_parts"))
		parts[slot] = pid
	var weapon_id := weapon_id_for_parts(parts)
	var existing := record_of_state(state, weapon_id)
	if not existing.is_empty():
		refresh_record(existing)
		return {
			"ok": true, "created": false, "changed": false, "existing": true,
			"line": _line("same"), "weapon": existing.duplicate(true),
			"id": weapon_id, "stats": (existing.get("stats", {}) as Dictionary).duplicate(true),
		}
	var part_quality: Dictionary = {}
	for slot: String in SLOT_ORDER:
		part_quality[slot] = int(part_option(slot, String(parts[slot])).get("quality", 0))
	var record: Dictionary = {
		"kind": "part_melee",
		"parts": parts,
		"part_quality": part_quality,
		"hardening": {
			"steps": 0, "hardness_delta": 0, "flexibility_delta": 0,
			"heat": "", "quench": "", "condition": "holds", "history": [],
		},
		"traits": [],
		"enhance_history": [],
		"serial": int(state.get("next_serial", 1)),
		"id": weapon_id,
		"created_at": now,
	}
	state["next_serial"] = int(state.get("next_serial", 1)) + 1
	refresh_record(record)
	(state["list"] as Array).append(record)
	_bump_skill(state)
	return {
		"ok": true, "created": true, "changed": true, "existing": false,
		"line": _line("made") % weapon_id, "weapon": record.duplicate(true),
		"id": weapon_id, "stats": (record.get("stats", {}) as Dictionary).duplicate(true),
	}


func _parse_weapon_payload(payload: Dictionary, extra_allowed: Array) -> Dictionary:
	var allowed: Array = ["weapon", "id"]
	allowed.append_array(extra_allowed)
	for raw_key: Variant in payload:
		if not allowed.has(String(raw_key)):
			return {"ok": false, "line": _line("server_owns")}
	var weapon_id := ""
	for key: String in ["weapon", "id"]:
		if payload.has(key):
			if typeof(payload[key]) != TYPE_STRING:
				return {"ok": false, "line": _line("server_owns")}
			var value := String(payload[key]).strip_edges()
			if not weapon_id.is_empty() and value != weapon_id:
				return {"ok": false, "line": _line("server_owns")}
			weapon_id = value
	if weapon_id.is_empty():
		return {"ok": false, "line": _line("no_weapon")}
	if weapon_id.to_lower().find("gun") >= 0 or weapon_id.to_lower().find("car") >= 0:
		return {"ok": false, "line": _line("gun_refused")}
	return {"ok": true, "weapon": weapon_id}


func _enhance_chance(state: Dictionary, target_quality: int) -> int:
	var cfg: Dictionary = enhance_cfg
	var chance := (
		int(cfg.get("chance_base", 70))
		+ (_skill_level(state) - 1) * int(cfg.get("skill_per_level", 5))
		+ target_quality * int(cfg.get("quality_per_point", 2))
	)
	var low := clampi(int(cfg.get("chance_min", 15)), 0, 100)
	var high := clampi(int(cfg.get("chance_max", 95)), low, 100)
	return clampi(chance, low, high)


func enhance_weapon(character: Dictionary, payload: Dictionary, _now := 0.0) -> Dictionary:
	var state := ensure_state(character)
	if typeof(payload) != TYPE_DICTIONARY:
		return _refuse(_line("server_owns"))
	var parsed := _parse_weapon_payload(payload, ["trait"])
	if not bool(parsed.get("ok", false)):
		return _refuse(String(parsed.get("line", "")))
	var weapon_id := String(parsed.get("weapon", ""))
	var record := record_of_state(state, weapon_id)
	if record.is_empty():
		return _refuse(_line("no_weapon"))
	if typeof(payload.get("trait", null)) != TYPE_STRING:
		return _refuse(_line("bad_trait"))
	var trait_id := String(payload.get("trait", "")).strip_edges()
	if not trait_by_id.has(trait_id):
		return _refuse(_line("bad_trait"))
	if (record.get("traits", []) as Array).has(trait_id):
		return _refuse(_line("has_trait"))
	var trait_def: Dictionary = trait_by_id[trait_id]
	var target := String(trait_def.get("target", ""))
	var qualities: Dictionary = record.get("part_quality", {}) if typeof(record.get("part_quality", {})) == TYPE_DICTIONARY else {}
	var target_quality := int(qualities.get(target, 0))
	if target_quality <= 0:
		return _refuse(_line("no_quality"))
	var chance := _enhance_chance(state, target_quality)
	if not seeded:
		rng.randomize()
		seeded = true
	var die := rng.randi_range(1, 100)
	var success := die <= chance
	var cfg: Dictionary = enhance_cfg
	var cost := int(cfg.get("success_quality_cost", 1)) if success else int(cfg.get("failure_quality_cost", 2))
	cost = clampi(cost, 0, target_quality)
	qualities[target] = target_quality - cost
	record["part_quality"] = qualities
	var trait_name := String(trait_def.get("name", trait_id))
	var line := ""
	if success:
		var raw_traits: Array = record.get("traits", []) if typeof(record.get("traits", [])) == TYPE_ARRAY else []
		raw_traits.append(trait_id)
		record["traits"] = raw_traits
		line = _line("enhance_success") % [weapon_id, display_name(trait_name)]
	else:
		line = _line("enhance_fail") % display_name(trait_name)
	var history: Array = record.get("enhance_history", []) if typeof(record.get("enhance_history", [])) == TYPE_ARRAY else []
	history.append({
		"attempt": history.size() + 1,
		"trait": trait_id,
		"success": success,
		"quality_spent": cost,
		"quality_left": int(qualities[target]),
		"line": line,
	})
	record["enhance_history"] = history
	refresh_record(record)
	_bump_skill(state)
	return {
		"ok": true,
		"changed": true,
		"success": success,
		"line": line,
		"weapon": record.duplicate(true),
		"id": weapon_id,
		"trait": trait_id,
		"chance": chance,
		"die": die,
		"quality_spent": cost,
		"quality_left": int(qualities[target]),
		"base_usable": true,
	}


func harden_weapon(character: Dictionary, payload: Dictionary, _now := 0.0) -> Dictionary:
	var state := ensure_state(character)
	if typeof(payload) != TYPE_DICTIONARY:
		return _refuse(_line("server_owns"))
	var parsed := _parse_weapon_payload(payload, ["heat", "quench"])
	if not bool(parsed.get("ok", false)):
		return _refuse(String(parsed.get("line", "")))
	var weapon_id := String(parsed.get("weapon", ""))
	var record := record_of_state(state, weapon_id)
	if record.is_empty():
		return _refuse(_line("no_weapon"))
	if typeof(payload.get("heat", null)) != TYPE_STRING or typeof(payload.get("quench", null)) != TYPE_STRING:
		return _refuse(_line("server_owns"))
	var heat_id := String(payload.get("heat", "")).strip_edges()
	var quench_id := String(payload.get("quench", "")).strip_edges()
	if not heat_by_id.has(heat_id):
		return _refuse(_line("bad_heat"))
	if not quench_by_id.has(quench_id):
		return _refuse(_line("bad_quench"))
	var hard: Dictionary = record.get("hardening", {}) if typeof(record.get("hardening", {})) == TYPE_DICTIONARY else {}
	var max_steps := int(harden_cfg.get("max_steps", 4))
	var steps := int(hard.get("steps", 0))
	if steps >= max_steps:
		return _refuse(_line("max_harden"))
	var heat: Dictionary = heat_by_id[heat_id]
	var quench: Dictionary = quench_by_id[quench_id]
	var cost := maxi(0, int(harden_cfg.get("quality_cost", 1))) + maxi(0, int(heat.get("quality_cost", 0))) + maxi(0, int(quench.get("quality_cost", 0)))
	var qualities: Dictionary = record.get("part_quality", {}) if typeof(record.get("part_quality", {})) == TYPE_DICTIONARY else {}
	var head_quality := int(qualities.get("head", 0))
	if head_quality < cost:
		return _refuse(_line("no_quality"))
	qualities["head"] = head_quality - cost
	record["part_quality"] = qualities
	var hdelta := int(heat.get("hardness_delta", 0)) + int(quench.get("hardness_delta", 0))
	var fdelta := int(heat.get("flexibility_delta", 0)) + int(quench.get("flexibility_delta", 0))
	hard["steps"] = steps + 1
	hard["hardness_delta"] = int(hard.get("hardness_delta", 0)) + hdelta
	hard["flexibility_delta"] = int(hard.get("flexibility_delta", 0)) + fdelta
	hard["heat"] = heat_id
	hard["quench"] = quench_id
	record["hardening"] = hard
	refresh_record(record)
	var outcome := outcome_of(record)
	var condition := String(outcome.get("outcome", "holds"))
	hard["condition"] = condition
	record["hardening"] = hard
	var history: Array = hard.get("history", []) if typeof(hard.get("history", [])) == TYPE_ARRAY else []
	history.append({
		"step": steps + 1,
		"heat": heat_id,
		"quench": quench_id,
		"hardness_delta": hdelta,
		"flexibility_delta": fdelta,
		"quality_spent": cost,
		"outcome": condition,
	})
	hard["history"] = history
	record["hardening"] = hard
	refresh_record(record)
	_bump_skill(state)
	var stats: Dictionary = record.get("stats", {})
	var line := _line("harden") % [weapon_id, int(stats.get("hardness", 0)), int(stats.get("flexibility", 0)), String(outcome.get("line", ""))]
	return {
		"ok": true,
		"changed": true,
		"line": line,
		"weapon": record.duplicate(true),
		"id": weapon_id,
		"hardening": steps + 1,
		"outcome": condition,
		"chip_risk": int(stats.get("chip_risk", 0)),
		"bend_risk": int(stats.get("bend_risk", 0)),
		"quality_spent": cost,
	}


func _part_rows() -> Dictionary:
	var out: Dictionary = {}
	for slot: String in SLOT_ORDER:
		var rows: Array = []
		for raw_id: Variant in slot_order_ids.get(slot, []):
			var pid := String(raw_id)
			var opt: Dictionary = (slot_options[slot] as Dictionary).get(pid, {})
			rows.append((opt as Dictionary).duplicate(true))
		out[slot] = rows
	return out


func _plain_names(raw_names: Array) -> Array:
	var out: Array = []
	for raw: Variant in raw_names:
		out.append(display_name(String(raw)))
	return out


func _weapon_line(record: Dictionary) -> String:
	var stats: Dictionary = record.get("stats", {}) if typeof(record.get("stats", {})) == TYPE_DICTIONARY else {}
	var dmg: Dictionary = stats.get("damage_by_type", {}) if typeof(stats.get("damage_by_type", {})) == TYPE_DICTIONARY else {}
	var traits: Array = record.get("traits", []) if typeof(record.get("traits", [])) == TYPE_ARRAY else []
	var tnames: Array = []
	for raw_tid: Variant in traits:
		tnames.append(String((trait_by_id.get(String(raw_tid), {}) as Dictionary).get("name", String(raw_tid))))
	return (
		"%s: reach %d, weight %d, balance %d, cut %d, bash %d, pierce %d, armour piercing %d, durability %d, swing speed %d, recovery %d, control %d, hardness %d, flexibility %d, chip risk %d, bend risk %d, condition %s, traits %s."
		% [
			String(record.get("id", "")),
			int(stats.get("reach", 0)),
			int(stats.get("weight", 0)),
			int(stats.get("balance", 0)),
			int(dmg.get("cut", 0)),
			int(dmg.get("bash", 0)),
			int(dmg.get("pierce", 0)),
			int(stats.get("armour_piercing", 0)),
			int(stats.get("durability", 0)),
			int(stats.get("swing_speed", 0)),
			int(stats.get("recovery", 0)),
			int(stats.get("control", 0)),
			int(stats.get("hardness", 0)),
			int(stats.get("flexibility", 0)),
			int(stats.get("chip_risk", 0)),
			int(stats.get("bend_risk", 0)),
			String(record.get("condition", "holds")),
			", ".join(PackedStringArray(_plain_names(tnames))),
		]
	)


func build_view(character: Dictionary) -> Dictionary:
	var state := ensure_state(character)
	var weapons: Array = []
	var lines_out: Array = []
	for raw: Variant in state.get("list", []):
		var record: Dictionary = (raw as Dictionary).duplicate(true)
		record["outcome"] = outcome_of(record)
		weapons.append(record)
		lines_out.append(_weapon_line(record))
	var heat_rows: Array = []
	for hid: String in heat_order:
		heat_rows.append((heat_by_id[hid] as Dictionary).duplicate(true))
	var quench_rows: Array = []
	for qid: String in quench_order:
		quench_rows.append((quench_by_id[qid] as Dictionary).duplicate(true))
	var trait_rows: Array = []
	for tid: String in trait_order:
		trait_rows.append((trait_by_id[tid] as Dictionary).duplicate(true))
	var text_lines: Array = [
		"PLACEHOLDER: Weapon parts: seven slots, %d builds." % combination_count(),
	]
	for line: Variant in lines_out:
		text_lines.append(String(line))
	return {
		"slots": _part_rows(),
		"slot_order": SLOT_ORDER.duplicate(),
		"traits": trait_rows,
		"heats": heat_rows,
		"quenches": quench_rows,
		"weapons": weapons,
		"count": weapons.size(),
		"combination_count": combination_count(),
		"lines": lines_out,
		"text": "\n".join(PackedStringArray(text_lines)),
	}
