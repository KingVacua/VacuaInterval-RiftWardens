extends Node3D
## Greybox 3D builder for the invented Grey Saddle ruins.
##
## One terrain chunk size (120 m), array meshes per chunk, shared collision
## faces from the same vertices, and MultiMesh boxes for walls, platforms,
## houses and unexplained hooks. No art textures and no final models.

const RuinsTerrain := preload("res://world/ruins_terrain.gd")
const TERRAIN_CHUNK_M := 120.0
const WATER_SEGMENTS := 16
const DEFAULT_VIEW_DISTANCE_M := 2000.0

var terrain: RefCounted = null
var errors: Array = []
var chunk_size_m := TERRAIN_CHUNK_M
var chunk_budget := 0
var terrain_chunks: Array = []
var terrain_collision_shapes := 0
var terrain_collision_faces := 0
var terrain_built_chunks := 0
var chunk_descriptors: Array = []
var active_chunks: Dictionary = {}
var view_distance_m := DEFAULT_VIEW_DISTANCE_M
var chunks_loaded := 0
var chunks_unloaded := 0
var box_instance_count := 0
var collision_shapes := 0
var feature_collision: StaticBody3D = null
var feature_multimesh: MultiMeshInstance3D = null
var path_mesh_instance: MeshInstance3D = null
var water_mesh_instances: Array = []
var built_root: Node3D = null
var terrain_material: StandardMaterial3D = null
var feature_material: StandardMaterial3D = null
var path_material: StandardMaterial3D = null
var water_material: StandardMaterial3D = null


func _ready() -> void:
	if terrain == null:
		build()


func _process(_delta: float) -> void:
	if built_root == null or terrain == null:
		return
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	update_view(camera.global_position.x, camera.global_position.z, view_distance_m)


func build(path := RuinsTerrain.CONFIG_PATH) -> bool:
	errors = []
	terrain = RuinsTerrain.new()
	if not terrain.setup(path):
		errors = terrain.errors.duplicate()
		return false
	if built_root != null:
		built_root.queue_free()
		built_root = null
	terrain_chunks = []
	water_mesh_instances = []
	terrain_collision_shapes = 0
	terrain_collision_faces = 0
	terrain_built_chunks = 0
	chunk_descriptors = []
	active_chunks = {}
	chunks_loaded = 0
	chunks_unloaded = 0
	box_instance_count = 0
	collision_shapes = 0
	built_root = Node3D.new()
	built_root.name = "Greybox"
	add_child(built_root)
	chunk_size_m = TERRAIN_CHUNK_M
	_make_materials()
	_build_environment()
	_build_terrain()
	_build_feature_boxes()
	_build_cones()
	_build_water()
	_build_paths()
	_build_camera()
	return errors.is_empty()


func _make_materials() -> void:
	terrain_material = StandardMaterial3D.new()
	terrain_material.albedo_color = Color(0.42, 0.43, 0.40)
	terrain_material.roughness = 1.0
	terrain_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	feature_material = StandardMaterial3D.new()
	feature_material.albedo_color = Color(0.64, 0.62, 0.57)
	feature_material.roughness = 1.0
	path_material = StandardMaterial3D.new()
	path_material.albedo_color = Color(0.53, 0.49, 0.41)
	path_material.roughness = 1.0
	path_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	water_material = StandardMaterial3D.new()
	water_material.albedo_color = Color(0.31, 0.47, 0.55, 0.82)
	water_material.roughness = 0.7
	water_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA


func _build_environment() -> void:
	var light := DirectionalLight3D.new()
	light.name = "Sun"
	light.rotation_degrees = Vector3(-55.0, -35.0, 0.0)
	light.light_energy = 1.1
	light.shadow_enabled = false
	built_root.add_child(light)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.72, 0.77, 0.82)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.65, 0.68)
	env.ambient_light_energy = 0.75
	var world_env := WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = env
	built_root.add_child(world_env)


func _build_terrain() -> void:
	var cell: float = terrain.cell
	var chunk_cells := int(round(chunk_size_m / cell))
	chunk_budget = int(ceil(terrain.width / chunk_size_m)) * int(ceil(terrain.depth / chunk_size_m))
	var chunks_x := int(ceil(terrain.width / chunk_size_m))
	var chunks_z := int(ceil(terrain.depth / chunk_size_m))
	var nx: int = terrain.nx
	var nz: int = terrain.nz
	for cz in chunks_z:
		for cx in chunks_x:
			var ix0 := cx * chunk_cells
			var iz0 := cz * chunk_cells
			var ix1 := mini(ix0 + chunk_cells, nx - 1)
			var iz1 := mini(iz0 + chunk_cells, nz - 1)
			if ix1 <= ix0 or iz1 <= iz0:
				continue
			var cols := ix1 - ix0 + 1
			var rows := iz1 - iz0 + 1
			var count := cols * rows
			var verts := PackedVector3Array()
			var normals := PackedVector3Array()
			var indices := PackedInt32Array()
			verts.resize(count)
			normals.resize(count)
			for j in rows:
				for i in cols:
					var gx := ix0 + i
					var gz := iz0 + j
					var wx := float(gx) * cell
					var wz := float(gz) * cell
					var y: float = terrain.heights[gz * nx + gx]
					var idx := j * cols + i
					verts[idx] = Vector3(float(i) * cell, y, float(j) * cell)
					var hl: float = terrain.height_at(wx - cell, wz)
					var hr: float = terrain.height_at(wx + cell, wz)
					var hu: float = terrain.height_at(wx, wz - cell)
					var hd: float = terrain.height_at(wx, wz + cell)
					var normal := Vector3((hl - hr) / (cell * 2.0), 1.0, (hu - hd) / (cell * 2.0)).normalized()
					normals[idx] = normal
			indices.resize((cols - 1) * (rows - 1) * 6)
			var k := 0
			for j in range(rows - 1):
				for i in range(cols - 1):
					var a := j * cols + i
					var b := (j + 1) * cols + i
					var c := (j + 1) * cols + i + 1
					var d := j * cols + i + 1
					indices[k] = a
					indices[k + 1] = b
					indices[k + 2] = c
					indices[k + 3] = a
					indices[k + 4] = c
					indices[k + 5] = d
					k += 6
			var arrays: Array = []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = verts
			arrays[Mesh.ARRAY_NORMAL] = normals
			arrays[Mesh.ARRAY_INDEX] = indices
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			mesh.surface_set_material(0, terrain_material)
			var shape := ConcavePolygonShape3D.new()
			var faces := PackedVector3Array()
			faces.resize(indices.size())
			for f in indices.size():
				faces[f] = verts[indices[f]]
			shape.set_faces(faces)
			var origin_x := float(ix0) * cell
			var origin_z := float(iz0) * cell
			var max_x := float(ix1) * cell
			var max_z := float(iz1) * cell
			chunk_descriptors.append(
				{
					"cx": cx,
					"cz": cz,
					"origin_x": origin_x,
					"origin_z": origin_z,
					"min_x": origin_x,
					"max_x": max_x,
					"min_z": origin_z,
					"max_z": max_z,
					"mesh": mesh,
					"shape": shape,
				}
			)
			terrain_built_chunks += 1
			terrain_collision_faces += int(indices.size() / 3)
	terrain_chunks = []
	active_chunks = {}
	terrain_collision_shapes = 0
	update_view(float(terrain.width) * 0.5, float(terrain.depth) * 0.5, DEFAULT_VIEW_DISTANCE_M)


func _load_chunk(index: int) -> void:
	if active_chunks.has(index):
		return
	var desc: Dictionary = chunk_descriptors[index]
	var origin := Vector3(float(desc["origin_x"]), 0.0, float(desc["origin_z"]))
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = "TerrainChunk_%d_%d" % [int(desc["cx"]), int(desc["cz"])]
	mesh_instance.mesh = desc["mesh"]
	mesh_instance.position = origin
	built_root.add_child(mesh_instance)
	var body := StaticBody3D.new()
	body.name = "TerrainBody_%d_%d" % [int(desc["cx"]), int(desc["cz"])]
	body.position = origin
	var shape_node := CollisionShape3D.new()
	shape_node.name = "TerrainFaces"
	shape_node.shape = desc["shape"]
	body.add_child(shape_node)
	built_root.add_child(body)
	active_chunks[index] = {"mesh": mesh_instance, "body": body}
	terrain_chunks.append(mesh_instance)
	terrain_collision_shapes += 1
	chunks_loaded += 1


func _unload_chunk(index: int) -> void:
	if not active_chunks.has(index):
		return
	var entry: Dictionary = active_chunks[index]
	var mesh_instance: MeshInstance3D = entry["mesh"]
	var body: StaticBody3D = entry["body"]
	terrain_chunks.erase(mesh_instance)
	if mesh_instance.get_parent() != null:
		mesh_instance.get_parent().remove_child(mesh_instance)
	mesh_instance.free()
	if body.get_parent() != null:
		body.get_parent().remove_child(body)
	body.free()
	active_chunks.erase(index)
	terrain_collision_shapes -= 1
	chunks_unloaded += 1


func update_view(view_x: float, view_z: float, distance_m := -1.0) -> void:
	if distance_m >= 0.0:
		view_distance_m = distance_m
	for index in chunk_descriptors.size():
		var desc: Dictionary = chunk_descriptors[index]
		var dx := maxf(maxf(float(desc["min_x"]) - view_x, view_x - float(desc["max_x"])), 0.0)
		var dz := maxf(maxf(float(desc["min_z"]) - view_z, view_z - float(desc["max_z"])), 0.0)
		var should_load := sqrt(dx * dx + dz * dz) <= view_distance_m + 0.001
		var is_active := active_chunks.has(index)
		if should_load and not is_active:
			_load_chunk(index)
		elif not should_load and is_active:
			_unload_chunk(index)


func _segment_transform(seg: Dictionary) -> Transform3D:
	var mid_y := (float(seg.get("base_y", 0.0)) + float(seg.get("top_y", 0.0))) * 0.5
	var pos := Vector3(float(seg.get("center_x", 0.0)), mid_y, float(seg.get("center_z", 0.0)))
	var yaw := -atan2(float(seg.get("uz", 0.0)), float(seg.get("ux", 0.0)))
	var basis := Basis(Vector3.UP, yaw)
	var scale := Vector3(float(seg.get("length_m", 0.0)), float(seg.get("height_m", 0.0)), float(seg.get("thickness_m", 0.0)))
	return Transform3D(basis * Basis.from_scale(scale), pos)


func _box_transform(box: Dictionary) -> Transform3D:
	var mid_y := (float(box.get("base_y", 0.0)) + float(box.get("top_y", 0.0))) * 0.5
	var pos := Vector3(float(box.get("center_x", 0.0)), mid_y, float(box.get("center_z", 0.0)))
	return Transform3D(Basis.from_scale(Vector3(float(box.get("size_x", 0.0)), float(box.get("size_y", 0.0)), float(box.get("size_z", 0.0)))), pos)


func _build_feature_boxes() -> void:
	var transforms: Array = []
	for raw_seg: Variant in terrain.wall_segments:
		var seg: Dictionary = raw_seg
		if String(seg.get("part", "wall")) == "gap_marker":
			continue
		if float(seg.get("length_m", 0.0)) <= 0.001 or float(seg.get("height_m", 0.0)) <= 0.001:
			continue
		transforms.append(_segment_transform(seg))
	for raw_box: Variant in terrain.boxes:
		var box: Dictionary = raw_box
		if float(box.get("size_x", 0.0)) <= 0.0 or float(box.get("size_y", 0.0)) <= 0.0 or float(box.get("size_z", 0.0)) <= 0.0:
			continue
		transforms.append(_box_transform(box))
	box_instance_count = transforms.size()
	if transforms.is_empty():
		return
	var box_mesh := BoxMesh.new()
	box_mesh.size = Vector3.ONE
	box_mesh.material = feature_material
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = box_mesh
	multimesh.instance_count = transforms.size()
	for i in transforms.size():
		multimesh.set_instance_transform(i, transforms[i])
	feature_multimesh = MultiMeshInstance3D.new()
	feature_multimesh.name = "FeatureBoxInstances"
	feature_multimesh.multimesh = multimesh
	built_root.add_child(feature_multimesh)
	feature_collision = StaticBody3D.new()
	feature_collision.name = "FeatureCollision"
	built_root.add_child(feature_collision)
	for raw_seg2: Variant in terrain.wall_segments:
		var seg2: Dictionary = raw_seg2
		if String(seg2.get("part", "wall")) == "gap_marker":
			continue
		if float(seg2.get("height_m", 0.0)) <= 0.001:
			continue
		var shape := BoxShape3D.new()
		shape.size = Vector3(float(seg2.get("length_m", 0.0)), float(seg2.get("height_m", 0.0)), float(seg2.get("thickness_m", 0.0)))
		var node := CollisionShape3D.new()
		node.shape = shape
		var y := (float(seg2.get("base_y", 0.0)) + float(seg2.get("top_y", 0.0))) * 0.5
		node.position = Vector3(float(seg2.get("center_x", 0.0)), y, float(seg2.get("center_z", 0.0)))
		node.rotation.y = -atan2(float(seg2.get("uz", 0.0)), float(seg2.get("ux", 0.0)))
		feature_collision.add_child(node)
		collision_shapes += 1
	for raw_box2: Variant in terrain.boxes:
		var box2: Dictionary = raw_box2
		if not bool(box2.get("blocks", false)):
			continue
		if float(box2.get("size_x", 0.0)) <= 0.0 or float(box2.get("size_y", 0.0)) <= 0.0 or float(box2.get("size_z", 0.0)) <= 0.0:
			continue
		var shape2 := BoxShape3D.new()
		shape2.size = Vector3(float(box2.get("size_x", 0.0)), float(box2.get("size_y", 0.0)), float(box2.get("size_z", 0.0)))
		var node2 := CollisionShape3D.new()
		node2.shape = shape2
		var y2 := (float(box2.get("base_y", 0.0)) + float(box2.get("top_y", 0.0))) * 0.5
		node2.position = Vector3(float(box2.get("center_x", 0.0)), y2, float(box2.get("center_z", 0.0)))
		feature_collision.add_child(node2)
		collision_shapes += 1


func _build_cones() -> void:
	for raw: Variant in terrain.cones:
		var cone: Dictionary = raw
		var height := float(cone.get("height_m", 0.0))
		var radius := float(cone.get("base_radius", 0.0))
		if height <= 0.0 or radius <= 0.0:
			continue
		var cx := float(cone.get("center_x", 0.0))
		var cz := float(cone.get("center_z", 0.0))
		var base_y := float(cone.get("base_y", 0.0))
		var mesh := CylinderMesh.new()
		mesh.top_radius = 0.0
		mesh.bottom_radius = radius
		mesh.height = height
		mesh.radial_segments = 12
		mesh.rings = 1
		mesh.material = feature_material
		var instance := MeshInstance3D.new()
		instance.name = "Pyramid_" + String(cone.get("feature_id", ""))
		instance.mesh = mesh
		instance.position = Vector3(cx, base_y + height * 0.5, cz)
		built_root.add_child(instance)
		if feature_collision == null:
			feature_collision = StaticBody3D.new()
			feature_collision.name = "FeatureCollision"
			built_root.add_child(feature_collision)
		var points := PackedVector3Array()
		for i in 12:
			var a := TAU * float(i) / 12.0
			points.append(Vector3(cos(a) * radius, -height * 0.5, sin(a) * radius))
		points.append(Vector3(0.0, height * 0.5, 0.0))
		var convex := ConvexPolygonShape3D.new()
		convex.set_points(points)
		var shape_node := CollisionShape3D.new()
		shape_node.shape = convex
		shape_node.position = Vector3(cx, base_y + height * 0.5, cz)
		feature_collision.add_child(shape_node)
		collision_shapes += 1


func _add_water_plane(name_text: String, center_x: float, center_z: float, level: float, size_x: float, size_z: float) -> void:
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(size_x, size_z)
	mesh.material = water_material
	var instance := MeshInstance3D.new()
	instance.name = name_text
	instance.mesh = mesh
	instance.position = Vector3(center_x, level, center_z)
	built_root.add_child(instance)
	water_mesh_instances.append(instance)


func _build_water() -> void:
	for raw: Variant in terrain.water_rows:
		var row: Dictionary = raw
		var kind := String(row.get("water_kind", ""))
		var level := float(row.get("water_level", 0.0))
		if kind == "river" or kind == "reservoir_outlet":
			var half := float(row.get("half_width", 7.0))
			var z_min := float(row.get("z_min", 0.0))
			var z_max := float(row.get("z_max", 0.0))
			_add_water_plane(
				"Water_" + String(row.get("id", kind)),
				float(row.get("center_x", 0.0)),
				(z_min + z_max) * 0.5,
				level,
				half * 2.0,
				z_max - z_min
			)
		elif kind == "reservoir":
			_add_water_plane(
				"Water_reservoir",
				float(row.get("center_x", 0.0)),
				float(row.get("center_z", 0.0)),
				level,
				float(row.get("radius_x", 75.0)) * 2.0,
				float(row.get("radius_z", 50.0)) * 2.0
			)
		elif kind == "spring":
			var mesh := CylinderMesh.new()
			mesh.top_radius = float(row.get("radius", 6.0))
			mesh.bottom_radius = float(row.get("radius", 6.0))
			mesh.height = 0.25
			mesh.radial_segments = WATER_SEGMENTS
			mesh.material = water_material
			var instance := MeshInstance3D.new()
			instance.name = "Water_spring"
			instance.mesh = mesh
			instance.position = Vector3(float(row.get("center_x", 0.0)), level, float(row.get("center_z", 0.0)))
			built_root.add_child(instance)
			water_mesh_instances.append(instance)


func _build_paths() -> void:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for raw: Variant in terrain.path_rows:
		var row: Dictionary = raw
		var width := float(row.get("width_m", 2.0))
		var points: Array = row.get("points", [])
		for i in range(points.size() - 1):
			var p0: Vector2 = points[i]
			var p1: Vector2 = points[i + 1]
			var delta := p1 - p0
			var length := delta.length()
			if length <= 0.001:
				continue
			var dir := delta / length
			var side := Vector2(-dir.y, dir.x) * (width * 0.5)
			var samples := maxi(1, int(ceil(length / 2.0)))
			var base := verts.size()
			for s in range(samples + 1):
				var t := float(s) / float(samples)
				var center := p0.lerp(p1, t)
				var left := center + side
				var right := center - side
				verts.append(Vector3(left.x, float(terrain.height_at(left.x, left.y)) + 0.10, left.y))
				verts.append(Vector3(right.x, float(terrain.height_at(right.x, right.y)) + 0.10, right.y))
				normals.append(Vector3.UP)
				normals.append(Vector3.UP)
			for s in samples:
				var a := base + s * 2
				var b := a + 1
				var c := a + 2
				var d := a + 3
				indices.append(a)
				indices.append(c)
				indices.append(b)
				indices.append(b)
				indices.append(c)
				indices.append(d)
	if verts.is_empty():
		return
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, path_material)
	path_mesh_instance = MeshInstance3D.new()
	path_mesh_instance.name = "RoadsAndBeatenPaths"
	path_mesh_instance.mesh = mesh
	built_root.add_child(path_mesh_instance)


func _build_camera() -> void:
	var camera := Camera3D.new()
	camera.name = "OverviewCamera"
	camera.fov = 60.0
	camera.near = 0.5
	camera.far = 4000.0
	camera.current = true
	var pos := Vector3(1040.0, 440.0, 1120.0)
	var target := Vector3(600.0, 20.0, 400.0)
	camera.transform = Transform3D(Basis.looking_at(target - pos, Vector3.UP), pos)
	built_root.add_child(camera)
