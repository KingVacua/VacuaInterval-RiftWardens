extends RefCounted
## Server-owned movement and reachability for the Grey Saddle ruins.
##
## The client never decides reachability. This model uses the same shared
## terrain grid and feature geometry as the greybox scene. The slope limit is
## a PLACEHOLDER value in game/world/ruins.json for Jermont to tune.

const RuinsTerrain := preload("res://world/ruins_terrain.gd")
const BODY_HEIGHT_M := 1.8
const SAMPLE_STEP_M := 0.5
const WALL_MARGIN_M := 0.12
const WATER_MARGIN_M := 1.5
const BUCKET_M := 30.0

var terrain: RefCounted = null
var errors: Array = []
var blocked_nodes := PackedByteArray()
var blocked_right := PackedByteArray()
var blocked_down := PackedByteArray()
var wall_buckets: Array = []
var box_buckets: Array = []
var cone_buckets: Array = []
var buckets_x := 0
var buckets_z := 0
var last_reason := ""
var last_slope_degrees := 0.0
var moved_x := 0.0
var moved_y := 0.0
var moved_z := 0.0


func setup(path := RuinsTerrain.CONFIG_PATH) -> bool:
	terrain = RuinsTerrain.new()
	if not terrain.setup(path):
		errors = terrain.errors.duplicate()
		return false
	if terrain.errors.size() > 0:
		errors = terrain.errors.duplicate()
		return false
	_mark_blocked_nodes()
	_build_buckets()
	_build_blocked_edges()
	return true


func _is_water_blocked(x: float, z: float) -> bool:
	for raw: Variant in terrain.water_rows:
		var row: Dictionary = raw
		var kind := String(row.get("water_kind", ""))
		if kind == "river" or kind == "reservoir_outlet":
			var cx := float(row.get("center_x", 0.0))
			var half := float(row.get("half_width", 0.0)) + WATER_MARGIN_M
			var z_min := float(row.get("z_min", 0.0))
			var z_max := float(row.get("z_max", 0.0))
			if z >= z_min and z <= z_max and absf(x - cx) < half:
				return true
		elif kind == "reservoir":
			var rrx := maxf(1.0, float(row.get("radius_x", 1.0)))
			var rrz := maxf(1.0, float(row.get("radius_z", 1.0)))
			var dx := (x - float(row.get("center_x", 0.0))) / rrx
			var dz := (z - float(row.get("center_z", 0.0))) / rrz
			if dx * dx + dz * dz < 0.96:
				return true
		elif kind == "spring":
			var sx := x - float(row.get("center_x", 0.0))
			var sz := z - float(row.get("center_z", 0.0))
			var radius := float(row.get("radius", 0.0)) + 0.5
			if sx * sx + sz * sz < radius * radius:
				return true
		elif kind == "flood_channel":
			# Water only in the channel; the causeway keeps its top dry.
			if absf(z - float(row.get("center_z", 0.0))) < float(row.get("half_width", 0.0)) * 0.45:
				if x > float(row.get("x_min", 0.0)) and x < float(row.get("x_max", 0.0)):
					var ccx := float(row.get("causeway_x", 0.0))
					var chw := float(row.get("causeway_half_width", 0.0))
					if absf(x - ccx) > chw:
						return true
	return false


func _segment_blocks(seg: Dictionary, x: float, z: float, feet_y: float) -> bool:
	if String(seg.get("part", "wall")) == "gap_marker":
		return false
	if feet_y >= float(seg.get("top_y", 0.0)) - 0.05:
		return false
	if feet_y + BODY_HEIGHT_M <= float(seg.get("base_y", 0.0)) + 0.05:
		return false
	var rel_x := x - float(seg.get("center_x", 0.0))
	var rel_z := z - float(seg.get("center_z", 0.0))
	var along := rel_x * float(seg.get("ux", 0.0)) + rel_z * float(seg.get("uz", 0.0))
	if absf(along) > float(seg.get("length_m", 0.0)) * 0.5 + WALL_MARGIN_M:
		return false
	var across := -rel_x * float(seg.get("uz", 0.0)) + rel_z * float(seg.get("ux", 0.0))
	return absf(across) <= float(seg.get("thickness_m", 0.0)) * 0.5 + WALL_MARGIN_M


func _box_blocks(box: Dictionary, x: float, z: float, feet_y: float) -> bool:
	if not bool(box.get("blocks", false)):
		return false
	if feet_y >= float(box.get("top_y", 0.0)) - 0.05:
		return false
	if feet_y + BODY_HEIGHT_M <= float(box.get("base_y", 0.0)) + 0.05:
		return false
	var hx := float(box.get("size_x", 0.0)) * 0.5 + 0.08
	var hz := float(box.get("size_z", 0.0)) * 0.5 + 0.08
	return absf(x - float(box.get("center_x", 0.0))) <= hx and absf(z - float(box.get("center_z", 0.0))) <= hz


func _cone_blocks(cone: Dictionary, x: float, z: float, feet_y: float) -> bool:
	if feet_y >= float(cone.get("top_y", 0.0)) - 0.05:
		return false
	var dx := x - float(cone.get("center_x", 0.0))
	var dz := z - float(cone.get("center_z", 0.0))
	var radius := float(cone.get("base_radius", 0.0)) + 0.08
	return dx * dx + dz * dz <= radius * radius


## True if the server blocks a standing body at this point. No allocation.
func blocked_at_point(x: float, z: float, feet_y: float) -> bool:
	if _is_water_blocked(x, z):
		return true
	if buckets_x <= 0 or buckets_z <= 0:
		return false
	var bx := clampi(int(x / BUCKET_M), 0, buckets_x - 1)
	var bz := clampi(int(z / BUCKET_M), 0, buckets_z - 1)
	var bucket := bz * buckets_x + bx
	for raw_seg: Variant in wall_buckets[bucket]:
		if _segment_blocks(raw_seg, x, z, feet_y):
			return true
	for raw_box: Variant in box_buckets[bucket]:
		if _box_blocks(raw_box, x, z, feet_y):
			return true
	for raw_cone: Variant in cone_buckets[bucket]:
		if _cone_blocks(raw_cone, x, z, feet_y):
			return true
	return false


func _add_bucket_item(buckets: Array, item: Variant, min_x: float, max_x: float, min_z: float, max_z: float) -> void:
	if buckets_x <= 0 or buckets_z <= 0:
		return
	var ix0 := clampi(int(floor(min_x / BUCKET_M)), 0, buckets_x - 1)
	var ix1 := clampi(int(ceil(max_x / BUCKET_M)), 0, buckets_x - 1)
	var iz0 := clampi(int(floor(min_z / BUCKET_M)), 0, buckets_z - 1)
	var iz1 := clampi(int(ceil(max_z / BUCKET_M)), 0, buckets_z - 1)
	for iz in range(iz0, iz1 + 1):
		for ix in range(ix0, ix1 + 1):
			var bucket: Array = buckets[iz * buckets_x + ix]
			bucket.append(item)


func _build_buckets() -> void:
	buckets_x = int(ceil(float(terrain.width) / BUCKET_M))
	buckets_z = int(ceil(float(terrain.depth) / BUCKET_M))
	var count := buckets_x * buckets_z
	wall_buckets = []
	box_buckets = []
	cone_buckets = []
	wall_buckets.resize(count)
	box_buckets.resize(count)
	cone_buckets.resize(count)
	for i in count:
		wall_buckets[i] = []
		box_buckets[i] = []
		cone_buckets[i] = []
	for raw_seg: Variant in terrain.wall_segments:
		var seg: Dictionary = raw_seg
		if String(seg.get("part", "wall")) == "gap_marker":
			continue
		if float(seg.get("height_m", 0.0)) <= 0.001:
			continue
		var pad := float(seg.get("thickness_m", 0.0)) * 0.5 + WALL_MARGIN_M
		_add_bucket_item(
			wall_buckets,
			seg,
			minf(float(seg.get("ax", 0.0)), float(seg.get("bx", 0.0))) - pad,
			maxf(float(seg.get("ax", 0.0)), float(seg.get("bx", 0.0))) + pad,
			minf(float(seg.get("az", 0.0)), float(seg.get("bz", 0.0))) - pad,
			maxf(float(seg.get("az", 0.0)), float(seg.get("bz", 0.0))) + pad
		)
	for raw_box: Variant in terrain.boxes:
		var box: Dictionary = raw_box
		if not bool(box.get("blocks", false)):
			continue
		var hx := float(box.get("size_x", 0.0)) * 0.5 + 0.08
		var hz := float(box.get("size_z", 0.0)) * 0.5 + 0.08
		var cx := float(box.get("center_x", 0.0))
		var cz := float(box.get("center_z", 0.0))
		_add_bucket_item(box_buckets, box, cx - hx, cx + hx, cz - hz, cz + hz)
	for raw_cone: Variant in terrain.cones:
		var cone: Dictionary = raw_cone
		var radius := float(cone.get("base_radius", 0.0)) + 0.08
		var ccx := float(cone.get("center_x", 0.0))
		var ccz := float(cone.get("center_z", 0.0))
		_add_bucket_item(cone_buckets, cone, ccx - radius, ccx + radius, ccz - radius, ccz + radius)


func _edge_clear(ax: float, az: float, bx: float, bz: float) -> bool:
	var dx: float = bx - ax
	var dz: float = bz - az
	var length: float = sqrt(dx * dx + dz * dz)
	if length <= 0.0001:
		return false
	var steps := maxi(1, int(ceil(length / SAMPLE_STEP_M)))
	var prev_x: float = ax
	var prev_z: float = az
	var prev_y: float = terrain.height_at(ax, az)
	var limit := float(terrain.slope_limit_degrees) + 0.001
	for i in range(1, steps + 1):
		var t := float(i) / float(steps)
		var sx := ax + dx * t
		var sz := az + dz * t
		var sy: float = terrain.height_at(sx, sz)
		var run: float = sqrt((sx - prev_x) * (sx - prev_x) + (sz - prev_z) * (sz - prev_z))
		if run > 0.0001:
			var slope: float = rad_to_deg(atan2(absf(sy - prev_y), run))
			if slope > limit:
				return false
		if blocked_at_point(sx, sz, sy):
			return false
		prev_x = sx
		prev_z = sz
		prev_y = sy
	return true


func _build_blocked_edges() -> void:
	var nx: int = terrain.nx
	var nz: int = terrain.nz
	var cell: float = terrain.cell
	var count := nx * nz
	blocked_right.resize(count)
	blocked_right.fill(0)
	blocked_down.resize(count)
	blocked_down.fill(0)
	for iz in nz:
		var z := float(iz) * cell
		for ix in nx:
			var idx := iz * nx + ix
			if blocked_nodes[idx] == 1:
				continue
			var x := float(ix) * cell
			if ix + 1 < nx and blocked_nodes[idx + 1] == 0:
				if not _edge_clear(x, z, x + cell, z):
					blocked_right[idx] = 1
			if iz + 1 < nz and blocked_nodes[idx + nx] == 0:
				if not _edge_clear(x, z, x, z + cell):
					blocked_down[idx] = 1


func _in_bounds(x: float, z: float) -> bool:
	return x >= 0.0 and z >= 0.0 and x <= terrain.width and z <= terrain.depth


## Server move test from one point to another using the real terrain height,
## the slope limit, and collision. No allocation in this path.
func try_step(from_x: float, from_z: float, to_x: float, to_z: float) -> bool:
	last_reason = ""
	last_slope_degrees = 0.0
	if not _in_bounds(from_x, from_z) or not _in_bounds(to_x, to_z):
		last_reason = "outside area bounds"
		return false
	var from_y: float = terrain.height_at(from_x, from_z)
	if blocked_at_point(from_x, from_z, from_y):
		last_reason = "start point blocked"
		return false
	var dx: float = to_x - from_x
	var dz: float = to_z - from_z
	var length: float = sqrt(dx * dx + dz * dz)
	if length <= 0.0001:
		last_reason = "no movement"
		return false
	var steps := maxi(1, int(ceil(length / SAMPLE_STEP_M)))
	var prev_x: float = from_x
	var prev_z: float = from_z
	var prev_y: float = from_y
	for i in range(1, steps + 1):
		var t := float(i) / float(steps)
		var sx := from_x + dx * t
		var sz := from_z + dz * t
		var sy: float = terrain.height_at(sx, sz)
		var run: float = sqrt((sx - prev_x) * (sx - prev_x) + (sz - prev_z) * (sz - prev_z))
		if run > 0.0001:
			var slope: float = rad_to_deg(atan2(absf(sy - prev_y), run))
			if slope > last_slope_degrees:
				last_slope_degrees = slope
			if slope > float(terrain.slope_limit_degrees) + 0.001:
				last_reason = "slope above server limit"
				return false
		if blocked_at_point(sx, sz, sy):
			last_reason = "blocked by wall, building or water"
			return false
		prev_x = sx
		prev_z = sz
		prev_y = sy
	moved_x = to_x
	moved_y = terrain.height_at(to_x, to_z)
	moved_z = to_z
	return true


func walk_polyline(points: Array) -> bool:
	if points.size() < 2:
		last_reason = "route has fewer than two points"
		return false
	var cur_x := float((points[0] as Vector2).x)
	var cur_z := float((points[0] as Vector2).y)
	for i in range(1, points.size()):
		var nxt: Vector2 = points[i]
		if not try_step(cur_x, cur_z, nxt.x, nxt.y):
			return false
		cur_x = nxt.x
		cur_z = nxt.y
	return true


func _mark_blocked_nodes() -> void:
	blocked_nodes.resize(terrain.nx * terrain.nz)
	blocked_nodes.fill(0)
	var cell: float = terrain.cell
	for iz in terrain.nz:
		var z := float(iz) * cell
		for ix in terrain.nx:
			var x := float(ix) * cell
			if _is_water_blocked(x, z):
				blocked_nodes[iz * terrain.nx + ix] = 1
	for raw_box: Variant in terrain.boxes:
		var box: Dictionary = raw_box
		if not bool(box.get("blocks", false)):
			continue
		var hx := float(box.get("size_x", 0.0)) * 0.5 + 0.08
		var hz := float(box.get("size_z", 0.0)) * 0.5 + 0.08
		var cx := float(box.get("center_x", 0.0))
		var cz := float(box.get("center_z", 0.0))
		var ix0 := clampi(int(floor((cx - hx) / cell)), 0, terrain.nx - 1)
		var ix1 := clampi(int(ceil((cx + hx) / cell)), 0, terrain.nx - 1)
		var iz0 := clampi(int(floor((cz - hz) / cell)), 0, terrain.nz - 1)
		var iz1 := clampi(int(ceil((cz + hz) / cell)), 0, terrain.nz - 1)
		for iz in range(iz0, iz1 + 1):
			var z := float(iz) * cell
			for ix in range(ix0, ix1 + 1):
				var x := float(ix) * cell
				var y: float = terrain.heights[iz * terrain.nx + ix]
				if _box_blocks(box, x, z, y):
					blocked_nodes[iz * terrain.nx + ix] = 1
	for raw_seg: Variant in terrain.wall_segments:
		var seg: Dictionary = raw_seg
		if String(seg.get("part", "wall")) == "gap_marker":
			continue
		if float(seg.get("top_y", 0.0)) <= float(seg.get("base_y", 0.0)) + 0.05:
			continue
		var pad := float(seg.get("thickness_m", 0.0)) * 0.5 + WALL_MARGIN_M
		var min_x := minf(float(seg.get("ax", 0.0)), float(seg.get("bx", 0.0))) - pad
		var max_x := maxf(float(seg.get("ax", 0.0)), float(seg.get("bx", 0.0))) + pad
		var min_z := minf(float(seg.get("az", 0.0)), float(seg.get("bz", 0.0))) - pad
		var max_z := maxf(float(seg.get("az", 0.0)), float(seg.get("bz", 0.0))) + pad
		var ix0 := clampi(int(floor(min_x / cell)), 0, terrain.nx - 1)
		var ix1 := clampi(int(ceil(max_x / cell)), 0, terrain.nx - 1)
		var iz0 := clampi(int(floor(min_z / cell)), 0, terrain.nz - 1)
		var iz1 := clampi(int(ceil(max_z / cell)), 0, terrain.nz - 1)
		for iz in range(iz0, iz1 + 1):
			var z := float(iz) * cell
			for ix in range(ix0, ix1 + 1):
				var x := float(ix) * cell
				var y2: float = terrain.heights[iz * terrain.nx + ix]
				if _segment_blocks(seg, x, z, y2):
					blocked_nodes[iz * terrain.nx + ix] = 1
	for raw_cone: Variant in terrain.cones:
		var cone: Dictionary = raw_cone
		var radius := float(cone.get("base_radius", 0.0)) + 0.08
		var cx2 := float(cone.get("center_x", 0.0))
		var cz2 := float(cone.get("center_z", 0.0))
		var ix0 := clampi(int(floor((cx2 - radius) / cell)), 0, terrain.nx - 1)
		var ix1 := clampi(int(ceil((cx2 + radius) / cell)), 0, terrain.nx - 1)
		var iz0 := clampi(int(floor((cz2 - radius) / cell)), 0, terrain.nz - 1)
		var iz1 := clampi(int(ceil((cz2 + radius) / cell)), 0, terrain.nz - 1)
		for iz in range(iz0, iz1 + 1):
			var z := float(iz) * cell
			for ix in range(ix0, ix1 + 1):
				var x := float(ix) * cell
				var y3: float = terrain.heights[iz * terrain.nx + ix]
				if _cone_blocks(cone, x, z, y3):
					blocked_nodes[iz * terrain.nx + ix] = 1


func node_of(x: float, z: float) -> int:
	var ix := clampi(int(round(x / terrain.cell)), 0, terrain.nx - 1)
	var iz := clampi(int(round(z / terrain.cell)), 0, terrain.nz - 1)
	return iz * terrain.nx + ix


func reachability_tree(start_x: float, start_z: float) -> Dictionary:
	if terrain == null or blocked_nodes.is_empty():
		return {}
	var nx: int = terrain.nx
	var nz: int = terrain.nz
	var start_node := node_of(start_x, start_z)
	var count := nx * nz
	var reachable := PackedByteArray()
	reachable.resize(count)
	reachable.fill(0)
	var parent := PackedInt32Array()
	parent.resize(count)
	parent.fill(-1)
	var order := PackedInt32Array()
	if blocked_nodes[start_node] == 1:
		return {"reachable": reachable, "parent": parent, "order": order, "start_node": start_node}
	var queue := PackedInt32Array()
	queue.resize(count)
	var head := 0
	var tail := 0
	queue[tail] = start_node
	tail += 1
	reachable[start_node] = 1
	order.append(start_node)
	while head < tail:
		var cur := queue[head]
		head += 1
		var ix: int = cur % nx
		var iz: int = int(cur / float(nx))
		for dir in 4:
			var nix := ix
			var niz := iz
			if dir == 0:
				if ix + 1 >= nx or blocked_right[cur] == 1:
					continue
				nix = ix + 1
			elif dir == 1:
				if ix <= 0 or blocked_right[cur - 1] == 1:
					continue
				nix = ix - 1
			elif dir == 2:
				if iz + 1 >= nz or blocked_down[cur] == 1:
					continue
				niz = iz + 1
			else:
				if iz <= 0 or blocked_down[cur - nx] == 1:
					continue
				niz = iz - 1
			var nidx := niz * nx + nix
			if reachable[nidx] == 1 or blocked_nodes[nidx] == 1:
				continue
			reachable[nidx] = 1
			parent[nidx] = cur
			order.append(nidx)
			queue[tail] = nidx
			tail += 1
	return {"reachable": reachable, "parent": parent, "order": order, "start_node": start_node}


func reachable_from(start_x: float, start_z: float, target_x: float, target_z: float) -> bool:
	if terrain == null or blocked_nodes.is_empty():
		return false
	var tree := reachability_tree(start_x, start_z)
	if tree.is_empty():
		return false
	var reachable: PackedByteArray = tree["reachable"]
	var target_node := node_of(target_x, target_z)
	return reachable[target_node] == 1
