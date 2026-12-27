extends RefCounted
## Pure odds for one move against one opponent state.
##
## Returns the two numbers the player sees: percent to land and percent to
## block. It reads only existing stats, move data and state, never rolls dice
## and has no Godot imports or preloads, so headless tests can call it directly.
##
## The state may carry a time-in-window factor (hit and block multipliers) and
## a stamina factor (one multiplier). Both at 1.0 return the same percent pair
## as before. With factors present the result stays inside 5 to 95, and
## factor_line says whether time, stamina or both moved the number.

const RING_CHOICES := ["press", "hold", "give_ground"]
const RING_BEATS := {"press": "hold", "hold": "give_ground", "give_ground": "press"}
const BAND_HIT := {"close": 10, "near": 5, "mid": -5, "far": -15}
const BAND_BLOCK := {"close": 10, "near": 5, "mid": -5, "far": -15}
const BAND_PARRY := {"close": 5, "near": 0, "mid": -10, "far": -20}
const DEFAULT_MIN_PERCENT := 0
const DEFAULT_MAX_PERCENT := 100
const FACTOR_MIN_PERCENT := 5
const FACTOR_MAX_PERCENT := 95


## Percent to land and percent to block for `move` (an action info dictionary
## from the fight engine) against `opponent` state. `attacker` is the acting
## fighter state and `state` carries the shared context (band, distance, env,
## progress bonuses, reading bonus, rules and table move definitions).
static func preview(
	move: Dictionary, attacker: Dictionary, opponent: Dictionary, state: Dictionary = {}
) -> Dictionary:
	var band_name := String(state.get("band", "close"))
	var distance := int(state.get("distance", 0))
	var env_s := _env_totals(state.get("env", {}))
	var clock_value := int(state.get("clock", 0))
	var creature_mode := bool(state.get("creature_mode", false))
	var reading_bonus := int(state.get("reading_bonus", 0))
	var tier_hit := int(state.get("tier_hit", 0))
	var tier_guard := int(state.get("tier_guard", 0))
	var unique_relief := clampi(int(state.get("unique_relief", 0)), 0, 80)
	var progress_striking := int(state.get("progress_striking", 0))
	var progress_guarding := int(state.get("progress_guarding", 0))
	var rules := _dict_or_empty(state.get("rules", {}))
	var table_defs := _dict_or_empty(state.get("table_defs", {}))
	var min_percent := int(state.get("min_percent", DEFAULT_MIN_PERCENT))
	var max_percent := maxi(min_percent, int(state.get("max_percent", DEFAULT_MAX_PERCENT)))
	var has_time_factor := state.has("time_factor")
	var has_stamina_factor := state.has("stamina_factor")
	var has_clock_factor := has_time_factor or has_stamina_factor
	var time_hit := 1.0
	var time_block := 1.0
	var raw_time: Variant = state.get("time_factor", 1.0)
	if typeof(raw_time) == TYPE_DICTIONARY:
		time_hit = float((raw_time as Dictionary).get("hit", 1.0))
		time_block = float((raw_time as Dictionary).get("block", 1.0))
	elif typeof(raw_time) == TYPE_INT or typeof(raw_time) == TYPE_FLOAT:
		time_hit = float(raw_time)
		time_block = float(raw_time)
	var stamina_factor := float(state.get("stamina_factor", 1.0))
	var floor_percent := maxi(min_percent, FACTOR_MIN_PERCENT) if has_clock_factor else min_percent
	var ceil_percent := mini(max_percent, FACTOR_MAX_PERCENT) if has_clock_factor else max_percent
	ceil_percent = maxi(floor_percent, ceil_percent)
	var move_kind := String(move.get("kind", "attack"))
	var move_dict := _dict_or_empty(move.get("move", {}))
	var skill_bonus := int(move.get("skill_bonus", -1))
	if skill_bonus < 0:
		# Old callers that still pass a level get the same bonus rule.
		var old_level := int(move.get("skill_level", 0))
		skill_bonus = maxi(0, old_level - 1) if old_level > 0 else 0
	var mods := _dict_or_empty(move.get("mods", {}))
	var reach := int(move.get("reach", 0))
	var stamina := int(attacker.get("stamina", 5))
	var stamina_adj := (stamina - 5) * 2
	var item_adj := carried_item_bonus(attacker)
	var other_table_id := String(_dict_or_empty(opponent.get("move", {})).get("table_id", ""))
	var block := 30
	if not other_table_id.is_empty():
		var other_table_def := def_for(other_table_id, table_defs)
		if not other_table_def.is_empty():
			block = int(other_table_def.get("block", 30))
	var parry := 20
	block += int(BAND_BLOCK.get(band_name, 0))
	parry += int(BAND_PARRY.get(band_name, 0))
	block += skill_bonus * 3
	parry += skill_bonus * 6
	block += stamina - 5
	parry += stamina - 5
	block += item_adj
	parry += item_adj
	block += int(env_s["block"])
	parry += int(env_s["parry"])
	block += int(mods.get("block", 0))
	parry += int(mods.get("parry", 0))
	block += progress_guarding
	block += tier_guard
	block += reading_bonus
	if String(attacker.get("stance", "normal")) == "brace" or int(attacker.get("guard_defence", 0)) > 0:
		block += 8
		parry += 8
	var late := lateness(attacker, opponent, state)
	parry -= late
	var table_mods := table_mods_for(attacker, opponent, move, state, table_defs, rules)
	var table_lines: Array = table_mods.get("lines", [])
	block += int(table_mods.get("block_mod", 0))
	var hit := 0
	var lines: Array = []
	if tier_guard != 0:
		lines.append("tier guard %s" % _signed(tier_guard))
	if move_kind == "attack" or move_kind == "talk":
		hit = 50
		lines.append("base 50")
		var band_hit := int(BAND_HIT.get(band_name, 0))
		hit += band_hit
		lines.append("band %s %s" % [band_name, _signed(band_hit)])
		var skill_hit := skill_bonus * 4
		hit += skill_hit
		lines.append("skill %s" % _signed(skill_hit))
		if tier_hit != 0:
			hit += tier_hit
			lines.append("tier hit %s" % _signed(tier_hit))
		if progress_striking != 0:
			hit += progress_striking
			lines.append("striking %s" % _signed(progress_striking))
		if reading_bonus != 0:
			hit += reading_bonus
			lines.append("reading hit %s" % _signed(reading_bonus))
		hit += int(mods.get("hit", 0))
		if int(mods.get("hit", 0)) != 0:
			lines.append("category %s" % _signed(int(mods.get("hit", 0))))
		if reach < distance:
			hit -= 30
			lines.append("out of reach -30")
		var read := 0
		var opponent_id := String(opponent.get("id", ""))
		if int(attacker.get("read_edge", 0)) > 0 and String(attacker.get("read_against", "")) == opponent_id:
			read = int(attacker.get("read_edge", 0))
		hit += read
		if read != 0:
			lines.append("read %s" % _signed(read))
		hit += stamina_adj
		lines.append("stamina %s" % _signed(stamina_adj))
		if item_adj != 0:
			hit += item_adj
			lines.append("carried items %s" % _signed(item_adj))
		hit += int(env_s["hit"])
		lines.append("environment %s" % _signed(int(env_s["hit"])))
		var link := link_delta(attacker, move_dict, unique_relief)
		hit += int(link["hit"])
		lines.append(String(link["text"]))
		var tmod := timing_mod(move_dict, String(opponent.get("phase", "idle")), creature_mode)
		hit += tmod
		lines.append("timing %s" % _signed(tmod))
		if late != 0:
			hit -= late
			lines.append("late answer %s" % _signed(-late))
		if bool(opponent.get("open", false)):
			hit += 10
			lines.append("defender open +10")
		var guard := int(opponent.get("guard_defence", 0))
		if guard > 0:
			hit -= guard * 3
			lines.append("guard %s" % _signed(-guard * 3))
		hit += int(table_mods.get("hit_mod", 0))
		for line: Variant in table_lines:
			lines.append(String(line))
	else:
		hit = 0
		lines.append("no hit chance")
		for line: Variant in table_lines:
			lines.append(String(line))
	if progress_guarding != 0:
		lines.append("guarding %s" % _signed(progress_guarding))
	if reading_bonus != 0:
		lines.append("reading block %s" % _signed(reading_bonus))
	var hit_plain := clampi(hit, floor_percent, ceil_percent)
	var hit_time := _scaled(hit, time_hit, floor_percent, ceil_percent)
	var hit_stamina := _scaled(hit, stamina_factor, floor_percent, ceil_percent)
	var hit_both := _scaled(hit, time_hit * stamina_factor, floor_percent, ceil_percent)
	var block_plain := clampi(block, floor_percent, ceil_percent)
	var block_time := _scaled(block, time_block, floor_percent, ceil_percent)
	var block_stamina := _scaled(block, stamina_factor, floor_percent, ceil_percent)
	var block_both := _scaled(block, time_block * stamina_factor, floor_percent, ceil_percent)
	var parry_plain := clampi(parry, floor_percent, ceil_percent)
	var parry_time := _scaled(parry, time_block, floor_percent, ceil_percent)
	var parry_stamina := _scaled(parry, stamina_factor, floor_percent, ceil_percent)
	var parry_both := _scaled(parry, time_block * stamina_factor, floor_percent, ceil_percent)
	var time_moved := (
		hit_time != hit_plain or block_time != block_plain or parry_time != parry_plain
	)
	var stamina_moved := (
		hit_stamina != hit_plain or block_stamina != block_plain or parry_stamina != parry_plain
	)
	hit = hit_both
	block = block_both
	parry = parry_both
	var factor := "none"
	if time_moved and stamina_moved:
		factor = "both"
	elif time_moved:
		factor = "time"
	elif stamina_moved:
		factor = "stamina"
	var factor_line := factor_line_for(time_moved, stamina_moved)
	if factor != "none":
		lines.append(factor_line)
	var tags: Array = []
	var raw_tags: Variant = state.get("env_tags", [])
	if typeof(raw_tags) == TYPE_ARRAY:
		for tag: Variant in raw_tags:
			var text := String(tag)
			tags.append(text)
			lines.append("env " + text)
	return {
		"hit": hit,
		"land": hit,
		"block": block,
		"parry": parry,
		"lines": lines,
		"lateness": late,
		"env": env_s,
		"env_tags": tags,
		"factor": factor,
		"factor_line": factor_line,
		"time_factor": {"hit": time_hit, "block": time_block},
		"stamina_factor": stamina_factor,
	}


## One plain line that says which factor moved the number.
static func factor_line_for(time_moved: bool, stamina_moved: bool) -> String:
	if time_moved and stamina_moved:
		return "Percent moved by time and stamina."
	if time_moved:
		return "Percent moved by time."
	if stamina_moved:
		return "Percent moved by stamina."
	return "Percent moved by neither time nor stamina."


static func _scaled(value: int, factor: float, low: int, high: int) -> int:
	return clampi(int(round(float(value) * factor)), low, high)


## How much the previous move changes this one. Pure and no dice.
static func link_delta(attacker: Dictionary, move: Dictionary, relief := 0) -> Dictionary:
	var prev := _dict_or_empty(attacker.get("last_move", {}))
	if prev.is_empty() or move.is_empty():
		return {"hit": 0, "text": "first move +0"}
	var prev_parts := _dict_or_empty(prev.get("parts", {}))
	var parts := _dict_or_empty(move.get("parts", {}))
	var delta := 0
	var bits: Array = []
	var kept := 100 - clampi(relief, 0, 80)
	if String(parts.get("line", "")) == String(prev_parts.get("line", "")):
		var line_cost := -int(round(10.0 * float(kept) / 100.0))
		delta += line_cost
		bits.append("repeated line " + _signed(line_cost))
	if String(parts.get("when", "")) == String(prev_parts.get("when", "")):
		var beat_cost := -int(round(8.0 * float(kept) / 100.0))
		delta += beat_cost
		bits.append("same beat " + _signed(beat_cost))
	var follows := String(parts.get("link", "")) == "follow"
	var good_link := (
		follows
		and (
			String(parts.get("category", "")) == String(prev_parts.get("category", ""))
			or String(parts.get("distance", "")) == String(prev_parts.get("distance", ""))
		)
	)
	if good_link:
		delta += 8
		bits.append("follow +8")
	if bits.is_empty():
		bits.append("link +0")
	return {"hit": delta, "text": ", ".join(PackedStringArray(bits))}


## Ring of the coming moment, or empty when the choice is late or missing.
static func valid_ring(fighter: Dictionary, moment_start: int) -> String:
	if fighter.is_empty() or bool(fighter.get("ring_late", false)):
		return ""
	var ring := String(fighter.get("ring_choice", ""))
	if ring.is_empty():
		return ""
	var chosen := int(fighter.get("ring_chosen_clock", -1))
	if chosen < 0:
		return ""
	if moment_start >= 0 and chosen >= moment_start:
		return ""
	return ring


static func ring_winner(a_ring: String, b_ring: String) -> String:
	if a_ring.is_empty() or b_ring.is_empty() or a_ring == b_ring:
		return ""
	if String(RING_BEATS.get(a_ring, "")) == b_ring:
		return "a"
	if String(RING_BEATS.get(b_ring, "")) == a_ring:
		return "b"
	return ""


static func table_moment_start(attacker: Dictionary, opponent: Dictionary, _clock: int) -> int:
	if attacker.is_empty() or opponent.is_empty():
		return -1
	var f_phase := String(attacker.get("phase", "idle"))
	var o_phase := String(opponent.get("phase", "idle"))
	var f_table := not String(_dict_or_empty(attacker.get("move", {})).get("table_id", "")).is_empty()
	var o_table := not String(_dict_or_empty(opponent.get("move", {})).get("table_id", "")).is_empty()
	if o_table and o_phase == "active":
		return int(opponent.get("phase_start", 0))
	if f_table and f_phase == "active":
		return int(attacker.get("phase_start", 0))
	if o_table and o_phase == "windup":
		return int(opponent.get("phase_end", 0))
	if f_table and f_phase == "windup":
		return int(attacker.get("phase_end", 0))
	return -1


static func move_kind_from_info(move: Dictionary, table_defs: Dictionary) -> String:
	var move_dict := _dict_or_empty(move.get("move", {}))
	var tid := String(move_dict.get("table_id", ""))
	if not tid.is_empty():
		var def := def_for(tid, table_defs)
		if not def.is_empty():
			return String(def.get("kind", ""))
	return String(move_dict.get("kind", ""))


static func current_move_kind(fighter: Dictionary, table_defs: Dictionary) -> String:
	var move_dict := _dict_or_empty(fighter.get("move", {}))
	var tid := String(move_dict.get("table_id", ""))
	if tid.is_empty():
		return ""
	var def := def_for(tid, table_defs)
	if not def.is_empty():
		return String(def.get("kind", ""))
	return String(move_dict.get("kind", ""))


## Ring, move match-up and distance shifts for one fighter's action.
static func table_mods_for(
	attacker: Dictionary,
	opponent: Dictionary,
	move: Dictionary,
	state: Dictionary,
	table_defs: Dictionary,
	rules: Dictionary
) -> Dictionary:
	var out := {
		"hit_mod": 0,
		"block_mod": 0,
		"lines": [],
		"ring": "",
		"ring_win": false,
		"ring_lose": false,
		"move_win": false,
		"move_lose": false,
		"distance_mod": 0,
		"late": false,
	}
	if attacker.is_empty() or opponent.is_empty():
		return out
	var band_name := String(state.get("band", "close"))
	var distance := int(state.get("distance", 0))
	var clock_value := int(state.get("clock", 0))
	var moment_start := table_moment_start(attacker, opponent, clock_value)
	var own_ring := valid_ring(attacker, moment_start)
	var other_ring := valid_ring(opponent, moment_start)
	if bool(state.get("creature_mode", false)):
		own_ring = move_kind_from_info(move, table_defs)
		other_ring = current_move_kind(opponent, table_defs)
	var own_override := String(state.get("own_ring", ""))
	if not own_override.is_empty():
		own_ring = own_override
	var posture_override := String(state.get("posture", ""))
	if not posture_override.is_empty():
		other_ring = posture_override
	var other_override := String(state.get("other_ring", ""))
	if not other_override.is_empty():
		other_ring = other_override
	var hit_mod := 0
	var block_mod := 0
	var lines: Array = []
	var winner := ring_winner(own_ring, other_ring)
	if winner == "a":
		var bonus := int(rules.get("ring_bonus", 10))
		hit_mod += bonus
		block_mod += bonus
		out["ring"] = "win"
		out["ring_win"] = true
		lines.append("ring %s beats %s +%d" % [own_ring, other_ring, bonus])
	elif winner == "b":
		var penalty := int(rules.get("ring_penalty", 10))
		hit_mod -= penalty
		block_mod -= penalty
		out["ring"] = "lose"
		out["ring_lose"] = true
		lines.append("ring %s loses to %s -%d" % [own_ring, other_ring, penalty])
	var own_info_move := _dict_or_empty(move.get("move", {}))
	var own_move_def := def_for(String(own_info_move.get("table_id", "")), table_defs)
	var other_move := _dict_or_empty(opponent.get("move", {}))
	var other_phase := String(opponent.get("phase", "idle"))
	var other_move_def := def_for(String(other_move.get("table_id", "")), table_defs)
	var own_late := false
	if moment_start >= 0 and not own_move_def.is_empty():
		own_late = int(attacker.get("move_started", -1)) >= moment_start
	var other_late := false
	if (
		moment_start >= 0
		and not other_move_def.is_empty()
		and (other_phase == "windup" or other_phase == "active")
	):
		other_late = int(opponent.get("move_started", -1)) >= moment_start
	if own_late or other_late:
		out["late"] = true
	if (
		not own_move_def.is_empty()
		and not other_move_def.is_empty()
		and (other_phase == "windup" or other_phase == "active")
		and not own_late
		and not other_late
	):
		var own_id := String(own_move_def.get("id", ""))
		var other_id := String(other_move_def.get("id", ""))
		if String(own_move_def.get("beats", "")) == other_id:
			var bonus2 := int(rules.get("matchup_bonus", 15))
			hit_mod += bonus2
			block_mod += bonus2
			out["move_win"] = true
			lines.append("move beats %s +%d" % [other_id, bonus2])
		elif String(other_move_def.get("beats", "")) == own_id:
			var penalty2 := int(rules.get("matchup_penalty", 15))
			hit_mod -= penalty2
			block_mod -= penalty2
			out["move_lose"] = true
			lines.append("move loses to %s -%d" % [other_id, penalty2])
	if not own_move_def.is_empty():
		var dist_mod := distance_hit_mod(distance, rules)
		hit_mod += dist_mod
		out["distance_mod"] = dist_mod
		lines.append("distance %s %s" % [band_name, _signed(dist_mod)])
	out["hit_mod"] = hit_mod
	out["block_mod"] = block_mod
	out["lines"] = lines
	return out


static func lateness(_attacker: Dictionary, opponent: Dictionary, state: Dictionary) -> int:
	if bool(state.get("creature_mode", false)):
		return 0
	if String(opponent.get("phase", "idle")) != "windup":
		return 0
	var start := int(opponent.get("phase_start", 0))
	var finish := int(opponent.get("phase_end", start))
	var span := maxi(1, finish - start)
	var clock_value := int(state.get("clock", 0))
	var ratio := clampf(float(clock_value - start) / float(span), 0.0, 1.0)
	return int(ratio * 10.0)


static func timing_mod(move: Dictionary, other_phase: String, creature_mode: bool) -> int:
	if move.is_empty():
		return 0
	if creature_mode:
		return 0
	var when := String(_dict_or_empty(move.get("parts", {})).get("when", "during"))
	if when == "before":
		return 5 if other_phase == "windup" else -20
	if when == "after":
		return 5 if other_phase == "recovery" else -20
	return 5 if (other_phase == "idle" or other_phase == "active") else -8


static func carried_item_bonus(attacker: Dictionary) -> int:
	var bonus := 0
	var used: Variant = attacker.get("used_items", [])
	for item_id: Variant in attacker.get("items", []):
		if typeof(used) == TYPE_ARRAY and (used as Array).has(item_id):
			continue
		bonus += 1
	return bonus


static func distance_hit_mod(distance: int, rules: Dictionary) -> int:
	var raw: Variant = rules.get("distance_hit", [])
	if typeof(raw) != TYPE_ARRAY or (raw as Array).is_empty():
		return 0
	var values: Array = raw
	var index := clampi(distance, 0, values.size() - 1)
	return int(values[index])


static func def_for(move_id: String, table_defs: Dictionary) -> Dictionary:
	if move_id.is_empty():
		return {}
	return _dict_or_empty(table_defs.get(move_id, {}))


static func _env_totals(raw: Variant) -> Dictionary:
	var out := {"hit": 0, "block": 0, "parry": 0}
	if typeof(raw) != TYPE_DICTIONARY:
		return out
	var env: Dictionary = raw
	for key: String in out:
		out[key] = int(env.get(key, 0))
	return out


static func _dict_or_empty(raw: Variant) -> Dictionary:
	if typeof(raw) == TYPE_DICTIONARY:
		return raw
	return {}


static func _signed(value: int) -> String:
	if value > 0:
		return "+" + str(value)
	return str(value)
