extends RefCounted
## Headless checks for the 3D world. world3d_check.gd and world_check.gd both
## run this one suite.
##
## The checks prove the 3D scene loads, has a ground plane with collision, a
## light, a third-person camera and a 3D player body, and that the player
## moves. They also prove the camera distance can be changed in play and in
## Options, 3D models and textures drop in from a folder, the main scene opens
## the 3D world, and the manuals list the 3D setup.

const World3DScene := preload("res://world3d/world_3d.tscn")
const Town3D := preload("res://world3d/town_3d.gd")
const MapLoader := preload("res://world/map.gd")
const DropIn := preload("res://art3d/drop_in.gd")
const CameraRig := preload("res://world/camera_rig.gd")
const Controls := preload("res://controls/controls.gd")
const WorldRules := preload("res://server/world_rules.gd")
const ClientScene := preload("res://server/client.tscn")
const CHAPTER := "res://chapters/chapter_01.json"
const RpgMethod := preload("res://rpg/method.gd")
const FIXTURE_MODELS := "res://tests/fixtures/art3d/models"
const FIXTURE_TEXTURES := "res://tests/fixtures/art3d/textures"
const MISSING_MODELS := "res://tests/fixtures/art3d/absent_models"
const MISSING_TEXTURES := "res://tests/fixtures/art3d/absent_textures"
const FIXTURE_SLOTS := "res://tests/fixtures/art3d/slot_models"
const TOWN_MAP := "res://world/maps/town.txt"


static func run(root: Node, fail: Callable) -> void:
	var controls_path := _temp_path("controls")
	var settings_path := _temp_path("settings")
	_remove_file(controls_path)
	_remove_file(settings_path)
	var tree := root.get_tree()
	var world = World3DScene.instantiate()
	world.controls_path = controls_path
	world.settings_path = settings_path
	root.add_child(world)
	await tree.process_frame
	await tree.physics_frame
	_test_scene_has_3d_space(world, fail)
	_test_ground_is_a_plane_with_collision(world, fail)
	_test_light_and_camera(world, fail)
	_test_player_body_is_3d(world, fail)
	_test_drop_in_folders_exist_and_load(world, fail)
	_test_town_from_map_data(world, fail)
	_test_town_placeholder_lines(world, fail)
	_test_town_lighting(world, fail)
	await _test_town_wall_blocks_movement(world, tree, fail)
	await _test_player_moves_and_camera_follows(world, tree, fail)
	await _test_camera_distance_changes_in_play(world, tree, fail)
	await _test_drop_in_model_and_texture(world, tree, fail)
	await _test_world_runs_with_no_art(root, tree, controls_path, settings_path, fail)
	await _test_connected_client_spawns_in_3d(root, tree, controls_path, settings_path, fail)
	await _test_town_actions_and_interior(root, tree, controls_path, settings_path, fail)
	await _test_forge_station_and_panel(root, tree, controls_path, settings_path, fail)
	await _test_pet_house_and_panel(root, tree, controls_path, settings_path, fail)
	await _test_magic_sites_and_effects(root, tree, controls_path, settings_path, fail)
	await _test_shore_3d_from_server_data(root, tree, controls_path, settings_path, fail)
	await _test_settings_and_manual_in_world(root, tree, fail)
	_test_main_scene_opens_the_3d_world(fail)
	_test_manual_lists_the_3d_setup(fail)
	world.queue_free()
	await tree.process_frame
	_remove_file(controls_path)
	_remove_file(settings_path)


static func _temp_path(tag: String) -> String:
	return "user://world3d_selftest_" + str(OS.get_process_id()) + "_" + tag + ".json"


static func _remove_file(path: String) -> void:
	for one: String in [path, path + ".bak", path + ".bak.tmp", path + ".tmp"]:
		if FileAccess.file_exists(one):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(one))


static func _test_scene_has_3d_space(world: Node, fail: Callable) -> void:
	if not world is Node3D:
		fail.call("the 3D world scene root is not a Node3D")


static func _test_ground_is_a_plane_with_collision(world: Node, fail: Callable) -> void:
	if world.ground == null or not world.ground is StaticBody3D:
		fail.call("the 3D world has no StaticBody3D ground")
		return
	var shape_node: CollisionShape3D = world.ground.get_node_or_null("Collision")
	if shape_node == null or shape_node.shape == null:
		fail.call("the 3D ground has no collision shape")
	if world.ground_mesh == null or world.ground_mesh.mesh == null:
		fail.call("the 3D ground has no mesh")
		return
	if not world.ground_mesh.mesh is PlaneMesh:
		fail.call("the 3D ground is not a plane")
		return
	var size: Vector2 = (world.ground_mesh.mesh as PlaneMesh).size
	if size.x <= 0.0 or size.y <= 0.0:
		fail.call("the 3D ground plane has no size: " + str(size))


static func _test_light_and_camera(world: Node, fail: Callable) -> void:
	if world.sun == null or not world.sun is DirectionalLight3D:
		fail.call("the 3D world has no DirectionalLight3D")
	elif not world.sun.shadow_enabled:
		fail.call("the 3D world sun has shadows off in the default look")
	var environment: WorldEnvironment = world.get_node_or_null("Environment")
	if environment == null or environment.environment == null:
		fail.call("the 3D world has no WorldEnvironment")
	if world.camera == null or not world.camera is Camera3D:
		fail.call("the 3D world has no Camera3D")
	elif not world.camera.current:
		fail.call("the 3D camera is not the current camera")
	if world.camera_offset_distance() <= 1.0:
		fail.call("the third-person camera is not behind the player")
	if not is_equal_approx(world.camera_offset_distance(), world.camera_distance):
		fail.call(
			"the camera distance does not match the setting: "
			+ str(world.camera_offset_distance())
			+ " not "
			+ str(world.camera_distance)
		)


static func _test_player_body_is_3d(world: Node, fail: Callable) -> void:
	if world.player == null or not world.player is CharacterBody3D:
		fail.call("the 3D world has no CharacterBody3D player")
		return
	var shape_node: CollisionShape3D = world.player.get_node_or_null("Collision")
	if shape_node == null or shape_node.shape == null:
		fail.call("the 3D player has no collision shape")
	if world.player_body == null or world.player_body.mesh == null:
		fail.call("the 3D player has no body mesh")
		return
	if not world.player_body.mesh is CapsuleMesh:
		fail.call("the 3D player body is not a 3D capsule mesh")
	if world.player.global_position.y <= 0.0 or world.player.global_position.y > 2.0:
		fail.call("the 3D player does not stand on the ground: " + str(world.player.global_position))


static func _test_drop_in_folders_exist_and_load(world: Node, fail: Callable) -> void:
	for dir_path: String in [DropIn.MODEL_DIR, DropIn.TEXTURE_DIR, world.model_dir, world.texture_dir]:
		var abs_path := ProjectSettings.globalize_path(dir_path)
		if not DirAccess.dir_exists_absolute(abs_path):
			fail.call("the 3D drop-in folder is missing: " + dir_path)
	if world.get_node_or_null("Models") == null:
		fail.call("the 3D world has no Models drop-in node")
	if not world.loaded_models.is_empty():
		fail.call("the shipped 3D drop-in folder is not empty: " + str(world.loaded_models))


static func _count_building_blocks(town_map) -> int:
	var building_tiles := ["roof", "wall", "wall_top", "door", "window"]
	var seen := {}
	var total := 0
	for y in town_map.height:
		for x in town_map.width:
			if not building_tiles.has(town_map.tile_at(x, y)):
				continue
			var start := Vector2i(x, y)
			if seen.has(start):
				continue
			total += 1
			seen[start] = true
			var stack: Array = [start]
			while not stack.is_empty():
				var point: Vector2i = stack.pop_back()
				for step: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var next := point + step
					if next.x < 0 or next.y < 0 or next.x >= town_map.width or next.y >= town_map.height:
						continue
					if seen.has(next) or not building_tiles.has(town_map.tile_at(next.x, next.y)):
						continue
					seen[next] = true
					stack.append(next)
	return total


static func _test_town_from_map_data(world: Node, fail: Callable) -> void:
	if world.town == null or not is_instance_valid(world.town):
		fail.call("the 3D world did not build the town")
		return
	var expected_map = MapLoader.new()
	if not expected_map.load_file(TOWN_MAP):
		fail.call("the town map data did not load: " + str(expected_map.errors))
		return
	var expected_blocks := _count_building_blocks(expected_map)
	if world.town_building_count() != expected_blocks:
		fail.call(
			"the 3D town building count does not match the map data: "
			+ str(world.town_building_count())
			+ " not "
			+ str(expected_blocks)
		)
	if expected_blocks < 2:
		fail.call("the town map data no longer has the two building blocks: " + str(expected_blocks))
	for tile_name: String in ["wall", "wall_top", "roof", "window", "door", "tree", "road", "grass", "pavement", "water"]:
		if world.town.map.count(tile_name) != expected_map.count(tile_name):
			fail.call(
				"the 3D town tile count drifted for "
				+ tile_name
				+ ": "
				+ str(world.town.map.count(tile_name))
				+ " not "
				+ str(expected_map.count(tile_name))
			)
	for kind: String in world.TOWN_PROP_KINDS:
		var expected := expected_map.count(kind)
		if world.town_prop_count(kind) != expected:
			fail.call(
				"the 3D town prop count drifted for "
				+ kind
				+ ": "
				+ str(world.town_prop_count(kind))
				+ " not "
				+ str(expected)
			)
		if expected < 1:
			fail.call("the town map has no prop of kind: " + kind)
		var built := 0
		for entry: Dictionary in world.town.prop_nodes:
			if String(entry.get("kind", "")) == kind:
				built += 1
		if built < 1:
			fail.call("the 3D town has no built prop of kind: " + kind)
	if world.town.square_marker == null:
		fail.call("the 3D town has no square marker")
	if world.town.collision == null or world.town.collision.get_child_count() < 1:
		fail.call("the 3D town has no collision shapes")
	if world.town.placeholder_kinds.size() + world.town.slot_models.size() != Town3D.KINDS.size():
		fail.call("the 3D town did not account for every art slot kind")


static func _test_town_placeholder_lines(world: Node, fail: Callable) -> void:
	if world.town_placeholder_lines.size() != world.town.placeholder_kinds.size():
		fail.call(
			"the 3D town placeholder lines do not match the missing kinds: "
			+ str(world.town_placeholder_lines.size())
			+ " not "
			+ str(world.town.placeholder_kinds.size())
		)
	for line: String in world.town_placeholder_lines:
		if line.find("PLACEHOLDER 3D") < 0:
			fail.call("the town placeholder line is not clear: " + line)


static func _test_town_lighting(world: Node, fail: Callable) -> void:
	if world.town == null or world.town.lamp_lights.is_empty():
		fail.call("the 3D town has no lamp lights for the night look")
		return
	world.settings.set_value("world_light", "night")
	var environment_node := world.get_node_or_null("Environment") as WorldEnvironment
	if environment_node == null or environment_node.environment == null:
		fail.call("the 3D world has no environment for the night look")
		return
	var environment: Environment = environment_node.environment
	if environment.ambient_light_color.b <= environment.ambient_light_color.r:
		fail.call("the night ambient light is not dark blue: " + str(environment.ambient_light_color))
	if environment.ambient_light_energy > 0.6:
		fail.call("the night ambient light is too bright: " + str(environment.ambient_light_energy))
	for light: OmniLight3D in world.town.lamp_lights:
		if light.light_energy <= 0.0:
			fail.call("a town lamp has no warm pool in the night look")
	if world.sun.light_energy >= 0.8:
		fail.call("the night sun is too bright: " + str(world.sun.light_energy))
	world.settings.set_value("world_light", "day")
	if world.sun.light_energy < 0.9:
		fail.call("the default day look is not bright enough: " + str(world.sun.light_energy))
	for light: OmniLight3D in world.town.lamp_lights:
		if light.light_energy != 0.0:
			fail.call("a town lamp is on in the default day look")
	var plain_day: Environment = environment_node.environment
	if plain_day.ambient_light_energy < 0.2:
		fail.call("the default day ambient light is too dark: " + str(plain_day.ambient_light_energy))


static func _test_town_wall_blocks_movement(world: Node, tree: SceneTree, fail: Callable) -> void:
	if world.town == null or world.town.collision == null:
		fail.call("the 3D town has no collision body for the wall check")
		return
	# Tile 5, 8 is ground next to the wall block that starts at tile 6, 8.
	world.player.global_position = world.tile_to_world(Vector2i(5, 8))
	world.player.velocity = Vector3.ZERO
	await tree.physics_frame
	await tree.physics_frame
	var start: Vector3 = world.player.global_position
	Input.action_press("move_right")
	for i in 24:
		await tree.physics_frame
	Input.action_release("move_right")
	var stopped: Vector3 = world.player.global_position
	if stopped.x <= start.x + 0.05:
		fail.call("the 3D player did not move toward the building wall: " + str(stopped))
	if stopped.x > -21.05:
		fail.call("the 3D player walked into the building wall: " + str(stopped))
	if world.world_to_tile(stopped).x != 5:
		fail.call("the 3D player crossed into the wall tile: " + str(world.world_to_tile(stopped)))
	world.player.global_position = Vector3(0.0, 1.0, 0.0)
	world.player.velocity = Vector3.ZERO
	await tree.physics_frame


static func _test_player_moves_and_camera_follows(world: Node, tree: SceneTree, fail: Callable) -> void:
	var start: Vector3 = world.player.global_position
	var camera_start: Vector3 = world.camera.global_position
	Input.action_press("move_right")
	for i in 14:
		await tree.physics_frame
	Input.action_release("move_right")
	var moved: Vector3 = world.player.global_position
	if moved.x <= start.x + 0.2:
		fail.call("the 3D player did not move right: " + str(start) + " to " + str(moved))
	if absf(moved.z - start.z) > 0.5:
		fail.call("the 3D player drifted on the wrong axis: " + str(moved))
	if moved.y <= 0.0 or moved.y > 2.0:
		fail.call("the 3D player fell through or left the ground: " + str(moved))
	if world.camera.global_position.x <= camera_start.x + 0.1:
		fail.call("the third-person camera did not follow the player: " + str(world.camera.global_position))
	var camera_after: Vector3 = world.camera.global_position
	Input.action_press("move_up")
	for i in 14:
		await tree.physics_frame
	Input.action_release("move_up")
	var moved_up: Vector3 = world.player.global_position
	if moved_up.z >= moved.z - 0.2:
		fail.call("the 3D player did not move up in the world: " + str(moved_up))
	if world.camera.global_position.z >= camera_after.z - 0.1:
		fail.call("the camera did not follow the player on the second axis: " + str(world.camera.global_position))


static func _test_camera_distance_changes_in_play(world: Node, tree: SceneTree, fail: Callable) -> void:
	var before: float = world.camera_offset_distance()
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	world._unhandled_input(wheel)
	await tree.process_frame
	var closer: float = world.camera_offset_distance()
	if closer >= before - 0.1:
		fail.call("mouse wheel up did not move the third-person camera closer: " + str(before) + " to " + str(closer))
	if not is_equal_approx(world.camera_distance, CameraRig.DISTANCE_DEFAULT - 1.0):
		fail.call("the camera zoom in action did not change the camera distance: " + str(world.camera_distance))
	if not is_equal_approx(float(world.settings.get_value("camera_distance")), world.camera_distance):
		fail.call("the 3D camera distance was not saved in the options value")
	var key := InputEventKey.new()
	key.keycode = KEY_BRACKETLEFT
	key.pressed = true
	world._unhandled_input(key)
	await tree.process_frame
	var farther: float = world.camera_offset_distance()
	if farther <= closer + 0.1:
		fail.call("the camera zoom out key did not move the camera farther: " + str(farther))
	if not is_equal_approx(world.camera_distance, CameraRig.DISTANCE_DEFAULT):
		fail.call("the camera zoom out key did not restore the default distance: " + str(world.camera_distance))
	world.set_camera_distance(99.0)
	if not is_equal_approx(world.camera_distance, CameraRig.DISTANCE_MAX):
		fail.call("camera distance did not clamp at the high end: " + str(world.camera_distance))
	world.set_camera_distance(CameraRig.DISTANCE_DEFAULT)
	# The action map has both camera actions with keyboard, mouse and controller defaults.
	for action_id: String in ["camera_zoom_in", "camera_zoom_out"]:
		if Controls.action_def(action_id).is_empty():
			fail.call("the controls map has no action: " + action_id)


static func _test_drop_in_model_and_texture(world: Node, tree: SceneTree, fail: Callable) -> void:
	world.model_dir = FIXTURE_MODELS
	world.texture_dir = FIXTURE_TEXTURES
	world.reload_drop_ins()
	await tree.process_frame
	if world.loaded_models.size() != 1:
		fail.call("the 3D drop-in folder did not load its model: " + str(world.loaded_models))
	elif not String(world.loaded_models[0]).ends_with("drop_in_tree.tscn"):
		fail.call("the 3D drop-in loaded the wrong model: " + str(world.loaded_models))
	if world.models.get_child_count() != 1:
		fail.call("the loaded 3D model is not under the Models node")
	else:
		var model: Node = world.models.get_child(0)
		if model.get_node_or_null("Trunk") == null:
			fail.call("the loaded 3D model lost its mesh node")
	var ground_material: Material = world.ground_mesh.get_active_material(0)
	if not ground_material is StandardMaterial3D:
		fail.call("the ground has no material for the drop-in texture")
	elif (ground_material as StandardMaterial3D).albedo_texture == null:
		fail.call("the ground texture did not drop in from the textures folder")
	var player_material: Material = world.player_body.get_active_material(0)
	if not player_material is StandardMaterial3D:
		fail.call("the player body has no material for the drop-in texture")
	elif (player_material as StandardMaterial3D).albedo_texture == null:
		fail.call("the player texture did not drop in from the textures folder")
	world.model_dir = FIXTURE_SLOTS
	world.texture_dir = FIXTURE_TEXTURES
	world.reload_drop_ins()
	await tree.process_frame
	if not world.loaded_models.is_empty():
		fail.call("a town slot model loaded as a generic drop-in model: " + str(world.loaded_models))
	if world.town == null or not world.town.slot_models.has("lamp"):
		fail.call("the 3D town did not pick up the lamp art slot model")
	elif world.town.placeholder_kinds.has("lamp"):
		fail.call("the 3D town still reports a placeholder for a lamp slot that exists")
	else:
		var lamp_uses_model := false
		for entry: Dictionary in world.town.prop_nodes:
			if String(entry.get("kind", "")) == "lamp":
				var lamp_node: Node = entry.get("node", null)
				if lamp_node != null and lamp_node.get_node_or_null("SlotArt") != null:
					lamp_uses_model = true
					break
		if not lamp_uses_model:
			fail.call("the 3D town lamp did not use the slot model file")
	world.model_dir = DropIn.MODEL_DIR
	world.texture_dir = DropIn.TEXTURE_DIR
	world.reload_drop_ins()
	await tree.process_frame


static func _test_world_runs_with_no_art(
	root: Node, tree: SceneTree, controls_path: String, settings_path: String, fail: Callable
) -> void:
	var world = World3DScene.instantiate()
	world.controls_path = controls_path
	world.settings_path = settings_path
	world.model_dir = MISSING_MODELS
	world.texture_dir = MISSING_TEXTURES
	root.add_child(world)
	await tree.process_frame
	await tree.physics_frame
	if not world.placeholder_used:
		fail.call("the 3D world did not report a placeholder when no art files exist")
	if world.placeholder_logs != 1:
		fail.call("the 3D world did not log one placeholder line: " + str(world.placeholder_logs))
	if world.placeholder_line.find("PLACEHOLDER 3D") < 0:
		fail.call("the 3D placeholder line is not clear: " + world.placeholder_line)
	if world.placeholder_line.find("body") < 0 or world.placeholder_line.find("ground") < 0:
		fail.call("the 3D placeholder line does not name the body and ground: " + world.placeholder_line)
	if world.town_placeholder_lines.size() != Town3D.KINDS.size():
		fail.call(
			"the 3D town did not log one placeholder line per kind: "
			+ str(world.town_placeholder_lines.size())
			+ " not "
			+ str(Town3D.KINDS.size())
		)
	for kind: String in Town3D.KINDS:
		var count := 0
		for line: String in world.town_placeholder_lines:
			if line.find("PLACEHOLDER 3D") < 0:
				fail.call("a town placeholder line is not clear: " + line)
			if line.find("town " + kind + ";") >= 0:
				count += 1
		if count != 1:
			fail.call(
				"the 3D town did not log exactly one placeholder line for kind "
				+ kind
				+ ": "
				+ str(count)
			)
	if world.ground_mesh == null or not world.ground_mesh.mesh is PlaneMesh:
		fail.call("the 3D world has no placeholder ground plane without art")
	if world.player_body == null or not world.player_body.mesh is CapsuleMesh:
		fail.call("the 3D world has no placeholder body mesh without art")
	world.reload_drop_ins()
	if world.placeholder_logs != 1:
		fail.call("the 3D world logged the placeholder more than once: " + str(world.placeholder_logs))
	if world.town_placeholder_lines.size() != Town3D.KINDS.size():
		fail.call("the 3D town logged placeholder lines again on reload: " + str(world.town_placeholder_lines.size()))
	var start: Vector3 = world.player.global_position
	Input.action_press("move_right")
	for i in 8:
		await tree.physics_frame
	Input.action_release("move_right")
	if world.player.global_position.x <= start.x + 0.1:
		fail.call("the 3D player did not move with no art files: " + str(world.player.global_position))
	world.queue_free()
	await tree.process_frame


static func _test_connected_client_spawns_in_3d(
	root: Node, tree: SceneTree, controls_path: String, settings_path: String, fail: Callable
) -> void:
	var rules = WorldRules.new()
	if not rules.start(CHAPTER):
		fail.call("the world rules did not start for the connected 3D check: " + str(rules.errors))
		return
	rules.join("Ash", 1)
	rules.join("Fen", 2)
	var view: Dictionary = rules.view("Ash")
	var ash_tile := Vector2i(-1, -1)
	var you_raw: Variant = view.get("you", null)
	if typeof(you_raw) == TYPE_DICTIONARY:
		var you: Dictionary = you_raw
		ash_tile = Vector2i(int(you.get("x", -1)), int(you.get("y", -1)))
	var fen_entry: Dictionary = {}
	for entry: Variant in view.get("players_at", []):
		if typeof(entry) == TYPE_DICTIONARY and String((entry as Dictionary).get("name", "")) == "Fen":
			fen_entry = entry
	if fen_entry.is_empty():
		fail.call("the server view has no second player for the connected 3D check")
		return
	var fen_tile := Vector2i(int(fen_entry.get("x", 0)), int(fen_entry.get("y", 0)))
	var client = ClientScene.instantiate()
	client.address = ""
	client.controls_path = controls_path
	client.settings_path = settings_path
	root.add_child(client)
	await tree.process_frame
	client.link = func(_message: Dictionary) -> void: pass
	client.receive_view(view)
	await tree.process_frame
	await tree.physics_frame
	if client._world3d == null:
		fail.call("the connected client did not load the shared 3D world")
		client.queue_free()
		return
	if not client.town_visible():
		fail.call("the connected client does not show the 3D world on join")
	if client._town.visible:
		fail.call("the connected client still draws the old 2D town map in play")
	var world = client._world3d
	if not world.server_controlled:
		fail.call("the connected 3D world is not in server position mode")
	if world.player.global_position.distance_to(world.tile_to_world(ash_tile)) > 0.05:
		fail.call(
			"the joined player did not spawn at the server tile: "
			+ str(world.player.global_position)
			+ " not "
			+ str(world.tile_to_world(ash_tile))
		)
	if not world.remote_players.has("Fen"):
		fail.call("the connected 3D world did not show Fen as a 3D body")
	else:
		var fen_body: Node3D = world.remote_players["Fen"]
		if fen_body.global_position.distance_to(world.tile_to_world(fen_tile)) > 0.05:
			fail.call("Fen is not at the server tile in 3D: " + str(fen_body.global_position))
		var mesh_node = fen_body.get_node_or_null("Body")
		if mesh_node == null or not (mesh_node as MeshInstance3D).mesh is CapsuleMesh:
			fail.call("the other player body is not a 3D capsule mesh")
	var local_label := world.player.get_node_or_null("NameLabel") as Label3D
	if local_label == null or not local_label.visible or local_label.text != "Ash":
		fail.call("the connected local player has no visible name label for Ash")
	if world.remote_players.has("Ash"):
		fail.call("the connected 3D world spawned the local player twice")
	if not is_equal_approx(world.camera_offset_distance(), world.camera_distance):
		fail.call("the connected third-person camera does not sit at the set distance")
	var camera_before: Vector3 = world.camera.global_position
	rules.handle("Ash", "walk", {"to": {"x": ash_tile.x, "y": ash_tile.y - 1}}, 1)
	rules.step()
	var moved_view: Dictionary = rules.view("Ash")
	client.receive_view(moved_view)
	await tree.process_frame
	var moved_tile := ash_tile
	var moved_you: Variant = moved_view.get("you", null)
	if typeof(moved_you) == TYPE_DICTIONARY:
		var you_after: Dictionary = moved_you
		moved_tile = Vector2i(int(you_after.get("x", 0)), int(you_after.get("y", 0)))
	if moved_tile == ash_tile:
		fail.call("the server did not move Ash for the connected 3D camera check")
	elif world.player.global_position.distance_to(world.tile_to_world(moved_tile)) > 0.05:
		fail.call("the 3D player did not follow the new server tile: " + str(world.player.global_position))
	if world.camera.global_position.distance_to(camera_before) < 0.05 and moved_tile != ash_tile:
		fail.call("the third-person camera did not follow the server move")
	client.settings.set_value("camera_distance", 8.0)
	await tree.process_frame
	if not is_equal_approx(world.camera_offset_distance(), 8.0):
		fail.call(
			"the connected camera distance option did not change the camera: "
			+ str(world.camera_offset_distance())
		)
	client.queue_free()
	await tree.process_frame



static func _test_forge_station_and_panel(
	root: Node, tree: SceneTree, controls_path: String, settings_path: String, fail: Callable
) -> void:
	var world = World3DScene.instantiate()
	world.controls_path = controls_path
	world.settings_path = settings_path
	root.add_child(world)
	await tree.process_frame
	if world.town == null or world.town.forge_station == null:
		fail.call("the 3D town has no forge station")
		world.queue_free()
		return
	var weapons_data := _json_file("res://world/weapons.json")
	var raw_forge: Variant = weapons_data.get("forge", {})
	var forge_data: Dictionary = raw_forge if typeof(raw_forge) == TYPE_DICTIONARY else {}
	var forge_tile := Vector2i(int(forge_data.get("x", -1)), int(forge_data.get("y", -1)))
	if world.town.forge_tile != forge_tile:
		fail.call("the 3D forge tile does not follow weapons.json: " + str(world.town.forge_tile))
	if not world.town.map.walkable(forge_tile.x, forge_tile.y):
		fail.call("the weapons.json forge tile is not walkable town ground: " + str(forge_tile))
	var station: Node3D = world.town.forge_station
	if station.get_node_or_null("Fire") == null:
		fail.call("the 3D forge station has no fire")
	if station.get_node_or_null("AnvilBody") == null:
		fail.call("the 3D forge station has no anvil")
	if station.get_node_or_null("QuenchBarrel") == null:
		fail.call("the 3D forge station has no quench barrel")
	if world.town.forge_fire_light == null or world.town.forge_fire_light.light_energy <= 0.0:
		fail.call("the 3D forge station has no warm fire light")
	var label := station.get_node_or_null("ForgeLabel") as Label3D
	var forge_name := String(forge_data.get("name", "")).trim_prefix("PLACEHOLDER:").strip_edges()
	if label == null or label.text != forge_name:
		fail.call("the 3D forge station label does not use the forge name from weapons.json")
	var rules = WorldRules.new()
	if not rules.start(CHAPTER):
		fail.call("the forge 3D check rules did not start: " + str(rules.errors))
		world.queue_free()
		return
	rules.join("Ash", 1)
	rules.players["Ash"]["x"] = forge_tile.x
	rules.players["Ash"]["y"] = forge_tile.y
	rules.players["Ash"]["path"] = []
	rules.players["Ash"]["map"] = WorldRules.TOWN_MAP
	var view: Dictionary = rules.view("Ash")
	world.apply_server_view(view)
	await tree.process_frame
	if not world.prompt_visible() or world.prompt_line().find(forge_name) < 0:
		fail.call("standing at the forge gives no prompt naming the forge: " + world.prompt_line())
	var interaction: Dictionary = world.current_interaction()
	if String(interaction.get("kind", "")) != "forge" or String(interaction.get("action", "")) != "weapons":
		fail.call("the forge prompt does not ask the server weapons view: " + str(interaction))
	rules.players["Ash"]["x"] = 1
	rules.players["Ash"]["y"] = 1
	world.apply_server_view(rules.view("Ash"))
	await tree.process_frame
	if String(world.current_interaction().get("kind", "")) == "forge":
		fail.call("the forge prompt still shows far from the forge")
	world.queue_free()
	await tree.process_frame
	# The connected client opens the panel from the forge action and asks the
	# server for the weapons view.
	rules.players["Ash"]["x"] = forge_tile.x
	rules.players["Ash"]["y"] = forge_tile.y
	var client = ClientScene.instantiate()
	client.address = ""
	client.controls_path = controls_path
	client.settings_path = settings_path
	root.add_child(client)
	await tree.process_frame
	var actions: Array = []
	client.link = func(message: Dictionary) -> void: actions.append(message.duplicate(true))
	client.receive_view(rules.view("Ash"))
	await tree.process_frame
	await tree.process_frame
	client._handle_town_action("interact", InputEventAction.new())
	await tree.process_frame
	var panel = client.weapon_panel()
	if panel == null or not panel.is_open():
		fail.call("the forge action did not open the weapon panel in the connected client")
	elif panel.active_tab() != "forge":
		fail.call("the forge action opened the weapon panel on the wrong tab: " + panel.active_tab())
	var sent_weapons := false
	for raw: Variant in actions:
		if String((raw as Dictionary).get("action", "")) == "weapons":
			sent_weapons = true
	if not sent_weapons:
		fail.call("the forge action did not ask the server for the weapons view")
	if panel != null:
		var panel_lines: String = panel.panel_text()
		var design_name := ""
		for raw: Variant in (rules.view("Ash").get("weapons", {}) as Dictionary).get("designs", []):
			var row: Dictionary = raw
			if bool(row.get("available", false)):
				design_name = String(row.get("name", "")).trim_prefix("PLACEHOLDER:").strip_edges()
				break
		if not design_name.is_empty() and panel_lines.find(design_name) < 0:
			fail.call("the opened forge panel does not show the server design: " + design_name)
	client.queue_free()
	await tree.process_frame


static func _test_pet_house_and_panel(
	root: Node, tree: SceneTree, controls_path: String, settings_path: String, fail: Callable
) -> void:
	var world = World3DScene.instantiate()
	world.controls_path = controls_path
	world.settings_path = settings_path
	root.add_child(world)
	await tree.process_frame
	var pets_data := _json_file("res://world/pets.json")
	var raw_house: Variant = pets_data.get("house", {})
	var house_data: Dictionary = raw_house if typeof(raw_house) == TYPE_DICTIONARY else {}
	var house_tile := Vector2i(int(house_data.get("x", -1)), int(house_data.get("y", -1)))
	var door_tile := Vector2i(int(house_data.get("door_x", -1)), int(house_data.get("door_y", -1)))
	var rules = WorldRules.new()
	if not rules.start(CHAPTER):
		fail.call("the pet 3D check rules did not start: " + str(rules.errors))
		world.queue_free()
		return
	rules.join("Ash", 1)
	rules.players["Ash"]["map"] = "wild"
	rules.players["Ash"]["x"] = house_tile.x
	rules.players["Ash"]["y"] = house_tile.y
	rules.players["Ash"]["path"] = []
	rules.set_pet_seed(19)
	var character = RpgMethod.character(rules.party, String(rules.players["Ash"].get("role", "")))
	var seq := 0
	for attempt in 60:
		seq += 1
		rules.handle("Ash", "pet_capture", {"species": "hearth_hound", "approach": "calm"}, seq)
		if not (rules.pets.ensure_state(character).get("list", []) as Array).is_empty():
			break
	if (rules.pets.ensure_state(character).get("list", []) as Array).is_empty():
		fail.call("the pet 3D check could not create a pet")
		world.queue_free()
		return
	var view: Dictionary = rules.view("Ash")
	world.apply_server_view(view)
	await tree.process_frame
	if world.current_map != String(house_data.get("map", "")):
		fail.call("the pet 3D view did not load the pet house map: " + String(world.current_map))
	world.queue_free()
	await tree.process_frame
	# The wild map carries the pet house with a pen and a door built from pets.json.
	var wild_world = World3DScene.instantiate()
	wild_world.controls_path = controls_path
	wild_world.settings_path = settings_path
	root.add_child(wild_world)
	await tree.process_frame
	wild_world.apply_server_view(view)
	await tree.process_frame
	if wild_world.town == null or wild_world.town.pet_house_node == null:
		fail.call("the 3D wild map has no pet house")
		wild_world.queue_free()
		return
	if wild_world.town.pet_house_tile != house_tile:
		fail.call("the 3D pet house tile does not follow pets.json: " + str(wild_world.town.pet_house_tile))
	if not wild_world.town.map.walkable(house_tile.x, house_tile.y):
		fail.call("the pets.json pet house tile is not walkable wild ground: " + str(house_tile))
	if not wild_world.town.map.walkable(door_tile.x, door_tile.y):
		fail.call("the pets.json pet house door tile is not walkable wild ground: " + str(door_tile))
	var pet_house: Node3D = wild_world.town.pet_house_node
	if pet_house.get_node_or_null("PetHouseWalls") == null:
		fail.call("the 3D pet house has no walls")
	if pet_house.get_node_or_null("PetHouseDoor") == null:
		fail.call("the 3D pet house has no door")
	var pen := pet_house.get_node_or_null("PetPen")
	if pen == null or pen.get_child_count() < 2:
		fail.call("the 3D pet house has no pen")
	var label := pet_house.get_node_or_null("PetHouseLabel") as Label3D
	var house_name := String(house_data.get("name", "")).trim_prefix("PLACEHOLDER:").strip_edges()
	if label == null or label.text != house_name:
		fail.call("the 3D pet house label does not use the name from pets.json")
	# Pets are visible in the world as palette shapes at the server tile.
	if wild_world.pet_count() < 1:
		fail.call("the 3D world does not show the pet from the server view")
	else:
		var pet_node: Node3D = wild_world.pet_nodes.get_child(0)
		if pet_node.get_node_or_null("Body") == null:
			fail.call("the visible pet has no body shape")
		if String(pet_node.get_meta("colour_name", "")).is_empty():
			fail.call("the visible pet has no palette colour")
	var prompt: String = wild_world.prompt_line()
	if not wild_world.prompt_visible() or prompt.find(house_name) < 0:
		fail.call("standing at the pet house gives no prompt naming it: " + prompt)
	var interaction: Dictionary = wild_world.current_interaction()
	if String(interaction.get("kind", "")) != "pet_house" or String(interaction.get("action", "")) != "pets":
		fail.call("the pet house prompt does not ask the server pets view: " + str(interaction))
	# Leave the wild map: the pet house prompt and pet shapes are gone in town.
	rules.players["Ash"]["map"] = "town"
	rules.players["Ash"]["x"] = 11
	rules.players["Ash"]["y"] = 12
	wild_world.apply_server_view(rules.view("Ash"))
	await tree.process_frame
	if String(wild_world.current_interaction().get("kind", "")) == "pet_house":
		fail.call("the pet house prompt still shows in town")
	if wild_world.pet_count() != 0:
		fail.call("wild pets are drawn on the town map")
	wild_world.queue_free()
	await tree.process_frame
	# The connected client opens the pet panel from the pet house action and asks
	# the server for the pets view.
	rules.players["Ash"]["map"] = "wild"
	rules.players["Ash"]["x"] = house_tile.x
	rules.players["Ash"]["y"] = house_tile.y
	var client = ClientScene.instantiate()
	client.address = ""
	client.controls_path = controls_path
	client.settings_path = settings_path
	root.add_child(client)
	await tree.process_frame
	var actions: Array = []
	client.link = func(message: Dictionary) -> void: actions.append(message.duplicate(true))
	client.receive_view(rules.view("Ash"))
	await tree.process_frame
	await tree.process_frame
	client._handle_town_action("interact", InputEventAction.new())
	await tree.process_frame
	var panel = client.pet_panel()
	if panel == null or not panel.is_open():
		fail.call("the pet house action did not open the pet panel in the connected client")
	elif panel.active_tab() != "pets":
		fail.call("the pet house action opened the pet panel on the wrong tab: " + panel.active_tab())
	var sent_pets := false
	for raw: Variant in actions:
		if String((raw as Dictionary).get("action", "")) == "pets":
			sent_pets = true
	if not sent_pets:
		fail.call("the pet house action did not ask the server for the pets view")
	if panel != null:
		var pet_name := String((rules.view("Ash").get("pets", {}) as Dictionary).get("pets", [])[0].get("name", ""))
		if panel.panel_text().find(pet_name) < 0:
			fail.call("the opened pet panel does not show the server pet: " + pet_name)
	client.queue_free()
	await tree.process_frame


static func _test_magic_sites_and_effects(
	root: Node, tree: SceneTree, controls_path: String, settings_path: String, fail: Callable
) -> void:
	var magic_data := _json_file("res://world/magic.json")
	var ways: Array = magic_data.get("ways", []) if typeof(magic_data.get("ways", [])) == TYPE_ARRAY else []
	if ways.size() < 3:
		fail.call("magic.json does not list the three hidden ways for the 3D check")
		return
	var rules = WorldRules.new()
	if not rules.start(CHAPTER):
		fail.call("the magic 3D check rules did not start: " + str(rules.errors))
		return
	rules.now_time = 1000.0
	rules.join("Ash", 1)
	var world = World3DScene.instantiate()
	world.controls_path = controls_path
	world.settings_path = settings_path
	root.add_child(world)
	await tree.process_frame
	# The hidden mark on the shore has its own shape, prompt and action.
	rules.env.set_time(1, 20 * 60)
	rules.players["Ash"]["map"] = "shore"
	rules.players["Ash"]["x"] = 23
	rules.players["Ash"]["y"] = 2
	rules.players["Ash"]["path"] = []
	var shore_view: Dictionary = rules.view("Ash")
	world.apply_server_view(shore_view)
	await tree.process_frame
	if not world.town.magic_site_nodes.has("hidden_mark"):
		fail.call("the 3D shore has no hidden mark site")
	else:
		var mark: Node3D = world.town.magic_site_nodes["hidden_mark"]
		if mark.get_node_or_null("MagicMarkStone") == null or mark.get_node_or_null("MagicMarkRune") == null:
			fail.call("the hidden mark shape has no stone or rune")
	var prompt: String = world.prompt_line()
	if not world.prompt_visible() or prompt.find("Hidden Mark") < 0:
		fail.call("standing at the hidden mark gives no prompt naming it: " + prompt)
	var interaction: Dictionary = world.current_interaction()
	if (
		String(interaction.get("kind", "")) != "magic_site"
		or String(interaction.get("action", "")) != "magic_way"
		or String((interaction.get("payload", {}) as Dictionary).get("way", "")) != "hidden_mark"
	):
		fail.call("the hidden mark prompt does not ask the server magic way: " + str(interaction))
	# The teacher in the wood and the old text in the wild are built too.
	for pair: Array in [
		["wood", Vector2i(2, 16), 12 * 60, "wood_teacher", "Wood Teacher", "MagicTeacherStaff"],
		["wild", Vector2i(2, 16), 22 * 60, "wild_old_text", "Old Text", "MagicTextPages"],
	]:
		rules.env.set_time(1, int(pair[2]))
		rules.players["Ash"]["map"] = String(pair[0])
		rules.players["Ash"]["x"] = (pair[1] as Vector2i).x
		rules.players["Ash"]["y"] = (pair[1] as Vector2i).y
		world.apply_server_view(rules.view("Ash"))
		await tree.process_frame
		var way_id := String(pair[3])
		if not world.town.magic_site_nodes.has(way_id):
			fail.call("the 3D " + String(pair[0]) + " has no magic site " + way_id)
		else:
			var site: Node3D = world.town.magic_site_nodes[way_id]
			if site.get_node_or_null(String(pair[5])) == null:
				fail.call("the 3D " + way_id + " site has no shape " + String(pair[5]))
		var site_prompt: String = world.prompt_line()
		if not world.prompt_visible() or site_prompt.find(String(pair[4])) < 0:
			fail.call("standing at " + way_id + " gives no prompt naming it: " + site_prompt)
	# The client opens the magic panel from the hidden mark action and asks for
	# the magic view.
	rules.env.set_time(1, 20 * 60)
	rules.players["Ash"]["map"] = "shore"
	rules.players["Ash"]["x"] = 23
	rules.players["Ash"]["y"] = 2
	var client = ClientScene.instantiate()
	client.address = ""
	client.controls_path = controls_path
	client.settings_path = settings_path
	root.add_child(client)
	await tree.process_frame
	var actions: Array = []
	client.link = func(message: Dictionary) -> void: actions.append(message.duplicate(true))
	client.receive_view(rules.view("Ash"))
	await tree.process_frame
	await tree.process_frame
	client._handle_town_action("interact", InputEventAction.new())
	await tree.process_frame
	var panel = client.magic_panel()
	if panel == null or not panel.is_open():
		fail.call("the hidden mark action did not open the magic panel in the connected client")
	elif panel.active_tab() != "ways":
		fail.call("the hidden mark action opened the magic panel on the wrong tab: " + panel.active_tab())
	var sent_magic := false
	for raw: Variant in actions:
		if String((raw as Dictionary).get("action", "")) == "magic":
			sent_magic = true
	if not sent_magic:
		fail.call("the hidden mark action did not ask the server for the magic view")
	client.queue_free()
	await tree.process_frame
	# A real server cast of the light spell draws its orb and light in 3D, and
	# they leave when the server spell limit ends.
	var seq := int(rules.players["Ash"].get("seq", 0)) + 1
	rules.handle("Ash", "magic_way", {"way": "hidden_mark"}, seq)
	var role := String(rules.players["Ash"].get("role", ""))
	var character = RpgMethod.character(rules.party, role)
	var state: Dictionary = rules.magic.ensure_state(character)
	var known: Array = state.get("known", [])
	if not known.has("bend_light"):
		known.append("bend_light")
	state["known"] = known
	state["progress"] = {"bend_light": 100}
	state["parts"] = {"bend_light": {"theory": 100, "form": 100, "word": 100, "feel": 100}}
	state["study_time"] = 1000.0
	for seed in range(1, 500):
		rules.set_magic_seed(seed)
		if rules.magic._roll(rules.magic._cast_chance(state)):
			break
	rules.trade.add_items("Ash", ["item-wits"])
	seq += 1
	var cast: Dictionary = rules.handle("Ash", "magic_cast", {"spell": "bend_light"}, seq)
	if String(cast.get("ignored", "")) != "":
		fail.call("the 3D magic check could not cast the light spell: " + String(cast.get("ignored", "")))
	else:
		world.apply_server_view(rules.view("Ash"))
		await tree.process_frame
		if world.magic_effect_count() < 1:
			fail.call("the 3D world draws no active magic effect")
		elif world.magic_nodes.get_child(0).get_node_or_null("LightOrb") == null or world.magic_nodes.get_child(0).get_node_or_null("MagicLight") == null:
			fail.call("the light spell draws no orb or light")
		rules.now_time += 41.0
		rules.advance_world(0.0)
		world.apply_server_view(rules.view("Ash"))
		await tree.process_frame
		if world.magic_effect_count() != 0:
			fail.call("the light effect stayed drawn after the server limit")
	world.queue_free()
	await tree.process_frame


static func _town_view_tile(view: Dictionary) -> Vector2i:
	var you_raw: Variant = view.get("you", null)
	if typeof(you_raw) == TYPE_DICTIONARY:
		var you: Dictionary = you_raw
		return Vector2i(int(you.get("x", -1)), int(you.get("y", -1)))
	return Vector2i(-1, -1)


static func _test_town_actions_and_interior(
	root: Node, tree: SceneTree, controls_path: String, settings_path: String, fail: Callable
) -> void:
	var rules = WorldRules.new()
	if not rules.start(CHAPTER):
		fail.call("the world rules did not start for the town action check: " + str(rules.errors))
		return
	rules.join("Ash", 1)
	var join_view: Dictionary = rules.view("Ash")
	var actions_raw: Variant = join_view.get("town_actions", null)
	if typeof(actions_raw) != TYPE_ARRAY:
		fail.call("the town view has no town_actions array")
		return
	var kinds := {}
	var well_entry := {}
	var sign_entry := {}
	var talk_entry := {}
	var doors: Array = []
	for raw: Variant in actions_raw:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = raw
		var kind := String(entry.get("kind", ""))
		kinds[kind] = int(kinds.get(kind, 0)) + 1
		if kind == "well":
			well_entry = entry
		elif kind == "sign":
			sign_entry = entry
		elif kind == "talk":
			talk_entry = entry
		elif kind == "door":
			doors.append(entry)
	if doors.size() != 2 or int(kinds.get("well", 0)) != 1 or int(kinds.get("sign", 0)) != 1 or int(kinds.get("talk", 0)) != 1:
		fail.call("the town view actions do not cover two doors, one well, one sign and one talk: " + str(kinds))
		return
	var town_map = rules._map_of("town")
	if Vector2i(int(well_entry.get("x", -1)), int(well_entry.get("y", -1))) != town_map.mark:
		fail.call("the well action is not on the square marker tile")
	if Vector2i(int(sign_entry.get("x", -1)), int(sign_entry.get("y", -1))) != Vector2i(15, 11):
		fail.call("the sign action is not on the town map sign tile")
	for raw: Variant in doors:
		var door: Dictionary = raw
		var door_tile := Vector2i(int(door.get("x", -1)), int(door.get("y", -1)))
		if town_map.tile_at(door_tile.x, door_tile.y) != "door":
			fail.call("a door action is not on a town map door tile: " + str(door_tile))
	var talk_tile := Vector2i(int(talk_entry.get("x", -1)), int(talk_entry.get("y", -1)))
	if not town_map.walkable(talk_tile.x, talk_tile.y):
		fail.call("the townsperson tile is not walkable: " + str(talk_tile))
	if int(join_view.get("town_action_radius", 0)) <= 0:
		fail.call("the town view has no positive town_action_radius")

	# Out of reach: every town action is refused by the server and changes nothing.
	rules.players["Ash"]["x"] = 1
	rules.players["Ash"]["y"] = 1
	var role := String(rules.players["Ash"]["role"])
	var full: int = rules._full_health("Ash")
	var low := maxi(0, full - 3)
	rules.party["health"][role] = low
	var seq := 0
	for case: Dictionary in [
		{"action": "town_talk", "payload": {}, "line": "too far to talk"},
		{"action": "town_drink", "payload": {}, "line": "too far to drink"},
		{"action": "town_read_sign", "payload": {}, "line": "too far to read the sign"},
		{"action": "town_enter", "payload": {"door": "town_door_1"}, "line": "too far to enter"},
		{"action": "town_leave", "payload": {}, "line": "that is not on this map"},
	]:
		seq += 1
		var refused: Dictionary = rules.handle("Ash", String(case["action"]), case["payload"], seq)
		if String(refused.get("ignored", "")) != String(case["line"]):
			fail.call(
				"the server did not refuse "
				+ String(case["action"])
				+ " out of reach: "
				+ str(refused.get("ignored", ""))
			)
	if int(rules._health_of("Ash")) != low:
		fail.call("an out-of-reach drink changed health")
	if rules._map_of_player("Ash") != "town":
		fail.call("an out-of-reach enter changed the map")

	# Prompt shows in range with the keyboard key and hides out of range.
	var world = World3DScene.instantiate()
	world.controls_path = controls_path
	world.settings_path = settings_path
	root.add_child(world)
	await tree.process_frame
	rules.players["Ash"]["x"] = talk_tile.x
	rules.players["Ash"]["y"] = talk_tile.y
	var near_view: Dictionary = rules.view("Ash")
	world.apply_server_view(near_view)
	await tree.process_frame
	if not world.prompt_visible():
		fail.call("the town prompt is not shown in range of the townsperson")
	elif world.prompt_line().find("E: Talk to Townsperson 1") < 0:
		fail.call("the keyboard prompt is wrong: " + world.prompt_line())
	var near_choice: Dictionary = world.current_interaction()
	if String(near_choice.get("action", "")) != "town_talk":
		fail.call("the prompt in range does not name town_talk: " + str(near_choice))
	rules.players["Ash"]["x"] = 1
	rules.players["Ash"]["y"] = 1
	world.apply_server_view(rules.view("Ash"))
	await tree.process_frame
	if world.prompt_visible() or not world.prompt_line().is_empty():
		fail.call("the town prompt is still shown out of range: " + world.prompt_line())
	if not world.current_interaction().is_empty():
		fail.call("the town interaction is still set out of range")
	# Rebinding and the controller button show in the prompt.
	world.controls.set_binding("interact", "keyboard", {"kind": "key", "code": KEY_Q}, true)
	world.controls.active_device = "keyboard"
	rules.players["Ash"]["x"] = talk_tile.x
	rules.players["Ash"]["y"] = talk_tile.y
	world.apply_server_view(rules.view("Ash"))
	await tree.process_frame
	if world.prompt_line().find("Q: Talk to Townsperson 1") < 0:
		fail.call("the prompt did not follow the rebound key: " + world.prompt_line())
	world.controls.active_device = "controller"
	world.apply_server_view(rules.view("Ash"))
	await tree.process_frame
	if world.prompt_line().find("A: Talk to Townsperson 1") < 0:
		fail.call("the prompt did not show the controller button: " + world.prompt_line())
	world.controls.reset_action("interact")
	world.controls.active_device = "keyboard"
	if world.town_actors == null or world.town_actors.get_child_count() != 1:
		fail.call("the 3D town did not place one townsperson figure near the square")
	world.queue_free()
	await tree.process_frame

	# Connected client: the interact key sends the prompt action to the server
	# and the client shows the server answer line.
	var client = ClientScene.instantiate()
	client.address = ""
	client.controls_path = controls_path
	client.settings_path = settings_path
	root.add_child(client)
	await tree.process_frame
	var sent: Array = []
	client.link = func(message: Dictionary) -> void: sent.append(message)
	client.receive_view(rules.view("Ash"))
	await tree.process_frame
	client._handle_town_action("interact", InputEventAction.new())
	if sent.is_empty():
		fail.call("the client interact key sent nothing in the 3D town")
	elif String((sent[-1] as Dictionary).get("action", "")) != "town_talk":
		fail.call("the client interact key did not send town_talk: " + str(sent[-1]))
	client.queue_free()
	await tree.process_frame

	# Talk: the server answers from the data by name and time of day.
	var expected_lines: Dictionary = rules.town_actions.lines_by_period
	for hour: int in [7, 13, 19, 23]:
		var period: String = rules.town_actions.period_at(hour * 60)
		rules.env.set_total_minutes(1 * 1440 + hour * 60 + 10)
		seq += 1
		var talked: Dictionary = rules.handle("Ash", "town_talk", {}, seq)
		if String(talked.get("ignored", "")) != "":
			fail.call("the server refused town_talk in range: " + str(talked.get("ignored", "")))
			continue
		var talk_line := String((talked["view"] as Dictionary).get("line", ""))
		if not (expected_lines.get(period, []) as Array).has(talk_line):
			fail.call(
				"the talk line is not from the " + period + " data: " + talk_line
			)

	# Sign: the line names the town and the square marker tile.
	rules.players["Ash"]["x"] = 15
	rules.players["Ash"]["y"] = 12
	seq += 1
	var read: Dictionary = rules.handle("Ash", "town_read_sign", {}, seq)
	var sign_line := String((read["view"] as Dictionary).get("line", ""))
	if String(read.get("ignored", "")) != "":
		fail.call("the server refused town_read_sign in range: " + str(read.get("ignored", "")))
	elif sign_line.find("PLACEHOLDER: Town") < 0 or sign_line.find("square marker") < 0 or sign_line.find("16, 13") < 0:
		fail.call("the sign line does not name the town and square marker: " + sign_line)

	# Drink: restores a little health, then holds the server cooldown.
	rules.players["Ash"]["x"] = 16
	rules.players["Ash"]["y"] = 13
	rules.party["health"][role] = low
	seq += 1
	var drank: Dictionary = rules.handle("Ash", "town_drink", {}, seq)
	if String(drank.get("ignored", "")) != "":
		fail.call("the server refused town_drink in range: " + str(drank.get("ignored", "")))
	var after_drink: int = rules._health_of("Ash")
	if after_drink <= low:
		fail.call("drinking at the well did not restore health: " + str(after_drink))
	rules.party["health"][role] = low
	seq += 1
	var too_soon: Dictionary = rules.handle("Ash", "town_drink", {}, seq)
	if String(too_soon.get("ignored", "")) != "the well needs a moment":
		fail.call("the well cooldown did not refuse a second drink: " + str(too_soon.get("ignored", "")))
	if int(rules._health_of("Ash")) != low:
		fail.call("a refused second drink changed health")
	var now_minutes: int = int(rules.env.total_minutes())
	rules.env.set_total_minutes(now_minutes + rules.town_actions.well_cooldown)
	seq += 1
	var drank_again: Dictionary = rules.handle("Ash", "town_drink", {}, seq)
	if String(drank_again.get("ignored", "")) != "":
		fail.call("the well did not allow a drink after the cooldown: " + str(drank_again.get("ignored", "")))
	if int(rules._health_of("Ash")) <= low:
		fail.call("the drink after the cooldown did not restore health")

	# Enter a building: the interior room loads, walking works inside, and the
	# door back returns the player to the street beside the used door.
	rules.players["Ash"]["x"] = 9
	rules.players["Ash"]["y"] = 11
	seq += 1
	var entered: Dictionary = rules.handle("Ash", "town_enter", {"door": "town_door_1"}, seq)
	var inside_view: Dictionary = entered.get("view", {})
	if String(entered.get("ignored", "")) != "":
		fail.call("the server refused town_enter in range: " + str(entered.get("ignored", "")))
	elif String(inside_view.get("map", "")) != "interior":
		fail.call("town_enter did not move the player into the interior room: " + str(inside_view.get("map", "")))
	elif _town_view_tile(inside_view) != Vector2i(4, 2):
		fail.call("town_enter did not use the interior enter tile: " + str(_town_view_tile(inside_view)))
	var inside_actions: Variant = inside_view.get("town_actions", null)
	var has_exit := false
	if typeof(inside_actions) == TYPE_ARRAY:
		for raw: Variant in inside_actions:
			if typeof(raw) == TYPE_DICTIONARY and String((raw as Dictionary).get("kind", "")) == "exit":
				has_exit = true
	if not has_exit:
		fail.call("the interior view has no door back action")
	if rules._map_of_player("Ash") != "interior" or rules._map_of("interior") == null:
		fail.call("the interior map did not load on the server")
	seq += 1
	var inside_walk: Dictionary = rules.handle("Ash", "walk", {"to": {"x": 4, "y": 4}}, seq)
	if String(inside_walk.get("ignored", "")) != "":
		fail.call("walking inside the interior room was refused: " + str(inside_walk.get("ignored", "")))
	for _step in 4:
		rules.step()
	if _town_view_tile(rules.view("Ash")) != Vector2i(4, 4):
		fail.call("the player did not walk inside the interior room: " + str(_town_view_tile(rules.view("Ash"))))
	rules.players["Ash"]["x"] = 4
	rules.players["Ash"]["y"] = 7
	seq += 1
	var far_exit: Dictionary = rules.handle("Ash", "town_leave", {}, seq)
	if String(far_exit.get("ignored", "")) != "too far to leave":
		fail.call("town_leave out of reach was not refused: " + str(far_exit.get("ignored", "")))
	if rules._map_of_player("Ash") != "interior":
		fail.call("a refused town_leave changed the map")
	rules.players["Ash"]["x"] = 4
	rules.players["Ash"]["y"] = 2
	seq += 1
	var left: Dictionary = rules.handle("Ash", "town_leave", {}, seq)
	var street_view: Dictionary = left.get("view", {})
	if String(left.get("ignored", "")) != "":
		fail.call("the server refused town_leave in range: " + str(left.get("ignored", "")))
	elif String(street_view.get("map", "")) != "town":
		fail.call("town_leave did not return the player to town: " + str(street_view.get("map", "")))
	elif _town_view_tile(street_view) != Vector2i(9, 11):
		fail.call("town_leave did not return beside the used door: " + str(_town_view_tile(street_view)))
	if town_map != null and not town_map.walkable(_town_view_tile(street_view).x, _town_view_tile(street_view).y):
		fail.call("town_leave returned the player to a blocked street tile")
	if String(street_view.get("line", "")).find("street") < 0:
		fail.call("town_leave has no plain street answer line: " + String(street_view.get("line", "")))


## Reads the shore from the real server view and checks that the 3D side draws
## only what the server data says: the shore map tiles and water edge, the
## landmark from interactives.json, its discovery prompt and found state, the
## gate and lever open and closed states, the rest tiles, the exit arches and
## the trip back to town. Every id, label and tile comes from the data files,
## so a rename on the server side changes the check inputs.
static func _test_shore_3d_from_server_data(
	root: Node, tree: SceneTree, controls_path: String, settings_path: String, fail: Callable
) -> void:
	var areas_data := _json_file("res://world/areas.json")
	var interactive_data := _json_file("res://world/interactives.json")
	var town_exit := _exit_to(areas_data, "town", "shore")
	var shore_exits := _exits_for(areas_data, "shore")
	var stone := _interactive_of(interactive_data, "shore", "landmark")
	var gate := _interactive_of(interactive_data, "shore", "gate")
	var lever := _interactive_of(interactive_data, "shore", "lever")
	if town_exit.is_empty() or shore_exits.is_empty() or stone.is_empty() or gate.is_empty() or lever.is_empty():
		fail.call("the server data has no shore exit, stone, gate or lever for the 3D check")
		return
	var expected_shore = MapLoader.new()
	if not expected_shore.load_file("res://world/maps/shore.txt"):
		fail.call("the shore map data did not load: " + str(expected_shore.errors))
		return
	var rules = WorldRules.new()
	if not rules.start(CHAPTER):
		fail.call("the world rules did not start for the shore 3D check: " + str(rules.errors))
		return
	rules.join("Ash", 1)
	var world = World3DScene.instantiate()
	world.controls_path = controls_path
	world.settings_path = settings_path
	root.add_child(world)
	await tree.process_frame
	world.apply_server_view(rules.view("Ash"))
	await tree.process_frame
	var town_map = MapLoader.new()
	town_map.load_file(TOWN_MAP)
	if world.town.rest_tile != town_map.rest or world.town.rest_marker == null:
		fail.call("the town rest marker does not follow the town map rest tile")
	if world.town.theme_ground_colour != Town3D.TOWN_GROUND_COLOUR:
		fail.call("the town ground colour drifted from the plain town ground")
	var town_exit_built := false
	for raw: Variant in world.town.exit_nodes:
		var built: Dictionary = raw
		if int((built["tile"] as Vector2i).x) == int(town_exit["x"]) and int((built["tile"] as Vector2i).y) == int(town_exit["y"]) and String(built["to"]) == "shore":
			town_exit_built = true
	if not town_exit_built:
		fail.call("the 3D town has no exit arch on the town exit to the shore")
	if not rules._travel_exit("Ash", "town", town_exit):
		fail.call("the server did not travel from town to the shore")
		world.queue_free()
		await tree.process_frame
		return
	var shore_view: Dictionary = rules.view("Ash")
	if String(shore_view.get("map", "")) != "shore":
		fail.call("the server view did not move to the shore: " + str(shore_view.get("map", "")))
	world.apply_server_view(shore_view)
	await tree.process_frame
	if world.current_map != "shore" or world.town.map_id != "shore" or String(world.town.map.name) != "shore":
		fail.call("the 3D world did not build the shore map: " + world.current_map)
	for tile_name: String in ["water", "grass", "ground"]:
		if world.town.map.count(tile_name) != expected_shore.count(tile_name):
			fail.call("the 3D shore tile count drifted for " + tile_name)
	if world.town.get_node_or_null("GroundTiles/Tiles_water") == null:
		fail.call("the 3D shore has no water tile batch")
	if world.town.get_node_or_null("GroundTiles/Tiles_sand") == null:
		fail.call("the 3D shore has no sand tile batch along the water")
	if world.town.get_node_or_null("ShoreRocks") == null or world.town.shore_rock_count <= 0:
		fail.call("the 3D shore has no rock outcrops at the water edge")
	if world.town.theme_ground_colour == Town3D.TOWN_GROUND_COLOUR:
		fail.call("the 3D shore ground colour is the same as the town ground")
	if world.ground_mesh.get_active_material(0) is StandardMaterial3D:
		var ground_mat := world.ground_mesh.get_active_material(0) as StandardMaterial3D
		if ground_mat.albedo_color == Town3D.TOWN_GROUND_COLOUR:
			fail.call("the 3D ground plane kept the town green on the shore")
	else:
		fail.call("the 3D ground plane has no material on the shore")
	var stone_id := String(stone.get("id", ""))
	var stone_tile := Vector2i(int(stone.get("x", -1)), int(stone.get("y", -1)))
	var gate_id := String(gate.get("id", ""))
	var gate_tile := Vector2i(int(gate.get("x", -1)), int(gate.get("y", -1)))
	var lever_id := String(lever.get("id", ""))
	var lever_tile := Vector2i(int(lever.get("x", -1)), int(lever.get("y", -1)))
	if not world.town.interactive_nodes.has(stone_id):
		fail.call("the 3D shore did not build the landmark from interactives.json: " + stone_id)
	else:
		var stone_node: Node3D = world.town.interactive_nodes[stone_id]
		var monolith := stone_node.get_node_or_null("Stone/Monolith") as MeshInstance3D
		if monolith == null or not monolith.mesh is CylinderMesh:
			fail.call("the standing stone has no tall monolith mesh")
		elif (monolith.mesh as CylinderMesh).height < 2.5:
			fail.call("the standing stone is too short to read: " + str((monolith.mesh as CylinderMesh).height))
		if String(stone_node.get_meta("label", "")) != String(stone.get("label", "")):
			fail.call("the standing stone label does not follow interactives.json")
		var expected_pos: Vector3 = world.tile_to_world(stone_tile)
		expected_pos.y = 0.0
		if stone_node.position.distance_to(expected_pos) > 0.05:
			fail.call("the standing stone is not on its server tile: " + str(stone_node.position))
		var glow_before := stone_node.get_node_or_null("Stone/RuneGlow") as OmniLight3D
		if glow_before == null:
			fail.call("the standing stone has no rune glow light")
		elif glow_before.light_energy > 0.01:
			fail.call("the standing stone rune glow starts lit before the discovery")
	# Stand next to the stone and use the existing prompt and server action.
	var near_stone := _walkable_near_only(expected_shore, stone_tile, [lever_tile, gate_tile])
	if near_stone.x < 0:
		fail.call("no walkable tile beside the standing stone")
	rules.players["Ash"]["x"] = near_stone.x
	rules.players["Ash"]["y"] = near_stone.y
	world.apply_server_view(rules.view("Ash"))
	await tree.process_frame
	var stone_plain := String(stone.get("label", "")).trim_prefix("PLACEHOLDER:").strip_edges()
	if not world.prompt_visible():
		fail.call("the standing stone has no action prompt in reach")
	elif world.prompt_line().find("E: Examine the " + stone_plain) < 0:
		fail.call("the standing stone prompt is wrong: " + world.prompt_line())
	var stone_choice: Dictionary = world.current_interaction()
	if String(stone_choice.get("action", "")) != "use_interactive" or String((stone_choice.get("payload", {}) as Dictionary).get("id", "")) != stone_id:
		fail.call("the standing stone prompt does not send the server interactive action: " + str(stone_choice))
	var effect: Dictionary = stone.get("effect", {}) if typeof(stone.get("effect")) == TYPE_DICTIONARY else {}
	var discovery_id := String(effect.get("discovery", ""))
	var before_energy: float = world.town.landmark_rune_energy(stone_id)
	var used: Dictionary = rules.handle(
		"Ash", String(stone_choice.get("action", "")), stone_choice.get("payload", {}), 1
	)
	if String(used.get("ignored", "")) != "" or not bool(used.get("changed", false)):
		fail.call("the server did not accept the standing stone action from the 3D prompt: " + str(used.get("ignored", "")))
	var found_view: Dictionary = used.get("view", {})
	if String(found_view.get("line", "")) != String(stone.get("description", "")):
		fail.call("the stone answer line is not the discovery description: " + String(found_view.get("line", "")))
	world.apply_server_view(found_view)
	await tree.process_frame
	if float(world.town.landmark_rune_energy(stone_id)) <= before_energy:
		fail.call("the standing stone rune did not glow after the discovery")
	if world.town.interactive_nodes.has(stone_id):
		var stone_after: Node3D = world.town.interactive_nodes[stone_id]
		var glow_after := stone_after.get_node_or_null("Stone/RuneGlow") as OmniLight3D
		if glow_after == null or glow_after.light_energy <= 0.01:
			fail.call("the standing stone rune light did not turn on after the discovery")
		if not bool(stone_after.get_meta("found", false)):
			fail.call("the standing stone node did not record its found state")
	var repeated: Dictionary = rules.handle(
		"Ash", String(stone_choice.get("action", "")), stone_choice.get("payload", {}), 2
	)
	if bool(repeated.get("changed", false)):
		fail.call("the second look at the standing stone changed state again")
	if String(repeated.get("ignored", "")) != "" and String(repeated.get("ignored", "")) != String(stone.get("description", "")):
		fail.call("the second look gave an unexpected line: " + str(repeated.get("ignored", "")))
	var rows_raw: Variant = (repeated.get("view", {}) as Dictionary).get("discoveries", {})
	var seen_rows := 0
	if typeof(rows_raw) == TYPE_DICTIONARY:
		var rows: Variant = (rows_raw as Dictionary).get("rows", [])
		if typeof(rows) == TYPE_ARRAY:
			for raw_row: Variant in rows:
				if typeof(raw_row) == TYPE_DICTIONARY and String((raw_row as Dictionary).get("kind", "")) == discovery_id:
					seen_rows += 1
	if seen_rows != 1:
		fail.call("the discoveries view does not hold one stone row: " + str(seen_rows))
	# Far from the stone: the prompt hides and the action is not offered.
	var far_tile := _walkable_near(expected_shore, Vector2i(1, 1))
	rules.players["Ash"]["x"] = far_tile.x
	rules.players["Ash"]["y"] = far_tile.y
	world.apply_server_view(rules.view("Ash"))
	await tree.process_frame
	if String(world.current_interaction().get("id", "")) == stone_id:
		fail.call("the standing stone is still offered far away")
	elif world.prompt_line().find(stone_plain) >= 0:
		fail.call("the standing stone prompt is still shown far away: " + world.prompt_line())
	# Gate and lever open and closed states follow the server view.
	if not world.town.interactive_nodes.has(gate_id) or not world.town.interactive_nodes.has(lever_id):
		fail.call("the 3D shore did not build the gate or lever from interactives.json")
	else:
		var gate_bars := (world.town.interactive_nodes[gate_id] as Node3D).get_node_or_null("Bars") as Node3D
		var lever_handle := (world.town.interactive_nodes[lever_id] as Node3D).get_node_or_null("Handle") as Node3D
		if gate_bars == null or lever_handle == null:
			fail.call("the gate or lever has no moving part")
		else:
			var near_gate := _walkable_near_only(expected_shore, gate_tile, [stone_tile, lever_tile])
			rules.players["Ash"]["x"] = near_gate.x
			rules.players["Ash"]["y"] = near_gate.y
			world.apply_server_view(rules.view("Ash"))
			await tree.process_frame
			if world.town.interactive_is_open(gate_id):
				fail.call("the shore gate starts open in the 3D view")
			if absf(gate_bars.rotation_degrees.y) > 0.1:
				fail.call("the closed gate bars are not in the closed position")
			if world.prompt_line().find(String(gate.get("label", "")).trim_prefix("PLACEHOLDER:").strip_edges()) < 0:
				fail.call("the gate prompt does not name the gate from the data: " + world.prompt_line())
			var opened: Dictionary = rules.handle("Ash", "use_interactive", {"id": gate_id}, 3)
			world.apply_server_view(opened.get("view", {}))
			await tree.process_frame
			if not world.town.interactive_is_open(gate_id) or absf(gate_bars.rotation_degrees.y) < 10.0:
				fail.call("the open gate state did not reach the 3D gate")
			var closed: Dictionary = rules.handle("Ash", "use_interactive", {"id": gate_id}, 4)
			world.apply_server_view(closed.get("view", {}))
			await tree.process_frame
			if world.town.interactive_is_open(gate_id) or absf(gate_bars.rotation_degrees.y) > 0.1:
				fail.call("the closed gate state did not return to the 3D gate")
			var near_lever := _walkable_near_only(expected_shore, lever_tile, [stone_tile])
			rules.players["Ash"]["x"] = near_lever.x
			rules.players["Ash"]["y"] = near_lever.y
			world.apply_server_view(rules.view("Ash"))
			await tree.process_frame
			var lever_start := bool((lever.get("effect", {}) as Dictionary).get("starts_open", false)) if typeof(lever.get("effect")) == TYPE_DICTIONARY else false
			if world.town.interactive_is_open(lever_id) != lever_start:
				fail.call("the lever state did not follow interactives.json starts_open")
			var lever_used: Dictionary = rules.handle("Ash", "use_interactive", {"id": lever_id}, 5)
			world.apply_server_view(lever_used.get("view", {}))
			await tree.process_frame
			if world.town.interactive_is_open(lever_id) == lever_start:
				fail.call("using the lever did not change the 3D lever state")
			if world.town.interactive_is_open(lever_id) and lever_handle.rotation_degrees.z < 0.0:
				fail.call("the open lever handle is not tilted open")
			if not world.town.interactive_is_open(lever_id) and lever_handle.rotation_degrees.z > 0.0:
				fail.call("the closed lever handle is not tilted closed")
	# Rest spot, exits and the route back to town come from the map and areas data.
	if world.town.rest_tile != expected_shore.rest or world.town.rest_marker == null:
		fail.call("the shore rest marker does not follow the map rest tile")
	elif String(world.town.rest_marker.name) != "RestMarker_%d_%d" % [expected_shore.rest.x, expected_shore.rest.y]:
		fail.call("the shore rest marker is on the wrong tile: " + String(world.town.rest_marker.name))
	if world.town.rest_marker != null and world.town.rest_marker.get_node_or_null("Pillow") == null:
		fail.call("the shore rest marker has no bed parts")
	if world.town.exit_nodes.size() != shore_exits.size():
		fail.call("the shore exit arches do not match areas.json: " + str(world.town.exit_nodes.size()))
	for raw: Variant in shore_exits:
		var exit: Dictionary = raw
		var exit_tile := Vector2i(int(exit.get("x", -1)), int(exit.get("y", -1)))
		var to_id := String(exit.get("to", ""))
		var found_exit := false
		for raw_built: Variant in world.town.exit_nodes:
			var built: Dictionary = raw_built
			if built["tile"] == exit_tile and String(built["to"]) == to_id:
				found_exit = true
				var exit_label := (built["node"] as Node3D).get_node_or_null("ExitLabel") as Label3D
				if exit_label == null or exit_label.text != "To " + _area_name(areas_data, to_id):
					fail.call("the exit arch label does not follow areas.json for " + to_id)
		if not found_exit:
			fail.call("the 3D shore has no exit arch for " + to_id + " at " + str(exit_tile))
	var back_exit := _exit_to(areas_data, "shore", "town")
	if back_exit.is_empty() or not rules._travel_exit("Ash", "shore", back_exit):
		fail.call("the server did not travel from the shore back to town")
	else:
		world.apply_server_view(rules.view("Ash"))
		await tree.process_frame
		if world.current_map != "town" or String(world.town.map.name) != "town":
			fail.call("the 3D world did not return to the town map from the shore")
		if world.town.theme_ground_colour != Town3D.TOWN_GROUND_COLOUR:
			fail.call("the 3D ground colour did not return to the town ground")
	world.queue_free()
	await tree.process_frame


static func _json_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		return {}
	if typeof(json.data) != TYPE_DICTIONARY:
		return {}
	return json.data as Dictionary


static func _exits_for(areas_data: Dictionary, map_id: String) -> Array:
	var raw_areas: Variant = areas_data.get("areas", [])
	if typeof(raw_areas) != TYPE_ARRAY:
		return []
	for raw: Variant in raw_areas:
		if typeof(raw) == TYPE_DICTIONARY and String((raw as Dictionary).get("id", "")) == map_id:
			var raw_exits: Variant = (raw as Dictionary).get("exits", [])
			if typeof(raw_exits) == TYPE_ARRAY:
				return raw_exits
	return []


static func _exit_to(areas_data: Dictionary, from_id: String, to_id: String) -> Dictionary:
	for raw: Variant in _exits_for(areas_data, from_id):
		if typeof(raw) == TYPE_DICTIONARY and String((raw as Dictionary).get("to", "")) == to_id:
			return raw
	return {}


static func _area_name(areas_data: Dictionary, map_id: String) -> String:
	var raw_areas: Variant = areas_data.get("areas", [])
	if typeof(raw_areas) == TYPE_ARRAY:
		for raw: Variant in raw_areas:
			if typeof(raw) == TYPE_DICTIONARY and String((raw as Dictionary).get("id", "")) == map_id:
				return String((raw as Dictionary).get("name", map_id)).trim_prefix("PLACEHOLDER:").strip_edges()
	return map_id


static func _interactive_of(data: Dictionary, map_id: String, kind: String) -> Dictionary:
	var raw_entries: Variant = data.get("interactives", [])
	if typeof(raw_entries) != TYPE_ARRAY:
		return {}
	for raw: Variant in raw_entries:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = raw
		if String(entry.get("map", "")) == map_id and String(entry.get("kind", "")) == kind:
			return entry
	return {}


## The first walkable neighbour of a tile in a fixed order, or (-1, -1).
static func _walkable_near(map, tile: Vector2i) -> Vector2i:
	for step: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var next := tile + step
		if map.walkable(next.x, next.y):
			return next
	return Vector2i(-1, -1)


## The first walkable neighbour that is the nearest object to the prompt: no
## other interactive tile is as close or closer. Keeps the prompt check about
## the target object even when two objects stand side by side.
static func _walkable_near_only(map, tile: Vector2i, others: Array) -> Vector2i:
	for step: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var next := tile + step
		if not map.walkable(next.x, next.y):
			continue
		var clear := true
		for raw: Variant in others:
			var other: Vector2i = raw
			if absi(other.x - next.x) + absi(other.y - next.y) <= 1:
				clear = false
				break
		if clear:
			return next
	return Vector2i(-1, -1)


## Opens the Settings screen and the manual inside the real 3D world, through
## the Open settings and Open manual actions and the Manual button, and finds
## their controls. It also proves the Display and Quality settings change only
## the client camera and viewport.
static func _test_settings_and_manual_in_world(
	root: Node, tree: SceneTree, fail: Callable
) -> void:
	var controls_path := _temp_path("ui_controls")
	var settings_path := _temp_path("ui_settings")
	_remove_file(controls_path)
	_remove_file(settings_path)
	var world = World3DScene.instantiate()
	world.controls_path = controls_path
	world.settings_path = settings_path
	root.add_child(world)
	await tree.process_frame
	if world.settings_open():
		fail.call("the Settings screen starts open")
	if world.manual_open():
		fail.call("the manual starts open")
	# The Open settings key in town opens the Settings screen.
	var key_o := InputEventKey.new()
	key_o.keycode = KEY_O
	key_o.pressed = true
	world._unhandled_input(key_o)
	if not world.settings_open() or world.settings_screen == null:
		fail.call("the Open settings key did not open Settings in the 3D world")
	else:
		var screen = world.settings_screen
		if screen.active_tab() != "Controls":
			fail.call("Settings did not open on its Controls tab in the world")
		for wanted: String in [
			"move_up", "attack", "pick", "interact", "inventory", "chat", "options", "manual"
		]:
			if screen.action_row(wanted) == null:
				fail.call("the in-world Settings Controls tab has no row for " + wanted)
		screen.tab_button("Display").pressed.emit()
		for setting_id: String in ["interface_scale", "window_mode", "vsync", "render_distance"]:
			if screen.setting_control(setting_id) == null:
				fail.call("the in-world Settings Display tab has no control for " + setting_id)
		screen.tab_button("Quality").pressed.emit()
		for key: String in ["low", "normal", "high"]:
			if screen.preset_button(key) == null:
				fail.call("the in-world Settings Quality tab has no preset button: " + key)
		if screen.shadows_toggle() == null:
			fail.call("the in-world Settings Quality tab has no advanced shadows toggle")
		screen.tab_button("Server").pressed.emit()
		if screen.server_text().find("Protocol: ") < 0:
			fail.call("the in-world Settings Server tab has no protocol text")
		# The Manual button opens the manual and its controls are on screen.
		screen.manual_button().pressed.emit()
		if not world.manual_open():
			fail.call("the Settings Manual button did not open the manual in the world")
		var manual = world.manual_panel()
		if manual.scroll_container() == null:
			fail.call("the in-world manual has no scroll container")
		if manual.close_button() == null:
			fail.call("the in-world manual has no Close button")
		if manual.action_line("manual") == null or manual.action_line("options") == null:
			fail.call("the in-world manual does not list the Open manual and Open settings actions")
		manual.close_button().pressed.emit()
		if world.manual_open():
			fail.call("the manual Close button did not close the manual in the world")
		# The Open manual key and the gamepad button open and close the manual.
		screen._input(key_o)
		if world.settings_open():
			fail.call("the second Open settings press did not close Settings in the world")
		var key_f1 := InputEventKey.new()
		key_f1.keycode = KEY_F1
		key_f1.pressed = true
		world._unhandled_input(key_f1)
		if not world.manual_open():
			fail.call("the Open manual key did not open the manual in the 3D world")
		manual.close_button().pressed.emit()
		world.settings_screen.close()
		var pad_start := InputEventJoypadButton.new()
		pad_start.button_index = JOY_BUTTON_START
		pad_start.pressed = true
		world._unhandled_input(pad_start)
		if not world.settings_open():
			fail.call("the gamepad Start button did not open Settings in the 3D world")
		world.settings_screen.close()
		var pad_guide := InputEventJoypadButton.new()
		pad_guide.button_index = JOY_BUTTON_MISC1
		pad_guide.pressed = true
		world._unhandled_input(pad_guide)
		if not world.manual_open():
			fail.call("the gamepad Share button did not open the manual in the 3D world")
		world.settings_screen.close()
		# A setting changes only what the client draws.
		world.settings.set_value("render_distance", "near")
		if not is_equal_approx(world.camera.far, 45.0):
			fail.call("Render distance Near did not shorten the camera far plane: " + str(world.camera.far))
		world.settings.set_value("render_distance", "far")
		if not is_equal_approx(world.camera.far, 180.0):
			fail.call("Render distance Far did not lengthen the camera far plane: " + str(world.camera.far))
		world.settings.set_value("quality", "low")
		if world.sun.shadow_enabled:
			fail.call("the Low quality preset left shadows on")
		world.settings.set_value("quality", "high")
		if not world.sun.shadow_enabled:
			fail.call("the High quality preset did not turn shadows on")
		if world.get_viewport().msaa_3d != Viewport.MSAA_4X:
			fail.call("the High quality preset did not set 4x anti-aliasing")
	world.queue_free()
	await tree.process_frame
	_remove_file(controls_path)
	_remove_file(settings_path)


static func _test_main_scene_opens_the_3d_world(fail: Callable) -> void:
	var main_source := FileAccess.get_file_as_string("res://main.gd")
	if main_source.find("res://world3d/world_3d.tscn") < 0:
		fail.call("main.gd does not load the 3D world scene")
	if main_source.find("add_child") < 0:
		fail.call("main.gd does not add the 3D world scene to the game")
	var project := FileAccess.get_file_as_string("res://project.godot")
	if project.find("Unacceptable Online") < 0:
		fail.call("the project title is not Unacceptable Online")


static func _test_manual_lists_the_3d_setup(fail: Callable) -> void:
	var guide := FileAccess.get_file_as_string(
		ProjectSettings.globalize_path("res://").path_join("../docs/PLAY-GUIDE.md").simplify_path()
	)
	for phrase: String in [
		"3D world",
		"third-person camera",
		"3D player body",
		"Camera distance",
		"rebind",
		"game/art3d/README.md",
		"What you should see",
		"connected play",
		"placeholder body and ground",
		"60 by 60 metres",
		"7.3 metres",
		"75 degrees",
		"See the 3D world",
		"docs/screenshots/3d",
		"3d-world-default.png",
		"3d-world-two-players.png",
		"3d-town-square-low.png",
		"3d-town-street-side.png",
		"3d-town-rooftops-high.png",
		"3d-town-two-players-street.png",
		"3d-town-night.png",
		"3d-town-wall-corner.png",
		"3d-town-prompt-square.png",
		"3d-town-interior.png",
		"3d-town-training-yard.png",
		"3d-town-training-combat-log.png",
		"3d-town-skills-panel.png",
		"3d-settings-controls.png",
		"3d-settings-display.png",
		"3d-manual.png",
		"3d-shore-arrival.png",
		"3d-shore-stone-close.png",
		"3d-shore-rest.png",
		"3d-shore-gate-closed.png",
		"3d-shore-gate-open.png",
		"3d-shore-stone-found.png",
		"3d-shore-back-to-town.png",
		"3d-forge-in-town.png",
		"3d-forge-close.png",
		"3d-forge-view-parts.png",
		"3d-forge-weapon-panel.png",
		"3d-forge-traits.png",
		"3d-forge-enhance.png",
		"3d-forge-harden.png",
		"3d-forge-law-refusal.png",
		"3d-pet-house.png",
		"3d-pet-panel.png",
		"3d-pet-tame.png",
		"3d-pet-capture.png",
		"3d-pet-capture-refusal.png",
		"3d-magic-hidden-mark.png",
		"3d-magic-teacher.png",
		"3d-magic-old-text.png",
		"3d-magic-light.png",
		"3d-magic-panel.png",
		"Pets outside town",
		"Magic",
		"no trainer in town",
		"rank gate",
		"loyalty",
		"stray timer",
		"Town lighting",
		"night option",
		"forty-three shots",
		"render3d.yml",
		"next render shows them",
		"Acting in the town",
		"Fighting and growing",
		"protocol is now 26",
	]:
		if guide.find(phrase) < 0:
			fail.call("the player guide is missing the 3D setup phrase: " + phrase)
	var controls_doc := FileAccess.get_file_as_string(
		ProjectSettings.globalize_path("res://").path_join("../docs/CONTROLS.md").simplify_path()
	)
	for phrase: String in [
		"Camera zoom in",
		"Camera zoom out",
		"3D world",
		"What you should see",
		"60 by 60 metres",
		"7.3 metres",
		"75 degrees",
		"Acting in the town",
		"Fighting and growing",
		"protocol is now 26",
	]:
		if controls_doc.find(phrase) < 0:
			fail.call("the controls manual is missing the 3D setup phrase: " + phrase)
	var art_doc := FileAccess.get_file_as_string("res://art3d/README.md")
	for phrase: String in [
		"What you should see",
		"60 by 60 metres",
		"7.3 metres",
		"75 degrees",
		"PLACEHOLDER 3D",
		"See the 3D world",
		"docs/screenshots/3d",
		"3d-world-default.png",
		"3d-world-two-players.png",
		"3d-town-square-low.png",
		"3d-town-street-side.png",
		"3d-town-rooftops-high.png",
		"3d-town-two-players-street.png",
		"3d-town-night.png",
		"3d-town-wall-corner.png",
		"3d-town-prompt-square.png",
		"3d-town-interior.png",
		"3d-town-training-yard.png",
		"3d-town-training-combat-log.png",
		"3d-town-skills-panel.png",
		"3d-shore-arrival.png",
		"3d-shore-stone-close.png",
		"3d-shore-rest.png",
		"3d-shore-gate-closed.png",
		"3d-shore-gate-open.png",
		"3d-shore-stone-found.png",
		"3d-shore-back-to-town.png",
		"3d-forge-in-town.png",
		"3d-forge-close.png",
		"3d-forge-view-parts.png",
		"3d-forge-weapon-panel.png",
		"3d-forge-traits.png",
		"3d-forge-enhance.png",
		"3d-forge-harden.png",
		"3d-forge-law-refusal.png",
		"3d-pet-house.png",
		"3d-pet-panel.png",
		"3d-pet-tame.png",
		"3d-pet-capture.png",
		"3d-pet-capture-refusal.png",
		"Pets outside town",
		"loyalty",
		"stray timer",
		"Town lighting",
		"night option",
		"render3d.yml",
		"next render shows them",
	]:
		if art_doc.find(phrase) < 0:
			fail.call("the 3D art README is missing the 3D view phrase: " + phrase)
	var options_doc := FileAccess.get_file_as_string(
		ProjectSettings.globalize_path("res://").path_join("../docs/OPTIONS.md").simplify_path()
	)
	for phrase: String in ["third-person camera", "3D world"]:
		if options_doc.find(phrase) < 0:
			fail.call("the options manual is missing the 3D setup phrase: " + phrase)
