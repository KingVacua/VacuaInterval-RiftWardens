extends RefCounted
# gdlint: disable=max-file-lines,max-public-methods
## Server-owned magic: hidden ways in, study and practice, proof gates, rank
## gates, spell costs, cooldowns, limits and the four world-rule effects.
##
## All names, words, ways, spells, costs, hours and numbers live in
## game/world/magic.json. Magic is knowledge: no starting character knows any,
## there is no trainer in town and there is no menu. The server owns every roll,
## price, cooldown, proof and effect. State lives on the character under
## "magic" and saves with the character. No car is part of this data.

const CONFIG_PATH := "res://world/magic.json"
const STATE_FIELD := "magic"
const MAX_FILE_BYTES := 262144
const EFFECTS := ["unlock", "light", "wound", "sound"]
const WAY_KINDS := ["discovery", "teacher", "old_text"]
const PART_IDS := ["theory", "form", "word", "feel"]
const PART_SOURCES := ["study", "teacher", "book", "practice", "witness", "failed_cast"]
const PART_ACTIONS := ["study", "teacher", "book", "practice"]
const PART_GAIN_KEYS := [
	"study_gain",
	"teacher_gain",
	"book_gain",
	"practice_gain",
	"witness_gain",
	"failed_cast_gain",
]
const PART_TIME_KEYS := [
	"study_seconds",
	"teacher_seconds",
	"book_seconds",
	"practice_seconds",
	"witness_seconds",
]
const REQUIRED_LINES := [
	"no_way_here",
	"no_way_unlocked",
	"no_such_way",
	"no_such_spell",
	"not_at_way",
	"price_needed",
	"too_soon",
	"already_known",
	"not_learned",
	"not_ready_progress",
	"not_ready_proof",
	"not_ready_time",
	"not_ready_prereq",
	"proof_needs_casts",
	"proof_already",
	"proof_success",
	"proof_failed",
	"study_success",
	"study_failed",
	"practice_line",
	"learn_success",
	"learn_failed",
	"missing_part",
	"part_unknown",
	"part_wrong_source",
	"part_cooldown",
	"part_maxed",
	"part_success",
	"part_teacher_needed",
	"part_book_needed",
	"part_witness_only",
	"part_failed_cast_only",
	"cast_failed_line",
	"cast_failed_limit",
	"witness_line",
	"cast_cooldown",
	"cast_active_limit",
	"cast_day_limit",
	"cast_no_price",
	"cast_no_health",
	"cast_bad_target",
	"wound_full",
	"sound_default",
	"unlock_expired",
	"server_owns",
	"no_starting_magic",
	"self_only",
]

const RpgSkills := preload("res://rpg/skills.gd")

var config: Dictionary = {}
var errors: Array = []
var rng := RandomNumberGenerator.new()
var seeded := false
var areas = null
var maps: Dictionary = {}
var interactives = null
var trade = null
var items: Dictionary = {}
var skill_id := ""
var skill_name := ""
var modes: Dictionary = {}
var part_tuning: Dictionary = {}
var parts_by_id: Dictionary = {}
var part_order: Array = []
var ways_by_id: Dictionary = {}
var way_order: Array = []
var spells_by_id: Dictionary = {}
var spell_order: Array = []
var lines: Dictionary = {}


func setup(areas_ref, maps_ref: Dictionary, interactives_ref, trade_ref, items_ref: Dictionary, path := CONFIG_PATH) -> bool:
	_reset()
	areas = areas_ref
	maps = maps_ref
	interactives = interactives_ref
	trade = trade_ref
	items = items_ref
	if not FileAccess.file_exists(path):
		errors.append("no magic data at " + path)
		return false
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		errors.append("cannot read magic data at " + path)
		return false
	if file.get_length() > MAX_FILE_BYTES:
		file.close()
		errors.append("magic data at " + path + " is too large")
		return false
	var text := file.get_as_text()
	file.close()
	var json := JSON.new()
	if json.parse(text) != OK:
		errors.append("magic data at " + path + " is not valid JSON")
		return false
	var parsed: Variant = json.data
	if typeof(parsed) != TYPE_DICTIONARY:
		errors.append("magic data at " + path + " is not a JSON object")
		return false
	config = parsed
	_read_config()
	if not errors.is_empty():
		ways_by_id = {}
		way_order = []
		part_tuning = {}
		parts_by_id = {}
		part_order = []
		spells_by_id = {}
		spell_order = []
		lines = {}
		return false
	return true


func _reset() -> void:
	config = {}
	errors = []
	rng = RandomNumberGenerator.new()
	seeded = false
	areas = null
	maps = {}
	interactives = null
	trade = null
	items = {}
	skill_id = ""
	skill_name = ""
	modes = {}
	part_tuning = {}
	parts_by_id = {}
	part_order = []
	ways_by_id = {}
	way_order = []
	spells_by_id = {}
	spell_order = []
	lines = {}


static func display_name(raw: String) -> String:
	var text := raw.strip_edges()
	if text.begins_with("PLACEHOLDER:"):
		text = text.substr("PLACEHOLDER:".length()).strip_edges()
	return text


func _is_placeholder(raw: Variant) -> bool:
	return typeof(raw) == TYPE_STRING and String(raw).strip_edges().begins_with("PLACEHOLDER:")


func _read_config() -> void:
	if not _is_placeholder(config.get("note", null)):
		errors.append("the magic note is not a PLACEHOLDER line")
	var raw_skill: Variant = config.get("skill", null)
	if typeof(raw_skill) != TYPE_DICTIONARY:
		errors.append("magic data needs a skill object")
	else:
		var skill_row: Dictionary = raw_skill
		skill_id = String(skill_row.get("id", "")).strip_edges()
		var raw_name: Variant = skill_row.get("name", null)
		if skill_id.is_empty():
			errors.append("magic skill needs an id")
		if not _is_placeholder(raw_name):
			errors.append("magic skill name is not a PLACEHOLDER line")
		else:
			skill_name = String(raw_name)
	var raw_modes: Variant = config.get("modes", null)
	if typeof(raw_modes) != TYPE_DICTIONARY:
		errors.append("magic data needs a modes object")
		return
	modes = raw_modes
	for key: String in [
		"study_gain_percent",
		"study_fail_loss_percent",
		"prove_fail_loss_percent",
		"learn_fail_loss_percent",
	]:
		if int(modes.get(key, 0)) <= 0 or int(modes.get(key, 0)) > 100:
			errors.append("magic mode " + key + " must be a whole percent from 1 to 100")
	if int(modes.get("practice_step_percent", 0)) <= 0 or int(modes.get("practice_step_percent", 0)) > 100:
		errors.append("magic practice step must be a small positive percent")
	for key: String in ["study_cooldown_seconds", "study_seconds", "practice_seconds", "prove_seconds", "learn_seconds", "day_seconds"]:
		if float(modes.get(key, 0.0)) <= 0.0:
			errors.append("magic mode " + key + " must be positive")
	if int(modes.get("max_progress", 0)) <= 0:
		errors.append("magic max_progress must be positive")
	if int(modes.get("chance_base", 0)) < 0 or int(modes.get("chance_base", 0)) > 100:
		errors.append("magic chance_base must be a percent")
	var low := int(modes.get("chance_min", 0))
	var high := int(modes.get("chance_max", 100))
	if low < 0 or high > 100 or low > high:
		errors.append("magic chance bounds are out of order")
	if int(modes.get("max_active", 0)) < 1:
		errors.append("magic max_active must be at least 1")
	if int(modes.get("progress_chance_divisor", 0)) < 1:
		errors.append("magic progress_chance_divisor must be positive")
	var raw_lines: Variant = config.get("lines", null)
	if typeof(raw_lines) != TYPE_DICTIONARY:
		errors.append("magic data needs a lines object")
	else:
		lines = raw_lines
		for key: String in REQUIRED_LINES:
			if not _is_placeholder(lines.get(key, null)):
				errors.append("magic line " + key + " is missing or not a PLACEHOLDER line")
	_read_part_knowledge()
	_read_ways()
	_read_spells()
	# Each effect must be present: a lock, a light, a wound and a sound.
	for effect: String in EFFECTS:
		var found := false
		for sid: Variant in spell_order:
			if String((spells_by_id[sid] as Dictionary).get("effect", "")) == effect:
				found = true
				break
		if not found:
			errors.append("magic data has no spell that bends " + effect)


func _read_part_knowledge() -> void:
	var raw: Variant = config.get("part_knowledge", null)
	if typeof(raw) != TYPE_DICTIONARY:
		errors.append("magic data needs a part_knowledge object")
		return
	var block: Dictionary = raw
	part_tuning = block
	if not _is_placeholder(block.get("note", null)):
		errors.append("part_knowledge note is not a PLACEHOLDER line")
	if not _is_placeholder(block.get("numbers_note", null)):
		errors.append("part_knowledge numbers_note is not a PLACEHOLDER line")
	if int(block.get("max_part_value", 0)) <= 0:
		errors.append("part_knowledge max_part_value must be positive")
	for key: String in PART_GAIN_KEYS:
		if int(block.get(key, 0)) <= 0:
			errors.append("part_knowledge " + key + " must be positive")
	for key: String in PART_TIME_KEYS:
		if float(block.get(key, 0.0)) <= 0.0:
			errors.append("part_knowledge " + key + " must be positive")
	if float(block.get("part_cooldown_seconds", 0.0)) <= 0.0:
		errors.append("part_knowledge part_cooldown_seconds must be positive")
	if int(block.get("cast_success_chance", -1)) < 0 or int(block.get("cast_success_chance", -1)) > 100:
		errors.append("part_knowledge cast_success_chance must be a percent")
	var low := int(block.get("cast_chance_min", -1))
	var high := int(block.get("cast_chance_max", -1))
	if low < 0 or high > 100 or low > high:
		errors.append("part_knowledge cast chance bounds are out of order")
	if int(block.get("cast_skill_bonus_per_level", 0)) <= 0:
		errors.append("part_knowledge cast_skill_bonus_per_level must be positive")
	if int(block.get("failed_cast_health_loss", 0)) <= 0:
		errors.append("part_knowledge failed_cast_health_loss must be positive")
	if float(block.get("failed_cast_wait_seconds", 0.0)) <= 0.0:
		errors.append("part_knowledge failed_cast_wait_seconds must be positive")
	if int(block.get("failed_cast_daily_limit", 0)) <= 0:
		errors.append("part_knowledge failed_cast_daily_limit must be positive")
	if int(block.get("witness_range_tiles", -1)) < 0:
		errors.append("part_knowledge witness_range_tiles cannot be negative")
	var raw_parts: Variant = block.get("parts", null)
	if typeof(raw_parts) != TYPE_ARRAY:
		errors.append("part_knowledge needs a parts array")
		return
	var list: Array = raw_parts
	for raw_part: Variant in list:
		if typeof(raw_part) != TYPE_DICTIONARY:
			errors.append("part_knowledge part is not an object")
			continue
		var row: Dictionary = raw_part
		var pid := String(row.get("id", "")).strip_edges()
		if pid.is_empty() or not PART_IDS.has(pid) or parts_by_id.has(pid):
			errors.append("part_knowledge part id is unknown or repeated: " + pid)
			continue
		for key: String in ["name", "way_line", "practice_line"]:
			if not _is_placeholder(row.get(key, null)):
				errors.append("part_knowledge " + pid + " " + key + " is not a PLACEHOLDER line")
		if typeof(row.get("practice_allowed", null)) != TYPE_BOOL:
			errors.append("part_knowledge " + pid + " needs a true or false practice_allowed")
		var ways: Array = []
		var raw_ways: Variant = row.get("ways", null)
		if typeof(raw_ways) != TYPE_ARRAY:
			errors.append("part_knowledge " + pid + " needs a ways array")
		else:
			for raw_way: Variant in raw_ways:
				var source := String(raw_way)
				if not PART_SOURCES.has(source):
					errors.append("part_knowledge " + pid + " has an unknown way: " + source)
				elif not ways.has(source):
					ways.append(source)
		if ways.is_empty():
			errors.append("part_knowledge " + pid + " has no way to be earned")
		if bool(row.get("practice_allowed", false)) != ways.has("practice"):
			errors.append("part_knowledge " + pid + " practice_allowed must match its practice way")
		if pid == "feel":
			if ways.has("practice") or ways.has("study") or ways.has("book") or ways.has("failed_cast"):
				errors.append("part_knowledge feel may come only from a teacher or a real cast")
			if not ways.has("teacher") or not ways.has("witness"):
				errors.append("part_knowledge feel needs the teacher and witness ways")
		parts_by_id[pid] = row
		part_order.append(pid)
	for pid: String in PART_IDS:
		if not parts_by_id.has(pid):
			errors.append("part_knowledge misses the part: " + pid)


func _read_ways() -> void:
	var raw_ways: Variant = config.get("ways", null)
	if typeof(raw_ways) != TYPE_ARRAY:
		errors.append("magic data needs a ways array")
		return
	var list: Array = raw_ways
	if list.is_empty():
		errors.append("magic data has no ways in")
		return
	var seen_tiles: Dictionary = {}
	for raw: Variant in list:
		if typeof(raw) != TYPE_DICTIONARY:
			errors.append("magic way is not an object")
			continue
		var way: Dictionary = raw
		var way_id := String(way.get("id", "")).strip_edges()
		if way_id.is_empty() or ways_by_id.has(way_id):
			errors.append("magic way id is empty or repeated: " + way_id)
			continue
		var kind := String(way.get("kind", ""))
		if not WAY_KINDS.has(kind):
			errors.append("magic way " + way_id + " has an unknown kind: " + kind)
		for key: String in ["name", "line", "unlock_line", "already_line", "hour_line", "price_line"]:
			if not _is_placeholder(way.get(key, null)):
				errors.append("magic way " + way_id + " " + key + " is not a PLACEHOLDER line")
		if not _is_placeholder(way.get("verb", null)):
			errors.append("magic way " + way_id + " verb is not a PLACEHOLDER line")
		if kind == "teacher" and not _is_placeholder(way.get("agree_line", null)):
			errors.append("magic teacher " + way_id + " agree_line is not a PLACEHOLDER line")
		var map_id := String(way.get("map", ""))
		if map_id.is_empty() or not maps.has(map_id):
			errors.append("magic way " + way_id + " names an unknown map: " + map_id)
			continue
		var map = maps[map_id]
		var x := int(way.get("x", -1))
		var y := int(way.get("y", -1))
		var tile := Vector2i(x, y)
		if x < 0 or y < 0 or x >= int(map.width) or y >= int(map.height) or not bool(map.walkable(x, y)):
			errors.append("magic way " + way_id + " is out of the map or not walkable: " + str(tile))
		if not (areas == null or areas.exit_at(map_id, tile).is_empty()):
			errors.append("magic way " + way_id + " stands on an exit: " + str(tile))
		var tile_key := map_id + ":" + str(x) + "," + str(y)
		if seen_tiles.has(tile_key):
			errors.append("two magic ways share a tile: " + tile_key)
		seen_tiles[tile_key] = true
		if int(way.get("radius", 0)) < 1 or int(way.get("radius", 0)) > 4:
			errors.append("magic way " + way_id + " radius must be 1 to 4")
		var raw_hours: Variant = way.get("hours", null)
		if typeof(raw_hours) != TYPE_DICTIONARY:
			errors.append("magic way " + way_id + " needs an hours object")
		else:
			var hours: Dictionary = raw_hours
			var low := int(hours.get("min", -1))
			var high := int(hours.get("max", -1))
			if low < 0 or low > 23 or high < 0 or high > 23:
				errors.append("magic way " + way_id + " hours must be whole hours 0 to 23")
		var price: Dictionary = _check_price(way.get("price", null), "magic way " + way_id)
		if int(price.get("health", 0)) < 0:
			errors.append("magic way " + way_id + " price health cannot be negative")
		if int(way.get("risk_health", 0)) < 0:
			errors.append("magic way " + way_id + " risk_health cannot be negative")
		ways_by_id[way_id] = way
		way_order.append(way_id)


func _check_price(raw: Variant, context: String) -> Dictionary:
	if typeof(raw) != TYPE_DICTIONARY:
		errors.append(context + " needs a price object")
		return {}
	var price: Dictionary = raw
	var raw_items: Variant = price.get("items", [])
	if typeof(raw_items) != TYPE_ARRAY:
		errors.append(context + " price items must be an array")
	else:
		for raw_item: Variant in raw_items:
			if typeof(raw_item) != TYPE_DICTIONARY:
				errors.append(context + " price item is not an object")
				continue
			var item_id := String((raw_item as Dictionary).get("id", ""))
			var count := int((raw_item as Dictionary).get("count", 0))
			if item_id.is_empty() or not items.has(item_id):
				errors.append(context + " price names an unknown item: " + item_id)
			if count < 1:
				errors.append(context + " price item count must be positive")
	if int(price.get("health", 0)) < 0:
		errors.append(context + " price health cannot be negative")
	if float(price.get("cooldown_seconds", 0.0)) < 0.0:
		errors.append(context + " cooldown cannot be negative")
	return price


func _read_spells() -> void:
	var raw_spells: Variant = config.get("spells", null)
	if typeof(raw_spells) != TYPE_ARRAY:
		errors.append("magic data needs a spells array")
		return
	var list: Array = raw_spells
	if list.is_empty():
		errors.append("magic data has no spells")
		return
	var expected_rank := 1
	for raw: Variant in list:
		if typeof(raw) != TYPE_DICTIONARY:
			errors.append("magic spell is not an object")
			continue
		var spell: Dictionary = raw
		var spell_id := String(spell.get("id", "")).strip_edges()
		if spell_id.is_empty() or spells_by_id.has(spell_id):
			errors.append("magic spell id is empty or repeated: " + spell_id)
			continue
		var rank := int(spell.get("rank", 0))
		if rank != expected_rank:
			errors.append("magic spell " + spell_id + " rank must be " + str(expected_rank))
		expected_rank += 1
		for key: String in ["name", "effect_name", "line", "learn_line", "refusal", "proof_line"]:
			if not _is_placeholder(spell.get(key, null)):
				errors.append("magic spell " + spell_id + " " + key + " is not a PLACEHOLDER line")
		var effect := String(spell.get("effect", ""))
		if not EFFECTS.has(effect):
			errors.append("magic spell " + spell_id + " has unknown effect: " + effect)
		var prereq := String(spell.get("prereq", ""))
		if rank == 1 and not prereq.is_empty():
			errors.append("magic first spell " + spell_id + " cannot have a prereq")
		if rank > 1 and not spells_by_id.has(prereq):
			errors.append("magic spell " + spell_id + " prereq is missing or not earlier: " + prereq)
		var raw_requirements: Variant = spell.get("part_requirements", null)
		if typeof(raw_requirements) != TYPE_DICTIONARY:
			errors.append("magic spell " + spell_id + " needs a part_requirements object")
		else:
			var requirements: Dictionary = raw_requirements
			var part_max := int(part_tuning.get("max_part_value", 100))
			for pid: String in PART_IDS:
				if not requirements.has(pid):
					errors.append("magic spell " + spell_id + " part_requirements misses " + pid)
					continue
				var need := int(requirements.get(pid, 0))
				if need < 1 or need > part_max:
					errors.append("magic spell " + spell_id + " " + pid + " part requirement is out of range")
		var learn_at := int(spell.get("learn_at", 0))
		var max_progress := int(modes.get("max_progress", 100))
		if learn_at < 1 or learn_at > max_progress:
			errors.append("magic spell " + spell_id + " learn_at is out of range")
		if float(spell.get("min_study_time", -1.0)) < 0.0:
			errors.append("magic spell " + spell_id + " min_study_time cannot be negative")
		var raw_proof: Variant = spell.get("proof", null)
		if typeof(raw_proof) != TYPE_DICTIONARY:
			errors.append("magic spell " + spell_id + " needs a proof object")
		else:
			var proof: Dictionary = raw_proof
			if int(proof.get("at", 0)) < 1 or int(proof.get("at", 0)) > max_progress:
				errors.append("magic spell " + spell_id + " proof at is out of range")
			if int(proof.get("casts", 0)) < 0:
				errors.append("magic spell " + spell_id + " proof casts cannot be negative")
			if rank == 1 and int(proof.get("casts", 0)) > 0:
				errors.append("magic first spell proof cannot need an earlier cast")
			if rank > 1 and int(proof.get("casts", 0)) < 1:
				errors.append("magic later spell " + spell_id + " proof must show an earlier spell in play")
		var raw_limit: Variant = spell.get("limit", null)
		if typeof(raw_limit) != TYPE_DICTIONARY:
			errors.append("magic spell " + spell_id + " needs a limit object")
		else:
			var limit: Dictionary = raw_limit
			if float(limit.get("seconds", -1.0)) < 0.0 or int(limit.get("range", -1)) < 0:
				errors.append("magic spell " + spell_id + " limit cannot be negative")
			if int(limit.get("per_day", -1)) < 0 or int(limit.get("heal", -1)) < 0:
				errors.append("magic spell " + spell_id + " limit per_day and heal cannot be negative")
			if effect in ["unlock", "light", "sound"] and float(limit.get("seconds", 0.0)) <= 0.0:
				errors.append("magic spell " + spell_id + " needs a short time limit")
			if effect in ["unlock", "sound"] and int(limit.get("range", 0)) < 1:
				errors.append("magic spell " + spell_id + " needs a reach limit")
			if effect == "wound" and int(limit.get("heal", 0)) < 1:
				errors.append("magic spell " + spell_id + " wound effect needs a positive heal")
		var price: Dictionary = _check_price(spell.get("price", null), "magic spell " + spell_id)
		if effect in ["unlock", "light", "sound"] and float(price.get("cooldown_seconds", 0.0)) <= 0.0:
			errors.append("magic spell " + spell_id + " needs a cooldown price")
		spells_by_id[spell_id] = spell
		spell_order.append(spell_id)


func set_seed(value: int) -> void:
	rng = RandomNumberGenerator.new()
	rng.seed = value
	seeded = true


func _roll(chance: int) -> bool:
	if not seeded:
		rng.randomize()
	return rng.randf() * 100.0 < float(chance)


func _line(key: String, fallback := "") -> String:
	if lines.has(key):
		return display_name(String(lines.get(key, fallback)))
	return fallback


func _mode(key: String, fallback: Variant) -> Variant:
	return modes.get(key, fallback)


func _max_progress() -> int:
	return maxi(1, int(modes.get("max_progress", 100)))


func new_state() -> Dictionary:
	return {
		"ways": {},
		"progress": {},
		"proofs": {},
		"known": [],
		"casts": {},
		"parts": {},
		"cast_fails": {"day": -1, "count": 0},
		"part_ready_at": 0.0,
		"part_time": 0.0,
		"active": [],
		"day_uses": {},
		"study_ready_at": 0.0,
		"cast_ready_at": 0.0,
		"study_time": 0.0,
		"attempts": 0,
		"fails": 0,
		"skill": {"uses": 0},
	}


## Keeps the state dictionary in place so record references stay live.
func ensure_state(character: Dictionary) -> Dictionary:
	var raw: Variant = character.get(STATE_FIELD, null)
	var state: Dictionary = raw if typeof(raw) == TYPE_DICTIONARY else new_state()
	var clean_ways: Dictionary = {}
	var raw_ways: Variant = state.get("ways", {})
	if typeof(raw_ways) == TYPE_DICTIONARY:
		for raw_id: Variant in raw_ways:
			var way_id := String(raw_id)
			if not ways_by_id.has(way_id):
				continue
			var row: Variant = (raw_ways as Dictionary)[raw_id]
			if typeof(row) == TYPE_DICTIONARY and bool((row as Dictionary).get("unlocked", false)):
				clean_ways[way_id] = {"unlocked": true}
	state["ways"] = clean_ways
	var clean_progress: Dictionary = {}
	var raw_progress: Variant = state.get("progress", {})
	if typeof(raw_progress) == TYPE_DICTIONARY:
		for raw_id: Variant in raw_progress:
			var spell_id := String(raw_id)
			if spells_by_id.has(spell_id):
				clean_progress[spell_id] = clampi(int((raw_progress as Dictionary)[raw_id]), 0, _max_progress())
	state["progress"] = clean_progress
	var clean_proofs: Dictionary = {}
	var raw_proofs: Variant = state.get("proofs", {})
	if typeof(raw_proofs) == TYPE_DICTIONARY:
		for raw_id: Variant in raw_proofs:
			var spell_id := String(raw_id)
			if spells_by_id.has(spell_id) and bool((raw_proofs as Dictionary)[raw_id]):
				clean_proofs[spell_id] = true
	state["proofs"] = clean_proofs
	var clean_known: Array = []
	var raw_known: Variant = state.get("known", [])
	if typeof(raw_known) == TYPE_ARRAY:
		for sid: Variant in spell_order:
			if (raw_known as Array).has(sid):
				clean_known.append(sid)
	state["known"] = clean_known
	var clean_casts: Dictionary = {}
	var raw_casts: Variant = state.get("casts", {})
	if typeof(raw_casts) == TYPE_DICTIONARY:
		for raw_id: Variant in raw_casts:
			var spell_id := String(raw_id)
			if spells_by_id.has(spell_id):
				clean_casts[spell_id] = maxi(0, int((raw_casts as Dictionary)[raw_id]))
	state["casts"] = clean_casts
	var clean_parts: Dictionary = {}
	var raw_parts: Variant = state.get("parts", {})
	var part_max := int(part_tuning.get("max_part_value", 100))
	if typeof(raw_parts) == TYPE_DICTIONARY:
		for raw_id: Variant in raw_parts:
			var spell_id := String(raw_id)
			if not spells_by_id.has(spell_id):
				continue
			var raw_row: Variant = (raw_parts as Dictionary)[raw_id]
			if typeof(raw_row) != TYPE_DICTIONARY:
				continue
			var clean_row: Dictionary = {}
			for pid: String in PART_IDS:
				clean_row[pid] = clampi(int((raw_row as Dictionary).get(pid, 0)), 0, part_max)
			clean_parts[spell_id] = clean_row
	state["parts"] = clean_parts
	var raw_fails: Variant = state.get("cast_fails", {})
	if typeof(raw_fails) == TYPE_DICTIONARY:
		state["cast_fails"] = {
			"day": int((raw_fails as Dictionary).get("day", -1)),
			"count": maxi(0, int((raw_fails as Dictionary).get("count", 0))),
		}
	else:
		state["cast_fails"] = {"day": -1, "count": 0}
	state["part_ready_at"] = maxf(0.0, float(state.get("part_ready_at", 0.0)))
	state["part_time"] = maxf(0.0, float(state.get("part_time", 0.0)))
	var clean_active: Array = []
	var raw_active: Variant = state.get("active", [])
	if typeof(raw_active) == TYPE_ARRAY:
		for raw_row: Variant in raw_active:
			if typeof(raw_row) != TYPE_DICTIONARY:
				continue
			var row: Dictionary = raw_row
			var spell_id := String(row.get("spell", ""))
			if not spells_by_id.has(spell_id):
				continue
			clean_active.append(
				{
					"id": String(row.get("id", spell_id)),
					"spell": spell_id,
					"effect": String(row.get("effect", (spells_by_id[spell_id] as Dictionary).get("effect", ""))),
					"map": String(row.get("map", "")),
					"x": int(row.get("x", 0)),
					"y": int(row.get("y", 0)),
					"radius": maxi(0, int(row.get("radius", 0))),
					"expires_at": float(row.get("expires_at", 0.0)),
					"revert_interactive": String(row.get("revert_interactive", "")),
					"line": String(row.get("line", "")),
				}
			)
	state["active"] = clean_active
	var clean_day: Dictionary = {}
	var raw_day: Variant = state.get("day_uses", {})
	if typeof(raw_day) == TYPE_DICTIONARY:
		for raw_id: Variant in raw_day:
			var spell_id := String(raw_id)
			if not spells_by_id.has(spell_id):
				continue
			var row: Variant = (raw_day as Dictionary)[raw_id]
			if typeof(row) == TYPE_DICTIONARY:
				clean_day[spell_id] = {
					"day": int((row as Dictionary).get("day", 0)),
					"count": maxi(0, int((row as Dictionary).get("count", 0))),
				}
	state["day_uses"] = clean_day
	state["study_ready_at"] = maxf(0.0, float(state.get("study_ready_at", 0.0)))
	state["cast_ready_at"] = maxf(0.0, float(state.get("cast_ready_at", 0.0)))
	state["study_time"] = maxf(0.0, float(state.get("study_time", 0.0)))
	state["attempts"] = maxi(0, int(state.get("attempts", 0)))
	state["fails"] = maxi(0, int(state.get("fails", 0)))
	var raw_skill: Variant = state.get("skill", {})
	state["skill"] = {"uses": maxi(0, int((raw_skill as Dictionary).get("uses", 0)) if typeof(raw_skill) == TYPE_DICTIONARY else 0)}
	character[STATE_FIELD] = state
	return state


func _skill_info(state: Dictionary) -> Dictionary:
	var uses := int((state.get("skill", {}) as Dictionary).get("uses", 0))
	return RpgSkills.level_and_bonus(uses, RpgSkills.load_rules())


func _skill_line(state: Dictionary) -> String:
	var info := _skill_info(state)
	var level := int(info.get("level", 1))
	var to_next := int(info.get("to_next", 0))
	var tail := "top level" if to_next == 0 else str(to_next) + " uses to next level"
	return "%s: level %d (%s)" % [display_name(skill_name), level, tail]


func _skill_use(state: Dictionary) -> Dictionary:
	var info := _skill_info(state)
	var before := int(info.get("level", 1))
	var uses := int((state.get("skill", {}) as Dictionary).get("uses", 0)) + 1
	state["skill"] = {"uses": uses}
	var after := RpgSkills.level_and_bonus(uses, RpgSkills.load_rules())
	var out: Dictionary = (after as Dictionary).duplicate(true)
	out["level_up"] = int(after.get("level", 1)) > before
	return out


func _skill_chance_bonus(state: Dictionary) -> int:
	var info := _skill_info(state)
	return maxi(0, int(info.get("level", 1)) - 1) * int(_mode("skill_per_level", 5))


func _chance(state: Dictionary, spell: Dictionary, progress: int) -> int:
	var rank := int(spell.get("rank", 1))
	var base := int(_mode("chance_base", 55))
	var divisor := maxi(1, int(_mode("progress_chance_divisor", 10)))
	var raw := (
		base
		+ _skill_chance_bonus(state)
		- maxi(0, rank - 1) * int(_mode("rank_difficulty", 8))
		+ int(progress / divisor)
	)
	return clampi(raw, int(_mode("chance_min", 15)), int(_mode("chance_max", 95)))


func _refuse(line: String) -> Dictionary:
	return {
		"ok": false,
		"refused": true,
		"changed": false,
		"line": line,
		"refusal": line,
	}


func _next_spell_id(state: Dictionary) -> String:
	for sid: Variant in spell_order:
		if not (state.get("known", []) as Array).has(sid):
			return String(sid)
	return ""


func _spell_for(state: Dictionary, requested: String) -> String:
	if not requested.is_empty():
		if not spells_by_id.has(requested):
			return ""
		return requested
	return _next_spell_id(state)


func _part_name(part_id: String) -> String:
	var row: Dictionary = parts_by_id.get(part_id, {})
	return display_name(String(row.get("name", part_id)))


func _part_values(state: Dictionary, spell_id: String) -> Dictionary:
	var out: Dictionary = {}
	var raw_parts: Variant = state.get("parts", {})
	var raw_row: Variant = (raw_parts as Dictionary).get(spell_id, {}) if typeof(raw_parts) == TYPE_DICTIONARY else {}
	for pid: String in PART_IDS:
		out[pid] = int((raw_row as Dictionary).get(pid, 0)) if typeof(raw_row) == TYPE_DICTIONARY else 0
	return out


func _write_part_value(state: Dictionary, spell_id: String, part_id: String, value: int) -> void:
	var raw_parts: Variant = state.get("parts", {})
	var parts: Dictionary = raw_parts if typeof(raw_parts) == TYPE_DICTIONARY else {}
	var raw_row: Variant = parts.get(spell_id, {})
	var row: Dictionary = raw_row if typeof(raw_row) == TYPE_DICTIONARY else {}
	row[part_id] = clampi(value, 0, int(part_tuning.get("max_part_value", 100)))
	parts[spell_id] = row
	state["parts"] = parts


func _part_gain_for(source: String) -> int:
	match source:
		"study":
			return int(part_tuning.get("study_gain", 1))
		"teacher":
			return int(part_tuning.get("teacher_gain", 1))
		"book":
			return int(part_tuning.get("book_gain", 1))
		"practice":
			return int(part_tuning.get("practice_gain", 1))
		"witness":
			return int(part_tuning.get("witness_gain", 1))
		"failed_cast":
			return int(part_tuning.get("failed_cast_gain", 1))
	return 0


func _part_seconds_for(source: String) -> float:
	match source:
		"study":
			return float(part_tuning.get("study_seconds", 1.0))
		"teacher":
			return float(part_tuning.get("teacher_seconds", 1.0))
		"book":
			return float(part_tuning.get("book_seconds", 1.0))
		"practice":
			return float(part_tuning.get("practice_seconds", 1.0))
		"witness":
			return float(part_tuning.get("witness_seconds", 1.0))
	return 0.0


func _part_requirement(spell: Dictionary, part_id: String) -> int:
	var raw: Variant = spell.get("part_requirements", {})
	if typeof(raw) != TYPE_DICTIONARY:
		return 0
	return maxi(0, int((raw as Dictionary).get(part_id, 0)))


## Returns the first missing part row for a spell, or {} when all four parts
## are at their own required knowledge value.
func _missing_part(state: Dictionary, spell: Dictionary) -> Dictionary:
	var spell_id := String(spell.get("id", ""))
	var values := _part_values(state, spell_id)
	for raw_id: Variant in part_order:
		var pid := String(raw_id)
		var need := _part_requirement(spell, pid)
		if int(values.get(pid, 0)) < need:
			var row: Dictionary = parts_by_id.get(pid, {})
			return {
				"id": pid,
				"name": _part_name(pid),
				"value": int(values.get(pid, 0)),
				"required": need,
				"way_line": display_name(String(row.get("way_line", ""))),
				"practice_line": display_name(String(row.get("practice_line", ""))),
			}
	return {}


func _part_gate_line(spell: Dictionary, part: Dictionary) -> String:
	return _line("missing_part").format(
		{
			"spell": display_name(String(spell.get("name", ""))),
			"part": String(part.get("name", "")),
			"where": String(part.get("way_line", "")),
		}
	)


func _format_part_line(key: String, spell: Dictionary, part_id: String, value: int) -> String:
	return _line(key).format(
		{
			"spell": display_name(String(spell.get("name", ""))),
			"part": _part_name(part_id),
			"value": str(value),
		}
	)


func _cast_chance(state: Dictionary) -> int:
	var info := _skill_info(state)
	var level := maxi(1, int(info.get("level", 1)))
	var raw := (
		int(part_tuning.get("cast_success_chance", 85))
		+ (level - 1) * int(part_tuning.get("cast_skill_bonus_per_level", 2))
	)
	return clampi(raw, int(part_tuning.get("cast_chance_min", 0)), int(part_tuning.get("cast_chance_max", 100)))


func _day_of(now: float) -> int:
	return int(floor(now / maxf(1.0, float(_mode("day_seconds", 1440.0)))))


func _failed_today(state: Dictionary, now: float) -> int:
	var raw: Variant = state.get("cast_fails", {})
	if typeof(raw) != TYPE_DICTIONARY:
		return 0
	if int((raw as Dictionary).get("day", -1)) != _day_of(now):
		return 0
	return maxi(0, int((raw as Dictionary).get("count", 0)))


func _note_failed_cast(state: Dictionary, now: float) -> void:
	var count := _failed_today(state, now) + 1
	state["cast_fails"] = {"day": _day_of(now), "count": count}


func _grant_witness(character: Dictionary, spell_id: String) -> Dictionary:
	var state := ensure_state(character)
	if not spells_by_id.has(spell_id):
		return {"changed": false, "lines": []}
	var spell: Dictionary = spells_by_id[spell_id]
	var gain := _part_gain_for("witness")
	var lines: Array = []
	var parts: Array = []
	var changed := false
	for raw_id: Variant in part_order:
		var pid := String(raw_id)
		var row: Dictionary = parts_by_id[pid]
		var ways: Variant = row.get("ways", [])
		if typeof(ways) != TYPE_ARRAY or not (ways as Array).has("witness"):
			continue
		var before := int(_part_values(state, spell_id).get(pid, 0))
		if before >= int(part_tuning.get("max_part_value", 100)):
			continue
		var after := clampi(before + gain, 0, int(part_tuning.get("max_part_value", 100)))
		_write_part_value(state, spell_id, pid, after)
		changed = true
		parts.append(pid)
		lines.append(_format_part_line("witness_line", spell, pid, after))
	if changed:
		state["part_time"] = float(state.get("part_time", 0.0)) + _part_seconds_for("witness")
		state["attempts"] = int(state.get("attempts", 0)) + 1
	return {"changed": changed, "lines": lines, "parts": parts}


## Grants witness knowledge to party members on the same map within the
## witness range after a real cast. positions maps role to map, x and y.
func witness_after_cast(
	party: Dictionary,
	actor_role: String,
	map_id: String,
	tile: Vector2i,
	spell_id: String,
	positions: Dictionary
) -> Array:
	var out: Array = []
	if not spells_by_id.has(spell_id):
		return out
	var reach := maxi(0, int(part_tuning.get("witness_range_tiles", 0)))
	var chars: Variant = party.get("characters", {}) if typeof(party) == TYPE_DICTIONARY else {}
	if typeof(chars) != TYPE_DICTIONARY:
		return out
	for raw_role: Variant in chars:
		var role := String(raw_role)
		if role == actor_role or not positions.has(role):
			continue
		var raw_pos: Variant = positions[role]
		if typeof(raw_pos) != TYPE_DICTIONARY:
			continue
		var pos: Dictionary = raw_pos
		if String(pos.get("map", "")) != map_id:
			continue
		var gap := absi(int(pos.get("x", 0)) - tile.x) + absi(int(pos.get("y", 0)) - tile.y)
		if gap > reach:
			continue
		var raw_char: Variant = (chars as Dictionary)[raw_role]
		if typeof(raw_char) != TYPE_DICTIONARY:
			continue
		var learned: Dictionary = _grant_witness(raw_char, spell_id)
		if bool(learned.get("changed", false)):
			out.append(
				{
					"role": role,
					"parts": (learned.get("parts", []) as Array).duplicate(),
					"lines": (learned.get("lines", []) as Array).duplicate(),
				}
			)
	return out


## Earns one part of one spell from a server action. The part's ways decide
## what is allowed, and the server owns the gain, time, cooldown and gate.
func gain_part(
	character: Dictionary,
	map_id: String,
	tile: Vector2i,
	payload: Dictionary,
	now: float,
	minute_of_day: int
) -> Dictionary:
	var state := ensure_state(character)
	var spell_id := _spell_for(state, String(payload.get("spell", "")))
	if spell_id.is_empty() or not spells_by_id.has(spell_id):
		return _refuse(_line("no_such_spell"))
	var spell: Dictionary = spells_by_id[spell_id]
	var part_id := String(payload.get("part", "")).strip_edges()
	if part_id.is_empty() or not parts_by_id.has(part_id):
		return _refuse(_line("part_unknown"))
	var part: Dictionary = parts_by_id[part_id]
	var source := String(payload.get("source", "study")).strip_edges()
	if source == "witness":
		return _refuse(_line("part_witness_only"))
	if source == "failed_cast":
		return _refuse(_line("part_failed_cast_only"))
	if not PART_ACTIONS.has(source):
		return _refuse(_line("part_wrong_source"))
	var ways: Array = part.get("ways", []) if typeof(part.get("ways", [])) == TYPE_ARRAY else []
	if not ways.has(source):
		if source == "practice" and not bool(part.get("practice_allowed", false)):
			return _refuse(display_name(String(part.get("practice_line", _line("part_wrong_source")))))
		return _refuse(display_name(String(part.get("way_line", _line("part_wrong_source")))))
	if now < float(state.get("part_ready_at", 0.0)):
		return _refuse(_line("part_cooldown"))
	var resolved := _study_way(state, payload, map_id, tile, minute_of_day)
	if not String(resolved.get("refusal", "")).is_empty():
		return _refuse(String(resolved.get("refusal", "")))
	var way: Dictionary = resolved.get("way", {})
	var kind := String(way.get("kind", ""))
	if source == "teacher" and kind != "teacher":
		return _refuse(_line("part_teacher_needed"))
	if source == "book" and kind != "old_text":
		return _refuse(_line("part_book_needed"))
	var before := int(_part_values(state, spell_id).get(part_id, 0))
	var cap := int(part_tuning.get("max_part_value", 100))
	if before >= cap:
		return _refuse(_line("part_maxed"))
	var gain := _part_gain_for(source)
	var after := clampi(before + gain, 0, cap)
	_write_part_value(state, spell_id, part_id, after)
	state["part_ready_at"] = now + float(part_tuning.get("part_cooldown_seconds", 0.0))
	state["part_time"] = float(state.get("part_time", 0.0)) + _part_seconds_for(source)
	state["attempts"] = int(state.get("attempts", 0)) + 1
	var skill_result := _skill_use(state)
	return {
		"ok": true,
		"refused": false,
		"changed": true,
		"line": _format_part_line("part_success", spell, part_id, after),
		"spell": spell_id,
		"spell_name": display_name(String(spell.get("name", ""))),
		"part": part_id,
		"part_name": _part_name(part_id),
		"source": source,
		"way_id": String(way.get("id", "")),
		"value": after,
		"gain": after - before,
		"required": _part_requirement(spell, part_id),
		"part_time": float(state.get("part_time", 0.0)),
		"skill_line": _skill_line(state),
		"level_up": bool(skill_result.get("level_up", false)),
	}


func _price_items(price: Dictionary) -> Array:
	var out: Array = []
	var raw_items: Variant = price.get("items", [])
	if typeof(raw_items) == TYPE_ARRAY:
		for raw: Variant in raw_items:
			if typeof(raw) != TYPE_DICTIONARY:
				continue
			var item_id := String((raw as Dictionary).get("id", ""))
			var count := maxi(0, int((raw as Dictionary).get("count", 0)))
			for _i in count:
				out.append(item_id)
	return out


func _count_held(name: String, item_list: Array) -> int:
	if trade == null:
		return 0
	var total := 0
	for raw: Variant in item_list:
		total += int(trade.count_item(name, String(raw)))
	return total


func _holds_price(name: String, price: Dictionary) -> bool:
	if trade == null:
		return _price_items(price).is_empty()
	for raw: Variant in price.get("items", []):
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var item_id := String((raw as Dictionary).get("id", ""))
		var count := int((raw as Dictionary).get("count", 0))
		if int(trade.count_item(name, item_id)) < count:
			return false
	return true


func _consume_price(name: String, price: Dictionary) -> void:
	if trade == null:
		return
	var item_list := _price_items(price)
	if not item_list.is_empty():
		trade.remove_items(name, item_list)


func _price_text(price: Dictionary, with_cooldown := false) -> String:
	var parts: PackedStringArray = []
	for raw: Variant in price.get("items", []):
		if typeof(raw) == TYPE_DICTIONARY:
			parts.append(str(int((raw as Dictionary).get("count", 0))) + " x " + String((raw as Dictionary).get("id", "")))
	var health_price := int(price.get("health", 0))
	if health_price > 0:
		parts.append("health -" + str(health_price))
	if with_cooldown:
		parts.append("cooldown " + str(float(price.get("cooldown_seconds", 0.0))) + "s")
	if parts.is_empty():
		return "no price"
	return ", ".join(parts)


func _limit_text(spell: Dictionary) -> String:
	var limit: Dictionary = spell.get("limit", {})
	var effect := String(spell.get("effect", ""))
	var parts: PackedStringArray = []
	if float(limit.get("seconds", 0.0)) > 0.0:
		parts.append("lasts " + str(float(limit.get("seconds", 0.0))) + "s")
	if int(limit.get("range", 0)) > 0:
		parts.append("range " + str(int(limit.get("range", 0))) + " tiles")
	if int(limit.get("per_day", 0)) > 0:
		parts.append(str(int(limit.get("per_day", 0))) + " per day")
	if effect == "wound" and int(limit.get("heal", 0)) > 0:
		parts.append("heals " + str(int(limit.get("heal", 0))))
	if parts.is_empty():
		return "one working at a time"
	return ", ".join(parts)


func _hours_text(way: Dictionary) -> String:
	var hours: Dictionary = way.get("hours", {})
	return "hours " + str(int(hours.get("min", 0))) + " to " + str(int(hours.get("max", 0)))


func _in_hours(way: Dictionary, minute_of_day: int) -> bool:
	var hours: Dictionary = way.get("hours", {})
	var low := int(hours.get("min", 0))
	var high := int(hours.get("max", 23))
	var hour := posmod(minute_of_day, 1440) / 60
	if low <= high:
		return hour >= low and hour <= high
	return hour >= low or hour <= high


func _near_way(way: Dictionary, map_id: String, tile: Vector2i) -> bool:
	if String(way.get("map", "")) != map_id:
		return false
	var gap := absi(tile.x - int(way.get("x", 0))) + absi(tile.y - int(way.get("y", 0)))
	return gap <= maxi(1, int(way.get("radius", 1)))


func _is_unlocked(state: Dictionary, way_id: String) -> bool:
	var raw: Variant = (state.get("ways", {}) as Dictionary).get(way_id, {})
	return typeof(raw) == TYPE_DICTIONARY and bool((raw as Dictionary).get("unlocked", false))


## Resolves the unlocked way the player is standing at. Returns {way, refusal}.
func _study_way(
	state: Dictionary, payload: Dictionary, map_id: String, tile: Vector2i, minute_of_day: int
) -> Dictionary:
	var requested := String(payload.get("way", payload.get("id", "")))
	if not requested.is_empty():
		if not ways_by_id.has(requested):
			return {"way": {}, "refusal": _line("no_such_way")}
		if not _is_unlocked(state, requested):
			return {"way": {}, "refusal": _line("no_way_here")}
		var way: Dictionary = ways_by_id[requested]
		if not _near_way(way, map_id, tile):
			return {"way": {}, "refusal": _line("not_at_way")}
		if not _in_hours(way, minute_of_day):
			return {"way": {}, "refusal": display_name(String(way.get("hour_line", "")))}
		return {"way": way, "refusal": ""}
	var found_near := false
	for raw_id: Variant in way_order:
		var way_id := String(raw_id)
		if not _is_unlocked(state, way_id):
			continue
		var way: Dictionary = ways_by_id[way_id]
		if not _near_way(way, map_id, tile):
			continue
		found_near = true
		if _in_hours(way, minute_of_day):
			return {"way": way, "refusal": ""}
	if found_near:
		for raw_id: Variant in way_order:
			var way_id := String(raw_id)
			if _is_unlocked(state, way_id) and _near_way(ways_by_id[way_id], map_id, tile):
				return {"way": {}, "refusal": String((ways_by_id[way_id] as Dictionary).get("hour_line", ""))}
	if _unlocked_count(state) == 0:
		return {"way": {}, "refusal": _line("no_way_unlocked")}
	return {"way": {}, "refusal": _line("not_at_way")}


func _unlocked_count(state: Dictionary) -> int:
	var count := 0
	for raw_id: Variant in way_order:
		if _is_unlocked(state, String(raw_id)):
			count += 1
	return count


func _near_site_for_payload(map_id: String, tile: Vector2i, payload: Dictionary) -> Dictionary:
	var requested := String(payload.get("way", payload.get("id", "")))
	if not requested.is_empty():
		if not ways_by_id.has(requested):
			return {}
		var way: Dictionary = ways_by_id[requested]
		if _near_way(way, map_id, tile):
			return way
		return {}
	for raw_id: Variant in way_order:
		var way: Dictionary = ways_by_id[String(raw_id)]
		if _near_way(way, map_id, tile):
			return way
	return {}


## Uses one hidden way in: finds the mark, agrees with the teacher or reads the
## old text. Costs the way's price and hour fit, and unlocks study at that
## place. The server owns the result.
func use_way(
	character: Dictionary,
	name: String,
	map_id: String,
	tile: Vector2i,
	payload: Dictionary,
	now: float,
	minute_of_day: int,
	health: int
) -> Dictionary:
	var state := ensure_state(character)
	var way := _near_site_for_payload(map_id, tile, payload)
	if way.is_empty():
		return _refuse(_line("no_way_here"))
	var way_id := String(way.get("id", ""))
	if _is_unlocked(state, way_id):
		return _refuse(display_name(String(way.get("already_line", ""))))
	if not _in_hours(way, minute_of_day):
		return _refuse(display_name(String(way.get("hour_line", ""))))
	var price: Dictionary = way.get("price", {})
	if not _holds_price(name, price):
		return _refuse(display_name(String(way.get("price_line", _line("price_needed")))))
	var health_price := maxi(0, int(price.get("health", 0)))
	if health - health_price < 1:
		return _refuse(_line("cast_no_health"))
	_consume_price(name, price)
	var new_health := health - health_price
	var ways: Dictionary = state.get("ways", {})
	ways[way_id] = {"unlocked": true}
	state["ways"] = ways
	var line := display_name(String(way.get("unlock_line", "")))
	if String(way.get("kind", "")) == "teacher" and not display_name(String(way.get("agree_line", ""))).is_empty():
		line = display_name(String(way.get("agree_line", "")))
	state["attempts"] = int(state.get("attempts", 0)) + 1
	return {
		"ok": true,
		"refused": false,
		"changed": true,
		"line": line,
		"way_id": way_id,
		"way_kind": String(way.get("kind", "")),
		"unlocked": true,
		"health": new_health,
		"health_loss": maxi(0, health - new_health),
		"skill_line": _skill_line(state),
	}


## One study lesson at an unlocked way. Costs time, carries the way's risk and
## makes one server roll. Success raises progress; failure burns the effort and
## can cost health.
func study(
	character: Dictionary,
	name: String,
	map_id: String,
	tile: Vector2i,
	payload: Dictionary,
	now: float,
	minute_of_day: int,
	health: int
) -> Dictionary:
	var state := ensure_state(character)
	var spell_id := _spell_for(state, String(payload.get("spell", "")))
	if spell_id.is_empty() or not spells_by_id.has(spell_id):
		return _refuse(_line("no_such_spell"))
	var spell: Dictionary = spells_by_id[spell_id]
	if (state.get("known", []) as Array).has(spell_id):
		return _refuse(_line("already_known"))
	if now < float(state.get("study_ready_at", 0.0)):
		return _refuse(_line("too_soon"))
	var resolved := _study_way(state, payload, map_id, tile, minute_of_day)
	if not String(resolved.get("refusal", "")).is_empty():
		return _refuse(String(resolved.get("refusal", "")))
	var way: Dictionary = resolved.get("way", {})
	var before := int((state.get("progress", {}) as Dictionary).get(spell_id, 0))
	var chance := _chance(state, spell, before)
	var passed := _roll(chance)
	state["attempts"] = int(state.get("attempts", 0)) + 1
	state["study_time"] = float(state.get("study_time", 0.0)) + float(_mode("study_seconds", 30.0))
	state["study_ready_at"] = now + float(_mode("study_cooldown_seconds", 20.0))
	var skill_result := _skill_use(state)
	var progress_table: Dictionary = state.get("progress", {})
	var after := before
	var line := ""
	var new_health := health
	if passed:
		after = clampi(before + int(_mode("study_gain_percent", 6)), 0, _max_progress())
		line = _line("study_success")
	else:
		after = clampi(before - int(_mode("study_fail_loss_percent", 8)), 0, _max_progress())
		state["fails"] = int(state.get("fails", 0)) + 1
		var risk := maxi(0, int(way.get("risk_health", int(_mode("fail_health_loss", 2)))))
		new_health = maxi(1, health - risk)
		line = _line("study_failed")
	progress_table[spell_id] = after
	state["progress"] = progress_table
	return {
		"ok": passed,
		"refused": false,
		"changed": true,
		"line": line + " " + _plain_progress_line(spell_id, after),
		"spell": spell_id,
		"spell_name": display_name(String(spell.get("name", ""))),
		"way_id": String(way.get("id", "")),
		"progress": after,
		"chance": chance,
		"health": new_health,
		"health_loss": maxi(0, health - new_health),
		"skill_line": _skill_line(state),
		"level_up": bool(skill_result.get("level_up", false)),
	}


## One small practice. Every bit of practice raises progress by a small
## percentage, costs a short time and never burns the effort.
func practice(
	character: Dictionary,
	map_id: String,
	tile: Vector2i,
	payload: Dictionary,
	now: float,
	minute_of_day: int
) -> Dictionary:
	var state := ensure_state(character)
	var spell_id := _spell_for(state, String(payload.get("spell", "")))
	if spell_id.is_empty() or not spells_by_id.has(spell_id):
		return _refuse(_line("no_such_spell"))
	var spell: Dictionary = spells_by_id[spell_id]
	if (state.get("known", []) as Array).has(spell_id):
		return _refuse(_line("already_known"))
	if now < float(state.get("study_ready_at", 0.0)):
		return _refuse(_line("too_soon"))
	var resolved := _study_way(state, payload, map_id, tile, minute_of_day)
	if not String(resolved.get("refusal", "")).is_empty():
		return _refuse(String(resolved.get("refusal", "")))
	var way: Dictionary = resolved.get("way", {})
	var before := int((state.get("progress", {}) as Dictionary).get(spell_id, 0))
	var after := clampi(before + int(_mode("practice_step_percent", 2)), 0, _max_progress())
	var progress_table: Dictionary = state.get("progress", {})
	progress_table[spell_id] = after
	state["progress"] = progress_table
	state["attempts"] = int(state.get("attempts", 0)) + 1
	state["study_time"] = float(state.get("study_time", 0.0)) + float(_mode("practice_seconds", 10.0))
	state["study_ready_at"] = now + float(_mode("study_cooldown_seconds", 20.0))
	var skill_result := _skill_use(state)
	return {
		"ok": true,
		"refused": false,
		"changed": true,
		"line": _line("practice_line") + " " + _plain_progress_line(spell_id, after),
		"spell": spell_id,
		"spell_name": display_name(String(spell.get("name", ""))),
		"way_id": String(way.get("id", "")),
		"progress": after,
		"skill_line": _skill_line(state),
		"level_up": bool(skill_result.get("level_up", false)),
	}


func _plain_progress_line(spell_id: String, progress: int) -> String:
	var spell: Dictionary = spells_by_id.get(spell_id, {})
	return display_name(String(spell.get("name", ""))) + ": " + str(progress) + "%"


## The proof gate for the next rank: needs enough progress, the fitting place
## and hour, and for later ranks at least one cast of the earlier spell shown
## in play. One server roll. Failure loses some progress and can cost health.
func prove(
	character: Dictionary,
	name: String,
	map_id: String,
	tile: Vector2i,
	payload: Dictionary,
	now: float,
	minute_of_day: int,
	health: int
) -> Dictionary:
	var state := ensure_state(character)
	var spell_id := _spell_for(state, String(payload.get("spell", "")))
	if spell_id.is_empty() or not spells_by_id.has(spell_id):
		return _refuse(_line("no_such_spell"))
	var spell: Dictionary = spells_by_id[spell_id]
	if (state.get("known", []) as Array).has(spell_id):
		return _refuse(_line("already_known"))
	if bool((state.get("proofs", {}) as Dictionary).get(spell_id, false)):
		return _refuse(_line("proof_already"))
	var prereq := String(spell.get("prereq", ""))
	if not prereq.is_empty() and not (state.get("known", []) as Array).has(prereq):
		return _refuse(_line("not_ready_prereq"))
	var proof: Dictionary = spell.get("proof", {})
	var casts_needed := maxi(0, int(proof.get("casts", 0)))
	var casts_done := int((state.get("casts", {}) as Dictionary).get(prereq, 0)) if not prereq.is_empty() else 0
	if casts_done < casts_needed:
		return _refuse(_line("proof_needs_casts"))
	var before := int((state.get("progress", {}) as Dictionary).get(spell_id, 0))
	if before < int(proof.get("at", 0)):
		return _refuse(_line("not_ready_progress"))
	if now < float(state.get("study_ready_at", 0.0)):
		return _refuse(_line("too_soon"))
	var resolved := _study_way(state, payload, map_id, tile, minute_of_day)
	if not String(resolved.get("refusal", "")).is_empty():
		return _refuse(String(resolved.get("refusal", "")))
	var way: Dictionary = resolved.get("way", {})
	var chance := _chance(state, spell, before)
	var passed := _roll(chance)
	state["attempts"] = int(state.get("attempts", 0)) + 1
	state["study_time"] = float(state.get("study_time", 0.0)) + float(_mode("prove_seconds", 20.0))
	state["study_ready_at"] = now + float(_mode("study_cooldown_seconds", 20.0))
	var skill_result := _skill_use(state)
	var new_health := health
	var line := ""
	if passed:
		var proofs: Dictionary = state.get("proofs", {})
		proofs[spell_id] = true
		state["proofs"] = proofs
		line = _line("proof_success")
	else:
		var after := clampi(before - int(_mode("prove_fail_loss_percent", 10)), 0, _max_progress())
		var progress_table: Dictionary = state.get("progress", {})
		progress_table[spell_id] = after
		state["progress"] = progress_table
		state["fails"] = int(state.get("fails", 0)) + 1
		var risk := maxi(0, int(way.get("risk_health", int(_mode("fail_health_loss", 2)))))
		new_health = maxi(1, health - risk)
		line = _line("proof_failed")
	return {
		"ok": passed,
		"refused": false,
		"changed": true,
		"line": line,
		"spell": spell_id,
		"spell_name": display_name(String(spell.get("name", ""))),
		"way_id": String(way.get("id", "")),
		"proof": passed,
		"chance": chance,
		"health": new_health,
		"health_loss": maxi(0, health - new_health),
		"skill_line": _skill_line(state),
		"level_up": bool(skill_result.get("level_up", false)),
	}


## Settles a spell rank. Needs full progress, the proof, the earlier spell, the
## minimum study time and the price. One server roll; failure burns the price
## and part of the progress.
func learn(
	character: Dictionary,
	name: String,
	map_id: String,
	tile: Vector2i,
	payload: Dictionary,
	now: float,
	minute_of_day: int,
	health: int
) -> Dictionary:
	var state := ensure_state(character)
	var spell_id := _spell_for(state, String(payload.get("spell", "")))
	if spell_id.is_empty() or not spells_by_id.has(spell_id):
		return _refuse(_line("no_such_spell"))
	var spell: Dictionary = spells_by_id[spell_id]
	if (state.get("known", []) as Array).has(spell_id):
		return _refuse(_line("already_known"))
	var prereq := String(spell.get("prereq", ""))
	if not prereq.is_empty() and not (state.get("known", []) as Array).has(prereq):
		return _refuse(_line("not_ready_prereq"))
	var missing := _missing_part(state, spell)
	if not missing.is_empty():
		return _refuse(_part_gate_line(spell, missing))
	var before := int((state.get("progress", {}) as Dictionary).get(spell_id, 0))
	if before < int(spell.get("learn_at", _max_progress())):
		return _refuse(_line("not_ready_progress"))
	if not bool((state.get("proofs", {}) as Dictionary).get(spell_id, false)):
		return _refuse(_line("not_ready_proof"))
	if float(state.get("study_time", 0.0)) < float(spell.get("min_study_time", 0.0)):
		return _refuse(_line("not_ready_time"))
	if now < float(state.get("study_ready_at", 0.0)):
		return _refuse(_line("too_soon"))
	var resolved := _study_way(state, payload, map_id, tile, minute_of_day)
	if not String(resolved.get("refusal", "")).is_empty():
		return _refuse(String(resolved.get("refusal", "")))
	var way: Dictionary = resolved.get("way", {})
	var price: Dictionary = spell.get("price", {})
	if not _holds_price(name, price):
		return _refuse(_line("price_needed"))
	var health_price := maxi(0, int(price.get("health", 0)))
	if health - health_price < 1:
		return _refuse(_line("cast_no_health"))
	_consume_price(name, price)
	var new_health := health - health_price
	var chance := _chance(state, spell, before)
	var passed := _roll(chance)
	state["attempts"] = int(state.get("attempts", 0)) + 1
	state["study_time"] = float(state.get("study_time", 0.0)) + float(_mode("learn_seconds", 30.0))
	state["study_ready_at"] = now + float(_mode("study_cooldown_seconds", 20.0))
	var skill_result := _skill_use(state)
	var line := ""
	if passed:
		var known: Array = state.get("known", [])
		if not known.has(spell_id):
			known.append(spell_id)
		state["known"] = known
		var casts: Dictionary = state.get("casts", {})
		if not casts.has(spell_id):
			casts[spell_id] = 0
		state["casts"] = casts
		line = display_name(String(spell.get("learn_line", "")))
	else:
		var after := clampi(before - int(_mode("learn_fail_loss_percent", 25)), 0, _max_progress())
		var progress_table: Dictionary = state.get("progress", {})
		progress_table[spell_id] = after
		state["progress"] = progress_table
		state["fails"] = int(state.get("fails", 0)) + 1
		var risk := maxi(0, int(way.get("risk_health", int(_mode("fail_health_loss", 2)))))
		new_health = maxi(1, new_health - risk)
		line = _line("learn_failed")
	return {
		"ok": passed,
		"refused": false,
		"changed": true,
		"line": line,
		"spell": spell_id,
		"spell_name": display_name(String(spell.get("name", ""))),
		"way_id": String(way.get("id", "")),
		"learned": passed,
		"progress": int((state.get("progress", {}) as Dictionary).get(spell_id, 0)),
		"chance": chance,
		"health": new_health,
		"health_loss": maxi(0, health - new_health),
		"skill_line": _skill_line(state),
		"level_up": bool(skill_result.get("level_up", false)),
	}


## Finds the nearest closed door, gate or lever on this map within reach for
## the unlock spell. Returns the entry or {}.
func _unlock_target(map_id: String, tile: Vector2i, reach: int) -> Dictionary:
	if interactives == null:
		return {}
	var best: Dictionary = {}
	var best_gap := 9999
	for raw: Variant in interactives.entries:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = raw
		if String(entry.get("map", "")) != map_id:
			continue
		var effect: Dictionary = entry.get("effect", {})
		if not ["open_close", "open", "close"].has(String(effect.get("kind", ""))):
			continue
		var entry_id := String(entry.get("id", ""))
		if interactives.is_open(entry_id):
			continue
		var gap := absi(int(entry.get("x", 0)) - tile.x) + absi(int(entry.get("y", 0)) - tile.y)
		if gap <= reach and gap < best_gap:
			best = entry
			best_gap = gap
	return best


func _expire_state(state: Dictionary, now: float) -> bool:
	var active: Array = state.get("active", [])
	if active.is_empty():
		return false
	var keep: Array = []
	var changed := false
	for raw: Variant in active:
		if typeof(raw) != TYPE_DICTIONARY:
			changed = true
			continue
		var row: Dictionary = raw
		if now >= float(row.get("expires_at", 0.0)):
			changed = true
			var revert_id := String(row.get("revert_interactive", ""))
			if not revert_id.is_empty() and interactives != null and interactives.is_open(revert_id):
				interactives.set_open(revert_id, false)
			continue
		keep.append(row)
	if changed:
		state["active"] = keep
	return changed


## Expires active magic through the party on the server tick. A held lock closes
## again when its moment ends. Returns true when any state or object changed.
func advance_magic(party: Dictionary, now: float) -> bool:
	if typeof(party) != TYPE_DICTIONARY:
		return false
	var changed := false
	var chars: Variant = party.get("characters", {})
	if typeof(chars) != TYPE_DICTIONARY:
		return false
	for raw_role: Variant in chars:
		var raw_char: Variant = (chars as Dictionary)[raw_role]
		if typeof(raw_char) != TYPE_DICTIONARY:
			continue
		var character: Dictionary = raw_char
		if not character.has(STATE_FIELD):
			continue
		var state := ensure_state(character)
		if _expire_state(state, now):
			changed = true
	return changed


## Casts a learned spell. Every price, cooldown, per-day limit, short duration
## and effect is checked and owned here. Returns the action result and, when
## health changes, the new health.
func cast(
	party: Dictionary,
	character: Dictionary,
	role: String,
	name: String,
	map_id: String,
	tile: Vector2i,
	payload: Dictionary,
	now: float,
	health: int,
	health_max: int
) -> Dictionary:
	var state := ensure_state(character)
	var expired := _expire_state(state, now)
	var spell_id := _spell_for(state, String(payload.get("spell", "")))
	if spell_id.is_empty() or not spells_by_id.has(spell_id):
		return _refuse(_line("no_such_spell"))
	if not (state.get("known", []) as Array).has(spell_id):
		return _refuse(_line("not_learned"))
	var spell: Dictionary = spells_by_id[spell_id]
	var missing := _missing_part(state, spell)
	if not missing.is_empty():
		return _refuse(_part_gate_line(spell, missing))
	if now < float(state.get("cast_ready_at", 0.0)):
		return _refuse(_line("cast_cooldown"))
	var effect := String(spell.get("effect", ""))
	var limit: Dictionary = spell.get("limit", {})
	var active: Array = state.get("active", [])
	var max_active := maxi(1, int(_mode("max_active", 1)))
	if not active.is_empty() and active.size() >= max_active:
		return _refuse(_line("cast_active_limit"))
	var per_day := maxi(0, int(limit.get("per_day", 0)))
	var day_seconds := maxf(1.0, float(_mode("day_seconds", 1440.0)))
	var day := int(floor(now / day_seconds))
	var day_uses: Dictionary = state.get("day_uses", {})
	var used_today := 0
	if day_uses.has(spell_id) and typeof(day_uses[spell_id]) == TYPE_DICTIONARY:
		var use_row: Dictionary = day_uses[spell_id]
		if int(use_row.get("day", -1)) == day:
			used_today = int(use_row.get("count", 0))
	if per_day > 0 and used_today >= per_day:
		return _refuse(_line("cast_day_limit"))
	var reach := maxi(0, int(limit.get("range", 0)))
	var target_id := ""
	var target_x := tile.x
	var target_y := tile.y
	if effect == "unlock":
		var target := _unlock_target(map_id, tile, reach)
		if target.is_empty():
			return _refuse(display_name(String(spell.get("refusal", ""))))
		target_id = String(target.get("id", ""))
		target_x = int(target.get("x", tile.x))
		target_y = int(target.get("y", tile.y))
	elif effect == "wound":
		if health >= health_max:
			return _refuse(_line("wound_full"))
	elif effect == "sound":
		if payload.has("x") and payload.has("y"):
			target_x = int(payload.get("x", tile.x))
			target_y = int(payload.get("y", tile.y))
		var map = maps.get(map_id, null)
		if map == null or target_x < 0 or target_y < 0 or target_x >= int(map.width) or target_y >= int(map.height):
			return _refuse(_line("cast_bad_target"))
		if absi(target_x - tile.x) + absi(target_y - tile.y) > reach:
			return _refuse(_line("cast_bad_target"))
	var price: Dictionary = spell.get("price", {})
	if not _holds_price(name, price):
		return _refuse(_line("cast_no_price"))
	var health_price := maxi(0, int(price.get("health", 0)))
	if health - health_price < 1:
		return _refuse(_line("cast_no_health"))
	if _failed_today(state, now) >= int(part_tuning.get("failed_cast_daily_limit", 1)):
		return _refuse(_line("cast_failed_limit"))
	_consume_price(name, price)
	var new_health := health - health_price
	var chance := _cast_chance(state)
	var passed := _roll(chance)
	if not passed:
		var failed_part := String(payload.get("part", "theory"))
		if not parts_by_id.has(failed_part) or failed_part == "feel":
			failed_part = "theory"
		var raw_ways: Variant = (parts_by_id.get(failed_part, {}) as Dictionary).get("ways", [])
		if typeof(raw_ways) != TYPE_ARRAY or not (raw_ways as Array).has("failed_cast"):
			failed_part = "theory"
		var before_part := int(_part_values(state, spell_id).get(failed_part, 0))
		var cap := int(part_tuning.get("max_part_value", 100))
		var after_part := clampi(before_part + _part_gain_for("failed_cast"), 0, cap)
		_write_part_value(state, spell_id, failed_part, after_part)
		var fail_loss := maxi(0, int(part_tuning.get("failed_cast_health_loss", 0)))
		new_health = maxi(1, health - health_price - fail_loss)
		state["cast_ready_at"] = now + float(part_tuning.get("failed_cast_wait_seconds", 0.0))
		state["fails"] = int(state.get("fails", 0)) + 1
		state["attempts"] = int(state.get("attempts", 0)) + 1
		_note_failed_cast(state, now)
		var fail_skill := _skill_use(state)
		return {
			"ok": false,
			"refused": false,
			"changed": true,
			"cast_failed": true,
			"line": _format_part_line("cast_failed_line", spell, failed_part, after_part),
			"spell": spell_id,
			"spell_name": display_name(String(spell.get("name", ""))),
			"part": failed_part,
			"part_name": _part_name(failed_part),
			"part_value": after_part,
			"knowledge_gain": after_part - before_part,
			"chance": chance,
			"health": new_health,
			"health_loss": maxi(0, health - new_health),
			"wait": float(part_tuning.get("failed_cast_wait_seconds", 0.0)),
			"failed_today": _failed_today(state, now),
			"skill_line": _skill_line(state),
			"level_up": bool(fail_skill.get("level_up", false)),
		}
	var line := display_name(String(spell.get("line", "")))
	var active_id := ""
	if effect == "unlock":
		if interactives != null:
			interactives.set_open(target_id, true)
		active_id = "magic-" + str(active.size() + 1) + "-" + spell_id
		active.append(
			{
				"id": active_id,
				"spell": spell_id,
				"effect": effect,
				"map": map_id,
				"x": target_x,
				"y": target_y,
				"radius": reach,
				"expires_at": now + float(limit.get("seconds", 30.0)),
				"revert_interactive": target_id,
				"line": line,
			}
		)
	elif effect == "light":
		active_id = "magic-" + str(active.size() + 1) + "-" + spell_id
		active.append(
			{
				"id": active_id,
				"spell": spell_id,
				"effect": effect,
				"map": map_id,
				"x": tile.x,
				"y": tile.y,
				"radius": maxi(1, int(limit.get("range", 1))),
				"expires_at": now + float(limit.get("seconds", 40.0)),
				"revert_interactive": "",
				"line": line,
			}
		)
	elif effect == "sound":
		active_id = "magic-" + str(active.size() + 1) + "-" + spell_id
		active.append(
			{
				"id": active_id,
				"spell": spell_id,
				"effect": effect,
				"map": map_id,
				"x": target_x,
				"y": target_y,
				"radius": 1,
				"expires_at": now + float(limit.get("seconds", 20.0)),
				"revert_interactive": "",
				"line": line,
			}
		)
	elif effect == "wound":
		var heal := mini(maxi(0, int(limit.get("heal", 0))), health_max - new_health)
		new_health += heal
		line = display_name(String(spell.get("line", ""))) + " Health +" + str(heal) + "."
	if effect != "wound" and active.is_empty():
		state["active"] = active
	state["cast_ready_at"] = now + float(price.get("cooldown_seconds", 0.0))
	var casts: Dictionary = state.get("casts", {})
	casts[spell_id] = int(casts.get(spell_id, 0)) + 1
	state["casts"] = casts
	if per_day > 0:
		day_uses[spell_id] = {"day": day, "count": used_today + 1}
		state["day_uses"] = day_uses
	var skill_result := _skill_use(state)
	return {
		"ok": true,
		"refused": false,
		"changed": true,
		"line": line,
		"spell": spell_id,
		"spell_name": display_name(String(spell.get("name", ""))),
		"effect": effect,
		"active_id": active_id,
		"target_interactive": target_id,
		"target_x": target_x,
		"target_y": target_y,
		"health": new_health,
		"health_loss": maxi(0, health - new_health),
		"heal": maxi(0, new_health - health + health_price),
		"chance": chance,
		"skill_line": _skill_line(state),
		"level_up": bool(skill_result.get("level_up", false)),
	}


## The viewing player's own part knowledge for every spell, the failed casts
## used today and the wait time left before the next cast. The server sends
## only these numbers; the panel never guesses or predicts a value.
func build_self_knowledge(state: Dictionary, now: float) -> Dictionary:
	var spell_rows: Array = []
	for raw_id: Variant in spell_order:
		var spell_id := String(raw_id)
		var spell: Dictionary = spells_by_id[spell_id]
		var values := _part_values(state, spell_id)
		var part_rows: Array = []
		for raw_pid: Variant in part_order:
			var pid := String(raw_pid)
			part_rows.append(
				{
					"id": pid,
					"name": _part_name(pid),
					"value": int(values.get(pid, 0)),
					"next_threshold": _part_requirement(spell, pid),
				}
			)
		spell_rows.append(
			{
				"id": spell_id,
				"name": display_name(String(spell.get("name", ""))),
				"parts": part_rows,
			}
		)
	var limit := maxi(0, int(part_tuning.get("failed_cast_daily_limit", 0)))
	return {
		"spells": spell_rows,
		"daily_casts_used": clampi(_failed_today(state, now), 0, limit),
		"daily_cast_limit": limit,
		"wait_seconds_left": roundf(maxf(0.0, float(state.get("cast_ready_at", 0.0)) - now) * 10.0) / 10.0,
	}


func _site_row(way: Dictionary, state: Dictionary, map_id: String, tile: Vector2i, minute_of_day: int) -> Dictionary:
	var way_id := String(way.get("id", ""))
	var gap := absi(tile.x - int(way.get("x", 0))) + absi(tile.y - int(way.get("y", 0)))
	return {
		"id": way_id,
		"kind": String(way.get("kind", "")),
		"name": display_name(String(way.get("name", ""))),
		"name_raw": String(way.get("name", "")),
		"verb": display_name(String(way.get("verb", ""))),
		"line": display_name(String(way.get("line", ""))),
		"map": String(way.get("map", "")),
		"x": int(way.get("x", 0)),
		"y": int(way.get("y", 0)),
		"radius": maxi(1, int(way.get("radius", 1))),
		"gap": gap,
		"here": map_id == String(way.get("map", "")) and gap <= maxi(1, int(way.get("radius", 1))),
		"unlocked": _is_unlocked(state, way_id),
		"in_hours": _in_hours(way, minute_of_day),
		"hours_text": _hours_text(way),
		"hour_line": display_name(String(way.get("hour_line", ""))),
		"price_text": _price_text(way.get("price", {})),
		"price_line": display_name(String(way.get("price_line", ""))),
		"unlock_line": display_name(String(way.get("unlock_line", ""))),
	}


func _spell_view_row(spell: Dictionary, state: Dictionary, study_time: float) -> Dictionary:
	var spell_id := String(spell.get("id", ""))
	var known: Array = state.get("known", [])
	var learned := known.has(spell_id)
	var progress_value := int((state.get("progress", {}) as Dictionary).get(spell_id, 0))
	var prereq := String(spell.get("prereq", ""))
	var proof: Dictionary = spell.get("proof", {})
	var part_values := _part_values(state, spell_id)
	var part_rows: Array = []
	for raw_pid: Variant in part_order:
		var pid := String(raw_pid)
		var part_cfg: Dictionary = parts_by_id[pid]
		var need := _part_requirement(spell, pid)
		var value := int(part_values.get(pid, 0))
		part_rows.append(
			{
				"id": pid,
				"name": _part_name(pid),
				"value": value,
				"required": need,
				"met": value >= need,
				"ways": (part_cfg.get("ways", []) as Array).duplicate(),
				"practice_allowed": bool(part_cfg.get("practice_allowed", false)),
				"way_line": display_name(String(part_cfg.get("way_line", ""))),
				"practice_line": display_name(String(part_cfg.get("practice_line", ""))),
			}
		)
	var missing := _missing_part(state, spell)
	return {
		"id": spell_id,
		"rank": int(spell.get("rank", 1)),
		"name": display_name(String(spell.get("name", ""))),
		"name_raw": String(spell.get("name", "")),
		"effect": String(spell.get("effect", "")),
		"effect_name": display_name(String(spell.get("effect_name", ""))),
		"line": display_name(String(spell.get("line", ""))),
		"learn_line": display_name(display_name(String(spell.get("learn_line", "")))),
		"refusal": display_name(display_name(String(spell.get("refusal", "")))),
		"proof_line": display_name(String(spell.get("proof_line", ""))),
		"parts": part_rows,
		"parts_met": missing.is_empty(),
		"missing_part": String(missing.get("id", "")),
		"missing_part_name": String(missing.get("name", "")),
		"missing_part_line": "" if missing.is_empty() else _part_gate_line(spell, missing),
		"learned": learned,
		"progress": _max_progress() if learned else progress_value,
		"learn_at": int(spell.get("learn_at", _max_progress())),
		"min_study_time": float(spell.get("min_study_time", 0.0)),
		"study_time": study_time,
		"study_time_met": study_time >= float(spell.get("min_study_time", 0.0)),
		"prereq": prereq,
		"prereq_name": display_name(String((spells_by_id.get(prereq, {}) as Dictionary).get("name", ""))),
		"prereq_known": prereq.is_empty() or known.has(prereq),
		"proof_at": int(proof.get("at", 0)),
		"proof_casts": int(proof.get("casts", 0)),
		"proof_done": bool((state.get("proofs", {}) as Dictionary).get(spell_id, false)),
		"casts": int((state.get("casts", {}) as Dictionary).get(spell_id, 0)),
		"price_text": _price_text(spell.get("price", {}), true),
		"limit_text": _limit_text(spell),
		"limit_seconds": float(spell.get("limit", {}).get("seconds", 0.0)),
		"limit_range": int(spell.get("limit", {}).get("range", 0)),
		"limit_per_day": int(spell.get("limit", {}).get("per_day", 0)),
		"limit_heal": int(spell.get("limit", {}).get("heal", 0)),
	}


## Builds the magic view for the panel, prompts and the 3D world. Hidden ways
## that are not near the player are never listed. No raw server clock is put
## into the view: a countdown is only a rounded remaining value.
func build_view(
	party: Dictionary,
	character: Dictionary,
	actor_role: String,
	map_id: String,
	tile: Vector2i,
	now: float,
	minute_of_day: int
) -> Dictionary:
	var state := ensure_state(character)
	var near: Array = []
	var unlocked_ways: Array = []
	for raw_id: Variant in way_order:
		var way: Dictionary = ways_by_id[String(raw_id)]
		var row := _site_row(way, state, map_id, tile, minute_of_day)
		if bool(row.get("here", false)):
			near.append(row)
		if bool(row.get("unlocked", false)):
			unlocked_ways.append(row)
	var spell_rows: Array = []
	var study_time := float(state.get("study_time", 0.0))
	for raw_id: Variant in spell_order:
		spell_rows.append(_spell_view_row(spells_by_id[String(raw_id)], state, study_time))
	var next_spell := _next_spell_id(state)
	var next_progress := 0
	var next_name := ""
	if not next_spell.is_empty():
		next_progress = int((state.get("progress", {}) as Dictionary).get(next_spell, 0))
		next_name = display_name(String((spells_by_id[next_spell] as Dictionary).get("name", "")))
	var active_rows: Array = []
	var chars: Variant = party.get("characters", {}) if typeof(party) == TYPE_DICTIONARY else {}
	if typeof(chars) == TYPE_DICTIONARY:
		for raw_role: Variant in chars:
			var raw_char: Variant = (chars as Dictionary)[raw_role]
			if typeof(raw_char) != TYPE_DICTIONARY:
				continue
			var other := ensure_state(raw_char)
			for raw_effect: Variant in other.get("active", []):
				if typeof(raw_effect) != TYPE_DICTIONARY:
					continue
				var effect: Dictionary = raw_effect
				if String(effect.get("map", "")) != map_id:
					continue
				var remaining := maxf(0.0, float(effect.get("expires_at", 0.0)) - now)
				if remaining <= 0.0:
					continue
				var spell: Dictionary = spells_by_id.get(String(effect.get("spell", "")), {})
				active_rows.append(
					{
						"id": String(effect.get("id", "")),
						"spell": String(effect.get("spell", "")),
						"name": display_name(String(spell.get("name", ""))),
						"effect": String(effect.get("effect", "")),
						"map": map_id,
						"x": int(effect.get("x", 0)),
						"y": int(effect.get("y", 0)),
						"radius": int(effect.get("radius", 1)),
						"remaining": roundf(remaining * 10.0) / 10.0,
						"line": String(effect.get("line", "")),
						"owner_role": String(raw_role),
					}
				)
	var ready_in := roundf(maxf(0.0, float(state.get("study_ready_at", 0.0)) - now) * 10.0) / 10.0
	var cast_ready_in := roundf(maxf(0.0, float(state.get("cast_ready_at", 0.0)) - now) * 10.0) / 10.0
	var part_ready_in := roundf(maxf(0.0, float(state.get("part_ready_at", 0.0)) - now) * 10.0) / 10.0
	var part_time := float(state.get("part_time", 0.0))
	var skill_line := _skill_line(state)
	var lines_out: Array = []
	lines_out.append(skill_line)
	if unlocked_ways.is_empty():
		lines_out.append(_line("no_way_unlocked"))
	else:
		lines_out.append("Study time: " + str(roundf(study_time * 10.0) / 10.0) + " seconds.")
		if next_spell.is_empty():
			lines_out.append("You know every spell in this data.")
		else:
			lines_out.append(next_name + ": " + str(next_progress) + "% progress.")
	for raw: Variant in active_rows:
		lines_out.append(String((raw as Dictionary).get("name", "")) + ": " + str(float((raw as Dictionary).get("remaining", 0.0))) + "s left.")
	return {
		"near": near,
		"ways": unlocked_ways,
		"spells": spell_rows,
		"next_spell": next_spell,
		"next_spell_name": next_name,
		"progress": next_progress,
		"study_time": roundf(study_time * 10.0) / 10.0,
		"part_time": roundf(part_time * 10.0) / 10.0,
		"ready_in": ready_in,
		"part_ready_in": part_ready_in,
		"cast_ready_in": cast_ready_in,
		"self": build_self_knowledge(state, now),
		"cast_chance": _cast_chance(state),
		"failed_casts_today": _failed_today(state, now),
		"failed_cast_daily_limit": int(part_tuning.get("failed_cast_daily_limit", 0)),
		"active": active_rows,
		"ways_unlocked": unlocked_ways.size(),
		"known": (state.get("known", []) as Array).duplicate(),
		"skill": skill_line,
		"skill_id": skill_id,
		"skill_name": display_name(skill_name),
		"lines": lines_out,
		"text": "\n".join(PackedStringArray(lines_out)),
		"tune": {
			"study_gain": int(part_tuning.get("study_gain", 1)),
			"teacher_gain": int(part_tuning.get("teacher_gain", 1)),
			"book_gain": int(part_tuning.get("book_gain", 1)),
			"practice_gain": int(part_tuning.get("practice_gain", 1)),
			"witness_gain": int(part_tuning.get("witness_gain", 1)),
			"failed_cast_gain": int(part_tuning.get("failed_cast_gain", 1)),
			"max_part_value": int(part_tuning.get("max_part_value", 100)),
			"cast_success_chance": int(part_tuning.get("cast_success_chance", 85)),
			"failed_cast_health_loss": int(part_tuning.get("failed_cast_health_loss", 0)),
			"failed_cast_daily_limit": int(part_tuning.get("failed_cast_daily_limit", 0)),
			"practice_step_percent": int(_mode("practice_step_percent", 2)),
			"study_gain_percent": int(_mode("study_gain_percent", 6)),
			"study_fail_loss_percent": int(_mode("study_fail_loss_percent", 8)),
			"prove_fail_loss_percent": int(_mode("prove_fail_loss_percent", 10)),
			"learn_fail_loss_percent": int(_mode("learn_fail_loss_percent", 25)),
			"study_cooldown_seconds": float(_mode("study_cooldown_seconds", 20.0)),
			"max_progress": _max_progress(),
		},
	}
