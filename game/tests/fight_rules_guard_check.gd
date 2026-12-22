extends SceneTree
# gdlint: disable=max-line-length
## Headless guard for the Unacceptable Online ring rules and fight clock.
##
##   godot --headless --path game --script res://tests/fight_rules_guard_check.gd
##
## Checks the ring choices list each choice exactly once, the beats table maps
## each choice to exactly one other choice, the triangle points press -> hold ->
## give_ground -> press with no self-beat or wrong-direction cycle, the rule
## text matches, FIGHT_TICK_RATE_HZ is a positive integer, and the server fixed
## tick accumulator does not drift over a long run of fixed ticks and frames.
## Prints "FIGHT RULES GUARD OK: ..." and exits 0, or one
## "FIGHT RULES FAIL: <file>:<line>: <problem>" line per failure and exits 1.

const Fight := preload("res://fight/fight.gd")
const Odds := preload("res://fight/odds.gd")
const WorldRules := preload("res://server/world_rules.gd")

const FIGHT_FILE := "game/fight/fight.gd"
const ODDS_FILE := "game/fight/odds.gd"
const RULES_FILE := "game/server/world_rules.gd"
const FIGHT_RES := "res://fight/fight.gd"
const ODDS_RES := "res://fight/odds.gd"
const RULES_RES := "res://server/world_rules.gd"
const EXPECTED_CHOICES := ["press", "hold", "give_ground"]
const EXPECTED_BEATS := {"press": "hold", "hold": "give_ground", "give_ground": "press"}
const EXPECTED_RULE := "press beats hold, hold beats give ground, give ground beats press"
const PASS_LINE := "FIGHT RULES GUARD OK: 3 ring choices, 3 beats, positive tick rate, no clock drift"
const EXACT_TICKS := 60000
const LONG_SECONDS := 6000
const LONG_FRAME_DELTA := 1.0 / 60.0
const TICK_EPSILON := 0.000001

var failures: Array = []


class FakeFight extends RefCounted:
	var server_now := 0.0
	var mode := "npc"
	var finished := false
	var recorded := false
	var last_lines: Array = []
	var ticks := 0
	var clock := 0

	func advance(steps: int) -> Array:
		ticks += steps
		clock += steps
		return []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	_check_choices(FIGHT_FILE, FIGHT_RES, Fight)
	_check_choices(ODDS_FILE, ODDS_RES, Odds)
	_check_beats(FIGHT_FILE, FIGHT_RES, Fight)
	_check_beats(ODDS_FILE, ODDS_RES, Odds)
	_check_rule_text()
	_check_ring_winner()
	var rate_raw: Variant = _check_tick_rate()
	if failures.is_empty() and typeof(rate_raw) == TYPE_INT:
		_check_long_run(int(rate_raw))
	if not failures.is_empty():
		for line: String in failures:
			printerr(line)
		quit(1)
		return
	print(PASS_LINE)
	quit(0)


func _fail(file_name: String, line: int, problem: String) -> void:
	failures.append("FIGHT RULES FAIL: " + file_name + ":" + str(line) + ": " + problem)


func _line_of(res_path: String, needle: String) -> int:
	var file := FileAccess.open(res_path, FileAccess.READ)
	if file == null:
		return 1
	var text := file.get_as_text()
	file.close()
	var lines := text.split("\n")
	for index: int in lines.size():
		if lines[index].contains(needle):
			return index + 1
	return 1


func _constants(script: Script) -> Dictionary:
	var map: Variant = script.get_script_constant_map()
	if typeof(map) == TYPE_DICTIONARY:
		return map
	return {}


func _check_choices(file_name: String, res_path: String, script: Script) -> void:
	var line := _line_of(res_path, "const RING_CHOICES :=")
	var constants := _constants(script)
	if not constants.has("RING_CHOICES"):
		_fail(file_name, line, "RING_CHOICES is missing")
		return
	var raw: Variant = constants["RING_CHOICES"]
	if typeof(raw) != TYPE_ARRAY:
		_fail(file_name, line, "RING_CHOICES is not a list: " + str(raw))
		return
	var choices: Array = raw
	var before := failures.size()
	for expected: String in EXPECTED_CHOICES:
		var count := 0
		for raw_choice: Variant in choices:
			if typeof(raw_choice) == TYPE_STRING and String(raw_choice) == expected:
				count += 1
		if count == 0:
			_fail(file_name, line, "RING_CHOICES is missing " + expected)
		elif count > 1:
			_fail(file_name, line, "RING_CHOICES lists " + expected + " " + str(count) + " times")
	for raw_choice: Variant in choices:
		if typeof(raw_choice) != TYPE_STRING:
			_fail(file_name, line, "RING_CHOICES lists a non-string choice: " + str(raw_choice))
		elif not EXPECTED_CHOICES.has(String(raw_choice)):
			_fail(file_name, line, "RING_CHOICES lists unknown choice " + String(raw_choice))
	if choices.size() != EXPECTED_CHOICES.size():
		_fail(
			file_name,
			line,
			"RING_CHOICES has " + str(choices.size()) + " entries, expected 3"
		)
	elif failures.size() == before and choices != EXPECTED_CHOICES:
		_fail(
			file_name,
			line,
			"RING_CHOICES order is " + str(choices) + ", expected " + str(EXPECTED_CHOICES)
		)


func _check_beats(file_name: String, res_path: String, script: Script) -> void:
	var line := _line_of(res_path, "const RING_BEATS :=")
	var constants := _constants(script)
	if not constants.has("RING_BEATS"):
		_fail(file_name, line, "RING_BEATS is missing")
		return
	var raw: Variant = constants["RING_BEATS"]
	if typeof(raw) != TYPE_DICTIONARY:
		_fail(file_name, line, "RING_BEATS is not a table: " + str(raw))
		return
	var beats: Dictionary = raw
	for expected: String in EXPECTED_CHOICES:
		if not beats.has(expected):
			_fail(file_name, line, "RING_BEATS is missing " + expected)
			continue
		var target := String(beats[expected])
		if target == expected:
			_fail(
				file_name,
				line,
				expected + " beats itself, expected " + expected + " beats " + String(EXPECTED_BEATS[expected])
			)
		elif not EXPECTED_CHOICES.has(target):
			_fail(file_name, line, expected + " beats unknown choice " + target)
		elif target != String(EXPECTED_BEATS[expected]):
			_fail(
				file_name,
				line,
				expected
				+ " now beats "
				+ target
				+ ", expected "
				+ expected
				+ " beats "
				+ String(EXPECTED_BEATS[expected])
			)
	for raw_key: Variant in beats:
		if not EXPECTED_CHOICES.has(String(raw_key)):
			_fail(file_name, line, "RING_BEATS has unknown choice " + String(raw_key))
	if beats.size() != EXPECTED_CHOICES.size():
		_fail(
			file_name,
			line,
			"RING_BEATS has " + str(beats.size()) + " entries, expected 3"
		)


func _check_rule_text() -> void:
	var line := _line_of(FIGHT_RES, "const RING_RULE :=")
	var constants := _constants(Fight)
	if not constants.has("RING_RULE"):
		_fail(FIGHT_FILE, line, "RING_RULE is missing")
		return
	if String(constants["RING_RULE"]) != EXPECTED_RULE:
		_fail(
			FIGHT_FILE,
			line,
			"RING_RULE text is '" + String(constants["RING_RULE"]) + "', expected '" + EXPECTED_RULE + "'"
		)


func _check_ring_winner() -> void:
	var line := _line_of(ODDS_RES, "static func ring_winner")
	for a_ring: String in EXPECTED_CHOICES:
		for b_ring: String in EXPECTED_CHOICES:
			var want := ""
			if a_ring != b_ring:
				if String(EXPECTED_BEATS[a_ring]) == b_ring:
					want = "a"
				elif String(EXPECTED_BEATS[b_ring]) == a_ring:
					want = "b"
			var got := Odds.ring_winner(a_ring, b_ring)
			if got != want:
				_fail(
					ODDS_FILE,
					line,
					"ring_winner("
					+ a_ring
					+ ", "
					+ b_ring
					+ ") returned '"
					+ got
					+ "', expected '"
					+ want
					+ "'"
				)


func _check_tick_rate() -> Variant:
	var line := _line_of(RULES_RES, "const FIGHT_TICK_RATE_HZ :=")
	var constants := _constants(WorldRules)
	if not constants.has("FIGHT_TICK_RATE_HZ"):
		_fail(RULES_FILE, line, "FIGHT_TICK_RATE_HZ is missing")
		return null
	var raw: Variant = constants["FIGHT_TICK_RATE_HZ"]
	if typeof(raw) != TYPE_INT:
		_fail(
			RULES_FILE,
			line,
			"FIGHT_TICK_RATE_HZ must be a positive integer, got " + str(raw) + " (" + type_string(typeof(raw)) + ")"
		)
		return null
	if int(raw) <= 0:
		_fail(RULES_FILE, line, "FIGHT_TICK_RATE_HZ must be a positive integer, got " + str(raw))
		return null
	return raw


func _check_long_run(rate: int) -> void:
	var accum_line := _line_of(RULES_RES, "fight_tick_accum += delta * float(FIGHT_TICK_RATE_HZ)")
	var exact_rules := WorldRules.new()
	var exact_fight := FakeFight.new()
	exact_rules.fights["guard"] = exact_fight
	var step := 1.0 / float(rate)
	for _i: int in EXACT_TICKS:
		exact_rules.advance_fights(step)
	if exact_fight.ticks != EXACT_TICKS or exact_fight.clock != EXACT_TICKS:
		_fail(
			RULES_FILE,
			accum_line,
			"fight clock drift over "
			+ str(EXACT_TICKS)
			+ " fixed steps: "
			+ str(exact_fight.ticks)
			+ " ticks and clock "
			+ str(exact_fight.clock)
			+ " at "
			+ str(rate)
			+ " Hz"
		)
	if absf(exact_rules.fight_tick_accum) > TICK_EPSILON:
		_fail(
			RULES_FILE,
			accum_line,
			"tick accumulator left "
			+ str(exact_rules.fight_tick_accum)
			+ " after "
			+ str(EXACT_TICKS)
			+ " fixed steps"
		)
	var frame_rules := WorldRules.new()
	var frame_fight := FakeFight.new()
	frame_rules.fights["guard"] = frame_fight
	var frames := LONG_SECONDS * 60
	for _i: int in frames:
		frame_rules.advance_fights(LONG_FRAME_DELTA)
	var expected := LONG_SECONDS * rate
	if absi(frame_fight.ticks - expected) > 1 or frame_fight.clock != frame_fight.ticks:
		_fail(
			RULES_FILE,
			accum_line,
			"fight clock drift after "
			+ str(LONG_SECONDS)
			+ " s of "
			+ str(frames)
			+ " frames: "
			+ str(frame_fight.ticks)
			+ " ticks and clock "
			+ str(frame_fight.clock)
			+ ", expected "
			+ str(expected)
		)
	if frame_rules.fight_tick_accum < 0.0 or frame_rules.fight_tick_accum >= 1.0:
		_fail(
			RULES_FILE,
			accum_line,
			"tick accumulator left 0 to 1: " + str(frame_rules.fight_tick_accum)
		)
