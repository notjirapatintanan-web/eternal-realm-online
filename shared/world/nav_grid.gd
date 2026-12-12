class_name NavGrid
extends RefCounted
## Walkability, collision and A* pathfinding on the map's tile grid (world units).
## Server-safe: AStarGrid2D only, no physics engine, no scene tree.

const SAMPLE_STEP := 0.1     ## tiles between line-of-sight samples
const MAX_MOVE_STEP := 0.2   ## sub-step size for collision so fast moves never tunnel

var width := 0
var height := 0
var blocked := PackedByteArray()
var astar := AStarGrid2D.new()


func _init(w: int = 1, h: int = 1) -> void:
	width = maxi(1, w)
	height = maxi(1, h)
	blocked.resize(width * height)
	blocked.fill(0)
	astar.region = Rect2i(0, 0, width, height)
	astar.cell_size = Vector2.ONE
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	astar.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	astar.update()


func block_rect(r: Rect2i) -> void:
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			if in_bounds(Vector2i(x, y)):
				blocked[y * width + x] = 1


## Pushes the blocked cells into A*. Call after block_rect().
func rebuild() -> void:
	astar.update()
	for y in height:
		for x in width:
			astar.set_point_solid(Vector2i(x, y), blocked[y * width + x] == 1)


func in_bounds(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < width and c.y < height


func is_blocked_cell(c: Vector2i) -> bool:
	return not in_bounds(c) or blocked[c.y * width + c.x] == 1


static func cell_of(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x), floori(p.y))


## True if a circle of radius r at p touches no blocked cell and stays inside the map.
func is_walkable_circle(p: Vector2, r: float) -> bool:
	if p.x - r < 0.0 or p.y - r < 0.0 or p.x + r > width or p.y + r > height:
		return false
	var c0 := cell_of(p - Vector2(r, r))
	var c1 := cell_of(p + Vector2(r, r))
	for y in range(c0.y, c1.y + 1):
		for x in range(c0.x, c1.x + 1):
			if not is_blocked_cell(Vector2i(x, y)):
				continue
			var nearest := Vector2(clampf(p.x, x, x + 1.0), clampf(p.y, y, y + 1.0))
			if nearest.distance_squared_to(p) < r * r:
				return false
	return true


## Moves a circle by delta, sliding along walls. Returns the reachable position.
func move(p: Vector2, delta: Vector2, r: float) -> Vector2:
	var steps := maxi(1, ceili(delta.length() / MAX_MOVE_STEP))
	var step := delta / steps
	var pos := p
	for _s in steps:
		var full := pos + step
		if is_walkable_circle(full, r):
			pos = full
			continue
		var slid := false
		var only_x := pos + Vector2(step.x, 0.0)
		if step.x != 0.0 and is_walkable_circle(only_x, r):
			pos = only_x
			slid = true
		var only_y := pos + Vector2(0.0, step.y)
		if step.y != 0.0 and is_walkable_circle(only_y, r):
			pos = only_y
			slid = true
		if not slid:
			break
	return pos


func has_clear_line(a: Vector2, b: Vector2, r: float) -> bool:
	var d := a.distance_to(b)
	var n := maxi(1, ceili(d / SAMPLE_STEP))
	for i in range(1, n + 1):
		if not is_walkable_circle(a.lerp(b, float(i) / n), r):
			return false
	return true


## Nearest open cell to c (breadth-first rings), or (-1,-1) if none within max_ring.
func nearest_open_cell(c: Vector2i, max_ring: int = 8) -> Vector2i:
	if not is_blocked_cell(c):
		return c
	for ring in range(1, max_ring + 1):
		var best := Vector2i(-1, -1)
		var best_d := INF
		for y in range(c.y - ring, c.y + ring + 1):
			for x in range(c.x - ring, c.x + ring + 1):
				if absi(x - c.x) != ring and absi(y - c.y) != ring:
					continue
				var cc := Vector2i(x, y)
				if is_blocked_cell(cc):
					continue
				var dd := Vector2(cc - c).length_squared()
				if dd < best_d:
					best_d = dd
					best = cc
		if best.x >= 0:
			return best
	return Vector2i(-1, -1)


## World-space waypoints from `from` to `to` (start excluded). Empty if unreachable.
## The goal is moved to the nearest walkable cell when it is blocked.
func find_path(from: Vector2, to: Vector2, r: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var start := nearest_open_cell(cell_of(from))
	var goal_cell := nearest_open_cell(cell_of(to))
	if start.x < 0 or goal_cell.x < 0:
		return out
	var goal := to if (goal_cell == cell_of(to) and is_walkable_circle(to, r)) else Vector2(goal_cell) + Vector2(0.5, 0.5)
	if has_clear_line(from, goal, r):
		out.append(goal)
		return out
	var ids := astar.get_id_path(start, goal_cell)
	if ids.is_empty():
		return out
	var pts := PackedVector2Array()
	pts.append(from)
	for k in range(1, ids.size()):
		pts.append(Vector2(ids[k]) + Vector2(0.5, 0.5))
	if pts.size() == 1:
		pts.append(goal)
	else:
		pts[pts.size() - 1] = goal
	# String pulling: skip waypoints that can be reached in a straight line.
	var anchor := 0
	var i := 1
	while i < pts.size():
		var nxt := i + 1
		while nxt < pts.size() and has_clear_line(pts[anchor], pts[nxt], r):
			nxt += 1
		out.append(pts[nxt - 1])
		anchor = nxt - 1
		i = nxt
	return out


## Random walkable point inside a world rect (cell centres jittered), or rect centre.
func random_point_in(area: Rect2, r: float, rng: RandomNumberGenerator, tries: int = 24) -> Vector2:
	for _t in tries:
		var p := Vector2(rng.randf_range(area.position.x + r, area.end.x - r), rng.randf_range(area.position.y + r, area.end.y - r))
		if is_walkable_circle(p, r):
			return p
	var c := nearest_open_cell(cell_of(area.get_center()))
	return Vector2(c) + Vector2(0.5, 0.5) if c.x >= 0 else area.get_center()
