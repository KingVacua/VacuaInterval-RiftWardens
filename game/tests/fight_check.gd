extends SceneTree
# gdlint: disable=max-file-lines
## Headless check of the real-time fight engine, the scene, the server and the
## save.
##
##   godot --headless --path game --script res://tests/fight_check.gd
##
## Prints "FIGHT OK" and exits 0, or lists the failures and exits 1.

const Fight := preload("res://fight/fight.gd")
const Odds := preload("res://fight/odds.gd")
const OddsReader := preload("res://tables/odds_reader.gd")
const FightDraw := preload("res://fight/fight_draw.gd")
const Ink := preload("res://art/ink.gd")
const Palette := preload("res://world/palette.gd")
const MapLoader := preload("res://world/map.gd")
const Rules := preload("res://rpg/rules.gd")
const Skills := preload("res://rpg/skills.gd")
const Progress := preload("res://progress/skills.gd")
const SkillCaps := preload("res://server/skill_caps.gd")
const WorldWorkScript := preload("res://server/world_work.gd")
const MethodScript := preload("res://rpg/method.gd")
const WorldScene := preload("res://server/world.tscn")
const WorldRulesScript := preload("res://server/world_rules.gd")
const ClientScene := preload("res://server/client.tscn")
const TownScene := preload("res://world/town.tscn")
const CHAPTER := "res://chapters/chapter_01.json"
const TOWN := "res://world/maps/town.txt"
const FIGHT_DIR := "res://fight"
const TMP := "user://fight_check_"

var failures: Array = []
var roles: Array = []
var rpg_skills: Dictionary = {}
var base := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	roles = Rules.load_roles()
	rpg_skills = Skills.load_skills()
	base = TMP + str(Time.get_ticks_usec())
	_test_the_scene_draws_only_from_the_palette()
	_test_the_bands_and_what_works_in_them()
	_test_windows_for_every_category()
	_test_parry_press_window()
	_test_move_fails_on_timing_alone()
	_test_magic_costs_stamina_and_time()
	_test_sacred_and_weapon_conditions()
	_test_percent_shifts()
	_test_frames_follow_the_maths_window()
	_test_the_same_part_drawn_differently()
	_test_pick_ten_then_five_then_five()
	_test_replay_is_identical()
	_test_health_poise_and_stagger()
	_test_the_log_order()
	_test_items()
	_test_props_and_the_seed()
	_test_the_npc()
	_test_clock_end_after_twenty_rounds()
	_test_the_server_owns_the_fight()
	_test_the_log_is_saved_and_an_old_save_loads()
	_test_two_modes_and_pvp_rules()
	_test_pvp_challenge_accept_decline_expiry_and_far()
	_test_pvp_own_side_and_claimed_numbers()
	_test_pvp_auto_pick_replay_and_result_save()
	_test_pvp_only_the_winner_keeps_the_log()
	_test_pvp_skill_and_items_change_percents()
	_test_pvp_both_must_agree_and_be_in_reach()
	_test_pvp_out_of_window_reach_stamina_and_fake_numbers()
	_test_pvp_same_tell_percents_and_result_to_both()
	_test_pvp_walk_leave_and_disconnect_lines()
	_test_pvp_drop_ends_fight_and_frees_both()
	_test_pvp_both_drop_ends_cleanly()
	_test_pvp_windup_drop_ends_cleanly()
	_test_pvp_logout_and_flood_end_fight()
	await _test_pvp_restart_midfight_is_clean()
	_test_online_fight_start_and_end_in_town()
	await _test_online_fight_skills_gain_once_and_save()
	await _test_pvp_health_saved_and_survives_restart()
	_test_a_prop_state_changes_a_percent()
	_test_a_crowd_changes_a_percent()
	_test_a_weather_step_changes_a_percent()
	_test_the_fight_moves_to_a_second_spot()
	_test_replay_with_props_crowd_and_weather()
	_test_drawn_frames_match_the_numbers()
	_test_move_table_and_ring_rule()
	_test_ten_start_moves()
	_test_table_matchups()
	_test_table_distance_percent_and_late()
	_test_odds_pure_function_extremes()
	_test_odds_25_percent_rolls()
	_test_odds_shown_equals_rolled_every_kind_and_posture()
	_test_odds_table_matches_function()
	_test_table_choices_change_the_outcome()
	_test_table_client_and_server()
	_test_training_partner_config()
	_test_training_partner_only_table_moves_and_timing()
	_test_training_partner_reading_rule()
	_test_training_partner_percent_shown_equals_used()
	_test_training_fight_ends_cleanly()
	_test_training_server_leave_win_lose_and_refusals()
	_test_wild_creature_engine_and_config()
	_test_creature_spawn_drift_checks()
	_test_wild_creature_tells_and_shared_path()
	_test_wild_creature_reading_skill()
	_test_fight_skill_config_and_curve()
	_test_fight_skill_actions()
	_test_fight_skill_percents_shown_and_used()
	await _test_fight_skills_server_save_and_login()
	await _test_skill_gain_caps()
	await _test_work_uses_fight_cap_both_ways()
	await _test_training_fight_crash_keeps_character()
	await _test_the_client_and_the_start_keys()
	_test_online_fight_view_from_server_message()
	_remove(base)
	if failures.is_empty():
		print("FIGHT OK")
		quit(0)
		return
	for failure: String in failures:
		printerr("FIGHT FAIL: " + failure)
	quit(1)


func _fail(line: String) -> void:
	failures.append(line)


func _party(items := []) -> Dictionary:
	var party := Rules.new_party(["vanguard"], roles, {})
	for item: String in items:
		Rules.give_item(party, item)
	return party


func _fight(seed_in := 7, items := [], role := "vanguard", auto := false) -> Fight:
	var party := _party(items)
	var f := Fight.new()
	f.start_npc(seed_in, "you", role, party, roles, rpg_skills)
	f.auto_npc = auto
	return f


func _reset(f: Fight, distance_value := 0) -> void:
	f.finished = false
	f.result = {}
	f.log = []
	f.last_lines = []
	f.stop_flash = 0
	f.set_distance(distance_value)
	for fid: String in ["left", "right"]:
		var who: Dictionary = f.fighters[fid]
		who["health"] = 8
		who["health_max"] = 10
		who["poise"] = 6
		who["poise_max"] = 6
		who["stamina"] = 10
		who["stamina_max"] = 10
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


func _line(f: Fight) -> String:
	if f.log.is_empty():
		return ""
	return String(f.log[f.log.size() - 1])


func _has_hex(line: String) -> bool:
	var i := 0
	while i + 7 <= line.length():
		if line[i] == "#":
			var ok := true
			for j in range(i + 1, i + 7):
				if not "0123456789abcdefABCDEF".contains(line[j]):
					ok = false
					break
			if ok:
				return true
		i += 1
	return false


func _pick_offer(f: Fight, fid: String, stage: String, category := "") -> String:
	for card: Dictionary in f.offers_for(fid, stage):
		if bool(card.get("disabled", false)):
			continue
		if (f.fighters[fid]["chosen"][stage] as Array).has(String(card["id"])):
			continue
		if not category.is_empty() and String(card.get("category", "")) != category:
			continue
		var answer: Dictionary = f.pick_move(fid, String(card["id"]))
		if bool(answer.get("ok", false)):
			return String(card["id"])
	return ""


func _pick_count(f: Fight, fid: String, stage: String, count: int) -> void:
	var guard := 0
	while guard < count + 20:
		guard += 1
		if (f.fighters[fid]["chosen"][stage] as Array).size() >= count:
			return
		if _pick_offer(f, fid, stage).is_empty():
			return


func _inject(f: Fight, fid: String, parts: Dictionary) -> String:
	var move: Dictionary = f.build_move(parts)
	if move.is_empty():
		return ""
	var mid := String(move["id"])
	f.fighters[fid]["chosen_moves"][mid] = move
	return mid


func _all_chosen(f: Fight, fid: String) -> Array:
	var out: Array = []
	for stage: String in ["start", "middle", "end"]:
		out.append_array(f.fighters[fid]["chosen"].get(stage, []))
	return out


## Runs one left action until its first hit lands (a miss can happen at 95%).
func _hit_once(f: Fight, action_id := "strike", want_health_loss := true) -> bool:
	var tries := 0
	while tries < 40 and not f.finished:
		tries += 1
		var before_h := int(f.fighters["right"]["health"])
		var before_l := int(f.fighters["left"]["health"])
		var answer: Dictionary = f.act("left", action_id)
		if not bool(answer.get("ok", false)):
			return false
		if want_health_loss and int(f.fighters["right"]["health"]) < before_h:
			return true
		if not want_health_loss and int(f.fighters["left"]["health"]) < before_l:
			return true
	return false


# --- 1. the scene draws from the palette -------------------------------


func _test_the_scene_draws_only_from_the_palette() -> void:
	var palette = Palette.new()
	if not palette.load_file():
		_fail("the palette does not load: " + str(palette.errors))
		return
	for file: String in DirAccess.get_files_at(FIGHT_DIR):
		var lower := file.to_lower()
		if lower.ends_with(".png") or lower.ends_with(".jpg") or lower.ends_with(".webp"):
			_fail("an art file is in game/fight: " + file)
		if not file.ends_with(".gd"):
			continue
		var text := FileAccess.get_file_as_string(FIGHT_DIR + "/" + file)
		if text.contains("Color(") or text.contains("Color8("):
			_fail(file + " writes a colour of its own")
		var lines := text.split("\n")
		for i in lines.size():
			var line := String(lines[i])
			if line.strip_edges().begins_with("#"):
				continue
			if _has_hex(line):
				_fail(file + " line " + str(i + 1) + " writes a hex colour")
	var draw := FightDraw.new()
	var states: Array = []
	var roles_seen := {}
	states.append(_fight(24).state_for("you"))
	states.append(_fight(9).state_for("you"))
	states.append(_fight(11).state_for("you"))
	for state: Dictionary in states:
		var image: Image = draw.render(state)
		if not draw.errors.is_empty():
			_fail("the scene did not render: " + str(draw.errors))
		if image == null or image.get_width() != 1280 or image.get_height() != 720:
			_fail("a fight picture is not 1280x720")
			continue
		if not draw.ink.missing.is_empty():
			_fail("the scene asked for colours the palette has not: " + str(draw.ink.missing))
		var used: Array = draw.ink.names()
		if used.size() < 45:
			_fail("the scene used only " + str(used.size()) + " palette names")
		for name: String in used:
			if not palette.has(name):
				_fail("the scene used " + name + ", which the palette has not")
			roles_seen[name] = true
	if not roles_seen.has("vanguard_mid") or not roles_seen.has("sentinel_mid"):
		_fail("the two fighters are not both drawn in their role colour")
	for name: String in [
		"sky_day_hi",
		"sky_dusk_hi",
		"car_body_mid",
		"bin_mid",
		"fence_mid",
		"lamp_glass_mid",
		"outline_dark",
		"outline_light",
		"curb_mid",
	]:
		if not roles_seen.has(name):
			_fail("the scene did not draw " + name)
	var start_state: Dictionary = states[0]
	var ground_state: Dictionary = start_state.duplicate(true)
	ground_state["picks"]["stage"] = ""
	ground_state["picks"]["offers"] = []
	var start_image: Image = draw.render(ground_state)
	var far_pixel := start_image.get_pixel(640, FightDraw.FAR_TOP + 30)
	var line_pixel := start_image.get_pixel(640, FightDraw.GROUND_Y + 2)
	var near_pixel := start_image.get_pixel(640, 640)
	if far_pixel == near_pixel:
		_fail("the far ground band and the near foreground band are the same")
	if line_pixel == far_pixel or line_pixel == near_pixel:
		_fail("the ground line does not read as its own line")
	if not (FightDraw.FAR_TOP < FightDraw.GROUND_Y and FightDraw.GROUND_Y < FightDraw.NEAR_TOP):
		_fail("the band heights are out of order")
	var close: Dictionary = FightDraw.placement(0)
	var far: Dictionary = FightDraw.placement(6)
	if int(close["height"]) <= int(far["height"]):
		_fail("a closer fighter is not drawn larger")
	if int(close["left_x"]) <= int(far["left_x"]) or int(close["right_x"]) >= int(far["right_x"]):
		_fail("the fighters are not drawn further apart when far")
	for d in 7:
		var p: Dictionary = FightDraw.placement(d)
		if int(p["left_x"]) >= int(p["right_x"]):
			_fail("the fighters cross at distance " + str(d))
	# a colour the palette lacks is reported, not guessed
	var ink = Ink.new()
	ink.load_palette()
	ink.color("definitely_not_a_colour")
	if not ink.missing.has("definitely_not_a_colour"):
		_fail("a colour the palette lacks was not reported")
	var bad_state: Dictionary = start_state.duplicate(true)
	bad_state["fighters"]["right"]["colour"] = "nosuchcolour"
	draw.render(bad_state)
	if not draw.ink.missing.has("nosuchcolour_mid"):
		_fail("a missing fighter colour did not fail")


# --- 2. distance, bands and what works ----------------------------------


func _test_the_bands_and_what_works_in_them() -> void:
	var edges := {0: "close", 1: "near", 2: "near", 3: "mid", 4: "mid", 5: "far", 6: "far"}
	for d: int in edges:
		if Fight.band_of(d) != String(edges[d]):
			_fail("distance " + str(d) + " is " + Fight.band_of(d) + ", not " + String(edges[d]))
	var f := _fight(7)
	_reset(f, 3)
	if bool(f.action_check("left", "strike").get("ok", true)):
		_fail("strike works at mid")
	_reset(f, 5)
	if bool(f.action_check("left", "strike").get("ok", true)):
		_fail("strike works at far")
	if String(f.action_check("left", "strike").get("reason", "")) != "needs close or near":
		_fail("strike at far does not say it needs close or near")
	_reset(f, 0)
	if not bool(f.action_check("left", "strike").get("ok", false)):
		_fail("strike does not work at close")
	_reset(f, 1)
	if not bool(f.action_check("left", "strike").get("ok", false)):
		_fail("strike does not work at near")
	_reset(f, 0)
	if bool(f.action_check("left", "skill:shoot").get("ok", true)):
		_fail("shoot works at close")
	if String(f.action_check("left", "skill:shoot").get("reason", "")) != "needs near, mid or far":
		_fail("shoot at close does not say its band")
	_reset(f, 5)
	if not bool(f.action_check("left", "skill:shoot").get("ok", false)):
		_fail("shoot does not work at far")
	_reset(f, 4)
	f.act("left", "close")
	if f.distance_int() != 2:
		_fail("close from mid did not reach near: " + str(f.distance_int()))
	_reset(f, 6)
	f.act("left", "close")
	if f.distance_int() != 4:
		_fail("close from far 6 did not reach mid 4: " + str(f.distance_int()))
	_reset(f, 0)
	if String(f.action_check("left", "close").get("reason", "")) != "already close":
		_fail("close at close does not say already close")
	_reset(f, 0)
	f.act("left", "back_off")
	if f.distance_int() != 2:
		_fail("back off from close did not reach near: " + str(f.distance_int()))
	_reset(f, 5)
	if String(f.action_check("left", "back_off").get("reason", "")) != "already far":
		_fail("back off at far does not say already far")
	_reset(f, 4)
	f.act("left", "back_off")
	if f.distance_int() != 6:
		_fail("back off from mid did not reach far: " + str(f.distance_int()))
	_reset(f, 6)
	var buttons: Array = f.state_for("you").get("buttons", [])
	var strike_button := {}
	for button: Dictionary in buttons:
		if String(button.get("id", "")) == "strike":
			strike_button = button
	if strike_button.is_empty():
		_fail("the strike button is missing")
	elif not bool(strike_button.get("disabled", false)):
		_fail("strike at far is not greyed out")
	elif String(strike_button.get("reason", "")) != "needs close or near":
		_fail("the greyed strike button has no reason: " + str(strike_button))
	for button: Dictionary in buttons:
		if String(button.get("payload", {}).get("id", "")) != String(button.get("id", "")):
			_fail("a fight button does not carry its own id")
			break


# --- 3. wind-up, active and recovery windows per category ---------------


func _test_windows_for_every_category() -> void:
	var data: Variant = JSON.parse_string(
		FileAccess.get_file_as_string("res://fight/categories.json")
	)
	var cats: Dictionary = data.get("categories", {}) if typeof(data) == TYPE_DICTIONARY else {}
	for category: String in Fight.CATEGORY_IDS:
		if not cats.has(category):
			_fail("categories.json has no " + category)
			continue
		var def: Dictionary = cats[category]
		var f := _fight(7)
		_reset(f, 0)
		f.fighters["left"]["conditions"] = ["mark"]
		f.fighters["left"]["weapon"] = "staff"
		f.fighters["right"]["health"] = 10
		f.fighters["right"]["health_max"] = 10
		f.fighters["right"]["poise"] = 6
		f.fighters["right"]["balance"] = 6
		f.auto_npc = false
		var parts: Dictionary = f.base_parts(category)
		var mid := _inject(f, "left", parts)
		if mid.is_empty():
			_fail(category + " did not build a move")
			continue
		var stamina_before := int(f.fighters["left"]["stamina"])
		var started: Dictionary = f.begin_move("left", "move:" + mid)
		if not bool(started.get("ok", false)):
			_fail(category + " did not start: " + str(started))
			continue
		var who: Dictionary = f.fighters["left"]
		var windup := int(def.get("windup", 0))
		var active := int(def.get("active", 0))
		var recovery := int(def.get("recovery", 0))
		var stamina_cost := int(def.get("stamina", 0))
		if String(who["phase"]) != "windup":
			_fail(category + " did not start in wind-up: " + String(who["phase"]))
		if int(who["phase_end"]) - int(who["phase_start"]) != windup:
			_fail(category + " wind-up is not " + str(windup) + " ticks")
		if stamina_before - int(who["stamina"]) != stamina_cost:
			_fail(category + " stamina cost is not " + str(stamina_cost))
		if windup > 1:
			f.advance(windup - 1)
			if String(who["phase"]) != "windup" or f.clock != windup - 1:
				_fail(category + " left wind-up early at " + str(f.clock))
		f.advance(1)
		if String(who["phase"]) != "active":
			_fail(category + " did not turn active at its wind-up end: " + String(who["phase"]))
			continue
		if int(who["phase_end"]) - int(who["phase_start"]) != active:
			_fail(category + " active is not " + str(active) + " ticks")
		if active > 1:
			f.advance(active - 1)
			if String(who["phase"]) != "active":
				_fail(category + " left active early: " + String(who["phase"]))
		f.advance(1)
		if String(who["phase"]) != "recovery":
			_fail(category + " did not turn to recovery: " + String(who["phase"]))
			continue
		var rec_len := int(who["phase_end"]) - int(who["phase_start"])
		if rec_len < recovery:
			_fail(category + " recovery is shorter than " + str(recovery) + ": " + str(rec_len))
		if rec_len > recovery + 4:
			_fail(category + " recovery is longer than its miss/parry room: " + str(rec_len))
		var remain := int(who["phase_end"]) - f.clock
		if remain > 1:
			f.advance(remain - 1)
			if String(who["phase"]) != "recovery":
				_fail(category + " left recovery early at " + str(f.clock))
		f.advance(1)
		if String(who["phase"]) != "idle":
			_fail(category + " did not go idle at its recovery end: " + String(who["phase"]))
		if not String(who["action_id"]).is_empty():
			_fail(category + " kept its action id after recovery")
	# every category has its own numbers in the data file
	var sigs := {}
	for category: String in Fight.CATEGORY_IDS:
		if not cats.has(category):
			continue
		var d: Dictionary = cats[category]
		var sig := (
			"%d/%d/%d/%d"
			% [
				int(d.get("windup", 0)),
				int(d.get("active", 0)),
				int(d.get("recovery", 0)),
				int(d.get("stamina", 0)),
			]
		)
		sigs[sig] = true
	if sigs.size() < 4:
		_fail("the categories do not each have their own timings: " + str(sigs.keys()))


# --- 4. a timed press inside and outside the parry window ---------------


func _test_parry_press_window() -> void:
	var f := _fight(7)
	_reset(f, 0)
	var parts: Dictionary = f.base_parts("powerful")
	var mid := _inject(f, "right", parts)
	f.begin_move("right", "move:" + mid)
	var win: Dictionary = f._parry_window_for("left", "right")
	var open := int(win["open"])
	var close := int(win["close"])
	var finish := int(f.fighters["right"]["phase_end"])
	if open <= 0 or close >= finish or close < open:
		_fail("the parry window is outside the wind-up: " + str(win))
	var early: Dictionary = f.timed_press("left")
	if bool(early.get("ok", true)) or String(early.get("line", "")) != "press is too early":
		_fail("a press before the window was not refused: " + str(early))
	if bool(f.fighters["left"]["parry_ready"]):
		_fail("an early press set parry ready")
	f.advance(open - f.clock)
	var state: Dictionary = f.state_for("you")
	if not bool(state.get("parry", {}).get("windup", false)):
		_fail("the state does not show the wind-up for the parry")
	var shown: Dictionary = state.get("parry", {})
	var real: Dictionary = f._parry_window_for("left", "right")
	if (
		int(shown.get("open", -1)) != int(real["open"])
		or int(shown.get("close", -1)) != int(real["close"])
	):
		_fail("the state parry window does not match the maths: " + str(shown) + " vs " + str(real))
	var inside: Dictionary = f.timed_press("left")
	if not bool(inside.get("ok", false)):
		_fail("a press inside the window was refused: " + str(inside))
	if not bool(f.fighters["left"]["parry_ready"]):
		_fail("a press inside the window did not set parry ready")
	f.advance(finish - f.clock)
	var parried := false
	for line: String in f.log:
		if line.contains("Parried by"):
			parried = true
	if not parried:
		_fail("the parried attack did not land as a parry: " + str(f.log))
	if bool(f.fighters["left"]["parry_ready"]):
		_fail("the parry was not used up")
	if not bool(f.fighters["right"]["open"]):
		_fail("the parried attacker was not left open")
	# a press during the active moment is outside the window and refused
	var g := _fight(7)
	_reset(g, 0)
	var mid2 := _inject(g, "right", g.base_parts("powerful"))
	g.begin_move("right", "move:" + mid2)
	g.advance(int(g.fighters["right"]["phase_end"]) - g.clock)
	var late: Dictionary = g.timed_press("left")
	if bool(late.get("ok", true)) or String(late.get("line", "")) != "no tell to answer":
		_fail("a press after the wind-up was not refused: " + str(late))
	if bool(g.fighters["left"]["parry_ready"]):
		_fail("a late press set parry ready")


# --- 5. a move failing on timing alone ----------------------------------


func _test_move_fails_on_timing_alone() -> void:
	var f := _fight(7)
	_reset(f, 0)
	var parts: Dictionary = f.base_parts("offence_high")
	parts["when"] = "before"
	var mid := _inject(f, "left", parts)
	var started: Dictionary = f.begin_move("left", "move:" + mid)
	if not bool(started.get("ok", false)):
		_fail("the timing move did not start: " + str(started))
		return
	f.advance(int(f.fighters["left"]["phase_end"]) - f.clock)
	f.advance(int(f.fighters["left"]["phase_end"]) - f.clock)
	var hit_line := ""
	for line: String in f.log:
		if line.contains("Miss: timing"):
			hit_line = line
	if hit_line.is_empty():
		_fail("the move did not fail on timing alone: " + str(f.log))
	if int(f.fighters["right"]["health"]) != 8:
		_fail("a timing miss still changed health")
	if not bool(f.fighters["left"]["open"]):
		_fail("a timing miss did not leave the attacker open")
	if String(f.fighters["left"]["phase"]) != "recovery":
		_fail("the timing miss did not enter recovery")
	# the same move lands when the other body is in its wind-up
	var g := _fight(7)
	_reset(g, 0)
	var other_mid := _inject(g, "right", g.base_parts("powerful"))
	var mid2 := _inject(g, "left", parts)
	g.begin_move("right", "move:" + other_mid)
	g.begin_move("left", "move:" + mid2)
	g.advance(int(g.fighters["left"]["phase_end"]) - g.clock)
	var timing_miss2 := false
	for line: String in g.log:
		if line.contains("Miss: timing"):
			timing_miss2 = true
	if timing_miss2:
		_fail("a before move failed when the other body was in wind-up")


# --- 6. magic costs stamina and time ------------------------------------


func _test_magic_costs_stamina_and_time() -> void:
	var f := _fight(7)
	_reset(f, 0)
	f.fighters["right"]["health"] = 10
	f.fighters["right"]["health_max"] = 10
	var magic_mid := _inject(f, "left", f.base_parts("magic"))
	var before_s := int(f.fighters["left"]["stamina"])
	var before_clock := f.clock
	var started: Dictionary = f.begin_move("left", "move:" + magic_mid)
	if not bool(started.get("ok", false)):
		_fail("magic did not start: " + str(started))
		return
	if before_s - int(f.fighters["left"]["stamina"]) < 4:
		_fail(
			"magic did not cost real stamina: " + str(before_s - int(f.fighters["left"]["stamina"]))
		)
	if int(f.fighters["left"]["phase_end"]) - f.clock < 18:
		_fail("magic wind-up is not long: " + str(f.fighters["left"]["phase_end"] - f.clock))
	var guard := 0
	while String(f.fighters["left"]["phase"]) != "idle" and guard < 80:
		f.advance(1)
		guard += 1
	if f.clock - before_clock < 18 + 4 + 10:
		_fail("magic did not take its full time: " + str(f.clock - before_clock))
	var g := _fight(7)
	_reset(g, 0)
	g.fighters["right"]["health"] = 10
	g.fighters["right"]["health_max"] = 10
	var fast_mid := _inject(g, "left", g.base_parts("offence_high"))
	var start2 := g.clock
	g.begin_move("left", "move:" + fast_mid)
	var guard2 := 0
	while String(g.fighters["left"]["phase"]) != "idle" and guard2 < 80:
		g.advance(1)
		guard2 += 1
	if g.clock - start2 >= f.clock - before_clock:
		_fail("an offence high takes as long as magic")


# --- 7. sacred and weapon conditions ------------------------------------


func _test_sacred_and_weapon_conditions() -> void:
	var f := _fight(7)
	_reset(f, 0)
	f.fighters["left"]["conditions"] = []
	f.fighters["left"]["weapon"] = ""
	var sacred_card := {}
	var weapon_card := {}
	for card: Dictionary in f.offers_for("left", "start"):
		if String(card.get("category", "")) == "sacred":
			sacred_card = card
		if String(card.get("category", "")) == "weapon":
			weapon_card = card
	if sacred_card.is_empty() or weapon_card.is_empty():
		_fail("the start offers do not include sacred and weapon")
		return
	if not bool(sacred_card.get("disabled", false)):
		_fail("a sacred move without a condition is not greyed")
	if String(sacred_card.get("reason", "")) != "needs a sacred condition":
		_fail("a sacred move without a condition has no reason: " + str(sacred_card))
	if not bool(weapon_card.get("disabled", false)):
		_fail("a weapon move without a weapon is not greyed")
	if String(weapon_card.get("reason", "")) != "needs a weapon":
		_fail("a weapon move without a weapon has no reason: " + str(weapon_card))
	var refused_sacred: Dictionary = f.pick_move("left", String(sacred_card.get("id", "")))
	if (
		bool(refused_sacred.get("ok", true))
		or String(refused_sacred.get("line", "")) != "needs a sacred condition"
	):
		_fail("a sacred pick without a condition was accepted: " + str(refused_sacred))
	var refused_weapon: Dictionary = f.pick_move("left", String(weapon_card.get("id", "")))
	if (
		bool(refused_weapon.get("ok", true))
		or String(refused_weapon.get("line", "")) != "needs a weapon"
	):
		_fail("a weapon pick without a weapon was accepted: " + str(refused_weapon))
	f.fighters["left"]["conditions"] = ["mark"]
	f.fighters["left"]["weapon"] = "staff"
	var sacred_ok := false
	var weapon_ok := false
	for card: Dictionary in f.offers_for("left", "start"):
		if String(card.get("category", "")) == "sacred" and not bool(card.get("disabled", true)):
			sacred_ok = true
		if String(card.get("category", "")) == "weapon" and not bool(card.get("disabled", true)):
			weapon_ok = true
	if not sacred_ok:
		_fail("a sacred move with a condition stayed greyed")
	if not weapon_ok:
		_fail("a weapon move with a weapon stayed greyed")
	var picked_sacred: Dictionary = f.pick_move("left", String(sacred_card.get("id", "")))
	if not bool(picked_sacred.get("ok", false)):
		_fail("a sacred move with a condition could not be picked: " + str(picked_sacred))
	var picked_weapon: Dictionary = f.pick_move("left", String(weapon_card.get("id", "")))
	if not bool(picked_weapon.get("ok", false)):
		_fail("a weapon move with a weapon could not be picked: " + str(picked_weapon))


# --- 8. percents change with stamina, ground, light and weather ---------


func _clean_env(f: Fight) -> void:
	f.env = {
		"ground": {"base": "road", "condition": "dry"},
		"light": "day",
		"cover": [],
		"weather": "clear",
		"space": "open_road",
		"crowd": "quiet",
	}


func _test_percent_shifts() -> void:
	var f := _fight(7)
	_reset(f, 0)
	_clean_env(f)
	f.fighters["left"]["stamina"] = 10
	var high: Dictionary = f.percent_for_action("left", "strike")
	f.fighters["left"]["stamina"] = 2
	var low: Dictionary = f.percent_for_action("left", "strike")
	if int(low["hit"]) >= int(high["hit"]):
		_fail("hit percent did not fall with stamina: " + str(high) + " vs " + str(low))
	if int(low["block"]) >= int(high["block"]) or int(low["parry"]) >= int(high["parry"]):
		_fail("block or parry percent did not fall with stamina")
	f.fighters["left"]["stamina"] = 10
	f.env["ground"]["condition"] = "dry"
	var dry: Dictionary = f.percent_for_action("left", "strike")
	f.env["ground"]["condition"] = "wet"
	var wet: Dictionary = f.percent_for_action("left", "strike")
	if int(wet["hit"]) == int(dry["hit"]):
		_fail("hit percent did not change with the ground")
	if int(wet["hit"]) >= int(dry["hit"]):
		_fail("wet ground did not lower hit percent: " + str(dry) + " vs " + str(wet))
	f.env["ground"]["condition"] = "dry"
	f.env["light"] = "day"
	var day: Dictionary = f.percent_for_action("left", "strike")
	f.env["light"] = "shadow"
	var shadow: Dictionary = f.percent_for_action("left", "strike")
	if int(shadow["hit"]) == int(day["hit"]):
		_fail("hit percent did not change with the light")
	f.env["light"] = "day"
	f.env["weather"] = "clear"
	var clear: Dictionary = f.percent_for_action("left", "strike")
	f.env["weather"] = "rain"
	var rain: Dictionary = f.percent_for_action("left", "strike")
	if int(rain["hit"]) == int(clear["hit"]):
		_fail("hit percent did not change with the weather")
	# the card shown before a pick changes, and the state shows the change
	var g := _fight(7)
	_reset(g, 0)
	_clean_env(g)
	g.fighters["left"]["stamina"] = 10
	var card_a := _first_offer_card(g)
	g.fighters["left"]["stamina"] = 2
	var card_b := _first_offer_card(g)
	if String(card_a.get("percent_line", "")) == String(card_b.get("percent_line", "")):
		_fail("the offer percent line did not change with stamina")
	g.env["weather"] = "clear"
	var state_a: Dictionary = g.state_for("you")
	g.fighters["left"]["stamina"] = 10
	g.env["weather"] = "rain"
	var state_b: Dictionary = g.state_for("you")
	if int(state_a["percent"].get("hit", 0)) == int(state_b["percent"].get("hit", 0)):
		_fail("the shown percent did not change with weather")
	var lines: Array = g.percent_breakdown("left", "strike")
	if lines.is_empty():
		_fail("the percent has no shown breakdown")


func _first_offer_card(f: Fight) -> Dictionary:
	var cards: Array = f.offers_for("left", "start")
	if cards.is_empty():
		return {}
	return cards[0]


# --- 9. drawn frames stay inside the maths window ----------------------


func _test_frames_follow_the_maths_window() -> void:
	var f := _fight(7)
	_reset(f, 0)
	var mid := _inject(f, "left", f.base_parts("powerful"))
	f.begin_move("left", "move:" + mid)
	var started := int(f.fighters["left"]["phase_start"])
	var ends := int(f.fighters["left"]["phase_end"])
	var state: Dictionary = f.state_for("you")
	var frame: Dictionary = FightDraw.new().fighter_frame(state["fighters"]["left"], state)
	if not bool(frame.get("in_window", false)):
		_fail("the frame at the start of the wind-up is outside the window")
	if float(frame.get("progress", 0.0)) < 0.0 or float(frame.get("progress", 0.0)) > 1.0:
		_fail("the frame progress is not 0..1: " + str(frame))
	if int(frame.get("phase_start", -1)) != started or int(frame.get("phase_end", -1)) != ends:
		_fail("the frame window does not match the maths window")
	var draw := FightDraw.new()
	var guard := 0
	while String(f.fighters["left"]["phase"]) != "idle" and guard < 80:
		guard += 1
		var st: Dictionary = f.state_for("you")
		var fr: Dictionary = draw.fighter_frame(st["fighters"]["left"], st)
		var clock := int(st.get("clock", 0))
		var pstart := int(fr.get("phase_start", 0))
		var pend := int(fr.get("phase_end", 0))
		if String(fr.get("phase", "idle")) != "idle":
			if clock < pstart or clock > pend:
				_fail("a drawn frame ran past its maths window at " + str(clock))
			if not bool(fr.get("in_window", false)):
				_fail("a frame inside its maths window said it was outside")
		var prog := float(fr.get("progress", 0.0))
		if prog < 0.0 or prog > 1.0:
			_fail("a frame progress left 0..1 at " + str(clock) + ": " + str(prog))
		f.advance(1)
	# a state whose clock is past the window still clamps and reports false
	var late_state: Dictionary = f.state_for("you")
	late_state["clock"] = ends + 5
	late_state["fighters"]["left"]["phase"] = "windup"
	late_state["fighters"]["left"]["phase_start"] = started
	late_state["fighters"]["left"]["phase_end"] = ends
	var late_frame: Dictionary = draw.fighter_frame(late_state["fighters"]["left"], late_state)
	if float(late_frame.get("progress", 0.0)) > 1.0:
		_fail("a frame past the window drew past 1.0")
	if bool(late_frame.get("in_window", true)):
		_fail("a frame past the window said it was in the window")


# --- 10. the same part at another height or time looks different --------


func _test_the_same_part_drawn_differently() -> void:
	var f := _fight(7)
	_reset(f, 0)
	var high_parts: Dictionary = f.base_parts("offence_high")
	high_parts["line"] = "high"
	var low_parts: Dictionary = f.base_parts("offence_high")
	low_parts["line"] = "low"
	var high_id := _inject(f, "left", high_parts)
	var low_id := _inject(f, "left", low_parts)
	f.begin_move("left", "move:" + high_id)
	f.advance(1)
	var state_high: Dictionary = f.state_for("you")
	var draw := FightDraw.new()
	var frame_high: Dictionary = draw.fighter_frame(state_high["fighters"]["left"], state_high)
	var image_high: Image = draw.render(state_high)
	_reset(f, 0)
	f.begin_move("left", "move:" + low_id)
	f.advance(1)
	var state_low: Dictionary = f.state_for("you")
	var frame_low: Dictionary = draw.fighter_frame(state_low["fighters"]["left"], state_low)
	var image_low: Image = draw.render(state_low)
	if String(frame_high.get("line", "")) == String(frame_low.get("line", "")):
		_fail("a high line and a low line have the same drawn line")
	if image_high.get_data() == image_low.get_data():
		_fail("a high line and a low line drew the same picture")
	# the same part at another time in the window is drawn differently
	_reset(f, 0)
	f.begin_move("left", "move:" + high_id)
	var early_state: Dictionary = f.state_for("you")
	var early_frame: Dictionary = draw.fighter_frame(early_state["fighters"]["left"], early_state)
	var early_image: Image = draw.render(early_state)
	f.advance(4)
	var late_state: Dictionary = f.state_for("you")
	var late_frame: Dictionary = draw.fighter_frame(late_state["fighters"]["left"], late_state)
	var late_image: Image = draw.render(late_state)
	if is_equal_approx(
		float(early_frame.get("progress", 0.0)), float(late_frame.get("progress", 0.0))
	):
		_fail("the same part at another time has the same progress")
	if early_image.get_data() == late_image.get_data():
		_fail("the same part at another time drew the same picture")


# --- 11. picks are 10, then 5, then 5, timed to the clock ---------------


func _test_pick_ten_then_five_then_five() -> void:
	var f := _fight(7, [], "vanguard", false)
	if f.pick_stage_for("left") != "start":
		_fail("the start pick is not open at the start")
	if f.offers_for("left", "start").size() != 12:
		_fail("the start offers are not 12: " + str(f.offers_for("left", "start").size()))
	var clock_before := f.clock
	var picked := 0
	var guard := 0
	while picked < 10 and guard < 30:
		guard += 1
		if _pick_offer(f, "left", "start").is_empty():
			break
		picked += 1
	if picked != 10:
		_fail("the player could not pick 10 start moves: " + str(picked))
	if f.clock - clock_before != 10 * Fight.PICK_TICKS:
		_fail("ten picks did not cost ten moments on the clock: " + str(f.clock - clock_before))
	if not f.pick_stage_for("left").is_empty():
		_fail("the start pick stayed open after 10 moves")
	if not bool(f.pick_move("left", "anything").get("ok", true)) == false:
		_fail("an 11th start pick was accepted")
	f.advance(Fight.MID_AT - f.clock)
	if f.pick_stage_for("left") != "middle":
		_fail("the middle pick did not open at the middle: " + f.pick_stage_for("left"))
	if f.offers_for("left", "middle").size() != 7:
		_fail(
			(
				"the middle offers are not a smaller set of 7: "
				+ str(f.offers_for("left", "middle").size())
			)
		)
	var mid_before := f.clock
	_pick_count(f, "left", "middle", 5)
	if (f.fighters["left"]["chosen"]["middle"] as Array).size() != 5:
		_fail("the player could not pick 5 middle moves")
	if f.clock - mid_before != 5 * Fight.PICK_TICKS:
		_fail("five middle picks did not cost their moments: " + str(f.clock - mid_before))
	f.advance(Fight.END_AT - f.clock)
	if f.pick_stage_for("left") != "end":
		_fail("the end pick did not open at the end: " + f.pick_stage_for("left"))
	if f.offers_for("left", "end").size() != 5:
		_fail("the end offers are not 5: " + str(f.offers_for("left", "end").size()))
	var end_before := f.clock
	_pick_count(f, "left", "end", 5)
	if (f.fighters["left"]["chosen"]["end"] as Array).size() != 5:
		_fail("the player could not pick 5 end moves")
	if f.clock - end_before != 5 * Fight.PICK_TICKS:
		_fail("five end picks did not cost their moments: " + str(f.clock - end_before))
	if not f.pick_stage_for("left").is_empty():
		_fail("the end pick stayed open after 5 moves")
	var state: Dictionary = f.state_for("you")
	var chosen: Dictionary = state.get("picks", {}).get("chosen", {})
	if (
		int(chosen.get("start", 0)) != 10
		or int(chosen.get("middle", 0)) != 5
		or int(chosen.get("end", 0)) != 5
	):
		_fail("the state does not show 10-5-5: " + str(chosen))
	# a move built from parts, never from a stored list
	var parts: Dictionary = f.base_parts("offence_high")
	var built: Dictionary = f.build_move(parts)
	if String(built.get("id", "")) != Fight.move_id_for(parts):
		_fail("a move id does not come from its parts")
	var changed: Dictionary = parts.duplicate(true)
	changed["line"] = "low"
	if Fight.move_id_for(changed) == Fight.move_id_for(parts):
		_fail("changing a part did not change the move id")
	if String(f.build_move(changed).get("name", "")) == String(built.get("name", "")):
		_fail("changing a part did not change the move name")
	if String(f.build_move(parts).get("name", "")).contains("punch"):
		_fail("a move comes from a stored punch list")


# --- 12. replay is identical --------------------------------------------


func _test_replay_is_identical() -> void:
	var f := _fight(7, [], "vanguard", false)
	_pick_count(f, "left", "start", 10)
	f.advance(Fight.MID_AT - f.clock)
	_pick_count(f, "left", "middle", 5)
	f.advance(Fight.END_AT - f.clock)
	_pick_count(f, "left", "end", 5)
	var guard := 0
	while not f.finished and guard < 120:
		guard += 1
		if String(f.fighters["left"]["phase"]) == "idle":
			var started := false
			for mid: Variant in _all_chosen(f, "left"):
				if bool(f.begin_move("left", "move:" + String(mid)).get("ok", false)):
					started = true
					break
			if not started:
				if bool(f.begin_move("left", "close").get("ok", false)):
					started = true
			if not started and bool(f.begin_move("left", "brace").get("ok", false)):
				started = true
		f.advance(24)
	if not f.finished:
		_fail("the replay test fight did not finish")
		return
	if not f.result.has("replay"):
		_fail("a finished fight has no replay record")
		return
	var record: Dictionary = f.result.get("replay", {})
	if (record.get("journal", []) as Array).is_empty():
		_fail("the replay record has no journal")
	if String(record.get("log_hash", "")).is_empty():
		_fail("the replay record has no log hash")
	var check: Dictionary = f.replay()
	if not bool(check.get("ok", false)):
		_fail("the same fight did not replay identically: " + str(check))
		return
	if not bool(check.get("same_log", false)):
		_fail("the replay log differs")
	if not bool(check.get("same_result", false)):
		_fail("the replay result differs")
	if (check.get("log", []) as Array) != f.log:
		_fail("the replay log is not the same list")
	# the same seed with the same inputs from scratch gives the same log
	var g := _fight(7, [], "vanguard", false)
	_pick_count(g, "left", "start", 10)
	if g.log != f.log.slice(0, g.log.size()):
		_fail("the same seed and the same picks did not give the same start log")


# --- 13. health, poise, stagger, balance and falls ----------------------


func _test_health_poise_and_stagger() -> void:
	var f := _fight(7)
	if (
		int(f.fighters["left"]["health"]) != Rules.start_health()
		or int(f.fighters["left"]["health"]) != 8
	):
		_fail("health does not start at 8")
	if (
		int(f.fighters["left"]["health_max"]) != Rules.HEALTH_MAX
		or int(f.fighters["left"]["health_max"]) != 10
	):
		_fail("health does not top out at 10")
	if int(f.fighters["left"]["poise"]) != 6:
		_fail("poise does not start at 6")
	if int(f.fighters["left"]["stamina"]) != 10 or int(f.fighters["left"]["balance"]) != 4:
		_fail("stamina or balance does not start at its number")
	_reset(f, 0)
	f.fighters["right"]["poise"] = 1
	f.fighters["left"]["stats"]["might"] = 4
	f.fighters["left"]["skills"]["fight hand to hand"] = 4
	if not _hit_once(f, "strike"):
		_fail("the stagger test strike never landed")
		return
	if int(f.fighters["right"]["poise"]) != 3:
		_fail("staggered poise did not refill to 3: " + str(f.fighters["right"]["poise"]))
	if not bool(f.fighters["right"]["staggered"]):
		_fail("a hit that took poise to 0 did not stagger")
	var lost := false
	for line: String in f.log:
		if line.contains("Staggered") and line.contains("next action is lost"):
			lost = true
	if not lost:
		_fail("the lost action of a staggered fighter is not in the log: " + str(f.log))
	if bool(f.action_check("right", "brace").get("ok", true)):
		_fail("a staggered fighter could act")
	f.advance(Fight.STAGGER_TICKS + 1)
	if bool(f.fighters["right"]["staggered"]):
		_fail("a staggered fighter did not rise after its ticks")
	# balance loss falls the body, and it gets back up after the fall ticks
	_reset(f, 0)
	f.fighters["right"]["balance"] = 1
	f.fighters["left"]["stats"]["might"] = 4
	f.fighters["left"]["skills"]["fight hand to hand"] = 4
	if not _hit_once(f, "strike"):
		_fail("the balance test strike never landed")
		return
	if not bool(f.fighters["right"]["down"]):
		_fail("a hit that took balance to 0 did not drop the body")
	f.advance(Fight.FALL_TICKS + 1)
	if bool(f.fighters["right"]["down"]):
		_fail("a downed body did not rise after its ticks")
	# health at 0 ends the fight with the right winner
	_reset(f, 0)
	f.fighters["right"]["health"] = 1
	f.fighters["left"]["stats"]["might"] = 4
	f.fighters["left"]["skills"]["fight hand to hand"] = 4
	if not _hit_once(f, "strike"):
		_fail("the health test strike never landed")
		return
	if not f.finished or String(f.result.get("reason", "")) != "health":
		_fail("health at 0 did not end the fight")
	if String(f.result.get("winner", "")) != "left":
		_fail("the wrong winner at 0 health: " + str(f.result))
	if int(f.result.get("health", {}).get("right", -1)) != 0:
		_fail("the result does not show 0 health")
	# heavy moves carry momentum and leave more recovery; wet ground slides
	var g := _fight(7)
	_reset(g, 0)
	g.fighters["right"]["health"] = 10
	g.fighters["right"]["health_max"] = 10
	var heavy_parts: Dictionary = g.base_parts("offence_high")
	heavy_parts["weight"] = "heavy"
	var heavy_id := _inject(g, "left", heavy_parts)
	g.begin_move("left", "move:" + heavy_id)
	g.advance(int(g.fighters["left"]["phase_end"]) - g.clock)
	var wet_balance := int(g.fighters["right"]["balance"])
	var dry := _fight(7)
	_reset(dry, 0)
	dry.fighters["right"]["health"] = 10
	dry.fighters["right"]["health_max"] = 10
	dry.fighters["right"]["balance"] = 6
	dry.env["ground"]["condition"] = "dry"
	var heavy2 := _inject(dry, "left", heavy_parts)
	dry.begin_move("left", "move:" + heavy2)
	dry.advance(int(dry.fighters["left"]["phase_end"]) - dry.clock)
	if int(g.fighters["right"]["balance"]) >= 6 and wet_balance >= 6:
		_fail("a heavy move did not cost the defender balance")
	# the chapter's health is untouched by a fight
	var party := _party()
	var before := Rules.health_of(party, "vanguard")
	var h := Fight.new()
	h.start_npc(7, "you", "vanguard", party, roles, rpg_skills)
	h.fighters["right"]["health"] = 1
	h.fighters["left"]["skills"]["fight hand to hand"] = 4
	_reset(h, 0)
	h.fighters["right"]["health"] = 1
	if not _hit_once(h, "strike"):
		_fail("the chapter health test strike never landed")
	if Rules.health_of(party, "vanguard") != before:
		_fail("a fight changed the chapter health")
	if not f.log.is_empty():
		for line: String in f.log:
			if not line.contains("No roll."):
				_fail("a fight log line has no No roll line: " + line)
				break


# --- 14. the log order --------------------------------------------------


func _test_the_log_order() -> void:
	var f := _fight(7)
	_reset(f, 4)
	f.act("left", "close")
	if f.log.is_empty() or not String(f.log[0]).contains(": begins close."):
		_fail("the close begin line is not first: " + str(f.log))
	var closed := false
	for line: String in f.log:
		if line.contains(": close.") and line.contains("Distance is now"):
			closed = true
	if not closed:
		_fail("the close result line is not in the log: " + str(f.log))
	f.act("left", "strike")
	var begin_at := -1
	var result_at := -1
	for i in f.log.size():
		var line := String(f.log[i])
		if line.contains("begins ") and line.contains("Offence High"):
			begin_at = i
		if line.contains("Chance: hit") or line.contains("Miss") or line.contains("Hit for"):
			result_at = i
	if begin_at < 0 or result_at <= begin_at:
		_fail("the strike begin line does not come before its result: " + str(f.log))
	f.act("left", "brace")
	if not _line(f).contains(": brace."):
		_fail("the brace line is not last: " + _line(f))
	for line: String in f.log:
		if not line.begins_with("t=") or not line.contains(". ") or not line.contains("No roll."):
			_fail("a log line is not time, who, what, no roll: " + line)
			break


# --- 15. items ----------------------------------------------------------


func _test_items() -> void:
	var fight_items: Dictionary = {}
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://fight/items.json"))
	if typeof(data) == TYPE_DICTIONARY:
		fight_items = data.get("items", {})
	var rpg_items: Dictionary = Rules.load_items()
	for item_id: String in rpg_items:
		if not fight_items.has(item_id):
			_fail("game/fight/items.json has no fight effect for " + item_id)
	for item_id: String in fight_items:
		if not rpg_items.has(item_id):
			_fail("game/fight/items.json names a new item: " + item_id)
	if rpg_items.size() != 3:
		_fail("the repo should hold three items, not " + str(rpg_items.size()))
	var f := _fight(7, ["item-might"])
	_reset(f, 6)
	f.fighters["left"]["stats"]["might"] = 5
	var answer: Dictionary = f.act("left", "item:item-might")
	if not bool(answer.get("ok", false)):
		_fail("a thrown item did not work at far: " + str(answer))
	var log_has_throw := false
	for line: String in f.log:
		if line.contains("Throw item-might"):
			log_has_throw = true
	if not log_has_throw:
		_fail("the item's own action is not in the log: " + str(f.log))
	var pct: Dictionary = f.percent_for_action("left", "item:item-might")
	var has_bonus := false
	for line: Variant in pct.get("lines", []):
		if String(line).contains("category +"):
			has_bonus = true
	if not has_bonus:
		_fail("the item's own bonus did not land on the percent: " + str(pct.get("lines", [])))
	if bool(f.action_check("left", "item:item-might").get("ok", true)):
		_fail("an item can be used twice in one fight")
	_reset(f, 6)
	f.fighters["left"]["stats"]["might"] = 5
	f.act("left", "item:item-might")
	_reset(f, 6)
	var again: Dictionary = f.act("left", "item:item-might")
	if bool(again.get("ok", true)) or String(again.get("line", "")) != "already used this fight":
		_fail("the second use of an item was not refused: " + str(again))
	var buttons: Array = f.state_for("you").get("buttons", [])
	var found := false
	for button: Dictionary in buttons:
		if String(button.get("id", "")) == "item:item-might":
			found = true
			if (
				not bool(button.get("disabled", false))
				or String(button.get("reason", "")) != "already used this fight"
			):
				_fail("a used item button is not greyed with its reason: " + str(button))
	if not found:
		_fail("a used item has no button")
	var g := _fight(7, ["item-rest"])
	_reset(g, 0)
	g.fighters["left"]["health"] = 3
	g.fighters["left"]["poise"] = 1
	var used: Dictionary = g.act("left", "item:item-rest")
	if not bool(used.get("ok", false)):
		_fail("item-rest could not be used: " + str(used))
	if int(g.fighters["left"]["health"]) != 5 or int(g.fighters["left"]["poise"]) != 3:
		_fail(
			(
				"item-rest did not heal 2 and add poise 2: "
				+ str(g.fighters["left"]["health"])
				+ ", "
				+ str(g.fighters["left"]["poise"])
			)
		)
	var h := _fight(7, ["item-wits"])
	_reset(h, 6)
	var wits_pct: Dictionary = h.percent_for_action("left", "item:item-wits")
	var wits_lines := 0
	for line: Variant in wits_pct.get("lines", []):
		if String(line).contains("category") or String(line).contains("skill"):
			wits_lines += 1
	if wits_lines == 0:
		_fail("item-wits has no bonus shown on its percent")
	var party := _party(["item-might"])
	var k := Fight.new()
	k.start_npc(7, "you", "vanguard", party, roles, rpg_skills)
	_reset(k, 6)
	k.act("left", "item:item-might")
	if not party.get("items", []).has("item-might"):
		_fail("a fight took an item from the chapter party")


# --- 16. props, setup and the seed --------------------------------------


func _test_props_and_the_seed() -> void:
	var props: Array = []
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://fight/props.json"))
	if typeof(data) == TYPE_DICTIONARY:
		props = data.get("props", [])
	if props.size() != 7:
		_fail("props.json holds " + str(props.size()) + " props, not 7")
	var keywords := {
		"car": "car",
		"bench": "bench",
		"bin": "bin",
		"lamp": "lamp post",
		"fence": "fence",
		"hedge": "hedge",
		"pond": "pond",
	}
	var f := _fight(7)
	for prop: Dictionary in props:
		var pid := String(prop.get("id", ""))
		if not keywords.has(pid):
			_fail("an unknown prop is in props.json: " + pid)
			continue
		var action_text := String(prop.get("action", "")).to_lower()
		if not action_text.contains(String(keywords[pid])):
			_fail("the prop action does not name the prop: " + action_text)
		f.setup["props"] = [pid]
		_reset(f, 0)
		var prop_buttons: Array = []
		for button: Dictionary in f.button_defs("left"):
			if String(button.get("id", "")).begins_with("prop:"):
				prop_buttons.append(button)
		if prop_buttons.size() != 1:
			_fail(pid + " does not give exactly one prop action: " + str(prop_buttons.size()))
		elif String(prop_buttons[0].get("id", "")) != "prop:" + pid:
			_fail(pid + " gives another prop's action: " + str(prop_buttons[0]))
		elif not String(prop_buttons[0].get("label", "")).to_lower().contains(
			String(keywords[pid])
		):
			_fail("the prop button label does not name the prop: " + str(prop_buttons[0]))
	f.setup["props"] = ["bench"]
	_reset(f, 0)
	for button: Dictionary in f.button_defs("left"):
		if String(button.get("id", "")) == "prop:car":
			_fail("a prop action not in the setup is still shown")
	var refused: Dictionary = f.act("left", "prop:car")
	if (
		bool(refused.get("ok", true))
		or String(refused.get("line", "")) != "that prop is not in this setup"
	):
		_fail("a prop action not in the setup was accepted: " + str(refused))
	var places: Dictionary = {}
	var place_data: Variant = JSON.parse_string(
		FileAccess.get_file_as_string("res://fight/places.json")
	)
	if typeof(place_data) == TYPE_DICTIONARY:
		places = place_data.get("props", {})
	var map = MapLoader.new()
	map.load_file(TOWN)
	var want_tile := {
		"car": "car",
		"bench": "bench",
		"bin": "bin",
		"lamp": "lamp",
		"fence": "fence",
		"hedge": "grass",
		"pond": "water",
	}
	for pid: String in want_tile:
		if not places.has(pid):
			_fail("places.json has no town place for " + pid)
			continue
		var at: Array = places[pid].get("town_at", [])
		if at.size() != 2:
			_fail("the town place for " + pid + " has no two numbers")
			continue
		var tile: String = map.tile_at(int(at[0]), int(at[1]))
		if tile != String(want_tile[pid]):
			_fail(pid + " is not at a real " + String(want_tile[pid]) + " tile in town: " + tile)
	var one := _fight(4242)
	var two := _fight(4242)
	if one.setup != two.setup:
		_fail("the same seed made two different setups")
	_pick_count(one, "left", "start", 3)
	_pick_count(two, "left", "start", 3)
	if one.log != two.log:
		_fail("the same seed and the same picks made two logs")
	var times := {}
	var seen_props := {}
	for seed_value in range(1, 400):
		var f2 := _fight(seed_value)
		times[String(f2.setup.get("time", ""))] = true
		var pair: Array = f2.setup.get("props", [])
		if pair.size() != 2 or pair[0] == pair[1]:
			_fail("seed " + str(seed_value) + " did not give two different props: " + str(pair))
		for pid: String in pair:
			seen_props[pid] = true
	if times.size() < 3:
		_fail("the seed never picks all three times of day: " + str(times.keys()))
	for pid: String in keywords:
		if not seen_props.has(pid):
			_fail("the seed never picks the prop " + pid)


# --- 17. the opponent ----------------------------------------------------


func _test_the_npc() -> void:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://fight/npc.json"))
	if typeof(data) != TYPE_DICTIONARY:
		_fail("npc.json did not parse")
		return
	var npc: Dictionary = data
	if not String(npc.get("name", "")).begins_with("PLACEHOLDER:"):
		_fail("the opponent name is not a placeholder: " + String(npc.get("name", "")))
	var palette = Palette.new()
	palette.load_file()
	if not palette.has(String(npc.get("colour", ""))):
		_fail("the opponent role colour is not in the palette: " + String(npc.get("colour", "")))
	if int(npc.get("health", 0)) != 8:
		_fail("the opponent health is not 8")
	if int(npc.get("poise", 0)) != 6:
		_fail("the opponent poise is not 6")
	if (npc.get("skills", []) as Array).size() != 1:
		_fail("the opponent does not have exactly one skill")
	if not Rules.load_items().has(String(npc.get("item", ""))):
		_fail("the opponent item is not one of the game's items: " + String(npc.get("item", "")))
	var f := _fight(7)
	_reset(f, 6)
	f.setup["props"] = []
	if f.brain_choice() != "close":
		_fail("the opponent does not close when far: " + f.brain_choice())
	_reset(f, 0)
	f.setup["props"] = []
	if f.brain_choice() != "strike":
		_fail("the opponent does not strike when close: " + f.brain_choice())
	_reset(f, 2)
	f.setup["props"] = []
	if f.brain_choice() != "strike":
		_fail("the opponent does not strike when near: " + f.brain_choice())
	_reset(f, 0)
	f.setup["props"] = []
	f.fighters["right"]["health"] = 5
	if f.brain_choice() != "item:item-might":
		_fail("the opponent does not use its item at health 5: " + f.brain_choice())
	f.fighters["right"]["used_items"] = ["item-might"]
	f.setup["props"] = ["bench"]
	if f.brain_choice() != "prop:bench":
		_fail("the opponent does not use a prop action when hurt: " + f.brain_choice())
	f.fighters["right"]["health"] = 8
	if f.brain_choice() != "strike":
		_fail("the opponent uses a prop action when it is not hurt: " + f.brain_choice())
	f.fighters["right"]["health"] = 3
	f.setup["props"] = []
	if f.brain_choice() != "back_off":
		_fail("the opponent does not back off at health 3: " + f.brain_choice())
	_reset(f, 6)
	f.setup["props"] = []
	f.log = []
	f.fighters["right"]["health"] = 8
	var lines: Array = f.run_brain_turns()
	if lines.is_empty() or not String(f.log[f.log.size() - 1]).contains(": close."):
		_fail("the opponent's brain did not act: " + str(f.log))


# --- 18. the clock ends after twenty rounds -----------------------------


func _test_clock_end_after_twenty_rounds() -> void:
	var f := _fight(7)
	_reset(f, 0)
	f.fighters["left"]["health"] = 6
	f.fighters["right"]["health"] = 4
	f.advance(Fight.MAX_CLOCK)
	if not f.finished:
		_fail("the fight did not end after the clock ran out")
		return
	if String(f.result.get("reason", "")) != "rounds":
		_fail("a full clock fight did not end on rounds: " + str(f.result))
	if int(f.result.get("rounds", 0)) != 20:
		_fail("the full clock fight names " + str(f.result.get("rounds", 0)) + " rounds")
	if String(f.result.get("winner", "")) != "left":
		_fail("the fighter with more health did not win on rounds: " + str(f.result))
	if f.clock != Fight.MAX_CLOCK:
		_fail("the fight ended at clock " + str(f.clock) + ", not " + str(Fight.MAX_CLOCK))


# --- 19. the server owns every number -----------------------------------


func _world(data_path := ""):
	var world = WorldScene.instantiate()
	world.listen = false
	world.chapter_path = CHAPTER
	if data_path.is_empty():
		world.store_data = false
	else:
		world.data_path = data_path
	root.add_child(world)
	if world.rules == null:
		_fail("the world did not start")
	return world


func _client(world, name: String):
	var client = ClientScene.instantiate()
	client.address = ""
	root.add_child(client)
	client.link = func(message: Dictionary) -> void: world.receive(name, message)
	world.links[name] = client.receive_view
	world.rules.join(name, 0)
	world.links[name].call(world.rules.view(name))
	return client


func _to_mark(world, name: String) -> void:
	world.rules.handle(name, "walk", {"to": {"x": 16, "y": 13}}, 0)
	var guard := 0
	while not (world.rules.players[name]["path"] as Array).is_empty() and guard < 50:
		world.rules.step()
		guard += 1


func _fight_snapshot(fight) -> String:
	return (
		JSON
		. stringify(
			{
				"clock": fight.clock,
				"distance": fight.distance_int(),
				"log_size": (fight.log as Array).size(),
				"fighters": fight.fighters,
				"finished": fight.finished,
				"result": fight.result,
			}
		)
	)


func _test_the_server_owns_the_fight() -> void:
	var world = _world()
	var client = _client(world, "A")
	var away: Dictionary = world.receive("A", {"action": "start_fight", "payload": {}, "seq": 1})
	if (
		bool(away.get("changed", false))
		or not (world.rules.view("A").get("fight", {}) as Dictionary).is_empty()
	):
		_fail("a fight started away from the training partner")
	if String(away.get("ignored", "")) != "no one here to train with":
		_fail("a fight away from the partner gave the wrong line: " + str(away.get("ignored", "")))
	_to_mark(world, "A")
	world.rules.handle("A", "press", {}, 2)
	if not bool(world.rules.view("A").get("page", false)):
		_fail("pressing E on the marked tile does not open the chapter")
	world.rules.handle("A", "close", {}, 3)
	world.links["A"].call(world.rules.view("A"))
	world.rules.fixed_fight_seed = 31415
	client.send("start_fight", {})
	if bool(world.rules.view("A").get("page", false)):
		_fail("F on the marked tile opened the chapter page")
	var fight_view: Dictionary = world.rules.view("A").get("fight", {})
	if fight_view.is_empty():
		_fail("F on the marked tile did not start a fight")
		client.link = Callable()
		client.queue_free()
		world.queue_free()
		return
	if String(fight_view.get("mode", "")) != "npc":
		_fail("the fight did not start in npc mode")
	if int(fight_view.get("seed", 0)) != 31415:
		_fail("the server did not pick the fixed seed: " + str(fight_view.get("seed", 0)))
	var setup: Dictionary = fight_view.get("setup", {})
	if String(setup.get("time", "")).is_empty() or (setup.get("props", []) as Array).size() != 2:
		_fail("the fight has no time and two props: " + str(setup))
	if (client.view.get("fight", {}) as Dictionary).is_empty():
		_fail("the client did not get the fight state")
	var fid := String(world.rules.players["A"]["fight_id"])
	var fight = world.rules.fights[fid]
	if fight.fighters.size() != 2:
		_fail("the server fight does not keep both fighters")
	if fight.clock != 0:
		_fail("the fight did not start on clock 0")
	if String(fight_view.get("picks", {}).get("stage", "")) != "start":
		_fail("the start pick is not open in the server fight")
	if (fight_view.get("picks", {}).get("offers", []) as Array).size() != 12:
		_fail("the server fight does not offer 12 start moves")
	# a client that claims a result, number, percent, position or roll is refused
	var before := _fight_snapshot(fight)
	var seq := 100
	var claims := [
		{"action": "fight_action", "payload": {"id": "strike", "result": "hit"}, "seq": seq},
		{"action": "fight_action", "payload": {"id": "strike", "health": 99}, "seq": seq + 1},
		{"action": "fight_action", "payload": {"id": "strike", "roll": 6}, "seq": seq + 2},
		{"action": "fight_move", "payload": {"id": "brace", "distance": 0}, "seq": seq + 3},
		{"action": "fight_move", "payload": {"id": "brace", "damage": 99}, "seq": seq + 4},
		{"action": "fight_move", "payload": {"id": "brace", "percent": 99}, "seq": seq + 5},
		{"action": "fight_pick", "payload": {"id": "x", "stamina": 99}, "seq": seq + 6},
		{"action": "fight_press", "payload": {"clock": 10}, "seq": seq + 7},
		{"action": "fight_tick", "payload": {"ticks": 50}, "seq": seq + 8},
		{"action": "fight_result", "payload": {"winner": "left"}, "seq": seq + 9},
		{"action": "fight_health", "payload": {"health": 10}, "seq": seq + 10},
		{"action": "fight_position", "payload": {"distance": 0}, "seq": seq + 11},
		{"action": "fight_stamina", "payload": {"stamina": 10}, "seq": seq + 12},
		{"action": "fight_percent", "payload": {"hit": 99}, "seq": seq + 13},
		{"action": "fight_clock", "payload": {"clock": 0}, "seq": seq + 14},
		{"action": "fight_seed", "payload": {"seed": 1}, "seq": seq + 15},
		{"action": "fight_roll", "payload": {"die": 6}, "seq": seq + 16},
		{"action": "roll", "payload": {"role": "vanguard", "die": 6}, "seq": seq + 17},
		{"action": "set_result", "payload": {"winner": "left"}, "seq": seq + 18},
	]
	for claim: Dictionary in claims:
		var answer: Dictionary = world.receive("A", claim)
		if String(answer.get("ignored", "")) != Fight.SERVER_OWNS:
			_fail(
				(
					"a claimed number was not refused with one line: "
					+ String(claim.get("action", ""))
					+ " -> "
					+ String(answer.get("ignored", ""))
				)
			)
		if _fight_snapshot(fight) != before:
			_fail("a claimed number changed the fight: " + str(claim.get("payload", {})))
			break
	var wrong: Dictionary = world.receive(
		"A", {"action": "fight_action", "payload": {"id": "brace", "target": "nobody"}, "seq": 300}
	)
	if String(wrong.get("ignored", "")) != "no such target":
		_fail("a wrong target was not refused: " + String(wrong.get("ignored", "")))
	# a wrong move built from parts is refused
	var bad_parts: Dictionary = fight.base_parts("offence_high")
	var bad: Dictionary = world.receive(
		"A",
		{"action": "fight_move", "payload": {"id": "move:notmine", "parts": bad_parts}, "seq": 301}
	)
	if String(bad.get("ignored", "")) != "that move is not yours":
		_fail("a move from someone else's parts was not refused: " + String(bad.get("ignored", "")))
	# a pick sends only the id, and the clock costs the pick
	var offer_id := ""
	for card: Dictionary in fight_view.get("picks", {}).get("offers", []):
		if not bool(card.get("disabled", false)):
			offer_id = String(card.get("id", ""))
			break
	var old_clock := int(fight.clock)
	var old_log := (fight.log as Array).size()
	client.send("fight_pick", {"id": offer_id})
	var picked_view: Dictionary = client.view.get("fight", {})
	if int(picked_view.get("clock", 0)) != old_clock + Fight.PICK_TICKS:
		_fail(
			(
				"a pick did not cost its moment on the server clock: "
				+ str(picked_view.get("clock", 0))
			)
		)
	if (picked_view.get("log", []) as Array).size() <= old_log:
		_fail("a pick was not written to the log")
	# the server's fixed tick advances the clock by one and sends the new view
	var before_tick := int(client.view.get("fight", {}).get("clock", 0))
	world.advance_fights(1.0 / float(WorldRulesScript.FIGHT_TICK_RATE_HZ))
	var ticked_view: Dictionary = client.view.get("fight", {})
	if int(ticked_view.get("clock", 0)) != before_tick + 1:
		_fail("a server tick did not advance the clock on the client: " + str(ticked_view.get("clock", 0)))
	if int(ticked_view.get("clock", 0)) != old_clock + Fight.PICK_TICKS + 1:
		_fail("a server tick did not advance the clock on the server: " + str(ticked_view.get("clock", 0)))
	# a move sent with its parts works and the server keeps the numbers
	var before_move := (fight.log as Array).size()
	client.send("fight_move", {"id": "brace"})
	var moved_view: Dictionary = client.view.get("fight", {})
	if (moved_view.get("log", []) as Array).size() <= before_move:
		_fail("a move did not write a new log line")
	var new_lines: Array = moved_view.get("last_log", [])
	var names_action := false
	for line: Variant in new_lines:
		if String(line).contains("brace"):
			names_action = true
	if new_lines.is_empty() or not names_action:
		_fail("the new log line does not name the action: " + str(new_lines))
	if JSON.stringify(world.rules.view("A").get("fight", {})) != JSON.stringify(moved_view):
		_fail("the client view and the server view differ")
	# a press outside the parry window is refused with its reason
	var denied: Dictionary = world.receive(
		"A", {"action": "fight_press", "payload": {}, "seq": 500}
	)

	if String(denied.get("ignored", "")) == "":
		_fail("a press with no tell was accepted")
	var early: Dictionary = world.receive("A", {"action": "fight_close", "payload": {}, "seq": 501})

	if not bool(early.get("changed", false)):
		_fail("an unfinished fight was not left cleanly")
	if not (world.rules.view("A").get("fight", {}) as Dictionary).is_empty():
		_fail("leaving did not close the fight")
	client.link = Callable()
	client.queue_free()
	world.queue_free()


# --- 20. the log is saved; an old save loads ----------------------------


func _account_client(world, peer: int):
	var client = ClientScene.instantiate()
	client.address = ""
	root.add_child(client)
	client.link = func(message: Dictionary) -> void: world.request(peer, message)
	world.login_links[peer] = client.receive_login
	return client


func _sign_in(world, peer: int, email: String, password: String, name: String):
	var client = _account_client(world, peer)
	client.send("create_account", {"email": email, "password": password})
	client.send("create_character", {"name": name})
	var id := ""
	for entry: Dictionary in client.characters:
		if String(entry.get("name", "")) == name:
			id = String(entry.get("id", ""))
	if id.is_empty():
		_fail("the test character was not made")
		return client
	client.send("enter", {"character": id})
	return client


func _test_the_log_is_saved_and_an_old_save_loads() -> void:
	var world = _world(base + "/save")
	var client = _sign_in(world, 1, "a@example.com", "correct horse", "Rook")
	var id := String(world.rules.players.get("Rook", {}).get("character", ""))
	if id.is_empty():
		_fail("the test character did not enter")
	world.links["Rook"] = client.receive_view
	client.send("walk", {"to": {"x": 16, "y": 13}})
	var guard := 0
	while not (world.rules.players["Rook"]["path"] as Array).is_empty() and guard < 50:
		world.rules.step()
		guard += 1
	world.rules.fixed_fight_seed = 2718
	var seq := int(client.seq)
	seq += 1
	var start_answer: Dictionary = world.rules.handle("Rook", "start_fight", {}, seq)
	if (start_answer.get("view", {}).get("fight", {}) as Dictionary).is_empty():
		_fail("the server fight did not start for the save test")
		world.queue_free()
		return
	guard = 0
	while guard < 1500:
		var fv: Dictionary = world.rules.view("Rook").get("fight", {})
		if fv.is_empty() or bool(fv.get("finished", false)):
			break
		var stage := String(fv.get("picks", {}).get("stage", ""))
		seq += 1
		if not stage.is_empty():
			var pick := ""
			for card: Dictionary in fv.get("picks", {}).get("offers", []):
				if not bool(card.get("disabled", false)):
					pick = String(card.get("id", ""))
					break
			if pick.is_empty():
				_fail("the server fight offered no pickable move at " + stage)
				break
			world.rules.handle("Rook", "fight_pick", {"id": pick}, seq)
		else:
			world.rules.players["Rook"]["seq"] = seq
			world.rules.advance_fights(1.0 / float(WorldRulesScript.FIGHT_TICK_RATE_HZ))
			if world.rules.take_fight_tick_recorded():
				world.rules.save_all()
		guard += 1
	var final_view: Dictionary = world.rules.view("Rook").get("fight", {})
	client.receive_view(world.rules.view("Rook"))
	if not bool(final_view.get("finished", false)):
		_fail("the fight did not finish when played to the end")
		world.queue_free()
		return
	var final_log: Array = final_view.get("log", [])
	if final_log.is_empty():
		_fail("the result screen has no log")
	var result: Dictionary = final_view.get("result", {})
	if String(result.get("reason", "")) == "":
		_fail("the result screen has no result: " + str(result))
	for line: String in final_log:
		if not line.begins_with("t="):
			_fail("a log line does not start with the time: " + line)
			break
		if not (
			line.contains(": vanguard: ")
			or line.contains(": PLACEHOLDER: Training Partner: ")
			or line.contains(": PLACEHOLDER: Foe: ")
		):
			_fail("a log line does not name who: " + line)
			break
		if not line.contains(". ") or not line.contains("No roll."):
			_fail("a log line has no detail or no No roll line: " + line)
			break
	if (
		not result.has("replay")
		or (result.get("replay", {}).get("journal", []) as Array).is_empty()
	):
		_fail("the saved result does not hold the replay journal")
	if final_view.has("picks"):
		var chosen: Dictionary = final_view.get("picks", {}).get("chosen", {})
		if (
			int(chosen.get("start", 0)) != 10
			or int(chosen.get("middle", 0)) != 5
			or int(chosen.get("end", 0)) != 5
		):
			_fail("the played fight did not pick 10-5-5: " + str(chosen))
	var doc: Dictionary = world.store.read_json(world.store.character_path(id))
	if not doc.has("fight_log") or (doc.get("fight_log", []) as Array).size() != final_log.size():
		_fail("the fight log was not saved with the character")
	if not doc.has("last_fight") or String(doc.get("last_fight", {}).get("winner", "x")) == "x":
		_fail("the last fight result was not saved with the character")
	if not doc.get("last_fight", {}).has("replay"):
		_fail("the saved last fight has no replay")
	if client.view.get("fight", {}).is_empty():
		_fail("the result screen closed itself")
	client.seq = seq
	seq += 1
	client.send("fight_close", {})
	if not (client.view.get("fight", {}) as Dictionary).is_empty():
		_fail("the result screen did not close back to the town")
	var store = world.store
	world.queue_free()
	await process_frame
	doc = store.read_json(store.character_path(id))
	doc.erase("fight_log")
	doc.erase("last_fight")
	doc.erase("session_id")
	doc.erase("login_time")
	doc.erase("last_seen")
	store.write_json(store.character_path(id), doc)
	var again = _world(base + "/save")
	var back = _account_client(again, 2)
	back.send("login", {"email": "a@example.com", "password": "correct horse"})
	back.send("enter", {"character": id})
	again.links["Rook"] = back.receive_view
	if not bool(back.login_result.get("ok", false)):
		_fail("an old save did not load: " + String(back.login_result.get("line", "")))
		again.queue_free()
		return
	if not (again.rules.players["Rook"]["fight_log"] as Array).is_empty():
		_fail("an old save grew a fight log")
	if not (again.rules.players["Rook"]["last_fight"] as Dictionary).is_empty():
		_fail("an old save grew a last fight")
	again.queue_free()


# --- 21. two modes and pvp challenges -----------------------------------


func _pvp_pair(path: String, setup_seed := 31415) -> Dictionary:
	var world = _world(path)
	world.now_override = 1000.0
	var a = _sign_in(world, 1, "a@example.com", "correct horse", "Rook")
	var b = _sign_in(world, 2, "b@example.com", "correct horse", "Wren")
	world.links["Rook"] = a.receive_view
	world.links["Wren"] = b.receive_view
	world.rules.fixed_fight_seed = setup_seed
	return {
		"world": world,
		"a": a,
		"b": b,
		"a_id": String(world.rules.players.get("Rook", {}).get("character", "")),
		"b_id": String(world.rules.players.get("Wren", {}).get("character", "")),
	}


## Advances one server fight tick for tests that used to send fight_tick. The
## server owns the clock; this helper steps it directly and redraws clients when
## asked.
func _server_tick(world, name: String, redraw := false) -> Dictionary:
	var seq := int(world.rules.players.get(name, {}).get("seq", 0)) + 1
	if world.rules.players.has(name):
		world.rules.players[name]["seq"] = seq
	var p: Dictionary = world.rules.players.get(name, {})
	var fid := String(p.get("fight_id", ""))
	var fight = world.rules.fights.get(fid, null)
	if fight == null:
		return {"view": world.rules.view(name), "changed": false, "ignored": WorldRulesScript.FIGHT_OVER_LINE}
	if bool(fight.get("finished")) and bool(fight.get("recorded")):
		return {"view": world.rules.view(name), "changed": false, "ignored": WorldRulesScript.FIGHT_OVER_LINE}
	var delta := 1.0 / float(WorldRulesScript.FIGHT_TICK_RATE_HZ)
	var ticked := false
	if redraw:
		ticked = world.advance_fights(delta)
	else:
		ticked = world.rules.advance_fights(delta)
		if world.rules.take_fight_tick_recorded():
			world.rules.save_all()
	var out: Dictionary = {
		"view": world.rules.view(name),
		"changed": ticked,
		"ignored": "",
	}
	var fight_view: Dictionary = out["view"].get("fight", {})
	if not fight_view.is_empty():
		out["fight_lines"] = (fight_view.get("last_log", []) as Array).duplicate()
		if bool(fight_view.get("finished", false)):
			out["result_line"] = String(fight_view.get("result_line", ""))
	return out


## One request through the real server path, with the next sequence number.
func _ask(world, name: String, action: String, payload: Dictionary) -> Dictionary:
	if action == "fight_tick":
		return _server_tick(world, name, true)
	var seq := int(world.rules.players.get(name, {}).get("seq", 0)) + 1
	return world.receive(name, {"action": action, "payload": payload, "seq": seq})


## One request straight to the rules, without redrawing clients on every tick.
func _rule_ask(world, name: String, action: String, payload: Dictionary) -> Dictionary:
	if action == "fight_tick":
		return _server_tick(world, name, false)
	var seq := int(world.rules.players.get(name, {}).get("seq", 0)) + 1
	return world.rules.handle(name, action, payload, seq)


func _free_pvp(pair: Dictionary) -> void:
	for key: String in ["a", "b"]:
		if pair.has(key) and pair[key] != null:
			pair[key].link = Callable()
			pair[key].queue_free()
	if pair.has("world") and pair["world"] != null:
		pair["world"].queue_free()


func _start_pvp_pair(world) -> Dictionary:
	var asked: Dictionary = _ask(world, "Rook", "fight_challenge", {"target": "Wren"})
	if String(asked.get("ignored", "")) != "":
		return asked
	return _ask(world, "Wren", "fight_answer", {"accept": true})


func _test_two_modes_and_pvp_rules() -> void:
	var party_a := _party()
	var party_b := Rules.new_party(["weaver"], roles, {})
	var f := Fight.new()
	var ok: bool = f.start_pvp(
		42, "A", "vanguard", party_a, "B", "weaver", party_b, roles, rpg_skills
	)
	if not ok or f.mode != "pvp":
		_fail("the engine does not start a pvp fight")
		return
	if f.fighter_of("A") != "left" or f.fighter_of("B") != "right":
		_fail("the pvp fight does not hold both owners")
	f.auto_npc = false
	f.set_distance(0)
	var b_view: Dictionary = f.state_for("B")
	if String(b_view.get("you", "")) != "right":
		_fail("the second player is not on the right")
	var a_view: Dictionary = f.state_for("A")
	if not (a_view.get("picks", {}) as Dictionary).has("offers"):
		_fail("the pvp state has no pick offers")
	# in real time both sides are open at once; no turn waits
	var left_answer: Dictionary = f.begin_move("left", "brace")
	var right_answer: Dictionary = f.begin_move("right", "brace")
	if not bool(left_answer.get("ok", false)) or not bool(right_answer.get("ok", false)):
		_fail("both pvp sides cannot start a move in real time: " + str(left_answer))
	if (
		String(f.fighters["left"]["phase"]) != "windup"
		or String(f.fighters["right"]["phase"]) != "windup"
	):
		_fail("the pvp fighters do not both wind up")
	# the old refusal is gone: a player target opens a challenge instead
	var pair: Dictionary = _pvp_pair(base + "/pvp_mode")
	var world = pair["world"]
	var target_ans: Dictionary = _ask(world, "Rook", "start_fight", {"target": "Wren"})
	if String(target_ans.get("ignored", "")) != "":
		_fail("start_fight on a player was refused: " + str(target_ans.get("ignored", "")))
	if (world.rules.view("Rook").get("challenge", {}) as Dictionary).is_empty():
		_fail("start_fight on a player did not make a challenge")
	if not (world.rules.view("Rook").get("fight", {}) as Dictionary).is_empty():
		_fail("a challenge started the fight before an answer")
	var mode_ans: Dictionary = _ask(world, "Rook", "start_fight", {"mode": "pvp"})
	if String(mode_ans.get("ignored", "")) != "name a player to challenge":
		_fail("pvp mode without a target did not ask who: " + str(mode_ans.get("ignored", "")))
	_free_pvp(pair)


func _test_pvp_challenge_accept_decline_expiry_and_far() -> void:
	var pair: Dictionary = _pvp_pair(base + "/pvp_flow")
	var world = pair["world"]
	# too far: move Wren away from Rook
	world.rules.players["Wren"]["x"] = 0
	world.rules.players["Wren"]["y"] = 0
	var far: Dictionary = _ask(world, "Rook", "fight_challenge", {"target": "Wren"})
	if String(far.get("ignored", "")) != "too far to fight":
		_fail("a far challenge was not refused: " + str(far.get("ignored", "")))
	world.rules.players["Wren"]["x"] = 17
	world.rules.players["Wren"]["y"] = 14
	# decline says the exact line
	var sent: Dictionary = _ask(world, "Rook", "fight_challenge", {"target": "Wren"})
	if String(sent.get("ignored", "")) != "":
		_fail("a near challenge was refused: " + str(sent.get("ignored", "")))
	if (world.rules.view("Wren").get("challenge", {}) as Dictionary).is_empty():
		_fail("the challenged player does not see the challenge")
	var no: Dictionary = _ask(world, "Wren", "fight_answer", {"accept": false})
	if String(no.get("ignored", "")) != "challenge declined":
		_fail("a declined challenge did not say the exact line: " + str(no.get("ignored", "")))
	# unanswered for 20 seconds expires with the exact line
	sent = _ask(world, "Rook", "fight_challenge", {"target": "Wren"})
	world.now_override = 1020.0
	var late: Dictionary = _ask(world, "Wren", "fight_answer", {"accept": true})
	if String(late.get("ignored", "")) != "challenge expired":
		_fail("an expired challenge did not say the exact line: " + str(late.get("ignored", "")))
	if not (world.rules.view("Rook").get("fight", {}) as Dictionary).is_empty():
		_fail("an expired challenge started a fight")
	# accept starts one server fight with both sides
	world.now_override = 1030.0
	var yes: Dictionary = _start_pvp_pair(world)
	if String(yes.get("ignored", "")) != "":
		_fail("an accepted challenge was refused: " + str(yes.get("ignored", "")))
	var a_view: Dictionary = world.rules.view("Rook").get("fight", {})
	var b_view: Dictionary = world.rules.view("Wren").get("fight", {})
	if a_view.is_empty() or b_view.is_empty():
		_fail("the accepted fight did not reach both players")
		return
	if String(a_view.get("mode", "")) != "pvp" or String(b_view.get("mode", "")) != "pvp":
		_fail("the accepted fight is not pvp")
	if String(a_view.get("you", "")) != "left" or String(b_view.get("you", "")) != "right":
		_fail("the two players do not own opposite sides")
	if int(a_view.get("seed", -1)) != int(b_view.get("seed", -2)):
		_fail("the two players see different seeds")
	if int(a_view.get("clock", -1)) != 0:
		_fail("the pvp fight did not start on clock 0")
	for view_one: Dictionary in [a_view, b_view]:
		var offers: Array = view_one.get("picks", {}).get("offers", [])
		if offers.size() != 12:
			_fail("a pvp side has no 12 start offers: " + str(offers.size()))
			continue
		if String((offers[0] as Dictionary).get("percent_line", "")).is_empty():
			_fail("a pvp pick card shows no percents")
	# the client views also carry the fight state
	if (pair["a"].view.get("fight", {}) as Dictionary).is_empty():
		_fail("the first client did not get the pvp fight state")
	if (pair["b"].view.get("fight", {}) as Dictionary).is_empty():
		_fail("the second client did not get the pvp fight state")
	_free_pvp(pair)


func _test_pvp_own_side_and_claimed_numbers() -> void:
	var pair: Dictionary = _pvp_pair(base + "/pvp_side")
	var world = pair["world"]
	_start_pvp_pair(world)
	var a_view: Dictionary = world.rules.view("Rook").get("fight", {})
	var b_view: Dictionary = world.rules.view("Wren").get("fight", {})
	if a_view.is_empty() or b_view.is_empty():
		_fail("the side test fight did not start")
		return
	var fid := String(world.rules.players["Rook"].get("fight_id", ""))
	var fight = world.rules.fights[fid]
	var before := JSON.stringify([fight.log, fight.clock, fight.fighters])
	var b_move := ""
	for card: Dictionary in b_view.get("picks", {}).get("offers", []):
		if not bool(card.get("disabled", false)):
			b_move = String(card.get("id", ""))
			break
	var other_pick: Dictionary = _ask(world, "Rook", "fight_pick", {"id": b_move, "side": "right"})
	if String(other_pick.get("ignored", "")) != "you move only your own fighter":
		_fail("a pick for the other side was not refused: " + str(other_pick.get("ignored", "")))
	var other_target: Dictionary = _ask(
		world, "Rook", "fight_move", {"id": "brace", "target": "Wren"}
	)
	if String(other_target.get("ignored", "")) != "you move only your own fighter":
		_fail("a move for the other side was not refused: " + str(other_target.get("ignored", "")))
	if JSON.stringify([fight.log, fight.clock, fight.fighters]) != before:
		_fail("a refused other-side pick changed the fight")
	# a claimed number from the second player is refused too
	var claim: Dictionary = _ask(world, "Wren", "fight_clock", {"clock": 0})
	if String(claim.get("ignored", "")) != Fight.SERVER_OWNS:
		_fail("a claimed number from the second player was accepted: " + str(claim))
	var seed_claim: Dictionary = _ask(world, "Wren", "fight_move", {"id": "brace", "seed": 1})
	if String(seed_claim.get("ignored", "")) != Fight.SERVER_OWNS:
		_fail("a claimed seed from the second player was accepted: " + str(seed_claim))
	_free_pvp(pair)


func _test_pvp_auto_pick_replay_and_result_save() -> void:
	var pair: Dictionary = _pvp_pair(base + "/pvp_auto")
	var world = pair["world"]
	_start_pvp_pair(world)
	var fid := String(world.rules.players["Rook"].get("fight_id", ""))
	var fight = world.rules.fights[fid]
	var guard := 0
	while not bool(fight.finished) and guard < 700:
		guard += 1
		_rule_ask(world, "Rook", "fight_tick", {})
	if not bool(fight.finished):
		_fail("the pvp fight did not finish when ticked to the end")
		return
	for side: String in ["left", "right"]:
		var chosen: Dictionary = fight.fighters[side]["chosen"]
		if (
			(chosen["start"] as Array).size() != 10
			or (chosen["middle"] as Array).size() != 5
			or (chosen["end"] as Array).size() != 5
		):
			_fail("auto-pick did not fill 10-5-5 for " + side + ": " + str(chosen))
	var phrase := "no pick, so the fight took the quickest option"
	var found := false
	for line: Variant in fight.log:
		if String(line).contains(phrase):
			found = true
			break
	if not found:
		_fail("the log has no line saying the server took the quickest option")
	var a_view: Dictionary = world.rules.view("Rook").get("fight", {})
	var b_view: Dictionary = world.rules.view("Wren").get("fight", {})
	if JSON.stringify(a_view.get("result", {})) != JSON.stringify(b_view.get("result", {})):
		_fail("the two players got different results")
	if JSON.stringify(a_view.get("log", [])) != JSON.stringify(b_view.get("log", [])):
		_fail("the two players got different fight logs")
	var replay: Dictionary = fight.replay()
	if not bool(replay.get("ok", false)):
		_fail("the pvp fight did not replay to the same result: " + str(replay))
	if JSON.stringify(replay.get("log", [])) != JSON.stringify(fight.log):
		_fail("the pvp replay log differs from the fight log")
	_free_pvp(pair)


func _test_pvp_only_the_winner_keeps_the_log() -> void:
	var pair: Dictionary = _pvp_pair(base + "/pvp_winner")
	var world = pair["world"]
	_start_pvp_pair(world)
	var fid := String(world.rules.players["Rook"].get("fight_id", ""))
	var fight = world.rules.fights[fid]
	# Bring the right side to 0 health, then let a server tick record the result.
	fight.fighters["right"]["health"] = 0
	fight._check_health_end()
	_ask(world, "Rook", "fight_tick", {})
	var a_view: Dictionary = world.rules.view("Rook").get("fight", {})
	var b_view: Dictionary = world.rules.view("Wren").get("fight", {})
	if not bool(a_view.get("finished", false)) or not bool(b_view.get("finished", false)):
		_fail("the finished winner test fight did not end for both players")
		return
	var result: Dictionary = a_view.get("result", {})
	if String(result.get("winner", "")) != "left":
		_fail("the winner test did not name the left side: " + str(result))
	for side_key: String in ["left", "right"]:
		if int(result.get("health", {}).get(side_key, -1)) < 0:
			_fail("the result has negative health")
	# saved with the characters
	var winner_doc: Dictionary = world.store.load_character(String(pair["a_id"]))
	var loser_doc: Dictionary = world.store.load_character(String(pair["b_id"]))
	if (winner_doc.get("fight_log", []) as Array).size() != fight.log.size():
		_fail("the winner did not keep the fight log")
	if not winner_doc.get("last_fight", {}).has("winner"):
		_fail("the winner has no last_fight result")
	if not loser_doc.get("last_fight", {}).has("winner"):
		_fail("the loser did not get last_fight with the result")
	if not (loser_doc.get("fight_log", []) as Array).is_empty():
		_fail("the loser kept a fight log: " + str(loser_doc.get("fight_log", [])))
	if int(loser_doc.get("last_fight", {}).get("health", {}).get("right", -1)) < 0:
		_fail("the loser's saved result has health below 0")
	if not (world.rules.players["Wren"].get("fight_log", []) as Array).is_empty():
		_fail("the loser kept the fight result in live memory")
	_free_pvp(pair)


func _pvp_offer_percent(pair: Dictionary, name: String) -> Dictionary:
	var view_one: Dictionary = pair["world"].rules.view(name).get("fight", {})
	var offers: Array = view_one.get("picks", {}).get("offers", [])
	if offers.is_empty():
		return {}
	return (offers[0] as Dictionary).get("percents", {})


func _set_saved_skill(world, character_id: String, level: int) -> void:
	var doc: Dictionary = world.store.load_character(character_id)
	var role := String(world.rules.players["Wren"].get("role", ""))
	if not doc.get("party", {}).has("characters"):
		doc["party"]["characters"] = {}
	if not doc["party"]["characters"].has(role):
		doc["party"]["characters"][role] = {}
	if not doc["party"]["characters"][role].has("skills"):
		doc["party"]["characters"][role]["skills"] = {}
	doc["party"]["characters"][role]["skills"]["fight hand to hand"] = {"uses": 0, "level": level}
	world.store.save_character(doc)


func _set_saved_items(world, character_id: String, item_ids: Array) -> void:
	var doc: Dictionary = world.store.load_character(character_id)
	doc["party"]["items"] = item_ids.duplicate()
	world.store.save_character(doc)


## Sends the challenge, lets the test change the saved file, then accepts it.
func _start_pvp_after_edit(world, edit: Callable) -> void:
	var asked: Dictionary = _ask(world, "Rook", "fight_challenge", {"target": "Wren"})
	if String(asked.get("ignored", "")) != "":
		_fail("the percent test challenge was refused: " + str(asked.get("ignored", "")))
		return
	edit.call()
	var yes: Dictionary = _ask(world, "Wren", "fight_answer", {"accept": true})
	if String(yes.get("ignored", "")) != "":
		_fail("the percent test accept was refused: " + str(yes.get("ignored", "")))


func _test_pvp_skill_and_items_change_percents() -> void:
	var base_pair: Dictionary = _pvp_pair(base + "/pvp_pct_base", 30)
	_start_pvp_pair(base_pair["world"])
	var base_b: Dictionary = _pvp_offer_percent(base_pair, "Wren")
	var base_a: Dictionary = _pvp_offer_percent(base_pair, "Rook")
	if base_b.is_empty() or base_a.is_empty():
		_fail("the percent test fight has no offers")
		return
	_free_pvp(base_pair)
	# higher skill on Wren's saved character raises all three percents
	var skill_pair: Dictionary = _pvp_pair(base + "/pvp_pct_skill", 30)
	var skill_world = skill_pair["world"]
	_start_pvp_after_edit(
		skill_world, func() -> void: _set_saved_skill(skill_world, String(skill_pair["b_id"]), 5)
	)
	var skill_b: Dictionary = _pvp_offer_percent(skill_pair, "Wren")
	var skill_a: Dictionary = _pvp_offer_percent(skill_pair, "Rook")
	for key: String in ["hit", "block", "parry"]:
		if int(skill_b.get(key, 0)) <= int(base_b.get(key, 0)):
			_fail(
				(
					"higher skill did not raise Wren's "
					+ key
					+ ": "
					+ str(base_b.get(key, 0))
					+ " -> "
					+ str(skill_b.get(key, 0))
				)
			)
	if JSON.stringify(skill_a) != JSON.stringify(base_a):
		_fail(
			(
				"Wren's higher skill changed Rook's own percents: "
				+ str(base_a)
				+ " vs "
				+ str(skill_a)
			)
		)
	_free_pvp(skill_pair)
	# a carried item on Wren's saved character also changes all three percents
	var item_pair: Dictionary = _pvp_pair(base + "/pvp_pct_item", 30)
	var item_world = item_pair["world"]
	_start_pvp_after_edit(
		item_world,
		func() -> void: _set_saved_items(item_world, String(item_pair["b_id"]), ["item-might"])
	)
	var item_b: Dictionary = _pvp_offer_percent(item_pair, "Wren")
	for key: String in ["hit", "block", "parry"]:
		if int(item_b.get(key, 0)) <= int(base_b.get(key, 0)):
			_fail(
				(
					"a carried item did not raise Wren's "
					+ key
					+ ": "
					+ str(base_b.get(key, 0))
					+ " -> "
					+ str(item_b.get(key, 0))
				)
			)
	_free_pvp(item_pair)


# --- 21b. online two-player fight rules ---------------------------------


func _test_pvp_both_must_agree_and_be_in_reach() -> void:
	var pair: Dictionary = _pvp_pair(base + "/pvp_agree", 30)
	var world = pair["world"]
	var asked: Dictionary = _ask(world, "Rook", "fight_challenge", {"target": "Wren"})
	if String(asked.get("ignored", "")) != "":
		_fail("a near challenge was refused: " + str(asked.get("ignored", "")))
	if (world.rules.view("Rook").get("challenge", {}) as Dictionary).is_empty():
		_fail("the challenge was not shown to its sender")
	if not (world.rules.view("Rook").get("fight", {}) as Dictionary).is_empty():
		_fail("one player started a fight without the other agreeing")
	if not (world.rules.view("Wren").get("fight", {}) as Dictionary).is_empty():
		_fail("one player started a fight for the other before an answer")
	if not (pair["b"].view.get("fight", {}) as Dictionary).is_empty():
		_fail("the other client got a fight before agreeing")
	var self_yes: Dictionary = _ask(world, "Rook", "fight_answer", {"accept": true})
	if String(self_yes.get("ignored", "")) != "no challenge":
		_fail("the challenger could answer his own challenge: " + str(self_yes.get("ignored", "")))
	if not (world.rules.view("Rook").get("fight", {}) as Dictionary).is_empty():
		_fail("the challenger started the fight alone")
	var no: Dictionary = _ask(world, "Wren", "fight_answer", {"accept": false})
	if String(no.get("ignored", "")) != "challenge declined":
		_fail("a declined challenge gave the wrong line: " + str(no.get("ignored", "")))
	if (
		not (world.rules.view("Rook").get("fight", {}) as Dictionary).is_empty()
		or not (world.rules.view("Wren").get("fight", {}) as Dictionary).is_empty()
	):
		_fail("a declined challenge started a fight")
	world.rules.players["Wren"]["x"] = 0
	world.rules.players["Wren"]["y"] = 0
	var far: Dictionary = _ask(world, "Rook", "fight_challenge", {"target": "Wren"})
	if String(far.get("ignored", "")) != "too far to fight":
		_fail("a far challenge gave the wrong line: " + str(far.get("ignored", "")))
	if not (world.rules.view("Rook").get("challenge", {}) as Dictionary).is_empty():
		_fail("a far challenge was opened")
	world.rules.players["Wren"]["x"] = 17
	world.rules.players["Wren"]["y"] = 14
	var sent: Dictionary = _ask(world, "Rook", "fight_challenge", {"target": "Wren"})
	if String(sent.get("ignored", "")) != "":
		_fail("a second near challenge was refused: " + str(sent.get("ignored", "")))
	var yes: Dictionary = _ask(world, "Wren", "fight_answer", {"accept": true})
	if String(yes.get("ignored", "")) != "":
		_fail("an accepted challenge was refused: " + str(yes.get("ignored", "")))
	var a_view: Dictionary = world.rules.view("Rook").get("fight", {})
	var b_view: Dictionary = world.rules.view("Wren").get("fight", {})
	if a_view.is_empty() or b_view.is_empty() or String(a_view.get("mode", "")) != "pvp":
		_fail("both players agreeing did not start one pvp fight")
	_free_pvp(pair)


func _test_pvp_out_of_window_reach_stamina_and_fake_numbers() -> void:
	var pair: Dictionary = _pvp_pair(base + "/pvp_refuse", 30)
	var world = pair["world"]
	_start_pvp_pair(world)
	var fid := String(world.rules.players["Rook"].get("fight_id", ""))
	var fight = world.rules.fights.get(fid, null)
	if fight == null:
		_fail("the refusal test pvp fight did not start")
		_free_pvp(pair)
		return
	var before := JSON.stringify([fight.log, fight.clock, fight.fighters])
	var claims := [
		{"action": "fight_move", "payload": {"id": "table:m5", "percent": 99}},
		{"action": "fight_move", "payload": {"id": "table:m5", "hit": 99}},
		{"action": "fight_move", "payload": {"id": "table:m5", "health": 99}},
		{"action": "fight_move", "payload": {"id": "table:m5", "result": "win"}},
		{"action": "fight_move", "payload": {"id": "table:m5", "stamina": 99}},
		{"action": "fight_pick", "payload": {"id": "x", "percent": 99}},
		{"action": "fight_ring", "payload": {"choice": "press", "result": "win"}},
		{"action": "fight_press", "payload": {"health": 99}},
	]
	for claim: Dictionary in claims:
		var answer: Dictionary = _ask(
			world, "Rook", String(claim["action"]), claim["payload"]
		)
		if String(answer.get("ignored", "")) != Fight.SERVER_OWNS:
			_fail(
				(
					"a fake percent or result was not refused with one line: "
					+ String(claim["action"])
					+ " -> "
					+ String(answer.get("ignored", ""))
				)
			)
		if JSON.stringify([fight.log, fight.clock, fight.fighters]) != before:
			_fail("a fake percent or result changed the fight: " + str(claim["payload"]))
			break
	world.rules.join("Outsider", 0)
	var outsider: Dictionary = _ask(world, "Outsider", "fight_move", {"id": "table:m1"})
	if String(outsider.get("ignored", "")) != "that fight is over":
		_fail("a player not in the fight was not refused: " + str(outsider.get("ignored", "")))
	if JSON.stringify([fight.log, fight.clock, fight.fighters]) != before:
		_fail("a player outside the fight changed it")
	var far_move: Dictionary = _ask(world, "Rook", "fight_move", {"id": "table:m1"})
	if String(far_move.get("ignored", "")) != "out of reach":
		_fail("an out-of-reach move was not refused: " + str(far_move.get("ignored", "")))
	if JSON.stringify([fight.log, fight.clock, fight.fighters]) != before:
		_fail("an out-of-reach move changed the fight")
	var started: Dictionary = _ask(world, "Rook", "fight_move", {"id": "table:m5"})
	if String(started.get("ignored", "")) != "":
		_fail("a legal move was refused: " + str(started.get("ignored", "")))
	var during := JSON.stringify([fight.log, fight.clock, fight.fighters])
	var early: Dictionary = _ask(world, "Rook", "fight_move", {"id": "table:m2"})
	if String(early.get("ignored", "")) != Fight.ONE_START_LINE:
		_fail("a second move start in one tick was not refused: " + str(early.get("ignored", "")))
	if JSON.stringify([fight.log, fight.clock, fight.fighters]) != during:
		_fail("a second move start in one tick changed the fight")
	var guard := 0
	while (
		guard < 80
		and not bool(fight.finished)
		and String(fight.fighters["left"]["phase"]) != "idle"
	):
		_rule_ask(world, "Wren", "fight_tick", {})
		guard += 1
	if String(fight.fighters["left"]["phase"]) != "idle":
		_fail("the legal move did not return to idle")
	fight.fighters["left"]["stamina"] = 0
	fight.move_numbers["stamina"] = 5
	var tired := JSON.stringify([fight.log, fight.clock, fight.fighters])
	var tired_move: Dictionary = _ask(world, "Rook", "fight_move", {"id": "table:m5"})
	if String(tired_move.get("ignored", "")) != "not enough stamina":
		_fail("an out-of-stamina move was not refused: " + str(tired_move.get("ignored", "")))
	if JSON.stringify([fight.log, fight.clock, fight.fighters]) != tired:
		_fail("an out-of-stamina move changed the fight")
	fight.move_numbers["stamina"] = 0
	fight.fighters["left"]["stamina"] = 10
	var picked: Array = []
	for i in 10:
		var pick := ""
		var view_now: Dictionary = world.rules.view("Rook").get("fight", {})
		for card: Dictionary in view_now.get("picks", {}).get("offers", []):
			var cid := String(card.get("id", ""))
			if not bool(card.get("disabled", false)) and not picked.has(cid):
				pick = cid
				break
		if pick.is_empty():
			_fail("the pvp pick window offered no move at pick " + str(i + 1))
			break
		picked.append(pick)
		var picked_answer: Dictionary = _rule_ask(world, "Rook", "fight_pick", {"id": pick})
		if String(picked_answer.get("ignored", "")) != "":
			_fail("a legal pick was refused: " + str(picked_answer.get("ignored", "")))
	var closed := JSON.stringify([fight.log, fight.clock, fight.fighters])
	var extra_pick: Dictionary = _rule_ask(world, "Rook", "fight_pick", {"id": "table:m1"})
	if String(extra_pick.get("ignored", "")) != "no picks are open":
		_fail("a pick outside its window was not refused: " + str(extra_pick.get("ignored", "")))
	if JSON.stringify([fight.log, fight.clock, fight.fighters]) != closed:
		_fail("a pick outside its window changed the fight")
	_free_pvp(pair)


func _test_pvp_same_tell_percents_and_result_to_both() -> void:
	var pair: Dictionary = _pvp_pair(base + "/pvp_same", 30)
	var world = pair["world"]
	_start_pvp_pair(world)
	var fid := String(world.rules.players["Rook"].get("fight_id", ""))
	var fight = world.rules.fights.get(fid, null)
	if fight == null:
		_fail("the same tell test pvp fight did not start")
		_free_pvp(pair)
		return
	var started: Dictionary = _ask(world, "Rook", "fight_move", {"id": "table:m5"})
	if String(started.get("ignored", "")) != "":
		_fail("the same tell test move was refused: " + str(started.get("ignored", "")))
	var a_client = pair["a"]
	var b_client = pair["b"]
	var guard := 0
	while guard < 30 and not bool(fight.finished):
		var a_fight: Dictionary = a_client.view.get("fight", {})
		var b_fight: Dictionary = b_client.view.get("fight", {})
		if a_fight.is_empty() or b_fight.is_empty():
			_fail("a client lost the pvp fight state during the tel window")
			break
		if int(a_fight.get("clock", -1)) != int(b_fight.get("clock", -2)):
			_fail("the two clients saw different clocks")
			break
		if JSON.stringify(a_fight.get("tells", {})) != JSON.stringify(b_fight.get("tells", {})):
			_fail("the two clients saw different tells: " + str(a_fight.get("tells", {})) + " vs " + str(b_fight.get("tells", {})))
			break
		if int(fight.clock) < int(fight.move_numbers.get("signal_ticks", 2)):
			if String(a_fight.get("tells", {}).get("left", "")) != "LEGS":
				_fail("the tell did not go out to both clients at tick " + str(fight.clock))
				break
		var a_moment: Dictionary = a_fight.get("moment", {})
		var b_moment: Dictionary = b_fight.get("moment", {})
		if JSON.stringify(a_moment) != JSON.stringify(b_moment):
			_fail("the two clients saw different moments: " + str(a_moment) + " vs " + str(b_moment))
			break
		if not a_moment.is_empty():
			if (
				int(a_fight.get("percent", {}).get("hit", -1))
				!= int(b_fight.get("percent", {}).get("hit", -2))
				or int(a_fight.get("percent", {}).get("block", -3))
				!= int(b_fight.get("percent", {}).get("block", -4))
			):
				_fail("the two clients saw different percents during the moment")
				break
		_ask(world, "Wren", "fight_tick", {})
		guard += 1
	fight.fighters["right"]["health"] = 0
	fight._check_health_end()
	_ask(world, "Rook", "fight_tick", {})
	var a_end: Dictionary = a_client.view.get("fight", {})
	var b_end: Dictionary = b_client.view.get("fight", {})
	if not bool(a_end.get("finished", false)) or not bool(b_end.get("finished", false)):
		_fail("the end of the fight did not reach both clients")
	elif JSON.stringify(a_end.get("result", {})) != JSON.stringify(b_end.get("result", {})):
		_fail("the two clients saw different results")
	elif JSON.stringify(a_end.get("log", [])) != JSON.stringify(b_end.get("log", [])):
		_fail("the two clients saw different fight logs")
	_free_pvp(pair)


func _test_pvp_walk_leave_and_disconnect_lines() -> void:
	var pair: Dictionary = _pvp_pair(base + "/pvp_walk", 30)
	var world = pair["world"]
	_start_pvp_pair(world)
	var walked: Dictionary = _ask(world, "Rook", "walk", {"to": {"x": 16, "y": 13}})
	if String(walked.get("ignored", "")) != "":
		_fail("walking away from a pvp fight was refused: " + str(walked.get("ignored", "")))
	if not bool(walked.get("changed", false)):
		_fail("walking away from a pvp fight made no change")
	if not (world.rules.view("Rook").get("fight", {}) as Dictionary).is_empty():
		_fail("walking away did not end the pvp fight for the walker")
	if not (world.rules.view("Wren").get("fight", {}) as Dictionary).is_empty():
		_fail("walking away did not end the pvp fight for the other player")
	if not String(world.rules.view("Wren").get("line", "")).contains("the fight ended: Rook walked away"):
		_fail("walking away gave no clear line: " + String(world.rules.view("Wren").get("line", "")))
	if not String(pair["b"].view.get("line", "")).contains("the fight ended: Rook walked away"):
		_fail("the other client did not get the walk away line")
	_free_pvp(pair)
	pair = _pvp_pair(base + "/pvp_leave", 30)
	world = pair["world"]
	_start_pvp_pair(world)
	var left: Dictionary = _ask(world, "Wren", "fight_leave", {})
	if not bool(left.get("changed", false)):
		_fail("leaving a pvp fight made no change")
	if not (world.rules.view("Rook").get("fight", {}) as Dictionary).is_empty():
		_fail("leaving did not end the pvp fight for the other player")
	if not String(world.rules.view("Rook").get("line", "")).contains("the fight ended: Wren left"):
		_fail("leaving gave no clear line: " + String(world.rules.view("Rook").get("line", "")))
	_free_pvp(pair)
	pair = _pvp_pair(base + "/pvp_disc", 30)
	world = pair["world"]
	_start_pvp_pair(world)
	world._on_peer_disconnected(2)
	if not (world.rules.view("Rook").get("fight", {}) as Dictionary).is_empty():
		_fail("a disconnect did not end the pvp fight for the other player")
	if not String(world.rules.view("Rook").get("line", "")).contains("the fight ended: Wren left"):
		_fail("a disconnect gave no clear line: " + String(world.rules.view("Rook").get("line", "")))
	if not bool(world.rules.players.get("Rook", {}).get("online", false)):
		_fail("a disconnect took the other player offline")
	if bool(world.rules.players.get("Wren", {}).get("online", true)):
		_fail("the disconnected player stayed online")
	if world.store == null or world.store.load_character(String(pair["b_id"])).is_empty():
		_fail("a disconnected player lost the character save")
	_free_pvp(pair)


func _pvp_fight_strip(world, where: String):
	var fid := String(world.rules.players.get("Rook", {}).get("fight_id", ""))
	var fight = world.rules.fights.get(fid, null)
	if fight == null:
		_fail(where + " has no server fight")
		return null
	fight.auto_npc = false
	_clean_env(fight)
	fight.setup["props"] = []
	fight.prop_states = {}
	_reset(fight, 0)
	return fight


func _pvp_strike(fight, fid: String, where: String) -> bool:
	var other := "right" if fid == "left" else "left"
	var tries := 0
	while tries < 80 and not fight.finished:
		tries += 1
		var before := int(fight.fighters[other]["health"])
		var acted: Dictionary = fight.act(fid, "strike")
		if not bool(acted.get("ok", false)):
			_fail(where + " strike failed: " + str(acted))
			return false
		if int(fight.fighters[other]["health"]) < before:
			return true
	_fail(where + " strike did not land")
	return false


## Both fighters earn skill progress on the fight copy, but nothing reaches the
## saved characters before the fight is finished.
func _pvp_earn_progress(world, fight, where: String) -> void:
	if not _pvp_strike(fight, "left", where + " left"):
		return
	if not _pvp_strike(fight, "right", where + " right"):
		return
	if int(fight.fighters["left"].get("progress_earned", 0)) <= 0:
		_fail(where + " left earned no skill on the fight copy")
	if int(fight.fighters["right"].get("progress_earned", 0)) <= 0:
		_fail(where + " right earned no skill on the fight copy")
	var a_id := String(world.rules.players["Rook"].get("character", ""))
	var b_id := String(world.rules.players["Wren"].get("character", ""))
	var a_role := String(world.rules.players["Rook"].get("role", ""))
	var b_role := String(world.rules.players["Wren"].get("role", ""))
	_expect_saved_pvp_progress(
		world, a_id, a_role, {"striking": 0, "guarding": 0, "enduring": 0}, where + " left"
	)
	_expect_saved_pvp_progress(
		world, b_id, b_role, {"striking": 0, "guarding": 0, "enduring": 0}, where + " right"
	)


## Checks one saved character after an unfinished fight: no fight field, no
## partial gain, no cap use, no last fight and no changed health.
func _pvp_doc_clean(store, character_id: String, role: String, where: String) -> void:
	var doc: Dictionary = store.load_character(character_id)
	if doc.is_empty():
		_fail(where + " has no saved character")
		return
	if doc.has("fight_id") or doc.has("fight"):
		_fail(where + " saved a fight state field")
	if not (doc.get("last_fight", {}) as Dictionary).is_empty():
		_fail(where + " saved a last fight from the unfinished fight")
	if not (doc.get("fight_log", []) as Array).is_empty():
		_fail(where + " saved a fight log from the unfinished fight")
	var party: Variant = doc.get("party", {})
	var character: Dictionary = {}
	if typeof(party) == TYPE_DICTIONARY:
		var p: Dictionary = party
		if int(p.get("health", {}).get(role, -1)) != Rules.start_health():
			_fail(where + " changed saved health: " + str(p.get("health", {})))
		var all: Variant = p.get("characters", {})
		if typeof(all) == TYPE_DICTIONARY and (all as Dictionary).has(role):
			var row: Variant = (all as Dictionary)[role]
			if typeof(row) == TYPE_DICTIONARY:
				character = row
	var skills := Progress.skills_of(character, Progress.load_config())
	for sid: String in ["striking", "guarding", "enduring"]:
		var row: Dictionary = skills.get(sid, {})
		if int(row.get("level", 0)) != 1 or int(row.get("experience", -1)) != 0:
			_fail(where + " saved partial skill " + sid + ": " + str(row))
	var cap: Variant = character.get("skill_cap", {})
	if typeof(cap) == TYPE_DICTIONARY and not ((cap as Dictionary).get("times", []) as Array).is_empty():
		_fail(where + " saved a partial cap use: " + str(cap))


func _pvp_expect_clean(world, pair: Dictionary, where: String) -> void:
	var a_id := String(pair.get("a_id", ""))
	var b_id := String(pair.get("b_id", ""))
	var a_role := String(world.rules.players.get("Rook", {}).get("role", ""))
	var b_role := String(world.rules.players.get("Wren", {}).get("role", ""))
	_pvp_doc_clean(world.store, a_id, a_role, where + " Rook")
	_pvp_doc_clean(world.store, b_id, b_role, where + " Wren")


func _pvp_reconnect(world, peer: int, email: String, character_id: String, name: String):
	var client = _account_client(world, peer)
	world.links[name] = client.receive_view
	client.send("login", {"email": email, "password": "correct horse"})
	client.send("enter", {"character": character_id})
	if not bool(client.login_result.get("ok", false)):
		_fail("reconnect " + name + " failed: " + String(client.login_result.get("line", "")))
	return client


func _pvp_check_free(world, name: String, where: String) -> void:
	var said: Dictionary = _ask(world, name, "say", {"text": "still here"})
	if String(said.get("ignored", "")) != "":
		_fail(where + " " + name + " cannot talk: " + str(said.get("ignored", "")))
	var p: Dictionary = world.rules.players.get(name, {})
	var here := Vector2i(int(p.get("x", -1)), int(p.get("y", -1)))
	var town_map = world.rules._map_of("town")
	var blocked: Dictionary = world.rules._blocked_tiles("town", name)
	var target := Vector2i(-1, -1)
	for offset: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var tile := here + offset
		if (
			town_map != null
			and town_map.walkable(tile.x, tile.y)
			and not blocked.has(tile)
			and world.rules.areas.exit_at("town", tile).is_empty()
		):
			target = tile
			break
	if target.x < 0:
		_fail(where + " " + name + " has no free neighbour to move to")
		return
	var to := {"x": target.x, "y": target.y}
	var walked: Dictionary = _ask(world, name, "walk", {"to": to})
	if String(walked.get("ignored", "")) != "":
		_fail(where + " " + name + " cannot move: " + str(walked.get("ignored", "")))


func _pvp_progress_total(state: Dictionary) -> int:
	var total := 0
	for sid: String in ["striking", "guarding", "enduring"]:
		total += int((state.get(sid, {}) as Dictionary).get("experience", 0))
	return total


func _pvp_line_ok(line: String, name: String) -> bool:
	return line.contains(name) and line.contains("left") and line.contains("the fight")


## A drops mid-fight: B gets one plain line, the fight clears for both, no
## partial skill gain is saved, both can play and challenge again, and a later
## finished fight still saves skill gains.
func _test_pvp_drop_ends_fight_and_frees_both() -> void:
	var pair: Dictionary = _pvp_pair(base + "/pvp_drop_clean", 30)
	var world = pair["world"]
	var a_id := String(pair["a_id"])
	var b_id := String(pair["b_id"])
	var a_role := String(world.rules.players["Rook"].get("role", ""))
	var b_role := String(world.rules.players["Wren"].get("role", ""))
	var started: Dictionary = _start_pvp_pair(world)
	if String(started.get("ignored", "")) != "":
		_fail("the drop test fight did not start: " + str(started.get("ignored", "")))
		_free_pvp(pair)
		return
	var fight = _pvp_fight_strip(world, "the drop test")
	if fight == null:
		_free_pvp(pair)
		return
	_pvp_earn_progress(world, fight, "the drop test")
	_pvp_expect_clean(world, pair, "before the drop")
	# Player A (Rook, peer 1) drops.
	world._on_peer_disconnected(1)
	if not world.rules.fights.is_empty():
		_fail("a drop left the pvp fight on the server")
	if not String(world.rules.players["Rook"].get("fight_id", "")).is_empty():
		_fail("a drop left the dropped player in a fight")
	if not String(world.rules.players["Wren"].get("fight_id", "")).is_empty():
		_fail("a drop left the other player in a fight")
	var b_view: Dictionary = world.rules.view("Wren")
	if not (b_view.get("fight", {}) as Dictionary).is_empty():
		_fail("a drop did not clear the fight from the other view")
	var line := String(b_view.get("line", ""))
	if not _pvp_line_ok(line, "Rook"):
		_fail("a drop gave no plain line to the other player: " + line)
	var b_client = pair["b"]
	if b_client.fight_visible() or not b_client.town_visible():
		_fail("the client did not close the fight view on a drop")
	if not b_client._town_line.text.contains(line):
		_fail("the client town view did not show the drop line: " + b_client._town_line.text)
	if not b_client._fight._timer.is_stopped():
		_fail("the client fight timer kept running after a drop")
	_pvp_expect_clean(world, pair, "after the drop")
	# B is free to move, talk and trade after the drop.
	_pvp_check_free(world, "Wren", "after the drop")
	var back_a = _pvp_reconnect(world, 3, "a@example.com", a_id, "Rook")
	if not bool(world.rules.players.get("Rook", {}).get("online", false)):
		_fail("the dropped player could not come back online")
	if not (world.rules.view("Rook").get("fight", {}) as Dictionary).is_empty():
		_fail("the reconnected player still had a fight")
	world.rules.trade.set_inventory("Rook", ["item-might"])
	var offer: Dictionary = _ask(world, "Rook", "trade_offer", {"target": "Wren", "items": ["item-might"]})
	if String(offer.get("ignored", "")) != "":
		_fail("a trade after the drop was refused: " + str(offer.get("ignored", "")))
	var declined: Dictionary = _ask(world, "Wren", "trade_accept", {"accept": false})
	if String(declined.get("ignored", "")) != "":
		_fail("closing the trade after the drop was refused: " + str(declined.get("ignored", "")))
	# A new challenge from either side works.
	var asked: Dictionary = _ask(world, "Rook", "fight_challenge", {"target": "Wren"})
	if String(asked.get("ignored", "")) != "":
		_fail("a challenge after the drop was refused: " + str(asked.get("ignored", "")))
	var accepted: Dictionary = _ask(world, "Wren", "fight_answer", {"accept": true})
	if String(accepted.get("ignored", "")) != "" or world.rules.fights.is_empty():
		_fail("a new fight after the drop did not start: " + str(accepted.get("ignored", "")))
	else:
		var second = _pvp_fight_strip(world, "the new fight after a drop")
		if second != null:
			if _pvp_strike(second, "left", "the normal finish left"):
				if _pvp_strike(second, "right", "the normal finish right"):
					second.fighters["right"]["health"] = 0
					second._check_health_end()
					var end_tick: Dictionary = _ask(world, "Wren", "fight_tick", {})
					if String(end_tick.get("ignored", "")) != "":
						_fail("the normal finish tick was refused: " + str(end_tick.get("ignored", "")))
					var a_total := _pvp_progress_total(_saved_pvp_progress(world, a_id, a_role))
					var b_total := _pvp_progress_total(_saved_pvp_progress(world, b_id, b_role))
					if a_total <= 0 or b_total <= 0:
						_fail(
							"a finished fight did not save skill gains: "
							+ str(a_total) + " / " + str(b_total)
						)
					_ask(world, "Rook", "fight_close", {})
	back_a.link = Callable()
	back_a.queue_free()
	_free_pvp(pair)


## Both players drop: the fight clears once, both saves stay clean and both can
## reconnect and start a new fight.
func _test_pvp_both_drop_ends_cleanly() -> void:
	var pair: Dictionary = _pvp_pair(base + "/pvp_both_drop", 30)
	var world = pair["world"]
	var a_id := String(pair["a_id"])
	var b_id := String(pair["b_id"])
	_start_pvp_pair(world)
	var fight = _pvp_fight_strip(world, "the both-drop test")
	if fight == null:
		_free_pvp(pair)
		return
	_pvp_earn_progress(world, fight, "the both-drop test")
	_pvp_expect_clean(world, pair, "before both drops")
	world._on_peer_disconnected(1)
	world._on_peer_disconnected(2)
	if not world.rules.fights.is_empty():
		_fail("both drops left the pvp fight on the server")
	if not String(world.rules.players["Rook"].get("fight_id", "")).is_empty():
		_fail("both drops left Rook in a fight")
	if not String(world.rules.players["Wren"].get("fight_id", "")).is_empty():
		_fail("both drops left Wren in a fight")
	if bool(world.rules.players["Rook"].get("online", true)):
		_fail("both drops left Rook online")
	if bool(world.rules.players["Wren"].get("online", true)):
		_fail("both drops left Wren online")
	_pvp_expect_clean(world, pair, "after both drops")
	var back_a = _pvp_reconnect(world, 3, "a@example.com", a_id, "Rook")
	var back_b = _pvp_reconnect(world, 4, "b@example.com", b_id, "Wren")
	if (world.rules.view("Rook").get("fight", {}) as Dictionary).size() > 0:
		_fail("Rook came back into the old fight")
	if (world.rules.view("Wren").get("fight", {}) as Dictionary).size() > 0:
		_fail("Wren came back into the old fight")
	var accepted: Dictionary = _start_pvp_pair(world)
	if String(accepted.get("ignored", "")) != "" or world.rules.fights.is_empty():
		_fail("both players could not start a new fight after both drops: " + str(accepted.get("ignored", "")))
	else:
		_ask(world, "Rook", "fight_close", {})
	_pvp_expect_clean(world, pair, "after both reconnect")
	for client in [back_a, back_b]:
		client.link = Callable()
		client.queue_free()
	_free_pvp(pair)


## A drop during the wind-up before any hit lands ends the fight with no gain.
func _test_pvp_windup_drop_ends_cleanly() -> void:
	var pair: Dictionary = _pvp_pair(base + "/pvp_windup_drop", 30)
	var world = pair["world"]
	var a_id := String(pair["a_id"])
	_start_pvp_pair(world)
	var fight = _pvp_fight_strip(world, "the wind-up test")
	if fight == null:
		_free_pvp(pair)
		return
	var right_health := int(fight.fighters["right"]["health"])
	var left_move: Dictionary = _ask(world, "Rook", "fight_move", {"id": "strike"})
	var right_move: Dictionary = _ask(world, "Wren", "fight_move", {"id": "strike"})
	if String(left_move.get("ignored", "")) != "" or String(right_move.get("ignored", "")) != "":
		_fail("a wind-up move was refused: " + str(left_move.get("ignored", "")) + " / " + str(right_move.get("ignored", "")))
	if String(fight.fighters["left"]["phase"]) != "windup" or String(fight.fighters["right"]["phase"]) != "windup":
		_fail("both players were not in the wind-up before the drop")
	if int(fight.fighters["right"]["health"]) != right_health or fight.clock != 0:
		_fail("a hit landed during the wind-up before the drop")
	if int(fight.fighters["left"].get("progress_earned", 0)) != 0 or int(fight.fighters["right"].get("progress_earned", 0)) != 0:
		_fail("a wind-up move gave skill progress before a hit landed")
	_pvp_expect_clean(world, pair, "during the wind-up")
	world._on_peer_disconnected(1)
	if not world.rules.fights.is_empty():
		_fail("a wind-up drop left the fight on the server")
	if not (world.rules.view("Wren").get("fight", {}) as Dictionary).is_empty():
		_fail("a wind-up drop left the other player in the fight")
	if not _pvp_line_ok(String(world.rules.view("Wren").get("line", "")), "Rook"):
		_fail("a wind-up drop gave no plain line: " + String(world.rules.view("Wren").get("line", "")))
	_pvp_expect_clean(world, pair, "after the wind-up drop")
	_pvp_check_free(world, "Wren", "after the wind-up drop")
	var back_a = _pvp_reconnect(world, 3, "a@example.com", a_id, "Rook")
	var accepted: Dictionary = _start_pvp_pair(world)
	if String(accepted.get("ignored", "")) != "" or world.rules.fights.is_empty():
		_fail("a new fight after the wind-up drop did not start: " + str(accepted.get("ignored", "")))
	else:
		_ask(world, "Rook", "fight_close", {})
	back_a.link = Callable()
	back_a.queue_free()
	_free_pvp(pair)


## A flood close and a logout during an online fight both end the fight for
## both players, give the other one plain line and save no partial gain.
func _test_pvp_logout_and_flood_end_fight() -> void:
	var pair: Dictionary = _pvp_pair(base + "/pvp_flood_close", 30)
	var world = pair["world"]
	var a_id := String(pair["a_id"])
	_start_pvp_pair(world)
	var fight = _pvp_fight_strip(world, "the flood close test")
	if fight == null:
		_free_pvp(pair)
		return
	_pvp_earn_progress(world, fight, "the flood close test")
	var closed := [0]
	world.peer_close_links[1] = func() -> void: closed[0] += 1
	for i: int in 1000:
		world.request(1, {"action": "ping", "payload": {}, "seq": i + 1})
	if not world.closed_peers.has(1) or closed[0] != 1:
		_fail("the flood did not close the fighting connection once: " + str(closed[0]))
	if not world.rules.fights.is_empty():
		_fail("a flood close left the fight on the server")
	var b_view: Dictionary = world.rules.view("Wren")
	if not (b_view.get("fight", {}) as Dictionary).is_empty():
		_fail("a flood close left the other player in the fight")
	if not _pvp_line_ok(String(b_view.get("line", "")), "Rook"):
		_fail("a flood close gave no plain line: " + String(b_view.get("line", "")))
	if bool(world.rules.players["Rook"].get("online", true)):
		_fail("a flood close left the flooding player online")
	_pvp_expect_clean(world, pair, "after the flood close")
	_pvp_check_free(world, "Wren", "after the flood close")
	var back_a = _pvp_reconnect(world, 3, "a@example.com", a_id, "Rook")
	var accepted: Dictionary = _start_pvp_pair(world)
	if String(accepted.get("ignored", "")) != "" or world.rules.fights.is_empty():
		_fail("a new fight after the flood close did not start: " + str(accepted.get("ignored", "")))
	else:
		_ask(world, "Rook", "fight_close", {})
	back_a.link = Callable()
	back_a.queue_free()
	_free_pvp(pair)
	# Logout during a fight.
	pair = _pvp_pair(base + "/pvp_logout_close", 30)
	world = pair["world"]
	a_id = String(pair["a_id"])
	_start_pvp_pair(world)
	fight = _pvp_fight_strip(world, "the logout close test")
	if fight == null:
		_free_pvp(pair)
		return
	_pvp_earn_progress(world, fight, "the logout close test")
	pair["a"].send("logout", {})
	if not bool(pair["a"].login_result.get("logged_out", false)):
		_fail("the logout during a fight did not log out: " + str(pair["a"].login_result))
	if not world.rules.fights.is_empty():
		_fail("a logout during a fight left the fight on the server")
	b_view = world.rules.view("Wren")
	if not (b_view.get("fight", {}) as Dictionary).is_empty():
		_fail("a logout during a fight left the other player in the fight")
	if not _pvp_line_ok(String(b_view.get("line", "")), "Rook"):
		_fail("a logout during a fight gave no plain line: " + String(b_view.get("line", "")))
	var b_client = pair["b"]
	if b_client.fight_visible() or not b_client.town_visible():
		_fail("the client did not close the fight view on a logout")
	if not b_client._town_line.text.contains(String(b_view.get("line", ""))):
		_fail("the client town line did not show the logout line: " + b_client._town_line.text)
	if bool(world.rules.players["Rook"].get("online", true)):
		_fail("a logout during a fight left the player online")
	_pvp_expect_clean(world, pair, "after the logout")
	_free_pvp(pair)


## A server stop mid-fight saves clean characters with no partial fight state
## or skill gain. After restart both load clean, play normally and a finished
## fight still saves skill gains as before.
func _test_pvp_restart_midfight_is_clean() -> void:
	var path := base + "/pvp_restart_mid"
	var pair: Dictionary = _pvp_pair(path, 30)
	var world = pair["world"]
	var store = world.store
	var a_id := String(pair["a_id"])
	var b_id := String(pair["b_id"])
	var a_role := String(world.rules.players["Rook"].get("role", ""))
	var b_role := String(world.rules.players["Wren"].get("role", ""))
	_start_pvp_pair(world)
	var fight = _pvp_fight_strip(world, "the restart test")
	if fight == null:
		_free_pvp(pair)
		return
	_pvp_earn_progress(world, fight, "the restart test")
	if int(fight.fighters["left"].get("progress_earned", 0)) <= 0:
		_fail("the restart test has no left skill gain on the fight copy")
	if int(fight.fighters["right"].get("progress_earned", 0)) <= 0:
		_fail("the restart test has no right skill gain on the fight copy")
	# Stop the server mid-fight.
	_free_pvp(pair)
	await process_frame
	_pvp_doc_clean(store, a_id, a_role, "a restart mid-fight Rook")
	_pvp_doc_clean(store, b_id, b_role, "a restart mid-fight Wren")
	# Restart and load both characters clean.
	var again = _world(path)
	again.rules.fixed_fight_seed = 30
	var back_a = _pvp_reconnect(again, 3, "a@example.com", a_id, "Rook")
	var back_b = _pvp_reconnect(again, 4, "b@example.com", b_id, "Wren")
	if not bool(again.rules.players.get("Rook", {}).get("online", false)):
		_fail("Rook did not load after the mid-fight restart")
	if not bool(again.rules.players.get("Wren", {}).get("online", false)):
		_fail("Wren did not load after the mid-fight restart")
	if not (again.rules.view("Rook").get("fight", {}) as Dictionary).is_empty():
		_fail("Rook loaded with the old fight after a mid-fight restart")
	if not (again.rules.view("Wren").get("fight", {}) as Dictionary).is_empty():
		_fail("Wren loaded with the old fight after a mid-fight restart")
	_pvp_expect_clean(again, pair, "after the mid-fight restart")
	var accepted: Dictionary = _start_pvp_pair(again)
	if String(accepted.get("ignored", "")) != "" or again.rules.fights.is_empty():
		_fail("a new fight after the mid-fight restart did not start: " + str(accepted.get("ignored", "")))
	else:
		var second = _pvp_fight_strip(again, "the post-restart fight")
		if second != null:
			if _pvp_strike(second, "left", "the post-restart left") and _pvp_strike(second, "right", "the post-restart right"):
				second.fighters["right"]["health"] = 0
				second._check_health_end()
				var end_tick: Dictionary = _ask(again, "Wren", "fight_tick", {})
				if String(end_tick.get("ignored", "")) != "":
					_fail("the post-restart finish tick was refused: " + str(end_tick.get("ignored", "")))
				var a_total := _pvp_progress_total(_saved_pvp_progress(again, a_id, a_role))
				var b_total := _pvp_progress_total(_saved_pvp_progress(again, b_id, b_role))
				if a_total <= 0 or b_total <= 0:
					_fail("a finished fight after restart did not save skill gains: " + str(a_total) + " / " + str(b_total))
				_ask(again, "Rook", "fight_close", {})
	_pvp_check_free(again, "Rook", "after the mid-fight restart")
	_pvp_check_free(again, "Wren", "after the mid-fight restart")
	for client in [back_a, back_b]:
		client.link = Callable()
		client.queue_free()
	again.queue_free()
	await process_frame


func _test_online_fight_start_and_end_in_town() -> void:
	var pair: Dictionary = _pvp_pair(base + "/pvp_town", 30)
	var world = pair["world"]
	var a = pair["a"]
	var b = pair["b"]
	if WorldRulesScript.FIGHT_REACH != 4:
		_fail("the fight reach is not four tiles: " + str(WorldRulesScript.FIGHT_REACH))
	var a_sent: Array = []
	var a_link: Callable = a.link
	a.link = func(message: Dictionary) -> void:
		a_sent.append(message)
		a_link.call(message)
	var b_sent: Array = []
	var b_link: Callable = b.link
	b.link = func(message: Dictionary) -> void:
		b_sent.append(message)
		b_link.call(message)
	# Four tiles is in reach: Rook is at 16, 14.
	world.rules.players["Wren"]["x"] = 20
	world.rules.players["Wren"]["y"] = 14
	a_sent.clear()
	a.submit_command("fight Wren")
	if a_sent.is_empty() or String(a_sent[0].get("action", "")) != "fight_challenge":
		_fail("the fight command did not send fight_challenge: " + str(a_sent))
	elif String(a_sent[0].get("payload", {}).get("target", "")) != "Wren":
		_fail("the fight command named the wrong target: " + str(a_sent))
	var a_challenge: Dictionary = world.rules.view("Rook").get("challenge", {})
	var b_challenge: Dictionary = world.rules.view("Wren").get("challenge", {})
	if a_challenge.is_empty() or b_challenge.is_empty():
		_fail("a challenge at four tiles did not reach both players")
	if not a._town_line.text.contains("Waiting for Wren"):
		_fail("the challenger does not see the open challenge: " + a._town_line.text)
	if not b._town_line.text.contains("Rook challenges you"):
		_fail("the challenged player does not see the challenge: " + b._town_line.text)
	if not b._town_line.text.contains("fight accept"):
		_fail("the challenge line does not say how to accept: " + b._town_line.text)
	if a.fight_visible() or b.fight_visible():
		_fail("a challenge started the fight before an answer")
	b_sent.clear()
	b.submit_command("fight decline")
	if b_sent.is_empty() or String(b_sent[0].get("action", "")) != "fight_answer":
		_fail("fight decline did not send fight_answer: " + str(b_sent))
	elif bool(b_sent[0].get("payload", {}).get("accept", true)):
		_fail("fight decline did not send accept false: " + str(b_sent))
	if not (world.rules.view("Rook").get("challenge", {}) as Dictionary).is_empty():
		_fail("a declined challenge stayed open")
	if a.fight_visible() or b.fight_visible():
		_fail("a declined challenge started a fight")
	if (
		not a._town_line.text.contains("challenge declined")
		or not b._town_line.text.contains("challenge declined")
	):
		_fail(
			"a declined challenge did not show its line: "
			+ a._town_line.text
			+ " / "
			+ b._town_line.text
		)
	# Five tiles is out of reach and gets one plain refusal line.
	world.rules.players["Wren"]["x"] = 21
	world.rules.players["Wren"]["y"] = 14
	a.last_refusal = ""
	a.submit_command("fight Wren")
	if a.last_refusal != WorldRulesScript.TOO_FAR_LINE:
		_fail("an out-of-reach challenge did not give the plain line: " + a.last_refusal)
	if a._command_status.text != WorldRulesScript.TOO_FAR_LINE:
		_fail(
			"the town command line does not show the out-of-reach refusal: "
			+ a._command_status.text
		)
	if not (world.rules.view("Wren").get("challenge", {}) as Dictionary).is_empty():
		_fail("an out-of-reach challenge was opened")
	# Back in reach: accept starts the fight and both clients switch views.
	world.rules.players["Wren"]["x"] = 17
	world.rules.players["Wren"]["y"] = 14
	a.submit_command("fight Wren")
	b_sent.clear()
	b.submit_command("fight accept")
	if b_sent.is_empty() or String(b_sent[0].get("action", "")) != "fight_answer":
		_fail("fight accept did not send fight_answer: " + str(b_sent))
	elif not bool(b_sent[0].get("payload", {}).get("accept", false)):
		_fail("fight accept did not send accept true: " + str(b_sent))
	if not a.fight_visible() or not b.fight_visible():
		_fail("both clients did not switch to the fight view on accept")
	if a.town_visible() or b.town_visible():
		_fail("the town stayed on screen during the pvp fight")
	var a_fight: Dictionary = world.rules.view("Rook").get("fight", {})
	var b_fight: Dictionary = world.rules.view("Wren").get("fight", {})
	if String(a_fight.get("mode", "")) != "pvp" or String(b_fight.get("mode", "")) != "pvp":
		_fail("the accepted challenge did not start one pvp fight for both")
		_free_pvp(pair)
		return
	# Already fighting gives a plain refusal line on both sides.
	a.last_refusal = ""
	a.submit_command("fight Wren")
	if a.last_refusal != WorldRulesScript.ALREADY_FIGHTING_LINE:
		_fail("challenging while already fighting gave the wrong line: " + a.last_refusal)
	world.rules.join("Third", 0)
	world.rules.players["Third"]["x"] = 16
	world.rules.players["Third"]["y"] = 15
	var busy: Dictionary = _ask(world, "Third", "fight_challenge", {"target": "Rook"})
	if String(busy.get("ignored", "")) != WorldRulesScript.OTHER_FIGHTING_LINE:
		_fail(
			"challenging a player in a fight gave the wrong line: "
			+ str(busy.get("ignored", ""))
		)
	# End the fight and return both players to their town tiles.
	var pos_a_before: Dictionary = world.rules.view("Rook").get("you", {})
	var pos_b_before: Dictionary = world.rules.view("Wren").get("you", {})
	var inv_a_before := JSON.stringify(world.rules.view("Rook").get("inventory", []))
	var inv_b_before := JSON.stringify(world.rules.view("Wren").get("inventory", []))
	var beat_before := String(world.rules.view("Rook").get("beat", ""))
	var fid := String(world.rules.players["Rook"].get("fight_id", ""))
	var fight = world.rules.fights.get(fid, null)
	if fight == null:
		_fail("the town pvp fight is missing on the server")
		_free_pvp(pair)
		return
	fight.fighters["right"]["health"] = 0
	fight._check_health_end()
	_ask(world, "Wren", "fight_tick", {})
	var a_end: Dictionary = a.view.get("fight", {})
	var b_end: Dictionary = b.view.get("fight", {})
	if not bool(a_end.get("finished", false)) or not bool(b_end.get("finished", false)):
		_fail("the fight result did not reach both clients")
	var result_line := String(a_end.get("result_line", ""))
	if result_line.is_empty() or String(b_end.get("result_line", "")) != result_line:
		_fail("the server result line did not reach both players: " + result_line)
	if not result_line.contains("Rook") or not result_line.contains("wins"):
		_fail("the server result line does not name the winner: " + result_line)
	if not a._fight._result.text.contains(result_line):
		_fail("the fight view does not show the server result line: " + a._fight._result.text)
	a._fight._back.pressed.emit()
	var r_view: Dictionary = world.rules.view("Rook")
	var w_view: Dictionary = world.rules.view("Wren")
	if (
		not (r_view.get("fight", {}) as Dictionary).is_empty()
		or not (w_view.get("fight", {}) as Dictionary).is_empty()
	):
		_fail("closing a finished fight did not return both players to town")
	if String(r_view.get("line", "")) != result_line or String(w_view.get("line", "")) != result_line:
		_fail(
			"both players did not get the result line in town: "
			+ str(r_view.get("line", ""))
			+ " / "
			+ str(w_view.get("line", ""))
		)
	if JSON.stringify(r_view.get("you", {})) != JSON.stringify(pos_a_before):
		_fail("Rook did not come back to the same town tile: " + str(r_view.get("you", {})))
	if JSON.stringify(w_view.get("you", {})) != JSON.stringify(pos_b_before):
		_fail("Wren did not come back to the same town tile: " + str(w_view.get("you", {})))
	if (
		JSON.stringify(r_view.get("inventory", [])) != inv_a_before
		or JSON.stringify(w_view.get("inventory", [])) != inv_b_before
	):
		_fail("returning to town changed an inventory")
	if String(r_view.get("beat", "")) != beat_before:
		_fail("returning to town changed the chapter place")
	if not a.town_visible() or a.fight_visible() or not b.town_visible() or b.fight_visible():
		_fail("both clients did not return to the town view")
	if not a._town_line.text.contains(result_line) or not b._town_line.text.contains(result_line):
		_fail(
			"the town line does not show the result line: "
			+ a._town_line.text
			+ " / "
			+ b._town_line.text
		)
	if not world.rules.fights.is_empty():
		_fail("the finished fight stayed on the server")
	_free_pvp(pair)


func _saved_pvp_progress(world, character_id: String, role: String) -> Dictionary:
	var doc: Dictionary = world.store.load_character(character_id)
	var saved_party: Variant = doc.get("party", {})
	var character: Dictionary = {}
	if typeof(saved_party) == TYPE_DICTIONARY:
		var all: Variant = (saved_party as Dictionary).get("characters", {})
		if typeof(all) == TYPE_DICTIONARY and (all as Dictionary).has(role):
			var row: Variant = (all as Dictionary)[role]
			if typeof(row) == TYPE_DICTIONARY:
				character = row
	return Progress.skills_of(character, Progress.load_config())


func _expect_saved_pvp_progress(
	world, character_id: String, role: String, want: Dictionary, where: String
) -> void:
	var state := _saved_pvp_progress(world, character_id, role)
	for sid: String in ["striking", "guarding", "enduring"]:
		var row: Dictionary = state.get(sid, {})
		var points := int(want.get(sid, 0))
		if int(row.get("level", 0)) != 1 or int(row.get("experience", -1)) != points:
			_fail(
				(
					where
					+ " saved "
					+ sid
					+ " as "
					+ str(row)
					+ ", expected level 1 and experience "
					+ str(points)
				)
			)


## An online fight started from town gives each player the same fight-skill
## points for what they used, once, saved with the character. A refused or
## unfinished fight gives nothing.
func _test_online_fight_skills_gain_once_and_save() -> void:
	var path := base + "/pvp_skills"
	var pair: Dictionary = _pvp_pair(path, 30)
	var world = pair["world"]
	var a_id := String(pair["a_id"])
	var b_id := String(pair["b_id"])
	var a_role := String(world.rules.players["Rook"].get("role", ""))
	var b_role := String(world.rules.players["Wren"].get("role", ""))
	var empty := {"striking": 0, "guarding": 0, "enduring": 0}
	var started: Dictionary = _start_pvp_pair(world)
	if String(started.get("ignored", "")) != "":
		_fail("the online skill test fight did not start: " + str(started.get("ignored", "")))
		_free_pvp(pair)
		return
	var fid := String(world.rules.players["Rook"].get("fight_id", ""))
	var fight = world.rules.fights.get(fid, null)
	if fight == null:
		_fail("the online skill test has no server fight")
		_free_pvp(pair)
		return
	fight.auto_npc = false
	_clean_env(fight)
	fight.setup["props"] = []
	fight.prop_states = {}
	_reset(fight, 0)
	# Rook lands one strike and takes one strike; Wren lands one strike and takes one.
	var left_landed := false
	var tries := 0
	while tries < 80 and not left_landed and not fight.finished:
		tries += 1
		var right_before := int(fight.fighters["right"]["health"])
		var acted: Dictionary = fight.act("left", "strike")
		if not bool(acted.get("ok", false)):
			_fail("the online skill left strike did not work: " + str(acted))
			break
		if int(fight.fighters["right"]["health"]) < right_before:
			left_landed = true
	if not left_landed:
		_fail("no left strike landed in 80 tries for the online skill test")
	var right_landed := false
	tries = 0
	while tries < 80 and not right_landed and not fight.finished:
		tries += 1
		var left_before := int(fight.fighters["left"]["health"])
		var acted: Dictionary = fight.act("right", "strike")
		if not bool(acted.get("ok", false)):
			_fail("the online skill right strike did not work: " + str(acted))
			break
		if int(fight.fighters["left"]["health"]) < left_before:
			right_landed = true
	if not right_landed:
		_fail("no right strike landed in 80 tries for the online skill test")
	# Rook guards once too: only Rook earns Guarding.
	var braced: Dictionary = fight.act("left", "brace")
	if not bool(braced.get("ok", false)):
		_fail("the online skill guard did not work: " + str(braced))
	# End the fight with Rook the winner. Both used strikes; both took one hit.
	fight.fighters["right"]["health"] = 0
	fight._check_health_end()
	var tick: Dictionary = _ask(world, "Rook", "fight_tick", {})
	if String(tick.get("ignored", "")) != "":
		_fail("the finished online skill fight was refused: " + str(tick.get("ignored", "")))
	if not bool(world.rules.view("Rook").get("fight", {}).get("finished", false)):
		_fail("the online skill fight did not finish on the server")
	var want_rook := {"striking": 1, "guarding": 1, "enduring": 1}
	var want_wren := {"striking": 1, "guarding": 0, "enduring": 1}
	_expect_saved_pvp_progress(world, a_id, a_role, want_rook, "the winner")
	_expect_saved_pvp_progress(world, b_id, b_role, want_wren, "the loser")
	# Nothing is granted twice by later ticks, closes or another record call.
	var again: Dictionary = _ask(world, "Wren", "fight_tick", {})
	if String(again.get("ignored", "")) != WorldRulesScript.FIGHT_OVER_LINE:
		_fail("a tick after the online result gave the wrong line: " + str(again.get("ignored", "")))
	world.rules._record_fight(fight)
	_expect_saved_pvp_progress(world, a_id, a_role, want_rook, "the winner after a repeat record")
	_expect_saved_pvp_progress(world, b_id, b_role, want_wren, "the loser after a repeat record")
	_ask(world, "Rook", "fight_close", {})
	_ask(world, "Wren", "fight_close", {})
	_expect_saved_pvp_progress(
		world, a_id, a_role, want_rook, "the winner after closing the result"
	)
	_expect_saved_pvp_progress(
		world, b_id, b_role, want_wren, "the loser after closing the result"
	)
	# The gains last after the player leaves and enters a new world.
	world.rules.leave("Rook")
	_free_pvp(pair)
	await process_frame
	var back_world = _world(path)
	var back = _account_client(back_world, 2)
	back.send("login", {"email": "a@example.com", "password": "correct horse"})
	back.send("enter", {"character": a_id})
	back_world.links["Rook"] = back.receive_view
	if not bool(back.login_result.get("ok", false)):
		_fail("the online skill test login failed: " + str(back.login_result.get("line", "")))
	else:
		var view: Dictionary = back_world.rules.view("Rook")
		var role := String(back_world.rules.players.get("Rook", {}).get("role", ""))
		var character: Dictionary = (
			view.get("party", {}).get("characters", {}).get(role, {})
		)
		var loaded := Progress.skills_of(character, Progress.load_config())
		for sid: String in ["striking", "guarding", "enduring"]:
			var row: Dictionary = loaded.get(sid, {})
			if (
				int(row.get("level", 0)) != 1
				or int(row.get("experience", -1)) != int(want_rook.get(sid, 0))
			):
				_fail(
					(
						"the saved online skill "
						+ sid
						+ " did not load after leaving: "
						+ str(loaded)
					)
				)
	back.link = Callable()
	back.queue_free()
	back_world.queue_free()
	await process_frame
	# A refused challenge gives nothing; an unfinished fight left early gives nothing.
	var refused_path := base + "/pvp_skills_refused"
	var refused: Dictionary = _pvp_pair(refused_path, 30)
	var rworld = refused["world"]
	var ra_id := String(refused["a_id"])
	var rb_id := String(refused["b_id"])
	var ra_role := String(rworld.rules.players["Rook"].get("role", ""))
	var rb_role := String(rworld.rules.players["Wren"].get("role", ""))
	rworld.rules.players["Wren"]["x"] = 0
	rworld.rules.players["Wren"]["y"] = 0
	var far: Dictionary = _ask(rworld, "Rook", "fight_challenge", {"target": "Wren"})
	if String(far.get("ignored", "")) != WorldRulesScript.TOO_FAR_LINE:
		_fail("the refused out-of-reach skill challenge gave the wrong line: " + str(far))
	rworld.rules.players["Wren"]["x"] = 17
	rworld.rules.players["Wren"]["y"] = 14
	var asked: Dictionary = _ask(rworld, "Rook", "fight_challenge", {"target": "Wren"})
	if String(asked.get("ignored", "")) != "":
		_fail("the skill decline test challenge was refused: " + str(asked.get("ignored", "")))
	var declined: Dictionary = _ask(rworld, "Wren", "fight_answer", {"accept": false})
	if String(declined.get("ignored", "")) != "challenge declined":
		_fail("the skill decline test did not decline: " + str(declined.get("ignored", "")))
	_expect_saved_pvp_progress(rworld, ra_id, ra_role, empty, "a refused challenger")
	_expect_saved_pvp_progress(rworld, rb_id, rb_role, empty, "a refusing target")
	var started_two: Dictionary = _start_pvp_pair(rworld)
	if String(started_two.get("ignored", "")) != "":
		_fail("the unfinished skill test fight did not start: " + str(started_two.get("ignored", "")))
	else:
		var fid_two := String(rworld.rules.players["Rook"].get("fight_id", ""))
		var fight_two = rworld.rules.fights.get(fid_two, null)
		if fight_two == null:
			_fail("the unfinished skill test has no server fight")
		else:
			fight_two.auto_npc = false
			_clean_env(fight_two)
			fight_two.setup["props"] = []
			fight_two.prop_states = {}
			_reset(fight_two, 0)
			var hit := false
			tries = 0
			while tries < 80 and not hit and not fight_two.finished:
				tries += 1
				var before := int(fight_two.fighters["right"]["health"])
				fight_two.act("left", "strike")
				if int(fight_two.fighters["right"]["health"]) < before:
					hit = true
			if not hit:
				_fail("the unfinished skill fight did not land a strike")
			else:
				var earned := Progress.skills_of(
					fight_two.fighters["left"], Progress.load_config()
				)
				if int(earned.get("striking", {}).get("experience", 0)) <= 0:
					_fail("the unfinished fight did not earn a skill on the fight copy")
				_ask(rworld, "Rook", "fight_tick", {})
				_expect_saved_pvp_progress(
					rworld, ra_id, ra_role, empty, "an unfinished fight mid-tick"
				)
				_ask(rworld, "Rook", "fight_leave", {})
				if not (rworld.rules.view("Rook").get("fight", {}) as Dictionary).is_empty():
					_fail("the unfinished online skill fight did not close")
				_expect_saved_pvp_progress(
					rworld, ra_id, ra_role, empty, "an unfinished fight left by its striker"
				)
				_expect_saved_pvp_progress(
					rworld, rb_id, rb_role, empty, "an unfinished fight left by the other player"
				)
	_free_pvp(refused)
	await process_frame


func _cap_ask(world, name: String, action: String, payload: Dictionary) -> Dictionary:
	world.rules.now_time = world.clock_now()
	return _rule_ask(world, name, action, payload)


func _answer_has_line(answer: Dictionary, text: String) -> bool:
	var view: Dictionary = answer.get("view", {})
	for raw: Variant in view.get("fight_lines", []):
		if String(raw).contains(text):
			return true
	var fight: Dictionary = view.get("fight", {})
	for raw_line: Variant in fight.get("log", []):
		if String(raw_line).contains(text):
			return true
	for raw_log: Variant in view.get("log", []):
		if String(raw_log).contains(text):
			return true
	return String(view.get("line", "")).contains(text)


func _saved_skill_character(world, character_id: String, role: String) -> Dictionary:
	var doc: Dictionary = world.store.load_character(character_id)
	var party: Variant = doc.get("party", {})
	if typeof(party) != TYPE_DICTIONARY:
		return {}
	var characters: Variant = (party as Dictionary).get("characters", {})
	if typeof(characters) != TYPE_DICTIONARY:
		return {}
	var character: Variant = (characters as Dictionary).get(role, {})
	if typeof(character) != TYPE_DICTIONARY:
		return {}
	return character


func _skill_state_of_doc(world, character_id: String, role: String) -> Dictionary:
	var character := _saved_skill_character(world, character_id, role)
	return {
		"progress_skills": character.get("progress_skills", {}),
		"skill_cap": character.get("skill_cap", {}),
	}


func _store_skill_state(
	store, character_id: String, role: String, times: Array, progress: Dictionary
) -> void:
	var doc: Dictionary = store.read_json(store.character_path(character_id))
	var party: Dictionary = doc.get("party", {})
	var characters: Dictionary = party.get("characters", {})
	var character: Dictionary = characters.get(role, {})
	character["skill_cap"] = {"times": times}
	character["progress_skills"] = progress
	characters[role] = character
	party["characters"] = characters
	doc["party"] = party
	store.write_json(store.character_path(character_id), doc)


func _start_cap_fight(world, name: String):
	_to_mark(world, name)
	world.rules.fixed_fight_seed = 31415
	var started: Dictionary = _cap_ask(world, name, "start_fight", {})
	if String(started.get("ignored", "")) != "":
		_fail(name + " could not start the cap test fight: " + str(started.get("ignored", "")))
		return null
	var fid := String(world.rules.players[name].get("fight_id", ""))
	var fight = world.rules.fights.get(fid, null)
	if fight == null:
		_fail(name + " has no fight object for the cap test")
		return null
	fight.auto_npc = false
	_clean_env(fight)
	fight.setup["props"] = []
	fight.prop_states = {}
	_reset(fight, 0)
	return fight


func _finish_cap_fight(world, name: String, fight, where: String) -> void:
	if fight == null:
		return
	fight.fighters["right"]["health"] = 0
	fight._check_health_end()
	var tick: Dictionary = _cap_ask(world, name, "fight_tick", {})
	if String(tick.get("ignored", "")) != "":
		_fail(where + " finish tick was refused: " + str(tick.get("ignored", "")))
	_cap_ask(world, name, "fight_close", {})


func _login_cap(world, peer: int, character_id: String):
	var client = _account_client(world, peer)
	client.send("login", {"email": "cap@example.com", "password": "correct horse"})
	client.send("enter", {"character": character_id})
	if not bool(client.login_result.get("ok", false)):
		_fail("the cap test login failed: " + str(client.login_result.get("line", "")))
	return client


## The skill gain cap counts server-accepted acts for one character, gives no
## skill use over the cap with a plain line, saves with the character, rolls
## from server time, survives reconnect and restart, and ignores client claims.
func _test_skill_gain_caps() -> void:
	if SkillCaps.HOURLY_CAP <= 0 or SkillCaps.DAILY_CAP < SkillCaps.HOURLY_CAP:
		_fail(
			"the skill cap constants are not in order: "
			+ str(SkillCaps.HOURLY_CAP)
			+ " / "
			+ str(SkillCaps.DAILY_CAP)
		)
	if SkillCaps.CAP_LINE.is_empty() or SkillCaps.CAP_LINE.contains("PLACEHOLDER"):
		_fail("the skill cap line is not a plain line: " + SkillCaps.CAP_LINE)
	var path := base + "/skill_caps"
	var world = _world(path)
	world.now_override = 1000.0
	var client = _sign_in(world, 1, "cap@example.com", "correct horse", "Capped")
	var id := String(world.rules.players.get("Capped", {}).get("character", ""))
	if id.is_empty():
		_fail("the cap test character did not enter")
		client.link = Callable()
		client.queue_free()
		world.queue_free()
		return
	var role := String(world.rules.players["Capped"].get("role", ""))
	var config := Progress.load_config()
	# Acts under the cap give skill use and save with the character.
	var fight = _start_cap_fight(world, "Capped")
	if fight == null:
		client.link = Callable()
		client.queue_free()
		world.queue_free()
		return
	for i in 3:
		world.now_override += 1.1
		var answer: Dictionary = _cap_ask(world, "Capped", "fight_action", {"id": "brace"})
		if String(answer.get("ignored", "")) != "" or not bool(answer.get("changed", false)):
			_fail("a skill act under the cap was refused: " + str(answer.get("ignored", "")))
		if _answer_has_line(answer, SkillCaps.CAP_LINE):
			_fail("a skill act under the cap showed the cap line")
		if int(fight.fighters["left"].get("progress_earned", 0)) != i + 1:
			_fail(
				"a skill act under the cap did not give skill use: "
				+ str(fight.fighters["left"].get("progress_earned", 0))
			)
	if (
		Progress.level_of(fight.fighters["left"], "guarding", config) != 2
		or Progress.experience_of(fight.fighters["left"], "guarding", config) != 1
	):
		_fail(
			(
				"three guarding acts under the cap did not give level 2 and 1 experience: "
				+ str(Progress.skills_of(fight.fighters["left"], config))
			)
		)
	_finish_cap_fight(world, "Capped", fight, "the under-cap fight")
	var saved_char := _saved_skill_character(world, id, role)
	if (SkillCaps.state_of(saved_char).get("times", []) as Array).size() != 3:
		_fail(
			(
				"the accepted skill acts were not saved with the character: "
				+ str(saved_char.get("skill_cap", {}))
			)
		)
	if (
		Progress.level_of(saved_char, "guarding", config) != 2
		or Progress.experience_of(saved_char, "guarding", config) != 1
	):
		_fail(
			"the skill gain under the cap was not saved: " + str(Progress.skills_of(saved_char, config))
		)
	# A client-sent claim changes nothing.
	var saved_before := JSON.stringify(_skill_state_of_doc(world, id, role))
	var claim_actions := [
		["set_skill_cap", {"times": []}],
		["skill_cap", {"times": []}],
		["clear_skill_cap", {}],
		["reset_skill_cap", {}],
		["set_skill", {"skill": "guarding", "level": 60, "experience": 0}],
		["set_progress_skills", {"guarding": {"level": 60, "experience": 0}}],
	]
	for entry: Array in claim_actions:
		var claim_payload: Dictionary = entry[1]
		var claim: Dictionary = _cap_ask(world, "Capped", String(entry[0]), claim_payload)
		if String(claim.get("ignored", "")) == "":
			_fail("a client-sent skill claim was not refused: " + str(entry[0]))
	if JSON.stringify(_skill_state_of_doc(world, id, role)) != saved_before:
		_fail("a client-sent skill claim changed the saved skill or cap state")
	world.now_override += 1.1
	var claim_fight = _start_cap_fight(world, "Capped")
	if claim_fight != null:
		var left_progress := JSON.stringify(claim_fight.fighters["left"].get("progress_skills", {}))
		var left_cap := JSON.stringify(claim_fight.fighters["left"].get("skill_cap", {}))
		var bad: Dictionary = _cap_ask(
			world,
			"Capped",
			"fight_action",
			{
				"id": "brace",
				"skill_cap": {"times": []},
				"progress_skills": {"guarding": {"level": 60, "experience": 0}},
				"level": 60,
				"experience": 99,
			}
		)
		if String(bad.get("ignored", "")) != "the server rolls and keeps every number":
			_fail(
				"a fight action with a skill claim gave the wrong line: "
				+ str(bad.get("ignored", ""))
			)
		if (
			JSON.stringify(claim_fight.fighters["left"].get("progress_skills", {})) != left_progress
			or JSON.stringify(claim_fight.fighters["left"].get("skill_cap", {})) != left_cap
		):
			_fail("a client-sent fight skill claim changed the fight copy")
		if JSON.stringify(_skill_state_of_doc(world, id, role)) != saved_before:
			_fail("a client-sent fight skill claim changed the saved character")
		_cap_ask(world, "Capped", "fight_leave", {})
	# The hourly cap: one act short of the cap, then the capped act gives none.
	var store = world.store
	client.link = Callable()
	client.queue_free()
	world.queue_free()
	await process_frame
	var hour_now := 2000.0
	var hour_times: Array = []
	for i in SkillCaps.HOURLY_CAP - 1:
		hour_times.append(hour_now - 100.0)
	_store_skill_state(store, id, role, hour_times, {"guarding": {"level": 1, "experience": 1}})
	world = _world(path)
	world.now_override = hour_now
	var back = _login_cap(world, 2, id)
	var loaded_party: Dictionary = world.rules.view("Capped").get("party", {})
	var loaded_char: Dictionary = loaded_party.get("characters", {}).get(role, {})
	if (SkillCaps.state_of(loaded_char).get("times", []) as Array).size() != SkillCaps.HOURLY_CAP - 1:
		_fail(
			(
				"the saved cap uses did not load with the character: "
				+ str(loaded_char.get(SkillCaps.FIELD, {}))
			)
		)
	fight = _start_cap_fight(world, "Capped")
	if fight == null:
		back.link = Callable()
		back.queue_free()
		world.queue_free()
		await process_frame
		return
	world.now_override = hour_now
	var edge: Dictionary = _cap_ask(world, "Capped", "fight_action", {"id": "brace"})
	if String(edge.get("ignored", "")) != "" or _answer_has_line(edge, SkillCaps.CAP_LINE):
		_fail("the act at the hourly cap edge was refused: " + str(edge.get("ignored", "")))
	if int(fight.fighters["left"].get("progress_earned", 0)) != 1:
		_fail("the act at the hourly cap edge did not give skill use")
	if (
		Progress.level_of(fight.fighters["left"], "guarding", config) != 2
		or Progress.experience_of(fight.fighters["left"], "guarding", config) != 0
	):
		_fail(
			(
				"the act at the hourly cap edge did not open level 2: "
				+ str(Progress.skills_of(fight.fighters["left"], config))
			)
		)
	world.now_override = hour_now + 1.1
	var capped: Dictionary = _cap_ask(world, "Capped", "fight_action", {"id": "brace"})
	if String(capped.get("ignored", "")) != "" or not bool(capped.get("changed", false)):
		_fail(
			"an act over the hourly cap was refused instead of gaining nothing: "
			+ str(capped.get("ignored", ""))
		)
	if not _answer_has_line(capped, SkillCaps.CAP_LINE):
		_fail(
			(
				"an act over the hourly cap gave no plain cap line: "
				+ str(capped.get("view", {}).get("fight_lines", []))
			)
		)
	if int(fight.fighters["left"].get("progress_earned", 0)) != 1:
		_fail("an act over the hourly cap still gave skill use")
	if (
		Progress.level_of(fight.fighters["left"], "guarding", config) != 2
		or Progress.experience_of(fight.fighters["left"], "guarding", config) != 0
	):
		_fail(
			(
				"an act over the hourly cap changed the old level: "
				+ str(Progress.skills_of(fight.fighters["left"], config))
			)
		)
	_finish_cap_fight(world, "Capped", fight, "the hourly cap fight")
	saved_char = _saved_skill_character(world, id, role)
	if (SkillCaps.state_of(saved_char).get("times", []) as Array).size() != SkillCaps.HOURLY_CAP:
		_fail(
			(
				"the hourly cap acts were not saved with the character: "
				+ str(saved_char.get("skill_cap", {}))
			)
		)
	if (
		Progress.level_of(saved_char, "guarding", config) != 2
		or Progress.experience_of(saved_char, "guarding", config) != 0
	):
		_fail(
			(
				"the saved character did not keep its old level after the hourly cap: "
				+ str(Progress.skills_of(saved_char, config))
			)
		)
	# A restart, a relog and a reconnect do not reset the cap.
	store = world.store
	back.link = Callable()
	back.queue_free()
	world.queue_free()
	await process_frame
	var back_now := hour_now + 2.0
	world = _world(path)
	world.now_override = back_now
	back = _login_cap(world, 3, id)
	loaded_party = world.rules.view("Capped").get("party", {})
	loaded_char = loaded_party.get("characters", {}).get(role, {})
	if (SkillCaps.state_of(loaded_char).get("times", []) as Array).size() != SkillCaps.HOURLY_CAP:
		_fail(
			(
				"a restart did not keep the saved cap uses: "
				+ str(loaded_char.get(SkillCaps.FIELD, {}))
			)
		)
	world._on_peer_disconnected(3)
	back.link = Callable()
	back.queue_free()
	await process_frame
	back = _login_cap(world, 4, id)
	loaded_party = world.rules.view("Capped").get("party", {})
	loaded_char = loaded_party.get("characters", {}).get(role, {})
	if (SkillCaps.state_of(loaded_char).get("times", []) as Array).size() != SkillCaps.HOURLY_CAP:
		_fail(
			(
				"a reconnect reset the saved cap uses: "
				+ str(loaded_char.get(SkillCaps.FIELD, {}))
			)
		)
	fight = _start_cap_fight(world, "Capped")
	if fight != null:
		world.now_override = back_now + 1.1
		var after_back: Dictionary = _cap_ask(world, "Capped", "fight_action", {"id": "brace"})
		if not _answer_has_line(after_back, SkillCaps.CAP_LINE):
			_fail("a reconnect reset the hourly cap: the act after reconnect was not capped")
		if int(fight.fighters["left"].get("progress_earned", 0)) != 0:
			_fail("a skill act after reconnect still gave skill use over the cap")
		_cap_ask(world, "Capped", "fight_leave", {})
	# The hourly window rolls off on server time.
	world.now_override = hour_now + 3700.0
	fight = _start_cap_fight(world, "Capped")
	if fight != null:
		var rolled: Dictionary = _cap_ask(world, "Capped", "fight_action", {"id": "brace"})
		if String(rolled.get("ignored", "")) != "" or _answer_has_line(rolled, SkillCaps.CAP_LINE):
			_fail("the hourly cap did not roll off after an hour: " + str(rolled.get("ignored", "")))
		if int(fight.fighters["left"].get("progress_earned", 0)) != 1:
			_fail("an act after the hourly window rolled off gave no skill use")
		if (
			Progress.level_of(fight.fighters["left"], "guarding", config) != 2
			or Progress.experience_of(fight.fighters["left"], "guarding", config) != 1
		):
			_fail(
				(
					"the act after the hourly window rolled off did not raise the skill: "
					+ str(Progress.skills_of(fight.fighters["left"], config))
				)
			)
		_finish_cap_fight(world, "Capped", fight, "the hourly rolling window fight")
	# The daily cap: one act short of the day cap, then the capped act gives none.
	store = world.store
	back.link = Callable()
	back.queue_free()
	world.queue_free()
	await process_frame
	var daily_now := 50000.0
	var daily_times: Array = []
	for i in SkillCaps.DAILY_CAP - 1:
		daily_times.append(daily_now - 7200.0)
	_store_skill_state(store, id, role, daily_times, {"guarding": {"level": 1, "experience": 0}})
	world = _world(path)
	world.now_override = daily_now
	back = _login_cap(world, 5, id)
	loaded_party = world.rules.view("Capped").get("party", {})
	loaded_char = loaded_party.get("characters", {}).get(role, {})
	if (SkillCaps.state_of(loaded_char).get("times", []) as Array).size() != SkillCaps.DAILY_CAP - 1:
		_fail("the saved daily cap uses did not load with the character")
	fight = _start_cap_fight(world, "Capped")
	if fight != null:
		var day_edge: Dictionary = _cap_ask(world, "Capped", "fight_action", {"id": "brace"})
		if String(day_edge.get("ignored", "")) != "" or _answer_has_line(day_edge, SkillCaps.CAP_LINE):
			_fail("an act under the daily cap was refused: " + str(day_edge.get("ignored", "")))
		if int(fight.fighters["left"].get("progress_earned", 0)) != 1:
			_fail("an act under the daily cap gave no skill use")
		world.now_override = daily_now + 1.1
		var day_capped: Dictionary = _cap_ask(world, "Capped", "fight_action", {"id": "brace"})
		if String(day_capped.get("ignored", "")) != "" or not bool(day_capped.get("changed", false)):
			_fail(
				"an act over the daily cap was refused instead of gaining nothing: "
				+ str(day_capped.get("ignored", ""))
			)
		if not _answer_has_line(day_capped, SkillCaps.CAP_LINE):
			_fail("an act over the daily cap gave no plain cap line")
		if int(fight.fighters["left"].get("progress_earned", 0)) != 1:
			_fail("an act over the daily cap still gave skill use")
		if (
			Progress.level_of(fight.fighters["left"], "guarding", config) != 1
			or Progress.experience_of(fight.fighters["left"], "guarding", config) != 1
		):
			_fail(
				(
					"an act over the daily cap changed the old level: "
					+ str(Progress.skills_of(fight.fighters["left"], config))
				)
			)
		_finish_cap_fight(world, "Capped", fight, "the daily cap fight")
		saved_char = _saved_skill_character(world, id, role)
		if (SkillCaps.state_of(saved_char).get("times", []) as Array).size() != SkillCaps.DAILY_CAP:
			_fail(
				(
					"the daily cap acts were not saved with the character: "
					+ str(saved_char.get("skill_cap", {}))
				)
			)
		if (
			Progress.level_of(saved_char, "guarding", config) != 1
			or Progress.experience_of(saved_char, "guarding", config) != 1
		):
			_fail(
				(
					"the saved character did not keep its old level after the daily cap: "
					+ str(Progress.skills_of(saved_char, config))
				)
			)
		world.now_override = daily_now + 79201.0
		fight = _start_cap_fight(world, "Capped")
		if fight != null:
			var day_rolled: Dictionary = _cap_ask(world, "Capped", "fight_action", {"id": "brace"})
			if String(day_rolled.get("ignored", "")) != "" or _answer_has_line(day_rolled, SkillCaps.CAP_LINE):
				_fail("the daily cap did not roll off after a day: " + str(day_rolled.get("ignored", "")))
			if int(fight.fighters["left"].get("progress_earned", 0)) != 1:
				_fail("an act after the daily window rolled off gave no skill use")
			if Progress.level_of(fight.fighters["left"], "guarding", config) != 2:
				_fail(
					(
						"an act after the daily window rolled off did not raise the level: "
						+ str(Progress.skills_of(fight.fighters["left"], config))
					)
				)
			_finish_cap_fight(world, "Capped", fight, "the daily rolling window fight")
	# A chapter tag that raises a skill uses the same cap.
	var probe_party: Dictionary = Rules.new_party(["vanguard"], roles, {})
	var probe_char: Dictionary = MethodScript.character(probe_party, "vanguard")
	probe_char["skill_cap"] = {"times": []}
	var probe_now := 9000.0
	for i in SkillCaps.HOURLY_CAP:
		WorldRulesScript.note_tag(
			probe_party,
			probe_char,
			"strike",
			1,
			world.rules.hints,
			world.rules.traits,
			world.rules.skills,
			probe_now + float(i) * 1.1
		)
	var uses_after_cap := Skills.uses_of(probe_char, "fight hand to hand")
	if uses_after_cap != SkillCaps.HOURLY_CAP:
		_fail("chapter skill acts under the cap did not give skill use: " + str(uses_after_cap))
	var extra_ok := WorldRulesScript.note_tag(
		probe_party,
		probe_char,
		"strike",
		1,
		world.rules.hints,
		world.rules.traits,
		world.rules.skills,
		probe_now + float(SkillCaps.HOURLY_CAP) * 1.1
	)
	if extra_ok:
		_fail("a chapter skill act over the cap was accepted")
	if Skills.uses_of(probe_char, "fight hand to hand") != uses_after_cap:
		_fail("a chapter skill act over the cap gave skill use")
	var cap_logged := false
	var probe_log: Array = probe_party.get("log", [])
	for raw_probe: Variant in probe_log:
		if String(raw_probe).contains(SkillCaps.CAP_LINE):
			cap_logged = true
	if not cap_logged:
		_fail("a chapter skill act over the cap gave no plain cap line: " + str(probe_log))
	if (SkillCaps.state_of(probe_char).get("times", []) as Array).size() != SkillCaps.HOURLY_CAP:
		_fail(
			(
				"the chapter cap did not keep its accepted acts: "
				+ str(probe_char.get(SkillCaps.FIELD, {}))
			)
		)
	back.link = Callable()
	back.queue_free()
	world.queue_free()
	await process_frame


## Work and fights share the same skill gains caps in both directions: work acts
## count toward the fight cap and fight acts count toward the work cap.
func _test_work_uses_fight_cap_both_ways() -> void:
	# Work fills the last open cap slot; the next fight act is then capped.
	var world = _world(base + "/work_cap_work_first")
	world.now_override = 2000.0
	var client = _sign_in(world, 1, "workcap@example.com", "correct horse", "Worker")
	world.links["Worker"] = client.receive_view
	var id := String(world.rules.players.get("Worker", {}).get("character", ""))
	var role := String(world.rules.players.get("Worker", {}).get("role", ""))
	if id.is_empty() or role.is_empty() or not world.rules.party.get("characters", {}).has(role):
		_fail("the work cap test character did not enter")
		client.link = Callable()
		client.queue_free()
		world.queue_free()
		await process_frame
		return
	var character: Dictionary = world.rules.party["characters"][role]
	var edge_times: Array = []
	for i in SkillCaps.HOURLY_CAP - 1:
		edge_times.append(2000.0 - 100.0)
	character["skill_cap"] = {"times": edge_times}
	world.rules.players["Worker"]["x"] = WorldWorkScript.WORK_TILE.x
	world.rules.players["Worker"]["y"] = WorldWorkScript.WORK_TILE.y
	world.now_override = 2000.0
	var worked: Dictionary = _cap_ask(world, "Worker", "work", {})
	if String(worked.get("ignored", "")) != "" or not bool(worked.get("changed", false)):
		_fail("the work act at the cap edge was refused: " + str(worked.get("ignored", "")))
	var skill_name := String(
		world.rules.skills.get(WorldWorkScript.SKILL_ID, {}).get("name", "")
	)
	if String(worked.get("view", {}).get("line", "")) != WorldWorkScript.work_line(skill_name):
		_fail("the work act at the cap edge gave no work line")
	if (SkillCaps.state_of(character).get("times", []) as Array).size() != SkillCaps.HOURLY_CAP:
		_fail("the work act at the cap edge did not fill the shared cap")
	var saved_char := _saved_skill_character(world, id, role)
	if Skills.uses_of(saved_char, WorldWorkScript.SKILL_ID) != 1:
		_fail("the work act at the cap edge did not save one skill use")
	if (SkillCaps.state_of(saved_char).get("times", []) as Array).size() != SkillCaps.HOURLY_CAP:
		_fail("the work act at the cap edge was not saved in the shared cap")
	var fight = _start_cap_fight(world, "Worker")
	if fight != null:
		world.now_override = 2000.0
		var capped: Dictionary = _cap_ask(world, "Worker", "fight_action", {"id": "brace"})
		if String(capped.get("ignored", "")) != "" or not _answer_has_line(capped, SkillCaps.CAP_LINE):
			_fail("a fight act over the cap filled by work gave no cap line")
		if int(fight.fighters["left"].get("progress_earned", 0)) != 0:
			_fail("a fight act over the cap filled by work still gained a fight skill")
		_finish_cap_fight(world, "Worker", fight, "the work-first cap fight")
		saved_char = _saved_skill_character(world, id, role)
		if (SkillCaps.state_of(saved_char).get("times", []) as Array).size() != SkillCaps.HOURLY_CAP:
			_fail("the work-filled shared cap changed after the fight")
	client.link = Callable()
	client.queue_free()
	world.queue_free()
	await process_frame
	# A fight fills the last open cap slot; the next work act is then capped.
	var world2 = _world(base + "/work_cap_fight_first")
	world2.now_override = 2000.0
	var client2 = _sign_in(world2, 1, "workcap2@example.com", "correct horse", "WorkerTwo")
	world2.links["WorkerTwo"] = client2.receive_view
	var id2 := String(world2.rules.players.get("WorkerTwo", {}).get("character", ""))
	var role2 := String(world2.rules.players.get("WorkerTwo", {}).get("role", ""))
	if id2.is_empty() or role2.is_empty() or not world2.rules.party.get("characters", {}).has(role2):
		_fail("the fight cap test character did not enter")
		client2.link = Callable()
		client2.queue_free()
		world2.queue_free()
		await process_frame
		return
	var character2: Dictionary = world2.rules.party["characters"][role2]
	var edge_times2: Array = []
	for i in SkillCaps.HOURLY_CAP - 1:
		edge_times2.append(2000.0 - 100.0)
	character2["skill_cap"] = {"times": edge_times2}
	var fight2 = _start_cap_fight(world2, "WorkerTwo")
	if fight2 != null:
		world2.now_override = 2000.0
		var edge: Dictionary = _cap_ask(world2, "WorkerTwo", "fight_action", {"id": "brace"})
		if String(edge.get("ignored", "")) != "" or _answer_has_line(edge, SkillCaps.CAP_LINE):
			_fail("the fight act at the cap edge was refused: " + str(edge.get("ignored", "")))
		if int(fight2.fighters["left"].get("progress_earned", 0)) != 1:
			_fail("the fight act at the cap edge did not gain a fight skill")
		world2.now_override = 2001.1
		_finish_cap_fight(world2, "WorkerTwo", fight2, "the fight-first cap fight")
		var saved2 := _saved_skill_character(world2, id2, role2)
		if (SkillCaps.state_of(saved2).get("times", []) as Array).size() != SkillCaps.HOURLY_CAP:
			_fail("the fight act at the cap edge did not fill the shared cap")
		world2.rules.players["WorkerTwo"]["x"] = WorldWorkScript.WORK_TILE.x
		world2.rules.players["WorkerTwo"]["y"] = WorldWorkScript.WORK_TILE.y
		world2.now_override = 2001.1
		var capped_work: Dictionary = _cap_ask(world2, "WorkerTwo", "work", {})
		if String(capped_work.get("ignored", "")) != "" or not bool(capped_work.get("changed", false)):
			_fail("work over the cap filled by fight was refused instead of gaining nothing")
		if String(capped_work.get("view", {}).get("line", "")) != SkillCaps.CAP_LINE:
			_fail("work over the cap filled by fight gave no cap line")
		var saved2b := _saved_skill_character(world2, id2, role2)
		if Skills.uses_of(saved2b, WorldWorkScript.SKILL_ID) != 0:
			_fail("work over the cap filled by fight still gave a skill use")
		if (SkillCaps.state_of(saved2b).get("times", []) as Array).size() != SkillCaps.HOURLY_CAP:
			_fail("work over the cap filled by fight changed the cap times")
		var doc2: Dictionary = world2.store.load_character(id2)
		if absf(float(doc2.get("work", {}).get("last", -1.0)) - 2001.1) > 0.001:
			_fail("the capped work act did not save its short wait")
	client2.link = Callable()
	client2.queue_free()
	world2.queue_free()
	await process_frame


func _test_pvp_health_saved_and_survives_restart() -> void:
	var path := base + "/pvp_health"
	var pair: Dictionary = _pvp_pair(path, 30)
	var world = pair["world"]
	_start_pvp_pair(world)
	var fid := String(world.rules.players["Rook"].get("fight_id", ""))
	var fight = world.rules.fights.get(fid, null)
	if fight == null:
		_fail("the health save pvp fight did not start")
		_free_pvp(pair)
		return
	_ask(world, "Rook", "fight_ring", {"choice": "press"})
	fight.fighters["left"]["health"] = 7
	fight.fighters["right"]["health"] = 0
	fight._check_health_end()
	_ask(world, "Rook", "fight_tick", {})
	var a_id := String(pair["a_id"])
	var b_id := String(pair["b_id"])
	var a_role := String(world.rules.players["Rook"].get("role", ""))
	var b_role := String(world.rules.players["Wren"].get("role", ""))
	var a_doc: Dictionary = world.store.load_character(a_id)
	var b_doc: Dictionary = world.store.load_character(b_id)
	if int(a_doc.get("party", {}).get("health", {}).get(a_role, -1)) != 7:
		_fail("the winner's fight health was not saved: " + str(a_doc.get("party", {}).get("health", {})))
	if int(b_doc.get("party", {}).get("health", {}).get(b_role, -1)) != 0:
		_fail("the loser's fight health was not saved: " + str(b_doc.get("party", {}).get("health", {})))
	if int(a_doc.get("last_fight", {}).get("health", {}).get("left", -1)) != 7:
		_fail("the saved last fight health does not match the fight")
	if int(world.rules.view("Rook").get("party", {}).get("health", {}).get(a_role, -1)) != 7:
		_fail("the live party health does not match the saved fight health")
	_free_pvp(pair)
	await process_frame
	var again = _world(path)
	var back = _account_client(again, 2)
	back.send("login", {"email": "a@example.com", "password": "correct horse"})
	back.send("enter", {"character": a_id})
	again.links["Rook"] = back.receive_view
	if not bool(back.login_result.get("ok", false)):
		_fail("the health save character did not load again: " + str(back.login_result.get("line", "")))
	else:
		var view: Dictionary = again.rules.view("Rook")
		if int(view.get("party", {}).get("health", {}).get(a_role, -1)) != 7:
			_fail("the saved fight health did not survive a restart")
		var doc: Dictionary = again.store.load_character(a_id)
		if int(doc.get("last_fight", {}).get("health", {}).get("left", -1)) != 7:
			_fail("the last fight result did not survive a restart")
		if (doc.get("fight_log", []) as Array).is_empty():
			_fail("the winner's fight log did not survive a restart")
	again.queue_free()


# --- 22. the street changes the fight -----------------------------------


func _log_has(f: Fight, text: String) -> bool:
	for line: Variant in f.log:
		if String(line).contains(text):
			return true
	return false


func _test_a_prop_state_changes_a_percent() -> void:
	var draw := FightDraw.new()
	var f := _fight(7)
	f.setup["props"] = ["bin"]
	f.prop_states = {}
	_reset(f, 3)
	_clean_env(f)
	f.fighters["left"]["stamina"] = 10
	f.fighters["left"]["read_edge"] = 0
	var before: Dictionary = f.percent_for_action("left", "strike")
	var line_before := Fight.percent_line(before)
	var image_before: Image = draw.render(f.state_for("you"))
	f._use_prop("left", "bin")
	var after: Dictionary = f.percent_for_action("left", "strike")
	var line_after := Fight.percent_line(after)
	if f._prop_state("bin") != "moved":
		_fail("the bin did not move to its moved state: " + f._prop_state("bin"))
	if int(after.get("hit", 0)) >= int(before.get("hit", 0)):
		_fail("a moved bin did not lower the hit percent: " + str(before) + " vs " + str(after))
	if line_before == line_after or not line_after.contains("bin"):
		_fail("the moved bin did not show in the percent line: " + line_after)
	if not _log_has(f, "the bin rolls"):
		_fail("the bin move is not in the log")
	var image_after: Image = draw.render(f.state_for("you"))
	if image_before.get_data() == image_after.get_data():
		_fail("the moved bin did not change the picture")
	if String(f.action_check("left", "prop:bin").get("reason", "")) != "that prop is already down":
		_fail("a moved prop was offered again")
	# a broken lamp darkens the street and changes the percent
	var g := _fight(7)
	g.setup["props"] = ["lamp"]
	g.prop_states = {}
	_reset(g, 0)
	_clean_env(g)
	g.fighters["left"]["stamina"] = 10
	g.fighters["left"]["read_edge"] = 0
	before = g.percent_for_action("left", "strike")
	g._use_prop("left", "lamp")
	after = g.percent_for_action("left", "strike")
	if g._prop_state("lamp") != "broken":
		_fail("the lamp did not break")
	if int(after.get("hit", 0)) >= int(before.get("hit", 0)):
		_fail("a broken lamp did not lower the hit percent: " + str(before) + " vs " + str(after))
	if not Fight.percent_line(after).contains("lamp"):
		_fail("the broken lamp did not show in the percent line: " + Fight.percent_line(after))
	if not _log_has(g, "the lamp breaks"):
		_fail("the broken lamp is not in the log")
	# bench cover protects one side and leaves the other side alone
	var h := _fight(7)
	h.setup["props"] = ["bench"]
	h.prop_states = {}
	_reset(h, 0)
	_clean_env(h)
	var left_before: Dictionary = h.percent_for_action("left", "strike")
	var right_before: Dictionary = h.percent_for_action("right", "strike")
	h._use_prop("left", "bench")
	var left_after: Dictionary = h.percent_for_action("left", "strike")
	var right_after: Dictionary = h.percent_for_action("right", "strike")
	if int(right_after.get("hit", 0)) >= int(right_before.get("hit", 0)):
		_fail("bench cover did not lower the other side's hit percent")
	if int(left_after.get("hit", 0)) != int(left_before.get("hit", 0)):
		_fail("bench cover lowered the protected side's own hit percent")
	if not Fight.percent_line(right_after).contains("bench"):
		_fail("bench cover did not show in the other side's percent line")


func _test_a_crowd_changes_a_percent() -> void:
	var draw := FightDraw.new()
	var f := _fight(7)
	_reset(f, 0)
	_clean_env(f)
	f.fighters["left"]["stamina"] = 10
	f.fighters["left"]["read_edge"] = 0
	var before: Dictionary = f.percent_for_action("left", "strike")
	var read_before := f.read_percent("left")
	var line_before := Fight.percent_line(before)
	var image_before: Image = draw.render(f.state_for("you"))
	f._crowd_transition("gathered", f.fighters["left"])
	var after: Dictionary = f.percent_for_action("left", "strike")
	var read_after := f.read_percent("left")
	if int(after.get("hit", 0)) >= int(before.get("hit", 0)):
		_fail("a gathered crowd did not lower the hit percent")
	if read_after >= read_before:
		_fail("a gathered crowd did not lower the read percent")
	if line_before == Fight.percent_line(after) or not Fight.percent_line(after).contains("crowd"):
		_fail("the crowd did not show in the percent line: " + Fight.percent_line(after))
	if not _log_has(f, "the crowd gathers"):
		_fail("the crowd gather is not in the log")
	var image_after: Image = draw.render(f.state_for("you"))
	if image_before.get_data() == image_after.get_data():
		_fail("the gathered crowd did not change the picture")
	f._crowd_transition("shouting", f.fighters["left"])
	if f.read_percent("left") >= read_after:
		_fail("a shouting crowd did not lower the read percent again")
	f._crowd_transition("scattered", f.fighters["left"])
	if String(f.env.get("crowd", "")) != "scattered" or int(f.crowd_state.get("count", -1)) != 0:
		_fail("the scattered crowd did not leave the server state: " + str(f.crowd_state))
	if not _log_has(f, "the crowd scatters"):
		_fail("the crowd scatter is not in the log")
	# heavy moves gather, shout and scatter the crowd
	var g := _fight(7)
	_reset(g, 0)
	_clean_env(g)
	g._crowd_on_heavy("left", false, false)
	if String(g.env.get("crowd", "")) != "gathered":
		_fail("a heavy move did not gather the crowd")
	g._crowd_on_heavy("left", false, false)
	if String(g.env.get("crowd", "")) != "shouting":
		_fail("a second heavy move did not make the crowd shout")
	g._crowd_on_heavy("left", true, false)
	if String(g.env.get("crowd", "")) != "scattered":
		_fail("a knock into the crowd did not scatter it")


func _test_a_weather_step_changes_a_percent() -> void:
	var draw := FightDraw.new()
	var f := _fight(7)
	_reset(f, 0)
	_clean_env(f)
	f.env["weather"] = "rain"
	f.env["crowd"] = "scattered"
	f.crowd_state = {"state": "scattered", "count": 0}
	f.fighters["left"]["stamina"] = 10
	f.fighters["left"]["read_edge"] = 0
	var before: Dictionary = f.percent_for_action("left", "strike")
	var line_before := Fight.percent_line(before)
	var image_before: Image = draw.render(f.state_for("you"))
	f.clock = Fight.WEATHER_STEP_AT - 1
	f.advance(1)
	var after: Dictionary = f.percent_for_action("left", "strike")
	if String(f.env.get("weather", "")) != "rain_heavy":
		_fail("rain did not get heavier at the weather step: " + String(f.env.get("weather", "")))
	if int(after.get("hit", 0)) >= int(before.get("hit", 0)):
		_fail("heavier rain did not lower the hit percent")
	if line_before == Fight.percent_line(after) or not Fight.percent_line(after).contains("rain"):
		_fail("heavy rain did not show in the percent line: " + Fight.percent_line(after))
	if not _log_has(f, "the rain gets heavier"):
		_fail("the heavier rain line is not in the log")
	var env_text := "\n".join(PackedStringArray(f.state_for("you").get("env_lines", [])))
	if not env_text.contains("heavy rain"):
		_fail("heavy rain is not listed in the environment lines: " + env_text)
	var image_after: Image = draw.render(f.state_for("you"))
	if image_before.get_data() == image_after.get_data():
		_fail("heavier rain did not change the picture")
	# wind changes to gusting wind and changes the percent
	var g := _fight(7)
	_reset(g, 0)
	_clean_env(g)
	g.env["weather"] = "wind"
	g.env["crowd"] = "scattered"
	g.crowd_state = {"state": "scattered", "count": 0}
	g.fighters["left"]["stamina"] = 10
	g.fighters["left"]["read_edge"] = 0
	before = g.percent_for_action("left", "strike")
	g.clock = Fight.WEATHER_STEP_AT - 1
	g.advance(1)
	after = g.percent_for_action("left", "strike")
	if String(g.env.get("weather", "")) != "wind_gust":
		_fail("wind did not change at the weather step: " + String(g.env.get("weather", "")))
	if int(after.get("hit", 0)) >= int(before.get("hit", 0)):
		_fail("changing wind did not lower the hit percent")
	if not Fight.percent_line(after).contains("wind") or not _log_has(g, "the wind changes"):
		_fail("the wind change is not shown")
	# dusk goes to night and changes the percent
	var h := _fight(7)
	_reset(h, 0)
	_clean_env(h)
	h.time_of_day = "dusk"
	h.env["light"] = "dusk"
	h.env["crowd"] = "scattered"
	h.crowd_state = {"state": "scattered", "count": 0}
	h.fighters["left"]["stamina"] = 10
	h.fighters["left"]["read_edge"] = 0
	before = h.percent_for_action("left", "strike")
	h.clock = Fight.TIME_STEP_AT - 1
	h.advance(1)
	after = h.percent_for_action("left", "strike")
	if String(h.time_of_day) != "night" or String(h.env.get("light", "")) != "night":
		_fail("the light did not go from dusk to night: " + str(h.world_state()))
	if int(after.get("hit", 0)) >= int(before.get("hit", 0)):
		_fail("night did not lower the hit percent from dusk")
	if not Fight.percent_line(after).contains("night") or not _log_has(h, "dusk to night"):
		_fail("the light change is not shown")


func _test_the_fight_moves_to_a_second_spot() -> void:
	var f := _fight(7)
	_reset(f, 0)
	_clean_env(f)
	if f.spots.size() < 2:
		_fail("the fight setup has no second spot")
		return
	var first_props: Array = f._active_props().duplicate()
	var draw := FightDraw.new()
	var before_state: Dictionary = f.state_for("you")
	var before_image: Image = draw.render(before_state)
	f.fighters["right"]["poise"] = 1
	f.fighters["left"]["stats"]["might"] = 4
	f.fighters["left"]["skills"]["fight hand to hand"] = 4
	if not _hit_once(f, "strike"):
		_fail("the second spot test strike never landed")
		return
	if f.spot_index != 1 or not f.spot_moved:
		_fail("the stagger did not move the fight to the second spot")
		return
	var after_state: Dictionary = f.state_for("you")
	if (
		int(after_state.get("spot_index", -1)) != 1
		or String(after_state["spot"].get("name", "")) != "second spot"
	):
		_fail("the state does not name the second spot: " + str(after_state.get("spot", {})))
	if String(f.env.get("spot", "")) != "second spot":
		_fail("the environment did not move to the second spot")
	var second_props: Array = f._active_props()
	if second_props.is_empty() or second_props == first_props:
		_fail("the second spot did not bring its own clutter: " + str(second_props))
	for pid: Variant in second_props:
		if first_props.has(pid):
			_fail("a prop came back in the second spot: " + String(pid))
	if after_state["spot"].get("ground", {}) == before_state["spot"].get("ground", {}):
		_fail("the second spot has the same ground")
	if (
		String(after_state["spot"].get("light", ""))
		== String(before_state["spot"].get("light", ""))
	):
		_fail("the second spot has the same light")
	if not _log_has(f, "moves to the second spot"):
		_fail("the move to the second spot is not in the log")
	if not Fight.percent_line(f.percent_for_action("left", "strike")).contains("second spot"):
		_fail("the second spot is not in the percent line")
	var after_image: Image = draw.render(after_state)
	if after_image.get_data() == before_image.get_data():
		_fail("the move to the second spot did not change the picture")
	if not draw.errors.is_empty():
		_fail("the second spot picture failed: " + str(draw.errors))
	# pvp fights move to the second spot too
	var party_a := _party()
	var party_b := Rules.new_party(["weaver"], roles, {})
	var p := Fight.new()
	p.start_pvp(7, "A", "vanguard", party_a, "B", "weaver", party_b, roles, rpg_skills)
	p.auto_npc = false
	_reset(p, 0)
	_clean_env(p)
	p.fighters["right"]["poise"] = 1
	p.fighters["left"]["stats"]["might"] = 4
	p.fighters["left"]["skills"]["fight hand to hand"] = 4
	if not _hit_once(p, "strike") or p.spot_index != 1:
		_fail("a pvp fight did not move to the second spot")


func _test_replay_with_props_crowd_and_weather() -> void:
	var f: Fight = null
	var chosen_prop := ""
	for seed_value in range(1, 120):
		var one := _fight(seed_value, [], "vanguard", false)
		if String(one.setup.get("time", "day")) == "night":
			continue
		if String(one.env.get("crowd", "quiet")) != "quiet":
			continue
		for pid: Variant in one._active_props():
			if bool(one.action_check("left", "prop:" + String(pid)).get("ok", false)):
				chosen_prop = String(pid)
				f = one
				break
		if f != null:
			break
	if f == null:
		_fail("no seed gave a mid-band prop and a quiet crowd")
		return
	var used: Dictionary = f.act("left", "prop:" + chosen_prop)
	if not bool(used.get("ok", false)):
		_fail("the replay test could not use its prop: " + str(used))
		return
	if f._prop_state(chosen_prop) == "standing":
		_fail("the replay test prop did not change state")
	f.advance(Fight.MAX_CLOCK - f.clock)
	if not f.finished:
		_fail("the replay test fight did not finish")
		return
	if not _log_has(f, "the crowd gathers"):
		_fail("the replay test has no crowd change in the log")
	if not (
		_log_has(f, "the rain gets heavier")
		or _log_has(f, "the wind changes")
		or _log_has(f, "the cold turns to sleet")
		or _log_has(f, "the weather changes")
	):
		_fail("the replay test has no weather change in the log")
	if not _log_has(f, "the light changes"):
		_fail("the replay test has no light change in the log")
	var world: Dictionary = f.result.get("world", {})
	if world.is_empty() or int(world.get("spot", -1)) < 0:
		_fail("the replay test result has no world state")
	var check: Dictionary = f.replay()
	if not bool(check.get("ok", false)):
		_fail("the fight with props, crowd and weather did not replay identically: " + str(check))
		return
	if not bool(check.get("same_log", false)) or not bool(check.get("same_result", false)):
		_fail("the replay with props, crowd and weather differs")
	if (check.get("log", []) as Array) != f.log:
		_fail("the replay log with props, crowd and weather is not the same list")


func _test_drawn_frames_match_the_numbers() -> void:
	var f := _fight(7)
	_reset(f, 0)
	var move_id := _inject(f, "left", f.base_parts("powerful"))
	f.begin_move("left", "move:" + move_id)
	var draw := FightDraw.new()
	var checked := 0
	var guard := 0
	while String(f.fighters["left"]["phase"]) != "idle" and guard < 120:
		guard += 1
		var state: Dictionary = f.state_for("you")
		var clock := int(state.get("clock", 0))
		for fid: String in ["left", "right"]:
			var sf: Dictionary = state["fighters"][fid]
			var fr: Dictionary = draw.fighter_frame(sf, state)
			checked += 1
			var phase := String(sf.get("phase", "idle"))
			var start := int(sf.get("phase_start", 0))
			var finish := int(sf.get("phase_end", 0))
			var mv: Dictionary = sf.get("move", {})
			var parts: Dictionary = mv.get("parts", {})
			if String(fr.get("phase", "")) != phase:
				_fail("the drawn frame phase differs from the numbers at " + str(clock))
			if int(fr.get("phase_start", -1)) != start or int(fr.get("phase_end", -1)) != finish:
				_fail("the drawn frame window differs from the numbers at " + str(clock))
			var span := maxi(1, finish - start)
			var want_progress := clampf(float(clock - start) / float(span), 0.0, 1.0)
			if phase != "idle" and clock >= finish:
				want_progress = 1.0
			if phase == "idle":
				want_progress = 0.0
			if absf(float(fr.get("progress", 0.0)) - want_progress) > 0.0001:
				_fail(
					(
						"the drawn frame progress disagrees at "
						+ str(clock)
						+ ": "
						+ str(fr.get("progress", 0.0))
						+ " vs "
						+ str(want_progress)
					)
				)
			var want_in := phase == "idle" or (clock >= start and clock <= finish)
			if bool(fr.get("in_window", false)) != want_in:
				_fail("the drawn frame window flag disagrees at " + str(clock))
			if bool(fr.get("down", false)) != bool(sf.get("down", false)):
				_fail("the drawn frame down flag disagrees at " + str(clock))
			if bool(fr.get("staggered", false)) != bool(sf.get("staggered", false)):
				_fail("the drawn frame stagger flag disagrees at " + str(clock))
			for key: String in ["line", "angle", "distance", "when", "weight"]:
				var fallback := "high"
				if key == "angle":
					fallback = "straight"
				elif key == "distance":
					fallback = "close"
				elif key == "when":
					fallback = "during"
				elif key == "weight":
					fallback = "normal"
				if String(fr.get(key, "")) != String(parts.get(key, fallback)):
					_fail("the drawn frame " + key + " disagrees with the parts at " + str(clock))
			if String(fr.get("effect", "")) != String(mv.get("effect", "")):
				_fail("the drawn frame effect disagrees with the move at " + str(clock))
		var image: Image = draw.render(state)
		if image == null or image.get_width() != 1280 or image.get_height() != 720:
			_fail("a frame picture is not 1280x720")
			break
		f.advance(1)
	if checked == 0:
		_fail("the frame test never checked a frame")
	# a state clock past the window must clamp to the end and report outside
	var late_state: Dictionary = f.state_for("you")
	late_state["clock"] = int(late_state.get("clock", 0)) + 100
	for fid: String in ["left", "right"]:
		var sf2: Dictionary = late_state["fighters"][fid]
		var fr2: Dictionary = draw.fighter_frame(sf2, late_state)
		if String(fr2.get("phase", "idle")) != "idle":
			if float(fr2.get("progress", 0.0)) > 1.0 or float(fr2.get("progress", 0.0)) < 0.0:
				_fail("a late drawn frame left 0..1")
			if bool(fr2.get("in_window", true)):
				_fail("a late drawn frame said it was still in the window")


# --- 22. the client, F and E, and the solo town -------------------------


func _test_the_client_and_the_start_keys() -> void:
	var client = ClientScene.instantiate()
	client.address = ""
	root.add_child(client)
	var sent: Array = []
	client.link = func(message: Dictionary) -> void: sent.append(message)
	(
		client
		. receive_view(
			{
				"title": "",
				"text": "",
				"page": false,
				"party": {"roles": [], "stats": {}, "health": {}, "items": [], "characters": {}},
				"journal": [],
				"buttons": [],
			}
		)
	)
	var f_key := InputEventKey.new()
	f_key.keycode = KEY_F
	f_key.pressed = true
	client._unhandled_input(f_key)
	if sent.is_empty() or String(sent[0].get("action", "")) != "start_fight":
		_fail("F in the town does not send start_fight")
	var e_key := InputEventKey.new()
	e_key.keycode = KEY_E
	e_key.pressed = true
	client._unhandled_input(e_key)
	if sent.size() < 2 or String(sent[1].get("action", "")) != "press":
		_fail("E in the town no longer sends press")
	# the fight scene shows the picks, the percents, the log and greyed buttons
	var picks_fight := _fight(7)
	var pick_state: Dictionary = picks_fight.state_for("you")
	client.receive_view(
		{
			"party": {"roles": [], "stats": {}, "health": {}, "items": [], "characters": {}},
			"journal": [],
			"buttons": [],
			"fight": pick_state
		}
	)
	if not client.fight_visible():
		_fail("the client does not show the fight scene for a fight state")
	var pick_texts: Array = client._fight.button_texts()
	var has_category := false
	var has_percent := false
	for text: String in pick_texts:
		if text.contains("Offence High") or text.contains("Offence Low"):
			has_category = true
		if text.contains("Hit ") and text.contains("block ") and text.contains("parry "):
			has_percent = true
	if not has_category or not has_percent:
		_fail("the pick buttons do not show categories and percents: " + str(pick_texts))
	var f := _fight(7)
	_reset(f, 6)
	client.receive_view(
		{
			"party": {"roles": [], "stats": {}, "health": {}, "items": [], "characters": {}},
			"journal": [],
			"buttons": [],
			"fight": f.state_for("you")
		}
	)
	var texts: Array = client._fight.button_texts()
	var greyed := false
	for text: String in texts:
		if text.begins_with("Strike - needs close or near"):
			greyed = true
	if not greyed:
		_fail("the client does not show the greyed strike with its reason: " + str(texts))
	sent.clear()
	client._fight.picked.emit("some-move")
	client._fight.moved.emit("move:some-id", {"category": "offence_high"})
	client._fight.pressed.emit()
	client._fight.ticked.emit()
	var kinds: Array = []
	for message: Dictionary in sent:
		kinds.append(String(message.get("action", "")))
	for want: String in ["fight_pick", "fight_move", "fight_press"]:
		if not kinds.has(want):
			_fail("the client does not send " + want + ": " + str(kinds))
	if kinds.has("fight_tick"):
		_fail("the client still sends a fight tick: " + str(kinds))
	var creature_fight := Fight.new()
	creature_fight.start_creature(7, "you", "vanguard", _creature_party(60), roles, rpg_skills, {}, "wild creature 1")
	var creature_state: Dictionary = creature_fight.state_for("you")
	client.receive_view(
		{
			"party": {"roles": [], "stats": {}, "health": {}, "items": [], "characters": {}},
			"journal": [],
			"buttons": [],
			"fight": creature_state
		}
	)
	var creature_status: Label = client._fight.get_node("Panel/Margin/Rows/Status")
	var status_text := creature_status.text
	if not status_text.contains("Reading: guarding level 60") or not status_text.contains("clear") or not status_text.contains("Shown hit"):
		_fail("the client creature fight display does not show reading, clear or vague and shown percents: " + status_text)
	if not status_text.contains(String(creature_state.get("tells", {}).get("right", "x"))):
		_fail("the client creature fight display does not show the shown tell: " + status_text)
	var creature_buttons: Array = client._fight.button_texts()
	var first_creature_pct: Dictionary = (creature_state.get("buttons", []) as Array)[0].get("percents", {})
	if creature_buttons.is_empty() or not String(creature_buttons[0]).contains("H%d B%d" % [int(first_creature_pct.get("hit", 0)), int(first_creature_pct.get("block", 0))]):
		_fail("the client creature move buttons do not show the shown percents: " + str(creature_buttons))
	client.queue_free()
	# the solo town: F starts a fight on the marked tile, E still opens the chapter
	var town = TownScene.instantiate()
	root.add_child(town)
	await process_frame
	town.you = town.map.mark
	if not town.start_fight():
		_fail("the solo town does not start a fight on the marked tile")
	if town.chapter_open():
		_fail("starting a fight opened the chapter")
	if not town.fight_open():
		_fail("the solo town does not show the fight")
	var town_clock := int(town._fight.clock)
	town._on_fight_tick()
	if int(town._fight.clock) != town_clock + 1:
		_fail("the solo town fight does not tick on the clock")
	var first_offer := ""
	for card: Dictionary in town._fight.offers_for("left", "start"):
		if not bool(card.get("disabled", false)):
			first_offer = String(card.get("id", ""))
			break
	var before_pick := int(town._fight.clock)
	town._on_fight_pick(first_offer)
	if int(town._fight.clock) <= before_pick:
		_fail("the solo town fight did not cost a pick on the clock")
	town.press()
	if town.chapter_open():
		_fail("E opened the chapter while a fight was open")
	town._on_fight_close()
	if town.fight_open():
		_fail("the solo fight did not close")
	town.press()
	if not town.chapter_open():
		_fail("E on the marked tile no longer opens the chapter after a fight")
	town.queue_free()
	await process_frame


func _test_online_fight_view_from_server_message() -> void:
	var client = ClientScene.instantiate()
	client.address = ""
	root.add_child(client)
	var sent: Array = []
	client.link = func(message: Dictionary) -> void: sent.append(message)
	var fake: Dictionary = _fight(7).state_for("you")
	fake["mode"] = "pvp"
	fake["you"] = "left"
	fake["finished"] = false
	fake["result"] = {}
	fake["clock"] = 12
	fake["time"] = 1.2
	fake["fighters"]["left"]["name"] = "Rook"
	fake["fighters"]["left"]["health"] = 7
	fake["fighters"]["left"]["health_max"] = 10
	fake["fighters"]["left"]["stamina"] = 6
	fake["fighters"]["left"]["stamina_max"] = 10
	fake["fighters"]["right"]["name"] = "Wren"
	fake["fighters"]["right"]["health"] = 4
	fake["fighters"]["right"]["health_max"] = 10
	fake["fighters"]["right"]["stamina"] = 3
	fake["fighters"]["right"]["stamina_max"] = 10
	fake["tells"] = {"left": "HEAD", "right": "BODY"}
	fake["percent"] = {
		"hit": 55,
		"block": 40,
		"parry": 20,
		"lines": [],
		"percent_line": "Hit 55%, block 40%, parry 20%",
		"link_line": "first move +0",
	}
	fake["moment"] = {}
	fake["picks"] = {
		"stage": "start",
		"need": 10,
		"have": 0,
		"offers": [
			{
				"id": "m1",
				"name": "PLACEHOLDER: Move One",
				"label": "PLACEHOLDER: Move One",
				"category": "offence_high",
				"category_name": "Offence High",
				"percent_line": "Hit 55%, block 40%, parry 20%",
				"percents": {"hit": 55, "block": 40, "parry": 20},
				"disabled": false,
				"reason": "",
				"windup": 4,
				"active": 3,
				"recovery": 4,
				"stamina": 0,
				"parts": {
					"category": "offence_high",
					"line": "high",
					"angle": "straight",
					"distance": "close",
					"ground": "planted",
					"when": "during",
					"weight": "normal",
					"link": "start",
				},
			}
		],
		"chosen": {"start": 0, "middle": 0, "end": 0},
	}
	fake["buttons"] = [
		{
			"id": "table:m1",
			"label": "PLACEHOLDER: Move One",
			"action": "fight_move",
			"payload": {"id": "table:m1"},
			"disabled": false,
			"reason": "",
			"category": "table",
			"kind": "press",
			"line": "A close high strike.",
			"tell": "HEAD",
			"parts": {},
			"percents": {"hit": 55, "block": 40, "parry": 20},
			"percent_line": "Hit 55%, block 40%, parry 20%",
			"link_line": "first move +0",
		}
	]
	fake["ring"] = {
		"choices": ["press", "hold", "give_ground"],
		"choice": "",
		"late": false,
		"valid": false,
		"rule": "press beats hold, hold beats give ground, give ground beats press",
	}
	fake["parry"] = {"open": -1, "close": -1, "ready": false, "windup": false}
	fake["log"] = ["t=0.0: Rook: begins. No roll. Server line."]
	fake["last_log"] = []
	fake["env_lines"] = []
	client.receive_view({"fight": fake, "fight_lines": [], "refused": ""})
	if not client.fight_visible():
		_fail("the client does not show the fight view for a server fight message")
	var status: String = client._fight._status.text
	for want: String in [
		"Rook",
		"health 7/10",
		"stamina 6/10",
		"Wren",
		"health 4/10",
		"stamina 3/10",
		"HEAD",
		"BODY",
		"hit 55%",
		"block 40%",
	]:
		if not status.contains(want):
			_fail("the server fight view does not show " + want + ": " + status)
	var offer_texts: Array = client._fight.button_texts()
	var has_offer := false
	for raw_text: Variant in offer_texts:
		var text := String(raw_text)
		if text.contains("Move One") and text.contains("55") and text.contains("40"):
			has_offer = true
	if not has_offer:
		_fail("the server fight view does not show the pick card with percents: " + str(offer_texts))
	var move_texts: Array = client._fight.move_button_texts()
	var has_table := false
	for raw_text: Variant in move_texts:
		var text := String(raw_text)
		if text.contains("Move One") and text.contains("H55") and text.contains("B40"):
			has_table = true
	if not has_table:
		_fail("the server fight view does not show the table move with percents: " + str(move_texts))
	sent.clear()
	var pressed_offer := false
	for child: Node in client._fight._buttons.get_children():
		var button := child as Button
		if button != null and button.text.contains("Move One"):
			button.pressed.emit()
			pressed_offer = true
			break
	if not pressed_offer:
		_fail("the server fight view has no pick button to press")
	elif sent.is_empty() or String(sent[0].get("action", "")) != "fight_pick":
		_fail("pressing a pick button did not send fight_pick: " + str(sent))
	elif String(sent[0].get("payload", {}).get("id", "")) != "m1":
		_fail("the pick command has the wrong id: " + str(sent))
	sent.clear()
	var pressed_move := false
	for child: Node in client._fight._moves.get_children():
		var button := child as Button
		if button != null and button.text.contains("Move One"):
			button.pressed.emit()
			pressed_move = true
			break
	if not pressed_move:
		_fail("the server fight view has no table move button to press")
	elif sent.is_empty() or String(sent[0].get("action", "")) != "fight_move":
		_fail("pressing a table move button did not send fight_move: " + str(sent))
	elif String(sent[0].get("payload", {}).get("id", "")) != "table:m1":
		_fail("the table move command has the wrong id: " + str(sent))
	for line: String in [
		"no window",
		"out of reach",
		"not enough stamina",
		"that fight is over",
		"the server rolls and keeps every number",
	]:
		client.receive_view({"fight": fake, "fight_lines": [], "refused": line})
		if client.last_refusal != line:
			_fail("the client did not keep the refusal line: " + line)
		if client._fight.notice_text() != line:
			_fail("the fight view did not show the refusal line: " + line)
		if not client._fight._result.text.contains(line):
			_fail("the result label did not show the refusal line: " + line)
		if not client._fight._notice.text.contains(line):
			_fail("the notice label did not show the refusal line: " + line)
	var finished: Dictionary = fake.duplicate(true)
	finished["finished"] = true
	finished["result"] = {
		"winner": "right",
		"loser": "left",
		"reason": "health",
		"health": {"left": 0, "right": 4},
	}
	finished["buttons"] = []
	finished["picks"] = {
		"stage": "",
		"need": 0,
		"have": 0,
		"offers": [],
		"chosen": {"start": 0, "middle": 0, "end": 0},
	}
	var server_result := "t=2.0: Wren: wins. No roll. Server result line."
	client.receive_view({"fight": finished, "fight_lines": [server_result], "refused": ""})
	if not client._fight._result.text.contains(server_result):
		_fail("the fight view did not show the server result line: " + client._fight._result.text)
	if not client._fight.log_text().contains(server_result):
		_fail("the fight log did not show the server result line: " + client._fight.log_text())
	if String(client.view.get("fight", {}).get("result", {}).get("winner", "")) != "right":
		_fail("the client changed the server result")
	finished["last_log"] = [server_result]
	client.receive_view({"fight": finished, "fight_lines": [], "refused": ""})
	if not client._fight._result.text.contains(server_result):
		_fail("the fight view did not show the server result from last_log")
	client.link = Callable()
	client.queue_free()


func _table_fight(seed_in := 7) -> Fight:
	var f := _fight(seed_in, [], "vanguard", false)
	_reset(f, 0)
	_clean_env(f)
	f.auto_npc = false
	return f


## Drives one creature round like Fight.creature_play and returns the locked
## active moment for each side, so a test can compare the applied percent
## with the clock-locked percent during the round.
func _creature_play_capture(f: Fight, move_id: String) -> Dictionary:
	var before := f.log.size()
	if not f.creature_mode or f.finished:
		return {"ok": false, "line": "the fight is over", "plans": {}}
	var action_id := String(move_id)
	if not action_id.begins_with("table:"):
		action_id = "table:" + action_id
	var tid := action_id.trim_prefix("table:")
	if f.table_move_def(tid).is_empty() or tid.begins_with("c_"):
		return {"ok": false, "line": "that move is not offered", "plans": {}}
	var check: Dictionary = f.action_check("left", action_id)
	if not bool(check.get("ok", false)):
		return {"ok": false, "line": String(check.get("reason", "the move cannot work")), "plans": {}}
	if not f._replaying:
		f.journal.append({"kind": "creature_play", "fid": "left", "id": action_id})
	f.awaiting_creature_pick = false
	var pending := f.creature_pending_intent
	var left_ans: Dictionary = f.begin_move("left", action_id, false)
	if not bool(left_ans.get("ok", false)):
		f.awaiting_creature_pick = true
		return {"ok": false, "line": String(left_ans.get("line", "the move cannot start")), "plans": {}}
	if not pending.is_empty():
		f.begin_move("right", "table:" + pending, false)
	var plans := {}
	var guard := 0
	while (
		not f.finished
		and guard < 600
		and (
			String(f.fighters["left"]["phase"]) != "idle"
			or String(f.fighters["right"]["phase"]) != "idle"
			or bool(f.fighters["left"]["staggered"])
			or bool(f.fighters["left"]["down"])
			or bool(f.fighters["right"]["staggered"])
			or bool(f.fighters["right"]["down"])
		)
	):
		f._advance_one()
		guard += 1
		for fid: String in ["left", "right"]:
			var plan: Dictionary = f.fighters[fid].get("table_plan", {})
			if not plan.is_empty() and not plans.has(fid):
				plans[fid] = plan.duplicate(true)
	if not f.finished and f.creature_round >= Fight.MAX_ROUNDS:
		f._finish_by_rounds()
	if f.finished:
		f.creature_pending_intent = ""
		f.creature_pending_tell = ""
		f.creature_pending_tell_clear = false
		f.creature_pending_clear_tell = ""
	else:
		f._creature_next_round()
	f.last_lines = f.log.slice(before)
	return {
		"ok": true,
		"line": String(f.last_lines[-1]) if not f.last_lines.is_empty() else "",
		"lines": f.last_lines.duplicate(),
		"plans": plans,
		"round": f.creature_round,
	}


func _training_fight(seed_in := 7, step := -1) -> Fight:
	var party := _party()
	var f := Fight.new()
	f.start_training(seed_in, "you", "vanguard", party, roles, rpg_skills, {}, step)
	f.auto_npc = true
	return f


func _trainer_lines(f: Fight) -> Array:
	var out: Array = []
	for raw: Variant in f.log:
		var line := String(raw)
		if line.contains(": PLACEHOLDER: Training Partner: "):
			out.append(line)
	return out


func _lines_have(lines: Array, wanted: String) -> bool:
	for raw: Variant in lines:
		if String(raw).contains(wanted):
			return true
	return false


func _chance_from_line(line: String) -> Dictionary:
	var at := line.find("Chance: hit ")
	if at < 0:
		return {}
	var text := line.substr(at)
	var bits := text.split("%")
	if bits.size() < 3:
		return {}
	var hit_text := String(bits[0]).trim_prefix("Chance: hit ")
	var block_text := String(bits[1]).trim_prefix(", block ")
	return {"hit": int(hit_text), "block": int(block_text)}


func _test_move_table_and_ring_rule() -> void:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://fight/moves.json"))
	if typeof(data) != TYPE_DICTIONARY:
		_fail("moves.json did not parse")
		return
	var doc: Dictionary = data
	if not String(doc.get("note", "")).contains("Jermont"):
		_fail("moves.json does not mark the table for Jermont")
	var raw_moves: Variant = doc.get("moves", [])
	if typeof(raw_moves) != TYPE_ARRAY:
		_fail("moves.json has no move list")
		return
	var entries: Array = raw_moves
	if entries.size() != 10:
		_fail("moves.json holds " + str(entries.size()) + " moves, not 10")
	var by_id := {}
	for raw: Variant in entries:
		if typeof(raw) != TYPE_DICTIONARY:
			_fail("a move entry is not an object")
			continue
		var entry: Dictionary = raw
		var mid := String(entry.get("id", ""))
		if mid.is_empty():
			_fail("a move entry has no id")
			continue
		by_id[mid] = entry
		if not String(entry.get("name", "")).begins_with("PLACEHOLDER:"):
			_fail("a move name is not marked as a placeholder: " + mid)
		if String(entry.get("aim", "")) not in ["head", "body", "legs"]:
			_fail("a move has no body part aim: " + mid)
		if int(entry.get("windup", 0)) <= 0 or int(entry.get("recovery", 0)) <= 0:
			_fail("a move has no wind-up or recovery: " + mid)
		if int(entry.get("reach", -1)) < 0 or int(entry.get("poise", -1)) < 0:
			_fail("a move has no reach or poise cost: " + mid)
		if String(entry.get("tell", "")) != String(entry.get("aim", "")).to_upper():
			_fail("a move tell does not match its aim: " + mid)
		if int(entry.get("active", 0)) <= 0:
			_fail("a move has no active ticks: " + mid)
		if not Fight.RING_CHOICES.has(String(entry.get("kind", ""))):
			_fail("a move has no triangle kind: " + mid)
		if not entry.has("accuracy") or not entry.has("block"):
			_fail("a move has no base land or block percent: " + mid)
		if String(entry.get("line", "")).is_empty():
			_fail("a move has no plain line for the player: " + mid)
		if not _lines_have(entry.keys(), "beats") or not _lines_have(entry.keys(), "beaten_by"):
			_fail("a move has no answers: " + mid)
	var kind_counts := {}
	for mid: String in by_id:
		var kind := String((by_id[mid] as Dictionary).get("kind", ""))
		kind_counts[kind] = int(kind_counts.get(kind, 0)) + 1
	for kind: String in Fight.RING_CHOICES:
		var count := int(kind_counts.get(kind, 0))
		if count < 1 or count > 4:
			_fail("the move kind balance is broken for " + kind + ": " + str(kind_counts))
	if kind_counts.size() != 3:
		_fail("the move kinds are not the three triangle kinds: " + str(kind_counts))
	var rules: Dictionary = doc.get("rules", {})
	for key: String in [
		"ring_bonus",
		"ring_penalty",
		"matchup_bonus",
		"matchup_penalty",
		"distance_hit",
		"signal_ticks",
	]:
		if not rules.has(key):
			_fail("moves.json has no rule number for " + key)
	for mid: String in by_id:
		var entry: Dictionary = by_id[mid]
		var beats_id := String(entry.get("beats", ""))
		var by_id2 := String(entry.get("beaten_by", ""))
		if not by_id.has(beats_id) or not by_id.has(by_id2):
			_fail("a move answer is not another move: " + mid)
			continue
		if beats_id == mid or by_id2 == mid:
			_fail("a move answers itself: " + mid)
		if String((by_id[beats_id] as Dictionary).get("beaten_by", "")) != mid:
			_fail("a move answer is not mutual: " + mid)
		if String((by_id[by_id2] as Dictionary).get("beats", "")) != mid:
			_fail("a move answer is not mutual: " + mid)
	var sorted: Array = entries.duplicate()
	sorted.sort_custom(
		func(a: Variant, b: Variant) -> bool:
			return int((a as Dictionary).get("reach", 0)) < int((b as Dictionary).get("reach", 0))
	)
	for i in range(1, sorted.size()):
		var prev: Dictionary = sorted[i - 1]
		var now: Dictionary = sorted[i]
		if int(prev.get("reach", 0)) < int(now.get("reach", 0)):
			if int(now.get("recovery", 0)) <= int(prev.get("recovery", 0)):
				_fail("further reach does not take longer recovery: " + String(now.get("id", "")))
			if int(now.get("accuracy", 0)) >= int(prev.get("accuracy", 0)):
				_fail("further reach is not less accurate: " + String(now.get("id", "")))
	var f := _table_fight(7)
	if f.table_moves().size() != entries.size():
		_fail("the fight engine did not load all ten moves")
	var buttons: Array = f.button_defs("left")
	var table_buttons := 0
	for button: Dictionary in buttons:
		if String(button.get("id", "")).begins_with("table:"):
			table_buttons += 1
	if table_buttons != entries.size():
		_fail("the fight buttons do not hold all ten moves: " + str(table_buttons))
	if f._ring_winner("press", "hold") != "a" or f._ring_winner("hold", "press") != "b":
		_fail("press does not beat hold")
	if f._ring_winner("hold", "give_ground") != "a" or f._ring_winner("give_ground", "hold") != "b":
		_fail("hold does not beat give ground")
	if (
		f._ring_winner("give_ground", "press") != "a"
		or f._ring_winner("press", "give_ground") != "b"
	):
		_fail("give ground does not beat press")
	for ring: String in Fight.RING_CHOICES:
		var loser := String(Fight.RING_BEATS[ring])
		var base_f := _table_fight(7)
		var base_pct: Dictionary = base_f.percent_for_action("left", "table:m6")
		var win_f := _table_fight(7)
		win_f.choose_ring("left", ring)
		win_f.choose_ring("right", loser)
		var win_pct: Dictionary = win_f.percent_for_action("left", "table:m6")
		if int(win_pct.get("hit", 0)) <= int(base_pct.get("hit", 0)):
			_fail(
				(
					"a winning ring did not raise hit: "
					+ ring
					+ " "
					+ str(base_pct.get("hit", 0))
					+ " -> "
					+ str(win_pct.get("hit", 0))
				)
			)
		if not _lines_have(win_pct.get("lines", []), "ring " + ring + " beats " + loser):
			_fail("the winning ring is not shown: " + ring)
		var lose_f := _table_fight(7)
		lose_f.choose_ring("left", loser)
		lose_f.choose_ring("right", ring)
		var lose_pct: Dictionary = lose_f.percent_for_action("left", "table:m6")
		if int(lose_pct.get("hit", 0)) >= int(base_pct.get("hit", 0)):
			_fail("a losing ring did not lower hit: " + loser)
		if not _lines_have(lose_pct.get("lines", []), "ring " + loser + " loses to " + ring):
			_fail("the losing ring is not shown: " + loser)
	var close_f := _table_fight(7)
	var far_f := _table_fight(7)
	if (
		int(close_f.percent_for_action("left", "table:m1").get("hit", 0))
		<= int(far_f.percent_for_action("left", "table:m6").get("hit", 0))
	):
		_fail("the close move is not more likely to land than the long move")
	for raw: Variant in entries:
		var entry: Dictionary = raw
		var mid := String(entry.get("id", ""))
		var tf := _table_fight(7)
		var poise_before := int(tf.fighters["left"]["poise"])
		var poise_cost := int(entry.get("poise", 0))
		if not bool(tf.begin_move("left", "table:" + mid).get("ok", false)):
			_fail("a table move did not start: " + mid)
			continue
		if poise_before - int(tf.fighters["left"]["poise"]) != poise_cost:
			_fail("a table move did not cost its poise: " + mid)
		if (
			int(tf.fighters["left"]["phase_end"]) - int(tf.fighters["left"]["phase_start"])
			!= int(entry.get("windup", 0))
		):
			_fail("a table move did not use its wind-up: " + mid)
		tf.advance(int(entry.get("windup", 0)))
		if String(tf.fighters["left"]["phase"]) != "active":
			_fail("a table move did not enter active: " + mid)
			continue
		if (
			int(tf.fighters["left"]["phase_end"]) - int(tf.fighters["left"]["phase_start"])
			!= int(entry.get("active", 0))
		):
			_fail("a table move did not use its active ticks: " + mid)
		tf.advance(int(tf.fighters["left"]["phase_end"]) - int(tf.fighters["left"]["phase_start"]))
		if String(tf.fighters["left"]["phase"]) != "recovery":
			_fail("a table move did not enter recovery: " + mid)
			continue
		if (
			int(tf.fighters["left"]["phase_end"]) - int(tf.fighters["left"]["phase_start"])
			!= int(entry.get("recovery", 0))
		):
			_fail("a table move did not use its recovery: " + mid)
		var reach_f := _table_fight(7)
		var reach := int(entry.get("reach", 0))
		_reset(reach_f, reach)
		_clean_env(reach_f)
		reach_f.auto_npc = false
		if not bool(reach_f.begin_move("left", "table:" + mid).get("ok", false)):
			_fail("a table move is refused at the edge of its reach: " + mid)
		var past_f := _table_fight(7)
		_reset(past_f, reach + 1)
		_clean_env(past_f)
		past_f.auto_npc = false
		if bool(past_f.begin_move("left", "table:" + mid).get("ok", true)):
			_fail("a table move is accepted past its reach: " + mid)


func _test_ten_start_moves() -> void:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://fight/moves.json"))
	if typeof(data) != TYPE_DICTIONARY:
		_fail("moves.json did not parse for the ten move check")
		return
	var doc: Dictionary = data
	var entries: Array = doc.get("moves", [])
	if entries.size() != 10:
		_fail("the ten move check found " + str(entries.size()) + " moves")
		return
	var by_id := {}
	for raw: Variant in entries:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = raw
		by_id[String(entry.get("id", ""))] = entry
	for mid: String in ["m1", "m2", "m3", "m4", "m5", "m6", "m7", "m8", "m9", "m10"]:
		if not by_id.has(mid):
			_fail("the ten move check has no " + mid)
			return
	var kind_counts := {"press": 0, "hold": 0, "give_ground": 0}
	for mid: String in by_id:
		var entry: Dictionary = by_id[mid]
		var kind := String(entry.get("kind", ""))
		if not kind_counts.has(kind):
			_fail("a move has no triangle kind: " + mid)
		else:
			kind_counts[kind] = int(kind_counts[kind]) + 1
		if String(entry.get("line", "")).is_empty():
			_fail("a move has no plain line for the player: " + mid)
	for kind: String in Fight.RING_CHOICES:
		var count := int(kind_counts[kind])
		if count < 1 or count > 4:
			_fail("the kind balance is broken for " + kind + ": " + str(kind_counts))
	if (
		int(kind_counts["press"]) != 4
		or int(kind_counts["hold"]) != 3
		or int(kind_counts["give_ground"]) != 3
	):
		_fail("the kind counts are not 4 press, 3 hold and 3 give_ground: " + str(kind_counts))
	if (
		Fight.RING_BEATS["press"] != "hold"
		or Fight.RING_BEATS["hold"] != "give_ground"
		or Fight.RING_BEATS["give_ground"] != "press"
	):
		_fail("the triangle rule no longer holds")
	var f := _table_fight(7)
	if f.table_moves().size() != 10:
		_fail("the engine did not load all ten moves")
	var rules: Dictionary = doc.get("rules", {})
	var signal_ticks := int(rules.get("signal_ticks", 2))
	if signal_ticks != 2:
		_fail("the tell window is not two ticks: " + str(signal_ticks))
	for mid: String in ["m7", "m8", "m9", "m10"]:
		var def: Dictionary = by_id[mid]
		if f.table_move_def(mid).is_empty():
			_fail("the engine has no table entry for " + mid)
			continue
		var wind := int(def.get("windup", 0))
		var active := int(def.get("active", 0))
		var recovery := int(def.get("recovery", 0))
		var timing := _table_fight(7)
		var started: Dictionary = timing.begin_move("left", "table:" + mid)
		if not bool(started.get("ok", false)):
			_fail("a new move did not start for its timing check: " + mid)
			continue
		if String(timing.fighters["left"]["phase"]) != "windup":
			_fail("a new move did not begin in wind-up: " + mid)
			continue
		if (
			int(timing.fighters["left"]["phase_end"])
			- int(timing.fighters["left"]["phase_start"])
			!= wind
		):
			_fail("a new move wind-up does not match its file: " + mid)
		var seen_tell := 0
		var guard := 0
		while String(timing.fighters["left"]["phase"]) == "windup" and guard < 40:
			var state: Dictionary = timing.state_for("you")
			var tell := String(state.get("tells", {}).get("left", ""))
			var elapsed := int(timing.clock) - int(timing.fighters["left"]["phase_start"])
			if elapsed < signal_ticks:
				if tell != String(def.get("tell", "")):
					_fail("a new move did not show its tell before the active window: " + mid)
				seen_tell += 1
			elif not tell.is_empty():
				_fail("a new move showed its tell after two ticks: " + mid)
			timing.advance(1)
			guard += 1
		if seen_tell != signal_ticks:
			_fail("a new move showed " + str(seen_tell) + " tell ticks, not 2: " + mid)
		if String(timing.fighters["left"]["phase"]) != "active":
			_fail("a new move did not reach its active window: " + mid)
			continue
		if (
			int(timing.fighters["left"]["phase_end"])
			- int(timing.fighters["left"]["phase_start"])
			!= active
		):
			_fail("a new move active window does not match its file: " + mid)
		timing.advance(active)
		if String(timing.fighters["left"]["phase"]) != "recovery":
			_fail("a new move did not reach recovery: " + mid)
			continue
		if (
			int(timing.fighters["left"]["phase_end"])
			- int(timing.fighters["left"]["phase_start"])
			!= recovery
		):
			_fail("a new move recovery does not match its file: " + mid)
	# m7 gains ground before it strikes.
	var gain := _table_fight(7)
	gain.set_distance(2)
	_clean_env(gain)
	gain.auto_npc = false
	var before_gain := gain.distance_int()
	var gain_start: Dictionary = gain.begin_move("left", "table:m7")
	if not bool(gain_start.get("ok", false)):
		_fail("the gain ground move did not start at distance 2: " + str(gain_start))
	elif gain.distance_int() >= before_gain:
		_fail("the gain ground move did not close distance")
	elif not _lines_have(gain.log, "gains ground"):
		_fail("the gain ground move did not say it gained ground in the log")
	# m8 gives ground and raises a guard, and raises Guarding.
	var retreat := _table_fight(7)
	retreat.set_distance(1)
	_clean_env(retreat)
	retreat.auto_npc = false
	var before_retreat := retreat.distance_int()
	var retreat_start: Dictionary = retreat.begin_move("left", "table:m8")
	if not bool(retreat_start.get("ok", false)):
		_fail("the guard retreat move did not start at distance 1: " + str(retreat_start))
	else:
		var shown_retreat := {}
		var guard_guard := 0
		while (
			guard_guard < 40
			and not retreat.finished
			and String(retreat.fighters["left"]["phase"]) != "idle"
		):
			retreat.advance(1)
			guard_guard += 1
			var moment: Dictionary = retreat.state_for("you").get("moment", {})
			if (
				String(moment.get("attacker", "")) == "left"
				and bool(moment.get("locked", false))
				and shown_retreat.is_empty()
			):
				shown_retreat = moment.duplicate(true)
		if retreat.distance_int() <= before_retreat:
			_fail("the guard retreat move did not give ground")
		if (
			String(retreat.fighters["left"]["stance"]) != "brace"
			or int(retreat.fighters["left"]["guard_defence"]) <= 0
		):
			_fail("the guard retreat move did not raise a guard")
		if (
			not _lines_have(retreat.log, "Gives ground")
			or not _lines_have(retreat.log, "Guard is up")
		):
			_fail("the guard retreat move log wording is missing: " + str(retreat.log))
		var retreat_skills := _progress_state(retreat)
		if int(retreat_skills.get("guarding", {}).get("experience", -1)) != 1:
			_fail("the guard retreat move did not raise Guarding: " + str(retreat_skills))
		var used_retreat := {}
		for raw_line: Variant in retreat.log:
			var line := String(raw_line)
			if line.contains(": vanguard: ") and line.contains("Chance: hit "):
				var chance := _chance_from_line(line)
				if not chance.is_empty():
					used_retreat = chance
		if shown_retreat.is_empty() or used_retreat.is_empty():
			_fail("the guard retreat move did not show and log its percent")
		elif (
			int(shown_retreat.get("hit", -1)) != int(used_retreat.get("hit", -2))
			or int(shown_retreat.get("block", -1)) != int(used_retreat.get("block", -2))
		):
			_fail("the guard retreat shown percent differs from the used percent")
	# m9 misses a defender with no guard.
	var punish_miss := _table_fight(7)
	punish_miss.auto_npc = false
	var right_health_before := int(punish_miss.fighters["right"]["health"])
	var miss_start: Dictionary = punish_miss.begin_move("left", "table:m9")
	if not bool(miss_start.get("ok", false)):
		_fail("the guard punish move did not start without a guard: " + str(miss_start))
	else:
		var miss_guard := 0
		while (
			miss_guard < 40
			and not punish_miss.finished
			and String(punish_miss.fighters["left"]["phase"]) != "idle"
		):
			punish_miss.advance(1)
			miss_guard += 1
		if int(punish_miss.fighters["right"]["health"]) != right_health_before:
			_fail("the guard punish move damaged a defender with no guard")
		if not _lines_have(punish_miss.log, "No guard to punish"):
			_fail("the guard punish miss has no clear log line: " + str(punish_miss.log))
	# m9 lands on a held guard, breaks it, raises Striking and matches shown percents.
	var punish_hit := false
	for seed_value in range(1, 40):
		var hold_f := _table_fight(seed_value)
		hold_f.auto_npc = false
		hold_f.act("right", "brace")
		if String(hold_f.fighters["right"]["stance"]) != "brace":
			_fail("the guard test brace did not raise a guard")
			break
		var hp_before := int(hold_f.fighters["right"]["health"])
		var hit_start: Dictionary = hold_f.begin_move("left", "table:m9")
		if not bool(hit_start.get("ok", false)):
			_fail("the guard punish move did not start against a guard: " + str(hit_start))
			break
		var shown_hold := {}
		var guard_wait := 0
		while (
			guard_wait < 40
			and not hold_f.finished
			and String(hold_f.fighters["left"]["phase"]) != "idle"
		):
			hold_f.advance(1)
			guard_wait += 1
			var moment: Dictionary = hold_f.state_for("you").get("moment", {})
			if (
				String(moment.get("attacker", "")) == "left"
				and bool(moment.get("locked", false))
				and shown_hold.is_empty()
			):
				shown_hold = moment.duplicate(true)
		if int(hold_f.fighters["right"]["health"]) >= hp_before:
			continue
		punish_hit = true
		if (
			String(hold_f.fighters["right"]["stance"]) == "brace"
			or int(hold_f.fighters["right"]["guard_defence"]) > 0
		):
			_fail("the guard punish move did not break the held guard")
		if not _lines_have(hold_f.log, "The guard breaks"):
			_fail("the guard punish move has no guard break log line: " + str(hold_f.log))
		var punish_skills := _progress_state(hold_f)
		if int(punish_skills.get("striking", {}).get("experience", -1)) != 1:
			_fail("a landed guard punish did not raise Striking: " + str(punish_skills))
		var used_hold := {}
		for raw_line: Variant in hold_f.log:
			var line := String(raw_line)
			if line.contains(": vanguard: ") and line.contains("Chance: hit "):
				var chance := _chance_from_line(line)
				if not chance.is_empty():
					used_hold = chance
		if shown_hold.is_empty() or used_hold.is_empty():
			_fail("the guard punish move did not show and log its percent")
		elif (
			int(shown_hold.get("hit", -1)) != int(used_hold.get("hit", -2))
			or int(shown_hold.get("block", -1)) != int(used_hold.get("block", -2))
		):
			_fail("the guard punish shown percent differs from the used percent")
		break
	if not punish_hit:
		_fail("the guard punish move did not land in 40 seeds against a held guard")
	# m10 works only at short reach and misses past close range.
	for far in [1, 2, 6]:
		var far_f := _table_fight(7)
		far_f.set_distance(int(far))
		_clean_env(far_f)
		far_f.auto_npc = false
		var far_hp := int(far_f.fighters["right"]["health"])
		var far_start: Dictionary = far_f.begin_move("left", "table:m10")
		if bool(far_start.get("ok", true)):
			_fail("the short reach move started at distance " + str(far))
		if not String(far_start.get("line", "")).contains("out of reach"):
			_fail("the short reach refusal does not say out of reach: " + str(far_start))
		if int(far_f.fighters["right"]["health"]) != far_hp:
			_fail("the refused short reach move changed health")
	var close_f := _table_fight(7)
	var close_start: Dictionary = close_f.begin_move("left", "table:m10")
	if not bool(close_start.get("ok", false)):
		_fail("the short reach move did not start at close range: " + str(close_start))
	# The shown percent matches the used percent for m7 and m10.
	for mid: String in ["m7", "m10"]:
		var pct_f := _table_fight(7)
		if mid == "m7":
			pct_f.set_distance(2)
			_clean_env(pct_f)
			pct_f.auto_npc = false
		if not bool(pct_f.begin_move("left", "table:" + mid).get("ok", false)):
			_fail("a new move did not start for its percent check: " + mid)
			continue
		var shown_new := {}
		var pct_guard := 0
		while (
			pct_guard < 40
			and not pct_f.finished
			and String(pct_f.fighters["left"]["phase"]) != "idle"
		):
			pct_f.advance(1)
			pct_guard += 1
			var moment: Dictionary = pct_f.state_for("you").get("moment", {})
			if (
				String(moment.get("attacker", "")) == "left"
				and bool(moment.get("locked", false))
				and shown_new.is_empty()
			):
				shown_new = moment.duplicate(true)
		var used_new := {}
		for raw_line: Variant in pct_f.log:
			var line := String(raw_line)
			if line.contains(": vanguard: ") and line.contains("Chance: hit "):
				var chance := _chance_from_line(line)
				if not chance.is_empty():
					used_new = chance
		if shown_new.is_empty() or used_new.is_empty():
			_fail("a new move did not show and log its percent: " + mid)
		elif (
			int(shown_new.get("hit", -1)) != int(used_new.get("hit", -2))
			or int(shown_new.get("block", -1)) != int(used_new.get("block", -2))
		):
			_fail("a new move shown percent differs from the used percent: " + mid)


func _test_table_matchups() -> void:
	var f := _table_fight(7)
	var entries: Array = f.table_moves()
	for raw: Variant in entries:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = raw
		var mid := String(entry.get("id", ""))
		var answer_id := String(entry.get("beats", ""))
		var winner := _table_fight(7)
		var started_l: Dictionary = winner.begin_move("left", "table:" + mid)
		var started_r: Dictionary = winner.begin_move("right", "table:" + answer_id)
		if not bool(started_l.get("ok", false)) or not bool(started_r.get("ok", false)):
			_fail("a table match-up pair did not start: " + mid + " vs " + answer_id)
			continue
		if not _lines_have(
			winner.percent_for_action("left", "table:" + mid).get("lines", []),
			"move beats " + answer_id
		):
			_fail("the table move did not beat its answer in percent: " + mid)
		if not _lines_have(
			winner.percent_for_action("right", "table:" + answer_id).get("lines", []),
			"move loses to " + mid
		):
			_fail("the answered move did not lose in percent: " + answer_id)
		var beaten_id := String(entry.get("beaten_by", ""))
		var loser := _table_fight(7)
		loser.begin_move("left", "table:" + mid)
		loser.begin_move("right", "table:" + beaten_id)
		if not _lines_have(
			loser.percent_for_action("left", "table:" + mid).get("lines", []),
			"move loses to " + beaten_id
		):
			_fail("the table move did not lose to its counter: " + mid)
		if not _lines_have(
			loser.percent_for_action("right", "table:" + beaten_id).get("lines", []),
			"move beats " + mid
		):
			_fail("the counter move did not beat the table move: " + mid)


func _test_table_distance_percent_and_late() -> void:
	var f := _table_fight(7)
	_reset(f, 2)
	_clean_env(f)
	f.auto_npc = false
	if not bool(f.begin_move("left", "table:m3").get("ok", false)):
		_fail("the reach-2 move did not start at distance 2")
	var g := _table_fight(7)
	_reset(g, 3)
	_clean_env(g)
	g.auto_npc = false
	var edge: Dictionary = g.begin_move("left", "table:m3")
	if bool(edge.get("ok", true)) or String(edge.get("line", "")) != "out of reach":
		_fail("the reach-2 move was not refused one step past its reach: " + str(edge))
	var near_f := _table_fight(7)
	var far_f := _table_fight(7)
	_reset(far_f, 2)
	_clean_env(far_f)
	far_f.auto_npc = false
	var near_hit := int(near_f.percent_for_action("left", "table:m1").get("hit", 0))
	var far_hit := int(far_f.percent_for_action("left", "table:m1").get("hit", 0))
	if near_hit <= far_hit:
		_fail(
			"distance did not lower the shown hit percent: " + str(near_hit) + " vs " + str(far_hit)
		)
	# the shown percent before the active moment ends is the percent used.
	var h := _table_fight(7)
	if not bool(h.begin_move("left", "table:m1").get("ok", false)):
		_fail("the percent test table move did not start")
		return
	h.advance(4)
	var active_state: Dictionary = h.state_for("you")
	var moment: Dictionary = active_state.get("moment", {})
	if not bool(moment.get("active", false)) or not bool(moment.get("locked", false)):
		_fail("the active moment is not locked: " + str(moment))
		return
	if int(active_state["percent"].get("hit", -1)) != int(moment.get("hit", -2)):
		_fail("the shown hit percent differs from the moment percent")
	if int(active_state["percent"].get("block", -1)) != int(moment.get("block", -2)):
		_fail("the shown block percent differs from the moment percent")
	h.advance(1)
	var before_end: Dictionary = h.state_for("you")
	var shown: Dictionary = before_end.get("moment", {})
	h.advance(2)
	var used := {}
	for line: Variant in h.log:
		var chance := _chance_from_line(String(line))
		if not chance.is_empty():
			used = chance
	if used.is_empty():
		_fail("the table move did not log its used percent: " + str(h.log))
	elif (
		int(shown.get("hit", -1)) != int(used.get("hit", -2))
		or int(shown.get("block", -1)) != int(used.get("block", -2))
	):
		_fail(
			"the shown percent did not equal the used percent: " + str(shown) + " vs " + str(used)
		)
	# a fighter who does nothing takes the move and gives no bonus.
	var idle_f := _table_fight(7)
	idle_f.fighters["left"]["skills"][Fight.STRIKE_SKILL] = 5
	var before_health := int(idle_f.fighters["right"]["health"])
	idle_f.begin_move("left", "table:m1")
	idle_f.advance(4)
	var no_choice_state: Dictionary = idle_f.state_for("you")
	var no_lines: Array = no_choice_state.get("moment", {}).get("lines", [])
	if (
		_lines_have(no_lines, "ring")
		or _lines_have(no_lines, "move beats")
		or _lines_have(no_lines, "move loses")
	):
		_fail("a fighter with no choice got a bonus: " + str(no_lines))
	idle_f.advance(3)
	if int(idle_f.fighters["right"]["health"]) >= before_health:
		_fail("an idle fighter did not take the other's table move: " + str(idle_f.log))
	# a late choice made in the active moment gets nothing.
	var late_f := _table_fight(7)
	late_f.begin_move("left", "table:m1")
	late_f.advance(4)
	var locked_moment: Dictionary = late_f.state_for("you").get("moment", {})
	var late_ring: Dictionary = late_f.choose_ring("right", "press")
	if not bool(late_ring.get("late", false)):
		_fail("a ring choice in the active moment was not late: " + str(late_ring))
	if not String(late_ring.get("line", "")).contains("Late choice gets nothing"):
		_fail("a late ring choice did not say it gets nothing: " + str(late_ring))
	if not bool(late_f.fighters["right"]["ring_late"]):
		_fail("a late ring choice was not marked late")
	late_f.begin_move("right", "table:m6")
	var still_moment: Dictionary = late_f.state_for("you").get("moment", {})
	if (
		int(still_moment.get("hit", -1)) != int(locked_moment.get("hit", -2))
		or int(still_moment.get("block", -1)) != int(locked_moment.get("block", -2))
	):
		_fail(
			(
				"a late choice changed the locked percents: "
				+ str(locked_moment)
				+ " vs "
				+ str(still_moment)
			)
		)
	if _lines_have(still_moment.get("lines", []), "ring"):
		_fail("a late ring choice added a bonus: " + str(still_moment.get("lines", [])))
	# a wrong read takes the penalty; a correct read gets the bonus.
	var base_read := _table_fight(7)
	var base_block := int(
		base_read._percent_core("right", base_read._action_info("right", "strike")).get("block", 0)
	)
	var good_read := _table_fight(7)
	good_read.begin_move("left", "table:m1")
	good_read.begin_move("right", "table:m6")
	var good_block := int(
		good_read._percent_core("right", good_read._action_info("right", "table:m6")).get(
			"block", 0
		)
	)
	if good_block <= base_block:
		_fail("a correct read did not raise block: " + str(good_block) + " vs " + str(base_block))
	var wrong_read := _table_fight(7)
	wrong_read.begin_move("left", "table:m1")
	wrong_read.begin_move("right", "table:m2")
	var wrong_block := int(
		wrong_read._percent_core("right", wrong_read._action_info("right", "table:m2")).get(
			"block", 0
		)
	)
	if wrong_block >= base_block:
		_fail("a wrong read did not lower block: " + str(wrong_block) + " vs " + str(base_block))


func _choice_outcome(
	seed_value: int, right_move: String, left_ring: String, right_ring: String
) -> int:
	var f := _table_fight(seed_value)
	f.begin_move("left", "table:m1")
	f.choose_ring("left", left_ring)
	f.choose_ring("right", right_ring)
	f.begin_move("right", "table:" + right_move)
	f.advance(4)
	f.advance(3)
	return int(f.fighters["right"]["health"])


func _test_table_choices_change_the_outcome() -> void:
	var changed := false
	for seed_value in range(1, 40):
		var wrong_health := _choice_outcome(seed_value, "m2", "press", "hold")
		var right_health := _choice_outcome(seed_value, "m6", "hold", "press")
		if wrong_health != right_health:
			changed = true
			break
	if not changed:
		_fail("the same pair of fighters never gave different outcomes from different choices")


func _test_table_client_and_server() -> void:
	# the tell is one body-part signal and lasts the same ticks for fast and slow moves.
	var signal_ticks := -1
	for move_id: String in ["m1", "m6"]:
		var f := _table_fight(7)
		f.begin_move("left", "table:" + move_id)
		var seen := 0
		var guard := 0
		while String(f.fighters["left"]["phase"]) == "windup" and guard < 30:
			var state: Dictionary = f.state_for("you")
			var tell := String(state.get("tells", {}).get("left", ""))
			if not tell.is_empty():
				seen += 1
				var expected := "HEAD" if move_id == "m1" else "LEGS"
				if tell != expected:
					_fail("the tell is not the body part signal: " + tell)
				if tell.length() != 4:
					_fail("the body-part signal is not one fixed length: " + tell)
				if tell.contains("Move") or tell.contains("m1") or tell.contains("m6"):
					_fail("the tell shows more than the body part: " + tell)
			f.advance(1)
			guard += 1
		if seen <= 0:
			_fail("no tell signal showed for " + move_id)
		if signal_ticks < 0:
			signal_ticks = seen
		elif seen != signal_ticks:
			_fail(
				(
					"the fast and slow moves showed the signal different lengths: "
					+ str(seen)
					+ " vs "
					+ str(signal_ticks)
				)
			)
	# an opponent cannot see the move behind the signal during the wind-up.
	var party_a := _party()
	var party_b := Rules.new_party(["weaver"], roles, {})
	var pvp := Fight.new()
	pvp.start_pvp(7, "A", "vanguard", party_a, "B", "weaver", party_b, roles, rpg_skills)
	pvp.auto_npc = false
	_reset(pvp, 0)
	_clean_env(pvp)
	pvp.begin_move("left", "table:m1")
	pvp.advance(1)
	var right_view: Dictionary = pvp.state_for("B")
	if not (right_view["fighters"]["left"].get("move", {}) as Dictionary).is_empty():
		_fail("the other side can see the move behind the tell")
	if String(right_view.get("tells", {}).get("left", "")) != "HEAD":
		_fail("the other side does not get the body-part signal")
	# the client draws the ring, the percents and the table moves.
	var f := _table_fight(7)
	f.begin_move("left", "table:m1")
	f.advance(4)
	var client = ClientScene.instantiate()
	client.address = ""
	root.add_child(client)
	var sent: Array = []
	client.link = func(message: Dictionary) -> void: sent.append(message)
	(
		client
		. receive_view(
			{
				"party": {"roles": [], "stats": {}, "health": {}, "items": [], "characters": {}},
				"journal": [],
				"buttons": [],
				"fight": f.state_for("you"),
			}
		)
	)
	var texts: Array = client._fight.button_texts()
	var has_ring := false
	for text: String in texts:
		if (
			text.begins_with("Ring: Press")
			or text.begins_with("Ring: Hold")
			or text.begins_with("Ring: Give ground")
		):
			has_ring = true
	if not has_ring:
		_fail("the client does not show the ring: " + str(texts))
	var move_texts: Array = client._fight.move_button_texts()
	if move_texts.size() != 10:
		_fail("the client move list does not show ten moves: " + str(move_texts))
	for raw_text: Variant in move_texts:
		var text := String(raw_text)
		if text.contains("\n"):
			_fail("a move row takes more than one line: " + text)
		if text.length() > 32:
			_fail("a move row is too wide for a phone: " + text)
	if client._fight._moves.columns != 2:
		_fail("the move list is not a compact two-column grid")
	if client._fight._moves.get_parent() is ScrollContainer:
		_fail("the move list is inside a scroll")
	sent.clear()
	client._fight.ring_chosen.emit("press")
	if sent.is_empty() or String(sent[0].get("action", "")) != "fight_ring":
		_fail("the client does not send fight_ring: " + str(sent))
	if String(sent[0].get("payload", {}).get("choice", "")) != "press":
		_fail("the client ring message has no choice: " + str(sent))
	client.link = Callable()
	client.queue_free()
	# the server owns the ring choice and refuses claimed numbers.
	var world = _world()
	var wclient = _client(world, "A")
	_to_mark(world, "A")
	world.links["A"].call(world.rules.view("A"))
	world.rules.fixed_fight_seed = 31415
	wclient.send("start_fight", {})
	wclient.send("fight_ring", {"choice": "hold"})
	var ring_view: Dictionary = wclient.view.get("fight", {})
	if String(ring_view.get("ring", {}).get("choice", "")) != "hold":
		_fail("the server did not keep the ring choice: " + str(ring_view.get("ring", {})))
	var seq := int(world.rules.players["A"].get("seq", 0)) + 1
	var claim: Dictionary = world.receive(
		"A", {"action": "fight_ring", "payload": {"choice": "press", "percent": 99}, "seq": seq}
	)
	if String(claim.get("ignored", "")) != Fight.SERVER_OWNS:
		_fail("a ring message with a claimed number was accepted: " + str(claim))
	wclient.link = Callable()
	wclient.queue_free()
	world.queue_free()


func _odds_attacker() -> Dictionary:
	return {
		"id": "you",
		"stamina": 5,
		"items": [],
		"used_items": [],
		"stance": "normal",
		"guard_defence": 0,
		"read_edge": 0,
		"read_against": "",
		"last_move": {},
		"phase": "idle",
		"phase_start": 0,
		"phase_end": 0,
		"move": {},
		"ring_choice": "",
		"ring_late": false,
		"ring_chosen_clock": -1,
		"move_started": -1,
	}


func _odds_opponent() -> Dictionary:
	return {
		"id": "opponent",
		"stamina": 5,
		"items": [],
		"used_items": [],
		"stance": "normal",
		"guard_defence": 0,
		"read_edge": 0,
		"read_against": "",
		"last_move": {},
		"phase": "idle",
		"phase_start": 0,
		"phase_end": 0,
		"move": {},
		"ring_choice": "",
		"ring_late": false,
		"ring_chosen_clock": -1,
		"move_started": -1,
	}


func _odds_state(extra := {}) -> Dictionary:
	var doc: Dictionary = {}
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://fight/moves.json"))
	if typeof(raw) == TYPE_DICTIONARY:
		doc = raw
	var defs := {}
	for raw_move: Variant in doc.get("moves", []):
		if typeof(raw_move) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = raw_move
		defs[String(entry.get("id", ""))] = entry
	var state := {
		"band": "close",
		"distance": 0,
		"env": {"hit": 0, "block": 0, "parry": 0},
		"env_tags": [],
		"progress_striking": 0,
		"progress_guarding": 0,
		"reading_bonus": 0,
		"creature_mode": false,
		"clock": 0,
		"rules": doc.get("rules", {}),
		"table_defs": defs,
		"own_ring": "press",
		"posture": "press",
	}
	for key: Variant in extra:
		state[key] = extra[key]
	return state


func _test_odds_pure_function_extremes() -> void:
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://fight/moves.json"))
	if typeof(raw) != TYPE_DICTIONARY:
		_fail("moves.json did not parse for the pure odds test")
		return
	var moves: Array = (raw as Dictionary).get("moves", [])
	if moves.is_empty() or typeof(moves[0]) != TYPE_DICTIONARY:
		_fail("moves.json has no first move for the pure odds test")
		return
	var base_info: Dictionary = OddsReader.table_move_info(moves[0])
	var low_info: Dictionary = base_info.duplicate(true)
	low_info["mods"] = {"hit": -1000, "block": -1000, "parry": -1000}
	low_info["skill_level"] = 0
	var low_state: Dictionary = _odds_state({"env": {"hit": -1000, "block": -1000, "parry": -1000}})
	var low: Dictionary = Odds.preview(low_info, _odds_attacker(), _odds_opponent(), low_state)
	if int(low.get("land", -1)) != 0 or int(low.get("block", -1)) != 0:
		_fail("the pure odds function did not return 0 at the low extreme: " + str(low))
	var high_info: Dictionary = base_info.duplicate(true)
	high_info["mods"] = {"hit": 1000, "block": 1000, "parry": 1000}
	high_info["skill_level"] = 100
	var high_state: Dictionary = _odds_state({"env": {"hit": 1000, "block": 1000, "parry": 1000}})
	var high: Dictionary = Odds.preview(high_info, _odds_attacker(), _odds_opponent(), high_state)
	if int(high.get("land", -1)) != 100 or int(high.get("block", -1)) != 100:
		_fail("the pure odds function did not return 100 at the high extreme: " + str(high))
	for band_name: String in ["close", "near", "mid", "far"]:
		for env_value: int in [-1000, 0, 1000]:
			var state: Dictionary = _odds_state(
				{
					"band": band_name,
					"env": {"hit": env_value, "block": env_value, "parry": env_value},
				}
			)
			var pct: Dictionary = Odds.preview(base_info, _odds_attacker(), _odds_opponent(), state)
			for key: String in ["land", "block"]:
				if not pct.has(key):
					_fail("the pure odds result has no " + key + ": " + str(pct))
					continue
				var value := int(pct[key])
				if value < 0 or value > 100:
					_fail("the pure odds " + key + " left 0..100: " + str(pct))
	var first: Dictionary = Odds.preview(base_info, _odds_attacker(), _odds_opponent(), _odds_state())
	var second: Dictionary = Odds.preview(base_info, _odds_attacker(), _odds_opponent(), _odds_state())
	if (
		int(first.get("land", -1)) != int(second.get("land", -2))
		or int(first.get("block", -1)) != int(second.get("block", -2))
	):
		_fail("the pure odds function changed between two calls with the same state")


func _test_odds_25_percent_rolls() -> void:
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://fight/moves.json"))
	if typeof(raw) != TYPE_DICTIONARY:
		_fail("moves.json did not parse for the 25 percent odds test")
		return
	var moves: Array = (raw as Dictionary).get("moves", [])
	if moves.is_empty() or typeof(moves[0]) != TYPE_DICTIONARY:
		_fail("moves.json has no first move for the 25 percent odds test")
		return
	var info: Dictionary = OddsReader.table_move_info(moves[0])
	info["mods"] = {"hit": -50, "block": 0, "parry": 0}
	var pct: Dictionary = Odds.preview(info, _odds_attacker(), _odds_opponent(), _odds_state())
	if int(pct.get("land", -1)) != 25:
		_fail("the 25 percent test move did not show 25: " + str(pct))
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261021
	var hits := 0
	var rolls := 20000
	for i in rolls:
		var roll := rng.randi_range(1, 100)
		if roll <= int(pct["land"]):
			hits += 1
	var ratio := float(hits) / float(rolls)
	print("ODDS 25 PERCENT: %d of %d rolls (%.4f)" % [hits, rolls, ratio])
	if ratio < 0.23 or ratio > 0.27:
		_fail(
			(
				"the 25 percent move landed "
				+ str(ratio)
				+ " over "
				+ str(rolls)
				+ " fixed-seed rolls, outside 0.23 to 0.27"
			)
		)


func _test_odds_shown_equals_rolled_every_kind_and_posture() -> void:
	var move_for_kind := {"press": "m1", "hold": "m2", "give_ground": "m3"}
	for kind: String in ["press", "hold", "give_ground"]:
		for posture: String in ["press", "hold", "give_ground"]:
			var f := _table_fight(7)
			f.choose_ring("left", kind)
			f.choose_ring("right", posture)
			var action_id := "table:" + String(move_for_kind[kind])
			var started: Dictionary = f.begin_move("left", action_id)
			if not bool(started.get("ok", false)):
				_fail("an odds test move did not start for " + kind + " vs " + posture + ": " + str(started))
				continue
			var core: Dictionary = f._percent_core("left", f._action_info("left", action_id))
			if int(core.get("land", -1)) != int(core.get("hit", -2)):
				_fail("the pure odds land number differs from the fight hit number: " + str(core))
			var shown := {}
			var guard := 0
			while not f.finished and guard < 20:
				guard += 1
				f.advance(1)
				var moment: Dictionary = f.state_for("you").get("moment", {})
				if String(moment.get("attacker", "")) == "left" and bool(moment.get("locked", false)):
					shown = moment.duplicate(true)
					break
			if shown.is_empty():
				_fail("no locked moment for " + kind + " vs " + posture)
				continue
			var before_log := f.log.size()
			var used := {}
			guard = 0
			while guard < 20 and used.is_empty() and not f.finished:
				guard += 1
				f.advance(1)
				for i in range(before_log, f.log.size()):
					var line := String(f.log[i])
					if line.contains(": vanguard: ") and line.contains("Chance: hit "):
						used = _chance_from_line(line)
			if used.is_empty():
				_fail("no rolled percent line for " + kind + " vs " + posture)
				continue
			if (
				int(shown.get("hit", -1)) != int(used.get("hit", -2))
				or int(shown.get("block", -1)) != int(used.get("block", -2))
			):
				_fail(
					(
						"the shown percent differs from the rolled percent for "
						+ kind
						+ " vs "
						+ posture
						+ ": "
						+ str(shown)
						+ " vs "
						+ str(used)
					)
				)


func _test_odds_table_matches_function() -> void:
	var table: Dictionary = OddsReader.load_table()
	if table.is_empty():
		_fail("game/tables/odds.json is missing, invalid or empty")
		return
	if String(table.get("source", "")) != "game/fight/odds.gd":
		_fail("odds.json does not name game/fight/odds.gd as its source: " + str(table.get("source", "")))
	if not String(table.get("generator", "")).contains("tools/make_odds_table.py"):
		_fail("odds.json does not name tools/make_odds_table.py as its generator")
	var cells: Variant = table.get("cells", null)
	if typeof(cells) != TYPE_DICTIONARY or (cells as Dictionary).size() != OddsReader.MOVE_KINDS.size():
		_fail("odds.json does not have one row per move kind: " + str(cells))
	var expected: Dictionary = OddsReader.build_cells()
	for kind: String in OddsReader.MOVE_KINDS:
		for posture: String in OddsReader.POSTURES:
			var got: Dictionary = OddsReader.read_cell(table, kind, posture)
			var raw_want: Variant = expected.get(kind, {}).get(posture, {})
			if got.is_empty() or typeof(raw_want) != TYPE_DICTIONARY:
				_fail("odds table cell missing for " + kind + " vs " + posture)
				continue
			var want: Dictionary = raw_want
			if (
				int(got.get("land", -1)) != int(want.get("land", -2))
				or int(got.get("block", -1)) != int(want.get("block", -2))
			):
				_fail(
					(
						"odds table cell drifted from the function for "
						+ kind
						+ " vs "
						+ posture
						+ ": "
						+ str(got)
						+ " vs "
						+ str(want)
					)
				)
			for key: String in ["land", "block"]:
				var value := int(got.get(key, -1))
				if value < 0 or value > 100:
					_fail("odds table " + key + " left 0..100 for " + kind + " vs " + posture + ": " + str(got))


func _test_training_partner_config() -> void:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://fight/trainer.json"))
	if typeof(data) != TYPE_DICTIONARY:
		_fail("trainer.json did not parse")
		return
	var doc: Dictionary = data
	if String(doc.get("id", "")) != "training partner":
		_fail("trainer.json does not name the training partner")
	if not String(doc.get("name", "")).begins_with("PLACEHOLDER:"):
		_fail("the training partner name is not a placeholder")
	if not String(doc.get("note", "")).contains("Jermont"):
		_fail("trainer.json does not mark the figure for Jermont")
	if int(doc.get("poise", 0)) != 6:
		_fail("the training partner poise is not fixed at 6")
	var diff: Dictionary = doc.get("difficulty", {})
	var steps: Array = diff.get("steps", [])
	if int(diff.get("default", 0)) != 2 or steps.size() != 3:
		_fail("the difficulty is not one setting with three steps: " + str(diff))
	var last_reaction := 99
	var last_read := 0
	for raw: Variant in steps:
		if typeof(raw) != TYPE_DICTIONARY:
			_fail("a training difficulty step is not an object")
			continue
		var step: Dictionary = raw
		var reaction := int(step.get("reaction_ticks", 0))
		var read_limit := int(step.get("read_limit", 0))
		if reaction < 1 or reaction >= last_reaction:
			_fail("training reaction steps are not bounded: " + str(step))
		if read_limit > 90 or read_limit <= last_read:
			_fail("training read steps are not capped at 90: " + str(step))
		last_reaction = reaction
		last_read = read_limit
	var rule: Dictionary = doc.get("read_rule", {})
	if int(rule.get("exchange_window", 0)) != 3:
		_fail("the training partner exchange window is not 3")
	if int(rule.get("ring_losses_in_a_row", 0)) != 2:
		_fail("the training partner ring change is not after 2 losses")
	for path: String in ["res://README.md", "res://server/README.md"]:
		var text := FileAccess.get_file_as_string(path)
		if not text.contains("PLACEHOLDER: Training Partner") or not text.contains("Jermont"):
			_fail("a README does not mark the placeholder for Jermont: " + path)
	var limits := {1: 60, 2: 75, 3: 90}
	for step: int in [1, 2, 3]:
		var f := _training_fight(7, step)
		if int(f.fighters["right"]["poise"]) != 6 or int(f.fighters["right"]["poise_max"]) != 6:
			_fail("training partner poise changed with step " + str(step))
		if f.read_percent("right") > int(limits[step]) or f.read_percent("right") > 90:
			_fail("training partner read is better than its cap or a player's best: " + str(step))
		var state: Dictionary = f.state_for("you")
		if String(state.get("trainer", {}).get("id", "")) != "training partner":
			_fail("the fight state has no training partner rule state")
		if int(state.get("trainer", {}).get("difficulty", 0)) != step:
			_fail("the training state does not show the selected step: " + str(step))


func _test_training_partner_only_table_moves_and_timing() -> void:
	var f := _training_fight(7)
	_clean_env(f)
	f.set_distance(0)
	f.advance(55)
	var names := {}
	for raw: Variant in f.table_moves():
		if typeof(raw) == TYPE_DICTIONARY:
			names[String((raw as Dictionary).get("name", ""))] = raw
	var begins: Array = []
	for line: String in _trainer_lines(f):
		if line.contains(": begins "):
			begins.append(line)
	if begins.is_empty():
		_fail("the training partner did not begin a move")
		return
	for line: String in begins:
		var start_at := line.find(": begins ") + 9
		var end_at := line.find(". No roll.", start_at)
		if end_at < 0:
			_fail("a training partner line has no move name: " + line)
			continue
		var label := line.substr(start_at, end_at - start_at)
		if not names.has(label):
			_fail("the training partner used a move outside the ten: " + label)
			continue
		var def: Dictionary = names[label]
		var at := line.find("Wind-up ")
		if at < 0:
			_fail("a training partner move has no stated timing: " + line)
			continue
		var parts := line.substr(at).split(",")
		if parts.size() < 3:
			_fail("a training partner move has no full timing: " + line)
			continue
		var wind := int(String(parts[0]).trim_prefix("Wind-up ").strip_edges())
		var active := int(String(parts[1]).trim_prefix("active ").strip_edges())
		var rec := int(String(parts[2]).split(".")[0].trim_prefix("recovery ").strip_edges())
		if (
			wind != int(def.get("windup", -1))
			or active != int(def.get("active", -1))
			or rec != int(def.get("recovery", -1))
		):
			_fail("the training partner beat the timing table: " + line)
	var first_clock := -1
	for raw: Variant in f.log:
		var line := String(raw)
		if line.contains(": PLACEHOLDER: Training Partner: begins "):
			var colon := line.find(":")
			first_clock = int(round(float(line.substr(2, colon - 2)) * 10.0))
			break
	if first_clock < 2:
		_fail("the training partner chose before its reaction delay: " + str(first_clock))


func _test_training_partner_reading_rule() -> void:
	var f := _training_fight(7)
	if f._trainer_desired_move_id() != "m1" or f.trainer_desired_ring != "press":
		_fail("the training partner did not start with the stated move and ring")
	f._trainer_record_exchange("m1", "give_ground", "press")
	f._trainer_record_exchange("m1", "give_ground", "press")
	if f.trainer_desired_ring != "hold":
		_fail(
			"the training partner did not change ring after two losses: " + f.trainer_desired_ring
		)
	if f._trainer_desired_move_id() != "m1":
		_fail("the training partner changed move before three exchanges")
	f._trainer_record_exchange("m1", "give_ground", "hold")
	if f.trainer_ring_losses != 0:
		_fail("a ring win did not reset the loss count")
	if f._trainer_desired_move_id() != "m6":
		_fail(
			(
				"the partner did not answer the most used move after three: "
				+ f._trainer_desired_move_id()
			)
		)
	f.trainer_history = ["m1", "m2", "m3"]
	if f._trainer_desired_move_id() != "m2":
		_fail("a tie did not pick the most recent move in the window")
	# In a live fight the partner switches ring after two losses and move after three.
	var g := _training_fight(7)
	_clean_env(g)
	g.set_distance(0)
	g.choose_ring("left", "give_ground")
	for i in 2:
		var started: Dictionary = g.begin_move("left", "table:m1")
		if not bool(started.get("ok", false)):
			_fail("a player training move did not start: " + str(started))
			return
		var guard := 0
		while guard < 80 and not g.finished and String(g.fighters["left"]["phase"]) != "idle":
			g.advance(1)
			guard += 1
		if guard >= 80:
			_fail("a player training move did not settle")
			return
	if String(g.fighters["right"]["ring_choice"]) != "hold":
		_fail(
			(
				"the partner did not switch ring after two losses in a fight: "
				+ String(g.fighters["right"]["ring_choice"])
			)
		)
	var started3: Dictionary = g.begin_move("left", "table:m1")
	if not bool(started3.get("ok", false)):
		_fail("the third player training move did not start: " + str(started3))
		return
	var guard3 := 0
	while guard3 < 80 and not g.finished and String(g.fighters["left"]["phase"]) != "idle":
		g.advance(1)
		guard3 += 1
	if g.trainer_history.size() != 3:
		_fail("the partner did not keep three completed moves: " + str(g.trainer_history))
	if g._trainer_desired_move_id() != "m6":
		_fail("the partner did not plan the answer move after three")
	if String(g.state_for("you").get("trainer", {}).get("next_move", "")) != "m6":
		_fail("the training state did not show the answer move after three")
	# With enough poise left, the next move is the answer itself.
	g.fighters["right"]["poise"] = 6
	guard3 = 0
	var saw_m6 := false
	while guard3 < 160 and not g.finished:
		g.advance(1)
		guard3 += 1
		if _lines_have(g.log, "begins PLACEHOLDER: Move Six"):
			saw_m6 = true
			break
	if not saw_m6:
		_fail("the partner did not switch to the answer move after three: " + str(g.log))


func _test_training_partner_percent_shown_equals_used() -> void:
	var f := _training_fight(7)
	_clean_env(f)
	f.set_distance(0)
	var shown := {}
	var guard := 0
	while guard < 80 and not f.finished:
		f.advance(1)
		guard += 1
		var moment: Dictionary = f.state_for("you").get("moment", {})
		if String(moment.get("attacker", "")) == "right" and bool(moment.get("locked", false)):
			shown = moment.duplicate(true)
			break
	if shown.is_empty():
		_fail("no locked training moment was shown")
		return
	var before_log := f.log.size()
	var used := {}
	guard = 0
	while guard < 20 and used.is_empty() and not f.finished:
		f.advance(1)
		guard += 1
		for i in range(before_log, f.log.size()):
			var line := String(f.log[i])
			if line.contains(": PLACEHOLDER: Training Partner: ") and line.contains("Chance: hit "):
				used = _chance_from_line(line)
	if used.is_empty():
		_fail("the training partner move did not log its used percent: " + str(f.log))
	elif (
		int(shown.get("hit", -1)) != int(used.get("hit", -2))
		or int(shown.get("block", -1)) != int(used.get("block", -2))
	):
		_fail(
			(
				"the training shown percent differs from the used percent: "
				+ str(shown)
				+ " vs "
				+ str(used)
			)
		)


func _test_training_fight_ends_cleanly() -> void:
	var party := _party(["item-might"])
	var win := Fight.new()
	win.start_training(7, "you", "vanguard", party, roles, rpg_skills)
	win.auto_npc = false
	var items_before := (win.fighters["left"]["items"] as Array).duplicate()
	win.fighters["right"]["health"] = 0
	win._check_health_end()
	if not win.finished or String(win.result.get("winner", "")) != "left":
		_fail("a won training fight did not end cleanly: " + str(win.result))
	if win.fighters["left"]["items"] != items_before:
		_fail("a won training fight changed items")
	var lose := _training_fight(7)
	lose.auto_npc = false
	lose.fighters["left"]["health"] = 0
	lose._check_health_end()
	if not lose.finished or String(lose.result.get("winner", "")) != "right":
		_fail("a lost training fight did not end cleanly: " + str(lose.result))
	if String(lose.result.get("reason", "")) != "health":
		_fail("a lost training fight has no health end reason: " + str(lose.result))


func _test_training_server_leave_win_lose_and_refusals() -> void:
	var world = _world()
	var client = _client(world, "A")
	var found_trainer := false
	for entry: Dictionary in world.rules.view("A").get("townspeople", []):
		if String(entry.get("id", "")) == "training partner":
			found_trainer = int(entry.get("x", -1)) == 17 and int(entry.get("y", -1)) == 13
	if not found_trainer:
		_fail("the town view has no training partner at 17, 13")
	_to_mark(world, "A")
	world.rules.fixed_fight_seed = 31415
	var started: Dictionary = _ask(world, "A", "start_fight", {})
	if String(started.get("ignored", "")) != "":
		_fail("starting a training fight was refused: " + str(started.get("ignored", "")))
	var fv: Dictionary = world.rules.view("A").get("fight", {})
	if fv.is_empty():
		_fail("the training fight did not start")
		client.link = Callable()
		client.queue_free()
		world.queue_free()
		return
	if String(fv.get("mode", "")) != "npc":
		_fail("the training fight is not in npc mode")
	if String(fv.get("trainer", {}).get("id", "")) != "training partner":
		_fail("the training fight has no training partner state")
	var right_name := String(fv.get("fighters", {}).get("right", {}).get("name", ""))
	if right_name != "PLACEHOLDER: Training Partner":
		_fail("the training fight does not use the training partner figure")
	if int(fv.get("fighters", {}).get("right", {}).get("poise", 0)) != 6:
		_fail("the training fight does not use fixed poise 6")
	var before_you := JSON.stringify(world.rules.view("A").get("you", {}))
	var before_party := JSON.stringify(world.rules.view("A").get("party", {}))
	var before_inv := JSON.stringify(world.rules.view("A").get("inventory", []))
	var again: Dictionary = _ask(world, "A", "start_fight", {})
	if String(again.get("ignored", "")) != "you are already in a fight":
		_fail("a start while in a fight gave the wrong line: " + str(again.get("ignored", "")))
	var left: Dictionary = _ask(world, "A", "fight_leave", {})
	if not bool(left.get("changed", false)):
		_fail("leaving a training fight did not make a change")
	if not (world.rules.view("A").get("fight", {}) as Dictionary).is_empty():
		_fail("leaving a training fight did not close it")
	if JSON.stringify(world.rules.view("A").get("you", {})) != before_you:
		_fail("leaving a training fight moved the player")
	if JSON.stringify(world.rules.view("A").get("party", {})) != before_party:
		_fail("leaving a training fight changed the character party")
	if JSON.stringify(world.rules.view("A").get("inventory", [])) != before_inv:
		_fail("leaving a training fight changed items")
	# A won training fight ends, records once, refuses later actions and closes cleanly.
	world.rules.fixed_fight_seed = 31415
	_ask(world, "A", "start_fight", {})
	var fid := String(world.rules.players["A"].get("fight_id", ""))
	var fight = world.rules.fights.get(fid, null)
	if fight == null:
		_fail("the won training fight did not start")
	else:
		fight.fighters["right"]["health"] = 0
		fight._check_health_end()
		_ask(world, "A", "fight_tick", {})
		var won: Dictionary = world.rules.view("A").get("fight", {})
		if (
			not bool(won.get("finished", false))
			or String(won.get("result", {}).get("winner", "")) != "left"
		):
			_fail("a won training fight did not finish cleanly: " + str(won.get("result", {})))
		var over: Dictionary = _ask(world, "A", "fight_move", {"id": "table:m1"})
		if String(over.get("ignored", "")) != "that fight is over":
			_fail(
				"an action after a won fight gave the wrong line: " + str(over.get("ignored", ""))
			)
		var over_start: Dictionary = _ask(world, "A", "start_fight", {})
		if String(over_start.get("ignored", "")) != "that fight is over":
			_fail(
				(
					"a start after a won fight gave the wrong line: "
					+ str(over_start.get("ignored", ""))
				)
			)
		var closed: Dictionary = _ask(world, "A", "fight_close", {})
		if not bool(closed.get("changed", false)):
			_fail("closing a won training fight did not make a change")
		if not (world.rules.view("A").get("fight", {}) as Dictionary).is_empty():
			_fail("closing a won training fight did not return to town")
	if JSON.stringify(world.rules.view("A").get("party", {})) != before_party:
		_fail("a won training fight changed the character party")
	if JSON.stringify(world.rules.view("A").get("inventory", [])) != before_inv:
		_fail("a won training fight changed items")
	# A lost training fight also ends and closes cleanly.
	world.rules.fixed_fight_seed = 31415
	_ask(world, "A", "start_fight", {})
	fid = String(world.rules.players["A"].get("fight_id", ""))
	fight = world.rules.fights.get(fid, null)
	if fight == null:
		_fail("the lost training fight did not start")
	else:
		fight.fighters["left"]["health"] = 0
		fight._check_health_end()
		_ask(world, "A", "fight_tick", {})
		var lost: Dictionary = world.rules.view("A").get("fight", {})
		if (
			not bool(lost.get("finished", false))
			or String(lost.get("result", {}).get("winner", "")) != "right"
		):
			_fail("a lost training fight did not finish cleanly: " + str(lost.get("result", {})))
		_ask(world, "A", "fight_close", {})
		if not (world.rules.view("A").get("fight", {}) as Dictionary).is_empty():
			_fail("closing a lost training fight did not return to town")
		if JSON.stringify(world.rules.view("A").get("party", {})) != before_party:
			_fail("a lost training fight changed the character party")
		if JSON.stringify(world.rules.view("A").get("inventory", [])) != before_inv:
			_fail("a lost training fight changed items")
	# Walking away ends the fight and starts the walk.
	world.rules.fixed_fight_seed = 31415
	_ask(world, "A", "start_fight", {})
	var walked: Dictionary = _ask(world, "A", "walk", {"to": {"x": 16, "y": 14}})
	if not bool(walked.get("changed", false)):
		_fail("walking away from the training partner did not make a change")
	if not (world.rules.view("A").get("fight", {}) as Dictionary).is_empty():
		_fail("walking away did not end the training fight")
	if JSON.stringify(world.rules.view("A").get("party", {})) != before_party:
		_fail("walking away changed the character party")
	client.link = Callable()
	client.queue_free()
	world.queue_free()


func _test_training_fight_crash_keeps_character() -> void:
	var path := base + "/trainer_crash"
	var world = _world(path)
	var client = _sign_in(world, 1, "train@example.com", "correct horse", "Train")
	var id := String(world.rules.players.get("Train", {}).get("character", ""))
	if id.is_empty():
		_fail("the crash test character did not enter")
		world.queue_free()
		return
	world.links["Train"] = client.receive_view
	var doc_before: Dictionary = world.store.read_json(world.store.character_path(id))
	var doc_party_before := JSON.stringify(doc_before.get("party", {}))
	var doc_inv_before := JSON.stringify(doc_before.get("inventory", []))
	var view_before: Dictionary = world.rules.view("Train")
	var party_before: Dictionary = (view_before.get("party", {}) as Dictionary).duplicate(true)
	var inv_before: Array = (view_before.get("inventory", []) as Array).duplicate(true)
	var role_before := String(doc_before.get("role", ""))
	var beat_before := String(doc_before.get("beat", ""))
	client.send("walk", {"to": {"x": 16, "y": 13}})
	var guard := 0
	while not (world.rules.players["Train"]["path"] as Array).is_empty() and guard < 50:
		world.rules.step()
		guard += 1
	world.rules.fixed_fight_seed = 31415
	var started: Dictionary = _ask(world, "Train", "start_fight", {})
	if (
		String(started.get("ignored", "")) != ""
		or (world.rules.view("Train").get("fight", {}) as Dictionary).is_empty()
	):
		_fail("the crash test training fight did not start")
	else:
		_ask(world, "Train", "fight_ring", {"choice": "give_ground"})
		_ask(world, "Train", "fight_move", {"id": "table:m1"})
		for i in 6:
			_ask(world, "Train", "fight_tick", {})
		var doc_mid: Dictionary = world.store.read_json(world.store.character_path(id))
		if JSON.stringify(doc_mid.get("party", {})) != doc_party_before:
			_fail("a mid-fight save changed the character party")
		if JSON.stringify(doc_mid.get("inventory", [])) != doc_inv_before:
			_fail("a mid-fight save changed the character items")
		if doc_mid.has("fight") or doc_mid.has("fight_id"):
			_fail("the fight state was saved with the character")
	client.link = Callable()
	client.queue_free()
	world.queue_free()
	await process_frame
	var again = _world(path)
	var back = _account_client(again, 2)
	back.send("login", {"email": "train@example.com", "password": "correct horse"})
	back.send("enter", {"character": id})
	again.links["Train"] = back.receive_view
	if not bool(back.login_result.get("ok", false)):
		_fail(
			"the crash test character did not load again: " + str(back.login_result.get("line", ""))
		)
	else:
		var view: Dictionary = again.rules.view("Train")
		if (view.get("fight", {}) as Dictionary).size() != 0:
			_fail("a crash mid-fight left a saved fight")
		if not _same_state(view.get("party", {}), party_before):
			_fail("a crash mid-fight changed the character party")
		if not _same_state(view.get("inventory", []), inv_before):
			_fail("a crash mid-fight changed the character items")
		if (
			String(view.get("role", "")) != role_before
			or String(view.get("beat", "")) != beat_before
		):
			_fail("a crash mid-fight changed the character progress")
	again.queue_free()


func _skill_fight(seed_in := 7) -> Fight:
	var f := _fight(seed_in, [], "vanguard", false)
	_reset(f, 0)
	_clean_env(f)
	f.setup["props"] = []
	f.prop_states = {}
	f.auto_npc = false
	return f


func _progress_state(f: Fight, fid := "left") -> Dictionary:
	var table: Variant = f.fighters.get(fid, {}).get("progress_skills", {})
	if typeof(table) != TYPE_DICTIONARY:
		return {}
	return (table as Dictionary).duplicate(true)


func _test_fight_skill_config_and_curve() -> void:
	var data: Variant = JSON.parse_string(
		FileAccess.get_file_as_string("res://progress/skills.json")
	)
	if typeof(data) != TYPE_DICTIONARY:
		_fail("progress/skills.json did not parse")
		return
	var cfg: Dictionary = data
	if not String(cfg.get("note", "")).contains("Jermont"):
		_fail("progress/skills.json does not mark the names and curve for Jermont")
	if int(cfg.get("level_min", 0)) != 1 or int(cfg.get("level_max", 0)) != 60:
		_fail("the fight skill level range is not 1 to 60")
	var curve: Array = cfg.get("experience_to_next", [])
	if curve.size() != 59:
		_fail("experience_to_next holds " + str(curve.size()) + " numbers, not 59")
	var previous := 0
	for raw_value: Variant in curve:
		var need := int(raw_value)
		if need <= previous:
			_fail("the fight skill curve does not slow at every higher level: " + str(curve))
			break
		previous = need
	var entries: Array = cfg.get("skills", [])
	var want_ids := ["striking", "guarding", "enduring"]
	var want_names := ["PLACEHOLDER: Striking", "PLACEHOLDER: Guarding", "PLACEHOLDER: Enduring"]
	if entries.size() != 3:
		_fail("progress/skills.json holds " + str(entries.size()) + " skills, not 3")
	for i in 3:
		if i >= entries.size():
			break
		var entry: Dictionary = entries[i]
		if String(entry.get("id", "")) != String(want_ids[i]):
			_fail("fight skill " + str(i + 1) + " has the wrong id: " + str(entry))
		if String(entry.get("name", "")) != String(want_names[i]):
			_fail("fight skill " + str(i + 1) + " has the wrong placeholder name: " + str(entry))
		if int(entry.get("level_min", 0)) != 1 or int(entry.get("level_max", 0)) != 60:
			_fail("a fight skill does not run from level 1 to 60: " + str(entry))
		var raises := String(entry.get("raises", ""))
		if raises.is_empty() or not raises.contains("raises"):
			_fail("a fight skill has no plain line saying what raises it: " + str(entry))
	var config := Progress.load_config()
	var low_need := Progress.need_for(1, config)
	var high_need := Progress.need_for(40, config)
	if low_need <= 0 or high_need <= low_need:
		_fail("the fight skill curve is not slower at level 40 than level 1")
	var low := {"progress_skills": Progress.new_state(config)}
	Progress.award(low, "striking", low_need - 1, config)
	if Progress.level_of(low, "striking", config) != 1:
		_fail("one point before the curve opened a level")
	Progress.award(low, "striking", 1, config)
	if Progress.level_of(low, "striking", config) != 2:
		_fail("reaching the curve number did not open level 2")
	var high := {"progress_skills": {"striking": {"level": 40, "experience": 0}}}
	Progress.award(high, "striking", high_need - 1, config)
	if Progress.level_of(high, "striking", config) != 40:
		_fail("one point before the high-level curve opened a level")
	Progress.award(high, "striking", 1, config)
	if Progress.level_of(high, "striking", config) != 41:
		_fail("reaching the high-level curve did not open level 41")
	var pub := Progress.public_state(low, config)
	if (
		pub.size() != 3
		or not pub.has("striking")
		or not pub.has("guarding")
		or not pub.has("enduring")
	):
		_fail("the public fight skill state does not hold all three skills: " + str(pub))
	if int(pub.get("striking", {}).get("to_next", -1)) != Progress.to_next(low, "striking", config):
		_fail("the public experience to next does not match the curve")


func _test_fight_skill_actions() -> void:
	# a successful guard raises Guarding only
	var guard_f := _skill_fight(7)
	var braced: Dictionary = guard_f.act("left", "brace")
	if not bool(braced.get("ok", false)):
		_fail("the guard test brace did not work: " + str(braced))
	var guarded := _progress_state(guard_f)
	if int(guarded.get("guarding", {}).get("experience", -1)) != 1:
		_fail("a successful guard did not raise Guarding: " + str(guarded))
	if (
		int(guarded.get("striking", {}).get("experience", -1)) != 0
		or int(guarded.get("enduring", {}).get("experience", -1)) != 0
	):
		_fail("a successful guard raised another fight skill: " + str(guarded))
	# a blocked hit raises Guarding only
	var block_f := _skill_fight(7)
	block_f.act("left", "brace")
	var config := Progress.load_config()
	var blocked := false
	var tries := 0
	while tries < 80 and not blocked and not block_f.finished:
		tries += 1
		block_f.fighters["left"]["progress_skills"] = Progress.new_state(config)
		block_f.fighters["left"]["progress_earned"] = 0
		block_f.fighters["left"]["health"] = 8
		var before_log := block_f.log.size()
		var attack: Dictionary = block_f.act("right", "strike")
		if not bool(attack.get("ok", false)):
			_fail("the right strike did not work for the block test: " + str(attack))
			break
		for i in range(before_log, block_f.log.size()):
			if String(block_f.log[i]).contains("Blocked by "):
				blocked = true
		if blocked and int(block_f.fighters["left"]["health"]) != 8:
			_fail("a blocked hit still changed health")
	if not blocked:
		_fail("no guarded attack was blocked in 80 tries")
	else:
		var blocked_state := _progress_state(block_f)
		if int(blocked_state.get("guarding", {}).get("experience", -1)) != 1:
			_fail("a blocked hit did not raise Guarding: " + str(blocked_state))
		if (
			int(blocked_state.get("striking", {}).get("experience", -1)) != 0
			or int(blocked_state.get("enduring", {}).get("experience", -1)) != 0
		):
			_fail("a blocked hit raised another fight skill: " + str(blocked_state))
	# a landed strike raises Striking only
	var strike_f := _skill_fight(7)
	var landed := false
	tries = 0
	while tries < 80 and not landed and not strike_f.finished:
		tries += 1
		var right_health := int(strike_f.fighters["right"]["health"])
		var acted: Dictionary = strike_f.act("left", "strike")
		if not bool(acted.get("ok", false)):
			_fail("the left strike did not work for the strike test: " + str(acted))
			break
		if int(strike_f.fighters["right"]["health"]) < right_health:
			landed = true
	if not landed:
		_fail("no left strike landed in 80 tries")
	else:
		var struck := _progress_state(strike_f)
		if int(struck.get("striking", {}).get("experience", -1)) != 1:
			_fail("a landed strike did not raise Striking: " + str(struck))
		if (
			int(struck.get("guarding", {}).get("experience", -1)) != 0
			or int(struck.get("enduring", {}).get("experience", -1)) != 0
		):
			_fail("a landed strike raised another fight skill: " + str(struck))
	# a hit taken that leaves the player standing raises Enduring only
	var endure_f := _skill_fight(7)
	var took := false
	tries = 0
	while tries < 80 and not took and not endure_f.finished:
		tries += 1
		var left_health := int(endure_f.fighters["left"]["health"])
		var attack: Dictionary = endure_f.act("right", "strike")
		if not bool(attack.get("ok", false)):
			_fail("the right strike did not work for the endure test: " + str(attack))
			break
		if int(endure_f.fighters["left"]["health"]) < left_health:
			took = true
	if not took:
		_fail("no right strike landed on the player in 80 tries")
	else:
		if int(endure_f.fighters["left"]["health"]) <= 0:
			_fail("the endure test hit broke the player")
		var endured := _progress_state(endure_f)
		if int(endured.get("enduring", {}).get("experience", -1)) != 1:
			_fail("a hit taken did not raise Enduring: " + str(endured))
		if (
			int(endured.get("striking", {}).get("experience", -1)) != 0
			or int(endured.get("guarding", {}).get("experience", -1)) != 0
		):
			_fail("a hit taken raised another fight skill: " + str(endured))
	# a lethal hit does not raise Enduring
	var lethal_f := _skill_fight(7)
	lethal_f.fighters["left"]["health"] = 1
	tries = 0
	while tries < 80 and not lethal_f.finished:
		tries += 1
		var hit: Dictionary = lethal_f.act("right", "strike")
		if not bool(hit.get("ok", false)):
			_fail("the right strike did not work for the lethal test: " + str(hit))
			break
	if not lethal_f.finished:
		_fail("the lethal hit did not break the player")
	else:
		var broken := _progress_state(lethal_f)
		if int(broken.get("enduring", {}).get("experience", -1)) != 0:
			_fail("a lethal hit raised Enduring: " + str(broken))
	# a long idle fight raises nothing
	var idle_f := _skill_fight(7)
	idle_f.advance(Fight.MAX_CLOCK)
	if not bool(idle_f.finished):
		_fail("the idle fight did not finish on the clock")
	var idle_state := _progress_state(idle_f)
	for id: String in ["striking", "guarding", "enduring"]:
		if (
			int(idle_state.get(id, {}).get("level", 0)) != 1
			or int(idle_state.get(id, {}).get("experience", -1)) != 0
		):
			_fail("an idle fight raised " + id + ": " + str(idle_state))
	if int(idle_f.fighters["left"].get("progress_earned", -1)) != 0:
		_fail("an idle fight marked skill progress as earned")
	# a level up prints one short line
	var line_f := _skill_fight(7)
	var strikes := 0
	tries = 0
	var level_lines := 0
	while tries < 80 and strikes < 2 and not line_f.finished:
		tries += 1
		var right_before := int(line_f.fighters["right"]["health"])
		var acted: Dictionary = line_f.act("left", "strike")
		if not bool(acted.get("ok", false)):
			_fail("a strike did not work for the level up test: " + str(acted))
			break
		if int(line_f.fighters["right"]["health"]) < right_before:
			strikes += 1
			level_lines = 0
			for raw_line: Variant in line_f.log:
				if String(raw_line).contains("level up"):
					level_lines += 1
			if strikes == 1 and level_lines != 0:
				_fail("a level up line printed before the curve was reached")
	if strikes < 2:
		_fail("two strikes did not land for the level up test")
	else:
		if level_lines != 1:
			_fail("a level up printed " + str(level_lines) + " lines, not one")
		for raw_line: Variant in line_f.log:
			var text := String(raw_line)
			if not text.contains("level up"):
				continue
			if not text.contains("PLACEHOLDER: Striking") or not text.contains("level 2"):
				_fail("the level up line does not name the skill and level: " + text)
			if (
				not text.begins_with("t=")
				or not text.contains(". ")
				or not text.contains("No roll.")
			):
				_fail("the level up line is not a normal fight log line: " + text)
		var leveled := _progress_state(line_f)
		if (
			int(leveled.get("striking", {}).get("level", 0)) != 2
			or int(leveled.get("striking", {}).get("experience", -1)) != 0
		):
			_fail(
				(
					"two landed strikes did not reach level 2 with 0 carried experience: "
					+ str(leveled)
				)
			)
		if (
			int(leveled.get("guarding", {}).get("level", 0)) != 1
			or int(leveled.get("enduring", {}).get("level", 0)) != 1
		):
			_fail("the level up test raised another fight skill: " + str(leveled))


func _test_fight_skill_percents_shown_and_used() -> void:
	var base_party := _party()
	var skill_party := _party()
	skill_party["characters"] = {
		"vanguard":
		{
			"progress_skills":
			{
				"striking": {"level": 3, "experience": 0},
				"guarding": {"level": 3, "experience": 0},
				"enduring": {"level": 4, "experience": 0},
			}
		}
	}
	var base_f := Fight.new()
	var skill_f := Fight.new()
	if not base_f.start_training(7, "you", "vanguard", base_party, roles, rpg_skills):
		_fail("the base fight for the percent test did not start")
		return
	if not skill_f.start_training(7, "you", "vanguard", skill_party, roles, rpg_skills):
		_fail("the skilled fight for the percent test did not start")
		return
	if int(skill_f.fighters["left"]["health_max"]) != 13:
		_fail(
			(
				"Enduring level 4 did not raise maximum health to 13: "
				+ str(skill_f.fighters["left"]["health_max"])
			)
		)
	for f: Fight in [base_f, skill_f]:
		f.auto_npc = false
		_reset(f, 0)
		_clean_env(f)
		f.setup["props"] = []
		f.prop_states = {}
	var base_pct: Dictionary = base_f.percent_for_action("left", "strike")
	var skill_pct: Dictionary = skill_f.percent_for_action("left", "strike")
	if int(skill_pct.get("hit", 0)) != int(base_pct.get("hit", 0)) + 2:
		_fail(
			(
				"Striking level 3 did not add +2 to the shown hit percent: "
				+ str(base_pct)
				+ " vs "
				+ str(skill_pct)
			)
		)
	if int(skill_pct.get("block", 0)) != int(base_pct.get("block", 0)) + 2:
		_fail(
			(
				"Guarding level 3 did not add +2 to the shown block percent: "
				+ str(base_pct)
				+ " vs "
				+ str(skill_pct)
			)
		)
	var has_striking_line := false
	var has_guarding_line := false
	for raw_line: Variant in skill_pct.get("lines", []):
		var text := String(raw_line)
		if text.contains("striking +2"):
			has_striking_line = true
		if text.contains("guarding +2"):
			has_guarding_line = true
	if not has_striking_line or not has_guarding_line:
		_fail(
			(
				"the shown fight skill bonuses are missing from the breakdown: "
				+ str(skill_pct.get("lines", []))
			)
		)
	var skill_state: Dictionary = skill_f.state_for("you")
	var shown_progress: Dictionary = skill_state.get("progress", {})
	if int(shown_progress.get("striking", {}).get("level", 0)) != 3:
		_fail("the fight state does not show the loaded Striking level: " + str(shown_progress))
	if not String(skill_state.get("progress_line", "")).contains("PLACEHOLDER: Striking"):
		_fail(
			(
				"the fight state has no HUD fight skill line: "
				+ str(skill_state.get("progress_line", ""))
			)
		)
	var started: Dictionary = skill_f.begin_move("left", "table:m1")
	if not bool(started.get("ok", false)):
		_fail("the skilled table move did not start: " + str(started))
		return
	var shown_moment := {}
	var tries := 0
	while tries < 20 and shown_moment.is_empty() and not skill_f.finished:
		tries += 1
		skill_f.advance(1)
		var moment: Dictionary = skill_f.state_for("you").get("moment", {})
		if String(moment.get("attacker", "")) == "left" and bool(moment.get("locked", false)):
			shown_moment = moment.duplicate(true)
	if shown_moment.is_empty():
		_fail("no locked left moment was shown with fight skills")
		return
	var before_log := skill_f.log.size()
	var used := {}
	tries = 0
	while tries < 20 and used.is_empty() and not skill_f.finished:
		tries += 1
		skill_f.advance(1)
		for i in range(before_log, skill_f.log.size()):
			var line := String(skill_f.log[i])
			if line.contains(": vanguard: ") and line.contains("Chance: hit "):
				used = _chance_from_line(line)
	if used.is_empty():
		_fail("the skilled table move did not log its used percent: " + str(skill_f.log))
	elif (
		int(shown_moment.get("hit", -1)) != int(used.get("hit", -2))
		or int(shown_moment.get("block", -1)) != int(used.get("block", -2))
	):
		_fail(
			(
				"the shown fight skill percent differs from the used percent: "
				+ str(shown_moment)
				+ " vs "
				+ str(used)
			)
		)


func _test_fight_skills_server_save_and_login() -> void:
	var path := base + "/skill_save"
	var world = _world(path)
	var client = _sign_in(world, 1, "skill@example.com", "correct horse", "Skilled")
	var id := String(world.rules.players.get("Skilled", {}).get("character", ""))
	if id.is_empty():
		_fail("the fight skill save test character did not enter")
		world.queue_free()
		return
	world.links["Skilled"] = client.receive_view
	_to_mark(world, "Skilled")
	var role := String(world.rules.players["Skilled"].get("role", ""))
	world.rules.fixed_fight_seed = 31415
	var started: Dictionary = _ask(world, "Skilled", "start_fight", {})
	if (
		String(started.get("ignored", "")) != ""
		or (world.rules.view("Skilled").get("fight", {}) as Dictionary).is_empty()
	):
		_fail("the fight skill save test fight did not start")
		client.link = Callable()
		client.queue_free()
		world.queue_free()
		return
	var fid := String(world.rules.players["Skilled"].get("fight_id", ""))
	var fight = world.rules.fights.get(fid, null)
	if fight == null:
		_fail("the fight skill save test has no fight object")
		client.link = Callable()
		client.queue_free()
		world.queue_free()
		return
	fight.auto_npc = false
	fight.set_distance(0)
	_clean_env(fight)
	fight.setup["props"] = []
	fight.prop_states = {}
	var landed := 0
	var tries := 0
	while tries < 80 and landed < 2 and not fight.finished:
		tries += 1
		var right_before := int(fight.fighters["right"]["health"])
		fight.act("left", "strike")
		if int(fight.fighters["right"]["health"]) < right_before:
			landed += 1
	if landed < 2:
		_fail("the server fight skill test did not land two strikes")
	else:
		fight.fighters["right"]["health"] = 0
		fight._check_health_end()
		_ask(world, "Skilled", "fight_tick", {})
		var first_doc: Dictionary = world.store.load_character(id)
		var first_character: Dictionary = first_doc.get("party", {}).get("characters", {}).get(
			role, {}
		)
		var first_state := Progress.skills_of(first_character, Progress.load_config())
		if (
			int(first_state.get("striking", {}).get("level", 0)) != 2
			or int(first_state.get("striking", {}).get("experience", -1)) != 0
		):
			_fail("a finished fight did not save Striking at level 2: " + str(first_state))
		if (
			int(first_state.get("guarding", {}).get("level", 0)) != 1
			or int(first_state.get("enduring", {}).get("level", 0)) != 1
		):
			_fail("a finished fight raised another saved fight skill: " + str(first_state))
	_ask(world, "Skilled", "fight_close", {})
	# A second fight earns one strike, is saved mid-fight, then is left early.
	world.rules.fixed_fight_seed = 31415
	_ask(world, "Skilled", "start_fight", {})
	fid = String(world.rules.players["Skilled"].get("fight_id", ""))
	fight = world.rules.fights.get(fid, null)
	if fight == null:
		_fail("the second fight for the mid-fight leave test did not start")
	else:
		fight.auto_npc = false
		fight.set_distance(0)
		_clean_env(fight)
		fight.setup["props"] = []
		fight.prop_states = {}
		var one_landed := false
		tries = 0
		while tries < 80 and not one_landed and not fight.finished:
			tries += 1
			var right_before := int(fight.fighters["right"]["health"])
			fight.act("left", "strike")
			if int(fight.fighters["right"]["health"]) < right_before:
				one_landed = true
		if not one_landed:
			_fail("the mid-fight leave test did not land one strike")
		else:
			var earned := _progress_state(fight)
			if int(earned.get("striking", {}).get("experience", -1)) != 1:
				_fail("the mid-fight leave test did not earn experience: " + str(earned))
			# A server tick saves the character while the unfinished fight is running.
			_ask(world, "Skilled", "fight_tick", {})
			var mid_doc: Dictionary = world.store.load_character(id)
			var mid_character: Dictionary = mid_doc.get("party", {}).get("characters", {}).get(
				role, {}
			)
			var mid_state := Progress.skills_of(mid_character, Progress.load_config())
			if (
				int(mid_state.get("striking", {}).get("level", 0)) != 2
				or int(mid_state.get("striking", {}).get("experience", -1)) != 0
			):
				_fail("a mid-fight save kept half of a fight: " + str(mid_state))
			_ask(world, "Skilled", "fight_leave", {})
			var left_doc: Dictionary = world.store.load_character(id)
			var left_character: Dictionary = left_doc.get("party", {}).get("characters", {}).get(
				role, {}
			)
			var left_state := Progress.skills_of(left_character, Progress.load_config())
			if (
				int(left_state.get("striking", {}).get("level", 0)) != 2
				or int(left_state.get("striking", {}).get("experience", -1)) != 0
			):
				_fail("leaving mid-fight kept half of a fight: " + str(left_state))
	client.link = Callable()
	client.queue_free()
	world.queue_free()
	await process_frame
	var again = _world(path)
	var back = _account_client(again, 2)
	back.send("login", {"email": "skill@example.com", "password": "correct horse"})
	back.send("enter", {"character": id})
	again.links["Skilled"] = back.receive_view
	if not bool(back.login_result.get("ok", false)):
		_fail("the fight skill save test login failed: " + str(back.login_result.get("line", "")))
	else:
		var view: Dictionary = again.rules.view("Skilled")
		var loaded_character: Dictionary = view.get("party", {}).get("characters", {}).get(role, {})
		var loaded := Progress.skills_of(loaded_character, Progress.load_config())
		if (
			int(loaded.get("striking", {}).get("level", 0)) != 2
			or int(loaded.get("striking", {}).get("experience", -1)) != 0
		):
			_fail("saved fight skills did not load after login: " + str(loaded))
		_to_mark(again, "Skilled")
		again.rules.fixed_fight_seed = 31415
		var restarted: Dictionary = _ask(again, "Skilled", "start_fight", {})
		if String(restarted.get("ignored", "")) != "":
			_fail("a new fight after login was refused: " + str(restarted.get("ignored", "")))
		else:
			var fid2 := String(again.rules.players["Skilled"].get("fight_id", ""))
			var fight2 = again.rules.fights.get(fid2, null)
			if fight2 == null:
				_fail("the fight after login has no fight object")
			else:
				var next_state := Progress.skills_of(
					fight2.fighters["left"], Progress.load_config()
				)
				if (
					int(next_state.get("striking", {}).get("level", 0)) != 2
					or int(next_state.get("striking", {}).get("experience", -1)) != 0
				):
					_fail(
						"a new fight did not start from the loaded fight skills: " + str(next_state)
					)
	back.link = Callable()
	back.queue_free()
	again.queue_free()
	await process_frame


func _counter_ring_for(kind: String) -> String:
	for ring: String in Fight.RING_CHOICES:
		if String(Fight.RING_BEATS.get(ring, "")) == kind:
			return ring
	return ""


func _check_creature_kind(cfg: Dictionary, label: String) -> void:
	if String(cfg.get("id", "")).is_empty():
		_fail("a wild creature kind has no id: " + label)
	if not String(cfg.get("name", "")).begins_with("PLACEHOLDER:"):
		_fail("a wild creature name is not a placeholder: " + label)
	if not String(cfg.get("description", "")).begins_with("PLACEHOLDER:"):
		_fail("a wild creature description is not a placeholder: " + label)
	var palette = Palette.new()
	palette.load_file()
	if not palette.has(String(cfg.get("colour", ""))):
		_fail("a wild creature colour is not in the palette: " + label)
	if int(cfg.get("health", 0)) <= 0:
		_fail("a wild creature has no health: " + label)
	if float(cfg.get("respawn_seconds", 0.0)) <= 0.0 or float(cfg.get("respawn_seconds", 0.0)) > 120.0:
		_fail("a wild creature has no clear respawn delay: " + label)
	var timing: Dictionary = cfg.get("timing", {})
	for key: String in ["windup", "active", "recovery"]:
		if int(timing.get(key, 0)) <= 0:
			_fail("a wild creature has no " + key + " timing: " + label)
	var damage: Dictionary = cfg.get("damage", {})
	if int(damage.get("min", 0)) <= 0 or int(damage.get("max", 0)) < int(damage.get("min", 1)):
		_fail("a wild creature damage range is not plain numbers: " + label + " " + str(damage))
	if not Rules.load_items().has(String(cfg.get("drop", ""))):
		_fail("a wild creature drop is not one of the game's items: " + label + " " + String(cfg.get("drop", "")))
	if int(cfg.get("drop_count", 0)) <= 0:
		_fail("a wild creature drop count is not positive: " + label)


func _test_wild_creature_engine_and_config() -> void:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://world/creatures.json"))
	if typeof(data) != TYPE_DICTIONARY:
		_fail("creatures.json did not parse")
		return
	var doc: Dictionary = data
	if not String(doc.get("note", "")).contains("Jermont"):
		_fail("creatures.json does not mark the names and numbers for Jermont")
	if float(doc.get("respawn_seconds", 0.0)) <= 0.0:
		_fail("creatures.json has no clear respawn delay")
	var kinds: Array = doc.get("creatures", [])
	if kinds.size() != 2 or typeof(kinds[0]) != TYPE_DICTIONARY or typeof(kinds[1]) != TYPE_DICTIONARY:
		_fail("creatures.json does not hold two creature kinds: " + str(kinds.size()))
		return
	var first: Dictionary = kinds[0]
	var second: Dictionary = kinds[1]
	_check_creature_kind(first, "first")
	_check_creature_kind(second, "second")
	# Keep the first creature's id and numbers unchanged.
	if String(first.get("id", "")) != "wild creature 1":
		_fail("the first wild creature id changed: " + String(first.get("id", "")))
	if String(first.get("name", "")) != "PLACEHOLDER: Wild Creature 1":
		_fail("the first wild creature name changed: " + String(first.get("name", "")))
	if String(first.get("colour", "")) != "cipher" or int(first.get("health", 0)) != 6:
		_fail("the first wild creature colour or health changed: " + str(first))
	if float(first.get("respawn_seconds", 0.0)) != 45.0:
		_fail("the first wild creature respawn delay changed: " + str(first.get("respawn_seconds", 0.0)))
	var first_timing: Dictionary = first.get("timing", {})
	var first_damage: Dictionary = first.get("damage", {})
	if int(first_timing.get("windup", 0)) != 4 or int(first_timing.get("active", 0)) != 3 or int(first_timing.get("recovery", 0)) != 4:
		_fail("the first wild creature timing changed: " + str(first_timing))
	if int(first_damage.get("min", 0)) != 1 or int(first_damage.get("max", 0)) != 2:
		_fail("the first wild creature damage changed: " + str(first_damage))
	if String(first.get("drop", "")) != "item-might" or int(first.get("drop_count", 0)) != 1:
		_fail("the first wild creature drop changed: " + str(first))
	# The second kind has its own id, name, description, numbers, delay, drop and tells.
	var second_id := String(second.get("id", ""))
	if second_id.is_empty() or second_id == String(first.get("id", "")):
		_fail("the second wild creature has no own id: " + second_id)
	if String(second.get("name", "")) != "PLACEHOLDER: Wild Creature 2":
		_fail("the second wild creature has the wrong placeholder name: " + String(second.get("name", "")))
	if String(second.get("colour", "")) == String(first.get("colour", "")):
		_fail("the second wild creature has no own colour: " + String(second.get("colour", "")))
	if int(second.get("health", 0)) != 8 or float(second.get("respawn_seconds", 0.0)) != 60.0:
		_fail("the second wild creature health or respawn is not the chosen near number: " + str(second))
	var second_timing: Dictionary = second.get("timing", {})
	var second_damage: Dictionary = second.get("damage", {})
	if int(second_timing.get("windup", 0)) != 5 or int(second_timing.get("active", 0)) != 3 or int(second_timing.get("recovery", 0)) != 5:
		_fail("the second wild creature timing is not the chosen near number: " + str(second_timing))
	if int(second_damage.get("min", 0)) != 2 or int(second_damage.get("max", 0)) != 3:
		_fail("the second wild creature damage is not the chosen near number: " + str(second_damage))
	if String(second.get("drop", "")) != "item-wits" or int(second.get("drop_count", 0)) != 1:
		_fail("the second wild creature drop is not the chosen different item: " + str(second))
	# Every tell of both kinds follows the shared ring rule, and the second kind
	# leans on give ground so its right answer differs from the first mix.
	var first_kinds := {}
	var first_answers := {}
	var first_vagues := {}
	var first_tells := {}
	for raw: Variant in first.get("intents", []):
		if typeof(raw) != TYPE_DICTIONARY:
			_fail("a first creature intent is not an object")
			continue
		var intent: Dictionary = raw
		var kind := String(intent.get("kind", ""))
		if not Fight.RING_CHOICES.has(kind):
			_fail("a first creature intent has no ring kind: " + str(intent))
			continue
		var tell := String(intent.get("tell", ""))
		if tell.is_empty() or tell != tell.to_lower():
			_fail("a first creature tell is not plain words: " + tell)
		first_tells[tell] = true
		var vague := String(intent.get("vague_tell", ""))
		if vague.is_empty():
			_fail("a first creature intent has no vague tell: " + str(intent))
		first_vagues[vague] = true
		var answer := _counter_ring_for(kind)
		if answer.is_empty():
			_fail("a first creature tell has no right answer in the ring rule: " + kind)
		first_kinds[kind] = true
		first_answers[answer] = int(first_answers.get(answer, 0)) + 1
	if first_kinds.size() != 3 or first_answers.size() != 3:
		_fail("the first creature is not the mix of press, hold and give ground tells: " + str(first_kinds))
	var second_kinds := {}
	var second_answers := {}
	var second_vagues := {}
	var second_tells := {}
	for raw2: Variant in second.get("intents", []):
		if typeof(raw2) != TYPE_DICTIONARY:
			_fail("a second creature intent is not an object")
			continue
		var intent2: Dictionary = raw2
		var kind2 := String(intent2.get("kind", ""))
		if not Fight.RING_CHOICES.has(kind2):
			_fail("a second creature intent has no ring kind: " + str(intent2))
			continue
		var tell2 := String(intent2.get("tell", ""))
		if tell2.is_empty() or tell2 != tell2.to_lower():
			_fail("a second creature tell is not plain words: " + tell2)
		if first_tells.has(tell2):
			_fail("the second creature reuses a first creature tell: " + tell2)
		second_tells[tell2] = true
		var vague2 := String(intent2.get("vague_tell", ""))
		if vague2.is_empty():
			_fail("a second creature intent has no vague tell: " + str(intent2))
		second_vagues[vague2] = true
		var answer2 := _counter_ring_for(kind2)
		if answer2.is_empty():
			_fail("a second creature tell has no right answer in the ring rule: " + kind2)
		second_kinds[kind2] = int(second_kinds.get(kind2, 0)) + 1
		second_answers[answer2] = int(second_answers.get(answer2, 0)) + 1
	if int(second_kinds.get("give_ground", 0)) < 2 or second_kinds.size() >= first_kinds.size():
		_fail("the second creature does not lean on give ground: " + str(second_kinds))
	if int(second_answers.get("hold", 0)) < 2:
		_fail("the second creature's leaning answer is not hold: " + str(second_answers))
	if first_answers.has("give_ground") == second_answers.has("give_ground"):
		_fail("the second creature right answer set does not differ from the first: " + str(second_answers))
	if second_vagues.size() != 1 or first_vagues.has(second_vagues.keys()[0]):
		_fail("the second creature does not keep one own vague tell phrase: " + str(second_vagues))
	# Every rule pair holds for every tell of both kinds.
	if String(Fight.RING_RULE) != "press beats hold, hold beats give ground, give ground beats press":
		_fail("the shared ring rule text changed: " + String(Fight.RING_RULE))
	var expected_answers := {"press": "give_ground", "hold": "press", "give_ground": "hold"}
	for raw3: Variant in first.get("intents", []) + second.get("intents", []):
		var intent3: Dictionary = raw3
		var kind3 := String(intent3.get("kind", ""))
		var answer3 := _counter_ring_for(kind3)
		if answer3 != String(expected_answers.get(kind3, "")):
			_fail("a creature tell does not map to the shared ring rule: " + kind3 + " -> " + answer3)
	# Neither production code path hardcodes a kind id or display name.
	for path: String in [
		"res://server/world_creatures.gd",
		"res://server/world_rules.gd",
		"res://server/client.gd",
		"res://server/world_ground.gd",
		"res://fight/fight.gd",
		"res://world/map.gd",
		"res://world/town_view.gd",
	]:
		var source := FileAccess.get_file_as_string(path)
		for raw_kind: Variant in kinds:
			var cfg_kind: Dictionary = raw_kind
			if source.find(String(cfg_kind.get("id", ""))) >= 0:
				_fail("hardcoded creature id in " + path + ": " + String(cfg_kind.get("id", "")))
			if source.find(String(cfg_kind.get("name", ""))) >= 0:
				_fail("hardcoded creature name in " + path + ": " + String(cfg_kind.get("name", "")))
	for path2: String in ["res://README.md", "res://server/README.md"]:
		var text := FileAccess.get_file_as_string(path2)
		if not text.contains("PLACEHOLDER: Wild Creature 1") or not text.contains("PLACEHOLDER: Wild Creature 2") or not text.contains("Jermont"):
			_fail("a README does not mark both wild creature placeholders for Jermont: " + path2)
	# Both kinds spawn from the wild map lines on free tiles away from the gate.
	var wild = MapLoader.new()
	if not wild.load_file("res://world/maps/wild.txt"):
		_fail("the wild map did not load for the creature test: " + str(wild.errors))
	if wild.creature_spawns.size() != 6:
		_fail("the wild map does not have six # creature: spawn lines: " + str(wild.creature_spawns.size()))
	var spawns_by_kind := {}
	for raw_spawn: Variant in wild.creature_spawns:
		var spawn: Dictionary = raw_spawn
		var tile := Vector2i(int(spawn.get("x", -1)), int(spawn.get("y", -1)))
		if not wild.walkable(tile.x, tile.y) or tile == wild.gate:
			_fail("a wild creature spawn is blocked or on the gate: " + str(tile))
		if absi(tile.x - wild.gate.x) + absi(tile.y - wild.gate.y) < 3:
			_fail("a wild creature spawn is on or next to the gate: " + str(tile))
		var spawn_kind := String(spawn.get("kind", ""))
		if spawn_kind.is_empty():
			spawn_kind = String(first.get("id", ""))
		spawns_by_kind[spawn_kind] = int(spawns_by_kind.get(spawn_kind, 0)) + 1
	if int(spawns_by_kind.get(String(first.get("id", "")), 0)) != 3:
		_fail("the first wild creature does not have three spawn lines: " + str(spawns_by_kind))
	if int(spawns_by_kind.get(second_id, 0)) != 3:
		_fail("the second wild creature does not have three spawn lines: " + str(spawns_by_kind))
	var town = MapLoader.new()
	town.load_file("res://world/maps/town.txt")
	if not town.creature_spawns.is_empty():
		_fail("the town map has creature spawn lines: " + str(town.creature_spawns))
	# The first kind starts a fight with its own data.
	var f := Fight.new()
	if not f.start_creature(7, "you", "vanguard", _party(), roles, rpg_skills, {}, String(first.get("id", ""))):
		_fail("the first wild creature fight did not start")
		return
	if f.mode != "creature" or not f.creature_mode:
		_fail("the wild creature fight is not in creature mode: " + f.mode)
	var state: Dictionary = f.state_for("you")
	if String(state.get("mode", "")) != "creature":
		_fail("the creature fight state does not name its mode")
	var creature: Dictionary = state.get("creature", {})
	for key: String in [
		"id", "name", "colour", "health", "health_max", "windup", "active", "recovery",
		"damage_min", "damage_max", "round", "tell", "tell_state", "tell_clear", "intent",
		"reading_skill", "reading_level", "reading_chance", "reading_bonus", "shown_hit",
		"shown_block", "awaiting_pick"
	]:
		if not creature.has(key):
			_fail("the creature fight state has no plain field " + key)
	if int(creature.get("health", 0)) <= 0 or int(creature.get("health_max", 0)) <= 0:
		_fail("the creature state has no health: " + str(creature))
	if int(creature.get("windup", 0)) != int(first_timing.get("windup", 0)):
		_fail("the creature state timing differs from creatures.json")
	if int(creature.get("damage_min", 0)) != int(first_damage.get("min", 0)) or int(creature.get("damage_max", 0)) != int(first_damage.get("max", 0)):
		_fail("the creature state damage range differs from creatures.json")
	var tells: Dictionary = state.get("tells", {})
	if String(tells.get("left", "x")) != "":
		_fail("the player side invented a hidden tell: " + str(tells))
	if String(tells.get("right", "")).is_empty() or String(tells.get("right", "")) != String(creature.get("tell", "")):
		_fail("the creature tell is not shown before the pick: " + str(tells))
	if not bool(creature.get("awaiting_pick", false)):
		_fail("the creature state does not show that a pick is open")
	var tell_state := String(creature.get("tell_state", ""))
	if not ["clear", "vague"].has(tell_state):
		_fail("the creature tell state is not clear or vague: " + tell_state)
	if bool(creature.get("tell_clear", false)) != (tell_state == "clear"):
		_fail("the creature tell_clear flag does not match tell_state: " + str(creature))
	var first_vague := String(first_vagues.keys()[0]) if first_vagues.size() > 0 else ""
	if tell_state == "clear":
		if not ["press", "hold", "give_ground"].has(String(creature.get("intent", ""))):
			_fail("the creature intent is outside its fixed set: " + String(creature.get("intent", "")))
	else:
		if String(creature.get("intent", "")) != "unknown":
			_fail("a vague tell leaked the creature direction: " + str(creature))
		if String(creature.get("tell", "")) != first_vague:
			_fail("a vague tell is not the first creature directionless line: " + String(creature.get("tell", "")))
	# The second kind starts a fight with its own data and shows its own plain kind.
	var second_fight := Fight.new()
	if not second_fight.start_creature(7, "you", "vanguard", _party(), roles, rpg_skills, {}, second_id):
		_fail("the second wild creature fight did not start")
		return
	var second_state: Dictionary = second_fight.state_for("you")
	var second_creature: Dictionary = second_state.get("creature", {})
	if String(second_creature.get("id", "")) != second_id or String(second_creature.get("name", "")) != String(second.get("name", "")):
		_fail("the second creature fight does not name its own kind and placeholder: " + str(second_creature))
	if int(second_creature.get("health", 0)) != 8 or int(second_creature.get("health_max", 0)) != 8:
		_fail("the second creature fight does not use its own health: " + str(second_creature))
	if int(second_creature.get("windup", 0)) != 5 or int(second_creature.get("active", 0)) != 3 or int(second_creature.get("recovery", 0)) != 5:
		_fail("the second creature fight does not use its own timing: " + str(second_creature))
	if int(second_creature.get("damage_min", 0)) != 2 or int(second_creature.get("damage_max", 0)) != 3:
		_fail("the second creature fight does not use its own damage range: " + str(second_creature))
	if String(second_creature.get("colour", "")) != String(second.get("colour", "")):
		_fail("the second creature fight does not use its own colour: " + str(second_creature))


func _write_temp_map(path: String, text: String) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		_fail("could not write the temp map " + path)
		return false
	file.store_string(text)
	file.close()
	return true


func _test_creature_spawn_drift_checks() -> void:
	var blocked_path := "user://creature_drift_blocked.txt"
	if _write_temp_map(blocked_path, "# name: wild\n# gate: 1 0\n# creature: wild creature 2 1 1\n# legend: g grass\n# legend: ~ water\n# map\ngg\n~~\n"):
		var blocked = MapLoader.new()
		if blocked.load_file(blocked_path):
			_fail("a creature spawn on a blocked tile loaded clean")
		else:
			var joined := " ".join(PackedStringArray(blocked.errors))
			if joined.find("blocked") < 0:
				_fail("a blocked creature spawn error does not name the blocked tile: " + joined)
		DirAccess.remove_absolute(ProjectSettings.globalize_path(blocked_path))
	var town_path := "user://creature_drift_town.txt"
	if _write_temp_map(town_path, "# name: town\n# creature: wild creature 2 1 0\n# legend: g grass\n# map\ngg\ngg\n"):
		var wrong_map = MapLoader.new()
		if wrong_map.load_file(town_path):
			_fail("a creature spawn on the town map loaded clean")
		else:
			var joined2 := " ".join(PackedStringArray(wrong_map.errors))
			if joined2.find("non-wild") < 0:
				_fail("a town creature spawn error does not name the wrong map: " + joined2)
		DirAccess.remove_absolute(ProjectSettings.globalize_path(town_path))


func _test_wild_creature_tells_and_shared_path() -> void:
	var f1 := Fight.new()
	var f2 := Fight.new()
	if not f1.start_creature(7, "you", "vanguard", _party(), roles, rpg_skills, {}, "wild creature 1"):
		_fail("the first creature fight for the tells test did not start")
		return
	if not f2.start_creature(7, "you", "vanguard", _party(), roles, rpg_skills, {}, "wild creature 1"):
		_fail("the second creature fight for the tells test did not start")
		return
	var s1: Dictionary = f1.state_for("you")
	var s2: Dictionary = f2.state_for("you")
	var tell1 := String(s1.get("tells", {}).get("right", ""))
	var tell2 := String(s2.get("tells", {}).get("right", ""))
	var intent1 := String(s1.get("creature", {}).get("intent", ""))
	var intent2 := String(s2.get("creature", {}).get("intent", ""))
	if tell1.is_empty() or tell1 != tell2 or intent1 != intent2:
		_fail("the creature intent was not fixed before the player pick: " + tell1 + " vs " + tell2)
	var pending_before := String(f1.creature_pending_intent)
	var pending_tell_before := String(f1.creature_pending_tell)
	f1.percent_for_action("left", "table:m1")
	f1.state_for("you")
	if String(f1.creature_pending_intent) != pending_before or String(f1.creature_pending_tell) != pending_tell_before:
		_fail("reading the state or percent changed the pending creature intent")
	var before_log := f1.log.size()
	var first: Dictionary = f1.creature_play("left", "table:m1")
	var other: Dictionary = f2.creature_play("left", "table:m3")
	if not bool(first.get("ok", false)) or not bool(other.get("ok", false)):
		_fail("a creature round did not resolve: " + str(first) + " " + str(other))
		return
	var found_chance := false
	for i in range(before_log, f1.log.size()):
		var line := String(f1.log[i])
		if line.contains(": vanguard: PLACEHOLDER: Move One. No roll. Chance: hit "):
			found_chance = true
			var used := _chance_from_line(line)
			if int(used.get("hit", -1)) != int(s1.get("percent", {}).get("hit", -2)):
				_fail("the creature fight shown hit percent differs from the shared active roll percent: " + line)
			if int(used.get("block", -1)) < 0:
				_fail("the creature fight active line has no block percent: " + line)
	if not found_chance:
		_fail("the creature round did not use the shared active percent line")
	var creature_chance := false
	for i in range(before_log, f1.log.size()):
		if String(f1.log[i]).contains(": PLACEHOLDER: Wild Creature 1 ") and String(f1.log[i]).contains("Chance: hit "):
			creature_chance = true
	if not creature_chance:
		_fail("the creature's own action did not use the shared active percent line")
	if not f1.finished and not f2.finished:
		var next1 := String(f1.state_for("you").get("tells", {}).get("right", ""))
		var next2 := String(f2.state_for("you").get("tells", {}).get("right", ""))
		if next1.is_empty() or next1 != next2 or String(f1.creature_pending_intent) != String(f2.creature_pending_intent):
			_fail("different player picks changed the creature's next intent: " + next1 + " vs " + next2)
	var guard := 0
	while not f1.finished and guard < 40:
		guard += 1
		var pick := "table:m1"
		var pending_tell := String(f1.state_for("you").get("tells", {}).get("right", ""))
		if pending_tell.is_empty():
			_fail("the creature tell was missing before a pick in round " + str(f1.creature_round + 1))
			break
		if pending_tell.contains("holds"):
			pick = "table:m1"
		elif pending_tell.contains("gives ground"):
			pick = "table:m2"
		elif pending_tell.contains("presses"):
			pick = "table:m3"
		var played: Dictionary = f1.creature_play("left", pick)
		if not bool(played.get("ok", false)):
			_fail("a creature round with a shown tell failed: " + str(played))
			break
	if not f1.finished:
		_fail("the creature fight did not finish inside 40 full rounds")
		return
	if String(f1.result.get("winner", "")) != "left":
		_fail("the wild creature fight did not end with a player win: " + str(f1.result))
	var rep: Dictionary = f1.replay()
	if not bool(rep.get("ok", false)):
		_fail("a finished creature fight did not replay identically: " + str(rep))
	var done: Dictionary = f1.state_for("you")
	if not bool(done.get("finished", false)) or String(done.get("tells", {}).get("right", "x")) != "":
		_fail("a finished creature fight still shows a hidden tell: " + str(done.get("tells", {})))


func _creature_party(guarding_level := 1) -> Dictionary:
	var party := _party()
	party["characters"] = {
		"vanguard":
		{
			"progress_skills":
			{
				"striking": {"level": 1, "experience": 0},
				"guarding": {"level": guarding_level, "experience": 0},
				"enduring": {"level": 1, "experience": 0},
			}
		}
	}
	return party


func _creature_fight_started(f: Fight, seed_in: int, guarding_level: int) -> bool:
	return f.start_creature(
		seed_in, "you", "vanguard", _creature_party(guarding_level), roles, rpg_skills, {}, "wild creature 1"
	)


func _creature_clear_tells() -> Array:
	var out: Array = []
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://world/creatures.json"))
	if typeof(data) != TYPE_DICTIONARY:
		return out
	var kinds: Array = (data as Dictionary).get("creatures", [])
	if kinds.is_empty() or typeof(kinds[0]) != TYPE_DICTIONARY:
		return out
	for raw: Variant in (kinds[0] as Dictionary).get("intents", []):
		if typeof(raw) == TYPE_DICTIONARY:
			out.append(String((raw as Dictionary).get("tell", "")))
	return out


func _test_wild_creature_reading_skill() -> void:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://fight/reading.json"))
	if typeof(data) != TYPE_DICTIONARY:
		_fail("fight/reading.json did not parse")
		return
	var cfg: Dictionary = data
	if not String(cfg.get("note", "")).contains("Jermont"):
		_fail("reading.json does not mark its numbers for Jermont")
	if String(cfg.get("skill", "")) != "guarding":
		_fail("reading.json does not use the existing guarding skill")
	if typeof(cfg.get("clear_chance", null)) != TYPE_DICTIONARY or typeof(cfg.get("reading_bonus", null)) != TYPE_DICTIONARY:
		_fail("reading.json does not hold clear_chance and reading_bonus")
	var creature_data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://world/creatures.json"))
	if typeof(creature_data) != TYPE_DICTIONARY:
		_fail("creatures.json did not parse for reading")
		return
	var kinds: Array = (creature_data as Dictionary).get("creatures", [])
	if kinds.is_empty() or typeof(kinds[0]) != TYPE_DICTIONARY:
		_fail("creatures.json has no creature for reading")
		return
	for raw_kind: Variant in kinds:
		if typeof(raw_kind) != TYPE_DICTIONARY:
			continue
		for raw_intent: Variant in (raw_kind as Dictionary).get("intents", []):
			if typeof(raw_intent) != TYPE_DICTIONARY:
				continue
			var intent: Dictionary = raw_intent
			if String(intent.get("tell", "")).is_empty() or String(intent.get("vague_tell", "")).is_empty():
				_fail("a creature intent does not have both a clear and a vague tell: " + str(intent))
	var low := Fight.new()
	if not _creature_fight_started(low, 7, 1):
		_fail("the level 1 reading fight did not start")
		return
	var low_state: Dictionary = low.state_for("you")
	var low_reading: Dictionary = low_state.get("reading", {})
	var low_creature: Dictionary = low_state.get("creature", {})
	if String(low_reading.get("skill", "")) != "guarding" or int(low_reading.get("level", 0)) != 1:
		_fail("the low skill reading state does not show guarding level 1: " + str(low_reading))
	if int(low_reading.get("chance", -1)) != 20:
		_fail("the level 1 clear chance is not the placeholder 20%: " + str(low_reading))
	if int(low_reading.get("bonus", -1)) != 0 or int(low_creature.get("reading_bonus", -1)) != 0:
		_fail("the level 1 reading bonus is not the plain base 0: " + str(low_reading))
	if String(low_creature.get("tell", "")).is_empty() or String(low_creature.get("tell", "")) != String(low_state.get("tells", {}).get("right", "")):
		_fail("the creature tell text is not plain and repeated before the pick")
	var low_pct: Dictionary = low_state.get("percent", {})
	var low_shared: Dictionary = low._percent_core("left", low._action_info("left", "table:m1"))
	if int(low_pct.get("hit", -1)) != int(low_shared.get("hit", -2)) or int(low_pct.get("block", -1)) != int(low_shared.get("block", -2)):
		_fail("the low skill shown percent is not the shared base value")
	var saw_vague := false
	var clear_tells := _creature_clear_tells()
	for seed_i in range(1, 25):
		var scan := Fight.new()
		if not _creature_fight_started(scan, seed_i, 1):
			continue
		var scan_state: Dictionary = scan.state_for("you")
		var scan_creature: Dictionary = scan_state.get("creature", {})
		var scan_tell := String(scan_creature.get("tell", ""))
		var scan_kind := String(scan_creature.get("tell_state", ""))
		if bool(scan_creature.get("tell_clear", false)) != (scan_kind == "clear"):
			_fail("tell_state and tell_clear disagree: " + str(scan_creature))
		if scan_kind == "vague":
			saw_vague = true
			if scan_tell != "it moves to strike":
				_fail("a vague tell is not the plain directionless line: " + scan_tell)
			if String(scan_creature.get("intent", "")) != "unknown":
				_fail("a vague tell leaked the creature direction: " + str(scan_creature))
			var blob := JSON.stringify(scan_state)
			for clear_line: String in clear_tells:
				if blob.find(clear_line) >= 0:
					_fail("a vague view contains the clear tell " + clear_line)
		elif scan_kind == "clear":
			if not clear_tells.has(scan_tell):
				_fail("a clear tell is not one of the creature clear tells: " + scan_tell)
			if not ["press", "hold", "give_ground"].has(String(scan_creature.get("intent", ""))):
				_fail("a clear tell has no fixed creature intent: " + str(scan_creature))
		else:
			_fail("the creature state has no clear or vague tell state: " + str(scan_creature))
	if not saw_vague:
		_fail("level 1 reading never showed a vague tell across 24 seeds")
	var mid := Fight.new()
	if not _creature_fight_started(mid, 7, 6):
		_fail("the mid skill reading fight did not start")
		return
	var mid_state: Dictionary = mid.state_for("you")
	var mid_reading: Dictionary = mid_state.get("reading", {})
	if int(mid_reading.get("bonus", 0)) <= 0 or int(mid_reading.get("chance", 0)) <= 20:
		_fail("a higher guarding level did not raise the reading chance and bonus: " + str(mid_reading))
	var mid_shown: Dictionary = mid.percent_for_action("left", "table:m1")
	mid.fighters["left"]["creature_read_bonus"] = 0
	var mid_base: Dictionary = mid._percent_core("left", mid._action_info("left", "table:m1"))
	mid.fighters["left"]["creature_read_bonus"] = int(mid_reading.get("bonus", 0))
	if int(mid_shown.get("block", 0)) != clampi(int(mid_base.get("block", 0)) + int(mid_reading.get("bonus", 0)), 5, 95):
		_fail("the reading bonus is not included in the shown block percent: " + str(mid_shown) + " base " + str(mid_base))
	var mid_lines := false
	for raw_line: Variant in mid_shown.get("lines", []):
		if String(raw_line).find("reading ") >= 0:
			mid_lines = true
	if not mid_lines:
		_fail("the reading bonus has no breakdown line: " + str(mid_shown.get("lines", [])))
	for seed_i in range(1, 11):
		var high := Fight.new()
		if not _creature_fight_started(high, seed_i, 60):
			_fail("a high skill reading fight did not start")
			return
		for _round_i in 4:
			var high_state: Dictionary = high.state_for("you")
			if bool(high_state.get("finished", false)):
				break
			var high_creature: Dictionary = high_state.get("creature", {})
			var high_reading: Dictionary = high_state.get("reading", {})
			if String(high_creature.get("tell_state", "")) != "clear" or not bool(high_creature.get("tell_clear", false)):
				_fail("high skill did not always show a clear tell: " + str(high_creature))
				break
			if int(high_reading.get("chance", 0)) != 100 or int(high_reading.get("level", 0)) != 60 or int(high_reading.get("bonus", 0)) != 10:
				_fail("high skill reading fields are not the true maximum values: " + str(high_reading))
				break
			var high_pct: Dictionary = high_state.get("percent", {})
			var high_shared: Dictionary = high._percent_core("left", high._action_info("left", "table:m1"))
			if int(high_pct.get("hit", -1)) != int(high_shared.get("hit", -2)) or int(high_pct.get("block", -1)) != int(high_shared.get("block", -2)):
				_fail("high skill shown percent is not the true shared value")
			for raw_btn: Variant in high_state.get("buttons", []):
				var btn: Dictionary = raw_btn
				if String(btn.get("id", "")) == "table:m1":
					var bpct: Dictionary = btn.get("percents", {})
					if int(bpct.get("hit", -1)) != int(high_pct.get("hit", -2)) or int(bpct.get("block", -1)) != int(high_pct.get("block", -2)):
						_fail("high skill button percent is not the true shown percent")
			var high_line := false
			for raw_line2: Variant in high_shared.get("lines", []):
				if String(raw_line2).find("reading ") >= 0:
					high_line = true
			if not high_line:
				_fail("high skill percent has no reading line")
			var high_play: Dictionary = high.creature_play("left", "table:m1")
			if not bool(high_play.get("ok", false)):
				break
	var cycle := ["table:m1", "table:m2", "table:m3"]
	for seed_i in [3, 7, 11, 19]:
		var check_fight := Fight.new()
		if not _creature_fight_started(check_fight, seed_i, 6):
			_fail("the shown equals applied fight did not start")
			continue
		var rounds_guard := 0
		while not check_fight.finished and rounds_guard < 25:
			rounds_guard += 1
			var st: Dictionary = check_fight.state_for("you")
			var pick := String(cycle[(rounds_guard - 1) % cycle.size()])
			var picked_button := {}
			for raw_btn2: Variant in st.get("buttons", []):
				var btn2: Dictionary = raw_btn2
				if String(btn2.get("id", "")) == pick:
					picked_button = btn2
			if picked_button.is_empty():
				_fail("the shown equals applied round has no button for " + pick)
				break
			var shown_pct: Dictionary = picked_button.get("percents", {})
			var shown_h := int(shown_pct.get("hit", -1))
			var shown_b := int(shown_pct.get("block", -1))
			if pick == "table:m1":
				if int(st.get("percent", {}).get("hit", -2)) != shown_h or int(st.get("percent", {}).get("block", -2)) != shown_b:
					_fail("the state percent differs from the chosen move button percent")
				if int(st.get("reading", {}).get("shown_hit", -2)) != shown_h or int(st.get("reading", {}).get("shown_block", -2)) != shown_b:
					_fail("the reading shown percents differ from the shown move percents")
			var preview_now: Dictionary = check_fight.percent_for_action("left", pick)
			if (
				shown_h != int(preview_now.get("hit", -1))
				or shown_b != int(preview_now.get("block", -2))
			):
				_fail(
					(
						"the pick preview percent differs from the odds code in seed "
						+ str(seed_i)
						+ ": "
						+ str(shown_pct)
						+ " vs "
						+ str(preview_now)
					)
				)
			var before_lines := check_fight.log.size()
			var played := _creature_play_capture(check_fight, pick)
			if not bool(played.get("ok", false)):
				_fail("a shown percent round was refused: " + str(played))
				break
			var plans: Dictionary = played.get("plans", {})
			var left_plan: Dictionary = plans.get("left", {})
			var right_plan: Dictionary = plans.get("right", {})
			var saw_left := false
			var saw_creature := false
			for i in range(before_lines, check_fight.log.size()):
				var line := String(check_fight.log[i])
				if line.contains(": vanguard: ") and line.contains("Chance: hit "):
					saw_left = true
					var used := _chance_from_line(line)
					if left_plan.is_empty():
						_fail("the left move had no locked active moment in seed " + str(seed_i))
					elif (
						int(used.get("hit", -1)) != int(left_plan.get("hit", -2))
						or int(used.get("block", -1)) != int(left_plan.get("block", -2))
					):
						_fail(
							(
								"the applied left percent differs from the locked active moment in seed "
								+ str(seed_i)
								+ ": "
								+ line
								+ " vs "
								+ str(left_plan)
							)
						)
				if line.contains(": PLACEHOLDER: Wild Creature 1 ") and line.contains("Chance: hit "):
					saw_creature = true
					var used2 := _chance_from_line(line)
					if right_plan.is_empty():
						_fail("the creature move had no locked active moment in seed " + str(seed_i))
					elif (
						int(used2.get("hit", -1)) != int(right_plan.get("hit", -2))
						or int(used2.get("block", -1)) != int(right_plan.get("block", -2))
					):
						_fail(
							(
								"the applied creature percent differs from the locked active moment in seed "
								+ str(seed_i)
								+ ": "
								+ line
								+ " vs "
								+ str(right_plan)
							)
						)
			if not check_fight.finished and (not saw_left or not saw_creature):
				_fail("a creature round did not use both shared active lines in seed " + str(seed_i))
				break
	var forced_vague := Fight.new()
	forced_vague._load_data()
	forced_vague.reading_data["clear_chance"] = {"level_min": 1, "level_max": 60, "at_min": 0, "per_level": 0, "max": 0}
	var forced_clear := Fight.new()
	forced_clear._load_data()
	forced_clear.reading_data["clear_chance"] = {"level_min": 1, "level_max": 60, "at_min": 100, "per_level": 0, "max": 100}
	if not _creature_fight_started(forced_vague, 23, 1) or not _creature_fight_started(forced_clear, 23, 1):
		_fail("the vague versus clear fights did not start")
		return
	var compare_rounds := 0
	while (not forced_vague.finished or not forced_clear.finished) and compare_rounds < 25:
		compare_rounds += 1
		var vs: Dictionary = forced_vague.state_for("you")
		var cs: Dictionary = forced_clear.state_for("you")
		if String(vs.get("creature", {}).get("tell_state", "")) != "vague":
			_fail("the forced vague fight did not show a vague tell")
			break
		if String(cs.get("creature", {}).get("tell_state", "")) != "clear":
			_fail("the forced clear fight did not show a clear tell")
			break
		if String(vs.get("creature", {}).get("tell", "")) != "it moves to strike":
			_fail("the forced vague fight did not show the vague tell line")
			break
		if forced_vague.creature_pending_intent != forced_clear.creature_pending_intent:
			_fail("the same seed picked different creature intents for vague and clear tells")
			break
		var pick_same := String(cycle[(compare_rounds - 1) % cycle.size()])
		var rv: Dictionary = forced_vague.creature_play("left", pick_same)
		var rc: Dictionary = forced_clear.creature_play("left", pick_same)
		if bool(rv.get("ok", false)) != bool(rc.get("ok", false)):
			_fail("a vague tell changed whether the same move worked")
			break
	if not forced_vague.finished or not forced_clear.finished:
		_fail("the vague versus clear fights did not finish together inside 25 rounds")
	if JSON.stringify(forced_vague.log) != JSON.stringify(forced_clear.log):
		_fail("the same seed and picks gave a different fight log for vague and clear tells")
	if JSON.stringify(forced_vague.result) != JSON.stringify(forced_clear.result):
		_fail("the same seed and picks gave a different result for vague and clear tells")
	var gain_fight := Fight.new()
	if not _creature_fight_started(gain_fight, 5, 1):
		_fail("the skill gain reading fight did not start")
		return
	var before_chance := int(gain_fight.state_for("you").get("reading", {}).get("chance", 0))
	var gain_picks := ["table:m8", "table:m7", "table:m8"]
	var gain_round := 0
	while not gain_fight.finished and gain_round < 25:
		var gain_pick := (
			String(gain_picks[gain_round]) if gain_round < gain_picks.size() else "table:m3"
		)
		gain_round += 1
		var gain_play: Dictionary = gain_fight.creature_play("left", gain_pick)
		if not bool(gain_play.get("ok", false)):
			_fail("a skill gain reading round failed with " + gain_pick + ": " + str(gain_play))
			break
	var gained_level := Progress.level_of(gain_fight.fighters["left"], "guarding", Progress.load_config())
	if gained_level <= 1:
		_fail("the fight did not raise Guarding for the later reading chance: " + str(gained_level))
	var later_party := _party()
	later_party["characters"] = {
		"vanguard": {"progress_skills": gain_fight.fighters["left"]["progress_skills"].duplicate(true)}
	}
	var later := Fight.new()
	if not later.start_creature(5, "you", "vanguard", later_party, roles, rpg_skills, {}, "wild creature 1"):
		_fail("the later reading fight did not start")
		return
	var later_reading: Dictionary = later.state_for("you").get("reading", {})
	if int(later_reading.get("chance", 0)) <= before_chance:
		_fail("the Guarding gain from a fight did not raise the later reading chance: " + str(before_chance) + " to " + str(later_reading.get("chance", 0)))
	if int(later_reading.get("level", 0)) <= 1 or int(later_reading.get("bonus", 0)) <= 0:
		_fail("the later reading fight did not use the saved higher Guarding level: " + str(later_reading))
	var one := Fight.new()
	var two := Fight.new()
	if not _creature_fight_started(one, 7, 60) or not _creature_fight_started(two, 7, 60):
		_fail("the intent fix fights did not start")
		return
	var fixed_intent := String(one.creature_pending_intent)
	var fixed_tell := String(one.creature_pending_tell)
	one.state_for("you")
	one.percent_for_action("left", "table:m1")
	one.percent_for_action("left", "table:m2")
	one.percent_for_action("left", "table:m8")
	if String(one.creature_pending_intent) != fixed_intent or String(one.creature_pending_tell) != fixed_tell:
		_fail("reading state or percents changed the already chosen creature intent")
	var one_play: Dictionary = one.creature_play("left", "table:m1")
	var two_play: Dictionary = two.creature_play("left", "table:m3")
	if not bool(one_play.get("ok", false)) or not bool(two_play.get("ok", false)):
		_fail("the intent fix rounds failed")
		return
	if not one.finished and not two.finished:
		if one.creature_pending_intent != two.creature_pending_intent:
			_fail("different player picks changed the creature's next intent")
		if String(one.creature_pending_tell) != String(two.creature_pending_tell):
			_fail("different player picks changed the creature's next shown tell")


# gdlint: disable=max-returns
func _same_state(a: Variant, b: Variant) -> bool:
	if typeof(a) != typeof(b):
		var a_num := typeof(a) == TYPE_INT or typeof(a) == TYPE_FLOAT
		var b_num := typeof(b) == TYPE_INT or typeof(b) == TYPE_FLOAT
		if a_num and b_num:
			return is_equal_approx(float(a), float(b))
		return false
	if typeof(a) == TYPE_DICTIONARY:
		if (a as Dictionary).size() != (b as Dictionary).size():
			return false
		for key: Variant in a:
			if not (b as Dictionary).has(key):
				return false
			if not _same_state(a[key], b[key]):
				return false
		return true
	if typeof(a) == TYPE_ARRAY:
		if (a as Array).size() != (b as Array).size():
			return false
		for i in (a as Array).size():
			if not _same_state(a[i], b[i]):
				return false
		return true
	if typeof(a) == TYPE_INT or typeof(a) == TYPE_FLOAT:
		return is_equal_approx(float(a), float(b))
	return a == b


func _remove(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	for folder: String in dir.get_directories():
		_remove(path.path_join(folder))
	for file: String in dir.get_files():
		DirAccess.remove_absolute(path.path_join(file))
	DirAccess.remove_absolute(path)
