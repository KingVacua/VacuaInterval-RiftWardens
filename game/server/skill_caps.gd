extends RefCounted
## Caps on the acts that raise a skill, kept by the server for one character.
##
## The cap counts every skill gain for one character across all skills together,
## from the fight skills, the chapter skills and the town work spot. One accepted
## act that raises at least one skill counts once. Only server-accepted acts
## count: a refused act, an out-of-turn act, an out-of-range or too-soon work
## act and anything a client claims never count.
##
## The accepted act times are saved with the character under "skill_cap" as
## {"times": [server seconds, ...]} so a reconnect, a relog or a restart does
## not reset them. The hourly cap and the daily cap use rolling windows from the
## server clock: an act older than the window drops out. Jermont can tune the
## two cap numbers here; both are the same for every character.

## The most skill-raising acts one character may earn in one rolling hour.
const HOURLY_CAP := 120
## The most skill-raising acts one character may earn in one rolling day.
const DAILY_CAP := 720
## The rolling hour window, in seconds of server time.
const HOUR_SECONDS := 3600.0
## The rolling day window, in seconds of server time.
const DAY_SECONDS := 86400.0
## The saved field on the character that holds the accepted act times.
const FIELD := "skill_cap"
## The plain line a player gets when a skill-raising act is over the cap.
const CAP_LINE := "No skill gain for now. The cap is reached."


## The saved cap state in one plain shape: {"times": [seconds, ...]} in time
## order, with at most one day of acts kept.
static func normalize(raw: Variant) -> Dictionary:
	var times: Array = []
	if typeof(raw) == TYPE_DICTIONARY:
		var list: Variant = (raw as Dictionary).get("times", [])
		if typeof(list) == TYPE_ARRAY:
			for value: Variant in list:
				if typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_INT:
					times.append(float(value))
	times.sort()
	if times.size() > DAILY_CAP:
		times = times.slice(times.size() - DAILY_CAP)
	return {"times": times}


## The cap state of one saved character.
static func state_of(holder: Dictionary) -> Dictionary:
	return normalize(holder.get(FIELD, {}))


## Writes the cap state back into a saved character.
static func commit(character: Dictionary, state: Variant) -> void:
	character[FIELD] = normalize(state)


static func _prune(state: Dictionary, now: float) -> Array:
	var kept: Array = []
	for value: Variant in state.get("times", []):
		var at := float(value)
		if now - at < DAY_SECONDS:
			kept.append(at)
	state["times"] = kept
	return kept


## The acts in the rolling hour ending at `now`.
static func hourly_used(state: Dictionary, now: float) -> int:
	var times := _prune(state, now)
	var count := 0
	for value: Variant in times:
		if now - float(value) < HOUR_SECONDS:
			count += 1
	return count


## The acts in the rolling day ending at `now`.
static func daily_used(state: Dictionary, now: float) -> int:
	return _prune(state, now).size()


## True when the next skill-raising act at `now` would be over the hourly cap
## or the daily cap. The state is pruned to the day window.
static func at_cap(state: Dictionary, now: float) -> bool:
	var times := _prune(state, now)
	if times.size() >= DAILY_CAP:
		return true
	var count := 0
	for value: Variant in times:
		if now - float(value) < HOUR_SECONDS:
			count += 1
	return count >= HOURLY_CAP


## Records one accepted skill-raising act at `now`. The caller checks `at_cap`.
static func record(state: Dictionary, now: float) -> void:
	var times := _prune(state, now)
	times.append(now)
	state["times"] = times


## True and records the act when the character is under both caps; false when a
## cap is reached and nothing is recorded.
static func try_use(state: Dictionary, now: float) -> bool:
	if at_cap(state, now):
		return false
	record(state, now)
	return true
