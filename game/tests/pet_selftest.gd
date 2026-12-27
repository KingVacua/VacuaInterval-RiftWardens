extends RefCounted
# gdlint: disable=max-file-lines
## Headless checks for the server-side pet system: the pet house, pet records,
## loyalty and bond, the stray timer, taming, capturing wild creatures,
## catching another player's stray, save/reconnect, per-intelligence difficulty
## and the absence of any car in the pet data.

const WorldRules := preload("res://server/world_rules.gd")
const StoreScript := preload("res://server/store.gd")
const RpgMethod := preload("res://rpg/method.gd")
const CHAPTER := "res://chapters/chapter_01.json"
const CONFIG_PATH := "res://world/pets.json"
const CHARACTER_ID := "char-0000000000000001"


static func run(root: Node, fail: Callable) -> void:
	_test_config_and_house(fail)
	_test_tame_loyalty_and_skill(fail)
	_test_stray_timer_and_call(fail)
	_test_capture_wild_and_intelligence(fail)
	_test_catch_stray_and_journal(fail)
	_test_save_reconnect(fail)


static func _new_rules():
	var rules = WorldRules.new()
	if not rules.start(CHAPTER):
		return null
	rules.join("Ash", 1)
	return rules


static func _character(rules, who := "Ash") -> Dictionary:
	var role := String(rules.players[who].get("role", ""))
	return RpgMethod.character(rules.party, role)


static func _send(rules, who: String, action: String, payload: Dictionary) -> Dictionary:
	var seq := int(rules.players[who].get("seq", 0)) + 1
	return rules.handle(who, action, payload, seq)


static func _json_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		return {}
	return json.data as Dictionary if typeof(json.data) == TYPE_DICTIONARY else {}


static func _at_house(rules, who := "Ash") -> void:
	if rules == null or rules.pets == null:
		return
	rules.players[who]["map"] = rules.pets.house_map
	rules.players[who]["x"] = rules.pets.house_tile.x
	rules.players[who]["y"] = rules.pets.house_tile.y
	rules.players[who]["path"] = []


static func _test_config_and_house(fail: Callable) -> void:
	var data := _json_file(CONFIG_PATH)
	if data.is_empty():
		fail.call("pets data could not be read at " + CONFIG_PATH)
		return
	var house: Dictionary = data.get("house", {})
	for key: String in ["id", "name", "map", "x", "y", "radius", "door_x", "door_y", "pen"]:
		if not house.has(key):
			fail.call("pets.json house is missing " + key)
	var pen: Array = house.get("pen", [])
	if pen.size() < 2:
		fail.call("pets.json house pen has too few tiles")
	var intel: Array = data.get("intelligence", [])
	if intel.size() != 6:
		fail.call("pets.json must hold the six intelligence ranks, got " + str(intel.size()))
	var last_rank := 0
	var last_tame := 0
	var last_capture := 0
	var last_steps := 0
	for raw: Variant in intel:
		var row: Dictionary = raw
		var rank := int(row.get("rank", 0))
		if rank <= last_rank:
			fail.call("intelligence ranks are not in order at " + String(row.get("id", "")))
		last_rank = rank
		if int(row.get("tame_difficulty", 0)) <= last_tame:
			fail.call("tame difficulty does not rise with intelligence")
		last_tame = int(row.get("tame_difficulty", 0))
		if int(row.get("capture_difficulty", 0)) <= last_capture:
			fail.call("capture difficulty does not rise with intelligence")
		last_capture = int(row.get("capture_difficulty", 0))
		if int(row.get("tame_steps", 0)) <= last_steps:
			fail.call("tame steps do not rise with intelligence")
		last_steps = int(row.get("tame_steps", 0))
		for key: String in ["name", "tame_approach", "capture_approach", "catch_approach", "behaviour"]:
			if String(row.get(key, "")).is_empty():
				fail.call("intelligence row is missing " + key)
		if String(row.get("catch_approach", "")) != "quiet":
			fail.call("a stray must always be caught close and quiet")
	# No car anywhere in the pet data: no car key, no car colour, no car species.
	for raw: Variant in data.get("species", []):
		var sp: Dictionary = raw
		if String(sp.get("colour", "")) == "car" or String(sp.get("shape", "")) == "car":
			fail.call("the pet data must never name a car")
		if String(sp.get("name", "")).to_lower().find("car") >= 0:
			fail.call("a pet species name mentions a car")
	if String(house.get("name", "")).to_lower().find("car") >= 0:
		fail.call("the pet house name mentions a car")
	if house.has("car") or house.has("cars"):
		fail.call("the pet house data must not have a car")
	var rules = _new_rules()
	if rules == null or rules.pets == null:
		fail.call("pet rules did not start")
		return
	if rules.pets.house_map != String(house.get("map", "")):
		fail.call("the pet house map does not match pets.json")
	if rules.pets.house_tile != Vector2i(int(house.get("x", -1)), int(house.get("y", -1))):
		fail.call("the pet house tile does not match pets.json")
	if not rules.pets._tile_ok(rules.pets.house_tile):
		fail.call("the pet house tile is not walkable wild ground")
	if not rules.pets._tile_ok(rules.pets.door_tile):
		fail.call("the pet house door tile is not walkable")
	if rules.pets.pen_tiles.size() < 2:
		fail.call("the pet house has no pen tiles")
	for raw: Variant in rules.pets.pen_tiles:
		if not rules.pets._tile_ok(raw):
			fail.call("a pet pen tile is not walkable")
	var view: Dictionary = rules.view("Ash")
	var pv: Dictionary = view.get("pets", {})
	if pv.is_empty():
		fail.call("the server view has no pets view")
		return
	if String((pv.get("house", {}) as Dictionary).get("map", "")) != rules.pets.house_map:
		fail.call("the pets view house map is wrong")
	if (pv.get("species", []) as Array).size() < 6:
		fail.call("the pets view does not list the species")
	if (pv.get("strategies", []) as Array).size() < 3:
		fail.call("the pets view does not list the strategies")
	if String(pv.get("text", "")).is_empty():
		fail.call("the pets view has no plain text")
	if not (pv.get("pets", []) as Array).is_empty():
		fail.call("a fresh character already owns pets")


static func _test_tame_loyalty_and_skill(fail: Callable) -> void:
	var rules = _new_rules()
	if rules == null or rules.pets == null:
		fail.call("tame check rules did not start")
		return
	_at_house(rules)
	rules.now_time = 100.0
	var wrong: Dictionary = _send(rules, "Ash", "pet_tame", {"species": "hearth_hound", "approach": "quiet"})
	if String(wrong.get("ignored", "")).is_empty():
		fail.call("taming with the wrong approach was not refused")
	var character := _character(rules)
	if not (rules.pets.ensure_state(character).get("list", []) as Array).is_empty():
		fail.call("a refused tame created a pet")
	rules.set_pet_seed(3)
	var views: Array = []
	for attempt in 40:
		var ans: Dictionary = _send(rules, "Ash", "pet_tame", {"species": "hearth_hound", "approach": "lure"})
		rules.now_time += 10.0
		views.append(ans)
		if not (rules.pets.ensure_state(character).get("list", []) as Array).is_empty():
			break
	var pets_list: Array = rules.pets.ensure_state(character).get("list", [])
	if pets_list.is_empty():
		fail.call("taming a normal creature never succeeded")
		return
	var pet: Dictionary = pets_list[0]
	if String(pet.get("owner", "")) != "Ash":
		fail.call("the tamed pet has the wrong owner")
	if String(pet.get("state", "")) != "home":
		fail.call("the tamed pet did not start at home")
	if int(pet.get("loyalty", 0)) <= 0 or int(pet.get("bond", 0)) <= 0:
		fail.call("the tamed pet has no loyalty or bond")
	if String(pet.get("species", "")) != "hearth_hound":
		fail.call("the tamed pet has the wrong species")
	var view: Dictionary = rules.view("Ash")
	var pv: Dictionary = view.get("pets", {})
	var rows: Array = pv.get("pets", [])
	if rows.size() != 1:
		fail.call("the pets view does not show the tamed pet")
		return
	var row: Dictionary = rows[0]
	if String(row.get("loyalty_word", "")).is_empty() or String(row.get("bond_word", "")).is_empty():
		fail.call("loyalty and bond are not shown in plain words")
	if String(row.get("loyalty_line", "")).find("Loyalty") < 0:
		fail.call("the loyalty line is missing the plain word Loyalty")
	if String(row.get("bond_line", "")).find("Bond") < 0:
		fail.call("the bond line is missing the plain word Bond")
	var pet_id := String(pet.get("id", ""))
	var before_loyalty := int(row.get("loyalty", 0))
	var before_bond := int(row.get("bond", 0))
	var time_ans: Dictionary = _send(rules, "Ash", "pet_spend_time", {"pet": pet_id})
	if time_ans.get("changed", false) != true:
		fail.call("spending time with a pet did not change its loyalty and bond")
	var after_row: Dictionary = (rules.view("Ash").get("pets", {}).get("pets", []) as Array)[0]
	if int(after_row.get("loyalty", 0)) <= before_loyalty or int(after_row.get("bond", 0)) <= before_bond:
		fail.call("spending time with a pet did not raise loyalty and bond")
	# Time spent online also raises loyalty and bond at the creature's own pace.
	var role := String(rules.players["Ash"].get("role", ""))
	var before_auto: Dictionary = (rules.view("Ash").get("pets", {}).get("pets", []) as Array)[0]
	rules.pets.advance_pets(rules.party, {role: true}, 30.0, rules.now_time)
	var after_auto: Dictionary = (rules.view("Ash").get("pets", {}).get("pets", []) as Array)[0]
	if int(after_auto.get("loyalty", 0)) <= int(before_auto.get("loyalty", 0)):
		fail.call("online time with a pet did not raise loyalty")
	if int(after_auto.get("bond", 0)) <= int(before_auto.get("bond", 0)):
		fail.call("online time with a pet did not raise bond")
	# The pet skill rises by use and shows up on the character's skills.
	var skill_uses := int(((character.get("skills", {}) as Dictionary).get("notice", {}) as Dictionary).get("uses", 0))
	if skill_uses <= 0:
		fail.call("pet actions did not raise the pet skill by use")
	var skills_view: Dictionary = rules.view("Ash").get("skills", {})
	if skills_view.is_empty():
		fail.call("the pet skill has no skills view")
	# Calling a pet already at home is refused in plain words.
	var call_home: Dictionary = _send(rules, "Ash", "pet_call", {"pet": pet_id})
	if String(call_home.get("ignored", "")).is_empty():
		fail.call("calling a pet already at home was not refused")
	# Too far from the pet house refuses taming, capturing and time in plain words.
	rules.players["Ash"]["map"] = "town"
	rules.players["Ash"]["x"] = 11
	rules.players["Ash"]["y"] = 12
	var far_tame: Dictionary = _send(rules, "Ash", "pet_tame", {"species": "bramble_cat", "approach": "lure"})
	if String(far_tame.get("ignored", "")).is_empty():
		fail.call("taming away from the pet house was not refused")
	var far_time: Dictionary = _send(rules, "Ash", "pet_spend_time", {"pet": pet_id})
	if String(far_time.get("ignored", "")).is_empty():
		fail.call("spending time away from the pet house was not refused")


static func _test_stray_timer_and_call(fail: Callable) -> void:
	var rules = _new_rules()
	if rules == null or rules.pets == null:
		fail.call("stray check rules did not start")
		return
	_at_house(rules)
	rules.set_pet_seed(5)
	var character := _character(rules)
	for attempt in 40:
		_send(rules, "Ash", "pet_capture", {"species": "hearth_hound", "approach": "calm"})
		if not (rules.pets.ensure_state(character).get("list", []) as Array).is_empty():
			break
	var info: Dictionary = rules.pets.ensure_state(character)
	if (info.get("list", []) as Array).is_empty():
		fail.call("stray check could not capture a pet")
		return
	var role := String(rules.players["Ash"].get("role", ""))
	var state_name := String((info["list"] as Array)[0].get("state", "home"))
	if state_name != "home":
		fail.call("a newly captured pet did not start at home")
	var low := float(rules.pets._wander_after(info["list"][0]))
	var before_away := float((info["list"] as Array)[0].get("away_seconds", 0.0))
	rules.pets.advance_pets(rules.party, {}, 10.0, 0.0)
	var after_away := float((info["list"] as Array)[0].get("away_seconds", 0.0))
	if after_away <= before_away:
		fail.call("the stray timer did not grow while the owner was away")
	if String((info["list"] as Array)[0].get("state", "home")) != "home":
		fail.call("the pet left home before the wander time")
	rules.pets.advance_pets(rules.party, {}, low, 0.0)
	if String((info["list"] as Array)[0].get("state", "")) != "wandering":
		fail.call("the pet did not start wandering while the owner was away")
	rules.pets.advance_pets(rules.party, {}, rules.pets._stray_after(), 0.0)
	if String((info["list"] as Array)[0].get("state", "")) != "strayed":
		fail.call("the pet did not stray after the stray timer")
	if int((info["list"] as Array)[0].get("x", -1)) == rules.pets.house_tile.x and int((info["list"] as Array)[0].get("y", -1)) == rules.pets.house_tile.y:
		fail.call("the strayed pet still stands on the house tile")
	# Low loyalty wanders sooner than high loyalty.
	var low_rec: Dictionary = (info["list"] as Array)[0].duplicate(true)
	low_rec["loyalty"] = 5
	var high_rec: Dictionary = (info["list"] as Array)[0].duplicate(true)
	high_rec["loyalty"] = 90
	if rules.pets._wander_after(low_rec) >= rules.pets._wander_after(high_rec):
		fail.call("low loyalty does not make a pet wander sooner")
	# The view shows the stray in plain words and shows the stray timer.
	var pv: Dictionary = rules.view("Ash").get("pets", {})
	var rows: Array = pv.get("pets", [])
	if rows.is_empty() or String((rows[0] as Dictionary).get("state_word", "")).is_empty():
		fail.call("the strayed pet has no plain state word")
	if float((rows[0] as Dictionary).get("away_seconds", 0.0)) <= 0.0:
		fail.call("the pets view does not show the stray timer")
	# Online time resets the pet from wandering to home.
	var pet_id := String((info["list"] as Array)[0].get("id", ""))
	(info["list"] as Array)[0]["state"] = "wandering"
	rules.pets.advance_pets(rules.party, {role: true}, 5.0, 0.0)
	if String((info["list"] as Array)[0].get("state", "")) != "home":
		fail.call("an online owner did not bring a wandering pet home")
	(info["list"] as Array)[0]["state"] = "strayed"
	(info["list"] as Array)[0]["away_seconds"] = 999.0
	var before_call := int((info["list"] as Array)[0].get("loyalty", 0))
	var call_ans: Dictionary = _send(rules, "Ash", "pet_call", {"pet": pet_id})
	if call_ans.get("changed", false) != true:
		fail.call("calling a strayed pet back failed: " + str(call_ans.get("ignored", "")))
	if String((info["list"] as Array)[0].get("state", "")) != "home":
		fail.call("calling a strayed pet back did not bring it home")
	if int((info["list"] as Array)[0].get("loyalty", 0)) > before_call:
		fail.call("calling a strayed pet back did not cost a little loyalty")
	if float((info["list"] as Array)[0].get("away_seconds", 1.0)) != 0.0:
		fail.call("calling a strayed pet back did not reset the stray timer")


static func _test_capture_wild_and_intelligence(fail: Callable) -> void:
	var rules = _new_rules()
	if rules == null or rules.pets == null:
		fail.call("capture check rules did not start")
		return
	_at_house(rules)
	var wrong: Dictionary = _send(rules, "Ash", "pet_capture", {"species": "hearth_hound", "approach": "lure"})
	if String(wrong.get("ignored", "")).is_empty():
		fail.call("capturing with the wrong approach was not refused")
	var character := _character(rules)
	if not (rules.pets.ensure_state(character).get("list", []) as Array).is_empty():
		fail.call("a refused capture created a pet")
	rules.set_pet_seed(11)
	var captured := false
	for attempt in 60:
		var ans: Dictionary = _send(rules, "Ash", "pet_capture", {"species": "hearth_hound", "approach": "calm"})
		if bool(ans.get("changed", false)):
			captured = true
			break
	if not captured:
		fail.call("capturing a normal wild creature never succeeded")
		return
	var info: Dictionary = rules.pets.ensure_state(character)
	if (info.get("list", []) as Array).size() != 1:
		fail.call("capturing a wild creature did not add one pet")
	var row: Dictionary = (info["list"] as Array)[0]
	if int(row.get("loyalty", 0)) <= 0:
		fail.call("a captured wild pet has no loyalty")
	# Every higher intelligence rank is harder to tame and capture than the last.
	var pv: Dictionary = rules.view("Ash").get("pets", {})
	var species_rows: Array = pv.get("species", [])
	var tame_by_rank: Dictionary = {}
	var capture_by_rank: Dictionary = {}
	var steps_by_rank: Dictionary = {}
	for raw: Variant in species_rows:
		var sp: Dictionary = raw
		var rank := int(sp.get("rank", 1))
		tame_by_rank[rank] = int(sp.get("tame_difficulty", 0))
		capture_by_rank[rank] = int(sp.get("capture_difficulty", 0))
		steps_by_rank[rank] = int(sp.get("tame_steps", 0))
	for rank in range(1, 6):
		if int(tame_by_rank.get(rank, 0)) >= int(tame_by_rank.get(rank + 1, 0)):
			fail.call("tame difficulty does not rise by intelligence rank")
		if int(capture_by_rank.get(rank, 0)) >= int(capture_by_rank.get(rank + 1, 0)):
			fail.call("capture difficulty does not rise by intelligence rank")
		if int(steps_by_rank.get(rank, 0)) >= int(steps_by_rank.get(rank + 1, 0)):
			fail.call("tame steps do not rise by intelligence rank")
	# A higher rank creature with the right approach can still be captured, at a lower chance.
	if rules.pets.catch_refusal(rules.party, String(rules.players["Ash"].get("role", "")), "wild", rules.pets.house_tile, "nope", {}) != rules.pets._line("no_such_pet_line", "No such pet."):
		fail.call("a missing pet did not give the plain no such pet line")
	# Wrong map and too far give plain lines for the pet house.
	rules.players["Ash"]["map"] = "town"
	var wrong_map: Dictionary = _send(rules, "Ash", "pet_capture", {"species": "hearth_hound", "approach": "calm"})
	if String(wrong_map.get("ignored", "")).is_empty():
		fail.call("capturing away from the pet house map was not refused")


static func _test_catch_stray_and_journal(fail: Callable) -> void:
	var rules = _new_rules()
	if rules == null or rules.pets == null:
		fail.call("stray catch rules did not start")
		return
	rules.join("Birch", 2)
	_at_house(rules, "Ash")
	rules.set_pet_seed(7)
	var ash := _character(rules, "Ash")
	for attempt in 60:
		_send(rules, "Ash", "pet_capture", {"species": "hearth_hound", "approach": "calm"})
		if not (rules.pets.ensure_state(ash).get("list", []) as Array).is_empty():
			break
	var ash_state: Dictionary = rules.pets.ensure_state(ash)
	if (ash_state.get("list", []) as Array).is_empty():
		fail.call("stray catch check could not give Ash a pet")
		return
	var pet: Dictionary = ash_state["list"][0]
	var pet_id := String(pet.get("id", ""))
	var pet_name := String(pet.get("name", ""))
	var ash_role: String = String(rules.players["Ash"].get("role", ""))
	# While the pet is home, catching is refused in plain words.
	var birch_role := String(rules.players["Birch"].get("role", ""))
	var home_refusal: String = rules.pets.catch_refusal(rules.party, birch_role, "wild", rules.pets.house_tile, pet_id, {})
	if home_refusal.is_empty():
		fail.call("a pet at home could be caught without straying")
	# The owner is online, so catching is refused with the owner-present line.
	pet["state"] = "strayed"
	pet["x"] = rules.pets.stray_tile.x
	pet["y"] = rules.pets.stray_tile.y
	var online_refusal: String = rules.pets.catch_refusal(rules.party, birch_role, "wild", rules.pets.stray_tile, pet_id, {ash_role: true})
	if online_refusal != rules.pets._line("owner_present_line", "The owner is here and calls the pet back."):
		fail.call("the owner-present refusal was not the plain owner line: " + online_refusal)
	# Place Birch close to the stray with Ash away.
	rules.players["Ash"]["online"] = false
	rules.players["Birch"]["map"] = "wild"
	rules.players["Birch"]["x"] = rules.pets.stray_tile.x
	rules.players["Birch"]["y"] = rules.pets.stray_tile.y
	rules.players["Birch"]["path"] = []
	var wrong_approach: Dictionary = _send(rules, "Birch", "pet_catch", {"pet": pet_id, "approach": "calm"})
	if String(wrong_approach.get("ignored", "")).is_empty():
		fail.call("catching a stray with a loud approach was not refused")
	rules.players["Birch"]["x"] = rules.pets.house_tile.x
	rules.players["Birch"]["y"] = rules.pets.house_tile.y
	var too_far_view: Dictionary = rules.view("Birch")
	var too_far_refusal := String((too_far_view.get("pets", {}) as Dictionary).get("capture", {}).get("refusal", ""))
	if too_far_refusal.is_empty():
		fail.call("the pets view has no plain refusal when a stray cannot be caught")
	var far_attempt: Dictionary = _send(rules, "Birch", "pet_catch", {"pet": pet_id, "approach": "quiet"})
	if String(far_attempt.get("ignored", "")).is_empty():
		fail.call("catching a stray from too far away was not refused")
	rules.players["Birch"]["x"] = rules.pets.stray_tile.x
	rules.players["Birch"]["y"] = rules.pets.stray_tile.y
	var before_view: Dictionary = rules.view("Birch")
	var catch_view: Dictionary = before_view.get("pets", {})
	if not (catch_view.get("all_pets", []) as Array).size() >= 1:
		fail.call("the pets view does not show another player's pet")
	var caught := false
	var last_ans: Dictionary = {}
	for attempt in 60:
		last_ans = _send(rules, "Birch", "pet_catch", {"pet": pet_id, "approach": "quiet"})
		if bool(last_ans.get("changed", false)):
			caught = true
			break
	if not caught:
		fail.call("catching a strayed pet never succeeded: " + str(last_ans.get("ignored", "")))
		return
	var birch := _character(rules, "Birch")
	var birch_state: Dictionary = rules.pets.ensure_state(birch)
	var birch_list: Array = birch_state.get("list", [])
	if birch_list.is_empty():
		fail.call("catching the stray did not give Birch the pet")
		return
	var new_pet: Dictionary = birch_list[0]
	if String(new_pet.get("owner", "")) != "Birch":
		fail.call("the caught pet did not change owner to Birch")
	if String(new_pet.get("name", "")) != pet_name:
		fail.call("the caught pet lost its name")
	if (rules.pets.ensure_state(ash).get("list", []) as Array).size() != 0:
		fail.call("the old owner still has the caught pet")
	if int(new_pet.get("loyalty", 0)) <= 0 or int(new_pet.get("bond", 0)) <= 0:
		fail.call("the caught pet has no loyalty or bond")
	var journal: Array = ash.get("journal", [])
	var found_notice := false
	for raw: Variant in journal:
		if typeof(raw) == TYPE_DICTIONARY and String((raw as Dictionary).get("kind", "")) == "pet":
			if String((raw as Dictionary).get("act", "")).find("Birch") >= 0:
				found_notice = true
	if not found_notice:
		fail.call("the old owner was not told in the journal that the pet was caught")
	# The old owner no longer sees the pet in their view; Birch sees it as theirs.
	if not (rules.view("Ash").get("pets", {}).get("pets", []) as Array).is_empty():
		fail.call("the old owner's pets view still lists the caught pet")
	var mine: Array = rules.view("Birch").get("pets", {}).get("pets", [])
	if mine.size() != 1 or not bool((mine[0] as Dictionary).get("mine", false)):
		fail.call("the new owner's pets view does not list the caught pet as theirs")


static func _test_save_reconnect(fail: Callable) -> void:
	var dir := "user://pet_check_" + str(Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(dir)
	var store = StoreScript.new(dir)
	var rules = _new_rules()
	if rules == null or rules.pets == null:
		fail.call("pet save check rules did not start")
		store._remove_tree(ProjectSettings.globalize_path(dir))
		return
	rules.store = store
	rules.players["Ash"]["character"] = CHARACTER_ID
	_at_house(rules)
	rules.set_pet_seed(13)
	var character := _character(rules)
	for attempt in 60:
		_send(rules, "Ash", "pet_capture", {"species": "hearth_hound", "approach": "calm"})
		if not (rules.pets.ensure_state(character).get("list", []) as Array).is_empty():
			break
	var pet_state: Dictionary = rules.pets.ensure_state(character)
	if (pet_state.get("list", []) as Array).is_empty():
		fail.call("pet save check could not capture a pet")
		store._remove_tree(ProjectSettings.globalize_path(dir))
		return
	var saved_pet: Dictionary = (pet_state["list"] as Array)[0].duplicate(true)
	rules.save_all()
	var doc: Dictionary = store.load_character(CHARACTER_ID)
	if doc.is_empty() or not doc.has("pets"):
		fail.call("the saved character document has no top-level pets state")
		store._remove_tree(ProjectSettings.globalize_path(dir))
		return
	var saved_list: Array = (doc.get("pets", {}) as Dictionary).get("list", [])
	if saved_list.is_empty():
		fail.call("the saved top-level pets state lost the pet")
	elif String((saved_list[0] as Dictionary).get("id", "")) != String(saved_pet.get("id", "")):
		fail.call("the saved pet id drifted from the live pet")
	var role := String(rules.players["Ash"].get("role", ""))
	var party_char: Dictionary = ((doc.get("party", {}) as Dictionary).get("characters", {}) as Dictionary).get(role, {})
	if (((party_char.get("pets", {}) as Dictionary).get("list", []) as Array)).is_empty():
		fail.call("the pet did not save inside the party character")
	# Reconnect gives the same pet back with the same owner, loyalty and bond.
	rules.leave("Ash")
	var rejoined: Dictionary = rules.join("Ash", 2)
	if rejoined.is_empty():
		fail.call("the saved character could not reconnect")
	else:
		var rows: Array = rejoined.get("pets", {}).get("pets", [])
		if rows.is_empty():
			fail.call("reconnect lost the saved pet")
		else:
			var row: Dictionary = rows[0]
			if int(row.get("loyalty", -1)) != int(saved_pet.get("loyalty", -2)):
				fail.call("reconnect changed the saved pet loyalty")
			if int(row.get("bond", -1)) != int(saved_pet.get("bond", -2)):
				fail.call("reconnect changed the saved pet bond")
			if String(row.get("owner", "")) != "Ash":
				fail.call("reconnect lost the pet owner")
	store._remove_tree(ProjectSettings.globalize_path(dir))
