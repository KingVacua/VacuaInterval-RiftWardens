extends RefCounted
## Accounts and characters.
##
## A password is never stored. The account file holds a random salt, the round
## count and a PBKDF2-HMAC-SHA256 hash of the password, made with Godot's own
## HashingContext. A login compares the two hashes in constant time.
##
## A password reset makes a single-use token. The account file holds only the
## SHA-256 hash of the token and its expiry. When no mail sender is set up, the
## server log gets the plain token so the server keeper can pass it on.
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
const RESET_SECONDS := 1800
const RESET_BYTES := 32

var store: Store
## Lines the server prints. They name an account or a character, never a
## password, a password hash or a reset token hash.
var log: Array = []
## Empty means no mail sender is set up, so the reset token goes to the log.
var mail_sender := ""
## Tests set this to a fixed time in seconds. Negative uses the system clock.
var now_override := -1.0


func _init(keep: Store) -> void:
	store = keep


## Seconds on the account clock. A test may fix it with `now_override`.
func clock_now() -> float:
	if now_override >= 0.0:
		return now_override
	return Time.get_unix_time_from_system()


## A new account. Returns {ok, id, line}.
func create(email: String, password: String) -> Dictionary:
	var clean := email.strip_edges().to_lower()
	var problem := _email_problem(clean)
	if not problem.is_empty():
		return {"ok": false, "line": problem}
	if password.length() < MIN_PASSWORD:
		return {
			"ok": false, "line": "A password needs at least " + str(MIN_PASSWORD) + " characters."
		}
	if password.length() > MAX_PASSWORD:
		return {"ok": false, "line": "That password is too long."}
	if not store.load_account(clean).is_empty():
		return {"ok": false, "line": "That email already has an account."}
	var salt := Crypto.new().generate_random_bytes(SALT_BYTES)
	var account := {
		"id": "acct-" + Crypto.new().generate_random_bytes(8).hex_encode(),
		"email": clean,
		"salt": salt.hex_encode(),
		"rounds": ROUNDS,
		"hash": hash_password(password, salt, ROUNDS).hex_encode(),
		"characters": [],
		"created": Time.get_datetime_string_from_system(true),
	}
	if not store.save_account(account):
		return {"ok": false, "line": "The account could not be saved."}
	_note("account created: " + clean)
	return {"ok": true, "id": String(account["id"]), "line": ""}


## One login. A wrong password and an unknown email give the same line, so a
## stranger cannot learn which emails have an account.
func login(email: String, password: String) -> Dictionary:
	var clean := email.strip_edges().to_lower()
	var account := store.load_account(clean)
	if account.is_empty():
		_note("login failed: " + clean)
		return {"ok": false, "line": "No account with that email and password."}
	var salt := String(account.get("salt", "")).hex_decode()
	var rounds := int(account.get("rounds", ROUNDS))
	var stored := String(account.get("hash", "")).hex_decode()
	if not same(hash_password(password, salt, rounds), stored):
		_note("login failed: " + clean)
		return {"ok": false, "line": "No account with that email and password."}
	_note("login: " + clean)
	return {"ok": true, "id": String(account["id"]), "line": ""}


## A new character for one account. The name is unique across the whole server,
## ignoring case. The email is optional. When it is saved it must be the email
## on the account, so a reset can check it. Returns {ok, id, line}.
# gdlint: disable=max-returns
func create_character(account_id: String, name: String, email := "") -> Dictionary:
	if account_id.is_empty():
		return {"ok": false, "line": "Log in first."}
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


## Asks for a reset token by character name. The email is optional when the
## character has no saved email. A real request and an unknown name give the
## same line, so nobody can learn which names exist.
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
	if mail_sender.is_empty():
		_note("reset token for " + String(doc.get("name", "")) + ": " + token)
	else:
		_note("reset token for " + String(doc.get("name", "")) + ": sent")
	return _reset_reply()


## Sets a new password from one reset token. The token works once and expires
## after 30 minutes. The new password uses the same PBKDF2 path as a new
## account. Returns {ok, reset, line, account, character}.
func reset_password(token: String, password: String) -> Dictionary:
	if password.length() < MIN_PASSWORD:
		return {
			"ok": false,
			"reset": true,
			"line": "A password needs at least " + str(MIN_PASSWORD) + " characters.",
		}
	if password.length() > MAX_PASSWORD:
		return {"ok": false, "reset": true, "line": "That password is too long."}
	var account := _account_for_reset(token.strip_edges())
	if account.is_empty():
		return {"ok": false, "reset": true, "line": "That reset token is not valid."}
	if float(account.get("reset_expires", 0.0)) < clock_now():
		_clear_reset(account)
		store.save_account(account)
		return {"ok": false, "reset": true, "line": "That reset token is not valid."}
	var salt := Crypto.new().generate_random_bytes(SALT_BYTES)
	account["salt"] = salt.hex_encode()
	account["rounds"] = ROUNDS
	account["hash"] = hash_password(password, salt, ROUNDS).hex_encode()
	var character := String(account.get("reset_character", ""))
	var name := String(account.get("reset_name", ""))
	_clear_reset(account)
	if not store.save_account(account):
		return {"ok": false, "reset": true, "line": "The account could not be saved."}
	_note("password reset: " + name)
	return {
		"ok": true,
		"reset": true,
		"line": "Password reset. Log in with the new password.",
		"account": String(account.get("id", "")),
		"character": character,
	}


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


## Adds one line to `log` and prints it, so a real server keeps the line in its
## own log.
func _note(line: String) -> void:
	log.append(line)
	print(line)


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
