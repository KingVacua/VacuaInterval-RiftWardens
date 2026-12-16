extends RefCounted
## The townspeople and their daily plan. The server owns every place, every
## path and every tile. A client only draws what the server sends.
##
## The set is fixed and plain: townsperson 1 to townsperson 5. Each one has a
## home tile, a work tile and a resting tile on the town map.
##
## The daily plan:
##   0:00 to 5:59   resting
##   6:00 to 8:59   home
##   9:00 to 16:59  working
##  17:00 to 20:59  home
##  21:00 to 23:59  resting
## The set hours are 6, 9, 17 and 21. Each one changes the place.
##
## At a set hour the server finds a path over walkable tiles to the next place
## and walks it at 0.25 real seconds per tile, which is 4 tiles per second.

const PathFinder := preload("res://world/path.gd")

const PLAN_HOURS := [6, 9, 17, 21]
const PLAN_ACTIVITIES := ["home", "working", "home", "resting"]
const RESTING := "resting"
## One tile every this many real seconds.
const SECONDS_PER_TILE := 0.25
const WALKING := "walking"

## The fixed set, by plain id. Each entry has a home, work and resting tile.
const DEFINITIONS := [
	{
		"id": "townsperson 1",
		"home": Vector2i(9, 10),
		"work": Vector2i(16, 11),
		"resting": Vector2i(11, 18),
	},
	{
		"id": "townsperson 2",
		"home": Vector2i(29, 10),
		"work": Vector2i(24, 13),
		"resting": Vector2i(24, 18),
	},
	{
		"id": "townsperson 3",
		"home": Vector2i(12, 11),
		"work": Vector2i(6, 13),
		"resting": Vector2i(10, 26),
	},
	{
		"id": "townsperson 4",
		"home": Vector2i(26, 11),
		"work": Vector2i(31, 13),
		"resting": Vector2i(28, 26),
	},
	{
		"id": "townsperson 5",
		"home": Vector2i(10, 19),
		"work": Vector2i(16, 19),
		"resting": Vector2i(14, 19),
	},
]

var people: Array = []
var _town_map = null


## Sets every townsperson on the tile its plan names for the start minute.
func setup(town_map, minute_value: int) -> void:
	_town_map = town_map
	people = []
	var activity := activity_at(minute_value)
	for def: Dictionary in DEFINITIONS:
		var place := _place_of(def, activity)
		(
			people
			. append(
				{
					"id": String(def["id"]),
					"home": def["home"],
					"work": def["work"],
					"resting": def["resting"],
					"x": place.x,
					"y": place.y,
					"target_activity": activity,
					"target": place,
					"path": [],
					"activity": activity,
					"step_time": 0.0,
				}
			)
		)


## Moves the clock and every person along its path by real seconds. Returns
## true when a person changed target, activity or tile.
func advance(delta: float, minute_value: int) -> bool:
	var changed := false
	for person: Dictionary in people:
		if _sync_plan(person, minute_value):
			changed = true
		if (person["path"] as Array).is_empty():
			continue
		person["step_time"] = float(person["step_time"]) + delta
		while (
			float(person["step_time"]) >= SECONDS_PER_TILE
			and not (person["path"] as Array).is_empty()
		):
			person["step_time"] = float(person["step_time"]) - SECONDS_PER_TILE
			var next: Vector2i = (person["path"] as Array).pop_front()
			person["x"] = next.x
			person["y"] = next.y
			changed = true
		if (person["path"] as Array).is_empty():
			person["step_time"] = 0.0
			person["activity"] = String(person["target_activity"])
			changed = true
	return changed


## The small state the server sends: id, tile and activity. No map is sent.
func state() -> Array:
	var out: Array = []
	for person: Dictionary in people:
		(
			out
			. append(
				{
					"id": String(person["id"]),
					"x": int(person["x"]),
					"y": int(person["y"]),
					"activity": String(person["activity"]),
				}
			)
		)
	return out


## The activity the plan names for one minute of the day.
func activity_at(minute_value: int) -> String:
	var hour_value := clampi(int(minute_value) / 60, 0, 23)
	var activity := RESTING
	for index in PLAN_HOURS.size():
		if hour_value >= int(PLAN_HOURS[index]):
			activity = String(PLAN_ACTIVITIES[index])
	return activity


func _place_of(entry: Dictionary, activity: String) -> Vector2i:
	if activity == "working":
		return entry["work"]
	if activity == "resting":
		return entry["resting"]
	return entry["home"]


## Sets a new target when the clock reaches a new plan hour and finds a path
## over walkable tiles from where the person stands now.
func _sync_plan(person: Dictionary, minute_value: int) -> bool:
	var wanted_activity := activity_at(minute_value)
	if String(person["target_activity"]) == wanted_activity:
		return false
	var wanted_place := _place_of(person, wanted_activity)
	person["target_activity"] = wanted_activity
	person["target"] = wanted_place
	person["step_time"] = 0.0
	var here := Vector2i(int(person["x"]), int(person["y"]))
	if here == wanted_place:
		person["path"] = []
		person["activity"] = wanted_activity
		return true
	if _town_map == null:
		person["path"] = []
		return false
	var route: Array = PathFinder.find(_town_map, here, wanted_place)
	if route.is_empty():
		person["path"] = []
		return false
	person["path"] = route
	person["activity"] = WALKING
	return true
