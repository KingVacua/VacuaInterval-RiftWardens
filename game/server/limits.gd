extends RefCounted
## The try counters for account actions.
##
## A count is kept per connection, per network address and per account, so a
## new connection does not reset it. The address and account counts are written
## to one small file, so a restart does not reset them either. Every key holds a
## hash, so the file does not show an email address or a network address.
##
## A count is a list of times. A time older than the window is dropped, so the
## limit is "this many tries in this many seconds", not a permanent block.

const Store := preload("res://server/store.gd")

const FILE_NAME := "limits.json"
## The most keys the file may hold. A stranger can make many keys, so the
## oldest are dropped first.
const MAX_KEYS := 4096
## The shortest time between two writes of the file, in seconds.
const SAVE_SECONDS := 1.0

var store: Store
var window := 60.0
var limit := 10
## key -> Array of times
var counts := {}
var dirty := false
var _last_save := 0.0


func _init(keep: Store, seconds := 60.0, most := 10) -> void:
	store = keep
	window = seconds
	limit = most
	_load()


## One key for one value. The value is hashed, so the file holds no email
## address and no network address.
func key(kind: String, value: String, bucket: String) -> String:
	if value.is_empty():
		return ""
	return kind + ":" + value.sha256_text() + ":" + bucket


## Drops the per-connection keys of one peer that has gone. Account, address
## and reset keys stay, because a new connection must not reset those counts.
func forget_peer(peer: int) -> void:
	var prefix := "peer:" + str(peer) + ":"
	for raw_key: Variant in counts.keys():
		if String(raw_key).begins_with(prefix):
			counts.erase(raw_key)


## True when every key is under the limit at this time.
func allowed(keys: Array, now: float) -> bool:
	for k: String in keys:
		if k.is_empty():
			continue
		if count(k, now) >= limit:
			return false
	return true


## The tries on one key inside the window.
func count(k: String, now: float) -> int:
	var kept := _prune(k, now)
	counts[k] = kept
	return kept.size()


## Adds one try to every key.
func record(keys: Array, now: float) -> void:
	for k: String in keys:
		if k.is_empty():
			continue
		var times: Array = counts.get(k, [])
		times.append(now)
		counts[k] = times
	dirty = true


## Writes the file when it changed and at most once a second. `force` writes
## now, for a clean stop.
func flush(now: float, force := false) -> void:
	if not dirty or store == null:
		return
	if not force and now - _last_save < SAVE_SECONDS:
		return
	_drop_old(now)
	_cap()
	var saved := {}
	for k: String in counts:
		# A connection id is not stable, so it is not saved.
		if k.begins_with("peer:"):
			continue
		saved[k] = counts[k]
	store.write_json(store.root.path_join(FILE_NAME), {"window": window, "counts": saved})
	dirty = false
	_last_save = now


func _prune(k: String, now: float) -> Array:
	var kept: Array = []
	for t: Variant in counts.get(k, []):
		if now - float(t) < window:
			kept.append(float(t))
	return kept


func _drop_old(now: float) -> void:
	for k: String in counts.keys():
		var kept := _prune(k, now)
		if kept.is_empty():
			counts.erase(k)
		else:
			counts[k] = kept


## Drops the keys with the oldest newest try when the file is too big.
func _cap() -> void:
	if counts.size() <= MAX_KEYS:
		return
	var keys: Array = counts.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return _newest(a) < _newest(b))
	while counts.size() > MAX_KEYS and not keys.is_empty():
		counts.erase(keys.pop_front())


func _newest(k: String) -> float:
	var times: Array = counts.get(k, [])
	if times.is_empty():
		return 0.0
	return float(times[times.size() - 1])


func _load() -> void:
	if store == null:
		return
	var doc := store.read_json(store.root.path_join(FILE_NAME))
	var saved: Variant = doc.get("counts", {})
	if typeof(saved) != TYPE_DICTIONARY:
		return
	for k: Variant in saved:
		var key := String(k)
		if key.begins_with("peer:"):
			continue
		var times: Variant = saved[k]
		if typeof(times) != TYPE_ARRAY:
			continue
		var kept: Array = []
		for t: Variant in times:
			if typeof(t) == TYPE_FLOAT or typeof(t) == TYPE_INT:
				kept.append(float(t))
		if not kept.is_empty():
			counts[key] = kept
