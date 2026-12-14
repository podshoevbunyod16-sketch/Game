extends Node3D
## Real-time-strategy camera rig. Handles PC (WASD + edge scroll + wheel zoom +
## middle-drag rotate) and touch (one-finger drag = pan when scrolling the
## ground, two-finger drag = pan, pinch = zoom, two-finger twist = rotate).
##
## The rig lives at ground level; the camera is a child biased downward so the
## view is a tilted isometric-like angle that reads well for an RTS.

const MIN_ZOOM := 22.0
const MAX_ZOOM := 95.0
const MIN_PITCH := -70.0
const MAX_PITCH := -18.0

var camera: Camera3D
var world: Node3D
var nav = null
var bounds := Vector2(288.0, 288.0)
var target := Vector3.ZERO
var yaw := 0.0
var pitch := -52.0
var zoom := 58.0
var zoom_target := 58.0
var yaw_target := 0.0
var pitch_target := -52.0
var pan_speed := 1.0
var edge_scroll := true
var camera_speed_setting: float = 1.0
var dragging_rotate := false
var last_mouse := Vector2.ZERO
# Touch state
var _touches: Dictionary = {}
var _touch_count: int = 0
var _pinch_start_dist := 0.0
var _pinch_start_zoom := 58.0
var _twist_start_angle := 0.0
var _twist_start_yaw := 0.0
var _two_finger_start := Vector2.ZERO
var _two_finger_target := Vector3.ZERO
var _pan_start := Vector3.ZERO
var _screen_size := Vector2(1280, 720)
var _shake := 0.0
var _shake_time := 0.0
var _follow_target: Node3D = null


func setup(p_world: Node3D, p_bounds: Vector2) -> void:
	world = p_world
	bounds = p_bounds


## Give the camera the walkable grid so screen picks can follow the terrain
## heightfield instead of assuming a flat plane.
func set_nav(p_nav) -> void:
	nav = p_nav


func _ready() -> void:
	camera = Camera3D.new()
	camera.fov = 52.0
	camera.near = 0.5
	camera.far = 620.0
	camera.current = true
	add_child(camera)
	update_camera(0.0)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			zoom_target = maxf(MIN_ZOOM, zoom_target - 5.0)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			zoom_target = minf(MAX_ZOOM, zoom_target + 5.0)
		elif mb.button_index == MOUSE_BUTTON_MIDDLE:
			dragging_rotate = mb.pressed
			last_mouse = mb.position
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if dragging_rotate:
			var delta := mm.position - last_mouse
			yaw_target -= delta.x * 0.25
			pitch_target = clampf(pitch_target - delta.y * 0.18, MIN_PITCH, MAX_PITCH)
			last_mouse = mm.position
	elif event is InputEventMagnifyGesture:
		var mg := event as InputEventMagnifyGesture
		zoom_target = clampf(zoom_target / mg.factor, MIN_ZOOM, MAX_ZOOM)
	elif event is InputEventPanGesture:
		var pg := event as InputEventPanGesture
		_pan_screen(pg.delta * 30.0)


func _input(event: InputEvent) -> void:
	# Raw touch handling for pan / pinch / twist.
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			_touches[st.index] = st.position
			_touch_count = _touches.size()
			if _touch_count == 2:
				_begin_gesture()
		else:
			_touches.erase(st.index)
			_touch_count = _touches.size()
		return
	if event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		_touches[sd.index] = sd.position
		if _touches.size() == 2:
			_update_gesture()
		return


func _begin_gesture() -> void:
	var pts: Array = _touches.values()
	if pts.size() < 2:
		return
	var p0: Vector2 = pts[0]
	var p1: Vector2 = pts[1]
	_pinch_start_dist = maxf(1.0, p0.distance_to(p1))
	_pinch_start_zoom = zoom_target
	_twist_start_angle = (p1 - p0).angle()
	_twist_start_yaw = yaw_target


func _update_gesture() -> void:
	var pts: Array = _touches.values()
	if pts.size() < 2:
		return
	var p0: Vector2 = pts[0]
	var p1: Vector2 = pts[1]
	var dist_now := maxf(1.0, p0.distance_to(p1))
	var factor := dist_now / _pinch_start_dist
	zoom_target = clampf(_pinch_start_zoom / maxf(0.2, factor), MIN_ZOOM, MAX_ZOOM)
	var ang := (p1 - p0).angle()
	var dtheta := wrapf(ang - _twist_start_angle, -PI, PI)
	yaw_target = _twist_start_yaw - dtheta * 0.8


func start_two_finger_pan() -> void:
	_pan_start = target
	if _touches.size() >= 2:
		var pts: Array = _touches.values()
		var p0: Vector2 = pts[0]
		var p1: Vector2 = pts[1]
		_two_finger_start = (p0 + p1) * 0.5
		_two_finger_target = target


func _pan_screen(delta_px: Vector2) -> void:
	var meters_per_pixel := zoom / _screen_size.y * 1.6
	var right := Vector3(cos(yaw), 0, -sin(yaw))
	var forward := Vector3(sin(yaw), 0, cos(yaw))
	target += (-right * delta_px.x + forward * delta_px.y) * meters_per_pixel


func pan_by(delta: Vector2) -> void:
	var meters_per_pixel := zoom / maxf(1.0, _screen_size.y) * 1.8
	var right := Vector3(cos(yaw), 0, -sin(yaw))
	var forward := Vector3(sin(yaw), 0, cos(yaw))
	target += (-right * delta.x + forward * delta.y) * meters_per_pixel
	_clamp_target()


func zoom_by(delta: float) -> void:
	zoom_target = clampf(zoom_target + delta, MIN_ZOOM, MAX_ZOOM)


func rotate_by(delta: float) -> void:
	yaw_target += delta


func focus(pos: Vector3) -> void:
	target = pos
	_clamp_target()


func _clamp_target() -> void:
	target.x = clampf(target.x, 6.0, bounds.x - 6.0)
	target.z = clampf(target.z, 6.0, bounds.y - 6.0)


func _process(delta: float) -> void:
	_screen_size = get_viewport().get_visible_rect().size
	# Keyboard pan (WASD / arrows).
	var input_dir := Vector2(
		Input.get_axis("ui_left", "ui_right"),
		Input.get_axis("ui_up", "ui_down")
	)
	if input_dir.length_squared() > 0.001:
		var move_speed := (20.0 + zoom * 0.45) * camera_speed_setting
		var right := Vector3(cos(yaw), 0, -sin(yaw))
		var forward := Vector3(sin(yaw), 0, cos(yaw))
		target += (right * input_dir.x + forward * input_dir.y) * move_speed * delta
	# Edge scrolling with the mouse.
	if edge_scroll and Input.get_mouse_mode() == Input.MOUSE_MODE_VISIBLE:
		var mp := get_viewport().get_mouse_position()
		var margin := 12.0
		var edge := Vector2.ZERO
		if mp.x < margin:
			edge.x = -1.0
		elif mp.x > _screen_size.x - margin:
			edge.x = 1.0
		if mp.y < margin:
			edge.y = -1.0
		elif mp.y > _screen_size.y - margin:
			edge.y = 1.0
		if edge.length_squared() > 0.0:
			var right2 := Vector3(cos(yaw), 0, -sin(yaw))
			var forward2 := Vector3(sin(yaw), 0, cos(yaw))
			target += (right2 * edge.x + forward2 * edge.y) * (18.0 + zoom * 0.3) * delta
	# Keyboard zoom / rotate (E/Q rotate, R/F zoom) plus Shift for faster.
	if Input.is_key_pressed(KEY_Z) or Input.is_key_pressed(KEY_PAGEUP):
		zoom_target = maxf(MIN_ZOOM, zoom_target - 40.0 * delta)
	if Input.is_key_pressed(KEY_X) or Input.is_key_pressed(KEY_PAGEDOWN):
		zoom_target = minf(MAX_ZOOM, zoom_target + 40.0 * delta)
	if Input.is_key_pressed(KEY_Q):
		yaw_target += 1.4 * delta
	if Input.is_key_pressed(KEY_E):
		yaw_target -= 1.4 * delta
	if Input.is_key_pressed(KEY_R):
		pitch_target = clampf(pitch_target + 30.0 * delta, MIN_PITCH, MAX_PITCH)
	if Input.is_key_pressed(KEY_F):
		pitch_target = clampf(pitch_target - 30.0 * delta, MIN_PITCH, MAX_PITCH)
	_clamp_target()
	zoom = lerpf(zoom, zoom_target, clampf(delta * 8.0, 0.0, 1.0))
	yaw = lerpf(yaw, yaw_target, clampf(delta * 9.0, 0.0, 1.0))
	pitch = lerpf(pitch, pitch_target, clampf(delta * 9.0, 0.0, 1.0))
	# Smoothly follow the target point.
	position = position.lerp(target, clampf(delta * 7.0, 0.0, 1.0))
	update_camera(delta)


func update_camera(delta: float) -> void:
	if camera == null:
		return
	var rad_pitch := deg_to_rad(pitch)
	var rad_yaw := deg_to_rad(yaw)
	var back := Vector3(-sin(rad_yaw) * cos(rad_pitch), sin(rad_pitch), -cos(rad_yaw) * cos(rad_pitch))
	var back2 := Vector3(-sin(rad_yaw) * cos(rad_pitch), -sin(rad_pitch), -cos(rad_yaw) * cos(rad_pitch))
	var offset := back2 * zoom
	if _shake > 0.0:
		_shake_time += delta
		offset += Vector3(sin(_shake_time * 60.0), cos(_shake_time * 47.0), sin(_shake_time * 39.0)) * _shake
	camera.position = offset
	camera.look_at(position + Vector3(0, 1.0, 0), Vector3.UP)
	if _shake > 0.0:
		_shake = maxf(0.0, _shake - delta * 2.2)


func add_shake(amount: float) -> void:
	_shake = maxf(_shake, amount)


func screen_to_ground(screen: Vector2) -> Variant:
	if camera == null:
		return null
	var from := camera.project_ray_origin(screen)
	var dir := camera.project_ray_normal(screen)
	if dir.y > -0.0001:
		return null
	# Terrain is a heightfield, not a flat plane: march the ray and refine against
	# the sampled ground height so picking lands on the cell under the pointer.
	var t := 0.0
	var probe_y := 2.0
	var hit := from + dir * ((probe_y - from.y) / dir.y)
	for step in 6:
		var h := 0.0
		if nav != null:
			h = nav.height_at(hit.x, hit.z)
		var denom := dir.y
		if absf(denom) < 0.0001:
			break
		t = (h - from.y) / denom
		if t < 0.0:
			return null
		var next := from + dir * t
		if next.distance_to(hit) < 0.75:
			hit = next
			break
		hit = next
	if nav != null:
		hit.y = nav.height_at(hit.x, hit.z)
	return hit
