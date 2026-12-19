# gdlint: disable=max-file-lines
extends SceneTree
## End-to-end living-world play test through the public client command path.
##
## The real WorldScene runs with listen=true on a temp store. Two ClientScene
## accounts log in and use only client commands and clicks: no rule call sets
## the player state. The one test-harness exception is the server clock, set
## on the world env to catch a scheduled event inside its window and to check
## the crowd limit at its peak.
##
##   godot --headless --path game --script res://tests/play_through_check.gd
##
## Prints "PLAY THROUGH OK" and exits 0, or lists failures and exits 1.

const WorldScene := preload("res://server/world.tscn")
const ClientScene := preload("res://server/client.tscn")
const MapLoader := preload("res://world/map.gd")
const PathFinder := preload("res://world/path.gd")
const WorldRules := preload("res://server/world_rules.gd")
const WorldWork := preload("res://server/world_work.gd")
const WorldRest := preload("res://server/world_rest.gd")
const WorldLife := preload("res://server/world_life.gd")
const WorldShop := preload("res://server/world_shop.gd")
const WorldBank := preload("res://server/world_bank.gd")
const WorldGround := preload("res://server/world_ground.gd")
const WorldInteractives := preload("res://server/world_interactives.gd")
const CHAPTER := "res://chapters/chapter_01.json"
const AREAS_PATH := "res://world/areas.json"
const INTERACTIVES_PATH := "res://world/interactives.json"
const EVENTS_PATH := "res://world/events.json"
const SHOP_PATH := "res://world/shop.json"
const REST_PATH := "res://world/rest.json"
const SKILLS_PATH := "res://rpg/skills.json"
const STEP_POLL := 0.05
const WALK_TIMEOUT_MS := 30000
const TRAVEL_TIMEOUT_MS := 35000
const ACCOUNT_TIMEOUT_MS := 15000

var failures: Array = []
var completed := false
var worlds: Array = []
var clients: Array = []
var base := ""
var map_entries: Dictionary = {}
var area_order: Array = []
var maps: Dictionary = {}
var interactives: Array = []
var interactive_by_id: Dictionary = {}
var events_doc: Dictionary = {}
var events_list: Array = []
var shop_config: Dictionary = {}
var rest_config: Dictionary = {}
var skills_by_id: Dictionary = {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	base = "user://play_through_" + str(Time.get_ticks_usec())
	_load_data()
	if not failures.is_empty():
		_finish()
		return
	var store_path := base + "/store"
	var email_a := "play_a@example.com"
	var email_b := "play_b@example.com"
	var password := "correct horse battery"
	var name_a := "PlayA"
	var name_b := "PlayB"
	var world = await _start_server(store_path)
	if world == null:
		_finish()
		return
	var made_a: Dictionary = await _create_and_enter(world, 1, email_a, password, name_a)
	var made_b: Dictionary = await _create_and_enter(world, 2, email_b, password, name_b)
	if made_a.is_empty() or made_b.is_empty():
		_finish()
		return
	var client_a = made_a["client"]
	var client_b = made_b["client"]
	var id_a := String(made_a["id"])
	var id_b := String(made_b["id"])
	if id_a.is_empty() or id_b.is_empty():
		_fail("the new characters are missing from the account lists")
		_finish()
		return

	# The town view the client reads, including every top-level field.
	_check_map_view(client_a, "town")
	_check_map_view(client_b, "town")
	_check_client_inventory(client_a)
	_check_client_inventory(client_b)

	# Rest on the town rest tile while the second player stands near.
	var town_map = maps["town"]
	var rest_tile: Vector2i = town_map.rest
	if rest_tile.x < 0 or rest_tile.y < 0:
		_fail("the town map has no rest tile")
	else:
		if not await _walk_client(client_a, "town", rest_tile):
			_finish()
			return
		if not await _walk_reach(client_b, "town", [rest_tile], [WorldInteractives.INTERACTIVE_DISTANCE], [rest_tile], rest_tile):
			_finish()
			return
		if not await _rest_to_full(client_a):
			_finish()
			return
		_check_second_player_near(client_a, name_a, client_b, name_b)
		_check_town_life_limits(client_a)

	# Town sign: read_text.
	var town_sign := _find_entry("town", "sign", "read_text")
	if not town_sign.is_empty():
		if not await _both_near_entry(client_a, client_b, "town", town_sign):
			_finish()
			return
		if _use_entry(client_a, town_sign):
			_check_near_state(client_b, town_sign, "ready")
			_check_panel_nearby(client_a, town_sign)
	var town_door := _find_entry("town", "door")
	var town_chest := _find_entry("town", "chest", "take_once")
	var wood_chest := _find_entry("wood", "chest", "take_once")
	var wood_lever := _find_entry("wood", "lever")
	var wood_campfire := _find_entry("wood", "campfire", "light")
	var market_gate := _find_entry("market_lane", "gate")
	var market_sign := _find_entry("market_lane", "sign")
	var shore_gate := _find_entry("shore", "gate")
	var shore_lever := _find_entry("shore", "lever")
	if town_door.is_empty() or town_chest.is_empty():
		_fail("town door or town chest placeholder data is missing")
	if wood_chest.is_empty() or wood_lever.is_empty():
		_fail("wood chest or wood lever placeholder data is missing")
	if wood_campfire.is_empty():
		_fail("a campfire with a light effect is missing for the campfire use")
	if market_gate.is_empty() or shore_gate.is_empty():
		_fail("market or shore gate placeholder data is missing")
	if not failures.is_empty():
		_finish()
		return

	# Town chest: both characters take once, each with its own taken state.
	if not await _both_near_entry(client_a, client_b, "town", town_chest):
		_finish()
		return
	if not _use_chest_per_character(client_a, name_a, client_b, name_b, town_chest):
		_finish()
		return

	# Work and shop on the east side of town.
	var work_ok := await _work_once(client_a, client_b)
	if not work_ok:
		_finish()
		return
	await create_timer(WorldWork.WORK_COOLDOWN_SECONDS + 0.5).timeout
	if not await _shop_trade(client_a, client_b):
		_finish()
		return

	# Shared town door state, toggled by both players and left open.
	if not await _both_near_entry(client_a, client_b, "town", town_door):
		_finish()
		return
	if not await _shared_open_close(client_a, client_b, town_door, false, true):
		_finish()
		return
	# Leave the door open at save time by using it once more if it is closed.
	if _near_state(client_a, String(town_door["id"])) != "open":
		if not _use_entry(client_a, town_door):
			_finish()
			return
		_check_near_state(client_b, town_door, "open")
	_check_panel_nearby(client_a, town_door)
	_check_panel_nearby(client_b, town_door)

	# Tour the five areas and come back through the exits.
	var current := "town"
	current = await _travel_to(client_a, client_b, current, "wild")
	if current != "wild":
		_finish()
		return
	_check_map_view(client_a, "wild")
	_check_map_view(client_b, "wild")
	current = await _travel_to(client_a, client_b, current, "wood")
	if current != "wood":
		_finish()
		return
	_check_map_view(client_a, "wood")
	_check_map_view(client_b, "wood")
	if not await _both_near_entry(client_a, client_b, "wood", wood_chest):
		_finish()
		return
	if not _use_chest_one_player(client_a, client_b, wood_chest):
		_finish()
		return
	if not await _both_near_entry(client_a, client_b, "wood", wood_lever):
		_finish()
		return
	if not _use_entry(client_a, wood_lever):
		_finish()
		return
	_check_near_state(client_b, wood_lever, _entry_state_after(wood_lever, "closed"))
	if not await _both_near_entry(client_a, client_b, "wood", wood_campfire):
		_finish()
		return
	if not _use_entry(client_a, wood_campfire):
		_finish()
		return
	_check_near_state(client_b, wood_campfire, "lit")
	_check_panel_nearby(client_b, wood_campfire)
	current = await _travel_to(client_a, client_b, current, "shore")
	if current != "shore":
		_finish()
		return
	_check_map_view(client_a, "shore")
	_check_map_view(client_b, "shore")
	if not await _both_near_entry(client_a, client_b, "shore", shore_gate):
		_finish()
		return
	if not _use_entry(client_a, shore_gate):
		_finish()
		return
	_check_near_state(client_b, shore_gate, _entry_state_after(shore_gate, "closed"))
	if not await _both_near_entry(client_a, client_b, "shore", shore_lever):
		_finish()
		return
	if not _use_entry(client_a, shore_lever):
		_finish()
		return
	_check_near_state(client_b, shore_lever, _entry_state_after(shore_lever, "open"))
	current = await _travel_to(client_a, client_b, current, "town")
	if current != "town":
		_finish()
		return
	_check_map_view(client_a, "town")
	_check_map_view(client_b, "town")
	current = await _travel_to(client_a, client_b, current, "market_lane")
	if current != "market_lane":
		_finish()
		return
	_check_map_view(client_a, "market_lane")
	_check_map_view(client_b, "market_lane")
	if not market_sign.is_empty():
		if not await _both_near_entry(client_a, client_b, "market_lane", market_sign):
			_finish()
			return
		if _use_entry(client_a, market_sign):
			_check_near_state(client_b, market_sign, "ready")
	if not await _both_near_entry(client_a, client_b, "market_lane", market_gate):
		_finish()
		return
	if not _use_entry(client_a, market_gate):
		_finish()
		return
	_check_near_state(client_b, market_gate, _entry_state_after(market_gate, "closed"))
	current = await _travel_to(client_a, client_b, current, "town")
	if current != "town":
		_finish()
		return

	# Save position near the town door, check the crowd cap at a peak hour,
	# then set the clock into one scheduled event window.
	if not await _both_near_entry(client_a, client_b, "town", town_door):
		_finish()
		return
	_check_map_view(client_a, "town")
	_check_map_view(client_b, "town")
	_set_clock(world, 1, maxi(0, WorldLife.MARKET_CLOSE_MINUTE - 1))
	await create_timer(0.2).timeout
	await _refresh_views(client_a, client_b)
	_check_crowd_peak(client_a)
	var target_event := _pick_event()
	if target_event.is_empty():
		_fail("event check failed: events.json has no scheduled event with a daily window")
		_finish()
		return
	var event_start_minute := _event_start_minute(target_event)
	if event_start_minute < 0:
		_fail("event check failed: the chosen event window has no valid start minute")
		_finish()
		return
	var event_minute := _event_minute_inside(target_event, event_start_minute)
	_set_clock(world, 1, event_minute)
	await create_timer(0.25).timeout
	await _refresh_views(client_a, client_b)
	_check_event_active(client_a, target_event)
	_check_event_active(client_b, target_event)
	_event_effect_visible(client_a, target_event)
	_check_map_view(client_a, "town")
	_check_map_view(client_b, "town")

	# Snapshot the saved state for both characters before logout and restart.
	var saved_a := _snapshot(client_a)
	var saved_b := _snapshot(client_b)
	var event_sig_a := _active_signature(client_a.view)
	var event_sig_b := _active_signature(client_b.view)
	var next_sig_a := _next_signature(client_a.view)
	var next_sig_b := _next_signature(client_b.view)
	var skill_sig_a := _skills_signature(client_a.view)
	var skill_sig_b := _skills_signature(client_b.view)
	var saved_work_row := _skill_row(client_a, _work_skill_name())

	await _logout(client_a)
	await _logout(client_b)
	client_a.queue_free()
	client_b.queue_free()
	world.queue_free()
	await process_frame
	await process_frame

	# Restart the real server on the same store and log both players back in.
	var world_again = await _start_server(store_path)
	if world_again == null:
		_finish()
		return
	_set_clock(world_again, 1, event_minute)
	await create_timer(0.25).timeout
	var again_a = await _login_and_enter(world_again, 1, email_a, password, name_a, id_a)
	var again_b = await _login_and_enter(world_again, 2, email_b, password, name_b, id_b)
	if again_a == null or again_b == null:
		_finish()
		return
	await _refresh_views(again_a, again_b)
	_check_restored(again_a, name_a, saved_a, "map/tile", "town")
	_check_restored(again_b, name_b, saved_b, "map/tile", "town")
	_check_map_view(again_a, "town")
	_check_map_view(again_b, "town")
	if _near_state(again_a, String(town_door["id"])) != "open":
		_fail(
			"persistence check failed: town door state after restart for player A is "
			+ _near_state(again_a, String(town_door["id"]))
			+ ", not open"
		)
	if _near_state(again_b, String(town_door["id"])) != "open":
		_fail(
			"persistence check failed: town door state after restart for player B is "
			+ _near_state(again_b, String(town_door["id"]))
			+ ", not open"
		)
	if _active_signature(again_a.view) != event_sig_a or _active_signature(again_b.view) != event_sig_b:
		_fail("persistence check failed: the active event state changed across the restart")
	if _next_signature(again_a.view) != next_sig_a or _next_signature(again_b.view) != next_sig_b:
		_fail("persistence check failed: the next event schedule changed across the restart")
	if _skills_signature(again_a.view) != skill_sig_a:
		_fail("persistence check failed: player A skills changed across the restart")
	if _skills_signature(again_b.view) != skill_sig_b:
		_fail("persistence check failed: player B skills changed across the restart")
	_check_restored_inventory(again_a, saved_a, "A")
	_check_restored_inventory(again_b, saved_b, "B")
	_check_restored_work_row(again_a, saved_work_row)
	_check_second_player_near(again_a, name_a, again_b, name_b)

	# Town chest states survived per character.
	if not await _both_near_entry(again_a, again_b, "town", town_chest):
		_finish()
		return
	_check_restored_near(again_a, town_chest, "taken", "player A")
	_check_restored_near(again_b, town_chest, "taken", "player B")
	_check_panel_nearby(again_a, town_chest)
	_check_panel_nearby(again_b, town_chest)

	# Go back to wood and confirm the per-character chest, shared lever and
	# campfire light all match the saved state.
	current = await _travel_to(again_a, again_b, "town", "wild")
	if current != "wild":
		_finish()
		return
	current = await _travel_to(again_a, again_b, current, "wood")
	if current != "wood":
		_finish()
		return
	_check_map_view(again_a, "wood")
	_check_map_view(again_b, "wood")
	if not await _both_near_entry(again_a, again_b, "wood", wood_chest):
		_finish()
		return
	_check_restored_near(again_a, wood_chest, "taken", "player A")
	_check_restored_near(again_b, wood_chest, "ready", "player B")
	if not await _both_near_entry(again_a, again_b, "wood", wood_lever):
		_finish()
		return
	_check_restored_near(again_a, wood_lever, _entry_state_after(wood_lever, "closed"), "player A")
	_check_restored_near(again_b, wood_lever, _entry_state_after(wood_lever, "closed"), "player B")
	if not await _both_near_entry(again_a, again_b, "wood", wood_campfire):
		_finish()
		return
	_check_restored_near(again_a, wood_campfire, "lit", "player A")
	_check_restored_near(again_b, wood_campfire, "lit", "player B")
	_check_panel_nearby(again_a, wood_campfire)
	_check_panel_nearby(again_b, wood_campfire)
	completed = true
	_finish()


func _finish() -> void:
	if not completed and failures.is_empty():
		_fail("the play through stopped before the end")
	for node: Variant in clients:
		if is_instance_valid(node):
			(node as Node).queue_free()
	for node: Variant in worlds:
		if is_instance_valid(node):
			(node as Node).queue_free()
	await process_frame
	await process_frame
	if not base.is_empty():
		_remove(base)
	if failures.is_empty():
		print("PLAY THROUGH OK")
		quit(0)
		return
	for failure: String in failures:
		printerr("PLAY THROUGH FAIL: " + failure)
	quit(1)


func _fail(line: String) -> void:
	failures.append(line)


func _load_data() -> void:
	var areas_doc: Variant = _read_json(AREAS_PATH)
	var int_doc: Variant = _read_json(INTERACTIVES_PATH)
	var ev_doc: Variant = _read_json(EVENTS_PATH)
	var parsed_shop: Variant = _read_json(SHOP_PATH)
	var parsed_rest: Variant = _read_json(REST_PATH)
	var skills_doc: Variant = _read_json(SKILLS_PATH)
	if typeof(areas_doc) == TYPE_DICTIONARY:
		for raw_entry: Variant in (areas_doc as Dictionary).get("areas", []):
			if typeof(raw_entry) != TYPE_DICTIONARY:
				continue
			var entry: Dictionary = raw_entry
			var area_id := String(entry.get("id", ""))
			if area_id.is_empty():
				continue
			map_entries[area_id] = entry
			area_order.append(area_id)
			var map = MapLoader.new()
			if not map.load_file(String(entry.get("file", ""))):
				_fail("map failed to load for area " + area_id + ": " + str(map.errors))
			else:
				maps[area_id] = map
	if typeof(int_doc) == TYPE_DICTIONARY:
		for raw_entry: Variant in (int_doc as Dictionary).get("interactives", []):
			if typeof(raw_entry) != TYPE_DICTIONARY:
				continue
			var entry: Dictionary = raw_entry
			interactives.append(entry)
			interactive_by_id[String(entry.get("id", ""))] = entry
	if typeof(ev_doc) == TYPE_DICTIONARY:
		events_doc = ev_doc
		for raw_event: Variant in events_doc.get("events", []):
			if typeof(raw_event) == TYPE_DICTIONARY:
				events_list.append(raw_event)
	if typeof(parsed_shop) == TYPE_DICTIONARY:
		shop_config = parsed_shop
	if typeof(parsed_rest) == TYPE_DICTIONARY:
		rest_config = parsed_rest
	if rest_config.is_empty():
		rest_config = WorldRest.load_config()
	if typeof(skills_doc) == TYPE_DICTIONARY:
		for raw_entry: Variant in (skills_doc as Dictionary).get("skills", []):
			if typeof(raw_entry) == TYPE_DICTIONARY:
				var entry: Dictionary = raw_entry
				skills_by_id[String(entry.get("id", ""))] = entry
	if map_entries.is_empty():
		_fail("areas.json has no areas")
	if events_list.is_empty():
		_fail("events.json has no events")
	if shop_config.is_empty():
		_fail("shop.json is missing or empty")
	_check_data_failures()


func _check_data_failures() -> void:
	for area_id: String in area_order:
		var entry: Dictionary = map_entries.get(area_id, {})
		for raw_exit: Variant in entry.get("exits", []):
			if typeof(raw_exit) != TYPE_DICTIONARY:
				continue
			var exit: Dictionary = raw_exit
			var to_id := String(exit.get("to", ""))
			if not map_entries.has(to_id):
				_fail("travel check failed: exit " + area_id + " -> " + to_id + " names a missing area")
				continue
			if _exit_for(to_id, area_id).is_empty():
				_fail(
					"travel check failed: exit "
					+ area_id
					+ " -> "
					+ to_id
					+ " has no matching return exit in "
					+ to_id
				)
	if maps.has("town"):
		var town_map = maps["town"]
		var expected_rest: Vector2i = WorldRest.REST_TILE
		if town_map.rest != expected_rest:
			_fail(
				"rest check failed: town rest tile is "
				+ _tile_text(town_map.rest)
				+ ", not "
				+ _tile_text(expected_rest)
			)
	var rest_gain := int(rest_config.get("health_per_tick", 0))
	if rest_gain <= 0:
		_fail("rest check failed: health_per_tick in rest.json is " + str(rest_gain) + ", must be above zero")
	var rest_step := float(rest_config.get("seconds_per_tick", 0.0))
	if rest_step <= 0.0:
		_fail("rest check failed: seconds_per_tick in rest.json is " + str(rest_step) + ", must be above zero")
	var shop_items_raw: Variant = shop_config.get("items", {})
	if typeof(shop_items_raw) != TYPE_DICTIONARY:
		_fail("shop check failed: shop.json has no items table")
		return
	for raw_id: Variant in shop_items_raw:
		var item_id := String(raw_id)
		var row_raw: Variant = (shop_items_raw as Dictionary)[raw_id]
		if typeof(row_raw) != TYPE_DICTIONARY:
			_fail("shop check failed: price row for " + item_id + " is not an object")
			continue
		var row: Dictionary = row_raw
		for side: String in ["buy", "sell"]:
			var raw_price: Variant = row.get(side, null)
			if typeof(raw_price) != TYPE_INT and typeof(raw_price) != TYPE_FLOAT:
				_fail("shop check failed: " + side + " price for " + item_id + " is not a number")
				continue
			var price := int(raw_price)
			if price <= 0:
				_fail(
					"shop check failed: "
					+ side
					+ " price for "
					+ item_id
					+ " is "
					+ str(price)
					+ ", must be above zero"
				)


func _tile_text(tile: Vector2i) -> String:
	return str(tile.x) + ", " + str(tile.y)


func _read_json(path: String) -> Variant:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		_fail("JSON file is missing or not an object: " + path)
		return {}
	return parsed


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
		_fail("the real server did not start on a free port")
	else:
		_fail("the real server did not start: " + "; ".join(PackedStringArray(last_errors)))
	return null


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
		_fail("the server did not answer account action " + action)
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
		_fail("account was not made for " + name + ": " + String(made.get("line", "")))
		return {}
	var created: Dictionary = await _account_call(client, "create_character", {"name": name})
	if not bool(created.get("ok", false)):
		_fail("character was not made for " + name + ": " + String(created.get("line", "")))
		return {}
	var id := _id_of(client, name)
	if id.is_empty():
		_fail("the new character is missing from the list for " + name)
		return {}
	var entered: Dictionary = await _account_call(client, "enter", {"character": id})
	if not bool(entered.get("ok", false)):
		_fail("enter failed for " + name + ": " + String(entered.get("line", "")))
		return {}
	if client.view.is_empty():
		_fail("the client did not receive a view for " + name)
		return {}
	return {"client": client, "id": id}


func _login_and_enter(world, peer: int, email: String, password: String, name: String, id: String):
	var client = _make_client(world, peer, name)
	var logged: Dictionary = await _account_call(
		client, "login", {"email": email, "password": password}
	)
	if not bool(logged.get("ok", false)):
		_fail("login failed for " + name + ": " + String(logged.get("line", "")))
		return null
	var use_id := id
	if use_id.is_empty():
		use_id = _id_of(client, name)
	if use_id.is_empty():
		_fail("the saved character is missing from the account list for " + name)
		return null
	var entered: Dictionary = await _account_call(client, "enter", {"character": use_id})
	if not bool(entered.get("ok", false)):
		_fail("enter after restart failed for " + name + ": " + String(entered.get("line", "")))
		return null
	if client.view.is_empty():
		_fail("the client did not receive a view after restart for " + name)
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
	_fail("logout was not answered: " + str(client.login_result))


func _refresh_views(client_a, client_b) -> void:
	client_a.submit_command("who")
	client_b.submit_command("who")
	await create_timer(0.05).timeout


func _set_clock(world, day_value: int, minute_value: int) -> void:
	world.rules.env.set_time(day_value, minute_value)


func _tile_of(view: Dictionary) -> Vector2i:
	var you: Variant = view.get("you", {})
	if typeof(you) != TYPE_DICTIONARY:
		return Vector2i(-1, -1)
	return Vector2i(int((you as Dictionary).get("x", -1)), int((you as Dictionary).get("y", -1)))


func _client_tile(client) -> Vector2i:
	return _tile_of(client.view)


func _area_name(map_id: String) -> String:
	if map_entries.has(map_id):
		return String((map_entries[map_id] as Dictionary).get("name", map_id))
	return map_id


func _is_exit_tile(map_id: String, tile: Vector2i) -> bool:
	if not map_entries.has(map_id):
		return false
	var entry: Dictionary = map_entries[map_id]
	for raw_exit: Variant in entry.get("exits", []):
		if typeof(raw_exit) != TYPE_DICTIONARY:
			continue
		var exit: Dictionary = raw_exit
		if int(exit.get("x", -1)) == tile.x and int(exit.get("y", -1)) == tile.y:
			return true
	return false


func _exit_for(map_id: String, to_id: String) -> Dictionary:
	if not map_entries.has(map_id):
		return {}
	var entry: Dictionary = map_entries[map_id]
	for raw_exit: Variant in entry.get("exits", []):
		if typeof(raw_exit) != TYPE_DICTIONARY:
			continue
		var exit: Dictionary = raw_exit
		if String(exit.get("to", "")) == to_id:
			return exit
	return {}


func _exit_tile(exit: Dictionary) -> Vector2i:
	return Vector2i(int(exit.get("x", -1)), int(exit.get("y", -1)))


func _find_entry(map_id: String, kind: String, effect_kind := "") -> Dictionary:
	for raw_entry: Variant in interactives:
		if typeof(raw_entry) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = raw_entry
		if map_id != "" and String(entry.get("map", "")) != map_id:
			continue
		if String(entry.get("kind", "")) != kind:
			continue
		var effect: Dictionary = entry.get("effect", {})
		if effect_kind != "" and String(effect.get("kind", "")) != effect_kind:
			continue
		return entry
	if map_id != "":
		return _find_entry("", kind, effect_kind)
	return {}


func _entry_id(entry: Dictionary) -> String:
	return String(entry.get("id", ""))


func _entry_tile(entry: Dictionary) -> Vector2i:
	return Vector2i(int(entry.get("x", -1)), int(entry.get("y", -1)))


func _entry_state_after(entry: Dictionary, default_state: String) -> String:
	var kind := String(entry.get("effect", {}).get("kind", ""))
	if kind in ["open_close", "open", "close"]:
		var effect: Dictionary = entry.get("effect", {})
		var mode := String(effect.get("mode", ""))
		if mode == "open" or kind == "open":
			return "open"
		if mode == "close" or kind == "close":
			return "closed"
		# A toggle starts from starts_open and flips once.
		return "closed" if bool(effect.get("starts_open", false)) else "open"
	return default_state


func _find_reach_tile(
	client,
	map_id: String,
	from: Vector2i,
	centers: Array,
	reaches: Array,
	avoid: Array,
	near_tile: Vector2i
) -> Vector2i:
	if not maps.has(map_id):
		_fail("no loaded map " + map_id)
		return Vector2i(-1, -1)
	var map = maps[map_id]
	var people_tiles: Dictionary = {}
	for raw_person: Variant in client.view.get("townspeople", []):
		if typeof(raw_person) == TYPE_DICTIONARY:
			var person: Dictionary = raw_person
			people_tiles[Vector2i(int(person.get("x", -1)), int(person.get("y", -1)))] = true
	var interactive_tiles: Dictionary = {}
	for raw_entry: Variant in interactives:
		if typeof(raw_entry) == TYPE_DICTIONARY:
			var entry: Dictionary = raw_entry
			if String(entry.get("map", "")) == map_id:
				interactive_tiles[Vector2i(int(entry.get("x", -1)), int(entry.get("y", -1)))] = true
	var best := Vector2i(-1, -1)
	var best_score := 1 << 30
	for y in map.height:
		for x in map.width:
			var tile := Vector2i(x, y)
			if not map.walkable(x, y):
				continue
			if _is_exit_tile(map_id, tile):
				continue
			if avoid.has(tile) or people_tiles.has(tile) or interactive_tiles.has(tile):
				continue
			if near_tile.x >= 0 and near_tile.y >= 0 and tile == near_tile:
				continue
			# In town, the bank reach is a busy spot: interactive use and the
			# shop refuse there, so pick a free reach tile outside it.
			if (
				map_id == "town"
				and absi(tile.x - WorldBank.BANK_TILE.x) + absi(tile.y - WorldBank.BANK_TILE.y) <= WorldBank.BANK_DISTANCE
			):
				continue
			var inside := true
			for i in centers.size():
				var center: Vector2i = centers[i]
				var reach: int = int(reaches[i])
				if absi(tile.x - center.x) + absi(tile.y - center.y) > reach:
					inside = false
					break
			if not inside:
				continue
			var path_len := 0
			if tile != from:
				var route: Array = PathFinder.find(map, from, tile)
				if route.is_empty():
					continue
				var crosses_exit := false
				for raw_step: Variant in route:
					if typeof(raw_step) == TYPE_VECTOR2I and _is_exit_tile(map_id, raw_step):
						crosses_exit = true
						break
				if crosses_exit:
					continue
				path_len = route.size()
			elif _is_exit_tile(map_id, from):
				continue
			var score := path_len * 2
			for center: Vector2i in centers:
				score += absi(tile.x - center.x) + absi(tile.y - center.y)
			if near_tile.x >= 0 and near_tile.y >= 0:
				score += absi(tile.x - near_tile.x) + absi(tile.y - near_tile.y)
			if score < best_score:
				best_score = score
				best = tile
	if best.x < 0:
		_fail("no reachable free tile in " + map_id + " for centers " + str(centers))
	return best


func _walk_reach(
	client,
	map_id: String,
	centers: Array,
	reaches: Array,
	avoid: Array,
	near_tile: Vector2i
) -> bool:
	if String(client.view.get("map", "")) != map_id:
		_fail("player is on map " + String(client.view.get("map", "")) + " not " + map_id)
		return false
	var target := _find_reach_tile(client, map_id, _client_tile(client), centers, reaches, avoid, near_tile)
	if target.x < 0:
		return false
	return await _walk_client(client, map_id, target)


func _walk_client(client, map_id: String, target: Vector2i) -> bool:
	if String(client.view.get("map", "")) != map_id:
		_fail("cannot walk on " + map_id + " from " + String(client.view.get("map", "")))
		return false
	if _client_tile(client) == target:
		return true
	if _is_exit_tile(map_id, target):
		_fail("the planned walk target is an exit tile: " + str(target))
		return false
	client.send("walk", {"to": {"x": target.x, "y": target.y}})
	var view: Dictionary = client.view
	if String(view.get("refused", "")) != "":
		_fail("walk refused on " + map_id + " to " + str(target) + ": " + String(view.get("refused", "")))
		return false
	var deadline := Time.get_ticks_msec() + WALK_TIMEOUT_MS
	while Time.get_ticks_msec() < deadline:
		view = client.view
		if String(view.get("map", "")) != map_id:
			_fail("walk left " + map_id + " by accident: now on " + String(view.get("map", "")))
			return false
		var path_raw: Variant = view.get("path", [])
		var path_empty := typeof(path_raw) != TYPE_ARRAY or (path_raw as Array).is_empty()
		if _tile_of(view) == target and path_empty:
			return true
		if String(view.get("line", "")) == WorldRules.EXIT_BLOCKED_LINE:
			_fail("walk was blocked as an exit on " + map_id)
			return false
		await create_timer(STEP_POLL).timeout
	_fail("walk timed out on " + map_id + " to " + str(target) + " at " + str(_client_tile(client)))
	return false


func _off_exit_neighbors(map, map_id: String, tile: Vector2i) -> int:
	var count := 0
	for step: Vector2i in [Vector2i(0, 1), Vector2i(1, 0), Vector2i(0, -1), Vector2i(-1, 0)]:
		var next := tile + step
		if map.walkable(next.x, next.y) and not _is_exit_tile(map_id, next):
			count += 1
	return count


func _map_anchor_tile(map_id: String) -> Vector2i:
	var map = maps[map_id]
	if map.mark.x >= 0 and map.mark.y >= 0 and map.walkable(map.mark.x, map.mark.y):
		return map.mark
	var cx: int = int(map.width) / 2
	var cy: int = int(map.height) / 2
	for radius in 8:
		for dy in range(-radius, radius + 1):
			for dx in range(-radius, radius + 1):
				var x: int = cx + int(dx)
				var y: int = cy + int(dy)
				if map.walkable(x, y) and not _is_exit_tile(map_id, Vector2i(x, y)):
					return Vector2i(x, y)
	return Vector2i(-1, -1)


func _path_crosses_exit(map_id: String, route: Array) -> bool:
	for raw_step: Variant in route:
		if typeof(raw_step) == TYPE_VECTOR2I and _is_exit_tile(map_id, raw_step):
			return true
	return false


func _find_off_exit_tile(map_id: String, from: Vector2i, avoid: Array) -> Vector2i:
	var map = maps[map_id]
	var anchor := _map_anchor_tile(map_id)
	var best := Vector2i(-1, -1)
	var best_score := 1 << 30
	for y in map.height:
		for x in map.width:
			var tile := Vector2i(x, y)
			if not map.walkable(x, y) or _is_exit_tile(map_id, tile) or avoid.has(tile):
				continue
			if tile == from:
				if not _is_exit_tile(map_id, from):
					return from
				continue
			var route: Array = PathFinder.find(map, from, tile)
			if route.is_empty() or _path_crosses_exit(map_id, route):
				continue
			if anchor.x >= 0:
				var to_anchor: Array = PathFinder.find(map, tile, anchor)
				if to_anchor.is_empty() or _path_crosses_exit(map_id, to_anchor):
					continue
			# Short path first, then prefer a tile with more open non-exit
			# neighbours so a later walk is less likely to cut back through the exit.
			var score := route.size() * 100 - _off_exit_neighbors(map, map_id, tile)
			if score < best_score:
				best_score = score
				best = tile
	return best


func _walk_off_exit(client, map_id: String, avoid: Array) -> bool:
	if String(client.view.get("map", "")) != map_id:
		_fail("player is not on " + map_id + " when leaving the exit")
		return false
	var from := _client_tile(client)
	if not _is_exit_tile(map_id, from):
		return true
	var target := _find_off_exit_tile(map_id, from, avoid)
	if target.x < 0:
		_fail("no free tile to step off the exit in " + map_id)
		return false
	return await _walk_client(client, map_id, target)


func _walk_into_exit(client, from_map: String, exit_tile: Vector2i, to_map: String) -> bool:
	if String(client.view.get("map", "")) != from_map:
		_fail("travel check failed: player is not on " + from_map + " before travel to " + to_map)
		return false
	var deadline := Time.get_ticks_msec() + TRAVEL_TIMEOUT_MS
	while Time.get_ticks_msec() < deadline:
		var view: Dictionary = client.view
		if String(view.get("map", "")) == to_map:
			return true
		if String(view.get("map", "")) != from_map:
			_fail(
				"travel check failed: travel from "
				+ from_map
				+ " went to "
				+ String(view.get("map", ""))
				+ " not "
				+ to_map
			)
			return false
		if _client_tile(client) == exit_tile:
			if String(view.get("line", "")) == WorldRules.EXIT_BLOCKED_LINE:
				await create_timer(0.15).timeout
				continue
		client.send("walk", {"to": {"x": exit_tile.x, "y": exit_tile.y}})
		view = client.view
		if String(view.get("refused", "")) != "":
			_fail(
				"travel check failed: exit walk refused "
				+ from_map
				+ " -> "
				+ to_map
				+ ": "
				+ String(view.get("refused", ""))
			)
			return false
		while Time.get_ticks_msec() < deadline:
			view = client.view
			if String(view.get("map", "")) == to_map:
				return true
			if String(view.get("map", "")) != from_map:
				_fail(
					"travel check failed: travel from "
					+ from_map
					+ " went to "
					+ String(view.get("map", ""))
					+ " not "
					+ to_map
				)
				return false
			if String(view.get("line", "")) == WorldRules.EXIT_BLOCKED_LINE:
				break
			await create_timer(STEP_POLL).timeout
	_fail(
		"travel check failed: timed out "
		+ from_map
		+ " -> "
		+ to_map
		+ " from "
		+ _tile_text(_client_tile(client))
	)
	return false


func _travel_both(client_a, client_b, from_map: String, to_map: String) -> bool:
	var exit := _exit_for(from_map, to_map)
	if exit.is_empty():
		_fail("travel check failed: no exit from " + from_map + " to " + to_map + " in areas.json")
		return false
	var exit_tile := _exit_tile(exit)
	if String(client_a.view.get("map", "")) != from_map or String(client_b.view.get("map", "")) != from_map:
		_fail("travel check failed: both players are not on " + from_map + " before travel to " + to_map)
		return false
	if not await _walk_into_exit(client_a, from_map, exit_tile, to_map):
		return false
	if not await _walk_off_exit(client_a, to_map, []):
		return false
	if not await _walk_into_exit(client_b, from_map, exit_tile, to_map):
		return false
	if not await _walk_off_exit(client_b, to_map, [_client_tile(client_a)]):
		return false
	if String(client_a.view.get("map", "")) != to_map or String(client_b.view.get("map", "")) != to_map:
		_fail("travel check failed: travel did not put both players on " + to_map)
		return false
	return true


func _area_route(from_id: String, to_id: String) -> Array:
	if from_id == to_id:
		return [from_id]
	var queue: Array = [from_id]
	var came := {from_id: from_id}
	var head := 0
	while head < queue.size():
		var here := String(queue[head])
		head += 1
		if here == to_id:
			break
		if not map_entries.has(here):
			continue
		var entry: Dictionary = map_entries[here]
		for raw_exit: Variant in entry.get("exits", []):
			if typeof(raw_exit) != TYPE_DICTIONARY:
				continue
			var next := String((raw_exit as Dictionary).get("to", ""))
			if next.is_empty() or not map_entries.has(next) or came.has(next):
				continue
			came[next] = here
			queue.append(next)
	if not came.has(to_id):
		return []
	var out: Array = []
	var at := to_id
	while at != from_id:
		out.push_front(at)
		at = String(came[at])
	out.push_front(from_id)
	return out


func _travel_to(client_a, client_b, from_id: String, to_id: String) -> String:
	var route := _area_route(from_id, to_id)
	if route.is_empty():
		_fail("no route in areas.json from " + from_id + " to " + to_id)
		return from_id
	var current := from_id
	for i in range(1, route.size()):
		var next := String(route[i])
		if not await _travel_both(client_a, client_b, current, next):
			return current
		current = next
	return current


func _both_near_entry(client_a, client_b, map_id: String, entry: Dictionary) -> bool:
	if entry.is_empty():
		_fail("missing interactive for " + map_id)
		return false
	var entry_map := String(entry.get("map", ""))
	if entry_map != map_id:
		_fail("interactive " + _entry_id(entry) + " is on " + entry_map + " not " + map_id)
		return false
	var target := _entry_tile(entry)
	if String(client_a.view.get("map", "")) != map_id or String(client_b.view.get("map", "")) != map_id:
		_fail("both players must be on " + map_id + " to use " + _entry_id(entry))
		return false
	var pos_b := _client_tile(client_b)
	if not await _walk_reach(
		client_a,
		map_id,
		[target],
		[WorldInteractives.INTERACTIVE_DISTANCE],
		[],
		pos_b
	):
		return false
	var pos_a := _client_tile(client_a)
	if not await _walk_reach(
		client_b,
		map_id,
		[target],
		[WorldInteractives.INTERACTIVE_DISTANCE],
		[pos_a],
		pos_a
	):
		return false
	if not _has_near(client_a, _entry_id(entry)):
		_fail("player A is not near " + _entry_id(entry) + " after walking")
		return false
	if not _has_near(client_b, _entry_id(entry)):
		_fail("player B is not near " + _entry_id(entry) + " after walking")
		return false
	return true


func _near_entry(client, entry_id: String) -> Dictionary:
	var near_raw: Variant = client.view.get("interactives", [])
	if typeof(near_raw) != TYPE_ARRAY:
		return {}
	for raw_entry: Variant in near_raw:
		if typeof(raw_entry) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = raw_entry
		if String(entry.get("id", "")) == entry_id:
			return entry
	return {}


func _has_near(client, entry_id: String) -> bool:
	return not _near_entry(client, entry_id).is_empty()


func _near_state(client, entry_id: String) -> String:
	var entry := _near_entry(client, entry_id)
	return String(entry.get("state", ""))


func _check_near_state(client, entry: Dictionary, expected: String) -> void:
	var entry_id := _entry_id(entry)
	var near := _near_entry(client, entry_id)
	if near.is_empty():
		_fail("nearby interactives do not include " + entry_id)
		return
	if String(near.get("kind", "")) != String(entry.get("kind", "")):
		_fail("nearby kind is wrong for " + entry_id)
	if String(near.get("label", "")) != String(entry.get("label", "")):
		_fail("nearby label is wrong for " + entry_id)
	if String(near.get("map", "")) != String(entry.get("map", "")):
		_fail("nearby map is wrong for " + entry_id)
	if int(near.get("x", -1)) != int(entry.get("x", -1)) or int(near.get("y", -1)) != int(entry.get("y", -1)):
		_fail("nearby tile is wrong for " + entry_id)
	if String(near.get("state", "")) != expected:
		_fail(
			"nearby state for "
			+ entry_id
			+ " is "
			+ String(near.get("state", ""))
			+ " not "
			+ expected
		)


func _wait_state(client, entry_id: String, expected: String, timeout_ms := 2500) -> bool:
	var deadline := Time.get_ticks_msec() + timeout_ms
	while Time.get_ticks_msec() < deadline:
		if _near_state(client, entry_id) == expected:
			return true
		await create_timer(STEP_POLL).timeout
	_fail("state for " + entry_id + " is " + _near_state(client, entry_id) + " not " + expected)
	return false


func _check_panel_nearby(client, entry: Dictionary) -> void:
	var entry_id := _entry_id(entry)
	var near := _near_entry(client, entry_id)
	if near.is_empty():
		return
	var label := String(near.get("label", ""))
	var state := String(near.get("state", ""))
	if label.is_empty():
		_fail("nearby panel has no label for " + entry_id)
		return
	var panel: String = client.map_panel_text()
	var expected := label + (" (" + state + ")" if not state.is_empty() else "")
	if panel.find("Nearby: ") < 0 or panel.find(expected) < 0:
		_fail("map panel does not show " + expected + " for " + entry_id + ": " + panel)


func _use_entry(client, entry: Dictionary) -> bool:
	var entry_id := _entry_id(entry)
	var near := _near_entry(client, entry_id)
	if near.is_empty():
		_fail("cannot use " + entry_id + ": it is not in nearby interactives")
		return false
	var effect: Dictionary = entry.get("effect", {})
	var effect_kind := String(effect.get("kind", ""))
	var label := String(entry.get("label", ""))
	var expected_line := ""
	var expected_state := ""
	var item_id := String(effect.get("item", ""))
	var item_count := maxi(1, int(effect.get("count", 1)))
	var before_count := _inventory_count(client, item_id) if effect_kind == "take_once" else 0
	var current_state := String(near.get("state", ""))
	match effect_kind:
		"read_text":
			expected_line = String(entry.get("description", ""))
			expected_state = "ready"
		"take_once":
			if current_state == "taken":
				_fail("chest " + entry_id + " is already taken for this player")
				return false
			expected_line = WorldGround.take_line(item_id, item_count)
			expected_state = "taken"
		"open_close", "open", "close":
			var mode := String(effect.get("mode", ""))
			if mode.is_empty():
				mode = "toggle"
				if effect_kind == "open":
					mode = "open"
				elif effect_kind == "close":
					mode = "close"
			var current_open := current_state == "open"
			var desired := not current_open
			if mode == "open":
				desired = true
			elif mode == "close":
				desired = false
			if desired == current_open:
				_fail("chosen " + entry_id + " is already in its target state (" + current_state + ")")
				return false
			expected_state = "open" if desired else "closed"
			expected_line = ("you open the " if desired else "you close the ") + label
		"light":
			if current_state == "lit":
				_fail("chosen campfire " + entry_id + " is already lit")
				return false
			expected_line = "you light the " + label
			expected_state = "lit"
		_:
			_fail("test cannot use effect kind " + effect_kind + " on " + entry_id)
			return false
	client.submit_command("use " + entry_id)
	var view: Dictionary = client.view
	var refused := String(view.get("refused", ""))
	if not refused.is_empty():
		_fail("use " + entry_id + " was refused: " + refused)
		return false
	var line := String(view.get("line", ""))
	if line != expected_line:
		_fail("use " + entry_id + " line is '" + line + "' not '" + expected_line + "'")
	if _near_state(client, entry_id) != expected_state:
		_fail(
			"use "
			+ entry_id
			+ " left state "
			+ _near_state(client, entry_id)
			+ " not "
			+ expected_state
		)
	if effect_kind == "take_once":
		var after_count := _inventory_count(client, item_id)
		if after_count != before_count + item_count:
			_fail(
				"chest "
				+ entry_id
				+ " did not add "
				+ str(item_count)
				+ " of "
				+ item_id
			)
	_check_client_inventory(client)
	return true


func _use_chest_per_character(client_a, name_a: String, client_b, name_b: String, entry: Dictionary) -> bool:
	var entry_id := _entry_id(entry)
	var item_id := String(entry.get("effect", {}).get("item", ""))
	var count := maxi(1, int(entry.get("effect", {}).get("count", 1)))
	var b_before := _inventory_count(client_b, item_id)
	if not _use_entry(client_a, entry):
		return false
	if _near_state(client_b, entry_id) != "ready":
		_fail("chest state for " + name_b + " is not ready after " + name_a + " took it: " + _near_state(client_b, entry_id))
	if _inventory_count(client_b, item_id) != b_before:
		_fail("taking a chest for " + name_a + " changed " + name_b + " inventory")
	if _inventory_count(client_a, item_id) != count:
		_fail("first chest take for " + name_a + " did not add the item count")
	# A second take by A is refused and changes nothing.
	var a_after := _inventory_count(client_a, item_id)
	client_a.submit_command("use " + entry_id)
	if String(client_a.view.get("refused", "")) != WorldInteractives.ALREADY_USED_LINE:
		_fail("a second chest use by " + name_a + " was not refused with already used")
	if _inventory_count(client_a, item_id) != a_after:
		_fail("a refused second chest use changed the inventory")
	if not _use_entry(client_b, entry):
		return false
	if _near_state(client_a, entry_id) != "taken" or _near_state(client_b, entry_id) != "taken":
		_fail("both players do not see their own chest state taken after both took it")
	if _inventory_count(client_b, item_id) != b_before + count:
		_fail("second chest take for " + name_b + " did not add the item count")
	return true


func _use_chest_one_player(client_a, client_b, entry: Dictionary) -> bool:
	var entry_id := _entry_id(entry)
	var item_id := String(entry.get("effect", {}).get("item", ""))
	var count := maxi(1, int(entry.get("effect", {}).get("count", 1)))
	var b_before := _inventory_count(client_b, item_id)
	if not _use_entry(client_a, entry):
		return false
	if _near_state(client_a, entry_id) != "taken":
		_fail("taking the wood chest did not show taken for player A")
	if _near_state(client_b, entry_id) != "ready":
		_fail("the wood chest is not ready for player B after player A took it")
	if _inventory_count(client_b, item_id) != b_before:
		_fail("taking the wood chest for A changed B inventory")
	if _inventory_count(client_a, item_id) < count:
		_fail("taking the wood chest for A did not add the item")
	return true


func _shared_open_close(client_a, client_b, entry: Dictionary, close_with_b: bool, expect_open: bool) -> bool:
	if not _use_entry(client_a, entry):
		return false
	var first_state := "open" if expect_open else "closed"
	if not await _wait_state(client_b, _entry_id(entry), first_state):
		return false
	if close_with_b:
		if not _use_entry(client_b, entry):
			return false
		if not await _wait_state(client_a, _entry_id(entry), "closed"):
			return false
	return true


func _inventory_count(client, item_id: String) -> int:
	var raw: Variant = client.view.get("inventory", [])
	if typeof(raw) != TYPE_ARRAY:
		return 0
	var count := 0
	for entry: Variant in raw:
		if String(entry) == item_id:
			count += 1
	return count


func _check_client_inventory(client) -> void:
	var view_raw: Variant = client.view.get("inventory", [])
	var view_list: Array = []
	if typeof(view_raw) == TYPE_ARRAY:
		for entry: Variant in view_raw:
			view_list.append(String(entry))
	var own_raw: Variant = client.own_inventory
	var own_list: Array = []
	if typeof(own_raw) == TYPE_ARRAY:
		for entry: Variant in own_raw:
			own_list.append(String(entry))
	view_list.sort()
	own_list.sort()
	if view_list != own_list:
		_fail("client own inventory " + str(own_list) + " does not match the server view " + str(view_list))


func _walk_work_and_shop(client) -> bool:
	return await _walk_reach(
		client,
		"town",
		[WorldWork.WORK_TILE, WorldLife.SHOP_TILE],
		[WorldWork.WORK_DISTANCE, WorldShop.SHOP_DISTANCE],
		[],
		Vector2i(-1, -1)
	)


func _work_skill_name() -> String:
	var entry: Dictionary = skills_by_id.get(WorldWork.SKILL_ID, {})
	return String(entry.get("name", WorldWork.SKILL_ID))


func _skill_row(client, skill_name: String) -> Dictionary:
	var skills_raw: Variant = client.view.get("skills", {})
	if typeof(skills_raw) != TYPE_DICTIONARY:
		return {}
	var rows: Variant = (skills_raw as Dictionary).get("rows", [])
	if typeof(rows) != TYPE_ARRAY:
		return {}
	for raw_row: Variant in rows:
		if typeof(raw_row) != TYPE_DICTIONARY:
			continue
		var row: Dictionary = raw_row
		if String(row.get("kind", "")) == "skill" and String(row.get("name", "")) == skill_name:
			return row
	return {}


func _work_once(client_a, client_b) -> bool:
	if not await _walk_work_and_shop(client_a):
		return false
	if not await _walk_reach(
		client_b,
		"town",
		[WorldWork.WORK_TILE],
		[WorldWork.WORK_DISTANCE],
		[_client_tile(client_a)],
		_client_tile(client_a)
	):
		return false
	if not _near_within(client_a, WorldWork.WORK_TILE, WorldWork.WORK_DISTANCE):
		_fail("player A did not reach the work tile distance")
		return false
	var skill_name := _work_skill_name()
	var before_row := _skill_row(client_a, skill_name)
	if before_row.is_empty():
		_fail("the work skill row is missing from the skill view: " + skill_name)
		return false
	client_a.submit_command("work")
	if String(client_a.view.get("refused", "")) != "":
		_fail("work was refused: " + String(client_a.view.get("refused", "")))
		return false
	var line := String(client_a.view.get("line", ""))
	var expected := WorldWork.work_line(skill_name)
	if line != expected:
		_fail("work line is '" + line + "' not '" + expected + "'")
	var after_row := _skill_row(client_a, skill_name)
	if after_row.is_empty():
		_fail("the work skill row is missing after work: " + skill_name)
		return false
	var rose := (
		int(after_row.get("level", 0)) > int(before_row.get("level", 0))
		or int(after_row.get("to_next", 0)) < int(before_row.get("to_next", 0))
	)
	if not rose and JSON.stringify(after_row) == JSON.stringify(before_row):
		_fail("one work act did not raise the skill view row: " + JSON.stringify(before_row))
	_check_client_inventory(client_a)
	return true


func _near_within(client, center: Vector2i, reach: int) -> bool:
	var here := _client_tile(client)
	return absi(here.x - center.x) + absi(here.y - center.y) <= reach


func _pick_shop_item(client) -> Dictionary:
	var wallet := int(client.view.get("wallet", -1))
	var shop_raw: Variant = client.view.get("shop", {})
	var stock := 0
	if typeof(shop_raw) == TYPE_DICTIONARY:
		stock = int((shop_raw as Dictionary).get("stock", 0))
	if stock <= 0:
		return {}
	var items_raw: Variant = shop_config.get("items", {})
	if typeof(items_raw) != TYPE_DICTIONARY:
		return {}
	var best: Dictionary = {}
	var best_price := -1
	for raw_id: Variant in (items_raw as Dictionary):
		var item_id := String(raw_id)
		var row: Variant = (items_raw as Dictionary)[raw_id]
		if typeof(row) != TYPE_DICTIONARY:
			continue
		var price := int((row as Dictionary).get("buy", -1))
		if price < 0 or price > wallet:
			continue
		if best.is_empty() or price < best_price:
			best = {"item": item_id, "buy": price}
			best_price = price
	return best


func _shop_trade(client_a, client_b) -> bool:
	if not await _walk_work_and_shop(client_a):
		return false
	client_a.submit_command("shop")
	if String(client_a.view.get("refused", "")) != "":
		_fail("shop check failed: shop command was refused: " + String(client_a.view.get("refused", "")))
		return false
	var shop_view: Variant = client_a.view.get("shop", {})
	if typeof(shop_view) != TYPE_DICTIONARY:
		_fail("shop check failed: the shop view is missing")
		return false
	var shop_text := String((shop_view as Dictionary).get("text", ""))
	if String(client_a.view.get("line", "")) != shop_text:
		_fail("shop check failed: the shop command line does not match the shop view text")
	if client_a.shop_panel_text().find("Wallet:") < 0:
		_fail("shop check failed: the client shop panel did not show the wallet line")
	var pick := _pick_shop_item(client_a)
	if pick.is_empty():
		_fail("shop check failed: no shop item is affordable with the placeholder wallet and stock")
		return false
	var item_id := String(pick.get("item", ""))
	var price := int(pick.get("buy", 0))
	if price <= 0:
		_fail("shop check failed: " + item_id + " buy price is " + str(price) + ", must be above zero")
		return false
	var currency := String(shop_config.get("currency_name", ""))
	var wallet_before := int(client_a.view.get("wallet", 0))
	var b_wallet_before := int(client_b.view.get("wallet", 0))
	var stock_before := int((client_a.view.get("shop", {}) as Dictionary).get("stock", 0))
	var b_count_before := _inventory_count(client_b, item_id)
	var a_count_before := _inventory_count(client_a, item_id)
	client_a.submit_command("buy " + item_id)
	if String(client_a.view.get("refused", "")) != "":
		_fail("shop check failed: buy " + item_id + " was refused: " + String(client_a.view.get("refused", "")))
		return false
	var expected_line := WorldShop.buy_line(item_id, price, currency)
	if String(client_a.view.get("line", "")) != expected_line:
		_fail("shop check failed: buy line is wrong: " + String(client_a.view.get("line", "")))
	if int(client_a.view.get("wallet", -1)) != wallet_before - price:
		_fail("shop check failed: buy did not take the buy price from the wallet")
	if _inventory_count(client_a, item_id) != a_count_before + 1:
		_fail("shop check failed: buy did not add the bought item to inventory")
	var stock_after := int((client_a.view.get("shop", {}) as Dictionary).get("stock", -1))
	if stock_after != stock_before - 1:
		_fail("shop check failed: buy did not lower the shop stock by one")
	_check_client_inventory(client_a)
	if int(client_b.view.get("wallet", -1)) != b_wallet_before:
		_fail("shop check failed: buying for A changed B wallet")
	if _inventory_count(client_b, item_id) != b_count_before:
		_fail("shop check failed: buying for A changed B inventory")
	return true


func _rest_to_full(client) -> bool:
	var view: Dictionary = client.view
	var health := int(view.get("health", 0))
	var full := int(view.get("health_max", 0))
	if full <= 0:
		_fail("rest check failed: health max is missing from the view")
		return false
	if health >= full:
		_fail("rest check failed: rest check needs a hurt character, but health is already full")
		return false
	client.submit_command("rest")
	view = client.view
	if String(view.get("refused", "")) != "":
		_fail("rest check failed: rest was refused: " + String(view.get("refused", "")))
		return false
	if not bool(view.get("resting", false)):
		_fail("rest check failed: rest did not start on the town rest tile")
		return false
	var gain := maxi(1, int(rest_config.get("health_per_tick", 1)))
	var step := maxf(0.05, float(rest_config.get("seconds_per_tick", 1.0)))
	var ticks := int(ceil(float(full - health) / float(gain)))
	var timeout_ms := maxi(15000, int(ticks * step * 1000.0) + 10000)
	var deadline := Time.get_ticks_msec() + timeout_ms
	while Time.get_ticks_msec() < deadline:
		view = client.view
		if int(view.get("health", 0)) >= full and not bool(view.get("resting", false)):
			if int(view.get("health", 0)) != full:
				_fail("rest check failed: rest healed above full health")
			return true
		await create_timer(STEP_POLL).timeout
	_fail(
		"rest check failed: rest did not reach full health in time: "
		+ str(int(client.view.get("health", 0)))
		+ " of "
		+ str(full)
	)
	return false


func _check_second_player_near(client_a, name_a: String, client_b, name_b: String) -> void:
	client_a.submit_command("who")
	client_b.submit_command("who")
	if not client_b.nearby_names.has(name_a) or not client_a.nearby_names.has(name_b):
		_fail("who does not list the other nearby player: A=" + str(client_a.nearby_names) + " B=" + str(client_b.nearby_names))
	if not _players_at_has(client_b, name_a) or not _players_at_has(client_a, name_b):
		_fail("players_at does not show both players on the same map")
	var panel: String = client_b.map_panel_text()
	if panel.find("Map: ") < 0 or panel.find("You are at ") < 0:
		_fail("the map panel does not show the map and tile: " + panel)


func _players_at_has(client, name: String) -> bool:
	var raw: Variant = client.view.get("players_at", [])
	if typeof(raw) != TYPE_ARRAY:
		return false
	for entry: Variant in raw:
		if typeof(entry) == TYPE_DICTIONARY and String((entry as Dictionary).get("name", "")) == name:
			return true
	return false


func _check_town_life_limits(client) -> bool:
	var life_raw: Variant = client.view.get("town_life", {})
	if typeof(life_raw) != TYPE_DICTIONARY:
		_fail("crowd limit check failed: town_life is missing from the town view")
		return false
	var life: Dictionary = life_raw
	var crowd := int(life.get("crowd_size", -1))
	var stock := int(life.get("shop_stock", -1))
	if crowd < 0 or crowd > WorldLife.MAX_CROWD:
		_fail("crowd limit check failed: town crowd size is outside the limit: " + str(crowd))
		return false
	if stock < 0 or stock > WorldLife.SHOP_MAX:
		_fail("shop check failed: shop stock is outside the limit: " + str(stock))
		return false
	return true


func _check_crowd_peak(client) -> bool:
	var life_raw: Variant = client.view.get("town_life", {})
	if typeof(life_raw) != TYPE_DICTIONARY:
		_fail("crowd limit check failed: town_life is missing at the peak hour")
		return false
	var life: Dictionary = life_raw
	if not bool(life.get("market_open", false)):
		_fail("crowd limit check failed: the town market is not open at the peak hour")
		return false
	var crowd := int(life.get("crowd_size", -1))
	if crowd != WorldLife.MAX_CROWD:
		_fail(
			"crowd limit check failed: town crowd at peak hour is "
			+ str(crowd)
			+ ", not the limit "
			+ str(WorldLife.MAX_CROWD)
		)
		return false
	return _check_town_life_limits(client)


func _pick_event() -> Dictionary:
	var preferred: Dictionary = {}
	for raw_event: Variant in events_list:
		if typeof(raw_event) != TYPE_DICTIONARY:
			continue
		var event: Dictionary = raw_event
		for raw_window: Variant in event.get("windows", []):
			if typeof(raw_window) != TYPE_DICTIONARY:
				continue
			var window: Dictionary = raw_window
			if String(window.get("type", "")) != "daily":
				continue
			if preferred.is_empty():
				preferred = event
			for raw_effect: Variant in event.get("effects", []):
				if typeof(raw_effect) == TYPE_DICTIONARY and String((raw_effect as Dictionary).get("kind", "")) == "market_extra_hours":
					return event
	if not preferred.is_empty():
		return preferred
	return {}


func _event_daily_window(event: Dictionary) -> Dictionary:
	for raw_window: Variant in event.get("windows", []):
		if typeof(raw_window) != TYPE_DICTIONARY:
			continue
		var window: Dictionary = raw_window
		if String(window.get("type", "")) == "daily":
			return window
	return {}


func _parse_hhmm(text: String) -> int:
	var parts := text.split(":")
	if parts.size() != 2 or not parts[0].is_valid_int() or not parts[1].is_valid_int():
		return -1
	var hour_value := int(parts[0])
	var minute_value := int(parts[1])
	if hour_value < 0 or hour_value > 23 or minute_value < 0 or minute_value > 59:
		return -1
	return hour_value * 60 + minute_value


func _event_start_minute(event: Dictionary) -> int:
	var window := _event_daily_window(event)
	return _parse_hhmm(String(window.get("start", "")))


func _event_minute_inside(event: Dictionary, start_minute: int) -> int:
	var window := _event_daily_window(event)
	var end_minute := _parse_hhmm(String(window.get("end", "")))
	if end_minute <= start_minute:
		return start_minute
	# Start at the window start to keep the whole window ahead of the restart.
	if end_minute - start_minute <= 1:
		return start_minute
	return start_minute


func _check_event_active(client, target_event: Dictionary) -> bool:
	var target_id := String(target_event.get("id", ""))
	var ev_raw: Variant = client.view.get("events", {})
	if typeof(ev_raw) != TYPE_DICTIONARY:
		_fail("event check failed: events field is missing from the view")
		return false
	var events: Dictionary = ev_raw
	var active_raw: Variant = events.get("active", [])
	if typeof(active_raw) != TYPE_ARRAY:
		_fail("event check failed: events.active is not an array")
		return false
	var found := false
	for raw_entry: Variant in active_raw:
		if typeof(raw_entry) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = raw_entry
		if String(entry.get("id", "")) != target_id:
			continue
		found = true
		if String(entry.get("name", "")) != String(target_event.get("name", "")):
			_fail("event check failed: active event name does not match events.json")
		if String(entry.get("description", "")) != String(target_event.get("description", "")):
			_fail("event check failed: active event description does not match events.json")
		if String(entry.get("kind", "")) != String(target_event.get("kind", "")):
			_fail("event check failed: active event kind does not match events.json")
		if JSON.stringify(entry.get("effects", [])) != JSON.stringify(target_event.get("effects", [])):
			_fail("event check failed: active event effects do not match events.json")
		var spans_raw: Variant = entry.get("spans", [])
		if typeof(spans_raw) != TYPE_ARRAY or (spans_raw as Array).is_empty():
			_fail("event check failed: active event has no span")
	if not found:
		_fail("event check failed: the scheduled event " + target_id + " is not active inside its window")
	if int(events.get("announce_before_minutes", -1)) != int(events_doc.get("announce_before_minutes", -1)):
		_fail("event check failed: events.announce_before_minutes does not match events.json")
	var next_raw: Variant = events.get("next", {})
	if typeof(next_raw) != TYPE_DICTIONARY or (next_raw as Dictionary).is_empty():
		_fail("event check failed: events.next is missing after clock setup")
	else:
		var next: Dictionary = next_raw
		var next_id := String(next.get("id", ""))
		if not _event_id_exists(next_id):
			_fail("event check failed: events.next names an unknown event: " + next_id)
		if not next.has("start_day") or not next.has("start_minute") or not next.has("starts_at"):
			_fail("event check failed: events.next is missing its start fields")
	return true


func _event_id_exists(event_id: String) -> bool:
	for raw_event: Variant in events_list:
		if typeof(raw_event) == TYPE_DICTIONARY and String((raw_event as Dictionary).get("id", "")) == event_id:
			return true
	return false


func _event_effect_visible(client, target_event: Dictionary) -> bool:
	for raw_effect: Variant in target_event.get("effects", []):
		if typeof(raw_effect) != TYPE_DICTIONARY:
			continue
		var effect: Dictionary = raw_effect
		if String(effect.get("kind", "")) != "market_extra_hours":
			continue
		var life_raw: Variant = client.view.get("town_life", {})
		if typeof(life_raw) != TYPE_DICTIONARY or not bool((life_raw as Dictionary).get("market_open", false)):
			_fail("event check failed: the market_extra_hours event effect is not visible in town_life")
			return false
	return true


func _active_signature(view: Dictionary) -> String:
	var ev_raw: Variant = view.get("events", {})
	if typeof(ev_raw) != TYPE_DICTIONARY:
		return ""
	var active_raw: Variant = (ev_raw as Dictionary).get("active", [])
	if typeof(active_raw) != TYPE_ARRAY:
		return ""
	var parts: Array = []
	for raw_entry: Variant in active_raw:
		if typeof(raw_entry) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = raw_entry
		parts.append(
			JSON.stringify(
				{
					"id": String(entry.get("id", "")),
					"name": String(entry.get("name", "")),
					"description": String(entry.get("description", "")),
					"kind": String(entry.get("kind", "")),
					"effects": entry.get("effects", []),
					"spans": entry.get("spans", []),
				}
			)
		)
	parts.sort()
	return "|".join(PackedStringArray(parts))


func _next_signature(view: Dictionary) -> String:
	var ev_raw: Variant = view.get("events", {})
	if typeof(ev_raw) != TYPE_DICTIONARY:
		return ""
	var next_raw: Variant = (ev_raw as Dictionary).get("next", {})
	if typeof(next_raw) != TYPE_DICTIONARY:
		return ""
	var next: Dictionary = next_raw
	return JSON.stringify(
		{
			"id": String(next.get("id", "")),
			"name": String(next.get("name", "")),
			"kind": String(next.get("kind", "")),
			"start_day": int(next.get("start_day", 0)),
			"start_minute": int(next.get("start_minute", -1)),
			"starts_at": String(next.get("starts_at", "")),
		}
	)


func _skills_signature(view: Dictionary) -> String:
	var skills_raw: Variant = view.get("skills", {})
	if typeof(skills_raw) != TYPE_DICTIONARY:
		return ""
	var rows: Variant = (skills_raw as Dictionary).get("rows", [])
	if typeof(rows) != TYPE_ARRAY:
		return ""
	var parts: Array = []
	for raw_row: Variant in rows:
		if typeof(raw_row) != TYPE_DICTIONARY:
			continue
		var row: Dictionary = raw_row
		parts.append(
			JSON.stringify(
				{
					"name": String(row.get("name", "")),
					"kind": String(row.get("kind", "")),
					"level": int(row.get("level", 0)),
					"to_next": int(row.get("to_next", 0)),
					"line": String(row.get("line", "")),
				}
			)
		)
	parts.sort()
	return "|".join(PackedStringArray(parts))


func _snapshot(client) -> Dictionary:
	return {
		"map": String(client.view.get("map", "")),
		"tile": _client_tile(client),
		"health": int(client.view.get("health", -1)),
		"wallet": int(client.view.get("wallet", -1)),
		"inventory": _inventory_list(client),
	}


func _inventory_list(client) -> Array:
	var out: Array = []
	var raw: Variant = client.view.get("inventory", [])
	if typeof(raw) == TYPE_ARRAY:
		for entry: Variant in raw:
			out.append(String(entry))
	out.sort()
	return out


func _check_restored(client, name: String, saved: Dictionary, _label: String, expected_map: String) -> void:
	var map_id := String(client.view.get("map", ""))
	if map_id != String(saved.get("map", "")):
		_fail(
			"persistence check failed: "
			+ name
			+ " map changed across restart: "
			+ map_id
			+ " not "
			+ String(saved.get("map", ""))
		)
	if map_id != expected_map:
		_fail("persistence check failed: " + name + " map is not the expected area after restart: " + map_id)
	_check_map_view(client, map_id)
	var tile := _client_tile(client)
	var saved_tile: Vector2i = saved.get("tile", Vector2i(-1, -1))
	if tile != saved_tile:
		_fail(
			"persistence check failed: "
			+ name
			+ " tile changed across restart: "
			+ _tile_text(tile)
			+ " not "
			+ _tile_text(saved_tile)
		)
	if int(client.view.get("health", -1)) != int(saved.get("health", -2)):
		_fail("persistence check failed: " + name + " health changed across restart")
	_check_client_inventory(client)


func _check_restored_near(client, entry: Dictionary, expected: String, who: String) -> void:
	var entry_id := _entry_id(entry)
	var label := String(entry.get("label", entry_id))
	var near := _near_entry(client, entry_id)
	if near.is_empty():
		_fail("persistence check failed: " + label + " (" + entry_id + ") is not nearby after restart for " + who)
		return
	var actual := String(near.get("state", ""))
	if actual != expected:
		_fail(
			"persistence check failed: "
			+ label
			+ " ("
			+ entry_id
			+ ") state after restart for "
			+ who
			+ " is "
			+ actual
			+ ", not "
			+ expected
		)
		return
	_check_near_state(client, entry, expected)


func _check_restored_inventory(client, saved: Dictionary, label: String) -> bool:
	if int(client.view.get("wallet", -1)) != int(saved.get("wallet", -2)):
		_fail("persistence check failed: player " + label + " wallet changed across restart")
	var now_inv := _inventory_list(client)
	var saved_inv: Array = saved.get("inventory", [])
	if now_inv != saved_inv:
		_fail(
			"persistence check failed: player "
			+ label
			+ " inventory changed across restart: "
			+ str(now_inv)
			+ " not "
			+ str(saved_inv)
		)
	return true


func _check_restored_work_row(client, before_row: Dictionary) -> void:
	if before_row.is_empty():
		return
	var skill_name := _work_skill_name()
	var now_row := _skill_row(client, skill_name)
	if JSON.stringify(now_row) != JSON.stringify(before_row):
		_fail("persistence check failed: the work skill row did not match the saved raised row after restart")


func _check_map_view(client, expected_map: String) -> void:
	var view: Dictionary = client.view
	if String(view.get("map", "")) != expected_map:
		_fail("view map is " + String(view.get("map", "")) + " not " + expected_map)
		return
	var expected_name := _area_name(expected_map)
	if String(view.get("map_name", "")) != expected_name:
		_fail("map_name is '" + String(view.get("map_name", "")) + "' not '" + expected_name + "'")
	var area: Dictionary = map_entries.get(expected_map, {})
	var expected_exits: Array = area.get("exits", [])
	var exits_raw: Variant = view.get("exits", null)
	if typeof(exits_raw) != TYPE_ARRAY:
		_fail("exits is missing from the view on " + expected_map)
		return
	var exits: Array = exits_raw
	if exits.size() != expected_exits.size():
		_fail("exits count is wrong on " + expected_map)
	var panel: String = client.map_panel_text()
	var map_line := "Map: " + expected_name + " (" + expected_map + ")."
	if panel.find(map_line) != 0:
		_fail("map panel does not start with the map name on " + expected_map + ": " + panel)
	var here := _client_tile(client)
	var pos_line := "You are at " + str(here.x) + ", " + str(here.y) + "."
	if panel.find(pos_line) < 0:
		_fail("map panel does not show the current tile on " + expected_map + ": " + panel)
	for raw_exit: Variant in expected_exits:
		if typeof(raw_exit) != TYPE_DICTIONARY:
			continue
		var expected_exit: Dictionary = raw_exit
		var to_id := String(expected_exit.get("to", ""))
		var to_name := _area_name(to_id)
		var ex := int(expected_exit.get("x", -1))
		var ey := int(expected_exit.get("y", -1))
		var matched := false
		for raw_view_exit: Variant in exits:
			if typeof(raw_view_exit) != TYPE_DICTIONARY:
				continue
			var view_exit: Dictionary = raw_view_exit
			if (
				String(view_exit.get("to", "")) == to_id
				and int(view_exit.get("x", -1)) == ex
				and int(view_exit.get("y", -1)) == ey
				and String(view_exit.get("to_name", "")) == to_name
			):
				matched = true
				break
		if not matched:
			_fail("view exits do not match areas.json on " + expected_map + " for " + to_id)
		var exit_panel := to_name + " at " + str(ex) + ", " + str(ey)
		if panel.find(exit_panel) < 0:
			_fail("map panel does not show exit " + exit_panel + " on " + expected_map + ": " + panel)
	var near_raw: Variant = view.get("interactives", null)
	if typeof(near_raw) != TYPE_ARRAY:
		_fail("interactives is missing from the view on " + expected_map)
		return
	for raw_near: Variant in near_raw:
		if typeof(raw_near) != TYPE_DICTIONARY:
			continue
		var near: Dictionary = raw_near
		var entry_id := String(near.get("id", ""))
		if not interactive_by_id.has(entry_id):
			_fail("view interactives has an unknown id: " + entry_id)
			continue
		var data: Dictionary = interactive_by_id[entry_id]
		if String(near.get("kind", "")) != String(data.get("kind", "")):
			_fail("nearby kind does not match interactives.json for " + entry_id)
		if String(near.get("map", "")) != expected_map:
			_fail("nearby map does not match the current map for " + entry_id)
		if int(near.get("x", -1)) != int(data.get("x", -1)) or int(near.get("y", -1)) != int(data.get("y", -1)):
			_fail("nearby tile does not match interactives.json for " + entry_id)
		if String(near.get("label", "")) != String(data.get("label", "")):
			_fail("nearby label does not match interactives.json for " + entry_id)
		if String(near.get("description", "")) != String(data.get("description", "")):
			_fail("nearby description does not match interactives.json for " + entry_id)
		var state := String(near.get("state", ""))
		if state.is_empty():
			_fail("nearby interactive has no state for " + entry_id)
		var label := String(near.get("label", ""))
		if not label.is_empty() and panel.find(label) < 0:
			_fail("map panel does not show nearby label " + label + " on " + expected_map)
	_check_events_field(client)


func _check_events_field(client) -> void:
	var ev_raw: Variant = client.view.get("events", null)
	if typeof(ev_raw) != TYPE_DICTIONARY:
		_fail("events field is missing from the view")
		return
	var events: Dictionary = ev_raw
	var active_raw: Variant = events.get("active", null)
	if typeof(active_raw) != TYPE_ARRAY:
		_fail("events.active is not an array")
		return
	if int(events.get("announce_before_minutes", -1)) != int(events_doc.get("announce_before_minutes", -2)):
		_fail("events.announce_before_minutes does not match events.json")
	for raw_entry: Variant in active_raw:
		if typeof(raw_entry) != TYPE_DICTIONARY:
			continue
		var active: Dictionary = raw_entry
		var event_id := String(active.get("id", ""))
		if not _event_id_exists(event_id):
			_fail("events.active has an unknown event id: " + event_id)
		var span_raw: Variant = active.get("spans", [])
		if typeof(span_raw) != TYPE_ARRAY or (span_raw as Array).is_empty():
			_fail("events.active entry has no active span: " + event_id)


func _remove(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	for folder: String in dir.get_directories():
		_remove(path.path_join(folder))
	for file: String in dir.get_files():
		DirAccess.remove_absolute(path.path_join(file))
	DirAccess.remove_absolute(path)
