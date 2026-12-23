extends RefCounted
## Server-owned town shop wallet, restock table and shop view text.
##
## The shop sits at the existing shop tile 27, 13 in town and uses the existing
## server shop stock in server/world_life.gd. The currency name, starting wallet
## amount and every buy and sell price live only in game/world/shop.json, so
## Jermont can tune them without touching this script. A character can trade
## within the same 4-tile reach as trade (sum of the x and y gaps).
##
## The restock table game/tables/shop_restock.json holds, for each item the
## shop sells, how many units come back at one restock and how many seconds
## between restocks, plus the stock cap. Restock runs on read of the shop and
## on a shop trade, driven by an injected clock function. There is no timer and
## no wall clock read here: the caller passes `now` into restock().
##
## Each character owns one wallet amount. It is saved with the character under
## `wallet` beside `inventory` and `bank`, and it survives relog and restart.
## The shop stock is world state like the rest of town life and is not saved
## with a character. A client never sets a wallet, a price or a stock count.

const CONFIG_PATH := "res://world/shop.json"
const RESTOCK_PATH := "res://tables/shop_restock.json"
const STATE_NAME := "shop_state.json"
const SHOP_DISTANCE := 4
const SHOPKEEPER_ID := "shopkeeper"
const SHOPKEEPER_NAME := "shopkeeper"
const SHOPKEEPER_TILE := Vector2i(27, 12)
const SHOPKEEPER_GREETING := "Welcome to the shop. I buy and sell goods."
const NO_SHOP_LINE := "not near the shop"
const NOT_ENOUGH_MONEY_LINE := "not enough money"
const NO_STOCK_LINE := "shop has none in stock"
const ONLY_STOCK_PREFIX := "the shop has only "
const NO_ITEM_LINE := "you do not carry that"
const UNKNOWN_ITEM_LINE := "unknown item"
const BAD_COUNT_LINE := "the count must be one or more"
const NO_TALK_LINE := "there is no one here to talk to"
const FIELD := "wallet"

## character name -> whole wallet amount
var wallets: Dictionary = {}
## The wallet amount a character with no saved wallet starts with.
var default_wallet := 0
## item id -> last known good restock clock time in seconds, from the
## injected clock. A backwards clock jump leaves this at the last good time.
var _restock_at: Dictionary = {}


static func load_config(path := CONFIG_PATH) -> Dictionary:
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		return {}
	var data: Variant = JSON.parse_string(text)
	if typeof(data) != TYPE_DICTIONARY:
		return {}
	return data


## A whole number from JSON, or -1 when the value is not a whole number.
static func _whole(raw: Variant) -> int:
	if typeof(raw) == TYPE_INT:
		return int(raw)
	if typeof(raw) == TYPE_FLOAT:
		var number := float(raw)
		if is_finite(number) and number == floor(number):
			return int(number)
	return -1


static func load_restock(path := RESTOCK_PATH) -> Dictionary:
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		return {}
	var data: Variant = JSON.parse_string(text)
	if typeof(data) != TYPE_DICTIONARY:
		return {}
	return data


static func restock_max(table: Dictionary) -> int:
	return maxi(0, _whole(table.get("max_stock", 0)))


static func restock_rows(table: Dictionary) -> Dictionary:
	var raw: Variant = table.get("items", {})
	if typeof(raw) != TYPE_DICTIONARY:
		return {}
	return raw


static func restock_row(table: Dictionary, item_id: String) -> Dictionary:
	var raw: Variant = restock_rows(table).get(item_id, {})
	if typeof(raw) != TYPE_DICTIONARY:
		return {}
	return raw


## What is wrong with the restock table. An empty list means it can be used.
static func validate_restock(table: Dictionary, config: Dictionary, items: Dictionary) -> Array:
	var errors: Array = []
	if table.is_empty():
		errors.append("shop restock table is missing or invalid: " + RESTOCK_PATH)
		return errors
	if not String(table.get("note", "")).begins_with("PLACEHOLDER:"):
		errors.append("shop restock table note is not a placeholder")
	if _whole(table.get("max_stock", -1)) <= 0:
		errors.append("shop restock table has a bad max_stock")
	var rows := restock_rows(table)
	if rows.is_empty():
		errors.append("shop restock table has no items")
	var stock_ids := item_ids(config)
	for raw_id: Variant in stock_ids:
		var item_id := String(raw_id)
		if not rows.has(item_id):
			errors.append("shop restock table has no row for item: " + item_id)
	for raw_id: Variant in rows:
		var item_id := String(raw_id)
		if not stock_ids.has(item_id):
			errors.append("shop restock table names an item the shop does not sell: " + item_id)
		if not items.has(item_id):
			errors.append("shop restock table names an unknown item: " + item_id)
		var raw_row: Variant = rows[raw_id]
		if typeof(raw_row) != TYPE_DICTIONARY:
			errors.append("shop restock table row is not a dictionary: " + item_id)
			continue
		var row: Dictionary = raw_row
		for side: String in ["units", "seconds"]:
			if _whole(row.get(side, -1)) < 1:
				errors.append(
					"shop restock table has a bad " + side + " value for item: " + item_id
				)
	return errors


static func currency_name(config: Dictionary) -> String:
	return String(config.get("currency_name", ""))


static func starting_wallet(config: Dictionary) -> int:
	return maxi(0, _whole(config.get("starting_wallet", 0)))


static func items_table(config: Dictionary) -> Dictionary:
	var raw: Variant = config.get("items", {})
	if typeof(raw) != TYPE_DICTIONARY:
		return {}
	return raw


static func item_ids(config: Dictionary) -> Array:
	return items_table(config).keys()


static func has_item(config: Dictionary, item_id: String) -> bool:
	return not item_id.is_empty() and items_table(config).has(item_id)


static func buy_price(config: Dictionary, item_id: String) -> int:
	var row: Variant = items_table(config).get(item_id, {})
	if typeof(row) != TYPE_DICTIONARY:
		return 0
	return maxi(0, _whole((row as Dictionary).get("buy", 0)))


static func sell_price(config: Dictionary, item_id: String) -> int:
	var row: Variant = items_table(config).get(item_id, {})
	if typeof(row) != TYPE_DICTIONARY:
		return 0
	return maxi(0, _whole((row as Dictionary).get("sell", 0)))


## What is wrong with the data file. An empty list means the file can be used.
static func validate(config: Dictionary, items: Dictionary) -> Array:
	var errors: Array = []
	if config.is_empty():
		errors.append("shop config is missing or invalid: " + CONFIG_PATH)
		return errors
	if not String(config.get("note", "")).begins_with("PLACEHOLDER:"):
		errors.append("shop config note is not a placeholder")
	var raw_currency: Variant = config.get("currency_name", null)
	if typeof(raw_currency) != TYPE_STRING or String(raw_currency).strip_edges().is_empty():
		errors.append("shop config has no currency_name")
	if not config.has("starting_wallet") or _whole(config.get("starting_wallet", -1)) < 0:
		errors.append("shop config has a bad starting_wallet")
	var table := items_table(config)
	if table.is_empty():
		errors.append("shop config has no items")
	for raw_id: Variant in items:
		var item_id := String(raw_id)
		if not table.has(item_id):
			errors.append("shop config has no price for item: " + item_id)
	for raw_id: Variant in table:
		var item_id := String(raw_id)
		if not items.has(item_id):
			errors.append("shop config names an unknown item: " + item_id)
		var raw_row: Variant = table[raw_id]
		if typeof(raw_row) != TYPE_DICTIONARY:
			errors.append("shop config item row is not a dictionary: " + item_id)
			continue
		var row: Dictionary = raw_row
		for side: String in ["buy", "sell"]:
			if not row.has(side) or _whole(row.get(side, -1)) < 0:
				errors.append("shop config has a bad " + side + " price for item: " + item_id)
	return errors


func setup(starting := 0) -> void:
	wallets = {}
	default_wallet = maxi(0, starting)
	_restock_at = {}


## Brings shared stock forward for the restock table at clock time `now`.
## Each item adds `units` for every full `seconds` interval since its last
## known good restock time. The first call for an item sets its start time and
## adds nothing. A backwards clock jump adds nothing and keeps the last known
## good time. Stock never passes the table max_stock and never goes negative.
## Returns the new stock, whether it changed and one refill row per item that
## actually gained stock: {item, units}. The clock is passed in; nothing here
## reads a wall clock.
func restock(stock: int, now: float, table: Dictionary, item_list: Array) -> Dictionary:
	var cap := restock_max(table)
	var current := clampi(stock, 0, maxi(cap, 0))
	var refills: Array = []
	if cap <= 0 or table.is_empty():
		return {"stock": current, "changed": false, "refills": refills}
	var due: Array = []
	for raw_id: Variant in item_list:
		var item_id := String(raw_id)
		var row := restock_row(table, item_id)
		if row.is_empty():
			continue
		var units := _whole(row.get("units", 0))
		var seconds := _whole(row.get("seconds", 0))
		if units <= 0 or seconds <= 0:
			continue
		if not _restock_at.has(item_id):
			_restock_at[item_id] = now
			continue
		var last := float(_restock_at[item_id])
		if now < last:
			continue
		var steps := int(floor((now - last) / float(seconds)))
		if steps <= 0:
			continue
		_restock_at[item_id] = last + float(steps * seconds)
		due.append({"item": item_id, "units": steps * units})
	for raw_row: Variant in due:
		if current >= cap:
			break
		var entry: Dictionary = raw_row
		var gain := mini(cap - current, int(entry.get("units", 0)))
		if gain <= 0:
			continue
		current += gain
		refills.append({"item": String(entry.get("item", "")), "units": gain})
	return {"stock": current, "changed": current != clampi(stock, 0, maxi(cap, 0)), "refills": refills}


## One short plain line for a shop restock announcement.
static func restock_line(item_id: String, units: int) -> String:
	return "shop restocked " + item_id + " x" + str(maxi(1, units))


## The wallet amount of one character. Missing entries start at the configured
## starting amount, so an old save with no wallet gets the placeholder start.
func wallet_of(name: String) -> int:
	if not wallets.has(name):
		wallets[name] = default_wallet
	return int(wallets[name])


## Replaces one character's wallet amount with a server-cleaned nonnegative one.
func set_wallet(name: String, amount: int) -> void:
	wallets[name] = maxi(0, amount)


## Adds a signed whole amount to one wallet and returns the new amount.
func add_wallet(name: String, delta: int) -> int:
	var next := maxi(0, wallet_of(name) + delta)
	wallets[name] = next
	return next


## Restores a saved wallet amount from a character document. An old save with
## no wallet starts at the configured default. A negative or malformed saved
## wallet loads at 0 and never creates money or a negative wallet.
func load_wallet(name: String, raw: Variant) -> void:
	var amount := default_wallet
	if typeof(raw) != TYPE_NIL:
		amount = _whole(raw)
		if amount < 0:
			amount = 0
	wallets[name] = amount


## A copy of the restock clock state for the shop view. Each entry is item id
## to the last known good restock time in seconds from the injected clock.
func restock_state() -> Dictionary:
	return _restock_at.duplicate(true)


## Whole seconds until the next restock of one item. It reads the same table,
## clock time, stock cap and restock clock state that restock() uses, so the
## shop view never drifts from the refill. Returns 0 when the item is at the
## stock cap or has no usable restock row. A backwards clock jump reports the
## wait from the last known good time, as restock() does. Nothing here reads a
## wall clock.
static func restock_wait(
	item_id: String, table: Dictionary, now: float, stock: int, restock_at: Dictionary
) -> int:
	var cap := restock_max(table)
	if cap <= 0 or table.is_empty() or stock >= cap:
		return 0
	var row := restock_row(table, item_id)
	if row.is_empty():
		return 0
	var units := _whole(row.get("units", 0))
	var seconds := _whole(row.get("seconds", 0))
	if units <= 0 or seconds <= 0:
		return 0
	var last := now
	if restock_at.has(item_id):
		last = float(restock_at[item_id])
	if now <= last:
		return maxi(1, int(ceil(float(seconds) - (now - last))))
	var steps := int(ceil((now - last) / float(seconds)))
	var next_at := last + float(steps * seconds)
	return maxi(0, int(ceil(next_at - now)))


## The small shop view for one viewing player: shop state and that player's own
## wallet only. No other player's wallet can ever be placed here. Each row
## carries restock_in (whole seconds until the next unit, 0 at the cap or with
## no restock row) and one short plain wait line, also in lines and text. The
## wait comes from the same table, now and restock state the refill uses.
static func build_view(
	wallet: int, currency: String, stock: int, max_stock: int, config: Dictionary,
	table: Dictionary = {}, now: float = 0.0, restock_at: Dictionary = {}
) -> Dictionary:
	var rows: Array = []
	var lines: Array = []
	lines.append("Wallet: " + str(wallet) + " " + currency + ".")
	lines.append("Shop stock: " + str(stock) + " of " + str(max_stock) + ".")
	for raw_id: Variant in item_ids(config):
		var item_id := String(raw_id)
		var buy := buy_price(config, item_id)
		var sell := sell_price(config, item_id)
		var line := item_id + ": buy " + str(buy) + ", sell " + str(sell) + "."
		var wait := restock_wait(item_id, table, now, stock, restock_at)
		var wait_line := item_id + ": "
		if wait > 0:
			wait_line += "back in " + str(wait) + " s."
		elif stock >= max_stock and max_stock > 0:
			wait_line += "at cap."
		else:
			wait_line += "full."
		rows.append({
			"item": item_id,
			"buy": buy,
			"sell": sell,
			"restock_in": wait,
			"line": line,
			"restock_line": wait_line,
		})
		lines.append(line)
		lines.append(wait_line)
	return {
		"currency": currency,
		"wallet": wallet,
		"stock": stock,
		"max_stock": max_stock,
		"rows": rows,
		"lines": lines,
		"text": "\n".join(PackedStringArray(lines)),
	}


## The fixed shopkeeper view. The tile comes from the server only; the client
## draws the keeper where this view says.
static func shopkeeper_view(config: Dictionary = {}) -> Dictionary:
	return {
		"id": SHOPKEEPER_ID,
		"name": SHOPKEEPER_NAME,
		"x": SHOPKEEPER_TILE.x,
		"y": SHOPKEEPER_TILE.y,
		"activity": SHOPKEEPER_ID,
		"greeting": SHOPKEEPER_GREETING,
		"text": shopkeeper_text(config),
	}


## The short greeting and the list of what the shop sells, from the one shop
## config table.
static func shopkeeper_text(config: Dictionary) -> String:
	var lines: Array = [SHOPKEEPER_GREETING, "For sale:"]
	var currency := currency_name(config)
	for raw_id: Variant in item_ids(config):
		var item_id := String(raw_id)
		lines.append(
			item_id + ": buy " + str(buy_price(config, item_id)) + " " + currency + "."
		)
	return "\n".join(PackedStringArray(lines))


## Plain refusal when the shop has some stock but less than the count asked.
static func only_stock_line(available: int) -> String:
	return ONLY_STOCK_PREFIX + str(maxi(0, available)) + " of that"


static func buy_line(item_id: String, price: int, currency: String, count := 1) -> String:
	if count == 1:
		return "you buy " + item_id + " for " + str(price) + " " + currency
	return "you buy " + str(count) + " " + item_id + " for " + str(price) + " " + currency


static func sell_line(item_id: String, price: int, currency: String, count := 1) -> String:
	if count == 1:
		return "you sell " + item_id + " for " + str(price) + " " + currency
	return "you sell " + str(count) + " " + item_id + " for " + str(price) + " " + currency
