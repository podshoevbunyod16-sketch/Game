extends RefCounted
## Deterministic battlefield generator: heightfield, walkable mask, terrain
## material zones, supply fields and decoration scatter. Everything is derived
## from (map id, seed) so the same match always looks the same, and the data is
## plain typed arrays so the pure simulation (and headless tests) can use it.

const GameData := preload("res://game/core/game_data.gd")
const Rng := preload("res://game/core/rng.gd")
const NavGrid := preload("res://game/core/nav_grid.gd")

# terrain_type values (must match nav_grid.gd)
const T_SAND := 0
const T_ROCK := 1
const T_GRAVEL := 2
const T_GRASS := 3
const T_ROAD := 4
const T_OASIS := 5

const BIOME_PALETTE := {
	"desert": {
		"sand": Color("c9a46a"), "darker": Color("a8834f"), "rock": Color("8d6b4a"),
		"grass": Color("8f8a4f"), "road": Color("6b6459"), "oasis": Color("4f7d5a"),
		"sky": Color("9fc4dd"), "fog": Color("d8c7a4"), "sun": Color("fff1d6"),
		"sun_energy": 1.25, "ambient": 0.55, "tree": Color("6f7a3d"), "trunk": Color("5b4630"),
	},
	"steppe": {
		"sand": Color("b4a26b"), "darker": Color("968552"), "rock": Color("7f7466"),
		"grass": Color("7f9a4e"), "road": Color("5e5f5c"), "oasis": Color("3f7a52"),
		"sky": Color("a8cbe2"), "fog": Color("cfd6c4"), "sun": Color("fff6e2"),
		"sun_energy": 1.2, "ambient": 0.6, "tree": Color("557a3a"), "trunk": Color("4a3a26"),
	},
	"canyon": {
		"sand": Color("b9744a"), "darker": Color("95583a"), "rock": Color("7c4a34"),
		"grass": Color("8d7b45"), "road": Color("6a4a3c"), "oasis": Color("4a6f4a"),
		"sky": Color("e6b78e"), "fog": Color("dba377"), "sun": Color("ffd9a8"),
		"sun_energy": 1.15, "ambient": 0.6, "tree": Color("6e7038"), "trunk": Color("4f3a24"),
	},
}

const TERRAIN_COLORS := {
	"desert": [Color("c9a46a"), Color("8d6b4a"), Color("b29a70"), Color("8f8a4f"), Color("6b6459"), Color("4f7d5a")],
	"steppe": [Color("b4a26b"), Color("7f7466"), Color("a09a6d"), Color("7f9a4e"), Color("5e5f5c"), Color("3f7a52")],
	"canyon": [Color("b9744a"), Color("7c4a34"), Color("a76a45"), Color("8d7b45"), Color("6a4a3c"), Color("4a6f4a")],
}

var map_id: String = "dunes"
var biome: String = "desert"
var seed_value: int = 1
var nav: NavGrid = NavGrid.new()
var supplies: Array = [] # [{cell: Vector2i, amount: float, radius: int}]
var deco_trees: Array = []   # [{pos: Vector3, scale: float, kind: int}]
var deco_rocks: Array = []   # [{pos: Vector3, scale: float, yaw: float}]
var starts: Array = []       # [Vector2i cell] playable start positions
var palette: Dictionary = {}


func generate(id: String, match_seed: int, shared_rng = null) -> void:
	map_id = id
	seed_value = match_seed
	var map_def: Dictionary = GameData.MAPS.get(id, GameData.MAPS["dunes"])
	biome = String(map_def.get("biome", "desert"))
	palette = BIOME_PALETTE.get(biome, BIOME_PALETTE["desert"])
	var n := int(map_def.get("size", 72))
	nav.setup(n)
	var rng = shared_rng
	if rng == null:
		rng = Rng.new(match_seed)
	var starts_raw: Array = map_def.get("starts", [[14, 14], [57, 57]])
	starts = []
	for s in starts_raw:
		starts.append(Vector2i(int(s[0]) * n / 72, int(s[1]) * n / 72))
	_build_heightfield(rng, n)
	_build_walkability(rng, n)
	_paint_terrain(rng, n)
	_place_supplies(rng, n, int(map_def.get("supplies", 16)))
	_scatter_decor(rng, n)
	_guarantee_start_plazas(rng)


func _build_heightfield(rng: Rng, n: int) -> void:
	var noise_seed := rng.randi_range(1, 100000)
	var ridge_seed := rng.randi_range(1, 100000)
	# Canyon gets walls on a ring near the edges plus ridges.
	var wall_strength := 0.0
	if biome == "canyon":
		wall_strength = 1.0
	elif biome == "steppe":
		wall_strength = 0.45
	else:
		wall_strength = 0.55
	for z in n:
		for x in n:
			var i := z * n + x
			var fx := float(x) / float(n)
			var fz := float(z) / float(n)
			var h := 0.0
			h += rng.value_noise_2d(fx, fz, 2.4, noise_seed) * 6.0
			h += rng.value_noise_2d(fx, fz, 5.4, noise_seed + 7) * 2.4
			h += rng.value_noise_2d(fx, fz, 11.0, noise_seed + 23) * 0.9
			# Ridged mountains toward the map border.
			var edge := _edge_mask(fx, fz)
			var ridge := rng.value_noise_2d(fx, fz, 3.1, ridge_seed)
			ridge = 1.0 - absf(ridge * 2.0 - 1.0)
			h += edge * edge * (10.0 + ridge * 22.0) * wall_strength
			# Keep the playable interior lower and readable.
			h *= 0.55
			nav.heights[i] = h
	for c in starts:
		_flatten_around(c, 8, 0.0, 0.6)


func _edge_mask(fx: float, fz: float) -> float:
	var ex := smoothstep(0.0, 0.22, fx) * smoothstep(0.0, 0.22, 1.0 - fx)
	var ez := smoothstep(0.0, 0.22, fz) * smoothstep(0.0, 0.22, 1.0 - fz)
	var m := clampf(1.0 - minf(ex, ez), 0.0, 1.0)
	return m


func _flatten_around(cell: Vector2i, radius: int, height: float, strength: float) -> void:
	for dz in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			var c := Vector2i(cell.x + dx, cell.y + dz)
			if not nav.in_bounds(c):
				continue
			var dist := Vector2(float(dx), float(dz)).length()
			if dist > float(radius):
				continue
			var w := clampf(1.0 - dist / float(radius), 0.0, 1.0) * strength
			var i := nav.idx(c)
			nav.heights[i] = lerpf(nav.heights[i], height, w)


func _build_walkability(rng: Rng, n: int) -> void:
	var cliff_seed := rng.randi_range(1, 100000)
	for z in n:
		for x in n:
			var i := z * n + x
			var fx := float(x) / float(n)
			var fz := float(z) / float(n)
			# Walkable depends on slope: steep = impassable rock.
			var h := nav.heights[i]
			var hx := nav.heights[z * n + mini(x + 1, n - 1)]
			var hz := nav.heights[mini(z + 1, n - 1) * n + x]
			var slope := maxf(absf(hx - h), absf(hz - h))
			var ok := slope < 1.35 and h < 26.0
			# Scattered impassable rock shelves inside the map (canyon/desert).
			var cliffs := rng.value_noise_2d(fx, fz, 4.2, cliff_seed)
			var threshold := 0.76
			if biome == "canyon":
				threshold = 0.70
			if cliffs > threshold and h > 2.5:
				ok = false
			nav.walkable[i] = 1 if ok else 0
	# Force map border impassable (keeps units on the field).
	for z in n:
		for x in n:
			if x < 2 or z < 2 or x >= n - 2 or z >= n - 2:
				nav.walkable[z * n + x] = 0


func _paint_terrain(rng: Rng, n: int) -> void:
	var paint_seed := rng.randi_range(1, 100000)
	for z in n:
		for x in n:
			var i := z * n + x
			var fx := float(x) / float(n)
			var fz := float(z) / float(n)
			var t := T_SAND
			if nav.walkable[i] == 0:
				t = T_ROCK
			else:
				var grain := rng.value_noise_2d(fx, fz, 9.0, paint_seed)
				var patch := rng.value_noise_2d(fx, fz, 2.6, paint_seed + 5)
				if biome == "steppe" and patch > 0.55:
					t = T_GRASS
				elif biome == "canyon" and grain > 0.72:
					t = T_GRAVEL
				elif patch < 0.3:
					t = T_GRAVEL
			nav.terrain_type[i] = t
	# Highway 9: a cross-shaped road through the middle of the map.
	if map_id == "highway":
		var mid := n / 2
		for z in n:
			for x in n:
				if absi(x - mid) <= 1 or absi(z - mid) <= 1:
					if nav.walkable[z * n + x] == 1:
						nav.terrain_type[z * n + x] = T_ROAD
	# Oasis pools near the centre of desert maps (pure decoration, walkable).
	if biome == "desert":
		var cx := n / 2 + rng.randi_range(-6, 6)
		var cz := n / 2 + rng.randi_range(-6, 6)
		for dz in range(-3, 4):
			for dx in range(-3, 4):
				var c := Vector2i(cx + dx, cz + dz)
				if nav.in_bounds(c) and Vector2(dx, dz).length() <= 3.2:
					nav.terrain_type[nav.idx(c)] = T_OASIS


func _place_supplies(rng: Rng, n: int, count: int) -> void:
	supplies = []
	# Every start gets two nearby supply fields so the opening is never dead.
	for s in starts:
		var placed := 0
		var guard := 0
		while placed < 2 and guard < 300:
			guard += 1
			var c := Vector2i(s.x + rng.randi_range(-13, 13), s.y + rng.randi_range(-13, 13))
			if not nav.in_bounds(c):
				continue
			if not nav.is_walkable(c):
				continue
			var d := Vector2(c - s).length()
			if d < 7.0 or d > 14.0:
				continue
			if _too_close_to_supply(c, 5.0):
				continue
			supplies.append({"cell": c, "amount": 1.0, "radius": 2})
			placed += 1
	# Contested fields in the middle of the map.
	var remaining := maxi(0, count - supplies.size())
	var mid := n / 2
	var guard2 := 0
	var made := 0
	while made < remaining and guard2 < 2000:
		guard2 += 1
		var spread := int(float(n) * 0.18)
		var c2 := Vector2i(mid + rng.randi_range(-spread, spread), mid + rng.randi_range(-spread, spread))
		if not nav.is_walkable(c2):
			continue
		if _too_close_to_supply(c2, 7.0):
			continue
		supplies.append({"cell": c2, "amount": 1.0, "radius": 2})
		made += 1


func _too_close_to_supply(c: Vector2i, dist: float) -> bool:
	for s in supplies:
		var sc: Vector2i = s["cell"]
		if Vector2(c - sc).length() < dist:
			return true
	return false


func _scatter_decor(rng: Rng, n: int) -> void:
	deco_trees = []
	deco_rocks = []
	var tree_count := int(float(n * n) * 0.012)
	var rock_count := int(float(n * n) * 0.009)
	for i in tree_count:
		var c := Vector2i(rng.randi_range(3, n - 4), rng.randi_range(3, n - 4))
		if nav.is_walkable(c):
			continue
		if _near_start(c, 10.0):
			continue
		var p := nav.cell_to_world(c)
		p.x += rng.randf_range(-1.6, 1.6)
		p.z += rng.randf_range(-1.6, 1.6)
		deco_trees.append({"pos": p, "scale": rng.randf_range(0.7, 1.5), "kind": rng.randi_range(0, 2)})
	for i in rock_count:
		var c2 := Vector2i(rng.randi_range(2, n - 3), rng.randi_range(2, n - 3))
		var p2 := nav.cell_to_world(c2)
		p2.x += rng.randf_range(-2.0, 2.0)
		p2.z += rng.randf_range(-2.0, 2.0)
		deco_rocks.append({"pos": p2, "scale": rng.randf_range(0.5, 2.4), "yaw": rng.randf_range(0.0, TAU)})


func _near_start(c: Vector2i, dist: float) -> bool:
	for s in starts:
		if Vector2(c - s).length() < dist:
			return true
	return false


func _guarantee_start_plazas(rng: Rng) -> void:
	# Carve a clean, flat, walkable pad at every start so bases always fit.
	for s in starts:
		for dz in range(-7, 8):
			for dx in range(-7, 8):
				var c := Vector2i(s.x + dx, s.y + dz)
				if not nav.in_bounds(c):
					continue
				if Vector2(dx, dz).length() > 7.5:
					continue
				var i := nav.idx(c)
				nav.walkable[i] = 1
				if nav.terrain_type[i] == T_ROCK:
					nav.terrain_type[i] = T_GRAVEL
		_flatten_around(s, 8, nav.height_at_cell(s), 0.95)
	# Remove decor that ended up on a plaza.
	var keep_trees: Array = []
	for t in deco_trees:
		if not _near_start(nav.world_to_cell(t["pos"]), 9.0):
			keep_trees.append(t)
	deco_trees = keep_trees
	var keep_rocks: Array = []
	for r in deco_rocks:
		if not _near_start(nav.world_to_cell(r["pos"]), 9.0):
			keep_rocks.append(r)
	deco_rocks = keep_rocks


func terrain_color_at(i: int) -> Color:
	var list: Array = TERRAIN_COLORS.get(biome, TERRAIN_COLORS["desert"])
	var t := nav.terrain_type[i]
	if t < 0 or t >= list.size():
		t = 0
	return list[t]


func start_position(slot: int) -> Vector2i:
	if starts.is_empty():
		return Vector2i(14, 14)
	return starts[slot % starts.size()]
