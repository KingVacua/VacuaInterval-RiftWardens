extends RefCounted
## Rare and mystic item caps: carry cap, world cap and fight effect cap.
##
## The data lives only in game/rpg/rare_limits.json. Every rank and number is
## a placeholder for Jermont to tune without code edits. A bad file stops the
## world start with one plain line. A rare or mystic item over its carry cap
## is refused with one plain line and is never silently dropped.

const PATH := "res://rpg/rare_limits.json"
const FIGHT_ITEMS_PATH := "res://fight/items.json"
const RANKS := ["rare", "mystic"]
const EFFECT_KEYS := ["bonus", "damage", "health", "poise", "defence"]


static func load_config(path := PATH) -> Dictionary:
	return _read_doc(path)


static func load_fight_items(path := FIGHT_ITEMS_PATH) -> Dictionary:
	var data := _read_doc(path)
	var raw: Variant = data.get("items", {})
	if typeof(raw) != TYPE_DICTIONARY:
		return {}
	return (raw as Dictionary).duplicate(true)


static func _read_doc(path: String) -> Dictionary:
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		return {}
	var data: Variant = JSON.parse_string(text)
	if typeof(data) != TYPE_DICTIONARY:
		return {}
	return data


static func _whole(raw: Variant) -> int:
	if typeof(raw) == TYPE_INT:
		return int(raw)
	if typeof(raw) == TYPE_FLOAT:
		var number := float(raw)
		if is_finite(number) and number == floor(number):
			return int(number)
	return -1


static func entries(config: Dictionary) -> Array:
	var raw: Variant = config.get("items", null)
	if typeof(raw) != TYPE_ARRAY:
		return []
	return raw


static func entry_of(config: Dictionary, item_id: String) -> Dictionary:
	for raw: Variant in entries(config):
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var row: Dictionary = raw
		if String(row.get("id", "")) == item_id:
			return row
	return {}


static func rank_of(config: Dictionary, item_id: String) -> String:
	var row := entry_of(config, item_id)
	if row.is_empty():
		return ""
	return String(row.get("rank", ""))


static func carry_cap(config: Dictionary, item_id: String) -> int:
	var row := entry_of(config, item_id)
	if row.is_empty():
		return 0
	return maxi(0, _whole(row.get("carry_max", 0)))


static func world_cap(config: Dictionary, item_id: String) -> int:
	var row := entry_of(config, item_id)
	if row.is_empty():
		return 0
	return maxi(0, _whole(row.get("world_max", 0)))


static func effect_cap(config: Dictionary, item_id: String) -> int:
	var row := entry_of(config, item_id)
	if row.is_empty():
		return 0
	return maxi(0, _whole(row.get("effect_max", 0)))


## The highest single number in one fight effect row. A fight effect may use
## a bonus, damage, health, poise or defence value; the cap is the largest of
## them, never their sum.
static func effect_high(fight_def: Dictionary) -> int:
	var high := 0
	for key: String in EFFECT_KEYS:
		var value := _whole(fight_def.get(key, 0))
		if value > high:
			high = value
	return high


static func carry_line(item_id: String, cap: int) -> String:
	return "carry cap reached: %s allows at most %d carried." % [item_id, cap]


## The plain refusal line when adding item_list to one held inventory would go
## over a rare or mystic carry cap. Empty means the add is allowed.
static func add_refusal(inventory: Array, item_list: Array, config: Dictionary) -> String:
	if config.is_empty() or item_list.is_empty():
		return ""
	var held: Dictionary = {}
	for raw: Variant in inventory:
		var held_id := String(raw)
		held[held_id] = int(held.get(held_id, 0)) + 1
	var incoming: Dictionary = {}
	for raw: Variant in item_list:
		var add_id := String(raw)
		if add_id.is_empty():
			continue
		incoming[add_id] = int(incoming.get(add_id, 0)) + 1
		var cap := carry_cap(config, add_id)
		if cap <= 0:
			continue
		var after := int(held.get(add_id, 0)) + int(incoming[add_id])
		if after > cap:
			return carry_line(add_id, cap)
	return ""


## What is wrong with the data file. An empty list means the file can be used.
## Each refusal line is plain and names the item and its cap where one applies.
static func validate(
	config: Dictionary, items: Dictionary, fight_items: Dictionary, path := PATH
) -> Array:
	var errors: Array = []
	if config.is_empty():
		errors.append("rare limits are missing or invalid: " + path)
		return errors
	var raw_items: Variant = config.get("items", null)
	if typeof(raw_items) != TYPE_ARRAY or (raw_items as Array).is_empty():
		errors.append("rare limits has no items: " + path)
		return errors
	var seen: Dictionary = {}
	for raw_entry: Variant in raw_items as Array:
		if typeof(raw_entry) != TYPE_DICTIONARY:
			errors.append("rare limits entry is not a dictionary")
			continue
		var row: Dictionary = raw_entry
		var raw_id: Variant = row.get("id", null)
		if typeof(raw_id) != TYPE_STRING or String(raw_id).strip_edges().is_empty():
			errors.append("rare limits entry has no item id")
			continue
		var item_id := String(raw_id).strip_edges()
		if seen.has(item_id):
			errors.append("rare limits list an item twice: " + item_id)
			continue
		seen[item_id] = true
		if not items.has(item_id):
			errors.append("rare limits name an unknown item: " + item_id)
			continue
		var raw_rank: Variant = row.get("rank", null)
		var rank := String(raw_rank) if typeof(raw_rank) == TYPE_STRING else ""
		if not RANKS.has(rank):
			errors.append("rare limits item " + item_id + " has unknown rank: " + str(raw_rank))
		for field: String in ["carry_max", "world_max", "effect_max"]:
			if _whole(row.get(field, null)) < 1:
				errors.append("rare limits item " + item_id + " has a bad " + field)
		var fight_raw: Variant = fight_items.get(item_id, null)
		if typeof(fight_raw) != TYPE_DICTIONARY:
			errors.append("rare limits item " + item_id + " has no fight effect")
			continue
		var high := effect_high(fight_raw)
		var cap := _whole(row.get("effect_max", -1))
		if cap >= 1 and high > cap:
			errors.append(
				(
					"rare limits item "
					+ item_id
					+ " fight effect "
					+ str(high)
					+ " is over its cap "
					+ str(cap)
				)
			)
	return errors
