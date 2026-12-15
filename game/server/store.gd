extends RefCounted
## Every read and every write of saved data goes through this one file.
##
## Today it writes plain JSON files under one data folder: one file per account
## and one file per character. A database later replaces this file and nothing
## else, because the rest of the server calls these functions and never touches
## a path.
##
## A save is written to a temporary file and then renamed over the old one, so a
## crash in the middle of a write cannot leave a half-written character.

const ACCOUNTS := "accounts"
const CHARACTERS := "characters"

var root := ""
## A test sets this to true to stop a write just before the rename, as a crash
## would. The old file then stays exactly as it was.
var fail_before_rename := false


func _init(path: String) -> void:
	root = path
	DirAccess.make_dir_recursive_absolute(root.path_join(ACCOUNTS))
	DirAccess.make_dir_recursive_absolute(root.path_join(CHARACTERS))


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


func load_character(id: String) -> Dictionary:
	if id.is_empty():
		return {}
	return read_json(character_path(id))


func save_character(doc: Dictionary) -> bool:
	return write_json(character_path(String(doc.get("id", ""))), doc)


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
