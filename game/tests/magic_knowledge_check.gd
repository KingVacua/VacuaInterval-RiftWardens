# gdlint: disable=max-file-lines, max-returns, max-line-length
extends SceneTree
## Headless check for magic knowledge in four parts on the real server.
##
## Covers all four parts at their own level before a cast, a missing part that
## refuses in plain words and names the missing part and where to earn it, the
## small gain for each way (study, teacher, book, practice, witness and failed
## cast), the cost and daily limit of a failed cast, the rare feel rule (no
## practice, study or book; only a teacher or a real cast), the server-owned
## view fields, and a self-break that fails on purpose then passes when
## restored.
##
##   godot --headless --path game --script res://tests/magic_knowledge_check.gd
##
## Prints one MAGIC KNOWLEDGE CASE line per case and finishes with
## "MAGIC KNOWLEDGE OK (<cases> cases, <refusals> refusals, 4 parts, self-break failed then restored)".

const WorldRules := preload("res://server/world_rules.gd")
const RpgMethod := preload("res://rpg/method.gd")
const CHAPTER := "res://chapters/chapter_01.json"
const PLAYER := "Ash"
const OBSERVER := "Birch"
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
var refusal_count := 0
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
	_test_config_and_view()
	_test_four_parts_and_missing_refusals()
	_test_part_earning_and_slow_gain()
	_test_witness_and_rare_feel()
	_test_failed_cast_cost_and_limit()
	_test_self_break()
	_finish()


func _finish() -> void:
	if failures.is_empty():
		print(
			"MAGIC KNOWLEDGE OK (%d cases, %d refusals, 4 parts, self-break failed then restored)"
			% [case_count, refusal_count]
		)
		quit(0)
		return
	for failure: String in failures:
		printerr("MAGIC KNOWLEDGE FAIL: " + failure)
	quit(1)


func _case(name: String, ok: bool, detail := "") -> bool:
	case_count += 1
	if ok:
		print("MAGIC KNOWLEDGE CASE " + name + ": PASS")
		return true
	print("MAGIC KNOWLEDGE CASE " + name + ": FAIL")
	failures.append(name + ": " + detail)
	printerr("MAGIC KNOWLEDGE FAIL: " + name + ": " + detail)
	return false


func _new_world():
	var rules = WorldRules.new()
	if not rules.start(CHAPTER):
		failures.append("world did not start: " + str(rules.errors))
		return null
	rules.now_time = 1000.0
	rules.env.set_time(1, HOUR_LOW)
	rules.join(PLAYER, 1)
	rules.join(OBSERVER, 2)
	_place(rules, PLAYER, SHORE, MARK_TILE)
	_place(rules, OBSERVER, SHORE, MARK_TILE)
	_unlock_ways(rules, PLAYER)
	_unlock_ways(rules, OBSERVER)
	return rules


func _character(rules, who: String) -> Dictionary:
	var role := String(rules.players[who].get("role", ""))
	return RpgMethod.character(rules.party, role)


func _place(rules, who: String, map_id: String, tile: Vector2i) -> void:
	rules.players[who]["map"] = map_id
	rules.players[who]["x"] = tile.x
	rules.players[who]["y"] = tile.y
	rules.players[who]["path"] = []


func _unlock_ways(rules, who: String) -> void:
	var state: Dictionary = rules.magic.ensure_state(_character(rules, who))
	var ways: Dictionary = {}
	for raw_id: Variant in rules.magic.way_order:
		ways[String(raw_id)] = {"unlocked": true}
	state["ways"] = ways


func _act(rules, action: String, payload: Dictionary) -> Dictionary:
	var seq := int(rules.players[PLAYER].get("seq", 0)) + 1
	return rules.handle(PLAYER, action, payload, seq)


func _grant(rules, who: String, item_id: String, count: int) -> void:
	var out: Array = []
	for _i in count:
		out.append(item_id)
	rules.trade.add_items(who, out)


func _held(rules, who: String, item_id: String) -> int:
	return int(rules.trade.count_item(who, item_id))


func _wait(rules, seconds: float) -> void:
	rules.now_time += seconds


func _part_value(rules, who: String, spell_id: String, part_id: String) -> int:
	var state: Dictionary = rules.magic.ensure_state(_character(rules, who))
	return int(rules.magic._part_values(state, spell_id).get(part_id, 0))


func _part_time(rules, who: String) -> float:
	var state: Dictionary = rules.magic.ensure_state(_character(rules, who))
	return float(state.get("part_time", 0.0))


func _full_parts(rules, spell_id: String) -> Dictionary:
	var out: Dictionary = {}
	var spell: Dictionary = rules.magic.spells_by_id[spell_id]
	for part_id: String in PART_IDS:
		out[part_id] = int(rules.magic._part_requirement(spell, part_id))
	return out


func _prepare_spell(rules, who: String, spell_id: String, part_values: Dictionary, mark_known := true) -> Dictionary:
	var state: Dictionary = rules.magic.ensure_state(_character(rules, who))
	var known: Array = state.get("known", [])
	if mark_known and not known.has(spell_id):
		known.append(spell_id)
	elif not mark_known and known.has(spell_id):
		known.erase(spell_id)
	state["known"] = known
	var progress: Dictionary = state.get("progress", {})
	progress[spell_id] = int((rules.magic.spells_by_id[spell_id] as Dictionary).get("learn_at", 100))
	state["progress"] = progress
	state["study_time"] = maxf(float(state.get("study_time", 0.0)), 5000.0)
	state["cast_ready_at"] = 0.0
	state["part_ready_at"] = 0.0
	state["cast_fails"] = {"day": -1, "count": 0}
	var parts: Dictionary = state.get("parts", {})
	parts[spell_id] = part_values.duplicate(true)
	state["parts"] = parts
	return state


func _seed_cast(rules, who: String, spell_id: String, want_pass: bool) -> int:
	var state: Dictionary = rules.magic.ensure_state(_character(rules, who))
	var chance: int = rules.magic._cast_chance(state)
	for seed_value in 500:
		rules.set_magic_seed(seed_value)
		if rules.magic._roll(chance) == want_pass:
			return seed_value
	return -1


func _spell_row(rules, spell_id: String) -> Dictionary:
	for raw: Variant in rules.view(PLAYER).get("magic", {}).get("spells", []):
		if typeof(raw) == TYPE_DICTIONARY and String((raw as Dictionary).get("id", "")) == spell_id:
			return raw
	return {}


func _test_config_and_view() -> void:
	var magic = _rules.magic
	var ids_ok: bool = magic.part_order.size() == 4
	for part_id: String in PART_IDS:
		if not magic.parts_by_id.has(part_id):
			ids_ok = false
	_case("magic data lists all four parts", ids_ok, str(magic.part_order))
	var requirements_ok := true
	for raw_id: Variant in magic.spell_order:
		var spell: Dictionary = magic.spells_by_id[String(raw_id)]
		for part_id: String in PART_IDS:
			if magic._part_requirement(spell, part_id) < 1:
				requirements_ok = false
	_case("every spell has its own value for all four parts", requirements_ok, str(magic.spells_by_id.keys()))
	var row := _spell_row(_rules, "bend_lock")
	var parts: Array = row.get("parts", [])
	var view_ok: bool = (
		parts.size() == 4
		and row.has("parts_met")
		and row.has("missing_part")
		and row.has("missing_part_line")
		and not bool(row.get("parts_met", true))
		and String(row.get("missing_part", "")) == "theory"
	)
	for raw_part: Variant in parts:
		if typeof(raw_part) == TYPE_DICTIONARY:
			var part: Dictionary = raw_part
			for key: String in ["id", "name", "value", "required", "met", "ways", "practice_allowed", "way_line"]:
				if not part.has(key):
					view_ok = false
	_case("magic view shows the four parts and missing part", view_ok, str(row))
	var gain_keys := ["study_gain", "teacher_gain", "book_gain", "practice_gain", "witness_gain", "failed_cast_gain"]
	var max_gain := 0
	for key: String in gain_keys:
		max_gain = maxi(max_gain, int(magic.part_tuning.get(key, 0)))
	var required_total := 0
	var spell: Dictionary = magic.spells_by_id["bend_lock"]
	for part_id: String in PART_IDS:
		required_total += int(magic._part_requirement(spell, part_id))
	var slow_ok: bool = max_gain <= 4 and required_total / maxi(1, max_gain) >= 40
	_case("magic knowledge gain is slow per action", slow_ok, "max_gain=%d required_total=%d" % [max_gain, required_total])


func _test_four_parts_and_missing_refusals() -> void:
	_place(_rules, PLAYER, SHORE, MARK_TILE)
	_rules.env.set_time(1, HOUR_DAY)
	_prepare_spell(_rules, PLAYER, "bend_light", _full_parts(_rules, "bend_light"))
	_grant(_rules, PLAYER, "item-wits", 1)
	var pass_seed := _seed_cast(_rules, PLAYER, "bend_light", true)
	_rules.set_magic_seed(pass_seed)
	var cast: Dictionary = _act(_rules, "magic_cast", {"spell": "bend_light"})
	var learned_cast: bool = (
		pass_seed >= 0
		and bool(cast.get("changed", false))
		and not bool(cast.get("refused", true))
		and not bool(cast.get("cast_failed", false))
		and String(cast.get("ignored", "")) == ""
		and String(cast.get("effect", "")) == "light"
	)
	_case("all four parts at their level can cast", learned_cast, str(cast))
	_wait(_rules, 50.0)
	_rules.advance_world(0.0)
	var missing_ok := true
	for missing_id: String in PART_IDS:
		_prepare_spell(_rules, PLAYER, "bend_light", _full_parts(_rules, "bend_light"))
		var state: Dictionary = _rules.magic.ensure_state(_character(_rules, PLAYER))
		_rules.magic._write_part_value(state, "bend_light", missing_id, 0)
		_grant(_rules, PLAYER, "item-wits", 1)
		var before_items := _held(_rules, PLAYER, "item-wits")
		var refused: Dictionary = _act(_rules, "magic_cast", {"spell": "bend_light"})
		var line := String(refused.get("ignored", ""))
		var part_name: String = _rules.magic._part_name(missing_id)
		var names_part: bool = line.find(part_name) >= 0
		var names_place: bool = line.find("teacher") >= 0 or line.find("cast") >= 0 or line.find("Study") >= 0
		var ok: bool = (
			bool(refused.get("refused", false))
			and not bool(refused.get("changed", true))
			and not bool(refused.get("ok", true))
			and names_part
			and names_place
			and line.find("PLACEHOLDER:") < 0
			and _held(_rules, PLAYER, "item-wits") == before_items
		)
		if not ok:
			missing_ok = false
		if bool(refused.get("refused", false)):
			refusal_count += 1
		_case("missing " + missing_id + " part refuses and names it and where to earn it", ok, str(refused))
	_case("three parts cast nothing", missing_ok, "one missing part case failed")
	# Learning also needs all four parts at their own level.
	_prepare_spell(_rules, PLAYER, "bend_lock", _full_parts(_rules, "bend_lock"), false)
	var state2: Dictionary = _rules.magic.ensure_state(_character(_rules, PLAYER))
	_rules.magic._write_part_value(state2, "bend_lock", "feel", 0)
	var proofs: Dictionary = state2.get("proofs", {})
	proofs["bend_lock"] = true
	state2["proofs"] = proofs
	_grant(_rules, PLAYER, "item-wits", 1)
	var items_before := _held(_rules, PLAYER, "item-wits")
	var early_learn: Dictionary = _act(_rules, "magic_learn", {"spell": "bend_lock", "way": "hidden_mark"})
	var learn_line := String(early_learn.get("ignored", ""))
	var learn_ok: bool = (
		bool(early_learn.get("refused", false))
		and not bool(early_learn.get("changed", true))
		and learn_line.find("Feel") >= 0
		and learn_line.find("teacher") >= 0
		and _held(_rules, PLAYER, "item-wits") == items_before
	)
	if bool(early_learn.get("refused", false)):
		refusal_count += 1
	_case("learn with a missing part refuses and names the part", learn_ok, str(early_learn))


func _test_part_earning_and_slow_gain() -> void:
	_place(_rules, PLAYER, SHORE, MARK_TILE)
	_rules.env.set_time(1, HOUR_LOW)
	var theory_before := _part_value(_rules, PLAYER, "bend_lock", "theory")
	var time_before := _part_time(_rules, PLAYER)
	_wait(_rules, 25.0)
	var study: Dictionary = _act(_rules, "magic_part", {"spell": "bend_lock", "part": "theory", "way": "hidden_mark", "source": "study"})
	var study_gain := int(_rules.magic.part_tuning.get("study_gain", 0))
	var study_seconds := float(_rules.magic.part_tuning.get("study_seconds", 0.0))
	var study_ok: bool = (
		bool(study.get("changed", false))
		and int(study.get("gain", -1)) == study_gain
		and _part_value(_rules, PLAYER, "bend_lock", "theory") == theory_before + study_gain
		and is_equal_approx(_part_time(_rules, PLAYER) - time_before, study_seconds)
	)
	_case("study earns a small theory gain and costs study time", study_ok, str(study))
	_place(_rules, PLAYER, WOOD, WOOD_TILE)
	_rules.env.set_time(1, HOUR_DAY)
	_wait(_rules, 25.0)
	var feel_before := _part_value(_rules, PLAYER, "bend_lock", "feel")
	var teacher: Dictionary = _act(_rules, "magic_part", {"spell": "bend_lock", "part": "feel", "way": "wood_teacher", "source": "teacher"})
	var teacher_gain := int(_rules.magic.part_tuning.get("teacher_gain", 0))
	var teacher_ok: bool = (
		bool(teacher.get("changed", false))
		and int(teacher.get("gain", -1)) == teacher_gain
		and _part_value(_rules, PLAYER, "bend_lock", "feel") == feel_before + teacher_gain
	)
	_case("a teacher earns a small feel gain", teacher_ok, str(teacher))
	_place(_rules, PLAYER, WILD, WILD_TILE)
	_rules.env.set_time(1, HOUR_NIGHT)
	_wait(_rules, 25.0)
	var form_before := _part_value(_rules, PLAYER, "bend_lock", "form")
	var book: Dictionary = _act(_rules, "magic_part", {"spell": "bend_lock", "part": "form", "way": "wild_old_text", "source": "book"})
	var book_gain := int(_rules.magic.part_tuning.get("book_gain", 0))
	var book_ok: bool = (
		bool(book.get("changed", false))
		and int(book.get("gain", -1)) == book_gain
		and _part_value(_rules, PLAYER, "bend_lock", "form") == form_before + book_gain
	)
	_case("a book earns a small form gain", book_ok, str(book))
	_place(_rules, PLAYER, SHORE, MARK_TILE)
	_rules.env.set_time(1, HOUR_LOW)
	_wait(_rules, 25.0)
	var word_before := _part_value(_rules, PLAYER, "bend_lock", "word")
	var practice: Dictionary = _act(_rules, "magic_part", {"spell": "bend_lock", "part": "word", "way": "hidden_mark", "source": "practice"})
	var practice_gain := int(_rules.magic.part_tuning.get("practice_gain", 0))
	var practice_ok: bool = (
		bool(practice.get("changed", false))
		and int(practice.get("gain", -1)) == practice_gain
		and _part_value(_rules, PLAYER, "bend_lock", "word") == word_before + practice_gain
	)
	_case("practising a part without casting earns a small word gain", practice_ok, str(practice))


func _test_witness_and_rare_feel() -> void:
	_place(_rules, PLAYER, SHORE, MARK_TILE)
	_place(_rules, OBSERVER, SHORE, MARK_TILE)
	_rules.env.set_time(1, HOUR_DAY)
	_prepare_spell(_rules, PLAYER, "bend_light", _full_parts(_rules, "bend_light"))
	var observer_state: Dictionary = _rules.magic.ensure_state(_character(_rules, OBSERVER))
	observer_state["parts"] = {"bend_light": {"theory": 0, "form": 0, "word": 0, "feel": 0}}
	observer_state["part_time"] = 0.0
	var observe_time_before := _part_time(_rules, OBSERVER)
	_grant(_rules, PLAYER, "item-wits", 1)
	var pass_seed := _seed_cast(_rules, PLAYER, "bend_light", true)
	_rules.set_magic_seed(pass_seed)
	var cast: Dictionary = _act(_rules, "magic_cast", {"spell": "bend_light"})
	var witness_gain := int(_rules.magic.part_tuning.get("witness_gain", 0))
	var witness_seconds := float(_rules.magic.part_tuning.get("witness_seconds", 0.0))
	var witness_ok: bool = (
		bool(cast.get("ok", false))
		and _part_value(_rules, OBSERVER, "bend_light", "feel") == witness_gain
		and _part_value(_rules, OBSERVER, "bend_light", "theory") == witness_gain
		and is_equal_approx(_part_time(_rules, OBSERVER) - observe_time_before, witness_seconds)
	)
	_case("seeing a real cast correctly earns a small gain including feel", witness_ok, str(cast) + " observer=" + str(observer_state))
	# The feel part cannot be practised, studied or read alone.
	var rare_ok := true
	_rules.env.set_time(1, HOUR_LOW)
	_place(_rules, PLAYER, SHORE, MARK_TILE)
	var state: Dictionary = _rules.magic.ensure_state(_character(_rules, PLAYER))
	_rules.magic._write_part_value(state, "bend_lock", "feel", 0)
	state["part_ready_at"] = 0.0
	var feel_practice: Dictionary = _act(_rules, "magic_part", {"spell": "bend_lock", "part": "feel", "way": "hidden_mark", "source": "practice"})
	var rare_practice_ok: bool = (
		bool(feel_practice.get("refused", false))
		and not bool(feel_practice.get("changed", true))
		and _part_value(_rules, PLAYER, "bend_lock", "feel") == 0
		and String(feel_practice.get("line", "")).find("cannot be practised alone") >= 0
	)
	if bool(feel_practice.get("refused", false)):
		refusal_count += 1
	_case("feel cannot be practised alone", rare_practice_ok, str(feel_practice))
	if not rare_practice_ok:
		rare_ok = false
	state["part_ready_at"] = 0.0
	var feel_study: Dictionary = _act(_rules, "magic_part", {"spell": "bend_lock", "part": "feel", "way": "hidden_mark", "source": "study"})
	var rare_study_ok: bool = (
		bool(feel_study.get("refused", false))
		and not bool(feel_study.get("changed", true))
		and _part_value(_rules, PLAYER, "bend_lock", "feel") == 0
		and String(feel_study.get("line", "")).find("teacher") >= 0
	)
	if bool(feel_study.get("refused", false)):
		refusal_count += 1
	_case("feel cannot be earned by study alone", rare_study_ok, str(feel_study))
	if not rare_study_ok:
		rare_ok = false
	_rules.env.set_time(1, HOUR_NIGHT)
	_place(_rules, PLAYER, WILD, WILD_TILE)
	state["part_ready_at"] = 0.0
	var feel_book: Dictionary = _act(_rules, "magic_part", {"spell": "bend_lock", "part": "feel", "way": "wild_old_text", "source": "book"})
	var rare_book_ok: bool = (
		bool(feel_book.get("refused", false))
		and not bool(feel_book.get("changed", true))
		and _part_value(_rules, PLAYER, "bend_lock", "feel") == 0
	)
	if bool(feel_book.get("refused", false)):
		refusal_count += 1
	_case("feel cannot be earned from a book", rare_book_ok, str(feel_book))
	if not rare_book_ok:
		rare_ok = false
	_case("feel comes only from a teacher or a real cast", rare_ok, "one rare feel refusal failed")


func _test_failed_cast_cost_and_limit() -> void:
	_place(_rules, PLAYER, SHORE, MARK_TILE)
	_rules.env.set_time(1, HOUR_DAY)
	_rules.now_time = 5000.0
	_prepare_spell(_rules, PLAYER, "bend_light", _full_parts(_rules, "bend_light"))
	_grant(_rules, PLAYER, "item-wits", 1)
	var role := String(_rules.players[PLAYER].get("role", ""))
	var full: int = _rules._full_health(PLAYER)
	_rules.party["health"][role] = full
	var state: Dictionary = _rules.magic.ensure_state(_character(_rules, PLAYER))
	var theory_before := int(_rules.magic._part_values(state, "bend_light").get("theory", 0))
	var feel_before := int(_rules.magic._part_values(state, "bend_light").get("feel", 0))
	var items_before := _held(_rules, PLAYER, "item-wits")
	var fail_seed := _seed_cast(_rules, PLAYER, "bend_light", false)
	_rules.set_magic_seed(fail_seed)
	var failed: Dictionary = _act(_rules, "magic_cast", {"spell": "bend_light"})
	var health_loss_limit := int(_rules.magic.part_tuning.get("failed_cast_health_loss", 0))
	var wait_seconds := float(_rules.magic.part_tuning.get("failed_cast_wait_seconds", 0.0))
	var failed_gain := int(_rules.magic.part_tuning.get("failed_cast_gain", 0))
	var failed_ok: bool = (
		fail_seed >= 0
		and bool(failed.get("cast_failed", false))
		and not bool(failed.get("ok", true))
		and bool(failed.get("changed", false))
		and int(failed.get("health_loss", 0)) == health_loss_limit
		and _rules._health_of(PLAYER) == full - health_loss_limit
		and _held(_rules, PLAYER, "item-wits") == items_before - 1
		and is_equal_approx(float(failed.get("wait", 0.0)), wait_seconds)
		and int(failed.get("knowledge_gain", 0)) == failed_gain
		and _part_value(_rules, PLAYER, "bend_light", "theory") == theory_before + failed_gain
		and _part_value(_rules, PLAYER, "bend_light", "feel") == feel_before
		and String(failed.get("line", "")).find("PLACEHOLDER:") < 0
	)
	_case("failed cast gives a little knowledge and costs health, price and a wait", failed_ok, str(failed))
	var limit := int(_rules.magic.part_tuning.get("failed_cast_daily_limit", 1))
	var made := 1
	var guard := 0
	while made < limit and guard < 20:
		guard += 1
		_wait(_rules, wait_seconds + 1.0)
		_rules.party["health"][role] = full
		_grant(_rules, PLAYER, "item-wits", 1)
		var seed_next := _seed_cast(_rules, PLAYER, "bend_light", false)
		_rules.set_magic_seed(seed_next)
		var one: Dictionary = _act(_rules, "magic_cast", {"spell": "bend_light"})
		if bool(one.get("cast_failed", false)):
			made += 1
		else:
			break
	_wait(_rules, wait_seconds + 1.0)
	_grant(_rules, PLAYER, "item-wits", 1)
	var items_at_limit := _held(_rules, PLAYER, "item-wits")
	var limited: Dictionary = _act(_rules, "magic_cast", {"spell": "bend_light"})
	var limit_line: String = _rules.magic._line("cast_failed_limit")
	var limit_ok: bool = (
		made == limit
		and bool(limited.get("refused", false))
		and not bool(limited.get("changed", true))
		and String(limited.get("line", "")) == limit_line
		and _held(_rules, PLAYER, "item-wits") == items_at_limit
	)
	if bool(limited.get("refused", false)):
		refusal_count += 1
	_case("failed casts hit a daily limit that limits failing on purpose", limit_ok, "made=%d %s" % [made, str(limited)])


func _test_self_break() -> void:
	var magic = _rules.magic
	_place(_rules, PLAYER, SHORE, MARK_TILE)
	_rules.env.set_time(1, HOUR_LOW)
	var state: Dictionary = magic.ensure_state(_character(_rules, PLAYER))
	state["part_ready_at"] = 0.0
	magic._write_part_value(state, "bend_lock", "feel", 0)
	var good: Dictionary = magic.gain_part(
		_character(_rules, PLAYER),
		SHORE,
		MARK_TILE,
		{"spell": "bend_lock", "part": "feel", "way": "hidden_mark", "source": "practice"},
		_rules.now_time,
		HOUR_LOW
	)
	var good_refused := bool(good.get("refused", false))
	var backup: Dictionary = (magic.parts_by_id["feel"] as Dictionary).duplicate(true)
	(magic.parts_by_id["feel"] as Dictionary)["practice_allowed"] = true
	(magic.parts_by_id["feel"] as Dictionary)["ways"] = ["practice", "teacher", "witness"]
	state["part_ready_at"] = 0.0
	magic._write_part_value(state, "bend_lock", "feel", 0)
	var broken: Dictionary = magic.gain_part(
		_character(_rules, PLAYER),
		SHORE,
		MARK_TILE,
		{"spell": "bend_lock", "part": "feel", "way": "hidden_mark", "source": "practice"},
		_rules.now_time,
		HOUR_LOW
	)
	magic.parts_by_id["feel"] = backup
	state["part_ready_at"] = 0.0
	magic._write_part_value(state, "bend_lock", "feel", 0)
	var restored: Dictionary = magic.gain_part(
		_character(_rules, PLAYER),
		SHORE,
		MARK_TILE,
		{"spell": "bend_lock", "part": "feel", "way": "hidden_mark", "source": "practice"},
		_rules.now_time,
		HOUR_LOW
	)
	var restored_refused := bool(restored.get("refused", false))
	_case("self-break broken feel practice rule fails", good_refused and not bool(broken.get("refused", false)), "good=%s broken=%s" % [str(good), str(broken)])
	_case("self-break restored feel practice rule passes", good_refused and restored_refused, "good=%s restored=%s" % [str(good), str(restored)])
