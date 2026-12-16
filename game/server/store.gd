extends RefCounted
## Every read and every write of saved data goes through this one file.
##
## Today it writes plain JSON files under one data folder: one file per account,
## one file per character and one small file for the try counters. A database
## later replaces this file and nothing else, because the rest of the server
## calls these functions and never touches a path.
##
## A save is written to a temporary file and then renamed over the old one, so a
## crash in the middle of a write cannot leave a half-written character.
##
## On a Unix system the data folder is owner-only (0700) and every file is
## owner-only (0600), so another local user cannot read the hashes, the reset
## token hashes or the character saves. Other systems ignore the mode.

const ACCOUNTS := "accounts"
const CHARACTERS := "characters"
## 0700 and 0600 in decimal, so a Unix user can read and write, and no one else.
const DIR_MODE := 448
const FILE_MODE := 384

var root := ""
## A test sets this to true to stop a write just before the rename, as a crash
## would. The old file then stays exactly as it was.
var fail_before_rename := false


func _init(path: String) -> void:
	root = path
	var accounts := root.path_join(ACCOUNTS)
	var characters := root.path_join(CHARACTERS)
	DirAccess.make_dir_recursive_absolute(accounts)
	DirAccess.make_dir_recursive_absolute(characters)
	_restrict(root, DIR_MODE)
	_restrict(accounts, DIR_MODE)
	_restrict(characters, DIR_MODE)


## Best-effort owner-only mode. Returns true when the mode was set.
func _restrict(path: String, mode: int) -> bool:
	return FileAccess.set_unix_permissions(path, mode) == OK


## The file of one account. The email is hashed into the name, so a folder
## listing does not show who plays here.
func account_path(email: String) -> String:
	var key := email.strip_edges().to_lower().sha256_text()
	return root.path_join(ACCOUNTS).path_join(key + ".json")


func character_path(id: String) -> String:
	return root.path_join(CHARACTERS).path_join(id + ".json")


func read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var text := FileAccess.get_file_as_string(path)
	var data: Variant = JSON.parse_string(text)
	if typeof(data) != TYPE_DICTIONARY:
		return {}
	return data


## Writes one file the safe way: a temporary file first, then a rename.
func write_json(path: String, data: Dictionary) -> bool:
	var temp := path + ".tmp"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(data, "  "))
	file.close()
	_restrict(temp, FILE_MODE)
	if fail_before_rename:
		return false
	return DirAccess.rename_absolute(temp, path) == OK


func load_account(email: String) -> Dictionary:
	return read_json(account_path(email))


## Every account file, in email order. Small enough to read on each call.
func all_accounts() -> Array:
	var out: Array = []
	var folder := root.path_join(ACCOUNTS)
	for file: String in DirAccess.get_files_at(folder):
		if not file.ends_with(".json"):
			continue
		var doc := read_json(folder.path_join(file))
		if not doc.is_empty():
			out.append(doc)
	out.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool: return String(a["email"]) < String(b["email"])
	)
	return out


## The account with this id. Empty when no account has it.
func account_by_id(id: String) -> Dictionary:
	if id.is_empty():
		return {}
	for account: Dictionary in all_accounts():
		if String(account.get("id", "")) == id:
			return account
	return {}


func save_account(account: Dictionary) -> bool:
	return write_json(account_path(String(account.get("email", ""))), account)


## Removes the file of one account. Returns true when a file was removed.
func delete_account(email: String) -> bool:
	var path := account_path(email)
	if not FileAccess.file_exists(path):
		return false
	return DirAccess.remove_absolute(path) == OK


func load_character(id: String) -> Dictionary:
	if id.is_empty():
		return {}
	return read_json(character_path(id))


func save_character(doc: Dictionary) -> bool:
	return write_json(character_path(String(doc.get("id", ""))), doc)


## Removes the file of one character. Returns true when a file was removed.
func delete_character(id: String) -> bool:
	if id.is_empty():
		return false
	var path := character_path(id)
	if not FileAccess.file_exists(path):
		return false
	return DirAccess.remove_absolute(path) == OK


## Every character file, in name order. Small enough to read on each call.
func all_characters() -> Array:
	var out: Array = []
	var folder := root.path_join(CHARACTERS)
	for file: String in DirAccess.get_files_at(folder):
		if not file.ends_with(".json"):
			continue
		var doc := read_json(folder.path_join(file))
		if not doc.is_empty():
			out.append(doc)
	out.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool: return String(a["name"]) < String(b["name"])
	)
	return out


func characters_of(account_id: String) -> Array:
	var out: Array = []
	for doc: Dictionary in all_characters():
		if String(doc.get("account", "")) == account_id:
			out.append(doc)
	return out


## The character with this name, ignoring case. Empty when the name is free.
func character_by_name(name: String) -> Dictionary:
	var wanted := name.strip_edges().to_lower()
	for doc: Dictionary in all_characters():
		if String(doc.get("name", "")).to_lower() == wanted:
			return doc
	return {}


## Removes every file this store wrote. A test uses it to start clean.
func clear() -> void:
	for folder: String in [ACCOUNTS, CHARACTERS]:
		var path := root.path_join(folder)
		for file: String in DirAccess.get_files_at(path):
			DirAccess.remove_absolute(path.path_join(file))
	var limits := root.path_join("limits.json")
	if FileAccess.file_exists(limits):
		DirAccess.remove_absolute(limits)
