extends "res://tests/server_check_base.gd"

func _test_trade_completes_under_load() -> void:
	var world = _world()
	world.now_override = 5000.0
	var a = _join_peer(world, 1, "A")
	var b = _join_peer(world, 2, "B")
	world._on_peer_connected(3)
	world.rules.trade.set_inventory("A", ["item-might"])
	world.rules.trade.set_inventory("B", ["item-wits"])
	var totals_before := _trade_totals(world.rules)
	var offered: Dictionary = world.request(
		1, {"action": "trade_offer", "payload": {"target": "B", "items": ["item-might"]}, "seq": 1}
	)
	if String(offered.get("ignored", "")) != "":
		_fail("the offer under load was refused: " + str(offered.get("ignored", "")))
	for i: int in 400:
		world.request(3, {"action": "ping", "payload": {}, "seq": i})
	if not world.closed_peers.has(3):
		_fail("the load peer flood was not closed")
	var changed: Dictionary = world.request(
		2, {"action": "trade_change", "payload": {"items": ["item-wits"]}, "seq": 1}
	)
	if String(changed.get("ignored", "")) != "":
		_fail("the trade change under load was refused: " + str(changed.get("ignored", "")))
	world.events.clear()
	var one: Dictionary = world.request(
		1, {"action": "trade_accept", "payload": {"accept": true}, "seq": 2}
	)
	if String(one.get("ignored", "")) != "":
		_fail("the first accept under load was refused: " + str(one.get("ignored", "")))
	var two: Dictionary = world.request(
		2, {"action": "trade_accept", "payload": {"accept": true}, "seq": 2}
	)
	if String(two.get("ignored", "")) != "":
		_fail("the second accept under load was refused: " + str(two.get("ignored", "")))
	if _trade_totals(world.rules) != totals_before:
		_fail("the trade under load changed the item totals")
	if (
		world.rules.trade.inventory_of("A") != ["item-wits"]
		or world.rules.trade.inventory_of("B") != ["item-might"]
	):
		_fail(
			(
				"the trade under load did not move exactly: "
				+ str(world.rules.trade.inventory_of("A"))
				+ " / "
				+ str(world.rules.trade.inventory_of("B"))
			)
		)
	var expected_log := WorldTradeScript.completed_log_line(
		"A", "B", ["item-might"], ["item-wits"], 0, 0
	)
	if _event_count(world, expected_log) != 1:
		_fail("the trade completion log did not appear once: " + str(world.events))
	if (
		a.last_trade_line != WorldTradeScript.COMPLETE_LINE
		or b.last_trade_line != WorldTradeScript.COMPLETE_LINE
	):
		_fail("the clients did not see the trade complete under load")
	if not world._connections.has(1) or not world._connections.has(2):
		_fail("the trade under load closed a player connection")
	a.queue_free()
	b.queue_free()
	world.queue_free()
