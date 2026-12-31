# gdlint: disable=max-file-lines, max-returns, max-line-length
extends SceneTree
## Headless check that the server does not trust the client.
##
## Sends bad messages through the real request path for every forged claim:
## a move jump, a move into another place, a fight damage number, a kill of a
## creature not in the fight, a fight result after the fight ended, an item
## grant, an XP grant, a skill gain without work, and a second character
## claiming the first character's save or session. Each refusal must be plain,
## must log one reason word in one place, must change no character state, and
## must leave the server up.
##
##   godot --headless --path game --script res://tests/client_trust_check.gd
##
## Prints each bad message with its refusal, reason word and state check, then
## "CLIENT TRUST CHECK OK".

const WorldScene := preload("res://server/world.tscn")
const ClientScene := preload("res://server/client.tscn")
const WorldRules := preload("res://server/world_rules.gd")
const WorldTrade := preload("res://server/world_trade.gd")
const WorldWork := preload("res://server/world_work.gd")
const Fight := preload("res://fight/fight.gd")
const RpgMethod := preload("res://rpg/method.gd")
const Rules := preload("res://rpg/rules.gd")
const Skills := preload("res://rpg/skills.gd")
const Tiers := preload("res://rpg/skill_tiers.gd")
const CHAPTER := "res://chapters/chapter_01.json"
const ACCOUNT_TIMEOUT_MS := 15000
const PASSWORD := "correct horse battery"
const EMAIL := "trust@example.com"
const OTHER_EMAIL := "other-trust@example.com"
const NAME := "Rhea"
const SCOUT := "Scout"
const OTHER := "Other"
const HOUR_DAY := 12 * 60
const WORK_SPOT := Vector2i(26, 13)
const TRAINER_SPOT := Vector2i(17, 14)

var failures: Array = []
var base := ""
var rpg_skills: Dictionary = {}
var tiers: Dictionary = {}
var bad_count := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	rpg_skills = Skills.load_skills()
	tiers = Tiers.load_config()
	base = "user://client_trust_" + str(Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(base)
	await _test_bad_messages()
	_cleanup()
	if failures.is_empty():
		print("CLIENT TRUST CHECK OK: %d bad messages refused, state unchanged" % bad_count)
		quit(0)
		return
	for line: String in failures:
		printerr("CLIENT TRUST CHECK FAIL: " + line)
	quit(1)


func _test_bad_messages() -> void:
	var world = await _start_server(base + "/data")
	if world == null:
		return
	world.now_override = 1000.0
	world.rules.now_time = 1000.0
	world.rules.env.set_time(1, HOUR_DAY)
	var made: Dictionary = await _create_account(
		world, 1, EMAIL, [NAME, SCOUT]
	)
	if made.is_empty():
		await _stop_server(world)
		return
	var rhea_client = made["client"]
	var rhea_id := String(made["ids"][NAME])
	var entered: Dictionary = await _account_call(
		rhea_client, "enter", {"character": rhea_id}
	)
	if not bool(entered.get("ok", false)):
		_fail("Rhea could not enter: " + String(entered.get("line", "")))
		await _stop_server(world)
		return
	world.links[NAME] = rhea_client.receive_view
	var other_made: Dictionary = await _create_account(world, 2, OTHER_EMAIL, [OTHER])
	if other_made.is_empty():
		await _stop_server(world)
		return
	await _give_progress(world, rhea_client, NAME)

	# Fight 1 is recorded, then the fight is closed. This is the saved state
	# every later bad message must leave exactly alone.
	world.rules.save_all()
	var baseline_live := _live_values(world, NAME)
	var baseline_doc := _saved_values(_character_doc(world, rhea_id))
	var baseline_fight := _fight_snapshot(world, NAME)
	print("CLIENT TRUST STATE: " + JSON.stringify(_print_values(baseline_live)))
	# A result sent for the fight that already ended must be refused.
	await _bad(
		world, rhea_client, NAME, rhea_id, "fight_result", {"winner": "left"},
		WorldRules.FIGHT_OVER_LINE, "over", "fight result after fight ended",
		baseline_live, baseline_doc, baseline_fight
	)
	_send(world, rhea_client, "fight_close", {})
	world.rules.save_all()
	baseline_live = _live_values(world, NAME)
	baseline_doc = _saved_values(_character_doc(world, rhea_id))
	baseline_fight = _fight_snapshot(world, NAME)

	# Fight 2 stays open for the live-fight claims, then is left without a result.
	world.rules.fixed_fight_seed = 31415
	_send(world, rhea_client, "start_fight", {"target": "training partner"})
	var fight_open := not (world.rules.view(NAME).get("fight", {}) as Dictionary).is_empty()
	_check(fight_open, "the second training fight did not start for the live-fight checks")
	if fight_open:
		await _bad(
			world, rhea_client, NAME, rhea_id, "fight_move",
			{"id": "brace", "damage": 999},
			Fight.SERVER_OWNS, "number", "invented fight damage number",
			baseline_live, baseline_doc, baseline_fight
		)
		await _bad(
			world, rhea_client, NAME, rhea_id, "fight_action",
			{"id": "table:m1", "target": "wild creature 1"},
			"no such target", "target", "kill claim for a creature not in the fight",
			baseline_live, baseline_doc, baseline_fight
		)
		_send(world, rhea_client, "fight_close", {})
	_check(
		_live_values(world, NAME) == baseline_live,
		"leaving the second fight changed the baseline character state"
	)

	# Bad moves, grants and a skill gain without work while not in a fight.
	await _bad(
		world, rhea_client, NAME, rhea_id, "move",
		{"x": 30, "y": 25, "steps": 5, "path": [{"x": 30, "y": 25}]},
		"the server moves you", "move", "move jump farther than one step",
		baseline_live, baseline_doc, baseline_fight
	)
	await _bad(
		world, rhea_client, NAME, rhea_id, "walk",
		{"to": {"x": 16, "y": 14, "map": "wild"}},
		WorldRules.SERVER_OWNS_AREAS, "map", "move into a place the character is not in",
		baseline_live, baseline_doc, baseline_fight
	)
	await _bad(
		world, rhea_client, NAME, rhea_id, "give_item",
		{"item": "item-wits", "count": 5},
		WorldTrade.SERVER_OWNS_ITEMS, "items", "item grant the client asks for itself",
		baseline_live, baseline_doc, baseline_fight
	)
	await _bad(
		world, rhea_client, NAME, rhea_id, "grant_experience",
		{"amount": 999},
		WorldRules.SERVER_OWNS_EXPERIENCE, "experience", "XP grant the client asks for itself",
		baseline_live, baseline_doc, baseline_fight
	)
	await _bad(
		world, rhea_client, NAME, rhea_id, "work", {},
		WorldWork.NO_WORK_LINE, "work", "skill gain without doing the work",
		baseline_live, baseline_doc, baseline_fight
	)
	await _bad(
		world, rhea_client, NAME, rhea_id, "grant_skill",
		{"skill": "repair", "tier": 9, "progress": 99999.0},
		WorldRules.SERVER_OWNS_SKILL, "skill", "direct skill gain claim",
		baseline_live, baseline_doc, baseline_fight
	)

	# A second character cannot claim Rhea's save or live session.
	var other_client = other_made["client"]
	var other_login: Dictionary = await _account_call(
		other_client, "login", {"email": OTHER_EMAIL, "password": PASSWORD}
	)
	_check(bool(other_login.get("ok", false)), "the other account login failed before the claim check")
	var session_before := String(_character_doc(world, rhea_id).get("session_id", ""))
	await _bad_enter(
		world, other_client, NAME, rhea_id, {"character": rhea_id, "session_id": session_before},
		"That character is not yours.", "owner", "second character claims the first character's save",
		baseline_live, baseline_doc, baseline_fight
	)
	var scout_client = _client(world, 3)
	var scout_login: Dictionary = await _account_call(
		scout_client, "login", {"email": EMAIL, "password": PASSWORD}
	)
	_check(bool(scout_login.get("ok", false)), "the same-account second login failed before the claim check")
	await _bad_enter(
		world, scout_client, NAME, rhea_id, {"character": rhea_id, "session": session_before},
		"this character is already in play", "session", "second character claims the first character's session",
		baseline_live, baseline_doc, baseline_fight
	)
	_check(
		int(world.rules.players.get(NAME, {}).get("peer", 0)) == 1,
		"a refused second character moved the first character's seat"
	)
	_check(
		String(_character_doc(world, rhea_id).get("session_id", "")) == session_before,
		"a refused second character changed the first character's session id"
	)

	# The server is still up, still answers, and the saved file holds the same state.
	world.now_override += 1.1
	world.rules.now_time = world.now_override
	var seq := int(world.rules.players[NAME].get("seq", 0)) + 1
	var alive: Dictionary = world.request(1, {"action": "who", "payload": {}, "seq": seq})
	_check(String(alive.get("ignored", "")) == "", "the server did not answer after the bad messages: " + str(alive))
	_check(world.rules != null and world.store != null, "the server stopped after a bad message")
	_check(
		JSON.stringify(_saved_values(_character_doc(world, rhea_id))) == JSON.stringify(baseline_doc),
		"the saved character state changed after the bad messages"
	)
	clients_append(rhea_client, other_client, scout_client)
	await _stop_server(world)


func _give_progress(world, client, name: String) -> void:
	var rules = world.rules
	rules.env.set_time(1, HOUR_DAY)
	_send(world, client, "act", {})
	_send(world, client, "advance", {})
	_send(world, client, "choose", {"index": 0})
	rules.fixed_die = 6
	_send(world, client, "act", {})
	_send(world, client, "roll", {"role": String(rules.players[name]["role"])})
	_send(world, client, "advance", {})
	_send(world, client, "act", {})
	_send(world, client, "advance", {})
	_check(bool(rules.finished), "the chapter did not finish for the trust fixture")
	_send(world, client, "raise", {"stat": "might"})
	_check(_walk_to(world, client, name, WORK_SPOT), "the trust fixture could not walk to work")
	_send(world, client, "work", {})
	_check(_walk_to(world, client, name, TRAINER_SPOT), "the trust fixture could not walk to the trainer")
	rules.fixed_fight_seed = 2718
	_send(world, client, "start_fight", {"target": "training partner"})
	if (rules.view(name).get("fight", {}) as Dictionary).is_empty():
		_fail("the trust fixture could not start the first fight")
		return
	_play_fight(world, name)
	client.seq = maxi(client.seq, int(rules.players[name].get("seq", 0)))
	client.receive_view(rules.view(name))


func _play_fight(world, name: String) -> void:
	var rules = world.rules
	var seq := int(rules.players[name].get("seq", 0))
	var guard := 0
	while guard < 1800:
		guard += 1
		var fv: Dictionary = rules.view(name).get("fight", {})
		if fv.is_empty() or bool(fv.get("finished", false)):
			break
		var stage := String(fv.get("picks", {}).get("stage", ""))
		if not stage.is_empty():
			var pick := ""
			for raw_card: Variant in fv.get("picks", {}).get("offers", []):
				if typeof(raw_card) == TYPE_DICTIONARY and not bool((raw_card as Dictionary).get("disabled", false)):
					pick = String((raw_card as Dictionary).get("id", ""))
					break
			if pick.is_empty():
				_fail("the server fight offered no pickable move at " + stage)
				return
			seq += 1
			rules.handle(name, "fight_pick", {"id": pick}, seq)
		else:
			rules.players[name]["seq"] = seq
			rules.advance_fights(1.0 / 30.0)
			if rules.take_fight_tick_recorded():
				rules.save_all()
	var final_view: Dictionary = rules.view(name).get("fight", {})
	_check(bool(final_view.get("finished", false)), "the trust fixture fight did not finish")


func _bad(
	world, client, name: String, id: String, action: String, payload: Dictionary,
	want_line: String, want_reason: String, label: String,
	baseline_live: Dictionary, baseline_doc: Dictionary, baseline_fight: Dictionary
) -> void:
	var before_live := _live_values(world, name)
	var before_doc := _saved_values(_character_doc(world, id))
	var before_fight := _fight_snapshot(world, name)
	var refusals_before: int = int(world.refusals.size())
	world.now_override += 1.1
	world.rules.now_time = world.now_override
	client.send(action, payload)
	var got := String(client.view.get("refused", ""))
	var entries: Array = []
	for index in range(refusals_before, world.refusals.size()):
		entries.append(String(world.refusals[index]))
	_check(got == want_line, label + ": expected refusal '" + want_line + "', got '" + got + "'")
	_check_refusal_log(label, entries, want_reason)
	var after_live := _live_values(world, name)
	var after_doc := _saved_values(_character_doc(world, id))
	var after_fight := _fight_snapshot(world, name)
	var same := (
		JSON.stringify(before_live) == JSON.stringify(after_live)
		and JSON.stringify(before_doc) == JSON.stringify(after_doc)
		and JSON.stringify(before_fight) == JSON.stringify(after_fight)
		and JSON.stringify(after_live) == JSON.stringify(baseline_live)
		and JSON.stringify(after_doc) == JSON.stringify(baseline_doc)
	)
	_check(same, label + ": character state changed after the bad message")
	if not same:
		printerr("  before live: " + JSON.stringify(_print_values(before_live)))
		printerr("  after live:  " + JSON.stringify(_print_values(after_live)))
		printerr("  baseline doc:" + JSON.stringify(baseline_doc))
		printerr("  after doc:   " + JSON.stringify(after_doc))
	bad_count += 1
	print(
		"CLIENT TRUST BAD MESSAGE: " + label
		+ " | action=" + action
		+ " | refused: " + got
		+ " | reason=" + want_reason
		+ " | state " + ("unchanged" if same else "CHANGED")
	)


func _bad_enter(
	world, client, name: String, id: String, payload: Dictionary,
	want_line: String, want_reason: String, label: String,
	baseline_live: Dictionary, baseline_doc: Dictionary, baseline_fight: Dictionary
) -> void:
	var before_live := _live_values(world, name)
	var before_doc := _saved_values(_character_doc(world, id))
	var before_fight := _fight_snapshot(world, name)
	var refusals_before: int = int(world.refusals.size())
	var answer: Dictionary = await _account_call(client, "enter", payload)
	var got := String(answer.get("line", ""))
	var entries: Array = []
	for index in range(refusals_before, world.refusals.size()):
		entries.append(String(world.refusals[index]))
	_check(not bool(answer.get("ok", false)), label + ": the second character was accepted")
	_check(got == want_line, label + ": expected refusal '" + want_line + "', got '" + got + "'")
	_check_refusal_log(label, entries, want_reason)
	var after_live := _live_values(world, name)
	var after_doc := _saved_values(_character_doc(world, id))
	var after_fight := _fight_snapshot(world, name)
	var same := (
		JSON.stringify(before_live) == JSON.stringify(after_live)
		and JSON.stringify(before_doc) == JSON.stringify(after_doc)
		and JSON.stringify(before_fight) == JSON.stringify(after_fight)
		and JSON.stringify(after_live) == JSON.stringify(baseline_live)
		and JSON.stringify(after_doc) == JSON.stringify(baseline_doc)
	)
	_check(same, label + ": character state changed after the bad enter")
	bad_count += 1
	print(
		"CLIENT TRUST BAD MESSAGE: " + label
		+ " | action=enter"
		+ " | refused: " + got
		+ " | reason=" + want_reason
		+ " | state " + ("unchanged" if same else "CHANGED")
	)


func _check_refusal_log(label: String, entries: Array, want_reason: String) -> void:
	var found := false
	for raw: Variant in entries:
		var entry := String(raw)
		if entry.contains(" reason=" + want_reason + " ") and entry.contains(" line="):
			found = true
	if not found:
		_fail(label + ": the refusal log has no reason=" + want_reason + ": " + str(entries))


func _live_values(world, name: String) -> Dictionary:
	var rules = world.rules
	var role := String(rules.players[name].get("role", ""))
	var character := RpgMethod.character(rules.party, role)
	var skill := float(Tiers.progress_percent(character, "repair", tiers))
	var p: Dictionary = rules.players[name]
	return {
		"name": name,
		"might": int((rules.party.get("stats", {}).get(role, {}) as Dictionary).get("might", -1)),
		"experience": int(rules.party.get("experience", -1)),
		"skill_repair_percent": skill,
		"inventory": rules.trade.inventory_of(name).duplicate(),
		"map": String(p.get("map", "")),
		"x": int(p.get("x", -1)),
		"y": int(p.get("y", -1)),
		"last_fight": (p.get("last_fight", {}) as Dictionary).duplicate(true),
		"fight_log_lines": (p.get("fight_log", []) as Array).size(),
	}


func _saved_values(doc: Dictionary) -> Dictionary:
	var role := String(doc.get("role", ""))
	var party: Dictionary = doc.get("party", {})
	var character: Dictionary = RpgMethod.character(party, role) if not role.is_empty() else {}
	var skill := float(Tiers.progress_percent(character, "repair", tiers)) if not character.is_empty() else -1.0
	return {
		"might": int((party.get("stats", {}).get(role, {}) as Dictionary).get("might", -1)),
		"experience": int(party.get("experience", -1)),
		"skill_repair_percent": skill,
		"inventory": (doc.get("inventory", []) as Array).duplicate(),
		"map": String(doc.get("map", "")),
		"x": int(doc.get("x", -1)),
		"y": int(doc.get("y", -1)),
		"last_fight": (doc.get("last_fight", {}) as Dictionary).duplicate(true),
		"fight_log_lines": (doc.get("fight_log", []) as Array).size(),
	}


func _fight_snapshot(world, name: String) -> Dictionary:
	var rules = world.rules
	var fid := String(rules.players.get(name, {}).get("fight_id", ""))
	if fid.is_empty() or not rules.fights.has(fid):
		return {}
	var fight = rules.fights[fid]
	return {
		"clock": fight.clock,
		"finished": fight.finished,
		"result": fight.result,
		"log": fight.log,
		"fighters": fight.fighters,
	}


func _print_values(values: Dictionary) -> Dictionary:
	return {
		"might": values.get("might"),
		"experience": values.get("experience"),
		"skill_repair_percent": values.get("skill_repair_percent"),
		"inventory": values.get("inventory"),
		"map": values.get("map"),
		"x": values.get("x"),
		"y": values.get("y"),
		"fight_log_lines": values.get("fight_log_lines"),
		"last_fight_winner": String((values.get("last_fight", {}) as Dictionary).get("winner", "")),
	}


func _character_doc(world, id: String) -> Dictionary:
	return world.store.load_character(id)


func _walk_to(world, client, name: String, tile: Vector2i) -> bool:
	_send(world, client, "walk", {"to": {"x": tile.x, "y": tile.y}})
	var refusal := String(client.view.get("refused", ""))
	if not refusal.is_empty():
		_fail("walk to " + str(tile) + " was refused: " + refusal)
		return false
	var guard := 0
	while not (world.rules.players[name].get("path", []) as Array).is_empty() and guard < 300:
		world.rules.step()
		guard += 1
	var p: Dictionary = world.rules.players[name]
	if Vector2i(int(p.get("x", -1)), int(p.get("y", -1))) != tile:
		_fail("walk to " + str(tile) + " stopped at " + str(Vector2i(int(p.get("x", -1)), int(p.get("y", -1)))))
		return false
	client.receive_view(world.rules.view(name))
	return true


func _create_account(world, peer: int, email: String, names: Array) -> Dictionary:
	var client = _client(world, peer)
	var made: Dictionary = await _account_call(
		client, "create_account", {"email": email, "password": PASSWORD}
	)
	if not bool(made.get("ok", false)):
		_fail("create_account failed: " + String(made.get("line", "")))
		return {}
	var ids := {}
	for name: Variant in names:
		var created: Dictionary = await _account_call(client, "create_character", {"name": String(name)})
		if not bool(created.get("ok", false)):
			_fail("create_character failed for " + String(name) + ": " + String(created.get("line", "")))
			return {}
		var id := _id_of(client, String(name))
		if id.is_empty():
			_fail("the new character is missing from the list: " + String(name))
			return {}
		ids[String(name)] = id
	return {"client": client, "ids": ids}


func _client(world, peer: int):
	var client = ClientScene.instantiate()
	client.address = ""
	root.add_child(client)
	client.link = func(message: Dictionary) -> void: world.request(peer, message)
	world.login_links[peer] = client.receive_login
	return client


func _account_call(client, action: String, payload: Dictionary) -> Dictionary:
	client.login_result = {}
	client.send(action, payload)
	var deadline := Time.get_ticks_msec() + ACCOUNT_TIMEOUT_MS
	while client.login_result.is_empty() and Time.get_ticks_msec() < deadline:
		await create_timer(0.02).timeout
	if client.login_result.is_empty():
		_fail("the server did not answer account action " + action)
		return {}
	return client.login_result


func _id_of(client, name: String) -> String:
	for raw: Variant in client.characters:
		if typeof(raw) == TYPE_DICTIONARY and String((raw as Dictionary).get("name", "")) == name:
			return String((raw as Dictionary).get("id", ""))
	return ""


func _send(world, client, action: String, payload: Dictionary = {}, jump := 1.1) -> void:
	world.now_override = maxf(world.now_override, 0.0) + jump
	world.rules.now_time = world.now_override
	client.send(action, payload)


func _start_server(path: String):
	var world = WorldScene.instantiate()
	world.listen = false
	world.chapter_path = CHAPTER
	world.data_path = path
	root.add_child(world)
	await process_frame
	if world.rules == null or world.store == null:
		_fail("the server did not start at " + path.get_file())
		return null
	return world


func _stop_server(world) -> void:
	if is_instance_valid(world):
		world.queue_free()
	await process_frame
	await process_frame


func _check(condition: bool, line: String) -> void:
	if not condition:
		failures.append(line)


func _fail(line: String) -> void:
	failures.append(line)


func clients_append(first, second, third) -> void:
	for client: Variant in [first, second, third]:
		if is_instance_valid(client):
			client.queue_free()


func _cleanup() -> void:
	for client: Variant in root.get_children():
		if client.has_method("receive_login"):
			client.queue_free()
	if not base.is_empty():
		var absolute := ProjectSettings.globalize_path(base)
		if DirAccess.dir_exists_absolute(absolute):
			_remove_tree(absolute)


func _remove_tree(path: String) -> void:
	var directory := DirAccess.open(path)
	if directory == null:
		return
	directory.list_dir_begin()
	var entry := directory.get_next()
	while not entry.is_empty():
		var full := path.path_join(entry)
		if directory.current_is_dir():
			_remove_tree(full)
		else:
			DirAccess.remove_absolute(full)
		entry = directory.get_next()
	directory.list_dir_end()
	DirAccess.remove_absolute(path)
