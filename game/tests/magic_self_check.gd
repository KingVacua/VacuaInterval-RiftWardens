# gdlint: disable=max-file-lines, max-returns, max-line-length
extends SceneTree
## Headless check for the read-only magic self route and its panel block.
##
## Covers: the route returns only the caller's own four part knowledge values
## for every spell, the daily failed cast count and the wait time left; a
## request for another character is refused and returns none of their values;
## a refused cast does not raise the shown values; each shown next threshold
## matches the part_requirements in game/world/magic.json; and the client panel
## hides the self block when the server sends no self object.
##
##   godot --headless --path game --script res://tests/magic_self_check.gd
##
## Prints one MAGIC SELF CASE line per case and finishes with
## "MAGIC SELF OK (<cases> cases, <refusals> refusals)".

const WorldRules := preload("res://server/world_rules.gd")
const RpgMethod := preload("res://rpg/method.gd")
const MagicPanelScene := preload("res://rpg/magic_panel.tscn")
const CHAPTER := "res://chapters/chapter_01.json"
const PLAYER := "Ash"
const OBSERVER := "Birch"
const SHORE := "shore"
const MARK_TILE := Vector2i(24, 2)
const HOUR_LOW := 20 * 60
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
	_test_route_own_values()
	_test_other_character_refused()
	_test_refused_cast_keeps_values()
	_test_thresholds_match_data()
	await _test_panel_show_and_hide()
	_finish()


func _finish() -> void:
	if failures.is_empty():
		print("MAGIC SELF OK (%d cases, %d refusals)" % [case_count, refusal_count])
		quit(0)
		return
	for failure: String in failures:
		printerr("MAGIC SELF FAIL: " + failure)
	quit(1)


func _case(name: String, ok: bool, detail := "") -> bool:
	case_count += 1
	if ok:
		print("MAGIC SELF CASE " + name + ": PASS")
		return true
	print("MAGIC SELF CASE " + name + ": FAIL")
	failures.append(name + ": " + detail)
	printerr("MAGIC SELF FAIL: " + name + ": " + detail)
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


func _act(rules, who: String, action: String, payload: Dictionary) -> Dictionary:
	var seq := int(rules.players[who].get("seq", 0)) + 1
	return rules.handle(who, action, payload, seq)


func _grant(rules, who: String, item_id: String, count: int) -> void:
	var out: Array = []
	for _i in count:
		out.append(item_id)
	rules.trade.add_items(who, out)


func _full_parts(rules, spell_id: String) -> Dictionary:
	var out: Dictionary = {}
	var spell: Dictionary = rules.magic.spells_by_id[spell_id]
	for part_id: String in PART_IDS:
		out[part_id] = int(rules.magic._part_requirement(spell, part_id))
	return out


func _prepare_spell(rules, who: String, spell_id: String, part_values: Dictionary) -> void:
	var state: Dictionary = rules.magic.ensure_state(_character(rules, who))
	var known: Array = state.get("known", [])
	if not known.has(spell_id):
		known.append(spell_id)
	state["known"] = known
	state["cast_ready_at"] = 0.0
	state["part_ready_at"] = 0.0
	state["cast_fails"] = {"day": -1, "count": 0}
	var parts: Dictionary = state.get("parts", {})
	parts[spell_id] = part_values.duplicate(true)
	state["parts"] = parts


func _write_parts(rules, who: String, spell_id: String, values: Dictionary) -> void:
	var state: Dictionary = rules.magic.ensure_state(_character(rules, who))
	var parts: Dictionary = state.get("parts", {})
	parts[spell_id] = values.duplicate(true)
	state["parts"] = parts


func _self_view(rules, who: String, result: Dictionary = {}) -> Dictionary:
	var view: Dictionary = result.get("view", {}).get("magic", {}) if not result.is_empty() else rules.view(who).get("magic", {})
	var raw: Variant = (view as Dictionary).get("self", {})
	return raw if typeof(raw) == TYPE_DICTIONARY else {}


func _self_spell(view: Dictionary, spell_id: String) -> Dictionary:
	for raw: Variant in view.get("spells", []):
		if typeof(raw) == TYPE_DICTIONARY and String((raw as Dictionary).get("id", "")) == spell_id:
			return raw
	return {}


func _self_part(view: Dictionary, spell_id: String, part_id: String) -> Dictionary:
	for raw: Variant in _self_spell(view, spell_id).get("parts", []):
		if typeof(raw) == TYPE_DICTIONARY and String((raw as Dictionary).get("id", "")) == part_id:
			return raw
	return {}


func _test_route_own_values() -> void:
	_write_parts(_rules, PLAYER, "bend_lock", {"theory": 11, "form": 22, "word": 33, "feel": 44})
	var state: Dictionary = _rules.magic.ensure_state(_character(_rules, PLAYER))
	state["cast_ready_at"] = _rules.now_time + 12.5
	state["cast_fails"] = {"day": _rules.magic._day_of(_rules.now_time), "count": 2}
	var result: Dictionary = _act(_rules, PLAYER, "magic_self", {})
	var view := _self_view(_rules, PLAYER, result)
	var parts_ok: bool = view.get("spells", []).size() == _rules.magic.spell_order.size()
	for raw_spell: Variant in view.get("spells", []):
		var spell_row: Dictionary = raw_spell
		if (spell_row.get("parts", []) as Array).size() != 4:
			parts_ok = false
		for raw_part: Variant in spell_row.get("parts", []):
			var part: Dictionary = raw_part
			for key: String in ["id", "name", "value", "next_threshold"]:
				if not part.has(key):
					parts_ok = false
	var row_ok: bool = (
		parts_ok
		and int(_self_part(view, "bend_lock", "theory").get("value", -1)) == 11
		and int(_self_part(view, "bend_lock", "form").get("value", -1)) == 22
		and int(_self_part(view, "bend_lock", "word").get("value", -1)) == 33
		and int(_self_part(view, "bend_lock", "feel").get("value", -1)) == 44
		and not bool(result.get("changed", true))
		and String(result.get("ignored", "")) == ""
	)
	_case("magic_self route returns the caller own four part values for every spell", row_ok, str(result))
	var counts_ok: bool = (
		int(view.get("daily_casts_used", -1)) == 2
		and int(view.get("daily_cast_limit", -1)) == int(_rules.magic.part_tuning.get("failed_cast_daily_limit", 0))
		and is_equal_approx(float(view.get("wait_seconds_left", -1.0)), 12.5)
		and not view.has("now")
		and not view.has("cast_ready_at")
	)
	_case("magic_self route returns daily cast count and wait time left only from the server", counts_ok, str(view))


func _test_other_character_refused() -> void:
	_write_parts(_rules, OBSERVER, "bend_lock", {"theory": 87, "form": 86, "word": 85, "feel": 84})
	var own_before := _self_view(_rules, PLAYER)
	var other_before := JSON.stringify(_self_view(_rules, OBSERVER))
	var refusal_line: String = _rules.magic._line("self_only")
	var asks := [
		{"character": OBSERVER},
		{"name": OBSERVER},
		{"role": String(_rules.players[OBSERVER].get("role", ""))},
		{"target": OBSERVER},
	]
	var all_ok := true
	for payload: Variant in asks:
		var result: Dictionary = _act(_rules, PLAYER, "magic_self", payload)
		var view := _self_view(_rules, PLAYER, result)
		var text := JSON.stringify(view)
		var ok: bool = (
			String(result.get("ignored", "")) == refusal_line
			and not bool(result.get("changed", true))
			and int(_self_part(view, "bend_lock", "theory").get("value", -1)) == 11
			and text.find("87") < 0
		)
		if bool(result.get("changed", false)) or String(result.get("ignored", "")) == "":
			ok = false
		if ok:
			refusal_count += 1
		else:
			all_ok = false
		_case("asking for another character through " + str(payload.keys()[0]) + " is refused", ok, str(result))
	_case("another character values never appear in the caller self view", all_ok and JSON.stringify(_self_view(_rules, PLAYER)) == JSON.stringify(own_before) and JSON.stringify(_self_view(_rules, OBSERVER)) == other_before, "own or other state changed")


func _test_refused_cast_keeps_values() -> void:
	var missing := _full_parts(_rules, "bend_light")
	missing["feel"] = 0
	_prepare_spell(_rules, PLAYER, "bend_light", missing)
	_rules.env.set_time(1, 20 * 60)
	_grant(_rules, PLAYER, "item-wits", 1)
	var before_view := _self_view(_rules, PLAYER)
	var before_json := JSON.stringify(before_view)
	var refused: Dictionary = _act(_rules, PLAYER, "magic_cast", {"spell": "bend_light"})
	var after_view := _self_view(_rules, PLAYER)
	var ok: bool = (
		bool(refused.get("refused", false))
		and not bool(refused.get("changed", true))
		and not bool(refused.get("ok", true))
		and String(refused.get("ignored", "")) != ""
		and JSON.stringify(after_view) == before_json
	)
	if bool(refused.get("refused", false)):
		refusal_count += 1
	_case("a refused cast does not raise the shown values or counts", ok, str(refused) + " before=" + before_json + " after=" + JSON.stringify(after_view))


func _test_thresholds_match_data() -> void:
	var file := FileAccess.open("res://world/magic.json", FileAccess.READ)
	var raw: Variant = JSON.parse_string(file.get_as_text()) if file != null else null
	if file != null:
		file.close()
	var data: Dictionary = raw if typeof(raw) == TYPE_DICTIONARY else {}
	var view := _self_view(_rules, PLAYER)
	var ok: bool = not data.is_empty() and view.get("spells", []).size() == (data.get("spells", []) as Array).size()
	for raw_spell: Variant in data.get("spells", []):
		if typeof(raw_spell) != TYPE_DICTIONARY:
			continue
		var spell: Dictionary = raw_spell
		var spell_id := String(spell.get("id", ""))
		var req: Dictionary = spell.get("part_requirements", {})
		var shown := _self_spell(view, spell_id)
		if shown.is_empty():
			ok = false
			continue
		for part_id: String in PART_IDS:
			var part := _self_part(view, spell_id, part_id)
			if part.is_empty() or int(part.get("next_threshold", -1)) != int(req.get(part_id, -2)):
				ok = false
	_case("every shown next threshold matches magic.json part_requirements", ok, str(view))


func _test_panel_show_and_hide() -> void:
	var panel = MagicPanelScene.instantiate()
	root.add_child(panel)
	await process_frame
	panel.setup(null)
	panel.show_magic({}, "")
	panel.open("study")
	await process_frame
	var empty_text: String = panel.panel_text()
	var hidden_ok: bool = (
		empty_text.find("Your magic knowledge") < 0
		and empty_text.find("Daily casts used") < 0
		and empty_text.find("next threshold") < 0
	)
	_case("client panel hides the self block when the server sends nothing", hidden_ok, empty_text)
	var server_view: Dictionary = _rules.view(PLAYER).get("magic", {})
	var stripped: Dictionary = server_view.duplicate(true)
	stripped.erase("self")
	panel.show_magic(stripped, "")
	await process_frame
	var stripped_text: String = panel.panel_text()
	_case("client panel hides the self block when the magic view has no self object", stripped_text.find("Your magic knowledge") < 0 and stripped_text.find("Daily casts used") < 0, stripped_text)
	panel.show_magic(server_view, "")
	panel.select_spell("bend_lock")
	await process_frame
	var shown_text: String = panel.panel_text()
	var req: Dictionary = (_rules.magic.spells_by_id["bend_lock"] as Dictionary).get("part_requirements", {})
	var shown_ok: bool = (
		shown_text.find("Your magic knowledge") >= 0
		and shown_text.find("Theory: 11, next threshold %d." % int(req.get("theory", 0))) >= 0
		and shown_text.find("Form: 22, next threshold %d." % int(req.get("form", 0))) >= 0
		and shown_text.find("Word: 33, next threshold %d." % int(req.get("word", 0))) >= 0
		and shown_text.find("Feel: 44, next threshold %d." % int(req.get("feel", 0))) >= 0
		and shown_text.find("Daily casts used: 0 of %d. Wait time left: 0.0 seconds." % int(_rules.magic.part_tuning.get("failed_cast_daily_limit", 0))) >= 0
	)
	_case("client panel shows only the server self values, thresholds, daily casts and wait", shown_ok, shown_text)
	panel.queue_free()
