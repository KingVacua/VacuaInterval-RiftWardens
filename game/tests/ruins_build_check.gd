extends SceneTree
## Blocking check: builds the Grey Saddle ruins, prints size and feature count,
## and fails if a stated scale figure or the chunk/instance budget is outside
## its figure. Run with:
##   godot --headless --path game --script res://tests/ruins_build_check.gd

const RuinsTerrain := preload("res://world/ruins_terrain.gd")
const Ruins3D := preload("res://world3d/ruins_3d.gd")

var failures: Array = []


func _check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)


func _initialize() -> void:
	var terrain := RuinsTerrain.new()
	if not terrain.setup():
		_fail("terrain setup failed: " + "; ".join(terrain.errors))
		return
	var builder := Ruins3D.new()
	var built := builder.build()
	get_root().add_child(builder)
	if not built:
		_fail("3D build failed: " + "; ".join(builder.errors))
		return
	print("RUINS BUILD size %.0f x %.0f m" % [terrain.width, terrain.depth])
	print(
		"RUINS BUILD features %d total, %d manmade, %d explained (%.1f%%), %d unexplained, %d natural/path"
		% [
			terrain.feature_count,
			terrain.manmade_count,
			terrain.explained_count,
			100.0 * float(terrain.explained_count) / float(maxi(1, terrain.manmade_count)),
			terrain.unexplained_count,
			terrain.feature_count - terrain.manmade_count,
		]
	)
	var figures: Dictionary = terrain.figures
	# Size and core place shape.
	_check(is_equal_approx(terrain.width, 1200.0), "width is not 1200 m")
	_check(is_equal_approx(terrain.depth, 900.0), "depth is not 900 m")
	_check(terrain.feature_count == 81, "feature count is not 81")
	_check(terrain.manmade_count == 65, "manmade count is not 65")
	_check(terrain.explained_count == 51, "explained manmade count is not 51")
	_check(terrain.unexplained_count == 14, "unexplained manmade count is not 14")
	var ratio := float(terrain.explained_count) / float(maxi(1, terrain.manmade_count))
	_check(absf(ratio - 0.78) <= 0.02, "explained manmade ratio is not about 78 percent")
	var malformed_hooks := 0
	for raw: Variant in terrain.features:
		var row: Dictionary = raw
		if bool(row.get("mystery", false)):
			if not String(row.get("reason", "")).is_empty():
				malformed_hooks += 1
			if row.has("label") or row.has("name"):
				malformed_hooks += 1
	_check(malformed_hooks == 0, "a mystery hook has a reason or an in-game label")
	# Hill height and flat top diameter.
	var hill_top := terrain.height_at(300.0, 280.0)
	var hill_base := terrain.height_at(190.0, 280.0)
	var hill_h := hill_top - hill_base
	_check(absf(hill_h - float(figures.get("hill_height_m", 14.0))) <= 0.25, "hill height is outside 14 m")
	_check(absf(hill_h - 14.0) <= 0.25, "hill height is outside its stated 14 m")
	var top_diameter := _flat_top_diameter(terrain, 300.0, 280.0, hill_top - 0.05)
	_check(absf(top_diameter - 85.7) <= 1.0, "hill flat top diameter is outside 85.7 m: %.2f" % top_diameter)
	# Gorge depth and wall figures.
	var gorge_depth := terrain.height_at(100.0, 400.0) - terrain.height_at(40.0, 400.0)
	_check(absf(gorge_depth - 60.0) <= 0.25, "gorge depth is outside 60 m: %.2f" % gorge_depth)
	var outer_len := terrain.wall_length_of("outer_wall")
	_check(absf(outer_len - 1000.0) <= 0.05, "outer wall length is outside 1000 m: %.2f" % outer_len)
	var outer_h := terrain.wall_height_of("outer_wall")
	_check(absf(outer_h - 4.0) <= 0.05, "outer wall height is outside 4 m: %.2f" % outer_h)
	var outer_thick := float((terrain.features_by_id["outer_wall"] as Dictionary).get("thickness_m", 0.0))
	_check(absf(outer_thick - 2.5) <= 0.05, "outer wall thickness is outside 2.5 m")
	var ring_len := terrain.ring_circumference_of("ring_wall")
	_check(absf(ring_len - 270.0) <= 0.5, "ring wall circumference is outside 270 m: %.2f" % ring_len)
	var ring_h := terrain.wall_height_of("ring_wall")
	_check(absf(ring_h - 4.0) <= 0.05, "ring wall height is outside 4 m: %.2f" % ring_h)
	var hill_wall_h := terrain.wall_height_of("hillside_wall")
	_check(absf(hill_wall_h - 2.0) <= 0.05, "hillside wall height is outside 2 m: %.2f" % hill_wall_h)
	var pyramid_h := terrain.cone_height_of("main_pyramid")
	_check(absf(pyramid_h - 22.0) <= 0.05, "main pyramid height is outside 22 m: %.2f" % pyramid_h)
	var shelf: Dictionary = terrain.features_by_id.get("lower_shelf_platform", {})
	var shelf_size: Array = shelf.get("size", [0.0, 0.0])
	_check(
		shelf_size.size() >= 2 and absf(float(shelf_size[0]) - 45.0) <= 0.05 and absf(float(shelf_size[1]) - 30.0) <= 0.05,
		"lower platform footprint is outside 45 x 30 m"
	)
	_check(absf(float(shelf.get("height_m", 0.0)) - 2.0) <= 0.05, "lower platform height is outside 2 m")
	var shelf_boxes := 0
	var shelf_y := 0.0
	for raw_box: Variant in terrain.boxes:
		var box: Dictionary = raw_box
		if String(box.get("feature_id", "")) == "lower_shelf_platform":
			shelf_boxes += 1
			shelf_y = maxf(shelf_y, float(box.get("top_y", 0.0)) - float(box.get("base_y", 0.0)))
	_check(shelf_boxes == 1 and absf(shelf_y - 2.0) <= 0.05, "built lower platform is outside 45 x 30 x 2 m")
	# One terrain chunk size, bounded chunk count, instanced boxes and collision.
	_check(is_equal_approx(builder.chunk_size_m, 120.0), "terrain chunk size is not 120 m")
	_check(builder.chunk_budget == 80, "terrain chunk budget is not 80")
	_check(builder.terrain_chunks.size() == builder.chunk_budget, "terrain chunk count exceeds budget")
	_check(builder.terrain_collision_shapes == builder.terrain_chunks.size(), "terrain collision does not match chunks")
	_check(builder.feature_multimesh != null and builder.box_instance_count > 0, "feature boxes are not instanced")
	_check(builder.collision_shapes > 0, "feature collision was not built")
	_check(builder.path_mesh_instance != null, "road and path mesh was not built")
	_check(builder.water_mesh_instances.size() == 3, "expected river, spring and reservoir water meshes")
	print(
		"RUINS BUILD hill %.1f m, flat top %.1f m, ring wall %.1f m, gorges %.1f m, outer wall %.1f m, pyramid %.1f m"
		% [hill_h, top_diameter, ring_len, gorge_depth, outer_len, pyramid_h]
	)
	print(
		"RUINS BUILD chunks %d/%d at %.0f m, box instances %d, collision shapes %d"
		% [builder.terrain_chunks.size(), builder.chunk_budget, builder.chunk_size_m, builder.box_instance_count, builder.collision_shapes]
	)
	if failures.is_empty():
		print("RUINS BUILD OK")
		quit(0)
	else:
		_fail("; ".join(failures))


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
	print("RUINS BUILD FAIL: " + message)
	quit(1)
