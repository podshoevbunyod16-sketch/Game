extends Node
## Headless simulation smoke test. Exercises the full loop *without* any
## rendering: terrain, economy, construction, production, combat, AI, fog,
## victory. Run in CI with:
##     godot --headless --path . -- --test=smoke
## Exits non-zero when an assertion fails, so the GitHub workflow fails.

const World := preload("res://game/core/world.gd")
const GameData := preload("res://game/core/game_data.gd")
const TerrainGen := preload("res://game/core/terrain_gen.gd")
const Rng := preload("res://game/core/rng.gd")
const MeshLib := preload("res://game/view/mesh_lib.gd")

var failed := 0
var passed := 0
var log_lines: Array[String] = []


func check(cond: bool, label: String) -> bool:
	if cond:
		passed += 1
		log_lines.append("  PASS  " + label)
	else:
		failed += 1
		log_lines.append("  FAIL  " + label)
	print(("PASS " if cond else "FAIL ") + label)
	return cond


func info(text: String) -> void:
	log_lines.append("  ....  " + text)
	print(".... " + text)


func run() -> void:
	print("=== OPERATION SANDSTORM — headless simulation smoke test ===")
	_test_terrain()
	_test_mesh_colours()
	_test_pathfinding()
	_test_economy_and_construction()
	_test_fog()
	_test_production_and_combat()
	_test_orders_and_formations()
	_test_ai_economy()
	_test_air_units()
	_test_defeat_and_victory()
	_test_long_match_stability()
	print("=== RESULT: %d passed, %d failed ===" % [passed, failed])
	if failed > 0:
		print("FAILURES:")
		for line in log_lines:
			if line.contains("FAIL"):
				print(line)
	await get_tree().process_frame


func _mk_world(players: int = 2, factions: Array = ["usa", "china"], difficulty: String = "normal", credits: int = 8000) -> World:
	var w := World.new()
	w.setup("dunes", 424242, difficulty, players, [0], factions, credits)
	return w


func _count_owned(w: World, kind: String, owner: int) -> int:
	var n := 0
	var coll: Dictionary = w.buildings if kind == "buildings" else w.units
	for v in coll.values():
		if int(v["owner"]) == owner:
			n += 1
	return n


func _tick_seconds(w: World, seconds: float, dt: float = 0.1) -> void:
	var steps := int(ceil(seconds / dt))
	for i in steps:
		w.tick(dt)


func _test_terrain() -> void:
	print("-- terrain --")
	var t := TerrainGen.new()
	t.generate("dunes", 9031)
	check(t.nav.size == 72, "map size 72")
	var walkable := 0
	for v in t.nav.walkable:
		walkable += v
	var ratio := float(walkable) / float(t.nav.size * t.nav.size)
	check(ratio > 0.45 and ratio < 0.95, "walkable ratio sane (%.2f)" % ratio)
	check(t.supplies.size() >= 8, "supply fields placed (%d)" % t.supplies.size())
	check(t.starts.size() == 4, "four starting positions")
	# Every start plaza must accept a command center footprint.
	for s in t.starts:
		var ok := true
		for dz in range(-2, 2):
			for dx in range(-2, 2):
				var c := Vector2i(s.x + dx, s.y + dz)
				if not t.nav.is_walkable(c):
					ok = false
		check(ok, "start %s is buildable" % str(s))
	# Determinism: same seed, same heights.
	# Sampled values, printed so the RNG itself can be checked against python.
	info("rng sample: %d %d %d" % [Rng.new(9031).rand_int(0, 99), Rng.new(9031).rand_int(0, 99), Rng.new(9031).rand_float(0.0, 1.0)])
	var t2 := TerrainGen.new()
	t2.generate("dunes", 9031)
	var same := true
	var first_diff := -1
	for i in t.nav.heights.size():
		if absf(t.nav.heights[i] - t2.nav.heights[i]) > 0.0001:
			same = false
			first_diff = i
			break
	if first_diff >= 0:
		info("first height mismatch at cell %d: %.4f vs %.4f" % [first_diff, t.nav.heights[first_diff], t2.nav.heights[first_diff]])
	check(same, "terrain generation is deterministic")
	var twins := true
	for i in t.supplies.size():
		if t.supplies[i]["cell"] != t2.supplies[i]["cell"]:
			twins = false
	check(twins, "supply layout is deterministic")
	# All three maps generate.
	for mid in ["dunes", "highway", "canyon"]:
		var tm := TerrainGen.new()
		tm.generate(mid, 51)
		check(tm.nav.size >= 72, "map %s generates (size %d)" % [mid, tm.nav.size])


func _test_mesh_colours() -> void:
	print("-- meshes --")
	# Procedural meshes must carry authored vertex colours: the 3D view renders
	# with vertex_color_use_as_albedo, so a mesh without ARRAY_COLOR renders as
	# a flat white silhouette.
	for bid in ["command_center", "barracks", "power_plant", "war_factory"]:
		var mesh: ArrayMesh = MeshLib.building_mesh(bid, "usa")
		check(mesh.get_surface_count() > 0, "%s mesh has surfaces" % bid)
		var colours := 0
		var distinct := {}
		for si in mesh.get_surface_count():
			var arrays: Array = mesh.surface_get_arrays(si)
			var carr = arrays[Mesh.ARRAY_COLOR]
			if carr != null:
				colours += carr.size()
				for c in carr:
					distinct[c.to_html(false)] = true
		check(colours > 0, "%s mesh carries vertex colours (%d)" % [bid, colours])
		check(distinct.size() >= 3, "%s mesh uses %d distinct colours" % [bid, distinct.size()])
		# Reject an all-white build, which is what a lost colour channel looks like.
		check(not (distinct.size() == 1 and distinct.has(Color(1, 1, 1).to_html(false))), "%s mesh is not flat white" % bid)
	for uid in ["rifleman_usa", "crusader_usa", "humvee_usa"]:
		var umesh: ArrayMesh = MeshLib.unit_mesh(uid, "usa")
		var ucol := 0
		var udistinct := {}
		for si in umesh.get_surface_count():
			var uarrays: Array = umesh.surface_get_arrays(si)
			var ucarr = uarrays[Mesh.ARRAY_COLOR]
			if ucarr != null:
				ucol += ucarr.size()
				for c in ucarr:
					udistinct[c.to_html(false)] = true
		check(ucol > 0 and udistinct.size() >= 2, "%s unit mesh has %d colours" % [uid, udistinct.size()])


func _test_pathfinding() -> void:
	print("-- pathfinding --")
	var t := TerrainGen.new()
	t.generate("dunes", 77)
	var sb := t.nav.find_path(t.nav.cell_to_world(t.starts[0]), t.nav.cell_to_world(t.starts[3]))
	info("diag start p0->p3 waypoints: %d" % sb.size())
	var from: Vector3 = t.nav.cell_to_world(t.starts[0])
	var to: Vector3 = t.nav.cell_to_world(t.starts[1])
	var path := t.nav.find_path(from, to)
	info("path waypoints: %d" % path.size())
	if path.size() <= 1:
		info("  from cell %s walkable=%s | to cell %s walkable=%s" % [str(t.nav.world_to_cell(from)), str(t.nav.is_walkable(t.nav.world_to_cell(from))), str(t.nav.world_to_cell(to)), str(t.nav.is_walkable(t.nav.world_to_cell(to)))])
		info("  direct line clear: %s" % str(t.nav._line_clear(t.nav.world_to_cell(from), t.nav.world_to_cell(to))))
	check(path.size() >= 1, "path across the map found (%d waypoints)" % path.size())
	if path.size() >= 1:
		check(path[path.size() - 1].distance_to(to) < 8.0, "path ends near target")
	# A path into a blocked cell must fall back to the nearest walkable cell.
	var blocked_cell := Vector2i(3, 3)
	t.nav.blocked[t.nav.idx(blocked_cell)] = 1
	var p2 := t.nav.find_path(from, t.nav.cell_to_world(blocked_cell))
	check(p2.size() > 0, "path to blocked cell snaps to nearest walkable")
	# No path through a solid wall of blocked cells.
	for x in range(0, t.nav.size):
		t.nav.blocked[t.nav.idx(Vector2i(x, 36))] = 1
	var p3 := t.nav.find_path(from, to)
	check(p3.is_empty() or p3[p3.size() - 1].distance_to(to) > 30.0, "solid wall blocks the route")


func _test_economy_and_construction() -> void:
	print("-- economy + construction --")
	# Two seats, but the second one is an inert dummy: this suite tests the
	# player's own base flow, and a live opponent would kill units mid-assertion.
	var w := _mk_world(2, ["usa", "china"])
	w.players[1]["ai"] = false
	w.ai_controllers.clear()
	check(w.players.size() == 2, "two players")
	var p: Dictionary = w.players[0]
	check(int(p["credits"]) == 8000, "starting credits honoured")
	# Buildings: command centre exists, power is computed.
	var cc = w.buildings.get(p["command_center"], null)
	check(cc != null, "command center spawned")
	check(bool(cc["complete"]), "command center is complete at start")
	check(int(p["power_demand"]) >= 2, "power demand counted")
	# A dozer and a harvester are present.
	var dozers := []
	var harvesters := []
	for u in w.units.values():
		if int(u["owner"]) == 0:
			if u["builder"]:
				dozers.append(u)
			elif int(u["harvest_capacity"]) > 0:
				harvesters.append(u)
	check(not dozers.is_empty(), "builder (dozer) spawned")
	check(not harvesters.is_empty(), "harvester spawned")
	# Requirement messages must name what is actually missing: the old alert just
	# said "Requirement missing", which told the player nothing.
	var war_factory_req := w.build_requirement_text(0, "war_factory")
	check(war_factory_req.contains("Barracks"), "missing-requirement alert names the prerequisite (%s)" % war_factory_req)
	var cc_req := w.build_requirement_text(0, "command_center")
	check(cc_req.contains("command center"), "second-CC alert explains the limit (%s)" % cc_req)
	var wrong_faction := w.build_requirement_text(0, "barracks_china")
	check(wrong_faction != "" and not wrong_faction.contains("unknown"), "cross-faction build is explained (%s)" % wrong_faction)
	# Can't build without power; can build with it.
	check(w.can_produce_building(0, "power_plant"), "power plant unlocked")
	check(not w.can_produce_building(0, "war_factory"), "war factory locked until barracks")
	# Harvesting yields credits.
	var credits_before := float(p["credits"])
	var harv = harvesters[0]
	var hd := int(harv["handle"])
	w.issue_harvest([hd], Vector2i(-1, -1), 0)
	_tick_seconds(w, 72.0)
	check(w.units.has(hd), "harvester survived its first runs")
	_tick_seconds(w, 70.0)
	check(float(p["credits"]) > credits_before, "harvesting delivered supplies (+%d)" % int(float(p["credits"]) - credits_before))
	# Place a power plant, let the dozer construct it.
	var cell := _find_place_cell(w, 0, "power_plant")
	check(cell.x >= 0, "found a legal power plant site")
	if cell.x >= 0:
		var b := w.place_building(0, int(dozers[0]["handle"]), "power_plant", cell)
		check(not b.is_empty(), "power plant placed")
		_tick_seconds(w, 30.0)
		var built = w.buildings.get(b.get("handle", 0), null)
		check(built != null and bool(built["complete"]), "dozer completed construction")
		check(int(p["power_supply"]) >= 12, "power plant supplies power")
	# Invalid placement is refused.
	var invalid := w.can_place_building(0, "barracks", Vector2i(2, 2))
	check(not invalid["ok"], "placement outside terrain refused")
	# Barracks unlocks and can be built, then produce infantry.
	check(w.can_produce_building(0, "barracks"), "barracks unlocked after command center")
	var bcell := _find_place_cell(w, 0, "barracks")
	if bcell.x >= 0:
		var bar := w.place_building(0, int(dozers[0]["handle"]), "barracks", bcell)
		_tick_seconds(w, 40.0)
		var barracks = w.buildings.get(bar.get("handle", 0), null)
		check(barracks != null and bool(barracks["complete"]), "barracks completed")
		if barracks != null and barracks["complete"]:
			var opts := w.get_production_options(0, barracks["handle"])
			check(not opts.is_empty(), "barracks offers units (%d)" % opts.size())
			var units_before := w.player_unit_count(0)
			var queued := w.queue_unit(barracks["handle"], String(opts[0]["id"]))
			check(queued, "infantry queued")
			_tick_seconds(w, 12.0)
			check(w.player_unit_count(0) > units_before, "infantry produced")


func _find_place_cell(w: World, owner: int, bid: String) -> Vector2i:
	var base: Vector3 = w.buildings[w.players[owner]["command_center"]]["pos"]
	var bc: Vector2i = w.nav.world_to_cell(base)
	for ring in range(2, 14):
		for dy in range(-ring, ring + 1):
			for dx in range(-ring, ring + 1):
				if absi(dx) != ring and absi(dy) != ring:
					continue
				var c := Vector2i(bc.x + dx, bc.y + dy)
				var res := w.can_place_building(owner, bid, c)
				if res["ok"]:
					return c
	return Vector2i(-1, -1)


func _test_fog() -> void:
	print("-- fog of war --")
	var w := _mk_world(2, ["usa", "china"])
	var n: int = w.fog_grid
	var vis: PackedByteArray = w.get_fog_visible(0)
	var hidden := 0
	var visible := 0
	for i in vis.size():
		if vis[i] == 2:
			visible += 1
		elif vis[i] == 0:
			hidden += 1
	check(visible > 0, "fog: player sees its own base (%d/%d cells)" % [visible, vis.size()])
	check(hidden > 0, "fog: unexplored area is hidden (%d cells)" % hidden)
	# The command centre must be visible; the far corner must not be.
	var cc: Dictionary = w.buildings[w.players[0]["command_center"]]
	check(w.fog_state(0, cc["pos"]) == 2, "fog: own command centre is visible")
	var far: Vector3 = w.nav.cell_to_world(w.nav.world_to_cell(w.buildings[w.players[1]["command_center"]]["pos"]))
	check(w.fog_state(0, far) != 2, "fog: enemy base is not visible")
	# Enemy units are hidden until something of ours looks at them.
	var enemy: Dictionary = {}
	for u in w.units.values():
		if int(u["owner"]) == 1:
			enemy = u
			break
	if not enemy.is_empty():
		check(not w.is_visible_to(0, enemy["pos"]), "fog: enemy units stay hidden")
	# Vision follows units: move a scout close and the cell becomes visible.
	w.units[enemy["handle"]]["pos"] = cc["pos"] + Vector3(30, 0, 0)
	var near: Vector3 = cc["pos"] + Vector3(26, 0, 0)
	for i in 3:
		w.fog_refresh(0)
	check(w.is_visible_to(0, near), "fog: vision reveals nearby enemy positions")
	# Vision radius scales with sight: move one of OUR units out and its own
	# sight radius must light up the ground around it.
	var mine: Dictionary = {}
	for u in w.units.values():
		if int(u["owner"]) == 0 and not u["builder"]:
			mine = u
			break
	if not mine.is_empty():
		var far_cell: Vector3 = cc["pos"] + Vector3(110, 0, 0)
		w.units[mine["handle"]]["pos"] = far_cell
		w.units[mine["handle"]]["sight"] = 40.0
		for i in 3:
			w.fog_refresh(0)
		check(w.fog_state(0, far_cell) == 2, "fog: our own scout reveals its surroundings")
		check(w.fog_state(0, far_cell + Vector3(70, 0, 0)) != 2, "fog: vision has a limited radius")


func _test_production_and_combat() -> void:
	print("-- production + combat --")
	var w := _mk_world(2, ["usa", "usa"], "easy", 12000)
	# Give both sides a war factory and spawn tanks directly at the midpoint.
	var a_pos: Vector3 = w.buildings[w.players[0]["command_center"]]["pos"]
	var b_pos: Vector3 = w.buildings[w.players[1]["command_center"]]["pos"]
	var mid: Vector3 = (a_pos + b_pos) * 0.5
	mid = w.nav.nearest_walkable(mid)
	var tank_a := w._spawn_unit(0, "crusader_usa", mid + Vector3(6, 0, 0))
	var tank_b := w._spawn_unit(1, "crusader_usa", mid - Vector3(6, 0, 0))
	check(not tank_a.is_empty() and not tank_b.is_empty(), "tanks spawn")
	var hp_a := float(tank_a["hp"])
	w.issue_attack([int(tank_a["handle"])], int(tank_b["handle"]), "unit")
	_tick_seconds(w, 14.0)
	check(float(w.units.get(tank_a["handle"], {}).get("hp", 0.0)) < hp_a, "tank takes damage in combat")
	check(float(tank_b["hp"]) < float(tank_b["max_hp"]) or not w.units.has(tank_b["handle"]), "enemy tank damaged or destroyed")
	# Weapon class matrix behaves (rockets hurt tanks, not infantry as much).
	check(GameData.damage_multiplier("rocket", "vehicle") > GameData.damage_multiplier("small_arms", "vehicle"), "rockets beat rifles vs armour")
	check(GameData.damage_multiplier("small_arms", "infantry") > GameData.damage_multiplier("cannon", "infantry"), "rifles beat cannons vs infantry")
	check(GameData.damage_multiplier("aa", "air") > 1.0, "AA hits air")
	check(GameData.damage_multiplier("rocket", "air") <= 0.0, "rockets cannot hit air")
	# Turrets fight back automatically.
	var base_cell := _find_place_cell(w, 0, "guard_tower_usa")
	if base_cell.x >= 0:
		var tower := w._create_building(0, "guard_tower_usa", base_cell, true)
		check(not tower.is_empty(), "guard tower placed instantly for test")
		var intruder := w._spawn_unit(1, "rebel_gla" if false else "dragon_china", tower["pos"] + Vector3(10, 0, 0))
		var intruder_hp := float(intruder["hp"])
		_tick_seconds(w, 6.0)
		var after = w.units.get(intruder["handle"], null)
		var damaged := after == null or float(after["hp"]) < intruder_hp
		check(damaged, "autonomous turret engaged an intruder")


func _test_orders_and_formations() -> void:
	print("-- orders + formations --")
	var w := _mk_world(2, ["usa", "china"])
	w.players[1]["ai"] = false
	w.ai_controllers.clear()
	var army: Array = []
	for u in w.units.values():
		if int(u["owner"]) == 0 and not u["builder"] and int(u["harvest_capacity"]) == 0:
			army.append(int(u["handle"]))
	check(army.size() >= 2, "army available for orders (%d)" % army.size())
	if army.size() < 2:
		return
	var unit: Dictionary = w.units[army[0]]
	var start: Vector3 = unit["pos"]

	# MOVE
	w.issue_move(army, start + Vector3(30, 0, 0))
	check(int(unit["order"]) == 1, "move order accepted")  # ORD_MOVE
	_tick_seconds(w, 3.0)
	check(unit["pos"].distance_to(start) > 1.0, "move order moves the unit")

	# Formation slots must be distinct and near the destination.
	var dest: Vector3 = w.nav.nearest_walkable(start + Vector3(0, 0, 26))
	for form in ["wedge", "line", "box"]:
		w.set_formation(form)
		var slots: Array = w._formation_slots(dest, 6, form)
		check(slots.size() == 6, "%s formation gives 6 slots" % form)
		var uniq := {}
		for sl in slots:
			uniq["%.2f_%.2f" % [sl.x, sl.z]] = true
			check(sl.distance_to(dest) < 22.0, "%s slot is near the destination" % form)
		check(uniq.size() == 6, "%s formation slots are distinct" % form)
	w.set_formation("wedge")

	# GUARD holds position.
	w.issue_guard(army)
	_tick_seconds(w, 1.0)
	check(int(unit["order"]) == 6, "guard order accepted")  # ORD_GUARD

	# PATROL oscillates between the post and the patrol point.
	var post: Vector3 = unit["pos"]
	var patrol_pt: Vector3 = w.nav.nearest_walkable(post + Vector3(16, 0, 0))
	w.issue_patrol(army, patrol_pt)
	check(int(unit["order"]) == 7, "patrol order accepted")  # ORD_PATROL
	check(unit["patrol_target"].distance_to(patrol_pt) < 1.0, "patrol target stored")
	var moved_out := false
	for i in 40:
		_tick_seconds(w, 0.5, 0.1)
		if unit["pos"].distance_to(post) > 6.0:
			moved_out = true
			break
	check(moved_out, "patrol moves the unit out")

	# STOP clears everything.
	w.issue_stop(army)
	_tick_seconds(w, 0.5)
	check(int(unit["order"]) == 0, "stop clears orders")
	check(unit["target"] == 0, "stop clears the target")
	check((unit["path"] as PackedVector3Array).is_empty(), "stop clears the path")

	# ATTACK-MOVE keeps advancing while engaging.
	var enemy: Dictionary = {}
	for u in w.units.values():
		if int(u["owner"]) == 1:
			enemy = u
			break
	w.units[enemy["handle"]]["pos"] = unit["pos"] + Vector3(0, 0, 14)
	w.issue_move(army, unit["pos"] + Vector3(0, 0, 30), true)
	check(int(unit["order"]) == 3, "attack-move order accepted")  # ORD_ATTACK_MOVE
	var engaged := false
	for i in 30:
		_tick_seconds(w, 0.3, 0.1)
		if unit["target"] != 0 or float(unit["cooldown"]) > 0.0 or float(enemy["hp"]) < float(enemy["max_hp"]):
			engaged = true
			break
	check(engaged, "attack-move engages enemies on the way")


func _test_ai_economy() -> void:
	print("-- enemy AI --")
	var w := _mk_world(2, ["usa", "china"], "normal", 9000)
	var ai_before := 1
	_tick_seconds(w, 120.0, 0.1)
	var ai_buildings := w.player_buildings(1)
	var ai_units := w.player_units(1)
	check(ai_buildings.size() > ai_before, "AI built structures (%d)" % ai_buildings.size())
	check(ai_units.size() > 3, "AI produced units (%d)" % ai_units.size())
	var ai_harvesters := 0
	for u in ai_units:
		if int(u["harvest_capacity"]) > 0:
			ai_harvesters += 1
	check(ai_harvesters >= 1, "AI runs a harvester (%d)" % ai_harvesters)
	# AI should not be stuck at negative cash.
	check(float(w.players[1]["credits"]) >= 0.0, "AI credits non-negative")


func _test_air_units() -> void:
	print("-- air units --")
	var w := _mk_world(2, ["usa", "usa"], "normal", 12000)
	var mid: Vector3 = w.nav.cell_to_world(Vector2i(36, 36))
	var heli := w._spawn_unit(0, "comanche_usa", mid + Vector3(4, 0, 0))
	check(not heli.is_empty(), "helicopter spawns")
	check(bool(heli["air"]), "helicopter flagged as air")
	var aa := w._spawn_unit(1, "humvee_mg_usa", mid - Vector3(8, 0, 0))
	check(not aa.is_empty(), "AA vehicle spawns")
	var heli_hp := float(heli["hp"])
	_wait_for(w, 14.0, func() -> bool:
		var h = w.units.get(int(heli["handle"]), null)
		return h == null or float(h["hp"]) < heli_hp)
	var h2 = w.units.get(int(heli["handle"]), null)
	check(h2 == null or float(h2["hp"]) < heli_hp, "AA damages aircraft")


func _wait_for(w: World, max_seconds: float, predicate: Callable) -> bool:
	var elapsed := 0.0
	while elapsed < max_seconds:
		w.tick(0.1)
		elapsed += 0.1
		w.events.clear()
		if predicate.call():
			return true
	return false


func _test_defeat_and_victory() -> void:
	print("-- defeat / victory --")
	var w := _mk_world(2, ["gla", "usa"], "normal", 9000)
	check(int(w.state) == World.MatchState.PLAYING, "match starts in PLAYING")
	# Destroy the enemy command center: player 0 should win.
	var enemy_cc = w.buildings.get(w.players[1]["command_center"], null)
	check(enemy_cc != null, "enemy CC exists")
	w.destroy_building(int(enemy_cc["handle"]))
	w.tick(0.1)
	check(int(w.state) == World.MatchState.WON, "destroying enemy CC wins the match")
	check(int(w.winner) == 0, "winner recorded")
	check(not bool(w.players[1]["alive"]), "defeated player marked dead")
	# Player loss works too.
	var w2 := _mk_world(2, ["gla", "usa"], "normal", 9000)
	var my_cc = w2.buildings.get(w2.players[0]["command_center"], null)
	w2.destroy_building(int(my_cc["handle"]))
	w2.tick(0.1)
	check(int(w2.state) == World.MatchState.LOST, "losing your CC loses the match")


func _test_long_match_stability() -> void:
	print("-- stability --")
	var w := _mk_world(4, ["usa", "china", "gla", "usa"], "hard", 20000)
	var start := Time.get_ticks_msec()
	# Simulate six minutes of match time in 0.1s steps.
	_tick_seconds(w, 360.0, 0.1)
	var ms := Time.get_ticks_msec() - start
	info("simulated 360s in %d ms (%.2f ms/tick)" % [ms, float(ms) / 3600.0])
	if int(w.state) != World.MatchState.PLAYING:
		info("DBG match state=%d winner=%d" % [int(w.state), int(w.winner)])
		for pl in w.players:
			info("DBG P%d credits=%.0f buildings=%d units=%d alive=%s" % [int(pl["index"]), float(pl["credits"]), _count_owned(w, "buildings", int(pl["index"])), _count_owned(w, "units", int(pl["index"])), str(pl["alive"])])
	# The human seat is idle in a headless run, so it may legitimately be wiped
	# out; the AI-vs-AI simulation itself must keep running.
	check(int(w.state) == World.MatchState.PLAYING or int(w.state) == World.MatchState.LOST, "match reaches a valid state after 6 simulated minutes")
	var total_units := w.units.size()
	check(total_units < 4 * World.MAX_UNITS_PER_PLAYER, "unit cap respected (%d)" % total_units)
	check(ms < 90000, "simulation throughput is acceptable for mobile")
	# No NaNs or invalid positions.
	var bad := 0
	for u in w.units.values():
		var p: Vector3 = u["pos"]
		if is_nan(p.x) or is_nan(p.z) or absf(p.x) > 10000.0 or absf(p.z) > 10000.0:
			bad += 1
	check(bad == 0, "all unit positions valid")
	var ai_alive := 0
	for i in [1, 2, 3]:
		if w.players[i]["alive"]:
			ai_alive += 1
	info("AI players alive after 6 min: %d/3" % ai_alive)
	check(ai_alive >= 1, "at least one AI survived 6 minutes")
