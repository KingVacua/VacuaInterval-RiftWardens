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
const ClientScene := preload("res://server/client.tscn")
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
