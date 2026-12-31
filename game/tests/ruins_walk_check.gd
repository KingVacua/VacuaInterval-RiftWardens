extends SceneTree
## Blocking check: the server refuses a face steeper than its limit, but allows
## the south ramp and the causeway. Run with:
##   godot --headless --path game --script res://tests/ruins_walk_check.gd

const RuinsServer := preload("res://server/world_ruins.gd")


func _initialize() -> void:
	var server := RuinsServer.new()
	if not server.setup():
		_fail("server setup failed: " + "; ".join(server.errors))
		return
	var limit := float(server.terrain.slope_limit_degrees)
	# A face cut by the south plateau edge, steeper than the server limit.
	var steep_ax := 100.0
	var steep_az := 400.0
	var steep_bx := 70.0
	var steep_bz := 400.0
	var face_slope: float = server.terrain.slope_degrees_between(steep_ax, steep_az, steep_bx, steep_bz)
	if face_slope <= limit + 1.0:
		_fail("steep test face is not steeper than the server limit: %.2f <= %.2f" % [face_slope, limit])
		return
	var steep_ok := server.try_step(steep_ax, steep_az, steep_bx, steep_bz)
	if steep_ok:
		_fail("server allowed a walk up a %.1f degree face (limit %.1f)" % [face_slope, limit])
		return
	var steep_reason: String = server.last_reason
	# Ramp from the low south edge to the plateau and through the outer gate.
	var ramp_ok := server.walk_polyline([Vector2(600.0, 880.0), Vector2(600.0, 560.0)])
	if not ramp_ok:
		_fail("ramp walk failed: " + server.last_reason)
		return
	var ramp_slope := server.last_slope_degrees
	# Causeway across the flood channel, between the plateau and inner gate.
	var causeway_ok := server.walk_polyline([Vector2(600.0, 560.0), Vector2(600.0, 520.0), Vector2(600.0, 420.0)])
	if not causeway_ok:
		_fail("causeway walk failed: " + server.last_reason)
		return
	var causeway_slope := server.last_slope_degrees
	print("RUINS WALK slope limit %.1f deg (placeholder)" % limit)
	print("RUINS WALK steep face %.1f deg rejected (%s)" % [face_slope, steep_reason])
	print("RUINS WALK ramp OK, max %.1f deg; causeway OK, max %.1f deg" % [ramp_slope, causeway_slope])
	print("RUINS WALK OK")
	quit(0)


func _fail(message: String) -> void:
	print("RUINS WALK FAIL: " + message)
	quit(1)
