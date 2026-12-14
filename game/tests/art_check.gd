extends SceneTree
## Headless check of the style sheet sample: it renders at both sizes, every
## colour in it comes from the palette file, the second size is a whole multiple
## of the first, the lamp lights the pavement, and the depth order shows.
##
##   godot --headless --path game --script res://tests/art_check.gd
##
## Prints "ART OK" and exits 0, or lists the failures and exits 1.

const Sample := preload("res://art/sample.gd")
const Palette := preload("res://world/palette.gd")
const ART_DIR := "res://art"

## Every material the style sheet shades, and the four steps each one needs.
const MATERIALS := [
	"ground",
	"road",
	"pavement",
	"curb",
	"grass",
	"water",
	"wall",
	"wall_top",
	"roof",
	"door",
	"glass",
	"frame",
	"lamp_metal",
	"lamp_glass",
	"car_body",
	"car_glass",
	"car_tyre",
	"bench_wood",
	"bench_metal",
	"bin",
	"fence",
	"hedge",
	"skin",
	"cloth",
	"trouser",
	"hair",
	"shadow",
	"outline",
]
const STEPS := ["_hi", "_light", "_mid", "_dark"]

var failures: Array = []
var sample
var one: Image
var two: Image


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	sample = Sample.new()
	one = sample.render(1)
	two = sample.render(2)
	_test_both_sizes_render()
	_test_every_colour_comes_from_the_palette()
	_test_the_palette_shades_every_material()
	_test_no_colour_is_written_in_the_art_code()
	_test_the_second_size_is_a_whole_multiple()
	_test_the_picture_is_not_blank()
	_test_the_lamp_lights_the_pavement()
	_test_the_person_is_behind_the_lamp_and_in_front_of_the_hedge()
	_test_the_sample_shows_what_it_must()
	if failures.is_empty():
		print("ART OK")
		quit(0)
		return
	for failure: String in failures:
		printerr("ART FAIL: " + failure)
	quit(1)


func _fail(line: String) -> void:
	failures.append(line)


func _test_both_sizes_render() -> void:
	if not sample.errors.is_empty():
		_fail("the sample did not render: " + str(sample.errors))
	if one == null or two == null:
		_fail("the sample made no image")
		return
	if one.get_width() != 960 or one.get_height() != 576:
		_fail("the native size is not 960x576: " + str(one.get_size()))
	if two.get_width() != 1920 or two.get_height() != 1152:
		_fail("the 2x size is not 1920x1152: " + str(two.get_size()))


func _test_every_colour_comes_from_the_palette() -> void:
	if sample.ink == null:
		_fail("the sample has no ink")
		return
	if not sample.ink.missing.is_empty():
		_fail("the picture asked for colours the palette has not: " + str(sample.ink.missing))
	var used: Array = sample.ink.names()
	if used.size() < 40:
		_fail("the picture used only " + str(used.size()) + " palette names")
	var palette = Palette.new()
	if not palette.load_file():
		_fail("the palette does not load: " + str(palette.errors))
		return
	for name: String in used:
		if not palette.has(name):
			_fail("the picture used " + name + ", which the palette file has not")


func _test_the_palette_shades_every_material() -> void:
	var palette = Palette.new()
	if not palette.load_file():
		_fail("the palette does not load")
		return
	for material: String in MATERIALS:
		for step: String in STEPS:
			var name := material + step
			if not palette.has(name):
				_fail("the palette has no " + name)


func _test_no_colour_is_written_in_the_art_code() -> void:
	for file: String in DirAccess.get_files_at(ART_DIR):
		if not file.ends_with(".gd"):
			continue
		var text := FileAccess.get_file_as_string(ART_DIR + "/" + file)
		if text.contains("Color(") or text.contains("Color8("):
			_fail(file + " writes a colour of its own")
		var lines := text.split("\n")
		for i in lines.size():
			var line := String(lines[i])
			if line.strip_edges().begins_with("#"):
				continue
			if _has_hex(line):
				_fail(file + " line " + str(i + 1) + " writes a hex colour")


func _has_hex(line: String) -> bool:
	var i := 0
	while i + 7 <= line.length():
		if line[i] == "#":
			var ok := true
			for j in range(i + 1, i + 7):
				if not "0123456789abcdefABCDEF".contains(line[j]):
					ok = false
					break
			if ok:
				return true
		i += 1
	return false


func _test_the_second_size_is_a_whole_multiple() -> void:
	if one == null or two == null:
		return
	# every second pixel of the 2x picture must be the same pixel of the native
	# one, and its neighbour too, so nothing was blurred or scaled by a fraction
	for i in 400:
		var x := (i * 37) % one.get_width()
		var y := (i * 53) % one.get_height()
		var want := one.get_pixel(x, y)
		if two.get_pixel(x * 2, y * 2) != want:
			_fail("the 2x picture differs at " + str(x) + "," + str(y))
			return
		if two.get_pixel(x * 2 + 1, y * 2 + 1) != want:
			_fail("the 2x picture is not a whole multiple at " + str(x) + "," + str(y))
			return


func _test_the_picture_is_not_blank() -> void:
	if one == null:
		return
	var seen := {}
	for y in one.get_height():
		for x in one.get_width():
			seen[one.get_pixel(x, y).to_html(false)] = true
	if seen.size() < 40:
		_fail("the picture has only " + str(seen.size()) + " colours, so it is flat")


func _test_the_lamp_lights_the_pavement() -> void:
	if one == null:
		return
	# the pool sits under the lantern, on the pavement
	var near := _brightness(one, 10 * 48 + 35, 10 * 48 + 20, 20)
	# the far corner is the roof, away from the lamp
	var far := _brightness(one, 20, 20, 20)
	if near <= far:
		_fail("the lamp pool is not brighter than the far corner: " + str(near) + " vs " + str(far))


func _brightness(img: Image, cx: int, cy: int, size: int) -> float:
	var total := 0.0
	var count := 0
	for y in range(maxi(0, cy - size), mini(img.get_height(), cy + size)):
		for x in range(maxi(0, cx - size), mini(img.get_width(), cx + size)):
			var c := img.get_pixel(x, y)
			total += (c.r + c.g + c.b) / 3.0
			count += 1
	return total / float(maxi(1, count))


func _test_the_person_is_behind_the_lamp_and_in_front_of_the_hedge() -> void:
	var order: Array = sample.draw_order()
	var person := -1
	var lamp := -1
	var hedge := -1
	for i in order.size():
		match String((order[i] as Dictionary)["kind"]):
			"person":
				person = i
			"lamp":
				lamp = i
			"hedge":
				hedge = i
	if person < 0 or lamp < 0 or hedge < 0:
		_fail("the sample has no person, lamp or hedge")
		return
	if not hedge < person:
		_fail("the person is not drawn in front of the hedge")
	if not person < lamp:
		_fail("the person is not drawn behind the lamp post")


func _test_the_sample_shows_what_it_must() -> void:
	var want := ["road", "crossing", "curb", "pavement", "grass", "wall", "window", "door", "ridge"]
	var seen := {}
	for y in Sample.H:
		for x in Sample.W:
			seen[sample.tile_name(x, y)] = true
	for name: String in want:
		if not seen.has(name):
			_fail("the sample has no " + name + " tile")
	var kinds := {}
	for item: Dictionary in sample.actors():
		kinds[String(item["kind"])] = true
	for kind: String in ["car", "bench", "hedge", "lamp", "person"]:
		if not kinds.has(kind):
			_fail("the sample has no " + kind)
