extends RefCounted
## The one way the art code gets a colour. Every name it asks for is written
## down, so the test can prove that no colour in the picture came from anywhere
## else. A name the palette file does not hold is reported, never guessed.

const Palette := preload("res://world/palette.gd")

var palette := Palette.new()
## Every name the picture asked for, so the test can check each one.
var used: Dictionary = {}
## Every name the palette file did not hold.
var missing: Array = []


func load_palette() -> bool:
	used = {}
	missing = []
	return palette.load_file()


func color(name: String) -> Color:
	used[name] = true
	if not palette.has(name):
		if not missing.has(name):
			missing.append(name)
		return palette.color("void")
	return palette.color(name)


## The same colour with its own alpha, for a shadow or a light pool. The colour
## still comes from the file; alpha is how much of it shows.
func faded(name: String, alpha: float) -> Color:
	var out := color(name)
	out.a = alpha
	return out


func names() -> Array:
	var out: Array = used.keys()
	out.sort()
	return out
