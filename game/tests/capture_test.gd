extends Node
## Renders the real game in a headed (xvfb) Godot instance, drives it through
## a scripted match and saves PNG screenshots. Used by CI to prove the 3D view
## and the interface actually draw, and to produce preview images.
##
##   xvfb-run godot --path . --rendering-driver opengl3 -- --test=capture

var shell
var failed := 0
var out_dir := "res://screenshots"


func run() -> void:
	print("=== capture test ===")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
	await _wait(0.8)
	# 1. Main menu
	await _shot("01_menu")
	# 2. Enter a skirmish through normal shell flow.
	shell.start_match({"faction": "usa", "opponent": "china", "map": "dunes", "difficulty": "normal", "starting_credits": 8000})
	await _wait(1.2)
	await _shot("02_match_start")
	var match := shell._match
	if match == null:
		_fail("match did not start")
		return
	# 3. Zoom out to show the base and terrain.
	match.camera_rig.zoom_target = 78.0
	match.camera_rig.yaw_target = 28.0
	await _wait(1.0)
	await _shot("03_base_overview")
	# 4. Select the dozer and open the construction deck.
	var dozer = match._pick_builder()
	if dozer != null:
		match._select_units([int(dozer["handle"])], false)
		match.camera_rig.focus(dozer["pos"])
		match.camera_rig.zoom_target = 42.0
		await _wait(0.8)
		await _shot("04_dozer_selected")
		# 5. Open placement of a power plant and hover a spot.
		match._on_request_build("power_plant")
		await _wait(0.4)
		var screen := get_viewport().get_visible_rect().size * 0.5 + Vector2(80, -40)
		match._on_place_move(screen)
		await _wait(0.4)
		await _shot("05_placement_preview")
		match._on_place_confirm(screen)
		await _wait(0.8)
		var placed := false
		for b in match.world.buildings.values():
			if int(b["owner"]) == 0 and b["id"] == "power_plant":
				placed = true
		_check(placed, "power plant placed via UI flow")
		await _shot("06_construction")
	# 7. Fast-forward the economy and military so the base is populated.
	_force_build(match, "barracks")
	_force_build(match, "war_factory")
	_force_build(match, "supply_center")
	await _wait(0.4)
	# Complete all player 0 structures instantly for the screenshot.
	for b in match.world.buildings.values():
		if int(b["owner"]) == 0 and not b["complete"]:
			b["built"] = 100.0
			b["complete"] = true
	match.world._recompute_power()
	# Queue some units.
	var factory = null
	var barracks = null
	for b in match.world.buildings.values():
		if int(b["owner"]) != 0:
			continue
		if b["id"] == "war_factory":
			factory = b
		elif b["id"] == "barracks":
			barracks = b
	if factory != null:
		match.world.queue_unit(int(factory["handle"]), "crusader_usa")
		match.world.queue_unit(int(factory["handle"]), "humvee_usa")
	if barracks != null:
		match.world.queue_unit(int(barracks["handle"]), "rifleman_usa")
		match._select_building(int(factory["handle"]))
	await _wait(1.2)
	await _shot("07_production_queue")
	# 8. Let the AI develop, then look at the battlefield.
	for i in 30:
		match.world.tick(0.5)
	match.world.events.clear()
	var army: Array = []
	for u in match.world.units.values():
		if int(u["owner"]) == 0 and not u["builder"] and int(u["harvest_capacity"]) == 0:
			army.append(int(u["handle"]))
	if not army.is_empty():
		match._select_units(army, false)
		match.camera_rig.focus(match.world.units[army[0]]["pos"])
		match.camera_rig.zoom_target = 60.0
	await _wait(0.8)
	await _shot("08_army_selected")
	# 9. Firefight: spawn an enemy attack next to our army.
	if not army.is_empty():
		var anchor: Vector3 = match.world.units[army[0]]["pos"]
		for i in 3:
			match.world._spawn_unit(1, "battlemaster_china", anchor + Vector3(14.0 + float(i) * 3.0, 0, 10.0))
		match.world.issue_move(army, anchor + Vector3(12, 0, 8), true)
		for i in 24:
			match.world.tick(0.25)
		match.world.events.clear()
		match.view.handle_events([{"type": "weapon_fired", "class": "cannon", "pos": anchor + Vector3(4, 2, 2), "fx": "shell"}, {"type": "impact", "pos": anchor + Vector3(12, 1, 8), "class": "cannon", "fx": "shell"}])
		await _wait(0.6)
		await _shot("09_combat")
	# 10. Portrait / phone layout.
	get_window().size = Vector2i(720, 1280)
	await _wait(1.0)
	match.hud._on_resize()
	await _shot("10_phone_portrait")
	get_window().size = Vector2i(1600, 720)
	await _wait(0.6)
	await _shot("11_phone_landscape_wide")
	print("=== capture result: %d failures ===" % failed)
	await _wait(0.2)


func _force_build(match, bid: String) -> void:
	var builder = match._pick_builder()
	if builder == null:
		return
	var cell: Vector2i = match.world._ai_find_build_cell(0, bid)
	if cell.x < 0:
		return
	match.world.place_building(0, int(builder["handle"]), bid, cell)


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
