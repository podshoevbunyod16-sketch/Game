extends Node
## Match controller. Owns the simulation, the 3D battle view, the adaptive HUD
## and the input router, and brokers every interaction between them.
## Created by shell.gd with a match configuration dictionary.

const World := preload("res://game/core/world.gd")
const BattleView := preload("res://game/view/battle_view.gd")
const Hud := preload("res://game/ui/hud.gd")
const Router := preload("res://game/input/input_router.gd")
const CameraRig := preload("res://game/view/rts_camera.gd")
const GameData := preload("res://game/core/game_data.gd")
const Theme2 := preload("res://game/ui/rts_theme.gd")
const MeshLib := preload("res://game/view/mesh_lib.gd")

signal exit_to_menu
signal restart_requested

var config: Dictionary = {}
var world
var view
var hud
var router
var camera_rig
var my_player := 0
var paused := false
var game_over := false
var game_speed := 1.0
var sim_time := 0.0

var _build_bid := ""
var _pending_rally := 0
var _pending_command := ""
var _selection: Array = []
var _selected_building := 0
var _last_event_index: int = -1
var _over_panel: CanvasLayer
var _hover_timer := 0.0
var _camera_focus_pos := Vector3.ZERO
var _victory_shown := false


func setup(cfg: Dictionary) -> void:
	config = cfg


func _ready() -> void:
	set_process(true)
	_setup_world()
	_setup_scene()
	_setup_hud()
	_setup_input()
	_apply_settings()
	world._push_event({"type": "match_start"})
	_select_initial_view()
	if config.get("auto_start", false):
		hud.flash_alert("Match started — tap your dozer, then BUILD", Theme2.GOLD)


func _setup_world() -> void:
	var total: int = int(config.get("players", 2))
	var human_players: Array = config.get("human_players", [0])
	var factions: Array = config.get("factions", ["usa", "china"])
	var starting: int = int(config.get("starting_credits", 6000))
	world = World.new()
	MeshLib.clear_cache()
	my_player = int(human_players[0]) if not human_players.is_empty() else 0
	var diff := String(config.get("difficulty", "normal"))
	var map_id := String(config.get("map", "dunes"))
	var seed_value := int(config.get("seed", int(Time.get_unix_time_from_system())))
	world.setup(map_id, seed_value, diff, total, human_players, factions, starting)
	world.unit_limit = int(config.get("unit_limit", World.MAX_UNITS_PER_PLAYER))


func _setup_scene() -> void:
	var battle_root := Node3D.new()
	battle_root.name = "Battlefield"
	add_child(battle_root)
	view = BattleView.new()
	view.setup(world, my_player)
	battle_root.add_child(view)
	camera_rig = CameraRig.new()
	camera_rig.name = "CameraRig"
	camera_rig.setup(battle_root, Vector2(float(world.nav.size) * 4.0, float(world.nav.size) * 4.0))
	camera_rig.set_nav(world.nav)
	battle_root.add_child(camera_rig)
	# Frame the human base.
	var cc = world.buildings.get(world.players[my_player]["command_center"], null)
	var start_pos: Vector3 = cc["pos"] if cc != null else world.terrain.nav.cell_to_world(world.players[my_player]["start_cell"])
	camera_rig.target = start_pos
	camera_rig.focus(start_pos)


func _setup_hud() -> void:
	var ui_layer := CanvasLayer.new()
	ui_layer.layer = 10
	add_child(ui_layer)
	hud = Hud.new()
	hud.setup(world, my_player, view)
	hud.set_camera_rig(camera_rig)
	ui_layer.add_child(hud)
	hud.request_build_place.connect(_on_request_build)
	hud.request_cancel_placement.connect(_cancel_placement)
	hud.request_queue.connect(_on_queue)
	hud.request_cancel_queue.connect(func(h: int, i: int) -> void:
		world.cancel_queue(h, i)
		hud.flash_alert("Production cancelled", Theme2.TEXT_DIM))
	hud.request_command.connect(_on_hud_command)
	hud.request_minimap.connect(_on_minimap_click)
	hud.request_menu.connect(_on_menu)
	hud.request_select_building.connect(_select_building)

	_over_panel = CanvasLayer.new()
	_over_panel.layer = 20
	add_child(_over_panel)


func _setup_input() -> void:
	router = Router.new()
	router.name = "InputRouter"
	add_child(router)
	router.setup(camera_rig, world, hud, view, my_player)
	router.pick_at = _pick_at
	router.tap_ground.connect(_on_tap_ground)
	router.tap_target_unit.connect(_on_tap_unit)
	router.tap_target_building.connect(_on_tap_building)
	router.box_select.connect(_on_box_select)
	router.double_tap_ground.connect(_on_double_tap)
	router.long_press_ground.connect(_on_long_press)
	router.context_command.connect(_on_context_command)
	router.drag_pan.connect(_on_drag_pan)
	router.pinch_zoom.connect(_on_pinch)
	router.placement_confirm.connect(_on_place_confirm)
	router.placement_move.connect(_on_place_move)
	router.placement_cancel.connect(_cancel_placement)
	router.select_army_requested.connect(func() -> void: _on_hud_command("select_army"))
	# Selection rectangle overlay.
	var draw_layer := CanvasLayer.new()
	draw_layer.layer = 9
	add_child(draw_layer)
	var box := DragBox.new()
	box.name = "DragBox"
	box.router = router
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	draw_layer.add_child(box)


func _apply_settings() -> void:
	view.apply_preset()
	if hud != null and Engine.has_singleton("GameState") == false:
		pass


# ===========================================================================
# PER-FRAME
# ===========================================================================
func _process(delta: float) -> void:
	if world == null:
		return
	if not paused and not game_over:
		sim_time += delta
		world.speed = game_speed
		world.tick(delta)
		_consume_events()
	_update_overlays(delta)


func _update_overlays(_delta: float) -> void:
	pass


## Full-screen overlay that paints the marquee selection rectangle.
class DragBox:
	extends Control
	var router

	func _process(_delta: float) -> void:
		queue_redraw()

	func _draw() -> void:
		if router == null:
			return
		var r: Rect2 = router.drag_rect()
		if r.size.x > 2.0 and r.size.y > 2.0:
			draw_rect(r, Color(0.35, 0.9, 1.0, 0.12), true)
			draw_rect(r, Color(0.35, 0.9, 1.0, 0.85), false, 1.5)


func _consume_events() -> void:
	var events: Array = world.events
	var start := _last_event_index
	if start < 0:
		start = 0
	var fresh: Array = []
	for i in range(start, events.size()):
		fresh.append(events[i])
	_last_event_index = events.size()
	if not fresh.is_empty():
		view.handle_events(fresh)
	for e in fresh:
		match String(e.get("type", "")):
			"alert":
				if int(e.get("owner", -1)) == my_player:
					hud.flash_alert(String(e.get("text", "")), Theme2.GOLD)
			"build_complete":
				if int(e.get("owner", -1)) == my_player:
					hud.flash_alert("%s online" % String(GameData.BUILDINGS.get(String(e.get("id", "")), {}).get("name", "Structure")), Theme2.FRIENDLY)
					hud.set_selected_building(int(e.get("handle", 0)))
					_selected_building = int(e.get("handle", 0))
					_selection.clear()
			"unit_ready":
				if int(e.get("owner", -1)) == my_player:
					pass
			"ai_attack":
				if int(e.get("player", -1)) != my_player:
					hud.flash_alert("ENEMY ASSAULT INBOUND", Theme2.HOSTILE)
					view.flash_order_marker(e.get("target", Vector3.ZERO), Color(1, 0.3, 0.25, 0.9))
			"building_died":
				if int(e.get("owner", -1)) == my_player:
					hud.flash_alert("STRUCTURE LOST", Theme2.HOSTILE)
					camera_rig.add_shake(0.7)
				if int(e.get("handle", 0)) == _selected_building:
					_select_none()
			"unit_died":
				if int(e.get("owner", -1)) == my_player:
					camera_rig.add_shake(0.18)
				if _selection.has(int(e.get("handle", 0))):
					_selection.erase(int(e.get("handle", 0)))
					_sync_selection()
			"match_over":
				_on_match_over(bool(e.get("victory", false)))
			"player_defeated":
				if int(e.get("player", -1)) != my_player:
					hud.flash_alert("ENEMY COMMANDER ELIMINATED", Theme2.FRIENDLY)
			"supply_delivered":
				if int(e.get("owner", -1)) == my_player:
					view.flash_order_marker(e.get("pos", Vector3.ZERO), Color(1, 0.85, 0.4, 0.5))
			"explosion_big":
				camera_rig.add_shake(0.55)


# ===========================================================================
# SELECTION
# ===========================================================================
func _sync_selection() -> void:
	hud.set_selected_units(_selection)
	hud.set_selected_building(_selected_building)
	view.set_selected(_selection)


func _select_none() -> void:
	_selection.clear()
	_selected_building = 0
	_sync_selection()


func _select_units(handles: Array, additive: bool) -> void:
	if not additive:
		_selection.clear()
	for h in handles:
		if not _selection.has(h):
			_selection.append(h)
	_selected_building = 0
	_sync_selection()


func _select_building(handle: int) -> void:
	var b = world.buildings.get(handle, null)
	if b == null:
		return
	_selected_building = handle
	_selection.clear()
	_sync_selection()


func _pick_at(screen: Vector2) -> Variant:
	# Pick against unit/building XZ positions plus a screen-radius test. No
	# physics bodies are needed, which keeps the game cheap on phones.
	if world == null or camera_rig == null or camera_rig.camera == null:
		return null
	var cam: Camera3D = camera_rig.camera
	var best = null
	var best_score := 1e20
	# Radius in screen pixels scaled by zoom so distant units stay tappable.
	var zoom_factor := clampf(camera_rig.zoom / 55.0, 0.7, 1.8)
	for b in world.buildings.values():
		var owner := int(b["owner"])
		if owner != my_player and not world.is_visible_to(my_player, b["pos"]):
			continue
		var p: Vector3 = b["pos"] + Vector3(0, 1.0, 0)
		if cam.is_position_behind(p):
			continue
		var sp := cam.unproject_position(p)
		var radius := (float(b["radius"]) * 26.0 + 16.0) * zoom_factor
		var d := sp.distance_to(screen)
		if d < radius:
			var score := d / radius + 0.6
			if score < best_score:
				best_score = score
				best = {"kind": "building", "handle": int(b["handle"])}
	for u in world.units.values():
		var owner2 := int(u["owner"])
		if owner2 != my_player and not world.is_visible_to(my_player, u["pos"]):
			continue
		var p2: Vector3 = u["pos"] + Vector3(0, 1.0, 0)
		if cam.is_position_behind(p2):
			continue
		var sp2 := cam.unproject_position(p2)
		var radius2 := (float(u["radius"]) * 22.0 + 22.0) * zoom_factor
		var d2 := sp2.distance_to(screen)
		if d2 < radius2:
			var score2 := d2 / radius2
			if score2 < best_score:
				best_score = score2
				best = {"kind": "unit", "handle": int(u["handle"])}
	return best


func _on_tap_unit(handle: int) -> void:
	var u = world.units.get(handle, null)
	if u == null:
		return
	if int(u["owner"]) == my_player:
		# Select this unit and every same-type unit near it (RTS standard).
		var handles := [handle]
		for other in world.units.values():
			if other["owner"] == my_player and other["id"] == u["id"] and other["handle"] != handle:
				if Vector2(other["pos"].x - u["pos"].x, other["pos"].z - u["pos"].z).length() < 14.0:
					handles.append(int(other["handle"]))
		_select_units(handles, Input.is_key_pressed(KEY_SHIFT))
	else:
		# Enemy tapped: if we have units, attack it.
		if not _selection.is_empty():
			world.issue_attack(_selection, handle, "unit")
			view.flash_order_marker(u["pos"], Color(1.0, 0.35, 0.3, 0.9))
			_after_order()
		else:
			hud.flash_alert("%s — HOSTILE" % String(u["name"]).to_upper(), Theme2.HOSTILE)


func _on_tap_building(handle: int) -> void:
	var b = world.buildings.get(handle, null)
	if b == null:
		return
	if int(b["owner"]) == my_player:
		if not _selection.is_empty() and b["complete"]:
			# Tapping an owned building with units selected = set rally point /
			# move-to-building (harmless and handy for production).
			world.set_rally(handle, _selection_center())
		_select_building(handle)
	else:
		if not _selection.is_empty():
			world.issue_attack(_selection, handle, "building")
			view.flash_order_marker(b["pos"], Color(1.0, 0.35, 0.3, 0.9))
			_after_order()
		else:
			hud.flash_alert("%s — HOSTILE" % String(b["name"]).to_upper(), Theme2.HOSTILE)


func _selection_center() -> Vector3:
	var sum := Vector3.ZERO
	var n := 0
	for h in _selection:
		var u = world.units.get(h, null)
		if u != null:
			sum += u["pos"]
			n += 1
	if n == 0:
		return camera_rig.target
	return sum / float(n)


func _on_box_select(rect: Rect2, additive: bool) -> void:
	if camera_rig == null or camera_rig.camera == null:
		return
	var cam: Camera3D = camera_rig.camera
	var hits: Array = []
	for u in world.units.values():
		if int(u["owner"]) != my_player:
			continue
		var p: Vector3 = u["pos"] + Vector3(0, 1.0, 0)
		if cam.is_position_behind(p):
			continue
		if rect.has_point(cam.unproject_position(p)):
			hits.append(int(u["handle"]))
	if not hits.is_empty():
		_select_units(hits, additive)
		hud.flash_alert("%d UNITS SELECTED" % hits.size(), Theme2.CYAN)
	else:
		_select_none()


func _on_double_tap(pos: Vector2) -> void:
	# Double-tap a spot: focus the camera there and select nearby units of the
	# same type as any single unit under the finger.
	var hit = _pick_at(pos)
	if hit != null and String(hit["kind"]) == "unit":
		_on_tap_unit(int(hit["handle"]))
	# Double tap ground moves the camera target smoothly through the rig.
	var g = camera_rig.screen_to_ground(pos)
	if g != null:
		camera_rig.focus(g)


func _on_long_press(pos: Vector2) -> void:
	# Long-press ground with an army selected = attack-move (a touch-friendly
	# way to issue an aggressive advance without a modifier key).
	if not _selection.is_empty():
		var g = camera_rig.screen_to_ground(pos)
		if g != null:
			world.issue_move(_selection, g, true)
			view.flash_order_marker(g, Color(1.0, 0.6, 0.3, 0.9))
			hud.flash_alert("ATTACK-MOVE", Theme2.GOLD)
			_after_order()


func _on_tap_ground(pos: Vector2, modifier: String) -> void:
	if router.placement_mode:
		return
	if _pending_rally != 0:
		var g0 = camera_rig.screen_to_ground(pos)
		if g0 != null:
			world.set_rally(_pending_rally, g0)
			hud.flash_alert("RALLY POINT SET", Theme2.CYAN)
		_pending_rally = 0
		return
	if _pending_command != "":
		_execute_context_command(_pending_command, pos)
		_pending_command = ""
		return
	if _selection.is_empty():
		# Tap ground with no selection: move the camera's focus marker.
		var g = camera_rig.screen_to_ground(pos)
		if g != null:
			view.show_hover(g, true)
		return
	var target = _pick_at(pos)
	if target != null:
		if String(target["kind"]) == "unit":
			_on_tap_unit(int(target["handle"]))
		else:
			_on_tap_building(int(target["handle"]))
		return
	var ground = camera_rig.screen_to_ground(pos)
	if ground == null:
		return
	# Immediate "smart" move: tapping ground moves the selected units there.
	world.issue_move(_selection, ground)
	view.flash_order_marker(ground, Color(0.35, 0.9, 1.0, 0.8))
	_after_order()


func _on_context_command(point: Vector2) -> void:
	# RMB: smart order. Attack enemy under the cursor, otherwise move.
	if point.x < 0.0:
		hud._toggle_menu()
		return
	var target = _pick_at(point)
	if target != null:
		if String(target["kind"]) == "unit":
			_on_tap_unit(int(target["handle"]))
		else:
			_on_tap_building(int(target["handle"]))
		return
	var ground = camera_rig.screen_to_ground(point)
	if ground == null:
		return
	if _selection.is_empty():
		# No selection: order harvesters home or just show a marker.
		view.flash_order_marker(ground, Color(0.35, 0.9, 1.0, 0.8))
		return
	# If the selection contains a builder and the point is on a damaged owned
	# building, repair it.
	for b in world.buildings.values():
		if int(b["owner"]) == my_player and float(b["hp"]) < float(b["max_hp"]) and b["complete"]:
			var gap := Vector2(b["pos"].x - ground.x, b["pos"].z - ground.z).length()
			if gap < float(b["radius"]) + 2.0:
				world.issue_repair(_selection, b["handle"])
				hud.flash_alert("REPAIRING %s" % String(b["name"]).to_upper(), Theme2.FRIENDLY)
				_after_order()
				return
	var has_harvester := false
	for h in _selection:
		var u = world.units.get(h, null)
		if u != null and int(u["harvest_capacity"]) > 0:
			has_harvester = true
	if has_harvester:
		# Right-clicking a supply field sends harvesters to it.
		for s in world.terrain.supplies:
			var sp: Vector3 = world.nav.cell_to_world(s["cell"])
			if Vector2(sp.x - ground.x, sp.z - ground.z).length() < 8.0:
				world.issue_harvest(_selection, s["cell"], 0)
				view.flash_order_marker(sp, Color(1.0, 0.85, 0.4, 0.8))
				_after_order()
				return
	world.issue_move(_selection, ground)
	view.flash_order_marker(ground, Color(0.35, 0.9, 1.0, 0.8))
	_after_order()


func _after_order() -> void:
	# Clear one-shot order mode.
	_pending_command = ""


# ===========================================================================
# BUILD MENU + PLACEMENT
# ===========================================================================
func _on_request_build(bid: String) -> void:
	# Find a builder: prefer a selected one, else the closest idle dozer/worker.
	var builder = _pick_builder()
	if builder == null:
		hud.flash_alert("NO BUILDER AVAILABLE", Theme2.HOSTILE)
		return
	var check: bool = world.can_produce_building(my_player, bid)
	if not check:
		hud.flash_alert("REQUIREMENTS NOT MET", Theme2.HOSTILE)
		return
	_build_bid = bid
	router.placement_mode = true
	hud.set_placement(true, bid, false)
	view.set_ghost(bid, world.players[my_player]["faction"])
	camera_rig.edge_scroll = false


func _pick_builder():
	var selected_builder = null
	for h in _selection:
		var u = world.units.get(h, null)
		if u != null and u["builder"]:
			selected_builder = u
			break
	if selected_builder != null:
		return selected_builder
	var best = null
	var best_d := 1e20
	var base: Vector3 = camera_rig.target
	for u in world.units.values():
		if int(u["owner"]) == my_player and u["builder"]:
			var d := Vector2(u["pos"].x - base.x, u["pos"].z - base.z).length()
			if d < best_d:
				best_d = d
				best = u
	return best


func _on_place_move(screen: Vector2) -> void:
	if _build_bid == "":
		return
	var g = camera_rig.screen_to_ground(screen)
	if g == null:
		return
	var cell: Vector2i = world.nav.world_to_cell(g)
	var result: Dictionary = world.can_place_building(my_player, _build_bid, cell)
	view.update_placement(cell, bool(result["ok"]))
	hud.set_placement(true, _build_bid, bool(result["ok"]))


func _on_place_confirm(screen: Vector2) -> void:
	if _build_bid == "":
		return
	var g = camera_rig.screen_to_ground(screen)
	if g == null:
		return
	var cell: Vector2i = world.nav.world_to_cell(g)
	var result: Dictionary = world.can_place_building(my_player, _build_bid, cell)
	if not result["ok"]:
		hud.flash_alert("CANNOT BUILD HERE — %s" % String(result["reason"]).to_upper(), Theme2.HOSTILE)
		return
	var builder = _pick_builder()
	if builder == null:
		hud.flash_alert("NO BUILDER AVAILABLE", Theme2.HOSTILE)
		_cancel_placement()
		return
	var b = world.place_building(my_player, int(builder["handle"]), _build_bid, cell)
	if b.is_empty():
		hud.flash_alert("CONSTRUCTION FAILED", Theme2.HOSTILE)
		_cancel_placement()
		return
	_cancel_placement()
	_select_building(int(b["handle"]))
	camera_rig.focus(b["pos"])
	hud.flash_alert("%s — CONSTRUCTION STARTED" % String(b["name"]).to_upper(), Theme2.FRIENDLY)


func _cancel_placement() -> void:
	if _build_bid == "":
		return
	_build_bid = ""
	router.placement_mode = false
	hud.set_placement(false)
	view.hide_placement()
	camera_rig.edge_scroll = true


func _on_queue(building_handle: int, uid: String) -> void:
	if world.queue_unit(building_handle, uid):
		hud.flash_alert("QUEUED %s" % String(GameData.UNITS.get(uid, {}).get("name", uid)).to_upper(), Theme2.CYAN)
		_selected_building = building_handle
		hud.set_selected_building(building_handle)


# ===========================================================================
# COMMAND DECK ACTIONS
# ===========================================================================
func _on_hud_command(command: String) -> void:
	match command:
		"move", "attack", "patrol", "attack_move":
			_pending_command = command
			match command:
				"move":
					hud.flash_alert("TAP THE DESTINATION", Theme2.CYAN)
				"attack":
					hud.flash_alert("TAP AN ENEMY TO ATTACK", Theme2.HOSTILE)
				"patrol":
					hud.flash_alert("TAP THE PATROL POINT", Theme2.CYAN)
				"attack_move":
					hud.flash_alert("TAP THE ASSAULT POINT", Theme2.GOLD)
		"form_wedge", "form_line", "form_box":
			var form := String(command).trim_prefix("form_")
			world.set_formation(form)
			hud.flash_alert("%s FORMATION" % form.to_upper(), Theme2.CYAN)
		"guard":
			world.issue_guard(_selection)
			hud.flash_alert("GUARDING", Theme2.FRIENDLY)
		"stop":
			world.issue_stop(_selection)
			hud.flash_alert("ORDERS CLEARED", Theme2.TEXT_DIM)
		"harvest":
			world.issue_harvest(_selection)
			hud.flash_alert("HARVESTING", Theme2.GOLD)
		"select_builder":
			var builder = _pick_builder()
			if builder != null:
				_select_units([int(builder["handle"])], false)
				if builder["pos"].distance_to(camera_rig.target) > 60.0:
					camera_rig.focus(builder["pos"])
				hud.flash_alert("%s SELECTED" % String(builder["name"]).to_upper(), Theme2.CYAN)
			else:
				hud.flash_alert("NO BUILDER — BUILD ONE AT THE COMMAND CENTER", Theme2.HOSTILE)
		"select_army":
			var army: Array = []
			var center: Vector3 = camera_rig.target
			for u in world.units.values():
				if int(u["owner"]) == my_player and not u["builder"] and int(u["harvest_capacity"]) == 0:
					army.append(int(u["handle"]))
			if army.is_empty():
				hud.flash_alert("NO COMBAT UNITS", Theme2.HOSTILE)
			else:
				_select_units(army, false)
				hud.flash_alert("%d UNITS SELECTED" % army.size(), Theme2.CYAN)
		"select_harvesters":
			var harvesters: Array = []
			for u in world.units.values():
				if int(u["owner"]) == my_player and int(u["harvest_capacity"]) > 0:
					harvesters.append(int(u["handle"]))
			if harvesters.is_empty():
				hud.flash_alert("NO HARVESTERS", Theme2.HOSTILE)
			else:
				_select_units(harvesters, false)
				world.issue_harvest(harvesters)
				hud.flash_alert("HARVESTERS DISPATCHED", Theme2.GOLD)


func _execute_context_command(command: String, pos: Vector2) -> void:
	var ground = camera_rig.screen_to_ground(pos)
	if ground == null:
		return
	match command:
		"move":
			world.issue_move(_selection, ground)
			view.flash_order_marker(ground, Color(0.35, 0.9, 1.0, 0.8))
		"attack_move":
			world.issue_move(_selection, ground, true)
			view.flash_order_marker(ground, Color(1.0, 0.6, 0.3, 0.9))
		"attack":
			var target = _pick_at(pos)
			if target != null:
				if String(target["kind"]) == "unit":
					world.issue_attack(_selection, int(target["handle"]), "unit")
				else:
					world.issue_attack(_selection, int(target["handle"]), "building")
				view.flash_order_marker(ground, Color(1.0, 0.35, 0.3, 0.9))
		"patrol":
			world.issue_patrol(_selection, ground)
			view.flash_order_marker(ground, Color(0.75, 0.85, 1.0, 0.85))
			hud.flash_alert("PATROLLING", Theme2.CYAN)
			hud.flash_alert("PATROLLING", Theme2.CYAN)


func _on_menu(action: String) -> void:
	if action.begins_with("cancel_build:"):
		var handle := int(action.trim_prefix("cancel_build:"))
		world.cancel_build(handle)
		_select_none()
		return
	if action.begins_with("repair:"):
		var h := int(action.trim_prefix("repair:"))
		var b = world.buildings.get(h, null)
		if b != null:
			var builder = _pick_builder()
			if builder != null:
				world.issue_repair([int(builder["handle"])], h)
				hud.flash_alert("REPAIR ORDERED", Theme2.FRIENDLY)
			else:
				hud.flash_alert("NO BUILDER AVAILABLE", Theme2.HOSTILE)
		return
	if action.begins_with("sell:"):
		var h2 := int(action.trim_prefix("sell:"))
		var b2 = world.buildings.get(h2, null)
		if b2 != null:
			world.players[my_player]["credits"] = float(world.players[my_player]["credits"]) + float(GameData.BUILDINGS.get(b2["id"], {}).get("cost", 0)) * 0.5
			world.destroy_building(h2, true)
			hud.flash_alert("STRUCTURE SOLD", Theme2.GOLD)
			_select_none()
		return
	if action.begins_with("rally:"):
		_pending_rally = int(action.trim_prefix("rally:"))
		hud.flash_alert("TAP THE RALLY POINT", Theme2.CYAN)
		return
	match action:
		"speed":
			game_speed = 2.0 if game_speed < 2.0 else 1.0
			hud.set_speed(game_speed)
		"graphics":
			var preset := GameState.graphics_preset if get_tree().root.has_node("GameState") else 1
			GameState.set_graphics_preset((preset + 1) % 3)
			view.apply_preset()
			hud.flash_alert("GRAPHICS: %s" % ["LOW", "MEDIUM", "HIGH"][GameState.graphics_preset], Theme2.CYAN)
		"audio":
			hud.flash_alert("AUDIO: %s" % ("ON" if AudioServer.get_bus_volume_db(0) > -40.0 else "MUTED"), Theme2.CYAN)
			AudioServer.set_bus_mute(0, not AudioServer.is_bus_mute(0))
		"restart":
			paused = true
			restart_requested.emit()
		"quit":
			paused = true
			exit_to_menu.emit()


func _on_minimap_click(cell: Vector2i) -> void:
	var pos: Vector3 = world.nav.cell_to_world(cell)
	camera_rig.focus(pos)
	# Minimap click with an army selected also issues a move (handy on phones).
	if not _selection.is_empty() and not router.placement_mode:
		world.issue_move(_selection, pos)
		view.flash_order_marker(pos, Color(0.35, 0.9, 1.0, 0.8))


func _on_drag_pan(delta: Vector2) -> void:
	camera_rig.pan_by(delta)


func _on_pinch(factor: float) -> void:
	camera_rig.zoom_target = clampf(camera_rig.zoom_target / maxf(0.2, factor), CameraRig.MIN_ZOOM, CameraRig.MAX_ZOOM)


func _select_initial_view() -> void:
	var cc = world.buildings.get(world.players[my_player]["command_center"], null)
	if cc != null:
		camera_rig.focus(cc["pos"])
		camera_rig.zoom_target = 52.0


# ===========================================================================
# PAUSE / END
# ===========================================================================
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and not game_over:
		pass


func _on_match_over(victory: bool) -> void:
	if _victory_shown:
		return
	_victory_shown = true
	game_over = true
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", Theme2.panel_stylebox(Color(0.02, 0.04, 0.05, 0.97), Theme2.GOLD if victory else Theme2.HOSTILE))
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.custom_minimum_size = Vector2(420, 0)
	_over_panel.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	v.custom_minimum_size = Vector2(420, 0)
	panel.add_child(v)
	var title := Theme2.style_label(Label.new(), 30, Theme2.GOLD if victory else Theme2.HOSTILE, true)
	title.text = "VICTORY" if victory else "DEFEAT"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	var p: Dictionary = world.players[my_player]
	var stats := Theme2.style_label(Label.new(), 13, Theme2.TEXT_DIM)
	stats.text = "Time %s   ·   Units built %d   ·   Kills %d   ·   Supplies %d" % [_fmt_time(world.match_time), int(p["units_built"]), int(p["kills"]), int(p["supply_delivered"])]
	stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stats.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(stats)
	var again := Button.new()
	again.text = "NEW MATCH"
	again.custom_minimum_size = Vector2(0, 48)
	again.focus_mode = Control.FOCUS_NONE
	again.pressed.connect(func() -> void: restart_requested.emit())
	v.add_child(again)
	var menu := Button.new()
	menu.text = "MAIN MENU"
	menu.custom_minimum_size = Vector2(0, 44)
	menu.focus_mode = Control.FOCUS_NONE
	menu.pressed.connect(func() -> void: exit_to_menu.emit())
	v.add_child(menu)
	panel.position = (get_viewport().get_visible_rect().size - Vector2(420, panel.get_combined_minimum_size().y)) * 0.5


func _fmt_time(t: float) -> String:
	var s := int(t)
	return "%02d:%02d" % [s / 60, s % 60]


func get_world_summary() -> Dictionary:
	# Used by the screenshot test for verification.
	return {
		"units": world.units.size(),
		"buildings": world.buildings.size(),
		"credits": int(world.players[my_player]["credits"]),
		"time": world.match_time,
		"selection": _selection.size(),
	}
