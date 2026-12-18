extends RefCounted
# gdlint: disable=max-file-lines
## Draws one side-view fight picture at 1280 by 720, pixel by pixel, from the
## palette alone. No art file, no filter, no blur, no colour written in code.
##
## The picture follows the numbers the engine already settled: the clock, the
## phase windows (wind-up, active, recovery), the move parts, the camera and
## the environment. A frame is never drawn past the maths' window: progress is
## held to 0..1 and a finished window falls back to the idle pose.
##
## Every colour goes through Ink (res://art/ink.gd), which writes down every
## name and reports any name the palette does not hold.

const Ink := preload("res://art/ink.gd")
const UiStyle := preload("res://controls/ui_style.gd")

const W := 1280
const H := 720
const HORIZON := 356
const FAR_TOP := 356
const GROUND_Y := 470
const NEAR_TOP := 476

const SKY := {
	"day": ["sky_day_dark", "sky_day_mid", "sky_day_light", "sky_day_hi"],
	"dusk": ["sky_dusk_dark", "sky_dusk_mid", "sky_dusk_light", "sky_dusk_hi"],
	"night": ["sky_night_dark", "sky_night_mid", "sky_night_light", "sky_night_hi"],
}

const CATEGORY_COLOUR := {
	"offence_high": "car_body_mid",
	"offence_low": "car_body_light",
	"defence_high": "water_mid",
	"defence_low": "water_light",
	"magic": "weaver_mid",
	"sacred": "lamp_glow_1",
	"powerful": "car_body_dark",
	"weapon": "fence_mid",
	"surroundings": "hedge_mid",
}

const GLYPHS := {
	" ": ["000", "000", "000", "000", "000"],
	"A": ["010", "101", "111", "101", "101"],
	"B": ["110", "101", "110", "101", "110"],
	"C": ["011", "100", "100", "100", "011"],
	"D": ["110", "101", "101", "101", "110"],
	"E": ["111", "100", "110", "100", "111"],
	"F": ["111", "100", "110", "100", "100"],
	"G": ["011", "100", "101", "101", "011"],
	"H": ["101", "101", "111", "101", "101"],
	"I": ["111", "010", "010", "010", "111"],
	"J": ["001", "001", "001", "101", "010"],
	"K": ["101", "101", "110", "101", "101"],
	"L": ["100", "100", "100", "100", "111"],
	"M": ["101", "111", "111", "101", "101"],
	"N": ["101", "111", "111", "111", "101"],
	"O": ["010", "101", "101", "101", "010"],
	"P": ["110", "101", "110", "100", "100"],
	"Q": ["010", "101", "101", "111", "011"],
	"R": ["110", "101", "110", "101", "101"],
	"S": ["011", "100", "010", "001", "110"],
	"T": ["111", "010", "010", "010", "010"],
	"U": ["101", "101", "101", "101", "111"],
	"V": ["101", "101", "101", "101", "010"],
	"W": ["101", "101", "111", "111", "101"],
	"X": ["101", "101", "010", "101", "101"],
	"Y": ["101", "101", "010", "010", "010"],
	"Z": ["111", "001", "010", "100", "111"],
	"0": ["111", "101", "101", "101", "111"],
	"1": ["010", "110", "010", "010", "111"],
	"2": ["110", "001", "010", "100", "111"],
	"3": ["110", "001", "010", "001", "110"],
	"4": ["101", "101", "111", "001", "001"],
	"5": ["111", "100", "110", "001", "110"],
	"6": ["011", "100", "110", "101", "010"],
	"7": ["111", "001", "010", "010", "010"],
	"8": ["010", "101", "010", "101", "010"],
	"9": ["010", "101", "011", "001", "110"],
	"%": ["101", "001", "010", "100", "101"],
	".": ["000", "000", "000", "000", "010"],
	",": ["000", "000", "000", "010", "100"],
	"-": ["000", "000", "111", "000", "000"],
	"+": ["000", "010", "111", "010", "000"],
	":": ["000", "010", "000", "010", "000"],
	"/": ["001", "001", "010", "100", "100"],
	"(": ["010", "100", "100", "100", "010"],
	")": ["010", "001", "001", "001", "010"],
}

var ink
var errors: Array = []
var _img: Image
## Settings set by the fight view. Defaults keep the old picture exactly.
var colorblind := false
var shadows_level := "high"
var effects_level := "high"
var reduce_motion := false


## One picture from one fight state. The state is what Fight.state_for sends.
func render(state: Dictionary) -> Image:
	errors = []
	ink = Ink.new()
	if not ink.load_palette():
		errors.append("the palette did not load")
	_img = Image.create_empty(W, H, false, Image.FORMAT_RGBA8)
	_img.fill(ink.color("sky_day_mid"))
	var setup: Dictionary = state.get("setup", {})
	var env: Dictionary = state.get("env", {})
	var time := String(state.get("time_of_day", setup.get("time", "day")))
	var spot: Dictionary = state.get("spot", {})
	var spot_index := int(state.get("spot_index", int(spot.get("index", 0))))
	var props: Array = setup.get("props", [])
	if not spot.is_empty() and spot.has("props"):
		props = spot.get("props", props)
	var prop_states: Dictionary = state.get("prop_states", {})
	var place: Dictionary = setup.get("place", {})
	var ground := String(place.get("ground", "pavement"))
	if env.has("ground"):
		ground = String(env["ground"].get("base", ground))
	_sky(time)
	_backdrop(time)
	_spot_sign(spot_index)
	_far_band(ground)
	_near_band(ground)
	_env_ground(env)
	_ground_line()
	_crowd(env)
	var lanterns: Array = []
	_props(props, lanterns, prop_states)
	if not reduce_motion:
		_env_weather(env)
	if shadows_level != "off":
		_fighter_shadows(state)
	_fighters(state)
	_env_light(time, env, lanterns)
	_lamp_glow(lanterns)
	_ambient(time)
	if not reduce_motion:
		_stop_flash(state)
	_hud(state)
	_fight_panels(state)
	return _img


## Where each fighter stands and how tall it is, for a distance of 0 to 6.
static func placement(distance_value: int) -> Dictionary:
	var d := clampi(distance_value, 0, 6)
	return {
		"height": 312 - d * 16,
		"left_x": 516 - d * 34,
		"right_x": 764 + d * 34,
		"feet_y": GROUND_Y,
	}


# --- the small tools -------------------------------------------------------


func rect(x: int, y: int, w: int, h: int, name: String, alpha := 1.0) -> void:
	if w <= 0 or h <= 0:
		return
	var x0 := clampi(x, 0, W)
	var y0 := clampi(y, 0, H)
	var x1 := clampi(x + w, 0, W)
	var y1 := clampi(y + h, 0, H)
	if x1 <= x0 or y1 <= y0:
		return
	var color: Color = ink.faded(name, alpha) if alpha < 1.0 else ink.color(name)
	_img.fill_rect(Rect2i(x0, y0, x1 - x0, y1 - y0), color)


func _fill(img: Image, x: int, y: int, w: int, h: int, name: String, alpha := 1.0) -> void:
	if w <= 0 or h <= 0:
		return
	var x0 := clampi(x, 0, img.get_width())
	var y0 := clampi(y, 0, img.get_height())
	var x1 := clampi(x + w, 0, img.get_width())
	var y1 := clampi(y + h, 0, img.get_height())
	if x1 <= x0 or y1 <= y0:
		return
	var color: Color = ink.faded(name, alpha) if alpha < 1.0 else ink.color(name)
	img.fill_rect(Rect2i(x0, y0, x1 - x0, y1 - y0), color)


func _blit(img: Image, src: Image, x: int, y: int) -> void:
	img.blend_rect(src, Rect2i(Vector2i.ZERO, src.get_size()), Vector2i(x, y))


func _over(under: Color, over: Color) -> Color:
	var a: float = over.a
	var out: Color = under
	out.r = under.r * (1.0 - a) + over.r * a
	out.g = under.g * (1.0 - a) + over.g * a
	out.b = under.b * (1.0 - a) + over.b * a
	out.a = 1.0
	return out


func _sky(time: String) -> void:
	var bands: Array = SKY.get(time, SKY["day"])
	var edges := [0, int(HORIZON * 0.34), int(HORIZON * 0.6), int(HORIZON * 0.84), HORIZON]
	for i in bands.size():
		rect(0, int(edges[i]), W, int(edges[i + 1]) - int(edges[i]), String(bands[i]))
	# a stepped bright patch in the top left, because the light is from there
	rect(0, 0, 240, 14, String(bands[3]), 0.18)
	rect(0, 14, 180, 12, String(bands[3]), 0.12)
	rect(0, 26, 120, 10, String(bands[3]), 0.08)


func _backdrop(time: String) -> void:
	var lit := time != "day"
	_building(60, 230, 168, lit, time)
	_building(320, 214, 214, lit, time)
	_building(560, 250, 152, lit, time)
	_building(840, 220, 196, lit, time)
	_building(1080, 180, 146, lit, time)
	# a hard band of far pavement at the foot of the buildings
	rect(0, HORIZON - 14, W, 14, "pavement_mid")
	rect(0, HORIZON - 14, W, 2, "pavement_light")
	rect(0, HORIZON - 2, W, 2, "pavement_dark")


func _building(x: int, w: int, h: int, lit: bool, time: String) -> void:
	var top := HORIZON - 14 - h
	# wall face, light on the top and left, dark on the right and bottom
	rect(x, top, w, h, "wall_mid")
	rect(x, top, w, 5, "wall_light")
	rect(x, top, 5, h, "wall_light")
	rect(x + w - 6, top, 6, h, "wall_dark")
	rect(x, top + h - 8, w, 8, "wall_dark")
	# a slate roof with a ridge and a dark fascia
	var roof_h := 30
	rect(x - 8, top - roof_h + 12, w + 16, roof_h, "roof_mid")
	rect(x - 8, top - roof_h + 12, w + 16, 5, "roof_light")
	rect(x - 8, top - roof_h + 30, w + 16, 6, "roof_dark")
	for i in 6:
		var rx := x - 8 + i * ((w + 16) / 6)
		rect(rx, top - roof_h + 17, 3, roof_h - 8, "roof_dark", 0.55)
	rect(x + w - 4, top - roof_h + 12, 6, roof_h, "roof_dark")
	# windows: warm at dusk and night, cool glass by day
	var glass := "glass_dark"
	var shine := "glass_light"
	if lit:
		glass = "lamp_glass_mid" if time == "dusk" else "lamp_glass_dark"
		shine = "lamp_glow_1"
	var cols := maxi(2, (w - 30) / 56)
	var rows := maxi(1, (h - 46) / 62)
	for row in rows:
		for col in cols:
			var wx := x + 22 + col * 56
			var wy := top + 22 + row * 62
			if wy + 38 > HORIZON - 30:
				continue
			rect(wx, wy, 34, 40, "frame_mid")
			rect(wx, wy, 34, 3, "frame_hi")
			rect(wx, wy, 3, 40, "frame_light")
			rect(wx + 31, wy, 3, 40, "frame_dark")
			rect(wx + 4, wy + 4, 26, 32, glass)
			rect(wx + 4, wy + 4, 26, 3, "glass_dark")
			if lit:
				rect(wx + 8, wy + 10, 6, 8, shine)
				rect(wx + 9, wy + 16, 12, 8, glass)
			else:
				rect(wx + 9, wy + 10, 4, 12, shine, 0.75)
				rect(wx + 10, wy + 12, 3, 8, shine, 0.5)
			rect(wx + 16, wy + 4, 2, 32, "frame_mid")


func _far_band(ground: String) -> void:
	var base := "pavement_mid"
	var light := "pavement_light"
	var dark := "pavement_dark"
	if ground == "road":
		base = "road_light"
		light = "road_hi"
		dark = "road_mid"
	elif ground == "grass":
		base = "grass_mid"
		light = "grass_light"
		dark = "grass_dark"
	rect(0, FAR_TOP, W, GROUND_Y - FAR_TOP, base)
	# a haze band at the far edge, in whole steps
	rect(0, FAR_TOP, W, 26, light, 0.35)
	rect(0, FAR_TOP, W, 3, light)
	rect(0, GROUND_Y - 16, W, 16, dark, 0.45)
	if ground == "grass":
		for i in 26:
			var gx := (i * 53 + 17) % W
			var gy := FAR_TOP + 34 + (i * 29) % 70
			rect(gx, gy, 14, 3, "grass_light", 0.6)
			rect(gx + 2, gy - 3, 4, 3, "grass_hi", 0.6)
			rect(gx + 4, gy + 3, 12, 2, "grass_dark", 0.6)
	else:
		# receding seams, closer together as they go back
		for i in 9:
			var y := FAR_TOP + 42 + i * 8
			rect(0, y, W, 2, dark, 0.35)
		for i in 12:
			var x := 20 + i * 110 + (i % 2) * 20
			rect(x, FAR_TOP + 28, 3, GROUND_Y - FAR_TOP - 28, dark, 0.25)
		for i in 14:
			var rx := (i * 97 + 31) % W
			rect(rx, FAR_TOP + 60 + (i * 17) % 44, 22, 2, light, 0.3)


func _near_band(ground: String) -> void:
	var base := "pavement_mid"
	var light := "pavement_light"
	var dark := "pavement_dark"
	if ground == "road":
		base = "road_mid"
		light = "road_light"
		dark = "road_dark"
	elif ground == "grass":
		base = "grass_dark"
		light = "grass_mid"
		dark = "grass_dark"
	rect(0, NEAR_TOP, W, H - NEAR_TOP, base)
	# the curb runs along the top of the near band
	rect(0, NEAR_TOP, W, 18, "curb_mid")
	rect(0, NEAR_TOP, W, 3, "curb_hi")
	rect(0, NEAR_TOP + 3, W, 3, "curb_light")
	rect(0, NEAR_TOP + 15, W, 3, "curb_dark")
	for x in range(0, W, 160):
		rect(x, NEAR_TOP + 4, 3, 12, "curb_dark")
		rect(x + 3, NEAR_TOP + 4, 2, 10, "curb_light", 0.6)
	# big slabs in two rows, each lit on its top left and dark on its bottom right
	if ground != "grass":
		for row in 2:
			var y0 := NEAR_TOP + 20 + row * 112
			for col in 5:
				var x0 := col * 256 + (row % 2) * 64 - 32
				rect(x0, y0, 256, 112, base)
				rect(x0, y0, 256, 4, light)
				rect(x0, y0, 4, 112, light)
				rect(x0, y0 + 110, 256, 2, dark)
				rect(x0 + 254, y0, 2, 112, dark)
				rect(x0 + 4, y0 + 110, 252, 2, dark, 0.6)
				for i in 3:
					var sx := x0 + 30 + (i * 83 + row * 40) % 190
					var sy := y0 + 22 + (i * 47 + col * 23) % 70
					rect(sx, sy, 26, 2, light, 0.5)
					rect(sx + 4, sy + 2, 16, 2, dark, 0.5)
	else:
		for i in 46:
			var gx := (i * 71 + 9) % W
			var gy := NEAR_TOP + 30 + (i * 37) % 190
			rect(gx, gy, 18, 3, "grass_light", 0.55)
			rect(gx + 3, gy - 4, 5, 4, "grass_hi", 0.6)
			rect(gx + 5, gy + 3, 14, 3, "grass_dark", 0.6)
	# the foreground falls darker, in one whole step
	rect(0, H - 26, W, 26, "shadow_mid", 0.28)
	rect(0, H - 26, W, 3, "outline_dark", 0.5)


func _ground_line() -> void:
	rect(0, GROUND_Y - 2, W, 2, "outline_light")
	rect(0, GROUND_Y, W, NEAR_TOP - GROUND_Y, "outline_dark")
	rect(0, GROUND_Y + 1, W, 2, "outline_mid")


# --- props near the ground line --------------------------------------------


func _spot_sign(spot_index: int) -> void:
	if spot_index <= 0:
		return
	rect(118, HORIZON - 190, 10, 170, "lamp_metal_mid")
	rect(118, HORIZON - 190, 10, 4, "lamp_metal_hi")
	rect(128, HORIZON - 196, 104, 42, "fence_mid")
	rect(128, HORIZON - 196, 104, 5, "fence_hi")
	rect(128, HORIZON - 162, 104, 4, "fence_dark")
	_text(140, HORIZON - 186, "SPOT 2", "text", 2)


func _props(props: Array, lanterns: Array, prop_states: Dictionary = {}) -> void:
	var xs := [212, 1068]
	for i in props.size():
		if i >= xs.size():
			break
		var pid := String(props[i])
		var state := String((prop_states.get(pid, {}) as Dictionary).get("state", "standing"))
		_prop(pid, int(xs[i]), GROUND_Y, lanterns, state)


func _prop_shadow(x: int, y: int, w: int, h: int) -> void:
	if shadows_level == "off":
		return
	var stripes := h
	if shadows_level == "low":
		stripes = maxi(1, h / 2)
	for i in stripes:
		var ww := w - i * 6
		if ww <= 0:
			break
		rect(x - w / 2 + 8 + i * 3, y - 4 + i, ww, 2, "shadow_mid", 0.34)


func _prop(pid: String, x: int, y: int, lanterns: Array, state := "standing") -> void:
	if state == "moved" and pid == "bin":
		_prop_bin_moved(x, y)
	elif state == "broken" and pid == "lamp":
		_prop_lamp_broken(x, y)
	elif state == "moved" and pid == "bench":
		_prop_bench_moved(x, y)
	elif state == "moved" and pid == "car":
		_prop_car_moved(x, y)
	elif state == "broken" and pid == "fence":
		_prop_fence_broken(x, y)
	elif state == "moved" and pid == "hedge":
		_prop_hedge(x + 28, y)
	elif state == "moved" and pid == "pond":
		_prop_pond(x, y)
		for i in 4:
			rect(x - 90 + i * 54, y - 34 + i * 4, 38, 3, "water_hi")
			rect(x - 74 + i * 54, y - 28 + i * 4, 24, 2, "water_light")
	else:
		match pid:
			"car":
				_prop_car(x, y)
			"bench":
				_prop_bench(x, y)
			"bin":
				_prop_bin(x, y)
			"lamp":
				_prop_lamp(x, y, lanterns)
			"fence":
				_prop_fence(x, y)
			"hedge":
				_prop_hedge(x, y)
			"pond":
				_prop_pond(x, y)


func _prop_car(x: int, y: int) -> void:
	_prop_shadow(x, y, 280, 14)
	# body with cut corners, front to the right
	rect(x - 150, y - 78, 300, 56, "car_body_mid")
	rect(x - 142, y - 96, 284, 22, "car_body_mid")
	rect(x - 120, y - 108, 220, 16, "car_body_mid")
	rect(x - 120, y - 108, 220, 4, "car_body_light")
	rect(x - 142, y - 96, 284, 4, "car_body_light")
	rect(x - 150, y - 78, 300, 4, "car_body_hi")
	rect(x - 150, y - 24, 300, 4, "car_body_dark")
	rect(x - 6, y - 100, 10, 78, "car_body_dark")
	# cabin and glass with a hard reflection
	rect(x - 108, y - 148, 190, 42, "car_body_mid")
	rect(x - 108, y - 148, 190, 5, "car_body_hi")
	rect(x - 100, y - 142, 78, 34, "car_glass_mid")
	rect(x - 100, y - 142, 78, 4, "car_glass_dark")
	rect(x - 100, y - 142, 4, 34, "car_glass_dark")
	rect(x - 14, y - 142, 86, 34, "car_glass_mid")
	rect(x - 14, y - 142, 86, 4, "car_glass_dark")
	rect(x - 14, y - 142, 4, 34, "car_glass_dark")
	rect(x - 88, y - 136, 10, 24, "car_glass_hi")
	rect(x - 76, y - 136, 6, 16, "car_glass_light")
	rect(x + 8, y - 136, 12, 24, "car_glass_light")
	rect(x + 24, y - 136, 6, 14, "car_glass_hi")
	# door line, handle, lights
	rect(x + 42, y - 100, 3, 74, "car_body_dark")
	rect(x + 24, y - 78, 16, 5, "car_body_hi")
	rect(x + 146, y - 74, 12, 12, "lamp_glass_light")
	rect(x + 150, y - 72, 6, 8, "lamp_glass_hi")
	rect(x - 152, y - 74, 10, 12, "car_body_dark")
	# wheels: stepped dark rings with a light hub
	for wx in [x - 88, x + 84]:
		_prop_wheel(wx, y - 26, 46)


func _prop_wheel(cx: int, cy: int, size: int) -> void:
	var half := size / 2
	rect(cx - half, cy - half, size, size, "car_tyre_mid")
	rect(cx - half + 6, cy - half, size - 12, 4, "car_tyre_hi")
	rect(cx - half, cy - half, 4, size, "car_tyre_light")
	rect(cx - half + 8, cy + half - 4, size - 8, 4, "car_tyre_dark")
	rect(cx - 12, cy - 12, 24, 24, "car_tyre_hi")
	rect(cx - 8, cy - 8, 16, 16, "car_tyre_light")
	rect(cx - 4, cy - 4, 8, 8, "car_tyre_dark")


func _prop_bench(x: int, y: int) -> void:
	_prop_shadow(x, y, 200, 10)
	for lx in [x - 90, x + 78]:
		rect(lx, y - 40, 14, 38, "bench_metal_mid")
		rect(lx, y - 40, 14, 4, "bench_metal_hi")
		rect(lx, y - 40, 4, 38, "bench_metal_light")
		rect(lx + 11, y - 40, 3, 38, "bench_metal_dark")
	for i in 4:
		var sy := y - 112 + i * 14
		rect(x - 110, sy, 220, 11, "bench_wood_mid")
		rect(x - 110, sy, 220, 4, "bench_wood_light")
		rect(x - 110, sy, 4, 11, "bench_wood_hi")
		rect(x - 110, sy + 8, 220, 3, "bench_wood_dark")
	for i in 3:
		var sy := y - 52 + i * 14
		rect(x - 114, sy, 228, 11, "bench_wood_mid")
		rect(x - 114, sy, 228, 4, "bench_wood_hi")
		rect(x - 114, sy, 4, 11, "bench_wood_light")
		rect(x - 114, sy + 8, 228, 3, "bench_wood_dark")
	for ax in [x - 114, x + 102]:
		rect(ax, y - 82, 12, 34, "bench_metal_mid")
		rect(ax, y - 82, 12, 5, "bench_metal_hi")
		rect(ax + 9, y - 82, 3, 34, "bench_metal_dark")


func _prop_bin(x: int, y: int) -> void:
	_prop_shadow(x, y, 78, 10)
	rect(x - 34, y - 92, 68, 86, "bin_mid")
	rect(x - 40, y - 102, 80, 14, "bin_light")
	rect(x - 40, y - 102, 80, 4, "bin_hi")
	rect(x - 34, y - 92, 6, 86, "bin_light")
	rect(x - 34, y - 92, 68, 4, "bin_hi")
	rect(x + 28, y - 92, 6, 86, "bin_dark")
	rect(x - 34, y - 12, 68, 6, "bin_dark")
	for i in 3:
		rect(x - 30, y - 74 + i * 24, 60, 4, "bin_dark", 0.8)
		rect(x - 30, y - 70 + i * 24, 60, 3, "bin_light", 0.5)
	rect(x - 6, y - 108, 12, 6, "bin_dark")


func _prop_lamp(x: int, y: int, lanterns: Array) -> void:
	_prop_shadow(x, y, 60, 16)
	# base, collar and pole, light on the left
	rect(x - 26, y - 20, 52, 18, "lamp_metal_mid")
	rect(x - 26, y - 20, 52, 4, "lamp_metal_hi")
	rect(x - 26, y - 20, 4, 18, "lamp_metal_light")
	rect(x + 20, y - 20, 6, 18, "lamp_metal_dark")
	rect(x - 16, y - 46, 32, 26, "lamp_metal_mid")
	rect(x - 16, y - 46, 32, 4, "lamp_metal_light")
	rect(x - 16, y - 46, 4, 26, "lamp_metal_hi")
	rect(x + 12, y - 46, 4, 26, "lamp_metal_dark")
	rect(x - 7, y - 330, 14, 284, "lamp_metal_mid")
	rect(x - 7, y - 330, 4, 284, "lamp_metal_hi")
	rect(x - 3, y - 330, 3, 284, "lamp_metal_light")
	rect(x + 4, y - 330, 3, 284, "lamp_metal_dark")
	# arm out to the right and the lantern
	rect(x - 7, y - 344, 64, 14, "lamp_metal_mid")
	rect(x - 7, y - 344, 64, 4, "lamp_metal_hi")
	rect(x - 7, y - 334, 64, 4, "lamp_metal_dark")
	rect(x + 34, y - 332, 40, 10, "lamp_metal_dark")
	rect(x + 34, y - 332, 40, 3, "lamp_metal_hi")
	rect(x + 32, y - 322, 44, 54, "lamp_metal_dark")
	rect(x + 32, y - 322, 5, 54, "lamp_metal_light")
	rect(x + 38, y - 314, 32, 38, "lamp_glass_mid")
	rect(x + 44, y - 306, 20, 22, "lamp_glass_light")
	rect(x + 49, y - 300, 10, 10, "lamp_glass_hi")
	rect(x + 32, y - 276, 44, 8, "lamp_metal_mid")
	rect(x + 32, y - 276, 44, 3, "lamp_metal_hi")
	lanterns.append(Vector2(x + 54, y - 296))


func _prop_fence(x: int, y: int) -> void:
	_prop_shadow(x, y, 210, 10)
	for i in 5:
		var px := x - 108 + i * 54
		rect(px, y - 96, 14, 96, "fence_mid")
		rect(px, y - 96, 14, 4, "fence_hi")
		rect(px, y - 96, 4, 96, "fence_light")
		rect(px + 11, y - 96, 3, 96, "fence_dark")
		rect(px + 3, y - 102, 8, 6, "fence_light")
		rect(px + 5, y - 106, 4, 4, "fence_hi")
	for ry in [y - 78, y - 34]:
		rect(x - 116, ry, 232, 12, "fence_mid")
		rect(x - 116, ry, 232, 4, "fence_hi")
		rect(x - 116, ry, 4, 12, "fence_light")
		rect(x - 116, ry + 9, 232, 3, "fence_dark")


func _prop_hedge(x: int, y: int) -> void:
	_prop_shadow(x, y, 250, 12)
	rect(x - 124, y - 88, 248, 88, "hedge_mid")
	var tops := [y - 108, y - 114, y - 102, y - 118, y - 106, y - 112, y - 100]
	for i in 7:
		var hx := x - 124 + i * 36
		var top := int(tops[i])
		rect(hx, top, 38, y - 88 - top, "hedge_mid")
		rect(hx, top, 38, 5, "hedge_hi")
		rect(hx, top, 5, y - 88 - top, "hedge_light")
		rect(hx + 3, top - 4, 8, 4, "hedge_hi")
		rect(hx + 24, top - 2, 6, 3, "hedge_hi")
		rect(hx + 34, top, 4, 30, "hedge_dark")
	for i in 14:
		var lx := x - 112 + (i * 53) % 220
		var ly := y - 84 + (i * 29) % 74
		rect(lx, ly, 18, 8, "hedge_light", 0.7)
		rect(lx + 4, ly, 8, 3, "hedge_hi")
		rect(lx + 6, ly + 8, 14, 6, "hedge_dark", 0.6)
	rect(x - 124, y - 14, 248, 14, "hedge_dark")
	rect(x - 124, y - 88, 5, 88, "hedge_light")
	rect(x + 119, y - 88, 5, 88, "hedge_dark")


func _prop_pond(x: int, y: int) -> void:
	# a flat pond on the far band: stepped oval, ripples, light from the left
	rect(x - 168, y - 42, 336, 36, "water_mid")
	rect(x - 148, y - 52, 296, 10, "water_mid")
	rect(x - 132, y - 58, 264, 6, "water_mid")
	rect(x - 156, y - 42, 312, 4, "water_light")
	rect(x - 164, y - 42, 4, 32, "water_dark")
	rect(x + 160, y - 42, 4, 32, "water_dark")
	rect(x - 150, y - 10, 300, 6, "water_dark")
	for i in 5:
		var ry := y - 46 + i * 7
		var rx := x - 120 + i * 24
		var rw := 240 - i * 46
		rect(rx, ry, rw, 3, "water_light")
		if i % 2 == 0:
			rect(rx + 22, ry - 2, 62, 2, "water_hi")
		rect(rx + 12, ry + 3, rw - 30, 2, "water_dark", 0.6)


func _prop_bin_moved(x: int, y: int) -> void:
	_prop_shadow(x, y, 104, 8)
	rect(x - 52, y - 34, 104, 30, "bin_mid")
	rect(x - 46, y - 40, 92, 8, "bin_light")
	rect(x - 46, y - 40, 92, 3, "bin_hi")
	rect(x - 52, y - 34, 8, 30, "bin_light")
	rect(x + 44, y - 34, 8, 30, "bin_dark")
	rect(x - 40, y - 34, 80, 3, "bin_hi")
	rect(x - 40, y - 10, 80, 6, "bin_dark")
	for i in 3:
		rect(x - 28 + i * 24, y - 30, 4, 24, "bin_dark")


func _prop_lamp_broken(x: int, y: int) -> void:
	_prop_shadow(x, y, 84, 12)
	rect(x - 26, y - 20, 52, 18, "lamp_metal_mid")
	rect(x - 26, y - 20, 52, 4, "lamp_metal_hi")
	rect(x - 26, y - 20, 4, 18, "lamp_metal_light")
	rect(x + 20, y - 20, 6, 18, "lamp_metal_dark")
	rect(x - 7, y - 152, 14, 136, "lamp_metal_mid")
	rect(x - 7, y - 152, 4, 136, "lamp_metal_hi")
	rect(x + 4, y - 152, 3, 136, "lamp_metal_dark")
	for i in 5:
		rect(x - 2 + i * 10, y - 160 + i * 6, 12, 10, "lamp_metal_mid")
		rect(x - 2 + i * 10, y - 160 + i * 6, 12, 3, "lamp_metal_hi")
	rect(x + 46, y - 30, 44, 22, "lamp_metal_dark")
	rect(x + 52, y - 26, 24, 14, "lamp_glass_dark")
	rect(x + 58, y - 22, 8, 6, "lamp_glass_mid")
	rect(x + 30, y - 6, 10, 4, "lamp_glass_dark")
	rect(x + 96, y - 4, 8, 3, "lamp_glass_dark")


func _prop_bench_moved(x: int, y: int) -> void:
	_prop_shadow(x, y, 220, 10)
	for i in 3:
		rect(x - 110 + i * 8, y - 34 - i * 4, 220 - i * 16, 10, "bench_wood_mid")
		rect(x - 110 + i * 8, y - 34 - i * 4, 220 - i * 16, 4, "bench_wood_hi")
		rect(x - 110 + i * 8, y - 28 - i * 4, 220 - i * 16, 3, "bench_wood_dark")
	for lx in [x - 98, x + 74]:
		rect(lx, y - 48, 14, 44, "bench_metal_mid")
		rect(lx, y - 48, 14, 4, "bench_metal_hi")
		rect(lx, y - 48, 4, 44, "bench_metal_light")
		rect(lx + 11, y - 48, 3, 44, "bench_metal_dark")


func _prop_car_moved(x: int, y: int) -> void:
	_prop_car(x + 34, y)
	rect(x + 60, y - 20, 12, 6, "car_body_hi")
	rect(x + 150, y - 44, 14, 8, "car_glass_dark")


func _prop_fence_broken(x: int, y: int) -> void:
	_prop_shadow(x, y, 190, 10)
	for i in 5:
		if i == 2:
			continue
		var px := x - 108 + i * 54
		rect(px, y - 72 + (i % 2) * 14, 14, 72 - (i % 2) * 14, "fence_mid")
		rect(px, y - 72 + (i % 2) * 14, 14, 4, "fence_hi")
		rect(px, y - 72 + (i % 2) * 14, 4, 72, "fence_light")
		rect(px + 11, y - 72, 3, 72, "fence_dark")
	rect(x - 116, y - 78, 96, 10, "fence_mid")
	rect(x - 116, y - 78, 96, 3, "fence_hi")
	rect(x + 20, y - 34, 96, 10, "fence_mid")
	rect(x + 20, y - 34, 96, 3, "fence_hi")
	rect(x - 30, y - 8, 90, 6, "fence_dark")
	rect(x + 44, y - 12, 54, 5, "fence_mid")


# --- the two fighters ------------------------------------------------------

# --- environment on the picture --------------------------------------------


func _env_ground(env: Dictionary) -> void:
	var g: Dictionary = env.get("ground", {})
	var condition := String(g.get("condition", "dry"))
	var base := String(g.get("base", "pavement"))
	if condition == "wet":
		for i in 6:
			var y := FAR_TOP + 22 + i * 14
			rect(60 + (i % 2) * 420, y, 260, 4, "water_light", 0.35)
			rect(80 + (i % 2) * 420, y + 4, 160, 2, "sky_day_light", 0.45)
			rect(680 - (i % 2) * 80, y + 6, 180, 3, "road_hi", 0.45)
		for i in 5:
			var y2 := NEAR_TOP + 40 + i * 36
			rect(90 + i * 220, y2, 210, 8, "water_mid", 0.22)
			var shine := "sky_day_light" if base == "road" else "pavement_hi"
			rect(110 + i * 220, y2, 130, 3, shine, 0.35)
	elif condition == "mud":
		for i in 7:
			var y3 := FAR_TOP + 24 + i * 12
			rect(40 + (i * 173) % 1100, y3, 120, 5, "ground_dark", 0.6)
			rect(70 + (i * 211) % 1000, y3 + 3, 70, 2, "ground_mid", 0.5)
	elif condition == "gravel":
		for i in 40:
			var gx := (i * 97 + 31) % W
			var gy := FAR_TOP + 20 + (i * 37) % 84
			rect(gx, gy, 7, 3, "pavement_light", 0.55)
			rect(gx + 2, gy + 2, 5, 2, "pavement_dark", 0.55)
	elif condition == "slope":
		for i in 4:
			rect(0, FAR_TOP + 12 + i * 22, W, 6, "ground_light", 0.35)
			rect(0, FAR_TOP + 18 + i * 22, W, 3, "ground_dark", 0.35)
	elif condition == "stairs":
		for i in 5:
			rect(0, FAR_TOP + 10 + i * 18, W, 7, "curb_mid", 0.5)
			rect(0, FAR_TOP + 10 + i * 18, W, 2, "curb_hi", 0.6)
			rect(0, FAR_TOP + 17 + i * 18, W, 2, "curb_dark", 0.6)


func _crowd(env: Dictionary) -> void:
	var key := String(env.get("crowd", "quiet"))
	if not key in ["noisy", "gathered", "shouting"]:
		return
	for i in 20:
		var x := 20 + i * 64
		var h := 34 + (i % 3) * 12
		rect(x, FAR_TOP - h, 26, h, "shadow_mid", 0.65)
		rect(x + 4, FAR_TOP - h - 12, 18, 12, "shadow_dark", 0.7)
		rect(x + 30, FAR_TOP - h + 6, 22, h - 6, "shadow_dark", 0.55)
		rect(x + 34, FAR_TOP - h - 8, 14, 10, "shadow_mid", 0.6)
	if key == "shouting":
		for i in 12:
			var sx := 26 + i * 106
			rect(sx, FAR_TOP - 74, 8, 18, "shadow_dark", 0.6)
			rect(sx + 4, FAR_TOP - 80, 12, 8, "shadow_mid", 0.6)


func _effect_count(base: int) -> int:
	if effects_level == "low":
		return maxi(1, base / 4)
	if effects_level == "medium":
		return maxi(1, base / 2)
	return base


func _env_weather(env: Dictionary) -> void:
	var weather := String(env.get("weather", "clear"))
	if weather in ["rain", "rain_heavy", "downpour"]:
		var drops := 90
		if weather == "rain_heavy":
			drops = 140
		elif weather == "downpour":
			drops = 190
		drops = _effect_count(drops)
		for i in drops:
			var x := (i * 131 + 17) % W
			var y := (i * 73 + 29) % (H - 80)
			rect(x, y, 3, 22, "sky_day_light", 0.42)
			rect(x + 3, y + 6, 2, 12, "water_light", 0.35)
		for i in 12 + (drops - 90) / 10:
			var px := (i * 109 + 53) % (W - 80)
			var py := NEAR_TOP + 20 + (i * 43) % 180
			rect(px, py, 46, 3, "water_light", 0.5)
			rect(px + 10, py + 3, 24, 2, "sky_day_light", 0.4)
	elif weather in ["wind", "wind_gust", "gale"]:
		var gusts := 40
		if weather == "wind_gust":
			gusts = 70
		elif weather == "gale":
			gusts = 100
		gusts = _effect_count(gusts)
		for i in gusts:
			var x2 := (i * 149 + 5) % W
			var y2 := 120 + (i * 59) % 340
			rect(x2, y2, 34, 2, "grass_light", 0.5)
			rect(x2 + 8, y2 - 3, 18, 2, "pavement_hi", 0.4)
	elif weather in ["cold", "sleet"]:
		for i in 5:
			rect(0, 80 + i * 90, W, 18, "sky_day_hi", 0.12)
		if weather == "sleet":
			for i in 60:
				var sx := (i * 97 + 11) % W
				var sy := (i * 61 + 23) % (H - 80)
				rect(sx, sy, 4, 4, "sky_day_hi", 0.55)


func _env_light(time: String, env: Dictionary, _lanterns: Array) -> void:
	var light := String(env.get("light", "day"))
	if light == "shadow":
		for i in 6:
			rect(0, 110 + i * 62, W, 32, "shadow_dark", 0.30)
	elif light == "glare":
		for i in 5:
			rect(W - 260 - i * 60, 0, 260 + i * 60, 34, "lamp_glass_hi", 0.10)
		for i in 4:
			rect(120 + i * 220, 100 + i * 40, 180, 18, "lamp_glow_1", 0.14)
	elif light == "lamp_pool":
		for i in 3:
			_disc(Vector2(W * 0.5, float(GROUND_Y) - 10.0), 170.0 - i * 40.0, "lamp_glow_3", 0.12)
	if time == "night":
		for i in 10:
			rect(40 + (i * 127) % 1180, 40 + (i * 53) % 150, 3, 3, "lamp_glass_light", 0.7)


func _stop_flash(state: Dictionary) -> void:
	if int(state.get("stop_flash", 0)) <= 0:
		return
	var table: Dictionary = state.get("fighters", {})
	var p := _fighter_layout(state)
	for fid: String in ["left", "right"]:
		var f: Dictionary = table.get(fid, {})
		if int(f.get("read_edge", 0)) > 0:
			var cx := int(p["left_x"]) if fid == "left" else int(p["right_x"])
			var top := GROUND_Y - int(p["height"]) - 46
			rect(cx - 70, top, 140, 4, "now")
			rect(cx - 58, top + 4, 116, 3, "lamp_glow_1")
			_text(cx - 44, top - 16, "READ", "now", 2)


# --- camera, frames and the two fighters -----------------------------------


func _fighter_layout(state: Dictionary) -> Dictionary:
	var d := int(state.get("distance", 4))
	var p := placement(d)
	var cam: Dictionary = state.get("camera", {})
	var zoom := clampf(float(cam.get("zoom", 1.0)), 0.8, 1.6)
	var center := float(cam.get("center", float(d) * 0.5))
	var shift := (center - float(d) * 0.5) * 70.0
	var mid := (int(p["left_x"]) + int(p["right_x"])) / 2.0
	var half := (int(p["right_x"]) - mid) * zoom * 0.92
	return {
		"height": int(float(p["height"]) * (0.86 + zoom * 0.14)),
		"left_x": int(W / 2.0 - half + shift),
		"right_x": int(W / 2.0 + half + shift),
		"feet_y": GROUND_Y,
		"zoom": zoom,
	}


## The drawn frame of one fighter, locked to the engine's phase window.
func fighter_frame(f: Dictionary, state: Dictionary) -> Dictionary:
	if f.is_empty():
		return {}
	var phase := String(f.get("phase", "idle"))
	var move: Dictionary = f.get("move", {})
	var parts: Dictionary = move.get("parts", {})
	var start := int(f.get("phase_start", 0))
	var finish := int(f.get("phase_end", 0))
	var clock := int(state.get("clock", 0))
	var span := maxi(1, finish - start)
	var raw := float(clock - start) / float(span)
	var progress := clampf(raw, 0.0, 1.0)
	var in_window := phase == "idle" or (clock >= start and clock <= finish)
	if phase != "idle" and clock >= finish:
		progress = 1.0
	if phase == "idle":
		progress = 0.0
	return {
		"phase": phase,
		"line": String(parts.get("line", "high")),
		"angle": String(parts.get("angle", "straight")),
		"distance": String(parts.get("distance", "close")),
		"when": String(parts.get("when", "during")),
		"weight": String(parts.get("weight", "normal")),
		"effect": String(move.get("effect", "")),
		"progress": progress,
		"in_window": in_window,
		"phase_start": start,
		"phase_end": finish,
		"down": bool(f.get("down", false)),
		"staggered": bool(f.get("staggered", false)),
		"colour": String(f.get("colour", "vanguard")),
	}


func _fighter_shadows(state: Dictionary) -> void:
	if shadows_level == "off":
		return
	var stripes := 9
	if shadows_level == "low":
		stripes = 4
	var p := _fighter_layout(state)
	for cx in [int(p["left_x"]), int(p["right_x"])]:
		var w := int(float(p["height"]) * 0.34)
		for i in stripes:
			var ww := w - i * 6
			if ww <= 0:
				break
			rect(cx - ww + i * 4, GROUND_Y + 6 + i * 3, ww * 2, 4, "shadow_mid", 0.36)
			rect(cx - ww + i * 4 + 6, GROUND_Y + 10 + i * 3, ww * 2, 2, "shadow_dark", 0.28)


func _fighters(state: Dictionary) -> void:
	var p := _fighter_layout(state)
	var table: Dictionary = state.get("fighters", {})
	var left: Dictionary = table.get("left", {})
	var right: Dictionary = table.get("right", {})
	_draw_fighter(left, true, int(p["left_x"]), int(p["height"]), state)
	_draw_fighter(right, false, int(p["right_x"]), int(p["height"]), state)


func _draw_fighter(f: Dictionary, is_left: bool, cx: int, height: int, state: Dictionary) -> void:
	if f.is_empty():
		return
	var fr := fighter_frame(f, state)
	if bool(fr.get("down", false)):
		_draw_down_fighter(f, is_left, cx, height)
		return
	var img := _fighter_image(
		height,
		String(fr["colour"]),
		1 if is_left else -1,
		String(f.get("stance", "normal")),
		bool(f.get("staggered", false)),
		String(fr["line"]),
		String(fr["phase"]),
		float(fr["progress"])
	)
	_blit(_img, img, cx - img.get_width() / 2, GROUND_Y - height + 6)


func _draw_down_fighter(f: Dictionary, is_left: bool, cx: int, height: int) -> void:
	var colour := String(f.get("colour", "vanguard"))
	var facing := 1 if is_left else -1
	var w := int(float(height) * 0.72)
	var h := int(float(height) * 0.24)
	var x0 := cx - w / 2
	var y0 := GROUND_Y - h + 2
	rect(x0, y0, w, h, colour + "_mid")
	rect(x0, y0, w, 4, colour + "_hi")
	rect(x0, y0, 4, h, colour + "_light")
	rect(x0, y0 + h - 4, w, 4, colour + "_dark")
	var head_x := x0 - 12 if facing > 0 else x0 + w + 2
	rect(head_x, y0 - 6, 22, 22, "skin_mid")
	rect(head_x, y0 - 6, 22, 3, "skin_hi")
	rect(head_x, y0 - 6, 4, 22, "skin_light")
	rect(head_x + 18, y0 - 6, 4, 22, "skin_dark")
	rect(head_x + 2, y0 - 12, 18, 7, "hair_mid")
	rect(head_x + 2, y0 - 12, 18, 2, "hair_hi")
	rect(x0 + 6, y0 + h - 3, 18, 7, "trouser_mid")
	rect(x0 + w - 22, y0 + h - 3, 18, 7, "trouser_mid")
	rect(x0 + w - 22, y0 + h - 3, 18, 2, "trouser_light")
	rect(x0 - 8, GROUND_Y + 2, w + 16, 6, "shadow_mid", 0.4)


func _fighter_image(
	height: int,
	colour: String,
	facing: int,
	stance: String,
	staggered: bool,
	line := "high",
	phase := "idle",
	progress := 0.0
) -> Image:
	var u := float(height) / 100.0
	var img := Image.create_empty(int(ceil(76.0 * u)), height, false, Image.FORMAT_RGBA8)
	img.fill(ink.faded("void", 0.0))
	var ox := int(round(5.0 * u))
	var drop := 0.0
	var lean := 0.0
	if stance == "brace":
		drop = 5.0
	elif stance == "open":
		lean = -4.0
	if staggered:
		drop += 2.0
	if phase == "windup":
		lean -= 3.0 + 2.0 * progress
		if line == "high":
			drop -= 1.0
	elif phase == "active":
		lean += 5.0 + 3.0 * progress
	elif phase == "recovery":
		lean -= 2.0 + 2.0 * progress
		drop += 3.0 * progress
	if line == "low":
		drop += 2.0
	var shirt_mid := colour + "_mid"
	var shirt_hi := colour + "_hi"
	var shirt_light := colour + "_light"
	var shirt_dark := colour + "_dark"
	# legs: two trouser columns, light on the left, dark on the right
	for leg in [[18.0, 28.0], [31.0, 41.0]]:
		var lx := float(leg[0])
		var lw := float(leg[1]) - lx
		_fbox(img, ox, u, lx, 58.0 + drop, lw, 38.0 - drop, "trouser_mid")
		_fbox(img, ox, u, lx, 58.0 + drop, lw, 2.5, "trouser_light")
		_fbox(img, ox, u, lx, 58.0 + drop, 2.0, 38.0 - drop, "trouser_light")
		_fbox(img, ox, u, lx + lw - 2.0, 58.0 + drop, 2.0, 38.0 - drop, "trouser_dark")
	# shoes: dark blocks with a light top
	_fbox(img, ox, u, 13.0, 94.0, 17.0, 6.0, "hair_mid")
	_fbox(img, ox, u, 13.0, 94.0, 17.0, 1.6, "hair_light")
	_fbox(img, ox, u, 13.0, 98.0, 17.0, 2.0, "hair_dark")
	_fbox(img, ox, u, 30.0, 94.0, 20.0, 6.0, "hair_mid")
	_fbox(img, ox, u, 30.0, 94.0, 20.0, 1.6, "hair_light")
	_fbox(img, ox, u, 30.0, 98.0, 20.0, 2.0, "hair_dark")
	# torso: role colour, lit top left, dark bottom right
	_fbox(img, ox, u, 20.0 + lean, 28.0 + drop, 25.0, 34.0, shirt_mid)
	_fbox(img, ox, u, 20.0 + lean, 28.0 + drop, 25.0, 3.0, shirt_hi)
	_fbox(img, ox, u, 20.0 + lean, 28.0 + drop, 3.0, 34.0, shirt_light)
	_fbox(img, ox, u, 20.0 + lean, 28.0 + drop, 12.0, 2.0, shirt_light)
	_fbox(img, ox, u, 39.0 + lean, 28.0 + drop, 6.0, 34.0, shirt_dark)
	_fbox(img, ox, u, 20.0 + lean, 58.0 + drop, 25.0, 4.0, shirt_dark)
	_fbox(img, ox, u, 23.0 + lean, 36.0 + drop, 8.0, 10.0, shirt_light, 0.7)
	# belt
	_fbox(img, ox, u, 20.0 + lean, 60.0 + drop, 25.0, 4.0, "trouser_dark")
	_fbox(img, ox, u, 20.0 + lean, 60.0 + drop, 25.0, 1.2, "trouser_light")
	_fbox(img, ox, u, 29.0 + lean, 60.0 + drop, 5.0, 4.0, "bench_metal_hi")
	# far arm behind the torso
	if stance == "open":
		_fbox(img, ox, u, 14.0 + lean, 34.0 + drop, 8.0, 22.0, shirt_dark)
		_fbox(img, ox, u, 12.0 + lean, 54.0 + drop, 9.0, 9.0, "skin_dark")
	else:
		_fbox(img, ox, u, 14.0 + lean, 32.0 + drop, 8.0, 22.0, shirt_dark)
		_fbox(img, ox, u, 12.0 + lean, 52.0 + drop, 9.0, 9.0, "skin_mid")
		_fbox(img, ox, u, 12.0 + lean, 52.0 + drop, 9.0, 2.0, "skin_light")
	# near arm: sleeve and fist. Line, phase and progress move the arm.
	var arm_y := 42.0 + drop
	if line == "low":
		arm_y = 53.0 + drop
	if phase == "windup":
		arm_y -= 8.0 + 5.0 * progress
	elif phase == "active":
		arm_y += 2.0 + 2.0 * progress
	elif phase == "recovery":
		arm_y += 9.0 * progress
	var reach := 15.0
	if phase == "active":
		reach = 18.0 + 10.0 * progress
	elif phase == "windup":
		reach = 11.0 - 3.0 * progress
	if stance == "brace":
		_fbox(img, ox, u, 40.0 + lean, 30.0 + drop, 8.0, 14.0, shirt_mid)
		_fbox(img, ox, u, 40.0 + lean, 30.0 + drop, 8.0, 2.0, shirt_hi)
		_fbox(img, ox, u, 42.0, 25.0 + drop, 16.0, 9.0, shirt_light)
		_fbox(img, ox, u, 52.0, 26.0 + drop, 9.0, 10.0, "skin_mid")
		_fbox(img, ox, u, 52.0, 26.0 + drop, 9.0, 2.5, "skin_hi")
		_fbox(img, ox, u, 59.0, 30.0 + drop, 3.0, 6.0, "skin_dark")
	elif stance == "open":
		_fbox(img, ox, u, 40.0 + lean, 34.0 + drop, 8.0, 20.0, shirt_mid)
		_fbox(img, ox, u, 40.0 + lean, 34.0 + drop, 8.0, 2.0, shirt_hi)
		_fbox(img, ox, u, 36.0, 52.0 + drop, 10.0, 9.0, "skin_mid")
		_fbox(img, ox, u, 36.0, 52.0 + drop, 10.0, 2.0, "skin_light")
	else:
		_fbox(img, ox, u, 40.0 + lean, 32.0 + drop, 8.0, 18.0, shirt_mid)
		_fbox(img, ox, u, 40.0 + lean, 32.0 + drop, 8.0, 2.0, shirt_hi)
		_fbox(img, ox, u, 42.0, arm_y, reach, 8.0, shirt_light)
		_fbox(img, ox, u, 42.0, arm_y, reach, 2.0, shirt_hi)
		var fist_x := 42.0 + reach - 4.0
		_fbox(img, ox, u, fist_x, arm_y, 9.0, 9.0, "skin_mid")
		_fbox(img, ox, u, fist_x, arm_y, 9.0, 2.0, "skin_hi")
		_fbox(img, ox, u, fist_x + 7.0, arm_y + 3.0, 3.0, 5.0, "skin_dark")
	# neck
	_fbox(img, ox, u, 29.0 + lean, 23.0 + drop, 7.0, 6.0, "skin_dark")
	# head: stepped skin block, light top left, dark bottom right
	_fbox(img, ox, u, 27.0 + lean, 8.0 + drop, 11.0, 24.0, "skin_mid")
	_fbox(img, ox, u, 24.0 + lean, 11.0 + drop, 17.0, 18.0, "skin_mid")
	_fbox(img, ox, u, 27.0 + lean, 8.0 + drop, 11.0, 2.0, "skin_hi")
	_fbox(img, ox, u, 24.0 + lean, 11.0 + drop, 3.0, 15.0, "skin_light")
	_fbox(img, ox, u, 39.0 + lean, 12.0 + drop, 2.0, 15.0, "skin_dark")
	_fbox(img, ox, u, 27.0 + lean, 27.0 + drop, 13.0, 2.0, "skin_dark")
	# nose, eye, brow, mouth, ear
	_fbox(img, ox, u, 41.0 + lean, 16.0 + drop, 3.0, 6.0, "skin_mid")
	_fbox(img, ox, u, 41.0 + lean, 16.0 + drop, 3.0, 1.5, "skin_light")
	_fbox(img, ox, u, 41.0 + lean, 20.0 + drop, 3.0, 2.0, "skin_dark")
	_fbox(img, ox, u, 34.0 + lean, 14.0 + drop, 4.0, 3.0, "outline_dark")
	_fbox(img, ox, u, 33.0 + lean, 12.0 + drop, 6.0, 2.0, "hair_dark")
	_fbox(img, ox, u, 33.0 + lean, 22.0 + drop, 6.0, 2.0, "skin_dark")
	_fbox(img, ox, u, 24.0 + lean, 17.0 + drop, 3.0, 4.0, "skin_dark")
	# hair: top and back, with a light top edge
	_fbox(img, ox, u, 26.0 + lean, 4.0 + drop, 16.0, 8.0, "hair_mid")
	_fbox(img, ox, u, 23.0 + lean, 8.0 + drop, 4.0, 16.0, "hair_mid")
	_fbox(img, ox, u, 37.0 + lean, 9.0 + drop, 5.0, 5.0, "hair_mid")
	_fbox(img, ox, u, 26.0 + lean, 4.0 + drop, 16.0, 2.0, "hair_hi")
	_fbox(img, ox, u, 26.0 + lean, 6.0 + drop, 12.0, 1.6, "hair_light")
	_fbox(img, ox, u, 23.0 + lean, 8.0 + drop, 2.0, 14.0, "hair_light")
	_fbox(img, ox, u, 40.0 + lean, 10.0 + drop, 2.0, 4.0, "hair_dark")
	if staggered:
		_fbox(img, ox, u, 32.0 + lean, 18.0 + drop, 8.0, 2.0, "skin_dark")
		_fbox(img, ox, u, 36.0 + lean, 13.0 + drop, 4.0, 1.0, "skin_dark")
	_outline(img, "outline_dark", "outline_light")
	if facing < 0:
		img.flip_x()
	return img


func _fbox(
	img: Image,
	ox: int,
	u: float,
	x: float,
	y: float,
	w: float,
	h: float,
	name: String,
	alpha := 1.0
) -> void:
	var px := ox + int(round(x * u))
	var py := int(round(y * u))
	var pw := maxi(1, int(round(w * u)))
	var ph := maxi(1, int(round(h * u)))
	_fill(img, px, py, pw, ph, name, alpha)


## The selective outline: dark on the lit side, light on the dark side. It only
## touches a solid pixel that meets empty space, so it is never a ring.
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


# --- light and HUD ---------------------------------------------------------


func _ambient(time: String) -> void:
	var name := "day"
	var alpha := 0.05
	if time == "dusk":
		name = "dusk"
		alpha = 0.32
	elif time == "night":
		name = "dusk"
		alpha = 0.50
	var over := Image.create_empty(W, H, false, Image.FORMAT_RGBA8)
	over.fill(ink.faded(name, alpha))
	_img.blend_rect(over, Rect2i(0, 0, W, H), Vector2i.ZERO)


func _lamp_glow(lanterns: Array) -> void:
	for spot: Vector2 in lanterns:
		var centre := Vector2(spot.x, float(GROUND_Y) - 8.0)
		var steps := [
			{"r": 176.0, "name": "lamp_glow_4", "alpha": 0.14},
			{"r": 132.0, "name": "lamp_glow_3", "alpha": 0.17},
			{"r": 90.0, "name": "lamp_glow_2", "alpha": 0.20},
			{"r": 50.0, "name": "lamp_glow_1", "alpha": 0.23},
		]
		for step: Dictionary in steps:
			_disc(centre, float(step["r"]), String(step["name"]), float(step["alpha"]))
		_disc(spot, 30.0, "lamp_glass_light", 0.32)


func _disc(centre: Vector2, radius: float, name: String, alpha: float) -> void:
	var r2 := radius * radius
	var x0 := maxi(0, int(centre.x - radius))
	var x1 := mini(W - 1, int(centre.x + radius))
	var y0 := maxi(0, int(centre.y - radius))
	var y1 := mini(H - 1, int(centre.y + radius))
	var over: Color = ink.faded(name, alpha)
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var dx := float(x) - centre.x
			var dy := float(y) - centre.y
			if dx * dx + dy * dy <= r2:
				_img.set_pixel(x, y, _over(_img.get_pixel(x, y), over))


# --- HUD, text and panels ---------------------------------------------------


func _text(x: int, y: int, text: String, name: String, scale := 2) -> void:
	var cx := x
	for i in text.length():
		var ch := text.substr(i, 1).to_upper()
		var rows: Array = GLYPHS.get(ch, GLYPHS[" "])
		for row in 5:
			var bits := String(rows[row])
			for col in 3:
				if bits[col] == "1":
					rect(cx + col * scale, y + row * scale, scale, scale, name)
		cx += 4 * scale


func _text_width(text: String, scale := 2) -> int:
	return text.length() * 4 * scale


func _hud(state: Dictionary) -> void:
	var table: Dictionary = state.get("fighters", {})
	_hud_panel(table.get("left", {}), 36, 22)
	_hud_panel(table.get("right", {}), W - 36 - 340, 22)
	var max_rounds := int(state.get("max_rounds", 20))
	var current := clampi(int(state.get("round", 1)), 1, max_rounds)
	var total_w := max_rounds * 14
	var x0 := (W - total_w) / 2
	for i in max_rounds:
		rect(x0 + i * 14, 22, 11, 11, "outline_dark")
		var pip := "now" if i < current else "shadow_dark"
		rect(x0 + i * 14 + 2, 24, 7, 7, pip)
	_text(x0, 42, "CLOCK %.1f" % float(state.get("time", 0.0)), "text", 2)
	_text(x0, 58, "ROUND %d / %d" % [current, max_rounds], "text_dim", 2)
	var spot_index := int(state.get("spot_index", 0))
	_text(x0, 74, "SPOT %d" % (spot_index + 1), "text_dim", 2)
	for i in 7:
		var xx := W / 2 - 7 * 15 / 2 + i * 15
		rect(xx, GROUND_Y - 48, 11, 11, "outline_dark")
		var pip2 := "now" if i <= clampi(int(state.get("distance", 0)), 0, 6) else "road_dark"
		rect(xx + 2, GROUND_Y - 46, 7, 7, pip2)


func _hud_panel(f: Dictionary, x: int, y: int) -> void:
	if f.is_empty():
		return
	var colour := String(f.get("colour", "vanguard"))
	var health := int(f.get("health", 0))
	var health_max := maxi(1, int(f.get("health_max", 10)))
	var poise := int(f.get("poise", 0))
	var poise_max := maxi(1, int(f.get("poise_max", 6)))
	var stamina := int(f.get("stamina", 0))
	var stamina_max := maxi(1, int(f.get("stamina_max", 10)))
	var balance := int(f.get("balance", 0))
	var balance_max := maxi(1, int(f.get("balance_max", 6)))
	var staggered := bool(f.get("staggered", false))
	rect(x, y, 340, 78, "outline_dark")
	rect(x + 3, y + 3, 334, 72, "shadow_dark")
	_bar(x + 10, y + 8, 300, 16, health, health_max, "car_body_mid", "car_body_hi", "car_body_dark")
	_bar(
		x + 10,
		y + 30,
		220,
		10,
		poise,
		poise_max,
		"lamp_glow_1" if staggered else "lamp_glass_mid",
		"lamp_glass_hi",
		"lamp_glass_dark"
	)
	_bar(x + 10, y + 46, 220, 8, stamina, stamina_max, "weaver_mid", "weaver_hi", "weaver_dark")
	_bar(x + 10, y + 60, 160, 8, balance, balance_max, "grass_mid", "grass_hi", "grass_dark")
	var cx := x + 300
	rect(cx, y + 30, 34, 18, "outline_light")
	rect(cx + 2, y + 32, 30, 14, colour + "_mid")
	rect(cx + 2, y + 32, 30, 4, colour + "_hi")
	rect(cx + 28, y + 32, 4, 14, colour + "_dark")
	_text(cx - 8, y + 54, "H P ST BL", "text_dim", 1)
	if staggered:
		rect(cx + 8, y + 36, 18, 6, "now")


func _bar(
	x: int, y: int, w: int, h: int, value: int, maximum: int, mid: String, hi: String, dark: String
) -> void:
	rect(x, y, w, h, "outline_light")
	rect(x + 2, y + 2, w - 4, h - 4, "shadow_mid")
	var fillw := int(float(w - 4) * clampf(float(value) / float(maximum), 0.0, 1.0))
	if fillw > 0:
		rect(x + 2, y + 2, fillw, h - 4, mid)
		rect(x + 2, y + 2, fillw, 3, hi)
		rect(x + 2, y + h - 4, fillw, 2, dark)


func _panel(x: int, y: int, w: int, h: int) -> void:
	rect(x, y, w, h, "outline_dark", 0.88)
	rect(x + 2, y + 2, w - 4, h - 4, "shadow_dark", 0.88)
	rect(x + 2, y + 2, w - 4, 2, "outline_hi")


func _fight_panels(state: Dictionary) -> void:
	var table: Dictionary = state.get("fighters", {})
	var layout := _fighter_layout(state)
	for fid: String in ["left", "right"]:
		var f: Dictionary = table.get(fid, {})
		if f.is_empty():
			continue
		var cx := int(layout["left_x"]) if fid == "left" else int(layout["right_x"])
		var fr := fighter_frame(f, state)
		var phase := String(fr["phase"])
		var top := GROUND_Y - int(layout["height"]) - 72
		var label := "IDLE"
		var bar_name := "shadow_dark"
		if bool(fr["down"]):
			label = "DOWN"
			bar_name = "now"
		elif phase == "windup":
			label = "WIND-UP"
			bar_name = "lamp_glow_1"
		elif phase == "active":
			label = "ACTIVE"
			bar_name = "car_body_hi"
		elif phase == "recovery":
			label = "RECOVERY"
			bar_name = "weaver_mid"
		elif bool(f.get("staggered", false)):
			label = "STAGGERED"
			bar_name = "now"
		_text(cx - _text_width(label, 2) / 2, top, label, "text", 2)
		if phase != "idle":
			var bar_w := 150
			rect(cx - bar_w / 2, top + 14, bar_w, 8, "outline_dark")
			var fillw := int(float(bar_w - 4) * float(fr["progress"]))
			rect(cx - bar_w / 2 + 2, top + 16, fillw, 4, bar_name)
		var tell := String(f.get("tell", ""))
		if not tell.is_empty():
			var short_tell := tell.to_upper()
			if colorblind:
				short_tell = UiStyle.tell_marker(tell) + " " + short_tell
			if short_tell.length() > 30:
				short_tell = short_tell.substr(0, 30)
			_text(cx - _text_width(short_tell, 1) / 2, top + 26, short_tell, "text_dim", 1)
	var env_lines: Array = state.get("env_lines", [])
	var ey := H - 176
	_panel(16, ey, 610, 164)
	_text(26, ey + 8, "PLACE", "now", 2)
	var line_scale := 2 if env_lines.size() <= 7 else 1
	var line_gap := 20 if line_scale == 2 else 12
	var max_chars := 62 if line_scale == 2 else 120
	for i in env_lines.size():
		if i >= 11:
			break
		var line := String(env_lines[i]).trim_prefix("PLACEHOLDER: ").to_upper()
		if line.length() > max_chars:
			line = line.substr(0, max_chars)
		_text(26, ey + 26 + i * line_gap, line, "text", line_scale)
	var pct: Dictionary = state.get("percent", {})
	var px := 644
	_panel(px, ey, W - px - 16, 164)
	var move_label := String(
		state.get("fighters", {}).get(String(state.get("you", "left")), {}).get("move", {}).get(
			"label", ""
		)
	)
	if move_label.is_empty():
		move_label = "STRIKE"
	move_label = move_label.trim_prefix("PLACEHOLDER: ").to_upper()
	if move_label.length() > 42:
		move_label = move_label.substr(0, 42)
	_text(px + 10, ey + 8, move_label, "text", 2)
	_text(px + 10, ey + 28, "HIT %d%%" % int(pct.get("hit", 0)), "lamp_glow_1", 2)
	_text(px + 130, ey + 28, "BLOCK %d%%" % int(pct.get("block", 0)), "water_light", 2)
	_text(px + 290, ey + 28, "PARRY %d%%" % int(pct.get("parry", 0)), "weaver_light", 2)
	var link_line := String(pct.get("link_line", "first move +0")).to_upper()
	_text(px + 10, ey + 48, "LINK " + link_line, "text_dim", 2)
	var lines: Array = pct.get("lines", [])
	var shown := 0
	for raw: Variant in lines:
		if shown >= 4:
			break
		var one := String(raw).to_upper()
		if one.length() > 38:
			one = one.substr(0, 38)
		_text(px + 10 + (shown % 2) * 280, ey + 68 + (shown / 2) * 18, one, "text_dim", 2)
		shown += 1
	var parry: Dictionary = state.get("parry", {})
	var ring: Dictionary = state.get("ring", {})
	var ring_now := String(ring.get("choice", "none")).replace("_", " ").to_upper()
	_text(px + 10, ey + 140, "RING %s | PRESS / HOLD / GIVE GROUND" % ring_now, "text_dim", 1)
	if bool(parry.get("windup", false)):
		var win_text := (
			"PARRY WINDOW %d-%d" % [int(parry.get("open", 0)), int(parry.get("close", 0))]
		)
		_text(px + 10, ey + 108, win_text, "now", 2)
		var now_text := "PRESS NOW"
		if (
			int(state.get("clock", 0)) < int(parry.get("open", 0))
			or int(state.get("clock", 0)) > int(parry.get("close", 0))
		):
			now_text = "WAIT"
		if bool(parry.get("ready", false)):
			now_text = "PARRY READY"
		_text(px + 10, ey + 124, now_text, "lamp_glow_1", 2)
	if not String(state.get("picks", {}).get("stage", "")).is_empty():
		_pick_panel(state)


func _pick_panel(state: Dictionary) -> void:
	var picks: Dictionary = state.get("picks", {})
	var offers: Array = picks.get("offers", [])
	var stage := String(picks.get("stage", ""))
	_panel(20, 100, W - 40, 500)
	var title := "PICK %d - %s - CLOCK RUNS" % [int(picks.get("need", 0)), stage.to_upper()]
	_text(36, 112, title, "now", 2)
	_text(
		36,
		130,
		"HAVE %d / %d" % [int(picks.get("have", 0)), int(picks.get("need", 0))],
		"text_dim",
		2
	)
	var cols := 3
	var cw := (W - 72) / cols
	var ch := 104
	for i in offers.size():
		if i >= 12:
			break
		var card: Dictionary = offers[i]
		var cx := 35 + (i % cols) * cw
		var cy := 156 + (i / cols) * (ch + 8)
		var disabled := bool(card.get("disabled", false))
		rect(cx, cy, cw - 12, ch, "outline_light")
		rect(cx + 2, cy + 2, cw - 16, ch - 4, "shadow_dark" if disabled else "shadow_light")
		var cat := String(card.get("category", ""))
		var chip := String(CATEGORY_COLOUR.get(cat, "shadow_light"))
		rect(cx + 6, cy + 6, 12, ch - 12, chip)
		rect(cx + 6, cy + 6, 12, 4, "frame_hi")
		var cat_name := (
			String(card.get("category_name", cat)).trim_prefix("PLACEHOLDER: ").to_upper()
		)
		_text(cx + 26, cy + 8, cat_name, "now" if not disabled else "text_dim", 2)
		var parts: Dictionary = card.get("parts", {})
		var short := (
			"%s %s %s %s %s %s"
			% [
				String(parts.get("line", "")).to_upper(),
				String(parts.get("angle", "")).to_upper(),
				String(parts.get("distance", "")).to_upper(),
				String(parts.get("when", "")).to_upper(),
				String(parts.get("weight", "")).to_upper(),
				String(parts.get("link", "")).to_upper(),
			]
		)
		_text(cx + 26, cy + 28, short, "text", 2)
		var pct: Dictionary = card.get("percents", {})
		var pct_line := (
			"HIT %d BLK %d PAR %d"
			% [
				int(pct.get("hit", 0)),
				int(pct.get("block", 0)),
				int(pct.get("parry", 0)),
			]
		)
		_text(cx + 26, cy + 48, pct_line, "lamp_glow_1" if not disabled else "text_dim", 2)
		var bottom_line := String(card.get("reason", "")).to_upper() if disabled else "OPEN"
		_text(cx + 26, cy + 68, bottom_line, "car_body_hi" if disabled else "grass_hi", 2)
		var stats_line := (
			"W%d A%d R%d ST%d"
			% [
				int(card.get("windup", 0)),
				int(card.get("active", 0)),
				int(card.get("recovery", 0)),
				int(card.get("stamina", 0)),
			]
		)
		_text(cx + 26, cy + 86, stats_line, "text_dim", 1)
