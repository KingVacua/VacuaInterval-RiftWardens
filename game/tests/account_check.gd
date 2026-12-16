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
	await _test_a_real_server_prints_the_reset_token()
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
	# a tick or turn refreshes last_seen
	world.now_override = 1010.0
	a.send("stop", {})
	doc = world.store.load_character(id)
	if float(doc.get("last_seen", 0.0)) != 1010.0:
		_fail("a request did not refresh last_seen: " + str(doc.get("last_seen", 0)))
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
func _start_real_server(data_dir: String) -> Dictionary:
	var game_dir := ProjectSettings.globalize_path("res://").trim_suffix("/")
	var last := ""
	for attempt: int in 4:
		var port := 20000 + int((Time.get_ticks_usec() / 13 + attempt * 7919) % 20000)
		var info: Dictionary = (
			OS
			. execute_with_pipe(
				OS.get_executable_path(),
				[
					"--headless",
					"--path",
					game_dir,
					"res://server/world.tscn",
					"--port=" + str(port),
					"--data=" + data_dir,
				],
				false
			)
		)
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


func _remove(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	for folder: String in dir.get_directories():
		_remove(path.path_join(folder))
	for file: String in dir.get_files():
		DirAccess.remove_absolute(path.path_join(file))
	DirAccess.remove_absolute(path)
