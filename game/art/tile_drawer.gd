extends RefCounted
## Draws the style sheet one tile at a time, pixel by pixel, into an Image.
##
## The light comes from the top left for every tile and every sprite: the top
## and the left edge catch the highlight, the bottom and the right edge fall
## into the dark, and a shadow falls to the bottom right. Every colour comes
## through Ink, so the test can prove that no colour came from anywhere else.
##
## A tile is drawn into its own 48 by 48 image and then blitted, so a brick or a
## slab can never bleed into the tile next to it.

const TILE := 48

## The size of each object image. The lamp is taller than a tile on purpose: its
## pole reaches up into the row above, so it can stand in front of a person.
const CAR_SIZE := Vector2i(96, 48)
const BENCH_SIZE := Vector2i(96, 48)
const LAMP_SIZE := Vector2i(48, 120)
const HEDGE_SIZE := Vector2i(48, 48)

var ink


func _init(ink_ref) -> void:
	ink = ink_ref


# --- the small tools -------------------------------------------------------


func px(img: Image, x: int, y: int, name: String, alpha := 1.0) -> void:
	if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height():
		return
	img.set_pixel(x, y, ink.faded(name, alpha) if alpha < 1.0 else ink.color(name))


func fill(img: Image, x: int, y: int, w: int, h: int, name: String, alpha := 1.0) -> void:
	for yy in h:
		for xx in w:
			px(img, x + xx, y + yy, name, alpha)


func hline(img: Image, x: int, y: int, w: int, name: String, alpha := 1.0) -> void:
	fill(img, x, y, w, 1, name, alpha)


func vline(img: Image, x: int, y: int, h: int, name: String, alpha := 1.0) -> void:
	fill(img, x, y, 1, h, name, alpha)


## A light edge on the top and the left, a dark edge on the bottom and the
## right. This is the whole trick that makes a flat tile read as a solid one.
func bevel(img: Image, x: int, y: int, w: int, h: int, light: String, dark: String) -> void:
	hline(img, x, y, w, light)
	vline(img, x, y, h, light)
	hline(img, x, y + h - 1, w, dark)
	vline(img, x + w - 1, y, h, dark)


## A steady number from a place, so the same tile always looks the same.
func noise(x: int, y: int, seed: int) -> int:
	var h := (x * 73856093) ^ (y * 19349663) ^ (seed * 83492791)
	h = (h ^ (h >> 13)) * 1274126177
	return absi(h ^ (h >> 16))


func _blank(w: int, h: int) -> Image:
	var img := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	img.fill(ink.faded("void", 0.0))
	return img


# --- the tiles -------------------------------------------------------------


## One tile by name. An unknown name is ground, so a typo shows as ground.
func tile(name: String, seed := 0) -> Image:
	var img := _blank(TILE, TILE)
	match name:
		"ground":
			_ground(img, seed)
		"road":
			_road(img, seed)
		"crossing":
			_road(img, seed)
			_crossing(img, seed)
		"pavement":
			_pavement(img, seed, false)
		"curb":
			_pavement(img, seed, true)
		"grass":
			_grass(img, seed)
		"water":
			_water(img, seed)
		"wall":
			_wall_face(img, seed)
		"wall_top":
			_wall_top(img, seed)
		"roof":
			_roof(img, seed, false)
		"ridge":
			_roof(img, seed, true)
		"door":
			_wall_face(img, seed)
			_door(img)
		"window":
			_wall_face(img, seed)
			_window(img)
		_:
			_ground(img, seed)
	return img


func _ground(img: Image, seed: int) -> void:
	fill(img, 0, 0, TILE, TILE, "ground_mid")
	for y in TILE:
		for x in TILE:
			var n := noise(x, y, seed) % 100
			if n < 6:
				px(img, x, y, "ground_dark")
			elif n < 11:
				px(img, x, y, "ground_light")
			elif n < 12:
				px(img, x, y, "ground_hi")
	# a few small stones, each with a light top and a dark bottom
	for i in 5:
		var sx := 4 + noise(i, 1, seed) % 38
		var sy := 4 + noise(i, 2, seed) % 38
		hline(img, sx, sy, 2, "ground_light")
		px(img, sx, sy + 1, "ground_dark")
		px(img, sx + 1, sy + 1, "ground_dark")


func _road(img: Image, seed: int) -> void:
	fill(img, 0, 0, TILE, TILE, "road_mid")
	for y in TILE:
		for x in TILE:
			var n := noise(x, y, seed) % 100
			if n < 7:
				px(img, x, y, "road_dark")
			elif n < 12:
				px(img, x, y, "road_light")
			elif n < 13:
				px(img, x, y, "road_hi")
	# one crack, a jagged dark line
	var cx := 6 + noise(3, 3, seed) % 30
	for i in 18:
		px(img, cx + (i % 3) - 1, 8 + i, "road_dark")
	# a worn patch where the tyres run
	fill(img, 0, 20, TILE, 6, "road_light", 0.35)
	fill(img, 0, 21, TILE, 2, "road_light", 0.25)


func _crossing(img: Image, seed: int) -> void:
	# four painted bars, each with a light top and a worn middle
	for bar in 4:
		var bx := 2 + bar * 12
		fill(img, bx, 0, 8, TILE, "frame_light")
		hline(img, bx, 0, 8, "frame_hi")
		hline(img, bx, TILE - 1, 8, "frame_mid")
		for i in 6:
			var wx := bx + 1 + noise(bar, i, seed) % 6
			var wy := 3 + noise(i, bar, seed) % 42
			px(img, wx, wy, "road_mid", 0.5)


func _pavement(img: Image, seed: int, curb: bool) -> void:
	fill(img, 0, 0, TILE, TILE, "pavement_mid")
	# four slabs of 24 by 24, each with its own light and dark edge
	for sy in 2:
		for sx in 2:
			var x := sx * 24
			var y := sy * 24
			fill(img, x, y, 24, 24, "pavement_mid")
			hline(img, x, y, 24, "pavement_hi")
			vline(img, x, y, 24, "pavement_light")
			hline(img, x, y + 23, 24, "pavement_dark")
			vline(img, x + 23, y, 24, "pavement_dark")
			for i in 10:
				var nx := x + 2 + noise(i, sx, seed) % 20
				var ny := y + 2 + noise(sy, i, seed) % 20
				px(img, nx, ny, "pavement_light" if i % 2 == 0 else "pavement_dark")
	if curb:
		# the curb: a light top, a mid face and a dark foot, with joints
		fill(img, 0, 40, TILE, 8, "curb_mid")
		hline(img, 0, 40, TILE, "curb_hi")
		hline(img, 0, 41, TILE, "curb_light")
		hline(img, 0, 46, TILE, "curb_dark")
		hline(img, 0, 47, TILE, "curb_dark")
		for x in range(0, TILE, 24):
			vline(img, x, 41, 6, "curb_dark")


func _grass(img: Image, seed: int) -> void:
	fill(img, 0, 0, TILE, TILE, "grass_mid")
	# small tufts of lighter and darker grass, so the lawn is not one flat green
	for i in 30:
		var tx := 1 + noise(i, 11, seed) % 45
		var ty := 1 + noise(11, i, seed) % 45
		if i % 3 == 0:
			fill(img, tx, ty, 2, 1, "grass_light", 0.5)
		else:
			fill(img, tx, ty, 2, 1, "grass_dark", 0.5)
	# clumps, each with a light top
	for i in 10:
		var cx := 2 + noise(i, 5, seed) % 42
		var cy := 2 + noise(5, i, seed) % 42
		fill(img, cx, cy, 4, 2, "grass_dark")
		hline(img, cx, cy, 4, "grass_hi")
		px(img, cx + 1, cy - 1, "grass_hi")
	# single blades
	for i in 30:
		var bx := 1 + noise(i, 7, seed) % 45
		var by := 2 + noise(7, i, seed) % 44
		px(img, bx, by, "grass_hi")
		px(img, bx, by + 1, "grass_light")
		px(img, bx, by + 2, "grass_dark")


func _water(img: Image, seed: int) -> void:
	fill(img, 0, 0, TILE, TILE, "water_mid")
	for i in 4:
		var wy := 6 + i * 11 + noise(i, 9, seed) % 4
		var wx := 2 + noise(9, i, seed) % 10
		hline(img, wx, wy, 26, "water_light")
		hline(img, wx + 4, wy - 1, 14, "water_hi")
		hline(img, wx, wy + 1, 26, "water_dark")


func _wall_face(img: Image, seed: int) -> void:
	fill(img, 0, 0, TILE, TILE, "wall_mid")
	# six courses of bricks, half a brick of offset on every other course
	for row in 6:
		var by := 6 + row * 7
		var offset := 0 if row % 2 == 0 else 8
		for col in 4:
			var bx := offset + col * 16 - 8
			_brick(img, bx, by, 16, 7, seed + row * 31 + col)
	# the visible top edge of the wall: a stone band with joints
	fill(img, 0, 0, TILE, 6, "wall_top_mid")
	hline(img, 0, 0, TILE, "wall_top_hi")
	hline(img, 0, 1, TILE, "wall_top_light")
	hline(img, 0, 5, TILE, "wall_top_dark")
	for x in range(0, TILE, 12):
		vline(img, x, 1, 4, "wall_top_dark")
	# a dark base course, so the wall sits on the ground
	fill(img, 0, TILE - 4, TILE, 4, "wall_dark")
	hline(img, 0, TILE - 4, TILE, "wall_light")
	# the corner of the building: a lighter quoin down the right edge
	for q in range(6, TILE - 4, 8):
		fill(img, TILE - 6, q, 6, 6, "wall_top_mid")
		hline(img, TILE - 6, q, 6, "wall_top_hi")
		hline(img, TILE - 6, q + 5, 6, "wall_top_dark")
		vline(img, TILE - 6, q, 6, "wall_top_light")


func _brick(img: Image, x: int, y: int, w: int, h: int, seed: int) -> void:
	# clip to the tile, so a brick never bleeds into the next tile
	var x0 := maxi(x, 0)
	var x1 := mini(x + w, TILE)
	var y0 := maxi(y, 0)
	var y1 := mini(y + h, TILE)
	if x1 <= x0 or y1 <= y0:
		return
	var base := "wall_mid"
	if noise(x, y, seed) % 7 == 0:
		base = "wall_dark"
	fill(img, x0, y0, x1 - x0, y1 - y0, base)
	hline(img, x0, y0, x1 - x0, "wall_light")
	vline(img, x0, y0, y1 - y0, "wall_light")
	hline(img, x0, y1 - 1, x1 - x0, "wall_dark")
	vline(img, x1 - 1, y0, y1 - y0, "wall_dark")


func _wall_top(img: Image, seed: int) -> void:
	fill(img, 0, 0, TILE, TILE, "wall_top_mid")
	hline(img, 0, 0, TILE, "wall_top_hi")
	hline(img, 0, 1, TILE, "wall_top_light")
	hline(img, 0, TILE - 1, TILE, "wall_top_dark")
	for y in range(8, TILE, 10):
		hline(img, 0, y, TILE, "wall_top_dark")
		hline(img, 0, y + 1, TILE, "wall_top_light")
	for x in range(0, TILE, 16):
		vline(img, x, 0, TILE, "wall_top_dark")
	for i in 12:
		px(img, noise(i, 1, seed) % TILE, noise(1, i, seed) % TILE, "wall_top_hi")


func _roof(img: Image, seed: int, ridge: bool) -> void:
	fill(img, 0, 0, TILE, TILE, "roof_mid")
	# small roof tiles: 6 high, 8 wide, half a tile of offset on every other
	# row. Each has a two-pixel light lip on the top and a dark shadow line
	# under it, so the courses read as rows of tiles and not as bricks.
	for row in 8:
		var sy := row * 6
		var offset := 0 if row % 2 == 0 else 4
		for col in 7:
			var sx := offset + col * 8 - 4
			var x0 := maxi(sx, 0)
			var x1 := mini(sx + 8, TILE)
			if x1 <= x0:
				continue
			fill(img, x0, sy, x1 - x0, 6, "roof_mid")
			hline(img, x0, sy, x1 - x0, "roof_hi")
			hline(img, x0, sy + 1, x1 - x0, "roof_light")
			vline(img, x0, sy, 6, "roof_light")
			hline(img, x0, sy + 5, x1 - x0, "roof_dark")
			vline(img, x1 - 1, sy, 6, "roof_dark")
			if noise(sx, sy, seed) % 9 == 0:
				fill(img, x0 + 2, sy + 3, 3, 2, "roof_dark")
	if ridge:
		# the ridge of the roof, the highest line, so the brightest
		fill(img, 0, 0, TILE, 6, "roof_hi")
		hline(img, 0, 0, TILE, "roof_hi")
		hline(img, 0, 6, TILE, "roof_light")
		hline(img, 0, 7, TILE, "roof_dark")
	# the fascia along the right edge, so the roof has a corner
	fill(img, TILE - 3, 0, 3, TILE, "roof_dark")
	vline(img, TILE - 4, 0, TILE, "roof_light")


func _door(img: Image) -> void:
	# the step, a stone block that sticks out under the door
	fill(img, 4, 40, 40, 8, "curb_mid")
	hline(img, 4, 40, 40, "curb_hi")
	hline(img, 4, 41, 40, "curb_light")
	hline(img, 4, 46, 40, "curb_dark")
	hline(img, 4, 47, 40, "curb_dark")
	# the frame
	fill(img, 9, 6, 30, 34, "frame_mid")
	hline(img, 9, 6, 30, "frame_light")
	vline(img, 9, 6, 34, "frame_light")
	hline(img, 9, 39, 30, "frame_dark")
	vline(img, 38, 6, 34, "frame_dark")
	# the door: four planks, each with a light left edge
	fill(img, 12, 9, 24, 28, "door_mid")
	for plank in 4:
		var px0 := 12 + plank * 6
		fill(img, px0, 9, 6, 28, "door_mid")
		vline(img, px0, 9, 28, "door_light")
		vline(img, px0 + 5, 9, 28, "door_dark")
	hline(img, 12, 9, 24, "door_hi")
	hline(img, 12, 36, 24, "door_dark")
	# a handle on the right, and a small panel line
	fill(img, 32, 24, 2, 3, "bench_metal_hi")
	hline(img, 14, 14, 20, "door_dark")
	hline(img, 14, 30, 20, "door_dark")


func _window(img: Image) -> void:
	# the frame, light on the top and the left
	fill(img, 7, 8, 34, 30, "frame_mid")
	hline(img, 7, 8, 34, "frame_hi")
	vline(img, 7, 8, 30, "frame_light")
	hline(img, 7, 37, 34, "frame_dark")
	vline(img, 40, 8, 30, "frame_dark")
	# the glass
	fill(img, 11, 12, 26, 22, "glass_mid")
	hline(img, 11, 12, 26, "glass_dark")
	vline(img, 11, 12, 22, "glass_dark")
	# two reflections, a step pattern, never a blur
	for i in 18:
		var rx := 12 + i
		var ry := 13 + i
		if ry < 33:
			px(img, rx, ry, "glass_hi")
			px(img, rx + 1, ry, "glass_light")
			px(img, rx, ry + 1, "glass_light")
	for i in 8:
		px(img, 30 + i, 14 + i, "glass_light")
		px(img, 31 + i, 14 + i, "glass_hi")
	# the cross bar of the frame
	fill(img, 11, 22, 26, 2, "frame_light")
	hline(img, 11, 24, 26, "frame_dark")
	# the sill
	fill(img, 5, 38, 38, 3, "frame_hi")
	hline(img, 5, 40, 38, "frame_dark")


# --- the objects -----------------------------------------------------------


func car() -> Image:
	var img := _blank(CAR_SIZE.x, CAR_SIZE.y)
	# the shadow under the car, to the bottom right
	for i in 14:
		var w := 88 - i * 4
		hline(img, 4 + i * 2, 38 + i, w, "shadow_mid", 0.50)
	# the body, with the corners cut so it is not a box
	fill(img, 6, 14, 84, 26, "car_body_mid")
	fill(img, 4, 18, 88, 18, "car_body_mid")
	fill(img, 10, 11, 76, 4, "car_body_mid")
	fill(img, 14, 10, 68, 2, "car_body_mid")
	hline(img, 10, 11, 76, "car_body_light")
	hline(img, 4, 18, 88, "car_body_light")
	vline(img, 4, 18, 18, "car_body_light")
	hline(img, 6, 39, 84, "car_body_dark")
	hline(img, 4, 35, 88, "car_body_dark")
	# a long highlight along the top of the body
	hline(img, 12, 12, 58, "car_body_hi")
	hline(img, 6, 19, 22, "car_body_hi")
	# the cabin, with glass and a reflection
	fill(img, 28, 3, 44, 13, "car_glass_mid")
	fill(img, 30, 0, 40, 4, "car_body_light")
	hline(img, 30, 0, 40, "car_body_hi")
	fill(img, 30, 2, 40, 2, "car_body_mid")
	fill(img, 46, 3, 3, 13, "car_body_mid")
	hline(img, 28, 3, 44, "car_glass_dark")
	vline(img, 28, 3, 13, "car_glass_dark")
	hline(img, 28, 15, 44, "car_glass_dark")
	for i in 10:
		px(img, 32 + i, 4 + i, "car_glass_hi")
		px(img, 33 + i, 4 + i, "car_glass_light")
		px(img, 32 + i, 5 + i, "car_glass_light")
	for i in 6:
		px(img, 60 + i, 5 + i, "car_glass_light")
	# the door line and the handle
	vline(img, 50, 16, 20, "car_body_dark")
	fill(img, 45, 21, 4, 2, "car_body_hi")
	# the wheels, each with a light top and a hub
	for wx in [14, 66]:
		fill(img, wx, 33, 18, 15, "car_tyre_mid")
		hline(img, wx, 33, 18, "car_tyre_hi")
		vline(img, wx, 33, 15, "car_tyre_light")
		hline(img, wx, 46, 18, "car_tyre_dark")
		hline(img, wx, 47, 18, "car_tyre_dark")
		fill(img, wx + 5, 38, 8, 6, "car_tyre_hi")
		fill(img, wx + 6, 39, 6, 4, "car_tyre_light")
		fill(img, wx + 8, 40, 2, 2, "car_tyre_dark")
	# a head light and a tail light
	fill(img, 88, 21, 4, 5, "lamp_glass_light")
	fill(img, 89, 22, 2, 3, "lamp_glass_hi")
	fill(img, 4, 22, 3, 5, "car_body_dark")
	_outline(img, "outline_dark", "outline_light")
	return img


func bench() -> Image:
	var img := _blank(BENCH_SIZE.x, BENCH_SIZE.y)
	# the shadow under the bench, to the bottom right
	for i in 8:
		hline(img, 8 + i * 2, 38 + i, 78 - i * 4, "shadow_mid", 0.32)
	# the metal legs
	for lx in [16, 72]:
		fill(img, lx, 28, 6, 18, "bench_metal_mid")
		vline(img, lx, 28, 18, "bench_metal_light")
		vline(img, lx + 5, 28, 18, "bench_metal_dark")
		hline(img, lx, 45, 6, "bench_metal_dark")
	# the back: four slats, each with a light top and a dark foot
	for i in 4:
		var sy := 4 + i * 5
		fill(img, 8, sy, 80, 4, "bench_wood_mid")
		hline(img, 8, sy, 80, "bench_wood_light")
		hline(img, 8, sy + 1, 80, "bench_wood_mid")
		hline(img, 8, sy + 3, 80, "bench_wood_dark")
	hline(img, 8, 4, 80, "bench_wood_hi")
	# the seat: three slats, seen from above, so a wide light edge
	for i in 3:
		var sy := 26 + i * 5
		fill(img, 6, sy, 84, 4, "bench_wood_mid")
		hline(img, 6, sy, 84, "bench_wood_hi")
		hline(img, 6, sy + 1, 84, "bench_wood_light")
		hline(img, 6, sy + 3, 84, "bench_wood_dark")
	# the arm rests
	for ax in [6, 84]:
		fill(img, ax, 20, 5, 8, "bench_metal_mid")
		hline(img, ax, 20, 5, "bench_metal_hi")
		vline(img, ax + 4, 20, 8, "bench_metal_dark")
	return img


func lamp() -> Image:
	var img := _blank(LAMP_SIZE.x, LAMP_SIZE.y)
	# the base: a wide foot, a narrower block and a collar
	fill(img, 10, 111, 28, 9, "lamp_metal_mid")
	hline(img, 10, 111, 28, "lamp_metal_hi")
	hline(img, 10, 112, 28, "lamp_metal_light")
	hline(img, 10, 118, 28, "lamp_metal_dark")
	hline(img, 10, 119, 28, "lamp_metal_dark")
	fill(img, 15, 101, 18, 10, "lamp_metal_mid")
	hline(img, 15, 101, 18, "lamp_metal_light")
	vline(img, 15, 101, 10, "lamp_metal_hi")
	vline(img, 32, 101, 10, "lamp_metal_dark")
	fill(img, 18, 97, 12, 4, "lamp_metal_mid")
	hline(img, 18, 97, 12, "lamp_metal_light")
	vline(img, 18, 97, 4, "lamp_metal_hi")
	# the pole: six wide, light on the left, dark on the right
	fill(img, 21, 5, 6, 92, "lamp_metal_mid")
	vline(img, 21, 5, 92, "lamp_metal_hi")
	vline(img, 22, 5, 92, "lamp_metal_light")
	vline(img, 26, 5, 92, "lamp_metal_dark")
	# the arm, out to the right, with a bracket under it
	fill(img, 21, 0, 25, 5, "lamp_metal_mid")
	hline(img, 21, 0, 25, "lamp_metal_hi")
	hline(img, 21, 1, 25, "lamp_metal_light")
	hline(img, 21, 4, 25, "lamp_metal_dark")
	# the lantern: a cap, a dark frame, warm glass and a bright core
	fill(img, 27, 5, 18, 4, "lamp_metal_mid")
	hline(img, 27, 5, 18, "lamp_metal_hi")
	fill(img, 28, 9, 16, 20, "lamp_metal_dark")
	vline(img, 28, 9, 20, "lamp_metal_light")
	fill(img, 30, 11, 12, 16, "lamp_glass_mid")
	fill(img, 32, 14, 8, 10, "lamp_glass_light")
	fill(img, 34, 17, 4, 5, "lamp_glass_hi")
	hline(img, 28, 28, 16, "lamp_metal_mid")
	hline(img, 28, 29, 16, "lamp_metal_dark")
	return img


func hedge(seed: int) -> Image:
	var img := _blank(HEDGE_SIZE.x, HEDGE_SIZE.y)
	# the body of the hedge, with a bumpy top
	fill(img, 0, 10, TILE, 38, "hedge_mid")
	for i in 8:
		var hx := i * 6
		var hy := 2 + noise(i, 4, seed) % 3 * 3
		fill(img, hx, hy, 6, 14, "hedge_mid")
		hline(img, hx, hy, 6, "hedge_hi")
		hline(img, hx, hy + 1, 6, "hedge_light")
		px(img, hx + 1, hy - 1, "hedge_hi")
		px(img, hx + 4, hy - 1, "hedge_hi")
	# leaf clusters, a few lighter blobs and a few darker gaps
	for i in 12:
		var cx := noise(i, 13, seed) % 41
		var cy := 12 + noise(13, i, seed) % 28
		fill(img, cx, cy, 5, 3, "hedge_light", 0.75)
		hline(img, cx + 1, cy, 3, "hedge_hi")
	for i in 10:
		var cx := noise(i, 17, seed) % 43
		var cy := 14 + noise(17, i, seed) % 26
		fill(img, cx, cy, 4, 3, "hedge_dark", 0.75)
	# leaves: light on the top left, dark on the bottom right
	for i in 60:
		var lx := noise(i, 3, seed) % TILE
		var ly := 6 + noise(3, i, seed) % 42
		if (lx + ly) % 2 == 0:
			px(img, lx, ly, "hedge_light")
		else:
			px(img, lx, ly, "hedge_dark")
	for i in 20:
		px(img, noise(i, 8, seed) % TILE, 6 + noise(8, i, seed) % 22, "hedge_hi")
	# a dark foot, a light left edge and a dark right edge
	fill(img, 0, 42, TILE, 6, "hedge_dark")
	fill(img, 0, 46, TILE, 2, "shadow_mid", 0.35)
	vline(img, 0, 6, 40, "hedge_light")
	vline(img, TILE - 1, 6, 40, "hedge_dark")
	return img


## The selective outline: dark on the lit side, light on the dark side. It only
## touches a solid pixel that meets an empty one, so it is never a ring around
## everything.
func _outline(img: Image, dark: String, light: String) -> void:
	var solid: Array = []
	for y in img.get_height():
		for x in img.get_width():
			if img.get_pixel(x, y).a > 0.9:
				solid.append(Vector2i(x, y))
	for p: Vector2i in solid:
		if _empty(img, p.x, p.y - 1) or _empty(img, p.x - 1, p.y):
			img.set_pixel(p.x, p.y, ink.color(dark))
		elif _empty(img, p.x, p.y + 1) or _empty(img, p.x + 1, p.y):
			img.set_pixel(p.x, p.y, ink.color(light))


func _empty(img: Image, x: int, y: int) -> bool:
	if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height():
		return true
	return img.get_pixel(x, y).a < 0.5
