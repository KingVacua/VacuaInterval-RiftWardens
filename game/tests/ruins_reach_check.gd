extends SceneTree
## Blocking check: the server reachability grid reaches the gorge floor, the
## spring and the cistern, and the reservoir sits behind its dam. Run with:
##   godot --headless --path game --script res://tests/ruins_reach_check.gd

const RuinsServer := preload("res://server/world_ruins.gd")


func _initialize() -> void:
	var server := RuinsServer.new()
	if not server.setup():
		_fail("server setup failed: " + "; ".join(server.errors))
		return
	var terrain: RefCounted = server.terrain
	var start: Vector2 = terrain.start
	# Gorge floor: dry standing point, with the river still blocked.
	var floor_point := Vector2(55.0, 600.0)
	var floor_h: float = terrain.height_at(floor_point.x, floor_point.y)
	if absf(floor_h) > 0.1:
		_fail("gorge floor point is not at floor height: %.2f" % floor_h)
		return
	if server.blocked_at_point(floor_point.x, floor_point.y, floor_h):
		_fail("gorge floor standing point is blocked")
		return
	if not server.blocked_at_point(40.0, 600.0, 0.0):
		_fail("gorge river is not blocked by the server")
		return
	var floor_ok := server.reachable_from(start.x, start.y, floor_point.x, floor_point.y)
	if not floor_ok:
		_fail("gorge floor is not reachable")
		return
	# Spring access point is dry and reachable; the spring itself is water.
	var spring_access := Vector2(955.0, 350.0)
	var spring_h: float = terrain.height_at(spring_access.x, spring_access.y)
	if server.blocked_at_point(spring_access.x, spring_access.y, spring_h):
		_fail("spring access point is blocked")
		return
	if not server.blocked_at_point(970.0, 350.0, terrain.height_at(970.0, 350.0)):
		_fail("spring water is not blocked by the server")
		return
	var spring_ok := server.reachable_from(start.x, start.y, spring_access.x, spring_access.y)
	if not spring_ok:
		_fail("spring access is not reachable")
		return
	# Cistern access point is outside the blocked cistern box and reachable.
	var cistern_access := Vector2(716.0, 455.0)
	var cistern_h: float = terrain.height_at(cistern_access.x, cistern_access.y)
	if server.blocked_at_point(cistern_access.x, cistern_access.y, cistern_h):
		_fail("cistern access point is blocked")
		return
	if not server.blocked_at_point(710.0, 455.0, terrain.height_at(710.0, 455.0)):
		_fail("cistern box is not blocked by the server")
		return
	var cistern_ok := server.reachable_from(start.x, start.y, cistern_access.x, cistern_access.y)
	if not cistern_ok:
		_fail("cistern access is not reachable")
		return
	# Reservoir sits behind the small dam, with water above its basin floor.
	var reservoir: Dictionary = terrain.features_by_id.get("reservoir", {})
	var dam: Dictionary = terrain.features_by_id.get("dam", {})
	if reservoir.is_empty() or dam.is_empty():
		_fail("reservoir or dam feature is missing")
		return
	var water_level := float(reservoir.get("water_level", 0.0))
	var res_center := Vector2(260.0, 790.0)
	var res_floor: float = terrain.height_at(res_center.x, res_center.y)
	var dam_center := Vector2(260.0, 735.0)
	var dam_size: Array = dam.get("size", [0.0, 0.0, 0.0])
	var dam_top: float = terrain.height_at(dam_center.x, dam_center.y) + float(dam_size[1])
	var downstream_h: float = terrain.height_at(260.0, 700.0)
	if not (res_floor < water_level and water_level < dam_top):
		_fail("reservoir water is not between its basin floor and dam top: %.2f, %.2f, %.2f" % [res_floor, water_level, dam_top])
		return
	if not (dam_center.y < res_center.y and downstream_h < water_level):
		_fail("dam does not hold the reservoir above the downstream channel")
		return
	if not server.blocked_at_point(dam_center.x, dam_center.y, terrain.height_at(dam_center.x, dam_center.y)):
		_fail("dam is not blocked by the server")
		return
	if not server.blocked_at_point(res_center.x, res_center.y, res_floor):
		_fail("reservoir water is not blocked by the server")
		return
	print("RUINS REACH gorge floor OK at (%.0f, %.0f) h %.1f m" % [floor_point.x, floor_point.y, floor_h])
	print("RUINS REACH spring OK at access (%.0f, %.0f) h %.1f m" % [spring_access.x, spring_access.y, spring_h])
	print("RUINS REACH cistern OK at access (%.0f, %.0f) h %.1f m" % [cistern_access.x, cistern_access.y, cistern_h])
	print("RUINS REACH reservoir behind dam OK, floor %.1f m < water %.1f m < dam top %.1f m" % [res_floor, water_level, dam_top])
	print("RUINS REACH OK")
	quit(0)


func _fail(message: String) -> void:
	print("RUINS REACH FAIL: " + message)
	quit(1)
