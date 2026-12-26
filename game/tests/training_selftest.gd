extends RefCounted
## Headless checks for the P28f training yard: the three beats, the server
## rolls, harm spread, Melee and Toughness, experience, the once-a-day finds,
## drops, the waterskin, prompts in and out of reach, and client refusal lines.
## Called from world_check.gd and from training_check.gd.

const WorldRules := preload("res://server/world_rules.gd")
const StoreScript := preload("res://server/store.gd")
const World3DScene := preload("res://world3d/world_3d.tscn")
const ClientScene := preload("res://server/client.tscn")
const WorldRest := preload("res://server/world_rest.gd")
const CHAPTER := "res://chapters/chapter_01.json"
const TILE := Vector2i(11, 12)
const FAR_TILE := Vector2i(1, 1)
const WELL_TILE := Vector2i(16, 13)
const CHARACTER_ID := "char-0000000000000001"


static func run(root: Node, fail: Callable) -> void:
	_test_config_and_view(fail)
	_test_beats_rolls_and_harm(fail)
	_test_skills_and_no_player_harm(fail)
	_test_persistence(fail)
	_test_experience_once_a_day_find_and_drop(fail)
	_test_waterskin(fail)
	_test_client_hit_refused(fail)
	await _test_prompts_and_client_inputs(root, fail)


static func _new_rules():
	var rules = WorldRules.new()
	if not rules.start(CHAPTER):
		return null
	rules.join("Ash", 1)
	return rules


static func _join_ready(rules, fail: Callable, label: String) -> bool:
	if rules == null:
		fail.call("training rules did not start for " + label)
		return false
	if not rules.players.has("Ash"):
		fail.call("training player Ash did not join for " + label)
		return false
	return true


static func _role_of(rules) -> String:
	return String(rules.players["Ash"].get("role", ""))


static func _character(rules) -> Dictionary:
	return rules.party["characters"][_role_of(rules)]


static func _set_tile(rules, tile: Vector2i) -> void:
	rules.players["Ash"]["x"] = tile.x
	rules.players["Ash"]["y"] = tile.y


static func _seed_for(rules, beat: String, target_id: String, want_hit: bool) -> int:
	for seed_value in range(1, 600):
		rules.training.reset_all()
		rules.set_training_seed(seed_value)
		var scratch := {}
		var result: Dictionary = rules.training.strike(scratch, TILE, beat, target_id, rules.now_time, 0)
		if not bool(result.get("ok", false)):
			continue
		var got := false
		for raw: Variant in result.get("targets", []):
			if bool((raw as Dictionary).get("hit", false)):
				got = true
		if got == want_hit:
			return seed_value
	return -1


static func _strike(rules, step: int, payload: Dictionary) -> Dictionary:
	var seq := int(rules.players["Ash"].get("seq", 0)) + step
	return rules.handle("Ash", "training_strike", payload, seq)


static func _combat_log(view: Dictionary) -> Array:
	var training: Dictionary = view.get("training", {}) if typeof(view.get("training", null)) == TYPE_DICTIONARY else {}
	var raw: Variant = training.get("combat_log", view.get("combat_log", []))
	return raw if typeof(raw) == TYPE_ARRAY else []


static func _test_config_and_view(fail: Callable) -> void:
	var rules = _new_rules()
	if not _join_ready(rules, fail, "the config check"):
		return
	if rules.training == null:
		fail.call("the server has no training module after start")
		return
	if rules.training.targets.size() != 2:
		fail.call("the training yard does not have two targets: " + str(rules.training.targets.size()))
	if rules.training.radius != int(rules.training.config.get("radius", 0)):
		fail.call("the training radius does not match the data")
	for target_id: String in ["straw_dummy", "sparring_post"]:
		var target: Dictionary = rules.training.target_of(target_id)
		if target.is_empty():
			fail.call("the training yard is missing target " + target_id)
		elif not String(target.get("name", "")).begins_with("PLACEHOLDER:"):
			fail.call("a training target name is not a placeholder: " + target_id)
		elif not rules._map_of("town").walkable(int(target.get("x", -1)), int(target.get("y", -1))):
			fail.call("a training target tile is not walkable: " + target_id)
		elif bool(target.get("swings_back", false)) != (target_id == "sparring_post"):
			fail.call("only the sparring post should swing back: " + target_id)
	var view: Dictionary = rules.view("Ash")
	var training: Dictionary = view.get("training", {})
	if typeof(training) != TYPE_DICTIONARY or training.is_empty():
		fail.call("the view has no training object")
		return
	if int(training.get("radius", 0)) != rules.training.radius:
		fail.call("the view training radius is wrong")
	if (training.get("targets", []) as Array).size() != 2:
		fail.call("the town view does not list two training targets")
	for key: String in ["straw_dummy", "sparring_post"]:
		var found := false
		for raw: Variant in training.get("targets", []):
			if String((raw as Dictionary).get("id", "")) == key:
				found = true
				var row: Dictionary = raw
				if int(row.get("health_max", 0)) <= 0 or int(row.get("health", 0)) != int(row.get("health_max", 0)):
					fail.call("a fresh target does not start at full health: " + key)
		if not found:
			fail.call("the view target list is missing " + key)
	if (training.get("skills", []) as Array).size() != 2:
		fail.call("the training skills view does not list Melee and Toughness")
	var lines: Array = training.get("skill_lines", [])
	if lines.size() != 2:
		fail.call("the training skill lines are not two lines: " + str(lines))
	elif String(lines[0]).find("Melee: level 1") < 0 or String(lines[1]).find("Toughness: level 1") < 0:
		fail.call("the fresh training skill lines are wrong: " + str(lines))
	if (training.get("items", {}) as Dictionary).size() < 3:
		fail.call("the training item definitions are missing from the view")
	var before := JSON.stringify(_character(rules))
	rules.view("Ash")
	if JSON.stringify(_character(rules)) != before:
		fail.call("a training view read changed the character")
	# An off-town view hides the target list.
	rules.players["Ash"]["map"] = "wild"
	var off: Dictionary = rules.view("Ash")
	var off_training: Dictionary = off.get("training", {})
	if not (off_training.get("targets", []) as Array).is_empty():
		fail.call("the training targets show off the town map")
	# A missing data file refuses start with a plain error.
	var bad_path := "user://training_bad_" + str(Time.get_ticks_usec()) + ".json"
	var bad_file := FileAccess.open(bad_path, FileAccess.WRITE)
	if bad_file != null:
		bad_file.store_string("{\"note\":\"bad\"}")
		bad_file.close()
		var bad_rules = WorldRules.new()
		bad_rules.training_path = bad_path
		if bad_rules.start(CHAPTER):
			fail.call("bad training data did not refuse start")
		elif str(bad_rules.errors).find("training") < 0:
			fail.call("the bad training data refusal does not name training: " + str(bad_rules.errors))
		DirAccess.remove_absolute(ProjectSettings.globalize_path(bad_path))


static func _test_beats_rolls_and_harm(fail: Callable) -> void:
	var rules = _new_rules()
	if not _join_ready(rules, fail, "the beat check"):
		return
	_set_tile(rules, TILE)
	var hit_seed := _seed_for(rules, "light", "straw_dummy", true)
	var miss_seed := _seed_for(rules, "light", "straw_dummy", false)
	if hit_seed < 0:
		fail.call("no fixed seed reached a light hit")
	if miss_seed < 0:
		fail.call("no fixed seed reached a light miss")
	# Fixed seed hit and miss are reachable and repeatable.
	rules.training.reset_all()
	rules.set_training_seed(hit_seed)
	var seq := 0
	seq += 1
	var hit_ans: Dictionary = rules.handle("Ash", "training_strike", {"beat": "light", "target": "straw_dummy"}, seq)
	var hit_view: Dictionary = hit_ans.get("view", {})
	var hit_log: Array = _combat_log(hit_view)
	if String(hit_ans.get("ignored", "")) != "":
		fail.call("a light strike at the dummy was refused: " + str(hit_ans.get("ignored", "")))
	if not str(hit_log).find("You hit the straw dummy with a light strike for") >= 0:
		fail.call("a light hit is not in the combat log: " + str(hit_log))
	rules.training.reset_all()
	rules.set_training_seed(miss_seed)
	seq += 1
	var miss_ans: Dictionary = rules.handle("Ash", "training_strike", {"beat": "light", "target": "straw_dummy"}, seq)
	var miss_log: Array = _combat_log(miss_ans.get("view", {}))
	if not miss_log.has("You miss the straw dummy"):
		fail.call("a light miss line is not exactly in the combat log: " + str(miss_log))
	# Each beat works on the server with a hit seed. Heavy leaves open longer
	# than light; sweep hits both targets in reach for less harm each.
	var open_seconds := {}
	for beat: String in ["light", "heavy", "sweep"]:
		var seed_value := _seed_for(rules, beat, "straw_dummy", true)
		if seed_value < 0:
			fail.call("no fixed seed reached a hit with " + beat)
			continue
		rules.training.reset_all()
		rules.set_training_seed(seed_value)
		var before_until := float(rules.players["Ash"].get("training_open_until", 0.0))
		seq += 1
		var ans: Dictionary = _strike(rules, seq, {"beat": beat, "target": "straw_dummy"})
		if String(ans.get("ignored", "")) != "":
			fail.call("the server refused " + beat + ": " + str(ans.get("ignored", "")))
			continue
		var view: Dictionary = ans.get("view", {})
		var log_lines: Array = _combat_log(view)
		var beat_name := String((rules.training.beats.get(beat, {}) as Dictionary).get("name", beat))
		var wanted := "You hit the straw dummy with a " + beat_name + " for"
		if not str(log_lines).find(wanted) >= 0:
			fail.call("the " + beat + " hit line is missing from the log: " + str(log_lines))
		open_seconds[beat] = float(rules.players["Ash"].get("training_open_until", 0.0)) - rules.now_time
		if beat == "sweep":
			var training: Dictionary = view.get("training", {})
			var dummy_health := -1
			var post_health := -1
			for raw: Variant in training.get("targets", []):
				var row: Dictionary = raw
				if String(row.get("id", "")) == "straw_dummy":
					dummy_health = int(row.get("health", -1))
				elif String(row.get("id", "")) == "sparring_post":
					post_health = int(row.get("health", -1))
			if dummy_health >= 12 or post_health >= 14:
				fail.call("a sweep did not hit both targets in reach: " + str([dummy_health, post_health]))
	if open_seconds.has("light") and open_seconds.has("heavy"):
		if float(open_seconds["heavy"]) <= float(open_seconds["light"]):
			fail.call("a heavy strike does not leave the player open longer than light")
	if open_seconds.has("sweep") and open_seconds.has("heavy"):
		if float(open_seconds["sweep"]) >= float(open_seconds["heavy"]):
			fail.call("a sweep is open as long as or longer than a heavy strike")
	# Harm spread stays inside the data bounds and shows more than one value.
	for beat: String in ["light", "heavy", "sweep"]:
		var bounds: Array = rules.training.harm_bounds(beat)
		var low := int(bounds[0])
		var high := int(bounds[1])
		if low > high:
			fail.call("bad harm bounds for " + beat + ": " + str(bounds))
		var seen: Dictionary = {}
		for seed_value in range(1, 160):
			rules.training.reset_all()
			rules.set_training_seed(seed_value)
			var scratch := {}
			var result: Dictionary = rules.training.strike(scratch, TILE, beat, "straw_dummy", 0.0, 0)
			if not bool(result.get("ok", false)):
				continue
			for raw: Variant in result.get("targets", []):
				var target_result: Dictionary = raw
				if not bool(target_result.get("hit", false)):
					continue
				var harm := int(target_result.get("harm", 0))
				if harm < low or harm > high:
					fail.call("a " + beat + " harm left the bounds: " + str(harm) + " not " + str(bounds))
				seen[harm] = true
		if (high > low) and seen.size() < 2:
			fail.call("the harm spread for " + beat + " never varied across fixed seeds: " + str(seen.keys()))
	# Out of range and bad beat refusals change nothing.
	_set_tile(rules, FAR_TILE)
	var far_ans: Dictionary = _strike(rules, 500, {"beat": "light", "target": "straw_dummy"})
	if String(far_ans.get("ignored", "")) != rules.training.TOO_FAR_LINE:
		fail.call("the server used the wrong out-of-range line: " + str(far_ans.get("ignored", "")))
	var away: Dictionary = _strike(rules, 501, {"beat": "light", "target": "straw_dummy"})
	if String(away.get("ignored", "")) != rules.training.TOO_FAR_LINE:
		fail.call("a far strike was not refused with the too far line: " + str(away.get("ignored", "")))
	var bad: Dictionary = _strike(rules, 502, {"beat": "spin", "target": "straw_dummy"})
	if String(bad.get("ignored", "")) != rules.training.BAD_BEAT_LINE:
		fail.call("a bad beat was not refused: " + str(bad.get("ignored", "")))


static func _test_skills_and_no_player_harm(fail: Callable) -> void:
	var rules = _new_rules()
	if not _join_ready(rules, fail, "the skill check"):
		return
	_set_tile(rules, TILE)
	rules.training.reset_all()
	var seed_dummy := _seed_for(rules, "light", "straw_dummy", true)
	rules.set_training_seed(seed_dummy)
	var before_health: int = rules._health_of("Ash")
	var before_full: int = rules._full_health("Ash")
	var before_acc := int((rules.view("Ash").get("training", {}) as Dictionary).get("stats", {}).get("accuracy", 0))
	var before_state: Dictionary = rules.training.read_state(_character(rules))
	var seq := 10
	seq += 1
	var dummy_ans: Dictionary = _strike(rules, seq, {"beat": "light", "target": "straw_dummy"})
	var after_dummy: Dictionary = rules.training.read_state(_character(rules))
	if String(dummy_ans.get("ignored", "")) != "":
		fail.call("a dummy hit was refused: " + str(dummy_ans.get("ignored", "")))
	if int((after_dummy.get("melee", {}) as Dictionary).get("level", 1)) != int((before_state.get("melee", {}) as Dictionary).get("level", 1)) + 1:
		fail.call("Melee did not rise by one after a landed hit")
	if int((after_dummy.get("toughness", {}) as Dictionary).get("level", 1)) != int((before_state.get("toughness", {}) as Dictionary).get("level", 1)):
		fail.call("Toughness rose on the dummy that does not swing back")
	var after_stats: Dictionary = (rules.view("Ash").get("training", {}) as Dictionary).get("stats", {})
	if int(after_stats.get("accuracy", 0)) != before_acc + rules.training.melee_accuracy_per_level:
		fail.call("Melee level did not raise accuracy by its data amount: " + str([before_acc, after_stats.get("accuracy", 0)]))
	# A miss does not raise Melee.
	rules.training.reset_all()
	var miss_seed := _seed_for(rules, "light", "straw_dummy", false)
	rules.set_training_seed(miss_seed)
	var before_miss: Dictionary = rules.training.read_state(_character(rules))
	seq += 1
	_strike(rules, seq, {"beat": "light", "target": "straw_dummy"})
	var after_miss: Dictionary = rules.training.read_state(_character(rules))
	if int((after_miss.get("melee", {}) as Dictionary).get("level", 1)) != int((before_miss.get("melee", {}) as Dictionary).get("level", 1)):
		fail.call("a missed strike raised Melee")
	# The sparring post swings back: Toughness rises, player health stays full
	# and untouched, and full health goes up by its data amount.
	rules.training.reset_all()
	var post_seed := _seed_for(rules, "heavy", "sparring_post", true)
	rules.set_training_seed(post_seed)
	rules.party["health"][_role_of(rules)] = before_full
	var before_post_health: int = rules._health_of("Ash")
	var before_post: Dictionary = rules.training.read_state(_character(rules))
	seq += 1
	var post_ans: Dictionary = _strike(rules, seq, {"beat": "heavy", "target": "sparring_post"})
	var after_post: Dictionary = rules.training.read_state(_character(rules))
	var post_log: Array = _combat_log(post_ans.get("view", {}))
	if not str(post_log).find("swings back") >= 0:
		fail.call("the sparring post swing-back line is missing: " + str(post_log))
	if int((after_post.get("toughness", {}) as Dictionary).get("level", 1)) != int((before_post.get("toughness", {}) as Dictionary).get("level", 1)) + 1:
		fail.call("Toughness did not rise when the sparring post swung back")
	if int(rules._health_of("Ash")) != before_post_health:
		fail.call("the sparring post changed player health: " + str([before_post_health, rules._health_of("Ash")]))
	if int(rules._full_health("Ash")) != before_full + rules.training.toughness_health_per_level:
		fail.call("Toughness level did not raise full health by its data amount: " + str([before_full, rules._full_health("Ash")]))
	var skill_lines: Array = (post_ans.get("view", {}).get("training", {}) as Dictionary).get("skill_lines", [])
	if skill_lines.size() != 2 or String(skill_lines[0]).find("Melee: level 3") < 0 or String(skill_lines[1]).find("Toughness: level 2") < 0:
		fail.call("the training skill lines did not show the new levels: " + str(skill_lines))


static func _test_persistence(fail: Callable) -> void:
	var rules = _new_rules()
	if not _join_ready(rules, fail, "the save and reload check"):
		return
	_set_tile(rules, TILE)
	rules.training.reset_all()
	rules.set_training_seed(_seed_for(rules, "heavy", "sparring_post", true))
	var seq := 20
	seq += 1
	_strike(rules, seq, {"beat": "heavy", "target": "sparring_post"})
	var before: Dictionary = rules.training.read_state(_character(rules))
	if int((before.get("melee", {}) as Dictionary).get("level", 1)) < 2 or int((before.get("toughness", {}) as Dictionary).get("level", 1)) < 2:
		fail.call("the skill check did not raise both skills before saving: " + str(before))
	var dir := "user://training_check_" + str(Time.get_ticks_usec())
	rules.store = StoreScript.new(dir)
	rules.players["Ash"]["character"] = CHARACTER_ID
	rules._save_one("Ash")
	var doc: Dictionary = rules.store.load_character(CHARACTER_ID)
	if doc.is_empty() or not doc.has("party"):
		fail.call("the saved character has no party for training persistence")
		return
	var saved_party: Dictionary = doc.get("party", {})
	var saved_char: Dictionary = saved_party.get("characters", {}).get(_role_of(rules), {})
	var saved_state: Dictionary = rules.training.read_state(saved_char)
	if int((saved_state.get("melee", {}) as Dictionary).get("level", 1)) != int((before.get("melee", {}) as Dictionary).get("level", 1)):
		fail.call("Melee level did not save with the character")
	if int((saved_state.get("toughness", {}) as Dictionary).get("level", 1)) != int((before.get("toughness", {}) as Dictionary).get("level", 1)):
		fail.call("Toughness level did not save with the character")
	var again = WorldRules.new()
	if not again.start(CHAPTER):
		fail.call("the reload world did not start: " + str(again.errors))
		return
	again.store = StoreScript.new(dir)
	var resumed: Dictionary = again.resume(doc, 1)
	if resumed.is_empty():
		fail.call("the saved character did not resume")
		return
	var recharged: Dictionary = again.training.read_state(_character(again))
	if int((recharged.get("melee", {}) as Dictionary).get("level", 1)) != int((before.get("melee", {}) as Dictionary).get("level", 1)):
		fail.call("Melee level did not survive save and reload")
	if int((recharged.get("toughness", {}) as Dictionary).get("level", 1)) != int((before.get("toughness", {}) as Dictionary).get("level", 1)):
		fail.call("Toughness level did not survive save and reload")
	var resumed_view: Dictionary = again.view("Ash")
	var lines: Array = (resumed_view.get("training", {}) as Dictionary).get("skill_lines", [])
	if not str(lines).find("Melee: level 2") >= 0 or not str(lines).find("Toughness: level 2") >= 0:
		fail.call("the reloaded training skill lines lost the levels: " + str(lines))


static func _test_experience_once_a_day_find_and_drop(fail: Callable) -> void:
	var rules = _new_rules()
	if not _join_ready(rules, fail, "the experience and find check"):
		return
	_set_tile(rules, TILE)
	var seq := 30
	var seed_hit := _seed_for(rules, "heavy", "straw_dummy", true)
	rules.set_training_seed(seed_hit)
	rules.env.set_total_minutes(600)
	rules.training.reset_all()
	var beat_ans: Dictionary = {}
	for _try in range(30):
		seq += 1
		beat_ans = _strike(rules, seq, {"beat": "heavy", "target": "straw_dummy"})
		if String(beat_ans.get("ignored", "")) != "":
			fail.call("a heavy strike at the dummy was refused: " + str(beat_ans.get("ignored", "")))
			break
		var log_now: Array = _combat_log(beat_ans.get("view", {}))
		if str(log_now).find("You beat the straw dummy.") >= 0:
			break
	var beat_log: Array = _combat_log(beat_ans.get("view", {}))
	if not str(beat_log).find("You beat the straw dummy.") >= 0:
		fail.call("the dummy was not beaten by repeated heavy hits: " + str(beat_log))
	if not beat_log.has("You gain 5 training experience."):
		fail.call("beating the dummy gave no experience line: " + str(beat_log))
	var state: Dictionary = rules.training.read_state(_character(rules))
	if int(state.get("level", 1)) != 2:
		fail.call("experience crossing a level did not raise the training level: " + str(state))
	if not beat_log.has("Training level 2."):
		fail.call("the training level line is missing from the log: " + str(beat_log))
	var inventory: Array = rules.trade.inventory_of("Ash")
	var wisps: int = rules.trade.count_item("Ash", "item-straw-wisp")
	if wisps != 1:
		fail.call("the once-a-day dummy find is not one straw wisp: " + str(inventory))
	var dummy_view: Dictionary = beat_ans.get("view", {})
	var inv_rows: Array = (dummy_view.get("training", {}) as Dictionary).get("inventory", [])
	var wisp_row: Dictionary = {}
	for raw: Variant in inv_rows:
		if String((raw as Dictionary).get("id", "")) == "item-straw-wisp":
			wisp_row = raw
	if wisp_row.is_empty():
		fail.call("the straw wisp is missing from the training inventory view")
	elif String(wisp_row.get("name", "")).is_empty() or int(wisp_row.get("count", 0)) != 1 or String(wisp_row.get("description", "")).is_empty():
		fail.call("the straw wisp view has no name, count or description: " + str(wisp_row))
	# Same day: beating the target again finds no second straw wisp.
	rules.training.reset_all()
	rules.set_training_seed(seed_hit)
	for _try in range(30):
		seq += 1
		var repeat: Dictionary = _strike(rules, seq, {"beat": "heavy", "target": "straw_dummy"})
		if str(_combat_log(repeat.get("view", {}))).find("You beat the straw dummy.") >= 0:
			break
	if rules.trade.count_item("Ash", "item-straw-wisp") != 1:
		fail.call("the dummy found more than one straw wisp in a day: " + str(rules.trade.count_item("Ash", "item-straw-wisp")))
	# The post finds a splinter once. First hit, not only a beating.
	rules.training.reset_all()
	rules.set_training_seed(_seed_for(rules, "light", "sparring_post", true))
	seq += 1
	var post_ans: Dictionary = _strike(rules, seq, {"beat": "light", "target": "sparring_post"})
	if String(post_ans.get("ignored", "")) != "":
		fail.call("a light strike at the post was refused: " + str(post_ans.get("ignored", "")))
	if rules.trade.count_item("Ash", "item-splinter") != 1:
		fail.call("the first post hit did not find one splinter: " + str(rules.trade.inventory_of("Ash")))
	seq += 1
	_strike(rules, seq, {"beat": "light", "target": "sparring_post"})
	if rules.trade.count_item("Ash", "item-splinter") != 1:
		fail.call("a second post hit on the same day found another splinter")
	# A new day allows another find.
	rules.env.set_total_minutes(int(rules.env.total_minutes()) + 1440)
	rules.training.reset_all()
	rules.set_training_seed(_seed_for(rules, "light", "straw_dummy", true))
	seq += 1
	_strike(rules, seq, {"beat": "light", "target": "straw_dummy"})
	if rules.trade.count_item("Ash", "item-straw-wisp") != 2:
		fail.call("a new day did not allow another straw wisp: " + str(rules.trade.count_item("Ash", "item-straw-wisp")))
	# The find can be dropped through the existing drop action.
	seq = int(rules.players["Ash"].get("seq", 0)) + 1
	var drop_ans: Dictionary = rules.handle("Ash", "drop", {"item": "item-straw-wisp"}, seq)
	if String(drop_ans.get("ignored", "")) != "":
		fail.call("dropping the straw wisp was refused: " + str(drop_ans.get("ignored", "")))
	if rules.trade.count_item("Ash", "item-straw-wisp") != 1:
		fail.call("dropping the straw wisp did not lower the count")
	var piles: Array = (drop_ans.get("view", {}) as Dictionary).get("ground_piles", [])
	var dropped := str(piles).find("item-straw-wisp") >= 0
	if not dropped:
		fail.call("the dropped straw wisp is not on the ground pile: " + str(piles))


static func _test_waterskin(fail: Callable) -> void:
	var rules = _new_rules()
	if not _join_ready(rules, fail, "the waterskin check"):
		return
	_set_tile(rules, WELL_TILE)
	var role := _role_of(rules)
	var full: int = rules._full_health("Ash")
	var low := maxi(1, full - 4)
	rules.party["health"][role] = low
	rules.env.set_total_minutes(2000)
	var seq := 50
	seq += 1
	var first: Dictionary = rules.handle("Ash", "town_drink", {}, seq)
	if String(first.get("ignored", "")) != "":
		fail.call("the well refused the first drink: " + str(first.get("ignored", "")))
	if int(rules._health_of("Ash")) != low + rules.town_actions.well_health:
		fail.call("the first drink did not restore the well health: " + str(rules._health_of("Ash")))
	if rules.trade.count_item("Ash", "item-waterskin") != 1:
		fail.call("drinking at the well did not fill one waterskin charge")
	var wview: Dictionary = (first.get("view", {}) as Dictionary).get("training", {})
	var skin: Dictionary = wview.get("waterskin", {}) if typeof(wview) == TYPE_DICTIONARY else {}
	if int(skin.get("charges", 0)) != 1 or int(skin.get("max_charges", 0)) != rules.training.waterskin_max_charges:
		fail.call("the waterskin view does not show one charge: " + str(skin))
	if rules.training.waterskin_health != rules.town_actions.well_health:
		fail.call("the waterskin health and well health differ")
	# Cooldown still refuses a second drink and changes nothing.
	rules.party["health"][role] = low
	seq += 1
	var too_soon: Dictionary = rules.handle("Ash", "town_drink", {}, seq)
	if String(too_soon.get("ignored", "")) != rules.town_actions.WELL_WAIT_LINE:
		fail.call("the well cooldown no longer refuses a second drink: " + str(too_soon.get("ignored", "")))
	if rules.trade.count_item("Ash", "item-waterskin") != 1 or int(rules._health_of("Ash")) != low:
		fail.call("a refused second drink changed health or waterskin charges")
	# Using the waterskin restores the same small health and uses one charge.
	rules.party["health"][role] = low
	seq += 1
	var used: Dictionary = rules.handle("Ash", "use_waterskin", {}, seq)
	if String(used.get("ignored", "")) != "":
		fail.call("using the waterskin was refused: " + str(used.get("ignored", "")))
	if int(rules._health_of("Ash")) != low + rules.training.waterskin_health:
		fail.call("using the waterskin did not restore the same small health: " + str(rules._health_of("Ash")))
	if rules.trade.count_item("Ash", "item-waterskin") != 0:
		fail.call("using the waterskin did not use one charge")
	seq += 1
	var empty: Dictionary = rules.handle("Ash", "use_waterskin", {}, seq)
	if String(empty.get("ignored", "")) != rules.training.NO_ITEM_LINE:
		fail.call("an empty waterskin is not refused clearly: " + str(empty.get("ignored", "")))
	# Fill to the cap after the cooldown, then use through the existing use_item action.
	rules.party["health"][role] = full
	rules.env.set_total_minutes(int(rules.env.total_minutes()) + rules.town_actions.well_cooldown)
	for _i in range(rules.training.waterskin_max_charges):
		seq += 1
		rules.handle("Ash", "town_drink", {}, seq)
		rules.env.set_total_minutes(int(rules.env.total_minutes()) + rules.town_actions.well_cooldown)
	if rules.trade.count_item("Ash", "item-waterskin") != rules.training.waterskin_max_charges:
		fail.call("the waterskin did not stop at its max charges: " + str(rules.trade.count_item("Ash", "item-waterskin")))
	seq += 1
	var full_drink: Dictionary = rules.handle("Ash", "town_drink", {}, seq)
	if String(full_drink.get("ignored", "")) != WorldRest.FULL_HEALTH_LINE:
		fail.call("a full-health drink with a full waterskin is not refused: " + str(full_drink.get("ignored", "")))
	rules.party["health"][role] = low
	seq += 1
	var by_item: Dictionary = rules.handle("Ash", "use_item", {"item": "item-waterskin"}, seq)
	if String(by_item.get("ignored", "")) != "":
		fail.call("use_item on the waterskin was refused: " + str(by_item.get("ignored", "")))
	if rules.trade.count_item("Ash", "item-waterskin") != rules.training.waterskin_max_charges - 1:
		fail.call("use_item did not consume one waterskin charge")
	if int(rules._health_of("Ash")) != low + rules.training.waterskin_health:
		fail.call("use_item on the waterskin did not restore health")


static func _test_client_hit_refused(fail: Callable) -> void:
	var rules = _new_rules()
	if not _join_ready(rules, fail, "the client roll refusal check"):
		return
	_set_tile(rules, TILE)
	rules.training.reset_all()
	var character := _character(rules)
	var before_state := JSON.stringify(rules.training.read_state(character))
	var target_before: Dictionary = (rules.training.states["straw_dummy"] as Dictionary).duplicate(true)
	var seq := 70
	for payload: Dictionary in [
		{"beat": "light", "target": "straw_dummy", "hit": true},
		{"beat": "heavy", "target": "straw_dummy", "harm": 99},
		{"beat": "sweep", "damage": 99},
		{"beat": "light", "target": "straw_dummy", "roll": 1},
		{"beat": "light", "target": "straw_dummy", "accuracy": 100},
	]:
		seq += 1
		var ans: Dictionary = rules.handle("Ash", "training_strike", payload, seq)
		if String(ans.get("ignored", "")) != rules.training.SERVER_OWNS_LINE:
			fail.call("a client roll field was not refused as server-owned: " + str(payload) + " -> " + str(ans.get("ignored", "")))
	if JSON.stringify(rules.training.read_state(character)) != before_state:
		fail.call("a refused client roll changed the training state")
	if JSON.stringify(rules.training.states["straw_dummy"]) != JSON.stringify(target_before):
		fail.call("a refused client roll changed target health")
	seq += 1
	var direct: Dictionary = rules.handle("Ash", "training_result", {"target": "straw_dummy", "health": 0}, seq)
	if String(direct.get("ignored", "")) == "":
		fail.call("a client-sent training result was accepted")


static func _controls_test_paths() -> Array:
	var suffix := str(Time.get_ticks_usec())
	return ["user://training_controls_" + suffix + ".json", "user://training_settings_" + suffix + ".json"]


static func _test_prompts_and_client_inputs(root: Node, fail: Callable) -> void:
	var rules = _new_rules()
	if not _join_ready(rules, fail, "the prompt check"):
		return
	_set_tile(rules, TILE)
	var paths := _controls_test_paths()
	var world = World3DScene.instantiate()
	world.controls_path = paths[0]
	world.settings_path = paths[1]
	root.add_child(world)
	await root.get_tree().process_frame
	world.apply_server_view(rules.view("Ash"))
	await root.get_tree().process_frame
	if not world.prompt_visible():
		fail.call("the training prompt is not shown in range of a target")
	elif world.prompt_line().find("F: Strike the Straw Dummy") < 0:
		fail.call("the training prompt does not name the attack key and target: " + world.prompt_line())
	if String(world.prompt_line()).find("12/12") < 0:
		fail.call("the training prompt does not show target health: " + world.prompt_line())
	var target_here: Dictionary = world.training_target_in_reach()
	if String(target_here.get("id", "")) != "straw_dummy":
		fail.call("the world does not pick the straw dummy in reach: " + str(target_here))
	if world.training_target_count() != 2:
		fail.call("the 3D world does not show two training targets: " + str(world.training_target_count()))
	if world.training_target_label_text("straw_dummy").find("Health 12 / 12") < 0:
		fail.call("the 3D target label does not show health: " + world.training_target_label_text("straw_dummy"))
	if world.combat_log_visible():
		fail.call("the combat log is visible before any strike")
	# Out of reach: no training prompt and no target in reach.
	_set_tile(rules, FAR_TILE)
	world.apply_server_view(rules.view("Ash"))
	await root.get_tree().process_frame
	if not world.training_target_in_reach().is_empty():
		fail.call("the 3D world still has a training target in reach out of range")
	if world.prompt_visible() and world.prompt_line().find("Strike the") >= 0:
		fail.call("the training prompt still shows out of range: " + world.prompt_line())
	# Connected client: quick press light, held press heavy, pick aimed at
	# the ground sweep. The client only sends the beat name.
	_set_tile(rules, TILE)
	var client = ClientScene.instantiate()
	client.address = ""
	client.controls_path = paths[0]
	client.settings_path = paths[1]
	root.add_child(client)
	await root.get_tree().process_frame
	var sent: Array = []
	client.link = func(message: Dictionary) -> void: sent.append(message)
	client.receive_view(rules.view("Ash"))
	await root.get_tree().process_frame
	if client.training_beat_for_press(100) != "light":
		fail.call("a quick press is not mapped to a light strike")
	if client.training_beat_for_press(600) != "heavy":
		fail.call("a held press is not mapped to a heavy strike")
	sent.clear()
	client._handle_town_action("attack", InputEventAction.new())
	if not sent.is_empty():
		fail.call("a press near a target sent a beat before the release: " + str(sent))
	client.finish_attack_press(10.0)
	if sent.is_empty() or String(sent[-1].get("action", "")) != "training_strike" or String((sent[-1].get("payload", {}) as Dictionary).get("beat", "")) != "light":
		fail.call("a quick attack press did not send a light training_strike: " + str(sent))
	sent.clear()
	client._handle_town_action("attack", InputEventAction.new())
	client.finish_attack_press(500.0)
	if sent.is_empty() or String((sent[-1].get("payload", {}) as Dictionary).get("beat", "")) != "heavy":
		fail.call("a held attack press did not send a heavy training_strike: " + str(sent))
	sent.clear()
	client._handle_town_action("pick", InputEventAction.new())
	if sent.is_empty() or String(sent[-1].get("action", "")) != "training_strike" or String((sent[-1].get("payload", {}) as Dictionary).get("beat", "")) != "sweep":
		fail.call("a pick aimed at the ground did not send a sweep: " + str(sent))
	# The combat log panel shows the server lines after a strike.
	rules.training.reset_all()
	rules.set_training_seed(_seed_for(rules, "heavy", "straw_dummy", true))
	_set_tile(rules, TILE)
	var seq := 90
	seq += 1
	var heavy: Dictionary = _strike(rules, seq, {"beat": "heavy", "target": "straw_dummy"})
	world.apply_server_view(heavy.get("view", {}))
	await root.get_tree().process_frame
	if not world.combat_log_visible():
		fail.call("the combat log is not shown after a training strike")
	if world.combat_log_text().find("heavy strike") < 0:
		fail.call("the combat log panel does not show the heavy strike: " + world.combat_log_text())
	# Miss line also reaches the panel.
	rules.training.reset_all()
	rules.set_training_seed(_seed_for(rules, "light", "straw_dummy", false))
	seq += 1
	var miss: Dictionary = _strike(rules, seq, {"beat": "light", "target": "straw_dummy"})
	world.apply_server_view(miss.get("view", {}))
	await root.get_tree().process_frame
	if world.combat_log_text().find("You miss the straw dummy") < 0:
		fail.call("the combat log panel does not show the miss line: " + world.combat_log_text())
	client.queue_free()
	world.queue_free()
	await root.get_tree().process_frame
	for path: String in paths:
		for one: String in [path, path + ".bak", path + ".bak.tmp", path + ".tmp"]:
			if FileAccess.file_exists(one):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(one))
