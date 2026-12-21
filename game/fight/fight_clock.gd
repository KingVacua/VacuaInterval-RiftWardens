extends RefCounted
## The move clock: wind-up, active and recovery windows plus stamina.
## Rule: low stamina lowers the chance to land and the chance to block.
##
## All durations, the stamina pool, the move cost and the factor numbers come
## from game/fight/move_windows.json. Those numbers are placeholders until
## Jermont sets the final numbers. The clock is pure and deterministic: the
## same clock and the same stamina always give the same factor. `step` takes
## one delta and moves a move through idle, wind-up, active and recovery;
## finishing recovery ends the move and returns the state to idle.

const WINDOWS_PATH := "res://fight/move_windows.json"
const PHASES := ["idle", "windup", "active", "recovery"]
const MOVE_IDS := ["m1", "m2", "m3", "m4", "m5", "m6", "m7", "m8", "m9", "m10"]
const WINDOW_KEYS := ["windup", "active", "recovery"]
const MIN_PERCENT := 5
const MAX_PERCENT := 95


## Reads the move windows file. Returns {} when the file is missing or broken.
static func load_config(path := WINDOWS_PATH) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		return {}
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	return parsed


## Plain checks for the move windows file. Empty means the file is good.
static func validate(config: Dictionary) -> Array:
	var out: Array = []
	if config.is_empty():
		out.append("move windows are missing or invalid")
		return out
	if not String(config.get("note", "")).strip_edges().begins_with("PLACEHOLDER:"):
		out.append("move windows note is not marked PLACEHOLDER:")
	if int(config.get("stamina_pool", 0)) <= 0:
		out.append("move windows stamina pool is not positive")
	if not config.has("move_stamina_cost") or int(config.get("move_stamina_cost", -1)) < 0:
		out.append("move windows move stamina cost is not a whole number of zero or more")
	var phase_factors: Variant = config.get("phase_factors", null)
	if typeof(phase_factors) != TYPE_DICTIONARY:
		out.append("move windows has no phase factors")
	else:
		for phase: String in PHASES:
			if not (phase_factors as Dictionary).has(phase):
				out.append("move windows has no factor for phase " + phase)
	var moves: Variant = config.get("moves", null)
	if typeof(moves) != TYPE_DICTIONARY:
		out.append("move windows has no moves table")
	else:
		for mid: String in MOVE_IDS:
			if not (moves as Dictionary).has(mid):
				out.append("move windows has no window for move " + mid)
				continue
			var raw_row: Variant = (moves as Dictionary).get(mid, {})
			if typeof(raw_row) != TYPE_DICTIONARY:
				out.append("move windows row for " + mid + " is not a table")
				continue
			for key: String in WINDOW_KEYS:
				if int((raw_row as Dictionary).get(key, 0)) <= 0:
					out.append("move windows " + mid + " " + key + " is not positive")
	var default_row: Variant = config.get("default", null)
	if typeof(default_row) != TYPE_DICTIONARY:
		out.append("move windows has no default window")
	else:
		for key: String in WINDOW_KEYS:
			if int((default_row as Dictionary).get(key, 0)) <= 0:
				out.append("move windows default " + key + " is not positive")
	return out


## The stamina pool each character starts with.
static func pool_of(config: Dictionary, fallback := 10) -> int:
	return maxi(1, int(config.get("stamina_pool", fallback)))


## The stamina one move spends at its start.
static func move_cost(config: Dictionary, move_id := "", fallback := 1) -> int:
	var costs: Variant = config.get("stamina_costs", {})
	if typeof(costs) == TYPE_DICTIONARY and (costs as Dictionary).has(move_id):
		return maxi(0, int((costs as Dictionary).get(move_id, fallback)))
	return maxi(0, int(config.get("move_stamina_cost", fallback)))


## Wind-up, active and recovery ticks for one move or category. Values come
## from the move windows file; the fallback keeps an old fight runnable.
static func windows_for(
	config: Dictionary, kind: String, id: String, fallback: Dictionary = {}
) -> Dictionary:
	var group := "moves"
	if kind == "category":
		group = "categories"
	var group_table: Variant = config.get(group, {})
	var row: Dictionary = {}
	if typeof(group_table) == TYPE_DICTIONARY:
		var raw: Variant = (group_table as Dictionary).get(id, null)
		if typeof(raw) == TYPE_DICTIONARY:
			row = raw
	var defaults: Variant = config.get("default", {})
	var default_row: Dictionary = defaults if typeof(defaults) == TYPE_DICTIONARY else {}
	var out := {}
	for key: String in WINDOW_KEYS:
		var value := int(row.get(key, fallback.get(key, default_row.get(key, 1))))
		out[key] = maxi(1, value)
	return out


## A fresh clock state for one move at the start of its wind-up. The state
## holds the three windows, the current phase, ticks remaining and the span of
## the current phase. The window numbers come from move_windows.json.
static func start_state(windows: Dictionary) -> Dictionary:
	var windup := maxi(1, int(windows.get("windup", 1)))
	var active := maxi(1, int(windows.get("active", 1)))
	var recovery := maxi(1, int(windows.get("recovery", 1)))
	return {
		"phase": "windup",
		"remaining": windup,
		"span": windup,
		"windup": windup,
		"active": active,
		"recovery": recovery,
		"ended": false,
		"events": [],
	}


## One time step for the clock. Takes the last delta in ticks (whole and zero
## or more), moves the current move through idle, wind-up, active and recovery,
## and ends the move when recovery finishes. Pure and deterministic: the input
## state is not changed and the same delta sequence always gives the same state.
## `events` lists each phase entered during this step and `ended` is true when
## recovery finishes in this step.
static func step(config: Dictionary, state_in: Dictionary, delta: int) -> Dictionary:
	var defaults: Variant = config.get("default", {})
	var default_row: Dictionary = defaults if typeof(defaults) == TYPE_DICTIONARY else {}
	var windup := maxi(1, int(state_in.get("windup", default_row.get("windup", 1))))
	var active := maxi(1, int(state_in.get("active", default_row.get("active", 1))))
	var recovery := maxi(1, int(state_in.get("recovery", default_row.get("recovery", 1))))
	var phase := String(state_in.get("phase", "idle"))
	var phase_span := 0
	if phase != "idle":
		phase_span = maxi(1, int(state_in.get("span", _duration_for(phase, windup, active, recovery))))
	var remaining := 0
	if phase != "idle":
		remaining = mini(phase_span, maxi(0, int(state_in.get("remaining", phase_span))))
	var out := {
		"phase": phase,
		"remaining": remaining,
		"span": phase_span,
		"windup": windup,
		"active": active,
		"recovery": recovery,
		"ended": bool(state_in.get("ended", false)),
		"events": [],
	}
	var left := maxi(0, delta)
	if phase == "idle":
		out["remaining"] = 0
		out["span"] = 0
		return out
	while left > 0 and phase != "idle":
		var use := mini(left, remaining)
		remaining -= use
		left -= use
		if remaining > 0:
			break
		if phase == "windup":
			phase = "active"
			phase_span = active
			remaining = active
			(out["events"] as Array).append("active")
		elif phase == "active":
			phase = "recovery"
			phase_span = recovery
			remaining = recovery
			(out["events"] as Array).append("recovery")
		elif phase == "recovery":
			phase = "idle"
			phase_span = 0
			remaining = 0
			out["ended"] = true
			(out["events"] as Array).append("idle")
	out["phase"] = phase
	out["remaining"] = remaining
	out["span"] = phase_span
	return out


static func _duration_for(phase: String, windup: int, active: int, recovery: int) -> int:
	if phase == "windup":
		return windup
	if phase == "active":
		return active
	if phase == "recovery":
		return recovery
	return 0


## How far through its window a phase is, from 0 at the start to 1 at the end.
static func phase_progress(phase_start: int, phase_end: int, clock: int) -> float:
	var span := maxi(1, phase_end - phase_start)
	return clampf(float(clock - phase_start) / float(span), 0.0, 1.0)


## How far through the current window a clock state is, from 0 to 1.
static func state_progress(state: Dictionary) -> float:
	var phase := String(state.get("phase", "idle"))
	if phase == "idle":
		return 0.0
	var span := maxi(1, int(state.get("span", 1)))
	var remaining := clampi(int(state.get("remaining", 0)), 0, span)
	return clampf(float(span - remaining) / float(span), 0.0, 1.0)


## The time-in-window factor for one fighter. Full is 1.0. A wind-up lowers
## the chance to land, active is highest, recovery is lower and easier to
## hit, and an opponent in wind-up raises the chance to block.
static func time_factor(
	config: Dictionary, phase: String, progress := 0.0, other_phase := "idle"
) -> Dictionary:
	var hit := 1.0
	var block := 1.0
	var factors: Variant = config.get("phase_factors", null)
	if typeof(factors) == TYPE_DICTIONARY:
		var raw: Variant = (factors as Dictionary).get(phase, null)
		if typeof(raw) == TYPE_DICTIONARY:
			var row: Dictionary = raw
			var t := clampf(progress, 0.0, 1.0)
			var hit_start := float(row.get("hit_start", row.get("hit", 1.0)))
			var hit_end := float(row.get("hit_end", row.get("hit", hit_start)))
			var block_start := float(row.get("block_start", row.get("block", 1.0)))
			var block_end := float(row.get("block_end", row.get("block", block_start)))
			hit = lerpf(hit_start, hit_end, t)
			block = lerpf(block_start, block_end, t)
	var incoming: Variant = config.get("incoming_factors", null)
	if typeof(incoming) == TYPE_DICTIONARY:
		var raw_in: Variant = (incoming as Dictionary).get(other_phase, null)
		if typeof(raw_in) == TYPE_DICTIONARY:
			hit *= float((raw_in as Dictionary).get("hit", 1.0))
			block *= float((raw_in as Dictionary).get("block", 1.0))
	return {"hit": maxf(0.0, hit), "block": maxf(0.0, block)}


## The stamina factor for one fighter. Full stamina is 1.0; low stamina goes
## down to stamina_low_factor. Low stamina lowers land and block.
static func stamina_factor(config: Dictionary, stamina: int, stamina_max := -1) -> float:
	var pool := pool_of(config) if stamina_max <= 0 else maxi(1, stamina_max)
	var low := clampf(float(config.get("stamina_low_factor", 0.6)), 0.0, 1.0)
	var ratio := clampf(float(stamina) / float(pool), 0.0, 1.0)
	return lerpf(low, 1.0, ratio)
