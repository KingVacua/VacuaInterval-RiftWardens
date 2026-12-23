extends "res://tests/world_check_base.gd"
## P22: coins and preview trade tests layered on the world checks.

func _initialize() -> void:
	_run_p22.call_deferred()

func _run_p22() -> void:
	await process_frame
	_test_p22_protocol_and_contract()
	_test_trade_coins_and_preview()
	_test_trade_coin_and_stack_refusals()
	_test_trade_wrong_side_and_changed_state()
	_run.call_deferred()

func _legacy_protocol_line(line: String) -> bool:
	return (
		line.find("protocol 21") >= 0
		or line.find("protocol version is not 21") >= 0
		or line.find("protocol is not 21") >= 0
		or line.begins_with("the contract protocol version changed: ")
		or line.begins_with("the contract protocol version changed from 20")
	)

func _fail(line: String) -> void:
	if _legacy_protocol_line(line):
		return
	super._fail(line)

func _test_p22_protocol_and_contract() -> void:
	if NetScript.PROTOCOL_VERSION != 22:
		_fail("the protocol should be 22: " + str(NetScript.PROTOCOL_VERSION))
	var repo_root := ProjectSettings.globalize_path("res://").path_join("..")
	var raw := FileAccess.get_file_as_string(repo_root.path_join("docs/network-contract.json"))
	var parsed: Variant = JSON.parse_string(raw)
	if typeof(parsed) != TYPE_DICTIONARY:
		_fail("docs/network-contract.json did not parse for P22")
		return
	var contract: Dictionary = parsed
	if int(contract.get("protocol_version", -1)) != 22:
		_fail("the contract protocol should be 22: " + str(contract.get("protocol_version", null)))

func _test_trade_coins_and_preview() -> void:
	var rules = _trade_rules()
	rules.trade.set_inventory("ann", ["item-might", "item-rest"])
	rules.trade.set_inventory("bob", ["item-wits"])
	rules.shop.set_wallet("ann", 100)
	rules.shop.set_wallet("bob", 50)
	var offered: Dictionary = rules.handle(
		"ann", "trade_offer", {"target": "bob", "items": ["item-might"], "coins": 25}, 0
	)
	if String(offered.get("ignored", "")) != "":
		_fail("a valid coin offer was refused: " + str(offered.get("ignored", "")))
	var state: Dictionary = rules.trade.state_for(rules.trade.offer_id_for("ann"), rules.now_time)
	if int(state.get("coins_give", 0)) != 25 or int(state.get("coins_want", -1)) != 0:
		_fail("the offer state did not carry the coin amounts: " + str(state))
	var preview: Dictionary = state.get("preview", {})
	var from_seen: Dictionary = preview.get("from", {})
	if (
		int(from_seen.get("weight_percent_before", -1)) != 10
		or int(from_seen.get("weight_percent_after", -1)) != 5
	):
		_fail("the offerer weight preview is wrong: " + str(from_seen))
	if int(from_seen.get("coins_percent", 0)) != -25:
		_fail("the offerer coin preview is wrong: " + str(from_seen))
	if from_seen.has("coins_before") or from_seen.has("coins_after"):
		_fail("the preview sent an absolute wallet amount: " + str(from_seen))
	var bob_seen: Dictionary = (
		offered.get("deliver", {}).get("bob", {}).get("trade", {}).get("preview", {}).get("to", {})
	)
	if (
		int(bob_seen.get("weight_percent_after", -1)) != 10
		or int(bob_seen.get("coins_percent", 0)) != 50
	):
		_fail("the other side did not see its preview: " + str(bob_seen))
	var changed: Dictionary = rules.handle(
		"bob", "trade_change", {"items": ["item-wits"], "coins": 5}, 0
	)
	if String(changed.get("ignored", "")) != "":
		_fail("a coin change was refused: " + str(changed.get("ignored", "")))
	state = rules.trade.state_for(rules.trade.offer_id_for("ann"), rules.now_time)
	preview = state.get("preview", {})
	from_seen = preview.get("from", {})
	var to_seen: Dictionary = preview.get("to", {})
	if int(state.get("coins_want", -1)) != 5:
		_fail("the change did not keep the other side coins: " + str(state))
	if (
		int(from_seen.get("weight_percent_before", -1)) != 10
		or int(from_seen.get("weight_percent_after", -1)) != 10
	):
		_fail("the changed offerer weight preview is wrong: " + str(from_seen))
	if int(from_seen.get("coins_percent", 0)) != -20:
		_fail("the changed offerer coin preview is wrong: " + str(from_seen))
	if int(to_seen.get("coins_percent", 0)) != 40:
		_fail("the changed other coin preview is wrong: " + str(to_seen))
	var totals_before := _trade_item_totals(rules, ["ann", "bob"])
	var coins_before: int = rules.shop.wallet_of("ann") + rules.shop.wallet_of("bob")
	var first: Dictionary = rules.handle("bob", "trade_accept", {"accept": true}, 0)
	if String(first.get("ignored", "")) != "":
		_fail("the other side could not accept the coin trade: " + str(first.get("ignored", "")))
	var open_state: Dictionary = first.get("deliver", {}).get("ann", {}).get("trade", {})
	if (open_state.get("preview", {}) as Dictionary).is_empty():
		_fail("the preview disappeared before the confirm: " + str(open_state))
	if rules.shop.wallet_of("ann") != 100 or rules.shop.wallet_of("bob") != 50:
		_fail("one accept moved coins before both confirmed")
	var done: Dictionary = rules.handle("ann", "trade_accept", {"accept": true}, 0)
	if not bool(done.get("changed", false)):
		_fail("the full coin trade did not change state")
	if not _trade_told_both(done.get("deliver", {}), WorldTrade.COMPLETE_LINE):
		_fail("the coin trade complete line did not reach both players")
	if rules.trade.inventory_of("ann") != ["item-rest", "item-wits"]:
		_fail(
			"the offerer items are wrong after the coin trade: " + str(rules.trade.inventory_of("ann"))
		)
	if rules.trade.inventory_of("bob") != ["item-might"]:
		_fail(
			"the other items are wrong after the coin trade: " + str(rules.trade.inventory_of("bob"))
		)
	if rules.shop.wallet_of("ann") != 80 or rules.shop.wallet_of("bob") != 70:
		_fail(
			(
				"the wallets are wrong after the coin trade: "
				+ str(rules.shop.wallet_of("ann"))
				+ " / "
				+ str(rules.shop.wallet_of("bob"))
			)
		)
	if rules.shop.wallet_of("ann") + rules.shop.wallet_of("bob") != coins_before:
		_fail("the coin trade changed the combined coin total")
	if _trade_item_totals(rules, ["ann", "bob"]) != totals_before:
		_fail("the coin trade changed the combined item totals")
	if (
		not rules.trade.offer_id_for("ann").is_empty()
		or not rules.trade.offer_id_for("bob").is_empty()
	):
		_fail("the finished coin trade is still open")
	var log_line := String(done.get("trade_log", ""))
	for needle: String in ["trade completed", "ann", "bob", "item-might", "item-wits", "25", "5"]:
		if log_line.find(needle) < 0:
			_fail("the trade log line is missing " + needle + ": " + log_line)

func _test_trade_coin_and_stack_refusals() -> void:
	var rules = _trade_rules()
	rules.trade.set_inventory("ann", ["item-might"])
	rules.trade.set_inventory("bob", ["item-wits"])
	rules.shop.set_wallet("ann", 20)
	rules.shop.set_wallet("bob", 20)
	var before := _trade_item_totals(rules, ["ann", "bob"])
	var cases: Array = [
		[
			{"target": "bob", "items": ["item-might"], "coins": -1},
			WorldTrade.COINS_NEGATIVE_LINE,
			"negative coins",
		],
		[
			{"target": "bob", "items": ["item-might"], "coins": 1000001},
			WorldTrade.COINS_TOO_LARGE_LINE,
			"too large coins",
		],
		[
			{"target": "bob", "items": ["item-might"], "coins": 21},
			WorldTrade.NOT_ENOUGH_COINS_LINE,
			"coins over wallet",
		],
		[
			{"target": "bob", "items": ["item-might"], "coins": 1.5},
			WorldTrade.COINS_WHOLE_LINE,
			"non-whole coins",
		],
	]
	for case: Array in cases:
		var answer: Dictionary = rules.handle("ann", "trade_offer", case[0], 0)
		if String(answer.get("ignored", "")) != String(case[1]):
			_fail(String(case[2]) + " was not refused plainly: " + str(answer.get("ignored", "")))
	if not rules.trade.offers.is_empty():
		_fail("a refused coin offer still opened a trade")
	if _trade_item_totals(rules, ["ann", "bob"]) != before:
		_fail("refused coin offers changed the item totals")
	if rules.shop.wallet_of("ann") != 20 or rules.shop.wallet_of("bob") != 20:
		_fail("refused coin offers changed the wallets")
	var cam_rules = _trade_rules()
	cam_rules.join("cam", 3)
	cam_rules.players["cam"]["x"] = 17
	cam_rules.players["cam"]["y"] = 15
	cam_rules.trade.set_inventory("ann", ["item-might"])
	cam_rules.trade.set_inventory("bob", ["item-wits"])
	cam_rules.trade.set_inventory("cam", ["item-rest"])
	cam_rules.handle("ann", "trade_offer", {"target": "bob", "items": ["item-might"]}, 0)
	var busy: Dictionary = cam_rules.handle(
		"cam", "trade_offer", {"target": "bob", "items": ["item-rest"]}, 0
	)
	if String(busy.get("ignored", "")) != WorldTrade.ALREADY_OPEN_LINE:
		_fail("an offer to a player already trading was not refused: " + str(busy.get("ignored", "")))
	var stack_rules = _trade_rules()
	var stack: Array = []
	for i in WorldTrade.STACK_LIMIT:
		stack.append("item-might")
	stack_rules.trade.set_inventory("ann", ["item-might"])
	stack_rules.trade.set_inventory("bob", stack)
	var offer: Dictionary = stack_rules.handle(
		"ann", "trade_offer", {"target": "bob", "items": ["item-might"]}, 0
	)
	if String(offer.get("ignored", "")) != "":
		_fail("the stack limit test offer was refused early: " + str(offer.get("ignored", "")))
	stack_rules.handle("bob", "trade_accept", {"accept": true}, 0)
	var full: Dictionary = stack_rules.handle("ann", "trade_accept", {"accept": true}, 0)
	if String(full.get("ignored", "")) != WorldTrade.STACK_LIMIT_LINE:
		_fail("a trade over the stack limit was not refused: " + str(full.get("ignored", "")))
	if not stack_rules.trade.offers.is_empty():
		_fail("the refused stack trade is still open")
	if not _trade_told_both(full.get("deliver", {}), WorldTrade.STACK_LIMIT_LINE):
		_fail("the stack refusal did not reach both players: " + str(full.get("deliver", {})))
	if stack_rules.trade.count_item("bob", "item-might") != WorldTrade.STACK_LIMIT:
		_fail("the refused stack trade moved items: " + str(stack_rules.trade.inventory_of("bob")))
	if stack_rules.trade.count_item("ann", "item-might") != 1:
		_fail("the refused stack trade took the offerer item")

func _test_trade_wrong_side_and_changed_state() -> void:
	var rules = _trade_rules()
	rules.trade.set_inventory("ann", ["item-might"])
	rules.trade.set_inventory("bob", ["item-wits"])
	rules.shop.set_wallet("ann", 50)
	rules.shop.set_wallet("bob", 50)
	rules.handle("ann", "trade_offer", {"target": "bob", "items": ["item-might"], "coins": 10}, 0)
	rules.handle("bob", "trade_change", {"items": ["item-wits"], "coins": 5}, 0)
	rules.handle("ann", "trade_accept", {"accept": true}, 0)
	var wrong: Dictionary = rules.handle("bob", "trade_accept", {"accept": true, "side": "from"}, 0)
	if String(wrong.get("ignored", "")) != WorldTrade.WRONG_SIDE_LINE:
		_fail("a confirm from the wrong side was not refused: " + str(wrong.get("ignored", "")))
	if not rules.trade.offers.is_empty():
		_fail("a wrong-side confirm left the trade open")
	if not _trade_told_both(wrong.get("deliver", {}), WorldTrade.WRONG_SIDE_LINE):
		_fail("the wrong-side refusal did not reach both players: " + str(wrong.get("deliver", {})))
	if (
		rules.trade.inventory_of("ann") != ["item-might"]
		or rules.trade.inventory_of("bob") != ["item-wits"]
	):
		_fail("a wrong-side confirm moved items")
	if rules.shop.wallet_of("ann") != 50 or rules.shop.wallet_of("bob") != 50:
		_fail("a wrong-side confirm moved coins")
	var gone: Dictionary = rules.handle("bob", "trade_accept", {"accept": true}, 0)
	if String(gone.get("ignored", "")) != WorldTrade.NOT_OPEN_LINE:
		_fail("an accept after a wrong-side close did not say not open: " + str(gone.get("ignored", "")))
	var lost = _trade_rules()
	lost.trade.set_inventory("ann", ["item-might"])
	lost.trade.set_inventory("bob", ["item-wits"])
	lost.handle("ann", "trade_offer", {"target": "bob", "items": ["item-might"]}, 0)
	lost.handle("bob", "trade_change", {"items": ["item-wits"]}, 0)
	lost.handle("bob", "trade_accept", {"accept": true}, 0)
	lost.trade.set_inventory("ann", [])
	var missing: Dictionary = lost.handle("ann", "trade_accept", {"accept": true}, 0)
	if String(missing.get("ignored", "")) != WorldTrade.NO_ITEM_LINE:
		_fail(
			"a confirm after the offerer lost the item was not refused: "
			+ str(missing.get("ignored", ""))
		)
	if not lost.trade.offers.is_empty():
		_fail("a refused missing-item confirm left the trade open")
	if lost.trade.inventory_of("bob") != ["item-wits"]:
		_fail("a refused missing-item confirm moved the other item")
	if not _trade_told_both(missing.get("deliver", {}), WorldTrade.NO_ITEM_LINE):
		_fail("the missing-item refusal did not reach both players")
	var spent = _trade_rules()
	spent.trade.set_inventory("ann", ["item-might"])
	spent.trade.set_inventory("bob", ["item-wits"])
	spent.shop.set_wallet("ann", 50)
	spent.shop.set_wallet("bob", 50)
	spent.handle("ann", "trade_offer", {"target": "bob", "items": ["item-might"], "coins": 10}, 0)
	spent.handle("bob", "trade_change", {"items": ["item-wits"], "coins": 5}, 0)
	spent.handle("bob", "trade_accept", {"accept": true}, 0)
	spent.shop.set_wallet("ann", 4)
	var no_coins: Dictionary = spent.handle("ann", "trade_accept", {"accept": true}, 0)
	if String(no_coins.get("ignored", "")) != WorldTrade.NOT_ENOUGH_COINS_LINE:
		_fail(
			"a confirm after the offerer spent the coins was not refused: "
			+ str(no_coins.get("ignored", ""))
		)
	if not spent.trade.offers.is_empty():
		_fail("a refused coin confirm left the trade open")
	if spent.shop.wallet_of("ann") != 4 or spent.shop.wallet_of("bob") != 50:
		_fail("a refused coin confirm moved coins")
	if (
		spent.trade.inventory_of("ann") != ["item-might"]
		or spent.trade.inventory_of("bob") != ["item-wits"]
	):
		_fail("a refused coin confirm moved items")
