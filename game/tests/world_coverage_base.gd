extends SceneTree
# gdlint: disable=max-file-lines, max-returns, max-line-length
## Headless content coverage check.
##
## One real listening WorldScene runs on a temporary store. One scripted player
## is created through the real account path, enters town, and then moves with
## normal walk commands only: no teleport, no direct position or item writes.
## The server loop is called by hand so the run stays fast. Tick times keep
## the original 50 ms target as p95, with a 25 ms average guard and a 150 ms
## single-tick spike ceiling (CI-1); the total run budget stays 60 s. The
## harness only uses the existing
## test hooks for the server clock (`now_override`, `env.set_time`) and the
## deterministic creature fight seed (`rules.fixed_fight_seed`).
##
## The player enters every map by walking its exits, uses every interactive
## tile and every area/creature/shop/event/rest entry, meets and beats both
## creature kinds, checks both discoveries, and uses the work, bank and rest
## tiles. The check prints one COUNT line per content file, sorted UNREACHED
## and ORPHAN lines for gaps, tick and time measurements, and WORLD COVERAGE OK.
##
## The whole check runs 20 times in a row in one process, each pass on its own
## clean temporary store with the server node process disabled and driven by
## hand. Every pass is compared field by field; the first differing field fails
## the run. On success the script prints one repeat proof line:
##   WORLD COVERAGE REPEAT OK (20 runs, same result)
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
const STEP_CENTIS := 15
const COMMAND_CENTIS := 10
const FIXED_NOW := 1000.0
const MEET_FIGHT_SEED := 2
const REPEAT_RUNS := 20
const TICK_BUDGET_MS := 50.0
const TICK_AVG_BUDGET_MS := 25.0
const TICK_SPIKE_CEILING_MS := 150.0
const TOTAL_BUDGET_MS := 60000
const ACCOUNT_TIMEOUT_MS := 15000
const MAX_WALK_TICKS := 800
const MAX_FIGHT_ROUNDS := 40
const MAX_TICKS_PER_RUN := 5000
const MAX_INPUT_BYTES := 262144
const TEMP_ROOT_ENV := "WORLD_COVERAGE_TEMP_ROOT"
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
var refused := ""
var world = null
var client = null
var base := ""
var started_ms := 0
var tick_count := 0
var tick_total_ms := 0.0
var tick_max_ms := 0.0
var tick_p95_ms := 0.0
var tick_times: Array = []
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
var clock_centis := 0
var run_index := 0
var path_cache: Dictionary = {}


func _fail(line: String) -> void:
    if not failures.has(line):
        failures.append(line)


func _refuse(file_name: String, problem: String) -> void:
    var clean := problem.replace("\n", " ").replace("\r", " ").strip_edges()
    if clean.is_empty():
        clean = "refused"
    var line := file_name + ": " + clean
    if refused.is_empty():
        refused = line
    _fail(line)


func _cleanup() -> void:
    if client != null and is_instance_valid(client):
        client.set_process(false)
        client.free()
    client = null
    if world != null and is_instance_valid(world):
        world.set_process(false)
        world.free()
    world = null
    _remove(base)


func _remove(path: String) -> void:
    if path.is_empty():
        return
    var dir := DirAccess.open(path)
    if dir == null:
        return
    var folders: Array = dir.get_directories()
    folders.sort()
    for raw_folder: Variant in folders:
        _remove(path.path_join(String(raw_folder)))
    var files: Array = dir.get_files()
    files.sort()
    for raw_file: Variant in files:
        DirAccess.remove_absolute(path.path_join(String(raw_file)))
    DirAccess.remove_absolute(path)


func _read_json(path: String) -> Dictionary:
    if not FileAccess.file_exists(path):
        _refuse(path, "file is missing")
        return {}
    var file := FileAccess.open(path, FileAccess.READ)
    if file == null:
        _refuse(path, "file cannot be read")
        return {}
    if file.get_length() <= 0:
        file.close()
        _refuse(path, "file is empty")
        return {}
    if file.get_length() > MAX_INPUT_BYTES:
        file.close()
        _refuse(path, "file is too large")
        return {}
    var text := file.get_as_text()
    file.close()
    var json := JSON.new()
    if json.parse(text) != OK:
        _refuse(path, "file is not valid JSON")
        return {}
    if typeof(json.data) != TYPE_DICTIONARY:
        _refuse(path, "file is not a JSON object")
        return {}
    return json.data


func _map_error_problem(raw_error: Variant) -> String:
    var text := String(raw_error).replace("\n", " ").replace("\r", " ").strip_edges()
    if text.is_empty():
        return "map cannot be loaded"
    var marker := " at res://"
    var at := text.find(marker)
    if at >= 0:
        return text.substr(0, at).strip_edges()
    return text


func _load_data() -> void:
    var areas_doc := _read_json(AREAS_PATH)
    if not refused.is_empty():
        return
    var raw_areas: Variant = areas_doc.get("areas", null)
    if typeof(raw_areas) != TYPE_ARRAY or (raw_areas as Array).is_empty():
        _refuse(AREAS_PATH, "areas list is missing or empty")
        return
    var seen_areas: Dictionary = {}
    for raw: Variant in (raw_areas as Array):
        if typeof(raw) != TYPE_DICTIONARY:
            _refuse(AREAS_PATH, "area entry is not an object")
            return
        var entry: Dictionary = raw
        var id := String(entry.get("id", ""))
        if id.is_empty():
            _refuse(AREAS_PATH, "area entry has no id")
            return
        if seen_areas.has(id):
            _refuse(AREAS_PATH, "two areas share id " + id)
            return
        seen_areas[id] = true
        area_entries[id] = entry
        area_order.append(id)
        var map_path := String(entry.get("file", ""))
        if map_path.is_empty():
            _refuse(AREAS_PATH, "area " + id + " has no map file")
            return
        var map = MapLoader.new()
        if not map.load_file(map_path):
            var problem := "map cannot be loaded"
            if not map.errors.is_empty():
                problem = _map_error_problem(map.errors[0])
            _refuse(map_path, problem)
            return
        if not map.errors.is_empty():
            _refuse(map_path, _map_error_problem(map.errors[0]))
            return
        if map.width <= 0 or map.height <= 0:
            _refuse(map_path, "map has no tiles")
            return
        maps[id] = map
        for raw_spawn: Variant in entry.get("creature_spawns", []):
            if typeof(raw_spawn) != TYPE_DICTIONARY:
                _refuse(AREAS_PATH, "area " + id + " has a spawn that is not an object")
                return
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
                _refuse(AREAS_PATH, "area " + id + " has an exit that is not an object")
                return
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
        _refuse(MAPS_DIR, "map directory is missing")
        return
    var map_files: Array = dir.get_files()
    map_files.sort()
    for raw_file: Variant in map_files:
        var file_name := String(raw_file)
        if not file_name.ends_with(".txt"):
            continue
        var map_id := file_name.trim_suffix(".txt")
        if not seen_areas.has(map_id):
            _refuse(MAPS_DIR + "/" + file_name, "map file has no area entry in " + AREAS_PATH)
            return
    if _area("town").is_empty():
        _refuse(AREAS_PATH, "town area is missing")
        return
    if _area("wild").is_empty():
        _refuse(AREAS_PATH, "wild area is missing")
        return
    for raw_exit: Variant in exits:
        var exit: Dictionary = raw_exit
        var from_id := String(exit.get("from", ""))
        var to_id := String(exit.get("to", ""))
        var tile := Vector2i(int(exit.get("x", -1)), int(exit.get("y", -1)))
        if not area_entries.has(to_id):
            _refuse(
                AREAS_PATH,
                "area " + from_id + " exit " + _tile_text(tile) + " leads to no area: " + to_id
            )
            return
        var from_map = maps.get(from_id, null)
        if from_map == null or not from_map.walkable(tile.x, tile.y):
            _refuse(
                AREAS_PATH,
                "area " + from_id + " exit " + _tile_text(tile) + " is on a blocked tile"
            )
            return
        var has_return := false
        var back_list: Variant = (area_entries[to_id] as Dictionary).get("exits", [])
        if typeof(back_list) == TYPE_ARRAY:
            for raw_back: Variant in (back_list as Array):
                if typeof(raw_back) == TYPE_DICTIONARY and String((raw_back as Dictionary).get("to", "")) == from_id:
                    has_return = true
                    break
        if not has_return:
            _refuse(
                AREAS_PATH,
                "area " + from_id + " exit " + _tile_text(tile) + " to " + to_id + " has no return exit"
            )
            return
    var creatures_doc := _read_json(CREATURES_PATH)
    if not refused.is_empty():
        return
    var raw_creatures: Variant = creatures_doc.get("creatures", null)
    if typeof(raw_creatures) != TYPE_ARRAY or (raw_creatures as Array).is_empty():
        _refuse(CREATURES_PATH, "creature list is missing or empty")
        return
    for raw: Variant in (raw_creatures as Array):
        if typeof(raw) != TYPE_DICTIONARY:
            _refuse(CREATURES_PATH, "creature entry is not an object")
            return
        var id := String((raw as Dictionary).get("id", ""))
        if id.is_empty():
            _refuse(CREATURES_PATH, "creature entry has no id")
            return
        if creature_kind_ids.has(id):
            _refuse(CREATURES_PATH, "two creatures share id " + id)
            return
        creature_kind_ids.append(id)
    for raw_spawn: Variant in spawns:
        var spawn: Dictionary = raw_spawn
        var kind := String(spawn.get("kind", ""))
        if not creature_kind_ids.has(kind):
            _refuse(
                AREAS_PATH,
                "area "
                + String(spawn.get("map", ""))
                + " spawn kind has no entry in "
                + CREATURES_PATH
                + ": "
                + kind
            )
            return
    var item_defs := _read_json(ITEMS_PATH)
    if not refused.is_empty():
        return
    var known_items: Dictionary = {}
    var raw_items: Variant = item_defs.get("items", null)
    if typeof(raw_items) != TYPE_ARRAY or (raw_items as Array).is_empty():
        _refuse(ITEMS_PATH, "item definitions are missing or empty")
        return
    for raw_item: Variant in (raw_items as Array):
        if typeof(raw_item) != TYPE_DICTIONARY:
            _refuse(ITEMS_PATH, "item entry is not an object")
            return
        var item_id := String((raw_item as Dictionary).get("id", ""))
        if item_id.is_empty():
            _refuse(ITEMS_PATH, "item entry has no id")
            return
        known_items[item_id] = true
    var events_doc := _read_json(EVENTS_PATH)
    if not refused.is_empty():
        return
    var raw_events: Variant = events_doc.get("events", null)
    if typeof(raw_events) != TYPE_ARRAY or (raw_events as Array).is_empty():
        _refuse(EVENTS_PATH, "event list is missing or empty")
        return
    for raw: Variant in (raw_events as Array):
        if typeof(raw) != TYPE_DICTIONARY:
            _refuse(EVENTS_PATH, "event entry is not an object")
            return
        var event: Dictionary = raw
        var id := String(event.get("id", ""))
        if id.is_empty():
            _refuse(EVENTS_PATH, "event entry has no id")
            return
        events_list.append(event)
        var place_id := String(event.get("place", ""))
        if not area_entries.has(place_id) or not maps.has(place_id):
            _refuse(EVENTS_PATH, "event " + id + " place has no world area: " + place_id)
            return
        var join: Variant = event.get("join", {})
        if typeof(join) == TYPE_DICTIONARY:
            var join_data: Dictionary = join
            if String(join_data.get("kind", "")) == "item":
                var join_item := String(join_data.get("item", ""))
                if not known_items.has(join_item):
                    _refuse(
                        EVENTS_PATH,
                        "event " + id + " join item has no entry in " + ITEMS_PATH + ": " + join_item
                    )
                    return
        var raw_effects: Variant = event.get("effects", [])
        if typeof(raw_effects) != TYPE_ARRAY:
            _refuse(EVENTS_PATH, "event " + id + " effects are not a list")
            return
        for raw_effect: Variant in (raw_effects as Array):
            if typeof(raw_effect) != TYPE_DICTIONARY:
                _refuse(EVENTS_PATH, "event " + id + " has an effect that is not an object")
                return
            var effect: Dictionary = raw_effect
            var effect_kind := String(effect.get("kind", ""))
            if effect_kind == "extra_creature_spawn":
                var spawn_kind := String(effect.get("creature_kind", ""))
                if not creature_kind_ids.has(spawn_kind):
                    _refuse(
                        EVENTS_PATH,
                        "event "
                        + id
                        + " creature kind has no entry in "
                        + CREATURES_PATH
                        + ": "
                        + spawn_kind
                    )
                    return
                var spawn_tile := Vector2i(int(effect.get("x", -1)), int(effect.get("y", -1)))
                if not _walkable("wild", spawn_tile.x, spawn_tile.y):
                    _refuse(
                        EVENTS_PATH,
                        "event " + id + " spawn tile is not walkable in wild: " + _tile_text(spawn_tile)
                    )
                    return
            elif effect_kind == "gather_node":
                var gather_item := String(effect.get("item", ""))
                if not known_items.has(gather_item):
                    _refuse(
                        EVENTS_PATH,
                        "event " + id + " gather item has no entry in " + ITEMS_PATH + ": " + gather_item
                    )
                    return
                var gather_tile := Vector2i(int(effect.get("x", -1)), int(effect.get("y", -1)))
                if not _walkable(place_id, gather_tile.x, gather_tile.y):
                    _refuse(
                        EVENTS_PATH,
                        "event "
                        + id
                        + " gather tile is not walkable in "
                        + place_id
                        + ": "
                        + _tile_text(gather_tile)
                    )
                    return
    var interactives_doc := _read_json(INTERACTIVES_PATH)
    if not refused.is_empty():
        return
    var raw_interactives: Variant = interactives_doc.get("interactives", null)
    if typeof(raw_interactives) != TYPE_ARRAY or (raw_interactives as Array).is_empty():
        _refuse(INTERACTIVES_PATH, "interactive list is missing or empty")
        return
    var seen_interactives: Dictionary = {}
    for raw: Variant in (raw_interactives as Array):
        if typeof(raw) != TYPE_DICTIONARY:
            _refuse(INTERACTIVES_PATH, "interactive entry is not an object")
            return
        var entry: Dictionary = raw
        var id := String(entry.get("id", ""))
        if id.is_empty():
            _refuse(INTERACTIVES_PATH, "interactive entry has no id")
            return
        if seen_interactives.has(id):
            _refuse(INTERACTIVES_PATH, "two interactives share id " + id)
            return
        seen_interactives[id] = true
        var map_id := String(entry.get("map", ""))
        var tile := Vector2i(int(entry.get("x", -1)), int(entry.get("y", -1)))
        if not area_entries.has(map_id) or not maps.has(map_id):
            _refuse(
                INTERACTIVES_PATH,
                "interactive " + id + " names map " + map_id + ", which no area holds"
            )
            return
        var map = maps[map_id]
        if not map.walkable(tile.x, tile.y):
            _refuse(
                INTERACTIVES_PATH,
                "interactive " + id + " tile is blocked in " + map_id + " at " + _tile_text(tile)
            )
            return
        interactives.append(entry)
        interactive_by_id[id] = entry
    var shop_doc := _read_json(SHOP_PATH)
    if not refused.is_empty():
        return
    var raw_shop: Variant = shop_doc.get("items", null)
    if typeof(raw_shop) != TYPE_DICTIONARY or (raw_shop as Dictionary).is_empty():
        _refuse(SHOP_PATH, "shop item list is missing or empty")
        return
    var items_config: Dictionary = raw_shop
    var ids: Array = []
    for raw_key: Variant in items_config:
        ids.append(String(raw_key))
    ids.sort()
    shop_item_ids = ids
    for raw_id: Variant in shop_item_ids:
        if not known_items.has(String(raw_id)):
            _refuse(
                SHOP_PATH,
                "shop item has no entry in " + ITEMS_PATH + ": " + String(raw_id)
            )
            return
    rest_config = _read_json(REST_PATH)
    if not refused.is_empty():
        return
    if rest_config.is_empty():
        _refuse(REST_PATH, "rest configuration is empty")
        return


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


func _server_error_line(raw_error: Variant) -> void:
    var text := String(raw_error).replace("\n", " ").replace("\r", " ").strip_edges()
    var open := text.find(" (")
    var close := text.find("): ", open)
    if open > 0 and close > open:
        var file_path := text.substr(open + 2, close - open - 2).strip_edges()
        var problem := text.substr(close + 3).strip_edges()
        if file_path.is_empty():
            file_path = text.substr(0, open).strip_edges()
        _refuse(file_path, problem)
        return
    _refuse("world_coverage_check.gd", "server refused start: " + text)


func _start_server(path: String):
    for attempt: int in 6:
        var port := (
            20000
            + (
                ((OS.get_process_id() % 1000) * 40)
                + (run_index * 101)
                + (attempt * 7919)
            ) % 20000
        )
        var candidate = WorldScene.instantiate()
        candidate.listen = true
        candidate.port = port
        candidate.chapter_path = CHAPTER
        candidate.data_path = path
        root.add_child(candidate)
        candidate.set_process(false)
        candidate.offload_hashing = false
        if candidate.rules != null and not candidate.rules.errors.is_empty():
            _server_error_line(candidate.rules.errors[0])
            candidate.set_process(false)
            candidate.free()
            return null
        if (
            candidate.rules != null
            and candidate.rules.env != null
            and candidate.rules.map != null
            and candidate.multiplayer.has_multiplayer_peer()
        ):
            return candidate
        if not candidate.multiplayer.has_multiplayer_peer():
            _refuse(
                "world_coverage_check.gd",
                "the real server did not start on a free port for " + path
            )
        else:
            _refuse("world_coverage_check.gd", "the real server did not finish starting")
        candidate.set_process(false)
        candidate.free()
        return null
    _refuse("world_coverage_check.gd", "the real server did not start on a free port")
    return null


func _make_client() -> void:
    client = ClientScene.instantiate()
    client.address = ""
    root.add_child(client)
    client.set_process(false)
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
    world.now_override = FIXED_NOW
    if world.accounts != null:
        world.accounts.now_override = FIXED_NOW
    world.set_process(false)
    _make_client()
    world.links[CHECK_NAME] = func(view: Dictionary) -> void:
        if client != null:
            client.view = view
            client.seq = maxi(client.seq, int(view.get("seq", 0)))
    var made: Dictionary = _account_call(
        "create_account", {"email": CHECK_EMAIL, "password": PASSWORD}
    )
    if not bool(made.get("ok", false)):
        _fail("account was not made: " + String(made.get("line", "")))
        return false
    var created: Dictionary = _account_call("create_character", {"name": CHECK_NAME})
    if not bool(created.get("ok", false)):
        _fail("character was not made: " + String(created.get("line", "")))
        return false
    var id := _id_of(CHECK_NAME)
    if id.is_empty():
        _fail("the new character is missing from the account list")
        return false
    var entered: Dictionary = _account_call("enter", {"character": id})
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
    clock_centis += COMMAND_CENTIS
    _apply_clock()
    client.send(action, payload)
    var view := _view()
    return {
        "refused": String(view.get("refused", "")),
        "line": String(view.get("line", "")),
        "view": view,
    }


func _tick() -> void:
    if not refused.is_empty():
        return
    if tick_count >= MAX_TICKS_PER_RUN:
        _refuse(
            "world_coverage_check.gd",
            "tick cap of "
            + str(MAX_TICKS_PER_RUN)
            + " reached before coverage finished (a longer gate or slow path did not finish)"
        )
        return
    var before := Time.get_ticks_usec()
    world._process(STEP_SECONDS)
    var took := float(Time.get_ticks_usec() - before) / 1000.0
    tick_count += 1
    tick_total_ms += took
    tick_max_ms = maxf(tick_max_ms, took)
    tick_times.append(took)
    clock_centis += STEP_CENTIS
    _apply_clock()
    _mark_map(_map_of_view())


func _apply_clock() -> void:
    world.now_override = FIXED_NOW + float(clock_centis) / 100.0


func _wait_server_centis(centis: int) -> void:
    clock_centis += centis
    _apply_clock()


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
    var route: Array = _find_path(map_id, _tile_of_view(), target)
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
            var route: Array = _find_path(map_id, here, tile)
            if route.is_empty() or _route_crosses_exit(map_id, route):
                continue
            var score := route.size() * 2 + distance
            if score < best_score:
                best_score = score
                best = tile
    return best


func _find_path(map_id: String, from: Vector2i, to: Vector2i) -> Array:
    var key := (
        map_id
        + "|"
        + str(from.x)
        + ","
        + str(from.y)
        + "|"
        + str(to.x)
        + ","
        + str(to.y)
    )
    if path_cache.has(key):
        return path_cache[key]
    var map = maps.get(map_id, null)
    if map == null:
        return []
    var route: Array = PathFinder.find(map, from, to)
    path_cache[key] = route
    return route


## Distances from one tile while never entering an exit tile. The start tile may
## be an exit (the player is on one); every other exit is treated as a wall.
func _exit_free_distances(map_id: String, start: Vector2i) -> Dictionary:
    var map = maps[map_id]
    var distances: Dictionary = {start: 0}
    var queue: Array = [start]
    var head := 0
    while head < queue.size():
        var here: Vector2i = queue[head]
        head += 1
        var next_distance := int(distances[here]) + 1
        for step: Vector2i in PathFinder.STEPS:
            var next := here + step
            if distances.has(next) or not map.walkable(next.x, next.y):
                continue
            if _is_exit_tile(map_id, next):
                continue
            distances[next] = next_distance
            queue.append(next)
    return distances


func _step_off_exit(map_id: String, toward: Vector2i = Vector2i(-1, -1)) -> bool:
    if not _is_exit_tile(map_id, _tile_of_view()):
        return true
    var distances := _exit_free_distances(map_id, _tile_of_view())
    var toward_reach: Dictionary = {}
    if toward.x >= 0:
        toward_reach = _exit_free_distances(map_id, toward)
    var candidates: Array = []
    for raw_tile: Variant in distances:
        var tile: Vector2i = raw_tile
        if _is_exit_tile(map_id, tile):
            continue
        candidates.append({"tile": tile, "distance": int(distances[raw_tile])})
    candidates.sort_custom(
        func(a: Dictionary, b: Dictionary) -> bool:
            if int(a["distance"]) != int(b["distance"]):
                return int(a["distance"]) < int(b["distance"])
            var tile_a: Vector2i = a["tile"]
            var tile_b: Vector2i = b["tile"]
            if tile_a.y != tile_b.y:
                return tile_a.y < tile_b.y
            return tile_a.x < tile_b.x
    )
    for raw_candidate: Variant in candidates:
        var tile: Vector2i = (raw_candidate as Dictionary)["tile"]
        if toward.x >= 0 and not toward_reach.has(tile):
            continue
        var route: Array = _find_path(map_id, _tile_of_view(), tile)
        if route.is_empty() or _route_crosses_exit(map_id, route):
            continue
        if toward.x >= 0:
            var next_route: Array = _find_path(map_id, tile, toward)
            if next_route.is_empty() or _route_hits_other_exit(map_id, next_route, toward):
                continue
        return _walk_to(tile)
    _fail("no non-exit tile to step onto from exit on " + map_id)
    return false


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
        var route: Array = _find_path(from_map, _tile_of_view(), exit_tile)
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
    elif kind == "discover":
        if line != String(entry.get("description", "")):
            _fail("interactive " + id + " did not return its discovery description: " + line)
            return false
        var discovery_id := String(effect.get("discovery", ""))
        var found: Dictionary = _discovery_rows().get(discovery_id, {})
        if found.is_empty() or not bool(found.get("seen", false)):
            _fail(
                "interactive "
                + id
                + " did not record discovery "
                + discovery_id
                + ": "
                + str(_discovery_rows())
            )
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
    world.rules.fixed_fight_seed = MEET_FIGHT_SEED
    if _start_creature_fight(kind_id).is_empty():
        world.rules.fixed_fight_seed = -1
        return false
    _leave_fight()
    world.rules.fixed_fight_seed = -1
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
