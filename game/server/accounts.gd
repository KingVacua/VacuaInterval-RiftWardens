extends RefCounted
## Accounts and characters.
##
## A password is never stored. The account file holds a random salt, the round
## count and a PBKDF2-HMAC-SHA256 hash of the password, made with Godot's own
## HashingContext. A login compares the two hashes in constant time.
##
## Nothing here writes a password or a hash into a log line. A line names the
## account and nothing else.

const Store := preload("res://server/store.gd")

const ROUNDS := 100000
const SALT_BYTES := 16
const MIN_PASSWORD := 8
const MAX_PASSWORD := 200
const MIN_NAME := 2
const MAX_NAME := 24

var store: Store
## Lines the server may print. They name an account, never a password or a hash.
var log: Array = []


func _init(keep: Store) -> void:
	store = keep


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
	log.append("account created: " + clean)
	return {"ok": true, "id": String(account["id"]), "line": ""}


## One login. A wrong password and an unknown email give the same line, so a
## stranger cannot learn which emails have an account.
func login(email: String, password: String) -> Dictionary:
	var clean := email.strip_edges().to_lower()
	var account := store.load_account(clean)
	if account.is_empty():
		log.append("login failed: " + clean)
		return {"ok": false, "line": "No account with that email and password."}
	var salt := String(account.get("salt", "")).hex_decode()
	var rounds := int(account.get("rounds", ROUNDS))
	var stored := String(account.get("hash", "")).hex_decode()
	if not same(hash_password(password, salt, rounds), stored):
		log.append("login failed: " + clean)
		return {"ok": false, "line": "No account with that email and password."}
	log.append("login: " + clean)
	return {"ok": true, "id": String(account["id"]), "line": ""}


## A new character for one account. The name is unique across the whole server,
## ignoring case. Returns {ok, id, line}.
func create_character(account_id: String, name: String) -> Dictionary:
	if account_id.is_empty():
		return {"ok": false, "line": "Log in first."}
	var clean := name.strip_edges()
	var problem := _name_problem(clean)
	if not problem.is_empty():
		return {"ok": false, "line": problem}
	if not store.character_by_name(clean).is_empty():
		return {"ok": false, "line": "That name is taken."}
	var doc := {
		"id": "char-" + Crypto.new().generate_random_bytes(8).hex_encode(),
		"account": account_id,
		"name": clean,
		"role": "",
		"chapter": "",
		"beat": "",
		"party": {},
		"created": Time.get_datetime_string_from_system(true),
	}
	if not store.save_character(doc):
		return {"ok": false, "line": "The character could not be saved."}
	log.append("character created: " + clean)
	return {"ok": true, "id": String(doc["id"]), "line": ""}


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
