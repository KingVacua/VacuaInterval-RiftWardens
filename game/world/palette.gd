extends RefCounted
## The one place a colour is written. Every colour the town draws comes from
## game/world/palette.json, so a new look is one file and no code.
##
## A name that is missing is reported, not guessed: the caller gets a
## transparent colour and `missing()` names the gap.

const PATH := "res://world/palette.json"

## Every name the world needs. The test checks this list against the file.
const REQUIRED := [
	"ground",
	"road",
	"pavement",
	"curb",
	"wall",
	"wall_top",
	"water",
	"grass",
	"door",
	"window",
	"lamp_light",
	"shadow",
	"outline",
	"car",
	"bench",
	"bin",
	"fence",
	"sign",
	"void",
	"text",
	"vanguard",
	"weaver",
	"sentinel",
	"cipher",
	"now",
	"dusk",
]

var colors: Dictionary = {}
var errors: Array = []
var shadow_scale := 1.0


## Reads the palette. Returns false and keeps `errors` when a colour is missing
## or is not a hex value.
func load_file(path := PATH) -> bool:
	colors = {}
	errors = []
	if not FileAccess.file_exists(path):
		errors.append("no palette at " + path)
		return false
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(data) != TYPE_DICTIONARY:
		errors.append("the palette is not a JSON object")
		return false
	var table: Dictionary = data.get("colors", {})
	for name: String in table:
		var value := String(table[name])
		if not value.begins_with("#") or value.length() < 7:
			errors.append("colour " + name + " is not a hex value")
			continue
		colors[name] = value
	for name: String in REQUIRED:
		if not colors.has(name):
			errors.append("the palette has no " + name)
	return errors.is_empty()


func has(name: String) -> bool:
	return colors.has(name)


func color(name: String) -> Color:
	if not colors.has(name):
		return Color.TRANSPARENT
	return Color(String(colors[name]))


## The same colour with its own alpha, for a shadow or a light pool. The colour
## still comes from the file; alpha is how much of it shows. The shadows
## setting scales only the shadow colour; the default 1.0 keeps the old look.
func faded(name: String, alpha: float) -> Color:
	var out := color(name)
	out.a = alpha
	if name == "shadow":
		out.a *= shadow_scale
	return out


func set_shadow_scale(scale: float) -> void:
	shadow_scale = clampf(scale, 0.0, 1.0)


## The names the file does not hold.
func missing() -> Array:
	var out: Array = []
	for name: String in REQUIRED:
		if not colors.has(name):
			out.append(name)
	return out
