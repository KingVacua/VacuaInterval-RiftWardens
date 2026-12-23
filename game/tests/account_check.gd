# gdlint: disable=max-file-lines
extends SceneTree
## Headless check of accounts and saved characters.
##
##   godot --headless --path game --script res://tests/account_check.gd
##
## Every test writes to its own folder under user://, so nothing touches the
## repository and one test cannot see another test's files.
##
## Prints "ACCOUNTS OK" and exits 0, or lists the failures and exits 1. No
## failure line ever holds a password or a hash.

const WorldScene := preload("res://server/world.tscn")
const ClientScene := preload("res://server/client.tscn")
const Accounts := preload("res://server/accounts.gd")
const MailScript := preload("res://server/mail.gd")
const StoreScript := preload("res://server/store.gd")
const NetScript := preload("res://server/net.gd")
const WorldTalkScript := preload("res://server/world_talk.gd")
const WorldTradeScript := preload("res://server/world_trade.gd")
const WorldBankScript := preload("res://server/world_bank.gd")
const WorldWorkScript := preload("res://server/world_work.gd")
const WorldRestScript := preload("res://server/world_rest.gd")
const WorldSkillsScript := preload("res://server/world_skills.gd")
const WorldGroundScript := preload("res://server/world_ground.gd")
const WorldLifeScript := preload("res://server/world_life.gd")
const WorldShopScript := preload("res://server/world_shop.gd")
const WorldRulesScript := preload("res://server/world_rules.gd")
const TownViewScript := preload("res://world/town_view.gd")
const SkillCapsScript := preload("res://server/skill_caps.gd")
const RpgSkillsScript := preload("res://rpg/skills.gd")
const ProgressScript := preload("res://progress/skills.gd")
const DiscoveriesScript := preload("res://progress/discoveries.gd")
const CHAPTER := "res://chapters/chapter_01.json"

var failures: Array = []
var base := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	base = "user://account_check_" + str(Time.get_ticks_usec())
	_test_a_password_is_hashed_and_never_stored()
	_test_one_account_holds_two_characters_and_names_are_unique()
	await _test_a_character_survives_a_restart()
	await _test_a_character_resumes_mid_chapter()
	_test_the_party_keeps_a_seat_and_refuses_a_full_party()
	_test_an_interrupted_save_keeps_the_old_file()
	_test_a_failed_login_logs_no_secret()
	_test_a_second_login_is_refused_and_ticks_refresh_the_claim()
	_test_an_expired_lock_allows_login()
	_test_logout_frees_the_character()
	_test_a_stale_lock_does_not_block_after_sixty_seconds()
	_test_a_password_reset_round_trip()
	_test_an_expired_reset_token_is_refused()
	_test_a_reused_reset_token_is_refused()
	_test_a_bad_email_is_refused()
	_test_a_reset_ends_a_live_session()
	_test_a_reset_ends_every_session_of_the_account()
	_test_mail_sends_the_reset_token()
	_test_mail_payload_shape()
	_test_unknown_email_does_the_same_hash_work()
	_test_repeated_account_tries_are_throttled()
	_test_the_try_limit_counts_the_network_address()
	_test_the_try_limit_survives_a_restart()
	_test_the_character_cap()
	_test_an_invite_code_is_needed()
	_test_the_client_sends_the_invite_code()
	_test_a_ping_keeps_the_claim_alive()
	_test_the_client_sends_a_ping_in_play()
	_test_change_password_ends_other_sessions()
	_test_rename_and_delete_character()
	_test_delete_account()
	_test_change_account_email()
	_test_store_files_are_private()
	_test_login_and_reset_form_steps()
	_test_last_seen_writes_are_batched()
	await _test_password_hashing_runs_off_the_main_loop()
	_test_the_data_folder_is_locked_and_backed_up()
	_test_an_old_client_is_refused()
	_test_the_audit_log_is_private_and_complete()
	_test_the_grant_log_stays_on_the_server()
	_test_character_ids_and_tokens_are_checked()
	_test_easy_passwords_are_refused()
	_test_a_bad_save_falls_back_to_the_backup()
	await _test_a_half_save_is_ignored_and_last_good_save_loads()
	await _test_save_hardening_atomic_write()
	await _test_save_hardening_corrupt_files()
	await _test_save_hardening_backup_recovery()
	_test_save_hardening_concurrency()
	_test_save_hardening_path_safety()
	await _test_save_hardening_restart_after_crash()
	_test_plain_event_lines_appear_once()
	_test_client_returns_to_login_when_the_server_closes()
	_test_the_handshake_carries_the_clock_and_weather()
	_test_two_clients_get_the_same_clock_and_weather()
	_test_two_clients_get_the_same_townspeople()
	_test_two_clients_get_the_same_town_life()
	_test_talk_and_board_between_two_clients()
	_test_trade_between_two_clients()
	_test_trade_coins_preview_log_and_wrong_side()
	await _test_trade_saved_after_reload_and_restart()
	await _test_bank_survives_reconnect_and_restart()
	await _test_work_survives_reconnect_and_restart()
	await _test_rest_health_survives_relog_and_restart()
	await _test_skills_survive_relog_and_restart()
	await _test_ground_survives_disconnect_and_second_player()
	await _test_map_and_tile_survive_reconnect_and_restart()
	await _test_wild_creatures_restart_and_saved_character()
	await _test_discoveries_survive_relog_and_restart()
	await _test_shop_wallet_items_and_stock_relog_restart()
	await _test_shop_hardening_ledger_relog_restart()
	await _test_shopkeeper_buy_save_reload_and_restart()
	_test_shop_restock_announce_server_log_and_nearby()
	_test_the_client_waits_without_a_clock()
	_test_service_hints_in_town_line()
	_test_the_client_never_moves_the_clock()
	_test_the_client_never_places_a_townsperson()
	_test_the_client_never_changes_town_life()
	_test_idle_sessions_end()
	await _test_a_real_server_prints_the_reset_token()
	await _test_a_real_server_over_tls()
	_test_the_client_starts_on_a_login_page()
	_remove(base)
	if failures.is_empty():
		print("ACCOUNTS OK")
		quit(0)
		return
	for failure: String in failures:
		printerr("ACCOUNTS FAIL: " + failure)
	quit(1)


func _fail(line: String) -> void:
	failures.append(line)


func _world(path: String):
	var world = WorldScene.instantiate()
	world.listen = false
	world.chapter_path = CHAPTER
	world.data_path = path
	root.add_child(world)
	if world.rules == null:
		_fail("the world did not start")
	return world


func _client(world, peer: int):
	var client = ClientScene.instantiate()
	client.address = ""
	root.add_child(client)
	client.link = func(message: Dictionary) -> void: world.request(peer, message)
	world.login_links[peer] = client.receive_login
	return client


## Makes an account, one character, and enters the world with it.
func _sign_in(
	world, peer: int, email: String, password: String, name: String, character_email := ""
):
	var client = _client(world, peer)
	client.send("create_account", {"email": email, "password": password})
	if not bool(client.login_result.get("ok", false)):
		_fail("the account was not made: " + String(client.login_result.get("line", "")))
	var payload := {"name": name}
	if not character_email.is_empty():
		payload["email"] = character_email
	client.send("create_character", payload)
	if not bool(client.login_result.get("ok", false)):
		_fail("the character was not made: " + String(client.login_result.get("line", "")))
	var id := _id_of(client, name)
	if id.is_empty():
		_fail("the new character is not in the list")
		return client
	client.send("enter", {"character": id})
	return client


func _id_of(client, name: String) -> String:
	for entry: Dictionary in client.characters:
		if String(entry.get("name", "")) == name:
			return String(entry.get("id", ""))
	return ""


func _reset_token(world, name: String) -> String:
	var prefix := "reset token for " + name + ": "
	for line: Variant in world.accounts.log:
		var text := String(line)
		if text.begins_with(prefix):
			return text.trim_prefix(prefix)
	return ""


func _email_change_code(world, email: String) -> String:
	var prefix := "email change token for " + email + ": "
	for line: Variant in world.accounts.log:
		var text := String(line)
		if text.begins_with(prefix):
			return text.trim_prefix(prefix)
	return ""


func _test_a_password_is_hashed_and_never_stored() -> void:
	var world = _world(base + "/password")
	var client = _client(world, 1)
	client.send("create_account", {"email": "a@example.com", "password": "correct horse"})
	if not bool(client.login_result.get("ok", false)):
		_fail("the account was not made")
		world.queue_free()
		return
	var account: Dictionary = world.store.load_account("a@example.com")
	if account.is_empty():
		_fail("the account file is missing")
	if int(account.get("rounds", 0)) < 100000:
		_fail("the round count is below 100000: " + str(account.get("rounds", 0)))
	if String(account.get("salt", "")).length() != 32:
		_fail("the salt is not 16 bytes")
	if String(account.get("hash", "")).length() != 64:
		_fail("the hash is not 32 bytes")
	var text := FileAccess.get_file_as_string(world.store.account_path("a@example.com"))
	if text.contains("correct horse"):
		_fail("the account file holds the plain password")
	client.send("login", {"email": "a@example.com", "password": "correct horse"})
	if not bool(client.login_result.get("ok", false)):
		_fail("the right password did not log in")
	client.send("login", {"email": "a@example.com", "password": "wrong horse"})
	if bool(client.login_result.get("ok", false)):
		_fail("a wrong password logged in")
	world.queue_free()


func _test_one_account_holds_two_characters_and_names_are_unique() -> void:
	var world = _world(base + "/names")
	var a = _client(world, 1)
	a.send("create_account", {"email": "a@example.com", "password": "correct horse"})
	a.send("create_character", {"name": "Rook"})
	if not bool(a.login_result.get("ok", false)):
		_fail("the first character was not made")
	a.send("create_character", {"name": "Wren"})
	if not bool(a.login_result.get("ok", false)):
		_fail("the second character was not made")
	if a.characters.size() != 2:
		_fail("one account does not hold two characters: " + str(a.characters.size()))
	var b = _client(world, 2)
	b.send("create_account", {"email": "b@example.com", "password": "correct horse"})
	b.send("create_character", {"name": "rook"})
	if bool(b.login_result.get("ok", false)):
		_fail("two accounts own the same name in another case")
	if not String(b.login_result.get("line", "")).contains("taken"):
		_fail("a taken name does not say so plainly: " + String(b.login_result.get("line", "")))
	world.queue_free()


func _test_a_character_survives_a_restart() -> void:
	var world = _world(base + "/restart")
	var a = _sign_in(world, 1, "a@example.com", "correct horse", "Rook")
	a.send("act", {})
	a.send("advance", {})
	a.send("choose", {"index": 0})
	a.send("act", {})
	world.rules.fixed_die = 6
	a.send("roll", {"role": "vanguard"})
	a.send("advance", {})
	a.send("act", {})
	var before := JSON.stringify(world.rules.party)
	var beat := String(world.rules.beat_id)
	var role := String(world.rules.players["Rook"]["role"])
	var id := String(world.rules.players["Rook"]["character"])
	if not FileAccess.file_exists(world.store.character_path(id)):
		_fail("the character was not saved at the end of a beat")
	world.queue_free()
	await process_frame
	var again = _world(base + "/restart")
	var b = _client(again, 3)
	b.send("login", {"email": "a@example.com", "password": "correct horse"})
	if not bool(b.login_result.get("ok", false)):
		_fail("the login after the restart failed")
	b.send("enter", {"character": id})
	if not bool(b.login_result.get("ok", false)):
		_fail("the character did not come back: " + String(b.login_result.get("line", "")))
		again.queue_free()
		return
	# Loaded numbers come back as floats, so compare the party by JSON content.
	var before_party: Variant = JSON.parse_string(before)
	var after_party: Variant = JSON.parse_string(JSON.stringify(again.rules.party))
	if JSON.stringify(after_party) != JSON.stringify(before_party):
		_fail("the party changed across the restart")
	if String(again.rules.beat_id) != beat:
		_fail("the beat changed across the restart")
	if String(again.rules.players["Rook"]["role"]) != role:
		_fail("the role changed across the restart")
	again.queue_free()


func _test_a_character_resumes_mid_chapter() -> void:
	var world = _world(base + "/resume")
	var a = _sign_in(world, 1, "a@example.com", "correct horse", "Rook")
	a.send("advance", {})
	if String(world.rules.beat_id) != "beat-02":
		_fail("the chapter is not on the choice page: " + String(world.rules.beat_id))
	var turn := int(world.rules.party["turn"])
	var seq := int(world.rules.players["Rook"]["seq"])
	var id := String(world.rules.players["Rook"]["character"])
	world.queue_free()
	await process_frame
	var again = _world(base + "/resume")
	var b = _client(again, 2)
	b.send("login", {"email": "a@example.com", "password": "correct horse"})
	b.send("enter", {"character": id})
	if String(again.rules.beat_id) != "beat-02":
		_fail("the character did not resume on the choice page: " + String(again.rules.beat_id))
	if int(again.rules.party["turn"]) != turn:
		_fail("the party turn changed on resume")
	if int(again.rules.players["Rook"]["seq"]) != seq:
		_fail("the sequence number changed on resume")
	again.receive("Rook", {"action": "choose", "payload": {"index": 1}, "seq": seq})
	if String(again.rules.beat_id) != "beat-02":
		_fail("a repeated sequence number moved the chapter after a resume")
	b.send("choose", {"index": 0})
	if String(again.rules.beat_id) != "beat-03":
		_fail("the character could not act after a resume: " + String(again.rules.beat_id))
	again.queue_free()


func _test_the_party_keeps_a_seat_and_refuses_a_full_party() -> void:
	var world = _world(base + "/party")
	var owner = _client(world, 1)
	owner.send("create_account", {"email": "a@example.com", "password": "correct horse"})
	var names := ["Rook", "Wren", "Ash", "Fen"]
	for name: String in names:
		owner.send("create_character", {"name": name})
	var ids := {}
	for entry: Dictionary in owner.characters:
		ids[String(entry["name"])] = String(entry["id"])
	for i in names.size():
		var seat = _client(world, i + 1)
		seat.send("login", {"email": "a@example.com", "password": "correct horse"})
		seat.send("enter", {"character": ids[names[i]]})
	if world.rules.players.size() != 4:
		_fail("the party did not fill to four: " + str(world.rules.players.size()))
	var role := String(world.rules.players["Rook"]["role"])
	world.rules.leave("Rook")
	var back = _client(world, 1)
	back.send("login", {"email": "a@example.com", "password": "correct horse"})
	back.send("enter", {"character": ids["Rook"]})
	if String(world.rules.players["Rook"]["role"]) != role:
		_fail("a character did not come back to its own seat")
	var late = _client(world, 9)
	late.send("login", {"email": "a@example.com", "password": "correct horse"})
	late.send("create_character", {"name": "Late"})
	late.send("enter", {"character": _id_of(late, "Late")})
	if bool(late.login_result.get("ok", false)):
		_fail("a fifth player was let into a full party")
	if not String(late.login_result.get("line", "")).contains("full"):
		_fail("a full party does not say so plainly: " + String(late.login_result.get("line", "")))
	if world.rules.players.has("Late"):
		_fail("a fifth player was dropped into a seat")
	world.queue_free()


func _test_an_interrupted_save_keeps_the_old_file() -> void:
	var world = _world(base + "/crash")
	var a = _sign_in(world, 1, "a@example.com", "correct horse", "Rook")
	var id := String(world.rules.players["Rook"]["character"])
	var file: String = world.store.character_path(id)
	var before := FileAccess.get_file_as_string(file)
	if before.is_empty():
		_fail("the character file was empty before the crash")
	world.store.fail_before_rename = true
	a.send("advance", {})
	if FileAccess.get_file_as_string(file) != before:
		_fail("an interrupted save changed the old file")
	world.store.fail_before_rename = false
	a.send("choose", {"index": 0})
	if FileAccess.get_file_as_string(file) == before:
		_fail("a save after the crash did not write")
	world.queue_free()


func _test_a_failed_login_logs_no_secret() -> void:
	var world = _world(base + "/log")
	var a = _client(world, 1)
	a.send("create_account", {"email": "a@example.com", "password": "correct horse"})
	a.send("login", {"email": "a@example.com", "password": "wrong horse"})
	var joined := "\n".join(world.accounts.log)
	if not joined.contains("a@example.com"):
		_fail("a failed login does not name the account")
	if joined.contains("wrong horse") or joined.contains("correct horse"):
		_fail("a log line holds a password")
	var account: Dictionary = world.store.load_account("a@example.com")
	if joined.contains(String(account.get("hash", ""))):
		_fail("a log line holds the hash")
	if joined.contains(String(account.get("salt", ""))):
		_fail("a log line holds the salt")
	world.queue_free()


func _test_a_second_login_is_refused_and_ticks_refresh_the_claim() -> void:
	var world = _world(base + "/lock_second")
	world.now_override = 1000.0
	var a = _sign_in(world, 1, "a@example.com", "correct horse", "Rook")
	var id := String(world.rules.players.get("Rook", {}).get("character", ""))
	var doc: Dictionary = world.store.load_character(id)
	if String(doc.get("session_id", "")).is_empty():
		_fail("the character save has no session id after login")
	if float(doc.get("login_time", 0.0)) != 1000.0:
		_fail("the character save has the wrong login time: " + str(doc.get("login_time", 0)))
	if float(doc.get("last_seen", 0.0)) != 1000.0:
		_fail("the character save has the wrong last-seen time: " + str(doc.get("last_seen", 0)))
	var session_id := String(doc.get("session_id", ""))
	# a tick or turn refreshes last_seen in memory and writes it in a batch
	world.now_override = 1010.0
	a.send("stop", {})
	if float(world._seen.get(id, 0.0)) != 1010.0:
		_fail("a request did not refresh last_seen: " + str(world._seen.get(id, 0)))
	world.flush_last_seen()
	doc = world.store.load_character(id)
	if float(doc.get("last_seen", 0.0)) != 1010.0:
		_fail("a flushed last_seen has the wrong time: " + str(doc.get("last_seen", 0)))
	if String(doc.get("session_id", "")) != session_id:
		_fail("a request changed the session id")
	# a second login for the same live character is refused with the exact line
	var b = _client(world, 2)
	b.send("login", {"email": "a@example.com", "password": "correct horse"})
	b.send("enter", {"character": id})
	if bool(b.login_result.get("ok", false)):
		_fail("a second login for the same live character was allowed")
	if String(b.login_result.get("line", "")) != "this character is already in play":
		_fail(
			"the second login did not say the exact line: " + String(b.login_result.get("line", ""))
		)
	if world.rules.players.get("Rook", {}).get("peer", 0) != 1:
		_fail("a refused second login moved the character to the other peer")
	world.queue_free()


func _test_an_expired_lock_allows_login() -> void:
	var world = _world(base + "/lock_expired")
	world.now_override = 2000.0
	var a = _sign_in(world, 1, "a@example.com", "correct horse", "Rook")
	var id := String(world.rules.players.get("Rook", {}).get("character", ""))
	var first_session := String(world.store.load_character(id).get("session_id", ""))
	# 61 seconds later, with no action from the player, the claim is free.
	world.now_override = 2061.0
	var b = _client(world, 2)
	b.send("login", {"email": "a@example.com", "password": "correct horse"})
	b.send("enter", {"character": id})
	if not bool(b.login_result.get("ok", false)):
		_fail("login after the lock expired failed: " + String(b.login_result.get("line", "")))
		world.queue_free()
		return
	var doc: Dictionary = world.store.load_character(id)
	if (
		String(doc.get("session_id", "")) == first_session
		or String(doc.get("session_id", "")).is_empty()
	):
		_fail("the expired claim was not given to the new session")
	if float(doc.get("last_seen", 0.0)) != 2061.0:
		_fail("the new claim has the wrong last-seen time: " + str(doc.get("last_seen", 0)))
	if not bool(a.login_result.get("ended", false)):
		_fail("a takeover did not tell the old session")
	if (
		String(a.login_result.get("line", ""))
		!= "Your character is now in play elsewhere. Log in again."
	):
		_fail("a takeover gave the wrong line: " + String(a.login_result.get("line", "")))
	if not a.login_visible():
		_fail("a taken-over client did not go back to the login page")
	if world.sessions.has(1):
		_fail("a takeover left the old session open")
	world.queue_free()


func _test_logout_frees_the_character() -> void:
	var world = _world(base + "/lock_logout")
	world.now_override = 3000.0
	var a = _sign_in(world, 1, "a@example.com", "correct horse", "Rook")
	var id := String(world.rules.players.get("Rook", {}).get("character", ""))
	var b = _client(world, 2)
	b.send("login", {"email": "a@example.com", "password": "correct horse"})
	a.send("logout", {})
	if not bool(a.login_result.get("ok", false)):
		_fail("logout failed: " + String(a.login_result.get("line", "")))
	if not bool(a.login_result.get("logged_out", false)):
		_fail("logout did not tell the client it logged out")
	if not a.login_visible():
		_fail("logout did not go back to the login page")
	if a.get_node_or_null("Margin/Rows/Main/LogOut") == null:
		_fail("the client has no logout button")
	var doc: Dictionary = world.store.load_character(id)
	if not String(doc.get("session_id", "")).is_empty():
		_fail("logout left the session id on the save")
	if float(doc.get("last_seen", 0.0)) != 0.0:
		_fail("logout left the last-seen time on the save: " + str(doc.get("last_seen", 0)))
	if world.rules.players.get("Rook", {}).get("online", true):
		_fail("logout left the character seated and online")
	b.send("enter", {"character": id})
	if not bool(b.login_result.get("ok", false)):
		_fail("login after logout was refused: " + String(b.login_result.get("line", "")))
	world.queue_free()


func _test_a_stale_lock_does_not_block_after_sixty_seconds() -> void:
	var world = _world(base + "/lock_stale")
	world.now_override = 4000.0
	var a = _sign_in(world, 1, "a@example.com", "correct horse", "Rook")
	var id := String(world.rules.players.get("Rook", {}).get("character", ""))
	# A dropped phone leaves an old session id and a last-seen 61 seconds back.
	var doc: Dictionary = world.store.load_character(id)
	doc["session_id"] = "sess-dropped"
	doc["login_time"] = 3900.0
	doc["last_seen"] = 3939.0
	world.store.save_character(doc)
	var b = _client(world, 2)
	b.send("login", {"email": "a@example.com", "password": "correct horse"})
	b.send("enter", {"character": id})
	if not bool(b.login_result.get("ok", false)):
		_fail(
			"a stale lock blocked login after 60 seconds: " + String(b.login_result.get("line", ""))
		)
	if String(world.store.load_character(id).get("session_id", "")) == "sess-dropped":
		_fail("the stale lock was not replaced")
	world.queue_free()


func _test_the_client_starts_on_a_login_page() -> void:
	var client = ClientScene.instantiate()
	client.address = ""
	root.add_child(client)
	if not client.login_visible():
		_fail("the client does not start on the login page")
	if client.game_visible():
		_fail("the client shows the game before a login")
	(
		client
		. receive_view(
			{
				"title": "x",
				"text": "y",
				"party": {"roles": [], "stats": {}, "health": {}, "items": [], "characters": {}},
				"journal": [],
				"buttons": [],
			}
		)
	)
	if client.login_visible():
		_fail("the login page stays after a view")
	if not client.game_visible():
		_fail("the game does not show after a view")
	client.queue_free()
	var main := FileAccess.get_file_as_string("res://main.gd")
	var guard := main.find("--connect=")
	var load := main.find("res://server/client.tscn")
	if guard < 0 or load < 0 or guard > load:
		_fail("solo play can reach the client scene without --connect=")


func _test_a_password_reset_round_trip() -> void:
	var world = _world(base + "/reset_round")
	var a = _sign_in(world, 1, "a@example.com", "correct horse", "Rook")
	# An old character save has no email field and still resets from the log.
	var id := String(world.rules.players.get("Rook", {}).get("character", ""))
	var old_doc: Dictionary = world.store.load_character(id)
	old_doc.erase("email")
	world.store.save_character(old_doc)
	a.send("request_reset", {"name": "Nobody"})
	var unknown_line := String(a.login_result.get("line", ""))
	if unknown_line != "If that name has an account, a reset token is ready.":
		_fail("an unknown name did not get the generic line: " + unknown_line)
	if not _reset_token(world, "Nobody").is_empty():
		_fail("an unknown name made a reset token")
	a.send("request_reset", {"name": "Rook"})
	if not bool(a.login_result.get("ok", false)):
		_fail("the reset request was refused: " + String(a.login_result.get("line", "")))
	if String(a.login_result.get("line", "")) != unknown_line:
		_fail("a real reset request does not give the same line as an unknown name")
	var token := _reset_token(world, "Rook")
	if token.is_empty():
		_fail("the reset request wrote no token to the log")
		world.queue_free()
		return
	var reset_reply := String(a.login_result.get("line", ""))
	if (
		reset_reply.contains(token)
		or a.login_result.has("token")
		or a.login_result.has("reset_token")
	):
		_fail("the reset reply holds the token")
	var account: Dictionary = world.store.load_account("a@example.com")
	if String(account.get("reset_hash", "")).is_empty():
		_fail("the account file has no reset hash")
	var text := FileAccess.get_file_as_string(world.store.account_path("a@example.com"))
	if text.contains(token):
		_fail("the account file holds the plain reset token")
	a.send("reset_password", {"token": token, "password": "new horse"})
	if not bool(a.login_result.get("ok", false)):
		_fail("the reset was refused: " + String(a.login_result.get("line", "")))
	account = world.store.load_account("a@example.com")
	if not String(account.get("reset_hash", "")).is_empty():
		_fail("the reset token was not used up")
	if int(account.get("rounds", 0)) != 100000:
		_fail("the reset password has the wrong round count: " + str(account.get("rounds", 0)))
	if String(account.get("salt", "")).length() != 32:
		_fail("the reset salt is not 16 bytes")
	if String(account.get("hash", "")).length() != 64:
		_fail("the reset hash is not 32 bytes")
	text = FileAccess.get_file_as_string(world.store.account_path("a@example.com"))
	if text.contains("new horse"):
		_fail("the account file holds the new plain password")
	a.send("login", {"email": "a@example.com", "password": "correct horse"})
	if bool(a.login_result.get("ok", false)):
		_fail("the old password still logs in after a reset")
	a.send("login", {"email": "a@example.com", "password": "new horse"})
	if not bool(a.login_result.get("ok", false)):
		_fail("the new password did not log in")
	world.queue_free()


func _test_an_expired_reset_token_is_refused() -> void:
	var world = _world(base + "/reset_expired")
	world.accounts.now_override = 1000.0
	var a = _sign_in(world, 1, "a@example.com", "correct horse", "Rook")
	a.send("request_reset", {"name": "Rook"})
	var token := _reset_token(world, "Rook")
	if token.is_empty():
		_fail("the expired reset test got no token")
		world.queue_free()
		return
	world.accounts.now_override = 2801.0
	a.send("reset_password", {"token": token, "password": "new horse"})
	if bool(a.login_result.get("ok", false)):
		_fail("an expired reset token was accepted")
	if String(a.login_result.get("line", "")) != "That reset token is not valid.":
		_fail(
			"an expired token did not say the exact line: " + String(a.login_result.get("line", ""))
		)
	world.queue_free()


func _test_a_reused_reset_token_is_refused() -> void:
	var world = _world(base + "/reset_reused")
	var a = _sign_in(world, 1, "a@example.com", "correct horse", "Rook")
	a.send("request_reset", {"name": "Rook"})
	var token := _reset_token(world, "Rook")
	if token.is_empty():
		_fail("the reused reset test got no token")
		world.queue_free()
		return
	a.send("reset_password", {"token": token, "password": "new horse"})
	if not bool(a.login_result.get("ok", false)):
		_fail("the first reset was refused")
	a.send("reset_password", {"token": token, "password": "other horse"})
	if bool(a.login_result.get("ok", false)):
		_fail("a used reset token was accepted again")
	if String(a.login_result.get("line", "")) != "That reset token is not valid.":
		_fail(
			"a reused token did not say the exact line: " + String(a.login_result.get("line", ""))
		)
	world.queue_free()


func _test_a_bad_email_is_refused() -> void:
	var world = _world(base + "/reset_email")
	var a = _sign_in(world, 1, "a@example.com", "correct horse", "Rook")
	a.send("request_reset", {"name": "Rook", "email": "bad"})
	if bool(a.login_result.get("ok", false)):
		_fail("a bad email was accepted")
	if String(a.login_result.get("line", "")) != "That email is not a valid address.":
		_fail("a bad email did not say the exact line: " + String(a.login_result.get("line", "")))
	if not _reset_token(world, "Rook").is_empty():
		_fail("a bad email still made a reset token")
	var id := String(world.rules.players.get("Rook", {}).get("character", ""))
	a.send("set_email", {"character": id, "email": "a@example.com"})
	if not bool(a.login_result.get("ok", false)):
		_fail("the character email was not saved: " + String(a.login_result.get("line", "")))
	a.send("request_reset", {"name": "Rook", "email": "b@example.com"})
	if not bool(a.login_result.get("ok", false)):
		_fail("a wrong email did not get the generic reply")
	if not _reset_token(world, "Rook").is_empty():
		_fail("a wrong email still made a reset token")
	a.send("request_reset", {"name": "Rook", "email": "a@example.com"})
	if _reset_token(world, "Rook").is_empty():
		_fail("the right email did not make a reset token")
	world.queue_free()


func _test_a_reset_ends_a_live_session() -> void:
	var world = _world(base + "/reset_session")
	var a = _sign_in(world, 1, "a@example.com", "correct horse", "Rook")
	var id := String(world.rules.players.get("Rook", {}).get("character", ""))
	a.send("request_reset", {"name": "Rook"})
	var token := _reset_token(world, "Rook")
	if token.is_empty():
		_fail("the session reset test got no token")
		world.queue_free()
		return
	a.send("reset_password", {"token": token, "password": "new horse"})
	if not bool(a.login_result.get("ok", false)):
		_fail("the session reset was refused")
	var doc: Dictionary = world.store.load_character(id)
	if not String(doc.get("session_id", "")).is_empty():
		_fail("the reset left the live session id on the character")
	if bool(world.rules.players.get("Rook", {}).get("online", true)):
		_fail("the reset left the character online in the party")
	if world.sessions.has(1):
		_fail("the reset left the live peer session open")
	a.send("login", {"email": "a@example.com", "password": "new horse"})
	a.send("enter", {"character": id})
	if not bool(a.login_result.get("ok", false)):
		_fail("the character did not come back after the reset")
	world.queue_free()


func _test_a_reset_ends_every_session_of_the_account() -> void:
	var world = _world(base + "/reset_account_sessions")
	var a = _sign_in(world, 1, "a@example.com", "correct horse", "Rook")
	var rook_id := String(world.rules.players.get("Rook", {}).get("character", ""))
	var b = _client(world, 2)
	b.send("login", {"email": "a@example.com", "password": "correct horse"})
	if not bool(b.login_result.get("ok", false)):
		_fail("the second peer did not log in to the same account")
	b.send("create_character", {"name": "Wren"})
	var wren_id := _id_of(b, "Wren")
	if wren_id.is_empty():
		_fail("the second character was not made")
		world.queue_free()
		return
	b.send("enter", {"character": wren_id})
	if not bool(b.login_result.get("ok", false)):
		_fail("the second character did not enter: " + String(b.login_result.get("line", "")))
	var idle = _client(world, 3)
	idle.send("login", {"email": "a@example.com", "password": "correct horse"})
	if not bool(idle.login_result.get("ok", false)):
		_fail("the idle login did not log in")
	_sign_in(world, 4, "b@example.com", "other horse", "Other")
	var other_id := String(world.rules.players.get("Other", {}).get("character", ""))
	if not world.sessions.has(1) or not world.sessions.has(2) or not world.sessions.has(3):
		_fail("the account sessions were not all live before the reset")
	idle.send("request_reset", {"name": "Rook"})
	var token := _reset_token(world, "Rook")
	if token.is_empty():
		_fail("the account session reset test got no token")
		world.queue_free()
		return
	idle.send("reset_password", {"token": token, "password": "new horse"})
	if not bool(idle.login_result.get("ok", false)):
		_fail("the account session reset was refused")
	for peer: int in [1, 2, 3]:
		if world.sessions.has(peer):
			_fail("the reset left peer " + str(peer) + " logged in")
	for name: String in ["Rook", "Wren"]:
		if bool(world.rules.players.get(name, {}).get("online", true)):
			_fail("the reset left " + name + " online in the party")
	for id: String in [rook_id, wren_id]:
		var doc: Dictionary = world.store.load_character(id)
		if not String(doc.get("session_id", "")).is_empty():
			_fail("the reset left a session id on character " + id)
	if idle.login_result.has("view"):
		_fail("the reset login answer still carried a view")
	for ended_client: Variant in [a, b]:
		if not bool(ended_client.login_result.get("ended", false)):
			_fail("a reset did not tell an ended session")
		if String(ended_client.login_result.get("line", "")) != "Your session ended. Log in again.":
			_fail(
				(
					"an ended session got the wrong line: "
					+ String(ended_client.login_result.get("line", ""))
				)
			)
		if not ended_client.login_visible():
			_fail("an ended session did not go back to the login page")
	if not bool(idle.login_result.get("reset", false)):
		_fail("the reset requester did not see the reset reply")
	idle.send("enter", {"character": wren_id})
	if bool(idle.login_result.get("ok", false)):
		_fail("an ended idle login could still enter a character")
	if not world.sessions.has(4):
		_fail("the reset ended a session of another account")
	if bool(world.rules.players.get("Other", {}).get("online", false)) == false:
		_fail("the reset took another account's character out of play")
	var other_doc: Dictionary = world.store.load_character(other_id)
	if String(other_doc.get("session_id", "")).is_empty():
		_fail("the reset cleared another account's character lock")
	a.send("login", {"email": "a@example.com", "password": "new horse"})
	if not bool(a.login_result.get("ok", false)):
		_fail("the new password did not log in after the reset")
	a.send("enter", {"character": rook_id})
	if not bool(a.login_result.get("ok", false)):
		_fail("the character did not come back after the reset")
	b.send("login", {"email": "a@example.com", "password": "new horse"})
	b.send("enter", {"character": wren_id})
	if not bool(b.login_result.get("ok", false)):
		_fail("the other character did not come back after the reset")
	world.queue_free()


## Starts the real server as its own process, joins it with the real client, and
## reads the reset token from the server's printed log. The token then resets the
## password, so the printed line is the one a server keeper would pass on.
func _test_a_real_server_prints_the_reset_token() -> void:
	# Free the clients the other tests left in the tree, so the real client keeps
	# the RPC path `/root/World/Net` that the server expects.
	for child: Node in root.get_children():
		child.queue_free()
	await process_frame
	var data_dir := ProjectSettings.globalize_path(base + "/real_server")
	var server: Dictionary = await _start_real_server(data_dir)
	if server.is_empty():
		return
	var client = ClientScene.instantiate()
	client.address = "127.0.0.1"
	client.port = int(server["port"])
	root.add_child(client)
	await _check_real_token(client, server)
	client.queue_free()
	await process_frame
	_stop_real_server(server)


# gdlint: disable=max-returns
func _check_real_token(client, server: Dictionary) -> void:
	if not await _wait_real_connected(client):
		_fail("the client did not connect to the real server")
		return
	var made: Dictionary = await _real_ask(
		client, server, "create_account", {"email": "real@example.com", "password": "correct horse"}
	)
	if not bool(made.get("ok", false)):
		_fail("the real server did not make the account: " + String(made.get("line", "")))
		return
	var character: Dictionary = await _real_ask(
		client, server, "create_character", {"name": "RealRook"}
	)
	if not bool(character.get("ok", false)):
		_fail("the real server did not make the character: " + String(character.get("line", "")))
		return
	var asked: Dictionary = await _real_ask(client, server, "request_reset", {"name": "RealRook"})
	if String(asked.get("line", "")) != "If that name has an account, a reset token is ready.":
		_fail(
			"the real server did not give the generic reset line: " + String(asked.get("line", ""))
		)
	var token := await _real_token(server, "RealRook")
	if token.is_empty():
		_fail("the real server printed no reset token")
		return
	if token.length() != 64:
		_fail("the printed reset token is not 64 characters: " + str(token.length()))
		return
	var done: Dictionary = await _real_ask(
		client, server, "reset_password", {"token": token, "password": "new horse"}
	)
	if not bool(done.get("ok", false)):
		_fail("the token from the real server log did not reset: " + String(done.get("line", "")))
		return
	if String(done.get("line", "")) != "Password reset. Log in with the new password.":
		_fail("the real reset did not give the exact line: " + String(done.get("line", "")))
	var back: Dictionary = await _real_ask(
		client, server, "login", {"email": "real@example.com", "password": "new horse"}
	)
	if not bool(back.get("ok", false)):
		_fail("the new password did not log in on the real server: " + String(back.get("line", "")))


## Starts the real world server as its own process and waits for WORLD READY.
func _start_real_server(data_dir: String, extra_args: Array = []) -> Dictionary:
	var game_dir := ProjectSettings.globalize_path("res://").trim_suffix("/")
	var last := ""
	for attempt: int in 4:
		var port := 20000 + int((Time.get_ticks_usec() / 13 + attempt * 7919) % 20000)
		var args: Array = [
			"--headless",
			"--path",
			game_dir,
			"res://server/world.tscn",
			"--port=" + str(port),
			"--data=" + data_dir,
		]
		args.append_array(extra_args)
		var info: Dictionary = OS.execute_with_pipe(OS.get_executable_path(), args, false)
		if info.is_empty():
			_fail("the real server process did not start")
			return {}
		var server := {
			"pid": int(info["pid"]),
			"port": port,
			"stdio": info["stdio"],
			"stderr": info["stderr"],
			"lines": [],
			"errors": [],
		}
		if await _wait_real_ready(server):
			return server
		last = "\n".join(PackedStringArray(server["lines"] + server["errors"]))
		_stop_real_server(server)
	_fail("the real server did not become ready: " + last)
	return {}


func _wait_real_ready(server: Dictionary) -> bool:
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < 15000:
		_pump_real(server)
		for line: String in server["lines"]:
			if line.begins_with("WORLD READY "):
				return true
		for line: String in server["errors"]:
			if line.contains("cannot listen"):
				return false
		if not OS.is_process_running(int(server["pid"])):
			return false
		await create_timer(0.05).timeout
	return false


## Stops the server process and closes its pipes.
func _stop_real_server(server: Dictionary) -> void:
	var pid := int(server.get("pid", -1))
	if pid > 0 and OS.is_process_running(pid):
		OS.kill(pid)
	var start := Time.get_ticks_msec()
	while pid > 0 and OS.is_process_running(pid) and Time.get_ticks_msec() - start < 2000:
		OS.delay_msec(20)
	for key: String in ["stdio", "stderr"]:
		var pipe: FileAccess = server.get(key)
		if pipe != null:
			pipe.close()


## Reads whatever the server process printed since the last call.
func _pump_real(server: Dictionary) -> void:
	for key: String in ["stdio", "stderr"]:
		var pipe: FileAccess = server[key]
		var into: Array = server["lines"] if key == "stdio" else server["errors"]
		while true:
			var line := pipe.get_line()
			if line.is_empty():
				break
			into.append(line)


func _wait_real_connected(client) -> bool:
	var state := {"done": false, "ok": false}
	var api: MultiplayerAPI = client.multiplayer
	var on_connected := func() -> void:
		state["done"] = true
		state["ok"] = true
	var on_failed := func() -> void: state["done"] = true
	api.connected_to_server.connect(on_connected)
	api.connection_failed.connect(on_failed)
	var start := Time.get_ticks_msec()
	while not bool(state["done"]) and Time.get_ticks_msec() - start < 10000:
		await create_timer(0.05).timeout
	api.connected_to_server.disconnect(on_connected)
	api.connection_failed.disconnect(on_failed)
	return bool(state["ok"])


## Sends one request over the real network and waits for the server's answer.
func _real_ask(client, server: Dictionary, action: String, payload: Dictionary) -> Dictionary:
	var box := {"done": false, "answer": {}}
	var net: Node = client.get_node("Net")
	var take := func(result: Dictionary) -> void:
		if bool(box["done"]):
			return
		box["done"] = true
		box["answer"] = result
	net.login_received.connect(take)
	client.send(action, payload)
	var start := Time.get_ticks_msec()
	while not bool(box["done"]) and Time.get_ticks_msec() - start < 10000:
		_pump_real(server)
		await create_timer(0.02).timeout
	net.login_received.disconnect(take)
	if not bool(box["done"]):
		_fail("the real server did not answer " + action)
	return box["answer"]


## Waits for the server process to print the reset token line and returns the
## token from it.
func _real_token(server: Dictionary, name: String) -> String:
	var prefix := "reset token for " + name + ": "
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < 10000:
		_pump_real(server)
		for line: String in server["lines"]:
			if line.begins_with(prefix):
				return line.trim_prefix(prefix)
		if not OS.is_process_running(int(server["pid"])):
			break
		await create_timer(0.05).timeout
	return ""


func _first_token(text: String) -> String:
	var re := RegEx.new()
	re.compile("[0-9a-f]{64}")
	var found := re.search(text)
	return found.get_string() if found != null else ""


func _test_mail_sends_the_reset_token() -> void:
	var world = _world(base + "/mail")
	var a = _sign_in(world, 1, "a@example.com", "correct horse", "Rook")
	var failed: Array = []
	world.accounts.mail_sender = func(to, subject, body):
		failed.append([to, subject, body])
		return false
	a.send("request_reset", {"name": "Rook"})
	if (
		String(a.login_result.get("line", ""))
		!= "If that name has an account, a reset token is ready."
	):
		_fail("a failed mail changed the generic reset reply")
	var joined := "\n".join(world.accounts.log)
	if not joined.contains("reset token for Rook: mail failed"):
		_fail("a failed mail did not say so in the log")
	if not _first_token(joined).is_empty():
		_fail("a failed mail wrote the token into the log")
	if failed.size() != 1 or String(failed[0][0]) != "a@example.com":
		_fail("the failed mail did not go to the account email")
	if String(failed[0][1]) != Accounts.RESET_SUBJECT:
		_fail("the reset mail has the wrong subject: " + String(failed[0][1]))
	var mails: Array = []
	world.accounts.mail_sender = func(to, subject, body):
		mails.append({"to": to, "subject": subject, "body": body})
		return true
	a.send("request_reset", {"name": "Rook"})
	if mails.size() != 1:
		_fail("the reset mail was not sent: " + str(mails.size()))
		world.queue_free()
		return
	var body := String(mails[0]["body"])
	var token := _first_token(body)
	if token.is_empty():
		_fail("the reset mail body holds no token")
		world.queue_free()
		return
	if String(mails[0]["to"]) != "a@example.com":
		_fail("the reset mail went to the wrong address: " + String(mails[0]["to"]))
	joined = "\n".join(world.accounts.log)
	if not _first_token(joined).is_empty():
		_fail("the server log holds the token while mail is set up")
	if not joined.contains("reset token for Rook: sent"):
		_fail("the log does not say the reset mail was sent")
	a.send("reset_password", {"token": token, "password": "new horse"})
	if not bool(a.login_result.get("ok", false)):
		_fail("the token from the mail did not reset: " + String(a.login_result.get("line", "")))
	world.queue_free()


func _test_mail_payload_shape() -> void:
	var sender = MailScript.new()
	if sender.ready_to_send():
		_fail("a mail sender with no key says it is ready")
	sender.from = "Unacceptable Online <no-reply@example.com>"
	sender.key = "test-key"
	if not sender.ready_to_send():
		_fail("a mail sender with a key and a from address is not ready")
	var payload: Dictionary = sender.build_payload("a@example.com", "Subject", "Body")
	if String(payload.get("from", "")) != sender.from:
		_fail("the mail payload has the wrong from")
	if payload.get("to", []) != ["a@example.com"]:
		_fail("the mail payload has the wrong to list")
	if String(payload.get("subject", "")) != "Subject" or String(payload.get("text", "")) != "Body":
		_fail("the mail payload has the wrong subject or text")
	var seen: Array = []
	sender.send_hook = func(to, subject, body):
		seen.append([to, subject, body])
		return true
	if not sender.send("a@example.com", "Subject", "Body"):
		_fail("the mail hook did not take the mail")
	if seen.size() != 1:
		_fail("the mail hook saw " + str(seen.size()) + " mails")
	sender.free()


func _test_unknown_email_does_the_same_hash_work() -> void:
	var world = _world(base + "/hashwork")
	world.now_override = 1000.0
	var a = _client(world, 1)
	a.send("create_account", {"email": "a@example.com", "password": "correct horse"})
	world.accounts.verify_work = 0
	a.send("login", {"email": "nobody@example.com", "password": "some password"})
	var unknown_work: int = int(world.accounts.verify_work)
	var unknown_line := String(a.login_result.get("line", ""))
	world.accounts.verify_work = 0
	a.send("login", {"email": "a@example.com", "password": "wrong horse"})
	var known_work: int = int(world.accounts.verify_work)
	var known_line := String(a.login_result.get("line", ""))
	if unknown_work != known_work:
		_fail(
			(
				"an unknown email does different hash work: "
				+ str(unknown_work)
				+ " vs "
				+ str(known_work)
			)
		)
	if unknown_work < Accounts.ROUNDS:
		_fail("an unknown email did too little hash work: " + str(unknown_work))
	if unknown_line != known_line:
		_fail("an unknown email gives a different line: " + unknown_line + " vs " + known_line)
	world.queue_free()


func _test_repeated_account_tries_are_throttled() -> void:
	var world = _world(base + "/throttle")
	world.now_override = 1000.0
	var a = _client(world, 1)
	for i: int in 10:
		a.send("request_reset", {"name": "Nobody"})
		if not bool(a.login_result.get("reset", false)):
			_fail("a reset request before the limit had no reset flag")
	a.send("request_reset", {"name": "Nobody"})
	if String(a.login_result.get("line", "")) != "Too many tries. Wait a minute and try again.":
		_fail("the eleventh try was not throttled: " + String(a.login_result.get("line", "")))
	if not bool(a.login_result.get("reset", false)):
		_fail("a throttled reset request lost its reset flag")
	var b = _client(world, 2)
	b.send("request_reset", {"name": "Nobody"})
	if String(b.login_result.get("line", "")) != "Too many tries. Wait a minute and try again.":
		_fail(
			(
				"a new connection reset the count for the same name: "
				+ String(b.login_result.get("line", ""))
			)
		)
	b.send("request_reset", {"name": "Somebody"})
	if (
		String(b.login_result.get("line", ""))
		!= "If that name has an account, a reset token is ready."
	):
		_fail("a different name was throttled: " + String(b.login_result.get("line", "")))
	world.now_override = 1061.0
	a.send("request_reset", {"name": "Nobody"})
	if (
		String(a.login_result.get("line", ""))
		!= "If that name has an account, a reset token is ready."
	):
		_fail(
			"the peer stayed throttled after the window: " + String(a.login_result.get("line", ""))
		)
	world.queue_free()


func _test_the_try_limit_counts_the_network_address() -> void:
	var world = _world(base + "/limits_address")
	world.now_override = 3000.0
	world.peer_addresses[1] = "10.0.0.1"
	var a = _client(world, 1)
	for i: int in 10:
		a.send("login", {"email": "a@example.com", "password": "wrong horse"})
	a.send("login", {"email": "a@example.com", "password": "wrong horse"})
	if String(a.login_result.get("line", "")) != "Too many tries. Wait a minute and try again.":
		_fail("the eleventh login was not throttled: " + String(a.login_result.get("line", "")))
	world.peer_addresses[2] = "10.0.0.1"
	var b = _client(world, 2)
	b.send("login", {"email": "b@example.com", "password": "wrong horse"})
	if String(b.login_result.get("line", "")) != "Too many tries. Wait a minute and try again.":
		_fail(
			(
				"a new connection from the same address was not throttled: "
				+ String(b.login_result.get("line", ""))
			)
		)
	world.peer_addresses[3] = "10.0.0.2"
	var c = _client(world, 3)
	c.send("login", {"email": "c@example.com", "password": "wrong horse"})
	if String(c.login_result.get("line", "")) != "No account with that email and password.":
		_fail("a different address was throttled: " + String(c.login_result.get("line", "")))
	world.queue_free()


func _test_the_try_limit_survives_a_restart() -> void:
	var path := base + "/limits_restart"
	var world = _world(path)
	world.now_override = 2000.0
	world.peer_addresses[1] = "10.0.0.1"
	var a = _client(world, 1)
	for i: int in 10:
		a.send("request_reset", {"name": "Nobody"})
	a.send("request_reset", {"name": "Nobody"})
	if String(a.login_result.get("line", "")) != "Too many tries. Wait a minute and try again.":
		_fail("the limit did not hold before the restart")
	world.free()
	var again = _world(path)
	again.now_override = 2000.0
	again.peer_addresses[2] = "10.0.0.1"
	var b = _client(again, 2)
	b.send("request_reset", {"name": "Nobody"})
	if String(b.login_result.get("line", "")) != "Too many tries. Wait a minute and try again.":
		_fail("a restart reset the try limit: " + String(b.login_result.get("line", "")))
	again.peer_addresses[3] = "10.0.0.2"
	var c = _client(again, 3)
	c.send("request_reset", {"name": "Somebody"})
	if (
		String(c.login_result.get("line", ""))
		!= "If that name has an account, a reset token is ready."
	):
		_fail(
			(
				"a different address was throttled after the restart: "
				+ String(c.login_result.get("line", ""))
			)
		)
	again.queue_free()


func _test_the_character_cap() -> void:
	var world = _world(base + "/cap")
	var a = _client(world, 1)
	a.send("create_account", {"email": "a@example.com", "password": "correct horse"})
	for i: int in Accounts.MAX_CHARACTERS:
		a.send("create_character", {"name": "Rook" + str(i)})
		if not bool(a.login_result.get("ok", false)):
			_fail(
				"character " + str(i) + " was not made: " + String(a.login_result.get("line", ""))
			)
	a.send("create_character", {"name": "OneTooMany"})
	if bool(a.login_result.get("ok", false)):
		_fail("the account made more than its characters")
	if (
		String(a.login_result.get("line", ""))
		!= "This account has all its characters. Delete one first."
	):
		_fail("the character cap line is not clear: " + String(a.login_result.get("line", "")))
	world.queue_free()


func _test_an_invite_code_is_needed() -> void:
	var world = _world(base + "/invite")
	world.accounts.invite = "open-sesame"
	var a = _client(world, 1)
	a.send("create_account", {"email": "a@example.com", "password": "correct horse"})
	if bool(a.login_result.get("ok", false)):
		_fail("an account was made with no invite code")
	if String(a.login_result.get("line", "")) != "That invite code is not right.":
		_fail("a missing invite code does not say so: " + String(a.login_result.get("line", "")))
	(
		a
		. send(
			"create_account",
			{"email": "a@example.com", "password": "correct horse", "invite": "wrong"},
		)
	)
	if bool(a.login_result.get("ok", false)):
		_fail("an account was made with a wrong invite code")
	(
		a
		. send(
			"create_account",
			{"email": "a@example.com", "password": "correct horse", "invite": "open-sesame"},
		)
	)
	if not bool(a.login_result.get("ok", false)):
		_fail(
			(
				"the right invite code did not make the account: "
				+ String(a.login_result.get("line", ""))
			)
		)
	world.queue_free()


func _test_the_client_sends_the_invite_code() -> void:
	var client = ClientScene.instantiate()
	client.address = ""
	root.add_child(client)
	var sent: Array = []
	client.link = func(message: Dictionary) -> void: sent.append(message)
	var email: LineEdit = client.get_node("Margin/Rows/Main/Login/LoginForm/Email")
	var password: LineEdit = client.get_node("Margin/Rows/Main/Login/LoginForm/Password")
	var invite: LineEdit = client.get_node("Margin/Rows/Main/Login/LoginForm/Invite")
	var make: Button = client.get_node("Margin/Rows/Main/Login/LoginForm/CreateAccount")
	email.text = "a@example.com"
	password.text = "correct horse"
	invite.text = "open-sesame"
	make.emit_signal("pressed")
	if sent.size() != 1:
		_fail("the client did not send one create_account message")
		client.queue_free()
		return
	var payload: Dictionary = sent[0].get("payload", {})
	if String(payload.get("invite", "")) != "open-sesame":
		_fail("the client did not send the invite code")
	client.queue_free()


func _test_a_ping_keeps_the_claim_alive() -> void:
	var world = _world(base + "/ping")
	world.now_override = 5000.0
	var a = _sign_in(world, 1, "a@example.com", "correct horse", "Rook")
	var id := String(world.rules.players.get("Rook", {}).get("character", ""))
	world.now_override = 5055.0
	a.send("ping", {})
	world.flush_last_seen()
	var doc: Dictionary = world.store.load_character(id)
	if float(doc.get("last_seen", 0.0)) != 5055.0:
		_fail("a ping did not refresh last_seen: " + str(doc.get("last_seen", 0)))
	var b = _client(world, 2)
	b.send("login", {"email": "a@example.com", "password": "correct horse"})
	b.send("enter", {"character": id})
	if bool(b.login_result.get("ok", false)):
		_fail("a logged-in character was taken over after a ping")
	if String(b.login_result.get("line", "")) != "this character is already in play":
		_fail("a ping did not keep the lock line: " + String(b.login_result.get("line", "")))
	world.queue_free()


func _test_the_client_sends_a_ping_in_play() -> void:
	var client = ClientScene.instantiate()
	client.address = ""
	root.add_child(client)
	var sent: Array = []
	client.link = func(message: Dictionary) -> void: sent.append(String(message.get("action", "")))
	client._keep_alive(21.0)
	if not sent.is_empty():
		_fail("the client sent a ping before it was in play")
	(
		client
		. receive_view(
			{
				"title": "x",
				"text": "y",
				"party": {"roles": [], "stats": {}, "health": {}, "items": [], "characters": {}},
				"journal": [],
				"buttons": [],
			}
		)
	)
	client._keep_alive(21.0)
	if not sent.has("ping"):
		_fail("the client did not send a ping in play: " + str(sent))
	client.queue_free()


func _test_change_password_ends_other_sessions() -> void:
	var world = _world(base + "/change_password")
	world.now_override = 6000.0
	var a = _sign_in(world, 1, "a@example.com", "correct horse", "Rook")
	var b = _client(world, 2)
	b.send("login", {"email": "a@example.com", "password": "correct horse"})
	if not bool(b.login_result.get("ok", false)):
		_fail("the second peer did not log in")
	a.send("change_password", {"current": "wrong horse", "password": "new horse"})
	if bool(a.login_result.get("ok", false)):
		_fail("a wrong current password changed the password")
	if String(a.login_result.get("line", "")) != "That password is not right.":
		_fail(
			"a wrong current password got the wrong line: " + String(a.login_result.get("line", ""))
		)
	if not bool(a.login_result.get("stay", false)):
		_fail("a change password reply does not keep the page")
	a.send("change_password", {"current": "correct horse", "password": "short"})
	if bool(a.login_result.get("ok", false)):
		_fail("a short new password was accepted")
	a.send("change_password", {"current": "correct horse", "password": "new horse"})
	if not bool(a.login_result.get("ok", false)):
		_fail("the password change failed: " + String(a.login_result.get("line", "")))
	if String(a.login_result.get("line", "")) != "Password changed.":
		_fail("the password change gave the wrong line: " + String(a.login_result.get("line", "")))
	if world.sessions.has(2):
		_fail("the password change left the other session open")
	if not world.sessions.has(1):
		_fail("the password change ended the current session")
	if not bool(a.login_result.get("stay", false)):
		_fail("the password change did not keep the current page")
	if not bool(b.login_result.get("ended", false)):
		_fail("the password change did not tell the other session")
	if not bool(world.rules.players.get("Rook", {}).get("online", false)):
		_fail("the password change took the current character out of play")
	a.send("login", {"email": "a@example.com", "password": "correct horse"})
	if bool(a.login_result.get("ok", false)):
		_fail("the old password still logs in after a change")
	a.send("login", {"email": "a@example.com", "password": "new horse"})
	if not bool(a.login_result.get("ok", false)):
		_fail("the new password did not log in after a change")
	world.queue_free()


func _test_rename_and_delete_character() -> void:
	var world = _world(base + "/housekeep")
	world.now_override = 7000.0
	var a = _sign_in(world, 1, "a@example.com", "correct horse", "Rook")
	var rook_id := String(world.rules.players.get("Rook", {}).get("character", ""))
	a.send("create_character", {"name": "Wren"})
	var wren_id := _id_of(a, "Wren")
	if wren_id.is_empty():
		_fail("the second character was not made")
		world.queue_free()
		return
	a.send("rename_character", {"character": rook_id, "name": "Rook Two"})
	if bool(a.login_result.get("ok", false)):
		_fail("a character in play was renamed")
	if String(a.login_result.get("line", "")) != "That character is in play. Log out first.":
		_fail(
			(
				"renaming a character in play got the wrong line: "
				+ String(a.login_result.get("line", ""))
			)
		)
	if not bool(a.login_result.get("stay", false)):
		_fail("a rename refusal does not keep the page")
	a.send("rename_character", {"character": wren_id, "name": "Rook"})
	if bool(a.login_result.get("ok", false)):
		_fail("a rename took a taken name")
	if String(a.login_result.get("line", "")) != "That name is taken.":
		_fail("a taken rename name got the wrong line: " + String(a.login_result.get("line", "")))
	a.send("rename_character", {"character": wren_id, "name": "Wren Two"})
	if not bool(a.login_result.get("ok", false)):
		_fail("the rename failed: " + String(a.login_result.get("line", "")))
	if String(world.store.load_character(wren_id).get("name", "")) != "Wren Two":
		_fail("the renamed character file holds the old name")
	if _id_of(a, "Wren Two").is_empty() or not _id_of(a, "Wren").is_empty():
		_fail("the character list did not change after the rename")
	a.send("delete_character", {"character": rook_id})
	if bool(a.login_result.get("ok", false)):
		_fail("a character in play was deleted")
	a.send("delete_character", {"character": wren_id})
	if not bool(a.login_result.get("ok", false)):
		_fail("the character delete failed: " + String(a.login_result.get("line", "")))
	if FileAccess.file_exists(world.store.character_path(wren_id)):
		_fail("the deleted character file is still there")
	if not _id_of(a, "Wren Two").is_empty():
		_fail("the character list still holds the deleted character")
	var b = _sign_in(world, 2, "b@example.com", "other horse", "Other")
	b.send("delete_character", {"character": rook_id})
	if bool(b.login_result.get("ok", false)):
		_fail("another account deleted a character")
	if String(b.login_result.get("line", "")) != "That character is not yours.":
		_fail(
			"another account's delete got the wrong line: " + String(b.login_result.get("line", ""))
		)
	world.queue_free()


func _test_delete_account() -> void:
	var world = _world(base + "/delete_account")
	world.now_override = 8000.0
	var a = _sign_in(world, 1, "a@example.com", "correct horse", "Rook")
	var id := String(world.rules.players.get("Rook", {}).get("character", ""))
	var b = _client(world, 2)
	b.send("login", {"email": "a@example.com", "password": "correct horse"})
	a.send("delete_account", {"password": "wrong horse"})
	if bool(a.login_result.get("ok", false)):
		_fail("a wrong password deleted the account")
	if String(a.login_result.get("line", "")) != "That password is not right.":
		_fail(
			"a wrong delete password got the wrong line: " + String(a.login_result.get("line", ""))
		)
	if world.store.load_account("a@example.com").is_empty():
		_fail("a wrong password still removed the account")
	a.send("delete_account", {"password": "correct horse"})
	if not bool(a.login_result.get("ok", false)):
		_fail("the account delete failed: " + String(a.login_result.get("line", "")))
	if not bool(a.login_result.get("deleted", false)):
		_fail("the account delete did not tell the client it was deleted")
	if not a.login_visible():
		_fail("the account delete did not go back to the login page")
	if not world.store.load_account("a@example.com").is_empty():
		_fail("the account file is still there")
	if FileAccess.file_exists(world.store.character_path(id)):
		_fail("the character file is still there after the account delete")
	if world.sessions.has(1) or world.sessions.has(2):
		_fail("the account delete left a session open")
	if bool(world.rules.players.get("Rook", {}).get("online", false)):
		_fail("the account delete left the character in play")
	if not bool(b.login_result.get("ended", false)):
		_fail("the account delete did not tell the other session")
	world.queue_free()


func _test_change_account_email() -> void:
	var world = _world(base + "/change_email")
	world.now_override = 9000.0
	var a = _sign_in(world, 1, "a@example.com", "correct horse", "Rook", "a@example.com")
	var id := String(world.rules.players.get("Rook", {}).get("character", ""))
	var old_account: Dictionary = world.store.load_account("a@example.com")
	var other = _client(world, 2)
	other.send("create_account", {"email": "b@example.com", "password": "other horse"})
	a.send("change_account_email", {"password": "wrong horse", "email": "new@example.com"})
	if bool(a.login_result.get("ok", false)):
		_fail("a wrong password changed the account email")
	a.send("change_account_email", {"password": "correct horse", "email": "bad"})
	if bool(a.login_result.get("ok", false)):
		_fail("a bad account email was accepted")
	a.send("change_account_email", {"password": "correct horse", "email": "b@example.com"})
	if bool(a.login_result.get("ok", false)):
		_fail("a taken account email was accepted")
	a.send("change_account_email", {"password": "correct horse", "email": "new@example.com"})
	if not bool(a.login_result.get("ok", false)):
		_fail("the account email change failed: " + String(a.login_result.get("line", "")))
	if String(a.login_result.get("line", "")) != "Check the new email for a code.":
		_fail(
			(
				"the email change request gave the wrong line: "
				+ String(a.login_result.get("line", ""))
			)
		)
	if not bool(a.login_result.get("stay", false)):
		_fail("the account email change request did not keep the page")
	# Nothing moves until the code comes back.
	if world.store.load_account("a@example.com").is_empty():
		_fail("the account moved before the code was confirmed")
	if not world.store.load_account("new@example.com").is_empty():
		_fail("the new email exists before the code was confirmed")
	var pending: Dictionary = world.store.load_account("a@example.com")
	if String(pending.get("pending_email", "")) != "new@example.com":
		_fail("the pending email was not saved")
	if String(pending.get("email_change_hash", "")).is_empty():
		_fail("the email change code hash was not saved")
	var code := _email_change_code(world, "a@example.com")
	if code.is_empty():
		_fail("the email change request wrote no code")
		world.queue_free()
		return
	var text := FileAccess.get_file_as_string(world.store.account_path("a@example.com"))
	if text.contains(code):
		_fail("the account file holds the plain email change code")
	if String(a.login_result.get("line", "")) == code:
		_fail("the reply holds the email change code")
	a.send("confirm_email_change", {"token": "bad"})
	if bool(a.login_result.get("ok", false)):
		_fail("a bad email change code was accepted")
	if String(a.login_result.get("line", "")) != "That confirmation code is not valid.":
		_fail("a bad code gave the wrong line: " + String(a.login_result.get("line", "")))
	a.send("confirm_email_change", {"token": code})
	if not bool(a.login_result.get("ok", false)):
		_fail("the account email change failed: " + String(a.login_result.get("line", "")))
	if not bool(a.login_result.get("stay", false)):
		_fail("the account email change did not keep the page")
	if not world.store.load_account("a@example.com").is_empty():
		_fail("the old account file is still there")
	var moved: Dictionary = world.store.load_account("new@example.com")
	if moved.is_empty() or String(moved.get("id", "")) != String(old_account.get("id", "")):
		_fail("the account did not move to the new email")
	if String(world.store.load_character(id).get("email", "")) != "new@example.com":
		_fail("the character email did not move with the account")
	if not String(moved.get("email_change_hash", "")).is_empty():
		_fail("the email change code was not used up")
	if not world.sessions.has(1):
		_fail("the account email change ended the current session")
	a.send("confirm_email_change", {"token": code})
	if bool(a.login_result.get("ok", false)):
		_fail("the email change code worked twice")
	a.send("login", {"email": "a@example.com", "password": "correct horse"})
	if bool(a.login_result.get("ok", false)):
		_fail("the old email still logs in")
	a.send("login", {"email": "new@example.com", "password": "correct horse"})
	if not bool(a.login_result.get("ok", false)):
		_fail("the new email did not log in: " + String(a.login_result.get("line", "")))
	# With a mail sender the code goes to the new address and not to the log.
	var mails: Array = []
	world.accounts.mail_sender = func(to, subject, body):
		mails.append({"to": to, "subject": subject, "body": body})
		return true
	a.send("change_account_email", {"password": "correct horse", "email": "third@example.com"})
	if mails.size() != 1 or String(mails[0]["to"]) != "third@example.com":
		_fail("the email change code did not go to the new email")
		world.queue_free()
		return
	var mail_code := _first_token(String(mails[0]["body"]))
	var joined := "\n".join(world.accounts.log)
	if mail_code.is_empty() or joined.contains(mail_code):
		_fail("the email change code went to the server log while mail is set up")
	if not world.store.load_account("third@example.com").is_empty():
		_fail("the account moved before the mailed code was confirmed")
	a.send("confirm_email_change", {"token": mail_code})
	if not bool(a.login_result.get("ok", false)):
		_fail("the mailed code did not change the email: " + String(a.login_result.get("line", "")))
	if world.store.load_account("third@example.com").is_empty():
		_fail("the account did not move to the mailed email")
	# A password change clears a pending email change.
	a.send("change_account_email", {"password": "correct horse", "email": "fourth@example.com"})
	a.send("change_password", {"current": "correct horse", "password": "fresh horse"})
	var current: Dictionary = world.store.load_account("third@example.com")
	if not String(current.get("pending_email", "")).is_empty():
		_fail("a password change left the pending email change open")
	world.queue_free()


func _test_store_files_are_private() -> void:
	if OS.get_name() == "Windows":
		return
	var world = _world(base + "/private")
	var a = _client(world, 1)
	a.send("create_account", {"email": "a@example.com", "password": "correct horse"})
	var root_mode: int = FileAccess.get_unix_permissions(world.store.root)
	if root_mode & 63 != 0 or root_mode & 448 != 448:
		_fail("the data folder is not owner-only: " + str(root_mode))
	var file_mode: int = FileAccess.get_unix_permissions(world.store.account_path("a@example.com"))
	if file_mode & 63 != 0 or file_mode & 384 != 384:
		_fail("the account file is not owner-only: " + str(file_mode))
	var limits_path: String = world.store.root.path_join("limits.json")
	if not FileAccess.file_exists(limits_path):
		_fail("the try limit file is missing")
	else:
		var limits_mode: int = FileAccess.get_unix_permissions(limits_path)
		if limits_mode & 63 != 0 or limits_mode & 384 != 384:
			_fail("the try limit file is not owner-only: " + str(limits_mode))
	for name: String in ["audit.log", "server.lock"]:
		var path: String = world.store.root.path_join(name)
		if not FileAccess.file_exists(path):
			_fail("the " + name + " file is missing")
			continue
		var mode: int = FileAccess.get_unix_permissions(path)
		if mode & 63 != 0 or mode & 384 != 384:
			_fail("the " + name + " file is not owner-only: " + str(mode))
	world.queue_free()


func _test_login_and_reset_form_steps() -> void:
	var client = ClientScene.instantiate()
	client.address = ""
	root.add_child(client)
	var reset_form: Control = client.get_node("Margin/Rows/Main/Login/ResetForm")
	var login_form: Control = client.get_node("Margin/Rows/Main/Login/LoginForm")
	var forgot: Button = client.get_node("Margin/Rows/Main/Login/Forgot")
	var back: Button = client.get_node("Margin/Rows/Main/Login/ResetForm/BackToLogin")
	var token_field: LineEdit = reset_form.get_node("ResetToken")
	var pw_field: LineEdit = reset_form.get_node("ResetPassword")
	var pw2_field: LineEdit = reset_form.get_node("ResetPassword2")
	var reset_button: Button = reset_form.get_node("Reset")
	var status: Label = client.get_node("Margin/Rows/Main/Login/LoginStatus")
	if reset_form.visible or not login_form.visible:
		_fail("the login page does not start on the login form")
	forgot.emit_signal("pressed")
	if not reset_form.visible or login_form.visible:
		_fail("Forgot password does not show the reset form")
	back.emit_signal("pressed")
	if reset_form.visible or not login_form.visible:
		_fail("Back to log in does not show the login form")
	forgot.emit_signal("pressed")
	var sent: Array = []
	client.link = func(message: Dictionary) -> void: sent.append(String(message.get("action", "")))
	token_field.text = "token"
	pw_field.text = "new horse"
	pw2_field.text = "other horse"
	reset_button.emit_signal("pressed")
	if not sent.is_empty():
		_fail("a password mismatch was sent to the server")
	if status.text != "The two passwords do not match.":
		_fail("a password mismatch does not say so: " + status.text)
	pw2_field.text = "new horse"
	reset_button.emit_signal("pressed")
	if sent != ["reset_password"]:
		_fail("the reset form did not send reset_password: " + str(sent))
	var login_pw: LineEdit = client.get_node("Margin/Rows/Main/Login/LoginForm/Password")
	login_pw.text = "secret pass"
	client.receive_login({"ok": true, "characters": [], "line": ""})
	if not login_pw.text.is_empty():
		_fail("the password field was not cleared after a login")
	if (
		not token_field.text.is_empty()
		or not pw_field.text.is_empty()
		or not pw2_field.text.is_empty()
	):
		_fail("the reset fields were not cleared after a login")
	client.queue_free()


func _test_a_real_server_over_tls() -> void:
	for child: Node in root.get_children():
		child.queue_free()
	await process_frame
	var dir := ProjectSettings.globalize_path(base + "/real_tls")
	DirAccess.make_dir_recursive_absolute(dir)
	var cert_path := dir.path_join("cert.pem")
	var key_path := dir.path_join("key.pem")
	var args: Array = [
		"req",
		"-x509",
		"-newkey",
		"rsa:2048",
		"-keyout",
		key_path,
		"-out",
		cert_path,
		"-days",
		"2",
		"-nodes",
		"-subj",
		"/CN=localhost",
		"-addext",
		"subjectAltName=DNS:localhost,IP:127.0.0.1",
		"-addext",
		"basicConstraints=critical,CA:TRUE",
	]
	if OS.execute("openssl", args) != 0:
		_fail("openssl could not make a test certificate")
		return
	var server: Dictionary = await _start_real_server(
		dir.path_join("data"), ["--tls-cert=" + cert_path, "--tls-key=" + key_path]
	)
	if server.is_empty():
		return
	if not "\n".join(PackedStringArray(server["lines"])).contains("WORLD TLS on"):
		_fail("the real TLS server did not print WORLD TLS on")
	var client = ClientScene.instantiate()
	client.address = "wss://localhost:" + str(int(server["port"]))
	client.ca_path = cert_path
	root.add_child(client)
	if not await _wait_real_connected(client):
		_fail("the client did not connect to the real TLS server")
		client.queue_free()
		await process_frame
		_stop_real_server(server)
		return
	var made: Dictionary = await _real_ask(
		client,
		server,
		"create_account",
		{"email": "tls@example.com", "password": "correct horse"},
	)
	if not bool(made.get("ok", false)):
		_fail("the TLS server did not make the account: " + String(made.get("line", "")))
	client.queue_free()
	await process_frame
	_stop_real_server(server)


func _test_last_seen_writes_are_batched() -> void:
	var world = _world(base + "/seen_batch")
	world.now_override = 2000.0
	var a = _sign_in(world, 1, "a@example.com", "correct horse", "Rook")
	var id := String(world.rules.players.get("Rook", {}).get("character", ""))
	world.now_override = 2005.0
	a.send("ping", {})
	if float(world.store.load_character(id).get("last_seen", 0.0)) != 2000.0:
		_fail("a ping wrote the last-seen time to the file at once")
	var b = _client(world, 2)
	b.send("login", {"email": "a@example.com", "password": "correct horse"})
	b.send("enter", {"character": id})
	if bool(b.login_result.get("ok", false)):
		_fail("a batched last-seen time let a second login take over the claim")
	# After the batch window the main loop writes the pending time.
	world.now_override = 2021.0
	world._process(0.0)
	if float(world.store.load_character(id).get("last_seen", 0.0)) != 2005.0:
		_fail("the batched last-seen time was not written after the window")
	world.queue_free()


func _test_password_hashing_runs_off_the_main_loop() -> void:
	var world = _world(base + "/offload")
	world.now_override = 1000.0
	world.offload_hashing = true
	var a = _client(world, 1)
	a.send("create_account", {"email": "a@example.com", "password": "correct horse"})
	if a.login_result.has("ok"):
		_fail("an off-loop create_account answered before its hash")
	if world._job_thread == null:
		_fail("the create_account hash did not start on a worker thread")
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < 10000 and not a.login_result.has("ok"):
		await process_frame
		await create_timer(0.01).timeout
	if not bool(a.login_result.get("ok", false)):
		_fail("an off-loop create_account failed: " + String(a.login_result.get("line", "")))
		world.queue_free()
		return
	a.login_result = {}
	a.send("login", {"email": "a@example.com", "password": "correct horse"})
	if a.login_result.has("ok"):
		_fail("an off-loop login answered before its hash")
	start = Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < 10000 and not a.login_result.has("ok"):
		await process_frame
		await create_timer(0.01).timeout
	if not bool(a.login_result.get("ok", false)):
		_fail("an off-loop login failed: " + String(a.login_result.get("line", "")))
	world.queue_free()


func _test_the_data_folder_is_locked_and_backed_up() -> void:
	var path := base + "/lock_backup"
	var world = _world(path)
	world.now_override = 1000.0
	_sign_in(world, 1, "a@example.com", "correct horse", "Rook")
	var id := String(world.rules.players.get("Rook", {}).get("character", ""))
	var account_file: String = world.store.account_path("a@example.com").get_file()
	world.free()
	# A dead process left its pid in the lock file; the next start takes over.
	var lock_path := path.path_join("server.lock")
	var file := FileAccess.open(lock_path, FileAccess.WRITE)
	file.store_string("999999\n")
	file.close()
	var again = _world(path)
	if String(FileAccess.get_file_as_string(lock_path)).strip_edges() != str(OS.get_process_id()):
		_fail("the new server did not write its own pid into the lock file")
	var backups := DirAccess.get_directories_at(path.path_join("backups"))
	if backups.is_empty():
		_fail("no backup was made at start")
	else:
		var newest := ""
		for name: String in backups:
			if name > newest:
				newest = name
		var folder := path.path_join("backups").path_join(newest)
		var copied := folder.path_join("characters").path_join(id + ".json")
		if not FileAccess.file_exists(copied):
			_fail("the backup holds no character file")
		if not FileAccess.file_exists(folder.path_join("accounts").path_join(account_file)):
			_fail("the backup holds no account file")
		if OS.get_name() != "Windows" and FileAccess.file_exists(copied):
			var mode: int = FileAccess.get_unix_permissions(copied)
			if mode & 63 != 0:
				_fail("a backup file is not owner-only: " + str(mode))
	# An alive other process holds the lock: a second server refuses to start.
	if OS.get_name() != "Windows":
		var sleeper := OS.create_process("sleep", ["5"])
		if sleeper > 0:
			var guard := FileAccess.open(lock_path, FileAccess.WRITE)
			guard.store_string(str(sleeper) + "\n")
			guard.close()
			var blocked = WorldScene.instantiate()
			blocked.listen = false
			blocked.chapter_path = CHAPTER
			blocked.data_path = path
			root.add_child(blocked)
			if blocked.rules != null or blocked.accounts != null:
				_fail("a second server started on a locked data folder")
			blocked.queue_free()
			OS.kill(sleeper)
	again.queue_free()


func _test_an_old_client_is_refused() -> void:
	var world = _world(base + "/handshake")
	var got: Dictionary = {}
	world.login_links[7] = func(result: Dictionary) -> void: got["result"] = result
	world._on_hello(7, "Rook", NetScript.PROTOCOL_VERSION - 1)
	var answer: Dictionary = got.get("result", {})
	if String(answer.get("line", "")) != "This game is out of date. Update it and try again.":
		_fail("an old client was not refused with the update line")
	if not bool(answer.get("ended", false)):
		_fail("an old client was not sent back to the login page")
	if world.rules.players.has("Rook"):
		_fail("an old client was seated")
	got.erase("result")
	world._on_hello(7, "Rook", NetScript.PROTOCOL_VERSION)
	if got.has("result"):
		_fail("a current client was refused")
	if not world.rules.players.has("Rook"):
		_fail("a current client was not seated")
	world.queue_free()


func _test_the_audit_log_is_private_and_complete() -> void:
	var world = _world(base + "/audit")
	world.now_override = 1000.0
	var a = _sign_in(world, 1, "a@example.com", "correct horse", "Rook")
	a.send("request_reset", {"name": "Rook"})
	var token := _reset_token(world, "Rook")
	var audit_path: String = world.store.root.path_join("audit.log")
	if not FileAccess.file_exists(audit_path):
		_fail("the audit log is missing")
		world.queue_free()
		return
	var text := FileAccess.get_file_as_string(audit_path)
	if not text.contains("account created: a@example.com"):
		_fail("the audit log has no account created line")
	if not text.contains("character created: Rook"):
		_fail("the audit log has no character created line")
	if text.contains("correct horse") or (not token.is_empty() and text.contains(token)):
		_fail("the audit log holds a secret")
	if OS.get_name() != "Windows":
		var mode: int = FileAccess.get_unix_permissions(audit_path)
		if mode & 63 != 0 or mode & 384 != 384:
			_fail("the audit log is not owner-only: " + str(mode))
	# The file rolls over when it reaches the cap.
	world.store.audit("x".repeat(StoreScript.AUDIT_MAX_BYTES))
	world.store.audit("after rollover")
	if not FileAccess.file_exists(audit_path + ".1"):
		_fail("the audit log did not roll over at the cap")
	else:
		var rolled := FileAccess.get_file_as_string(audit_path)
		if not rolled.contains("after rollover") or rolled.contains("account created"):
			_fail("the audit log did not start a fresh file after rollover")
	world.queue_free()


func _test_the_grant_log_stays_on_the_server() -> void:
	var world = _world(base + "/grant")
	world.now_override = 1000.0
	var a = _sign_in(world, 1, "g@example.com", "correct horse", "Rook")
	var grant_path: String = world.store.root.path_join(StoreScript.GRANT_NAME)
	if not FileAccess.file_exists(grant_path):
		_fail("the grant log is missing after a character entered")
	else:
		var text := FileAccess.get_file_as_string(grant_path)
		if text.find("grant Rook:") < 0 or text.find("reason: join") < 0:
			_fail("the grant log has no start line with name and reason: " + text)
		if OS.get_name() != "Windows":
			var mode: int = FileAccess.get_unix_permissions(grant_path)
			if mode & 63 != 0 or mode & 384 != 384:
				_fail("the grant log is not owner-only: " + str(mode))
		for label: String in ["client view", "login answer"]:
			var data: Dictionary = a.view if label == "client view" else a.login_result
			var raw := JSON.stringify(data)
			if raw.find("grant Rook:") >= 0 or raw.find("grants.log") >= 0:
				_fail("the " + label + " received the grant log")
			if data.has("grants") or data.has("grant_log") or data.has("grant"):
				_fail("the " + label + " has a grant log field")
	if NetScript.PROTOCOL_VERSION != 23:
		_fail("the event view did not keep protocol 23: " + str(NetScript.PROTOCOL_VERSION))
	a.queue_free()
	world.queue_free()


func _test_character_ids_and_tokens_are_checked() -> void:
	var world = _world(base + "/ids")
	var a = _client(world, 1)
	a.send("create_account", {"email": "a@example.com", "password": "correct horse"})
	a.send("create_character", {"name": "Rook"})
	var id := _id_of(a, "Rook")
	if not StoreScript.valid_character_id(id):
		_fail("a real character id is not valid: " + id)
	if StoreScript.valid_character_id("../accounts/leak"):
		_fail("a path-like character id is valid")
	if world.store.load_character("../accounts/leak") != {}:
		_fail("a path-like character id was loaded")
	if world.store.save_character({"id": "../../leak", "name": "Bad"}):
		_fail("a path-like character id was saved")
	if world.store.delete_character("../accounts/leak"):
		_fail("a path-like character id was deleted")
	a.send("enter", {"character": "../accounts/leak"})
	if bool(a.login_result.get("ok", false)):
		_fail("a path-like character id entered")
	a.send("request_reset", {"name": "Rook"})
	var token := _reset_token(world, "Rook")
	if token.is_empty():
		_fail("the id test got no reset token")
	a.send("reset_password", {"token": "a".repeat(100000), "password": "new horse"})
	if bool(a.login_result.get("ok", false)):
		_fail("a huge reset token was accepted")
	if String(a.login_result.get("line", "")) != "that command is too large":
		_fail(
			"a huge reset token did not hit the byte cap: " + String(a.login_result.get("line", ""))
		)
	a.send("reset_password", {"token": "a".repeat(100), "password": "new horse"})
	if bool(a.login_result.get("ok", false)):
		_fail("a long malformed reset token was accepted")
	if String(a.login_result.get("line", "")) != "That reset token is not valid.":
		_fail(
			"a malformed reset token got the wrong line: " + String(a.login_result.get("line", ""))
		)
	world.queue_free()


func _test_easy_passwords_are_refused() -> void:
	var world = _world(base + "/easy")
	var a = _client(world, 1)
	a.send("create_account", {"email": "a@example.com", "password": "password"})
	if bool(a.login_result.get("ok", false)):
		_fail("an easy password made an account")
	if String(a.login_result.get("line", "")) != "That password is too easy to guess.":
		_fail("an easy password got the wrong line: " + String(a.login_result.get("line", "")))
	a.send("create_account", {"email": "b@example.com", "password": "b@example.com"})
	if bool(a.login_result.get("ok", false)):
		_fail("the email address was accepted as a password")
	a.send("create_account", {"email": "c@example.com", "password": "correct horse"})
	if not bool(a.login_result.get("ok", false)):
		_fail("a good password was refused: " + String(a.login_result.get("line", "")))
	a.send("change_password", {"current": "correct horse", "password": "qwerty123"})
	if bool(a.login_result.get("ok", false)):
		_fail("an easy new password was accepted")
	if String(a.login_result.get("line", "")) != "That password is too easy to guess.":
		_fail("an easy new password got the wrong line: " + String(a.login_result.get("line", "")))
	world.queue_free()


func _test_a_bad_save_falls_back_to_the_backup() -> void:
	var world = _world(base + "/bak")
	world.now_override = 1000.0
	var a = _sign_in(world, 1, "a@example.com", "correct horse", "Rook")
	var id := String(world.rules.players.get("Rook", {}).get("character", ""))
	var file: String = world.store.character_path(id)
	if not FileAccess.file_exists(file + ".bak"):
		_fail("a second save made no .bak file")
	var broken := FileAccess.open(file, FileAccess.WRITE)
	broken.store_string("{not json")
	broken.close()
	var back: Dictionary = world.store.load_character(id)
	if String(back.get("id", "")) != id or String(back.get("name", "")) != "Rook":
		_fail("a broken character file did not fall back to the .bak file")
	world.queue_free()


func _event_count(world, phrase: String) -> int:
	var count := 0
	for line: Variant in world.events:
		if String(line) == phrase:
			count += 1
	return count


func _test_a_half_save_is_ignored_and_last_good_save_loads() -> void:
	var path := base + "/half_save"
	var world = _world(path)
	world.now_override = 1000.0
	var a = _sign_in(world, 1, "a@example.com", "correct horse", "Rook")
	var id := String(world.rules.players["Rook"]["character"])
	a.send("advance", {})
	a.send("choose", {"index": 0})
	var file: String = world.store.character_path(id)
	if not FileAccess.file_exists(file) or not FileAccess.file_exists(file + ".bak"):
		_fail("the half save test did not get a main and backup file")
	world.queue_free()
	await process_frame
	var broken := FileAccess.open(file, FileAccess.WRITE)
	broken.store_string('{"id": "' + id + '", "name": "Ro')
	broken.close()
	var good_text := FileAccess.get_file_as_string(file + ".bak")
	var good: Variant = JSON.parse_string(good_text)
	var again = _world(path)
	var base_name := file.get_file()
	var expected_line := "ignored half save: " + base_name
	if _event_count(again, expected_line) != 1:
		_fail("the half save did not log one plain line: " + str(again.events))
	for line: Variant in again.events:
		var text := String(line)
		if text.contains("characters/") or text.contains("user://"):
			_fail("the half save log line holds a private path: " + text)
	if FileAccess.file_exists(file):
		_fail("the half save file was not ignored and removed")
	var loaded: Dictionary = again.store.load_character(id)
	if typeof(good) == TYPE_DICTIONARY:
		if JSON.stringify(loaded) != JSON.stringify(good):
			_fail("the loaded character is not the last good save")
	var b = _client(again, 2)
	b.send("login", {"email": "a@example.com", "password": "correct horse"})
	if not bool(b.login_result.get("ok", false)):
		_fail("the login after a half save failed: " + String(b.login_result.get("line", "")))
	b.send("enter", {"character": id})
	if not bool(b.login_result.get("ok", false)):
		_fail(
			(
				"the character did not load from the last good save: "
				+ String(b.login_result.get("line", ""))
			)
		)
		again.queue_free()
		return
	if String(again.rules.players.get("Rook", {}).get("character", "")) != id:
		_fail("the character did not take its seat from the last good save")
	again.queue_free()


func _write_text(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		_fail("could not write test file " + path.get_file())
		return
	file.store_string(text)
	file.close()


func _test_save_hardening_atomic_write() -> void:
	var path := base + "/save_atomic"
	var world = _world(path)
	world.now_override = 1000.0
	var a = _sign_in(world, 1, "atomic@example.com", "correct horse", "Rook")
	if String(world.rules.players.get("Rook", {}).get("character", "")).is_empty():
		_fail("the atomic save test did not get a character: " + str(a.login_result))
		world.queue_free()
		return
	var id := String(world.rules.players["Rook"]["character"])
	var file: String = world.store.character_path(id)
	var good := FileAccess.get_file_as_string(file)
	var doc: Dictionary = world.store.load_character(id)
	doc["wallet"] = 7
	world.store.fail_before_rename = true
	if world.store.save_character(doc):
		_fail("a save stopped before rename reported success")
	world.store.fail_before_rename = false
	if FileAccess.get_file_as_string(file) != good:
		_fail("a save stopped before rename changed the main file")
	if not FileAccess.file_exists(file + ".tmp"):
		_fail("a save stopped before rename left no temporary file")
	doc = world.store.load_character(id)
	doc["wallet"] = 9
	world.store.fail_write = true
	if world.store.save_character(doc):
		_fail("a save with a failed write reported success")
	world.store.fail_write = false
	if FileAccess.get_file_as_string(file) != good:
		_fail("a save with a failed write changed the main file")
	if FileAccess.file_exists(file + ".tmp"):
		_fail("a save with a failed write left a temporary file")
	var acct_file: String = world.store.account_path("atomic@example.com")
	var acct_name := acct_file.get_file()
	world.queue_free()
	await process_frame
	_write_text(acct_file + ".tmp", "{\"id\":")
	_write_text(path.path_join("limits.json") + ".tmp", "{\"window\":")
	_write_text(file + ".tmp", "{\"id\":")
	var again = _world(path)
	for name: String in [acct_name + ".tmp", "limits.json.tmp", file.get_file() + ".tmp"]:
		if _event_count(again, "ignored half save: " + name) != 1:
			_fail("startup did not log one plain line for " + name + ": " + str(again.events))
	for leftover: String in [acct_file + ".tmp", path.path_join("limits.json") + ".tmp", file + ".tmp"]:
		if FileAccess.file_exists(leftover):
			_fail("startup did not remove a leftover temp file: " + leftover.get_file())
	again.queue_free()


func _test_save_hardening_corrupt_files() -> void:
	var path := base + "/save_corrupt"
	var world = _world(path)
	world.now_override = 1000.0
	_sign_in(world, 1, "corrupt@example.com", "correct horse", "Rook")
	var b = _sign_in(world, 2, "good@example.com", "correct horse", "Wren")
	var a_id := String(world.rules.players.get("Rook", {}).get("character", ""))
	var b_id := String(world.rules.players.get("Wren", {}).get("character", ""))
	if a_id.is_empty() or b_id.is_empty():
		_fail("the corrupt file test did not get two characters: " + str(b.login_result))
		world.queue_free()
		return
	var acct_bad: String = world.store.account_path("corrupt@example.com")
	var acct_bad_name := acct_bad.get_file()
	var char_bad: String = world.store.character_path(a_id)
	var char_bad_name := char_bad.get_file()
	var good_char: String = world.store.character_path(b_id)
	world.queue_free()
	await process_frame
	var good_text := FileAccess.get_file_as_string(good_char)
	_write_text(acct_bad, "{\"email\":\"corrupt@example.com\",\"id\":")
	_write_text(char_bad, "")
	var again = _world(path)
	if _event_count(again, "ignored half save: " + acct_bad_name) != 1:
		_fail("a corrupt account file did not log one plain line: " + str(again.events))
	if _event_count(again, "ignored half save: " + char_bad_name) != 1:
		_fail("a corrupt character file did not log one plain line: " + str(again.events))
	for line: Variant in again.events:
		var text := String(line)
		if text.contains("accounts/") or text.contains("characters/") or text.contains("user://"):
			_fail("a corrupt save line holds a private path: " + text)
	if FileAccess.file_exists(acct_bad):
		_fail("the corrupt account file was not ignored and removed")
	if FileAccess.file_exists(char_bad):
		_fail("the corrupt character file was not ignored and removed")
	if FileAccess.get_file_as_string(good_char) != good_text:
		_fail("a corrupt file changed another player's character file")
	var other = _client(again, 3)
	other.send("login", {"email": "good@example.com", "password": "correct horse"})
	other.send("enter", {"character": b_id})
	if not bool(other.login_result.get("ok", false)):
		_fail(
			"another account could not play after corrupt files: "
			+ String(other.login_result.get("line", ""))
		)
	var lost = _client(again, 4)
	lost.send("login", {"email": "corrupt@example.com", "password": "correct horse"})
	if bool(lost.login_result.get("ok", false)):
		_fail("a corrupt account with no backup logged in")
	if String(lost.login_result.get("line", "")) != "No account with that email and password.":
		_fail("a corrupt account gave no plain refusal line: " + String(lost.login_result.get("line", "")))
	if again.store.load_character(b_id).is_empty():
		_fail("another character was lost after the corrupt files")
	# A main file that goes bad while the server runs falls back and logs once.
	if not FileAccess.file_exists(good_char + ".bak"):
		_fail("the running corrupt read test has no backup")
	else:
		_write_text(good_char, "{not json")
		again.events.clear()
		var loaded: Dictionary = again.store.load_character(b_id)
		if String(loaded.get("id", "")) != b_id:
			_fail("a corrupt character file read while running did not use the backup")
		if _event_count(again, "ignored half save: " + good_char.get_file()) != 1:
			_fail("a corrupt read while running did not log one plain line: " + str(again.events))
		again.store.load_character(b_id)
		if _event_count(again, "ignored half save: " + good_char.get_file()) != 1:
			_fail("a repeated corrupt read logged more than one line: " + str(again.events))
	again.queue_free()


func _test_save_hardening_backup_recovery() -> void:
	var path := base + "/save_backup"
	var world = _world(path)
	world.now_override = 1000.0
	var a = _sign_in(world, 1, "backup@example.com", "correct horse", "Rook")
	var id := String(world.rules.players.get("Rook", {}).get("character", ""))
	if id.is_empty():
		_fail("the backup recovery test did not get a character")
		world.queue_free()
		return
	var acct_file: String = world.store.account_path("backup@example.com")
	var acct_name := acct_file.get_file()
	var char_file: String = world.store.character_path(id)
	a.send("request_reset", {"name": "Rook"})
	if not FileAccess.file_exists(acct_file + ".bak"):
		_fail("a second account save made no backup file")
	if not FileAccess.file_exists(char_file + ".bak"):
		_fail("the character had no backup file")
	world.queue_free()
	await process_frame
	var char_bak := FileAccess.get_file_as_string(char_file + ".bak")
	_write_text(acct_file, "{bad json")
	_write_text(char_file, "")
	var again = _world(path)
	if _event_count(again, "ignored half save: " + acct_name) != 1:
		_fail("a corrupt account with a backup did not log one plain line: " + str(again.events))
	if FileAccess.file_exists(acct_file):
		_fail("a corrupt account file with a backup was not removed on recovery")
	var inv = _client(again, 2)
	inv.send("login", {"email": "backup@example.com", "password": "correct horse"})
	if not bool(inv.login_result.get("ok", false)):
		_fail(
			"the account backup did not load after a corrupt main: "
			+ String(inv.login_result.get("line", ""))
		)
	var loaded: Dictionary = again.store.load_character(id)
	if String(loaded.get("id", "")) != id:
		_fail("the character backup did not load after a corrupt main")
	if not FileAccess.file_exists(char_file + ".bak"):
		_fail("recovery removed the valid character backup")
	if FileAccess.get_file_as_string(char_file + ".bak") != char_bak:
		_fail("recovery changed the valid character backup")
	# A save over a corrupt main must keep the older good .bak file.
	var doc: Dictionary = again.store.load_character(id)
	doc["wallet"] = 42
	_write_text(char_file, "{newer corrupt")
	if not again.store.save_character(doc):
		_fail("a save over a corrupt main failed")
	if FileAccess.get_file_as_string(char_file + ".bak") != char_bak:
		_fail("a save over a corrupt main replaced the good .bak file")
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(char_file))
	if typeof(parsed) != TYPE_DICTIONARY or int((parsed as Dictionary).get("wallet", -1)) != 42:
		_fail("the new save over a corrupt main is not complete")
	again.queue_free()


func _test_save_hardening_concurrency() -> void:
	var world = _world(base + "/save_concurrent")
	world.now_override = 3000.0
	var a = _sign_in(world, 1, "concurrent@example.com", "correct horse", "Rook")
	var b = _sign_in(world, 2, "partner@example.com", "correct horse", "Wren")
	var a_id := String(world.rules.players.get("Rook", {}).get("character", ""))
	var b_id := String(world.rules.players.get("Wren", {}).get("character", ""))
	if a_id.is_empty() or b_id.is_empty():
		_fail("the save concurrency test did not get two characters: " + str(b.login_result))
		world.queue_free()
		return
	world.links["Rook"] = a.receive_view
	world.links["Wren"] = b.receive_view
	world.rules.trade.set_inventory("Rook", ["item-might"])
	world.rules.trade.set_inventory("Wren", [])
	a.submit_command("trade Wren item-might")
	if world.rules.trade.offer_id_for("Rook").is_empty():
		_fail("the save concurrency test could not open a trade: " + a.last_refusal)
	# A server save while the trade is open writes both complete characters.
	world.rules.save_all()
	var a_file: String = world.store.character_path(a_id)
	var b_file: String = world.store.character_path(b_id)
	var open_a: Variant = JSON.parse_string(FileAccess.get_file_as_string(a_file))
	var open_b: Variant = JSON.parse_string(FileAccess.get_file_as_string(b_file))
	if typeof(open_a) != TYPE_DICTIONARY or typeof(open_b) != TYPE_DICTIONARY:
		_fail("a save while a trade was open wrote broken JSON")
	else:
		var doc_a: Dictionary = open_a
		var doc_b: Dictionary = open_b
		if String(doc_a.get("id", "")) != a_id or String(doc_b.get("id", "")) != b_id:
			_fail("a save while a trade was open wrote the wrong character")
		if doc_a.get("inventory", []) != ["item-might"]:
			_fail("a save while a trade was open dropped the offered item: " + str(doc_a.get("inventory", [])))
		if not doc_a.has("party") or not doc_a.has("wallet") or not doc_a.has("map"):
			_fail("a save while a trade was open is incomplete")
	b.submit_command("trade accept")
	a.submit_command("trade accept")
	var done_a: Variant = JSON.parse_string(FileAccess.get_file_as_string(a_file))
	var done_b: Variant = JSON.parse_string(FileAccess.get_file_as_string(b_file))
	if typeof(done_a) != TYPE_DICTIONARY or typeof(done_b) != TYPE_DICTIONARY:
		_fail("a save after a trade wrote broken JSON")
	else:
		if (done_a as Dictionary).get("inventory", []) != []:
			_fail("the offerer inventory after the trade was not saved: " + str((done_a as Dictionary).get("inventory", [])))
		if (done_b as Dictionary).get("inventory", []) != ["item-might"]:
			_fail("the partner inventory after the trade was not saved: " + str((done_b as Dictionary).get("inventory", [])))
	# Two saves of one character in the same tick keep the last complete state.
	var first: Dictionary = world.store.load_character(a_id)
	first["wallet"] = 11
	if not world.store.save_character(first):
		_fail("the first same-tick character save failed")
	var second: Dictionary = world.store.load_character(a_id)
	second["wallet"] = 22
	if not world.store.save_character(second):
		_fail("the second same-tick character save failed")
	var main_doc: Variant = JSON.parse_string(FileAccess.get_file_as_string(a_file))
	if typeof(main_doc) != TYPE_DICTIONARY or int((main_doc as Dictionary).get("wallet", -1)) != 22:
		_fail("two saves in one tick did not keep the last state")
	var bak_doc: Variant = JSON.parse_string(FileAccess.get_file_as_string(a_file + ".bak"))
	if typeof(bak_doc) != TYPE_DICTIONARY or int((bak_doc as Dictionary).get("wallet", -1)) != 11:
		_fail("two saves in one tick did not keep the earlier complete state in .bak")
	if FileAccess.file_exists(a_file + ".tmp"):
		_fail("two saves in one tick left a temporary file")
	world.queue_free()


func _test_save_hardening_path_safety() -> void:
	var path := base + "/save_paths"
	var world = _world(path)
	var accounts_dir: String = world.store.root.path_join(StoreScript.ACCOUNTS)
	var chars_dir: String = world.store.root.path_join(StoreScript.CHARACTERS)
	var crafted := [
		"../../escape@example.com",
		"..\\..\\escape@example.com",
		"/etc/passwd@example.com",
		"a/../../escape@example.com",
		"..@example.com",
	]
	for email: String in crafted:
		var file: String = world.store.account_path(email)
		if file.is_empty() or file.get_base_dir() != accounts_dir:
			_fail("a crafted email named a path outside the accounts folder: " + email + " -> " + file)
			continue
		var name := file.get_file()
		if name.length() != 69 or not name.ends_with(".json"):
			_fail("an account path is not a hashed file name: " + name)
		if name.contains("..") or name.contains("/") or name.contains("\\"):
			_fail("an account path holds a path step: " + name)
		if not world.store.load_account(email).is_empty():
			_fail("a crafted email loaded an account from outside the folder: " + email)
	var outside := path.get_base_dir().path_join("escape@example.com")
	if FileAccess.file_exists(outside):
		_fail("the path safety test target already exists")
	if not world.store.save_account({"id": "acct-safe", "email": crafted[0]}):
		_fail("a hashed account save for a crafted email failed")
	var safe_file: String = world.store.account_path(crafted[0])
	if safe_file.get_base_dir() != accounts_dir or not FileAccess.file_exists(safe_file):
		_fail("a crafted email did not write inside the accounts folder")
	if FileAccess.file_exists(outside):
		_fail("a crafted email wrote outside the save folder")
	var probe = _client(world, 1)
	probe.send("login", {"email": crafted[0], "password": "wrong horse"})
	if bool(probe.login_result.get("ok", false)):
		_fail("a crafted login succeeded without a valid hash")
	for bad_id: String in [
		"../accounts/leak",
		"../../escape",
		"char-../../escape",
		"char-123",
		"char-gggggggggggggggg",
		"char-1234567890abcdef/..",
	]:
		if not world.store.character_path(bad_id).is_empty():
			_fail("a crafted character id named a path: " + bad_id)
		if not world.store.load_character(bad_id).is_empty():
			_fail("a crafted character id loaded a file: " + bad_id)
		if world.store.save_character({"id": bad_id, "name": "Bad"}):
			_fail("a crafted character id saved a file: " + bad_id)
	var c = _client(world, 2)
	c.send("create_account", {"email": "names@example.com", "password": "correct horse"})
	c.send("create_character", {"name": "../../escape"})
	if bool(c.login_result.get("ok", false)):
		_fail("a crafted character name was accepted")
	if FileAccess.file_exists(path.path_join("escape")) or FileAccess.file_exists(world.store.root.path_join("escape")):
		_fail("a crafted character name wrote a file outside the save folder")
	for file: String in DirAccess.get_files_at(chars_dir):
		if not file.ends_with(".json") or file.length() != 26:
			_fail("a character folder holds an unexpected file: " + file)
	world.queue_free()


func _test_save_hardening_restart_after_crash() -> void:
	var path := base + "/save_crash"
	var world = _world(path)
	world.now_override = 1000.0
	var a = _sign_in(world, 1, "crash@example.com", "correct horse", "Rook")
	var id := String(world.rules.players.get("Rook", {}).get("character", ""))
	if id.is_empty():
		_fail("the unclean stop test did not get a character: " + str(a.login_result))
		world.queue_free()
		return
	a.send("advance", {})
	var beat_before := String(world.rules.beat_id)
	var file: String = world.store.character_path(id)
	var old_text := FileAccess.get_file_as_string(file)
	world.store.fail_before_rename = true
	a.send("advance", {})
	if String(world.rules.beat_id) == beat_before:
		_fail("the unclean stop test did not reach a new state before the failed save")
	if FileAccess.get_file_as_string(file) != old_text:
		_fail("an unclean stop save changed the last complete file")
	if not FileAccess.file_exists(file + ".tmp"):
		_fail("an unclean stop before rename left no temporary file")
	world.queue_free()
	await process_frame
	var again = _world(path)
	var expected := "ignored half save: " + file.get_file() + ".tmp"
	if _event_count(again, expected) != 1:
		_fail("restart after an unclean stop did not log one plain line: " + str(again.events))
	if FileAccess.file_exists(file + ".tmp"):
		_fail("restart after an unclean stop did not remove the temporary file")
	var back = _client(again, 2)
	back.send("login", {"email": "crash@example.com", "password": "correct horse"})
	back.send("enter", {"character": id})
	if not bool(back.login_result.get("ok", false)):
		_fail(
			"the last complete save did not load after an unclean stop: "
			+ String(back.login_result.get("line", ""))
		)
	if String(again.rules.beat_id) != beat_before:
		_fail(
			"an unclean stop loaded the wrong state: "
			+ String(again.rules.beat_id)
			+ " not "
			+ beat_before
		)
	again.queue_free()


func _test_plain_event_lines_appear_once() -> void:
	var world = _world(base + "/events")
	world.now_override = 7000.0
	var a = _sign_in(world, 1, "a@example.com", "correct horse", "Rook")
	world.links["Rook"] = a.receive_view
	if _event_count(world, "player joined") != 1:
		_fail("player joined did not appear once: " + str(world.events))
	var id := String(world.rules.players["Rook"]["character"])
	var doc: Dictionary = world.store.load_character(id)
	world.events.clear()
	if not world.store.save_character(doc):
		_fail("a direct character save failed")
	if _event_count(world, "save wrote") != 1:
		_fail("save wrote did not appear once: " + str(world.events))
	world.events.clear()
	world.store.fail_before_rename = true
	world.store.save_character(doc)
	world.store.fail_before_rename = false
	if _event_count(world, "save failed") != 1:
		_fail("save failed did not appear once: " + str(world.events))
	world.events.clear()
	a.last_refusal = ""
	a.send("say", {"text": "x".repeat(20000)})
	if _event_count(world, "line refused") != 1:
		_fail("line refused did not appear once: " + str(world.events))
	if a.last_refusal != "that command is too large":
		_fail("the huge command did not get the plain refusal line: " + a.last_refusal)
	world.events.clear()
	a.send("logout", {})
	if _event_count(world, "player left") != 1:
		_fail("player left did not appear once: " + str(world.events))
	world._release_claim(1)
	if _event_count(world, "player left") != 1:
		_fail("a second release logged another left: " + str(world.events))
	var log_path: String = world.store.root.path_join("events.log")
	var log_text := FileAccess.get_file_as_string(log_path)
	if log_text.is_empty():
		_fail("the event log file is missing or empty")
	if log_text.contains("a@example.com") or log_text.contains("Rook"):
		_fail("the event log holds an account or character name")
	if log_text.contains("user://") or log_text.contains("characters/"):
		_fail("the event log holds a private path")
	for phrase: String in ["player joined", "save failed", "line refused", "player left"]:
		if log_text.count(phrase) != 1:
			_fail("the event log did not hold " + phrase + " once: " + str(log_text.count(phrase)))
	world.events.clear()
	a.send("login", {"email": "a@example.com", "password": "correct horse"})
	a.send("enter", {"character": id})
	if not bool(a.login_result.get("ok", false)):
		_fail("the player could not join again: " + String(a.login_result.get("line", "")))
	if _event_count(world, "player joined") != 1:
		_fail("a new join after leaving logged the wrong number: " + str(world.events))
	a.queue_free()
	world.queue_free()


func _test_client_returns_to_login_when_the_server_closes() -> void:
	var client = ClientScene.instantiate()
	client.address = ""
	root.add_child(client)
	(
		client
		. receive_view(
			{
				"title": "x",
				"text": "y",
				"party": {"roles": [], "stats": {}, "health": {}, "items": [], "characters": {}},
				"journal": [],
				"buttons": [],
			}
		)
	)
	if not client.game_visible():
		_fail("the client did not show the game after a view")
	var pw: LineEdit = client.get_node("Margin/Rows/Main/Login/LoginForm/Password")
	pw.text = "secret pass"
	client._on_disconnected()
	if not client.login_visible():
		_fail("a closed server did not return the client to the login page")
	if not pw.text.is_empty():
		_fail("a closed server left the password on the screen")
	var status: Label = client.get_node("Margin/Rows/Main/Login/LoginStatus")
	if status.text != "The server closed the connection. Start the client again.":
		_fail("a closed server gave the wrong line: " + status.text)
	client.queue_free()


func _plain_view(world = null) -> Dictionary:
	var out := {
		"title": "x",
		"text": "y",
		"party": {"roles": [], "stats": {}, "health": {}, "items": [], "characters": {}},
		"journal": [],
		"buttons": [],
		"map": "town",
		"you": {"x": 16, "y": 14},
		"players_at": [],
	}
	if world != null:
		out["world"] = world
	return out


func _test_the_handshake_carries_the_clock_and_weather() -> void:
	var world = _world(base + "/world_handshake")
	world.now_override = 1500.0
	var got: Array = []
	world.handshake_links[5] = func(state: Dictionary) -> void: got.append(state)
	world._on_hello(5, "", NetScript.PROTOCOL_VERSION)
	if got.size() != 1:
		_fail("a current client got no handshake world state")
	else:
		var server := JSON.stringify(world.rules.env.state())
		if JSON.stringify(got[0]) != server:
			_fail("the handshake world state differs from the server: " + JSON.stringify(got[0]))
	if String((got[0] as Dictionary).get("clock", "")) != "day 1, 6:40":
		_fail("the handshake clock is wrong: " + str(got[0]))
	var refused: Array = []
	world.login_links[6] = func(result: Dictionary) -> void: refused.append(result)
	world._on_hello(6, "", NetScript.PROTOCOL_VERSION - 1)
	if refused.size() != 1 or String(refused[0].get("line", "")) != NetScript.OUTDATED_LINE:
		_fail("an old client did not get the update line on the handshake")
	world.queue_free()


func _test_two_clients_get_the_same_clock_and_weather() -> void:
	var world = _world(base + "/world_clock")
	world.now_override = 1000.0
	var a = _sign_in(world, 1, "a@example.com", "correct horse", "Rook")
	var b = _sign_in(world, 2, "b@example.com", "correct horse", "Wren")
	world.links["Rook"] = a.receive_view
	world.links["Wren"] = b.receive_view
	world.handshake_links[1] = a.receive_handshake
	world.handshake_links[2] = b.receive_handshake
	world._on_hello(1, "", NetScript.PROTOCOL_VERSION)
	world._on_hello(2, "", NetScript.PROTOCOL_VERSION)
	var handshake := JSON.stringify(world.rules.env.state())
	if JSON.stringify(a.server_world) != handshake or JSON.stringify(b.server_world) != handshake:
		_fail("a client handshake world state differs from the server")
	world.advance_world(10.0)
	var server := JSON.stringify(world.rules.env.state())
	var a_world: Dictionary = a.view.get("world", {})
	var b_world: Dictionary = b.view.get("world", {})
	if a_world.is_empty() or b_world.is_empty():
		_fail("a client view has no world state")
		world.queue_free()
		return
	if JSON.stringify(a_world) != JSON.stringify(b_world):
		_fail("two clients on one server see different clocks or weather")
	if JSON.stringify(a_world) != server:
		_fail("the client world state differs from the server: " + JSON.stringify(a_world))
	if int(a_world.get("minute", -1)) != 410 or int(b_world.get("minute", -1)) != 410:
		_fail("the clock did not move one minute per second: " + str(a_world))
	if not a._town.has_clock or not b._town.has_clock:
		_fail("a client town view did not take the server clock")
	if a._town.clock_minute != b._town.clock_minute or a._town.weather != b._town.weather:
		_fail("the client views do not show the same clock and weather")
	# Step to 12:00, a weather set hour, and check both clients in the same tick.
	world.advance_world(310.0)
	server = JSON.stringify(world.rules.env.state())
	a_world = a.view.get("world", {})
	b_world = b.view.get("world", {})
	if JSON.stringify(a_world) != server or JSON.stringify(b_world) != server:
		_fail("the clients did not get the 12:00 weather change in the same tick")
	if int(a_world.get("minute", -1)) != 720:
		_fail("the clock did not reach 12:00: " + str(a_world))
	if a._town.weather != b._town.weather or a._town.clock_minute != 720:
		_fail("the client maps do not show the same 12:00 state")
	if a._town.clock_line() != b._town.clock_line():
		_fail("two clients show different clock lines")
	world.queue_free()


func _test_two_clients_get_the_same_townspeople() -> void:
	var world = _world(base + "/world_people")
	world.now_override = 1000.0
	var a = _sign_in(world, 1, "a@example.com", "correct horse", "Rook")
	var b = _sign_in(world, 2, "b@example.com", "correct horse", "Wren")
	world.links["Rook"] = a.receive_view
	world.links["Wren"] = b.receive_view
	world.advance_world(139.0)
	world.advance_world(1.0)
	var people_a: Array = a.view.get("townspeople", [])
	var people_b: Array = b.view.get("townspeople", [])
	var server := JSON.stringify(world.rules.people.state())
	if people_a.is_empty() or people_b.is_empty():
		_fail("a client view has no townspeople")
		world.queue_free()
		return
	if JSON.stringify(people_a) != JSON.stringify(people_b):
		_fail("two clients on one server see different townspeople in the same tick")
	if JSON.stringify(people_a) != server:
		_fail("the client townspeople differ from the server: " + JSON.stringify(people_a))
	if JSON.stringify(a._town.townspeople) != JSON.stringify(people_a):
		_fail("the first client town view does not match its view")
	if JSON.stringify(b._town.townspeople) != JSON.stringify(people_b):
		_fail("the second client town view does not match its view")
	var walking := 0
	for entry: Dictionary in people_a:
		if String(entry.get("activity", "")) == "walking":
			walking += 1
	if walking == 0:
		_fail("the townspeople are not walking in the same tick after 9:00")
	world.advance_world(0.25)
	people_a = a.view.get("townspeople", [])
	people_b = b.view.get("townspeople", [])
	if JSON.stringify(people_a) != JSON.stringify(people_b):
		_fail("two clients see different townspeople on the next step")
	if JSON.stringify(people_a) != JSON.stringify(world.rules.people.state()):
		_fail("a client townsperson differs from the server on the next step")
	world.queue_free()


func _test_two_clients_get_the_same_town_life() -> void:
	var world = _world(base + "/world_life")
	world.now_override = 1000.0
	var a = _sign_in(world, 1, "a@example.com", "correct horse", "Rook")
	var b = _sign_in(world, 2, "b@example.com", "correct horse", "Wren")
	world.links["Rook"] = a.receive_view
	world.links["Wren"] = b.receive_view
	world.advance_world(139.0)
	world.advance_world(61.0)
	var life_a: Dictionary = a.view.get("town_life", {})
	var life_b: Dictionary = b.view.get("town_life", {})
	var server := JSON.stringify(world.rules.town_life())
	if life_a.is_empty() or life_b.is_empty():
		_fail("a client view has no town life")
		world.queue_free()
		return
	if JSON.stringify(life_a) != JSON.stringify(life_b):
		_fail("two clients on one server see different town life: " + JSON.stringify(life_a))
	if JSON.stringify(life_a) != server:
		_fail("the client town life differs from the server: " + JSON.stringify(life_a))
	if not bool(life_a.get("market_open", false)) or int(life_a.get("crowd_size", 0)) < 1:
		_fail("both clients do not see the open market and crowd at 10:00: " + str(life_a))
	if not a._town.has_town_life or not b._town.has_town_life:
		_fail("a client town view did not take the server town life")
	if (
		a._town.market_open != b._town.market_open
		or a._town.shop_stock != b._town.shop_stock
		or a._town.crowd_size != b._town.crowd_size
		or a._town.people_out != b._town.people_out
	):
		_fail("two client views show different town life")
	world.advance_world(1.0)
	life_a = a.view.get("town_life", {})
	life_b = b.view.get("town_life", {})
	if JSON.stringify(life_a) != JSON.stringify(life_b):
		_fail("two clients see different town life in the same tick after a clock step")
	if JSON.stringify(life_a) != JSON.stringify(world.rules.town_life()):
		_fail("a client town life differs from the server on the next tick")
	world.queue_free()


func _test_talk_and_board_between_two_clients() -> void:
	var world = _world(base + "/talk_board")
	world.now_override = 1000.0
	var a = _sign_in(world, 1, "a@example.com", "correct horse", "Rook")
	var b = _sign_in(world, 2, "b@example.com", "correct horse", "Wren")
	var c = _sign_in(world, 3, "c@example.com", "correct horse", "Ash")
	world.rules.owner_name = "Rook"
	world.rules.players["Ash"]["x"] = 31
	world.rules.players["Ash"]["y"] = 14
	var far_views: Array = []
	world.links["Rook"] = a.receive_view
	world.links["Wren"] = b.receive_view
	world.links["Ash"] = func(v: Dictionary) -> void:
		far_views.append(v)
		c.receive_view(v)
	a.speech.clear()
	b.speech.clear()
	c.speech.clear()
	far_views.clear()
	a.submit_command("say near line")
	if a.speech.size() != 1 or String(a.speech[0].get("from", "")) != "Rook":
		_fail("the speaker did not see their own nearby line: " + str(a.speech))
	if b.speech.size() != 1 or String(b.speech[0].get("from", "")) != "Rook":
		_fail("a nearby player did not see the line: " + str(b.speech))
	if String(a.speech[0].get("text", "")) != "near line":
		_fail("the nearby line text changed: " + str(a.speech))
	if not c.speech.is_empty():
		_fail("a far player saw a nearby line: " + str(c.speech))
	for v: Dictionary in far_views:
		if typeof(v.get("events", null)) != TYPE_DICTIONARY or (v.get("events", {}) as Dictionary).has("type"):
			_fail("a far player got a speech event in a view")
	a.speech.clear()
	b.speech.clear()
	c.speech.clear()
	far_views.clear()
	b.send("say", {"text": "spoof line", "from": "Rook", "name": "townsperson 1"})
	if a.speech.size() != 1 or String(a.speech[0].get("from", "")) != "Wren":
		_fail("a say was not attributed to its sender only: " + str(a.speech))
	if b.speech.size() != 1 or String(b.speech[0].get("from", "")) != "Wren":
		_fail("the sender's own view has the wrong name: " + str(b.speech))
	if not c.speech.is_empty():
		_fail("a far player saw the spoofed line: " + str(c.speech))
	var speech_count: int = a.speech.size()
	world.advance_world(1.0)
	for v: Dictionary in [a.view, b.view, c.view]:
		if typeof(v.get("events", null)) != TYPE_DICTIONARY or (v.get("events", {}) as Dictionary).has("type"):
			_fail("speech stayed in the regular view on a clock tick")
	if a.speech.size() != speech_count or not c.speech.is_empty():
		_fail("a clock tick sent speech again")
	far_views.clear()
	a.submit_command("who")
	if a.nearby_names != ["Rook", "Wren"]:
		_fail("who did not list only nearby character names: " + str(a.nearby_names))
	if (
		JSON.stringify(a.nearby_names).find("@") >= 0
		or JSON.stringify(a.nearby_names).find("Ash") >= 0
	):
		_fail("who leaked an account, an email or a far name: " + str(a.nearby_names))
	for entry: Variant in a.nearby_names:
		if typeof(entry) != TYPE_STRING:
			_fail("who sent a non-name entry: " + str(entry))
	if not a.view.has("nearby"):
		_fail("the who reply did not reach the client")
	world.advance_world(1.0)
	if a.view.has("nearby"):
		_fail("nearby stayed in the regular view on a clock tick")
	b.submit_command("board add not allowed")
	if b.last_refusal != WorldTalkScript.OWNER_ONLY_LINE:
		_fail("a non-owner notice add was not refused: " + b.last_refusal)
	if b._command_status.text.find("owner") < 0:
		_fail("the client did not show the board refusal line: " + b._command_status.text)
	if not world.rules.talk.notices.is_empty() or not b.board_notices.is_empty():
		_fail("a non-owner add changed the board")
	b.submit_command("board remove 1")
	if b.last_refusal != WorldTalkScript.OWNER_ONLY_LINE:
		_fail("a non-owner notice remove was not refused: " + b.last_refusal)
	var direct: Dictionary = world.receive(
		"Wren", {"action": "set_board", "payload": {"notices": ["x"]}, "seq": 0}
	)
	if String(direct.get("ignored", "")) != WorldTalkScript.SERVER_OWNS_BOARD:
		_fail("a direct board set was not refused: " + str(direct.get("ignored", "")))
	if not world.rules.talk.notices.is_empty():
		_fail("a direct board set changed the board")
	b.board_notices.clear()
	c.board_notices.clear()
	a.submit_command("board add first")
	if a.board_notices != ["first"] or b.board_notices != ["first"] or c.board_notices != ["first"]:
		_fail("the owner's first notice did not reach every client")
	if not b.view.has("board"):
		_fail("the board change was not sent with a view")
	world.advance_world(1.0)
	if b.view.has("board"):
		_fail("the board stayed in the regular view on a clock tick")
	if b.board_notices != ["first"]:
		_fail("the client lost the last board after a tick")
	a.submit_command("board add second")
	if a.board_notices != ["first", "second"] or b.board_notices != ["first", "second"]:
		_fail("the owner's second notice is missing or out of order: " + str(b.board_notices))
	b.submit_command("board")
	if b.board_notices != ["first", "second"]:
		_fail("a player could not read the board in order: " + str(b.board_notices))
	var shown: String = b._command_status.text
	if shown.find("1. first") < 0 or shown.find("2. second") < 0:
		_fail("the client did not show the board in order: " + shown)
	if shown.find("1. first") > shown.find("2. second"):
		_fail("the client board numbers are out of order: " + shown)
	if int(b.view.get("board", {}).get("tile", {}).get("x", -1)) != 18:
		_fail("the client board tile x is wrong: " + str(b.view.get("board", {})))
	if int(b.view.get("board", {}).get("tile", {}).get("y", -1)) != 14:
		_fail("the client board tile y is wrong: " + str(b.view.get("board", {})))
	a.submit_command("board remove 1")
	if (
		a.board_notices != ["second"]
		or b.board_notices != ["second"]
		or c.board_notices != ["second"]
	):
		_fail("the owner's remove did not reach every client: " + str(b.board_notices))
	b.submit_command("board")
	if b.board_notices != ["second"]:
		_fail("the board did not read back after remove: " + str(b.board_notices))
	var total_now := int(world.rules.env.total_minutes())
	var clear_total := 1440 + WorldTalkScript.BOARD_CLEAR_HOUR * 60
	if clear_total <= total_now:
		clear_total += 1440
	world.rules.env.advance(float(clear_total - 1 - total_now))
	world.advance_world(1.0)
	if not a.board_notices.is_empty() or not b.board_notices.is_empty():
		_fail("the board did not clear at 6:00 on the clients: " + str(b.board_notices))
	if not b.view.has("board"):
		_fail("the board clear was not sent once to the clients")
	world.advance_world(1.0)
	if b.view.has("board"):
		_fail("the cleared board stayed in the regular view")
	a.last_refusal = ""
	a.submit_command("say")
	if a.last_refusal != WorldTalkScript.SAY_BLANK_LINE:
		_fail("a blank say did not get its refusal line: " + a.last_refusal)
	a.last_refusal = ""
	a.send("say", {"text": "\u0001\n"})
	if a.last_refusal != WorldTalkScript.SAY_BLANK_LINE:
		_fail("a control-only say did not get its refusal line: " + a.last_refusal)
	a.last_refusal = ""
	a.submit_command("say " + "x".repeat(WorldTalkScript.LINE_MAX + 1))
	if a.last_refusal != WorldTalkScript.SAY_LONG_LINE:
		_fail("a long say did not get its refusal line: " + a.last_refusal)
	a.last_refusal = ""
	a.send("shout", {"text": "x"})
	if a.last_refusal != "unknown command":
		_fail("a bad action did not get its refusal line: " + a.last_refusal)
	a.last_refusal = ""
	a.submit_command("dance")
	if a.last_refusal.find("Unknown command") < 0:
		_fail("a bad plain command did not get a clear line: " + a.last_refusal)
	for method: String in [
		"board_add", "board_remove", "set_board", "clear_board", "add_notice", "remove_notice"
	]:
		if a.has_method(method):
			_fail("the client has a method that changes the board: " + method)
	world.queue_free()


func _trade_totals(rules, names: Array) -> Dictionary:
	var out := {}
	for who: String in names:
		for entry: Variant in rules.trade.inventory_of(who):
			var id := String(entry)
			out[id] = int(out.get(id, 0)) + 1
	return out


func _test_trade_between_two_clients() -> void:
	var world = _world(base + "/trade")
	world.now_override = 3000.0
	var a = _sign_in(world, 1, "a@example.com", "correct horse", "Rook")
	var b = _sign_in(world, 2, "b@example.com", "correct horse", "Wren")
	world.links["Rook"] = a.receive_view
	world.links["Wren"] = b.receive_view
	world.rules.trade.set_inventory("Rook", ["item-might", "item-rest"])
	world.rules.trade.set_inventory("Wren", ["item-wits"])
	a.submit_command("trade Wren item-might")
	if String(a.trade.get("id", "")).is_empty() or String(b.trade.get("id", "")).is_empty():
		_fail("the trade offer did not reach both clients: " + str(b.trade))
	if b.trade.get("give", []) != ["item-might"] or String(b.trade.get("from", "")) != "Rook":
		_fail("the other client did not see the offer items: " + str(b.trade))
	if b.last_trade_line != WorldTradeScript.OFFERED_LINE:
		_fail("the other client did not get the offered line: " + b.last_trade_line)
	if b._trade_label.text.find("item-might") < 0:
		_fail("the client did not show the offer items: " + b._trade_label.text)
	var totals_before := _trade_totals(world.rules, ["Rook", "Wren"])
	b.submit_command("trade change item-wits")
	if (
		a.last_refusal != WorldTradeScript.CHANGED_LINE
		or b.last_refusal != WorldTradeScript.CHANGED_LINE
	):
		_fail("a change did not tell both clients: " + a.last_refusal + " / " + b.last_refusal)
	if b.trade.get("want", []) != ["item-wits"] or not bool(b.trade.get("changed", false)):
		_fail("the client did not get the changed trade: " + str(b.trade))
	if bool(b.trade.get("from_accepted", true)) or bool(b.trade.get("to_accepted", true)):
		_fail("the client kept an old accept after a change: " + str(b.trade))
	b.submit_command("trade accept")
	if not bool(b.trade.get("to_accepted", false)) or bool(b.trade.get("from_accepted", true)):
		_fail("the client did not see one accept: " + str(b.trade))
	if world.rules.trade.inventory_of("Rook") != ["item-might", "item-rest"]:
		_fail("items moved after one client accepted")
	if _trade_totals(world.rules, ["Rook", "Wren"]) != totals_before:
		_fail("item totals changed after one client accepted")
	a.submit_command("trade accept")
	if not a.trade.is_empty() or not b.trade.is_empty():
		_fail("the clients kept a finished trade: " + str(b.trade))
	if (
		a.last_trade_line != WorldTradeScript.COMPLETE_LINE
		or b.last_trade_line != WorldTradeScript.COMPLETE_LINE
	):
		_fail(
			(
				"trade complete did not reach both clients: "
				+ a.last_trade_line
				+ " / "
				+ b.last_trade_line
			)
		)
	if world.rules.trade.inventory_of("Rook") != ["item-rest", "item-wits"]:
		_fail(
			"the offerer client inventory is wrong: " + str(world.rules.trade.inventory_of("Rook"))
		)
	if world.rules.trade.inventory_of("Wren") != ["item-might"]:
		_fail("the other client inventory is wrong: " + str(world.rules.trade.inventory_of("Wren")))
	if _trade_totals(world.rules, ["Rook", "Wren"]) != totals_before:
		_fail("a client trade changed the combined item totals")
	if a.view.get("inventory", []) != ["item-rest", "item-wits"]:
		_fail("the view does not carry the new own inventory: " + str(a.view.get("inventory", [])))
	var aid := String(world.rules.players["Rook"].get("character", ""))
	var saved: Dictionary = world.store.load_character(aid)
	if saved.get("inventory", []) != ["item-rest", "item-wits"]:
		_fail(
			"the own inventory was not saved with the character: " + str(saved.get("inventory", []))
		)
	a.last_refusal = ""
	a.submit_command("trade Wren item-might")
	if a.last_refusal != WorldTradeScript.NO_ITEM_LINE:
		_fail("a client offer of an unheld item was not refused: " + a.last_refusal)
	a.submit_command("trade Wren item-rest")
	if String(b.trade.get("id", "")).is_empty():
		_fail("a second client offer did not reach the other client")
	b.submit_command("trade accept")
	var before_timeout := _trade_totals(world.rules, ["Rook", "Wren"])
	world.now_override += WorldTradeScript.TRADE_SECONDS + 1.0
	a.last_refusal = ""
	b.last_refusal = ""
	a.submit_command("who")
	if (
		a.last_refusal != WorldTradeScript.EXPIRED_LINE
		or b.last_refusal != WorldTradeScript.EXPIRED_LINE
	):
		_fail(
			"a trade timeout did not tell both clients: " + a.last_refusal + " / " + b.last_refusal
		)
	if not a.trade.is_empty() or not b.trade.is_empty():
		_fail("the clients kept a timed out trade")
	if _trade_totals(world.rules, ["Rook", "Wren"]) != before_timeout:
		_fail("a timed out client trade changed the item totals")
	if world.rules.trade.inventory_of("Rook") != ["item-rest", "item-wits"]:
		_fail("a timed out trade moved the offerer items")
	world.now_override += 2.0
	a.submit_command("trade Wren item-rest")
	b.submit_command("trade decline")
	if (
		a.last_trade_line != WorldTradeScript.DECLINED_LINE
		or b.last_trade_line != WorldTradeScript.DECLINED_LINE
	):
		_fail(
			(
				"a client decline did not tell both clients: "
				+ a.last_trade_line
				+ " / "
				+ b.last_trade_line
			)
		)
	if not a.trade.is_empty() or not b.trade.is_empty():
		_fail("the clients kept a declined trade")
	if _trade_totals(world.rules, ["Rook", "Wren"]) != before_timeout:
		_fail("a declined client trade changed the item totals")
	for method: String in [
		"set_inventory", "give_item", "set_trade", "force_trade", "trade_result", "complete_trade"
	]:
		if a.has_method(method):
			_fail("the client has a method that sets an inventory or trade: " + method)
	var cheat: Dictionary = world.receive(
		"Rook", {"action": "set_inventory", "payload": {"items": ["item-might"]}, "seq": 0}
	)
	if String(cheat.get("ignored", "")) != WorldTradeScript.SERVER_OWNS_ITEMS:
		_fail("the server accepted a direct inventory set: " + str(cheat.get("ignored", "")))
	if world.rules.trade.inventory_of("Rook") != ["item-rest", "item-wits"]:
		_fail("a direct inventory set changed the own inventory")
	world.queue_free()


func _bank_totals(rules, names: Array) -> Dictionary:
	var out := {}
	for who: String in names:
		for entry: Variant in rules.trade.inventory_of(who):
			var id := String(entry)
			out[id] = int(out.get(id, 0)) + 1
		for entry: Variant in rules.bank.bank_of(who):
			var id := String(entry)
			out[id] = int(out.get(id, 0)) + 1
	return out


func _test_bank_survives_reconnect_and_restart() -> void:
	var world = _world(base + "/bank")
	world.now_override = 3000.0
	var a = _sign_in(world, 1, "a@example.com", "correct horse", "Rook")
	world.links["Rook"] = a.receive_view
	world.rules.trade.set_inventory("Rook", ["item-might", "item-might", "item-rest"])
	var id := String(world.rules.players["Rook"]["character"])
	# Away from the bank tile the command line says no bank here.
	world.rules.players["Rook"]["x"] = 2
	world.rules.players["Rook"]["y"] = 25
	a.last_refusal = ""
	a.submit_command("bank")
	if a.last_refusal != WorldBankScript.NO_BANK_LINE:
		_fail("a client bank list away from the bank was not refused: " + a.last_refusal)
	# Exactly 4 tiles from the bank works from the town command line.
	world.rules.players["Rook"]["x"] = WorldBankScript.BANK_TILE.x
	world.rules.players["Rook"]["y"] = WorldBankScript.BANK_TILE.y + WorldBankScript.BANK_DISTANCE
	var totals_before := _bank_totals(world.rules, ["Rook"])
	a.last_refusal = ""
	a.submit_command("bank")
	if a.last_refusal != "":
		_fail("a client bank list at the bank was refused: " + a.last_refusal)
	if String(a.view.get("line", "")) != WorldBankScript.EMPTY_LINE:
		_fail("the client bank list did not show an empty bank: " + String(a.view.get("line", "")))
	a.last_refusal = ""
	a.submit_command("bank deposit item-might 2")
	if a.last_refusal != "":
		_fail("a client bank deposit was refused: " + a.last_refusal)
	if world.rules.trade.inventory_of("Rook") != ["item-rest"]:
		_fail("a client deposit left the wrong inventory: " + str(world.rules.trade.inventory_of("Rook")))
	if world.rules.bank.count_item("Rook", "item-might") != 2:
		_fail("a client deposit did not bank two items: " + str(world.rules.bank.bank_of("Rook")))
	if a.own_inventory != ["item-rest"]:
		_fail("the client view did not show the inventory after a deposit: " + str(a.own_inventory))
	if _bank_totals(world.rules, ["Rook"]) != totals_before:
		_fail("a client deposit changed inventory plus bank totals")
	a.submit_command("bank deposit item-rest")
	if world.rules.trade.inventory_of("Rook") != []:
		_fail("a client default deposit did not move one item")
	if world.rules.bank.count_item("Rook", "item-rest") != 1:
		_fail("a client default deposit did not bank one item")
	a.last_refusal = ""
	a.submit_command("bank")
	var list_line := String(a.view.get("line", ""))
	if list_line.find("item-might x2") < 0 or list_line.find("item-rest x1") < 0:
		_fail("the client bank list did not show counts: " + list_line)
	a.last_refusal = ""
	a.submit_command("bank deposit item-wits many")
	if a.last_refusal != WorldBankScript.NOT_NUMBER_LINE:
		_fail("a bad client count was not refused with not a number: " + a.last_refusal)
	a.last_refusal = ""
	a.submit_command("bank deposit item-rest 0")
	if a.last_refusal != WorldBankScript.NOT_NUMBER_LINE:
		_fail("a zero client count was not refused with not a number: " + a.last_refusal)
	a.last_refusal = ""
	a.submit_command("bank deposit item-wits")
	if a.last_refusal != WorldBankScript.NO_ITEM_LINE:
		_fail("a client deposit of an unheld item was not refused: " + a.last_refusal)
	a.last_refusal = ""
	a.submit_command("bank withdraw item-might 3")
	if a.last_refusal != WorldBankScript.BANK_NO_ITEM_LINE:
		_fail("withdrawing more than banked was not refused: " + a.last_refusal)
	if _bank_totals(world.rules, ["Rook"]) != totals_before:
		_fail("refused client bank actions changed totals")
	a.last_refusal = ""
	a.submit_command("bank withdraw item-might")
	if a.last_refusal != "":
		_fail("a client withdraw was refused: " + a.last_refusal)
	if world.rules.trade.inventory_of("Rook") != ["item-might"]:
		_fail("a client default withdraw left the wrong inventory: " + str(world.rules.trade.inventory_of("Rook")))
	if world.rules.bank.count_item("Rook", "item-might") != 1:
		_fail("a client default withdraw took the wrong count from the bank")
	a.submit_command("bank withdraw item-rest 1")
	if world.rules.trade.inventory_of("Rook") != ["item-might", "item-rest"]:
		_fail("a client counted withdraw left the wrong inventory: " + str(world.rules.trade.inventory_of("Rook")))
	if world.rules.bank.count_item("Rook", "item-rest") != 0:
		_fail("a client counted withdraw left the bank wrong")
	if _bank_totals(world.rules, ["Rook"]) != totals_before:
		_fail("client withdraws changed inventory plus bank totals")
	var saved: Dictionary = world.store.load_character(id)
	if saved.get("bank", []) != ["item-might"]:
		_fail("the bank was not saved with the character: " + str(saved.get("bank", [])))
	# Logout and log in again: the same character keeps its bank.
	a.send("logout", {})
	a.send("login", {"email": "a@example.com", "password": "correct horse"})
	if not bool(a.login_result.get("ok", false)):
		_fail("the login after logout failed")
	a.send("enter", {"character": id})
	if not bool(a.login_result.get("ok", false)):
		_fail("the character did not re-enter after logout: " + String(a.login_result.get("line", "")))
	a.last_refusal = ""
	a.submit_command("bank")
	if String(a.view.get("line", "")).find("item-might x1") < 0:
		_fail("the bank did not survive a reconnect: " + String(a.view.get("line", "")))
	# Restart the whole world: the bank and inventory come back from the save.
	world.queue_free()
	await process_frame
	var again = _world(base + "/bank")
	var b = _client(again, 3)
	again.links["Rook"] = b.receive_view
	b.send("login", {"email": "a@example.com", "password": "correct horse"})
	if not bool(b.login_result.get("ok", false)):
		_fail("the login after the bank restart failed")
	b.send("enter", {"character": id})
	if not bool(b.login_result.get("ok", false)):
		_fail("the character did not come back after the bank restart: " + String(b.login_result.get("line", "")))
		again.queue_free()
		return
	if again.rules.trade.inventory_of("Rook") != ["item-might", "item-rest"]:
		_fail("the inventory changed across the bank restart")
	if again.rules.bank.bank_of("Rook") != ["item-might"]:
		_fail("the bank did not load after restart: " + str(again.rules.bank.bank_of("Rook")))
	b.last_refusal = ""
	b.submit_command("bank")
	if String(b.view.get("line", "")).find("item-might x1") < 0:
		_fail("the bank list after restart did not show the item: " + String(b.view.get("line", "")))
	b.submit_command("bank withdraw item-might")
	if _bank_totals(again.rules, ["Rook"]) != totals_before:
		_fail("the bank restart and withdraw duplicated or lost items")
	if again.rules.trade.count_item("Rook", "item-might") != 2 or not again.rules.bank.bank_of("Rook").is_empty():
		_fail("the withdrew item did not return to inventory after restart")
	var final_saved: Dictionary = again.store.load_character(id)
	if not final_saved.get("bank", []).is_empty():
		_fail("the emptied bank was not saved with the character: " + str(final_saved.get("bank", [])))
	again.queue_free()


func _work_character_of_doc(store, character_id: String, role: String) -> Dictionary:
	var doc: Dictionary = store.load_character(character_id)
	var party: Variant = doc.get("party", {})
	if typeof(party) != TYPE_DICTIONARY:
		return {}
	var characters: Variant = (party as Dictionary).get("characters", {})
	if typeof(characters) != TYPE_DICTIONARY:
		return {}
	return (characters as Dictionary).get(role, {})


func _work_saved_last(store, character_id: String) -> float:
	var doc: Dictionary = store.load_character(character_id)
	return float(doc.get("work", {}).get("last", -1.0))


func _test_work_survives_reconnect_and_restart() -> void:
	var world = _world(base + "/work")
	world.now_override = 3000.0
	var a = _sign_in(world, 1, "work@example.com", "correct horse", "Maker")
	world.links["Maker"] = a.receive_view
	var id := String(world.rules.players.get("Maker", {}).get("character", ""))
	var role := String(world.rules.players.get("Maker", {}).get("role", ""))
	if id.is_empty() or role.is_empty():
		_fail("the work test character did not enter")
		a.queue_free()
		world.queue_free()
		return
	var skill_name := String(
		world.rules.skills.get(WorldWorkScript.SKILL_ID, {}).get("name", "")
	)
	if skill_name.is_empty():
		_fail("the work skill has no existing name: " + WorldWorkScript.SKILL_ID)
	# Away from the work spot the command line says no work here.
	world.rules.players["Maker"]["x"] = 2
	world.rules.players["Maker"]["y"] = 25
	a.last_refusal = ""
	a.submit_command("work")
	if a.last_refusal != WorldWorkScript.NO_WORK_LINE:
		_fail("a client work away from the work spot was not refused: " + a.last_refusal)
	if RpgSkillsScript.uses_of(_work_character_of_doc(world.store, id, role), WorldWorkScript.SKILL_ID) != 0:
		_fail("work away from the work spot gave skill use")
	# Exactly 4 tiles from the work spot works from the town command line.
	world.rules.players["Maker"]["x"] = WorldWorkScript.WORK_TILE.x
	world.rules.players["Maker"]["y"] = WorldWorkScript.WORK_TILE.y + WorldWorkScript.WORK_DISTANCE
	a.last_refusal = ""
	a.submit_command("work")
	if a.last_refusal != "":
		_fail("a client work at the work spot was refused: " + a.last_refusal)
	if String(a.view.get("line", "")) != WorldWorkScript.work_line(skill_name):
		_fail("the client work line is wrong: " + String(a.view.get("line", "")))
	var character := _work_character_of_doc(world.store, id, role)
	if RpgSkillsScript.uses_of(character, WorldWorkScript.SKILL_ID) != 1:
		_fail("one client work act did not save one skill use")
	if (SkillCapsScript.state_of(character).get("times", []) as Array).size() != 1:
		_fail("one client work act did not save one cap use")
	if absf(_work_saved_last(world.store, id) - 3000.0) > 0.001:
		_fail("the work time was not saved with the character: " + str(_work_saved_last(world.store, id)))
	# Work again too soon is refused and adds nothing.
	world.now_override = 3000.0 + WorldWorkScript.WORK_COOLDOWN_SECONDS - 0.5
	a.last_refusal = ""
	a.submit_command("work")
	if a.last_refusal != WorldWorkScript.TOO_SOON_LINE:
		_fail("a client work too soon was not refused: " + a.last_refusal)
	character = _work_character_of_doc(world.store, id, role)
	if RpgSkillsScript.uses_of(character, WorldWorkScript.SKILL_ID) != 1:
		_fail("a refused work too soon added a skill use")
	# Logout and log in again: the same character keeps its work state and uses.
	a.send("logout", {})
	a.send("login", {"email": "work@example.com", "password": "correct horse"})
	if not bool(a.login_result.get("ok", false)):
		_fail("the login after working failed")
	a.send("enter", {"character": id})
	if not bool(a.login_result.get("ok", false)):
		_fail("the character did not re-enter after working: " + String(a.login_result.get("line", "")))
		a.queue_free()
		world.queue_free()
		return
	a.last_refusal = ""
	a.submit_command("work")
	if a.last_refusal != WorldWorkScript.TOO_SOON_LINE:
		_fail("the work wait did not survive a reconnect: " + a.last_refusal)
	character = _work_character_of_doc(world.store, id, role)
	if RpgSkillsScript.uses_of(character, WorldWorkScript.SKILL_ID) != 1:
		_fail("a reconnect reset the work skill use")
	if absf(_work_saved_last(world.store, id) - 3000.0) > 0.001:
		_fail("a reconnect changed the saved work time")
	# At the end of the wait, another work act saves the second use.
	world.now_override = 3000.0 + WorldWorkScript.WORK_COOLDOWN_SECONDS
	a.last_refusal = ""
	a.submit_command("work")
	if a.last_refusal != "":
		_fail("a client work after the wait was refused: " + a.last_refusal)
	character = _work_character_of_doc(world.store, id, role)
	if RpgSkillsScript.uses_of(character, WorldWorkScript.SKILL_ID) != 2:
		_fail("the second client work act did not save two uses")
	if (SkillCapsScript.state_of(character).get("times", []) as Array).size() != 2:
		_fail("the second client work act did not save two cap uses")
	if absf(_work_saved_last(world.store, id) - 3003.0) > 0.001:
		_fail("the second work time was not saved: " + str(_work_saved_last(world.store, id)))
	# Restart the whole world still inside the wait: the saved work state refuses.
	world.queue_free()
	await process_frame
	var again = _world(base + "/work")
	again.now_override = 3003.0 + WorldWorkScript.WORK_COOLDOWN_SECONDS - 0.5
	var b = _client(again, 3)
	again.links["Maker"] = b.receive_view
	b.send("login", {"email": "work@example.com", "password": "correct horse"})
	if not bool(b.login_result.get("ok", false)):
		_fail("the login after the work restart failed")
		again.queue_free()
		return
	b.send("enter", {"character": id})
	if not bool(b.login_result.get("ok", false)):
		_fail("the character did not come back after the work restart: " + String(b.login_result.get("line", "")))
		again.queue_free()
		return
	character = _work_character_of_doc(again.store, id, role)
	if RpgSkillsScript.uses_of(character, WorldWorkScript.SKILL_ID) != 2:
		_fail("the work skill uses did not load after restart")
	if (SkillCapsScript.state_of(character).get("times", []) as Array).size() != 2:
		_fail("the work cap uses did not load after restart")
	if absf(float(again.rules.players["Maker"].get("work", {}).get("last", -1.0)) - 3003.0) > 0.001:
		_fail(
			(
				"the work time did not load after restart: "
				+ str(again.rules.players["Maker"].get("work", {}))
			)
		)
	# After a restart the character returns to the town start tile; go back to work.
	again.rules.players["Maker"]["x"] = WorldWorkScript.WORK_TILE.x
	again.rules.players["Maker"]["y"] = WorldWorkScript.WORK_TILE.y + WorldWorkScript.WORK_DISTANCE
	b.last_refusal = ""
	b.submit_command("work")
	if b.last_refusal != WorldWorkScript.TOO_SOON_LINE:
		_fail("the work wait did not survive a restart: " + b.last_refusal)
	character = _work_character_of_doc(again.store, id, role)
	if RpgSkillsScript.uses_of(character, WorldWorkScript.SKILL_ID) != 2:
		_fail("a restart reset the work skill uses")
	# After the wait the work act works and saves the third use.
	again.now_override = 3003.0 + WorldWorkScript.WORK_COOLDOWN_SECONDS
	b.last_refusal = ""
	b.submit_command("work")
	if b.last_refusal != "":
		_fail("work after the restart and wait was refused: " + b.last_refusal)
	character = _work_character_of_doc(again.store, id, role)
	if RpgSkillsScript.uses_of(character, WorldWorkScript.SKILL_ID) != 3:
		_fail("the post-restart work act did not save three uses")
	if (SkillCapsScript.state_of(character).get("times", []) as Array).size() != 3:
		_fail("the post-restart work act did not save three cap uses")
	if absf(_work_saved_last(again.store, id) - 3006.0) > 0.001:
		_fail("the post-restart work time was not saved: " + str(_work_saved_last(again.store, id)))
	again.queue_free()


func _skill_rows_match_saved(
	facts: Dictionary, character: Dictionary, rpg_skills: Dictionary, progress_config: Dictionary, where: String
) -> void:
	if facts.is_empty() or not (facts.get("rows", []) is Array):
		_fail("the skills view has no plain rows " + where)
		return
	for id: String in rpg_skills:
		var name := String(rpg_skills.get(id, {}).get("name", id))
		var row := _skill_row_named(facts, name)
		if row.is_empty():
			_fail("the skills view has no row for " + name + " " + where)
			continue
		if int(row.get("level", 0)) != RpgSkillsScript.level_of(character, id, rpg_skills) or int(row.get("to_next", -1)) != RpgSkillsScript.to_next(character, id, rpg_skills):
			_fail("the shown skill does not match the saved skill for " + name + " " + where + ": " + str(row))
		if String(row.get("line", "")) != RpgSkillsScript.line(character, rpg_skills, id):
			_fail("the shown skill line does not match the existing line for " + name + " " + where)
	for entry: Dictionary in ProgressScript.entries(progress_config):
		var id := String(entry.get("id", ""))
		var name := String(entry.get("name", id))
		var row := _skill_row_named(facts, name)
		if row.is_empty():
			_fail("the skills view has no row for " + name + " " + where)
			continue
		if (
			int(row.get("level", 0)) != ProgressScript.level_of(character, id, progress_config)
			or int(row.get("experience", -1)) != ProgressScript.experience_of(character, id, progress_config)
			or int(row.get("to_next", -1)) != ProgressScript.to_next(character, id, progress_config)
		):
			_fail("the shown fight skill does not match the saved skill for " + name + " " + where + ": " + str(row))


func _skill_row_named(facts: Dictionary, name: String) -> Dictionary:
	for row: Dictionary in facts.get("rows", []):
		if String(row.get("name", "")) == name:
			return row
	return {}


func _check_skills_output(client, facts: Dictionary, where: String) -> void:
	var lines: Array = facts.get("lines", [])
	var text := String(facts.get("text", ""))
	if String(client.view.get("line", "")) != text:
		_fail("the skills command line does not match the plain view fields " + where)
	if "\n".join(PackedStringArray(lines)) != text:
		_fail("the skills lines do not match the command text " + where)
	var sheet: String = client._sheet.text_now()
	for row: Dictionary in facts.get("rows", []):
		var line := String(row.get("line", ""))
		if not lines.has(line):
			_fail("a skill row line is missing from the skills command output " + where + ": " + line)
		if sheet.find(line) < 0:
			_fail("the client sheet panel does not draw the skill line " + where + ": " + line)
	if sheet.find(String(facts.get("text", ""))) < 0:
		_fail("the client sheet panel does not draw the skills lines " + where)


func _test_skills_survive_relog_and_restart() -> void:
	var path := base + "/skills"
	var world = _world(path)
	world.now_override = 3000.0
	var a = _sign_in(world, 1, "skills@example.com", "correct horse", "Learner")
	world.links["Learner"] = a.receive_view
	var id := String(world.rules.players.get("Learner", {}).get("character", ""))
	var role := String(world.rules.players.get("Learner", {}).get("role", ""))
	if id.is_empty() or role.is_empty():
		_fail("the skills test character did not enter")
		a.queue_free()
		world.queue_free()
		return
	var rpg_skills: Dictionary = world.rules.skills
	var progress_config: Dictionary = world.rules.progress_config
	a.last_refusal = ""
	a.submit_command("skills")
	if a.last_refusal != "":
		_fail("a client skills command was refused: " + a.last_refusal)
	var new_facts: Dictionary = a.view.get("skills", {})
	if not bool(new_facts.get("nothing_risen", false)):
		_fail("the new character did not see nothing has risen yet")
	var new_lines: Array = new_facts.get("lines", [])
	if not new_lines.has(WorldSkillsScript.NOTHING_RISEN_LINE):
		_fail("the new character skills lines have no nothing risen yet line: " + str(new_lines))
	_check_skills_output(a, new_facts, "for a new character")
	a.last_refusal = ""
	a.submit_command("skills now")
	if a.last_refusal != "Use skills.":
		_fail("the client accepted an argument on skills: " + a.last_refusal)
	# Two skills rise through the server: repair by work and the strike tag by act.
	world.rules.players["Learner"]["x"] = WorldWorkScript.WORK_TILE.x
	world.rules.players["Learner"]["y"] = WorldWorkScript.WORK_TILE.y
	for i in 4:
		if i > 0:
			world.now_override += WorldWorkScript.WORK_COOLDOWN_SECONDS
		a.last_refusal = ""
		a.submit_command("work")
		if a.last_refusal != "":
			_fail("the skills work act was refused: " + a.last_refusal)
			break
	world.rules.now_time = world.clock_now()
	world.rules.players["Learner"]["acted"] = ""
	var acted: Dictionary = world.rules.handle("Learner", "act", {"tag": "strike"}, 0)
	if String(acted.get("ignored", "")) != "":
		_fail("the skills strike act was refused: " + str(acted.get("ignored", "")))
	# A fight skill rises through the existing progress skill code and saves.
	var live_holder: Dictionary = world.rules.party.get("characters", {}).get(role, {})
	var awarded: Dictionary = ProgressScript.award(live_holder, "striking", 3, progress_config)
	if not bool(awarded.get("ok", false)):
		_fail("the skills fight skill use failed: " + str(awarded))
	world.rules.party["experience"] = 5
	world.rules.party["total_experience"] = 9
	world.rules.save_all()
	var saved_char: Dictionary = _work_character_of_doc(world.store, id, role)
	if saved_char.is_empty():
		_fail("the skills test character save is empty")
		a.queue_free()
		world.queue_free()
		return
	a.last_refusal = ""
	a.submit_command("skills")
	if a.last_refusal != "":
		_fail("the used skills command was refused: " + a.last_refusal)
	var used_facts: Dictionary = a.view.get("skills", {})
	if bool(used_facts.get("nothing_risen", true)):
		_fail("skills still said nothing has risen after two skills were used")
	_skill_rows_match_saved(used_facts, saved_char, rpg_skills, progress_config, "before relog")
	_check_skills_output(a, used_facts, "before relog")
	var exp: Dictionary = used_facts.get("experience", {})
	if int(exp.get("to_spend", -1)) != 5 or int(exp.get("total", -1)) != 9:
		_fail("the experience total fields do not match after use: " + str(exp))
	if String(exp.get("line", "")) != "Experience: 5 to spend, 9 in total.":
		_fail("the experience line is not plain after use: " + String(exp.get("line", "")))
	var saved_repair := _skill_row_named(used_facts, String(rpg_skills.get("repair", {}).get("name", "repair")))
	if saved_repair.is_empty() or int(saved_repair.get("level", 0)) != 2 or int(saved_repair.get("to_next", -1)) != 6:
		_fail("the work skill did not show level 2 with 6 to go: " + str(saved_repair))
	var saved_strike := _skill_row_named(used_facts, String(rpg_skills.get("fight hand to hand", {}).get("name", "")))
	if saved_strike.is_empty() or int(saved_strike.get("level", 0)) != 1 or int(saved_strike.get("to_next", -1)) != 3:
		_fail("the strike skill did not show its use progress: " + str(saved_strike))
	# Relog keeps the shown level and progress equal to the saved values.
	a.send("logout", {})
	a.send("login", {"email": "skills@example.com", "password": "correct horse"})
	if not bool(a.login_result.get("ok", false)):
		_fail("the login after working skills failed")
	a.send("enter", {"character": id})
	if not bool(a.login_result.get("ok", false)):
		_fail("the character did not re-enter after working skills: " + String(a.login_result.get("line", "")))
		a.queue_free()
		world.queue_free()
		return
	a.last_refusal = ""
	a.submit_command("skills")
	if a.last_refusal != "":
		_fail("the skills command after relog was refused: " + a.last_refusal)
	var relog_facts: Dictionary = a.view.get("skills", {})
	_skill_rows_match_saved(relog_facts, saved_char, rpg_skills, progress_config, "after relog")
	_check_skills_output(a, relog_facts, "after relog")
	if String(relog_facts.get("text", "")) != String(used_facts.get("text", "")):
		_fail("the skills text changed after relog")
	world.queue_free()
	await process_frame
	# Restart the whole world and check the same saved values and command lines.
	var again = _world(path)
	again.now_override = 3005.0
	var b = _client(again, 3)
	again.links["Learner"] = b.receive_view
	b.send("login", {"email": "skills@example.com", "password": "correct horse"})
	if not bool(b.login_result.get("ok", false)):
		_fail("the skills restart login failed: " + String(b.login_result.get("line", "")))
	b.send("enter", {"character": id})
	if not bool(b.login_result.get("ok", false)):
		_fail("the character did not come back after the skills restart: " + String(b.login_result.get("line", "")))
		again.queue_free()
		return
	b.last_refusal = ""
	b.submit_command("skills")
	if b.last_refusal != "":
		_fail("the skills command after restart was refused: " + b.last_refusal)
	var restart_facts: Dictionary = b.view.get("skills", {})
	_skill_rows_match_saved(restart_facts, saved_char, rpg_skills, progress_config, "after restart")
	_check_skills_output(b, restart_facts, "after restart")
	if String(restart_facts.get("text", "")) != String(used_facts.get("text", "")):
		_fail("the skills text changed after restart")
	var restart_exp: Dictionary = restart_facts.get("experience", {})
	if int(restart_exp.get("to_spend", -1)) != 5 or int(restart_exp.get("total", -1)) != 9:
		_fail("the experience total did not survive the restart: " + str(restart_exp))
	again.queue_free()


func _saved_health(store, character_id: String, role: String) -> int:
	var doc: Dictionary = store.load_character(character_id)
	return int(doc.get("party", {}).get("health", {}).get(role, -1))


func _test_rest_health_survives_relog_and_restart() -> void:
	var world = _world(base + "/rest")
	world.now_override = 3000.0
	var a = _sign_in(world, 1, "rest@example.com", "correct horse", "Sleeper")
	world.links["Sleeper"] = a.receive_view
	var id := String(world.rules.players.get("Sleeper", {}).get("character", ""))
	var role := String(world.rules.players.get("Sleeper", {}).get("role", ""))
	if id.is_empty() or role.is_empty():
		_fail("the rest test character did not enter")
		a.queue_free()
		world.queue_free()
		return
	var conf: Dictionary = WorldRestScript.load_config()
	if conf.is_empty():
		_fail("rest.json is missing for the saved health test")
		world.queue_free()
		return
	var step := WorldRestScript.seconds_per_tick(conf)
	var gain := WorldRestScript.health_per_tick(conf)
	var full: int = world.rules._full_health("Sleeper")
	world.rules.party["health"][role] = 4
	world.rules.players["Sleeper"]["x"] = WorldRestScript.REST_TILE.x
	world.rules.players["Sleeper"]["y"] = WorldRestScript.REST_TILE.y
	world.rules.players["Sleeper"]["path"] = []
	world.rules.save_all()
	if _saved_health(world.store, id, role) != 4:
		_fail("the saved rest test health did not start at 4")
	var before_character := JSON.stringify(world.rules.party.get("characters", {}))
	a.last_refusal = ""
	a.submit_command("rest")
	if a.last_refusal != "":
		_fail("a client rest on the rest tile was refused: " + a.last_refusal)
	if not bool(a.view.get("resting", false)):
		_fail("the client view did not show resting after rest")
	if int(a.view.get("health", -1)) != 4 or int(a.view.get("health_max", -1)) != full:
		_fail("the client view did not show the plain health fields: " + str(a.view.get("health", -1)))
	if String(a.view.get("line", "")) != WorldRestScript.START_LINE:
		_fail("the client rest line is wrong: " + String(a.view.get("line", "")))
	if not a._status.text.contains("Health: 4 of " + str(full)):
		_fail("the client status did not show health: " + a._status.text)
	if not a._status.text.contains("Resting."):
		_fail("the client status did not show resting: " + a._status.text)
	# One server timer tick on the world path recovers health and saves it.
	world.advance_world(step + 0.001)
	var after_one := mini(full, 4 + gain)
	if int(a.view.get("health", -1)) != after_one:
		_fail("one server rest tick did not reach the client view: " + str(a.view.get("health", -1)))
	if _saved_health(world.store, id, role) != after_one:
		_fail("one rest tick did not save health on the character: " + str(_saved_health(world.store, id, role)))
	if bool(a.view.get("resting", false)) and not a._status.text.contains("Resting."):
		_fail("the client status dropped resting while resting: " + a._status.text)
	if after_one >= full and bool(a.view.get("resting", false)):
		_fail("reaching full health on a server tick did not end rest")
	if JSON.stringify(world.rules.party.get("characters", {})) != before_character:
		_fail("rest changed skills, experience or character progress in the saved path")
	var kept := int(a.view.get("health", after_one))
	# Log out and back in: the recovered health stays and resting is not saved.
	a.send("logout", {})
	a.send("login", {"email": "rest@example.com", "password": "correct horse"})
	if not bool(a.login_result.get("ok", false)):
		_fail("the login after resting failed")
		a.queue_free()
		world.queue_free()
		return
	a.send("enter", {"character": id})
	if not bool(a.login_result.get("ok", false)):
		_fail("the character did not re-enter after resting: " + String(a.login_result.get("line", "")))
		a.queue_free()
		world.queue_free()
		return
	if int(a.view.get("health", -1)) != kept:
		_fail("relog did not keep the recovered health: " + str(a.view.get("health", -1)))
	if bool(a.view.get("resting", false)):
		_fail("relog kept the resting flag")
	if _saved_health(world.store, id, role) != kept:
		_fail("relog saved the wrong health: " + str(_saved_health(world.store, id, role)))
	# Restart the whole world: the same recovered health loads from the save.
	world.queue_free()
	await process_frame
	var again = _world(base + "/rest")
	again.now_override = 3000.0
	var b = _client(again, 3)
	again.links["Sleeper"] = b.receive_view
	b.send("login", {"email": "rest@example.com", "password": "correct horse"})
	if not bool(b.login_result.get("ok", false)):
		_fail("the login after the rest restart failed")
		again.queue_free()
		return
	b.send("enter", {"character": id})
	if not bool(b.login_result.get("ok", false)):
		_fail("the character did not come back after the rest restart: " + String(b.login_result.get("line", "")))
		again.queue_free()
		return
	if int(b.view.get("health", -1)) != kept:
		_fail("restart did not keep the recovered health: " + str(b.view.get("health", -1)))
	if int(b.view.get("health_max", -1)) != full:
		_fail("restart did not keep the plain health_max field: " + str(b.view.get("health_max", -1)))
	if bool(b.view.get("resting", false)):
		_fail("restart kept the resting flag")
	if _saved_health(again.store, id, role) != kept:
		_fail("restart saved the wrong health: " + str(_saved_health(again.store, id, role)))
	var before_parsed: Variant = JSON.parse_string(before_character)
	var after_parsed: Variant = JSON.parse_string(JSON.stringify(again.rules.party.get("characters", {})))
	if JSON.stringify(after_parsed) != JSON.stringify(before_parsed):
		_fail("restart changed skills, experience or character progress")
	b.queue_free()
	again.queue_free()


func _ground_totals(rules, names: Array) -> Dictionary:
	var out := {}
	for who: String in names:
		for entry: Variant in rules.trade.inventory_of(who):
			var id := String(entry)
			out[id] = int(out.get(id, 0)) + 1
		for entry: Variant in rules.bank.bank_of(who):
			var id := String(entry)
			out[id] = int(out.get(id, 0)) + 1
	for pile: Dictionary in rules.ground.view_list():
		var id := String(pile.get("item", ""))
		out[id] = int(out.get(id, 0)) + int(pile.get("count", 0))
	return out


func _test_ground_survives_disconnect_and_second_player() -> void:
	var world = _world(base + "/ground")
	world.now_override = 3000.0
	var a = _sign_in(world, 1, "ground@example.com", "correct horse", "Rook")
	var b = _sign_in(world, 2, "ground2@example.com", "correct horse", "Wren")
	world.links["Rook"] = a.receive_view
	world.links["Wren"] = b.receive_view
	var rid := String(world.rules.players.get("Rook", {}).get("character", ""))
	if rid.is_empty() or not world.rules.players.has("Wren"):
		_fail("the ground test characters did not enter")
		a.queue_free()
		b.queue_free()
		world.queue_free()
		return
	var tile := Vector2i(16, 14)
	for who: String in ["Rook", "Wren"]:
		world.rules.players[who]["x"] = tile.x
		world.rules.players[who]["y"] = tile.y
	world.rules.trade.set_inventory("Rook", ["item-might", "item-might", "item-rest"])
	world.rules.bank.set_bank("Rook", ["item-wits"])
	world.rules.trade.set_inventory("Wren", [])
	world.rules.bank.set_bank("Wren", ["item-rest"])
	world.rules.party["items"] = ["item-might", "item-rest"]
	var totals := _ground_totals(world.rules, ["Rook", "Wren"])
	# Rook drops two items from the town command line; both clients see the pile.
	a.last_refusal = ""
	a.submit_command("drop item-might 2")
	if a.last_refusal != "":
		_fail("a client drop was refused: " + a.last_refusal)
	if world.rules.trade.inventory_of("Rook") != ["item-rest"]:
		_fail("a client drop left the wrong inventory: " + str(world.rules.trade.inventory_of("Rook")))
	if world.rules.ground.count_at(tile, "item-might") != 2:
		_fail("a client drop did not place two items on the tile")
	if a.view.get("ground_piles", []).is_empty() or b.view.get("ground_piles", []).is_empty():
		_fail("the server view did not show the pile to both clients")
	if a._town.ground_piles.size() != 1 or b._town.ground_piles.size() != 1:
		_fail("the client town view did not show the ground pile")
	if _ground_totals(world.rules, ["Rook", "Wren"]) != totals:
		_fail("a client drop changed held plus bank plus ground totals")
	# A disconnect keeps the pile once and leaves Rook's held items saved.
	world._drop_peer(1)
	if world.rules.ground.count_at(tile, "item-might") != 2:
		_fail("a disconnect duplicated or lost a ground pile")
	if _ground_totals(world.rules, ["Rook", "Wren"]) != totals:
		_fail("a disconnect changed item totals")
	var saved: Dictionary = world.store.load_character(rid)
	if saved.get("inventory", []) != ["item-rest"]:
		_fail("a disconnect saved the wrong held inventory: " + str(saved.get("inventory", [])))
	if world.rules.bank.bank_of("Rook") != ["item-wits"]:
		_fail("a drop or disconnect touched Rook's bank")
	# Rook reconnects: the world pile is still there once, not tied to Rook.
	var c = _client(world, 3)
	world.links["Rook"] = c.receive_view
	c.send("login", {"email": "ground@example.com", "password": "correct horse"})
	if not bool(c.login_result.get("ok", false)):
		_fail("the login after a ground disconnect failed")
	c.send("enter", {"character": rid})
	if not bool(c.login_result.get("ok", false)):
		_fail("the character did not come back after a ground disconnect: " + String(c.login_result.get("line", "")))
		c.queue_free()
		b.queue_free()
		world.queue_free()
		return
	if world.rules.ground.count_at(tile, "item-might") != 2:
		_fail("a reconnect changed the ground pile count")
	if world.rules.trade.inventory_of("Rook") != ["item-rest"]:
		_fail("a reconnect changed Rook's held inventory")
	if c.view.get("ground_piles", []).is_empty():
		_fail("the reconnected client view did not show the pile")
	# Wren stands on the same tile and takes the pile Rook left.
	b.last_refusal = ""
	b.submit_command("take item-might 2")
	if b.last_refusal != "":
		_fail("a second player could not take the pile from the town line: " + b.last_refusal)
	if world.rules.trade.count_item("Wren", "item-might") != 2:
		_fail("a second player's take left the wrong Wren inventory: " + str(world.rules.trade.inventory_of("Wren")))
	if world.rules.ground.count_at(tile, "item-might") != 0:
		_fail("a second player's take removed the wrong pile count")
	if b._town.ground_piles.size() != 0:
		_fail("the second player's client view kept the taken pile")
	if _ground_totals(world.rules, ["Rook", "Wren"]) != totals:
		_fail("a second player's take changed held plus bank plus ground totals")
	if world.rules.bank.bank_of("Rook") != ["item-wits"] or world.rules.bank.bank_of("Wren") != ["item-rest"]:
		_fail("ground drop or take touched a bank")
	c.link = Callable()
	c.queue_free()
	b.link = Callable()
	b.queue_free()
	a.link = Callable()
	a.queue_free()
	world.queue_free()


func _test_map_and_tile_survive_reconnect_and_restart() -> void:
	var world = _world(base + "/map_save")
	world.now_override = 4000.0
	var a = _sign_in(world, 1, "gate@example.com", "correct horse", "Walker")
	world.links["Walker"] = a.receive_view
	var id := String(world.rules.players.get("Walker", {}).get("character", ""))
	if id.is_empty():
		_fail("the gate travel character did not enter")
		a.queue_free()
		world.queue_free()
		return
	if String(a.view.get("map", "")) != WorldRulesScript.TOWN_MAP:
		_fail("the new character does not start in the town")
	var walk_out: Dictionary = world.receive(
		"Walker", {"action": "walk", "payload": {"to": {"x": 19, "y": 29}}, "seq": 0}
	)
	if not bool(walk_out.get("changed", false)):
		_fail("the server refused the walk to the town gate: " + str(walk_out.get("ignored", "")))
	var guard := 0
	while guard < 250 and String(world.rules.view("Walker").get("map", "")) == WorldRulesScript.TOWN_MAP:
		world.rules.step()
		guard += 1
	var crossed: Dictionary = world.rules.view("Walker")
	if String(crossed.get("map", "")) != WorldRulesScript.WILD_MAP:
		_fail("the town gate did not move the character to the wild map")
	var crossed_you: Dictionary = crossed.get("you", {})
	if int(crossed_you.get("x", -1)) != 11 or int(crossed_you.get("y", -1)) != 0:
		_fail("the gate arrival tile is wrong: " + str(crossed_you))
	if String(crossed.get("line", "")) != WorldRulesScript.GATE_OUT_LINE:
		_fail("the gate out line is wrong: " + String(crossed.get("line", "")))
	world._broadcast()
	if a._town.map == null or String(a._town.map.name) != WorldRulesScript.WILD_MAP:
		_fail("the client view did not load the wild map from the server view")
	if not a._town_line.text.contains(WorldRulesScript.GATE_OUT_LINE):
		_fail("the client town line did not show the gate line: " + a._town_line.text)
	if not a._town.service_marker_tiles().is_empty():
		_fail("the client drew town service markers on the wild map")
	var inner := Vector2i(13, 17)
	var walk_in: Dictionary = world.receive(
		"Walker", {"action": "walk", "payload": {"to": {"x": inner.x, "y": inner.y}}, "seq": 0}
	)
	if not bool(walk_in.get("changed", false)):
		_fail("the server refused the walk into the wild area: " + str(walk_in.get("ignored", "")))
	guard = 0
	while not (world.rules.players["Walker"].get("path", []) as Array).is_empty() and guard < 250:
		world.rules.step()
		guard += 1
	var inside: Dictionary = world.rules.view("Walker")
	var inside_you: Dictionary = inside.get("you", {})
	if String(inside.get("map", "")) != WorldRulesScript.WILD_MAP or int(inside_you.get("x", -1)) != inner.x or int(inside_you.get("y", -1)) != inner.y:
		_fail("the character did not stop on the inner wild tile: " + str(inside.get("map", "")) + " " + str(inside_you))
	world._broadcast()
	if a._town.you != inner:
		_fail("the client wild view did not take the inner tile: " + str(a._town.you))
	# Logout saves the map beside the tile. The saved field name is map.
	a.send("logout", {})
	var saved: Dictionary = world.store.load_character(id)
	if String(saved.get("map", "")) != WorldRulesScript.WILD_MAP:
		_fail("the saved character did not keep map wild: " + str(saved.get("map", "")))
	if int(saved.get("x", -1)) != inner.x or int(saved.get("y", -1)) != inner.y:
		_fail("the saved character did not keep the wild tile: " + str(saved.get("x", -1)) + "," + str(saved.get("y", -1)))
	# A reconnect in the same world comes back to the same map and tile.
	a.send("login", {"email": "gate@example.com", "password": "correct horse"})
	if not bool(a.login_result.get("ok", false)):
		_fail("the login after leaving the wild failed: " + String(a.login_result.get("line", "")))
	a.send("enter", {"character": id})
	if not bool(a.login_result.get("ok", false)):
		_fail("the character did not reconnect on the wild map: " + String(a.login_result.get("line", "")))
	if String(a.view.get("map", "")) != WorldRulesScript.WILD_MAP:
		_fail("the reconnect did not restore map wild: " + String(a.view.get("map", "")))
	var re_you: Dictionary = a.view.get("you", {})
	if int(re_you.get("x", -1)) != inner.x or int(re_you.get("y", -1)) != inner.y:
		_fail("the reconnect did not restore the wild tile: " + str(re_you))
	if a._town.map == null or String(a._town.map.name) != WorldRulesScript.WILD_MAP:
		_fail("the client after reconnect did not show the wild map")
	# A full server restart restores the same map and tile from the save.
	world.queue_free()
	await process_frame
	var again = _world(base + "/map_save")
	var b = _client(again, 3)
	again.links["Walker"] = b.receive_view
	b.send("login", {"email": "gate@example.com", "password": "correct horse"})
	if not bool(b.login_result.get("ok", false)):
		_fail("the login after the map save restart failed: " + String(b.login_result.get("line", "")))
	b.send("enter", {"character": id})
	if not bool(b.login_result.get("ok", false)):
		_fail("the character did not come back after the map save restart: " + String(b.login_result.get("line", "")))
		again.queue_free()
		return
	if String(b.view.get("map", "")) != WorldRulesScript.WILD_MAP:
		_fail("the restart did not restore map wild: " + String(b.view.get("map", "")))
	var restart_you: Dictionary = b.view.get("you", {})
	if int(restart_you.get("x", -1)) != inner.x or int(restart_you.get("y", -1)) != inner.y:
		_fail("the restart did not restore the wild tile: " + str(restart_you))
	if b._town.map == null or String(b._town.map.name) != WorldRulesScript.WILD_MAP:
		_fail("the client after restart did not show the wild map")
	if not b._town.service_marker_tiles().is_empty() or not b._town.service_hint().is_empty():
		_fail("the restarted wild view showed town service markers or hints")
	if again.rules.ground.count_at(inner, "item-might") != 0:
		_fail("a wild tile held a town ground pile after restart")
	again.queue_free()


func _test_wild_creatures_restart_and_saved_character() -> void:
	var path := base + "/creature_save"
	var world = _world(path)
	world.now_override = 5000.0
	var a = _sign_in(world, 1, "hunter@example.com", "correct horse", "Hunter")
	world.links["Hunter"] = a.receive_view
	var id := String(world.rules.players.get("Hunter", {}).get("character", ""))
	if id.is_empty() or world.rules.creatures == null or (world.rules.creatures.creatures as Array).size() != 6:
		_fail("the wild creature restart test did not get a character and six creatures")
		a.queue_free()
		world.queue_free()
		return
	var role := String(world.rules.players["Hunter"].get("role", ""))
	var first: Dictionary = world.rules.creatures.creatures[0]
	var spawn := Vector2i(int(first.get("x", 0)), int(first.get("y", 0)))
	var wild_map = world.rules._map_of(WorldRulesScript.WILD_MAP)
	var spot := Vector2i(-1, -1)
	for step: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var tile := spawn + step
		if wild_map != null and wild_map.walkable(tile.x, tile.y) and tile != wild_map.gate:
			spot = tile
			break
	if spot.x < 0:
		_fail("the wild creature restart test found no tile next to the spawn")
		a.queue_free()
		world.queue_free()
		return
	world.rules.players["Hunter"]["map"] = WorldRulesScript.WILD_MAP
	world.rules.players["Hunter"]["x"] = spot.x
	world.rules.players["Hunter"]["y"] = spot.y
	world.rules.players["Hunter"]["path"] = []
	world.rules.fixed_fight_seed = 7
	var started: Dictionary = world.rules.handle("Hunter", "fight_creature", {}, 0)
	if String(started.get("ignored", "")) != "" or String(world.rules.players["Hunter"].get("fight_id", "")) == "":
		_fail("the restart test could not start a wild creature fight: " + str(started.get("ignored", "")))
	else:
		var guard := 0
		while guard < 40:
			guard += 1
			var now: Dictionary = world.rules.view("Hunter").get("fight", {})
			if now.is_empty() or bool(now.get("finished", false)):
				break
			var tell := String(now.get("tells", {}).get("right", ""))
			if tell.is_empty():
				_fail("the restart test saw no creature tell before its pick")
				break
			var pick := "table:m1"
			if tell.contains("gives ground"):
				pick = "table:m2"
			elif tell.contains("presses"):
				pick = "table:m3"
			var played: Dictionary = world.rules.handle("Hunter", "fight_move", {"id": pick}, 0)
			if String(played.get("ignored", "")) != "":
				_fail("the restart test creature round was refused: " + str(played.get("ignored", "")))
				break
		var done: Dictionary = world.rules.view("Hunter").get("fight", {})
		if (
			not bool(done.get("finished", false))
			or String(done.get("result", {}).get("winner", "")) != "left"
		):
			_fail("the restart test creature fight did not end in a win: " + str(done.get("result", {})))
		else:
			if (world.rules.view("Hunter").get("creatures", []) as Array).size() != 5:
				_fail("the restart test did not defeat one creature")
			if world.rules.ground.count_at(spawn, "item-might", WorldRulesScript.WILD_MAP) != 1:
				_fail("the restart test win did not leave a drop")
		world.rules.handle("Hunter", "fight_close", {}, 0)
	a.send("logout", {})
	var saved: Dictionary = world.store.load_character(id)
	if String(saved.get("map", "")) != WorldRulesScript.WILD_MAP:
		_fail("the creature test character did not save on wild: " + str(saved.get("map", "")))
	if int(saved.get("x", -1)) != spot.x or int(saved.get("y", -1)) != spot.y:
		_fail("the creature test character did not save its wild tile: " + str(saved.get("x", -1)) + "," + str(saved.get("y", -1)))
	var saved_holder: Dictionary = saved.get("party", {}).get("characters", {}).get(role, {})
	var saved_skills := ProgressScript.skills_of(saved_holder, ProgressScript.load_config())
	var earned := 0
	for sid: Variant in saved_skills:
		earned += int(saved_skills[sid].get("level", 0)) * 1000 + int(saved_skills[sid].get("experience", 0))
	if earned <= 0:
		_fail("the creature win skill gain was not saved with the character: " + str(saved_skills))
	world.queue_free()
	await process_frame
	var again = _world(path)
	var b = _client(again, 2)
	again.links["Hunter"] = b.receive_view
	b.send("login", {"email": "hunter@example.com", "password": "correct horse"})
	if not bool(b.login_result.get("ok", false)):
		_fail("the login after the creature restart failed: " + String(b.login_result.get("line", "")))
	b.send("enter", {"character": id})
	if not bool(b.login_result.get("ok", false)):
		_fail("the character did not come back after the creature restart: " + String(b.login_result.get("line", "")))
	else:
		if String(b.view.get("map", "")) != WorldRulesScript.WILD_MAP:
			_fail("the restart did not keep the character on wild: " + String(b.view.get("map", "")))
		var you: Dictionary = b.view.get("you", {})
		if int(you.get("x", -1)) != spot.x or int(you.get("y", -1)) != spot.y:
			_fail("the restart did not keep the character tile: " + str(you))
		var loaded_holder: Dictionary = b.view.get("party", {}).get("characters", {}).get(role, {})
		var loaded_skills := ProgressScript.skills_of(loaded_holder, ProgressScript.load_config())
		if JSON.stringify(loaded_skills) != JSON.stringify(saved_skills):
			_fail("the restart did not keep the saved creature skill gain: " + str(loaded_skills))
		if b._town.map == null or String(b._town.map.name) != WorldRulesScript.WILD_MAP:
			_fail("the client after the creature restart did not show wild")
		if b._town.creatures.size() != 6:
			_fail("the client after the creature restart did not show six restored creatures: " + str(b._town.creatures.size()))
		var restored: Array = b.view.get("creatures", [])
		if restored.size() != 6:
			_fail("the view after the creature restart did not list six creatures: " + str(restored.size()))
		var seen := {}
		for raw: Variant in restored:
			var entry: Dictionary = raw
			seen[Vector2i(int(entry.get("x", -1)), int(entry.get("y", -1)))] = int(entry.get("health", 0)) == int(entry.get("health_max", 0)) and int(entry.get("health", 0)) > 0
		if seen.size() != 6 or not bool(seen.get(spawn, false)):
			_fail("the restarted creatures are not restored at their spawn tiles with full health: " + str(seen))
		again.rules.fixed_fight_seed = 7
		var again_start: Dictionary = again.rules.handle("Hunter", "fight_creature", {}, 0)
		if String(again_start.get("ignored", "")) != "":
			_fail("the restored creature could not be fought after restart: " + str(again_start.get("ignored", "")))
		again.rules.handle("Hunter", "fight_leave", {}, 0)
	again.queue_free()


func _test_discoveries_survive_relog_and_restart() -> void:
	var path := base + "/discoveries"
	var world = _world(path)
	world.now_override = 6000.0
	var a = _sign_in(world, 1, "finder@example.com", "correct horse", "Finder")
	world.links["Finder"] = a.receive_view
	var id := String(world.rules.players.get("Finder", {}).get("character", ""))
	if id.is_empty() or world.rules.creatures == null:
		_fail("the discoveries restart test did not get a character and creatures")
		a.queue_free()
		world.queue_free()
		return
	var role := String(world.rules.players["Finder"].get("role", ""))
	var first: Dictionary = world.rules.creatures.creatures[0]
	var spawn := Vector2i(int(first.get("x", 0)), int(first.get("y", 0)))
	var kind_id := String(first.get("kind", ""))
	var wild_map = world.rules._map_of(WorldRulesScript.WILD_MAP)
	var spot := Vector2i(-1, -1)
	for step: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var tile := spawn + step
		if wild_map != null and wild_map.walkable(tile.x, tile.y) and tile != wild_map.gate:
			spot = tile
			break
	if spot.x < 0:
		_fail("the discoveries restart test found no tile next to the spawn")
		a.queue_free()
		world.queue_free()
		return
	world.rules.players["Finder"]["map"] = WorldRulesScript.WILD_MAP
	world.rules.players["Finder"]["x"] = spot.x
	world.rules.players["Finder"]["y"] = spot.y
	world.rules.players["Finder"]["path"] = []
	world.rules.fixed_fight_seed = 7
	var started: Dictionary = world.rules.handle("Finder", "fight_creature", {}, 0)
	if String(started.get("ignored", "")) != "" or String(world.rules.players["Finder"].get("fight_id", "")) == "":
		_fail("the discoveries restart test could not start a creature fight: " + str(started.get("ignored", "")))
		a.queue_free()
		world.queue_free()
		return
	var guard := 0
	while guard < 40:
		guard += 1
		var now: Dictionary = world.rules.view("Finder").get("fight", {})
		if now.is_empty() or bool(now.get("finished", false)):
			break
		var tell := String(now.get("tells", {}).get("right", ""))
		var pick := "table:m1"
		if tell.contains("gives ground"):
			pick = "table:m2"
		elif tell.contains("presses"):
			pick = "table:m3"
		var played: Dictionary = world.rules.handle("Finder", "fight_move", {"id": pick}, 0)
		if String(played.get("ignored", "")) != "":
			_fail("the discoveries restart test creature round was refused: " + str(played.get("ignored", "")))
			break
	var done: Dictionary = world.rules.view("Finder").get("fight", {})
	if not bool(done.get("finished", false)) or String(done.get("result", {}).get("winner", "")) != "left":
		_fail("the discoveries restart test creature fight did not end in a win: " + str(done.get("result", {})))
		a.queue_free()
		world.queue_free()
		return
	world.rules.handle("Finder", "fight_close", {}, 0)
	var holder: Dictionary = world.rules.party.get("characters", {}).get(role, {})
	var live_state := DiscoveriesScript.state_of(holder)
	if not bool(live_state.get(kind_id, {}).get("seen", false)) or not bool(live_state.get(kind_id, {}).get("beaten", false)):
		_fail("the account discoveries test did not record seen and beaten: " + str(live_state))
	var live_reward := DiscoveriesScript.rewarded_total(holder)
	if live_reward <= 0:
		_fail("the account discoveries test got no reward: " + str(live_state))
	a.last_refusal = ""
	a.submit_command("discoveries")
	if a.last_refusal != "":
		_fail("the client discoveries command was refused: " + a.last_refusal)
	var client_facts: Dictionary = a.view.get("discoveries", {})
	if (client_facts.get("rows", []) as Array).size() != 1 or not String(client_facts.get("text", "")).contains("met and beaten"):
		_fail("the client discoveries view has no discovered line: " + str(client_facts))
	var before_text := String(client_facts.get("text", ""))
	# A second character of the same account keeps its own empty discoveries.
	var b = _client(world, 2)
	b.send("login", {"email": "finder@example.com", "password": "correct horse"})
	b.send("create_character", {"name": "Second"})
	var second_id := _id_of(b, "Second")
	if second_id.is_empty():
		_fail("the second character for the discoveries test was not made")
	else:
		b.send("enter", {"character": second_id})
		if not bool(b.login_result.get("ok", false)):
			_fail("the second character did not enter: " + String(b.login_result.get("line", "")))
		else:
			b.last_refusal = ""
			b.submit_command("discoveries")
			var second_facts: Dictionary = b.view.get("discoveries", {})
			if (second_facts.get("rows", []) as Array).size() != 0:
				_fail("a second character saw the first character's discoveries: " + str(second_facts))
			if String(second_facts.get("text", "")) == before_text:
				_fail("two characters of one account received the same discoveries view")
			var second_role := String(world.rules.players.get("Second", {}).get("role", ""))
			var second_char: Dictionary = world.rules.party.get("characters", {}).get(second_role, {})
			if DiscoveriesScript.rewarded_total(second_char) != 0:
				_fail("the second character got discovery rewards from the first")
	b.send("logout", {})
	b.queue_free()
	# Relog the first character in the same world keeps its discoveries.
	a.send("logout", {})
	var saved: Dictionary = world.store.load_character(id)
	var saved_holder: Dictionary = saved.get("party", {}).get("characters", {}).get(role, {})
	var saved_state := DiscoveriesScript.state_of(saved_holder)
	if JSON.stringify(saved_state) != JSON.stringify(live_state):
		_fail("the discoveries were not saved with the character: " + str(saved_state))
	if int(saved_state.get(kind_id, {}).get("reward", 0)) != live_reward:
		_fail("the saved discovery reward does not match the live reward: " + str(saved_state))
	a.send("login", {"email": "finder@example.com", "password": "correct horse"})
	a.send("enter", {"character": id})
	if not bool(a.login_result.get("ok", false)):
		_fail("the login after working discoveries failed: " + String(a.login_result.get("line", "")))
	else:
		a.last_refusal = ""
		a.submit_command("discoveries")
		var relog_facts: Dictionary = a.view.get("discoveries", {})
		if String(relog_facts.get("text", "")) != before_text:
			_fail("the discoveries text changed after relog: " + str(relog_facts))
	world.queue_free()
	await process_frame
	# A full server restart keeps the saved character discoveries.
	var again = _world(path)
	again.now_override = 6005.0
	var c = _client(again, 3)
	again.links["Finder"] = c.receive_view
	c.send("login", {"email": "finder@example.com", "password": "correct horse"})
	c.send("enter", {"character": id})
	if not bool(c.login_result.get("ok", false)):
		_fail("the character did not come back after the discoveries restart: " + String(c.login_result.get("line", "")))
	else:
		c.last_refusal = ""
		c.submit_command("discoveries")
		if c.last_refusal != "":
			_fail("the discoveries command after restart was refused: " + c.last_refusal)
		var restarted_facts: Dictionary = c.view.get("discoveries", {})
		if String(restarted_facts.get("text", "")) != before_text:
			_fail("the discoveries view changed after restart: " + str(restarted_facts))
		if (restarted_facts.get("rows", []) as Array).size() != 1:
			_fail("the discoveries view lost its discovered kind after restart: " + str(restarted_facts))
	again.queue_free()


func _test_shop_wallet_items_and_stock_relog_restart() -> void:
	var path := base + "/shop"
	var world = _world(path)
	world.now_override = 7000.0
	var a = _sign_in(world, 1, "shopper@example.com", "correct horse", "Shopper")
	world.links["Shopper"] = a.receive_view
	var id := String(world.rules.players.get("Shopper", {}).get("character", ""))
	if id.is_empty() or world.rules.shop == null:
		_fail("the shop restart test did not get a character and shop")
		a.queue_free()
		world.queue_free()
		return
	var cfg: Dictionary = world.rules.shop_config
	var start_wallet := WorldShopScript.starting_wallet(cfg)
	var buy_item := "item-might"
	var buy_price := WorldShopScript.buy_price(cfg, buy_item)
	var sell_price := WorldShopScript.sell_price(cfg, buy_item)
	if start_wallet < buy_price:
		_fail("the shop placeholder starting wallet is lower than the buy price")
	world.rules.players["Shopper"]["x"] = WorldLifeScript.SHOP_TILE.x
	world.rules.players["Shopper"]["y"] = WorldLifeScript.SHOP_TILE.y
	world.rules.players["Shopper"]["path"] = []
	var stock_at_start := WorldLifeScript.START_STOCK
	var stock_before: int = world.rules.life.shop_stock
	if stock_before != stock_at_start:
		_fail("the shop stock did not start at the world life start stock: " + str(stock_before))
	a.last_refusal = ""
	a.submit_command("shop")
	if a.last_refusal != "":
		_fail("the client shop command was refused: " + a.last_refusal)
	var shop_view: Dictionary = a.view.get("shop", {})
	var shop_line := String(a.view.get("line", ""))
	if int(a.view.get("wallet", -1)) != start_wallet or int(shop_view.get("wallet", -1)) != start_wallet:
		_fail("the shop client view does not hold the starting wallet: " + str(a.view.get("wallet", null)))
	if (
		shop_line != String(shop_view.get("text", ""))
		or shop_line.find("Shop stock: " + str(stock_before)) < 0
		or shop_line.find("Wallet: " + str(start_wallet)) < 0
	):
		_fail("the shop command line does not match the shop view: " + shop_line)
	a.last_refusal = ""
	a.submit_command("buy " + buy_item)
	if a.last_refusal != "":
		_fail("the client shop buy was refused: " + a.last_refusal)
	var after_buy_wallet := start_wallet - buy_price
	if world.rules.shop.wallet_of("Shopper") != after_buy_wallet:
		_fail("the shop buy did not take the buy price: " + str(world.rules.shop.wallet_of("Shopper")))
	if world.rules.trade.count_item("Shopper", buy_item) != 1:
		_fail("the shop buy did not add the held item: " + str(world.rules.trade.inventory_of("Shopper")))
	var stock_after_buy := stock_before - 1
	if world.rules.life.shop_stock != stock_after_buy:
		_fail("the shop buy did not lower the stock: " + str(world.rules.life.shop_stock))
	if (
		int(a.view.get("wallet", -1)) != after_buy_wallet
		or int(a.view.get("shop", {}).get("stock", -1)) != stock_after_buy
	):
		_fail("the client view did not show the new wallet and stock")
	if a.own_inventory != [buy_item]:
		_fail("the client did not show the bought item in held items: " + str(a.own_inventory))
	if a._shop_line.text.is_empty():
		_fail("the client shop line stayed empty after a buy")
	elif not a._shop_line.text.contains("Wallet: " + str(after_buy_wallet) + " "):
		_fail("the client shop line did not show the player's own wallet: " + a._shop_line.text)
	elif not a._shop_line.text.contains("Shop stock: " + str(stock_after_buy) + " of "):
		_fail("the client shop line did not show the current shop stock: " + a._shop_line.text)
	var grant_path: String = world.store.root.path_join(StoreScript.GRANT_NAME)
	var grant_text := (
		FileAccess.get_file_as_string(grant_path) if FileAccess.file_exists(grant_path) else ""
	)
	if (
		grant_text.find("grant Shopper:") < 0
		or grant_text.find("wallet " + str(start_wallet) + " to " + str(after_buy_wallet)) < 0
		or grant_text.find("reason: shop") < 0
	):
		_fail("the shop wallet change has no plain grant line: " + grant_text)
	var saved: Dictionary = world.store.load_character(id)
	if int(saved.get("wallet", -1)) != after_buy_wallet:
		_fail("the wallet was not saved with the character: " + str(saved.get("wallet", null)))
	if saved.get("inventory", []) != [buy_item]:
		_fail("the bought held item was not saved with the character: " + str(saved.get("inventory", [])))
	var other = _sign_in(world, 2, "other@example.com", "correct horse", "Other")
	world.rules.players["Other"]["x"] = WorldLifeScript.SHOP_TILE.x + 1
	world.rules.players["Other"]["y"] = WorldLifeScript.SHOP_TILE.y
	var other_view: Dictionary = world.rules.view("Other")
	if (
		int(other_view.get("wallet", -1)) != start_wallet
		or int(other_view.get("shop", {}).get("wallet", -1)) != start_wallet
	):
		_fail("another player's view did not hold that player's own wallet: " + str(other_view.get("wallet", null)))
	if other._shop_line.text.find("Wallet: " + str(after_buy_wallet) + " ") >= 0:
		_fail("another player's client showed the shopper's wallet: " + other._shop_line.text)
	if other._shop_line.text.find("Wallet: " + str(start_wallet) + " ") < 0:
		_fail("another player's client did not show that player's own wallet: " + other._shop_line.text)
	var other_json := JSON.stringify(other_view)
	if other_json.find("\"wallet\":" + str(after_buy_wallet)) >= 0:
		_fail("another player's view carried Shopper's wallet value")
	if other_json.find("you buy " + buy_item) >= 0:
		_fail("another player's view carried Shopper's shop text")
	other.queue_free()
	a.send("logout", {})
	a.send("login", {"email": "shopper@example.com", "password": "correct horse"})
	if not bool(a.login_result.get("ok", false)):
		_fail("the login after shop logout failed")
	a.send("enter", {"character": id})
	if not bool(a.login_result.get("ok", false)):
		_fail("the character did not re-enter after shop logout: " + String(a.login_result.get("line", "")))
	else:
		if world.rules.shop.wallet_of("Shopper") != after_buy_wallet:
			_fail("the wallet changed across relog: " + str(world.rules.shop.wallet_of("Shopper")))
		if world.rules.trade.inventory_of("Shopper") != [buy_item]:
			_fail("held items changed across relog: " + str(world.rules.trade.inventory_of("Shopper")))
		if world.rules.life.shop_stock != stock_after_buy:
			_fail("the world shop stock changed across relog: " + str(world.rules.life.shop_stock))
		a.last_refusal = ""
		a.submit_command("shop")
		if a.last_refusal != "" or int(a.view.get("wallet", -1)) != after_buy_wallet:
			_fail("the shop command after relog did not show the saved wallet: " + a.last_refusal)
	world.queue_free()
	await process_frame
	var again = _world(path)
	again.now_override = 7005.0
	var b = _client(again, 3)
	again.links["Shopper"] = b.receive_view
	b.send("login", {"email": "shopper@example.com", "password": "correct horse"})
	b.send("enter", {"character": id})
	if not bool(b.login_result.get("ok", false)):
		_fail("the character did not come back after the shop restart: " + String(b.login_result.get("line", "")))
		again.queue_free()
		return
	if again.rules.shop.wallet_of("Shopper") != after_buy_wallet:
		_fail("the wallet did not load after the shop restart: " + str(again.rules.shop.wallet_of("Shopper")))
	if again.rules.trade.inventory_of("Shopper") != [buy_item]:
		_fail("held items did not load after the shop restart: " + str(again.rules.trade.inventory_of("Shopper")))
	if again.rules.life.shop_stock != stock_after_buy:
		_fail("the saved shop stock did not load after restart: " + str(again.rules.life.shop_stock))
	b.last_refusal = ""
	b.submit_command("sell " + buy_item)
	if b.last_refusal != "":
		_fail("the client shop sell after restart was refused: " + b.last_refusal)
	if again.rules.shop.wallet_of("Shopper") != after_buy_wallet + sell_price:
		_fail("the sell after restart did not pay the sell price: " + str(again.rules.shop.wallet_of("Shopper")))
	if again.rules.trade.count_item("Shopper", buy_item) != 0:
		_fail("the sell after restart did not take the held item")
	var expected_stock := mini(WorldLifeScript.SHOP_MAX, stock_after_buy + 1)
	if again.rules.life.shop_stock != expected_stock:
		_fail("the sell after restart did not raise shop stock up to the cap: " + str(again.rules.life.shop_stock))
	var final_saved: Dictionary = again.store.load_character(id)
	if int(final_saved.get("wallet", -1)) != after_buy_wallet + sell_price:
		_fail("the wallet after the restart sell was not saved: " + str(final_saved.get("wallet", null)))
	if not (final_saved.get("inventory", []) as Array).is_empty():
		_fail("the sold item stayed in the saved inventory: " + str(final_saved.get("inventory", [])))
	var restart_grant := FileAccess.get_file_as_string(again.store.root.path_join(StoreScript.GRANT_NAME))
	if (
		restart_grant.find("reason: shop") < 0
		or restart_grant.find(
			"wallet "
			+ str(after_buy_wallet)
			+ " to "
			+ str(after_buy_wallet + sell_price)
		)
		< 0
	):
		_fail("the shop sell after restart wrote no plain wallet grant line: " + restart_grant)
	again.queue_free()


func _test_shop_hardening_ledger_relog_restart() -> void:
	var path := base + "/shop_harden"
	var world = _world(path)
	world.now_override = 7100.0
	var a = _sign_in(world, 1, "hard@example.com", "correct horse", "Hard")
	world.links["Hard"] = a.receive_view
	var id := String(world.rules.players.get("Hard", {}).get("character", ""))
	if id.is_empty() or world.rules.shop == null:
		_fail("the shop hardening test did not get a character and shop")
		a.queue_free()
		world.queue_free()
		return
	var cfg: Dictionary = world.rules.shop_config
	var start_wallet := WorldShopScript.starting_wallet(cfg)
	var item1 := "item-might"
	var item2 := "item-wits"
	var price1 := WorldShopScript.buy_price(cfg, item1)
	var price2 := WorldShopScript.buy_price(cfg, item2)
	var sell2 := WorldShopScript.sell_price(cfg, item2)
	if start_wallet < price1 + price2:
		_fail("the placeholder starting wallet is too low for the hardening ledger test")
	world.rules.players["Hard"]["x"] = WorldLifeScript.SHOP_TILE.x
	world.rules.players["Hard"]["y"] = WorldLifeScript.SHOP_TILE.y
	world.rules.players["Hard"]["path"] = []
	var wallet := start_wallet
	var stock: int = world.rules.life.shop_stock
	if stock != WorldLifeScript.START_STOCK:
		_fail("the hardening ledger did not start at START_STOCK: " + str(stock))
	a.last_refusal = ""
	a.submit_command("buy " + item1)
	if a.last_refusal != "":
		_fail("the first hardening buy was refused: " + a.last_refusal)
	wallet -= price1
	stock -= 1
	if (
		world.rules.shop.wallet_of("Hard") != wallet
		or world.rules.life.shop_stock != stock
		or world.rules.trade.inventory_of("Hard") != [item1]
	):
		_fail("the first hardening buy left a wrong wallet, stock or held items")
	a.last_refusal = ""
	a.submit_command("buy " + item2)
	if a.last_refusal != "":
		_fail("the second hardening buy was refused: " + a.last_refusal)
	wallet -= price2
	stock -= 1
	if (
		world.rules.shop.wallet_of("Hard") != wallet
		or world.rules.life.shop_stock != stock
		or world.rules.trade.inventory_of("Hard") != [item1, item2]
	):
		_fail("the second hardening buy left a wrong wallet, stock or held items")
	if wallet < 0 or stock < 0:
		_fail("the hardening buys left a negative wallet or stock")
	var saved: Dictionary = world.store.load_character(id)
	if int(saved.get("wallet", -1)) != wallet or saved.get("inventory", []) != [item1, item2]:
		_fail("the hardening buys were not saved with the character: " + str(saved))
	var grant_path: String = world.store.root.path_join(StoreScript.GRANT_NAME)
	var grant_before := (
		FileAccess.get_file_as_string(grant_path) if FileAccess.file_exists(grant_path) else ""
	)
	if grant_before.find("reason: shop") < 0:
		_fail("the hardening buys wrote no plain shop grant line: " + grant_before)
	if stock != 0:
		var before_refusal := JSON.stringify(
			{"wallet": world.rules.shop.wallet_of("Hard"), "inventory": world.rules.trade.inventory_of("Hard"), "stock": world.rules.life.shop_stock}
		)
		a.last_refusal = ""
		a.submit_command("buy item-rest")
		if a.last_refusal != WorldShopScript.NO_STOCK_LINE:
			_fail("buying from empty stock was not refused with shop has none in stock: " + a.last_refusal)
		var after_refusal := JSON.stringify(
			{"wallet": world.rules.shop.wallet_of("Hard"), "inventory": world.rules.trade.inventory_of("Hard"), "stock": world.rules.life.shop_stock}
		)
		if after_refusal != before_refusal:
			_fail("the empty stock refusal changed wallet, held items or stock")
		var grant_after := (
			FileAccess.get_file_as_string(grant_path) if FileAccess.file_exists(grant_path) else ""
		)
		if grant_after != grant_before:
			_fail("the empty stock refusal wrote a grant log line")
	var before_sell_refusal := JSON.stringify(
		{"wallet": world.rules.shop.wallet_of("Hard"), "inventory": world.rules.trade.inventory_of("Hard"), "stock": world.rules.life.shop_stock}
	)
	a.last_refusal = ""
	a.submit_command("sell item-rest")
	if a.last_refusal != WorldShopScript.NO_ITEM_LINE:
		_fail("selling an item not carried was refused with a wrong line: " + a.last_refusal)
	var after_sell_refusal := JSON.stringify(
		{"wallet": world.rules.shop.wallet_of("Hard"), "inventory": world.rules.trade.inventory_of("Hard"), "stock": world.rules.life.shop_stock}
	)
	if after_sell_refusal != before_sell_refusal:
		_fail("the not-carried sell refusal changed wallet, held items or stock")
	var grant_after_sell := (
		FileAccess.get_file_as_string(grant_path) if FileAccess.file_exists(grant_path) else ""
	)
	if grant_after_sell != grant_before:
		_fail("the not-carried sell refusal wrote a grant log line")
	a.send("logout", {})
	a.send("login", {"email": "hard@example.com", "password": "correct horse"})
	if not bool(a.login_result.get("ok", false)):
		_fail("the hardening login after logout failed")
	a.send("enter", {"character": id})
	if not bool(a.login_result.get("ok", false)):
		_fail("the hardening character did not re-enter: " + String(a.login_result.get("line", "")))
	else:
		if world.rules.shop.wallet_of("Hard") != wallet:
			_fail("the wallet changed across relog: " + str(world.rules.shop.wallet_of("Hard")))
		if world.rules.trade.inventory_of("Hard") != [item1, item2]:
			_fail("the held items changed across relog: " + str(world.rules.trade.inventory_of("Hard")))
		if world.rules.life.shop_stock != stock:
			_fail("the shop stock changed across relog: " + str(world.rules.life.shop_stock))
	world.queue_free()
	await process_frame
	var again = _world(path)
	again.now_override = 7105.0
	var b = _client(again, 2)
	again.links["Hard"] = b.receive_view
	b.send("login", {"email": "hard@example.com", "password": "correct horse"})
	b.send("enter", {"character": id})
	if not bool(b.login_result.get("ok", false)):
		_fail("the hardening character did not come back: " + String(b.login_result.get("line", "")))
		again.queue_free()
		return
	if again.rules.shop.wallet_of("Hard") != wallet:
		_fail("the wallet did not load after restart: " + str(again.rules.shop.wallet_of("Hard")))
	if again.rules.trade.inventory_of("Hard") != [item1, item2]:
		_fail("the held items did not load after restart: " + str(again.rules.trade.inventory_of("Hard")))
	if again.rules.life.shop_stock != stock:
		_fail("the saved shop stock did not load after restart: " + str(again.rules.life.shop_stock))
	b.last_refusal = ""
	b.submit_command("sell " + item2)
	if b.last_refusal != "":
		_fail("the hardening sell after restart was refused: " + b.last_refusal)
	var after_sell_wallet := wallet + sell2
	var after_sell_stock := mini(WorldLifeScript.SHOP_MAX, stock + 1)
	if again.rules.shop.wallet_of("Hard") != after_sell_wallet:
		_fail("the hardening sell after restart paid a wrong amount: " + str(again.rules.shop.wallet_of("Hard")))
	if again.rules.trade.inventory_of("Hard") != [item1]:
		_fail("the hardening sell after restart left wrong held items: " + str(again.rules.trade.inventory_of("Hard")))
	if again.rules.life.shop_stock != after_sell_stock:
		_fail("the hardening sell after restart left wrong stock: " + str(again.rules.life.shop_stock))
	var after_sell_saved: Dictionary = again.store.load_character(id)
	if (
		int(after_sell_saved.get("wallet", -1)) != after_sell_wallet
		or after_sell_saved.get("inventory", []) != [item1]
	):
		_fail("the hardening sell after restart was not saved: " + str(after_sell_saved))
	var restart_grant := FileAccess.get_file_as_string(again.store.root.path_join(StoreScript.GRANT_NAME))
	if (
		restart_grant.find("reason: shop") < 0
		or restart_grant.find("wallet " + str(wallet) + " to " + str(after_sell_wallet)) < 0
	):
		_fail("the hardening sell after restart wrote no plain wallet grant line: " + restart_grant)
	# A negative saved wallet loads at zero, never negative and never as free starting money.
	again.queue_free()
	await process_frame
	var third = _world(path)
	third.now_override = 7110.0
	var corrupt: Dictionary = third.store.load_character(id)
	corrupt["wallet"] = -99
	third.store.save_character(corrupt)
	var c = _client(third, 3)
	third.links["Hard"] = c.receive_view
	c.send("login", {"email": "hard@example.com", "password": "correct horse"})
	c.send("enter", {"character": id})
	if not bool(c.login_result.get("ok", false)):
		_fail("the character did not load with a negative saved wallet: " + String(c.login_result.get("line", "")))
	elif (
		third.rules.shop.wallet_of("Hard") != 0
		or int(c.view.get("wallet", -1)) != 0
		or third.rules.trade.inventory_of("Hard") != [item1]
		or third.rules.life.shop_stock != after_sell_stock
	):
		_fail("a negative saved wallet did not clamp to zero or damaged items or stock")
	third.queue_free()


func _test_shopkeeper_buy_save_reload_and_restart() -> void:
	var path := base + "/shopkeeper_reload"
	var world = _world(path)
	world.now_override = 7200.0
	var a = _sign_in(world, 1, "keeper@example.com", "correct horse", "Keeper")
	world.links["Keeper"] = a.receive_view
	var id := String(world.rules.players.get("Keeper", {}).get("character", ""))
	if id.is_empty() or world.rules.shop == null:
		_fail("the shopkeeper reload test did not get a character and shop")
		a.queue_free()
		world.queue_free()
		return
	var cfg: Dictionary = world.rules.shop_config
	var start_wallet := WorldShopScript.starting_wallet(cfg)
	var item := "item-wits"
	var price := WorldShopScript.buy_price(cfg, item)
	if start_wallet < price * 2:
		_fail("the placeholder starting wallet is too low for a counted buy: " + str(start_wallet))
	world.rules.players["Keeper"]["x"] = WorldLifeScript.SHOP_TILE.x
	world.rules.players["Keeper"]["y"] = WorldLifeScript.SHOP_TILE.y
	world.rules.players["Keeper"]["path"] = []
	var stock_at_start: int = world.rules.life.shop_stock
	a.last_refusal = ""
	a.submit_command("talk shopkeeper")
	if a.last_refusal != "":
		_fail("the shopkeeper talk command was refused: " + a.last_refusal)
	if String(a.view.get("line", "")).find(WorldShopScript.SHOPKEEPER_GREETING) < 0:
		_fail("the shopkeeper talk command showed no greeting: " + String(a.view.get("line", "")))
	if String(a.view.get("line", "")).find(item) < 0:
		_fail("the shopkeeper talk command showed no item list: " + String(a.view.get("line", "")))
	a.last_refusal = ""
	a.submit_command("buy " + item + " 2")
	if a.last_refusal != "":
		_fail("the counted shop buy was refused: " + a.last_refusal)
	var after_buy_wallet := start_wallet - price * 2
	var after_buy_stock := stock_at_start - 2
	if (
		world.rules.shop.wallet_of("Keeper") != after_buy_wallet
		or world.rules.life.shop_stock != after_buy_stock
		or world.rules.trade.inventory_of("Keeper") != [item, item]
	):
		_fail("the counted shop buy left wrong coins, stock or items")
	var saved: Dictionary = world.store.load_character(id)
	if (
		int(saved.get("wallet", -1)) != after_buy_wallet
		or saved.get("inventory", []) != [item, item]
	):
		_fail("the counted shop buy was not saved with the character: " + str(saved))
	var state_path: String = world.store.root.path_join(WorldShopScript.STATE_NAME)
	if not FileAccess.file_exists(state_path):
		_fail("the shop state file was not written after a buy")
	a.send("logout", {})
	a.send("login", {"email": "keeper@example.com", "password": "correct horse"})
	if not bool(a.login_result.get("ok", false)):
		_fail("the login after the counted shop buy failed")
	a.send("enter", {"character": id})
	if not bool(a.login_result.get("ok", false)):
		_fail("the character did not reload after the counted shop buy: " + String(a.login_result.get("line", "")))
	elif (
		world.rules.shop.wallet_of("Keeper") != after_buy_wallet
		or world.rules.life.shop_stock != after_buy_stock
		or world.rules.trade.inventory_of("Keeper") != [item, item]
	):
		_fail("the counted shop buy changed across reload")
	world.queue_free()
	await process_frame
	var again = _world(path)
	again.now_override = 7205.0
	var b = _client(again, 2)
	again.links["Keeper"] = b.receive_view
	b.send("login", {"email": "keeper@example.com", "password": "correct horse"})
	b.send("enter", {"character": id})
	if not bool(b.login_result.get("ok", false)):
		_fail("the character did not come back after the shopkeeper restart: " + String(b.login_result.get("line", "")))
		again.queue_free()
		return
	if (
		again.rules.shop.wallet_of("Keeper") != after_buy_wallet
		or again.rules.life.shop_stock != after_buy_stock
		or again.rules.trade.inventory_of("Keeper") != [item, item]
	):
		_fail("coins, items or shop stock did not survive the restart")
	var keeper_view: Variant = again.rules.view("Keeper").get("shopkeeper", null)
	if typeof(keeper_view) != TYPE_DICTIONARY or (keeper_view as Dictionary).is_empty():
		_fail("the shopkeeper view did not load after restart")
	var before_refusal := JSON.stringify(
		{
			"wallet": again.rules.shop.wallet_of("Keeper"),
			"inventory": again.rules.trade.inventory_of("Keeper"),
			"stock": again.rules.life.shop_stock,
		}
	)
	b.last_refusal = ""
	b.submit_command("buy " + item + " 0")
	if b.last_refusal != WorldShopScript.BAD_COUNT_LINE:
		_fail("a zero count buy gave a wrong refusal: " + b.last_refusal)
	var after_refusal := JSON.stringify(
		{
			"wallet": again.rules.shop.wallet_of("Keeper"),
			"inventory": again.rules.trade.inventory_of("Keeper"),
			"stock": again.rules.life.shop_stock,
		}
	)
	if after_refusal != before_refusal:
		_fail("a zero count refusal changed coins, items or stock")
	again.queue_free()


func _test_shop_restock_announce_server_log_and_nearby() -> void:
	var path := base + "/shop_announce"
	var world = _world(path)
	world.now_override = 9000.0
	var a = _sign_in(world, 1, "announce1@example.com", "correct horse", "Ann")
	world.links["Ann"] = a.receive_view
	var b = _sign_in(world, 2, "announce2@example.com", "correct horse", "Near")
	world.links["Near"] = b.receive_view
	var c = _sign_in(world, 3, "announce3@example.com", "correct horse", "Far")
	world.links["Far"] = c.receive_view
	if world.rules == null or world.rules.shop == null:
		_fail("the shop announcement test did not start")
		a.queue_free()
		b.queue_free()
		c.queue_free()
		world.queue_free()
		return
	world.rules.players["Ann"]["x"] = WorldLifeScript.SHOP_TILE.x
	world.rules.players["Ann"]["y"] = WorldLifeScript.SHOP_TILE.y
	world.rules.players["Near"]["x"] = WorldLifeScript.SHOP_TILE.x + 1
	world.rules.players["Near"]["y"] = WorldLifeScript.SHOP_TILE.y
	world.rules.players["Far"]["x"] = 1
	world.rules.players["Far"]["y"] = 25
	var item := "item-might"
	var row: Dictionary = WorldShopScript.restock_row(world.rules.restock_config, item)
	var seconds := int(row.get("seconds", 0))
	var units := int(row.get("units", 0))
	if seconds <= 0 or units <= 0:
		_fail("the restock announcement test has a bad item row: " + str(row))
		a.queue_free()
		b.queue_free()
		c.queue_free()
		world.queue_free()
		return
	var line := WorldShopScript.restock_line(item, units)
	world.rules.life.shop_stock = 1
	a.speech.clear()
	b.speech.clear()
	c.speech.clear()
	a.submit_command("shop")
	var before_events: int = world.events.size()
	world.now_override = 9000.0 + float(seconds)
	a.submit_command("shop")
	var logged := 0
	for index in range(before_events, world.events.size()):
		if String(world.events[index]) == line:
			logged += 1
	if logged != 1:
		_fail("the restock line was not written once to the server log: " + str(world.events.slice(before_events)))
	var log_path: String = world.store.root.path_join(StoreScript.EVENTS_NAME)
	if not FileAccess.get_file_as_string(log_path).contains(line):
		_fail("the restock line is missing from events.log")
	if a.speech.size() != 1 or String(a.speech[0].get("from", "")) != "world" or String(a.speech[0].get("text", "")) != line:
		_fail("the shop player did not get one world restock line: " + str(a.speech))
	if b.speech.size() != 1 or String(b.speech[0].get("text", "")) != line:
		_fail("the nearby shop player did not get one restock line: " + str(b.speech))
	if not c.speech.is_empty():
		_fail("the far player got the restock line: " + str(c.speech))
	var speech_count: int = a.speech.size()
	world.now_override = 9000.0 + float(seconds)
	a.submit_command("shop")
	if a.speech.size() != speech_count:
		_fail("the restock line repeated without a refill: " + str(a.speech))
	a.queue_free()
	b.queue_free()
	c.queue_free()
	world.queue_free()


func _test_the_client_waits_without_a_clock() -> void:
	var client = ClientScene.instantiate()
	client.address = ""
	root.add_child(client)
	client.receive_view(_plain_view())
	var line: Label = client.get_node("Margin/Rows/Main/TownLine")
	if line.text != "Waiting for the world clock from the server.":
		_fail("a client with no clock did not show the wait line: " + line.text)
	if client._town.has_clock:
		_fail("a client with no clock says it has one")
	if client._town.clock_day != 0 or client._town.clock_minute != 0 or client._town.weather != "":
		_fail("a client with no clock invented a time or weather")
	client.receive_view(_plain_view({"day": 1, "clock": "day 1, 12:00", "weather": "clear"}))
	if client._town.has_clock or line.text != "Waiting for the world clock from the server.":
		_fail("a client with a partial clock did not wait")
	client.receive_view(
		_plain_view({"day": 1, "minute": 400, "clock": "day 1, 6:40", "weather": "rain"})
	)
	if not client._town.has_clock:
		_fail("the client did not take the server clock")
	if line.text.find("day 1, 6:40, rain") < 0:
		_fail("the client does not show the server clock and weather: " + line.text)
	if client._town.clock_minute != 400 or client._town.weather != "rain":
		_fail("the client clock does not match the server state")
	client.queue_free()


func _test_service_hints_in_town_line() -> void:
	var client = ClientScene.instantiate()
	client.address = ""
	root.add_child(client)
	client.link = func(_message: Dictionary) -> void: pass
	var clock := {"day": 1, "minute": 400, "clock": "day 1, 6:40", "weather": "clear"}
	var 	view := _plain_view(clock)
	var cfg: Dictionary = WorldShopScript.load_config()
	var currency := WorldShopScript.currency_name(cfg)
	view["wallet"] = 17
	view["shop"] = {
		"currency": currency,
		"wallet": 17,
		"stock": 3,
		"max_stock": WorldLifeScript.SHOP_MAX,
	}
	view["you"] = {"x": TownViewScript.BANK_TILE.x, "y": TownViewScript.BANK_TILE.y}
	client.receive_view(view)
	var shown: String = client._town_line.text
	if not shown.contains(TownViewScript.BANK_HINT):
		_fail("the bank hint did not show on the bank tile: " + shown)
	if shown.contains("PLACEHOLDER: Click the ground"):
		_fail("the bank hint did not replace the plain walk tip: " + shown)
	view["you"] = {"x": TownViewScript.BANK_TILE.x + 1, "y": TownViewScript.BANK_TILE.y}
	client.receive_view(view)
	if not client._town_line.text.contains(TownViewScript.BANK_HINT):
		_fail("the bank hint did not show within one tile: " + client._town_line.text)
	view["you"] = {"x": TownViewScript.WORK_TILE.x, "y": TownViewScript.WORK_TILE.y}
	client.receive_view(view)
	shown = client._town_line.text
	if not shown.contains(TownViewScript.WORK_HINT) or shown.contains(TownViewScript.BANK_HINT):
		_fail("the work hint did not show on the work spot: " + shown)
	view["you"] = {"x": TownViewScript.WORK_TILE.x - 1, "y": TownViewScript.WORK_TILE.y}
	client.receive_view(view)
	if not client._town_line.text.contains(TownViewScript.WORK_HINT):
		_fail("the work hint did not show within one tile: " + client._town_line.text)
	view["you"] = {"x": TownViewScript.REST_TILE.x, "y": TownViewScript.REST_TILE.y}
	client.receive_view(view)
	shown = client._town_line.text
	if not shown.contains(TownViewScript.REST_HINT):
		_fail("the rest hint did not show on the rest spot: " + shown)
	if shown.contains(TownViewScript.BANK_HINT) or shown.contains(TownViewScript.WORK_HINT):
		_fail("another service hint showed on the rest spot: " + shown)
	view["you"] = {"x": TownViewScript.REST_TILE.x - 1, "y": TownViewScript.REST_TILE.y}
	client.receive_view(view)
	if not client._town_line.text.contains(TownViewScript.REST_HINT):
		_fail("the rest hint did not show within one tile: " + client._town_line.text)
	var expected_shop_line := (
		"Wallet: 17 "
		+ currency
		+ ". Shop stock: 3 of "
		+ str(WorldLifeScript.SHOP_MAX)
		+ "."
	)
	if client._shop_line.text != expected_shop_line or not client._shop_line.visible:
		_fail("the plain shop line did not show the player's own wallet and stock: " + client._shop_line.text)
	view["you"] = {"x": TownViewScript.SHOP_TILE.x, "y": TownViewScript.SHOP_TILE.y}
	client.receive_view(view)
	shown = client._town_line.text
	if not shown.contains(TownViewScript.SHOP_HINT):
		_fail("the shop hint did not show on the shop tile: " + shown)
	if shown.contains(TownViewScript.BANK_HINT):
		_fail("another service hint showed on the shop tile: " + shown)
	view["you"] = {
		"x": TownViewScript.SHOP_TILE.x + TownViewScript.SHOP_HINT_DISTANCE,
		"y": TownViewScript.SHOP_TILE.y,
	}
	client.receive_view(view)
	if not client._town_line.text.contains(TownViewScript.SHOP_HINT):
		_fail("the shop hint did not show at 4 tiles: " + client._town_line.text)
	view["you"] = {
		"x": TownViewScript.SHOP_TILE.x + TownViewScript.SHOP_HINT_DISTANCE + 1,
		"y": TownViewScript.SHOP_TILE.y,
	}
	client.receive_view(view)
	if client._town_line.text.contains(TownViewScript.SHOP_HINT):
		_fail("the shop hint showed at 5 tiles: " + client._town_line.text)
	# Another player's wallet in a stray field never shows in the viewing player's line.
	var other_view := view.duplicate(true)
	other_view["wallet"] = 23
	other_view["shop"]["wallet"] = 23
	other_view["players_at"] = [
		{"name": "Rook", "role": "vanguard", "x": 16, "y": 14, "now": false, "wallet": 17}
	]
	client.receive_view(other_view)
	shown = client._shop_line.text
	if shown.find("Wallet: 23 ") < 0 or shown.find("Wallet: 17 ") >= 0:
		_fail("another player's wallet entered the shop line: " + shown)
	view["you"] = {"x": 16, "y": 14}
	client.receive_view(view)
	shown = client._town_line.text
	if (
		shown.contains(TownViewScript.BANK_HINT)
		or shown.contains(TownViewScript.WORK_HINT)
		or shown.contains(TownViewScript.REST_HINT)
		or shown.contains(TownViewScript.SHOP_HINT)
	):
		_fail("a service hint showed away from every spot: " + shown)
	# A server line always wins and the hint never replaces it.
	view["you"] = {"x": TownViewScript.BANK_TILE.x, "y": TownViewScript.BANK_TILE.y}
	view["line"] = "you drop item-might x2"
	client.receive_view(view)
	shown = client._town_line.text
	if not shown.contains("you drop item-might x2") or shown.contains(TownViewScript.BANK_HINT):
		_fail("the bank hint replaced a server line: " + shown)
	view["line"] = "nothing here to take"
	client.receive_view(view)
	shown = client._town_line.text
	if not shown.contains("nothing here to take") or shown.contains(TownViewScript.BANK_HINT):
		_fail("the bank hint replaced a refusal line: " + shown)
	# An open challenge line wins over the hint.
	view.erase("line")
	view["name"] = "Rook"
	view["challenge"] = {"id": "c1", "from": "Wren", "to": "Rook", "remaining": 18.0}
	client.receive_view(view)
	shown = client._town_line.text
	if not shown.contains("Wren challenges you") or shown.contains(TownViewScript.BANK_HINT):
		_fail("the bank hint replaced a challenge line: " + shown)
	# Chapter text stays chapter text; the town line is hidden on a chapter page.
	var page := _plain_view(clock)
	page["page"] = true
	page["title"] = "Chapter title"
	page["text"] = "Chapter text stays"
	page["you"] = {"x": TownViewScript.BANK_TILE.x, "y": TownViewScript.BANK_TILE.y}
	client.receive_view(page)
	if client._text.text != "Chapter text stays" or client._town_line.visible:
		_fail("the bank hint changed the chapter page: " + client._text.text)
	client.queue_free()


func _test_the_client_never_moves_the_clock() -> void:
	var client = ClientScene.instantiate()
	client.address = ""
	root.add_child(client)
	client.link = func(_message: Dictionary) -> void: pass
	client.receive_view(
		_plain_view({"day": 1, "minute": 400, "clock": "day 1, 6:40", "weather": "rain"})
	)
	var before: String = client._town.clock_line()
	for i in 60:
		client._process(5.0)
	if client._town.clock_line() != before or client._town.clock_minute != 400:
		_fail("the client moved the clock without the server: " + client._town.clock_line())
	if client._town.weather != "rain":
		_fail("the client changed the weather without the server")
	for method: String in [
		"set_time",
		"set_clock",
		"set_hour",
		"set_weather",
		"advance_world",
		"advance_clock",
	]:
		if client.has_method(method):
			_fail("the client has a method that sets the time: " + method)
		if client._town.has_method(method):
			_fail("the town view has a method that sets the time: " + method)
	for path: String in [
		"res://server/client.gd", "res://world/town_view.gd", "res://world/light.gd"
	]:
		var text := FileAccess.get_file_as_string(path)
		if text.find("Time.") >= 0 or text.find("randi") >= 0 or text.find("randf") >= 0:
			_fail("a client file reads its own time or a random number: " + path)
	client.queue_free()
	var world = _world(base + "/client_time")
	world.now_override = 2000.0
	_sign_in(world, 1, "a@example.com", "correct horse", "Rook")
	world.links["Rook"] = func(_view: Dictionary) -> void: pass
	var before_server := JSON.stringify(world.rules.env.state())
	for action: String in ["set_time", "set_clock", "set_weather"]:
		var refused: Dictionary = (
			world
			. receive(
				"Rook",
				{
					"action": action,
					"payload": {"day": 9, "minute": 0, "weather": "clear"},
					"seq": 0,
				}
			)
		)
		if String(refused.get("ignored", "")) != "the server owns the time":
			_fail("the server accepted a client time action: " + action)
	if JSON.stringify(world.rules.env.state()) != before_server:
		_fail("a client time action changed the server clock")
	world.queue_free()


func _test_the_client_never_places_a_townsperson() -> void:
	var client = ClientScene.instantiate()
	client.address = ""
	root.add_child(client)
	client.link = func(_message: Dictionary) -> void: pass
	var clock := {"day": 1, "minute": 400, "clock": "day 1, 6:40", "weather": "clear"}
	client.receive_view(_plain_view(clock))
	if not client._town.townspeople.is_empty():
		_fail("a client with no townspeople data placed one: " + str(client._town.townspeople))
	var one := _plain_view(clock)
	one["townspeople"] = [{"id": "townsperson 1", "x": 9, "y": 10, "activity": "home"}]
	client.receive_view(one)
	if client._town.townspeople.size() != 1:
		_fail("the client did not take the server townsperson")
		client.queue_free()
		return
	var before := JSON.stringify(client._town.townspeople)
	for i in 60:
		client._process(5.0)
	if JSON.stringify(client._town.townspeople) != before:
		_fail("the client moved a townsperson without the server: " + before)
	client.receive_view(_plain_view(clock))
	if not client._town.townspeople.is_empty():
		_fail("the client kept a townsperson after a view with none")
	for method: String in [
		"move_townsperson",
		"set_townsperson",
		"place_townsperson",
		"set_townspeople",
		"advance_townspeople",
	]:
		if client.has_method(method) or client._town.has_method(method):
			_fail("the client has a method that places a townsperson: " + method)
	for path: String in ["res://server/client.gd", "res://world/town_view.gd"]:
		var text := FileAccess.get_file_as_string(path)
		if text.find("WorldPeople") >= 0 or text.find("PathFinder") >= 0:
			_fail("a client file can plan a townsperson path itself: " + path)
		if text.find("townsperson 1") >= 0:
			_fail("a client file names a townsperson itself: " + path)
	client.queue_free()
	var world = _world(base + "/client_people")
	world.now_override = 2000.0
	_sign_in(world, 1, "a@example.com", "correct horse", "Rook")
	world.links["Rook"] = func(_view: Dictionary) -> void: pass
	var before_server := JSON.stringify(world.rules.people.state())
	for action: String in [
		"move_townsperson", "set_townsperson", "place_townsperson", "set_townspeople"
	]:
		var refused: Dictionary = (
			world
			. receive(
				"Rook",
				{
					"action": action,
					"payload": {"id": "townsperson 1", "x": 3, "y": 2, "activity": "working"},
					"seq": 0,
				},
			)
		)
		if String(refused.get("ignored", "")) != "the server moves the townspeople":
			_fail("the server accepted a client townsperson action: " + action)
	if JSON.stringify(world.rules.people.state()) != before_server:
		_fail("a client townsperson action changed the server positions")
	world.queue_free()


func _test_the_client_never_changes_town_life() -> void:
	var client = ClientScene.instantiate()
	client.address = ""
	root.add_child(client)
	client.link = func(_message: Dictionary) -> void: pass
	var clock := {"day": 1, "minute": 600, "clock": "day 1, 10:00", "weather": "clear"}
	client.receive_view(_plain_view(clock))
	if client._town.has_town_life or client._town.market_open:
		_fail("a client with no town life data opened the market")
	var view := _plain_view(clock)
	view["town_life"] = {"market_open": true, "shop_stock": 4, "crowd_size": 2, "people_out": 5}
	client.receive_view(view)
	if not client._town.has_town_life or client._town.shop_stock != 4:
		_fail("the client did not take the server shop stock")
	if client._town.crowd_size != 2 or client._town.people_out != 5:
		_fail("the client did not take the server crowd and night counts")
	var before := (
		JSON
		. stringify(
			[
				client._town.market_open,
				client._town.shop_stock,
				client._town.crowd_size,
				client._town.people_out,
			]
		)
	)
	for i in 60:
		client._process(5.0)
	var after := (
		JSON
		. stringify(
			[
				client._town.market_open,
				client._town.shop_stock,
				client._town.crowd_size,
				client._town.people_out,
			]
		)
	)
	if after != before:
		_fail("the client changed town life without the server: " + after)
	client.receive_view(_plain_view(clock))
	if (
		client._town.has_town_life
		or client._town.market_open
		or client._town.shop_stock != 0
		or client._town.crowd_size != 0
		or client._town.people_out != 0
	):
		_fail("the client kept town life after a view with none")
	for method: String in [
		"open_market",
		"close_market",
		"restock_shop",
		"set_crowd",
		"set_people_out",
		"set_shop_stock",
		"set_market_open",
		"advance_town_life",
	]:
		if client.has_method(method) or client._town.has_method(method):
			_fail("the client has a method that changes town life: " + method)
	for path: String in ["res://server/client.gd", "res://world/town_view.gd"]:
		var text := FileAccess.get_file_as_string(path)
		if (
			text.find("WorldLife") >= 0
			or text.find("RESTOCK_HOURS") >= 0
			or text.find("NIGHT_OUT_IDS") >= 0
		):
			_fail("a client file can set town life itself: " + path)
	client.queue_free()
	var world = _world(base + "/client_life")
	world.now_override = 2000.0
	_sign_in(world, 1, "a@example.com", "correct horse", "Rook")
	world.links["Rook"] = func(_view: Dictionary) -> void: pass
	var before_server := JSON.stringify(world.rules.town_life())
	var cases := [
		["open_market", "the server opens and closes the market"],
		["restock_shop", "the server restocks the shop"],
		["set_crowd", "the server sets the crowd"],
		["set_people_out", "the server sets who is out"],
	]
	for pair: Array in cases:
		var action := String(pair[0])
		var refused: Dictionary = (
			world
			. receive(
				"Rook",
				{
					"action": action,
					"payload":
					{
						"market_open": true,
						"stock": 9,
						"crowd_size": 9,
						"people_out": 5,
					},
					"seq": 0,
				},
			)
		)
		if String(refused.get("ignored", "")) != String(pair[1]):
			_fail("the server accepted a client town life action: " + action)
	if JSON.stringify(world.rules.town_life()) != before_server:
		_fail("a client town life action changed the server state")
	world.queue_free()


func _test_idle_sessions_end() -> void:
	var world = _world(base + "/idle")
	world.now_override = 10000.0
	var a = _sign_in(world, 1, "a@example.com", "correct horse", "Rook")
	var id := String(world.rules.players.get("Rook", {}).get("character", ""))
	var b = _client(world, 2)
	b.send("login", {"email": "a@example.com", "password": "correct horse"})
	world.now_override = 13500.0
	a.send("ping", {})
	world.now_override = 13601.0
	if world._expire_idle_sessions(world.now_override) != 1:
		_fail("the idle check did not skip the active session")
	if not world.sessions.has(1) or a.login_visible():
		_fail("an active session was ended")
	if not bool(b.login_result.get("ended", false)):
		_fail("an idle session was not told it ended")
	world.now_override = 17200.0
	if world._expire_idle_sessions(world.now_override) != 1:
		_fail("the remaining idle session did not end")
	if world.sessions.has(1):
		_fail("an idle session stayed open after the second check")
	if not bool(a.login_result.get("ended", false)):
		_fail("the second idle session was not told it ended")
	if bool(world.rules.players.get("Rook", {}).get("online", true)):
		_fail("an idle session left the character online")
	if not String(world.store.load_character(id).get("session_id", "")).is_empty():
		_fail("an idle session left the claim on the save")
	world.queue_free()


func _remove(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	for folder: String in dir.get_directories():
		_remove(path.path_join(folder))
	for file: String in dir.get_files():
		DirAccess.remove_absolute(path.path_join(file))
	DirAccess.remove_absolute(path)


func _test_trade_coins_preview_log_and_wrong_side() -> void:
	var world = _world(base + "/trade_coins_log")
	world.now_override = 4200.0
	var a = _sign_in(world, 1, "a@example.com", "secret one 123", "Rook")
	var b = _sign_in(world, 2, "b@example.com", "secret two 456", "Wren")
	world.links["Rook"] = a.receive_view
	world.links["Wren"] = b.receive_view
	world.rules.trade.set_inventory("Rook", ["item-might", "item-rest"])
	world.rules.trade.set_inventory("Wren", ["item-wits"])
	world.rules.shop.set_wallet("Rook", 100)
	world.rules.shop.set_wallet("Wren", 50)
	world.events.clear()
	a.submit_command("trade Wren item-might coins 25")
	if String(b.trade.get("id", "")).is_empty():
		_fail("the coin trade offer did not reach the other client")
	if int(b.trade.get("coins_give", 0)) != 25 or int(b.trade.get("coins_want", -1)) != 0:
		_fail("the other client did not see the offered coins: " + str(b.trade))
	if (
		b._trade_label.text.find("weight") < 0
		or b._trade_label.text.find("coins") < 0
		or b._trade_label.text.find("%") < 0
	):
		_fail("the client did not show the weight and coin percents: " + b._trade_label.text)
	b.submit_command("trade change item-wits coins 5")
	if b.trade.get("want", []) != ["item-wits"] or int(b.trade.get("coins_want", 0)) != 5:
		_fail("the client did not see the changed items and coins: " + str(b.trade))
	if a._trade_label.text.find("weight") < 0 or a._trade_label.text.find("coins") < 0:
		_fail("the offerer client did not show the preview: " + a._trade_label.text)
	b.submit_command("trade accept")
	if world.rules.shop.wallet_of("Rook") != 100 or world.rules.shop.wallet_of("Wren") != 50:
		_fail("a client accept moved coins before both confirmed")
	a.submit_command("trade accept")
	if not a.trade.is_empty() or not b.trade.is_empty():
		_fail("the coin trade clients kept a finished trade")
	if world.rules.shop.wallet_of("Rook") != 80 or world.rules.shop.wallet_of("Wren") != 70:
		_fail("the client coin trade moved the wrong wallets")
	if (
		world.rules.trade.inventory_of("Rook") != ["item-rest", "item-wits"]
		or world.rules.trade.inventory_of("Wren") != ["item-might"]
	):
		_fail("the client coin trade moved the wrong items")
	var log_text := "\n".join(PackedStringArray(world.events))
	for needle: String in ["trade completed", "Rook", "Wren", "item-might", "item-wits", "25", "5"]:
		if log_text.find(needle) < 0:
			_fail("the server log is missing " + needle + ": " + log_text)
	for secret: String in ["secret one 123", "secret two 456"]:
		if log_text.find(secret) >= 0:
			_fail("the server log holds a password")
	for raw_session: Variant in world.sessions.values():
		if typeof(raw_session) == TYPE_DICTIONARY:
			var key := String((raw_session as Dictionary).get("session", ""))
			if not key.is_empty() and log_text.find(key) >= 0:
				_fail("the server log holds a session key")
	a.submit_command("trade Wren item-rest coins 5")
	var open_id: String = world.rules.trade.offer_id_for("Rook")
	if open_id.is_empty():
		_fail("the wrong-side trade did not open")
	var wrong: Dictionary = world.request(
		2,
		{
			"action": "trade_accept",
			"payload": {"accept": true, "side": "from"},
			"seq": int(world.rules.players["Wren"].get("seq", 0)) + 1,
		}
	)
	if String(wrong.get("ignored", "")) != WorldTradeScript.WRONG_SIDE_LINE:
		_fail("the wrong-side client confirm was not refused: " + str(wrong.get("ignored", "")))
	if not world.rules.trade.offers.is_empty():
		_fail("the wrong-side confirm left the trade open")
	if world.rules.shop.wallet_of("Rook") != 80 or world.rules.shop.wallet_of("Wren") != 70:
		_fail("the wrong-side confirm moved coins")
	if (
		world.rules.trade.inventory_of("Rook") != ["item-rest", "item-wits"]
		or world.rules.trade.inventory_of("Wren") != ["item-might"]
	):
		_fail("the wrong-side confirm moved items")
	a.queue_free()
	b.queue_free()
	world.queue_free()


func _test_trade_saved_after_reload_and_restart() -> void:
	var path := base + "/trade_save"
	var world = _world(path)
	world.now_override = 8100.0
	var a = _sign_in(world, 1, "trade-a@example.com", "correct horse", "Rook")
	var b = _sign_in(world, 2, "trade-b@example.com", "correct horse", "Wren")
	world.links["Rook"] = a.receive_view
	world.links["Wren"] = b.receive_view
	world.rules.trade.set_inventory("Rook", ["item-might", "item-rest"])
	world.rules.trade.set_inventory("Wren", ["item-wits"])
	world.rules.shop.set_wallet("Rook", 100)
	world.rules.shop.set_wallet("Wren", 50)
	var id_a := String(world.rules.players["Rook"].get("character", ""))
	var id_b := String(world.rules.players["Wren"].get("character", ""))
	a.submit_command("trade Wren item-might coins 25")
	b.submit_command("trade change item-wits coins 5")
	b.submit_command("trade accept")
	a.submit_command("trade accept")
	if world.rules.trade.inventory_of("Rook") != ["item-rest", "item-wits"]:
		_fail("the saved trade test has the wrong Rook inventory")
	if world.rules.trade.inventory_of("Wren") != ["item-might"]:
		_fail("the saved trade test has the wrong Wren inventory")
	if world.rules.shop.wallet_of("Rook") != 80 or world.rules.shop.wallet_of("Wren") != 70:
		_fail("the saved trade test has the wrong wallets")
	var saved_a: Dictionary = world.store.load_character(id_a)
	var saved_b: Dictionary = world.store.load_character(id_b)
	if saved_a.get("inventory", []) != ["item-rest", "item-wits"] or int(saved_a.get("wallet", -1)) != 80:
		_fail("the trade coin and item save for Rook is wrong: " + str(saved_a))
	if saved_b.get("inventory", []) != ["item-might"] or int(saved_b.get("wallet", -1)) != 70:
		_fail("the trade coin and item save for Wren is wrong: " + str(saved_b))
	a.send("logout", {})
	b.send("logout", {})
	a.send("login", {"email": "trade-a@example.com", "password": "correct horse"})
	a.send("enter", {"character": id_a})
	b.send("login", {"email": "trade-b@example.com", "password": "correct horse"})
	b.send("enter", {"character": id_b})
	if not bool(a.login_result.get("ok", false)) or not bool(b.login_result.get("ok", false)):
		_fail("the trade characters did not come back after reload")
	else:
		if world.rules.trade.inventory_of("Rook") != ["item-rest", "item-wits"]:
			_fail("Rook items changed after reload")
		if world.rules.trade.inventory_of("Wren") != ["item-might"]:
			_fail("Wren items changed after reload")
		if world.rules.shop.wallet_of("Rook") != 80 or world.rules.shop.wallet_of("Wren") != 70:
			_fail("wallets changed after reload")
	a.queue_free()
	b.queue_free()
	world.queue_free()
	await process_frame
	var again = _world(path)
	again.now_override = 8105.0
	var c = _client(again, 3)
	var d = _client(again, 4)
	again.links["Rook"] = c.receive_view
	again.links["Wren"] = d.receive_view
	c.send("login", {"email": "trade-a@example.com", "password": "correct horse"})
	c.send("enter", {"character": id_a})
	d.send("login", {"email": "trade-b@example.com", "password": "correct horse"})
	d.send("enter", {"character": id_b})
	if not bool(c.login_result.get("ok", false)) or not bool(d.login_result.get("ok", false)):
		_fail("the trade characters did not come back after restart")
	else:
		if again.rules.trade.inventory_of("Rook") != ["item-rest", "item-wits"]:
			_fail("Rook items changed after restart: " + str(again.rules.trade.inventory_of("Rook")))
		if again.rules.trade.inventory_of("Wren") != ["item-might"]:
			_fail("Wren items changed after restart: " + str(again.rules.trade.inventory_of("Wren")))
		if again.rules.shop.wallet_of("Rook") != 80 or again.rules.shop.wallet_of("Wren") != 70:
			_fail("wallets changed after restart: " + str(again.rules.shop.wallet_of("Rook")))
		var restart_a: Dictionary = again.store.load_character(id_a)
		var restart_b: Dictionary = again.store.load_character(id_b)
		if restart_a.get("inventory", []) != ["item-rest", "item-wits"] or int(restart_a.get("wallet", -1)) != 80:
			_fail("Rook saved trade state changed after restart")
		if restart_b.get("inventory", []) != ["item-might"] or int(restart_b.get("wallet", -1)) != 70:
			_fail("Wren saved trade state changed after restart")
	c.queue_free()
	d.queue_free()
	again.queue_free()
	await process_frame
