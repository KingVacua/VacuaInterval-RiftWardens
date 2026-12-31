extends RefCounted
## Shared greybox terrain geometry for the invented Grey Saddle ruins.
##
## The data lives in game/world/ruins.json. The server uses this grid for
## slope and reachability, and the 3D builder uses the same grid for the mesh
## and collision. The layout blends the researched shapes but copies no one
## real site. Stated scale figures are checked by the ruins build check.

const CONFIG_PATH := "res://world/ruins.json"
const MAX_FILE_BYTES := 524288
const GATE_OPENING_M := 2.5
const RING_SEGMENTS := 64

var errors: Array = []
var config: Dictionary = {}
var id := "grey_saddle"
var display_name := ""
var width := 0.0
var depth := 0.0
var cell := 3.0
var chunk_m := 120.0
var slope_limit_degrees := 35.0
var start := Vector2.ZERO
var figures: Dictionary = {}
var terrain_config: Dictionary = {}
var features: Array = []
var features_by_id: Dictionary = {}
var feature_count := 0
var manmade_count := 0
var explained_count := 0
var unexplained_count := 0
var nx := 0
var nz := 0
var heights := PackedFloat32Array()
var wall_segments: Array = []
var boxes: Array = []
var cones: Array = []
var water_rows: Array = []
var path_rows: Array = []
var _lowland := 40.0
var _plateau := 60.0
var _plateau_x_min := 0.0
var _plateau_x_max := 0.0
var _plateau_z_min := 0.0
var _plateau_z_max := 0.0
var _plateau_edge := 36.0
var _west_mouth: Dictionary = {}
var _south_ramp: Dictionary = {}
var _flood: Dictionary = {}
var _reservoir: Dictionary = {}
var _outlet: Dictionary = {}
var _hills: Array = []
var _gorge_rows: Array = []


func setup(path := CONFIG_PATH) -> bool:
	_reset()
	if not FileAccess.file_exists(path):
		errors.append("no ruins data at " + path)
		return false
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		errors.append("cannot read ruins data at " + path)
		return false
	if file.get_length() > MAX_FILE_BYTES:
		file.close()
		errors.append("ruins data at " + path + " is too large")
		return false
	var text := file.get_as_text()
	file.close()
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		errors.append("ruins data at " + path + " is not valid JSON")
		return false
	config = parsed
	_read_header()
	_read_terrain()
	if errors.is_empty():
		_build_grid()
		_read_features()
		_build_geometry()
		_count_features()
	if not errors.is_empty():
		_reset()
		return false
	return true


func _reset() -> void:
	errors = []
	config = {}
	features = []
	features_by_id = {}
	wall_segments = []
	boxes = []
	cones = []
	water_rows = []
	path_rows = []
	heights = PackedFloat32Array()
	feature_count = 0
	manmade_count = 0
	explained_count = 0
	unexplained_count = 0


func _read_header() -> void:
	id = String(config.get("id", "grey_saddle"))
	display_name = String(config.get("name", ""))
	var size: Dictionary = config.get("size", {})
	width = float(size.get("width", 0.0))
	depth = float(size.get("depth", 0.0))
	var grid: Dictionary = config.get("grid", {})
	cell = float(grid.get("cell_m", 0.0))
	chunk_m = float(grid.get("chunk_m", 0.0))
	slope_limit_degrees = float(config.get("slope_limit_degrees", 0.0))
	var raw_start: Variant = config.get("start", {})
	if typeof(raw_start) == TYPE_DICTIONARY:
		start = Vector2(float(raw_start.get("x", 0.0)), float(raw_start.get("z", 0.0)))
	figures = config.get("figures", {})
	if width <= 0.0 or depth <= 0.0:
		errors.append("ruins size must be positive")
	if cell <= 0.0 or cell > width or cell > depth:
		errors.append("ruins grid cell size is invalid")
	if chunk_m < cell:
		errors.append("ruins chunk size is smaller than one cell")
	if slope_limit_degrees <= 0.0 or slope_limit_degrees >= 80.0:
		errors.append("ruins slope limit is out of range")


func _read_terrain() -> void:
	terrain_config = config.get("terrain", {})
	_lowland = float(terrain_config.get("lowland_height", 40.0))
	_plateau = float(terrain_config.get("plateau_height", 60.0))
	var plateau: Dictionary = terrain_config.get("plateau", {})
	_plateau_x_min = float(plateau.get("x_min", 100.0))
	_plateau_x_max = float(plateau.get("x_max", 1100.0))
	_plateau_z_min = float(plateau.get("z_min", 80.0))
	_plateau_z_max = float(plateau.get("z_max", 560.0))
	_plateau_edge = maxf(1.0, float(plateau.get("edge_m", 36.0)))
	_west_mouth = terrain_config.get("west_mouth", {})
	_south_ramp = terrain_config.get("south_ramp", {})
	_flood = terrain_config.get("flood_channel", {})
	_reservoir = terrain_config.get("reservoir_basin", {})
	_outlet = terrain_config.get("reservoir_outlet", {})
	_hills = terrain_config.get("hills", [])
	_gorge_rows = []
	var raw_features: Variant = config.get("features", [])
	if typeof(raw_features) == TYPE_ARRAY:
		for raw: Variant in raw_features:
			if typeof(raw) == TYPE_DICTIONARY and String((raw as Dictionary).get("kind", "")) == "gorge":
				_gorge_rows.append(raw)


func _build_grid() -> void:
	nx = int(round(width / cell)) + 1
	nz = int(round(depth / cell)) + 1
	heights.resize(nx * nz)
	for iz in nz:
		var z := float(iz) * cell
		for ix in nx:
			var x := float(ix) * cell
			heights[iz * nx + ix] = _raw_height(x, z)


func _read_features() -> void:
	var raw_features: Variant = config.get("features", [])
	if typeof(raw_features) != TYPE_ARRAY:
		errors.append("ruins data has no features array")
		return
	for raw: Variant in raw_features:
		if typeof(raw) != TYPE_DICTIONARY:
			errors.append("a ruins feature is not an object")
			continue
		var row: Dictionary = (raw as Dictionary).duplicate(true)
		var feature_id := String(row.get("id", ""))
		if feature_id.is_empty() or features_by_id.has(feature_id):
			errors.append("bad or repeated ruins feature id: " + feature_id)
			continue
		row["id"] = feature_id
		row["manmade"] = bool(row.get("manmade", false))
		row["reason"] = String(row.get("reason", ""))
		row["mystery"] = bool(row.get("mystery", false))
		features.append(row)
		features_by_id[feature_id] = row


func _count_features() -> void:
	feature_count = features.size()
	manmade_count = 0
	explained_count = 0
	for row: Dictionary in features:
		if not bool(row.get("manmade", false)):
			continue
		manmade_count += 1
		if not String(row.get("reason", "")).is_empty():
			explained_count += 1
	unexplained_count = manmade_count - explained_count


func _smooth(t: float) -> float:
	var x := clampf(t, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)


func _raw_height(x: float, z: float) -> float:
	# Base plateau and lowland blend.
	var dx := maxf(maxf(_plateau_x_min - x, x - _plateau_x_max), 0.0)
	var dz := maxf(maxf(_plateau_z_min - z, z - _plateau_z_max), 0.0)
	var d := sqrt(dx * dx + dz * dz)
	var h := lerpf(_lowland, _plateau, _smooth(1.0 - d / _plateau_edge))
	# Carve the two gorges down to their floors.
	for raw_gorge: Variant in _gorge_rows:
		var gorge: Dictionary = raw_gorge
		var z_min := float(gorge.get("z_min", 0.0))
		var z_max := float(gorge.get("z_max", 0.0))
		if z < z_min or z > z_max:
			continue
		var cx := float(gorge.get("center_x", 0.0))
		var inner := float(gorge.get("floor_half_width", 18.0))
		var wall := float(gorge.get("wall_m", 22.0))
		var a := absf(x - cx)
		if a <= inner + wall:
			var t := clampf((inner + wall - a) / maxf(1.0, wall), 0.0, 1.0)
			h = lerpf(h, float(gorge.get("floor_y", 0.0)), _smooth(t))
	# West gorge mouth ramp to the floor.
	if not _west_mouth.is_empty():
		var mz0 := float(_west_mouth.get("z_floor_end", 760.0))
		var mz1 := float(_west_mouth.get("z_low_end", 860.0))
		if z >= mz0 and z <= mz1:
			var mcx := float(_west_mouth.get("center_x", 40.0))
			var half := float(_west_mouth.get("half_width", 10.0))
			var medge := float(_west_mouth.get("edge_m", 4.0))
			var ma := absf(x - mcx)
			if ma <= half + medge:
				var ry := lerpf(0.0, float(_west_mouth.get("low_y", 40.0)), clampf((z - mz0) / maxf(1.0, mz1 - mz0), 0.0, 1.0))
				var mf := _smooth(clampf((half + medge - ma) / maxf(0.01, medge), 0.0, 1.0))
				h = lerpf(h, ry, mf)
	# South road ramp up to the plateau.
	if not _south_ramp.is_empty():
		var rz0 := float(_south_ramp.get("z_high", 560.0))
		var rz1 := float(_south_ramp.get("z_low", 880.0))
		if z >= rz0 and z <= rz1:
			var rcx := float(_south_ramp.get("center_x", 600.0))
			var rhalf := float(_south_ramp.get("half_width", 10.0))
			var redge := float(_south_ramp.get("edge_m", 4.0))
			var ra := absf(x - rcx)
			if ra <= rhalf + redge:
				var ry2 := lerpf(float(_south_ramp.get("high_y", 60.0)), float(_south_ramp.get("low_y", 40.0)), clampf((z - rz0) / maxf(1.0, rz1 - rz0), 0.0, 1.0))
				var rf := _smooth(clampf((rhalf + redge - ra) / maxf(0.01, redge), 0.0, 1.0))
				h = lerpf(h, ry2, rf)
	# Flood channel cut across the plateau, kept open along the causeway.
	if not _flood.is_empty():
		var fx0 := float(_flood.get("x_min", 430.0))
		var fx1 := float(_flood.get("x_max", 770.0))
		if x >= fx0 and x <= fx1:
			var fcz := float(_flood.get("center_z", 480.0))
			var fw := float(_flood.get("half_width", 12.0))
			var fe := float(_flood.get("edge_m", 8.0))
			var fa := absf(z - fcz)
			if fa <= fw + fe:
				var f := _smooth(clampf((fw + fe - fa) / maxf(0.01, fe), 0.0, 1.0))
				var carved := lerpf(h, float(_flood.get("floor_y", 57.0)), f)
				var ccx := float(_flood.get("causeway_x", 600.0))
				var chw := float(_flood.get("causeway_half_width", 6.0))
				var ca := absf(x - ccx)
				if ca <= chw:
					pass
				elif ca < chw + 2.0:
					var keep := _smooth(clampf((chw + 2.0 - ca) / 2.0, 0.0, 1.0))
					h = lerpf(carved, h, keep)
				else:
					h = carved
	# Reservoir basin and its outlet channel.
	if not _reservoir.is_empty():
		var rrx := maxf(1.0, float(_reservoir.get("radius_x", 75.0)))
		var rrz := maxf(1.0, float(_reservoir.get("radius_z", 50.0)))
		var rdx := (x - float(_reservoir.get("center_x", 260.0))) / rrx
		var rdz := (z - float(_reservoir.get("center_z", 790.0))) / rrz
		var rr := sqrt(rdx * rdx + rdz * rdz)
		if rr < 1.0:
			h = lerpf(h, float(_reservoir.get("floor_y", 30.0)), _smooth(1.0 - rr))
	if not _outlet.is_empty():
		var oz0 := float(_outlet.get("z_min", 650.0))
		var oz1 := float(_outlet.get("z_max", 740.0))
		if z >= oz0 and z <= oz1:
			var ocx := float(_outlet.get("center_x", 260.0))
			var ohw := float(_outlet.get("half_width", 8.0))
			var oedge := float(_outlet.get("edge_m", 4.0))
			var oa := absf(x - ocx)
			if oa <= ohw + oedge:
				var of := _smooth(clampf((ohw + oedge - oa) / maxf(0.01, oedge), 0.0, 1.0))
				h = lerpf(h, float(_outlet.get("floor_y", 30.0)), of)
	# Hills and the low long rise.
	for raw_hill: Variant in _hills:
		var hill: Dictionary = raw_hill
		var shape := String(hill.get("shape", ""))
		var hcx := float(hill.get("center_x", 0.0))
		var hcz := float(hill.get("center_z", 0.0))
		var height := float(hill.get("height", 0.0))
		if shape == "flat_top":
			var r := sqrt((x - hcx) * (x - hcx) + (z - hcz) * (z - hcz))
			var top_r := float(hill.get("top_radius", 42.85))
			var base_r := float(hill.get("base_radius", 110.0))
			if r <= top_r:
				h += height
			elif r < base_r:
				h += height * clampf((base_r - r) / maxf(0.01, base_r - top_r), 0.0, 1.0)
		elif shape == "smooth":
			var r2 := sqrt((x - hcx) * (x - hcx) + (z - hcz) * (z - hcz))
			var br := maxf(0.01, float(hill.get("base_radius", 150.0)))
			if r2 < br:
				h += height * _smooth(1.0 - r2 / br)
		elif shape == "ellipse":
			var erx := maxf(1.0, float(hill.get("radius_x", 200.0)))
			var erz := maxf(1.0, float(hill.get("radius_z", 70.0)))
			var e := sqrt(((x - hcx) / erx) * ((x - hcx) / erx) + ((z - hcz) / erz) * ((z - hcz) / erz))
			if e < 1.0:
				h += height * _smooth(1.0 - e)
	return h


## Bilinear height on the shared grid. No allocation.
func height_at(x: float, z: float) -> float:
	if nx <= 0 or nz <= 0:
		return 0.0
	var gx := clampf(x / cell, 0.0, float(nx - 1))
	var gz := clampf(z / cell, 0.0, float(nz - 1))
	var ix := mini(int(floor(gx)), nx - 2) if nx > 1 else 0
	var iz := mini(int(floor(gz)), nz - 2) if nz > 1 else 0
	var tx := gx - float(ix)
	var tz := gz - float(iz)
	var ix1 := mini(ix + 1, nx - 1)
	var iz1 := mini(iz + 1, nz - 1)
	var h00 := heights[iz * nx + ix]
	var h10 := heights[iz * nx + ix1]
	var h01 := heights[iz1 * nx + ix]
	var h11 := heights[iz1 * nx + ix1]
	return lerpf(lerpf(h00, h10, tx), lerpf(h01, h11, tx), tz)


func slope_degrees_between(ax: float, az: float, bx: float, bz: float) -> float:
	var run := sqrt((bx - ax) * (bx - ax) + (bz - az) * (bz - az))
	if run <= 0.0:
		return 0.0
	return rad_to_deg(atan2(absf(height_at(bx, bz) - height_at(ax, az)), run))


func _build_geometry() -> void:
	for row: Dictionary in features:
		var kind := String(row.get("kind", ""))
		match kind:
			"wall":
				_build_wall(row)
			"platform":
				_build_platform(row)
			"pyramid":
				_build_cone(row)
			"block", "cistern", "terrace_building", "mystery", "terrace":
				_build_box_feature(row)
			"water":
				_add_water(row)
			"path", "road", "ramp", "causeway":
				_add_path(row)
			_:
				pass


func _terrain_base(x: float, z: float) -> float:
	return height_at(x, z)


func _add_segment(
	feature_id: String,
	ax: float,
	az: float,
	bx: float,
	bz: float,
	height: float,
	thickness: float,
	base_y: float,
	part := "wall"
) -> void:
	var dx := bx - ax
	var dz := bz - az
	var length := sqrt(dx * dx + dz * dz)
	if length <= 0.001:
		return
	var mx := (ax + bx) * 0.5
	var mz := (az + bz) * 0.5
	wall_segments.append(
		{
			"feature_id": feature_id,
			"part": part,
			"ax": ax,
			"az": az,
			"bx": bx,
			"bz": bz,
			"center_x": mx,
			"center_z": mz,
			"length_m": length,
			"height_m": height,
			"thickness_m": thickness,
			"base_y": base_y,
			"top_y": base_y + height,
			"ux": dx / length,
			"uz": dz / length,
		}
	)


func _line_wall_segment(row: Dictionary, start: Vector2, end: Vector2, gate_at := -1.0, gate_width := 0.0) -> void:
	var feature_id := String(row.get("id", ""))
	var height := float(row.get("height_m", 4.0))
	var thickness := float(row.get("thickness_m", 2.5))
	var direction := end - start
	var length := direction.length()
	if length <= 0.001:
		return
	var unit := direction / length
	var base_y := _terrain_base((start.x + end.x) * 0.5, (start.y + end.y) * 0.5)
	if gate_at > 0.0 and gate_width > 0.0 and gate_at < length:
		var left := maxf(0.0, gate_at - gate_width * 0.5)
		var right := minf(length, gate_at + gate_width * 0.5)
		if left > 0.01:
			_add_segment(feature_id, start.x, start.y, start.x + unit.x * left, start.y + unit.y * left, height, thickness, base_y)
		if length - right > 0.01:
			_add_segment(feature_id, start.x + unit.x * right, start.y + unit.y * right, end.x, end.y, height, thickness, base_y)
		if height > GATE_OPENING_M + 0.05:
			_add_segment(
				feature_id,
				start.x + unit.x * left,
				start.y + unit.y * left,
				start.x + unit.x * right,
				start.y + unit.y * right,
				height - GATE_OPENING_M,
				thickness,
				base_y + GATE_OPENING_M,
				"lintel"
			)
		else:
			_add_segment(
				feature_id,
				start.x + unit.x * left,
				start.y + unit.y * left,
				start.x + unit.x * right,
				start.y + unit.y * right,
				0.05,
				thickness,
				base_y + height,
				"gap_marker"
			)
	else:
		_add_segment(feature_id, start.x, start.y, end.x, end.y, height, thickness, base_y)


func _build_wall(row: Dictionary) -> void:
	var feature_id := String(row.get("id", ""))
	var shape := String(row.get("shape", ""))
	if shape == "line":
		var start_raw: Array = row.get("start", [0.0, 0.0])
		var end_raw: Array = row.get("end", [0.0, 0.0])
		var a := Vector2(float(start_raw[0]), float(start_raw[1]))
		var b := Vector2(float(end_raw[0]), float(end_raw[1]))
		var gate: Dictionary = row.get("gate", {})
		_line_wall_segment(row, a, b, float(gate.get("at_m", -1.0)), float(gate.get("width_m", 0.0)))
	elif shape == "rect":
		var center_raw: Array = row.get("center", [0.0, 0.0])
		var cx := float(center_raw[0])
		var cz := float(center_raw[1])
		var w := float(row.get("width_m", 100.0))
		var d := float(row.get("depth_m", 80.0))
		var x0 := cx - w * 0.5
		var x1 := cx + w * 0.5
		var z0 := cz - d * 0.5
		var z1 := cz + d * 0.5
		var gate: Dictionary = row.get("gate", {})
		var gwidth := float(gate.get("width_m", 0.0))
		_line_wall_segment(row, Vector2(x0, z0), Vector2(x1, z0))
		_line_wall_segment(row, Vector2(x1, z0), Vector2(x1, z1))
		_line_wall_segment(row, Vector2(x1, z1), Vector2(x0, z1), w * 0.5, gwidth)
		_line_wall_segment(row, Vector2(x0, z1), Vector2(x0, z0))
	elif shape == "ring":
		var center_raw: Array = row.get("center", [0.0, 0.0])
		var cx := float(center_raw[0])
		var cz := float(center_raw[1])
		var radius := float(row.get("radius_m", 0.0))
		if radius <= 0.0:
			radius = float(row.get("circumference_m", 0.0)) / TAU
		if radius <= 0.0:
			return
		var height := float(row.get("height_m", 4.0))
		var thickness := float(row.get("thickness_m", 2.5))
		var gate: Dictionary = row.get("gate", {})
		var gate_angle := deg_to_rad(float(gate.get("angle_degrees", 90.0)))
		var gate_width := float(gate.get("width_m", 0.0))
		var circumference := TAU * radius
		var seg_len := circumference / float(RING_SEGMENTS)
		var skipped: Array = []
		for i in RING_SEGMENTS:
			var a0 := TAU * float(i) / float(RING_SEGMENTS)
			var a1 := TAU * float(i + 1) / float(RING_SEGMENTS)
			var am := (a0 + a1) * 0.5
			var p0 := Vector2(cx + cos(a0) * radius, cz + sin(a0) * radius)
			var p1 := Vector2(cx + cos(a1) * radius, cz + sin(a1) * radius)
			var diff := absf(wrapf(am - gate_angle, -PI, PI))
			var gate_half_angle := (gate_width * 0.5) / radius
			if gate_width > 0.0 and diff < gate_half_angle:
				skipped.append([p0, p1])
				continue
			var mid := (p0 + p1) * 0.5
			var base_y := _terrain_base(mid.x, mid.y)
			_add_segment(feature_id, p0.x, p0.y, p1.x, p1.y, height, thickness, base_y)
		if not skipped.is_empty():
			var gate_arc := 0.0
			for pair: Variant in skipped:
				var pair_arr: Array = pair
				gate_arc += (Vector2(pair_arr[1]) - Vector2(pair_arr[0])).length()
			var gate_base := _terrain_base(cx + cos(gate_angle) * radius, cz + sin(gate_angle) * radius)
			if gate_width > 0.0 and height > GATE_OPENING_M + 0.05:
				var start_gate: Vector2 = skipped[0][0]
				var end_gate: Vector2 = skipped[skipped.size() - 1][1]
				_add_segment(
					feature_id,
					start_gate.x,
					start_gate.y,
					end_gate.x,
					end_gate.y,
					height - GATE_OPENING_M,
					thickness,
					gate_base + GATE_OPENING_M,
					"lintel"
				)
			else:
				# Keep the stated ring length measurable without blocking the gate.
				_add_segment(
					feature_id,
					cx + cos(gate_angle) * radius,
					cz + sin(gate_angle) * radius,
					cx + cos(gate_angle) * radius,
					cz + sin(gate_angle) * radius,
					0.0,
					0.0,
					gate_base,
					"gap_marker"
				)


func _build_platform(row: Dictionary) -> void:
	var size_raw: Array = row.get("size", [0.0, 0.0])
	var sx := float(size_raw[0])
	var sz := float(size_raw[1])
	var height := float(row.get("height_m", 0.0))
	var tiers := maxi(1, int(row.get("tiers", 1)))
	var center_raw: Array = row.get("center", [0.0, 0.0])
	var cx := float(center_raw[0])
	var cz := float(center_raw[1])
	var base := _terrain_base(cx, cz)
	var tier_h := height / float(tiers)
	var feature_id := String(row.get("id", ""))
	for t in tiers:
		var shrink := 1.0 - 0.16 * float(t)
		boxes.append(
			{
				"feature_id": feature_id,
				"center_x": cx,
				"center_z": cz,
				"size_x": sx * shrink,
				"size_y": tier_h,
				"size_z": sz * shrink,
				"base_y": base + tier_h * float(t),
				"top_y": base + tier_h * float(t + 1),
				"blocks": bool(row.get("blocks", true)),
			}
		)


func _build_cone(row: Dictionary) -> void:
	var center_raw: Array = row.get("center", [0.0, 0.0])
	var cx := float(center_raw[0])
	var cz := float(center_raw[1])
	var base := _terrain_base(cx, cz)
	cones.append(
		{
			"feature_id": String(row.get("id", "")),
			"center_x": cx,
			"center_z": cz,
			"base_radius": float(row.get("base_radius", 1.0)),
			"height_m": float(row.get("height_m", 1.0)),
			"base_y": base,
			"top_y": base + float(row.get("height_m", 1.0)),
		}
	)


func _build_box_feature(row: Dictionary) -> void:
	var center_raw: Array = row.get("center", [0.0, 0.0])
	var size_raw: Array = row.get("size", [1.0, 1.0, 1.0])
	var cx := float(center_raw[0])
	var cz := float(center_raw[1])
	var sx := float(size_raw[0])
	var sy := float(size_raw[1])
	var sz := float(size_raw[2]) if size_raw.size() > 2 else float(size_raw[0])
	if String(row.get("kind", "")) == "terrace" and size_raw.size() >= 3 and float(size_raw[2]) > 0.0:
		sx = float(size_raw[0])
		sy = float(size_raw[1])
		sz = float(size_raw[2])
	var base := _terrain_base(cx, cz)
	if row.has("base_y"):
		base = float(row.get("base_y", base))
	var blocks := bool(row.get("blocks", true))
	if String(row.get("kind", "")) == "terrace":
		blocks = false
	boxes.append(
		{
			"feature_id": String(row.get("id", "")),
			"center_x": cx,
			"center_z": cz,
			"size_x": sx,
			"size_y": sy,
			"size_z": sz,
			"base_y": base,
			"top_y": base + sy,
			"blocks": blocks,
		}
	)


func _add_water(row: Dictionary) -> void:
	water_rows.append(row.duplicate(true))


func _add_path(row: Dictionary) -> void:
	var raw_points: Array = row.get("points", [])
	var points: Array = []
	for raw: Variant in raw_points:
		if typeof(raw) == TYPE_ARRAY and (raw as Array).size() >= 2:
			points.append(Vector2(float(raw[0]), float(raw[1])))
	var start_raw: Array = row.get("start", [])
	var end_raw: Array = row.get("end", [])
	if points.is_empty() and start_raw.size() >= 2 and end_raw.size() >= 2:
		points = [Vector2(float(start_raw[0]), float(start_raw[1])), Vector2(float(end_raw[0]), float(end_raw[1]))]
	if points.size() < 2:
		return
	path_rows.append(
		{
			"feature_id": String(row.get("id", "")),
			"kind": String(row.get("kind", "")),
			"width_m": maxf(0.5, float(row.get("width_m", 2.0))),
			"points": points,
		}
	)


func ring_circumference_of(feature_id: String) -> float:
	var total := 0.0
	for seg: Dictionary in wall_segments:
		if String(seg.get("feature_id", "")) != feature_id:
			continue
		if String(seg.get("part", "")) == "gap_marker":
			continue
		total += float(seg.get("length_m", 0.0))
	return total


func wall_length_of(feature_id: String) -> float:
	var total := 0.0
	for seg: Dictionary in wall_segments:
		if String(seg.get("feature_id", "")) != feature_id:
			continue
		if String(seg.get("part", "")) == "gap_marker":
			continue
		total += float(seg.get("length_m", 0.0))
	return total


func wall_height_of(feature_id: String) -> float:
	for seg: Dictionary in wall_segments:
		if String(seg.get("feature_id", "")) != feature_id:
			continue
		if String(seg.get("part", "")) != "wall":
			continue
		return float(seg.get("top_y", 0.0)) - float(seg.get("base_y", 0.0))
	return 0.0


func cone_height_of(feature_id: String) -> float:
	for cone: Dictionary in cones:
		if String(cone.get("feature_id", "")) == feature_id:
			return float(cone.get("top_y", 0.0)) - float(cone.get("base_y", 0.0))
	return 0.0
