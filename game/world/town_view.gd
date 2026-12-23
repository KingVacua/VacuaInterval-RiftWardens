extends Control
## The town, drawn in code from the palette. No art file: every tile, every
## object and every player is a shape, and every colour comes from
## game/world/palette.json.
##
## The view draws and reports clicks. It never moves anybody: the town scene
## moves a local player, and in server play the server moves the character.

signal clicked(tile: Vector2i)
signal cancelled

const Palette := preload("res://world/palette.gd")
const MapLoader := preload("res://world/map.gd")
const Light := preload("res://world/light.gd")
const CameraRig := preload("res://world/camera_rig.gd")

const OBJECTS := ["lamp", "car", "bench", "bin", "fence", "sign"]
## The map files the server can name in the existing `map` view field.
const MAP_FILES := {
	"mill_yard": "res://world/maps/mill_yard.txt",
	"town": "res://world/maps/town.txt",
	"wild": "res://world/maps/wild.txt",
	"market_lane": "res://world/maps/market_lane.txt",
	"wood": "res://world/maps/wood.txt",
	"shore": "res://world/maps/shore.txt",
}
## The fixed map tiles for the market and the shop. The server owns their
## state; these tiles only place the palette drawing. The shop tile matches
## SHOP_TILE in game/server/world_life.gd; a headless drift check guards it.
const MARKET_TILE := Vector2i(13, 13)
const SHOP_TILE := Vector2i(27, 13)
## The bank, work spot and rest spot tiles match the server constants in
## game/server/world_bank.gd, game/server/world_work.gd and
## game/server/world_rest.gd. The client draws only their markers; the server
## owns all three services. A headless check fails if these constants drift
## from the server ones or the town map rest header.
const BANK_TILE := Vector2i(18, 13)
const WORK_TILE := Vector2i(26, 13)
const REST_TILE := Vector2i(14, 14)
## Client-only short town line hints near a service spot. No server field is
## used for them. The shop hint uses the same 4-tile reach as the shop server
## command, measured as the sum of the x and y gaps.
const BANK_HINT := "bank: type bank to see your bank"
const WORK_HINT := "work spot: type work"
const REST_HINT := "rest spot: type rest"
const SHOP_HINT := "shop: type shop to buy or sell"
const SHOP_HINT_DISTANCE := 4
## The clear line a client shows when it has no server clock yet.
const NO_CLOCK_LINE := "Waiting for the world clock from the server."

var palette := Palette.new()
var map
var light := Light.new()
## [{name, role, x, y, now}]
var players: Array = []
## [{id, x, y, activity}] from the server view. Empty when the server sent none.
var townspeople: Array = []
## The fixed server shopkeeper on town, or {} when absent or not on town.
var shopkeeper: Dictionary = {}
## [{x, y, item, count}] from the server view. Empty when the server sent none.
var ground_piles: Array = []
## Wild creatures from the server view: plain fields only. Empty on town.
var creatures: Array = []
## Exits from the server view: plain x, y, to and to_name fields.
var exits: Array = []
## Nearby interactives from the server view: plain id, kind, x, y, label, description, state.
var interactives: Array = []
var you := Vector2i(-1, -1)
var path: Array = []
var marked := Vector2i(-1, -1)
## Empty means the hour the map names. "dusk" overrides it for a picture.
var hour := ""
## True when this view waits for a server clock and shows the wait line.
var awaiting_clock := false
## Server world clock and weather. Empty until a valid world arrives.
var has_clock := false
var clock_day := 0
var clock_minute := 0
var clock_text := ""
var weather := ""
## Server town life. Empty/false until a valid town_life arrives.
var has_town_life := false
var market_open := false
var shop_stock := 0
var crowd_size := 0
var people_out := 0
var _font: Font
## Display and graphics settings applied to this view. Defaults keep the old look.
var view_zoom := 1.0
var camera_distance := CameraRig.DISTANCE_DEFAULT
var camera_pitch := CameraRig.PITCH_DEFAULT
var effects_level := "high"
var shadows_level := "high"
var reduce_motion := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	# Town tiles stay sharp at every camera distance, whatever the smooth
	# texture setting does to the fight picture.
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	resized.connect(queue_redraw)


func apply_visual_settings(values: Dictionary) -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	view_zoom = clampf(float(values.get("view_zoom", 1.0)), 0.75, 1.5)
	camera_distance = CameraRig.clamp_distance(values.get("camera_distance", CameraRig.DISTANCE_DEFAULT))
	camera_pitch = CameraRig.clamp_pitch(values.get("camera_pitch", CameraRig.PITCH_DEFAULT))
	effects_level = String(values.get("effects", "high"))
	shadows_level = String(values.get("shadows", "high"))
	reduce_motion = bool(values.get("reduce_motion", false))
	if shadows_level == "off":
		palette.set_shadow_scale(0.0)
	elif shadows_level == "low":
		palette.set_shadow_scale(0.5)
	else:
		palette.set_shadow_scale(1.0)
	_update_clip()
	queue_redraw()


## How many rain streaks the current effects and motion settings draw.
func rain_drop_count() -> int:
	if reduce_motion:
		return 0
	if effects_level == "low":
		return 8
	if effects_level == "medium":
		return 24
	return 48


func drawn_area_tiles() -> Vector2:
	if map == null or tile_size() <= 0.0:
		return Vector2.ZERO
	return Vector2(get_size().x / tile_size(), get_size().y / tile_size())


func load_town(map_path := "res://world/maps/town.txt") -> bool:
	palette.load_file()
	map = MapLoader.new()
	var ok: bool = map.load_file(map_path)
	light.scan(map)
	_sync_light()
	marked = map.mark
	_update_clip()
	queue_redraw()
	return ok


## Loads the map file for one server map id. An unknown id falls back to town.
func load_map(map_id := "town") -> bool:
	var key := String(map_id)
	if not MAP_FILES.has(key):
		key = "town"
	return load_town(String(MAP_FILES[key]))


## True when the view is showing the town map. Town-only overlays use this.
func _is_town() -> bool:
	return map != null and String(map.name) == "town"


## The server's view of the map: where everyone is, where you are, the path,
## the server clock and the weather.
func set_view(view: Dictionary) -> void:
	var wanted := String(view.get("map", ""))
	if map == null:
		load_map(wanted if not wanted.is_empty() else "town")
	elif not wanted.is_empty() and wanted != String(map.name):
		load_map(wanted)
	elif wanted.is_empty() and String(map.name) != "town":
		load_map("town")
	apply_world(view.get("world", null))
	you = _tile_of(view.get("you", {}))
	path = _tile_list(view.get("path", []))
	if not (view.get("marked", {}) as Dictionary).is_empty():
		marked = _tile_of(view.get("marked", {}))
	players = []
	for entry: Dictionary in view.get("players_at", []):
		(
			players
			. append(
				{
					"name": String(entry.get("name", "")),
					"role": String(entry.get("role", "")),
					"x": int(entry.get("x", 0)),
					"y": int(entry.get("y", 0)),
					"now": bool(entry.get("now", false)),
				}
			)
		)
	townspeople = _people_list(view.get("townspeople", null))
	shopkeeper = _shopkeeper_form(view.get("shopkeeper", null))
	ground_piles = _ground_piles_list(view.get("ground_piles", null))
	creatures = _creatures_list(view.get("creatures", null))
	exits = _exits_list(view.get("exits", null))
	interactives = _interactives_list(view.get("interactives", null))
	apply_town_life(view.get("town_life", null))
	queue_redraw()


## Reads the server world clock and weather. Returns false and clears the clock
## when the state is missing or not valid, so the client waits instead of
## inventing a time.
func apply_world(world) -> bool:
	if typeof(world) != TYPE_DICTIONARY:
		return clear_world()
	var data: Dictionary = world
	if not data.has("day") or not data.has("minute") or not data.has("weather"):
		return clear_world()
	var next_day := int(data.get("day", 0))
	var next_minute := int(data.get("minute", -1))
	var next_weather := String(data.get("weather", ""))
	if next_day < 1 or next_minute < 0 or next_minute >= Light.MINUTES_PER_DAY:
		return clear_world()
	if not Light.WEATHERS.has(next_weather):
		return clear_world()
	has_clock = true
	clock_day = next_day
	clock_minute = next_minute
	weather = next_weather
	clock_text = String(data.get("clock", ""))
	if clock_text.is_empty():
		clock_text = _clock_label(next_day, next_minute)
	_sync_light()
	queue_redraw()
	return true


## Drops the server clock and waits for the next state from the server.
func clear_world() -> bool:
	has_clock = false
	clock_day = 0
	clock_minute = 0
	clock_text = ""
	weather = ""
	_sync_light()
	queue_redraw()
	return false


## Reads the small server town life state. Clears it when missing or invalid,
## so the client draws none of it and never invents a state.
func apply_town_life(life) -> bool:
	if typeof(life) != TYPE_DICTIONARY:
		return clear_town_life()
	var data: Dictionary = life
	for key: String in ["market_open", "shop_stock", "crowd_size", "people_out"]:
		if not data.has(key):
			return clear_town_life()
	var next_stock := int(data.get("shop_stock", -1))
	var next_crowd := int(data.get("crowd_size", -1))
	var next_out := int(data.get("people_out", -1))
	if next_stock < 0 or next_crowd < 0 or next_out < 0:
		return clear_town_life()
	has_town_life = true
	market_open = bool(data.get("market_open", false))
	shop_stock = next_stock
	crowd_size = next_crowd
	people_out = next_out
	queue_redraw()
	return true


## Drops the server town life state so the map draws none of it.
func clear_town_life() -> bool:
	has_town_life = false
	market_open = false
	shop_stock = 0
	crowd_size = 0
	people_out = 0
	queue_redraw()
	return false


## The clock line in plain words, for example "day 1, 6:40, rain".
func clock_line() -> String:
	if not has_clock:
		return NO_CLOCK_LINE
	return clock_text + ", " + weather


func _clock_label(day_value: int, minute_value: int) -> String:
	var hour_value := int(minute_value) / 60
	var minute_part := str(int(minute_value) % 60).pad_zeros(2)
	return "day " + str(day_value) + ", " + str(hour_value) + ":" + minute_part


## A short client-side hint when the player is near the bank, the work spot,
## the rest spot or the shop, or empty. The bank, work and rest hints use one
## tile; the shop hint uses 4 tiles, the same reach as the shop commands. The
## distance is the sum of the x and y tile gaps, like other town reach checks.
## No server message is used.
func service_hint() -> String:
	if not _is_town() or you.x < 0 or you.y < 0:
		return ""
	if you == SHOP_TILE:
		return SHOP_HINT
	if absi(you.x - BANK_TILE.x) + absi(you.y - BANK_TILE.y) <= 1:
		return BANK_HINT
	if absi(you.x - WORK_TILE.x) + absi(you.y - WORK_TILE.y) <= 1:
		return WORK_HINT
	if absi(you.x - REST_TILE.x) + absi(you.y - REST_TILE.y) <= 1:
		return REST_HINT
	if (
		SHOP_HINT_DISTANCE > 0
		and absi(you.x - SHOP_TILE.x) + absi(you.y - SHOP_TILE.y) <= SHOP_HINT_DISTANCE
	):
		return SHOP_HINT
	return ""


func _sync_light() -> void:
	if light == null:
		return
	if has_clock:
		light.use_clock(clock_minute, weather)
		return
	light.clear_clock()
	if map != null:
		light.time = String(map.time)
	if not hour.is_empty():
		light.time = hour


func _fit_tile_size() -> float:
	if map == null or map.width == 0 or map.height == 0:
		return 24.0
	return maxf(4.0, minf(get_size().x / float(map.width), get_size().y / float(map.height)))


func tile_size() -> float:
	var fit := _fit_tile_size()
	var scale := clampf(view_zoom, 0.75, 1.5) * CameraRig.distance_scale(camera_distance)
	return CameraRig.whole_tile_size(fit * scale)


func _update_clip() -> void:
	clip_contents = tile_size() > _fit_tile_size() + 0.0001


## The tile under a point in this control, or (-1, -1) outside the map.
func tile_at(point: Vector2) -> Vector2i:
	if map == null:
		return Vector2i(-1, -1)
	var local := (point - _origin()) / tile_size()
	var x := int(floor(local.x))
	var y := int(floor(local.y))
	if x < 0 or y < 0 or x >= map.width or y >= map.height:
		return Vector2i(-1, -1)
	return Vector2i(x, y)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			var tile := tile_at(event.position)
			if tile.x >= 0:
				clicked.emit(tile)
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			cancelled.emit()


func _origin() -> Vector2:
	if map == null:
		return Vector2.ZERO
	var focus := Vector2((map.width - 1) * 0.5, (map.height - 1) * 0.5)
	if you.x >= 0 and you.y >= 0:
		focus = Vector2(you)
	elif map.mark.x >= 0 and map.mark.y >= 0:
		focus = Vector2(map.mark)
	return CameraRig.follow_origin(focus, tile_size(), get_size(), Vector2i(map.width, map.height))


func _rect(origin: Vector2, x: int, y: int) -> Rect2:
	var t := tile_size()
	return Rect2(origin + Vector2(x, y) * t, Vector2(t, t))


func _draw() -> void:
	if map == null:
		return
	if _font == null:
		_font = ThemeDB.fallback_font
	var origin := _origin()
	var hidden := _hidden_occluders()
	_draw_tiles(origin, hidden)
	_draw_objects(origin)
	_draw_gate(origin)
	_draw_exits(origin)
	_draw_interactives(origin)
	_draw_mark(origin)
	_draw_light(origin)
	_draw_town_life(origin)
	_draw_service_marks(origin)
	_draw_ground_piles(origin)
	_draw_creatures(origin)
	_draw_path(origin)
	_draw_shopkeeper(origin)
	_draw_townspeople(origin)
	_draw_players(origin)


## The occluder tiles hidden from the follow camera. The map carries the real
## tall tiles and their heights; the one occlusion function in CameraRig
## decides this set from the camera position.
func _hidden_occluders() -> Dictionary:
	var hidden := {}
	if map == null or you.x < 0 or you.y < 0:
		return hidden
	var occluders: Array = map.occluders
	if occluders.is_empty():
		return hidden
	var camera_pos := CameraRig.camera_position(Vector2(you), camera_distance, camera_pitch)
	for tile: Vector2i in CameraRig.occluded_tiles(camera_pos, Vector2(you), occluders):
		hidden[tile] = true
	return hidden


func _draw_tiles(origin: Vector2, hidden: Dictionary = {}) -> void:
	var t := tile_size()
	for y in map.height:
		for x in map.width:
			var tile: String = map.tile_at(x, y)
			var r := _rect(origin, x, y)
			var faded := hidden.has(Vector2i(x, y))
			match tile:
				"road":
					draw_rect(r, palette.color("road"))
					if (x + y) % 4 == 0:
						draw_rect(
							Rect2(
								r.position.x + t * 0.3, r.position.y + t * 0.46, t * 0.4, t * 0.08
							),
							palette.faded("text", 0.08)
						)
				"pavement":
					draw_rect(r, palette.color("pavement"))
					if map.tile_at(x, y + 1) == "road":
						draw_rect(
							Rect2(r.position.x, r.end.y - t * 0.16, t, t * 0.16),
							palette.color("curb")
						)
					if map.tile_at(x, y - 1) == "road":
						draw_rect(
							Rect2(r.position.x, r.position.y, t, t * 0.12), palette.color("curb")
						)
				"grass":
					draw_rect(r, palette.color("grass"))
					if (x * 7 + y * 13) % 5 == 0:
						draw_rect(
							Rect2(
								r.position.x + t * 0.3, r.position.y + t * 0.4, t * 0.12, t * 0.2
							),
							palette.faded("shadow", 0.12)
						)
				"water":
					draw_rect(r, palette.color("water"))
					if (x + y) % 2 == 0:
						draw_rect(
							Rect2(
								r.position.x + t * 0.2, r.position.y + t * 0.45, t * 0.5, t * 0.08
							),
							palette.faded("text", 0.12)
						)
				"wall", "wall_top", "door", "window":
					_draw_wall(r, tile, faded)
				"roof":
					_draw_roof(r, faded)
				"tree":
					_draw_tree(r, faded)
				"void":
					draw_rect(r, palette.color("void"))
				_:
					draw_rect(r, palette.color("ground"))


func _wall_color(name: String, faded: bool) -> Color:
	var colour := palette.color(name)
	if faded:
		colour.a = 0.25
	return colour


func _draw_wall(r: Rect2, tile: String, faded := false) -> void:
	var t := r.size.x
	if tile == "wall_top":
		draw_rect(r, _wall_color("wall_top", faded))
		draw_rect(r, _wall_color("outline", faded), false, 1.0)
		return
	# The front face, with a strip of the top so the wall has thickness.
	draw_rect(r, _wall_color("wall", faded))
	draw_rect(
		Rect2(r.position, Vector2(t, t * CameraRig.wall_top_ratio(camera_pitch))),
		_wall_color("wall_top", faded)
	)
	draw_rect(r, _wall_color("outline", faded), false, 1.0)
	if tile == "door":
		var door := Rect2(r.position.x + t * 0.28, r.position.y + t * 0.3, t * 0.44, t * 0.7)
		draw_rect(door, _wall_color("door", faded))
		draw_rect(door, _wall_color("outline", faded), false, 1.0)
	elif tile == "window":
		var glass := Rect2(r.position.x + t * 0.24, r.position.y + t * 0.36, t * 0.52, t * 0.34)
		draw_rect(glass, _wall_color("window", faded))
		draw_rect(glass, _wall_color("outline", faded), false, 1.0)


func _draw_roof(r: Rect2, faded := false) -> void:
	var t := r.size.x
	draw_rect(r, _wall_color("roof_mid", faded))
	draw_rect(Rect2(r.position, Vector2(t, t * 0.2)), _wall_color("roof_light", faded))
	draw_rect(
		Rect2(r.position.x, r.end.y - t * 0.16, t, t * 0.16), _wall_color("roof_dark", faded)
	)
	for i in 2:
		var y := r.position.y + t * (0.42 + i * 0.26)
		draw_rect(Rect2(r.position.x, y, t, maxf(1.0, t * 0.06)), _wall_color("roof_dark", faded))
	draw_rect(r, _wall_color("outline", faded), false, 1.0)


func _draw_tree(r: Rect2, faded := false) -> void:
	var t := r.size.x
	var cx := r.position.x + t * 0.5
	draw_rect(
		Rect2(cx - t * 0.09, r.position.y + t * 0.62, t * 0.18, t * 0.3),
		_wall_color("bench_wood_dark", faded)
	)
	draw_rect(
		Rect2(r.position.x + t * 0.18, r.position.y + t * 0.16, t * 0.64, t * 0.52),
		_wall_color("hedge_mid", faded)
	)
	draw_rect(
		Rect2(r.position.x + t * 0.18, r.position.y + t * 0.16, t * 0.64, t * 0.12),
		_wall_color("hedge_light", faded)
	)
	draw_rect(
		Rect2(r.position.x + t * 0.18, r.position.y + t * 0.56, t * 0.64, t * 0.12),
		_wall_color("hedge_dark", faded)
	)
	draw_rect(
		Rect2(r.position.x + t * 0.18, r.position.y + t * 0.16, t * 0.64, t * 0.52),
		_wall_color("outline", faded),
		false,
		1.0
	)


func _draw_objects(origin: Vector2) -> void:
	var items: Array = []
	for y in map.height:
		for x in map.width:
			var tile: String = map.tile_at(x, y)
			if OBJECTS.has(tile):
				items.append({"x": x, "y": y, "layer": 1, "tile": tile})
	for item: Dictionary in MapLoader.draw_order(items):
		_draw_object(origin, int(item["x"]), int(item["y"]), String(item["tile"]))


func _draw_object(origin: Vector2, x: int, y: int, tile: String) -> void:
	var r := _rect(origin, x, y)
	var t := r.size.x
	var cx := r.position.x + t * 0.5
	draw_circle(Vector2(cx, r.position.y + t * 0.82), t * 0.32, palette.faded("shadow", 0.28))
	var outline := palette.color("outline")
	match tile:
		"lamp":
			draw_rect(Rect2(cx - t * 0.06, r.position.y + t * 0.2, t * 0.12, t * 0.64), outline)
			var head := Rect2(cx - t * 0.2, r.position.y + t * 0.08, t * 0.4, t * 0.22)
			draw_rect(head, palette.color("lamp_light"))
			draw_rect(head, outline, false, 1.0)
		"car":
			var body := Rect2(r.position.x + t * 0.06, r.position.y + t * 0.26, t * 0.88, t * 0.54)
			draw_rect(body, palette.color("car"))
			draw_rect(body, outline, false, 1.0)
			draw_rect(
				Rect2(body.position.x + t * 0.14, body.position.y + t * 0.08, t * 0.6, t * 0.16),
				palette.color("window")
			)
		"bench":
			var seat := Rect2(r.position.x + t * 0.1, r.position.y + t * 0.46, t * 0.8, t * 0.2)
			draw_rect(seat, palette.color("bench"))
			draw_rect(seat, outline, false, 1.0)
			draw_rect(
				Rect2(r.position.x + t * 0.16, r.position.y + t * 0.66, t * 0.1, t * 0.16), outline
			)
			draw_rect(
				Rect2(r.position.x + t * 0.74, r.position.y + t * 0.66, t * 0.1, t * 0.16), outline
			)
		"bin":
			var can := Rect2(r.position.x + t * 0.28, r.position.y + t * 0.4, t * 0.44, t * 0.42)
			draw_rect(can, palette.color("bin"))
			draw_rect(can, outline, false, 1.0)
			draw_rect(
				Rect2(r.position.x + t * 0.24, r.position.y + t * 0.32, t * 0.52, t * 0.1), outline
			)
		"fence":
			draw_rect(
				Rect2(r.position.x, r.position.y + t * 0.48, t, t * 0.07), palette.color("fence")
			)
			for i in 3:
				var bar := Rect2(
					r.position.x + t * (0.16 + i * 0.28), r.position.y + t * 0.32, t * 0.1, t * 0.52
				)
				draw_rect(bar, palette.color("fence"))
				draw_rect(bar, outline, false, 1.0)
		"sign":
			# A placeholder block of colour. No words on any sign.
			draw_rect(Rect2(cx - t * 0.05, r.position.y + t * 0.5, t * 0.1, t * 0.34), outline)
			var board := Rect2(r.position.x + t * 0.16, r.position.y + t * 0.16, t * 0.68, t * 0.4)
			draw_rect(board, palette.color("sign"))
			draw_rect(board, outline, false, 1.0)


func _draw_mark(origin: Vector2) -> void:
	if not _is_town() or marked.x < 0:
		return
	draw_rect(_rect(origin, marked.x, marked.y), palette.faded("now", 0.75), false, 2.0)


## Draws the gate tile from the map file header in palette colours only.
func _draw_gate(origin: Vector2) -> void:
	if map == null or map.gate.x < 0 or map.gate.y < 0:
		return
	_draw_exit_marker(origin, map.gate)


## Draws every server exit on this map, skipping the legacy gate header tile
## already drawn by _draw_gate.
func _draw_exits(origin: Vector2) -> void:
	if map == null or exits.is_empty():
		return
	for entry: Dictionary in exits:
		var tile := Vector2i(int(entry.get("x", -1)), int(entry.get("y", -1)))
		if tile.x < 0 or tile.y < 0:
			continue
		if map.gate.x >= 0 and tile == map.gate:
			continue
		_draw_exit_marker(origin, tile)


func _draw_exit_marker(origin: Vector2, tile: Vector2i) -> void:
	var r := _rect(origin, tile.x, tile.y)
	var t := r.size.x
	for raw: Variant in gate_marker_shapes():
		var shape: Dictionary = raw
		var bounds: Rect2 = shape["bounds"]
		var box := Rect2(r.position + bounds.position * t, bounds.size * t)
		draw_rect(box, palette.color(String(shape["color"])))
		draw_rect(box, palette.color("outline"), false, 1.0)


## Reads plain exit entries from the server view. Anything malformed is ignored.
func _exits_list(raw: Variant) -> Array:
	var out: Array = []
	if typeof(raw) != TYPE_ARRAY:
		return out
	for entry: Variant in raw:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var data: Dictionary = entry
		if not data.has("x") or not data.has("y"):
			continue
		out.append(
			{
				"x": int(data.get("x", 0)),
				"y": int(data.get("y", 0)),
				"to": String(data.get("to", "")),
				"to_name": String(data.get("to_name", data.get("to", ""))),
			}
		)
	return out


## Draws each nearby server interactive with a small palette marker. Open
## doors, gates, levers and lit light objects get a lighter top strip.
func _draw_interactives(origin: Vector2) -> void:
	if map == null or interactives.is_empty():
		return
	for entry: Dictionary in interactives:
		var tile := Vector2i(int(entry.get("x", -1)), int(entry.get("y", -1)))
		if tile.x < 0 or tile.y < 0 or tile.x >= int(map.width) or tile.y >= int(map.height):
			continue
		var r := _rect(origin, tile.x, tile.y)
		var t := r.size.x
		var colour := "sign"
		match String(entry.get("kind", "")):
			"door":
				colour = "door"
			"gate":
				colour = "fence"
			"chest":
				colour = "bench"
			"well":
				colour = "water"
			"campfire":
				colour = "lamp_light" if String(entry.get("state", "")) == "lit" else "road"
			"lever":
				colour = "lamp_metal_hi"
			_:
				colour = "sign"
		var box := Rect2(r.position + Vector2(0.28, 0.3) * t, Vector2(0.44, 0.4) * t)
		draw_rect(box, palette.color(colour))
		draw_rect(box, palette.color("outline"), false, 1.0)
		if String(entry.get("state", "")) in ["open", "lit"]:
			var top := Rect2(box.position + Vector2(0.06, 0.04) * t, Vector2(0.32, 0.1) * t)
			draw_rect(top, palette.color("lamp_light"))


## Reads plain interactive entries from the server view. Anything malformed is ignored.
func _interactives_list(raw: Variant) -> Array:
	var out: Array = []
	if typeof(raw) != TYPE_ARRAY:
		return out
	for entry: Variant in raw:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var data: Dictionary = entry
		if not data.has("x") or not data.has("y"):
			continue
		out.append(
			{
				"id": String(data.get("id", "")),
				"kind": String(data.get("kind", "")),
				"map": String(data.get("map", "")),
				"x": int(data.get("x", 0)),
				"y": int(data.get("y", 0)),
				"label": String(data.get("label", "")),
				"description": String(data.get("description", "")),
				"state": String(data.get("state", "")),
			}
		)
	return out


func _draw_light(origin: Vector2) -> void:
	var t := tile_size()
	var area := Rect2(origin, Vector2(map.width, map.height) * t)
	var shade := minf(1.0, light.darkness() + light.weather_shade())
	if shade > 0.0:
		draw_rect(area, palette.faded("dusk", shade))
	if light.lamps_on():
		for pool: Dictionary in light.pools():
			var tile: Vector2i = pool["tile"]
			var centre := origin + (Vector2(tile) + Vector2(0.5, 0.5)) * t
			draw_circle(
				centre,
				float(pool["radius"]) * t,
				palette.faded(String(pool["color"]), float(pool["alpha"]))
			)
	if has_clock and weather == "rain":
		_draw_rain(area)
	if awaiting_clock and not has_clock:
		_draw_wait_line(area)


## Rain streaks in a palette colour. Their place comes from the server minute,
## so every client draws the same rain.
func _draw_rain(area: Rect2) -> void:
	var color := palette.faded("water_hi", 0.45)
	var width := maxf(1.0, area.size.x * 0.0025)
	var drop := Vector2(area.size.x * 0.012, area.size.y * 0.04)
	for i in rain_drop_count():
		var fx := float((i * 37 + clock_minute * 7) % 101) / 101.0
		var fy := float((i * 53 + clock_minute * 11) % 101) / 101.0
		var start := area.position + Vector2(fx * area.size.x, fy * area.size.y)
		draw_line(start, start + drop, color, width)


## The clear line that says the client is waiting for the server clock.
func _draw_wait_line(area: Rect2) -> void:
	if _font == null:
		_font = ThemeDB.fallback_font
	var font_size := maxi(10, int(area.size.y * 0.05))
	var label_width := (
		_font.get_string_size(NO_CLOCK_LINE, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	)
	var left := area.position.x + (area.size.x - label_width) * 0.5
	var baseline := area.position.y + area.size.y * 0.5
	draw_rect(
		Rect2(left - 8.0, baseline - font_size, label_width + 16.0, font_size * 1.6),
		palette.faded("void", 0.75)
	)
	draw_string(
		_font,
		Vector2(left, baseline),
		NO_CLOCK_LINE,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		font_size,
		palette.color("text")
	)


## Draws one small marker for each ground pile the server sent. Every colour
## comes from the palette. No state means nothing is drawn.
func _draw_ground_piles(origin: Vector2) -> void:
	if ground_piles.is_empty():
		return
	var t := tile_size()
	var seen := {}
	for pile: Dictionary in ground_piles:
		var x := int(pile.get("x", -1))
		var y := int(pile.get("y", -1))
		var key := str(x) + "," + str(y)
		var index := int(seen.get(key, 0))
		seen[key] = index + 1
		var r := _rect(origin, x, y)
		var col := index % 4
		var row := index / 4
		var box_size := t * 0.14
		var box := Rect2(
			r.position.x + t * 0.14 + col * t * 0.19,
			r.position.y + t * 0.66 + row * t * 0.16,
			box_size,
			box_size
		)
		draw_rect(box, palette.color("wall_top"))
		draw_rect(box, palette.color("outline"), false, 1.0)


## Draws each living wild creature as a simple palette-coloured mark, like the
## town markers. Town never draws creatures.
func _draw_creatures(origin: Vector2) -> void:
	if _is_town() or creatures.is_empty():
		return
	for raw: Variant in creatures:
		var creature: Dictionary = raw
		var x := int(creature.get("x", -1))
		var y := int(creature.get("y", -1))
		if x < 0 or y < 0:
			continue
		var r := _rect(origin, x, y)
		var t := r.size.x
		var colour := String(creature.get("colour", "cipher"))
		if not palette.has(colour):
			colour = "cipher"
		for raw_shape: Variant in creature_marker_shapes(colour):
			var shape: Dictionary = raw_shape
			var bounds: Rect2 = shape["bounds"]
			var box := Rect2(r.position + bounds.position * t, bounds.size * t)
			draw_rect(box, palette.color(String(shape["color"])))
			draw_rect(box, palette.color("outline"), false, 1.0)
		var maximum := int(creature.get("health_max", 0))
		if maximum > 0:
			var ratio := clampf(float(int(creature.get("health", 0))) / float(maximum), 0.0, 1.0)
			var back := Rect2(r.position.x + t * 0.14, r.position.y + t * 0.88, t * 0.72, t * 0.08)
			draw_rect(back, palette.faded("void", 0.75))
			var front := Rect2(back.position, Vector2(t * 0.72 * ratio, back.size.y))
			draw_rect(front, palette.color(colour))


## Tile-local creature mark shapes in fractions of one tile. Every colour is
## a palette name; the body uses the creature's configured palette colour.
static func creature_marker_shapes(colour := "cipher") -> Array:
	var body := colour if not colour.is_empty() else "cipher"
	return [
		{"bounds": Rect2(0.24, 0.4, 0.5, 0.32), "color": body},
		{"bounds": Rect2(0.12, 0.24, 0.3, 0.28), "color": body},
		{"bounds": Rect2(0.18, 0.72, 0.12, 0.14), "color": "outline"},
		{"bounds": Rect2(0.62, 0.72, 0.12, 0.14), "color": "outline"},
		{"bounds": Rect2(0.68, 0.22, 0.2, 0.1), "color": body},
		{"bounds": Rect2(0.2, 0.32, 0.07, 0.07), "color": "now"},
	]


func _draw_path(origin: Vector2) -> void:
	var t := tile_size()
	for tile: Vector2i in path:
		var centre := origin + (Vector2(tile) + Vector2(0.5, 0.5)) * t
		draw_circle(centre, maxf(2.0, t * 0.12), palette.faded("now", 0.6))


## Draws the small bank strongbox, workbench, rest bed and shop stall marks in
## the same palette style as the market mark. They are client-side overlays
## from the tile constants only; they never change the map tiles or walking.
func _draw_service_marks(origin: Vector2) -> void:
	for tile: Vector2i in service_marker_tiles():
		_draw_service_mark(origin, tile)


## The service marker tiles drawn on this map. Town only.
func service_marker_tiles() -> Array:
	if not _is_town():
		return []
	return [BANK_TILE, WORK_TILE, REST_TILE, SHOP_TILE]


func _draw_service_mark(origin: Vector2, tile: Vector2i) -> void:
	var r := _rect(origin, tile.x, tile.y)
	var t := r.size.x
	for raw: Variant in service_marker_shapes(tile):
		var shape: Dictionary = raw
		var bounds: Rect2 = shape["bounds"]
		var box := Rect2(r.position + bounds.position * t, bounds.size * t)
		draw_rect(box, palette.color(String(shape["color"])))
		draw_rect(box, palette.color("outline"), false, 1.0)


## Tile-local marker shapes in fractions of one tile. The bank gets a small
## strongbox with a lid and lock; the work spot gets a small workbench with a
## tool; the rest spot gets a small bed with a pillow and blanket; the shop
## gets a small stall with an awning and two goods boxes. Every colour is a
## palette name.
static func service_marker_shapes(tile: Vector2i) -> Array:
	if tile == BANK_TILE:
		return [
			{"bounds": Rect2(0.2, 0.4, 0.6, 0.4), "color": "bench"},
			{"bounds": Rect2(0.18, 0.3, 0.64, 0.14), "color": "door"},
			{"bounds": Rect2(0.44, 0.5, 0.12, 0.14), "color": "lamp_light"},
		]
	if tile == WORK_TILE:
		return [
			{"bounds": Rect2(0.14, 0.36, 0.72, 0.2), "color": "bench"},
			{"bounds": Rect2(0.2, 0.56, 0.1, 0.24), "color": "outline"},
			{"bounds": Rect2(0.7, 0.56, 0.1, 0.24), "color": "outline"},
			{"bounds": Rect2(0.56, 0.22, 0.18, 0.14), "color": "sign"},
		]
	if tile == REST_TILE:
		return [
			{"bounds": Rect2(0.14, 0.38, 0.72, 0.34), "color": "cloth_light"},
			{"bounds": Rect2(0.14, 0.72, 0.72, 0.12), "color": "bench"},
			{"bounds": Rect2(0.14, 0.24, 0.24, 0.2), "color": "skin_light"},
			{"bounds": Rect2(0.44, 0.42, 0.38, 0.1), "color": "cloth_mid"},
		]
	if tile == SHOP_TILE:
		return [
			{"bounds": Rect2(0.12, 0.3, 0.76, 0.22), "color": "sign"},
			{"bounds": Rect2(0.18, 0.56, 0.64, 0.26), "color": "bench"},
			{"bounds": Rect2(0.26, 0.62, 0.16, 0.14), "color": "wall_top"},
			{"bounds": Rect2(0.58, 0.62, 0.16, 0.14), "color": "wall_top"},
		]
	return []


## The gate tile shape in fractions of one tile: a dark opening in a wooden
## frame. Every colour is a palette name.
static func gate_marker_shapes() -> Array:
	return [
		{"bounds": Rect2(0.14, 0.2, 0.72, 0.62), "color": "road"},
		{"bounds": Rect2(0.08, 0.12, 0.16, 0.78), "color": "fence"},
		{"bounds": Rect2(0.76, 0.12, 0.16, 0.78), "color": "fence"},
		{"bounds": Rect2(0.08, 0.1, 0.84, 0.14), "color": "fence"},
	]


## Draws the market, the shop stock and the crowd from the server town life
## state. Every colour comes from the palette. No state means nothing is drawn.
func _draw_town_life(origin: Vector2) -> void:
	if not _is_town() or not has_town_life:
		return
	_draw_market(origin)
	_draw_shop(origin)
	_draw_crowd(origin)


func _draw_market(origin: Vector2) -> void:
	var r := _rect(origin, MARKET_TILE.x, MARKET_TILE.y)
	var t := r.size.x
	var outline := palette.color("outline")
	var counter := Rect2(r.position.x + t * 0.1, r.position.y + t * 0.5, t * 0.8, t * 0.24)
	draw_rect(counter, palette.color("bench"))
	draw_rect(counter, outline, false, 1.0)
	var awning := Rect2(r.position.x + t * 0.06, r.position.y + t * 0.12, t * 0.88, t * 0.3)
	var awning_color := palette.color("sign") if market_open else palette.color("text_dim")
	draw_rect(awning, awning_color)
	draw_rect(awning, outline, false, 1.0)
	if market_open:
		var goods := Rect2(r.position.x + t * 0.24, r.position.y + t * 0.54, t * 0.2, t * 0.16)
		draw_rect(goods, palette.color("wall_top"))
		draw_rect(goods, outline, false, 1.0)
	else:
		draw_line(
			Vector2(awning.position.x, awning.position.y + awning.size.y),
			Vector2(awning.end.x, awning.position.y),
			outline,
			1.0
		)


func _draw_shop(origin: Vector2) -> void:
	var r := _rect(origin, SHOP_TILE.x, SHOP_TILE.y)
	var t := r.size.x
	var outline := palette.color("outline")
	var base := Rect2(r.position.x + t * 0.08, r.position.y + t * 0.34, t * 0.84, t * 0.54)
	draw_rect(base, palette.color("door"))
	draw_rect(base, outline, false, 1.0)
	var shown := mini(shop_stock, 8)
	for i in shown:
		var col := i % 4
		var row := i / 4
		var box := Rect2(
			r.position.x + t * 0.14 + col * t * 0.19,
			r.position.y + t * 0.4 + row * t * 0.2,
			t * 0.13,
			t * 0.13
		)
		draw_rect(box, palette.color("wall_top"))
		draw_rect(box, outline, false, 1.0)


func _draw_crowd(origin: Vector2) -> void:
	if crowd_size <= 0:
		return
	var t := tile_size()
	var centre := origin + (Vector2(MARKET_TILE) + Vector2(0.5, 0.5)) * t
	var shown := mini(crowd_size, 8)
	for i in shown:
		var angle := float(i) * TAU / float(maxi(1, shown)) + 0.4
		var radius := t * (0.8 + float(i % 2) * 0.3)
		var pos := centre + Vector2(cos(angle), sin(angle) * 0.55) * radius
		draw_circle(pos, t * 0.14, palette.faded("shadow", 0.24))
		draw_circle(pos + Vector2(0.0, -t * 0.06), t * 0.12, palette.color("cloth_light"))
		draw_arc(
			pos + Vector2(0.0, -t * 0.06), t * 0.12, 0.0, TAU, 10, palette.color("outline"), 1.0
		)


## Reads the fixed shopkeeper the server sent. Missing or malformed data is
## ignored; the client never picks a tile itself.
func _shopkeeper_form(raw: Variant) -> Dictionary:
	if typeof(raw) != TYPE_DICTIONARY:
		return {}
	var out: Dictionary = raw
	var x_raw: Variant = out.get("x", null)
	var y_raw: Variant = out.get("y", null)
	if typeof(x_raw) != TYPE_INT and typeof(x_raw) != TYPE_FLOAT:
		return {}
	if typeof(y_raw) != TYPE_INT and typeof(y_raw) != TYPE_FLOAT:
		return {}
	var x := int(x_raw)
	var y := int(y_raw)
	if x < 0 or y < 0:
		return {}
	return {
		"id": String(out.get("id", "")),
		"name": String(out.get("name", "")),
		"x": x,
		"y": y,
		"activity": String(out.get("activity", "shopkeeper")),
	}


## Draws the fixed shopkeeper from the server field only.
func _draw_shopkeeper(origin: Vector2) -> void:
	if not _is_town() or shopkeeper.is_empty():
		return
	_draw_townsperson(origin, shopkeeper)


## Draws only the townspeople the server sent. A person with no tile from the
## server is left out; the client never picks a tile itself.
func _draw_townspeople(origin: Vector2) -> void:
	if not _is_town() or townspeople.is_empty():
		return
	var items: Array = []
	for person: Dictionary in townspeople:
		items.append({"x": int(person["x"]), "y": int(person["y"]), "layer": 2, "person": person})
	for item: Dictionary in MapLoader.draw_order(items):
		_draw_townsperson(origin, item["person"])


func _draw_townsperson(origin: Vector2, person: Dictionary) -> void:
	var r := _rect(origin, int(person["x"]), int(person["y"]))
	var t := r.size.x
	var activity := String(person.get("activity", ""))
	var body_name := "cloth_mid"
	match activity:
		"walking":
			body_name = "cloth_hi"
		"working":
			body_name = "cloth_light"
		"home", "resting", "closed":
			body_name = "cloth_dark"
		"eating":
			body_name = "cloth_mid"
		"out":
			body_name = "cloth_hi"
		"shopkeeper":
			body_name = "cloth_hi"
	var outline := palette.color("outline")
	var cx := r.position.x + t * 0.5
	draw_circle(Vector2(cx, r.position.y + t * 0.84), t * 0.3, palette.faded("shadow", 0.30))
	var legs := Rect2(cx - t * 0.16, r.position.y + t * 0.64, t * 0.32, t * 0.24)
	draw_rect(legs, palette.color("trouser_mid"))
	draw_rect(legs, outline, false, 1.0)
	var torso := Rect2(cx - t * 0.2, r.position.y + t * 0.36, t * 0.4, t * 0.34)
	draw_rect(torso, palette.color(body_name))
	draw_rect(torso, outline, false, 1.0)
	var head := Vector2(cx, r.position.y + t * 0.27)
	draw_circle(head, t * 0.16, palette.color("skin_light"))
	draw_arc(head, t * 0.16, 0.0, TAU, 14, outline, 1.0)


func _draw_players(origin: Vector2) -> void:
	var items: Array = []
	for p: Dictionary in players:
		items.append({"x": int(p["x"]), "y": int(p["y"]), "layer": 2, "player": p})
	for item: Dictionary in MapLoader.draw_order(items):
		_draw_player(origin, item["player"])


func _draw_player(origin: Vector2, p: Dictionary) -> void:
	var r := _rect(origin, int(p["x"]), int(p["y"]))
	var t := r.size.x
	var role := String(p["role"])
	var body := palette.color(role if palette.has(role) else "vanguard")
	var outline := palette.color("outline")
	var cx := r.position.x + t * 0.5
	draw_circle(Vector2(cx, r.position.y + t * 0.84), t * 0.3, palette.faded("shadow", 0.32))
	var torso := Rect2(cx - t * 0.22, r.position.y + t * 0.34, t * 0.44, t * 0.48)
	draw_rect(torso, body)
	draw_rect(torso, outline, false, 1.0)
	var head := Vector2(cx, r.position.y + t * 0.26)
	draw_circle(head, t * 0.17, body)
	draw_arc(head, t * 0.17, 0.0, TAU, 14, outline, 1.0)
	var font_size := maxi(9, int(t * 0.42))
	var text := String(p["name"])
	var width := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var baseline := r.position.y - 3.0
	if bool(p["now"]):
		draw_rect(Rect2(cx - 3.0, baseline - font_size - 5.0, 6.0, 6.0), palette.color("now"))
	draw_string(
		_font,
		Vector2(cx - width * 0.5, baseline),
		text,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		font_size,
		palette.color("text")
	)


func _tile_of(data) -> Vector2i:
	if typeof(data) != TYPE_DICTIONARY:
		return Vector2i(-1, -1)
	var d: Dictionary = data
	if not d.has("x") or not d.has("y"):
		return Vector2i(-1, -1)
	return Vector2i(int(d["x"]), int(d["y"]))


func _tile_list(list) -> Array:
	var out: Array = []
	if typeof(list) != TYPE_ARRAY:
		return out
	for entry in list:
		out.append(_tile_of(entry))
	return out


func _ground_piles_list(list) -> Array:
	var out: Array = []
	if typeof(list) != TYPE_ARRAY:
		return out
	for entry in list:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var pile: Dictionary = entry
		if not pile.has("x") or not pile.has("y") or not pile.has("item") or not pile.has("count"):
			continue
		var x := int(pile.get("x", -1))
		var y := int(pile.get("y", -1))
		var item := String(pile.get("item", ""))
		var count := int(pile.get("count", 0))
		if x < 0 or y < 0 or item.is_empty() or count <= 0:
			continue
		if map != null and (x >= map.width or y >= map.height):
			continue
		out.append({"x": x, "y": y, "item": item, "count": count})
	return out


func _creatures_list(list) -> Array:
	var out: Array = []
	if typeof(list) != TYPE_ARRAY:
		return out
	for entry in list:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var creature: Dictionary = entry
		if not creature.has("x") or not creature.has("y"):
			continue
		var x := int(creature.get("x", -1))
		var y := int(creature.get("y", -1))
		if x < 0 or y < 0:
			continue
		if map != null and (x >= map.width or y >= map.height):
			continue
		var id := String(creature.get("id", ""))
		if id.is_empty():
			continue
		out.append(
			{
				"id": id,
				"kind": String(creature.get("kind", "")),
				"name": String(creature.get("name", "")),
				"colour": String(creature.get("colour", "")),
				"x": x,
				"y": y,
				"health": int(creature.get("health", 0)),
				"health_max": int(creature.get("health_max", 0)),
			}
		)
	return out


func _people_list(list) -> Array:
	var out: Array = []
	if typeof(list) != TYPE_ARRAY:
		return out
	for entry in list:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var p: Dictionary = entry
		if not p.has("id") or not p.has("x") or not p.has("y"):
			continue
		var id := String(p.get("id", ""))
		if id.is_empty():
			continue
		var x := int(p.get("x", -1))
		var y := int(p.get("y", -1))
		if x < 0 or y < 0:
			continue
		if map != null and (x >= map.width or y >= map.height):
			continue
		out.append({"id": id, "x": x, "y": y, "activity": String(p.get("activity", ""))})
	return out
