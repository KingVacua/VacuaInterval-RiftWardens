extends RefCounted
## The townspeople, their daily plan and their walks, driven by the routine
## file game/world/routine.json.
##
## The server owns every place, path and tile. A client only draws what the
## server sends: id, tile and activity. The fixed set is still townsperson 1 to
## townsperson 5 and the training partner figure, with neutral placeholder ids.
##
## A person walks between scheduled places over the same walkable map and the
## same move rules a player uses: PathFinder with the current blocked set, then
## one checked tile per step. A person never stands on a wall, a closed door, a
## closed place door, another person or a player. If a path or the target tile
## is blocked, the person waits and the server sends one plain late line for
## that transition, then continues when the way clears.
##
## The saved routine state holds each person's tile, place, state, target and
## remaining route with the server clock minute it was saved at. A load at the
## same clock restores the route without a teleport; a restart at another clock
## recomputes from the clock so nothing drifts.

const PathFinder := preload("res://world/path.gd")
const WorldRoutine := preload("res://server/world_routine.gd")

const STATE_NAME := "routine_state.json"
## One tile every this many real seconds.
const SECONDS_PER_TILE := 0.25
const WALKING := "walking"
const RESTING := "resting"
const OUT := "out"
const LATE_INFIX := " is late to "
## The people who stay out working during the night block.
const NIGHT_OUT_IDS := ["townsperson 1", "townsperson 4"]
## Filled from the routine file on setup so tests and callers can read the same
## place tiles the server uses. Each entry has id, home, work and resting tiles.
static var DEFINITIONS: Array = []

var routine = null
var people: Array = []
var errors: Array = []
var _town_map = null
var _notices: Array = []


## Loads the routine file and sets every person on the tile its schedule names
## for the start clock total. Returns false with `errors` on bad data.
func setup(town_map, total_minutes: int = 0, path := WorldRoutine.CONFIG_PATH) -> bool:
	_town_map = town_map
	people = []
	errors = []
	_notices = []
	routine = WorldRoutine.new()
	if not routine.setup(path, town_map):
		errors = routine.errors.duplicate()
		routine = null
		return false
	_fill_definitions()
	for raw_person: Variant in routine.people:
		var def: Dictionary = raw_person
		var person_id := String(def["id"])
		var plan: Dictionary = routine.schedule_for(person_id, total_minutes)
		var place_id := String(plan.get("place", ""))
		var tile: Vector2i = routine.place_tile(place_id)
		people.append(
			{
				"id": person_id,
				"x": tile.x,
				"y": tile.y,
				"place": place_id,
				"state": String(plan.get("state", RESTING)),
				"target_place": place_id,
				"target_state": String(plan.get("state", RESTING)),
				"slot": String(plan.get("key", "")),
				"path": [],
				"step_time": 0.0,
				"late_notified": false,
				"sleep_place": String(def.get("sleep", "")),
			}
		)
	return true


func _fill_definitions() -> void:
	DEFINITIONS = []
	for raw_person: Variant in routine.people:
		var def: Dictionary = raw_person
		var person_id := String(def["id"])
		var home_tile := Vector2i(-1, -1)
		var work_tile := Vector2i(-1, -1)
		for raw_slot: Variant in def.get("schedule", []):
			var slot: Dictionary = raw_slot
			var place_id := String(slot.get("place", ""))
			var entry: Dictionary = routine.place(place_id)
			if entry.is_empty():
				continue
			var kind := String(entry.get("kind", ""))
			if kind == "home" and home_tile.x < 0:
				home_tile = entry["tile"]
			elif kind == "work" and work_tile.x < 0:
				work_tile = entry["tile"]
		var sleep_tile: Vector2i = routine.place_tile(String(def.get("sleep", "")))
		DEFINITIONS.append(
			{
				"id": person_id,
				"home": home_tile,
				"work": work_tile,
				"resting": sleep_tile,
				"sleep_place": String(def.get("sleep", "")),
			}
		)


## Moves the clock and every person along its route by real seconds. The
## optional blocked provider returns a Dictionary of tiles blocked for one
## person, built by the server from the same move rules players use. Returns
## true when a person changed target, activity or tile, or a late line is due.
func advance(delta: float, total_minutes: int, blocked_provider: Callable = Callable()) -> bool:
	if routine == null or _town_map == null:
		return false
	var changed := false
	for person: Dictionary in people:
		var person_id := String(person["id"])
		var wanted: Dictionary = routine.schedule_for(person_id, total_minutes)
		if wanted.is_empty():
			continue
		var slot_key := String(wanted.get("key", ""))
		if slot_key != String(person["slot"]):
			person["slot"] = slot_key
			person["target_place"] = String(wanted["place"])
			person["target_state"] = String(wanted["state"])
			person["place"] = String(wanted["place"])
			person["late_notified"] = false
			person["path"] = []
			person["step_time"] = 0.0
			changed = true
		var target_place := String(person["target_place"])
		var target_tile: Vector2i = routine.place_tile(target_place)
		if target_tile.x < 0:
			continue
		var here := Vector2i(int(person["x"]), int(person["y"]))
		var route: Array = person["path"]
		if route.is_empty():
			if here == target_tile:
				if (
					String(person["place"]) != target_place
					or String(person["state"]) != String(person["target_state"])
				):
					person["place"] = target_place
					person["state"] = String(person["target_state"])
					changed = true
				person["late_notified"] = false
				continue
			var blocked: Dictionary = _blocked_for(blocked_provider, person_id)
			var found: Array = PathFinder.find(_town_map, here, target_tile, blocked)
			if found.is_empty():
				if not bool(person["late_notified"]):
					_mark_late(person)
					changed = true
				continue
			person["path"] = found
			person["state"] = WALKING
			route = person["path"]
			changed = true
		person["step_time"] = float(person["step_time"]) + maxf(0.0, delta)
		while float(person["step_time"]) >= SECONDS_PER_TILE and not (person["path"] as Array).is_empty():
			route = person["path"]
			var next: Vector2i = route[0]
			var blocked_next: Dictionary = _blocked_for(blocked_provider, person_id)
			if not _town_map.walkable(next.x, next.y) or blocked_next.has(next):
				if not bool(person["late_notified"]):
					_mark_late(person)
					changed = true
				person["step_time"] = 0.0
				person["path"] = []
				break
			person["step_time"] = float(person["step_time"]) - SECONDS_PER_TILE
			route.pop_front()
			person["x"] = next.x
			person["y"] = next.y
			changed = true
			if route.is_empty():
				person["place"] = target_place
				person["state"] = String(person["target_state"])
				person["step_time"] = 0.0
				person["late_notified"] = false
				changed = true
	return changed


func _blocked_for(provider: Callable, person_id: String) -> Dictionary:
	if provider.is_valid():
		var result: Variant = provider.call(person_id)
		if typeof(result) == TYPE_DICTIONARY:
			return result
	return {}


func _mark_late(person: Dictionary) -> void:
	person["late_notified"] = true
	_notices.append(
		{
			"type": "say",
			"from": "world",
			"text": String(person["id"]) + LATE_INFIX + String(person["target_place"]),
		}
	)


## Returns and clears the plain late lines for delivery through the existing
## world say/chat event path.
func take_notices() -> Array:
	var out := _notices.duplicate(true)
	_notices = []
	return out


## The small state the server sends: id, tile and activity. No map or place is
## sent, so the network shape stays the same.
func state() -> Array:
	var out: Array = []
	for person: Dictionary in people:
		out.append(
			{
				"id": String(person["id"]),
				"x": int(person["x"]),
				"y": int(person["y"]),
				"activity": String(person["state"]),
			}
		)
	return out


func state_except(except_person_id: String) -> Array:
	var out: Array = []
	for person: Dictionary in people:
		if except_person_id.is_empty() or String(person["id"]) != except_person_id:
			out.append(person)
	return out


## The activity and place key the plan names for one person at one minute.
func plan_for(person_id: String, minute_value: int) -> Dictionary:
	if routine == null:
		return {}
	var slot: Dictionary = routine.schedule_for(person_id, minute_value)
	if slot.is_empty():
		return {}
	return {"activity": String(slot["state"]), "place": String(slot["place"])}


## The number of townspeople not at their sleep place right now.
func out_count() -> int:
	var count := 0
	for person: Dictionary in people:
		if String(person["place"]) != String(person.get("sleep_place", "")):
			count += 1
	return count


func person_state(person_id: String) -> Dictionary:
	for person: Dictionary in people:
		if String(person["id"]) == person_id:
			return person
	return {}


func place_of(person_id: String) -> String:
	return String(person_state(person_id).get("place", ""))


func state_of(person_id: String) -> String:
	return String(person_state(person_id).get("state", ""))


func is_place_open(place_id: String, total_minutes: int) -> bool:
	if routine == null:
		return false
	return routine.is_open(place_id, total_minutes)


func shop_open(total_minutes: int) -> bool:
	if routine == null:
		return false
	var place_id := String(routine.first_place_of_kind("shop"))
	return not place_id.is_empty() and bool(routine.is_open(place_id, total_minutes))


func work_open(total_minutes: int) -> bool:
	if routine == null:
		return false
	var place_id := String(routine.first_place_of_kind("work"))
	for raw_entry: Variant in routine.places:
		var entry: Dictionary = raw_entry
		if String(entry.get("kind", "")) == "work" and not (entry.get("hours", []) as Array).is_empty():
			return routine.is_open(String(entry["id"]), total_minutes)
	return not place_id.is_empty() and routine.is_open(place_id, total_minutes)


## Door tiles of places closed by their opening hours right now. They block
## movement like the closed doors from interactives.json.
func closed_door_tiles(total_minutes: int) -> Dictionary:
	if routine == null:
		return {}
	return routine.closed_door_tiles(total_minutes)


func place_tiles() -> Array:
	var out: Array = []
	if routine == null:
		return out
	for raw_entry: Variant in routine.places:
		var entry: Dictionary = raw_entry
		out.append(entry["tile"])
	return out


## The routine state for save, backup and load. Each person has its current
## tile, place, state, target and remaining route as plain JSON values.
func snapshot() -> Dictionary:
	var out: Dictionary = {}
	for person: Dictionary in people:
		var route: Array = []
		for raw_tile: Variant in person.get("path", []):
			var tile: Vector2i = raw_tile
			route.append([tile.x, tile.y])
		out[String(person["id"])] = {
			"x": int(person["x"]),
			"y": int(person["y"]),
			"place": String(person["place"]),
			"state": String(person["state"]),
			"target_place": String(person["target_place"]),
			"target_state": String(person["target_state"]),
			"slot": String(person["slot"]),
			"path": route,
			"step_time": float(person["step_time"]),
			"late_notified": bool(person["late_notified"]),
		}
	return out


## Restores a saved routine snapshot at the same server clock. A saved walk
## keeps its remaining route only when every tile is walkable, contiguous from
## the saved tile and not a closed door; otherwise the route is recomputed from
## the saved tile. A person is never moved through a wall or onto a blocked
## tile. Returns true when at least one person was restored.
func restore(saved: Variant, total_minutes: int, blocked: Dictionary = {}) -> bool:
	if routine == null or _town_map == null or typeof(saved) != TYPE_DICTIONARY:
		return false
	var restored_any := false
	var data: Dictionary = saved
	for person: Dictionary in people:
		var person_id := String(person["id"])
		var raw_person: Variant = data.get(person_id, null)
		if typeof(raw_person) != TYPE_DICTIONARY:
			continue
		var saved_person: Dictionary = raw_person
		var target_place := String(saved_person.get("target_place", ""))
		var target_entry: Dictionary = routine.place(target_place)
		if target_entry.is_empty():
			continue
		var target_state := String(saved_person.get("target_state", ""))
		if not WorldRoutine.SCHEDULE_STATES.has(target_state):
			continue
		var x := _whole(saved_person.get("x", null))
		var y := _whole(saved_person.get("y", null))
		if x < 0 or y < 0 or not _town_map.walkable(x, y):
			continue
		var here := Vector2i(x, y)
		if blocked.has(here):
			continue
		var target_tile: Vector2i = target_entry["tile"]
		var route: Array = []
		var started := _restore_route(saved_person.get("path", null), here, target_tile, blocked)
		if not started.is_empty():
			route = started
		elif here != target_tile:
			route = PathFinder.find(_town_map, here, target_tile, blocked)
		var saved_state := String(saved_person.get("state", target_state))
		var state := target_state
		if not route.is_empty():
			state = WALKING
		elif here == target_tile:
			state = target_state
		elif WorldRoutine.SCHEDULE_STATES.has(saved_state) or saved_state == WALKING:
			state = saved_state
		var slot := String(saved_person.get("slot", ""))
		if slot.is_empty():
			slot = String(routine.schedule_for(person_id, total_minutes).get("key", ""))
		person["x"] = x
		person["y"] = y
		person["place"] = target_place
		person["state"] = state
		person["target_place"] = target_place
		person["target_state"] = target_state
		person["slot"] = slot
		person["path"] = route
		person["step_time"] = clampf(float(saved_person.get("step_time", 0.0)), 0.0, SECONDS_PER_TILE)
		if typeof(saved_person.get("step_time", 0.0)) != TYPE_FLOAT and typeof(saved_person.get("step_time", 0.0)) != TYPE_INT:
			person["step_time"] = 0.0
		person["late_notified"] = bool(saved_person.get("late_notified", false))
		restored_any = true
	return restored_any


func _restore_route(raw_path: Variant, here: Vector2i, target_tile: Vector2i, blocked: Dictionary) -> Array:
	if typeof(raw_path) != TYPE_ARRAY or (raw_path as Array).is_empty():
		return []
	var out: Array = []
	var previous := here
	for raw_tile: Variant in raw_path:
		var tile := Vector2i(-1, -1)
		if typeof(raw_tile) == TYPE_ARRAY and (raw_tile as Array).size() == 2:
			var pair: Array = raw_tile
			var tx := _whole(pair[0])
			var ty := _whole(pair[1])
			if tx >= 0 and ty >= 0:
				tile = Vector2i(tx, ty)
		elif typeof(raw_tile) == TYPE_DICTIONARY:
			var entry: Dictionary = raw_tile
			var tx := _whole(entry.get("x", null))
			var ty := _whole(entry.get("y", null))
			if tx >= 0 and ty >= 0:
				tile = Vector2i(tx, ty)
		if tile.x < 0 or not _town_map.walkable(tile.x, tile.y) or blocked.has(tile):
			return []
		if absi(tile.x - previous.x) + absi(tile.y - previous.y) != 1:
			return []
		out.append(tile)
		previous = tile
	if out.is_empty() or out[out.size() - 1] != target_tile:
		return []
	return out


func _whole(raw: Variant) -> int:
	if typeof(raw) == TYPE_INT:
		return int(raw) if int(raw) >= 0 and int(raw) <= 1000000 else -1
	if typeof(raw) == TYPE_FLOAT:
		var value := float(raw)
		if not is_finite(value) or value != floorf(value) or value < 0.0 or value > 1000000.0:
			return -1
		return int(value)
	return -1
