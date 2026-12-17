extends RefCounted
## Server-owned per-character bank lists.
##
## One bank spot sits on a free town tile near the centre. The tile is in
## `BANK_TILE`; Jermont can move it by changing that one line. A character can
## use the bank when its tile is within the same reach as trade (4 tiles, the
## sum of the x and y gaps). The bank list belongs to that character, is saved
## with the character beside `inventory`, and survives reconnect and restart.
##
## Banked items count as not held. They cannot be traded, used, dropped or
## carried into a fight, and another player cannot read or change them. The
## total of each item across inventory plus bank changes only by server rules.

const BANK_TILE := Vector2i(18, 13)
const BANK_DISTANCE := 4
const NO_BANK_LINE := "no bank here"
const NO_ITEM_LINE := "you do not have that item"
const BANK_NO_ITEM_LINE := "the bank does not have that item"
const NOT_NUMBER_LINE := "not a number"
const EMPTY_LINE := "bank: empty"
const DEPOSIT_PREFIX := "bank: deposited "
const WITHDRAW_PREFIX := "bank: withdrew "

## character name -> Array of item ids, with repeats kept as counts
var banks: Dictionary = {}


func setup() -> void:
	banks = {}


## The bank list of one character. Missing entries start empty.
func bank_of(name: String) -> Array:
	if not banks.has(name):
		banks[name] = []
	return banks[name]


## Replaces one character's bank list with clean item ids.
func set_bank(name: String, list: Variant) -> void:
	var clean: Array = []
	if typeof(list) == TYPE_ARRAY:
		for entry: Variant in list:
			if typeof(entry) == TYPE_STRING and not String(entry).is_empty():
				clean.append(String(entry))
	banks[name] = clean


func count_item(name: String, item_id: String) -> int:
	var count := 0
	for entry: Variant in bank_of(name):
		if String(entry) == item_id:
			count += 1
	return count


func add_items(name: String, item_id: String, count: int) -> void:
	var bank_list: Array = bank_of(name)
	for i in count:
		bank_list.append(item_id)


## Removes `count` occurrences of one item. Call only after count_item() passes.
func remove_items(name: String, item_id: String, count: int) -> void:
	var bank_list: Array = bank_of(name)
	for i in count:
		bank_list.erase(item_id)


## A plain list line: item ids with counts, or `bank: empty`.
func list_line(name: String) -> String:
	var ids: Array = bank_of(name).duplicate()
	if ids.is_empty():
		return EMPTY_LINE
	ids.sort()
	var parts: PackedStringArray = []
	var index := 0
	while index < ids.size():
		var id := String(ids[index])
		var count := 0
		while index < ids.size() and String(ids[index]) == id:
			count += 1
			index += 1
		parts.append(id + " x" + str(count))
	return "bank: " + ", ".join(parts)


func deposit_line(item_id: String, count: int) -> String:
	return DEPOSIT_PREFIX + item_id + " x" + str(count)


func withdraw_line(item_id: String, count: int) -> String:
	return WITHDRAW_PREFIX + item_id + " x" + str(count)
