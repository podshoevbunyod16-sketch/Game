extends Node
## Renders the real game in a headed (xvfb) Godot instance, drives it through
## a scripted match and saves PNG screenshots. Used by CI to prove the 3D view
## and the interface actually draw, and to produce preview images.
##
##   xvfb-run godot --path . --rendering-driver opengl3 -- --test=capture

const NavGrid := preload("res://game/core/nav_grid.gd")

var shell
var failed := 0
var out_dir := "res://screenshots"


func run() -> void:
	print("=== capture test ===")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
	# The shell builds the menu lazily; drive the same entry point a player hits.
	shell.show_menu(false)
	await _wait(1.0)
	await _shot("01_menu")
	# 2. Enter a skirmish through normal shell flow.
	shell.start_match({"faction": "usa", "opponent": "china", "map": "dunes", "difficulty": "normal", "starting_credits": 8000})
	await _wait(1.2)
	await _shot("02_match_start")
	var session = shell._match as Node
	if session == null:
		_fail("match did not start")
		return
	# 3. Zoom out to show the base and terrain.
	session.camera_rig.zoom_target = 78.0
	session.camera_rig.yaw_target = 28.0
	await _wait(1.0)
	await _shot("03_base_overview")
	# 4. Select the dozer and open the construction deck.
	var dozer = session._pick_builder()
	if dozer != null:
		session._select_units([int(dozer["handle"])], false)
		session.camera_rig.focus(dozer["pos"])
		session.camera_rig.zoom_target = 42.0
		await _wait(0.8)
		await _shot("04_dozer_selected")
		# 5. Open placement of a power plant and hover a spot.
		session._on_request_build("power_plant")
		await _wait(0.4)
		# Aim at a cell that is legal *and* on screen: probe candidate cells
		# around the base, project each to screen space, and keep the best one.
		var screen := _legal_screen_cell(session, "power_plant")
		print("capture: placement screen ", screen)
		session._on_place_move(screen)
		await _wait(0.4)
		await _shot("05_placement_preview")
		session._on_place_confirm(screen)
		await _wait(0.8)
		print("capture: placement confirmed at ", screen)
		var placed := false
		for b in session.world.buildings.values():
			if int(b["owner"]) == 0 and b["id"] == "power_plant":
				placed = true
		_check(placed, "power plant placed via UI flow")
		await _shot("06_construction")
	# 7. Fast-forward the economy and military so the base is populated.
	_force_build(session, "barracks")
	_force_build(session, "war_factory")
	_force_build(session, "supply_center")
	await _wait(0.4)
	# Complete all player 0 structures instantly for the screenshot.
	for b in session.world.buildings.values():
		if int(b["owner"]) == 0 and not b["complete"]:
			b["built"] = 100.0
			b["complete"] = true
	session.world._recompute_power()
	# Queue some units.
	var factory = null
	var barracks = null
	for b in session.world.buildings.values():
		if int(b["owner"]) != 0:
			continue
		if b["id"] == "war_factory":
			factory = b
		elif b["id"] == "barracks":
			barracks = b
	if factory != null:
		session.world.queue_unit(int(factory["handle"]), "crusader_usa")
		session.world.queue_unit(int(factory["handle"]), "humvee_usa")
	if barracks != null:
		session.world.queue_unit(int(barracks["handle"]), "rifleman_usa")
	if factory != null:
		session._select_building(int(factory["handle"]))
	await _wait(1.2)
	await _shot("07_production_queue")
	# 8. Let the AI develop, then look at the battlefield.
	for i in 30:
		session.world.tick(0.5)
	session.world.events.clear()
	var army: Array = []
	for u in session.world.units.values():
		if int(u["owner"]) == 0 and not u["builder"] and int(u["harvest_capacity"]) == 0:
			army.append(int(u["handle"]))
	if not army.is_empty():
		session._select_units(army, false)
		session.camera_rig.focus(session.world.units[army[0]]["pos"])
		session.camera_rig.zoom_target = 60.0
	await _wait(0.8)
	print("capture: hud deck children=", _count_children(session.hud._orders_row),
		" orders_row size=", session.hud._orders_row.size,
		" context_box=", _count_children(session.hud._context_box),
		" deck=", session.hud._orders_row.is_visible_in_tree())
	print("capture: screen=", session.hud._screen_size, " deck_h=", session.hud._deck_height,
		" hud_size=", session.hud.size, " root=", session.hud._root.size,
		" vp=", session.get_viewport().get_visible_rect().size)
	print("capture: deck min=", session.hud._deck.get_combined_minimum_size(), " size=", session.hud._deck.size, " pos=", session.hud._deck.position)
	for i in session.hud._deck_hbox.get_child_count():
		var col: Node = session.hud._deck_hbox.get_child(i)
		print("capture: col ", i, " ", col.get_class(), " min=", col.get_combined_minimum_size(), " size=", col.size)
	var first: Node = session.hud._orders_row.get_child(0) if session.hud._orders_row.get_child_count() > 0 else null
	if first != null:
		print("capture: first btn size=", first.size, " min=", first.custom_minimum_size,
			" vis=", first.visible, " pos=", first.global_position)
	await _shot("08_army_selected")
	# 9. Firefight: spawn an enemy attack next to our army.
	if not army.is_empty():
		var anchor: Vector3 = session.world.units[army[0]]["pos"]
		for i in 3:
			session.world._spawn_unit(1, "battlemaster_china", anchor + Vector3(14.0 + float(i) * 3.0, 0, 10.0))
		session.world.issue_move(army, anchor + Vector3(12, 0, 8), true)
		for i in 24:
			session.world.tick(0.25)
		session.world.events.clear()
		session.view.handle_events([{"type": "weapon_fired", "class": "cannon", "pos": anchor + Vector3(4, 2, 2), "fx": "shell"}, {"type": "impact", "pos": anchor + Vector3(12, 1, 8), "class": "cannon", "fx": "shell"}])
		await _wait(0.6)
		await _shot("09_combat")
	# 10. Portrait / phone layout.
	get_window().size = Vector2i(720, 1280)
	await _wait(1.0)
	session.hud._on_resize()
	await _wait(0.6)
	print("capture: PORTRAIT screen=", session.hud._screen_size, " deck_h=", session.hud._deck_height,
		" deck min=", session.hud._deck.get_combined_minimum_size(), " deck size=", session.hud._deck.size,
		" pos=", session.hud._deck.position, " hbox=", session.hud._deck_hbox.size,
		" orders min=", session.hud._orders_row.get_combined_minimum_size(),
		" scroll size=", session.hud._orders_scroll.size, " scroll pos=", session.hud._orders_scroll.global_position)
	await _shot("10_phone_portrait")
	get_window().size = Vector2i(1600, 720)
	await _wait(0.6)
	await _shot("11_phone_landscape_wide")
	print("=== capture result: %d failures ===" % failed)
	await _wait(0.2)


func _legal_screen_cell(session, bid: String) -> Vector2:
	# Same path the player takes: a screen point becomes a cell. Sample screen
	# points around the projection of the base and keep one whose *round trip*
	# resolves to a buildable cell (projection error near tall ground is real).
	var base: Vector3 = session.world.buildings[session.world.players[0]["command_center"]]["pos"]
	var cam: Camera3D = session.camera_rig.camera
	var rect := get_viewport().get_visible_rect()
	var anchor: Vector2 = cam.unproject_position(base)
	var best := Vector2(-1, -1)
	var best_d := 1e20
	var found := 0
	for gy in range(-9, 10):
		for gx in range(-12, 13):
			var sp := anchor + Vector2(float(gx) * 22.0, float(gy) * 22.0)
			if not rect.has_point(sp):
				continue
			var g = session.camera_rig.screen_to_ground(sp)
			if g == null:
				continue
			var cell: Vector2i = session.world.nav.world_to_cell(g)
			if not bool(session.world.can_place_building(0, bid, cell)["ok"]):
				continue
			found += 1
			var d := sp.distance_to(anchor)
			if d < best_d:
				best_d = d
				best = sp
	print("capture: legal placement candidates=", found, " anchor=", anchor)
	return best


func _count_children(n: Node) -> int:
	return n.get_child_count() if n != null else -1


func _force_build(session, bid: String) -> void:
	var builder = session._pick_builder()
	if builder == null:
		return
	var cell: Vector2i = session.world._ai_find_build_cell(0, bid)
	if cell.x < 0:
		return
	session.world.place_building(0, int(builder["handle"]), bid, cell)


func _check(cond: bool, label: String) -> void:
	if cond:
		print("PASS " + label)
	else:
		_fail(label)


func _fail(label: String) -> void:
	failed += 1
	print("FAIL " + label)


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img == null:
		_fail("no viewport image for " + name)
		return
	var path := "%s/%s.png" % [out_dir, name]
	img.save_png(path)
	print("saved " + path + " (%dx%d)" % [img.get_width(), img.get_height()])
	_check(img.get_width() > 64 and img.get_height() > 64, "screenshot " + name + " has content")
