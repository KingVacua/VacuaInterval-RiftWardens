extends RefCounted
## Server-owned training yard: practice targets, the three melee beats, the
## Melee and Toughness skills, training experience, the once-a-day finds and
## the waterskin numbers.
##
## All data lives in game/world/training.json. The server validates the whole
## file before start, checks the target tiles on the town map, rolls every hit
## and harm number with its own random generator, records target health and
## resets, raises skills and experience, and never reads a hit or harm from a
## client. A target never lowers the player's health.

const CONFIG_PATH := "res://world/training.json"
const STATE_FIELD := "training"
const MAX_FILE_BYTES := 131072
const MAX_RADIUS := 8
const MAX_TARGETS := 8
const MAX_RESET_SECONDS := 3600
const MAX_HEALTH := 1000
const MAX_SPREAD := 50
const MAX_OPEN_SECONDS := 30.0
const MAX_TARGET_LEVEL := 50
const COMBAT_LOG_LINES := 12
const BEAT_IDS := ["light", "heavy", "sweep"]
const TARGET_KINDS := ["dummy", "post"]
const TOP_KEYS := ["note", "radius", "accuracy", "strength", "experience", "skills", "beats", "targets", "items", "waterskin"]
const ACCURACY_KEYS := ["base", "min", "max"]
const STRENGTH_KEYS := ["base", "spread"]
const EXPERIENCE_KEYS := ["per_level"]
const MELEE_KEYS := ["id", "name", "accuracy_per_level", "max_level"]
const TOUGHNESS_KEYS := ["id", "name", "health_per_level", "max_level"]
const BEAT_KEYS := ["name", "accuracy", "strength", "open_seconds"]
const TARGET_KEYS := ["id", "kind", "name", "x", "y", "health", "reset_seconds", "swings_back", "experience", "find_item", "find_count"]
const ITEM_KEYS := ["name", "description"]
const WATERSKIN_KEYS := ["id", "max_charges", "health"]
const PLAIN_REFUSALS := [
	"the server owns the training rolls",
	"that is not on this map",
	"there is no training target here",
	"too far from the training target",
	"no training target in reach",
	"the training target is down",
	"unknown training beat",
	"the waterskin is empty",
	"you do not carry that",
]
## Plain refusal lines.
const SERVER_OWNS_LINE := "the server owns the training rolls"
const WRONG_MAP_LINE := "that is not on this map"
const NO_TRAINING_LINE := "there is no training target here"
const TOO_FAR_LINE := "too far from the training target"
const NO_TARGET_LINE := "no training target in reach"
const TARGET_DOWN_LINE := "the training target is down"
const BAD_BEAT_LINE := "unknown training beat"
const EMPTY_WATERSKIN_LINE := "the waterskin is empty"
const NO_ITEM_LINE := "you do not carry that"

var config: Dictionary = {}
var errors: Array = []
var radius := 2
var targets: Array = []
var by_id: Dictionary = {}
var states: Dictionary = {}
var beats: Dictionary = {}
var items: Dictionary = {}
var item_order: Array = []
var acc_base := 70
var acc_min := 5
var acc_max := 95
var strength_base := 2
var harm_spread := 1
var xp_per_level := 5
var melee_id := "melee"
var melee_name := "PLACEHOLDER: Melee"
var melee_accuracy_per_level := 3
var melee_max_level := 20
var toughness_id := "toughness"
var toughness_name := "PLACEHOLDER: Toughness"
var toughness_health_per_level := 1
var toughness_max_level := 20
var waterskin_id := "item-waterskin"
var waterskin_max_charges := 3
var waterskin_health := 1
var rng := RandomNumberGenerator.new()
var seeded := false


func setup(town_map, path := CONFIG_PATH) -> bool:
	_reset()
	if town_map == null:
		errors.append("training needs the town map")
		return false
	if not FileAccess.file_exists(path):
		errors.append("no training data at " + path)
		return false
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		errors.append("cannot read training data at " + path)
		return false
	if file.get_length() > MAX_FILE_BYTES:
		file.close()
		errors.append("training data at " + path + " is too large")
		return false
	var text := file.get_as_text()
	file.close()
	var json := JSON.new()
	if json.parse(text) != OK:
		errors.append("training data at " + path + " is not valid JSON")
		return false
	var parsed: Variant = json.data
	if typeof(parsed) != TYPE_DICTIONARY:
		errors.append("training data at " + path + " is not a JSON object")
		return false
	config = parsed
	_check_keys(config, TOP_KEYS, "training")
	var raw_note: Variant = config.get("note", null)
	if typeof(raw_note) != TYPE_STRING or String(raw_note).length() > 4000 or not String(raw_note).begins_with("PLACEHOLDER"):
		errors.append("the training note is not a PLACEHOLDER line")
	if not _whole_in_range(config.get("radius", null), 1, MAX_RADIUS):
		errors.append("training radius must be a whole number from 1 to " + str(MAX_RADIUS))
	else:
		radius = int(config.get("radius", 2))
	_load_accuracy(config.get("accuracy", null))
	_load_strength(config.get("strength", null))
	_load_experience(config.get("experience", null))
	_load_skills(config.get("skills", null))
	_load_beats(config.get("beats", null))
	_load_items(config.get("items", null))
	_load_waterskin(config.get("waterskin", null))
	_load_targets(config.get("targets", null), town_map)
	if not errors.is_empty():
		targets = []
		by_id = {}
		return false
	reset_all()
	if not seeded:
		rng.randomize()
	return true


func _reset() -> void:
	config = {}
	errors = []
	radius = 2
	targets = []
	by_id = {}
	states = {}
	beats = {}
	items = {}
	item_order = []
	acc_base = 70
	acc_min = 5
	acc_max = 95
	strength_base = 2
	harm_spread = 1
	xp_per_level = 5
	melee_id = "melee"
	melee_name = "PLACEHOLDER: Melee"
	melee_accuracy_per_level = 3
	melee_max_level = 20
	toughness_id = "toughness"
	toughness_name = "PLACEHOLDER: Toughness"
	toughness_health_per_level = 1
	toughness_max_level = 20
	waterskin_id = "item-waterskin"
	waterskin_max_charges = 3
	waterskin_health = 1
	seeded = false


func _check_keys(data: Dictionary, allowed: Array, context: String) -> void:
	for raw_key: Variant in data:
		if not allowed.has(String(raw_key)):
			errors.append("unknown " + context + " key: " + String(raw_key))


func _plain(text: String, max_length: int) -> bool:
	if text.is_empty() or text.length() > max_length or text.strip_edges() != text:
		return false
	for i in text.length():
		var code := text.unicode_at(i)
		if code < 32 or code == 127:
			return false
	return true


func _whole(raw: Variant) -> int:
	if typeof(raw) == TYPE_INT:
		return int(raw)
	if typeof(raw) == TYPE_FLOAT:
		var value := float(raw)
		if is_finite(value) and value == floorf(value):
			return int(value)
	return -2147483647


func _whole_in_range(raw: Variant, low: int, high: int) -> bool:
	var value := _whole(raw)
	return value != -2147483647 and value >= low and value <= high


func _number(raw: Variant) -> float:
	if typeof(raw) == TYPE_INT or typeof(raw) == TYPE_FLOAT:
		var value := float(raw)
		if is_finite(value):
			return value
	return -1.0


func _load_accuracy(raw: Variant) -> void:
	if typeof(raw) != TYPE_DICTIONARY:
		errors.append("training accuracy must be an object")
		return
	var data: Dictionary = raw
	_check_keys(data, ACCURACY_KEYS, "training accuracy")
	if not _whole_in_range(data.get("base", null), 1, 100):
		errors.append("training accuracy base must be a whole number from 1 to 100")
	else:
		acc_base = int(data.get("base", 70))
	if not _whole_in_range(data.get("min", null), 0, 100):
		errors.append("training accuracy min must be a whole number from 0 to 100")
	else:
		acc_min = int(data.get("min", 5))
	if not _whole_in_range(data.get("max", null), 1, 100):
		errors.append("training accuracy max must be a whole number from 1 to 100")
	else:
		acc_max = int(data.get("max", 95))
	if acc_min > acc_max:
		errors.append("training accuracy min is over max")


func _load_strength(raw: Variant) -> void:
	if typeof(raw) != TYPE_DICTIONARY:
		errors.append("training strength must be an object")
		return
	var data: Dictionary = raw
	_check_keys(data, STRENGTH_KEYS, "training strength")
	if not _whole_in_range(data.get("base", null), 1, 1000):
		errors.append("training strength base must be a whole number from 1 to 1000")
	else:
		strength_base = int(data.get("base", 2))
	if not _whole_in_range(data.get("spread", null), 0, MAX_SPREAD):
		errors.append("training strength spread must be a whole number from 0 to " + str(MAX_SPREAD))
	else:
		harm_spread = int(data.get("spread", 1))


func _load_experience(raw: Variant) -> void:
	if typeof(raw) != TYPE_DICTIONARY:
		errors.append("training experience must be an object")
		return
	var data: Dictionary = raw
	_check_keys(data, EXPERIENCE_KEYS, "training experience")
	if not _whole_in_range(data.get("per_level", null), 1, 100000):
		errors.append("training experience per_level must be a positive whole number")
	else:
		xp_per_level = int(data.get("per_level", 5))


func _load_skills(raw: Variant) -> void:
	if typeof(raw) != TYPE_DICTIONARY:
		errors.append("training skills must be an object")
		return
	var data: Dictionary = raw
	_check_keys(data, ["melee", "toughness"], "training skills")
	var melee_raw: Variant = data.get("melee", null)
	if typeof(melee_raw) != TYPE_DICTIONARY:
		errors.append("training skills need a melee object")
	else:
		var melee: Dictionary = melee_raw
		_check_keys(melee, MELEE_KEYS, "training melee")
		if String(melee.get("id", "")) != "melee":
			errors.append("training melee id must be melee")
		var raw_name: Variant = melee.get("name", null)
		if typeof(raw_name) != TYPE_STRING or not _plain(String(raw_name), 200) or not String(raw_name).begins_with("PLACEHOLDER:"):
			errors.append("training melee name is not a placeholder name")
		else:
			melee_name = String(raw_name)
		if not _whole_in_range(melee.get("accuracy_per_level", null), 0, 50):
			errors.append("training melee accuracy_per_level must be a whole number from 0 to 50")
		else:
			melee_accuracy_per_level = int(melee.get("accuracy_per_level", 3))
		if not _whole_in_range(melee.get("max_level", null), 2, MAX_TARGET_LEVEL):
			errors.append("training melee max_level must be a whole number from 2 to " + str(MAX_TARGET_LEVEL))
		else:
			melee_max_level = int(melee.get("max_level", 20))
	var tough_raw: Variant = data.get("toughness", null)
	if typeof(tough_raw) != TYPE_DICTIONARY:
		errors.append("training skills need a toughness object")
	else:
		var tough: Dictionary = tough_raw
		_check_keys(tough, TOUGHNESS_KEYS, "training toughness")
		if String(tough.get("id", "")) != "toughness":
			errors.append("training toughness id must be toughness")
		var raw_name: Variant = tough.get("name", null)
		if typeof(raw_name) != TYPE_STRING or not _plain(String(raw_name), 200) or not String(raw_name).begins_with("PLACEHOLDER:"):
			errors.append("training toughness name is not a placeholder name")
		else:
			toughness_name = String(raw_name)
		if not _whole_in_range(tough.get("health_per_level", null), 0, 50):
			errors.append("training toughness health_per_level must be a whole number from 0 to 50")
		else:
			toughness_health_per_level = int(tough.get("health_per_level", 1))
		if not _whole_in_range(tough.get("max_level", null), 2, MAX_TARGET_LEVEL):
			errors.append("training toughness max_level must be a whole number from 2 to " + str(MAX_TARGET_LEVEL))
		else:
			toughness_max_level = int(tough.get("max_level", 20))


func _load_beats(raw: Variant) -> void:
	if typeof(raw) != TYPE_DICTIONARY:
		errors.append("training beats must be an object")
		return
	var data: Dictionary = raw
	_check_keys(data, BEAT_IDS, "training beats")
	for beat_id: String in BEAT_IDS:
		var raw_beat: Variant = data.get(beat_id, null)
		if typeof(raw_beat) != TYPE_DICTIONARY:
			errors.append("training has no beat: " + beat_id)
			continue
		var beat: Dictionary = raw_beat
		_check_keys(beat, BEAT_KEYS, "training " + beat_id)
		var raw_name: Variant = beat.get("name", null)
		if typeof(raw_name) != TYPE_STRING or not _plain(String(raw_name), 80):
			errors.append("training beat " + beat_id + " has no plain name")
		if not _whole_in_range(beat.get("accuracy", null), -100, 100):
			errors.append("training beat " + beat_id + " near accuracy must be a whole number from -100 to 100")
		if not _whole_in_range(beat.get("strength", null), -1000, 1000):
			errors.append("training beat " + beat_id + " strength must be a whole number")
		var open_seconds := _number(beat.get("open_seconds", null))
		if open_seconds < 0.0 or open_seconds > MAX_OPEN_SECONDS:
			errors.append("training beat " + beat_id + " open_seconds is out of range")
		beats[beat_id] = {
			"name": String(raw_name) if typeof(raw_name) == TYPE_STRING else beat_id,
			"accuracy": _whole(beat.get("accuracy", 0)),
			"strength": _whole(beat.get("strength", 0)),
			"open_seconds": open_seconds,
		}


func _load_items(raw: Variant) -> void:
	if typeof(raw) != TYPE_DICTIONARY:
		errors.append("training items must be an object")
		return
	var data: Dictionary = raw
	for raw_id: Variant in data:
		var item_id := String(raw_id)
		var raw_item: Variant = data[raw_id]
		if item_id.is_empty() or item_id.length() > 80:
			errors.append("training item id is missing or bad")
			continue
		if typeof(raw_item) != TYPE_DICTIONARY:
			errors.append("training item is not an object: " + item_id)
			continue
		var item: Dictionary = raw_item
		_check_keys(item, ITEM_KEYS, "training item " + item_id)
		var raw_name: Variant = item.get("name", null)
		if typeof(raw_name) != TYPE_STRING or not _plain(String(raw_name), 200) or not String(raw_name).begins_with("PLACEHOLDER:"):
			errors.append("training item " + item_id + " name is not a placeholder name")
		var raw_desc: Variant = item.get("description", null)
		if typeof(raw_desc) != TYPE_STRING or not _plain(String(raw_desc), 400) or not String(raw_desc).begins_with("PLACEHOLDER:"):
			errors.append("training item " + item_id + " description is not a placeholder line")
		items[item_id] = {
			"name": String(raw_name) if typeof(raw_name) == TYPE_STRING else item_id,
			"description": String(raw_desc) if typeof(raw_desc) == TYPE_STRING else "",
		}
		item_order.append(item_id)
	if item_order.is_empty():
		errors.append("training items are empty")


func _load_waterskin(raw: Variant) -> void:
	if typeof(raw) != TYPE_DICTIONARY:
		errors.append("training waterskin must be an object")
		return
	var data: Dictionary = raw
	_check_keys(data, WATERSKIN_KEYS, "training waterskin")
	var raw_id: Variant = data.get("id", null)
	if typeof(raw_id) != TYPE_STRING or not _plain(String(raw_id), 80):
		errors.append("training waterskin id is missing or bad")
	else:
		waterskin_id = String(raw_id)
	if not items.has(waterskin_id):
		errors.append("training waterskin id is not in training items: " + waterskin_id)
	if not _whole_in_range(data.get("max_charges", null), 1, 20):
		errors.append("training waterskin max_charges must be a whole number from 1 to 20")
	else:
		waterskin_max_charges = int(data.get("max_charges", 3))
	if not _whole_in_range(data.get("health", null), 1, 100):
		errors.append("training waterskin health must be a whole number from 1 to 100")
	else:
		waterskin_health = int(data.get("health", 1))


func _load_targets(raw: Variant, town_map) -> void:
	if typeof(raw) != TYPE_ARRAY:
		errors.append("training targets must be an array")
		return
	var list: Array = raw
	if list.is_empty() or list.size() > MAX_TARGETS:
		errors.append("training must have 1 to " + str(MAX_TARGETS) + " targets")
		return
	var used_tiles: Dictionary = {}
	for raw_entry: Variant in list:
		if typeof(raw_entry) != TYPE_DICTIONARY:
			errors.append("training target is not an object")
			continue
		var entry: Dictionary = raw_entry
		_check_keys(entry, TARGET_KEYS, "training target")
		var raw_id: Variant = entry.get("id", null)
		if typeof(raw_id) != TYPE_STRING or not _plain(String(raw_id), 80):
			errors.append("training target id is missing or bad")
			continue
		var target_id := String(raw_id)
		if by_id.has(target_id):
			errors.append("training target id is repeated: " + target_id)
			continue
		var raw_kind: Variant = entry.get("kind", null)
		if typeof(raw_kind) != TYPE_STRING or not TARGET_KINDS.has(String(raw_kind)):
			errors.append("training target has an unknown kind: " + target_id)
		var raw_name: Variant = entry.get("name", null)
		if typeof(raw_name) != TYPE_STRING or not _plain(String(raw_name), 200) or not String(raw_name).begins_with("PLACEHOLDER:"):
			errors.append("training target name is not a placeholder name: " + target_id)
		if not _whole_in_range(entry.get("x", null), 0, 1023) or not _whole_in_range(entry.get("y", null), 0, 1023):
			errors.append("training target needs whole x and y tiles: " + target_id)
			continue
		var tile := Vector2i(int(entry.get("x", -1)), int(entry.get("y", -1)))
		if not town_map.walkable(tile.x, tile.y):
			errors.append("training target tile is not walkable: " + target_id + " " + str(tile))
		if used_tiles.has(tile):
			errors.append("training targets share a tile: " + str(tile))
		used_tiles[tile] = true
		if not _whole_in_range(entry.get("health", null), 1, MAX_HEALTH):
			errors.append("training target health is out of range: " + target_id)
		if not _whole_in_range(entry.get("reset_seconds", null), 1, MAX_RESET_SECONDS):
			errors.append("training target reset_seconds is out of range: " + target_id)
		if typeof(entry.get("swings_back", null)) != TYPE_BOOL:
			errors.append("training target swings_back must be true or false: " + target_id)
		if not _whole_in_range(entry.get("experience", null), 0, 100000):
			errors.append("training target experience must be a whole number: " + target_id)
		var raw_find: Variant = entry.get("find_item", null)
		if typeof(raw_find) != TYPE_STRING or String(raw_find).is_empty():
			errors.append("training target find_item is missing: " + target_id)
		elif not items.has(String(raw_find)):
			errors.append("training target find_item is not in training items: " + target_id + " " + String(raw_find))
		if not _whole_in_range(entry.get("find_count", null), 1, 20):
			errors.append("training target find_count is out of range: " + target_id)
		targets.append(
			{
				"id": target_id,
				"kind": String(entry.get("kind", "dummy")),
				"name": String(entry.get("name", target_id)),
				"x": tile.x,
				"y": tile.y,
				"health": int(entry.get("health", 1)),
				"reset_seconds": int(entry.get("reset_seconds", 20)),
				"swings_back": bool(entry.get("swings_back", false)),
				"experience": int(entry.get("experience", 0)),
				"find_item": String(raw_find) if typeof(raw_find) == TYPE_STRING else "",
				"find_count": maxi(1, _whole(entry.get("find_count", 1))),
			}
		)
		by_id[target_id] = targets[-1]


func reset_all() -> void:
	states = {}
	for raw: Variant in targets:
		var target: Dictionary = raw
		states[String(target["id"])] = {
			"health": int(target["health"]),
			"reset_at": -1.0,
			"damage": 0,
		}


func set_seed(value: int) -> void:
	rng.seed = value
	seeded = true


func refresh(now: float) -> void:
	for raw: Variant in targets:
		var target_id := String((raw as Dictionary)["id"])
		_refresh_one(target_id, now)


func _refresh_one(target_id: String, now: float) -> void:
	if not states.has(target_id) or not by_id.has(target_id):
		return
	var state: Dictionary = states[target_id]
	var target: Dictionary = by_id[target_id]
	var reset_at := float(state.get("reset_at", -1.0))
	if reset_at >= 0.0 and now >= reset_at:
		state["health"] = int(target["health"])
		state["reset_at"] = -1.0


func target_of(target_id: String) -> Dictionary:
	if by_id.has(target_id):
		return by_id[target_id]
	# Accept a target kind or plain name as a friendly alias for the id.
	var wanted := target_id.strip_edges().to_lower()
	for raw: Variant in targets:
		var target: Dictionary = raw
		if String(target.get("kind", "")).to_lower() == wanted:
			return target
		if display_name(String(target.get("name", ""))).to_lower() == wanted:
			return target
	return {}


func gap_to(target: Dictionary, tile: Vector2i) -> int:
	return absi(int(target.get("x", 0)) - tile.x) + absi(int(target.get("y", 0)) - tile.y)


func target_in_reach(target: Dictionary, tile: Vector2i) -> bool:
	return gap_to(target, tile) <= radius


## The normalized training state of one character without changing the
## character. A fresh character reads level 1 in both skills with no uses.
func read_state(character: Dictionary) -> Dictionary:
	var raw: Variant = character.get(STATE_FIELD, {})
	var data: Dictionary = raw if typeof(raw) == TYPE_DICTIONARY else {}
	var melee_raw: Variant = data.get("melee", {})
	var melee_data: Dictionary = melee_raw if typeof(melee_raw) == TYPE_DICTIONARY else {}
	var tough_raw: Variant = data.get("toughness", {})
	var tough_data: Dictionary = tough_raw if typeof(tough_raw) == TYPE_DICTIONARY else {}
	var found: Dictionary = {}
	var found_raw: Variant = data.get("found", {})
	if typeof(found_raw) == TYPE_DICTIONARY:
		for key: Variant in (found_raw as Dictionary):
			var day := int((found_raw as Dictionary)[key])
			if day >= 0:
				found[String(key)] = day
	return {
		"level": maxi(1, int(data.get("level", 1))),
		"experience": maxi(0, int(data.get("experience", 0))),
		"melee":
		{
			"level": clampi(int(melee_data.get("level", 1)), 1, melee_max_level),
			"uses": maxi(0, int(melee_data.get("uses", 0))),
		},
		"toughness":
		{
			"level": clampi(int(tough_data.get("level", 1)), 1, toughness_max_level),
			"uses": maxi(0, int(tough_data.get("uses", 0))),
		},
		"found": found,
	}


func write_state(character: Dictionary, state: Dictionary) -> void:
	character[STATE_FIELD] = state.duplicate(true)


func health_bonus_for(character: Dictionary) -> int:
	var state := read_state(character)
	return health_bonus(state)


func health_bonus(state: Dictionary) -> int:
	var level := int((state.get("toughness", {}) as Dictionary).get("level", 1))
	return maxi(0, level - 1) * toughness_health_per_level


func melee_bonus(state: Dictionary) -> int:
	var level := int((state.get("melee", {}) as Dictionary).get("level", 1))
	return maxi(0, level - 1) * melee_accuracy_per_level


func accuracy_stat(state: Dictionary, beat_id := "light") -> int:
	var beat: Dictionary = beats.get(beat_id, {})
	var value := acc_base + melee_bonus(state) + int(beat.get("accuracy", 0))
	return clampi(value, acc_min, acc_max)


func need_for(level: int) -> int:
	return maxi(1, xp_per_level * maxi(1, level))


func harm_bounds(beat_id: String) -> Array:
	var beat: Dictionary = beats.get(beat_id, {})
	var center := strength_base + int(beat.get("strength", 0))
	var low := maxi(1, center - harm_spread)
	var high := maxi(1, center + harm_spread)
	return [low, high]


static func display_name(raw: String) -> String:
	var text := raw.strip_edges()
	if text.begins_with("PLACEHOLDER:"):
		text = text.substr("PLACEHOLDER:".length()).strip_edges()
	return text


static func line_name(raw: String) -> String:
	return display_name(raw).to_lower()


## Resolves one beat on the server. Returns a result with plain log lines and
## the state changes; it never changes player health and never reads a client
## roll. A sweep rolls once and hits every active target in reach.
func strike(
	character: Dictionary,
	player_tile: Vector2i,
	beat_id: String,
	target_id: String,
	now: float,
	day: int
) -> Dictionary:
	if not beats.has(beat_id):
		return {"ok": false, "line": BAD_BEAT_LINE}
	refresh(now)
	var state := read_state(character)
	var in_reach: Array = []
	var any_in_reach := false
	for raw: Variant in targets:
		var target: Dictionary = raw
		if not target_in_reach(target, player_tile):
			continue
		any_in_reach = true
		var t_state: Dictionary = states[String(target["id"])]
		if int(t_state.get("health", 0)) > 0:
			in_reach.append(target)
	if not any_in_reach:
		return {"ok": false, "line": TOO_FAR_LINE}
	if in_reach.is_empty():
		return {"ok": false, "line": TARGET_DOWN_LINE}
	var chosen: Array = []
	if beat_id == "sweep":
		chosen = in_reach
	else:
		if not target_id.is_empty():
			var wanted := target_of(target_id)
			if wanted.is_empty():
				return {"ok": false, "line": NO_TARGET_LINE}
			if not target_in_reach(wanted, player_tile):
				return {"ok": false, "line": TOO_FAR_LINE}
			var want_state: Dictionary = states[target_id]
			if int(want_state.get("health", 0)) <= 0:
				return {"ok": false, "line": TARGET_DOWN_LINE}
			chosen = [wanted]
		else:
			var best_gap := 9999
			for raw: Variant in in_reach:
				var target: Dictionary = raw
				var gap := gap_to(target, player_tile)
				if gap < best_gap:
					best_gap = gap
					chosen = [target]
	var beat: Dictionary = beats[beat_id]
	var chance := accuracy_stat(state, beat_id)
	var lines: Array = []
	var results: Array = []
	var found: Array = []
	var beaten_any := false
	var melee_rose := false
	var toughness_rose := false
	var xp_gained := 0
	var sweep_roll := rng.randi_range(1, 100)
	var sweep_hit := sweep_roll <= chance
	for raw: Variant in chosen:
		var target: Dictionary = raw
		var tid := String(target["id"])
		var t_state: Dictionary = states[tid]
		var name_line := line_name(String(target["name"]))
		var hit := sweep_hit if beat_id == "sweep" else rng.randi_range(1, 100) <= chance
		if not hit:
			lines.append("You miss the " + name_line)
			results.append(
				{"id": tid, "name": String(target["name"]), "hit": false, "harm": 0, "health": int(t_state["health"])}
			)
			continue
		var bounds := harm_bounds(beat_id)
		var harm := clampi(
			strength_base + int(beat.get("strength", 0)) + rng.randi_range(-harm_spread, harm_spread),
			int(bounds[0]),
			int(bounds[1])
		)
		var before := int(t_state["health"])
		var after := maxi(0, before - harm)
		t_state["health"] = after
		t_state["damage"] = int(t_state.get("damage", 0)) + (before - after)
		t_state["reset_at"] = now + float(target.get("reset_seconds", 20))
		lines.append(
			"You hit the " + name_line + " with a " + String(beat.get("name", beat_id)) + " for " + str(before - after) + "."
		)
		var melee: Dictionary = state["melee"]
		melee["uses"] = int(melee.get("uses", 0)) + 1
		if int(melee.get("level", 1)) < melee_max_level:
			melee["level"] = int(melee.get("level", 1)) + 1
			melee_rose = true
		# Once per target per day, the first landed hit finds something.
		var item_id := String(target.get("find_item", ""))
		if not item_id.is_empty() and not found_has(state, tid, day):
			state["found"][tid] = day
			var found_count := maxi(1, int(target.get("find_count", 1)))
			found.append({"target": tid, "item": item_id, "count": found_count})
			var found_def: Dictionary = items.get(item_id, {})
			lines.append(
				"You find " + String(found_def.get("name", item_id)) + " x" + str(found_count) + ": " + String(found_def.get("description", ""))
			)
		var beaten := after <= 0
		results.append({"id": tid, "name": String(target["name"]), "hit": true, "harm": before - after, "health": after, "beaten": beaten})
		if beaten:
			beaten_any = true
			xp_gained += int(target.get("experience", 0))
			lines.append("You beat the " + name_line + ".")
	var swung := false
	for raw: Variant in chosen:
		var target: Dictionary = raw
		if bool(target.get("swings_back", false)):
			swung = true
			break
	if swung:
		var tough: Dictionary = state["toughness"]
		tough["uses"] = int(tough.get("uses", 0)) + 1
		if int(tough.get("level", 1)) < toughness_max_level:
			tough["level"] = int(tough.get("level", 1)) + 1
			toughness_rose = true
		var swing_name := ""
		for raw: Variant in chosen:
			var target: Dictionary = raw
			if bool(target.get("swings_back", false)):
				swing_name = line_name(String(target["name"]))
				break
		lines.append("The " + swing_name + " swings back; you brace and take no harm.")
	if melee_rose:
		lines.append(melee_name + " rises to level " + str(int((state["melee"] as Dictionary).get("level", 1))) + ".")
	if toughness_rose:
		lines.append(toughness_name + " rises to level " + str(int((state["toughness"] as Dictionary).get("level", 1))) + ".")
	var level_rose := false
	if xp_gained > 0:
		state["experience"] = int(state.get("experience", 0)) + xp_gained
		lines.append("You gain " + str(xp_gained) + " training experience.")
		while int(state["experience"]) >= need_for(int(state["level"])):
			state["experience"] = int(state["experience"]) - need_for(int(state["level"]))
			state["level"] = int(state["level"]) + 1
			level_rose = true
			lines.append("Training level " + str(int(state["level"])) + ".")
	write_state(character, state)
	return {
		"ok": true,
		"beat": beat_id,
		"accuracy": chance,
		"lines": lines,
		"targets": results,
		"found": found,
		"beaten": beaten_any,
		"melee_rose": melee_rose,
		"toughness_rose": toughness_rose,
		"hit_back": swung,
		"xp_gained": xp_gained,
		"level_rose": level_rose,
		"level": int(state["level"]),
		"open_seconds": float(beat.get("open_seconds", 0.0)),
	}


func found_has(state: Dictionary, target_id: String, day: int) -> bool:
	var found: Dictionary = state.get("found", {})
	return found.has(target_id) and int(found.get(target_id, -1)) == day


func skill_lines(state: Dictionary) -> Array:
	var melee: Dictionary = state.get("melee", {})
	var tough: Dictionary = state.get("toughness", {})
	return [
		"%s: level %d, %d uses, accuracy %d%%" % [melee_name, int(melee.get("level", 1)), int(melee.get("uses", 0)), acc_base + melee_bonus(state)],
		"%s: level %d, %d uses, health +%d" % [toughness_name, int(tough.get("level", 1)), int(tough.get("uses", 0)), health_bonus(state)],
	]


## The public training view for one character. Only plain fields go out; the
## random generator state and raw character fields never reach the client.
func view_state(
	character: Dictionary,
	inventory: Array,
	player: Dictionary,
	now: float,
	day: int,
	is_town: bool
) -> Dictionary:
	refresh(now)
	var state := read_state(character)
	var target_rows: Array = []
	if is_town:
		for raw: Variant in targets:
			var target: Dictionary = raw
			var tid := String(target["id"])
			var t_state: Dictionary = states[tid]
			var health := int(t_state.get("health", 0))
			var health_max := int(target.get("health", 1))
			var reset_in := 0
			var reset_at := float(t_state.get("reset_at", -1.0))
			if health < health_max and reset_at >= 0.0:
				reset_in = maxi(0, int(ceil(reset_at - now)))
			target_rows.append(
				{
					"id": tid,
					"kind": String(target.get("kind", "")),
					"name": String(target.get("name", "")),
					"x": int(target.get("x", 0)),
					"y": int(target.get("y", 0)),
					"health": health,
					"health_max": health_max,
					"active": health > 0,
					"reset_seconds": int(target.get("reset_seconds", 0)),
					"reset_in": reset_in,
					"swings_back": bool(target.get("swings_back", false)),
					"damage": int(t_state.get("damage", 0)),
				}
			)
	var skill_rows: Array = []
	var lines := skill_lines(state)
	var melee: Dictionary = state["melee"]
	var tough: Dictionary = state["toughness"]
	skill_rows.append(
		{
			"id": melee_id,
			"name": melee_name,
			"level": int(melee.get("level", 1)),
			"uses": int(melee.get("uses", 0)),
			"accuracy_bonus": melee_bonus(state),
			"line": lines[0],
		}
	)
	skill_rows.append(
		{
			"id": toughness_id,
			"name": toughness_name,
			"level": int(tough.get("level", 1)),
			"uses": int(tough.get("uses", 0)),
			"health_bonus": health_bonus(state),
			"line": lines[1],
		}
	)
	var counts: Dictionary = {}
	for raw_item: Variant in inventory:
		var item_id := String(raw_item)
		counts[item_id] = int(counts.get(item_id, 0)) + 1
	var inv_rows: Array = []
	for item_id: String in item_order:
		var count := int(counts.get(item_id, 0))
		if count <= 0:
			continue
		var def: Dictionary = items.get(item_id, {})
		inv_rows.append(
			{
				"id": item_id,
				"name": String(def.get("name", item_id)),
				"count": count,
				"description": String(def.get("description", "")),
			}
		)
	var open_until := float(player.get("training_open_until", 0.0))
	var beat_rows: Dictionary = {}
	for beat_id: String in BEAT_IDS:
		var beat: Dictionary = beats.get(beat_id, {})
		var bounds := harm_bounds(beat_id)
		beat_rows[beat_id] = {
			"name": String(beat.get("name", beat_id)),
			"accuracy": int(beat.get("accuracy", 0)),
			"strength": int(beat.get("strength", 0)),
			"open_seconds": float(beat.get("open_seconds", 0.0)),
			"harm_min": int(bounds[0]),
			"harm_max": int(bounds[1]),
		}
	var defs: Dictionary = {}
	for item_id: Variant in items:
		defs[String(item_id)] = (items[item_id] as Dictionary).duplicate(true)
	var waterskin_name := String((items.get(waterskin_id, {}) as Dictionary).get("name", waterskin_id))
	var waterskin_desc := String((items.get(waterskin_id, {}) as Dictionary).get("description", ""))
	var log_raw: Variant = player.get("training_log", [])
	var combat_log: Array = log_raw.duplicate() if typeof(log_raw) == TYPE_ARRAY else []
	return {
		"radius": radius,
		"targets": target_rows,
		"beats": beat_rows,
		"stats":
		{
			"accuracy": clampi(acc_base + melee_bonus(state), acc_min, acc_max),
			"strength": strength_base,
			"spread": harm_spread,
			"melee_level": int(melee.get("level", 1)),
			"toughness_level": int(tough.get("level", 1)),
			"accuracy_bonus": melee_bonus(state),
			"health_bonus": health_bonus(state),
			"level": int(state.get("level", 1)),
			"experience": int(state.get("experience", 0)),
			"experience_needed": need_for(int(state.get("level", 1))),
		},
		"skills": skill_rows,
		"skill_lines": lines,
		"level": int(state.get("level", 1)),
		"experience": int(state.get("experience", 0)),
		"experience_needed": need_for(int(state.get("level", 1))),
		"inventory": inv_rows,
		"items": defs,
		"waterskin":
		{
			"id": waterskin_id,
			"name": waterskin_name,
			"description": waterskin_desc,
			"charges": int(counts.get(waterskin_id, 0)),
			"max_charges": waterskin_max_charges,
			"health": waterskin_health,
			"item": waterskin_id,
		},
		"open_seconds": maxf(0.0, open_until - now),
		"open_until": open_until,
		"combat_log": combat_log,
	}
