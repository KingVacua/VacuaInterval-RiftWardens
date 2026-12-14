extends SceneTree
## Headless check of the tile town: palette, map, depth order, light, walking,
## server positions, players, the chapter and a door.
##
##   godot --headless --path game --script res://tests/world_check.gd
##
## Prints "WORLD OK" and exits 0, or lists the failures and exits 1.

const WorldRules := preload("res://server/world_rules.gd")
const Palette := preload("res://world/palette.gd")
const MapLoader := preload("res://world/map.gd")
const Light := preload("res://world/light.gd")
const PathFinder := preload("res://world/path.gd")
const TownScene := preload("res://world/town.tscn")
const TownViewScene := preload("res://world/town_view.tscn")
const CHAPTER := "res://chapters/chapter_01.json"
const TOWN := "res://world/maps/town.txt"

var failures: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	_test_the_palette_loads_and_holds_every_name()
	_test_a_map_loads_with_its_size()
	_test_an_unknown_tile_is_reported_once_and_drawn_as_void()
	_test_the_town_shows_every_thing_it_must()
	_test_depth_order()
	_test_the_light_layer_finds_the_lamps()
	_test_a_path_walks_around_a_wall()
	_test_a_path_to_a_blocked_tile_is_refused()
	_test_the_server_refuses_a_teleport()
	_test_two_clients_see_each_other_move()
	_test_players_are_drawn_from_the_palette()
	_test_the_beat_still_happens()
	_test_a_door_names_itself()
	await _test_solo_play_is_unchanged()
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
	var rules = _rules()
	rules.join("ann", 1)
	rules.handle("ann", "walk", {"to": {"x": 9, "y": 10}}, 1)
	var guard := 0
	while not rules.players["ann"]["path"].is_empty() and guard < 100:
		rules.step()
		guard += 1
	var here: Dictionary = rules.view("ann").get("you", {})
	if int(here.get("x", -1)) != 9 or int(here.get("y", -1)) != 10:
		_fail("the character did not reach the door: " + str(here))
	var door: Dictionary = rules.handle("ann", "press", {}, 2)
	var line := String(door.get("view", {}).get("line", ""))
	if line.find("door") < 0 or line.find("9") < 0 or line.find("10") < 0:
		_fail("a door does not say which door it is: " + line)
	if bool(door.get("view", {}).get("page", false)):
		_fail("a door opened the chapter page")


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
