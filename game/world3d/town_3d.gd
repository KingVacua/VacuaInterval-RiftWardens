extends Node3D
## Builds the 3D town from the same text map the 2D town view reads.
##
## Every tile, building block, prop and the square marker come from
## res://world/maps/town.txt and res://world/palette.json. Nothing is placed
## by hand, so the 2D map and the 3D world cannot drift apart.
##
## Art slots: if a model file named after a kind (building, lamp, car, bench,
## bin, fence, sign, tree, square) is in the models folder, that model is used
## for every object of that kind. Otherwise a plain shape is built. The 3D
## world logs one PLACEHOLDER 3D line per missing kind.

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
const LOOKS := {
	"day": {"lamp_energy": 0.0, "window_energy": 0.12},
	"dusk": {"lamp_energy": 1.6, "window_energy": 1.5},
	"night": {"lamp_energy": 2.8, "window_energy": 2.8},
}

var palette
var map
var model_dir := ""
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


## Builds the whole town from the map file and the models folder. Returns the
## map load result.
func build(map_path: String, models_dir: String) -> bool:
	model_dir = models_dir
	palette = Palette.new()
	palette.load_file()
	map = MapLoader.new()
	var ok: bool = map.load_file(map_path)
	shape_root = Node3D.new()
	shape_root.name = "Shapes"
	add_child(shape_root)
	_find_slots()
	_build_tiles()
	_build_buildings()
	_build_props()
	_build_square()
	_build_prop_lights()
	_build_collision()
	return ok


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


## Ground tiles are batched into one MultiMesh per colour, so the town keeps
## the whole map layout without hundreds of mesh nodes in headless checks.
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
			if not groups.has(tile):
				groups[tile] = []
			groups[tile].append(_tile_center(x, y) + Vector3(0.0, 0.02, 0.0))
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
