extends SceneTree
# gdlint: disable=max-file-lines, max-returns, max-line-length
## Headless check for every new numeric tuning value in the part_knowledge
## block and in each spell's part_requirements object of game/world/magic.json.
## Each value is set only in an in-memory test copy to two probe levels, then a
## real server magic call runs and the outcome must move. A value that changes
## nothing fails and names the value.
##
##   godot --headless --path game --script res://tests/magic_knowledge_values_check.gd
##
## Prints one MAGIC KNOWLEDGE VALUES COVER line per value and finishes with
## "MAGIC KNOWLEDGE VALUES OK (<values> values covered, <cases> cases, self-break failed then restored)".

const WorldRules := preload("res://server/world_rules.gd")
const RpgMethod := preload("res://rpg/method.gd")
const CHAPTER := "res://chapters/chapter_01.json"
const PLAYER := "Ash"
const SHORE := "shore"
const WOOD := "wood"
const WILD := "wild"
const MARK_TILE := Vector2i(24, 2)
const WOOD_TILE := Vector2i(1, 16)
const WILD_TILE := Vector2i(1, 16)
const HOUR_LOW := 20 * 60
const HOUR_DAY := 12 * 60
const HOUR_NIGHT := 22 * 60
const PART_IDS := ["theory", "form", "word", "feel"]

var failures: Array = []
var case_count := 0
var value_count := 0
var _rules = null


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	_rules = _new_world()
	if _rules == null:
		_case("world setup", false, "world setup failed")
		_finish()
		return
	var values := _collect_values()
	for key: String in values:
		var res := _probe_value(key)
		print(
			"MAGIC KNOWLEDGE VALUES COVER %s : %s -> %s : %s"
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
			"MAGIC KNOWLEDGE VALUES OK (%d values covered, %d cases, self-break failed then restored)"
			% [value_count, case_count]
		)
		quit(0)
		return
	for failure: String in failures:
		printerr("MAGIC KNOWLEDGE VALUES FAIL: " + failure)
	quit(1)


func _case(name: String, ok: bool, detail := "") -> bool:
	case_count += 1
	if ok:
		print("MAGIC KNOWLEDGE VALUES CASE " + name + ": PASS")
		return true
	print("MAGIC KNOWLEDGE VALUES CASE " + name + ": FAIL")
	failures.append(name + ": " + detail)
	printerr("MAGIC KNOWLEDGE VALUES FAIL: " + name + ": " + detail)
	return false


func _new_world():
	var rules = WorldRules.new()
	if not rules.start(CHAPTER):
		failures.append("world did not start: " + str(rules.errors))
		return null
	rules.now_time = 1000.0
	rules.env.set_time(1, HOUR_DAY)
	rules.join(PLAYER, 1)
	rules.players[PLAYER]["map"] = SHORE
	rules.players[PLAYER]["x"] = MARK_TILE.x
	rules.players[PLAYER]["y"] = MARK_TILE.y
	rules.players[PLAYER]["path"] = []
	return rules


func _collect_values() -> Array:
	var keys: Array = []
	var tuning: Dictionary = _rules.magic.part_tuning
	for raw: Variant in tuning:
		var value: Variant = tuning[raw]
		if typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT:
			keys.append(String(raw))
	for raw_id: Variant in _rules.magic.spell_order:
		var spell_id := String(raw_id)
		var req: Dictionary = (_rules.magic.spells_by_id[spell_id] as Dictionary).get("part_requirements", {})
		for part_id: String in PART_IDS:
			keys.append("spell." + spell_id + "." + part_id)
	keys.sort()
	return keys


func _character(rules, who: String) -> Dictionary:
	var role := String(rules.players[who].get("role", ""))
	return RpgMethod.character(rules.party, role)


func _unlock_ways(rules, character: Dictionary) -> void:
	var state: Dictionary = rules.magic.ensure_state(character)
	var ways: Dictionary = {}
	for raw_id: Variant in rules.magic.way_order:
		ways[String(raw_id)] = {"unlocked": true}
	state["ways"] = ways


func _fresh_character() -> Dictionary:
	var character: Dictionary = RpgMethod.new_character()
	_unlock_ways(_rules, character)
	return character


func _part_value(character: Dictionary, spell_id: String, part_id: String) -> int:
	var state: Dictionary = _rules.magic.ensure_state(character)
	return int(_rules.magic._part_values(state, spell_id).get(part_id, 0))


func _part_time(character: Dictionary) -> float:
	var state: Dictionary = _rules.magic.ensure_state(character)
	return float(state.get("part_time", 0.0))


func _act(rules, action: String, payload: Dictionary) -> Dictionary:
	var seq := int(rules.players[PLAYER].get("seq", 0)) + 1
	return rules.handle(PLAYER, action, payload, seq)


func _grant_item(who: String) -> void:
	if int(_rules.trade.count_item(who, "item-wits")) < 1:
		_rules.trade.add_items(who, ["item-wits"])


func _gain_once(field: String, value: float, source: String, part_id: String, map_id: String, tile: Vector2i, minute: int, way_id: String) -> Dictionary:
	var old: Variant = _rules.magic.part_tuning[field]
	_rules.magic.part_tuning[field] = value
	var character := _fresh_character()
	var result: Dictionary = _rules.magic.gain_part(
		character,
		map_id,
		tile,
		{"spell": "bend_lock", "part": part_id, "source": source, "way": way_id},
		100.0,
		minute
	)
	_rules.magic.part_tuning[field] = old
	return result


func _source_setup(field: String) -> Dictionary:
	match field:
		"study_gain", "study_seconds":
			return {"source": "study", "part": "theory", "map": SHORE, "tile": MARK_TILE, "minute": HOUR_LOW, "way": "hidden_mark"}
		"teacher_gain", "teacher_seconds":
			return {"source": "teacher", "part": "feel", "map": WOOD, "tile": WOOD_TILE, "minute": HOUR_DAY, "way": "wood_teacher"}
		"book_gain", "book_seconds":
			return {"source": "book", "part": "form", "map": WILD, "tile": WILD_TILE, "minute": HOUR_NIGHT, "way": "wild_old_text"}
		"practice_gain", "practice_seconds":
			return {"source": "practice", "part": "word", "map": SHORE, "tile": MARK_TILE, "minute": HOUR_LOW, "way": "hidden_mark"}
	return {}


func _gain_for(field: String, value: float) -> Dictionary:
	var cfg := _source_setup(field)
	if cfg.is_empty():
		return {}
	return _gain_once(
		field,
		value,
		String(cfg["source"]),
		String(cfg["part"]),
		String(cfg["map"]),
		cfg["tile"],
		int(cfg["minute"]),
		String(cfg["way"])
	)


func _witness_for(value: float) -> Dictionary:
	var old: Variant = _rules.magic.part_tuning["witness_gain"]
	_rules.magic.part_tuning["witness_gain"] = value
	var character := _fresh_character()
	var result: Dictionary = _rules.magic._grant_witness(character, "bend_light")
	_rules.magic.part_tuning["witness_gain"] = old
	return {
		"ok": bool(result.get("changed", false)),
		"feel": _part_value(character, "bend_light", "feel"),
		"part_time": _part_time(character),
	}


func _witness_time_for(value: float) -> float:
	var old: Variant = _rules.magic.part_tuning["witness_seconds"]
	_rules.magic.part_tuning["witness_seconds"] = value
	var character := _fresh_character()
	_rules.magic._grant_witness(character, "bend_light")
	_rules.magic.part_tuning["witness_seconds"] = old
	return _part_time(character)


func _prepare_ash(part_value_override := -1) -> Dictionary:
	_rules.now_time = 1000.0
	_rules.players[PLAYER]["map"] = SHORE
	_rules.players[PLAYER]["x"] = MARK_TILE.x
	_rules.players[PLAYER]["y"] = MARK_TILE.y
	_rules.players[PLAYER]["path"] = []
	var character := _character(_rules, PLAYER)
	var state: Dictionary = _rules.magic.ensure_state(character)
	var known: Array = state.get("known", [])
	if not known.has("bend_light"):
		known.append("bend_light")
	state["known"] = known
	var progress: Dictionary = state.get("progress", {})
	progress["bend_light"] = 100
	state["progress"] = progress
	state["study_time"] = 5000.0
	state["cast_ready_at"] = 0.0
	state["part_ready_at"] = 0.0
	state["active"] = []
	state["day_uses"] = {}
	state["cast_fails"] = {"day": -1, "count": 0}
	var parts: Dictionary = {}
	var spell: Dictionary = _rules.magic.spells_by_id["bend_light"]
	for part_id: String in PART_IDS:
		var value := int(_rules.magic._part_requirement(spell, part_id))
		if part_id == "theory" and part_value_override >= 0:
			value = part_value_override
		parts[part_id] = value
	state["parts"] = {"bend_light": parts}
	var role := String(_rules.players[PLAYER].get("role", ""))
	_rules.party["health"][role] = _rules._full_health(PLAYER)
	_grant_item(PLAYER)
	return state


func _seed_cast(want_pass: bool) -> int:
	var state: Dictionary = _rules.magic.ensure_state(_character(_rules, PLAYER))
	var chance: int = _rules.magic._cast_chance(state)
	for seed_value in 500:
		_rules.set_magic_seed(seed_value)
		if _rules.magic._roll(chance) == want_pass:
			return seed_value
	return -1


func _cast_with_override(field: String, value: float, want_pass: bool, fail_count := 0) -> Dictionary:
	var old: Variant = _rules.magic.part_tuning[field]
	_rules.magic.part_tuning[field] = value
	var state := _prepare_ash()
	if fail_count > 0:
		state["cast_fails"] = {"day": _rules.magic._day_of(_rules.now_time), "count": fail_count}
	var seed_value := _seed_cast(want_pass)
	_rules.set_magic_seed(seed_value)
	var result: Dictionary = _act(_rules, "magic_cast", {"spell": "bend_light"})
	_rules.magic.part_tuning[field] = old
	return result


func _cast_chance_with(field: String, value: float, uses: int) -> int:
	var old: Variant = _rules.magic.part_tuning[field]
	_rules.magic.part_tuning[field] = value
	var state: Dictionary = _rules.magic.ensure_state(_fresh_character())
	state["skill"] = {"uses": uses}
	var chance: int = _rules.magic._cast_chance(state)
	_rules.magic.part_tuning[field] = old
	return chance


func _max_part_outcome(value: float) -> bool:
	var character := _fresh_character()
	var state: Dictionary = _rules.magic.ensure_state(character)
	_rules.magic._write_part_value(state, "bend_lock", "theory", 8)
	var old: Variant = _rules.magic.part_tuning["max_part_value"]
	_rules.magic.part_tuning["max_part_value"] = value
	var result: Dictionary = _rules.magic.gain_part(
		character,
		SHORE,
		MARK_TILE,
		{"spell": "bend_lock", "part": "theory", "source": "study", "way": "hidden_mark"},
		100.0,
		HOUR_LOW
	)
	_rules.magic.part_tuning["max_part_value"] = old
	return bool(result.get("ok", false))


func _cooldown_outcome(value: float) -> bool:
	var old: Variant = _rules.magic.part_tuning["part_cooldown_seconds"]
	_rules.magic.part_tuning["part_cooldown_seconds"] = value
	var character := _fresh_character()
	var payload := {"spell": "bend_lock", "part": "theory", "source": "study", "way": "hidden_mark"}
	_rules.magic.gain_part(character, SHORE, MARK_TILE, payload, 100.0, HOUR_LOW)
	var second: Dictionary = _rules.magic.gain_part(character, SHORE, MARK_TILE, payload, 110.0, HOUR_LOW)
	_rules.magic.part_tuning["part_cooldown_seconds"] = old
	return bool(second.get("ok", false))


func _witness_range_outcome(value: float) -> int:
	var old: Variant = _rules.magic.part_tuning["witness_range_tiles"]
	_rules.magic.part_tuning["witness_range_tiles"] = value
	var party: Dictionary = {"characters": {}}
	var caster: Dictionary = RpgMethod.character(party, "caster")
	var observer: Dictionary = RpgMethod.character(party, "observer")
	_rules.magic.ensure_state(caster)
	_rules.magic.ensure_state(observer)
	var positions: Dictionary = {
		"observer": {"map": SHORE, "x": MARK_TILE.x + 2, "y": MARK_TILE.y},
	}
	_rules.magic.witness_after_cast(party, "caster", SHORE, MARK_TILE, "bend_light", positions)
	_rules.magic.part_tuning["witness_range_tiles"] = old
	return _part_value(observer, "bend_light", "feel")


func _requirement_outcome(spell_id: String, part_id: String) -> Dictionary:
	var spell: Dictionary = _rules.magic.spells_by_id[spell_id]
	var req: Dictionary = spell["part_requirements"]
	var old: Variant = req[part_id]
	var actual := int(old)
	var state: Dictionary = _rules.magic.ensure_state(_fresh_character())
	var values: Dictionary = {}
	for pid: String in PART_IDS:
		values[pid] = 1 if pid == part_id else int(req.get(pid, 0))
	state["parts"] = {spell_id: values}
	req[part_id] = 1
	var low_missing: String = String(_rules.magic._missing_part(state, spell).get("id", ""))
	req[part_id] = actual
	var high_missing: String = String(_rules.magic._missing_part(state, spell).get("id", ""))
	req[part_id] = old
	return {"low": low_missing, "high": high_missing, "actual": actual}


func _probe_value(key: String) -> Dictionary:
	if key.begins_with("spell."):
		var parts := key.split(".")
		var res := _requirement_outcome(String(parts[1]), String(parts[2]))
		return {
			"ok": String(res.get("low", "x")) == "" and String(res.get("high", "")) == String(parts[2]),
			"low_text": "missing=" + String(res.get("low", "")),
			"high_text": "missing=" + String(res.get("high", "")),
			"detail": "actual=%d %s" % [int(res.get("actual", 0)), str(res)],
		}
	match key:
		"study_gain", "teacher_gain", "book_gain", "practice_gain":
			var low := _gain_for(key, 1.0)
			var high := _gain_for(key, 5.0)
			return {
				"ok": int(high.get("gain", 0)) > int(low.get("gain", 0)),
				"low_text": str(low.get("gain", -1)),
				"high_text": str(high.get("gain", -1)),
				"detail": "low=%s high=%s" % [str(low), str(high)],
			}
		"witness_gain":
			var low := _witness_for(1.0)
			var high := _witness_for(5.0)
			return {
				"ok": int(high.get("feel", 0)) > int(low.get("feel", 0)),
				"low_text": str(low.get("feel", -1)),
				"high_text": str(high.get("feel", -1)),
				"detail": "low=%s high=%s" % [str(low), str(high)],
			}
		"study_seconds", "teacher_seconds", "book_seconds", "practice_seconds":
			var low := _gain_for(key, 5.0)
			var high := _gain_for(key, 25.0)
			return {
				"ok": float(high.get("part_time", 0.0)) > float(low.get("part_time", 0.0)),
				"low_text": str(low.get("part_time", -1.0)),
				"high_text": str(high.get("part_time", -1.0)),
				"detail": "low=%s high=%s" % [str(low), str(high)],
			}
		"witness_seconds":
			var low := _witness_time_for(5.0)
			var high := _witness_time_for(25.0)
			return {
				"ok": high > low,
				"low_text": str(low),
				"high_text": str(high),
				"detail": "part_time low=%s high=%s" % [str(low), str(high)],
			}
		"max_part_value":
			var low := _max_part_outcome(5.0)
			var high := _max_part_outcome(10.0)
			return {
				"ok": not low and high,
				"low_text": "accepted" if low else "refused",
				"high_text": "accepted" if high else "refused",
				"detail": "low_accepted=%s high_accepted=%s" % [str(low), str(high)],
			}
		"part_cooldown_seconds":
			var low := _cooldown_outcome(5.0)
			var high := _cooldown_outcome(50.0)
			return {
				"ok": low and not high,
				"low_text": "accepted" if low else "refused",
				"high_text": "accepted" if high else "refused",
				"detail": "low_second=%s high_second=%s" % [str(low), str(high)],
			}
		"failed_cast_gain":
			var low := _cast_with_override(key, 1.0, false)
			var high := _cast_with_override(key, 5.0, false)
			return {
				"ok": int(high.get("knowledge_gain", 0)) > int(low.get("knowledge_gain", 0)),
				"low_text": str(low.get("knowledge_gain", -1)),
				"high_text": str(high.get("knowledge_gain", -1)),
				"detail": "low=%s high=%s" % [str(low), str(high)],
			}
		"failed_cast_health_loss":
			var low := _cast_with_override(key, 1.0, false)
			var high := _cast_with_override(key, 5.0, false)
			return {
				"ok": int(high.get("health_loss", 0)) > int(low.get("health_loss", 0)),
				"low_text": str(low.get("health_loss", -1)),
				"high_text": str(high.get("health_loss", -1)),
				"detail": "low=%s high=%s" % [str(low), str(high)],
			}
		"failed_cast_wait_seconds":
			var low := _cast_with_override(key, 20.0, false)
			var high := _cast_with_override(key, 90.0, false)
			return {
				"ok": float(high.get("wait", 0.0)) > float(low.get("wait", 0.0)),
				"low_text": str(low.get("wait", -1.0)),
				"high_text": str(high.get("wait", -1.0)),
				"detail": "low=%s high=%s" % [str(low), str(high)],
			}
		"failed_cast_daily_limit":
			var low := _cast_with_override(key, 1.0, true, 1)
			var high := _cast_with_override(key, 3.0, true, 1)
			var low_refused := bool(low.get("refused", false))
			var high_refused := bool(high.get("refused", false))
			return {
				"ok": low_refused and not high_refused,
				"low_text": "refused" if low_refused else "accepted",
				"high_text": "refused" if high_refused else "accepted",
				"detail": "low=%s high=%s" % [str(low), str(high)],
			}
		"cast_success_chance":
			var low := _cast_chance_with(key, 10.0, 0)
			var high := _cast_chance_with(key, 90.0, 0)
			return {
				"ok": high > low,
				"low_text": str(low),
				"high_text": str(high),
				"detail": "chance low=%d high=%d" % [low, high],
			}
		"cast_skill_bonus_per_level":
			var low := _cast_chance_with(key, 1.0, 4)
			var high := _cast_chance_with(key, 10.0, 4)
			return {
				"ok": high > low,
				"low_text": str(low),
				"high_text": str(high),
				"detail": "chance low=%d high=%d" % [low, high],
			}
		"cast_chance_min":
			var low := _cast_chance_with(key, 50.0, 0)
			var high := _cast_chance_with(key, 90.0, 0)
			return {
				"ok": high > low,
				"low_text": str(low),
				"high_text": str(high),
				"detail": "chance low=%d high=%d" % [low, high],
			}
		"cast_chance_max":
			var low := _cast_chance_with(key, 60.0, 4)
			var high := _cast_chance_with(key, 95.0, 4)
			return {
				"ok": high > low,
				"low_text": str(low),
				"high_text": str(high),
				"detail": "chance low=%d high=%d" % [low, high],
			}
		"witness_range_tiles":
			var low := _witness_range_outcome(0.0)
			var high := _witness_range_outcome(5.0)
			return {
				"ok": high > low,
				"low_text": str(low),
				"high_text": str(high),
				"detail": "observer feel low=%d high=%d" % [low, high],
			}
	return {"ok": false, "detail": "no value driver for " + key}


func _self_break() -> void:
	var good := _requirement_outcome("bend_lock", "theory")
	var good_ok: bool = String(good.get("low", "x")) == "" and String(good.get("high", "")) == "theory"
	var row: Dictionary = _rules.magic.spells_by_id["bend_lock"]
	var old_id := String(row.get("id", ""))
	row["id"] = "broken_id"
	var broken := _requirement_outcome("bend_lock", "theory")
	var broken_ok: bool = String(broken.get("low", "x")) == "" and String(broken.get("high", "")) == "theory"
	row["id"] = old_id
	var restored := _requirement_outcome("bend_lock", "theory")
	var restored_ok: bool = String(restored.get("low", "x")) == "" and String(restored.get("high", "")) == "theory"
	_case("self-break disconnected value probe fails", good_ok and not broken_ok, "good=%s broken=%s" % [str(good), str(broken)])
	_case("self-break restored value probe passes", good_ok and restored_ok, "restored=%s" % str(restored))
