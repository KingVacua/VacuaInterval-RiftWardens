extends Node3D
## Builds the 3D world map from the same text map the 2D view reads.
##
## Every tile, building block, prop and the square marker come from the map
## text file and res://world/palette.json. Exits, rest spots and interactive
## objects come from res://world/areas.json, the map rest header and
## res://world/interactives.json. Nothing is placed by hand, so the 2D map,
## the server data and the 3D world cannot drift apart.
##
## Art slots: if a model file named after a kind (building, lamp, car, bench,
## bin, fence, sign, tree, square) is in the models folder, that model is used
## for every object of that kind. Otherwise a plain shape is built. The 3D
## world logs one PLACEHOLDER 3D line per missing kind.
##
## The shore map gets its own ground: sand along the water edge, rock outcrops
## in the shallows and a sand-tinted ground plane.

const MapLoader := preload("res://world/map.gd")
const Palette := preload("res://world/palette.gd")
const DropIn := preload("res://art3d/drop_in.gd")

const TILE_SIZE_METRES := 1.5
const TILE_GRID_X := 40
const TILE_GRID_Y := 30
const BUILDING_KIND := "building"
const SQUARE_KIND := "square"
const PROP_KINDS := ["lamp", "car", "bench", "bin", "fence", "sign", "tree"]
const KINDS := ["building", "lamp", "car", "bench", "bin", "fence", "sign", "tree", "square"]
const BUILDING_TILES := ["roof", "wall", "wall_top", "door", "window"]
const GROUND_TILES := ["ground", "road", "pavement", "grass", "water"]
const SHORE_MAP := "shore"
const AREAS_PATH := "res://world/areas.json"
const INTERACTIVES_PATH := "res://world/interactives.json"
const WEAPONS_PATH := "res://world/weapons.json"
const PETS_PATH := "res://world/pets.json"
const MAGIC_PATH := "res://world/magic.json"
const INTERACTIVE_PROP_KINDS := ["landmark", "gate", "lever", "campfire"]
const TOWN_GROUND_COLOUR := Color(0.23, 0.32, 0.18, 1.0)
const SHORE_GROUND_SHADE := 0.46
const LOOKS := {
	"day": {"lamp_energy": 0.0, "window_energy": 0.12},
	"dusk": {"lamp_energy": 1.6, "window_energy": 1.5},
	"night": {"lamp_energy": 2.8, "window_energy": 2.8},
}

var palette
var map
var model_dir := ""
## The map id this layout was built for (town, shore, wood and so on).
var map_id := "town"
## The matching areas.json entry, including exits, or {} when there is none.
var area_entry: Dictionary = {}
## Plain exit entries read from areas.json for this map.
var exits: Array = []
## One entry per built exit marker: {tile, to, node}.
var exit_nodes: Array = []
## Interactive entries read from interactives.json for this map.
var interactives: Array = []
## Interactive id -> built prop node.
var interactive_nodes: Dictionary = {}
## Interactive id -> true when open (gate, lever, door).
var interactive_states: Dictionary = {}
## The rest tile from the map rest header, or (-1, -1).
var rest_tile := Vector2i(-1, -1)
var rest_marker: Node3D = null
## The forge station from game/world/weapons.json, and the tile it stands on.
var forge_station: Node3D = null
var forge_tile := Vector2i(-1, -1)
var forge_station_tile := Vector2i(-1, -1)
var forge_name := ""
var forge_radius := 0
var forge_fire_light: OmniLight3D = null
## The pet house with its pen and door from game/world/pets.json.
var pet_house_node: Node3D = null
var pet_house_tile := Vector2i(-1, -1)
var pet_door_tile := Vector2i(-1, -1)
var pet_house_name := ""
var pet_house_radius := 0
var pet_pen_tiles: Array = []
## Hidden magic ways on this map read from game/world/magic.json.
## Each entry: {id, name, kind, verb, tile, radius}.
var magic_sites: Array = []
## Magic way id -> built site node.
var magic_site_nodes: Dictionary = {}
## Number of rock instances placed in the shore shallows.
var shore_rock_count := 0
## The ground plane colour this map theme uses.
var theme_ground_colour := TOWN_GROUND_COLOUR
## The buildings found as connected blocks of building tiles from the map.
var buildings: Array = []
## How many tiles of each prop kind the map has.
var prop_counts: Dictionary = {}
## One entry per built prop: {kind, tile, node}.
var prop_nodes: Array = []
## The slot model path used for each kind, or no key when the plain shape is used.
var slot_models: Dictionary = {}
## Kinds that had no slot model and use a plain shape.
var placeholder_kinds: Array = []
var collision: StaticBody3D
var shape_root: Node3D
var lamp_lights: Array = []
var square_marker: Node3D
var _materials: Dictionary = {}
var _emissive_materials: Dictionary = {}
var _rune_materials: Dictionary = {}
var _area_names: Dictionary = {}


## Builds the whole map layout from the map file, the world data and the
## models folder. Returns the map load result.
func build(map_path: String, models_dir: String, area_id := "town") -> bool:
	model_dir = models_dir
	map_id = area_id
	palette = Palette.new()
	palette.load_file()
	map = MapLoader.new()
	var ok: bool = map.load_file(map_path)
	shape_root = Node3D.new()
	shape_root.name = "Shapes"
	add_child(shape_root)
	_load_world_data()
	_find_slots()
	_build_tiles()
	_build_buildings()
	_build_props()
	_build_square()
	_build_shore_rocks()
	_build_interactives()
	_build_exits()
	_build_rest_marker()
	_build_forge()
	_build_pet_house()
	_build_magic_sites()
	_build_prop_lights()
	_build_collision()
	return ok


## Reads the area exits and interactive objects for this map from the same
## data files the server uses. A missing or malformed file leaves the map
## without those props and never stops the world from loading.
func _load_world_data() -> void:
	area_entry = {}
	exits = []
	interactives = []
	interactive_nodes = {}
	interactive_states = {}
	_rune_materials = {}
	_area_names = {}
	forge_station = null
	forge_tile = Vector2i(-1, -1)
	forge_station_tile = Vector2i(-1, -1)
	forge_name = ""
	forge_radius = 0
	forge_fire_light = null
	pet_house_node = null
	pet_house_tile = Vector2i(-1, -1)
	pet_door_tile = Vector2i(-1, -1)
	pet_house_name = ""
	pet_house_radius = 0
	pet_pen_tiles = []
	magic_sites = []
	magic_site_nodes = {}
	theme_ground_colour = TOWN_GROUND_COLOUR
	var weapons_data := _read_json(WEAPONS_PATH)
	var raw_forge: Variant = weapons_data.get("forge", null)
	if typeof(raw_forge) == TYPE_DICTIONARY:
		var forge_data: Dictionary = raw_forge
		if String(forge_data.get("map", "")) == map_id:
			forge_tile = Vector2i(
				int(forge_data.get("x", -1)), int(forge_data.get("y", -1))
			)
			forge_name = _plain_display_name(String(forge_data.get("name", "")))
			forge_radius = int(forge_data.get("radius", 0))
	var pets_data := _read_json(PETS_PATH)
	var raw_pet_house: Variant = pets_data.get("house", null)
	if typeof(raw_pet_house) == TYPE_DICTIONARY:
		var pet_data: Dictionary = raw_pet_house
		if String(pet_data.get("map", "")) == map_id:
			pet_house_tile = Vector2i(
				int(pet_data.get("x", -1)), int(pet_data.get("y", -1))
			)
			pet_door_tile = Vector2i(
				int(pet_data.get("door_x", -1)), int(pet_data.get("door_y", -1))
			)
			pet_house_name = _plain_display_name(String(pet_data.get("name", "")))
			pet_house_radius = int(pet_data.get("radius", 0))
			var raw_pen: Variant = pet_data.get("pen", [])
			if typeof(raw_pen) == TYPE_ARRAY:
				for raw_tile: Variant in raw_pen:
					if typeof(raw_tile) == TYPE_DICTIONARY:
						pet_pen_tiles.append(
							Vector2i(
								int((raw_tile as Dictionary).get("x", -1)),
								int((raw_tile as Dictionary).get("y", -1))
							)
						)
	var magic_data := _read_json(MAGIC_PATH)
	var raw_ways: Variant = magic_data.get("ways", null)
	if typeof(raw_ways) == TYPE_ARRAY:
		for raw_way: Variant in raw_ways:
			if typeof(raw_way) != TYPE_DICTIONARY:
				continue
			var way: Dictionary = raw_way
			if String(way.get("map", "")) != map_id:
				continue
			var site_tile := Vector2i(int(way.get("x", -1)), int(way.get("y", -1)))
			if site_tile.x < 0 or site_tile.y < 0:
				continue
			magic_sites.append(
				{
					"id": String(way.get("id", "")),
					"name": _plain_display_name(String(way.get("name", ""))),
					"kind": String(way.get("kind", "")),
					"verb": _plain_display_name(String(way.get("verb", ""))),
					"tile": site_tile,
					"radius": maxi(1, int(way.get("radius", 1))),
				}
			)
	if map_id == SHORE_MAP and palette != null:
		theme_ground_colour = palette.color("sand").darkened(SHORE_GROUND_SHADE)
	var areas_data := _read_json(AREAS_PATH)
	var raw_areas: Variant = areas_data.get("areas", null)
	if typeof(raw_areas) == TYPE_ARRAY:
		for raw_area: Variant in raw_areas:
			if typeof(raw_area) != TYPE_DICTIONARY:
				continue
			var area: Dictionary = raw_area
			var id := String(area.get("id", ""))
			if id.is_empty():
				continue
			_area_names[id] = _plain_display_name(String(area.get("name", id)))
			if id == map_id:
				area_entry = area
	if not area_entry.is_empty():
		var raw_exits: Variant = area_entry.get("exits", null)
		if typeof(raw_exits) == TYPE_ARRAY:
			for raw_exit: Variant in raw_exits:
				if typeof(raw_exit) != TYPE_DICTIONARY:
					continue
				var exit: Dictionary = raw_exit
				var exit_tile := Vector2i(int(exit.get("x", -1)), int(exit.get("y", -1)))
				var to_id := String(exit.get("to", ""))
				if exit_tile.x < 0 or exit_tile.y < 0 or to_id.is_empty():
					continue
				exits.append({"x": exit_tile.x, "y": exit_tile.y, "to": to_id})
	var interactive_data := _read_json(INTERACTIVES_PATH)
	var raw_entries: Variant = interactive_data.get("interactives", null)
	if typeof(raw_entries) == TYPE_ARRAY:
		for raw_entry: Variant in raw_entries:
			if typeof(raw_entry) != TYPE_DICTIONARY:
				continue
			var entry: Dictionary = raw_entry
			if String(entry.get("map", "")) != map_id:
				continue
			var kind := String(entry.get("kind", ""))
			if not INTERACTIVE_PROP_KINDS.has(kind):
				continue
			var clean := {
				"id": String(entry.get("id", "")),
				"kind": kind,
				"x": int(entry.get("x", 0)),
				"y": int(entry.get("y", 0)),
				"label": String(entry.get("label", "")),
				"description": String(entry.get("description", "")),
				"effect": entry.get("effect", {}),
			}
			if String(clean["id"]).is_empty():
				continue
			interactives.append(clean)
			var effect: Dictionary = clean["effect"] if typeof(clean["effect"]) == TYPE_DICTIONARY else {}
			if kind == "gate" or kind == "lever" or kind == "door":
				interactive_states[String(clean["id"])] = bool(effect.get("starts_open", false))


func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		return {}
	var json := JSON.new()
	if json.parse(text) != OK:
		return {}
	if typeof(json.data) != TYPE_DICTIONARY:
		return {}
	return json.data as Dictionary


static func _plain_display_name(raw: String) -> String:
	var text := raw.strip_edges()
	if text.begins_with("PLACEHOLDER:"):
		text = text.substr("PLACEHOLDER:".length()).strip_edges()
	return text


func _find_slots() -> void:
	slot_models = {}
	placeholder_kinds = []
	var files: Array = DropIn.model_files(model_dir)
	for kind: String in KINDS:
		var found := ""
		for path: String in files:
			if path.get_file().get_basename() == kind:
				found = path
				break
		if found.is_empty():
			placeholder_kinds.append(kind)
		else:
			slot_models[kind] = found


func _tile_center(x: int, y: int) -> Vector3:
	var wx := (float(x) + 0.5 - float(TILE_GRID_X) * 0.5) * TILE_SIZE_METRES
	var wz := (float(y) + 0.5 - float(TILE_GRID_Y) * 0.5) * TILE_SIZE_METRES
	return Vector3(wx, 0.0, wz)


func _material(colour_name: String, emissive := false) -> StandardMaterial3D:
	if emissive and _emissive_materials.has(colour_name):
		return _emissive_materials[colour_name]
	if not emissive and _materials.has(colour_name):
		return _materials[colour_name]
	var material := StandardMaterial3D.new()
	material.albedo_color = palette.color(colour_name)
	material.roughness = 0.95
	if emissive:
		material.emission_enabled = true
		material.emission = palette.color(colour_name)
		material.emission_energy_multiplier = 0.0
		_emissive_materials[colour_name] = material
	else:
		_materials[colour_name] = material
	return material


func _add_box(parent: Node3D, pos: Vector3, size: Vector3, material: Material, box_name := "Box") -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = box_name
	var box := BoxMesh.new()
	box.size = size
	node.mesh = box
	node.set_surface_override_material(0, material)
	node.position = pos
	parent.add_child(node)
	return node


func _add_cylinder(parent: Node3D, pos: Vector3, radius: float, height: float, material: Material, cyl_name := "Cylinder") -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = cyl_name
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 10
	node.mesh = mesh
	node.set_surface_override_material(0, material)
	node.position = pos
	parent.add_child(node)
	return node


## Ground tiles are batched into one MultiMesh per colour, so the map keeps
## the whole layout without hundreds of mesh nodes in headless checks. On the
## shore the grass beside water becomes sand and the ground path is sand too.
func _build_tiles() -> void:
	var tiles_root := Node3D.new()
	tiles_root.name = "GroundTiles"
	add_child(tiles_root)
	var groups := {}
	for y in map.height:
		for x in map.width:
			var tile: String = map.tile_at(x, y)
			if not GROUND_TILES.has(tile):
				continue
			var visual := _visual_tile(x, y, tile)
			if not groups.has(visual):
				groups[visual] = []
			groups[visual].append(_tile_center(x, y) + Vector3(0.0, 0.02, 0.0))
	for tile: String in groups:
		var positions: Array = groups[tile]
		var box := BoxMesh.new()
		box.size = Vector3(TILE_SIZE_METRES, 0.04, TILE_SIZE_METRES)
		box.material = _material(tile)
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = box
		batch.instance_count = positions.size()
		for index in positions.size():
			batch.set_instance_transform(index, Transform3D(Basis.IDENTITY, positions[index]))
		var node := MultiMeshInstance3D.new()
		node.name = "Tiles_" + tile
		node.multimesh = batch
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tiles_root.add_child(node)


## The palette colour a map tile renders as. The shore uses sand for its
## ground path and for grass that touches water, so every pond has a beach.
func _visual_tile(x: int, y: int, tile: String) -> String:
	if map_id != SHORE_MAP:
		return tile
	match tile:
		"water":
			return "water"
		"ground":
			return "sand"
		"grass":
			return "sand" if _touches_water(x, y) else "grass"
	return tile


func _touches_water(x: int, y: int) -> bool:
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			if dx == 0 and dy == 0:
				continue
			var nx := x + dx
			var ny := y + dy
			if nx < 0 or ny < 0 or nx >= map.width or ny >= map.height:
				continue
			if map.tile_at(nx, ny) == "water":
				return true
	return false

func _find_building_components() -> Array:
	var seen := {}
	var out: Array = []
	for y in map.height:
		for x in map.width:
			if not BUILDING_TILES.has(map.tile_at(x, y)):
				continue
			var start := Vector2i(x, y)
			if seen.has(start):
				continue
			seen[start] = true
			var stack: Array = [start]
			var cells: Array = []
			while not stack.is_empty():
				var point: Vector2i = stack.pop_back()
				cells.append(point)
				for step: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var next := point + step
					if next.x < 0 or next.y < 0 or next.x >= map.width or next.y >= map.height:
						continue
					if seen.has(next) or not BUILDING_TILES.has(map.tile_at(next.x, next.y)):
						continue
					seen[next] = true
					stack.append(next)
			cells.sort_custom(
				func(a: Vector2i, b: Vector2i) -> bool:
					if a.y != b.y:
						return a.y < b.y
					return a.x < b.x
			)
			var min_x := 9999
			var max_x := -1
			var min_y := 9999
			var max_y := -1
			var sum_x := 0.0
			var sum_y := 0.0
			for tile: Vector2i in cells:
				min_x = mini(min_x, tile.x)
				max_x = maxi(max_x, tile.x)
				min_y = mini(min_y, tile.y)
				max_y = maxi(max_y, tile.y)
				sum_x += float(tile.x)
				sum_y += float(tile.y)
			out.append(
				{
					"tiles": cells,
					"min_x": min_x,
					"max_x": max_x,
					"min_y": min_y,
					"max_y": max_y,
					"center": _tile_center(int(round(sum_x / float(cells.size()))), int(round(sum_y / float(cells.size())))),
				}
			)
	out.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			if int(a["min_y"]) != int(b["min_y"]):
				return int(a["min_y"]) < int(b["min_y"])
			return int(a["min_x"]) < int(b["min_x"])
	)
	return out


func _build_buildings() -> void:
	var root := Node3D.new()
	root.name = "Buildings"
	add_child(root)
	buildings = _find_building_components()
	var wall_height := float(map.tile_heights.get("wall", 2)) * TILE_SIZE_METRES
	var roof_height := float(map.tile_heights.get("roof", 2)) * TILE_SIZE_METRES
	var slot_path := String(slot_models.get(BUILDING_KIND, ""))
	for index in buildings.size():
		var info: Dictionary = buildings[index]
		if not slot_path.is_empty():
			var model: Node = DropIn.load_model(slot_path)
			if model is Node3D:
				var model_node := model as Node3D
				model_node.name = "BuildingModel_%d" % index
				model_node.position = info["center"]
				root.add_child(model_node)
				continue
		var building := Node3D.new()
		building.name = "Building_%d" % index
		root.add_child(building)
		var cells: Array = info["tiles"]
		for tile: Vector2i in cells:
			var tile_name: String = map.tile_at(tile.x, tile.y)
			var center := _tile_center(tile.x, tile.y)
			if tile_name == "roof":
				_add_box(
					building,
					center + Vector3(0.0, roof_height * 0.5, 0.0),
					Vector3(TILE_SIZE_METRES, roof_height, TILE_SIZE_METRES),
					_material("wall"),
					"Wall_%d_%d" % [tile.x, tile.y]
				)
				_add_box(
					building,
					center + Vector3(0.0, roof_height + 0.16, 0.0),
					Vector3(TILE_SIZE_METRES + 0.18, 0.32, TILE_SIZE_METRES + 0.18),
					_material("roof_mid"),
					"Roof_%d_%d" % [tile.x, tile.y]
				)
				continue
			var wall_colour := "wall_top" if tile_name == "wall_top" else "wall"
			_add_box(
				building,
				center + Vector3(0.0, wall_height * 0.5, 0.0),
				Vector3(TILE_SIZE_METRES, wall_height, TILE_SIZE_METRES),
				_material(wall_colour),
				"Wall_%d_%d" % [tile.x, tile.y]
			)
			# Doors and windows sit on the south face, the side that faces the road.
			if tile_name == "door":
				_add_box(
					building,
					center + Vector3(0.0, 1.05, TILE_SIZE_METRES * 0.5 + 0.04),
					Vector3(0.75, 1.9, 0.08),
					_material("door"),
					"Door_%d_%d" % [tile.x, tile.y]
				)
		# Windows sit on the front wall of the block so they can be seen and lit.
		for tile: Vector2i in cells:
			if map.tile_at(tile.x, tile.y) != "window":
				continue
			_add_box(
				building,
				_tile_center(tile.x, int(info["max_y"])) + Vector3(0.0, 1.8, TILE_SIZE_METRES * 0.5 + 0.04),
				Vector3(0.85, 0.75, 0.08),
				_material("window", true),
				"Window_%d_%d" % [tile.x, int(info["max_y"])]
			)


func _build_props() -> void:
	var root := Node3D.new()
	root.name = "Props"
	add_child(root)
	prop_counts = {}
	prop_nodes = []
	for kind: String in PROP_KINDS:
		var cells: Array = map.tiles_of(kind)
		prop_counts[kind] = cells.size()
		var slot_path := String(slot_models.get(kind, ""))
		for tile: Vector2i in cells:
			var node: Node3D = null
			if not slot_path.is_empty():
				var loaded: Node = DropIn.load_model(slot_path)
				if loaded is Node3D:
					node = loaded as Node3D
			if node == null:
				node = _prop_shape(kind)
			node.name = "%s_%d_%d" % [kind.capitalize(), tile.x, tile.y]
			node.position = _tile_center(tile.x, tile.y)
			root.add_child(node)
			prop_nodes.append({"kind": kind, "tile": tile, "node": node})


func _prop_shape(kind: String) -> Node3D:
	var root := Node3D.new()
	match kind:
		"lamp":
			_add_box(root, Vector3(0.0, 1.2, 0.0), Vector3(0.14, 2.4, 0.14), _material("outline"), "Post")
			_add_box(root, Vector3(0.0, 2.55, 0.0), Vector3(0.46, 0.24, 0.46), _material("lamp_light", true), "Head")
		"car":
			_add_box(root, Vector3(0.0, 0.55, 0.0), Vector3(1.4, 0.7, 1.1), _material("car"), "Body")
			_add_box(root, Vector3(0.0, 1.05, 0.0), Vector3(0.95, 0.42, 0.9), _material("window"), "Cabin")
		"bench":
			_add_box(root, Vector3(0.0, 0.5, 0.0), Vector3(1.15, 0.16, 0.48), _material("bench"), "Seat")
			_add_box(root, Vector3(0.0, 0.78, -0.22), Vector3(1.15, 0.42, 0.1), _material("bench"), "Back")
			_add_box(root, Vector3(-0.42, 0.22, 0.0), Vector3(0.1, 0.44, 0.42), _material("outline"), "LegLeft")
			_add_box(root, Vector3(0.42, 0.22, 0.0), Vector3(0.1, 0.44, 0.42), _material("outline"), "LegRight")
		"bin":
			_add_cylinder(root, Vector3(0.0, 0.38, 0.0), 0.28, 0.76, _material("bin"), "Can")
			_add_cylinder(root, Vector3(0.0, 0.79, 0.0), 0.31, 0.08, _material("outline"), "Lid")
		"fence":
			_add_box(root, Vector3(0.0, 0.46, 0.0), Vector3(1.46, 0.86, 0.12), _material("fence"), "Fence")
		"sign":
			_add_box(root, Vector3(0.0, 0.78, 0.0), Vector3(0.1, 1.56, 0.1), _material("outline"), "Post")
			_add_box(root, Vector3(0.0, 1.48, 0.0), Vector3(0.92, 0.56, 0.1), _material("sign"), "Board")
		"tree":
			_add_cylinder(root, Vector3(0.0, 0.8, 0.0), 0.17, 1.6, _material("bench"), "Trunk")
			var canopy := SphereMesh.new()
			canopy.radius = 0.95
			canopy.height = 1.9
			var leaves := MeshInstance3D.new()
			leaves.name = "Canopy"
			leaves.mesh = canopy
			leaves.set_surface_override_material(0, _material("grass_dark"))
			leaves.position = Vector3(0.0, 2.5, 0.0)
			root.add_child(leaves)
	return root


func _build_square() -> void:
	if map.mark.x < 0 or map.mark.y < 0:
		square_marker = null
		return
	var slot_path := String(slot_models.get(SQUARE_KIND, ""))
	if not slot_path.is_empty():
		var loaded: Node = DropIn.load_model(slot_path)
		if loaded is Node3D:
			square_marker = loaded as Node3D
			square_marker.name = "SquareMarker"
			if map.mark.x >= 0 and map.mark.y >= 0:
				square_marker.position = _tile_center(map.mark.x, map.mark.y)
			add_child(square_marker)
			return
	square_marker = Node3D.new()
	square_marker.name = "SquareMarker"
	if map.mark.x >= 0 and map.mark.y >= 0:
		square_marker.position = _tile_center(map.mark.x, map.mark.y)
	add_child(square_marker)
	_add_cylinder(square_marker, Vector3(0.0, 0.18, 0.0), 0.66, 0.36, _material("pavement"), "Plinth")
	_add_cylinder(square_marker, Vector3(0.0, 0.385, 0.0), 0.5, 0.08, _material("now", true), "Cap")


## Low rock outcrops in the shallows beside the shore path. One MultiMesh
## carries every rock, so the shore edge reads as rock beside water without
## adding many mesh nodes. Rocks sit on the water side only.
func _build_shore_rocks() -> void:
	shore_rock_count = 0
	if map_id != SHORE_MAP:
		return
	var transforms: Array = []
	for y in map.height:
		for x: int in map.width:
			if map.tile_at(x, y) != "water":
				continue
			for step: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var nx: int = x + step.x
				var ny: int = y + step.y
				if nx < 0 or ny < 0 or nx >= map.width or ny >= map.height:
					continue
				if map.tile_at(nx, ny) == "water":
					continue
				var pick: int = posmod(x * 73 + y * 131 + step.x * 17 + step.y * 29, 5)
				if pick >= 2:
					continue
				var centre := _tile_center(x, y)
				var scale_x: float = 0.26 + float(pick) * 0.12
				var scale_y: float = 0.22 + float(posmod(x + y * 3, 3)) * 0.1
				var scale_z: float = 0.3 + float(posmod(x * 2 + y, 2)) * 0.12
				var basis := Basis(Vector3.UP, float(posmod(x * 7 + y * 5, 6)) * 0.5).scaled(
					Vector3(scale_x, scale_y, scale_z)
				)
				var pos := centre + Vector3(
					float(step.x) * 0.34, 0.02 + scale_y * 0.5, float(step.y) * 0.34
				)
				transforms.append(Transform3D(basis, pos))
	if transforms.is_empty():
		return
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 1.0
	sphere.radial_segments = 6
	sphere.rings = 2
	sphere.material = _material("rock")
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = sphere
	batch.instance_count = transforms.size()
	for index in transforms.size():
		batch.set_instance_transform(index, transforms[index])
	var node := MultiMeshInstance3D.new()
	node.name = "ShoreRocks"
	node.multimesh = batch
	add_child(node)
	shore_rock_count = transforms.size()


## Builds the landmarks, gates, levers and campfires on this map from the
## server data. Their default open or closed state comes from starts_open; the
## server view then updates it near the player.
func _build_interactives() -> void:
	if interactives.is_empty():
		return
	var root := Node3D.new()
	root.name = "Interactives"
	add_child(root)
	for raw: Variant in interactives:
		var entry: Dictionary = raw
		var node := _interactive_shape(entry)
		if node == null:
			continue
		var entry_id := String(entry.get("id", ""))
		var tile := Vector2i(int(entry.get("x", 0)), int(entry.get("y", 0)))
		node.name = "Interactive_" + entry_id.validate_node_name()
		node.position = _tile_center(tile.x, tile.y)
		var effect: Dictionary = entry.get("effect", {}) if typeof(entry.get("effect")) == TYPE_DICTIONARY else {}
		node.set_meta("interactive_id", entry_id)
		node.set_meta("kind", String(entry.get("kind", "")))
		node.set_meta("tile", tile)
		node.set_meta("label", String(entry.get("label", "")))
		if effect.has("discovery"):
			node.set_meta("discovery", String(effect.get("discovery", "")))
		root.add_child(node)
		interactive_nodes[entry_id] = node
	var state_ids: Array = interactive_states.keys()
	for raw_id: Variant in state_ids:
		var state_id := String(raw_id)
		set_interactive_state(state_id, bool(interactive_states.get(state_id, false)))


func _interactive_shape(entry: Dictionary) -> Node3D:
	match String(entry.get("kind", "")):
		"landmark":
			return _make_landmark(entry)
		"gate":
			return _make_gate()
		"lever":
			return _make_lever()
		"campfire":
			return _make_campfire()
	return null


## A tall, weathered standing stone with a carved rune. The rune glows soft
## blue when the landmark has not been found and bright when it has.
func _make_landmark(entry: Dictionary) -> Node3D:
	var root := Node3D.new()
	var rock := _material("rock")
	_add_box(root, Vector3(0.0, 0.11, 0.0), Vector3(1.45, 0.22, 1.15), rock, "BaseSlab")
	_add_box(root, Vector3(0.62, 0.24, 0.28), Vector3(0.42, 0.48, 0.4), rock, "SideStone")
	_add_box(root, Vector3(-0.6, 0.18, -0.22), Vector3(0.34, 0.36, 0.34), rock, "BackStone")
	var moss := _material("grass_dark")
	_add_box(root, Vector3(-0.32, 0.36, 0.26), Vector3(0.5, 0.3, 0.4), moss, "MossLeft")
	_add_box(root, Vector3(0.24, 0.32, -0.32), Vector3(0.46, 0.26, 0.4), moss, "MossRight")
	var stone := Node3D.new()
	stone.name = "Stone"
	stone.position = Vector3(0.0, 1.53, 0.0)
	stone.rotation_degrees = Vector3(-3.0, 12.0, 6.0)
	root.add_child(stone)
	var monolith := _add_cylinder(stone, Vector3.ZERO, 0.44, 3.0, rock, "Monolith")
	var body := monolith.mesh as CylinderMesh
	body.top_radius = 0.29
	body.bottom_radius = 0.5
	body.radial_segments = 7
	body.height = 3.0
	_add_box(stone, Vector3(0.12, 1.5, 0.02), Vector3(0.38, 0.42, 0.36), rock, "TopChunk")
	var entry_id := String(entry.get("id", ""))
	var rune := _rune_material(entry_id)
	_add_box(stone, Vector3(0.0, 0.24, 0.4), Vector3(0.13, 0.98, 0.06), rune, "RuneStem")
	var arm := _add_box(stone, Vector3(0.1, 0.5, 0.41), Vector3(0.42, 0.11, 0.06), rune, "RuneArm")
	arm.rotation_degrees = Vector3(0.0, 0.0, -34.0)
	var foot := _add_box(stone, Vector3(-0.09, 0.06, 0.41), Vector3(0.32, 0.1, 0.06), rune, "RuneFoot")
	foot.rotation_degrees = Vector3(0.0, 0.0, 24.0)
	var glow := OmniLight3D.new()
	glow.name = "RuneGlow"
	glow.light_color = palette.color("water_hi")
	glow.omni_range = 4.5
	glow.omni_attenuation = 1.4
	glow.light_energy = 0.0
	glow.position = Vector3(0.0, 0.4, 0.85)
	stone.add_child(glow)
	var effect: Dictionary = entry.get("effect", {}) if typeof(entry.get("effect")) == TYPE_DICTIONARY else {}
	root.set_meta("discovery", String(effect.get("discovery", "")))
	root.set_meta("found", false)
	return root


func _rune_material(entry_id: String) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	var colour: Color = palette.color("water_hi")
	material.albedo_color = colour
	material.roughness = 0.45
	material.emission_enabled = true
	material.emission = colour
	material.emission_energy_multiplier = 0.22
	_rune_materials[entry_id] = material
	return material


## A wooden shore gate: two posts and a top beam hold swinging bars. Closed
## bars block the opening; open bars swing aside on the left post.
func _make_gate() -> Node3D:
	var root := Node3D.new()
	var wood := _material("fence")
	var dark := _material("bench")
	_add_box(root, Vector3(-0.68, 0.85, 0.0), Vector3(0.18, 1.7, 0.18), dark, "PostLeft")
	_add_box(root, Vector3(0.68, 0.85, 0.0), Vector3(0.18, 1.7, 0.18), dark, "PostRight")
	_add_box(root, Vector3(0.0, 1.64, 0.0), Vector3(1.56, 0.16, 0.2), wood, "TopBeam")
	var bars := Node3D.new()
	bars.name = "Bars"
	bars.position = Vector3(-0.58, 0.0, 0.0)
	root.add_child(bars)
	_add_box(bars, Vector3(0.58, 0.48, 0.0), Vector3(1.16, 0.14, 0.09), wood, "BarLow")
	_add_box(bars, Vector3(0.58, 0.88, 0.0), Vector3(1.16, 0.14, 0.09), wood, "BarMid")
	_add_box(bars, Vector3(0.58, 1.28, 0.0), Vector3(1.16, 0.14, 0.09), wood, "BarHigh")
	_add_box(bars, Vector3(0.58, 0.86, 0.07), Vector3(0.12, 1.08, 0.08), dark, "Brace")
	return root


func _make_lever() -> Node3D:
	var root := Node3D.new()
	_add_box(root, Vector3(0.0, 0.12, 0.0), Vector3(0.66, 0.24, 0.66), _material("rock"), "Base")
	_add_box(root, Vector3(0.0, 0.46, 0.0), Vector3(0.22, 0.6, 0.22), _material("outline"), "Post")
	var handle := Node3D.new()
	handle.name = "Handle"
	handle.position = Vector3(0.0, 0.64, 0.0)
	root.add_child(handle)
	_add_box(handle, Vector3(0.0, 0.4, 0.0), Vector3(0.1, 0.9, 0.1), _material("bench"), "LeverArm")
	_add_box(handle, Vector3(0.0, 0.88, 0.0), Vector3(0.22, 0.22, 0.22), _material("now"), "Knob")
	return root


func _make_campfire() -> Node3D:
	var root := Node3D.new()
	var stone := _material("rock")
	for i in 6:
		var angle := float(i) * TAU / 6.0
		_add_box(
			root,
			Vector3(cos(angle) * 0.42, 0.13, sin(angle) * 0.42),
			Vector3(0.24, 0.26, 0.24),
			stone,
			"Stone_%d" % i
		)
	var log_a := _add_box(root, Vector3(0.0, 0.17, 0.0), Vector3(0.7, 0.16, 0.16), _material("bench"), "LogA")
	log_a.rotation_degrees = Vector3(0.0, 28.0, 0.0)
	var log_b := _add_box(root, Vector3(0.0, 0.17, 0.0), Vector3(0.7, 0.16, 0.16), _material("bench"), "LogB")
	log_b.rotation_degrees = Vector3(0.0, -34.0, 0.0)
	_add_box(root, Vector3(0.0, 0.46, 0.0), Vector3(0.3, 0.46, 0.3), _material("lamp_light", true), "Flame")
	_add_box(root, Vector3(0.0, 0.78, 0.0), Vector3(0.16, 0.26, 0.16), _material("window", true), "FlameTip")
	return root


## Route markers for the exits from areas.json. Each is an open arch with a
## plain label naming the destination, so the way on reads in 3D.
func _build_exits() -> void:
	exit_nodes = []
	if exits.is_empty():
		return
	var root := Node3D.new()
	root.name = "Exits"
	add_child(root)
	for raw: Variant in exits:
		var exit: Dictionary = raw
		var tile := Vector2i(int(exit.get("x", 0)), int(exit.get("y", 0)))
		var to_id := String(exit.get("to", ""))
		var node := _make_exit_marker(to_id)
		node.name = "Exit_%d_%d" % [tile.x, tile.y]
		node.position = _tile_center(tile.x, tile.y)
		node.set_meta("to", to_id)
		node.set_meta("tile", tile)
		root.add_child(node)
		exit_nodes.append({"tile": tile, "to": to_id, "node": node})


func _make_exit_marker(to_id: String) -> Node3D:
	var root := Node3D.new()
	_add_box(root, Vector3(-0.64, 1.02, 0.0), Vector3(0.14, 2.04, 0.14), _material("outline"), "PostLeft")
	_add_box(root, Vector3(0.64, 1.02, 0.0), Vector3(0.14, 2.04, 0.14), _material("outline"), "PostRight")
	_add_box(root, Vector3(0.0, 2.0, 0.0), Vector3(1.54, 0.12, 0.18), _material("outline"), "Beam")
	_add_box(root, Vector3(0.0, 1.64, 0.0), Vector3(1.22, 0.44, 0.1), _material("sign"), "Board")
	var label := Label3D.new()
	label.name = "ExitLabel"
	label.text = "To " + String(_area_names.get(to_id, to_id))
	label.position = Vector3(0.0, 2.34, 0.0)
	label.font_size = 40
	label.pixel_size = 0.01
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.outline_size = 8
	label.outline_modulate = Color(0.08, 0.09, 0.12, 0.9)
	root.add_child(label)
	return root


## The rest spot from the map rest header, drawn as a small bed like the 2D
## rest marker: frame, mattress, pillow and blanket.
func _build_rest_marker() -> void:
	rest_marker = null
	rest_tile = map.rest
	if rest_tile.x < 0 or rest_tile.y < 0:
		return
	var root := Node3D.new()
	root.name = "RestMarker_%d_%d" % [rest_tile.x, rest_tile.y]
	root.position = _tile_center(rest_tile.x, rest_tile.y)
	add_child(root)
	_add_box(root, Vector3(0.0, 0.16, 0.0), Vector3(0.86, 0.18, 1.12), _material("bench"), "Frame")
	_add_box(root, Vector3(0.0, 0.32, 0.05), Vector3(0.76, 0.16, 0.94), _material("cloth_light"), "Mattress")
	_add_box(root, Vector3(0.0, 0.43, -0.33), Vector3(0.62, 0.12, 0.26), _material("frame_light"), "Pillow")
	_add_box(root, Vector3(0.0, 0.42, 0.14), Vector3(0.78, 0.06, 0.56), _material("cloth_mid"), "Blanket")
	_add_box(root, Vector3(-0.34, 0.05, 0.0), Vector3(0.1, 0.1, 1.0), _material("outline"), "LegLeft")
	_add_box(root, Vector3(0.34, 0.05, 0.0), Vector3(0.1, 0.1, 1.0), _material("outline"), "LegRight")
	root.set_meta("tile", rest_tile)
	rest_marker = root


## Sets one gate or lever open or closed from the server view. A gate swings
## its bars aside when open; a lever tilts its handle.
func set_interactive_state(entry_id: String, open_value: bool) -> void:
	if not interactive_nodes.has(entry_id):
		return
	interactive_states[entry_id] = open_value
	var node: Node3D = interactive_nodes[entry_id]
	if node == null or not is_instance_valid(node):
		return
	var kind := String(node.get_meta("kind", ""))
	if kind == "gate":
		var bars := node.get_node_or_null("Bars") as Node3D
		if bars != null:
			bars.rotation_degrees = Vector3(0.0, -82.0 if open_value else 0.0, 0.0)
	elif kind == "lever":
		var handle := node.get_node_or_null("Handle") as Node3D
		if handle != null:
			handle.rotation_degrees = Vector3(0.0, 0.0, 38.0 if open_value else -38.0)
	node.set_meta("open", open_value)


func interactive_is_open(entry_id: String) -> bool:
	return bool(interactive_states.get(entry_id, false))


func interactive_entry(entry_id: String) -> Dictionary:
	for raw: Variant in interactives:
		var entry: Dictionary = raw
		if String(entry.get("id", "")) == entry_id:
			return entry
	return {}


## Turns the landmark runes on or off from the server discoveries rows.
func apply_discoveries(found_ids: Dictionary) -> void:
	for raw: Variant in interactives:
		var entry: Dictionary = raw
		var effect: Dictionary = entry.get("effect", {}) if typeof(entry.get("effect")) == TYPE_DICTIONARY else {}
		if String(effect.get("kind", "")) != "discover":
			continue
		var discovery_id := String(effect.get("discovery", ""))
		set_discovery_found(discovery_id, found_ids.has(discovery_id))


func set_discovery_found(discovery_id: String, found: bool) -> void:
	if discovery_id.is_empty():
		return
	for raw: Variant in interactives:
		var entry: Dictionary = raw
		var effect: Dictionary = entry.get("effect", {}) if typeof(entry.get("effect")) == TYPE_DICTIONARY else {}
		if String(effect.get("kind", "")) != "discover" or String(effect.get("discovery", "")) != discovery_id:
			continue
		var entry_id := String(entry.get("id", ""))
		if _rune_materials.has(entry_id):
			var rune: StandardMaterial3D = _rune_materials[entry_id]
			rune.emission_energy_multiplier = 1.8 if found else 0.22
		if interactive_nodes.has(entry_id):
			var node: Node3D = interactive_nodes[entry_id]
			if node != null and is_instance_valid(node):
				node.set_meta("found", found)
				var glow := node.get_node_or_null("Stone/RuneGlow") as OmniLight3D
				if glow != null:
					glow.light_energy = 2.2 if found else 0.0


func landmark_rune_energy(entry_id: String) -> float:
	if not _rune_materials.has(entry_id):
		return 0.0
	return (_rune_materials[entry_id] as StandardMaterial3D).emission_energy_multiplier


## Builds the town forge station from game/world/weapons.json: a stone hearth
## with a fire, a dark anvil and a quench barrel, all from the town palette.
## The station stands beside the server forge tile so the player can stand on
## the tile and still see the whole station in front of them.
func _build_forge() -> void:
	if forge_tile.x < 0 or forge_tile.y < 0 or forge_name.is_empty():
		return
	if not map.walkable(forge_tile.x, forge_tile.y):
		return
	var station_tile := forge_tile
	for step: Vector2i in [Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1)]:
		var candidate := forge_tile + step
		if (
			candidate.x < 0
			or candidate.y < 0
			or candidate.x >= map.width
			or candidate.y >= map.height
		):
			continue
		if map.walkable(candidate.x, candidate.y) and map.tile_at(candidate.x, candidate.y) != "road":
			station_tile = candidate
			break
	forge_station_tile = station_tile
	var root := Node3D.new()
	root.name = "ForgeStation"
	root.position = _tile_center(station_tile.x, station_tile.y)
	root.set_meta("forge_tile", forge_tile)
	root.set_meta("station_tile", station_tile)
	root.set_meta("name", forge_name)
	root.set_meta("radius", forge_radius)
	add_child(root)
	var stone := _material("rock")
	var pavement := _material("pavement")
	var dark := _material("outline")
	var wall := _material("wall")
	var wood := _material("bench")
	var metal := _material("curb")
	_add_box(root, Vector3(0.0, 0.07, 0.0), Vector3(1.34, 0.14, 1.04), stone, "ForgeBase")
	_add_box(root, Vector3(-0.36, 0.14, -0.22), Vector3(0.72, 0.12, 0.62), pavement, "HearthSlab")
	_add_box(root, Vector3(-0.36, 0.48, -0.22), Vector3(0.58, 0.62, 0.5), wall, "HearthBody")
	_add_box(root, Vector3(-0.36, 0.82, -0.22), Vector3(0.72, 0.1, 0.64), dark, "HearthTop")
	_add_box(root, Vector3(-0.36, 1.38, -0.38), Vector3(0.4, 1.02, 0.32), wall, "Chimney")
	_add_box(root, Vector3(-0.36, 1.92, -0.38), Vector3(0.5, 0.1, 0.42), stone, "ChimneyCap")
	_add_box(root, Vector3(-0.36, 0.88, -0.22), Vector3(0.42, 0.06, 0.38), dark, "CoalBed")
	var fire_mat := _fire_colour_material(Color(1.0, 0.36, 0.06, 1.0), 2.2)
	var flame := _add_box(root, Vector3(-0.36, 1.04, -0.18), Vector3(0.38, 0.34, 0.28), fire_mat, "Fire")
	flame.set_meta("kind", "forge_fire")
	_add_box(root, Vector3(-0.36, 1.27, -0.24), Vector3(0.2, 0.24, 0.18), _fire_colour_material(Color(1.0, 0.78, 0.22, 1.0), 2.6), "FireTip")
	_add_box(root, Vector3(0.34, 0.24, 0.2), Vector3(0.38, 0.36, 0.34), wood, "AnvilStand")
	_add_box(root, Vector3(0.34, 0.47, 0.2), Vector3(0.52, 0.16, 0.3), dark, "AnvilBody")
	_add_box(root, Vector3(0.34, 0.56, 0.2), Vector3(0.42, 0.05, 0.24), metal, "AnvilFace")
	_add_box(root, Vector3(0.65, 0.47, 0.2), Vector3(0.18, 0.12, 0.16), dark, "AnvilHorn")
	_add_cylinder(root, Vector3(0.42, 0.4, -0.28), 0.23, 0.64, wood, "QuenchBarrel")
	_add_cylinder(root, Vector3(0.42, 0.2, -0.28), 0.245, 0.08, dark, "BarrelHoopLow")
	_add_cylinder(root, Vector3(0.42, 0.62, -0.28), 0.245, 0.08, dark, "BarrelHoopHigh")
	_add_cylinder(root, Vector3(0.42, 0.73, -0.28), 0.19, 0.04, _material("water"), "QuenchWater")
	var glow := OmniLight3D.new()
	glow.name = "ForgeGlow"
	glow.light_color = palette.color("lamp_light")
	glow.omni_range = 4.2
	glow.omni_attenuation = 1.3
	glow.light_energy = 1.1
	glow.shadow_enabled = false
	glow.position = Vector3(-0.2, 1.15, 0.4)
	root.add_child(glow)
	forge_fire_light = glow
	var label := Label3D.new()
	label.name = "ForgeLabel"
	label.text = forge_name
	label.position = Vector3(0.0, 2.26, 0.0)
	label.font_size = 34
	label.pixel_size = 0.01
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.outline_size = 8
	label.outline_modulate = Color(0.08, 0.09, 0.12, 0.9)
	root.add_child(label)
	forge_station = root


## Builds the pet house with a pen and a door from game/world/pets.json. It
## stands outside town on the wild map, built from the same palette colours as
## the rest of the world. No car is part of it.
func _build_pet_house() -> void:
	if pet_house_tile.x < 0 or pet_house_tile.y < 0 or pet_house_name.is_empty():
		return
	if not map.walkable(pet_house_tile.x, pet_house_tile.y):
		return
	var root := Node3D.new()
	root.name = "PetHouse"
	root.position = _tile_center(pet_house_tile.x, pet_house_tile.y)
	root.set_meta("pet_house_tile", pet_house_tile)
	root.set_meta("pet_door_tile", pet_door_tile)
	root.set_meta("name", pet_house_name)
	root.set_meta("radius", pet_house_radius)
	add_child(root)
	var wall := _material("wall")
	var wall_top := _material("wall_top")
	var roof_mat := _material("wall_top")
	var door_mat := _material("door")
	var fence := _material("fence")
	var wood := _material("bench")
	var stone := _material("rock")
	var grass := _material("grass")
	_add_box(root, Vector3(0.0, 0.06, 0.0), Vector3(1.28, 0.12, 1.28), stone, "PetHouseBase")
	_add_box(root, Vector3(-0.28, 0.66, -0.28), Vector3(0.78, 1.08, 0.72), wall, "PetHouseWalls")
	_add_box(root, Vector3(-0.28, 1.24, -0.28), Vector3(0.94, 0.16, 0.88), roof_mat, "PetHouseRoof")
	_add_box(root, Vector3(-0.28, 1.46, -0.28), Vector3(0.62, 0.26, 0.56), wall_top, "PetHouseRoofTop")
	# The door faces the pen on the wild map.
	var door_local := Vector3(float(pet_door_tile.x - pet_house_tile.x), 0.0, float(pet_door_tile.y - pet_house_tile.y))
	var door_side := "x" if absf(door_local.x) >= absf(door_local.z) else "z"
	var door_offset := Vector3(0.0, 0.48, 0.0)
	if door_side == "x":
		door_offset.x = signf(door_local.x) * 0.05 if door_local.x != 0.0 else 0.05
		door_offset.x = (0.11 if door_local.x >= 0.0 else -0.11)
		_add_box(root, Vector3(-0.28 + door_offset.x, 0.48, -0.28), Vector3(0.12, 0.72, 0.36), door_mat, "PetHouseDoor")
	else:
		door_offset.z = 0.11 if door_local.z >= 0.0 else -0.11
		_add_box(root, Vector3(-0.28, 0.48, -0.28 + door_offset.z), Vector3(0.36, 0.72, 0.12), door_mat, "PetHouseDoor")
	_add_box(root, Vector3(-0.28, 1.02, 0.08), Vector3(0.98, 0.1, 0.34), roof_mat, "PetHousePorchRoof")
	_add_box(root, Vector3(-0.52, 0.6, 0.08), Vector3(0.08, 0.6, 0.08), wood, "PetHousePorchPost")
	_add_box(root, Vector3(-0.04, 0.6, 0.08), Vector3(0.08, 0.6, 0.08), wood, "PetHousePorchPost2")
	# Pen tiles from pets.json each get a low bed and fence posts.
	var pen := Node3D.new()
	pen.name = "PetPen"
	root.add_child(pen)
	for index in pet_pen_tiles.size():
		var tile: Vector2i = pet_pen_tiles[index]
		var center := _tile_center(tile.x, tile.y) - root.position
		_add_box(pen, center + Vector3(0.0, 0.03, 0.0), Vector3(1.12, 0.06, 1.12), grass, "PenGround_%d" % index)
		_add_box(pen, center + Vector3(0.0, 0.14, 0.0), Vector3(0.48, 0.16, 0.4), wood, "PenBed_%d" % index)
		for corner: Vector2i in [Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(1, 1)]:
			_add_box(
				pen,
				center + Vector3(float(corner.x) * 0.5, 0.32, float(corner.y) * 0.5),
				Vector3(0.08, 0.64, 0.08),
				fence,
				"PenPost_%d_%d_%d" % [index, corner.x, corner.y]
			)
		_add_box(pen, center + Vector3(0.0, 0.34, -0.5), Vector3(1.08, 0.07, 0.06), fence, "PenRail_%d_N" % index)
		_add_box(pen, center + Vector3(-0.5, 0.34, 0.0), Vector3(0.06, 0.07, 1.08), fence, "PenRail_%d_W" % index)
	var label := Label3D.new()
	label.name = "PetHouseLabel"
	label.text = pet_house_name
	label.position = Vector3(0.0, 2.05, 0.0)
	label.font_size = 34
	label.pixel_size = 0.01
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.outline_size = 8
	label.outline_modulate = Color(0.08, 0.09, 0.12, 0.9)
	root.add_child(label)
	pet_house_node = root


## Builds each hidden way into magic on this map from game/world/magic.json:
## a stone mark on the shore, a waiting teacher in the wood or an old text in
## the wild. Every site is a plain palette shape with no car and no shop sign.
func _build_magic_sites() -> void:
	for raw: Variant in magic_sites:
		var site: Dictionary = raw
		var site_tile: Vector2i = site.get("tile", Vector2i(-1, -1))
		if site_tile.x < 0 or site_tile.y < 0:
			continue
		if not map.walkable(site_tile.x, site_tile.y):
			continue
		var site_id := String(site.get("id", ""))
		var root := Node3D.new()
		root.name = "MagicSite_" + site_id.validate_node_name()
		root.position = _tile_center(site_tile.x, site_tile.y)
		root.set_meta("magic_site_id", site_id)
		root.set_meta("magic_kind", String(site.get("kind", "")))
		root.set_meta("magic_tile", site_tile)
		root.set_meta("name", String(site.get("name", "")))
		root.set_meta("radius", int(site.get("radius", 1)))
		add_child(root)
		var stone := _material("rock")
		var wall := _material("wall")
		var wall_top := _material("wall_top")
		var wood := _material("bench")
		var grass := _material("grass")
		var kind := String(site.get("kind", ""))
		match kind:
			"discovery":
				# A low stone cairn with a faint rune mark, easy to pass by.
				_add_cylinder(root, Vector3(0.0, 0.09, 0.0), 0.5, 0.18, grass, "MagicMarkBase")
				_add_cylinder(root, Vector3(0.0, 0.34, 0.0), 0.26, 0.5, stone, "MagicMarkStone")
				_add_box(root, Vector3(0.24, 0.27, 0.06), Vector3(0.34, 0.32, 0.28), stone, "MagicMarkStone2")
				_add_box(root, Vector3(-0.2, 0.22, -0.14), Vector3(0.28, 0.22, 0.22), stone, "MagicMarkStone3")
				_add_cylinder(
					root,
					Vector3(0.0, 0.62, 0.0),
					0.12,
					0.04,
					_fire_colour_material(Color(0.52, 0.42, 0.95, 1.0), 1.2),
					"MagicMarkRune"
				)
			"teacher":
				# A waiting figure with a staff under the trees; no sign, no shop.
				_add_box(root, Vector3(0.0, 0.04, 0.0), Vector3(1.0, 0.08, 1.0), grass, "MagicTeacherGround")
				_add_cylinder(root, Vector3(0.0, 0.54, 0.0), 0.23, 0.95, wall, "MagicTeacherCloak")
				_add_cylinder(root, Vector3(0.0, 1.12, 0.0), 0.15, 0.25, wall_top, "MagicTeacherHead")
				_add_box(root, Vector3(0.42, 0.72, 0.0), Vector3(0.06, 1.42, 0.06), wood, "MagicTeacherStaff")
				_add_box(root, Vector3(0.0, 1.28, 0.0), Vector3(0.72, 0.1, 0.36), wall_top, "MagicTeacherHood")
				_add_box(
					root,
					Vector3(0.42, 1.44, 0.0),
					Vector3(0.14, 0.14, 0.14),
					_fire_colour_material(Color(0.72, 0.86, 0.55, 1.0), 1.0),
					"MagicTeacherStaffTip"
				)
			_:
				# An old text on a stone lectern under the wild sky.
				_add_cylinder(root, Vector3(0.0, 0.07, 0.0), 0.48, 0.14, stone, "MagicTextBase")
				_add_box(root, Vector3(0.0, 0.44, 0.0), Vector3(0.18, 0.74, 0.18), stone, "MagicTextStand")
				_add_box(root, Vector3(0.0, 0.84, 0.0), Vector3(0.72, 0.1, 0.5), stone, "MagicTextDesk")
				_add_box(
					root,
					Vector3(0.0, 0.94, 0.0),
					Vector3(0.56, 0.06, 0.4),
					_fire_colour_material(Color(0.94, 0.77, 0.4, 1.0), 1.1),
					"MagicTextPages"
				)
				_add_box(root, Vector3(0.0, 1.08, -0.16), Vector3(0.56, 0.26, 0.05), wood, "MagicTextCover")
		var label := Label3D.new()
		label.name = "MagicSiteLabel"
		label.text = String(site.get("name", ""))
		label.position = Vector3(0.0, 2.05, 0.0)
		label.font_size = 26
		label.pixel_size = 0.01
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.outline_size = 8
		label.outline_modulate = Color(0.08, 0.09, 0.12, 0.85)
		label.modulate = Color(0.82, 0.8, 0.95, 0.9)
		root.add_child(label)
		magic_site_nodes[site_id] = root


func _fire_material(colour_name: String, energy: float) -> StandardMaterial3D:
	return _fire_colour_material(palette.color(colour_name), energy)


func _fire_colour_material(colour: Color, energy: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.roughness = 0.8
	material.emission_enabled = true
	material.emission = colour
	material.emission_energy_multiplier = energy
	return material


func _build_prop_lights() -> void:
	for tile: Vector2i in map.tiles_of("lamp"):
		var light := OmniLight3D.new()
		light.name = "LampLight_%d_%d" % [tile.x, tile.y]
		light.light_color = palette.color("lamp_light")
		light.omni_range = 8.5
		light.omni_attenuation = 1.2
		light.shadow_enabled = false
		light.light_energy = 0.0
		light.position = _tile_center(tile.x, tile.y) + Vector3(0.0, 2.55, 0.0)
		add_child(light)
		lamp_lights.append(light)


func _collision_height(tile: String) -> float:
	if BUILDING_TILES.has(tile):
		return float(map.tile_heights.get("wall", 2)) * TILE_SIZE_METRES
	match tile:
		"water":
			return 0.4
		"fence":
			return 0.95
		"car":
			return 1.1
		"lamp":
			return 2.4
		"tree":
			return 0.9
		"bench":
			return 0.7
		"bin":
			return 0.8
		"sign":
			return 1.5
	return 1.0


## Joins neighbouring blocked tiles of one row with the same height into one
## box, so walls and buildings keep solid collision with few shape nodes.
func _build_collision() -> void:
	collision = StaticBody3D.new()
	collision.name = "TownCollision"
	add_child(collision)
	for y in map.height:
		var x := 0
		while x < map.width:
			var tile: String = map.tile_at(x, y)
			if MapLoader.WALKABLE.has(tile):
				x += 1
				continue
			var height := _collision_height(tile)
			var start := x
			while x < map.width:
				var next_tile: String = map.tile_at(x, y)
				if MapLoader.WALKABLE.has(next_tile) or _collision_height(next_tile) != height:
					break
				x += 1
			var count := x - start
			var shape_node := CollisionShape3D.new()
			shape_node.name = "Strip_%d_%d" % [start, y]
			var box := BoxShape3D.new()
			box.size = Vector3(float(count) * TILE_SIZE_METRES, height, TILE_SIZE_METRES)
			shape_node.shape = box
			shape_node.position = Vector3(
				(float(start) + float(count) * 0.5 - float(TILE_GRID_X) * 0.5) * TILE_SIZE_METRES,
				height * 0.5,
				(float(y) + 0.5 - float(TILE_GRID_Y) * 0.5) * TILE_SIZE_METRES
			)
			collision.add_child(shape_node)


## Applies one look to the town lamps and lit windows. Day keeps lamps off and
## windows faint; dusk and night turn on warm lamp pools and bright windows.
func apply_look(look: String) -> void:
	var key := look if LOOKS.has(look) else "day"
	var data: Dictionary = LOOKS[key]
	var lamp_energy := float(data["lamp_energy"])
	for light: OmniLight3D in lamp_lights:
		light.light_energy = lamp_energy
		light.visible = lamp_energy > 0.0
	var window_energy := float(data["window_energy"])
	for colour_name: String in _emissive_materials:
		var material: StandardMaterial3D = _emissive_materials[colour_name]
		material.emission_energy_multiplier = window_energy
