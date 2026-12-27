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
const SettingsScreenScene := preload("res://controls/settings_screen.tscn")
const CameraRig := preload("res://world/camera_rig.gd")

const TOWN_MAP_PATH := "res://world/maps/town.txt"
const AREAS_PATH := "res://world/areas.json"
const INTERIOR_MAP := "interior"
const INTERIOR_MAP_PATH := "res://world/interior.txt"
## The same x-plus-y reach the server uses for world interactive objects.
const INTERACTIVE_REACH := 4
const TOWN_GROUND_COLOUR := Color(0.23, 0.32, 0.18, 1.0)
const PROMPT_FONT_SIZE := 30
## The last pets view from the server: pet house, pets and their plain words.
var pet_view: Dictionary = {}
var pet_nodes: Node3D = null
## The server magic view for the hidden ways, rank gates and active effects.
var magic_view: Dictionary = {}
## Node holding the drawn shapes for active magic effects on this map.
var magic_nodes: Node3D = null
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
## The in-world Settings screen and its manual panel. Both are client-only.
var settings_screen
var ui_layer: CanvasLayer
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
var current_map := "town"
## The town actions the server sent for the current map, and the reach.
var town_actions: Array = []
var town_action_radius := 0
## The near interactive objects from the server view for the current map.
var near_interactives: Array = []
## The server weapon view for the current player, including the forge tile.
var weapon_view: Dictionary = {}
## Area id -> map file path read from areas.json.
var _area_map_paths: Dictionary = {}
## The training targets the server sent for the current map, and their reach.
var training_targets: Array = []
var training_radius := 0
var training_root: Node3D = null
var training_combat_log: Array = []
var combat_log_layer: CanvasLayer = null
var combat_log_label: Label = null
## The action in reach right now, or {} when the prompt is hidden.
var active_action: Dictionary = {}
var prompt_layer: CanvasLayer = null
var prompt_label: Label = null
## True while a panel covers the world; the prompt stays hidden until it closes.
var prompt_suppressed := false
var town_actors: Node3D = null
var _server_tile := Vector2i(-1, -1)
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
	_setup_prompt()
	_setup_combat_log()
	_update_player_label()
	reload_drop_ins()
	_apply_settings()
	_place_camera()


## Builds the Settings screen and manual only when a player opens them, so
## headless server worlds and link-only test clients do not pay for UI nodes.
func _ensure_settings_ui() -> void:
	if settings_screen != null:
		return
	ui_layer = CanvasLayer.new()
	ui_layer.name = "SettingsUI"
	ui_layer.layer = 5
	add_child(ui_layer)
	settings_screen = SettingsScreenScene.instantiate()
	settings_screen.name = "SettingsScreen"
	ui_layer.add_child(settings_screen)
	settings_screen.setup(controls, settings)


func open_settings(tab_name := "Controls") -> void:
	_ensure_settings_ui()
	settings_screen.open(tab_name)


func open_manual() -> void:
	_ensure_settings_ui()
	settings_screen.open_manual()


func manual_panel():
	return settings_screen.manual_panel() if settings_screen != null else null


func settings_open() -> bool:
	return settings_screen != null and settings_screen.is_open()


func manual_open() -> bool:
	return manual_panel() != null and manual_panel().is_open()


func _on_settings_changed(_id: Variant = null, _value: Variant = null) -> void:
	_apply_settings()


func _apply_settings() -> void:
	if settings == null:
		return
	camera_distance = CameraRig.clamp_distance(settings.get_value("camera_distance"))
	var shadows := String(settings.get_value("shadows"))
	if sun != null:
		sun.shadow_enabled = shadows != "off"
	if camera != null:
		camera.far = GameSettings.render_far_distance(settings.get_value("render_distance"))
	if is_inside_tree():
		var viewport := get_viewport()
		if viewport != null:
			viewport.msaa_3d = GameSettings.msaa_mode(settings.get_value("anti_aliasing"))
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
	_update_prompt()


## Builds the on-screen interaction prompt once. The keyboard or controller
## key label comes from the controls bindings, so rebinding updates it.
func _setup_prompt() -> void:
	prompt_layer = CanvasLayer.new()
	prompt_layer.name = "PromptLayer"
	add_child(prompt_layer)
	prompt_label = Label.new()
	prompt_label.name = "PromptLabel"
	prompt_label.visible = false
	prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	prompt_label.anchor_left = 0.5
	prompt_label.anchor_right = 0.5
	prompt_label.anchor_top = 1.0
	prompt_label.anchor_bottom = 1.0
	prompt_label.offset_left = -460.0
	prompt_label.offset_right = 460.0
	prompt_label.offset_top = -150.0
	prompt_label.offset_bottom = -86.0
	prompt_label.add_theme_font_size_override("font_size", PROMPT_FONT_SIZE)
	prompt_label.add_theme_color_override("font_color", Color(1.0, 0.96, 0.82, 1.0))
	prompt_label.add_theme_color_override("font_outline_color", Color(0.05, 0.06, 0.09, 0.96))
	prompt_label.add_theme_constant_override("outline_size", 12)
	prompt_layer.add_child(prompt_label)


## Builds the on-screen combat log panel once. It shows the recent training
## lines the server sent, including misses and heavy strikes.
func _setup_combat_log() -> void:
	combat_log_layer = CanvasLayer.new()
	combat_log_layer.name = "CombatLogLayer"
	add_child(combat_log_layer)
	var panel := PanelContainer.new()
	panel.name = "CombatLogPanel"
	panel.anchor_left = 0.0
	panel.anchor_top = 0.0
	panel.anchor_right = 0.0
	panel.anchor_bottom = 0.0
	panel.offset_left = 18.0
	panel.offset_top = 18.0
	panel.offset_right = 560.0
	panel.offset_bottom = 190.0
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.04, 0.05, 0.07, 0.72)
	style.border_color = Color(0.75, 0.62, 0.36, 0.9)
	style.set_border_width_all(2)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(10)
	panel.add_theme_stylebox_override("panel", style)
	combat_log_label = Label.new()
	combat_log_label.name = "CombatLogLabel"
	combat_log_label.text = ""
	combat_log_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	combat_log_label.add_theme_font_size_override("font_size", 15)
	combat_log_label.add_theme_color_override("font_color", Color(1.0, 0.96, 0.82, 1.0))
	panel.add_child(combat_log_label)
	combat_log_layer.add_child(panel)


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
	if settings_open() or manual_open():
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
	elif action == "options":
		open_settings()
		get_viewport().set_input_as_handled()
	elif action == "manual":
		open_manual()
		get_viewport().set_input_as_handled()
	_update_prompt()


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
	var raw_weapons: Variant = view.get("weapons", null)
	weapon_view = raw_weapons if typeof(raw_weapons) == TYPE_DICTIONARY else {}
	var raw_pets: Variant = view.get("pets", null)
	pet_view = raw_pets if typeof(raw_pets) == TYPE_DICTIONARY else {}
	var raw_magic: Variant = view.get("magic", null)
	magic_view = raw_magic if typeof(raw_magic) == TYPE_DICTIONARY else {}
	var map_value := String(view.get("map", ""))
	if not map_value.is_empty() and map_value != current_map and _is_known_map(map_value):
		current_map = map_value
		_apply_town_actions(view.get("town_actions", null), int(view.get("town_action_radius", 0)))
		_rebuild_town()
		_apply_training(view)
		_apply_look()
		_apply_interactives(view)
		_update_prompt()
	else:
		_apply_town_actions(view.get("town_actions", null), int(view.get("town_action_radius", 0)))
		_apply_training(view)
		_apply_interactives(view)
	var name_value := String(view.get("name", ""))
	if not name_value.is_empty():
		server_name = name_value
	_update_player_label()
	var you_raw: Variant = view.get("you", null)
	if typeof(you_raw) == TYPE_DICTIONARY:
		var you: Dictionary = you_raw
		if you.has("x") and you.has("y"):
			var tile := Vector2i(int(you.get("x", 0)), int(you.get("y", 0)))
			_server_tile = tile
			_place_player_at_tile(tile)
	_apply_other_players(view.get("players_at", null))
	_rebuild_pets()
	_rebuild_magic()
	_update_prompt()
	_place_camera()


## Takes the server action list and reach for the current map. No action is
## invented here: an empty or malformed list hides the prompt.
func _apply_town_actions(raw: Variant, reach: int) -> void:
	town_actions = []
	town_action_radius = maxi(0, reach)
	if typeof(raw) == TYPE_ARRAY:
		for entry: Variant in raw:
			if typeof(entry) != TYPE_DICTIONARY:
				continue
			var data: Dictionary = entry
			var kind := String(data.get("kind", ""))
			if kind.is_empty():
				continue
			town_actions.append(
				{
					"id": String(data.get("id", "")),
					"kind": kind,
					"name": String(data.get("name", "")),
					"x": int(data.get("x", -1)),
					"y": int(data.get("y", -1)),
				}
			)
	active_action = {}
	if town_holder != null and town != null:
		_rebuild_actors()
	_update_prompt()


## Takes the near interactive objects and the discovery rows from the server
## view. Gate and lever open states and landmark rune glow follow the server
## data; no state is invented here.
func _apply_interactives(view: Dictionary) -> void:
	near_interactives = []
	var raw_near: Variant = view.get("interactives", null)
	if typeof(raw_near) == TYPE_ARRAY:
		for raw_entry: Variant in raw_near:
			if typeof(raw_entry) != TYPE_DICTIONARY:
				continue
			var data: Dictionary = raw_entry
			var entry_id := String(data.get("id", ""))
			if entry_id.is_empty():
				continue
			var kind := String(data.get("kind", ""))
			var state := String(data.get("state", ""))
			near_interactives.append(
				{
					"id": entry_id,
					"kind": kind,
					"x": int(data.get("x", -1)),
					"y": int(data.get("y", -1)),
					"label": String(data.get("label", "")),
					"state": state,
					"description": String(data.get("description", "")),
				}
			)
			if town != null and is_instance_valid(town) and kind in ["gate", "lever", "door"]:
				town.set_interactive_state(entry_id, state == "open")
	var found_ids: Dictionary = {}
	var raw_facts: Variant = view.get("discoveries", null)
	if typeof(raw_facts) == TYPE_DICTIONARY:
		var raw_rows: Variant = (raw_facts as Dictionary).get("rows", null)
		if typeof(raw_rows) == TYPE_ARRAY:
			for raw_row: Variant in raw_rows:
				if typeof(raw_row) != TYPE_DICTIONARY:
					continue
				var row: Dictionary = raw_row
				if bool(row.get("seen", false)):
					found_ids[String(row.get("kind", ""))] = true
	if town != null and is_instance_valid(town):
		town.apply_discoveries(found_ids)


## Reads the area map paths from areas.json once, so any server area map can
## be drawn in 3D without a hardcoded map list.
func _load_area_map_paths() -> void:
	if not _area_map_paths.is_empty():
		return
	_area_map_paths[INTERIOR_MAP] = INTERIOR_MAP_PATH
	if not FileAccess.file_exists(AREAS_PATH):
		return
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(AREAS_PATH)) != OK:
		return
	if typeof(json.data) != TYPE_DICTIONARY:
		return
	var raw_areas: Variant = (json.data as Dictionary).get("areas", null)
	if typeof(raw_areas) != TYPE_ARRAY:
		return
	for raw_area: Variant in raw_areas:
		if typeof(raw_area) != TYPE_DICTIONARY:
			continue
		var area: Dictionary = raw_area
		var area_id := String(area.get("id", ""))
		var file_path := String(area.get("file", ""))
		if not area_id.is_empty() and not file_path.is_empty():
			_area_map_paths[area_id] = file_path


func _map_path_for(map_id: String) -> String:
	_load_area_map_paths()
	return String(_area_map_paths.get(map_id, ""))


func _is_known_map(map_id: String) -> bool:
	return not _map_path_for(map_id).is_empty()


## Takes the server training targets, reach and combat log for the current
## map. No target is invented here: an empty or malformed list hides them.
func _apply_training(view: Dictionary) -> void:
	training_targets = []
	training_radius = maxi(0, int(view.get("training_radius", 0)))
	var raw_targets: Variant = view.get("training_targets", null)
	if typeof(raw_targets) != TYPE_ARRAY:
		var training_raw: Variant = view.get("training", null)
		if typeof(training_raw) == TYPE_DICTIONARY:
			raw_targets = (training_raw as Dictionary).get("targets", null)
	if typeof(raw_targets) == TYPE_ARRAY:
		for entry: Variant in raw_targets:
			if typeof(entry) != TYPE_DICTIONARY:
				continue
			var data: Dictionary = entry
			var target_id := String(data.get("id", ""))
			if target_id.is_empty():
				continue
			training_targets.append(
				{
					"id": target_id,
					"kind": String(data.get("kind", "dummy")),
					"name": String(data.get("name", target_id)),
					"x": int(data.get("x", -1)),
					"y": int(data.get("y", -1)),
					"health": int(data.get("health", 0)),
					"health_max": int(data.get("health_max", 1)),
					"active": bool(data.get("active", int(data.get("health", 0)) > 0)),
					"reset_in": int(data.get("reset_in", 0)),
					"reset_seconds": int(data.get("reset_seconds", 0)),
				}
			)
	active_action = {}
	_apply_combat_log(view)
	if training_root != null and is_instance_valid(training_root):
		training_root.queue_free()
	training_root = null
	if town_holder != null and town != null:
		_rebuild_training_actors()
	_update_prompt()


func _apply_combat_log(view: Dictionary) -> void:
	training_combat_log = []
	var raw_log: Variant = view.get("combat_log", null)
	if typeof(raw_log) != TYPE_ARRAY:
		var training_raw: Variant = view.get("training", null)
		if typeof(training_raw) == TYPE_DICTIONARY:
			raw_log = (training_raw as Dictionary).get("combat_log", null)
	if typeof(raw_log) == TYPE_ARRAY:
		for line: Variant in raw_log:
			if typeof(line) == TYPE_STRING and not String(line).is_empty():
				training_combat_log.append(String(line))
			elif typeof(line) == TYPE_DICTIONARY and String((line as Dictionary).get("text", "")) != "":
				training_combat_log.append(String((line as Dictionary).get("text", "")))
	if combat_log_label != null:
		combat_log_label.text = "\n".join(PackedStringArray(training_combat_log))
		if combat_log_layer != null:
			combat_log_layer.visible = not training_combat_log.is_empty()


## Rebuilds the simple 3D practice targets and their name-plus-health labels.
func _rebuild_training_actors() -> void:
	training_root = Node3D.new()
	training_root.name = "TrainingTargets"
	if town_holder != null:
		town_holder.add_child(training_root)
	else:
		add_child(training_root)
	for raw: Variant in training_targets:
		var entry: Dictionary = raw
		var actor := _make_training_target(entry)
		var tile := Vector2i(int(entry.get("x", -1)), int(entry.get("y", -1)))
		if tile.x >= 0 and tile.y >= 0:
			actor.position = tile_to_world(tile) - Vector3(0.0, PLAYER_STAND_HEIGHT, 0.0)
		training_root.add_child(actor)


## A straw dummy or sparring post placeholder shape with a plain label that
## names it and shows its server health.
func _make_training_target(entry: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = "Target_" + String(entry.get("id", "")).validate_node_name()
	var kind := String(entry.get("kind", "dummy"))
	var body := MeshInstance3D.new()
	body.name = "Body"
	var material := StandardMaterial3D.new()
	material.roughness = 0.85
	if kind == "post":
		var post := CylinderMesh.new()
		post.top_radius = 0.16
		post.bottom_radius = 0.2
		post.height = 2.1
		body.mesh = post
		body.position = Vector3(0.0, 1.05, 0.0)
		material.albedo_color = Color(0.45, 0.31, 0.18, 1.0)
	else:
		var torso := CapsuleMesh.new()
		torso.radius = 0.42
		torso.height = 1.7
		body.mesh = torso
		body.position = Vector3(0.0, 0.9, 0.0)
		material.albedo_color = Color(0.82, 0.7, 0.36, 1.0)
	body.set_surface_override_material(0, material)
	root.add_child(body)
	var base := MeshInstance3D.new()
	base.name = "Base"
	var base_mesh := CylinderMesh.new()
	base_mesh.top_radius = 0.42
	base_mesh.bottom_radius = 0.52
	base_mesh.height = 0.16
	base.mesh = base_mesh
	base.position = Vector3(0.0, 0.08, 0.0)
	var base_mat := StandardMaterial3D.new()
	base_mat.albedo_color = Color(0.28, 0.22, 0.16, 1.0)
	base.set_surface_override_material(0, base_mat)
	root.add_child(base)
	var label := Label3D.new()
	label.name = "TargetLabel"
	label.text = target_label_text(entry)
	label.position = Vector3(0.0, 2.45, 0.0)
	label.font_size = 40
	label.pixel_size = 0.01
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.outline_size = 8
	label.outline_modulate = Color(0.08, 0.09, 0.12, 0.9)
	if not bool(entry.get("active", true)):
		label.modulate = Color(0.7, 0.55, 0.5, 1.0)
	root.add_child(label)
	return root


static func training_display_name(raw: String) -> String:
	var text := raw.strip_edges()
	if text.begins_with("PLACEHOLDER:"):
		text = text.substr("PLACEHOLDER:".length()).strip_edges()
	return text


static func target_label_text(entry: Dictionary) -> String:
	var shown := training_display_name(String(entry.get("name", entry.get("id", "target"))))
	var health := int(entry.get("health", 0))
	var health_max := maxi(1, int(entry.get("health_max", 1)))
	if health <= 0:
		return shown + "\nDown, resets in " + str(int(entry.get("reset_in", 0))) + "s"
	return shown + "\nHealth " + str(health) + " / " + str(health_max)


## The nearest active training target inside the server reach from the player
## tile, or {}. Used by the client to choose a training beat over a fight.
func training_target_in_reach() -> Dictionary:
	if not server_controlled or training_targets.is_empty() or training_radius <= 0 or _server_tile.x < 0:
		return {}
	var best: Dictionary = {}
	var best_gap := 9999
	for raw: Variant in training_targets:
		var entry: Dictionary = raw
		if not bool(entry.get("active", true)):
			continue
		var tile := Vector2i(int(entry.get("x", -1)), int(entry.get("y", -1)))
		if tile.x < 0 or tile.y < 0:
			continue
		var gap := absi(tile.x - _server_tile.x) + absi(tile.y - _server_tile.y)
		if gap <= training_radius and gap < best_gap:
			best = entry
			best_gap = gap
	return best


func training_target_label_text(target_id: String) -> String:
	for raw: Variant in training_targets:
		var entry: Dictionary = raw
		if String(entry.get("id", "")) == target_id:
			return target_label_text(entry)
	return ""


func training_target_count() -> int:
	return training_targets.size()


func combat_log_text() -> String:
	if combat_log_label == null:
		return ""
	return combat_log_label.text


## Plain forge name from the server view for prompts, with the placeholder
## marker removed like the other town labels.
static func town_forge_display_name(raw: String) -> String:
	var text := raw.strip_edges()
	if text.begins_with("PLACEHOLDER:"):
		text = text.substr("PLACEHOLDER:".length()).strip_edges()
	if text.is_empty():
		return "the forge"
	return text


func combat_log_visible() -> bool:
	return combat_log_layer != null and combat_log_layer.visible and combat_log_label != null and not combat_log_label.text.is_empty()


## The key label for the active input device from the controls bindings.
func interact_key_label() -> String:
	var device := "keyboard"
	if controls != null:
		device = String(controls.active_device)
		var list: Array = controls.get_binding("interact", device)
		if not list.is_empty() and typeof(list[0]) == TYPE_DICTIONARY:
			return String(ControlsScript.binding_label(list[0]))
	if device == "controller":
		return "A"
	return "E"


## The plain action text for one server interactive kind, after the key.
static func interactive_action_text(kind: String, display: String) -> String:
	match kind:
		"landmark":
			return "Examine the " + display
		"campfire":
			return "Rest at the " + display
	return "Use the " + display


## The plain action text for one server action entry.
static func action_text_of(entry: Dictionary) -> String:
	var kind := String(entry.get("kind", ""))
	var action_name := String(entry.get("name", ""))
	match kind:
		"talk":
			return "Talk to " + action_name
		"well":
			return "Drink at the well"
		"sign":
			return "Read the sign"
		"door":
			return "Enter the building"
		"exit":
			return "Go back to the street"
	return ""


## The attack key label from the controls bindings (F on keyboard, X on pad).
func attack_key_label() -> String:
	var device := "keyboard"
	if controls != null:
		device = String(controls.active_device)
		var list: Array = controls.get_binding("attack", device)
		if not list.is_empty() and typeof(list[0]) == TYPE_DICTIONARY:
			return String(ControlsScript.binding_label(list[0]))
	if device == "controller":
		return "X"
	return "F"


## The full prompt line, for example "E: Talk to Townsperson 1".
func prompt_text_for(entry: Dictionary) -> String:
	if String(entry.get("kind", "")) == "forge":
		var forge_name := String(entry.get("name", ""))
		return interact_key_label() + ": Use " + forge_name
	if String(entry.get("kind", "")) == "pet_house":
		return interact_key_label() + ": Visit " + String(entry.get("name", ""))
	if String(entry.get("kind", "")) == "magic_site":
		return (
			interact_key_label()
			+ ": "
			+ String(entry.get("verb", "Use"))
			+ " "
			+ String(entry.get("name", ""))
		)
	if String(entry.get("kind", "")) == "interactive":
		return (
			interact_key_label()
			+ ": "
			+ interactive_action_text(
				String(entry.get("interactive_kind", "")), String(entry.get("name", ""))
			)
		)
	if String(entry.get("kind", "")) == "training":
		var target_name := training_display_name(String(entry.get("name", "target")))
		var extra := ""
		for raw: Variant in training_targets:
			var target: Dictionary = raw
			if String(target.get("id", "")) == String(entry.get("id", "")):
				var health := int(target.get("health", 0))
				var health_max := maxi(1, int(target.get("health_max", 1)))
				extra = " (" + str(health) + "/" + str(health_max) + ")"
				break
		return attack_key_label() + ": Strike the " + target_name + extra
	var action_text := action_text_of(entry)
	if action_text.is_empty():
		return ""
	return interact_key_label() + ": " + action_text


## The prompt line on screen right now, or empty when it is hidden.
func prompt_line() -> String:
	if prompt_label == null or not prompt_label.visible:
		return ""
	return prompt_label.text


func prompt_visible() -> bool:
	return prompt_label != null and prompt_label.visible and not prompt_label.text.is_empty()


## The server action and payload for the action in reach, or {} when there is
## none. The client sends this to the server; the server checks range again.
func current_interaction() -> Dictionary:
	if active_action.is_empty():
		return {}
	var kind := String(active_action.get("kind", ""))
	var action := ""
	var payload: Dictionary = {}
	match kind:
		"talk":
			action = "town_talk"
		"well":
			action = "town_drink"
		"sign":
			action = "town_read_sign"
		"door":
			action = "town_enter"
			payload = {"door": String(active_action.get("id", ""))}
		"exit":
			action = "town_leave"
		"training":
			action = "training_strike"
			payload = {"beat": "light", "target": String(active_action.get("id", ""))}
		"forge":
			action = "weapons"
			payload = {}
		"pet_house":
			action = "pets"
			payload = {}
		"magic_site":
			action = "magic_way"
			payload = {"way": String(active_action.get("id", ""))}
		"interactive":
			action = "use_interactive"
			payload = {"id": String(active_action.get("id", ""))}
		_:
			return {}
	return {
		"action": action,
		"payload": payload,
		"id": String(active_action.get("id", "")),
		"kind": kind,
		"name": String(active_action.get("name", "")),
	}


## Hides the world action prompt while a panel is open over the world.
func set_prompt_suppressed(suppressed: bool) -> void:
	prompt_suppressed = suppressed
	_update_prompt()


## Shows the nearest server action inside the reach, or hides the prompt.
func _update_prompt() -> void:
	if prompt_label == null:
		return
	if prompt_suppressed:
		active_action = {}
		prompt_label.visible = false
		prompt_label.text = ""
		return
	if not server_controlled or _server_tile.x < 0:
		active_action = {}
		prompt_label.visible = false
		prompt_label.text = ""
		return
	var best: Dictionary = {}
	var best_gap := 9999
	var raw_pet_house: Variant = pet_view.get("house", null)
	if typeof(raw_pet_house) == TYPE_DICTIONARY:
		var pet_house: Dictionary = raw_pet_house
		var house_tile := Vector2i(int(pet_house.get("x", -1)), int(pet_house.get("y", -1)))
		var house_radius := maxi(0, int(pet_house.get("radius", 0)))
		if (
			bool(pet_house.get("here", false))
			and house_tile.x >= 0
			and house_tile.y >= 0
			and absi(house_tile.x - _server_tile.x) + absi(house_tile.y - _server_tile.y) <= house_radius
		):
			var house_gap := absi(house_tile.x - _server_tile.x) + absi(house_tile.y - _server_tile.y)
			best = {
				"id": "pet_house",
				"kind": "pet_house",
				"name": training_display_name(String(pet_house.get("name", ""))),
				"x": house_tile.x,
				"y": house_tile.y,
			}
			best_gap = house_gap
	var raw_magic_near: Variant = magic_view.get("near", null)
	if typeof(raw_magic_near) == TYPE_ARRAY:
		for raw_site: Variant in raw_magic_near:
			if typeof(raw_site) != TYPE_DICTIONARY:
				continue
			var site: Dictionary = raw_site
			var site_tile := Vector2i(int(site.get("x", -1)), int(site.get("y", -1)))
			var site_radius := maxi(1, int(site.get("radius", 1)))
			if site_tile.x < 0 or site_tile.y < 0:
				continue
			var site_gap := absi(site_tile.x - _server_tile.x) + absi(site_tile.y - _server_tile.y)
			if site_gap <= site_radius and site_gap < best_gap:
				best = {
					"id": String(site.get("id", "")),
					"kind": "magic_site",
					"name": String(site.get("name", "")),
					"verb": String(site.get("verb", "Use")),
					"x": site_tile.x,
					"y": site_tile.y,
				}
				best_gap = site_gap
	var raw_forge: Variant = weapon_view.get("forge", null)
	if typeof(raw_forge) == TYPE_DICTIONARY:
		var forge: Dictionary = raw_forge
		var forge_tile := Vector2i(int(forge.get("x", -1)), int(forge.get("y", -1)))
		var forge_radius := maxi(0, int(forge.get("radius", 0)))
		if (
			bool(forge.get("here", false))
			and forge_tile.x >= 0
			and forge_tile.y >= 0
			and absi(forge_tile.x - _server_tile.x) + absi(forge_tile.y - _server_tile.y) <= forge_radius
		):
			var forge_gap := absi(forge_tile.x - _server_tile.x) + absi(forge_tile.y - _server_tile.y)
			best = {
				"id": "forge",
				"kind": "forge",
				"name": town_forge_display_name(String(forge.get("name", ""))),
				"x": forge_tile.x,
				"y": forge_tile.y,
			}
			best_gap = forge_gap
	if not town_actions.is_empty() and town_action_radius > 0:
		for raw: Variant in town_actions:
			var entry: Dictionary = raw
			var tile := Vector2i(int(entry.get("x", -1)), int(entry.get("y", -1)))
			if tile.x < 0 or tile.y < 0:
				continue
			var gap := absi(tile.x - _server_tile.x) + absi(tile.y - _server_tile.y)
			if gap <= town_action_radius and gap < best_gap:
				best = entry
				best_gap = gap
	if not training_targets.is_empty() and training_radius > 0:
		for raw: Variant in training_targets:
			var entry: Dictionary = raw
			if not bool(entry.get("active", true)):
				continue
			var tile := Vector2i(int(entry.get("x", -1)), int(entry.get("y", -1)))
			if tile.x < 0 or tile.y < 0:
				continue
			var gap := absi(tile.x - _server_tile.x) + absi(tile.y - _server_tile.y)
			if gap <= training_radius and gap < best_gap:
				best = {
					"id": String(entry.get("id", "")),
					"kind": "training",
					"name": String(entry.get("name", "")),
					"x": tile.x,
					"y": tile.y,
				}
				best_gap = gap
	if not near_interactives.is_empty():
		for raw: Variant in near_interactives:
			var entry: Dictionary = raw
			var tile := Vector2i(int(entry.get("x", -1)), int(entry.get("y", -1)))
			if tile.x < 0 or tile.y < 0:
				continue
			var gap := absi(tile.x - _server_tile.x) + absi(tile.y - _server_tile.y)
			if gap > INTERACTIVE_REACH or gap >= best_gap:
				continue
			best = {
				"id": String(entry.get("id", "")),
				"kind": "interactive",
				"interactive_kind": String(entry.get("kind", "")),
				"name": training_display_name(String(entry.get("label", ""))),
				"label": String(entry.get("label", "")),
				"state": String(entry.get("state", "")),
				"x": tile.x,
				"y": tile.y,
			}
			best_gap = gap
	if best.is_empty():
		active_action = {}
		prompt_label.visible = false
		prompt_label.text = ""
		return
	active_action = best.duplicate(true)
	prompt_label.text = prompt_text_for(best)
	prompt_label.visible = true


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
	var map_path := _map_path_for(current_map)
	if map_path.is_empty():
		map_path = TOWN_MAP_PATH
	town.build(map_path, model_dir, current_map)
	_apply_map_theme()
	if settings != null:
		town.apply_look(String(settings.get_value("world_light")))
	_rebuild_actors()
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


## Rebuilds the visible pets from the server pets view as palette shapes.
## Only pets on the current map are drawn. Each body shape uses the pet's
## palette colour and carries a plain name label until real art lands.
func _rebuild_pets() -> void:
	if pet_nodes != null and is_instance_valid(pet_nodes):
		if pet_nodes.get_parent() != null:
			pet_nodes.get_parent().remove_child(pet_nodes)
		pet_nodes.queue_free()
	pet_nodes = null
	var holder: Node3D = town_holder if town_holder != null else self
	pet_nodes = Node3D.new()
	pet_nodes.name = "Pets"
	holder.add_child(pet_nodes)
	var raw_list: Variant = pet_view.get("all_pets", [])
	if typeof(raw_list) != TYPE_ARRAY:
		return
	var palette_obj = town.palette if town != null and is_instance_valid(town) and town.palette != null else null
	for raw: Variant in raw_list:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var row: Dictionary = raw
		if String(row.get("map", "")) != current_map:
			continue
		var tile := Vector2i(int(row.get("x", -1)), int(row.get("y", -1)))
		if tile.x < 0 or tile.y < 0:
			continue
		var colour_name := String(row.get("colour", "vanguard"))
		var colour := Color(0.85, 0.45, 0.32, 1.0)
		if palette_obj != null:
			colour = palette_obj.color(colour_name)
		var pet := _make_pet_shape(row, colour)
		pet.position = tile_to_world(tile) - Vector3(0.0, PLAYER_STAND_HEIGHT, 0.0)
		pet_nodes.add_child(pet)


func _make_pet_shape(row: Dictionary, colour: Color) -> Node3D:
	var root := Node3D.new()
	root.name = "Pet_" + String(row.get("id", "")).validate_node_name()
	root.set_meta("pet_id", String(row.get("id", "")))
	root.set_meta("shape", String(row.get("shape", "dog")))
	root.set_meta("colour_name", String(row.get("colour", "")))
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.roughness = 0.85
	var body := MeshInstance3D.new()
	body.name = "Body"
	var shape := String(row.get("shape", "dog"))
	var box := BoxMesh.new()
	match shape:
		"cat", "hare":
			box.size = Vector3(0.42, 0.34, 0.62)
			body.position = Vector3(0.0, 0.28, 0.0)
		"troll":
			box.size = Vector3(0.62, 0.7, 0.7)
			body.position = Vector3(0.0, 0.42, 0.0)
		"stag", "boar":
			box.size = Vector3(0.5, 0.48, 0.82)
			body.position = Vector3(0.0, 0.36, 0.0)
		"wisp":
			box.size = Vector3(0.34, 0.42, 0.34)
			body.position = Vector3(0.0, 0.48, 0.0)
		_:
			box.size = Vector3(0.46, 0.42, 0.76)
			body.position = Vector3(0.0, 0.34, 0.0)
	body.mesh = box
	body.set_surface_override_material(0, material)
	root.add_child(body)
	var head := MeshInstance3D.new()
	head.name = "Head"
	var head_mesh := BoxMesh.new()
	head_mesh.size = Vector3(0.3, 0.28, 0.3)
	head.mesh = head_mesh
	head.position = Vector3(0.0, float(body.position.y) + box.size.y * 0.5 + 0.06, box.size.z * 0.5 + 0.04)
	head.set_surface_override_material(0, material)
	root.add_child(head)
	var tail := MeshInstance3D.new()
	tail.name = "Tail"
	var tail_mesh := BoxMesh.new()
	tail_mesh.size = Vector3(0.12, 0.12, 0.34)
	tail.mesh = tail_mesh
	tail.position = Vector3(0.0, float(body.position.y) + 0.08, -box.size.z * 0.5 - 0.12)
	tail.set_surface_override_material(0, material)
	root.add_child(tail)
	var label := Label3D.new()
	label.name = "NameLabel"
	label.text = String(row.get("name", "Pet")) + "\n" + training_display_name(String(row.get("state_word", "")))
	label.position = Vector3(0.0, 1.25, 0.0)
	label.font_size = 34
	label.pixel_size = 0.01
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.outline_size = 8
	label.outline_modulate = Color(0.08, 0.09, 0.12, 0.9)
	root.add_child(label)
	return root


func pet_count() -> int:
	if pet_nodes == null or not is_instance_valid(pet_nodes):
		return 0
	return pet_nodes.get_child_count()


## Rebuilds the drawn shapes for active magic effects on the current map from
## the server magic view. A light glows and lights its tile, a sound shows
## rings at its target, and an unlock shows a rune beam at the opened lock.
func _rebuild_magic() -> void:
	if magic_nodes != null and is_instance_valid(magic_nodes):
		if magic_nodes.get_parent() != null:
			magic_nodes.get_parent().remove_child(magic_nodes)
		magic_nodes.queue_free()
	magic_nodes = null
	var holder: Node3D = town_holder if town_holder != null else self
	magic_nodes = Node3D.new()
	magic_nodes.name = "MagicEffects"
	holder.add_child(magic_nodes)
	var raw_list: Variant = magic_view.get("active", [])
	if typeof(raw_list) != TYPE_ARRAY:
		return
	for raw: Variant in raw_list:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var row: Dictionary = raw
		if String(row.get("map", "")) != current_map:
			continue
		var tile := Vector2i(int(row.get("x", -1)), int(row.get("y", -1)))
		if tile.x < 0 or tile.y < 0:
			continue
		var effect := String(row.get("effect", ""))
		var root := Node3D.new()
		root.name = "MagicEffect_" + effect.validate_node_name()
		root.position = tile_to_world(tile) - Vector3(0.0, PLAYER_STAND_HEIGHT, 0.0)
		root.set_meta("effect", effect)
		root.set_meta("spell", String(row.get("spell", "")))
		root.set_meta("tile", tile)
		magic_nodes.add_child(root)
		match effect:
			"light":
				var sphere := SphereMesh.new()
				sphere.radius = 0.22
				sphere.height = 0.44
				var orb := MeshInstance3D.new()
				orb.name = "LightOrb"
				orb.mesh = sphere
				orb.position = Vector3(0.85, 1.35, 0.0)
				orb.set_surface_override_material(0, _magic_material(Color(1.0, 0.86, 0.48, 1.0), 2.8))
				root.add_child(orb)
				var light := OmniLight3D.new()
				light.name = "MagicLight"
				light.position = Vector3(0.85, 1.35, 0.0)
				light.light_color = Color(1.0, 0.86, 0.5, 1.0)
				light.light_energy = 2.4
				light.omni_range = 7.5
				light.shadow_enabled = false
				root.add_child(light)
			"sound":
				for index in 3:
					var ring := CylinderMesh.new()
					ring.top_radius = 0.42 + float(index) * 0.34
					ring.bottom_radius = 0.42 + float(index) * 0.34
					ring.height = 0.035
					var mesh := MeshInstance3D.new()
					mesh.name = "SoundRing_" + str(index)
					mesh.mesh = ring
					mesh.position = Vector3(0.0, 0.08 + float(index) * 0.14, 0.0)
					mesh.set_surface_override_material(0, _magic_material(Color(0.45, 0.78, 0.95, 1.0), 2.2))
					root.add_child(mesh)
			"unlock":
				var beam := CylinderMesh.new()
				beam.top_radius = 0.1
				beam.bottom_radius = 0.22
				beam.height = 1.7
				var beam_mesh := MeshInstance3D.new()
				beam_mesh.name = "UnlockBeam"
				beam_mesh.mesh = beam
				beam_mesh.position = Vector3(0.0, 0.85, 0.0)
				beam_mesh.set_surface_override_material(0, _magic_material(Color(0.72, 0.5, 0.96, 1.0), 2.4))
				root.add_child(beam_mesh)
				var gate_light := OmniLight3D.new()
				gate_light.name = "UnlockLight"
				gate_light.position = Vector3(0.0, 0.9, 0.0)
				gate_light.light_color = Color(0.72, 0.5, 0.96, 1.0)
				gate_light.light_energy = 1.5
				gate_light.omni_range = 5.0
				gate_light.shadow_enabled = false
				root.add_child(gate_light)


func _magic_material(colour: Color, energy: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.roughness = 0.4
	material.emission_enabled = true
	material.emission = colour
	material.emission_energy_multiplier = energy
	return material


func magic_effect_count() -> int:
	if magic_nodes == null or not is_instance_valid(magic_nodes):
		return 0
	return magic_nodes.get_child_count()


## Tints the ground plane and horizon for the current map. The town keeps the
## plain green ground; the shore uses a sand-tinted ground from the palette.
func _apply_map_theme() -> void:
	var colour := TOWN_GROUND_COLOUR
	if town != null and is_instance_valid(town):
		colour = town.theme_ground_colour
	for mesh_node: MeshInstance3D in [ground_mesh, horizon_mesh]:
		if mesh_node == null:
			continue
		var active: Material = mesh_node.get_active_material(0)
		var material := StandardMaterial3D.new()
		if active is StandardMaterial3D:
			material = (active as StandardMaterial3D).duplicate() as StandardMaterial3D
		material.albedo_color = colour
		mesh_node.set_surface_override_material(0, material)


## Rebuilds the simple 3D townsperson figures at the server action tiles. Only
## the talk action gets a figure; the doors, well and sign already stand in the
## town built from the map.
func _rebuild_actors() -> void:
	town_actors = Node3D.new()
	town_actors.name = "TownActors"
	if town_holder != null:
		town_holder.add_child(town_actors)
	else:
		add_child(town_actors)
	for raw: Variant in town_actions:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = raw
		if String(entry.get("kind", "")) != "talk":
			continue
		var actor := _make_townsperson(String(entry.get("name", "")))
		var tile := Vector2i(int(entry.get("x", -1)), int(entry.get("y", -1)))
		if tile.x >= 0 and tile.y >= 0:
			actor.position = tile_to_world(tile) - Vector3(0.0, PLAYER_STAND_HEIGHT, 0.0)
		town_actors.add_child(actor)


## A simple 3D townsperson figure with a plain name label above it.
func _make_townsperson(person_name: String) -> Node3D:
	var root := Node3D.new()
	root.name = "Townsperson_" + person_name.validate_node_name()
	var body := MeshInstance3D.new()
	body.name = "Body"
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.36
	capsule.height = 1.9
	body.mesh = capsule
	body.position = Vector3(0.0, 0.95, 0.0)
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.72, 0.56, 0.34, 1.0)
	material.roughness = 0.75
	body.set_surface_override_material(0, material)
	root.add_child(body)
	var facing := MeshInstance3D.new()
	facing.name = "Facing"
	var box := BoxMesh.new()
	box.size = Vector3(0.22, 0.22, 0.22)
	facing.mesh = box
	var face_material := StandardMaterial3D.new()
	face_material.albedo_color = Color(0.96, 0.9, 0.74, 1.0)
	facing.set_surface_override_material(0, face_material)
	facing.position = Vector3(0.0, 1.35, 0.4)
	root.add_child(facing)
	var label := Label3D.new()
	label.name = "NameLabel"
	label.text = person_name
	label.position = Vector3(0.0, 2.2, 0.0)
	label.font_size = 44
	label.pixel_size = 0.01
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.outline_size = 8
	label.outline_modulate = Color(0.08, 0.09, 0.12, 0.9)
	root.add_child(label)
	return root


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
