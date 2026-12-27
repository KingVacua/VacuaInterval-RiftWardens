# gdlint: disable=max-file-lines
extends SceneTree
## Headless check of the tile town: palette, map, depth order, light, walking,
## server positions, players, the chapter and a door.
##
##   godot --headless --path game --script res://tests/world_check.gd
##
## Prints "WORLD OK" and exits 0, or lists the failures and exits 1.

const WorldRules := preload("res://server/world_rules.gd")
const StoreScript := preload("res://server/store.gd")
const NetScript := preload("res://server/net.gd")
const WorldEnv := preload("res://server/world_env.gd")
const WorldPeople := preload("res://server/world_people.gd")
const WorldRoutine := preload("res://server/world_routine.gd")
const WorldLife := preload("res://server/world_life.gd")
const WorldTalk := preload("res://server/world_talk.gd")
const WorldTrade := preload("res://server/world_trade.gd")
const WorldBank := preload("res://server/world_bank.gd")
const WorldWork := preload("res://server/world_work.gd")
const WorldRest := preload("res://server/world_rest.gd")
const WorldSkills := preload("res://server/world_skills.gd")
const WorldDiscoveries := preload("res://server/world_discoveries.gd")
const WorldGround := preload("res://server/world_ground.gd")
const WorldShop := preload("res://server/world_shop.gd")
const WorldEvents := preload("res://server/world_events.gd")
const WorldInteractives := preload("res://server/world_interactives.gd")
const WeaponSelfTest := preload("res://tests/weapon_selftest.gd")
const WeaponPanelSelfTest := preload("res://tests/weapon_panel_selftest.gd")
const PetSelfTest := preload("res://tests/pet_selftest.gd")
const PetPanelSelfTest := preload("res://tests/pet_panel_selftest.gd")
const MagicPanelSelfTest := preload("res://tests/magic_panel_selftest.gd")
const SkillCaps := preload("res://server/skill_caps.gd")
const RpgSkills := preload("res://rpg/skills.gd")
const RpgMethod := preload("res://rpg/method.gd")
const Rules := preload("res://rpg/rules.gd")
const Progress := preload("res://progress/skills.gd")
const Discoveries := preload("res://progress/discoveries.gd")
const ClientScene := preload("res://server/client.tscn")
const Fight := preload("res://fight/fight.gd")
const Palette := preload("res://world/palette.gd")
const MapLoader := preload("res://world/map.gd")
const Light := preload("res://world/light.gd")
const PathFinder := preload("res://world/path.gd")
const TownScene := preload("res://world/town.tscn")
const TownViewScene := preload("res://world/town_view.tscn")
const TownViewScript := preload("res://world/town_view.gd")
const ControlsSelfTest := preload("res://controls/controls_selftest.gd")
const ControlsScript := preload("res://controls/controls.gd")
const OptionsSelfTest := preload("res://controls/options_selftest.gd")
const World3DSelfTest := preload("res://tests/world3d_selftest.gd")
const TrainingSelfTest := preload("res://tests/training_selftest.gd")
const CHAPTER := "res://chapters/chapter_01.json"
const TOWN := "res://world/maps/town.txt"
const WILD := "res://world/maps/wild.txt"

var failures: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	ControlsSelfTest.run(root, Callable(self, "_fail"))
	await OptionsSelfTest.run(root, Callable(self, "_fail"))
	_test_the_palette_loads_and_holds_every_name()
	_test_a_map_loads_with_its_size()
	_test_an_unknown_tile_is_reported_once_and_drawn_as_void()
	_test_map_depth_fields_and_missing_height_refused()
	_test_the_town_shows_every_thing_it_must()
	_test_depth_order()
	_test_the_light_layer_finds_the_lamps()
	_test_a_path_walks_around_a_wall()
	_test_a_path_to_a_blocked_tile_is_refused()
	_test_the_server_refuses_a_teleport()
	_test_two_clients_see_each_other_move()
	_test_the_world_clock_moves_at_its_rate_and_wraps()
	_test_the_weather_changes_only_at_its_hours()
	_test_the_map_draws_from_the_hour_and_the_weather()
	_test_the_server_refuses_a_client_clock()
	_test_townspeople_start_at_their_planned_places()
	_test_townspeople_walk_on_walkable_tiles_and_arrive()
	_test_the_client_draws_only_server_townspeople()
	_test_the_server_refuses_client_townsperson_moves()
	_test_the_market_opens_and_closes_at_its_hours()
	_test_the_shop_restocks_exactly_at_its_hours()
	_test_the_crowd_grows_while_the_market_is_open()
	_test_night_keeps_two_out_and_sends_the_rest_to_rest()
	_test_the_client_draws_town_life_from_the_server_state()
	_test_the_server_refuses_client_town_life_changes()
	_test_speech_reaches_only_nearby_players()
	_test_bad_speech_is_refused()
	_test_who_lists_only_nearby_character_names()
	_test_the_board_is_owner_only_and_reads_in_order()
	_test_the_board_clears_at_its_hour()
	_test_trade_full_accept_moves_exactly()
	_test_trade_decline_and_change_need_second_accept()
	_test_trade_refusals_and_unheld_items()
	_test_trade_blocks_on_drop_and_use()
	_test_trade_blocks_on_leave_walk_and_timeout()
	_test_trade_totals_never_change()
	_test_trade_coins_and_preview()
	_test_trade_coin_and_stack_refusals()
	_test_trade_wrong_side_and_changed_state()
	_test_trade_refuses_double_apply_and_same_item()
	_test_trade_refuses_changed_side_after_accept()
	_test_trade_refuses_dead_jailed_and_writes_log()
	_test_bank_tile_is_free_near_centre_and_reachable()
	_test_bank_deposit_list_withdraw_and_refusals()
	_test_bank_separate_from_trade_fight_and_other_players()
	_test_work_tile_is_free_near_shop_and_reachable()
	_test_work_raises_skill_and_refuses()
	_test_work_cap_and_claims()
	_test_ground_drop_take_merge_and_view()
	_test_ground_refusals_limits_and_bank()
	_test_ground_fight_totals_and_second_player()
	_test_client_view_shows_ground_piles()
	_test_service_tile_constants_match_server()
	_test_service_markers_and_hints()
	_test_rest_tile_is_free_near_market_and_home()
	_test_rest_full_recovery_by_ticks_and_no_skill_gain()
	_test_rest_interrupts_block_tick_gain()
	_test_rest_refusals_change_nothing_and_wild_fails()
	_test_resting_player_can_be_challenged()
	_test_skills_new_character_and_matching_output()
	_test_skills_after_two_uses_and_other_players()
	_test_skills_cap_line_hourly_and_daily_reset()
	_test_skills_wild_rest_and_fight_block()
	_test_wild_map_has_path_and_gates()
	_test_area_exits_move_both_ways()
	_test_area_exit_refusals_and_bounds()
	_test_area_save_restore_relog_and_restart()
	_test_area_wild_safe_creatures_and_crowd_limit()
	_test_areas_malformed_config_refuses_start()
	_test_areas_config_contract_and_view()
	_test_gate_moves_out_and_back_with_lines()
	_test_gate_refusals_change_nothing()
	_test_fight_ends_before_gate_move()
	_test_town_services_refused_on_wild()
	_test_players_on_different_maps_are_isolated()
	_test_ground_piles_stay_on_their_own_map()
	_test_client_view_loads_named_map_and_draws_gates()
	_test_wild_creature_spawn_respawn_and_view()
	_test_wild_creature_win_drop_and_skills()
	_test_wild_creature_loss_and_refusals()
	_test_second_wild_creature_end_to_end()
	_test_wild_creature_gate_isolation_and_client()
	_test_discoveries_config_rewards_and_placeholders()
	_test_discoveries_record_view_and_isolation()
	_test_shop_config_prices_and_view()
	_test_shopkeeper_greeting_and_list()
	_test_shop_count_and_refusals()
	_test_shop_buy_sell_limits_refusals_and_grant()
	_test_shop_client_commands_and_isolation()
	_test_shop_client_panel_and_hint()
	_test_shop_hardening_server_owned_and_bounds()
	_test_shop_hardening_refusals_and_last_item()
	_test_shop_hardening_config_and_validation()
	_test_shop_restock_on_read_and_clock()
	_test_shop_restock_caps_at_table_max()
	_test_shop_restock_saves_only_on_change()
	_test_shop_restock_buy_save_reload()
	_test_shop_restock_refusal_lines()
	_test_shop_restock_edge_cap()
	_test_shop_restock_edge_periods()
	_test_shop_restock_edge_backwards_clock()
	_test_shop_restock_edge_half_state_restart()
	_test_shop_restock_edge_buy_restock_tick()
	_test_shop_restock_edge_zero_coin_no_stock()
	_test_shop_restock_announces_near_only()
	_test_shop_restock_view_clock_drift()
	_test_shop_restock_wait_at_cap()
	_test_shop_restock_wait_below_cap()
	_test_shop_restock_wait_without_row()
	_test_grant_log_records_grants_only()
	_test_grant_log_rotation_and_privacy()
	_test_events_config_and_contract_drift()
	_test_event_active_inside_outside_and_view()
	_test_event_rollover_one_off_and_boundaries()
	_test_event_overlapping_effects_apply()
	_test_event_restart_mid_event_restores_clock_state()
	_test_event_announcements_use_chat_path()
	_test_event_malformed_config_refuses_start()
	_test_interactives_config_and_contract_drift()
	_test_interactives_reach_refusals_and_view()
	_test_interactives_chest_once_relog_and_restart()
	_test_interactives_open_close_lever_and_light()
	_test_interactives_rest_bonus_and_busy()
	_test_interactives_malformed_config_refuses_start()
	_test_interactives_client_command_and_panel()
	_test_hardening_audit()
	_test_command_hardening_identity_and_amounts()
	_test_command_hardening_text_and_identity()
	_test_command_hardening_refusals_change_nothing()
	_test_command_hardening_privacy()
	_test_command_hardening_races()
	_test_p4_movement_refusals()
	_test_p4_same_tick_races()
	_test_p4_event_persistence_and_boundary()
	_test_p4_malformed_config_single_line()
	_test_p4_no_state_leaks()
	_test_p4_view_contract_drift()
	_test_p5_bad_routine_data_refuses_start()
	_test_p5_open_hours_and_closed_places()
	_test_p5_walking_safe_late_and_doorway()
	_test_p5_save_load_mid_walk_and_backup()
	_test_p5_event_window_restart_mid_routine()
	_test_p5_contract_and_network_shape()
	_test_p8_events_schedule_and_new_place()
	_test_p8_new_place_walk_reachable()
	_test_p8_join_once_restart_and_corrupt_state()
	_test_p8_unknown_event_kind_rejected()
	_test_p8_client_key_button_and_contract()
	_test_p9_party_invite_accept_expiry_and_refusals()
	_test_p9_party_full_and_already_in_party_refusals()
	_test_p9_party_leave_kick_and_handover()
	_test_p9_party_view_own_only()
	_test_p9_party_state_restart_and_corrupt()
	_test_p9_party_creature_fight_two_and_four()
	_test_p9_party_member_drop_out_of_reach_and_leave()
	_test_p9_party_client_docs_and_contract()
	_test_players_are_drawn_from_the_palette()
	_test_the_beat_still_happens()
	_test_a_door_names_itself()
	await _test_solo_play_is_unchanged()
	await WeaponSelfTest.run(root, Callable(self, "_fail"))
	await WeaponPanelSelfTest.run(root, Callable(self, "_fail"))
	await PetSelfTest.run(root, Callable(self, "_fail"))
	await PetPanelSelfTest.run(root, Callable(self, "_fail"))
	await TrainingSelfTest.run(root, Callable(self, "_fail"))
	await World3DSelfTest.run(root, Callable(self, "_fail"))
	if failures.is_empty():
		print("WORLD OK")
		quit(0)
		return
	for failure: String in failures:
		printerr("WORLD FAIL: " + failure)
	quit(1)


func _fail(line: String) -> void:
	failures.append(line)


func _rules():
	var rules = WorldRules.new()
	if not rules.start(CHAPTER):
		_fail("the world rules did not start: " + str(rules.errors))
	return rules


func _test_the_palette_loads_and_holds_every_name() -> void:
	var palette = Palette.new()
	if not palette.load_file():
		_fail("the palette does not load: " + str(palette.errors))
	if not palette.missing().is_empty():
		_fail("the palette is missing: " + str(palette.missing()))
	for name: String in Palette.REQUIRED:
		if not palette.has(name):
			_fail("the palette has no " + name)
	# No colour is written in code. Only the palette module names a Color.
	for path: String in ["res://world/town_view.gd", "res://world/town.gd", "res://world/light.gd"]:
		if FileAccess.get_file_as_string(path).find("Color(") >= 0:
			_fail("a colour is written in " + path)


func _test_a_map_loads_with_its_size() -> void:
	var map = MapLoader.new()
	if not map.load_file(TOWN):
		_fail("the town map does not load: " + str(map.errors))
	if map.width != 40 or map.height != 30:
		_fail("the town is not 40 by 30: " + str(map.width) + " by " + str(map.height))
	if map.name != "town":
		_fail("the town map has no name")
	if map.time != "day":
		_fail("the town map names no time of day: " + map.time)


func _test_an_unknown_tile_is_reported_once_and_drawn_as_void() -> void:
	var map = MapLoader.new()
	if map.load_file("res://tests/fixtures/map_unknown.txt"):
		_fail("the map with an unknown tile loaded clean")
	if map.errors.size() != 1:
		_fail("an unknown tile is not reported once: " + str(map.errors))
	elif String(map.errors[0]).find("Z") < 0:
		_fail("the report does not name the unknown tile: " + String(map.errors[0]))
	if map.tile_at(1, 0) != "void" or map.tile_at(1, 1) != "void":
		_fail("an unknown tile is not drawn as void")
	if map.tile_at(0, 0) != "ground":
		_fail("a known tile next to an unknown one was changed")


func _test_map_depth_fields_and_missing_height_refused() -> void:
	var map = MapLoader.new()
	if not map.load_file(TOWN):
		_fail("the town map with depth fields did not load: " + str(map.errors))
		return
	for tile_name: String in ["wall", "wall_top", "roof", "tree"]:
		if not map.tile_heights.has(tile_name) or int(map.tile_heights.get(tile_name, 0)) <= 0:
			_fail("the town map has no positive height field for " + tile_name)
	if map.count("roof") == 0 or map.count("tree") == 0:
		_fail("the town map has no roof or tree tile")
	var expected_occluders := map.count("wall") + map.count("wall_top") + map.count("roof") + map.count("tree")
	if map.occluders.size() != expected_occluders:
		_fail("the town occluders do not match the tall tiles: " + str(map.occluders.size()) + " vs " + str(expected_occluders))
	for raw: Variant in map.occluders:
		var entry: Dictionary = raw
		var x := int(entry.get("x", -1))
		var y := int(entry.get("y", -1))
		var tile_name: String = map.tile_at(x, y)
		if not ["wall", "wall_top", "roof", "tree"].has(tile_name):
			_fail("a town occluder does not stand on a tall tile: " + str(entry))
		if int(entry.get("height", 0)) <= 0:
			_fail("a town occluder has no height: " + str(entry))
		if int(entry.get("height", 0)) != int(map.tile_heights.get(tile_name, -1)):
			_fail("a town occluder height does not match its tile field: " + str(entry))
	var cases := [["wall", "#"], ["roof", "R"], ["tree", "T"]]
	for raw_case: Variant in cases:
		var case: Array = raw_case
		var tile_name := String(case[0])
		var ch := String(case[1])
		var path := _write_temp_events(
			"# name: bad\n# legend: . ground\n# legend: " + ch + " " + tile_name + "\n# map\n." + ch + "\n..\n"
		)
		var loader = MapLoader.new()
		if loader.load_file(path):
			_fail("a map with a tall " + tile_name + " and no height loaded clean")
		else:
			var joined := " ".join(PackedStringArray(loader.errors))
			if joined.find(tile_name) < 0 or joined.find("height") < 0:
				_fail("the missing height error for " + tile_name + " is not clear: " + joined)
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var good_path := _write_temp_events(
		"# name: depot\n# legend: . ground\n# legend: # wall\n# legend: R roof\n# legend: T tree\n# height: wall 2\n# height: roof 2\n# height: tree 3\n# map\n.#RT\n....\n"
	)
	var good = MapLoader.new()
	if not good.load_file(good_path):
		_fail("a map with wall, roof and tree heights did not load: " + str(good.errors))
	elif good.occluders.size() != 3:
		_fail("a map with three tall tiles made " + str(good.occluders.size()) + " occluders")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(good_path))


func _test_the_town_shows_every_thing_it_must() -> void:
	var map = MapLoader.new()
	map.load_file(TOWN)
	for tile: String in [
		"road",
		"pavement",
		"wall",
		"wall_top",
		"door",
		"window",
		"lamp",
		"car",
		"bench",
		"bin",
		"fence",
		"grass",
		"sign",
		"water",
	]:
		if map.count(tile) == 0:
			_fail("the town has no " + tile)
	if map.count("door") != 2:
		_fail("the town does not have one door on each building")
	var tops := 0
	for top: Vector2i in map.tiles_of("wall_top"):
		if map.tile_at(top.x - 1, top.y) != "wall_top":
			tops += 1
	if tops != 2:
		_fail("the town does not have two building tops: " + str(tops))
	for top: Vector2i in map.tiles_of("wall_top"):
		if map.tile_at(top.x, top.y + 1) != "wall":
			_fail("the building top at " + str(top) + " has no front face below it")
	# A pavement next to the road gives the curb edge its line.
	var curb := false
	for tile: Vector2i in map.tiles_of("pavement"):
		if map.tile_at(tile.x, tile.y + 1) == "road":
			curb = true
	if not curb:
		_fail("no pavement touches the road, so there is no curb edge")
	for corner: Vector2i in [Vector2i(0, 0), Vector2i(39, 0), Vector2i(0, 29), Vector2i(39, 29)]:
		if map.tile_at(corner.x, corner.y) != "grass":
			_fail("the edge at " + str(corner) + " is not grass")
	var mark: Vector2i = map.mark
	if mark.x < 0 or not map.walkable(mark.x, mark.y):
		_fail("the marked tile is not a walkable tile")


func _test_depth_order() -> void:
	var behind := {"x": 10, "y": 11, "layer": 2, "who": "behind"}
	var lamp := {"x": 10, "y": 12, "layer": 1, "who": "lamp"}
	var fence := {"x": 11, "y": 12, "layer": 1, "who": "fence"}
	var front := {"x": 10, "y": 13, "layer": 2, "who": "front"}
	var order: Array = MapLoader.draw_order([front, fence, behind, lamp])
	var names: Array = []
	for item: Dictionary in order:
		names.append(String(item["who"]))
	var i_behind := names.find("behind")
	var i_lamp := names.find("lamp")
	var i_fence := names.find("fence")
	var i_front := names.find("front")
	if i_behind >= i_lamp:
		_fail("a character behind a lamp post is drawn over it: " + str(names))
	if i_front <= i_fence:
		_fail("a character in front of a fence is drawn behind it: " + str(names))
	if i_front <= i_lamp:
		_fail("a character in front of a lamp post is drawn behind it: " + str(names))


func _test_the_light_layer_finds_the_lamps() -> void:
	var map = MapLoader.new()
	map.load_file(TOWN)
	var light = Light.new()
	light.scan(map)
	if light.lamps.size() != map.count("lamp") or light.lamps.is_empty():
		_fail("the light layer did not find the lamps: " + str(light.lamps.size()))
	if light.windows.size() != map.count("window") or light.windows.is_empty():
		_fail("the light layer did not find the windows")
	if light.pools().size() != light.lamps.size() + light.windows.size():
		_fail("there is not one pool for each lamp and one glow for each window")
	var day_dark: float = light.darkness()
	var dusk = MapLoader.new()
	if not dusk.load_file("res://tests/fixtures/map_dusk.txt"):
		_fail("the dusk fixture does not load: " + str(dusk.errors))
	var dusk_light = Light.new()
	dusk_light.scan(dusk)
	if dusk_light.time != "dusk":
		_fail("a map cannot name its own time of day: " + dusk_light.time)
	if dusk_light.lamps.size() != 1:
		_fail("the dusk map has no lamp")
	if dusk_light.darkness() <= day_dark:
		_fail("dusk is not darker than day")
	if day_dark <= 0.0:
		_fail("the map outside a lamp pool is not darker at all")


func _test_a_path_walks_around_a_wall() -> void:
	var map = MapLoader.new()
	map.load_file("res://tests/fixtures/map_path.txt")
	var from := Vector2i(1, 1)
	var to := Vector2i(5, 1)
	var route: Array = PathFinder.find(map, from, to)
	if route.is_empty():
		_fail("no path around the wall")
		return
	if route[route.size() - 1] != to:
		_fail("the path does not reach the target: " + str(route))
	for tile: Vector2i in route:
		if not map.walkable(tile.x, tile.y):
			_fail("a step of the path is on a blocked tile: " + str(tile))
	if route.size() != 10:
		_fail("the path around the wall is not the short way: " + str(route.size()))


func _test_a_path_to_a_blocked_tile_is_refused() -> void:
	var map = MapLoader.new()
	map.load_file("res://tests/fixtures/map_path.txt")
	var route: Array = PathFinder.find(map, Vector2i(1, 1), Vector2i(3, 1))
	if not route.is_empty():
		_fail("a path was found to a wall tile")
	var town = MapLoader.new()
	town.load_file(TOWN)
	var from := Vector2i(16, 14)
	for tile: Vector2i in [Vector2i(6, 5), Vector2i(29, 15), Vector2i(10, 18), Vector2i(6, 20)]:
		if not PathFinder.find(town, from, tile).is_empty():
			_fail("a path was found to a blocked tile: " + str(tile))


func _test_the_server_refuses_a_teleport() -> void:
	var rules = _rules()
	rules.join("ann", 1)
	var start: Dictionary = rules.view("ann").get("you", {})
	var sent: Dictionary = rules.handle("ann", "move", {"x": 30, "y": 25}, 1)
	if String(sent.get("ignored", "")) != "the server moves you":
		_fail("a teleport was not refused: " + str(sent.get("ignored", "")))
	for action: String in ["teleport", "position", "set_position"]:
		rules.handle("ann", action, {"x": 30, "y": 25}, 1)
	var after: Dictionary = rules.handle("ann", "walk", {"to": {"x": 6, "y": 5}}, 2)
	if String(after.get("ignored", "")) != "that tile is blocked":
		_fail("the server accepted a walk to a wall: " + str(after.get("ignored", "")))
	var now: Dictionary = rules.view("ann").get("you", {})
	var same_x := int(now.get("x", -1)) == int(start.get("x", -2))
	var same_y := int(now.get("y", -1)) == int(start.get("y", -2))
	if not same_x or not same_y:
		_fail("the claimed position stands: " + str(now) + " was " + str(start))
	rules.handle("ann", "walk", {"to": {"x": 16, "y": 13}}, 3)
	rules.step()
	var walked: Dictionary = rules.view("ann").get("you", {})
	if int(walked.get("x", -1)) != 16 or int(walked.get("y", -1)) != 13:
		_fail("the server did not move the character on a real walk: " + str(walked))


func _test_two_clients_see_each_other_move() -> void:
	var rules = _rules()
	rules.join("ann", 1)
	rules.join("bob", 2)
	if not rules.handle("ann", "walk", {"to": {"x": 16, "y": 13}}, 1).get("changed", false):
		_fail("the server refused a walk to the marked tile")
	rules.step()
	var seen: Array = rules.view("bob").get("players_at", [])
	var ann_at := {}
	for entry: Dictionary in seen:
		if String(entry.get("name", "")) == "ann":
			ann_at = entry
	if int(ann_at.get("x", -1)) != 16 or int(ann_at.get("y", -1)) != 13:
		_fail("bob does not see ann move: " + str(ann_at))
	if not bool(ann_at.get("now", false)):
		_fail("ann stands on the marked tile and is not marked as now")
	var bob_at := {}
	for entry: Dictionary in rules.view("ann").get("players_at", []):
		if String(entry.get("name", "")) == "bob":
			bob_at = entry
	if int(bob_at.get("x", -1)) != 17 or int(bob_at.get("y", -1)) != 14:
		_fail("ann does not see bob in the same map: " + str(bob_at))


func _test_the_world_clock_moves_at_its_rate_and_wraps() -> void:
	var env = WorldEnv.new()
	var start: Dictionary = env.state()
	if int(start.get("day", 0)) != 1 or int(start.get("minute", -1)) != 400:
		_fail("the world clock does not start on day 1 at 6:40: " + str(start))
	if String(start.get("clock", "")) != "day 1, 6:40":
		_fail("the world clock text is wrong: " + String(start.get("clock", "")))
	if WorldEnv.MINUTES_PER_REAL_SECOND != 1.0:
		_fail("the world clock rate is not one game minute per real second")
	if not WorldEnv.WEATHER_STATES.has(String(start.get("weather", ""))):
		_fail("the start weather is not a known state: " + String(start.get("weather", "")))
	env.advance(10.0)
	if env.day != 1 or env.minute != 410:
		_fail("ten real seconds did not move ten game minutes: " + str(env.state()))
	env.advance(0.5)
	if env.minute != 410:
		_fail("half a real second moved the clock before one minute")
	env.advance(0.5)
	if env.minute != 411:
		_fail("the second half did not finish the minute: " + str(env.state()))
	# From 6:51 to the end of the day is 1029 minutes.
	env.advance(1029.0)
	if env.day != 2 or env.minute != 0:
		_fail("the clock did not wrap at the end of the day: " + str(env.state()))
	if String(env.state().get("clock", "")) != "day 2, 0:00":
		_fail("the wrapped clock text is wrong: " + str(env.state()))
	if not env.advance(1.0) or env.minute != 1:
		_fail("the clock stopped after the wrap: " + str(env.state()))


func _test_the_weather_changes_only_at_its_hours() -> void:
	var env = WorldEnv.new()
	var last: String = env.weather
	var changes := 0
	for i in 2880:
		env.advance(1.0)
		if env.weather == last:
			continue
		changes += 1
		var hour_now := int(env.minute) / 60
		if int(env.minute) % 60 != 0 or not WorldEnv.WEATHER_HOURS.has(hour_now):
			_fail("the weather changed away from a set hour: " + str(env.state()))
		last = env.weather
	if changes < 4:
		_fail("the weather did not change at its set hours: " + str(changes))
	var steps: Array = env.steps_for_day(1)
	if steps.size() != WorldEnv.WEATHER_HOURS.size():
		_fail("the weather steps of a day are not one per set hour")
	for index in WorldEnv.WEATHER_HOURS.size():
		var hour_value: int = WorldEnv.WEATHER_HOURS[index]
		if String(steps[index]) != env.weather_for(1, hour_value * 60):
			_fail("the weather step at hour " + str(hour_value) + " is wrong")
	var twin = WorldEnv.new()
	if JSON.stringify(twin.state()) != JSON.stringify(WorldEnv.new().state()):
		_fail("two worlds with the same seed do not start with the same weather")
	var other = WorldEnv.new(WorldEnv.WEATHER_SEED + 1)
	if other.weather == env.weather:
		_fail("the weather seed does not pick the weather state")


func _test_the_map_draws_from_the_hour_and_the_weather() -> void:
	var view_node = TownViewScene.instantiate()
	root.add_child(view_node)
	view_node.set_view(
		{"world": {"day": 1, "minute": 720, "clock": "day 1, 12:00", "weather": "clear"}}
	)
	if not view_node.has_clock or view_node.light.time != "day":
		_fail("the map did not read the server noon hour: " + view_node.light.time)
	if view_node.light.lamps_on():
		_fail("the street lights are on at noon")
	if view_node.light.weather_shade() != 0.0:
		_fail("clear weather has shade")
	var day_dark: float = view_node.light.darkness()
	(
		view_node
		. set_view(
			{
				"world":
				{
					"day": 1,
					"minute": 1320,
					"clock": "day 1, 22:00",
					"weather": "rain",
				}
			}
		)
	)
	if view_node.light.time != "night":
		_fail("the map did not read the server night hour: " + view_node.light.time)
	if view_node.light.darkness() <= day_dark:
		_fail("the night tint is not darker than the day tint")
	if not view_node.light.lamps_on():
		_fail("the street lights are off at night")
	if view_node.weather != "rain" or view_node.light.weather_shade() <= 0.0:
		_fail("rain adds no shade to the map")
	if view_node.clock_line() != "day 1, 22:00, rain":
		_fail("the map clock line is wrong: " + view_node.clock_line())
	(
		view_node
		. set_view(
			{
				"world":
				{
					"day": 1,
					"minute": 720,
					"clock": "day 1, 12:00",
					"weather": "cloud",
				}
			}
		)
	)
	if view_node.light.weather_shade() <= 0.0:
		_fail("clouds add no shade to the map")
	# A view with no clock must show the wait line and invent no hour.
	view_node.awaiting_clock = true
	view_node.set_view({"world": {}})
	if view_node.has_clock:
		_fail("the map accepted a world with no clock")
	if view_node.clock_day != 0 or view_node.clock_minute != 0 or view_node.weather != "":
		_fail("the map invented a time without a server clock")
	if view_node.clock_line() != "Waiting for the world clock from the server.":
		_fail("the map wait line is wrong: " + view_node.clock_line())
	view_node.set_view({"world": {"day": 1, "minute": 1500, "weather": "rain"}})
	if view_node.has_clock:
		_fail("the map accepted a minute outside the day")
	view_node.set_view({"world": {"day": 1, "minute": 400, "weather": "snow"}})
	if view_node.has_clock:
		_fail("the map accepted an unknown weather state")
	view_node.queue_free()


func _test_the_server_refuses_a_client_clock() -> void:
	var rules = _rules()
	rules.join("ann", 1)
	var before := JSON.stringify(rules.env.state())
	for action: String in ["set_time", "set_clock", "set_hour", "set_weather", "weather"]:
		var answer: Dictionary = rules.handle(
			"ann", action, {"day": 9, "minute": 0, "weather": "clear"}, 0
		)
		if String(answer.get("ignored", "")) != "the server owns the time":
			_fail("the server did not refuse " + action + ": " + str(answer.get("ignored", "")))
	if JSON.stringify(rules.env.state()) != before:
		_fail("a client action changed the server clock")
	var seen: Dictionary = rules.view("ann").get("world", {})
	if int(seen.get("day", 0)) != 1 or int(seen.get("minute", -1)) != 400:
		_fail("the regular view does not carry the server clock: " + str(seen))
	if String(seen.get("weather", "")) != rules.env.weather:
		_fail("the regular view does not carry the server weather: " + str(seen))


func _cross_to_hour(rules, hour_value: int) -> void:
	var target := hour_value * 60
	var now := int(rules.env.minute)
	var gap := target - now
	if gap <= 0:
		gap += 1440
	if gap > 1:
		rules.env.advance(float(gap - 1))
		rules.advance_world(1.0)
	else:
		rules.advance_world(float(gap))


func _jump_to_minute(rules, target: int) -> void:
	var now := int(rules.env.minute)
	var gap := target - now
	if gap < 0:
		gap += 1440
	if gap > 0:
		rules.env.advance(float(gap))
		rules.advance_world(0.0)


func _walk_until_settled(rules, map, label: String) -> void:
	var guard := 0
	while guard < 400:
		var anyone_walking := false
		for entry: Dictionary in rules.view("ann").get("townspeople", []):
			if String(entry.get("activity", "")) == WorldPeople.WALKING:
				anyone_walking = true
			var tile := Vector2i(int(entry.get("x", -1)), int(entry.get("y", -1)))
			if not map.walkable(tile.x, tile.y):
				_fail("a townsperson stood on a blocked tile: " + str(tile))
				return
		if not anyone_walking:
			return
		rules.advance_world(WorldPeople.SECONDS_PER_TILE)
		guard += 1
	_fail("the townspeople did not arrive at " + label)


func _assert_people_at(rules, activity: String, _place_key: String = "") -> void:
	var routine = rules.people.routine
	var total := int(rules.env.total_minutes())
	for entry: Dictionary in rules.view("ann").get("townspeople", []):
		var id := String(entry.get("id", ""))
		if String(entry.get("activity", "")) != activity:
			_fail(id + " has activity " + String(entry.get("activity", "")) + " not " + activity)
		var slot: Dictionary = routine.schedule_for(id, total)
		var expected_tile: Vector2i = routine.place_tile(String(slot.get("place", "")))
		var here := Vector2i(int(entry.get("x", -1)), int(entry.get("y", -1)))
		if here != expected_tile:
			_fail(id + " is not at its routine place tile: " + str(here) + " not " + str(expected_tile))


func _assert_people_follow_routine(rules) -> void:
	var routine = rules.people.routine
	var total := int(rules.env.total_minutes())
	var seen: Dictionary = {}
	for entry: Dictionary in rules.view("ann").get("townspeople", []):
		var id := String(entry.get("id", ""))
		var slot: Dictionary = routine.schedule_for(id, total)
		if String(entry.get("activity", "")) != String(slot.get("state", "")):
			_fail(id + " does not have its routine state: " + str(entry) + " " + str(slot))
		var expected_tile: Vector2i = routine.place_tile(String(slot.get("place", "")))
		var here := Vector2i(int(entry.get("x", -1)), int(entry.get("y", -1)))
		if here != expected_tile:
			_fail(id + " is not at its routine tile: " + str(here) + " not " + str(expected_tile))
		if seen.has(here):
			_fail("two townspeople share a tile: " + str(here))
		seen[here] = true


func _test_townspeople_start_at_their_planned_places() -> void:
	var rules = _rules()
	rules.join("ann", 1)
	var map = MapLoader.new()
	map.load_file(TOWN)
	var routine = rules.people.routine
	var people: Array = rules.view("ann").get("townspeople", [])
	if people.size() < 4 or people.size() > 6:
		_fail("the town does not have 4 to 6 townspeople: " + str(people.size()))
	if people.size() != routine.people.size():
		_fail("the view does not carry every routine person")
	if people.size() != WorldPeople.DEFINITIONS.size():
		_fail("the view does not carry every townsperson")
	var total := int(rules.env.total_minutes())
	var ids := {}
	for entry: Dictionary in people:
		var id := String(entry.get("id", ""))
		if id.is_empty() or ids.has(id):
			_fail("a townsperson has no id or repeats one: " + str(entry))
		ids[id] = true
		var slot: Dictionary = routine.schedule_for(id, total)
		if String(entry.get("activity", "")) != String(slot.get("state", "")):
			_fail("a townsperson at 6:40 does not have its routine state: " + str(entry))
		var here := Vector2i(int(entry.get("x", -1)), int(entry.get("y", -1)))
		if not map.walkable(here.x, here.y):
			_fail("a townsperson starts on a blocked tile: " + str(here))
		var expected: Vector2i = routine.place_tile(String(slot.get("place", "")))
		if here != expected:
			_fail("a townsperson is not at its routine 6:40 tile: " + id)
		if not map.walkable(expected.x, expected.y):
			_fail(id + " has a blocked place tile: " + str(expected))
	var defs: Dictionary = {}
	for raw_def: Variant in routine.people:
		var def: Dictionary = raw_def
		defs[String(def["id"])] = def
	for entry: Dictionary in people:
		var id := String(entry.get("id", ""))
		if not defs.has(id):
			_fail("a townsperson is not in the routine file: " + id)
			continue
		var slots: Array = (defs[id] as Dictionary).get("schedule", [])
		for i in slots.size():
			var here_slot: Dictionary = slots[i]
			var next_slot: Dictionary = slots[(i + 1) % slots.size()]
			var from_tile: Vector2i = routine.place_tile(String(here_slot.get("place", "")))
			var to_tile: Vector2i = routine.place_tile(String(next_slot.get("place", "")))
			if from_tile != to_tile and PathFinder.find(map, from_tile, to_tile).is_empty():
				_fail(id + " cannot walk between scheduled places")


func _test_townspeople_walk_on_walkable_tiles_and_arrive() -> void:
	var rules = _rules()
	rules.join("ann", 1)
	var map = rules.map
	# Step the player off the training partner work tile so the routine can run
	# its normal on-time walk to every place.
	rules.players["ann"]["x"] = 18
	rules.players["ann"]["y"] = 15
	_cross_to_hour(rules, 9)
	var walking := 0
	for entry: Dictionary in rules.view("ann").get("townspeople", []):
		if String(entry.get("activity", "")) == WorldPeople.WALKING:
			walking += 1
		var tile := Vector2i(int(entry.get("x", -1)), int(entry.get("y", -1)))
		if not map.walkable(tile.x, tile.y):
			_fail("a townsperson stepped on a blocked tile: " + str(tile))
	if walking == 0:
		_fail("no townsperson started walking when the clock reached 9:00")
	_walk_until_settled(rules, map, "working")
	_assert_people_follow_routine(rules)
	_cross_to_hour(rules, 17)
	_walk_until_settled(rules, map, "home")
	_assert_people_follow_routine(rules)
	_cross_to_hour(rules, 21)
	_walk_until_settled(rules, map, "night")
	_assert_people_follow_routine(rules)
	_assert_night_plan(rules)
	_cross_to_hour(rules, 6)
	_walk_until_settled(rules, map, "home")
	_assert_people_follow_routine(rules)


func _view_with_people(people = null) -> Dictionary:
	var out := {
		"world": {"day": 1, "minute": 400, "clock": "day 1, 6:40", "weather": "clear"},
	}
	if people != null:
		out["townspeople"] = people
	return out


func _test_the_client_draws_only_server_townspeople() -> void:
	var rules = _rules()
	rules.join("ann", 1)
	var sent: Dictionary = rules.view("ann")
	var view_node = TownViewScene.instantiate()
	root.add_child(view_node)
	view_node.set_view(sent)
	var expected: Array = sent.get("townspeople", [])
	if expected.size() < 4 or view_node.townspeople.size() != expected.size():
		_fail(
			"the client did not take the server townspeople: " + str(view_node.townspeople.size())
		)
	else:
		for i in expected.size():
			var from_server: Dictionary = expected[i]
			var drawn: Dictionary = view_node.townspeople[i]
			if String(drawn.get("id", "")) != String(from_server.get("id", "")):
				_fail("a client townsperson id differs from the server")
			if (
				int(drawn.get("x", -1)) != int(from_server.get("x", -2))
				or int(drawn.get("y", -1)) != int(from_server.get("y", -2))
			):
				_fail("a client townsperson tile differs from the server")
			if String(drawn.get("activity", "")) != String(from_server.get("activity", "")):
				_fail("a client townsperson activity differs from the server")
	view_node.set_view(_view_with_people())
	if not view_node.townspeople.is_empty():
		_fail("a client with no townspeople data drew some: " + str(view_node.townspeople))
	view_node.set_view(_view_with_people([{"id": "townsperson 1", "activity": "working"}]))
	if not view_node.townspeople.is_empty():
		_fail("a client invented a tile for a townsperson with no tile")
	view_node.set_view(
		{"world": {"day": 1, "minute": 400, "weather": "clear"}, "townspeople": "bad"}
	)
	if not view_node.townspeople.is_empty():
		_fail("a client accepted a bad townspeople list")
	view_node.queue_free()


func _test_the_server_refuses_client_townsperson_moves() -> void:
	var rules = _rules()
	rules.join("ann", 1)
	var before := JSON.stringify(rules.view("ann").get("townspeople", []))
	for action: String in [
		"move_townsperson", "set_townsperson", "place_townsperson", "set_townspeople"
	]:
		var answer: Dictionary = rules.handle(
			"ann", action, {"id": "townsperson 1", "x": 3, "y": 2, "activity": "working"}, 0
		)
		if String(answer.get("ignored", "")) != "the server moves the townspeople":
			_fail("the server did not refuse " + action + ": " + str(answer.get("ignored", "")))
	if JSON.stringify(rules.view("ann").get("townspeople", [])) != before:
		_fail("a client action moved a townsperson")


func _assert_night_plan(rules) -> void:
	var routine = rules.people.routine
	var total := int(rules.env.total_minutes())
	var out_count := 0
	var rest_count := 0
	for entry: Dictionary in rules.view("ann").get("townspeople", []):
		var id := String(entry.get("id", ""))
		var activity := String(entry.get("activity", ""))
		var here := Vector2i(int(entry.get("x", -1)), int(entry.get("y", -1)))
		var want_out := WorldPeople.NIGHT_OUT_IDS.has(id)
		var slot: Dictionary = routine.schedule_for(id, total)
		if want_out:
			if activity != "working":
				_fail(id + " is not out working at night: " + activity)
			out_count += 1
		else:
			if activity != "resting":
				_fail(id + " is not resting at night: " + activity)
			rest_count += 1
		var place: Vector2i = routine.place_tile(String(slot.get("place", "")))
		if here != place:
			_fail(id + " is not at its night routine tile: " + str(here))
	if out_count != 2:
		_fail("the night keeps " + str(out_count) + " people out, not two")
	if rest_count != routine.people.size() - out_count:
		_fail("the night does not send the rest to rest: " + str(rest_count))
	if int(rules.town_life().get("people_out", -1)) != out_count:
		_fail("the people_out count differs from the night plan: " + str(rules.town_life()))


func _test_the_market_opens_and_closes_at_its_hours() -> void:
	var rules = _rules()
	rules.join("ann", 1)
	var life: Dictionary = rules.view("ann").get("town_life", {})
	if bool(life.get("market_open", true)):
		_fail("the market is open at 6:40: " + str(life))
	if int(life.get("crowd_size", -1)) != 0:
		_fail("the crowd is not empty while the market is closed: " + str(life))
	_jump_to_minute(rules, 8 * 60 + 59)
	life = rules.view("ann").get("town_life", {})
	if bool(life.get("market_open", true)) or int(life.get("crowd_size", -1)) != 0:
		_fail("the market is open before 9:00: " + str(life))
	rules.advance_world(1.0)
	life = rules.view("ann").get("town_life", {})
	if not bool(life.get("market_open", false)):
		_fail("the market did not open at 9:00: " + str(life))
	if int(life.get("crowd_size", 0)) < 1:
		_fail("the crowd did not gather at 9:00: " + str(life))
	_jump_to_minute(rules, 16 * 60 + 59)
	life = rules.view("ann").get("town_life", {})
	if not bool(life.get("market_open", false)):
		_fail("the market closed before 17:00: " + str(life))
	rules.advance_world(1.0)
	life = rules.view("ann").get("town_life", {})
	if bool(life.get("market_open", true)):
		_fail("the market did not close at 17:00: " + str(life))
	if int(life.get("crowd_size", -1)) != 0:
		_fail("the crowd did not leave when the market closed: " + str(life))


func _test_the_shop_restocks_exactly_at_its_hours() -> void:
	var rules = _rules()
	rules.join("ann", 1)
	if WorldLife.RESTOCK_HOURS != [9, 17]:
		_fail("the shop restock hours are not 9 and 17")
	_jump_to_minute(rules, 8 * 60 + 59)
	var before := int(rules.view("ann").get("town_life", {}).get("shop_stock", -1))
	rules.advance_world(1.0)
	var at_nine := int(rules.view("ann").get("town_life", {}).get("shop_stock", -1))
	if at_nine != mini(WorldLife.SHOP_MAX, before + WorldLife.RESTOCK_ADD):
		_fail("the shop did not restock at 9:00: " + str(before) + " to " + str(at_nine))
	if at_nine <= before:
		_fail("the shop stock did not move at 9:00")
	rules.advance_world(1.0)
	var after_nine := int(rules.view("ann").get("town_life", {}).get("shop_stock", -1))
	if after_nine != at_nine:
		_fail("the shop restocked away from its hour: " + str(after_nine))
	_jump_to_minute(rules, 16 * 60 + 59)
	var before_seventeen := int(rules.view("ann").get("town_life", {}).get("shop_stock", -1))
	if before_seventeen >= at_nine:
		_fail("the shop stock did not drain between restocks: " + str(before_seventeen))
	rules.advance_world(1.0)
	var at_seventeen := int(rules.view("ann").get("town_life", {}).get("shop_stock", -1))
	if at_seventeen != mini(WorldLife.SHOP_MAX, before_seventeen + WorldLife.RESTOCK_ADD):
		_fail(
			(
				"the shop did not restock at 17:00: "
				+ str(before_seventeen)
				+ " to "
				+ str(at_seventeen)
			)
		)
	if at_seventeen <= before_seventeen:
		_fail("the shop stock did not move at 17:00")
	rules.advance_world(1.0)
	if int(rules.view("ann").get("town_life", {}).get("shop_stock", -1)) != at_seventeen:
		_fail("the shop restocked away from 17:00")


func _test_the_crowd_grows_while_the_market_is_open() -> void:
	var rules = _rules()
	rules.join("ann", 1)
	_jump_to_minute(rules, 9 * 60)
	var at_open := int(rules.view("ann").get("town_life", {}).get("crowd_size", -1))
	if at_open < 1:
		_fail("the crowd did not gather at 9:00: " + str(at_open))
	_jump_to_minute(rules, 10 * 60)
	var later := int(rules.view("ann").get("town_life", {}).get("crowd_size", -1))
	if later <= at_open:
		_fail("the crowd did not grow from 9:00 to 10:00: " + str(at_open) + " to " + str(later))
	_jump_to_minute(rules, 14 * 60)
	var peak := int(rules.view("ann").get("town_life", {}).get("crowd_size", -1))
	if peak <= later:
		_fail("the crowd did not grow from 10:00 to 14:00: " + str(later) + " to " + str(peak))
	if peak > WorldLife.MAX_CROWD:
		_fail("the crowd grew past its cap: " + str(peak))
	_jump_to_minute(rules, 17 * 60)
	var life: Dictionary = rules.view("ann").get("town_life", {})
	if int(life.get("crowd_size", -1)) != 0:
		_fail("the crowd did not leave at 17:00: " + str(life))
	if bool(life.get("market_open", true)):
		_fail("the market is still open at 17:00: " + str(life))


func _test_night_keeps_two_out_and_sends_the_rest_to_rest() -> void:
	var rules = _rules()
	rules.join("ann", 1)
	var map = rules.map
	rules.players["ann"]["x"] = 18
	rules.players["ann"]["y"] = 15
	_jump_to_minute(rules, 17 * 60)
	_walk_until_settled(rules, map, "home")
	_jump_to_minute(rules, 20 * 60 + 59)
	var before_out := int(rules.view("ann").get("town_life", {}).get("people_out", -1))
	if before_out != WorldPeople.DEFINITIONS.size():
		_fail("not all townspeople are out before night: " + str(before_out))
	rules.advance_world(1.0)
	_walk_until_settled(rules, map, "night")
	_assert_night_plan(rules)
	var after_out := int(rules.view("ann").get("town_life", {}).get("people_out", -1))
	if after_out >= before_out or after_out != 2:
		_fail("the number of people out did not drop to two at 21:00: " + str(after_out))
	var before_midnight := JSON.stringify(rules.view("ann").get("townspeople", []))
	_jump_to_minute(rules, 0)
	if JSON.stringify(rules.view("ann").get("townspeople", [])) != before_midnight:
		_fail("the night plan changed at midnight")
	_assert_night_plan(rules)


func _test_the_client_draws_town_life_from_the_server_state() -> void:
	var rules = _rules()
	rules.join("ann", 1)
	_jump_to_minute(rules, 10 * 60)
	var view: Dictionary = rules.view("ann")
	var life: Dictionary = view.get("town_life", {})
	var view_node = TownViewScene.instantiate()
	root.add_child(view_node)
	view_node.set_view(view)
	if not view_node.has_town_life:
		_fail("the client did not take the server town life state")
	elif (
		view_node.market_open != bool(life.get("market_open", false))
		or view_node.shop_stock != int(life.get("shop_stock", -1))
		or view_node.crowd_size != int(life.get("crowd_size", -1))
		or view_node.people_out != int(life.get("people_out", -1))
	):
		_fail("the client town life state differs from the server: " + str(life))
	if view_node.shop_stock <= 0 or view_node.crowd_size <= 0 or not view_node.market_open:
		_fail("the test view does not show an open market with a crowd and stock")
	view_node.set_view(_view_with_people())
	if (
		view_node.has_town_life
		or view_node.market_open
		or view_node.shop_stock != 0
		or view_node.crowd_size != 0
		or view_node.people_out != 0
	):
		_fail("a client with no town life data drew or invented state")
	var partial := _view_with_people()
	partial["town_life"] = {"market_open": true, "shop_stock": 3}
	view_node.set_view(partial)
	if view_node.has_town_life:
		_fail("a client accepted a partial town life state")
	for path: String in ["res://world/town_view.gd", "res://server/client.gd"]:
		var text := FileAccess.get_file_as_string(path)
		if text.find("WorldLife") >= 0 or text.find("RESTOCK_HOURS") >= 0:
			_fail("a client file can set town life itself: " + path)
	view_node.queue_free()


func _test_the_server_refuses_client_town_life_changes() -> void:
	var rules = _rules()
	rules.join("ann", 1)
	var before := JSON.stringify(rules.town_life())
	var cases := [
		["open_market", "the server opens and closes the market"],
		["close_market", "the server opens and closes the market"],
		["restock_shop", "the server restocks the shop"],
		["set_shop_stock", "the server restocks the shop"],
		["set_crowd", "the server sets the crowd"],
		["set_crowd_size", "the server sets the crowd"],
		["set_people_out", "the server sets who is out"],
		["set_who_is_out", "the server sets who is out"],
	]
	for pair: Array in cases:
		var action := String(pair[0])
		var answer: Dictionary = rules.handle(
			"ann",
			action,
			{
				"market_open": true,
				"stock": 9,
				"crowd_size": 9,
				"people_out": 5,
				"id": "townsperson 1"
			},
			0
		)
		if String(answer.get("ignored", "")) != String(pair[1]):
			_fail("the server did not refuse " + action + ": " + str(answer.get("ignored", "")))
	if JSON.stringify(rules.town_life()) != before:
		_fail("a client town life action changed the server state")


func _test_speech_reaches_only_nearby_players() -> void:
	var rules = _rules()
	rules.join("ann", 1)
	rules.join("near", 2)
	rules.join("far", 3)
	rules.players["ann"]["x"] = 16
	rules.players["ann"]["y"] = 14
	rules.players["near"]["x"] = 20
	rules.players["near"]["y"] = 14
	rules.players["far"]["x"] = 21
	rules.players["far"]["y"] = 14
	var sent: Dictionary = rules.handle("ann", "say", {"text": "hello\u0001 there"}, 0)
	if String(sent.get("ignored", "")) != "":
		_fail("a clean nearby line was refused: " + str(sent.get("ignored", "")))
	var deliver: Dictionary = sent.get("deliver", {})
	if not deliver.has("ann") or not deliver.has("near"):
		_fail("nearby speech did not reach the speaker and the near player: " + str(deliver.keys()))
	if deliver.has("far"):
		_fail("speech within distance reached a far player")
	var events: Array = deliver.get("near", {}).get("events", [])
	if events.size() != 1:
		_fail("a near player did not get one speech event: " + str(events))
	else:
		var event: Dictionary = events[0]
		if String(event.get("type", "")) != "say" or String(event.get("from", "")) != "ann":
			_fail("the speech event is not signed by the sender: " + str(event))
		if String(event.get("text", "")) != "hello there":
			_fail("control characters were not stripped from speech: " + str(event))
	var spoof: Dictionary = rules.handle(
		"near", "say", {"text": "mine", "from": "ann", "name": "townsperson 1"}, 0
	)
	var spoof_events: Array = spoof.get("deliver", {}).get("ann", {}).get("events", [])
	if spoof_events.size() != 1 or String(spoof_events[0].get("from", "")) != "near":
		_fail("a line was shown as another name: " + str(spoof_events))
	if not _has_no_say_events(rules.view("far")):
		_fail("the far player view held a speech event")
	if JSON.stringify(rules.view("far")).find("hello there") >= 0:
		_fail("the far player view held a line that was not heard")
	rules.advance_world(1.0)
	if not _has_no_say_events(rules.view("near")) or JSON.stringify(rules.view("near")).find("mine") >= 0:
		_fail("speech stayed in the regular view after the event")


func _test_bad_speech_is_refused() -> void:
	var rules = _rules()
	rules.join("ann", 1)
	var cases := [
		["   ", "a line cannot be blank"],
		["\u0001\n\t", "a line cannot be blank"],
		["a".repeat(WorldTalk.LINE_MAX + 1), "a line can have at most 140 characters"],
	]
	for pair: Array in cases:
		var answer: Dictionary = rules.handle("ann", "say", {"text": String(pair[0])}, 0)
		if String(answer.get("ignored", "")) != String(pair[1]):
			_fail(
				"a bad line was not refused with the right line: " + str(answer.get("ignored", ""))
			)
		if not (answer.get("deliver", {}) as Dictionary).is_empty():
			_fail("a refused line was still delivered to a player")
	var wrong_type: Dictionary = rules.handle("ann", "say", {"text": 7}, 0)
	if String(wrong_type.get("ignored", "")) != "a line cannot be blank":
		_fail("a non-text line was not refused: " + str(wrong_type.get("ignored", "")))
	var longest: Dictionary = rules.handle(
		"ann", "say", {"text": "a".repeat(WorldTalk.LINE_MAX)}, 0
	)
	if String(longest.get("ignored", "")) != "":
		_fail("a line at the limit was refused: " + str(longest.get("ignored", "")))


func _test_who_lists_only_nearby_character_names() -> void:
	var rules = _rules()
	rules.join("ann", 1)
	rules.join("near", 2)
	rules.join("far", 3)
	rules.players["ann"]["x"] = 16
	rules.players["ann"]["y"] = 14
	rules.players["near"]["x"] = 20
	rules.players["near"]["y"] = 14
	rules.players["far"]["x"] = 21
	rules.players["far"]["y"] = 14
	var answer: Dictionary = rules.handle("ann", "who", {}, 0)
	var names: Array = answer.get("view", {}).get("nearby", [])
	if names != ["ann", "near"]:
		_fail("who did not list only the nearby character names: " + str(names))
	for entry: Variant in names:
		if typeof(entry) != TYPE_STRING:
			_fail("who sent something other than a character name: " + str(entry))
	if rules.view("ann").has("nearby"):
		_fail("the regular view kept the nearby list")
	rules.players["near"]["online"] = false
	var alone: Dictionary = rules.handle("ann", "who", {}, 0)
	if alone.get("view", {}).get("nearby", []) != ["ann"]:
		_fail("who listed an offline player: " + str(alone.get("view", {}).get("nearby", [])))
	rules.players["near"]["online"] = true
	var far_answer: Dictionary = rules.handle("far", "who", {}, 0)
	if far_answer.get("view", {}).get("nearby", []) != ["near", "far"]:
		_fail(
			(
				"who listed a player outside distance: "
				+ str(far_answer.get("view", {}).get("nearby", []))
			)
		)


func _test_the_board_is_owner_only_and_reads_in_order() -> void:
	var rules = _rules()
	rules.join("ann", 1)
	rules.join("bob", 2)
	rules.owner_name = "ann"
	var denied: Dictionary = rules.handle("bob", "board_add", {"text": "not allowed"}, 0)
	if String(denied.get("ignored", "")) != WorldTalk.OWNER_ONLY_LINE:
		_fail("a non-owner notice add was not refused: " + str(denied.get("ignored", "")))
	if not rules.board_view().get("notices", []).is_empty():
		_fail("a non-owner add put a notice on the board")
	var denied_remove: Dictionary = rules.handle("bob", "board_remove", {"index": 1}, 0)
	if String(denied_remove.get("ignored", "")) != WorldTalk.OWNER_ONLY_LINE:
		_fail("a non-owner notice remove was not refused: " + str(denied_remove.get("ignored", "")))
	var direct: Dictionary = rules.handle("ann", "set_board", {"notices": ["x"]}, 0)
	if String(direct.get("ignored", "")) != WorldTalk.SERVER_OWNS_BOARD:
		_fail("a direct board set was not refused: " + str(direct.get("ignored", "")))
	for text: String in ["first", "second\u0001", "third"]:
		var added: Dictionary = rules.handle("ann", "board_add", {"text": text}, 0)
		if String(added.get("ignored", "")) != "":
			_fail("the owner could not add a notice: " + str(added.get("ignored", "")))
	if rules.board_view().get("notices", []) != ["first", "second", "third"]:
		_fail("the board does not read back in add order: " + str(rules.board_view()))
	var read: Dictionary = rules.handle("bob", "board", {}, 0)
	var board: Dictionary = read.get("view", {}).get("board", {})
	if board.get("notices", []) != ["first", "second", "third"]:
		_fail("a player could not read the board in order: " + str(board))
	if (
		int(board.get("tile", {}).get("x", -1)) != 18
		or int(board.get("tile", {}).get("y", -1)) != 14
	):
		_fail("the board tile is wrong: " + str(board.get("tile", {})))
	if rules.view("bob").has("board"):
		_fail("the regular view kept the board")
	var removed: Dictionary = rules.handle("ann", "board_remove", {"index": 2}, 0)
	if String(removed.get("ignored", "")) != "":
		_fail("the owner could not remove a notice: " + str(removed.get("ignored", "")))
	if rules.board_view().get("notices", []) != ["first", "third"]:
		_fail("the board did not keep order after remove: " + str(rules.board_view()))
	if not removed.get("deliver", {}).has("bob"):
		_fail("a board change did not go to the other online player")
	for missing: int in [0, 9]:
		var bad_remove: Dictionary = rules.handle("ann", "board_remove", {"index": missing}, 0)
		if String(bad_remove.get("ignored", "")) != WorldTalk.NO_NOTICE_LINE:
			_fail("a missing notice was not refused: " + str(bad_remove.get("ignored", "")))
	var blank: Dictionary = rules.handle("ann", "board_add", {"text": "\u0007"}, 0)
	if String(blank.get("ignored", "")) != WorldTalk.BOARD_BLANK_LINE:
		_fail("a blank notice was not refused: " + str(blank.get("ignored", "")))
	var long: Dictionary = rules.handle(
		"ann", "board_add", {"text": "n".repeat(WorldTalk.BOARD_LINE_MAX + 1)}, 0
	)
	if String(long.get("ignored", "")) != WorldTalk.BOARD_LONG_LINE:
		_fail("a long notice was not refused: " + str(long.get("ignored", "")))
	for i in 3:
		rules.handle("ann", "board_add", {"text": "more " + str(i)}, 0)
	var full: Dictionary = rules.handle("ann", "board_add", {"text": "too many"}, 0)
	if String(full.get("ignored", "")) != WorldTalk.BOARD_FULL_LINE:
		_fail("a notice over the cap was not refused: " + str(full.get("ignored", "")))
	if rules.board_view().get("notices", []).size() != WorldTalk.BOARD_MAX:
		_fail("the board did not stop at its cap: " + str(rules.board_view()))


func _test_the_board_clears_at_its_hour() -> void:
	var rules = _rules()
	rules.join("ann", 1)
	rules.owner_name = "ann"
	rules.handle("ann", "board_add", {"text": "first"}, 0)
	rules.handle("ann", "board_add", {"text": "second"}, 0)
	_jump_to_minute(rules, 5 * 60 + 59)
	if rules.board_view().get("notices", []).size() != 2:
		_fail("the board cleared before its hour: " + str(rules.board_view()))
	rules.advance_world(1.0)
	if not rules.board_view().get("notices", []).is_empty():
		_fail("the board did not clear at 6:00: " + str(rules.board_view()))
	if not rules.take_board_cleared():
		_fail("the server did not mark the board cleared at 6:00")
	rules.handle("ann", "board_add", {"text": "kept"}, 0)
	_jump_to_minute(rules, 6 * 60 + 30)
	if rules.board_view().get("notices", []) != ["kept"]:
		_fail("the board did not keep a notice after its clear hour: " + str(rules.board_view()))


func _trade_rules():
	var rules = _rules()
	rules.join("ann", 1)
	rules.join("bob", 2)
	rules.players["ann"]["x"] = 16
	rules.players["ann"]["y"] = 14
	rules.players["bob"]["x"] = 17
	rules.players["bob"]["y"] = 14
	rules.now_time = 1000.0
	return rules


func _trade_item_totals(rules, names: Array) -> Dictionary:
	var out := {}
	for who: String in names:
		for entry: Variant in rules.trade.inventory_of(who):
			var id := String(entry)
			out[id] = int(out.get(id, 0)) + 1
	return out


func _trade_told_both(deliver: Dictionary, line: String) -> bool:
	if not deliver.has("ann") or not deliver.has("bob"):
		return false
	return (
		String(deliver["ann"].get("trade_line", "")) == line
		and String(deliver["bob"].get("trade_line", "")) == line
	)


func _test_trade_full_accept_moves_exactly() -> void:
	var rules = _trade_rules()
	rules.trade.set_inventory("ann", ["item-might", "item-rest"])
	rules.trade.set_inventory("bob", ["item-wits"])
	var before := _trade_item_totals(rules, ["ann", "bob"])
	var offered: Dictionary = rules.handle(
		"ann", "trade_offer", {"target": "bob", "items": ["item-might"]}, 0
	)
	if String(offered.get("ignored", "")) != "":
		_fail("a valid trade offer was refused: " + str(offered.get("ignored", "")))
	var deliver: Dictionary = offered.get("deliver", {})
	if not deliver.has("ann") or not deliver.has("bob"):
		_fail("a trade offer did not reach both players: " + str(deliver.keys()))
	var shown: Dictionary = deliver.get("bob", {}).get("trade", {})
	if shown.get("give", []) != ["item-might"] or String(shown.get("from", "")) != "ann":
		_fail("the other player did not see the offer items: " + str(shown))
	if String(shown.get("to", "")) != "bob" or not bool(shown.get("open", false)):
		_fail("the offer state is missing or closed: " + str(shown))
	if rules.view("ann").has("trade"):
		_fail("the regular view kept a trade field")
	var changed: Dictionary = rules.handle("bob", "trade_change", {"items": ["item-wits"]}, 0)
	if String(changed.get("ignored", "")) != "":
		_fail("the other player could not change their side: " + str(changed.get("ignored", "")))
	if not _trade_told_both(changed.get("deliver", {}), WorldTrade.CHANGED_LINE):
		_fail("the change line did not reach both players: " + str(changed.get("deliver", {})))
	if (
		String(changed.get("deliver", {}).get("bob", {}).get("refused", ""))
		!= WorldTrade.CHANGED_LINE
	):
		_fail("the change did not give a refusal line to the other side")
	var state: Dictionary = rules.trade.state_for(rules.trade.offer_id_for("ann"), rules.now_time)
	if state.get("want", []) != ["item-wits"] or not bool(state.get("changed", false)):
		_fail("the changed side was not recorded: " + str(state))
	if bool(state.get("from_accepted", true)) or bool(state.get("to_accepted", true)):
		_fail("a change did not clear both accepts: " + str(state))
	var one: Dictionary = rules.handle("bob", "trade_accept", {"accept": true}, 0)
	if String(one.get("ignored", "")) != "":
		_fail("the other player could not accept: " + str(one.get("ignored", "")))
	if rules.trade.inventory_of("ann") != ["item-might", "item-rest"]:
		_fail("items moved after only one accept: " + str(rules.trade.inventory_of("ann")))
	if _trade_item_totals(rules, ["ann", "bob"]) != before:
		_fail("item totals changed after one accept")
	var two: Dictionary = rules.handle("ann", "trade_accept", {"accept": true}, 0)
	if not bool(two.get("changed", false)):
		_fail("a full trade accept did not change the state")
	if not _trade_told_both(two.get("deliver", {}), WorldTrade.COMPLETE_LINE):
		_fail("trade complete did not reach both players: " + str(two.get("deliver", {})))
	if rules.trade.inventory_of("ann") != ["item-rest", "item-wits"]:
		_fail(
			(
				"the offerer did not get the other side exactly: "
				+ str(rules.trade.inventory_of("ann"))
			)
		)
	if rules.trade.inventory_of("bob") != ["item-might"]:
		_fail(
			(
				"the other player did not get the offered items: "
				+ str(rules.trade.inventory_of("bob"))
			)
		)
	if _trade_item_totals(rules, ["ann", "bob"]) != before:
		_fail("a full trade changed the combined item totals")
	if (
		not rules.trade.offer_id_for("ann").is_empty()
		or not rules.trade.offer_id_for("bob").is_empty()
	):
		_fail("the finished trade is still open")
	if rules.view("ann").get("inventory", []) != ["item-rest", "item-wits"]:
		_fail("the regular view does not show the new own inventory: " + str(rules.view("ann")))


func _test_trade_decline_and_change_need_second_accept() -> void:
	var rules = _trade_rules()
	rules.trade.set_inventory("ann", ["item-might", "item-rest"])
	rules.trade.set_inventory("bob", ["item-wits"])
	var before := _trade_item_totals(rules, ["ann", "bob"])
	rules.handle("ann", "trade_offer", {"target": "bob", "items": ["item-might"]}, 0)
	var declined: Dictionary = rules.handle("bob", "trade_decline", {}, 0)
	if String(declined.get("ignored", "")) != "":
		_fail("a decline was refused: " + str(declined.get("ignored", "")))
	if not _trade_told_both(declined.get("deliver", {}), WorldTrade.DECLINED_LINE):
		_fail("a decline did not tell both players: " + str(declined.get("deliver", {})))
	if not rules.trade.offer_id_for("ann").is_empty():
		_fail("a declined trade is still open")
	if _trade_item_totals(rules, ["ann", "bob"]) != before:
		_fail("a declined trade moved items")
	if rules.trade.inventory_of("ann") != ["item-might", "item-rest"]:
		_fail("a declined trade changed the offerer inventory")
	rules.handle("ann", "trade_offer", {"target": "bob", "items": ["item-might"]}, 0)
	rules.handle("bob", "trade_change", {"items": ["item-wits"]}, 0)
	rules.handle("bob", "trade_accept", {"accept": true}, 0)
	var changed: Dictionary = rules.handle(
		"ann", "trade_change", {"items": ["item-might", "item-rest"]}, 0
	)
	if String(changed.get("ignored", "")) != "":
		_fail("the offerer could not change their side: " + str(changed.get("ignored", "")))
	if not _trade_told_both(changed.get("deliver", {}), WorldTrade.CHANGED_LINE):
		_fail("an offer change did not tell both players")
	var state: Dictionary = rules.trade.state_for(rules.trade.offer_id_for("ann"), rules.now_time)
	if bool(state.get("from_accepted", true)) or bool(state.get("to_accepted", true)):
		_fail("an offer change kept an old accept: " + str(state))
	var bob_again: Dictionary = rules.handle("bob", "trade_accept", {"accept": true}, 0)
	if String(bob_again.get("ignored", "")) != "":
		_fail(
			"the other player could not accept after a change: " + str(bob_again.get("ignored", ""))
		)
	if rules.trade.offer_id_for("ann").is_empty():
		_fail("the trade completed without a second accept from the changed side")
	if _trade_item_totals(rules, ["ann", "bob"]) != before:
		_fail("a one-sided re-accept moved items")
	if rules.trade.inventory_of("ann") != ["item-might", "item-rest"]:
		_fail("a one-sided re-accept changed the offerer inventory")
	var final: Dictionary = rules.handle("ann", "trade_accept", {"accept": true}, 0)
	if not bool(final.get("changed", false)):
		_fail("the second accept after a change did not finish the trade")
	if rules.trade.inventory_of("ann") != ["item-wits"]:
		_fail(
			"the changed offerer side did not move exactly: " + str(rules.trade.inventory_of("ann"))
		)
	if rules.trade.inventory_of("bob") != ["item-might", "item-rest"]:
		_fail(
			(
				"the changed offer did not reach the other player: "
				+ str(rules.trade.inventory_of("bob"))
			)
		)
	if _trade_item_totals(rules, ["ann", "bob"]) != before:
		_fail("a trade after a change changed the combined item totals")


func _test_trade_refusals_and_unheld_items() -> void:
	var rules = _trade_rules()
	rules.trade.set_inventory("ann", ["item-might"])
	rules.trade.set_inventory("bob", ["item-wits"])
	var before := _trade_item_totals(rules, ["ann", "bob"])
	var missing_player: Dictionary = rules.handle(
		"ann", "trade_offer", {"target": "zed", "items": ["item-might"]}, 0
	)
	if String(missing_player.get("ignored", "")) != WorldTrade.NO_PLAYER_LINE:
		_fail("an unknown target was not refused: " + str(missing_player.get("ignored", "")))
	rules.players["bob"]["online"] = false
	var offline: Dictionary = rules.handle(
		"ann", "trade_offer", {"target": "bob", "items": ["item-might"]}, 0
	)
	if String(offline.get("ignored", "")) != WorldTrade.NO_PLAYER_LINE:
		_fail("an offline target was not refused: " + str(offline.get("ignored", "")))
	rules.players["bob"]["online"] = true
	rules.players["bob"]["x"] = 21
	rules.players["bob"]["y"] = 14
	var far: Dictionary = rules.handle(
		"ann", "trade_offer", {"target": "bob", "items": ["item-might"]}, 0
	)
	if String(far.get("ignored", "")) != WorldTrade.TOO_FAR_LINE:
		_fail("a far target was not refused: " + str(far.get("ignored", "")))
	rules.players["bob"]["x"] = 17
	rules.players["bob"]["y"] = 14
	var not_held: Dictionary = rules.handle(
		"ann", "trade_offer", {"target": "bob", "items": ["item-wits"]}, 0
	)
	if String(not_held.get("ignored", "")) != WorldTrade.NO_ITEM_LINE:
		_fail("an item the offerer does not hold was accepted: " + str(not_held.get("ignored", "")))
	var too_many: Dictionary = rules.handle(
		"ann", "trade_offer", {"target": "bob", "items": ["item-might", "item-might"]}, 0
	)
	if String(too_many.get("ignored", "")) != WorldTrade.NO_ITEM_LINE:
		_fail("offering more copies than held was accepted: " + str(too_many.get("ignored", "")))
	var empty: Dictionary = rules.handle("ann", "trade_offer", {"target": "bob", "items": []}, 0)
	if String(empty.get("ignored", "")) != WorldTrade.NEED_ITEMS_LINE:
		_fail("an offer with no items was accepted: " + str(empty.get("ignored", "")))
	var bad_answer: Dictionary = rules.handle("ann", "trade_accept", {}, 0)
	if String(bad_answer.get("ignored", "")) != WorldTrade.SAY_ACCEPT_LINE:
		_fail("an accept with no answer was not refused: " + str(bad_answer.get("ignored", "")))
	var no_trade: Dictionary = rules.handle("ann", "trade_decline", {}, 0)
	if String(no_trade.get("ignored", "")) != WorldTrade.NOT_OPEN_LINE:
		_fail("a decline with no open trade was not refused: " + str(no_trade.get("ignored", "")))
	if not rules.trade.offer_id_for("ann").is_empty():
		_fail("a refused offer still opened a trade")
	rules.handle("ann", "trade_offer", {"target": "bob", "items": ["item-might"]}, 0)
	var bad_change: Dictionary = rules.handle("bob", "trade_change", {"items": ["item-might"]}, 0)
	if String(bad_change.get("ignored", "")) != WorldTrade.NO_ITEM_LINE:
		_fail("a change to an item the other player does not hold was accepted")
	var spoof: Dictionary = rules.handle(
		"bob",
		"trade_change",
		{"items": ["item-wits"], "from": "ann", "give": ["item-might"], "from_accepted": true},
		0
	)
	if String(spoof.get("ignored", "")) != "":
		_fail("a normal change with extra keys was refused: " + str(spoof.get("ignored", "")))
	var state: Dictionary = rules.trade.state_for(rules.trade.offer_id_for("ann"), rules.now_time)
	if state.get("give", []) != ["item-might"] or bool(state.get("from_accepted", false)):
		_fail("a spoofed payload changed the other side or an accept: " + str(state))
	for action: String in [
		"set_inventory", "give_item", "set_trade", "force_trade", "complete_trade"
	]:
		var direct: Dictionary = rules.handle(
			"ann", action, {"items": ["item-rest"], "item": "item-rest"}, 0
		)
		if String(direct.get("ignored", "")) != WorldTrade.SERVER_OWNS_ITEMS:
			_fail("a direct item or trade action was accepted: " + action)
	if _trade_item_totals(rules, ["ann", "bob"]) != before:
		_fail("refused offers changed the combined item totals")


func _test_trade_blocks_on_drop_and_use() -> void:
	var rules = _trade_rules()
	rules.trade.set_inventory("ann", ["item-might", "item-rest"])
	rules.trade.set_inventory("bob", ["item-wits"])
	rules.handle("ann", "trade_offer", {"target": "bob", "items": ["item-might", "item-rest"]}, 0)
	rules.handle("bob", "trade_accept", {"accept": true}, 0)
	var dropped: Dictionary = rules.handle("ann", "drop_item", {"item": "item-rest"}, 0)
	if String(dropped.get("ignored", "")) != "":
		_fail("a drop was refused: " + str(dropped.get("ignored", "")))
	if not _trade_told_both(dropped.get("deliver", {}), WorldTrade.INVENTORY_LINE):
		_fail("a drop did not tell both players: " + str(dropped.get("deliver", {})))
	if (
		not rules.trade.offer_id_for("ann").is_empty()
		or not rules.trade.offer_id_for("bob").is_empty()
	):
		_fail("a dropped item did not close the trade")
	if rules.trade.inventory_of("ann") != ["item-might"]:
		_fail(
			(
				"the drop did not remove exactly the dropped item: "
				+ str(rules.trade.inventory_of("ann"))
			)
		)
	if rules.trade.inventory_of("bob") != ["item-wits"]:
		_fail("a blocked trade moved an item to the other player")
	var after_drop: Dictionary = rules.handle("bob", "trade_accept", {"accept": true}, 0)
	if String(after_drop.get("ignored", "")) != WorldTrade.NOT_OPEN_LINE:
		_fail(
			(
				"an accept after a drop did not say the trade is not open: "
				+ str(after_drop.get("ignored", ""))
			)
		)
	if not rules.party["items"].has("item-might"):
		rules.party["items"].append("item-might")
	rules.handle("ann", "trade_offer", {"target": "bob", "items": ["item-might"]}, 0)
	rules.handle("bob", "trade_accept", {"accept": true}, 0)
	var used: Dictionary = rules.handle("ann", "use_item", {"item": "item-might"}, 0)
	if not bool(used.get("changed", false)):
		_fail("a valid use action did not change the state: " + str(used.get("ignored", "")))
	if not _trade_told_both(used.get("deliver", {}), WorldTrade.INVENTORY_LINE):
		_fail("a use did not tell both players: " + str(used.get("deliver", {})))
	if (
		not rules.trade.offer_id_for("ann").is_empty()
		or not rules.trade.offer_id_for("bob").is_empty()
	):
		_fail("using an item did not close the trade")
	if rules.trade.count_item("ann", "item-might") != 0:
		_fail("the used item stayed in the own inventory")
	if rules.trade.inventory_of("bob") != ["item-wits"]:
		_fail("a trade blocked by a use moved an item")


func _test_trade_blocks_on_leave_walk_and_timeout() -> void:
	var left = _trade_rules()
	left.trade.set_inventory("ann", ["item-might"])
	left.trade.set_inventory("bob", ["item-wits"])
	left.handle("ann", "trade_offer", {"target": "bob", "items": ["item-might"]}, 0)
	left.handle("bob", "trade_accept", {"accept": true}, 0)
	var left_before := _trade_item_totals(left, ["ann", "bob"])
	left.leave("bob")
	var pending: Dictionary = left.take_trade_pending()
	if not pending.has("ann"):
		_fail("the other player was not told when its partner left")
	elif String(pending["ann"].get("trade_line", "")) != WorldTrade.LEFT_LINE:
		_fail("a leave gave the wrong line: " + str(pending["ann"]))
	if not left.trade.offer_id_for("ann").is_empty():
		_fail("an offline player did not close the trade")
	var after_leave: Dictionary = left.handle("ann", "trade_accept", {"accept": true}, 0)
	if String(after_leave.get("ignored", "")) != WorldTrade.NOT_OPEN_LINE:
		_fail(
			"an accept after a leave did not say not open: " + str(after_leave.get("ignored", ""))
		)
	if _trade_item_totals(left, ["ann", "bob"]) != left_before:
		_fail("a trade blocked by a leave changed the item totals")
	var walked = _trade_rules()
	walked.trade.set_inventory("ann", ["item-might"])
	walked.trade.set_inventory("bob", ["item-wits"])
	walked.handle("ann", "trade_offer", {"target": "bob", "items": ["item-might"]}, 0)
	walked.handle("bob", "trade_accept", {"accept": true}, 0)
	var walk_before := _trade_item_totals(walked, ["ann", "bob"])
	walked.players["bob"]["x"] = 20
	walked.players["bob"]["y"] = 14
	walked.players["bob"]["path"] = [Vector2i(21, 14)]
	walked.step()
	var walk_pending: Dictionary = walked.take_trade_pending()
	if not _trade_told_both(walk_pending, WorldTrade.WALKED_LINE):
		_fail("walking out of range did not tell both players: " + str(walk_pending))
	if not walked.trade.offer_id_for("ann").is_empty():
		_fail("walking out of range did not close the trade")
	var after_walk: Dictionary = walked.handle("ann", "trade_accept", {"accept": true}, 0)
	if String(after_walk.get("ignored", "")) != WorldTrade.NOT_OPEN_LINE:
		_fail(
			(
				"an accept after walking away did not say not open: "
				+ str(after_walk.get("ignored", ""))
			)
		)
	if _trade_item_totals(walked, ["ann", "bob"]) != walk_before:
		_fail("a trade blocked by walking away changed the item totals")
	var timed = _trade_rules()
	timed.trade.set_inventory("ann", ["item-might"])
	timed.trade.set_inventory("bob", ["item-wits"])
	timed.handle("ann", "trade_offer", {"target": "bob", "items": ["item-might"]}, 0)
	timed.handle("bob", "trade_accept", {"accept": true}, 0)
	var timed_before := _trade_item_totals(timed, ["ann", "bob"])
	timed.now_time += WorldTrade.TRADE_SECONDS + 0.1
	var late: Dictionary = timed.handle("ann", "trade_accept", {"accept": true}, 0)
	if String(late.get("ignored", "")) != WorldTrade.EXPIRED_LINE:
		_fail("an accept after the limit did not say expired: " + str(late.get("ignored", "")))
	if not _trade_told_both(late.get("deliver", {}), WorldTrade.EXPIRED_LINE):
		_fail("a timeout did not tell both players: " + str(late.get("deliver", {})))
	if String(late.get("deliver", {}).get("bob", {}).get("refused", "")) != WorldTrade.EXPIRED_LINE:
		_fail("a timeout did not give the other side the expired line")
	if not timed.trade.offer_id_for("ann").is_empty():
		_fail("a timed out trade is still open")
	if _trade_item_totals(timed, ["ann", "bob"]) != timed_before:
		_fail("a trade blocked by the time limit changed the item totals")
	var after_expired: Dictionary = timed.handle("bob", "trade_decline", {}, 0)
	if String(after_expired.get("ignored", "")) != WorldTrade.NOT_OPEN_LINE:
		_fail(
			"a decline after expiry did not say not open: " + str(after_expired.get("ignored", ""))
		)
	if (
		timed.trade.inventory_of("ann") != ["item-might"]
		or timed.trade.inventory_of("bob") != ["item-wits"]
	):
		_fail("a timed out trade moved items")


func _test_trade_totals_never_change() -> void:
	var rules = _trade_rules()
	rules.trade.set_inventory("ann", ["item-might", "item-rest"])
	rules.trade.set_inventory("bob", ["item-wits", "item-wits"])
	var totals := _trade_item_totals(rules, ["ann", "bob"])
	rules.handle("ann", "trade_offer", {"target": "bob", "items": ["item-might"]}, 0)
	if _trade_item_totals(rules, ["ann", "bob"]) != totals:
		_fail("totals changed on offer")
	rules.handle("bob", "trade_change", {"items": ["item-wits", "item-wits"]}, 0)
	if _trade_item_totals(rules, ["ann", "bob"]) != totals:
		_fail("totals changed on change")
	rules.handle("ann", "trade_accept", {"accept": true}, 0)
	if _trade_item_totals(rules, ["ann", "bob"]) != totals:
		_fail("totals changed on first accept")
	rules.handle("bob", "trade_accept", {"accept": true}, 0)
	if _trade_item_totals(rules, ["ann", "bob"]) != totals:
		_fail("totals changed on full accept")
	if rules.trade.inventory_of("ann") != ["item-rest", "item-wits", "item-wits"]:
		_fail("repeated items did not move one-for-one: " + str(rules.trade.inventory_of("ann")))
	if rules.trade.inventory_of("bob") != ["item-might"]:
		_fail("repeated items did not leave one-for-one: " + str(rules.trade.inventory_of("bob")))
	if totals.size() != 3 or int(totals.get("item-wits", 0)) != 2:
		_fail("the total snapshot does not count repeats: " + str(totals))


func _bank_rules():
	var rules = _rules()
	rules.join("ann", 1)
	rules.join("bob", 2)
	rules.players["ann"]["x"] = WorldBank.BANK_TILE.x
	rules.players["ann"]["y"] = WorldBank.BANK_TILE.y
	rules.players["bob"]["x"] = WorldBank.BANK_TILE.x + 1
	rules.players["bob"]["y"] = WorldBank.BANK_TILE.y
	rules.now_time = 1000.0
	return rules


func _bank_totals(rules, names: Array) -> Dictionary:
	var out := {}
	for who: String in names:
		for entry: Variant in rules.trade.inventory_of(who):
			var id := String(entry)
			out[id] = int(out.get(id, 0)) + 1
		for entry: Variant in rules.bank.bank_of(who):
			var id := String(entry)
			out[id] = int(out.get(id, 0)) + 1
	return out


func _test_bank_tile_is_free_near_centre_and_reachable() -> void:
	var map = MapLoader.new()
	if not map.load_file(TOWN):
		_fail("the town map does not load for the bank check: " + str(map.errors))
		return
	var tile: Vector2i = WorldBank.BANK_TILE
	var rules = _rules()
	if rules.bank_tile() != tile:
		_fail("the server bank tile does not match the bank module")
	if not map.walkable(tile.x, tile.y):
		_fail("the bank tile is not free and walkable: " + str(tile))
	if tile == map.mark:
		_fail("the bank tile sits on the marked chapter tile: " + str(tile))
	if absi(tile.x - map.mark.x) + absi(tile.y - map.mark.y) > 4:
		_fail("the bank tile is not near the town centre: " + str(tile))
	if tile == WorldLife.MARKET_TILE or tile == WorldLife.SHOP_TILE:
		_fail("the bank tile sits on the market or shop: " + str(tile))
	if tile == Vector2i(18, 14):
		_fail("the bank tile sits on the board: " + str(tile))
	for def: Dictionary in WorldPeople.DEFINITIONS:
		for key: String in ["home", "work", "resting"]:
			if (def[key] as Vector2i) == tile:
				_fail("the bank tile is used by a townsperson: " + str(tile))
	if PathFinder.find(map, Vector2i(16, 14), tile).is_empty():
		_fail("there is no path to the bank tile: " + str(tile))


func _test_bank_deposit_list_withdraw_and_refusals() -> void:
	var rules = _bank_rules()
	rules.trade.set_inventory("ann", ["item-might", "item-might", "item-might", "item-rest"])
	rules.trade.set_inventory("bob", ["item-wits"])
	rules.party["items"] = ["item-might", "item-rest"]
	var totals := _bank_totals(rules, ["ann", "bob"])
	var listed: Dictionary = rules.handle("ann", "bank", {}, 0)
	if String(listed.get("ignored", "")) != "":
		_fail("a bank list at the bank was refused: " + str(listed.get("ignored", "")))
	if String(listed.get("view", {}).get("line", "")) != WorldBank.EMPTY_LINE:
		_fail("an empty bank did not list empty: " + str(listed.get("view", {}).get("line", "")))
	# Away from the bank, every bank action says the exact line and changes nothing.
	rules.players["ann"]["x"] = 2
	rules.players["ann"]["y"] = 25
	for action: String in ["bank", "bank_read", "bank_list"]:
		var away: Dictionary = rules.handle("ann", action, {}, 0)
		if String(away.get("ignored", "")) != WorldBank.NO_BANK_LINE:
			_fail("a bank list away from the bank was not refused: " + action)
	var away_deposit: Dictionary = rules.handle(
		"ann", "bank_deposit", {"item": "item-might", "count": 1}, 0
	)
	if String(away_deposit.get("ignored", "")) != WorldBank.NO_BANK_LINE:
		_fail("a deposit away from the bank was not refused")
	var away_withdraw: Dictionary = rules.handle(
		"ann", "bank_withdraw", {"item": "item-might", "count": 1}, 0
	)
	if String(away_withdraw.get("ignored", "")) != WorldBank.NO_BANK_LINE:
		_fail("a withdraw away from the bank was not refused")
	if (
		rules.bank.bank_of("ann") != []
		or rules.trade.inventory_of("ann") != ["item-might", "item-might", "item-might", "item-rest"]
	):
		_fail("an away bank action changed inventory or bank")
	if _bank_totals(rules, ["ann", "bob"]) != totals:
		_fail("an away bank action changed item totals")
	# Exactly 4 tiles from the bank still works (same reach as trade).
	rules.players["ann"]["x"] = WorldBank.BANK_TILE.x
	rules.players["ann"]["y"] = WorldBank.BANK_TILE.y + WorldBank.BANK_DISTANCE
	var deposited: Dictionary = rules.handle(
		"ann", "bank_deposit", {"item": "item-might", "count": 2}, 0
	)
	if String(deposited.get("ignored", "")) != "" or not bool(deposited.get("changed", false)):
		_fail("a valid deposit was refused: " + str(deposited.get("ignored", "")))
	if rules.trade.inventory_of("ann") != ["item-might", "item-rest"]:
		_fail("the deposit did not remove exactly two items: " + str(rules.trade.inventory_of("ann")))
	if rules.bank.count_item("ann", "item-might") != 2:
		_fail("the bank did not get two items: " + str(rules.bank.bank_of("ann")))
	if not (rules.party["items"] as Array).has("item-might"):
		_fail("an item still held was removed from the carried items")
	if _bank_totals(rules, ["ann", "bob"]) != totals:
		_fail("a deposit changed combined inventory and bank totals")
	# A missing count means one item.
	var default_deposit: Dictionary = rules.handle(
		"ann", "bank_deposit", {"item": "item-rest"}, 0
	)
	if String(default_deposit.get("ignored", "")) != "":
		_fail("a deposit with no count was refused: " + str(default_deposit.get("ignored", "")))
	if rules.trade.inventory_of("ann") != ["item-might"]:
		_fail("a default deposit did not move one item: " + str(rules.trade.inventory_of("ann")))
	if rules.bank.count_item("ann", "item-rest") != 1:
		_fail("a default deposit did not bank one item")
	if (rules.party["items"] as Array).has("item-rest"):
		_fail("a banked item stayed in the carried fight items")
	# The list shows what the bank holds with counts.
	listed = rules.handle("ann", "bank", {}, 0)
	var listed_line := String(listed.get("view", {}).get("line", ""))
	if listed_line != "bank: item-might x2, item-rest x1":
		_fail("the bank list did not show the banked items: " + listed_line)
	# Refusals leave inventory, bank and totals untouched.
	var too_many: Dictionary = rules.handle(
		"ann", "bank_withdraw", {"item": "item-might", "count": 3}, 0
	)
	if String(too_many.get("ignored", "")) != WorldBank.BANK_NO_ITEM_LINE:
		_fail("withdrawing more than banked was not refused: " + str(too_many.get("ignored", "")))
	var missing_bank: Dictionary = rules.handle(
		"ann", "bank_withdraw", {"item": "item-wits", "count": 1}, 0
	)
	if String(missing_bank.get("ignored", "")) != WorldBank.BANK_NO_ITEM_LINE:
		_fail("withdrawing an item the bank lacks was not refused")
	var missing_inv: Dictionary = rules.handle(
		"ann", "bank_deposit", {"item": "item-wits", "count": 1}, 0
	)
	if String(missing_inv.get("ignored", "")) != WorldBank.NO_ITEM_LINE:
		_fail("depositing an item not held was not refused: " + str(missing_inv.get("ignored", "")))
	var banked_again: Dictionary = rules.handle(
		"ann", "bank_deposit", {"item": "item-rest", "count": 1}, 0
	)
	if String(banked_again.get("ignored", "")) != WorldBank.NO_ITEM_LINE:
		_fail("depositing an already banked item was accepted")
	var too_many_deposit: Dictionary = rules.handle(
		"ann", "bank_deposit", {"item": "item-might", "count": 2}, 0
	)
	if String(too_many_deposit.get("ignored", "")) != WorldBank.NO_ITEM_LINE:
		_fail("depositing more copies than held was accepted")
	for bad_count: Variant in [0, -1, "abc", "1.5", 2.5, "0", true]:
		var bad: Dictionary = rules.handle(
			"ann", "bank_deposit", {"item": "item-might", "count": bad_count}, 0
		)
		if String(bad.get("ignored", "")) != WorldBank.NOT_NUMBER_LINE:
			_fail("a bad deposit count was not refused: " + str(bad_count))
		var bad_out: Dictionary = rules.handle(
			"ann", "bank_withdraw", {"item": "item-might", "count": bad_count}, 0
		)
		if String(bad_out.get("ignored", "")) != WorldBank.NOT_NUMBER_LINE:
			_fail("a bad withdraw count was not refused: " + str(bad_count))
	if rules.trade.inventory_of("ann") != ["item-might"]:
		_fail("a refused bank action changed inventory")
	if rules.bank.bank_of("ann") != ["item-might", "item-might", "item-rest"]:
		_fail("a refused bank action changed the bank: " + str(rules.bank.bank_of("ann")))
	if _bank_totals(rules, ["ann", "bob"]) != totals:
		_fail("a refused bank action changed item totals")
	# Withdraw with no count moves one; withdraw with a count moves exactly that many.
	var default_withdraw: Dictionary = rules.handle(
		"ann", "bank_withdraw", {"item": "item-might"}, 0
	)
	if String(default_withdraw.get("ignored", "")) != "":
		_fail("a withdraw with no count was refused: " + str(default_withdraw.get("ignored", "")))
	if rules.trade.inventory_of("ann") != ["item-might", "item-might"]:
		_fail("a default withdraw did not move one item: " + str(rules.trade.inventory_of("ann")))
	if rules.bank.count_item("ann", "item-might") != 1:
		_fail("a default withdraw did not remove one item from the bank")
	var counted_withdraw: Dictionary = rules.handle(
		"ann", "bank_withdraw", {"item": "item-might", "count": "1"}, 0
	)
	if String(counted_withdraw.get("ignored", "")) != "":
		_fail("a counted withdraw was refused: " + str(counted_withdraw.get("ignored", "")))
	if rules.trade.inventory_of("ann") != ["item-might", "item-might", "item-might"]:
		_fail("a counted withdraw did not move the exact count: " + str(rules.trade.inventory_of("ann")))
	var last_withdraw: Dictionary = rules.handle("ann", "bank_withdraw", {"item": "item-rest"}, 0)
	if String(last_withdraw.get("ignored", "")) != "":
		_fail("the last bank withdraw was refused: " + str(last_withdraw.get("ignored", "")))
	if not rules.bank.bank_of("ann").is_empty():
		_fail("the bank is not empty after withdrawing everything: " + str(rules.bank.bank_of("ann")))
	if rules.trade.count_item("ann", "item-rest") != 1 or rules.trade.count_item("ann", "item-might") != 3:
		_fail("withdrawing everything did not return the items to inventory")
	if _bank_totals(rules, ["ann", "bob"]) != totals:
		_fail("a round of bank moves duplicated or lost items")


func _test_bank_separate_from_trade_fight_and_other_players() -> void:
	var rules = _bank_rules()
	rules.trade.set_inventory("ann", ["item-might", "item-wits"])
	rules.trade.set_inventory("bob", ["item-rest"])
	rules.party["items"] = ["item-might", "item-wits"]
	var totals := _bank_totals(rules, ["ann", "bob"])
	var deposited: Dictionary = rules.handle(
		"ann", "bank_deposit", {"item": "item-might", "count": 1}, 0
	)
	if String(deposited.get("ignored", "")) != "":
		_fail("the bank safety deposit was refused: " + str(deposited.get("ignored", "")))
	if (rules.party["items"] as Array).has("item-might"):
		_fail("the banked item stayed in the carried fight items")
	# Banked items count as not held: no trade, use or drop.
	var trade_try: Dictionary = rules.handle(
		"ann", "trade_offer", {"target": "bob", "items": ["item-might"]}, 0
	)
	if String(trade_try.get("ignored", "")) != WorldTrade.NO_ITEM_LINE:
		_fail("a banked item could be offered in a trade: " + str(trade_try.get("ignored", "")))
	if not rules.trade.offer_id_for("ann").is_empty():
		_fail("a refused banked-item offer opened a trade")
	var use_try: Dictionary = rules.handle("ann", "use_item", {"item": "item-might"}, 0)
	if String(use_try.get("ignored", "")) != WorldTrade.NO_ITEM_LINE:
		_fail("a banked item could be used: " + str(use_try.get("ignored", "")))
	var drop_try: Dictionary = rules.handle("ann", "drop_item", {"item": "item-might"}, 0)
	if String(drop_try.get("ignored", "")) != WorldTrade.NO_ITEM_LINE:
		_fail("a banked item could be dropped: " + str(drop_try.get("ignored", "")))
	if rules.trade.inventory_of("ann") != ["item-wits"]:
		_fail("a refused banked-item action changed inventory")
	if rules.bank.bank_of("ann") != ["item-might"]:
		_fail("a refused banked-item action changed the bank")
	if _bank_totals(rules, ["ann", "bob"]) != totals:
		_fail("a refused banked-item action changed totals")
	# A trade of held items still works and cannot move banked items.
	rules.handle("ann", "trade_offer", {"target": "bob", "items": ["item-wits"]}, 0)
	rules.handle("bob", "trade_accept", {"accept": true}, 0)
	var done: Dictionary = rules.handle("ann", "trade_accept", {"accept": true}, 0)
	if String(done.get("ignored", "")) != "":
		_fail("a normal trade next to the bank was refused: " + str(done.get("ignored", "")))
	if rules.bank.bank_of("ann") != ["item-might"]:
		_fail("a trade touched the bank: " + str(rules.bank.bank_of("ann")))
	if rules.trade.inventory_of("ann") != [] or rules.trade.count_item("bob", "item-wits") != 1:
		_fail("a normal trade did not move the held items exactly")
	if _bank_totals(rules, ["ann", "bob"]) != totals:
		_fail("a trade next to the bank changed banked or held totals")
	# Another player at the bank cannot read or take from ann's bank.
	rules.players["bob"]["x"] = WorldBank.BANK_TILE.x
	rules.players["bob"]["y"] = WorldBank.BANK_TILE.y
	var bob_list: Dictionary = rules.handle("bob", "bank", {}, 0)
	if String(bob_list.get("view", {}).get("line", "")) != WorldBank.EMPTY_LINE:
		_fail("another player saw someone else's bank: " + str(bob_list.get("view", {}).get("line", "")))
	var steal: Dictionary = rules.handle(
		"bob",
		"bank_withdraw",
		{"item": "item-might", "count": 1, "target": "ann", "name": "ann"},
		0
	)
	if String(steal.get("ignored", "")) != WorldBank.BANK_NO_ITEM_LINE:
		_fail("another player could withdraw from a bank: " + str(steal.get("ignored", "")))
	if rules.bank.bank_of("ann") != ["item-might"] or not rules.bank.bank_of("bob").is_empty():
		_fail("another player changed the bank")
	# Direct set actions cannot touch the bank.
	for action: String in [
		"set_bank",
		"set_banks",
		"set_bank_items",
		"give_bank_item",
		"take_bank_item",
		"clear_bank",
		"bank_result",
		"bank_set",
	]:
		var direct: Dictionary = rules.handle(
			"ann", action, {"items": ["item-rest"], "item": "item-rest"}, 0
		)
		if String(direct.get("ignored", "")) != WorldTrade.SERVER_OWNS_ITEMS:
			_fail("a direct bank action was accepted: " + action)
	if rules.bank.bank_of("ann") != ["item-might"] or rules.bank.count_item("bob", "item-rest") != 0:
		_fail("a direct bank action changed the bank")
	if _bank_totals(rules, ["ann", "bob"]) != totals:
		_fail("the bank safety checks changed item totals")


func _work_rules():
	var rules = _rules()
	rules.join("ann", 1)
	rules.join("bob", 2)
	rules.players["ann"]["x"] = WorldWork.WORK_TILE.x
	rules.players["ann"]["y"] = WorldWork.WORK_TILE.y
	rules.now_time = 1000.0
	return rules


func _work_character(rules, name: String) -> Dictionary:
	var role := String(rules.players[name]["role"])
	return RpgMethod.character(rules.party, role)


func _work_snapshot(rules, name: String) -> String:
	var character := _work_character(rules, name)
	return JSON.stringify(
		{
			"skills": character.get("skills", {}),
			"progress_skills": character.get("progress_skills", {}),
			"skill_cap": SkillCaps.state_of(character),
			"health": rules.party.get("health", {}),
			"items": rules.party.get("items", []),
			"inventory": rules.trade.inventory_of(name),
			"bank": rules.bank.bank_of(name),
		}
	)


func _test_work_tile_is_free_near_shop_and_reachable() -> void:
	var map = MapLoader.new()
	if not map.load_file(TOWN):
		_fail("the town map does not load for the work check: " + str(map.errors))
		return
	var tile: Vector2i = WorldWork.WORK_TILE
	var rules = _rules()
	if rules.work_tile() != tile:
		_fail("the server work tile does not match the work module")
	if not map.walkable(tile.x, tile.y):
		_fail("the work tile is not free and walkable: " + str(tile))
	if tile == map.mark:
		_fail("the work tile sits on the marked chapter tile: " + str(tile))
	if tile == WorldBank.BANK_TILE or tile == Vector2i(18, 14):
		_fail("the work tile sits on the bank or the board: " + str(tile))
	if tile == WorldLife.MARKET_TILE or tile == WorldLife.SHOP_TILE:
		_fail("the work tile sits on the market or shop: " + str(tile))
	if absi(tile.x - WorldLife.SHOP_TILE.x) + absi(tile.y - WorldLife.SHOP_TILE.y) > 4:
		_fail("the work tile is not near the shop: " + str(tile))
	if tile == Vector2i(17, 13):
		_fail("the work tile sits on the training partner: " + str(tile))
	for def: Dictionary in WorldPeople.DEFINITIONS:
		for key: String in ["home", "work", "resting"]:
			if (def[key] as Vector2i) == tile:
				_fail("the work tile is used by a townsperson: " + str(tile))
	if WorldRules.START_TILES.has(tile):
		_fail("the work tile sits on a player start tile: " + str(tile))
	if PathFinder.find(map, Vector2i(16, 14), tile).is_empty():
		_fail("there is no path to the work tile: " + str(tile))


func _test_work_raises_skill_and_refuses() -> void:
	var rules = _work_rules()
	var character := _work_character(rules, "ann")
	var skill_entry: Dictionary = rules.skills.get(WorldWork.SKILL_ID, {})
	if skill_entry.is_empty():
		_fail("the work skill is not in the game skill list: " + WorldWork.SKILL_ID)
		return
	var skill_name := String(skill_entry.get("name", ""))
	if skill_name.is_empty():
		_fail("the work skill has no existing name")
	# Away from the work spot, work says no work here and adds nothing.
	rules.players["ann"]["x"] = 2
	rules.players["ann"]["y"] = 25
	var before_away := _work_snapshot(rules, "ann")
	var work_before := JSON.stringify(rules.players["ann"].get("work", {}))
	var away: Dictionary = rules.handle("ann", "work", {}, 0)
	if String(away.get("ignored", "")) != WorldWork.NO_WORK_LINE:
		_fail("work away from the work spot was not refused: " + str(away.get("ignored", "")))
	if bool(away.get("changed", true)):
		_fail("work away from the work spot was marked as changed")
	if (
		_work_snapshot(rules, "ann") != before_away
		or JSON.stringify(rules.players["ann"].get("work", {})) != work_before
	):
		_fail("work away from the work spot changed the character")
	# Exactly 4 tiles from the work spot works, like trade reach.
	rules.players["ann"]["x"] = WorldWork.WORK_TILE.x
	rules.players["ann"]["y"] = WorldWork.WORK_TILE.y + WorldWork.WORK_DISTANCE
	var before_uses := RpgSkills.uses_of(character, WorldWork.SKILL_ID)
	var made: Dictionary = rules.handle("ann", "work", {}, 0)
	if String(made.get("ignored", "")) != "" or not bool(made.get("changed", false)):
		_fail("a valid work act was refused: " + str(made.get("ignored", "")))
	var made_line := String(made.get("view", {}).get("line", ""))
	if made_line != WorldWork.work_line(skill_name):
		_fail("the work line is wrong: " + made_line)
	if RpgSkills.uses_of(character, WorldWork.SKILL_ID) != before_uses + 1:
		_fail(
			(
				"one work act did not raise the skill by one use: "
				+ str(RpgSkills.uses_of(character, WorldWork.SKILL_ID))
			)
		)
	if (SkillCaps.state_of(character).get("times", []) as Array).size() != 1:
		_fail("one work act did not count once toward the skill caps")
	if float(rules.players["ann"].get("work", {}).get("last", -1.0)) != rules.now_time:
		_fail("the work time was not saved on the character state")
	# Work again too soon is refused and changes nothing.
	var after_first := _work_snapshot(rules, "ann")
	var work_after_first := JSON.stringify(rules.players["ann"].get("work", {}))
	var soon: Dictionary = rules.handle("ann", "work", {}, 0)
	if String(soon.get("ignored", "")) != WorldWork.TOO_SOON_LINE:
		_fail("working again too soon was not refused: " + str(soon.get("ignored", "")))
	if bool(soon.get("changed", true)):
		_fail("working again too soon was marked as changed")
	if (
		_work_snapshot(rules, "ann") != after_first
		or JSON.stringify(rules.players["ann"].get("work", {})) != work_after_first
	):
		_fail("working again too soon changed the character")
	rules.now_time += WorldWork.WORK_COOLDOWN_SECONDS - 0.01
	var almost: Dictionary = rules.handle("ann", "work", {}, 0)
	if String(almost.get("ignored", "")) != WorldWork.TOO_SOON_LINE:
		_fail("working just before the wait ended was not refused")
	if (
		_work_snapshot(rules, "ann") != after_first
		or JSON.stringify(rules.players["ann"].get("work", {})) != work_after_first
	):
		_fail("working just before the wait ended changed the character")
	# At the end of the wait, work works again and records the second use.
	rules.now_time += 0.01
	var second: Dictionary = rules.handle("ann", "work", {}, 0)
	if String(second.get("ignored", "")) != "" or not bool(second.get("changed", false)):
		_fail("work after the wait was refused: " + str(second.get("ignored", "")))
	if String(second.get("view", {}).get("line", "")) != WorldWork.work_line(skill_name):
		_fail("the second work line is wrong")
	if RpgSkills.uses_of(character, WorldWork.SKILL_ID) != before_uses + 2:
		_fail("the second work act did not record one use")
	if (SkillCaps.state_of(character).get("times", []) as Array).size() != 2:
		_fail("the second work act did not count toward the skill caps")
	if float(rules.players["ann"].get("work", {}).get("last", -1.0)) != rules.now_time:
		_fail("the second work time was not recorded")


func _test_work_cap_and_claims() -> void:
	var rules = _work_rules()
	var character := _work_character(rules, "ann")
	# Fill the rolling hour with real work acts, each after the short wait.
	var made_count := 0
	for i in SkillCaps.HOURLY_CAP:
		if i > 0:
			rules.now_time += WorldWork.WORK_COOLDOWN_SECONDS
		var made: Dictionary = rules.handle("ann", "work", {}, 0)
		if String(made.get("ignored", "")) != "" or not bool(made.get("changed", false)):
			_fail("a work act under the hourly cap was refused: " + str(made.get("ignored", "")))
			break
		made_count += 1
	if made_count != SkillCaps.HOURLY_CAP:
		_fail("only " + str(made_count) + " work acts passed under the hourly cap")
	if RpgSkills.uses_of(character, WorldWork.SKILL_ID) != SkillCaps.HOURLY_CAP:
		_fail("work uses under the cap did not match the acts")
	if (SkillCaps.state_of(character).get("times", []) as Array).size() != SkillCaps.HOURLY_CAP:
		_fail("work acts under the cap did not fill the cap times")
	# Work over the hourly cap shows the existing cap line and gains nothing.
	rules.now_time += WorldWork.WORK_COOLDOWN_SECONDS
	var before_capped := _work_snapshot(rules, "ann")
	var cap_before := JSON.stringify(SkillCaps.state_of(character))
	var capped: Dictionary = rules.handle("ann", "work", {}, 0)
	if String(capped.get("ignored", "")) != "" or not bool(capped.get("changed", false)):
		_fail("work over the hourly cap was refused instead of gaining nothing")
	if String(capped.get("view", {}).get("line", "")) != SkillCaps.CAP_LINE:
		_fail(
			(
				"work over the hourly cap gave no cap line: "
				+ String(capped.get("view", {}).get("line", ""))
			)
		)
	if _work_snapshot(rules, "ann") != before_capped:
		_fail("work over the hourly cap changed the character or items")
	if JSON.stringify(SkillCaps.state_of(character)) != cap_before:
		_fail("work over the hourly cap added a cap use")
	if float(rules.players["ann"].get("work", {}).get("last", -1.0)) != rules.now_time:
		_fail("the capped work act did not take its short wait")
	# The capped act still takes the wait before the next work.
	var work_after_cap := JSON.stringify(rules.players["ann"].get("work", {}))
	var again: Dictionary = rules.handle("ann", "work", {}, 0)
	if String(again.get("ignored", "")) != WorldWork.TOO_SOON_LINE:
		_fail("work after a capped work act was not refused for the wait")
	if (
		_work_snapshot(rules, "ann") != before_capped
		or JSON.stringify(rules.players["ann"].get("work", {})) != work_after_cap
	):
		_fail("refused work after a capped act changed the character")
	# A client cannot set or clear the work state directly.
	for action: String in [
		"set_work", "work_time", "set_work_time", "clear_work", "reset_work", "work_result"
	]:
		var direct: Dictionary = rules.handle("ann", action, {"last": 1.0}, 0)
		if String(direct.get("ignored", "")) == "":
			_fail("a direct work action was accepted: " + action)
	if (
		_work_snapshot(rules, "ann") != before_capped
		or JSON.stringify(rules.players["ann"].get("work", {})) != work_after_cap
	):
		_fail("a direct work action changed the character")


func _ground_rules():
	var rules = _rules()
	rules.join("ann", 1)
	rules.join("bob", 2)
	rules.players["ann"]["x"] = 16
	rules.players["ann"]["y"] = 14
	rules.players["bob"]["x"] = 16
	rules.players["bob"]["y"] = 14
	rules.now_time = 1000.0
	return rules


func _ground_totals(rules, names: Array) -> Dictionary:
	var out := {}
	for who: String in names:
		for entry: Variant in rules.trade.inventory_of(who):
			var id := String(entry)
			out[id] = int(out.get(id, 0)) + 1
		for entry: Variant in rules.bank.bank_of(who):
			var id := String(entry)
			out[id] = int(out.get(id, 0)) + 1
	for pile: Dictionary in rules.ground.view_list():
		var id := String(pile.get("item", ""))
		out[id] = int(out.get(id, 0)) + int(pile.get("count", 0))
	return out


func _ground_view_at(rules, who: String, tile: Vector2i) -> Array:
	var out: Array = []
	for entry: Dictionary in rules.view(who).get("ground_piles", []):
		if int(entry.get("x", -1)) == tile.x and int(entry.get("y", -1)) == tile.y:
			out.append(entry)
	return out


func _test_ground_drop_take_merge_and_view() -> void:
	var rules = _ground_rules()
	rules.trade.set_inventory("ann", ["item-might", "item-might", "item-might", "item-rest"])
	rules.trade.set_inventory("bob", [])
	var tile := Vector2i(16, 14)
	var totals := _ground_totals(rules, ["ann", "bob"])
	# Drop moves two copies from held inventory to one pile on the current tile.
	var dropped: Dictionary = rules.handle(
		"ann", "drop", {"item": "item-might", "count": 2}, 0
	)
	if String(dropped.get("ignored", "")) != "" or not bool(dropped.get("changed", false)):
		_fail("a valid drop was refused: " + str(dropped.get("ignored", "")))
	if rules.trade.inventory_of("ann") != ["item-might", "item-rest"]:
		_fail("a drop left the wrong held inventory: " + str(rules.trade.inventory_of("ann")))
	if rules.ground.count_at(tile, "item-might") != 2:
		_fail("a drop did not put two items on the tile")
	if String(dropped.get("view", {}).get("line", "")) != WorldGround.drop_line("item-might", 2):
		_fail("a drop gave the wrong plain line: " + String(dropped.get("view", {}).get("line", "")))
	var shown := _ground_view_at(rules, "bob", tile)
	if shown.size() != 1:
		_fail("the view does not show the dropped pile: " + str(shown))
	else:
		var entry: Dictionary = shown[0]
		if (
			int(entry.get("x", -1)) != tile.x
			or int(entry.get("y", -1)) != tile.y
			or String(entry.get("item", "")) != "item-might"
			or int(entry.get("count", 0)) != 2
		):
			_fail("the ground view entry is wrong: " + str(entry))
		if entry.size() != 4:
			_fail("the ground view holds more than tile, item id and count: " + str(entry))
	if _ground_totals(rules, ["ann", "bob"]) != totals:
		_fail("a drop changed held plus bank plus ground totals")
	# A second drop of the same item on the same tile merges into one pile.
	var merged: Dictionary = rules.handle("ann", "drop", {"item": "item-might"}, 0)
	if String(merged.get("ignored", "")) != "":
		_fail("a drop with no count was refused: " + str(merged.get("ignored", "")))
	if rules.ground.pile_count(tile) != 1 or rules.ground.count_at(tile, "item-might") != 3:
		_fail("same-tile drops did not merge into one pile: " + str(rules.ground.piles_at(tile)))
	# A different item on the same tile stays a separate pile.
	var other: Dictionary = rules.handle("ann", "drop", {"item": "item-rest", "count": 1}, 0)
	if String(other.get("ignored", "")) != "":
		_fail("a second item drop was refused: " + str(other.get("ignored", "")))
	if rules.ground.pile_count(tile) != 2:
		_fail("different items on one tile did not stay separate piles")
	if rules.ground.count_at(tile, "item-might") != 3 or rules.ground.count_at(tile, "item-rest") != 1:
		_fail("separate piles on one tile hold the wrong counts")
	var both := _ground_view_at(rules, "bob", tile)
	if both.size() != 2:
		_fail("the view does not show both piles on the tile: " + str(both))
	if _ground_totals(rules, ["ann", "bob"]) != totals:
		_fail("merged or separate drops changed totals")
	# Take moves copies back from the tile into held inventory.
	var taken: Dictionary = rules.handle(
		"ann", "take", {"item": "item-might", "count": 2}, 0
	)
	if String(taken.get("ignored", "")) != "" or not bool(taken.get("changed", false)):
		_fail("a valid take was refused: " + str(taken.get("ignored", "")))
	if rules.trade.count_item("ann", "item-might") != 2:
		_fail("a take did not move two items into held inventory")
	if rules.ground.count_at(tile, "item-might") != 1:
		_fail("a take removed the wrong count from the pile")
	if String(taken.get("view", {}).get("line", "")) != WorldGround.take_line("item-might", 2):
		_fail("a take gave the wrong plain line")
	# A count over the pile takes only what is there.
	var over: Dictionary = rules.handle(
		"ann", "take", {"item": "item-might", "count": 5}, 0
	)
	if String(over.get("ignored", "")) != "":
		_fail("taking more than the pile holds was refused: " + str(over.get("ignored", "")))
	if rules.trade.count_item("ann", "item-might") != 3 or rules.ground.count_at(tile, "item-might") != 0:
		_fail("taking over the pile count did not move exactly the pile")
	var last: Dictionary = rules.handle("ann", "take", {"item": "item-rest"}, 0)
	if String(last.get("ignored", "")) != "":
		_fail("a default take was refused: " + str(last.get("ignored", "")))
	if not rules.ground.view_list().is_empty():
		_fail("the tile still holds piles after taking everything: " + str(rules.ground.view_list()))
	if _ground_totals(rules, ["ann", "bob"]) != totals:
		_fail("drop and take round trip changed totals")
	# Default count on drop and take moves exactly one copy each way.
	rules.handle("ann", "drop", {"item": "item-might"}, 0)
	if rules.ground.count_at(tile, "item-might") != 1 or rules.trade.count_item("ann", "item-might") != 2:
		_fail("a default drop did not move one copy")
	rules.handle("ann", "take", {"item": "item-might"}, 0)
	if not rules.ground.view_list().is_empty() or rules.trade.count_item("ann", "item-might") != 3:
		_fail("a default take did not move one copy")
	if _ground_totals(rules, ["ann", "bob"]) != totals:
		_fail("default drop and take changed totals")


func _test_ground_refusals_limits_and_bank() -> void:
	var rules = _ground_rules()
	rules.trade.set_inventory("ann", ["item-might", "item-might", "item-rest"])
	rules.bank.set_bank("ann", ["item-wits"])
	rules.party["items"] = ["item-might", "item-rest"]
	var tile := Vector2i(16, 14)
	var totals := _ground_totals(rules, ["ann", "bob"])
	for bad_count: Variant in [0, -1, "abc", "1.5", 2.5, "0", true]:
		for action: String in ["drop", "take"]:
			var bad: Dictionary = rules.handle(
				"ann", action, {"item": "item-might", "count": bad_count}, 0
			)
			if String(bad.get("ignored", "")) != WorldGround.NOT_NUMBER_LINE:
				_fail("a bad " + action + " count was not refused: " + str(bad_count))
			if bool(bad.get("changed", true)):
				_fail("a bad " + action + " count changed the state")
	if rules.ground.view_list() != []:
		_fail("a bad count left a ground pile")
	# Banked items are not held and never drop.
	var banked: Dictionary = rules.handle("ann", "drop", {"item": "item-wits", "count": 1}, 0)
	if String(banked.get("ignored", "")) != WorldGround.NO_ITEM_LINE:
		_fail("a banked item was not refused on drop: " + str(banked.get("ignored", "")))
	if rules.bank.bank_of("ann") != ["item-wits"] or rules.ground.count_at(tile, "item-wits") != 0:
		_fail("a refused banked drop touched the bank or ground")
	var too_many: Dictionary = rules.handle("ann", "drop", {"item": "item-might", "count": 3}, 0)
	if String(too_many.get("ignored", "")) != WorldGround.NO_ITEM_LINE:
		_fail("dropping more copies than held was accepted")
	var nothing: Dictionary = rules.handle("ann", "take", {"item": "item-might", "count": 1}, 0)
	if String(nothing.get("ignored", "")) != WorldGround.NOTHING_LINE:
		_fail("taking from an empty tile was not refused: " + str(nothing.get("ignored", "")))
	if bool(nothing.get("changed", true)):
		_fail("a refused take marked a change")
	if _ground_totals(rules, ["ann", "bob"]) != totals:
		_fail("missing-item refusals changed totals")
	# Take works on the player's own tile only, not within reach.
	rules.handle("ann", "drop", {"item": "item-rest", "count": 1}, 0)
	rules.players["ann"]["x"] = 16
	rules.players["ann"]["y"] = 15
	var away: Dictionary = rules.handle("ann", "take", {"item": "item-rest", "count": 1}, 0)
	if String(away.get("ignored", "")) != WorldGround.NOTHING_LINE:
		_fail("taking from another tile was not refused: " + str(away.get("ignored", "")))
	if rules.ground.count_at(tile, "item-rest") != 1:
		_fail("a take on another tile took the pile")
	if _ground_totals(rules, ["ann", "bob"]) != totals:
		_fail("an out-of-tile take changed totals")
	# A full tile refuses a new item pile and leaves the held item alone.
	var full_tile := Vector2i(16, 15)
	for i in WorldGround.MAX_PILES_PER_TILE:
		rules.ground.add_items(full_tile, "pile-" + str(i), 1)
	if rules.ground.pile_count(full_tile) != WorldGround.MAX_PILES_PER_TILE:
		_fail("the test tile did not fill to the named pile limit")
	rules.trade.set_inventory("ann", ["item-rest"])
	var fill_totals := _ground_totals(rules, ["ann", "bob"])
	var full_drop: Dictionary = rules.handle("ann", "drop", {"item": "item-rest", "count": 1}, 0)
	if String(full_drop.get("ignored", "")) != WorldGround.TILE_FULL_LINE:
		_fail("a drop on a full tile was not refused: " + str(full_drop.get("ignored", "")))
	if bool(full_drop.get("changed", true)):
		_fail("a full-tile drop marked a change")
	if rules.trade.inventory_of("ann") != ["item-rest"] or rules.ground.pile_count(full_tile) != WorldGround.MAX_PILES_PER_TILE:
		_fail("a refused full-tile drop changed inventory or piles")
	if _ground_totals(rules, ["ann", "bob"]) != fill_totals:
		_fail("a full-tile refusal changed totals")
	# A same-item merge still works on a full tile.
	rules.trade.set_inventory("ann", ["pile-0"])
	var merge_full: Dictionary = rules.handle("ann", "drop", {"item": "pile-0", "count": 1}, 0)
	if String(merge_full.get("ignored", "")) != "":
		_fail("merging into an existing pile on a full tile was refused: " + str(merge_full.get("ignored", "")))
	if rules.ground.pile_count(full_tile) != WorldGround.MAX_PILES_PER_TILE or rules.ground.count_at(full_tile, "pile-0") != 2:
		_fail("a merge on a full tile changed the pile count or item count")
	# The held count limit refuses a take with no room and moves nothing.
	var room_tile := Vector2i(16, 16)
	rules.ground.add_items(room_tile, "item-rest", 2)
	rules.players["ann"]["x"] = room_tile.x
	rules.players["ann"]["y"] = room_tile.y
	var packed: Array = []
	for i in WorldGround.MAX_HELD_ITEMS:
		packed.append("item-might")
	rules.trade.set_inventory("ann", packed)
	var room_totals := _ground_totals(rules, ["ann", "bob"])
	var no_room: Dictionary = rules.handle("ann", "take", {"item": "item-rest", "count": 1}, 0)
	if String(no_room.get("ignored", "")) != WorldGround.NO_ROOM_LINE:
		_fail("a take with full hands was not refused with no room: " + str(no_room.get("ignored", "")))
	if bool(no_room.get("changed", true)):
		_fail("a no-room take marked a change")
	if rules.trade.inventory_of("ann").size() != WorldGround.MAX_HELD_ITEMS:
		_fail("a no-room take changed held inventory")
	if rules.ground.count_at(room_tile, "item-rest") != 2:
		_fail("a no-room take removed items from the pile")
	if _ground_totals(rules, ["ann", "bob"]) != room_totals:
		_fail("a no-room take changed totals")
	# One free slot lets exactly one copy in.
	rules.trade.set_inventory("ann", packed.slice(0, WorldGround.MAX_HELD_ITEMS - 1))
	room_totals = _ground_totals(rules, ["ann", "bob"])
	var one_room: Dictionary = rules.handle("ann", "take", {"item": "item-rest", "count": 1}, 0)
	if String(one_room.get("ignored", "")) != "":
		_fail("a take into the last free slot was refused: " + str(one_room.get("ignored", "")))
	if rules.trade.inventory_of("ann").size() != WorldGround.MAX_HELD_ITEMS or rules.ground.count_at(room_tile, "item-rest") != 1:
		_fail("a take into the last free slot moved the wrong count")
	if _ground_totals(rules, ["ann", "bob"]) != room_totals:
		_fail("a take into the last free slot changed totals")
	# Direct ground set actions are refused and touch nothing.
	for action: String in ["set_ground", "set_ground_items", "clear_ground", "give_ground_item"]:
		var direct: Dictionary = rules.handle("ann", action, {"item": "item-might", "count": 1}, 0)
		if String(direct.get("ignored", "")) != WorldTrade.SERVER_OWNS_ITEMS:
			_fail("a direct ground action was accepted: " + action)
	if rules.ground.count_at(room_tile, "item-rest") != 1:
		_fail("a direct ground action changed the piles")


func _test_ground_fight_totals_and_second_player() -> void:
	var rules = _ground_rules()
	var tile := Vector2i(16, 14)
	rules.trade.set_inventory("ann", ["item-might", "item-rest"])
	rules.trade.set_inventory("bob", ["item-wits"])
	rules.bank.set_bank("ann", ["item-wits"])
	rules.bank.set_bank("bob", ["item-rest"])
	rules.party["items"] = ["item-might", "item-rest"]
	var totals := _ground_totals(rules, ["ann", "bob"])
	# Bob leaves a pile and Ann takes it; then Ann leaves a pile and Bob takes it.
	var bob_drop: Dictionary = rules.handle("bob", "drop", {"item": "item-wits", "count": 1}, 0)
	if String(bob_drop.get("ignored", "")) != "":
		_fail("the second player's drop was refused: " + str(bob_drop.get("ignored", "")))
	var ann_take: Dictionary = rules.handle("ann", "take", {"item": "item-wits", "count": 1}, 0)
	if String(ann_take.get("ignored", "")) != "":
		_fail("another player could not take a pile left on the tile: " + str(ann_take.get("ignored", "")))
	if rules.trade.count_item("ann", "item-wits") != 1 or rules.ground.view_list() != []:
		_fail("a second-player take moved the wrong items")
	if _ground_totals(rules, ["ann", "bob"]) != totals:
		_fail("a second-player take changed totals")
	var ann_drop: Dictionary = rules.handle("ann", "drop", {"item": "item-rest", "count": 1}, 0)
	if String(ann_drop.get("ignored", "")) != "":
		_fail("Ann could not leave a pile for Bob: " + str(ann_drop.get("ignored", "")))
	var bob_take: Dictionary = rules.handle("bob", "take", {"item": "item-rest", "count": 1}, 0)
	if String(bob_take.get("ignored", "")) != "":
		_fail("Bob could not take Ann's pile on the same tile: " + str(bob_take.get("ignored", "")))
	if rules.trade.count_item("bob", "item-rest") != 1 or rules.ground.view_list() != []:
		_fail("Bob's take moved the wrong items")
	if _ground_totals(rules, ["ann", "bob"]) != totals:
		_fail("drop and take between two players changed totals")
	# During an open fight, drop and take are refused with the existing line and
	# change neither held items nor piles.
	rules.handle("ann", "drop", {"item": "item-might", "count": 1}, 0)
	rules.players["ann"]["x"] = 17
	rules.players["ann"]["y"] = 13
	rules.fixed_fight_seed = 1
	var started: Dictionary = rules.handle("ann", "start_fight", {"target": "npc"}, 0)
	if String(started.get("ignored", "")) != "" or (started.get("view", {}).get("fight", {}) as Dictionary).is_empty():
		_fail("the ground fight-refusal check could not start a fight: " + str(started.get("ignored", "")))
		return
	var before_inv: Array = rules.trade.inventory_of("ann").duplicate()
	var before_piles: Array = rules.ground.view_list().duplicate(true)
	for action: String in ["drop", "drop_item", "take"]:
		var blocked: Dictionary = rules.handle(
			"ann", action, {"item": "item-might", "count": 1}, 0
		)
		if String(blocked.get("ignored", "")) != "already in a fight" and String(blocked.get("ignored", "")) != WorldRules.ALREADY_FIGHTING_LINE:
			_fail("a " + action + " during an open fight gave the wrong line: " + str(blocked.get("ignored", "")))
		if bool(blocked.get("changed", true)):
			_fail("a " + action + " during an open fight marked a change")
	if rules.trade.inventory_of("ann") != before_inv or rules.ground.view_list() != before_piles:
		_fail("a refused drop or take during a fight changed items or piles")
	if _ground_totals(rules, ["ann", "bob"]) != totals:
		_fail("a refused drop or take during a fight changed totals")
	rules.handle("ann", "fight_leave", {}, 0)


func _test_client_view_shows_ground_piles() -> void:
	var rules = _ground_rules()
	rules.trade.set_inventory("ann", ["item-wits", "item-wits"])
	var cut: Dictionary = rules.handle("ann", "drop", {"item": "item-wits", "count": 2}, 0)
	if String(cut.get("ignored", "")) != "":
		_fail("the client-view drop was refused: " + str(cut.get("ignored", "")))
	var view: Dictionary = rules.view("bob")
	var view_node = TownViewScene.instantiate()
	root.add_child(view_node)
	view_node.set_view(view)
	if view_node.ground_piles.size() != 1:
		_fail("the client town view did not show the ground pile: " + str(view_node.ground_piles))
	else:
		var pile: Dictionary = view_node.ground_piles[0]
		if (
			int(pile.get("x", -1)) != 16
			or int(pile.get("y", -1)) != 14
			or String(pile.get("item", "")) != "item-wits"
			or int(pile.get("count", 0)) != 2
		):
			_fail("the client town view pile is wrong: " + str(pile))
		if pile.size() != 4:
			_fail("the client keeps more than tile, item id and count: " + str(pile))
	view_node.set_view(
		{
			"world": view.get("world", {}),
			"ground_piles": [
				{"x": 16, "y": 14, "item": "item-wits", "count": 2, "owner": "ann"}
			],
		}
	)
	if view_node.ground_piles.size() != 1 or view_node.ground_piles[0].size() != 4:
		_fail("the client kept an owner or extra field from a ground pile")
	view_node.set_view({"world": view.get("world", {}), "ground_piles": []})
	if not view_node.ground_piles.is_empty():
		_fail("the client kept ground piles after the server sent none")
	view_node.queue_free()


func _test_service_tile_constants_match_server() -> void:
	if TownViewScript.BANK_TILE != WorldBank.BANK_TILE:
		_fail(
			"the client bank tile drifted from the server: "
			+ str(TownViewScript.BANK_TILE)
			+ " vs "
			+ str(WorldBank.BANK_TILE)
		)
	if TownViewScript.WORK_TILE != WorldWork.WORK_TILE:
		_fail(
			"the client work tile drifted from the server: "
			+ str(TownViewScript.WORK_TILE)
			+ " vs "
			+ str(WorldWork.WORK_TILE)
		)
	if TownViewScript.REST_TILE != WorldRest.REST_TILE:
		_fail(
			"the client rest tile drifted from the server: "
			+ str(TownViewScript.REST_TILE)
			+ " vs "
			+ str(WorldRest.REST_TILE)
		)
	if TownViewScript.SHOP_TILE != WorldLife.SHOP_TILE:
		_fail(
			"the client shop tile drifted from the server: "
			+ str(TownViewScript.SHOP_TILE)
			+ " vs "
			+ str(WorldLife.SHOP_TILE)
		)
	if TownViewScript.SHOP_TILE != Vector2i(27, 13):
		_fail("the shop tile is not the fixed 27, 13 tile: " + str(TownViewScript.SHOP_TILE))
	if TownViewScript.SHOP_HINT_DISTANCE != WorldShop.SHOP_DISTANCE:
		_fail(
			"the client shop hint reach drifted from the server shop reach: "
			+ str(TownViewScript.SHOP_HINT_DISTANCE)
			+ " vs "
			+ str(WorldShop.SHOP_DISTANCE)
		)
	var rules = _rules()
	if rules.rest_tile() != WorldRest.REST_TILE:
		_fail("the server rest tile does not match the rest module: " + str(rules.rest_tile()))
	if rules.shop_tile() != WorldLife.SHOP_TILE:
		_fail("the server shop tile does not match the shop module: " + str(rules.shop_tile()))
	var map = MapLoader.new()
	if not map.load_file(TOWN):
		_fail("the town map does not load for the rest drift check: " + str(map.errors))
	elif map.rest != WorldRest.REST_TILE:
		_fail("the town map rest header drifted from the server: " + str(map.rest))
	var header := "# rest: " + str(WorldRest.REST_TILE.x) + " " + str(WorldRest.REST_TILE.y)
	if FileAccess.get_file_as_string(TOWN).find(header) < 0:
		_fail("the town map file has no plain rest header line: " + header)


func _test_service_markers_and_hints() -> void:
	var map = MapLoader.new()
	if not map.load_file(TOWN):
		_fail("the town map does not load for the service marker check: " + str(map.errors))
		return
	var palette = Palette.new()
	palette.load_file()
	for tile: Vector2i in [
		TownViewScript.BANK_TILE,
		TownViewScript.WORK_TILE,
		TownViewScript.REST_TILE,
		TownViewScript.SHOP_TILE,
	]:
		if not map.walkable(tile.x, tile.y):
			_fail("a service spot tile is blocked: " + str(tile))
		if TownViewScript.OBJECTS.has(map.tile_at(tile.x, tile.y)):
			_fail("a service spot tile holds blocking art: " + str(tile))
		var shapes: Array = TownViewScript.service_marker_shapes(tile)
		if shapes.is_empty():
			_fail("the client has no marker shapes for " + str(tile))
		for raw: Variant in shapes:
			if typeof(raw) != TYPE_DICTIONARY:
				_fail("a service marker shape is not a dictionary")
				continue
			var shape: Dictionary = raw
			var bounds: Rect2 = shape.get("bounds", Rect2())
			if bounds.size.x <= 0.0 or bounds.size.y <= 0.0:
				_fail("a service marker shape has no size at " + str(tile))
			if (
				bounds.position.x < 0.0
				or bounds.position.y < 0.0
				or bounds.end.x > 1.0
				or bounds.end.y > 1.0
			):
				_fail("a service marker shape leaves its tile at " + str(tile))
			if not palette.has(String(shape.get("color", ""))):
				_fail("a service marker uses a missing palette colour: " + str(shape))
	if (
		JSON.stringify(TownViewScript.service_marker_shapes(TownViewScript.BANK_TILE))
		== JSON.stringify(TownViewScript.service_marker_shapes(TownViewScript.WORK_TILE))
	):
		_fail("the bank and work spot markers are not different")
	if (
		JSON.stringify(TownViewScript.service_marker_shapes(TownViewScript.REST_TILE))
		== JSON.stringify(TownViewScript.service_marker_shapes(TownViewScript.BANK_TILE))
		or JSON.stringify(TownViewScript.service_marker_shapes(TownViewScript.REST_TILE))
		== JSON.stringify(TownViewScript.service_marker_shapes(TownViewScript.WORK_TILE))
	):
		_fail("the rest spot marker is not different from the bank and work spot markers")
	if (
		TownViewScript.service_marker_shapes(TownViewScript.SHOP_TILE).is_empty()
		or JSON.stringify(TownViewScript.service_marker_shapes(TownViewScript.SHOP_TILE))
		== JSON.stringify(TownViewScript.service_marker_shapes(TownViewScript.BANK_TILE))
		or JSON.stringify(TownViewScript.service_marker_shapes(TownViewScript.SHOP_TILE))
		== JSON.stringify(TownViewScript.service_marker_shapes(TownViewScript.WORK_TILE))
		or JSON.stringify(TownViewScript.service_marker_shapes(TownViewScript.SHOP_TILE))
		== JSON.stringify(TownViewScript.service_marker_shapes(TownViewScript.REST_TILE))
	):
		_fail("the shop marker is not different from the bank, work and rest spot markers")
	var view_text := FileAccess.get_file_as_string("res://world/town_view.gd")
	var draw_start := view_text.find("func _draw() -> void:")
	if draw_start < 0:
		_fail("the town view has no _draw function")
	else:
		var draw_end := view_text.find("\nfunc ", draw_start + 1)
		var draw_body := (
			view_text.substr(draw_start)
			if draw_end < 0
			else view_text.substr(draw_start, draw_end - draw_start)
		)
		if draw_body.find("_draw_service_marks(origin)") < 0:
			_fail("the town view does not draw the service markers")
	var clock := {"day": 1, "minute": 400, "clock": "day 1, 6:40", "weather": "clear"}
	var view_node = TownViewScene.instantiate()
	root.add_child(view_node)
	view_node.set_view(
		{
			"world": clock,
			"you": {"x": TownViewScript.BANK_TILE.x, "y": TownViewScript.BANK_TILE.y},
		}
	)
	if view_node.service_hint() != TownViewScript.BANK_HINT:
		_fail("the bank hint did not show on the bank tile: " + view_node.service_hint())
	view_node.set_view(
		{
			"world": clock,
			"you": {"x": TownViewScript.BANK_TILE.x + 1, "y": TownViewScript.BANK_TILE.y},
		}
	)
	if view_node.service_hint() != TownViewScript.BANK_HINT:
		_fail("the bank hint did not show within one tile: " + view_node.service_hint())
	view_node.set_view(
		{
			"world": clock,
			"you": {"x": TownViewScript.BANK_TILE.x + 2, "y": TownViewScript.BANK_TILE.y},
		}
	)
	if not view_node.service_hint().is_empty():
		_fail("the bank hint showed two tiles away: " + view_node.service_hint())
	view_node.set_view(
		{
			"world": clock,
			"you": {"x": TownViewScript.WORK_TILE.x, "y": TownViewScript.WORK_TILE.y},
		}
	)
	if view_node.service_hint() != TownViewScript.WORK_HINT:
		_fail("the work hint did not show on the work spot: " + view_node.service_hint())
	view_node.set_view(
		{
			"world": clock,
			"you": {"x": TownViewScript.WORK_TILE.x, "y": TownViewScript.WORK_TILE.y - 1},
		}
	)
	if view_node.service_hint() != TownViewScript.WORK_HINT:
		_fail("the work hint did not show within one tile: " + view_node.service_hint())
	view_node.set_view(
		{
			"world": clock,
			"you": {"x": TownViewScript.REST_TILE.x, "y": TownViewScript.REST_TILE.y},
		}
	)
	if view_node.service_hint() != TownViewScript.REST_HINT:
		_fail("the rest hint did not show on the rest spot: " + view_node.service_hint())
	view_node.set_view(
		{
			"world": clock,
			"you": {"x": TownViewScript.REST_TILE.x + 1, "y": TownViewScript.REST_TILE.y},
		}
	)
	if view_node.service_hint() != TownViewScript.REST_HINT:
		_fail("the rest hint did not show within one tile: " + view_node.service_hint())
	view_node.set_view(
		{
			"world": clock,
			"you": {"x": TownViewScript.SHOP_TILE.x, "y": TownViewScript.SHOP_TILE.y},
		}
	)
	if view_node.service_hint() != TownViewScript.SHOP_HINT:
		_fail("the shop hint did not show on the shop tile: " + view_node.service_hint())
	view_node.set_view(
		{
			"world": clock,
			"you": {
				"x": TownViewScript.SHOP_TILE.x + TownViewScript.SHOP_HINT_DISTANCE,
				"y": TownViewScript.SHOP_TILE.y,
			},
		}
	)
	if view_node.service_hint() != TownViewScript.SHOP_HINT:
		_fail("the shop hint did not show at 4 tiles: " + view_node.service_hint())
	view_node.set_view(
		{
			"world": clock,
			"you": {
				"x": TownViewScript.SHOP_TILE.x + TownViewScript.SHOP_HINT_DISTANCE + 1,
				"y": TownViewScript.SHOP_TILE.y,
			},
		}
	)
	if not view_node.service_hint().is_empty():
		_fail("the shop hint showed at 5 tiles: " + view_node.service_hint())
	view_node.set_view({"world": clock, "you": {"x": 16, "y": 14}})
	if not view_node.service_hint().is_empty():
		_fail("a service hint showed away from every spot: " + view_node.service_hint())
	view_node.queue_free()


func _rest_spot_rules(health := 4):
	var rules = _rules()
	rules.join("ann", 1)
	rules.join("bob", 2)
	rules.now_time = 1000.0
	var role := String(rules.players["ann"]["role"])
	rules.party["health"][role] = health
	for who: String in ["ann", "bob"]:
		rules.players[who]["map"] = WorldRules.TOWN_MAP
		rules.players[who]["path"] = []
		rules.players[who]["page"] = false
		rules.players[who]["work"] = {}
		rules.players[who]["resting"] = false
		rules.players[who]["rest_elapsed"] = 0.0
	rules.players["ann"]["x"] = WorldRest.REST_TILE.x
	rules.players["ann"]["y"] = WorldRest.REST_TILE.y
	rules.players["bob"]["x"] = WorldRest.REST_TILE.x + 1
	rules.players["bob"]["y"] = WorldRest.REST_TILE.y
	return rules


func _test_rest_tile_is_free_near_market_and_home() -> void:
	var map = MapLoader.new()
	if not map.load_file(TOWN):
		_fail("the town map does not load for the rest tile check: " + str(map.errors))
		return
	var tile: Vector2i = WorldRest.REST_TILE
	var rules = _rules()
	if rules.rest_tile() != tile:
		_fail("the server rest tile does not match the rest module")
	if not map.walkable(tile.x, tile.y):
		_fail("the rest tile is not free and walkable: " + str(tile))
	if tile == map.mark or tile == map.gate:
		_fail("the rest tile sits on the marked chapter tile or the gate: " + str(tile))
	if tile == WorldLife.MARKET_TILE or tile == WorldLife.SHOP_TILE:
		_fail("the rest tile sits on the market or shop: " + str(tile))
	if tile == WorldBank.BANK_TILE or tile == WorldWork.WORK_TILE:
		_fail("the rest tile sits on the bank or work spot: " + str(tile))
	if tile == Vector2i(18, 14):
		_fail("the rest tile sits on the board: " + str(tile))
	for start: Vector2i in WorldRules.START_TILES:
		if tile == start:
			_fail("the rest tile sits on a start tile: " + str(tile))
	for def: Dictionary in WorldPeople.DEFINITIONS:
		for key: String in ["home", "work", "resting"]:
			if (def[key] as Vector2i) == tile:
				_fail("the rest tile is used by a townsperson: " + str(tile))
	if absi(tile.x - WorldLife.MARKET_TILE.x) + absi(tile.y - WorldLife.MARKET_TILE.y) > 4:
		_fail("the rest tile is not near the market: " + str(tile))
	if absi(tile.x - 16) + absi(tile.y - 14) > 4:
		_fail("the rest tile is not near the home start area: " + str(tile))
	if PathFinder.find(map, Vector2i(16, 14), tile).is_empty():
		_fail("there is no path to the rest tile: " + str(tile))


func _test_rest_full_recovery_by_ticks_and_no_skill_gain() -> void:
	var rules = _rest_spot_rules(4)
	var role := String(rules.players["ann"]["role"])
	var before_character := JSON.stringify(rules.party.get("characters", {}))
	var before_state := {
		"map": String(rules.players["ann"]["map"]),
		"x": int(rules.players["ann"]["x"]),
		"y": int(rules.players["ann"]["y"]),
	}
	var conf: Dictionary = WorldRest.load_config()
	if conf.is_empty() or not WorldRest.is_plain_timer(conf):
		_fail("rest.json is missing or not a plain server timer")
		return
	var step := WorldRest.seconds_per_tick(conf)
	var gain := WorldRest.health_per_tick(conf)
	var full: int = rules._full_health("ann")
	if int(rules.view("ann").get("health_max", -1)) != full:
		_fail("the view health_max does not match full health")
	if int(rules.view("ann").get("health", -1)) != 4:
		_fail("the view health does not show the saved health")
	var started: Dictionary = rules.handle("ann", "rest", {}, 0)
	if String(started.get("ignored", "")) != "" or not bool(started.get("changed", false)):
		_fail("rest on the rest tile was refused: " + str(started.get("ignored", "")))
		return
	var rest_view: Dictionary = rules.view("ann")
	if not bool(rest_view.get("resting", false)) or String(rest_view.get("line", "")) != WorldRest.START_LINE:
		_fail("rest did not start with the plain line: " + str(rest_view.get("line", "")))
	if int(rest_view.get("health", 0)) != 4 or int(rest_view.get("health_max", 0)) != full:
		_fail("rest changed health on start")
	if not (rest_view.get("path", []) as Array).is_empty():
		_fail("rest left a walk path on start")
	rules.advance_rest(step * 0.5)
	if rules._health_of("ann") != 4:
		_fail("rest healed before a full tick")
	rules.advance_rest(step * 0.5 + 0.001)
	var after_one: int = rules._health_of("ann")
	var expected_one := mini(full, 4 + gain)
	if after_one != expected_one:
		_fail("one rest tick healed the wrong amount: " + str(after_one))
	var one_view: Dictionary = rules.view("ann")
	if after_one >= full:
		if bool(one_view.get("resting", false)) or String(one_view.get("line", "")) != WorldRest.finish_line(full, full):
			_fail("reaching full health did not end rest with the finish line: " + str(one_view.get("line", "")))
	elif not bool(one_view.get("resting", false)) or String(one_view.get("line", "")) != WorldRest.tick_line(after_one - 4, after_one, full):
		_fail("rest tick line is wrong: " + str(one_view.get("line", "")))
	var guard := 0
	while bool(rules.players["ann"].get("resting", false)) and guard < 100:
		guard += 1
		var before: int = rules._health_of("ann")
		rules.advance_rest(step + 0.0001)
		var now: int = rules._health_of("ann")
		var tick_view: Dictionary = rules.view("ann")
		if now <= before:
			_fail("a rest tick did not raise health")
			break
		if now > full:
			_fail("rest raised health above full health: " + str(now) + " of " + str(full))
		if now >= full:
			if bool(tick_view.get("resting", false)) or String(tick_view.get("line", "")) != WorldRest.finish_line(full, full):
				_fail("reaching full health did not end rest on its own: " + str(tick_view.get("line", "")))
		elif String(tick_view.get("line", "")) != WorldRest.tick_line(now - before, now, full):
			_fail("a rest tick line is wrong: " + str(tick_view.get("line", "")))
	if rules._health_of("ann") != full or bool(rules.view("ann").get("resting", false)):
		_fail("rest did not reach full health and stop: " + str(rules._health_of("ann")))
	rules.advance_rest(step * 2.0)
	if rules._health_of("ann") != full:
		_fail("rest kept healing after full health")
	var after_view: Dictionary = rules.view("ann")
	if int(after_view.get("health", 0)) != full or bool(after_view.get("resting", false)):
		_fail("the view after full rest is wrong")
	var after_you: Dictionary = after_view.get("you", {})
	if (
		String(after_view.get("map", "")) != String(before_state["map"])
		or int(after_you.get("x", -1)) != int(before_state["x"])
		or int(after_you.get("y", -1)) != int(before_state["y"])
	):
		_fail("rest moved the player")
	if not (after_view.get("path", []) as Array).is_empty():
		_fail("rest left a walk path")
	if JSON.stringify(rules.party.get("characters", {})) != before_character:
		_fail("rest changed skills, experience or character progress")
	if rules._health_of("ann") != int(rules.party["health"][role]):
		_fail("rest did not use the saved character health field")


func _test_rest_interrupt_case(kind: String) -> void:
	var conf: Dictionary = WorldRest.load_config()
	if conf.is_empty():
		_fail("rest.json is missing for the interrupt test")
		return
	var step := WorldRest.seconds_per_tick(conf)
	var rules = _rest_spot_rules(4)
	if kind == "trade" or kind == "ground":
		rules.trade.set_inventory("ann", ["item-might"])
	if kind == "incoming_trade":
		rules.trade.set_inventory("bob", ["item-might"])
	var started: Dictionary = rules.handle("ann", "rest", {}, 0)
	if String(started.get("ignored", "")) != "":
		_fail("rest did not start for interrupt " + kind + ": " + str(started.get("ignored", "")))
		return
	var before: int = rules._health_of("ann")
	rules.advance_rest(step * 0.5)
	if rules._health_of("ann") != before:
		_fail("rest healed before the interrupted tick for " + kind)
		return
	match kind:
		"command":
			rules.handle("ann", "who", {}, 0)
		"move_command":
			rules.handle("ann", "walk", {"to": {"x": 13, "y": 14}}, 0)
		"move_step":
			rules.players["ann"]["path"] = [Vector2i(13, 14)]
			rules.step()
		"trade":
			rules.handle("ann", "trade_offer", {"target": "bob", "items": ["item-might"]}, 0)
		"incoming_trade":
			rules.handle("bob", "trade_offer", {"target": "ann", "items": ["item-might"]}, 0)
		"bank":
			rules.handle("ann", "bank", {}, 0)
		"work":
			rules.handle("ann", "work", {}, 0)
		"ground":
			rules.handle("ann", "drop", {"item": "item-might"}, 0)
		"gate_move":
			rules.players["ann"]["map"] = WorldRules.TOWN_MAP
			rules.players["ann"]["x"] = 19
			rules.players["ann"]["y"] = 28
			rules.players["ann"]["path"] = [Vector2i(19, 29)]
			rules.step()
		"fight_start":
			rules.handle("ann", "start_fight", {"target": "npc"}, 0)
		"challenge_received":
			rules.handle("bob", "fight_challenge", {"target": "ann"}, 0)
		"disconnect":
			rules.leave("ann")
		"stop":
			rules.handle("ann", "stop", {}, 0)
		_:
			_fail("unknown rest interrupt case " + kind)
			return
	var p: Dictionary = rules.players["ann"]
	if bool(p.get("resting", false)):
		_fail("rest did not end on interrupt " + kind)
	if rules._health_of("ann") != before:
		_fail("interrupt " + kind + " gave health for the interrupted tick")
	rules.advance_rest(step * 2.0)
	if rules._health_of("ann") != before:
		_fail("interrupt " + kind + " kept healing after rest ended")
	if kind == "gate_move" and String(rules.players["ann"].get("map", "")) != WorldRules.WILD_MAP:
		_fail("the gate move interrupt did not move to wild")
	if kind == "challenge_received" and String(rules.view("bob").get("challenge", {}).get("to", "")) != "ann":
		_fail("the challenge interrupt did not store the challenge")


func _test_rest_interrupts_block_tick_gain() -> void:
	for kind: String in [
		"command",
		"move_command",
		"move_step",
		"trade",
		"incoming_trade",
		"bank",
		"work",
		"ground",
		"gate_move",
		"fight_start",
		"challenge_received",
		"disconnect",
		"stop",
	]:
		_test_rest_interrupt_case(kind)


func _test_rest_refusals_change_nothing_and_wild_fails() -> void:
	# Away from the rest tile.
	var rules = _rest_spot_rules(4)
	rules.players["ann"]["x"] = 16
	rules.players["ann"]["y"] = 14
	var before: int = rules._health_of("ann")
	var away: Dictionary = rules.handle("ann", "rest", {}, 0)
	if String(away.get("ignored", "")) != WorldRest.NO_REST_LINE:
		_fail("rest away from the rest tile was not refused: " + str(away.get("ignored", "")))
	if rules._health_of("ann") != before or bool(rules.view("ann").get("resting", false)):
		_fail("a refused rest away from the tile changed health or state")
	# On the wild map, even on the same coordinates.
	rules = _rest_spot_rules(4)
	rules.players["ann"]["map"] = WorldRules.WILD_MAP
	rules.players["ann"]["x"] = WorldRest.REST_TILE.x
	rules.players["ann"]["y"] = WorldRest.REST_TILE.y
	before = rules._health_of("ann")
	var wild: Dictionary = rules.handle("ann", "rest", {}, 0)
	if String(wild.get("ignored", "")) != WorldRest.NO_REST_LINE:
		_fail("rest on the wild map was not refused: " + str(wild.get("ignored", "")))
	if rules._health_of("ann") != before or bool(rules.players["ann"].get("resting", false)):
		_fail("wild rest changed health or state")
	# Already at full health.
	rules = _rest_spot_rules(4)
	var full: int = rules._full_health("ann")
	rules.party["health"][String(rules.players["ann"]["role"])] = full
	before = rules._health_of("ann")
	var full_ans: Dictionary = rules.handle("ann", "rest", {}, 0)
	if String(full_ans.get("ignored", "")) != WorldRest.FULL_HEALTH_LINE:
		_fail("rest at full health was not refused: " + str(full_ans.get("ignored", "")))
	if rules._health_of("ann") != before or bool(rules.view("ann").get("resting", false)):
		_fail("rest at full health changed health or state")
	# In a fight.
	rules = _rest_spot_rules(8)
	var trainer: Vector2i = rules._trainer_tile()
	rules.players["ann"]["x"] = trainer.x
	rules.players["ann"]["y"] = trainer.y
	var started_fight: Dictionary = rules.handle("ann", "start_fight", {"target": "npc"}, 0)
	if String(rules.players["ann"].get("fight_id", "")) == "":
		_fail("the fight refusal test could not start a fight: " + str(started_fight.get("ignored", "")))
	else:
		before = rules._health_of("ann")
		var fighting: Dictionary = rules.handle("ann", "rest", {}, 0)
		if String(fighting.get("ignored", "")) != "the fight is open":
			_fail("rest in a fight was not refused: " + str(fighting.get("ignored", "")))
		if rules._health_of("ann") != before or bool(rules.players["ann"].get("resting", false)):
			_fail("rest in a fight changed health or state")
	# An open trade.
	rules = _rest_spot_rules(4)
	rules.trade.set_inventory("ann", ["item-might"])
	var offered: Dictionary = rules.handle(
		"ann", "trade_offer", {"target": "bob", "items": ["item-might"]}, 0
	)
	if String(offered.get("ignored", "")) != "":
		_fail("the trade refusal test could not open a trade: " + str(offered.get("ignored", "")))
	before = rules._health_of("ann")
	var trading: Dictionary = rules.handle("ann", "rest", {}, 0)
	if String(trading.get("ignored", "")) != WorldRules.CREATURE_TRADING_LINE:
		_fail("rest with a trade open was not refused: " + str(trading.get("ignored", "")))
	if rules._health_of("ann") != before or bool(rules.view("ann").get("resting", false)):
		_fail("rest with a trade open changed health or state")
	# Working by flag or by the work wait, banking, and the busy chapter page.
	for state: String in ["working_flag", "work_time", "banking", "page"]:
		rules = _rest_spot_rules(4)
		var expected := ""
		if state == "working_flag":
			rules.players["ann"]["working"] = true
			expected = WorldRules.CREATURE_WORKING_LINE
		elif state == "work_time":
			rules.players["ann"]["work"] = {"last": rules.now_time}
			expected = WorldRules.CREATURE_WORKING_LINE
		elif state == "banking":
			rules.players["ann"]["banking"] = true
			expected = WorldRules.CREATURE_BANKING_LINE
		else:
			rules.players["ann"]["page"] = true
			expected = "the chapter is open"
		before = rules._health_of("ann")
		var refused: Dictionary = rules.handle("ann", "rest", {}, 0)
		if String(refused.get("ignored", "")) != expected:
			_fail("rest in the " + state + " state was not refused clearly: " + str(refused.get("ignored", "")))
		if rules._health_of("ann") != before or bool(rules.view("ann").get("resting", false)):
			_fail("rest in the " + state + " state changed health or state")


func _test_resting_player_can_be_challenged() -> void:
	var rules = _rest_spot_rules(4)
	var conf: Dictionary = WorldRest.load_config()
	var step := WorldRest.seconds_per_tick(conf)
	var started: Dictionary = rules.handle("ann", "rest", {}, 0)
	if String(started.get("ignored", "")) != "":
		_fail("rest could not start for the challenge test")
		return
	var before: int = rules._health_of("ann")
	rules.advance_rest(step * 0.5)
	var challenged: Dictionary = rules.handle("bob", "fight_challenge", {"target": "ann"}, 0)
	if String(challenged.get("ignored", "")) != "" or String(challenged.get("challenge", "")) == "":
		_fail("a resting player could not be challenged: " + str(challenged.get("ignored", "")))
	if bool(rules.players["ann"].get("resting", false)):
		_fail("a received challenge did not end rest at once")
	if rules._health_of("ann") != before:
		_fail("a received challenge gave health for the interrupted tick")
	var target_view: Dictionary = rules.view("ann")
	var open: Dictionary = target_view.get("challenge", {})
	if String(open.get("from", "")) != "bob":
		_fail("the resting player did not see the incoming challenge: " + str(open))
	var accepted: Dictionary = rules.handle("ann", "fight_answer", {"accept": true}, 0)
	if String(accepted.get("ignored", "")) != "":
		_fail("the resting player could not accept the challenge: " + str(accepted.get("ignored", "")))
	if (
		String(rules.players["ann"].get("fight_id", "")) == ""
		or String(rules.players["bob"].get("fight_id", "")) == ""
	):
		_fail("accepting the challenge after resting did not start the fight")


func _skill_row(facts: Dictionary, name: String) -> Dictionary:
	for row: Dictionary in facts.get("rows", []):
		if String(row.get("name", "")) == name:
			return row
	return {}


func _check_skill_row(row: Dictionary, label: String) -> void:
	if row.is_empty():
		_fail("the skills view has no row for " + label)
		return
	if String(row.get("line", "")).is_empty():
		_fail("the skill row for " + label + " has no plain line")
	if not row.has("level") or not row.has("to_next") or not row.has("progress_text"):
		_fail("the skill row for " + label + " is missing plain fields: " + str(row))


func _test_skills_new_character_and_matching_output() -> void:
	var rules = _rules()
	rules.join("ann", 1)
	rules.now_time = 1000.0
	var role := String(rules.players["ann"]["role"])
	var character := RpgMethod.character(rules.party, role)
	var before_character := JSON.stringify(character)
	var before_cap := JSON.stringify(SkillCaps.state_of(character))
	var answer: Dictionary = rules.handle("ann", "skills", {}, 0)
	if String(answer.get("ignored", "")) != "" or bool(answer.get("changed", true)):
		_fail("skills for a new character was not a plain read answer: " + str(answer.get("ignored", "")))
	var facts: Dictionary = rules.view("ann").get("skills", {})
	if facts.is_empty():
		_fail("the view has no plain skills fields")
		return
	if not bool(facts.get("nothing_risen", false)):
		_fail("a new character did not see nothing risen yet")
	var lines: Array = facts.get("lines", [])
	if not lines.has(WorldSkills.NOTHING_RISEN_LINE):
		_fail("the new character skills lines have no nothing risen yet line: " + str(lines))
	var names: Array = []
	for id: String in rules.skills:
		var entry: Dictionary = rules.skills[id]
		var name := String(entry.get("name", id))
		names.append(name)
		var row := _skill_row(facts, name)
		_check_skill_row(row, name)
		if row.is_empty():
			continue
		if int(row.get("level", 0)) != RpgSkills.level_of(character, id, rules.skills):
			_fail("the new character skill level is wrong for " + name)
		if int(row.get("to_next", -1)) != RpgSkills.to_next(character, id, rules.skills):
			_fail("the new character skill progress is wrong for " + name)
		if String(row.get("line", "")) != RpgSkills.line(character, rules.skills, id):
			_fail("the skill line does not use the existing skill line for " + name)
		if not lines.has(String(row.get("line", ""))):
			_fail("the skill line is missing from the command lines: " + name)
	for entry: Dictionary in Progress.entries(rules.progress_config):
		var id := String(entry.get("id", ""))
		var name := String(entry.get("name", id))
		names.append(name)
		var row := _skill_row(facts, name)
		_check_skill_row(row, name)
		if row.is_empty():
			continue
		if int(row.get("level", 0)) != Progress.level_of(character, id, rules.progress_config):
			_fail("the new character fight skill level is wrong for " + name)
		if int(row.get("experience", -1)) != Progress.experience_of(character, id, rules.progress_config):
			_fail("the new character fight skill experience is wrong for " + name)
		if int(row.get("to_next", -1)) != Progress.to_next(character, id, rules.progress_config):
			_fail("the new character fight skill progress is wrong for " + name)
		if not lines.has(String(row.get("line", ""))):
			_fail("the fight skill line is missing from the command lines: " + name)
	if (facts.get("rows", []) as Array).size() != names.size():
		_fail("the skills view does not have one row per skill a new character can use")
	if String(answer.get("view", {}).get("line", "")) != String(facts.get("text", "")):
		_fail("the skills command line does not match the plain skills view fields")
	if "\n".join(PackedStringArray(lines)) != String(facts.get("text", "")):
		_fail("the skills lines do not match the joined command text")
	var exp: Dictionary = facts.get("experience", {})
	if int(exp.get("to_spend", -1)) != int(rules.party.get("experience", 0)) or int(exp.get("total", -1)) != int(rules.party.get("total_experience", 0)):
		_fail("the experience fields do not match the party experience")
	if String(exp.get("line", "")) != WorldSkills.experience_line(rules.party):
		_fail("the experience line is wrong: " + String(exp.get("line", "")))
	if bool(facts.get("cap_reached", true)) or not String(facts.get("cap_line", "")).is_empty() or lines.has(SkillCaps.CAP_LINE):
		_fail("an uncapped new character showed the cap line")
	var raw := JSON.stringify(facts)
	for hidden: String in ["seed", "skill_cap", "progress_skills", "\"times\"", "\"uses\""]:
		if raw.find(hidden) >= 0:
			_fail("the skills view shows a hidden or raw field: " + hidden)
	if (
		JSON.stringify(character) != before_character
		or JSON.stringify(SkillCaps.state_of(character)) != before_cap
	):
		_fail("the skills command changed the character or cap state")


func _test_skills_after_two_uses_and_other_players() -> void:
	var rules = _work_rules()
	var ann_role := String(rules.players["ann"]["role"])
	var bob_role := String(rules.players["bob"]["role"])
	var ann_char := RpgMethod.character(rules.party, ann_role)
	var bob_char := RpgMethod.character(rules.party, bob_role)
	var worked: Dictionary = rules.handle("ann", "work", {}, 0)
	if String(worked.get("ignored", "")) != "":
		_fail("the skills test work act was refused: " + str(worked.get("ignored", "")))
	rules.now_time += WorldWork.WORK_COOLDOWN_SECONDS
	rules.players["ann"]["acted"] = ""
	var acted: Dictionary = rules.handle("ann", "act", {"tag": "strike"}, 0)
	if String(acted.get("ignored", "")) != "":
		_fail("the skills test chapter act was refused: " + str(acted.get("ignored", "")))
	var awarded: Dictionary = Progress.award(ann_char, "striking", 3, rules.progress_config)
	if not bool(awarded.get("ok", false)):
		_fail("the skills test fight skill use failed: " + str(awarded))
	rules.party["experience"] = 5
	rules.party["total_experience"] = 9
	var ann_answer: Dictionary = rules.handle("ann", "skills", {}, 0)
	var ann_facts: Dictionary = ann_answer.get("view", {}).get("skills", {})
	if bool(ann_facts.get("nothing_risen", true)):
		_fail("skills still said nothing has risen after two skills were used")
	var ann_exp: Dictionary = ann_facts.get("experience", {})
	if int(ann_exp.get("to_spend", -1)) != 5 or int(ann_exp.get("total", -1)) != 9:
		_fail("the experience total fields do not match the party: " + str(ann_exp))
	if String(ann_exp.get("line", "")) != "Experience: 5 to spend, 9 in total.":
		_fail("the experience line is not plain: " + String(ann_exp.get("line", "")))
	var repair_name := String(rules.skills.get(WorldWork.SKILL_ID, {}).get("name", WorldWork.SKILL_ID))
	var strike_names: Array = RpgSkills.for_tag(rules.skills, "strike")
	for id: String in strike_names:
		var name := String(rules.skills.get(id, {}).get("name", id))
		var row := _skill_row(ann_facts, name)
		_check_skill_row(row, name)
		if row.is_empty():
			continue
		var want_level := RpgSkills.level_of(ann_char, id, rules.skills)
		var want_left := RpgSkills.to_next(ann_char, id, rules.skills)
		if int(row.get("level", 0)) != want_level or int(row.get("to_next", -1)) != want_left:
			_fail("the used skill row does not match the saved skill values for " + name + ": " + str(row))
		if String(row.get("line", "")) != RpgSkills.line(ann_char, rules.skills, id):
			_fail("the used skill line does not match the existing line for " + name)
	var repair_row := _skill_row(ann_facts, repair_name)
	_check_skill_row(repair_row, repair_name)
	if not repair_row.is_empty():
		if int(repair_row.get("level", 0)) != RpgSkills.level_of(ann_char, WorldWork.SKILL_ID, rules.skills) or int(repair_row.get("to_next", -1)) != RpgSkills.to_next(ann_char, WorldWork.SKILL_ID, rules.skills):
			_fail("the work skill row does not match the saved skill values: " + str(repair_row))
	var striking_name := String(Progress.entry_of("striking", rules.progress_config).get("name", "striking"))
	var striking_row := _skill_row(ann_facts, striking_name)
	_check_skill_row(striking_row, striking_name)
	if not striking_row.is_empty():
		if int(striking_row.get("level", 0)) != Progress.level_of(ann_char, "striking", rules.progress_config) or int(striking_row.get("experience", -1)) != Progress.experience_of(ann_char, "striking", rules.progress_config) or int(striking_row.get("to_next", -1)) != Progress.to_next(ann_char, "striking", rules.progress_config):
			_fail("the fight skill row does not match the saved fight skill values: " + str(striking_row))
	var bob_facts: Dictionary = rules.view("bob").get("skills", {})
	if not bool(bob_facts.get("nothing_risen", false)):
		_fail("another player saw the used skills as risen")
	var bob_repair := _skill_row(bob_facts, repair_name)
	if bob_repair.is_empty() or int(bob_repair.get("to_next", -1)) != RpgSkills.to_next(bob_char, WorldWork.SKILL_ID, rules.skills):
		_fail("another player did not keep their own skill values: " + str(bob_repair))
	if not repair_row.is_empty() and int(bob_repair.get("to_next", -1)) == int(repair_row.get("to_next", -2)):
		_fail("one player's skill progress leaked into another player's view")
	if String(bob_facts.get("text", "")) == String(ann_facts.get("text", "")):
		_fail("two players with different skills received the same skills fields")
	var lines: Array = ann_facts.get("lines", [])
	if not lines.has(repair_row.get("line", "")) or not lines.has(striking_row.get("line", "")):
		_fail("the used skill lines are not in the command output")
	if String(ann_answer.get("view", {}).get("line", "")) != String(ann_facts.get("text", "")):
		_fail("the used skills command line does not match the view fields")


func _test_skills_cap_line_hourly_and_daily_reset() -> void:
	var rules = _rules()
	rules.join("ann", 1)
	var role := String(rules.players["ann"]["role"])
	var character := RpgMethod.character(rules.party, role)
	var base_now := 10000.0
	rules.now_time = base_now
	var hourly: Array = []
	for i in SkillCaps.HOURLY_CAP:
		hourly.append(base_now - float(i) * 5.0)
	character[SkillCaps.FIELD] = {"times": hourly}
	var hourly_facts: Dictionary = rules.handle("ann", "skills", {}, 0).get("view", {}).get("skills", {})
	if not bool(hourly_facts.get("cap_reached", false)):
		_fail("the skills view did not show the hourly cap reached")
	if String(hourly_facts.get("cap_line", "")) != SkillCaps.CAP_LINE:
		_fail("the hourly cap line is wrong: " + String(hourly_facts.get("cap_line", "")))
	if not (hourly_facts.get("lines", []) as Array).has(SkillCaps.CAP_LINE):
		_fail("the hourly cap line is missing from the skills lines")
	if not String(hourly_facts.get("text", "")).ends_with(SkillCaps.CAP_LINE):
		_fail("the hourly cap line is not at the end of the skills text")
	rules.now_time = base_now + SkillCaps.HOUR_SECONDS + 1.0
	var cleared_hour: Dictionary = rules.handle("ann", "skills", {}, 0).get("view", {}).get("skills", {})
	if bool(cleared_hour.get("cap_reached", true)) or not String(cleared_hour.get("cap_line", "x")).is_empty():
		_fail("the hourly cap line did not clear when the hour window reset")
	if (cleared_hour.get("lines", []) as Array).has(SkillCaps.CAP_LINE):
		_fail("the hourly cap line stayed in the skills lines after reset")
	var daily_base: float = float(rules.now_time) + 20.0
	rules.now_time = daily_base
	var daily: Array = []
	for i in SkillCaps.DAILY_CAP:
		daily.append(daily_base - 80000.0 + float(i) * 100.0)
	character[SkillCaps.FIELD] = {"times": daily}
	var daily_facts: Dictionary = rules.handle("ann", "skills", {}, 0).get("view", {}).get("skills", {})
	if not bool(daily_facts.get("cap_reached", false)):
		_fail("the skills view did not show the daily cap reached")
	if String(daily_facts.get("cap_line", "")) != SkillCaps.CAP_LINE:
		_fail("the daily cap line is wrong: " + String(daily_facts.get("cap_line", "")))
	if not (daily_facts.get("lines", []) as Array).has(SkillCaps.CAP_LINE):
		_fail("the daily cap line is missing from the skills lines")
	if SkillCaps.at_cap(SkillCaps.state_of(character), rules.now_time) != true:
		_fail("the daily cap test state was not at cap")
	rules.now_time = daily_base + SkillCaps.DAY_SECONDS + 1.0
	var cleared_day: Dictionary = rules.handle("ann", "skills", {}, 0).get("view", {}).get("skills", {})
	if bool(cleared_day.get("cap_reached", true)) or not String(cleared_day.get("cap_line", "x")).is_empty():
		_fail("the daily cap line did not clear when the day window reset")
	if (cleared_day.get("lines", []) as Array).has(SkillCaps.CAP_LINE):
		_fail("the daily cap line stayed in the skills lines after reset")


func _test_skills_wild_rest_and_fight_block() -> void:
	var wild = _wild_creature_rules()
	var wild_answer: Dictionary = wild.handle("ann", "skills", {}, 0)
	var wild_facts: Dictionary = wild_answer.get("view", {}).get("skills", {})
	if String(wild_answer.get("ignored", "")) != "" or wild_facts.is_empty():
		_fail("the skills command did not work on wild: " + str(wild_answer.get("ignored", "")))
	if String(wild_answer.get("view", {}).get("line", "")) != String(wild_facts.get("text", "")):
		_fail("the wild skills line does not match the plain view fields")
	var started: Dictionary = wild.handle("ann", "fight_creature", {}, 0)
	if String(started.get("ignored", "")) != "":
		_fail("the skills fight block creature fight did not start: " + str(started.get("ignored", "")))
	var blocked: Dictionary = wild.handle("ann", "skills", {}, 0)
	if String(blocked.get("ignored", "")) != WorldSkills.FIGHT_PICK_LINE:
		_fail("a creature fight pick round did not block skills clearly: " + str(blocked.get("ignored", "")))
	wild.handle("ann", "fight_leave", {}, 0)
	var after_leave: Dictionary = wild.handle("ann", "skills", {}, 0)
	if String(after_leave.get("ignored", "")) != "":
		_fail("the skills command stayed blocked after leaving the fight: " + str(after_leave.get("ignored", "")))
	var rules = _rules()
	rules.join("ann", 1)
	rules.now_time = 1000.0
	rules.players["ann"]["x"] = 17
	rules.players["ann"]["y"] = 13
	var trained: Dictionary = rules.handle("ann", "start_fight", {"target": "npc"}, 0)
	if String(trained.get("ignored", "")) != "":
		_fail("the skills fight block trainer fight did not start: " + str(trained.get("ignored", "")))
	var blocked_player: Dictionary = rules.handle("ann", "skills", {}, 0)
	if String(blocked_player.get("ignored", "")) != WorldSkills.FIGHT_PICK_LINE:
		_fail("a player fight pick round did not block skills clearly: " + str(blocked_player.get("ignored", "")))
	var rest = _rest_spot_rules(4)
	var conf: Dictionary = WorldRest.load_config()
	var step := WorldRest.seconds_per_tick(conf)
	var started_rest: Dictionary = rest.handle("ann", "rest", {}, 0)
	if String(started_rest.get("ignored", "")) != "":
		_fail("rest did not start for the skills rest test")
	rest.advance_rest(step * 0.5)
	var before: int = rest._health_of("ann")
	var rest_answer: Dictionary = rest.handle("ann", "skills", {}, 0)
	if String(rest_answer.get("ignored", "")) != "":
		_fail("skills while resting was refused: " + str(rest_answer.get("ignored", "")))
	if bool(rest.players["ann"].get("resting", false)):
		_fail("skills did not follow the rest rule and end rest")
	if rest._health_of("ann") != before:
		_fail("skills while resting gave health for the interrupted tick")
	rest.advance_rest(step * 2.0)
	if rest._health_of("ann") != before:
		_fail("rest kept healing after skills ended it")
	if String(rest_answer.get("view", {}).get("line", "")) != String(rest_answer.get("view", {}).get("skills", {}).get("text", "")):
		_fail("the rest skills line does not match the plain view fields")


func _p5_temp_routine(text: String) -> String:
	var path := "user://routine_p5_" + str(Time.get_ticks_usec()) + ".json"
	var handle := FileAccess.open(path, FileAccess.WRITE)
	if handle != null:
		handle.store_string(text)
		handle.close()
	return path


func _p5_place_entry(data: Dictionary, place_id: String) -> Dictionary:
	for raw: Variant in data.get("places", []):
		if typeof(raw) == TYPE_DICTIONARY and String((raw as Dictionary).get("id", "")) == place_id:
			return raw
	return {}


func _p5_person_entry(data: Dictionary, person_id: String) -> Dictionary:
	for raw: Variant in data.get("people", []):
		if typeof(raw) == TYPE_DICTIONARY and String((raw as Dictionary).get("id", "")) == person_id:
			return raw
	return {}


func _test_p5_bad_routine_data_refuses_start() -> void:
	var base_text := FileAccess.get_file_as_string("res://world/routine.json")
	var parsed: Variant = JSON.parse_string(base_text)
	if typeof(parsed) != TYPE_DICTIONARY:
		_fail("routine.json did not parse for the P5 config test")
		return
	var base: Dictionary = parsed
	var cases: Array = []
	var bad: Dictionary = base.duplicate(true)
	var people_list: Array = bad["people"]
	for index in people_list.size():
		if String((people_list[index] as Dictionary).get("id", "")) == "townsperson 3":
			people_list.remove_at(index)
			break
	bad["people"] = people_list
	cases.append(["missing person", JSON.stringify(bad), "townsperson 3"])
	bad = base.duplicate(true)
	((bad["people"] as Array)[0] as Dictionary).erase("id")
	cases.append(["missing person id", JSON.stringify(bad), "person id"])
	bad = base.duplicate(true)
	var first_person: Dictionary = (bad["people"] as Array)[0]
	var first_slots: Array = first_person["schedule"]
	(first_slots[0] as Dictionary)["place"] = "place_missing"
	cases.append(["unknown place", JSON.stringify(bad), "place_missing"])
	bad = base.duplicate(true)
	var shop_place := _p5_place_entry(bad, "place_shop")
	shop_place["hours"] = [{"open": "22:00", "close": "06:00"}]
	cases.append(["backwards opening hours", JSON.stringify(bad), "place_shop"])
	bad = base.duplicate(true)
	var sleeper := _p5_person_entry(bad, "townsperson 1")
	var sleep_slots: Array = sleeper["schedule"]
	sleep_slots.append(
		{"start": "01:00", "end": "05:00", "place": "place_c", "state": "resting"}
	)
	cases.append(["overlapping sleep", JSON.stringify(bad), "overlapping sleep"])
	bad = base.duplicate(true)
	var slot_person := _p5_person_entry(bad, "townsperson 2")
	var slot_list: Array = slot_person["schedule"]
	(slot_list[1] as Dictionary)["start"] = "10:00"
	(slot_list[1] as Dictionary)["end"] = "09:00"
	cases.append(["backwards schedule hours", JSON.stringify(bad), "backwards"])
	for raw_case: Variant in cases:
		var entry: Array = raw_case
		var path := _p5_temp_routine(String(entry[1]))
		var rules = WorldRules.new()
		rules.routine_path = path
		var started: bool = rules.start(CHAPTER)
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
		if started:
			_fail("bad routine data started the server: " + String(entry[0]))
			continue
		if rules.errors.size() != 1:
			_fail("bad routine data did not stop with one error line: " + String(entry[0]) + " " + str(rules.errors))
			continue
		var line := String(rules.errors[0])
		if line.find("routine.json") < 0:
			_fail("the routine error does not name the file: " + line)
		if line.find(String(entry[2])) < 0:
			_fail("the routine error does not name the entry " + String(entry[2]) + ": " + line)
		if line.find("\n") >= 0:
			_fail("the routine error is not one plain line: " + line)
		if rules.people != null:
			_fail("a failed routine start left people loaded: " + String(entry[0]))
	var good = _rules()
	if good.people == null or good.people.routine == null:
		_fail("the good routine file did not load")


func _test_p5_open_hours_and_closed_places() -> void:
	var env = WorldEnv.new()
	env.set_time(1, 23 * 60)
	var rules = WorldRules.new()
	rules.env_override = env
	if not rules.start(CHAPTER):
		_fail("the P5 closed-hour rules did not start: " + str(rules.errors))
		return
	rules.now_time = 1000.0
	rules.join("ann", 1)
	rules.trade.set_inventory("ann", ["item-rest"])
	if rules.people.shop_open(env.total_minutes()) or rules.people.work_open(env.total_minutes()):
		_fail("the shop or workplace was open at 23:00")
	if not rules.people.shop_open(1 * 60 + 10 * 60) or not rules.people.work_open(1 * 60 + 10 * 60):
		_fail("the shop or workplace was closed at 10:00")
	rules.players["ann"]["x"] = WorldLife.SHOP_TILE.x
	rules.players["ann"]["y"] = WorldLife.SHOP_TILE.y + 1
	var before_shop := _shop_snapshot(rules, "ann")
	var shop_actions := [
		["shop", {}],
		["buy", {"item": "item-might"}],
		["sell", {"item": "item-rest"}],
	]
	var seq := 1
	for raw_action: Variant in shop_actions:
		var action: Array = raw_action
		var answer: Dictionary = rules.handle("ann", String(action[0]), action[1], seq)
		seq += 1
		if String(answer.get("ignored", "")) != WorldRoutine.SHOP_CLOSED_LINE:
			_fail("a closed shop did not refuse " + String(action[0]) + ": " + str(answer.get("ignored", "")))
		if bool(answer.get("changed", true)):
			_fail("a closed shop changed state on " + String(action[0]))
	if _shop_snapshot(rules, "ann") != before_shop:
		_fail("a closed shop trade changed wallet, items or stock")
	var closed_facts: Dictionary = rules.view("ann").get("shop", {})
	if String(closed_facts.get("text", "")) != WorldRoutine.SHOP_CLOSED_LINE:
		_fail("the closed shop view text does not show closed plainly: " + str(closed_facts))
	if not (closed_facts.get("lines", []) as Array).has(WorldRoutine.SHOP_CLOSED_LINE):
		_fail("the closed shop view lines do not show closed plainly: " + str(closed_facts))
	rules.players["ann"]["x"] = WorldWork.WORK_TILE.x
	rules.players["ann"]["y"] = WorldWork.WORK_TILE.y + 1
	var before_work := _work_snapshot(rules, "ann")
	var work_before := JSON.stringify(rules.players["ann"].get("work", {}))
	var closed_work: Dictionary = rules.handle("ann", "work", {}, seq)
	seq += 1
	if String(closed_work.get("ignored", "")) != WorldRoutine.WORK_CLOSED_LINE:
		_fail("a closed workplace did not refuse work plainly: " + str(closed_work.get("ignored", "")))
	if bool(closed_work.get("changed", true)):
		_fail("a closed workplace work was marked as changed")
	if _work_snapshot(rules, "ann") != before_work:
		_fail("a closed workplace work changed the character")
	if JSON.stringify(rules.players["ann"].get("work", {})) != work_before:
		_fail("a closed workplace work changed the work wait")
	var blocked: Dictionary = rules._blocked_tiles("town", "")
	if not blocked.has(WorldLife.SHOP_TILE) or not blocked.has(WorldWork.WORK_TILE):
		_fail("closed place door tiles are not blocked: " + str(blocked))
	rules.players["ann"]["x"] = WorldLife.SHOP_TILE.x
	rules.players["ann"]["y"] = WorldLife.SHOP_TILE.y + 1
	var before_walk := JSON.stringify(rules.view("ann").get("you", {}))
	var closed_walk: Dictionary = rules.handle("ann", "walk", {"to": {"x": WorldLife.SHOP_TILE.x, "y": WorldLife.SHOP_TILE.y}}, seq)
	if String(closed_walk.get("ignored", "")) != "that tile is blocked":
		_fail("a closed place door did not block movement: " + str(closed_walk.get("ignored", "")))
	if JSON.stringify(rules.view("ann").get("you", {})) != before_walk:
		_fail("a closed place door refusal moved the player")
	var env2 = WorldEnv.new()
	env2.set_time(1, 10 * 60)
	var open_rules = WorldRules.new()
	open_rules.env_override = env2
	if not open_rules.start(CHAPTER):
		_fail("the P5 open-hour rules did not start: " + str(open_rules.errors))
		return
	open_rules.now_time = 1000.0
	open_rules.join("ann", 1)
	open_rules.players["ann"]["x"] = WorldLife.SHOP_TILE.x
	open_rules.players["ann"]["y"] = WorldLife.SHOP_TILE.y + 1
	var open_facts: Dictionary = open_rules.view("ann").get("shop", {})
	if String(open_facts.get("text", "")).find("Wallet:") < 0:
		_fail("the open shop view text lost its normal lines: " + str(open_facts))
	var closed_keys: Array = closed_facts.keys()
	var open_keys: Array = open_facts.keys()
	closed_keys.sort()
	open_keys.sort()
	if closed_keys != open_keys:
		_fail("the closed shop changed the shop view shape: " + str(closed_keys) + " vs " + str(open_keys))
	var shop_ok: Dictionary = open_rules.handle("ann", "shop", {}, 1)
	if String(shop_ok.get("ignored", "")) != "" or String(shop_ok.get("view", {}).get("line", "")).find("Shop stock:") < 0:
		_fail("the open shop refused shop at 10:00: " + str(shop_ok.get("ignored", "")))
	var open_walk: Dictionary = open_rules.handle("ann", "walk", {"to": {"x": WorldLife.SHOP_TILE.x, "y": WorldLife.SHOP_TILE.y}}, 2)
	if String(open_walk.get("ignored", "")) != "":
		_fail("an open place door still blocked movement: " + str(open_walk.get("ignored", "")))
	open_rules.players["ann"]["x"] = WorldWork.WORK_TILE.x
	open_rules.players["ann"]["y"] = WorldWork.WORK_TILE.y + 1
	var open_work: Dictionary = open_rules.handle("ann", "work", {}, 3)
	if String(open_work.get("ignored", "")) != "" or not String(open_work.get("view", {}).get("line", "")).begins_with(WorldWork.LINE_PREFIX):
		_fail("the open workplace refused work at 10:00: " + str(open_work.get("ignored", "")))


func _test_p5_walking_safe_late_and_doorway() -> void:
	var env = WorldEnv.new()
	env.set_time(1, 8 * 60 + 59)
	var rules = WorldRules.new()
	rules.env_override = env
	if not rules.start(CHAPTER):
		_fail("the P5 walking rules did not start: " + str(rules.errors))
		return
	var map = rules.map
	var routine = rules.people.routine
	rules.take_event_announcements()
	var max_route := 0
	for raw_id: Variant in routine.person_ids():
		var id := String(raw_id)
		var before_slot: Dictionary = routine.schedule_for(id, 8 * 60 + 59)
		var after_slot: Dictionary = routine.schedule_for(id, 9 * 60)
		var from_tile: Vector2i = routine.place_tile(String(before_slot.get("place", "")))
		var to_tile: Vector2i = routine.place_tile(String(after_slot.get("place", "")))
		if from_tile != to_tile:
			var route: Array = PathFinder.find(map, from_tile, to_tile)
			max_route = maxi(max_route, route.size())
	# One real second takes the clock from 8:59 to 9:00 and moves 4 tiles.
	rules.advance_world(1.0)
	if not rules.take_event_announcements().is_empty():
		_fail("an unobstructed on-time walk sent a late line")
	var steps := 4
	var settled := false
	for _i in max_route + 4:
		var walking := false
		var seen: Dictionary = {}
		for entry: Dictionary in rules.view("ann").get("townspeople", []):
			var here := Vector2i(int(entry.get("x", -1)), int(entry.get("y", -1)))
			if not map.walkable(here.x, here.y):
				_fail("a walking person stood on a wall: " + str(here))
			if seen.has(here):
				_fail("two people shared a tile while walking: " + str(here))
			seen[here] = true
			if String(entry.get("activity", "")) == WorldPeople.WALKING:
				walking = true
		if not walking:
			settled = true
			break
		rules.advance_world(WorldPeople.SECONDS_PER_TILE)
		steps += 1
		if not rules.take_event_announcements().is_empty():
			_fail("an unobstructed on-time walk sent an unexpected line")
	if not settled:
		_fail("the 9:00 unobstructed walk did not settle")
	if steps > max_route + 1:
		_fail("the 9:00 walk was late without a blocker: steps=" + str(steps) + " max=" + str(max_route))
	_assert_people_follow_routine(rules)
	# A player in an open doorway blocks a person; one plain late line is sent.
	var door_rules = _rules()
	door_rules.join("ann", 1)
	var door: Dictionary = _interactive_for(door_rules, "town", "door", "open_close")
	var door_id := String(door.get("id", ""))
	var door_tile := Vector2i(int(door.get("x", 0)), int(door.get("y", 0)))
	_place_interactive_player(door_rules, "ann", "town", Vector2i(door_tile.x, door_tile.y + 1))
	var opened: Dictionary = door_rules.handle("ann", "use", {"id": door_id}, 1)
	if String(opened.get("ignored", "")) != "" or not door_rules.interactives.is_open(door_id):
		_fail("the P5 doorway door did not open: " + str(opened.get("ignored", "")))
	_place_interactive_player(door_rules, "ann", "town", door_tile)
	door_rules.take_event_announcements()
	var person: Dictionary = door_rules.people.person_state("townsperson 1")
	person["x"] = door_tile.x
	person["y"] = door_tile.y + 1
	person["place"] = "place_c"
	person["state"] = WorldPeople.WALKING
	person["target_place"] = "place_b"
	person["target_state"] = "working"
	person["slot"] = String(door_rules.people.routine.schedule_for("townsperson 1", door_rules.env.total_minutes()).get("key", ""))
	person["path"] = [door_tile]
	person["step_time"] = 0.0
	person["late_notified"] = false
	door_rules.advance_world(0.25)
	var late_lines: Array = door_rules.take_event_announcements()
	if late_lines.size() != 1:
		_fail("a person blocked in a doorway did not send one late line: " + str(late_lines))
	else:
		var late: Dictionary = late_lines[0]
		if String(late.get("type", "")) != "say" or String(late.get("from", "")) != "world":
			_fail("the late line is not a world say event: " + str(late))
		var late_text := String(late.get("text", ""))
		if late_text.find("townsperson 1") < 0 or late_text.find("is late to place_b") < 0 or late_text.find("\n") >= 0:
			_fail("the late line is not one plain message: " + late_text)
	if int(person["x"]) != door_tile.x or int(person["y"]) != door_tile.y + 1:
		_fail("the person stepped onto the player in the doorway")
	door_rules.advance_world(0.25)
	if not door_rules.take_event_announcements().is_empty():
		_fail("the blocked person repeated the late line")
	if int(person["x"]) == door_tile.x and int(person["y"]) == door_tile.y:
		_fail("the blocked person entered the doorway while the player stood there")
	_place_interactive_player(door_rules, "ann", "town", Vector2i(door_tile.x - 1, door_tile.y + 1))
	var moved_after := false
	for _i in 60:
		door_rules.advance_world(WorldPeople.SECONDS_PER_TILE)
		if not door_rules.take_event_announcements().is_empty():
			_fail("the late person sent a second late line after the doorway cleared")
		var pt := Vector2i(int(person["x"]), int(person["y"]))
		var at := Vector2i(int(door_rules.players["ann"]["x"]), int(door_rules.players["ann"]["y"]))
		if pt == at:
			_fail("a person stepped onto the player")
		if not map.walkable(pt.x, pt.y):
			_fail("a person walked into a wall")
		if pt != Vector2i(door_tile.x, door_tile.y + 1):
			moved_after = true
		if String(person["state"]) != WorldPeople.WALKING:
			break
	if not moved_after:
		_fail("the person did not resume walking after the doorway cleared")
	if String(person["state"]) != "working" or Vector2i(int(person["x"]), int(person["y"])) != door_rules.people.routine.place_tile("place_b"):
		_fail("the late person did not arrive at the work place: " + str(door_rules.people.state()))
	# A closed place door is in the same blocked set people path with.
	var env_night = WorldEnv.new()
	env_night.set_time(1, 23 * 60)
	var night_rules = WorldRules.new()
	night_rules.env_override = env_night
	if not night_rules.start(CHAPTER):
		_fail("the P5 night rules did not start: " + str(night_rules.errors))
		return
	var night_blocked: Dictionary = night_rules._blocked_for_person("townsperson 1")
	if not night_blocked.has(WorldLife.SHOP_TILE) or not night_blocked.has(WorldWork.WORK_TILE):
		_fail("people do not share the closed place door blocked tiles: " + str(night_blocked))


func _routine_path_pairs(route: Array) -> Array:
	var out: Array = []
	for raw: Variant in route:
		var tile: Vector2i = raw
		out.append([tile.x, tile.y])
	return out


func _pairs_as_ints(raw: Variant) -> Array:
	var out: Array = []
	if typeof(raw) != TYPE_ARRAY:
		return out
	for item: Variant in raw:
		if typeof(item) == TYPE_ARRAY and (item as Array).size() == 2:
			out.append([int((item as Array)[0]), int((item as Array)[1])])
	return out


func _test_p5_save_load_mid_walk_and_backup() -> void:
	var made := _grant_temp_store()
	var store = made["store"]
	var env = WorldEnv.new()
	env.set_time(1, 8 * 60 + 59)
	var rules = WorldRules.new()
	rules.env_override = env
	rules.store = store
	if not rules.start(CHAPTER):
		_fail("the P5 save rules did not start: " + str(rules.errors))
		return
	var person_id := "townsperson 1"
	rules.advance_world(1.0)
	var person: Dictionary = rules.people.person_state(person_id)
	if String(person["state"]) != WorldPeople.WALKING or (person["path"] as Array).is_empty():
		_fail("the P5 save test was not mid-walk: " + str(rules.people.state()))
		return
	var saved_pos := Vector2i(int(person["x"]), int(person["y"]))
	var saved_place := String(person["place"])
	var saved_state := String(person["state"])
	var saved_path: Array = _routine_path_pairs(person["path"])
	rules.save_all()
	var state_path := String(store.root).path_join(WorldPeople.STATE_NAME)
	if not FileAccess.file_exists(state_path):
		_fail("save_all did not write " + WorldPeople.STATE_NAME)
		return
	var saved_data: Dictionary = store.read_json(state_path)
	if int(saved_data.get("total_minutes", -1)) != env.total_minutes():
		_fail("the routine state did not save the server clock minute: " + str(saved_data.get("total_minutes", null)))
	var saved_people: Variant = saved_data.get("people", null)
	if typeof(saved_people) != TYPE_DICTIONARY or not (saved_people as Dictionary).has(person_id):
		_fail("the routine state save has no person entry")
		return
	var saved_person: Dictionary = (saved_people as Dictionary)[person_id]
	if _pairs_as_ints(saved_person.get("path", [])) != saved_path:
		_fail("the routine state saved a different route: " + str(saved_person.get("path", [])))
	var backup_dir: String = store.backup()
	if backup_dir.is_empty() or not FileAccess.file_exists(backup_dir.path_join(WorldPeople.STATE_NAME)):
		_fail("store backup did not include routine_state.json: " + backup_dir)
	else:
		var backup_data: Dictionary = StoreScript.new(backup_dir).read_json(backup_dir.path_join(WorldPeople.STATE_NAME))
		if int(backup_data.get("total_minutes", -1)) != env.total_minutes():
			_fail("the backup routine state lost the clock minute")
	# Same clock load restores the route without a teleport.
	var env2 = WorldEnv.new()
	env2.set_time(1, 9 * 60)
	var restored = WorldRules.new()
	restored.env_override = env2
	restored.store = store
	if not restored.start(CHAPTER):
		_fail("the P5 same-clock load did not start: " + str(restored.errors))
		return
	var loaded: Dictionary = restored.people.person_state(person_id)
	if Vector2i(int(loaded["x"]), int(loaded["y"])) != saved_pos:
		_fail("a mid-walk load teleported the person: " + str(loaded))
	if String(loaded["place"]) != saved_place or String(loaded["state"]) != saved_state:
		_fail("a mid-walk load lost place or state: " + str(loaded))
	if _routine_path_pairs(loaded["path"]) != saved_path:
		_fail("a mid-walk load changed the saved route: " + str(loaded["path"]))
	if not bool(restored._routine_state_loaded):
		_fail("the restored server did not mark the routine state as loaded")
	restored.advance_world(WorldPeople.SECONDS_PER_TILE)
	if Vector2i(int(loaded["x"]), int(loaded["y"])) != Vector2i(int(saved_path[0][0]), int(saved_path[0][1])):
		_fail("the restored person did not continue on the next route tile: " + str(loaded))
	for _i in 160:
		if String(loaded["state"]) != WorldPeople.WALKING:
			break
		restored.advance_world(WorldPeople.SECONDS_PER_TILE)
	if String(loaded["state"]) != "working" or Vector2i(int(loaded["x"]), int(loaded["y"])) != restored.people.routine.place_tile("place_b"):
		_fail("the restored walk did not arrive at work: " + str(loaded))
	# The backup state also loads at the same clock.
	var env3 = WorldEnv.new()
	env3.set_time(1, 9 * 60)
	var from_backup = WorldRules.new()
	from_backup.env_override = env3
	from_backup.store = StoreScript.new(backup_dir)
	if not from_backup.start(CHAPTER):
		_fail("the P5 backup load did not start: " + str(from_backup.errors))
	else:
		var backed: Dictionary = from_backup.people.person_state(person_id)
		if Vector2i(int(backed["x"]), int(backed["y"])) != saved_pos or String(backed["state"]) != saved_state or String(backed["place"]) != saved_place:
			_fail("a backup load lost the person place or state: " + str(backed))
		if _routine_path_pairs(backed["path"]) != saved_path:
			_fail("a backup load lost the mid-walk route: " + str(backed["path"]))
	# A different clock does not replay an old save; it follows the clock.
	var env4 = WorldEnv.new()
	env4.set_time(1, 10 * 60)
	var later = WorldRules.new()
	later.env_override = env4
	later.store = store
	if not later.start(CHAPTER):
		_fail("the P5 later-clock load did not start: " + str(later.errors))
	else:
		var at_ten: Dictionary = later.people.person_state(person_id)
		if String(at_ten["state"]) != "working" or Vector2i(int(at_ten["x"]), int(at_ten["y"])) != later.people.routine.place_tile("place_b"):
			_fail("a save from another clock drifted the routine: " + str(at_ten))
		if not (at_ten["path"] as Array).is_empty():
			_fail("a save from another clock kept an old route: " + str(at_ten))
	store.clear()
	if FileAccess.file_exists(state_path):
		_fail("store.clear did not remove routine_state.json")
	store._remove_tree(ProjectSettings.globalize_path(String(made.get("dir", ""))))


func _test_p5_event_window_restart_mid_routine() -> void:
	var made := _grant_temp_store()
	var store = made["store"]
	var env = WorldEnv.new()
	env.set_time(1, 18 * 60 + 59)
	var rules = WorldRules.new()
	rules.env_override = env
	rules.store = store
	if not rules.start(CHAPTER):
		_fail("the P5 event restart rules did not start: " + str(rules.errors))
		return
	rules.join("ann", 1)
	rules.take_event_announcements()
	rules.advance_world(1.0)
	if int(rules.env.minute) != 19 * 60:
		_fail("the P5 event clock did not reach 19:00: " + str(rules.env.state()))
	var active_before: Array = _p5_active_event_ids(rules)
	if not active_before.has("PLACEHOLDER market evening"):
		_fail("the market evening event was not active at 19:00: " + str(active_before))
	if not rules.people.shop_open(rules.env.total_minutes()):
		_fail("the shop was closed at 19:00 during the event")
	var person_id := "townsperson 2"
	var person: Dictionary = rules.people.person_state(person_id)
	if String(person["state"]) != WorldPeople.WALKING or (person["path"] as Array).is_empty():
		_fail("the event restart test was not mid-routine at 19:00: " + str(rules.people.state()))
		return
	var saved_pos := Vector2i(int(person["x"]), int(person["y"]))
	var saved_place := String(person["place"])
	var saved_path: Array = _routine_path_pairs(person["path"])
	rules.save_all()
	var env2 = WorldEnv.new()
	env2.set_time(1, 19 * 60)
	var again = WorldRules.new()
	again.env_override = env2
	again.store = store
	if not again.start(CHAPTER):
		_fail("the P5 event restart did not start: " + str(again.errors))
		return
	again.join("ann", 1)
	var active_after: Array = _p5_active_event_ids(again)
	if active_after != active_before:
		_fail("the active event window drifted on restart mid-routine: " + str(active_before) + " vs " + str(active_after))
	if not again.people.shop_open(again.env.total_minutes()):
		_fail("opening hours drifted on restart at 19:00")
	var loaded: Dictionary = again.people.person_state(person_id)
	if Vector2i(int(loaded["x"]), int(loaded["y"])) != saved_pos or String(loaded["place"]) != saved_place:
		_fail("the event restart lost the mid-routine person place: " + str(loaded))
	if _routine_path_pairs(loaded["path"]) != saved_path:
		_fail("the event restart lost the mid-routine route: " + str(loaded["path"]))
	var restart_lines: Array = again.take_event_announcements()
	for raw_line: Variant in restart_lines:
		if String((raw_line as Dictionary).get("text", "")).find("has started") >= 0:
			_fail("the event restart repeated an old start line: " + str(restart_lines))
	again.advance_world(WorldPeople.SECONDS_PER_TILE)
	if Vector2i(int(loaded["x"]), int(loaded["y"])) != Vector2i(int(saved_path[0][0]), int(saved_path[0][1])):
		_fail("the event restart did not continue the route: " + str(loaded))
	# The same clock ends the event window and changes the routine at 20:00.
	env2.set_time(1, 20 * 60)
	again.advance_world(0.0)
	var active_later: Array = _p5_active_event_ids(again)
	if active_later.has("PLACEHOLDER market evening"):
		_fail("the event window did not end at 20:00: " + str(active_later))
	if not active_later.has("PLACEHOLDER rest evening"):
		_fail("the overlapping rest event did not stay active at 20:00: " + str(active_later))
	if not again.people.shop_open(again.env.total_minutes()):
		_fail("the shop closed before 22:00: " + str(again.env.state()))
	if String(loaded["target_place"]) != "place_d":
		_fail("the routine did not follow the 20:00 clock after restart: " + str(loaded))
	store.clear()
	store._remove_tree(ProjectSettings.globalize_path(String(made.get("dir", ""))))


func _p5_active_event_ids(rules) -> Array:
	var out: Array = []
	for raw: Variant in rules.view("ann").get("events", {}).get("active", []):
		if typeof(raw) == TYPE_DICTIONARY:
			out.append(String((raw as Dictionary).get("id", "")))
	out.sort()
	return out


func _test_p5_contract_and_network_shape() -> void:
	if NetScript.PROTOCOL_VERSION != 26:
		_fail("the P28f training view should make protocol 26: " + str(NetScript.PROTOCOL_VERSION))
	var rules = _rules()
	rules.join("ann", 1)
	var people: Array = rules.view("ann").get("townspeople", [])
	if people.is_empty():
		_fail("the P5 contract view has no townspeople")
	for entry: Dictionary in people:
		var keys: Array = entry.keys()
		keys.sort()
		if keys != ["activity", "id", "x", "y"]:
			_fail("the townspeople view shape changed: " + str(keys))
		if entry.has("place"):
			_fail("a person's place reached the client view")
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://world/routine.json"))
	if typeof(parsed) != TYPE_DICTIONARY:
		_fail("routine.json did not parse for the P5 contract check")
	else:
		var data: Dictionary = parsed
		if not String(data.get("note", "")).begins_with("PLACEHOLDER:"):
			_fail("the routine note is not a PLACEHOLDER line")
		var neutral_people := ["townsperson 1", "townsperson 2", "townsperson 3", "townsperson 4", "townsperson 5", "training partner"]
		for raw_place: Variant in data.get("places", []):
			var place_entry: Dictionary = raw_place
			var place_id := String(place_entry.get("id", ""))
			if not place_id.begins_with("place_"):
				_fail("a routine place id is not neutral: " + place_id)
			if not String(place_entry.get("name", "")).begins_with("PLACEHOLDER:"):
				_fail("a routine place name is not a placeholder: " + place_id)
		for raw_person: Variant in data.get("people", []):
			var person_entry: Dictionary = raw_person
			var person_id := String(person_entry.get("id", ""))
			if not neutral_people.has(person_id):
				_fail("a routine person id is not neutral: " + person_id)
	var repo_root := ProjectSettings.globalize_path("res://").path_join("..")
	var contract_path := repo_root.path_join("docs/network-contract.json")
	var contract_raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(contract_path))
	if typeof(contract_raw) != TYPE_DICTIONARY:
		_fail("docs/network-contract.json did not parse for P5")
	else:
		var contract: Dictionary = contract_raw
		if int(contract.get("protocol_version", -1)) != 26:
			_fail("the contract protocol version changed: " + str(contract.get("protocol_version", null)))
		var town_fields: Dictionary = (contract.get("townspeople", {}) as Dictionary).get("fields", {})
		var activity_text := String(town_fields.get("townspeople[].activity", ""))
		for state_name: String in ["walking", "working", "resting", "eating", "closed"]:
			if activity_text.find(state_name) < 0:
				_fail("the contract townspeople activity field does not name " + state_name + ": " + activity_text)
		if not contract.has("routine"):
			_fail("docs/network-contract.json has no routine section")
	var audit_path := repo_root.path_join("docs/audits/routine-hardening.md")
	if FileAccess.get_file_as_string(audit_path).find("Risk") < 0:
		_fail("docs/audits/routine-hardening.md is missing or has no risk table")
	var causes := FileAccess.get_file_as_string(repo_root.path_join("plans/knowledge/ci-causes.md"))
	if causes.find("P5-1") < 0:
		_fail("plans/knowledge/ci-causes.md has no P5 cause and prevention rule")


func _test_p8_events_schedule_and_new_place() -> void:
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://world/events.json"))
	if typeof(raw) != TYPE_DICTIONARY:
		_fail("P8 events.json did not parse")
		return
	var data: Dictionary = raw
	var allowed := ["town", "rest", "work", "wild", "gather"]
	var mill_events := 0
	for raw_event: Variant in data.get("events", []):
		if typeof(raw_event) != TYPE_DICTIONARY:
			continue
		var event: Dictionary = raw_event
		var event_id := String(event.get("id", ""))
		for key: String in ["place", "hour", "minute", "length", "line", "join"]:
			if not event.has(key):
				_fail("P8 event is missing field " + key + ": " + event_id)
		if not allowed.has(String(event.get("kind", ""))):
			_fail("P8 event kind is outside the five: " + event_id + " " + String(event.get("kind", "")))
		if String(event.get("place", "")) == "mill_yard":
			mill_events += 1
		var start := int(event.get("hour", 0)) * 60 + int(event.get("minute", 0))
		if start < 6 * 60 or start + int(event.get("length", 0)) > 22 * 60:
			_fail("P8 event time is outside 06:00 to 22:00: " + event_id)
		if String(event.get("line", "")).strip_edges().is_empty():
			_fail("P8 event has no public line: " + event_id)
	if mill_events < 2:
		_fail("P8 new place has fewer than two events: " + str(mill_events))
	var events = WorldEvents.new()
	if not events.setup("res://world/events.json"):
		_fail("P8 events did not load: " + str(events.errors))
		return
	if not events.has_method("current_at"):
		_fail("world_events.gd has no current_at answer for one place and clock")
	else:
		var on_now: Dictionary = events.current_at(1, 7 * 60 + 10, "mill_yard")
		if String(on_now.get("id", "")) != "PLACEHOLDER mill gather":
			_fail("P8 event is not on in the mill yard at 07:10: " + str(on_now))
		var off_now: Dictionary = events.current_at(1, 8 * 60 + 10, "mill_yard")
		if not off_now.is_empty():
			_fail("P8 event is still on in the mill yard at 08:10: " + str(off_now))
	var env = WorldEnv.new()
	env.set_time(1, 7 * 60 + 10)
	var rules = WorldRules.new()
	rules.env_override = env
	if not rules.start(CHAPTER):
		_fail("P8 schedule rules did not start: " + str(rules.errors))
		return
	rules.join("ann", 1)
	rules.players["ann"]["map"] = "mill_yard"
	rules.players["ann"]["x"] = 9
	rules.players["ann"]["y"] = 12
	rules.players["ann"]["path"] = []
	var on_view: Dictionary = rules.view("ann")
	var here: Dictionary = on_view.get("event_here", {})
	if String(here.get("id", "")) != "PLACEHOLDER mill gather" or String(here.get("place", "")) != "mill_yard":
		_fail("P8 mill gather is not the event here at 07:10: " + str(here))
	if String(here.get("line", "")).strip_edges().is_empty():
		_fail("P8 event_here has no plain line: " + str(here))
	var active_ids := _event_ids(on_view.get("events", {}).get("active", []))
	if not active_ids.has("PLACEHOLDER mill gather"):
		_fail("P8 active event schedule does not list mill gather: " + str(active_ids))
	rules.env.set_time(1, 8 * 60 + 10)
	var off_view: Dictionary = rules.view("ann")
	if not (off_view.get("event_here", {}) as Dictionary).is_empty():
		_fail("P8 event_here stayed on after its window: " + str(off_view.get("event_here", {})))
	var next: Dictionary = off_view.get("events", {}).get("next", {})
	if String(next.get("id", "")) != "PLACEHOLDER mill work" or int(next.get("in_minutes", -1)) != 110:
		_fail("P8 next event from 08:10 is wrong: " + str(next))
	var repeat = WorldEvents.new()
	repeat.setup("res://world/events.json")
	if JSON.stringify(repeat.active_events(7 * 60 + 10)) != JSON.stringify(events.active_events(7 * 60 + 10)):
		_fail("P8 event answer changed between two loads of the same clock")


func _test_p8_new_place_walk_reachable() -> void:
	var map = MapLoader.new()
	if not map.load_file("res://world/maps/mill_yard.txt"):
		_fail("P8 new place map did not load: " + str(map.errors))
		return
	for tile_name: String in ["wall", "wall_top", "roof", "tree"]:
		if not map.tile_heights.has(tile_name) or int(map.tile_heights.get(tile_name, 0)) <= 0:
			_fail("P8 new place map has no positive height for " + tile_name)
	if map.occluders.is_empty():
		_fail("P8 new place map has no occluders from its height fields")
	var view_script = TownViewScene.instantiate()
	root.add_child(view_script)
	var loaded: bool = view_script.load_map("mill_yard")
	view_script.queue_free()
	if not loaded:
		_fail("P8 town view has no map entry for mill_yard")
	var env = WorldEnv.new()
	env.set_time(1, 7 * 60 + 10)
	var rules = WorldRules.new()
	rules.env_override = env
	if not rules.start(CHAPTER):
		_fail("P8 reach rules did not start: " + str(rules.errors))
		return
	rules.join("ann", 1)
	var started_on := String(rules.view("ann").get("map", ""))
	if started_on != "town":
		_fail("P8 reach test did not start in town: " + started_on)
		return
	var walk := rules.handle("ann", "walk", {"to": {"x": 20, "y": 0}}, 0)
	if String(walk.get("ignored", "")) != "":
		_fail("P8 walk to the town exit to the new place was refused: " + str(walk.get("ignored", "")))
		return
	var arrived := ""
	for _step: int in 300:
		rules.step()
		arrived = String(rules.view("ann").get("map", ""))
		if arrived != "town":
			break
	if arrived != "mill_yard":
		_fail("P8 player could not walk from town to mill_yard: " + arrived)
		return
	var arrived_view: Dictionary = rules.view("ann")
	var you: Dictionary = arrived_view.get("you", {})
	if int(you.get("x", -1)) != 9 or int(you.get("y", -1)) != 13:
		_fail("P8 player did not arrive on the mill yard return exit: " + str(you))
	if not String(arrived_view.get("map_name", "")).begins_with("PLACEHOLDER:"):
		_fail("P8 new place has no placeholder display name: " + String(arrived_view.get("map_name", "")))
	var exits: Array = arrived_view.get("exits", [])
	var has_town_exit := false
	for raw_exit: Variant in exits:
		if typeof(raw_exit) == TYPE_DICTIONARY and String((raw_exit as Dictionary).get("to", "")) == "town":
			has_town_exit = true
	if not has_town_exit:
		_fail("P8 new place has no exit back to town: " + str(exits))
	var back := rules.handle("ann", "use_exit", {}, 1)
	if String(back.get("ignored", "")) != "" or String(rules.view("ann").get("map", "")) != "town":
		_fail("P8 new place exit back to town did not work: " + str(back.get("ignored", "")))


func _test_p8_join_once_restart_and_corrupt_state() -> void:
	var temp := _grant_temp_store()
	var store = temp.store
	var env = WorldEnv.new()
	env.set_time(1, 7 * 60 + 10)
	var rules = WorldRules.new()
	rules.store = store
	rules.env_override = env
	if not rules.start(CHAPTER):
		_fail("P8 join rules did not start: " + str(rules.errors))
		store._remove_tree(ProjectSettings.globalize_path(String(temp.get("dir", ""))))
		return
	rules.join("ann", 1)
	_place_interactive_player(rules, "ann", "mill_yard", Vector2i(9, 12))
	var before: int = rules.trade.count_item("ann", "item-might")
	var first: Dictionary = rules.handle("ann", "join_event", {}, 1)
	if String(first.get("ignored", "")) != "" or not bool(first.get("changed", false)):
		_fail("P8 first event join was refused: " + str(first.get("ignored", "")))
	elif String(first.get("view", {}).get("line", "")).strip_edges().is_empty():
		_fail("P8 first event join gave no plain result line")
	if rules.trade.count_item("ann", "item-might") != before + 1:
		_fail("P8 first event join gave no real item result: " + str(rules.trade.count_item("ann", "item-might")))
	if not bool((rules.view("ann").get("event_here", {}) as Dictionary).get("joined", false)):
		_fail("P8 event_here did not show the join state")
	var state_path: String = store.root.path_join("event_join_state.json")
	if not FileAccess.file_exists(state_path):
		_fail("P8 join state file was not saved next to routine_state.json")
	elif typeof(JSON.parse_string(FileAccess.get_file_as_string(state_path))) != TYPE_DICTIONARY:
		_fail("P8 join state file is not readable JSON after the first join")
	var second: Dictionary = rules.handle("ann", "join_event", {}, 2)
	if String(second.get("ignored", "")).is_empty() or String(second.get("ignored", "")).find("already") < 0:
		_fail("P8 second event join was not plainly refused: " + str(second.get("ignored", "")))
	if rules.trade.count_item("ann", "item-might") != before + 1:
		_fail("P8 second event join gave a second result")
	if FileAccess.file_exists(state_path) and typeof(JSON.parse_string(FileAccess.get_file_as_string(state_path))) != TYPE_DICTIONARY:
		_fail("P8 refused join left the join state file unreadable")
	# A failed write during a later action leaves the old join file readable.
	store.fail_write = true
	_place_interactive_player(rules, "ann", "mill_yard", Vector2i(9, 12))
	rules.env.set_time(1, 10 * 60 + 10)
	rules.handle("ann", "join_event", {}, 3)
	store.fail_write = false
	if typeof(JSON.parse_string(FileAccess.get_file_as_string(state_path))) != TYPE_DICTIONARY:
		_fail("P8 half-done join write left the join state file unreadable")
	# Restart at the same clock keeps the join and refuses the same event again.
	var env_again = WorldEnv.new()
	env_again.set_time(1, 7 * 60 + 10)
	var again = WorldRules.new()
	again.store = store
	again.env_override = env_again
	if not again.start(CHAPTER):
		_fail("P8 restart after join did not start: " + str(again.errors))
	else:
		again.join("ann", 2)
		_place_interactive_player(again, "ann", "mill_yard", Vector2i(9, 12))
		if not bool((again.view("ann").get("event_here", {}) as Dictionary).get("joined", false)):
			_fail("P8 restart lost the saved join state")
		var after_restart: Dictionary = again.handle("ann", "join_event", {}, 4)
		if String(after_restart.get("ignored", "")).find("already") < 0 or again.trade.count_item("ann", "item-might") != 0:
			_fail("P8 restart handed out the same event result twice: " + str(after_restart.get("ignored", "")))
	# The mill work event gives one real skill use once, then refuses again.
	again.env.set_time(1, 10 * 60 + 10)
	_place_interactive_player(again, "ann", "mill_yard", Vector2i(9, 12))
	var skill_role := String(again.players["ann"]["role"])
	var skill_before: int = RpgSkills.uses_of(RpgMethod.character(again.party, skill_role), "repair")
	var skill_join: Dictionary = again.handle("ann", "join_event", {}, 5)
	if String(skill_join.get("ignored", "")) != "" or not bool(skill_join.get("changed", false)):
		_fail("P8 mill work skill join was refused: " + str(skill_join.get("ignored", "")))
	elif RpgSkills.uses_of(RpgMethod.character(again.party, skill_role), "repair") != skill_before + 1:
		_fail("P8 mill work join gave no real skill use")
	var skill_again: Dictionary = again.handle("ann", "join_event", {}, 6)
	if String(skill_again.get("ignored", "")).find("already") < 0:
		_fail("P8 second mill work join was not refused plainly: " + str(skill_again.get("ignored", "")))
	# A corrupt join state is refused plainly instead of half-loading.
	var corrupt_path: String = store.root.path_join("event_join_state.json")
	var bad := FileAccess.open(corrupt_path, FileAccess.WRITE)
	if bad != null:
		bad.store_string("{not json")
		bad.close()
	var corrupt = WorldRules.new()
	corrupt.store = store
	corrupt.env_override = env_again
	var corrupt_started: bool = corrupt.start(CHAPTER)
	if corrupt_started:
		_fail("P8 corrupt join state still started the server")
	elif corrupt.errors.size() != 1 or String(corrupt.errors[0]).find("event_join_state.json") < 0:
		_fail("P8 corrupt join state was not refused with one plain file line: " + str(corrupt.errors))
	elif corrupt.world_events != null or corrupt.areas != null:
		_fail("P8 corrupt join state left a half-loaded world")
	store.clear()
	store._remove_tree(ProjectSettings.globalize_path(String(temp.get("dir", ""))))


func _test_p8_unknown_event_kind_rejected() -> void:
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://world/events.json"))
	if typeof(raw) != TYPE_DICTIONARY:
		_fail("P8 unknown kind test could not parse events.json")
		return
	var bad: Dictionary = (raw as Dictionary).duplicate(true)
	((bad["events"] as Array)[0] as Dictionary)["kind"] = "weather"
	var path := _write_temp_events(JSON.stringify(bad))
	var events = WorldEvents.new()
	var loaded: bool = events.setup(path)
	var joined := " ".join(PackedStringArray(events.errors))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	if loaded:
		_fail("P8 loader accepted an event kind outside the five")
	elif joined.find("unknown") < 0 or joined.find("weather") < 0:
		_fail("P8 unknown event kind error is not plain: " + joined)


func _test_p8_client_key_button_and_contract() -> void:
	if NetScript.PROTOCOL_VERSION != 26:
		_fail("P28f protocol version is not 26: " + str(NetScript.PROTOCOL_VERSION))
	if not ControlsScript.action_ids().has("join_event"):
		_fail("P8 controls have no join_event action")
	else:
		var defaults: Dictionary = ControlsScript.default_bindings()
		var has_key_j := false
		for raw: Variant in defaults.get("join_event", {}).get("keyboard", []):
			if typeof(raw) == TYPE_DICTIONARY and int((raw as Dictionary).get("code", 0)) == KEY_J:
				has_key_j = true
		if not has_key_j:
			_fail("P8 join_event action has no J key default")
		var has_pad := false
		for raw: Variant in defaults.get("join_event", {}).get("controller", []):
			if typeof(raw) == TYPE_DICTIONARY and int((raw as Dictionary).get("button", -1)) == JOY_BUTTON_DPAD_LEFT:
				has_pad = true
		if not has_pad:
			_fail("P8 join_event action has no controller D-pad left default")
	var client_source := FileAccess.get_file_as_string("res://server/client.gd")
	for needle: String in ["join_event", "event_here", "_event_button"]:
		if client_source.find(needle) < 0:
			_fail("P8 client does not read or send " + needle)
	if FileAccess.get_file_as_string("res://server/client.tscn").find("EventButton") < 0:
		_fail("P8 client scene has no EventButton")
	var repo_root := ProjectSettings.globalize_path("res://").path_join("..")
	if FileAccess.get_file_as_string(repo_root.path_join("docs/CONTROLS.md")).find("Join event") < 0:
		_fail("P8 docs/CONTROLS.md has no Join event manual line")
	if FileAccess.get_file_as_string(repo_root.path_join("docs/OPTIONS.md")).find("Join event") < 0:
		_fail("P8 docs/OPTIONS.md has no Join event key line")
	var contract_path := repo_root.path_join("docs/network-contract.json")
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(contract_path))
	if typeof(parsed) != TYPE_DICTIONARY:
		_fail("P8 network contract did not parse")
		return
	var contract: Dictionary = parsed
	if int(contract.get("protocol_version", 0)) != 26:
		_fail("P28f network contract protocol is not 26: " + str(contract.get("protocol_version", null)))
	var fields: Dictionary = contract.get("events", {}).get("fields", {})
	for field_name: String in ["event_here", "event_here.joined", "events.active[].place", "events.active[].line", "join_event"]:
		if not fields.has(field_name):
			_fail("P8 network contract events fields missing " + field_name)
	var ids: Array = contract.get("maps", {}).get("ids", [])
	if not ids.has("mill_yard"):
		_fail("P8 network contract maps ids missing mill_yard: " + str(ids))


func _p9_names(count: int) -> Array:
	return ["ann", "bob", "cat", "dan"].slice(0, count)


func _p9_party_rule(rules, who: String) -> Dictionary:
	var raw: Variant = rules.view(who).get("player_party", null)
	if typeof(raw) != TYPE_DICTIONARY:
		return {}
	return raw


func _p9_members(rules, who: String) -> Array:
	var out: Array = []
	for raw: Variant in _p9_party_rule(rules, who).get("members", []):
		if typeof(raw) == TYPE_DICTIONARY:
			out.append(String((raw as Dictionary).get("name", "")))
		elif typeof(raw) == TYPE_STRING:
			out.append(String(raw))
	return out


func _p9_make_party(rules, names: Array) -> bool:
	if names.is_empty():
		return false
	var leader := String(names[0])
	for index in range(1, names.size()):
		var who := String(names[index])
		var sent: Dictionary = rules.handle(leader, "party_invite", {"target": who}, 0)
		if String(sent.get("ignored", "")) != "":
			_fail("P9 party invite was refused: " + str(sent.get("ignored", "")))
			return false
		var accepted: Dictionary = rules.handle(who, "party_accept", {}, 0)
		if String(accepted.get("ignored", "")) != "":
			_fail("P9 party accept was refused: " + str(accepted.get("ignored", "")))
			return false
	return true


func _p9_wild_party_rules(count: int) -> Variant:
	var rules = _rules()
	var names := _p9_names(count)
	rules.fixed_fight_seed = 7
	rules.now_time = 1000.0
	for index in names.size():
		rules.join(String(names[index]), index + 1)
	if rules.creatures == null or (rules.creatures.creatures as Array).is_empty():
		_fail("P9 wild party rules have no creature")
		return rules
	var first: Dictionary = rules.creatures.creatures[0]
	var spawn := Vector2i(int(first.get("x", 0)), int(first.get("y", 0)))
	var spot := _open_adjacent_to_spawn(rules, spawn)
	for who: String in names:
		rules.players[who]["map"] = WorldRules.WILD_MAP
		rules.players[who]["x"] = spot.x
		rules.players[who]["y"] = spot.y
		rules.players[who]["path"] = []
		_rules_hold_town_safe(rules, who)
	return rules


func _p9_party_finish_creature(rules, names: Array) -> bool:
	var first := String(names[0])
	var guard := 0
	while guard < 120:
		guard += 1
		var now: Dictionary = rules.view(first).get("fight", {})
		if now.is_empty():
			return false
		if bool(now.get("finished", false)):
			return String((now.get("result", {}) as Dictionary).get("winner", "")) == "left"
		var turn := String((now.get("creature", {}) as Dictionary).get("turn", ""))
		if turn.is_empty():
			turn = first
		var turn_view: Dictionary = rules.view(turn).get("fight", {})
		var tell := String((turn_view.get("tells", {}) as Dictionary).get("right", ""))
		var pick := "table:m1"
		if tell.contains("gives ground"):
			pick = "table:m2"
		elif tell.contains("presses"):
			pick = "table:m3"
		var played: Dictionary = rules.handle(turn, "fight_move", {"id": pick}, 0)
		if String(played.get("ignored", "")) != "":
			_fail("P9 party creature move was refused for " + turn + ": " + str(played.get("ignored", "")))
			return false
	return false


func _test_p9_party_invite_accept_expiry_and_refusals() -> void:
	var rules = _rules()
	rules.join("ann", 1)
	rules.join("bob", 2)
	rules.join("cat", 3)
	rules.now_time = 500.0
	var no_invite: Dictionary = rules.handle("bob", "party_accept", {}, 0)
	if String(no_invite.get("ignored", "")).find("invite") < 0:
		_fail("P9 accept with no invite was not refused plainly: " + str(no_invite.get("ignored", "")))
	elif String(no_invite.get("ignored", "")).contains("\n"):
		_fail("P9 no-invite refusal was not one plain line")
	if not _p9_party_rule(rules, "bob").is_empty():
		_fail("P9 an uninvited accept put bob in a party")
	var far_ans: Dictionary = rules.handle("ann", "party_accept", {}, 0)
	if String(far_ans.get("ignored", "")).find("invite") < 0:
		_fail("P9 accept by a non-invited player was not refused: " + str(far_ans.get("ignored", "")))
	var invite: Dictionary = rules.handle("ann", "party_invite", {"target": "bob"}, 0)
	if String(invite.get("ignored", "")) != "":
		_fail("P9 party invite failed: " + str(invite.get("ignored", "")))
		return
	# Only bob can accept the invite; cat cannot take it.
	var stolen: Dictionary = rules.handle("cat", "party_accept", {}, 0)
	if String(stolen.get("ignored", "")).find("invite") < 0 or not _p9_party_rule(rules, "cat").is_empty():
		_fail("P9 a player who was not invited accepted: " + str(stolen.get("ignored", "")))
	var accepted: Dictionary = rules.handle("bob", "party_accept", {}, 0)
	if String(accepted.get("ignored", "")) != "":
		_fail("P9 invited player could not accept: " + str(accepted.get("ignored", "")))
	var members := _p9_members(rules, "ann")
	if not members.has("ann") or not members.has("bob") or members.size() != 2:
		_fail("P9 accepted party members are wrong: " + str(members))
	if String(_p9_party_rule(rules, "bob").get("leader", "")) != "ann":
		_fail("P9 party leader is wrong: " + str(_p9_party_rule(rules, "bob")))
	# An invite expires after 30 seconds.
	var exp_invite: Dictionary = rules.handle("ann", "party_invite", {"target": "cat"}, 0)
	if String(exp_invite.get("ignored", "")) != "":
		_fail("P9 second party invite failed: " + str(exp_invite.get("ignored", "")))
	rules.now_time = 531.0
	var expired: Dictionary = rules.handle("cat", "party_accept", {}, 0)
	if String(expired.get("ignored", "")).find("expired") < 0 and String(expired.get("ignored", "")).find("invite") < 0:
		_fail("P9 expired invite was not refused plainly: " + str(expired.get("ignored", "")))
	elif String(expired.get("ignored", "")).contains("\n"):
		_fail("P9 expired invite refusal was not one plain line")
	if _p9_members(rules, "cat").has("cat"):
		_fail("P9 an expired invite still joined the target to the party")
	# Declining an open invite removes it plainly and adds no member.
	rules.now_time = 600.0
	rules.handle("ann", "party_invite", {"target": "cat"}, 0)
	var declined: Dictionary = rules.handle("cat", "party_decline", {}, 0)
	if String(declined.get("ignored", "")) != "" or _p9_members(rules, "cat").has("cat"):
		_fail("P9 party decline failed: " + str(declined.get("ignored", "")))
	var stale_decline: Dictionary = rules.handle("cat", "party_decline", {}, 0)
	if String(stale_decline.get("ignored", "")).find("invite") < 0:
		_fail("P9 second party decline was not refused plainly: " + str(stale_decline.get("ignored", "")))
	# Re-invite for the exact expiry check.
	rules.handle("ann", "party_invite", {"target": "cat"}, 0)
	rules.now_time = 631.0
	var expired2: Dictionary = rules.handle("cat", "party_accept", {}, 0)
	if String(expired2.get("ignored", "")).find("expired") < 0 and String(expired2.get("ignored", "")).find("invite") < 0:
		_fail("P9 second expired invite was not refused plainly: " + str(expired2.get("ignored", "")))
	if _p9_members(rules, "cat").has("cat"):
		_fail("P9 a second expired invite joined the target")
	# Out of reach uses the same reach rule as trade and fight.
	rules.now_time = 700.0
	rules.players["cat"]["x"] = int(rules.players["ann"]["x"]) + 10
	rules.players["cat"]["y"] = int(rules.players["ann"]["y"])
	var too_far: Dictionary = rules.handle("ann", "party_invite", {"target": "cat"}, 0)
	if String(too_far.get("ignored", "")).find("far") < 0:
		_fail("P9 out-of-reach party invite was not refused plainly: " + str(too_far.get("ignored", "")))
	elif String(too_far.get("ignored", "")).contains("\n"):
		_fail("P9 out-of-reach refusal was not one plain line")
	if _p9_members(rules, "cat").has("cat"):
		_fail("P9 an out-of-reach invite added a member")


func _test_p9_party_full_and_already_in_party_refusals() -> void:
	var rules = _rules()
	var names := _p9_names(4)
	for index in names.size():
		rules.join(String(names[index]), index + 1)
	if not _p9_make_party(rules, names):
		return
	var full_members := _p9_members(rules, "ann")
	if full_members.size() != 4:
		_fail("P9 party of four did not form: " + str(full_members))
	# The server seat cap is four, so add a fifth character record only in the test
	# to prove the party capacity refusal on its own.
	var extra: Dictionary = (rules.players["dan"] as Dictionary).duplicate(true)
	extra["online"] = true
	extra["character"] = "eve-character"
	rules.players["eve"] = extra
	var full: Dictionary = rules.handle("ann", "party_invite", {"target": "eve"}, 0)
	if String(full.get("ignored", "")).find("full") < 0:
		_fail("P9 full party invite was not refused plainly: " + str(full.get("ignored", "")))
	elif String(full.get("ignored", "")).contains("\n"):
		_fail("P9 full party refusal was not one plain line")
	if _p9_members(rules, "ann").size() != 4:
		_fail("P9 full party refusal changed the party")
	# An already-in-a-party target is refused plainly too.
	var rules2 = _rules()
	for index in names.size():
		rules2.join(String(names[index]), index + 1)
	if not _p9_make_party(rules2, ["ann", "bob"]):
		return
	if not _p9_make_party(rules2, ["cat", "dan"]):
		return
	var already_target: Dictionary = rules2.handle("ann", "party_invite", {"target": "cat"}, 0)
	if String(already_target.get("ignored", "")).find("already") < 0 or String(already_target.get("ignored", "")).find("party") < 0:
		_fail("P9 invite to a player already in a party was not refused plainly: " + str(already_target.get("ignored", "")))
	elif String(already_target.get("ignored", "")).contains("\n"):
		_fail("P9 already-in-party refusal was not one plain line")
	var same_party: Dictionary = rules2.handle("ann", "party_invite", {"target": "bob"}, 0)
	if String(same_party.get("ignored", "")).find("already") < 0:
		_fail("P9 invite to a player already in the same party was not refused: " + str(same_party.get("ignored", "")))
	if _p9_members(rules2, "cat").size() != 2 or _p9_members(rules2, "cat").has("ann"):
		_fail("P9 already-in-party refusal changed the other party")


func _test_p9_party_leave_kick_and_handover() -> void:
	var rules = _rules()
	var names := _p9_names(3)
	for index in names.size():
		rules.join(String(names[index]), index + 1)
	if not _p9_make_party(rules, names):
		return
	var bob_leave: Dictionary = rules.handle("bob", "party_leave", {}, 0)
	if String(bob_leave.get("ignored", "")) != "":
		_fail("P9 party leave failed: " + str(bob_leave.get("ignored", "")))
	if not _p9_party_rule(rules, "bob").is_empty():
		_fail("P9 leaving left bob in a party")
	var left_members := _p9_members(rules, "ann")
	if left_members.size() != 2 or not left_members.has("ann") or not left_members.has("cat"):
		_fail("P9 party leave removed the wrong member: " + str(left_members))
	var kick: Dictionary = rules.handle("ann", "party_kick", {"target": "cat"}, 0)
	if String(kick.get("ignored", "")) != "":
		_fail("P9 leader kick failed: " + str(kick.get("ignored", "")))
	if not _p9_party_rule(rules, "cat").is_empty() or _p9_members(rules, "ann").size() != 1:
		_fail("P9 kick did not remove the target: " + str(_p9_members(rules, "ann")))
	# Leadership passes to the next member, and the last member removes the party.
	var rules2 = _rules()
	rules2.join("ann", 1)
	rules2.join("bob", 2)
	rules2.join("cat", 3)
	if not _p9_make_party(rules2, ["ann", "bob", "cat"]):
		return
	var ann_leave: Dictionary = rules2.handle("ann", "party_leave", {}, 0)
	if String(ann_leave.get("ignored", "")) != "":
		_fail("P9 leader leave failed: " + str(ann_leave.get("ignored", "")))
	var handed: Dictionary = _p9_party_rule(rules2, "bob")
	if String(handed.get("leader", "")) != "bob":
		_fail("P9 leadership did not pass to the next member: " + str(handed))
	if _p9_members(rules2, "bob").size() != 2:
		_fail("P9 leader leave changed the member count: " + str(_p9_members(rules2, "bob")))
	var bob_leave2: Dictionary = rules2.handle("bob", "party_leave", {}, 0)
	if String(bob_leave2.get("ignored", "")) != "":
		_fail("P9 second leader leave failed: " + str(bob_leave2.get("ignored", "")))
	if String(_p9_party_rule(rules2, "cat").get("leader", "")) != "cat":
		_fail("P9 leadership did not pass to the last member: " + str(_p9_party_rule(rules2, "cat")))
	var last_leave: Dictionary = rules2.handle("cat", "party_leave", {}, 0)
	if String(last_leave.get("ignored", "")) != "":
		_fail("P9 last member leave failed: " + str(last_leave.get("ignored", "")))
	if not _p9_party_rule(rules2, "cat").is_empty():
		_fail("P9 last member leaving did not remove the party")


func _test_p9_party_view_own_only() -> void:
	var rules = _rules()
	var names := _p9_names(4)
	for index in names.size():
		rules.join(String(names[index]), index + 1)
	if not _p9_make_party(rules, ["ann", "bob"]):
		return
	if not _p9_make_party(rules, ["cat", "dan"]):
		return
	var ann_text := JSON.stringify(_p9_party_rule(rules, "ann"))
	if ann_text.find("cat") >= 0 or ann_text.find("dan") >= 0:
		_fail("P9 ann view showed another party's members: " + ann_text)
	var cat_text := JSON.stringify(_p9_party_rule(rules, "cat"))
	if cat_text.find("ann") >= 0 or cat_text.find("bob") >= 0:
		_fail("P9 cat view showed another party's members: " + cat_text)
	var ann_party := _p9_party_rule(rules, "ann")
	for key: String in ["leader", "members", "in_fight"]:
		if not ann_party.has(key):
			_fail("P9 own party view is missing " + key + ": " + str(ann_party))
	if String(ann_party.get("leader", "")) != "ann":
		_fail("P9 own party view has the wrong leader: " + str(ann_party))
	for raw_member: Variant in ann_party.get("members", []):
		if typeof(raw_member) != TYPE_DICTIONARY or String((raw_member as Dictionary).get("name", "")).is_empty():
			_fail("P9 own party view member has no name: " + str(raw_member))
	if rules.view("ann").has("parties") or rules.view("ann").has("party_list"):
		_fail("P9 view added a global party list")


func _test_p9_party_state_restart_and_corrupt() -> void:
	var temp := _grant_temp_store()
	var store = temp.store
	var env = WorldEnv.new()
	env.set_time(1, 7 * 60 + 10)
	var rules = WorldRules.new()
	rules.store = store
	rules.env_override = env
	if not rules.start(CHAPTER):
		_fail("P9 party rules did not start: " + str(rules.errors))
		store._remove_tree(ProjectSettings.globalize_path(String(temp.get("dir", ""))))
		return
	rules.join("ann", 1)
	rules.join("bob", 2)
	if not _p9_make_party(rules, ["ann", "bob"]):
		store._remove_tree(ProjectSettings.globalize_path(String(temp.get("dir", ""))))
		return
	rules.save_all()
	var state_path: String = store.root.path_join("party_state.json")
	if not FileAccess.file_exists(state_path):
		_fail("P9 party state file was not saved beside routine_state.json")
	elif typeof(JSON.parse_string(FileAccess.get_file_as_string(state_path))) != TYPE_DICTIONARY:
		_fail("P9 party state file is not readable JSON")
	var again = WorldRules.new()
	again.store = store
	again.env_override = env
	if not again.start(CHAPTER):
		_fail("P9 restart with saved party state failed: " + str(again.errors))
	else:
		again.join("ann", 2)
		again.join("bob", 3)
		var members := _p9_members(again, "ann")
		if not members.has("ann") or not members.has("bob") or String(_p9_party_rule(again, "ann").get("leader", "")) != "ann":
			_fail("P9 restart lost the saved party state: " + str(_p9_party_rule(again, "ann")))
	# A corrupt party state is refused plainly with one line naming the file.
	var bad := FileAccess.open(state_path, FileAccess.WRITE)
	if bad != null:
		bad.store_string("{not json")
		bad.close()
	var corrupt = WorldRules.new()
	corrupt.store = store
	corrupt.env_override = env
	var corrupt_started: bool = corrupt.start(CHAPTER)
	if corrupt_started:
		_fail("P9 corrupt party state still started the server")
	elif corrupt.errors.size() != 1 or String(corrupt.errors[0]).find("party_state.json") < 0:
		_fail("P9 corrupt party state was not refused with one plain file line: " + str(corrupt.errors))
	elif typeof(corrupt.get("parties")) == TYPE_DICTIONARY and not (corrupt.get("parties") as Dictionary).is_empty():
		_fail("P9 corrupt party state left a half-loaded party")
	store.clear()
	store._remove_tree(ProjectSettings.globalize_path(String(temp.get("dir", ""))))


func _test_p9_party_creature_fight_two_and_four() -> void:
	for count: int in [2, 4]:
		var rules = _p9_wild_party_rules(count)
		var names := _p9_names(count)
		if not _p9_make_party(rules, names):
			continue
		rules.party["items"] = []
		var before_scores: Dictionary = {}
		for who: String in names:
			before_scores[who] = _skill_score_for(rules, String(who))
		var first: Dictionary = rules.creatures.creatures[0]
		var spawn := Vector2i(int(first.get("x", 0)), int(first.get("y", 0)))
		var started: Dictionary = rules.handle(String(names[0]), "fight_creature", {}, 0)
		if String(started.get("ignored", "")) != "":
			_fail("P9 party of " + str(count) + " could not start a creature fight: " + str(started.get("ignored", "")))
			continue
		var fid := String(rules.players[String(names[0])].get("fight_id", ""))
		if fid.is_empty():
			_fail("P9 party fight did not start")
			continue
		for who: String in names:
			if String(rules.players[who].get("fight_id", "")) != fid:
				_fail("P9 party member " + who + " did not join the same creature fight")
		var fv: Dictionary = rules.view(String(names[0])).get("fight", {})
		if String((fv.get("creature", {}) as Dictionary).get("turn", "")) != String(names[0]):
			_fail("P9 party fight first turn is not the starter: " + str(fv.get("creature", {})))
		for who: String in names:
			var in_fight: Array = _p9_party_rule(rules, who).get("in_fight", [])
			if not in_fight.has(who):
				_fail("P9 own party view does not show " + who + " in the fight: " + str(_p9_party_rule(rules, who)))
		# A member who is not active cannot act out of turn.
		if count >= 2:
			var out_of_turn: Dictionary = rules.handle(String(names[1]), "fight_move", {"id": "table:m1"}, 0)
			if String(out_of_turn.get("ignored", "")).is_empty():
				_fail("P9 a party member acted out of turn")
		var health_before := int((fv.get("creature", {}) as Dictionary).get("health", 0))
		var guard := 0
		while guard < 120:
			guard += 1
			var now: Dictionary = rules.view(String(names[0])).get("fight", {})
			if now.is_empty() or bool(now.get("finished", false)):
				break
			var turn := String((now.get("creature", {}) as Dictionary).get("turn", ""))
			if turn.is_empty():
				turn = String(names[0])
			var turn_view: Dictionary = rules.view(turn).get("fight", {})
			var tell := String((turn_view.get("tells", {}) as Dictionary).get("right", ""))
			var pick := "table:m1"
			if tell.contains("gives ground"):
				pick = "table:m2"
			elif tell.contains("presses"):
				pick = "table:m3"
			var played: Dictionary = rules.handle(turn, "fight_move", {"id": pick}, 0)
			if String(played.get("ignored", "")) != "":
				_fail("P9 party of " + str(count) + " move refused: " + str(played.get("ignored", "")))
				break
			if guard == 1:
				var health_after := int((rules.view(String(names[0])).get("fight", {}).get("creature", {}) as Dictionary).get("health", 0))
				var other_health := int((rules.view(String(names[1])).get("fight", {}).get("creature", {}) as Dictionary).get("health", 0))
				if health_after != other_health:
					_fail("P9 party members see different shared creature health")
				if health_after > health_before:
					_fail("P9 party creature health rose after a hit")
		var done: Dictionary = rules.view(String(names[0])).get("fight", {})
		if String((done.get("result", {}) as Dictionary).get("winner", "")) != "left":
			_fail("P9 party of " + str(count) + " did not win the creature fight: " + str(done.get("result", {})))
			continue
		var result: Dictionary = done.get("result", {})
		var shares: Array = result.get("share_lines", [])
		if shares.size() != count:
			_fail("P9 party of " + str(count) + " did not give one share line per member: " + str(shares))
		for who: String in names:
			var member_view: Dictionary = rules.view(who).get("fight", {})
			var member_shares: Array = (member_view.get("result", {}) as Dictionary).get("share_lines", [])
			if member_shares.size() != count:
				_fail("P9 " + who + " did not see the party share lines: " + str(member_shares))
			var last: Dictionary = rules.players[who].get("last_fight", {})
			if (last.get("result", last) as Dictionary).get("share_lines", []).size() != count and last.get("share_lines", []).size() != count:
				_fail("P9 " + who + " last_fight lost the share lines: " + str(last))
		if rules.ground.count_at(spawn, "item-might", WorldRules.WILD_MAP) != 1:
			_fail("P9 party kill duplicated the item drop: " + str(rules.ground.piles_at(spawn, WorldRules.WILD_MAP)))
		var raised := 0
		for who: String in names:
			if _skill_score_for(rules, who) > int(before_scores[who]):
				raised += 1
		if raised != count:
			_fail("P9 acting members did not each get their own skill credit: " + str(raised) + " of " + str(count))
		for who: String in names:
			rules.handle(who, "fight_close", {}, 0)
		if not (rules.view(String(names[0])).get("fight", {}) as Dictionary).is_empty():
			_fail("P9 closing the party fight left it open")


func _test_p9_party_member_drop_out_of_reach_and_leave() -> void:
	# Moving out of reach drops one member while the fight stays open for the other.
	var rules = _p9_wild_party_rules(2)
	if not _p9_make_party(rules, ["ann", "bob"]):
		return
	var started: Dictionary = rules.handle("ann", "fight_creature", {}, 0)
	if String(started.get("ignored", "")) != "":
		_fail("P9 drop test could not start the party fight: " + str(started.get("ignored", "")))
		return
	var spot := Vector2i(int(rules.players["bob"]["x"]), int(rules.players["bob"]["y"]))
	var far := _p9_far_tile(rules, WorldRules.WILD_MAP, spot)
	if far.x < 0:
		_fail("P9 drop test found no far wild tile")
		return
	var walk: Dictionary = rules.handle("bob", "walk", {"to": {"x": far.x, "y": far.y}}, 0)
	if String(walk.get("ignored", "")) != "":
		_fail("P9 drop test walk was refused: " + str(walk.get("ignored", "")))
	var steps := 0
	while steps < 80 and not String(rules.players["bob"].get("fight_id", "")).is_empty() and not (rules.players["bob"].get("path", []) as Array).is_empty():
		steps += 1
		rules.step()
	if not String(rules.players["bob"].get("fight_id", "")).is_empty():
		_fail("P9 member moving out of reach did not drop out of the fight")
	if String(rules.players["ann"].get("fight_id", "")).is_empty():
		_fail("P9 member dropping out of reach broke the fight for the others")
	if not (rules.view("bob").get("fight", {}) as Dictionary).is_empty():
		_fail("P9 dropped member still sees the fight")
	var in_fight_bob: Array = _p9_party_rule(rules, "ann").get("in_fight", [])
	if in_fight_bob.has("bob") or not in_fight_bob.has("ann"):
		_fail("P9 own party view has wrong in_fight after a drop: " + str(in_fight_bob))
	var closed := _p9_party_finish_creature(rules, ["ann"])
	if not closed:
		_fail("P9 remaining member could not finish the fight after a drop")
	else:
		var shares: Array = (rules.view("ann").get("fight", {}).get("result", {}) as Dictionary).get("share_lines", [])
		if shares.size() != 1:
			_fail("P9 dropped member still got a share line: " + str(shares))
	# Leaving the party during the fight also drops only that member.
	var rules2 = _p9_wild_party_rules(2)
	if not _p9_make_party(rules2, ["ann", "bob"]):
		return
	var started2: Dictionary = rules2.handle("ann", "fight_creature", {}, 0)
	if String(started2.get("ignored", "")) != "":
		_fail("P9 leave-in-fight test could not start: " + str(started2.get("ignored", "")))
		return
	var left: Dictionary = rules2.handle("bob", "party_leave", {}, 0)
	if String(left.get("ignored", "")) != "":
		_fail("P9 leaving party during a fight failed: " + str(left.get("ignored", "")))
	if not String(rules2.players["bob"].get("fight_id", "")).is_empty():
		_fail("P9 leaving the party did not drop the member from the fight")
	if String(rules2.players["ann"].get("fight_id", "")).is_empty():
		_fail("P9 leaving the party broke the fight for the others")


func _p9_far_tile(rules, map_id: String, from: Vector2i) -> Vector2i:
	var current = rules._map_of(map_id)
	if current == null:
		return Vector2i(-1, -1)
	for y in int(current.height):
		for x in int(current.width):
			var tile := Vector2i(x, y)
			if not current.walkable(tile.x, tile.y) or current.tile_at(tile.x, tile.y) == "void":
				continue
			if not rules.areas.exit_at(map_id, tile).is_empty():
				continue
			if absi(tile.x - from.x) + absi(tile.y - from.y) >= WorldRules.FIGHT_REACH + 3:
				return tile
	return Vector2i(-1, -1)


func _skill_score_for(rules, name: String) -> int:
	var role := String(rules.players[name].get("role", ""))
	var holder: Dictionary = rules.party.get("characters", {}).get(role, {})
	var state := Progress.skills_of(holder, Progress.load_config())
	var total := 0
	for sid: Variant in state:
		total += int(state[sid].get("level", 0)) * 1000 + int(state[sid].get("experience", 0))
	return total


func _test_p9_party_client_docs_and_contract() -> void:
	if NetScript.PROTOCOL_VERSION != 26:
		_fail("P28f protocol version is not 26: " + str(NetScript.PROTOCOL_VERSION))
	var client_source := FileAccess.get_file_as_string("res://server/client.gd")
	for needle: String in ["party", "party_invite", "party_accept", "party_decline", "party_leave", "party_kick", "party accept", "party leave", "party kick"]:
		if client_source.find(needle) < 0:
			_fail("P9 client source is missing " + needle)
	var repo_root := ProjectSettings.globalize_path("res://").path_join("..")
	var controls := FileAccess.get_file_as_string(repo_root.path_join("docs/CONTROLS.md"))
	var options := FileAccess.get_file_as_string(repo_root.path_join("docs/OPTIONS.md"))
	var guide := FileAccess.get_file_as_string(repo_root.path_join("docs/PLAY-GUIDE.md"))
	for needle: String in ["party <name>", "party accept", "party decline", "party leave", "party kick"]:
		if controls.find(needle) < 0:
			_fail("P9 docs/CONTROLS.md is missing " + needle)
		if options.find(needle) < 0:
			_fail("P9 docs/OPTIONS.md is missing " + needle)
		if guide.find(needle) < 0:
			_fail("P9 docs/PLAY-GUIDE.md is missing " + needle)
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(repo_root.path_join("docs/network-contract.json")))
	if typeof(parsed) != TYPE_DICTIONARY:
		_fail("P9 network contract did not parse")
		return
	var contract: Dictionary = parsed
	if int(contract.get("protocol_version", 0)) != 26:
		_fail("P28f network contract protocol is not 26: " + str(contract.get("protocol_version", null)))
	var fields: Dictionary = contract.get("parties", {}).get("fields", {})
	for field_name: String in ["player_party", "player_party.leader", "player_party.members", "player_party.in_fight", "party_invite", "party_accept", "party_decline", "party_leave", "party_kick"]:
		if not fields.has(field_name):
			_fail("P9 network contract parties fields missing " + field_name)


func _test_players_are_drawn_from_the_palette() -> void:
	var palette = Palette.new()
	palette.load_file()
	for role: String in ["vanguard", "weaver", "sentinel", "cipher", "now"]:
		if not palette.has(role):
			_fail("the palette has no " + role + " colour for a player")
	var rules = _rules()
	rules.join("ann", 1)
	rules.join("bob", 2)
	var view: Dictionary = rules.view("ann")
	var view_node = TownViewScene.instantiate()
	root.add_child(view_node)
	view_node.set_view(view)
	if view_node.players.size() != 2:
		_fail("the town view does not hold both players: " + str(view_node.players.size()))
	for p: Dictionary in view_node.players:
		if String(p.get("name", "")).is_empty() or String(p.get("role", "")).is_empty():
			_fail("a player has no name or role: " + str(p))
	view_node.queue_free()
	rules.handle("ann", "walk", {"to": {"x": 16, "y": 13}}, 1)
	rules.step()
	var moved: Dictionary = rules.view("ann")
	var view2 = TownViewScene.instantiate()
	root.add_child(view2)
	view2.set_view(moved)
	var now_count := 0
	for p: Dictionary in view2.players:
		if bool(p.get("now", false)):
			now_count += 1
	if now_count != 1:
		_fail("the now colour is not on the player on the marked tile")
	view2.queue_free()


func _test_the_beat_still_happens() -> void:
	var rules = _rules()
	rules.join("ann", 1)
	var beat_before: String = rules.beat_id
	var party_before: Dictionary = rules.party.duplicate(true)
	rules.handle("ann", "walk", {"to": {"x": 16, "y": 15}}, 1)
	rules.step()
	var early: Dictionary = rules.handle("ann", "press", {}, 2)
	if bool(early.get("view", {}).get("page", true)):
		_fail("the chapter opened away from the marked tile")
	if String(early.get("view", {}).get("line", "")).find("Nothing here") < 0:
		_fail("pressing away from the mark says nothing useful")
	rules.handle("ann", "walk", {"to": {"x": 16, "y": 13}}, 3)
	var guard := 0
	while not rules.players["ann"]["path"].is_empty() and guard < 100:
		rules.step()
		guard += 1
	if rules.beat_id != beat_before:
		_fail("walking changed the beat: " + rules.beat_id)
	if rules.party != party_before:
		_fail("walking changed the party, the traits or the numbers")
	var opened: Dictionary = rules.handle("ann", "press", {}, 4)
	if not bool(opened.get("view", {}).get("page", false)):
		_fail("pressing on the marked tile did not open the chapter page")
	if String(opened.get("view", {}).get("beat", "")) != beat_before:
		_fail("opening the chapter page changed the beat")
	if not (opened.get("view", {}).get("buttons", []) as Array).size() > 0:
		_fail("the chapter page has no buttons")
	var closed: Dictionary = rules.handle("ann", "close", {}, 5)
	if bool(closed.get("view", {}).get("page", true)):
		_fail("the chapter page does not close back to the town")


func _test_a_door_names_itself() -> void:
	var env = WorldEnv.new()
	env.set_time(1, 9 * 60)
	var rules = WorldRules.new()
	rules.env_override = env
	if not rules.start(CHAPTER):
		_fail("the door test rules did not start: " + str(rules.errors))
		return
	rules.join("ann", 1)
	_place_interactive_player(rules, "ann", "town", Vector2i(9, 11))
	var door: Dictionary = _interactive_for(rules, "town", "door", "open_close")
	var open_answer: Dictionary = rules.handle("ann", "use", {"id": String(door.get("id", ""))}, 1)
	if String(open_answer.get("ignored", "")) != "":
		_fail("the door test could not open the door from reach: " + str(open_answer.get("ignored", "")))
	rules.handle("ann", "walk", {"to": {"x": 9, "y": 10}}, 2)
	var guard := 0
	while not rules.players["ann"]["path"].is_empty() and guard < 100:
		rules.step()
		guard += 1
	var here: Dictionary = rules.view("ann").get("you", {})
	if int(here.get("x", -1)) != 9 or int(here.get("y", -1)) != 10:
		_fail("the character did not reach the door: " + str(here))
	var pressed: Dictionary = rules.handle("ann", "press", {}, 3)
	var line := String(pressed.get("view", {}).get("line", ""))
	if line.find("door") < 0 or line.find("9") < 0 or line.find("10") < 0:
		_fail("a door does not say which door it is: " + line)
	if bool(pressed.get("view", {}).get("page", false)):
		_fail("a door opened the chapter page")


func _test_wild_map_has_path_and_gates() -> void:
	var town = MapLoader.new()
	if not town.load_file(TOWN):
		_fail("the town map does not load: " + str(town.errors))
		return
	if town.gate != Vector2i(19, 29):
		_fail("the town gate is not the free bottom edge tile 19, 29: " + str(town.gate))
	if town.gate.y != town.height - 1:
		_fail("the town gate is not on the town edge: " + str(town.gate))
	if not town.walkable(town.gate.x, town.gate.y):
		_fail("the town gate tile is not walkable: " + str(town.gate))
	if town.tile_at(town.gate.x, town.gate.y) != "grass":
		_fail("the town gate tile is not free grass: " + town.tile_at(town.gate.x, town.gate.y))
	var town_route: Array = PathFinder.find(town, Vector2i(16, 14), town.gate)
	if town_route.is_empty():
		_fail("the town gate cannot be reached from the town start")
	for tile: Vector2i in town_route:
		if not town.walkable(tile.x, tile.y):
			_fail("a step toward the town gate is blocked: " + str(tile))
	var wild = MapLoader.new()
	if not wild.load_file(WILD):
		_fail("the wild map does not load: " + str(wild.errors))
		return
	if wild.width != 24 or wild.height != 18:
		_fail("the wild map is not 24 by 18: " + str(wild.width) + " by " + str(wild.height))
	if wild.name != "wild":
		_fail("the wild map has no wild name: " + wild.name)
	if wild.gate != Vector2i(11, 0):
		_fail("the wild gate is not the top edge tile 11, 0: " + str(wild.gate))
	if not wild.walkable(wild.gate.x, wild.gate.y):
		_fail("the wild gate tile is not walkable: " + str(wild.gate))
	if wild.tile_at(wild.gate.x, wild.gate.y) != "ground":
		_fail("the wild gate tile is not on the dirt path: " + wild.tile_at(wild.gate.x, wild.gate.y))
	for y in wild.height:
		for x in wild.width:
			var tile: String = wild.tile_at(x, y)
			if not ["grass", "ground", "water"].has(tile):
				_fail("the wild map uses a tile outside the existing plain set: " + tile)
				return
	for tile: String in [
		"road", "pavement", "wall", "wall_top", "door", "window", "lamp", "car", "bench", "bin", "fence", "sign", "void"
	]:
		if wild.count(tile) > 0:
			_fail("the wild map has a paved town tile: " + tile)
	if wild.count("grass") <= wild.count("ground") or wild.count("water") <= 0:
		_fail("the wild map does not read as rough ground and water around a path")
	var wild_route: Array = PathFinder.find(wild, wild.gate, Vector2i(13, 17))
	if wild_route.is_empty():
		_fail("the wild dirt path from the gate is not clear to the inner area")
		return
	if wild_route[wild_route.size() - 1] != Vector2i(13, 17):
		_fail("the wild path does not reach the inner dirt tile")
	for tile: Vector2i in wild_route:
		if not wild.walkable(tile.x, tile.y):
			_fail("a step of the wild path is blocked: " + str(tile))


func _area_free_tile(rules, area_id: String, avoid_exits := true) -> Vector2i:
	var current = rules._map_of(area_id)
	if current == null:
		return Vector2i(-1, -1)
	for y in int(current.height):
		for x in int(current.width):
			var tile := Vector2i(x, y)
			if not current.walkable(tile.x, tile.y) or current.tile_at(tile.x, tile.y) == "void":
				continue
			if avoid_exits and not rules.areas.exit_at(area_id, tile).is_empty():
				continue
			if rules._tile_occupied(area_id, tile, "__nobody__"):
				continue
			return tile
	return Vector2i(-1, -1)


func _area_free_adjacent(rules, area_id: String, tile: Vector2i) -> Vector2i:
	var current = rules._map_of(area_id)
	if current == null:
		return Vector2i(-1, -1)
	for step: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var spot := tile + step
		if not current.walkable(spot.x, spot.y) or current.tile_at(spot.x, spot.y) == "void":
			continue
		if not rules.areas.exit_at(area_id, spot).is_empty():
			continue
		if rules._tile_occupied(area_id, spot, "ann"):
			continue
		return spot
	return Vector2i(-1, -1)


func _area_exit_line(rules, from_id: String, to_id: String) -> String:
	if from_id == WorldRules.TOWN_MAP and to_id == WorldRules.WILD_MAP:
		return WorldRules.GATE_OUT_LINE
	if from_id == WorldRules.WILD_MAP and to_id == WorldRules.TOWN_MAP:
		return WorldRules.GATE_IN_LINE
	return WorldRules.EXIT_LINE_PREFIX + rules.areas.display_name(to_id)


func _test_area_exits_move_both_ways() -> void:
	var rules = _rules()
	rules.join("ann", 1)
	var seq := 0
	var checked := 0
	for raw_area: Variant in rules.areas.all_areas():
		var area: Dictionary = raw_area
		var from_id := String(area.get("id", ""))
		var exits: Array = area.get("exits", [])
		if exits.is_empty():
			_fail("an area has no exits: " + from_id)
		for raw_exit: Variant in exits:
			var exit: Dictionary = raw_exit
			var to_id := String(exit.get("to", ""))
			var exit_tile := Vector2i(int(exit.get("x", -1)), int(exit.get("y", -1)))
			var back: Dictionary = rules.areas.return_exit(to_id, from_id)
			if back.is_empty():
				_fail("an exit has no matching return exit: " + from_id + " -> " + to_id)
				continue
			var back_tile := Vector2i(int(back.get("x", -1)), int(back.get("y", -1)))
			var dest = rules._map_of(to_id)
			if dest == null or not dest.walkable(back_tile.x, back_tile.y):
				_fail("an exit return tile is blocked: " + from_id + " -> " + to_id + " " + str(back_tile))
				continue
			# Use the exit action while standing on the exit tile.
			rules.players["ann"]["map"] = from_id
			rules.players["ann"]["x"] = exit_tile.x
			rules.players["ann"]["y"] = exit_tile.y
			rules.players["ann"]["path"] = []
			seq += 1
			var used: Dictionary = rules.handle("ann", "use_exit", {}, seq)
			var used_view: Dictionary = rules.view("ann")
			var used_you: Dictionary = used_view.get("you", {})
			if String(used.get("ignored", "")) != "" or String(used_view.get("map", "")) != to_id:
				_fail("use_exit did not move " + from_id + " -> " + to_id + ": " + str(used.get("ignored", "")))
				continue
			if int(used_you.get("x", -1)) != back_tile.x or int(used_you.get("y", -1)) != back_tile.y:
				_fail("use_exit did not land on the return exit " + str(back_tile) + ": " + str(used_you))
			if not (used_view.get("path", []) as Array).is_empty():
				_fail("use_exit did not clear the path: " + str(used_view.get("path", [])))
			if String(used_view.get("line", "")) != _area_exit_line(rules, from_id, to_id):
				_fail("use_exit line is wrong for " + from_id + " -> " + to_id + ": " + String(used_view.get("line", "")))
			if String(used_view.get("map_name", "")) != rules.areas.display_name(to_id):
				_fail("the view map_name is wrong after an exit: " + String(used_view.get("map_name", "")))
			var shown_exits: Array = used_view.get("exits", [])
			if shown_exits.size() != (rules.areas.exits_of(to_id) as Array).size():
				_fail("the view exits do not match the area exits on " + to_id + ": " + str(shown_exits))
			for raw_shown: Variant in shown_exits:
				var shown: Dictionary = raw_shown
				for key: String in ["x", "y", "to", "to_name"]:
					if not shown.has(key):
						_fail("a view exit is missing " + key + ": " + str(shown))
				if String(shown.get("to_name", "")) != rules.areas.display_name(String(shown.get("to", ""))):
					_fail("a view exit destination name drifted: " + str(shown))
			var here_map = rules._map_of(to_id)
			if used_you.get("x", -1) < 0 or used_you.get("y", -1) < 0 or int(used_you.get("x", -1)) >= int(here_map.width) or int(used_you.get("y", -1)) >= int(here_map.height):
				_fail("an exit placed the player outside map bounds on " + to_id + ": " + str(used_you))
			# Walk onto the exit tile from an adjacent tile.
			var spot := _area_free_adjacent(rules, from_id, exit_tile)
			if spot.x < 0:
				_fail("no free adjacent tile to walk onto an exit: " + from_id + " " + str(exit_tile))
				continue
			rules.players["ann"]["map"] = from_id
			rules.players["ann"]["x"] = spot.x
			rules.players["ann"]["y"] = spot.y
			rules.players["ann"]["path"] = []
			seq += 1
			var walked: Dictionary = rules.handle("ann", "walk", {"to": {"x": exit_tile.x, "y": exit_tile.y}}, seq)
			if not bool(walked.get("changed", false)):
				_fail("walk onto an exit was refused: " + str(walked.get("ignored", "")))
				continue
			var guard := 0
			while String(rules.view("ann").get("map", "")) == from_id and guard < 12:
				rules.step()
				guard += 1
			var stepped: Dictionary = rules.view("ann")
			var stepped_you: Dictionary = stepped.get("you", {})
			if String(stepped.get("map", "")) != to_id:
				_fail("stepping onto an exit did not move " + from_id + " -> " + to_id)
				continue
			if int(stepped_you.get("x", -1)) != back_tile.x or int(stepped_you.get("y", -1)) != back_tile.y:
				_fail("stepping onto an exit did not land on the return exit: " + str(stepped_you))
			if String(stepped.get("line", "")) != _area_exit_line(rules, from_id, to_id):
				_fail("exit step line is wrong for " + from_id + " -> " + to_id + ": " + String(stepped.get("line", "")))
			checked += 1
	if checked < 8:
		_fail("not every exit was checked both ways: " + str(checked))
	# Plain client exit command sends the server action.
	var sent: Array = []
	var client = ClientScene.instantiate()
	client.address = ""
	root.add_child(client)
	client.link = func(message: Dictionary) -> void: sent.append(message.duplicate(true))
	client.submit_command("exit")
	if sent.is_empty() or String(sent[sent.size() - 1].get("action", "")) != "use_exit":
		_fail("the plain exit command did not send use_exit: " + str(sent))
	client.queue_free()


func _test_area_exit_refusals_and_bounds() -> void:
	var rules = _rules()
	rules.join("ann", 1)
	rules.join("bob", 2)
	var market = rules._map_of("market_lane")
	if market == null:
		_fail("the market lane map did not load for the refusal test")
		return
	var free := _area_free_tile(rules, "market_lane")
	rules.players["ann"]["map"] = "market_lane"
	rules.players["ann"]["x"] = free.x
	rules.players["ann"]["y"] = free.y
	rules.players["ann"]["path"] = []
	var before_blocked := _gate_state(rules.players["ann"])
	var wall := Vector2i(10, 3)
	if market.walkable(wall.x, wall.y):
		_fail("the market wall tile is walkable for the blocked test")
	var blocked: Dictionary = rules.handle("ann", "walk", {"to": {"x": wall.x, "y": wall.y}}, 1)
	if String(blocked.get("ignored", "")) != "that tile is blocked":
		_fail("a walk into a market wall was not refused: " + str(blocked.get("ignored", "")))
	if _gate_state(rules.players["ann"]) != before_blocked:
		_fail("a blocked market walk changed the map, tile or path")
	var out_walk: Dictionary = rules.handle("ann", "walk", {"to": {"x": -5, "y": 999}}, 2)
	if String(out_walk.get("ignored", "")) == "":
		_fail("an out-of-bounds walk was not refused: " + str(out_walk.get("ignored", "")))
	if _gate_state(rules.players["ann"]) != before_blocked:
		_fail("an out-of-bounds walk changed the map, tile or path")
	# Another player standing on the return exit refuses the move.
	var town_exit := Vector2i(1, 15)
	var market_return := Vector2i(24, 7)
	rules.players["ann"]["map"] = WorldRules.TOWN_MAP
	rules.players["ann"]["x"] = town_exit.x
	rules.players["ann"]["y"] = town_exit.y
	rules.players["ann"]["path"] = []
	rules.players["bob"]["map"] = "market_lane"
	rules.players["bob"]["x"] = market_return.x
	rules.players["bob"]["y"] = market_return.y
	rules.players["bob"]["path"] = []
	var occupied_before := _gate_state(rules.players["bob"])
	var occupied: Dictionary = rules.handle("ann", "use_exit", {}, 3)
	if String(occupied.get("ignored", "")) != WorldRules.EXIT_BLOCKED_LINE:
		_fail("an occupied return exit was not refused: " + str(occupied.get("ignored", "")))
	if String(rules.players["ann"].get("map", "")) != WorldRules.TOWN_MAP or int(rules.players["ann"].get("x", -1)) != town_exit.x:
		_fail("an occupied exit moved the player: " + _gate_state(rules.players["ann"]))
	if String(rules.players["ann"].get("line", "")) != WorldRules.EXIT_BLOCKED_LINE:
		_fail("an occupied exit gave no blocked line: " + String(rules.players["ann"].get("line", "")))
	if _gate_state(rules.players["bob"]) != occupied_before:
		_fail("an occupied exit moved the player standing on it")
	# The same refusal when walking onto the exit.
	var town_spot := _area_free_adjacent(rules, WorldRules.TOWN_MAP, town_exit)
	if town_spot.x >= 0:
		rules.players["ann"]["x"] = town_spot.x
		rules.players["ann"]["y"] = town_spot.y
		rules.players["ann"]["path"] = []
		rules.handle("ann", "walk", {"to": {"x": town_exit.x, "y": town_exit.y}}, 4)
		rules.step()
		if String(rules.players["ann"].get("map", "")) != WorldRules.TOWN_MAP or int(rules.players["ann"].get("x", -1)) != town_spot.x:
			_fail("walking onto an occupied exit moved the player: " + _gate_state(rules.players["ann"]))
	# Clear the person, but block, void or push the return exit out of bounds.
	var refusal_seq := 5
	for case_name: String in ["blocked", "out_of_bounds"]:
		refusal_seq += 1
		rules.players["ann"]["map"] = WorldRules.TOWN_MAP
		rules.players["ann"]["x"] = town_exit.x
		rules.players["ann"]["y"] = town_exit.y
		rules.players["ann"]["path"] = []
		rules.players["bob"]["map"] = "market_lane"
		rules.players["bob"]["x"] = 1
		rules.players["bob"]["y"] = 1
		var saved_return: Array = (rules.areas.areas["market_lane"]["exits"] as Array).duplicate(true)
		if case_name == "blocked":
			rules.areas.areas["market_lane"]["exits"][0]["x"] = wall.x
			rules.areas.areas["market_lane"]["exits"][0]["y"] = wall.y
		else:
			rules.areas.areas["market_lane"]["exits"][0]["x"] = 999
			rules.areas.areas["market_lane"]["exits"][0]["y"] = 999
		var unsafe: Dictionary = rules.handle("ann", "use_exit", {}, refusal_seq)
		if String(unsafe.get("ignored", "")) != WorldRules.EXIT_BLOCKED_LINE or String(rules.players["ann"].get("map", "")) != WorldRules.TOWN_MAP:
			_fail("an unsafe " + case_name + " return exit allowed a move: " + str(unsafe.get("ignored", "")))
		rules.areas.areas["market_lane"]["exits"] = saved_return
	# Invalid saved tiles fall back to town, never out of bounds or into void.
	var fallback := Vector2i(11, 0)
	var bad_place: Dictionary = rules._saved_place({"map": "market_lane", "x": 999, "y": 999}, fallback)
	if String(bad_place.get("map", "")) != WorldRules.TOWN_MAP or (bad_place.get("tile", Vector2i(-1, -1)) as Vector2i) != fallback:
		_fail("an out-of-bounds saved tile did not fall back to town: " + str(bad_place))
	var wall_place: Dictionary = rules._saved_place({"map": "market_lane", "x": wall.x, "y": wall.y}, fallback)
	if String(wall_place.get("map", "")) != WorldRules.TOWN_MAP:
		_fail("a blocked saved tile did not fall back to town: " + str(wall_place))
	for raw_area: Variant in rules.areas.all_areas():
		var area: Dictionary = raw_area
		var area_id := String(area.get("id", ""))
		var current = rules._map_of(area_id)
		for y in int(current.height):
			for x in int(current.width):
				if current.tile_at(x, y) == "void" and current.walkable(x, y):
					_fail("a void tile is walkable on " + area_id + " " + str(Vector2i(x, y)))
					break


func _test_area_save_restore_relog_and_restart() -> void:
	var temp := _grant_temp_store()
	var store = temp.store
	var rules = _rules()
	rules.store = store
	rules.join("ann", 1)
	rules.players["ann"]["character"] = "char-0000000000000001"
	# Use a real exit move and a walk off the exit so the saved tile is a plain tile.
	rules.players["ann"]["map"] = WorldRules.TOWN_MAP
	rules.players["ann"]["x"] = 1
	rules.players["ann"]["y"] = 15
	rules.players["ann"]["path"] = []
	var moved: Dictionary = rules.handle("ann", "use_exit", {}, 1)
	if String(moved.get("ignored", "")) != "" or String(rules.view("ann").get("map", "")) != "market_lane":
		_fail("the save test exit did not reach market_lane: " + str(moved.get("ignored", "")))
	var off := _area_free_adjacent(rules, "market_lane", Vector2i(24, 7))
	if off.x >= 0:
		rules.handle("ann", "walk", {"to": {"x": off.x, "y": off.y}}, 2)
		rules.step()
	var saved_tile := Vector2i(int(rules.players["ann"]["x"]), int(rules.players["ann"]["y"]))
	rules.save_all()
	var doc: Dictionary = store.load_character("char-0000000000000001")
	if String(doc.get("map", "")) != "market_lane" or int(doc.get("x", -1)) != saved_tile.x or int(doc.get("y", -1)) != saved_tile.y:
		_fail("the saved character did not keep the area map and tile: " + str(doc.get("map", "")) + " " + str(doc.get("x", -1)) + "," + str(doc.get("y", -1)))
	# Relog keeps the same map and position.
	rules.leave("ann")
	rules.join("ann", 4)
	var relog_view: Dictionary = rules.view("ann")
	var relog_you: Dictionary = relog_view.get("you", {})
	if String(relog_view.get("map", "")) != "market_lane" or int(relog_you.get("x", -1)) != saved_tile.x or int(relog_you.get("y", -1)) != saved_tile.y:
		_fail("relog did not restore the map and position: " + str(relog_view.get("map", "")) + " " + str(relog_you))
	# Restart with a fresh rules object restores the same map and position.
	var doc_again: Dictionary = store.load_character("char-0000000000000001")
	var restarted = WorldRules.new()
	restarted.store = store
	if not restarted.start(CHAPTER):
		_fail("the restarted world did not start for the area save test: " + str(restarted.errors))
		return
	var resumed: Dictionary = restarted.resume(doc_again, 5)
	if resumed.is_empty():
		_fail("the restarted world refused the saved character")
		return
	var resumed_you: Dictionary = resumed.get("you", {})
	if String(resumed.get("map", "")) != "market_lane" or int(resumed_you.get("x", -1)) != saved_tile.x or int(resumed_you.get("y", -1)) != saved_tile.y:
		_fail("restart did not restore the map and position: " + str(resumed.get("map", "")) + " " + str(resumed_you))
	if String(resumed.get("map_name", "")) != restarted.areas.display_name("market_lane"):
		_fail("restart did not restore the map display name: " + String(resumed.get("map_name", "")))
	store._remove_tree(ProjectSettings.globalize_path(String(temp.get("dir", ""))))


func _test_area_wild_safe_creatures_and_crowd_limit() -> void:
	var rules = _rules()
	rules.join("ann", 1)
	var checked_safe := 0
	var checked_wild := 0
	var seq := 0
	for raw_area: Variant in rules.areas.all_areas():
		var area: Dictionary = raw_area
		var area_id := String(area.get("id", ""))
		var tile := _area_free_tile(rules, area_id)
		if tile.x < 0:
			_fail("no free tile on area " + area_id)
			continue
		rules.players["ann"]["map"] = area_id
		rules.players["ann"]["x"] = tile.x
		rules.players["ann"]["y"] = tile.y
		rules.players["ann"]["path"] = []
		var view: Dictionary = rules.view("ann")
		var listed: Array = view.get("creatures", [])
		var life: Dictionary = view.get("town_life", {})
		if bool(area.get("safe", true)):
			checked_safe += 1
			if not listed.is_empty():
				_fail("a safe area showed creatures: " + area_id + " " + str(listed))
			if rules._is_wild_map(area_id):
				_fail("a safe area is marked wild: " + area_id)
			if area_id != WorldRules.TOWN_MAP:
				if not life.is_empty() or not (view.get("townspeople", []) as Array).is_empty():
					_fail("a non-town safe area showed town crowd or people: " + area_id)
				seq += 1
				var refused: Dictionary = rules.handle("ann", "fight_creature", {}, seq)
				if String(refused.get("ignored", "")) != WorldRules.NO_CREATURE_LINE:
					_fail("a safe area allowed a creature fight: " + area_id + " " + str(refused.get("ignored", "")))
		else:
			checked_wild += 1
			var spawns: Array = area.get("creature_spawns", [])
			if not rules._is_wild_map(area_id):
				_fail("a wild area is not marked wild: " + area_id)
			if listed.size() != spawns.size() or listed.is_empty():
				_fail("a wild area has the wrong creature list: " + area_id + " " + str(listed.size()) + " vs " + str(spawns.size()))
			var on_map: Array = rules.creatures.view_list(area_id)
			if on_map.size() != spawns.size():
				_fail("the creature table does not hold the wild area spawns: " + area_id + " " + str(on_map.size()))
			for raw_spawn: Variant in spawns:
				var spawn: Dictionary = raw_spawn
				var spot := Vector2i(int(spawn.get("x", -1)), int(spawn.get("y", -1)))
				if rules.creatures.at_or_adjacent(area_id, spot.x, spot.y).is_empty():
					_fail("a wild area spawn has no creature: " + area_id + " " + str(spot))
			if not life.is_empty():
				_fail("a wild area showed town crowd: " + area_id + " " + str(life))
		# Crowd limit per map: only town carries crowd and never above MAX_CROWD.
		if int(life.get("crowd_size", 0)) > int(WorldLife.MAX_CROWD):
			_fail("a map crowd passed the existing limit: " + area_id + " " + str(life.get("crowd_size", 0)))
		if area_id == WorldRules.TOWN_MAP and not life.has("crowd_size"):
			_fail("the town view lost its crowd size")
	if int((rules.view("ann").get("town_life", {}) as Dictionary).get("crowd_size", 0)) > 0:
		_fail("a non-town view kept a crowd after moving from town")
	for minute in [400, 600, 700, 1000]:
		rules.env.minute = minute
		var crowd := int(rules.town_life().get("crowd_size", 0))
		if crowd < 0 or crowd > int(WorldLife.MAX_CROWD):
			_fail("the town crowd passed the limit at minute " + str(minute) + ": " + str(crowd))
	if checked_safe < 2 or checked_wild < 3:
		_fail("the area safe or wild checks did not cover every area: " + str(checked_safe) + "/" + str(checked_wild))


func _test_areas_malformed_config_refuses_start() -> void:
	var base_text := FileAccess.get_file_as_string("res://world/areas.json")
	var parsed: Variant = JSON.parse_string(base_text)
	if typeof(parsed) != TYPE_DICTIONARY:
		_fail("game/world/areas.json did not parse")
		return
	var valid: Dictionary = parsed
	var cases: Array = []
	cases.append(["broken json", "{\"areas\": ["])
	var bad := valid.duplicate(true)
	bad["note"] = "not marked"
	cases.append(["non-placeholder note", JSON.stringify(bad)])
	bad = valid.duplicate(true)
	bad["areas"] = "not a list"
	cases.append(["no areas array", JSON.stringify(bad)])
	bad = valid.duplicate(true)
	((bad["areas"] as Array)[0] as Dictionary)["name"] = "Not a placeholder"
	cases.append(["non-placeholder name", JSON.stringify(bad)])
	bad = valid.duplicate(true)
	((bad["areas"] as Array)[2] as Dictionary)["size"]["width"] = 99
	cases.append(["wrong size", JSON.stringify(bad)])
	bad = valid.duplicate(true)
	((bad["areas"] as Array)[0] as Dictionary)["exits"][0] = {"x": 6, "y": 5, "to": "wild"}
	cases.append(["blocked exit", JSON.stringify(bad)])
	bad = valid.duplicate(true)
	((bad["areas"] as Array)[0] as Dictionary)["exits"][1] = {"x": 999, "y": 999, "to": "market_lane"}
	cases.append(["out-of-bounds exit", JSON.stringify(bad)])
	bad = valid.duplicate(true)
	((bad["areas"] as Array)[0] as Dictionary)["exits"][1] = {"x": 1, "y": 15, "to": "nowhere"}
	cases.append(["unknown destination", JSON.stringify(bad)])
	bad = valid.duplicate(true)
	((bad["areas"] as Array)[0] as Dictionary)["exits"][2] = {"x": 1, "y": 15, "to": "market_lane"}
	cases.append(["duplicate exit", JSON.stringify(bad)])
	bad = valid.duplicate(true)
	((bad["areas"] as Array)[4] as Dictionary)["exits"] = [{"x": 12, "y": 13, "to": "town"}]
	cases.append(["exit with no return exit", JSON.stringify(bad)])
	bad = valid.duplicate(true)
	((bad["areas"] as Array)[2] as Dictionary)["creature_spawns"] = [{"kind": "wild creature 1", "x": 5, "y": 10}]
	cases.append(["safe area spawn", JSON.stringify(bad)])
	bad = valid.duplicate(true)
	((bad["areas"] as Array)[3] as Dictionary)["creature_spawns"][0] = {"kind": "wild creature 1", "x": 5, "y": 2}
	cases.append(["blocked wild spawn", JSON.stringify(bad)])
	bad = valid.duplicate(true)
	((bad["areas"] as Array)[3] as Dictionary)["creature_spawns"][0] = {"kind": "no such creature", "x": 12, "y": 5}
	cases.append(["unknown creature kind", JSON.stringify(bad)])
	bad = valid.duplicate(true)
	((bad["areas"] as Array)[3] as Dictionary)["creature_spawns"][1] = {"kind": "wild creature 1", "x": 12, "y": 5}
	cases.append(["duplicate spawn", JSON.stringify(bad)])
	bad = valid.duplicate(true)
	((bad["areas"] as Array)[2] as Dictionary)["file"] = "res://world/maps/missing.txt"
	cases.append(["missing map file", JSON.stringify(bad)])
	for raw_case: Variant in cases:
		var entry: Array = raw_case
		var path := _write_temp_events(String(entry[1]))
		var rules = WorldRules.new()
		rules.areas_path = path
		var started: bool = rules.start(CHAPTER)
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
		var case_name := String(entry[0])
		if started:
			_fail("malformed areas config started the server: " + case_name)
		elif rules.errors.is_empty():
			_fail("malformed areas config stopped start with no clear error: " + case_name)
		else:
			var joined := ""
			for item: Variant in rules.errors:
				joined += String(item) + " "
			if joined.find("area") < 0 and joined.find("creature") < 0:
				_fail("the malformed areas error is not clear for " + case_name + ": " + joined)


func _test_areas_config_contract_and_view() -> void:
	var config_path := "res://world/areas.json"
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(config_path))
	if typeof(parsed) != TYPE_DICTIONARY:
		_fail("game/world/areas.json is not a JSON object")
		return
	var config: Dictionary = parsed
	var contract_path := ProjectSettings.globalize_path("res://").path_join("../docs/network-contract.json")
	var contract_parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(contract_path))
	if typeof(contract_parsed) != TYPE_DICTIONARY:
		_fail("docs/network-contract.json did not parse for the areas drift check")
		return
	var contract: Dictionary = contract_parsed
	if not contract.has("maps") or typeof(contract["maps"]) != TYPE_DICTIONARY:
		_fail("the network contract has no top-level maps entry")
		return
	var maps_contract: Dictionary = contract["maps"]
	if String(maps_contract.get("areas_config", "")) != "game/world/areas.json":
		_fail("the contract areas config path drifted: " + String(maps_contract.get("areas_config", "")))
	if not contract.get("authority", {}).has("maps"):
		_fail("the contract authority has no maps owner entry")
	var auth_text := String(contract.get("authority", {}).get("maps", ""))
	for needle: String in ["areas.json", "map_name", "exits", "safe", "wild"]:
		if auth_text.find(needle) < 0:
			_fail("the contract authority maps text has no " + needle)
	var view_fields := String((maps_contract.get("fields", {}) as Dictionary).get("view", ""))
	for needle: String in ["map_name", "exits", "to_name"]:
		if view_fields.find(needle) < 0:
			_fail("the contract maps view fields have no " + needle)
	if String(maps_contract.get("saved", "")).find("every area") < 0:
		_fail("the contract saved text does not cover every area")
	var area_ids: Array = []
	for raw_area: Variant in config.get("areas", []):
		area_ids.append(String((raw_area as Dictionary).get("id", "")))
	if JSON.stringify(maps_contract.get("ids", [])) != JSON.stringify(area_ids):
		_fail("the contract map ids drifted from areas.json: " + str(maps_contract.get("ids", [])) + " vs " + str(area_ids))
	var contract_areas: Array = maps_contract.get("areas", [])
	var contract_ids := {}
	for raw_contract_area: Variant in contract_areas:
		var entry: Dictionary = raw_contract_area
		contract_ids[String(entry.get("id", ""))] = true
		var area_id := String(entry.get("id", ""))
		var found := {}
		for raw_area: Variant in config.get("areas", []):
			if String((raw_area as Dictionary).get("id", "")) == area_id:
				found = raw_area
		if found.is_empty():
			_fail("the contract names an area absent from areas.json: " + area_id)
			continue
		if String(entry.get("name", "")) != String(found.get("name", "")):
			_fail("the contract area name drifted for " + area_id)
		if int(entry.get("size", {}).get("width", 0)) != int(found.get("size", {}).get("width", -1)) or int(entry.get("size", {}).get("height", 0)) != int(found.get("size", {}).get("height", -1)):
			_fail("the contract area size drifted for " + area_id)
		if bool(entry.get("safe", false)) != bool(found.get("safe", false)):
			_fail("the contract area safe rule drifted for " + area_id)
		if JSON.stringify(entry.get("exits", [])) != JSON.stringify(found.get("exits", [])):
			_fail("the contract area exits drifted for " + area_id)
		if JSON.stringify(entry.get("creature_spawns", [])) != JSON.stringify(found.get("creature_spawns", [])):
			_fail("the contract area spawns drifted for " + area_id)
	var rules = _rules()
	rules.join("ann", 1)
	for area_id: String in area_ids:
		if not contract_ids.has(area_id) and area_id != "town" and area_id != "wild":
			_fail("the contract has no area entry for " + area_id)
		var tile := _area_free_tile(rules, area_id)
		rules.players["ann"]["map"] = area_id
		rules.players["ann"]["x"] = tile.x
		rules.players["ann"]["y"] = tile.y
		var view: Dictionary = rules.view("ann")
		if String(view.get("map_name", "")) != rules.areas.display_name(area_id):
			_fail("the view map_name drifted for " + area_id + ": " + String(view.get("map_name", "")))
		if not view.has("exits") or typeof(view.get("exits")) != TYPE_ARRAY:
			_fail("the view has no exits array for " + area_id)
			continue
		var view_exits: Array = view.get("exits", [])
		if view_exits.size() != (rules.areas.exits_of(area_id) as Array).size():
			_fail("the view exits count drifted for " + area_id)
		for raw_exit: Variant in view_exits:
			var exit: Dictionary = raw_exit
			var allowed := {"x": true, "y": true, "to": true, "to_name": true}
			if exit.size() != allowed.size():
				_fail("a view exit has more than the plain fields: " + str(exit))
			for key: Variant in exit:
				if not allowed.has(String(key)):
					_fail("a view exit has an unexpected field: " + String(key))
		var map_file := String(rules.areas.area(area_id).get("file", ""))
		var client = ClientScene.instantiate()
		client.address = ""
		root.add_child(client)
		client.view = view
		var panel: String = String(client.map_panel_text())
		if panel.find(rules.areas.display_name(area_id)) < 0:
			_fail("the client map panel does not show the map name for " + area_id + ": " + panel)
		for raw_exit: Variant in view_exits:
			var exit: Dictionary = raw_exit
			var to_name := String(exit.get("to_name", exit.get("to", "")))
			if panel.find(to_name) < 0:
				_fail("the client map panel does not show an exit destination for " + area_id + ": " + panel)
				break
		client.queue_free()
		var map_source := FileAccess.get_file_as_string("res://world/town_view.gd")
		if map_source.find(map_file) < 0 and area_id != "town" and area_id != "wild":
			_fail("the client town view has no map file entry for " + area_id + ": " + map_file)
	if FileAccess.get_file_as_string("res://world/town_view.gd").find("func _draw_exits") < 0:
		_fail("the client town view has no exit drawing function")
	# Every new map loads in the client view and keeps its server exits.
	var view_node = TownViewScene.instantiate()
	root.add_child(view_node)
	for area_id: String in ["market_lane", "wood", "shore"]:
		rules.players["ann"]["map"] = area_id
		view_node.set_view(rules.view("ann"))
		if view_node.map == null or String(view_node.map.name) != area_id:
			_fail("the client view did not load the new map " + area_id)
		if view_node.exits.size() != (rules.areas.exits_of(area_id) as Array).size():
			_fail("the client view did not keep the exits for " + area_id + ": " + str(view_node.exits))
	view_node.queue_free()


func _test_gate_moves_out_and_back_with_lines() -> void:
	var rules = _rules()
	if rules.town_gate() != Vector2i(19, 29) or rules.wild_gate() != Vector2i(11, 0):
		_fail("the server gate tiles do not match the maps: " + str(rules.town_gate()) + " " + str(rules.wild_gate()))
	rules.join("ann", 1)
	if String(rules.view("ann").get("map", "")) != WorldRules.TOWN_MAP:
		_fail("a new character does not start on the town map")
	var walk_out: Dictionary = rules.handle("ann", "walk", {"to": {"x": 19, "y": 29}}, 1)
	if not bool(walk_out.get("changed", false)):
		_fail("the server refused a walk to the town gate: " + str(walk_out.get("ignored", "")))
	var guard := 0
	while String(rules.view("ann").get("map", "")) == WorldRules.TOWN_MAP and guard < 250:
		rules.step()
		guard += 1
	var out_view: Dictionary = rules.view("ann")
	if String(out_view.get("map", "")) != WorldRules.WILD_MAP:
		_fail("stepping onto the town gate did not move to the wild map: " + str(out_view.get("map", "")))
	var out_you: Dictionary = out_view.get("you", {})
	if int(out_you.get("x", -1)) != 11 or int(out_you.get("y", -1)) != 0:
		_fail("the town gate did not land on the wild gate entry tile 11, 0: " + str(out_you))
	if not (out_view.get("path", []) as Array).is_empty():
		_fail("the gate move did not clear the path: " + str(out_view.get("path", [])))
	if String(out_view.get("line", "")) != WorldRules.GATE_OUT_LINE:
		_fail("the town gate line is wrong: " + String(out_view.get("line", "")))
	var step_off: Dictionary = rules.handle("ann", "walk", {"to": {"x": 11, "y": 1}}, 2)
	if not bool(step_off.get("changed", false)):
		_fail("the server refused a step off the wild gate: " + str(step_off.get("ignored", "")))
	rules.step()
	var inside: Dictionary = rules.view("ann")
	if String(inside.get("map", "")) != WorldRules.WILD_MAP:
		_fail("stepping off the wild gate left the wild map")
	var inside_you: Dictionary = inside.get("you", {})
	if int(inside_you.get("x", -1)) != 11 or int(inside_you.get("y", -1)) != 1:
		_fail("the step off the wild gate did not land on 11, 1: " + str(inside_you))
	var walk_back: Dictionary = rules.handle("ann", "walk", {"to": {"x": 11, "y": 0}}, 3)
	if not bool(walk_back.get("changed", false)):
		_fail("the server refused a walk back to the wild gate: " + str(walk_back.get("ignored", "")))
	rules.step()
	var in_view: Dictionary = rules.view("ann")
	if String(in_view.get("map", "")) != WorldRules.TOWN_MAP:
		_fail("stepping onto the wild gate did not move back to town: " + str(in_view.get("map", "")))
	var in_you: Dictionary = in_view.get("you", {})
	if int(in_you.get("x", -1)) != 19 or int(in_you.get("y", -1)) != 29:
		_fail("the wild gate did not land on the town gate tile 19, 29: " + str(in_you))
	if not (in_view.get("path", []) as Array).is_empty():
		_fail("the return gate move did not clear the path: " + str(in_view.get("path", [])))
	if String(in_view.get("line", "")) != WorldRules.GATE_IN_LINE:
		_fail("the return gate line is wrong: " + String(in_view.get("line", "")))


func _gate_state(p: Dictionary) -> String:
	return JSON.stringify({
		"map": String(p.get("map", "")),
		"x": int(p.get("x", -1)),
		"y": int(p.get("y", -1)),
		"path": p.get("path", []),
	})


func _test_gate_refusals_change_nothing() -> void:
	var rules = _rules()
	rules.join("ann", 1)
	rules.handle("ann", "walk", {"to": {"x": 16, "y": 13}}, 1)
	var guard := 0
	while not (rules.players["ann"]["path"] as Array).is_empty() and guard < 100:
		rules.step()
		guard += 1
	rules.handle("ann", "press", {}, 2)
	if not bool(rules.view("ann").get("page", false)):
		_fail("the page did not open on the marked tile for the gate refusal test")
	var before_town := _gate_state(rules.players["ann"])
	var open_refused: Dictionary = rules.handle("ann", "walk", {"to": {"x": 19, "y": 29}}, 3)
	if String(open_refused.get("ignored", "")) != "the chapter is open":
		_fail("a walk to the gate with the chapter open was not refused: " + str(open_refused.get("ignored", "")))
	if _gate_state(rules.players["ann"]) != before_town:
		_fail("a refused town gate walk changed the map, tile or path")
	rules.handle("ann", "close", {}, 4)
	before_town = _gate_state(rules.players["ann"])
	var blocked: Dictionary = rules.handle("ann", "walk", {"to": {"x": 6, "y": 5}}, 5)
	if String(blocked.get("ignored", "")) != "that tile is blocked":
		_fail("a blocked walk was not refused: " + str(blocked.get("ignored", "")))
	if _gate_state(rules.players["ann"]) != before_town:
		_fail("a blocked walk changed the map, tile or path")
	rules.players["ann"]["map"] = WorldRules.WILD_MAP
	rules.players["ann"]["x"] = 11
	rules.players["ann"]["y"] = 1
	rules.players["ann"]["path"] = []
	var before_wild := _gate_state(rules.players["ann"])
	var water: Dictionary = rules.handle("ann", "walk", {"to": {"x": 4, "y": 3}}, 6)
	if String(water.get("ignored", "")) != "that tile is blocked":
		_fail("a walk into wild water was not refused: " + str(water.get("ignored", "")))
	if _gate_state(rules.players["ann"]) != before_wild:
		_fail("a blocked wild walk changed the map, tile or path")
	var out_of_bounds: Dictionary = rules.handle("ann", "walk", {"to": {"x": 19, "y": 29}}, 7)
	if String(out_of_bounds.get("ignored", "")) != "that tile is blocked":
		_fail("the town gate coordinates were walkable on the wild map: " + str(out_of_bounds.get("ignored", "")))
	if _gate_state(rules.players["ann"]) != before_wild:
		_fail("an out of bounds gate walk on wild changed the map, tile or path")
	var started: Dictionary = rules.handle("ann", "walk", {"to": {"x": 12, "y": 1}}, 8)
	if not bool(started.get("changed", false)):
		_fail("the wild walk for the stop test was refused: " + str(started.get("ignored", "")))
	rules.handle("ann", "stop", {}, 9)
	if not (rules.players["ann"]["path"] as Array).is_empty():
		_fail("a stop before the gate left a path")
	if String(rules.players["ann"]["map"]) != WorldRules.WILD_MAP:
		_fail("a stop before the gate changed the map")


func _test_fight_ends_before_gate_move() -> void:
	var rules = _rules()
	rules.join("ann", 1)
	rules.join("bob", 2)
	rules.now_time = 1000.0
	rules.players["ann"]["x"] = 16
	rules.players["ann"]["y"] = 14
	rules.players["bob"]["x"] = 17
	rules.players["bob"]["y"] = 14
	rules.handle("ann", "fight_challenge", {"target": "bob"}, 0)
	rules.handle("bob", "fight_answer", {"accept": true}, 0)
	if String(rules.players["ann"].get("fight_id", "")) == "":
		_fail("the fight did not start for the gate fight test")
		return
	rules.players["ann"]["path"] = [Vector2i(19, 29)]
	rules.step()
	if String(rules.players["ann"].get("fight_id", "")) != "" or String(rules.players["bob"].get("fight_id", "")) != "":
		_fail("the fight did not end before the gate move")
	var view: Dictionary = rules.view("ann")
	if String(view.get("map", "")) != WorldRules.WILD_MAP:
		_fail("the gate move did not happen after the fight ended")
	var you: Dictionary = view.get("you", {})
	if int(you.get("x", -1)) != 11 or int(you.get("y", -1)) != 0:
		_fail("the gate move after the fight did not land on the wild gate: " + str(you))
	if String(view.get("line", "")) != WorldRules.GATE_OUT_LINE:
		_fail("the gate line after the fight ended is wrong: " + String(view.get("line", "")))
	if (rules.view("ann").get("fight", {}) as Dictionary).size() > 0:
		_fail("the fight view stayed open after the gate move")
	if String(rules.players["bob"].get("line", "")) != WorldRules.FIGHT_LEFT_LINE + "ann walked away":
		_fail("the other fighter did not get the existing walked away line: " + String(rules.players["bob"].get("line", "")))


func _test_town_services_refused_on_wild() -> void:
	var rules = _rules()
	rules.join("ann", 1)
	rules.owner_name = "ann"
	rules.trade.set_inventory("ann", ["item-might"])
	rules.players["ann"]["map"] = WorldRules.WILD_MAP
	rules.players["ann"]["x"] = 18
	rules.players["ann"]["y"] = 13
	var before_bank := JSON.stringify(rules.bank.bank_of("ann"))
	var before_items := JSON.stringify(rules.trade.inventory_of("ann"))
	for action: String in ["bank", "bank_read", "bank_list", "bank_deposit", "bank_withdraw"]:
		var answer: Dictionary = rules.handle("ann", action, {"item": "item-might", "count": 1}, 0)
		if String(answer.get("ignored", "")) != WorldBank.NO_BANK_LINE:
			_fail("wild " + action + " was not refused with no bank here: " + str(answer.get("ignored", "")))
	if JSON.stringify(rules.bank.bank_of("ann")) != before_bank or JSON.stringify(rules.trade.inventory_of("ann")) != before_items:
		_fail("a wild bank command changed the bank or inventory")
	var work: Dictionary = rules.handle("ann", "work", {}, 0)
	if String(work.get("ignored", "")) != WorldWork.NO_WORK_LINE:
		_fail("wild work was not refused with no work here: " + str(work.get("ignored", "")))
	for action: String in ["board", "board_read", "read_board", "board_add", "board_remove"]:
		var payload := {"text": "notice", "index": 1} if action in ["board_add", "board_remove"] else {}
		var answer: Dictionary = rules.handle("ann", action, payload, 0)
		if String(answer.get("ignored", "")) != WorldTalk.NO_BOARD_LINE:
			_fail("wild " + action + " was not refused with no board here: " + str(answer.get("ignored", "")))
	if not rules.board_view().get("notices", []).is_empty():
		_fail("a wild board command changed the town board")
	var train: Dictionary = rules.handle("ann", "start_fight", {"target": "npc"}, 0)
	if String(train.get("ignored", "")) != WorldRules.TRAINER_EMPTY_LINE:
		_fail("wild training partner was not refused: " + str(train.get("ignored", "")))
	if String(rules.players["ann"].get("fight_id", "")) != "":
		_fail("a wild training partner action started a fight")
	for action: String in ["press", "choose", "advance", "roll"]:
		var answer: Dictionary = rules.handle("ann", action, {}, 0)
		if String(answer.get("ignored", "")) != WorldRules.NO_CHAPTER_LINE:
			_fail("wild chapter action " + action + " was not refused: " + str(answer.get("ignored", "")))
	if bool(rules.view("ann").get("page", false)):
		_fail("a wild chapter action opened the chapter page")
	var before_wild_rest: int = rules._health_of("ann")
	var wild_rest: Dictionary = rules.handle("ann", "rest", {}, 0)
	if String(wild_rest.get("ignored", "")) != WorldRest.NO_REST_LINE:
		_fail("wild rest was not refused with no rest here: " + str(wild_rest.get("ignored", "")))
	if bool(rules.players["ann"].get("resting", false)) or rules._health_of("ann") != before_wild_rest:
		_fail("a wild rest started resting or changed health")
	var before_life := JSON.stringify(rules.town_life())
	for pair: Array in [
		["market", WorldRules.SERVER_OWNS_MARKET],
		["open_market", WorldRules.SERVER_OWNS_MARKET],
		["restock_shop", WorldRules.SERVER_OWNS_SHOP],
		["set_shop_stock", WorldRules.SERVER_OWNS_SHOP],
	]:
		var answer: Dictionary = rules.handle("ann", String(pair[0]), {}, 0)
		if String(answer.get("ignored", "")) != String(pair[1]):
			_fail("wild " + String(pair[0]) + " was not refused: " + str(answer.get("ignored", "")))
	var wild_wallet: int = rules.shop.wallet_of("ann")
	var wild_items: Array = rules.trade.inventory_of("ann").duplicate()
	for action: String in ["shop", "buy", "sell"]:
		var payload := {} if action == "shop" else {"item": "item-might"}
		var shop_answer: Dictionary = rules.handle("ann", action, payload, 0)
		if String(shop_answer.get("ignored", "")) != WorldShop.NO_SHOP_LINE:
			_fail("wild " + action + " was not refused with not near the shop: " + str(shop_answer.get("ignored", "")))
	if rules.shop.wallet_of("ann") != wild_wallet or rules.trade.inventory_of("ann") != wild_items:
		_fail("a wild shop command changed wallet or items")
	if JSON.stringify(rules.town_life()) != before_life:
		_fail("a wild market or shop action changed the town life")
	var wild_view: Dictionary = rules.view("ann")
	if String(wild_view.get("map", "")) != WorldRules.WILD_MAP:
		_fail("the wild view does not name the wild map: " + str(wild_view.get("map", "")))
	if not (wild_view.get("townspeople", []) as Array).is_empty():
		_fail("the wild view sent townspeople")
	if not (wild_view.get("town_life", {}) as Dictionary).is_empty():
		_fail("the wild view sent town life")
	if int(wild_view.get("marked", {}).get("x", 0)) >= 0:
		_fail("the wild view sent a town chapter mark: " + str(wild_view.get("marked", {})))


func _test_players_on_different_maps_are_isolated() -> void:
	var rules = _rules()
	rules.join("ann", 1)
	rules.join("bob", 2)
	var town_spot := Vector2i(16, 14)
	var wild_spot := Vector2i(16, 14)
	if not rules._map_of(WorldRules.TOWN_MAP).walkable(town_spot.x, town_spot.y):
		_fail("the town isolation spot is blocked")
	if not rules._map_of(WorldRules.WILD_MAP).walkable(wild_spot.x, wild_spot.y):
		_fail("the wild isolation spot is blocked")
	rules.players["ann"]["map"] = WorldRules.TOWN_MAP
	rules.players["ann"]["x"] = town_spot.x
	rules.players["ann"]["y"] = town_spot.y
	rules.players["bob"]["map"] = WorldRules.WILD_MAP
	rules.players["bob"]["x"] = wild_spot.x
	rules.players["bob"]["y"] = wild_spot.y
	for who: String in ["ann", "bob"]:
		var seen := {}
		for entry: Dictionary in rules.view(who).get("players_at", []):
			seen[String(entry.get("name", ""))] = true
		if not seen.has(who) or seen.size() != 1:
			_fail(who + " sees a player on another map in players_at: " + str(seen.keys()))
	var ann_say: Dictionary = rules.handle("ann", "say", {"text": "hello from town"}, 0)
	var ann_deliver: Dictionary = ann_say.get("deliver", {})
	if not ann_deliver.has("ann") or ann_deliver.has("bob"):
		_fail("town speech crossed to the wild map: " + str(ann_deliver.keys()))
	var bob_say: Dictionary = rules.handle("bob", "say", {"text": "hello from wild"}, 0)
	var bob_deliver: Dictionary = bob_say.get("deliver", {})
	if not bob_deliver.has("bob") or bob_deliver.has("ann"):
		_fail("wild speech crossed to the town map: " + str(bob_deliver.keys()))
	var ann_who: Dictionary = rules.handle("ann", "who", {}, 0)
	if ann_who.get("view", {}).get("nearby", []) != ["ann"]:
		_fail("who on town listed a wild player: " + str(ann_who.get("view", {}).get("nearby", [])))
	var bob_who: Dictionary = rules.handle("bob", "who", {}, 0)
	if bob_who.get("view", {}).get("nearby", []) != ["bob"]:
		_fail("who on wild listed a town player: " + str(bob_who.get("view", {}).get("nearby", [])))
	rules.trade.set_inventory("ann", ["item-might"])
	var offer: Dictionary = rules.handle("ann", "trade_offer", {"target": "bob", "items": ["item-might"]}, 0)
	if String(offer.get("ignored", "")) != WorldTrade.TOO_FAR_LINE:
		_fail("a cross map trade was not refused as too far: " + str(offer.get("ignored", "")))
	if not (offer.get("deliver", {}) as Dictionary).is_empty():
		_fail("a refused cross map trade delivered an offer")
	if not rules.trade.offer_id_for("ann").is_empty() or not rules.trade.offer_id_for("bob").is_empty():
		_fail("a cross map trade opened")
	var challenge: Dictionary = rules.handle("ann", "fight_challenge", {"target": "bob"}, 0)
	if String(challenge.get("ignored", "")) != WorldRules.TOO_FAR_LINE:
		_fail("a cross map fight challenge was not refused as too far: " + str(challenge.get("ignored", "")))
	if not rules.challenges.is_empty():
		_fail("a cross map challenge was stored")
	if not (rules.view("bob").get("challenge", {}) as Dictionary).is_empty():
		_fail("a wild player was shown a town challenge")


func _test_ground_piles_stay_on_their_own_map() -> void:
	var rules = _rules()
	rules.join("ann", 1)
	rules.join("bob", 2)
	var tile := Vector2i(11, 0)
	rules.players["ann"]["map"] = WorldRules.TOWN_MAP
	rules.players["ann"]["x"] = tile.x
	rules.players["ann"]["y"] = tile.y
	rules.players["bob"]["map"] = WorldRules.WILD_MAP
	rules.players["bob"]["x"] = tile.x
	rules.players["bob"]["y"] = tile.y
	if not rules._map_of(WorldRules.TOWN_MAP).walkable(tile.x, tile.y):
		_fail("the shared ground test tile is blocked in town")
	if not rules._map_of(WorldRules.WILD_MAP).walkable(tile.x, tile.y):
		_fail("the shared ground test tile is blocked in wild")
	rules.trade.set_inventory("ann", ["item-might", "item-might", "item-rest"])
	rules.trade.set_inventory("bob", ["item-wits"])
	var dropped: Dictionary = rules.handle("ann", "drop", {"item": "item-might", "count": 2}, 0)
	if String(dropped.get("ignored", "")) != "":
		_fail("a town drop for the map test was refused: " + str(dropped.get("ignored", "")))
	var ann_view: Dictionary = rules.view("ann")
	var bob_view: Dictionary = rules.view("bob")
	if (ann_view.get("ground_piles", []) as Array).size() != 1:
		_fail("the town player does not see the town pile: " + str(ann_view.get("ground_piles", [])))
	if not (bob_view.get("ground_piles", []) as Array).is_empty():
		_fail("the wild player sees a town pile: " + str(bob_view.get("ground_piles", [])))
	var cross_take: Dictionary = rules.handle("bob", "take", {"item": "item-might", "count": 1}, 0)
	if String(cross_take.get("ignored", "")) != WorldGround.NOTHING_LINE:
		_fail("a wild player took from a town pile: " + str(cross_take.get("ignored", "")))
	var wild_drop: Dictionary = rules.handle("bob", "drop", {"item": "item-wits", "count": 1}, 0)
	if String(wild_drop.get("ignored", "")) != "":
		_fail("a wild drop was refused: " + str(wild_drop.get("ignored", "")))
	if rules.ground.count_at(tile, "item-might") != 2 or rules.ground.count_at(tile, "item-wits") != 0:
		_fail("the wild drop changed the town tile piles")
	if rules.ground.count_at(tile, "item-wits", WorldRules.WILD_MAP) != 1:
		_fail("the wild drop did not land on the wild tile")
	ann_view = rules.view("ann")
	bob_view = rules.view("bob")
	if (ann_view.get("ground_piles", []) as Array).size() != 1 or String(ann_view.get("ground_piles", [])[0].get("item", "")) != "item-might":
		_fail("the town view shows a wild pile: " + str(ann_view.get("ground_piles", [])))
	if (bob_view.get("ground_piles", []) as Array).size() != 1 or String(bob_view.get("ground_piles", [])[0].get("item", "")) != "item-wits":
		_fail("the wild view shows the wrong piles: " + str(bob_view.get("ground_piles", [])))
	var wrong_take: Dictionary = rules.handle("ann", "take", {"item": "item-wits", "count": 1}, 0)
	if String(wrong_take.get("ignored", "")) != WorldGround.NOTHING_LINE:
		_fail("a town player took a wild pile: " + str(wrong_take.get("ignored", "")))
	var wild_take: Dictionary = rules.handle("bob", "take", {"item": "item-wits", "count": 1}, 0)
	if String(wild_take.get("ignored", "")) != "":
		_fail("the wild player could not take the wild pile: " + str(wild_take.get("ignored", "")))
	if not rules.ground.view_list(WorldRules.WILD_MAP).is_empty():
		_fail("the wild pile stayed after take: " + str(rules.ground.view_list(WorldRules.WILD_MAP)))
	if rules.ground.view_list().size() != 1:
		_fail("the default town ground list changed: " + str(rules.ground.view_list()))
	var town_take: Dictionary = rules.handle("ann", "take", {"item": "item-might", "count": 1}, 0)
	if String(town_take.get("ignored", "")) != "":
		_fail("the town player could not take from the town pile: " + str(town_take.get("ignored", "")))
	var town_piles: Array = rules.view("ann").get("ground_piles", [])
	if town_piles.size() != 1 or int(town_piles[0].get("count", 0)) != 1:
		_fail("the town pile count after take is wrong: " + str(town_piles))
	if not (rules.view("bob").get("ground_piles", []) as Array).is_empty():
		_fail("the wild view showed a town pile after take")


func _test_client_view_loads_named_map_and_draws_gates() -> void:
	var rules = _rules()
	rules.join("ann", 1)
	rules.players["ann"]["map"] = WorldRules.WILD_MAP
	rules.players["ann"]["x"] = 11
	rules.players["ann"]["y"] = 0
	var palette = Palette.new()
	if not palette.load_file():
		_fail("the palette does not load for the gate view test: " + str(palette.errors))
	var shapes: Array = TownViewScript.gate_marker_shapes()
	if shapes.size() < 3:
		_fail("the gate marker has too few shapes: " + str(shapes))
	for raw: Variant in shapes:
		var shape: Dictionary = raw
		if not shape.has("bounds") or typeof(shape["bounds"]) != TYPE_RECT2:
			_fail("a gate shape has no tile-local bounds: " + str(shape))
		if not palette.has(String(shape.get("color", ""))):
			_fail("a gate shape uses a colour outside the palette: " + str(shape))
	var view_node = TownViewScene.instantiate()
	root.add_child(view_node)
	view_node.set_view(rules.view("ann"))
	if view_node.map == null or String(view_node.map.name) != WorldRules.WILD_MAP:
		_fail("the client did not load the wild map named in the view: " + str(view_node.map.name if view_node.map != null else "none"))
	elif view_node.map.width != 24 or view_node.map.height != 18:
		_fail("the client loaded the wrong wild map size: " + str(view_node.map.width) + " by " + str(view_node.map.height))
	if view_node.map == null or view_node.map.gate != Vector2i(11, 0):
		_fail("the client wild map has no gate at 11, 0")
	if view_node.you != Vector2i(11, 0):
		_fail("the client wild view did not take the server tile: " + str(view_node.you))
	if view_node._is_town():
		_fail("the wild map is marked as town in the view")
	if not view_node.service_marker_tiles().is_empty():
		_fail("service markers were requested on the wild map: " + str(view_node.service_marker_tiles()))
	if not view_node.townspeople.is_empty() or not view_node.ground_piles.is_empty():
		_fail("the client wild view kept town people or piles")
	view_node.set_view({"map": "wild", "you": {"x": TownViewScript.BANK_TILE.x, "y": TownViewScript.BANK_TILE.y}, "world": {"day": 1, "minute": 400, "clock": "day 1, 6:40", "weather": "clear"}})
	if not view_node.service_hint().is_empty():
		_fail("a service hint showed on the wild map: " + view_node.service_hint())
	view_node.set_view({"map": "town", "you": {"x": TownViewScript.BANK_TILE.x, "y": TownViewScript.BANK_TILE.y}, "world": {"day": 1, "minute": 400, "clock": "day 1, 6:40", "weather": "clear"}})
	if view_node.map == null or String(view_node.map.name) != WorldRules.TOWN_MAP:
		_fail("the client did not load the town map again")
	elif view_node.map.gate != Vector2i(19, 29):
		_fail("the client town map has no gate at 19, 29: " + str(view_node.map.gate))
	var marker_tiles: Array = view_node.service_marker_tiles()
	if (
		marker_tiles.size() != 4
		or not marker_tiles.has(TownViewScript.BANK_TILE)
		or not marker_tiles.has(TownViewScript.WORK_TILE)
		or not marker_tiles.has(TownViewScript.REST_TILE)
		or not marker_tiles.has(TownViewScript.SHOP_TILE)
	):
		_fail("the town map does not draw every service marker: " + str(marker_tiles))
	if view_node.service_hint() != TownViewScript.BANK_HINT:
		_fail("the bank hint did not show on the town map: " + view_node.service_hint())
	view_node.set_view({"map": "town", "you": {"x": TownViewScript.WORK_TILE.x, "y": TownViewScript.WORK_TILE.y}})
	if view_node.service_hint() != TownViewScript.WORK_HINT:
		_fail("the work hint did not show on the town map: " + view_node.service_hint())
	view_node.set_view({"map": "town", "you": {"x": TownViewScript.REST_TILE.x, "y": TownViewScript.REST_TILE.y}})
	if view_node.service_hint() != TownViewScript.REST_HINT:
		_fail("the rest hint did not show on the town map: " + view_node.service_hint())
	var source := FileAccess.get_file_as_string("res://world/town_view.gd")
	if source.find("res://world/maps/wild.txt") < 0 or source.find("func _draw_gate") < 0:
		_fail("the town view has no wild map load or gate draw")
	view_node.queue_free()


func _test_shop_client_panel_and_hint() -> void:
	var rules = _shop_test_rules()
	var cfg: Dictionary = rules.shop_config
	var currency := WorldShop.currency_name(cfg)
	var start_wallet := WorldShop.starting_wallet(cfg)
	var item := "item-might"
	var buy := WorldShop.buy_price(cfg, item)
	rules.players["ann"]["x"] = WorldLife.SHOP_TILE.x
	rules.players["ann"]["y"] = WorldLife.SHOP_TILE.y
	rules.players["bob"]["x"] = 16
	rules.players["bob"]["y"] = 14
	var bought: Dictionary = rules.handle("ann", "buy", {"item": item}, 0)
	if String(bought.get("ignored", "")) != "":
		_fail("the shop client panel buy was refused: " + str(bought.get("ignored", "")))
		rules.shop.set_wallet("ann", start_wallet - buy)
		rules.life.shop_stock -= 1
	rules.players["ann"]["line"] = ""
	rules.players["bob"]["line"] = ""
	var ann_wallet: int = rules.shop.wallet_of("ann")
	var bob_wallet: int = rules.shop.wallet_of("bob")
	if ann_wallet == bob_wallet:
		_fail("the shop client panel test did not give the players different wallets")
	var stock: int = rules.life.shop_stock
	var expected_ann := (
		"Wallet: "
		+ str(ann_wallet)
		+ " "
		+ currency
		+ ". Shop stock: "
		+ str(stock)
		+ " of "
		+ str(WorldLife.SHOP_MAX)
		+ "."
	)
	var expected_bob := (
		"Wallet: "
		+ str(bob_wallet)
		+ " "
		+ currency
		+ ". Shop stock: "
		+ str(stock)
		+ " of "
		+ str(WorldLife.SHOP_MAX)
		+ "."
	)
	var ann_client = ClientScene.instantiate()
	ann_client.address = ""
	root.add_child(ann_client)
	ann_client.link = func(_message: Dictionary) -> void: pass
	ann_client.receive_view(rules.view("ann"))
	if ann_client._shop_line.text != expected_ann:
		_fail("the client shop line did not show the player's own wallet and stock: " + ann_client._shop_line.text)
	if not ann_client._shop_line.visible:
		_fail("the client shop line was hidden in town")
	if not ann_client._town_line.text.contains(TownViewScript.SHOP_HINT):
		_fail("the shop hint did not show in the town line near the shop: " + ann_client._town_line.text)
	var bob_client = ClientScene.instantiate()
	bob_client.address = ""
	root.add_child(bob_client)
	bob_client.link = func(_message: Dictionary) -> void: pass
	bob_client.receive_view(rules.view("bob"))
	if bob_client._town_line.text.contains(TownViewScript.SHOP_HINT):
		_fail("the shop hint showed for another player out of range: " + bob_client._town_line.text)
	if bob_client._shop_line.text != expected_bob:
		_fail("another player's client did not show that player's own wallet and stock: " + bob_client._shop_line.text)
	if bob_client._shop_line.text.find("Wallet: " + str(ann_wallet) + " ") >= 0:
		_fail("another player's client showed the first player's wallet: " + bob_client._shop_line.text)
	# Another player near the shop sees the hint and still only their own wallet.
	rules.players["bob"]["x"] = WorldLife.SHOP_TILE.x + WorldShop.SHOP_DISTANCE
	rules.players["bob"]["y"] = WorldLife.SHOP_TILE.y
	bob_client.receive_view(rules.view("bob"))
	if not bob_client._town_line.text.contains(TownViewScript.SHOP_HINT):
		_fail("the shop hint did not show for another player in range: " + bob_client._town_line.text)
	if bob_client._shop_line.text != expected_bob:
		_fail("another player's shop line changed near the shop: " + bob_client._shop_line.text)
	# A stray wallet on another nearby player never enters the viewing player's line.
	var poisoned: Dictionary = rules.view("bob").duplicate(true)
	poisoned["players_at"] = [
		{"name": "ann", "role": "vanguard", "x": rules.players["ann"]["x"], "y": rules.players["ann"]["y"], "now": false, "wallet": 4242}
	]
	bob_client.receive_view(poisoned)
	if bob_client._shop_line.text != expected_bob or bob_client._shop_line.text.find("4242") >= 0:
		_fail("another player's stray wallet changed the shop line: " + bob_client._shop_line.text)
	# A view without the shop object shows no invented wallet or stock line.
	var missing: Dictionary = rules.view("bob").duplicate(true)
	missing.erase("shop")
	bob_client.receive_view(missing)
	if bob_client._shop_line.visible or not bob_client._shop_line.text.is_empty():
		_fail("the client showed a shop line without shop view fields: " + bob_client._shop_line.text)
	ann_client.queue_free()
	bob_client.queue_free()


func _open_adjacent_to_spawn(rules, spawn: Vector2i) -> Vector2i:
	var wild = rules._map_of(WorldRules.WILD_MAP)
	var spawns := {}
	for creature: Dictionary in rules.creatures.creatures:
		spawns[Vector2i(int(creature.get("x", 0)), int(creature.get("y", 0)))] = true
	for step: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var tile := spawn + step
		if wild == null or not wild.walkable(tile.x, tile.y):
			continue
		if tile == wild.gate or spawns.has(tile):
			continue
		return tile
	return Vector2i(-1, -1)


func _wild_creature_rules() -> Variant:
	var rules = _rules()
	rules.join("ann", 1)
	rules.join("bob", 2)
	rules.fixed_fight_seed = 7
	rules.now_time = 1000.0
	if rules.creatures == null or (rules.creatures.creatures as Array).is_empty():
		_fail("the server has no wild creatures after start")
		return rules
	var first: Dictionary = rules.creatures.creatures[0]
	var spawn := Vector2i(int(first.get("x", 0)), int(first.get("y", 0)))
	var spot := _open_adjacent_to_spawn(rules, spawn)
	if spot.x < 0:
		_fail("no open tile is next to wild creature spawn " + str(spawn))
		return rules
	for who: String in ["ann", "bob"]:
		rules.players[who]["map"] = WorldRules.WILD_MAP
		rules.players[who]["x"] = spot.x
		rules.players[who]["y"] = spot.y
		rules.players[who]["path"] = []
		_rules_hold_town_safe(rules, who)
	return rules


func _rules_hold_town_safe(rules, who: String) -> void:
	if not (rules.players[who].get("safe", {}) as Dictionary).has("map"):
		rules.players[who]["safe"] = {"map": WorldRules.TOWN_MAP, "x": 16, "y": 14}
	if String(rules.players[who].get("safe", {}).get("map", "")) != WorldRules.TOWN_MAP:
		rules.players[who]["safe"] = {"map": WorldRules.TOWN_MAP, "x": 16, "y": 14}


func _skill_score(rules) -> int:
	var role := String(rules.players["ann"].get("role", ""))
	var holder: Dictionary = rules.party.get("characters", {}).get(role, {})
	var state := Progress.skills_of(holder, Progress.load_config())
	var total := 0
	for sid: Variant in state:
		total += int(state[sid].get("level", 0)) * 1000 + int(state[sid].get("experience", 0))
	return total


func _creature_kinds_config() -> Array:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://world/creatures.json"))
	if typeof(data) != TYPE_DICTIONARY:
		_fail("creatures.json did not parse in the world check")
		return []
	var kinds: Variant = (data as Dictionary).get("creatures", [])
	if typeof(kinds) != TYPE_ARRAY:
		_fail("creatures.json has no creature list")
		return []
	return kinds


func _test_wild_creature_spawn_respawn_and_view() -> void:
	var rules = _wild_creature_rules()
	var wild = rules._map_of(WorldRules.WILD_MAP)
	var config := _creature_kinds_config()
	if config.size() != 2:
		_fail("the world check did not load two creature kinds: " + str(config.size()))
		return
	var cfg_by_id := {}
	for raw_cfg: Variant in config:
		var cfg: Dictionary = raw_cfg
		cfg_by_id[String(cfg.get("id", ""))] = cfg
	var first_id := String((config[0] as Dictionary).get("id", ""))
	var second_id := String((config[1] as Dictionary).get("id", ""))
	if rules.creatures == null or (rules.creatures.creatures as Array).size() != 6:
		_fail("the server did not spawn six wild creatures from data: " + str(rules.creatures.creatures.size() if rules.creatures != null else -1))
		return
	var view: Dictionary = rules.view("ann")
	var list: Array = view.get("creatures", [])
	if list.size() != wild.creature_spawns.size() or list.size() != 6:
		_fail("the wild view does not list all six creatures: " + str(list.size()))
	var allowed := {
		"id": true, "kind": true, "name": true, "colour": true, "x": true, "y": true,
		"health": true, "health_max": true, "windup": true, "active": true,
		"recovery": true, "damage_min": true, "damage_max": true,
	}
	var seen_spawns := {}
	var counts := {}
	for raw: Variant in list:
		var entry: Dictionary = raw
		for key: Variant in entry:
			if not allowed.has(String(key)):
				_fail("a creature view entry has an extra field: " + String(key))
		for key2: String in allowed:
			if not entry.has(key2):
				_fail("a creature view entry is missing plain field " + key2)
		var kind := String(entry.get("kind", ""))
		if not cfg_by_id.has(kind):
			_fail("a creature view entry has an unknown kind: " + str(entry))
			continue
		var cfg2: Dictionary = cfg_by_id[kind]
		if String(entry.get("name", "")) != String(cfg2.get("name", "")) or not String(entry.get("name", "")).begins_with("PLACEHOLDER:"):
			_fail("a creature view entry has the wrong placeholder name: " + str(entry))
		if String(entry.get("colour", "")) != String(cfg2.get("colour", "")):
			_fail("a creature view entry does not use its kind colour: " + str(entry))
		if int(entry.get("health", 0)) != int(cfg2.get("health", 0)) or int(entry.get("health_max", 0)) != int(cfg2.get("health", 0)):
			_fail("a creature view entry does not show its kind health: " + str(entry))
		var timing: Dictionary = cfg2.get("timing", {})
		if int(entry.get("windup", 0)) != int(timing.get("windup", 0)) or int(entry.get("active", 0)) != int(timing.get("active", 0)) or int(entry.get("recovery", 0)) != int(timing.get("recovery", 0)):
			_fail("a creature view entry does not show its kind timing: " + str(entry))
		var damage: Dictionary = cfg2.get("damage", {})
		if int(entry.get("damage_min", 0)) != int(damage.get("min", 0)) or int(entry.get("damage_max", 0)) != int(damage.get("max", 0)):
			_fail("a creature view entry does not show its kind damage: " + str(entry))
		var tile := Vector2i(int(entry.get("x", -1)), int(entry.get("y", -1)))
		if not wild.walkable(tile.x, tile.y) or tile == wild.gate:
			_fail("a creature stands on a blocked tile or the gate: " + str(tile))
		if seen_spawns.has(tile):
			_fail("two wild creatures share a spawn tile: " + str(tile))
		seen_spawns[tile] = true
		counts[kind] = int(counts.get(kind, 0)) + 1
	if int(counts.get(first_id, 0)) != 3 or int(counts.get(second_id, 0)) != 3:
		_fail("the wild view does not have three spawns of each kind: " + str(counts))
	# Every map spawn line turned into a server creature with its own data values.
	for raw_spawn: Variant in wild.creature_spawns:
		var spawn: Dictionary = raw_spawn
		var spawn_kind := String(spawn.get("kind", ""))
		if spawn_kind.is_empty():
			spawn_kind = first_id
		var sx := int(spawn.get("x", -1))
		var sy := int(spawn.get("y", -1))
		var found: Dictionary = rules.creatures.by_id(spawn_kind + "@" + str(sx) + "," + str(sy))
		if found.is_empty():
			_fail("a map spawn line has no server creature of its kind: " + str(spawn))
			continue
		var found_cfg: Dictionary = cfg_by_id.get(spawn_kind, {})
		if int(found.get("health_max", 0)) != int(found_cfg.get("health", 0)):
			_fail("a server creature does not use its kind health: " + str(found))
		if float(found.get("respawn_seconds", 0.0)) != float(found_cfg.get("respawn_seconds", 0.0)):
			_fail("a server creature does not use its own respawn delay: " + str(found))
		if JSON.stringify(found.get("kind_def", {})) != JSON.stringify(found_cfg):
			_fail("a server creature does not use its own kind data: " + str(found))
	var cara: Dictionary = rules.join("cara", 3)
	if not (cara.get("creatures", [1]) as Array).is_empty():
		_fail("a town player sees wild creatures: " + str(cara.get("creatures", [])))
	if not (rules.view("cara").get("creatures", [1]) as Array).is_empty():
		_fail("the town view is not empty of creatures")
	if not rules.creatures.view_list(WorldRules.TOWN_MAP).is_empty():
		_fail("the creature helper returns creatures on the town map")
	var town_try: Dictionary = rules.handle("cara", "fight_creature", {}, 0)
	if String(town_try.get("ignored", "")) != WorldRules.NO_CREATURE_LINE:
		_fail("a town player was allowed to fight a creature: " + str(town_try.get("ignored", "")))
	# A defeated first creature is hidden for its own delay and comes back at full health.
	var first: Dictionary = rules.creatures.creatures[0]
	var cid := String(first.get("id", ""))
	var spawn_tile := Vector2i(int(first.get("x", -1)), int(first.get("y", -1)))
	rules.creatures.mark_defeated(cid)
	if (rules.view("ann").get("creatures", []) as Array).size() != 5:
		_fail("a defeated creature stayed in the wild view")
	var delay := float(first.get("respawn_seconds", 0.0))
	if delay != 45.0:
		_fail("the first creature respawn delay is not the kept 45 seconds: " + str(delay))
	rules.advance_world(delay - 0.5)
	if (rules.view("ann").get("creatures", []) as Array).size() != 5:
		_fail("a creature respawned before its clear delay")
	rules.advance_world(1.0)
	var back: Array = rules.view("ann").get("creatures", [])
	if back.size() != 6:
		_fail("the creature did not respawn after its delay: " + str(back.size()))
	var found2 := false
	for raw2: Variant in back:
		var entry2: Dictionary = raw2
		if String(entry2.get("id", "")) == cid:
			found2 = int(entry2.get("x", -1)) == spawn_tile.x and int(entry2.get("y", -1)) == spawn_tile.y and int(entry2.get("health", 0)) == 6
	if not found2:
		_fail("the respawned creature is not at its spawn tile with full health")


func _test_wild_creature_win_drop_and_skills() -> void:
	var rules = _wild_creature_rules()
	rules.trade.set_inventory("ann", ["item-rest", "item-might"])
	rules.bank.set_bank("ann", ["item-rest"])
	rules.party["items"] = ["item-might"]
	var first: Dictionary = rules.creatures.creatures[0]
	var spawn := Vector2i(int(first.get("x", 0)), int(first.get("y", 0)))
	var before_skill := _skill_score(rules)
	var before_inv := JSON.stringify(rules.trade.inventory_of("ann"))
	var before_bank := JSON.stringify(rules.bank.bank_of("ann"))
	var before_party_items := JSON.stringify(rules.party.get("items", []))
	var started: Dictionary = rules.handle("ann", "fight_creature", {"target": "creature"}, 0)
	if String(started.get("ignored", "")) != "" or String(rules.players["ann"].get("fight_id", "")) == "":
		_fail("starting a wild creature fight failed: " + str(started.get("ignored", "")))
		return
	var fv: Dictionary = rules.view("ann").get("fight", {})
	if String(fv.get("mode", "")) != "creature":
		_fail("the server fight view is not in creature mode")
	if (fv.get("buttons", []) as Array).size() != 10:
		_fail("the server fight view does not offer the ten existing moves")
	if String(fv.get("tells", {}).get("right", "")).is_empty():
		_fail("the first creature fight view shows no tell before the pick")
	if String(fv.get("tells", {}).get("left", "x")) != "":
		_fail("the server leaked a player tell in a creature fight")
	if String(fv.get("creature", {}).get("name", "")) != "PLACEHOLDER: Wild Creature 1":
		_fail("the fight view does not show the creature placeholder name: " + str(fv.get("creature", {})))
	var reading_view: Dictionary = fv.get("reading", {})
	if (
		String(reading_view.get("skill", "")) != "guarding"
		or int(reading_view.get("level", 0)) != 1
		or int(reading_view.get("chance", 0)) != 20
		or int(reading_view.get("bonus", -1)) != 0
	):
		_fail("the server creature view does not show the level 1 reading fields: " + str(reading_view))
	if not ["clear", "vague"].has(String(reading_view.get("tell_state", ""))):
		_fail("the server creature view has no clear or vague tell state: " + str(reading_view))
	if String(fv.get("creature", {}).get("tell_state", "x")) != String(reading_view.get("tell_state", "y")):
		_fail("the server creature and reading tell states differ")
	if (
		int(reading_view.get("shown_hit", -1)) != int(fv.get("percent", {}).get("hit", -2))
		or int(reading_view.get("shown_block", -1)) != int(fv.get("percent", {}).get("block", -2))
	):
		_fail("the server creature view reading percents differ from the shown percent: " + str(reading_view))
	var guard := 0
	while guard < 40:
		guard += 1
		var now: Dictionary = rules.view("ann").get("fight", {})
		if now.is_empty() or bool(now.get("finished", false)):
			break
		var tell := String(now.get("tells", {}).get("right", ""))
		if tell.is_empty():
			_fail("the creature tell was missing before the pick in round " + str(guard))
			break
		var shown: Array = now.get("buttons", [])
		if shown.is_empty():
			_fail("no move buttons were shown in the creature fight")
			break
		var pct: Dictionary = shown[0].get("percents", {})
		if not pct.has("hit") or not pct.has("block"):
			_fail("a shown creature fight move has no land and block percent")
			break
		var pick := "table:m1"
		if tell.contains("holds"):
			pick = "table:m1"
		elif tell.contains("gives ground"):
			pick = "table:m2"
		elif tell.contains("presses"):
			pick = "table:m3"
		var played: Dictionary = rules.handle("ann", "fight_move", {"id": pick}, 0)
		if String(played.get("ignored", "")) != "":
			_fail("a creature round was refused: " + str(played.get("ignored", "")))
			break
	var done: Dictionary = rules.view("ann").get("fight", {})
	if not bool(done.get("finished", false)):
		_fail("the wild creature fight did not finish inside 40 rounds")
		return
	if String(done.get("result", {}).get("winner", "")) != "left":
		_fail("the wild creature fight did not end in a win: " + str(done.get("result", {})))
	if String(done.get("result_line", "")) != WorldRules.CREATURE_WIN_LINE:
		_fail("the win result line is wrong: " + String(done.get("result_line", "")))
	var won_view: Dictionary = rules.view("ann")
	if String(won_view.get("line", "")) != WorldRules.CREATURE_WIN_LINE:
		_fail("the win line is missing from the view: " + String(won_view.get("line", "")))
	if (won_view.get("creatures", []) as Array).size() != 5:
		_fail("the defeated creature is still listed as alive")
	if rules.ground.count_at(spawn, "item-might", WorldRules.WILD_MAP) != 1:
		_fail("the creature did not leave its item drop on its tile: " + str(rules.ground.piles_at(spawn, WorldRules.WILD_MAP)))
	var drops := _ground_view_at(rules, "ann", spawn)
	if drops.size() != 1 or String(drops[0].get("item", "")) != "item-might":
		_fail("the drop is not in the wild ground view: " + str(drops))
	var after_skill := _skill_score(rules)
	if after_skill <= before_skill:
		_fail("the win did not raise a fight skill: " + str(before_skill) + " to " + str(after_skill))
	var server_fight = rules.fights.get(String(rules.players["ann"].get("fight_id", "")), null)
	if server_fight == null or int(server_fight.fighters.get("left", {}).get("progress_earned", 0)) <= 0:
		_fail("the creature win earned no fight skill progress")
	if JSON.stringify(rules.trade.inventory_of("ann")) != before_inv or JSON.stringify(rules.bank.bank_of("ann")) != before_bank or JSON.stringify(rules.party.get("items", [])) != before_party_items:
		_fail("the wild creature win changed held, banked or party items")
	var over: Dictionary = rules.handle("ann", "fight_creature", {}, 0)
	if String(over.get("ignored", "")) != WorldRules.FIGHT_OVER_LINE:
		_fail("a start on a finished creature fight gave the wrong line: " + str(over.get("ignored", "")))
	rules.handle("ann", "fight_close", {}, 0)
	if not (rules.view("ann").get("fight", {}) as Dictionary).is_empty():
		_fail("closing the won creature fight left it open")
	rules.advance_world(float(first.get("respawn_seconds", 0.0)) + 0.5)
	if (rules.view("ann").get("creatures", []) as Array).size() != 6:
		_fail("the won creature did not respawn after its clear delay")


func _test_wild_creature_loss_and_refusals() -> void:
	var rules = _wild_creature_rules()
	rules.trade.set_inventory("ann", ["item-rest", "item-rest"])
	rules.bank.set_bank("ann", ["item-rest"])
	rules.party["items"] = ["item-might"]
	var role := String(rules.players["ann"].get("role", ""))
	rules.party["health"][role] = 1
	var safe: Dictionary = rules.players["ann"].get("safe", {}).duplicate(true)
	var before_skill := _skill_score(rules)
	var before_inv := JSON.stringify(rules.trade.inventory_of("ann"))
	var before_bank := JSON.stringify(rules.bank.bank_of("ann"))
	var before_party_items := JSON.stringify(rules.party.get("items", []))
	var started: Dictionary = rules.handle("ann", "fight_creature", {}, 0)
	if String(rules.players["ann"].get("fight_id", "")) == "":
		_fail("the loss creature fight did not start: " + str(started.get("ignored", "")))
		return
	var after_meet_skill := _skill_score(rules)
	if after_meet_skill <= before_skill:
		_fail("the first creature meet did not give its discovery reward")
	var guard := 0
	while guard < 60:
		guard += 1
		var now: Dictionary = rules.view("ann").get("fight", {})
		if now.is_empty() or bool(now.get("finished", false)):
			break
		var played: Dictionary = rules.handle("ann", "fight_move", {"id": "table:m8"}, 0)
		if String(played.get("ignored", "")) != "":
			_fail("a loss round was refused: " + str(played.get("ignored", "")))
			break
	var done: Dictionary = rules.view("ann").get("fight", {})
	if not bool(done.get("finished", false)) or String(done.get("result", {}).get("winner", "")) != "right":
		_fail("the wild creature loss did not finish as a loss: " + str(done.get("result", {})))
		return
	if String(done.get("result_line", "")) != WorldRules.CREATURE_LOSS_LINE:
		_fail("the loss result line is wrong: " + String(done.get("result_line", "")))
	var lost_view: Dictionary = rules.view("ann")
	if String(lost_view.get("line", "")) != WorldRules.CREATURE_LOSS_LINE:
		_fail("the loss line is missing from the view: " + String(lost_view.get("line", "")))
	if String(lost_view.get("map", "")) != WorldRules.TOWN_MAP:
		_fail("a lost creature fight did not return the player to town: " + String(lost_view.get("map", "")))
	var you: Dictionary = lost_view.get("you", {})
	if int(you.get("x", -1)) != int(safe.get("x", -2)) or int(you.get("y", -1)) != int(safe.get("y", -2)):
		_fail("a lost creature fight did not stand the player on the last safe tile: " + str(you) + " vs " + str(safe))
	if int(rules.party.get("health", {}).get(role, 0)) != Rules.HEALTH_MAX:
		_fail("a lost creature fight did not restore full health: " + str(rules.party.get("health", {})))
	if JSON.stringify(rules.trade.inventory_of("ann")) != before_inv:
		_fail("a lost creature fight deleted or changed held items")
	if JSON.stringify(rules.bank.bank_of("ann")) != before_bank:
		_fail("a lost creature fight changed banked items")
	if JSON.stringify(rules.party.get("items", [])) != before_party_items:
		_fail("a lost creature fight changed party items")
	if _skill_score(rules) != after_meet_skill:
		_fail("a lost creature fight changed fight skills: " + str(after_meet_skill) + " to " + str(_skill_score(rules)))
	if (lost_view.get("creatures", [1]) as Array).size() != 0:
		_fail("the wild creature list was not hidden after the loss return to town")
	if (rules.creatures.creatures as Array).size() != 6 or not bool(rules.creatures.creatures[0].get("alive", false)):
		_fail("a lost creature fight killed the creature")
	rules.handle("ann", "fight_close", {}, 0)
	var closed: Dictionary = rules.view("ann")
	var closed_you: Dictionary = closed.get("you", {})
	if String(closed.get("map", "")) != WorldRules.TOWN_MAP or int(closed_you.get("x", -1)) != int(safe.get("x", -2)) or int(closed_you.get("y", -1)) != int(safe.get("y", -2)):
		_fail("closing the lost fight moved the player off the safe tile")
	# Plain refusals: no creature, chapter open, trading, banking, working.
	var first: Dictionary = rules.creatures.creatures[0]
	var spawn := Vector2i(int(first.get("x", 0)), int(first.get("y", 0)))
	var spot := _open_adjacent_to_spawn(rules, spawn)
	if spot.x < 0:
		return
	for who: String in ["ann", "bob"]:
		rules.players[who]["map"] = WorldRules.WILD_MAP
		rules.players[who]["x"] = spot.x
		rules.players[who]["y"] = spot.y
		rules.players[who]["path"] = []
	rules.trade.set_inventory("ann", ["item-might"])
	var offer: Dictionary = rules.handle("ann", "trade_offer", {"target": "bob", "items": ["item-might"]}, 0)
	if String(offer.get("ignored", "")) != "":
		_fail("the trade for the creature refusal test failed: " + str(offer.get("ignored", "")))
	var trading: Dictionary = rules.handle("ann", "fight_creature", {}, 0)
	if String(trading.get("ignored", "")) != "you are trading":
		_fail("a trading player was not refused with you are trading: " + str(trading.get("ignored", "")))
	rules.trade.offers.clear()
	rules.players["ann"]["banking"] = true
	var banking: Dictionary = rules.handle("ann", "fight_creature", {}, 0)
	if String(banking.get("ignored", "")) != "you are banking":
		_fail("a banking player was not refused with you are banking: " + str(banking.get("ignored", "")))
	rules.players["ann"]["banking"] = false
	rules.players["ann"]["work"] = WorldWork.with_last(rules.now_time)
	var working: Dictionary = rules.handle("ann", "fight_creature", {}, 0)
	if String(working.get("ignored", "")) != "you are working":
		_fail("a working player was not refused with you are working: " + str(working.get("ignored", "")))
	rules.players["ann"]["work"] = {}
	rules.players["ann"]["page"] = true
	var page: Dictionary = rules.handle("ann", "fight_creature", {}, 0)
	if String(page.get("ignored", "")) != "the chapter is open":
		_fail("an open chapter did not refuse the creature fight: " + str(page.get("ignored", "")))
	rules.players["ann"]["page"] = false
	var wild = rules._map_of(WorldRules.WILD_MAP)
	var far_tile := Vector2i(-1, -1)
	for y in wild.height:
		for xx in wild.width:
			if far_tile.x >= 0:
				break
			if not wild.walkable(xx, y) or Vector2i(xx, y) == wild.gate:
				continue
			var near_any := false
			for creature: Dictionary in rules.creatures.creatures:
				if absi(int(creature.get("x", 0)) - xx) + absi(int(creature.get("y", 0)) - y) <= 1:
					near_any = true
			if not near_any:
				far_tile = Vector2i(xx, y)
	if far_tile.x < 0:
		_fail("no wild tile without a creature is available")
	else:
		rules.players["ann"]["x"] = far_tile.x
		rules.players["ann"]["y"] = far_tile.y
		var none: Dictionary = rules.handle("ann", "fight_creature", {}, 0)
		if String(none.get("ignored", "")) != WorldRules.NO_CREATURE_LINE:
			_fail("a wild tile with no creature gave the wrong refusal: " + str(none.get("ignored", "")))
	rules.players["ann"]["x"] = spot.x
	rules.players["ann"]["y"] = spot.y
	var fake: Dictionary = rules.handle("ann", "fight_creature", {"target": "creature", "health": 99}, 0)
	if String(fake.get("ignored", "")) != Fight.SERVER_OWNS:
		_fail("a fake creature number was not refused: " + str(fake.get("ignored", "")))
	if String(rules.players["ann"].get("fight_id", "")) != "":
		_fail("a refused fake-number start opened a fight")
	var real_start: Dictionary = rules.handle("ann", "fight_creature", {}, 0)
	if String(real_start.get("ignored", "")) != "" or String(rules.players["ann"].get("fight_id", "")) == "":
		_fail("the refusal test could not start a real creature fight: " + str(real_start.get("ignored", "")))
	var again_start: Dictionary = rules.handle("ann", "fight_creature", {}, 0)
	if String(again_start.get("ignored", "")) != WorldRules.ALREADY_FIGHTING_LINE:
		_fail("starting a second creature fight gave the wrong line: " + str(again_start.get("ignored", "")))
	var bob_start: Dictionary = rules.handle("bob", "fight_creature", {}, 0)
	if String(bob_start.get("ignored", "")) != WorldRules.CREATURE_BUSY_LINE:
		_fail("a second player was allowed to fight an engaged creature: " + str(bob_start.get("ignored", "")))
	var fake_move: Dictionary = rules.handle("ann", "fight_move", {"id": "table:m1", "percent": 99}, 0)
	if String(fake_move.get("ignored", "")) != Fight.SERVER_OWNS:
		_fail("a fake fight move number was not refused: " + str(fake_move.get("ignored", "")))
	var unchanged: Dictionary = rules.view("ann").get("fight", {})
	if int(unchanged.get("creature", {}).get("round", 0)) != 1:
		_fail("a refused fake-number move changed the creature round")
	rules.handle("ann", "fight_leave", {}, 0)
	if bool(rules.creatures.creatures[0].get("engaged", false)):
		_fail("leaving a creature fight did not release the creature")
	var bob_real: Dictionary = rules.handle("bob", "fight_creature", {}, 0)
	if String(bob_real.get("ignored", "")) != "" or String(rules.players["bob"].get("fight_id", "")) == "":
		_fail("a second player could not fight the released creature: " + str(bob_real.get("ignored", "")))
	rules.handle("bob", "fight_leave", {}, 0)


func _test_second_wild_creature_end_to_end() -> void:
	var rules = _wild_creature_rules()
	var config := _creature_kinds_config()
	if config.size() < 2:
		_fail("the second creature test has no second kind config")
		return
	var first_cfg: Dictionary = config[0]
	var second_cfg: Dictionary = config[1]
	var second_id := String(second_cfg.get("id", ""))
	var second_name := String(second_cfg.get("name", ""))
	var wild = rules._map_of(WorldRules.WILD_MAP)
	var second_spawns: Array = []
	for raw_spawn: Variant in wild.creature_spawns:
		var spawn_entry: Dictionary = raw_spawn
		if String(spawn_entry.get("kind", "")) == second_id:
			second_spawns.append(Vector2i(int(spawn_entry.get("x", -1)), int(spawn_entry.get("y", -1))))
	if second_spawns.size() != 3:
		_fail("the second creature does not have three spawn lines: " + str(second_spawns))
		return
	for tile: Vector2i in second_spawns:
		if not wild.walkable(tile.x, tile.y) or tile == wild.gate:
			_fail("a second creature spawn is blocked or on the gate: " + str(tile))
		if absi(tile.x - wild.gate.x) + absi(tile.y - wild.gate.y) < 3:
			_fail("a second creature spawn is on or next to the gate: " + str(tile))
	var second_spawn: Vector2i = second_spawns[0]
	var second_creature: Dictionary = rules.creatures.by_id(second_id + "@" + str(second_spawn.x) + "," + str(second_spawn.y))
	if second_creature.is_empty() or String(second_creature.get("kind", "")) != second_id:
		_fail("the second creature did not spawn from its data on its listed tile: " + str(second_spawn))
		return
	# Another player on wild sees the second creature and its health bar.
	var bob_view: Dictionary = rules.view("bob")
	var bob_second := {}
	for raw_c: Variant in bob_view.get("creatures", []):
		var c: Dictionary = raw_c
		if String(c.get("kind", "")) == second_id and int(c.get("x", -1)) == second_spawn.x and int(c.get("y", -1)) == second_spawn.y:
			bob_second = c
	if bob_second.is_empty() or int(bob_second.get("health", 0)) != 8 or int(bob_second.get("health_max", 0)) != 8 or String(bob_second.get("name", "")) != second_name:
		_fail("a nearby player does not see the second creature and its health bar: " + str(bob_second))
	# Stand on a free tile next to the second spawn and read every clear tell.
	var spot := _open_adjacent_to_spawn(rules, second_spawn)
	if spot.x < 0:
		_fail("no open tile is next to the second creature spawn " + str(second_spawn))
		return
	for who: String in ["ann", "bob"]:
		rules.players[who]["map"] = WorldRules.WILD_MAP
		rules.players[who]["x"] = spot.x
		rules.players[who]["y"] = spot.y
		rules.players[who]["path"] = []
	var role := String(rules.players["ann"].get("role", ""))
	var holder: Dictionary = rules.party.get("characters", {}).get(role, {})
	var saved_progress := Progress.skills_of(holder, rules.progress_config)
	for sid: Variant in saved_progress:
		saved_progress[sid] = {"level": 60, "experience": 0}
	holder["progress_skills"] = saved_progress
	var full_hp: Dictionary = rules.party.get("health", {})
	full_hp[role] = int(rules._full_health("ann"))
	rules.party["health"] = full_hp
	var before_creatures := (rules.creatures.creatures as Array).size()
	var started: Dictionary = rules.handle("ann", "fight_creature", {"target": second_id}, 0)
	if String(started.get("ignored", "")) != "" or String(rules.players["ann"].get("fight_id", "")) == "":
		_fail("the second creature fight did not start by its data id: " + str(started.get("ignored", "")))
		return
	var fv: Dictionary = rules.view("ann").get("fight", {})
	var shown: Dictionary = fv.get("creature", {})
	if String(shown.get("id", "")) != second_id or String(shown.get("name", "")) != second_name:
		_fail("the second creature fight does not show its own kind and placeholder: " + str(shown))
	if int(shown.get("health", 0)) != 8 or int(shown.get("health_max", 0)) != 8:
		_fail("the second creature fight does not show its own health: " + str(shown))
	var timing2: Dictionary = second_cfg.get("timing", {})
	var damage2: Dictionary = second_cfg.get("damage", {})
	if int(shown.get("windup", 0)) != int(timing2.get("windup", 0)) or int(shown.get("active", 0)) != int(timing2.get("active", 0)) or int(shown.get("recovery", 0)) != int(timing2.get("recovery", 0)):
		_fail("the second creature fight does not show its own timing: " + str(shown))
	if int(shown.get("damage_min", 0)) != int(damage2.get("min", 0)) or int(shown.get("damage_max", 0)) != int(damage2.get("max", 0)):
		_fail("the second creature fight does not show its own damage range: " + str(shown))
	if String(shown.get("colour", "")) != String(second_cfg.get("colour", "")):
		_fail("the second creature fight does not show its own colour: " + str(shown))
	var clear_by_tell := {}
	var kind_by_tell := {}
	for raw_intent: Variant in second_cfg.get("intents", []):
		var intent: Dictionary = raw_intent
		clear_by_tell[String(intent.get("tell", ""))] = true
		kind_by_tell[String(intent.get("tell", ""))] = String(intent.get("kind", ""))
	var saw_clear := false
	var guard := 0
	while guard < 40:
		guard += 1
		var now: Dictionary = rules.view("ann").get("fight", {})
		if now.is_empty() or bool(now.get("finished", false)):
			break
		var fight_now = rules.fights.get(String(rules.players["ann"].get("fight_id", "")), null)
		if fight_now == null:
			_fail("the second creature fight lost its server fight state")
			break
		var tell := String(now.get("tells", {}).get("right", ""))
		if tell.is_empty() or not clear_by_tell.has(tell):
			_fail("the second creature did not show one of its own clear tells with high Guarding: " + tell)
			break
		saw_clear = true
		var tell_kind := String(kind_by_tell.get(tell, ""))
		var answer_ring := ""
		for ring: String in Fight.RING_CHOICES:
			if String(Fight.RING_BEATS.get(ring, "")) == tell_kind:
				answer_ring = ring
				break
		var pick := ""
		for raw_move: Variant in fight_now.table_moves():
			var move: Dictionary = raw_move
			if String(move.get("kind", "")) == answer_ring:
				pick = "table:" + String(move.get("id", ""))
				break
		if pick.is_empty():
			_fail("no table move answers the second creature tell kind " + tell_kind)
			break
		var played: Dictionary = rules.handle("ann", "fight_move", {"id": pick}, 0)
		if String(played.get("ignored", "")) != "":
			_fail("a second creature round was refused: " + str(played.get("ignored", "")))
			break
	if not saw_clear:
		_fail("the second creature test never read a clear tell")
	var done: Dictionary = rules.view("ann").get("fight", {})
	if not bool(done.get("finished", false)) or String(done.get("result", {}).get("winner", "")) != "left":
		_fail("the second creature fight did not end in a win: " + str(done.get("result", {})))
		return
	var won_view: Dictionary = rules.view("ann")
	if String(won_view.get("line", "")) != WorldRules.CREATURE_WIN_LINE:
		_fail("the second creature win line is missing: " + String(won_view.get("line", "")))
	if (won_view.get("creatures", []) as Array).size() != before_creatures - 1:
		_fail("the defeated second creature is still listed as alive")
	if rules.ground.count_at(second_spawn, String(second_cfg.get("drop", "")), WorldRules.WILD_MAP) != int(second_cfg.get("drop_count", 0)):
		_fail("the second creature did not leave its own item drop and count: " + str(rules.ground.piles_at(second_spawn, WorldRules.WILD_MAP)))
	var drops := _ground_view_at(rules, "ann", second_spawn)
	if drops.size() != 1 or String(drops[0].get("item", "")) != String(second_cfg.get("drop", "")) or int(drops[0].get("count", 0)) != int(second_cfg.get("drop_count", 0)):
		_fail("the second creature drop is not in the wild ground view: " + str(drops))
	rules.handle("ann", "fight_close", {}, 0)
	# The second creature waits for its own respawn delay, not the first creature's.
	var own_delay := float(second_cfg.get("respawn_seconds", 0.0))
	var first_delay := float(first_cfg.get("respawn_seconds", 0.0))
	if own_delay <= first_delay:
		_fail("the second creature has no own longer respawn delay: " + str(own_delay))
	rules.advance_world(first_delay + 0.5)
	if (rules.view("ann").get("creatures", []) as Array).size() != before_creatures - 1:
		_fail("the second creature respawned at the first creature delay")
	rules.advance_world(own_delay - first_delay)
	var back: Array = rules.view("ann").get("creatures", [])
	if back.size() != before_creatures:
		_fail("the second creature did not respawn after its own delay: " + str(back.size()))
	var came_back := false
	for raw_back: Variant in back:
		var entry: Dictionary = raw_back
		if String(entry.get("id", "")) == second_id + "@" + str(second_spawn.x) + "," + str(second_spawn.y):
			came_back = int(entry.get("x", -1)) == second_spawn.x and int(entry.get("y", -1)) == second_spawn.y and int(entry.get("health", 0)) == 8 and String(entry.get("kind", "")) == second_id
	if not came_back:
		_fail("the respawned second creature is not at its spawn tile with its own full health")


func _test_wild_creature_gate_isolation_and_client() -> void:
	var rules = _wild_creature_rules()
	var cara: Dictionary = rules.join("cara", 3)
	if not (cara.get("creatures", [1]) as Array).is_empty():
		_fail("a town player in the gate test sees creatures")
	for creature: Dictionary in rules.creatures.creatures:
		if not rules.creatures.at_or_adjacent(WorldRules.TOWN_MAP, int(creature.get("x", 0)), int(creature.get("y", 0))).is_empty():
			_fail("a wild creature can be found from the town map")
		if rules.creatures.at_or_adjacent(WorldRules.WILD_MAP, int(creature.get("x", 0)), int(creature.get("y", 0))).is_empty():
			_fail("a wild creature cannot be found on its own tile")
	if not rules.creatures.view_list(WorldRules.TOWN_MAP).is_empty():
		_fail("the creature list is not empty for the town map")
	# Walking the gate from town to wild shows the creatures; walking back hides them.
	rules.players["cara"]["x"] = 19
	rules.players["cara"]["y"] = 28
	var walk_out: Dictionary = rules.handle("cara", "walk", {"to": {"x": 19, "y": 29}}, 0)
	if not bool(walk_out.get("changed", false)):
		_fail("the gate walk for the creature isolation test failed: " + str(walk_out.get("ignored", "")))
	var guard := 0
	while String(rules.view("cara").get("map", "")) == WorldRules.TOWN_MAP and guard < 30:
		rules.step()
		guard += 1
	if String(rules.view("cara").get("map", "")) != WorldRules.WILD_MAP:
		_fail("the gate walk did not reach wild for the creature test")
	if (rules.view("cara").get("creatures", []) as Array).size() != 6:
		_fail("reaching wild through the gate did not show the creatures")
	if (rules.creatures.creatures as Array).size() != 6:
		_fail("walking through the gate changed the creature list")
	for creature: Dictionary in rules.creatures.creatures:
		if not bool(creature.get("alive", false)) or int(creature.get("health", 0)) <= 0:
			_fail("a creature crossed or died at the gate")
	# The client keeps the plain creature fields on wild and drops them on town.
	var view_node = TownViewScene.instantiate()
	root.add_child(view_node)
	view_node.set_view(rules.view("cara"))
	if view_node.creatures.size() != 6:
		_fail("the client wild view did not keep the six creatures: " + str(view_node.creatures.size()))
	var shown: Dictionary = view_node.creatures[0] if not view_node.creatures.is_empty() else {}
	if int(shown.get("health_max", 0)) != 6 or int(shown.get("health", 0)) != 6 or String(shown.get("colour", "")) != "cipher":
		_fail("the client wild creature entry is wrong: " + str(shown))
	if String(shown.get("name", "")) != "PLACEHOLDER: Wild Creature 1":
		_fail("the client wild creature name is wrong: " + str(shown))
	var shown_second := {}
	for raw_shown: Variant in view_node.creatures:
		if String((raw_shown as Dictionary).get("kind", "")) == "wild creature 2":
			shown_second = raw_shown
	if shown_second.is_empty() or int(shown_second.get("health_max", 0)) != 8 or int(shown_second.get("health", 0)) != 8 or String(shown_second.get("colour", "")) != "weaver" or String(shown_second.get("name", "")) != "PLACEHOLDER: Wild Creature 2":
		_fail("the client wild view does not keep the second creature and its health bar: " + str(shown_second))
	var palette = Palette.new()
	palette.load_file()
	var shown_second_colour := String(shown_second.get("colour", ""))
	if not palette.has(shown_second_colour) or TownViewScript.creature_marker_shapes(shown_second_colour).is_empty():
		_fail("the client has no palette mark for the second creature colour")
	var shapes: Array = TownViewScript.creature_marker_shapes("cipher")
	if shapes.is_empty():
		_fail("the client has no palette creature mark shapes")
	for raw: Variant in shapes:
		var shape: Dictionary = raw
		if typeof(shape.get("bounds", null)) != TYPE_RECT2:
			_fail("a creature mark shape has no tile bounds: " + str(shape))
		else:
			var bounds: Rect2 = shape["bounds"]
			if bounds.position.x < 0.0 or bounds.position.y < 0.0 or bounds.end.x > 1.0 or bounds.end.y > 1.0:
				_fail("a creature mark shape falls outside its tile: " + str(bounds))
		if not palette.has(String(shape.get("color", ""))):
			_fail("a creature mark shape uses a colour outside the palette: " + str(shape))
	if not palette.has("cipher") or not palette.has("weaver"):
		_fail("a creature colour is not in the palette")
	var source := FileAccess.get_file_as_string("res://world/town_view.gd")
	if source.find("func _draw_creatures") < 0 or source.find("creature_marker_shapes") < 0:
		_fail("the town view has no creature mark draw")
	if source.find("Color(") >= 0:
		_fail("the town view uses a raw Color instead of the palette")
	var town_view: Dictionary = rules.view("cara")
	rules.players["cara"]["path"] = [Vector2i(11, 0)]
	rules.players["cara"]["x"] = 11
	rules.players["cara"]["y"] = 1
	rules.handle("cara", "walk", {"to": {"x": 11, "y": 0}}, 0)
	rules.step()
	town_view = rules.view("cara")
	if String(town_view.get("map", "")) != WorldRules.TOWN_MAP or not (town_view.get("creatures", [1]) as Array).is_empty():
		_fail("back in town the client view still shows creatures: " + str(town_view.get("creatures", [])))
	view_node.set_view(town_view)
	if not view_node.creatures.is_empty() or not view_node._is_town():
		_fail("the client town view drew wild creatures in town")
	view_node.queue_free()
	# The client plain command sends fight_creature.
	var sent: Array = []
	var client = ClientScene.instantiate()
	client.address = ""
	root.add_child(client)
	client.link = func(message: Dictionary) -> void: sent.append(message.duplicate(true))
	client.submit_command("fight creature")
	if sent.is_empty() or String(sent[sent.size() - 1].get("action", "")) != "fight_creature":
		_fail("the plain command fight creature did not send fight_creature: " + str(sent))
	if not (sent[sent.size() - 1].get("payload", {}) as Dictionary).is_empty():
		_fail("the fight creature command sent numbers or extra fields: " + str(sent))
	client.queue_free()


func _shop_test_rules(store = null):
	var rules = _rules()
	rules.store = store
	rules.now_time = 1000.0
	rules.join("ann", 1)
	rules.join("bob", 2)
	rules.players["ann"]["x"] = WorldLife.SHOP_TILE.x
	rules.players["ann"]["y"] = WorldLife.SHOP_TILE.y
	rules.players["bob"]["x"] = WorldLife.SHOP_TILE.x + 1
	rules.players["bob"]["y"] = WorldLife.SHOP_TILE.y
	rules.life.shop_stock = 4
	return rules


func _shop_snapshot(rules, name: String) -> String:
	return JSON.stringify(
		{
			"wallet": rules.shop.wallet_of(name),
			"inventory": rules.trade.inventory_of(name),
			"party_items": rules.party.get("items", []),
			"stock": rules.life.shop_stock,
		}
	)


func _test_shopkeeper_greeting_and_list() -> void:
	var rules = _rules()
	rules.join("ann", 1)
	rules.players["ann"]["x"] = WorldLife.SHOP_TILE.x
	rules.players["ann"]["y"] = WorldLife.SHOP_TILE.y
	var view: Dictionary = rules.view("ann")
	var keeper_raw: Variant = view.get("shopkeeper", null)
	if typeof(keeper_raw) != TYPE_DICTIONARY:
		_fail("the town view has no shopkeeper")
		return
	var keeper: Dictionary = keeper_raw
	var here := Vector2i(int(keeper.get("x", -1)), int(keeper.get("y", -1)))
	if here != WorldShop.SHOPKEEPER_TILE:
		_fail("the shopkeeper is not at its fixed spot: " + str(here))
	if String(keeper.get("id", "")) != WorldShop.SHOPKEEPER_ID or String(keeper.get("name", "")) == "":
		_fail("the shopkeeper has no id or name: " + str(keeper))
	var cfg: Dictionary = rules.shop_config
	var ids: Array = WorldShop.item_ids(cfg)
	if ids.size() < 2 or ids.size() > 4:
		_fail("the shop does not stock 2 to 4 items: " + str(ids))
	var defs := Rules.load_items()
	for raw_id: Variant in ids:
		var item_id := String(raw_id)
		if not defs.has(item_id):
			_fail("the shop stocks an item that does not exist: " + item_id)
		if WorldShop.buy_price(cfg, item_id) <= 0:
			_fail("a shop item has no coin price: " + item_id)
		if WorldShop.sell_price(cfg, item_id) >= WorldShop.buy_price(cfg, item_id):
			_fail("the shop sell price is not lower than its buy price: " + item_id)
	var talked: Dictionary = rules.handle("ann", "talk", {"target": "shopkeeper"}, 0)
	if String(talked.get("ignored", "")) != "" or bool(talked.get("changed", true)):
		_fail(
			"talking to the shopkeeper was refused or changed state: "
			+ str(talked.get("ignored", ""))
		)
	var line := String(talked.get("view", {}).get("line", ""))
	if line.find(WorldShop.SHOPKEEPER_GREETING) < 0:
		_fail("the shopkeeper greeting is missing: " + line)
	for raw_id: Variant in ids:
		var item_id := String(raw_id)
		var price_line := item_id + ": buy " + str(WorldShop.buy_price(cfg, item_id))
		if line.find(price_line) < 0:
			_fail("the shopkeeper list misses " + price_line + ": " + line)
	var bare: Dictionary = rules.handle("ann", "talk", {}, 0)
	if String(bare.get("ignored", "")) != "":
		_fail("talking to the shopkeeper without a target was refused: " + str(bare.get("ignored", "")))
	var wrong: Dictionary = rules.handle("ann", "talk", {"target": "bob"}, 0)
	if String(wrong.get("ignored", "")) != WorldShop.NO_TALK_LINE:
		_fail("talking to a missing target gave a wrong line: " + str(wrong.get("ignored", "")))
	rules.players["ann"]["x"] = 2
	rules.players["ann"]["y"] = 25
	var away: Dictionary = rules.handle("ann", "talk", {"target": "shopkeeper"}, 0)
	if String(away.get("ignored", "")) != WorldShop.NO_SHOP_LINE:
		_fail("talking to the shopkeeper from far away gave a wrong line: " + str(away.get("ignored", "")))
	var wild = _rules()
	wild.join("ann", 1)
	wild.players["ann"]["map"] = WorldRules.WILD_MAP
	var wild_keeper: Variant = wild.view("ann").get("shopkeeper", null)
	if typeof(wild_keeper) != TYPE_DICTIONARY or not (wild_keeper as Dictionary).is_empty():
		_fail("the shopkeeper view showed outside town")


func _test_shop_count_and_refusals() -> void:
	var made := _grant_temp_store()
	var store = made["store"]
	var rules = _shop_test_rules(store)
	var cfg: Dictionary = rules.shop_config
	var buy_item := "item-might"
	var sell_item := "item-rest"
	var buy := WorldShop.buy_price(cfg, buy_item)
	var sell := WorldShop.sell_price(cfg, sell_item)
	var currency := WorldShop.currency_name(cfg)
	rules.life.shop_stock = 4
	rules.shop.set_wallet("ann", buy * 2 + 1)
	rules.trade.set_inventory("ann", [])
	(rules.party["items"] as Array).clear()
	var bought: Dictionary = rules.handle("ann", "buy", {"item": buy_item, "count": 2}, 0)
	if String(bought.get("ignored", "")) != "" or not bool(bought.get("changed", false)):
		_fail("a counted buy was refused: " + str(bought.get("ignored", "")))
	if rules.shop.wallet_of("ann") != 1:
		_fail("a counted buy took a wrong coin amount: " + str(rules.shop.wallet_of("ann")))
	if rules.life.shop_stock != 2:
		_fail("a counted buy lowered stock by a wrong amount: " + str(rules.life.shop_stock))
	if rules.trade.count_item("ann", buy_item) != 2:
		_fail("a counted buy did not add two items: " + str(rules.trade.inventory_of("ann")))
	if rules.party.get("items", []) != [buy_item]:
		_fail("a counted buy changed carried fight items wrongly: " + str(rules.party.get("items", [])))
	var line := String(bought.get("view", {}).get("line", ""))
	if line.find(WorldShop.buy_line(buy_item, buy * 2, currency, 2)) < 0:
		_fail("a counted buy line is wrong: " + line)
	rules.trade.add_items("ann", [sell_item, sell_item])
	(rules.party["items"] as Array).append(sell_item)
	rules.life.shop_stock = 1
	var wallet_before: int = rules.shop.wallet_of("ann")
	var sold: Dictionary = rules.handle("ann", "sell", {"item": sell_item, "count": 2}, 0)
	if String(sold.get("ignored", "")) != "" or not bool(sold.get("changed", false)):
		_fail("a counted sell was refused: " + str(sold.get("ignored", "")))
	if rules.shop.wallet_of("ann") != wallet_before + sell * 2:
		_fail("a counted sell paid a wrong amount: " + str(rules.shop.wallet_of("ann")))
	if rules.trade.count_item("ann", sell_item) != 0:
		_fail("a counted sell left carried items behind")
	if rules.life.shop_stock != 3:
		_fail("a counted sell raised stock by a wrong amount: " + str(rules.life.shop_stock))
	rules.life.shop_stock = 4
	rules.trade.set_inventory("ann", [])
	(rules.party["items"] as Array).clear()
	rules.shop.set_wallet("ann", 1)
	_shop_assert_refusal(
		rules, store, "ann", "buy", {"item": buy_item}, WorldShop.NOT_ENOUGH_MONEY_LINE, "buy with too few coins"
	)
	rules.shop.set_wallet("ann", 12)
	for bad_count: Variant in [0, -1, -5, "two", 1.5]:
		_shop_assert_refusal(
			rules, store, "ann", "buy", {"item": buy_item, "count": bad_count}, WorldShop.BAD_COUNT_LINE, "buy with bad count"
		)
		_shop_assert_refusal(
			rules, store, "ann", "sell", {"item": sell_item, "count": bad_count}, WorldShop.BAD_COUNT_LINE, "sell with bad count"
		)
	for unknown_action: String in ["buy", "sell"]:
		_shop_assert_refusal(
			rules, store, "ann", unknown_action, {"item": "item-not-stocked"}, WorldShop.UNKNOWN_ITEM_LINE, unknown_action + " an item the shop does not stock"
		)
	var full: Array = []
	for i in range(WorldGround.MAX_HELD_ITEMS):
		full.append("item-might")
	rules.trade.set_inventory("ann", full)
	rules.shop.set_wallet("ann", 100)
	_shop_assert_refusal(
		rules, store, "ann", "buy", {"item": buy_item}, WorldTrade.NO_ROOM_LINE, "buy with a full inventory"
	)
	rules.trade.set_inventory("ann", [])
	rules.shop.set_wallet("ann", 12)
	rules.life.shop_stock = 1
	_shop_assert_refusal(
		rules, store, "ann", "buy", {"item": buy_item, "count": 2}, WorldShop.only_stock_line(1), "buy a count above stock"
	)
	_shop_assert_refusal(
		rules, store, "ann", "sell", {"item": sell_item, "count": 2}, WorldShop.NO_ITEM_LINE, "sell a count above carried"
	)
	store.clear()


func _test_shop_config_prices_and_view() -> void:
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://world/shop.json"))
	if typeof(raw) != TYPE_DICTIONARY:
		_fail("shop.json did not parse")
		return
	var data: Dictionary = raw
	var rules = _rules()
	if rules.shop_config.is_empty():
		_fail("the server loaded no shop config")
		return
	var cfg: Dictionary = rules.shop_config
	if not String(cfg.get("note", "")).begins_with("PLACEHOLDER:"):
		_fail("the shop config note is not a placeholder")
	if WorldShop.currency_name(cfg) != String(data.get("currency_name", "")):
		_fail("the shop currency is not read from shop.json")
	if WorldShop.starting_wallet(cfg) != int(data.get("starting_wallet", -1)):
		_fail("the shop starting wallet is not read from shop.json")
	var item_defs := Rules.load_items()
	if item_defs.is_empty():
		_fail("the existing item definitions did not load")
	var raw_items: Variant = data.get("items", {})
	for raw_id: Variant in item_defs:
		var item_id := String(raw_id)
		if not WorldShop.has_item(cfg, item_id):
			_fail("shop.json has no price for existing item " + item_id)
			continue
		var raw_row: Variant = (
			(raw_items as Dictionary).get(item_id, {})
			if typeof(raw_items) == TYPE_DICTIONARY
			else {}
		)
		if typeof(raw_row) != TYPE_DICTIONARY:
			_fail("shop.json item row is missing for " + item_id)
			continue
		var row: Dictionary = raw_row
		if (
			WorldShop.buy_price(cfg, item_id) != int(row.get("buy", -1))
			or WorldShop.sell_price(cfg, item_id) != int(row.get("sell", -1))
		):
			_fail("shop prices for " + item_id + " are not read from shop.json")
		if WorldShop.buy_price(cfg, item_id) <= 0 or WorldShop.sell_price(cfg, item_id) <= 0:
			_fail("the placeholder buy and sell prices must be positive for " + item_id)
	var config_errors: Array = WorldShop.validate(cfg, item_defs)
	if not config_errors.is_empty():
		_fail("the shop config validation failed: " + str(config_errors))
	var listed_rules = _rules()
	listed_rules.join("ann", 1)
	listed_rules.players["ann"]["x"] = WorldLife.SHOP_TILE.x
	listed_rules.players["ann"]["y"] = WorldLife.SHOP_TILE.y
	var start_wallet := WorldShop.starting_wallet(listed_rules.shop_config)
	var view: Dictionary = listed_rules.view("ann")
	if int(view.get("wallet", -1)) != start_wallet:
		_fail("a new character wallet is not the starting wallet: " + str(view.get("wallet", null)))
	var shop_facts: Dictionary = view.get("shop", {})
	if String(shop_facts.get("currency", "")) != WorldShop.currency_name(cfg):
		_fail("the shop view currency is wrong")
	if int(shop_facts.get("wallet", -1)) != start_wallet:
		_fail("the shop view does not carry the viewing player's own wallet")
	if (
		int(shop_facts.get("stock", -1)) != listed_rules.life.shop_stock
		or int(shop_facts.get("max_stock", -1)) != WorldLife.SHOP_MAX
	):
		_fail("the shop view stock does not match town life")
	var listed: Dictionary = listed_rules.handle("ann", "shop", {}, 0)
	if String(listed.get("ignored", "")) != "" or bool(listed.get("changed", true)):
		_fail("the shop command was not a plain read answer: " + str(listed.get("ignored", "")))
	var listed_text := String(listed.get("view", {}).get("line", ""))
	if listed_text != String(shop_facts.get("text", "")):
		_fail("the shop command line does not match the shop view text")
	if listed_text.find("Wallet: " + str(start_wallet) + " " + WorldShop.currency_name(cfg)) < 0:
		_fail("the shop command does not list the currency amount: " + listed_text)
	if (
		listed_text.find(
			"Shop stock: "
			+ str(listed_rules.life.shop_stock)
			+ " of "
			+ str(WorldLife.SHOP_MAX)
		)
		< 0
	):
		_fail("the shop command does not list the shop stock: " + listed_text)
	for raw_id: Variant in cfg.get("items", {}):
		var item_id := String(raw_id)
		var expected := (
			item_id
			+ ": buy "
			+ str(WorldShop.buy_price(cfg, item_id))
			+ ", sell "
			+ str(WorldShop.sell_price(cfg, item_id))
			+ "."
		)
		if listed_text.find(expected) < 0:
			_fail("the shop command misses item price line: " + expected)
	# Tuned values from a shop config replace shop.json values with no code change.
	var tuned = _rules()
	tuned.shop_config = {
		"note": "PLACEHOLDER: tuned shop for the test",
		"currency_name": "Tuned Coin",
		"starting_wallet": 7,
		"items": {
			"item-might": {"buy": 3, "sell": 1},
			"item-wits": {"buy": 2, "sell": 1},
			"item-rest": {"buy": 1, "sell": 1},
		},
	}
	tuned.shop.setup(WorldShop.starting_wallet(tuned.shop_config))
	tuned.join("ann", 1)
	tuned.players["ann"]["x"] = WorldLife.SHOP_TILE.x
	tuned.players["ann"]["y"] = WorldLife.SHOP_TILE.y
	tuned.life.shop_stock = 4
	var tuned_view: Dictionary = tuned.handle("ann", "shop", {}, 0).get("view", {})
	var tuned_text := String(tuned_view.get("line", ""))
	if tuned_text.find("Tuned Coin") < 0 or tuned_text.find("buy 3, sell 1") < 0:
		_fail("the shop command did not read the tuned prices and currency: " + tuned_text)
	var tuned_buy: Dictionary = tuned.handle("ann", "buy", {"item": "item-might"}, 0)
	if String(tuned_buy.get("ignored", "")) != "":
		_fail("the tuned shop buy was refused: " + str(tuned_buy.get("ignored", "")))
	if tuned.shop.wallet_of("ann") != 4:
		_fail("the tuned buy price was not taken from the config: " + str(tuned.shop.wallet_of("ann")))


func _test_shop_buy_sell_limits_refusals_and_grant() -> void:
	var made := _grant_temp_store()
	var store = made["store"]
	var rules = _shop_test_rules(store)
	var cfg: Dictionary = rules.shop_config
	var buy_item := "item-might"
	var sell_item := "item-wits"
	var buy_price := WorldShop.buy_price(cfg, buy_item)
	var sell_price := WorldShop.sell_price(cfg, sell_item)
	var start_wallet := WorldShop.starting_wallet(cfg)
	if start_wallet < buy_price:
		_fail("the placeholder starting wallet is lower than the buy price")
	var before_lines := _grant_lines(store).size()
	var stock_before: int = rules.life.shop_stock
	var bought: Dictionary = rules.handle("ann", "buy", {"item": buy_item}, 0)
	if String(bought.get("ignored", "")) != "" or not bool(bought.get("changed", false)):
		_fail("a valid shop buy was refused: " + str(bought.get("ignored", "")))
	if rules.shop.wallet_of("ann") != start_wallet - buy_price:
		_fail("buying did not take the buy price: " + str(rules.shop.wallet_of("ann")))
	if rules.life.shop_stock != stock_before - 1:
		_fail("buying did not lower the shop stock by one: " + str(rules.life.shop_stock))
	if rules.trade.count_item("ann", buy_item) != 1:
		_fail("buying did not add the item to held items: " + str(rules.trade.inventory_of("ann")))
	if not (rules.party["items"] as Array).has(buy_item):
		_fail("buying did not add the item to carried fight items")
	var buy_line := String(bought.get("view", {}).get("line", ""))
	if buy_line.find(WorldShop.buy_line(buy_item, buy_price, WorldShop.currency_name(cfg))) < 0:
		_fail("the buy line is not plain or misses the price: " + buy_line)
	if int(bought.get("view", {}).get("wallet", -1)) != start_wallet - buy_price:
		_fail("the buy view does not carry the new own wallet")
	if (
		String(bought.get("view", {}).get("shop", {}).get("text", "")).find(
			"Shop stock: " + str(stock_before - 1)
		)
		< 0
	):
		_fail("the buy view shop text does not show the new stock")
	var buyer_lines := _grant_new(store, before_lines)
	if (
		not _grant_has(buyer_lines, "ann", "shop", "wallet")
		or not _grant_has(buyer_lines, "ann", "shop", "inventory " + buy_item + " +1")
	):
		_fail("a buy did not write a plain wallet and item grant line: " + str(buyer_lines))
	if buyer_lines.size() != 1:
		_fail("a buy wrote grant lines for another player or extra lines: " + str(buyer_lines))
	# Selling one carried item pays the sell price and adds one stock.
	var sell_before_stock: int = rules.life.shop_stock
	var sell_before_wallet: int = rules.shop.wallet_of("ann")
	rules.trade.add_items("ann", [sell_item])
	before_lines = _grant_lines(store).size()
	var sold: Dictionary = rules.handle("ann", "sell", {"item": sell_item}, 0)
	if String(sold.get("ignored", "")) != "" or not bool(sold.get("changed", false)):
		_fail("a valid shop sell was refused: " + str(sold.get("ignored", "")))
	if rules.trade.count_item("ann", sell_item) != 0:
		_fail("selling did not take the carried item")
	if rules.shop.wallet_of("ann") != sell_before_wallet + sell_price:
		_fail("selling did not pay the sell price: " + str(rules.shop.wallet_of("ann")))
	if rules.life.shop_stock != sell_before_stock + 1:
		_fail("selling did not raise the shop stock by one: " + str(rules.life.shop_stock))
	var sell_line := String(sold.get("view", {}).get("line", ""))
	if sell_line.find(WorldShop.sell_line(sell_item, sell_price, WorldShop.currency_name(cfg))) < 0:
		_fail("the sell line is not plain or misses the price: " + sell_line)
	var seller_lines := _grant_new(store, before_lines)
	if (
		not _grant_has(seller_lines, "ann", "shop", "wallet")
		or not _grant_has(seller_lines, "ann", "shop", "inventory " + sell_item + " -1")
	):
		_fail("a sell did not write a plain wallet and item grant line: " + str(seller_lines))
	# Selling at the stock cap still pays and removes the item, and stock stays at SHOP_MAX.
	rules.life.shop_stock = WorldLife.SHOP_MAX
	rules.trade.add_items("ann", [sell_item])
	var cap_wallet: int = rules.shop.wallet_of("ann")
	var capped: Dictionary = rules.handle("ann", "sell", {"item": sell_item}, 0)
	if String(capped.get("ignored", "")) != "":
		_fail("a sell at the stock cap was refused: " + str(capped.get("ignored", "")))
	if rules.life.shop_stock != WorldLife.SHOP_MAX:
		_fail("selling raised the stock past SHOP_MAX: " + str(rules.life.shop_stock))
	if rules.shop.wallet_of("ann") != cap_wallet + sell_price or rules.trade.count_item("ann", sell_item) != 0:
		_fail("a sell at the cap did not pay or take the item")
	# Refusals leave money, items and stock unchanged, and write no grant line.
	var refusal_cases: Array = []
	rules.shop.set_wallet("ann", buy_price)
	rules.life.shop_stock = 0
	var no_stock_before := _shop_snapshot(rules, "ann")
	var no_stock_lines := _grant_lines(store).size()
	var no_stock: Dictionary = rules.handle("ann", "buy", {"item": buy_item}, 0)
	if String(no_stock.get("ignored", "")) != WorldShop.NO_STOCK_LINE:
		_fail("no stock refusal line is wrong: " + str(no_stock.get("ignored", "")))
	if _shop_snapshot(rules, "ann") != no_stock_before or _grant_lines(store).size() != no_stock_lines:
		_fail("no stock refusal changed money, items, stock or grants")
	rules.life.shop_stock = 2
	rules.shop.set_wallet("ann", buy_price - 1)
	refusal_cases.append(["no money", "ann", "buy", {"item": buy_item}, WorldShop.NOT_ENOUGH_MONEY_LINE])
	refusal_cases.append(["unknown buy", "ann", "buy", {"item": "item-nope"}, WorldShop.UNKNOWN_ITEM_LINE])
	refusal_cases.append(["unknown sell", "ann", "sell", {"item": "item-nope"}, WorldShop.UNKNOWN_ITEM_LINE])
	refusal_cases.append(["not carried", "ann", "sell", {"item": "item-rest"}, WorldShop.NO_ITEM_LINE])
	rules.players["ann"]["x"] = 2
	rules.players["ann"]["y"] = 25
	var away_before := _shop_snapshot(rules, "ann")
	var away_lines := _grant_lines(store).size()
	for action: String in ["shop", "buy", "sell"]:
		var away_payload := {} if action == "shop" else {"item": buy_item}
		var away_answer: Dictionary = rules.handle("ann", action, away_payload, 0)
		if String(away_answer.get("ignored", "")) != WorldShop.NO_SHOP_LINE:
			_fail("away " + action + " was not refused with not near the shop: " + str(away_answer.get("ignored", "")))
	if _shop_snapshot(rules, "ann") != away_before or _grant_lines(store).size() != away_lines:
		_fail("an away shop command changed money, items, stock or grants")
	rules.players["ann"]["x"] = WorldLife.SHOP_TILE.x
	rules.players["ann"]["y"] = WorldLife.SHOP_TILE.y
	rules.players["ann"]["map"] = WorldRules.WILD_MAP
	var wild_before := _shop_snapshot(rules, "ann")
	for action: String in ["shop", "buy", "sell"]:
		var wild_payload := {} if action == "shop" else {"item": buy_item}
		var wild_answer: Dictionary = rules.handle("ann", action, wild_payload, 0)
		if String(wild_answer.get("ignored", "")) != WorldShop.NO_SHOP_LINE:
			_fail("wild " + action + " was not refused with not near the shop: " + str(wild_answer.get("ignored", "")))
	if _shop_snapshot(rules, "ann") != wild_before or _grant_lines(store).size() != away_lines:
		_fail("a wild shop command changed money, items, stock or grants")
	rules.players["ann"]["map"] = WorldRules.TOWN_MAP
	rules.players["ann"]["x"] = WorldLife.SHOP_TILE.x
	rules.players["ann"]["y"] = WorldLife.SHOP_TILE.y + WorldShop.SHOP_DISTANCE
	var edge: Dictionary = rules.handle("ann", "shop", {}, 0)
	if String(edge.get("ignored", "")) != "":
		_fail("the shop did not work at exactly four tiles: " + str(edge.get("ignored", "")))
	rules.players["ann"]["y"] = WorldLife.SHOP_TILE.y + WorldShop.SHOP_DISTANCE + 1
	var beyond: Dictionary = rules.handle("ann", "shop", {}, 0)
	if String(beyond.get("ignored", "")) != WorldShop.NO_SHOP_LINE:
		_fail("the shop was not refused beyond four tiles: " + str(beyond.get("ignored", "")))
	rules.players["ann"]["y"] = WorldLife.SHOP_TILE.y
	refusal_cases.append(["direct wallet", "ann", "set_wallet", {"amount": 999}, WorldRules.SERVER_OWNS_WALLET])
	refusal_cases.append(["direct money", "ann", "give_money", {"wallet": 999}, WorldRules.SERVER_OWNS_WALLET])
	refusal_cases.append(["direct stock", "ann", "set_shop_stock", {"stock": 99}, WorldRules.SERVER_OWNS_SHOP])
	refusal_cases.append(["extra buy key", "ann", "buy", {"item": buy_item, "price": 0}, Fight.SERVER_OWNS])
	refusal_cases.append(["extra shop key", "ann", "shop", {"wallet": 999}, Fight.SERVER_OWNS])
	for raw_case: Variant in refusal_cases:
		var refusal: Array = raw_case
		var before := _shop_snapshot(rules, "ann")
		var before_count := _grant_lines(store).size()
		var answer: Dictionary = rules.handle(String(refusal[1]), String(refusal[2]), refusal[3], 0)
		if String(answer.get("ignored", "")) != String(refusal[4]):
			_fail(
				(
					String(refusal[0])
					+ " refusal line is wrong: "
					+ str(answer.get("ignored", ""))
				)
			)
		if (
			_shop_snapshot(rules, "ann") != before
			or _grant_lines(store).size() != before_count
		):
			_fail(String(refusal[0]) + " refusal changed money, items, stock or grants")
	# Busy states use the existing town lines and change nothing.
	rules.players["ann"]["page"] = true
	var busy_before := _shop_snapshot(rules, "ann")
	var busy_lines := _grant_lines(store).size()
	var chapter_block: Dictionary = rules.handle("ann", "shop", {}, 0)
	if String(chapter_block.get("ignored", "")) != "the chapter is open":
		_fail("the chapter open shop refusal line is wrong: " + str(chapter_block.get("ignored", "")))
	if _shop_snapshot(rules, "ann") != busy_before or _grant_lines(store).size() != busy_lines:
		_fail("a chapter open shop refusal changed money, items, stock or grants")
	rules.players["ann"]["page"] = false
	rules.players["ann"]["work"] = {"last": rules.now_time - 1.0}
	var work_block: Dictionary = rules.handle("ann", "shop", {}, 0)
	if String(work_block.get("ignored", "")) != WorldRules.CREATURE_WORKING_LINE:
		_fail("the working shop refusal line is wrong: " + str(work_block.get("ignored", "")))
	rules.players["ann"]["work"] = {}
	rules.trade.set_inventory("ann", [buy_item])
	rules.handle("ann", "trade_offer", {"target": "bob", "items": [buy_item]}, 0)
	for action: String in ["shop", "buy", "sell"]:
		var trade_payload := {} if action == "shop" else {"item": buy_item}
		var trade_block: Dictionary = rules.handle("ann", action, trade_payload, 0)
		if String(trade_block.get("ignored", "")) != WorldRules.CREATURE_TRADING_LINE:
			_fail("the trading " + action + " refusal line is wrong: " + str(trade_block.get("ignored", "")))
	if _shop_snapshot(rules, "ann") != busy_before or _grant_lines(store).size() != busy_lines:
		_fail("a trading shop refusal changed money, items, stock or grants")
	rules.handle("ann", "trade_decline", {}, 0)
	# An open fight refuses every shop action with the existing fight line.
	rules.handle("ann", "fight_challenge", {"target": "bob"}, 0)
	rules.handle("bob", "fight_answer", {"accept": true}, 0)
	if String(rules.players["ann"].get("fight_id", "")) == "":
		_fail("the shop fight refusal test could not start a fight")
	var before_fight := _shop_snapshot(rules, "ann")
	var before_fight_lines := _grant_lines(store).size()
	for action: String in ["shop", "buy", "sell"]:
		var payload := {} if action == "shop" else {"item": buy_item}
		var fight_answer: Dictionary = rules.handle("ann", action, payload, 0)
		if String(fight_answer.get("ignored", "")) != "the fight is open":
			_fail("a shop " + action + " during a fight was not refused: " + str(fight_answer.get("ignored", "")))
	if _shop_snapshot(rules, "ann") != before_fight or _grant_lines(store).size() != before_fight_lines:
		_fail("a shop action during a fight changed money, items, stock or grants")
	rules.handle("ann", "fight_leave", {}, 0)
	store.clear()


func _test_shop_client_commands_and_isolation() -> void:
	var rules = _shop_test_rules()
	var cfg: Dictionary = rules.shop_config
	var buy_item := "item-might"
	var bought: Dictionary = rules.handle("ann", "buy", {"item": buy_item}, 0)
	if String(bought.get("ignored", "")) != "":
		_fail("the shop isolation buy was refused: " + str(bought.get("ignored", "")))
	var ann_wallet: int = rules.shop.wallet_of("ann")
	var bob_wallet: int = rules.shop.wallet_of("bob")
	if ann_wallet == bob_wallet:
		_fail("the isolation test did not give the two players different wallets")
	var bob_view: Dictionary = rules.view("bob")
	if int(bob_view.get("wallet", -1)) != bob_wallet:
		_fail("bob's view does not hold bob's own wallet")
	if int(bob_view.get("shop", {}).get("wallet", -1)) != bob_wallet:
		_fail("bob's shop view does not hold bob's own wallet")
	var bob_json := JSON.stringify(bob_view)
	if bob_json.find("you buy " + buy_item) >= 0:
		_fail("bob's view carried ann's buy line")
	if bob_json.find("\"wallet\":" + str(ann_wallet)) >= 0:
		_fail("bob's view carried ann's wallet value")
	if JSON.stringify(bob_view.get("party", {})).find("wallet") >= 0:
		_fail("the wallet leaked into the shared party view")
	var ann_cmd: Dictionary = rules.handle("ann", "shop", {}, 0)
	var ann_view: Dictionary = ann_cmd.get("view", {})
	var ann_text := String(ann_view.get("shop", {}).get("text", ""))
	if int(ann_view.get("wallet", -1)) != ann_wallet or ann_text.find("Wallet: " + str(ann_wallet)) < 0:
		_fail("ann's shop view does not hold ann's own wallet: " + ann_text)
	if String(rules.view("bob").get("line", "")) == ann_text:
		_fail("ann's shop text reached bob's view")
	if not (ann_cmd.get("deliver", {}) as Dictionary).is_empty():
		_fail("a shop command delivered to another player")
	var bob_cmd: Dictionary = rules.handle("bob", "shop", {}, 0)
	var bob_text := String(bob_cmd.get("view", {}).get("shop", {}).get("text", ""))
	if bob_text.find("Wallet: " + str(bob_wallet)) < 0 or bob_text == ann_text:
		_fail("bob's shop command did not show bob's own wallet: " + bob_text)
	if String(cfg.get("currency_name", "")) == "":
		_fail("the shop isolation test loaded no currency name")
	var sent: Array = []
	var client = ClientScene.instantiate()
	client.address = ""
	root.add_child(client)
	client.link = func(message: Dictionary) -> void: sent.append(message.duplicate(true))
	client.submit_command("shop")
	if (
		sent.is_empty()
		or String(sent[sent.size() - 1].get("action", "")) != "shop"
		or not (sent[sent.size() - 1].get("payload", {}) as Dictionary).is_empty()
	):
		_fail("the plain command shop did not send shop with an empty payload: " + str(sent))
	sent.clear()
	client.submit_command("buy item-might")
	if (
		sent.is_empty()
		or String(sent[sent.size() - 1].get("action", "")) != "buy"
		or String(sent[sent.size() - 1].get("payload", {}).get("item", "")) != "item-might"
	):
		_fail("the plain command buy did not send buy with the item: " + str(sent))
	sent.clear()
	client.submit_command("sell item-rest")
	if (
		sent.is_empty()
		or String(sent[sent.size() - 1].get("action", "")) != "sell"
		or String(sent[sent.size() - 1].get("payload", {}).get("item", "")) != "item-rest"
	):
		_fail("the plain command sell did not send sell with the item: " + str(sent))
	client.submit_command("shop extra")
	if client.last_refusal != "Use shop.":
		_fail("the client accepted an argument on shop: " + client.last_refusal)
	client.submit_command("buy")
	if client.last_refusal != "Use buy <item> or sell <item>.":
		_fail("the client accepted buy without an item: " + client.last_refusal)
	client.submit_command("sell item-rest extra")
	if client.last_refusal != "Use buy <item> or sell <item>.":
		_fail("the client accepted an extra sell argument: " + client.last_refusal)
	sent.clear()
	client.submit_command("talk shopkeeper")
	if (
		sent.is_empty()
		or String(sent[sent.size() - 1].get("action", "")) != "talk"
		or String(sent[sent.size() - 1].get("payload", {}).get("target", "")) != "shopkeeper"
	):
		_fail("the plain command talk shopkeeper did not send talk: " + str(sent))
	sent.clear()
	client.submit_command("talk")
	if sent.is_empty() or String(sent[sent.size() - 1].get("action", "")) != "talk":
		_fail("the plain command talk did not send talk: " + str(sent))
	client.submit_command("talk bob")
	if client.last_refusal != "Use talk shopkeeper.":
		_fail("the client accepted talk to another name: " + client.last_refusal)
	sent.clear()
	client.submit_command("buy item-might 2")
	if (
		sent.is_empty()
		or String(sent[sent.size() - 1].get("action", "")) != "buy"
		or String(sent[sent.size() - 1].get("payload", {}).get("item", "")) != "item-might"
		or int(sent[sent.size() - 1].get("payload", {}).get("count", 0)) != 2
	):
		_fail("the plain command buy with a count did not send the count: " + str(sent))
	sent.clear()
	client.submit_command("sell item-rest 2")
	if (
		sent.is_empty()
		or String(sent[sent.size() - 1].get("action", "")) != "sell"
		or int(sent[sent.size() - 1].get("payload", {}).get("count", 0)) != 2
	):
		_fail("the plain command sell with a count did not send the count: " + str(sent))
	client.queue_free()


func _shop_world_snapshot(rules) -> String:
	var wallets: Dictionary = {}
	var inventories: Dictionary = {}
	for raw_name: Variant in rules.players:
		var name := String(raw_name)
		wallets[name] = rules.shop.wallet_of(name)
		inventories[name] = rules.trade.inventory_of(name).duplicate()
	return JSON.stringify(
		{
			"wallets": wallets,
			"inventories": inventories,
			"party_items": rules.party.get("items", []),
			"stock": rules.life.shop_stock,
		}
	)


func _shop_assert_refusal(
	rules,
	store,
	who: String,
	action: String,
	payload: Dictionary,
	expected: String,
	label: String
) -> void:
	var before := _shop_world_snapshot(rules)
	var before_grants := _grant_lines(store).size()
	var answer: Dictionary = rules.handle(who, action, payload, 0)
	if String(answer.get("ignored", "")) != expected:
		_fail(label + " line is wrong: " + str(answer.get("ignored", "")))
	if bool(answer.get("changed", false)):
		_fail(label + " was not a refusal that changes nothing")
	if _shop_world_snapshot(rules) != before:
		_fail(label + " changed wallet, items, stock or carried party items")
	if _grant_lines(store).size() != before_grants:
		_fail(label + " wrote a grant log line")


func _test_shop_hardening_server_owned_and_bounds() -> void:
	var made := _grant_temp_store()
	var store = made["store"]
	var rules = _shop_test_rules(store)
	var cfg: Dictionary = rules.shop_config
	var item := "item-might"
	var buy := WorldShop.buy_price(cfg, item)
	var sell := WorldShop.sell_price(cfg, item)
	var currency := WorldShop.currency_name(cfg)
	for action: String in [
		"set_wallet",
		"set_wallet_amount",
		"set_wallet_value",
		"set_wallet_balance",
		"set_shop_wallet",
		"set_starting_wallet",
		"add_wallet",
		"add_wallet_value",
		"give_wallet",
		"add_money",
		"set_money",
		"give_money",
		"add_coins",
		"set_coins",
		"give_coins",
		"add_cash",
		"set_cash",
		"give_cash",
		"set_balance",
		"clear_wallet",
		"reset_wallet",
		"wallet_result",
	]:
		_shop_assert_refusal(
			rules,
			store,
			"ann",
			action,
			{"wallet": 999, "amount": 999},
			WorldRules.SERVER_OWNS_WALLET,
			"direct " + action
		)
	for action: String in [
		"restock_shop",
		"restock",
		"set_shop",
		"set_stock",
		"set_shop_stock",
		"set_stock_count",
		"set_price",
		"set_prices",
		"set_buy_price",
		"set_sell_price",
		"set_item_price",
		"set_item_prices",
		"set_shop_price",
		"set_shop_prices",
		"set_currency",
		"set_currency_name",
		"set_shop_currency",
		"set_quantity",
		"set_stock_value",
		"add_stock",
		"remove_stock",
		"restock_items",
	]:
		_shop_assert_refusal(
			rules,
			store,
			"ann",
			action,
			{"stock": 99, "price": 1, "currency": "X"},
			WorldRules.SERVER_OWNS_SHOP,
			"direct " + action
		)
	_shop_assert_refusal(
		rules,
		store,
		"ann",
		"buy",
		{"item": item, "count": 999},
		WorldShop.only_stock_line(rules.life.shop_stock),
		"buy a count above stock"
	)
	_shop_assert_refusal(
		rules, store, "ann", "sell", {"item": item, "count": 999}, WorldShop.NO_ITEM_LINE, "sell a count above carried"
	)
	for key: String in [
		"price",
		"buy",
		"sell",
		"stock",
		"wallet",
		"amount",
		"quantity",
		"currency",
		"cost",
		"unit_price",
	]:
		var buy_payload: Dictionary = {"item": item}
		buy_payload[key] = 999
		_shop_assert_refusal(
			rules, store, "ann", "buy", buy_payload, Fight.SERVER_OWNS, "buy with " + key
		)
		var sell_payload: Dictionary = {"item": item}
		sell_payload[key] = 1
		_shop_assert_refusal(
			rules, store, "ann", "sell", sell_payload, Fight.SERVER_OWNS, "sell with " + key
		)
		var shop_payload: Dictionary = {}
		shop_payload[key] = 999
		_shop_assert_refusal(
			rules, store, "ann", "shop", shop_payload, Fight.SERVER_OWNS, "shop with " + key
		)
	for bad_item: Variant in [null, 123, [item], {"id": item}]:
		_shop_assert_refusal(
			rules,
			store,
			"ann",
			"buy",
			{"item": bad_item},
			WorldShop.UNKNOWN_ITEM_LINE,
			"buy with a bad item shape"
		)
		_shop_assert_refusal(
			rules,
			store,
			"ann",
			"sell",
			{"item": bad_item},
			WorldShop.UNKNOWN_ITEM_LINE,
			"sell with a bad item shape"
		)
	var view: Dictionary = rules.view("ann")
	var facts: Dictionary = view.get("shop", {})
	if String(facts.get("currency", "")) != currency:
		_fail("a client attempt changed the shop currency: " + str(facts))
	for raw_row: Variant in facts.get("rows", []):
		var row: Dictionary = raw_row
		var row_item := String(row.get("item", ""))
		if (
			int(row.get("buy", -1)) != WorldShop.buy_price(cfg, row_item)
			or int(row.get("sell", -1)) != WorldShop.sell_price(cfg, row_item)
		):
			_fail("a client attempt changed the shop price row: " + str(row))
	# Server-side bounds: wallet never goes below zero and malformed saves do not create money.
	var bounds = WorldShop.new()
	var default_wallet := WorldShop.starting_wallet(cfg)
	bounds.setup(default_wallet)
	bounds.set_wallet("neg", -50)
	if bounds.wallet_of("neg") != 0:
		_fail("setting a negative wallet did not clamp to zero: " + str(bounds.wallet_of("neg")))
	bounds.add_wallet("neg", 4)
	if bounds.add_wallet("neg", -50) != 0 or bounds.wallet_of("neg") < 0:
		_fail("adding a negative delta took a wallet below zero: " + str(bounds.wallet_of("neg")))
	bounds.load_wallet("old", null)
	if bounds.wallet_of("old") != default_wallet:
		_fail("an old save with no wallet did not get the starting wallet")
	bounds.load_wallet("saved_neg", -7)
	if bounds.wallet_of("saved_neg") != 0:
		_fail("a negative saved wallet did not clamp to zero: " + str(bounds.wallet_of("saved_neg")))
	bounds.load_wallet("saved_bad", "many")
	if bounds.wallet_of("saved_bad") != 0:
		_fail("a malformed saved wallet did not clamp to zero: " + str(bounds.wallet_of("saved_bad")))
	bounds.load_wallet("saved_empty", "")
	if bounds.wallet_of("saved_empty") != 0:
		_fail("an empty saved wallet did not clamp to zero: " + str(bounds.wallet_of("saved_empty")))
	bounds.load_wallet("saved_float", 4.0)
	if bounds.wallet_of("saved_float") != 4:
		_fail("a whole float saved wallet did not load: " + str(bounds.wallet_of("saved_float")))
	# Stock views clamp a corrupt stock into the normal 0 to SHOP_MAX range.
	rules.life.shop_stock = -3
	if int(rules.view("ann").get("shop", {}).get("stock", -9)) != 0:
		_fail("a negative stock showed as a negative shop view count")
	if int(rules.view("ann").get("town_life", {}).get("shop_stock", -9)) != 0:
		_fail("a negative stock showed as a negative town_life count")
	rules.life.shop_stock = WorldLife.SHOP_MAX + 5
	if int(rules.view("ann").get("shop", {}).get("stock", -9)) != WorldLife.SHOP_MAX:
		_fail("stock above the cap showed above SHOP_MAX")
	if int(rules.view("ann").get("town_life", {}).get("shop_stock", -9)) != WorldLife.SHOP_MAX:
		_fail("town_life stock above the cap showed above SHOP_MAX")
	# Buy and sell keep the wallet, stock and held items exact and nonnegative.
	rules.life.shop_stock = 1
	rules.shop.set_wallet("ann", buy)
	rules.trade.set_inventory("ann", [])
	(rules.party["items"] as Array).clear()
	var bought: Dictionary = rules.handle("ann", "buy", {"item": item}, 0)
	if String(bought.get("ignored", "")) != "":
		_fail("the bounds buy was refused: " + str(bought.get("ignored", "")))
	if rules.shop.wallet_of("ann") != 0 or rules.life.shop_stock != 0:
		_fail("the bounds buy left a wrong wallet or stock")
	if rules.trade.count_item("ann", item) != 1:
		_fail("the bounds buy did not give exactly one held item")
	var sold: Dictionary = rules.handle("ann", "sell", {"item": item}, 0)
	if String(sold.get("ignored", "")) != "":
		_fail("the bounds sell was refused: " + str(sold.get("ignored", "")))
	if rules.shop.wallet_of("ann") != sell or rules.life.shop_stock != 1:
		_fail("the bounds sell gave a wrong wallet or stock")
	if rules.trade.count_item("ann", item) != 0:
		_fail("the bounds sell did not take exactly one held item")
	if rules.shop.wallet_of("ann") < 0 or rules.life.shop_stock < 0 or rules.trade.count_item("ann", item) < 0:
		_fail("a shop bound went negative")
	store.clear()


func _test_shop_hardening_refusals_and_last_item() -> void:
	var made := _grant_temp_store()
	var store = made["store"]
	var rules = _shop_test_rules(store)
	var cfg: Dictionary = rules.shop_config
	var item := "item-might"
	var buy := WorldShop.buy_price(cfg, item)
	var sell := WorldShop.sell_price(cfg, item)
	rules.life.shop_stock = 4
	rules.shop.set_wallet("ann", buy - 1)
	rules.trade.set_inventory("ann", [])
	(rules.party["items"] as Array).clear()
	_shop_assert_refusal(
		rules,
		store,
		"ann",
		"buy",
		{"item": item},
		WorldShop.NOT_ENOUGH_MONEY_LINE,
		"buy with short money"
	)
	rules.shop.set_wallet("ann", buy)
	rules.life.shop_stock = 0
	_shop_assert_refusal(
		rules, store, "ann", "buy", {"item": item}, WorldShop.NO_STOCK_LINE, "buy with empty stock"
	)
	rules.life.shop_stock = 2
	rules.players["ann"]["page"] = true
	_shop_assert_refusal(
		rules, store, "ann", "buy", {"item": item}, "the chapter is open", "busy chapter buy"
	)
	rules.players["ann"]["page"] = false
	rules.players["ann"]["work"] = {"last": rules.now_time - 1.0}
	_shop_assert_refusal(
		rules,
		store,
		"ann",
		"buy",
		{"item": item},
		WorldRules.CREATURE_WORKING_LINE,
		"busy work buy"
	)
	rules.players["ann"]["work"] = {}
	rules.players["ann"]["banking"] = true
	_shop_assert_refusal(
		rules,
		store,
		"ann",
		"buy",
		{"item": item},
		WorldRules.CREATURE_BANKING_LINE,
		"busy banking buy"
	)
	rules.players["ann"]["banking"] = false
	rules.trade.set_inventory("ann", [item])
	(rules.party["items"] as Array).append(item)
	rules.handle("ann", "trade_offer", {"target": "bob", "items": [item]}, 0)
	if rules.trade.offer_id_for("ann").is_empty():
		_fail("the hardening test could not open a trade")
	_shop_assert_refusal(
		rules,
		store,
		"ann",
		"buy",
		{"item": item},
		WorldRules.CREATURE_TRADING_LINE,
		"busy trade buy"
	)
	rules.handle("ann", "trade_decline", {}, 0)
	rules.trade.set_inventory("ann", [])
	(rules.party["items"] as Array).clear()
	rules.handle("ann", "fight_challenge", {"target": "bob"}, 0)
	rules.handle("bob", "fight_answer", {"accept": true}, 0)
	if String(rules.players["ann"].get("fight_id", "")) == "":
		_fail("the hardening test could not start a fight")
	for action: String in ["shop", "buy", "sell"]:
		var fight_payload := {} if action == "shop" else {"item": item}
		_shop_assert_refusal(
			rules, store, "ann", action, fight_payload, "the fight is open", "fight " + action
		)
	rules.handle("ann", "fight_leave", {}, 0)
	rules.players["ann"]["x"] = 2
	rules.players["ann"]["y"] = 25
	for action: String in ["shop", "buy", "sell"]:
		var away_payload := {} if action == "shop" else {"item": item}
		_shop_assert_refusal(
			rules,
			store,
			"ann",
			action,
			away_payload,
			WorldShop.NO_SHOP_LINE,
			"away " + action
		)
	rules.players["ann"]["x"] = WorldLife.SHOP_TILE.x
	rules.players["ann"]["y"] = WorldLife.SHOP_TILE.y
	_shop_assert_refusal(
		rules,
		store,
		"ann",
		"sell",
		{"item": "item-rest"},
		WorldShop.NO_ITEM_LINE,
		"sell without the item"
	)
	_shop_assert_refusal(
		rules,
		store,
		"ann",
		"sell",
		{"item": "item-nope"},
		WorldShop.UNKNOWN_ITEM_LINE,
		"sell an unknown item"
	)
	# Two players on the last stock item in the same tick: only one can buy it.
	rules.life.shop_stock = 1
	rules.shop.set_wallet("ann", buy)
	rules.shop.set_wallet("bob", buy)
	rules.trade.set_inventory("ann", [])
	rules.trade.set_inventory("bob", [])
	(rules.party["items"] as Array).clear()
	var before_last := _grant_lines(store).size()
	var first: Dictionary = rules.handle("ann", "buy", {"item": item}, 0)
	var second: Dictionary = rules.handle("bob", "buy", {"item": item}, 0)
	if String(first.get("ignored", "")) != "":
		_fail("the first last-item buy was refused: " + str(first.get("ignored", "")))
	if String(second.get("ignored", "")) != WorldShop.NO_STOCK_LINE:
		_fail("the second last-item buy was not refused for empty stock: " + str(second.get("ignored", "")))
	if rules.life.shop_stock != 0:
		_fail("the last-item buys left a wrong stock: " + str(rules.life.shop_stock))
	if rules.trade.count_item("ann", item) != 1 or rules.trade.count_item("bob", item) != 0:
		_fail("the last-item buys gave the wrong held items")
	if rules.shop.wallet_of("ann") != 0 or rules.shop.wallet_of("bob") != buy:
		_fail("the last-item buys left a wrong wallet")
	if rules.trade.count_item("ann", item) + rules.trade.count_item("bob", item) + rules.life.shop_stock != 1:
		_fail("the last-item buys lost or duplicated an item")
	var last_grants := _grant_new(store, before_last)
	if not _grant_has(last_grants, "ann", "shop", "wallet"):
		_fail("the one last-item winner wrote no wallet grant: " + str(last_grants))
	for raw_line: Variant in last_grants:
		if String(raw_line).find("grant bob:") >= 0:
			_fail("the last-item loser wrote a grant line: " + str(last_grants))
	# Two players buy and sell the same item: held copies plus stock stay exact
	# and one player's sell never removes the other player's carried item.
	var start_wallet := WorldShop.starting_wallet(cfg)
	rules.life.shop_stock = 2
	rules.shop.set_wallet("ann", start_wallet)
	rules.shop.set_wallet("bob", start_wallet)
	rules.trade.set_inventory("ann", [])
	rules.trade.set_inventory("bob", [])
	(rules.party["items"] as Array).clear()
	if rules.life.shop_stock != 2:
		_fail("the two-player ledger did not start with two stock")
	var ann_buy: Dictionary = rules.handle("ann", "buy", {"item": item}, 0)
	var bob_buy: Dictionary = rules.handle("bob", "buy", {"item": item}, 0)
	if String(ann_buy.get("ignored", "")) != "" or String(bob_buy.get("ignored", "")) != "":
		_fail("the two-player buys were refused")
	if rules.life.shop_stock != 0 or rules.trade.count_item("ann", item) != 1 or rules.trade.count_item("bob", item) != 1:
		_fail("the two-player buys lost or duplicated an item")
	if not (rules.party["items"] as Array).has(item):
		_fail("the two-player buys lost the carried party item")
	var ann_sell: Dictionary = rules.handle("ann", "sell", {"item": item}, 0)
	if String(ann_sell.get("ignored", "")) != "":
		_fail("ann's two-player sell was refused: " + str(ann_sell.get("ignored", "")))
	if rules.life.shop_stock != 1 or rules.trade.count_item("ann", item) != 0 or rules.trade.count_item("bob", item) != 1:
		_fail("ann's sell lost or duplicated an item")
	if not (rules.party["items"] as Array).has(item):
		_fail("ann's sell removed bob's carried party item")
	var bob_sell: Dictionary = rules.handle("bob", "sell", {"item": item}, 0)
	if String(bob_sell.get("ignored", "")) != "":
		_fail("bob's two-player sell was refused: " + str(bob_sell.get("ignored", "")))
	if rules.life.shop_stock != 2 or rules.trade.count_item("bob", item) != 0:
		_fail("bob's sell lost or duplicated an item")
	if (rules.party["items"] as Array).has(item):
		_fail("the last sold carried item stayed in the party items")
	if rules.shop.wallet_of("ann") != start_wallet - buy + sell or rules.shop.wallet_of("bob") != start_wallet - buy + sell:
		_fail("the two-player ledger gave a wrong wallet amount")
	if rules.shop.wallet_of("ann") < 0 or rules.shop.wallet_of("bob") < 0 or rules.life.shop_stock < 0:
		_fail("the two-player ledger went negative")
	store.clear()


func _test_shop_hardening_config_and_validation() -> void:
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://world/shop.json"))
	if typeof(raw) != TYPE_DICTIONARY:
		_fail("shop.json did not parse for the validation test")
		return
	var data: Dictionary = raw
	if not String(data.get("note", "")).begins_with("PLACEHOLDER:"):
		_fail("shop.json is not marked with a PLACEHOLDER note")
	if typeof(data.get("currency_name", null)) != TYPE_STRING or String(data.get("currency_name", "")).is_empty():
		_fail("shop.json has no string currency_name")
	var rules = _rules()
	var item_defs := Rules.load_items()
	var valid: Dictionary = rules.shop_config
	if not WorldShop.validate(valid, item_defs).is_empty():
		_fail("the server did not accept shop.json: " + str(WorldShop.validate(valid, item_defs)))
	var bad_cases: Array = []
	var bad: Dictionary = valid.duplicate(true)
	bad["note"] = "not marked"
	bad_cases.append(["non-placeholder note", bad])
	bad = valid.duplicate(true)
	bad.erase("note")
	bad_cases.append(["missing note", bad])
	for bad_currency: Variant in ["", "   ", 7, null, ["Coin"]]:
		bad = valid.duplicate(true)
		bad["currency_name"] = bad_currency
		bad_cases.append(["bad currency", bad])
	bad = valid.duplicate(true)
	bad.erase("currency_name")
	bad_cases.append(["missing currency", bad])
	for bad_wallet: Variant in [-1, 1.5, "12", null, true]:
		bad = valid.duplicate(true)
		bad["starting_wallet"] = bad_wallet
		bad_cases.append(["bad starting wallet", bad])
	bad = valid.duplicate(true)
	bad.erase("starting_wallet")
	bad_cases.append(["missing starting wallet", bad])
	bad = valid.duplicate(true)
	bad.erase("items")
	bad_cases.append(["missing items", bad])
	bad = valid.duplicate(true)
	bad["items"] = {}
	bad_cases.append(["empty items", bad])
	bad = valid.duplicate(true)
	(bad["items"] as Dictionary).erase("item-might")
	bad_cases.append(["missing item price", bad])
	bad = valid.duplicate(true)
	(bad["items"] as Dictionary)["item-nope"] = {"buy": 1, "sell": 1}
	bad_cases.append(["unknown item price", bad])
	bad = valid.duplicate(true)
	(bad["items"] as Dictionary)["item-might"] = []
	bad_cases.append(["bad item row", bad])
	for side: String in ["buy", "sell"]:
		for bad_price: Variant in [-1, 1.5, "5", null, true]:
			bad = valid.duplicate(true)
			var row: Dictionary = ((bad["items"] as Dictionary)["item-might"] as Dictionary).duplicate(true)
			row[side] = bad_price
			(bad["items"] as Dictionary)["item-might"] = row
			bad_cases.append(["bad " + side + " price", bad])
		bad = valid.duplicate(true)
		var missing_row: Dictionary = ((bad["items"] as Dictionary)["item-might"] as Dictionary).duplicate(true)
		missing_row.erase(side)
		(bad["items"] as Dictionary)["item-might"] = missing_row
		bad_cases.append(["missing " + side + " price", bad])
	for raw_case: Variant in bad_cases:
		var entry: Array = raw_case
		if WorldShop.validate(entry[1], item_defs).is_empty():
			_fail("shop config validation accepted " + String(entry[0]))
	# A tuned config file changes currency and prices with no code edit.
	var tmp := "user://shop_harden_" + str(Time.get_ticks_usec()) + ".json"
	var tuned := {
		"note": "PLACEHOLDER: tuned shop config for the test",
		"currency_name": "Tuned Shell",
		"starting_wallet": 9,
		"items": {
			"item-might": {"buy": 2, "sell": 1},
			"item-wits": {"buy": 3, "sell": 1},
			"item-rest": {"buy": 1, "sell": 1},
		},
	}
	var handle := FileAccess.open(tmp, FileAccess.WRITE)
	if handle == null:
		_fail("the test could not write a temporary shop config")
		return
	handle.store_string(JSON.stringify(tuned))
	handle.close()
	var custom = WorldRules.new()
	custom.shop_config_path = tmp
	if not custom.start(CHAPTER):
		_fail("a tuned shop config did not start: " + str(custom.errors))
	else:
		custom.join("ann", 1)
		custom.players["ann"]["x"] = WorldLife.SHOP_TILE.x
		custom.players["ann"]["y"] = WorldLife.SHOP_TILE.y
		custom.life.shop_stock = 2
		var custom_view: Dictionary = custom.view("ann")
		var custom_shop: Dictionary = custom_view.get("shop", {})
		if int(custom_view.get("wallet", -1)) != 9 or String(custom_shop.get("currency", "")) != "Tuned Shell":
			_fail("the server did not use the tuned currency and starting wallet from the config")
		var custom_rows_text := String(custom_shop.get("text", ""))
		if custom_rows_text.find("item-might: buy 2, sell 1.") < 0 or custom_rows_text.find("Tuned Shell") < 0:
			_fail("the shop view did not show the tuned currency and prices: " + custom_rows_text)
		var custom_buy: Dictionary = custom.handle("ann", "buy", {"item": "item-might"}, 0)
		if String(custom_buy.get("ignored", "")) != "" or custom.shop.wallet_of("ann") != 7:
			_fail("the tuned buy price was not taken from the config")
		var custom_sell: Dictionary = custom.handle("ann", "sell", {"item": "item-might"}, 0)
		if String(custom_sell.get("ignored", "")) != "" or custom.shop.wallet_of("ann") != 8:
			_fail("the tuned sell price was not paid from the config")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp))
	# A missing or invalid shop config stops the server start.
	var bad_tmp := "user://shop_bad_" + str(Time.get_ticks_usec()) + ".json"
	var bad_handle := FileAccess.open(bad_tmp, FileAccess.WRITE)
	if bad_handle == null:
		_fail("the test could not write a temporary bad shop config")
		return
	var bad_config: Dictionary = valid.duplicate(true)
	bad_config["note"] = "not a placeholder"
	bad_handle.store_string(JSON.stringify(bad_config))
	bad_handle.close()
	var bad_rules = WorldRules.new()
	bad_rules.shop_config_path = bad_tmp
	if bad_rules.start(CHAPTER):
		_fail("the server started with an invalid shop config")
	var found_shop_error := false
	for raw_error: Variant in bad_rules.errors:
		if String(raw_error).find("shop config") >= 0:
			found_shop_error = true
	if not found_shop_error:
		_fail("a bad shop config start did not report a shop config error: " + str(bad_rules.errors))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(bad_tmp))


func _shop_restock_longest_seconds(table: Dictionary, config: Dictionary) -> int:
	var longest := 0
	for raw_id: Variant in WorldShop.item_ids(config):
		var row: Dictionary = WorldShop.restock_row(table, String(raw_id))
		longest = maxi(longest, int(row.get("seconds", 0)))
	return longest


func _shop_row(facts: Dictionary, item_id: String) -> Dictionary:
	for raw_row: Variant in facts.get("rows", []):
		if (
			typeof(raw_row) == TYPE_DICTIONARY
			and String((raw_row as Dictionary).get("item", "")) == item_id
		):
			return raw_row
	return {}


func _test_shop_restock_on_read_and_clock() -> void:
	var rules = _shop_test_rules()
	var table: Dictionary = rules.restock_config
	if table.is_empty():
		_fail("the server loaded no shop restock table")
		return
	if not WorldShop.validate_restock(table, rules.shop_config, Rules.load_items()).is_empty():
		_fail("the server did not accept the shop restock table")
	if WorldShop.validate_restock({}, rules.shop_config, Rules.load_items()).is_empty():
		_fail("an empty shop restock table was accepted")
	var bad: Dictionary = table.duplicate(true)
	bad["note"] = "not a placeholder"
	if WorldShop.validate_restock(bad, rules.shop_config, Rules.load_items()).is_empty():
		_fail("a restock table with a non-placeholder note was accepted")
	var bad_row: Dictionary = table.duplicate(true)
	(bad_row["items"] as Dictionary)["item-might"] = {"units": 0, "seconds": 60}
	if WorldShop.validate_restock(bad_row, rules.shop_config, Rules.load_items()).is_empty():
		_fail("a restock table with zero units was accepted")
	var max_stock := WorldShop.restock_max(table)
	var rows: Array = []
	var longest := 0
	for raw_id: Variant in WorldShop.item_ids(rules.shop_config):
		var row: Dictionary = WorldShop.restock_row(table, String(raw_id))
		if row.is_empty():
			_fail("the shop restock table has no row for " + String(raw_id))
			return
		rows.append(row)
		longest = maxi(longest, int(row.get("seconds", 0)))
	rules.life.shop_stock = 1
	var clock := [2000.0]
	rules.shop_clock = func() -> float: return float(clock[0])
	rules.handle("ann", "shop", {}, 0)
	if rules.life.shop_stock != 1:
		_fail("the first shop read restocked without elapsed time")
	clock[0] = 2001.0
	rules.handle("ann", "shop", {}, 0)
	if rules.life.shop_stock != 1:
		_fail("a shop read before the restock time changed stock")
	clock[0] = 2000.0 + float(longest)
	var expected := 1
	for raw_row: Variant in rows:
		var row: Dictionary = raw_row
		var steps := int(floor(float(longest) / float(int(row.get("seconds", 1)))))
		expected += steps * int(row.get("units", 0))
	expected = mini(max_stock, expected)
	var second: Dictionary = rules.handle("ann", "shop", {}, 0)
	if String(second.get("ignored", "")) != "":
		_fail("the restocked shop read was refused: " + str(second.get("ignored", "")))
	if rules.life.shop_stock != expected:
		_fail(
			"shop stock did not come back after the restock time: "
			+ str(rules.life.shop_stock)
			+ " expected "
			+ str(expected)
		)
	if not bool(second.get("changed", false)):
		_fail("a shop read that restocked did not report a change")
	var again: Dictionary = rules.handle("ann", "shop", {}, 0)
	if bool(again.get("changed", false)) or rules.life.shop_stock != expected:
		_fail("a second shop read at the same clock restocked again")


func _test_shop_restock_caps_at_table_max() -> void:
	var rules = _shop_test_rules()
	var table: Dictionary = rules.restock_config
	var cap := WorldShop.restock_max(table)
	if cap <= 1:
		_fail("the shop restock table cap is too low for the cap test: " + str(cap))
		return
	var longest := _shop_restock_longest_seconds(table, rules.shop_config)
	rules.life.shop_stock = cap - 1
	var clock := [3000.0]
	rules.shop_clock = func() -> float: return float(clock[0])
	rules.handle("ann", "shop", {}, 0)
	clock[0] = 3000.0 + float(longest) * 5.0
	rules.handle("ann", "shop", {}, 0)
	if rules.life.shop_stock != cap:
		_fail("restock did not reach the table max: " + str(rules.life.shop_stock))
		return
	clock[0] += float(longest) * 5.0
	var capped: Dictionary = rules.handle("ann", "shop", {}, 0)
	if rules.life.shop_stock != cap:
		_fail("restock went past the table max: " + str(rules.life.shop_stock))
	if bool(capped.get("changed", false)):
		_fail("a restock at the table max reported a change")


func _test_shop_restock_saves_only_on_change() -> void:
	var made := _grant_temp_store()
	var store = made["store"]
	var rules = _shop_test_rules(store)
	var state_path: String = store.root.path_join(WorldShop.STATE_NAME)
	var global_state := ProjectSettings.globalize_path(state_path)
	var table: Dictionary = rules.restock_config
	var longest := _shop_restock_longest_seconds(table, rules.shop_config)
	rules.life.shop_stock = 1
	var clock := [4000.0]
	rules.shop_clock = func() -> float: return float(clock[0])
	rules.handle("ann", "shop", {}, 0)
	if FileAccess.file_exists(state_path):
		_fail("a shop read with no elapsed restock wrote the shop state file")
	clock[0] = 4001.0
	rules.handle("ann", "shop", {}, 0)
	if FileAccess.file_exists(state_path):
		_fail("a shop read before the restock time wrote the shop state file")
	clock[0] = 4000.0 + float(longest)
	rules.handle("ann", "shop", {}, 0)
	var restocked: int = rules.life.shop_stock
	if restocked <= 1:
		_fail("the restock write test did not restock: " + str(restocked))
	if not FileAccess.file_exists(state_path):
		_fail("the shop state file was not written after a restock")
	else:
		var saved: Dictionary = store.read_json(state_path)
		if int(saved.get("shop_stock", -1)) != restocked:
			_fail("the shop state file did not hold the restocked amount: " + str(saved))
	DirAccess.remove_absolute(global_state)
	var quiet: Dictionary = rules.handle("ann", "shop", {}, 0)
	if bool(quiet.get("changed", false)) or FileAccess.file_exists(state_path):
		_fail("a shop read at the same clock wrote the shop state file again")
	store.clear()


func _test_shop_restock_buy_save_reload() -> void:
	var made := _grant_temp_store()
	var store = made["store"]
	var rules = _shop_test_rules(store)
	var table: Dictionary = rules.restock_config
	var longest := _shop_restock_longest_seconds(table, rules.shop_config)
	rules.life.shop_stock = 1
	var clock := [5000.0]
	rules.shop_clock = func() -> float: return float(clock[0])
	rules.handle("ann", "shop", {}, 0)
	clock[0] = 5000.0 + float(longest)
	rules.handle("ann", "shop", {}, 0)
	var restocked: int = rules.life.shop_stock
	if restocked <= 1:
		_fail("the buy save reload test did not restock: " + str(restocked))
		store.clear()
		return
	rules.trade.set_inventory("ann", [])
	(rules.party["items"] as Array).clear()
	var item := "item-might"
	if rules.shop.wallet_of("ann") < WorldShop.buy_price(rules.shop_config, item):
		rules.shop.set_wallet("ann", WorldShop.buy_price(rules.shop_config, item) + 10)
	var bought: Dictionary = rules.handle("ann", "buy", {"item": item}, 0)
	if String(bought.get("ignored", "")) != "":
		_fail("the restocked buy was refused: " + str(bought.get("ignored", "")))
	var after_buy := restocked - 1
	if rules.life.shop_stock != after_buy:
		_fail("the restocked buy left a wrong stock: " + str(rules.life.shop_stock))
	rules.save_all()
	var reloaded = WorldRules.new()
	reloaded.store = store
	if not reloaded.start(CHAPTER):
		_fail("the server did not reload the restocked shop state: " + str(reloaded.errors))
	elif reloaded.life.shop_stock != after_buy:
		_fail(
			"the reloaded shop did not keep the restocked amount: "
			+ str(reloaded.life.shop_stock)
			+ " expected "
			+ str(after_buy)
		)
	store.clear()


func _test_shop_restock_refusal_lines() -> void:
	var made := _grant_temp_store()
	var store = made["store"]
	var rules = _shop_test_rules(store)
	var cfg: Dictionary = rules.shop_config
	var item := "item-might"
	var price := WorldShop.buy_price(cfg, item)
	rules.trade.set_inventory("ann", [])
	(rules.party["items"] as Array).clear()
	rules.life.shop_stock = 1
	rules.shop.set_wallet("ann", 999)
	_shop_assert_refusal(
		rules,
		store,
		"ann",
		"buy",
		{"item": item, "count": 2},
		WorldShop.only_stock_line(1),
		"buy more than the shop has"
	)
	if WorldShop.only_stock_line(1) != "the shop has only 1 of that":
		_fail("the only-stock refusal line is wrong: " + WorldShop.only_stock_line(1))
	rules.life.shop_stock = 4
	rules.shop.set_wallet("ann", price * 2 - 1)
	_shop_assert_refusal(
		rules,
		store,
		"ann",
		"buy",
		{"item": item, "count": 2},
		WorldShop.NOT_ENOUGH_MONEY_LINE,
		"buy with less coin than the total"
	)
	rules.shop.set_wallet("ann", price * 2)
	rules.trade.set_inventory("ann", [])
	(rules.party["items"] as Array).clear()
	_shop_assert_refusal(
		rules,
		store,
		"ann",
		"sell",
		{"item": item},
		WorldShop.NO_ITEM_LINE,
		"sell an item the player does not carry"
	)
	store.clear()

func _test_shop_restock_edge_cap() -> void:
	var rules = _shop_test_rules()
	var table: Dictionary = rules.restock_config
	var cap := WorldShop.restock_max(table)
	rules.life.shop_stock = cap
	var clock := [6000.0]
	rules.shop_clock = func() -> float: return float(clock[0])
	rules.handle("ann", "shop", {}, 0)
	clock[0] = 6000.0 + float(_shop_restock_longest_seconds(table, rules.shop_config)) * 3.0
	var capped: Dictionary = rules.handle("ann", "shop", {}, 0)
	if rules.life.shop_stock != cap:
		_fail("restock at the table cap changed stock: " + str(rules.life.shop_stock))
	if bool(capped.get("changed", false)):
		_fail("restock at the table cap reported a change")
	var deliver: Dictionary = capped.get("deliver", {})
	if not deliver.is_empty():
		_fail("restock at the table cap announced a refill: " + str(deliver))
	if not (capped.get("event_log", []) as Array).is_empty():
		_fail("restock at the table cap wrote a server log line: " + str(capped.get("event_log", [])))


func _test_shop_restock_edge_periods() -> void:
	var rules = _shop_test_rules()
	var table: Dictionary = rules.restock_config
	var cfg: Dictionary = rules.shop_config
	var cap := WorldShop.restock_max(table)
	var shortest_id := ""
	var shortest_units := 0
	var shortest_seconds := 0
	var second_seconds := 0
	for raw_id: Variant in WorldShop.item_ids(cfg):
		var item_id := String(raw_id)
		var row: Dictionary = WorldShop.restock_row(table, item_id)
		var seconds := int(row.get("seconds", 0))
		if seconds <= 0:
			continue
		if shortest_seconds == 0 or seconds < shortest_seconds:
			second_seconds = shortest_seconds
			shortest_seconds = seconds
			shortest_id = item_id
			shortest_units = int(row.get("units", 0))
		elif second_seconds == 0 or seconds < second_seconds:
			second_seconds = seconds
	if shortest_id.is_empty() or second_seconds <= shortest_seconds:
		_fail("the restock table does not have two different item periods")
		return
	var expected_at := func(elapsed: int) -> int:
		var total := 0
		for raw_id: Variant in WorldShop.item_ids(cfg):
			var row: Dictionary = WorldShop.restock_row(table, String(raw_id))
			var seconds := int(row.get("seconds", 1))
			var units := int(row.get("units", 0))
			total += int(floor(float(elapsed) / float(seconds))) * units
		return mini(cap, total)
	rules.life.shop_stock = 0
	var clock := [7000.0]
	rules.shop_clock = func() -> float: return float(clock[0])
	rules.handle("ann", "shop", {}, 0)
	clock[0] = 7000.0 + float(shortest_seconds)
	var first: Dictionary = rules.handle("ann", "shop", {}, 0)
	if rules.life.shop_stock != expected_at.call(shortest_seconds):
		_fail("the first item did not refill at its own period: " + str(rules.life.shop_stock))
	var first_logs: Array = first.get("event_log", [])
	var first_line := WorldShop.restock_line(shortest_id, shortest_units)
	if first_logs != [first_line]:
		_fail("the early item refill did not announce alone: " + str(first_logs))
	clock[0] = 7000.0 + float(second_seconds) - 1.0
	var before_second: Dictionary = rules.handle("ann", "shop", {}, 0)
	if rules.life.shop_stock != expected_at.call(shortest_seconds):
		_fail("the early item pulled the other item forward: " + str(rules.life.shop_stock))
	if bool(before_second.get("changed", false)):
		_fail("the shop refilled before the second item period")
	clock[0] = 7000.0 + float(second_seconds)
	rules.handle("ann", "shop", {}, 0)
	if rules.life.shop_stock != expected_at.call(second_seconds):
		_fail(
			"the second item did not refill at its own period: "
			+ str(rules.life.shop_stock)
			+ " expected "
			+ str(expected_at.call(second_seconds))
		)


func _test_shop_restock_edge_backwards_clock() -> void:
	var rules = _shop_test_rules()
	var table: Dictionary = rules.restock_config
	var shortest := 0
	for raw_id: Variant in WorldShop.item_ids(rules.shop_config):
		var row: Dictionary = WorldShop.restock_row(table, String(raw_id))
		var seconds := int(row.get("seconds", 0))
		if seconds > 0 and (shortest == 0 or seconds < shortest):
			shortest = seconds
	rules.life.shop_stock = 0
	var clock := [8000.0]
	rules.shop_clock = func() -> float: return float(clock[0])
	rules.handle("ann", "shop", {}, 0)
	clock[0] = 500.0
	var back: Dictionary = rules.handle("ann", "shop", {}, 0)
	if rules.life.shop_stock != 0:
		_fail("a backwards clock jump handed out stock: " + str(rules.life.shop_stock))
	if bool(back.get("changed", false)):
		_fail("a backwards clock jump reported a restock")
	if not (back.get("event_log", []) as Array).is_empty():
		_fail("a backwards clock jump announced a refill: " + str(back.get("event_log", [])))
	clock[0] = 7999.0
	rules.handle("ann", "shop", {}, 0)
	if rules.life.shop_stock != 0:
		_fail("retracing the clock after a backwards jump handed out stock early: " + str(rules.life.shop_stock))
	clock[0] = 8000.0
	rules.handle("ann", "shop", {}, 0)
	if rules.life.shop_stock != 0:
		_fail("the last known good restock time was lost: " + str(rules.life.shop_stock))
	clock[0] = 8000.0 + float(shortest)
	rules.handle("ann", "shop", {}, 0)
	if rules.life.shop_stock <= 0:
		_fail("the shop did not refill at the last known good time: " + str(rules.life.shop_stock))


func _test_shop_restock_edge_half_state_restart() -> void:
	var made := _grant_temp_store()
	var store = made["store"]
	var rules = _shop_test_rules(store)
	rules.life.shop_stock = 4
	rules.save_all()
	rules.life.shop_stock = 5
	rules.save_all()
	var state_path: String = store.root.path_join(WorldShop.STATE_NAME)
	var global_state := ProjectSettings.globalize_path(state_path)
	var broken := FileAccess.open(global_state, FileAccess.WRITE)
	if broken == null:
		_fail("the test could not write a half shop state file")
		store.clear()
		return
	broken.store_string("{\"shop_stock\": ")
	broken.close()
	var again = WorldRules.new()
	again.store = store
	if not again.start(CHAPTER):
		_fail("a half-written shop state file stopped the restart: " + str(again.errors))
	else:
		if again.life.shop_stock != 4:
			_fail("a half-written shop state did not load the last good backup: " + str(again.life.shop_stock))
		if again.life.shop_stock < 0 or again.life.shop_stock > WorldShop.restock_max(again.restock_config):
			_fail("a half-written shop state loaded outside the table bounds: " + str(again.life.shop_stock))
		again.join("ann", 1)
		again.players["ann"]["x"] = WorldLife.SHOP_TILE.x
		again.players["ann"]["y"] = WorldLife.SHOP_TILE.y
		var clock := [9000.0]
		again.shop_clock = func() -> float: return float(clock[0])
		again.handle("ann", "shop", {}, 0)
		if again.life.shop_stock != 4:
			_fail("the first shop read after restart doubled or changed stock: " + str(again.life.shop_stock))
	# A half-written file with no usable backup recovers to the start stock.
	var backup_path := ProjectSettings.globalize_path(state_path + ".bak")
	if FileAccess.file_exists(backup_path):
		DirAccess.remove_absolute(backup_path)
	broken = FileAccess.open(global_state, FileAccess.WRITE)
	if broken != null:
		broken.store_string("{\"shop_stock\": ")
		broken.close()
	var fresh = WorldRules.new()
	fresh.store = store
	if not fresh.start(CHAPTER):
		_fail("a half-written shop state with no backup stopped the restart: " + str(fresh.errors))
	elif fresh.life.shop_stock != WorldLife.START_STOCK:
		_fail("a half-written shop state with no backup loaded the wrong stock: " + str(fresh.life.shop_stock))
	store.clear()


func _test_shop_restock_edge_buy_restock_tick() -> void:
	var rules = _shop_test_rules()
	var table: Dictionary = rules.restock_config
	var cap := WorldShop.restock_max(table)
	var longest := _shop_restock_longest_seconds(table, rules.shop_config)
	var item := String(WorldShop.item_ids(rules.shop_config)[0])
	rules.life.shop_stock = cap - 1
	var clock := [10000.0]
	rules.shop_clock = func() -> float: return float(clock[0])
	rules.handle("ann", "shop", {}, 0)
	rules.shop.set_wallet("ann", 9999)
	rules.shop.set_wallet("bob", 9999)
	rules.trade.set_inventory("ann", [])
	rules.trade.set_inventory("bob", [])
	(rules.party["items"] as Array).clear()
	clock[0] = 10000.0 + float(longest) * 5.0
	var first: Dictionary = rules.handle("ann", "buy", {"item": item, "count": 2}, 0)
	if String(first.get("ignored", "")) != "":
		_fail("the restock-tick buy was refused: " + str(first.get("ignored", "")))
	if rules.life.shop_stock != cap - 2:
		_fail("a buy in the restock tick left a wrong stock: " + str(rules.life.shop_stock))
	if rules.life.shop_stock < 0 or rules.life.shop_stock > cap:
		_fail("the restock-tick stock left its bounds: " + str(rules.life.shop_stock))
	var second: Dictionary = rules.handle("bob", "buy", {"item": item, "count": cap - 2}, 0)
	if String(second.get("ignored", "")) != "" or rules.life.shop_stock != 0:
		_fail("the second restock-tick buy oversold stock: " + str(rules.life.shop_stock))
	var last_refusal: Dictionary = rules.handle("ann", "buy", {"item": item, "count": 1}, 0)
	if String(last_refusal.get("ignored", "")) != WorldShop.NO_STOCK_LINE:
		_fail("a buy at zero stock got a wrong refusal: " + str(last_refusal.get("ignored", "")))
	if rules.life.shop_stock != 0 or rules.life.shop_stock < 0 or rules.life.shop_stock > cap:
		_fail("a buy at zero stock went out of bounds: " + str(rules.life.shop_stock))
	var sold: Dictionary = rules.handle("bob", "sell", {"item": item, "count": cap - 2}, 0)
	if String(sold.get("ignored", "")) != "":
		_fail("the restock-tick sell was refused: " + str(sold.get("ignored", "")))
	if rules.life.shop_stock < 0 or rules.life.shop_stock > cap:
		_fail("the restock-tick sell went out of bounds: " + str(rules.life.shop_stock))


func _test_shop_restock_edge_zero_coin_no_stock() -> void:
	var made := _grant_temp_store()
	var store = made["store"]
	var rules = _shop_test_rules(store)
	var item := String(WorldShop.item_ids(rules.shop_config)[0])
	rules.life.shop_stock = 0
	rules.shop.set_wallet("ann", 0)
	rules.trade.set_inventory("ann", [])
	(rules.party["items"] as Array).clear()
	var before := _shop_snapshot(rules, "ann")
	var grants_before := _grant_lines(store).size()
	var clock := [12000.0]
	rules.shop_clock = func() -> float: return float(clock[0])
	var refused: Dictionary = rules.handle("ann", "buy", {"item": item}, 0)
	if String(refused.get("ignored", "")) != WorldShop.NO_STOCK_LINE:
		_fail("a zero-coin buy of an out-of-stock item got a wrong refusal: " + str(refused.get("ignored", "")))
	if _shop_snapshot(rules, "ann") != before:
		_fail("a zero-coin out-of-stock buy changed wallet, items or stock")
	if _grant_lines(store).size() != grants_before:
		_fail("a zero-coin out-of-stock buy wrote a grant line")
	store.clear()


func _test_shop_restock_announces_near_only() -> void:
	var rules = _shop_test_rules()
	var table: Dictionary = rules.restock_config
	var shortest_id := ""
	var shortest_units := 0
	var shortest_seconds := 0
	for raw_id: Variant in WorldShop.item_ids(rules.shop_config):
		var item_id := String(raw_id)
		var row: Dictionary = WorldShop.restock_row(table, item_id)
		var seconds := int(row.get("seconds", 0))
		if seconds > 0 and (shortest_seconds == 0 or seconds < shortest_seconds):
			shortest_seconds = seconds
			shortest_id = item_id
			shortest_units = int(row.get("units", 0))
	rules.join("far", 3)
	rules.players["far"]["x"] = 1
	rules.players["far"]["y"] = 25
	rules.life.shop_stock = 0
	var clock := [13000.0]
	rules.shop_clock = func() -> float: return float(clock[0])
	rules.handle("ann", "shop", {}, 0)
	clock[0] = 13000.0 + float(shortest_seconds)
	var answer: Dictionary = rules.handle("ann", "shop", {}, 0)
	var line := WorldShop.restock_line(shortest_id, shortest_units)
	var deliver: Dictionary = answer.get("deliver", {})
	if not deliver.has("ann") or not deliver.has("bob"):
		_fail("a nearby shop player did not get the restock announcement: " + str(deliver))
	if deliver.has("far"):
		_fail("a far player got the restock announcement: " + str(deliver))
	for who: String in ["ann", "bob"]:
		if not deliver.has(who):
			continue
		var body: Dictionary = deliver[who]
		var events: Array = body.get("events", [])
		if events.size() != 1:
			_fail("a nearby player did not get one restock say event: " + str(events))
			continue
		var event: Dictionary = events[0]
		if String(event.get("type", "")) != "say" or String(event.get("from", "")) != WorldEvents.ANNOUNCE_FROM:
			_fail("the restock line is not a world say event: " + str(event))
		if String(event.get("text", "")) != line:
			_fail("the restock line text is wrong: " + str(event))
	var logs: Array = answer.get("event_log", [])
	if logs != [line]:
		_fail("the restock server log line is wrong: " + str(logs))
	if line.length() > 80 or line.find("\n") >= 0:
		_fail("the restock announcement line is not short and plain: " + line)
	var repeat: Dictionary = rules.handle("ann", "shop", {}, 0)
	if not (repeat.get("deliver", {}) as Dictionary).is_empty():
		_fail("the restock announcement repeated without a refill: " + str(repeat.get("deliver", {})))
	if not (repeat.get("event_log", []) as Array).is_empty():
		_fail("the restock server log line repeated without a refill: " + str(repeat.get("event_log", [])))


func _test_shop_restock_view_clock_drift() -> void:
	var rules = _shop_test_rules()
	var table: Dictionary = rules.restock_config.duplicate(true)
	var low_cap := 3
	table["max_stock"] = low_cap
	rules.restock_config = table
	rules.life.shop_stock = low_cap - 1
	var first_view: Dictionary = rules.view("ann")
	if int(first_view.get("shop", {}).get("max_stock", -1)) != low_cap:
		_fail("the shop view max_stock did not come from the restock table: " + str(first_view.get("shop", {})))
	if int(first_view.get("shop", {}).get("stock", -1)) != low_cap - 1:
		_fail("the shop view stock did not come from the live stock: " + str(first_view.get("shop", {})))
	var clock := [14000.0]
	rules.shop_clock = func() -> float: return float(clock[0])
	rules.handle("ann", "shop", {}, 0)
	clock[0] = 14000.0 + float(_shop_restock_longest_seconds(table, rules.shop_config)) * 5.0
	rules.handle("ann", "shop", {}, 0)
	var after_view: Dictionary = rules.view("ann")
	var after_shop: Dictionary = after_view.get("shop", {})
	var cap := WorldShop.restock_max(table)
	if int(after_shop.get("max_stock", -1)) != cap:
		_fail("the refill and shop view cap disagree: " + str(after_shop))
	if int(after_shop.get("stock", -1)) != rules.life.shop_stock or rules.life.shop_stock != cap:
		_fail("the refill and shop view stock disagree: " + str(after_shop) + " live " + str(rules.life.shop_stock))
	if rules.life.shop_stock < 0 or rules.life.shop_stock > cap:
		_fail("the refill and shop view cap left stock outside bounds: " + str(rules.life.shop_stock))
	for raw_row: Variant in first_view.get("shop", {}).get("rows", []):
		var row: Dictionary = raw_row
		var expected_wait := int(
			WorldShop.restock_row(table, String(row.get("item", ""))).get("seconds", -1)
		)
		if int(row.get("restock_in", -1)) != expected_wait:
			_fail("the shop view restock wait did not come from the restock table: " + str(row))
	for raw_row: Variant in after_shop.get("rows", []):
		var row: Dictionary = raw_row
		if int(row.get("restock_in", -1)) != 0:
			_fail("the shop view restock wait at the cap was not zero: " + str(row))


func _test_shop_restock_wait_at_cap() -> void:
	var rules = _shop_test_rules()
	var table: Dictionary = rules.restock_config
	var cap := WorldShop.restock_max(table)
	if cap <= 0:
		_fail("the restock wait cap test has no usable cap")
		return
	rules.life.shop_stock = cap
	var clock := [15000.0]
	rules.shop_clock = func() -> float: return float(clock[0])
	rules.handle("ann", "shop", {}, 0)
	var facts: Dictionary = rules.view("ann").get("shop", {})
	var rows: Array = facts.get("rows", [])
	if rows.is_empty():
		_fail("the restock wait cap test saw no shop rows")
		return
	for raw_row: Variant in rows:
		var row: Dictionary = raw_row
		var item_id := String(row.get("item", ""))
		if int(row.get("restock_in", -1)) != 0:
			_fail("an item at the cap showed a restock wait for " + item_id + ": " + str(row))
		var wait_line := item_id + ": at cap."
		if String(row.get("restock_line", "")) != wait_line:
			_fail("an item at the cap showed a wrong wait line for " + item_id + ": " + str(row))
		if not (facts.get("lines", []) as Array).has(wait_line):
			_fail("the at-cap wait line is missing from shop lines: " + wait_line)
		if String(facts.get("text", "")).find(wait_line) < 0:
			_fail("the at-cap wait line is missing from shop text: " + wait_line)
	clock[0] += 60.0
	rules.handle("ann", "shop", {}, 0)
	for raw_row: Variant in rules.view("ann").get("shop", {}).get("rows", []):
		var row: Dictionary = raw_row
		if int(row.get("restock_in", -1)) != 0:
			_fail("an item at the cap gained a wait after the clock moved: " + str(row))


func _test_shop_restock_wait_below_cap() -> void:
	var rules = _shop_test_rules()
	var table: Dictionary = rules.restock_config
	var cap := WorldShop.restock_max(table)
	var item_id := ""
	var seconds := 0
	for raw_id: Variant in WorldShop.item_ids(rules.shop_config):
		var candidate := String(raw_id)
		var row: Dictionary = WorldShop.restock_row(table, candidate)
		var value := int(row.get("seconds", 0))
		if value > 0 and int(row.get("units", 0)) > 0:
			item_id = candidate
			seconds = value
			break
	if item_id.is_empty() or seconds < 2 or cap < 2:
		_fail("the restock wait test has no usable item row")
		return
	rules.life.shop_stock = maxi(1, cap - 3)
	var clock := [16000.0]
	rules.shop_clock = func() -> float: return float(clock[0])
	rules.handle("ann", "shop", {}, 0)
	var facts: Dictionary = rules.view("ann").get("shop", {})
	var row := _shop_row(facts, item_id)
	if int(row.get("restock_in", -1)) != seconds:
		_fail(
			"an item below the cap did not show the table seconds: "
			+ str(row)
			+ " expected "
			+ str(seconds)
		)
	var start_line := item_id + ": back in " + str(seconds) + " s."
	if String(row.get("restock_line", "")) != start_line:
		_fail("the restock wait line is wrong: " + str(row))
	if not (facts.get("lines", []) as Array).has(start_line):
		_fail("the restock wait line is missing from shop lines: " + start_line)
	if String(facts.get("text", "")).find(start_line) < 0:
		_fail("the restock wait line is missing from shop text: " + start_line)
	var elapsed := mini(5, seconds - 1)
	clock[0] += float(elapsed)
	var later_row := _shop_row(rules.view("ann").get("shop", {}), item_id)
	var expected := int(ceil(float(seconds - elapsed)))
	if int(later_row.get("restock_in", -1)) != expected:
		_fail(
			"the restock wait did not count down from the same clock: "
			+ str(later_row)
			+ " expected "
			+ str(expected)
		)
	clock[0] = 16000.0 + float(seconds)
	var refilled: Dictionary = rules.handle("ann", "shop", {}, 0)
	var after_row := _shop_row(refilled.get("view", {}).get("shop", {}), item_id)
	if int(after_row.get("restock_in", -1)) != seconds:
		_fail("the restock wait did not reset to the table seconds after a refill: " + str(after_row))


func _test_shop_restock_wait_without_row() -> void:
	var rules = _shop_test_rules()
	var table: Dictionary = rules.restock_config.duplicate(true)
	var cap := WorldShop.restock_max(table)
	var missing := ""
	var rows_raw: Variant = table.get("items", {})
	if typeof(rows_raw) == TYPE_DICTIONARY:
		for raw_id: Variant in WorldShop.item_ids(rules.shop_config):
			if (rows_raw as Dictionary).has(raw_id):
				missing = String(raw_id)
				(rows_raw as Dictionary).erase(missing)
				break
	if missing.is_empty() or cap < 2:
		_fail("the restock wait no-row test has no row to remove")
		return
	rules.restock_config = table
	rules.life.shop_stock = maxi(1, cap - 2)
	var clock := [17000.0]
	rules.shop_clock = func() -> float: return float(clock[0])
	rules.handle("ann", "shop", {}, 0)
	var facts: Dictionary = rules.view("ann").get("shop", {})
	var row := _shop_row(facts, missing)
	if row.is_empty():
		_fail("the shop view lost the row for an item with no restock row: " + missing)
		return
	if int(row.get("restock_in", -1)) != 0:
		_fail("an item with no restock row showed a wait: " + str(row))
	var wait_line := missing + ": full."
	if String(row.get("restock_line", "")) != wait_line:
		_fail("an item with no restock row showed a wrong wait line: " + str(row))
	if not (facts.get("lines", []) as Array).has(wait_line):
		_fail("the no-row wait line is missing from shop lines: " + wait_line)
	if String(facts.get("text", "")).find(wait_line) < 0:
		_fail("the no-row wait line is missing from shop text: " + wait_line)
	for raw_row: Variant in facts.get("rows", []):
		var other: Dictionary = raw_row
		if String(other.get("item", "")) == missing:
			continue
		if int(other.get("restock_in", 0)) <= 0:
			_fail("removing one restock row removed another item's wait: " + str(other))


func _grant_temp_store() -> Dictionary:
	var dir := "user://grant_check_" + str(Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(dir)
	return {"dir": dir, "store": StoreScript.new(dir)}


func _grant_lines(store) -> Array:
	var path: String = store.root.path_join(StoreScript.GRANT_NAME)
	if not FileAccess.file_exists(path):
		return []
	var out: Array = []
	for line: String in FileAccess.get_file_as_string(path).split("\n", false):
		if not line.strip_edges().is_empty():
			out.append(line)
	return out


func _grant_new(store, before: int) -> Array:
	var all := _grant_lines(store)
	var out: Array = []
	var index := before
	while index < all.size():
		out.append(all[index])
		index += 1
	return out


func _grant_has(lines: Array, name: String, reason: String, needle := "") -> bool:
	for raw: Variant in lines:
		var line := String(raw)
		if line.find("grant " + name + ":") < 0:
			continue
		if line.find("reason: " + reason) < 0:
			continue
		if needle.is_empty() or line.find(needle) >= 0:
			return true
	return false


func _win_creature_fight(rules, name: String) -> bool:
	var guard := 0
	while guard < 40:
		guard += 1
		var now: Dictionary = rules.view(name).get("fight", {})
		if now.is_empty():
			return false
		if bool(now.get("finished", false)):
			return String(now.get("result", {}).get("winner", "")) == "left"
		var tell := String(now.get("tells", {}).get("right", ""))
		var pick := "table:m1"
		if tell.contains("gives ground"):
			pick = "table:m2"
		elif tell.contains("presses"):
			pick = "table:m3"
		var played: Dictionary = rules.handle(name, "fight_move", {"id": pick}, 0)
		if String(played.get("ignored", "")) != "":
			return false
	return false


func _test_discoveries_config_rewards_and_placeholders() -> void:
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://progress/discoveries.json"))
	if typeof(raw) != TYPE_DICTIONARY:
		_fail("discoveries.json did not parse")
		return
	var config: Dictionary = raw
	if not String(config.get("note", "")).begins_with("PLACEHOLDER:"):
		_fail("discoveries.json does not mark its names and numbers as placeholders")
	for key: String in ["first_seen_reward", "first_win_reward", "reward_cap"]:
		if not config.has(key) or int(config.get(key, -1)) < 0:
			_fail("discoveries.json has no plain " + key)
	var reward_skill := String(config.get("reward_skill", ""))
	if Progress.entry_of(reward_skill, Progress.load_config()).is_empty():
		_fail("discoveries.json reward_skill is not a fight skill: " + reward_skill)
	var rules = _rules()
	var config_errors: Array = Discoveries.validate(rules.discoveries_config, rules.progress_config)
	if not config_errors.is_empty():
		_fail("the server did not accept the discoveries.json values: " + str(config_errors))
	for key: String in ["first_seen_reward", "first_win_reward", "reward_cap"]:
		if int(rules.discoveries_config.get(key, -1)) != int(config.get(key, -2)):
			_fail("the server did not read " + key + " from discoveries.json")
	if String(rules.discoveries_config.get("reward_skill", "")) != reward_skill:
		_fail("the server did not read reward_skill from discoveries.json")
	var first_seen := int(config.get("first_seen_reward", -1))
	var first_win := int(config.get("first_win_reward", -1))
	if first_seen <= 0 or first_win <= 0:
		_fail("the placeholder discovery rewards should be positive for the tests: " + str(config))
	var cap_value := int(config.get("reward_cap", 0))
	# The default json numbers are the ones the first meet and first win use.
	var default_rules = _wild_creature_rules()
	var default_start: Dictionary = default_rules.handle("ann", "fight_creature", {}, 0)
	if String(default_start.get("ignored", "")) != "":
		_fail("the default discoveries fight did not start: " + str(default_start.get("ignored", "")))
	else:
		var default_role := String(default_rules.players["ann"].get("role", ""))
		var default_char := RpgMethod.character(default_rules.party, default_role)
		var default_state := Discoveries.state_of(default_char)
		var kind_id := String((default_rules.creatures.creatures[0] as Dictionary).get("kind", ""))
		var seen_row: Dictionary = default_state.get(kind_id, {})
		if not bool(seen_row.get("seen", false)):
			_fail("the first real encounter did not record seen: " + str(default_state))
		var expected_seen := maxi(0, first_seen)
		if cap_value > 0:
			expected_seen = mini(expected_seen, cap_value)
		if int(seen_row.get("reward", 0)) != expected_seen or Discoveries.rewarded_total(default_char) != expected_seen:
			_fail("the first meet reward did not use the discoveries.json number: " + str(default_state))
		_win_creature_fight(default_rules, "ann")
		var win_state := Discoveries.state_of(default_char)
		if not bool(win_state.get(kind_id, {}).get("beaten", false)):
			_fail("the first win did not record beaten: " + str(win_state))
		var expected_total := expected_seen + maxi(0, first_win)
		if cap_value > 0:
			expected_total = mini(expected_total, cap_value)
		if Discoveries.rewarded_total(default_char) != expected_total:
			_fail("the first win reward did not use the discoveries.json number or cap: " + str(win_state))
	# Tuned numbers from the config replace the json values with no code change.
	var tuned = _wild_creature_rules()
	tuned.discoveries_config = {
		"note": "PLACEHOLDER: tuned discoveries for the test",
		"reward_skill": "guarding",
		"first_seen_reward": 3,
		"first_win_reward": 2,
		"reward_cap": 4,
	}
	var tuned_start: Dictionary = tuned.handle("ann", "fight_creature", {}, 0)
	if String(tuned_start.get("ignored", "")) != "":
		_fail("the tuned discoveries fight did not start: " + str(tuned_start.get("ignored", "")))
		return
	var tuned_role := String(tuned.players["ann"].get("role", ""))
	var tuned_char := RpgMethod.character(tuned.party, tuned_role)
	var tuned_kind := String((tuned.creatures.creatures[0] as Dictionary).get("kind", ""))
	var tuned_seen: Dictionary = Discoveries.state_of(tuned_char).get(tuned_kind, {})
	if int(tuned_seen.get("reward", 0)) != 3:
		_fail("the tuned first meet reward was not read from the config: " + str(tuned_seen))
	var expected_holder := {}
	Progress.award(expected_holder, "guarding", 3, tuned.progress_config)
	if (
		Progress.level_of(tuned_char, "guarding", tuned.progress_config) != Progress.level_of(expected_holder, "guarding", tuned.progress_config)
		or Progress.experience_of(tuned_char, "guarding", tuned.progress_config) != Progress.experience_of(expected_holder, "guarding", tuned.progress_config)
	):
		_fail("the tuned discovery reward did not go through the existing fight skill path: " + str(Progress.skills_of(tuned_char, tuned.progress_config)))
	_win_creature_fight(tuned, "ann")
	var tuned_state: Dictionary = Discoveries.state_of(tuned_char).get(tuned_kind, {})
	if int(tuned_state.get("reward", 0)) != 4 or Discoveries.rewarded_total(tuned_char) != 4:
		_fail("the tuned first win reward did not respect first_win_reward and reward_cap: " + str(tuned_state))
	var capped_holder := {}
	Progress.award(capped_holder, "guarding", 4, tuned.progress_config)
	if (
		Progress.level_of(tuned_char, "guarding", tuned.progress_config) != Progress.level_of(capped_holder, "guarding", tuned.progress_config)
		or Progress.experience_of(tuned_char, "guarding", tuned.progress_config) != Progress.experience_of(capped_holder, "guarding", tuned.progress_config)
	):
		_fail("the capped discovery reward did not go through the existing fight skill path: " + str(Progress.skills_of(tuned_char, tuned.progress_config)))


func _test_discoveries_record_view_and_isolation() -> void:
	var made := _grant_temp_store()
	var store = made["store"]
	var rules = _rules()
	rules.store = store
	rules.fixed_fight_seed = 7
	rules.now_time = 1000.0
	rules.join("ann", 1)
	rules.join("bob", 2)
	var kinds: Array = rules.creatures.plain_kinds()
	if kinds.size() != 2:
		_fail("the discoveries test did not load two wild creature kinds")
	var town_before := _grant_lines(store).size()
	var town_cmd: Dictionary = rules.handle("ann", "discoveries", {}, 0)
	if String(town_cmd.get("ignored", "")) != "" or bool(town_cmd.get("changed", true)):
		_fail("the discoveries command in town was not a plain read answer: " + str(town_cmd.get("ignored", "")))
	var town_facts: Dictionary = town_cmd.get("view", {}).get("discoveries", {})
	if (town_facts.get("rows", []) as Array).size() != 0:
		_fail("a new character had a discovered kind in town: " + str(town_facts))
	var town_lines: Array = town_facts.get("lines", [])
	if town_lines.size() != 1 or not String(town_lines[0]).begins_with(WorldDiscoveries.UNKNOWN_PREFIX):
		_fail("the town discoveries command did not print one line for what is still unknown: " + str(town_lines))
	for entry: Dictionary in kinds:
		if not String(town_lines[0]).contains(String(entry.get("name", ""))):
			_fail("the unknown discoveries line misses a creature kind: " + str(town_lines))
	if String(town_cmd.get("view", {}).get("line", "")) != String(town_facts.get("text", "")):
		_fail("the discoveries command line does not match the plain view fields")
	if _grant_lines(store).size() != town_before:
		_fail("reading discoveries wrote a grant line")
	var town_fight: Dictionary = rules.handle("ann", "fight_creature", {}, 0)
	if String(town_fight.get("ignored", "")) != WorldRules.NO_CREATURE_LINE:
		_fail("the town discoveries refusal test was not refused: " + str(town_fight.get("ignored", "")))
	var ann_role := String(rules.players["ann"].get("role", ""))
	var bob_role := String(rules.players["bob"].get("role", ""))
	var ann_char := RpgMethod.character(rules.party, ann_role)
	var bob_char := RpgMethod.character(rules.party, bob_role)
	if not Discoveries.state_of(ann_char).is_empty() or not Discoveries.state_of(bob_char).is_empty():
		_fail("a refused encounter recorded a discovery")
	var direct: Dictionary = rules.handle("ann", "set_discoveries", {"wild creature 1": true}, 0)
	if String(direct.get("ignored", "")) != Fight.SERVER_OWNS:
		_fail("a direct discovery set was not refused: " + str(direct.get("ignored", "")))
	if not Discoveries.state_of(ann_char).is_empty():
		_fail("a refused direct discovery set changed the character")
	var sent: Array = []
	var client = ClientScene.instantiate()
	client.address = ""
	root.add_child(client)
	client.link = func(message: Dictionary) -> void: sent.append(message.duplicate(true))
	client.submit_command("discoveries")
	if sent.is_empty() or String(sent[sent.size() - 1].get("action", "")) != "discoveries" or not (sent[sent.size() - 1].get("payload", {}) as Dictionary).is_empty():
		_fail("the plain command discoveries did not send discoveries with an empty payload: " + str(sent))
	client.submit_command("discoveries extra")
	if client.last_refusal != "Use discoveries.":
		_fail("the client accepted an argument on discoveries: " + client.last_refusal)
	client.queue_free()
	var first: Dictionary = rules.creatures.creatures[0]
	var spawn := Vector2i(int(first.get("x", 0)), int(first.get("y", 0)))
	var kind_id := String(first.get("kind", ""))
	var spot := _open_adjacent_to_spawn(rules, spawn)
	if spot.x < 0:
		_fail("the discoveries test found no tile next to the first creature")
		store.clear()
		return
	for who: String in ["ann", "bob"]:
		rules.players[who]["map"] = WorldRules.WILD_MAP
		rules.players[who]["x"] = spot.x
		rules.players[who]["y"] = spot.y
		rules.players[who]["path"] = []
		_rules_hold_town_safe(rules, who)
	var before := _grant_lines(store).size()
	var started: Dictionary = rules.handle("ann", "fight_creature", {}, 0)
	if String(started.get("ignored", "")) != "" or String(rules.players["ann"].get("fight_id", "")) == "":
		_fail("the discoveries creature fight did not start: " + str(started.get("ignored", "")))
		store.clear()
		return
	var seen_state := Discoveries.state_of(ann_char)
	if not bool(seen_state.get(kind_id, {}).get("seen", false)) or bool(seen_state.get(kind_id, {}).get("beaten", true)):
		_fail("the first meet did not record seen only: " + str(seen_state))
	if not Discoveries.state_of(bob_char).is_empty():
		_fail("one character's discovery was shared with another player: " + str(Discoveries.state_of(bob_char)))
	var seen_total := Discoveries.rewarded_total(ann_char)
	if seen_total <= 0:
		_fail("the first meet gave no reward: " + str(seen_state))
	var new_lines := _grant_new(store, before)
	if new_lines.size() != 2:
		_fail("the first meet did not write one discovery line and one reward line: " + str(new_lines))
	if not _grant_has(new_lines, "ann", "creature discovery", "discovery " + kind_id + " seen"):
		_fail("the first meet grant line has wrong name, change or reason: " + str(new_lines))
	for raw_line: Variant in new_lines:
		if String(raw_line).find("grant bob:") >= 0:
			_fail("the first meet wrote a grant line for another player: " + String(raw_line))
	var blocked: Dictionary = rules.handle("ann", "discoveries", {}, 0)
	if String(blocked.get("ignored", "")) != WorldSkills.FIGHT_PICK_LINE:
		_fail("a fight pick round did not refuse discoveries like skills: " + str(blocked.get("ignored", "")))
	var ann_facts: Dictionary = rules.handle("ann", "discoveries", {}, 0).get("view", {}).get("discoveries", {})
	var bob_facts: Dictionary = rules.handle("bob", "discoveries", {}, 0).get("view", {}).get("discoveries", {})
	if (ann_facts.get("rows", []) as Array).size() != 1 or not String(ann_facts.get("text", "")).contains(String(first.get("name", ""))):
		_fail("the discovering player does not see its own discovered kind: " + str(ann_facts))
	if (bob_facts.get("rows", []) as Array).size() != 0 or String(bob_facts.get("text", "")) == String(ann_facts.get("text", "")):
		_fail("another player saw someone else's discovery: " + str(bob_facts))
	if JSON.stringify(rules.view("bob").get("discoveries", {})).find(kind_id) >= 0:
		_fail("the other player's view carries the discovered kind id")
	rules.handle("ann", "fight_leave", {}, 0)
	var reward_before_repeat := Discoveries.rewarded_total(ann_char)
	var state_before_repeat := JSON.stringify(Discoveries.state_of(ann_char))
	before = _grant_lines(store).size()
	var again: Dictionary = rules.handle("ann", "fight_creature", {}, 0)
	if String(again.get("ignored", "")) != "":
		_fail("the repeated encounter did not start: " + str(again.get("ignored", "")))
	if not _grant_new(store, before).is_empty():
		_fail("a repeated meet of an already seen kind wrote a grant line: " + str(_grant_new(store, before)))
	if Discoveries.rewarded_total(ann_char) != reward_before_repeat or JSON.stringify(Discoveries.state_of(ann_char)) != state_before_repeat:
		_fail("a repeated meet of an already seen kind recorded or rewarded again")
	if not _win_creature_fight(rules, "ann"):
		_fail("the discoveries test could not win the first creature fight")
	else:
		var won_state := Discoveries.state_of(ann_char)
		if not bool(won_state.get(kind_id, {}).get("beaten", false)):
			_fail("the first win did not record beaten: " + str(won_state))
		var won_total := Discoveries.rewarded_total(ann_char)
		var want_win := Discoveries.first_win_reward(rules.discoveries_config)
		if int((won_state.get(kind_id, {}) as Dictionary).get("reward", 0)) - int((seen_state.get(kind_id, {}) as Dictionary).get("reward", 0)) != want_win or won_total <= seen_total:
			_fail("the first win did not give the first win reward once: " + str(won_state))
		var win_lines := _grant_new(store, before)
		if not _grant_has(win_lines, "ann", "creature discovery", "discovery " + kind_id + " beaten"):
			_fail("the first win grant log has no beaten discovery line: " + str(win_lines))
		if not _grant_has(win_lines, "ann", "creature drop", "creature drop"):
			_fail("the first win grant log lost its creature drop line: " + str(win_lines))
		var won_facts: Dictionary = rules.handle("ann", "discoveries", {}, 0).get("view", {}).get("discoveries", {})
		var won_text := String(won_facts.get("text", ""))
		if won_text.find("met and beaten") < 0 or not won_text.contains(WorldDiscoveries.UNKNOWN_PREFIX):
			_fail("the discoveries command after a win has no beaten line or unknown line: " + won_text)
		rules.handle("ann", "fight_close", {}, 0)
		rules.advance_world(float(first.get("respawn_seconds", 0.0)) + 0.5)
		rules.party["health"][ann_role] = int(rules._full_health("ann"))
		var total_before_second := Discoveries.rewarded_total(ann_char)
		var state_before_second := JSON.stringify(Discoveries.state_of(ann_char))
		before = _grant_lines(store).size()
		var second_start: Dictionary = rules.handle("ann", "fight_creature", {}, 0)
		if String(second_start.get("ignored", "")) != "":
			_fail("the second creature fight did not start after respawn: " + str(second_start.get("ignored", "")))
		if not _grant_new(store, before).is_empty():
			_fail("a second meet after a win wrote a grant line: " + str(_grant_new(store, before)))
		if _win_creature_fight(rules, "ann"):
			var second_lines := _grant_new(store, before)
			if _grant_has(second_lines, "ann", "creature discovery", ""):
				_fail("a second win of the same kind wrote a discovery grant line: " + str(second_lines))
			if Discoveries.rewarded_total(ann_char) != total_before_second or JSON.stringify(Discoveries.state_of(ann_char)) != state_before_second:
				_fail("a second win of the same kind recorded or rewarded again: " + str(Discoveries.state_of(ann_char)))
		else:
			_fail("the discoveries test could not win the second fight")
		rules.handle("ann", "fight_close", {}, 0)
	rules.advance_world(float(first.get("respawn_seconds", 0.0)) + 0.5)
	var ann_total_before_bob := Discoveries.rewarded_total(ann_char)
	var bob_start: Dictionary = rules.handle("bob", "fight_creature", {}, 0)
	if String(bob_start.get("ignored", "")) != "":
		_fail("the other character could not start its own creature fight: " + str(bob_start.get("ignored", "")))
	else:
		if not bool(Discoveries.state_of(bob_char).get(kind_id, {}).get("seen", false)):
			_fail("the other character did not record its own first meet: " + str(Discoveries.state_of(bob_char)))
		if Discoveries.rewarded_total(bob_char) <= 0:
			_fail("the other character got no own discovery reward")
		if Discoveries.rewarded_total(ann_char) != ann_total_before_bob:
			_fail("another character's discovery changed ann's reward total")
		var bob_facts_view: Dictionary = rules.view("bob").get("discoveries", {})
		var bob_rows: Array = bob_facts_view.get("rows", [])
		if bob_rows.size() != 1:
			_fail("the other character's own view did not show its own discovery: " + str(bob_rows))
		rules.handle("bob", "fight_leave", {}, 0)
	var wild_cmd: Dictionary = rules.handle("bob", "discoveries", {}, 0)
	if String(wild_cmd.get("ignored", "")) != "" or String(wild_cmd.get("view", {}).get("line", "")) != String(wild_cmd.get("view", {}).get("discoveries", {}).get("text", "")):
		_fail("the discoveries command did not work on wild: " + str(wild_cmd.get("ignored", "")))
	store.clear()


func _test_grant_log_records_grants_only() -> void:
	var made := _grant_temp_store()
	var store = made["store"]
	var rules = _rules()
	rules.store = store
	rules.now_time = 1000.0
	rules.join("ann", 1)
	rules.join("bob", 2)
	var start_lines := _grant_lines(store)
	if start_lines.size() != 2:
		_fail("a new character start did not write one grant line each: " + str(start_lines))
	if not _grant_has(start_lines, "ann", "join", "position town"):
		_fail("the start grant line is missing name, position or reason: " + str(start_lines))
	for raw: Variant in start_lines:
		var line := String(raw)
		if not line.substr(0, 4).is_valid_int() or line.find(" grant ") < 0:
			_fail("a grant line has no time or plain style: " + line)
	var ann_role := String(rules.players["ann"].get("role", ""))
	# A rest start with no health change writes nothing; one tick writes one line.
	rules.players["ann"]["map"] = WorldRules.TOWN_MAP
	rules.players["ann"]["x"] = WorldRest.REST_TILE.x
	rules.players["ann"]["y"] = WorldRest.REST_TILE.y
	rules.players["ann"]["path"] = []
	rules.party["health"][ann_role] = 5
	var before := _grant_lines(store).size()
	var rest_start: Dictionary = rules.handle("ann", "rest", {}, 1)
	if String(rest_start.get("ignored", "")) != "":
		_fail("rest at the rest spot was refused: " + str(rest_start.get("ignored", "")))
	if _grant_lines(store).size() != before:
		_fail("starting rest with no health change wrote a grant line")
	rules.advance_rest(2.0)
	var new_lines := _grant_new(store, before)
	if new_lines.size() != 1:
		_fail("a rest tick did not write exactly one grant line: " + str(new_lines))
	elif not _grant_has(new_lines, "ann", "rest tick", "health 5 to 7 (+2)"):
		_fail("the rest tick grant line has wrong name, amount or reason: " + str(new_lines))
	if int(rules.party["health"].get(ann_role, 0)) != 7:
		_fail("the rest tick did not still restore health: " + str(rules.party["health"]))
	before = _grant_lines(store).size()
	rules.advance_rest(0.0)
	if _grant_lines(store).size() != before:
		_fail("a rest tick with no change wrote a grant line")
	# One work act writes one skill line; a repeat and a refused act write none.
	rules.players["ann"]["x"] = WorldWork.WORK_TILE.x
	rules.players["ann"]["y"] = WorldWork.WORK_TILE.y
	rules.players["ann"]["work"] = {}
	rules.now_time = 1000.0
	before = _grant_lines(store).size()
	var worked: Dictionary = rules.handle("ann", "work", {}, 2)
	if String(worked.get("ignored", "")) != "":
		_fail("work at the work spot was refused: " + str(worked.get("ignored", "")))
	new_lines = _grant_new(store, before)
	if new_lines.size() != 1 or not _grant_has(new_lines, "ann", "work", "skill repair uses +1"):
		_fail("a work act did not write exactly one skill grant line: " + str(new_lines))
	var uses := RpgSkills.uses_of(rules.party["characters"][ann_role], "repair")
	if uses != 1:
		_fail("the work skill use did not behave the same: " + str(uses))
	before = _grant_lines(store).size()
	var repeat: Dictionary = rules.handle("ann", "work", {}, 2)
	if String(repeat.get("ignored", "")) != "repeat":
		_fail("a repeated work message was not ignored: " + str(repeat.get("ignored", "")))
	if _grant_lines(store).size() != before:
		_fail("a repeated work message wrote a grant line")
	var too_soon: Dictionary = rules.handle("ann", "work", {}, 3)
	if String(too_soon.get("ignored", "")) != WorldWork.TOO_SOON_LINE:
		_fail("working again before the wait was not refused: " + str(too_soon.get("ignored", "")))
	if _grant_lines(store).size() != before:
		_fail("a refused work act wrote a grant line")
	rules.players["ann"]["x"] = 0
	rules.players["ann"]["y"] = 0
	rules.now_time = 2000.0
	var away: Dictionary = rules.handle("ann", "work", {}, 4)
	if String(away.get("ignored", "")) != WorldWork.NO_WORK_LINE:
		_fail("work away from the spot was not refused: " + str(away.get("ignored", "")))
	if _grant_lines(store).size() != before:
		_fail("a refused work away from the spot wrote a grant line")
	# A bank deposit writes one line for both sides; refused acts write none.
	rules.players["ann"]["x"] = WorldBank.BANK_TILE.x
	rules.players["ann"]["y"] = WorldBank.BANK_TILE.y
	rules.trade.set_inventory("ann", ["item-might"])
	rules.party["items"] = []
	rules.bank.set_bank("ann", [])
	before = _grant_lines(store).size()
	var deposited: Dictionary = rules.handle("ann", "bank_deposit", {"item": "item-might"}, 5)
	if String(deposited.get("ignored", "")) != "":
		_fail("bank deposit was refused: " + str(deposited.get("ignored", "")))
	new_lines = _grant_new(store, before)
	if (
		new_lines.size() != 1
		or not _grant_has(new_lines, "ann", "bank", "inventory item-might -1")
		or not _grant_has(new_lines, "ann", "bank", "bank item-might +1")
	):
		_fail("a bank deposit did not write one correct grant line: " + str(new_lines))
	if rules.trade.inventory_of("ann") != [] or rules.bank.bank_of("ann") != ["item-might"]:
		_fail("a bank deposit did not behave the same")
	before = _grant_lines(store).size()
	var no_item: Dictionary = rules.handle("ann", "bank_deposit", {"item": "item-might"}, 6)
	if String(no_item.get("ignored", "")) != WorldBank.NO_ITEM_LINE:
		_fail("an empty bank deposit was not refused: " + str(no_item.get("ignored", "")))
	var no_bank_item: Dictionary = rules.handle("ann", "bank_withdraw", {"item": "item-rest"}, 7)
	if String(no_bank_item.get("ignored", "")) != WorldBank.BANK_NO_ITEM_LINE:
		_fail("a missing bank withdraw was not refused: " + str(no_bank_item.get("ignored", "")))
	if _grant_lines(store).size() != before:
		_fail("a refused bank act wrote a grant line")
	# A real server step writes one position line; a blocked walk writes none.
	var town_map = rules._map_of(WorldRules.TOWN_MAP)
	var here := Vector2i(16, 14)
	var next := Vector2i(-1, -1)
	var grant_blocked: Dictionary = rules._blocked_tiles(WorldRules.TOWN_MAP, "ann")
	for offset: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var tile := here + offset
		if town_map != null and town_map.walkable(tile.x, tile.y) and not grant_blocked.has(tile):
			next = tile
			break
	if next.x >= 0:
		rules.players["ann"]["x"] = here.x
		rules.players["ann"]["y"] = here.y
		rules.players["ann"]["path"] = []
		rules.players["ann"]["safe"] = {"map": WorldRules.TOWN_MAP, "x": here.x, "y": here.y}
		before = _grant_lines(store).size()
		var walk_out: Dictionary = rules.handle(
			"ann", "walk", {"to": {"x": next.x, "y": next.y}}, 8
		)
		if String(walk_out.get("ignored", "")) != "":
			_fail("a walk to an open tile was refused: " + str(walk_out.get("ignored", "")))
		if _grant_lines(store).size() != before:
			_fail("planning a walk wrote a grant line before the position changed")
		rules.step()
		new_lines = _grant_new(store, before)
		if (
			new_lines.size() != 1
			or not _grant_has(
				new_lines,
				"ann",
				"walk",
				"position town 16,14 to town " + str(next.x) + "," + str(next.y)
			)
		):
			_fail("a server walk step did not write one position grant line: " + str(new_lines))
		var blocked := Vector2i(-1, -1)
		var mh := int(town_map.height)
		var mw := int(town_map.width)
		for ty: int in mh:
			for tx: int in mw:
				if blocked.x < 0 and not town_map.walkable(tx, ty):
					blocked = Vector2i(tx, ty)
		if blocked.x >= 0:
			before = _grant_lines(store).size()
			var blocked_walk: Dictionary = rules.handle(
				"ann", "walk", {"to": {"x": blocked.x, "y": blocked.y}}, 9
			)
			if String(blocked_walk.get("ignored", "")) != "that tile is blocked":
				_fail("a walk to a blocked tile was not refused")
			if _grant_lines(store).size() != before:
				_fail("a refused walk wrote a grant line")
	else:
		_fail("no walkable neighbour was found for the grant walk test")
	# A completed trade writes one line per character; earlier steps write none.
	rules.trade.set_inventory("ann", ["item-might"])
	rules.trade.set_inventory("bob", ["item-wits"])
	rules.players["ann"]["map"] = WorldRules.TOWN_MAP
	rules.players["ann"]["x"] = 16
	rules.players["ann"]["y"] = 14
	rules.players["bob"]["map"] = WorldRules.TOWN_MAP
	rules.players["bob"]["x"] = 17
	rules.players["bob"]["y"] = 14
	rules.players["ann"]["path"] = []
	rules.players["bob"]["path"] = []
	before = _grant_lines(store).size()
	var offer: Dictionary = rules.handle(
		"ann", "trade_offer", {"target": "bob", "items": ["item-might"]}, 10
	)
	if String(offer.get("ignored", "")) != "":
		_fail("the trade offer for the grant test was refused: " + str(offer.get("ignored", "")))
	var change: Dictionary = rules.handle(
		"bob", "trade_change", {"items": ["item-wits"]}, 1
	)
	if String(change.get("ignored", "")) != "":
		_fail("the trade change for the grant test was refused: " + str(change.get("ignored", "")))
	var accept_a: Dictionary = rules.handle("ann", "trade_accept", {"accept": true}, 11)
	if String(accept_a.get("ignored", "")) != "":
		_fail(
			"the first trade accept for the grant test was refused: "
			+ str(accept_a.get("ignored", ""))
		)
	if _grant_lines(store).size() != before:
		_fail("a trade offer, change or first accept moved items or wrote a grant line")
	var accept_b: Dictionary = rules.handle("bob", "trade_accept", {"accept": true}, 2)
	if String(accept_b.get("ignored", "")) != "":
		_fail(
			"the second trade accept for the grant test was refused: "
			+ str(accept_b.get("ignored", ""))
		)
	new_lines = _grant_new(store, before)
	if new_lines.size() != 2:
		_fail("a completed trade did not write one grant line per character: " + str(new_lines))
	if (
		not _grant_has(new_lines, "ann", "trade", "inventory item-might -1")
		or not _grant_has(new_lines, "ann", "trade", "inventory item-wits +1")
		or not _grant_has(new_lines, "bob", "trade", "inventory item-wits -1")
		or not _grant_has(new_lines, "bob", "trade", "inventory item-might +1")
	):
		_fail("the trade grant lines have wrong changes or reason: " + str(new_lines))
	if rules.trade.inventory_of("ann") != ["item-wits"]:
		_fail("the grant test trade gave ann the wrong items: " + str(rules.trade.inventory_of("ann")))
	if rules.trade.inventory_of("bob") != ["item-might"]:
		_fail("the grant test trade gave bob the wrong items: " + str(rules.trade.inventory_of("bob")))
	before = _grant_lines(store).size()
	var refused_trade: Dictionary = rules.handle("ann", "trade_accept", {"accept": true}, 12)
	if String(refused_trade.get("ignored", "")) != WorldTrade.NOT_OPEN_LINE:
		_fail("an accept with no trade open was not refused: " + str(refused_trade.get("ignored", "")))
	if _grant_lines(store).size() != before:
		_fail("a refused trade act wrote a grant line")
	# A chapter choice writes one line for the actor with the beat, item and skill.
	rules.party["items"] = []
	rules.party["experience"] = 0
	rules.party["total_experience"] = 0
	rules.trade.set_inventory("ann", [])
	rules.bank.set_bank("ann", [])
	rules.beat_id = "beat-02"
	rules.check = {}
	rules.finished = false
	rules.advanced_beat = ""
	rules.players["ann"]["acted"] = ""
	var role_ids: Array = rules.party.get("roles", [])
	var turn_index := role_ids.find(ann_role)
	if turn_index >= 0:
		rules.party["turn"] = turn_index
	before = _grant_lines(store).size()
	var chosen: Dictionary = rules.handle("ann", "choose", {"index": 0}, 20)
	if String(chosen.get("ignored", "")) != "":
		_fail("the chapter choice for the grant test was refused: " + str(chosen.get("ignored", "")))
	new_lines = _grant_new(store, before)
	if new_lines.size() != 1:
		_fail("a chapter choice did not write exactly one grant line: " + str(new_lines))
	if (
		not _grant_has(new_lines, "ann", "chapter choice", "chapter beat beat-02 to beat-03")
		or not _grant_has(new_lines, "ann", "chapter choice", "inventory item-might +1")
		or not _grant_has(new_lines, "ann", "chapter choice", "skill fight hand to hand uses +1")
	):
		_fail("the chapter choice grant line is missing change, amount or reason: " + str(new_lines))
	before = _grant_lines(store).size()
	var repeated_choice: Dictionary = rules.handle("ann", "choose", {"index": 0}, 20)
	if String(repeated_choice.get("ignored", "")) != "repeat":
		_fail("a repeated chapter choice was not ignored: " + str(repeated_choice.get("ignored", "")))
	var refused_choice: Dictionary = rules.handle("ann", "choose", {"index": 0}, 21)
	if String(refused_choice.get("ignored", "")) == "":
		_fail("a refused chapter choice was accepted")
	if _grant_lines(store).size() != before:
		_fail("a repeated or refused chapter choice wrote a grant line")
	# A creature win writes one fight line and one drop line; a loss writes one return line.
	var win_rules = _wild_creature_rules()
	win_rules.store = store
	var first: Dictionary = win_rules.creatures.creatures[0]
	var spawn := Vector2i(int(first.get("x", 0)), int(first.get("y", 0)))
	before = _grant_lines(store).size()
	var started: Dictionary = win_rules.handle("ann", "fight_creature", {"target": "creature"}, 0)
	if String(started.get("ignored", "")) != "" or String(win_rules.players["ann"].get("fight_id", "")) == "":
		_fail("the creature win grant fight did not start: " + str(started.get("ignored", "")))
		return
	var meet_lines := _grant_new(store, before)
	if meet_lines.size() != 2 or not _grant_has(meet_lines, "ann", "creature discovery", "discovery wild creature 1 seen"):
		_fail("a first creature meet did not write discovery and reward grant lines: " + str(meet_lines))
	var before_move := _grant_lines(store).size()
	var fake_move: Dictionary = win_rules.handle("ann", "fight_move", {"id": "table:m1", "percent": 99}, 0)
	if String(fake_move.get("ignored", "")) != Fight.SERVER_OWNS:
		_fail("a fake creature move number was not refused")
	if _grant_lines(store).size() != before_move:
		_fail("a refused creature fight move wrote a grant line")
	var guard := 0
	while guard < 40:
		guard += 1
		var now: Dictionary = win_rules.view("ann").get("fight", {})
		if now.is_empty() or bool(now.get("finished", false)):
			break
		var tell := String(now.get("tells", {}).get("right", ""))
		var pick := "table:m1"
		if tell.contains("gives ground"):
			pick = "table:m2"
		elif tell.contains("presses"):
			pick = "table:m3"
		var played: Dictionary = win_rules.handle("ann", "fight_move", {"id": pick}, 0)
		if String(played.get("ignored", "")) != "":
			_fail("a creature round for the grant test was refused: " + str(played.get("ignored", "")))
			break
	var won: Dictionary = win_rules.view("ann").get("fight", {})
	if not bool(won.get("finished", false)) or String(won.get("result", {}).get("winner", "")) != "left":
		_fail("the creature grant fight did not end in a win: " + str(won.get("result", {})))
		return
	new_lines = _grant_new(store, before_move)
	if new_lines.size() != 3:
		_fail("a first creature win did not write discovery, drop and fight lines: " + str(new_lines))
	if not _grant_has(new_lines, "ann", "creature discovery", "discovery wild creature 1 beaten"):
		_fail("the creature win grant lines have no first win discovery line: " + str(new_lines))
	if not _grant_has(new_lines, "ann", "fight win", "skill progress"):
		_fail("the creature win grant line has no fight win skill progress: " + str(new_lines))
	if (
		not _grant_has(new_lines, "ann", "creature drop", "creature drop item-might x1 on tile")
		or win_rules.ground.count_at(spawn, "item-might", WorldRules.WILD_MAP) != 1
	):
		_fail("the creature drop grant line or drop item is wrong: " + str(new_lines))
	var loss_rules = _wild_creature_rules()
	loss_rules.store = store
	var loss_role := String(loss_rules.players["ann"].get("role", ""))
	loss_rules.party["health"][loss_role] = 1
	before = _grant_lines(store).size()
	var loss_start: Dictionary = loss_rules.handle("ann", "fight_creature", {}, 0)
	if String(loss_rules.players["ann"].get("fight_id", "")) == "":
		_fail("the creature loss grant fight did not start: " + str(loss_start.get("ignored", "")))
		return
	guard = 0
	while guard < 60:
		guard += 1
		var now_loss: Dictionary = loss_rules.view("ann").get("fight", {})
		if now_loss.is_empty() or bool(now_loss.get("finished", false)):
			break
		var lost_move: Dictionary = loss_rules.handle("ann", "fight_move", {"id": "table:m8"}, 0)
		if String(lost_move.get("ignored", "")) != "":
			_fail("a loss round for the grant test was refused: " + str(lost_move.get("ignored", "")))
			break
	var lost: Dictionary = loss_rules.view("ann").get("fight", {})
	if not bool(lost.get("finished", false)) or String(lost.get("result", {}).get("winner", "")) != "right":
		_fail("the creature loss grant fight did not end in a loss: " + str(lost.get("result", {})))
		return
	new_lines = _grant_new(store, before)
	if new_lines.size() != 3:
		_fail("a first creature loss did not write meet, reward and return grant lines: " + str(new_lines))
	if not _grant_has(new_lines, "ann", "creature discovery", "discovery wild creature 1 seen"):
		_fail("the first creature loss grant lines have no first meet discovery line: " + str(new_lines))
	if (
		not _grant_has(new_lines, "ann", "fight loss", "position wild")
		or not _grant_has(new_lines, "ann", "fight loss", "health 1 to 10")
	):
		_fail("the creature loss grant line has wrong position, health or reason: " + str(new_lines))
	if int(loss_rules.party["health"].get(loss_role, 0)) != Rules.HEALTH_MAX:
		_fail("the lost creature fight did not still restore full health")
	store.clear()


func _test_grant_log_rotation_and_privacy() -> void:
	var made := _grant_temp_store()
	var store = made["store"]
	store.grant("x".repeat(StoreScript.GRANT_MAX_BYTES))
	store.grant("after rollover")
	var path: String = store.root.path_join(StoreScript.GRANT_NAME)
	if not FileAccess.file_exists(path):
		_fail("the grant log file is missing")
	else:
		if not FileAccess.file_exists(path + ".1"):
			_fail("the grant log did not roll over at its size cap")
		else:
			var current := FileAccess.get_file_as_string(path)
			var old := FileAccess.get_file_as_string(path + ".1")
			if not current.contains("after rollover") or current.contains("xxxxxxxx"):
				_fail("the fresh grant log did not start clean after rollover")
			if not old.contains("xxxxxxxx"):
				_fail("the rolled grant log lost the old line")
		var size := FileAccess.get_file_as_bytes(path).size()
		if size > StoreScript.GRANT_MAX_BYTES:
			_fail("the grant log is over its size cap after rollover: " + str(size))
		if OS.get_name() != "Windows":
			var mode: int = FileAccess.get_unix_permissions(path)
			if mode & 63 != 0 or mode & 384 != 384:
				_fail("the grant log is not owner-only: " + str(mode))
	var rules = _rules()
	rules.store = store
	rules.join("ann", 1)
	var view: Dictionary = rules.view("ann")
	if view.has("grants") or view.has("grant_log") or view.has("grant"):
		_fail("the view exposes a grant log field")
	var text := JSON.stringify(view)
	if text.find("grant ann:") >= 0 or text.find("grants.log") >= 0:
		_fail("the view carries the grant log or its file name")
	if NetScript.PROTOCOL_VERSION != 26:
		_fail("the event view did not keep protocol 26: " + str(NetScript.PROTOCOL_VERSION))
	store.clear()


## True when the view's general schedule field holds no one-shot say event.
func _has_no_say_events(view: Dictionary) -> bool:
	var raw: Variant = view.get("events", null)
	if typeof(raw) != TYPE_DICTIONARY:
		return false
	var events: Dictionary = raw
	if events.has("type"):
		return false
	return events.has("active") and events.has("next")


func _event_ids(events: Array) -> Array:
	var out: Array = []
	for entry: Dictionary in events:
		out.append(String(entry.get("id", "")))
	return out


func _test_events_config_and_contract_drift() -> void:
	var events = WorldEvents.new()
	if not events.setup("res://world/events.json"):
		_fail("events.json did not load: " + str(events.errors))
		return
	if events.entries.size() < 5:
		_fail("events.json does not hold the five example events: " + str(events.entries.size()))
	var kinds: Dictionary = {}
	for entry: Dictionary in events.entries:
		if not String(entry.get("name", "")).begins_with("PLACEHOLDER:"):
			_fail("an event name is not a PLACEHOLDER: " + String(entry.get("id", "")))
		if not String(entry.get("description", "")).begins_with("PLACEHOLDER:"):
			_fail("an event description is not a PLACEHOLDER: " + String(entry.get("id", "")))
		for effect: Dictionary in entry.get("effects", []):
			kinds[String(effect.get("kind", ""))] = true
	for wanted: String in [
		"market_extra_hours",
		"extra_creature_spawn",
		"rest_bonus",
		"work_bonus",
		"gather_node",
	]:
		if not kinds.has(wanted):
			_fail("events.json has no effect of kind " + wanted)
	var contract_path := ProjectSettings.globalize_path("res://").path_join("../docs/network-contract.json")
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(contract_path))
	if typeof(parsed) != TYPE_DICTIONARY:
		_fail("docs/network-contract.json did not parse for the events drift check")
		return
	var contract: Dictionary = parsed
	if not contract.has("events") or typeof(contract["events"]) != TYPE_DICTIONARY:
		_fail("the network contract has no top-level events entry")
		return
	var contract_events: Dictionary = contract["events"]
	if String(contract_events.get("config", "")) != "game/world/events.json":
		_fail("the contract events config path drifted: " + String(contract_events.get("config", "")))
	if not contract.get("authority", {}).has("events"):
		_fail("the contract authority has no events owner entry")
	var fields: Dictionary = contract_events.get("fields", {})
	for field_name: String in ["view", "events.active[]", "events.next", "events.announce_before_minutes"]:
		if not fields.has(field_name):
			_fail("the contract events fields have no " + field_name)
	if int(contract.get("protocol_version", 0)) != NetScript.PROTOCOL_VERSION:
		_fail("the contract protocol version and server protocol differ")


func _test_event_active_inside_outside_and_view() -> void:
	var env = WorldEnv.new()
	env.set_time(1, 18 * 60 + 30)
	var rules = WorldRules.new()
	rules.env_override = env
	if not rules.start(CHAPTER):
		_fail("the event rules did not start: " + str(rules.errors))
		return
	rules.join("ann", 1)
	var view: Dictionary = rules.view("ann")
	var schedule: Dictionary = view.get("events", {})
	if not _has_no_say_events(view):
		_fail("the regular view events field is not the general schedule: " + str(schedule))
	var ids := _event_ids(schedule.get("active", []))
	if not ids.has("PLACEHOLDER market evening") or ids.has("PLACEHOLDER rest evening"):
		_fail("the active events inside the window are wrong: " + str(ids))
	var next: Dictionary = schedule.get("next", {})
	if String(next.get("id", "")) != "PLACEHOLDER rest evening" or int(next.get("in_minutes", -1)) != 30:
		_fail("the next event or its time is wrong: " + str(next))
	if not bool(view.get("town_life", {}).get("market_open", false)):
		_fail("the market extra hours event did not open the market at 18:30")
	var raw_view := JSON.stringify(view)
	if raw_view.find("PLACEHOLDER gather day") >= 0:
		_fail("an inactive one-off event appeared in the view")
	if String(schedule.get("next", {}).get("starts_at", "")) != "day 1, 19:00":
		_fail("the next event clock text is wrong: " + str(next))
	# Outside the window: no active event and no forced market open.
	var env_out = WorldEnv.new()
	env_out.set_time(1, 8 * 60)
	var out_rules = WorldRules.new()
	out_rules.env_override = env_out
	if not out_rules.start(CHAPTER):
		_fail("the outside-window rules did not start: " + str(out_rules.errors))
		return
	out_rules.join("ann", 1)
	var out_view: Dictionary = out_rules.view("ann")
	if not (out_view.get("events", {}).get("active", []) as Array).is_empty():
		_fail("an event was active outside its window: " + str(out_view.get("events", {})))
	if bool(out_view.get("town_life", {}).get("market_open", true)):
		_fail("the market opened at 8:00 without an active event")
	if String(out_view.get("events", {}).get("next", {}).get("id", "")) != "PLACEHOLDER mill work":
		_fail("the next event from 8:00 is wrong: " + str(out_view.get("events", {}).get("next", {})))


func _test_event_rollover_one_off_and_boundaries() -> void:
	var events = WorldEvents.new()
	if not events.setup("res://world/events.json"):
		_fail("event rollover setup failed: " + str(events.errors))
		return
	# Window boundaries: start included, end excluded.
	if not events.active_events(17 * 60 + 59).is_empty():
		_fail("an event ran before its window")
	if not _event_ids(events.active_events(18 * 60)).has("PLACEHOLDER market evening"):
		_fail("an event was not active at its start time")
	if not _event_ids(events.active_events(19 * 60 + 59)).has("PLACEHOLDER market evening"):
		_fail("an event stopped before its end time")
	if _event_ids(events.active_events(20 * 60)).has("PLACEHOLDER market evening"):
		_fail("an event ran at its end time")
	# Daily rollover: same event active on day 1 and day 2.
	var day_one := 18 * 60 + 30
	var day_two := day_one + WorldEvents.MINUTES_PER_DAY
	if not _event_ids(events.active_events(day_one)).has("PLACEHOLDER market evening"):
		_fail("the daily event was not active on day 1")
	if not _event_ids(events.active_events(day_two)).has("PLACEHOLDER market evening"):
		_fail("the daily event did not roll over to day 2")
	# Weekly rollover: day 6 weekday 6, then day 13.
	var weekly := 5 * WorldEvents.MINUTES_PER_DAY + 12 * 60 + 30
	if not _event_ids(events.active_events(weekly)).has("PLACEHOLDER wild surge"):
		_fail("the weekly event was not active on day 6")
	if _event_ids(events.active_events(weekly - WorldEvents.MINUTES_PER_DAY)).has("PLACEHOLDER wild surge"):
		_fail("the weekly event ran on day 5")
	if not _event_ids(events.active_events(weekly + 7 * WorldEvents.MINUTES_PER_DAY)).has("PLACEHOLDER wild surge"):
		_fail("the weekly event did not roll over after 7 days")
	# One-off: only on day 5, not day 6.
	var one_off := 4 * WorldEvents.MINUTES_PER_DAY + 10 * 60 + 30
	if not _event_ids(events.active_events(one_off)).has("PLACEHOLDER gather day"):
		_fail("the one-off event was not active on day 5")
	if _event_ids(events.active_events(one_off + WorldEvents.MINUTES_PER_DAY)).has("PLACEHOLDER gather day"):
		_fail("the one-off event ran again on day 6")
	if String(events.next_event(day_one).get("id", "")) != "PLACEHOLDER rest evening":
		_fail("the next event after 18:30 is wrong: " + str(events.next_event(day_one)))


func _test_event_overlapping_effects_apply() -> void:
	var env = WorldEnv.new()
	env.set_time(1, 19 * 60 + 30)
	var rules = WorldRules.new()
	rules.env_override = env
	if not rules.start(CHAPTER):
		_fail("the overlap rules did not start: " + str(rules.errors))
		return
	rules.join("ann", 1)
	var ids := _event_ids(rules.view("ann").get("events", {}).get("active", []))
	if not ids.has("PLACEHOLDER market evening") or not ids.has("PLACEHOLDER rest evening"):
		_fail("overlapping events were not both active: " + str(ids))
	if not bool(rules.view("ann").get("town_life", {}).get("market_open", false)):
		_fail("the market effect did not apply during overlapping events")
	# Rest bonus: base 1 plus event 1 gives 2 health in one tick.
	var role := String(rules.players["ann"]["role"])
	rules.party["health"][role] = 1
	rules.players["ann"]["x"] = WorldRest.REST_TILE.x
	rules.players["ann"]["y"] = WorldRest.REST_TILE.y
	var rested: Dictionary = rules.handle("ann", "rest", {}, 0)
	if String(rested.get("ignored", "")) != "":
		_fail("the overlapping rest event refused rest: " + str(rested.get("ignored", "")))
	rules.advance_rest(1.0)
	if int(rules.party["health"].get(role, 0)) != 3:
		_fail("the rest bonus did not add to the tick gain: " + str(rules.party["health"].get(role, 0)))
	# Work bonus: cooldown 3 minus 1.5 lets a 1.5 second wait through.
	var work_env = WorldEnv.new()
	work_env.set_time(1, 12 * 60 + 30)
	var work_rules = WorldRules.new()
	work_rules.env_override = work_env
	if not work_rules.start(CHAPTER):
		_fail("the work event rules did not start: " + str(work_rules.errors))
		return
	work_rules.join("ann", 1)
	work_rules.now_time = 10.0
	work_rules.players["ann"]["x"] = WorldWork.WORK_TILE.x
	work_rules.players["ann"]["y"] = WorldWork.WORK_TILE.y
	work_rules.players["ann"]["work"] = {"last": 8.5}
	var worked: Dictionary = work_rules.handle("ann", "work", {}, 0)
	if String(worked.get("ignored", "")) != "":
		_fail("the work bonus did not cut the cooldown: " + str(worked.get("ignored", "")))


func _test_event_restart_mid_event_restores_clock_state() -> void:
	# Restart mid-overlap: active events and market effect come back from the clock.
	var env_one = WorldEnv.new()
	env_one.set_time(1, 19 * 60 + 30)
	var first = WorldRules.new()
	first.env_override = env_one
	if not first.start(CHAPTER):
		_fail("the first restart rules did not start: " + str(first.errors))
		return
	first.join("ann", 1)
	var before_ids := _event_ids(first.view("ann").get("events", {}).get("active", []))
	var env_two = WorldEnv.new()
	env_two.set_time(1, 19 * 60 + 30)
	var second = WorldRules.new()
	second.env_override = env_two
	if not second.start(CHAPTER):
		_fail("the restart rules mid-event did not start: " + str(second.errors))
		return
	second.join("ann", 1)
	var after_ids := _event_ids(second.view("ann").get("events", {}).get("active", []))
	if before_ids != after_ids:
		_fail("restart changed the active events: " + str(before_ids) + " to " + str(after_ids))
	if not bool(second.view("ann").get("town_life", {}).get("market_open", false)):
		_fail("restart mid-event lost the market effect")
	if not second.take_event_announcements().is_empty():
		_fail("restart repeated an old event announcement")
	# Restart mid one-off restores its gather pile and event creature state.
	var gather_env = WorldEnv.new()
	gather_env.set_total_minutes(4 * WorldEvents.MINUTES_PER_DAY + 10 * 60 + 30)
	var gather_first = WorldRules.new()
	gather_first.env_override = gather_env
	if not gather_first.start(CHAPTER):
		_fail("the gather restart rules did not start: " + str(gather_first.errors))
		return
	gather_first.join("ann", 1)
	if gather_first.ground.count_at(Vector2i(17, 15), "item-might", WorldRules.TOWN_MAP) != 1:
		_fail("the gather node event did not add its town pile")
	var gather_again = WorldRules.new()
	var gather_env_two = WorldEnv.new()
	gather_env_two.set_total_minutes(4 * WorldEvents.MINUTES_PER_DAY + 10 * 60 + 30)
	gather_again.env_override = gather_env_two
	if not gather_again.start(CHAPTER):
		_fail("the gather restart rules second start failed: " + str(gather_again.errors))
		return
	if gather_again.ground.count_at(Vector2i(17, 15), "item-might", WorldRules.TOWN_MAP) != 1:
		_fail("restart mid-event lost the gather pile")
	if not _event_ids(gather_again.world_events.active_events(gather_again.env.total_minutes())).has("PLACEHOLDER gather day"):
		_fail("restart mid-event lost the one-off active event")
	# Wild surge: restart mid-event puts the extra creature back on wild.
	var surge_env = WorldEnv.new()
	surge_env.set_total_minutes(5 * WorldEvents.MINUTES_PER_DAY + 12 * 60 + 30)
	var surge_rules = WorldRules.new()
	surge_rules.env_override = surge_env
	if not surge_rules.start(CHAPTER):
		_fail("the surge restart rules did not start: " + str(surge_rules.errors))
		return
	var surge_again = WorldRules.new()
	var surge_env_two = WorldEnv.new()
	surge_env_two.set_total_minutes(5 * WorldEvents.MINUTES_PER_DAY + 12 * 60 + 30)
	surge_again.env_override = surge_env_two
	if not surge_again.start(CHAPTER):
		_fail("the surge rules second start failed: " + str(surge_again.errors))
		return
	if surge_again.creatures.by_id("event:PLACEHOLDER wild surge@2,2").is_empty():
		_fail("restart mid-event did not put back the event creature")
	if surge_rules.creatures.by_id("event:PLACEHOLDER wild surge@2,2").is_empty():
		_fail("the wild surge event did not add its extra creature")


func _test_event_announcements_use_chat_path() -> void:
	var env = WorldEnv.new()
	env.set_time(1, 17 * 60)
	var rules = WorldRules.new()
	rules.env_override = env
	if not rules.start(CHAPTER):
		_fail("the announcement rules did not start: " + str(rules.errors))
		return
	rules.join("ann", 1)
	rules.take_event_announcements()
	rules.advance_world(29.0)
	if not rules.take_event_announcements().is_empty():
		_fail("the schedule line came before the lead time")
	rules.advance_world(1.0)
	var before_lines: Array = rules.take_event_announcements()
	if before_lines.size() != 1:
		_fail("the schedule line before the event is missing: " + str(before_lines))
	else:
		var before: Dictionary = before_lines[0]
		if String(before.get("type", "")) != "say" or String(before.get("from", "")) != "world":
			_fail("the schedule line is not a world say event: " + str(before))
		if String(before.get("text", "")).find("PLACEHOLDER: Market Evening Hours") < 0:
			_fail("the schedule line does not name the event: " + str(before))
		if String(before.get("text", "")).find("day 1, 18:00") < 0:
			_fail("the schedule line has no start time: " + str(before))
	rules.advance_world(29.0)
	if not rules.take_event_announcements().is_empty():
		_fail("the start line came before the start time")
	rules.advance_world(1.0)
	var start_lines: Array = rules.take_event_announcements()
	if start_lines.size() != 1:
		_fail("the event start line is missing: " + str(start_lines))
	else:
		var started: Dictionary = start_lines[0]
		if String(started.get("type", "")) != "say" or String(started.get("from", "")) != "world":
			_fail("the start line is not a world say event: " + str(started))
		if String(started.get("text", "")).find("has started") < 0:
			_fail("the start line does not say the event started: " + str(started))
	rules.advance_world(1.0)
	if not rules.take_event_announcements().is_empty():
		_fail("the start line repeated on the next minute")


func _interactive_for(rules, map_id: String, kind: String, effect_kind := "") -> Dictionary:
	for raw_entry: Variant in rules.interactives.entries:
		var entry: Dictionary = raw_entry
		if String(entry.get("map", "")) != map_id or String(entry.get("kind", "")) != kind:
			continue
		if not effect_kind.is_empty() and String((entry.get("effect", {}) as Dictionary).get("kind", "")) != effect_kind:
			continue
		return entry
	return {}


func _place_interactive_player(rules, name: String, map_id: String, tile: Vector2i) -> void:
	rules.players[name]["map"] = map_id
	rules.players[name]["x"] = tile.x
	rules.players[name]["y"] = tile.y
	rules.players[name]["path"] = []


func _write_temp_interactives(text: String) -> String:
	var path := "user://interactives_bad_" + str(Time.get_ticks_usec()) + ".json"
	var handle := FileAccess.open(path, FileAccess.WRITE)
	if handle != null:
		handle.store_string(text)
		handle.close()
	return path


func _test_interactives_config_and_contract_drift() -> void:
	var config_path := "res://world/interactives.json"
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(config_path))
	if typeof(parsed) != TYPE_DICTIONARY:
		_fail("game/world/interactives.json is not a JSON object")
		return
	var config: Dictionary = parsed
	var contract_path := ProjectSettings.globalize_path("res://").path_join("../docs/network-contract.json")
	var contract_parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(contract_path))
	if typeof(contract_parsed) != TYPE_DICTIONARY:
		_fail("docs/network-contract.json did not parse for the interactives drift check")
		return
	var contract: Dictionary = contract_parsed
	if not contract.has("interactives") or typeof(contract["interactives"]) != TYPE_DICTIONARY:
		_fail("the network contract has no top-level interactives entry")
		return
	var section: Dictionary = contract["interactives"]
	if String(section.get("owner", "")) != "server":
		_fail("the contract interactives owner is not server")
	if String(section.get("config", "")) != "game/world/interactives.json":
		_fail("the contract interactives config path drifted: " + String(section.get("config", "")))
	if not contract.get("authority", {}).has("interactives"):
		_fail("the contract authority has no interactives owner entry")
	var auth_text := String(contract.get("authority", {}).get("interactives", ""))
	for needle: String in ["interactives.json", "use", "reach", "server", "interactive_state.json"]:
		if auth_text.find(needle) < 0:
			_fail("the contract authority interactives text has no " + needle)
	if int(contract.get("protocol_version", 0)) != 26:
		_fail("the contract protocol version changed from 25")
	var entry_ids: Array = []
	for raw_entry: Variant in config.get("interactives", []):
		entry_ids.append(String((raw_entry as Dictionary).get("id", "")))
	if JSON.stringify(section.get("ids", [])) != JSON.stringify(entry_ids):
		_fail("the contract interactive ids drifted: " + str(section.get("ids", [])) + " vs " + str(entry_ids))
	if JSON.stringify(section.get("kinds", [])) != JSON.stringify(WorldInteractives.KINDS):
		_fail("the contract interactive kinds drifted from the server list")
	if JSON.stringify(section.get("effect_kinds", [])) != JSON.stringify(WorldInteractives.EFFECT_KINDS):
		_fail("the contract interactive effect kinds drifted from the server list")
	var fields: Dictionary = section.get("fields", {})
	var view_fields := String(fields.get("view", ""))
	for needle: String in ["interactives array", "INTERACTIVE_DISTANCE", "gap <= 4"]:
		if view_fields.find(needle) < 0:
			_fail("the contract interactive view field has no " + needle)
	for field_name: String in [
		"interactives[].id",
		"interactives[].kind",
		"interactives[].map",
		"interactives[].x",
		"interactives[].y",
		"interactives[].label",
		"interactives[].description",
		"interactives[].state",
		"hidden",
	]:
		if not fields.has(field_name):
			_fail("the contract interactive fields have no " + field_name)
	var state_text := String(fields.get("interactives[].state", ""))
	for needle: String in ["open", "closed", "taken", "ready", "lit", "dark"]:
		if state_text.find(needle) < 0:
			_fail("the contract interactive state field has no " + needle)
	var reach_text := String(section.get("reach", ""))
	for needle: String in ["4-tile", "INTERACTIVE_DISTANCE = 4", "gap 5"]:
		if reach_text.find(needle) < 0:
			_fail("the contract interactive reach text has no " + needle)
	if String(section.get("tests", "")).find("malformed") < 0:
		_fail("the contract interactive tests text does not name malformed config")
	var rules = _rules()
	if rules.interactives == null or rules.interactives.entries.size() != entry_ids.size():
		_fail("the server did not load every configured interactive")
		return
	var seen_maps := {}
	var seen_kinds := {}
	var seen_effects := {}
	for raw_entry: Variant in rules.interactives.entries:
		var entry: Dictionary = raw_entry
		seen_maps[String(entry.get("map", ""))] = true
		seen_kinds[String(entry.get("kind", ""))] = true
		seen_effects[String((entry.get("effect", {}) as Dictionary).get("kind", ""))] = true
	for map_id: String in ["town", "wild", "market_lane", "wood", "shore"]:
		if not seen_maps.has(map_id):
			_fail("no interactive is placed in " + map_id)
	for kind: String in WorldInteractives.KINDS:
		if not seen_kinds.has(kind):
			_fail("no interactive uses kind " + kind)
	for effect_kind: String in ["read_text", "open_close", "take_once", "rest_bonus", "light"]:
		if not seen_effects.has(effect_kind):
			_fail("no interactive uses effect " + effect_kind)
	if FileAccess.get_file_as_string("res://rpg/items.json").find("item-might") < 0:
		_fail("the item data no longer has the placeholder items used by chests")


func _test_interactives_reach_refusals_and_view() -> void:
	var rules = _rules()
	rules.join("ann", 1)
	var lever: Dictionary = _interactive_for(rules, "wood", "lever", "open_close")
	if lever.is_empty():
		_fail("the reach test found no wood lever")
		return
	var lever_id := String(lever.get("id", ""))
	var lever_tile := Vector2i(int(lever.get("x", 0)), int(lever.get("y", 0)))
	_place_interactive_player(rules, "ann", "wood", Vector2i(lever_tile.x + WorldInteractives.INTERACTIVE_DISTANCE, lever_tile.y))
	var at_edge: Dictionary = rules.handle("ann", "use", {"id": lever_id}, 1)
	if String(at_edge.get("ignored", "")) != "" or not bool(at_edge.get("changed", false)):
		_fail("use at the reach edge 4 was refused: " + str(at_edge.get("ignored", "")))
	if not rules.interactives.is_open(lever_id):
		_fail("use at the reach edge did not open the lever")
	var edge_view: Dictionary = at_edge.get("view", {})
	var edge_has := false
	for raw_near: Variant in edge_view.get("interactives", []):
		if String((raw_near as Dictionary).get("id", "")) == lever_id:
			edge_has = true
			if String((raw_near as Dictionary).get("state", "")) != "open":
				_fail("the near lever view state is not open: " + str(raw_near))
	if not edge_has:
		_fail("the near view at gap 4 did not include the lever")
	_place_interactive_player(rules, "ann", "wood", Vector2i(lever_tile.x + WorldInteractives.INTERACTIVE_DISTANCE + 1, lever_tile.y))
	var out_of_reach: Dictionary = rules.handle("ann", "use", {"id": lever_id}, 2)
	if String(out_of_reach.get("ignored", "")) != WorldInteractives.TOO_FAR_LINE:
		_fail("use at gap 5 was not refused as too far: " + str(out_of_reach.get("ignored", "")))
	if not rules.interactives.is_open(lever_id):
		_fail("a refused out-of-reach use changed the lever state")
	for raw_near: Variant in out_of_reach.get("view", {}).get("interactives", []):
		if String((raw_near as Dictionary).get("id", "")) == lever_id:
			_fail("the view included a lever at gap 5")
	var bad_id: Dictionary = rules.handle("ann", "use", {"id": "missing interactive"}, 3)
	if String(bad_id.get("ignored", "")) != WorldInteractives.BAD_TARGET_LINE or not rules.interactives.is_open(lever_id):
		_fail("a bad target was not refused with no change: " + str(bad_id.get("ignored", "")))
	_place_interactive_player(rules, "ann", "wood", Vector2i(lever_tile.x + 1, lever_tile.y))
	var extra: Dictionary = rules.handle("ann", "use", {"id": lever_id, "open": false}, 4)
	if String(extra.get("ignored", "")) != WorldInteractives.SERVER_OWNS_LINE or not rules.interactives.is_open(lever_id):
		_fail("an extra payload key was not refused with no change: " + str(extra.get("ignored", "")))
	var wrong_map: Dictionary = rules.handle("ann", "use", {"id": "PLACEHOLDER town chest"}, 5)
	if String(wrong_map.get("ignored", "")) != WorldInteractives.WRONG_MAP_LINE:
		_fail("a wrong-map use was not refused: " + str(wrong_map.get("ignored", "")))
	var close: Dictionary = rules.handle("ann", "interact", {"target": lever_id}, 6)
	if String(close.get("ignored", "")) != "" or rules.interactives.is_open(lever_id):
		_fail("the interact alias with a target key did not close the lever: " + str(close.get("ignored", "")))
	# The view shows only the player's own map and plain fields near the player.
	rules.join("bob", 2)
	var view: Dictionary = rules.view("ann")
	if typeof(view.get("interactives")) != TYPE_ARRAY:
		_fail("the view has no interactives array")
		return
	var allowed := {
		"id": true, "kind": true, "map": true, "x": true, "y": true, "label": true, "description": true, "state": true,
	}
	var near_town: Dictionary = rules.view("bob")
	for raw_near: Variant in near_town.get("interactives", []):
		var near_entry: Dictionary = raw_near
		if near_entry.size() != allowed.size():
			_fail("a view interactive has more than the plain fields: " + str(near_entry))
		for key: Variant in near_entry:
			if not allowed.has(String(key)):
				_fail("a view interactive has an unexpected field: " + String(key))
		if String(near_entry.get("map", "")) != "town":
			_fail("the town view carried another map's interactive: " + str(near_entry))
		var gap := absi(int(near_entry.get("x", 0)) - int(near_town.get("you", {}).get("x", 0))) + absi(int(near_entry.get("y", 0)) - int(near_town.get("you", {}).get("y", 0)))
		if gap > WorldInteractives.INTERACTIVE_DISTANCE:
			_fail("the view carried an interactive farther than reach: " + str(near_entry))
	var bob_json := JSON.stringify(near_town.get("interactives", []))
	if bob_json.find("PLACEHOLDER wood lever") >= 0 or bob_json.find("PLACEHOLDER market well") >= 0:
		_fail("the town view leaked interactives from other maps")
	var chest_entry: Dictionary = _interactive_for(rules, "town", "chest", "take_once")
	if bob_json.find(String(chest_entry.get("id", ""))) >= 0:
		_fail("the town start view carried a far chest: " + bob_json)
	rules.join("cat", 3)
	var far_tile := Vector2i(int(chest_entry.get("x", 0)) + WorldInteractives.INTERACTIVE_DISTANCE + 2, int(chest_entry.get("y", 0)))
	_place_interactive_player(rules, "cat", "town", far_tile)
	var far_view: Dictionary = rules.view("cat")
	if JSON.stringify(far_view.get("interactives", [])).find(String(chest_entry.get("id", ""))) >= 0:
		_fail("the view included a chest farther than reach")


func _test_interactives_chest_once_relog_and_restart() -> void:
	var temp := _grant_temp_store()
	var store = temp.store
	var rules = _rules()
	rules.store = store
	rules.join("ann", 1)
	rules.players["ann"]["character"] = "char-0000000000000001"
	var chest: Dictionary = _interactive_for(rules, "town", "chest", "take_once")
	if chest.is_empty():
		_fail("the chest test found no town chest")
		store._remove_tree(ProjectSettings.globalize_path(String(temp.get("dir", ""))))
		return
	var chest_id := String(chest.get("id", ""))
	var item_id := String((chest.get("effect", {}) as Dictionary).get("item", ""))
	var count := int((chest.get("effect", {}) as Dictionary).get("count", 1))
	var chest_tile := Vector2i(int(chest.get("x", 0)), int(chest.get("y", 0)))
	var grants_before := _grant_lines(store).size()
	_place_interactive_player(rules, "ann", "town", chest_tile)
	var before: int = rules.trade.count_item("ann", item_id)
	var taken: Dictionary = rules.handle("ann", "use", {"id": chest_id}, 1)
	if String(taken.get("ignored", "")) != "" or not bool(taken.get("changed", false)):
		_fail("the first chest use was refused: " + str(taken.get("ignored", "")))
	if rules.trade.count_item("ann", item_id) != before + count:
		_fail("the chest did not give the configured item count")
	if String(taken.get("view", {}).get("line", "")) != WorldGround.take_line(item_id, count):
		_fail("the chest line drifted from the ground take line: " + String(taken.get("view", {}).get("line", "")))
	if _grant_lines(store).size() != grants_before:
		_fail("using a chest wrote a grant log line")
	var after_take: Dictionary = rules.view("ann")
	var seen_taken := false
	for raw_near: Variant in after_take.get("interactives", []):
		if String((raw_near as Dictionary).get("id", "")) == chest_id:
			seen_taken = String((raw_near as Dictionary).get("state", "")) == "taken"
	if not seen_taken:
		_fail("the near view did not show the chest as taken")
	var again: Dictionary = rules.handle("ann", "use", {"id": chest_id}, 2)
	if String(again.get("ignored", "")) != WorldInteractives.ALREADY_USED_LINE:
		_fail("a second chest use was not refused as already used: " + str(again.get("ignored", "")))
	if rules.trade.count_item("ann", item_id) != before + count:
		_fail("the refused second chest use changed inventory")
	# Another character can take the same chest once.
	rules.join("bob", 3)
	rules.players["bob"]["character"] = "char-0000000000000002"
	_place_interactive_player(rules, "bob", "town", chest_tile)
	var bob_before: int = rules.trade.count_item("bob", item_id)
	var bob_take: Dictionary = rules.handle("bob", "use", {"id": chest_id}, 1)
	if String(bob_take.get("ignored", "")) != "" or rules.trade.count_item("bob", item_id) != bob_before + count:
		_fail("another character could not take the same chest once: " + str(bob_take.get("ignored", "")))
	# Open a shared door so restart persistence is checked too.
	var door: Dictionary = _interactive_for(rules, "town", "door", "open_close")
	var door_id := String(door.get("id", ""))
	_place_interactive_player(rules, "ann", "town", Vector2i(int(door.get("x", 0)), int(door.get("y", 0))))
	var opened: Dictionary = rules.handle("ann", "use", {"id": door_id}, 3)
	if String(opened.get("ignored", "")) != "" or not rules.interactives.is_open(door_id):
		_fail("the persistence test door did not open: " + str(opened.get("ignored", "")))
	# Relog keeps the chest taken and inventory.
	rules.leave("ann")
	var relog: Dictionary = rules.join("ann", 4)
	if relog.is_empty() or rules.trade.count_item("ann", item_id) != before + count:
		_fail("relog lost the chest inventory")
	_place_interactive_player(rules, "ann", "town", chest_tile)
	var relog_again: Dictionary = rules.handle("ann", "use", {"id": chest_id}, 4)
	if String(relog_again.get("ignored", "")) != WorldInteractives.ALREADY_USED_LINE:
		_fail("relog forgot the taken chest: " + str(relog_again.get("ignored", "")))
	# Save, restart with a fresh rules object, and resume the character.
	rules.save_all()
	var doc: Dictionary = store.load_character("char-0000000000000001")
	if not (doc.get("interactive_taken", []) as Array).has(chest_id):
		_fail("the saved character did not keep the taken chest id: " + str(doc.get("interactive_taken", [])))
	var restarted = WorldRules.new()
	restarted.store = store
	if not restarted.start(CHAPTER):
		_fail("the restarted world did not start for the interactive test: " + str(restarted.errors))
		store._remove_tree(ProjectSettings.globalize_path(String(temp.get("dir", ""))))
		return
	if not restarted.interactives.is_open(door_id):
		_fail("restart did not restore the open door state")
	var resumed: Dictionary = restarted.resume(doc, 5)
	if resumed.is_empty():
		_fail("restart refused the saved character for the interactive test")
		store._remove_tree(ProjectSettings.globalize_path(String(temp.get("dir", ""))))
		return
	_place_interactive_player(restarted, "ann", "town", chest_tile)
	var restart_again: Dictionary = restarted.handle("ann", "use", {"id": chest_id}, 5)
	if String(restart_again.get("ignored", "")) != WorldInteractives.ALREADY_USED_LINE:
		_fail("restart forgot the taken chest: " + str(restart_again.get("ignored", "")))
	if restarted.trade.count_item("ann", item_id) != before + count:
		_fail("restart changed the chest inventory")
	_place_interactive_player(restarted, "ann", "town", Vector2i(int(door.get("x", 0)), int(door.get("y", 0))))
	var resume_view: Dictionary = restarted.view("ann")
	var door_open_in_view := false
	for raw_near: Variant in resume_view.get("interactives", []):
		if String((raw_near as Dictionary).get("id", "")) == door_id and String((raw_near as Dictionary).get("state", "")) == "open":
			door_open_in_view = true
	if not door_open_in_view:
		_fail("the resumed view did not show the restored open door")
	store._remove_tree(ProjectSettings.globalize_path(String(temp.get("dir", ""))))


func _test_interactives_open_close_lever_and_light() -> void:
	var temp := _grant_temp_store()
	var store = temp.store
	var rules = _rules()
	rules.store = store
	rules.join("ann", 1)
	rules.players["ann"]["character"] = "char-0000000000000003"
	var door: Dictionary = _interactive_for(rules, "town", "door", "open_close")
	var market_gate: Dictionary = _interactive_for(rules, "market_lane", "gate", "open_close")
	var shore_lever: Dictionary = _interactive_for(rules, "shore", "lever", "open_close")
	var wood_lever: Dictionary = _interactive_for(rules, "wood", "lever", "open_close")
	var light_entry: Dictionary = _interactive_for(rules, "wood", "campfire", "light")
	for raw: Variant in [door, market_gate, shore_lever, wood_lever, light_entry]:
		if (raw as Dictionary).is_empty():
			_fail("the open/close test is missing an interactive object")
			store._remove_tree(ProjectSettings.globalize_path(String(temp.get("dir", ""))))
			return
	# Door toggle opens then closes.
	var door_id := String(door.get("id", ""))
	_place_interactive_player(rules, "ann", "town", Vector2i(int(door.get("x", 0)), int(door.get("y", 0))))
	var opened: Dictionary = rules.handle("ann", "use", {"id": door_id}, 1)
	if String(opened.get("ignored", "")) != "" or not rules.interactives.is_open(door_id):
		_fail("the door did not open: " + str(opened.get("ignored", "")))
	if String(opened.get("view", {}).get("line", "")).find("you open the ") < 0:
		_fail("the door open line is not a plain open line")
	var closed: Dictionary = rules.handle("ann", "use", {"id": door_id}, 2)
	if String(closed.get("ignored", "")) != "" or rules.interactives.is_open(door_id):
		_fail("the door did not close again: " + str(closed.get("ignored", "")))
	if String(closed.get("view", {}).get("line", "")).find("you close the ") < 0:
		_fail("the door close line is not a plain close line")
	# Open-only gate refuses when already open.
	var gate_id := String(market_gate.get("id", ""))
	_place_interactive_player(rules, "ann", "market_lane", Vector2i(int(market_gate.get("x", 0)), int(market_gate.get("y", 0))))
	var gate_open: Dictionary = rules.handle("ann", "use", {"id": gate_id}, 3)
	if String(gate_open.get("ignored", "")) != "" or not rules.interactives.is_open(gate_id):
		_fail("the open-only gate did not open: " + str(gate_open.get("ignored", "")))
	var gate_again: Dictionary = rules.handle("ann", "use", {"id": gate_id}, 4)
	if String(gate_again.get("ignored", "")) != WorldInteractives.ALREADY_OPEN_LINE or not rules.interactives.is_open(gate_id):
		_fail("an already-open gate was not refused: " + str(gate_again.get("ignored", "")))
	# Close-only lever starts open and refuses when already closed.
	var shore_id := String(shore_lever.get("id", ""))
	_place_interactive_player(rules, "ann", "shore", Vector2i(int(shore_lever.get("x", 0)), int(shore_lever.get("y", 0))))
	if not rules.interactives.is_open(shore_id):
		_fail("the close-only shore lever did not start open")
	var shore_close: Dictionary = rules.handle("ann", "use", {"id": shore_id}, 5)
	if String(shore_close.get("ignored", "")) != "" or rules.interactives.is_open(shore_id):
		_fail("the close-only lever did not close: " + str(shore_close.get("ignored", "")))
	var shore_again: Dictionary = rules.handle("ann", "use", {"id": shore_id}, 6)
	if String(shore_again.get("ignored", "")) != WorldInteractives.ALREADY_CLOSED_LINE or rules.interactives.is_open(shore_id):
		_fail("an already-closed lever was not refused: " + str(shore_again.get("ignored", "")))
	# Toggle lever then restart restores its open state.
	var lever_id := String(wood_lever.get("id", ""))
	_place_interactive_player(rules, "ann", "wood", Vector2i(int(wood_lever.get("x", 0)), int(wood_lever.get("y", 0))))
	var lever_open: Dictionary = rules.handle("ann", "use", {"id": lever_id}, 7)
	if String(lever_open.get("ignored", "")) != "" or not rules.interactives.is_open(lever_id):
		_fail("the wood lever did not open: " + str(lever_open.get("ignored", "")))
	# Light starts dark, lights once, and refuses already lit.
	var light_id := String(light_entry.get("id", ""))
	_place_interactive_player(rules, "ann", "wood", Vector2i(int(light_entry.get("x", 0)), int(light_entry.get("y", 0))))
	var dark_view: Dictionary = rules.view("ann")
	var was_dark := false
	for raw_near: Variant in dark_view.get("interactives", []):
		if String((raw_near as Dictionary).get("id", "")) == light_id and String((raw_near as Dictionary).get("state", "")) == "dark":
			was_dark = true
	if not was_dark:
		_fail("the light object did not start dark in the view")
	var lit: Dictionary = rules.handle("ann", "use", {"id": light_id}, 8)
	if String(lit.get("ignored", "")) != "" or not rules.interactives.is_lit(light_id):
		_fail("the light object did not light: " + str(lit.get("ignored", "")))
	var lit_again: Dictionary = rules.handle("ann", "use", {"id": light_id}, 9)
	if String(lit_again.get("ignored", "")) != WorldInteractives.ALREADY_LIT_LINE or not rules.interactives.is_lit(light_id):
		_fail("an already-lit object was not refused: " + str(lit_again.get("ignored", "")))
	# Restart restores all shared open and lit states.
	rules.save_all()
	var restarted = WorldRules.new()
	restarted.store = store
	if not restarted.start(CHAPTER):
		_fail("the restarted world did not start for the state test: " + str(restarted.errors))
	else:
		if not restarted.interactives.is_open(lever_id):
			_fail("restart did not restore the open wood lever")
		if not restarted.interactives.is_open(gate_id):
			_fail("restart did not restore the open market gate")
		if restarted.interactives.is_open(door_id):
			_fail("restart reopened a closed door")
		if not restarted.interactives.is_lit(light_id):
			_fail("restart did not restore the lit object")
	store._remove_tree(ProjectSettings.globalize_path(String(temp.get("dir", ""))))


func _test_interactives_rest_bonus_and_busy() -> void:
	var rules = _rules()
	rules.join("ann", 1)
	var role := String(rules.players["ann"].get("role", ""))
	var campfire: Dictionary = _interactive_for(rules, "wild", "campfire", "rest_bonus")
	if campfire.is_empty():
		_fail("the rest bonus test found no wild campfire")
		return
	var camp_id := String(campfire.get("id", ""))
	var bonus := int((campfire.get("effect", {}) as Dictionary).get("health", 1))
	var full: int = rules._full_health("ann")
	var start_health := maxi(1, full - 5)
	rules.party["health"][role] = start_health
	_place_interactive_player(rules, "ann", "wild", Vector2i(int(campfire.get("x", 0)), int(campfire.get("y", 0))))
	var rested: Dictionary = rules.handle("ann", "use", {"id": camp_id}, 1)
	var want_health := mini(full, start_health + bonus)
	if String(rested.get("ignored", "")) != "" or rules._health_of("ann") != want_health:
		_fail("the campfire rest bonus did not heal the configured amount: " + str(rested.get("ignored", "")) + " health " + str(rules._health_of("ann")) + " want " + str(want_health))
	if String(rested.get("view", {}).get("line", "")).find("health +" + str(want_health - start_health)) < 0:
		_fail("the rest bonus line did not show the heal amount: " + String(rested.get("view", {}).get("line", "")))
	var full_line := String(rules.view("ann").get("line", ""))
	rules.party["health"][role] = full
	var full_refusal: Dictionary = rules.handle("ann", "use", {"id": camp_id}, 2)
	if String(full_refusal.get("ignored", "")) != WorldRest.FULL_HEALTH_LINE:
		_fail("a rest bonus at full health was not refused: " + str(full_refusal.get("ignored", "")))
	if rules._health_of("ann") != full:
		_fail("a refused rest bonus changed health")
	if String(rules.view("ann").get("line", "")) != full_line:
		_fail("a refused rest bonus changed the current line")
	# Busy chapter page refuses and changes nothing.
	_place_interactive_player(rules, "ann", "town", Vector2i(15, 15))
	rules.players["ann"]["page"] = true
	var busy: Dictionary = rules.handle("ann", "use", {"id": "PLACEHOLDER town sign"}, 3)
	if String(busy.get("ignored", "")) != "the chapter is open":
		_fail("use was not refused while the chapter is open: " + str(busy.get("ignored", "")))
	if String(rules.view("ann").get("line", "")) != full_line:
		_fail("a busy refusal changed the current line")
	rules.players["ann"]["page"] = false
	var sign_entry: Dictionary = _interactive_for(rules, "town", "sign", "read_text")
	var read: Dictionary = rules.handle("ann", "use", {"id": String(sign_entry.get("id", ""))}, 4)
	if String(read.get("ignored", "")) != "" or String(read.get("view", {}).get("line", "")) != String(sign_entry.get("description", "")):
		_fail("the sign read did not return its placeholder description: " + str(read.get("ignored", "")) + " " + String(read.get("view", {}).get("line", "")))


func _test_interactives_malformed_config_refuses_start() -> void:
	var base_text := FileAccess.get_file_as_string("res://world/interactives.json")
	var parsed: Variant = JSON.parse_string(base_text)
	if typeof(parsed) != TYPE_DICTIONARY:
		_fail("interactives.json did not parse for the malformed test")
		return
	var valid: Dictionary = parsed
	var cases: Array = []
	cases.append(["broken json", "{"])
	cases.append(["not an object", "[]"])
	var bad: Dictionary = valid.duplicate(true)
	bad["note"] = "not marked"
	cases.append(["non-placeholder note", JSON.stringify(bad)])
	bad = valid.duplicate(true)
	bad.erase("interactives")
	cases.append(["missing interactives array", JSON.stringify(bad)])
	bad = valid.duplicate(true)
	bad["interactives"] = []
	cases.append(["empty interactives array", JSON.stringify(bad)])
	bad = valid.duplicate(true)
	((bad["interactives"] as Array)[0] as Dictionary)["kind"] = "fountain"
	cases.append(["unknown kind", JSON.stringify(bad)])
	bad = valid.duplicate(true)
	((bad["interactives"] as Array)[0] as Dictionary)["map"] = "nowhere"
	cases.append(["unknown map", JSON.stringify(bad)])
	bad = valid.duplicate(true)
	((bad["interactives"] as Array)[0] as Dictionary)["x"] = 6
	((bad["interactives"] as Array)[0] as Dictionary)["y"] = 10
	cases.append(["blocked tile", JSON.stringify(bad)])
	bad = valid.duplicate(true)
	((bad["interactives"] as Array)[0] as Dictionary)["x"] = 999
	cases.append(["out of bounds tile", JSON.stringify(bad)])
	bad = valid.duplicate(true)
	((bad["interactives"] as Array)[0] as Dictionary)["label"] = "Town Sign"
	cases.append(["non-placeholder label", JSON.stringify(bad)])
	bad = valid.duplicate(true)
	((bad["interactives"] as Array)[0] as Dictionary)["description"] = "Plain text"
	cases.append(["non-placeholder description", JSON.stringify(bad)])
	bad = valid.duplicate(true)
	((bad["interactives"] as Array)[1] as Dictionary)["id"] = String((bad["interactives"] as Array)[0].get("id", ""))
	cases.append(["duplicate id", JSON.stringify(bad)])
	bad = valid.duplicate(true)
	((bad["interactives"] as Array)[1] as Dictionary)["x"] = int((bad["interactives"] as Array)[0].get("x", 0))
	((bad["interactives"] as Array)[1] as Dictionary)["y"] = int((bad["interactives"] as Array)[0].get("y", 0))
	((bad["interactives"] as Array)[1] as Dictionary)["map"] = String((bad["interactives"] as Array)[0].get("map", ""))
	cases.append(["shared tile", JSON.stringify(bad)])
	bad = valid.duplicate(true)
	((bad["interactives"] as Array)[0] as Dictionary)["effect"] = {"kind": "unknown_effect"}
	cases.append(["unknown effect", JSON.stringify(bad)])
	bad = valid.duplicate(true)
	((bad["interactives"] as Array)[2] as Dictionary)["effect"] = {"kind": "take_once", "item": "item-missing", "count": 1}
	cases.append(["unknown chest item", JSON.stringify(bad)])
	bad = valid.duplicate(true)
	((bad["interactives"] as Array)[2] as Dictionary)["effect"] = {"kind": "take_once", "item": "item-might", "count": 0}
	cases.append(["zero chest count", JSON.stringify(bad)])
	bad = valid.duplicate(true)
	((bad["interactives"] as Array)[3] as Dictionary)["effect"] = {"kind": "rest_bonus", "health": 0}
	cases.append(["zero rest health", JSON.stringify(bad)])
	bad = valid.duplicate(true)
	((bad["interactives"] as Array)[1] as Dictionary)["effect"] = {"kind": "open_close", "mode": "sideways", "starts_open": false}
	cases.append(["unknown open_close mode", JSON.stringify(bad)])
	bad = valid.duplicate(true)
	((bad["interactives"] as Array)[9] as Dictionary)["effect"] = {"kind": "light", "radius": 0, "starts_lit": false}
	cases.append(["zero light radius", JSON.stringify(bad)])
	bad = valid.duplicate(true)
	((bad["interactives"] as Array)[0] as Dictionary)["map"] = "market_lane"
	((bad["interactives"] as Array)[0] as Dictionary)["x"] = 24
	((bad["interactives"] as Array)[0] as Dictionary)["y"] = 7
	cases.append(["exit tile", JSON.stringify(bad)])
	bad = valid.duplicate(true)
	((bad["interactives"] as Array)[0] as Dictionary)["map"] = "wild"
	((bad["interactives"] as Array)[0] as Dictionary)["x"] = 12
	((bad["interactives"] as Array)[0] as Dictionary)["y"] = 2
	cases.append(["creature spawn tile", JSON.stringify(bad)])
	for raw_case: Variant in cases:
		var entry: Array = raw_case
		var path := _write_temp_interactives(String(entry[1]))
		var rules = WorldRules.new()
		rules.interactives_path = path
		var started: bool = rules.start(CHAPTER)
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
		if started:
			_fail("malformed interactives config started the server: " + String(entry[0]))
		elif rules.errors.is_empty():
			_fail("malformed interactives config stopped start with no clear error: " + String(entry[0]))
		else:
			var joined := ""
			for item: Variant in rules.errors:
				joined += String(item) + " "
			if joined.find("interactive") < 0:
				_fail("the malformed interactives error does not name the interactive config: " + joined)


func _test_interactives_client_command_and_panel() -> void:
	var rules = _rules()
	rules.join("ann", 1)
	var sign_entry: Dictionary = _interactive_for(rules, "town", "sign", "read_text")
	_place_interactive_player(rules, "ann", "town", Vector2i(int(sign_entry.get("x", 0)), int(sign_entry.get("y", 0))))
	var panel_view: Dictionary = rules.view("ann")
	var client = ClientScene.instantiate()
	client.address = ""
	root.add_child(client)
	client.view = panel_view
	var panel: String = String(client.map_panel_text())
	if panel.find("Nearby: ") < 0 or panel.find(String(sign_entry.get("label", ""))) < 0:
		_fail("the client map panel does not show the nearby interactive label: " + panel)
	if panel.find("(ready)") < 0:
		_fail("the client map panel does not show the interactive state: " + panel)
	var sent: Array = []
	client.link = func(message: Dictionary) -> void: sent.append(message.duplicate(true))
	client.submit_command("use " + String(sign_entry.get("id", "")))
	if (
		sent.is_empty()
		or String(sent[sent.size() - 1].get("action", "")) != "use"
		or String(sent[sent.size() - 1].get("payload", {}).get("id", "")) != String(sign_entry.get("id", ""))
	):
		_fail("the client use command did not send use with the id: " + str(sent))
	sent.clear()
	client.submit_command("interact " + String(sign_entry.get("id", "")))
	if (
		sent.is_empty()
		or String(sent[sent.size() - 1].get("action", "")) != "use"
		or String(sent[sent.size() - 1].get("payload", {}).get("id", "")) != String(sign_entry.get("id", ""))
	):
		_fail("the client interact alias did not send use with the id: " + str(sent))
	client.submit_command("use")
	if client.last_refusal != "Use use <id>.":
		_fail("the client accepted use without an id: " + client.last_refusal)
	client.queue_free()
	if FileAccess.get_file_as_string("res://world/town_view.gd").find("func _draw_interactives") < 0:
		_fail("the client town view has no interactive drawing function")
	var view_node = TownViewScene.instantiate()
	root.add_child(view_node)
	view_node.set_view(panel_view)
	if view_node.interactives.size() != (panel_view.get("interactives", []) as Array).size():
		_fail("the client town view did not load the nearby interactives")
	if view_node.interactives.is_empty() or String((view_node.interactives[0] as Dictionary).get("state", "")) == "":
		_fail("the client town view lost the interactive state")
	view_node.queue_free()


func _write_temp_events(text: String) -> String:
	var path := "user://events_bad_" + str(Time.get_ticks_usec()) + ".json"
	var handle := FileAccess.open(path, FileAccess.WRITE)
	if handle != null:
		handle.store_string(text)
		handle.close()
	return path


func _test_event_malformed_config_refuses_start() -> void:
	var base_text := FileAccess.get_file_as_string("res://world/events.json")
	var parsed: Variant = JSON.parse_string(base_text)
	if typeof(parsed) != TYPE_DICTIONARY:
		_fail("events.json did not parse for the malformed test")
		return
	var valid: Dictionary = parsed
	var cases: Array = []
	cases.append(["broken json", "{"])
	var bad: Dictionary = valid.duplicate(true)
	bad["note"] = "not marked"
	cases.append(["non-placeholder note", JSON.stringify(bad)])
	bad = valid.duplicate(true)
	(bad["events"] as Array).clear()
	cases.append(["no events", JSON.stringify(bad)])
	bad = valid.duplicate(true)
	((bad["events"] as Array)[0] as Dictionary)["name"] = "Not a placeholder"
	cases.append(["non-placeholder name", JSON.stringify(bad)])
	bad = valid.duplicate(true)
	((bad["events"] as Array)[0] as Dictionary)["windows"] = [{"type": "daily", "start": "20:00", "end": "19:00"}]
	cases.append(["bad window order", JSON.stringify(bad)])
	bad = valid.duplicate(true)
	((bad["events"] as Array)[0] as Dictionary)["windows"] = [{"type": "monthly", "start": "18:00", "end": "20:00"}]
	cases.append(["unknown window type", JSON.stringify(bad)])
	bad = valid.duplicate(true)
	((bad["events"] as Array)[0] as Dictionary)["effects"] = [{"kind": "unknown_effect"}]
	cases.append(["unknown effect kind", JSON.stringify(bad)])
	bad = valid.duplicate(true)
	((bad["events"] as Array)[3] as Dictionary)["effects"] = [{"kind": "extra_creature_spawn", "creature_kind": "missing creature", "x": 2, "y": 2}]
	cases.append(["unknown creature kind", JSON.stringify(bad)])
	bad = valid.duplicate(true)
	((bad["events"] as Array)[4] as Dictionary)["effects"] = [{"kind": "gather_node", "item": "item-might", "count": 1, "x": 999, "y": 999}]
	cases.append(["blocked gather tile", JSON.stringify(bad)])
	for raw_case: Variant in cases:
		var entry: Array = raw_case
		var path := _write_temp_events(String(entry[1]))
		var rules = WorldRules.new()
		rules.events_path = path
		var started: bool = rules.start(CHAPTER)
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
		if started:
			_fail("malformed events config started the server: " + String(entry[0]))
		elif rules.errors.is_empty():
			_fail("malformed events config stopped start with no clear error: " + String(entry[0]))
		else:
			var joined := ""
			for item: Variant in rules.errors:
				joined += String(item) + " "
			if joined.find("event") < 0 and String(entry[0]) != "broken json":
				_fail("the malformed events error does not name the event: " + joined)


func _test_hardening_audit() -> void:
	_test_hardening_event_configs()
	_test_hardening_area_configs()
	_test_hardening_interactive_configs()
	_test_hardening_map_file_limits()
	_test_hardening_authority_and_payloads()
	_test_hardening_interactive_state_store()
	_test_hardening_event_phase_no_double_apply()


func _config_start_check(rules, path_key: String, path: String, label: String, expect_unknown := false) -> void:
	rules.set(path_key, path)
	var started: bool = rules.start(CHAPTER)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	if started:
		_fail("malformed config started the server: " + label)
		return
	if rules.errors.is_empty():
		_fail("malformed config stopped start with no error: " + label)
		return
	var joined := ""
	for item: Variant in rules.errors:
		joined += String(item) + " "
	if joined.find("event") < 0 and joined.find("area") < 0 and joined.find("creature") < 0 and joined.find("interactive") < 0:
		_fail("malformed config error is unclear for " + label + ": " + joined)
	if expect_unknown and joined.find("unknown") < 0:
		_fail("unknown key config did not say unknown for " + label + ": " + joined)


func _test_hardening_event_configs() -> void:
	var valid: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://world/events.json"))
	var cases: Array = []
	var bad: Dictionary = valid.duplicate(true)
	bad["extra"] = 1
	cases.append(["event unknown top key", bad, true])
	bad = valid.duplicate(true)
	((bad["events"] as Array)[0] as Dictionary)["extra"] = 1
	cases.append(["event unknown entry key", bad, true])
	bad = valid.duplicate(true)
	((bad["events"] as Array)[0] as Dictionary)["windows"][0]["extra"] = 1
	cases.append(["event unknown window key", bad, true])
	bad = valid.duplicate(true)
	((bad["events"] as Array)[0] as Dictionary)["effects"][0]["extra"] = 1
	cases.append(["event unknown effect key", bad, true])
	bad = valid.duplicate(true)
	bad["announce_before_minutes"] = 999999
	cases.append(["event huge lead", bad, false])
	bad = valid.duplicate(true)
	((bad["events"] as Array)[1] as Dictionary)["effects"][0]["health_per_tick"] = 999999
	cases.append(["event huge rest health", bad, false])
	bad = valid.duplicate(true)
	((bad["events"] as Array)[2] as Dictionary)["effects"][0]["cooldown_cut_seconds"] = 999999.0
	cases.append(["event huge work cut", bad, false])
	bad = valid.duplicate(true)
	((bad["events"] as Array)[4] as Dictionary)["effects"][0]["count"] = 999999
	cases.append(["event huge gather count", bad, false])
	bad = valid.duplicate(true)
	((bad["events"] as Array)[4] as Dictionary)["effects"][0]["count"] = 0
	cases.append(["event zero gather count", bad, false])
	bad = valid.duplicate(true)
	((bad["events"] as Array)[4] as Dictionary)["windows"][0]["day"] = 999999
	cases.append(["event huge one-off day", bad, false])
	bad = valid.duplicate(true)
	((bad["events"] as Array)[0] as Dictionary)["windows"][0]["day"] = 1
	cases.append(["event daily day key", bad, false])
	bad = valid.duplicate(true)
	((bad["events"] as Array)[3] as Dictionary)["effects"][0]["x"] = 999999
	cases.append(["event huge spawn x", bad, false])
	for raw_case: Variant in cases:
		var entry: Array = raw_case
		var path := _write_temp_events(JSON.stringify(entry[1]))
		var rules = WorldRules.new()
		_config_start_check(rules, "events_path", path, String(entry[0]), bool(entry[2]))
	var huge_path := _write_temp_events("x".repeat(262145))
	var huge_rules = WorldRules.new()
	huge_rules.events_path = huge_path
	if huge_rules.start(CHAPTER):
		_fail("a huge event schedule started the server")
	else:
		var huge_joined := ""
		for item: Variant in huge_rules.errors:
			huge_joined += String(item) + " "
		if huge_joined.find("large") < 0:
			_fail("a huge event file did not say too large: " + huge_joined)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(huge_path))


func _test_hardening_area_configs() -> void:
	var valid: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://world/areas.json"))
	var cases: Array = []
	var bad: Dictionary = valid.duplicate(true)
	bad["extra"] = 1
	cases.append(["area unknown top key", bad, true])
	bad = valid.duplicate(true)
	((bad["areas"] as Array)[0] as Dictionary)["extra"] = 1
	cases.append(["area unknown entry key", bad, true])
	bad = valid.duplicate(true)
	((bad["areas"] as Array)[0] as Dictionary)["size"]["extra"] = 1
	cases.append(["area unknown size key", bad, true])
	bad = valid.duplicate(true)
	((bad["areas"] as Array)[0] as Dictionary)["exits"][0]["extra"] = 1
	cases.append(["area unknown exit key", bad, true])
	bad = valid.duplicate(true)
	((bad["areas"] as Array)[1] as Dictionary)["creature_spawns"][0]["extra"] = 1
	cases.append(["area unknown spawn key", bad, true])
	bad = valid.duplicate(true)
	((bad["areas"] as Array)[1] as Dictionary)["creature_spawns"][0]["count"] = 0
	cases.append(["area zero spawn count", bad, true])
	bad = valid.duplicate(true)
	((bad["areas"] as Array)[0] as Dictionary)["file"] = "res://world/events.json"
	cases.append(["area bad map path", bad, false])
	bad = valid.duplicate(true)
	((bad["areas"] as Array)[0] as Dictionary)["file"] = "res://world/maps/../events.json"
	cases.append(["area map traversal", bad, false])
	bad = valid.duplicate(true)
	((bad["areas"] as Array)[0] as Dictionary)["id"] = "../town"
	cases.append(["area bad id", bad, false])
	bad = valid.duplicate(true)
	((bad["areas"] as Array)[0] as Dictionary)["exits"][0]["to"] = "../wild"
	cases.append(["area bad exit destination", bad, false])
	bad = valid.duplicate(true)
	((bad["areas"] as Array)[0] as Dictionary)["size"]["width"] = 999
	cases.append(["area huge width", bad, false])
	bad = valid.duplicate(true)
	((bad["areas"] as Array)[1] as Dictionary)["creature_spawns"][0]["kind"] = {"x": 1}
	cases.append(["area non-string creature kind", bad, false])
	for raw_case: Variant in cases:
		var entry: Array = raw_case
		var path := _write_temp_events(JSON.stringify(entry[1]))
		var rules = WorldRules.new()
		_config_start_check(rules, "areas_path", path, String(entry[0]), bool(entry[2]))
	var huge_path := _write_temp_events("x".repeat(262145))
	var huge_rules = WorldRules.new()
	huge_rules.areas_path = huge_path
	if huge_rules.start(CHAPTER):
		_fail("a huge areas config started the server")
	else:
		var huge_joined := ""
		for item: Variant in huge_rules.errors:
			huge_joined += String(item) + " "
		if huge_joined.find("large") < 0:
			_fail("a huge areas file did not say too large: " + huge_joined)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(huge_path))


func _test_hardening_interactive_configs() -> void:
	var valid: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://world/interactives.json"))
	var cases: Array = []
	var bad: Dictionary = valid.duplicate(true)
	bad["extra"] = 1
	cases.append(["interactive unknown top key", bad, true])
	bad = valid.duplicate(true)
	((bad["interactives"] as Array)[0] as Dictionary)["extra"] = 1
	cases.append(["interactive unknown entry key", bad, true])
	bad = valid.duplicate(true)
	((bad["interactives"] as Array)[2] as Dictionary)["effect"]["extra"] = 1
	cases.append(["interactive unknown effect key", bad, true])
	bad = valid.duplicate(true)
	((bad["interactives"] as Array)[2] as Dictionary)["effect"]["count"] = 10000
	cases.append(["interactive huge chest count", bad, false])
	bad = valid.duplicate(true)
	((bad["interactives"] as Array)[2] as Dictionary)["effect"]["count"] = -1
	cases.append(["interactive negative chest count", bad, false])
	bad = valid.duplicate(true)
	((bad["interactives"] as Array)[3] as Dictionary)["effect"]["health"] = 10000
	cases.append(["interactive huge rest health", bad, false])
	bad = valid.duplicate(true)
	((bad["interactives"] as Array)[9] as Dictionary)["effect"]["radius"] = 1000
	cases.append(["interactive huge light radius", bad, false])
	bad = valid.duplicate(true)
	((bad["interactives"] as Array)[0] as Dictionary)["effect"] = {"kind": "light", "radius": 3, "starts_lit": false}
	cases.append(["interactive kind effect mismatch", bad, false])
	bad = valid.duplicate(true)
	((bad["interactives"] as Array)[0] as Dictionary)["label"] = {"x": 1}
	cases.append(["interactive non-string label", bad, false])
	bad = valid.duplicate(true)
	((bad["interactives"] as Array)[0] as Dictionary)["id"] = "bad\nid"
	cases.append(["interactive newline id", bad, false])
	for raw_case: Variant in cases:
		var entry: Array = raw_case
		var path := _write_temp_interactives(JSON.stringify(entry[1]))
		var rules = WorldRules.new()
		_config_start_check(rules, "interactives_path", path, String(entry[0]), bool(entry[2]))
	var huge_path := _write_temp_interactives("x".repeat(262145))
	var huge_rules = WorldRules.new()
	huge_rules.interactives_path = huge_path
	if huge_rules.start(CHAPTER):
		_fail("a huge interactives config started the server")
	else:
		var huge_joined := ""
		for item: Variant in huge_rules.errors:
			huge_joined += String(item) + " "
		if huge_joined.find("large") < 0:
			_fail("a huge interactives file did not say too large: " + huge_joined)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(huge_path))


func _test_hardening_map_file_limits() -> void:
	var huge := _write_temp_events("x".repeat(131073))
	var loader = MapLoader.new()
	if loader.load_file(huge):
		_fail("a huge map file loaded clean")
	elif String(loader.errors[0] if not loader.errors.is_empty() else "").find("large") < 0:
		_fail("a huge map file did not say too large: " + str(loader.errors))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(huge))
	var bad_mark := _write_temp_events("# name: bad\n# time: day\n# mark: abc def\n# legend: . ground\n# map\n..\n..\n")
	loader = MapLoader.new()
	if loader.load_file(bad_mark):
		_fail("a map with a bad mark line loaded clean")
	elif String(loader.errors[0] if not loader.errors.is_empty() else "").find("mark") < 0:
		_fail("a bad mark line did not name the mark: " + str(loader.errors))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(bad_mark))
	var out_mark := _write_temp_events("# name: bad\n# time: day\n# mark: 99 0\n# legend: . ground\n# map\n..\n..\n")
	loader = MapLoader.new()
	if loader.load_file(out_mark):
		_fail("a map with an out-of-bounds mark loaded clean")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(out_mark))
	var wide := _write_temp_events("# name: bad\n# time: day\n# legend: . ground\n# map\n" + ".".repeat(130) + "\n")
	loader = MapLoader.new()
	if loader.load_file(wide):
		_fail("an oversized map loaded clean")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(wide))


func _test_hardening_authority_and_payloads() -> void:
	var rules = _rules()
	rules.join("ann", 1)
	rules.players["ann"]["map"] = "town"
	var exits: Array = rules.areas.exits_of("town")
	if exits.is_empty():
		_fail("the authority test found no town exit")
		return
	var exit: Dictionary = exits[0]
	var exit_tile := Vector2i(int(exit.get("x", 0)), int(exit.get("y", 0)))
	_place_interactive_player(rules, "ann", "town", exit_tile)
	for payload: Dictionary in [{"to": "wild"}, {"x": 1, "y": 1}]:
		var refused: Dictionary = rules.handle("ann", "use_exit", payload, 0)
		if String(refused.get("ignored", "")) != WorldRules.SERVER_OWNS_AREAS:
			_fail("use_exit with an extra payload was not owned by the server: " + str(refused.get("ignored", "")))
		if rules._map_of_player("ann") != "town" or int(rules.players["ann"].get("x", -1)) != exit_tile.x:
			_fail("use_exit with an extra payload moved the character")
	for action: String in ["set_map", "change_map", "set_player_map", "warp", "set_area"]:
		var refused: Dictionary = rules.handle("ann", action, {"map": "wild", "x": 3, "y": 3}, 0)
		if String(refused.get("ignored", "")) != WorldRules.SERVER_OWNS_AREAS:
			_fail("map action was not refused as server-owned: " + action + " " + str(refused.get("ignored", "")))
		if rules._map_of_player("ann") != "town":
			_fail("map action changed the player map: " + action)
	var active_before: Array = rules.view("ann").get("events", {}).get("active", []).duplicate(true)
	for action: String in ["trigger_event", "start_event", "set_event", "set_event_phase", "apply_event_effect"]:
		var refused: Dictionary = rules.handle("ann", action, {"event": "PLACEHOLDER market evening"}, 0)
		if String(refused.get("ignored", "")) != WorldRules.SERVER_OWNS_EVENTS:
			_fail("event action was not refused as server-owned: " + action + " " + str(refused.get("ignored", "")))
	if JSON.stringify(rules.view("ann").get("events", {}).get("active", [])) != JSON.stringify(active_before):
		_fail("an event direct action changed the active events")
	var chest: Dictionary = _interactive_for(rules, "town", "chest", "take_once")
	var chest_id := String(chest.get("id", ""))
	var taken_before: Dictionary = rules.players["ann"].get("interactive_taken", {}).duplicate(true)
	for action: String in ["set_interactive_state", "open_door", "claim_chest", "pick_reward"]:
		var refused: Dictionary = rules.handle("ann", action, {"id": chest_id, "open": true}, 0)
		if String(refused.get("ignored", "")) != WorldInteractives.SERVER_OWNS_LINE:
			_fail("interactive action was not refused as server-owned: " + action + " " + str(refused.get("ignored", "")))
	if JSON.stringify(rules.players["ann"].get("interactive_taken", {})) != JSON.stringify(taken_before):
		_fail("an interactive direct action changed chest state")
	var sign_entry: Dictionary = _interactive_for(rules, "town", "sign", "read_text")
	var sign_id := String(sign_entry.get("id", ""))
	_place_interactive_player(rules, "ann", "town", Vector2i(int(sign_entry.get("x", 0)), int(sign_entry.get("y", 0))))
	var both: Dictionary = rules.handle("ann", "use", {"id": sign_id, "target": sign_id}, 0)
	if String(both.get("ignored", "")) != WorldInteractives.SERVER_OWNS_LINE:
		_fail("use with both id and target was not refused: " + str(both.get("ignored", "")))
	var valid: Dictionary = rules.handle("ann", "use", {"id": sign_id}, 1)
	if String(valid.get("ignored", "")) != "" or String(valid.get("view", {}).get("line", "")) != String(sign_entry.get("description", "")):
		_fail("a valid sign use stopped working after hardening: " + str(valid.get("ignored", "")))


func _test_hardening_interactive_state_store() -> void:
	# 1. Backup includes the new state file; corrupt main recovers from .bak.
	var temp := _grant_temp_store()
	var store = temp.store
	var state_path := String(store.root).path_join(WorldInteractives.STATE_NAME)
	var rules = WorldRules.new()
	rules.store = store
	if not rules.start(CHAPTER):
		_fail("the state store test rules did not start: " + str(rules.errors))
		return
	rules.join("ann", 1)
	var door: Dictionary = _interactive_for(rules, "town", "door", "open_close")
	var door_id := String(door.get("id", ""))
	var door_tile := Vector2i(int(door.get("x", 0)), int(door.get("y", 0)))
	_place_interactive_player(rules, "ann", "town", door_tile)
	if String(rules.handle("ann", "use", {"id": door_id}, 1).get("ignored", "")) != "":
		_fail("the state store door did not open")
	if not FileAccess.file_exists(state_path):
		_fail("the interactive use did not write interactive_state.json")
	var backup_dir: String = store.backup()
	if backup_dir.is_empty() or not FileAccess.file_exists(backup_dir.path_join(WorldInteractives.STATE_NAME)):
		_fail("store backup did not include interactive_state.json: " + backup_dir)
	rules.handle("ann", "use", {"id": door_id}, 2)
	rules.handle("ann", "use", {"id": door_id}, 3)
	var corrupt := FileAccess.open(state_path, FileAccess.WRITE)
	corrupt.store_string("{bad json")
	corrupt.close()
	var recovered = WorldRules.new()
	recovered.store = store
	if not recovered.start(CHAPTER):
		_fail("a restart with a corrupt state file failed to start: " + str(recovered.errors))
	elif recovered.interactives.is_open(door_id):
		_fail("a corrupt state file did not fall back to the older .bak state")
	if FileAccess.file_exists(state_path):
		_fail("the corrupt state file was not removed on recovery")
	var saw_state_log := false
	for line: Variant in store.events:
		if String(line) == "ignored half save: " + WorldInteractives.STATE_NAME:
			saw_state_log = true
	if not saw_state_log:
		_fail("corrupt state recovery wrote no plain event line: " + str(store.events))
	store.clear()
	if FileAccess.file_exists(state_path):
		_fail("store.clear did not remove interactive_state.json")
	store._remove_tree(ProjectSettings.globalize_path(String(temp.get("dir", ""))))
	# 2. A failed write keeps the old file and leaves only a temp file.
	var temp2 := _grant_temp_store()
	var store2 = temp2.store
	var state_path2 := String(store2.root).path_join(WorldInteractives.STATE_NAME)
	var rules2 = WorldRules.new()
	rules2.store = store2
	if not rules2.start(CHAPTER):
		_fail("the atomic state test rules did not start: " + str(rules2.errors))
		return
	rules2.join("ann", 1)
	_place_interactive_player(rules2, "ann", "town", door_tile)
	rules2.handle("ann", "use", {"id": door_id}, 1)
	var before_text := FileAccess.get_file_as_string(state_path2)
	store2.fail_before_rename = true
	var failed_save: Dictionary = rules2.handle("ann", "use", {"id": door_id}, 2)
	store2.fail_before_rename = false
	if String(failed_save.get("ignored", "")) != "":
		_fail("a use with a failed state write was refused: " + str(failed_save.get("ignored", "")))
	if FileAccess.get_file_as_string(state_path2) != before_text:
		_fail("a failed state write changed the main state file")
	if not FileAccess.file_exists(state_path2 + ".tmp"):
		_fail("a failed state write left no temporary file to recover")
	var restarted2 = WorldRules.new()
	restarted2.store = store2
	if not restarted2.start(CHAPTER):
		_fail("restart after a failed state write did not start: " + str(restarted2.errors))
	else:
		if not restarted2.interactives.is_open(door_id):
			_fail("restart did not keep the last good open door state")
	if FileAccess.file_exists(state_path2 + ".tmp"):
		_fail("the leftover state temp file was not removed on recovery")
	store2._remove_tree(ProjectSettings.globalize_path(String(temp2.get("dir", ""))))
	# 3. Missing and huge state files fall back without a crash.
	var temp3 := _grant_temp_store()
	var store3 = temp3.store
	var state_path3 := String(store3.root).path_join(WorldInteractives.STATE_NAME)
	var rules3 = WorldRules.new()
	rules3.store = store3
	if not rules3.start(CHAPTER):
		_fail("the missing state test rules did not start: " + str(rules3.errors))
		return
	rules3.join("ann", 1)
	_place_interactive_player(rules3, "ann", "town", door_tile)
	rules3.handle("ann", "use", {"id": door_id}, 1)
	rules3.handle("ann", "use", {"id": door_id}, 2)
	var huge := FileAccess.open(state_path3, FileAccess.WRITE)
	huge.store_string("{\"states\":{\"" + "x".repeat(StoreScript.MAX_JSON_BYTES + 100) + "\"}}")
	huge.close()
	var restarted3 = WorldRules.new()
	restarted3.store = store3
	if not restarted3.start(CHAPTER):
		_fail("restart with a huge state file did not start: " + str(restarted3.errors))
	elif not restarted3.interactives.is_open(door_id):
		_fail("a huge state file did not fall back to the open .bak state")
	store3._remove_tree(ProjectSettings.globalize_path(String(temp3.get("dir", ""))))
	# 4. Missing file on a clean store is the normal first start.
	var temp4 := _grant_temp_store()
	var store4 = temp4.store
	var rules4 = WorldRules.new()
	rules4.store = store4
	if not rules4.start(CHAPTER):
		_fail("a clean store without interactive_state.json did not start: " + str(rules4.errors))
	elif rules4.interactives.is_open(door_id):
		_fail("a clean store did not use the configured starting door state")
	store4._remove_tree(ProjectSettings.globalize_path(String(temp4.get("dir", ""))))


func _test_hardening_event_phase_no_double_apply() -> void:
	var env = WorldEnv.new()
	env.set_time(5, 9 * 60 + 59)
	var rules = WorldRules.new()
	rules.env_override = env
	if not rules.start(CHAPTER):
		_fail("the event phase test rules did not start: " + str(rules.errors))
		return
	var tile := Vector2i(17, 15)
	if rules.ground.count_at(tile, "item-might", "town") != 0:
		_fail("the gather pile appeared before its event window")
	rules.advance_world(1.0)
	if rules.ground.count_at(tile, "item-might", "town") != 1:
		_fail("the gather pile did not appear once at the event start")
	rules.advance_world(1.0)
	if rules.ground.count_at(tile, "item-might", "town") != 1:
		_fail("the gather pile double-applied on the next tick")
	rules.advance_world(120.0)
	if rules.ground.count_at(tile, "item-might", "town") != 0:
		_fail("the gather pile stayed after the event ended")
	# Partial take then a player drop keeps the player's item after event end.
	var env2 = WorldEnv.new()
	env2.set_time(5, 9 * 60 + 59)
	var rules2 = WorldRules.new()
	rules2.env_override = env2
	if not rules2.start(CHAPTER):
		_fail("the gather take test rules did not start: " + str(rules2.errors))
		return
	rules2.join("ann", 1)
	rules2.advance_world(1.0)
	_place_interactive_player(rules2, "ann", "town", tile)
	var took: Dictionary = rules2.handle("ann", "take", {"item": "item-might", "count": 1}, 0)
	if String(took.get("ignored", "")) != "" or rules2.ground.count_at(tile, "item-might", "town") != 0:
		_fail("could not take the event gather pile: " + str(took.get("ignored", "")))
	var dropped: Dictionary = rules2.handle("ann", "drop", {"item": "item-might", "count": 1}, 1)
	if String(dropped.get("ignored", "")) != "" or rules2.ground.count_at(tile, "item-might", "town") != 1:
		_fail("could not drop a player item on the gather tile: " + str(dropped.get("ignored", "")))
	rules2.advance_world(120.0)
	if rules2.ground.count_at(tile, "item-might", "town") != 1:
		_fail("event cleanup removed a player's own dropped item")
	# A big clock jump across inactive days starts the next weekly occurrence fresh.
	var env3 = WorldEnv.new()
	env3.set_time(6, 12 * 60 + 30)
	var rules3 = WorldRules.new()
	rules3.env_override = env3
	if not rules3.start(CHAPTER):
		_fail("the weekly jump test rules did not start: " + str(rules3.errors))
		return
	var creature_id := "event:PLACEHOLDER wild surge@2,2"
	var first_spawn: Dictionary = rules3.creatures.by_id(creature_id)
	if first_spawn.is_empty():
		_fail("the weekly event creature was missing before the clock jump")
	else:
		first_spawn["alive"] = false
	rules3.advance_world(7.0 * 1440.0)
	var next_spawn: Dictionary = rules3.creatures.by_id(creature_id)
	if next_spawn.is_empty() or not bool(next_spawn.get("alive", false)):
		_fail("a large clock jump skipped the next weekly event occurrence")


func _plain_problem(text: String) -> String:
	for i in text.length():
		var code := text.unicode_at(i)
		if code < 0x20 or (code >= 0x7F and code <= 0x9F):
			return "control U+" + str(code)
		if (
			code == 0x061C
			or (code >= 0x200B and code <= 0x200F)
			or (code >= 0x2028 and code <= 0x202E)
			or (code >= 0x2060 and code <= 0x2069)
			or (code >= 0x2500 and code <= 0x259F)
			or code == 0xFEFF
		):
			return "unsafe text U+" + str(code)
	return ""


func _test_command_hardening_identity_and_amounts() -> void:
	var rules = _trade_rules()
	rules.trade.set_inventory("ann", ["item-might", "item-rest"])
	rules.trade.set_inventory("bob", ["item-wits"])
	rules.bank.set_bank("ann", [])
	rules.bank.set_bank("bob", ["item-rest"])
	rules.shop.set_wallet("ann", 200)
	rules.shop.set_wallet("bob", 300)
	var bob_start := JSON.stringify(
		[
			rules.shop.wallet_of("bob"),
			rules.trade.inventory_of("bob"),
			rules.bank.bank_of("bob"),
		]
	)
	# Speech signs the session name, never payload names.
	var said: Dictionary = rules.handle(
		"ann", "say", {"text": "mine", "from": "bob", "name": "bob"}, 0
	)
	var events: Array = said.get("deliver", {}).get("ann", {}).get("events", [])
	if events.size() != 1 or String(events[0].get("from", "")) != "ann":
		_fail("speech was shown as another player: " + str(events))
	# Trade extra keys cannot set the other side, accepts or wallet.
	var totals := _trade_item_totals(rules, ["ann", "bob"])
	var offered: Dictionary = rules.handle(
		"ann",
		"trade_offer",
		{
			"target": "bob",
			"items": ["item-might"],
			"from": "bob",
			"to": "ann",
			"give": ["item-wits"],
			"from_accepted": true,
			"wallet": 0,
		},
		0
	)
	if String(offered.get("ignored", "")) != "":
		_fail("a clean trade offer with extra keys was refused: " + str(offered.get("ignored", "")))
	var state: Dictionary = offered.get("view", {}).get("trade", {})
	if (
		String(state.get("from", "")) != "ann"
		or String(state.get("to", "")) != "bob"
		or state.get("give", []) != ["item-might"]
		or bool(state.get("from_accepted", false))
		or bool(state.get("to_accepted", false))
	):
		_fail("trade extra keys changed the offer: " + str(state))
	if JSON.stringify([rules.shop.wallet_of("bob"), rules.trade.inventory_of("bob"), rules.bank.bank_of("bob")]) != bob_start:
		_fail("a trade offer changed the other player's wallet, items or bank")
	if _trade_item_totals(rules, ["ann", "bob"]) != totals:
		_fail("a trade offer changed item totals")
	rules.handle("bob", "trade_decline", {}, 0)
	# Bank count and name payloads only act on the caller's own items.
	rules.players["ann"]["x"] = WorldBank.BANK_TILE.x
	rules.players["ann"]["y"] = WorldBank.BANK_TILE.y
	var bad_amount: Dictionary = rules.handle(
		"ann",
		"bank_deposit",
		{"item": "item-rest", "count": -5, "name": "bob", "wallet": 300},
		0
	)
	if String(bad_amount.get("ignored", "")) != WorldBank.NOT_NUMBER_LINE:
		_fail("a negative bank count was not refused: " + str(bad_amount.get("ignored", "")))
	var own_deposit: Dictionary = rules.handle(
		"ann", "bank_deposit", {"item": "item-rest", "count": 1, "name": "bob"}, 0
	)
	if String(own_deposit.get("ignored", "")) != "":
		_fail("a bank deposit with an extra name was refused: " + str(own_deposit.get("ignored", "")))
	if rules.bank.count_item("ann", "item-rest") != 1 or JSON.stringify([rules.shop.wallet_of("bob"), rules.trade.inventory_of("bob"), rules.bank.bank_of("bob")]) != bob_start:
		_fail("a bank deposit acted on another player's data")
	# Shop extra wallet, price or name keys are refused and touch no one.
	rules.players["ann"]["x"] = rules.shop_tile().x
	rules.players["ann"]["y"] = rules.shop_tile().y
	var ann_wallet: int = rules.shop.wallet_of("ann")
	var shop_spoof: Dictionary = rules.handle(
		"ann",
		"buy",
		{"item": "item-might", "wallet": 9999, "price": 0, "name": "bob"},
		0
	)
	if String(shop_spoof.get("ignored", "")) != Fight.SERVER_OWNS:
		_fail("a shop buy with wallet or price keys was not refused: " + str(shop_spoof.get("ignored", "")))
	if rules.shop.wallet_of("ann") != ann_wallet or JSON.stringify([rules.shop.wallet_of("bob"), rules.trade.inventory_of("bob"), rules.bank.bank_of("bob")]) != bob_start:
		_fail("a shop buy with forged keys changed a wallet or item")
	# Negative ground counts are refused and move nothing.
	rules.players["ann"]["x"] = 16
	rules.players["ann"]["y"] = 14
	var before_items := JSON.stringify(rules.trade.inventory_of("ann"))
	for action: String in ["drop", "take"]:
		var bad_ground: Dictionary = rules.handle(
			"ann", action, {"item": "item-might", "count": -1}, 0
		)
		if String(bad_ground.get("ignored", "")) != WorldGround.NOT_NUMBER_LINE:
			_fail("a negative " + action + " count was not refused: " + str(bad_ground.get("ignored", "")))
	if JSON.stringify(rules.trade.inventory_of("ann")) != before_items or not rules.ground.view_list().is_empty():
		_fail("a negative ground count changed items or piles")


func _test_command_hardening_text_and_identity() -> void:
	# A character name with newlines, box drawing, a bidi mark or extra length
	# is cleaned to plain text and capped. A box-only name is refused.
	var naming = _rules()
	var raw_name := "eve\n\u2500\u2502\u202e\u200b" + "x".repeat(40)
	var joined: Dictionary = naming.join(raw_name, 3)
	var expected_name := ("eve" + "x".repeat(40)).substr(0, WorldRules.MAX_NAME)
	if joined.is_empty() or String(joined.get("name", "")) != expected_name:
		_fail("a joined name was not cleaned and capped: " + str(joined.get("name", "")))
	if not naming.join("\u2500\u2502\u2028\n", 4).is_empty():
		_fail("a name with only unsafe text joined the world")
	if not naming.players.keys().has(expected_name):
		_fail("the cleaned name did not match the seated player")
	# Speech stays one plain line and keeps another player's name as text.
	var rules = _trade_rules()
	var raw_text := "hello\n\u2500\u2502\u250c\u2510\u2028\u2029\u202e\u200b bob: server line"
	var said: Dictionary = rules.handle("ann", "say", {"text": raw_text}, 0)
	if String(said.get("ignored", "")) != "":
		_fail("plain speech was refused: " + str(said.get("ignored", "")))
	var events: Array = said.get("deliver", {}).get("ann", {}).get("events", [])
	if events.size() != 1:
		_fail("plain speech did not deliver one event: " + str(events))
	else:
		var event: Dictionary = events[0]
		var text := String(event.get("text", ""))
		if String(event.get("from", "")) != "ann":
			_fail("speech did not keep the sender name: " + str(event))
		if _plain_problem(text) != "":
			_fail("speech kept unsafe text: " + _plain_problem(text))
		if text.find("bob: server line") < 0:
			_fail("speech removed another player's name from the text: " + text)
	var box_only: Dictionary = rules.handle(
		"ann", "say", {"text": "\n\u2500\u2502\u2028\u202e\u200b"}, 0
	)
	if String(box_only.get("ignored", "")) != WorldTalk.SAY_BLANK_LINE:
		_fail("a box-only line was not refused as blank: " + str(box_only.get("ignored", "")))
	var capped: Dictionary = rules.handle(
		"ann", "say", {"text": "a".repeat(WorldTalk.LINE_MAX) + "\u2500".repeat(400)}, 0
	)
	if String(capped.get("ignored", "")) != "":
		_fail("a capped line with box drawing was refused: " + str(capped.get("ignored", "")))
	if String(capped.get("deliver", {}).get("ann", {}).get("events", [{}])[0].get("text", "")) != "a".repeat(WorldTalk.LINE_MAX):
		_fail("the capped line did not stay at the plain line limit")
	var too_long: Dictionary = rules.handle(
		"ann", "say", {"text": "a".repeat(WorldTalk.LINE_MAX + 1)}, 0
	)
	if String(too_long.get("ignored", "")) != WorldTalk.SAY_LONG_LINE:
		_fail("an over-limit line was not refused: " + str(too_long.get("ignored", "")))
	# Board notices are plain and capped too.
	rules.owner_name = "ann"
	var notice: Dictionary = rules.handle(
		"ann", "board_add", {"text": "notice\n\u2500\u202e"}, 0
	)
	if String(notice.get("ignored", "")) != "" or rules.board_view().get("notices", []) != ["notice"]:
		_fail("a board notice was not cleaned to plain text: " + str(rules.board_view()))
	var blank_notice: Dictionary = rules.handle("ann", "board_add", {"text": "\u2500\u2028"}, 0)
	if String(blank_notice.get("ignored", "")) != WorldTalk.BOARD_BLANK_LINE:
		_fail("a box-only board notice was not refused as blank: " + str(blank_notice.get("ignored", "")))
	# Trade target and item names are plain, capped and never echoed raw.
	rules.trade.set_inventory("ann", ["item-might"])
	rules.trade.set_inventory("bob", ["item-wits"])
	var offered: Dictionary = rules.handle(
		"ann",
		"trade_offer",
		{"target": "bob\n\u2500\u202e", "items": ["item-might\u2500\n"]},
		0
	)
	if String(offered.get("ignored", "")) != "":
		_fail("a clean trade with unsafe text around the names was refused: " + str(offered.get("ignored", "")))
	var trade_state: Dictionary = offered.get("view", {}).get("trade", {})
	if String(trade_state.get("to", "")) != "bob" or trade_state.get("give", []) != ["item-might"]:
		_fail("the trade state kept unsafe text: " + str(trade_state))
	var overlong_target: Dictionary = rules.handle(
		"ann", "trade_offer", {"target": "b" + "x".repeat(WorldRules.MAX_NAME), "items": ["item-might"]}, 0
	)
	if String(overlong_target.get("ignored", "")) != WorldTrade.NO_PLAYER_LINE:
		_fail("an overlong trade target was not refused: " + str(overlong_target.get("ignored", "")))


func _command_state(rules, names: Array) -> String:
	var state := {
		"party": rules.party.duplicate(true),
		"ground": rules.ground.view_list(),
		"trade": rules.trade.offers.duplicate(true),
		"challenges": rules.challenges.duplicate(true),
		"interactives": rules.interactives.snapshot(),
		"stock": rules.life.shop_stock,
		"players": {},
		"wallets": {},
		"inventories": {},
		"banks": {},
	}
	for raw_name: Variant in names:
		var who := String(raw_name)
		var p: Dictionary = rules.players.get(who, {})
		state["players"][who] = {
			"map": String(p.get("map", "")),
			"x": int(p.get("x", -1)),
			"y": int(p.get("y", -1)),
			"path": rules._tiles_json(p.get("path", [])),
			"page": bool(p.get("page", false)),
			"resting": bool(p.get("resting", false)),
			"work": p.get("work", {}),
			"taken": p.get("interactive_taken", {}),
			"fight_id": String(p.get("fight_id", "")),
			"seq": int(p.get("seq", 0)),
			"online": bool(p.get("online", false)),
			"line": String(p.get("line", "")),
		}
		state["wallets"][who] = rules.shop.wallet_of(who)
		state["inventories"][who] = rules.trade.inventory_of(who).duplicate()
		state["banks"][who] = rules.bank.bank_of(who).duplicate()
	return JSON.stringify(state)


func _refusal_case(
	rules,
	store,
	who: String,
	action: String,
	payload: Dictionary,
	expected: String,
	label: String
) -> void:
	var before := _command_state(rules, ["ann", "bob"])
	var grants_before := _grant_lines(store)
	var answer: Dictionary = rules.handle(who, action, payload, 0)
	if String(answer.get("ignored", "")) != expected:
		_fail(
			label + " gave the wrong refusal: "
			+ str(answer.get("ignored", ""))
			+ " expected "
			+ expected
		)
	if bool(answer.get("changed", false)):
		_fail(label + " marked a change on refusal")
	if _command_state(rules, ["ann", "bob"]) != before:
		_fail(label + " changed state on refusal")
	if _grant_lines(store) != grants_before:
		_fail(label + " wrote a grant line on refusal")


func _test_command_hardening_refusals_change_nothing() -> void:
	var made := _grant_temp_store()
	var store = made["store"]
	var rules = WorldRules.new()
	rules.store = store
	if not rules.start(CHAPTER):
		_fail("the refusal test rules did not start: " + str(rules.errors))
		return
	rules.now_time = 1000.0
	rules.join("ann", 1)
	rules.join("bob", 2)
	rules.players["ann"]["x"] = 16
	rules.players["ann"]["y"] = 14
	rules.players["bob"]["x"] = 17
	rules.players["bob"]["y"] = 14
	rules.trade.set_inventory("ann", ["item-might", "item-rest", "item-nope"])
	rules.trade.set_inventory("bob", ["item-wits"])
	rules.bank.set_bank("ann", ["item-wits"])
	rules.bank.set_bank("bob", ["item-rest"])
	rules.shop.set_wallet("ann", 200)
	rules.shop.set_wallet("bob", 300)
	rules.party["items"] = ["item-might", "item-rest", "item-nope"]
	rules.ground.add_items(Vector2i(16, 14), "item-rest", 2)
	rules.life.shop_stock = 4
	rules.owner_name = "ann"
	# Speech and movement.
	_refusal_case(
		rules, store, "ann", "say", {"text": "\n\u2500\u2028"}, WorldTalk.SAY_BLANK_LINE, "blank say"
	)
	_refusal_case(
		rules,
		store,
		"ann",
		"say",
		{"text": "a".repeat(WorldTalk.LINE_MAX + 1)},
		WorldTalk.SAY_LONG_LINE,
		"long say"
	)
	_refusal_case(
		rules, store, "ann", "walk", {"to": {"x": 6, "y": 5}}, "that tile is blocked", "blocked walk"
	)
	# Board ownership and limits.
	_refusal_case(
		rules, store, "bob", "board_add", {"text": "no"}, WorldTalk.OWNER_ONLY_LINE, "non-owner board add"
	)
	_refusal_case(
		rules,
		store,
		"ann",
		"board_add",
		{"text": "n".repeat(WorldTalk.BOARD_LINE_MAX + 1)},
		WorldTalk.BOARD_LONG_LINE,
		"long board notice"
	)
	# Item use refusal keeps the party log and grant log still.
	_refusal_case(
		rules,
		store,
		"ann",
		"use_item",
		{"item": "item-nope"},
		"There is no item called item-nope.",
		"unknown held item use"
	)
	# Bank refusals away from the bank and at the bank tile.
	rules.players["ann"]["x"] = 2
	rules.players["ann"]["y"] = 25
	_refusal_case(
		rules,
		store,
		"ann",
		"bank_deposit",
		{"item": "item-might", "count": 1},
		WorldBank.NO_BANK_LINE,
		"bank away"
	)
	rules.players["ann"]["x"] = WorldBank.BANK_TILE.x
	rules.players["ann"]["y"] = WorldBank.BANK_TILE.y
	_refusal_case(
		rules,
		store,
		"ann",
		"bank_deposit",
		{"item": "item-might", "count": 0},
		WorldBank.NOT_NUMBER_LINE,
		"bank zero count"
	)
	_refusal_case(
		rules,
		store,
		"ann",
		"bank_deposit",
		{"item": "item-wits", "count": 1},
		WorldBank.NO_ITEM_LINE,
		"bank unheld item"
	)
	_refusal_case(
		rules,
		store,
		"ann",
		"bank_withdraw",
		{"item": "item-might", "count": 1},
		WorldBank.BANK_NO_ITEM_LINE,
		"bank withdraw absent item"
	)
	_refusal_case(
		rules,
		store,
		"ann",
		"bank_withdraw",
		{"item": "item-wits", "count": 99},
		WorldBank.BANK_NO_ITEM_LINE,
		"bank withdraw too many"
	)
	# Work away and on cooldown.
	rules.players["ann"]["x"] = 16
	rules.players["ann"]["y"] = 14
	_refusal_case(
		rules, store, "ann", "work", {}, WorldWork.NO_WORK_LINE, "work away"
	)
	rules.players["ann"]["x"] = rules.work_tile().x
	rules.players["ann"]["y"] = rules.work_tile().y
	rules.players["ann"]["work"] = {"last": rules.now_time}
	_refusal_case(
		rules, store, "ann", "work", {}, WorldWork.TOO_SOON_LINE, "work too soon"
	)
	rules.players["ann"]["work"] = {}
	# Shop refusals.
	rules.players["ann"]["x"] = rules.shop_tile().x
	rules.players["ann"]["y"] = rules.shop_tile().y
	_refusal_case(
		rules,
		store,
		"ann",
		"buy",
		{"item": "item-nope"},
		WorldShop.UNKNOWN_ITEM_LINE,
		"buy unknown item"
	)
	_refusal_case(
		rules,
		store,
		"ann",
		"sell",
		{"item": "item-wits"},
		WorldShop.NO_ITEM_LINE,
		"sell unheld item"
	)
	_refusal_case(
		rules,
		store,
		"ann",
		"sell",
		{"item": "item-nope"},
		WorldShop.UNKNOWN_ITEM_LINE,
		"sell unknown item"
	)
	rules.life.shop_stock = 0
	_refusal_case(
		rules,
		store,
		"ann",
		"buy",
		{"item": "item-might"},
		WorldShop.NO_STOCK_LINE,
		"buy empty stock"
	)
	rules.life.shop_stock = 4
	rules.shop.set_wallet("ann", 0)
	_refusal_case(
		rules,
		store,
		"ann",
		"buy",
		{"item": "item-might"},
		WorldShop.NOT_ENOUGH_MONEY_LINE,
		"buy short money"
	)
	rules.shop.set_wallet("ann", 200)
	# Ground drop and take refusals.
	rules.players["ann"]["x"] = 16
	rules.players["ann"]["y"] = 14
	_refusal_case(
		rules,
		store,
		"ann",
		"drop",
		{"item": "item-might", "count": 0},
		WorldGround.NOT_NUMBER_LINE,
		"drop zero count"
	)
	_refusal_case(
		rules,
		store,
		"ann",
		"drop",
		{"item": "item-wits", "count": 1},
		WorldGround.NO_ITEM_LINE,
		"drop unheld item"
	)
	_refusal_case(
		rules,
		store,
		"ann",
		"take",
		{"item": "item-wits", "count": 1},
		WorldGround.NOTHING_LINE,
		"take absent pile"
	)
	_refusal_case(
		rules,
		store,
		"ann",
		"take",
		{"item": "item-rest", "count": 0},
		WorldGround.NOT_NUMBER_LINE,
		"take zero count"
	)
	var packed: Array = []
	for i in WorldGround.MAX_HELD_ITEMS:
		packed.append("item-might")
	rules.trade.set_inventory("ann", packed)
	_refusal_case(
		rules,
		store,
		"ann",
		"take",
		{"item": "item-rest", "count": 1},
		WorldGround.NO_ROOM_LINE,
		"take with full hands"
	)
	rules.trade.set_inventory("ann", ["item-might", "item-rest", "item-nope"])
	for i in WorldGround.MAX_PILES_PER_TILE:
		rules.ground.add_items(Vector2i(16, 14), "pile-" + str(i), 1)
	_refusal_case(
		rules,
		store,
		"ann",
		"drop",
		{"item": "item-might", "count": 1},
		WorldGround.TILE_FULL_LINE,
		"drop on full tile"
	)
	# Rest refusals away, busy and at full health.
	rules.players["ann"]["x"] = 16
	rules.players["ann"]["y"] = 14
	_refusal_case(
		rules, store, "ann", "rest", {}, WorldRest.NO_REST_LINE, "rest away"
	)
	rules.players["ann"]["x"] = rules.rest_tile().x
	rules.players["ann"]["y"] = rules.rest_tile().y
	rules.players["ann"]["page"] = true
	_refusal_case(
		rules, store, "ann", "rest", {}, "the chapter is open", "rest with chapter open"
	)
	rules.players["ann"]["page"] = false
	var role := String(rules.players["ann"]["role"])
	var saved_health := int(rules.party["health"][role])
	rules.party["health"][role] = rules._full_health("ann")
	_refusal_case(
		rules, store, "ann", "rest", {}, WorldRest.FULL_HEALTH_LINE, "rest at full health"
	)
	rules.party["health"][role] = saved_health
	# Trade and challenge refusals.
	rules.players["ann"]["x"] = 16
	rules.players["ann"]["y"] = 14
	rules.players["bob"]["x"] = 17
	rules.players["bob"]["y"] = 14
	_refusal_case(
		rules,
		store,
		"ann",
		"trade_offer",
		{"target": "ann", "items": ["item-might"]},
		WorldTrade.SELF_LINE,
		"trade self"
	)
	_refusal_case(
		rules,
		store,
		"ann",
		"trade_offer",
		{"target": "bob", "items": ["item-wits"]},
		WorldTrade.NO_ITEM_LINE,
		"trade unheld item"
	)
	_refusal_case(
		rules, store, "ann", "trade_accept", {}, WorldTrade.SAY_ACCEPT_LINE, "trade accept without answer"
	)
	_refusal_case(
		rules, store, "ann", "trade_decline", {}, WorldTrade.NOT_OPEN_LINE, "trade decline without offer"
	)
	_refusal_case(
		rules, store, "ann", "trade_change", {"items": ["item-might"]}, WorldTrade.NOT_OPEN_LINE, "trade change without offer"
	)
	_refusal_case(
		rules,
		store,
		"ann",
		"fight_challenge",
		{"target": "ann"},
		"you cannot challenge yourself",
		"challenge self"
	)
	_refusal_case(
		rules,
		store,
		"ann",
		"fight_challenge",
		{"target": "nobody"},
		"no such player",
		"challenge unknown player"
	)
	_refusal_case(
		rules,
		store,
		"ann",
		"fight_challenge",
		{"target": "bob", "power": 99},
		Fight.SERVER_OWNS,
		"challenge extra number"
	)
	rules.players["bob"]["x"] = 21
	_refusal_case(
		rules,
		store,
		"ann",
		"fight_challenge",
		{"target": "bob"},
		"too far to fight",
		"challenge far player"
	)
	rules.players["bob"]["x"] = 17
	# Creature, interactive and exit refusals.
	_refusal_case(
		rules, store, "ann", "fight_creature", {}, WorldRules.NO_CREATURE_LINE, "creature fight in town"
	)
	_refusal_case(
		rules, store, "ann", "start_fight", {"target": "npc", "health": 99}, Fight.SERVER_OWNS, "training fight extra number"
	)
	_refusal_case(
		rules, store, "ann", "use", {"id": "missing"}, WorldInteractives.BAD_TARGET_LINE, "use missing interactive"
	)
	_refusal_case(
		rules,
		store,
		"ann",
		"use",
		{"id": "a", "target": "b"},
		WorldInteractives.SERVER_OWNS_LINE,
		"use with two targets"
	)
	_refusal_case(
		rules, store, "ann", "use_exit", {"to": "wild"}, WorldRules.SERVER_OWNS_AREAS, "use_exit with payload"
	)
	# A refused walk does not end an open fight for either player.
	var open = _trade_rules()
	open.handle("ann", "fight_challenge", {"target": "bob"}, 0)
	open.handle("bob", "fight_answer", {"accept": true}, 0)
	var fight_before := String(open.players["ann"].get("fight_id", ""))
	if fight_before.is_empty():
		_fail("the open-fight refusal test could not start a fight")
	else:
		var bad_walk: Dictionary = open.handle("ann", "walk", {"to": {"x": 6, "y": 5}}, 0)
		if String(bad_walk.get("ignored", "")) != "that tile is blocked":
			_fail("the blocked fight walk was not refused: " + str(bad_walk.get("ignored", "")))
		if (
			String(open.players["ann"].get("fight_id", "")) != fight_before
			or String(open.players["bob"].get("fight_id", "")) != fight_before
		):
			_fail("a refused walk ended the open fight")
	store._remove_tree(ProjectSettings.globalize_path(String(made.get("dir", ""))))


func _test_command_hardening_privacy() -> void:
	var rules = _trade_rules()
	rules.trade.set_inventory("ann", ["item-might"])
	rules.trade.set_inventory("bob", ["item-wits"])
	rules.bank.set_bank("bob", ["BANK-SECRET-ITEM-42"])
	rules.shop.set_wallet("ann", 12345)
	rules.shop.set_wallet("bob", 987654321)
	rules.players["bob"]["account"] = "ACCOUNT-SECRET-7731"
	rules.players["bob"]["email"] = "bob-secret@example.test"
	rules.players["bob"]["token"] = "TOKEN-SECRET-9911"
	var secrets := [
		"ACCOUNT-SECRET-7731",
		"bob-secret@example.test",
		"TOKEN-SECRET-9911",
		"987654321",
		"BANK-SECRET-ITEM-42",
	]
	var ann_view := rules.view("ann")
	var ann_json := JSON.stringify(ann_view)
	if int(ann_view.get("wallet", -1)) != 12345 or int(ann_view.get("shop", {}).get("wallet", -1)) != 12345:
		_fail("the private view did not show the viewer's own wallet: " + str(ann_view.get("wallet", -1)))
	for secret: String in secrets:
		if ann_json.find(secret) >= 0:
			_fail("a view exposed another player's private data: " + secret)
	var say: Dictionary = rules.handle("ann", "say", {"text": "hello nearby"}, 0)
	for target: String in say.get("deliver", {}):
		var payload := JSON.stringify(say["deliver"][target])
		for secret: String in secrets:
			if payload.find(secret) >= 0:
				_fail("a chat line exposed private data to " + target + ": " + secret)
	rules.owner_name = "ann"
	var board: Dictionary = rules.handle("ann", "board_add", {"text": "plain notice"}, 0)
	for target: String in board.get("deliver", {}):
		var payload := JSON.stringify(board["deliver"][target])
		for secret: String in secrets:
			if payload.find(secret) >= 0:
				_fail("a board update exposed private data to " + target + ": " + secret)
	var offered: Dictionary = rules.handle(
		"ann", "trade_offer", {"target": "bob", "items": ["item-might"]}, 0
	)
	for target: String in offered.get("deliver", {}):
		var payload := JSON.stringify(offered["deliver"][target])
		for secret: String in secrets:
			if payload.find(secret) >= 0:
				_fail("a trade update exposed private data to " + target + ": " + secret)
	rules.handle("bob", "trade_decline", {}, 0)
	var challenged: Dictionary = rules.handle("ann", "fight_challenge", {"target": "bob"}, 0)
	var challenge_json := JSON.stringify(challenged.get("view", {}))
	for secret: String in secrets:
		if challenge_json.find(secret) >= 0:
			_fail("a challenge view exposed private data: " + secret)
	rules.handle("bob", "fight_answer", {"accept": true}, 0)
	var ann_fight_json := JSON.stringify(rules.view("ann"))
	for secret: String in secrets:
		if ann_fight_json.find(secret) >= 0:
			_fail("a fight view exposed private data for ann: " + secret)
	var bob_fight_json := JSON.stringify(rules.view("bob"))
	for secret: String in [
		"ACCOUNT-SECRET-7731", "bob-secret@example.test", "TOKEN-SECRET-9911", "12345", "BANK-SECRET-ITEM-42"
	]:
		if bob_fight_json.find(secret) >= 0:
			_fail("a fight view exposed private data for bob: " + secret)
	rules.handle("ann", "fight_leave", {}, 0)


func _test_command_hardening_races() -> void:
	# Two players take the same pile in the same tick: one winner, one refusal.
	var rules = _ground_rules()
	var tile := Vector2i(16, 14)
	rules.ground.add_items(tile, "item-rest", 1)
	var totals := _ground_totals(rules, ["ann", "bob"])
	var first: Dictionary = rules.handle("ann", "take", {"item": "item-rest", "count": 1}, 0)
	var second: Dictionary = rules.handle("bob", "take", {"item": "item-rest", "count": 1}, 0)
	if String(first.get("ignored", "")) != "":
		_fail("the first same-tick take was refused: " + str(first.get("ignored", "")))
	if String(second.get("ignored", "")) != WorldGround.NOTHING_LINE:
		_fail("the second same-tick take was not refused plainly: " + str(second.get("ignored", "")))
	if rules.trade.count_item("ann", "item-rest") != 1 or rules.trade.count_item("bob", "item-rest") != 0:
		_fail("the same-tick take gave the wrong winner")
	if rules.ground.count_at(tile, "item-rest") != 0 or _ground_totals(rules, ["ann", "bob"]) != totals:
		_fail("the same-tick take duplicated or lost an item")
	# Two full-pile takes in one tick also move the pile once.
	rules.trade.set_inventory("ann", [])
	rules.trade.set_inventory("bob", [])
	rules.ground.add_items(tile, "item-rest", 2)
	totals = _ground_totals(rules, ["ann", "bob"])
	var full_first: Dictionary = rules.handle("ann", "take", {"item": "item-rest", "count": 2}, 0)
	var full_second: Dictionary = rules.handle("bob", "take", {"item": "item-rest", "count": 2}, 0)
	if String(full_first.get("ignored", "")) != "" or String(full_second.get("ignored", "")) != WorldGround.NOTHING_LINE:
		_fail("the full-pile same-tick take did not have one winner")
	if rules.trade.count_item("ann", "item-rest") != 2 or rules.trade.count_item("bob", "item-rest") != 0:
		_fail("the full-pile same-tick take moved the wrong count")
	if _ground_totals(rules, ["ann", "bob"]) != totals:
		_fail("the full-pile same-tick take changed totals")
	# Two players offer to each other in the same tick: one offer opens.
	var trade_rules = _trade_rules()
	trade_rules.trade.set_inventory("ann", ["item-might"])
	trade_rules.trade.set_inventory("bob", ["item-wits"])
	var trade_totals := _trade_item_totals(trade_rules, ["ann", "bob"])
	var ann_offer: Dictionary = trade_rules.handle(
		"ann", "trade_offer", {"target": "bob", "items": ["item-might"]}, 0
	)
	var bob_offer: Dictionary = trade_rules.handle(
		"bob", "trade_offer", {"target": "ann", "items": ["item-wits"]}, 0
	)
	if String(ann_offer.get("ignored", "")) != "" or String(bob_offer.get("ignored", "")) != WorldTrade.ALREADY_OPEN_LINE:
		_fail("two same-tick offers did not resolve to one offer: " + str(bob_offer.get("ignored", "")))
	if trade_rules.trade.offers.size() != 1:
		_fail("two same-tick offers opened more than one trade: " + str(trade_rules.trade.offers.keys()))
	trade_rules.handle("bob", "trade_change", {"items": ["item-wits"]}, 0)
	trade_rules.handle("ann", "trade_accept", {"accept": true}, 0)
	var bob_accept: Dictionary = trade_rules.handle("bob", "trade_accept", {"accept": true}, 0)
	var duplicate_accept: Dictionary = trade_rules.handle(
		"ann", "trade_accept", {"accept": true}, 0
	)
	if String(bob_accept.get("ignored", "")) != "":
		_fail("the second accept of the same-tick trade was refused: " + str(bob_accept.get("ignored", "")))
	if String(duplicate_accept.get("ignored", "")) != WorldTrade.NOT_OPEN_LINE:
		_fail("a duplicate accept after completion was not refused plainly: " + str(duplicate_accept.get("ignored", "")))
	if (
		trade_rules.trade.inventory_of("ann") != ["item-wits"]
		or trade_rules.trade.inventory_of("bob") != ["item-might"]
	):
		_fail("the same-tick trade moved the wrong items")
	if _trade_item_totals(trade_rules, ["ann", "bob"]) != trade_totals:
		_fail("the same-tick trade changed totals")
	if not trade_rules.trade.offers.is_empty():
		_fail("the finished same-tick trade stayed open")


func _p4_move_snapshot(rules, who: String) -> String:
	var p: Dictionary = rules.players[who]
	return JSON.stringify({
		"map": String(p.get("map", "")),
		"x": int(p.get("x", 0)),
		"y": int(p.get("y", 0)),
		"path": p.get("path", []),
		"line": String(p.get("line", "")),
	})


func _test_p4_same_tick_races() -> void:
	var rules = _rules()
	rules.join("ann", 1)
	rules.join("bob", 2)
	var chest: Dictionary = _interactive_for(rules, "town", "chest", "take_once")
	var chest_id := String(chest.get("id", ""))
	var item_id := String((chest.get("effect", {}) as Dictionary).get("item", ""))
	var chest_tile := Vector2i(int(chest.get("x", 0)), int(chest.get("y", 0)))
	_place_interactive_player(rules, "ann", "town", chest_tile)
	_place_interactive_player(rules, "bob", "town", chest_tile)
	var first: Dictionary = rules.handle("ann", "use", {"id": chest_id}, 1)
	var repeated: Dictionary = rules.handle("ann", "use", {"id": chest_id}, 1)
	var second_seq: Dictionary = rules.handle("ann", "use", {"id": chest_id}, 2)
	if String(first.get("ignored", "")) != "" or not bool(first.get("changed", false)):
		_fail("the same-tick chest first use failed: " + str(first.get("ignored", "")))
	if String(repeated.get("ignored", "")) != "repeat":
		_fail("a same-tick repeated chest command was not a repeat: " + str(repeated.get("ignored", "")))
	if String(second_seq.get("ignored", "")) != WorldInteractives.ALREADY_USED_LINE:
		_fail("a same-tick second chest use was not refused: " + str(second_seq.get("ignored", "")))
	if rules.trade.count_item("ann", item_id) != 1:
		_fail("the same-tick chest gave ann a wrong item count: " + str(rules.trade.count_item("ann", item_id)))
	var bob_first: Dictionary = rules.handle("bob", "use", {"id": chest_id}, 1)
	var bob_again: Dictionary = rules.handle("bob", "use", {"id": chest_id}, 2)
	if String(bob_first.get("ignored", "")) != "" or String(bob_again.get("ignored", "")) != WorldInteractives.ALREADY_USED_LINE:
		_fail("the second character did not get exactly one same-tick chest use: " + str(bob_first.get("ignored", "")) + " " + str(bob_again.get("ignored", "")))
	if rules.trade.count_item("bob", item_id) != 1:
		_fail("the same-tick chest gave bob a wrong item count: " + str(rules.trade.count_item("bob", item_id)))
	# Open-only gate: two players in the same tick open it once.
	var gate: Dictionary = _interactive_for(rules, "market_lane", "gate", "open_close")
	var gate_id := String(gate.get("id", ""))
	var gate_tile := Vector2i(int(gate.get("x", 0)), int(gate.get("y", 0)))
	_place_interactive_player(rules, "ann", "market_lane", gate_tile - Vector2i(1, 0))
	_place_interactive_player(rules, "bob", "market_lane", gate_tile - Vector2i(1, 0))
	var gate_first: Dictionary = rules.handle("ann", "use", {"id": gate_id}, 3)
	var gate_second: Dictionary = rules.handle("bob", "use", {"id": gate_id}, 3)
	if String(gate_first.get("ignored", "")) != "" or String(gate_second.get("ignored", "")) != WorldInteractives.ALREADY_OPEN_LINE:
		_fail("two same-tick gate uses did not resolve to one open state: " + str(gate_first.get("ignored", "")) + " " + str(gate_second.get("ignored", "")))
	if not rules.interactives.is_open(gate_id):
		_fail("the same-tick gate uses left it closed")
	# Toggle lever: two same-tick uses stay a clean two-toggle state.
	var lever: Dictionary = _interactive_for(rules, "wood", "lever", "open_close")
	var lever_id := String(lever.get("id", ""))
	var lever_tile := Vector2i(int(lever.get("x", 0)), int(lever.get("y", 0)))
	_place_interactive_player(rules, "ann", "wood", lever_tile)
	_place_interactive_player(rules, "bob", "wood", lever_tile)
	var lever_start: bool = rules.interactives.is_open(lever_id)
	var lever_one: Dictionary = rules.handle("ann", "use", {"id": lever_id}, 4)
	var lever_two: Dictionary = rules.handle("bob", "use", {"id": lever_id}, 4)
	if String(lever_one.get("ignored", "")) != "" or String(lever_two.get("ignored", "")) != "" or rules.interactives.is_open(lever_id) != lever_start:
		_fail("two same-tick lever toggles left an inconsistent state: " + str(lever_one.get("ignored", "")) + " " + str(lever_two.get("ignored", "")))
	# The same player cannot take the campfire rest bonus twice in one clock minute.
	var campfire: Dictionary = _interactive_for(rules, "wild", "campfire", "rest_bonus")
	if campfire.is_empty():
		_fail("the P4 race test found no wild campfire")
		return
	var camp_id := String(campfire.get("id", ""))
	var bonus := int((campfire.get("effect", {}) as Dictionary).get("health", 1))
	var role := String(rules.players["ann"].get("role", ""))
	var full: int = rules._full_health("ann")
	rules.party["health"][role] = maxi(1, full - bonus * 3)
	_place_interactive_player(rules, "ann", "wild", Vector2i(int(campfire.get("x", 0)), int(campfire.get("y", 0))))
	var camp_before: int = rules._health_of("ann")
	var camp_one: Dictionary = rules.handle("ann", "use", {"id": camp_id}, 5)
	var camp_after_one: int = rules._health_of("ann")
	var camp_two: Dictionary = rules.handle("ann", "use", {"id": camp_id}, 6)
	if String(camp_one.get("ignored", "")) != "" or camp_after_one != camp_before + bonus:
		_fail("the campfire first use did not heal once: " + str(camp_one.get("ignored", "")))
	elif String(camp_two.get("ignored", "")) != WorldInteractives.ALREADY_USED_LINE or rules._health_of("ann") != camp_after_one:
		_fail("the campfire rest bonus was allowed twice in one clock minute: " + str(camp_two.get("ignored", "")))
	# The gather event pile cannot be taken after the event window ends on that tick.
	var gather_rules = _rules()
	var gather_effect: Dictionary = _p4_gather_effect(gather_rules)
	var gather_tile := Vector2i(int(gather_effect.get("x", 0)), int(gather_effect.get("y", 0)))
	var gather_item := String(gather_effect.get("item", ""))
	var end_env = WorldEnv.new()
	end_env.set_time(5, 11 * 60 + 59)
	gather_rules = WorldRules.new()
	gather_rules.env_override = end_env
	if not gather_rules.start(CHAPTER):
		_fail("the P4 gather boundary rules did not start: " + str(gather_rules.errors))
	else:
		gather_rules.join("ann", 1)
		_place_interactive_player(gather_rules, "ann", "town", gather_tile)
		gather_rules.advance_world(1.0)
		var late_take: Dictionary = gather_rules.handle("ann", "take", {"item": gather_item, "count": 1}, 0)
		if String(late_take.get("ignored", "")) != WorldGround.NOTHING_LINE or gather_rules.trade.count_item("ann", gather_item) != 0:
			_fail("the gather pile was taken after the window ended on the same tick: " + str(late_take.get("ignored", "")))



func _p4_expect_refused(rules, who: String, action: String, payload: Dictionary, seq: int, label: String, line_needle := "") -> void:
	var before := _p4_move_snapshot(rules, who)
	var answer: Dictionary = rules.handle(who, action, payload, seq)
	var ignored := String(answer.get("ignored", ""))
	if ignored.is_empty():
		_fail("P4 refusal accepted: " + label)
	elif ignored.find("\n") >= 0:
		_fail("P4 refusal line is not one line: " + label + " " + ignored)
	if not line_needle.is_empty() and ignored.find(line_needle) < 0:
		_fail("P4 refusal line is wrong for " + label + ": " + ignored)
	if _p4_move_snapshot(rules, who) != before:
		_fail("P4 refusal changed state: " + label + " before " + before + " after " + _p4_move_snapshot(rules, who))


func _test_p4_movement_refusals() -> void:
	var env = WorldEnv.new()
	env.set_time(1, 9 * 60)
	var rules = WorldRules.new()
	rules.env_override = env
	if not rules.start(CHAPTER):
		_fail("the P4 movement rules did not start: " + str(rules.errors))
		return
	rules.join("ann", 1)
	rules.join("bob", 2)
	_place_interactive_player(rules, "ann", "town", Vector2i(16, 15))
	_place_interactive_player(rules, "bob", "town", Vector2i(17, 14))
	var seq := 1
	# Another player's tile is blocked and nothing changes.
	_p4_expect_refused(rules, "ann", "walk", {"to": {"x": 17, "y": 14}}, seq, "walk into another player", "blocked")
	seq += 1
	# A townsperson's work tile at 16,14 is blocked, and no path crosses it.
	_p4_expect_refused(rules, "ann", "walk", {"to": {"x": 16, "y": 14}}, seq, "walk into a townsperson", "blocked")
	seq += 1
	var around: Dictionary = rules.handle("ann", "walk", {"to": {"x": 17, "y": 12}}, seq)
	seq += 1
	if String(around.get("ignored", "")) != "":
		_fail("the walk around a person was refused: " + str(around.get("ignored", "")))
	var guard := 0
	while not (rules.players["ann"].get("path", []) as Array).is_empty() and guard < 40:
		guard += 1
		rules.step()
		if int(rules.players["ann"].get("x", 0)) == 16 and int(rules.players["ann"].get("y", 0)) == 14:
			_fail("a path stepped onto the townsperson tile")
		if int(rules.players["ann"].get("x", 0)) == 17 and int(rules.players["ann"].get("y", 0)) == 14:
			_fail("a path stepped onto another player's tile")
	if int(rules.players["ann"].get("x", 0)) != 17 or int(rules.players["ann"].get("y", 0)) != 12:
		_fail("the walk around a person did not arrive")
	# A closed door is blocked until it is opened from reach.
	_place_interactive_player(rules, "ann", "town", Vector2i(9, 11))
	_p4_expect_refused(rules, "ann", "walk", {"to": {"x": 9, "y": 10}}, seq, "walk into a closed door", "blocked")
	seq += 1
	var door: Dictionary = _interactive_for(rules, "town", "door", "open_close")
	var opened: Dictionary = rules.handle("ann", "use", {"id": String(door.get("id", ""))}, seq)
	seq += 1
	if String(opened.get("ignored", "")) != "":
		_fail("the P4 door did not open from reach: " + str(opened.get("ignored", "")))
	# A closed gate is blocked in the market lane and opens once.
	_place_interactive_player(rules, "ann", "market_lane", Vector2i(19, 7))
	var gate: Dictionary = _interactive_for(rules, "market_lane", "gate", "open_close")
	var gate_tile := Vector2i(int(gate.get("x", 0)), int(gate.get("y", 0)))
	_p4_expect_refused(rules, "ann", "walk", {"to": {"x": gate_tile.x, "y": gate_tile.y}}, seq, "walk into a closed gate", "blocked")
	seq += 1
	var gate_opened: Dictionary = rules.handle("ann", "use", {"id": String(gate.get("id", ""))}, seq)
	seq += 1
	if String(gate_opened.get("ignored", "")) != "":
		_fail("the P4 market gate did not open from reach: " + str(gate_opened.get("ignored", "")))
	# Fake map payloads, wrong coordinate types and bounds are refused with no change.
	_place_interactive_player(rules, "ann", "town", Vector2i(16, 15))
	_p4_expect_refused(rules, "ann", "walk", {"to": {"x": 16, "y": 13}, "map": "wild"}, seq, "walk with extra map payload", WorldRules.SERVER_OWNS_AREAS)
	seq += 1
	_p4_expect_refused(rules, "ann", "walk", {"to": {"x": 16, "y": 13, "map": "wild"}}, seq, "walk with tile map key", WorldRules.SERVER_OWNS_AREAS)
	seq += 1
	_p4_expect_refused(rules, "ann", "walk", {"to": {"x": "16", "y": 13}}, seq, "walk with text x", "no tile")
	seq += 1
	_p4_expect_refused(rules, "ann", "walk", {"to": {"x": 16.5, "y": 13}}, seq, "walk with fractional x", "no tile")
	seq += 1
	_p4_expect_refused(rules, "ann", "walk", {"to": {"x": 999, "y": 999}}, seq, "walk out of bounds", "blocked")
	seq += 1
	# Step rechecks the next tile for bounds, people and closed doors.
	_place_interactive_player(rules, "ann", "town", Vector2i(16, 15))
	rules.players["bob"]["x"] = 16
	rules.players["bob"]["y"] = 14
	rules.players["bob"]["path"] = []
	rules.players["ann"]["path"] = [Vector2i(16, 14)]
	var before_step := _p4_move_snapshot(rules, "ann")
	rules.step()
	if int(rules.players["ann"].get("x", 0)) == 16 and int(rules.players["ann"].get("y", 0)) == 14:
		_fail("a server step landed on another player's tile")
	if not (rules.players["ann"].get("path", []) as Array).is_empty():
		_fail("a blocked server step kept walking")
	if String(rules.players["ann"].get("line", "")).is_empty():
		_fail("a blocked server step gave no plain line")
	_place_interactive_player(rules, "ann", "town", Vector2i(16, 15))
	rules.players["ann"]["path"] = [Vector2i(40, 15)]
	rules.step()
	if int(rules.players["ann"].get("x", 0)) == 40:
		_fail("a server step walked out of bounds")
	_place_interactive_player(rules, "ann", "town", Vector2i(9, 11))
	var closed_door: Dictionary = _interactive_for(rules, "town", "door", "open_close")
	var door_id := String(closed_door.get("id", ""))
	# close the town door again if it was opened above.
	if rules.interactives.is_open(door_id):
		rules.interactives.set_open(door_id, false)
	rules.players["ann"]["path"] = [Vector2i(9, 10)]
	rules.step()
	if int(rules.players["ann"].get("x", 0)) == 9 and int(rules.players["ann"].get("y", 0)) == 10:
		_fail("a server step walked into a closed door")


func _p4_gather_effect(rules) -> Dictionary:
	for event: Dictionary in rules.world_events.entries:
		if String(event.get("id", "")) != "PLACEHOLDER gather day":
			continue
		for raw_effect: Variant in event.get("effects", []):
			var effect: Dictionary = raw_effect
			if String(effect.get("kind", "")) == "gather_node":
				return effect
	return {}


func _test_p4_event_persistence_and_boundary() -> void:
	var temp := _grant_temp_store()
	var store = temp.store
	var effect: Dictionary = _p4_gather_effect(_rules())
	if effect.is_empty():
		_fail("the P4 gather test found no gather effect")
		store._remove_tree(ProjectSettings.globalize_path(String(temp.get("dir", ""))))
		return
	var tile := Vector2i(int(effect.get("x", 0)), int(effect.get("y", 0)))
	var item_id := String(effect.get("item", ""))
	var count := int(effect.get("count", 1))
	var env = WorldEnv.new()
	env.set_time(5, 10 * 60 + 30)
	var rules = WorldRules.new()
	rules.store = store
	rules.env_override = env
	if not rules.start(CHAPTER):
		_fail("the P4 gather restart rules did not start: " + str(rules.errors))
		store._remove_tree(ProjectSettings.globalize_path(String(temp.get("dir", ""))))
		return
	if rules.ground.count_at(tile, item_id, WorldRules.TOWN_MAP) != count:
		_fail("the P4 gather node did not appear at its configured tile")
	rules.join("ann", 1)
	_place_interactive_player(rules, "ann", "town", tile)
	var before: int = rules.trade.count_item("ann", item_id)
	var took: Dictionary = rules.handle("ann", "take", {"item": item_id, "count": count}, 0)
	if String(took.get("ignored", "")) != "" or rules.trade.count_item("ann", item_id) != before + count:
		_fail("the P4 gather pile could not be taken: " + str(took.get("ignored", "")))
	if rules.ground.count_at(tile, item_id, WorldRules.TOWN_MAP) != 0:
		_fail("the P4 gather pile stayed after the take")
	# Relog keeps the taken pile gone and grants nothing again.
	rules.leave("ann")
	rules.join("ann", 2)
	_place_interactive_player(rules, "ann", "town", tile)
	var relog_take: Dictionary = rules.handle("ann", "take", {"item": item_id, "count": count}, 0)
	if String(relog_take.get("ignored", "")) != WorldGround.NOTHING_LINE:
		_fail("relog let the same gather pile be taken twice: " + str(relog_take.get("ignored", "")))
	if rules.trade.count_item("ann", item_id) != before + count:
		_fail("relog gathered the item twice")
	# A server restart keeps the taken gather pile gone.
	var env_two = WorldEnv.new()
	env_two.set_time(5, 10 * 60 + 30)
	var again = WorldRules.new()
	again.store = store
	again.env_override = env_two
	if not again.start(CHAPTER):
		_fail("the P4 gather restart second start failed: " + str(again.errors))
	elif again.ground.count_at(tile, item_id, WorldRules.TOWN_MAP) != 0:
		_fail("server restart rebuilt a gather pile that was already taken")
	else:
		again.join("bob", 3)
		_place_interactive_player(again, "bob", "town", tile)
		var restart_take: Dictionary = again.handle("bob", "take", {"item": item_id, "count": count}, 0)
		if String(restart_take.get("ignored", "")) != WorldGround.NOTHING_LINE or again.trade.count_item("bob", item_id) != 0:
			_fail("restart let the taken gather pile grant the item again: " + str(restart_take.get("ignored", "")))
	# A defeated event creature stays defeated through a restart in the same occurrence.
	var surge_env = WorldEnv.new()
	surge_env.set_time(6, 12 * 60 + 30)
	var surge = WorldRules.new()
	surge.store = store
	surge.env_override = surge_env
	if not surge.start(CHAPTER):
		_fail("the P4 surge rules did not start: " + str(surge.errors))
	else:
		surge.join("ann", 1)
		surge.fixed_fight_seed = 7
		var event_id := "event:PLACEHOLDER wild surge@2,2"
		if surge.creatures.by_id(event_id).is_empty():
			_fail("the P4 wild surge event creature is missing")
		else:
			_place_interactive_player(surge, "ann", WorldRules.WILD_MAP, Vector2i(2, 1))
			var started: Dictionary = surge.handle("ann", "fight_creature", {}, 0)
			if String(started.get("ignored", "")) != "" or String(surge.players["ann"].get("fight_id", "")) == "":
				_fail("the P4 event creature fight did not start: " + str(started.get("ignored", "")))
			else:
				var won := _win_creature_fight(surge, "ann")
				surge.handle("ann", "fight_close", {}, 0)
				if not won:
					_fail("the P4 event creature fight did not end in a win")
				else:
					surge.save_all()
					var surge_again = WorldRules.new()
					var surge_env_two = WorldEnv.new()
					surge_env_two.set_time(6, 12 * 60 + 30)
					surge_again.store = store
					surge_again.env_override = surge_env_two
					if not surge_again.start(CHAPTER):
						_fail("the P4 surge restart did not start: " + str(surge_again.errors))
					else:
						var left: Dictionary = surge_again.creatures.by_id(event_id)
						if not left.is_empty() and bool(left.get("alive", true)):
							_fail("server restart brought a defeated event creature back in the same occurrence")
	# The rest event bonus does not apply on a tick after the event window ends.
	var rest_env = WorldEnv.new()
	rest_env.set_time(1, 21 * 60 + 59)
	var rest_rules = WorldRules.new()
	rest_rules.env_override = rest_env
	if rest_rules.start(CHAPTER):
		rest_rules.join("ann", 1)
		var role := String(rest_rules.players["ann"].get("role", ""))
		var full: int = rest_rules._full_health("ann")
		rest_rules.party["health"][role] = maxi(1, full - 10)
		_place_interactive_player(rest_rules, "ann", "town", WorldRest.REST_TILE)
		rest_rules.handle("ann", "rest", {}, 0)
		var before_health: int = rest_rules._health_of("ann")
		rest_rules.advance_world(1.0)
		var gained: int = rest_rules._health_of("ann") - before_health
		var base_gain := WorldRest.health_per_tick(rest_rules.rest_config)
		if gained > base_gain:
			_fail("the rest event bonus applied after its window ended: gained " + str(gained) + " base " + str(base_gain))
	else:
		_fail("the P4 rest boundary rules did not start: " + str(rest_rules.errors))
	store._remove_tree(ProjectSettings.globalize_path(String(temp.get("dir", ""))))


func _p4_expect_single_config_error(rules, started: bool, file_name: String, needle: String, label: String) -> void:
	if started:
		_fail("P4 malformed config started the server: " + label)
		return
	if rules.errors.size() != 1:
		_fail("P4 malformed config did not give one plain line for " + label + ": " + str(rules.errors))
		return
	var line := String(rules.errors[0])
	if line.is_empty() or line.find("\n") >= 0 or line.find("\r") >= 0:
		_fail("P4 malformed config error is not one line for " + label + ": " + line)
	if line.find(file_name) < 0:
		_fail("P4 malformed config error does not name " + file_name + " for " + label + ": " + line)
	if not needle.is_empty() and line.find(needle) < 0:
		_fail("P4 malformed config error does not name entry " + needle + " for " + label + ": " + line)
	if rules.world_events != null or not rules.maps.is_empty() or rules.interactives != null or rules.areas != null:
		_fail("P4 malformed config left a half-loaded world: " + label)


func _write_temp_areas(text: String) -> String:
	var path := "user://areas_bad_" + str(Time.get_ticks_usec()) + ".json"
	var handle := FileAccess.open(path, FileAccess.WRITE)
	if handle != null:
		handle.store_string(text)
		handle.close()
	return path


func _test_p4_malformed_config_single_line() -> void:
	var events_valid: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://world/events.json"))
	var event_cases: Array = []
	var bad: Dictionary = events_valid.duplicate(true)
	((bad["events"] as Array)[0] as Dictionary)["kind"] = "weather"
	event_cases.append(["event unknown kind", JSON.stringify(bad), String((bad["events"] as Array)[0].get("id", ""))])
	bad = events_valid.duplicate(true)
	((bad["events"] as Array)[0] as Dictionary)["kind"] = 7
	event_cases.append(["event wrong kind type", JSON.stringify(bad), String((bad["events"] as Array)[0].get("id", ""))])
	bad = events_valid.duplicate(true)
	((bad["events"] as Array)[0] as Dictionary).erase("effects")
	event_cases.append(["event missing effects", JSON.stringify(bad), String((bad["events"] as Array)[0].get("id", ""))])
	bad = events_valid.duplicate(true)
	((bad["events"] as Array)[1] as Dictionary)["id"] = String((bad["events"] as Array)[0].get("id", ""))
	event_cases.append(["event duplicate id", JSON.stringify(bad), String((bad["events"] as Array)[0].get("id", ""))])
	bad = events_valid.duplicate(true)
	((bad["events"] as Array)[0] as Dictionary)["windows"] = [{"type": "daily", "start": "20:00", "end": "19:00"}]
	event_cases.append(["event end before start", JSON.stringify(bad), String((bad["events"] as Array)[0].get("id", ""))])
	bad = events_valid.duplicate(true)
	((bad["events"] as Array)[0] as Dictionary)["id"] = 42
	event_cases.append(["event wrong id type", JSON.stringify(bad), "entry #"])
	for raw_case: Variant in event_cases:
		var entry: Array = raw_case
		var path := _write_temp_events(String(entry[1]))
		var rules = WorldRules.new()
		rules.events_path = path
		var started: bool = rules.start(CHAPTER)
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
		_p4_expect_single_config_error(rules, started, "events.json", String(entry[2]), String(entry[0]))
	var areas_valid: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://world/areas.json"))
	var area_cases: Array = []
	bad = areas_valid.duplicate(true)
	((bad["areas"] as Array)[0] as Dictionary).erase("file")
	area_cases.append(["area missing file field", JSON.stringify(bad), String((bad["areas"] as Array)[0].get("id", ""))])
	bad = areas_valid.duplicate(true)
	((bad["areas"] as Array)[1] as Dictionary)["id"] = String((bad["areas"] as Array)[2].get("id", ""))
	area_cases.append(["area duplicate id", JSON.stringify(bad), String((bad["areas"] as Array)[2].get("id", ""))])
	bad = areas_valid.duplicate(true)
	((bad["areas"] as Array)[0] as Dictionary)["exits"][0]["to"] = "nowhere"
	area_cases.append(["area exit to missing map", JSON.stringify(bad), String((bad["areas"] as Array)[0].get("id", ""))])
	bad = areas_valid.duplicate(true)
	((bad["areas"] as Array)[1] as Dictionary)["creature_spawns"][0]["x"] = 999
	area_cases.append(["area spawn out of bounds", JSON.stringify(bad), String((bad["areas"] as Array)[1].get("id", ""))])
	bad = areas_valid.duplicate(true)
	((bad["areas"] as Array)[0] as Dictionary)["name"] = 17
	area_cases.append(["area wrong type field", JSON.stringify(bad), String((bad["areas"] as Array)[0].get("id", ""))])
	for raw_case: Variant in area_cases:
		var entry: Array = raw_case
		var path := _write_temp_areas(String(entry[1]))
		var rules = WorldRules.new()
		rules.areas_path = path
		var started: bool = rules.start(CHAPTER)
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
		_p4_expect_single_config_error(rules, started, "areas.json", String(entry[2]), String(entry[0]))
	var inter_valid: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://world/interactives.json"))
	var inter_cases: Array = []
	bad = inter_valid.duplicate(true)
	((bad["interactives"] as Array)[0] as Dictionary)["label"] = 42
	inter_cases.append(["interactive wrong label type", JSON.stringify(bad), String((bad["interactives"] as Array)[0].get("id", ""))])
	bad = inter_valid.duplicate(true)
	((bad["interactives"] as Array)[0] as Dictionary).erase("effect")
	inter_cases.append(["interactive missing effect", JSON.stringify(bad), String((bad["interactives"] as Array)[0].get("id", ""))])
	bad = inter_valid.duplicate(true)
	((bad["interactives"] as Array)[0] as Dictionary)["kind"] = "fountain"
	inter_cases.append(["interactive unknown kind", JSON.stringify(bad), String((bad["interactives"] as Array)[0].get("id", ""))])
	bad = inter_valid.duplicate(true)
	((bad["interactives"] as Array)[1] as Dictionary)["id"] = String((bad["interactives"] as Array)[0].get("id", ""))
	inter_cases.append(["interactive duplicate id", JSON.stringify(bad), String((bad["interactives"] as Array)[0].get("id", ""))])
	for raw_case: Variant in inter_cases:
		var entry: Array = raw_case
		var path := _write_temp_interactives(String(entry[1]))
		var rules = WorldRules.new()
		rules.interactives_path = path
		var started: bool = rules.start(CHAPTER)
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
		_p4_expect_single_config_error(rules, started, "interactives.json", String(entry[2]), String(entry[0]))


func _test_p4_no_state_leaks() -> void:
	var temp := _grant_temp_store()
	var store = temp.store
	var rules = _rules()
	rules.store = store
	rules.join("ann", 1)
	rules.join("bob", 2)
	rules.players["ann"]["character"] = "char-0000000000000010"
	rules.players["bob"]["character"] = "char-0000000000000011"
	var chest: Dictionary = _interactive_for(rules, "town", "chest", "take_once")
	var chest_id := String(chest.get("id", ""))
	var item_id := String((chest.get("effect", {}) as Dictionary).get("item", ""))
	var chest_tile := Vector2i(int(chest.get("x", 0)), int(chest.get("y", 0)))
	_place_interactive_player(rules, "ann", "town", chest_tile)
	_place_interactive_player(rules, "bob", "wild", Vector2i(2, 1))
	var bob_view_before: Dictionary = rules.view("bob")
	var ann_use: Dictionary = rules.handle("ann", "use", {"id": chest_id}, 1)
	if String(ann_use.get("ignored", "")) != "":
		_fail("the P4 leak chest use failed: " + str(ann_use.get("ignored", "")))
	var bob_view: Dictionary = rules.view("bob")
	if String(bob_view.get("map", "")) != "wild" or int(bob_view.get("you", {}).get("x", 0)) != 2 or int(bob_view.get("you", {}).get("y", 0)) != 1:
		_fail("another player's map position changed the viewing player's position: " + str(bob_view.get("you", {})))
	if JSON.stringify(bob_view.get("interactives", [])).find(chest_id) >= 0:
		_fail("another player's interactive state appeared in bob's view")
	if JSON.stringify(bob_view.get("interactives", [])).find("\"taken\"") >= 0:
		_fail("a taken state from another map appeared in bob's view")
	if rules.trade.count_item("bob", item_id) != 0:
		_fail("the chest item leaked into bob's inventory")
	rules.save_all()
	var bob_doc: Dictionary = store.load_character("char-0000000000000011")
	if String(bob_doc.get("map", "")) != "wild" or int(bob_doc.get("x", 0)) != 2 or int(bob_doc.get("y", 0)) != 1:
		_fail("bob's save carries ann's map position: " + str(bob_doc.get("map", "")) + " " + str(bob_doc.get("x", 0)) + "," + str(bob_doc.get("y", 0)))
	if JSON.stringify(bob_doc.get("interactive_taken", [])).find(chest_id) >= 0:
		_fail("bob's save carries ann's chest taken state: " + str(bob_doc.get("interactive_taken", [])))
	if JSON.stringify(bob_doc.get("inventory", [])).find(item_id) >= 0:
		_fail("bob's save carries ann's chest item: " + str(bob_doc.get("inventory", [])))
	var ann_doc: Dictionary = store.load_character("char-0000000000000010")
	if String(ann_doc.get("map", "")) != "town" or JSON.stringify(ann_doc.get("interactive_taken", [])).find(chest_id) < 0:
		_fail("ann's save lost ann's own chest state")
	# An event rest tick heals only the resting player and never touches bob's view or save.
	var env = WorldEnv.new()
	env.set_time(1, 19 * 60 + 30)
	var event_rules = WorldRules.new()
	event_rules.store = store
	event_rules.env_override = env
	if not event_rules.start(CHAPTER):
		_fail("the P4 leak event rules did not start: " + str(event_rules.errors))
	else:
		event_rules.join("ann", 1)
		event_rules.join("bob", 2)
		event_rules.players["ann"]["character"] = "char-0000000000000012"
		event_rules.players["bob"]["character"] = "char-0000000000000013"
		var ann_role := String(event_rules.players["ann"].get("role", ""))
		var bob_role := String(event_rules.players["bob"].get("role", ""))
		var full: int = event_rules._full_health("bob")
		event_rules.party["health"][ann_role] = maxi(1, full - 10)
		event_rules.party["health"][bob_role] = maxi(1, full - 10)
		var bob_health := int(event_rules.party["health"][bob_role])
		var bob_before: Dictionary = event_rules.view("bob")
		_place_interactive_player(event_rules, "ann", "town", WorldRest.REST_TILE)
		_place_interactive_player(event_rules, "bob", "wild", Vector2i(2, 1))
		event_rules.handle("ann", "rest", {}, 0)
		event_rules.advance_world(1.0)
		if int(event_rules.party["health"][bob_role]) != bob_health:
			_fail("ann's event rest bonus changed bob's health")
		var bob_after: Dictionary = event_rules.view("bob")
		if int(bob_after.get("health", 0)) != int(bob_before.get("health", 0)):
			_fail("ann's event rest bonus appeared in bob's view health")
		event_rules.save_all()
		var bob_event_doc: Dictionary = store.load_character("char-0000000000000013")
		var saved_bob_health := int((bob_event_doc.get("party", {}).get("health", {}) as Dictionary).get(bob_role, -1))
		if saved_bob_health != bob_health:
			_fail("ann's event rest bonus changed bob's saved health: " + str(saved_bob_health))
		if String(bob_event_doc.get("map", "")) != "wild" or int(bob_event_doc.get("x", 0)) != 2 or int(bob_event_doc.get("y", 0)) != 1:
			_fail("bob's event save carries ann's map position")
	store._remove_tree(ProjectSettings.globalize_path(String(temp.get("dir", ""))))


func _p4_view_schema_errors(view: Dictionary) -> Array:
	var out: Array = []
	if typeof(view.get("map", null)) != TYPE_STRING or String(view.get("map", "")).is_empty():
		out.append("map")
	if typeof(view.get("map_name", null)) != TYPE_STRING:
		out.append("map_name")
	if typeof(view.get("exits", null)) != TYPE_ARRAY:
		out.append("exits")
	else:
		for raw_exit: Variant in view.get("exits", []):
			if typeof(raw_exit) != TYPE_DICTIONARY:
				out.append("exit entry")
				continue
			for key: String in ["x", "y", "to", "to_name"]:
				if not (raw_exit as Dictionary).has(key):
					out.append("exits[]" + key)
	if typeof(view.get("interactives", null)) != TYPE_ARRAY:
		out.append("interactives")
	else:
		for raw_entry: Variant in view.get("interactives", []):
			if typeof(raw_entry) != TYPE_DICTIONARY:
				out.append("interactive entry")
				continue
			for key: String in ["id", "kind", "map", "x", "y", "label", "description", "state"]:
				if not (raw_entry as Dictionary).has(key):
					out.append("interactives[]" + key)
	var raw_events: Variant = view.get("events", null)
	if typeof(raw_events) != TYPE_DICTIONARY:
		out.append("events")
	else:
		var events: Dictionary = raw_events
		if typeof(events.get("active", null)) != TYPE_ARRAY:
			out.append("events.active")
		else:
			for raw_event: Variant in events.get("active", []):
				if typeof(raw_event) != TYPE_DICTIONARY:
					out.append("event active entry")
					continue
				for key: String in ["id", "name", "description", "kind", "effects", "spans"]:
					if not (raw_event as Dictionary).has(key):
						out.append("events.active[]" + key)
		if typeof(events.get("next", null)) != TYPE_DICTIONARY:
			out.append("events.next")
		else:
			for key: String in ["id", "name", "description", "kind", "start_day", "start_minute", "starts_at", "in_minutes"]:
				if not (events.get("next", {}) as Dictionary).has(key):
					out.append("events.next." + key)
		if typeof(events.get("announce_before_minutes", null)) != TYPE_INT and typeof(events.get("announce_before_minutes", null)) != TYPE_FLOAT:
			out.append("events.announce_before_minutes")
	if typeof(view.get("you", null)) != TYPE_DICTIONARY or not (view.get("you", {}) as Dictionary).has("x") or not (view.get("you", {}) as Dictionary).has("y"):
		out.append("you")
	return out


func _test_p4_view_contract_drift() -> void:
	var env = WorldEnv.new()
	env.set_time(5, 10 * 60 + 30)
	var rules = WorldRules.new()
	rules.env_override = env
	if not rules.start(CHAPTER):
		_fail("the P4 drift rules did not start: " + str(rules.errors))
		return
	rules.join("ann", 1)
	var sign_entry: Dictionary = _interactive_for(rules, "town", "sign", "read_text")
	_place_interactive_player(rules, "ann", "town", Vector2i(int(sign_entry.get("x", 0)), int(sign_entry.get("y", 0))))
	var view: Dictionary = rules.view("ann")
	var errors := _p4_view_schema_errors(view)
	if not errors.is_empty():
		_fail("the server view does not hold the P4 fields: " + str(errors))
	var active: Array = view.get("events", {}).get("active", [])
	if active.is_empty():
		_fail("the P4 drift view has no active event to check")
	if (view.get("events", {}).get("next", {}) as Dictionary).is_empty():
		_fail("the P4 drift view has no next event to check")
	if (view.get("interactives", []) as Array).is_empty():
		_fail("the P4 drift view has no interactive to check")
	# Self-mutation: missing or renamed fields must fail the same schema check.
	var removed := [
		"map",
		["map_name"],
		["exits"],
		["exits", 0, "to_name"],
		["interactives"],
		["interactives", 0, "map"],
		["interactives", 0, "state"],
		["events"],
		["events", "active"],
		["events", "active", 0, "kind"],
		["events", "active", 0, "effects"],
		["events", "next"],
		["events", "next", "starts_at"],
		["events", "announce_before_minutes"],
	]
	for path: Variant in removed:
		var broken: Dictionary = view.duplicate(true)
		if typeof(path) == TYPE_STRING:
			broken.erase(String(path))
		elif (path as Array).size() == 1:
			broken.erase(String((path as Array)[0]))
		elif (path as Array).size() == 2:
			(broken[(path as Array)[0]] as Dictionary).erase(String((path as Array)[1]))
		elif (path as Array).size() == 3:
			if typeof((path as Array)[1]) == TYPE_INT:
				var arr: Array = broken[(path as Array)[0]]
				(arr[int((path as Array)[1])] as Dictionary).erase(String((path as Array)[2]))
			else:
				var inner: Dictionary = (broken[(path as Array)[0]] as Dictionary)[(path as Array)[1]]
				inner.erase(String((path as Array)[2]))
		else:
			var list: Array = (broken[(path as Array)[0]] as Dictionary)[(path as Array)[1]]
			(list[int((path as Array)[2])] as Dictionary).erase(String((path as Array)[3]))
		if _p4_view_schema_errors(broken).is_empty():
			_fail("the P4 schema drift check missed a removed or renamed field: " + str(path))
	# Contract fields must list every field the server view and client read.
	var contract_path := ProjectSettings.globalize_path("res://").path_join("../docs/network-contract.json")
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(contract_path))
	if typeof(parsed) != TYPE_DICTIONARY:
		_fail("docs/network-contract.json did not parse for the P4 drift check")
		return
	var contract: Dictionary = parsed
	var wanted_contract := {
		"maps": ["map", "map_name", "exits[]", "exits[].to_name", "you"],
		"events": ["events.active[]", "events.active[].id", "events.active[].kind", "events.active[].effects", "events.active[].spans", "events.next.id", "events.next.starts_at", "events.next.in_minutes", "events.announce_before_minutes"],
		"interactives": ["interactives[].id", "interactives[].kind", "interactives[].map", "interactives[].x", "interactives[].y", "interactives[].label", "interactives[].description", "interactives[].state"],
	}
	for section: String in wanted_contract:
		var section_fields: Variant = contract.get(section, {}).get("fields", null)
		if typeof(section_fields) != TYPE_DICTIONARY:
			_fail("the contract section has no machine-readable fields object: " + section)
			continue
		for field_name: String in wanted_contract[section]:
			if not (section_fields as Dictionary).has(field_name):
				_fail("the contract fields drift for " + section + " missing " + field_name)
	# The client must parse and keep the schedule fields it receives.
	var client_source := FileAccess.get_file_as_string("res://server/client.gd")
	for read_name: String in ["event_schedule", "announce_before_minutes", "starts_at", "in_minutes"]:
		if client_source.find(read_name) < 0:
			_fail("the client does not read event schedule field " + read_name)
	var town_source := FileAccess.get_file_as_string("res://world/town_view.gd")
	if town_source.find("\"map\": String(data.get(\"map\"") < 0:
		_fail("the client town view does not read the interactive map field")
	var view_node = TownViewScene.instantiate()
	root.add_child(view_node)
	view_node.set_view(view)
	if view_node.interactives.is_empty() or not (view_node.interactives[0] as Dictionary).has("map"):
		_fail("the town view dropped the interactive map field: " + str(view_node.interactives))
	elif String((view_node.interactives[0] as Dictionary).get("map", "")) != "town":
		_fail("the town view interactive map field is wrong: " + str(view_node.interactives[0]))
	view_node.queue_free()


func _test_solo_play_is_unchanged() -> void:
	if String(ProjectSettings.get_setting("application/run/main_scene")) != "res://main.tscn":
		_fail("solo play no longer starts on main.tscn")
	if FileAccess.get_file_as_string("res://main.gd").find("world/town") >= 0:
		_fail("solo play now opens the town without a server")
	var town = TownScene.instantiate()
	root.add_child(town)
	await process_frame
	if town.map == null:
		_fail("the town scene has no map")
		town.queue_free()
		return
	if not town.map.walkable(town.you.x, town.you.y):
		_fail("the town starts the character on a blocked tile")
	if town.walk_to(Vector2i(6, 5)):
		_fail("the town walks into a wall")
	if town.walk_to(Vector2i(16, 13)) and town.path.is_empty():
		_fail("the town found no path to the marked tile")
	town.stop()
	if not town.path.is_empty():
		_fail("a cancel does not stop the walk")
	town.you = town.map.mark
	town.press()
	if not town.chapter_open():
		_fail("pressing on the marked tile does not open the chapter: " + town.line_text())
	town.queue_free()
	await process_frame


func _test_trade_coins_and_preview() -> void:
	var rules = _trade_rules()
	rules.trade.set_inventory("ann", ["item-might", "item-rest"])
	rules.trade.set_inventory("bob", ["item-wits"])
	rules.shop.set_wallet("ann", 100)
	rules.shop.set_wallet("bob", 50)
	var offered: Dictionary = rules.handle(
		"ann", "trade_offer", {"target": "bob", "items": ["item-might"], "coins": 25}, 0
	)
	if String(offered.get("ignored", "")) != "":
		_fail("a valid coin offer was refused: " + str(offered.get("ignored", "")))
	var state: Dictionary = rules.trade.state_for(rules.trade.offer_id_for("ann"), rules.now_time)
	if int(state.get("coins_give", 0)) != 25 or int(state.get("coins_want", -1)) != 0:
		_fail("the offer state did not carry the coin amounts: " + str(state))
	var preview: Dictionary = state.get("preview", {})
	var from_seen: Dictionary = preview.get("from", {})
	if (
		int(from_seen.get("weight_percent_before", -1)) != 10
		or int(from_seen.get("weight_percent_after", -1)) != 5
	):
		_fail("the offerer weight preview is wrong: " + str(from_seen))
	if int(from_seen.get("coins_percent", 0)) != -25:
		_fail("the offerer coin preview is wrong: " + str(from_seen))
	if from_seen.has("coins_before") or from_seen.has("coins_after"):
		_fail("the preview sent an absolute wallet amount: " + str(from_seen))
	var bob_seen: Dictionary = (
		offered.get("deliver", {}).get("bob", {}).get("trade", {}).get("preview", {}).get("to", {})
	)
	if (
		int(bob_seen.get("weight_percent_after", -1)) != 10
		or int(bob_seen.get("coins_percent", 0)) != 50
	):
		_fail("the other side did not see its preview: " + str(bob_seen))
	var changed: Dictionary = rules.handle(
		"bob", "trade_change", {"items": ["item-wits"], "coins": 5}, 0
	)
	if String(changed.get("ignored", "")) != "":
		_fail("a coin change was refused: " + str(changed.get("ignored", "")))
	state = rules.trade.state_for(rules.trade.offer_id_for("ann"), rules.now_time)
	preview = state.get("preview", {})
	from_seen = preview.get("from", {})
	var to_seen: Dictionary = preview.get("to", {})
	if int(state.get("coins_want", -1)) != 5:
		_fail("the change did not keep the other side coins: " + str(state))
	if (
		int(from_seen.get("weight_percent_before", -1)) != 10
		or int(from_seen.get("weight_percent_after", -1)) != 10
	):
		_fail("the changed offerer weight preview is wrong: " + str(from_seen))
	if int(from_seen.get("coins_percent", 0)) != -20:
		_fail("the changed offerer coin preview is wrong: " + str(from_seen))
	if int(to_seen.get("coins_percent", 0)) != 40:
		_fail("the changed other coin preview is wrong: " + str(to_seen))
	var totals_before := _trade_item_totals(rules, ["ann", "bob"])
	var coins_before: int = rules.shop.wallet_of("ann") + rules.shop.wallet_of("bob")
	var first: Dictionary = rules.handle("bob", "trade_accept", {"accept": true}, 0)
	if String(first.get("ignored", "")) != "":
		_fail("the other side could not accept the coin trade: " + str(first.get("ignored", "")))
	var open_state: Dictionary = first.get("deliver", {}).get("ann", {}).get("trade", {})
	if (open_state.get("preview", {}) as Dictionary).is_empty():
		_fail("the preview disappeared before the confirm: " + str(open_state))
	if rules.shop.wallet_of("ann") != 100 or rules.shop.wallet_of("bob") != 50:
		_fail("one accept moved coins before both confirmed")
	var done: Dictionary = rules.handle("ann", "trade_accept", {"accept": true}, 0)
	if not bool(done.get("changed", false)):
		_fail("the full coin trade did not change state")
	if not _trade_told_both(done.get("deliver", {}), WorldTrade.COMPLETE_LINE):
		_fail("the coin trade complete line did not reach both players")
	if rules.trade.inventory_of("ann") != ["item-rest", "item-wits"]:
		_fail(
			"the offerer items are wrong after the coin trade: " + str(rules.trade.inventory_of("ann"))
		)
	if rules.trade.inventory_of("bob") != ["item-might"]:
		_fail(
			"the other items are wrong after the coin trade: " + str(rules.trade.inventory_of("bob"))
		)
	if rules.shop.wallet_of("ann") != 80 or rules.shop.wallet_of("bob") != 70:
		_fail(
			(
				"the wallets are wrong after the coin trade: "
				+ str(rules.shop.wallet_of("ann"))
				+ " / "
				+ str(rules.shop.wallet_of("bob"))
			)
		)
	if rules.shop.wallet_of("ann") + rules.shop.wallet_of("bob") != coins_before:
		_fail("the coin trade changed the combined coin total")
	if _trade_item_totals(rules, ["ann", "bob"]) != totals_before:
		_fail("the coin trade changed the combined item totals")
	if (
		not rules.trade.offer_id_for("ann").is_empty()
		or not rules.trade.offer_id_for("bob").is_empty()
	):
		_fail("the finished coin trade is still open")
	var log_line := String(done.get("trade_log", ""))
	for needle: String in ["trade completed", "ann", "bob", "item-might", "item-wits", "25", "5"]:
		if log_line.find(needle) < 0:
			_fail("the trade log line is missing " + needle + ": " + log_line)


func _test_trade_coin_and_stack_refusals() -> void:
	var rules = _trade_rules()
	rules.trade.set_inventory("ann", ["item-might"])
	rules.trade.set_inventory("bob", ["item-wits"])
	rules.shop.set_wallet("ann", 20)
	rules.shop.set_wallet("bob", 20)
	var before := _trade_item_totals(rules, ["ann", "bob"])
	var cases: Array = [
		[
			{"target": "bob", "items": ["item-might"], "coins": -1},
			WorldTrade.COINS_NEGATIVE_LINE,
			"negative coins",
		],
		[
			{"target": "bob", "items": ["item-might"], "coins": 1000001},
			WorldTrade.COINS_TOO_LARGE_LINE,
			"too large coins",
		],
		[
			{"target": "bob", "items": ["item-might"], "coins": 21},
			WorldTrade.NOT_ENOUGH_COINS_LINE,
			"coins over wallet",
		],
		[
			{"target": "bob", "items": ["item-might"], "coins": 1.5},
			WorldTrade.COINS_WHOLE_LINE,
			"non-whole coins",
		],
	]
	for case: Array in cases:
		var answer: Dictionary = rules.handle("ann", "trade_offer", case[0], 0)
		if String(answer.get("ignored", "")) != String(case[1]):
			_fail(String(case[2]) + " was not refused plainly: " + str(answer.get("ignored", "")))
	if not rules.trade.offers.is_empty():
		_fail("a refused coin offer still opened a trade")
	if _trade_item_totals(rules, ["ann", "bob"]) != before:
		_fail("refused coin offers changed the item totals")
	if rules.shop.wallet_of("ann") != 20 or rules.shop.wallet_of("bob") != 20:
		_fail("refused coin offers changed the wallets")
	var cam_rules = _trade_rules()
	cam_rules.join("cam", 3)
	cam_rules.players["cam"]["x"] = 17
	cam_rules.players["cam"]["y"] = 15
	cam_rules.trade.set_inventory("ann", ["item-might"])
	cam_rules.trade.set_inventory("bob", ["item-wits"])
	cam_rules.trade.set_inventory("cam", ["item-rest"])
	cam_rules.handle("ann", "trade_offer", {"target": "bob", "items": ["item-might"]}, 0)
	var busy: Dictionary = cam_rules.handle(
		"cam", "trade_offer", {"target": "bob", "items": ["item-rest"]}, 0
	)
	if String(busy.get("ignored", "")) != WorldTrade.ALREADY_OPEN_LINE:
		_fail("an offer to a player already trading was not refused: " + str(busy.get("ignored", "")))
	var stack_rules = _trade_rules()
	var stack: Array = []
	for i in WorldTrade.STACK_LIMIT:
		stack.append("item-might")
	stack_rules.trade.set_inventory("ann", ["item-might"])
	stack_rules.trade.set_inventory("bob", stack)
	var offer: Dictionary = stack_rules.handle(
		"ann", "trade_offer", {"target": "bob", "items": ["item-might"]}, 0
	)
	if String(offer.get("ignored", "")) != "":
		_fail("the stack limit test offer was refused early: " + str(offer.get("ignored", "")))
	stack_rules.handle("bob", "trade_accept", {"accept": true}, 0)
	var full: Dictionary = stack_rules.handle("ann", "trade_accept", {"accept": true}, 0)
	if String(full.get("ignored", "")) != WorldTrade.STACK_LIMIT_LINE:
		_fail("a trade over the stack limit was not refused: " + str(full.get("ignored", "")))
	if not stack_rules.trade.offers.is_empty():
		_fail("the refused stack trade is still open")
	if not _trade_told_both(full.get("deliver", {}), WorldTrade.STACK_LIMIT_LINE):
		_fail("the stack refusal did not reach both players: " + str(full.get("deliver", {})))
	if stack_rules.trade.count_item("bob", "item-might") != WorldTrade.STACK_LIMIT:
		_fail("the refused stack trade moved items: " + str(stack_rules.trade.inventory_of("bob")))
	if stack_rules.trade.count_item("ann", "item-might") != 1:
		_fail("the refused stack trade took the offerer item")


func _test_trade_wrong_side_and_changed_state() -> void:
	var rules = _trade_rules()
	rules.trade.set_inventory("ann", ["item-might"])
	rules.trade.set_inventory("bob", ["item-wits"])
	rules.shop.set_wallet("ann", 50)
	rules.shop.set_wallet("bob", 50)
	rules.handle("ann", "trade_offer", {"target": "bob", "items": ["item-might"], "coins": 10}, 0)
	rules.handle("bob", "trade_change", {"items": ["item-wits"], "coins": 5}, 0)
	rules.handle("ann", "trade_accept", {"accept": true}, 0)
	var wrong: Dictionary = rules.handle("bob", "trade_accept", {"accept": true, "side": "from"}, 0)
	if String(wrong.get("ignored", "")) != WorldTrade.WRONG_SIDE_LINE:
		_fail("a confirm from the wrong side was not refused: " + str(wrong.get("ignored", "")))
	if not rules.trade.offers.is_empty():
		_fail("a wrong-side confirm left the trade open")
	if not _trade_told_both(wrong.get("deliver", {}), WorldTrade.WRONG_SIDE_LINE):
		_fail("the wrong-side refusal did not reach both players: " + str(wrong.get("deliver", {})))
	if (
		rules.trade.inventory_of("ann") != ["item-might"]
		or rules.trade.inventory_of("bob") != ["item-wits"]
	):
		_fail("a wrong-side confirm moved items")
	if rules.shop.wallet_of("ann") != 50 or rules.shop.wallet_of("bob") != 50:
		_fail("a wrong-side confirm moved coins")
	var gone: Dictionary = rules.handle("bob", "trade_accept", {"accept": true}, 0)
	if String(gone.get("ignored", "")) != WorldTrade.NOT_OPEN_LINE:
		_fail("an accept after a wrong-side close did not say not open: " + str(gone.get("ignored", "")))
	var lost = _trade_rules()
	lost.trade.set_inventory("ann", ["item-might"])
	lost.trade.set_inventory("bob", ["item-wits"])
	lost.handle("ann", "trade_offer", {"target": "bob", "items": ["item-might"]}, 0)
	lost.handle("bob", "trade_change", {"items": ["item-wits"]}, 0)
	lost.handle("bob", "trade_accept", {"accept": true}, 0)
	lost.trade.set_inventory("ann", [])
	var missing: Dictionary = lost.handle("ann", "trade_accept", {"accept": true}, 0)
	if String(missing.get("ignored", "")) != WorldTrade.NO_ITEM_LINE:
		_fail(
			"a confirm after the offerer lost the item was not refused: "
			+ str(missing.get("ignored", ""))
		)
	if not lost.trade.offers.is_empty():
		_fail("a refused missing-item confirm left the trade open")
	if lost.trade.inventory_of("bob") != ["item-wits"]:
		_fail("a refused missing-item confirm moved the other item")
	if not _trade_told_both(missing.get("deliver", {}), WorldTrade.NO_ITEM_LINE):
		_fail("the missing-item refusal did not reach both players")
	var spent = _trade_rules()
	spent.trade.set_inventory("ann", ["item-might"])
	spent.trade.set_inventory("bob", ["item-wits"])
	spent.shop.set_wallet("ann", 50)
	spent.shop.set_wallet("bob", 50)
	spent.handle("ann", "trade_offer", {"target": "bob", "items": ["item-might"], "coins": 10}, 0)
	spent.handle("bob", "trade_change", {"items": ["item-wits"], "coins": 5}, 0)
	spent.handle("bob", "trade_accept", {"accept": true}, 0)
	spent.shop.set_wallet("ann", 4)
	var no_coins: Dictionary = spent.handle("ann", "trade_accept", {"accept": true}, 0)
	if String(no_coins.get("ignored", "")) != WorldTrade.NOT_ENOUGH_COINS_LINE:
		_fail(
			"a confirm after the offerer spent the coins was not refused: "
			+ str(no_coins.get("ignored", ""))
		)
	if not spent.trade.offers.is_empty():
		_fail("a refused coin confirm left the trade open")
	if spent.shop.wallet_of("ann") != 4 or spent.shop.wallet_of("bob") != 50:
		_fail("a refused coin confirm moved coins")
	if (
		spent.trade.inventory_of("ann") != ["item-might"]
		or spent.trade.inventory_of("bob") != ["item-wits"]
	):
		_fail("a refused coin confirm moved items")


func _test_trade_refuses_double_apply_and_same_item() -> void:
	var rules = _trade_rules()
	rules.join("cam", 3)
	rules.join("dan", 4)
	rules.players["cam"]["x"] = 16
	rules.players["cam"]["y"] = 15
	rules.players["dan"]["x"] = 17
	rules.players["dan"]["y"] = 15
	rules.trade.set_inventory("ann", ["item-might"])
	rules.trade.set_inventory("bob", ["item-wits"])
	rules.trade.set_inventory("cam", ["item-might"])
	rules.trade.set_inventory("dan", ["item-rest"])
	rules.shop.set_wallet("ann", 50)
	rules.shop.set_wallet("bob", 50)
	var offered: Dictionary = rules.handle(
		"ann", "trade_offer", {"target": "bob", "items": ["item-might"], "coins": 10}, 0
	)
	if String(offered.get("ignored", "")) != "":
		_fail("the first double-apply offer was refused: " + str(offered.get("ignored", "")))
	var same_item: Dictionary = rules.handle(
		"cam", "trade_offer", {"target": "dan", "items": ["item-might"]}, 0
	)
	if String(same_item.get("ignored", "")) != WorldTrade.ITEM_CONFLICT_LINE:
		_fail("a second trade on the same item was not refused: " + str(same_item))
	if rules.trade.offers.size() != 1:
		_fail("the refused same-item trade opened an offer")
	if _trade_item_totals(rules, ["cam", "dan"]) != {"item-might": 1, "item-rest": 1}:
		_fail("the refused same-item trade moved items")
	if String(same_item.get("trade_log", "")).find("trade refused") < 0:
		_fail("a refused same-item offer wrote no trade log line")
	rules.handle("bob", "trade_change", {"items": ["item-wits"], "coins": 5}, 0)
	rules.handle("bob", "trade_accept", {"accept": true}, 0)
	var old_id: String = rules.trade.offer_id_for("ann")
	var done: Dictionary = rules.handle("ann", "trade_accept", {"accept": true}, 0)
	if String(done.get("ignored", "")) != "" or not bool(done.get("changed", false)):
		_fail("the double-apply test trade did not complete: " + str(done))
	if rules.shop.wallet_of("ann") != 45 or rules.shop.wallet_of("bob") != 55:
		_fail("the double-apply test trade moved the wrong coins")
	var done_log := String(done.get("trade_log", ""))
	for needle: String in [
		"trade completed", " at ", "ann", "bob", "item-might", "item-wits", "10", "5"
	]:
		if done_log.find(needle) < 0:
			_fail("the completed trade log is missing " + needle + ": " + done_log)
	var inv_a: Array = rules.trade.inventory_of("ann").duplicate()
	var inv_b: Array = rules.trade.inventory_of("bob").duplicate()
	var again: Dictionary = rules.handle(
		"ann", "trade_accept", {"accept": true, "id": old_id}, 0
	)
	if String(again.get("ignored", "")) != WorldTrade.DOUBLE_APPLY_LINE:
		_fail("applying the same offer again was not refused: " + str(again.get("ignored", "")))
	if rules.trade.inventory_of("ann") != inv_a or rules.trade.inventory_of("bob") != inv_b:
		_fail("the double apply moved items again")
	if rules.shop.wallet_of("ann") != 45 or rules.shop.wallet_of("bob") != 55:
		_fail("the double apply moved coins again")
	if rules.trade.offers.size() != 0:
		_fail("the double apply left an offer open")
	var refused_log := String(again.get("trade_log", ""))
	for needle: String in [
		"trade refused", " at ", "ann", "bob", "item-might", "item-wits", "reason"
	]:
		if refused_log.find(needle) < 0:
			_fail("the refused trade log is missing " + needle + ": " + refused_log)
	var again_bob: Dictionary = rules.handle(
		"bob", "trade_accept", {"accept": true, "id": old_id}, 0
	)
	if String(again_bob.get("ignored", "")) != WorldTrade.DOUBLE_APPLY_LINE:
		_fail("a second player could apply the finished offer again: " + str(again_bob))
	if rules.shop.wallet_of("ann") != 45 or rules.shop.wallet_of("bob") != 55:
		_fail("the second double apply moved coins again")


func _test_trade_refuses_changed_side_after_accept() -> void:
	var rules = _trade_rules()
	rules.trade.set_inventory("ann", ["item-might", "item-rest"])
	rules.trade.set_inventory("bob", ["item-wits"])
	rules.shop.set_wallet("ann", 100)
	rules.shop.set_wallet("bob", 50)
	rules.handle(
		"ann", "trade_offer", {"target": "bob", "items": ["item-might"], "coins": 25}, 0
	)
	rules.handle("bob", "trade_change", {"items": ["item-wits"], "coins": 5}, 0)
	var first: Dictionary = rules.handle("ann", "trade_accept", {"accept": true}, 0)
	if String(first.get("ignored", "")) != "":
		_fail("the side-change test first accept was refused: " + str(first.get("ignored", "")))
	rules.trade.set_inventory("ann", ["item-might"])
	var changed: Dictionary = rules.handle("bob", "trade_accept", {"accept": true}, 0)
	if String(changed.get("ignored", "")) != WorldTrade.SIDE_CHANGED_LINE:
		_fail("an inventory change after accept was not refused: " + str(changed.get("ignored", "")))
	if not _trade_told_both(changed.get("deliver", {}), WorldTrade.SIDE_CHANGED_LINE):
		_fail("the side-change refusal did not reach both players: " + str(changed.get("deliver", {})))
	if not rules.trade.offers.is_empty():
		_fail("the changed-side refusal left the trade open")
	if rules.trade.inventory_of("bob") != ["item-wits"]:
		_fail("the changed-side refusal moved the other item")
	if rules.shop.wallet_of("ann") != 100 or rules.shop.wallet_of("bob") != 50:
		_fail("the changed-side refusal moved coins")
	var coin_rules = _trade_rules()
	coin_rules.trade.set_inventory("ann", ["item-might"])
	coin_rules.trade.set_inventory("bob", ["item-wits"])
	coin_rules.shop.set_wallet("ann", 100)
	coin_rules.shop.set_wallet("bob", 50)
	coin_rules.handle(
		"ann", "trade_offer", {"target": "bob", "items": ["item-might"], "coins": 25}, 0
	)
	coin_rules.handle("bob", "trade_change", {"items": ["item-wits"], "coins": 5}, 0)
	coin_rules.handle("ann", "trade_accept", {"accept": true}, 0)
	coin_rules.shop.set_wallet("ann", 60)
	var coins_changed: Dictionary = coin_rules.handle("bob", "trade_accept", {"accept": true}, 0)
	if String(coins_changed.get("ignored", "")) != WorldTrade.SIDE_CHANGED_LINE:
		_fail("a coin change after accept was not refused: " + str(coins_changed.get("ignored", "")))
	if coin_rules.shop.wallet_of("ann") != 60 or coin_rules.shop.wallet_of("bob") != 50:
		_fail("the changed-coin refusal moved coins")
	if (
		coin_rules.trade.inventory_of("ann") != ["item-might"]
		or coin_rules.trade.inventory_of("bob") != ["item-wits"]
	):
		_fail("the changed-coin refusal moved items")
	var low = _trade_rules()
	low.trade.set_inventory("ann", ["item-might"])
	low.trade.set_inventory("bob", ["item-wits"])
	low.shop.set_wallet("ann", 100)
	low.shop.set_wallet("bob", 50)
	low.handle(
		"ann", "trade_offer", {"target": "bob", "items": ["item-might"], "coins": 25}, 0
	)
	low.handle("bob", "trade_change", {"items": ["item-wits"], "coins": 5}, 0)
	low.handle("bob", "trade_accept", {"accept": true}, 0)
	low.shop.set_wallet("ann", 10)
	var low_answer: Dictionary = low.handle("ann", "trade_accept", {"accept": true}, 0)
	if String(low_answer.get("ignored", "")) != WorldTrade.NOT_ENOUGH_COINS_LINE:
		_fail("the swap did not check the real current coins: " + str(low_answer.get("ignored", "")))
	if low.shop.wallet_of("ann") != 10 or low.shop.wallet_of("bob") != 50:
		_fail("the low-coin refusal moved coins")


func _test_trade_refuses_dead_jailed_and_writes_log() -> void:
	var rules = _trade_rules()
	rules.trade.set_inventory("ann", ["item-might"])
	rules.trade.set_inventory("bob", ["item-wits"])
	rules.shop.set_wallet("ann", 50)
	rules.shop.set_wallet("bob", 50)
	rules.handle("ann", "trade_offer", {"target": "bob", "items": ["item-might"]}, 0)
	rules.handle("bob", "trade_change", {"items": ["item-wits"]}, 0)
	rules.handle("ann", "trade_accept", {"accept": true}, 0)
	rules.mark_dead("bob")
	var dead_pending: Dictionary = rules.take_trade_pending()
	if not _trade_told_both(dead_pending, WorldTrade.DEAD_LINE):
		_fail("a death did not tell both players: " + str(dead_pending))
	if not rules.trade.offers.is_empty():
		_fail("a death kept the trade open")
	if rules.trade.inventory_of("ann") != ["item-might"]:
		_fail("a death moved the offerer item")
	if rules.trade.inventory_of("bob") != ["item-wits"]:
		_fail("a death moved the other item")
	if rules.shop.wallet_of("ann") != 50 or rules.shop.wallet_of("bob") != 50:
		_fail("a death moved coins")
	var dead_logs: Array = rules.take_trade_logs()
	if dead_logs.is_empty():
		_fail("a trade stopped by death wrote no log line")
	else:
		var dead_log := String(dead_logs[0])
		for needle: String in [
			"trade refused", " at ", "ann", "bob", "item-might", "item-wits", "died"
		]:
			if dead_log.find(needle) < 0:
				_fail("the death trade log is missing " + needle + ": " + dead_log)
	var jail = _trade_rules()
	jail.trade.set_inventory("ann", ["item-might"])
	jail.trade.set_inventory("bob", ["item-wits"])
	jail.handle("ann", "trade_offer", {"target": "bob", "items": ["item-might"]}, 0)
	jail.handle("bob", "trade_accept", {"accept": true}, 0)
	jail.mark_jailed("ann")
	var jail_pending: Dictionary = jail.take_trade_pending()
	if not _trade_told_both(jail_pending, WorldTrade.JAILED_LINE):
		_fail("a jail did not tell both players: " + str(jail_pending))
	if not jail.trade.offers.is_empty():
		_fail("a jail kept the trade open")
	if jail.trade.inventory_of("ann") != ["item-might"]:
		_fail("a jail moved the offerer item")
	if jail.trade.inventory_of("bob") != ["item-wits"]:
		_fail("a jail moved the other item")
	var flag = _trade_rules()
	flag.trade.set_inventory("ann", ["item-might"])
	flag.trade.set_inventory("bob", ["item-wits"])
	flag.handle("ann", "trade_offer", {"target": "bob", "items": ["item-might"]}, 0)
	flag.players["bob"]["dead"] = true
	var flag_answer: Dictionary = flag.handle("ann", "trade_accept", {"accept": true}, 0)
	if String(flag_answer.get("ignored", "")) != WorldTrade.DEAD_LINE:
		_fail("a dead player's accept was not refused: " + str(flag_answer.get("ignored", "")))
	if not flag.trade.offers.is_empty():
		_fail("a dead player's confirm left the trade open")
	if flag.trade.inventory_of("bob") != ["item-wits"]:
		_fail("a dead player's confirm moved items")
	var left = _trade_rules()
	left.trade.set_inventory("ann", ["item-might"])
	left.trade.set_inventory("bob", ["item-wits"])
	left.handle("ann", "trade_offer", {"target": "bob", "items": ["item-might"]}, 0)
	left.handle("ann", "trade_accept", {"accept": true}, 0)
	left.leave("bob")
	var left_pending: Dictionary = left.take_trade_pending()
	if not left_pending.has("ann") or String(left_pending["ann"].get("trade_line", "")) != WorldTrade.LEFT_LINE:
		_fail("a disconnect did not close the trade with one line: " + str(left_pending))
	if not left.trade.offers.is_empty() or left.trade.inventory_of("ann") != ["item-might"]:
		_fail("a disconnect moved items or left the trade open")
