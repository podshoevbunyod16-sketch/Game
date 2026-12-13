extends Node3D
## 3D presentation of the simulation. Reads `world` state every frame and
## updates instanced MultiMeshes (one draw call per unit/building type), an
## FX particle pool, selection markers and a scrolling shader fog overlay.
##
## No gameplay logic lives here. It never mutates world state.

const GameData := preload("res://game/core/game_data.gd")
const NavGrid := preload("res://game/core/nav_grid.gd")
const MeshLib := preload("res://game/view/mesh_lib.gd")
const FxTextures := preload("res://game/view/fx_textures.gd")

const TERRAIN_CHUNKS := 8     # chunks per side, for culling-friendly terrain
const MAX_FX := 220

var world
var my_player: int = 0
var camera: Camera3D
var view_player: int = 0

# Terrain
var _terrain_meshes: Array[MeshInstance3D] = []
var _decor_trees: MultiMeshInstance3D
var _decor_rocks: MultiMeshInstance3D
var _supply_pads: Array[MeshInstance3D] = []
var _supply_crystals: MultiMeshInstance3D
var _fog_overlay: MeshInstance3D
var _fog_material: ShaderMaterial
var _road: MeshInstance3D
var _oasis: MeshInstance3D

# Entities
var _unit_types: Dictionary = {}      # key "uid_faction" -> {mmi, mesh, list}
var _building_types: Dictionary = {}  # key "bid_faction" -> {mmi, mesh, list}
var _projectile_root: Node3D
var _proj_pool: Array[MeshInstance3D] = []
var _fx_root: Node3D
var _fx_pool: Array[Dictionary] = []
var _fx_seed: int = 12345
var _debug_done := false
var _selection_root: Node3D
var _selection_rings: Array[MeshInstance3D] = []
var _health_bars_root: Node3D
var _hp_bar_material_cache: Dictionary = {}
var _hover_ring: MeshInstance3D
var _attack_line: MeshInstance3D
var _placement_preview: MultiMeshInstance3D
var _placement_valid := true
var _placement_footprint := Vector2i(2, 2)
var _placement_origin := Vector2i.ZERO
var _ghost: MeshInstance3D
var _target_marker: MeshInstance3D
var _sun: DirectionalLight3D
var _env: WorldEnvironment
var _world_scale: float = 1.0
var _time_of_day: float = 0.28
var _last_camera_use := 0.0
var _water: MeshInstance3D
var _selected_handles: Array = []
var _frame_timer: float = 0.0
var _fog_dirty: bool = true
var _fog_timer: float = 0.0

signal frame_ready


func setup(p_world, p_player: int) -> void:
	world = p_world
	my_player = p_player
	view_player = p_player
	name = "BattleView"


func _ready() -> void:
	_setup_environment()
	_build_terrain()
	_build_roads_and_water()
	_build_supplies()
	_build_selection_layer()
	_build_fog()
	_build_placement_preview()
	_validate_world()


func _setup_environment() -> void:
	_env = WorldEnvironment.new()
	var environment := Environment.new()
	var sky_mat := ProceduralSkyMaterial.new()
	var pal: Dictionary = world.terrain.palette
	sky_mat.sky_top_color = pal.get("sky", Color("9fc4dd"))
	sky_mat.sky_horizon_color = pal.get("fog", Color("d8c7a4")).lightened(0.1)
	sky_mat.ground_bottom_color = pal.get("fog", Color("d8c7a4"))
	sky_mat.ground_horizon_color = pal.get("sky", Color("9fc4dd")).darkened(0.15)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	environment.sky = sky
	environment.background_mode = Environment.BG_SKY
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_energy = float(pal.get("ambient", 0.6)) * 0.55
	environment.ambient_light_color = pal.get("sky", Color("9fc4dd"))
	environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	environment.tonemap_white = 1.0
	environment.tonemap_exposure = 0.92
	var preset := 1
	if _has_autoload():
		preset = GameState.graphics_preset
	# Distance haze should read as *depth*, not as a white veil over the army:
	# keep it thin, tint it with the terrain rather than the bright sky colour,
	# and lose it quickly with distance.
	environment.fog_enabled = true
	environment.fog_light_color = pal.get("fog", Color("d8c7a4")).darkened(0.22)
	environment.fog_light_energy = 0.55
	environment.fog_density = 0.0016
	environment.fog_sky_affect = 0.2
	environment.fog_aerial_perspective = 0.15
	environment.glow_enabled = preset >= 2
	environment.ssao_enabled = false
	_env.environment = environment
	_sun = DirectionalLight3D.new()
	_sun.light_color = pal.get("sun", Color("fff1d6"))
	_sun.light_energy = float(pal.get("sun_energy", 1.2)) * 0.78
	_sun.shadow_enabled = preset >= 1
	_sun.directional_shadow_max_distance = 140.0
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	add_child(_sun)
	_sun.rotation_degrees = Vector3(-52, -38, 0)
	add_child(_env)
	if preset >= 1:
		var fill := DirectionalLight3D.new()
		fill.light_color = Color("9fc4dd")
		fill.light_energy = 0.22
		fill.rotation_degrees = Vector3(-30, 140, 0)
		add_child(fill)


func _has_autoload() -> bool:
	var root := get_tree().root
	return root.has_node("GameState")


func apply_preset() -> void:
	if _sun == null:
		return
	var preset := 1
	if _has_autoload():
		preset = GameState.graphics_preset
	_sun.shadow_enabled = preset >= 1
	if _env != null:
		_env.environment.glow_enabled = preset >= 2


# ---------------------------------------------------------------------------
# TERRAIN
# ---------------------------------------------------------------------------
func _build_terrain() -> void:
	var nav: NavGrid = world.nav
	var n := nav.size
	var cell := NavGrid.CELL
	var chunk_cells := int(ceil(float(n) / float(TERRAIN_CHUNKS)))
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.94
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	for cz in TERRAIN_CHUNKS:
		for cx in TERRAIN_CHUNKS:
			var x0 := cx * chunk_cells
			var z0 := cz * chunk_cells
			var x1 := mini(x0 + chunk_cells, n - 1)
			var z1 := mini(z0 + chunk_cells, n - 1)
			if x1 <= x0 or z1 <= z0:
				continue
			var mesh := _build_terrain_chunk(nav, x0, z0, x1, z1, cell)
			if mesh == null:
				continue
			var mi := MeshInstance3D.new()
			mi.mesh = mesh
			mi.material_override = mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi)
			_terrain_meshes.append(mi)
	# Decorations
	_decor_trees = _make_decor_multimesh(world.terrain.deco_trees, "tree")
	_decor_rocks = _make_decor_multimesh(world.terrain.deco_rocks, "rock")
	# Map border markers — low posts so the edge reads clearly.
	_build_border(nav, cell)


func _build_terrain_chunk(nav: NavGrid, x0: int, z0: int, x1: int, z1: int, cell: float) -> ArrayMesh:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var pal_colors: Array = world.terrain.TERRAIN_COLORS.get(world.terrain.biome, world.terrain.TERRAIN_COLORS["desert"])
	var vert_index := {}
	var idx := PackedInt32Array()
	for z in range(z0, z1 + 1):
		for x in range(x0, x1 + 1):
			var i := z * nav.size + x
			var h := nav.heights[i]
			# Slight variation so the flat desert is not a dead colour plane.
			var wx := float(x) * cell
			var wz := float(z) * cell
			var wob := sin(float(x) * 1.7 + float(z) * 0.9) * 0.04 + sin(float(x) * 0.37) * 0.03
			verts.append(Vector3(wx + wob, h, wz + wob))
			# Normal from neighbours.
			var hl := nav.heights[z * nav.size + maxi(x - 1, 0)]
			var hr := nav.heights[z * nav.size + mini(x + 1, nav.size - 1)]
			var hu := nav.heights[maxi(z - 1, 0) * nav.size + x]
			var hd := nav.heights[mini(z + 1, nav.size - 1) * nav.size + x]
			normals.append(Vector3(hl - hr, 2.0 * cell, hu - hd).normalized())
			var t := nav.terrain_type[i]
			if t < 0 or t >= pal_colors.size():
				t = 0
			var c: Color = pal_colors[t]
			# Shade from slope for readable relief.
			var slope := clampf(absf(hl - hr) + absf(hu - hd), 0.0, 4.0) * 0.05
			c = c.darkened(slope * 0.5)
			# Subtle per-cell noise.
			var n2 := float((x * 73856093) ^ (z * 19349663)) * 0.000001
			c = c.lightened((fmod(absf(n2), 1.0) - 0.5) * 0.05)
			colors.append(c)
			vert_index[Vector2i(x, z)] = verts.size() - 1
	for z in range(z0, z1):
		for x in range(x0, x1):
			var a: int = vert_index.get(Vector2i(x, z), 0)
			var b: int = vert_index.get(Vector2i(x + 1, z), 0)
			var c2: int = vert_index.get(Vector2i(x, z + 1), 0)
			var d: int = vert_index.get(Vector2i(x + 1, z + 1), 0)
			idx.append_array([a, c2, b, b, c2, d])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _build_border(nav: NavGrid, cell: float) -> void:
	var n := nav.size
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.95, 0.7, 0.3, 0.35)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _make_post_mesh()
	var count := (n / 2) * 4
	mm.instance_count = count
	var k := 0
	for side in 4:
		for t in (n / 2):
			var c := 0
			var x := 0.0
			var z := 0.0
			var uc := float(t * 2)
			match side:
				0:
					x = uc * cell
					z = 2.0 * cell
				1:
					x = uc * cell
					z = float(n - 2) * cell
				2:
					x = 2.0 * cell
					z = uc * cell
				_:
					x = float(n - 2) * cell
					z = uc * cell
			if k >= count:
				break
			var y := nav.height_at(x, z)
			mm.set_instance_transform(k, Transform3D(Basis.IDENTITY, Vector3(x, y, z)))
			k += 1
	mm.instance_count = k
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)


func _make_post_mesh() -> ArrayMesh:
	var m := ArrayMesh.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.4, 1.6, 0.4)
	var arrays := bm.get_mesh_arrays()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m


func _make_decor_multimesh(items: Array, kind: String) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var mesh: ArrayMesh
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	var pal: Dictionary = world.terrain.palette
	if kind == "tree":
		mesh = _make_tree_mesh(pal.get("tree", Color("6f7a3d")), pal.get("trunk", Color("5b4630")))
	else:
		mesh = _make_rock_mesh(pal.get("rock", Color("8d6b4a")))
	mm.mesh = mesh
	mm.instance_count = maxi(1, items.size())
	for i in items.size():
		var it: Dictionary = items[i]
		var p: Vector3 = it["pos"]
		var s := float(it["scale"])
		var basis := Basis.from_euler(Vector3(0, float(it.get("yaw", 0.0)), 0)).scaled(Vector3(s, s, s))
		mm.set_instance_transform(i, Transform3D(basis, Vector3(p.x, p.y, p.z)))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	if kind == "tree":
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	else:
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(mmi)
	return mmi


func _make_tree_mesh(foliage: Color, trunk: Color) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.18
	trunk_mesh.bottom_radius = 0.28
	trunk_mesh.height = 2.2
	trunk_mesh.radial_segments = 5
	_append_colored(mesh, trunk_mesh, Transform3D(Basis.IDENTITY, Vector3(0, 1.1, 0)), trunk)
	var canopy := SphereMesh.new()
	canopy.radius = 1.4
	canopy.height = 2.0
	canopy.radial_segments = 7
	canopy.rings = 4
	_append_colored(mesh, canopy, Transform3D(Basis.IDENTITY, Vector3(0, 2.7, 0)), foliage)
	var canopy2 := SphereMesh.new()
	canopy2.radius = 1.0
	canopy2.height = 1.5
	canopy2.radial_segments = 6
	canopy2.rings = 3
	_append_colored(mesh, canopy2, Transform3D(Basis.IDENTITY, Vector3(0.4, 3.2, 0.2)), foliage.lightened(0.08))
	return mesh


func _make_rock_mesh(color: Color) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var sph := SphereMesh.new()
	sph.radius = 1.0
	sph.height = 1.4
	sph.radial_segments = 6
	sph.rings = 4
	_append_colored(mesh, sph, Transform3D(Basis.IDENTITY.scaled(Vector3(1.2, 0.7, 1.0)), Vector3(0, 0.3, 0)), color)
	return mesh


func _append_colored(mesh: ArrayMesh, prim: Mesh, xform: Transform3D, color: Color) -> void:
	var arrays: Array = prim.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = PackedInt32Array()
	if arrays[Mesh.ARRAY_INDEX] != null:
		indices = arrays[Mesh.ARRAY_INDEX]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in indices.size():
		var vi := indices[i]
		st.set_normal((xform.basis * norms[vi]).normalized())
		st.set_color(color)
		st.add_vertex(xform * verts[vi])
	st.commit(mesh)


func _build_roads_and_water() -> void:
	# Oasis / water patches: flat translucent planes over T_OASIS cells.
	var nav: NavGrid = world.nav
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.16, 0.38, 0.42, 0.85)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.08
	mat.metallic = 0.4
	mat.emission_enabled = true
	mat.emission = Color(0.05, 0.16, 0.2)
	var verts := PackedVector3Array()
	var idx := PackedInt32Array()
	var v := 0
	for z in nav.size:
		for x in nav.size:
			if nav.terrain_type[z * nav.size + x] != 5:
				continue
			var p: Vector3 = nav.cell_to_world(Vector2i(x, z))
			var c := NavGrid.CELL * 0.5
			verts.append_array([
				Vector3(p.x - c, p.y + 0.06, p.z - c),
				Vector3(p.x + c, p.y + 0.06, p.z - c),
				Vector3(p.x - c, p.y + 0.06, p.z + c),
				Vector3(p.x + c, p.y + 0.06, p.z + c),
			])
			idx.append_array([v, v + 2, v + 1, v + 1, v + 2, v + 3])
			v += 4
	if v > 0:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_INDEX] = idx
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		_water = MeshInstance3D.new()
		_water.mesh = m
		_water.material_override = mat
		_water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_water)


func _build_supplies() -> void:
	# Supply fields get a marked pad and floating crates (Generals-style).
	var pad_mat := StandardMaterial3D.new()
	pad_mat.albedo_color = Color(0.62, 0.52, 0.3)
	pad_mat.roughness = 1.0
	var crate_mat := StandardMaterial3D.new()
	crate_mat.vertex_color_use_as_albedo = true
	var crate_mesh := ArrayMesh.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.4, 1.0, 1.2)
	_append_colored(crate_mesh, bm, Transform3D(Basis.IDENTITY, Vector3(0, 0.5, 0)), Color("c0a05e"))
	var band := BoxMesh.new()
	band.size = Vector3(1.45, 0.2, 1.25)
	_append_colored(crate_mesh, band, Transform3D(Basis.IDENTITY, Vector3(0, 0.55, 0)), Color("8f7546"))
	_supply_crystals = MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = crate_mesh
	var total := 0
	for s in world.terrain.supplies:
		total += 6
	mm.instance_count = maxi(1, total)
	var k := 0
	for s in world.terrain.supplies:
		var p: Vector3 = world.nav.cell_to_world(s["cell"])
		var pad := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 4.2
		cyl.bottom_radius = 4.4
		cyl.height = 0.09
		cyl.radial_segments = 10
		pad.mesh = cyl
		pad.material_override = pad_mat
		pad.position = p + Vector3(0, 0.04, 0)
		pad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(pad)
		_supply_pads.append(pad)
		for i in 6:
			var a := TAU * float(i) / 6.0 + float(k) * 0.4
			var r := 1.7
			var pos := p + Vector3(cos(a) * r, 0.0, sin(a) * r)
			var basis := Basis.from_euler(Vector3(0, a * 1.7, 0))
			mm.set_instance_transform(k, Transform3D(basis, pos))
			k += 1
	mm.instance_count = k
	mm.mesh = crate_mesh
	_supply_crystals.multimesh = mm
	_supply_crystals.material_override = crate_mat
	_supply_crystals.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(_supply_crystals)


# ---------------------------------------------------------------------------
# SELECTION + FOG LAYERS
# ---------------------------------------------------------------------------
func _build_selection_layer() -> void:
	_selection_root = Node3D.new()
	_selection_root.name = "Selection"
	add_child(_selection_root)
	_hover_ring = _make_ring_instance(Color(0.4, 0.9, 1.0, 0.5), 1.0, 0.12)
	_hover_ring.visible = false
	add_child(_hover_ring)
	_target_marker = _make_ring_instance(Color(1.0, 0.35, 0.3, 0.8), 0.7, 0.25)
	_target_marker.visible = false
	add_child(_target_marker)
	_attack_line = MeshInstance3D.new()
	var im := ImmediateMesh.new()
	_attack_line.mesh = im
	var lmat := StandardMaterial3D.new()
	lmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lmat.albedo_color = Color(1.0, 0.4, 0.3, 0.7)
	lmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_attack_line.material_override = lmat
	_attack_line.visible = false
	add_child(_attack_line)
	_fx_root = Node3D.new()
	_fx_root.name = "FX"
	add_child(_fx_root)
	_projectile_root = Node3D.new()
	_projectile_root.name = "Projectiles"
	add_child(_projectile_root)
	_ghost = MeshInstance3D.new()
	_ghost.visible = false
	add_child(_ghost)


func _make_ring_instance(color: Color, radius: float, width: float) -> MeshInstance3D:
	var torus := TorusMesh.new()
	torus.inner_radius = radius - width * 0.5
	torus.outer_radius = radius + width * 0.5
	torus.rings = 24
	torus.ring_segments = 4
	var mi := MeshInstance3D.new()
	mi.mesh = torus
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.no_depth_test = false
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _build_fog() -> void:
	# A flat grid mesh over the battlefield sampled with a fog texture updated
	# from the simulation's per-player visibility arrays.
	var nav: NavGrid = world.nav
	var sub := 16.0
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	var cols := int(nav.size * NavGrid.CELL / sub)
	var rows := cols
	var v := 0
	for z in rows + 1:
		for x in cols + 1:
			var wx := float(x) * sub
			var wz := float(z) * sub
			var h := nav.height_at(wx, wz)
			verts.append(Vector3(wx, h + 0.55, wz))
			uvs.append(Vector2(float(x) / float(cols), float(z) / float(rows)))
	for z in rows:
		for x in cols:
			var a := z * (cols + 1) + x
			var b := a + 1
			var c := a + cols + 1
			var d := c + 1
			idx.append_array([a, c, b, b, c, d])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_fog_material = ShaderMaterial.new()
	_fog_material.shader = preload("res://game/view/fog.gdshader")
	_fog_material.set_shader_parameter("fog_tex", _make_fog_texture())
	_fog_material.set_shader_parameter("fog_color", Color(0.035, 0.045, 0.055, 0.94))
	_fog_material.set_shader_parameter("edge_color", Color(0.12, 0.16, 0.19, 0.0))
	_fog_overlay = MeshInstance3D.new()
	_fog_overlay.mesh = m
	_fog_overlay.material_override = _fog_material
	_fog_overlay.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_fog_overlay)
	_update_fog_texture()


func _make_fog_texture() -> ImageTexture:
	var fg: int = world.fog_grid
	var img := Image.create(fg, fg, false, Image.FORMAT_RGBA8)
	img.fill(Color(1, 1, 1, 1))
	return ImageTexture.create_from_image(img)


func _update_fog_texture() -> void:
	if _fog_material == null:
		return
	var fg: int = world.fog_grid
	var vis: PackedByteArray = world.get_fog_visible(view_player)
	var seen: PackedByteArray = world.get_fog_seen(view_player)
	var img := Image.create(fg, fg, false, Image.FORMAT_RGBA8)
	for z in fg:
		for x in fg:
			var i := z * fg + x
			var a := 0.0
			var s: int = vis[i]
			if s == 2:
				a = 0.0
			elif s == 1:
				a = 0.62
			else:
				a = 1.0
			if seen[i] == 0 and s == 0:
				a = 1.0
			img.set_pixel(x, z, Color(1, 1, 1, a))
	if _fog_material.get_shader_parameter("fog_tex") != null:
		(_fog_material.get_shader_parameter("fog_tex") as ImageTexture).set_image(img)


func _build_placement_preview() -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var bm := BoxMesh.new()
	bm.size = Vector3(NavGrid.CELL * 0.92, 0.35, NavGrid.CELL * 0.92)
	mm.mesh = bm
	mm.use_colors = true
	mm.instance_count = 16 * 16
	_placement_preview = MultiMeshInstance3D.new()
	_placement_preview.multimesh = mm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_placement_preview.material_override = mat
	_placement_preview.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_placement_preview.visible = false
	add_child(_placement_preview)


func _validate_world() -> void:
	if world == null:
		push_error("BattleView: no world assigned")


# ---------------------------------------------------------------------------
# FRAME UPDATE
# ---------------------------------------------------------------------------
func refresh() -> void:
	_sync_entities()
	_sync_projectiles()
	_sync_fog()
	if not _debug_done:
		_debug_done = true
		call_deferred("_debug_report")
	_sync_selection()


func _process(delta: float) -> void:
	if world == null:
		return
	_frame_timer += delta
	if _frame_timer >= 0.05:
		_frame_timer = 0.0
		_sync_entities()
		_sync_projectiles()
		_sync_fog()
	if not _debug_done:
		_debug_done = true
		call_deferred("_debug_report")
		_sync_selection()
	_update_fx(delta)
	if camera != null:
		_update_supply_glow(delta)


var _crate_anim := 0.0


func _update_supply_glow(delta: float) -> void:
	_crate_anim += delta
	# Crates bob gently to read as a resource.
	if _supply_crystals == null:
		return
	var mm: MultiMesh = _supply_crystals.multimesh
	if mm == null:
		return
	# Cheap: only animate every few frames.
	if int(_crate_anim * 8.0) % 3 != 0:
		return
	var idx := 0
	for s in world.terrain.supplies:
		var p: Vector3 = world.nav.cell_to_world(s["cell"])
		for i in 6:
			if idx >= mm.instance_count:
				break
			var a := TAU * float(i) / 6.0 + float(idx) * 0.4
			var r := 1.7
			var pos := p + Vector3(cos(a) * r, 0.15 + sin(_crate_anim * 1.6 + float(i)) * 0.12, sin(a) * r)
			var basis := Basis.from_euler(Vector3(0, a * 1.7 + _crate_anim * 0.1, 0))
			mm.set_instance_transform(idx, Transform3D(basis, pos))
			idx += 1


func _sync_entities() -> void:
	var visible_units: Dictionary = {}
	for u in world.units.values():
		var owner := int(u["owner"])
		if owner != view_player:
			if not world.is_visible_to(view_player, u["pos"]):
				continue
		var faction: String = world.players[owner]["faction"]
		var key := "%s|%s" % [u["id"], faction]
		if not _unit_types.has(key):
			_unit_types[key] = _make_unit_entry(u["id"], faction)
		var entry: Dictionary = _unit_types[key]
		var list: Array = entry["list"]
		var color: Color = world.players[owner]["color"]
		var scale := 1.0
		if u["squad"] > 1:
			scale = 1.0
		var basis := Basis.from_euler(Vector3(0, float(u["yaw"]), 0))
		# Tilt aircraft by heading for a nicer flight read.
		if u["air"]:
			var pitch := -0.06 if u["moving"] else 0.0
			basis = basis * Basis.from_euler(Vector3(pitch, 0, 0))
		var pos: Vector3 = u["pos"]
		if u["air"]:
			pos.y += sin(world.time * 1.6 + float(u["handle"])) * 0.25
		basis = basis.scaled(Vector3(scale, scale, scale))
		list.append({"xform": Transform3D(basis, pos), "color": _colored(color, u, owner), "hp": float(u["hp"]) / maxf(1.0, float(u["max_hp"]))})
	# Build multimeshes and hide stale entries.
	for key in _unit_types:
		var entry: Dictionary = _unit_types[key]
		var list: Array = entry["list"]
		var mmi: MultiMeshInstance3D = entry["mmi"]
		var mm: MultiMesh = entry["mm"]
		mm.instance_count = maxi(1, list.size())
		for i in list.size():
			var item: Dictionary = list[i]
			mm.set_instance_transform(i, item["xform"])
			mm.set_instance_color(i, item["color"])
		mmi.visible = not list.is_empty()
		list.clear()
	# Buildings
	var bkeys: Dictionary = {}
	for b in world.buildings.values():
		var owner := int(b["owner"])
		if owner != view_player and not world.is_visible_to(view_player, b["pos"]):
			continue
		var faction: String = b["faction"]
		var key := "%s|%s" % [b["id"], faction]
		if not _building_types.has(key):
			_building_types[key] = _make_building_entry(b["id"], faction)
		var entry2: Dictionary = _building_types[key]
		var list2: Array = entry2["list"]
		var color2: Color = world.players[owner]["color"]
		var basis2 := Basis.from_euler(Vector3(0, 0, 0))
		var scale2 := 1.0
		if b.has("building_scale"):
			scale2 = float(b["building_scale"])
		# Under-construction buildings rise out of the ground.
		var prog := clampf(float(b["built"]) / 100.0, 0.0, 1.0)
		var y_off := -3.0 * (1.0 - prog)
		if not b["complete"]:
			scale2 *= lerpf(0.25, 1.0, prog)
		basis2 = basis2.scaled(Vector3(scale2, scale2, scale2))
		var bpos: Vector3 = b["pos"]
		bpos.y += y_off
		list2.append({"xform": Transform3D(basis2, bpos), "color": _building_tint(color2, b, owner), "hp": float(b["hp"]) / maxf(1.0, float(b["max_hp"])), "prog": prog, "complete": b["complete"]})
	for key2 in _building_types:
		var entry3: Dictionary = _building_types[key2]
		var list3: Array = entry3["list"]
		var mmi2: MultiMeshInstance3D = entry3["mmi"]
		var mm2: MultiMesh = entry3["mm"]
		mm2.instance_count = maxi(1, list3.size())
		for i in list3.size():
			var item2: Dictionary = list3[i]
			mm2.set_instance_transform(i, item2["xform"])
			mm2.set_instance_color(i, item2["color"])
		mmi2.visible = not list3.is_empty()
		list3.clear()


func _make_unit_entry(uid: String, faction: String) -> Dictionary:
	var mesh := MeshLib.unit_mesh(uid, faction)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = 1
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.albedo_color = Color(1, 1, 1)
	mat.roughness = 0.72
	mat.metallic = 0.18
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(mmi)
	return {"mmi": mmi, "mm": mm, "list": []}


func _debug_report() -> void:
	var reported := false
	for b in world.buildings.values():
		if not reported:
			var owner := int(b["owner"])
			var c: Color = _building_tint(world.players[owner]["color"], b, owner)
			print("VIEWDBG tint=", c, " srgb=", c.is_srgb(), " player_color=", world.players[owner]["color"])
			print("VIEWDBG mat vertex_color_is_srgb=true use_as_albedo=true tonemap=ACES exp=0.92 sun=", _sun.light_energy if _sun else -1.0)
			reported = true
	for key in _building_types:
		var e: Dictionary = _building_types[key]
		var m: MultiMesh = e["mm"]
		if m.instance_count > 0 and m.use_colors:
			print("VIEWDBG instance0=", m.get_instance_color(0), " visible=", m.visible_instance_count)
			break


func _make_building_entry(bid: String, faction: String) -> Dictionary:
	var mesh := MeshLib.building_mesh(bid, faction)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = 1
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.9
	mat.metallic = 0.05
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(mmi)
	return {"mmi": mmi, "mm": mm, "list": []}


func _colored(base: Color, u: Dictionary, owner: int) -> Color:
	# Tint ghost-less: the faction livery is already in the mesh; this adds a
	# subtle team rim by tinting secondary surfaces. Keep it close to white so
	# models stay authentic, and flash white when the unit fires.
	# Instance colours MULTIPLY the authored vertex colours, so the neutral value
	# is white. Anything above 1.0 blows the model out to a white silhouette.
	var tint := Color(1, 1, 1, 1)
	if float(u.get("fire_flash", 0.0)) > 0.0:
		# Muzzle flash: warm the hull without leaving the valid colour range.
		tint = Color(1.0, 0.94, 0.84, 1.0)
	if owner == view_player:
		# Friendly units read slightly cool/neutral.
		tint = tint.lerp(Color(0.94, 0.98, 1.0, 1.0), 0.35)
	else:
		# Hostile units get a subtle red-livery shift.
		tint = tint.lerp(Color(1.0, 0.88, 0.84, 1.0), 0.3)
	return tint


func _building_tint(base: Color, b: Dictionary, owner: int) -> Color:
	var tint := Color(1, 1, 1, 1)
	if not b["complete"]:
		# Construction sites read as unpainted concrete.
		tint = Color(0.72, 0.78, 0.82, 1.0)
	if owner != view_player:
		tint = tint.lerp(Color(1.0, 0.86, 0.8, 1.0), 0.25)
	return tint


func _sync_projectiles() -> void:
	var pool := _proj_pool
	var i := 0
	for pr in world.projectiles:
		if i >= pool.size():
			var mi := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.16, 0.16, 1.1)
			mi.mesh = bm
			var m := StandardMaterial3D.new()
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.albedo_color = Color(1.0, 0.72, 0.32)
			m.emission_enabled = true
			m.emission = Color(1.0, 0.55, 0.2)
			mi.material_override = m
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_projectile_root.add_child(mi)
			pool.append(mi)
		var mi2: MeshInstance3D = pool[i]
		mi2.visible = true
		var dir: Vector3 = (pr["target_pos"] - pr["pos"])
		if dir.length_squared() < 0.0001:
			dir = Vector3(0, 0, 1)
		dir = dir.normalized()
		mi2.position = pr["pos"]
		var up := Vector3.UP
		var basis := Basis.IDENTITY
		if absf(dir.dot(up)) < 0.98:
			basis = Basis.looking_at(dir, up)
		mi2.basis = basis
		match String(pr["fx"]):
			"missile":
				mi2.scale = Vector3(1.4, 1.4, 2.2)
			"rocket":
				mi2.scale = Vector3(1.0, 1.0, 1.5)
			_:
				mi2.scale = Vector3.ONE
		i += 1
	for j in range(i, pool.size()):
		pool[j].visible = false


func _sync_selection() -> void:
	# Pool ring meshes for selected units.
	var idx := 0
	for h in _selected_handles:
		var u = world.units.get(h, null)
		if u == null:
			continue
		if idx >= _selection_rings.size():
			var ring := _make_ring_instance(Color(0.35, 0.95, 1.0, 0.55), 1.0, 0.12)
			_selection_root.add_child(ring)
			_selection_rings.append(ring)
		var ring2: MeshInstance3D = _selection_rings[idx]
		ring2.visible = true
		ring2.position = u["pos"] + Vector3(0, 0.08, 0)
		ring2.scale = Vector3(maxf(0.8, float(u["radius"]) * 1.2), 1.0, maxf(0.8, float(u["radius"]) * 1.2))
		idx += 1
	for j in range(idx, _selection_rings.size()):
		_selection_rings[j].visible = false


func set_selected(handles: Array) -> void:
	_selected_handles = handles


func _sync_fog() -> void:
	_fog_timer += 0.06
	if _fog_timer < 0.18:
		return
	_fog_timer = 0.0
	_update_fog_texture()


# ---------------------------------------------------------------------------
# EFFECTS (driven by world.events)
# ---------------------------------------------------------------------------
func handle_events(events: Array) -> void:
	for e in events:
		match String(e.get("type", "")):
			"weapon_fired":
				_spawn_muzzle(e.get("pos", Vector3.ZERO), String(e.get("class", "small_arms")))
			"impact":
				_spawn_impact(e.get("pos", Vector3.ZERO), String(e.get("class", "small_arms")), String(e.get("fx", "tracer")))
			"beam":
				_spawn_beam(e.get("from", Vector3.ZERO), e.get("to", Vector3.ZERO), String(e.get("class", "laser")))
			"flame":
				_spawn_flame(e.get("from", Vector3.ZERO), e.get("to", Vector3.ZERO))
			"unit_died":
				_spawn_death(e.get("pos", Vector3.ZERO), bool(e.get("air", false)), false)
			"building_died", "explosion_big":
				_spawn_death(e.get("pos", Vector3.ZERO), false, true)
			"building_fire":
				pass


func _spawn_muzzle(pos: Vector3, wclass: String) -> void:
	var kind := "flash"
	var size := 0.5
	if wclass in ["cannon", "artillery"]:
		size = 1.1
	elif wclass in ["rocket", "aa"]:
		kind = "flash"
		size = 0.7
	_spawn_billboard(pos, kind, size, 0.16, Color(1, 0.85, 0.5, 1))


func _spawn_impact(pos: Vector3, wclass: String, fx: String) -> void:
	var size := 0.8
	var kind := "flash"
	match wclass:
		"cannon", "explosive", "artillery":
			size = 1.8
			kind = "fire"
		"rocket", "aa":
			size = 1.4
			kind = "fire"
		"flame":
			size = 1.1
			kind = "fire"
		_:
			size = 0.6
			kind = "spark"
	_spawn_billboard(pos, kind, size, 0.36, Color(1, 0.8, 0.4, 1))
	if size > 1.2:
		_spawn_ring(pos, size * 1.6, 0.5)
		_spawn_smoke(pos, size * 0.5, 2.2)


func _spawn_death(pos: Vector3, air: bool, building: bool) -> void:
	var big := 2.6 if building else 1.3
	if air:
		pos.y = maxf(pos.y, 2.0)
	_spawn_billboard(pos, "fire", big, 0.9, Color(1, 0.7, 0.3, 1))
	_spawn_billboard(pos + Vector3(0, 0.6, 0), "fire", big * 0.7, 1.2, Color(1, 0.6, 0.25, 1))
	_spawn_smoke(pos + Vector3(0, 1.0, 0), big, 3.5)
	_spawn_ring(pos, big * 2.2, 0.7)
	for i in (3 if building else 1):
		_spawn_debris(pos)
	if building:
		for i in 3:
			_spawn_billboard(pos + Vector3(_fx_rand(-2.0, 2.0), 1.0 + float(i), _fx_rand(-2.0, 2.0)), "fire", big * 0.6, 1.4, Color(1, 0.55, 0.2, 1))


func _spawn_beam(from: Vector3, to: Vector3, wclass: String) -> void:
	var im := ImmediateMesh.new()
	im.surface_begin(Mesh.PRIMITIVE_LINES)
	var color := Color(1.0, 0.35, 0.25) if wclass != "laser" else Color(0.4, 0.9, 1.0)
	im.surface_set_color(color)
	im.surface_add_vertex(from)
	im.surface_add_vertex(to)
	im.surface_end()
	var mi := MeshInstance3D.new()
	mi.mesh = im
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fx_root.add_child(mi)
	_add_fx_script(mi, {"life": 0.1, "fade": true})


func _spawn_flame(from: Vector3, to: Vector3) -> void:
	var mid := from.lerp(to, 0.5)
	_spawn_billboard(mid, "fire", 1.4, 0.3, Color(1, 0.55, 0.2, 1))
	_spawn_billboard(to, "fire", 1.6, 0.45, Color(1, 0.5, 0.15, 1))


func _spawn_billboard(pos: Vector3, kind: String, size: float, life: float, color: Color) -> void:
	var mi := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(size * 2.0, size * 2.0)
	mi.mesh = qm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.albedo_texture = FxTextures.get_texture(kind)
	m.albedo_color = color
	m.no_depth_test = false
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mi.material_override = m
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fx_root.add_child(mi)
	_add_fx_script(mi, {"life": life, "fade": true, "grow": 1.8, "start_size": size})


func _spawn_smoke(pos: Vector3, size: float, life: float) -> void:
	var mi := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(size * 2.0, size * 2.0)
	mi.mesh = qm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.albedo_texture = FxTextures.get_texture("smoke")
	m.albedo_color = Color(0.3, 0.29, 0.27, 0.7)
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mi.material_override = m
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fx_root.add_child(mi)
	_add_fx_script(mi, {"life": life, "fade": true, "grow": 2.6, "rise": 1.2, "start_size": size, "base_alpha": 0.7})


func _spawn_ring(pos: Vector3, radius: float, life: float) -> void:
	var mi := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.7
	tm.outer_radius = 1.0
	tm.rings = 20
	tm.ring_segments = 3
	mi.mesh = tm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(1.0, 0.85, 0.6, 0.8)
	m.emission_enabled = true
	m.emission = Color(1.0, 0.6, 0.25)
	mi.material_override = m
	mi.position = pos + Vector3(0, 0.3, 0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fx_root.add_child(mi)
	_add_fx_script(mi, {"life": life, "fade": true, "grow": radius * 2.0 + 1.0, "start_size": 1.0, "base_alpha": 0.8})


## Presentation-only randomness: purely cosmetic jitter, seeded from the world
## clock so screenshots and tests stay stable frame to frame.
func _fx_rand(lo: float, hi: float) -> float:
	_fx_seed = (_fx_seed * 1103515245 + 12345) & 0x7FFFFFFF
	var unit := float(_fx_seed) / 2147483647.0
	return lo + unit * (hi - lo)


func _spawn_debris(pos: Vector3) -> void:
	for i in 4:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		var s := _fx_rand(0.15, 0.45)
		bm.size = Vector3(s, s, s)
		mi.mesh = bm
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.22, 0.2, 0.18)
		m.roughness = 1.0
		mi.material_override = m
		mi.position = pos + Vector3(_fx_rand(-0.6, 0.6), _fx_rand(0.4, 1.4), _fx_rand(-0.6, 0.6))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_fx_root.add_child(mi)
		var dir := Vector3(_fx_rand(-1.0, 1.0), _fx_rand(0.6, 1.6), _fx_rand(-1.0, 1.0))
		_add_fx_script(mi, {"life": _fx_rand(0.7, 1.3), "grow": 0.0, "start_size": 1.0, "vel": dir * _fx_rand(2.5, 5.5), "gravity": true})


func _add_fx_script(node: Node3D, cfg: Dictionary) -> void:
	# Pool-friendly: use a tiny tween-less per-node animation driven here.
	cfg["node"] = node
	cfg["age"] = 0.0
	if not cfg.has("start_size"):
		cfg["start_size"] = 1.0
	if not cfg.has("grow"):
		cfg["grow"] = 1.0
	if cfg.has("vel"):
		cfg["velocity"] = cfg["vel"]
		cfg.erase("vel")
	_fx_pool.append(cfg)
	if _fx_pool.size() > MAX_FX:
		# Recycle the oldest effect immediately.
		var old: Dictionary = _fx_pool.pop_front()
		if is_instance_valid(old["node"]):
			old["node"].queue_free()


func _update_fx(delta: float) -> void:
	var keep: Array[Dictionary] = []
	for cfg in _fx_pool:
		var node: Node3D = cfg["node"]
		if not is_instance_valid(node):
			continue
		cfg["age"] = float(cfg["age"]) + delta
		var t := float(cfg["age"]) / maxf(0.01, float(cfg["life"]))
		if t >= 1.0:
			node.queue_free()
			continue
		var mat: StandardMaterial3D = node.material_override
		if mat != null and bool(cfg.get("fade", false)):
			var c := mat.albedo_color
			mat.albedo_color = Color(c.r, c.g, c.b, float(cfg.get("base_alpha", c.a)) * (1.0 - t))
		if float(cfg.get("grow", 0.0)) > 0.0:
			var s := lerpf(1.0, float(cfg["grow"]), sqrt(t))
			node.scale = Vector3(s, s, s)
		if cfg.has("velocity"):
			var v: Vector3 = cfg["velocity"]
			if bool(cfg.get("gravity", false)):
				v.y -= 12.0 * delta
			node.position += v * delta
			cfg["velocity"] = v
		if bool(cfg.get("rise", false)) or cfg.has("rise"):
			node.position.y += float(cfg.get("rise", 0.0)) * delta * 0.6
		keep.append(cfg)
	_fx_pool = keep


# ---------------------------------------------------------------------------
# PLACEMENT PREVIEW
# ---------------------------------------------------------------------------
func set_ghost(bid: String, faction: String) -> void:
	if bid == "":
		_ghost.visible = false
		_placement_preview.visible = false
		return
	var mesh := MeshLib.building_mesh(bid, faction)
	_ghost.mesh = mesh
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.4, 1.0, 0.8, 0.4)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ghost.material_override = m
	_ghost.visible = true
	_placement_preview.visible = true
	var def: Dictionary = GameData.BUILDINGS.get(bid, {})
	var fp: Array = def.get("footprint", [2, 2])
	_placement_footprint = Vector2i(int(fp[0]), int(fp[1]))


func update_placement(cell: Vector2i, valid: bool) -> void:
	var def_fp := _placement_footprint
	var origin: Vector2i = world.nav.footprint_origin(cell, def_fp)
	_placement_origin = origin
	_placement_valid = valid
	_ghost.position = _footprint_center(origin, def_fp) + Vector3(0, 0.2, 0)
	_ghost.material_override.albedo_color = Color(0.4, 1.0, 0.6, 0.4) if valid else Color(1.0, 0.3, 0.25, 0.45)
	var mm: MultiMesh = _placement_preview.multimesh
	var k := 0
	for dz in def_fp.y:
		for dx in def_fp.x:
			var c := Vector2i(origin.x + dx, origin.y + dz)
			if not world.nav.in_bounds(c):
				continue
			var p: Vector3 = world.nav.cell_to_world(c)
			var basis := Basis.IDENTITY.scaled(Vector3(1.0, 0.2, 1.0))
			var color := Color(0.35, 0.95, 1.0, 0.28) if valid else Color(1.0, 0.3, 0.25, 0.36)
			mm.set_instance_transform(k, Transform3D(basis, p + Vector3(0, 0.12, 0)))
			mm.set_instance_color(k, color)
			k += 1
	mm.visible_instance_count = k
	_placement_preview.visible = true


func hide_placement() -> void:
	_ghost.visible = false
	_placement_preview.visible = false


func _footprint_center(origin: Vector2i, fp: Vector2i) -> Vector3:
	var x := (float(origin.x) + float(fp.x) * 0.5) * NavGrid.CELL
	var z := (float(origin.y) + float(fp.y) * 0.5) * NavGrid.CELL
	return Vector3(x, world.nav.height_at(x, z), z)


# ---------------------------------------------------------------------------
# HOVER / ORDER MARKS
# ---------------------------------------------------------------------------
func show_hover(pos: Vector3, valid: bool) -> void:
	_hover_ring.visible = true
	_hover_ring.position = Vector3(pos.x, world.nav.height_at(pos.x, pos.z) + 0.08, pos.z)
	_hover_ring.material_override.albedo_color = Color(0.4, 0.95, 1.0, 0.55) if valid else Color(1.0, 0.4, 0.3, 0.55)


func hide_hover() -> void:
	_hover_ring.visible = false


func show_target_marker(pos: Vector3) -> void:
	_target_marker.visible = true
	_target_marker.position = Vector3(pos.x, world.nav.height_at(pos.x, pos.z) + 0.1, pos.z)
	_target_marker.material_override.albedo_color = Color(1.0, 0.35, 0.3, 0.8)


func hide_target_marker() -> void:
	_target_marker.visible = false


func flash_order_marker(pos: Vector3, color: Color) -> void:
	var ring := _make_ring_instance(color, 1.6, 0.16)
	add_child(ring)
	ring.position = Vector3(pos.x, world.nav.height_at(pos.x, pos.z) + 0.12, pos.z)
	ring.scale = Vector3(0.4, 1.0, 0.4)
	_add_fx_script(ring, {"life": 0.55, "grow": 2.4, "fade": true})


func show_attack_line(from: Vector3, to: Vector3) -> void:
	var im := ImmediateMesh.new()
	im.surface_begin(Mesh.PRIMITIVE_LINES)
	im.surface_set_color(Color(1.0, 0.4, 0.3, 0.8))
	im.surface_add_vertex(from + Vector3(0, 0.1, 0))
	im.surface_add_vertex(to + Vector3(0, 0.1, 0))
	im.surface_end()
	_attack_line.mesh = im
	_attack_line.visible = true


func hide_attack_line() -> void:
	_attack_line.visible = false


func set_view_player(index: int) -> void:
	view_player = index


func world_bounds() -> Vector2:
	var extent := float(world.nav.size) * NavGrid.CELL
	return Vector2(extent, extent)
