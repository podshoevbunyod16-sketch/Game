extends RefCounted
## Procedurally painted sprite textures used by the FX director (explosions,
## muzzle flashes, smoke, tracers, flames). Painted once at boot into small
## ImageTextures so the game ships without large binary assets and stays
## friendly to low-end Android GPUs.

static var _cache: Dictionary = {}


static func get_texture(name: String) -> Texture2D:
	if _cache.has(name):
		return _cache[name]
	var size := 64
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	match name:
		"flash":
			_paint_flash(img, size)
		"smoke":
			_paint_smoke(img, size)
		"fire":
			_paint_fire(img, size)
		"spark":
			_paint_spark(img, size)
		"ring":
			_paint_ring(img, size)
		"scorch":
			_paint_scorch(img, size)
		"debris":
			_paint_debris(img, size)
		_:
			_paint_smoke(img, size)
	var tex := ImageTexture.create_from_image(img)
	_cache[name] = tex
	return tex


static func _paint_flash(img: Image, size: int) -> void:
	var c := float(size) * 0.5
	for y in size:
		for x in size:
			var d := Vector2(float(x) - c, float(y) - c).length() / c
			if d >= 1.0:
				continue
			var core := pow(maxf(0.0, 1.0 - d), 1.8)
			var a := clampf(core * 1.6, 0.0, 1.0)
			var col := Color(1.0, 0.75 + 0.25 * core, 0.35 + 0.5 * core, a)
			img.set_pixel(x, y, col)


static func _paint_smoke(img: Image, size: int) -> void:
	var c := float(size) * 0.5
	for y in size:
		for x in size:
			var d := Vector2(float(x) - c + sin(float(y) * 0.2) * 2.0, float(y) - c).length() / c
			if d >= 1.0:
				continue
			var a := pow(maxf(0.0, 1.0 - d), 2.2) * 0.55
			var shade := 0.45 + 0.25 * (1.0 - d)
			img.set_pixel(x, y, Color(shade, shade * 0.97, shade * 0.93, a))


static func _paint_fire(img: Image, size: int) -> void:
	var c := float(size) * 0.5
	for y in size:
		for x in size:
			# Flame shape: narrower at the top.
			var fy := float(y) / float(size)
			var width := 0.28 + 0.55 * fy
			var dx := absf(float(x) - c) / (c * width)
			var dy := fy
			var shape := maxf(0.0, 1.0 - dx) * maxf(0.0, 1.0 - dy)
			var a := clampf(pow(shape, 1.4) * 1.4, 0.0, 1.0)
			var col := Color(1.0, 0.55 + 0.4 * a, 0.18 + 0.25 * a, a)
			img.set_pixel(x, y, col)


static func _paint_spark(img: Image, size: int) -> void:
	var c := float(size) * 0.5
	for y in size:
		for x in size:
			var d := Vector2(float(x) - c, float(y) - c).length() / (c * 0.35)
			var a := clampf(1.0 - d, 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, 0.95, 0.7, a * a))


static func _paint_ring(img: Image, size: int) -> void:
	var c := float(size) * 0.5
	for y in size:
		for x in size:
			var d := Vector2(float(x) - c, float(y) - c).length() / c
			var band := absf(d - 0.8)
			if band > 0.18:
				continue
			var a := (1.0 - band / 0.18) * 0.8
			img.set_pixel(x, y, Color(1.0, 0.85, 0.6, a))


static func _paint_scorch(img: Image, size: int) -> void:
	var c := float(size) * 0.5
	for y in size:
		for x in size:
			var d := Vector2(float(x) - c, float(y) - c).length() / c
			var a := pow(maxf(0.0, 1.0 - d), 1.6) * 0.75
			var v := 0.12 + 0.05 * (1.0 - d)
			img.set_pixel(x, y, Color(v, v, v, a))


static func _paint_debris(img: Image, size: int) -> void:
	var c := float(size) * 0.5
	for y in size:
		for x in size:
			var d := Vector2(float(x) - c, float(y) - c).length() / (c * 0.4)
			var a := clampf(1.0 - d, 0.0, 1.0)
			img.set_pixel(x, y, Color(0.3, 0.26, 0.2, a))


# ---------------------------------------------------------------------------
# Unit / building icon textures for the command panel (procedurally painted
# in a Generals-ish military style). Kept as ImageTextures so no PNG assets
# are needed for the UI.
# ---------------------------------------------------------------------------
static func get_icon(key: String) -> Texture2D:
	var cache_key := "icon_" + key
	if _cache.has(cache_key):
		return _cache[cache_key]
	var size := 64
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var bg := Color(0.075, 0.11, 0.12, 1.0)
	img.fill(bg)
	# Frame: dark steel with a thin bright inner border.
	for i in size:
		img.set_pixel(i, 0, bg.lightened(0.25))
		img.set_pixel(i, size - 1, bg.darkened(0.5))
		img.set_pixel(0, i, bg.lightened(0.25))
		img.set_pixel(size - 1, i, bg.darkened(0.5))
	var accent := Color("ffd166")
	match key:
		"infantry":
			_sil_rifleman(img, size, accent)
		"missile":
			_sil_rocket(img, size, accent)
		"tank":
			_sil_tank(img, size, accent)
		"humvee":
			_sil_car(img, size, accent)
		"aa":
			_sil_aa(img, size, accent)
		"heli":
			_sil_heli(img, size, accent)
		"jet":
			_sil_jet(img, size, accent)
		"harvester":
			_sil_truck(img, size, accent)
		"dozer":
			_sil_dozer(img, size, accent)
		"worker":
			_sil_worker(img, size, accent)
		"command":
			_sil_building(img, size, accent, 0)
		"power":
			_sil_power(img, size, accent)
		"supply":
			_sil_supply(img, size, accent)
		"barracks":
			_sil_building(img, size, accent, 1)
		"factory":
			_sil_building(img, size, accent, 2)
		"airfield":
			_sil_airfield(img, size, accent)
		"radar":
			_sil_radar(img, size, accent)
		"turret_mg":
			_sil_turret(img, size, accent, false)
		"turret_aa":
			_sil_turret(img, size, accent, true)
		"artillery":
			_sil_artillery(img, size, accent)
		"flame":
			_sil_flame(img, size, accent)
		"move":
			_sil_arrow(img, size, Color("59e8ff"))
		"attack":
			_sil_crosshair(img, size, Color("ff6b5a"))
		"guard":
			_sil_shield(img, size, Color("8fe2c0"))
		"stop":
			_sil_stop(img, size, Color("cfd6d8"))
		"harvest":
			_sil_pick(img, size, Color("ffd166"))
		"build":
			_sil_wrench(img, size, Color("ffd166"))
		"repair":
			_sil_wrench(img, size, Color("8fe2c0"))
		"formation":
			_sil_formation(img, size, Color("77e0a8"))
		"patrol":
			_sil_patrol(img, size, Color("59e8ff"))
		"rally":
			_sil_flag(img, size, accent)
		_:
			_sil_building(img, size, accent, 0)
	var tex := ImageTexture.create_from_image(img)
	_cache[cache_key] = tex
	return tex


static func _rect(img: Image, size: int, x0: float, y0: float, x1: float, y1: float, c: Color) -> void:
	var ax := clampi(int(x0), 0, size - 1)
	var bx := clampi(int(x1), 0, size - 1)
	var ay := clampi(int(y0), 0, size - 1)
	var by := clampi(int(y1), 0, size - 1)
	for y in range(mini(ay, by), maxi(ay, by) + 1):
		for x in range(mini(ax, bx), maxi(ax, bx) + 1):
			img.set_pixel(x, y, c)


static func _tri(img: Image, size: int, p0: Vector2, p1: Vector2, p2: Vector2, c: Color) -> void:
	var minx := clampi(int(floor(minf(p0.x, minf(p1.x, p2.x)))), 0, size - 1)
	var maxx := clampi(int(ceil(maxf(p0.x, maxf(p1.x, p2.x)))), 0, size - 1)
	var miny := clampi(int(floor(minf(p0.y, minf(p1.y, p2.y)))), 0, size - 1)
	var maxy := clampi(int(ceil(maxf(p0.y, maxf(p1.y, p2.y)))), 0, size - 1)
	for y in range(miny, maxy + 1):
		for x in range(minx, maxx + 1):
			var p := Vector2(float(x) + 0.5, float(y) + 0.5)
			var d0 := (p1 - p0).cross(p - p0)
			var d1 := (p2 - p1).cross(p - p1)
			var d2 := (p0 - p2).cross(p - p2)
			var has_neg := d0 < 0.0 or d1 < 0.0 or d2 < 0.0
			var has_pos := d0 > 0.0 or d1 > 0.0 or d2 > 0.0
			if not (has_neg and has_pos):
				img.set_pixel(x, y, c)


static func _circ(img: Image, size: int, cx: float, cy: float, r: float, c: Color) -> void:
	for y in range(clampi(int(cy - r), 0, size - 1), clampi(int(cy + r) + 1, 0, size - 1) + 1):
		for x in range(clampi(int(cx - r), 0, size - 1), clampi(int(cx + r) + 1, 0, size - 1) + 1):
			var d := Vector2(float(x) + 0.5 - cx, float(y) + 0.5 - cy).length()
			if d <= r:
				img.set_pixel(x, y, c)


static func _line(img: Image, size: int, a: Vector2, b: Vector2, width: float, c: Color) -> void:
	var steps := int(a.distance_to(b) * 2.0) + 1
	for i in range(steps + 1):
		var t := float(i) / float(steps)
		var p := a.lerp(b, t)
		_circ(img, size, p.x, p.y, width, c)


static func _sil_rifleman(img: Image, size: int, accent: Color) -> void:
	var body := Color("6c8a72")
	_circ(img, size, 32, 20, 6.5, Color("caa27c"))
	_rect(img, size, 24, 27, 40, 45, body)
	_rect(img, size, 26, 45, 31, 56, Color("3d4a3f"))
	_rect(img, size, 34, 45, 39, 56, Color("3d4a3f"))
	_line(img, size, Vector2(30, 40), Vector2(47, 33), 2.0, Color("2b2e30"))
	_rect(img, size, 44, 31, 58, 35, Color("2b2e30"))
	_circ(img, size, 33, 17, 3.0, body.darkened(0.3))


static func _sil_rocket(img: Image, size: int, accent: Color) -> void:
	var body := Color("6c8a72")
	_circ(img, size, 30, 20, 6.0, Color("caa27c"))
	_rect(img, size, 23, 27, 38, 46, body)
	_circ(img, size, 31, 17, 3.0, body.darkened(0.3))
	_line(img, size, Vector2(34, 44), Vector2(52, 22), 4.0, Color("3a3f42"))
	_tri(img, size, Vector2(50, 24), Vector2(58, 16), Vector2(54, 27), accent)


static func _sil_tank(img: Image, size: int, accent: Color) -> void:
	var hull := Color("87917e")
	_rect(img, size, 14, 38, 50, 50, hull.darkened(0.35))
	_rect(img, size, 18, 32, 46, 40, hull)
	_circ(img, size, 32, 28, 10.0, hull.lightened(0.1))
	_rect(img, size, 38, 26, 60, 30, Color("2e3336"))
	_rect(img, size, 16, 50, 48, 56, Color("23272a"))
	for i in 5:
		_circ(img, size, 19 + float(i) * 6.5, 53, 2.4, Color("3c4245"))
	_rect(img, size, 28, 24, 36, 27, accent.darkened(0.2))


static func _sil_car(img: Image, size: int, accent: Color) -> void:
	var hull := Color("78867f")
	_rect(img, size, 12, 34, 52, 46, hull)
	_rect(img, size, 20, 26, 40, 36, hull.lightened(0.08))
	_rect(img, size, 22, 28, 38, 33, Color("1e2b33"))
	_circ(img, size, 18, 48, 5.5, Color("23272a"))
	_circ(img, size, 46, 48, 5.5, Color("23272a"))
	_line(img, size, Vector2(34, 24), Vector2(48, 14), 1.8, Color("2b2e30"))
	_rect(img, size, 26, 42, 44, 45, accent.darkened(0.25))


static func _sil_aa(img: Image, size: int, accent: Color) -> void:
	var hull := Color("78867f")
	_rect(img, size, 14, 38, 50, 48, hull)
	_circ(img, size, 18, 50, 5.0, Color("23272a"))
	_circ(img, size, 46, 50, 5.0, Color("23272a"))
	_rect(img, size, 22, 22, 44, 34, Color("3a3f42"))
	for i in 3:
		_rect(img, size, 24 + float(i) * 6, 18, 27 + float(i) * 6, 30, accent.darkened(0.15))
	_rect(img, size, 24, 16, 44, 19, accent)


static func _sil_heli(img: Image, size: int, accent: Color) -> void:
	var hull := Color("7a8a84")
	_line(img, size, Vector2(8, 14), Vector2(56, 14), 2.0, Color("2b2e30"))
	_circ(img, size, 32, 15, 4.0, Color("2b2e30"))
	_circ(img, size, 30, 32, 11.0, hull)
	_circ(img, size, 22, 40, 3.5, Color("23272a"))
	_rect(img, size, 36, 26, 58, 29, hull.darkened(0.2))
	_rect(img, size, 16, 30, 24, 34, accent.darkened(0.2))
	_rect(img, size, 38, 30, 46, 34, accent.darkened(0.2))


static func _sil_jet(img: Image, size: int, accent: Color) -> void:
	var hull := Color("8a969c")
	_tri(img, size, Vector2(32, 8), Vector2(56, 52), Vector2(8, 52), hull.darkened(0.1))
	_tri(img, size, Vector2(32, 14), Vector2(44, 44), Vector2(20, 44), hull)
	_rect(img, size, 29, 16, 35, 42, hull.lightened(0.12))
	_circ(img, size, 32, 20, 3.0, Color("1e2b33"))
	_rect(img, size, 20, 44, 44, 47, accent.darkened(0.3))


static func _sil_truck(img: Image, size: int, accent: Color) -> void:
	var hull := Color("8a8f7a")
	_rect(img, size, 10, 32, 40, 48, hull.darkened(0.1))
	_rect(img, size, 40, 24, 54, 48, hull)
	_rect(img, size, 43, 27, 51, 34, Color("1e2b33"))
	_circ(img, size, 18, 50, 5.0, Color("23272a"))
	_circ(img, size, 47, 50, 5.0, Color("23272a"))
	_rect(img, size, 14, 26, 36, 33, Color("b89a63"))
	_rect(img, size, 12, 20, 34, 26, Color("a58a54"))
	_rect(img, size, 13, 41, 37, 44, accent.darkened(0.2))


static func _sil_dozer(img: Image, size: int, accent: Color) -> void:
	var hull := Color("8d8f72")
	_rect(img, size, 14, 34, 50, 50, hull.darkened(0.2))
	_rect(img, size, 22, 20, 40, 36, hull)
	_rect(img, size, 25, 23, 37, 30, Color("1e2b33"))
	_rect(img, size, 8, 40, 16, 52, Color("c8a24a"))
	_circ(img, size, 52, 48, 5.0, Color("23272a"))
	_rect(img, size, 24, 34, 38, 37, accent.darkened(0.25))


static func _sil_worker(img: Image, size: int, accent: Color) -> void:
	var body := Color("a08c5c")
	_circ(img, size, 30, 20, 6.0, Color("caa27c"))
	_rect(img, size, 23, 27, 38, 46, body)
	_rect(img, size, 25, 46, 30, 56, Color("5b4a30"))
	_rect(img, size, 32, 46, 37, 56, Color("5b4a30"))
	_line(img, size, Vector2(36, 44), Vector2(48, 24), 1.6, Color("6b5a3d"))
	_rect(img, size, 44, 20, 52, 26, Color("8a8f92"))


static func _sil_building(img: Image, size: int, accent: Color, kind: int) -> void:
	var wall := Color("9a948a")
	if kind == 0:
		_rect(img, size, 14, 24, 50, 54, wall)
		_rect(img, size, 18, 20, 46, 26, wall.lightened(0.1))
		_rect(img, size, 16, 32, 48, 36, Color("1e2b33"))
		_rect(img, size, 16, 44, 48, 47, Color("1e2b33"))
		_rect(img, size, 28, 48, 36, 56, Color("3e3b34"))
		_rect(img, size, 18, 24, 46, 27, accent.darkened(0.2))
	elif kind == 1:
		_rect(img, size, 12, 30, 52, 54, wall)
		_rect(img, size, 12, 26, 52, 30, accent.darkened(0.2))
		_rect(img, size, 22, 38, 34, 54, Color("3e3b34"))
		_rect(img, size, 16, 34, 20, 38, Color("1e2b33"))
		_rect(img, size, 42, 34, 50, 38, Color("1e2b33"))
		_line(img, size, Vector2(48, 16), Vector2(48, 30), 1.2, Color("8a9497"))
		_rect(img, size, 48, 14, 54, 20, accent)
	else:
		_rect(img, size, 10, 26, 54, 54, wall.darkened(0.08))
		_tri(img, size, Vector2(10, 26), Vector2(54, 26), Vector2(32, 14), wall.darkened(0.2))
		_rect(img, size, 18, 40, 46, 44, Color("55524a"))
		_rect(img, size, 18, 48, 46, 54, Color("3d3b36"))
		_rect(img, size, 44, 16, 50, 30, Color("78736a"))
		_rect(img, size, 11, 36, 53, 39, accent.darkened(0.25))


static func _sil_power(img: Image, size: int, accent: Color) -> void:
	_circ(img, size, 32, 32, 13.0, Color("8f9a9c"))
	_circ(img, size, 32, 32, 9.0, accent.darkened(0.1))
	_line(img, size, Vector2(32, 18), Vector2(32, 46), 2.0, Color("2b2e30"))
	_line(img, size, Vector2(24, 24), Vector2(40, 40), 2.0, Color("2b2e30"))
	_line(img, size, Vector2(40, 24), Vector2(24, 40), 2.0, Color("2b2e30"))
	_rect(img, size, 30, 8, 34, 19, Color("b7bec0"))
	_rect(img, size, 36, 10, 44, 16, Color("b7bec0"))


static func _sil_supply(img: Image, size: int, accent: Color) -> void:
	_rect(img, size, 12, 30, 52, 54, Color("a49a89"))
	_rect(img, size, 12, 26, 52, 30, accent.darkened(0.2))
	_rect(img, size, 16, 44, 48, 47, Color("3e3b34"))
	_rect(img, size, 18, 34, 26, 40, Color("b89a63"))
	_rect(img, size, 28, 34, 36, 40, Color("b89a63"))
	_rect(img, size, 38, 34, 46, 40, Color("b89a63"))
	_rect(img, size, 14, 50, 50, 54, Color("8f7546"))


static func _sil_airfield(img: Image, size: int, accent: Color) -> void:
	_circ(img, size, 32, 34, 16.0, Color("55534d"))
	_torus_icon(img, size, 32, 34, 13.0, 2.0, Color("cfc6a0"))
	_rect(img, size, 28, 22, 36, 46, Color("cfc6a0"))
	_rect(img, size, 22, 30, 42, 38, Color("cfc6a0"))
	_rect(img, size, 8, 52, 56, 58, accent.darkened(0.3))


static func _torus_icon(img: Image, size: int, cx: float, cy: float, r: float, w: float, c: Color) -> void:
	var a := 0.0
	while a < TAU:
		_circ(img, size, cx + cos(a) * r, cy + sin(a) * r, w, c)
		a += 0.08


static func _sil_radar(img: Image, size: int, accent: Color) -> void:
	_rect(img, size, 28, 34, 36, 54, Color("8f9a9c"))
	_circ(img, size, 32, 28, 15.0, Color("3c4245"))
	_circ(img, size, 32, 28, 12.0, Color("1f2a26"))
	for i in 3:
		_torus_icon(img, size, 32, 28, 4.0 + float(i) * 4.0, 0.8, Color("4e6b55"))
	_line(img, size, Vector2(32, 28), Vector2(44, 18), 1.4, accent)
	_circ(img, size, 44, 18, 2.0, accent)


static func _sil_turret(img: Image, size: int, accent: Color, aa: bool) -> void:
	if aa:
		_rect(img, size, 20, 34, 44, 50, Color("8d867a"))
		for i in 2:
			_rect(img, size, 24 + float(i) * 10, 20, 30 + float(i) * 10, 36, Color("cfd0c8"))
			_tri(img, size, Vector2(24 + float(i) * 10, 20), Vector2(30 + float(i) * 10, 20), Vector2(27 + float(i) * 10, 12), accent)
	else:
		_rect(img, size, 16, 40, 48, 56, Color("a8a293"))
		_rect(img, size, 22, 30, 42, 40, Color("938d7f"))
		_rect(img, size, 26, 24, 38, 30, Color("8d867a"))
		_rect(img, size, 30, 12, 34, 26, Color("2e3336"))
		_rect(img, size, 18, 36, 46, 39, accent.darkened(0.25))


static func _sil_artillery(img: Image, size: int, accent: Color) -> void:
	_rect(img, size, 14, 40, 50, 52, Color("7c7a62"))
	for i in 3:
		_circ(img, size, 20 + float(i) * 12, 52, 4.0, Color("23272a"))
	_line(img, size, Vector2(30, 40), Vector2(52, 18), 3.0, Color("3a3f42"))
	_rect(img, size, 26, 34, 40, 42, Color("8d8a70"))
	_rect(img, size, 18, 38, 46, 41, accent.darkened(0.25))


static func _sil_flame(img: Image, size: int, accent: Color) -> void:
	_rect(img, size, 14, 40, 50, 52, Color("7c6a45"))
	_circ(img, size, 18, 54, 4.5, Color("23272a"))
	_circ(img, size, 46, 54, 4.5, Color("23272a"))
	_rect(img, size, 24, 28, 40, 42, Color("8a3b2a"))
	_tri(img, size, Vector2(32, 10), Vector2(42, 28), Vector2(22, 28), Color("ff9d3c"))
	_tri(img, size, Vector2(32, 16), Vector2(38, 28), Vector2(26, 28), Color("ffd166"))


static func _sil_formation(img: Image, size: int, c: Color) -> void:
	# Three chevrons in a wedge, the usual RTS formation glyph.
	var gap := float(size) / 5.0
	for row in 3:
		var y := float(size) * 0.3 + float(row) * gap * 0.8
		var half := gap * (0.6 + float(row) * 0.55)
		for k in 3:
			var x := float(size) * 0.5 + (float(k) - 1.0) * half
			img.fill_rect(Rect2i(int(x) - 2, int(y), 4, 4), c)
			img.fill_rect(Rect2i(int(x) - 1, int(y) + 4, 2, 3), c.lightened(0.2))


static func _sil_arrow(img: Image, size: int, c: Color) -> void:
	_tri(img, size, Vector2(32, 10), Vector2(52, 34), Vector2(12, 34), c)
	_rect(img, size, 24, 34, 40, 52, c)


static func _sil_crosshair(img: Image, size: int, c: Color) -> void:
	_torus_icon(img, size, 32, 32, 13.0, 1.8, c)
	_rect(img, size, 30, 14, 34, 22, c)
	_rect(img, size, 30, 42, 34, 50, c)
	_rect(img, size, 14, 30, 22, 34, c)
	_rect(img, size, 42, 30, 50, 34, c)
	_circ(img, size, 32, 32, 2.2, c)


static func _sil_shield(img: Image, size: int, c: Color) -> void:
	_rect(img, size, 18, 14, 46, 32, c)
	_tri(img, size, Vector2(18, 32), Vector2(46, 32), Vector2(32, 52), c)
	_rect(img, size, 24, 22, 40, 28, Color(0.08, 0.12, 0.1, 1))


static func _sil_stop(img: Image, size: int, c: Color) -> void:
	_rect(img, size, 22, 22, 42, 42, c)
	_rect(img, size, 26, 26, 38, 38, Color(0.08, 0.11, 0.12, 1))


static func _sil_pick(img: Image, size: int, c: Color) -> void:
	_line(img, size, Vector2(20, 44), Vector2(42, 22), 2.4, Color("8a7448"))
	_circ(img, size, 44, 18, 8.0, c)
	_rect(img, size, 38, 20, 52, 26, c.darkened(0.2))
	_rect(img, size, 18, 46, 24, 52, c.darkened(0.3))


static func _sil_wrench(img: Image, size: int, c: Color) -> void:
	_line(img, size, Vector2(22, 46), Vector2(42, 24), 4.0, Color("9aa4a7"))
	_circ(img, size, 44, 18, 8.0, Color("9aa4a7"))
	_circ(img, size, 44, 18, 4.0, Color(0.08, 0.11, 0.12, 1))
	_circ(img, size, 20, 50, 5.0, Color("9aa4a7"))


static func _sil_patrol(img: Image, size: int, c: Color) -> void:
	_rect(img, size, 16, 26, 24, 34, c)
	_tri(img, size, Vector2(40, 26), Vector2(54, 34), Vector2(40, 42), c)
	_line(img, size, Vector2(20, 34), Vector2(40, 34), 2.0, c)
	_rect(img, size, 16, 44, 24, 52, c)


static func _sil_flag(img: Image, size: int, c: Color) -> void:
	_rect(img, size, 22, 12, 26, 52, Color("9aa4a7"))
	_tri(img, size, Vector2(26, 14), Vector2(50, 22), Vector2(26, 30), c)
	_rect(img, size, 16, 52, 34, 56, Color("5c5a50"))
