extends Control
## The command interface, in the spirit of C&C Generals' bottom command bar:
## minimal dynamic chrome in the corners of the screen outside the bar.
##
##   top-left   : faction crest, credits, power, income, unit count
##   top-right  : mission clock, speed, menu / settings
##   bottom-left: minimap with a tactical grid
##   bottom-centre: contextual unit/building info + health
##   bottom-right : the command deck: build menu -> placement, production
##                  queue, unit orders, and faction "general's powers"
##
## Everything is built in code and reflows for phone (portrait/landscape) and
## PC. Tap targets are never smaller than 44 px. All strings are English.

signal request_build_place(bid: String)
signal request_cancel_placement
signal request_queue(building_handle: int, uid: String)
signal request_cancel_queue(building_handle: int, index: int)
signal request_command(command: String)
signal request_minimap(cell: Vector2i)
signal request_menu(action: String)
signal request_select_building(handle: int)

const Theme2 := preload("res://game/ui/rts_theme.gd")
const GameData := preload("res://game/core/game_data.gd")
const NavGrid := preload("res://game/core/nav_grid.gd")
const Icons := preload("res://game/view/fx_textures.gd")

const DECK_HEIGHT_HINT := 196

var world
var my_player: int = 0
var view
var _camera_rig = null
var touch_mode := false

var _root: Control
var _top_bar: PanelContainer
var _deco_label: Label
var _credits_label: Label
var _power_label: Label
var _power_bar: ProgressBar
var _income_label: Label
var _pop_label: Label
var _clock_label: Label
var _speed_label: Label
var _menu_button: Button
var _low_power_banner: Label
var _alert_label: Label
var _alert_timer := 0.0
var _deck: PanelContainer
var _deck_hbox: HBoxContainer
var _minimap_panel: PanelContainer
var _info_col: VBoxContainer
var _minimap: Control
var _minimap_texture: ImageTexture
var _minimap_size := Vector2(150, 150)
var _info_label: Label
var _selection_title: Label
var _selection_sub: Label
var _health_bar: ProgressBar
var _health_label: Label
var _context_scroll: ScrollContainer
var _context_box: VBoxContainer
var _queue_row: HBoxContainer
var _queue_title: Label
var _orders_row: HFlowContainer
var _orders_scroll: ScrollContainer
var _menu_panel: PanelContainer
var _menu_visible := false
var _hint_bar: Label
var _placement_state: Dictionary = {}
var _selected_units: Array = []
var _selected_building := 0
var _context_mode := "empty"
var _screen_size := Vector2(1280, 720)
var _portrait := false
var _compact := false
var _deck_height := DECK_HEIGHT_HINT
var _game_speed := 1.0
var _last_context_key := ""
var _right_column_width := 420
var _left_column_width := 196
var _fps_label: Label
var _fps_accum := 0.0
var _fps_frames := 0
var _minimap_dirty := 0.0
var _build_menu_open := false
var _scale_guard := false


func setup(p_world, player: int, p_view) -> void:
	world = p_world
	my_player = player
	view = p_view
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	theme = Theme2.get_theme()
	_build_ui()
	get_viewport().size_changed.connect(_on_resize)
	_on_resize()


# ===========================================================================
# CONSTRUCTION
# ===========================================================================
func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	# --- top-left status panel -------------------------------------------
	_top_bar = PanelContainer.new()
	_top_bar.add_theme_stylebox_override("panel", Theme2.panel_stylebox(Color(0.04, 0.07, 0.08, 0.88), Theme2.STEEL_EDGE))
	_top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_top_bar)
	var top_h := HBoxContainer.new()
	top_h.add_theme_constant_override("separation", 14)
	_top_bar.add_child(top_h)
	var crest := TextureRect.new()
	crest.texture = _crest_texture()
	crest.custom_minimum_size = Vector2(40, 40)
	crest.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	crest.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_h.add_child(crest)
	var stat_col := VBoxContainer.new()
	stat_col.add_theme_constant_override("separation", 0)
	top_h.add_child(stat_col)
	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 8)
	stat_col.add_child(name_row)
	_deco_label = Theme2.style_label(Label.new(), 12, Theme2.GOLD, true)
	_deco_label.text = "OPERATION SANDSTORM"
	name_row.add_child(_deco_label)
	_credits_label = Theme2.style_label(Label.new(), 20, Theme2.GOLD, true)
	_credits_label.text = "$ 0"
	stat_col.add_child(_credits_label)
	var power_row := HBoxContainer.new()
	power_row.add_theme_constant_override("separation", 6)
	stat_col.add_child(power_row)
	_power_label = Theme2.style_label(Label.new(), 12, Theme2.TEXT_DIM)
	_power_label.text = "POWER"
	power_row.add_child(_power_label)
	_power_bar = ProgressBar.new()
	_power_bar.custom_minimum_size = Vector2(76, 10)
	_power_bar.max_value = 1.0
	_power_bar.show_percentage = false
	_power_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	power_row.add_child(_power_bar)
	_income_label = Theme2.style_label(Label.new(), 12, Theme2.FRIENDLY)
	_income_label.text = "+0 / min"
	power_row.add_child(_income_label)
	_pop_label = Theme2.style_label(Label.new(), 12, Theme2.TEXT_DIM)
	_pop_label.text = "UNITS 0"
	power_row.add_child(_pop_label)

	# --- top-right clock / speed / menu ----------------------------------
	var top_right := PanelContainer.new()
	top_right.add_theme_stylebox_override("panel", Theme2.panel_stylebox(Color(0.04, 0.07, 0.08, 0.88), Theme2.STEEL_EDGE))
	_root.add_child(top_right)
	var clock_h := HBoxContainer.new()
	clock_h.add_theme_constant_override("separation", 6)
	top_right.add_child(clock_h)
	_clock_label = Theme2.style_label(Label.new(), 16, Theme2.CYAN, true)
	_clock_label.text = "00:00"
	clock_h.add_child(_clock_label)
	_speed_label = Theme2.style_label(Label.new(), 11, Theme2.TEXT_MUTED)
	_speed_label.text = "x1"
	clock_h.add_child(_speed_label)
	var speed_btn := Button.new()
	speed_btn.text = "SPD"
	speed_btn.custom_minimum_size = Vector2(46, 34)
	speed_btn.focus_mode = Control.FOCUS_NONE
	speed_btn.pressed.connect(func() -> void: request_menu.emit("speed"))
	clock_h.add_child(speed_btn)
	_menu_button = Button.new()
	_menu_button.text = "MENU"
	_menu_button.custom_minimum_size = Vector2(58, 34)
	_menu_button.focus_mode = Control.FOCUS_NONE
	_menu_button.pressed.connect(func() -> void: _toggle_menu())
	clock_h.add_child(_menu_button)

	_fps_label = Theme2.style_label(Label.new(), 11, Theme2.TEXT_MUTED)
	_fps_label.text = ""
	_fps_label.visible = false
	_root.add_child(_fps_label)

	# --- alert banner ------------------------------------------------------
	_alert_label = Theme2.style_label(Label.new(), 16, Theme2.CYAN, true)
	_alert_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_alert_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_alert_label.visible = false
	_root.add_child(_alert_label)
	_low_power_banner = Theme2.style_label(Label.new(), 13, Theme2.HOSTILE, true)
	_low_power_banner.text = "LOW POWER — PRODUCTION SLOWED"
	_low_power_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_low_power_banner.visible = false
	_low_power_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_low_power_banner)

	# --- bottom deck -------------------------------------------------------
	_deck = PanelContainer.new()
	_deck.add_theme_stylebox_override("panel", Theme2.panel_stylebox(Color(0.045, 0.075, 0.085, 0.97), Theme2.GOLD_DIM))
	_root.add_child(_deck)
	_deck_hbox = HBoxContainer.new()
	_deck_hbox.add_theme_constant_override("separation", 10)
	# A Control's size only ever grows to satisfy its minimum, never shrinks back:
	# when a tall context menu (build list) had inflated the deck, the panel then
	# stayed 370-odd pixels tall and pushed the order buttons off the bottom of
	# the screen. Re-assert the deck rect whenever the minimum changes.
	_deck.minimum_size_changed.connect(_enforce_deck_size)
	_deck.add_child(_deck_hbox)

	# Minimap column.
	_minimap_panel = PanelContainer.new()
	_minimap_panel.add_theme_stylebox_override("panel", Theme2.panel_stylebox(Color(0.02, 0.04, 0.045, 0.95), Theme2.STEEL_EDGE))
	_deck_hbox.add_child(_minimap_panel)
	var minimap_v := VBoxContainer.new()
	minimap_v.add_theme_constant_override("separation", 4)
	_minimap_panel.add_child(minimap_v)
	var mm_title := Theme2.style_label(Label.new(), 11, Theme2.GOLD, true)
	mm_title.text = "TACTICAL MAP"
	minimap_v.add_child(mm_title)
	var mm := MinimapView.new()
	mm.custom_minimum_size = _minimap_size
	mm.clip_contents = true
	_minimap = mm
	_minimap.mouse_filter = Control.MOUSE_FILTER_STOP
	_minimap.gui_input.connect(_on_minimap_input)
	minimap_v.add_child(_minimap)

	# Info column.
	var info_col := VBoxContainer.new()
	info_col.custom_minimum_size = Vector2(196, 0)
	_info_col = info_col
	info_col.add_theme_constant_override("separation", 4)
	_deck_hbox.add_child(info_col)
	_selection_title = Theme2.style_label(Label.new(), 15, Theme2.TEXT, true)
	_selection_title.text = "NO SELECTION"
	_selection_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info_col.add_child(_selection_title)
	_selection_sub = Theme2.style_label(Label.new(), 11, Theme2.TEXT_DIM)
	_selection_sub.text = "Tap a unit or building"
	info_col.add_child(_selection_sub)
	_health_bar = ProgressBar.new()
	_health_bar.custom_minimum_size = Vector2(0, 14)
	_health_bar.max_value = 1.0
	_health_bar.show_percentage = false
	_health_bar.value = 1.0
	info_col.add_child(_health_bar)
	_health_label = Theme2.style_label(Label.new(), 11, Theme2.TEXT_DIM)
	_health_label.text = "—"
	info_col.add_child(_health_label)
	_info_label = Theme2.style_label(Label.new(), 11, Theme2.TEXT_MUTED)
	_info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info_col.add_child(_info_label)

	# Context column: build menu / production / orders.
	var context_v := VBoxContainer.new()
	context_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	context_v.add_theme_constant_override("separation", 4)
	_deck_hbox.add_child(context_v)
	_context_scroll = ScrollContainer.new()
	_context_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_context_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	context_v.add_child(_context_scroll)
	_context_box = VBoxContainer.new()
	_context_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_context_box.add_theme_constant_override("separation", 4)
	_context_scroll.add_child(_context_box)
	_queue_title = Theme2.style_label(Label.new(), 11, Theme2.GOLD, true)
	_queue_title.text = "PRODUCTION QUEUE"
	_queue_title.visible = false
	context_v.add_child(_queue_title)
	_queue_row = HBoxContainer.new()
	_queue_row.add_theme_constant_override("separation", 4)
	context_v.add_child(_queue_row)
	# The order deck can be wider than a phone in portrait (nine 74px buttons),
	# so it lives in its own horizontal scroller: the row stays one line and the
	# player swipes for the rest instead of the buttons running off-screen.
	_orders_scroll = ScrollContainer.new()
	_orders_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_orders_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_orders_scroll.custom_minimum_size = Vector2(0, 0)
	_orders_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	context_v.add_child(_orders_scroll)
	_orders_row = HFlowContainer.new()
	_orders_row.add_theme_constant_override("h_separation", 4)
	_orders_row.add_theme_constant_override("v_separation", 4)
	_orders_row.add_theme_constant_override("separation", 4)
	_orders_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_orders_scroll.add_child(_orders_row)

	# Hint bar (slim strip over the deck).
	_hint_bar = Theme2.style_label(Label.new(), 11, Theme2.TEXT_MUTED)
	_hint_bar.text = ""
	_hint_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_hint_bar)

	# Menu overlay.
	_build_menu_panel()


func _crest_texture() -> Texture2D:
	var tex := Icons.get_icon("command")
	return tex


func _build_menu_panel() -> void:
	_menu_panel = PanelContainer.new()
	_menu_panel.add_theme_stylebox_override("panel", Theme2.panel_stylebox(Color(0.03, 0.06, 0.07, 0.98), Theme2.GOLD))
	_menu_panel.visible = false
	_root.add_child(_menu_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	v.custom_minimum_size = Vector2(300, 0)
	_menu_panel.add_child(v)
	var title := Theme2.style_label(Label.new(), 18, Theme2.GOLD, true)
	title.text = "COMMAND CONSOLE"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	for entry in [
		["RESUME", "resume"],
		["GAME SPEED", "speed"],
		["GRAPHICS", "graphics"],
		["AUDIO", "audio"],
		["RESTART MATCH", "restart"],
		["QUIT TO MENU", "quit"],
	]:
		var b := Button.new()
		b.text = String(entry[0])
		b.custom_minimum_size = Vector2(0, 44)
		b.focus_mode = Control.FOCUS_NONE
		var action := String(entry[1])
		b.pressed.connect(func() -> void:
			if action == "resume":
				_toggle_menu()
			else:
				request_menu.emit(action))
		v.add_child(b)
	var close := Button.new()
	close.text = "CLOSE"
	close.custom_minimum_size = Vector2(0, 36)
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(_toggle_menu)
	v.add_child(close)


func _toggle_menu() -> void:
	_menu_visible = not _menu_visible
	_menu_panel.visible = _menu_visible
	if _menu_visible:
		_menu_panel.size = Vector2(300, _menu_panel.get_combined_minimum_size().y)
		_menu_panel.position = (_screen_size - Vector2(320, 400)) * 0.5
		_menu_panel.size = Vector2(320, _menu_panel.get_combined_minimum_size().y)


func is_menu_open() -> bool:
	return _menu_visible


# ===========================================================================
# LAYOUT
# ===========================================================================
func _on_resize() -> void:
	_adapt_content_scale()
	_screen_size = get_viewport_rect().size
	_portrait = _screen_size.y > _screen_size.x
	_compact = _screen_size.x < 900.0
	touch_mode = DisplayServer.is_touchscreen_available()
	_deck_height = DECK_HEIGHT_HINT
	_minimap_size = Vector2(132, 132)
	if not _compact and not _portrait:
		_minimap_size = Vector2(168, 168)
		_deck_height = 206
	if _portrait:
		_deck_height = 246
		_minimap_size = Vector2(118, 118)
	if touch_mode:
		_deck_height += 16
	_minimap.custom_minimum_size = _minimap_size
	_minimap_panel.custom_minimum_size = Vector2(_minimap_size.x + 16, 0)
	if _info_col != null:
		_info_col.custom_minimum_size = Vector2(120 if _compact else 196, 0)
	_layout()


# The project renders at a 1280x720 base with `canvas_items` stretch, so on a
# portrait phone the whole HUD is squashed to ~56% and the text becomes
# unreadable. Flip the content-scale base to portrait when the window is
# taller than it is wide, and lay the HUD out in that space instead.
func _adapt_content_scale() -> void:
	if _scale_guard:
		return
	var win := get_window()
	if win == null:
		return
	var real := win.size
	var want := Vector2i(1280, 720)
	if real.y > real.x:
		want = Vector2i(720, 1280)
	if win.content_scale_size == want:
		return
	_scale_guard = true
	win.content_scale_size = want
	_scale_guard = false


func _layout() -> void:
	var w := _screen_size.x
	var h := _screen_size.y
	deploy_deck(w, h)
	# Top bar
	_top_bar.position = Vector2(8, 8)
	_top_bar.size = Vector2(minf(330.0, w * 0.55), 64)
	var tr_size := Vector2(232 if _compact else 268, 44)
	var top_right: Control = _root.get_child(1)
	top_right.position = Vector2(w - tr_size.x - 8, 8)
	top_right.size = tr_size
	_hint_bar.position = Vector2(10, h - _deck_height - 20)
	_hint_bar.size = Vector2(w * 0.6, 16)
	_alert_label.position = Vector2(w * 0.2, h - _deck_height - 52)
	_alert_label.size = Vector2(w * 0.6, 22)
	_low_power_banner.position = Vector2(w * 0.2, h - _deck_height - 74)
	_low_power_banner.size = Vector2(w * 0.6, 20)
	_fps_label.position = Vector2(w - 90, h - _deck_height - 38)
	_fps_label.size = Vector2(84, 16)


func _enforce_deck_size() -> void:
	var w := _screen_size.x
	var h := _screen_size.y
	if w <= 0.0 or h <= 0.0:
		return
	var need := maxf(_deck_height, _deck.get_combined_minimum_size().y)
	need = minf(need, h * 0.6)
	if not is_equal_approx(_deck.size.y, need) or not is_equal_approx(_deck.size.x, w):
		_deck.position = Vector2(0, h - need)
		_deck.size = Vector2(w, need)
		_deck_hbox.size = Vector2(w, need)


func deploy_deck(w: float, h: float) -> void:
	# Never ratchet _deck_height itself: it is the design hint, and a transiently
	# tall context menu would permanently inflate the deck. Compute the needed
	# height fresh instead.
	var need := minf(maxf(_deck_height, _deck.get_combined_minimum_size().y), h * 0.6)
	_deck.position = Vector2(0, h - need)
	_deck.size = Vector2(w, need)
	_deck_hbox.size = Vector2(w, need)
	var minimap_w := _minimap_size.x + 18
	if _portrait:
		_minimap_panel.custom_minimum_size = Vector2(minimap_w, 0)
	else:
		_minimap_panel.custom_minimum_size = Vector2(minimap_w, 0)
	_right_column_width = maxf(240.0, w - minimap_w - 180 - 40)


func deck_top() -> float:
	# Trust the live rect: the deck may have been grown past _deck_height to fit
	# its minimum, and callers need the real edge, not the hint.
	return _deck.position.y if _deck != null and _deck.size.y > 0.0 else _screen_size.y - _deck_height


func board_rect() -> Rect2:
	# The area of the screen not covered by the chrome.
	return Rect2(0, 56, _screen_size.x, maxf(80.0, deck_top() - 56.0))


# ===========================================================================
# PUBLIC API (called by the controller)
# ===========================================================================
func set_placement(active: bool, bid: String = "", valid: bool = false) -> void:
	_placement_state = {"active": active, "bid": bid, "valid": valid}
	if active:
		var def: Dictionary = GameData.BUILDINGS.get(bid, {})
		_hint_bar.text = "PLACE %s — tap valid ground to build, tap CANCEL or right-click to abort" % String(def.get("name", bid)).to_upper()
	else:
		_hint_bar.text = ""


func set_selected_units(handles: Array) -> void:
	_selected_units = handles.duplicate()


func set_selected_building(handle: int) -> void:
	_selected_building = handle


func flash_alert(text: String, color: Color = Theme2.CYAN) -> void:
	_alert_label.text = text.to_upper()
	_alert_label.add_theme_color_override("font_color", color)
	_alert_label.visible = text != ""
	_alert_timer = 3.0


func set_speed(value: float) -> void:
	_game_speed = value
	_speed_label.text = "x%d" % int(value)


func set_fps_visible(value: bool) -> void:
	_fps_label.visible = value


func board_size() -> Vector2:
	return _screen_size


# ===========================================================================
# PER-FRAME REFRESH
# ===========================================================================
func _process(delta: float) -> void:
	if world == null:
		return
	_fps_accum += delta
	_fps_frames += 1
	if _fps_accum > 0.5:
		if _fps_label.visible:
			_fps_label.text = "%d FPS" % int(float(_fps_frames) / _fps_accum)
		_fps_accum = 0.0
		_fps_frames = 0
	_update_top(delta)
	_update_context()
	_update_minimap(delta)
	if _alert_timer > 0.0:
		_alert_timer -= delta
		if _alert_timer <= 0.0:
			_alert_label.visible = false
	if _menu_visible:
		_menu_panel.position = (_screen_size - _menu_panel.size) * 0.5


func _update_top(delta: float) -> void:
	if my_player >= world.players.size():
		return
	var p: Dictionary = world.players[my_player]
	_credits_label.text = "%d CR" % int(p["credits"])
	_income_label.text = "+%d / MIN" % int(p["income_rate"])
	_pop_label.text = "UNITS %d/%d" % [world.player_unit_count(my_player), world.unit_limit]
	var ratio := float(p["power_ratio"])
	_power_bar.value = ratio
	var pf: StyleBoxFlat = _power_bar.get_theme_stylebox("fill")
	var power_color := Theme2.CYAN if ratio >= 0.75 else (Theme2.GOLD if ratio >= 0.45 else Theme2.HOSTILE)
	pf.bg_color = power_color
	_power_label.text = "POWER %d/%d" % [int(p["power_supply"]), int(p["power_demand"])]
	_low_power_banner.visible = bool(p["low_power"]) and int(world.time) % 2 == 0
	var secs := int(world.match_time)
	_clock_label.text = "%02d:%02d" % [secs / 60, secs % 60]
	var faction: String = p["faction"]
	_deco_label.text = "%s COMMAND" % String(GameData.FACTIONS[faction]["short"])
	_update_selection_panel()


func _update_selection_panel() -> void:
	_health_bar.visible = true
	_health_label.visible = true
	if _selected_building != 0:
		var b = world.buildings.get(_selected_building, null)
		if b != null:
			_selection_title.text = String(b["name"]).to_upper()
			var status := "OPERATIONAL"
			if not b["complete"]:
				status = "CONSTRUCTING %d%%" % int(float(b["built"]))
			elif b["repairing"]:
				status = "REPAIRING"
			_selection_sub.text = "%s · %s" % [status, _hp_text(b)]
			_health_bar.value = float(b["hp"]) / maxf(1.0, float(b["max_hp"]))
			_health_label.text = "%d / %d HP" % [int(b["hp"]), int(b["max_hp"])]
			_info_label.text = String(GameData.BUILDINGS.get(b["id"], {}).get("desc", ""))
			return
		_selected_building = 0
	if _selected_units.size() == 1:
		var u = world.units.get(_selected_units[0], null)
		if u != null:
			_selection_title.text = String(u["name"]).to_upper()
			var vet := ""
			if int(u["veteran"]) > 0:
				vet = " · VETERAN %d" % int(u["veteran"])
			_selection_sub.text = "%s%s · %s" % [String(u["kind"]).to_upper(), vet, _order_text(int(u["order"]))]
			_health_bar.value = float(u["hp"]) / maxf(1.0, float(u["max_hp"]))
			_health_label.text = "%d / %d HP" % [int(u["hp"]), int(u["max_hp"])]
			var def: Dictionary = GameData.UNITS.get(u["id"], {})
			_info_label.text = String(def.get("desc", ""))
			return
	elif _selected_units.size() > 1:
		var counts := {}
		var hp := 0.0
		var max_hp := 0.0
		for h in _selected_units:
			var uu = world.units.get(h, null)
			if uu == null:
				continue
			counts[String(uu["name"])] = int(counts.get(String(uu["name"]), 0)) + 1
			hp += float(uu["hp"])
			max_hp += float(uu["max_hp"])
		_selection_title.text = "GROUP · %d UNITS" % _selected_units.size()
		var parts: Array = []
		for k in counts:
			parts.append("%dx %s" % [counts[k], String(k)])
		_selection_sub.text = ", ".join(parts)
		_health_bar.value = hp / maxf(1.0, max_hp)
		_health_label.text = "%d / %d HP" % [int(hp), int(max_hp)]
		_info_label.text = "Issue orders with the deck or tap the ground."
		return
	_selection_title.text = "NO SELECTION"
	_selection_sub.text = "Tap a unit or building"
	_health_bar.value = 0.0
	_health_label.text = ""
	_info_label.text = ""
	# An empty health bar plus a bare dash under "NO SELECTION" read as a broken
	# widget; hide the whole health readout until something is actually selected.
	_health_bar.visible = false
	_health_label.visible = false


func _hp_text(obj: Dictionary) -> String:
	return "%d/%d HP" % [int(obj["hp"]), int(obj["max_hp"])]


func _order_text(order: int) -> String:
	match order:
		1:
			return "MOVING"
		2:
			return "ATTACKING"
		3:
			return "ATTACK-MOVING"
		4:
			return "HARVESTING"
		5:
			return "BUILDING"
		6:
			return "GUARDING"
		7:
			return "PATROLLING"
		8:
			return "HOLDING"
		9:
			return "REPAIRING"
	return "IDLE"


# ---------------------------------------------------------------------------
# CONTEXT DECK  (build menu, production, orders)
# ---------------------------------------------------------------------------
func _update_context() -> void:
	var key := _context_key()
	if key == _last_context_key:
		_update_queue_row()
		_enforce_deck_size.call_deferred()
		return
	_last_context_key = key
	_clear(_context_box)
	_clear(_orders_row)
	_build_menu_open = false
	if _placement_state.get("active", false):
		_context_mode = "placement"
		_build_placement_context()
		return
	# Prefer the selected building if it is one the player owns.
	if _selected_building != 0:
		var b = world.buildings.get(_selected_building, null)
		if b != null and int(b["owner"]) == my_player:
			_context_mode = "building"
			_build_building_context(b)
			_build_order_row_for_building(b)
			return
	if not _selected_units.is_empty():
		var any_unit = world.units.get(_selected_units[0], null)
		if any_unit != null:
			_context_mode = "units"
			_build_unit_context()
			_build_order_row()
			return
	# Fallback: a builder-like default build menu from the command center, so
	# tapping empty ground still lets the player build (Generals sidebar vibe).
	var cc = world.buildings.get(world.players[my_player]["command_center"], null)
	if cc != null:
		_context_mode = "base"
		_build_base_context(cc)
		_build_global_order_row()
	else:
		_context_mode = "empty"
		var hint := Theme2.style_label(Label.new(), 13, Theme2.TEXT_DIM)
		hint.text = "Select a unit to give orders."
		_context_box.add_child(hint)


func _context_key() -> String:
	if _placement_state.get("active", false):
		return "placement|%s|%s" % [String(_placement_state.get("bid", "")), str(_placement_state.get("valid", false))]
	if _selected_building != 0:
		var b = world.buildings.get(_selected_building, null)
		if b != null:
			return "b|%d|%s|%s|%d" % [_selected_building, str(b["complete"]), str(b["repairing"]), b["producing"].size()]
	if not _selected_units.is_empty():
		var ids := []
		for h in _selected_units:
			var u = world.units.get(h, null)
			if u != null:
				ids.append(String(u["id"]))
		ids.sort()
		var hsh := 0
		for s in ids:
			hsh = (hsh * 31 + s.hash()) & 0x7FFFFFFF
		return "u|%d|%s|%d" % [_selected_units.size(), str(hsh), world.player_unit_count(my_player)]
	return "empty|%d" % world.player_unit_count(my_player)


func _clear(node: Node) -> void:
	for c in node.get_children():
		c.queue_free()


func _row() -> HFlowContainer:
	# HBoxContainer cannot wrap, so a wide row of order buttons used to run off
	# the right edge of a phone in portrait. A flow container wraps instead.
	var r := HFlowContainer.new()
	r.add_theme_constant_override("h_separation", 6)
	r.add_theme_constant_override("v_separation", 6)
	return r


func _button(title: String, icon_key: String, w: float, h: float, tooltip: String = "") -> Button:
	var b := _make_command_button(title, icon_key, Vector2(w, h), tooltip, true)
	return b


func _make_command_button(title: String, icon_key: String, size: Vector2, tooltip: String, vertical: bool = true) -> Button:
	var b := Button.new()
	b.custom_minimum_size = size
	b.focus_mode = Control.FOCUS_NONE
	b.tooltip_text = tooltip if tooltip != "" else title
	b.add_theme_stylebox_override("normal", Theme2.panel_stylebox(Color(0.09, 0.14, 0.16, 0.96), Color(0.25, 0.36, 0.4)))
	b.add_theme_stylebox_override("hover", Theme2.panel_stylebox(Color(0.16, 0.24, 0.28, 1.0), Theme2.GOLD))
	b.add_theme_stylebox_override("pressed", Theme2.panel_stylebox(Color(0.3, 0.24, 0.12, 1.0), Theme2.GOLD))
	# One Button.text (icon above the caption via the theme's icon alignment)
	# instead of a hand-anchored TextureRect+Label stack: the stack needed an
	# explicit rect, and the 13-character cut was truncating every real name
	# ("Construction Dozer" -> "Construction…"). Button.text measures itself, so
	# the button widens to fit the label and nothing is clipped.
	b.text = title
	b.add_theme_font_size_override("font_size", 10)
	b.add_theme_color_override("font_color", Theme2.TEXT_DIM)
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	b.expand_icon = false
	if icon_key != "":
		var ic := Icons.get_icon(icon_key)
		b.icon = ic
		var icon_size := int(minf(size.x * 0.55, maxf(16.0, size.y - 22.0)))
		b.add_theme_constant_override("icon_max_width", icon_size)
	# Grow to fit the caption rather than truncating it. The explicit size passed
	# in stays a floor so the deck keeps a consistent rhythm.
	var fitted := b.get_theme_font("font").get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1,
		b.get_theme_font_size("font_size")).x + 14.0
	b.custom_minimum_size = Vector2(maxf(size.x, fitted), size.y)
	return b


func _build_placement_context() -> void:
	var row := _row()
	var def: Dictionary = GameData.BUILDINGS.get(String(_placement_state.get("bid", "")), {})
	var ok_site: bool = _placement_state.get("valid", false)
	var lbl := Theme2.style_label(Label.new(), 14, Theme2.GOLD, true)
	lbl.text = "PLACING: %s" % String(def.get("name", "")).to_upper()
	row.add_child(lbl)
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(14, 0)
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(spacer)
	var valid_lbl := Theme2.style_label(Label.new(), 13, Theme2.FRIENDLY if ok_site else Theme2.HOSTILE, true)
	valid_lbl.text = "✓ VALID SITE" if ok_site else "✕ BLOCKED"
	row.add_child(valid_lbl)
	_context_box.add_child(row)
	var row2 := _row()
	var cancel := _button("CANCEL", "stop", 96, 40, "Abort placement")
	cancel.pressed.connect(func() -> void: request_cancel_placement.emit())
	row2.add_child(cancel)
	var info := Theme2.style_label(Label.new(), 12, Theme2.TEXT_DIM)
	info.text = "Cost $%d · %s" % [int(def.get("cost", 0)), String(def.get("desc", ""))]
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row2.add_child(info)
	_context_box.add_child(row2)


func _build_building_context(b: Dictionary) -> void:
	var options: Array = world.get_production_options(my_player, b["handle"])
	var building_def: Dictionary = GameData.BUILDINGS.get(b["id"], {})
	if not b["complete"]:
		# Keep the whole status on one bounded row: an unconstrained
		# ProgressBar inside the expanding context column stretched across the
		# entire deck and pushed the CANCEL button onto a second line.
		var row := _row()
		var lbl := Theme2.style_label(Label.new(), 13, Theme2.GOLD, true)
		lbl.text = "UNDER CONSTRUCTION %d%%" % int(float(b["built"]))
		lbl.custom_minimum_size = Vector2(190, 0)
		row.add_child(lbl)
		var pb := ProgressBar.new()
		pb.max_value = 100.0
		pb.value = float(b["built"])
		pb.show_percentage = false
		pb.custom_minimum_size = Vector2(150, 14)
		pb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(pb)
		var cancel := _button("CANCEL", "stop", 92, 36, "Cancel construction (75% refund)")
		cancel.pressed.connect(func() -> void: request_menu.emit("cancel_build:%d" % b["handle"]))
		row.add_child(cancel)
		_context_box.add_child(row)
		# Still show the queue while building.
		if not options.is_empty():
			_build_production_row(options, b)
		return
	# Production building: show its unit buttons.
	if not options.is_empty():
		_build_production_row(options, b)
	elif building_def.get("radar", false) or b["repairing"]:
		var lbl := Theme2.style_label(Label.new(), 12, Theme2.TEXT_DIM)
		lbl.text = "This structure provides field awareness and support."
		_context_box.add_child(lbl)
	var actions := _row()
	var repair := _button("REPAIR", "repair", 96, 36, "Repair this structure (costs credits while a builder is nearby)")
	repair.pressed.connect(func() -> void: request_menu.emit("repair:%d" % b["handle"]))
	actions.add_child(repair)
	var sell := _button("SELL", "build", 84, 36, "Demolish this structure for a 50% refund")
	sell.pressed.connect(func() -> void: request_menu.emit("sell:%d" % b["handle"]))
	actions.add_child(sell)
	if not options.is_empty():
		var rally := _button("RALLY", "rally", 88, 36, "Set the rally point: press, then tap the ground")
		rally.pressed.connect(func() -> void: request_menu.emit("rally:%d" % b["handle"]))
		actions.add_child(rally)
	_context_box.add_child(actions)


func _build_production_row(options: Array, b: Dictionary) -> void:
	var row := _row()
	var btn_w := 84.0
	var btn_h := 76.0
	if _compact:
		btn_w = 76.0
		btn_h = 68.0
	for opt in options:
		var cost := int(opt["cost"])
		var can := int(world.players[my_player]["credits"]) >= cost
		var b2 := _make_command_button(String(opt["name"]), String(opt["icon"]), Vector2(btn_w, btn_h), "%s\n$%d · %ds\n%s" % [String(opt["name"]), cost, int(opt["build_time"]), String(opt["desc"])])
		b2.disabled = not can
		if not can:
			b2.modulate = Color(1, 1, 1, 0.55)
		var uid: String = String(opt["id"])
		var handle := int(b["handle"])
		b2.pressed.connect(func() -> void: request_queue.emit(handle, uid))
		row.add_child(b2)
	_context_box.add_child(row)


func _build_unit_context() -> void:
	# Builders open the construction catalogue themselves.
	var builder_handle := 0
	var has_army := false
	for h in _selected_units:
		var u = world.units.get(h, null)
		if u == null:
			continue
		if u["builder"] and builder_handle == 0:
			builder_handle = int(h)
		else:
			has_army = true
	if builder_handle != 0:
		_build_construction_menu(builder_handle)
	if not has_army and builder_handle != 0:
		return


func _build_construction_menu(builder_handle: int) -> void:
	var title_row := _row()
	var t := Theme2.style_label(Label.new(), 13, Theme2.GOLD, true)
	t.text = "CONSTRUCTION"
	title_row.add_child(t)
	var close := _button("HIDE", "stop", 64, 30, "Close catalogue")
	_build_menu_open = true
	_context_box.add_child(title_row)
	var list: Array = world.buildable_list(my_player)
	var grid := GridContainer.new()
	grid.columns = 5 if not _portrait else 4
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	var grayed := []
	for entry in list:
		var unlocked := bool(entry["unlocked"])
		var affordable := int(world.players[my_player]["credits"]) >= int(entry["cost"])
		var bw := 86.0
		var bh := 74.0
		if _compact:
			bw = 74.0
			bh = 64.0
		var tooltip := "%s\n$%d\n%s" % [String(entry["name"]), int(entry["cost"]), String(entry["desc"])]
		if not unlocked:
			var req: String = String(entry["requires"])
			var req_name := String(GameData.BUILDINGS.get(req, {}).get("name", req))
			tooltip += "\nRequires: %s" % req_name
		var btn := _make_command_button(String(entry["name"]), String(entry["icon"]), Vector2(bw, bh), tooltip)
		btn.disabled = not unlocked
		if not unlocked:
			btn.modulate = Color(0.55, 0.6, 0.62, 0.6)
		elif not affordable:
			btn.modulate = Color(1.0, 0.85, 0.6, 0.85)
		var bid: String = String(entry["id"])
		btn.pressed.connect(func() -> void: request_build_place.emit(bid))
		grid.add_child(btn)
	_context_box.add_child(grid)
	var hint := Theme2.style_label(Label.new(), 11, Theme2.TEXT_MUTED)
	hint.text = "Select a structure, then tap the ground to place it. The dozer drives there and builds."
	_context_box.add_child(hint)


func _build_base_context(cc: Dictionary) -> void:
	# No builder selected: quick access to the command center's own production
	# plus a shortcut to select a builder.
	var row := _row()
	var t := Theme2.style_label(Label.new(), 12, Theme2.TEXT_DIM)
	t.text = "BASE COMMAND"
	row.add_child(t)
	_context_box.add_child(row)
	var options: Array = world.get_production_options(my_player, cc["handle"])
	if not options.is_empty():
		var row2 := _row()
		for opt in options:
			var b2 := _make_command_button(String(opt["name"]), String(opt["icon"]), Vector2(84, 72), "Build %s ($%d)" % [String(opt["name"]), int(opt["cost"])])
			b2.disabled = int(world.players[my_player]["credits"]) < int(opt["cost"])
			var uid: String = String(opt["id"])
			var handle := int(cc["handle"])
			b2.pressed.connect(func() -> void: request_queue.emit(handle, uid))
			row2.add_child(b2)
		_context_box.add_child(row2)
		# SELECT BUILDER / SELECT ARMY live in the shared global order row below;
		# duplicating them here made the deck show the same two buttons twice.


func _build_order_row() -> void:
	var has_army := false
	var has_builder := false
	var has_harvester := false
	for h in _selected_units:
		var u = world.units.get(h, null)
		if u == null:
			continue
		if u["builder"]:
			has_builder = true
		elif int(u["harvest_capacity"]) > 0:
			has_harvester = true
		else:
			has_army = true
	var specs := []
	if has_army:
		specs.append(["MOVE", "move", "move", "Move to a position"])
		specs.append(["ATTACK", "attack", "attack", "Attack the tapped enemy"])
		specs.append(["A-MOVE", "attack", "attack_move", "Attack-move: advance and engage"])
		specs.append(["GUARD", "guard", "guard", "Hold position and guard"])
		specs.append(["PATROL", "patrol", "patrol", "Patrol between two points"])
		specs.append(["STOP", "stop", "stop", "Stop current orders"])
		# Formations: a small segmented control, like C&C's stance buttons.
		for f in [["WEDGE", "wedge"], ["LINE", "line"], ["BOX", "box"]]:
			specs.append([String(f[0]), "formation", "form_%s" % String(f[1]), "%s formation for the next move order" % String(f[0]).capitalize()])
	if has_harvester:
		specs.append(["HARVEST", "harvest", "harvest", "Automatically gather supplies"])
	if has_builder:
		specs.append(["STOP", "stop", "stop", "Stop current orders"])
	var bw := 74.0 if not _compact else 62.0
	for spec in specs:
		var b := _make_command_button(String(spec[0]), String(spec[1]), Vector2(bw, 46), String(spec[3]))
		var action := String(spec[2])
		b.pressed.connect(func() -> void: request_command.emit(action))
		_orders_row.add_child(b)


func _build_order_row_for_building(b: Dictionary) -> void:
	if not b["complete"]:
		return
	pass


func _build_global_order_row() -> void:
	var specs := [
		["SELECT BUILDER", "dozer", "select_builder"],
		["SELECT ARMY", "infantry", "select_army"],
		["IDLE HARVESTERS", "harvest", "select_harvesters"],
	]
	for spec in specs:
		var b := _make_command_button(String(spec[0]), String(spec[1]), Vector2(112, 40), String(spec[0]))
		var action := String(spec[2])
		b.pressed.connect(func() -> void: request_command.emit(action))
		_orders_row.add_child(b)


var _queue_key := ""


func _update_queue_row() -> void:
	_enforce_deck_size.call_deferred()
	var key := ""
	if _selected_building != 0:
		var b = world.buildings.get(_selected_building, null)
		if b != null:
			key = str(b["handle"]) + ":" + str(b["producing"].size())
	_queue_key = key
	_clear(_queue_row)
	var show := false
	if _selected_building != 0:
		var b2 = world.buildings.get(_selected_building, null)
		if b2 != null and int(b2["owner"]) == my_player and not b2["producing"].is_empty():
			show = true
			var i := 0
			for item in b2["producing"]:
				var id: String = String(item["id"])
				var udef: Dictionary = GameData.UNITS.get(id, {})
				var card := _make_command_button(String(udef.get("name", id)), String(udef.get("icon", "infantry")), Vector2(110, 46), "%s — tap to cancel" % String(udef.get("name", id)))
				card.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
				var progress := ProgressBar.new()
				progress.max_value = float(item["time"])
				progress.value = float(item["progress"])
				progress.show_percentage = false
				progress.custom_minimum_size = Vector2(0, 6)
				progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
				card.add_child(progress)
				var h2: int = int(b2["handle"])
				var idx := i
				if i > 0:
					card.pressed.connect(func() -> void: request_cancel_queue.emit(h2, idx))
					card.modulate = Color(1, 1, 1, 0.75)
				_queue_row.add_child(card)
				i += 1
	_queue_title.visible = show


# ---------------------------------------------------------------------------
# MINIMAP
# ---------------------------------------------------------------------------
## The match owns the camera rig, not the battle view; hand it to the HUD so the
## minimap can draw the current field of view.
func set_camera_rig(p_rig) -> void:
	_camera_rig = p_rig


func _update_minimap(delta: float) -> void:
	_minimap_dirty += delta
	if _minimap_dirty < 0.2:
		return
	_minimap_dirty = 0.0
	var n: int = world.nav.size
	var img: Image
	if _minimap_texture == null or _minimap_texture.get_width() != n:
		img = Image.create(n, n, false, Image.FORMAT_RGBA8)
	else:
		img = _minimap_texture.get_image()
	var pal: Array = world.terrain.TERRAIN_COLORS.get(world.terrain.biome, world.terrain.TERRAIN_COLORS["desert"])
	var fog: PackedByteArray = world.get_fog_seen(my_player)
	var vis: PackedByteArray = world.get_fog_visible(my_player)
	var fg: int = world.fog_grid
	for z in n:
		for x in n:
			var i := z * n + x
			var t: int = world.nav.terrain_type[i]
			var c: Color = pal[t] if t < pal.size() else pal[0]
			if world.nav.walkable[i] == 0:
				c = pal[1]
			var fx := int(float(x) / float(n) * float(fg))
			var fz := int(float(z) / float(n) * float(fg))
			var fi := clampi(fz, 0, fg - 1) * fg + clampi(fx, 0, fg - 1)
			if vis[fi] == 0:
				if fog[fi] == 0:
					c = Color(0.05, 0.07, 0.08)
				else:
					c = c.darkened(0.55)
			img.set_pixel(x, z, c)
	# Supply fields
	for s in world.terrain.supplies:
		_draw_minimap_dot(img, n, s["cell"], Color(1.0, 0.83, 0.4), 1)
	# Buildings
	for b in world.buildings.values():
		var owner := int(b["owner"])
		if owner != my_player and not world.is_visible_to(my_player, b["pos"]):
			continue
		var col: Color = world.players[owner]["color"]
		var c2: Vector2i = world.nav.world_to_cell(b["pos"])
		var fp: Vector2i = b["footprint"]
		for dz in fp.y:
			for dx in fp.x:
				var px := clampi(c2.x - fp.x / 2 + dx, 0, n - 1)
				var pz := clampi(c2.y - fp.y / 2 + dz, 0, n - 1)
				img.set_pixel(px, pz, col)
	# Units
	for u in world.units.values():
		var owner2 := int(u["owner"])
		if owner2 != my_player and not world.is_visible_to(my_player, u["pos"]):
			continue
		var col2: Color = world.players[owner2]["color"]
		var uc: Vector2i = world.nav.world_to_cell(u["pos"])
		img.set_pixel(clampi(uc.x, 0, n - 1), clampi(uc.y, 0, n - 1), col2.lightened(0.2))
	if _minimap_texture == null:
		_minimap_texture = ImageTexture.create_from_image(img)
	else:
		_minimap_texture.update(img)
	var widget = _minimap
	if widget != null:
		widget.texture = _minimap_texture
		widget.ready_to_draw = true
		widget.cam_rect = _camera_view_rect(n)
		widget.queue_redraw()


## Convert the camera's ground footprint into minimap-local pixels.
func _camera_view_rect(n: int) -> Rect2:
	if _camera_rig == null or _minimap == null:
		return Rect2()
	var rig = _camera_rig
	var corners: Array[Vector3] = []
	var vp_size: Vector2 = get_viewport().get_visible_rect().size
	for sx in [0.0, 1.0]:
		for sy in [0.0, 1.0]:
			var sp: Vector2 = vp_size * Vector2(sx, sy)
			var g = rig.screen_to_ground(sp)
			if g != null:
				corners.append(g)
	if corners.size() < 4:
		return Rect2()
	var world_size: float = float(n) * 4.0
	var minp: Vector2 = Vector2(1e20, 1e20)
	var maxp: Vector2 = Vector2(-1e20, -1e20)
	for c in corners:
		var p: Vector2 = Vector2(c.x / world_size, c.z / world_size)
		minp = Vector2(minf(minp.x, p.x), minf(minp.y, p.y))
		maxp = Vector2(maxf(maxp.x, p.x), maxf(maxp.y, p.y))
	var r := Rect2(minp * _minimap.size, (maxp - minp) * _minimap.size)
	return r


func _draw_minimap_dot(img: Image, n: int, cell: Vector2i, color: Color, r: int) -> void:
	for dz in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var x := clampi(cell.x + dx, 0, n - 1)
			var z := clampi(cell.y + dz, 0, n - 1)
			img.set_pixel(x, z, color)


func _on_minimap_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			_minimap_click(mb.position)
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			_minimap_click(st.position)
	elif event is InputEventScreenDrag or event is InputEventMouseMotion:
		if event is InputEventScreenDrag or (event is InputEventMouseMotion and (event as InputEventMouseMotion).button_mask & MOUSE_BUTTON_MASK_LEFT):
			_minimap_click(event.position)


func _minimap_click(local: Vector2) -> void:
	var n: int = world.nav.size
	var cell := Vector2i(int(local.x / maxf(1.0, _minimap.size.x) * float(n)), int(local.y / maxf(1.0, _minimap.size.y) * float(n)))
	cell.x = clampi(cell.x, 0, n - 1)
	cell.y = clampi(cell.y, 0, n - 1)
	request_minimap.emit(cell)


## Minimap widget: paints the baked terrain/unit texture and the camera's
## current field of view on top of it.
class MinimapView:
	extends Control
	var texture: ImageTexture = null
	var cam_rect := Rect2()
	var ready_to_draw := false
	var frame_color := Color(1, 0.8, 0.4, 0.85)

	func _draw() -> void:
		var rect := Rect2(Vector2.ZERO, size)
		draw_rect(rect, Color(0.03, 0.05, 0.06))
		if texture != null:
			draw_texture_rect(texture, rect, false)
		else:
			# Before the first bake: a calm grid so the panel never looks broken.
			for i in range(1, 4):
				var f := float(i) / 4.0
				draw_line(Vector2(size.x * f, 0), Vector2(size.x * f, size.y), Color(1, 1, 1, 0.05), 1.0)
				draw_line(Vector2(0, size.y * f), Vector2(size.x, size.y * f), Color(1, 1, 1, 0.05), 1.0)
		if ready_to_draw and cam_rect.size.x > 0.0:
			draw_rect(cam_rect, frame_color, false, 1.0)
		draw_rect(rect, Color(0.24, 0.34, 0.38), false, 1.0)
