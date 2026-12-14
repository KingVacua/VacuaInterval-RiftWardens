extends RefCounted
## The light layer. It finds the lamps and the windows on a map and gives the
## darkness of the hour.
##
## A map names its own time of day: day, dusk or night. Dusk is darker than day,
## so the warm pools and the glowing windows stand out more. Every colour comes
## from the palette; nothing here holds a colour of its own.

const Palette := preload("res://world/palette.gd")

## How dark the map sits outside a pool, for each hour.
const DARKNESS := {"day": 0.16, "dusk": 0.42, "night": 0.55}
const LAMP_RADIUS := 3.2
const WINDOW_RADIUS := 1.2

var lamps: Array = []
var windows: Array = []
var time := "day"


## Finds every lamp and every window on the map and reads its hour.
func scan(map) -> void:
	lamps = map.tiles_of("lamp")
	windows = map.tiles_of("window")
	time = String(map.time)


func darkness() -> float:
	return float(DARKNESS.get(time, DARKNESS["day"]))


## One pool for each lamp and one glow for each window. The radius is in tiles.
func pools() -> Array:
	var out: Array = []
	for tile: Vector2i in lamps:
		out.append({"tile": tile, "radius": LAMP_RADIUS, "color": "lamp_light", "alpha": 0.22})
	for tile: Vector2i in windows:
		out.append({"tile": tile, "radius": WINDOW_RADIUS, "color": "window", "alpha": 0.16})
	return out
