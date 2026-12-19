extends RefCounted
## A tile map read from a text file. One character per tile, and the legend is
## in the same file, so a map is one text file a person can edit.
##
##   # name: town
##   # time: day
##   # mark: 16 13
##   # gate: 19 29
##   # rest: 14 14
##   # creature: [kind id] x y
##   # creature: 12 2
##   # legend: . ground
##   # legend: # wall
##   # legend: R roof
##   # legend: T tree
##   # height: wall 2
##   # height: roof 2
##   # height: tree 3
##   # map
##   ....
##
## Tall tiles (wall, wall_top, roof and tree) must have a positive `# height:`
## field. A map with a tall tile and no height is refused instead of guessed.
## The loaded `occluders` list carries x, y, tile and height for the camera.
##
## A character with no legend line is reported once and drawn as void. It is
## never guessed, so a typo shows up as a hole, not as a wall.
##
## Walkable tiles: ground, road, pavement, grass and door. Everything else stops
## a walk: wall, wall_top, roof, tree, water, window, lamp, car, bench, bin,
## fence, sign and void.

const WALKABLE := ["ground", "road", "pavement", "grass", "door"]
const TALL_TILES := ["wall", "wall_top", "roof", "tree"]
const MAX_TILE_HEIGHT := 16
const MAX_FILE_BYTES := 131072
const MAX_ROWS := 128
const MAX_WIDTH := 128

var name := ""
var time := "day"
var mark := Vector2i(-1, -1)
## The gate tile where this map meets the other map, or (-1, -1) with none.
var gate := Vector2i(-1, -1)
## The town rest tile from # rest: x y, or (-1, -1) with none.
var rest := Vector2i(-1, -1)
## Fixed spawns from # creature: lines, each {x, y, kind}. A line with no
## kind id uses the first kind in creatures.json.
var creature_spawns: Array = []
var width := 0
var height := 0
## Row by row, the tile name of each cell.
var tiles: Array = []
## The legend: one tile character -> one tile name.
var legend: Dictionary = {}
## The height of each tall tile name from `# height:` fields.
var tile_heights: Dictionary = {}
## Every tall tile on the map in reading order: {x, y, tile, height}.
var occluders: Array = []
var errors: Array = []
var _unknown: Dictionary = {}


func load_file(path: String) -> bool:
	name = ""
	time = "day"
	mark = Vector2i(-1, -1)
	gate = Vector2i(-1, -1)
	rest = Vector2i(-1, -1)
	creature_spawns = []
	width = 0
	height = 0
	tiles = []
	legend = {}
	tile_heights = {}
	occluders = []
	errors = []
	_unknown = {}
	if not FileAccess.file_exists(path):
		errors.append("no map at " + path)
		return false
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		errors.append("cannot read map at " + path)
		return false
	if file.get_length() <= 0 or file.get_length() > MAX_FILE_BYTES:
		file.close()
		errors.append("map is empty or too large at " + path)
		return false
	var text := file.get_as_text()
	file.close()
	var rows: Array = []
	for raw: String in text.split("\n"):
		var line := raw.trim_suffix("\r")
		if line.begins_with("#"):
			_read_header(line.trim_prefix("#").strip_edges())
			continue
		if line.strip_edges().is_empty():
			continue
		rows.append(line)
	if rows.is_empty():
		errors.append("the map has no rows")
		return false
	if legend.is_empty():
		errors.append("the map has no legend")
	height = rows.size()
	width = 0
	for row: String in rows:
		width = maxi(width, row.length())
	if height > MAX_ROWS or width > MAX_WIDTH:
		errors.append("the map is too big at " + path + ": " + str(width) + "x" + str(height))
		return false
	if mark.x >= 0 or mark.y >= 0:
		if mark.x < 0 or mark.y < 0 or mark.x >= width or mark.y >= height:
			errors.append("mark tile out of bounds at " + str(mark.x) + "," + str(mark.y))
	if gate.x >= 0 or gate.y >= 0:
		if gate.x < 0 or gate.y < 0 or gate.x >= width or gate.y >= height:
			errors.append("gate tile out of bounds at " + str(gate.x) + "," + str(gate.y))
	for y in height:
		var row := String(rows[y])
		var line: Array = []
		for x in width:
			line.append(_tile_of(row[x] if x < row.length() else " ", x, y))
		tiles.append(line)
	var missing_height := {}
	for y in height:
		for x in width:
			var cell_name := String(tiles[y][x])
			if not TALL_TILES.has(cell_name):
				continue
			var cell_height := int(tile_heights.get(cell_name, 0))
			if cell_height <= 0:
				if not missing_height.has(cell_name):
					missing_height[cell_name] = true
					errors.append(
						"tall tile " + cell_name + " has no height at " + str(x) + "," + str(y)
					)
				continue
			occluders.append({"x": x, "y": y, "tile": cell_name, "height": cell_height})
	for raw_spawn: Variant in creature_spawns:
		var spawn: Dictionary = raw_spawn
		var sx := int(spawn.get("x", -1))
		var sy := int(spawn.get("y", -1))
		if sx < 0 or sy < 0 or sx >= width or sy >= height:
			errors.append("creature spawn out of bounds at " + str(sx) + "," + str(sy))
		elif not walkable(sx, sy):
			errors.append("creature spawn on a blocked tile at " + str(sx) + "," + str(sy))
	if not creature_spawns.is_empty() and name != "wild":
		errors.append("creature spawn line on non-wild map " + name)
	if rest.x >= 0 or rest.y >= 0:
		if rest.x < 0 or rest.y < 0 or rest.x >= width or rest.y >= height:
			errors.append("rest tile out of bounds at " + str(rest.x) + "," + str(rest.y))
		elif not walkable(rest.x, rest.y):
			errors.append("rest tile on a blocked tile at " + str(rest.x) + "," + str(rest.y))
	return errors.is_empty()


func _read_header(line: String) -> void:
	if line.begins_with("legend:"):
		var rest := line.trim_prefix("legend:").strip_edges()
		if rest.length() >= 2:
			legend[rest.substr(0, 1)] = rest.substr(1).strip_edges()
	elif line.begins_with("name:"):
		name = line.trim_prefix("name:").strip_edges()
	elif line.begins_with("time:"):
		time = line.trim_prefix("time:").strip_edges()
	elif line.begins_with("mark:"):
		var parts := line.trim_prefix("mark:").strip_edges().split(" ", false)
		if parts.size() == 2 and parts[0].is_valid_int() and parts[1].is_valid_int():
			mark = Vector2i(int(parts[0]), int(parts[1]))
		else:
			errors.append("bad mark line: " + line)
	elif line.begins_with("gate:"):
		var parts := line.trim_prefix("gate:").strip_edges().split(" ", false)
		if parts.size() == 2 and parts[0].is_valid_int() and parts[1].is_valid_int():
			gate = Vector2i(int(parts[0]), int(parts[1]))
		else:
			errors.append("bad gate line: " + line)
	elif line.begins_with("rest:"):
		var parts := line.trim_prefix("rest:").strip_edges().split(" ", false)
		if parts.size() == 2 and parts[0].is_valid_int() and parts[1].is_valid_int():
			rest = Vector2i(int(parts[0]), int(parts[1]))
		else:
			errors.append("bad rest line: " + line)
	elif line.begins_with("height:"):
		var parts := line.trim_prefix("height:").strip_edges().split(" ", false)
		if parts.size() != 2 or not TALL_TILES.has(parts[0]):
			errors.append("bad height line: " + line)
		elif not parts[1].is_valid_int():
			errors.append("bad height line: " + line)
		else:
			var value := int(parts[1])
			if value <= 0 or value > MAX_TILE_HEIGHT:
				errors.append("bad height for " + parts[0] + ": " + parts[1])
			else:
				tile_heights[parts[0]] = value
	elif line.begins_with("creature:"):
		var parts := line.trim_prefix("creature:").strip_edges().split(" ", false)
		if parts.size() >= 2 and parts[parts.size() - 2].is_valid_int() and parts[parts.size() - 1].is_valid_int():
			var kind_parts := PackedStringArray()
			for i in range(parts.size() - 2):
				kind_parts.append(parts[i])
			creature_spawns.append(
				{
					"x": int(parts[parts.size() - 2]),
					"y": int(parts[parts.size() - 1]),
					"kind": " ".join(kind_parts),
				}
			)
		else:
			errors.append("bad creature spawn line: " + line)


func _tile_of(ch: String, x: int, y: int) -> String:
	if legend.has(ch):
		return String(legend[ch])
	if not _unknown.has(ch):
		_unknown[ch] = true
		errors.append("unknown tile '" + ch + "' at " + str(x) + "," + str(y) + ", drawn as void")
	return "void"


func tile_at(x: int, y: int) -> String:
	if x < 0 or y < 0 or y >= tiles.size() or x >= (tiles[y] as Array).size():
		return "void"
	return String(tiles[y][x])


func walkable(x: int, y: int) -> bool:
	return WALKABLE.has(tile_at(x, y))


## Every tile with this name, as Vector2i, in reading order.
func tiles_of(tile_name: String) -> Array:
	var out: Array = []
	for y in tiles.size():
		var row: Array = tiles[y]
		for x in row.size():
			if String(row[x]) == tile_name:
				out.append(Vector2i(x, y))
	return out


func count(tile_name: String) -> int:
	return tiles_of(tile_name).size()


## The draw order: row by row, and inside a row the ground first, then what
## stands on it, then a player. A thing at row y is drawn after every row above
## it, so a character behind a lamp post (a smaller row) is drawn before the
## post, and a character in front of a fence (a bigger row) is drawn after it.
static func draw_order(items: Array) -> Array:
	var out: Array = items.duplicate()
	out.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			if int(a["y"]) != int(b["y"]):
				return int(a["y"]) < int(b["y"])
			if int(a.get("layer", 1)) != int(b.get("layer", 1)):
				return int(a.get("layer", 1)) < int(b.get("layer", 1))
			return int(a["x"]) < int(b["x"])
	)
	return out
