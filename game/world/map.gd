extends RefCounted
## A tile map read from a text file. One character per tile, and the legend is
## in the same file, so a map is one text file a person can edit.
##
##   # name: town
##   # time: day
##   # mark: 16 13
##   # gate: 19 29
##   # rest: 14 14
##   # creature: 12 2
##   # legend: . ground
##   # legend: # wall
##   # map
##   ....
##
## A character with no legend line is reported once and drawn as void. It is
## never guessed, so a typo shows up as a hole, not as a wall.
##
## Walkable tiles: ground, road, pavement, grass and door. Everything else stops
## a walk: wall, wall_top, water, window, lamp, car, bench, bin, fence, sign and
## void.

const WALKABLE := ["ground", "road", "pavement", "grass", "door"]

var name := ""
var time := "day"
var mark := Vector2i(-1, -1)
## The gate tile where this map meets the other map, or (-1, -1) with none.
var gate := Vector2i(-1, -1)
## The town rest tile from # rest: x y, or (-1, -1) with none.
var rest := Vector2i(-1, -1)
## Fixed spawn tiles from # creature: x y lines, one per creature spawn.
var creature_spawns: Array = []
var width := 0
var height := 0
## Row by row, the tile name of each cell.
var tiles: Array = []
## The legend: one tile character -> one tile name.
var legend: Dictionary = {}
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
	errors = []
	_unknown = {}
	if not FileAccess.file_exists(path):
		errors.append("no map at " + path)
		return false
	var rows: Array = []
	for raw: String in FileAccess.get_file_as_string(path).split("\n"):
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
	for y in height:
		var row := String(rows[y])
		var line: Array = []
		for x in width:
			line.append(_tile_of(row[x] if x < row.length() else " ", x, y))
		tiles.append(line)
	for spawn: Vector2i in creature_spawns:
		if spawn.x < 0 or spawn.y < 0 or spawn.x >= width or spawn.y >= height:
			errors.append("creature spawn out of bounds at " + str(spawn.x) + "," + str(spawn.y))
		elif not walkable(spawn.x, spawn.y):
			errors.append("creature spawn on a blocked tile at " + str(spawn.x) + "," + str(spawn.y))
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
		if parts.size() == 2:
			mark = Vector2i(int(parts[0]), int(parts[1]))
	elif line.begins_with("gate:"):
		var parts := line.trim_prefix("gate:").strip_edges().split(" ", false)
		if parts.size() == 2:
			gate = Vector2i(int(parts[0]), int(parts[1]))
	elif line.begins_with("rest:"):
		var parts := line.trim_prefix("rest:").strip_edges().split(" ", false)
		if parts.size() == 2:
			rest = Vector2i(int(parts[0]), int(parts[1]))
		else:
			errors.append("bad rest line: " + line)
	elif line.begins_with("creature:"):
		var parts := line.trim_prefix("creature:").strip_edges().split(" ", false)
		if parts.size() == 2:
			creature_spawns.append(Vector2i(int(parts[0]), int(parts[1])))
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
