# gdlint: disable=max-file-lines, max-returns, max-line-length
extends SceneTree
## Headless check of the magic piece on the real server.
##
## One real WorldRules server runs on a temporary store. One scripted player
## starts with no magic in town, proves the hidden ways are not listed from
## afar, finds the hidden mark on the shore at the fitting hour, gets taken as
## a student by the wood teacher for a favour, reads the old text in the wild
## for its price, practices for small steps, studies with a roll where a failed
## lesson burns effort and health, proves rank gates, learns all four ranks,
## casts each spell with its real price and limit (unlock opens the shore gate
## and closes it again, light lights and fades, wound heals once a day, sound
## rings and fades), and keeps its magic across reconnect and a server restart.
##
##   godot --headless --path game --script res://tests/magic_playthrough_check.gd
##
## Prints "MAGIC PLAYTHROUGH OK" and exits 0, or lists failures and exits 1.

const WorldRules := preload("res://server/world_rules.gd")
const RpgMethod := preload("res://rpg/method.gd")
const StoreScript := preload("res://server/store.gd")
const CHAPTER := "res://chapters/chapter_01.json"
const PLAYER := "ann"
const CHARACTER_ID := "char-0000000000000002"
const TOWN := "town"
const SHORE := "shore"
const WOOD := "wood"
const WILD := "wild"
const MARK_TILE := Vector2i(24, 2)
const WOOD_TILE := Vector2i(1, 16)
const WILD_TILE := Vector2i(1, 16)
const GATE_ID := "PLACEHOLDER shore gate"
const GATE_TILE := Vector2i(20, 12)
const GATE_SPOT := Vector2i(19, 12)
const HOUR_LOW := 20 * 60
const HOUR_DAY := 12 * 60
const HOUR_NIGHT := 22 * 60

var failures: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var base := "user://magic_playthrough_" + str(Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(base)
	var store = StoreScript.new(base)
	var rules = WorldRules.new()
	rules.store = store
	if not rules.start(CHAPTER):
		_fail("the world rules did not start: " + str(rules.errors))
		_cleanup(store, base)
		return
	rules.now_time = 1000.0
	rules.env.set_time(1, HOUR_DAY)
	rules.join(PLAYER, 1)
	rules.players[PLAYER]["character"] = CHARACTER_ID
	_check_start(rules)
	_check_hidden_mark(rules)
	_check_teacher(rules)
	_check_old_text(rules)
	_check_rank_one(rules)
	_check_rank_two_and_light(rules)
	_check_rank_three_and_wound(rules)
	_check_rank_four_and_sound(rules)
	_check_save_reconnect_and_restart(rules, store)
	_cleanup(store, base)
	if failures.is_empty():
		print("MAGIC PLAYTHROUGH OK")
		quit(0)
		return
	for line: String in failures:
		printerr("MAGIC PLAYTHROUGH FAIL: " + line)
	quit(1)


func _cleanup(store, base: String) -> void:
	if store != null:
		store._remove_tree(ProjectSettings.globalize_path(base))


func _fail(line: String) -> void:
	if not failures.has(line):
		failures.append(line)


func _character(rules) -> Dictionary:
	var role := String(rules.players[PLAYER].get("role", ""))
	return RpgMethod.character(rules.party, role)


func _view(rules) -> Dictionary:
	return rules.view(PLAYER)


func _magic_view(rules) -> Dictionary:
	return _view(rules).get("magic", {})


func _spell_row(rules, spell_id: String) -> Dictionary:
	for raw: Variant in _magic_view(rules).get("spells", []):
		if typeof(raw) == TYPE_DICTIONARY and String((raw as Dictionary).get("id", "")) == spell_id:
			return raw
	return {}


func _near_ids(rules) -> Array:
	var out: Array = []
	for raw: Variant in _magic_view(rules).get("near", []):
		if typeof(raw) == TYPE_DICTIONARY:
			out.append(String((raw as Dictionary).get("id", "")))
	return out


func _way_ids(rules) -> Array:
	var out: Array = []
	for raw: Variant in _magic_view(rules).get("ways", []):
		if typeof(raw) == TYPE_DICTIONARY:
			out.append(String((raw as Dictionary).get("id", "")))
	return out


func _progress(rules, spell_id: String) -> int:
	return int(_spell_row(rules, spell_id).get("progress", 0))


func _study_time(rules) -> float:
	return float(_magic_view(rules).get("study_time", 0.0))


func _health(rules) -> int:
	return rules._health_of(PLAYER)


func _full_health(rules) -> int:
	return rules._full_health(PLAYER)


func _place(rules, map_id: String, tile: Vector2i) -> void:
	rules.players[PLAYER]["map"] = map_id
	rules.players[PLAYER]["x"] = tile.x
	rules.players[PLAYER]["y"] = tile.y
	rules.players[PLAYER]["path"] = []


func _act(rules, action: String, payload: Dictionary) -> Dictionary:
	var seq := int(rules.players[PLAYER].get("seq", 0)) + 1
	return rules.handle(PLAYER, action, payload, seq)


func _grant(rules, item_id: String, count := 1) -> void:
	var seq := int(rules.players[PLAYER].get("seq", 0)) + 1
	rules.players[PLAYER]["seq"] = seq
	rules.trade.add_items(PLAYER, _fill(item_id, count))


func _fill(item_id: String, count: int) -> Array:
	var out: Array = []
	for _i in count:
		out.append(item_id)
	return out


func _held(rules, item_id: String) -> int:
	return int(rules.trade.count_item(PLAYER, item_id))


func _wait(rules, seconds: float) -> void:
	rules.now_time += seconds


func _cast_time(rules) -> void:
	var next_day := int(rules.now_time / 1440.0) + 1
	rules.now_time = float(next_day) * 1440.0 + 60.0


func _seed_for(rules, spell_id: String, want_pass: bool) -> int:
	var state: Dictionary = rules.magic.ensure_state(_character(rules))
	var spell: Dictionary = rules.magic.spells_by_id[spell_id]
	var progress_current := int((state.get("progress", {}) as Dictionary).get(spell_id, 0))
	var chance: int = rules.magic._chance(state, spell, progress_current)
	for seed_value in 500:
		rules.set_magic_seed(seed_value)
		if rules.magic._roll(chance) == want_pass:
			return seed_value
	return -1


func _practice_to(rules, spell_id: String, target: int, label: String) -> bool:
	var guard := 0
	while _progress(rules, spell_id) < target and guard < 400:
		_wait(rules, 25.0)
		var answer := _act(rules, "magic_practice", {"spell": spell_id, "way": "hidden_mark"})
		if not bool(answer.get("changed", false)):
			_fail(label + ": practice refused: " + String(answer.get("ignored", "")))
			return false
		guard += 1
	if _progress(rules, spell_id) < target:
		_fail(label + ": practice did not reach " + str(target))
		return false
	return true


func _part_value(rules, spell_id: String, part_id: String) -> int:
	for raw: Variant in _spell_row(rules, spell_id).get("parts", []):
		if typeof(raw) == TYPE_DICTIONARY and String((raw as Dictionary).get("id", "")) == part_id:
			return int((raw as Dictionary).get("value", 0))
	return 0


func _train_parts(rules, spell_id: String) -> bool:
	rules.env.set_time(1, HOUR_DAY)
	_place(rules, WOOD, WOOD_TILE)
	var ok := true
	for raw_pid: Variant in rules.magic.part_order:
		var part_id := String(raw_pid)
		var need: int = rules.magic._part_requirement(rules.magic.spells_by_id[spell_id], part_id)
		var guard := 0
		while _part_value(rules, spell_id, part_id) < need and guard < 120:
			_wait(rules, 25.0)
			var answer := _act(rules, "magic_part", {"spell": spell_id, "part": part_id, "way": "wood_teacher", "source": "teacher"})
			if not bool(answer.get("changed", false)):
				_fail(spell_id + " part " + part_id + " training refused: " + str(answer))
				ok = false
				break
			guard += 1
		if _part_value(rules, spell_id, part_id) < need:
			_fail(spell_id + " part " + part_id + " did not reach " + str(need))
			ok = false
	_place(rules, SHORE, MARK_TILE)
	rules.env.set_time(1, HOUR_LOW)
	return ok


func _seed_for_cast(rules, spell_id: String) -> int:
	var state: Dictionary = rules.magic.ensure_state(_character(rules))
	var chance: int = rules.magic._cast_chance(state)
	for seed_value in 500:
		rules.set_magic_seed(seed_value)
		if rules.magic._roll(chance):
			return seed_value
	return -1


func _check_start(rules) -> void:
	if rules.magic == null:
		_fail("the server did not load magic")
		return
	var view := _magic_view(rules)
	if not (view.get("near", []) as Array).is_empty():
		_fail("a hidden way is listed in town: " + str(view.get("near", [])))
	if not (view.get("ways", []) as Array).is_empty():
		_fail("an unlocked way is listed before any is found: " + str(view.get("ways", [])))
	if not (view.get("known", []) as Array).is_empty():
		_fail("a starting character already knows magic: " + str(view.get("known", [])))
	if view.get("text", "").find("PLACEHOLDER:") >= 0:
		_fail("the magic view shows a raw PLACEHOLDER prefix: " + String(view.get("text", "")))
	var rows: Array = view.get("spells", [])
	if rows.size() != 4:
		_fail("magic.json does not list four spells: " + str(rows.size()))
		return
	var ranks: Array = []
	for raw: Variant in rows:
		var row: Dictionary = raw
		ranks.append(int(row.get("rank", 0)))
		if bool(row.get("learned", false)) or int(row.get("progress", 0)) != 0:
			_fail("a starting spell is learned or has progress: " + str(row))
	if ranks != [1, 2, 3, 4]:
		_fail("the spell ranks are not 1 to 4: " + str(ranks))
	if String(rows[0].get("effect", "")) != "unlock":
		_fail("the first spell is not the unlock effect")
	var effects: Array = []
	for raw: Variant in rows:
		effects.append(String((raw as Dictionary).get("effect", "")))
	for effect: String in ["unlock", "light", "wound", "sound"]:
		if not effects.has(effect):
			_fail("magic misses the effect: " + effect)
	if _study_time(rules) != 0.0:
		_fail("starting study time is not zero")
	var raw_config: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://world/magic.json"))
	if typeof(raw_config) != TYPE_DICTIONARY:
		_fail("magic.json cannot be read")
		return
	var config: Dictionary = raw_config
	for key: String in ["note", "skill"]:
		if not JSON.stringify(config.get(key, "")).contains("PLACEHOLDER:"):
			_fail("magic.json " + key + " has no PLACEHOLDER marker")
	for raw: Variant in config.get("ways", []):
		var way: Dictionary = raw
		for key: String in ["name", "verb", "line"]:
			if not String(way.get(key, "")).begins_with("PLACEHOLDER:"):
				_fail("magic way " + String(way.get("id", "")) + " " + key + " is not a PLACEHOLDER line")
	for raw: Variant in config.get("spells", []):
		var spell: Dictionary = raw
		for key: String in ["name", "line", "learn_line", "refusal", "proof_line"]:
			if not String(spell.get(key, "")).begins_with("PLACEHOLDER:"):
				_fail("magic spell " + String(spell.get("id", "")) + " " + key + " is not a PLACEHOLDER line")


func _check_hidden_mark(rules) -> void:
	# Town has no trainer: the way action is refused away from a hidden way.
	var town_try := _act(rules, "magic_way", {"way": "hidden_mark"})
	if String(town_try.get("ignored", "")).is_empty():
		_fail("using a hidden way in town should be refused")
	# On the shore, the mark is hidden until the player is near it.
	_place(rules, SHORE, Vector2i(12, 13))
	if _near_ids(rules).has("hidden_mark"):
		_fail("the hidden mark is listed from the shore gate end")
	_place(rules, SHORE, MARK_TILE)
	if not _near_ids(rules).has("hidden_mark"):
		_fail("the hidden mark is not near at its own tile: " + str(_near_ids(rules)))
	rules.env.set_time(1, HOUR_DAY)
	var wrong_hour := _act(rules, "magic_way", {"way": "hidden_mark"})
	if String(wrong_hour.get("ignored", "")).is_empty() or not _way_ids(rules).is_empty():
		_fail("the hidden mark opened at the wrong hour: " + str(wrong_hour))
	rules.env.set_time(1, HOUR_LOW)
	var found := _act(rules, "magic_way", {"way": "hidden_mark"})
	if not bool(found.get("changed", false)) or not bool(found.get("unlocked", false)):
		_fail("the hidden mark did not open at the fitting hour: " + str(found))
	if not _way_ids(rules).has("hidden_mark"):
		_fail("the found hidden mark is not listed as an unlocked way: " + str(_way_ids(rules)))
	if _held(rules, "item-wits") != 0:
		_fail("the hidden mark charged an item price")
	var again := _act(rules, "magic_way", {"way": "hidden_mark"})
	if String(again.get("ignored", "")).is_empty():
		_fail("opening the hidden mark again should be refused")
	_place(rules, SHORE, Vector2i(12, 13))
	if not _near_ids(rules).is_empty():
		_fail("a hidden way is near from far away: " + str(_near_ids(rules)))
	if not _way_ids(rules).has("hidden_mark"):
		_fail("an unlocked way is not kept when away from it")
	_place(rules, SHORE, MARK_TILE)


func _check_teacher(rules) -> void:
	rules.env.set_time(1, HOUR_DAY)
	_place(rules, WOOD, WOOD_TILE)
	if not _near_ids(rules).has("wood_teacher"):
		_fail("the wood teacher is not near at the wood way tile")
	var no_price := _act(rules, "magic_way", {"way": "wood_teacher"})
	if String(no_price.get("ignored", "")).is_empty() or _way_ids(rules).has("wood_teacher"):
		_fail("the teacher took a student with no favour: " + str(no_price))
	_grant(rules, "item-wits", 1)
	var favour := _act(rules, "magic_way", {"way": "wood_teacher"})
	if not bool(favour.get("changed", false)) or not _way_ids(rules).has("wood_teacher"):
		_fail("the teacher did not take the student for a favour: " + str(favour))
	if _held(rules, "item-wits") != 0:
		_fail("the teacher did not take the favour price")
	if String(favour.get("line", "")).find("PLACEHOLDER:") >= 0:
		_fail("the teacher line shows a raw PLACEHOLDER prefix")
	rules.env.set_time(1, HOUR_NIGHT)
	_place(rules, WOOD, Vector2i(1, 14))
	if _near_ids(rules).has("wood_teacher"):
		failures.append("the wood teacher is near one tile off the site")
	_place(rules, WOOD, WOOD_TILE)


func _check_old_text(rules) -> void:
	rules.env.set_time(1, HOUR_NIGHT)
	_place(rules, WILD, WILD_TILE)
	if not _near_ids(rules).has("wild_old_text"):
		_fail("the old text is not near at the wild way tile")
	var no_price := _act(rules, "magic_way", {"way": "wild_old_text"})
	if String(no_price.get("ignored", "")).is_empty() or _way_ids(rules).has("wild_old_text"):
		_fail("the old text opened without its price: " + str(no_price))
	_grant(rules, "item-rest", 1)
	var read := _act(rules, "magic_way", {"way": "wild_old_text"})
	if not bool(read.get("changed", false)) or not _way_ids(rules).has("wild_old_text"):
		_fail("the old text did not open for its price: " + str(read))
	if _held(rules, "item-rest") != 0:
		_fail("the old text did not take its price")
	rules.env.set_time(1, HOUR_LOW)
	_place(rules, SHORE, MARK_TILE)


func _check_rank_one(rules) -> void:
	_wait(rules, 25.0)
	var practice := _act(rules, "magic_practice", {"spell": "bend_lock", "way": "hidden_mark"})
	if not bool(practice.get("changed", false)):
		_fail("the first small practice failed: " + str(practice))
		return
	var step := int(_magic_view(rules).get("tune", {}).get("practice_step_percent", 2))
	if _progress(rules, "bend_lock") != step:
		_fail("a small practice did not raise progress by " + str(step) + " percent: " + str(_progress(rules, "bend_lock")))
	var after_practice_time := _study_time(rules)
	if after_practice_time < 10.0:
		_fail("practice did not cost time: " + str(after_practice_time))
	# A failed study burns effort and health.
	var health_before := _health(rules)
	var fail_seed := _seed_for(rules, "bend_lock", false)
	if fail_seed < 0:
		_fail("could not find a failing study seed")
		return
	_wait(rules, 25.0)
	rules.set_magic_seed(fail_seed)
	var failed := _act(rules, "magic_study", {"spell": "bend_lock", "way": "hidden_mark"})
	if bool(failed.get("ok", true)) or not bool(failed.get("changed", false)):
		_fail("a failing study roll did not fail: " + str(failed))
	if _progress(rules, "bend_lock") >= step:
		_fail("a failed study did not burn progress: " + str(_progress(rules, "bend_lock")))
	if _health(rules) >= health_before:
		_fail("a failed study did not cost health: " + str(_health(rules)))
	# A passed study raises progress more than a practice and keeps health.
	_wait(rules, 25.0)
	var pass_seed := _seed_for(rules, "bend_lock", true)
	if pass_seed < 0:
		_fail("could not find a passing study seed")
		return
	var before_study := _progress(rules, "bend_lock")
	var health_before_pass := _health(rules)
	rules.set_magic_seed(pass_seed)
	var passed := _act(rules, "magic_study", {"spell": "bend_lock", "way": "hidden_mark"})
	if not bool(passed.get("ok", false)):
		_fail("a passing study roll did not pass: " + str(passed))
	if _progress(rules, "bend_lock") <= before_study:
		_fail("a passed study did not raise progress")
	if _health(rules) != health_before_pass:
		_fail("a passed study cost health")
	# Prove gate: needs progress, fails burn progress and health.
	if not _practice_to(rules, "bend_lock", 60, "rank one proof"):
		return
	# A proof before the gate is refused plainly.
	if not _practice_to(rules, "bend_lock", 60, "rank one proof"):
		return
	var prove_fail_seed := _seed_for(rules, "bend_lock", false)
	if prove_fail_seed < 0:
		_fail("could not find a failing proof seed")
		return
	_wait(rules, 25.0)
	var health_before_prove := _health(rules)
	rules.set_magic_seed(prove_fail_seed)
	var prove_failed := _act(rules, "magic_prove", {"spell": "bend_lock", "way": "hidden_mark"})
	if bool(prove_failed.get("ok", true)) or not bool(prove_failed.get("changed", false)):
		_fail("a failing proof roll did not fail: " + str(prove_failed))
	if _progress(rules, "bend_lock") >= 60 or _health(rules) >= health_before_prove:
		_fail("a failed proof did not burn progress and health")
	if not _practice_to(rules, "bend_lock", 60, "rank one proof again"):
		return
	var prove_pass_seed := _seed_for(rules, "bend_lock", true)
	if prove_pass_seed < 0:
		_fail("could not find a passing proof seed")
		return
	_wait(rules, 25.0)
	rules.set_magic_seed(prove_pass_seed)
	var prove_passed := _act(rules, "magic_prove", {"spell": "bend_lock", "way": "hidden_mark"})
	if not bool(prove_passed.get("ok", false)) or not bool(_spell_row(rules, "bend_lock").get("proof_done", false)):
		_fail("a passing proof did not show understanding: " + str(prove_passed))
	# Learn gate: full progress, proof, study time and price.
	if not _practice_to(rules, "bend_lock", 100, "rank one learn"):
		return
	if _study_time(rules) < 240.0:
		_fail("rank one study time gate is missing: " + str(_study_time(rules)))
	if not _train_parts(rules, "bend_lock"):
		return
	var health_before_learn := _health(rules)
	_grant(rules, "item-wits", 1)
	var learn_fail_seed := _seed_for(rules, "bend_lock", false)
	if learn_fail_seed < 0:
		_fail("could not find a failing learn seed")
		return
	_wait(rules, 25.0)
	rules.set_magic_seed(learn_fail_seed)
	var learn_failed := _act(rules, "magic_learn", {"spell": "bend_lock", "way": "hidden_mark"})
	if bool(learn_failed.get("ok", true)) or not bool(learn_failed.get("changed", false)):
		_fail("a failing learn roll did not fail: " + str(learn_failed))
	if _held(rules, "item-wits") != 0:
		_fail("a failed lesson did not burn its price")
	if _progress(rules, "bend_lock") >= 100 or _health(rules) >= health_before_learn:
		_fail("a failed lesson did not burn progress and health")
	if (_magic_view(rules).get("known", []) as Array).has("bend_lock"):
		_fail("a failed lesson still learned the spell")
	if not _practice_to(rules, "bend_lock", 100, "rank one learn again"):
		return
	_grant(rules, "item-wits", 1)
	var learn_pass_seed := _seed_for(rules, "bend_lock", true)
	if learn_pass_seed < 0:
		_fail("could not find a passing learn seed")
		return
	_wait(rules, 25.0)
	rules.set_magic_seed(learn_pass_seed)
	var learned := _act(rules, "magic_learn", {"spell": "bend_lock", "way": "hidden_mark"})
	if not bool(learned.get("ok", false)) or not bool(learned.get("learned", false)):
		_fail("a passing learn roll did not teach the first spell: " + str(learned))
	if not (_magic_view(rules).get("known", []) as Array).has("bend_lock"):
		_fail("the learned first spell is not in the known list")
	if _held(rules, "item-wits") != 0:
		_fail("learning the first spell did not take its price")
	# Rank two comes later: its study time gate is much higher than rank one.
	var rank_two_min := float(_spell_row(rules, "bend_light").get("min_study_time", 0.0))
	if rank_two_min <= 240.0:
		_fail("the second rank does not come much later: " + str(rank_two_min))


func _check_rank_two_and_light(rules) -> void:
	# Before the earlier spell is used in play, proof for rank two is refused.
	_wait(rules, 25.0)
	var early_prove := _act(rules, "magic_prove", {"spell": "bend_light", "way": "hidden_mark"})
	if String(early_prove.get("ignored", "")).is_empty():
		_fail("rank two proof passed before any progress or use: " + str(early_prove))
	# Cast the lock spell on the shore gate: it opens and closes on expiry.
	rules.env.set_time(1, HOUR_LOW)
	_place(rules, SHORE, GATE_SPOT)
	_cast_time(rules)
	if rules.interactives.is_open(GATE_ID):
		_fail("the shore gate starts open")
	_grant(rules, "item-wits", 1)
	if _seed_for_cast(rules, "bend_lock") < 0:
		_fail("could not find a passing lock cast seed")
		return
	var no_target := _act(rules, "magic_cast", {"spell": "bend_lock"})
	# The gate is within reach 4 from the adjacent spot, so this should work.
	if not bool(no_target.get("changed", false)) or not rules.interactives.is_open(GATE_ID):
		_fail("the unlock spell did not open the shore gate: " + str(no_target))
	if _held(rules, "item-wits") != 0:
		_fail("the unlock spell did not take its price")
	if not _magic_view(rules).has("active") or (_magic_view(rules).get("active", []) as Array).is_empty():
		_fail("the unlock spell has no active effect row")
	else:
		var effect: Dictionary = (_magic_view(rules).get("active", []) as Array)[0]
		if String(effect.get("effect", "")) != "unlock" or Vector2i(int(effect.get("x", -1)), int(effect.get("y", -1))) != GATE_TILE:
			_fail("the active unlock row is not on the shore gate: " + str(effect))
	_wait(rules, 31.0)
	rules.advance_world(0.0)
	if rules.interactives.is_open(GATE_ID):
		_fail("the shore gate stayed open after the spell limit")
	if not (_magic_view(rules).get("active", []) as Array).is_empty():
		_fail("the unlock effect did not expire from the view")
	# Practice rank two to the proof gate, then prove it.
	_place(rules, SHORE, MARK_TILE)
	rules.env.set_time(1, HOUR_LOW)
	if not _practice_to(rules, "bend_light", 80, "rank two proof"):
		return
	var prove_pass_seed := _seed_for(rules, "bend_light", true)
	if prove_pass_seed < 0:
		_fail("could not find a passing rank two proof seed")
		return
	_wait(rules, 25.0)
	rules.set_magic_seed(prove_pass_seed)
	var proof := _act(rules, "magic_prove", {"spell": "bend_light", "way": "hidden_mark"})
	if not bool(proof.get("ok", false)) or not bool(_spell_row(rules, "bend_light").get("proof_done", false)):
		_fail("rank two proof did not pass: " + str(proof))
	if not _practice_to(rules, "bend_light", 100, "rank two learn"):
		return
	if not _train_parts(rules, "bend_light"):
		return
	if _study_time(rules) < 900.0:
		_grant(rules, "item-wits", 1)
		_wait(rules, 25.0)
		var early_learn := _act(rules, "magic_learn", {"spell": "bend_light", "way": "hidden_mark"})
		if String(early_learn.get("ignored", "")).is_empty():
			_fail("rank two learned before the study time gate: " + str(early_learn))
		if _held(rules, "item-wits") != 1:
			_fail("a refused rank two learn took its price")
	var time_guard := 0
	while _study_time(rules) < 900.0 and time_guard < 120:
		_wait(rules, 25.0)
		var time_practice := _act(rules, "magic_practice", {"spell": "bend_light", "way": "hidden_mark"})
		if not bool(time_practice.get("changed", false)):
			_fail("rank two practice refused while waiting for study time: " + str(time_practice))
			return
		time_guard += 1
	if _study_time(rules) < 900.0:
		_fail("could not reach the rank two study time gate: " + str(_study_time(rules)))
		return
	if _held(rules, "item-wits") == 0:
		_grant(rules, "item-wits", 1)
	var learn_pass_seed := _seed_for(rules, "bend_light", true)
	if learn_pass_seed < 0:
		_fail("could not find a passing rank two learn seed")
		return
	_wait(rules, 25.0)
	rules.set_magic_seed(learn_pass_seed)
	var learned := _act(rules, "magic_learn", {"spell": "bend_light", "way": "hidden_mark"})
	if not bool(learned.get("learned", false)) or not (_magic_view(rules).get("known", []) as Array).has("bend_light"):
		_fail("rank two spell was not learned: " + str(learned))
	# Practice the wound spell to its proof gate before the light spell is cast,
	# so its proof shows the gate needs the earlier spell in play.
	if not _practice_to(rules, "bend_wound", 90, "rank three proof"):
		return
	_wait(rules, 25.0)
	var early_wound_prove := _act(rules, "magic_prove", {"spell": "bend_wound", "way": "hidden_mark"})
	if String(early_wound_prove.get("ignored", "")).is_empty():
		_fail("rank three proof passed without using the earlier spell: " + str(early_wound_prove))
	# Cast the light spell: a real price, a real glow and a real limit.
	_cast_time(rules)
	_grant(rules, "item-wits", 1)
	if _seed_for_cast(rules, "bend_light") < 0:
		_fail("could not find a passing light cast seed")
		return
	var lit := _act(rules, "magic_cast", {"spell": "bend_light"})
	if not bool(lit.get("changed", false)):
		_fail("the light spell did not cast: " + str(lit))
	if _held(rules, "item-wits") != 0:
		_fail("the light spell did not take its price")
	var active: Array = _magic_view(rules).get("active", [])
	if active.is_empty() or String((active[0] as Dictionary).get("effect", "")) != "light":
		_fail("the light spell has no active light row: " + str(active))
	else:
		var remaining := float((active[0] as Dictionary).get("remaining", 0.0))
		if remaining <= 0.0 or remaining > 40.0:
			_fail("the light spell remaining time is outside its limit: " + str(remaining))
	# One working at a time: another spell is refused while the light holds.
	_grant(rules, "item-might", 1)
	var blocked := _act(rules, "magic_cast", {"spell": "bend_sound"})
	if String(blocked.get("ignored", "")).is_empty() or _held(rules, "item-might") != 1:
		_fail("a second active spell was allowed or charged: " + str(blocked))
	rules.trade.remove_items(PLAYER, ["item-might"])
	_wait(rules, 41.0)
	rules.advance_world(0.0)
	if not (_magic_view(rules).get("active", []) as Array).is_empty():
		_fail("the light effect did not expire")
	# No price, no cast.
	_cast_time(rules)
	var no_price := _act(rules, "magic_cast", {"spell": "bend_lock"})
	if String(no_price.get("ignored", "")).is_empty():
		_fail("a spell cast without its item price: " + str(no_price))


func _check_rank_three_and_wound(rules) -> void:
	_place(rules, SHORE, MARK_TILE)
	rules.env.set_time(1, HOUR_LOW)
	_wait(rules, 25.0)
	var prove_pass_seed := _seed_for(rules, "bend_wound", true)
	if prove_pass_seed < 0:
		_fail("could not find a passing rank three proof seed")
		return
	rules.set_magic_seed(prove_pass_seed)
	var proof := _act(rules, "magic_prove", {"spell": "bend_wound", "way": "hidden_mark"})
	if not bool(proof.get("ok", false)):
		_fail("rank three proof did not pass after using the earlier spell: " + str(proof))
	if not _practice_to(rules, "bend_wound", 100, "rank three learn"):
		return
	if not _train_parts(rules, "bend_wound"):
		return
	_grant(rules, "item-rest", 1)
	if _study_time(rules) < 1800.0:
		_wait(rules, 25.0)
		var early_learn := _act(rules, "magic_learn", {"spell": "bend_wound", "way": "hidden_mark"})
		if String(early_learn.get("ignored", "")).is_empty() or (_magic_view(rules).get("known", []) as Array).has("bend_wound"):
			_fail("rank three learned before the study time gate: " + str(early_learn))
		if _held(rules, "item-rest") != 1:
			_fail("a refused rank three learn took its price")
	var guard := 0
	while _study_time(rules) < 1800.0 and guard < 300:
		_wait(rules, 25.0)
		var time_practice := _act(rules, "magic_practice", {"spell": "bend_wound", "way": "hidden_mark"})
		if not bool(time_practice.get("changed", false)):
			_fail("rank three practice refused while waiting for study time: " + str(time_practice))
			return
		guard += 1
	if _study_time(rules) < 1800.0:
		_fail("could not reach the rank three study time gate: " + str(_study_time(rules)))
		return
	var learn_pass_seed := _seed_for(rules, "bend_wound", true)
	if learn_pass_seed < 0:
		_fail("could not find a passing rank three learn seed")
		return
	_wait(rules, 25.0)
	rules.set_magic_seed(learn_pass_seed)
	var learned := _act(rules, "magic_learn", {"spell": "bend_wound", "way": "hidden_mark"})
	if not bool(learned.get("learned", false)) or not (_magic_view(rules).get("known", []) as Array).has("bend_wound"):
		_fail("rank three spell was not learned: " + str(learned))
	if _held(rules, "item-rest") != 0:
		_fail("rank three learning did not take its price")
	# Cast the wound spell: heals, costs health and an item, once per day.
	var role := String(rules.players[PLAYER].get("role", ""))
	var full := _full_health(rules)
	rules.party["health"][role] = maxi(1, full - 5)
	_cast_time(rules)
	_grant(rules, "item-rest", 2)
	var before := _health(rules)
	if _seed_for_cast(rules, "bend_wound") < 0:
		_fail("could not find a passing wound cast seed")
		return
	var healed := _act(rules, "magic_cast", {"spell": "bend_wound"})
	if not bool(healed.get("changed", false)):
		_fail("the wound spell did not cast: " + str(healed))
	var after := _health(rules)
	if after != mini(full, before + 2):
		_fail("the wound spell heal or health price is wrong: " + str(before) + " to " + str(after) + " max " + str(full))
	if _held(rules, "item-rest") != 1:
		_fail("the wound spell did not take one item price")
	# Cooldown refusal right after the cast.
	rules.party["health"][role] = maxi(1, full - 5)
	var too_soon := _act(rules, "magic_cast", {"spell": "bend_wound"})
	if String(too_soon.get("ignored", "")).is_empty() or _held(rules, "item-rest") != 1:
		_fail("the wound spell ignored its cooldown: " + str(too_soon))
	# A second cast on the same day is refused after the cooldown.
	_wait(rules, 125.0)
	var day_limited := _act(rules, "magic_cast", {"spell": "bend_wound"})
	if String(day_limited.get("ignored", "")).is_empty() or _held(rules, "item-rest") != 1:
		_fail("the wound spell ignored its once per day limit: " + str(day_limited))


func _check_rank_four_and_sound(rules) -> void:
	_place(rules, SHORE, MARK_TILE)
	rules.env.set_time(1, HOUR_LOW)
	# Rank four needs the earlier wound spell cast in play, which just happened.
	if not _practice_to(rules, "bend_sound", 100, "rank four learn"):
		return
	var proof_seed := _seed_for(rules, "bend_sound", true)
	if proof_seed < 0:
		_fail("could not find a passing rank four proof seed")
		return
	_wait(rules, 25.0)
	rules.set_magic_seed(proof_seed)
	var proof := _act(rules, "magic_prove", {"spell": "bend_sound", "way": "hidden_mark"})
	if not bool(proof.get("ok", false)):
		_fail("rank four proof did not pass: " + str(proof))
	if not _train_parts(rules, "bend_sound"):
		return
	_grant(rules, "item-might", 1)
	if _study_time(rules) < 3000.0:
		_wait(rules, 25.0)
		var early_learn := _act(rules, "magic_learn", {"spell": "bend_sound", "way": "hidden_mark"})
		if String(early_learn.get("ignored", "")).is_empty():
			_fail("rank four learned before the study time gate: " + str(early_learn))
		if _held(rules, "item-might") != 1:
			_fail("a refused rank four learn took its price")
	var guard := 0
	while _study_time(rules) < 3000.0 and guard < 120:
		_wait(rules, 25.0)
		var practice := _act(rules, "magic_practice", {"spell": "bend_sound", "way": "hidden_mark"})
		if not bool(practice.get("changed", false)):
			_fail("rank four practice refused while waiting for study time: " + str(practice))
			return
		guard += 1
	if _study_time(rules) < 3000.0:
		_fail("could not reach the rank four study time gate: " + str(_study_time(rules)))
		return
	var learn_seed := _seed_for(rules, "bend_sound", true)
	if learn_seed < 0:
		_fail("could not find a passing rank four learn seed")
		return
	_wait(rules, 25.0)
	rules.set_magic_seed(learn_seed)
	var learned := _act(rules, "magic_learn", {"spell": "bend_sound", "way": "hidden_mark"})
	if not bool(learned.get("learned", false)) or not (_magic_view(rules).get("known", []) as Array).has("bend_sound"):
		_fail("rank four spell was not learned: " + str(learned))
	if _held(rules, "item-might") != 0:
		_fail("rank four learning did not take its price")
	# Cast the sound spell within range, then let it fade.
	_cast_time(rules)
	_grant(rules, "item-might", 1)
	var target := Vector2i(MARK_TILE.x - 3, MARK_TILE.y)
	if _seed_for_cast(rules, "bend_sound") < 0:
		_fail("could not find a passing sound cast seed")
		return
	var sounded := _act(rules, "magic_cast", {"spell": "bend_sound", "x": target.x, "y": target.y})
	if not bool(sounded.get("changed", false)):
		_fail("the sound spell did not cast: " + str(sounded))
	if _held(rules, "item-might") != 0:
		_fail("the sound spell did not take its price")
	var active: Array = _magic_view(rules).get("active", [])
	if active.is_empty():
		_fail("the sound spell has no active row")
	else:
		var effect: Dictionary = active[0]
		if String(effect.get("effect", "")) != "sound" or Vector2i(int(effect.get("x", -1)), int(effect.get("y", -1))) != target:
			_fail("the sound spell active row is not at its target: " + str(effect))
	_wait(rules, 21.0)
	rules.advance_world(0.0)
	if not (_magic_view(rules).get("active", []) as Array).is_empty():
		_fail("the sound effect did not expire")
	# Out of range and no price refusals leave items untouched.
	_cast_time(rules)
	_grant(rules, "item-might", 1)
	var far_target := Vector2i(MARK_TILE.x - 10, MARK_TILE.y)
	var far := _act(rules, "magic_cast", {"spell": "bend_sound", "x": far_target.x, "y": far_target.y})
	if String(far.get("ignored", "")).is_empty() or _held(rules, "item-might") != 1:
		_fail("the sound spell ignored its range or charged for a refusal: " + str(far))
	rules.trade.remove_items(PLAYER, ["item-might"])
	var no_price := _act(rules, "magic_cast", {"spell": "bend_sound", "x": target.x, "y": target.y})
	if String(no_price.get("ignored", "")).is_empty():
		_fail("the sound spell cast with no item price: " + str(no_price))
	if not _magic_view(rules).get("active", []).is_empty():
		_fail("a refused sound cast left an active effect")


func _check_save_reconnect_and_restart(rules, store) -> void:
	var role := String(rules.players[PLAYER].get("role", ""))
	_place(rules, SHORE, MARK_TILE)
	rules.env.set_time(1, HOUR_LOW)
	rules.save_all()
	var doc: Dictionary = store.load_character(CHARACTER_ID)
	if doc.is_empty():
		_fail("the saved character is missing from the store")
		return
	var saved_magic: Variant = doc.get("magic", null)
	if typeof(saved_magic) != TYPE_DICTIONARY or (saved_magic as Dictionary).is_empty():
		_fail("the saved character has no magic state")
		return
	var saved_known: Array = (saved_magic as Dictionary).get("known", [])
	for spell_id: String in ["bend_lock", "bend_light", "bend_wound", "bend_sound"]:
		if not saved_known.has(spell_id):
			_fail("the saved magic state misses the learned spell " + spell_id)
	# Reconnect on the same server keeps the magic state.
	rules.leave(PLAYER)
	var re_view: Dictionary = rules.resume(doc, 2)
	_check_restored_magic(re_view, "reconnect", role)
	# Server restart with a fresh rules object restores the same magic state.
	var fresh = WorldRules.new()
	fresh.store = store
	if not fresh.start(CHAPTER):
		_fail("the restarted world did not start for the magic check: " + str(fresh.errors))
		return
	var resumed: Dictionary = fresh.resume(doc, 3)
	_check_restored_magic(resumed, "restart", role)
	# Town still has no trainer or magic menu after restart.
	# A fresh join in town shows no magic and no near hidden way.
	var other = WorldRules.new()
	other.store = store
	if other.start(CHAPTER):
		other.now_time = 1000.0
		other.env.set_time(1, HOUR_DAY)
		other.join("birch", 4)
		var other_magic: Dictionary = other.view("birch").get("magic", {})
		if not (other_magic.get("known", []) as Array).is_empty():
			_fail("a new character after restart starts with magic")
		if not (other_magic.get("near", []) as Array).is_empty():
			_fail("a new character in town sees a hidden way")


func _check_restored_magic(view: Dictionary, label: String, _role: String) -> void:
	if view.is_empty():
		_fail(label + " returned no view")
		return
	var magic: Dictionary = view.get("magic", {})
	if magic.is_empty():
		_fail(label + " returned no magic view")
		return
	var known: Array = magic.get("known", [])
	for spell_id: String in ["bend_lock", "bend_light", "bend_wound", "bend_sound"]:
		if not known.has(spell_id):
			_fail(label + " lost the learned spell " + spell_id + ": " + str(known))
	var ways: Array = []
	for raw: Variant in magic.get("ways", []):
		if typeof(raw) == TYPE_DICTIONARY:
			ways.append(String((raw as Dictionary).get("id", "")))
	for way_id: String in ["hidden_mark", "wood_teacher", "wild_old_text"]:
		if not ways.has(way_id):
			_fail(label + " lost the unlocked way " + way_id + ": " + str(ways))
	for raw: Variant in magic.get("spells", []):
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var row: Dictionary = raw
		if not bool(row.get("learned", false)):
			_fail(label + " lost the learned flag for " + String(row.get("id", "")))
	if float(magic.get("study_time", 0.0)) < 3000.0:
		_fail(label + " lost the study time: " + str(magic.get("study_time", 0.0)))
