# gdlint: disable=max-public-methods
extends RefCounted
## Every read and every write of saved data goes through this one file.
##
## Today it writes plain JSON files under one data folder: one file per account,
## one file per character and one small file for the try counters. A database
## later replaces this file and nothing else, because the rest of the server
## calls these functions and never touches a path.
##
## A save is written to a temporary file and then renamed over the old one, so a
## crash in the middle of a write cannot leave a half-written character. The
## old file is kept as `<file>.bak`, and a read falls back to it when the main
## file is missing or broken.
##
## One server process at a time uses the folder: `server.lock` holds its PID.
## A lock left by a dead process is taken over. At start `backup()` copies the
## saved files into `backups/<time>/` and keeps the newest five folders.
##
## Account events go to `audit.log`, an owner-only file that is capped and
## rotated to `audit.log.1`. It holds no password, no hash and no plain token.
## Server grant lines go to `grants.log`, an owner-only append-only file that
## rolls over to `grants.log.1` at GRANT_MAX_BYTES. It is never sent to a client.
##
## On a Unix system the data folder is owner-only (0700) and every file is
## owner-only (0600), so another local user cannot read the hashes, the reset
## token hashes or the character saves. Other systems ignore the mode.

const ACCOUNTS := "accounts"
const CHARACTERS := "characters"
## Every saved JSON file carries this one format version. Raise it when a save
## shape changes in a way an older server cannot read. A file from a newer
## format is refused and left on disk, never overwritten or deleted.
const SAVE_FORMAT_VERSION := 1
const FORMAT_FIELD := "format_version"
## 0700 and 0600 in decimal, so a Unix user can read and write, and no one else.
const DIR_MODE := 448
const FILE_MODE := 384
const LOCK_NAME := "server.lock"
const BACKUP_DIR := "backups"
const KEEP_BACKUPS := 5
const AUDIT_NAME := "audit.log"
const INTERACTIVE_STATE_NAME := "interactive_state.json"
const EVENT_STATE_NAME := "event_state.json"
const EVENT_JOIN_STATE_NAME := "event_join_state.json"
const ROUTINE_STATE_NAME := "routine_state.json"
const PARTY_STATE_NAME := "party_state.json"
const SHOP_STATE_NAME := "shop_state.json"
## Saved JSON files read through this store are capped so a huge or corrupt
## file cannot exhaust memory before the fallback check.
const MAX_JSON_BYTES := 1048576
## Plain server event lines: joins, leaves, saves, refused lines and trades.
const EVENTS_NAME := "events.log"
## The audit file rolls over to `audit.log.1` at this size.
const AUDIT_MAX_BYTES := 262144
## Plain grant lines: time, character name, what changed, amount and reason.
const GRANT_NAME := "grants.log"
## The grant file rolls over to `grants.log.1` at this size.
const GRANT_MAX_BYTES := 262144

var root := ""
## A test sets this to true to stop a write just before the rename, as a crash
## would. The old file then stays exactly as it was.
var fail_before_rename := false
## A test sets this to true to make a write fail before the file closes, as a
## full disk would. The temp file is removed and the old file stays intact.
var fail_write := false
## Plain event lines for this server run, shared with world.gd.
var events: Array = []
## The last clear reason a save file was refused, or "" when the last read was
## clean. A refused save keeps the old file on disk.
var last_refusal := ""
var _lock_held := false
var _bad_reported: Dictionary = {}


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


## Takes the folder lock, so one server process uses one data folder at a time.
## Returns false when another live process holds the lock.
func acquire_lock() -> bool:
	var path := root.path_join(LOCK_NAME)
	if FileAccess.file_exists(path):
		var other := int(FileAccess.get_file_as_string(path).strip_edges())
		if other > 0 and other != OS.get_process_id() and OS.is_process_running(other):
			return false
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(str(OS.get_process_id()) + "\n")
	file.close()
	_restrict(path, FILE_MODE)
	_lock_held = true
	_recover_half_files()
	return true


## Removes the lock file when this store owns it.
func release_lock() -> void:
	var path := root.path_join(LOCK_NAME)
	if _lock_held and FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	_lock_held = false


## Copies the saved accounts and characters into a new folder under `backups/`.
## Keeps the newest KEEP_BACKUPS folders. Returns the new folder, or "" when
## there is nothing to copy.
func backup() -> String:
	var files: Array = []
	for folder: String in [ACCOUNTS, CHARACTERS]:
		var path := root.path_join(folder)
		for file: String in DirAccess.get_files_at(path):
			if file.ends_with(".json"):
				files.append(path.path_join(file))
	var state_files: Array = []
	for state_name: String in ["limits.json", INTERACTIVE_STATE_NAME, EVENT_STATE_NAME, EVENT_JOIN_STATE_NAME, ROUTINE_STATE_NAME, PARTY_STATE_NAME, SHOP_STATE_NAME]:
		if FileAccess.file_exists(root.path_join(state_name)):
			state_files.append(state_name)
	if files.is_empty() and state_files.is_empty():
		return ""
	var base := root.path_join(BACKUP_DIR)
	DirAccess.make_dir_recursive_absolute(base)
	var stamp := (
		Time
		. get_datetime_string_from_system(true)
		. replace("-", "")
		. replace(":", "")
		. replace("T", "-")
	)
	var target := base.path_join(stamp)
	var suffix := 1
	while DirAccess.dir_exists_absolute(target):
		suffix += 1
		target = base.path_join(stamp + "-" + str(suffix))
	var accounts_dir := target.path_join(ACCOUNTS)
	var characters_dir := target.path_join(CHARACTERS)
	DirAccess.make_dir_recursive_absolute(accounts_dir)
	DirAccess.make_dir_recursive_absolute(characters_dir)
	for file: String in files:
		var into := (
			accounts_dir if file.get_base_dir() == root.path_join(ACCOUNTS) else characters_dir
		)
		var to := into.path_join(file.get_file())
		DirAccess.copy_absolute(file, to)
		_restrict(to, FILE_MODE)
	for state_name: String in state_files:
		var state_path := root.path_join(state_name)
		var to := target.path_join(state_name)
		DirAccess.copy_absolute(state_path, to)
		_restrict(to, FILE_MODE)
	_restrict(target, DIR_MODE)
	_restrict(accounts_dir, DIR_MODE)
	_restrict(characters_dir, DIR_MODE)
	_prune_backups(base)
	return target


func _prune_backups(base: String) -> void:
	var dirs: Array = []
	for name: String in DirAccess.get_directories_at(base):
		dirs.append(name)
	dirs.sort()
	while dirs.size() > KEEP_BACKUPS:
		_remove_tree(base.path_join(String(dirs.pop_front())))


func _remove_tree(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	for folder: String in dir.get_directories():
		_remove_tree(path.path_join(folder))
	for file: String in dir.get_files():
		DirAccess.remove_absolute(path.path_join(file))
	DirAccess.remove_absolute(path)


## Adds one line to the audit log with the server time. The file is owner-only
## and rolls over to `audit.log.1` when it reaches AUDIT_MAX_BYTES.
func audit(line: String) -> void:
	_append_capped_log(AUDIT_NAME, AUDIT_MAX_BYTES, line)


## Adds one plain grant line with the server time. The file is owner-only,
## append-only, never sent to clients, and rolls over to `grants.log.1` at
## GRANT_MAX_BYTES so it cannot fill the disk.
func grant(line: String) -> void:
	_append_capped_log(GRANT_NAME, GRANT_MAX_BYTES, line)


func _append_capped_log(name: String, max_bytes: int, line: String) -> void:
	if line.is_empty() or root.is_empty():
		return
	var path := root.path_join(name)
	if FileAccess.file_exists(path) and FileAccess.get_file_as_bytes(path).size() >= max_bytes:
		var old := path + ".1"
		if FileAccess.file_exists(old):
			DirAccess.remove_absolute(old)
		DirAccess.rename_absolute(path, old)
		_restrict(old, FILE_MODE)
	var file: FileAccess
	if FileAccess.file_exists(path):
		file = FileAccess.open(path, FileAccess.READ_WRITE)
		if file != null:
			file.seek_end()
	else:
		file = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return
	file.store_line(Time.get_datetime_string_from_system(true) + " " + line)
	file.close()
	_restrict(path, FILE_MODE)


## The file of one account. The email is hashed into the name, so a folder
## listing does not show who plays here.
func account_path(email: String) -> String:
	var key := email.strip_edges().to_lower().sha256_text()
	return root.path_join(ACCOUNTS).path_join(key + ".json")


## Character ids are made by the server: `char-` and 16 hex digits. Any other
## id is refused before it can name a path, so a message cannot walk out of the
## data folder.
static func valid_character_id(id: String) -> bool:
	if id.length() != 21 or not id.begins_with("char-"):
		return false
	for i: int in range(5, 21):
		var c := id[i]
		if not ((c >= "0" and c <= "9") or (c >= "a" and c <= "f")):
			return false
	return true


func character_path(id: String) -> String:
	if not valid_character_id(id):
		return ""
	return root.path_join(CHARACTERS).path_join(id + ".json")


func read_json(path: String) -> Dictionary:
	last_refusal = ""
	if path.is_empty():
		return {}
	var main := _scan_save(path)
	if String(main.get("status", "")) == "ok":
		return main.get("data", {})
	if String(main.get("status", "")) == "newer":
		_report_newer(path.get_file(), int(main.get("version", 0)))
	elif String(main.get("status", "")) == "corrupt":
		_report_half_save(path.get_file())
	return _read_backup(path)


## Reads the last good backup, refusing it the same way as a main file.
func _read_backup(path: String) -> Dictionary:
	var old_path := path + ".bak"
	if not FileAccess.file_exists(old_path):
		return {}
	var old := _scan_save(old_path)
	if String(old.get("status", "")) == "ok":
		return old.get("data", {})
	if String(old.get("status", "")) == "newer":
		_report_newer(old_path.get_file(), int(old.get("version", 0)))
	else:
		_report_half_save(old_path.get_file())
	return {}


## Reads one saved file and labels it ok, missing, corrupt or newer. The
## version field is the one place the save format is checked.
func _scan_save(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"status": "missing", "data": {}, "version": 0}
	var parsed: Variant = _parse_json_file(path)
	if typeof(parsed) != TYPE_DICTIONARY:
		return {"status": "corrupt", "data": {}, "version": 0}
	var data: Dictionary = parsed
	var version := save_version_of(data)
	if version < 0:
		return {"status": "corrupt", "data": {}, "version": version}
	if version > SAVE_FORMAT_VERSION:
		return {"status": "newer", "data": data, "version": version}
	return {"status": "ok", "data": data, "version": version}


## The format version of one saved file. A file written before the field
## existed reads as version 0 and is stamped with the current version on its
## next save. A bad version value is refused as corrupt.
static func save_version_of(data: Dictionary) -> int:
	if not data.has(FORMAT_FIELD):
		return 0
	var raw: Variant = data[FORMAT_FIELD]
	if typeof(raw) == TYPE_INT:
		var whole := int(raw)
		return whole if whole >= 0 else -1
	if typeof(raw) == TYPE_FLOAT:
		var number := float(raw)
		if is_finite(number) and number == floorf(number) and number >= 0.0:
			return int(number)
	return -1


## True when this key is the shared save format marker, not a state field.
static func is_format_key(key: String) -> bool:
	return key == FORMAT_FIELD


func _newer_line(name: String, version: int) -> String:
	return (
		"refused save: "
		+ name
		+ " is from a newer format (version "
		+ str(version)
		+ ", server reads version "
		+ str(SAVE_FORMAT_VERSION)
		+ ")"
	)


## One plain refusal line for a newer-format save. The file stays on disk, and
## repeated reads do not repeat the line.
func _report_newer(name: String, version: int) -> void:
	if name.is_empty():
		return
	var line := _newer_line(name, version)
	last_refusal = line
	var key := "newer:" + name + ":" + str(version)
	if _bad_reported.has(key):
		return
	_bad_reported[key] = true
	event(line)


## One plain error line for a bad saved file, naming only the file. Repeated
## reads of the same bad file do not repeat the line.
func _report_half_save(name: String) -> void:
	if name.is_empty():
		return
	last_refusal = "saved file is corrupt or half written: " + name
	if _bad_reported.has(name):
		return
	_bad_reported[name] = true
	event("ignored half save: " + name)


func _parse_json_file(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return null
	if file.get_length() <= 0 or file.get_length() > MAX_JSON_BYTES:
		file.close()
		return null
	var text := file.get_as_text()
	file.close()
	var parser := JSON.new()
	if parser.parse(text) != OK:
		return null
	return parser.data


## Clears a leftover temporary file and an unreadable root state file at start,
## so the last good `.bak` stays available and a later save cannot copy a
## broken main file over it. Logs one plain line with the file name only.
func recover_state_file(name: String) -> void:
	if root.is_empty() or name.is_empty() or name.get_file() != name:
		return
	var path := root.path_join(name)
	if not path.begins_with(root.path_join("")):
		return
	var temp := path + ".tmp"
	if FileAccess.file_exists(temp):
		DirAccess.remove_absolute(temp)
		_report_half_save(name + ".tmp")
	if not FileAccess.file_exists(path):
		return
	var scan := _scan_save(path)
	if String(scan.get("status", "")) == "newer":
		_report_newer(name, int(scan.get("version", 0)))
		return
	if String(scan.get("status", "")) != "ok":
		DirAccess.remove_absolute(path)
		_report_half_save(name)


## On start, ignores a half-written account, character or root state file, or a
## leftover temporary file, logs one plain line with the file name, and lets the
## last good save load. A broken main file is removed so the next save cannot
## copy it over the good `.bak` file.
func _recover_half_files() -> void:
	recover_state_file("limits.json")
	recover_state_file(INTERACTIVE_STATE_NAME)
	recover_state_file(EVENT_STATE_NAME)
	recover_state_file(ROUTINE_STATE_NAME)
	recover_state_file(SHOP_STATE_NAME)
	_recover_folder(root.path_join(ACCOUNTS))
	_recover_folder(root.path_join(CHARACTERS))


func _recover_folder(folder: String) -> void:
	if not DirAccess.dir_exists_absolute(folder):
		return
	for file: String in DirAccess.get_files_at(folder):
		var path := folder.path_join(file)
		if file.ends_with(".tmp"):
			DirAccess.remove_absolute(path)
			_report_half_save(file)
			continue
		if not file.ends_with(".json"):
			continue
		var scan := _scan_save(path)
		if String(scan.get("status", "")) == "newer":
			_report_newer(file, int(scan.get("version", 0)))
			continue
		if String(scan.get("status", "")) != "ok":
			DirAccess.remove_absolute(path)
			_report_half_save(file)


## Adds one plain event line with no account name, email or private path. The
## line is printed once and appended to the owner-only `events.log`.
func event(line: String) -> void:
	if line.is_empty():
		return
	events.append(line)
	print(line)
	if root.is_empty():
		return
	var path := root.path_join(EVENTS_NAME)
	var file: FileAccess
	if FileAccess.file_exists(path):
		file = FileAccess.open(path, FileAccess.READ_WRITE)
		if file != null:
			file.seek_end()
	else:
		file = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return
	file.store_line(Time.get_datetime_string_from_system(true) + " " + line)
	file.close()
	_restrict(path, FILE_MODE)


## Writes one file the safe way: a temporary file first, then a rename. The old
## file is copied to `<path>.bak` first, so a bad read can fall back to it.
func write_json(path: String, data: Dictionary) -> bool:
	last_refusal = ""
	if path.is_empty():
		return false
	if FileAccess.file_exists(path):
		var existing := _scan_save(path)
		if String(existing.get("status", "")) == "newer":
			_report_newer(path.get_file(), int(existing.get("version", 0)))
			return false
	var stamped := data.duplicate(true)
	stamped[FORMAT_FIELD] = SAVE_FORMAT_VERSION
	var temp := path + ".tmp"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(stamped, "  "))
	file.flush()
	if fail_write or file.get_error() != OK:
		file.close()
		DirAccess.remove_absolute(temp)
		return false
	file.close()
	_restrict(temp, FILE_MODE)
	if fail_before_rename:
		return false
	if FileAccess.file_exists(path) and String(_scan_save(path).get("status", "")) == "ok":
		var old := path + ".bak"
		DirAccess.copy_absolute(path, old)
		_restrict(old, FILE_MODE)
	if DirAccess.rename_absolute(temp, path) != OK:
		DirAccess.remove_absolute(temp)
		return false
	return true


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


## Removes the file of one account and its backup. Returns true when a file
## was removed.
func delete_account(email: String) -> bool:
	return _remove_saved(account_path(email))


func load_character(id: String) -> Dictionary:
	if not valid_character_id(id):
		return {}
	return read_json(character_path(id))


func save_character(doc: Dictionary) -> bool:
	var ok := write_json(character_path(String(doc.get("id", ""))), doc)
	if ok:
		event("save wrote")
	else:
		event("save failed")
	return ok


## Removes the file of one character and its backup. Returns true when a file
## was removed.
func delete_character(id: String) -> bool:
	if not valid_character_id(id):
		return false
	return _remove_saved(character_path(id))


## Removes a saved file, its backup and any temporary file, so a deleted
## account or character cannot come back through the backup read.
func _remove_saved(path: String) -> bool:
	if path.is_empty():
		return false
	var removed := false
	for one: String in [path, path + ".bak", path + ".tmp"]:
		if FileAccess.file_exists(one):
			if DirAccess.remove_absolute(one) == OK:
				removed = true
	return removed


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


## Reads one small state JSON file strictly for the caller to validate. A
## missing main file is clean; a leftover temp file is reported and removed but
## the main file is never silently replaced by its backup, so corruption is
## refused plainly instead of half-loading.
func read_strict_state(state_name: String) -> Dictionary:
	last_refusal = ""
	if root.is_empty() or state_name.is_empty() or state_name.get_file() != state_name:
		return {"present": false, "ok": false, "data": {}}
	var path := root.path_join(state_name)
	var temp_path := path + ".tmp"
	if FileAccess.file_exists(temp_path):
		DirAccess.remove_absolute(temp_path)
		_report_half_save(temp_path.get_file())
	if not FileAccess.file_exists(path):
		return {"present": false, "ok": true, "data": {}}
	var scan := _scan_save(path)
	if String(scan.get("status", "")) == "newer":
		_report_newer(state_name, int(scan.get("version", 0)))
		return {"present": true, "ok": false, "data": {}}
	if String(scan.get("status", "")) != "ok":
		_report_half_save(state_name)
		return {"present": true, "ok": false, "data": {}}
	return {"present": true, "ok": true, "data": scan.get("data", {})}


## Removes every file this store wrote. A test uses it to start clean.
func clear() -> void:
	for folder: String in [ACCOUNTS, CHARACTERS]:
		var path := root.path_join(folder)
		for file: String in DirAccess.get_files_at(path):
			DirAccess.remove_absolute(path.path_join(file))
	for name: String in [
		"limits.json",
		"limits.json.bak",
		"limits.json.tmp",
		INTERACTIVE_STATE_NAME,
		INTERACTIVE_STATE_NAME + ".bak",
		INTERACTIVE_STATE_NAME + ".tmp",
		EVENT_STATE_NAME,
		EVENT_STATE_NAME + ".bak",
		EVENT_STATE_NAME + ".tmp",
		EVENT_JOIN_STATE_NAME,
		EVENT_JOIN_STATE_NAME + ".bak",
		EVENT_JOIN_STATE_NAME + ".tmp",
		ROUTINE_STATE_NAME,
		ROUTINE_STATE_NAME + ".bak",
		ROUTINE_STATE_NAME + ".tmp",
		PARTY_STATE_NAME,
		PARTY_STATE_NAME + ".bak",
		PARTY_STATE_NAME + ".tmp",
		SHOP_STATE_NAME,
		SHOP_STATE_NAME + ".bak",
		SHOP_STATE_NAME + ".tmp",
		AUDIT_NAME,
		AUDIT_NAME + ".1",
		EVENTS_NAME,
		GRANT_NAME,
		GRANT_NAME + ".1",
	]:
		var path := root.path_join(name)
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	_bad_reported.clear()
	last_refusal = ""
	var backups := root.path_join(BACKUP_DIR)
	if DirAccess.dir_exists_absolute(backups):
		_remove_tree(backups)
