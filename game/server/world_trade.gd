extends RefCounted
## Server-owned per-character inventories and two-player trades.
##
## Each character owns an inventory list of item ids. A trade is between two
## nearby online players. Each side offers items and coins. The server holds
## both offers, checks both sides still own the items and coins, checks the
## stack and held limits, and moves everything in one step only when both sides
## accepted the same offer. Any change clears both accepts and marks the offer
## changed, so both sides must accept again. A wrong-side confirm, a missing
## item or coin, a full stack, a drop, a use, leaving, walking out of range or
## the time limit closes the offer and moves nothing.
##
## The total count of each item across both inventories changes only when a
## trade moves items one-for-one, or when a player explicitly drops or uses an
## item outside the trade. A trade step never creates or removes an item. The
## total coins across both wallets change only when a player buys or sells at
## the shop. A trade step never creates or removes coins.

const RareLimits := preload("res://rpg/rare_limits.gd")
const WorldGround := preload("res://server/world_ground.gd")
const TRADE_DISTANCE := 4
const TRADE_SECONDS := 30.0
## Most copies of one item one held inventory can carry. Placeholder value for
## Jermont to tune; a trade that would pass it is refused and moves nothing.
const STACK_LIMIT := 10
## Largest coin amount one side may offer in a trade.
const MAX_TRADE_COINS := 1000000
const NO_PLAYER_LINE := "no such player"
const SELF_LINE := "you cannot trade with yourself"
const TOO_FAR_LINE := "that player is too far away"
const NO_ITEM_LINE := "you do not have that item"
const NOT_OPEN_LINE := "that trade is not open"
const SAY_ACCEPT_LINE := "say accept or decline"
const CHANGED_LINE := "one side changed the trade"
const EXPIRED_LINE := "that trade expired"
const ALREADY_OPEN_LINE := "a trade is already open"
const NEED_ITEMS_LINE := "name at least one item or coins"
const OFFERED_LINE := "trade offered"
const ACCEPTED_LINE := "trade accepted"
const COMPLETE_LINE := "trade complete"
const DECLINED_LINE := "trade declined"
const LEFT_LINE := "the trade stopped: a player left"
const INVENTORY_LINE := "the trade stopped: inventory changed"
const WALKED_LINE := "the trade stopped: too far away"
const SERVER_OWNS_ITEMS := "the server holds the items"
const STACK_LIMIT_LINE := "that would put a stack over its limit"
const NO_ROOM_LINE := "no room"
const COINS_NEGATIVE_LINE := "coins cannot be negative"
const COINS_WHOLE_LINE := "coins must be a whole number"
const COINS_TOO_LARGE_LINE := "coins amount is too large"
const NOT_ENOUGH_COINS_LINE := "not enough coins"
const WRONG_SIDE_LINE := "that is not your side of the trade"
## A side changed after that side accepted the current offer.
const SIDE_CHANGED_LINE := "trade refused: your side changed after you accepted"
const YOUR_SIDE_CHANGED_LINE := SIDE_CHANGED_LINE
## The same finished offer can never be applied a second time.
const DOUBLE_APPLY_LINE := "trade refused: that offer was already applied"
const OFFER_APPLIED_LINE := DOUBLE_APPLY_LINE
## Two open offers may never touch the same item.
const ITEM_CONFLICT_LINE := "trade refused: that item is already in another trade"
const ITEM_IN_OTHER_TRADE_LINE := ITEM_CONFLICT_LINE
## A player died or was jailed while the offer was open.
const DEAD_LINE := "trade refused: a player died"
const JAILED_LINE := "trade refused: a player was jailed"

## id -> {id, from, to, give, want, coins_give, coins_want, from_accepted,
## to_accepted, from_snapshot, to_snapshot, changed, created, expires}
var offers: Dictionary = {}
## Offer ids that already moved items and coins. Kept so a repeat cannot apply.
var completed: Dictionary = {}
## Character name -> the last finished offer id that named that character.
var last_completed: Dictionary = {}
## character name -> Array of item ids, with repeats kept as counts
var inventories: Dictionary = {}
var seq := 0
## Loaded rare and mystic caps. Empty means no rare carry cap is active.
var rare_limits: Dictionary = {}
## The server shop owns the wallets. A null shop means the preview shows 0.
var shop = null


func setup() -> void:
	offers = {}
	completed = {}
	last_completed = {}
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


func _count_in(list: Array, item_id: String) -> int:
	var count := 0
	for entry: Variant in list:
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


## The plain refusal line when taking out `outgoing` and adding `incoming`
## would pass the held count limit or the per-item stack limit. Empty means
## the move is allowed.
func limit_refusal(name: String, incoming: Array, outgoing: Array) -> String:
	var total := inventory_of(name).size() - outgoing.size() + incoming.size()
	if total > WorldGround.MAX_HELD_ITEMS:
		return NO_ROOM_LINE
	var incoming_counts := {}
	for entry: Variant in incoming:
		var id := String(entry)
		incoming_counts[id] = int(incoming_counts.get(id, 0)) + 1
	for raw_id: Variant in incoming_counts:
		var id := String(raw_id)
		var after := (
			count_item(name, id)
			- _count_in(outgoing, id)
			+ int(incoming_counts.get(raw_id, 0))
		)
		if after > STACK_LIMIT:
			return STACK_LIMIT_LINE
	return ""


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


func _wallet_of(name: String) -> int:
	if shop != null and shop.has_method("wallet_of"):
		return int(shop.wallet_of(name))
	return 0


func _coins_percent(before: int, after: int) -> int:
	if before <= 0:
		return 100 if after > before else 0
	return roundi(100.0 * float(after - before) / float(before))


func _preview_side(
	name: String, weight_before: int, weight_after: int, coins_before: int, coins_after: int
) -> Dictionary:
	var held_cap := maxi(1, WorldGround.MAX_HELD_ITEMS)
	return {
		"name": name,
		"weight_before": weight_before,
		"weight_after": weight_after,
		"weight_percent_before": roundi(100.0 * float(weight_before) / float(held_cap)),
		"weight_percent_after": roundi(100.0 * float(weight_after) / float(held_cap)),
		"weight_change_percent": roundi(
			100.0 * float(weight_after - weight_before) / float(held_cap)
		),
		"coins_percent": _coins_percent(coins_before, coins_after),
	}


## What the open deal does to each side's carried weight and coins, computed
## from the current inventories and wallets before either side confirms.
func _preview_for(offer: Dictionary) -> Dictionary:
	var from_name := String(offer.get("from", ""))
	var to_name := String(offer.get("to", ""))
	var give: Array = offer.get("give", [])
	var want: Array = offer.get("want", [])
	var coins_give := int(offer.get("coins_give", 0))
	var coins_want := int(offer.get("coins_want", 0))
	var from_weight_before := inventory_of(from_name).size()
	var to_weight_before := inventory_of(to_name).size()
	var from_weight_after := maxi(0, from_weight_before - give.size() + want.size())
	var to_weight_after := maxi(0, to_weight_before - want.size() + give.size())
	var from_coins_before := _wallet_of(from_name)
	var to_coins_before := _wallet_of(to_name)
	var from_coins_after := from_coins_before - coins_give + coins_want
	var to_coins_after := to_coins_before - coins_want + coins_give
	return {
		"from": _preview_side(
			from_name,
			from_weight_before,
			from_weight_after,
			from_coins_before,
			from_coins_after
		),
		"to": _preview_side(
			to_name, to_weight_before, to_weight_after, to_coins_before, to_coins_after
		),
	}


## The current inventory and coin count of one player, used to detect a side
## change after that side accepted.
func snapshot_of(name: String) -> Dictionary:
	return {
		"inventory": inventory_of(name).duplicate(),
		"coins": _wallet_of(name),
	}


## True when an open offer would touch an item or player already in another
## open offer. The excluded id lets a change ignore its own open offer.
func conflicts_with_other(
	id: String, from_name: String, to_name: String, item_list: Array
) -> bool:
	for other_id: Variant in offers:
		if String(other_id) == id:
			continue
		var other: Dictionary = offers[other_id]
		if (
			String(other.get("from", "")) == from_name
			or String(other.get("to", "")) == to_name
			or String(other.get("from", "")) == to_name
			or String(other.get("to", "")) == from_name
		):
			return true
		var claimed: Array = []
		claimed.append_array(other.get("give", []))
		claimed.append_array(other.get("want", []))
		for entry: Variant in item_list:
			if claimed.has(String(entry)):
				return true
	return false


## Records one side's acceptance together with the exact side it accepted.
func mark_accepted(id: String, name: String) -> bool:
	if not offers.has(id):
		return false
	var offer: Dictionary = offers[id]
	if String(offer.get("from", "")) == name:
		offer["from_accepted"] = true
		offer["from_snapshot"] = snapshot_of(name)
		return true
	if String(offer.get("to", "")) == name:
		offer["to_accepted"] = true
		offer["to_snapshot"] = snapshot_of(name)
		return true
	return false


## True when either accepted side's inventory or coins changed since it
## accepted. A missing snapshot is not treated as a change.
func side_changed_after_accept(offer: Dictionary) -> bool:
	for side: String in ["from", "to"]:
		var raw: Variant = offer.get(side + "_snapshot", null)
		if typeof(raw) != TYPE_DICTIONARY or (raw as Dictionary).is_empty():
			continue
		var snapshot: Dictionary = raw
		var name := String(offer.get(side, ""))
		if inventory_of(name) != snapshot.get("inventory", []):
			return true
		if _wallet_of(name) != int(snapshot.get("coins", 0)):
			return true
	return false


## Keeps one applied offer so a repeat apply can never move anything again.
func record_completed(offer: Dictionary) -> void:
	var id := String(offer.get("id", ""))
	if id.is_empty():
		return
	completed[id] = offer.duplicate(true)
	for who: String in [String(offer.get("from", "")), String(offer.get("to", ""))]:
		if not who.is_empty():
			last_completed[who] = id


func was_applied(id: String) -> bool:
	return completed.has(id)


## The last finished offer that named this player, or {}.
func last_completed_offer(name: String) -> Dictionary:
	var id := String(last_completed.get(name, ""))
	if id.is_empty() or not completed.has(id):
		return {}
	return completed[id]


func open_offer(
	from_name: String, to_name: String, give: Array, now: float, coins_give := 0
) -> Dictionary:
	seq += 1
	var id := "trade-" + str(seq)
	var offer := {
		"id": id,
		"from": from_name,
		"to": to_name,
		"give": give.duplicate(),
		"want": [],
		"coins_give": maxi(0, coins_give),
		"coins_want": 0,
		"from_accepted": false,
		"to_accepted": false,
		"changed": false,
		"created": now,
		"expires": now + TRADE_SECONDS,
	}
	last_completed.erase(from_name)
	last_completed.erase(to_name)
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


## Sets one side's items and coins, clears both accepts and marks it changed.
func change_side(id: String, name: String, item_list: Array, coins := 0) -> Dictionary:
	if not offers.has(id):
		return {}
	var offer: Dictionary = offers[id]
	if String(offer.get("from", "")) == name:
		offer["give"] = item_list.duplicate()
		offer["coins_give"] = maxi(0, coins)
	elif String(offer.get("to", "")) == name:
		offer["want"] = item_list.duplicate()
		offer["coins_want"] = maxi(0, coins)
	else:
		return {}
	offer["from_accepted"] = false
	offer["to_accepted"] = false
	offer.erase("from_snapshot")
	offer.erase("to_snapshot")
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
		"coins_give": int(offer.get("coins_give", 0)),
		"coins_want": int(offer.get("coins_want", 0)),
		"preview": _preview_for(offer),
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


static func _log_items(list: Array) -> String:
	if list.is_empty():
		return "no items"
	var parts := PackedStringArray()
	for entry: Variant in list:
		parts.append(String(entry))
	return ", ".join(parts)


static func _log_time(when: float) -> String:
	if when > 0.0:
		return Time.get_datetime_string_from_unix_time(int(when), true)
	return Time.get_datetime_string_from_system(true)


static func _log_sides(
	from_name: String,
	to_name: String,
	give: Array,
	want: Array,
	coins_give: int,
	coins_want: int
) -> String:
	return (
		from_name
		+ " gives "
		+ _log_items(give)
		+ " and "
		+ str(coins_give)
		+ " coins; "
		+ to_name
		+ " gives "
		+ _log_items(want)
		+ " and "
		+ str(coins_want)
		+ " coins"
	)


## One plain server log line for a completed trade. It names both characters,
## both sides, the time and the result. It never includes a password, a session
## key or any account secret.
static func completed_log_line(
	from_name: String,
	to_name: String,
	give: Array,
	want: Array,
	coins_give: int,
	coins_want: int,
	when := -1.0
) -> String:
	return (
		"trade completed at "
		+ _log_time(when)
		+ ": "
		+ _log_sides(from_name, to_name, give, want, coins_give, coins_want)
	)


## One plain server log line for a refused trade. It names both characters,
## both sides, the time and the refusal result in one line.
static func refused_log_line(
	from_name: String,
	to_name: String,
	give: Array,
	want: Array,
	coins_give: int,
	coins_want: int,
	reason: String,
	when := -1.0
) -> String:
	var why := reason if not reason.is_empty() else "trade refused"
	return (
		"trade refused at "
		+ _log_time(when)
		+ ": "
		+ _log_sides(from_name, to_name, give, want, coins_give, coins_want)
		+ "; reason: "
		+ why
	)
