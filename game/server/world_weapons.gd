extends RefCounted
# gdlint: disable=max-file-lines
## Server-owned weapon forging, enhancement, hardening, skill growth, discovery
## designs and the gun rule.
##
## All names, words, tiles and numbers live in game/world/weapons.json. The
## server owns every roll: a client sends choices only, never a die, a stat, a
## record or a gun path. Weapons live on the character under "weapons" and save
## with the character. Designs unlock only from discoveries, never from a shop.
## Guns are never forgeable, never a shop item and never a common drop; the
## only path in is grant_gun() from a rare elite, a high villain or one of the
## few underground sources. Open carry is refused by the law and guard check.

const CONFIG_PATH := "res://world/weapons.json"
const STATE_FIELD := "weapons"
const MAX_FILE_BYTES := 262144
const MAX_OPTIONS := 16
const MAX_DESIGNS := 32
const STAT_KEYS := [
	"weight",
	"reach",
	"speed",
	"edge",
	"damage_min",
	"damage_max",
	"poise",
	"wear",
	"repair_need",
]
const PART_SLOTS := ["head", "guard", "grip"]
const TOP_KEYS := [
	"note",
	"forge",
	"skill",
	"base_stats",
	"parts",
	"materials",
	"heats",
	"quenches",
	"marks",
	"mark_pick",
	"traits",
	"trait_limit",
	"craft_quality",
	"designs",
	"starting_materials",
	"roll",
	"hardening",
	"enhance",
	"gun_rule",
]
const FORGE_KEYS := ["name", "map", "x", "y", "radius"]
const SKILL_KEYS := ["id", "name"]
const CRAFT_KEYS := ["min", "max", "per_point"]
const DESIGN_KEYS := ["id", "name", "description", "requires_discovery", "base"]
const ROLL_KEYS := [
	"die",
	"base_chance",
	"skill_per_level",
	"quality_per_point",
	"min_chance",
	"max_chance",
	"waste_reserve",
	"poor",
]
const HARDENING_KEYS := ["max_steps", "per_step"]
const ENHANCE_KEYS := [
	"material",
	"units",
	"time_seconds",
	"chance_base",
	"skill_per_level",
	"quality_per_point",
	"chance_min",
	"chance_max",
	"stat_gain",
	"stat_choices",
	"failure_damage",
	"failure_repair_need",
	"failure_wear",
	"trait_limit",
]
const GUN_RULE_KEYS := ["open_carry_refusal", "allowed_owner_paths", "rare_roll", "paths", "designs"]
const GUN_DESIGN_KEYS := ["id", "name", "description", "trait", "mods"]
const ENHANCE_DEFAULT := {
	"bonus": {},
	"traits": [],
	"damage": 0,
	"repair_extra": 0,
	"wear_loss": 0,
	"failed": 0,
	"succeeded": 0,
	"attempts": 0,
}
const SERVER_OWNS_LINE := "the server owns the forge rolls"
const WRONG_FORGE_MAP_LINE := "the forge is not on this map"
const TOO_FAR_FORGE_LINE := "too far from the forge"
const BAD_DESIGN_LINE := "no such weapon design"
const DESIGN_LOCKED_LINE := "that design has not been discovered yet"
const NO_MATERIAL_LINE := "you do not have those forge materials"
const BAD_PART_LINE := "no such weapon part"
const BAD_MATERIAL_LINE := "no such weapon material"
const BAD_PROCESS_LINE := "no such forge heat or quench"
const NO_WEAPON_LINE := "no such weapon"
const BAD_MODE_LINE := "choose a trait or a stat to enhance"
const BAD_STAT_LINE := "that stat cannot be enhanced"
const NOT_READY_LINE := "the weapon is not ready for another enhancement yet"
const MAX_HARDENING_LINE := "this weapon cannot be hardened further"
const GUN_NOT_FORGED_LINE := "guns are never forged here"
const GUN_SOURCE_REFUSED_LINE := "that source may not hand out a gun"
const BAD_GUN_DESIGN_LINE := "no such gun pattern"
const NO_GUN_FOUND_LINE := "no gun came from that rare source"
const LAW_PASS_LINE := "the law check passes"
const CARRY_NONE_LINE := "you carry no weapon"
const FORGE_LINE := "you work the forge"

const Discoveries := preload("res://progress/discoveries.gd")
const RpgSkills := preload("res://rpg/skills.gd")

var config: Dictionary = {}
var errors: Array = []
var rng := RandomNumberGenerator.new()
var seeded := false
var forge_map := ""
var forge_tile := Vector2i(-1, -1)
var forge_radius := 0
var forge_name := ""
var skill_id := ""
var skill_name := ""
var base_stats: Dictionary = {}
var designs_by_id: Dictionary = {}
var design_order: Array = []
var gun_designs_by_id: Dictionary = {}
var gun_design_order: Array = []
var parts_by_slot: Dictionary = {}
var part_order: Dictionary = {}
var materials_by_id: Dictionary = {}
var material_order: Array = []
var heats_by_id: Dictionary = {}
var heat_order: Array = []
var quenches_by_id: Dictionary = {}
var quench_order: Array = []
var marks_by_id: Dictionary = {}
var mark_order: Array = []
var traits_by_id: Dictionary = {}
var trait_order: Array = []
var mark_pick := 2
var trait_limit := 4
var craft_min := 0
var craft_max := 0
var craft_mods: Dictionary = {}
var starting_materials: Dictionary = {}
var reroll_limit := 8


func setup(town_map, path := CONFIG_PATH, known_discoveries: Array = []) -> bool:
	_reset()
	if town_map == null:
		errors.append("weapons need the town map")
		return false
	if not FileAccess.file_exists(path):
		errors.append("no weapons data at " + path)
		return false
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		errors.append("cannot read weapons data at " + path)
		return false
	if file.get_length() > MAX_FILE_BYTES:
		file.close()
		errors.append("weapons data at " + path + " is too large")
		return false
	var text := file.get_as_text()
	file.close()
	var json := JSON.new()
	if json.parse(text) != OK:
		errors.append("weapons data at " + path + " is not valid JSON")
		return false
	var parsed: Variant = json.data
	if typeof(parsed) != TYPE_DICTIONARY:
		errors.append("weapons data at " + path + " is not a JSON object")
		return false
	config = parsed
	_check_keys(config, TOP_KEYS, "weapons")
	var raw_note: Variant = config.get("note", null)
	if (
		typeof(raw_note) != TYPE_STRING
		or String(raw_note).length() > 4000
		or not String(raw_note).begins_with("PLACEHOLDER")
	):
		errors.append("the weapons note is not a PLACEHOLDER line")
	_load_forge(config.get("forge", null), town_map)
	_load_skill(config.get("skill", null))
	_load_base_stats(config.get("base_stats", null))
	_load_traits(config.get("traits", null))
	_load_marks(config.get("marks", null))
	_load_parts(config.get("parts", null))
	_load_materials(config.get("materials", null))
	_load_process(config.get("heats", null), heats_by_id, heat_order, "heat")
	_load_process(config.get("quenches", null), quenches_by_id, quench_order, "quench")
	_load_craft_quality(config.get("craft_quality", null))
	_load_designs(config.get("designs", null), known_discoveries)
	_load_starting_materials(config.get("starting_materials", null))
	_load_roll(config.get("roll", null))
	_load_hardening(config.get("hardening", null))
	_load_enhance(config.get("enhance", null))
	_load_gun_rule(config.get("gun_rule", null))
	if not errors.is_empty():
		_clear_loaded()
		return false
	if not seeded:
		rng.randomize()
	return true


func _reset() -> void:
	config = {}
	errors = []
	forge_map = ""
	forge_tile = Vector2i(-1, -1)
	forge_radius = 0
	forge_name = ""
	skill_id = ""
	skill_name = ""
	base_stats = {}
	designs_by_id = {}
	design_order = []
	gun_designs_by_id = {}
	gun_design_order = []
	parts_by_slot = {"head": {}, "guard": {}, "grip": {}}
	part_order = {"head": [], "guard": [], "grip": []}
	materials_by_id = {}
	material_order = []
	heats_by_id = {}
	heat_order = []
	quenches_by_id = {}
	quench_order = []
	marks_by_id = {}
	mark_order = []
	traits_by_id = {}
	trait_order = []
	mark_pick = 2
	trait_limit = 4
	craft_min = 0
	craft_max = 0
	craft_mods = {}
	starting_materials = {}
	reroll_limit = 8


func _clear_loaded() -> void:
	designs_by_id = {}
	design_order = []
	gun_designs_by_id = {}
	gun_design_order = []
	parts_by_slot = {"head": {}, "guard": {}, "grip": {}}
	part_order = {"head": [], "guard": [], "grip": []}
	materials_by_id = {}
	material_order = []
	heats_by_id = {}
	heat_order = []
	quenches_by_id = {}
	quench_order = []
	marks_by_id = {}
	mark_order = []
	traits_by_id = {}
	trait_order = []


func _check_keys(data: Dictionary, allowed: Array, label: String) -> void:
	for raw_key: Variant in data:
		if not allowed.has(String(raw_key)):
			errors.append(label + " has an unknown field: " + String(raw_key))
	for key: String in allowed:
		if not data.has(key):
			errors.append(label + " is missing field: " + key)


func _whole(value: Variant) -> bool:
	if typeof(value) == TYPE_INT:
		return true
	if typeof(value) == TYPE_FLOAT:
		var f := float(value)
		return is_finite(f) and f == floorf(f)
	return false


func _int_in_range(value: Variant, low: int, high: int) -> bool:
	if not _whole(value):
		return false
	var v := int(value)
	return v >= low and v <= high


func _placeholder(value: Variant, label: String) -> String:
	if typeof(value) != TYPE_STRING:
		errors.append(label + " must be a PLACEHOLDER string")
		return ""
	var text := String(value)
	if text.length() > 400 or not text.begins_with("PLACEHOLDER:"):
		errors.append(label + " is not a PLACEHOLDER line")
	return text


func _id(value: Variant, label: String) -> String:
	if typeof(value) != TYPE_STRING:
		errors.append(label + " id must be a string")
		return ""
	var text := String(value).strip_edges()
	if text.is_empty() or text.length() > 64:
		errors.append(label + " id is missing or too long")
		return ""
	return text


func _mods(value: Variant, label: String) -> Dictionary:
	var out: Dictionary = {}
	for key: String in STAT_KEYS:
		out[key] = 0
	if typeof(value) != TYPE_DICTIONARY:
		errors.append(label + " mods must be an object")
		return out
	var data: Dictionary = value
	for raw_key: Variant in data:
		var key := String(raw_key)
		if not STAT_KEYS.has(key):
			errors.append(label + " has an unknown stat mod: " + key)
			continue
		if not _int_in_range(data[raw_key], -100000, 100000):
			errors.append(label + " has a bad stat mod for " + key)
			continue
		out[key] = int(data[raw_key])
	return out


func _add_mods(stats: Dictionary, mods: Variant, factor := 1) -> void:
	if typeof(mods) != TYPE_DICTIONARY:
		return
	var data: Dictionary = mods
	for key: String in STAT_KEYS:
		if data.has(key):
			stats[key] = int(stats.get(key, 0)) + int(data[key]) * factor


func _load_forge(raw: Variant, town_map) -> void:
	if typeof(raw) != TYPE_DICTIONARY:
		errors.append("weapons forge must be an object")
		return
	var data: Dictionary = raw
	_check_keys(data, FORGE_KEYS, "weapons forge")
	forge_name = _placeholder(data.get("name", null), "weapons forge name")
	if typeof(data.get("map", null)) != TYPE_STRING or String(data.get("map", "")) != String(town_map.name):
		errors.append("weapons forge map must be the town map")
	var x := int(data.get("x", -1)) if _whole(data.get("x", null)) else -1
	var y := int(data.get("y", -1)) if _whole(data.get("y", null)) else -1
	if x < 0 or y < 0 or not town_map.walkable(x, y):
		errors.append("weapons forge tile is not walkable town ground")
	forge_tile = Vector2i(x, y)
	if not _int_in_range(data.get("radius", null), 1, 8):
		errors.append("weapons forge radius must be a whole number from 1 to 8")
	else:
		forge_radius = int(data.get("radius", 1))
	forge_map = String(town_map.name)


func _load_skill(raw: Variant) -> void:
	if typeof(raw) != TYPE_DICTIONARY:
		errors.append("weapons skill must be an object")
		return
	var data: Dictionary = raw
	_check_keys(data, SKILL_KEYS, "weapons skill")
	skill_id = _id(data.get("id", null), "weapons skill")
	skill_name = _placeholder(data.get("name", null), "weapons skill name")


func _load_base_stats(raw: Variant) -> void:
	if typeof(raw) != TYPE_DICTIONARY:
		errors.append("weapons base_stats must be an object")
		return
	var data: Dictionary = raw
	for raw_key: Variant in data:
		if not STAT_KEYS.has(String(raw_key)):
			errors.append("weapons base_stats has an unknown stat: " + String(raw_key))
	for key: String in STAT_KEYS:
		if not data.has(key):
			errors.append("weapons base_stats is missing " + key)
			continue
		if not _int_in_range(data[key], 0, 100000):
			errors.append("weapons base stat is out of range: " + key)
			continue
		base_stats[key] = int(data[key])


func _load_traits(raw: Variant) -> void:
	if typeof(raw) != TYPE_ARRAY or (raw as Array).is_empty() or (raw as Array).size() > MAX_OPTIONS:
		errors.append("weapons traits must be a non-empty list of up to " + str(MAX_OPTIONS))
		return
	var seen: Dictionary = {}
	for raw_entry: Variant in raw:
		if typeof(raw_entry) != TYPE_DICTIONARY:
			errors.append("a weapon trait is not an object")
			continue
		var entry: Dictionary = raw_entry
		var tid := _id(entry.get("id", null), "weapon trait")
		if tid.is_empty():
			continue
		if seen.has(tid):
			errors.append("duplicate weapon trait id: " + tid)
			continue
		seen[tid] = true
		var name := _placeholder(entry.get("name", null), "weapon trait name")
		var mods := _mods(entry.get("mods", null), "weapon trait " + tid)
		traits_by_id[tid] = {"id": tid, "name": name, "mods": mods}
		trait_order.append(tid)
	if trait_order.is_empty():
		errors.append("weapons traits has no valid trait")


func _load_marks(raw: Variant) -> void:
	if typeof(raw) != TYPE_ARRAY or (raw as Array).size() < 2 or (raw as Array).size() > MAX_OPTIONS:
		errors.append("weapons marks must be a list of 2 to " + str(MAX_OPTIONS) + " marks")
		return
	var seen: Dictionary = {}
	for raw_entry: Variant in raw:
		if typeof(raw_entry) != TYPE_DICTIONARY:
			errors.append("a maker mark is not an object")
			continue
		var entry: Dictionary = raw_entry
		var mid := _id(entry.get("id", null), "maker mark")
		if mid.is_empty():
			continue
		if seen.has(mid):
			errors.append("duplicate maker mark id: " + mid)
			continue
		seen[mid] = true
		var name := _placeholder(entry.get("name", null), "maker mark name")
		var mods := _mods(entry.get("mods", null), "maker mark " + mid)
		marks_by_id[mid] = {"id": mid, "name": name, "mods": mods}
		mark_order.append(mid)
	if mark_order.size() < 2:
		errors.append("weapons marks needs at least two valid marks")
	var raw_pick: Variant = config.get("mark_pick", null)
	if not _int_in_range(raw_pick, 1, maxi(1, mark_order.size())):
		errors.append("weapons mark_pick must be a whole number from 1 to the mark count")
	else:
		mark_pick = int(raw_pick)
	if not _int_in_range(config.get("trait_limit", null), 1, 8):
		errors.append("weapons trait_limit must be a whole number from 1 to 8")
	else:
		trait_limit = int(config.get("trait_limit", 4))


func _load_parts(raw: Variant) -> void:
	if typeof(raw) != TYPE_DICTIONARY:
		errors.append("weapons parts must be an object")
		return
	var data: Dictionary = raw
	_check_keys(data, PART_SLOTS, "weapons parts")
	for slot: String in PART_SLOTS:
		var raw_list: Variant = data.get(slot, null)
		if typeof(raw_list) != TYPE_ARRAY or (raw_list as Array).is_empty() or (raw_list as Array).size() > MAX_OPTIONS:
			errors.append("weapon parts " + slot + " must be a non-empty list of up to " + str(MAX_OPTIONS))
			continue
		var seen: Dictionary = {}
		for raw_entry: Variant in raw_list:
			if typeof(raw_entry) != TYPE_DICTIONARY:
				errors.append("a weapon " + slot + " part is not an object")
				continue
			var entry: Dictionary = raw_entry
			var pid := _id(entry.get("id", null), "weapon " + slot + " part")
			if pid.is_empty():
				continue
			if seen.has(pid):
				errors.append("duplicate weapon " + slot + " part id: " + pid)
				continue
			seen[pid] = true
			var name := _placeholder(entry.get("name", null), "weapon " + slot + " part name")
			var mods := _mods(entry.get("mods", null), "weapon " + slot + " part " + pid)
			var tid := String(entry.get("trait", ""))
			if not tid.is_empty() and not traits_by_id.has(tid):
				errors.append("weapon " + slot + " part has an unknown trait: " + pid)
			parts_by_slot[slot][pid] = {"id": pid, "name": name, "mods": mods, "trait": tid}
			part_order[slot].append(pid)
		if part_order[slot].is_empty():
			errors.append("weapon parts " + slot + " has no valid part")


func _load_materials(raw: Variant) -> void:
	if typeof(raw) != TYPE_ARRAY or (raw as Array).is_empty() or (raw as Array).size() > MAX_OPTIONS:
		errors.append("weapons materials must be a non-empty list of up to " + str(MAX_OPTIONS))
		return
	var seen: Dictionary = {}
	for raw_entry: Variant in raw:
		if typeof(raw_entry) != TYPE_DICTIONARY:
			errors.append("a forge material is not an object")
			continue
		var entry: Dictionary = raw_entry
		var mid := _id(entry.get("id", null), "forge material")
		if mid.is_empty():
			continue
		if seen.has(mid):
			errors.append("duplicate forge material id: " + mid)
			continue
		seen[mid] = true
		var name := _placeholder(entry.get("name", null), "forge material name")
		if not _int_in_range(entry.get("quality", null), 0, 100):
			errors.append("forge material quality is out of range: " + mid)
			continue
		var mods := _mods(entry.get("mods", null), "forge material " + mid)
		materials_by_id[mid] = {
			"id": mid,
			"name": name,
			"quality": int(entry.get("quality", 0)),
			"mods": mods,
		}
		material_order.append(mid)
	if material_order.is_empty():
		errors.append("weapons materials has no valid material")


func _load_process(
	raw: Variant, target: Dictionary, order: Array, label: String
) -> void:
	if typeof(raw) != TYPE_ARRAY or (raw as Array).is_empty() or (raw as Array).size() > MAX_OPTIONS:
		errors.append("weapons " + label + " list must be non-empty and up to " + str(MAX_OPTIONS))
		return
	var seen: Dictionary = {}
	for raw_entry: Variant in raw:
		if typeof(raw_entry) != TYPE_DICTIONARY:
			errors.append("a forge " + label + " is not an object")
			continue
		var entry: Dictionary = raw_entry
		var pid := _id(entry.get("id", null), "forge " + label)
		if pid.is_empty():
			continue
		if seen.has(pid):
			errors.append("duplicate forge " + label + " id: " + pid)
			continue
		seen[pid] = true
		var name := _placeholder(entry.get("name", null), "forge " + label + " name")
		var mods := _mods(entry.get("mods", null), "forge " + label + " " + pid)
		target[pid] = {"id": pid, "name": name, "mods": mods}
		order.append(pid)
	if order.is_empty():
		errors.append("weapons " + label + " list has no valid entry")


func _load_craft_quality(raw: Variant) -> void:
	if typeof(raw) != TYPE_DICTIONARY:
		errors.append("weapons craft_quality must be an object")
		return
	var data: Dictionary = raw
	_check_keys(data, CRAFT_KEYS, "weapons craft_quality")
	if not _int_in_range(data.get("min", null), 0, 10) or not _int_in_range(data.get("max", null), 0, 10):
		errors.append("weapons craft_quality min and max must be whole numbers from 0 to 10")
		return
	craft_min = int(data.get("min", 0))
	craft_max = int(data.get("max", 0))
	if craft_min > craft_max:
		errors.append("weapons craft_quality min is above max")
	craft_mods = _mods(data.get("per_point", null), "weapons craft_quality per_point")


func _load_designs(raw: Variant, known_discoveries: Array) -> void:
	if typeof(raw) != TYPE_ARRAY or (raw as Array).is_empty() or (raw as Array).size() > MAX_DESIGNS:
		errors.append("weapons designs must be a non-empty list of up to " + str(MAX_DESIGNS))
		return
	var seen: Dictionary = {}
	for raw_entry: Variant in raw:
		if typeof(raw_entry) != TYPE_DICTIONARY:
			errors.append("a weapon design is not an object")
			continue
		var entry: Dictionary = raw_entry
		_check_keys(entry, DESIGN_KEYS, "weapon design")
		var did := _id(entry.get("id", null), "weapon design")
		if did.is_empty():
			continue
		if seen.has(did):
			errors.append("duplicate weapon design id: " + did)
			continue
		seen[did] = true
		var name := _placeholder(entry.get("name", null), "weapon design name")
		var description := _placeholder(entry.get("description", null), "weapon design description")
		var requires := ""
		if typeof(entry.get("requires_discovery", null)) != TYPE_STRING:
			errors.append("weapon design requires_discovery must be a string: " + did)
		else:
			requires = String(entry.get("requires_discovery", "")).strip_edges()
			if not requires.is_empty() and not known_discoveries.has(requires):
				errors.append("weapon design needs an unknown discovery: " + did + " " + requires)
		var base := _mods(entry.get("base", null), "weapon design " + did)
		designs_by_id[did] = {
			"id": did,
			"name": name,
			"description": description,
			"requires_discovery": requires,
			"base": base,
		}
		design_order.append(did)
	if design_order.is_empty():
		errors.append("weapons designs has no valid design")


func _load_starting_materials(raw: Variant) -> void:
	if typeof(raw) != TYPE_DICTIONARY:
		errors.append("weapons starting_materials must be an object")
		return
	var data: Dictionary = raw
	for raw_key: Variant in data:
		var mid := String(raw_key)
		if not materials_by_id.has(mid):
			errors.append("starting_materials has an unknown material: " + mid)
			continue
		if not _int_in_range(data[raw_key], 0, 1000000):
			errors.append("starting_materials count is out of range: " + mid)
			continue
		starting_materials[mid] = int(data[raw_key])


func _load_roll(raw: Variant) -> void:
	if typeof(raw) != TYPE_DICTIONARY:
		errors.append("weapons roll must be an object")
		return
	var data: Dictionary = raw
	_check_keys(data, ROLL_KEYS, "weapons roll")
	if not _int_in_range(data.get("die", null), 1, 1000):
		errors.append("weapons roll die must be a whole number from 1 to 1000")
	if not _int_in_range(data.get("base_chance", null), 0, 1000):
		errors.append("weapons roll base_chance is out of range")
	for key: String in ["skill_per_level", "quality_per_point"]:
		if not _int_in_range(data.get(key, null), 0, 1000):
			errors.append("weapons roll " + key + " is out of range")
	if not _int_in_range(data.get("min_chance", null), 0, 1000):
		errors.append("weapons roll min_chance is out of range")
	if not _int_in_range(data.get("max_chance", null), 0, 1000):
		errors.append("weapons roll max_chance is out of range")
	if (
		_whole(data.get("min_chance", null))
		and _whole(data.get("max_chance", null))
		and int(data.get("min_chance", 0)) > int(data.get("max_chance", 0))
	):
		errors.append("weapons roll min_chance is above max_chance")
	if not _int_in_range(data.get("waste_reserve", null), 0, 100):
		errors.append("weapons roll waste_reserve is out of range")
	_mods(data.get("poor", null), "weapons roll poor")


func _load_hardening(raw: Variant) -> void:
	if typeof(raw) != TYPE_DICTIONARY:
		errors.append("weapons hardening must be an object")
		return
	var data: Dictionary = raw
	_check_keys(data, HARDENING_KEYS, "weapons hardening")
	if not _int_in_range(data.get("max_steps", null), 0, 20):
		errors.append("weapons hardening max_steps must be a whole number from 0 to 20")
	var per_step := _mods(data.get("per_step", null), "weapons hardening per_step")
	if (
		int(per_step.get("edge", 0)) <= 0
		or int(per_step.get("wear", 0)) <= 0
		or int(per_step.get("poise", 0)) <= 0
	):
		errors.append("weapons hardening must raise edge, wear and poise")
	if int(per_step.get("speed", 0)) >= 0 and int(per_step.get("repair_need", 0)) <= 0:
		errors.append("weapons hardening must take back speed or ease of repair")


func _load_enhance(raw: Variant) -> void:
	if typeof(raw) != TYPE_DICTIONARY:
		errors.append("weapons enhance must be an object")
		return
	var data: Dictionary = raw
	_check_keys(data, ENHANCE_KEYS, "weapons enhance")
	if typeof(data.get("material", null)) != TYPE_STRING or not materials_by_id.has(String(data.get("material", ""))):
		errors.append("weapons enhance material is not a known material")
	if not _int_in_range(data.get("units", null), 1, 1000):
		errors.append("weapons enhance units must be a whole number from 1 to 1000")
	var raw_time: Variant = data.get("time_seconds", null)
	if typeof(raw_time) != TYPE_INT and typeof(raw_time) != TYPE_FLOAT:
		errors.append("weapons enhance time_seconds must be a number")
	elif not is_finite(float(raw_time)) or float(raw_time) < 0.0 or float(raw_time) > 86400.0:
		errors.append("weapons enhance time_seconds is out of range")
	for key: String in ["chance_base", "skill_per_level", "quality_per_point", "chance_min", "chance_max"]:
		if not _int_in_range(data.get(key, null), 0, 1000):
			errors.append("weapons enhance " + key + " is out of range")
	if (
		_whole(data.get("chance_min", null))
		and _whole(data.get("chance_max", null))
		and int(data.get("chance_min", 0)) > int(data.get("chance_max", 0))
	):
		errors.append("weapons enhance chance_min is above chance_max")
	if not _int_in_range(data.get("stat_gain", null), 1, 100):
		errors.append("weapons enhance stat_gain must be a whole number from 1 to 100")
	var choices: Variant = data.get("stat_choices", null)
	if typeof(choices) != TYPE_ARRAY or (choices as Array).is_empty():
		errors.append("weapons enhance stat_choices must be a non-empty list")
	else:
		for raw_stat: Variant in choices:
			if typeof(raw_stat) != TYPE_STRING or not STAT_KEYS.has(String(raw_stat)):
				errors.append("weapons enhance stat_choices has an unknown stat")
	for key: String in ["failure_damage", "failure_repair_need", "failure_wear"]:
		if not _int_in_range(data.get(key, null), 0, 1000):
			errors.append("weapons enhance " + key + " is out of range")
	if not _int_in_range(data.get("trait_limit", null), 1, 8):
		errors.append("weapons enhance trait_limit must be a whole number from 1 to 8")


func _load_gun_rule(raw: Variant) -> void:
	if typeof(raw) != TYPE_DICTIONARY:
		errors.append("weapons gun_rule must be an object")
		return
	var data: Dictionary = raw
	_check_keys(data, GUN_RULE_KEYS, "weapons gun_rule")
	var refusal := _placeholder(data.get("open_carry_refusal", null), "gun open carry refusal")
	if refusal.is_empty():
		errors.append("weapons gun_rule needs a refusal line")
	if not _int_in_range(data.get("rare_roll", null), 1, 1000):
		errors.append("weapons gun_rule rare_roll is out of range")
	var raw_allowed: Variant = data.get("allowed_owner_paths", null)
	if typeof(raw_allowed) != TYPE_ARRAY or (raw_allowed as Array).is_empty():
		errors.append("weapons gun_rule allowed_owner_paths must be a non-empty list")
	var allowed: Array = []
	if typeof(raw_allowed) == TYPE_ARRAY:
		for raw_path: Variant in raw_allowed:
			if typeof(raw_path) != TYPE_STRING:
				errors.append("gun_rule allowed path is not a string")
				continue
			allowed.append(String(raw_path))
	var raw_paths: Variant = data.get("paths", null)
	if typeof(raw_paths) != TYPE_DICTIONARY or (raw_paths as Dictionary).is_empty():
		errors.append("weapons gun_rule paths must be a non-empty object")
	else:
		var paths: Dictionary = raw_paths
		for raw_path: Variant in allowed:
			if not paths.has(String(raw_path)):
				errors.append("gun_rule allowed path has no definition: " + String(raw_path))
		for raw_path: Variant in paths:
			var path_id := String(raw_path)
			if not allowed.has(path_id):
				errors.append("gun_rule path is not in allowed_owner_paths: " + path_id)
			if typeof(paths[raw_path]) != TYPE_DICTIONARY:
				errors.append("gun_rule path is not an object: " + path_id)
				continue
			var path: Dictionary = paths[raw_path]
			_placeholder(path.get("name", null), "gun path name " + path_id)
			if typeof(path.get("kind", null)) != TYPE_STRING or String(path.get("kind", "")).is_empty():
				errors.append("gun_rule path needs a kind: " + path_id)
			if not _int_in_range(path.get("chance", null), 1, 1000):
				errors.append("gun_rule path chance is out of range: " + path_id)
			if path.has("min_rank") and not _int_in_range(path.get("min_rank", null), 0, 1000):
				errors.append("gun_rule path min_rank is out of range: " + path_id)
			if path.has("min_level") and not _int_in_range(path.get("min_level", null), 0, 1000):
				errors.append("gun_rule path min_level is out of range: " + path_id)
			if path.has("few") and typeof(path.get("few", null)) != TYPE_BOOL:
				errors.append("gun_rule path few must be true or false: " + path_id)
			if _whole(path.get("chance", null)) and _whole(data.get("rare_roll", null)):
				if int(path.get("chance", 0)) > int(data.get("rare_roll", 1)):
					errors.append("gun_rule path chance is above rare_roll: " + path_id)
	var raw_designs: Variant = data.get("designs", null)
	if typeof(raw_designs) != TYPE_ARRAY or (raw_designs as Array).is_empty():
		errors.append("weapons gun_rule designs must be a non-empty list")
		return
	for raw_entry: Variant in raw_designs:
		if typeof(raw_entry) != TYPE_DICTIONARY:
			errors.append("a gun design is not an object")
			continue
		var entry: Dictionary = raw_entry
		_check_keys(entry, GUN_DESIGN_KEYS, "gun design")
		var gid := _id(entry.get("id", null), "gun design")
		if gid.is_empty():
			continue
		if gun_designs_by_id.has(gid) or designs_by_id.has(gid):
			errors.append("duplicate gun design id: " + gid)
			continue
		var name := _placeholder(entry.get("name", null), "gun design name")
		var description := _placeholder(entry.get("description", null), "gun design description")
		var trait_id := String(entry.get("trait", ""))
		if not trait_id.is_empty() and not traits_by_id.has(trait_id):
			errors.append("gun design has an unknown trait: " + gid)
		var mods := _mods(entry.get("mods", null), "gun design " + gid)
		gun_designs_by_id[gid] = {
			"id": gid,
			"name": name,
			"description": description,
			"trait": trait_id,
			"mods": mods,
		}
		gun_design_order.append(gid)
	if gun_design_order.is_empty():
		errors.append("weapons gun_rule has no valid gun design")


func set_seed(value: int) -> void:
	rng.seed = value
	seeded = true


static func display_name(raw: String) -> String:
	var text := raw.strip_edges()
	if text.begins_with("PLACEHOLDER:"):
		text = text.substr("PLACEHOLDER:".length()).strip_edges()
	return text


## The number of distinct forgeable builds from the data, before records. A build
## is one design, one part in each slot, one material for each part, one heat,
## one quench, one hardening count, a set of maker marks and a forge quality.
func combination_breakdown() -> Dictionary:
	var marks_n := mark_order.size()
	var marks_sets := _combinations(marks_n, mark_pick)
	var heads := (part_order.get("head", []) as Array).size()
	var guards := (part_order.get("guard", []) as Array).size()
	var grips := (part_order.get("grip", []) as Array).size()
	var mats := material_order.size()
	var material_triples := mats * mats * mats
	var heats := heat_order.size()
	var quenches := quench_order.size()
	var harden_values := 0
	if typeof(config.get("hardening", null)) == TYPE_DICTIONARY:
		harden_values = maxi(0, int((config.get("hardening", {}) as Dictionary).get("max_steps", 0))) + 1
	var qualities := maxi(0, craft_max - craft_min + 1)
	var forge_designs := design_order.size()
	var total := (
		forge_designs
		* heads
		* guards
		* grips
		* material_triples
		* heats
		* quenches
		* harden_values
		* marks_sets
		* qualities
	)
	var gun_total := gun_design_order.size() * marks_sets
	return {
		"designs": forge_designs,
		"heads": heads,
		"guards": guards,
		"grips": grips,
		"materials_per_part": mats,
		"material_triples": material_triples,
		"heats": heats,
		"quenches": quenches,
		"hardening_steps": harden_values,
		"mark_sets": marks_sets,
		"forge_qualities": qualities,
		"forgeable_builds": total,
		"gun_builds": gun_total,
		"total_builds": total + gun_total,
	}


func combination_count() -> int:
	return int(combination_breakdown().get("forgeable_builds", 0))


func _combinations(n: int, k: int) -> int:
	if k < 0 or k > n:
		return 0
	var kk := mini(k, n - k)
	var out := 1
	for i in kk:
		out = out * (n - i) / (i + 1)
	return out


func _new_state() -> Dictionary:
	var mats: Dictionary = {}
	for mid: String in starting_materials:
		var count := int(starting_materials[mid])
		if count > 0:
			mats[mid] = count
	return {
		"list": [],
		"skill": {"uses": 0, "level": 1},
		"materials": mats,
		"next_serial": 1,
		"carried": "",
		"concealed": false,
		"ready_at": 0.0,
	}


## Returns the character's weapon state in one clean shape. A fresh character
## gets the starting materials from the data. Saved weapon records are checked
## and their derived stats and traits are rebuilt from the build and the roll.
func ensure_state(character: Dictionary) -> Dictionary:
	var raw: Variant = character.get(STATE_FIELD, null)
	var state: Dictionary = {}
	if typeof(raw) == TYPE_DICTIONARY:
		state = (raw as Dictionary).duplicate(true)
	else:
		state = _new_state()
	var records: Array = []
	var raw_list: Variant = state.get("list", [])
	if typeof(raw_list) == TYPE_ARRAY:
		for raw_rec: Variant in raw_list:
			if typeof(raw_rec) != TYPE_DICTIONARY:
				continue
			var record := normalize_record(raw_rec)
			if not record.is_empty():
				records.append(record)
	state["list"] = records
	var raw_skill: Variant = state.get("skill", {})
	var skill_data: Dictionary = raw_skill if typeof(raw_skill) == TYPE_DICTIONARY else {}
	var uses := maxi(0, int(skill_data.get("uses", 0)))
	var info := RpgSkills.level_and_bonus(uses, RpgSkills.load_rules())
	state["skill"] = {"uses": uses, "level": int(info.get("level", 1))}
	var raw_mats: Variant = state.get("materials", null)
	if typeof(raw_mats) == TYPE_DICTIONARY:
		var clean_mats: Dictionary = {}
		for raw_mid: Variant in raw_mats:
			var mid := String(raw_mid)
			if not materials_by_id.has(mid):
				continue
			var count := maxi(0, int(raw_mats[raw_mid]))
			if count > 0:
				clean_mats[mid] = count
		state["materials"] = clean_mats
	else:
		state["materials"] = _new_state()["materials"]
	var max_serial := 0
	for raw_rec: Variant in records:
		max_serial = maxi(max_serial, int((raw_rec as Dictionary).get("serial", 0)))
	state["next_serial"] = maxi(maxi(1, int(state.get("next_serial", 1))), max_serial + 1)
	state["ready_at"] = maxf(0.0, float(state.get("ready_at", 0.0)))
	var carried := String(state.get("carried", ""))
	if not carried.is_empty() and record_of_state(state, carried).is_empty():
		carried = ""
	state["carried"] = carried
	state["concealed"] = bool(state.get("concealed", false))
	character[STATE_FIELD] = state
	return state


func state_of(character: Dictionary) -> Dictionary:
	return ensure_state(character)


func add_materials(character: Dictionary, counts: Dictionary) -> void:
	var state := ensure_state(character)
	var mats: Dictionary = state.get("materials", {})
	for raw_mid: Variant in counts:
		var mid := String(raw_mid)
		if not materials_by_id.has(mid):
			continue
		var after := maxi(0, int(mats.get(mid, 0)) + int(counts[raw_mid]))
		if after > 0:
			mats[mid] = after
	state["materials"] = mats


func _new_enhance() -> Dictionary:
	return ENHANCE_DEFAULT.duplicate(true)


func normalize_record(raw: Dictionary) -> Dictionary:
	var record: Dictionary = raw.duplicate(true)
	var kind := String(record.get("kind", "melee"))
	if kind != "melee" and kind != "gun":
		return {}
	var design_id := String(record.get("design", ""))
	if kind == "gun":
		if not gun_designs_by_id.has(design_id):
			return {}
		record["kind"] = "gun"
		record["design"] = design_id
		record["parts"] = {}
		record["materials"] = {}
		record["process"] = {}
		record["hardening"] = 0
	else:
		if not designs_by_id.has(design_id):
			return {}
		record["kind"] = "melee"
		record["design"] = design_id
		var raw_parts: Variant = record.get("parts", {})
		var parts_data: Dictionary = raw_parts if typeof(raw_parts) == TYPE_DICTIONARY else {}
		var clean_parts: Dictionary = {}
		for slot: String in PART_SLOTS:
			var pid := String(parts_data.get(slot, ""))
			if not (parts_by_slot[slot] as Dictionary).has(pid):
				return {}
			clean_parts[slot] = pid
		record["parts"] = clean_parts
		var raw_materials: Variant = record.get("materials", {})
		var mats_data: Dictionary = raw_materials if typeof(raw_materials) == TYPE_DICTIONARY else {}
		var clean_mats: Dictionary = {}
		for slot: String in PART_SLOTS:
			var mid := String(mats_data.get(slot, ""))
			if not materials_by_id.has(mid):
				return {}
			clean_mats[slot] = mid
		record["materials"] = clean_mats
		var raw_process: Variant = record.get("process", {})
		var process_data: Dictionary = raw_process if typeof(raw_process) == TYPE_DICTIONARY else {}
		var heat := String(process_data.get("heat", ""))
		var quench := String(process_data.get("quench", ""))
		if not heats_by_id.has(heat) or not quenches_by_id.has(quench):
			return {}
		record["process"] = {"heat": heat, "quench": quench}
		var max_steps := int((config.get("hardening", {}) as Dictionary).get("max_steps", 0))
		record["hardening"] = clampi(int(record.get("hardening", 0)), 0, max_steps)
	var raw_marks: Variant = record.get("marks", [])
	var marks: Array = []
	if typeof(raw_marks) == TYPE_ARRAY:
		for raw_mid: Variant in raw_marks:
			var mid := String(raw_mid)
			if marks_by_id.has(mid) and not marks.has(mid):
				marks.append(mid)
	if marks.is_empty() or marks.size() > mark_pick:
		return {}
	marks.sort()
	record["marks"] = marks
	record["craft_quality"] = clampi(int(record.get("craft_quality", craft_min)), craft_min, craft_max)
	var raw_roll: Variant = record.get("roll", {})
	var roll_data: Dictionary = raw_roll if typeof(raw_roll) == TYPE_DICTIONARY else {}
	var outcome := String(roll_data.get("outcome", "good"))
	if outcome != "good" and outcome != "poor":
		outcome = "good"
	record["roll"] = {
		"outcome": outcome,
		"die": int(roll_data.get("die", 0)),
		"chance": int(roll_data.get("chance", 0)),
		"wasted": maxi(0, int(roll_data.get("wasted", 0))),
	}
	var raw_enhance: Variant = record.get("enhance", {})
	var enhance_data: Dictionary = raw_enhance if typeof(raw_enhance) == TYPE_DICTIONARY else {}
	var clean_enhance := _new_enhance()
	var raw_bonus: Variant = enhance_data.get("bonus", {})
	if typeof(raw_bonus) == TYPE_DICTIONARY:
		var bonus: Dictionary = {}
		for raw_stat: Variant in raw_bonus:
			if STAT_KEYS.has(String(raw_stat)) and int(raw_bonus[raw_stat]) != 0:
				bonus[String(raw_stat)] = int(raw_bonus[raw_stat])
		clean_enhance["bonus"] = bonus
	var raw_extra_traits: Variant = enhance_data.get("traits", [])
	if typeof(raw_extra_traits) == TYPE_ARRAY:
		var extra_traits: Array = []
		for raw_tid: Variant in raw_extra_traits:
			var tid := String(raw_tid)
			if traits_by_id.has(tid) and not extra_traits.has(tid):
				extra_traits.append(tid)
		clean_enhance["traits"] = extra_traits
	for key: String in ["damage", "repair_extra", "wear_loss", "failed", "succeeded", "attempts"]:
		clean_enhance[key] = maxi(0, int(enhance_data.get(key, 0)))
	record["enhance"] = clean_enhance
	var raw_source: Variant = record.get("source", {})
	var source_data: Dictionary = raw_source if typeof(raw_source) == TYPE_DICTIONARY else {}
	record["source"] = source_data.duplicate(true)
	record["serial"] = maxi(1, int(record.get("serial", 1)))
	record["id"] = String(record.get("id", "wpn-" + str(int(record.get("serial", 1)))))
	refresh_record(record)
	return record


func refresh_record(record: Dictionary) -> void:
	var traits := derive_traits(record)
	record["traits"] = traits
	record["stats"] = derive_stats(record, traits)
	record["build_key"] = build_key(record)
	var names: Array = []
	for raw_tid: Variant in traits:
		names.append(String((traits_by_id.get(String(raw_tid), {}) as Dictionary).get("name", String(raw_tid))))
	record["trait_names"] = names


func derive_traits(record: Dictionary) -> Array:
	var out: Array = []
	var kind := String(record.get("kind", "melee"))
	if kind == "gun":
		var gd: Dictionary = gun_designs_by_id.get(String(record.get("design", "")), {})
		var gt := String(gd.get("trait", ""))
		if traits_by_id.has(gt) and out.size() < trait_limit:
			out.append(gt)
	else:
		var raw_parts: Variant = record.get("parts", {})
		var parts_data: Dictionary = raw_parts if typeof(raw_parts) == TYPE_DICTIONARY else {}
		for slot: String in PART_SLOTS:
			var pid := String(parts_data.get(slot, ""))
			var option: Dictionary = (parts_by_slot[slot] as Dictionary).get(pid, {})
			var tid := String(option.get("trait", ""))
			if (
				not tid.is_empty()
				and traits_by_id.has(tid)
				and not out.has(tid)
				and out.size() < trait_limit
			):
				out.append(tid)
	_add_roll_trait(record, out)
	var raw_enhance: Variant = record.get("enhance", {})
	if typeof(raw_enhance) == TYPE_DICTIONARY:
		var raw_extra: Variant = (raw_enhance as Dictionary).get("traits", [])
		if typeof(raw_extra) == TYPE_ARRAY:
			for raw_tid: Variant in raw_extra:
				var tid := String(raw_tid)
				if traits_by_id.has(tid) and not out.has(tid) and out.size() < trait_limit:
					out.append(tid)
	return out


func _add_roll_trait(record: Dictionary, out: Array) -> void:
	if out.size() >= trait_limit:
		return
	var pool: Array = []
	for tid: String in trait_order:
		if not out.has(tid):
			pool.append(tid)
	if pool.is_empty():
		return
	var raw_roll: Variant = record.get("roll", {})
	var roll_data: Dictionary = raw_roll if typeof(raw_roll) == TYPE_DICTIONARY else {}
	var die := int(roll_data.get("die", 0))
	var mark_sum := 0
	var raw_marks: Variant = record.get("marks", [])
	if typeof(raw_marks) == TYPE_ARRAY:
		for raw_mid: Variant in raw_marks:
			mark_sum += maxi(0, mark_order.find(String(raw_mid))) + 1
	var index := absi(die + int(record.get("craft_quality", 0)) * 7 + mark_sum * 3) % pool.size()
	out.append(pool[index])


func derive_stats(record: Dictionary, traits: Array = []) -> Dictionary:
	var stats: Dictionary = {}
	for key: String in STAT_KEYS:
		stats[key] = int(base_stats.get(key, 0))
	var kind := String(record.get("kind", "melee"))
	var raw_enhance: Variant = record.get("enhance", {})
	var enhance_data: Dictionary = raw_enhance if typeof(raw_enhance) == TYPE_DICTIONARY else {}
	if kind == "gun":
		var gd: Dictionary = gun_designs_by_id.get(String(record.get("design", "")), {})
		_add_mods(stats, gd.get("mods", {}))
	else:
		var design: Dictionary = designs_by_id.get(String(record.get("design", "")), {})
		_add_mods(stats, design.get("base", {}))
		var raw_parts: Variant = record.get("parts", {})
		var parts_data: Dictionary = raw_parts if typeof(raw_parts) == TYPE_DICTIONARY else {}
		var raw_mats: Variant = record.get("materials", {})
		var mats_data: Dictionary = raw_mats if typeof(raw_mats) == TYPE_DICTIONARY else {}
		for slot: String in PART_SLOTS:
			var option: Dictionary = (parts_by_slot[slot] as Dictionary).get(String(parts_data.get(slot, "")), {})
			_add_mods(stats, option.get("mods", {}))
			var material: Dictionary = materials_by_id.get(String(mats_data.get(slot, "")), {})
			_add_mods(stats, material.get("mods", {}))
		var raw_process: Variant = record.get("process", {})
		var process_data: Dictionary = raw_process if typeof(raw_process) == TYPE_DICTIONARY else {}
		_add_mods(stats, (heats_by_id.get(String(process_data.get("heat", "")), {}) as Dictionary).get("mods", {}))
		_add_mods(stats, (quenches_by_id.get(String(process_data.get("quench", "")), {}) as Dictionary).get("mods", {}))
		var raw_roll: Variant = record.get("roll", {})
		var roll_data: Dictionary = raw_roll if typeof(raw_roll) == TYPE_DICTIONARY else {}
		if String(roll_data.get("outcome", "good")) == "poor":
			_add_mods(stats, (config.get("roll", {}) as Dictionary).get("poor", {}))
		var per_step: Dictionary = (config.get("hardening", {}) as Dictionary).get("per_step", {})
		_add_mods(stats, per_step, int(record.get("hardening", 0)))
	var raw_marks: Variant = record.get("marks", [])
	if typeof(raw_marks) == TYPE_ARRAY:
		for raw_mid: Variant in raw_marks:
			var mark: Dictionary = marks_by_id.get(String(raw_mid), {})
			_add_mods(stats, mark.get("mods", {}))
	_add_mods(stats, craft_mods, int(record.get("craft_quality", 0)))
	for raw_tid: Variant in traits:
		var trait_def: Dictionary = traits_by_id.get(String(raw_tid), {})
		_add_mods(stats, trait_def.get("mods", {}))
	var raw_bonus: Variant = enhance_data.get("bonus", {})
	if typeof(raw_bonus) == TYPE_DICTIONARY:
		_add_mods(stats, raw_bonus)
	stats["repair_need"] = int(stats.get("repair_need", 0)) + int(enhance_data.get("repair_extra", 0))
	stats["wear"] = int(stats.get("wear", 0)) - int(enhance_data.get("wear_loss", 0))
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


func build_key(record: Dictionary) -> String:
	var marks: Array = (record.get("marks", []) as Array).duplicate() if typeof(record.get("marks", [])) == TYPE_ARRAY else []
	marks.sort()
	var kind := String(record.get("kind", "melee"))
	var design := String(record.get("design", ""))
	if kind == "gun":
		return "%s|%s|%s|%d" % [kind, design, ",".join(PackedStringArray(marks)), int(record.get("craft_quality", 0))]
	var raw_parts: Variant = record.get("parts", {})
	var parts_data: Dictionary = raw_parts if typeof(raw_parts) == TYPE_DICTIONARY else {}
	var raw_mats: Variant = record.get("materials", {})
	var mats_data: Dictionary = raw_mats if typeof(raw_mats) == TYPE_DICTIONARY else {}
	var raw_process: Variant = record.get("process", {})
	var process_data: Dictionary = raw_process if typeof(raw_process) == TYPE_DICTIONARY else {}
	return "%s|%s|%s,%s,%s|%s,%s,%s|%s,%s|%d|%s|%d" % [
		kind,
		design,
		String(parts_data.get("head", "")),
		String(parts_data.get("guard", "")),
		String(parts_data.get("grip", "")),
		String(mats_data.get("head", "")),
		String(mats_data.get("guard", "")),
		String(mats_data.get("grip", "")),
		String(process_data.get("heat", "")),
		String(process_data.get("quench", "")),
		int(record.get("hardening", 0)),
		",".join(PackedStringArray(marks)),
		int(record.get("craft_quality", 0)),
	]


func record_of_state(state: Dictionary, weapon_id: String) -> Dictionary:
	for raw: Variant in state.get("list", []):
		var record: Dictionary = raw
		if String(record.get("id", "")) == weapon_id:
			return record
	return {}


func record_of(character: Dictionary, weapon_id: String) -> Dictionary:
	var state := ensure_state(character)
	return record_of_state(state, weapon_id)


func _design_unlocked(character: Dictionary, design_id: String) -> bool:
	var design: Dictionary = designs_by_id.get(design_id, {})
	if design.is_empty():
		return false
	var requires := String(design.get("requires_discovery", ""))
	if requires.is_empty():
		return true
	var rows: Dictionary = Discoveries.state_of(character)
	var row: Dictionary = rows.get(requires, {}) if typeof(rows.get(requires, {})) == TYPE_DICTIONARY else {}
	return bool(row.get("seen", false))


func _bump_skill(state: Dictionary) -> Dictionary:
	var raw: Dictionary = state.get("skill", {}) if typeof(state.get("skill", {})) == TYPE_DICTIONARY else {}
	var before := int(raw.get("level", 1))
	var uses := maxi(0, int(raw.get("uses", 0))) + 1
	var info := RpgSkills.level_and_bonus(uses, RpgSkills.load_rules())
	var level := int(info.get("level", 1))
	state["skill"] = {"uses": uses, "level": level}
	return {
		"uses": uses,
		"level": level,
		"bonus": int(info.get("bonus", 0)),
		"next_at": int(info.get("next_at", 0)),
		"to_next": int(info.get("to_next", 0)),
		"level_up": level > before,
	}


func _material_counts(materials: Dictionary) -> Dictionary:
	var counts: Dictionary = {}
	for slot: String in PART_SLOTS:
		var mid := String(materials.get(slot, ""))
		counts[mid] = int(counts.get(mid, 0)) + 1
	return counts


func _has_materials(state: Dictionary, needed: Dictionary) -> bool:
	var mats: Dictionary = state.get("materials", {}) if typeof(state.get("materials", {})) == TYPE_DICTIONARY else {}
	for raw_mid: Variant in needed:
		if int(mats.get(String(raw_mid), 0)) < int(needed[raw_mid]):
			return false
	return true


func _spend_materials(state: Dictionary, needed: Dictionary) -> void:
	var mats: Dictionary = state.get("materials", {}) if typeof(state.get("materials", {})) == TYPE_DICTIONARY else {}
	for raw_mid: Variant in needed:
		var mid := String(raw_mid)
		var after := int(mats.get(mid, 0)) - int(needed[raw_mid])
		if after > 0:
			mats[mid] = after
		else:
			mats.erase(mid)
	state["materials"] = mats


func _refund_material(state: Dictionary, material_id: String, units: int) -> void:
	if units <= 0:
		return
	var mats: Dictionary = state.get("materials", {}) if typeof(state.get("materials", {})) == TYPE_DICTIONARY else {}
	mats[material_id] = int(mats.get(material_id, 0)) + units
	state["materials"] = mats


func _pick_marks() -> Array:
	var pool: Array = mark_order.duplicate()
	var picked: Array = []
	for _i in mark_pick:
		if pool.is_empty():
			break
		var index := rng.randi_range(0, pool.size() - 1)
		picked.append(String(pool[index]))
		pool.remove_at(index)
	picked.sort()
	return picked


func _existing_has_build(state: Dictionary, key: String) -> bool:
	for raw: Variant in state.get("list", []):
		if String((raw as Dictionary).get("build_key", "")) == key:
			return true
	return false


func _parse_make_payload(payload: Dictionary) -> Dictionary:
	var allowed := ["design", "parts", "materials", "heat", "quench"]
	for raw_key: Variant in payload:
		if not allowed.has(String(raw_key)):
			return {"ok": false, "line": SERVER_OWNS_LINE}
	for key: String in allowed:
		if not payload.has(key):
			return {"ok": false, "line": SERVER_OWNS_LINE}
	for key: String in ["design", "heat", "quench"]:
		if typeof(payload.get(key, null)) != TYPE_STRING:
			return {"ok": false, "line": SERVER_OWNS_LINE}
	var design_id := String(payload.get("design", "")).strip_edges()
	if design_id.is_empty():
		return {"ok": false, "line": BAD_DESIGN_LINE}
	if gun_designs_by_id.has(design_id):
		return {"ok": false, "line": GUN_NOT_FORGED_LINE}
	if not designs_by_id.has(design_id):
		return {"ok": false, "line": BAD_DESIGN_LINE}
	var raw_parts: Variant = payload.get("parts", null)
	if typeof(raw_parts) != TYPE_DICTIONARY or (raw_parts as Dictionary).size() != PART_SLOTS.size():
		return {"ok": false, "line": SERVER_OWNS_LINE}
	var parts_data: Dictionary = raw_parts
	var parts: Dictionary = {}
	for slot: String in PART_SLOTS:
		if not parts_data.has(slot) or typeof(parts_data[slot]) != TYPE_STRING:
			return {"ok": false, "line": SERVER_OWNS_LINE}
		var pid := String(parts_data[slot]).strip_edges()
		if not (parts_by_slot[slot] as Dictionary).has(pid):
			return {"ok": false, "line": BAD_PART_LINE}
		parts[slot] = pid
	var raw_mats: Variant = payload.get("materials", null)
	if typeof(raw_mats) != TYPE_DICTIONARY or (raw_mats as Dictionary).size() != PART_SLOTS.size():
		return {"ok": false, "line": SERVER_OWNS_LINE}
	var mats_data: Dictionary = raw_mats
	var materials: Dictionary = {}
	for slot: String in PART_SLOTS:
		if not mats_data.has(slot) or typeof(mats_data[slot]) != TYPE_STRING:
			return {"ok": false, "line": SERVER_OWNS_LINE}
		var mid := String(mats_data[slot]).strip_edges()
		if not materials_by_id.has(mid):
			return {"ok": false, "line": BAD_MATERIAL_LINE}
		materials[slot] = mid
	var heat := String(payload.get("heat", "")).strip_edges()
	var quench := String(payload.get("quench", "")).strip_edges()
	if not heats_by_id.has(heat) or not quenches_by_id.has(quench):
		return {"ok": false, "line": BAD_PROCESS_LINE}
	return {
		"ok": true,
		"design": design_id,
		"parts": parts,
		"materials": materials,
		"heat": heat,
		"quench": quench,
	}


func _make_chance(state: Dictionary, quality_total: int) -> int:
	var roll_cfg: Dictionary = config.get("roll", {})
	var skill_raw: Dictionary = state.get("skill", {}) if typeof(state.get("skill", {})) == TYPE_DICTIONARY else {}
	var level := maxi(1, int(skill_raw.get("level", 1)))
	var chance := (
		int(roll_cfg.get("base_chance", 0))
		+ (level - 1) * int(roll_cfg.get("skill_per_level", 0))
		+ quality_total * int(roll_cfg.get("quality_per_point", 0))
	)
	return clampi(chance, int(roll_cfg.get("min_chance", 0)), int(roll_cfg.get("max_chance", 100)))


## Makes one weapon. The server validates every choice, checks the design is
## discovered, checks the forge and materials, spends the base materials plus a
## waste reserve, rolls with the smith's skill and the material quality, refunds
## the reserve on a good roll, and always produces a weapon: a poor roll keeps
## the reserve as waste and adds the poor penalty. It never destroys the attempt.
func make_weapon(character: Dictionary, payload: Dictionary, now := 0.0) -> Dictionary:
	var state := ensure_state(character)
	var parsed := _parse_make_payload(payload)
	if not bool(parsed.get("ok", false)):
		return {"ok": false, "line": String(parsed.get("line", SERVER_OWNS_LINE))}
	var design_id := String(parsed.get("design", ""))
	if not _design_unlocked(character, design_id):
		return {"ok": false, "line": DESIGN_LOCKED_LINE}
	var parts: Dictionary = parsed.get("parts", {})
	var materials: Dictionary = parsed.get("materials", {})
	var quality_total := 0
	for slot: String in PART_SLOTS:
		var mat: Dictionary = materials_by_id.get(String(materials.get(slot, "")), {})
		quality_total += int(mat.get("quality", 0))
	var roll_cfg: Dictionary = config.get("roll", {})
	var waste_reserve := maxi(0, int(roll_cfg.get("waste_reserve", 0)))
	var cost := _material_counts(materials)
	var head_material := String(materials.get("head", ""))
	cost[head_material] = int(cost.get(head_material, 0)) + waste_reserve
	if not _has_materials(state, cost):
		return {"ok": false, "line": NO_MATERIAL_LINE}
	_spend_materials(state, cost)
	var chance := _make_chance(state, quality_total)
	var die_limit := maxi(1, int(roll_cfg.get("die", 100)))
	var die := rng.randi_range(1, die_limit)
	var good := die <= chance
	var wasted := 0
	if good:
		_refund_material(state, head_material, waste_reserve)
	else:
		wasted = waste_reserve
	var outcome := "good" if good else "poor"
	var marks := _pick_marks()
	var craft_quality := rng.randi_range(craft_min, craft_max)
	var record: Dictionary = {
		"kind": "melee",
		"design": design_id,
		"parts": parts.duplicate(true),
		"materials": materials.duplicate(true),
		"process": {"heat": String(parsed.get("heat", "")), "quench": String(parsed.get("quench", ""))},
		"hardening": 0,
		"marks": marks,
		"craft_quality": craft_quality,
		"roll": {"outcome": outcome, "die": die, "chance": chance, "wasted": wasted},
		"enhance": _new_enhance(),
		"source": {"path": "forge"},
		"made_at": now,
	}
	record["build_key"] = build_key(record)
	var guard := 0
	while _existing_has_build(state, String(record["build_key"])) and guard < 256:
		marks = _pick_marks()
		craft_quality = rng.randi_range(craft_min, craft_max)
		record["marks"] = marks
		record["craft_quality"] = craft_quality
		record["build_key"] = build_key(record)
		guard += 1
	var serial := int(state.get("next_serial", 1))
	record["serial"] = serial
	record["id"] = "wpn-%06d" % serial
	state["next_serial"] = serial + 1
	refresh_record(record)
	(state["list"] as Array).append(record)
	var skill_result := _bump_skill(state)
	var design_name := display_name(String((designs_by_id.get(design_id, {}) as Dictionary).get("name", design_id)))
	var line := ""
	if good:
		line = "You forge a %s (#%s)." % [design_name, String(record["id"])]
	else:
		line = (
			"The forge roll is poor: %d material is wasted, and you still make a %s (#%s)."
			% [wasted, design_name, String(record["id"])]
		)
	return {
		"ok": true,
		"line": line,
		"weapon": record.duplicate(true),
		"outcome": outcome,
		"wasted": wasted,
		"skill": skill_result,
	}


func _enhance_chance(state: Dictionary) -> int:
	var enh: Dictionary = config.get("enhance", {})
	var skill_raw: Dictionary = state.get("skill", {}) if typeof(state.get("skill", {})) == TYPE_DICTIONARY else {}
	var level := maxi(1, int(skill_raw.get("level", 1)))
	var mat: Dictionary = materials_by_id.get(String(enh.get("material", "")), {})
	var chance := (
		int(enh.get("chance_base", 0))
		+ (level - 1) * int(enh.get("skill_per_level", 0))
		+ int(mat.get("quality", 0)) * int(enh.get("quality_per_point", 0))
	)
	return clampi(chance, int(enh.get("chance_min", 0)), int(enh.get("chance_max", 100)))


func _parse_weapon_id_payload(payload: Dictionary, extra_allowed: Array) -> Dictionary:
	var allowed := ["weapon", "id"]
	allowed.append_array(extra_allowed)
	for raw_key: Variant in payload:
		if not allowed.has(String(raw_key)):
			return {"ok": false, "line": SERVER_OWNS_LINE}
	var weapon_id := ""
	for key: String in ["weapon", "id"]:
		if payload.has(key):
			if typeof(payload[key]) != TYPE_STRING:
				return {"ok": false, "line": SERVER_OWNS_LINE}
			var value := String(payload[key]).strip_edges()
			if not weapon_id.is_empty() and value != weapon_id:
				return {"ok": false, "line": SERVER_OWNS_LINE}
			weapon_id = value
	if weapon_id.is_empty():
		return {"ok": false, "line": NO_WEAPON_LINE}
	return {"ok": true, "weapon": weapon_id}


## Enhances one weapon: spends material and time, rolls on the server, adds a
## trait or raises one chosen stat on success, or damages the weapon on failure.
## A failure never adds a trait or a stat and never beats a success.
func enhance_weapon(character: Dictionary, payload: Dictionary, now := 0.0) -> Dictionary:
	var state := ensure_state(character)
	var parsed := _parse_weapon_id_payload(payload, ["mode", "stat"])
	if not bool(parsed.get("ok", false)):
		return {"ok": false, "line": String(parsed.get("line", SERVER_OWNS_LINE))}
	var weapon_id := String(parsed.get("weapon", ""))
	var record := record_of_state(state, weapon_id)
	if record.is_empty():
		return {"ok": false, "line": NO_WEAPON_LINE}
	if String(record.get("kind", "melee")) == "gun":
		return {"ok": false, "line": GUN_NOT_FORGED_LINE}
	var enh: Dictionary = config.get("enhance", {})
	var mode := "stat"
	if payload.has("mode"):
		if typeof(payload["mode"]) != TYPE_STRING:
			return {"ok": false, "line": SERVER_OWNS_LINE}
		mode = String(payload["mode"]).strip_edges().to_lower()
	if mode != "trait" and mode != "stat":
		return {"ok": false, "line": BAD_MODE_LINE}
	var stat := ""
	if payload.has("stat"):
		if typeof(payload["stat"]) != TYPE_STRING:
			return {"ok": false, "line": SERVER_OWNS_LINE}
		stat = String(payload["stat"]).strip_edges()
	if mode == "trait" and not stat.is_empty():
		return {"ok": false, "line": BAD_STAT_LINE}
	var stat_choices: Array = enh.get("stat_choices", [])
	if mode == "stat":
		if stat.is_empty():
			stat = String(stat_choices[0]) if not stat_choices.is_empty() else "edge"
		if not stat_choices.has(stat):
			return {"ok": false, "line": BAD_STAT_LINE}
	if now < float(state.get("ready_at", 0.0)):
		return {"ok": false, "line": NOT_READY_LINE}
	var cost_mid := String(enh.get("material", ""))
	var units := maxi(1, int(enh.get("units", 1)))
	if not _has_materials(state, {cost_mid: units}):
		return {"ok": false, "line": NO_MATERIAL_LINE}
	_spend_materials(state, {cost_mid: units})
	state["ready_at"] = now + maxf(0.0, float(enh.get("time_seconds", 0.0)))
	var chance := _enhance_chance(state)
	var die_limit := maxi(1, int((config.get("roll", {}) as Dictionary).get("die", 100)))
	var die := rng.randi_range(1, die_limit)
	var success := die <= chance
	var enhance_data: Dictionary = record.get("enhance", {})
	if typeof(record.get("enhance", null)) != TYPE_DICTIONARY:
		enhance_data = _new_enhance()
	enhance_data["attempts"] = int(enhance_data.get("attempts", 0)) + 1
	var outcome := "failed"
	var added_trait := ""
	var raised_stat := ""
	if success:
		enhance_data["succeeded"] = int(enhance_data.get("succeeded", 0)) + 1
		if mode == "trait":
			var current_traits := derive_traits(record)
			var trait_cap := mini(trait_limit, int(enh.get("trait_limit", trait_limit)))
			var picked := ""
			if current_traits.size() < trait_cap:
				for tid: String in trait_order:
					if not current_traits.has(tid):
						picked = tid
						break
			if not picked.is_empty():
				var extra: Array = enhance_data.get("traits", [])
				extra.append(picked)
				enhance_data["traits"] = extra
				added_trait = picked
				outcome = "trait"
			else:
				mode = "stat"
				stat = String(stat_choices[0]) if not stat_choices.is_empty() else "edge"
		if mode == "stat":
			var bonus: Dictionary = enhance_data.get("bonus", {})
			if typeof(enhance_data.get("bonus", null)) != TYPE_DICTIONARY:
				bonus = {}
			bonus[stat] = int(bonus.get(stat, 0)) + maxi(1, int(enh.get("stat_gain", 1)))
			enhance_data["bonus"] = bonus
			raised_stat = stat
			outcome = "stat"
	else:
		enhance_data["failed"] = int(enhance_data.get("failed", 0)) + 1
		enhance_data["damage"] = int(enhance_data.get("damage", 0)) + maxi(0, int(enh.get("failure_damage", 0)))
		enhance_data["repair_extra"] = (
			int(enhance_data.get("repair_extra", 0)) + maxi(0, int(enh.get("failure_repair_need", 0)))
		)
		enhance_data["wear_loss"] = int(enhance_data.get("wear_loss", 0)) + maxi(0, int(enh.get("failure_wear", 0)))
	record["enhance"] = enhance_data
	refresh_record(record)
	var skill_result := _bump_skill(state)
	var line := ""
	if success:
		if not added_trait.is_empty():
			var tname := display_name(String((traits_by_id.get(added_trait, {}) as Dictionary).get("name", added_trait)))
			line = "The enhancement succeeds: %s gains the %s trait." % [weapon_id, tname]
		else:
			line = "The enhancement succeeds: %s raises %s." % [weapon_id, raised_stat]
	else:
		line = "The enhancement fails: %s takes damage and needs repair." % weapon_id
	return {
		"ok": true,
		"line": line,
		"weapon": record.duplicate(true),
		"outcome": outcome,
		"success": success,
		"added_trait": added_trait,
		"raised_stat": raised_stat,
		"damaged": not success,
		"skill": skill_result,
	}


## Hardens one weapon by one step. Edge, wear and poise rise; speed falls and
## repair need rises, so there is no single best build. After the data's step
## limit it refuses. Each step is one use of the smithing skill.
func harden_weapon(character: Dictionary, payload: Dictionary, _now := 0.0) -> Dictionary:
	var state := ensure_state(character)
	var parsed := _parse_weapon_id_payload(payload, [])
	if not bool(parsed.get("ok", false)):
		return {"ok": false, "line": String(parsed.get("line", SERVER_OWNS_LINE))}
	var weapon_id := String(parsed.get("weapon", ""))
	var record := record_of_state(state, weapon_id)
	if record.is_empty():
		return {"ok": false, "line": NO_WEAPON_LINE}
	if String(record.get("kind", "melee")) == "gun":
		return {"ok": false, "line": GUN_NOT_FORGED_LINE}
	var harden_cfg: Dictionary = config.get("hardening", {})
	var steps := int(record.get("hardening", 0))
	if steps >= int(harden_cfg.get("max_steps", 0)):
		return {"ok": false, "line": MAX_HARDENING_LINE}
	record["hardening"] = steps + 1
	refresh_record(record)
	var skill_result := _bump_skill(state)
	return {
		"ok": true,
		"line": "You harden %s (step %d): edge, wear and poise rise; speed falls and repair need rises." % [weapon_id, steps + 1],
		"weapon": record.duplicate(true),
		"hardening": steps + 1,
		"skill": skill_result,
	}


func carry_weapon(character: Dictionary, weapon_id: String, concealed := false) -> Dictionary:
	var state := ensure_state(character)
	var wanted := weapon_id.strip_edges()
	if wanted.is_empty() or wanted == "none":
		state["carried"] = ""
		state["concealed"] = false
		return {"ok": true, "line": CARRY_NONE_LINE, "carried": ""}
	var record := record_of_state(state, wanted)
	if record.is_empty():
		return {"ok": false, "line": NO_WEAPON_LINE}
	state["carried"] = wanted
	state["concealed"] = bool(concealed)
	var line := "You carry %s in the open." % wanted
	if bool(concealed):
		line = "You carry %s concealed." % wanted
	return {"ok": true, "line": line, "carried": wanted, "concealed": bool(concealed)}


## True when the carried weapon is an openly carried gun.
func carried_gun_open(character: Dictionary) -> bool:
	var state := ensure_state(character)
	if bool(state.get("concealed", false)):
		return false
	var carried := String(state.get("carried", ""))
	if carried.is_empty():
		return false
	var record := record_of_state(state, carried)
	return not record.is_empty() and String(record.get("kind", "melee")) == "gun"


## The guard and the law check. An openly carried gun is refused; a hidden gun
## or any forged weapon passes. Ownership does not make open carry legal.
func law_check(character: Dictionary) -> Dictionary:
	if carried_gun_open(character):
		var line := String((config.get("gun_rule", {}) as Dictionary).get("open_carry_refusal", "PLACEHOLDER: Refused."))
		return {"allowed": false, "refused": true, "line": line}
	return {"allowed": true, "refused": false, "line": LAW_PASS_LINE}


## True when this owner source may have a gun through one of the allowed paths.
## Elite needs the elite kind and rank; villain needs the villain kind and level;
## underground needs the underground kind, rank and the few flag. Common
## people, guards, shopkeepers and low sources never qualify.
func may_own_gun(path: String, source: Variant) -> bool:
	if typeof(source) != TYPE_DICTIONARY:
		return false
	var gun_rule: Dictionary = config.get("gun_rule", {})
	if not (gun_rule.get("allowed_owner_paths", []) as Array).has(path):
		return false
	var paths: Dictionary = gun_rule.get("paths", {})
	if not paths.has(path) or typeof(paths[path]) != TYPE_DICTIONARY:
		return false
	var cfg: Dictionary = paths[path]
	var src: Dictionary = source
	if String(src.get("kind", "")) != String(cfg.get("kind", "")):
		return false
	if cfg.has("min_rank") and int(src.get("rank", -1)) < int(cfg.get("min_rank", 0)):
		return false
	if cfg.has("min_level") and int(src.get("level", -1)) < int(cfg.get("min_level", 0)):
		return false
	if bool(cfg.get("few", false)) and not bool(src.get("few", false)):
		return false
	return true


## The only way a gun reaches a player. The path and source must match one of the
## allowed owner paths, the rare roll must pass, and then a gun record is made
## from a gun design and two maker marks. It is never forged, never sold and
## never a common drop.
func grant_gun(
	character: Dictionary, design_id: String, path: String, source: Variant, now := 0.0
) -> Dictionary:
	var state := ensure_state(character)
	if not gun_designs_by_id.has(design_id):
		return {"ok": false, "line": BAD_GUN_DESIGN_LINE, "found": false}
	if not may_own_gun(path, source):
		return {"ok": false, "line": GUN_SOURCE_REFUSED_LINE, "found": false}
	var gun_rule: Dictionary = config.get("gun_rule", {})
	var path_cfg: Dictionary = (gun_rule.get("paths", {}) as Dictionary).get(path, {})
	var rare_roll := maxi(1, int(gun_rule.get("rare_roll", 100)))
	var chance := int(path_cfg.get("chance", 0))
	var rarity := rng.randi_range(1, rare_roll)
	if rarity > chance:
		return {"ok": false, "line": NO_GUN_FOUND_LINE, "found": false, "rarity_roll": rarity}
	var marks := _pick_marks()
	var record: Dictionary = {
		"kind": "gun",
		"design": design_id,
		"parts": {},
		"materials": {},
		"process": {},
		"hardening": 0,
		"marks": marks,
		"craft_quality": craft_min,
		"roll": {"outcome": "good", "die": 0, "chance": chance, "wasted": 0},
		"enhance": _new_enhance(),
		"source": {
			"path": path,
			"kind": String((source as Dictionary).get("kind", "")),
			"rarity_roll": rarity,
			"rarity_chance": chance,
		},
		"made_at": now,
	}
	record["build_key"] = build_key(record)
	var guard := 0
	while _existing_has_build(state, String(record["build_key"])) and guard < 64:
		marks = _pick_marks()
		record["marks"] = marks
		record["build_key"] = build_key(record)
		guard += 1
	var serial := int(state.get("next_serial", 1))
	record["serial"] = serial
	record["id"] = "wpn-%06d" % serial
	state["next_serial"] = serial + 1
	refresh_record(record)
	(state["list"] as Array).append(record)
	var gun_name := display_name(String((gun_designs_by_id.get(design_id, {}) as Dictionary).get("name", design_id)))
	return {
		"ok": true,
		"found": true,
		"line": "A rare gun reaches you through the %s path: %s (#%s)." % [path, gun_name, String(record["id"])],
		"weapon": record.duplicate(true),
		"rarity_roll": rarity,
	}


func _skill_view(state: Dictionary) -> Dictionary:
	var raw: Dictionary = state.get("skill", {}) if typeof(state.get("skill", {})) == TYPE_DICTIONARY else {}
	var uses := maxi(0, int(raw.get("uses", 0)))
	var info := RpgSkills.level_and_bonus(uses, RpgSkills.load_rules())
	var level := int(info.get("level", 1))
	var to_next := int(info.get("to_next", 0))
	var tail := "top level" if to_next == 0 else str(to_next) + " uses to next level"
	return {
		"id": skill_id,
		"name": skill_name,
		"uses": uses,
		"level": level,
		"bonus": int(info.get("bonus", 0)),
		"next_at": int(info.get("next_at", 0)),
		"to_next": to_next,
		"line": "%s: level %d (%s)" % [display_name(skill_name), level, tail],
	}


func at_forge(map_id: String, tile: Vector2i) -> bool:
	if map_id != forge_map:
		return false
	return absi(tile.x - forge_tile.x) + absi(tile.y - forge_tile.y) <= forge_radius


## The full plain weapons view for one character. Only this character's own
## weapons, materials, skill and designs are included.
func build_view(character: Dictionary, map_id: String, tile: Vector2i, now := 0.0) -> Dictionary:
	var state := ensure_state(character)
	var discoveries: Dictionary = Discoveries.state_of(character)
	var discovery_rows: Array = []
	for did: String in design_order:
		var design: Dictionary = designs_by_id[did]
		var requires := String(design.get("requires_discovery", ""))
		var seen := false
		if not requires.is_empty():
			var row: Dictionary = discoveries.get(requires, {}) if typeof(discoveries.get(requires, {})) == TYPE_DICTIONARY else {}
			seen = bool(row.get("seen", false))
		var available := requires.is_empty() or seen
		var row_out: Dictionary = {
			"id": did,
			"name": String(design.get("name", did)),
			"description": String(design.get("description", "")),
			"requires_discovery": requires,
			"discovered": seen,
			"available": available,
			"line": (
				"%s: %s."
				% [
					display_name(String(design.get("name", did))),
					"ready" if available else "not yet discovered",
				]
			),
		}
		discovery_rows.append(row_out)
	var material_rows: Array = []
	var mats: Dictionary = state.get("materials", {}) if typeof(state.get("materials", {})) == TYPE_DICTIONARY else {}
	for mid: String in material_order:
		var mat: Dictionary = materials_by_id[mid]
		material_rows.append(
			{
				"id": mid,
				"name": String(mat.get("name", mid)),
				"quality": int(mat.get("quality", 0)),
				"count": int(mats.get(mid, 0)),
			}
		)
	var part_rows: Dictionary = {}
	for slot: String in PART_SLOTS:
		var rows: Array = []
		for pid: String in part_order[slot]:
			var option: Dictionary = parts_by_slot[slot][pid]
			rows.append({"id": pid, "name": String(option.get("name", pid))})
		part_rows[slot] = rows
	var weapon_rows: Array = []
	var lines: Array = []
	for raw: Variant in state.get("list", []):
		var record: Dictionary = (raw as Dictionary).duplicate(true)
		var design_id := String(record.get("design", ""))
		var design_name := ""
		if String(record.get("kind", "melee")) == "gun":
			design_name = String((gun_designs_by_id.get(design_id, {}) as Dictionary).get("name", design_id))
		else:
			design_name = String((designs_by_id.get(design_id, {}) as Dictionary).get("name", design_id))
		record["design_name"] = design_name
		weapon_rows.append(record)
		var stats: Dictionary = record.get("stats", {})
		var tnames: Array = record.get("trait_names", [])
		lines.append(
			"%s: %s, weight %d, reach %d, speed %d, damage %d-%d, poise %d, wear %d, repair %d, traits %s."
			% [
				String(record.get("id", "")),
				display_name(design_name),
				int(stats.get("weight", 0)),
				int(stats.get("reach", 0)),
				int(stats.get("speed", 0)),
				int(stats.get("damage_min", 0)),
				int(stats.get("damage_max", 0)),
				int(stats.get("poise", 0)),
				int(stats.get("wear", 0)),
				int(stats.get("repair_need", 0)),
				", ".join(PackedStringArray(_plain_names(tnames))),
			]
		)
	var gun_rule: Dictionary = config.get("gun_rule", {})
	var paths_out: Dictionary = {}
	for raw_path: Variant in gun_rule.get("paths", {}):
		var pid := String(raw_path)
		var pcfg: Dictionary = (gun_rule.get("paths", {}) as Dictionary)[raw_path]
		paths_out[pid] = {"name": String(pcfg.get("name", pid))}
	var gun_designs_out: Array = []
	for gid: String in gun_design_order:
		var gd: Dictionary = gun_designs_by_id[gid]
		gun_designs_out.append({"id": gid, "name": String(gd.get("name", gid))})
	var carried := String(state.get("carried", ""))
	var carried_out: Dictionary = {"id": carried, "concealed": bool(state.get("concealed", false)), "gun_open": carried_gun_open(character)}
	var skill_facts := _skill_view(state)
	var forge_out := {
		"name": forge_name,
		"map": forge_map,
		"x": forge_tile.x,
		"y": forge_tile.y,
		"radius": forge_radius,
		"here": at_forge(map_id, tile),
	}
	var breakdown := combination_breakdown()
	var ready_in := maxf(0.0, float(state.get("ready_at", 0.0)) - now)
	return {
		"forge": forge_out,
		"skill": skill_facts,
		"designs": discovery_rows,
		"parts": part_rows,
		"materials": material_rows,
		"marks": _mark_rows(),
		"traits": _trait_rows(),
		"weapons": weapon_rows,
		"count": weapon_rows.size(),
		"carried": carried_out,
		"ready_in": ready_in,
		"combination_count": int(breakdown.get("forgeable_builds", 0)),
		"combination_breakdown": breakdown,
		"gun_rule": {
			"allowed_owner_paths": (gun_rule.get("allowed_owner_paths", []) as Array).duplicate(),
			"open_carry_refusal": String(gun_rule.get("open_carry_refusal", "")),
			"paths": paths_out,
			"designs": gun_designs_out,
		},
		"lines": lines,
		"text": "\n".join(PackedStringArray(_weapon_view_lines(lines, skill_facts))),
	}


func _plain_names(raw_names: Array) -> Array:
	var out: Array = []
	for raw: Variant in raw_names:
		out.append(display_name(String(raw)))
	return out


func _mark_rows() -> Array:
	var rows: Array = []
	for mid: String in mark_order:
		rows.append({"id": mid, "name": String((marks_by_id[mid] as Dictionary).get("name", mid))})
	return rows


func _trait_rows() -> Array:
	var rows: Array = []
	for tid: String in trait_order:
		rows.append({"id": tid, "name": String((traits_by_id[tid] as Dictionary).get("name", tid))})
	return rows


func _weapon_view_lines(lines: Array, skill: Dictionary) -> Array:
	var out: Array = [String(skill.get("line", ""))]
	for raw: Variant in lines:
		out.append(String(raw))
	return out
