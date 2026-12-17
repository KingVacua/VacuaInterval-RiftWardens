extends RefCounted
## Accounts and characters.
##
## A password is never stored. The account file holds a random salt, the round
## count and a PBKDF2-HMAC-SHA256 hash of the password, made with Godot's own
## HashingContext. A login compares the two hashes in constant time, and an
## unknown email does the same hash work as a wrong password, so the time a
## login takes does not show which emails have an account.
##
## A password reset makes a single-use token. The account file holds only the
## SHA-256 hash of the token and its expiry. With a mail sender set up, the
## token goes to the account email and the server log only says sent. With no
## mail sender, the server log gets the plain token so the server keeper can
## pass it on.
##
## Nothing here writes a password or a password hash into a log line. A line
## names the account or the character and nothing else.

const Store := preload("res://server/store.gd")

const ROUNDS := 100000
const SALT_BYTES := 16
const MIN_PASSWORD := 8
const MAX_PASSWORD := 200
const MIN_NAME := 2
const MAX_NAME := 24
const MAX_CHARACTERS := 8
const RESET_SECONDS := 1800
const RESET_BYTES := 32
const RESET_SUBJECT := "Unacceptable Online password reset"
const EMAIL_CHANGE_SUBJECT := "Unacceptable Online email change"
const EMAIL_CHANGE_SECONDS := 1800
const EMAIL_CHANGE_LINE := "Check the new email for a code."
const NO_LOGIN_LINE := "No account with that email and password."
const BAD_RESET_LINE := "That reset token is not valid."
const BAD_CONFIRM_LINE := "That confirmation code is not valid."
const EASY_LINE := "That password is too easy to guess."
## The account actions that check or make a password hash. world.gd can run
## these in three steps: prepare on the main thread, run_job on a worker thread
## (pure hashing, no file or store access), and finish on the main thread.
const HASH_ACTIONS := [
	"login",
	"create_account",
	"reset_password",
	"change_password",
	"change_account_email",
	"delete_account",
]
## Passwords that strangers try first, in lower case.
const EASY_PASSWORDS := [
	"password",
	"password1",
	"password123",
	"12345678",
	"123456789",
	"1234567890",
	"qwertyui",
	"qwerty123",
	"letmein1",
	"welcome1",
	"iloveyou",
	"admin123",
	"abc12345",
	"football",
	"baseball",
	"monkey12",
	"dragon12",
	"sunshine",
	"princess",
	"trustno1",
]

var store: Store
## Lines the server prints. They name an account or a character, never a
## password, a password hash or a reset token hash.
var log: Array = []
## Callable(to, subject, body) -> bool. Invalid means no mail sender is set up,
## so the reset token goes to the log.
var mail_sender := Callable()
## When this is not empty, a new account needs this code. It is never logged.
var invite := ""
## Total hash rounds spent checking passwords. A test reads it to see that an
## unknown email costs the same work as a wrong password.
var verify_work := 0
## Tests set this to a fixed time in seconds. Negative uses the system clock.
var now_override := -1.0


func _init(keep: Store) -> void:
	store = keep


## Starts one slow account job. Every store read and check that needs no hash
## runs here, on the main thread. When the action is refused at once, the job
## already holds its answer and run_job does nothing.
# gdlint: disable=max-returns
func prepare_job(action: String, args: Dictionary) -> Dictionary:
	match action:
		"login":
			return _prepare_login(args)
		"create_account":
			return _prepare_create(args)
		"reset_password":
			return _prepare_reset_password(args)
		"change_password":
			return _prepare_change_password(args)
		"change_account_email":
			return _prepare_change_account_email(args)
		"delete_account":
			return _prepare_check_password(args)
	return _answer_job(action, {"ok": false, "line": "Unknown action."})


## Runs the PBKDF2 rounds of one job. This touches no store and no file, so it
## can run on a worker thread while the main loop keeps serving other players.
func run_job(job: Dictionary) -> Dictionary:
	if job.has("answer"):
		return job
	var digests: Array = []
	for item: Dictionary in job.get("hashes", []):
		var salt: PackedByteArray = item["salt"]
		var rounds := int(item["rounds"])
		if bool(item.get("count", false)):
			digests.append(_hash_for_login(String(item["password"]), salt, rounds))
		else:
			digests.append(hash_password(String(item["password"]), salt, rounds))
	job["digests"] = digests
	return job


## Finishes one job on the main thread: saves, logs and returns the answer.
func finish_job(job: Dictionary) -> Dictionary:
	if job.has("answer"):
		return job["answer"]
	match String(job.get("action", "")):
		"login":
			return _finish_login(job)
		"create_account":
			return _finish_create(job)
		"reset_password":
			return _finish_reset_password(job)
		"change_password":
			return _finish_change_password(job)
		"change_account_email":
			return _finish_change_account_email(job)
		"delete_account":
			return _finish_check_password(job)
	return {"ok": false, "line": "Unknown action."}


func _answer_job(action: String, answer: Dictionary) -> Dictionary:
	return {"action": action, "answer": answer}


func _prepare_login(args: Dictionary) -> Dictionary:
	var clean := String(args.get("email", "")).strip_edges().to_lower()
	var password := String(args.get("password", ""))
	var account := store.load_account(clean)
	var salt := _dummy_salt()
	var rounds := ROUNDS
	if not account.is_empty():
		salt = String(account.get("salt", "")).hex_decode()
		rounds = int(account.get("rounds", ROUNDS))
	return {
		"action": "login",
		"email": clean,
		"hashes": [{"password": password, "salt": salt, "rounds": rounds, "count": true}],
	}


# gdlint: disable=max-returns
func _finish_login(job: Dictionary) -> Dictionary:
	var clean := String(job.get("email", ""))
	var account := store.load_account(clean)
	if account.is_empty():
		_note("login failed: " + clean)
		return {"ok": false, "line": NO_LOGIN_LINE}
	var stored := String(account.get("hash", "")).hex_decode()
	var digest: PackedByteArray = job["digests"][0]
	if not same(digest, stored):
		_note("login failed: " + clean)
		return {"ok": false, "line": NO_LOGIN_LINE}
	_note("login: " + clean)
	return {"ok": true, "id": String(account["id"]), "line": ""}


func _prepare_create(args: Dictionary) -> Dictionary:
	var clean := String(args.get("email", "")).strip_edges().to_lower()
	var password := String(args.get("password", ""))
	var code := String(args.get("code", ""))
	if not invite.is_empty() and code.strip_edges() != invite:
		return _answer_job(
			"create_account", {"ok": false, "line": "That invite code is not right."}
		)
	var problem := _email_problem(clean)
	if not problem.is_empty():
		return _answer_job("create_account", {"ok": false, "line": problem})
	problem = password_problem(password, clean)
	if not problem.is_empty():
		return _answer_job("create_account", {"ok": false, "line": problem})
	if not store.load_account(clean).is_empty():
		return _answer_job(
			"create_account", {"ok": false, "line": "That email already has an account."}
		)
	var salt := Crypto.new().generate_random_bytes(SALT_BYTES)
	return {
		"action": "create_account",
		"email": clean,
		"salt": salt,
		"hashes": [{"password": password, "salt": salt, "rounds": ROUNDS}],
	}


func _finish_create(job: Dictionary) -> Dictionary:
	var clean := String(job.get("email", ""))
	if not store.load_account(clean).is_empty():
		return {"ok": false, "line": "That email already has an account."}
	var salt: PackedByteArray = job["salt"]
	var digest: PackedByteArray = job["digests"][0]
	var account := {
		"id": "acct-" + Crypto.new().generate_random_bytes(8).hex_encode(),
		"email": clean,
		"salt": salt.hex_encode(),
		"rounds": ROUNDS,
		"hash": digest.hex_encode(),
		"characters": [],
		"created": Time.get_datetime_string_from_system(true),
	}
	if not store.save_account(account):
		return {"ok": false, "line": "The account could not be saved."}
	_note("account created: " + clean)
	return {"ok": true, "id": String(account["id"]), "line": ""}


func _prepare_reset_password(args: Dictionary) -> Dictionary:
	var token := String(args.get("token", "")).strip_edges()
	var password := String(args.get("password", ""))
	var problem := password_problem(password)
	if not problem.is_empty():
		return _answer_job("reset_password", {"ok": false, "reset": true, "line": problem})
	if not _is_token(token):
		return _answer_job("reset_password", {"ok": false, "reset": true, "line": BAD_RESET_LINE})
	var account := _account_for_reset(token)
	if account.is_empty():
		return _answer_job("reset_password", {"ok": false, "reset": true, "line": BAD_RESET_LINE})
	if float(account.get("reset_expires", 0.0)) < clock_now():
		_clear_reset(account)
		store.save_account(account)
		return _answer_job("reset_password", {"ok": false, "reset": true, "line": BAD_RESET_LINE})
	var salt := Crypto.new().generate_random_bytes(SALT_BYTES)
	return {
		"action": "reset_password",
		"email": String(account.get("email", "")),
		"reset_hash": String(account.get("reset_hash", "")),
		"character": String(account.get("reset_character", "")),
		"name": String(account.get("reset_name", "")),
		"new_salt": salt,
		"hashes": [{"password": password, "salt": salt, "rounds": ROUNDS}],
	}


# gdlint: disable=max-returns
func _finish_reset_password(job: Dictionary) -> Dictionary:
	var account := store.load_account(String(job.get("email", "")))
	if account.is_empty() or String(account.get("reset_hash", "")) != String(job["reset_hash"]):
		return {"ok": false, "reset": true, "line": BAD_RESET_LINE}
	var digest: PackedByteArray = job["digests"][0]
	account["salt"] = (job["new_salt"] as PackedByteArray).hex_encode()
	account["rounds"] = ROUNDS
	account["hash"] = digest.hex_encode()
	_clear_reset(account)
	_clear_pending_email(account)
	if not store.save_account(account):
		return {"ok": false, "reset": true, "line": "The account could not be saved."}
	_note("password reset: " + String(job["name"]))
	return {
		"ok": true,
		"reset": true,
		"line": "Password reset. Log in with the new password.",
		"account": String(account.get("id", "")),
		"character": String(job["character"]),
	}


func _prepare_change_password(args: Dictionary) -> Dictionary:
	var account_id := String(args.get("account_id", ""))
	var current := String(args.get("current", ""))
	var fresh := String(args.get("password", ""))
	if account_id.is_empty():
		return _answer_job("change_password", {"ok": false, "line": "Log in first."})
	var account := store.account_by_id(account_id)
	if account.is_empty():
		return _answer_job(
			"change_password", {"ok": false, "line": "The account could not be found."}
		)
	var fresh_problem := password_problem(fresh, String(account.get("email", "")))
	var new_salt := Crypto.new().generate_random_bytes(SALT_BYTES)
	var hashes: Array = [
		{
			"password": current,
			"salt": String(account.get("salt", "")).hex_decode(),
			"rounds": int(account.get("rounds", ROUNDS)),
			"count": true,
		}
	]
	if fresh_problem.is_empty():
		hashes.append({"password": fresh, "salt": new_salt, "rounds": ROUNDS})
	return {
		"action": "change_password",
		"account_id": account_id,
		"fresh_problem": fresh_problem,
		"new_salt": new_salt,
		"hashes": hashes,
	}


# gdlint: disable=max-returns
func _finish_change_password(job: Dictionary) -> Dictionary:
	var account := store.account_by_id(String(job["account_id"]))
	if account.is_empty():
		return {"ok": false, "line": "The account could not be found."}
	var current_digest: PackedByteArray = job["digests"][0]
	var stored := String(account.get("hash", "")).hex_decode()
	if not same(current_digest, stored):
		return {"ok": false, "line": "That password is not right."}
	var problem := String(job["fresh_problem"])
	if not problem.is_empty():
		return {"ok": false, "line": problem}
	var digest: PackedByteArray = job["digests"][1]
	account["salt"] = (job["new_salt"] as PackedByteArray).hex_encode()
	account["rounds"] = ROUNDS
	account["hash"] = digest.hex_encode()
	_clear_reset(account)
	_clear_pending_email(account)
	if not store.save_account(account):
		return {"ok": false, "line": "The account could not be saved."}
	_note("password changed: " + String(account.get("email", "")))
	return {"ok": true, "line": "Password changed."}


func _prepare_change_account_email(args: Dictionary) -> Dictionary:
	var account_id := String(args.get("account_id", ""))
	var password := String(args.get("password", ""))
	if account_id.is_empty():
		return _answer_job("change_account_email", {"ok": false, "line": "Log in first."})
	var account := store.account_by_id(account_id)
	if account.is_empty():
		return _answer_job(
			"change_account_email", {"ok": false, "line": "The account could not be found."}
		)
	return {
		"action": "change_account_email",
		"account_id": account_id,
		"new_email": String(args.get("email", "")),
		"hashes":
		[
			{
				"password": password,
				"salt": String(account.get("salt", "")).hex_decode(),
				"rounds": int(account.get("rounds", ROUNDS)),
				"count": true,
			}
		],
	}


# gdlint: disable=max-returns
func _finish_change_account_email(job: Dictionary) -> Dictionary:
	var account := store.account_by_id(String(job["account_id"]))
	if account.is_empty():
		return {"ok": false, "line": "The account could not be found."}
	var stored := String(account.get("hash", "")).hex_decode()
	var password_digest: PackedByteArray = job["digests"][0]
	if not same(password_digest, stored):
		return {"ok": false, "line": "That password is not right."}
	var old := String(account.get("email", "")).strip_edges().to_lower()
	var clean := String(job.get("new_email", "")).strip_edges().to_lower()
	var problem := _email_problem(clean)
	if not problem.is_empty():
		return {"ok": false, "line": problem}
	if clean == old:
		return {"ok": true, "line": "Email unchanged."}
	if not store.load_account(clean).is_empty():
		return {"ok": false, "line": "That email already has an account."}
	var token := Crypto.new().generate_random_bytes(RESET_BYTES).hex_encode()
	account["pending_email"] = clean
	account["email_change_hash"] = token.sha256_text()
	account["email_change_expires"] = clock_now() + float(EMAIL_CHANGE_SECONDS)
	if not store.save_account(account):
		return {"ok": false, "line": "The account could not be saved."}
	if mail_sender.is_valid():
		var sent := bool(
			mail_sender.call(clean, EMAIL_CHANGE_SUBJECT, email_change_body(old, clean, token))
		)
		if sent:
			_note("email change token for " + old + ": sent")
		else:
			_note("email change token for " + old + ": mail failed")
	else:
		_token_note("email change token for " + old + ": " + token)
	return {"ok": true, "line": EMAIL_CHANGE_LINE}


func _prepare_check_password(args: Dictionary) -> Dictionary:
	var account_id := String(args.get("account_id", ""))
	var password := String(args.get("password", ""))
	if account_id.is_empty():
		return _answer_job("delete_account", {"ok": false, "line": "Log in first."})
	var account := store.account_by_id(account_id)
	if account.is_empty():
		return _answer_job(
			"delete_account", {"ok": false, "line": "The account could not be found."}
		)
	return {
		"action": "delete_account",
		"account_id": account_id,
		"hashes":
		[
			{
				"password": password,
				"salt": String(account.get("salt", "")).hex_decode(),
				"rounds": int(account.get("rounds", ROUNDS)),
				"count": true,
			}
		],
	}


# gdlint: disable=max-returns
func _finish_check_password(job: Dictionary) -> Dictionary:
	var account := store.account_by_id(String(job["account_id"]))
	if account.is_empty():
		return {"ok": false, "line": "The account could not be found."}
	var stored := String(account.get("hash", "")).hex_decode()
	var digest: PackedByteArray = job["digests"][0]
	if not same(digest, stored):
		return {"ok": false, "line": "That password is not right."}
	return {"ok": true, "line": "", "email": String(account.get("email", ""))}


## Seconds on the account clock. A test may fix it with `now_override`.
func clock_now() -> float:
	if now_override >= 0.0:
		return now_override
	return Time.get_unix_time_from_system()


## A new account. Returns {ok, id, line}.
func create(email: String, password: String, code := "") -> Dictionary:
	var job := prepare_job("create_account", {"email": email, "password": password, "code": code})
	return finish_job(run_job(job))


## One login. A wrong password and an unknown email give the same line and the
## same hash work, so a stranger cannot learn which emails have an account.
func login(email: String, password: String) -> Dictionary:
	var job := prepare_job("login", {"email": email, "password": password})
	return finish_job(run_job(job))


## A new character for one account. The name is unique across the whole server,
## ignoring case. The email is optional. When it is saved it must be the email
## on the account, so a reset can check it. Returns {ok, id, line}.
# gdlint: disable=max-returns
func create_character(account_id: String, name: String, email := "") -> Dictionary:
	if account_id.is_empty():
		return {"ok": false, "line": "Log in first."}
	if store.characters_of(account_id).size() >= MAX_CHARACTERS:
		return {
			"ok": false,
			"line": "This account has all its characters. Delete one first.",
		}
	var clean := name.strip_edges()
	var problem := _name_problem(clean)
	if not problem.is_empty():
		return {"ok": false, "line": problem}
	if not store.character_by_name(clean).is_empty():
		return {"ok": false, "line": "That name is taken."}
	var clean_email := email.strip_edges().to_lower()
	if not clean_email.is_empty():
		if not _email_problem(clean_email).is_empty():
			return {"ok": false, "line": _email_refusal()}
		var account := store.account_by_id(account_id)
		if account.is_empty():
			return {"ok": false, "line": "The account could not be found."}
		if clean_email != String(account.get("email", "")).to_lower():
			return {"ok": false, "line": "That email does not match the account."}
	var doc := {
		"id": "char-" + Crypto.new().generate_random_bytes(8).hex_encode(),
		"account": account_id,
		"name": clean,
		"email": clean_email,
		"role": "",
		"chapter": "",
		"beat": "",
		"party": {},
		"created": Time.get_datetime_string_from_system(true),
	}
	if not store.save_character(doc):
		return {"ok": false, "line": "The character could not be saved."}
	_note("character created: " + clean)
	return {"ok": true, "id": String(doc["id"]), "line": ""}


## Saves or clears the optional email on one character. The email must be the
## email on the account. Returns {ok, line}.
# gdlint: disable=max-returns
func set_email(account_id: String, character_id: String, email: String) -> Dictionary:
	if account_id.is_empty():
		return {"ok": false, "line": "Log in first."}
	var doc := store.load_character(character_id)
	if doc.is_empty() or String(doc.get("account", "")) != account_id:
		return {"ok": false, "line": "That character is not yours."}
	var name := String(doc.get("name", ""))
	var clean := email.strip_edges().to_lower()
	if clean.is_empty():
		doc["email"] = ""
		if not store.save_character(doc):
			return {"ok": false, "line": "The character could not be saved."}
		_note("email cleared: " + name)
		return {"ok": true, "line": "Email cleared."}
	if not _email_problem(clean).is_empty():
		return {"ok": false, "line": _email_refusal()}
	var account := store.account_by_id(account_id)
	if account.is_empty():
		return {"ok": false, "line": "The account could not be found."}
	if clean != String(account.get("email", "")).to_lower():
		return {"ok": false, "line": "That email does not match the account."}
	doc["email"] = clean
	if not store.save_character(doc):
		return {"ok": false, "line": "The character could not be saved."}
	_note("email saved: " + name)
	return {"ok": true, "line": "Email saved."}


## Gives one character a new name. The name stays unique across the whole
## server. The caller checks that the character is not in play. Returns
## {ok, line}.
# gdlint: disable=max-returns
func rename_character(account_id: String, character_id: String, new_name: String) -> Dictionary:
	if account_id.is_empty():
		return {"ok": false, "line": "Log in first."}
	var doc := store.load_character(character_id)
	if doc.is_empty() or String(doc.get("account", "")) != account_id:
		return {"ok": false, "line": "That character is not yours."}
	var clean := new_name.strip_edges()
	var problem := _name_problem(clean)
	if not problem.is_empty():
		return {"ok": false, "line": problem}
	var taken := store.character_by_name(clean)
	if not taken.is_empty() and String(taken.get("id", "")) != character_id:
		return {"ok": false, "line": "That name is taken."}
	var old := String(doc.get("name", ""))
	doc["name"] = clean
	if not store.save_character(doc):
		return {"ok": false, "line": "The character could not be saved."}
	if old != clean:
		_note("character renamed: " + old + " -> " + clean)
	return {"ok": true, "line": "Character renamed."}


## Deletes one character of the account. The caller checks that the character
## is not in play. Returns {ok, line}.
func delete_character(account_id: String, character_id: String) -> Dictionary:
	if account_id.is_empty():
		return {"ok": false, "line": "Log in first."}
	var doc := store.load_character(character_id)
	if doc.is_empty() or String(doc.get("account", "")) != account_id:
		return {"ok": false, "line": "That character is not yours."}
	if not store.delete_character(character_id):
		return {"ok": false, "line": "The character could not be deleted."}
	_note("character deleted: " + String(doc.get("name", "")))
	return {"ok": true, "line": "Character deleted."}


## Changes the password of one account after the current password is checked.
## It clears any open reset token and pending email change. Returns {ok, line}.
func change_password(account_id: String, current: String, fresh: String) -> Dictionary:
	var job := prepare_job(
		"change_password", {"account_id": account_id, "current": current, "password": fresh}
	)
	return finish_job(run_job(job))


## Asks to change the email on an account after the current password is
## checked. The change is not made yet: a code goes to the new email (or the
## server log when no mail sender is set up), and `confirm_email_change` makes
## the change when the code comes back. Returns {ok, line}.
func change_account_email(account_id: String, password: String, new_email: String) -> Dictionary:
	var job := prepare_job(
		"change_account_email", {"account_id": account_id, "password": password, "email": new_email}
	)
	return finish_job(run_job(job))


## Makes a pending email change after the code is checked. The code works once,
## ends after 30 minutes and is cleared by a password change or reset. Any
## character email that held the old account email moves with the account.
## Returns {ok, line}.
# gdlint: disable=max-returns
func confirm_email_change(account_id: String, token: String) -> Dictionary:
	if account_id.is_empty():
		return {"ok": false, "line": "Log in first."}
	var account := store.account_by_id(account_id)
	if account.is_empty():
		return {"ok": false, "line": "The account could not be found."}
	var stored := String(account.get("email_change_hash", ""))
	var clean_token := token.strip_edges()
	if stored.is_empty() or not _is_token(clean_token):
		return {"ok": false, "line": BAD_CONFIRM_LINE}
	if float(account.get("email_change_expires", 0.0)) < clock_now():
		_clear_pending_email(account)
		store.save_account(account)
		return {"ok": false, "line": BAD_CONFIRM_LINE}
	if not same(stored.hex_decode(), clean_token.sha256_text().hex_decode()):
		return {"ok": false, "line": BAD_CONFIRM_LINE}
	var old := String(account.get("email", "")).strip_edges().to_lower()
	var clean := String(account.get("pending_email", "")).strip_edges().to_lower()
	if clean.is_empty():
		_clear_pending_email(account)
		store.save_account(account)
		return {"ok": false, "line": BAD_CONFIRM_LINE}
	if clean != old and not store.load_account(clean).is_empty():
		return {"ok": false, "line": "That email already has an account."}
	account["email"] = clean
	_clear_pending_email(account)
	if not store.save_account(account):
		return {"ok": false, "line": "The account could not be saved."}
	if clean != old:
		for doc: Dictionary in store.characters_of(account_id):
			if String(doc.get("email", "")).to_lower() == old:
				doc["email"] = clean
				store.save_character(doc)
		store.delete_account(old)
		_note("account email changed: " + old + " -> " + clean)
	return {"ok": true, "line": "Email changed."}


## Checks the current password of one account before a delete. Returns
## {ok, line, email}.
func check_account_password(account_id: String, password: String) -> Dictionary:
	var job := prepare_job("delete_account", {"account_id": account_id, "password": password})
	return finish_job(run_job(job))


## Removes the account file and every character file of the account. The caller
## ends the live sessions first, because leaving a seat saves the character.
## Returns {ok, line}.
func delete_account_data(account_id: String) -> Dictionary:
	var account := store.account_by_id(account_id)
	if account.is_empty():
		return {"ok": false, "line": "The account could not be found."}
	var email := String(account.get("email", ""))
	for doc: Dictionary in store.characters_of(account_id):
		store.delete_character(String(doc.get("id", "")))
	store.delete_account(email)
	_note("account deleted: " + email)
	return {"ok": true, "line": "Account deleted.", "id": account_id}


## Deletes one account and its characters after the current password is checked.
## Returns {ok, line, id}.
func delete_account(account_id: String, password: String) -> Dictionary:
	var allowed := check_account_password(account_id, password)
	if not bool(allowed.get("ok", false)):
		return allowed
	return delete_account_data(account_id)


## Asks for a reset token by character name. The email is optional when the
## character has no saved email. A real request and an unknown name give the
## same line, so nobody can learn which names exist. The token goes only to the
## account email or the server log, never to the reply.
# gdlint: disable=max-returns
func request_reset(name: String, email: String) -> Dictionary:
	var clean_name := name.strip_edges()
	var clean_email := email.strip_edges().to_lower()
	if not clean_email.is_empty():
		if not _email_problem(clean_email).is_empty():
			return {"ok": false, "reset": true, "line": _email_refusal()}
	var doc := store.character_by_name(clean_name)
	if doc.is_empty():
		return _reset_reply()
	var account := store.account_by_id(String(doc.get("account", "")))
	if account.is_empty():
		return _reset_reply()
	var saved := String(doc.get("email", "")).strip_edges().to_lower()
	if not saved.is_empty():
		if clean_email != saved:
			return _reset_reply()
	elif not clean_email.is_empty():
		if clean_email != String(account.get("email", "")).to_lower():
			return _reset_reply()
	var token := Crypto.new().generate_random_bytes(RESET_BYTES).hex_encode()
	account["reset_hash"] = token.sha256_text()
	account["reset_expires"] = clock_now() + float(RESET_SECONDS)
	account["reset_character"] = String(doc.get("id", ""))
	account["reset_name"] = String(doc.get("name", ""))
	if not store.save_account(account):
		return {"ok": false, "reset": true, "line": "The account could not be saved."}
	var character_name := String(doc.get("name", ""))
	if mail_sender.is_valid():
		var to := String(account.get("email", ""))
		var sent := bool(mail_sender.call(to, RESET_SUBJECT, reset_body(character_name, token)))
		if sent:
			_note("reset token for " + character_name + ": sent")
		else:
			_note("reset token for " + character_name + ": mail failed")
	else:
		_token_note("reset token for " + character_name + ": " + token)
	return _reset_reply()


## Sets a new password from one reset token. The token works once and expires
## after 30 minutes. The new password uses the same PBKDF2 path as a new
## account. Returns {ok, reset, line, account, character}.
func reset_password(token: String, password: String) -> Dictionary:
	var job := prepare_job("reset_password", {"token": token, "password": password})
	return finish_job(run_job(job))


## The text a player gets in a reset mail. A test checks it holds the token once.
static func reset_body(name: String, token: String) -> String:
	return (
		"Hello "
		+ name
		+ ",\n\n"
		+ "Your password reset token is: "
		+ token
		+ "\n\n"
		+ "It works once and ends 30 minutes from now.\n"
		+ "If you did not ask for a reset, ignore this mail.\n"
	)


## The text a player gets when they ask to change the account email.
static func email_change_body(old_email: String, new_email: String, token: String) -> String:
	return (
		"Hello,\n\n"
		+ "Someone asked to change the account email from "
		+ old_email
		+ " to "
		+ new_email
		+ ".\n\n"
		+ "Your email change code is: "
		+ token
		+ "\n\n"
		+ "It works once and ends 30 minutes from now.\n"
		+ "If you did not ask for this, ignore this mail.\n"
	)


## The reason a password is refused, or "" when it is fine. A short password
## or one strangers try first is refused, and so is the account email itself.
static func password_problem(password: String, email := "") -> String:
	if password.length() < MIN_PASSWORD:
		return "A password needs at least " + str(MIN_PASSWORD) + " characters."
	if password.length() > MAX_PASSWORD:
		return "That password is too long."
	var lower := password.strip_edges().to_lower()
	if EASY_PASSWORDS.has(lower):
		return EASY_LINE
	var clean := email.strip_edges().to_lower()
	if not clean.is_empty() and (lower == clean or lower == clean.get_slice("@", 0)):
		return EASY_LINE
	return ""


## True when the text has the shape of a 64-character hex token.
static func _is_token(token: String) -> bool:
	if token.length() != RESET_BYTES * 2:
		return false
	for i: int in token.length():
		var c := token[i]
		if not ((c >= "0" and c <= "9") or (c >= "a" and c <= "f")):
			return false
	return true


## The characters of one account, as the client list needs them.
func characters(account_id: String) -> Array:
	var out: Array = []
	for doc: Dictionary in store.characters_of(account_id):
		(
			out
			. append(
				{
					"id": String(doc.get("id", "")),
					"name": String(doc.get("name", "")),
					"role": String(doc.get("role", "")),
					"beat": String(doc.get("beat", "")),
				}
			)
		)
	return out


## PBKDF2-HMAC-SHA256, one 32-byte block, written out because Godot has no
## PBKDF2 call. The salt and the round count travel with the hash, so a later
## change of round count can migrate an old account.
static func hash_password(password: String, salt: PackedByteArray, rounds: int) -> PackedByteArray:
	var key := password.to_utf8_buffer()
	var first := salt.duplicate()
	first.append(0)
	first.append(0)
	first.append(0)
	first.append(1)
	var u := _hmac(key, first)
	var out := u.duplicate()
	for i in range(1, maxi(1, rounds)):
		u = _hmac(key, u)
		for j in out.size():
			out[j] = out[j] ^ u[j]
	return out


static func _hmac(key: PackedByteArray, message: PackedByteArray) -> PackedByteArray:
	var block := key
	if block.size() > 64:
		var short := HashingContext.new()
		short.start(HashingContext.HASH_SHA256)
		short.update(block)
		block = short.finish()
	var pad := block.duplicate()
	pad.resize(64)
	var inner_pad := PackedByteArray()
	var outer_pad := PackedByteArray()
	inner_pad.resize(64)
	outer_pad.resize(64)
	for i in 64:
		inner_pad[i] = pad[i] ^ 0x36
		outer_pad[i] = pad[i] ^ 0x5C
	var inner := HashingContext.new()
	inner.start(HashingContext.HASH_SHA256)
	inner.update(inner_pad)
	inner.update(message)
	var middle := inner.finish()
	var outer := HashingContext.new()
	outer.start(HashingContext.HASH_SHA256)
	outer.update(outer_pad)
	outer.update(middle)
	return outer.finish()


## Compares two hashes without stopping at the first different byte, so the time
## a login takes says nothing about how much of the hash was right.
static func same(left: PackedByteArray, right: PackedByteArray) -> bool:
	var difference := left.size() ^ right.size()
	var length := maxi(left.size(), right.size())
	for i in length:
		var a := left[i] if i < left.size() else 0
		var b := right[i] if i < right.size() else 0
		difference |= a ^ b
	return difference == 0


## Adds one line to `log`, prints it and writes it to the audit log, so a real
## server keeps the line in its own log and in `audit.log`. Every line here is
## safe for the audit file: it holds no password, hash or plain token.
func _note(line: String) -> void:
	log.append(line)
	print(line)
	if store != null:
		store.audit(line)


## Adds a line that holds a plain token to `log` and prints it, but keeps it out
## of the audit file. Used only when no mail sender is set up.
func _token_note(line: String) -> void:
	log.append(line)
	print(line)


func _password_is_right(account: Dictionary, password: String) -> bool:
	var salt := String(account.get("salt", "")).hex_decode()
	var rounds := int(account.get("rounds", ROUNDS))
	var stored := String(account.get("hash", "")).hex_decode()
	return same(_hash_for_login(password, salt, rounds), stored)


## One password check. Adds the rounds to `verify_work` so a test can see that
## an unknown email does the same work as a wrong password.
func _hash_for_login(password: String, salt: PackedByteArray, rounds: int) -> PackedByteArray:
	verify_work += maxi(1, rounds)
	return hash_password(password, salt, rounds)


func _dummy_salt() -> PackedByteArray:
	var salt := PackedByteArray()
	salt.resize(SALT_BYTES)
	return salt


func _reset_reply() -> Dictionary:
	return {
		"ok": true,
		"reset": true,
		"line": "If that name has an account, a reset token is ready.",
	}


func _account_for_reset(token: String) -> Dictionary:
	if token.is_empty():
		return {}
	var wanted := token.sha256_text().hex_decode()
	for account: Dictionary in store.all_accounts():
		var stored := String(account.get("reset_hash", ""))
		if stored.is_empty():
			continue
		if same(stored.hex_decode(), wanted):
			return account
	return {}


func _clear_reset(account: Dictionary) -> void:
	account.erase("reset_hash")
	account.erase("reset_expires")
	account.erase("reset_character")
	account.erase("reset_name")


func _clear_pending_email(account: Dictionary) -> void:
	account.erase("pending_email")
	account.erase("email_change_hash")
	account.erase("email_change_expires")


func _email_refusal() -> String:
	return "That email is not a valid address."


func _email_problem(email: String) -> String:
	if email.length() < 3 or email.length() > 120:
		return "An email needs between 3 and 120 characters."
	if email.contains(" "):
		return "An email has no spaces."
	var at := email.find("@")
	if at < 1 or at == email.length() - 1:
		return "An email needs a name, an @ and a domain."
	if not email.substr(at + 1).contains("."):
		return "An email needs a dot in the domain."
	return ""


func _name_problem(name: String) -> String:
	if name.length() < MIN_NAME:
		return "A name needs at least " + str(MIN_NAME) + " characters."
	if name.length() > MAX_NAME:
		return "A name can have at most " + str(MAX_NAME) + " characters."
	for i in name.length():
		var c := name[i]
		var allowed := (
			(c >= "a" and c <= "z")
			or (c >= "A" and c <= "Z")
			or (c >= "0" and c <= "9")
			or c == " "
			or c == "-"
			or c == "_"
		)
		if not allowed:
			return "A name uses letters, digits, a space, a dash or an underscore."
	return ""
