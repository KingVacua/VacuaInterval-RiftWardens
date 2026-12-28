extends SceneTree
## Headless check of the creature intelligence ladder. It fails when a creature
## is missing a field, sits on a map that does not exist, uses a tier outside
## the six, or lets a rare tier appear at a common rate. It also proves higher
## tiers are harder to notice, harder to fight and worth more progress, that
## awareness picks the reaction without a menu, that daylight hides some
## creatures, that an ancient beast is recorded once and cannot be farmed, and
## that a saved meeting record survives a round trip through saved data.
##
##   godot --headless --path game --script res://tests/creatures_check.gd
##
## Prints "CREATURES OK" and exits 0, or lists the failures and exits 1.

const WorldCreatures := preload("res://server/world_creatures.gd")
const WorldPets := preload("res://server/world_pets.gd")
const MapLoader := preload("res://world/map.gd")
const Method := preload("res://rpg/method.gd")

const CREATURES_PATH := "res://world/creatures.json"
const PETS_PATH := "res://world/pets.json"
const AREAS_PATH := "res://world/areas.json"

var failures: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var doc := _read_json(CREATURES_PATH)
	if doc.is_empty():
		_fail("creatures.json is missing or invalid")
		_finish()
		return
	var pets := _read_json(PETS_PATH)
	var maps := _world_maps()
	if maps.is_empty():
		_fail("areas.json did not load any maps")
		_finish()
		return
	_test_real_data(doc, pets, maps)
	_test_broken_data(doc, pets, maps)
	var table := WorldCreatures.new()
	table.set_seed(20261227)
	var areas_doc := _read_json(AREAS_PATH)
	var area_list: Array = areas_doc.get("areas", []) if typeof(areas_doc.get("areas", [])) == TYPE_ARRAY else []
	if not table.setup_areas(area_list, maps):
		_fail("the world creature table did not load the ladder: " + str(table.errors))
	else:
		_test_notice_and_reactions(table, maps)
		_test_daylight(table)
		_test_behaviour_choices(table)
		_test_meeting_record_and_ancient_limit(table, pets)
		_test_taming_and_pets(table, maps, pets)
	_finish()


func _finish() -> void:
	if failures.is_empty():
		print("CREATURES OK")
		quit(0)
		return
	for line: String in failures:
		printerr("CREATURES FAIL: " + line)
	quit(1)


func _fail(line: String) -> void:
	failures.append(line)


func _check(condition: bool, line: String) -> void:
	if not condition:
		_fail(line)


func _read_json(path: String) -> Dictionary:
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		return {}
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	return parsed


func _world_maps() -> Dictionary:
	var maps: Dictionary = {}
	var areas_doc := _read_json(AREAS_PATH)
	var raw_areas: Variant = areas_doc.get("areas", [])
	if typeof(raw_areas) != TYPE_ARRAY:
		return maps
	for raw: Variant in raw_areas:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var area: Dictionary = raw
		var map = MapLoader.new()
		var file_path := String(area.get("file", ""))
		if map.load_file(file_path):
			maps[String(area.get("id", ""))] = map
	return maps


func _all_creatures(doc: Dictionary) -> Array:
	var out: Array = []
	for key: String in ["creatures", "ladder_creatures"]:
		var raw: Variant = doc.get(key, [])
		if typeof(raw) == TYPE_ARRAY:
			out.append_array(raw as Array)
	return out


func _test_real_data(doc: Dictionary, pets: Dictionary, maps: Dictionary) -> void:
	var errors: Array = WorldCreatures.validate_config(doc, maps, pets)
	if not errors.is_empty():
		_fail("the real creature ladder has errors: " + str(errors))
	var raw_ladder: Variant = doc.get("intelligence_ladder", [])
	if typeof(raw_ladder) != TYPE_ARRAY or (raw_ladder as Array).size() != 6:
		_fail("the intelligence ladder does not have six tiers")
		return
	var expected_ids := ["normal", "monster", "cryptid", "fabled", "ancient", "hybrid"]
	var pet_ranks: Array = pets.get("intelligence", []) if typeof(pets.get("intelligence", [])) == TYPE_ARRAY else []
	var prev_chance := 1000.0
	var prev_progress := 0
	for index in 6:
		var row: Dictionary = raw_ladder[index]
		var tid := String(row.get("id", ""))
		_check(tid == String(expected_ids[index]), "tier " + str(index + 1) + " is not in the required order: " + tid)
		_check(int(row.get("rank", 0)) == index + 1, "tier rank is wrong: " + tid)
		if index < pet_ranks.size() and typeof(pet_ranks[index]) == TYPE_DICTIONARY:
			_check(
				String((pet_ranks[index] as Dictionary).get("name", "")) == String(row.get("name", "")),
				"tier name does not match the pet rank ladder: " + tid
			)
		var chance := float(row.get("appearance_chance", 0.0))
		_check(chance < prev_chance, "a higher tier does not appear less often: " + tid)
		prev_chance = chance
		var progress := int(row.get("progress_multiplier", 0))
		_check(progress > prev_progress, "a higher tier is not worth more progress: " + tid)
		prev_progress = progress
		if index >= 2:
			var common := float((raw_ladder[0] as Dictionary).get("appearance_chance", 0.0))
			_check(chance * 4.0 <= common, "a rare tier appears at a common rate: " + tid)
	_check(prev_progress >= 20, "the top tier is not worth far more progress than the first")
	var places: Dictionary = {}
	for raw: Variant in _all_creatures(doc):
		var creature: Dictionary = raw
		for place: Variant in creature.get("habitat", []):
			places[String(place)] = true
	for place2: String in ["wild", "wood", "shore", "town edge"]:
		_check(places.has(place2), "no creature has habitat " + place2)
	_check(bool((raw_ladder[4] as Dictionary).get("once_per_character", false)), "the ancient beast is not once per character")


func _test_broken_data(doc: Dictionary, pets: Dictionary, maps: Dictionary) -> void:
	var missing := doc.duplicate(true)
	(missing["creatures"][0] as Dictionary).erase("teaches")
	var missing_errors: Array = WorldCreatures.validate_config(missing, maps, pets)
	_check(not missing_errors.is_empty(), "a creature missing a field did not fail the check")
	var bad_map := doc.duplicate(true)
	(bad_map["creatures"][0] as Dictionary)["habitat"] = ["nowhere"]
	var map_errors: Array = WorldCreatures.validate_config(bad_map, maps, pets)
	_check(not map_errors.is_empty(), "a creature on a map that does not exist did not fail the check")
	var bad_tier := doc.duplicate(true)
	(bad_tier["ladder_creatures"][0] as Dictionary)["tier"] = "dragon"
	var tier_errors: Array = WorldCreatures.validate_config(bad_tier, maps, pets)
	_check(not tier_errors.is_empty(), "a creature with a tier outside the six did not fail the check")
	var bad_rate := doc.duplicate(true)
	(bad_rate["intelligence_ladder"][2] as Dictionary)["appearance_chance"] = float(
		(bad_rate["intelligence_ladder"][0] as Dictionary).get("appearance_chance", 0.0)
	)
	var rate_errors: Array = WorldCreatures.validate_config(bad_rate, maps, pets)
	_check(not rate_errors.is_empty(), "a rare tier at a common rate did not fail the check")
	var bad_ancient_rate := doc.duplicate(true)
	(bad_ancient_rate["intelligence_ladder"][4] as Dictionary)["appearance_chance"] = float(
		(bad_ancient_rate["intelligence_ladder"][0] as Dictionary).get("appearance_chance", 0.0)
	)
	var ancient_errors: Array = WorldCreatures.validate_config(bad_ancient_rate, maps, pets)
	_check(not ancient_errors.is_empty(), "an ancient beast at a common rate did not fail the check")


func _first_by_tier(table) -> Dictionary:
	var out: Dictionary = {}
	for raw_id: Variant in table.ladder_order:
		var cid := String(raw_id)
		var creature: Dictionary = table.creature_def(cid)
		var tier := String(creature.get("tier", ""))
		if not out.has(tier):
			out[tier] = cid
	return out


func _high_defender() -> Dictionary:
	return {
		"balance": 6,
		"wits": 6,
		"combat_level": 5,
		"defend_level": 5,
		"defend_tier": 5,
		"notice_tier": 5,
	}


func _low_defender() -> Dictionary:
	return {
		"balance": 1,
		"wits": 1,
		"combat_level": 1,
		"defend_level": 1,
		"defend_tier": 1,
		"notice_tier": 1,
	}


func _middle_defender() -> Dictionary:
	return {
		"balance": 4,
		"wits": 3,
		"combat_level": 3,
		"defend_level": 3,
		"defend_tier": 3,
		"notice_tier": 3,
	}


func _clear_day_env() -> Dictionary:
	return {
		"weather": "clear",
		"light": "day",
		"footing": "dry",
		"space": "open_road",
		"cover": 0,
		"walls": 0,
		"distance": "near",
		"timing": "idle",
	}


func _night_env() -> Dictionary:
	var env := _clear_day_env()
	env["light"] = "night"
	return env


func _test_notice_and_reactions(table, _maps: Dictionary) -> void:
	var by_tier := _first_by_tier(table)
	var env := _night_env()
	var prev := 100000
	for tier_id: String in WorldCreatures.TIER_ORDER:
		_check(by_tier.has(tier_id), "no creature fills tier " + tier_id)
		if not by_tier.has(tier_id):
			continue
		var cid := String(by_tier[tier_id])
		var high: Dictionary = table.notice_read(_high_defender(), cid, env, 50)
		_check(bool(high.get("ok", false)), "the awareness read failed for " + cid)
		var chance := int(high.get("chance", -1))
		_check(chance < prev, "a higher tier is not harder to notice than the one before: " + cid)
		prev = chance
		var low: Dictionary = table.notice_read(_low_defender(), cid, env, 50)
		_check(int(low.get("chance", 0)) <= chance, "a low-awareness player notices more than a high-awareness player: " + cid)
		var creature: Dictionary = table.creature_def(cid)
		var reactions: Dictionary = creature.get("reactions", {})
		var low_band: Dictionary = table.notice_read(_low_defender(), cid, env, 50)
		var mid_band: Dictionary = table.notice_read(_middle_defender(), cid, env, 50)
		var high_band: Dictionary = table.notice_read(_high_defender(), cid, env, 50)
		_check(String(low_band.get("band", "")) == "low", "the low awareness band is wrong for " + cid)
		_check(String(mid_band.get("band", "")) == "middle", "the middle awareness band is wrong for " + cid)
		_check(String(high_band.get("band", "")) == "high", "the high awareness band is wrong for " + cid)
		_check(String(low_band.get("reaction", "")) == String(reactions.get("low", "")), "low reaction not used for " + cid)
		_check(String(mid_band.get("reaction", "")) == String(reactions.get("middle", "")), "middle reaction not used for " + cid)
		_check(String(high_band.get("reaction", "")) == String(reactions.get("high", "")), "high reaction not used for " + cid)


func _test_daylight(table) -> void:
	var cid := ""
	for raw_id: Variant in table.ladder_order:
		var id := String(raw_id)
		var creature: Dictionary = table.creature_def(id)
		if not bool(creature.get("visible_in_daylight", true)):
			cid = id
			break
	_check(not cid.is_empty(), "no creature is hidden in daylight for the check")
	if cid.is_empty():
		return
	var day: Dictionary = table.notice_read(_high_defender(), cid, _clear_day_env(), 1)
	_check(not bool(day.get("noticed", true)), "a daylight-hidden creature was noticed in daylight: " + cid)
	var night: Dictionary = table.notice_read(_high_defender(), cid, _night_env(), 1)
	_check(bool(night.get("noticed", false)), "a daylight-hidden creature could not be noticed at night: " + cid)


func _pick_roll_for(table, state: Dictionary, map_id: String, env: Dictionary, now: float, creature_id: String) -> float:
	var candidates: Array = table.eligible_creatures(map_id, state, env, now)
	var total := 0.0
	var before := 0.0
	var target := 0.0
	for raw: Variant in candidates:
		var c: Dictionary = raw
		var tier: Dictionary = table.ladder_by_id.get(String(c.get("tier", "")), {})
		var weight := maxf(0.0, float(tier.get("appearance_chance", 0.0)))
		total += weight
		if String(c.get("id", "")) == creature_id:
			target = before + weight * 0.5
		before += weight
	if total <= 0.0:
		return 0.0
	return clampf(target / total * 100.0, 0.0, 99.9)


func _aware_character() -> Dictionary:
	var character: Dictionary = Method.new_character()
	character["stats"] = {"wits": 6}
	character["skills"] = {"notice": {"uses": 2000}}
	character["skill_tiers"] = {"notice": {"tier": 5}, "guarding": {"tier": 5}}
	character["progress_skills"] = {"guarding": {"level": 5, "experience": 0}}
	return character


func _test_meeting_record_and_ancient_limit(table, _pets: Dictionary) -> void:
	var normal_id := "wild creature 1"
	var ancient_id := "old_stone_boar"
	var normal_char: Dictionary = Method.new_character()
	var normal_result: Dictionary = table.try_encounter(
		normal_char, "wild", _clear_day_env(), 1000.0,
		{"selection": 0.0, "chance": 0.0, "notice": 1}
	)
	_check(bool(normal_result.get("met", false)), "a normal encounter did not happen")
	_check(normal_char.has(WorldCreatures.STATE_FIELD), "a meeting did not save on the character")
	var normal_record: Dictionary = normal_result.get("record", {})
	_check(String(normal_record.get("creature", "")) == normal_id, "the world did not pick the normal creature")
	var normal_progress := int(normal_result.get("progress", 0))
	_check(normal_progress > 0, "a noticed first meeting gave no progress")
	# The saved record survives a JSON save and load.
	var saved_text := JSON.stringify(normal_char)
	var loaded: Variant = JSON.parse_string(saved_text)
	_check(typeof(loaded) == TYPE_DICTIONARY, "the character state did not serialize")
	if typeof(loaded) == TYPE_DICTIONARY:
		var records: Array = table.encounters_of(loaded)
		_check(records.size() == 1, "the saved meeting record did not survive the round trip")
		var view: Dictionary = table.encounters_view(loaded)
		_check(not (view.get("seen", []) as Array).is_empty(), "the saved meeting is missing from the encounter view")
	# An ancient beast appears only at night, gives far more progress and is never offered again.
	var ancient_char: Dictionary = _aware_character()
	var night := _night_env()
	var ancient_state: Dictionary = table.state_of(ancient_char)
	var selection := _pick_roll_for(table, ancient_state, "wild", night, 2000.0, ancient_id)
	var ancient_result: Dictionary = table.try_encounter(
		ancient_char, "wild", night, 2000.0,
		{"selection": selection, "chance": 0.0, "notice": 1}
	)
	_check(bool(ancient_result.get("met", false)), "the ancient beast encounter did not happen")
	_check(String(ancient_result.get("creature", "")) == ancient_id, "the server did not pick the ancient beast when its chance came")
	_check(String(ancient_result.get("tier", "")) == "ancient", "the ancient beast did not use its own tier")
	_check(int(ancient_result.get("progress", 0)) > normal_progress * 20, "the ancient beast is not worth far more progress")
	var ancient_saved: Dictionary = table.state_of(ancient_char)
	_check((ancient_saved.get("seen", {}) as Dictionary).has(ancient_id), "the ancient beast meeting was not recorded")
	var after: Array = table.eligible_creatures("wild", ancient_saved, night, 9000.0)
	for raw: Variant in after:
		_check(String((raw as Dictionary).get("id", "")) != ancient_id, "an ancient beast can be met again and farmed")
	# A second roll must never pick the ancient beast again.
	var again: Dictionary = table.try_encounter(
		ancient_char, "wild", night, 9000.0,
		{"selection": 99.9, "chance": 0.0, "notice": 1}
	)
	if bool(again.get("met", false)):
		_check(String(again.get("creature", "")) != ancient_id, "an ancient beast appeared a second time for the same character")



func _test_behaviour_choices(table) -> void:
	var by_tier := _first_by_tier(table)
	var same_approach: Dictionary = _middle_defender()
	var env := _night_env()
	var prev_action := ""
	var seen_ranges: Dictionary = {}
	for tier_id: String in WorldCreatures.TIER_ORDER:
		_check(by_tier.has(tier_id), "no creature fills tier for behaviour " + tier_id)
		if not by_tier.has(tier_id):
			continue
		var cid := String(by_tier[tier_id])
		var tier: Dictionary = table.ladder_by_id.get(tier_id, {})
		var choice: Dictionary = table.behaviour_choice(cid, same_approach, env, 50)
		_check(bool(choice.get("ok", false)), "the tier behaviour choice failed for " + cid)
		var action := String(choice.get("action", ""))
		_check(not action.is_empty(), "a tier has no behaviour action: " + tier_id)
		_check(action != prev_action, "a tier makes the same choice under the same approach as the tier below: " + tier_id)
		_check(not String(choice.get("flee_or_fight", "")).is_empty(), "a tier has no flee or fight choice: " + tier_id)
		_check(not String(choice.get("group_behaviour", "")).is_empty(), "a tier has no group behaviour: " + tier_id)
		_check(String(choice.get("line", "")).begins_with("PLACEHOLDER:"), "a tier behaviour line is not a placeholder: " + tier_id)
		var raw_range: Dictionary = tier.get("awareness_range", {})
		var range_key := str(int(raw_range.get("middle_at", 0))) + "/" + str(int(raw_range.get("high_at", 0)))
		_check(int(raw_range.get("middle_at", 0)) > 0 and int(raw_range.get("high_at", 0)) > int(raw_range.get("middle_at", 0)), "a tier has no ordered awareness range: " + tier_id)
		_check(not seen_ranges.has(range_key), "two tiers share the same awareness range: " + tier_id)
		seen_ranges[range_key] = true
		if tier_id == "hybrid":
			_check(not String(choice.get("copy", "")).is_empty(), "the created hybrid has no copied habit or wrong move")
		prev_action = action


func _tier_species(pets_doc: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	var species: Array = pets_doc.get("species", []) if typeof(pets_doc.get("species", [])) == TYPE_ARRAY else []
	for raw: Variant in species:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var row: Dictionary = raw
		var tier := String(row.get("intelligence", ""))
		if not out.has(tier):
			out[tier] = row
	return out


func _test_taming_and_pets(table, maps: Dictionary, pets_doc: Dictionary) -> void:
	var wild: Variant = maps.get("wild", null)
	if wild == null:
		_fail("no wild map for the pet check")
		return
	var pets = WorldPets.new()
	if not pets.setup(wild, PETS_PATH):
		_fail("the pet rules did not load: " + str(pets.errors))
		return
	pets.set_seed(17)
	var owner: Dictionary = Method.new_character()
	var owner_role := "owner_role"
	var house_map: String = String(pets.house_map)
	var house_tile: Vector2i = pets.house_tile
	var tiers: Array = pets_doc.get("intelligence", []) if typeof(pets_doc.get("intelligence", [])) == TYPE_ARRAY else []
	var low_approach := "lure"
	if not tiers.is_empty() and typeof(tiers[0]) == TYPE_DICTIONARY:
		low_approach = String((tiers[0] as Dictionary).get("tame_approach", "lure"))
	var species_by_tier := _tier_species(pets_doc)
	# Using the bottom tier's taming method on every higher tier fails.
	for index in range(1, WorldCreatures.TIER_ORDER.size()):
		var tier_id := String(WorldCreatures.TIER_ORDER[index])
		if not species_by_tier.has(tier_id):
			_fail("no pet species fills tier " + tier_id)
			continue
		var species_id := String((species_by_tier[tier_id] as Dictionary).get("id", ""))
		var wrong: Dictionary = pets.tame(owner, house_map, house_tile, species_id, low_approach, 10.0, "Owner", owner_role)
		_check(bool(wrong.get("refused", false)) or not bool(wrong.get("ok", true)), "the low tier taming method tamed a higher tier: " + tier_id)
	_check((pets.ensure_state(owner).get("list", []) as Array).is_empty(), "a failed low tier taming method still gave a pet")
	# A normal creature can be caught at the pet house, then fed and trained.
	if not species_by_tier.has("normal"):
		_fail("no normal pet species for the pet check")
		return
	var normal_species: Dictionary = species_by_tier["normal"]
	var normal_id := String(normal_species.get("id", ""))
	var capture_approach := String(normal_species.get("capture_approach", "calm"))
	for attempt in 80:
		pets.capture_wild(owner, house_map, house_tile, normal_id, capture_approach, 20.0, "Owner", owner_role)
		if not (pets.ensure_state(owner).get("list", []) as Array).is_empty():
			break
	var owner_state: Dictionary = pets.ensure_state(owner)
	if (owner_state.get("list", []) as Array).is_empty():
		_fail("the pet check could not catch a normal creature")
		return
	var pet: Dictionary = owner_state["list"][0]
	var pet_id := String(pet.get("id", ""))
	var pet_name := String(pet.get("name", ""))
	pet["loyalty"] = 30
	pet["bond"] = 20
	var fed: Dictionary = pets.feed_pet(owner, pet_id, house_map, house_tile, 30.0)
	_check(bool(fed.get("ok", false)) and int(pet.get("loyalty", 0)) > 30, "feeding did not grow pet loyalty")
	pet["loyalty"] = 30
	pet["bond"] = 20
	var party: Dictionary = {"characters": {owner_role: owner}}
	pets.advance_pets(party, {owner_role: true}, 30.0, 40.0)
	_check(int(pet.get("loyalty", 0)) > 30, "time together did not grow pet loyalty")
	pet["loyalty"] = 30
	pet["bond"] = 20
	pet["away_seconds"] = 0.0
	pet["away_loss_acc"] = 0.0
	pet["state"] = "home"
	pets.advance_pets(party, {}, 61.0, 100.0)
	_check(int(pet.get("loyalty", 0)) < 30, "being left did not lower pet loyalty")
	pet["loyalty"] = 30
	pet["bond"] = 20
	var hit: Dictionary = pets.hit_pet(owner, pet_id, 110.0, 1)
	_check(bool(hit.get("ok", false)) and int(pet.get("loyalty", 0)) < 30 and int(pet.get("bond", 0)) < 20, "being hit did not lower pet loyalty and bond")
	# A strayed pet can be caught again by another player and recovered.
	pet["loyalty"] = 30
	pet["bond"] = 20
	pet["state"] = "strayed"
	pet["map"] = house_map
	pet["x"] = pets.stray_tile.x
	pet["y"] = pets.stray_tile.y
	var catcher: Dictionary = Method.new_character()
	var catcher_role := "catcher_role"
	party["characters"][catcher_role] = catcher
	var catch_approach := String((normal_species.get("intelligence", "") as String))
	var catch_strategy := "quiet"
	for raw: Variant in tiers:
		if typeof(raw) == TYPE_DICTIONARY and String((raw as Dictionary).get("id", "")) == catch_approach:
			catch_strategy = String((raw as Dictionary).get("catch_approach", "quiet"))
	var caught: Dictionary = {}
	for attempt in 100:
		caught = pets.catch_stray(
			party, catcher, catcher_role, "Catcher", house_map, pets.stray_tile,
			pet_id, catch_strategy, 200.0, {owner_role: false}
		)
		if bool(caught.get("changed", false)):
			break
	_check(bool(caught.get("ok", false)) and bool(caught.get("changed", false)), "a strayed pet could not be caught and recovered")
	var catcher_list: Array = pets.ensure_state(catcher).get("list", [])
	_check(not catcher_list.is_empty() and String((catcher_list[0] as Dictionary).get("name", "")) == pet_name, "the recovered stray lost its name or new owner")
	_check((pets.ensure_state(owner).get("list", []) as Array).is_empty(), "the old owner still has the recovered stray")
