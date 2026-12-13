extends Node
## Unified input for an RTS on both touchscreens and mouse/keyboard.
##
## Touch scheme (Generals-style "tap = standard order"):
##   tap empty ground with units selected  -> move
##   tap enemy with units selected          -> attack
##   drag on empty ground                   -> selection box
##   two-finger drag                        -> pan the camera
##   pinch                                  -> zoom
##   double-tap ground                      -> camera focus / nudge
##   long-press                             -> attack-move order
##   (hover doesn't exist on touch, so a target is chosen by tapping it)
##
## Mouse scheme:
##   LMB click / drag   -> select (box when dragging)
##   RMB                -> move / attack / harvest (context)
##   RMB drag           -> pan camera
##   wheel              -> zoom
##   MMB drag           -> rotate/pitch
##   WASD / arrows      -> pan, Q/E rotate, Z/X or wheel zoom
##   Esc                -> pause menu, F -> follow, Ctrl+A select army
##
## The router converts raw events to *intent* callbacks on a target object
## (the match controller). It owns no gameplay rules.

signal tap_select(position: Vector2, additive: bool)
signal box_select(rect: Rect2, additive: bool)
signal tap_ground(position: Vector2, modifier: String)
signal tap_target_unit(handle: int)
signal tap_target_building(handle: int)
signal double_tap_ground(position: Vector2)
signal long_press_ground(position: Vector2)
signal context_command(position: Vector2)
signal drag_pan(delta: Vector2)
signal pinch_zoom(factor: float)
signal twist_rotate(delta: float)
signal placement_move(position: Vector2)
signal placement_confirm(position: Vector2)
signal placement_cancel()

const DRAG_THRESHOLD := 14.0
const LONG_PRESS_TIME := 0.42
const DOUBLE_TAP_TIME := 0.28

var camera_rig
var world
var my_player: int = 0
var hud
var view
var enabled := true
var placement_mode := false

var _pressed := false
var _press_pos := Vector2.ZERO
var _last_pos := Vector2.ZERO
var _press_time := 0.0
var _dragging := false
var _touch_index := -1
var _touch_count := 0
var _tap_times: Array = []
var _last_tap_pos := Vector2.ZERO
var _long_fired := false
var _pan_active := false
var _pan_last := Vector2.ZERO
var _mouse_over_ui := false
var _rbutton := false


func setup(p_camera, p_world, p_hud, p_view, player: int) -> void:
	camera_rig = p_camera
	world = p_world
	hud = p_hud
	view = p_view
	my_player = player


func _ui_blocks(pos: Vector2) -> bool:
	# The deck and any visible popups consume input.
	if hud != null:
		if pos.y >= hud.deck_top():
			return true
		if hud.is_menu_open():
			return true
	return false


func _process(delta: float) -> void:
	if not enabled:
		return
	if _pressed and not _dragging:
		_press_time += delta
		if _press_time > LONG_PRESS_TIME and not _long_fired and not _ui_blocks(_press_pos):
			_long_fired = true
			long_press_ground.emit(_press_pos)


# ---------------------------------------------------------------------------
# POINTER EVENTS  (both mouse and emulated touch go through these)
# ---------------------------------------------------------------------------
func _unhandled_input(event: InputEvent) -> void:
	if not enabled:
		return
	if event is InputEventMouseButton:
		_mouse_button(event as InputEventMouseButton)
	elif event is InputEventMouseMotion:
		_mouse_motion(event as InputEventMouseMotion)
	elif event is InputEventScreenTouch:
		_touch(event as InputEventScreenTouch)
	elif event is InputEventScreenDrag:
		_drag(event as InputEventScreenDrag)
	elif event is InputEventMagnifyGesture:
		if placement_mode:
			return
		pinch_zoom.emit((event as InputEventMagnifyGesture).factor)
	elif event is InputEventPanGesture:
		if placement_mode:
			return
		drag_pan.emit((event as InputEventPanGesture).delta * 24.0)
	elif event is InputEventKey:
		_key(event as InputEventKey)


func _mouse_button(mb: InputEventMouseButton) -> void:
	if mb.button_index == MOUSE_BUTTON_LEFT:
		if mb.pressed:
			if _ui_blocks(mb.position):
				_mouse_over_ui = true
				return
			_mouse_over_ui = false
			if placement_mode:
				placement_confirm.emit(mb.position)
				return
			_pressed = true
			_press_pos = mb.position
			_last_pos = mb.position
			_press_time = 0.0
			_dragging = false
			_long_fired = false
		else:
			if _mouse_over_ui:
				_mouse_over_ui = false
				return
			if placement_mode:
				return
			_finish_press(mb.position)
	elif mb.button_index == MOUSE_BUTTON_RIGHT:
		if placement_mode:
			if mb.pressed:
				placement_cancel.emit()
			return
		if mb.pressed:
			_rbutton = true
			_pan_last = mb.position
			# Immediate context order on the tap point; a drag afterwards pans.
			context_command.emit(mb.position)
		else:
			_rbutton = false
	elif mb.button_index == MOUSE_BUTTON_MIDDLE:
		pass


func _mouse_motion(mm: InputEventMouseMotion) -> void:
	if placement_mode:
		placement_move.emit(mm.position)
		return
	if _rbutton:
		var d := mm.position - _pan_last
		_pan_last = mm.position
		if d.length() > 2.0:
			drag_pan.emit(d)
		return
	if _pressed:
		if not _dragging and _press_pos.distance_to(mm.position) > DRAG_THRESHOLD:
			_dragging = true
		if _dragging:
			_last_pos = mm.position
	# Hover feedback is driven by the controller via world picking.


# ---------------------------------------------------------------------------
# TOUCH EVENTS
# ---------------------------------------------------------------------------
func _touch(st: InputEventScreenTouch) -> void:
	if st.index == 0 and st.pressed:
		if _ui_blocks(st.position):
			_touch_index = -2 # consumed by the UI
			return
		_touch_index = 0
		_pressed = true
		_press_pos = st.position
		_last_pos = st.position
		_press_time = 0.0
		_dragging = false
		_long_fired = false
		if placement_mode:
			placement_confirm.emit(st.position)
			_pressed = false
		return
	if st.index == 0 and not st.pressed:
		if _touch_index == -2:
			_touch_index = -1
			return
		if placement_mode:
			_pressed = false
			return
		if _pressed:
			_finish_press(st.position)
	elif st.index > 0:
		# Second finger cancels a selection drag and starts camera pan.
		if st.pressed:
			_pressed = false
			_dragging = false
			_pan_active = true
			_pan_last = st.position
		else:
			_pan_active = false


func _drag(sd: InputEventScreenDrag) -> void:
	if placement_mode:
		if sd.index == 0:
			placement_move.emit(sd.position)
		return
	if _pan_active and sd.index > 0:
		var d := sd.position - _pan_last
		_pan_last = sd.position
		drag_pan.emit(d)
		return
	if sd.index == 0 and _pressed:
		if not _dragging and _press_pos.distance_to(sd.position) > DRAG_THRESHOLD:
			_dragging = true
		if _dragging:
			_last_pos = sd.position


func _finish_press(pos: Vector2) -> void:
	_pressed = false
	if _long_fired:
		_long_fired = false
		_dragging = false
		return
	if _dragging:
		_dragging = false
		var rect := Rect2(_press_pos, Vector2.ZERO).expand(pos)
		if rect.size.x > 8.0 or rect.size.y > 8.0:
			box_select.emit(rect, Input.is_key_pressed(KEY_SHIFT))
		return
	# Tap. Distinguish single vs double tap and whether a target was hit.
	if placement_mode:
		return
	var now := Time.get_ticks_msec() / 1000.0
	var is_double := now - float(_last_tap_time) < DOUBLE_TAP_TIME and _last_tap_pos.distance_to(pos) < 32.0
	_last_tap_time = now
	_last_tap_pos = pos
	var hit = _pick(pos)
	if hit != null:
		if String(hit["kind"]) == "unit":
			tap_target_unit.emit(int(hit["handle"]))
		else:
			tap_target_building.emit(int(hit["handle"]))
		return
	if is_double:
		double_tap_ground.emit(pos)
	else:
		tap_ground.emit(pos, "tap")


var _last_tap_time := -1.0


func _pick(screen: Vector2) -> Variant:
	# Controller implements the actual picking; this is a convenience bridge.
	if has_method("pick_at"):
		return call("pick_at", screen)
	return null


# ---------------------------------------------------------------------------
# KEYBOARD
# ---------------------------------------------------------------------------
func _key(k: InputEventKey) -> void:
	if not k.pressed or k.echo:
		return
	var handled := true
	match k.keycode:
		KEY_ESCAPE:
			if placement_mode:
				placement_cancel.emit()
			else:
				context_command.emit(Vector2(-1, -1))
		KEY_A:
			if k.ctrl_pressed:
				context_command.emit(Vector2(-2, -2))
		KEY_G:
			pass
		KEY_S:
			if k.ctrl_pressed:
				pass
		KEY_SPACE:
			pass
		_:
			handled = false
	if handled:
		get_viewport().set_input_as_handled()


# ---------------------------------------------------------------------------
# SELECTION BOX RENDERING
# ---------------------------------------------------------------------------
var _draw_box := Rect2()


func _draw() -> void:
	pass


func drag_rect() -> Rect2:
	if not _dragging:
		return Rect2()
	return Rect2(_press_pos, Vector2.ZERO).expand(_last_pos)


func is_dragging() -> bool:
	return _dragging
