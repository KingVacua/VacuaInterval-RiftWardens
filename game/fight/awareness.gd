extends RefCounted
## Awareness defense: evade and block come from what the character reads, never
## from a button. The server calls `read` with the defender's state, the
## attacker's state, the surroundings and one chance roll. The pure result is
## slip, catch, half-catch or take, with plain reasons for the log.
##
## Every number, word and line lives in fight/awareness.json so Jermont can tune
## it. This module has no nodes and no randomness, so the server and the
## headless checks share one rule.

const PATH := "res://fight/awareness.json"
const OUTCOME_ORDER := ["slip", "catch", "half", "take"]
const MAX_SKILL_STEP := 4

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


static func defending_skill(attack_skill: String, config := {}) -> String:
	var cfg := _cfg(config)
	var table: Variant = cfg.get("defending_for_attack", {})
	if typeof(table) == TYPE_DICTIONARY:
		var rows: Dictionary = table
		var found := String(rows.get(attack_skill, rows.get("default", "guarding")))
		if not found.is_empty():
			return found
	return "guarding"


static func _text(group: Variant, key: String, fallback: String) -> String:
	if typeof(group) == TYPE_DICTIONARY:
		return String((group as Dictionary).get(key, fallback))
	return fallback


static func _add(
	reasons: Array, kind: String, text: String, points: int
) -> void:
	if points == 0:
		return
	reasons.append({"kind": kind, "text": text, "points": points})


static func _bounded_level(value: Variant) -> int:
	var level := int(value)
	return clampi(level, 1, 1 + MAX_SKILL_STEP)


static func _outcome_row(cfg: Dictionary, outcome: String) -> Dictionary:
	var outcomes: Variant = cfg.get("outcomes", {})
	if typeof(outcomes) != TYPE_DICTIONARY:
		return {}
	var row: Variant = (outcomes as Dictionary).get(outcome, {})
	return row if typeof(row) == TYPE_DICTIONARY else {}


## One read. `defender_state` carries balance, wits, combat_level, defend_level,
## defend_tier and notice_tier. `attacker_state` carries skill_level and
## tier_strength. `env_state` carries weather, light, footing, space, cover,
## walls, distance and timing. `roll` is the server chance roll from 1 to 100.
static func read(
	defender_state: Dictionary,
	attacker_state: Dictionary,
	env_state: Dictionary,
	roll: int,
	config := {}
) -> Dictionary:
	var cfg := _cfg(config)
	if cfg.is_empty():
		return {}
	var weights: Dictionary = cfg.get("weights", {})
	var words: Dictionary = cfg.get("words", {})
	var reasons: Array = []
	var score := int(cfg.get("base_score", 0))
	var env: Dictionary = env_state
	var space := String(env.get("space", "open_road"))
	if space == "open_road":
		var open_points := int(weights.get("open_ground", 0))
		score += open_points
		_add(reasons, "surroundings", String(words.get("open_ground", "open ground")), open_points)
	elif space == "cornered":
		var corner_points := int(weights.get("cornered", 0))
		score += corner_points
		_add(reasons, "surroundings", String(words.get("cornered", "cornered")), corner_points)
	var cover := maxi(0, int(env.get("cover", 0)))
	if cover > 0:
		var cover_points := mini(
			int(weights.get("cover_max", 0)), cover * int(weights.get("cover_each", 0))
		)
		score += cover_points
		_add(reasons, "cover", String(words.get("cover", "cover")), cover_points)
	var walls := maxi(0, int(env.get("walls", 0)))
	if walls > 0:
		var wall_points := walls * int(weights.get("wall_each", 0))
		score += wall_points
		_add(reasons, "wall", String(words.get("wall", "wall")), wall_points)
	var weather_key := String(env.get("weather", "clear"))
	var weather_points := int(
		(weights.get("weather", {}) as Dictionary).get(weather_key, 0)
		if typeof(weights.get("weather", {})) == TYPE_DICTIONARY
		else 0
	)
	score += weather_points
	_add(
		reasons,
		"weather",
		_text(words.get("weather", {}), weather_key, weather_key),
		weather_points
	)
	var light_key := String(env.get("light", "day"))
	var light_points := int(
		(weights.get("light", {}) as Dictionary).get(light_key, 0)
		if typeof(weights.get("light", {})) == TYPE_DICTIONARY
		else 0
	)
	score += light_points
	_add(
		reasons,
		"light",
		_text(words.get("light", {}), light_key, light_key),
		light_points
	)
	var footing_key := String(env.get("footing", "dry"))
	var footing_points := int(
		(weights.get("footing", {}) as Dictionary).get(footing_key, 0)
		if typeof(weights.get("footing", {})) == TYPE_DICTIONARY
		else 0
	)
	score += footing_points
	_add(
		reasons,
		"footing",
		_text(words.get("footing", {}), footing_key, footing_key),
		footing_points
	)
	var balance_diff := int(defender_state.get("balance", 0)) - int(
		weights.get("balance_center", 0)
	)
	var balance_points := balance_diff * int(weights.get("balance_point", 0))
	if balance_points != 0:
		score += balance_points
		_add(
			reasons,
			"balance",
			String(
				words.get(
					"balance_high" if balance_points > 0 else "balance_low",
					"balance"
				)
			),
			balance_points
		)
	var distance_key := String(env.get("distance", "near"))
	var distance_points := int(
		(weights.get("distance", {}) as Dictionary).get(distance_key, 0)
		if typeof(weights.get("distance", {})) == TYPE_DICTIONARY
		else 0
	)
	score += distance_points
	if distance_points != 0:
		_add(
			reasons,
			"distance",
			String(
				words.get(
					"distance_good" if distance_points > 0 else "distance_bad",
					"distance"
				)
			),
			distance_points
		)
	var timing_key := String(env.get("timing", "idle"))
	var timing_points := int(
		(weights.get("timing", {}) as Dictionary).get(timing_key, 0)
		if typeof(weights.get("timing", {})) == TYPE_DICTIONARY
		else 0
	)
	score += timing_points
	if timing_points != 0:
		_add(
			reasons,
			"timing",
			String(
				words.get("timing_good" if timing_points > 0 else "timing_bad", "timing")
			),
			timing_points
		)
	var wits_points := maxi(0, int(defender_state.get("wits", 0))) * int(
		weights.get("wits_point", 0)
	)
	var combat_points := (
		_bounded_level(defender_state.get("combat_level", 1)) - 1
	) * int(weights.get("combat_skill_point", 0))
	var notice_points := (
		_bounded_level(defender_state.get("notice_tier", 1)) - 1
	) * int(weights.get("notice_tier_point", 0))
	var knowledge_points := wits_points + combat_points + notice_points
	score += knowledge_points
	if knowledge_points != 0:
		_add(
			reasons,
			"knowledge",
			String(words.get("knowledge", "combat knowledge")),
			knowledge_points
		)
	var defend_points := (
		_bounded_level(defender_state.get("defend_level", 1)) - 1
	) * int(weights.get("defend_level_point", 0)) + (
		_bounded_level(defender_state.get("defend_tier", 1)) - 1
	) * int(weights.get("defend_tier_point", 0))
	score += defend_points
	if defend_points != 0:
		_add(
			reasons,
			"defend",
			String(words.get("defend", "defending skill")),
			defend_points
		)
	var attacker_points := (
		_bounded_level(attacker_state.get("skill_level", 1)) - 1
	) * int(weights.get("attacker_skill_point", 0)) + (
		_bounded_level(attacker_state.get("tier_strength", 1)) - 1
	) * int(weights.get("attacker_tier_point", 0))
	score += attacker_points
	if attacker_points != 0:
		_add(
			reasons,
			"attacker",
			String(words.get("attacker", "attacker skill")),
			attacker_points
		)
	var chance := clampi(
		score,
		int(cfg.get("min_chance", 5)),
		maxi(int(cfg.get("min_chance", 5)), int(cfg.get("max_chance", 100)))
	)
	var chance_roll := clampi(roll, 1, 100)
	var margin := chance - chance_roll
	var outcome := "take"
	for key: String in OUTCOME_ORDER:
		var row := _outcome_row(cfg, key)
		if row.is_empty():
			continue
		if margin >= int(row.get("margin", -9999)):
			outcome = key
			break
	var helped: Array = []
	var hurt: Array = []
	for raw: Variant in reasons:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = raw
		var points := int(entry.get("points", 0))
		var text := String(entry.get("text", ""))
		if points > 0:
			helped.append("%s %s" % [text, _signed(points)])
		elif points < 0:
			hurt.append("%s %s" % [text, _signed(points)])
	var lines: Variant = cfg.get("lines", {})
	var line_map: Dictionary = lines if typeof(lines) == TYPE_DICTIONARY else {}
	var helped_text := (
		", ".join(PackedStringArray(helped))
		if not helped.is_empty()
		else String(line_map.get("no_help", "nothing helped"))
	)
	var hurt_text := (
		", ".join(PackedStringArray(hurt))
		if not hurt.is_empty()
		else String(line_map.get("no_hurt", "nothing hurt"))
	)
	var reason_line := (
		String(line_map.get("reason", "PLACEHOLDER: Read %d%% (roll %d). Helped: %s. Hurt: %s."))
		% [chance, chance_roll, helped_text, hurt_text]
	)
	var picked := _outcome_row(cfg, outcome)
	return {
		"ok": true,
		"score": score,
		"chance": chance,
		"roll": chance_roll,
		"margin": margin,
		"outcome": outcome,
		"damage_percent": int(picked.get("damage_percent", 100)),
		"poise_percent": int(picked.get("poise_percent", 100)),
		"min_damage": int(picked.get("min_damage", 0)),
		"min_poise": int(picked.get("min_poise", 0)),
		"reasons": reasons,
		"helped": helped,
		"hurt": hurt,
		"reason_line": reason_line,
	}


static func _signed(value: int) -> String:
	if value > 0:
		return "+" + str(value)
	return str(value)


## One plain line for the log with the result in words and the reasons.
static func outcome_line(
	cfg: Dictionary,
	outcome: String,
	defender_is_you: bool,
	defender_name: String,
	attacker_name: String,
	move_label: String,
	reason_line: String
) -> String:
	var lines: Variant = cfg.get("lines", {})
	var line_map: Dictionary = lines if typeof(lines) == TYPE_DICTIONARY else {}
	var key := outcome + ("_you" if defender_is_you else "_other")
	var template := String(
		line_map.get(key, "PLACEHOLDER: You %s the blow." if defender_is_you else "PLACEHOLDER: %s %s the blow.")
	)
	var text := ""
	if defender_is_you:
		text = template % [attacker_name, move_label]
	else:
		text = template % [defender_name, attacker_name, move_label]
	if not reason_line.is_empty():
		text += " " + reason_line
	return text
