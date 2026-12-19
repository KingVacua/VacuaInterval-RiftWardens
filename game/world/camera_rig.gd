extends RefCounted
## Third-person follow camera math and occlusion. Pure data and functions, so
## the camera and its hidden set can be checked without a window.
##
## Distance is how many tiles the camera sits from the player, from 6 to 20.
## Pitch is one of two fixed angles: low (35 degrees) and high (55 degrees).
## The camera looks from north of the player, so walls, roofs and trees between
## that camera position and the player are faded or skipped.

const DISTANCE_MIN := 6.0
const DISTANCE_MAX := 20.0
const DISTANCE_DEFAULT := 12.0
const PITCH_ANGLES := {"low": 35.0, "high": 55.0}
const PITCH_DEFAULT := "low"
const OCCLUDER_TILES := ["wall", "wall_top", "roof", "tree"]
const WALL_TOP_LOW := 0.18
const WALL_TOP_HIGH := 0.24


static func clamp_distance(value: Variant) -> float:
	if typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT:
		return DISTANCE_DEFAULT
	var number := float(value)
	if not is_finite(number):
		return DISTANCE_DEFAULT
	return clampf(number, DISTANCE_MIN, DISTANCE_MAX)


static func clamp_pitch(value: Variant) -> String:
	if typeof(value) == TYPE_STRING:
		var key := String(value)
		return key if PITCH_ANGLES.has(key) else PITCH_DEFAULT
	if typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT:
		var number := float(value)
		if is_finite(number):
			var low := float(PITCH_ANGLES["low"])
			var high := float(PITCH_ANGLES["high"])
			return "low" if absf(number - low) <= absf(number - high) else "high"
	return PITCH_DEFAULT


static func pitch_degrees(pitch: Variant) -> float:
	return float(PITCH_ANGLES.get(clamp_pitch(pitch), PITCH_ANGLES[PITCH_DEFAULT]))


## Smaller distance brings the camera closer and makes the map larger on screen.
## The default distance gives a scale of 1.0 so the old view stays the same.
static func distance_scale(distance: Variant) -> float:
	return DISTANCE_DEFAULT / clamp_distance(distance)


## The camera position on the map plane, north of the player by the chosen
## distance and pitch. It is the single input for the occlusion function.
static func camera_position(player_pos: Vector2, distance: Variant, pitch: Variant) -> Vector2:
	var angle := deg_to_rad(pitch_degrees(pitch))
	var behind := clamp_distance(distance) * cos(angle)
	return Vector2(player_pos.x, player_pos.y - behind)


## Pixel-snapped screen origin for a follow camera that keeps the player in
## view. The whole origin is rounded down once, so nearby tile edges do not
## jitter. When the whole map fits, the map stays centered like before.
static func follow_origin(
	player_tile: Vector2,
	tile_size: float,
	view_size: Vector2,
	map_size: Vector2i
) -> Vector2:
	if tile_size <= 0.0 or map_size.x <= 0 or map_size.y <= 0:
		return Vector2.ZERO
	var map_pixels := Vector2(map_size.x, map_size.y) * tile_size
	var player_pixels := (player_tile + Vector2(0.5, 0.5)) * tile_size
	var center := player_pixels
	if map_pixels.x <= view_size.x:
		center.x = map_pixels.x * 0.5
	else:
		center.x = clampf(player_pixels.x, view_size.x * 0.5, map_pixels.x - view_size.x * 0.5)
	if map_pixels.y <= view_size.y:
		center.y = map_pixels.y * 0.5
	else:
		center.y = clampf(player_pixels.y, view_size.y * 0.5, map_pixels.y - view_size.y * 0.5)
	return (view_size * 0.5 - center).floor()


static func is_occluder(tile_name: String) -> bool:
	return OCCLUDER_TILES.has(tile_name)


## The one function that decides what is hidden from a camera position. It
## walks the line from the camera to the player and returns the occluder tiles
## on that line, sorted row by row. The player's own tile is never hidden.
static func occluded_tiles(camera_pos: Vector2, player_pos: Vector2, occluders: Array) -> Array:
	var lookup := {}
	for raw: Variant in occluders:
		var tile := Vector2i(-1, -1)
		if raw is Vector2i:
			tile = raw
		elif raw is Vector2:
			var point: Vector2 = raw
			tile = Vector2i(int(floor(point.x)), int(floor(point.y)))
		if tile.x >= 0 and tile.y >= 0:
			lookup[tile] = true
	if lookup.is_empty():
		return []
	var camera_cell := Vector2i(int(floor(camera_pos.x)), int(floor(camera_pos.y)))
	var player_cell := Vector2i(int(floor(player_pos.x)), int(floor(player_pos.y)))
	var seen := {}
	var steps := 256
	for i in range(steps + 1):
		var t := float(i) / float(steps)
		var point := camera_pos.lerp(player_pos, t)
		var cell := Vector2i(int(floor(point.x)), int(floor(point.y)))
		if cell == player_cell or cell == camera_cell:
			continue
		if lookup.has(cell) and not seen.has(cell):
			seen[cell] = true
	var out: Array = []
	for cell: Variant in seen:
		out.append(cell)
	out.sort()
	return out


## How much of a wall tile is its top face. The high angle looks down more, so
## the top face is taller.
static func wall_top_ratio(pitch: Variant) -> float:
	return WALL_TOP_HIGH if clamp_pitch(pitch) == "high" else WALL_TOP_LOW
