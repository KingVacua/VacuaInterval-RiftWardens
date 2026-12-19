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
const MIN_TILE_SIZE := 4.0
## Keep the player inside the central part of the screen, not at an edge.
const SAFE_MARGIN_FRACTION := 0.10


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


## Tiles are drawn at a whole number of pixels so edges stay hard at every
## camera distance. The size never drops below MIN_TILE_SIZE pixels.
static func whole_tile_size(raw_size: Variant) -> float:
	if typeof(raw_size) != TYPE_INT and typeof(raw_size) != TYPE_FLOAT:
		return MIN_TILE_SIZE
	var number := float(raw_size)
	if not is_finite(number):
		return MIN_TILE_SIZE
	return maxf(MIN_TILE_SIZE, floorf(number))


## The central safe part of the screen for the player. The outer 10% on each
## side is for HUD space and map edges.
static func safe_screen_rect(view_size: Vector2) -> Rect2:
	var margin := view_size * SAFE_MARGIN_FRACTION
	var size := view_size - margin * 2.0
	return Rect2(margin, Vector2(maxf(size.x, 0.0), maxf(size.y, 0.0)))


## The player's one-tile screen rectangle from the snapped camera origin.
static func player_screen_rect(player_tile: Vector2, origin: Vector2, tile_size: float) -> Rect2:
	return Rect2(origin + player_tile * tile_size, Vector2(tile_size, tile_size))


## One tile on screen. With a whole-pixel origin and tile size, every edge is
## on a whole pixel and no tile is drawn across a half pixel.
static func tile_screen_rect(origin: Vector2, tile: Vector2i, tile_size: float) -> Rect2:
	return Rect2(origin + Vector2(tile) * tile_size, Vector2(tile_size, tile_size))


## The camera position on the map plane, north of the player by the chosen
## distance and pitch. It is the single input for the occlusion function.
static func camera_position(player_pos: Vector2, distance: Variant, pitch: Variant) -> Vector2:
	var angle := deg_to_rad(pitch_degrees(pitch))
	var behind := clamp_distance(distance) * cos(angle)
	return Vector2(player_pos.x, player_pos.y - behind)


## Pixel-snapped screen origin for a follow camera that keeps the player in
## view. The whole origin is rounded down once, so nearby tile edges do not
## jitter. When the whole map fits, the map stays centered like before. Near a
## map edge the origin shifts just enough to keep the player inside the safe
## screen area, even if a little background shows beside the map.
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
	var origin := (view_size * 0.5 - center).floor()
	var safe := safe_screen_rect(view_size)
	var tile_origin := player_tile * tile_size
	var low_x := ceilf(safe.position.x - tile_origin.x)
	var high_x := floorf(safe.end.x - tile_origin.x - tile_size)
	var low_y := ceilf(safe.position.y - tile_origin.y)
	var high_y := floorf(safe.end.y - tile_origin.y - tile_size)
	if low_x <= high_x:
		origin.x = clampf(origin.x, low_x, high_x)
	if low_y <= high_y:
		origin.y = clampf(origin.y, low_y, high_y)
	return origin.floor()


static func is_occluder(tile_name: String) -> bool:
	return OCCLUDER_TILES.has(tile_name)


## The one function that decides what is hidden from a camera position. It
## walks the line from the camera to the player and returns the occluder tiles
## on that line, sorted row by row. The player's own tile is never hidden.
## Map occluders are dictionaries {x, y, tile, height}; a tile with no height
## or height zero never hides anything. Plain Vector2i/Vector2 entries stay
## valid for simple callers and count as height one.
static func occluded_tiles(camera_pos: Vector2, player_pos: Vector2, occluders: Array) -> Array:
	var lookup := {}
	for raw: Variant in occluders:
		var tile := Vector2i(-1, -1)
		var height := 1
		if raw is Vector2i:
			tile = raw
		elif raw is Vector2:
			var point: Vector2 = raw
			tile = Vector2i(int(floor(point.x)), int(floor(point.y)))
		elif raw is Dictionary:
			var entry: Dictionary = raw
			tile = Vector2i(int(entry.get("x", -1)), int(entry.get("y", -1)))
			height = int(entry.get("height", 0))
		if tile.x >= 0 and tile.y >= 0 and height > 0:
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
