extends SceneTree
# gdlint: disable=max-file-lines, max-returns, max-line-length
## Headless content coverage check.
##
## One real listening WorldScene runs on a temporary store. One scripted player
## is created through the real account path, enters town, and then moves with
## normal walk commands only: no teleport, no direct position or item writes.
## The server loop is called by hand so the run stays fast and every tick time
## is measured against the 50 ms budget. The harness only uses the existing
## test hooks for the server clock (`now_override`, `env.set_time`) and the
## deterministic creature fight seed (`rules.fixed_fight_seed`).
##
## The player enters every map by walking its exits, uses every interactive
## tile and every area/creature/shop/event/rest entry, meets and beats both
## creature kinds, checks both discoveries, and uses the work, bank and rest
## tiles. The check prints one COUNT line per content file, sorted UNREACHED
## and ORPHAN lines for gaps, tick and time measurements, and WORLD COVERAGE OK.
##
##   godot --headless --path game --script res://tests/world_coverage_check.gd

const WorldScene := preload("res://server/world.tscn")
const ClientScene := preload("res://server/client.tscn")
const MapLoader := preload("res://world/map.gd")
const PathFinder := preload("res://world/path.gd")
const WorldRules := preload("res://server/world_rules.gd")
const WorldRest := preload("res://server/world_rest.gd")
const WorldWork := preload("res://server/world_work.gd")
const WorldBank := preload("res://server/world_bank.gd")
const WorldLife := preload("res://server/world_life.gd")
const WorldGround := preload("res://server/world_ground.gd")
const WorldInteractives := preload("res://server/world_interactives.gd")
const CHAPTER := "res://chapters/chapter_01.json"
const AREAS_PATH := "res://world/areas.json"
const CREATURES_PATH := "res://world/creatures.json"
const EVENTS_PATH := "res://world/events.json"
const SHOP_PATH := "res://world/shop.json"
const INTERACTIVES_PATH := "res://world/interactives.json"
const REST_PATH := "res://world/rest.json"
const ITEMS_PATH := "res://rpg/items.json"
const MAPS_DIR := "res://world/maps"
const STEP_SECONDS := 0.15
const TICK_BUDGET_MS := 50.0
const TOTAL_BUDGET_MS := 60000
const ACCOUNT_TIMEOUT_MS := 15000
const MAX_WALK_TICKS := 800
const MAX_FIGHT_ROUNDS := 40
const PASSWORD := "correct horse battery"
const CHECK_NAME := "Coverage"
const CHECK_EMAIL := "coverage@example.com"
const CONTENT_FILES := [
	"areas.json",
	"creatures.json",
	"events.json",
	"interactives.json",
	"rest.json",
	"shop.json",
]

var failures: Array = []
var world = null
var client = null
var base := ""
var started_ms := 0
var tick_count := 0
var tick_total_ms := 0.0
var tick_max_ms := 0.0
var area_entries: Dictionary = {}
var area_order: Array = []
var maps: Dictionary = {}
var interactives: Array = []
var interactive_by_id: Dictionary = {}
var events_list: Array = []
var creature_kind_ids: Array = []
var shop_item_ids: Array = []
var rest_config: Dictionary = {}
var spawns: Array = []
var exits: Array = []
var totals: Dictionary = {}
var covered: Dictionary = {}
var orphans: Dictionary = {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	started_ms = Time.get_ticks_msec()
	base = "user://world_coverage_" + str(Time.get_ticks_usec())
	_load_data()
	_prepare_coverage()
	_collect_orphans()
	if not failures.is_empty():
		await _cleanup()
		_finalize()
		return
	world = await _start_server(base + "/store")
	if world == null:
		await _cleanup()
		_finalize()
		return
	if not await _login():
		await _cleanup()
		_finalize()
		return
	world.set_process(false)
	world._step_time = 0.0
	world.now_override = 1000.0
	world.rules.fixed_fight_seed = -1
	await _drive_world()
	var elapsed := Time.get_ticks_msec() - started_ms
	var avg := tick_total_ms / float(maxi(tick_count, 1))
	if tick_max_ms > TICK_BUDGET_MS:
		_fail("server tick max " + "%.3f" % tick_max_ms + " ms is over the 50 ms budget")
	if elapsed >= TOTAL_BUDGET_MS:
		_fail("world coverage took " + str(elapsed) + " ms, over the 60 s budget")
	print(
		(
			"WORLD COVERAGE TICK ticks="
			+ str(tick_count)
			+ " avg_ms="
			+ "%.3f" % avg
			+ " max_ms="
			+ "%.3f" % tick_max_ms
			+ " budget_ms="
			+ "%.1f" % TICK_BUDGET_MS
		)
	)
	print("WORLD COVERAGE TIME total_ms=" + str(elapsed) + " budget_ms=" + str(TOTAL_BUDGET_MS))
	await _cleanup()
	_finalize()


func _finalize() -> void:
	var total_covered := 0
	var total_entries := 0
	var unreached: Array = []
	var orphan_lines: Array = []
	for file_name: String in CONTENT_FILES:
		var total: int = (totals.get(file_name, []) as Array).size()
		var count: int = (covered.get(file_name, {}) as Dictionary).size()
		total_entries += total
		total_covered += count
		print("COUNT " + file_name + " " + str(count) + "/" + str(total))
		for raw_id: Variant in totals.get(file_name, []):
			var id := String(raw_id)
			if (covered.get(file_name, {}) as Dictionary).has(id):
				continue
			if (orphans.get(file_name, {}) as Dictionary).has(id):
				continue
			unreached.append({"file": file_name, "id": id, "tile": _gap_tile(file_name, id)})
		for raw_id: Variant in orphans.get(file_name, {}):
			orphan_lines.append({"file": file_name, "id": String(raw_id)})
	unreached.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			if String(a["file"]) != String(b["file"]):
				return String(a["file"]) < String(b["file"])
			return String(a["id"]) < String(b["id"])
	)
	orphan_lines.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			if String(a["file"]) != String(b["file"]):
				return String(a["file"]) < String(b["file"])
			return String(a["id"]) < String(b["id"])
	)
	for entry: Dictionary in unreached:
		print(
			(
				"UNREACHED "
				+ String(entry["file"])
				+ " "
				+ String(entry["id"])
				+ " "
				+ String(entry["tile"])
			)
		)
	for entry: Dictionary in orphan_lines:
		print("ORPHAN " + String(entry["file"]) + " " + String(entry["id"]))
	if not failures.is_empty():
		for line: String in failures:
			printerr("WORLD COVERAGE FAIL: " + line)
	if unreached.is_empty() and orphan_lines.is_empty() and failures.is_empty():
		print("WORLD COVERAGE OK")
		quit(0)
		return
	print(
		(
			"WORLD COVERAGE FAIL covered="
			+ str(total_covered)
			+ "/"
			+ str(total_entries)
			+ " unreached="
			+ str(unreached.size())
			+ " orphans="
			+ str(orphan_lines.size())
			+ " failures="
			+ str(failures.size())
		)
	)
	quit(1)


func _fail(line: String) -> void:
	if not failures.has(line):
		failures.append(line)


func _cleanup() -> void:
	if client != null and is_instance_valid(client):
		client.queue_free()
	client = null
	if world != null and is_instance_valid(world):
		world.queue_free()
	world = null
	await process_frame
	await process_frame
	_remove(base)


func _remove(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	for folder: String in dir.get_directories():
		_remove(path.path_join(folder))
	for file_name: String in dir.get_files():
		DirAccess.remove_absolute(path.path_join(file_name))
	DirAccess.remove_absolute(path)


func _read_json(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		_fail("JSON file is missing or not an object: " + path)
		return {}
	return parsed


func _load_data() -> void:
	var areas_doc := _read_json(AREAS_PATH)
	for raw: Variant in areas_doc.get("areas", []):
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = raw
		var id := String(entry.get("id", ""))
		if id.is_empty():
			continue
		area_entries[id] = entry
		area_order.append(id)
		var map = MapLoader.new()
		var map_path := String(entry.get("file", ""))
		if map_path.is_empty() or not map.load_file(map_path):
			_fail("area " + id + " has no readable map at " + map_path)
			continue
		for raw_error: Variant in map.errors:
			_fail("map " + id + ": " + String(raw_error))
		maps[id] = map
		for raw_spawn: Variant in entry.get("creature_spawns", []):
			if typeof(raw_spawn) != TYPE_DICTIONARY:
				continue
			var spawn: Dictionary = raw_spawn
			(
				spawns
				. append(
					{
						"map": id,
						"kind": String(spawn.get("kind", "")),
						"x": int(spawn.get("x", -1)),
						"y": int(spawn.get("y", -1)),
						"covered": false,
					}
				)
			)
		for raw_exit: Variant in entry.get("exits", []):
			if typeof(raw_exit) != TYPE_DICTIONARY:
				continue
			var exit: Dictionary = raw_exit
			(
				exits
				. append(
					{
						"from": id,
						"to": String(exit.get("to", "")),
						"x": int(exit.get("x", -1)),
						"y": int(exit.get("y", -1)),
						"covered": false,
					}
				)
			)
	# Every map text file must belong to an area entry; an extra file is a gap.
	var dir := DirAccess.open(MAPS_DIR)
	if dir == null:
		_fail("map directory is missing: " + MAPS_DIR)
	else:
		for file_name: String in dir.get_files():
			if not file_name.ends_with(".txt"):
				continue
			var map_id := file_name.trim_suffix(".txt")
			if not area_entries.has(map_id):
				_fail("map file " + file_name + " has no area entry in areas.json")
	var creatures_doc := _read_json(CREATURES_PATH)
	for raw: Variant in creatures_doc.get("creatures", []):
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var id := String((raw as Dictionary).get("id", ""))
		if not id.is_empty():
			creature_kind_ids.append(id)
	var events_doc := _read_json(EVENTS_PATH)
	for raw: Variant in events_doc.get("events", []):
		if typeof(raw) == TYPE_DICTIONARY:
			events_list.append(raw)
	var interactives_doc := _read_json(INTERACTIVES_PATH)
	for raw: Variant in interactives_doc.get("interactives", []):
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = raw
		interactives.append(entry)
		var id := String(entry.get("id", ""))
		if not id.is_empty():
			interactive_by_id[id] = entry
	var shop_doc := _read_json(SHOP_PATH)
	var items_config: Dictionary = shop_doc.get("items", {})
	var ids: Array = []
	for raw_key: Variant in items_config:
		ids.append(String(raw_key))
	ids.sort()
	shop_item_ids = ids
	rest_config = _read_json(REST_PATH)
	var item_defs := _read_json(ITEMS_PATH)
	var known_items: Dictionary = {}
	for raw_item: Variant in item_defs.get("items", []):
		if typeof(raw_item) == TYPE_DICTIONARY:
			known_items[String((raw_item as Dictionary).get("id", ""))] = true
	if known_items.is_empty():
		_fail("item definitions are missing or invalid")
	for raw_id: Variant in shop_item_ids:
		if not known_items.has(String(raw_id)):
			_fail("shop item has no item definition: " + String(raw_id))
	if _area("town").is_empty():
		_fail("town is missing from areas.json")
	if rest_config.is_empty():
		_fail("rest.json is missing or empty")


func _area(id: String) -> Dictionary:
	return area_entries.get(id, {})


func _prepare_coverage() -> void:
	totals["areas.json"] = area_order.duplicate()
	totals["creatures.json"] = creature_kind_ids.duplicate()
	var event_ids: Array = []
	for raw: Variant in events_list:
		event_ids.append(String((raw as Dictionary).get("id", "")))
	totals["events.json"] = event_ids
	var interactive_ids: Array = []
	for raw: Variant in interactives:
		interactive_ids.append(String((raw as Dictionary).get("id", "")))
	totals["interactives.json"] = interactive_ids
	totals["rest.json"] = ["rest"]
	totals["shop.json"] = shop_item_ids.duplicate()
	for file_name: String in CONTENT_FILES:
		covered[file_name] = {}
		orphans[file_name] = {}


func _walkable(map_id: String, x: int, y: int) -> bool:
	var map = maps.get(map_id, null)
	return map != null and map.walkable(x, y)


func _collect_orphans() -> void:
	for id: String in area_order:
		var entry: Dictionary = area_entries[id]
		if not maps.has(id):
			orphans["areas.json"][id] = true
			continue
		var map = maps[id]
		if map.width <= 0 or map.height <= 0:
			orphans["areas.json"][id] = true
		if map.mark.x >= 0 and not map.walkable(map.mark.x, map.mark.y):
			orphans["areas.json"][id] = true
		for raw_exit: Variant in entry.get("exits", []):
			if typeof(raw_exit) != TYPE_DICTIONARY:
				continue
			var exit: Dictionary = raw_exit
			if not map.walkable(int(exit.get("x", -1)), int(exit.get("y", -1))):
				orphans["areas.json"][id] = true
		for raw_spawn: Variant in entry.get("creature_spawns", []):
			if typeof(raw_spawn) != TYPE_DICTIONARY:
				continue
			var spawn: Dictionary = raw_spawn
			if not map.walkable(int(spawn.get("x", -1)), int(spawn.get("y", -1))):
				orphans["areas.json"][id] = true
	for kind: String in creature_kind_ids:
		var has_tile := false
		for raw_spawn: Variant in spawns:
			var spawn: Dictionary = raw_spawn
			if (
				String(spawn.get("kind", "")) == kind
				and _walkable(
					String(spawn.get("map", "")), int(spawn.get("x", -1)), int(spawn.get("y", -1))
				)
			):
				has_tile = true
				break
		if not has_tile:
			orphans["creatures.json"][kind] = true
	for raw: Variant in interactives:
		var entry: Dictionary = raw
		var id := String(entry.get("id", ""))
		var map_id := String(entry.get("map", ""))
		if not _walkable(map_id, int(entry.get("x", -1)), int(entry.get("y", -1))):
			orphans["interactives.json"][id] = true
	for raw: Variant in events_list:
		var event: Dictionary = raw
		var id := String(event.get("id", ""))
		for raw_effect: Variant in event.get("effects", []):
			if typeof(raw_effect) != TYPE_DICTIONARY:
				continue
			var effect: Dictionary = raw_effect
			var kind := String(effect.get("kind", ""))
			if kind == "extra_creature_spawn":
				if not _walkable("wild", int(effect.get("x", -1)), int(effect.get("y", -1))):
					orphans["events.json"][id] = true
				var spawn_kind := String(effect.get("creature_kind", ""))
				if not creature_kind_ids.has(spawn_kind):
					orphans["events.json"][id] = true
			elif kind == "gather_node":
				var place_id := String(event.get("place", "town"))
				if not _walkable(place_id, int(effect.get("x", -1)), int(effect.get("y", -1))):
					orphans["events.json"][id] = true
	if not _walkable("town", WorldRest.REST_TILE.x, WorldRest.REST_TILE.y):
		orphans["rest.json"]["rest"] = true
	if not _walkable("town", WorldWork.WORK_TILE.x, WorldWork.WORK_TILE.y):
		_fail("town work tile is not walkable")
	if not _walkable("town", WorldBank.BANK_TILE.x, WorldBank.BANK_TILE.y):
		_fail("town bank tile is not walkable")
	if not _walkable("town", WorldLife.SHOP_TILE.x, WorldLife.SHOP_TILE.y):
		for item_id: String in shop_item_ids:
			orphans["shop.json"][item_id] = true


func _gap_tile(file_name: String, id: String) -> String:
	if file_name == "events.json":
		for raw: Variant in events_list:
			var event: Dictionary = raw
			if String(event.get("id", "")) != id:
				continue
			for raw_effect: Variant in event.get("effects", []):
				if typeof(raw_effect) != TYPE_DICTIONARY:
					continue
				var effect: Dictionary = raw_effect
				if effect.has("x") and effect.has("y"):
					return str(int(effect.get("x", 0))) + "," + str(int(effect.get("y", 0)))
	if file_name == "interactives.json" and interactive_by_id.has(id):
		var entry: Dictionary = interactive_by_id[id]
		return str(int(entry.get("x", 0))) + "," + str(int(entry.get("y", 0)))
	if file_name == "creatures.json":
		for raw: Variant in spawns:
			var spawn: Dictionary = raw
			if String(spawn.get("kind", "")) == id:
				return str(int(spawn.get("x", 0))) + "," + str(int(spawn.get("y", 0)))
	if file_name == "areas.json" and area_entries.has(id):
		var entry: Dictionary = area_entries[id]
		for raw: Variant in entry.get("exits", []):
			if typeof(raw) == TYPE_DICTIONARY:
				var exit: Dictionary = raw
				return str(int(exit.get("x", 0))) + "," + str(int(exit.get("y", 0)))
		return "0,0"
	if file_name == "rest.json":
		return str(WorldRest.REST_TILE.x) + "," + str(WorldRest.REST_TILE.y)
	if file_name == "shop.json":
		return str(WorldLife.SHOP_TILE.x) + "," + str(WorldLife.SHOP_TILE.y)
	return "0,0"


func _cover(file_name: String, id: String) -> void:
	if covered.has(file_name):
		(covered[file_name] as Dictionary)[id] = true


func _mark_map(map_id: String) -> void:
	if area_entries.has(map_id):
		_cover("areas.json", map_id)


func _mark_exit(from_map: String, to_map: String) -> void:
	for raw: Variant in exits:
		var exit: Dictionary = raw
		if String(exit.get("from", "")) == from_map and String(exit.get("to", "")) == to_map:
			exit["covered"] = true
			return


func _mark_spawn(map_id: String, kind: String, tile: Vector2i) -> void:
	for raw: Variant in spawns:
		var spawn: Dictionary = raw
		if (
			String(spawn.get("map", "")) == map_id
			and String(spawn.get("kind", "")) == kind
			and int(spawn.get("x", -1)) == tile.x
			and int(spawn.get("y", -1)) == tile.y
		):
			spawn["covered"] = true
			return


func _start_server(path: String):
	for attempt: int in 6:
		var port := 20000 + int((Time.get_ticks_usec() / 13 + attempt * 7919) % 20000)
		var candidate = WorldScene.instantiate()
		candidate.listen = true
		candidate.port = port
		candidate.chapter_path = CHAPTER
		candidate.data_path = path
		root.add_child(candidate)
		await process_frame
		if candidate.rules != null and candidate.multiplayer.has_multiplayer_peer():
			return candidate
		if candidate.rules != null:
			for raw_error: Variant in candidate.rules.errors:
				_fail("server: " + String(raw_error))
		candidate.queue_free()
		await process_frame
	_fail("the real server did not start on a free port")
	return null


func _make_client() -> void:
	client = ClientScene.instantiate()
	client.address = ""
	root.add_child(client)
	world.peer_addresses[1] = "127.0.0.1"
	client.link = func(message: Dictionary) -> void: world.request(1, message)
	world.login_links[1] = func(result: Dictionary) -> void: _scripted_login(result)
	world.handshake_links[1] = func(_state: Dictionary) -> void: pass
	world._on_peer_connected(1)


func _scripted_login(result: Dictionary) -> void:
	if client == null:
		return
	client.login_result = result
	var chars: Variant = result.get("characters", null)
	if typeof(chars) == TYPE_ARRAY:
		client.characters = chars
	var view_raw: Variant = result.get("view", null)
	if typeof(view_raw) == TYPE_DICTIONARY and not (view_raw as Dictionary).is_empty():
		client.view = view_raw
		client.seq = maxi(client.seq, int((view_raw as Dictionary).get("seq", 0)))


func _account_call(action: String, payload: Dictionary) -> Dictionary:
	client.login_result = {}
	client.send(action, payload)
	var deadline := Time.get_ticks_msec() + ACCOUNT_TIMEOUT_MS
	while client.login_result.is_empty() and Time.get_ticks_msec() < deadline:
		await create_timer(0.02).timeout
	if client.login_result.is_empty():
		_fail("the server did not answer account action " + action)
		return {}
	return client.login_result


func _id_of(name: String) -> String:
	for raw: Variant in client.characters:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = raw
		if String(entry.get("name", "")) == name:
			return String(entry.get("id", ""))
	return ""


func _login() -> bool:
	_make_client()
	world.links[CHECK_NAME] = func(view: Dictionary) -> void:
		if client != null:
			client.view = view
			client.seq = maxi(client.seq, int(view.get("seq", 0)))
	world.now_override = 1000.0
	var made: Dictionary = await _account_call(
		"create_account", {"email": CHECK_EMAIL, "password": PASSWORD}
	)
	if not bool(made.get("ok", false)):
		_fail("account was not made: " + String(made.get("line", "")))
		return false
	var created: Dictionary = await _account_call("create_character", {"name": CHECK_NAME})
	if not bool(created.get("ok", false)):
		_fail("character was not made: " + String(created.get("line", "")))
		return false
	var id := _id_of(CHECK_NAME)
	if id.is_empty():
		_fail("the new character is missing from the account list")
		return false
	var entered: Dictionary = await _account_call("enter", {"character": id})
	if not bool(entered.get("ok", false)):
		_fail("enter failed: " + String(entered.get("line", "")))
		return false
	if client.view.is_empty():
		_fail("the client did not receive a view after enter")
		return false
	return true


func _view() -> Dictionary:
	return client.view if client != null else {}


func _map_of_view() -> String:
	return String(_view().get("map", ""))


func _tile_of_view() -> Vector2i:
	var you: Variant = _view().get("you", {})
	if typeof(you) != TYPE_DICTIONARY:
		return Vector2i(-1, -1)
	var data: Dictionary = you
	return Vector2i(int(data.get("x", -1)), int(data.get("y", -1)))


func _health() -> int:
	return int(_view().get("health", 0))


func _health_max() -> int:
	return int(_view().get("health_max", 0))


func _command(action: String, payload: Dictionary = {}) -> Dictionary:
	world.now_override += 0.1
	client.send(action, payload)
	var view := _view()
	return {
		"refused": String(view.get("refused", "")),
		"line": String(view.get("line", "")),
		"view": view,
	}


func _tick(delta: float = STEP_SECONDS) -> void:
	var before := Time.get_ticks_usec()
	world._process(delta)
	var took := float(Time.get_ticks_usec() - before) / 1000.0
	tick_count += 1
	tick_total_ms += took
	tick_max_ms = maxf(tick_max_ms, took)
	world.now_override += delta
	_mark_map(_map_of_view())


func _wait_server_seconds(seconds: float) -> void:
	world.now_override += seconds


func _is_exit_tile(map_id: String, tile: Vector2i) -> bool:
	for raw: Variant in exits:
		var exit: Dictionary = raw
		if (
			String(exit.get("from", "")) == map_id
			and int(exit.get("x", -1)) == tile.x
			and int(exit.get("y", -1)) == tile.y
		):
			return true
	return false


func _route_crosses_exit(map_id: String, route: Array) -> bool:
	for raw: Variant in route:
		if typeof(raw) == TYPE_VECTOR2I and _is_exit_tile(map_id, raw):
			return true
	return false


func _route_hits_other_exit(map_id: String, route: Array, final_tile: Vector2i) -> bool:
	for i: int in route.size():
		var raw: Variant = route[i]
		if typeof(raw) != TYPE_VECTOR2I:
			continue
		var tile: Vector2i = raw
		if _is_exit_tile(map_id, tile) and (i != route.size() - 1 or tile != final_tile):
			return true
	return false


func _walk_to(target: Vector2i) -> bool:
	var map_id := _map_of_view()
	if String(_view().get("map", "")) != map_id:
		_fail("player has no map")
		return false
	if _tile_of_view() == target:
		return true
	if not _walkable(map_id, target.x, target.y):
		_fail("walk target is not walkable on " + map_id + ": " + _tile_text(target))
		return false
	if _is_exit_tile(map_id, target):
		_fail("normal walk target is an exit tile on " + map_id + ": " + _tile_text(target))
		return false
	var map = maps[map_id]
	var route: Array = PathFinder.find(map, _tile_of_view(), target)
	if route.is_empty():
		_fail("no walk route on " + map_id + " to " + _tile_text(target))
		return false
	if _route_crosses_exit(map_id, route):
		_fail("walk route on " + map_id + " to " + _tile_text(target) + " crosses an exit")
		return false
	var answer := _command("walk", {"to": {"x": target.x, "y": target.y}})
	if not String(answer["refused"]).is_empty():
		_fail(
			(
				"walk refused on "
				+ map_id
				+ " to "
				+ _tile_text(target)
				+ ": "
				+ String(answer["refused"])
			)
		)
		return false
	var retries := 0
	for _step: int in MAX_WALK_TICKS:
		if _map_of_view() != map_id:
			_fail("walk on " + map_id + " left to " + _map_of_view())
			return false
		if _tile_of_view() == target and (_view().get("path", []) as Array).is_empty():
			return true
		var line := String(_view().get("line", ""))
		if line == WorldRules.EXIT_BLOCKED_LINE:
			_fail("walk on " + map_id + " was blocked as an exit")
			return false
		if line == "that tile is blocked" and (_view().get("path", []) as Array).is_empty() and retries < 8:
			retries += 1
			var retry := _command("walk", {"to": {"x": target.x, "y": target.y}})
			if not String(retry["refused"]).is_empty():
				_fail(
					(
						"walk refused on "
						+ map_id
						+ " to "
						+ _tile_text(target)
						+ ": "
						+ String(retry["refused"])
					)
				)
				return false
			continue
		_tick()
	_fail(
		(
			"walk timed out on "
			+ map_id
			+ " to "
			+ _tile_text(target)
			+ " at "
			+ _tile_text(_tile_of_view())
		)
	)
	return false


func _people_tiles() -> Dictionary:
	var out: Dictionary = {}
	for raw: Variant in _view().get("townspeople", []):
		if typeof(raw) == TYPE_DICTIONARY:
			var p: Dictionary = raw
			out[Vector2i(int(p.get("x", -1)), int(p.get("y", -1)))] = true
	return out


func _interactive_reach_tile(map_id: String, center: Vector2i) -> Vector2i:
	var map = maps[map_id]
	var here := _tile_of_view()
	var people_tiles := _people_tiles()
	var best := Vector2i(-1, -1)
	var best_score := 1 << 30
	for y: int in map.height:
		for x: int in map.width:
			var tile := Vector2i(x, y)
			if not map.walkable(x, y) or _is_exit_tile(map_id, tile):
				continue
			if tile == center or people_tiles.has(tile):
				continue
			if (
				map_id == "town"
				and absi(tile.x - WorldBank.BANK_TILE.x) + absi(tile.y - WorldBank.BANK_TILE.y) <= WorldBank.BANK_DISTANCE
			):
				continue
			var distance := absi(tile.x - center.x) + absi(tile.y - center.y)
			if distance <= 0 or distance > WorldInteractives.INTERACTIVE_DISTANCE:
				continue
			var route: Array = PathFinder.find(map, here, tile)
			if route.is_empty() or _route_crosses_exit(map_id, route):
				continue
			var score := route.size() * 2 + distance
			if score < best_score:
				best_score = score
				best = tile
	return best


func _step_off_exit(map_id: String, toward: Vector2i = Vector2i(-1, -1)) -> bool:
	if not _is_exit_tile(map_id, _tile_of_view()):
		return true
	var map = maps[map_id]
	var best := Vector2i(-1, -1)
	var best_size := 1 << 30
	for y: int in map.height:
		for x: int in map.width:
			var tile := Vector2i(x, y)
			if not map.walkable(x, y) or _is_exit_tile(map_id, tile):
				continue
			var route: Array = PathFinder.find(map, _tile_of_view(), tile)
			if route.is_empty() or _route_crosses_exit(map_id, route):
				continue
			if toward.x >= 0:
				var next_route: Array = PathFinder.find(map, tile, toward)
				if next_route.is_empty() or _route_hits_other_exit(map_id, next_route, toward):
					continue
			if route.size() < best_size:
				best_size = route.size()
				best = tile
	if best.x < 0:
		_fail("no non-exit tile to step onto from exit on " + map_id)
		return false
	return _walk_to(best)


func _travel(from_map: String, to_map: String) -> bool:
	if _map_of_view() != from_map:
		_fail("travel " + from_map + "->" + to_map + " started on " + _map_of_view())
		return false
	var exit_tile := Vector2i(-1, -1)
	for raw: Variant in exits:
		var exit: Dictionary = raw
		if String(exit.get("from", "")) == from_map and String(exit.get("to", "")) == to_map:
			exit_tile = Vector2i(int(exit.get("x", -1)), int(exit.get("y", -1)))
			break
	if exit_tile.x < 0:
		_fail("no exit in areas.json from " + from_map + " to " + to_map)
		return false
	for _attempt: int in 20:
		if _map_of_view() != from_map:
			break
		if _is_exit_tile(from_map, _tile_of_view()):
			if not _step_off_exit(from_map, exit_tile):
				return false
		var map = maps[from_map]
		var route: Array = PathFinder.find(map, _tile_of_view(), exit_tile)
		if route.is_empty():
			_fail("no route to exit " + _tile_text(exit_tile) + " on " + from_map)
			return false
		if _route_hits_other_exit(from_map, route, exit_tile):
			_fail("route to exit " + from_map + "->" + to_map + " crosses another exit")
			return false
		var answer := _command("walk", {"to": {"x": exit_tile.x, "y": exit_tile.y}})
		if not String(answer["refused"]).is_empty():
			_fail(
				"exit walk refused " + from_map + "->" + to_map + ": " + String(answer["refused"])
			)
			return false
		for _step: int in MAX_WALK_TICKS:
			_tick()
			if _map_of_view() == to_map:
				_mark_map(to_map)
				_mark_exit(from_map, to_map)
				return true
			if _map_of_view() != from_map:
				_fail("travel " + from_map + "->" + to_map + " went to " + _map_of_view())
				return false
			if String(_view().get("line", "")) == WorldRules.EXIT_BLOCKED_LINE:
				break
		# The return tile may be busy. Wait on the server clock and try again.
		for _wait: int in 4:
			_tick()
	_fail("travel " + from_map + "->" + to_map + " did not complete")
	return false


func _clock_to(day: int, minute: int) -> void:
	world.rules.env.set_time(day, minute)
	world.rules.life.advance(0)
	_tick()


func _active_event_ids() -> Array:
	var out: Array = []
	var events: Variant = _view().get("events", {})
	if typeof(events) != TYPE_DICTIONARY:
		return out
	for raw: Variant in (events as Dictionary).get("active", []):
		if typeof(raw) == TYPE_DICTIONARY:
			out.append(String((raw as Dictionary).get("id", "")))
	return out


func _has_active_event(id: String) -> bool:
	return _active_event_ids().has(id)


func _use_interactive(id: String) -> bool:
	if not interactive_by_id.has(id):
		_fail("unknown interactive " + id)
		return false
	var entry: Dictionary = interactive_by_id[id]
	var map_id := String(entry.get("map", ""))
	var tile := Vector2i(int(entry.get("x", -1)), int(entry.get("y", -1)))
	if _map_of_view() != map_id:
		_fail("interactive " + id + " needs map " + map_id + ", player on " + _map_of_view())
		return false
	var here := _tile_of_view()
	if absi(here.x - tile.x) + absi(here.y - tile.y) > WorldInteractives.INTERACTIVE_DISTANCE:
		var reach_tile := _interactive_reach_tile(map_id, tile)
		if reach_tile.x < 0:
			_fail("no reach tile for interactive " + id + " on " + map_id)
			return false
		if not _walk_to(reach_tile):
			return false
	var effect: Dictionary = entry.get("effect", {})
	var kind := String(effect.get("kind", ""))
	var before_health := _health()
	var before_inventory: Array = _string_list(_view().get("inventory", []))
	var answer := _command("use", {"id": id})
	if not String(answer["refused"]).is_empty():
		_fail("interactive " + id + " refused: " + String(answer["refused"]))
		return false
	var line := String(answer["line"])
	if line.is_empty():
		_fail("interactive " + id + " gave no line")
		return false
	if kind == "read_text":
		if line != String(entry.get("description", "")):
			_fail("interactive " + id + " did not read its description")
			return false
	elif kind in ["open_close", "open", "close"]:
		if not (line.begins_with("you open the ") or line.begins_with("you close the ")):
			_fail("interactive " + id + " did not change open state: " + line)
			return false
	elif kind == "take_once":
		var item_id := String(effect.get("item", ""))
		var after_inventory: Array = _string_list(_view().get("inventory", []))
		if after_inventory.size() <= before_inventory.size() or not after_inventory.has(item_id):
			_fail("interactive " + id + " did not add " + item_id)
			return false
		if line != WorldGround.take_line(item_id, maxi(1, int(effect.get("count", 1)))):
			_fail("interactive " + id + " gave the wrong take line: " + line)
			return false
	elif kind == "rest_bonus":
		if _health() <= before_health:
			_fail(
				(
					"interactive "
					+ id
					+ " did not heal the player (health "
					+ str(before_health)
					+ " -> "
					+ str(_health())
					+ ")"
				)
			)
			return false
		if not line.begins_with("you rest: health +"):
			_fail("interactive " + id + " gave the wrong rest line: " + line)
			return false
	elif kind == "light":
		if not line.begins_with("you light the "):
			_fail("interactive " + id + " did not light: " + line)
			return false
	_cover("interactives.json", id)
	return true


func _string_list(raw: Variant) -> Array:
	var out: Array = []
	if typeof(raw) != TYPE_ARRAY:
		return out
	for entry: Variant in raw:
		out.append(String(entry))
	return out


func _inventory_count(item_id: String) -> int:
	var count := 0
	for entry: Variant in _string_list(_view().get("inventory", [])):
		if String(entry) == item_id:
			count += 1
	return count


func _start_creature_fight(kind_id: String) -> Dictionary:
	var answer := _command("fight_creature", {})
	if not String(answer["refused"]).is_empty():
		_fail("fight_creature for " + kind_id + " refused: " + String(answer["refused"]))
		return {}
	var fight: Variant = _view().get("fight", {})
	if typeof(fight) != TYPE_DICTIONARY:
		_fail("fight_creature for " + kind_id + " gave no fight")
		return {}
	var state: Dictionary = fight
	if String(state.get("mode", "")) != "creature":
		_fail("fight_creature for " + kind_id + " did not start a creature fight")
		return {}
	var creature: Variant = state.get("creature", {})
	if typeof(creature) != TYPE_DICTIONARY:
		_fail("fight_creature for " + kind_id + " gave no creature")
		return {}
	var found_kind := String((creature as Dictionary).get("id", ""))
	if found_kind != kind_id:
		_fail(
			(
				"expected creature "
				+ kind_id
				+ " at "
				+ _tile_text(_tile_of_view())
				+ ", got "
				+ found_kind
			)
		)
		return {}
	_cover("creatures.json", kind_id)
	return state


func _leave_fight() -> void:
	var answer := _command("fight_close", {})
	if not String(answer["refused"]).is_empty():
		_fail("fight_close refused: " + String(answer["refused"]))
		return
	if not (_view().get("fight", {}) as Dictionary).is_empty():
		_fail("fight_close left a fight open")


func _fight_move_choose(intent: String, fallback: String) -> String:
	match intent:
		"press":
			return "table:m3"
		"hold":
			return "table:m1"
		"give_ground":
			return "table:m2"
	return "table:" + fallback


func _win_creature_fight(kind_id: String, seed_value: int, fallback: String) -> bool:
	world.rules.fixed_fight_seed = seed_value
	var state := _start_creature_fight(kind_id)
	if state.is_empty():
		world.rules.fixed_fight_seed = -1
		return false
	var finished := false
	for _round: int in MAX_FIGHT_ROUNDS:
		var fight: Variant = _view().get("fight", {})
		if typeof(fight) != TYPE_DICTIONARY:
			_fail("fight state vanished during " + kind_id)
			break
		state = fight
		if bool(state.get("finished", false)):
			finished = true
			break
		var creature: Variant = state.get("creature", {})
		var intent := ""
		if typeof(creature) == TYPE_DICTIONARY:
			intent = String((creature as Dictionary).get("intent", ""))
		var pick := _fight_move_choose(intent, fallback)
		var answer := _command("fight_move", {"id": pick})
		if not String(answer["refused"]).is_empty():
			_fail("fight_move for " + kind_id + " refused: " + String(answer["refused"]))
			break
		var after: Variant = _view().get("fight", {})
		if typeof(after) == TYPE_DICTIONARY and bool((after as Dictionary).get("finished", false)):
			state = after
			finished = true
			break
	world.rules.fixed_fight_seed = -1
	if not finished:
		_fail("creature fight " + kind_id + " did not finish")
		_leave_fight()
		return false
	var result: Variant = state.get("result", {})
	var winner := ""
	if typeof(result) == TYPE_DICTIONARY:
		winner = String((result as Dictionary).get("winner", ""))
	if winner != "left":
		_fail("creature fight " + kind_id + " was not won (winner " + winner + ")")
		_leave_fight()
		return false
	_leave_fight()
	return true


func _meet_and_leave(kind_id: String) -> bool:
	if _start_creature_fight(kind_id).is_empty():
		return false
	_leave_fight()
	return true


func _discovery_rows() -> Dictionary:
	var raw: Variant = _view().get("discoveries", {})
	if typeof(raw) != TYPE_DICTIONARY:
		return {}
	var rows: Dictionary = {}
	for row_raw: Variant in (raw as Dictionary).get("rows", []):
		if typeof(row_raw) == TYPE_DICTIONARY:
			var row: Dictionary = row_raw
			rows[String(row.get("kind", ""))] = row
	return rows


func _check_discovery(kind_id: String, beaten: bool) -> void:
	var rows := _discovery_rows()
	if not rows.has(kind_id):
		_fail("discovery row missing for " + kind_id)
		return
	var row: Dictionary = rows[kind_id]
	if not bool(row.get("seen", false)):
		_fail("discovery seen is not set for " + kind_id)
	if beaten and not bool(row.get("beaten", false)):
		_fail("discovery beaten is not set for " + kind_id)


func _spawn_spec(map_id: String, kind_id: String, ordinal: int = 0) -> Dictionary:
	var seen := 0
	for raw: Variant in spawns:
		var spawn: Dictionary = raw
		if String(spawn.get("map", "")) != map_id or String(spawn.get("kind", "")) != kind_id:
			continue
		if seen == ordinal:
			return spawn
		seen += 1
	return {}


func _tile_text(tile: Vector2i) -> String:
	return str(tile.x) + "," + str(tile.y)


func _use_spawn(
	map_id: String, kind_id: String, ordinal: int, win_seed: int, fallback: String
) -> bool:
	var spawn := _spawn_spec(map_id, kind_id, ordinal)
	if spawn.is_empty():
		_fail("missing spawn " + kind_id + " on " + map_id + " #" + str(ordinal))
		return false
	var tile := Vector2i(int(spawn.get("x", -1)), int(spawn.get("y", -1)))
	if _map_of_view() != map_id:
		_fail("spawn " + kind_id + " on " + map_id + " needs map " + map_id)
		return false
	if not _walk_to(tile):
		return false
	_mark_spawn(map_id, kind_id, tile)
	if win_seed >= 0:
		return _win_creature_fight(kind_id, win_seed, fallback)
	return _meet_and_leave(kind_id)


func _rest_until_full(expect_gain: int, label: String) -> bool:
	var start_health := _health()
	var full := _health_max()
	if start_health >= full:
		_fail(label + ": started at full health")
		return false
	if full <= 0:
		full = 10
	if expect_gain <= 0:
		_fail(label + ": health_per_tick is not positive")
		return false
	var max_calls := (full - start_health) * 10 + 30
	var last_health := start_health
	for _i: int in max_calls:
		if not bool(_view().get("resting", false)) and _health() >= full:
			break
		if _health() >= full:
			break
		_tick()
		var now_health := _health()
		if now_health > last_health:
			var gain := now_health - last_health
			if gain != expect_gain and now_health < full:
				_fail(
					(
						label
						+ ": tick gain "
						+ str(gain)
						+ " not "
						+ str(expect_gain)
						+ " at health "
						+ str(now_health)
					)
				)
				return false
			last_health = now_health
		if not bool(_view().get("resting", false)):
			break
	if _health() < full:
		_fail(label + ": did not reach full health, at " + str(_health()) + " of " + str(full))
		return false
	if _health() <= start_health:
		_fail(label + ": health did not rise")
		return false
	return true


func _drive_world() -> void:
	if _map_of_view() != "town":
		_fail("player did not start in town: " + _map_of_view())
		return
	var start_tile := _tile_of_view()
	var known_starts: Array = []
	for raw_role: Variant in WorldRules.START_TILES:
		known_starts.append(raw_role)
	if not known_starts.is_empty() and not known_starts.has(start_tile):
		_fail("start tile is not a known town start tile: " + _tile_text(start_tile))
	# Press the town chapter mark first as the normal character action.
	_walk_to(Vector2i(16, 13))
	var press_answer := _command("press", {})
	if not String(press_answer["refused"]).is_empty() or not bool(_view().get("page", false)):
		_fail("town chapter mark did not open a page: " + String(press_answer["refused"]))
	else:
		var close_answer := _command("close", {})
		if not String(close_answer["refused"]).is_empty():
			_fail("chapter close was refused: " + String(close_answer["refused"]))
	# Day 1 morning: shop restock, work tile, shop inspect and buy all rows, chest, bank, sign, door.
	_clock_to(1, 9 * 60)
	_walk_to(WorldWork.WORK_TILE)
	var worked := _command("work", {})
	if not String(worked["refused"]).is_empty():
		_fail("normal work refused: " + String(worked["refused"]))
	if not String(worked["line"]).begins_with(WorldWork.LINE_PREFIX):
		_fail("normal work gave no work line: " + String(worked["line"]))
	_wait_server_seconds(3.1)
	_walk_to(WorldLife.SHOP_TILE)
	var shop_read := _command("shop", {})
	if not String(shop_read["refused"]).is_empty():
		_fail("shop read refused: " + String(shop_read["refused"]))
	var shop_facts: Variant = _view().get("shop", {})
	var shop_rows: Dictionary = {}
	if typeof(shop_facts) == TYPE_DICTIONARY:
		for raw_row: Variant in (shop_facts as Dictionary).get("rows", []):
			if typeof(raw_row) == TYPE_DICTIONARY:
				var row: Dictionary = raw_row
				shop_rows[String(row.get("item", ""))] = row
	for item_id: String in shop_item_ids:
		if not shop_rows.has(item_id):
			_fail("shop read does not list " + item_id)
		var buy := _command("buy", {"item": item_id})
		if not String(buy["refused"]).is_empty():
			_fail("buy " + item_id + " refused: " + String(buy["refused"]))
			continue
		if _inventory_count(item_id) <= 0:
			_fail("buy " + item_id + " added no item")
			continue
		if not String(buy["line"]).begins_with("you buy " + item_id + " for "):
			_fail("buy " + item_id + " gave the wrong line: " + String(buy["line"]))
			continue
		_cover("shop.json", item_id)
	# Town chest, bank read/deposit/withdraw, town sign and town door.
	_use_interactive("PLACEHOLDER town chest")
	_walk_to(WorldBank.BANK_TILE)
	var bank_read := _command("bank", {})
	if (
		String(bank_read["refused"]).is_empty()
		and String(bank_read["line"]) != WorldBank.EMPTY_LINE
	):
		_fail("fresh bank did not read empty: " + String(bank_read["line"]))
	var deposit := _command("bank_deposit", {"item": "item-wits", "count": 1})
	if not String(deposit["refused"]).is_empty():
		_fail("bank deposit refused: " + String(deposit["refused"]))
	else:
		var after_deposit := _command("bank", {})
		if not String(after_deposit["line"]).contains("item-wits x1"):
			_fail("bank deposit did not show the item: " + String(after_deposit["line"]))
		var withdraw := _command("bank_withdraw", {"item": "item-wits", "count": 1})
		if not String(withdraw["refused"]).is_empty():
			_fail("bank withdraw refused: " + String(withdraw["refused"]))
		else:
			var after_withdraw := _command("bank", {})
			if String(after_withdraw["line"]) != WorldBank.EMPTY_LINE:
				_fail(
					"bank withdraw did not leave the bank empty: " + String(after_withdraw["line"])
				)
	_use_interactive("PLACEHOLDER town sign")
	_use_interactive("PLACEHOLDER town door")
	# Town to wild through the real exit walk.
	_travel("town", "wild")
	# Wild: beat kind 1 once from health 8 to start the healing chain. Seed 1
	# with the m2 fallback wins with 2 health left in the foggy tell cases.
	var win1 := _use_spawn("wild", "wild creature 1", 0, 1, "m2")
	if win1:
		_check_discovery("wild creature 1", true)
	# Wild campfire rest bonus (+2), then the remaining wild spawns.
	_use_interactive("PLACEHOLDER wild campfire")
	_use_spawn("wild", "wild creature 1", 1, -1, "m2")
	_use_spawn("wild", "wild creature 1", 2, -1, "m2")
	_use_spawn("wild", "wild creature 2", 0, -1, "m2")
	_use_spawn("wild", "wild creature 2", 1, -1, "m2")
	_use_spawn("wild", "wild creature 2", 2, -1, "m2")
	_travel("wild", "wood")
	# Wood: all spawns, chest, lever, campfire light, then wood to shore.
	_use_spawn("wood", "wild creature 2", 0, -1, "m2")
	_use_interactive("PLACEHOLDER wood campfire")
	_use_interactive("PLACEHOLDER wood lever")
	_use_interactive("PLACEHOLDER wood chest")
	_use_spawn("wood", "wild creature 1", 0, -1, "m2")
	_use_spawn("wood", "wild creature 1", 1, -1, "m2")
	_travel("wood", "shore")
	# Shore: spawns, gate, campfire rest bonus (+1), lever close, shore to wood.
	_use_spawn("shore", "wild creature 2", 0, -1, "m2")
	_use_interactive("PLACEHOLDER shore gate")
	_use_interactive("PLACEHOLDER shore campfire")
	_use_spawn("shore", "wild creature 1", 0, -1, "m2")
	_use_interactive("PLACEHOLDER shore lever")
	_travel("shore", "wood")
	# Wood to wild and wild to town complete the wood->wild and wild->town exits.
	_travel("wood", "wild")
	_travel("wild", "town")
	# Town to shore, shore to town, town to market, market to town cover
	# the last four directed exits. Market well (+2), gate and sign are used.
	_travel("town", "shore")
	_travel("shore", "town")
	_travel("town", "market_lane")
	_use_interactive("PLACEHOLDER market gate")
	_use_interactive("PLACEHOLDER market well")
	_use_interactive("PLACEHOLDER market sign")
	_travel("market_lane", "town")
	# New place: walk from town to the Mill Yard and back, joining both of its
	# scheduled events once each.
	_travel("town", "mill_yard")
	_clock_to(1, 7 * 60 + 30)
	if not _has_active_event("PLACEHOLDER mill gather"):
		_fail("mill gather event is not active at day 1 07:30")
	else:
		var mill_gather := _command("join_event", {})
		if not String(mill_gather["refused"]).is_empty():
			_fail("mill gather join refused: " + String(mill_gather["refused"]))
		else:
			_cover("events.json", "PLACEHOLDER mill gather")
	_clock_to(1, 10 * 60 + 10)
	if not _has_active_event("PLACEHOLDER mill work"):
		_fail("mill work event is not active at day 1 10:10")
	else:
		var mill_work := _command("join_event", {})
		if not String(mill_work["refused"]).is_empty():
			_fail("mill work join refused: " + String(mill_work["refused"]))
		else:
			_cover("events.json", "PLACEHOLDER mill work")
		var mill_again := _command("join_event", {})
		if String(mill_again["refused"]).find("already") < 0:
			_fail("second mill work join was not refused plainly: " + String(mill_again["refused"]))
	_travel("mill_yard", "town")
	# Day 1 12:30: work morning event. Two work acts 2.1 seconds apart prove
	# the 1.5 s cooldown cut (normal cooldown is 3 s).
	_clock_to(1, 12 * 60 + 30)
	if not _has_active_event("PLACEHOLDER work morning"):
		_fail("work morning event is not active at day 1 12:30")
	else:
		_walk_to(WorldWork.WORK_TILE)
		_wait_server_seconds(3.1)
		var work_one := _command("work", {})
		if not String(work_one["refused"]).is_empty():
			_fail("first event work refused: " + String(work_one["refused"]))
		_wait_server_seconds(2.0)
		var work_two := _command("work", {})
		if not String(work_two["refused"]).is_empty():
			_fail(
				(
					"second event work refused after 2.1 s (work bonus not applied): "
					+ String(work_two["refused"])
				)
			)
		elif not String(work_two["line"]).begins_with(WorldWork.LINE_PREFIX):
			_fail("second event work gave no work line: " + String(work_two["line"]))
		else:
			_cover("events.json", "PLACEHOLDER work morning")
	# Day 1 18:30: market evening event makes the town market open late.
	_clock_to(1, 18 * 60 + 30)
	if not _has_active_event("PLACEHOLDER market evening"):
		_fail("market evening event is not active at day 1 18:30")
	else:
		var life: Variant = _view().get("town_life", {})
		if (
			typeof(life) != TYPE_DICTIONARY
			or not bool((life as Dictionary).get("market_open", false))
		):
			_fail("market evening event did not keep town_life.market_open true")
		else:
			_cover("events.json", "PLACEHOLDER market evening")
	# Day 1 19:30: rest evening event. Rest on the rest tile for a +2 tick
	# (rest.json base 1 plus event rest_bonus 1), then finish at full health.
	_clock_to(1, 19 * 60 + 30)
	if not _has_active_event("PLACEHOLDER rest evening"):
		_fail("rest evening event is not active at day 1 19:30")
	else:
		_walk_to(WorldRest.REST_TILE)
		_wait_server_seconds(3.1)
		var rest_before := _health()
		var rest_start := _command("rest", {})
		if not String(rest_start["refused"]).is_empty():
			_fail("event rest refused: " + String(rest_start["refused"]))
		elif String(rest_start["line"]) != WorldRest.START_LINE:
			_fail("event rest gave the wrong start line: " + String(rest_start["line"]))
		else:
			var event_ticks := 0
			var saw_two := false
			for _i: int in 32:
				if not bool(_view().get("resting", false)):
					break
				var before := _health()
				_tick()
				var after := _health()
				if after > before:
					event_ticks += 1
					if after - before == 2:
						saw_two = true
				if not bool(_view().get("resting", false)):
					break
			if rest_before <= 0 or _health() <= rest_before:
				_fail("event rest did not raise health")
			elif not saw_two:
				_fail("rest evening event did not add its extra tick health (no +2 tick seen)")
			elif event_ticks <= 0:
				_fail("event rest produced no ticks")
			else:
				_cover("events.json", "PLACEHOLDER rest evening")
				_cover("rest.json", "rest")
	# Day 5 10:30: gather day event pile on town tile 17,15.
	_clock_to(5, 10 * 60 + 30)
	if not _has_active_event("PLACEHOLDER gather day"):
		_fail("gather day event is not active at day 5 10:30")
	else:
		var pile: Dictionary = {}
		for raw: Variant in _view().get("ground_piles", []):
			if typeof(raw) != TYPE_DICTIONARY:
				continue
			var entry: Dictionary = raw
			if int(entry.get("x", -1)) == 17 and int(entry.get("y", -1)) == 15:
				pile = entry
				break
		if pile.is_empty():
			_fail("gather day event made no ground pile at 17,15")
		else:
			var gathered_before := _inventory_count("item-might")
			_walk_to(Vector2i(17, 15))
			var take := _command("take", {"item": "item-might", "count": 1})
			if not String(take["refused"]).is_empty():
				_fail("gather day take refused: " + String(take["refused"]))
			elif _inventory_count("item-might") <= gathered_before:
				_fail("gather day take added no item-might")
			else:
				_cover("events.json", "PLACEHOLDER gather day")
	# Day 6 12:30: wild surge event. Go to wild, check the extra creature at
	# 2,2, meet and leave it, then beat kind 2 once for both discoveries.
	_travel("town", "wild")
	_clock_to(6, 12 * 60 + 30)
	if not _has_active_event("PLACEHOLDER wild surge"):
		_fail("wild surge event is not active at day 6 12:30")
	else:
		var surge_creature: Dictionary = {}
		for raw: Variant in _view().get("creatures", []):
			if typeof(raw) != TYPE_DICTIONARY:
				continue
			var entry: Dictionary = raw
			if int(entry.get("x", -1)) == 2 and int(entry.get("y", -1)) == 2:
				surge_creature = entry
				break
		if surge_creature.is_empty():
			_fail("wild surge event made no creature at 2,2")
		else:
			_walk_to(Vector2i(2, 2))
			if _meet_and_leave("wild creature 1"):
				_cover("events.json", "PLACEHOLDER wild surge")
	# Beat kind 2 at its first fixed wild spawn with seed 6 and the m2 fallback.
	if _use_spawn("wild", "wild creature 2", 0, 6, "m2"):
		_check_discovery("wild creature 2", true)
	else:
		# The earlier meet may have left the spawn alive; report if not beaten.
		_check_discovery("wild creature 2", true)
	_travel("wild", "town")
	# Day 6 15:30: no event is active. Rest normally on the rest tile and
	# check that each tick uses rest.json's base health_per_tick (1).
	_clock_to(6, 15 * 60 + 30)
	if not _active_event_ids().is_empty():
		_fail("an event is still active at day 6 15:30: " + str(_active_event_ids()))
	else:
		_walk_to(WorldRest.REST_TILE)
		var normal_rest := _command("rest", {})
		if not String(normal_rest["refused"]).is_empty():
			_fail("normal rest refused: " + String(normal_rest["refused"]))
		else:
			# Rest from the low health left by the kind 2 win.
			if _rest_until_full(WorldRest.health_per_tick(rest_config), "normal rest"):
				_cover("rest.json", "rest")
	# All ten exits and all spawns must be exercised as tiles too.
	for raw: Variant in exits:
		var exit: Dictionary = raw
		if not bool(exit.get("covered", false)):
			_fail(
				(
					"exit tile not walked: "
					+ String(exit.get("from", ""))
					+ "->"
					+ String(exit.get("to", ""))
					+ " at "
					+ str(int(exit.get("x", 0)))
					+ ","
					+ str(int(exit.get("y", 0)))
				)
			)
	for raw: Variant in spawns:
		var spawn: Dictionary = raw
		if not bool(spawn.get("covered", false)):
			_fail(
				(
					"spawn tile not used: "
					+ String(spawn.get("kind", ""))
					+ " at "
					+ _tile_text(Vector2i(int(spawn.get("x", -1)), int(spawn.get("y", -1))))
				)
			)
