extends SceneTree
# gdlint: disable=max-file-lines
## Headless check of the fight odds view.
##
##   godot --headless --path game --script res://tests/fight_odds_view_check.gd
##
## Feeds table fight states through the odds code and checks that the numbers
## on the fight view equal the numbers the code returns. Prints
## "FIGHT ODDS VIEW OK" and exits 0, or lists the failures and exits 1.

const Fight := preload("res://fight/fight.gd")
const Odds := preload("res://fight/odds.gd")
const Rules := preload("res://rpg/rules.gd")
const Skills := preload("res://rpg/skills.gd")
const FightViewScene := preload("res://fight/fight_view.tscn")

var failures: Array = []
var roles: Array = []
var rpg_skills: Dictionary = {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	roles = Rules.load_roles()
	rpg_skills = Skills.load_skills()
	var view = FightViewScene.instantiate()
	root.add_child(view)
	await process_frame
	_test_every_posture_distance_and_stamina(view)
	_test_hidden_tell_shows_a_set_and_range(view)
	_test_clear_creature_tell_shows_one_posture(view)
	_test_creature_vague_tell_hides_the_choice(view)
	view.queue_free()
	await process_frame
	if failures.is_empty():
		print("FIGHT ODDS VIEW OK")
		quit(0)
		return
	for failure: String in failures:
		printerr("FIGHT ODDS VIEW FAIL: " + failure)
	quit(1)


func _fail(line: String) -> void:
	failures.append(line)


func _party() -> Dictionary:
	return Rules.new_party(["vanguard"], roles, {})


func _table_fight() -> Fight:
	var f := Fight.new()
	f.start_npc(7, "you", "vanguard", _party(), roles, rpg_skills)
	f.auto_npc = false
	return f


func _expected_odds(
	f: Fight, action_id: String, own_kind: String, posture: String
) -> Dictionary:
	var info: Dictionary = f._action_info("left", action_id)
	var other: Dictionary = f.fighters["right"].duplicate(true)
	other["move"] = {}
	other["ring_choice"] = ""
	other["ring_late"] = false
	var reading_bonus := 0
	if f.creature_mode:
		reading_bonus = int(f.fighters["left"].get("creature_read_bonus", 0))
	var factors: Dictionary = f.odds_clock_factors("left", other)
	var state := {
		"band": f.band(),
		"distance": f.distance_int(),
		"env": f.env_sum("left"),
		"env_tags": f.env_tags("left"),
		"progress_striking": f._progress_bonus("left", "striking"),
		"progress_guarding": f._progress_bonus("left", "guarding"),
		"reading_bonus": reading_bonus,
		"creature_mode": f.creature_mode,
		"clock": f.clock,
		"rules": f.move_numbers,
		"table_defs": f._odds_table_defs(),
		"min_percent": 5,
		"max_percent": 95,
		"own_ring": own_kind,
		"posture": posture,
		"time_factor": factors.get("time_factor", {"hit": 1.0, "block": 1.0}),
		"stamina_factor": float(factors.get("stamina_factor", 1.0)),
	}
	return Odds.preview(info, f.fighters["left"], other, state)


func _test_every_posture_distance_and_stamina(view) -> void:
	var move_for_kind := {"press": "m1", "hold": "m2", "give_ground": "m3"}
	var checked := 0
	for own_kind: String in ["press", "hold", "give_ground"]:
		for posture: String in ["press", "hold", "give_ground"]:
			for near_far: int in [2, 5]:
				for stamina_now: int in [10, 1]:
					var f := _table_fight()
					f.set_distance(near_far)
					f.fighters["left"]["stamina"] = stamina_now
					f.fighters["right"]["stamina"] = stamina_now
					var action_id := "table:" + String(move_for_kind[own_kind])
					f.fighters["left"]["action_id"] = action_id
					f.choose_ring("right", posture)
					var state: Dictionary = f.state_for("you")
					var preview: Dictionary = state.get("odds_preview", {})
					if preview.is_empty():
						_fail(
							"no odds preview for %s vs %s at distance %d"
							% [own_kind, posture, near_far]
						)
						continue
					if bool(preview.get("hidden", true)):
						_fail(
							"a visible ring was marked hidden for %s vs %s"
							% [own_kind, posture]
						)
					if String(preview.get("choice_kind", "")) != own_kind:
						_fail(
							"the preview choice kind is not " + own_kind + ": "
							+ str(preview.get("choice_kind", ""))
						)
					var entries: Array = preview.get("postures", [])
					if entries.size() != 1:
						_fail(
							"a known posture is not one preview entry for %s vs %s: %s"
							% [own_kind, posture, str(entries)]
						)
						continue
					var entry: Dictionary = entries[0]
					if String(entry.get("posture", "")) != posture:
						_fail(
							"the preview posture is not " + posture + ": "
							+ String(entry.get("posture", ""))
						)
					var want: Dictionary = _expected_odds(f, action_id, own_kind, posture)
					var want_land := int(want.get("land", -1))
					var want_block := int(want.get("block", -1))
					if int(entry.get("land", -2)) != want_land or int(entry.get("block", -2)) != want_block:
						_fail(
							(
								"the preview numbers differ from the odds code for %s vs %s: %s vs %s"
								% [own_kind, posture, str(entry), str(want)]
							)
						)
					view.show_state(state)
					var text: String = view.odds_text()
					var want_line := (
						"vs %s: land %d%%, block %d%%."
						% [posture.replace("_", " "), want_land, want_block]
					)
					if not text.contains(want_line):
						_fail(
							"the view line does not match the odds code: " + want_line + " in " + text
						)
					var triangle := String(state.get("ring", {}).get("rule", ""))
					if triangle.is_empty() or not text.contains(triangle):
						_fail("the view does not show the posture triangle: " + text)
					checked += 1
	if checked != 36:
		_fail("the view odds check covered " + str(checked) + " states, not 36")


func _test_hidden_tell_shows_a_set_and_range(view) -> void:
	var f := _table_fight()
	f.fighters["left"]["action_id"] = "table:m1"
	var right: Dictionary = f.fighters["right"]
	right["phase"] = "windup"
	right["phase_start"] = f.clock
	right["phase_end"] = f.clock + 10
	right["tell"] = "HEAD"
	var state: Dictionary = f.state_for("you")
	var preview: Dictionary = state.get("odds_preview", {})
	var entries: Array = preview.get("postures", [])
	if not bool(preview.get("hidden", false)) or String(preview.get("mark", "")) != "set":
		_fail("a hidden tell is not marked as a set: " + str(preview))
	var kinds: Array = []
	for raw: Variant in entries:
		kinds.append(String((raw as Dictionary).get("posture", "")))
	if kinds != ["press", "hold"]:
		_fail("the HEAD tell does not allow exactly press and hold: " + str(kinds))
	view.show_state(state)
	var text: String = view.odds_text()
	if not text.contains("Opponent intent hidden") or not text.contains("set of allowed postures"):
		_fail("the view does not mark the hidden intent as a set: " + text)
	if not text.contains("range land "):
		_fail("the view does not show a range for hidden poses: " + text)
	for raw: Variant in entries:
		var entry: Dictionary = raw
		var posture := String(entry.get("posture", ""))
		var want: Dictionary = _expected_odds(f, "table:m1", "press", posture)
		var want_line := (
			"- %s: land %d%%, block %d%%"
			% [
				posture.replace("_", " "),
				int(want.get("land", -1)),
				int(want.get("block", -1)),
			]
		)
		if not text.contains(want_line):
			_fail("a hidden set line differs from the odds code: " + want_line + " in " + text)
		if (
			int(entry.get("land", -2)) != int(want.get("land", -1))
			or int(entry.get("block", -2)) != int(want.get("block", -1))
		):
			_fail("a hidden set entry differs from the odds code: " + str(entry) + " vs " + str(want))


func _creature_fight(clear_at_min: int) -> Fight:
	var f := Fight.new()
	f._load_data()
	f.reading_data["clear_chance"] = {
		"level_min": 1,
		"level_max": 60,
		"at_min": clear_at_min,
		"per_level": 0,
		"max": clear_at_min,
	}
	f.auto_npc = false
	if not f.start_creature(23, "you", "vanguard", _party(), roles, rpg_skills, {}, "wild creature 1"):
		_fail("the creature fight for the odds view did not start")
	return f


func _test_clear_creature_tell_shows_one_posture(view) -> void:
	var f := _creature_fight(100)
	var state: Dictionary = f.state_for("you")
	var preview: Dictionary = state.get("odds_preview", {})
	if bool(preview.get("hidden", true)):
		_fail("a clear creature tell is marked hidden: " + str(preview))
	var kind := String(state.get("creature", {}).get("intent", ""))
	if kind.is_empty() or kind == "unknown":
		_fail("the clear creature state has no intent kind: " + str(state.get("creature", {})))
	var entries: Array = preview.get("postures", [])
	if entries.size() != 1 or String((entries[0] as Dictionary).get("posture", "")) != kind:
		_fail("a clear creature tell does not show its one posture: " + str(entries))
	if String(preview.get("tell", "")) != String(state.get("creature", {}).get("tell", "")):
		_fail("the preview tell differs from the creature tell: " + str(preview))
	var want: Dictionary = _expected_odds(f, "table:m1", "press", kind)
	view.show_state(state)
	var text: String = view.odds_text()
	var want_line := (
		"vs %s (tell %s): land %d%%, block %d%%."
		% [
			kind.replace("_", " "),
			String(preview.get("tell", "")),
			int(want.get("land", -1)),
			int(want.get("block", -1)),
		]
	)
	if not text.contains(want_line):
		_fail("a clear creature view line differs from the odds code: " + want_line + " in " + text)


func _test_creature_vague_tell_hides_the_choice(view) -> void:
	var f := _creature_fight(0)
	var state: Dictionary = f.state_for("you")
	if String(state.get("creature", {}).get("tell_state", "")) != "vague":
		_fail("the forced creature fight did not show a vague tell")
	var preview: Dictionary = state.get("odds_preview", {})
	if not bool(preview.get("hidden", false)) or String(preview.get("mark", "")) != "set":
		_fail("a vague creature tell is not marked as a hidden set: " + str(preview))
	if preview.has("intent"):
		_fail("the odds preview carries a hidden intent: " + str(preview))
	var entries: Array = preview.get("postures", [])
	var kinds: Array = []
	for raw: Variant in entries:
		kinds.append(String((raw as Dictionary).get("posture", "")))
	if kinds != ["press", "hold", "give_ground"]:
		_fail("a vague first creature tell does not allow all three postures: " + str(kinds))
	var min_land := 100
	var max_land := 0
	var min_block := 100
	var max_block := 0
	var want_lines: Array = []
	for raw: Variant in entries:
		var entry: Dictionary = raw
		var posture := String(entry.get("posture", ""))
		var want: Dictionary = _expected_odds(f, "table:m1", "press", posture)
		var land := int(want.get("land", -1))
		var block := int(want.get("block", -1))
		min_land = mini(min_land, land)
		max_land = maxi(max_land, land)
		min_block = mini(min_block, block)
		max_block = maxi(max_block, block)
		want_lines.append(
			"- %s: land %d%%, block %d%%"
			% [posture.replace("_", " "), land, block]
		)
		if int(entry.get("land", -2)) != land or int(entry.get("block", -2)) != block:
			_fail("a vague set entry differs from the odds code: " + str(entry) + " vs " + str(want))
	view.show_state(state)
	var text: String = view.odds_text()
	for line: Variant in want_lines:
		if not text.contains(String(line)):
			_fail("a vague set view line differs from the odds code: " + String(line) + " in " + text)
	var range_line := (
		"range land %d-%d%%, block %d-%d%%"
		% [min_land, max_land, min_block, max_block]
	)
	if not text.contains(range_line):
		_fail("the vague view range differs from the odds code: " + range_line + " in " + text)
	if not text.contains("Opponent intent hidden"):
		_fail("the vague view does not mark the hidden intent: " + text)
	if not text.contains(String(state.get("creature", {}).get("tell", ""))):
		_fail("the vague view does not show the visible tell: " + text)
