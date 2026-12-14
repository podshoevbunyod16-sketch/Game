extends RefCounted
## Procedural low-poly model library. Every vehicle, soldier and building is
## assembled from primitive meshes at runtime and baked into a vertex-coloured
## ArrayMesh. This keeps the repository free of copyright-encumbered models,
## keeps the download tiny for phones, and lets us instance identical meshes
## through MultiMeshes for very low draw-call counts.
##
## Faction silhouettes are deliberately distinct:
##   USA  — pale hulls, angular sensor masts, long gun barrels, blue accents
##   China — thicker hulls, boxy turrets, red-star livery, heavy tracks
##   GLA   — sand-coloured improvised vehicles, exposed frames, rocket racks

const FACTION_ACCENT := {
	"usa": Color("2f6f8f"),
	"china": Color("8f3a2f"),
	"gla": Color("7d6a33"),
}
const HULL_COLOR := {
	"usa": Color("7c8a86"),
	"china": Color("6d7462"),
	"gla": Color("a08c5c"),
}
const DARK_METAL := Color("2b3033")
const TRACK_COLOR := Color("202426")
const WINDOW_GLASS := Color("1d2b33")
const CONCRETE := Color("9a948a")
const SAND_BAG := Color("b3a077")
const INFANTRY_COLOR := {
	"usa": Color("456d5e"),
	"china": Color("5c5a3c"),
	"gla": Color("6f6446"),
}
const SKIN := Color("b98f68")

static var _cache: Dictionary = {}


# ---------------------------------------------------------------------------
# Low level helpers
# ---------------------------------------------------------------------------
static func _surface() -> ArrayMesh:
	var m := ArrayMesh.new()
	return m


static func _add_prim(mesh: ArrayMesh, shape: Mesh, xform: Transform3D, color: Color) -> void:
	var arrays: Array = shape.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = PackedInt32Array()
	if arrays[Mesh.ARRAY_INDEX] != null:
		indices = arrays[Mesh.ARRAY_INDEX]
	# Bake the transform into vertices/normals.
	var basis := xform.basis
	for i in verts.size():
		verts[i] = xform * verts[i]
		# Non-uniform scale needs inverse-transpose; our scales are uniform
		# or mild, so renormalising is enough visually.
		norms[i] = (basis * norms[i]).normalized()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Flat projected UVs: procedural meshes are untextured, but Godot needs a
	# UV channel present before it will generate tangents/normals buffers.
	for i in indices.size():
		var vi := indices[i]
		var v: Vector3 = verts[vi]
		st.set_normal(norms[vi])
		st.set_uv(Vector2(v.x * 0.25, v.z * 0.25))
		st.set_color(color)
		st.add_vertex(v)
	st.generate_tangents()
	st.commit(mesh)


static func _box(size: Vector3, offset: Vector3, color: Color, mesh: ArrayMesh, rot: Vector3 = Vector3.ZERO) -> void:
	var bm := BoxMesh.new()
	bm.size = size
	var t := Transform3D(Basis.from_euler(rot), offset)
	_add_prim(mesh, bm, t, color)


static func _cyl(radius: float, height: float, offset: Vector3, color: Color, mesh: ArrayMesh, rot: Vector3 = Vector3.ZERO, segments: int = 8) -> void:
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = height
	cm.radial_segments = segments
	cm.rings = 1
	var t := Transform3D(Basis.from_euler(rot), offset)
	_add_prim(mesh, cm, t, color)


static func _cone(radius: float, height: float, offset: Vector3, color: Color, mesh: ArrayMesh, rot: Vector3 = Vector3.ZERO) -> void:
	var cm := CylinderMesh.new()
	cm.top_radius = 0.02
	cm.bottom_radius = radius
	cm.height = height
	cm.radial_segments = 8
	cm.rings = 1
	var t := Transform3D(Basis.from_euler(rot), offset)
	_add_prim(mesh, cm, t, color)


static func _sphere(radius: float, offset: Vector3, color: Color, mesh: ArrayMesh) -> void:
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius * 2.0
	sm.radial_segments = 8
	sm.rings = 5
	_add_prim(mesh, sm, Transform3D(Basis.IDENTITY, offset), color)


static func _prism(width: float, height: float, depth: float, offset: Vector3, color: Color, mesh: ArrayMesh) -> void:
	_prism_rot(width, height, depth, offset, color, mesh, Vector3.ZERO)


static func _prism_rot(width: float, height: float, depth: float, offset: Vector3, color: Color, mesh: ArrayMesh, rot: Vector3) -> void:
	var pm := PrismMesh.new()
	pm.size = Vector3(width, height, depth)
	pm.left_to_right = 0.5
	var t := Transform3D(Basis.from_euler(rot), offset)
	_add_prim(mesh, pm, t, color)


static func _torus(inner: float, outer: float, offset: Vector3, color: Color, mesh: ArrayMesh, rot: Vector3 = Vector3.ZERO) -> void:
	var tm := TorusMesh.new()
	tm.inner_radius = inner
	tm.outer_radius = outer
	tm.rings = 12
	tm.ring_segments = 6
	var t := Transform3D(Basis.from_euler(rot), offset)
	_add_prim(mesh, tm, t, color)


# ---------------------------------------------------------------------------
# Public API — meshes cached by key.
# ---------------------------------------------------------------------------
static func unit_mesh(uid: String, faction: String) -> ArrayMesh:
	var key := "u_%s_%s" % [uid, faction]
	if _cache.has(key):
		return _cache[key]
	var mesh := ArrayMesh.new()
	var hull: Color = HULL_COLOR.get(faction, HULL_COLOR["usa"])
	var accent: Color = FACTION_ACCENT.get(faction, FACTION_ACCENT["usa"])
	match uid:
		"dozer":
			_build_dozer(mesh, hull, accent)
		"worker", "rebel_gla", "rpg_gla", "dragon_china", "tank_hunter_china", "rifleman_usa", "missile_usa":
			_build_infantry(mesh, faction, uid)
		"humvee_usa":
			_build_humvee(mesh, hull, accent)
		"crusader_usa":
			_build_tank(mesh, hull, accent, "usa")
		"humvee_mg_usa":
			_build_aa_vehicle(mesh, hull, accent)
		"comanche_usa", "mig_china":
			_build_helicopter(mesh, hull, accent)
		"aurora_usa":
			_build_jet(mesh, hull, accent)
		"supply_truck", "supply_truck_china", "worker_truck":
			_build_truck(mesh, hull, accent, faction)
		"technical_gla":
			_build_technical(mesh, hull, accent)
		"gatling_china":
			_build_gatling_tank(mesh, hull, accent)
		"battlemaster_china":
			_build_tank(mesh, hull, accent, "china")
		"overlord_china":
			_build_overlord(mesh, hull, accent)
		"dragon_tank_china":
			_build_flame_tank(mesh, hull, accent)
		"scorpion_gla":
			_build_scorpion(mesh, hull, accent)
		"quad_gla":
			_build_quad(mesh, hull, accent)
		"marauder_gla":
			_build_marauder(mesh, hull, accent)
		"scud_gla":
			_build_scud(mesh, hull, accent)
		_:
			_build_tank(mesh, hull, accent, "usa")
	_cache[key] = mesh
	return mesh


static func building_mesh(bid: String, faction: String) -> ArrayMesh:
	var key := "b_%s_%s" % [bid, faction]
	if _cache.has(key):
		return _cache[key]
	var mesh := ArrayMesh.new()
	var accent: Color = FACTION_ACCENT.get(faction, FACTION_ACCENT["usa"])
	var hull: Color = HULL_COLOR.get(faction, HULL_COLOR["usa"])
	match bid:
		"command_center", "command_center_china", "command_center_gla":
			_build_command_center(mesh, faction, hull, accent)
		"power_plant", "power_plant_china", "power_plant_gla":
			_build_power_plant(mesh, faction, hull, accent)
		"supply_center", "supply_center_china":
			_build_supply_center(mesh, faction, hull, accent)
		"supply_center_gla":
			_build_stash(mesh, faction, hull, accent)
		"barracks", "barracks_china", "barracks_gla":
			_build_barracks(mesh, faction, hull, accent)
		"war_factory", "war_factory_china", "war_factory_gla":
			_build_war_factory(mesh, faction, hull, accent)
		"airfield", "airfield_china":
			_build_airfield(mesh, faction, hull, accent)
		"strategy_center", "propaganda_center", "tunnel_network":
			_build_tech_center(mesh, faction, hull, accent)
		"patriot", "stinger_site":
			_build_missile_site(mesh, faction, hull, accent)
		"guard_tower_usa", "gattling_cannon":
			_build_gun_tower(mesh, faction, hull, accent, "usa")
		"bunker", "gla_turret":
			_build_gun_tower(mesh, faction, hull, accent, "gla")
		_:
			_build_gun_tower(mesh, faction, hull, accent, "usa")
	_cache[key] = mesh
	return mesh


static func clear_cache() -> void:
	_cache.clear()


# ---------------------------------------------------------------------------
# VEHICLES
# ---------------------------------------------------------------------------
static func _tracks(mesh: ArrayMesh, width: float, length: float, height: float) -> void:
	# Two track/wheel rows either side of the hull.
	for sx in [-1.0, 1.0]:
		_box(Vector3(0.55, height, length), Vector3(sx * (width * 0.5 + 0.26), height * 0.5, 0.0), TRACK_COLOR, mesh)
		for i in 4:
			var z := -length * 0.36 + float(i) * (length * 0.72 / 3.0)
			_box(Vector3(0.62, height * 0.7, length * 0.16), Vector3(sx * (width * 0.5 + 0.26), height * 0.5, z), DARK_METAL, mesh)


static func _build_tank(mesh: ArrayMesh, hull: Color, accent: Color, faction: String) -> void:
	var wide := 1.0 if faction == "china" else 0.92
	var heavy := 0.12 if faction == "china" else 0.0
	_tracks(mesh, 1.9 * wide, 3.9, 0.62 + heavy)
	# Hull: sloped glacis front, boxy rear.
	_box(Vector3(1.95 * wide, 0.6 + heavy, 3.3), Vector3(0, 0.55, -0.15), hull, mesh)
	_prism_rot(1.95 * wide, 0.55, 1.0, Vector3(0, 0.55, 1.62), hull.darkened(0.08), mesh, Vector3(0.32, 0, 0))
	# Turret: dome + mantlet + long barrel + cupola + antenna.
	_cyl(0.78 * wide, 0.5 + heavy, Vector3(0, 1.08 + heavy, -0.15), hull.lightened(0.05), mesh, Vector3.ZERO, 10)
	_box(Vector3(0.9 * wide, 0.42, 0.6), Vector3(0, 1.02 + heavy, 0.62), hull.darkened(0.06), mesh)
	_cyl(0.115, 2.5 + heavy * 2.0, Vector3(0, 1.06 + heavy, 1.75), DARK_METAL, mesh, Vector3(PI * 0.5, 0, 0), 6)
	_cyl(0.15, 0.4, Vector3(0, 1.06 + heavy, 2.9), DARK_METAL, mesh, Vector3(PI * 0.5, 0, 0), 6)
	_box(Vector3(0.36, 0.24, 0.36), Vector3(0.34, 1.4 + heavy, -0.38), hull.lightened(0.12), mesh)
	_cyl(0.025, 1.4, Vector3(-0.5, 1.8 + heavy, -0.6), DARK_METAL, mesh, Vector3.ZERO, 4)
	# Faction livery strip.
	_box(Vector3(1.98 * wide, 0.1, 0.9), Vector3(0, 0.88, -0.8), accent, mesh)


static func _build_overlord(mesh: ArrayMesh, hull: Color, accent: Color) -> void:
	_tracks(mesh, 2.5, 5.2, 0.9)
	_box(Vector3(2.55, 0.85, 4.5), Vector3(0, 0.75, -0.2), hull, mesh)
	_prism_rot(2.55, 0.7, 1.2, Vector3(0, 0.75, 2.15), hull.darkened(0.08), mesh, Vector3(0.3, 0, 0))
	_box(Vector3(1.9, 0.75, 1.7), Vector3(0, 1.45, -0.15), hull.lightened(0.05), mesh)
	_cyl(0.16, 3.6, Vector3(0, 1.4, 2.1), DARK_METAL, mesh, Vector3(PI * 0.5, 0, 0), 6)
	_box(Vector3(0.5, 0.35, 0.5), Vector3(0.55, 1.9, -0.5), hull.lightened(0.12), mesh)
	# Twin rocket pod racks (Overlord gattling/rocket variants).
	for sx in [-1.0, 1.0]:
		_box(Vector3(0.5, 0.5, 0.9), Vector3(sx * 0.95, 1.35, -0.85), DARK_METAL, mesh)
		_cyl(0.16, 0.6, Vector3(sx * 0.95, 1.35, -1.35), accent, mesh, Vector3(PI * 0.5, 0, 0), 6)
	_box(Vector3(2.58, 0.12, 1.2), Vector3(0, 1.0, -1.3), accent, mesh)


static func _build_scorpion(mesh: ArrayMesh, hull: Color, accent: Color) -> void:
	_tracks(mesh, 1.7, 3.3, 0.52)
	_box(Vector3(1.75, 0.5, 2.8), Vector3(0, 0.5, -0.1), hull, mesh)
	_prism_rot(1.75, 0.48, 0.8, Vector3(0, 0.5, 1.35), hull.darkened(0.1), mesh, Vector3(0.3, 0, 0))
	# Improvised turret: open frame with a rocket tube.
	_box(Vector3(0.75, 0.4, 0.7), Vector3(0, 0.95, -0.1), hull.lightened(0.06), mesh)
	_cyl(0.1, 2.0, Vector3(0.15, 0.98, 1.2), DARK_METAL, mesh, Vector3(PI * 0.5, 0, 0), 6)
	_box(Vector3(0.2, 0.2, 0.9), Vector3(-0.3, 1.1, 0.1), accent, mesh)
	_cyl(0.03, 1.2, Vector3(0.4, 1.5, -0.4), DARK_METAL, mesh, Vector3.ZERO, 4)


static func _build_marauder(mesh: ArrayMesh, hull: Color, accent: Color) -> void:
	_tracks(mesh, 1.95, 3.8, 0.62)
	_box(Vector3(2.0, 0.6, 3.2), Vector3(0, 0.56, -0.1), hull, mesh)
	_prism_rot(2.0, 0.55, 1.0, Vector3(0, 0.56, 1.55), hull.darkened(0.1), mesh, Vector3(0.32, 0, 0))
	_box(Vector3(0.9, 0.45, 0.8), Vector3(0, 1.06, -0.1), hull.lightened(0.05), mesh)
	# Rocket rack instead of a gun.
	for i in 2:
		for j in 2:
			_cyl(0.13, 0.8, Vector3(-0.2 + float(j) * 0.4, 1.15, 0.5 + float(i) * 0.0), DARK_METAL, mesh, Vector3(PI * 0.5, 0, 0), 6)
	_box(Vector3(2.02, 0.1, 0.9), Vector3(0, 0.88, -0.9), accent, mesh)


static func _build_dozer(mesh: ArrayMesh, hull: Color, accent: Color) -> void:
	_tracks(mesh, 1.35, 2.6, 0.55)
	_box(Vector3(1.4, 0.7, 1.6), Vector3(0, 0.62, 0.2), hull, mesh)
	# Cab.
	_box(Vector3(0.85, 0.8, 0.75), Vector3(0, 1.3, -0.15), hull.lightened(0.1), mesh)
	_box(Vector3(0.7, 0.45, 0.02), Vector3(0, 1.36, 0.2), WINDOW_GLASS, mesh)
	# Blade.
	_box(Vector3(2.0, 0.75, 0.25), Vector3(0, 0.55, 1.35), Color("c8a24a"), mesh)
	_box(Vector3(0.18, 0.4, 0.6), Vector3(-0.5, 0.75, 0.95), DARK_METAL, mesh)
	_box(Vector3(0.18, 0.4, 0.6), Vector3(0.5, 0.75, 0.95), DARK_METAL, mesh)
	# Warning beacon.
	_sphere(0.12, Vector3(0, 1.78, -0.2), Color("ffb347"), mesh)
	_box(Vector3(1.42, 0.1, 0.8), Vector3(0, 1.0, 0.6), accent, mesh)


static func _build_humvee(mesh: ArrayMesh, hull: Color, accent: Color) -> void:
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_cyl(0.34, 0.26, Vector3(sx * 0.95, 0.34, sz * 1.0), DARK_METAL, mesh, Vector3(PI * 0.5, 0, 0), 8)
	_box(Vector3(1.75, 0.5, 2.7), Vector3(0, 0.55, 0), hull, mesh)
	_box(Vector3(1.6, 0.55, 1.2), Vector3(0, 0.95, -0.5), hull.darkened(0.06), mesh)
	_prism_rot(1.7, 0.5, 0.9, Vector3(0, 0.62, 1.05), hull.darkened(0.1), mesh, Vector3(0.3, 0, 0))
	# Mounted .50 cal.
	_cyl(0.35, 0.25, Vector3(0, 1.25, -0.35), accent, mesh, Vector3.ZERO, 8)
	_cyl(0.06, 0.9, Vector3(0, 1.4, 0.1), DARK_METAL, mesh, Vector3(PI * 0.5, 0, 0), 5)
	_box(Vector3(1.78, 0.1, 0.7), Vector3(0, 0.82, 0.1), accent, mesh)


static func _build_technical(mesh: ArrayMesh, hull: Color, accent: Color) -> void:
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_cyl(0.3, 0.22, Vector3(sx * 0.85, 0.3, sz * 0.95), DARK_METAL, mesh, Vector3(PI * 0.5, 0, 0), 8)
	_box(Vector3(1.6, 0.45, 2.5), Vector3(0, 0.5, 0), hull, mesh)
	_box(Vector3(1.4, 0.4, 0.9), Vector3(0, 0.85, -0.6), hull.darkened(0.1), mesh)
	_box(Vector3(1.35, 0.5, 0.06), Vector3(0, 1.0, -0.15), WINDOW_GLASS, mesh)
	# Bed-mounted heavy MG.
	_cyl(0.05, 1.1, Vector3(0.1, 1.0, 0.45), DARK_METAL, mesh, Vector3(PI * 0.5, 0.12, 0), 5)
	_box(Vector3(0.55, 0.12, 0.55), Vector3(0.1, 0.82, 0.3), accent, mesh)


static func _build_aa_vehicle(mesh: ArrayMesh, hull: Color, accent: Color) -> void:
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_cyl(0.32, 0.24, Vector3(sx * 0.95, 0.32, sz * 0.95), DARK_METAL, mesh, Vector3(PI * 0.5, 0, 0), 8)
	_box(Vector3(1.7, 0.55, 2.6), Vector3(0, 0.55, 0), hull, mesh)
	_box(Vector3(1.15, 0.6, 1.1), Vector3(0, 1.02, -0.35), hull.lightened(0.08), mesh)
	# Missile box launcher.
	_box(Vector3(0.9, 0.55, 1.1), Vector3(0, 1.5, 0.35), DARK_METAL, mesh)
	for i in 3:
		for j in 2:
			_cyl(0.08, 0.7, Vector3(-0.22 + float(j) * 0.44, 1.6, 0.85), accent, mesh, Vector3(PI * 0.5, 0, 0), 5)
			box_rocket_dummy(mesh, Vector3(-0.22 + float(j) * 0.44, 1.6, 0.85), accent)


static func box_rocket_dummy(_mesh: ArrayMesh, _offset: Vector3, _color: Color) -> void:
	pass


static func _build_gatling_tank(mesh: ArrayMesh, hull: Color, accent: Color) -> void:
	_tracks(mesh, 1.8, 3.4, 0.52)
	_box(Vector3(1.85, 0.5, 2.9), Vector3(0, 0.5, -0.1), hull, mesh)
	_prism_rot(1.85, 0.48, 0.8, Vector3(0, 0.5, 1.4), hull.darkened(0.08), mesh, Vector3(0.3, 0, 0))
	_cyl(0.6, 0.4, Vector3(0, 0.92, -0.1), hull.lightened(0.08), mesh, Vector3.ZERO, 8)
	# Gatling barrels: a bundle of thin cylinders.
	for i in 5:
		var a := TAU * float(i) / 5.0
		_cyl(0.06, 1.5, Vector3(cos(a) * 0.14, 1.0, 0.85), DARK_METAL, mesh, Vector3(PI * 0.5, 0, 0), 4)
	_box(Vector3(1.88, 0.1, 0.9), Vector3(0, 0.8, -0.8), accent, mesh)


static func _build_flame_tank(mesh: ArrayMesh, hull: Color, accent: Color) -> void:
	_tracks(mesh, 1.8, 3.4, 0.55)
	_box(Vector3(1.85, 0.55, 2.9), Vector3(0, 0.55, -0.1), hull, mesh)
	_prism_rot(1.85, 0.5, 0.8, Vector3(0, 0.55, 1.4), hull.darkened(0.08), mesh, Vector3(0.3, 0, 0))
	_box(Vector3(0.9, 0.45, 0.8), Vector3(0, 1.02, -0.1), hull.lightened(0.06), mesh)
	# Fuel drums on the rear.
	for sx in [-1.0, 1.0]:
		_cyl(0.3, 0.7, Vector3(sx * 0.55, 1.1, -1.0), Color("8a3b2a"), mesh, Vector3.ZERO, 8)
	_cyl(0.09, 1.1, Vector3(0, 1.02, 0.8), Color("6b3a20"), mesh, Vector3(PI * 0.5, 0, 0), 5)
	_box(Vector3(1.88, 0.1, 0.9), Vector3(0, 0.86, -0.8), accent, mesh)


static func _build_quad(mesh: ArrayMesh, hull: Color, accent: Color) -> void:
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_cyl(0.32, 0.24, Vector3(sx * 0.9, 0.32, sz * 0.9), DARK_METAL, mesh, Vector3(PI * 0.5, 0, 0), 8)
	_box(Vector3(1.6, 0.45, 2.4), Vector3(0, 0.5, 0), hull, mesh)
	# Open rear with four flak barrels.
	_box(Vector3(1.2, 0.12, 0.9), Vector3(0, 0.76, -0.75), hull.darkened(0.12), mesh)
	for i in 2:
		for j in 2:
			_cyl(0.055, 1.0, Vector3(-0.2 + float(j) * 0.4, 1.05, -0.3), DARK_METAL, mesh, Vector3(PI * 0.5 - 0.4, 0, 0), 4)
	_box(Vector3(1.62, 0.1, 0.7), Vector3(0, 0.72, 0.4), accent, mesh)


static func _build_scud(mesh: ArrayMesh, hull: Color, accent: Color) -> void:
	# Heavy 8-wheel launcher with an elevated missile.
	for sx in [-1.0, 1.0]:
		for i in 3:
			var z := -1.4 + float(i) * 1.4
			_cyl(0.44, 0.3, Vector3(sx * 1.15, 0.44, z), DARK_METAL, mesh, Vector3(PI * 0.5, 0, 0), 10)
	_box(Vector3(2.1, 0.55, 3.9), Vector3(0, 0.62, 0), hull, mesh)
	_box(Vector3(1.0, 0.75, 1.1), Vector3(0, 1.15, 1.35), hull.lightened(0.06), mesh)
	# Elevated rail and the SCUD round.
	_box(Vector3(0.35, 0.4, 2.2), Vector3(-0.45, 1.35, -0.5), DARK_METAL, mesh, Vector3(-0.35, 0, 0))
	_box(Vector3(0.35, 0.4, 2.2), Vector3(0.45, 1.35, -0.5), DARK_METAL, mesh, Vector3(-0.35, 0, 0))
	_cyl(0.33, 3.2, Vector3(0, 1.65, -0.5), Color("8f8a70"), mesh, Vector3(PI * 0.5 - 0.35, 0, 0), 8)
	_cone(0.33, 0.7, Vector3(0, 2.35, 0.95), Color("5e5a45"), mesh, Vector3(PI * 0.5 - 0.35, 0, 0))
	_box(Vector3(2.12, 0.12, 1.1), Vector3(0, 0.94, -1.3), accent, mesh)


static func _build_truck(mesh: ArrayMesh, hull: Color, accent: Color, faction: String) -> void:
	for sx in [-1.0, 1.0]:
		for sz in [-1.4, 1.4]:
			_cyl(0.38, 0.28, Vector3(sx * 0.95, 0.38, sz), DARK_METAL, mesh, Vector3(PI * 0.5, 0, 0), 8)
	_box(Vector3(1.7, 0.55, 2.0), Vector3(0, 0.6, 1.0), hull, mesh)
	_box(Vector3(1.5, 0.7, 0.9), Vector3(0, 1.15, 1.45), hull.lightened(0.08), mesh)
	_box(Vector3(1.35, 0.42, 0.05), Vector3(0, 1.2, 1.9), WINDOW_GLASS, mesh)
	# Cargo bed with supply crates.
	_box(Vector3(1.75, 0.3, 2.3), Vector3(0, 0.62, -0.75), hull.darkened(0.1), mesh)
	var crate := Color("b89a63") if faction != "gla" else Color("a58a54")
	_box(Vector3(1.1, 0.65, 0.75), Vector3(-0.15, 1.0, -0.4), crate, mesh)
	_box(Vector3(0.85, 0.55, 0.65), Vector3(0.3, 0.95, -1.3), crate.darkened(0.08), mesh)
	_box(Vector3(1.78, 0.1, 0.8), Vector3(0, 0.86, 0.5), accent, mesh)


# ---------------------------------------------------------------------------
# AIRCRAFT
# ---------------------------------------------------------------------------
static func _build_helicopter(mesh: ArrayMesh, hull: Color, accent: Color) -> void:
	# Fuselage, cockpit, stub wings with rocket pods, tail boom and rotor.
	_sphere(0.72, Vector3(0, 0.35, 0.2), hull, mesh)
	_cyl(0.55, 1.4, Vector3(0, 0.35, 0.5), hull.lightened(0.05), mesh, Vector3(PI * 0.5, 0, 0), 8)
	_sphere(0.42, Vector3(0, 0.5, 1.15), WINDOW_GLASS, mesh)
	for sx in [-1.0, 1.0]:
		_box(Vector3(1.5, 0.12, 0.6), Vector3(sx * 0.95, 0.35, 0.2), hull.darkened(0.1), mesh)
		_cyl(0.2, 0.7, Vector3(sx * 1.35, 0.2, 0.25), DARK_METAL, mesh, Vector3(PI * 0.5, 0, 0), 6)
		_cone(0.1, 0.35, Vector3(sx * 1.35, 0.2, 0.7), accent, mesh, Vector3(PI * 0.5, 0, 0))
	_cyl(0.16, 2.0, Vector3(0, 0.42, -1.2), hull.darkened(0.05), mesh, Vector3(PI * 0.5, 0, 0), 6)
	_box(Vector3(0.06, 0.55, 0.4), Vector3(0.22, 0.7, -2.05), accent, mesh)
	# Rotor mast and blades.
	_cyl(0.09, 0.35, Vector3(0, 0.95, 0.2), DARK_METAL, mesh, Vector3.ZERO, 5)
	_box(Vector3(3.4, 0.03, 0.16), Vector3(0, 1.15, 0.2), DARK_METAL, mesh)
	_box(Vector3(0.16, 0.03, 3.4), Vector3(0, 1.15, 0.2), DARK_METAL, mesh)
	_box(Vector3(0.05, 0.05, 0.8), Vector3(0.28, 0.9, -2.25), DARK_METAL, mesh)


static func _build_jet(mesh: ArrayMesh, hull: Color, accent: Color) -> void:
	# Sleek delta-wing strike aircraft.
	_cyl(0.32, 4.6, Vector3(0, 0.4, 0), hull, mesh, Vector3(PI * 0.5, 0, 0), 8)
	_cone(0.32, 1.4, Vector3(0, 0.4, 2.9), hull.lightened(0.1), mesh, Vector3(PI * 0.5, 0, 0))
	_sphere(0.26, Vector3(0, 0.62, 1.5), WINDOW_GLASS, mesh)
	# Delta wings.
	_prism_rot(4.4, 0.12, 1.9, Vector3(0, 0.35, -0.6), hull.darkened(0.08), mesh, Vector3(0, 0, 0))
	_box(Vector3(4.0, 0.08, 0.9), Vector3(0, 0.34, -0.4), hull, mesh)
	# Tail fins.
	for sx in [-0.45, 0.45]:
		_prism_rot(0.08, 0.7, 0.9, Vector3(sx, 0.75, -1.7), hull.darkened(0.1), mesh, Vector3(0, 0, 0))
	_box(Vector3(0.7, 0.08, 0.5), Vector3(0, 0.72, -1.9), accent, mesh)
	# Engine nozzles.
	for sx in [-0.28, 0.28]:
		_cyl(0.17, 0.4, Vector3(sx, 0.4, -2.4), DARK_METAL, mesh, Vector3(PI * 0.5, 0, 0), 6)


# ---------------------------------------------------------------------------
# INFANTRY  (a small squad of stylised soldiers, Generals-style)
# ---------------------------------------------------------------------------
static func _build_infantry(mesh: ArrayMesh, faction: String, uid: String) -> void:
	var coat: Color = INFANTRY_COLOR.get(faction, INFANTRY_COLOR["usa"])
	var accent: Color = FACTION_ACCENT.get(faction, FACTION_ACCENT["usa"])
	var is_rocket := uid in ["missile_usa", "rpg_gla", "tank_hunter_china"]
	var is_worker := uid == "worker"
	var count := 4
	if is_worker:
		count = 3
	var spread := 0.55
	for i in count:
		var angle := TAU * float(i) / float(count)
		var ox := cos(angle) * spread
		var oz := sin(angle) * spread * 0.8
		_soldier(mesh, Vector3(ox, 0, oz), coat, accent, is_rocket, is_worker, float(i) * 0.3)


static func _soldier(mesh: ArrayMesh, base: Vector3, coat: Color, accent: Color, rocket: bool, worker: bool, yaw: float) -> void:
	var legs := Color("3a3f36") if not worker else Color("5b4a30")
	# Legs
	_box(Vector3(0.16, 0.42, 0.16), base + Vector3(-0.1, 0.21, 0), legs, mesh)
	_box(Vector3(0.16, 0.42, 0.16), base + Vector3(0.1, 0.21, 0), legs, mesh)
	# Torso
	_box(Vector3(0.38, 0.42, 0.24), base + Vector3(0, 0.63, 0), coat, mesh)
	# Vest / webbing
	_box(Vector3(0.4, 0.18, 0.27), base + Vector3(0, 0.6, 0), coat.darkened(0.18), mesh)
	# Head + helmet
	_sphere(0.13, base + Vector3(0, 0.93, 0), SKIN, mesh)
	_sphere(0.145, base + Vector3(0, 0.97, -0.01), coat.darkened(0.25), mesh)
	# Arms + weapon
	_box(Vector3(0.1, 0.32, 0.1), base + Vector3(-0.24, 0.62, 0.02), coat, mesh)
	_box(Vector3(0.1, 0.32, 0.1), base + Vector3(0.24, 0.62, 0.06), coat, mesh)
	if rocket:
		# Shoulder rocket tube with a visible warhead.
		_cyl(0.07, 0.85, base + Vector3(0.28, 0.72, 0.18), DARK_METAL, mesh, Vector3(PI * 0.5 - 0.15, 0, 0.25), 6)
		_cone(0.08, 0.2, base + Vector3(0.28, 0.73, 0.62), accent, mesh, Vector3(PI * 0.5, 0, 0.25))
	elif worker:
		# Shovel / toolbox.
		_cyl(0.03, 0.6, base + Vector3(0.26, 0.55, 0.1), DARK_METAL, mesh, Vector3(0.4, 0, 0.3), 4)
	else:
		# Rifle held across the chest.
		_box(Vector3(0.06, 0.06, 0.55), base + Vector3(0.2, 0.72, 0.2), Color("26282a"), mesh, Vector3(0, 0.2, 0))
		_box(Vector3(0.05, 0.12, 0.12), base + Vector3(0.24, 0.66, 0.05), DARK_METAL, mesh)


# ---------------------------------------------------------------------------
# BUILDINGS
# ---------------------------------------------------------------------------
static func _foundation(mesh: ArrayMesh, w: float, d: float, color: Color = CONCRETE) -> void:
	_box(Vector3(w, 0.22, d), Vector3(0, 0.11, 0), color, mesh)
	var trim := Color("4a4a44")
	_box(Vector3(w + 0.12, 0.06, d + 0.12), Vector3(0, 0.03, 0), trim, mesh)


static func _build_command_center(mesh: ArrayMesh, faction: String, hull: Color, accent: Color) -> void:
	var w := 13.0
	_foundation(mesh, w, w)
	# Multi-tier headquarters.
	_box(Vector3(8.0, 2.6, 8.0), Vector3(0, 1.5, 0), Color("a39a8a"), mesh)
	_box(Vector3(6.2, 1.8, 6.2), Vector3(0, 3.7, 0), Color("a89f8d"), mesh)
	_box(Vector3(4.2, 1.4, 4.2), Vector3(0, 5.3, 0), Color("b2a894"), mesh)
	# Roof detail: parapet, AC plant and ducting so the top tier is not a blank
	# pale plate when it catches the sun.
	_box(Vector3(4.5, 0.22, 4.5), Vector3(0, 6.05, 0), Color("8d8577"), mesh)
	_box(Vector3(1.5, 0.5, 2.2), Vector3(-1.1, 6.35, 0.4), Color("8f8a7e"), mesh)
	_box(Vector3(0.9, 0.34, 0.9), Vector3(1.25, 6.28, -1.25), Color("7d7870"), mesh)
	for dz2 in [-0.7, 0.1, 0.9]:
		_box(Vector3(3.0, 0.08, 0.16), Vector3(0, 6.2, dz2), Color("6f6a60"), mesh)
	# Window strip band.
	for y in [1.9, 3.9]:
		_box(Vector3(8.06, 0.45, 8.06), Vector3(0, float(y), 0), WINDOW_GLASS, mesh)
	# Corner bastions.
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_box(Vector3(2.2, 2.2, 2.2), Vector3(sx * 4.9, 1.2, sz * 4.9), Color("948b7c"), mesh)
			_cyl(0.16, 2.6, Vector3(sx * 4.9, 3.6, sz * 4.9), DARK_METAL, mesh, Vector3.ZERO, 4)
			_sphere(0.18, Vector3(sx * 4.9, 4.95, sz * 4.9), Color("ff6b5a") if faction != "china" else accent, mesh)
	# Radar dish on the roof.
	_cyl(0.14, 2.2, Vector3(0, 6.6, -1.2), DARK_METAL, mesh, Vector3.ZERO, 4)
	_cyl(1.1, 0.16, Vector3(0, 7.5, -1.2), Color("cfd6d8"), mesh, Vector3(0.5, 0.4, 0), 12)
	# Antenna mast.
	_cyl(0.06, 4.2, Vector3(1.4, 7.2, 1.2), DARK_METAL, mesh, Vector3.ZERO, 4)
	# Doors + entrance canopy.
	_box(Vector3(2.6, 1.5, 0.4), Vector3(0, 1.0, 4.1), Color("4c4a42"), mesh)
	_box(Vector3(3.6, 0.18, 1.8), Vector3(0, 2.6, 4.7), accent, mesh)
	# Faction banner colours.
	_box(Vector3(8.1, 0.35, 8.1), Vector3(0, 2.95, 0), accent.darkened(0.15), mesh)


static func _build_power_plant(mesh: ArrayMesh, faction: String, hull: Color, accent: Color) -> void:
	_foundation(mesh, 9.0, 9.0)
	if faction == "china":
		# Nuclear reactor: squat cooling towers.
		_box(Vector3(5.0, 2.4, 5.0), Vector3(0, 1.4, 0), Color("a8a396"), mesh)
		for sx in [-1.0, 1.0]:
			_cyl(1.9, 3.8, Vector3(sx * 2.2, 4.4, 0), Color("b9b4a6"), mesh, Vector3.ZERO, 12)
			_cyl(2.2, 0.5, Vector3(sx * 2.2, 2.8, 0), Color("8a857a"), mesh, Vector3.ZERO, 12)
			_cyl(2.6, 0.6, Vector3(sx * 2.2, 6.5, 0), Color("c8c2b3"), mesh, Vector3.ZERO, 12)
		_cyl(0.18, 2.4, Vector3(0, 3.6, 2.6), accent, mesh, Vector3.ZERO, 5)
	elif faction == "gla":
		# Salvaged generator: a shack with an exposed turbine.
		_box(Vector3(4.6, 2.0, 4.0), Vector3(-1.2, 1.2, 0), Color("9b8a63"), mesh)
		_cyl(1.4, 2.6, Vector3(2.4, 1.5, 0), Color("7d7460"), mesh, Vector3(PI * 0.5, 0, 0), 10)
		_torus(0.5, 1.5, Vector3(2.4, 1.5, 1.3), DARK_METAL, mesh, Vector3(PI * 0.5, 0, 0))
		_box(Vector3(0.3, 3.0, 0.3), Vector3(-2.4, 3.6, -1.4), DARK_METAL, mesh)
		_box(Vector3(4.7, 0.3, 4.1), Vector3(-1.2, 2.3, 0), accent, mesh)
	else:
		# Fusion reactor: glowing containment dome + condenser stacks.
		_box(Vector3(5.4, 1.8, 5.4), Vector3(0, 1.1, 0), Color("9fa7a8"), mesh)
		_sphere(2.35, Vector3(0, 3.4, 0), Color("7fd6e8"), mesh)
		_torus(2.0, 2.4, Vector3(0, 1.95, 0), Color("6c7476"), mesh, Vector3.ZERO)
		for sx in [-1.0, 1.0]:
			_cyl(0.55, 3.2, Vector3(sx * 3.2, 2.4, -2.4), Color("b7bec0"), mesh, Vector3.ZERO, 8)
		_box(Vector3(5.44, 0.3, 5.44), Vector3(0, 2.0, 0), accent, mesh)
		_cyl(0.08, 2.0, Vector3(1.8, 3.2, 1.8), DARK_METAL, mesh, Vector3.ZERO, 4)


static func _build_supply_center(mesh: ArrayMesh, faction: String, hull: Color, accent: Color) -> void:
	_foundation(mesh, 9.0, 9.0)
	# Depot with loading docks and stacked crates (Generals supply centre).
	_box(Vector3(6.4, 2.6, 5.2), Vector3(0, 1.5, -0.6), Color("ada394"), mesh)
	_box(Vector3(6.5, 0.4, 5.3), Vector3(0, 2.9, -0.6), accent, mesh)
	# Loading bay canopy faces one side.
	_box(Vector3(5.0, 0.18, 2.8), Vector3(0, 2.2, 3.0), Color("8d867a"), mesh)
	for sx in [-1.0, 1.0]:
		_cyl(0.12, 2.2, Vector3(sx * 2.35, 1.1, 3.6), DARK_METAL, mesh, Vector3.ZERO, 4)
	# Cargo crates.
	for i in 5:
		var x := -2.4 + float(i % 3) * 1.5
		var z := 2.2 + float(int(i / 3)) * 1.4
		_box(Vector3(1.2, 0.9, 1.1), Vector3(x, 0.65, z), Color("b89a63"), mesh)
		_box(Vector3(1.22, 0.12, 1.12), Vector3(x, 0.6, z), Color("8f7546"), mesh)
	# Fuel tanks.
	_cyl(1.1, 2.2, Vector3(2.6, 1.3, -2.4), Color("8a9497"), mesh, Vector3.ZERO, 10)
	_sphere(1.1, Vector3(2.6, 2.4, -2.4), Color("9aa4a7"), mesh)


static func _build_stash(mesh: ArrayMesh, faction: String, hull: Color, accent: Color) -> void:
	_foundation(mesh, 9.0, 9.0, Color("8f7f5c"))
	# GLA stash: tents, sandbag walls and casks.
	_prism_rot(4.4, 2.0, 3.4, Vector3(-1.0, 1.1, -1.0), Color("a08c62"), mesh, Vector3(0, 0.3, 0))
	_box(Vector3(3.6, 1.4, 2.6), Vector3(1.6, 0.8, 1.4), Color("94835c"), mesh)
	for i in 4:
		_cyl(0.42, 0.8, Vector3(-2.0 + float(i) * 1.1, 0.5, 2.8), Color("7c6a45"), mesh, Vector3.ZERO, 8)
	for i in 3:
		_box(Vector3(2.2, 0.5, 0.55), Vector3(float(i) * 0.1 - 0.6, 0.35, 3.6 + float(i) * 0.12), SAND_BAG, mesh)
	_box(Vector3(4.0, 1.8, 0.3), Vector3(-1.0, 1.0, 0.8), accent, mesh)


static func _build_barracks(mesh: ArrayMesh, faction: String, hull: Color, accent: Color) -> void:
	_foundation(mesh, 9.0, 9.0)
	# Long low barracks block with a drill yard.
	_box(Vector3(7.4, 2.2, 4.6), Vector3(0, 1.3, -1.4), Color("a49a89"), mesh)
	# Corrugated roof suggestion.
	for i in 4:
		_box(Vector3(7.5, 0.08, 0.5), Vector3(0, 2.6, -3.2 + float(i) * 0.95), Color("8f887a"), mesh)
	_box(Vector3(7.5, 0.3, 4.7), Vector3(0, 2.4, -1.4), accent.darkened(0.2), mesh)
	# Doorway and windows.
	_box(Vector3(1.6, 1.6, 0.2), Vector3(-1.8, 1.0, 0.85), Color("3e3b34"), mesh)
	_box(Vector3(5.6, 0.4, 0.04), Vector3(0, 1.7, 0.92), WINDOW_GLASS, mesh)
	# Flag pole and banner.
	_cyl(0.06, 3.4, Vector3(3.2, 3.3, 2.6), DARK_METAL, mesh, Vector3.ZERO, 4)
	_box(Vector3(1.3, 0.75, 0.03), Vector3(3.85, 4.5, 2.6), accent, mesh)
	# Sandbag range markers.
	for i in 3:
		_box(Vector3(1.6, 0.35, 0.45), Vector3(-2.4 + float(i) * 2.4, 0.3, 3.0), SAND_BAG, mesh)
	# Training dummy / obstacle course silhouette.
	_box(Vector3(0.12, 1.2, 0.12), Vector3(2.6, 0.75, 3.3), Color("6b5a3d"), mesh)


static func _build_war_factory(mesh: ArrayMesh, faction: String, hull: Color, accent: Color) -> void:
	_foundation(mesh, 13.0, 11.0)
	# Main assembly hall.
	_box(Vector3(9.6, 3.4, 6.6), Vector3(-0.6, 2.0, -1.0), Color("9e998e"), mesh)
	# Saw-tooth roof.
	for i in 3:
		_prism_rot(9.7, 0.9, 2.1, Vector3(-0.6, 4.0, -3.4 + float(i) * 2.2), Color("8c877c"), mesh, Vector3(0, 0, 0))
	# Big roller door facing out.
	_box(Vector3(4.4, 2.6, 0.3), Vector3(-0.6, 1.5, 2.45), Color("55524a"), mesh)
	for i in 3:
		_box(Vector3(4.4, 0.1, 0.32), Vector3(-0.6, 0.7 + float(i) * 0.7, 2.47), Color("3d3b36"), mesh)
	# Twin exhaust stacks.
	for sx in [-1.0, 1.0]:
		_cyl(0.6, 4.6, Vector3(sx * 3.4, 4.6, -3.2), Color("78736a"), mesh, Vector3.ZERO, 8)
		_cyl(0.66, 0.35, Vector3(sx * 3.4, 6.95, -3.2), Color("4f4b45"), mesh, Vector3.ZERO, 8)
	# Crane rail.
	_box(Vector3(0.22, 3.8, 0.22), Vector3(4.4, 2.3, 1.6), Color("b3a03a"), mesh)
	_box(Vector3(3.4, 0.2, 0.2), Vector3(3.0, 4.1, 1.6), Color("b3a03a"), mesh)
	_box(Vector3(9.7, 0.4, 6.7), Vector3(-0.6, 3.75, -1.0), accent, mesh)
	# Vehicle park markings on the apron.
	_box(Vector3(3.0, 0.04, 3.4), Vector3(3.4, 0.24, 3.2), Color("6a655b"), mesh)


static func _build_airfield(mesh: ArrayMesh, faction: String, hull: Color, accent: Color) -> void:
	_foundation(mesh, 15.0, 15.0, Color("6f6c64"))
	# Helipad / runway markings.
	_cyl(4.6, 0.06, Vector3(0, 0.25, 2.0), Color("55534d"), mesh, Vector3.ZERO, 20)
	_torus(4.2, 4.5, Vector3(0, 0.3, 2.0), Color("cfc6a0"), mesh, Vector3.ZERO)
	_box(Vector3(3.6, 0.06, 0.5), Vector3(0, 0.3, 2.0), Color("d9cf9f"), mesh)
	_box(Vector3(0.5, 0.06, 3.6), Vector3(0, 0.3, 2.0), Color("d9cf9f"), mesh)
	# Hangar.
	_box(Vector3(7.0, 2.6, 4.6), Vector3(0, 1.6, -3.6), Color("a09a8d"), mesh)
	_prism_rot(7.1, 1.4, 4.7, Vector3(0, 3.6, -3.6), Color("8f887a"), mesh, Vector3(0, 0, 0))
	_box(Vector3(4.2, 2.0, 0.3), Vector3(0, 1.3, -1.25), Color("4b4841"), mesh)
	# Control tower.
	_box(Vector3(1.9, 4.4, 1.9), Vector3(4.9, 2.4, -3.8), Color("b2ab9c"), mesh)
	_box(Vector3(2.3, 0.9, 2.3), Vector3(4.9, 4.9, -3.8), WINDOW_GLASS, mesh)
	_box(Vector3(7.1, 0.35, 4.7), Vector3(0, 3.15, -3.6), accent, mesh)
	# Fuel bowser.
	_cyl(0.6, 1.8, Vector3(-4.6, 0.9, 1.2), Color("a8894a"), mesh, Vector3(PI * 0.5, 0, 0), 8)
	for sx in [-1.0, 1.0]:
		_cyl(0.26, 0.2, Vector3(-4.6 + sx * 0.5, 0.36, 0.6), DARK_METAL, mesh, Vector3(PI * 0.5, 0, 0), 6)
		_cyl(0.26, 0.2, Vector3(-4.6 + sx * 0.5, 0.36, 1.8), DARK_METAL, mesh, Vector3(PI * 0.5, 0, 0), 6)


static func _build_tech_center(mesh: ArrayMesh, faction: String, hull: Color, accent: Color) -> void:
	_foundation(mesh, 9.0, 9.0)
	# A tiered research/command bunker with a big radar.
	_box(Vector3(6.2, 2.0, 6.2), Vector3(0, 1.2, 0), Color("a09a8b"), mesh)
	_box(Vector3(4.4, 1.6, 4.4), Vector3(0, 3.0, 0), Color("b1a997"), mesh)
	_box(Vector3(2.6, 1.3, 2.6), Vector3(0, 4.5, 0), Color("bdb4a2"), mesh)
	_box(Vector3(6.25, 0.35, 6.25), Vector3(0, 2.25, 0), accent, mesh)
	# Large radar dish.
	_cyl(0.2, 3.0, Vector3(0, 6.0, -1.4), DARK_METAL, mesh, Vector3.ZERO, 4)
	_cyl(1.6, 0.22, Vector3(0, 7.4, -1.4), Color("cfd6d8"), mesh, Vector3(0.6, 0.3, 0), 14)
	_box(Vector3(1.0, 0.1, 0.1), Vector3(0.1, 7.5, -1.3), Color("8f9a9c"), mesh, Vector3(2.0, 0.4, 0.2))
	# Windows.
	_box(Vector3(4.45, 0.35, 4.45), Vector3(0, 3.4, 0), WINDOW_GLASS, mesh)
	# Satellite dishes on the corners.
	for sx in [-1.0, 1.0]:
		_cyl(0.6, 0.12, Vector3(sx * 2.6, 1.4, 2.6), Color("cfd6d8"), mesh, Vector3(1.2, 0.4, 0), 10)


static func _build_missile_site(mesh: ArrayMesh, faction: String, hull: Color, accent: Color) -> void:
	_foundation(mesh, 6.0, 6.0, Color("8f887a"))
	# Base emplacement + rotating turret with two missiles.
	_cyl(1.8, 0.6, Vector3(0, 0.5, 0), Color("8d867a"), mesh, Vector3.ZERO, 12)
	_box(Vector3(1.7, 0.9, 1.7), Vector3(0, 1.25, 0), hull, mesh)
	for sx in [-1.0, 1.0]:
		_box(Vector3(0.6, 0.55, 2.2), Vector3(sx * 0.5, 1.8, 0.2), DARK_METAL, mesh, Vector3(-0.25, 0, 0))
		_cyl(0.2, 1.6, Vector3(sx * 0.5, 2.15, 0.85), Color("cfd0c8"), mesh, Vector3(PI * 0.5 - 0.25, 0, 0), 8)
		_cone(0.2, 0.4, Vector3(sx * 0.5, 2.35, 1.68), accent, mesh, Vector3(PI * 0.5 - 0.25, 0, 0))
	# Radar tracking arm.
	_cyl(0.05, 0.8, Vector3(0.75, 2.2, -0.6), DARK_METAL, mesh, Vector3.ZERO, 4)
	_box(Vector3(0.5, 0.3, 0.04), Vector3(0.75, 2.6, -0.6), accent, mesh)
	_box(Vector3(4.2, 0.4, 0.5), Vector3(0, 0.4, 2.4), SAND_BAG, mesh)


static func _build_gun_tower(mesh: ArrayMesh, faction: String, hull: Color, accent: Color, style: String) -> void:
	_foundation(mesh, 6.0, 6.0, Color("8f887a"))
	if style == "gla":
		# Sandbag-and-scrap emplacement.
		for i in 3:
			_box(Vector3(5.0, 0.45, 0.6), Vector3(0, 0.35 + float(i) * 0.42, 2.2 - float(i) * 0.12), SAND_BAG, mesh)
		_box(Vector3(1.2, 1.4, 1.2), Vector3(0.8, 0.9, -0.7), Color("8f7f58"), mesh)
		_cyl(0.12, 1.0, Vector3(-0.6, 1.1, 0.2), DARK_METAL, mesh, Vector3(PI * 0.5 - 0.1, 0, 0), 5)
		_box(Vector3(0.4, 0.35, 0.9), Vector3(-0.6, 0.95, 0.0), DARK_METAL, mesh)
		_box(Vector3(1.8, 0.16, 1.0), Vector3(0.8, 1.65, -0.7), accent, mesh)
	else:
		# Concrete gun tower: a two-storey tower with a ring of windows.
		_box(Vector3(2.2, 3.2, 2.2), Vector3(0, 1.9, 0), Color("a8a293"), mesh)
		_box(Vector3(2.6, 0.7, 2.6), Vector3(0, 3.8, 0), Color("938d7f"), mesh)
		_box(Vector3(2.65, 0.4, 2.65), Vector3(0, 3.55, 0), WINDOW_GLASS, mesh)
		# Roof gun.
		_box(Vector3(1.0, 0.55, 1.0), Vector3(0, 4.35, 0), hull, mesh)
		_cyl(0.07, 1.3, Vector3(0, 4.6, 0.75), DARK_METAL, mesh, Vector3(PI * 0.5, 0, 0), 5)
		_box(Vector3(2.62, 0.3, 2.62), Vector3(0, 4.1, 0), accent, mesh)
		# Ammo boxes at the base.
		_box(Vector3(1.0, 0.5, 0.7), Vector3(1.6, 0.4, 1.4), Color("6f6a44"), mesh)
