extends "res://server/world_rules_base.gd"

## P22: coins, stack limits, preview and one-step swap in the trade rules.
func start(path: String, save_path := "") -> bool:
	var ok: bool = super.start(path, save_path)
	if ok and trade != null:
		trade.shop = shop
	return ok

# gdlint: disable=max-returns
func _trade_deliver(offer: Dictionary, line: String, closed := false) -> Dictionary:
	var body := {}
	body["trade"] = {} if closed else trade.state_for(String(offer.get("id", "")), now_time)
	if not line.is_empty():
		body["trade_line"] = line
		var plain_notice := [
			WorldTrade.OFFERED_LINE,
			WorldTrade.ACCEPTED_LINE,
			WorldTrade.COMPLETE_LINE,
			WorldTrade.DECLINED_LINE,
			WorldTrade.LEFT_LINE,
			WorldTrade.WALKED_LINE,
		]
		if not plain_notice.has(line):
			body["refused"] = line
	var deliver := {}
	for who: String in [String(offer.get("from", "")), String(offer.get("to", ""))]:
		if players.has(who) and bool(players[who].get("online", false)):
			deliver[who] = body.duplicate(true)
	return deliver


## Removes one open offer and tells both sides. Pending mode is for a server
## tick or leave; direct mode returns the delivery for the action answer.

func _trade_coins_from_payload(payload: Dictionary) -> Dictionary:
	if not payload.has("coins") or typeof(payload.get("coins", null)) == TYPE_NIL:
		return {"ok": true, "amount": 0, "line": ""}
	var raw: Variant = payload.get("coins", null)
	var amount := 0
	if typeof(raw) == TYPE_INT:
		amount = int(raw)
	elif typeof(raw) == TYPE_FLOAT:
		var value := float(raw)
		if not is_finite(value) or value != floorf(value):
			return {"ok": false, "amount": 0, "line": WorldTrade.COINS_WHOLE_LINE}
		amount = int(value)
	else:
		return {"ok": false, "amount": 0, "line": WorldTrade.COINS_WHOLE_LINE}
	if amount < 0:
		return {"ok": false, "amount": 0, "line": WorldTrade.COINS_NEGATIVE_LINE}
	if amount > WorldTrade.MAX_TRADE_COINS:
		return {"ok": false, "amount": 0, "line": WorldTrade.COINS_TOO_LARGE_LINE}
	return {"ok": true, "amount": amount, "line": ""}


# gdlint: disable=max-returns

func _trade_offer(name: String, payload: Dictionary) -> Dictionary:
	var target := ""
	if typeof(payload.get("target", null)) == TYPE_STRING:
		target = _clean_plain(String(payload.get("target", "")))
	if target.length() > MAX_NAME:
		return _no_change(name, WorldTrade.NO_PLAYER_LINE)
	if target.is_empty() or target == name:
		return _no_change(
			name, WorldTrade.SELF_LINE if target == name else WorldTrade.NO_PLAYER_LINE
		)
	if not players.has(target) or not bool(players[target].get("online", false)):
		return _no_change(name, WorldTrade.NO_PLAYER_LINE)
	if not _within_trade_distance(name, target):
		return _no_change(name, WorldTrade.TOO_FAR_LINE)
	var coin_check := _trade_coins_from_payload(payload)
	if not bool(coin_check.get("ok", false)):
		return _no_change(name, String(coin_check.get("line", "")))
	var coins := int(coin_check.get("amount", 0))
	var list := _trade_items_from_payload(payload)
	if list.is_empty() and coins <= 0:
		return _no_change(name, WorldTrade.NEED_ITEMS_LINE)
	if not trade.holds(name, list):
		return _no_change(name, WorldTrade.NO_ITEM_LINE)
	if coins > 0 and (shop == null or shop.wallet_of(name) < coins):
		return _no_change(name, WorldTrade.NOT_ENOUGH_COINS_LINE)
	if not trade.offer_id_for(name).is_empty() or not trade.offer_id_for(target).is_empty():
		return _no_change(name, WorldTrade.ALREADY_OPEN_LINE)
	var offer: Dictionary = trade.open_offer(name, target, list, now_time, coins)
	_end_rest(target)
	var out := view(name)
	out["trade"] = trade.state_for(String(offer.get("id", "")), now_time)
	out["trade_line"] = WorldTrade.OFFERED_LINE
	return {
		"view": out,
		"changed": false,
		"ignored": "",
		"deliver": _trade_deliver(offer, WorldTrade.OFFERED_LINE),
	}


# gdlint: disable=max-returns

func _trade_answer(name: String, payload: Dictionary, forced := "") -> Dictionary:
	var accept := false
	if forced == "accept":
		accept = true
	elif forced == "decline":
		accept = false
	elif payload.has("accept") and typeof(payload.get("accept", null)) == TYPE_BOOL:
		accept = bool(payload.get("accept", false))
	elif payload.has("decline") and typeof(payload.get("decline", null)) == TYPE_BOOL:
		accept = not bool(payload.get("decline", false))
	else:
		return _no_change(name, WorldTrade.SAY_ACCEPT_LINE)
	var id: String = trade.offer_id_for(name)
	if id.is_empty():
		if _expired_trade_names.has(name):
			return _no_change(name, WorldTrade.EXPIRED_LINE)
		return _no_change(name, WorldTrade.NOT_OPEN_LINE)
	var offer: Dictionary = trade.offer_of(id)
	var stopped := _trade_pair_line(offer)
	if not stopped.is_empty():
		var deliver := _cancel_trade(id, stopped, false)
		return {"view": view(name), "changed": false, "ignored": stopped, "deliver": deliver}
	var own_side := ""
	if String(offer.get("from", "")) == name:
		own_side = "from"
	elif String(offer.get("to", "")) == name:
		own_side = "to"
	else:
		return _no_change(name, WorldTrade.NOT_OPEN_LINE)
	for key: String in ["side", "confirm_side", "as"]:
		if payload.has(key) and typeof(payload.get(key)) == TYPE_STRING:
			var claimed := String(payload.get(key)).strip_edges().to_lower()
			if not claimed.is_empty() and claimed != own_side and claimed != name.to_lower():
				var wrong := _cancel_trade(id, WorldTrade.WRONG_SIDE_LINE, false)
				return {
					"view": view(name),
					"changed": false,
					"ignored": WorldTrade.WRONG_SIDE_LINE,
					"deliver": wrong,
				}
	if not accept:
		var closed := _cancel_trade(id, WorldTrade.DECLINED_LINE, false)
		return {"view": view(name), "changed": false, "ignored": "", "deliver": closed}
	if own_side == "from":
		offer["from_accepted"] = true
	else:
		offer["to_accepted"] = true
	if not (bool(offer.get("from_accepted", false)) and bool(offer.get("to_accepted", false))):
		var state: Dictionary = trade.state_for(id, now_time)
		var deliver := _trade_deliver(offer, WorldTrade.ACCEPTED_LINE, false)
		var out := view(name)
		out["trade"] = state
		out["trade_line"] = WorldTrade.ACCEPTED_LINE
		return {"view": out, "changed": false, "ignored": "", "deliver": deliver}
	var from_name := String(offer.get("from", ""))
	var to_name := String(offer.get("to", ""))
	var give: Array = (offer.get("give", []) as Array).duplicate()
	var want: Array = (offer.get("want", []) as Array).duplicate()
	var coins_give := int(offer.get("coins_give", 0))
	var coins_want := int(offer.get("coins_want", 0))
	if not trade.holds(from_name, give) or not trade.holds(to_name, want):
		var missing := _cancel_trade(id, WorldTrade.NO_ITEM_LINE, false)
		return {
			"view": view(name),
			"changed": false,
			"ignored": WorldTrade.NO_ITEM_LINE,
			"deliver": missing,
		}
	if (coins_give > 0 or coins_want > 0) and (
		shop == null
		or shop.wallet_of(from_name) < coins_give
		or shop.wallet_of(to_name) < coins_want
	):
		var no_coins := _cancel_trade(id, WorldTrade.NOT_ENOUGH_COINS_LINE, false)
		return {
			"view": view(name),
			"changed": false,
			"ignored": WorldTrade.NOT_ENOUGH_COINS_LINE,
			"deliver": no_coins,
		}
	var limits: String = trade.limit_refusal(to_name, give, want)
	if limits.is_empty():
		limits = trade.limit_refusal(from_name, want, give)
	if not limits.is_empty():
		var full := _cancel_trade(id, limits, false)
		return {
			"view": view(name),
			"changed": false,
			"ignored": limits,
			"deliver": full,
		}
	var carry: String = trade.carry_refusal(to_name, give)
	if carry.is_empty():
		carry = trade.carry_refusal(from_name, want)
	if not carry.is_empty():
		var capped := _cancel_trade(id, carry, false)
		return {
			"view": view(name),
			"changed": false,
			"ignored": carry,
			"deliver": capped,
		}
	trade.remove(id)
	trade.remove_items(from_name, give)
	trade.remove_items(to_name, want)
	trade.add_items(to_name, give)
	trade.add_items(from_name, want)
	if shop != null:
		shop.add_wallet(from_name, coins_want - coins_give)
		shop.add_wallet(to_name, coins_give - coins_want)
	var complete := _trade_deliver(offer, WorldTrade.COMPLETE_LINE, true)
	var out := view(name)
	out["trade"] = {}
	out["trade_line"] = WorldTrade.COMPLETE_LINE
	return {
		"view": out,
		"changed": true,
		"ignored": "",
		"deliver": complete,
		"trade_log": WorldTrade.completed_log_line(
			from_name, to_name, give, want, coins_give, coins_want
		),
	}


# gdlint: disable=max-returns

func _trade_change(name: String, payload: Dictionary) -> Dictionary:
	var id: String = trade.offer_id_for(name)
	if id.is_empty():
		if _expired_trade_names.has(name):
			return _no_change(name, WorldTrade.EXPIRED_LINE)
		return _no_change(name, WorldTrade.NOT_OPEN_LINE)
	var offer: Dictionary = trade.offer_of(id)
	var stopped := _trade_pair_line(offer)
	if not stopped.is_empty():
		var deliver := _cancel_trade(id, stopped, false)
		return {"view": view(name), "changed": false, "ignored": stopped, "deliver": deliver}
	var coin_check := _trade_coins_from_payload(payload)
	if not bool(coin_check.get("ok", false)):
		return _no_change(name, String(coin_check.get("line", "")))
	var coins := int(coin_check.get("amount", 0))
	var list := _trade_items_from_payload(payload)
	if list.is_empty() and coins <= 0:
		return _no_change(name, WorldTrade.NEED_ITEMS_LINE)
	if not trade.holds(name, list):
		return _no_change(name, WorldTrade.NO_ITEM_LINE)
	if coins > 0 and (shop == null or shop.wallet_of(name) < coins):
		return _no_change(name, WorldTrade.NOT_ENOUGH_COINS_LINE)
	trade.change_side(id, name, list, coins)
	var state: Dictionary = trade.state_for(id, now_time)
	var deliver := _trade_deliver(offer, WorldTrade.CHANGED_LINE, false)
	var out := view(name)
	out["trade"] = state
	out["trade_line"] = WorldTrade.CHANGED_LINE
	out["refused"] = WorldTrade.CHANGED_LINE
	return {"view": out, "changed": false, "ignored": "", "deliver": deliver}


## True when a character stands within bank reach: 4 tiles from BANK_TILE,
## the same x plus y gap rule as trade.
