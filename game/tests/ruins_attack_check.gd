extends SceneTree
## Blocking attack check for the Grey Saddle ruins: full 3 m grid sweep, water
## approaches, wall crossings, front-door routes, chunk budget and unload,
## two-build determinism, allocation source guard and measured sweep time.
## Run with:
##   godot --headless --path game --script res://tests/ruins_attack_check.gd

const RuinsServer := preload("res://server/world_ruins.gd")
const Ruins3D := preload("res://world3d/ruins_3d.gd")
const RuinsTerrain := preload("res://world/ruins_terrain.gd")
const BODY_HEIGHT_M := 1.8
const PLAIN_BLOCKED := "blocked by wall, building or water"
const PLAIN_SLOPE := "slope above server limit"
const MAX_ATTACK_DISTANCE_M := 800.0
# Runtime memory budget. Measured on Godot 4.4 headless for the 3 m grid sweep
# after one-time server setup: both the first and second sweep added 0 bytes to
# OS.get_static_memory_usage() and Performance.MEMORY_STATIC, with 0 object and
# 0 node growth (objects 1429, nodes 0). The budget is fixed at 1024 bytes
# (1 KiB), rounded up from the measured 0 bytes as allocator or script-cache
# headroom. It still catches any per-step leak: the 16-step leak fixture added
# 16 objects and 23216 static bytes, and one byte per step over 108492 steps
# would also exceed 1024 bytes.
const SWEEP_STATIC_MEMORY_BUDGET_BYTES := 1024
const LEAK_FIXTURE_STEPS := 16

var failures: Array = []
var sweep_total := 0
var sweep_reachable_count := 0
var sweep_edge_checked := 0
var sweep_unreachable_ok := 0
var sweep_max_slope := 0.0


func _check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)


func _initialize() -> void:
	var server := RuinsServer.new()
	var sweep_start := Time.get_ticks_usec()  # P58 allowed: prints measured sweep time only, never a pass/fail bound
	if not server.setup():
		_fail("server setup failed: " + "; ".join(server.errors))
		return
	var terrain: RefCounted = server.terrain
	# Runtime memory proof: one-time setup is done, then measure the grid
	# movement and blocking sweep twice with Godot's own runtime figures.
	var before1_os := OS.get_static_memory_usage()
	var before1_perf := int(Performance.get_monitor(Performance.MEMORY_STATIC))
	var before1_obj := int(Performance.get_monitor(Performance.OBJECT_COUNT))
	var before1_nodes := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	_run_grid_sweep(server, terrain, "sweep 1")
	var after1_os := OS.get_static_memory_usage()
	var after1_perf := int(Performance.get_monitor(Performance.MEMORY_STATIC))
	var after1_obj := int(Performance.get_monitor(Performance.OBJECT_COUNT))
	var after1_nodes := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var sweep_usec := Time.get_ticks_usec() - sweep_start  # P58 allowed: prints measured sweep time only, never a pass/fail bound
	var s_total := sweep_total
	var s_reachable := sweep_reachable_count
	var s_edges := sweep_edge_checked
	var s_unreachable := sweep_unreachable_ok
	var s_max_slope := sweep_max_slope
	var before2_os := OS.get_static_memory_usage()
	var before2_perf := int(Performance.get_monitor(Performance.MEMORY_STATIC))
	var before2_obj := int(Performance.get_monitor(Performance.OBJECT_COUNT))
	var before2_nodes := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	_run_grid_sweep(server, terrain, "sweep 2")
	var after2_os := OS.get_static_memory_usage()
	var after2_perf := int(Performance.get_monitor(Performance.MEMORY_STATIC))
	var after2_obj := int(Performance.get_monitor(Performance.OBJECT_COUNT))
	var after2_nodes := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	print(
		"RUINS ATTACK sweep 3 m grid: %d cells, %d reachable (%d tree edges), %d unreachable, %d direct refusals, max slope %.2f deg"
		% [s_total, s_reachable, s_edges, s_total - s_reachable, s_unreachable, s_max_slope]
	)
	print("RUINS ATTACK sweep measured time %.1f ms (setup + tree + all direct refusals)" % [float(sweep_usec) / 1000.0])
	print(
		"RUINS ATTACK memory sweep 1 before: OS static %d bytes, Performance static %d bytes, objects %d, nodes %d"
		% [before1_os, before1_perf, before1_obj, before1_nodes]
	)
	print(
		"RUINS ATTACK memory sweep 1 after: OS static %d bytes, Performance static %d bytes, objects %d, nodes %d"
		% [after1_os, after1_perf, after1_obj, after1_nodes]
	)
	print(
		"RUINS ATTACK memory sweep 1 growth: OS static %d bytes, Performance static %d bytes, objects %d, nodes %d"
		% [after1_os - before1_os, after1_perf - before1_perf, after1_obj - before1_obj, after1_nodes - before1_nodes]
	)
	print(
		"RUINS ATTACK memory sweep 2 before: OS static %d bytes, Performance static %d bytes, objects %d, nodes %d"
		% [before2_os, before2_perf, before2_obj, before2_nodes]
	)
	print(
		"RUINS ATTACK memory sweep 2 after: OS static %d bytes, Performance static %d bytes, objects %d, nodes %d"
		% [after2_os, after2_perf, after2_obj, after2_nodes]
	)
	print(
		"RUINS ATTACK memory sweep 2 growth: OS static %d bytes, Performance static %d bytes, objects %d, nodes %d"
		% [after2_os - before2_os, after2_perf - before2_perf, after2_obj - before2_obj, after2_nodes - before2_nodes]
	)
	var mem_violations: Array = []
	mem_violations.append_array(
		_memory_guard_violations(
			"sweep 1",
			before1_os,
			before1_perf,
			before1_obj,
			before1_nodes,
			after1_os,
			after1_perf,
			after1_obj,
			after1_nodes,
			SWEEP_STATIC_MEMORY_BUDGET_BYTES
		)
	)
	mem_violations.append_array(
		_memory_guard_violations(
			"sweep 2",
			before2_os,
			before2_perf,
			before2_obj,
			before2_nodes,
			after2_os,
			after2_perf,
			after2_obj,
			after2_nodes,
			SWEEP_STATIC_MEMORY_BUDGET_BYTES
		)
	)
	if mem_violations.is_empty():
		print(
			"RUINS ATTACK runtime memory guard passed: static budget %d bytes per sweep, objects and nodes flat; growth %d and %d bytes"
			% [SWEEP_STATIC_MEMORY_BUDGET_BYTES, after1_os - before1_os, after2_os - before2_os]
		)
	else:
		print("RUINS ATTACK runtime memory guard FAIL: " + "; ".join(mem_violations))
		for raw_violation: Variant in mem_violations:
			failures.append(String(raw_violation))

	# 2. Water: no standing point inside the river, spring, cistern or reservoir
	# and a step from a dry approach in each of 8 directions is refused.
	_test_water(server, terrain)
	# 3. Walls: ring, inner, outer and hillside wall block from both sides at
	# every part of their vertical span, and no crossing step passes.
	_test_walls(server, terrain)
	# 4. Front door: ramp, causeway, gorge mouth road and hill ramp are passable
	# and the walked positions stay within one grid cell of the intended path.
	_test_front_door(server, terrain)
	# 5. Chunk budget and unloading, counted from the built scene.
	_test_chunks_and_determinism()
	# 7. Runtime memory is the primary allocation proof; source tokens stay as
	# the second net, and a leak fixture proves the memory guard can fail.
	_test_no_alloc_source()
	_test_memory_leak_fixture()

	if failures.is_empty():
		print("RUINS ATTACK OK")
		quit(0)
	else:
		_fail("; ".join(failures.slice(0, mini(12, failures.size()))))


func _run_grid_sweep(server: RefCounted, terrain: RefCounted, run_label: String) -> void:
	var start: Vector2 = terrain.start
	var tree: Dictionary = server.reachability_tree(start.x, start.y)
	if tree.is_empty():
		_check(false, run_label + " server reachability tree is empty")
		return
	var nx: int = terrain.nx
	var nz: int = terrain.nz
	var cell: float = terrain.cell
	var total: int = nx * nz
	var reachable: PackedByteArray = tree["reachable"]
	var parent: PackedInt32Array = tree["parent"]
	var order: PackedInt32Array = tree["order"]
	var start_node: int = int(tree["start_node"])
	var limit: float = float(terrain.slope_limit_degrees)

	# 1. Grid sweep: every reachable tree edge passes the real server step and
	# slope limit; every unreachable cell refuses a direct walk from its nearest
	# reachable cell with the existing plain refusal.
	var edge_failures := 0
	var edge_checked := 0
	var max_slope := 0.0
	var first_edge := ""
	for oi in order.size():
		var idx: int = order[oi]
		if idx == start_node:
			continue
		var pidx: int = parent[idx]
		if pidx < 0:
			edge_failures += 1
			if first_edge.is_empty():
				first_edge = "node %d has no parent" % idx
			continue
		var ax: float = float(pidx % nx) * cell
		var az: float = float(int(pidx / float(nx))) * cell
		var bx: float = float(idx % nx) * cell
		var bz: float = float(int(idx / float(nx))) * cell
		edge_checked += 1
		var edge_ok: bool = server.try_step(ax, az, bx, bz)
		if not edge_ok:
			edge_failures += 1
			if first_edge.is_empty():
				first_edge = "(%.1f,%.1f)->(%.1f,%.1f) %s" % [ax, az, bx, bz, String(server.last_reason)]
		else:
			var slope: float = float(server.last_slope_degrees)
			if slope > max_slope:
				max_slope = slope
	if edge_failures != 0:
		_check(false, "%s reachable tree edges failed try_step: %d, first %s" % [run_label, edge_failures, first_edge])
	if max_slope > limit + 0.001:
		_check(false, "%s reachable tree walk stood on %.3f deg > %.3f" % [run_label, max_slope, limit])
	var reachable_count := order.size()
	var nearest := _nearest_reachable_map(nx, nz, reachable, order)
	var unreachable_ok := 0
	var unreachable_failures := 0
	var unreachable_bad_reason := 0
	var first_unreachable := ""
	for idx in total:
		if reachable[idx] == 1:
			continue
		var src: int = nearest[idx]
		if src < 0:
			unreachable_failures += 1
			if first_unreachable.is_empty():
				first_unreachable = "cell %d has no reachable neighbour" % idx
			continue
		var ix: int = idx % nx
		var iz: int = int(idx / float(nx))
		var six: int = src % nx
		var siz: int = int(src / float(nx))
		var step_ok: bool = server.try_step(float(six) * cell, float(siz) * cell, float(ix) * cell, float(iz) * cell)
		if step_ok:
			unreachable_failures += 1
			if first_unreachable.is_empty():
				first_unreachable = "direct walk into unreachable cell (%d,%d) passed" % [ix, iz]
		else:
			var reason: String = String(server.last_reason)
			if reason != PLAIN_SLOPE and reason != PLAIN_BLOCKED:
				unreachable_bad_reason += 1
				if first_unreachable.is_empty():
					first_unreachable = "cell (%d,%d) refused with '%s'" % [ix, iz, reason]
			else:
				unreachable_ok += 1
	if unreachable_failures != 0:
		_check(false, "%s unreachable direct attempts passed or lost source: %d, first %s" % [run_label, unreachable_failures, first_unreachable])
	if unreachable_bad_reason != 0:
		_check(false, "%s unreachable direct attempts used a non-plain refusal: %d, first %s" % [run_label, unreachable_bad_reason, first_unreachable])
	sweep_total = total
	sweep_reachable_count = reachable_count
	sweep_edge_checked = edge_checked
	sweep_unreachable_ok = unreachable_ok
	sweep_max_slope = max_slope


func _memory_guard_violations(
	label: String,
	os_before: int,
	perf_before: int,
	obj_before: int,
	node_before: int,
	os_after: int,
	perf_after: int,
	obj_after: int,
	node_after: int,
	budget_bytes: int
) -> Array:
	var out: Array = []
	if obj_after != obj_before:
		out.append("%s object count changed %d -> %d (must stay flat)" % [label, obj_before, obj_after])
	if node_after != node_before:
		out.append("%s node count changed %d -> %d (must stay flat)" % [label, node_before, node_after])
	var os_growth: int = os_after - os_before
	if os_growth > budget_bytes:
		out.append("%s OS static memory grew %d bytes > budget %d" % [label, os_growth, budget_bytes])
	var perf_growth: int = perf_after - perf_before
	if perf_growth > budget_bytes:
		out.append("%s Performance static memory grew %d bytes > budget %d" % [label, perf_growth, budget_bytes])
	return out


func _test_memory_leak_fixture() -> void:
	var leaked: Array = []
	var before_os := OS.get_static_memory_usage()
	var before_perf := int(Performance.get_monitor(Performance.MEMORY_STATIC))
	var before_obj := int(Performance.get_monitor(Performance.OBJECT_COUNT))
	var before_nodes := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	for step in LEAK_FIXTURE_STEPS:
		var leak_node := Node.new()
		leak_node.name = "RuinsLeakFixture_%d" % step
		get_root().add_child(leak_node)
		leaked.append(leak_node)
	var after_os := OS.get_static_memory_usage()
	var after_perf := int(Performance.get_monitor(Performance.MEMORY_STATIC))
	var after_obj := int(Performance.get_monitor(Performance.OBJECT_COUNT))
	var after_nodes := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	print(
		"RUINS ATTACK leak fixture before: OS static %d bytes, Performance static %d bytes, objects %d, nodes %d"
		% [before_os, before_perf, before_obj, before_nodes]
	)
	print(
		"RUINS ATTACK leak fixture after: OS static %d bytes, Performance static %d bytes, objects %d, nodes %d"
		% [after_os, after_perf, after_obj, after_nodes]
	)
	var violations: Array = _memory_guard_violations(
		"leak fixture",
		before_os,
		before_perf,
		before_obj,
		before_nodes,
		after_os,
		after_perf,
		after_obj,
		after_nodes,
		SWEEP_STATIC_MEMORY_BUDGET_BYTES
	)
	var object_flagged := false
	for raw_violation: Variant in violations:
		var violation := String(raw_violation)
		if violation.contains("object count"):
			object_flagged = true
	var rejected: bool = not violations.is_empty()
	_check(rejected, "leak fixture that leaks one node per step was not rejected")
	_check(
		object_flagged,
		"leak fixture did not trigger the object count check: " + "; ".join(violations)
	)
	print(
		"RUINS ATTACK leak fixture: %d steps, %d leaked nodes, rejected=%s (%s)"
		% [LEAK_FIXTURE_STEPS, leaked.size(), str(rejected), "; ".join(violations)]
	)
	var static_before := 100000
	var static_after := static_before + SWEEP_STATIC_MEMORY_BUDGET_BYTES + 1
	var static_violations: Array = _memory_guard_violations(
		"static budget fixture",
		static_before,
		static_before,
		10,
		10,
		static_after,
		static_after,
		10,
		10,
		SWEEP_STATIC_MEMORY_BUDGET_BYTES
	)
	var static_rejected: bool = static_violations.size() == 2
	_check(static_rejected, "static budget fixture over budget was not rejected: " + "; ".join(static_violations))
	if static_rejected:
		print(
			"RUINS ATTACK static budget fixture: growth %d bytes over budget %d bytes rejected"
			% [SWEEP_STATIC_MEMORY_BUDGET_BYTES + 1, SWEEP_STATIC_MEMORY_BUDGET_BYTES]
		)
	var node_violations: Array = _memory_guard_violations(
		"node count fixture",
		10,
		10,
		10,
		10,
		10,
		10,
		10,
		11,
		SWEEP_STATIC_MEMORY_BUDGET_BYTES
	)
	var node_rejected: bool = node_violations.size() == 1 and String(node_violations[0]).contains("node count")
	_check(node_rejected, "node count fixture over flat limit was not rejected: " + "; ".join(node_violations))
	if node_rejected:
		print("RUINS ATTACK node-count fixture: node count +1 rejected")
	for raw_node: Variant in leaked:
		var node: Node = raw_node
		get_root().remove_child(node)
		node.free()


func _nearest_reachable_map(nx: int, nz: int, reachable: PackedByteArray, order: PackedInt32Array) -> PackedInt32Array:
	var count := nx * nz
	var nearest := PackedInt32Array()
	nearest.resize(count)
	nearest.fill(-1)
	var queue := PackedInt32Array()
	queue.resize(count)
	var head := 0
	var tail := 0
	for oi in order.size():
		var idx: int = order[oi]
		nearest[idx] = idx
		queue[tail] = idx
		tail += 1
	while head < tail:
		var cur: int = queue[head]
		head += 1
		var ix: int = cur % nx
		var iz: int = int(cur / float(nx))
		var src: int = nearest[cur]
		for dir in 4:
			var nix := ix
			var niz := iz
			if dir == 0:
				nix = ix + 1
			elif dir == 1:
				nix = ix - 1
			elif dir == 2:
				niz = iz + 1
			else:
				niz = iz - 1
			if nix < 0 or nix >= nx or niz < 0 or niz >= nz:
				continue
			var nidx := niz * nx + nix
			if nearest[nidx] == -1:
				nearest[nidx] = src
				queue[tail] = nidx
				tail += 1
	return nearest


func _test_water(server: RefCounted, terrain: RefCounted) -> void:
	var water_failures := 0
	var water_samples := 0
	var first_water := ""
	# West gorge river: blocked half width 7 + margin 1.5 around x = 40.
	var river_offsets: Array = [-7.4, -4.0, 0.0, 4.0, 7.4]
	var rz := 65.0
	while rz <= 735.0:
		for raw_dx: Variant in river_offsets:
			var dx: float = float(raw_dx)
			var wx: float = 40.0 + dx
			var wh: float = terrain.height_at(wx, rz)
			water_samples += 1
			var blocked: bool = server.blocked_at_point(wx, rz, wh)
			if not blocked:
				water_failures += 1
				if first_water.is_empty():
					first_water = "river dry at (%.1f, %.1f)" % [wx, rz]
		rz += 20.0
	# East spring: blocked radius 6 + 0.5 around (970, 350).
	for ix in range(-6, 7):
		for iz in range(-6, 7):
			var sx: float = 970.0 + float(ix)
			var sz: float = 350.0 + float(iz)
			if float(ix * ix + iz * iz) > 38.0:
				continue
			var sh: float = terrain.height_at(sx, sz)
			water_samples += 1
			var sblocked: bool = server.blocked_at_point(sx, sz, sh)
			if not sblocked:
				water_failures += 1
				if first_water.is_empty():
					first_water = "spring dry at (%.1f, %.1f)" % [sx, sz]
	# Cistern: blocked box 6 x 6 around (710, 455).
	for ix in range(-2, 3):
		for iz in range(-2, 3):
			var cx: float = 710.0 + float(ix)
			var cz: float = 455.0 + float(iz)
			var ch: float = terrain.height_at(cx, cz)
			water_samples += 1
			var cblocked: bool = server.blocked_at_point(cx, cz, ch)
			if not cblocked:
				water_failures += 1
				if first_water.is_empty():
					first_water = "cistern dry at (%.1f, %.1f)" % [cx, cz]
	# Reservoir: blocked ellipse radius 75 x 50 around (260, 790), factor 0.96.
	for ix in range(-72, 73, 6):
		for iz in range(-48, 49, 6):
			var ex: float = float(ix) / 75.0
			var ez: float = float(iz) / 50.0
			if ex * ex + ez * ez >= 0.94:
				continue
			var rx: float = 260.0 + float(ix)
			var rzz: float = 790.0 + float(iz)
			var rh: float = terrain.height_at(rx, rzz)
			water_samples += 1
			var rblocked: bool = server.blocked_at_point(rx, rzz, rh)
			if not rblocked:
				water_failures += 1
				if first_water.is_empty():
					first_water = "reservoir dry at (%.1f, %.1f)" % [rx, rzz]
	_check(water_failures == 0, "water standing positions accepted: %d, first %s" % [water_failures, first_water])
	var bodies: Array = [
		{"name": "river", "points": [Vector2(40.0, 100.0), Vector2(40.0, 300.0), Vector2(40.0, 500.0), Vector2(40.0, 700.0)]},
		{"name": "spring", "points": [Vector2(970.0, 350.0)]},
		{"name": "cistern", "points": [Vector2(710.0, 455.0)]},
		{"name": "reservoir", "points": [Vector2(260.0, 790.0)]},
	]
	var dirs: Array = [
		Vector2(1.0, 0.0),
		Vector2(0.70710678, 0.70710678),
		Vector2(0.0, 1.0),
		Vector2(-0.70710678, 0.70710678),
		Vector2(-1.0, 0.0),
		Vector2(-0.70710678, -0.70710678),
		Vector2(0.0, -1.0),
		Vector2(0.70710678, -0.70710678),
	]
	var approach_cases := 0
	var approach_failures := 0
	var first_approach := ""
	for raw_body: Variant in bodies:
		var body: Dictionary = raw_body
		var body_name := String(body["name"])
		var body_points: Array = body["points"]
		for raw_point: Variant in body_points:
			var point: Vector2 = raw_point
			for raw_dir: Variant in dirs:
				var dir: Vector2 = raw_dir
				var dry: Vector2 = _dry_point_from(server, terrain, point.x, point.y, dir)
				approach_cases += 1
				if dry.x < 0.0:
					approach_failures += 1
					if first_approach.is_empty():
						first_approach = "%s no dry approach from (%.2f,%.2f)" % [body_name, dir.x, dir.y]
					continue
				var ok: bool = server.try_step(dry.x, dry.y, point.x, point.y)
				if ok:
					approach_failures += 1
					if first_approach.is_empty():
						first_approach = "%s approach (%.1f,%.1f)->(%.1f,%.1f) passed" % [body_name, dry.x, dry.y, point.x, point.y]
				else:
					var reason: String = String(server.last_reason)
					if reason != PLAIN_BLOCKED:
						approach_failures += 1
						if first_approach.is_empty():
							first_approach = "%s wrong refusal: %s" % [body_name, reason]
	_check(approach_failures == 0, "water approach steps: %d failures, first %s" % [approach_failures, first_approach])
	print("RUINS ATTACK water: %d standing samples blocked, %d approach steps refused" % [water_samples, approach_cases])


func _dry_point_from(server: RefCounted, terrain: RefCounted, cx: float, cz: float, dir: Vector2) -> Vector2:
	var distance := 2.0
	while distance <= MAX_ATTACK_DISTANCE_M:
		var px: float = cx + dir.x * distance
		var pz: float = cz + dir.y * distance
		if px >= 0.0 and px <= 1200.0 and pz >= 0.0 and pz <= 900.0:
			var h: float = terrain.height_at(px, pz)
			var blocked: bool = server.blocked_at_point(px, pz, h)
			if not blocked:
				return Vector2(px, pz)
		distance += 1.0
	return Vector2(-1.0, -1.0)


func _test_walls(server: RefCounted, terrain: RefCounted) -> void:
	var wall_ids: Array = ["ring_wall", "inner_wall", "outer_wall", "hillside_wall"]
	var segment_counts: Dictionary = {}
	var vertical_checks := 0
	var crossing_checks := 0
	var wall_failures := 0
	var first_wall := ""
	for raw_fid: Variant in wall_ids:
		var fid := String(raw_fid)
		var seg_count := 0
		for raw_seg: Variant in terrain.wall_segments:
			var seg: Dictionary = raw_seg
			if String(seg.get("feature_id", "")) != fid:
				continue
			if String(seg.get("part", "wall")) != "wall":
				continue
			seg_count += 1
			var mx: float = float(seg.get("center_x", 0.0))
			var mz: float = float(seg.get("center_z", 0.0))
			var base_y: float = float(seg.get("base_y", 0.0))
			var top_y: float = float(seg.get("top_y", 0.0))
			var thickness: float = float(seg.get("thickness_m", 0.0))
			var hy: float = base_y - BODY_HEIGHT_M + 0.1
			while hy <= top_y - 0.06:
				vertical_checks += 1
				var blocked_here: bool = server.blocked_at_point(mx, mz, hy)
				if not blocked_here:
					wall_failures += 1
					if first_wall.is_empty():
						first_wall = "%s open at height %.2f (base %.2f top %.2f)" % [fid, hy, base_y, top_y]
				hy += 0.25
			var ground_h: float = terrain.height_at(mx, mz)
			var ground_blocked: bool = server.blocked_at_point(mx, mz, ground_h)
			if not ground_blocked:
				wall_failures += 1
				if first_wall.is_empty():
					first_wall = "%s ground point open at (%.1f,%.1f)" % [fid, mx, mz]
			var perp_x: float = -float(seg.get("uz", 0.0))
			var perp_z: float = float(seg.get("ux", 0.0))
			var offset: float = thickness * 0.5 + 2.0
			var ax: float = mx + perp_x * offset
			var az: float = mz + perp_z * offset
			var bx: float = mx - perp_x * offset
			var bz: float = mz - perp_z * offset
			var ah: float = terrain.height_at(ax, az)
			var bh: float = terrain.height_at(bx, bz)
			var aside_blocked: bool = server.blocked_at_point(ax, az, ah)
			var bside_blocked: bool = server.blocked_at_point(bx, bz, bh)
			if aside_blocked or bside_blocked:
				wall_failures += 1
				if first_wall.is_empty():
					first_wall = "%s side start blocked at (%.1f,%.1f)/(%.1f,%.1f)" % [fid, ax, az, bx, bz]
				continue
			for direction in 2:
				var fx: float = ax if direction == 0 else bx
				var fz: float = az if direction == 0 else bz
				var tx: float = bx if direction == 0 else ax
				var tz: float = bz if direction == 0 else az
				crossing_checks += 1
				var cross_ok: bool = server.try_step(fx, fz, tx, tz)
				if cross_ok:
					wall_failures += 1
					if first_wall.is_empty():
						first_wall = "%s crossed at (%.1f,%.1f)" % [fid, mx, mz]
				else:
					var reason: String = String(server.last_reason)
					if reason != PLAIN_BLOCKED:
						wall_failures += 1
						if first_wall.is_empty():
							first_wall = "%s wrong refusal at (%.1f,%.1f): %s" % [fid, mx, mz, reason]
		segment_counts[fid] = seg_count
		_check(seg_count > 0, "wall %s has no wall segments" % fid)
	_check(wall_failures == 0, "wall checks failed: %d, first %s" % [wall_failures, first_wall])
	print(
		"RUINS ATTACK walls: ring %d, inner %d, outer %d, hillside %d segments; %d vertical checks, %d crossing steps all blocked"
		% [
			int(segment_counts.get("ring_wall", 0)),
			int(segment_counts.get("inner_wall", 0)),
			int(segment_counts.get("outer_wall", 0)),
			int(segment_counts.get("hillside_wall", 0)),
			vertical_checks,
			crossing_checks,
		]
	)


func _test_front_door(server: RefCounted, terrain: RefCounted) -> void:
	var path_by_id: Dictionary = {}
	for raw_path: Variant in terrain.path_rows:
		var row: Dictionary = raw_path
		path_by_id[String(row.get("feature_id", ""))] = row
	var ramp_row: Dictionary = path_by_id.get("road_ramp", {})
	var causeway_row: Dictionary = path_by_id.get("causeway", {})
	var gorge_row: Dictionary = path_by_id.get("gorge_road", {})
	var hill_row: Dictionary = path_by_id.get("hill_ramp", {})
	_check(not ramp_row.is_empty(), "road_ramp path data missing")
	_check(not causeway_row.is_empty(), "causeway path data missing")
	_check(not gorge_row.is_empty(), "gorge_road path data missing")
	_check(not hill_row.is_empty(), "hill_ramp path data missing")
	if ramp_row.is_empty() or causeway_row.is_empty() or gorge_row.is_empty() or hill_row.is_empty():
		return
	var ramp_route: Array = []
	for raw: Variant in ramp_row["points"]:
		ramp_route.append(raw)
	for raw: Variant in causeway_row["points"]:
		var p: Vector2 = raw
		if ramp_route.is_empty() or (ramp_route[ramp_route.size() - 1] as Vector2) != p:
			ramp_route.append(p)
	var gorge_route: Array = []
	for raw: Variant in gorge_row["points"]:
		gorge_route.append(raw)
	var hill_route: Array = []
	for raw: Variant in hill_row["points"]:
		hill_route.append(raw)
	hill_route.append(Vector2(300.0, 318.0))
	var routes: Array = [
		{"name": "ramp+causeway", "points": ramp_route},
		{"name": "gorge_road", "points": gorge_route},
		{"name": "hill_ramp", "points": hill_route},
	]
	var grid_cell: float = terrain.cell
	var route_failures := 0
	var first_route := ""
	var route_parts: Array = []
	for raw_route: Variant in routes:
		var route: Dictionary = raw_route
		var name := String(route["name"])
		var points: Array = route["points"]
		var result: Dictionary = _walk_route(server, points)
		var ok: bool = bool(result["ok"])
		var max_dev: float = float(result["max_dev"])
		var steps: int = int(result["steps"])
		if not ok:
			route_failures += 1
			if first_route.is_empty():
				first_route = "%s at step %d: %s" % [name, steps, String(result["reason"])]
		elif max_dev > grid_cell + 0.001:
			route_failures += 1
			if first_route.is_empty():
				first_route = "%s left path by %.2f m > %.2f m" % [name, max_dev, grid_cell]
		route_parts.append("%s %.2f m / %.1f m" % [name, max_dev, grid_cell])
	_check(route_failures == 0, "front door routes failed: %d, first %s" % [route_failures, first_route])
	print("RUINS ATTACK front door passable, max deviation: " + ", ".join(route_parts))


func _walk_route(server: RefCounted, route: Array) -> Dictionary:
	if route.size() < 2:
		return {"ok": false, "reason": "route too short", "max_dev": 0.0, "steps": 0}
	var first: Vector2 = route[0]
	var cur_x: float = first.x
	var cur_z: float = first.y
	var max_dev := 0.0
	var steps_done := 0
	for i in range(route.size() - 1):
		var a: Vector2 = route[i]
		var b: Vector2 = route[i + 1]
		var length: float = a.distance_to(b)
		var steps := maxi(1, int(ceil(length / 1.0)))
		for s in range(1, steps + 1):
			var t := float(s) / float(steps)
			var nx: float = a.x + (b.x - a.x) * t
			var nz: float = a.y + (b.y - a.y) * t
			var ok: bool = server.try_step(cur_x, cur_z, nx, nz)
			steps_done += 1
			if not ok:
				return {"ok": false, "reason": String(server.last_reason), "max_dev": max_dev, "steps": steps_done}
			cur_x = float(server.moved_x)
			cur_z = float(server.moved_z)
			var dev: float = _distance_to_polyline(cur_x, cur_z, route)
			if dev > max_dev:
				max_dev = dev
	return {"ok": true, "reason": "", "max_dev": max_dev, "steps": steps_done}


func _distance_to_polyline(px: float, pz: float, route: Array) -> float:
	var best := 1.0e20
	for i in range(route.size() - 1):
		var a: Vector2 = route[i]
		var b: Vector2 = route[i + 1]
		var dx: float = b.x - a.x
		var dz: float = b.y - a.y
		var len2: float = dx * dx + dz * dz
		var t := 0.0
		if len2 > 0.000001:
			t = clampf(((px - a.x) * dx + (pz - a.y) * dz) / len2, 0.0, 1.0)
		var cx: float = a.x + dx * t
		var cz: float = a.y + dz * t
		var d: float = sqrt((px - cx) * (px - cx) + (pz - cz) * (pz - cz))
		if d < best:
			best = d
	return best


func _test_chunks_and_determinism() -> void:
	var builder_a := Ruins3D.new()
	var built_a: bool = builder_a.build()
	get_root().add_child(builder_a)
	if not built_a:
		_check(false, "3D build A failed: " + "; ".join(builder_a.errors))
		return
	var budget: int = builder_a.chunk_budget
	_check(budget == 80, "chunk budget is not 80: %d" % budget)
	var far_counts: Dictionary = _terrain_node_counts(builder_a)
	var far_meshes: int = int(far_counts["meshes"])
	var far_bodies: int = int(far_counts["bodies"])
	var far_active: int = builder_a.terrain_chunks.size()
	_check(far_active <= budget, "active terrain chunks %d exceed budget %d at farthest view" % [far_active, budget])
	_check(builder_a.terrain_collision_shapes <= budget, "terrain collision shapes %d exceed budget %d" % [builder_a.terrain_collision_shapes, budget])
	_check(builder_a.terrain_built_chunks <= budget, "built terrain chunk descriptors %d exceed budget %d" % [builder_a.terrain_built_chunks, budget])
	_check(builder_a.active_chunks.size() <= budget, "active chunk map %d exceed budget %d" % [builder_a.active_chunks.size(), budget])
	_check(far_meshes == far_active and far_bodies == builder_a.terrain_collision_shapes, "farthest view node count does not match counters")
	var far_idx := -1
	var far_d := -1.0
	for i in builder_a.chunk_descriptors.size():
		var desc: Dictionary = builder_a.chunk_descriptors[i]
		var d: float = Vector2(float(desc["origin_x"]), float(desc["origin_z"])).distance_to(Vector2(600.0, 450.0))
		if d > far_d:
			far_d = d
			far_idx = i
	# Move the view to the centre with a short distance: chunks behind must unload.
	builder_a.update_view(600.0, 450.0, 150.0)
	var near_active: int = builder_a.terrain_chunks.size()
	var near_collision: int = builder_a.terrain_collision_shapes
	var unloaded: int = builder_a.chunks_unloaded
	var near_counts: Dictionary = _terrain_node_counts(builder_a)
	var near_meshes: int = int(near_counts["meshes"])
	var near_bodies: int = int(near_counts["bodies"])
	_check(unloaded > 0, "no terrain chunks unloaded behind the view")
	_check(near_active < budget, "near view did not unload any chunks: %d" % near_active)
	_check(near_collision == near_active and builder_a.active_chunks.size() == near_active, "unloaded collision/active counters do not match")
	_check(near_meshes == near_active and near_bodies == near_collision, "unloaded scene nodes do not match counters")
	_check(far_idx >= 0 and not builder_a.active_chunks.has(far_idx), "farthest chunk stayed loaded behind the view")
	# Go back to the farthest view: all chunks load again without exceeding budget.
	builder_a.update_view(600.0, 450.0, 2000.0)
	var reloaded_active: int = builder_a.terrain_chunks.size()
	var reloaded_counts: Dictionary = _terrain_node_counts(builder_a)
	_check(reloaded_active == budget, "farthest view did not reload all %d chunks: %d" % [budget, reloaded_active])
	_check(builder_a.terrain_collision_shapes == reloaded_active, "reloaded collision count does not match chunks")
	_check(builder_a.active_chunks.size() == reloaded_active, "reloaded active map does not match chunks")
	_check(int(reloaded_counts["meshes"]) == reloaded_active and int(reloaded_counts["bodies"]) == reloaded_active, "reloaded scene node count does not match counters")
	_check(far_idx >= 0 and builder_a.active_chunks.has(far_idx), "farthest chunk did not reload at farthest view")
	print(
		"RUINS ATTACK chunks: budget %d, farthest active %d/%d (built %d, collision %d), near active %d, unloaded %d, reloaded %d"
		% [budget, far_active, budget, builder_a.terrain_built_chunks, builder_a.terrain_collision_shapes, near_active, unloaded, reloaded_active]
	)
	# 6. Same input twice in one run: compare feature boxes and collision faces.
	var builder_b := Ruins3D.new()
	var built_b: bool = builder_b.build()
	if not built_b:
		_check(false, "3D build B failed: " + "; ".join(builder_b.errors))
		return
	var boxes_equal: bool = builder_a.box_instance_count == builder_b.box_instance_count
	var mm_a: MultiMesh = builder_a.feature_multimesh.multimesh if builder_a.feature_multimesh != null else null
	var mm_b: MultiMesh = builder_b.feature_multimesh.multimesh if builder_b.feature_multimesh != null else null
	if mm_a == null or mm_b == null:
		boxes_equal = false
	elif mm_a.instance_count != mm_b.instance_count:
		boxes_equal = false
	else:
		for i in mm_a.instance_count:
			if mm_a.get_instance_transform(i) != mm_b.get_instance_transform(i):
				boxes_equal = false
				break
	var faces_equal: bool = builder_a.terrain_collision_faces == builder_b.terrain_collision_faces and builder_a.terrain_collision_faces > 0
	_check(boxes_equal, "feature boxes differ between two builds: %d vs %d" % [builder_a.box_instance_count, builder_b.box_instance_count])
	_check(faces_equal, "collision face count differs between two builds: %d vs %d" % [builder_a.terrain_collision_faces, builder_b.terrain_collision_faces])
	_check(builder_a.terrain_built_chunks == builder_b.terrain_built_chunks, "built chunk count differs between two builds")
	print(
		"RUINS ATTACK determinism: boxes %d == %d (%s), collision faces %d == %d (%s)"
		% [
			builder_a.box_instance_count,
			builder_b.box_instance_count,
			"same" if boxes_equal else "DIFFERENT",
			builder_a.terrain_collision_faces,
			builder_b.terrain_collision_faces,
			"same" if faces_equal else "DIFFERENT",
		]
	)
	get_root().remove_child(builder_a)
	builder_a.free()
	builder_b.free()


func _terrain_node_counts(builder: Node) -> Dictionary:
	var meshes := 0
	var bodies := 0
	var root: Node = builder.built_root
	if root == null:
		return {"meshes": 0, "bodies": 0}
	for raw_child: Variant in root.get_children():
		var child: Node = raw_child
		var child_name := String(child.name)
		if child_name.begins_with("TerrainChunk_"):
			meshes += 1
		elif child_name.begins_with("TerrainBody_"):
			bodies += 1
	return {"meshes": meshes, "bodies": bodies}


func _test_no_alloc_source() -> void:
	var alloc_errors: Array = []
	_check_functions_no_alloc(
		"res://server/world_ruins.gd",
		["_is_water_blocked", "_segment_blocks", "_box_blocks", "_cone_blocks", "_in_bounds", "blocked_at_point", "try_step", "walk_polyline"],
		alloc_errors
	)
	_check_functions_no_alloc("res://world/ruins_terrain.gd", ["height_at"], alloc_errors)
	_check(alloc_errors.is_empty(), "allocation token in movement/blocking path: " + "; ".join(alloc_errors))
	if alloc_errors.is_empty():
		print("RUINS ATTACK allocation source guard (second net): no allocation tokens in movement/blocking functions")


func _check_functions_no_alloc(path: String, names: Array, errors_out: Array) -> void:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		errors_out.append("cannot read " + path)
		return
	var lines := file.get_as_text().split("\n")
	file.close()
	var banned: Array = [".new(", ".duplicate(", "append(", "push_back", "resize(", "{}", "= [", ":= [", "Array(", "Dictionary(", "Packed"]
	for raw_name: Variant in names:
		var fn := String(raw_name)
		var start := -1
		for i in lines.size():
			if lines[i].begins_with("func " + fn + "("):
				start = i
				break
		if start < 0:
			errors_out.append("%s missing %s" % [path, fn])
			continue
		var end := start + 1
		while end < lines.size() and not lines[end].begins_with("func "):
			end += 1
		for li in range(start + 1, end):
			var code := lines[li].split("#")[0]
			for raw_token: Variant in banned:
				var token := String(raw_token)
				if code.contains(token):
					errors_out.append("%s:%d %s uses %s" % [path, li + 1, fn, token])


func _fail(message: String) -> void:
	print("RUINS ATTACK FAIL: " + message)
	quit(1)
