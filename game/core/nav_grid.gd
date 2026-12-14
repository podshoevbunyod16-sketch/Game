extends RefCounted
## Heightfield + occupancy grid + A* pathfinding for the 3D battlefield.
## One cell = CELL metres. Paths are returned in world space and smoothed by
## line-of-sight so units do not zig-zag along the grid.
##
## The grid is also the authority for building placement and fog of war.

const CELL := 4.0
const SQRT2 := 1.41421356

var size: int = 72
var heights: PackedFloat32Array = PackedFloat32Array()
var walkable: PackedByteArray = PackedByteArray()   # 1 = passable for ground units
var blocked: PackedByteArray = PackedByteArray()    # 1 = occupied by a structure
var occupied_by: PackedInt32Array = PackedInt32Array() # building handle (0 = free), for removal
var terrain_type: PackedByteArray = PackedByteArray() # 0 sand 1 rock 2 gravel 3 grass 4 road 5 oasis

# A* scratch buffers, reused between queries (avoids per-query allocations).
var _g: PackedFloat32Array = PackedFloat32Array()
var _f: PackedFloat32Array = PackedFloat32Array()
var _parent: PackedInt32Array = PackedInt32Array()
var _stamp: PackedInt32Array = PackedInt32Array()
var _closed: PackedByteArray = PackedByteArray()
var _query: int = 0
var _heap: Array[int] = []


func setup(n: int) -> void:
	size = n
	var count := size * size
	heights.resize(count)
	walkable.resize(count)
	blocked.resize(count)
	occupied_by.resize(count)
	terrain_type.resize(count)
	_g.resize(count)
	_f.resize(count)
	_parent.resize(count)
	_stamp.resize(count)
	_closed.resize(count)
	for i in count:
		heights[i] = 0.0
		walkable[i] = 1
		blocked[i] = 0
		occupied_by[i] = 0
		terrain_type[i] = 0
		_stamp[i] = 0
	_query = 0


func cell_count() -> int:
	return size * size


func idx(c: Vector2i) -> int:
	return c.y * size + c.x


func in_bounds(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < size and c.y < size


func world_to_cell(p: Vector3) -> Vector2i:
	return Vector2i(int(floor(p.x / CELL)), int(floor(p.z / CELL)))


func cell_to_world(c: Vector2i) -> Vector3:
	var x := (float(c.x) + 0.5) * CELL
	var z := (float(c.y) + 0.5) * CELL
	return Vector3(x, height_at(x, z), z)


func cell_center_xz(c: Vector2i) -> Vector2:
	return Vector2((float(c.x) + 0.5) * CELL, (float(c.y) + 0.5) * CELL)


func height_at(x: float, z: float) -> float:
	var fx := x / CELL - 0.5
	var fz := z / CELL - 0.5
	var x0 := int(floor(fx))
	var z0 := int(floor(fz))
	var tx := fx - float(x0)
	var tz := fz - float(z0)
	x0 = clampi(x0, 0, size - 1)
	z0 = clampi(z0, 0, size - 1)
	var x1 := clampi(x0 + 1, 0, size - 1)
	var z1 := clampi(z0 + 1, 0, size - 1)
	var h00 := heights[z0 * size + x0]
	var h10 := heights[z0 * size + x1]
	var h01 := heights[z1 * size + x0]
	var h11 := heights[z1 * size + x1]
	var a := lerpf(h00, h10, tx)
	var b := lerpf(h01, h11, tx)
	return lerpf(a, b, tz)


func height_at_cell(c: Vector2i) -> float:
	if not in_bounds(c):
		return 0.0
	return heights[idx(c)]


func is_walkable(c: Vector2i) -> bool:
	if not in_bounds(c):
		return false
	var i := idx(c)
	return walkable[i] == 1 and blocked[i] == 0


func is_walkable_layer(c: Vector2i) -> bool:
	# Walkability ignoring transient structure blocking (used by placement).
	return in_bounds(c) and walkable[idx(c)] == 1


func set_blocked(c: Vector2i, value: bool, handle: int = 0) -> void:
	if not in_bounds(c):
		return
	var i := idx(c)
	blocked[i] = 1 if value else 0
	occupied_by[i] = handle if value else 0


func world_position_clear(p: Vector3, radius_cells: float = 0.0) -> bool:
	var c := world_to_cell(p)
	if radius_cells <= 0.0:
		return is_walkable(c)
	var r := int(ceil(radius_cells))
	for dz in range(-r, r + 1):
		for dx in range(-r, r + 1):
			if not is_walkable(Vector2i(c.x + dx, c.y + dz)):
				return false
	return true


func nearest_walkable(p: Vector3, max_rings: int = 10) -> Vector3:
	var c := world_to_cell(p)
	c.x = clampi(c.x, 0, size - 1)
	c.y = clampi(c.y, 0, size - 1)
	if is_walkable(c):
		return cell_to_world(c)
	for ring in range(1, max_rings + 1):
		for dy in range(-ring, ring + 1):
			for dx in range(-ring, ring + 1):
				if absi(dx) != ring and absi(dy) != ring:
					continue
				var n := Vector2i(c.x + dx, c.y + dy)
				if is_walkable(n):
					return cell_to_world(n)
	return cell_to_world(c)


# ---------------------------------------------------------------------------
# A*
# ---------------------------------------------------------------------------
func find_path(from: Vector3, to: Vector3, allow_partial: bool = true) -> PackedVector3Array:
	var out := PackedVector3Array()
	var start := world_to_cell(from)
	var goal := world_to_cell(to)
	start.x = clampi(start.x, 0, size - 1)
	start.y = clampi(start.y, 0, size - 1)
	goal.x = clampi(goal.x, 0, size - 1)
	goal.y = clampi(goal.y, 0, size - 1)
	if start == goal:
		out.append(to)
		return out
	if not is_walkable(goal):
		goal = _closest_walkable(goal, 8)
		if not is_walkable(goal):
			return out
	if not is_walkable(start):
		start = _closest_walkable(start, 8)
		if not is_walkable(start):
			return out

	_query += 1
	var q: int = _query
	var start_i := idx(start)
	var goal_i := idx(goal)
	_heap.clear()
	_stamp[start_i] = q
	_g[start_i] = 0.0
	_f[start_i] = _heuristic(start, goal)
	_parent[start_i] = -1
	_closed[start_i] = 0
	_heap.push_back(start_i)
	var found := false
	var best_i: int = start_i
	var best_h := _heuristic(start, goal)
	var expanded := 0
	var limit := 9000
	while not _heap.is_empty():
		var current: int = _heap_pop()
		if current == goal_i:
			found = true
			break
		if _closed[current] == q:
			continue
		_closed[current] = q
		expanded += 1
		if expanded > limit:
			break
		var hcur := _heuristic(_to_cell(current), goal)
		if hcur < best_h:
			best_h = hcur
			best_i = current
		var cx: int = current % size
		var cy: int = current / size
		for dir_i in 8:
			var dx := 0
			var dy := 0
			match dir_i:
				0: dx = 1
				1: dx = -1
				2: dy = 1
				3: dy = -1
				4:
					dx = 1
					dy = 1
				5:
					dx = 1
					dy = -1
				6:
					dx = -1
					dy = 1
				7:
					dx = -1
					dy = -1
			var nx := cx + dx
			var ny := cy + dy
			if nx < 0 or ny < 0 or nx >= size or ny >= size:
				continue
			var ni: int = ny * size + nx
			if not is_walkable(Vector2i(nx, ny)):
				continue
			# Do not cut corners through blocked cells.
			if dx != 0 and dy != 0:
				if not is_walkable(Vector2i(cx + dx, cy)) or not is_walkable(Vector2i(cx, cy + dy)):
					continue
			if _closed[ni] == q:
				continue
			var step: float = SQRT2 if (dx != 0 and dy != 0) else 1.0
			var ng: float = _g[current] + step
			if _stamp[ni] != q:
				_stamp[ni] = q
				_g[ni] = ng
				_parent[ni] = current
				_closed[ni] = 0
				_f[ni] = ng + _heuristic(Vector2i(nx, ny), goal)
				_heap_push(ni)
			elif ng < _g[ni]:
				_g[ni] = ng
				_parent[ni] = current
				_f[ni] = ng + _heuristic(Vector2i(nx, ny), goal)
				_heap_push(ni)
	if not found:
		if not allow_partial:
			return out
		if best_i == start_i:
			return out
		goal_i = best_i
	# Reconstruct cell path.
	var cells: Array[Vector2i] = []
	var walk_i: int = goal_i
	var guard := 0
	while walk_i != -1 and guard < 20000:
		cells.append(Vector2i(walk_i % size, walk_i / size))
		if walk_i == start_i:
			break
		walk_i = int(_parent[walk_i])
		guard += 1
	cells.reverse()
	# String-pull: keep only points where the straight line turns. The goal is
	# always appended last (paths always have >= 2 waypoints when they exist).
	var points: Array[Vector3] = []
	points.append(cell_to_world(start))
	var anchor_cell: Vector2i = cells[0]
	var i: int = 0
	while i < cells.size() - 1:
		var probe: int = cells.size() - 1
		while probe > i + 1:
			if _line_clear(cells[i], cells[probe]):
				break
			probe -= 1
		points.append(cell_to_world(cells[probe]))
		anchor_cell = cells[probe]
		i = probe
	if points.size() == 1 and cells.size() > 1:
		points.append(cell_to_world(cells[cells.size() - 1]))
	# Replace final point with the exact request position when it is reachable.
	if found and is_walkable(world_to_cell(to)):
		points[points.size() - 1] = Vector3(to.x, height_at(to.x, to.z), to.z)
	# A reachable request must always return start + goal. (A straight line from
	# start to goal collapses the smoothed path to a single point.)
	if found and points.size() < 2:
		points.append(Vector3(to.x, height_at(to.x, to.z), to.z))
	# Defensive: any partial path still returns something walkable.
	if points.size() < 2 and not found:
		points.append(cell_to_world(cells[cells.size() - 1]))
	for p in points:
		var pp := Vector3(p.x, height_at(p.x, p.z), p.z)
		if out.is_empty() or out[out.size() - 1].distance_to(pp) > 0.35:
			out.append(pp)
	if out.size() > 1:
		out.remove_at(0) # drop the point we are already standing on
	return out


func _closest_walkable(c: Vector2i, rings: int) -> Vector2i:
	if is_walkable(c):
		return c
	for ring in range(1, rings + 1):
		for dy in range(-ring, ring + 1):
			for dx in range(-ring, ring + 1):
				if absi(dx) != ring and absi(dy) != ring:
					continue
				var n := Vector2i(c.x + dx, c.y + dy)
				if is_walkable(n):
					return n
	return c


func _heuristic(a: Vector2i, b: Vector2i) -> float:
	var dx := absi(a.x - b.x)
	var dy := absi(a.y - b.y)
	return float(maxi(dx, dy)) + 0.41421356 * float(mini(dx, dy))


func _to_cell(i: int) -> Vector2i:
	return Vector2i(i % size, i / size)


func _line_clear(a: Vector2i, b: Vector2i) -> bool:
	# Supercover-ish line test on the walkable layer.
	var x := a.x
	var y := a.y
	var dx := absi(b.x - a.x)
	var dy := absi(b.y - a.y)
	var sx := 1 if a.x < b.x else -1
	var sy := 1 if a.y < b.y else -1
	var err := dx - dy
	var guard := 0
	while guard < 512:
		guard += 1
		if not is_walkable(Vector2i(x, y)):
			return false
		if x == b.x and y == b.y:
			return true
		var e2 := err * 2
		if e2 > -dy:
			err -= dy
			x += sx
		if e2 < dx:
			err += dx
			y += sy
	return true


# --- binary min-heap on f-score -------------------------------------------
func _heap_push(i: int) -> void:
	_heap.push_back(i)
	var child := _heap.size() - 1
	while child > 0:
		var parent := (child - 1) / 2
		if _f[_heap[parent]] <= _f[_heap[child]]:
			break
		var tmp := _heap[parent]
		_heap[parent] = _heap[child]
		_heap[child] = tmp
		child = parent


func _heap_pop() -> int:
	var top := _heap[0]
	var last: int = _heap.pop_back()
	if not _heap.is_empty():
		_heap[0] = last
		var parent := 0
		var count := _heap.size()
		while true:
			var left := parent * 2 + 1
			var right := left + 1
			var smallest := parent
			if left < count and _f[_heap[left]] < _f[_heap[smallest]]:
				smallest = left
			if right < count and _f[_heap[right]] < _f[_heap[smallest]]:
				smallest = right
			if smallest == parent:
				break
			var tmp := _heap[parent]
			_heap[parent] = _heap[smallest]
			_heap[smallest] = tmp
			parent = smallest
	return top


# --- placement helpers ------------------------------------------------------
func cells_for_footprint(origin: Vector2i, fp: Vector2i) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for dz in fp.y:
		for dx in fp.x:
			cells.append(Vector2i(origin.x + dx, origin.y + dz))
	return cells


func footprint_origin(cell: Vector2i, fp: Vector2i) -> Vector2i:
	return Vector2i(cell.x - fp.x / 2, cell.y - fp.y / 2)


func set_area_blocked(origin: Vector2i, fp: Vector2i, value: bool, handle: int) -> void:
	for c in cells_for_footprint(origin, fp):
		set_blocked(c, value, handle)


func area_walkable(origin: Vector2i, fp: Vector2i) -> bool:
	for c in cells_for_footprint(origin, fp):
		if not is_walkable_layer(c):
			return false
		if blocked[idx(c)] == 1:
			return false
	return true
