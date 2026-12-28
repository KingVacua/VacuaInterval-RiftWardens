# gdlint: disable=max-returns, max-line-length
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
## Every name, line and number lives in game/world/hybrids.json and is
## placeholder data for Jermont to tune later.

const CONFIG_PATH := "res://world/hybrids.json"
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
	var raw_words: Variant = config.get("lines", {})
	if typeof(raw_words) == TYPE_DICTIONARY:
		words = raw_words
	for key: String in [
		"success_line", "hybrid_made_line", "no_pair_pets_line", "same_pet_line",
		"not_owned_line", "not_at_house_line", "actor_too_far_line",
		"hybrid_parent_line", "pet_cooldown_line", "pair_cooldown_line",
		"bloodline_limit_line", "cost_line", "no_shop_line",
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


func _bloodline_count(state: Dictionary, key: String) -> int:
	var count := 0
	for raw: Variant in state.get("list", []):
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var record: Dictionary = raw
		if bool(record.get("is_hybrid", false)) and String(record.get("bloodline", "")) == key:
			count += 1
	return count


func _refuse(line: String) -> Dictionary:
	return {
		"ok": false,
		"refused": true,
		"changed": false,
		"line": line,
		"refusal": line,
		"ignored": line,
	}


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
	if _is_hybrid(a) or _is_hybrid(b):
		return _refuse(_line("hybrid_parent_line", "A created hybrid cannot be paired. Hybrids are made by craft, not by pairing hybrids."))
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
	if not species_traits.has(species_a) or not species_traits.has(species_b):
		return _refuse(_line("not_owned_line", "You do not own that pet."))
	var bloodline := _bloodline_key(species_a, species_b)
	var limit := int(tuning.get("bloodline_limit", 0))
	if _bloodline_count(state, bloodline) >= limit:
		return _refuse(_line("bloodline_limit_line", "This bloodline already holds its limit of hybrids."))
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
	var hybrid := _make_hybrid(state, first, second, actor_name, actor_role, now, bloodline)
	if hybrid.is_empty():
		return _refuse(_line("not_owned_line", "You do not own that pet."))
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
	bloodline: String
) -> Dictionary:
	var species_a := String(first.get("species", ""))
	var species_b := String(second.get("species", ""))
	if not species_traits.has(species_a) or not species_traits.has(species_b):
		return {}
	var traits_a: Dictionary = species_traits[species_a]
	var traits_b: Dictionary = species_traits[species_b]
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
	var new_trait := _pick_new_trait()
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
	return record


func _parent_entry(record: Dictionary, species_name: String) -> Dictionary:
	return {
		"pet_id": String(record.get("id", "")),
		"name": String(record.get("name", "")),
		"species": String(record.get("species", "")),
		"species_name": species_name,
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


func _pick_new_trait() -> Dictionary:
	var weight_scale := int(tuning.get("trait_weight", 1))
	var best: Dictionary = {}
	var best_score := -1
	for raw: Variant in new_traits:
		var row: Dictionary = raw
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
			row["traits"] = (record.get("traits", []) as Array).duplicate(true)
			row["new_trait"] = (record.get("new_trait", {}) as Dictionary).duplicate(true)
			row["trait_lines"] = (record.get("trait_lines", []) as Array).duplicate()
			row["new_trait_line"] = String(record.get("new_trait_line", ""))
			row["hybrid_lines"] = (record.get("hybrid_lines", []) as Array).duplicate()
			row["parent_names"] = _parent_names(record)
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
		"hybrids_cannot_be_paired": true,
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
