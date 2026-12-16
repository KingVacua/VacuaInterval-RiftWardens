extends RefCounted
## The light layer. It finds the lamps and the windows on a map and gives the
## darkness of the hour.
##
## A map names its own time of day: day, dusk or night. The server world clock
## can also set the hour and the weather: day is 06:00 to 17:59, dusk is 18:00
## to 20:59 and night is 21:00 to 05:59. Cloud and rain add their own shade.
## Dusk is darker than day, so the warm pools and the glowing windows stand out
## more. Every colour comes from the palette; nothing here holds a colour of
## its own.

const Palette := preload("res://world/palette.gd")

## How dark the map sits outside a pool, for each hour.
const DARKNESS := {"day": 0.10, "dusk": 0.55, "night": 0.70}
const MINUTES_PER_DAY := 1440
const DAY_START := 6 * 60
const DUSK_START := 18 * 60
const NIGHT_START := 21 * 60
const WEATHERS := ["clear", "cloud", "rain"]
const WEATHER_SHADE := {"clear": 0.0, "cloud": 0.12, "rain": 0.22}
const LAMP_RADIUS := 3.2
const WINDOW_RADIUS := 1.2

var lamps: Array = []
var windows: Array = []
var time := "day"
## The server clock minute, or -1 when no server clock has been applied.
var clock_minute := -1
var weather := ""


## Finds every lamp and every window on the map and reads its hour.
func scan(map) -> void:
	lamps = map.tiles_of("lamp")
	windows = map.tiles_of("window")
	time = String(map.time)


## Sets the hour and the weather from the server world state.
func use_clock(minute_of_day: int, weather_state: String) -> void:
	clock_minute = clampi(minute_of_day, 0, MINUTES_PER_DAY - 1)
	weather = weather_state if WEATHERS.has(weather_state) else "clear"
	time = hour_name(clock_minute)


## Drops the server clock, so the map hour is used again.
func clear_clock() -> void:
	clock_minute = -1
	weather = ""


## The hour name for a minute of the day.
static func hour_name(minute_of_day: int) -> String:
	if minute_of_day >= DAY_START and minute_of_day < DUSK_START:
		return "day"
	if minute_of_day >= DUSK_START and minute_of_day < NIGHT_START:
		return "dusk"
	return "night"


func darkness() -> float:
	return float(DARKNESS.get(time, DARKNESS["day"]))


## Extra shade from the weather, on top of the hour darkness.
func weather_shade() -> float:
	return float(WEATHER_SHADE.get(weather, 0.0))


## The street lights are on at dusk and at night.
func lamps_on() -> bool:
	return time == "dusk" or time == "night"


## One pool for each lamp and one glow for each window. The radius is in tiles.
func pools() -> Array:
	var out: Array = []
	for tile: Vector2i in lamps:
		out.append({"tile": tile, "radius": LAMP_RADIUS, "color": "lamp_light", "alpha": 0.18})
	for tile: Vector2i in windows:
		out.append({"tile": tile, "radius": WINDOW_RADIUS, "color": "window", "alpha": 0.16})
	return out
