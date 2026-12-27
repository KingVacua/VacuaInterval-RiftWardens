extends RefCounted
## Skill tiers: five named tiers for every skill, with a large gap between them.
##
## Every number and name lives in rpg/skill_tiers.json. A character keeps its
## own tier state under "skill_tiers" as
## {"<id>": {"tier": 1, "progress": 12.5, "proof": [{"event": "...", "action_tier": 2}]}}.
## Each accepted use adds a small percent; the gain falls off when the action
## is easy for the player. A tier rises only when the progress gap is full and
## the server has recorded proof in play. This module has no nodes and no
## randomness, so the server and the headless checks share one rule.

const PATH := "res://rpg/skill_tiers.json"
const FIELD := "skill_tiers"
const MAX_TIER := 5
const MAX_PROOF_ROWS := 64

static var _cache: Dictionary = {}


static func load_config(path := PATH) -> Dictionary:
	if path == PATH and not _cache.is_empty():
		return _cache.duplicate(true)
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		return {}
	var data: Variant = JSON.parse_string(text)
	if typeof(data) != TYPE_DICTIONARY:
		return {}
	if path == PATH:
		_cache = (data as Dictionary).duplicate(true)
	return data


static func _cfg(config: Variant) -> Dictionary:
	if typeof(config) == TYPE_DICTIONARY and not (config as Dictionary).is_empty():
		return config
	return load_config()


static func tier_names(config := {}) -> Array:
	var raw: Variant = _cfg(config).get("tier_names", [])
	if typeof(raw) != TYPE_ARRAY:
		return []
	return (raw as Array).duplicate()


static func skill_ids(config := {}) -> Array:
	var raw: Variant = _cfg(config).get("skills", {})
	if typeof(raw) != TYPE_DICTIONARY:
		return []
	return (raw as Dictionary).keys()


static func skill_def(id: String, config := {}) -> Dictionary:
	var raw: Variant = _cfg(config).get("skills", {})
	if typeof(raw) != TYPE_DICTIONARY:
		return {}
	var row: Variant = (raw as Dictionary).get(id, {})
	return row if typeof(row) == TYPE_DICTIONARY else {}


static func skill_name(id: String, config := {}) -> String:
	return String(skill_def(id, config).get("name", id))


static func track_id(id: String, config := {}) -> String:
	return String(skill_def(id, config).get("track", "chapter"))


static func track_def(id: String, config := {}) -> Dictionary:
	var cfg := _cfg(config)
	var tracks: Variant = cfg.get("tracks", {})
	if typeof(tracks) != TYPE_DICTIONARY:
		return {}
	var row: Variant = (tracks as Dictionary).get(track_id(id, cfg), {})
	return row if typeof(row) == TYPE_DICTIONARY else {}


static func combat_def(config := {}) -> Dictionary:
	var raw: Variant = _cfg(config).get("combat", {})
	return raw if typeof(raw) == TYPE_DICTIONARY else {}


static func strong_enemy(config := {}) -> Dictionary:
	var raw: Variant = _cfg(config).get("strong_enemy", {})
	return raw if typeof(raw) == TYPE_DICTIONARY else {}


static func gap_for(tier: int, track: Dictionary) -> float:
	var raw: Variant = track.get("tier_gap_percent", [])
	if typeof(raw) != TYPE_ARRAY:
		return 0.0
	var gaps: Array = raw
	var index := clampi(tier - 1, 0, maxi(0, gaps.size() - 1))
	if gaps.is_empty():
		return 0.0
	return maxf(1.0, float(gaps[index]))


static func tier_gap_sum(id: String, config := {}) -> float:
	var track := track_def(id, config)
	var total := 0.0
	for tier: int in range(1, MAX_TIER):
		total += gap_for(tier, track)
	return total


static func _clean_row(raw: Variant) -> Dictionary:
	var tier := 1
	var progress := 0.0
	var proof: Array = []
	if typeof(raw) == TYPE_DICTIONARY:
		var row: Dictionary = raw
		tier = clampi(int(row.get("tier", 1)), 1, MAX_TIER)
		progress = maxf(0.0, float(row.get("progress", 0.0)))
		var raw_proof: Variant = row.get("proof", [])
		if typeof(raw_proof) == TYPE_ARRAY:
			for item: Variant in raw_proof:
				if typeof(item) != TYPE_DICTIONARY:
					continue
				var entry: Dictionary = item
				var event := String(entry.get("event", ""))
				if event.is_empty():
					continue
				proof.append(
					{
						"event": event,
						"action_tier": clampi(int(entry.get("action_tier", 1)), 1, MAX_TIER),
					}
				)
	if proof.size() > MAX_PROOF_ROWS:
		proof = proof.slice(proof.size() - MAX_PROOF_ROWS)
	if tier >= MAX_TIER:
		progress = 0.0
	return {"tier": tier, "progress": progress, "proof": proof}


## A clean copy of the whole tier state with one row for every known skill.
static func normalize(raw: Variant, config := {}) -> Dictionary:
	var cfg := _cfg(config)
	var out: Dictionary = {}
	var table: Dictionary = (
		raw if typeof(raw) == TYPE_DICTIONARY else {}
	)
	for id: String in skill_ids(cfg):
		out[id] = _clean_row(table.get(id, {}))
	return out


static func state_of(character: Dictionary, config := {}) -> Dictionary:
	return normalize(character.get(FIELD, {}), config)


static func commit(character: Dictionary, state: Variant, config := {}) -> void:
	character[FIELD] = normalize(state, config)


static func tier_of(character: Dictionary, id: String, config := {}) -> int:
	var cfg := _cfg(config)
	if not skill_def(id, cfg).is_empty():
		return int(_clean_row(state_of(character, cfg).get(id, {})).get("tier", 1))
	return 1


static func _row_of(state: Dictionary, id: String) -> Dictionary:
	var raw: Variant = state.get(id, {})
	return _clean_row(raw)


static func raw_progress(character: Dictionary, id: String, config := {}) -> float:
	var cfg := _cfg(config)
	return float(_row_of(state_of(character, cfg), id).get("progress", 0.0))


## The share of the current tier gap filled, from 0 to 100.
static func progress_percent(character: Dictionary, id: String, config := {}) -> float:
	var cfg := _cfg(config)
	var row := _row_of(state_of(character, cfg), id)
	var tier := int(row.get("tier", 1))
	if tier >= MAX_TIER:
		return 100.0
	var gap := gap_for(tier, track_def(id, cfg))
	if gap <= 0.0:
		return 0.0
	return clampf(float(row.get("progress", 0.0)) / gap * 100.0, 0.0, 100.0)


## Whole steps inside the current tier, from 0 up to the data cap. Mastery is
## always at the top step.
static func within_steps(character: Dictionary, id: String, config := {}) -> int:
	var cfg := _cfg(config)
	var c := combat_def(cfg)
	var max_steps := maxi(0, int(c.get("within_max_steps", 0)))
	var step_percent := maxf(1.0, float(c.get("within_step_percent", 25.0)))
	if tier_of(character, id, cfg) >= MAX_TIER:
		return max_steps
	return clampi(int(floor(progress_percent(character, id, cfg) / step_percent)), 0, max_steps)


static func proof_requirements(id: String, tier: int, config := {}) -> Array:
	var cfg := _cfg(config)
	var cfg_proof: Variant = cfg.get("proof", {})
	if typeof(cfg_proof) != TYPE_DICTIONARY or tier < 2 or tier > MAX_TIER:
		return []
	var proof_table: Dictionary = cfg_proof
	var key := String(skill_def(id, cfg).get("proof", track_id(id, cfg)))
	var raw: Variant = proof_table.get(key, [])
	if typeof(raw) != TYPE_ARRAY:
		return []
	var rows: Array = raw
	var index := tier - 2
	if index < 0 or index >= rows.size():
		return []
	var req: Variant = rows[index]
	if typeof(req) != TYPE_DICTIONARY:
		return []
	return [req]


static func _req_events(req: Dictionary) -> Array:
	if typeof(req.get("events", null)) == TYPE_ARRAY:
		return req["events"]
	var one := String(req.get("event", ""))
	return [one] if not one.is_empty() else []


static func _matching_proof(row: Dictionary, req: Dictionary) -> int:
	var events := _req_events(req)
	if events.is_empty():
		return 0
	var need_tier := maxi(1, int(req.get("min_action_tier", 1)))
	var have := 0
	for raw: Variant in row.get("proof", []):
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var item: Dictionary = raw
		if not events.has(String(item.get("event", ""))):
			continue
		if int(item.get("action_tier", 1)) < need_tier:
			continue
		have += 1
	return have


## Proof status for the next tier of one skill.
static func proof_status(character: Dictionary, id: String, config := {}) -> Dictionary:
	var cfg := _cfg(config)
	var row := _row_of(state_of(character, cfg), id)
	var tier := int(row.get("tier", 1))
	if tier >= MAX_TIER:
		return {"met": true, "have": 0, "required": 0, "line": "", "events": []}
	var reqs := proof_requirements(id, tier + 1, cfg)
	if reqs.is_empty():
		return {"met": false, "have": 0, "required": 1, "line": "PLACEHOLDER: Proof is not set.", "events": []}
	var req: Dictionary = reqs[0]
	var need := maxi(1, int(req.get("count", 1)))
	var have := mini(need, _matching_proof(row, req))
	return {
		"met": have >= need,
		"have": have,
		"required": need,
		"line": String(req.get("line", "")),
		"events": _req_events(req),
	}


static func _try_rise(character: Dictionary, id: String, config := {}) -> Dictionary:
	var cfg := _cfg(config)
	var state := state_of(character, cfg)
	var row := _row_of(state, id)
	var tier := int(row.get("tier", 1))
	var from_tier := tier
	var rose := false
	var awaiting := false
	var progress := float(row.get("progress", 0.0))
	while tier < MAX_TIER:
		var gap := gap_for(tier, track_def(id, cfg))
		if progress < gap:
			break
		var reqs := proof_requirements(id, tier + 1, cfg)
		var proof_met := false
		if not reqs.is_empty():
			var req: Dictionary = reqs[0]
			var need := maxi(1, int(req.get("count", 1)))
			proof_met = _matching_proof(row, req) >= need
		if not proof_met:
			progress = gap
			awaiting = true
			break
		progress -= gap
		tier += 1
		rose = true
	if tier >= MAX_TIER:
		tier = MAX_TIER
		progress = 0.0
		awaiting = false
	row["tier"] = tier
	row["progress"] = round(progress * 10000.0) / 10000.0
	state[id] = row
	character[FIELD] = state
	var line := ""
	if rose:
		line = (
			String(_cfg(cfg).get("lines", {}).get("tier_up", "PLACEHOLDER: %s: %s is now %s (tier %d)."))
			% [skill_name(id, cfg), skill_name(id, cfg), tier_name(tier, cfg), tier]
		)
	elif awaiting:
		var reqs_now := proof_requirements(id, tier + 1, cfg)
		var req_line := ""
		if not reqs_now.is_empty():
			req_line = String((reqs_now[0] as Dictionary).get("line", ""))
		line = (
			String(_cfg(cfg).get("lines", {}).get("tier_ready", "PLACEHOLDER: %s is ready for %s, but still needs proof in play."))
			% [skill_name(id, cfg), tier_name(tier + 1, cfg)]
		)
		if not req_line.is_empty():
			line += " " + req_line
	return {
		"ok": true,
		"changed": rose or awaiting,
		"rose": rose,
		"from": from_tier,
		"tier": tier,
		"awaiting_proof": awaiting,
		"line": line,
	}


static func tier_name(tier: int, config := {}) -> String:
	var names := tier_names(config)
	var index := clampi(tier - 1, 0, maxi(0, names.size() - 1))
	if names.is_empty():
		return "PLACEHOLDER: Basic Usage"
	return String(names[index])


## One accepted practice. The server calls this only for an accepted act.
## context carries "action_tier" (1 to 5), the difficulty of the act.
static func practice(
	character: Dictionary, id: String, context := {}, config := {}
) -> Dictionary:
	var cfg := _cfg(config)
	if skill_def(id, cfg).is_empty():
		return {"ok": false, "changed": false, "rose": false, "line": ""}
	var state := state_of(character, cfg)
	var row := _row_of(state, id)
	var before_tier := int(row.get("tier", 1))
	var before_progress := float(row.get("progress", 0.0))
	if before_tier >= MAX_TIER:
		return {
			"ok": true,
			"changed": false,
			"rose": false,
			"tier": before_tier,
			"progress_percent": 100.0,
			"applied_percent": 0.0,
			"awaiting_proof": false,
			"line": "",
		}
	var track := track_def(id, cfg)
	var base := maxf(0.0, float(track.get("base_gain_percent", 0.5)))
	var decay := clampf(float(track.get("below_tier_decay", 0.5)), 0.01, 1.0)
	var above := maxf(1.0, float(track.get("above_tier_bonus", 1.25)))
	var min_gain := maxf(0.0, float(track.get("min_gain_percent", 0.05)))
	var action_tier := clampi(int(context.get("action_tier", 1)), 1, MAX_TIER)
	var diff := before_tier - action_tier
	var gain := base
	if diff > 0:
		gain *= pow(decay, float(diff))
	elif diff < 0:
		gain *= pow(above, float(-diff))
	gain = maxf(min_gain, gain)
	gain = round(gain * 100.0) / 100.0
	row["progress"] = float(row.get("progress", 0.0)) + gain
	state[id] = row
	character[FIELD] = state
	var tried := _try_rise(character, id, cfg)
	var after_state := state_of(character, cfg)
	var after_row := _row_of(after_state, id)
	var after_tier := int(after_row.get("tier", 1))
	var changed := after_tier != before_tier or not is_equal_approx(float(after_row.get("progress", 0.0)), before_progress)
	return {
		"ok": true,
		"changed": changed,
		"rose": bool(tried.get("rose", false)),
		"from": before_tier,
		"tier": after_tier,
		"applied_percent": gain,
		"progress_percent": progress_percent(character, id, cfg),
		"awaiting_proof": bool(tried.get("awaiting_proof", false)),
		"line": String(tried.get("line", "")),
	}


## One proof event from an accepted act. The server names the event; the data
## file says which events and difficulty satisfy each tier.
static func note_proof(
	character: Dictionary, id: String, event: String, context := {}, config := {}
) -> Dictionary:
	var cfg := _cfg(config)
	if skill_def(id, cfg).is_empty() or event.is_empty():
		return {"ok": false, "changed": false, "rose": false, "line": ""}
	var state := state_of(character, cfg)
	var row := _row_of(state, id)
	var before_tier := int(row.get("tier", 1))
	if before_tier >= MAX_TIER:
		return {"ok": true, "changed": false, "rose": false, "line": ""}
	var action_tier := clampi(int(context.get("action_tier", 1)), 1, MAX_TIER)
	var reqs := proof_requirements(id, before_tier + 1, cfg)
	var matches := false
	for raw: Variant in reqs:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var req: Dictionary = raw
		if not _req_events(req).has(event):
			continue
		if action_tier < maxi(1, int(req.get("min_action_tier", 1))):
			continue
		matches = true
	var proof: Array = row.get("proof", [])
	if matches or proof.is_empty():
		proof.append({"event": event, "action_tier": action_tier})
		if proof.size() > MAX_PROOF_ROWS:
			proof = proof.slice(proof.size() - MAX_PROOF_ROWS)
	row["proof"] = proof
	state[id] = row
	character[FIELD] = state
	var tried := _try_rise(character, id, cfg)
	return {
		"ok": true,
		"changed": matches or bool(tried.get("changed", false)),
		"accepted": matches,
		"rose": bool(tried.get("rose", false)),
		"tier": int(tried.get("tier", before_tier)),
		"line": String(tried.get("line", "")),
	}


static func check_bonus(character: Dictionary, id: String, config := {}) -> int:
	var cfg := _cfg(config)
	var track := track_def(id, cfg)
	var tier := tier_of(character, id, cfg)
	var raw: Variant = track.get("check_bonus_by_tier", [])
	if typeof(raw) != TYPE_ARRAY or (raw as Array).is_empty():
		return 0
	var rows: Array = raw
	var base := int(rows[clampi(tier - 1, 0, rows.size() - 1)])
	var every := maxf(1.0, float(track.get("within_check_every_percent", 25.0)))
	var within := 0
	if tier < MAX_TIER:
		within = int(floor(progress_percent(character, id, cfg) / every))
	return maxi(0, base + within)


static func _arr(cfg: Dictionary, key: String, tier: int) -> int:
	var raw: Variant = cfg.get(key, [])
	if typeof(raw) != TYPE_ARRAY or (raw as Array).is_empty():
		return 0
	var rows: Array = raw
	return int(rows[clampi(tier - 1, 0, rows.size() - 1)])


## The whole fight growth of one character from its tiers and inside-tier
## progress. Fluidity, speed, accuracy, difficulty and uniqueness each move a
## little inside a tier and jump at a tier rise.
static func combat_growth(character: Dictionary, config := {}) -> Dictionary:
	var cfg := _cfg(config)
	var c := combat_def(cfg)
	var s_tier := tier_of(character, "striking", cfg)
	var g_tier := tier_of(character, "guarding", cfg)
	var e_tier := tier_of(character, "enduring", cfg)
	var s_steps := within_steps(character, "striking", cfg)
	var g_steps := within_steps(character, "guarding", cfg)
	var e_steps := within_steps(character, "enduring", cfg)
	var every := maxi(1, int(c.get("within_damage_every_steps", 3)))
	var max_steps := maxi(1, int(c.get("within_max_steps", 3)))
	var damage_bonus := _arr(c, "damage_bonus_by_tier", s_tier)
	if s_steps >= max_steps and every > 0:
		damage_bonus += 1
	var health_bonus := _arr(c, "health_by_tier", e_tier)
	if e_steps >= max_steps:
		health_bonus += 1
	return {
		"striking_tier": s_tier,
		"guarding_tier": g_tier,
		"enduring_tier": e_tier,
		"damage_bonus": maxi(0, damage_bonus),
		"hit_bonus": maxi(0, _arr(c, "hit_by_tier", s_tier) + s_steps * int(c.get("within_hit_per_step", 1))),
		"guard_bonus": maxi(0, _arr(c, "guard_by_tier", g_tier) + g_steps * int(c.get("within_guard_per_step", 1))),
		"health_bonus": maxi(0, health_bonus),
		"windup_cut": maxi(0, _arr(c, "windup_cut_by_tier", s_tier)),
		"recovery_cut": maxi(0, _arr(c, "recovery_cut_by_tier", s_tier)),
		"miss_cut": maxi(0, _arr(c, "miss_cut_by_tier", s_tier)),
		"stamina_cut": maxi(0, _arr(c, "stamina_cut_by_tier", s_tier)),
		"poise_cut": maxi(0, _arr(c, "poise_cut_by_tier", s_tier)),
		"repeat_relief": clampi(
			_arr(c, "repeat_relief_by_tier", s_tier) + s_steps * int(c.get("within_repeat_relief_per_step", 5)),
			0,
			80
		),
		"read_chance_bonus": maxi(
			0, _arr(c, "read_chance_by_tier", g_tier) + g_steps * int(c.get("within_read_chance_per_step", 1))
		),
		"read_edge_bonus": maxi(
			0, _arr(c, "read_edge_by_tier", g_tier) + g_steps * int(c.get("within_read_edge_per_step", 1))
		),
	}


static func capability_lines(character: Dictionary, id: String, config := {}) -> Dictionary:
	var cfg := _cfg(config)
	var def := skill_def(id, cfg)
	var unlocks: Array = def.get("unlocks", []) if typeof(def.get("unlocks", [])) == TYPE_ARRAY else []
	var tier := tier_of(character, id, cfg)
	var unlocked: Array = []
	for index in mini(tier - 1, unlocks.size()):
		unlocked.append(String(unlocks[index]))
	var next := ""
	if tier < MAX_TIER and tier - 1 < unlocks.size():
		next = String(unlocks[tier - 1])
	return {"unlocked": unlocked, "next": next}


## One plain line for the skills panel: tier by name and progress to the next.
static func tier_line(character: Dictionary, id: String, config := {}, detail := "") -> String:
	var cfg := _cfg(config)
	var name := skill_name(id, cfg)
	var tier := tier_of(character, id, cfg)
	var tier_label := tier_name(tier, cfg)
	var tail := detail
	if tier >= MAX_TIER:
		var top := "%s: %s, top tier" % [name, tier_label]
		if not tail.is_empty():
			top += " (" + tail + ")"
		return top
	var pct := int(floor(progress_percent(character, id, cfg) + 0.0001))
	var next_name := tier_name(tier + 1, cfg)
	var line := "%s: %s, %d%% to %s" % [name, tier_label, pct, next_name]
	var status := proof_status(character, id, cfg)
	if pct >= 100 and not bool(status.get("met", false)):
		line += ", proof needed"
	if not tail.is_empty():
		line += " (" + tail + ")"
	return line
