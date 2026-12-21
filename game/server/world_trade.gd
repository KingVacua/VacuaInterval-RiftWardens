extends RefCounted
## Server-owned per-character inventories and two-player trades.
##
## Each character owns an inventory list of item ids. A trade is between two
## nearby online players. One side offers items, the other may accept, decline
## or change their own side. Any change clears both accepts and marks the offer
## changed, so both sides must accept again. Items move in one step only when
## both accepted the same offer. A drop, a use, leaving, walking out of range
## or the time limit closes the offer and moves nothing.
##
## The total count of each item across both inventories changes only when a
## trade moves items one-for-one, or when a player explicitly drops or uses an
## item outside the trade. A trade step never creates or removes an item.

const RareLimits := preload("res://rpg/rare_limits.gd")
const TRADE_DISTANCE := 4
const TRADE_SECONDS := 30.0
const NO_PLAYER_LINE := "no such player"
const SELF_LINE := "you cannot trade with yourself"
const TOO_FAR_LINE := "that player is too far away"
const NO_ITEM_LINE := "you do not have that item"
const NOT_OPEN_LINE := "that trade is not open"
const SAY_ACCEPT_LINE := "say accept or decline"
const CHANGED_LINE := "one side changed the trade"
const EXPIRED_LINE := "that trade expired"
const ALREADY_OPEN_LINE := "a trade is already open"
const NEED_ITEMS_LINE := "name at least one item"
const OFFERED_LINE := "trade offered"
const ACCEPTED_LINE := "trade accepted"
const COMPLETE_LINE := "trade complete"
const DECLINED_LINE := "trade declined"
const LEFT_LINE := "the trade stopped: a player left"
const INVENTORY_LINE := "the trade stopped: inventory changed"
const WALKED_LINE := "the trade stopped: too far away"
const SERVER_OWNS_ITEMS := "the server holds the items"

## id -> {id, from, to, give, want, from_accepted, to_accepted, changed,
## created, expires}
var offers: Dictionary = {}
## character name -> Array of item ids, with repeats kept as counts
var inventories: Dictionary = {}
var seq := 0
## Loaded rare and mystic caps. Empty means no rare carry cap is active.
var rare_limits: Dictionary = {}


func setup() -> void:
	offers = {}
	inventories = {}
	seq = 0


## The inventory of one character. Missing entries start empty.
func inventory_of(name: String) -> Array:
	if not inventories.has(name):
		inventories[name] = []
	return inventories[name]


## Replaces one character's inventory with clean item ids.
func set_inventory(name: String, list: Variant) -> void:
	var clean: Array = []
	if typeof(list) == TYPE_ARRAY:
		for entry: Variant in list:
			if typeof(entry) == TYPE_STRING and not String(entry).is_empty():
				clean.append(String(entry))
	inventories[name] = clean


func count_item(name: String, item_id: String) -> int:
	var count := 0
	for entry: Variant in inventory_of(name):
		if String(entry) == item_id:
			count += 1
	return count


## True when the inventory holds at least the given multiset of item ids.
func holds(name: String, item_list: Array) -> bool:
	var need := {}
	for entry: Variant in item_list:
		var id := String(entry)
		need[id] = int(need.get(id, 0)) + 1
	for id: Variant in need:
		if count_item(name, String(id)) < int(need[id]):
			return false
	return true


## Removes one occurrence of each listed item. Call only after holds() passes.
func remove_items(name: String, item_list: Array) -> void:
	var inventory: Array = inventory_of(name)
	for entry: Variant in item_list:
		inventory.erase(String(entry))


## The plain refusal line when adding item_list to one held inventory would
## pass a rare or mystic carry cap. Empty means the add is allowed.
func carry_refusal(name: String, item_list: Array) -> String:
	if rare_limits.is_empty():
		return ""
	return RareLimits.add_refusal(inventory_of(name), item_list, rare_limits)


## Adds every item in item_list, or adds none and returns the plain refusal
## line when a rare or mystic carry cap would be passed. Never drops an item.
func add_items(name: String, item_list: Array) -> String:
	var refusal := carry_refusal(name, item_list)
	if not refusal.is_empty():
		return refusal
	var inventory: Array = inventory_of(name)
	for entry: Variant in item_list:
		inventory.append(String(entry))
	return ""


func open_offer(from_name: String, to_name: String, give: Array, now: float) -> Dictionary:
	seq += 1
	var id := "trade-" + str(seq)
	var offer := {
		"id": id,
		"from": from_name,
		"to": to_name,
		"give": give.duplicate(),
		"want": [],
		"from_accepted": false,
		"to_accepted": false,
		"changed": false,
		"created": now,
		"expires": now + TRADE_SECONDS,
	}
	offers[id] = offer
	return offer


## The open offer id that names this player, or an empty string.
func offer_id_for(name: String) -> String:
	for id: Variant in offers:
		var offer: Dictionary = offers[id]
		if String(offer.get("from", "")) == name or String(offer.get("to", "")) == name:
			return String(id)
	return ""


func offer_of(id: String) -> Dictionary:
	if not offers.has(id):
		return {}
	return offers[id]


func remove(id: String) -> void:
	offers.erase(id)


## Sets one side of an offer, clears both accepts and marks it changed.
func change_side(id: String, name: String, item_list: Array) -> Dictionary:
	if not offers.has(id):
		return {}
	var offer: Dictionary = offers[id]
	if String(offer.get("from", "")) == name:
		offer["give"] = item_list.duplicate()
	elif String(offer.get("to", "")) == name:
		offer["want"] = item_list.duplicate()
	else:
		return {}
	offer["from_accepted"] = false
	offer["to_accepted"] = false
	offer["changed"] = true
	return offer


## The small trade state sent to both sides. No inventory of other players.
func state_for(id: String, now: float) -> Dictionary:
	if not offers.has(id):
		return {}
	var offer: Dictionary = offers[id]
	return {
		"id": String(offer.get("id", "")),
		"from": String(offer.get("from", "")),
		"to": String(offer.get("to", "")),
		"give": (offer.get("give", []) as Array).duplicate(),
		"want": (offer.get("want", []) as Array).duplicate(),
		"from_accepted": bool(offer.get("from_accepted", false)),
		"to_accepted": bool(offer.get("to_accepted", false)),
		"changed": bool(offer.get("changed", false)),
		"remaining": maxf(0.0, float(offer.get("expires", now)) - now),
		"open": true,
	}


## Removes every offer at or past its time limit and returns copies.
func expire(now: float) -> Array:
	var out: Array = []
	for id: Variant in offers.keys():
		var offer: Dictionary = offers[id]
		if now >= float(offer.get("expires", 0.0)):
			out.append(offer.duplicate(true))
			offers.erase(id)
	return out


## Removes every offer that names this player.
func close_for(name: String) -> Array:
	var out: Array = []
	for id: Variant in offers.keys():
		var offer: Dictionary = offers[id]
		if String(offer.get("from", "")) == name or String(offer.get("to", "")) == name:
			out.append(offer.duplicate(true))
			offers.erase(id)
	return out
