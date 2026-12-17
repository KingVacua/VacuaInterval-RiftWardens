extends RefCounted
## Server-owned town work spot and work cooldown.
##
## One work spot sits on a free town tile near the shop. The tile is in
## `WORK_TILE`; Jermont can move it by changing that one line. A character can
## work when its tile is within the same reach as trade (4 tiles, the sum of
## the x and y gaps). One work act raises one existing skill from
## game/rpg/skills.json by one use through the same skill use and cap rules as
## chapters and fights. The hourly and daily caps live in skill_caps.gd and use
## the same rolling server clock. The last work time is saved with the
## character under `work` as {"last": server seconds}, so a reconnect, a relog
## and a restart keep the short wait between work acts.

## Free pavement tile one step west of the shop at 27, 13.
const WORK_TILE := Vector2i(26, 13)
const WORK_DISTANCE := 4
const NO_WORK_LINE := "no work here"
const TOO_SOON_LINE := "you need to wait before working again"
## The short wait before the next work act, in seconds of server time.
const WORK_COOLDOWN_SECONDS := 3.0
## The existing skill this work raises, from game/rpg/skills.json.
const SKILL_ID := "repair"
## The saved field on the character document that holds the work state.
const FIELD := "work"
const LINE_PREFIX := "you work for a while: "
const LINE_SUFFIX := " use +1"


## The saved work state in one plain shape: {"last": server seconds}, or {}.
static func normalize(raw: Variant) -> Dictionary:
	if typeof(raw) != TYPE_DICTIONARY:
		return {}
	var value: Variant = (raw as Dictionary).get("last", null)
	if typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_INT:
		return {"last": float(value)}
	return {}


## The last work time in seconds, or -1.0 when the character has not worked.
static func last_of(state: Variant) -> float:
	var clean := normalize(state)
	if not clean.has("last"):
		return -1.0
	return float(clean["last"])


## The work state saved after one work act at `now`.
static func with_last(now: float) -> Dictionary:
	return {"last": float(now)}


## The plain line for one work act that gains a skill use.
static func work_line(skill_name: String) -> String:
	return LINE_PREFIX + skill_name + LINE_SUFFIX
