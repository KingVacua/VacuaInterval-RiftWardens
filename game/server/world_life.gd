extends RefCounted
## The town life that runs on the server clock with no player needed.
## The server owns the market, the shop stock, the crowd and who is out at
## night. A client receives only small counts and flags and never changes them.
##
## Market: open from 9:00 to 16:59 at tile 13, 13, closed at other hours.
## Crowd: 0 when the market is closed. While open it starts at 1 and grows by
## one every 60 game minutes, up to 6, at the market tile.
## Shop: at tile 27, 13. Stock starts at 2 on day 1 at 6:40. It restocks by 4
## at the set hours 9 and 17, up to 6. It loses 1 every 120 game minutes.
##
## Hours and places are plain and use the existing town map tiles.

const MINUTES_PER_DAY := 1440
const MARKET_OPEN_HOUR := 9
const MARKET_CLOSE_HOUR := 17
const MARKET_OPEN_MINUTE := 540
const MARKET_CLOSE_MINUTE := 1020
const MARKET_TILE := Vector2i(13, 13)
const MAX_CROWD := 6
const CROWD_GROW_MINUTES := 60
const SHOP_TILE := Vector2i(27, 13)
const RESTOCK_HOURS := [9, 17]
const START_STOCK := 2
const RESTOCK_ADD := 4
const SHOP_MAX := 6
const DRAIN_EVERY_MINUTES := 120

## Minutes from day 1, 00:00, as counted by the server clock.
var minute_index := 0
var shop_stock := START_STOCK


## Starts the town life at the server start minute, day 1 at 6:40.
func setup(total_minutes: int) -> void:
	minute_index = total_minutes
	shop_stock = START_STOCK


## Moves the town life clock forward to a total minute from day 1, 00:00.
## Returns true when the shop stock or the market or crowd changed.
func advance(total_minutes: int) -> bool:
	var changed := false
	if total_minutes < minute_index:
		minute_index = total_minutes
		return false
	while minute_index < total_minutes:
		minute_index += 1
		if _step_minute(minute_index):
			changed = true
	return changed


## The small state the server sends: flags and counts only.
func state(minute_value: int) -> Dictionary:
	return {
		"market_open": is_market_open(minute_value),
		"shop_stock": shop_stock,
		"crowd_size": crowd_at(minute_value),
	}


func is_market_open(minute_value: int) -> bool:
	var minute_of_day := clampi(int(minute_value), 0, MINUTES_PER_DAY - 1)
	return minute_of_day >= MARKET_OPEN_MINUTE and minute_of_day < MARKET_CLOSE_MINUTE


func crowd_at(minute_value: int) -> int:
	if not is_market_open(minute_value):
		return 0
	var minute_of_day := clampi(int(minute_value), 0, MINUTES_PER_DAY - 1)
	var elapsed := minute_of_day - MARKET_OPEN_MINUTE
	return mini(MAX_CROWD, 1 + elapsed / CROWD_GROW_MINUTES)


func _step_minute(total_minutes: int) -> bool:
	var minute_of_day := total_minutes % MINUTES_PER_DAY
	var hour_value := minute_of_day / 60
	var minute_part := minute_of_day % 60
	if minute_part != 0:
		return false
	if RESTOCK_HOURS.has(hour_value):
		var next_stock := mini(SHOP_MAX, shop_stock + RESTOCK_ADD)
		if next_stock == shop_stock:
			return false
		shop_stock = next_stock
		return true
	if minute_of_day % DRAIN_EVERY_MINUTES == 0 and shop_stock > 0:
		shop_stock -= 1
		return true
	return false
