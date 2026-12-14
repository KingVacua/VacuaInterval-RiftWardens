extends RefCounted
## Draws the person, pixel by pixel, into a 48 by 48 image with the feet on the
## bottom edge. The light comes from the top left, the same as every tile: the
## skin and the shirt catch the light on the top and the left, and the outline
## is selective, dark on the lit side and light on the dark side.
##
## The long shadow is drawn on the ground before the person, so it lies under
## the hedge and the lamp post and not over them.

const TILE := 48

var ink


func _init(ink_ref) -> void:
	ink = ink_ref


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


## A long shadow from a point, to the bottom right, because the light is at the
## top left. It is drawn in palette steps, never with a blur.
func long_shadow(img: Image, x: int, y: int, length: int, width: int, alpha := 0.34) -> void:
	for i in length:
		var w := maxi(1, width - int(float(i) * 0.35))
		var sx := x + i
		var sy := y + int(float(i) * 0.45)
		hline(img, sx, sy, w, "shadow_mid", alpha)
		hline(img, sx, sy + 1, w, "shadow_dark", alpha * 0.7)


## The person: shoes, trousers, shirt, arms, hands, head and hair, then a
## selective outline. About 40 pixels tall, so the silhouette reads at once.
func person() -> Image:
	var img := Image.create_empty(TILE, TILE, false, Image.FORMAT_RGBA8)
	img.fill(ink.faded("void", 0.0))
	# shoes: two dark blocks, each with a light top
	for sx in [16, 25]:
		fill(img, sx, 43, 8, 5, "hair_mid")
		hline(img, sx, 43, 8, "hair_light")
		hline(img, sx, 47, 8, "hair_dark")
	# trousers: two legs, light on the left, dark on the right
	for lx in [18, 25]:
		fill(img, lx, 33, 6, 11, "trouser_mid")
		hline(img, lx, 33, 6, "trouser_light")
		hline(img, lx, 43, 6, "trouser_dark")
	# the shirt, with a light top and a dark bottom
	fill(img, 16, 21, 16, 13, "cloth_mid")
	hline(img, 16, 21, 16, "cloth_hi")
	hline(img, 16, 22, 16, "cloth_light")
	vline(img, 16, 21, 13, "cloth_light")
	hline(img, 16, 33, 16, "cloth_dark")
	vline(img, 31, 21, 13, "cloth_dark")
	# the arms, with skin hands
	for ax in [12, 32]:
		fill(img, ax, 22, 4, 10, "cloth_mid")
		vline(img, ax, 22, 10, "cloth_light")
		vline(img, ax + 3, 22, 10, "cloth_dark")
		fill(img, ax, 32, 4, 4, "skin_mid")
		hline(img, ax, 32, 4, "skin_light")
	# the neck
	fill(img, 22, 19, 4, 3, "skin_dark")
	# the head: a rounded block, light on the top left
	fill(img, 18, 8, 12, 12, "skin_mid")
	fill(img, 19, 7, 10, 1, "skin_light")
	fill(img, 17, 9, 1, 9, "skin_light")
	fill(img, 30, 10, 1, 8, "skin_dark")
	fill(img, 19, 19, 10, 1, "skin_dark")
	hline(img, 19, 7, 10, "skin_hi")
	# the hair: the top of the head and the sides
	fill(img, 18, 6, 12, 4, "hair_mid")
	fill(img, 17, 8, 2, 6, "hair_mid")
	fill(img, 29, 8, 2, 5, "hair_mid")
	hline(img, 18, 6, 12, "hair_hi")
	hline(img, 18, 7, 12, "hair_light")
	vline(img, 17, 8, 6, "hair_light")
	# the eyes, two dark pixels, and a shadow under the chin
	px(img, 21, 13, "outline_dark")
	px(img, 26, 13, "outline_dark")
	hline(img, 21, 16, 6, "skin_dark")
	# the outline: dark on the lit side, light on the dark side
	_outline(img, "outline_dark", "outline_light")
	return img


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
