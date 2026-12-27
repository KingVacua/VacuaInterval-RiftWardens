extends RefCounted
## The server-owned rest spots and the small tuning file.
##
## One fixed tile in each area map that allows rest lets a hurt player recover
## health by server ticks. Each tile matches the `# rest: x y` header in that
## area's map text. The town tile also matches the client constant in
## town_view.gd; a headless drift check keeps them together. The numbers in
## game/world/rest.json are placeholders Jermont can tune.

const REST_TILE := Vector2i(14, 14)
const REST_TILES := {
	"town": Vector2i(14, 14),
	"shore": Vector2i(17, 10),
}
const CONFIG_PATH := "res://world/rest.json"
const START_LINE := "you start resting"
const NO_REST_LINE := "no rest here"
const FULL_HEALTH_LINE := "you are already at full health"


## Reads the small rest tuning file and returns plain values, or {} on any
## missing or malformed field so the server reports one clear error.
static func load_config(path := CONFIG_PATH) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	var data: Dictionary = parsed
	if not data.has("health_per_tick") or not data.has("seconds_per_tick"):
		return {}
	if not data.has("plain_server_timer") or typeof(data.get("plain_server_timer", null)) != TYPE_BOOL:
		return {}
	var raw_gain: Variant = data.get("health_per_tick", null)
	if typeof(raw_gain) != TYPE_INT and typeof(raw_gain) != TYPE_FLOAT:
		return {}
	var gain := int(raw_gain)
	if float(raw_gain) != float(gain) or gain <= 0:
		return {}
	var raw_seconds: Variant = data.get("seconds_per_tick", null)
	if typeof(raw_seconds) != TYPE_INT and typeof(raw_seconds) != TYPE_FLOAT:
		return {}
	var step := float(raw_seconds)
	if step <= 0.0:
		return {}
	return {
		"health_per_tick": gain,
		"seconds_per_tick": step,
		"plain_server_timer": bool(data.get("plain_server_timer", false)),
	}


## The rest tile for one map, or (-1, -1) when that map has no rest spot.
static func rest_tile_for(map_id: String) -> Vector2i:
	if REST_TILES.has(map_id):
		return REST_TILES[map_id]
	return Vector2i(-1, -1)


static func health_per_tick(config: Dictionary) -> int:
	return int(config.get("health_per_tick", 0))


static func seconds_per_tick(config: Dictionary) -> float:
	return float(config.get("seconds_per_tick", 0.0))


static func is_plain_timer(config: Dictionary) -> bool:
	return bool(config.get("plain_server_timer", false))


static func tick_line(gain: int, health: int, health_max: int) -> String:
	return "you rest: health +" + str(gain) + ", now " + str(health) + " of " + str(health_max)


static func finish_line(health: int, health_max: int) -> String:
	return "you finish resting: health " + str(health) + " of " + str(health_max)
