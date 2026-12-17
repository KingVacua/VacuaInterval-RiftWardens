extends RefCounted
## Server-owned ground piles on map tiles, one set of tiles per map.
##
## Each tile holds up to MAX_PILES_PER_TILE piles. A pile is one existing item
## id and a whole count. Two piles of the same item on the same tile merge into
## one pile; different items on one tile stay separate piles. Ground piles are
## world state: they last while the server runs, are not saved with a character
## and any player on that tile on that map can take them. A transfer moves
## items one-for-one, so it never creates or destroys an item.
##
## The client receives the piles as a flat list of plain entries with the tile
## and the item id and count only. No owner or character name sits in the view.
## The optional map id defaults to the town map, so old callers keep their
## meaning.

const TOWN_MAP := "town"
const MAX_PILES_PER_TILE := 8
## A character can hold at most this many item copies in held inventory. There
## was no existing held count limit in the game, so this one named limit is the
## "no room" rule for take. Banked items are not held and do not count.
const MAX_HELD_ITEMS := 20
const NO_ITEM_LINE := "you do not have that item"
const NOT_NUMBER_LINE := "not a number"
const NOTHING_LINE := "nothing here to take"
const TILE_FULL_LINE := "the tile is full"
const NO_ROOM_LINE := "no room"
const DROP_PREFIX := "you drop "
const TAKE_PREFIX := "you take "

## Vector2i tile -> Array of {item: String, count: int} in pile order for the
## town map. Kept for callers of the original single-map API.
var tiles: Dictionary = {}
## map id -> (Vector2i tile -> Array of {item: String, count: int})
var maps: Dictionary = {}


func setup() -> void:
	tiles = {}
	maps = {}


func _map_tiles(map_id := TOWN_MAP) -> Dictionary:
	var key := map_id if not map_id.is_empty() else TOWN_MAP
	if not maps.has(key):
		maps[key] = {}
	if key == TOWN_MAP:
		tiles = maps[key]
	return maps[key]


func _piles(tile: Vector2i, map_id := TOWN_MAP) -> Array:
	var store := _map_tiles(map_id)
	if not store.has(tile):
		return []
	return store[tile]


func _ensure(tile: Vector2i, map_id := TOWN_MAP) -> Array:
	var store := _map_tiles(map_id)
	if not store.has(tile):
		store[tile] = []
	return store[tile]


## Copies of the piles on one tile in pile order.
func piles_at(tile: Vector2i, map_id := TOWN_MAP) -> Array:
	return _piles(tile, map_id).duplicate(true)


func pile_count(tile: Vector2i, map_id := TOWN_MAP) -> int:
	return _piles(tile, map_id).size()


func count_at(tile: Vector2i, item_id: String, map_id := TOWN_MAP) -> int:
	for pile: Dictionary in _piles(tile, map_id):
		if String(pile.get("item", "")) == item_id:
			return int(pile.get("count", 0))
	return 0


## True when a drop of this item can land on the tile: the item already has a
## pile there to merge into, or the tile has fewer than MAX_PILES_PER_TILE piles.
func can_add(tile: Vector2i, item_id: String, map_id := TOWN_MAP) -> bool:
	if item_id.is_empty():
		return false
	if count_at(tile, item_id, map_id) > 0:
		return true
	return _piles(tile, map_id).size() < MAX_PILES_PER_TILE


## Adds whole copies to a pile, merging with the same item or adding a new pile.
## Returns false and changes nothing when the tile is full of other items.
func add_items(tile: Vector2i, item_id: String, count: int, map_id := TOWN_MAP) -> bool:
	if count <= 0 or item_id.is_empty():
		return false
	var list := _ensure(tile, map_id)
	for pile: Dictionary in list:
		if String(pile.get("item", "")) == item_id:
			pile["count"] = int(pile.get("count", 0)) + count
			return true
	if list.size() >= MAX_PILES_PER_TILE:
		return false
	list.append({"item": item_id, "count": count})
	return true


## Removes up to `count` copies of one item from one tile and returns the number
## removed. A pile that reaches zero is removed; an empty tile leaves the map.
func remove_items(tile: Vector2i, item_id: String, count: int, map_id := TOWN_MAP) -> int:
	if count <= 0 or item_id.is_empty():
		return 0
	var store := _map_tiles(map_id)
	var list := _piles(tile, map_id)
	for index in list.size():
		var pile: Dictionary = list[index]
		if String(pile.get("item", "")) != item_id:
			continue
		var have := int(pile.get("count", 0))
		var moved := mini(count, have)
		var left := have - moved
		if left <= 0:
			list.remove_at(index)
		else:
			pile["count"] = left
		if list.is_empty():
			store.erase(tile)
		return moved
	return 0


## Deterministic plain list for the server view: one entry per pile with the
## tile, item id and count only. Sorted by tile y then x, then pile order.
func view_list(map_id := TOWN_MAP) -> Array:
	var out: Array = []
	var store := _map_tiles(map_id)
	var keys: Array = store.keys()
	keys.sort_custom(_tile_before)
	for tile: Vector2i in keys:
		for pile: Dictionary in store[tile]:
			out.append(
				{
					"x": tile.x,
					"y": tile.y,
					"item": String(pile.get("item", "")),
					"count": int(pile.get("count", 0)),
				}
			)
	return out


func _tile_before(a: Vector2i, b: Vector2i) -> bool:
	if a.y != b.y:
		return a.y < b.y
	return a.x < b.x


static func drop_line(item_id: String, count: int) -> String:
	return DROP_PREFIX + item_id + " x" + str(count)


static func take_line(item_id: String, count: int) -> String:
	return TAKE_PREFIX + item_id + " x" + str(count)
