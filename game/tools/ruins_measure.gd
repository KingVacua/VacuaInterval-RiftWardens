extends SceneTree
## Read-only measurement of the Grey Saddle ruins from the shared terrain
## grid, the 3D builder and the server grid. Prints one JSON line for the
## ruins doc sync tool. Run with:
##   godot --headless --path game --script res://tools/ruins_measure.gd

const RuinsTerrain := preload("res://world/ruins_terrain.gd")
const Ruins3D := preload("res://world3d/ruins_3d.gd")
const RuinsServer := preload("res://server/world_ruins.gd")
const MEASURE_MARKER := "RUINS MEASURE JSON "


func _initialize() -> void:
	var terrain := RuinsTerrain.new()
	if not terrain.setup():
		_fail("terrain setup failed: " + "; ".join(terrain.errors))
		return
	var builder := Ruins3D.new()
	if not builder.build():
		_fail("3D build failed: " + "; ".join(builder.errors))
		return
	get_root().add_child(builder)
	var server := RuinsServer.new()
	if not server.setup():
		_fail("server setup failed: " + "; ".join(server.errors))
		return
	var width: float = terrain.width
	var depth: float = terrain.depth
	var cell: float = terrain.cell
	var chunk_size: float = builder.chunk_size_m
	var figures: Dictionary = terrain.figures
	var hill_top: float = terrain.height_at(300.0, 280.0)
	var hill_base: float = terrain.height_at(190.0, 280.0)
	var hill_grid: float = hill_top - hill_base
	var top_diameter: float = _flat_top_diameter(terrain, 300.0, 280.0, hill_top - 0.05)
	var gorge_depth: float = terrain.height_at(100.0, 400.0) - terrain.height_at(40.0, 400.0)
	var ring_circumference: float = terrain.ring_circumference_of("ring_wall")
	var outer_length: float = terrain.wall_length_of("outer_wall")
	var outer_height: float = terrain.wall_height_of("outer_wall")
	var ring_height: float = terrain.wall_height_of("ring_wall")
	var hillside_height: float = terrain.wall_height_of("hillside_wall")
	var pyramid_height: float = terrain.cone_height_of("main_pyramid")
	var small_pyramid_height: float = terrain.cone_height_of("small_pyramid")
	var shelf_x: float = 0.0
	var shelf_z: float = 0.0
	var shelf_h: float = 0.0
	for raw_box: Variant in terrain.boxes:
		var box: Dictionary = raw_box
		if String(box.get("feature_id", "")) == "lower_shelf_platform":
			shelf_x = float(box.get("size_x", 0.0))
			shelf_z = float(box.get("size_z", 0.0))
			shelf_h = float(box.get("top_y", 0.0)) - float(box.get("base_y", 0.0))
	var gorges := 0
	var natural := 0
	var paths := 0
	var terrace_buildings := 0
	var mystery_hooks := 0
	var ring_wall_segments := 0
	for raw_feature: Variant in terrain.features:
		var feature: Dictionary = raw_feature
		var kind := String(feature.get("kind", ""))
		if kind == "gorge":
			gorges += 1
		if kind == "path":
			paths += 1
		if not bool(feature.get("manmade", false)) and kind != "path":
			natural += 1
		if kind == "terrace_building":
			terrace_buildings += 1
		if bool(feature.get("mystery", false)):
			mystery_hooks += 1
	for raw_seg: Variant in terrain.wall_segments:
		var seg: Dictionary = raw_seg
		if String(seg.get("feature_id", "")) == "ring_wall" and String(seg.get("part", "")) == "wall":
			ring_wall_segments += 1
	var outer_feature: Dictionary = terrain.features_by_id.get("outer_wall", {})
	var outer_gate: Dictionary = outer_feature.get("gate", {})
	var outer_thickness: float = float(outer_feature.get("thickness_m", 0.0))
	for raw_outer_seg: Variant in terrain.wall_segments:
		var outer_seg: Dictionary = raw_outer_seg
		if String(outer_seg.get("feature_id", "")) == "outer_wall" and String(outer_seg.get("part", "")) == "wall":
			outer_thickness = float(outer_seg.get("thickness_m", outer_thickness))
			break
	var lower_platform: Array = figures.get("lower_platform_m", [0.0, 0.0, 0.0])
	var plateau_stated: float = float(terrain.terrain_config.get("plateau_height", 0.0))
	var hill_stated: float = float(figures.get("hill_height_m", 0.0))
	var measured := {
		"name": terrain.display_name,
		"width_m": width,
		"depth_m": depth,
		"cell_m": cell,
		"chunk_m": chunk_size,
		"chunks_x": int(ceil(width / chunk_size)),
		"chunks_z": int(ceil(depth / chunk_size)),
		"chunk_count": builder.terrain_chunks.size(),
		"chunk_budget": builder.chunk_budget,
		"grid_cells": terrain.nx * terrain.nz,
		"server_grid_cells": server.terrain.nx * server.terrain.nz,
		"server_slope_limit_degrees": float(server.terrain.slope_limit_degrees),
		"feature_count": terrain.feature_count,
		"manmade_count": terrain.manmade_count,
		"explained_count": terrain.explained_count,
		"explained_percent": 100.0 * float(terrain.explained_count) / float(maxi(1, terrain.manmade_count)),
		"unexplained_count": terrain.unexplained_count,
		"mystery_hooks": mystery_hooks,
		"natural_count": natural,
		"path_count": paths,
		"natural_or_path_count": terrain.feature_count - terrain.manmade_count,
		"terrace_building_count": terrace_buildings,
		"box_instances": builder.box_instance_count,
		"collision_shapes": builder.collision_shapes,
		"gorge_count": gorges,
		"gorge_depth_grid_m": gorge_depth,
		"gorge_depth_stated_m": float(figures.get("gorge_depth_m", 0.0)),
		"plateau_height_m": plateau_stated,
		"hill_height_grid_m": hill_grid,
		"hill_height_stated_m": hill_stated,
		"hill_top_grid_m": hill_top,
		"hill_top_stated_m": plateau_stated + hill_stated,
		"flat_top_diameter_grid_m": top_diameter,
		"flat_top_diameter_stated_m": float(figures.get("hill_flat_top_diameter_m", 0.0)),
		"ring_wall_circumference_grid_m": ring_circumference,
		"ring_wall_circumference_stated_m": float(figures.get("ring_wall_circumference_m", 0.0)),
		"ring_wall_segments": ring_wall_segments,
		"ring_wall_height_m": ring_height,
		"hillside_wall_height_m": hillside_height,
		"outer_wall_length_grid_m": outer_length,
		"outer_wall_length_stated_m": float(figures.get("outer_wall_length_m", 0.0)),
		"outer_wall_height_m": outer_height,
		"wall_height_m": outer_height,
		"wall_thickness_m": outer_thickness,
		"outer_gate_width_m": float(outer_gate.get("width_m", 0.0)),
		"pyramid_height_grid_m": pyramid_height,
		"pyramid_height_stated_m": float(figures.get("pyramid_height_m", 0.0)),
		"small_pyramid_height_m": small_pyramid_height,
		"lower_platform_x_m": shelf_x,
		"lower_platform_z_m": shelf_z,
		"lower_platform_height_m": shelf_h,
		"lower_platform_stated_m": lower_platform,
	}
	print(MEASURE_MARKER + JSON.stringify(measured))
	quit(0)


func _flat_top_diameter(terrain: RefCounted, cx: float, cz: float, threshold: float) -> float:
	var x_span := _span_along(terrain, cx, cz, threshold, true)
	var z_span := _span_along(terrain, cx, cz, threshold, false)
	return minf(x_span, z_span)


func _span_along(terrain: RefCounted, cx: float, cz: float, threshold: float, along_x: bool) -> float:
	var pos := 0.0
	var neg := 0.0
	var step := 0.05
	while pos < 200.0:
		var x1 := cx + pos + step if along_x else cx
		var z1 := cz if along_x else cz + pos + step
		if terrain.height_at(x1, z1) < threshold:
			break
		pos += step
	while neg < 200.0:
		var x2 := cx - neg - step if along_x else cx
		var z2 := cz if along_x else cz - neg - step
		if terrain.height_at(x2, z2) < threshold:
			break
		neg += step
	return pos + neg


func _fail(message: String) -> void:
	print("RUINS MEASURE FAIL: " + message)
	quit(1)
