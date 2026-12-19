extends RefCounted
## Server-owned recurring world event schedule from game/world/events.json.
##
## Everything here is driven by the server clock in total minutes from day 1,
## 00:00. An event is active only inside one of its own windows, so a restart
## rebuilds the exact active and next state from the clock alone. Overlapping
## events stay separate and all their effects apply. A malformed data file
## appends clear errors and never leaves a half-loaded schedule.
##
## The client receives only the general schedule in the view: the active
## events and the next event with its time. There is no per-player event
## progress in this piece.

const CONFIG_PATH := "res://world/events.json"
const STATE_NAME := "event_state.json"
const JOIN_STATE_NAME := "event_join_state.json"
const MIN_EVENT_MINUTE := 6 * 60
const MAX_EVENT_MINUTE := 22 * 60
const MAX_LINE_LENGTH := 240
const MAX_JOIN_COUNT := 10
const MAX_FILE_BYTES := 262144
const MAX_EVENTS := 128
const MAX_WINDOWS := 32
const MAX_EFFECTS := 16
const MAX_ID_LENGTH := 80
const MAX_NAME_LENGTH := 200
const MAX_DESCRIPTION_LENGTH := 1000
const MAX_LEAD_MINUTES := 10080
const MAX_EVENT_DAY := 36500
const MAX_HEALTH_PER_TICK := 1000
const MAX_COOLDOWN_CUT_SECONDS := 3600.0
const MAX_GATHER_COUNT := 999
const MAX_TILE_COORDINATE := 1023
const MAX_WHOLE := 1000000000
const TOP_KEYS := ["note", "announce_before_minutes", "events"]
const EVENT_KEYS := [
	"id", "name", "description", "kind", "place", "hour", "minute", "length", "line", "join", "windows", "effects"
]
const JOIN_ITEM_KEYS := ["kind", "item", "count"]
const JOIN_SKILL_KEYS := ["kind", "skill"]
const WINDOW_KEYS := ["type", "start", "end", "day"]
const EFFECT_KEYS := {
	"market_extra_hours": ["kind"],
	"rest_bonus": ["kind", "health_per_tick"],
	"work_bonus": ["kind", "cooldown_cut_seconds"],
	"extra_creature_spawn": ["kind", "creature_kind", "x", "y"],
	"gather_node": ["kind", "item", "count", "x", "y"],
}
const MINUTES_PER_DAY := 1440
const DEFAULT_ANNOUNCE_BEFORE_MINUTES := 30
const ANNOUNCE_FROM := "world"
const WINDOW_KINDS := ["daily", "weekly", "one_off"]
const EVENT_KINDS := ["town", "rest", "work", "wild", "gather"]
const JOIN_KINDS := ["item", "skill"]
const EFFECT_KINDS := [
	"market_extra_hours",
	"extra_creature_spawn",
	"rest_bonus",
	"work_bonus",
	"gather_node",
]

var config: Dictionary = {}
var entries: Array = []
var announce_before_minutes := DEFAULT_ANNOUNCE_BEFORE_MINUTES
var errors: Array = []
var _announced_before: Dictionary = {}
var _announced_start: Dictionary = {}


## Reads and checks the whole schedule. Returns false with `errors` on any
## missing or malformed field instead of keeping a partial schedule.
func setup(path := CONFIG_PATH) -> bool:
	config = {}
	entries = []
	errors = []
	_announced_before = {}
	_announced_start = {}
	announce_before_minutes = DEFAULT_ANNOUNCE_BEFORE_MINUTES
	if not FileAccess.file_exists(path):
		errors.append("no event schedule data at " + path)
		return false
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		errors.append("cannot read event schedule data at " + path)
		return false
	if file.get_length() > MAX_FILE_BYTES:
		file.close()
		errors.append("event schedule data at " + path + " is too large")
		return false
	var text := file.get_as_text()
	file.close()
	if text.is_empty():
		errors.append("no event schedule data at " + path)
		return false
	var json := JSON.new()
	if json.parse(text) != OK:
		errors.append("event schedule data at " + path + " is not valid JSON: " + json.get_error_message())
		return false
	var parsed: Variant = json.data
	if typeof(parsed) != TYPE_DICTIONARY:
		errors.append("event schedule data at " + path + " is not a JSON object")
		return false
	config = parsed
	_check_keys(config, TOP_KEYS, "event schedule")
	var raw_note: Variant = config.get("note", null)
	if typeof(raw_note) != TYPE_STRING or String(raw_note).length() > 4000 or not String(raw_note).begins_with("PLACEHOLDER:"):
		errors.append("the event schedule note is not a PLACEHOLDER line")
	var lead_raw: Variant = config.get("announce_before_minutes", null)
	if not _is_whole_in_range(lead_raw, 1, MAX_LEAD_MINUTES):
		errors.append("event schedule announce_before_minutes must be a positive whole number up to " + str(MAX_LEAD_MINUTES))
	else:
		announce_before_minutes = int(lead_raw)
	var raw_events: Variant = config.get("events", null)
	if typeof(raw_events) != TYPE_ARRAY:
		errors.append("event schedule data has no events array")
		return false
	var list: Array = raw_events
	if list.is_empty():
		errors.append("event schedule data has no event entries")
		return false
	if list.size() > MAX_EVENTS:
		errors.append("event schedule data has too many event entries: " + str(list.size()))
	var seen_ids: Dictionary = {}
	for raw_index in list.size():
		var raw_event: Variant = list[raw_index]
		if typeof(raw_event) != TYPE_DICTIONARY:
			errors.append("event entry #" + str(raw_index) + " is not an object")
			continue
		var event: Dictionary = raw_event
		var raw_id: Variant = event.get("id", null)
		if typeof(raw_id) != TYPE_STRING:
			errors.append("event entry #" + str(raw_index) + " has a bad id")
			continue
		var event_id := String(raw_id).strip_edges()
		if event_id.is_empty() or not _plain_text(event_id, MAX_ID_LENGTH):
			errors.append("event entry #" + str(raw_index) + " has a bad id")
			continue
		if seen_ids.has(event_id):
			errors.append("the event id is repeated: " + event_id)
			continue
		seen_ids[event_id] = true
		_check_keys(event, EVENT_KEYS, "event " + event_id)
		var raw_name: Variant = event.get("name", null)
		if typeof(raw_name) != TYPE_STRING or not _plain_text(String(raw_name), MAX_NAME_LENGTH) or not String(raw_name).begins_with("PLACEHOLDER:"):
			errors.append("the event name is not a placeholder: " + event_id)
		var raw_description: Variant = event.get("description", null)
		if typeof(raw_description) != TYPE_STRING or not _plain_text(String(raw_description), MAX_DESCRIPTION_LENGTH) or not String(raw_description).begins_with("PLACEHOLDER:"):
			errors.append("the event description is not a placeholder: " + event_id)
		var raw_kind: Variant = event.get("kind", null)
		var event_kind := String(raw_kind).strip_edges() if typeof(raw_kind) == TYPE_STRING else ""
		if event_kind.is_empty() or not _plain_text(event_kind, 64):
			errors.append("the event entry has no kind: " + event_id)
		elif not EVENT_KINDS.has(event_kind):
			errors.append("the event kind is unknown: " + event_id + " " + event_kind)
		var place_id := ""
		var raw_place: Variant = event.get("place", null)
		if typeof(raw_place) != TYPE_STRING or not _safe_id(String(raw_place).strip_edges(), MAX_ID_LENGTH):
			errors.append("the event entry has no plain place id: " + event_id)
		else:
			place_id = String(raw_place).strip_edges()
		var start_minute := -1
		var hour_ok := _is_whole_in_range(event.get("hour", null), 6, 21)
		var minute_ok := _is_whole_in_range(event.get("minute", null), 0, 59)
		if not hour_ok:
			errors.append("the event hour must be 6 to 21: " + event_id)
		if not minute_ok:
			errors.append("the event minute must be 0 to 59: " + event_id)
		var length_ok := _is_whole_in_range(event.get("length", null), 1, MAX_EVENT_MINUTE - MIN_EVENT_MINUTE)
		if not length_ok:
			errors.append("the event length must be whole minutes from 1 to " + str(MAX_EVENT_MINUTE - MIN_EVENT_MINUTE) + ": " + event_id)
		if hour_ok and minute_ok:
			start_minute = int(event.get("hour", 0)) * 60 + int(event.get("minute", 0))
			if start_minute < MIN_EVENT_MINUTE or start_minute >= MAX_EVENT_MINUTE:
				errors.append("the event start is outside 06:00 to 22:00: " + event_id)
			elif length_ok and start_minute + int(event.get("length", 0)) > MAX_EVENT_MINUTE:
				errors.append("the event end is after 22:00: " + event_id)
		var raw_line: Variant = event.get("line", null)
		if typeof(raw_line) != TYPE_STRING or not _plain_text(String(raw_line).strip_edges(), MAX_LINE_LENGTH):
			errors.append("the event line is missing or too long: " + event_id)
		_validate_join(event_id, event.get("join", null))
		var windows: Variant = event.get("windows", null)
		if typeof(windows) != TYPE_ARRAY or (windows as Array).is_empty():
			errors.append("the event entry has no windows: " + event_id)
		elif (windows as Array).size() > MAX_WINDOWS:
			errors.append("the event entry has too many windows: " + event_id)
		else:
			var expected_length := int(event.get("length", 0)) if length_ok else 0
			for raw_window: Variant in windows:
				_validate_window(event_id, raw_window, start_minute, expected_length)
		var effects: Variant = event.get("effects", null)
		if typeof(effects) != TYPE_ARRAY or (effects as Array).is_empty():
			errors.append("the event entry has no effects: " + event_id)
		elif (effects as Array).size() > MAX_EFFECTS:
			errors.append("the event entry has too many effects: " + event_id)
		else:
			for raw_effect: Variant in effects:
				_validate_effect(event_id, raw_effect)
		if not errors.is_empty():
			continue
		entries.append(event.duplicate(true))
	if entries.is_empty() and errors.is_empty():
		errors.append("event schedule data has no valid event entry")
	if not errors.is_empty():
		entries = []
		return false
	return true


func _check_keys(data: Dictionary, allowed: Array, context: String) -> void:
	for raw_key: Variant in data:
		var key := String(raw_key)
		if not allowed.has(key):
			errors.append("unknown " + context + " key: " + key)


func _plain_text(text: String, max_length: int) -> bool:
	if text.is_empty() or text.length() > max_length:
		return false
	for i in text.length():
		var code := text.unicode_at(i)
		if code < 32 or code == 127:
			return false
	return true


func _is_whole_in_range(raw: Variant, low: int, high: int) -> bool:
	if typeof(raw) == TYPE_INT:
		return int(raw) >= low and int(raw) <= high
	if typeof(raw) == TYPE_FLOAT:
		var value := float(raw)
		return is_finite(value) and value == floorf(value) and value >= float(low) and value <= float(high)
	return false


func _is_whole_number(raw: Variant) -> bool:
	return _is_whole_in_range(raw, -MAX_WHOLE, MAX_WHOLE)


func _safe_id(text: String, max_length: int) -> bool:
	if text.is_empty() or text.length() > max_length:
		return false
	for i in text.length():
		var code := text.unicode_at(i)
		if not ((code >= 97 and code <= 122) or (code >= 48 and code <= 57) or code == 95):
			return false
	return true


func _validate_join(event_id: String, raw_join: Variant) -> void:
	if typeof(raw_join) != TYPE_DICTIONARY:
		errors.append("the event join result is not an object: " + event_id)
		return
	var join: Dictionary = raw_join
	var raw_kind: Variant = join.get("kind", null)
	var join_kind := String(raw_kind).strip_edges() if typeof(raw_kind) == TYPE_STRING else ""
	if not JOIN_KINDS.has(join_kind):
		errors.append("the event join kind is unknown: " + event_id + " " + join_kind)
		return
	if join_kind == "item":
		_check_keys(join, JOIN_ITEM_KEYS, "event join " + event_id)
		var raw_item: Variant = join.get("item", null)
		if typeof(raw_item) != TYPE_STRING or not _plain_text(String(raw_item).strip_edges(), MAX_ID_LENGTH):
			errors.append("the event join needs an item: " + event_id)
		if not _is_whole_in_range(join.get("count", null), 1, MAX_JOIN_COUNT):
			errors.append("the event join count must be 1 to " + str(MAX_JOIN_COUNT) + ": " + event_id)
	else:
		_check_keys(join, JOIN_SKILL_KEYS, "event join " + event_id)
		var raw_skill: Variant = join.get("skill", null)
		if typeof(raw_skill) != TYPE_STRING or not _plain_text(String(raw_skill).strip_edges(), MAX_ID_LENGTH):
			errors.append("the event join needs a skill: " + event_id)


func _parse_time(raw: Variant) -> int:
	if typeof(raw) != TYPE_STRING:
		return -1
	var parts := String(raw).split(":")
	if parts.size() != 2:
		return -1
	if not parts[0].is_valid_int() or not parts[1].is_valid_int():
		return -1
	var hour_value := int(parts[0])
	var minute_value := int(parts[1])
	if hour_value < 0 or hour_value > 23 or minute_value < 0 or minute_value > 59:
		return -1
	return hour_value * 60 + minute_value


func _validate_window(event_id: String, raw_window: Variant, expected_start := -1, expected_length := 0) -> void:
	if typeof(raw_window) != TYPE_DICTIONARY:
		errors.append("an event window is not an object: " + event_id)
		return
	var window: Dictionary = raw_window
	_check_keys(window, WINDOW_KEYS, "event window " + event_id)
	var raw_kind: Variant = window.get("type", null)
	var window_kind := String(raw_kind).strip_edges() if typeof(raw_kind) == TYPE_STRING else ""
	if not WINDOW_KINDS.has(window_kind):
		errors.append("the event window type is unknown: " + event_id + " " + window_kind)
		return
	var start := _parse_time(window.get("start", null))
	var stop := _parse_time(window.get("end", null))
	if start < 0:
		errors.append("the event window has a bad start time: " + event_id)
	if stop < 0:
		errors.append("the event window has a bad end time: " + event_id)
	if start >= 0 and stop >= 0 and stop <= start:
		errors.append("the event window end must be after start: " + event_id)
	elif start >= 0 and stop >= 0:
		if expected_start >= 0 and start != expected_start:
			errors.append("the event window start does not match hour and minute: " + event_id)
		if expected_length > 0 and stop - start != expected_length:
			errors.append("the event window length does not match length: " + event_id)
	if window_kind == "weekly":
		var day_raw: Variant = window.get("day", null)
		if not _is_whole_in_range(day_raw, 1, 7):
			errors.append("the weekly event window needs a day from 1 to 7: " + event_id)
	elif window_kind == "one_off":
		var day_raw: Variant = window.get("day", null)
		if not _is_whole_in_range(day_raw, 1, MAX_EVENT_DAY):
			errors.append("the one_off event window needs a game day from 1 to " + str(MAX_EVENT_DAY) + ": " + event_id)
	elif window.has("day"):
		errors.append("a daily event window takes no day: " + event_id)


func _validate_effect(event_id: String, raw_effect: Variant) -> void:
	if typeof(raw_effect) != TYPE_DICTIONARY:
		errors.append("an event effect is not an object: " + event_id)
		return
	var effect: Dictionary = raw_effect
	var raw_kind: Variant = effect.get("kind", null)
	var effect_kind := String(raw_kind).strip_edges() if typeof(raw_kind) == TYPE_STRING else ""
	if not EFFECT_KINDS.has(effect_kind):
		errors.append("the event effect kind is unknown: " + event_id + " " + effect_kind)
		return
	_check_keys(effect, EFFECT_KEYS[effect_kind], "event effect " + event_id)
	match effect_kind:
		"rest_bonus":
			if not _is_whole_in_range(effect.get("health_per_tick", null), 1, MAX_HEALTH_PER_TICK):
				errors.append("event rest_bonus needs a positive whole health_per_tick up to " + str(MAX_HEALTH_PER_TICK) + ": " + event_id)
		"work_bonus":
			var cut: Variant = effect.get("cooldown_cut_seconds", null)
			if typeof(cut) != TYPE_INT and typeof(cut) != TYPE_FLOAT:
				errors.append("event work_bonus needs a cooldown_cut_seconds number: " + event_id)
			elif not is_finite(float(cut)) or float(cut) < 0.0 or float(cut) > MAX_COOLDOWN_CUT_SECONDS:
				errors.append("event work_bonus cooldown_cut_seconds must be from 0 to " + str(MAX_COOLDOWN_CUT_SECONDS) + ": " + event_id)
		"extra_creature_spawn":
			var raw_creature: Variant = effect.get("creature_kind", null)
			if typeof(raw_creature) != TYPE_STRING or String(raw_creature).strip_edges().is_empty() or not _plain_text(String(raw_creature).strip_edges(), MAX_ID_LENGTH):
				errors.append("event extra_creature_spawn needs a creature_kind: " + event_id)
			_validate_tile(event_id, effect, "extra_creature_spawn")
		"gather_node":
			var raw_item: Variant = effect.get("item", null)
			if typeof(raw_item) != TYPE_STRING or String(raw_item).strip_edges().is_empty() or not _plain_text(String(raw_item).strip_edges(), MAX_ID_LENGTH):
				errors.append("event gather_node needs an item: " + event_id)
			if not _is_whole_in_range(effect.get("count", null), 1, MAX_GATHER_COUNT):
				errors.append("event gather_node needs a positive whole count up to " + str(MAX_GATHER_COUNT) + ": " + event_id)
			_validate_tile(event_id, effect, "gather_node")


func _validate_tile(event_id: String, effect: Dictionary, effect_kind: String) -> void:
	if not _is_whole_in_range(effect.get("x", null), 0, MAX_TILE_COORDINATE):
		errors.append("event " + effect_kind + " needs a whole x tile 0 or more: " + event_id)
	if not _is_whole_in_range(effect.get("y", null), 0, MAX_TILE_COORDINATE):
		errors.append("event " + effect_kind + " needs a whole y tile 0 or more: " + event_id)


## Marks the current active starts and already-due schedule notices as sent, so
## a restart mid-event restores state without repeating old announcements.
func prime(total_minutes: int) -> void:
	_announced_before = {}
	_announced_start = {}
	for event: Dictionary in entries:
		var event_id := String(event.get("id", ""))
		var windows: Array = event.get("windows", [])
		for index in windows.size():
			var window: Dictionary = windows[index]
			var span := _active_span(window, total_minutes)
			if span.size() == 2:
				_announced_start[_occurrence_key(event_id, index, int(span[0]))] = true
			var next_start := _next_start(window, total_minutes)
			if next_start >= 0 and next_start - total_minutes <= announce_before_minutes:
				_announced_before[_occurrence_key(event_id, index, next_start)] = true


## Moves the event clock to `total_minutes` and returns any plain say events
## that are now due, for the existing server announcement/chat delivery path.
func advance(total_minutes: int) -> Array:
	var out: Array = []
	for event: Dictionary in entries:
		var event_id := String(event.get("id", ""))
		var windows: Array = event.get("windows", [])
		for index in windows.size():
			var window: Dictionary = windows[index]
			var span := _active_span(window, total_minutes)
			if span.is_empty():
				var next_start := _next_start(window, total_minutes)
				if next_start < 0 or next_start - total_minutes > announce_before_minutes:
					continue
				var before_key := _occurrence_key(event_id, index, next_start)
				if _announced_before.has(before_key):
					continue
				_announced_before[before_key] = true
				out.append(
					_say_line(
						String(event.get("name", event_id))
						+ " starts at "
						+ clock_text(next_start)
						+ "."
					)
				)
				continue
			var start_total := int(span[0])
			var start_key := _occurrence_key(event_id, index, start_total)
			if _announced_start.has(start_key):
				continue
			_announced_start[start_key] = true
			out.append(
				_say_line(
					String(event.get("name", event_id))
					+ " has started. "
					+ String(event.get("description", ""))
				)
			)
	return out


func _say_line(text: String) -> Dictionary:
	return {"type": "say", "from": ANNOUNCE_FROM, "text": text}


func _occurrence_key(event_id: String, window_index: int, start_total: int) -> String:
	return event_id + "|" + str(window_index) + "|" + str(start_total)


## Plain active events at this clock minute. Each entry holds only schedule
## data, never a player name or per-player progress.
func active_events(total_minutes: int) -> Array:
	var out: Array = []
	for event: Dictionary in entries:
		var has_active := false
		var windows: Array = event.get("windows", [])
		var active_spans: Array = []
		for window: Dictionary in windows:
			var span := _active_span(window, total_minutes)
			if span.size() == 2:
				has_active = true
				active_spans.append({"from": int(span[0]), "to": int(span[1])})
		if not has_active:
			continue
		out.append(
			{
				"id": String(event.get("id", "")),
				"name": String(event.get("name", "")),
				"description": String(event.get("description", "")),
				"kind": String(event.get("kind", "")),
				"place": String(event.get("place", "")),
				"line": String(event.get("line", "")),
				"hour": int(event.get("hour", 0)),
				"minute": int(event.get("minute", 0)),
				"length": int(event.get("length", 0)),
				"effects": (event.get("effects", []) as Array).duplicate(true),
				"spans": active_spans,
			}
		)
	return out


## The next event start strictly after this clock minute, or {}.
func next_event(total_minutes: int) -> Dictionary:
	var best_start := -1
	var best: Dictionary = {}
	for event: Dictionary in entries:
		var windows: Array = event.get("windows", [])
		for window: Dictionary in windows:
			var start_total := _next_start(window, total_minutes)
			if start_total < 0:
				continue
			if best_start >= 0 and start_total >= best_start:
				continue
			best_start = start_total
			best = {
				"id": String(event.get("id", "")),
				"name": String(event.get("name", "")),
				"description": String(event.get("description", "")),
				"kind": String(event.get("kind", "")),
				"place": String(event.get("place", "")),
				"line": String(event.get("line", "")),
				"hour": int(event.get("hour", 0)),
				"minute": int(event.get("minute", 0)),
				"length": int(event.get("length", 0)),
				"start_day": start_total / MINUTES_PER_DAY + 1,
				"start_minute": start_total % MINUTES_PER_DAY,
				"starts_at": clock_text(start_total),
				"in_minutes": start_total - total_minutes,
			}
	return best


## The one event that is on now in one place, or {} when none is on. The same
## time and place always give the same answer: earliest active start first,
## then schedule order. The answer carries the public event fields plus the
## occurrence key used for the once-per-player join state.
func current_at(day: int, minute: int, place: String) -> Dictionary:
	var total := (maxi(1, day) - 1) * MINUTES_PER_DAY + clampi(minute, 0, MINUTES_PER_DAY - 1)
	return current_event(total, place)


## The one event that is on at this absolute clock minute in one place, or {}.
func current_event(total_minutes: int, place: String) -> Dictionary:
	var best_start := -1
	var best_end := -1
	var best: Dictionary = {}
	for event: Dictionary in entries:
		if String(event.get("place", "")) != place:
			continue
		for raw_window: Variant in event.get("windows", []):
			if typeof(raw_window) != TYPE_DICTIONARY:
				continue
			var span := _active_span(raw_window, total_minutes)
			if span.size() != 2:
				continue
			var start_total := int(span[0])
			if best_start >= 0 and start_total >= best_start:
				continue
			best_start = start_total
			best_end = int(span[1])
			best = {
				"id": String(event.get("id", "")),
				"name": String(event.get("name", "")),
				"description": String(event.get("description", "")),
				"kind": String(event.get("kind", "")),
				"place": place,
				"line": String(event.get("line", "")),
				"hour": int(event.get("hour", 0)),
				"minute": int(event.get("minute", 0)),
				"length": int(event.get("length", 0)),
				"effects": (event.get("effects", []) as Array).duplicate(true),
				"spans": [{"from": start_total, "to": best_end}],
				"occurrence": String(event.get("id", "")) + "|" + str(start_total),
			}
	return best


## The configured join result of one event, or {}.
func join_of(event_id: String) -> Dictionary:
	for event: Dictionary in entries:
		if String(event.get("id", "")) == event_id:
			return (event.get("join", {}) as Dictionary).duplicate(true)
	return {}


## General schedule view for the top-level `events` field.
func view(total_minutes: int) -> Dictionary:
	return {
		"active": active_events(total_minutes),
		"next": next_event(total_minutes),
		"announce_before_minutes": announce_before_minutes,
	}


## Every configured effect with its event id, for world validation and tests.
func all_effects() -> Array:
	var out: Array = []
	for event: Dictionary in entries:
		var event_id := String(event.get("id", ""))
		for raw_effect: Variant in event.get("effects", []):
			if typeof(raw_effect) == TYPE_DICTIONARY:
				out.append({
					"event_id": event_id,
					"place": String(event.get("place", "")),
					"effect": raw_effect,
				})
	return out


## The effect dictionaries of one kind active at this clock minute.
func active_effects(total_minutes: int, effect_kind: String) -> Array:
	var out: Array = []
	for event: Dictionary in active_events(total_minutes):
		for raw_effect: Variant in event.get("effects", []):
			if typeof(raw_effect) != TYPE_DICTIONARY:
				continue
			var effect: Dictionary = raw_effect
			if String(effect.get("kind", "")) == effect_kind:
				out.append(effect)
	return out


func _active_span(window: Dictionary, total_minutes: int) -> Array:
	var window_kind := String(window.get("type", ""))
	var start_minute := _parse_time(window.get("start", ""))
	var end_minute := _parse_time(window.get("end", ""))
	if start_minute < 0 or end_minute <= start_minute:
		return []
	var day_index := maxi(0, total_minutes) / MINUTES_PER_DAY
	match window_kind:
		"daily":
			var start_total := day_index * MINUTES_PER_DAY + start_minute
			var end_total := day_index * MINUTES_PER_DAY + end_minute
			if total_minutes >= start_total and total_minutes < end_total:
				return [start_total, end_total]
		"weekly":
			var weekday := day_index % 7 + 1
			if weekday != int(window.get("day", 0)):
				return []
			var start_total := day_index * MINUTES_PER_DAY + start_minute
			var end_total := day_index * MINUTES_PER_DAY + end_minute
			if total_minutes >= start_total and total_minutes < end_total:
				return [start_total, end_total]
		"one_off":
			if day_index + 1 != int(window.get("day", 0)):
				return []
			var start_total := day_index * MINUTES_PER_DAY + start_minute
			var end_total := day_index * MINUTES_PER_DAY + end_minute
			if total_minutes >= start_total and total_minutes < end_total:
				return [start_total, end_total]
	return []


func _next_start(window: Dictionary, total_minutes: int) -> int:
	var window_kind := String(window.get("type", ""))
	var start_minute := _parse_time(window.get("start", ""))
	var end_minute := _parse_time(window.get("end", ""))
	if start_minute < 0 or end_minute <= start_minute:
		return -1
	var day_index := maxi(0, total_minutes) / MINUTES_PER_DAY
	match window_kind:
		"daily":
			var start_total := day_index * MINUTES_PER_DAY + start_minute
			if start_total > total_minutes:
				return start_total
			return start_total + MINUTES_PER_DAY
		"weekly":
			var weekday := day_index % 7 + 1
			var target := int(window.get("day", 0))
			var offset := posmod(target - weekday, 7)
			var start_total := (day_index + offset) * MINUTES_PER_DAY + start_minute
			if start_total > total_minutes:
				return start_total
			return start_total + 7 * MINUTES_PER_DAY
		"one_off":
			if day_index + 1 > int(window.get("day", 0)):
				return -1
			var start_total := (int(window.get("day", 0)) - 1) * MINUTES_PER_DAY + start_minute
			if start_total > total_minutes:
				return start_total
			return -1
	return -1


## Plain clock text for an absolute total minute from day 1, 00:00.
func clock_text(total_minutes: int) -> String:
	var total := maxi(0, total_minutes)
	var day_value := total / MINUTES_PER_DAY + 1
	var minute_of_day := total % MINUTES_PER_DAY
	var hour_value := minute_of_day / 60
	var minute_part := str(minute_of_day % 60).pad_zeros(2)
	return "day " + str(day_value) + ", " + str(hour_value) + ":" + minute_part
