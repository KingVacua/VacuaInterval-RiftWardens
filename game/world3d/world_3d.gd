extends Node3D
## The 3D world of Unacceptable Online.
##
## The scene has a ground plane with collision, a sun light, a world
## environment, a third-person Camera3D and a 3D player body. The player moves
## with the existing controls map actions, so keyboard and controller bindings
## and rebinding in Options work the same as in the rest of the game.
##
## Solo play and connected play use this same scene. In solo play the player
## moves on the ground. In connected play the server owns every position:
## apply_server_view() puts the local player at the server tile and puts the
## other online players on the ground as 3D bodies.
##
## Third-person camera: the camera sits behind the player at the Options
## Camera distance (6 to 20 metres, default 12) and follows the player. The
## player changes the distance in play with the Camera zoom in and Camera zoom
## out actions (default: ] and [ keys, mouse wheel, controller right stick
## left and right) or in Options under Graphics.
##
## 3D art drops into res://art3d/models/ and res://art3d/textures/. See
## game/art3d/README.md. No art file is needed for the world to run: when the
## art folders are empty or missing, the simple placeholder body and ground
## stay in use and one clear placeholder line is logged.

signal camera_distance_changed(distance: float)

const DropIn := preload("res://art3d/drop_in.gd")
const Town3D := preload("res://world3d/town_3d.gd")
const ControlsScript := preload("res://controls/controls.gd")
const GameSettings := preload("res://controls/game_settings.gd")
const CameraRig := preload("res://world/camera_rig.gd")

const TOWN_MAP_PATH := "res://world/maps/town.txt"
## Model file stems that fill a named town art slot instead of loading as a
## free drop-in model under the Models node.
const RESERVED_SLOT_STEMS := ["building", "lamp", "car", "bench", "bin", "fence", "sign", "tree", "square"]
const TOWN_PROP_KINDS := ["lamp", "car", "bench", "bin", "fence", "sign", "tree"]
## The look presets. Day is the bright default; dusk and night add dark blue
## ambient light, warm lamp pools and long low sun shadows.
const LOOKS := {
	"day": {
		"sun_rotation": Vector3(-38.0, -52.0, 0.0),
		"sun_color": Color(1.0, 0.83, 0.62, 1),
		"sun_energy": 1.1,
		"ambient_color": Color(0.56, 0.64, 0.78, 1),
		"ambient_energy": 0.28,
		"fog_color": Color(0.72, 0.64, 0.54, 1),
		"fog_density": 0.006,
		"sky_top": Color(0.11, 0.27, 0.52, 1),
		"sky_horizon": Color(0.8, 0.62, 0.44, 1),
		"ground_bottom": Color(0.15, 0.16, 0.13, 1),
		"ground_horizon": Color(0.71, 0.6, 0.48, 1),
	},
	"dusk": {
		"sun_rotation": Vector3(-14.0, -60.0, 0.0),
		"sun_color": Color(1.0, 0.55, 0.32, 1),
		"sun_energy": 0.55,
		"ambient_color": Color(0.34, 0.33, 0.52, 1),
		"ambient_energy": 0.36,
		"fog_color": Color(0.44, 0.34, 0.42, 1),
		"fog_density": 0.009,
		"sky_top": Color(0.16, 0.2, 0.4, 1),
		"sky_horizon": Color(0.75, 0.46, 0.34, 1),
		"ground_bottom": Color(0.09, 0.1, 0.14, 1),
		"ground_horizon": Color(0.42, 0.3, 0.3, 1),
	},
	"night": {
		"sun_rotation": Vector3(-24.0, -68.0, 0.0),
		"sun_color": Color(0.55, 0.66, 1.0, 1),
		"sun_energy": 0.32,
		"ambient_color": Color(0.12, 0.17, 0.36, 1),
		"ambient_energy": 0.4,
		"fog_color": Color(0.09, 0.12, 0.24, 1),
		"fog_density": 0.012,
		"sky_top": Color(0.03, 0.06, 0.16, 1),
		"sky_horizon": Color(0.1, 0.15, 0.32, 1),
		"ground_bottom": Color(0.03, 0.04, 0.08, 1),
		"ground_horizon": Color(0.07, 0.1, 0.2, 1),
	},
}

const MOVE_SPEED := 5.0
const TURN_SPEED := 12.0
const GRAVITY := 9.8
const CAMERA_PITCH_DEGREES := 25.0
const CAMERA_LOOK_HEIGHT := 1.2
const CAMERA_FOV_DEGREES := 75.0
## The sun comes from the side and low, so shadows are long and the ground has
## a light side and a dark side.
const SUN_ROTATION_DEGREES := Vector3(-38.0, -52.0, 0.0)
const ZOOM_STEP := 1.0
## The ground is a 60 by 60 metre plane centred at the origin.
const GROUND_SIZE_METRES := 60.0
## The server maps are at most 40 by 30 tiles. One tile is 1.5 metres, so the
## full town grid fits on the 60 by 60 metre ground centred at the origin.
const TILE_SIZE_METRES := 1.5
const TILE_GRID_X := 40
const TILE_GRID_Y := 30
## The player body is a 2 metre capsule, so its centre stands 1 metre up.
const PLAYER_STAND_HEIGHT := 1.0
const PLACEHOLDER_LINE := (
	"PLACEHOLDER 3D: using placeholder body and ground meshes; "
	+ "3D art is empty or missing in res://art3d/models and res://art3d/textures."
)

## Empty uses the normal save files. Tests set temporary ones.
@export var controls_path := ""
@export var settings_path := ""
## Where 3D models and textures drop in. Tests point these at fixtures.
var model_dir := DropIn.MODEL_DIR
var texture_dir := DropIn.TEXTURE_DIR
## True when the server owns the player position (connected play).
var server_controlled := false
## The local player name from the server view.
var server_name := ""

## The controls manager and settings manager for this world.
var controls
var settings
## The clamped third-person camera distance in metres.
var camera_distance := CameraRig.DISTANCE_DEFAULT
## The drop-in model file paths loaded into the Models node.
var loaded_models: Array = []
## True when the simple placeholder body or ground is in use.
var placeholder_used := false
## The one clear placeholder line this world logs, or empty.
var placeholder_line := ""
## How many placeholder lines this world logged.
var placeholder_logs := 0
## Other online players as 3D bodies, keyed by character name.
var remote_players := {}
## The town layout built from the map data, and its one-line-per-kind
## placeholder messages when a slot uses a plain shape.
var town: Node3D = null
var town_placeholder_lines: Array = []
var _town_placeholder_kinds: Dictionary = {}
var _placeholder_logged := false
var _velocity := Vector3.ZERO

@onready var ground: StaticBody3D = $Ground
@onready var ground_mesh: MeshInstance3D = $Ground/Mesh
@onready var horizon_mesh: MeshInstance3D = $Horizon
@onready var sun: DirectionalLight3D = $Sun
@onready var camera: Camera3D = $Camera
@onready var player: CharacterBody3D = $Player
@onready var player_body: MeshInstance3D = $Player/Body
@onready var models: Node3D = $Models
@onready var town_holder: Node3D = $Town
@onready var other_players: Node3D = $OtherPlayers


func _ready() -> void:
	if controls == null:
		controls = ControlsScript.new(controls_path)
	if settings == null:
		settings = GameSettings.new(
			GameSettings.SAVE_PATH if settings_path.is_empty() else settings_path
		)
	settings.changed.connect(_on_settings_changed)
	if sun != null:
		sun.rotation_degrees = SUN_ROTATION_DEGREES
	if camera != null:
		camera.fov = CAMERA_FOV_DEGREES
	_update_player_label()
	reload_drop_ins()
	_apply_settings()
	_place_camera()


func _on_settings_changed(_id: Variant = null, _value: Variant = null) -> void:
	_apply_settings()


func _apply_settings() -> void:
	if settings == null:
		return
	camera_distance = CameraRig.clamp_distance(settings.get_value("camera_distance"))
	var shadows := String(settings.get_value("shadows"))
	if sun != null:
		sun.shadow_enabled = shadows != "off"
	_apply_look()
	_place_camera()


## Applies the town look from the Town lighting setting to the sun, sky,
## ambient light, fog, lamps and lit windows.
func _apply_look() -> void:
	var look := "day"
	if settings != null:
		look = String(settings.get_value("world_light"))
	if not LOOKS.has(look):
		look = "day"
	var data: Dictionary = LOOKS[look]
	if sun != null:
		sun.rotation_degrees = data["sun_rotation"]
		sun.light_color = data["sun_color"]
		sun.light_energy = float(data["sun_energy"])
	var environment_node := get_node_or_null("Environment") as WorldEnvironment
	if environment_node != null and environment_node.environment != null:
		var environment: Environment = environment_node.environment
		environment.ambient_light_color = data["ambient_color"]
		environment.ambient_light_energy = float(data["ambient_energy"])
		environment.fog_light_color = data["fog_color"]
		environment.fog_density = float(data["fog_density"])
		if environment.sky != null and environment.sky.sky_material is ProceduralSkyMaterial:
			var sky := environment.sky.sky_material as ProceduralSkyMaterial
			sky.sky_top_color = data["sky_top"]
			sky.sky_horizon_color = data["sky_horizon"]
			sky.ground_bottom_color = data["ground_bottom"]
			sky.ground_horizon_color = data["ground_horizon"]
	if town != null and is_instance_valid(town):
		town.apply_look(look)


func _process(_delta: float) -> void:
	_place_camera()


func _physics_process(delta: float) -> void:
	if player == null:
		return
	if server_controlled:
		_velocity = Vector3.ZERO
		player.velocity = Vector3.ZERO
		return
	var axis := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var direction := Vector3(axis.x, 0.0, axis.y)
	if direction.length() > 1.0:
		direction = direction.normalized()
	_velocity.x = direction.x * MOVE_SPEED
	_velocity.z = direction.z * MOVE_SPEED
	if player.is_on_floor():
		_velocity.y = 0.0
	else:
		_velocity.y -= GRAVITY * delta
	player.velocity = _velocity
	player.move_and_slide()
	if direction.length() > 0.01:
		var target := atan2(direction.x, direction.z)
		player.rotation.y = lerp_angle(
			player.rotation.y, target, minf(1.0, TURN_SPEED * delta)
		)


func _unhandled_input(event: InputEvent) -> void:
	if controls == null or not is_visible_in_tree():
		return
	controls.note_event(event)
	# The mouse wheel is a fixed convenience zoom in the 3D world.
	if event is InputEventMouseButton and event.pressed:
		var wheel := event as InputEventMouseButton
		if wheel.button_index == MOUSE_BUTTON_WHEEL_UP:
			set_camera_distance(camera_distance - ZOOM_STEP)
			get_viewport().set_input_as_handled()
			return
		if wheel.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			set_camera_distance(camera_distance + ZOOM_STEP)
			get_viewport().set_input_as_handled()
			return
	var action: String = controls.action_for_event(event, ["town"])
	if action == "camera_zoom_in":
		set_camera_distance(camera_distance - ZOOM_STEP)
		get_viewport().set_input_as_handled()
	elif action == "camera_zoom_out":
		set_camera_distance(camera_distance + ZOOM_STEP)
		get_viewport().set_input_as_handled()


## The world point for one server map tile. The tile grid is centred on the
## origin, one tile is 1.5 metres, and the player stands on the ground at y=0.
static func tile_to_world(tile: Vector2i) -> Vector3:
	var x := (float(tile.x) + 0.5 - float(TILE_GRID_X) * 0.5) * TILE_SIZE_METRES
	var z := (float(tile.y) + 0.5 - float(TILE_GRID_Y) * 0.5) * TILE_SIZE_METRES
	return Vector3(x, PLAYER_STAND_HEIGHT, z)


## The server tile under a world point on the ground plane.
static func world_to_tile(point: Vector3) -> Vector2i:
	var x := int(floor(point.x / TILE_SIZE_METRES + float(TILE_GRID_X) * 0.5))
	var y := int(floor(point.z / TILE_SIZE_METRES + float(TILE_GRID_Y) * 0.5))
	return Vector2i(x, y)


## Applies one server view to the connected 3D world. The local player stands
## at the server `you` tile, every other player in `players_at` becomes a 3D
## body at its server tile, and the third-person camera follows the local
## player. Missing or malformed fields change nothing.
func apply_server_view(view: Dictionary) -> void:
	if typeof(view) != TYPE_DICTIONARY:
		return
	server_controlled = true
	var name_value := String(view.get("name", ""))
	if not name_value.is_empty():
		server_name = name_value
	_update_player_label()
	var you_raw: Variant = view.get("you", null)
	if typeof(you_raw) == TYPE_DICTIONARY:
		var you: Dictionary = you_raw
		if you.has("x") and you.has("y"):
			_place_player_at_tile(Vector2i(int(you.get("x", 0)), int(you.get("y", 0))))
	_apply_other_players(view.get("players_at", null))
	_place_camera()


func _place_player_at_tile(tile: Vector2i) -> void:
	if player == null:
		return
	_velocity = Vector3.ZERO
	player.velocity = Vector3.ZERO
	player.global_position = tile_to_world(tile)


## Shows the local player's plain name label in connected play, the same way
## the other players carry a name label. Solo play keeps the label hidden.
func _update_player_label() -> void:
	if player == null:
		return
	var label := player.get_node_or_null("NameLabel") as Label3D
	if label == null:
		return
	label.text = server_name
	label.visible = server_controlled and not server_name.is_empty()


func _apply_other_players(raw: Variant) -> void:
	var wanted := {}
	if typeof(raw) == TYPE_ARRAY:
		for entry: Variant in raw:
			if typeof(entry) != TYPE_DICTIONARY:
				continue
			var data: Dictionary = entry
			var name := String(data.get("name", ""))
			if name.is_empty() or name == server_name:
				continue
			var tile := Vector2i(int(data.get("x", 0)), int(data.get("y", 0)))
			var body: Node3D = remote_players.get(name, null)
			if body == null or not is_instance_valid(body):
				body = _make_other_body(name)
				if other_players != null:
					other_players.add_child(body)
				else:
					add_child(body)
				remote_players[name] = body
			body.global_position = tile_to_world(tile)
			wanted[name] = true
	for name: Variant in remote_players.keys():
		if wanted.has(name):
			continue
		var body: Node3D = remote_players[name]
		remote_players.erase(name)
		if is_instance_valid(body):
			body.queue_free()


## A simple 3D body for another online player: capsule body, facing mark and
## a plain name label. It needs no art file.
func _make_other_body(name: String) -> Node3D:
	var root := Node3D.new()
	root.name = "Player_" + name.validate_node_name()
	var body := MeshInstance3D.new()
	body.name = "Body"
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.4
	capsule.height = 2.0
	body.mesh = capsule
	var material := StandardMaterial3D.new()
	material.albedo_color = _name_color(name)
	material.roughness = 0.6
	body.set_surface_override_material(0, material)
	root.add_child(body)
	var facing := MeshInstance3D.new()
	facing.name = "Facing"
	var box := BoxMesh.new()
	box.size = Vector3(0.25, 0.25, 0.25)
	facing.mesh = box
	var face_material := StandardMaterial3D.new()
	face_material.albedo_color = Color(0.95, 0.9, 0.75, 1)
	facing.set_surface_override_material(0, face_material)
	facing.position = Vector3(0.0, 0.35, 0.45)
	root.add_child(facing)
	var label := Label3D.new()
	label.name = "NameLabel"
	label.text = name
	label.position = Vector3(0.0, 1.45, 0.0)
	label.font_size = 48
	label.pixel_size = 0.01
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.outline_size = 8
	label.outline_modulate = Color(0.08, 0.09, 0.12, 0.9)
	root.add_child(label)
	return root


func _name_color(name: String) -> Color:
	var palette := [
		Color(0.25, 0.55, 0.85, 1),
		Color(0.3, 0.72, 0.42, 1),
		Color(0.78, 0.45, 0.8, 1),
		Color(0.9, 0.68, 0.25, 1),
	]
	var total := 0
	for i in name.length():
		total += name.unicode_at(i)
	return palette[total % palette.size()]


## Sets the third-person camera distance in metres, clamped to the setting
## range, saves it to the options file and reports the change.
func set_camera_distance(value: float) -> float:
	camera_distance = CameraRig.clamp_distance(value)
	_place_camera()
	if settings != null:
		settings.set_value("camera_distance", camera_distance)
	camera_distance_changed.emit(camera_distance)
	return camera_distance


## The distance from the camera to the point it looks at.
func camera_offset_distance() -> float:
	if camera == null or player == null:
		return 0.0
	var target := player.global_position + Vector3(0.0, CAMERA_LOOK_HEIGHT, 0.0)
	return camera.global_position.distance_to(target)


func _place_camera() -> void:
	if camera == null or player == null:
		return
	var distance := CameraRig.clamp_distance(camera_distance)
	var pitch := deg_to_rad(CAMERA_PITCH_DEGREES)
	var horizontal := distance * cos(pitch)
	var height := distance * sin(pitch) + CAMERA_LOOK_HEIGHT
	var target := player.global_position + Vector3(0.0, CAMERA_LOOK_HEIGHT, 0.0)
	camera.global_position = player.global_position + Vector3(0.0, height, horizontal)
	camera.look_at(target, Vector3.UP)


## Clears and reloads every 3D model and texture from the drop-in folders.
## Called at start and by tests with their own folders. When the art folders
## are empty or missing, the placeholder body and ground stay in use and one
## clear line is logged.
func reload_drop_ins() -> void:
	loaded_models = []
	if models != null:
		for child: Node in models.get_children():
			models.remove_child(child)
			child.queue_free()
	for path: String in DropIn.model_files(model_dir):
		if RESERVED_SLOT_STEMS.has(path.get_file().get_basename()):
			continue
		var node: Node = DropIn.load_model(path)
		if node == null:
			continue
		models.add_child(node)
		loaded_models.append(path)
	_rebuild_town()
	var ground_texture := DropIn.find_texture(texture_dir, "ground")
	if ground_texture != null and ground_mesh != null:
		_apply_texture(ground_mesh, ground_texture)
		if horizon_mesh != null:
			_apply_texture(horizon_mesh, ground_texture)
	var player_texture := DropIn.find_texture(texture_dir, "player")
	if player_texture != null and player_body != null:
		_apply_texture(player_body, player_texture)
	placeholder_used = (
		loaded_models.is_empty() or ground_texture == null or player_texture == null
	)
	if placeholder_used:
		_ensure_placeholder_meshes()
		placeholder_line = PLACEHOLDER_LINE
		if not _placeholder_logged:
			_placeholder_logged = true
			placeholder_logs += 1
			print(placeholder_line)


## Builds the 3D town layout from the town map data into the Town node. A
## model file named after a kind fills that slot; otherwise the town builder
## uses a plain shape and this world prints one placeholder line per kind.
func _rebuild_town() -> void:
	if town_holder == null:
		return
	for child: Node in town_holder.get_children():
		town_holder.remove_child(child)
		child.queue_free()
	town = Town3D.new()
	town.name = "TownLayout"
	town_holder.add_child(town)
	town.build(TOWN_MAP_PATH, model_dir)
	if settings != null:
		town.apply_look(String(settings.get_value("world_light")))
	for raw_kind: Variant in town.placeholder_kinds:
		var kind := String(raw_kind)
		if _town_placeholder_kinds.has(kind):
			continue
		_town_placeholder_kinds[kind] = true
		var line := (
			"PLACEHOLDER 3D: using plain shape for town "
			+ kind
			+ "; no "
			+ kind
			+ " model in "
			+ model_dir
			+ "."
		)
		town_placeholder_lines.append(line)
		print(line)


## The number of buildings the 3D town built from the map data.
func town_building_count() -> int:
	if town == null or not is_instance_valid(town):
		return 0
	return town.buildings.size()


## How many props of one kind the 3D town built from the map data.
func town_prop_count(kind: String) -> int:
	if town == null or not is_instance_valid(town):
		return 0
	return int(town.prop_counts.get(kind, 0))


## Keeps the simple body and ground meshes in place when the scene is opened
## without any 3D art files.
func _ensure_placeholder_meshes() -> void:
	if ground_mesh != null and ground_mesh.mesh == null:
		var plane := PlaneMesh.new()
		plane.size = Vector2(GROUND_SIZE_METRES, GROUND_SIZE_METRES)
		ground_mesh.mesh = plane
	if player_body != null and player_body.mesh == null:
		var capsule := CapsuleMesh.new()
		capsule.radius = 0.4
		capsule.height = 2.0
		player_body.mesh = capsule
	if player != null and player.get_node_or_null("Collision") == null:
		var shape := CollisionShape3D.new()
		shape.name = "Collision"
		var capsule_shape := CapsuleShape3D.new()
		capsule_shape.radius = 0.4
		capsule_shape.height = 2.0
		shape.shape = capsule_shape
		player.add_child(shape)


func _apply_texture(mesh: MeshInstance3D, texture: Texture2D) -> void:
	var material: Material = mesh.get_active_material(0)
	var standard: StandardMaterial3D
	if material is StandardMaterial3D:
		standard = (material as StandardMaterial3D).duplicate() as StandardMaterial3D
	else:
		standard = StandardMaterial3D.new()
	standard.albedo_texture = texture
	mesh.set_surface_override_material(0, standard)
