# gdlint: disable=max-returns, max-line-length, max-file-lines
extends RefCounted
## Server-owned pet pairing and created hybrid animals for the pet house.
##
## Two pets one player owns and keeps at home at the pet house can be paired to
## make one created hybrid animal. The server decides whether a pair is allowed,
## what the hybrid inherits and what it costs. The client only asks and shows
## the server answer.
##
## Inheritance is stated and viewable:
## - The name is built from both parent species names with the name pattern in
##   game/world/hybrids.json.
## - Each selected trait takes the higher parent value when a higher value
##   helps, and the lower parent value when a lower value helps. Each inherited
##   trait records the parent it came from.
## - One new trait neither parent has is added from the new trait table, chosen
##   by weight times the trait weight, with ties broken by trait id.
## - Every line of the hybrid record lists its parent or names the new trait as
##   coming from neither parent.
##
## A created hybrid trusts its maker first. Taming it uses the hybrid rank's
## maker's method: for the maker the server gives a chance bonus and lower step
## count, and for anyone else it uses the normal creator hybrid path.
##
## Every inherited trait and the one new trait also change real server-owned
## behaviour in play: speed, strength, upkeep, appetite, hardiness, focus and
## the new trait effect. The play numbers and effect lines live in the
## placeholder play block in game/world/hybrids.json.
##
## Every name, line and number lives in game/world/hybrids.json and is
## placeholder data for Jermont to tune later.

const CONFIG_PATH := "res://world/hybrids.json"
const Awareness := preload("res://fight/awareness.gd")
const MAX_FILE_BYTES := 131072
const HYBRID_STATE_FIELD := "hybrids"
const TUNING_KEYS := [
	"pairing_cooldown_seconds",
	"pair_hybrid_cooldown_seconds",
	"cost",
	"trait_weight",
	"trait_count",
	"new_trait_count",
	"bloodline_limit",
	"maker_tame_chance_bonus",
	"maker_tame_step_reduction",
]
const PLAY_NUMBER_KEYS := [
	"speed_step_seconds_saved_per_point",
	"speed_step_seconds_floor",
	"strength_catch_chance_per_point",
	"strength_catch_chance_floor",
	"upkeep_call_cost_saved_per_point",
	"appetite_baseline",
	"appetite_feed_loyalty_bonus_per_point",
	"appetite_feed_bond_bonus_every_points",
	"hardiness_hit_reduction_percent_per_point",
	"hardiness_hit_reduction_max_percent",
	"focus_notice_chance_at",
	"focus_awareness_middle_at",
	"focus_awareness_high_at",
	"focus_notice_seconds_base",
	"focus_notice_seconds_saved_per_point",
	"focus_notice_seconds_floor",
	"stitched_coat_feed_bond_bonus",
	"night_eyes_focus_bonus",
]
const PLAY_EFFECT_KEYS := ["speed", "strength", "upkeep", "appetite", "hardiness", "focus"]
const PLAY_NEW_EFFECT_KEYS := ["maker_ear", "stitched_coat", "night_eyes"]

var config: Dictionary = {}
var errors: Array = []
var pets = null
var tuning: Dictionary = {}
var created_species_id := ""
var created_species: Dictionary = {}
var traits: Array = []
var trait_by_id: Dictionary = {}
var new_traits: Array = []
var new_trait_by_id: Dictionary = {}
var species_traits: Dictionary = {}
var words: Dictionary = {}
var play: Dictionary = {}
var name_pattern := "%s x %s"


func setup(pets_for_hybrids, path := CONFIG_PATH) -> bool:
	_reset()
	if pets_for_hybrids == null:
		errors.append("hybrids need the pet rules")
		return false
	if not FileAccess.file_exists(path):
		errors.append("no hybrid data at " + path)
		return false
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		errors.append("cannot read hybrid data at " + path)
		return false
	if file.get_length() > MAX_FILE_BYTES:
		file.close()
		errors.append("hybrid data at " + path + " is too large")
		return false
	var text := file.get_as_text()
	file.close()
	var json := JSON.new()
	if json.parse(text) != OK:
		errors.append("hybrid data at " + path + " is not valid JSON")
		return false
	var parsed: Variant = json.data
	if typeof(parsed) != TYPE_DICTIONARY:
		errors.append("hybrid data at " + path + " is not a JSON object")
		return false
	config = parsed
	pets = pets_for_hybrids
	_read_config()
	if not errors.is_empty():
		return false
	var species := created_species.duplicate(true)
	species["pen_tile"] = {}
	pets.register_species(created_species_id, species)
	return true


func _reset() -> void:
	config = {}
	errors = []
	pets = null
	tuning = {}
	created_species_id = ""
	created_species = {}
	traits = []
	trait_by_id = {}
	new_traits = []
	new_trait_by_id = {}
	species_traits = {}
	words = {}
	play = {}
	name_pattern = "%s x %s"


func _read_config() -> void:
	var comment := String(config.get("comment", ""))
	if not comment.begins_with("PLACEHOLDER:"):
		errors.append("hybrid comment is not placeholder data")
	if not comment.contains("placeholder number"):
		errors.append("hybrid comment does not say every number is a placeholder number to tune later")
	var note := String(config.get("note", ""))
	if not note.begins_with("PLACEHOLDER:") or not note.contains("Jermont"):
		errors.append("hybrid note is not placeholder data naming Jermont")
	var raw_tuning: Variant = config.get("tuning", null)
	if typeof(raw_tuning) != TYPE_DICTIONARY:
		errors.append("hybrid data needs a tuning object")
		return
	tuning = raw_tuning
	for key: String in TUNING_KEYS:
		if not tuning.has(key):
			errors.append("hybrid tuning is missing " + key)
	var cooldown := float(tuning.get("pairing_cooldown_seconds", 0.0))
	var pair_cooldown := float(tuning.get("pair_hybrid_cooldown_seconds", 0.0))
	if cooldown <= 0.0:
		errors.append("hybrid pairing cooldown is not positive")
	if pair_cooldown <= 0.0:
		errors.append("hybrid pair cooldown is not positive")
	if int(tuning.get("cost", 0)) <= 0:
		errors.append("hybrid pairing cost is not positive")
	if int(tuning.get("trait_weight", 0)) <= 0:
		errors.append("hybrid trait weight is not positive")
	if int(tuning.get("trait_count", 0)) <= 0:
		errors.append("hybrid trait count is not positive")
	if int(tuning.get("new_trait_count", 0)) != 1:
		errors.append("hybrid new trait count must be one new trait")
	if int(tuning.get("bloodline_limit", 0)) <= 0:
		errors.append("hybrid bloodline limit is not positive")
	if int(tuning.get("maker_tame_chance_bonus", -1)) < 0:
		errors.append("hybrid maker tame chance bonus is negative")
	if int(tuning.get("maker_tame_step_reduction", -1)) < 0:
		errors.append("hybrid maker tame step reduction is negative")
	name_pattern = String(config.get("name_pattern", "%s x %s"))
	if not name_pattern.begins_with("PLACEHOLDER:") or not name_pattern.contains("%s"):
		errors.append("hybrid name pattern is not placeholder text with parent slots")
	var raw_created: Variant = config.get("created_species", null)
	if typeof(raw_created) != TYPE_DICTIONARY:
		errors.append("hybrid data needs a created_species object")
		return
	created_species = raw_created
	created_species_id = String(created_species.get("id", ""))
	if created_species_id.is_empty():
		errors.append("created hybrid species needs an id")
	if String(created_species.get("intelligence", "")) != "hybrid":
		errors.append("created hybrid species must use the hybrid intelligence rank")
	var raw_traits: Variant = config.get("traits", null)
	if typeof(raw_traits) != TYPE_ARRAY or (raw_traits as Array).is_empty():
		errors.append("hybrid data needs a trait list")
		return
	for raw: Variant in raw_traits:
		if typeof(raw) != TYPE_DICTIONARY:
			errors.append("a hybrid trait is not an object")
			continue
		var row: Dictionary = raw
		var tid := String(row.get("id", ""))
		if tid.is_empty() or trait_by_id.has(tid):
			errors.append("a hybrid trait has a bad or duplicate id: " + tid)
			continue
		if not String(row.get("name", "")).begins_with("PLACEHOLDER:"):
			errors.append("a hybrid trait name is not placeholder text: " + tid)
		if typeof(row.get("higher_is_better", null)) != TYPE_BOOL:
			errors.append("a hybrid trait needs a higher_is_better flag: " + tid)
		trait_by_id[tid] = row
		traits.append(row)
	if int(tuning.get("trait_count", 0)) > traits.size():
		errors.append("hybrid trait count is larger than the trait list")
	var raw_new: Variant = config.get("new_traits", null)
	if typeof(raw_new) != TYPE_ARRAY or (raw_new as Array).is_empty():
		errors.append("hybrid data needs a new trait list")
		return
	for raw2: Variant in raw_new:
		if typeof(raw2) != TYPE_DICTIONARY:
			errors.append("a hybrid new trait is not an object")
			continue
		var row2: Dictionary = raw2
		var nid := String(row2.get("id", ""))
		if nid.is_empty() or new_trait_by_id.has(nid):
			errors.append("a hybrid new trait has a bad or duplicate id: " + nid)
			continue
		if not String(row2.get("name", "")).begins_with("PLACEHOLDER:"):
			errors.append("a hybrid new trait name is not placeholder text: " + nid)
		if not String(row2.get("line", "")).begins_with("PLACEHOLDER:"):
			errors.append("a hybrid new trait line is not placeholder text: " + nid)
		if int(row2.get("weight", 0)) <= 0:
			errors.append("a hybrid new trait weight is not positive: " + nid)
		new_trait_by_id[nid] = row2
		new_traits.append(row2)
	var raw_species: Variant = config.get("species_traits", null)
	if typeof(raw_species) != TYPE_DICTIONARY:
		errors.append("hybrid data needs a species_traits object")
		return
	species_traits = raw_species
	for sid: String in pets.species_order:
		var species_row: Dictionary = pets.species_by_id.get(sid, {})
		if pets._intel_of(sid).get("id", "") == "hybrid":
			continue
		if not species_traits.has(sid):
			errors.append("hybrid data has no traits for pet species " + sid)
			continue
		var row3: Variant = species_traits[sid]
		if typeof(row3) != TYPE_DICTIONARY:
			errors.append("hybrid species traits are not an object for " + sid)
			continue
		for tid2: String in trait_by_id:
			if typeof((row3 as Dictionary).get(tid2, null)) != TYPE_INT and typeof((row3 as Dictionary).get(tid2, null)) != TYPE_FLOAT:
				errors.append("hybrid traits for " + sid + " are missing " + tid2)
	var raw_play: Variant = config.get("play", null)
	if typeof(raw_play) != TYPE_DICTIONARY:
		errors.append("hybrid data needs a play object")
		return
	play = raw_play
	var play_note := String(play.get("note", ""))
	if not play_note.begins_with("PLACEHOLDER:") or not play_note.contains("untuned") or not play_note.contains("Jermont"):
		errors.append("hybrid play note is not untuned placeholder data naming Jermont")
	for key: String in PLAY_NUMBER_KEYS:
		if not play.has(key):
			errors.append("hybrid play is missing " + key)
			continue
		if typeof(play[key]) != TYPE_INT and typeof(play[key]) != TYPE_FLOAT:
			errors.append("hybrid play number is not a number: " + key)
			continue
		if float(play[key]) < 0.0:
			errors.append("hybrid play number is negative: " + key)
	for key: String in ["focus_low_action", "focus_middle_action", "focus_high_action"]:
		if not ["ignore", "flee", "fight"].has(String(play.get(key, ""))):
			errors.append("hybrid play focus action is bad: " + key)
	var play_lines: Variant = play.get("effect_lines", null)
	if typeof(play_lines) != TYPE_DICTIONARY:
		errors.append("hybrid play needs effect_lines")
	else:
		for key: String in PLAY_EFFECT_KEYS:
			var text := String((play_lines as Dictionary).get(key, ""))
			if not text.begins_with("PLACEHOLDER:"):
				errors.append("hybrid play effect line is not placeholder text: " + key)
	var new_play_lines: Variant = play.get("new_trait_effects", null)
	if typeof(new_play_lines) != TYPE_DICTIONARY:
		errors.append("hybrid play needs new_trait_effects")
	else:
		for key: String in PLAY_NEW_EFFECT_KEYS:
			var text2 := String((new_play_lines as Dictionary).get(key, ""))
			if not text2.begins_with("PLACEHOLDER:"):
				errors.append("hybrid play new trait effect line is not placeholder text: " + key)
	if not String(play.get("threat_line", "")).begins_with("PLACEHOLDER:"):
		errors.append("hybrid play threat_line is not placeholder text")
	var raw_words: Variant = config.get("lines", {})
	if typeof(raw_words) == TYPE_DICTIONARY:
		words = raw_words
	for key: String in [
		"success_line", "hybrid_made_line", "no_pair_pets_line", "same_pet_line",
		"not_owned_line", "not_at_house_line", "actor_too_far_line",
		"hybrid_parent_line", "pet_cooldown_line", "pair_cooldown_line",
		"bloodline_limit_line", "bloodline_depth_line", "related_line",
		"already_paired_line", "lineage_line", "cost_line", "no_shop_line",
	]:
		if String(words.get(key, "")).is_empty():
			errors.append("hybrid lines are missing " + key)
		elif key.ends_with("_line") and not String(words.get(key, "")).begins_with("PLACEHOLDER:") and not key.ends_with("parent_line"):
			errors.append("hybrid line is not placeholder text: " + key)


static func plain(raw: String) -> String:
	var text := raw.strip_edges()
	if text.begins_with("PLACEHOLDER:"):
		text = text.substr("PLACEHOLDER:".length()).strip_edges()
	return text


func _line(key: String, fallback := "") -> String:
	return plain(String(words.get(key, fallback)))


func _intel_of(species_id: String) -> Dictionary:
	if pets == null:
		return {}
	return pets._intel_of(species_id)


func _house_tile() -> Vector2i:
	return pets.house_tile if pets != null else Vector2i.ZERO


func _at_actor_house(map_id: String, tile: Vector2i) -> bool:
	if pets == null or map_id != pets.house_map:
		return false
	return absi(tile.x - pets.house_tile.x) + absi(tile.y - pets.house_tile.y) <= pets.house_radius


func _at_pet_house(record: Dictionary) -> bool:
	if pets == null:
		return false
	if String(record.get("state", "home")) != "home":
		return false
	if String(record.get("map", "")) != pets.house_map:
		return false
	var gap := absi(int(record.get("x", 0)) - pets.house_tile.x) + absi(int(record.get("y", 0)) - pets.house_tile.y)
	return gap <= pets.house_radius


func _is_hybrid(record: Dictionary) -> bool:
	if bool(record.get("is_hybrid", false)):
		return true
	var species_id := String(record.get("species", ""))
	if species_id == created_species_id:
		return true
	return String(_intel_of(species_id).get("id", "")) == "hybrid"


func _pet_state(character: Dictionary) -> Dictionary:
	var state: Dictionary = pets.ensure_state(character)
	var raw: Variant = state.get(HYBRID_STATE_FIELD, null)
	var clean := {"paired_at": {}, "made_at": {}}
	if typeof(raw) == TYPE_DICTIONARY:
		var source: Dictionary = raw
		for key: String in ["paired_at", "made_at"]:
			var rows: Variant = source.get(key, {})
			if typeof(rows) == TYPE_DICTIONARY:
				for raw_id: Variant in rows:
					var pid := String(raw_id)
					if pid.is_empty():
						continue
					var at := float((rows as Dictionary)[raw_id])
					if at >= 0.0:
						clean[key][pid] = at
	state[HYBRID_STATE_FIELD] = clean
	return state


func _find_pet(state: Dictionary, pet_id: String) -> Dictionary:
	for raw: Variant in state.get("list", []):
		if typeof(raw) == TYPE_DICTIONARY and String((raw as Dictionary).get("id", "")) == pet_id:
			return raw
	return {}


func _pair_key(a_id: String, b_id: String) -> String:
	return a_id + "|" + b_id if a_id < b_id else b_id + "|" + a_id


func _species_pair_key(a_species: String, b_species: String) -> String:
	return a_species + "|" + b_species if a_species < b_species else b_species + "|" + a_species


func _bloodline_key(a_species: String, b_species: String) -> String:
	return _species_pair_key(a_species, b_species)


func _depth_of(record: Dictionary) -> int:
	if not _is_hybrid(record):
		return 0
	return maxi(1, int(record.get("depth", 1)))


func _parent_traits(record: Dictionary) -> Dictionary:
	if _is_hybrid(record):
		var out: Dictionary = {}
		var raw_rows: Variant = record.get("traits", [])
		if typeof(raw_rows) == TYPE_ARRAY:
			for raw: Variant in raw_rows:
				if typeof(raw) != TYPE_DICTIONARY:
					continue
				var tid := String((raw as Dictionary).get("trait", ""))
				if trait_by_id.has(tid):
					out[tid] = int((raw as Dictionary).get("value", 0))
		for tid2: String in trait_by_id:
			if not out.has(tid2):
				out[tid2] = 0
		return out
	var species_id := String(record.get("species", ""))
	if species_traits.has(species_id) and typeof(species_traits[species_id]) == TYPE_DICTIONARY:
		return (species_traits[species_id] as Dictionary).duplicate(true)
	return {}


func _is_parent_child(parent: Dictionary, child: Dictionary) -> bool:
	var child_id := String(child.get("id", ""))
	if child_id.is_empty():
		return false
	var raw_parents: Variant = parent.get("parents", [])
	if typeof(raw_parents) != TYPE_ARRAY:
		return false
	for raw: Variant in raw_parents:
		if typeof(raw) == TYPE_DICTIONARY and String((raw as Dictionary).get("pet_id", "")) == child_id:
			return true
	return false


func _paired_with(record: Dictionary) -> String:
	return String(record.get("paired_with", ""))


func _format_line(key: String, fallback: String, values: Array) -> String:
	var text := _line(key, fallback)
	if not values.is_empty() and text.find("%") >= 0:
		return text % values
	return text


func _lineage_line(record: Dictionary, limit: int) -> String:
	var names := _parent_names(record)
	var first := String(names[0]) if names.size() > 0 else "none"
	var second := String(names[1]) if names.size() > 1 else "none"
	return _format_line(
		"lineage_line",
		"Lineage: depth %d of limit %d. Parents: %s and %s.",
		[_depth_of(record), limit, first, second]
	)


func _refuse(line: String) -> Dictionary:
	return {
		"ok": false,
		"refused": true,
		"changed": false,
		"line": line,
		"refusal": line,
		"ignored": line,
	}


func _play_num(key: String, fallback: float = 0.0) -> float:
	return float(play.get(key, fallback))


func _play_int(key: String, fallback: int = 0) -> int:
	return int(round(_play_num(key, float(fallback))))


func _num_text(value: float) -> String:
	return str(snappedf(value, 0.1))


func _play_text(group: String, key: String, fallback := "") -> String:
	var table: Variant = play.get(group, {})
	if typeof(table) == TYPE_DICTIONARY:
		return plain(String((table as Dictionary).get(key, fallback)))
	return plain(fallback)


## True for a saved created hybrid pet. Plain pets do not use the play effects.
func is_hybrid_record(record: Dictionary) -> bool:
	return _is_hybrid(record)


func _trait_value(record: Dictionary, trait_id: String) -> int:
	var raw_rows: Variant = record.get("traits", [])
	if typeof(raw_rows) != TYPE_ARRAY:
		return 0
	for raw: Variant in raw_rows:
		if typeof(raw) == TYPE_DICTIONARY and String((raw as Dictionary).get("trait", "")) == trait_id:
			return int((raw as Dictionary).get("value", 0))
	return 0


func _new_trait_id(record: Dictionary) -> String:
	var raw: Variant = record.get("new_trait", {})
	if typeof(raw) == TYPE_DICTIONARY:
		return String((raw as Dictionary).get("trait", ""))
	return ""


func _base_time_step() -> float:
	if pets == null:
		return 30.0
	return float(pets._tuning("time_together").get("seconds_per_step", 30.0))


func _base_call_cost() -> int:
	if pets == null:
		return 5
	return maxi(0, int(pets._tuning("loyalty").get("call_loyalty_cost", 5)))


func _base_feed_gains() -> Dictionary:
	if pets == null:
		return {"loyalty": 8, "bond": 3}
	var feed_cfg: Dictionary = pets._tuning("feed")
	var intel: Dictionary = _intel_of(created_species_id)
	return {
		"loyalty": maxi(1, int(round(float(feed_cfg.get("loyalty_gain", 8)) * float(intel.get("loyalty_step_percent", 100)) / 100.0))),
		"bond": maxi(1, int(round(float(feed_cfg.get("bond_gain", 3)) * float(intel.get("bond_step_percent", 100)) / 100.0))),
	}


func _base_hit_losses() -> Dictionary:
	if pets == null:
		return {"loyalty": 10, "bond": 6}
	var loyalty_cfg: Dictionary = pets._tuning("loyalty")
	return {
		"loyalty": maxi(1, int(loyalty_cfg.get("hit_loyalty_loss", 10))),
		"bond": maxi(0, int(loyalty_cfg.get("hit_bond_loss", 6))),
	}


## Speed changes the time-together timing. A faster hybrid settles in fewer
## seconds per step than the base pet rule, down to its placeholder floor.
func speed_step_seconds(record: Dictionary, base_seconds: float) -> float:
	if not _is_hybrid(record):
		return base_seconds
	var value := maxi(0, _trait_value(record, "speed"))
	var saved := float(value) * _play_num("speed_step_seconds_saved_per_point", 1.0)
	return maxf(_play_num("speed_step_seconds_floor", 5.0), base_seconds - saved)


## Strength makes a stray hybrid fight back, lowering another player's catch
## chance after the base chance is clamped.
func strength_catch_chance(record: Dictionary, base_chance: int) -> int:
	if not _is_hybrid(record):
		return base_chance
	var value := maxi(0, _trait_value(record, "strength"))
	var penalty := value * _play_int("strength_catch_chance_per_point", 2)
	return maxi(_play_int("strength_catch_chance_floor", 5), base_chance - penalty)


func strength_catch_penalty(record: Dictionary) -> int:
	if not _is_hybrid(record):
		return 0
	return maxi(0, _trait_value(record, "strength")) * _play_int("strength_catch_chance_per_point", 2)


## Upkeep lowers the loyalty cost of calling a pet back.
func upkeep_call_cost(record: Dictionary, base_cost: int) -> int:
	if not _is_hybrid(record):
		return base_cost
	var value := maxi(0, _trait_value(record, "upkeep"))
	var saved := value * _play_int("upkeep_call_cost_saved_per_point", 1)
	return maxi(0, base_cost - saved)


## Appetite raises the feed gains when the appetite value is lower.
func appetite_feed_gains(record: Dictionary, base_loyalty: int, base_bond: int) -> Dictionary:
	var out := {"loyalty": base_loyalty, "bond": base_bond}
	if not _is_hybrid(record):
		return out
	var value := maxi(0, _trait_value(record, "appetite"))
	var missing := maxi(0, _play_int("appetite_baseline", 8) - value)
	out["loyalty"] = base_loyalty + missing * _play_int("appetite_feed_loyalty_bonus_per_point", 1)
	var every := maxi(1, _play_int("appetite_feed_bond_bonus_every_points", 2))
	out["bond"] = base_bond + missing / every
	return out


## Hardiness lowers the loyalty and bond lost when a pet is hit.
func hardiness_hit_losses(record: Dictionary, base_loyalty: int, base_bond: int) -> Dictionary:
	var out := {"loyalty": base_loyalty, "bond": base_bond}
	if not _is_hybrid(record):
		return out
	var value := maxi(0, _trait_value(record, "hardiness"))
	var percent := mini(
		_play_int("hardiness_hit_reduction_max_percent", 60),
		value * _play_int("hardiness_hit_reduction_percent_per_point", 5)
	)
	if percent <= 0:
		return out
	out["loyalty"] = maxi(1, int(round(float(base_loyalty) * float(100 - percent) / 100.0))) if base_loyalty > 0 else 0
	out["bond"] = maxi(0, int(round(float(base_bond) * float(100 - percent) / 100.0)))
	return out


func new_trait_feed_bond_bonus(record: Dictionary) -> int:
	if not _is_hybrid(record) or _new_trait_id(record) != "stitched_coat":
		return 0
	return _play_int("stitched_coat_feed_bond_bonus", 1)


## Upkeep plus the maker's ear new trait decide the call loyalty cost.
func call_loyalty_cost(record: Dictionary, actor_role: String, base_cost: int) -> int:
	var cost := upkeep_call_cost(record, base_cost)
	if (
		_is_hybrid(record)
		and _new_trait_id(record) == "maker_ear"
		and not actor_role.is_empty()
		and String(record.get("maker_role", "")) == actor_role
	):
		return 0
	return cost


func _focus_env(env_state: Variant) -> Dictionary:
	var env := {
		"weather": "clear",
		"light": "day",
		"footing": "dry",
		"space": "open_road",
		"cover": 0,
		"walls": 0,
		"distance": "near",
		"timing": "idle",
	}
	if typeof(env_state) == TYPE_DICTIONARY:
		var source: Dictionary = env_state
		for key: String in env.keys():
			if source.has(key):
				env[key] = source[key]
	return env


func _focus_state(focus: int) -> Dictionary:
	return {
		"balance": 4,
		"wits": maxi(0, focus),
		"combat_level": 1,
		"defend_level": 1,
		"defend_tier": 1,
		"notice_tier": clampi(int(ceil(float(focus) / 2.0)), 1, 5),
	}


## Focus is awareness in play. The server reads the hybrid's own awareness
## through the shared awareness rule. It decides when the pet notices a threat
## while its owner is away and whether it ignores, flees or fights.
func focus_threat_choice(record: Dictionary, env_state: Variant = {}, roll := 50) -> Dictionary:
	if not _is_hybrid(record):
		return {}
	var base_focus := maxi(0, _trait_value(record, "focus"))
	var env := _focus_env(env_state)
	var bonus := 0
	if _new_trait_id(record) == "night_eyes":
		var light := String(env.get("light", "day"))
		if ["dusk", "night", "shadow"].has(light):
			bonus = _play_int("night_eyes_focus_bonus", 3)
	var focus := base_focus + bonus
	if focus <= 0:
		return {}
	var read: Dictionary = Awareness.read(
		_focus_state(focus),
		{"skill_level": 1, "tier_strength": 1},
		env,
		roll,
		Awareness.load_config()
	)
	if read.is_empty():
		return {}
	var chance := int(read.get("chance", 0))
	var noticed := chance >= _play_int("focus_notice_chance_at", 20)
	var band := "low"
	if chance >= _play_int("focus_awareness_high_at", 45):
		band = "high"
	elif chance >= _play_int("focus_awareness_middle_at", 32):
		band = "middle"
	var action := String(play.get("focus_" + band + "_action", "ignore"))
	if not noticed:
		action = String(play.get("focus_low_action", "ignore"))
	var notice_seconds := maxf(
		_play_num("focus_notice_seconds_floor", 5.0),
		_play_num("focus_notice_seconds_base", 60.0) - float(focus) * _play_num("focus_notice_seconds_saved_per_point", 2.0)
	)
	return {
		"ok": true,
		"focus": base_focus,
		"focus_bonus": bonus,
		"effective_focus": focus,
		"chance": chance,
		"noticed": noticed,
		"band": band,
		"action": action,
		"notice_seconds": notice_seconds,
		"outcome": String(read.get("outcome", "")),
		"reason_line": String(read.get("reason_line", "")),
		"env": env,
	}


func threat_line(threat: Dictionary) -> String:
	var raw := String(play.get("threat_line", ""))
	if raw.is_empty() or threat.is_empty():
		return ""
	return plain(raw % [
		int(threat.get("effective_focus", 0)),
		int(threat.get("chance", 0)),
		String(threat.get("band", "")),
		String(threat.get("action", "")),
	])


## Returns the plain effect rows for every trait and the new trait of one
## hybrid. The panel and the save record read the same server rows.
func play_details(record: Dictionary) -> Dictionary:
	var trait_rows: Array = []
	var effect_lines: Array = []
	var raw_traits: Variant = record.get("traits", [])
	if typeof(raw_traits) == TYPE_ARRAY:
		for raw: Variant in raw_traits:
			if typeof(raw) != TYPE_DICTIONARY:
				continue
			var row: Dictionary = raw
			var tid := String(row.get("trait", ""))
			var value := int(row.get("value", 0))
			var line := ""
			var effect_value: Variant = value
			var effect_base: Variant = null
			match tid:
				"speed":
					var base_step := _base_time_step()
					var actual_step := speed_step_seconds(record, base_step)
					line = _play_text("effect_lines", "speed", "") % [_num_text(actual_step), _num_text(base_step)]
					effect_value = actual_step
					effect_base = base_step
				"strength":
					var penalty := strength_catch_penalty(record)
					var floor_value := _play_int("strength_catch_chance_floor", 5)
					line = _play_text("effect_lines", "strength", "") % [penalty, floor_value]
					effect_value = penalty
					effect_base = floor_value
				"upkeep":
					var base_cost := _base_call_cost()
					var actual_cost := upkeep_call_cost(record, base_cost)
					line = _play_text("effect_lines", "upkeep", "") % [actual_cost, base_cost]
					effect_value = actual_cost
					effect_base = base_cost
				"appetite":
					var base_gains := _base_feed_gains()
					var gains := appetite_feed_gains(record, int(base_gains.get("loyalty", 0)), int(base_gains.get("bond", 0)))
					line = _play_text("effect_lines", "appetite", "") % [
						int(gains.get("loyalty", 0)), int(gains.get("bond", 0)),
						int(base_gains.get("loyalty", 0)), int(base_gains.get("bond", 0)),
					]
					effect_value = gains
					effect_base = base_gains
				"hardiness":
					var base_losses := _base_hit_losses()
					var losses := hardiness_hit_losses(record, int(base_losses.get("loyalty", 0)), int(base_losses.get("bond", 0)))
					line = _play_text("effect_lines", "hardiness", "") % [
						int(losses.get("loyalty", 0)), int(losses.get("bond", 0)),
						int(base_losses.get("loyalty", 0)), int(base_losses.get("bond", 0)),
					]
					effect_value = losses
					effect_base = base_losses
				"focus":
					var threat := focus_threat_choice(record, {"light": "day"}, 50)
					if not threat.is_empty():
						line = _play_text("effect_lines", "focus", "") % [
							int(threat.get("effective_focus", value)),
							_num_text(float(threat.get("notice_seconds", 0.0))),
							int(threat.get("chance", 0)),
							String(threat.get("action", "")),
						]
						effect_value = float(threat.get("notice_seconds", 0.0))
						effect_base = int(threat.get("chance", 0))
			if line.is_empty():
				continue
			var effect_row := row.duplicate(true)
			effect_row["effect_line"] = line
			effect_row["effect_value"] = effect_value
			effect_row["effect_base"] = effect_base
			trait_rows.append(effect_row)
			effect_lines.append(line)
	var new_row: Dictionary = {}
	var raw_new: Variant = record.get("new_trait", {})
	if typeof(raw_new) == TYPE_DICTIONARY:
		new_row = (raw_new as Dictionary).duplicate(true)
	var new_line := ""
	var new_value: Variant = 0
	match String(new_row.get("trait", "")):
		"maker_ear":
			new_line = _play_text("new_trait_effects", "maker_ear", "") % [_base_call_cost()]
			new_value = 0
		"stitched_coat":
			new_value = _play_int("stitched_coat_feed_bond_bonus", 1)
			new_line = _play_text("new_trait_effects", "stitched_coat", "") % [int(new_value)]
		"night_eyes":
			new_value = _play_int("night_eyes_focus_bonus", 3)
			new_line = _play_text("new_trait_effects", "night_eyes", "") % [int(new_value)]
	if not new_line.is_empty():
		new_row["effect_line"] = new_line
		new_row["effect_value"] = new_value
	return {
		"trait_effects": trait_rows,
		"trait_effect_lines": effect_lines,
		"new_trait": new_row,
		"new_trait_effect_line": new_line,
	}


func _attach_play_fields(record: Dictionary) -> void:
	var details := play_details(record)
	record["traits"] = (details.get("trait_effects", []) as Array).duplicate(true)
	record["trait_effects"] = (details.get("trait_effects", []) as Array).duplicate(true)
	record["trait_effect_lines"] = (details.get("trait_effect_lines", []) as Array).duplicate()
	record["new_trait"] = (details.get("new_trait", {}) as Dictionary).duplicate(true)
	record["new_trait_effect_line"] = String(details.get("new_trait_effect_line", ""))
	var lines: Array = (record.get("parent_lines", []) as Array).duplicate()
	lines.append_array(record.get("trait_lines", []))
	var new_trait_line := String(record.get("new_trait_line", ""))
	if not new_trait_line.is_empty():
		lines.append(new_trait_line)
	lines.append_array(record.get("trait_effect_lines", []))
	if not String(record.get("new_trait_effect_line", "")).is_empty():
		lines.append(String(record.get("new_trait_effect_line", "")))
	record["hybrid_lines"] = lines

## Pairs two pets owned by the character and kept at home at the pet house.
## Returns the action result and makes exactly one created hybrid pet on
## success. The shop wallet is charged the configured cost on success only.
func pair(
	character: Dictionary,
	actor_name: String,
	actor_role: String,
	map_id: String,
	tile: Vector2i,
	pet_a_id: String,
	pet_b_id: String,
	now: float,
	wallet: int,
	shop = null
) -> Dictionary:
	var state := _pet_state(character)
	if String(pet_a_id).is_empty() or String(pet_b_id).is_empty():
		return _refuse(_line("no_pair_pets_line", "Choose two pets to pair."))
	if String(pet_a_id) == String(pet_b_id):
		return _refuse(_line("same_pet_line", "Choose two different pets to pair."))
	var a := _find_pet(state, pet_a_id)
	var b := _find_pet(state, pet_b_id)
	if a.is_empty() or b.is_empty():
		return _refuse(_line("not_owned_line", "You do not own that pet."))
	if String(a.get("owner", "")) != actor_name or String(b.get("owner", "")) != actor_name:
		return _refuse(_line("not_owned_line", "You do not own that pet."))
	if not _at_actor_house(map_id, tile):
		return _refuse(_line("actor_too_far_line", "You are too far from the pet house to pair pets."))
	if not _at_pet_house(a) or not _at_pet_house(b):
		return _refuse(_line("not_at_house_line", "Both pets must be kept at home at the pet house to pair."))
	var hybrids_state: Dictionary = state.get(HYBRID_STATE_FIELD, {"paired_at": {}, "made_at": {}})
	var paired_at: Dictionary = hybrids_state.get("paired_at", {})
	var made_at: Dictionary = hybrids_state.get("made_at", {})
	var pet_cooldown := float(tuning.get("pairing_cooldown_seconds", 0.0))
	for pet_id: String in [pet_a_id, pet_b_id]:
		if paired_at.has(pet_id) and now - float(paired_at[pet_id]) < pet_cooldown:
			return _refuse(_line("pet_cooldown_line", "That pet was paired too recently. Wait for the pairing cooldown."))
	var pair_key := _pair_key(pet_a_id, pet_b_id)
	var pair_cooldown := float(tuning.get("pair_hybrid_cooldown_seconds", 0.0))
	if made_at.has(pair_key) and now - float(made_at[pair_key]) < pair_cooldown:
		return _refuse(_line("pair_cooldown_line", "A hybrid was already made from this pair too recently. Wait for the pair cooldown."))
	var species_a := String(a.get("species", ""))
	var species_b := String(b.get("species", ""))
	if _parent_traits(a).is_empty() or _parent_traits(b).is_empty():
		return _refuse(_line("not_owned_line", "You do not own that pet."))
	if _is_parent_child(a, b) or _is_parent_child(b, a):
		return _refuse(_line("related_line", "A parent and its own child cannot be paired."))
	if not _paired_with(a).is_empty() or not _paired_with(b).is_empty():
		return _refuse(_line("already_paired_line", "That pet is already in another pairing."))
	var bloodline := _bloodline_key(species_a, species_b)
	var limit := int(tuning.get("bloodline_limit", 0))
	var depth := maxi(_depth_of(a), _depth_of(b)) + 1
	if depth > limit:
		return _refuse(_format_line("bloodline_depth_line", "This pairing would make bloodline depth %d, over the limit of %d.", [depth, limit]))
	var cost := int(tuning.get("cost", 0))
	if shop == null:
		return _refuse(_line("no_shop_line", "The server owns the pairing cost."))
	if int(wallet) < cost:
		return _refuse(_line("cost_line", "The pairing cost is not met."))
	# Normalize the parents by pet id so the same pair gives the same result.
	var first := a
	var second := b
	if pet_b_id < pet_a_id:
		first = b
		second = a
	var hybrid := _make_hybrid(state, first, second, actor_name, actor_role, now, bloodline, depth)
	if hybrid.is_empty():
		return _refuse(_line("not_owned_line", "You do not own that pet."))
	first["paired_with"] = String(second.get("id", ""))
	second["paired_with"] = String(first.get("id", ""))
	shop.add_wallet(actor_name, -cost)
	paired_at[pet_a_id] = now
	paired_at[pet_b_id] = now
	made_at[pair_key] = now
	state[HYBRID_STATE_FIELD] = {"paired_at": paired_at, "made_at": made_at}
	var parent_names := String(first.get("name", "")) + " and " + String(second.get("name", ""))
	var line := _line("success_line", "The two pets accept the pairing. A created hybrid animal is made.")
	var made_line := _line("hybrid_made_line", "Created hybrid animal: %s. Parents: %s.")
	if made_line.contains("%s"):
		made_line = made_line % [String(hybrid.get("name", "")), parent_names]
	return {
		"ok": true,
		"refused": false,
		"changed": true,
		"line": line + " " + made_line,
		"pet_id": String(hybrid.get("id", "")),
		"hybrid": hybrid,
		"parents": hybrid.get("parents", []),
		"bloodline": bloodline,
		"depth": depth,
		"cost": cost,
		"wallet": int(wallet) - cost,
	}


func _make_hybrid(
	state: Dictionary,
	first: Dictionary,
	second: Dictionary,
	actor_name: String,
	actor_role: String,
	now: float,
	bloodline: String,
	depth: int
) -> Dictionary:
	var species_a := String(first.get("species", ""))
	var species_b := String(second.get("species", ""))
	var traits_a := _parent_traits(first)
	var traits_b := _parent_traits(second)
	if traits_a.is_empty() or traits_b.is_empty():
		return {}
	var species_name_a := _species_name(species_a)
	var species_name_b := _species_name(species_b)
	var hybrid_name := String(name_pattern) % [species_name_a, species_name_b]
	hybrid_name = plain(hybrid_name)
	var loyalty_cfg: Dictionary = pets._tuning("loyalty")
	var record: Dictionary = pets._new_pet(
		state,
		created_species_id,
		actor_name,
		actor_role,
		now,
		int(loyalty_cfg.get("start_loyalty", 20)),
		int(loyalty_cfg.get("start_bond", 8))
	)
	record["name"] = hybrid_name
	record["is_hybrid"] = true
	record["maker"] = actor_name
	record["maker_role"] = actor_role
	record["maker_tame_chance_bonus"] = int(tuning.get("maker_tame_chance_bonus", 0))
	record["maker_tame_step_reduction"] = int(tuning.get("maker_tame_step_reduction", 0))
	record["bloodline"] = bloodline
	record["depth"] = depth
	record["paired_at"] = now
	var parents: Array = [
		_parent_entry(first, species_name_a),
		_parent_entry(second, species_name_b),
	]
	record["parents"] = parents
	var parent_lines: Array = []
	for raw: Variant in parents:
		var parent: Dictionary = raw
		parent_lines.append("Parent: " + String(parent.get("name", "")) + " (" + String(parent.get("species_name", "")) + ").")
	record["parent_lines"] = parent_lines
	var lines: Array = []
	var name_line := {
		"field": "name",
		"value": hybrid_name,
		"parent": "both",
		"parent_pet_ids": [String(first.get("id", "")), String(second.get("id", ""))],
		"line": "Name: " + hybrid_name + " (built from " + species_name_a + " and " + species_name_b + ").",
	}
	lines.append(name_line)
	var selected: Array = []
	var trait_rows: Array = []
	var trait_lines: Array = []
	var count := int(tuning.get("trait_count", 0))
	for index in range(mini(count, traits.size())):
		var definition: Dictionary = traits[index]
		var tid := String(definition.get("id", ""))
		var higher_better := bool(definition.get("higher_is_better", true))
		var value_a := int(traits_a.get(tid, 0))
		var value_b := int(traits_b.get(tid, 0))
		var pick_first := value_a >= value_b if higher_better else value_a <= value_b
		var value := value_a if pick_first else value_b
		var parent_species := species_a if pick_first else species_b
		var parent_pet := first if pick_first else second
		var rule_word := "higher" if higher_better else "lower"
		var line_text := (
			"%s: %d (%s of %d and %d) from %s."
			% [plain(String(definition.get("name", tid))), value, rule_word, value_a, value_b, _species_name(parent_species)]
		)
		var trait_row := {
			"trait": tid,
			"name": plain(String(definition.get("name", tid))),
			"value": value,
			"higher_is_better": higher_better,
			"rule": rule_word,
			"parent": parent_species,
			"parent_pet": String(parent_pet.get("id", "")),
			"parent_name": String(parent_pet.get("name", "")),
			"line": line_text,
		}
		selected.append(trait_row)
		trait_rows.append(trait_row.duplicate(true))
		trait_lines.append(line_text)
		lines.append({
			"field": "trait:" + tid,
			"value": value,
			"parent": parent_species,
			"parent_pet": String(parent_pet.get("id", "")),
			"line": line_text,
		})
	var new_trait := _pick_new_trait(first, second)
	record["traits"] = trait_rows
	record["new_trait"] = new_trait
	var new_trait_line := "New trait: " + String(new_trait.get("name", "")) + " (neither parent has it). " + String(new_trait.get("line", ""))
	record["new_trait_line"] = new_trait_line
	lines.append({
		"field": "new_trait:" + String(new_trait.get("trait", "")),
		"value": String(new_trait.get("name", "")),
		"parent": "neither",
		"line": new_trait_line,
	})
	record["lines"] = lines
	record["trait_lines"] = trait_lines
	record["hybrid_lines"] = parent_lines + trait_lines + [new_trait_line]
	_attach_play_fields(record)
	return record


func _parent_entry(record: Dictionary, species_name: String) -> Dictionary:
	return {
		"pet_id": String(record.get("id", "")),
		"name": String(record.get("name", "")),
		"species": String(record.get("species", "")),
		"species_name": species_name,
		"depth": _depth_of(record),
	}


func _species_name(species_id: String) -> String:
	if pets == null:
		return species_id
	for raw: Variant in pets.species_order:
		if String(raw) == species_id:
			return pets._species_name(species_id)
	# Created species is registered outside the visible species order.
	if pets.species_by_id.has(species_id):
		return pets.display_name(String((pets.species_by_id[species_id] as Dictionary).get("name", species_id)))
	return species_id


func _pick_new_trait(first: Dictionary = {}, second: Dictionary = {}) -> Dictionary:
	var blocked: Dictionary = {}
	for parent: Dictionary in [first, second]:
		var parent_new := _new_trait_id(parent)
		if not parent_new.is_empty():
			blocked[parent_new] = true
	var weight_scale := int(tuning.get("trait_weight", 1))
	var best: Dictionary = {}
	var best_score := -1
	for raw: Variant in new_traits:
		var row: Dictionary = raw
		if blocked.has(String(row.get("id", ""))):
			continue
		var score := int(row.get("weight", 0)) * weight_scale
		if score > best_score or (score == best_score and String(row.get("id", "")) < String(best.get("id", "~"))):
			best_score = score
			best = row
	if best.is_empty():
		return {}
	return {
		"trait": String(best.get("id", "")),
		"name": plain(String(best.get("name", ""))),
		"line": plain(String(best.get("line", ""))),
		"weight": int(best.get("weight", 0)) * weight_scale,
		"parent": "neither",
		"neither_parent_has": true,
	}


## Adds the pairing settings and hybrid data to the pets view. The client only
## reads this view. No clock field is added, so a refused line leaves the view
## snapshot byte-identical.
func attach_view(
	pet_facts: Dictionary,
	character: Dictionary,
	map_id: String,
	tile: Vector2i,
	wallet: int,
	currency: String
) -> Dictionary:
	if pet_facts.is_empty() or pets == null:
		return pet_facts
	var out: Dictionary = pet_facts
	var state := _pet_state(character)
	var by_id: Dictionary = {}
	for raw: Variant in state.get("list", []):
		if typeof(raw) == TYPE_DICTIONARY:
			by_id[String((raw as Dictionary).get("id", ""))] = raw
	var rows_raw: Variant = out.get("pets", [])
	if typeof(rows_raw) == TYPE_ARRAY:
		for raw_row: Variant in rows_raw:
			if typeof(raw_row) != TYPE_DICTIONARY:
				continue
			var row: Dictionary = raw_row
			var record: Dictionary = by_id.get(String(row.get("id", "")), {})
			if record.is_empty() or not _is_hybrid(record):
				continue
			row["hybrid"] = true
			row["maker"] = String(record.get("maker", ""))
			row["parents"] = (record.get("parents", []) as Array).duplicate(true)
			row["parent_lines"] = (record.get("parent_lines", []) as Array).duplicate()
			var play_rows := play_details(record)
			row["traits"] = (play_rows.get("trait_effects", []) as Array).duplicate(true)
			row["trait_effects"] = (play_rows.get("trait_effects", []) as Array).duplicate(true)
			row["new_trait"] = (play_rows.get("new_trait", {}) as Dictionary).duplicate(true)
			row["trait_lines"] = (record.get("trait_lines", []) as Array).duplicate()
			row["trait_effect_lines"] = (play_rows.get("trait_effect_lines", []) as Array).duplicate()
			row["new_trait_line"] = String(record.get("new_trait_line", ""))
			row["new_trait_effect_line"] = String(play_rows.get("new_trait_effect_line", ""))
			var row_lines: Array = (record.get("parent_lines", []) as Array).duplicate()
			row_lines.append_array(record.get("trait_lines", []))
			if not String(record.get("new_trait_line", "")).is_empty():
				row_lines.append(String(record.get("new_trait_line", "")))
			row_lines.append_array(row.get("trait_effect_lines", []))
			if not String(row.get("new_trait_effect_line", "")).is_empty():
				row_lines.append(String(row.get("new_trait_effect_line", "")))
			row["hybrid_lines"] = row_lines
			row["hybrid_play"] = {
				"trait_effects": (play_rows.get("trait_effects", []) as Array).duplicate(true),
				"new_trait": (play_rows.get("new_trait", {}) as Dictionary).duplicate(true),
				"effect_lines": (play_rows.get("trait_effect_lines", []) as Array).duplicate(),
				"new_trait_effect_line": String(play_rows.get("new_trait_effect_line", "")),
			}
			var limit := int(tuning.get("bloodline_limit", 0))
			row["parent_names"] = _parent_names(record)
			row["depth"] = _depth_of(record)
			row["lineage_limit"] = limit
			row["lineage_line"] = _lineage_line(record, limit)
	var own_lines: Array = []
	for raw_row2: Variant in rows_raw if typeof(rows_raw) == TYPE_ARRAY else []:
		if typeof(raw_row2) == TYPE_DICTIONARY and bool((raw_row2 as Dictionary).get("hybrid", false)):
			for raw_line: Variant in (raw_row2 as Dictionary).get("hybrid_lines", []):
				own_lines.append(String(raw_line))
	out["pairing"] = {
		"enabled": true,
		"at_house": _at_actor_house(map_id, tile),
		"wallet": int(wallet),
		"cost": int(tuning.get("cost", 0)),
		"cost_currency": currency,
		"pairing_cooldown_seconds": float(tuning.get("pairing_cooldown_seconds", 0.0)),
		"pair_hybrid_cooldown_seconds": float(tuning.get("pair_hybrid_cooldown_seconds", 0.0)),
		"trait_weight": int(tuning.get("trait_weight", 1)),
		"trait_count": int(tuning.get("trait_count", 0)),
		"bloodline_limit": int(tuning.get("bloodline_limit", 0)),
		"hybrids_can_be_paired": true,
		"hybrids_cannot_be_paired": false,
		"maker_can_tame_easier": true,
		"rule_line": "Higher parent value wins where higher helps; lower parent value wins where lower helps; one new trait comes from neither parent.",
		"hybrid_lines": own_lines,
	}
	return out


func _parent_names(record: Dictionary) -> Array:
	var names: Array = []
	for raw: Variant in record.get("parents", []):
		if typeof(raw) == TYPE_DICTIONARY:
			names.append(String((raw as Dictionary).get("name", "")))
	return names


## Returns the taming rule numbers for one created hybrid and one actor role.
## The maker gets the maker's method easier: a chance bonus and fewer steps.
## Anyone else gets the normal created hybrid path.
func tame_numbers(character: Dictionary, hybrid: Dictionary, actor_role: String, approach: String) -> Dictionary:
	var intel := _intel_of(created_species_id)
	var needed := String(intel.get("tame_approach", ""))
	var maker := String(hybrid.get("maker_role", "")) == actor_role and not actor_role.is_empty()
	var taming_cfg: Dictionary = pets._tuning("tame")
	var taming: Dictionary = pets.ensure_state(character).get("taming", {})
	var entry: Dictionary = taming.get(created_species_id, {"steps": 0, "trust": 0, "ready_at": 0.0})
	var chance := int(intel.get("tame_chance_base", 50))
	chance += pets._skill_chance_bonus(pets.ensure_state(character), int(taming_cfg.get("skill_per_level", 6)))
	chance -= maxi(0, int(intel.get("rank", 1)) - 1) * int(taming_cfg.get("difficulty_per_rank", 7))
	chance += int(entry.get("trust", 0)) / 10
	if maker:
		chance += int(tuning.get("maker_tame_chance_bonus", 0))
	chance = pets._clamp_chance(chance, int(taming_cfg.get("chance_min", 10)), int(taming_cfg.get("chance_max", 92)))
	var steps := maxi(1, int(intel.get("tame_steps", 1)))
	if maker:
		steps = maxi(1, steps - int(tuning.get("maker_tame_step_reduction", 0)))
	return {
		"maker": maker,
		"approach": needed,
		"approach_ok": approach == needed,
		"chance": chance,
		"steps": steps,
		"normal_chance": int(intel.get("tame_chance_base", 50)) - maxi(0, int(intel.get("rank", 1)) - 1) * int(taming_cfg.get("difficulty_per_rank", 7)),
		"normal_steps": maxi(1, int(intel.get("tame_steps", 1))),
	}
