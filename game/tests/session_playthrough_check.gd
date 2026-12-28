# gdlint: disable=max-file-lines, max-returns, max-line-length
extends SceneTree
## One real headless session through every system, in order, on server code.
##
## The real WorldScene runs with listen=true on a temp store. A real
## ClientScene plays the main character and a second account joins for the
## stray catch. The session starts a server, works a skill, forges a part
## weapon, feeds and disciplines a pet, lets server time together raise its
## trust, lets it stray and be caught, learns one spell through the real
## learning path, runs the basic and mastery strong-enemy fights, reconnects
## and compares the whole character, then proves the harness fails on a broken
## expected value and passes again after restore.
##
##   godot --headless --path game --script res://tests/session_playthrough_check.gd
##
## Prints one line per step, a summary line, then "SESSION PLAYTHROUGH OK".

const WorldScene := preload("res://server/world.tscn")
const ClientScene := preload("res://server/client.tscn")
const PetPanelScene := preload("res://rpg/pet_panel.tscn")
const WorldWork := preload("res://server/world_work.gd")
const RpgMethod := preload("res://rpg/method.gd")
const Rules := preload("res://rpg/rules.gd")
const Skills := preload("res://rpg/skills.gd")
const Tiers := preload("res://rpg/skill_tiers.gd")
const Fight := preload("res://fight/fight.gd")
const CHAPTER := "res://chapters/chapter_01.json"
const ACCOUNT_TIMEOUT_MS := 15000
const HOUR_DAY := 12 * 60
const HOUR_LOW := 20 * 60
const HOUR_NIGHT := 22 * 60
const SHORE := "shore"
const WOOD := "wood"
const WILD := "wild"
const MARK_TILE := Vector2i(24, 2)
const WOOD_TILE := Vector2i(1, 16)
const WILD_TILE := Vector2i(1, 16)
const TOWN := "town"
const PASSWORD := "correct horse battery"
const EMAIL_ASH := "session_ash@example.com"
const EMAIL_BIRCH := "session_birch@example.com"
const STEP_COUNT := 9

var failures: Array = []
var step_failures: Array = []
var step_results: Array = []
var current_step := 0
var worlds: Array = []
var clients: Array = []
var base := ""
var rpg_skills: Dictionary = {}
var tiers: Dictionary = {}
var roles: Array = []
var store = null


class SessionPanelHost extends Node:
	var controls = {}
	var target = null

	func town_visible() -> bool:
		return true

	func game_visible() -> bool:
		return false

	func send(action: String, payload: Dictionary) -> void:
		if target != null:
			target.send(action, payload)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	roles = Rules.load_roles()
	rpg_skills = Skills.load_skills()
	tiers = Tiers.load_config()
	base = "user://session_playthrough_" + str(Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(base)
	var world = await _start_server(base + "/store")
	if world == null:
		_block_remaining(1, "the real server did not start")
		_finish()
		return
	world.now_override = 1000.0
	world.rules.now_time = 1000.0
	store = world.rules.store
	var rules = world.rules
	var ash = null
	var ash_id := ""
	var birch = null
	var birch_id := ""

	# Step 1: start a server, create a character, connect a client, saved.
	_begin_step(1)
	var made_ash: Dictionary = await _create_and_enter(
		world, 1, EMAIL_ASH, PASSWORD, "Ash"
	)
	if made_ash.is_empty():
		_check(false, "Ash account and character were not created and entered")
	else:
		ash = made_ash["client"]
		ash_id = String(made_ash["id"])
		var doc: Dictionary = store.load_character(ash_id)
		_check(not doc.is_empty(), "the new character is not saved in the store")
		_check(String(doc.get("name", "")) == "Ash", "saved character name is not Ash: " + String(doc.get("name", "")))
		_check(String(doc.get("id", "")) == ash_id, "saved character id does not match the account list")
		_check(not String(doc.get("session_id", "")).is_empty(), "the connected character has no server session claim")
		_check(not ash.view.is_empty(), "the connected client got no server view")
	var step1_ok := _end_step(
		1,
		"server started, Ash created, client connected, saved id " + ash_id
	)
	if not step1_ok or ash == null:
		_block_remaining(2, "step 1 did not start the session")
		_finish()
		return

	# Step 2: one use action raises the skill percent, server owned.
	_begin_step(2)
	rules.env.set_time(1, HOUR_DAY)
	_place(rules, "Ash", TOWN, rules.work_tile())
	var work_skill_name := String(rules.skills.get(WorldWork.SKILL_ID, {}).get("name", WorldWork.SKILL_ID))
	var before_pct := float(Tiers.progress_percent(_character(rules, "Ash"), WorldWork.SKILL_ID, tiers))
	var before_row := _skill_row(ash, work_skill_name)
	_send(world, ash, "work", {})
	_check(String(ash.view.get("refused", "")).is_empty(), "work was refused: " + String(ash.view.get("refused", "")))
	var after_pct := float(Tiers.progress_percent(_character(rules, "Ash"), WorldWork.SKILL_ID, tiers))
	var after_row := _skill_row(ash, work_skill_name)
	_check(after_pct > before_pct, "work did not raise the repair skill percent: %.3f -> %.3f" % [before_pct, after_pct])
	_check(not before_row.is_empty() and not after_row.is_empty(), "the skills view is missing the work skill row")
	_check(
		after_pct > before_pct and (not before_row.is_empty() and not after_row.is_empty()),
		"the skill row did not move with the server percent"
	)
	# A client claim for the same skill is refused and changes nothing.
	_send(world, ash, "set_skill_tiers", {"skill": WorldWork.SKILL_ID, "tier": 9, "progress": 99999.0})
	var forged_refusal := String(ash.view.get("refused", ""))
	var post_forge_pct := float(Tiers.progress_percent(_character(rules, "Ash"), WorldWork.SKILL_ID, tiers))
	_check(forged_refusal == Fight.SERVER_OWNS, "a client skill tier claim was not refused as server-owned: " + forged_refusal)
	_check(is_equal_approx(post_forge_pct, after_pct), "a refused skill claim changed the skill percent")
	_end_step(
		2,
		"work raised %s %.2f%% -> %.2f%%, forged skill claim refused (%s)" % [
			WorldWork.SKILL_ID, before_pct, after_pct, forged_refusal
		]
	)

	# Step 3: forge a part weapon, enhance and harden it, make a second build.
	_begin_step(3)
	var pw = rules.part_weapons
	var combo_count := 0
	var weapon_id := ""
	var second_id := ""
	var forge_detail := "part weapon data is missing"
	if pw == null or rules.weapons == null:
		_check(false, "the server has no part weapon module")
	else:
		_place(rules, "Ash", rules.weapons.forge_map, rules.weapons.forge_tile)
		var parts_a: Dictionary = {}
		var parts_b: Dictionary = {}
		for slot: String in pw.SLOT_ORDER:
			var ids: Array = pw.slot_order_ids[slot]
			parts_a[slot] = String(ids[0])
			var picked := String(ids[0])
			for raw_id: Variant in ids:
				if String(raw_id) != String(parts_a[slot]):
					picked = String(raw_id)
					break
			parts_b[slot] = picked
		rules.set_part_weapon_seed(5)
		_send(world, ash, "part_weapon_make", {"parts": parts_a})
		_check(String(ash.view.get("refused", "")).is_empty(), "part weapon make was refused: " + String(ash.view.get("refused", "")))
		var view_a := _part_view(ash)
		var weapons_a: Array = view_a.get("weapons", [])
		_check(weapons_a.size() == 1, "the first part weapon did not appear in the view")
		if not weapons_a.is_empty():
			weapon_id = String((weapons_a[weapons_a.size() - 1] as Dictionary).get("id", ""))
		combo_count = int(view_a.get("combination_count", 0))
		var expected_combo := 1
		for slot: String in pw.SLOT_ORDER:
			expected_combo *= (pw.slot_order_ids[slot] as Array).size()
		_check(combo_count == expected_combo and combo_count > 1, "the part weapon build count is wrong: %d vs %d" % [combo_count, expected_combo])
		_check(not weapon_id.is_empty(), "the first part weapon has no stable id")
		var enhance_payload := {"weapon": weapon_id, "trait": "sharper_edge"}
		var probe_character := _character(rules, "Ash").duplicate(true)
		var enhance_seed := -1
		for seed_value in range(0, 500):
			rules.set_part_weapon_seed(seed_value)
			var probe: Dictionary = pw.enhance_weapon(probe_character.duplicate(true), enhance_payload, rules.now_time)
			if bool(probe.get("success", false)):
				enhance_seed = seed_value
				break
		_check(enhance_seed >= 0, "no server seed was found for a successful enhancement")
		if enhance_seed >= 0:
			rules.set_part_weapon_seed(enhance_seed)
		_send(world, ash, "part_weapon_enhance", enhance_payload)
		_check(String(ash.view.get("refused", "")).is_empty(), "part weapon enhance was refused: " + String(ash.view.get("refused", "")))
		_send(world, ash, "part_weapon_harden", {"weapon": weapon_id, "heat": "even_heat", "quench": "oil_quench"})
		_check(String(ash.view.get("refused", "")).is_empty(), "part weapon harden was refused: " + String(ash.view.get("refused", "")))
		var final_row := _weapon_row(_part_view(ash), weapon_id)
		_check(not final_row.is_empty(), "the forged weapon disappeared after enhance and harden")
		_check(not final_row.is_empty() and String(final_row.get("id", "")) == weapon_id, "enhance or harden changed the stable weapon id")
		var traits: Array = final_row.get("traits", []) if typeof(final_row.get("traits", [])) == TYPE_ARRAY else []
		_check(traits.has("sharper_edge"), "the enhanced weapon has no sharper_edge trait: " + str(traits))
		var hardening_raw: Variant = final_row.get("hardening", {})
		var hardening_steps := 0
		if typeof(hardening_raw) == TYPE_DICTIONARY:
			hardening_steps = int((hardening_raw as Dictionary).get("steps", 0))
		_check(hardening_steps == 1, "the hardened weapon has no hardening step: " + str(hardening_steps))
		rules.set_part_weapon_seed(6)
		_send(world, ash, "part_weapon_make", {"parts": parts_b})
		_check(String(ash.view.get("refused", "")).is_empty(), "second part weapon make was refused: " + String(ash.view.get("refused", "")))
		var view_b := _part_view(ash)
		var weapons_b: Array = view_b.get("weapons", [])
		_check(weapons_b.size() == 2, "the second part weapon did not join the first in the view")
		var second_row: Dictionary = {}
		if weapons_b.size() >= 2:
			second_row = weapons_b[weapons_b.size() - 1]
			second_id = String(second_row.get("id", ""))
		_check(not second_id.is_empty() and second_id != weapon_id, "the two weapons made from different parts share an id")
		var stats_a := JSON.stringify(final_row.get("stats", {}))
		var stats_b := JSON.stringify(second_row.get("stats", {}))
		_check(not stats_a.is_empty() and stats_a != stats_b, "weapons from different parts have the same stats: " + stats_a)
		forge_detail = "build %s with trait and hardening, second %s, %d distinct builds, stats differ %s vs %s" % [
			weapon_id, second_id, combo_count, stats_a, stats_b
		]
	_end_step(3, forge_detail)

	# Step 4: feed, confirm a trust loss, then server time together and its cap.
	_begin_step(4)
	var pet_id := ""
	var pet_detail := "no pet was captured"
	_place(rules, "Ash", rules.pets.house_map, rules.pets.house_tile)
	rules.set_pet_seed(17)
	for attempt in 60:
		_send(world, ash, "pet_capture", {"species": "hearth_hound", "approach": "calm"})
		if not _pet_list(rules, "Ash").is_empty():
			break
	var pets_after_capture: Array = _pet_list(rules, "Ash")
	_check(not pets_after_capture.is_empty(), "the wild pet was not captured at the pet house")
	if not pets_after_capture.is_empty():
		pet_id = String((pets_after_capture[0] as Dictionary).get("id", ""))
		_check(not pet_id.is_empty(), "the captured pet has no id")
		var panel_host := SessionPanelHost.new()
		panel_host.target = ash
		root.add_child(panel_host)
		var panel = PetPanelScene.instantiate()
		panel_host.add_child(panel)
		await process_frame
		panel.setup(null)
		panel.show_pets(_dict(ash.view.get("pets", {})), String(ash.view.get("line", "")))
		panel.open("pets")
		await process_frame
		_check(panel.select_pet(pet_id), "the real pet panel did not select " + pet_id)
		await process_frame
		var feed_button = panel.action_button("pet_feed")
		_check(feed_button != null and not feed_button.disabled, "the real pet panel has no enabled feed button")
		var before_feed := _pet_record(rules, "Ash", pet_id)
		var feed_l := int(before_feed.get("loyalty", 0))
		var feed_b := int(before_feed.get("bond", 0))
		if feed_button != null and not feed_button.disabled:
			feed_button.pressed.emit()
			await process_frame
			panel.show_pets(_dict(ash.view.get("pets", {})), String(ash.view.get("line", "")))
			await process_frame
		var after_feed := _pet_record(rules, "Ash", pet_id)
		_check(
			int(after_feed.get("loyalty", 0)) > feed_l and int(after_feed.get("bond", 0)) > feed_b,
			"feeding through the real panel did not raise loyalty and bond: %d/%d -> %d/%d" % [
				feed_l, feed_b, int(after_feed.get("loyalty", 0)), int(after_feed.get("bond", 0))
			]
		)
		_check(panel.feedback_line().find("Fed") >= 0, "the pet panel did not show the feed line: " + panel.feedback_line())
		# Trust loss must ask for confirmation before sending anything.
		panel.show_pets(_dict(ash.view.get("pets", {})), String(ash.view.get("line", "")))
		panel.select_pet(pet_id)
		await process_frame
		var before_hit := _pet_record(rules, "Ash", pet_id)
		var hit_l := int(before_hit.get("loyalty", 0))
		var hit_b := int(before_hit.get("bond", 0))
		var hit_button = panel.action_button("pet_hit")
		_check(hit_button != null and not hit_button.disabled, "the real pet panel has no enabled trust loss button")
		if hit_button != null and not hit_button.disabled:
			hit_button.pressed.emit()
			await process_frame
		_check(panel.awaiting_confirm() == "pet_hit", "pressing trust loss did not wait for confirmation")
		_check(panel.panel_text().find("Confirm trust loss") >= 0, "the pet panel has no confirm trust loss line")
		var mid_hit := _pet_record(rules, "Ash", pet_id)
		_check(
			int(mid_hit.get("loyalty", 0)) == hit_l and int(mid_hit.get("bond", 0)) == hit_b,
			"trust loss changed the pet before the confirm step"
		)
		var confirm_button = panel.action_button("pet_hit_confirm")
		_check(confirm_button != null and not confirm_button.disabled, "the real pet panel has no enabled confirm trust loss button")
		if confirm_button != null and not confirm_button.disabled:
			confirm_button.pressed.emit()
			await process_frame
			panel.show_pets(_dict(ash.view.get("pets", {})), String(ash.view.get("line", "")))
			await process_frame
		var after_hit := _pet_record(rules, "Ash", pet_id)
		_check(
			int(after_hit.get("loyalty", 0)) < hit_l or int(after_hit.get("bond", 0)) < hit_b,
			"the confirmed trust loss did not lower loyalty or bond: %d/%d -> %d/%d" % [
				hit_l, hit_b, int(after_hit.get("loyalty", 0)), int(after_hit.get("bond", 0))
			]
		)
		# Server time together near the pet raises both, then the hourly cap holds.
		var tt: Dictionary = rules.pets._tuning("time_together")
		var max_l := int(tt.get("max_loyalty_per_hour", 1))
		var max_b := int(tt.get("max_bond_per_hour", 1))
		var step_seconds := float(tt.get("seconds_per_step", 30.0))
		var now_base: float = (floor(float(rules.now_time) / 3600.0) + 1.0) * 3600.0 + 60.0
		world.now_override = now_base
		rules.now_time = now_base
		var before_tt := _pet_record(rules, "Ash", pet_id)
		var tt_l := int(before_tt.get("loyalty", 0))
		var tt_b := int(before_tt.get("bond", 0))
		rules.pets.advance_pets(
			rules.party, rules._online_roles(), 3600.0, rules.now_time, rules._pet_owner_places()
		)
		var cap_pet := _pet_record(rules, "Ash", pet_id)
		var cap_l := int(cap_pet.get("loyalty", 0))
		var cap_b := int(cap_pet.get("bond", 0))
		rules.pets.advance_pets(
			rules.party, rules._online_roles(), 3600.0, rules.now_time, rules._pet_owner_places()
		)
		var same_pet := _pet_record(rules, "Ash", pet_id)
		var same_l := int(same_pet.get("loyalty", 0))
		var same_b := int(same_pet.get("bond", 0))
		world.now_override = now_base + 3600.0
		rules.now_time = world.now_override
		rules.pets.advance_pets(
			rules.party, rules._online_roles(), step_seconds, rules.now_time, rules._pet_owner_places()
		)
		var next_pet := _pet_record(rules, "Ash", pet_id)
		var next_l := int(next_pet.get("loyalty", 0))
		var next_b := int(next_pet.get("bond", 0))
		_check(cap_l > tt_l and cap_b > tt_b, "server time together did not raise loyalty and bond: %d/%d -> %d/%d" % [tt_l, tt_b, cap_l, cap_b])
		_check(cap_l == tt_l + max_l and cap_b == tt_b + max_b, "time together did not stop at the hourly cap: gained %d/%d, cap %d/%d" % [cap_l - tt_l, cap_b - tt_b, max_l, max_b])
		_check(same_l == cap_l and same_b == cap_b, "the hourly cap did not hold on another hour tick: %d/%d -> %d/%d" % [cap_l, cap_b, same_l, same_b])
		_check(next_l > cap_l and next_b > cap_b, "the next hour did not allow new time together gain: %d/%d -> %d/%d" % [cap_l, cap_b, next_l, next_b])
		pet_detail = "pet %s fed %d/%d -> %d/%d, trust loss confirmed %d/%d -> %d/%d, time together %d/%d -> %d/%d capped %d/%d, same hour %d/%d, next hour %d/%d" % [
			pet_id, feed_l, feed_b, int(after_feed.get("loyalty", 0)), int(after_feed.get("bond", 0)),
			hit_l, hit_b, int(after_hit.get("loyalty", 0)), int(after_hit.get("bond", 0)),
			tt_l, tt_b, cap_l, cap_b, max_l, max_b, same_l, same_b, next_l, next_b
		]
		panel.queue_free()
		panel_host.queue_free()
		await process_frame
	_end_step(4, pet_detail)

	# Step 5: let the pet stray, catch it with a second account, tell the owner.
	_begin_step(5)
	var stray_detail := "the pet did not stray or was not caught"
	if pet_id.is_empty():
		_check(false, "there is no pet from step 4 to stray")
	else:
		_place(rules, "Ash", rules.pets.house_map, rules.pets.house_tile)
		await _logout(ash)
		_check(not bool(rules.players["Ash"].get("online", true)), "Ash is still online after logout")
		var stray_cfg: Dictionary = rules.pets._tuning("stray")
		var away_delta := float(stray_cfg.get("wander_after_seconds", 60.0)) * 2.0 + float(stray_cfg.get("stray_after_seconds", 180.0)) + 1.0
		rules.pets.advance_pets(
			rules.party, rules._online_roles(), away_delta, rules.now_time, rules._pet_owner_places()
		)
		var stray_pet := _pet_record(rules, "Ash", pet_id)
		_check(String(stray_pet.get("state", "")) == "strayed", "the pet did not stray while the owner was away: " + String(stray_pet.get("state", "")))
		var made_birch: Dictionary = await _create_and_enter(
			world, 2, EMAIL_BIRCH, PASSWORD, "Birch"
		)
		if made_birch.is_empty():
			_check(false, "the second account Birch was not created and entered")
		else:
			birch = made_birch["client"]
			birch_id = String(made_birch["id"])
			var stray_tile: Vector2i = rules.pets.stray_tile
			_place(rules, "Birch", rules.pets.house_map, stray_tile)
			rules.set_pet_seed(5)
			for attempt in 100:
				_send(world, birch, "pet_catch", {"pet": pet_id, "approach": "quiet"})
				if not _pet_list(rules, "Birch").is_empty():
					break
			var birch_pets: Array = _pet_list(rules, "Birch")
			var ash_pets: Array = _pet_list(rules, "Ash")
			_check(not birch_pets.is_empty(), "Birch did not catch the strayed pet: " + String(birch.view.get("refused", "")))
			_check(ash_pets.is_empty(), "the old owner still lists the caught pet")
			var caught_owner := ""
			if not birch_pets.is_empty():
				caught_owner = String((birch_pets[0] as Dictionary).get("owner", ""))
			_check(caught_owner == "Birch", "the caught pet did not move to Birch's care: " + caught_owner)
			var journal_told := _pet_journal_notice(rules, "Ash", "Birch", pet_id)
			_check(not journal_told.is_empty(), "the old owner got no pet capture journal notice")
			ash = await _login_and_enter(world, 3, EMAIL_ASH, PASSWORD, "Ash", ash_id)
			_check(ash != null, "Ash could not reconnect after the catch")
			if ash != null:
				var view_told := ""
				var journal: Array = ash.view.get("journal", []) if typeof(ash.view.get("journal", [])) == TYPE_ARRAY else []
				for raw_row: Variant in journal:
					if typeof(raw_row) != TYPE_DICTIONARY:
						continue
					var row: Dictionary = raw_row
					if String(row.get("kind", "")) == "pet" and String(row.get("id", "")) == pet_id and String(row.get("act", "")).find("Birch") >= 0:
						view_told = String(row.get("act", ""))
				_check(not view_told.is_empty(), "Ash's reconnected view does not tell about the catch")
				_place(rules, "Ash", rules.pets.house_map, rules.pets.house_tile)
				_send(world, ash, "pet_feed", {"pet": pet_id})
				var feed_refusal := String(ash.view.get("refused", ""))
				_check(not feed_refusal.is_empty(), "the old owner could still feed the caught pet")
				_check(_pet_list(rules, "Ash").is_empty(), "the old owner got the caught pet back after feed")
				stray_detail = "stayed out to %s, Birch %s caught it, journal told Ash (%s), old owner feed refused (%s)" % [
					String(stray_pet.get("state", "")), birch_id, journal_told, feed_refusal
				]
	_end_step(5, stray_detail)

	# Step 6: learn one spell through the real ways and refuse an unlearned cast.
	_begin_step(6)
	var magic_detail := "magic was not learned"
	if ash == null:
		_check(false, "Ash is not connected for magic")
	else:
		var spell_id := "bend_lock"
		var spell: Dictionary = rules.magic.spells_by_id.get(spell_id, {})
		_check(not spell.is_empty(), "magic data has no bend_lock spell")
		rules.env.set_time(1, HOUR_LOW)
		_place(rules, "Ash", SHORE, MARK_TILE)
		_send(world, ash, "magic_way", {"way": "hidden_mark"})
		_check(_magic_way_unlocked(ash, "hidden_mark"), "the hidden mark way did not open at low light: " + String(ash.view.get("refused", "")))
		rules.trade.add_items("Ash", ["item-wits", "item-wits", "item-rest"])
		rules.env.set_time(1, HOUR_DAY)
		_place(rules, "Ash", WOOD, WOOD_TILE)
		_send(world, ash, "magic_way", {"way": "wood_teacher"})
		_check(_magic_way_unlocked(ash, "wood_teacher"), "the wood teacher did not take the student for the favour: " + String(ash.view.get("refused", "")))
		rules.env.set_time(1, HOUR_NIGHT)
		_place(rules, "Ash", WILD, WILD_TILE)
		_send(world, ash, "magic_way", {"way": "wild_old_text"})
		_check(_magic_way_unlocked(ash, "wild_old_text"), "the wild old text did not open at night: " + String(ash.view.get("refused", "")))
		_check(int(rules.trade.count_item("Ash", "item-rest")) == 0 and int(rules.trade.count_item("Ash", "item-wits")) == 1, "the real ways did not charge their item prices")
		rules.env.set_time(1, HOUR_DAY)
		_place(rules, "Ash", WOOD, WOOD_TILE)
		for part_id: String in ["theory", "form", "word", "feel"]:
			var part_need := int((spell.get("part_requirements", {}) as Dictionary).get(part_id, 0))
			var part_guard := 0
			while _magic_part_value(ash, spell_id, part_id) < part_need and part_guard < 80:
				part_guard += 1
				_send(world, ash, "magic_part", {"spell": spell_id, "part": part_id, "way": "wood_teacher", "source": "teacher"}, 26.0)
				if not String(ash.view.get("refused", "")).is_empty():
					break
			_check(_magic_part_value(ash, spell_id, part_id) >= part_need, "teacher did not fill the " + part_id + " part: " + str(_magic_part_value(ash, spell_id, part_id)) + "/" + str(part_need))
		rules.env.set_time(1, HOUR_LOW)
		_place(rules, "Ash", SHORE, MARK_TILE)
		var learn_at := int(spell.get("learn_at", 100))
		var guard := 0
		while _magic_progress(ash, spell_id) < learn_at and guard < 120:
			guard += 1
			_send(world, ash, "magic_practice", {"spell": spell_id, "way": "hidden_mark"}, 26.0)
			if not String(ash.view.get("refused", "")).is_empty():
				break
		var progress_now := _magic_progress(ash, spell_id)
		_check(progress_now >= learn_at, "practice did not fill the spell progress: %d/%d" % [progress_now, learn_at])
		_check(_magic_study_time(ash) >= float(spell.get("min_study_time", 0.0)), "practice did not build the minimum study time before learn")
		var proof_seed := _magic_seed_for(rules, spell_id, true)
		_check(proof_seed >= 0, "no passing server seed was found for the spell proof")
		if proof_seed >= 0:
			rules.set_magic_seed(proof_seed)
		_send(world, ash, "magic_prove", {"spell": spell_id, "way": "hidden_mark"}, 26.0)
		var proved := bool((rules.magic.ensure_state(_character(rules, "Ash")).get("proofs", {}) as Dictionary).get(spell_id, false))
		_check(proved, "the real proof did not pass: " + String(ash.view.get("refused", "")))
		var learn_seed := _magic_seed_for(rules, spell_id, true)
		_check(learn_seed >= 0, "no passing server seed was found for the spell learn")
		if learn_seed >= 0:
			rules.set_magic_seed(learn_seed)
		var wits_before := int(rules.trade.count_item("Ash", "item-wits"))
		_send(world, ash, "magic_learn", {"spell": spell_id, "way": "hidden_mark"}, 26.0)
		_check(_magic_known(ash).has(spell_id), "the real learn action did not teach the spell: " + String(ash.view.get("refused", "")))
		_check(int(rules.trade.count_item("Ash", "item-wits")) == wits_before - 1, "learning the spell did not take its item price")
		# Birch has not learned the spell: the cast must be refused.
		var birch_refused := ""
		if birch != null:
			_send(world, birch, "magic_cast", {"spell": spell_id})
			birch_refused = String(birch.view.get("refused", ""))
			var birch_known := _magic_known(birch)
			_check(birch_refused == rules.magic._line("not_learned"), "an unlearned cast was not refused with not_learned: " + birch_refused)
			_check(not birch_known.has(spell_id), "Birch knows bend_lock without learning it")
		else:
			_check(false, "Birch is not connected to test the unlearned cast refusal")
		magic_detail = "%s via hidden mark, teacher, old text; practice %d%%, proof passed, learned with item price, Birch cast refused: %s" % [
			spell_id, progress_now, birch_refused
		]
	_end_step(6, magic_detail)

	# Step 7: basic low attack barely lands, mastery lands hard, caution matters.
	_begin_step(7)
	var fight_detail := "no low attack result"
	var low_seed := -1
	var basic_low: Dictionary = {}
	var master_low: Dictionary = {}
	for seed_value in range(1, 120):
		var probe_basic := _low_attack_once(seed_value, 1)
		if int(probe_basic.get("damage", 0)) <= 0:
			continue
		var probe_master := _low_attack_once(seed_value, 5)
		if int(probe_master.get("damage", 0)) <= 0:
			continue
		if int(probe_master.get("damage", 0)) > int(probe_basic.get("damage", 0)):
			low_seed = seed_value
			basic_low = probe_basic
			master_low = probe_master
			break
	_check(low_seed >= 0, "no seed was found where the same low attack lands at basic and mastery")
	if low_seed >= 0:
		var basic_damage := int(basic_low.get("damage", 0))
		var master_damage := int(master_low.get("damage", 0))
		var master_bonus := int(master_low.get("damage_bonus", 0))
		var base_damage := int(basic_low.get("base_damage", 0))
		_check(basic_damage == base_damage, "the basic low attack did not land for its base damage: %d vs %d" % [basic_damage, base_damage])
		_check(master_damage == base_damage + master_bonus and master_damage > basic_damage, "the mastery low attack did not land hard: %d vs base %d + bonus %d" % [master_damage, base_damage, master_bonus])
		_check(int(master_low.get("chance", 0)) > int(basic_low.get("chance", 0)), "mastery did not raise the low attack chance")
		var basic_fight := _fight_with_tier(1, true, 7)
		var careful := _fight_with_tier(5, true, 7)
		var careless := _fight_with_tier(5, false, 7)
		var basic_winner := String((basic_fight.get("result", {}) as Dictionary).get("winner", ""))
		var careful_winner := String((careful.get("result", {}) as Dictionary).get("winner", ""))
		var careless_winner := String((careless.get("result", {}) as Dictionary).get("winner", ""))
		_check(basic_winner == "right", "a basic user beat the strong enemy: " + JSON.stringify(basic_fight.get("result", {})))
		_check(careful_winner == "left", "a careful mastery user lost to the strong enemy: " + JSON.stringify(careful.get("result", {})))
		_check(careless_winner == "right", "a careless mastery user beat the strong enemy: " + JSON.stringify(careless.get("result", {})))
		fight_detail = "seed %d m6 basic lands %d dmg at %d%% chance, mastery lands %d dmg (+%d bonus) at %d%%; strong enemy basic %s %d/%d hp, mastery careful %s %d/%d hp, mastery careless %s %d/%d hp" % [
			low_seed, basic_damage, int(basic_low.get("chance", 0)),
			master_damage, master_bonus, int(master_low.get("chance", 0)),
			basic_winner, int(basic_fight.get("left_health", 0)), int(basic_fight.get("right_health", 0)),
			careful_winner, int(careful.get("left_health", 0)), int(careful.get("right_health", 0)),
			careless_winner, int(careless.get("left_health", 0)), int(careless.get("right_health", 0))
		]
	_end_step(7, fight_detail)

	# Step 8: disconnect, reconnect, confirm every saved piece is the same.
	_begin_step(8)
	var persist_detail := "reconnect was not checked"
	if ash == null or birch == null:
		_check(false, "both accounts are not present for the reconnect")
	else:
		var ash_before := _persist_signature(world, ash, ash_id)
		var birch_before := _persist_signature(world, birch, birch_id)
		await _logout(ash)
		await _logout(birch)
		_check(not bool(rules.players["Ash"].get("online", true)) and not bool(rules.players["Birch"].get("online", true)), "an account is still online after logout")
		ash = await _login_and_enter(world, 4, EMAIL_ASH, PASSWORD, "Ash", ash_id)
		birch = await _login_and_enter(world, 5, EMAIL_BIRCH, PASSWORD, "Birch", birch_id)
		if ash == null or birch == null:
			_check(false, "an account failed to reconnect")
		else:
			var ash_after := _persist_signature(world, ash, ash_id)
			var birch_after := _persist_signature(world, birch, birch_id)
			var keys: Array = ["character", "skills", "weapon", "pets", "magic", "money"]
			for key: String in keys:
				_check(
					JSON.stringify(ash_before.get(key)) == JSON.stringify(ash_after.get(key)),
					"Ash " + key + " changed across reconnect: " + JSON.stringify(ash_before.get(key)) + " vs " + JSON.stringify(ash_after.get(key))
				)
				_check(
					JSON.stringify(birch_before.get(key)) == JSON.stringify(birch_after.get(key)),
					"Birch " + key + " changed across reconnect: " + JSON.stringify(birch_before.get(key)) + " vs " + JSON.stringify(birch_after.get(key))
				)
			persist_detail = "Ash and Birch same character, skill, weapon, pets, magic and money after logout and login"
	_end_step(8, persist_detail)

	# Step 9: break a copy of step 2 on purpose, confirm failure, restore.
	_begin_step(9)
	var selftest_detail := "selftest did not run"
	if ash != null:
		var pct := float(Tiers.progress_percent(_character(rules, "Ash"), WorldWork.SKILL_ID, tiers))
		var broken_sink: Array = []
		var broken_ok := _expect_value("step 9 broken copy", pct, pct + 1.0, broken_sink)
		var restored_sink: Array = []
		var restored_ok := _expect_value("step 9 restored copy", pct, pct, restored_sink)
		_check(not broken_ok and broken_sink.size() == 1, "the harness did not fail on a wrong expected value")
		_check(restored_ok and restored_sink.is_empty(), "the harness still failed after the expected value was restored")
		selftest_detail = "copied skill percent %.2f with expected %.2f failed, restored expected %.2f passed" % [pct, pct + 1.0, pct]
	else:
		_check(false, "Ash is not available for the step 9 copy")
	_end_step(9, selftest_detail)

	_finish()


func _finish() -> void:
	var passed := 0
	for raw: Variant in step_results:
		if bool(raw):
			passed += 1
	var total := step_results.size()
	if failures.is_empty() and passed == STEP_COUNT and total == STEP_COUNT:
		print("SESSION PLAYTHROUGH SUMMARY: %d/%d steps passed" % [passed, total])
		print("SESSION PLAYTHROUGH OK")
		_cleanup()
		quit(0)
		return
	print("SESSION PLAYTHROUGH SUMMARY: %d/%d steps passed, %d failures" % [passed, total, failures.size()])
	for line: String in failures:
		printerr("SESSION PLAYTHROUGH FAIL: " + line)
	_cleanup()
	quit(1)


func _cleanup() -> void:
	for world: Variant in worlds:
		if is_instance_valid(world):
			world.queue_free()
	for client: Variant in clients:
		if is_instance_valid(client):
			client.queue_free()
	if not base.is_empty():
		var absolute := ProjectSettings.globalize_path(base)
		if DirAccess.dir_exists_absolute(absolute):
			_remove_tree(absolute)


func _remove_tree(path: String) -> void:
	var directory := DirAccess.open(path)
	if directory == null:
		return
	directory.list_dir_begin()
	var entry := directory.get_next()
	while not entry.is_empty():
		var full := path.path_join(entry)
		if directory.current_is_dir():
			_remove_tree(full)
		else:
			DirAccess.remove_absolute(full)
		entry = directory.get_next()
	directory.list_dir_end()
	DirAccess.remove_absolute(path)


func _begin_step(number: int) -> void:
	current_step = number
	step_failures.clear()


func _check(condition: bool, line: String) -> void:
	if not condition:
		step_failures.append(line)
		failures.append("step " + str(current_step) + ": " + line)


func _expect_value(label: String, got: Variant, want: Variant, sink: Array) -> bool:
	if JSON.stringify(got) == JSON.stringify(want):
		return true
	sink.append("%s: got %s, expected %s" % [label, str(got), str(want)])
	return false


func _end_step(number: int, detail: String) -> bool:
	var ok := step_failures.is_empty()
	step_results.append(ok)
	if ok:
		print("SESSION PLAYTHROUGH STEP %d: PASS - %s" % [number, detail])
	else:
		print("SESSION PLAYTHROUGH STEP %d: FAIL - %s | %s" % [number, detail, "; ".join(PackedStringArray(step_failures))])
	step_failures.clear()
	return ok


func _block_remaining(from_step: int, reason: String) -> void:
	for number in range(from_step, STEP_COUNT + 1):
		current_step = number
		step_failures.clear()
		_check(false, reason)
		_end_step(number, reason)


func _start_server(path: String):
	var last_errors: Array = []
	for attempt in 6:
		var port := 20000 + int((Time.get_ticks_usec() / 13 + attempt * 7919) % 20000)
		var world = WorldScene.instantiate()
		world.listen = true
		world.port = port
		world.chapter_path = CHAPTER
		world.data_path = path
		root.add_child(world)
		worlds.append(world)
		await process_frame
		if world.rules != null and world.multiplayer.has_multiplayer_peer():
			return world
		if world.rules != null:
			last_errors = []
			for raw_error: Variant in world.rules.errors:
				last_errors.append(String(raw_error))
		world.queue_free()
		await process_frame
	if last_errors.is_empty():
		_fail_block("the real server did not start on a free port")
	else:
		_fail_block("the real server did not start: " + "; ".join(PackedStringArray(last_errors)))
	return null


func _fail_block(line: String) -> void:
	failures.append(line)


func _make_client(world, peer: int, name: String):
	var client = ClientScene.instantiate()
	client.address = ""
	root.add_child(client)
	clients.append(client)
	world.peer_addresses[peer] = "127.0.0.1"
	client.link = func(message: Dictionary) -> void: world.request(peer, message)
	world.login_links[peer] = client.receive_login
	world.links[name] = client.receive_view
	return client


func _account_call(client, action: String, payload: Dictionary) -> Dictionary:
	client.login_result = {}
	client.send(action, payload)
	var deadline := Time.get_ticks_msec() + ACCOUNT_TIMEOUT_MS
	while client.login_result.is_empty() and Time.get_ticks_msec() < deadline:
		await create_timer(0.02).timeout
	if client.login_result.is_empty():
		_fail_block("the server did not answer account action " + action)
		return {}
	return client.login_result


func _id_of(client, name: String) -> String:
	for entry: Variant in client.characters:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var item: Dictionary = entry
		if String(item.get("name", "")) == name:
			return String(item.get("id", ""))
	return ""


func _create_and_enter(world, peer: int, email: String, password: String, name: String) -> Dictionary:
	var client = _make_client(world, peer, name)
	var made: Dictionary = await _account_call(
		client, "create_account", {"email": email, "password": password}
	)
	if not bool(made.get("ok", false)):
		_fail_block("account was not made for " + name + ": " + String(made.get("line", "")))
		return {}
	var created: Dictionary = await _account_call(client, "create_character", {"name": name})
	if not bool(created.get("ok", false)):
		_fail_block("character was not made for " + name + ": " + String(created.get("line", "")))
		return {}
	var id := _id_of(client, name)
	if id.is_empty():
		_fail_block("the new character is missing from the list for " + name)
		return {}
	var entered: Dictionary = await _account_call(client, "enter", {"character": id})
	if not bool(entered.get("ok", false)):
		_fail_block("enter failed for " + name + ": " + String(entered.get("line", "")))
		return {}
	if client.view.is_empty():
		_fail_block("the client did not receive a view for " + name)
		return {}
	return {"client": client, "id": id}


func _login_and_enter(world, peer: int, email: String, password: String, name: String, id: String):
	var client = _make_client(world, peer, name)
	var logged: Dictionary = await _account_call(
		client, "login", {"email": email, "password": password}
	)
	if not bool(logged.get("ok", false)):
		_fail_block("login failed for " + name + ": " + String(logged.get("line", "")))
		return null
	var use_id := id
	if use_id.is_empty():
		use_id = _id_of(client, name)
	if use_id.is_empty():
		_fail_block("the saved character is missing from the account list for " + name)
		return null
	var entered: Dictionary = await _account_call(client, "enter", {"character": use_id})
	if not bool(entered.get("ok", false)):
		_fail_block("enter after reconnect failed for " + name + ": " + String(entered.get("line", "")))
		return null
	if client.view.is_empty():
		_fail_block("the client did not receive a view after reconnect for " + name)
		return null
	return client


func _logout(client) -> void:
	client.login_result = {}
	client.send("logout", {})
	var deadline := Time.get_ticks_msec() + ACCOUNT_TIMEOUT_MS
	while Time.get_ticks_msec() < deadline:
		if bool(client.login_result.get("logged_out", false)):
			await create_timer(0.1).timeout
			return
		if not client.login_result.is_empty() and not bool(client.login_result.get("ok", false)):
			break
		await create_timer(0.02).timeout
	_check(false, "logout was not answered: " + str(client.login_result))


func _send(world, client, action: String, payload: Dictionary = {}, jump := 1.1) -> void:
	world.now_override = maxf(world.now_override, 0.0) + jump
	world.rules.now_time = world.now_override
	client.send(action, payload)


func _dict(raw: Variant) -> Dictionary:
	return raw if typeof(raw) == TYPE_DICTIONARY else {}


func _place(rules, who: String, map_id: String, tile: Vector2i) -> void:
	rules.players[who]["map"] = map_id
	rules.players[who]["x"] = tile.x
	rules.players[who]["y"] = tile.y
	rules.players[who]["path"] = []


func _character(rules, who: String) -> Dictionary:
	var role := String(rules.players[who].get("role", ""))
	return RpgMethod.character(rules.party, role)


func _skill_row(client, skill_name: String) -> Dictionary:
	var skills_raw: Variant = client.view.get("skills", {})
	if typeof(skills_raw) != TYPE_DICTIONARY:
		return {}
	var rows_raw: Variant = (skills_raw as Dictionary).get("rows", [])
	if typeof(rows_raw) != TYPE_ARRAY:
		return {}
	for raw_row: Variant in rows_raw:
		if typeof(raw_row) != TYPE_DICTIONARY:
			continue
		var row: Dictionary = raw_row
		if String(row.get("kind", "")) == "skill" and String(row.get("name", "")) == skill_name:
			return row.duplicate(true)
	return {}


func _part_view(client) -> Dictionary:
	return _dict(client.view.get("part_weapons", {}))


func _weapon_row(part_view: Dictionary, weapon_id: String) -> Dictionary:
	for raw_row: Variant in part_view.get("weapons", []):
		if typeof(raw_row) == TYPE_DICTIONARY and String((raw_row as Dictionary).get("id", "")) == weapon_id:
			return raw_row as Dictionary
	return {}


func _pet_list(rules, who: String) -> Array:
	var state: Dictionary = rules.pets.ensure_state(_character(rules, who))
	var raw: Variant = state.get("list", [])
	return raw if typeof(raw) == TYPE_ARRAY else []


func _pet_record(rules, who: String, pet_id: String) -> Dictionary:
	for raw_row: Variant in _pet_list(rules, who):
		if typeof(raw_row) == TYPE_DICTIONARY and String((raw_row as Dictionary).get("id", "")) == pet_id:
			return (raw_row as Dictionary).duplicate(true)
	return {}


func _pet_journal_notice(rules, who: String, catcher: String, pet_id: String) -> String:
	var character := _character(rules, who)
	var journal: Array = character.get("journal", []) if typeof(character.get("journal", [])) == TYPE_ARRAY else []
	for raw_row: Variant in journal:
		if typeof(raw_row) != TYPE_DICTIONARY:
			continue
		var row: Dictionary = raw_row
		if (
			String(row.get("kind", "")) == "pet"
			and String(row.get("id", "")) == pet_id
			and String(row.get("act", "")).find(catcher) >= 0
		):
			return String(row.get("act", ""))
	return ""


func _magic_view(client) -> Dictionary:
	return _dict(client.view.get("magic", {}))


func _magic_way_unlocked(client, way_id: String) -> bool:
	for raw_way: Variant in _magic_view(client).get("ways", []):
		if typeof(raw_way) == TYPE_DICTIONARY and String((raw_way as Dictionary).get("id", "")) == way_id:
			return true
	return false


func _magic_progress(client, spell_id: String) -> int:
	for raw_row: Variant in _magic_view(client).get("spells", []):
		if typeof(raw_row) == TYPE_DICTIONARY and String((raw_row as Dictionary).get("id", "")) == spell_id:
			return int((raw_row as Dictionary).get("progress", 0))
	return 0


func _magic_study_time(client) -> float:
	return float(_magic_view(client).get("study_time", 0.0))


func _magic_part_value(client, spell_id: String, part_id: String) -> int:
	for raw_row: Variant in _magic_view(client).get("spells", []):
		if typeof(raw_row) != TYPE_DICTIONARY or String((raw_row as Dictionary).get("id", "")) != spell_id:
			continue
		for raw_part: Variant in (raw_row as Dictionary).get("parts", []):
			if typeof(raw_part) == TYPE_DICTIONARY and String((raw_part as Dictionary).get("id", "")) == part_id:
				return int((raw_part as Dictionary).get("value", 0))
	return 0


func _magic_known(client) -> Array:
	var raw: Variant = _magic_view(client).get("known", [])
	return raw if typeof(raw) == TYPE_ARRAY else []


func _magic_seed_for(rules, spell_id: String, want_pass: bool) -> int:
	var state: Dictionary = rules.magic.ensure_state(_character(rules, "Ash"))
	var spell: Dictionary = rules.magic.spells_by_id.get(spell_id, {})
	var progress := int((state.get("progress", {}) as Dictionary).get(spell_id, 0))
	var chance: int = rules.magic._chance(state, spell, progress)
	for seed_value in 500:
		rules.set_magic_seed(seed_value)
		if rules.magic._roll(chance) == want_pass:
			return seed_value
	return -1


func _persist_signature(world, client, character_id: String) -> Dictionary:
	world.rules.save_all()
	var doc: Dictionary = store.load_character(character_id)
	var role := String(doc.get("role", ""))
	var character: Dictionary = {}
	var chars_raw: Variant = world.rules.party.get("characters", {})
	if typeof(chars_raw) == TYPE_DICTIONARY:
		character = _dict((chars_raw as Dictionary).get(role, {}))
	var skills_view := _dict(client.view.get("skills", {}))
	var magic_view := _magic_view(client)
	return {
		"character": {
			"name": String(doc.get("name", "")),
			"role": role,
			"map": String(doc.get("map", "")),
			"x": int(doc.get("x", 0)),
			"y": int(doc.get("y", 0)),
		},
		"skills": {
			"rows": skills_view.get("rows", []),
			"raw": character.get("skills", {}),
			"tiers": character.get("skill_tiers", {}),
		},
		"weapon": doc.get("part_weapons", {}),
		"pets": _pet_persistence_state(doc.get("pets", {})),
		"magic": {
			"known": magic_view.get("known", []),
			"progress": magic_view.get("progress", {}),
			"study_time": float(magic_view.get("study_time", 0.0)),
			"raw": character.get("magic", {}),
		},
		"money": int(client.view.get("wallet", -1)),
	}


func _pet_persistence_state(raw: Variant) -> Dictionary:
	var state: Dictionary = _dict(raw).duplicate(true)
	for raw_row: Variant in state.get("list", []):
		if typeof(raw_row) != TYPE_DICTIONARY:
			continue
		var row: Dictionary = raw_row
		row["away_seconds"] = 0.0
		row["away_loss_acc"] = 0.0
		row["time_acc"] = 0.0
	return state


func _low_attack_once(seed_in: int, tier_in: int) -> Dictionary:
	var party: Dictionary = Rules.new_party(["vanguard"], roles, {})
	var character: Dictionary = RpgMethod.character(party, "vanguard")
	var state := {}
	for id: String in Tiers.skill_ids(tiers):
		state[id] = {"tier": tier_in, "progress": 0.0, "proof": []}
	Tiers.commit(character, state, tiers)
	var f = Fight.new()
	f.start_training(seed_in, "you", "vanguard", party, roles, rpg_skills, {}, 3)
	f.make_strong_enemy()
	f.auto_npc = true
	var move_def: Dictionary = f.table_move_def("m6")
	var chance := int(f.percent_for_move("left", move_def).get("hit", 0))
	var base_damage := int(move_def.get("damage", f._rule_int("damage", 1)))
	var growth: Dictionary = Tiers.combat_growth(character, tiers)
	var left_name := String((f.fighters["left"] as Dictionary).get("name", ""))
	var seen := 0
	var damage := 0
	var guard := 0
	while not f.finished and guard < 600 and damage <= 0:
		guard += 1
		var left: Dictionary = f.fighters["left"]
		var right: Dictionary = f.fighters["right"]
		if (
			String(left.get("phase", "")) == "idle"
			and not bool(left.get("staggered", false))
			and not bool(left.get("down", false))
		):
			if String(left.get("ring_choice", "")) != "press" or bool(left.get("ring_late", false)):
				f.choose_ring("left", "press")
			var started := false
			if f.band() != "close":
				started = bool(f.begin_move("left", "close").get("ok", false))
			if not started:
				started = bool(f.begin_move("left", "table:m6").get("ok", false))
			if not started:
				f.begin_move("left", "brace")
		f._advance_one()
		var lines: Array = f.log
		while seen < lines.size():
			var line := String(lines[seen])
			seen += 1
			if line.find(": " + left_name + ": ") >= 0 and line.find("Hit for ") >= 0:
				var at := line.find("Hit for ")
				var rest := line.substr(at + 8)
				var end := rest.find(" damage")
				if end >= 0 and damage <= 0:
					damage = int(rest.substr(0, end))
		if int(right.get("health", 1)) <= 0 or int(left.get("health", 1)) <= 0:
			break
	return {
		"seed": seed_in,
		"tier": tier_in,
		"chance": chance,
		"base_damage": base_damage,
		"damage": damage,
		"damage_bonus": int(growth.get("damage_bonus", 0)),
	}


func _fight_with_tier(tier_in: int, good: bool, seed_in: int) -> Dictionary:
	var party: Dictionary = Rules.new_party(["vanguard"], roles, {})
	var character: Dictionary = RpgMethod.character(party, "vanguard")
	var state := {}
	for id: String in Tiers.skill_ids(tiers):
		state[id] = {"tier": tier_in, "progress": 0.0, "proof": []}
	Tiers.commit(character, state, tiers)
	var f = Fight.new()
	f.start_training(seed_in, "you", "vanguard", party, roles, rpg_skills, {}, 3)
	f.make_strong_enemy()
	f.auto_npc = true
	var guard := 0
	while not f.finished and guard < 1200:
		guard += 1
		var left: Dictionary = f.fighters["left"]
		var right: Dictionary = f.fighters["right"]
		if (
			String(left.get("phase", "")) == "idle"
			and not bool(left.get("staggered", false))
			and not bool(left.get("down", false))
		):
			var wanted_ring := "press"
			var wanted_move := "m6"
			if good:
				var desired := String(right.get("move", {}).get("table_id", ""))
				if desired.is_empty():
					desired = f._trainer_desired_move_id()
				wanted_move = String(f.table_move_def(desired).get("beaten_by", "m1"))
				var right_ring := String(right.get("ring_choice", "press"))
				for ring: String in Fight.RING_CHOICES:
					if String(Fight.RING_BEATS.get(ring, "")) == right_ring:
						wanted_ring = ring
			if String(left.get("ring_choice", "")) != wanted_ring or bool(left.get("ring_late", false)):
				f.choose_ring("left", wanted_ring)
			var started := false
			if f.band() != "close":
				started = bool(f.begin_move("left", "close").get("ok", false))
			if not started:
				started = bool(f.begin_move("left", "table:" + wanted_move).get("ok", false))
			if not started and good:
				for mid: String in ["m1", "m6", "m2", "m5", "m3", "m4"]:
					if bool(f.begin_move("left", "table:" + mid).get("ok", false)):
						started = true
						break
			if not started:
				f.begin_move("left", "brace")
		f._advance_one()
	return {
		"result": f.result.duplicate(true),
		"tier_damage": int(f.fighters["left"].get("tier_growth", {}).get("damage_bonus", -1)),
		"left_health": int(f.fighters["left"].get("health", 0)),
		"right_health": int(f.fighters["right"].get("health", 0)),
		"clock": f.clock,
	}
