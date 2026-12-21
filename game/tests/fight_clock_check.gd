extends SceneTree
## Headless check of the fight move clock and stamina.
##
##   godot --headless --path game --script res://tests/fight_clock_check.gd
##
## Checks: windows load, stamina spends once per move, percents are full at
## full stamina, percents drop with low stamina, wind-up is lower than active,
## percents stay inside 5 to 95, and one seed gives the same percents and the
## same result twice. Then checks the live clock: pure deterministic time step,
## a seeded delta sequence gives the same phases and percents twice, recovery
## cannot hit, a wind-up press gets the early line, one real fight shows the
## same hit and block percents the resolution applies at wind-up, active and
## recovery, and stamina is spent once per move. Prints "FIGHT CLOCK OK", then
## "FIGHT CLOCK REAL OK", and exits 0, or lists failures and exits 1.

const Fight := preload("res://fight/fight.gd")
const FightClock := preload("res://fight/fight_clock.gd")
const FightViewScene := preload("res://fight/fight_view.tscn")
const Odds := preload("res://fight/odds.gd")
const Rules := preload("res://rpg/rules.gd")
const Skills := preload("res://rpg/skills.gd")

var failures: Array = []
var roles: Array = []
var rpg_skills: Dictionary = {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	roles = Rules.load_roles()
	rpg_skills = Skills.load_skills()
	var config: Dictionary = FightClock.load_config()
	_test_windows_load(config)
	if config.is_empty():
		_finish()
		return
	_test_stamina_pool_and_spend(config)
	_test_percents_full_and_low(config)
	_test_windup_active_and_recovery(config)
	_test_percent_bounds_and_factor_lines(config)
	_test_same_seed_same_result()
	var real_tests_ran := false
	if failures.is_empty():
		_test_live_clock_step(config)
		_test_live_seeded_deltas()
		_test_live_recovery_cannot_hit()
		_test_live_press_windows()
		var view = FightViewScene.instantiate()
		root.add_child(view)
		await process_frame
		_test_live_shown_equals_applied(view)
		_test_live_stamina_once(config)
		real_tests_ran = true
		view.queue_free()
		await process_frame
	_finish(real_tests_ran)


func _finish(real_tests_ran := false) -> void:
	if failures.is_empty():
		print("FIGHT CLOCK OK")
		if real_tests_ran:
			print("FIGHT CLOCK REAL OK")
		quit(0)
		return
	for failure: String in failures:
		printerr("FIGHT CLOCK FAIL: " + failure)
	quit(1)


func _fail(line: String) -> void:
	failures.append(line)


func _party() -> Dictionary:
	return Rules.new_party(["vanguard"], roles, {})


func _table_fight(seed_in := 7) -> Fight:
	var f := Fight.new()
	if not f.start_npc(seed_in, "you", "vanguard", _party(), roles, rpg_skills):
		_fail("the fight clock test fight did not start: " + str(f.errors))
		return f
	f.auto_npc = false
	f.set_distance(0)
	for fid: String in ["left", "right"]:
		var who: Dictionary = f.fighters[fid]
		who["health"] = 8
		who["health_max"] = 10
		who["poise"] = 6
		who["poise_max"] = 6
		who["stamina"] = int(who["stamina_max"])
		who["balance"] = 4
		who["balance_max"] = 6
		who["phase"] = "idle"
		who["phase_start"] = f.clock
		who["phase_end"] = f.clock
		who["move"] = {}
		who["action_id"] = ""
		who["tell"] = ""
		who["staggered"] = false
		who["down"] = false
		who["parry_ready"] = false
		who["open"] = false
		who["guard_defence"] = 0
		who["stance"] = "normal"
		who["read_edge"] = 0
		who["read_against"] = ""
		who["recovery_extra"] = 0
		who["ring_choice"] = ""
		who["ring_chosen_clock"] = -1
		who["ring_late"] = false
		who["move_started"] = -1
		who["table_plan"] = {}
		who["table_resolved"] = false
	return f


func _test_windows_load(config: Dictionary) -> void:
	if config.is_empty():
		_fail("game/fight/move_windows.json is missing or empty")
		return
	for error: Variant in FightClock.validate(config):
		_fail("move windows validation: " + String(error))
	var note := String(config.get("note", ""))
	if not note.contains("Jermont"):
		_fail("move windows note does not name Jermont as the one who sets final numbers")
	var f := _table_fight(7)
	for mid: String in FightClock.MOVE_IDS:
		var windows: Dictionary = FightClock.windows_for(config, "move", mid)
		for key: String in FightClock.WINDOW_KEYS:
			if int(windows.get(key, 0)) <= 0:
				_fail("move window " + mid + " " + key + " is not positive")
		var def: Dictionary = f.table_move_def(mid)
		var move: Dictionary = f._table_move_from_def(def)
		if move.is_empty():
			_fail("move " + mid + " did not build from its definition")
			continue
		for key: String in FightClock.WINDOW_KEYS:
			if int(move.get(key, -1)) != int(windows.get(key, -2)):
				_fail(
					(
						"move "
						+ mid
						+ " "
						+ key
						+ " is not the move windows number: "
						+ str(move.get(key, -1))
					)
				)
	var default_windows: Dictionary = FightClock.windows_for(config, "move", "not-a-move")
	for key: String in FightClock.WINDOW_KEYS:
		if int(default_windows.get(key, 0)) <= 0:
			_fail("the default move window has no positive " + key)


func _test_stamina_pool_and_spend(config: Dictionary) -> void:
	var pool := FightClock.pool_of(config)
	var cost := FightClock.move_cost(config, "m1")
	if cost <= 0:
		_fail("the move stamina cost is not positive: " + str(cost))
	var f := _table_fight(7)
	for fid: String in ["left", "right"]:
		var who: Dictionary = f.fighters[fid]
		if int(who.get("stamina", -1)) != pool or int(who.get("stamina_max", -1)) != pool:
			_fail(
				(
					"fighter "
					+ fid
					+ " did not start with the stamina pool "
					+ str(pool)
					+ ": "
					+ str(who.get("stamina", -1))
					+ "/"
					+ str(who.get("stamina_max", -1))
				)
			)
	var before := int(f.fighters["left"]["stamina"])
	var started: Dictionary = f.begin_move("left", "table:m1")
	if not bool(started.get("ok", false)):
		_fail("the stamina test move did not start: " + str(started))
		return
	var after_start := int(f.fighters["left"]["stamina"])
	if before - after_start != cost:
		_fail(
			(
				"one move did not spend its stamina once at the start: "
				+ str(before)
				+ " -> "
				+ str(after_start)
				+ " cost "
				+ str(cost)
			)
		)
	var windows: Dictionary = FightClock.windows_for(config, "move", "m1")
	f.advance(int(windows["windup"]))
	if String(f.fighters["left"]["phase"]) != "active":
		_fail("the stamina test move did not enter active: " + String(f.fighters["left"]["phase"]))
	if int(f.fighters["left"]["stamina"]) != after_start:
		_fail("the move spent stamina again when it became active")
	f.advance(int(windows["active"]))
	if String(f.fighters["left"]["phase"]) != "recovery":
		_fail("the stamina test move did not enter recovery")
	if int(f.fighters["left"]["stamina"]) != after_start:
		_fail("the move spent stamina again when it became recovery")
	f.advance(int(windows["recovery"]))
	if String(f.fighters["left"]["phase"]) != "idle":
		_fail("the stamina test move did not return to idle")
	if int(f.fighters["left"]["stamina"]) != after_start:
		_fail("the move spent stamina more than once")
	var second_before := int(f.fighters["left"]["stamina"])
	var second: Dictionary = f.begin_move("left", "table:m1")
	if not bool(second.get("ok", false)):
		_fail("the second stamina test move did not start: " + str(second))
		return
	if second_before - int(f.fighters["left"]["stamina"]) != cost:
		_fail("the second move did not spend its stamina once at the start")


func _odds_state(f: Fight) -> Dictionary:
	return {
		"band": f.band(),
		"distance": f.distance_int(),
		"env": f.env_sum("left"),
		"env_tags": f.env_tags("left"),
		"progress_striking": f._progress_bonus("left", "striking"),
		"progress_guarding": f._progress_bonus("left", "guarding"),
		"reading_bonus": 0,
		"creature_mode": false,
		"clock": f.clock,
		"rules": f.move_numbers,
		"table_defs": f._odds_table_defs(),
		"min_percent": 5,
		"max_percent": 95,
	}


func _test_percents_full_and_low(config: Dictionary) -> void:
	var pool := FightClock.pool_of(config)
	if not is_equal_approx(FightClock.stamina_factor(config, pool, pool), 1.0):
		_fail("the stamina factor is not full at full stamina")
	var idle_factor: Dictionary = FightClock.time_factor(config, "idle", 0.0, "idle")
	if (
		not is_equal_approx(float(idle_factor.get("hit", 0.0)), 1.0)
		or not is_equal_approx(float(idle_factor.get("block", 0.0)), 1.0)
	):
		_fail("the time factor is not full at idle: " + str(idle_factor))
	var f := _table_fight(7)
	var full_pct: Dictionary = f.percent_for_action("left", "table:m1")
	if String(full_pct.get("factor", "")) != "none":
		_fail("a full idle percent was moved by a factor: " + str(full_pct))
	var info: Dictionary = f._action_info("left", "table:m1")
	var other: Dictionary = f.fighters["right"].duplicate(true)
	var base_state := _odds_state(f)
	var plain: Dictionary = Odds.preview(info, f.fighters["left"], other, base_state)
	var full_state := base_state.duplicate(true)
	full_state["time_factor"] = {"hit": 1.0, "block": 1.0}
	full_state["stamina_factor"] = 1.0
	var factored: Dictionary = Odds.preview(info, f.fighters["left"], other, full_state)
	if (
		int(plain.get("land", -1)) != int(factored.get("land", -2))
		or int(plain.get("block", -1)) != int(factored.get("block", -2))
	):
		_fail("full factors changed the odds pair: " + str(plain) + " vs " + str(factored))
	f.fighters["left"]["stamina"] = 1
	var low_pct: Dictionary = f.percent_for_action("left", "table:m1")
	if int(low_pct.get("hit", 0)) >= int(full_pct.get("hit", 0)):
		_fail(
			(
				"low stamina did not drop the land percent: "
				+ str(full_pct.get("hit", 0))
				+ " -> "
				+ str(low_pct.get("hit", 0))
			)
		)
	if int(low_pct.get("block", 0)) >= int(full_pct.get("block", 0)):
		_fail(
			(
				"low stamina did not drop the block percent: "
				+ str(full_pct.get("block", 0))
				+ " -> "
				+ str(low_pct.get("block", 0))
			)
		)
	if not String(low_pct.get("factor_line", "")).contains("stamina"):
		_fail("low stamina did not say stamina moved the number: " + str(low_pct))
	print(
		(
			"FIGHT CLOCK STAMINA: full hit %d%% block %d%%, low hit %d%% block %d%%"
			% [
				int(full_pct.get("hit", 0)),
				int(full_pct.get("block", 0)),
				int(low_pct.get("hit", 0)),
				int(low_pct.get("block", 0)),
			]
		)
	)


func _test_windup_active_and_recovery(config: Dictionary) -> void:
	var pool := FightClock.pool_of(config)
	var f := _table_fight(7)
	var started: Dictionary = f.begin_move("left", "table:m1")
	if not bool(started.get("ok", false)):
		_fail("the wind-up test move did not start: " + str(started))
		return
	f.fighters["left"]["stamina"] = pool
	var windup_pct: Dictionary = f.percent_for_action("left", "table:m1")
	if String(windup_pct.get("factor", "")) != "time":
		_fail("a wind-up did not report the time factor: " + str(windup_pct))
	if not String(windup_pct.get("factor_line", "")).contains("time"):
		_fail("a wind-up did not say time moved the number: " + str(windup_pct))
	var blocked_windup: Dictionary = f.percent_for_action("right", "table:m1")
	var right_hit_windup: Dictionary = f.percent_for_action("right", "table:m1")
	var windows: Dictionary = FightClock.windows_for(config, "move", "m1")
	f.advance(int(windows["windup"]))
	if String(f.fighters["left"]["phase"]) != "active":
		_fail("the wind-up test move did not enter active: " + String(f.fighters["left"]["phase"]))
	var active_pct: Dictionary = f.percent_for_action("left", "table:m1")
	var blocked_active: Dictionary = f.percent_for_action("right", "table:m1")
	var right_hit_active: Dictionary = f.percent_for_action("right", "table:m1")
	if int(active_pct.get("hit", 0)) <= int(windup_pct.get("hit", 0)):
		_fail(
			(
				"wind-up land is not lower than active: "
				+ str(windup_pct.get("hit", 0))
				+ " vs "
				+ str(active_pct.get("hit", 0))
			)
		)
	if int(blocked_windup.get("block", 0)) <= int(blocked_active.get("block", 0)):
		_fail(
			(
				"the chance to be blocked is not higher in wind-up: "
				+ str(blocked_windup.get("block", 0))
				+ " vs "
				+ str(blocked_active.get("block", 0))
			)
		)
	if int(right_hit_windup.get("hit", 0)) > int(right_hit_active.get("hit", 0)):
		_fail("an idle right fighter lost hit in the other wind-up")
	f.advance(int(windows["active"]))
	if String(f.fighters["left"]["phase"]) != "recovery":
		_fail(
			"the wind-up test move did not enter recovery: " + String(f.fighters["left"]["phase"])
		)
	var check: Dictionary = f.action_check("left", "table:m1")
	if bool(check.get("ok", true)) or String(check.get("reason", "")) != "no window":
		_fail("a fighter in recovery could act: " + str(check))
	var right_hit_recovery: Dictionary = f.percent_for_action("right", "table:m1")
	if int(right_hit_recovery.get("hit", 0)) <= int(right_hit_active.get("hit", 0)):
		_fail(
			(
				"recovery is not easier to hit: "
				+ str(right_hit_active.get("hit", 0))
				+ " vs "
				+ str(right_hit_recovery.get("hit", 0))
			)
		)


func _check_bounds(label: String, pct: Dictionary) -> void:
	for key: String in ["hit", "land", "block", "parry"]:
		if not pct.has(key):
			_fail(label + " has no " + key + ": " + str(pct))
			continue
		var value := int(pct[key])
		if value < FightClock.MIN_PERCENT or value > FightClock.MAX_PERCENT:
			_fail(label + " " + key + " left 5 to 95: " + str(value))


func _test_percent_bounds_and_factor_lines(config: Dictionary) -> void:
	var pool := FightClock.pool_of(config)
	var f := _table_fight(7)
	var info: Dictionary = f._action_info("left", "table:m1")
	var other: Dictionary = f.fighters["right"].duplicate(true)
	var base_state := _odds_state(f)
	var low_state := base_state.duplicate(true)
	low_state["time_factor"] = {"hit": 0.0, "block": 0.0}
	low_state["stamina_factor"] = 0.0
	var low: Dictionary = Odds.preview(info, f.fighters["left"], other, low_state)
	_check_bounds("low factor odds", low)
	var high_state := base_state.duplicate(true)
	high_state["time_factor"] = {"hit": 10.0, "block": 10.0}
	high_state["stamina_factor"] = 10.0
	var high: Dictionary = Odds.preview(info, f.fighters["left"], other, high_state)
	_check_bounds("high factor odds", high)
	var full_pct: Dictionary = f.percent_for_action("left", "table:m1")
	_check_bounds("full idle percent", full_pct)
	if not String(full_pct.get("factor_line", "")).contains("neither"):
		_fail("full idle percent has no plain no-factor line: " + str(full_pct))
	f.fighters["left"]["stamina"] = 1
	var stamina_pct: Dictionary = f.percent_for_action("left", "table:m1")
	_check_bounds("low stamina percent", stamina_pct)
	if String(stamina_pct.get("factor", "")) != "stamina":
		_fail("low stamina has the wrong factor: " + str(stamina_pct))
	if not String(stamina_pct.get("factor_line", "")).contains("stamina"):
		_fail("low stamina factor line is missing stamina: " + str(stamina_pct))
	f.fighters["left"]["stamina"] = 1
	var started: Dictionary = f.begin_move("left", "table:m1")
	if not bool(started.get("ok", false)):
		_fail("the both-factor test move did not start: " + str(started))
		return
	var both_pct: Dictionary = f.percent_for_action("left", "table:m1")
	_check_bounds("wind-up low stamina percent", both_pct)
	if String(both_pct.get("factor", "")) != "both":
		_fail("wind-up with no stamina does not report both factors: " + str(both_pct))
	if not String(both_pct.get("factor_line", "")).contains("time and stamina"):
		_fail("both factor line does not name time and stamina: " + str(both_pct))
	# Bound every phase and stamina step through the fight path too.
	f.fighters["left"]["stamina"] = pool
	var windows: Dictionary = FightClock.windows_for(config, "move", "m1")
	for tick in int(windows["windup"]) + int(windows["active"]) + int(windows["recovery"]):
		_check_bounds("phase tick " + str(tick), f.percent_for_action("left", "table:m1"))
		f.advance(1)


func _trace_fight(seed_in: int) -> Dictionary:
	var f := _table_fight(seed_in)
	var trace: Array = []
	var guard := 0
	while not f.finished and guard < 400:
		guard += 1
		var state: Dictionary = f.state_for("you")
		var pct: Dictionary = state.get("percent", {})
		(
			trace
			. append(
				{
					"clock": f.clock,
					"hit": int(pct.get("hit", 0)),
					"block": int(pct.get("block", 0)),
					"parry": int(pct.get("parry", 0)),
					"factor_line": String(pct.get("factor_line", "")),
				}
			)
		)
		for fid: String in ["left", "right"]:
			var who: Dictionary = f.fighters[fid]
			if (
				String(who["phase"]) == "idle"
				and not bool(who["staggered"])
				and not bool(who["down"])
			):
				f.begin_move(fid, "table:m10" if fid == "left" else "table:m1")
		f.advance(1)
	return {
		"trace": trace,
		"finished": f.finished,
		"result": f.result.duplicate(true),
	}


func _test_same_seed_same_result() -> void:
	var one := _trace_fight(11)
	var two := _trace_fight(11)
	if not bool(one.get("finished", false)):
		_fail("the seeded fight did not finish inside 400 ticks")
	var trace_one: Array = one.get("trace", [])
	var trace_two: Array = two.get("trace", [])
	if trace_one.is_empty():
		_fail("the seeded fight recorded no percents")
	for entry: Variant in trace_one:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var row: Dictionary = entry
		for key: String in ["hit", "block", "parry"]:
			var value := int(row.get(key, 0))
			if value < FightClock.MIN_PERCENT or value > FightClock.MAX_PERCENT:
				_fail("a seeded fight percent left 5 to 95: " + str(row))
				break
	if JSON.stringify(trace_one) != JSON.stringify(trace_two):
		_fail("the same seed gave different percents on the second run")
	if JSON.stringify(one.get("result", {})) != JSON.stringify(two.get("result", {})):
		_fail("the same seed gave a different result on the second run")
	print(
		(
			"FIGHT CLOCK TRACE: %d ticks, finished %s"
			% [trace_one.size(), str(one.get("finished", false))]
		)
	)


func _clock_step_rows(config: Dictionary, windows: Dictionary, deltas: Array) -> Array:
	var state: Dictionary = FightClock.start_state(windows)
	var rows: Array = []
	for raw: Variant in deltas:
		state = FightClock.step(config, state, int(raw))
		var phase := String(state.get("phase", "idle"))
		var progress := FightClock.state_progress(state)
		var tf: Dictionary = FightClock.time_factor(config, phase, progress, "idle")
		rows.append(
			{
				"phase": phase,
				"remaining": int(state.get("remaining", 0)),
				"ended": bool(state.get("ended", false)),
				"events": (state.get("events", []) as Array).duplicate(),
				"hit_factor": float(tf.get("hit", 1.0)),
				"block_factor": float(tf.get("block", 1.0)),
			}
		)
	return rows


func _test_live_clock_step(config: Dictionary) -> void:
	var windows: Dictionary = FightClock.windows_for(config, "move", "m1")
	var deltas: Array = [0, 1, 2, 1, 2, 1, 1, 2, 1, 2]
	var state: Dictionary = FightClock.start_state(windows)
	var before := state.duplicate(true)
	FightClock.step(config, state, 1)
	if JSON.stringify(state) != JSON.stringify(before):
		_fail("the clock step changed its input state")
	var one := _clock_step_rows(config, windows, deltas)
	var two := _clock_step_rows(config, windows, deltas)
	if JSON.stringify(one) != JSON.stringify(two):
		_fail("the same delta sequence gave different clock states twice")
	var phases := {}
	var ended := false
	for entry: Variant in one:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var row: Dictionary = entry
		phases[String(row.get("phase", ""))] = true
		if bool(row.get("ended", false)):
			ended = true
	for phase: String in ["windup", "active", "recovery", "idle"]:
		if not phases.has(phase):
			_fail("the clock step sequence never reached " + phase)
	if not ended:
		_fail("the clock step sequence never ended the move when recovery finished")


func _live_delta_rows(seed_in: int, deltas: Array) -> Dictionary:
	var f := _table_fight(seed_in)
	var started: Dictionary = f.begin_move("left", "table:m1")
	if not bool(started.get("ok", false)):
		_fail("the live delta fight move did not start: " + str(started))
		return {}
	var rows: Array = []
	for raw: Variant in deltas:
		f.advance(int(raw))
		var state: Dictionary = f.state_for("you")
		var left: Dictionary = state.get("fighters", {}).get("left", {})
		var pct: Dictionary = state.get("percent", {})
		rows.append(
			{
				"clock": f.clock,
				"phase": String(left.get("phase", "")),
				"hit": int(pct.get("hit", 0)),
				"block": int(pct.get("block", 0)),
				"factor_line": String(pct.get("factor_line", "")),
			}
		)
	return {"rows": rows, "finished": f.finished}


func _test_live_seeded_deltas() -> void:
	var deltas: Array = [0, 1, 2, 1, 2, 1, 1, 2, 1, 2]
	var one := _live_delta_rows(11, deltas)
	var two := _live_delta_rows(11, deltas)
	if JSON.stringify(one) != JSON.stringify(two):
		_fail("the same seeded delta sequence gave different percents twice")
	var rows: Array = one.get("rows", [])
	var phases := {}
	for entry: Variant in rows:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var row: Dictionary = entry
		phases[String(row.get("phase", ""))] = true
		for key: String in ["hit", "block"]:
			var value := int(row.get(key, 0))
			if value < FightClock.MIN_PERCENT or value > FightClock.MAX_PERCENT:
				_fail("a live delta percent left 5 to 95: " + str(row))
				break
		var factor_line := String(row.get("factor_line", ""))
		if not factor_line.contains("time") and not factor_line.contains("stamina"):
			_fail("a live delta percent does not name time or stamina: " + str(row))
	for phase: String in ["windup", "active", "recovery", "idle"]:
		if not phases.has(phase):
			_fail("the live delta sequence never showed " + phase)


func _test_live_recovery_cannot_hit() -> void:
	var f := _table_fight(7)
	var started: Dictionary = f.begin_move("left", "table:m1")
	if not bool(started.get("ok", false)):
		_fail("the recovery hit test move did not start: " + str(started))
		return
	var windows: Dictionary = FightClock.windows_for(f.clock_config, "move", "m1")
	var before_health := int(f.fighters["right"]["health"])
	var before_log := f.log.size()
	f._resolve_active("left")
	if int(f.fighters["right"]["health"]) != before_health or f.log.size() != before_log:
		_fail("a side in wind-up landed a hit")
	f.advance(int(windows["windup"]))
	if String(f.fighters["left"]["phase"]) != "active":
		_fail("the recovery hit test did not reach active")
		return
	f.advance(int(windows["active"]))
	if String(f.fighters["left"]["phase"]) != "recovery":
		_fail("the recovery hit test did not reach recovery")
		return
	var recovery_health := int(f.fighters["right"]["health"])
	var recovery_log := f.log.size()
	f._resolve_active("left")
	if int(f.fighters["right"]["health"]) != recovery_health or f.log.size() != recovery_log:
		_fail("a side in recovery landed a hit")


func _test_live_press_windows() -> void:
	var f := _table_fight(7)
	var started: Dictionary = f.begin_move("right", "table:m1")
	if not bool(started.get("ok", false)):
		_fail("the early press test move did not start: " + str(started))
		return
	var early: Dictionary = f.timed_press("left")
	if bool(early.get("ok", false)) or String(early.get("line", "")) != "press is too early":
		_fail("a press during wind-up did not give the early line: " + str(early))
	if bool(f.fighters["left"]["parry_ready"]):
		_fail("a press before the parry window made parry ready")
	print("FIGHT CLOCK EARLY: " + String(early.get("line", "")))
	var win: Dictionary = f._parry_window_for("left", "right")
	f.advance(int(win["open"]) - f.clock)
	var inside: Dictionary = f.timed_press("left")
	if not bool(inside.get("ok", false)) or not bool(f.fighters["left"]["parry_ready"]):
		_fail("a press inside the active parry window did not count: " + str(inside))
	var late_f := _table_fight(7)
	if bool(late_f.begin_move("right", "table:m1").get("ok", false)):
		late_f.fighters["right"]["phase_end"] = int(late_f.fighters["right"]["phase_end"]) + 10
		var late_win: Dictionary = late_f._parry_window_for("left", "right")
		var late_clock := int(late_win["close"]) + 1
		if late_clock < int(late_f.fighters["right"]["phase_end"]):
			late_f.advance(late_clock - late_f.clock)
			var late: Dictionary = late_f.timed_press("left")
			if bool(late.get("ok", false)) or String(late.get("line", "")) != "press is too late":
				_fail("a press after the parry window did not keep the late line: " + str(late))


func _shown_pair_from_status(view) -> Array:
	var re := RegEx.new()
	re.compile("Percent: hit (\\d+)%+, block (\\d+)%+")
	var m := re.search(String(view._status.text))
	if m == null:
		return []
	return [int(m.get_string(1)), int(m.get_string(2))]


func _check_live_instant(view, f: Fight, label: String, want_phase: String) -> void:
	var state: Dictionary = f.state_for("you")
	var public_left: Dictionary = state.get("fighters", {}).get("left", {})
	if String(public_left.get("phase", "")) != want_phase:
		_fail(label + " instant is not in phase " + want_phase + ": " + str(public_left))
		return
	view.show_state(state)
	var shown: Dictionary = view.shown_percent()
	var applied: Dictionary = f.applied_percent("left")
	var shown_hit := int(shown.get("hit", -1))
	var shown_block := int(shown.get("block", -1))
	if (
		shown_hit != int(applied.get("hit", -2))
		or shown_block != int(applied.get("block", -2))
	):
		_fail(
			(
				label
				+ " view percent differs from applied percent: shown %d/%d applied %d/%d"
				% [shown_hit, shown_block, int(applied.get("hit", -2)), int(applied.get("block", -2))]
			)
		)
	var status_pair := _shown_pair_from_status(view)
	if status_pair.is_empty():
		_fail(label + " view status has no percent line: " + String(view._status.text))
	elif int(status_pair[0]) != shown_hit or int(status_pair[1]) != shown_block:
		_fail(label + " view status percent differs from its state: " + str(status_pair))
	if (
		shown_hit < FightClock.MIN_PERCENT
		or shown_hit > FightClock.MAX_PERCENT
		or shown_block < FightClock.MIN_PERCENT
		or shown_block > FightClock.MAX_PERCENT
	):
		_fail(label + " view percent left 5 to 95: " + str(shown))
	var factor_line := String(shown.get("factor_line", ""))
	if not factor_line.contains("time") and not factor_line.contains("stamina"):
		_fail(label + " view factor line does not name time or stamina: " + factor_line)


func _test_live_shown_equals_applied(view) -> void:
	var f := _table_fight(11)
	var started: Dictionary = f.begin_move("left", "table:m1")
	if not bool(started.get("ok", false)):
		_fail("the three-instant fight move did not start: " + str(started))
		return
	f.advance(1)
	_check_live_instant(view, f, "wind-up", "windup")
	f.advance(int(f.fighters["left"]["phase_end"]) - f.clock)
	_check_live_instant(view, f, "active", "active")
	f.advance(int(f.fighters["left"]["phase_end"]) - f.clock)
	_check_live_instant(view, f, "recovery", "recovery")


func _test_live_stamina_once(config: Dictionary) -> void:
	var f := _table_fight(7)
	var cost := FightClock.move_cost(config, "m1")
	var before := int(f.fighters["left"]["stamina"])
	var started: Dictionary = f.begin_move("left", "table:m1")
	if not bool(started.get("ok", false)):
		_fail("the live stamina test move did not start: " + str(started))
		return
	var after := int(f.fighters["left"]["stamina"])
	if before - after != cost:
		_fail("the live move did not spend its stamina once at the start: %d to %d cost %d" % [before, after, cost])
	var windows: Dictionary = FightClock.windows_for(config, "move", "m1")
	var total := int(windows["windup"]) + int(windows["active"]) + int(windows["recovery"])
	for tick in range(total):
		f.advance(1)
		if int(f.fighters["left"]["stamina"]) != after:
			_fail("stamina changed again inside the move at tick " + str(tick))
			break
	if String(f.fighters["left"]["phase"]) != "idle":
		_fail("the live stamina test move did not end after recovery")
