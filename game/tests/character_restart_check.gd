# gdlint: disable=max-file-lines, max-returns, max-line-length
extends SceneTree
## Headless end-to-end check that one character survives a clean server restart.
##
## Creates an account and a character through the real server requests, gives
## the character real progress through server actions, stops the server cleanly,
## starts it again, signs back in, and compares every saved value. A second
## sign-in at the same time must be refused. It also checks corrupt, half-written
## and newer-format saves are refused with a clear reason, do not crash the
## server, and leave the old save intact.
##
##   godot --headless --path game --script res://tests/character_restart_check.gd
##
## Prints what was saved, what came back, one line per refusal, then
## "CHARACTER RESTART OK".

const WorldScene := preload("res://server/world.tscn")
const ClientScene := preload("res://server/client.tscn")
const StoreScript := preload("res://server/store.gd")
const WorldWork := preload("res://server/world_work.gd")
const RpgMethod := preload("res://rpg/method.gd")
const Rules := preload("res://rpg/rules.gd")
const Skills := preload("res://rpg/skills.gd")
const Tiers := preload("res://rpg/skill_tiers.gd")
const CHAPTER := "res://chapters/chapter_01.json"
const ACCOUNT_TIMEOUT_MS := 15000
const PASSWORD := "correct horse battery"
const EMAIL := "restart@example.com"
const NAME := "Rhea"
const REFUSAL_EMAIL := "refusal@example.com"
const REFUSAL_NAME := "Old"
const NO_BACKUP_NAME := "NoBackup"
const HOUR_DAY := 12 * 60
const TOWN := "town"
const WORK_SPOT := Vector2i(26, 13)
const TRAINER_SPOT := Vector2i(17, 14)

var failures: Array = []
var base := ""
var rpg_skills: Dictionary = {}
var tiers: Dictionary = {}
var roles: Array = []
var worlds: Array = []
var clients: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	roles = Rules.load_roles()
	rpg_skills = Skills.load_skills()
	tiers = Tiers.load_config()
	base = "user://character_restart_" + str(Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(base)
	await _test_restart_and_double_sign_in()
	await _test_save_refusals()
	_cleanup()
	if failures.is_empty():
		print("CHARACTER RESTART OK")
		quit(0)
		return
	for line: String in failures:
		printerr("CHARACTER RESTART FAIL: " + line)
	quit(1)


func _test_restart_and_double_sign_in() -> void:
	var path := base + "/restart"
	var world = await _start_server(path)
	if world == null:
		return
	world.now_override = 1000.0
	world.rules.now_time = 1000.0
	world.rules.env.set_time(1, HOUR_DAY)
	var made: Dictionary = await _create_character(world, 1, EMAIL, PASSWORD, [NAME])
	if made.is_empty():
		await _stop_server(world)
		return
	var client = made["client"]
	var id := String(made["ids"][NAME])
	var entered: Dictionary = await _account_call(client, "enter", {"character": id})
	if not bool(entered.get("ok", false)):
		_fail("enter failed before progress: " + String(entered.get("line", "")))
		await _stop_server(world)
		return
	clients.append(client)
	await _give_progress(world, client, NAME, id)
	var doc_before := _character_doc(world, id)
	var saved := _character_values(doc_before)
	print("CHARACTER RESTART SAVED: " + JSON.stringify(_print_values(saved)))
	await _stop_server(world)

	var again = await _start_server(path)
	if again == null:
		return
	again.now_override = 1000.0
	again.rules.now_time = 1000.0
	var back = _client(again, 2)
	var logged: Dictionary = await _account_call(
		back, "login", {"email": EMAIL, "password": PASSWORD}
	)
	if not bool(logged.get("ok", false)):
		_fail("login after restart failed: " + String(logged.get("line", "")))
		await _stop_server(again)
		return
	var reentered: Dictionary = await _account_call(back, "enter", {"character": id})
	if not bool(reentered.get("ok", false)):
		_fail("enter after restart failed: " + String(reentered.get("line", "")))
		await _stop_server(again)
		return
	clients.append(back)
	var doc_after := _character_doc(again, id)
	var returned := _character_values(doc_after)
	print("CHARACTER RESTART RETURNED: " + JSON.stringify(_print_values(returned)))
	_check_values_match("restart", saved, returned)
	_check(JSON.stringify(_character_doc(again, id)) == JSON.stringify(doc_after), "the restarted character doc changed while reading")
	var you_view: Dictionary = back.view.get("you", {}) if typeof(back.view.get("you", {})) == TYPE_DICTIONARY else {}
	_check(int(you_view.get("x", -1)) == int(saved.get("x", -2)), "the restarted client view has the wrong x place")
	_check(int(you_view.get("y", -1)) == int(saved.get("y", -2)), "the restarted client view has the wrong y place")
	_check(String(back.view.get("map", "")) == String(saved.get("map", "")), "the restarted client view has the wrong map")
	_check(String(again.rules.players.get(NAME, {}).get("character", "")) == id, "the restarted server did not seat the same character")
	_check(int(doc_after.get("format_version", 0)) == StoreScript.SAVE_FORMAT_VERSION, "the saved character has the wrong format version")

	# A second sign-in at the same time must be refused and change nothing.
	var second = _client(again, 3)
	var second_login: Dictionary = await _account_call(
		second, "login", {"email": EMAIL, "password": PASSWORD}
	)
	_check(bool(second_login.get("ok", false)), "the second account login was not accepted before enter")
	var second_enter: Dictionary = await _account_call(second, "enter", {"character": id})
	_check(not bool(second_enter.get("ok", false)), "a second sign-in at the same time was allowed")
	var refused_line := String(second_enter.get("line", ""))
	print("CHARACTER RESTART DOUBLE SIGN-IN REFUSED: " + refused_line)
	_check(refused_line == "this character is already in play", "the second sign-in did not get the exact refusal line: " + refused_line)
	_check(int(again.rules.players[NAME].get("peer", 0)) == 2, "a refused second sign-in moved the character seat")
	var after_refusal := _character_values(_character_doc(again, id))
	_check(JSON.stringify(after_refusal) == JSON.stringify(returned), "a refused second sign-in changed the character values")
	clients.append(second)
	await _stop_server(again)


func _give_progress(world, client, name: String, id: String) -> void:
	var rules = world.rules
	rules.env.set_time(1, HOUR_DAY)
	# Finish the first chapter through real actions: this grants item-might and
	# three experience points.
	_send(world, client, "act", {})
	_send(world, client, "advance", {})
	_send(world, client, "choose", {"index": 0})
	rules.fixed_die = 6
	_send(world, client, "act", {})
	_send(world, client, "roll", {"role": String(rules.players[name]["role"])})
	_send(world, client, "advance", {})
	_send(world, client, "act", {})
	_send(world, client, "advance", {})
	_check(bool(rules.finished), "the chapter did not finish through real actions")
	var before_might := _stat_of(rules, name, "might")
	_send(world, client, "raise", {"stat": "might"})
	var after_might := _stat_of(rules, name, "might")
	_check(after_might == before_might + 1, "the stat raise through the server did not add one: %d -> %d" % [before_might, after_might])
	_check(rules.trade.inventory_of(name).has("item-might"), "the chapter item did not reach the inventory")
	# Walk to the work spot and work once: this raises the repair skill percent.
	_check(_walk_to(world, client, name, WORK_SPOT), "walking to the work spot failed")
	var before_pct := _skill_percent(rules, name, "repair")
	_send(world, client, "work", {})
	_check(String(client.view.get("refused", "")).is_empty(), "work was refused: " + String(client.view.get("refused", "")))
	var after_pct := _skill_percent(rules, name, "repair")
	_check(after_pct > before_pct, "work did not raise the repair skill percent: %.4f -> %.4f" % [before_pct, after_pct])
	# Walk by the training partner and play the real server fight to a result.
	_check(_walk_to(world, client, name, TRAINER_SPOT), "walking to the training partner failed")
	rules.fixed_fight_seed = 2718
	_send(world, client, "start_fight", {"target": "training partner"})
	var fight_started := not (rules.view(name).get("fight", {}) as Dictionary).is_empty()
	_check(fight_started, "the server fight did not start at the trainer")
	if fight_started:
		_play_fight(world, name)
		rules.save_all()
	var doc := _character_doc(world, id)
	_check((doc.get("last_fight", {}) as Dictionary).has("winner"), "the fight outcome was not saved with the character")
	_check(not (doc.get("fight_log", []) as Array).is_empty(), "the fight log was not saved with the character")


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
	_check(bool(final_view.get("finished", false)), "the server fight did not finish")
	seq += 1
	rules.handle(name, "fight_close", {}, seq)


func _test_save_refusals() -> void:
	var path := base + "/refusals"
	var world = await _start_server(path)
	if world == null:
		return
	world.now_override = 1000.0
	world.rules.now_time = 1000.0
	world.rules.env.set_time(1, HOUR_DAY)
	var made: Dictionary = await _create_character(
		world, 1, REFUSAL_EMAIL, PASSWORD, [REFUSAL_NAME, NO_BACKUP_NAME]
	)
	if made.is_empty():
		await _stop_server(world)
		return
	var client = made["client"]
	var old_id := String(made["ids"][REFUSAL_NAME])
	var new_id := String(made["ids"][NO_BACKUP_NAME])
	var entered: Dictionary = await _account_call(client, "enter", {"character": old_id})
	if not bool(entered.get("ok", false)):
		_fail("the refusal fixture could not enter its character: " + String(entered.get("line", "")))
		await _stop_server(world)
		return
	clients.append(client)
	_send(world, client, "act", {})
	_send(world, client, "advance", {})
	_send(world, client, "choose", {"index": 0})
	_send(world, client, "act", {})
	_send(world, client, "advance", {})
	_send(world, client, "act", {})
	_send(world, client, "advance", {})
	var old_path: String = world.store.character_path(old_id)
	var new_path: String = world.store.character_path(new_id)
	var baseline := _character_values(_character_doc(world, old_id))
	print("CHARACTER RESTART REFUSAL BASELINE: " + JSON.stringify(_print_values(baseline)))
	await _stop_server(world)
	_check(FileAccess.file_exists(old_path), "the old character save was not written")
	_check(FileAccess.file_exists(old_path + ".bak"), "the old character save has no backup")
	_check(FileAccess.file_exists(new_path), "the no-backup character save was not written")
	_check(not FileAccess.file_exists(new_path + ".bak"), "the no-backup character unexpectedly has a backup")

	# 1. A half-written temporary file is refused and removed; old files stay intact.
	var good_main := FileAccess.get_file_as_string(old_path)
	var good_bak := FileAccess.get_file_as_string(old_path + ".bak")
	_write_text(old_path + ".tmp", "{\"id\":\"" + old_id + "\",\"name\":\"Ol")
	var half = await _start_server(path)
	if half != null:
		half.now_override = 1000.0
		_check(FileAccess.file_exists(old_path + ".tmp") == false, "the half-written temp file was not removed")
		_check(_event_count(half, "ignored half save: " + old_path.get_file() + ".tmp") == 1, "the half-written temp file did not log one plain refusal")
		_check(FileAccess.get_file_as_string(old_path) == good_main, "a half-written temp file changed the old main save")
		_check(FileAccess.get_file_as_string(old_path + ".bak") == good_bak, "a half-written temp file changed the old backup")
		var half_signed: Dictionary = await _sign_in_and_check(half, 2, old_id, baseline, "half-written temp")
		_check(bool(half_signed.get("ok", false)), "the old character did not load after a half-written temp file")
		await _stop_server(half)

	# 2. A corrupt main save is refused, falls back to the backup, and the backup stays intact.
	good_main = FileAccess.get_file_as_string(old_path)
	good_bak = FileAccess.get_file_as_string(old_path + ".bak")
	_write_text(old_path, "{\"id\":\"" + old_id + "\",\"name\":\"Rhe")
	var corrupt = await _start_server(path)
	if corrupt != null:
		corrupt.now_override = 1000.0
		_check(_event_count(corrupt, "ignored half save: " + old_path.get_file()) == 1, "a corrupt main save did not log one plain refusal")
		_check(not FileAccess.file_exists(old_path), "the corrupt main save was not refused and removed")
		_check(FileAccess.get_file_as_string(old_path + ".bak") == good_bak, "a corrupt main save changed the old backup")
		var corrupt_signed: Dictionary = await _sign_in_and_check(corrupt, 3, old_id, baseline, "corrupt main")
		_check(bool(corrupt_signed.get("ok", false)), "the old character did not load from backup after a corrupt main")
		await _stop_server(corrupt)

	# 3. A newer-format main save is refused, stays on disk, and the old backup loads intact.
	good_main = FileAccess.get_file_as_string(old_path)
	good_bak = FileAccess.get_file_as_string(old_path + ".bak")
	var newer_doc: Variant = JSON.parse_string(good_main)
	_check(typeof(newer_doc) == TYPE_DICTIONARY, "the saved character could not be read to make a newer format test")
	if typeof(newer_doc) == TYPE_DICTIONARY:
		(newer_doc as Dictionary)["format_version"] = StoreScript.SAVE_FORMAT_VERSION + 1
		var newer_text := JSON.stringify(newer_doc, "  ")
		_write_text(old_path, newer_text)
		var newer = await _start_server(path)
		if newer != null:
			newer.now_override = 1000.0
			var reason := "refused save: " + old_path.get_file() + " is from a newer format (version " + str(StoreScript.SAVE_FORMAT_VERSION + 1) + ", server reads version " + str(StoreScript.SAVE_FORMAT_VERSION) + ")"
			_check(_event_count(newer, reason) == 1, "a newer-format save did not log one clear refusal: " + str(newer.events))
			_check(FileAccess.get_file_as_string(old_path) == newer_text, "the newer-format save was overwritten or removed")
			_check(FileAccess.get_file_as_string(old_path + ".bak") == good_bak, "the newer-format refusal changed the old backup before sign-in")
			var signed: Dictionary = await _sign_in_and_check(newer, 4, old_id, baseline, "newer format")
			_check(bool(signed.get("ok", false)), "the old backup did not load after refusing a newer-format main")
			_check(FileAccess.get_file_as_string(old_path) == newer_text, "signing in overwrote the refused newer-format save")
			_check(FileAccess.get_file_as_string(old_path + ".bak") == good_bak, "signing in changed the old backup after refusing a newer format")
			print("CHARACTER RESTART NEWER REFUSED: " + reason)
			await _stop_server(newer)

	# 4. A newer-format save with no backup refuses the character with a clear reason and keeps the file.
	var new_good := FileAccess.get_file_as_string(new_path)
	var new_doc: Variant = JSON.parse_string(new_good)
	if typeof(new_doc) == TYPE_DICTIONARY:
		(new_doc as Dictionary)["format_version"] = StoreScript.SAVE_FORMAT_VERSION + 1
		var newer_new_text := JSON.stringify(new_doc, "  ")
		_write_text(new_path, newer_new_text)
		var no_backup = await _start_server(path)
		if no_backup != null:
			no_backup.now_override = 1000.0
			var no_backup_client = _client(no_backup, 5)
			var logged: Dictionary = await _account_call(
				no_backup_client, "login", {"email": REFUSAL_EMAIL, "password": PASSWORD}
			)
			_check(bool(logged.get("ok", false)), "the account login failed before the no-backup refusal")
			var denied: Dictionary = await _account_call(no_backup_client, "enter", {"character": new_id})
			_check(not bool(denied.get("ok", false)), "a newer-format save with no backup was accepted")
			var expected := "The character save was refused: refused save: " + new_path.get_file() + " is from a newer format (version " + str(StoreScript.SAVE_FORMAT_VERSION + 1) + ", server reads version " + str(StoreScript.SAVE_FORMAT_VERSION) + ")"
			_check(String(denied.get("line", "")) == expected, "the no-backup newer refusal line was not clear: " + String(denied.get("line", "")))
			_check(FileAccess.get_file_as_string(new_path) == newer_new_text, "the newer-format no-backup save was overwritten or removed")
			_check(no_backup.rules != null and no_backup.store != null, "the server crashed on a newer-format save refusal")
			print("CHARACTER RESTART NO-BACKUP REFUSED: " + String(denied.get("line", "")))
			clients.append(no_backup_client)
			await _stop_server(no_backup)


func _sign_in_and_check(world, peer: int, id: String, expected: Dictionary, label: String) -> Dictionary:
	var client = _client(world, peer)
	var logged: Dictionary = await _account_call(
		client, "login", {"email": REFUSAL_EMAIL, "password": PASSWORD}
	)
	if not bool(logged.get("ok", false)):
		_fail(label + ": login failed: " + String(logged.get("line", "")))
		return {"ok": false}
	var entered: Dictionary = await _account_call(client, "enter", {"character": id})
	if not bool(entered.get("ok", false)):
		_fail(label + ": enter failed: " + String(entered.get("line", "")))
		return {"ok": false}
	clients.append(client)
	var got := _character_values(_character_doc(world, id))
	_check_values_match(label, expected, got)
	return {"ok": true, "client": client}


func _character_values(doc: Dictionary) -> Dictionary:
	var role := String(doc.get("role", ""))
	var party: Dictionary = doc.get("party", {})
	var stats: Dictionary = (party.get("stats", {}) as Dictionary).get(role, {})
	var character: Dictionary = RpgMethod.character(party, role) if not role.is_empty() else {}
	var skill := float(Tiers.progress_percent(character, "repair", tiers)) if not character.is_empty() else -1.0
	var last_fight: Dictionary = doc.get("last_fight", {})
	var fight_log: Array = doc.get("fight_log", [])
	return {
		"name": String(doc.get("name", "")),
		"format_version": int(doc.get("format_version", -1)),
		"stat_might": int(stats.get("might", -1)),
		"skill_repair_percent": skill,
		"inventory": (doc.get("inventory", []) as Array).duplicate(),
		"map": String(doc.get("map", "")),
		"x": int(doc.get("x", -1)),
		"y": int(doc.get("y", -1)),
		"fight_winner": String(last_fight.get("winner", "")),
		"fight_reason": String(last_fight.get("reason", "")),
		"fight_log_lines": fight_log.size(),
		"last_fight": last_fight.duplicate(true),
		"fight_log": fight_log.duplicate(true),
	}


func _print_values(values: Dictionary) -> Dictionary:
	return {
		"name": values.get("name"),
		"format_version": values.get("format_version"),
		"stat_might": values.get("stat_might"),
		"skill_repair_percent": values.get("skill_repair_percent"),
		"inventory": values.get("inventory"),
		"map": values.get("map"),
		"x": values.get("x"),
		"y": values.get("y"),
		"fight_winner": values.get("fight_winner"),
		"fight_reason": values.get("fight_reason"),
		"fight_log_lines": values.get("fight_log_lines"),
	}


func _check_values_match(label: String, expected: Dictionary, got: Dictionary) -> void:
	var keys: Array = [
		"name", "format_version", "stat_might", "skill_repair_percent",
		"inventory", "map", "x", "y", "fight_winner", "fight_reason",
		"fight_log_lines", "last_fight", "fight_log",
	]
	for key: String in keys:
		var before := JSON.stringify(expected.get(key))
		var after := JSON.stringify(got.get(key))
		_check(before == after, label + ": " + key + " changed: saved " + before + ", returned " + after)


func _stat_of(rules, name: String, stat: String) -> int:
	var role := String(rules.players[name].get("role", ""))
	return int((rules.party.get("stats", {}).get(role, {}) as Dictionary).get(stat, -1))


func _skill_percent(rules, name: String, skill_id: String) -> float:
	var role := String(rules.players[name].get("role", ""))
	var character := RpgMethod.character(rules.party, role)
	return float(Tiers.progress_percent(character, skill_id, tiers))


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


func _create_character(world, peer: int, email: String, password: String, names: Array) -> Dictionary:
	var client = _client(world, peer)
	var made: Dictionary = await _account_call(
		client, "create_account", {"email": email, "password": password}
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
	worlds.append(world)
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


func _event_count(world, phrase: String) -> int:
	var count := 0
	for raw: Variant in world.events:
		if String(raw) == phrase:
			count += 1
	return count


func _write_text(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		_fail("could not write test file " + path.get_file())
		return
	file.store_string(text)
	file.close()


func _check(condition: bool, line: String) -> void:
	if not condition:
		failures.append(line)


func _fail(line: String) -> void:
	failures.append(line)


func _cleanup() -> void:
	for client: Variant in clients:
		if is_instance_valid(client):
			client.queue_free()
	for world: Variant in worlds:
		if is_instance_valid(world):
			world.queue_free()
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
