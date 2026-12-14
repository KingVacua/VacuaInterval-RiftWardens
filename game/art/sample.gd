extends RefCounted
## The style sheet sample: 20 by 12 tiles at 48 pixels, drawn pixel by pixel.
##
## The picture shows a strip of road with a crossing and a curb, a pavement, the
## corner of a building with a wall face, a top edge and a roof, one door with a
## step, one lamp post with a warm pool, one parked car, one wooden bench, a
## patch of grass with a hedge, and one person on the pavement.
##
## The person stands at row 9: the hedge is at row 8, so he is drawn in front of
## it, and the lamp post is at row 10, so he is drawn behind it. Both cases show
## in one picture.
##
## Nothing here is a file: every pixel comes from the palette through Ink, so a
## change of look is a change of one JSON file and one commit.

const Ink := preload("res://art/ink.gd")
const TileDrawer := preload("res://art/tile_drawer.gd")
const SpriteDrawer := preload("res://art/sprite_drawer.gd")
const MapLoader := preload("res://world/map.gd")

const TILE := 48
const W := 20
const H := 12

## The ground, one character per tile, row by row.
##   r roof   g grass   w wall   n window   d door
##   c curb   o road    x crossing   p pavement
const ROWS := [
	"rrrrrrrggggggggggggg",
	"rrrrrrrggggggggggggg",
	"rrrrrrrggggggggggggg",
	"wnwdwnwggggggggggggg",
	"cccccccccccccccccccc",
	"oooooooooxxxxooooooo",
	"oooooooooxxxxooooooo",
	"oooooooooxxxxooooooo",
	"gggggggggggggggggggg",
	"pppppppppppppppppppp",
	"pppppppppppppppppppp",
	"pppppppppppppppppppp",
]

const LEGEND := {
	"r": "ridge",
	"g": "grass",
	"w": "wall",
	"n": "window",
	"d": "door",
	"c": "curb",
	"o": "road",
	"x": "crossing",
	"p": "pavement",
}

## The lamp post, and where its lantern sits inside the lamp image.
const LAMP_AT := Vector2i(10, 10)
const LANTERN := Vector2i(35, 19)
const LAMP_LIFT := 72
## Where the pool lands on the ground: straight under the lantern.
const POOL_AT := Vector2i(35, 10)

var ink
var tiles
var sprites
var errors: Array = []


## Everything that stands on the ground, in the order it is drawn.
func actors() -> Array:
	return [
		{"kind": "car", "x": 2, "y": 6},
		{"kind": "hedge", "x": 8, "y": 8},
		{"kind": "person", "x": 10, "y": 9},
		{"kind": "lamp", "x": LAMP_AT.x, "y": LAMP_AT.y},
		{"kind": "bench", "x": 14, "y": 10},
	]


func draw_order() -> Array:
	return MapLoader.draw_order(actors())


func tile_name(x: int, y: int) -> String:
	if y < 0 or y >= ROWS.size():
		return "void"
	var row := String(ROWS[y])
	if x < 0 or x >= row.length():
		return "void"
	return String(LEGEND.get(row[x], "ground"))


## Renders the sample. Scale 1 is 960 by 576; scale 2 is 1920 by 1152, made by a
## whole multiple with the nearest pixel, so nothing is blurred.
func render(scale := 1) -> Image:
	errors = []
	ink = Ink.new()
	if not ink.load_palette():
		errors.append("the palette did not load")
	tiles = TileDrawer.new(ink)
	sprites = SpriteDrawer.new(ink)
	var img := Image.create_empty(W * TILE, H * TILE, false, Image.FORMAT_RGBA8)
	img.fill(ink.faded("void", 0.0))
	_draw_ground(img)
	_draw_shadows(img)
	_draw_objects(img)
	_draw_light(img)
	# the lamp post goes over the light and over the person: it is at row 10,
	# the person is at row 9, so the pole crosses in front of him
	_draw_lamp(img)
	if scale > 1:
		img.resize(W * TILE * scale, H * TILE * scale, Image.INTERPOLATE_NEAREST)
	return img


func _draw_ground(img: Image) -> void:
	for y in H:
		for x in W:
			var name := tile_name(x, y)
			var one: Image = tiles.tile(name, x * 7 + y * 13)
			_blit(img, one, x * TILE, y * TILE)


func _draw_shadows(img: Image) -> void:
	# the person's long shadow, to the bottom right
	sprites.long_shadow(img, 10 * TILE + 16, 9 * TILE + 44, 70, 18, 0.34)
	# the lamp post's long shadow, thin and long
	sprites.long_shadow(img, LAMP_AT.x * TILE + 24, LAMP_AT.y * TILE + 46, 80, 8, 0.30)
	# the shadow under the car and under the bench, to the bottom right
	sprites.long_shadow(img, 2 * TILE + 8, 6 * TILE + 38, 14, 86, 0.45)
	sprites.long_shadow(img, 14 * TILE + 6, 10 * TILE + 38, 10, 84, 0.42)


func _draw_objects(img: Image) -> void:
	for item: Dictionary in draw_order():
		var x := int(item["x"]) * TILE
		var y := int(item["y"]) * TILE
		match String(item["kind"]):
			"car":
				_blit(img, tiles.car(), x, y)
			"bench":
				_blit(img, tiles.bench(), x, y)
			"hedge":
				# a little lower than its tile, so the top of the person in
				# the row below is drawn over the foot of the hedge
				for i in 5:
					_blit(img, tiles.hedge(i), x + i * TILE, y + 12)
			"person":
				# six pixels to the left, so the lamp pole crosses his right
				# side and not the middle of his face
				_blit(img, sprites.person(), x - 6, y)
			"lamp":
				pass


func _draw_lamp(img: Image) -> void:
	_blit(img, tiles.lamp(), LAMP_AT.x * TILE, LAMP_AT.y * TILE - LAMP_LIFT)


func _draw_light(img: Image) -> void:
	# the ambient of dusk, over the whole picture
	for y in img.get_height():
		for x in img.get_width():
			img.set_pixel(x, y, _over(img.get_pixel(x, y), ink.faded("dusk", 0.30)))
	# the pool: four steps, the largest and faintest first, never a blur
	var centre := Vector2(LAMP_AT.x * TILE + POOL_AT.x, LAMP_AT.y * TILE + POOL_AT.y)
	var lantern := Vector2(LAMP_AT.x * TILE + LANTERN.x, LAMP_AT.y * TILE - LAMP_LIFT + LANTERN.y)
	var steps := [
		{"r": 156.0, "name": "lamp_glow_4", "alpha": 0.18},
		{"r": 118.0, "name": "lamp_glow_3", "alpha": 0.20},
		{"r": 80.0, "name": "lamp_glow_2", "alpha": 0.22},
		{"r": 42.0, "name": "lamp_glow_1", "alpha": 0.24},
	]
	for step: Dictionary in steps:
		_disc(img, centre, float(step["r"]), String(step["name"]), float(step["alpha"]))
	# a small halo around the lantern, under the lantern art
	_disc(img, lantern, 22.0, "lamp_glass_light", 0.35)


func _disc(img: Image, centre: Vector2, radius: float, name: String, alpha: float) -> void:
	var r2 := radius * radius
	var x0 := maxi(0, int(centre.x - radius))
	var x1 := mini(img.get_width() - 1, int(centre.x + radius))
	var y0 := maxi(0, int(centre.y - radius))
	var y1 := mini(img.get_height() - 1, int(centre.y + radius))
	var over: Color = ink.faded(name, alpha)
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var dx := float(x) - centre.x
			var dy := float(y) - centre.y
			if dx * dx + dy * dy <= r2:
				img.set_pixel(x, y, _over(img.get_pixel(x, y), over))


## Puts one colour over another, by its own alpha. The picture stays opaque.
func _over(under: Color, over: Color) -> Color:
	var a: float = over.a
	var out: Color = under
	out.r = under.r * (1.0 - a) + over.r * a
	out.g = under.g * (1.0 - a) + over.g * a
	out.b = under.b * (1.0 - a) + over.b * a
	out.a = 1.0
	return out


func _blit(img: Image, src: Image, x: int, y: int) -> void:
	img.blend_rect(src, Rect2i(Vector2i.ZERO, src.get_size()), Vector2i(x, y))
