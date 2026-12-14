extends RefCounted
## A path over walkable tiles, four ways, breadth first. The list holds the
## tiles to step on: the start is not in it, the target is the last one.
##
## A blocked target is refused before the search starts, so no path ever ends
## on a wall, a car, a bench or a fence.

const STEPS := [Vector2i(0, 1), Vector2i(1, 0), Vector2i(0, -1), Vector2i(-1, 0)]


## The tiles to step on, or an empty list when the target is blocked or cannot
## be reached.
static func find(map, from: Vector2i, to: Vector2i) -> Array:
	if not map.walkable(to.x, to.y):
		return []
	if from == to or not map.walkable(from.x, from.y):
		return []
	var queue: Array = [from]
	var came := {from: from}
	var head := 0
	while head < queue.size():
		var here: Vector2i = queue[head]
		head += 1
		if here == to:
			return _rebuild(came, from, to)
		for step: Vector2i in STEPS:
			var next := here + step
			if came.has(next) or not map.walkable(next.x, next.y):
				continue
			came[next] = here
			queue.append(next)
	return []


static func _rebuild(came: Dictionary, from: Vector2i, to: Vector2i) -> Array:
	var out: Array = []
	var here := to
	while here != from:
		out.push_front(here)
		here = came[here]
	return out
