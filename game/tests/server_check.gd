extends SceneTree
## Headless check of the world server: authority, two clients, reconnect,
## sequence numbers, turn order and a chapter played to the end.
##
##   godot --headless --path game --script res://tests/server_check.gd
##
## The server and both clients run in this one process. The client's link is a
## direct call, so no socket is opened; the server and client code is the same
## code a real run uses.
##
## Prints "SERVER OK" and exits 0, or lists the failures and exits 1.

const WorldScene := preload("res://server/world.tscn")
const WorldScript := preload("res://server/world.gd")
const WorldScriptWorld := preload("res://server/world_rules.gd")
const ClientScene := preload("res://server/client.tscn")
const NetScript := preload("res://server/net.gd")
const WorldTradeScript := preload("res://server/world_trade.gd")
const CHAPTER := "res://chapters/chapter_01.json"

var failures: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	_test_a_client_cannot_change_a_roll()
	_test_two_clients_see_the_same_die()
	_test_a_dropped_client_comes_back_to_the_same_character()
	_test_a_repeated_message_changes_nothing()
	_test_a_choice_out_of_turn_changes_nothing()
	_test_rate_limit_drops_and_reports()
	_test_new_actions_follow_existing_rate_limit()
	_test_flood_of_commands_closes_with_a_line()
	_test_connection_cap_closes_the_extra()
	_test_bad_lines_are_refused_without_hurting_others()
	_test_trade_completes_under_load()
	_test_say_trade_work_flood_is_rate_limited()
	_test_log_lines_appear_once()
	_test_two_clients_play_to_the_end()
	if failures.is_empty():
		print("SERVER OK")
		quit(0)
		return
	for failure: String in failures:
		printerr("SERVER FAIL: " + failure)
	quit(1)


func _fail(line: String) -> void:
	failures.append(line)


func _world():
	var world = WorldScene.instantiate()
	world.listen = false
	world.store_data = false
	world.chapter_path = CHAPTER
	root.add_child(world)
	if world.rules == null:
		_fail("the world did not start")
	return world


## A client with no accounts: it sits at the seat `name` directly, the way the
## old anonymous hello put it there. Everything after this goes through the
## same `request` path a real client uses.
func _client(world, name: String):
	var client = ClientScene.instantiate()
	client.address = ""
	root.add_child(client)
	client.link = func(message: Dictionary) -> void: world.receive(name, message)
	world.links[name] = client.receive_view
	world.rules.join(name, 0)
	world.links[name].call(world.rules.view(name))
	return client


## Makes a real-path player connection with a client view link, for the limit
## and log tests.
func _join_peer(world, peer: int, name: String):
	world._on_peer_connected(peer)
	var client = ClientScene.instantiate()
	client.address = ""
	root.add_child(client)
	client.link = func(message: Dictionary) -> void: world.request(peer, message)
	world.login_links[peer] = client.receive_login
	world.links[name] = client.receive_view
	world._on_hello(peer, name, NetScript.PROTOCOL_VERSION)
	return client


func _event_count(world, phrase: String) -> int:
	var count := 0
	for line: Variant in world.events:
		if String(line) == phrase:
			count += 1
	return count


func _trade_totals(rules) -> Dictionary:
	var out := {}
	for who: String in ["A", "B"]:
		for entry: Variant in rules.trade.inventory_of(who):
			var id := String(entry)
			out[id] = int(out.get(id, 0)) + 1
	return out


func _test_rate_limit_drops_and_reports() -> void:
	var world = _world()
	world.now_override = 1000.0
	var a = _join_peer(world, 1, "A")
	var seen: Array = []
	world.links["A"] = func(view: Dictionary) -> void:
		seen.append(view)
		a.receive_view(view)
	seen.clear()
	var limit: int = WorldScript.COMMAND_RATE_LIMIT
	for i: int in limit + 5:
		world.request(1, {"action": "who", "payload": {}, "seq": i + 1})
	if seen.size() != limit + 1:
		_fail("the rate limit did not drop the extra commands: " + str(seen.size()))
	var notices := 0
	for view: Dictionary in seen:
		if String(view.get("refused", "")) == WorldScript.RATE_LIMIT_LINE:
			notices += 1
	if notices != 1:
		_fail("the rate limit did not send one plain line: " + str(notices))
	if a.last_refusal != WorldScript.RATE_LIMIT_LINE:
		_fail("the client did not get the rate limit line: " + a.last_refusal)
	if not world._connections.has(1) or world.closed_peers.has(1):
		_fail("the rate limit closed the connection")
	var seq_after := int(world.rules.players["A"].get("seq", 0))
	if seq_after != limit:
		_fail("the rate limit did not drop the extra commands: " + str(seq_after))
	world.now_override += 1.1
	a.last_refusal = ""
	if (
		String(world.request(1, {"action": "who", "payload": {}, "seq": 100}).get("ignored", ""))
		!= ""
	):
		_fail("the connection did not work after the rate window")
	if int(world.rules.players["A"].get("seq", 0)) != 100:
		_fail("the server did not take a command after the rate window")
	a.queue_free()
	world.queue_free()


func _test_new_actions_follow_existing_rate_limit() -> void:
	var world = _world()
	world.now_override = 1500.0
	var a = _join_peer(world, 5, "A")
	var seen: Array = []
	world.links["A"] = func(view: Dictionary) -> void:
		seen.append(view)
		a.receive_view(view)
	seen.clear()
	world.events.clear()
	var limit: int = WorldScript.COMMAND_RATE_LIMIT
	for i: int in limit + 3:
		world.request(5, {"action": "use", "payload": {"id": "missing"}, "seq": i + 1})
	if seen.size() != limit + 1:
		_fail("use spam bypassed the command rate limit: " + str(seen.size()))
	if a.last_refusal != WorldScript.RATE_LIMIT_LINE:
		_fail("use spam did not get the existing rate line: " + a.last_refusal)
	if int(world.rules.players["A"].get("seq", 0)) != limit:
		_fail("use spam was not dropped after the limit: " + str(world.rules.players["A"].get("seq", 0)))
	if world.events.size() > limit + 1:
		_fail("use spam flooded the event log: " + str(world.events.size()))
	if not world._connections.has(5) or world.closed_peers.has(5):
		_fail("use spam below the flood limit closed the connection")
	world.now_override += 1.1
	var exit_answer: Dictionary = world.request(5, {"action": "use_exit", "payload": {"to": "wild"}, "seq": 100})
	if String(exit_answer.get("ignored", "")) != WorldScriptWorld.SERVER_OWNS_AREAS:
		_fail("use_exit spam with a forged destination was not refused: " + str(exit_answer.get("ignored", "")))
	a.queue_free()
	world.queue_free()


func _test_flood_of_commands_closes_with_a_line() -> void:
	var world = _world()
	world.now_override = 2000.0
	world._on_peer_connected(2)
	var lines: Array = []
	world.login_links[2] = func(result: Dictionary) -> void: lines.append(result)
	var closed := [0]
	world.peer_close_links[2] = func() -> void: closed[0] += 1
	for i: int in 1000:
		world.request(2, {"action": "ping", "payload": {}, "seq": i})
	if not world.closed_peers.has(2):
		_fail("a flood did not close the connection")
	if world._connections.has(2):
		_fail("a flooded connection stayed open")
	var flood_lines := 0
	var rate_lines := 0
	for line: Dictionary in lines:
		if String(line.get("line", "")) == WorldScript.FLOOD_CLOSE_LINE:
			flood_lines += 1
		elif String(line.get("line", "")) == WorldScript.RATE_LIMIT_LINE:
			rate_lines += 1
	if flood_lines != 1:
		_fail("a flood sent the wrong number of close lines: " + str(flood_lines))
	if rate_lines != 1:
		_fail("a flood sent the wrong number of rate lines: " + str(rate_lines))
	if lines.size() != 2:
		_fail("a flood sent extra lines: " + str(lines))
	if closed[0] != 1:
		_fail("a flood did not close the test connection once: " + str(closed[0]))
	var alive: Dictionary = world.request(3, {"action": "ping", "payload": {}, "seq": 1})
	if not bool(alive.get("ok", false)):
		_fail("the server stopped after a flood: " + str(alive))
	world.queue_free()


func _test_connection_cap_closes_the_extra() -> void:
	var world = _world()
	if world.max_connections < 8:
		_fail("the default connection cap is not sane: " + str(world.max_connections))
	world.max_connections = 2
	var lines: Array = []
	var closed := [0]
	world.login_links[3] = func(result: Dictionary) -> void: lines.append(result)
	world.peer_close_links[3] = func() -> void: closed[0] += 1
	world._on_peer_connected(1)
	world._on_peer_connected(2)
	world._on_peer_connected(3)
	if world._connections.has(3):
		_fail("a connection over the cap stayed open")
	if not world.closed_peers.has(3):
		_fail("a connection over the cap was not closed")
	if closed[0] != 1:
		_fail("a connection over the cap was not closed once: " + str(closed[0]))
	if lines.size() != 1 or String(lines[0].get("line", "")) != WorldScript.CONNECTION_CAP_LINE:
		_fail("a connection over the cap got the wrong line: " + str(lines))
	if not bool(lines[0].get("ended", false)):
		_fail("a connection over the cap was not sent back to login")
	if not world._connections.has(1) or not world._connections.has(2):
		_fail("a connection over the cap closed an open one")
	world.queue_free()


func _test_bad_lines_are_refused_without_hurting_others() -> void:
	var world = _world()
	world.now_override = 3000.0
	var a = _join_peer(world, 1, "A")
	var b = _join_peer(world, 2, "B")
	var b_seen: Array = []
	world.links["B"] = func(view: Dictionary) -> void:
		b_seen.append(view)
		b.receive_view(view)
	var before := JSON.stringify(world.rules.view("B"))
	var huge: Dictionary = world.request(
		1, {"action": "say", "payload": {"text": "x".repeat(20000)}, "seq": 50}
	)
	if String(huge.get("ignored", "")) != WorldScript.LONG_COMMAND_LINE:
		_fail("a huge command was not refused with the size line: " + str(huge.get("ignored", "")))
	if a.last_refusal != WorldScript.LONG_COMMAND_LINE:
		_fail("the client did not get the size line: " + a.last_refusal)
	var bad_shape: Dictionary = world.request(1, "not a dictionary")
	if String(bad_shape.get("ignored", "")) != WorldScript.BAD_COMMAND_LINE:
		_fail("a wrong message shape was not refused: " + str(bad_shape.get("ignored", "")))
	var bad_payload: Dictionary = world.request(1, {"action": "say", "payload": "wrong", "seq": 51})
	if String(bad_payload.get("ignored", "")) != WorldScript.BAD_COMMAND_LINE:
		_fail("a wrong payload shape was not refused: " + str(bad_payload.get("ignored", "")))
	var empty: Dictionary = world.request(1, {})
	if String(empty.get("ignored", "")) != WorldScript.EMPTY_COMMAND_LINE:
		_fail("an empty body was not refused: " + str(empty.get("ignored", "")))
	var unknown: Dictionary = world.request(1, {"action": "shout", "payload": {}, "seq": 52})
	if String(unknown.get("ignored", "")) != "unknown command":
		_fail("an unknown command was not refused: " + str(unknown.get("ignored", "")))
	var direct_empty: Dictionary = world.receive("A", {})
	if String(direct_empty.get("ignored", "")) != WorldScript.EMPTY_COMMAND_LINE:
		_fail("a direct empty body was not refused: " + str(direct_empty.get("ignored", "")))
	var direct_bad: Dictionary = world.receive("A", [])
	if String(direct_bad.get("ignored", "")) != WorldScript.BAD_COMMAND_LINE:
		_fail("a direct wrong shape was not refused: " + str(direct_bad.get("ignored", "")))
	if JSON.stringify(world.rules.view("B")) != before:
		_fail("a bad line changed another player")
	if not b_seen.is_empty():
		_fail("a bad line sent a view to another player")
	if world.closed_peers.has(1) or not world._connections.has(1):
		_fail("a bad line closed the sender connection")
	if world.rules == null or not world.rules.players.has("A") or not world.rules.players.has("B"):
		_fail("a bad line damaged the running world")
	if (
		String(world.request(1, {"action": "who", "payload": {}, "seq": 100}).get("ignored", ""))
		!= ""
	):
		_fail("the sender could not play after a bad line")
	a.queue_free()
	b.queue_free()
	world.queue_free()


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
		"A", "B", ["item-might"], ["item-wits"], 0, 0, world.rules.now_time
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


func _test_say_trade_work_flood_is_rate_limited() -> void:
	var limit: int = WorldScript.COMMAND_RATE_LIMIT
	# Rapid say: dropped at the rate limit with one line, then conversation works.
	var world = _world()
	world.now_override = 4000.0
	var a = _join_peer(world, 1, "A")
	_join_peer(world, 2, "B")
	var seen: Array = []
	world.links["A"] = func(view: Dictionary) -> void:
		seen.append(view)
		a.receive_view(view)
	seen.clear()
	for i in limit + 5:
		world.request(1, {"action": "say", "payload": {"text": "line " + str(i)}, "seq": i + 1})
	var rate_notices := 0
	var say_events := 0
	for view: Dictionary in seen:
		if String(view.get("refused", "")) == WorldScript.RATE_LIMIT_LINE:
			rate_notices += 1
		for raw_event: Variant in view.get("events", []):
			if typeof(raw_event) == TYPE_DICTIONARY and String((raw_event as Dictionary).get("type", "")) == "say":
				say_events += 1
	if rate_notices != 1:
		_fail("say flood did not get one plain rate line: " + str(rate_notices))
	if a.last_refusal != WorldScript.RATE_LIMIT_LINE:
		_fail("say flood did not show the rate line to the client: " + a.last_refusal)
	if say_events != limit:
		_fail("say flood delivered the wrong number of lines: " + str(say_events))
	if world.closed_peers.has(1) or not world._connections.has(1):
		_fail("say flood closed a connection below the flood limit")
	world.now_override += 2.0
	seen.clear()
	a.last_refusal = ""
	for i in 8:
		world.now_override += 0.05
		var spoken: Dictionary = world.request(
			1, {"action": "say", "payload": {"text": "normal " + str(i)}, "seq": 100 + i}
		)
		if String(spoken.get("ignored", "")) != "":
			_fail("the rate limit blocked normal conversation: " + str(spoken.get("ignored", "")))
	if a.last_refusal == WorldScript.RATE_LIMIT_LINE:
		_fail("normal conversation got a stale rate line: " + a.last_refusal)
	a.queue_free()
	world.queue_free()
	# Rapid trade offers: one plain rate line, the first offer stays valid.
	var trade_world = _world()
	trade_world.now_override = 4200.0
	var trade_a = _join_peer(trade_world, 1, "A")
	_join_peer(trade_world, 2, "B")
	trade_world.rules.trade.set_inventory("A", ["item-might"])
	var trade_seen: Array = []
	trade_world.links["A"] = func(view: Dictionary) -> void:
		trade_seen.append(view)
		trade_a.receive_view(view)
	trade_seen.clear()
	for i in limit + 5:
		trade_world.request(
			1,
			{
				"action": "trade_offer",
				"payload": {"target": "B", "items": ["item-might"]},
				"seq": i + 1,
			}
		)
	var trade_notices := 0
	for view: Dictionary in trade_seen:
		if String(view.get("refused", "")) == WorldScript.RATE_LIMIT_LINE:
			trade_notices += 1
	if trade_notices != 1:
		_fail("trade flood did not get one plain rate line: " + str(trade_notices))
	if trade_a.last_refusal != WorldScript.RATE_LIMIT_LINE:
		_fail("trade flood did not show the rate line to the client: " + trade_a.last_refusal)
	if trade_world.closed_peers.has(1) or not trade_world._connections.has(1):
		_fail("trade flood closed a connection below the flood limit")
	if trade_world.rules.trade.offers.size() != 1:
		_fail("trade flood opened the wrong number of offers: " + str(trade_world.rules.trade.offers.size()))
	trade_world.now_override += 2.0
	var declined: Dictionary = trade_world.request(
		2, {"action": "trade_decline", "payload": {}, "seq": 1}
	)
	if String(declined.get("ignored", "")) != "":
		_fail("a trade after the rate window was refused: " + str(declined.get("ignored", "")))
	trade_a.queue_free()
	trade_world.queue_free()
	# Rapid work: one plain rate line, then work still works after the wait.
	var work_world = _world()
	work_world.now_override = 4400.0
	var work_a = _join_peer(work_world, 1, "A")
	var work_tile: Vector2i = work_world.rules.work_tile()
	work_world.rules.players["A"]["x"] = work_tile.x
	work_world.rules.players["A"]["y"] = work_tile.y
	var work_seen: Array = []
	work_world.links["A"] = func(view: Dictionary) -> void:
		work_seen.append(view)
		work_a.receive_view(view)
	work_seen.clear()
	for i in limit + 5:
		work_world.request(1, {"action": "work", "payload": {}, "seq": i + 1})
	var work_notices := 0
	for view: Dictionary in work_seen:
		if String(view.get("refused", "")) == WorldScript.RATE_LIMIT_LINE:
			work_notices += 1
	if work_notices != 1:
		_fail("work flood did not get one plain rate line: " + str(work_notices))
	if work_a.last_refusal != WorldScript.RATE_LIMIT_LINE:
		_fail("work flood did not show the rate line to the client: " + work_a.last_refusal)
	if work_world.closed_peers.has(1) or not work_world._connections.has(1):
		_fail("work flood closed a connection below the flood limit")
	work_world.now_override += 10.0
	work_a.last_refusal = ""
	var worked: Dictionary = work_world.request(1, {"action": "work", "payload": {}, "seq": 200})
	if String(worked.get("ignored", "")) != "":
		_fail("work after the flood window and wait was refused: " + str(worked.get("ignored", "")))
	work_a.queue_free()
	work_world.queue_free()


func _test_log_lines_appear_once() -> void:
	var world = _world()
	world.now_override = 6000.0
	world.events.clear()
	var a = _join_peer(world, 1, "A")
	if _event_count(world, "player joined") != 1:
		_fail("player joined log did not appear once: " + str(world.events))
	world._on_hello(1, "A", NetScript.PROTOCOL_VERSION)
	if _event_count(world, "player joined") != 1:
		_fail("a repeated hello logged another join: " + str(world.events))
	world.events.clear()
	a.last_refusal = ""
	world.request(1, {"action": "say", "payload": {"text": "x".repeat(20000)}, "seq": 2})
	if _event_count(world, "line refused") != 1:
		_fail("line refused log did not appear once: " + str(world.events))
	world.events.clear()
	world._on_peer_disconnected(1)
	if _event_count(world, "player left") != 1:
		_fail("player left log did not appear once: " + str(world.events))
	world._on_peer_disconnected(1)
	if _event_count(world, "player left") != 1:
		_fail("a second disconnect logged another left: " + str(world.events))
	a.queue_free()
	world.queue_free()


func _advance_to_check(world, client) -> void:
	client.send("advance", {})
	client.send("choose", {"index": 0})
	if String(world.rules.beat_id) != "beat-03":
		_fail("the chapter did not reach the check: " + String(world.rules.beat_id))


func _test_a_client_cannot_change_a_roll() -> void:
	var world = _world()
	var a = _client(world, "A")
	_advance_to_check(world, a)
	world.rules.fixed_die = 2
	a.send("roll", {"role": "vanguard", "die": 6})
	var result: Dictionary = world.rules.check
	if result.is_empty():
		_fail("the server did not roll")
		world.queue_free()
		return
	if int(result["die"]) != 2:
		_fail("the server used the client's die: " + str(result["die"]))
	if int(result["total"]) != 3 + 2:
		_fail("the server did not add the stat to its own die: " + str(result["total"]))
	world.queue_free()


func _test_two_clients_see_the_same_die() -> void:
	var world = _world()
	var a = _client(world, "A")
	var b = _client(world, "B")
	_advance_to_check(world, a)
	world.rules.fixed_die = 5
	a.send("roll", {"role": "vanguard"})
	var one: Dictionary = a.view.get("check", {})
	var other: Dictionary = b.view.get("check", {})
	if one.is_empty() or other.is_empty():
		_fail("one client did not get the roll")
		world.queue_free()
		return
	if int(one["die"]) != int(other["die"]):
		_fail("the two clients see different dice")
	if int(one["total"]) != int(other["total"]):
		_fail("the two clients see different totals")
	if bool(one["pass"]) != bool(other["pass"]):
		_fail("the two clients see different results")
	world.queue_free()


func _test_a_dropped_client_comes_back_to_the_same_character() -> void:
	var world = _world()
	var a = _client(world, "A")
	a.send("act", {})
	a.send("advance", {})
	a.send("choose", {"index": 0})
	a.send("act", {})
	world.rules.fixed_die = 6
	a.send("roll", {"role": "vanguard"})
	a.send("advance", {})
	a.send("act", {})
	var before := JSON.stringify(world.rules.party["characters"]["vanguard"])
	var health := JSON.stringify(world.rules.party["health"])
	var items := JSON.stringify(world.rules.party["items"])
	var journal := JSON.stringify(a.view.get("journal", []))
	if journal == "[]":
		_fail("the character has no journal before the drop")
	world.rules.leave("A")
	world.links.erase("A")
	a.queue_free()
	var again = _client(world, "A")
	if JSON.stringify(world.rules.party["characters"]["vanguard"]) != before:
		_fail("the character changed on reconnect")
	if JSON.stringify(world.rules.party["health"]) != health:
		_fail("health changed on reconnect")
	if JSON.stringify(world.rules.party["items"]) != items:
		_fail("items changed on reconnect")
	if String(again.view.get("role", "")) != "vanguard":
		_fail("the player came back as another role")
	if JSON.stringify(again.view.get("journal", [])) != journal:
		_fail("the journal did not come back")
	world.queue_free()


func _test_a_repeated_message_changes_nothing() -> void:
	var world = _world()
	var a = _client(world, "A")
	a.send("act", {})
	var after := JSON.stringify(world.rules.party)
	world.receive("A", {"action": "act", "payload": {}, "seq": 2})
	if JSON.stringify(world.rules.party) != after:
		_fail("a repeated sequence number changed the state")
	world.receive("A", {"action": "act", "payload": {}, "seq": 1})
	if JSON.stringify(world.rules.party) != after:
		_fail("a stale sequence number changed the state")
	a.send("act", {})
	if JSON.stringify(world.rules.party) != after:
		_fail("a second act on one page changed the state")
	world.queue_free()


func _test_a_choice_out_of_turn_changes_nothing() -> void:
	var world = _world()
	var a = _client(world, "A")
	var b = _client(world, "B")
	a.send("advance", {})
	if String(world.rules.beat_id) != "beat-02":
		_fail("the chapter is not on the choice page: " + String(world.rules.beat_id))
	var before := JSON.stringify(world.rules.party)
	b.send("choose", {"index": 1})
	if String(world.rules.beat_id) != "beat-02":
		_fail("a choice out of turn moved the chapter")
	if JSON.stringify(world.rules.party) != before:
		_fail("a choice out of turn changed the party")
	world.queue_free()


func _test_two_clients_play_to_the_end() -> void:
	var world = _world()
	var a = _client(world, "A")
	var b = _client(world, "B")
	a.send("act", {})
	b.send("act", {})
	a.send("advance", {})
	a.send("choose", {"index": 0})
	a.send("act", {})
	b.send("act", {})
	world.rules.fixed_die = 6
	a.send("roll", {"role": "vanguard"})
	a.send("advance", {})
	a.send("act", {})
	b.send("act", {})
	a.send("advance", {})
	if not world.rules.finished:
		_fail("the chapter did not end: " + String(world.rules.beat_id))
		world.queue_free()
		return
	if not bool(a.view.get("finished", false)) or not bool(b.view.get("finished", false)):
		_fail("a client did not see the end")
	if a.view.get("journal", []).is_empty():
		_fail("the first client has no journal")
	if not a.reflection_text().contains("WHAT CHANGED YOU"):
		_fail("the first client has no reflection")
	if not b.reflection_text().contains("WHAT CHANGED YOU"):
		_fail("the second client has no reflection")
	if not a.reflection_text().contains("SKILLS THAT ROSE"):
		_fail("the first client's reflection does not name the risen skill")
	world.queue_free()
