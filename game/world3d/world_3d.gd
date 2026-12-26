extends Node3D
## The 3D world of Unacceptable Online.
##
## The scene has a ground plane with collision, a sun light, a world
## environment, a third-person Camera3D and a 3D player body. The player moves
## with the existing controls map actions, so keyboard and controller bindings
## and rebinding in Options work the same as in the rest of the game.
##
## Third-person camera: the camera sits behind the player at the Options
## Camera distance (6 to 20 metres, default 12) and follows the player. The
## player changes the distance in play with the Camera zoom in and Camera zoom
## out actions (default: ] and [ keys, mouse wheel, controller right stick
## left and right) or in Options under Graphics.
##
## 3D art drops into res://art3d/models/ and res://art3d/textures/. See
## game/art3d/README.md. No art binary is needed for the world to run.

signal camera_distance_changed(distance: float)

const DropIn := preload("res://art3d/drop_in.gd")
const ControlsScript := preload("res://controls/controls.gd")
const GameSettings := preload("res://controls/game_settings.gd")
const CameraRig := preload("res://world/camera_rig.gd")

const MOVE_SPEED := 5.0
const TURN_SPEED := 12.0
const GRAVITY := 9.8
const CAMERA_PITCH_DEGREES := 25.0
const CAMERA_LOOK_HEIGHT := 1.2
const ZOOM_STEP := 1.0

## Empty uses the normal save files. Tests set temporary ones.
@export var controls_path := ""
@export var settings_path := ""
## Where 3D models and textures drop in. Tests point these at fixtures.
var model_dir := DropIn.MODEL_DIR
var texture_dir := DropIn.TEXTURE_DIR

## The controls manager and settings manager for this world.
var controls
var settings
## The clamped third-person camera distance in metres.
var camera_distance := CameraRig.DISTANCE_DEFAULT
## The drop-in model file paths loaded into the Models node.
var loaded_models: Array = []
var _velocity := Vector3.ZERO

@onready var ground: StaticBody3D = $Ground
@onready var ground_mesh: MeshInstance3D = $Ground/Mesh
@onready var sun: DirectionalLight3D = $Sun
@onready var camera: Camera3D = $Camera
@onready var player: CharacterBody3D = $Player
@onready var player_body: MeshInstance3D = $Player/Body
@onready var models: Node3D = $Models


func _ready() -> void:
	controls = ControlsScript.new(controls_path)
	settings = GameSettings.new(
		GameSettings.SAVE_PATH if settings_path.is_empty() else settings_path
	)
	settings.changed.connect(_on_settings_changed)
	if sun != null:
		sun.rotation_degrees = Vector3(-50.0, -30.0, 0.0)
	_apply_settings()
	reload_drop_ins()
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
	_place_camera()


func _process(_delta: float) -> void:
	_place_camera()


func _physics_process(delta: float) -> void:
	if player == null:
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
	if controls == null:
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
## Called at start and by tests with their own folders.
func reload_drop_ins() -> void:
	loaded_models = []
	if models != null:
		for child: Node in models.get_children():
			models.remove_child(child)
			child.queue_free()
	for path: String in DropIn.model_files(model_dir):
		var node: Node = DropIn.load_model(path)
		if node == null:
			continue
		models.add_child(node)
		loaded_models.append(path)
	var ground_texture := DropIn.find_texture(texture_dir, "ground")
	if ground_texture != null and ground_mesh != null:
		_apply_texture(ground_mesh, ground_texture)
	var player_texture := DropIn.find_texture(texture_dir, "player")
	if player_texture != null and player_body != null:
		_apply_texture(player_body, player_texture)


func _apply_texture(mesh: MeshInstance3D, texture: Texture2D) -> void:
	var material: Material = mesh.get_active_material(0)
	var standard: StandardMaterial3D
	if material is StandardMaterial3D:
		standard = (material as StandardMaterial3D).duplicate() as StandardMaterial3D
	else:
		standard = StandardMaterial3D.new()
	standard.albedo_texture = texture
	mesh.set_surface_override_material(0, standard)
