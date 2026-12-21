extends SceneTree
# gdlint: disable=max-file-lines
## Headless check of the server fight authority.
##
##   godot --headless --path game --script res://tests/fight_authority_check.gd
##
## Proves the fixed server tick, every required refusal with one plain line and
## no state change, server-owned shown percents inside 5 to 95, and that two
## local clients on one fight see the same tick and shown percents.
## Prints "FIGHT AUTHORITY: 6 refusals, 0 state changes, ticks equal" and
## "FIGHT AUTHORITY OK" on success.

const Fight := preload("res://fight/fight.gd")
const WorldScene := preload("res://server/world.tscn")
const ClientScene := preload("res://server/client.tscn")
const WorldRulesScript := preload("res://server/world_rules.gd")
const CHAPTER := "res://chapters/chapter_01.json"
const TMP := "user://fight_authority_check_"

var failures: Array = []
var base := ""
var refusals := 0
var state_changes := 0
var ticks_equal := true


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	base = TMP + str(Time.get_ticks_usec())
	if int(WorldRulesScript.FIGHT_TICK_RATE_HZ) != 30:
		_fail("the fight tick rate constant is not 30 Hz: " + str(WorldRulesScript.FIGHT_TICK_RATE_HZ))
	_check_one_fight()
	_remove(base)
	if not failures.is_empty():
		for line: String in failures:
			print("FAIL: " + line)
		quit(1)
		return
	print(
		"FIGHT AUTHORITY: "
		+ str(refusals)
		+ " refusals, "
		+ str(state_changes)
		+ " state changes, "
		+ ("ticks equal" if ticks_equal else "ticks differ")
	)
	print("FIGHT AUTHORITY OK")
	quit(0)


func _fail(message: String) -> void:
	if not failures.has(message):
		failures.append(message)


func _remove(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry := dir.get_next()
	while not entry.is_empty():
		if entry != "." and entry != "..":
			var full := path.path_join(entry)
			if dir.current_is_dir():
				_remove(full)
			else:
				DirAccess.remove_absolute(full)
		entry = dir.get_next()
	dir.list_dir_end()
	DirAccess.remove_absolute(path)


func _world():
	var world = WorldScene.instantiate()
	world.listen = false
	world.chapter_path = CHAPTER
	world.data_path = base + "/data"
	root.add_child(world)
	world.now_override = 1000.0
	if world.rules == null:
		_fail("the world did not start")
	return world


func _account_client(world, peer: int):
	var client = ClientScene.instantiate()
	client.address = ""
	root.add_child(client)
	client.link = func(message: Dictionary) -> void: world.request(peer, message)
	world.login_links[peer] = client.receive_login
	return client


func _sign_in(world, peer: int, email: String, name: String):
	var client = _account_client(world, peer)
	client.send("create_account", {"email": email, "password": "correct horse"})
	client.send("create_character", {"name": name})
	var id := ""
	for entry: Dictionary in client.characters:
		if String(entry.get("name", "")) == name:
			id = String(entry.get("id", ""))
	if id.is_empty():
		_fail("the test character was not made: " + name)
		return client
	client.send("enter", {"character": id})
	return client


func _ask(world, name: String, action: String, payload: Dictionary) -> Dictionary:
	var seq := int(world.rules.players.get(name, {}).get("seq", 0)) + 1
	return world.receive(name, {"action": action, "payload": payload, "seq": seq})


func _fight_of(world):
	var fid := String(world.rules.players.get("Rook", {}).get("fight_id", ""))
	return world.rules.fights.get(fid, null)


func _snapshot(fight) -> String:
	return (
		JSON
		. stringify(
			{
				"clock": fight.clock,
				"fighters": fight.fighters,
				"log": fight.log,
				"result": fight.result,
				"finished": fight.finished,
				"journal": fight.journal,
			}
		)
	)


func _probe(
	world,
	name: String,
	action: String,
	payload: Dictionary,
	want_line: String,
	label: String
) -> void:
	var fight = _fight_of(world)
	if fight == null:
		_fail(label + ": no server fight")
		return
	var before := _snapshot(fight)
	var answer: Dictionary = _ask(world, name, action, payload)
	var got := String(answer.get("ignored", ""))
	if got != want_line:
		_fail(label + ": expected '" + want_line + "', got '" + got + "'")
	if _snapshot(fight) != before:
		state_changes += 1
		_fail(label + " changed the fight state")


func _clean_env(fight) -> void:
	fight.env = {
		"ground": {"base": "road", "condition": "dry"},
		"light": "day",
		"cover": [],
		"weather": "clear",
		"space": "open_road",
		"crowd": "quiet",
	}


func _tick_once(world, fight, a, b, label: String) -> void:
	var before_clock := int(fight.clock)
	var changed: bool = world.advance_fights(1.0 / float(WorldRulesScript.FIGHT_TICK_RATE_HZ))
	if not changed:
		_fail(label + ": the fixed server tick did not advance the fight")
	if int(fight.clock) != before_clock + 1:
		_fail(label + ": one server tick did not move the clock by one")
	_check_two_clients(fight, a, b, label)


func _check_two_clients(fight, a, b, label: String) -> void:
	var av: Dictionary = a.view.get("fight", {})
	var bv: Dictionary = b.view.get("fight", {})
	if av.is_empty() or bv.is_empty():
		_fail(label + ": a client lost the fight view")
		ticks_equal = false
		return
	var server_clock := int(fight.clock)
	var ac := int(av.get("clock", -1))
	var bc := int(bv.get("clock", -2))
	if ac != server_clock or bc != server_clock or ac != bc:
		_fail(
			label
			+ ": tick mismatch server "
			+ str(server_clock)
			+ " client A "
			+ str(ac)
			+ " client B "
			+ str(bc)
		)
		ticks_equal = false


func _check_same_shown_percents(a, b, label: String) -> void:
	var av: Dictionary = a.view.get("fight", {})
	var bv: Dictionary = b.view.get("fight", {})
	var ap: Dictionary = av.get("percent", {})
	var bp: Dictionary = bv.get("percent", {})
	for key: String in ["hit", "block"]:
		var a_num := int(ap.get(key, -1))
		var b_num := int(bp.get(key, -2))
		if a_num != b_num:
			_fail(label + ": clients saw different shown " + key + " " + str(a_num) + " vs " + str(b_num))
		if a_num < 5 or a_num > 95 or b_num < 5 or b_num > 95:
			_fail(label + ": shown " + key + " left 5 to 95: " + str(a_num) + " / " + str(b_num))
	var a_view: Dictionary = a._fight.shown_percent()
	var b_view: Dictionary = b._fight.shown_percent()
	if (
		int(a_view.get("hit", -1)) != int(ap.get("hit", -2))
		or int(a_view.get("block", -1)) != int(ap.get("block", -2))
		or int(b_view.get("hit", -1)) != int(bp.get("hit", -2))
		or int(b_view.get("block", -1)) != int(bp.get("block", -2))
	):
		_fail(label + ": a view kept a shown percent of its own")


func _check_one_fight() -> void:
	var world = _world()
	if world == null or world.rules == null:
		return
	var a = _sign_in(world, 1, "a@example.com", "Rook")
	var b = _sign_in(world, 2, "b@example.com", "Wren")
	world.links["Rook"] = a.receive_view
	world.links["Wren"] = b.receive_view
	world.rules.fixed_fight_seed = 31415
	var challenge: Dictionary = _ask(world, "Rook", "fight_challenge", {"target": "Wren"})
	if String(challenge.get("ignored", "")) != "":
		_fail("the challenge was refused: " + str(challenge.get("ignored", "")))
		return
	var accepted: Dictionary = _ask(world, "Wren", "fight_answer", {"accept": true})
	if String(accepted.get("ignored", "")) != "":
		_fail("the challenge answer was refused: " + str(accepted.get("ignored", "")))
		return
	var fight = _fight_of(world)
	if fight == null:
		_fail("the two-player fight did not start")
		return
	fight.auto_npc = false
	_clean_env(fight)
	fight.setup["props"] = []
	fight.prop_states = {}
	fight.set_distance(0)
	a.receive_view(world.rules.view("Rook"))
	b.receive_view(world.rules.view("Wren"))

	# 5. Any message carrying a client percent, phase or stamina number.
	for payload: Dictionary in [
		{"id": "brace", "percent": 99},
		{"id": "brace", "phase": "recovery"},
		{"id": "brace", "stamina": 99},
	]:
		_probe(world, "Rook", "fight_move", payload, Fight.SERVER_OWNS, "client number message")
	_probe(
		world,
		"Wren",
		"fight_press",
		{"phase": "windup"},
		Fight.SERVER_OWNS,
		"client phase press"
	)
	_probe(
		world,
		"Rook",
		"fight_pick",
		{"id": "x", "stamina": 99},
		Fight.SERVER_OWNS,
		"client stamina pick"
	)
	refusals += 1

	var started: Dictionary = _ask(world, "Rook", "fight_move", {"id": "table:m1"})
	if String(started.get("ignored", "")) != "":
		_fail("the legal move was refused: " + str(started.get("ignored", "")))
		return

	# 4. A second move start from the same side inside one tick.
	_probe(
		world,
		"Rook",
		"fight_move",
		{"id": "table:m2"},
		Fight.ONE_START_LINE,
		"second move start in one tick"
	)
	refusals += 1

	# 1. A press from a side in wind-up, plus the existing early press wording.
	_probe(
		world,
		"Rook",
		"fight_press",
		{},
		Fight.PRESS_WINDUP_LINE,
		"press during own wind-up"
	)
	_probe(world, "Wren", "fight_press", {}, "press is too early", "early packet wording")

	# Fixed server tick to the active moment; both clients see the same tick.
	var guard := 0
	while guard < 12 and String(fight.fighters["left"]["phase"]) == "windup":
		_tick_once(world, fight, a, b, "wind-up tick")
		guard += 1
	var phase_now := String(fight.fighters["left"]["phase"])
	if phase_now != "active":
		_fail("the move did not reach active on the fixed server tick: " + phase_now)
	else:
		_check_two_clients(fight, a, b, "active tick")
		_check_same_shown_percents(a, b, "active tick")

	guard = 0
	while guard < 12 and String(fight.fighters["left"]["phase"]) != "recovery":
		_tick_once(world, fight, a, b, "active tick")
		guard += 1
	phase_now = String(fight.fighters["left"]["phase"])
	if phase_now != "recovery":
		_fail("the move did not reach recovery on the fixed server tick: " + phase_now)
	else:
		_check_two_clients(fight, a, b, "recovery tick")
		# 1. A press from a side in recovery.
		_probe(
			world,
			"Rook",
			"fight_press",
			{},
			Fight.PRESS_RECOVERY_LINE,
			"press during own recovery"
		)
		# 2. A hit attempt during a side's own recovery.
		_probe(
			world,
			"Rook",
			"fight_move",
			{"id": "table:m1"},
			Fight.RECOVERY_HIT_LINE,
			"hit attempt during own recovery"
		)
		# 6. A press that arrives after its active window closed.
		_probe(
			world,
			"Wren",
			"fight_press",
			{},
			Fight.LATE_PRESS_LINE,
			"late press packet"
		)
		refusals += 1
		refusals += 1
		refusals += 1

	guard = 0
	while guard < 12 and String(fight.fighters["left"]["phase"]) != "idle":
		_tick_once(world, fight, a, b, "recovery tick")
		guard += 1
	if String(fight.fighters["left"]["phase"]) != "idle":
		_fail("the move did not return to idle on the fixed server tick")
	else:
		# 3. A move start with less stamina than the move costs.
		fight.fighters["left"]["stamina"] = 0
		_probe(
			world,
			"Rook",
			"fight_move",
			{"id": "table:m1"},
			"not enough stamina",
			"move start with low stamina"
		)
		refusals += 1
	if a != null and b != null:
		a.link = Callable()
		b.link = Callable()
		a.queue_free()
		b.queue_free()
	world.queue_free()
