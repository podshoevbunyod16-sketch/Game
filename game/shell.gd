extends Node
## Application shell: main menu, skirmish setup, match lifecycle and return to
## menu. Also sports the faction/crest artwork drawn procedurally, so the
## whole front-end works without external images.

const Theme2 := preload("res://game/ui/rts_theme.gd")
const GameData := preload("res://game/core/game_data.gd")
const Icons := preload("res://game/view/fx_textures.gd")
const MatchScript := preload("res://game/match.gd")

var _ui: CanvasLayer
var _menu_root: Control
var _match: Node = null
var _setup: Dictionary = {
	"faction": "usa",
	"opponent": "china",
	"map": "dunes",
	"difficulty": "normal",
	"starting_credits": 5000,
	"players": 2,
}


func _ready() -> void:
	_ui = CanvasLayer.new()
	_ui.layer = 5
	add_child(_ui)
	_setup = {
		"faction": GameState.last_faction,
		"opponent": "china" if GameState.last_faction != "china" else "usa",
		"map": GameState.last_map,
		"difficulty": GameState.last_difficulty,
		"starting_credits": 5000,
		"players": 2,
	}


func show_menu(auto_start: bool = false) -> void:
	_clear_menu()
	_build_background()
	_build_menu()
	if auto_start:
		start_match()


func _clear_menu() -> void:
	if _menu_root != null:
		_menu_root.queue_free()
		_menu_root = null


func _build_background() -> void:
	# A procedural desert diorama behind the menu: sky gradient, sun, dunes and
	# a few silhouetted structures. Cheap and infinitely scalable.
	_menu_root = Control.new()
	_menu_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_menu_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(_menu_root)
	var bg := SkyBackground.new()
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# A plain Control has no size until it is inside a laid-out parent; pin it
	# to the viewport so the procedural backdrop actually has an area to draw in.
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_menu_root.add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.size = bg.get_parent_area_size() if bg.size == Vector2.ZERO else bg.size


func _build_menu() -> void:
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_top", 22)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_bottom", 20)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_menu_root.add_child(margin)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(v)
	# Title
	var title := Theme2.style_label(Label.new(), 40, Theme2.GOLD, true)
	title.text = "OPERATION"
	v.add_child(title)
	var title2 := Theme2.style_label(Label.new(), 46, Theme2.TEXT, true)
	title2.text = "SANDSTORM"
	v.add_child(title2)
	var sub := Theme2.style_label(Label.new(), 14, Theme2.TEXT_DIM)
	sub.text = "A DESERT REAL-TIME STRATEGY GAME · THREE FACTIONS · FULL CAMPAIGN OF ONE SKIRMISH AT A TIME"
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub.custom_minimum_size = Vector2(minf(760, 90), 0)
	sub.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	v.add_child(sub)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 8)
	v.add_child(gap)

	# Main buttons
	var btns := HBoxContainer.new()
	btns.add_theme_constant_override("separation", 8)
	btns.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	v.add_child(btns)
	var skirmish := _big_button("SKIRMISH", "storm", Theme2.GOLD)
	skirmish.custom_minimum_size = Vector2(220, 66)
	skirmish.pressed.connect(_open_setup)
	btns.add_child(skirmish)
	var quick := _big_button("QUICK 1v1", "tank", Theme2.CYAN)
	quick.custom_minimum_size = Vector2(180, 66)
	quick.pressed.connect(func() -> void: start_match())
	btns.add_child(quick)
	var controls := _big_button("CONTROLS", "command", Theme2.TEXT_DIM)
	controls.custom_minimum_size = Vector2(160, 66)
	controls.pressed.connect(_show_controls)
	btns.add_child(controls)

	# Setup sheet (collapsible region below)
	var setup = _build_setup_panel()
	setup.visible = false
	v.add_child(setup)
	_setup_panel = setup

	var version := Theme2.style_label(Label.new(), 11, Theme2.TEXT_MUTED)
	version.text = "v2.0 — Godot 4.x · three factions · skirmish AI · touch + mouse"
	v.add_child(version)


var _setup_panel: Control
var _faction_buttons: Dictionary = {}
var _difficulty_buttons: Dictionary = {}
var _map_buttons: Dictionary = {}
var _credits_buttons: Dictionary = {}
var _setup_height_hint := 380.0


func _build_setup_panel() -> Control:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", Theme2.panel_stylebox(Color(0.04, 0.07, 0.08, 0.94), Theme2.GOLD_DIM))
	panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_bottom", 12)
	panel.add_child(margin)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	margin.add_child(v)
	var title := Theme2.style_label(Label.new(), 18, Theme2.GOLD, true)
	title.text = "SKIRMISH SETUP"
	v.add_child(title)
	# Faction
	v.add_child(_section_label("YOUR FACTION"))
	var faction_row := HBoxContainer.new()
	faction_row.add_theme_constant_override("separation", 8)
	v.add_child(faction_row)
	for fid in ["usa", "china", "gla"]:
		_faction_buttons[fid] = _faction_card(fid)
		faction_row.add_child(_faction_buttons[fid])
	# Enemy faction
	v.add_child(_section_label("OPPONENT"))
	var enemy_row := HBoxContainer.new()
	enemy_row.add_theme_constant_override("separation", 6)
	v.add_child(enemy_row)
	for fid2 in ["usa", "china", "gla"]:
		var b := Button.new()
		b.text = String(GameData.FACTIONS[fid2]["short"])
		b.custom_minimum_size = Vector2(110, 40)
		b.focus_mode = Control.FOCUS_NONE
		b.toggle_mode = true
		b.add_theme_color_override("font_color", GameData.FACTIONS[fid2]["primary_color"])
		var efid: String = fid2
		b.pressed.connect(func() -> void:
			_setup["opponent"] = efid
			_refresh_setup_buttons())
		b.set_meta("fid", fid2)
		enemy_row.add_child(b)
		_enemy_buttons[fid2] = b
	# Difficulty + map
	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 18)
	v.add_child(row2)
	var diff_col := VBoxContainer.new()
	row2.add_child(diff_col)
	diff_col.add_child(_section_label("DIFFICULTY"))
	var diff_row := HBoxContainer.new()
	diff_row.add_theme_constant_override("separation", 6)
	diff_col.add_child(diff_row)
	for did in ["easy", "normal", "hard", "brutal"]:
		var b2 := Button.new()
		b2.text = String(GameData.DIFFICULTY[did]["name"]).to_upper()
		b2.custom_minimum_size = Vector2(88, 40)
		b2.focus_mode = Control.FOCUS_NONE
		b2.toggle_mode = true
		var dd: String = did
		b2.pressed.connect(func() -> void:
			_setup["difficulty"] = dd
			_refresh_setup_buttons())
		diff_row.add_child(b2)
		_difficulty_buttons[did] = b2
	var map_col := VBoxContainer.new()
	row2.add_child(map_col)
	map_col.add_child(_section_label("BATTLEFIELD"))
	var map_row := HBoxContainer.new()
	map_row.add_theme_constant_override("separation", 6)
	map_col.add_child(map_row)
	for mid in ["dunes", "highway", "canyon"]:
		var b3 := Button.new()
		b3.text = String(GameData.MAPS[mid]["name"]).to_upper()
		b3.custom_minimum_size = Vector2(132, 40)
		b3.focus_mode = Control.FOCUS_NONE
		b3.toggle_mode = true
		var mm: String = mid
		b3.pressed.connect(func() -> void:
			_setup["map"] = mm
			_refresh_setup_buttons())
		map_row.add_child(b3)
		_map_buttons[mid] = b3
	# Credits
	v.add_child(_section_label("STARTING FUNDS"))
	var cred_row := HBoxContainer.new()
	cred_row.add_theme_constant_override("separation", 6)
	v.add_child(cred_row)
	for c in [3000, 5000, 8000, 12000]:
		var b4 := Button.new()
		b4.text = "$%d" % c
		b4.custom_minimum_size = Vector2(96, 40)
		b4.focus_mode = Control.FOCUS_NONE
		b4.toggle_mode = true
		var cv: int = c
		b4.pressed.connect(func() -> void:
			_setup["starting_credits"] = cv
			_refresh_setup_buttons())
		cred_row.add_child(b4)
		_credits_buttons[c] = b4
	var map_desc := Theme2.style_label(Label.new(), 12, Theme2.TEXT_DIM)
	map_desc.text = "Maps are procedurally generated, destructible battlefields. Every match uses a fresh seed."
	map_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(map_desc)
	var launch_row := HBoxContainer.new()
	launch_row.add_theme_constant_override("separation", 8)
	v.add_child(launch_row)
	var start := _big_button("DEPLOY", "attack", Theme2.GOLD)
	start.custom_minimum_size = Vector2(220, 58)
	start.pressed.connect(func() -> void: start_match())
	launch_row.add_child(start)
	var close := _big_button("BACK", "stop", Theme2.TEXT_DIM)
	close.custom_minimum_size = Vector2(120, 58)
	close.pressed.connect(func() -> void: _setup_panel.visible = false)
	launch_row.add_child(close)
	_refresh_setup_buttons()
	return panel


var _enemy_buttons: Dictionary = {}


func _section_label(text: String) -> Label:
	var l := Theme2.style_label(Label.new(), 11, Theme2.TEXT_MUTED, true)
	l.text = text
	return l


func _faction_card(fid: String) -> Button:
	var f: Dictionary = GameData.FACTIONS[fid]
	var b := Button.new()
	b.custom_minimum_size = Vector2(220, 118)
	b.focus_mode = Control.FOCUS_NONE
	b.toggle_mode = true
	b.add_theme_stylebox_override("normal", Theme2.panel_stylebox(Color(0.06, 0.1, 0.12, 0.95), Theme2.STEEL_EDGE))
	b.add_theme_stylebox_override("hover", Theme2.panel_stylebox(Color(0.1, 0.16, 0.19, 1.0), f["primary_color"]))
	b.add_theme_stylebox_override("pressed", Theme2.panel_stylebox(Color(0.14, 0.12, 0.08, 1.0), Theme2.GOLD))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 10
	v.offset_top = 8
	v.offset_right = -10
	v.offset_bottom = -8
	v.add_theme_constant_override("separation", 2)
	b.add_child(v)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var chip := ColorRect.new()
	chip.color = f["primary_color"]
	chip.custom_minimum_size = Vector2(8, 22)
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(chip)
	var name := Label.new()
	name.text = String(f["short"])
	name.add_theme_font_override("font", Theme2.font())
	name.add_theme_font_size_override("font_size", 22)
	name.add_theme_color_override("font_color", f["primary_color"])
	name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(name)
	v.add_child(row)
	var tag := Label.new()
	tag.text = "%s · %s" % [String(f["name"]), String(f["doctrine"])]
	tag.add_theme_font_size_override("font_size", 11)
	tag.add_theme_color_override("font_color", Theme2.TEXT_MUTED)
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(tag)
	var blurb := Label.new()
	blurb.text = String(f["blurb"])
	blurb.add_theme_font_size_override("font_size", 11)
	blurb.add_theme_color_override("font_color", Theme2.TEXT_DIM)
	blurb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	blurb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(blurb)
	b.pressed.connect(func() -> void:
		_setup["faction"] = fid
		if _setup["opponent"] == fid:
			_setup["opponent"] = "china" if fid != "china" else "usa"
		_refresh_setup_buttons())
	b.set_meta("fid", fid)
	return b


func _refresh_setup_buttons() -> void:
	for fid in _faction_buttons:
		var b: Button = _faction_buttons[fid]
		b.button_pressed = (String(_setup["faction"]) == fid)
		b.modulate = Color(1, 1, 1, 1) if b.button_pressed else Color(0.82, 0.86, 0.88, 0.9)
	for fid2 in _enemy_buttons:
		var bb: Button = _enemy_buttons[fid2]
		bb.button_pressed = (String(_setup["opponent"]) == fid2)
	for did in _difficulty_buttons:
		_difficulty_buttons[did].button_pressed = (String(_setup["difficulty"]) == did)
	for mid in _map_buttons:
		_map_buttons[mid].button_pressed = (String(_setup["map"]) == mid)
	for c in _credits_buttons:
		_credits_buttons[c].button_pressed = int(_setup["starting_credits"]) == int(c)


func _open_setup() -> void:
	if _setup_panel != null:
		_setup_panel.visible = true
		_refresh_setup_buttons()


func _show_controls() -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", Theme2.panel_stylebox(Color(0.03, 0.06, 0.07, 0.98), Theme2.CYAN))
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_ui.add_child(panel)
	var v := VBoxContainer.new()
	v.custom_minimum_size = Vector2(500, 0)
	v.add_theme_constant_override("separation", 6)
	panel.add_child(v)
	var title := Theme2.style_label(Label.new(), 20, Theme2.CYAN, true)
	title.text = "CONTROLS"
	v.add_child(title)
	var text := Theme2.style_label(Label.new(), 12, Theme2.TEXT)
	text.text = """TOUCH
  Tap a unit to select it (all nearby identical units join).
  Tap empty ground with units selected to move.
  Tap an enemy with units selected to attack.
  Drag on the ground to box-select. Long-press ground = attack-move.
  Two fingers drag to pan the camera; pinch to zoom.
  The command deck at the bottom builds, produces and orders.
  Minimap: tap to jump; with units selected it also issues a move.

MOUSE AND KEYBOARD
  Left-click / drag: select. Right-click: move / attack / harvest.
  Right-drag or screen edge: pan. Wheel: zoom. Middle-drag: rotate.
  WASD or arrows: pan.  Q/E: rotate.  Z/X: zoom.  Esc: menu.
  Ctrl+A: select your whole army.

OBJECTIVE
  Destroy the enemy Command Center. Lose yours and the match is over.
  Keep power positive, harvest supplies with trucks, and build an army."""
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(text)
	var close := _big_button("UNDERSTOOD", "stop", Theme2.CYAN)
	close.custom_minimum_size = Vector2(0, 44)
	close.pressed.connect(func() -> void: panel.queue_free())
	v.add_child(close)
	panel.position = (get_viewport().get_visible_rect().size - Vector2(520, 560)) * 0.5


func _big_button(text: String, icon: String, color: Color) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_stylebox_override("normal", Theme2.panel_stylebox(Color(0.05, 0.09, 0.1, 0.94), color.darkened(0.35)))
	b.add_theme_stylebox_override("hover", Theme2.panel_stylebox(Color(0.1, 0.16, 0.19, 1.0), color))
	b.add_theme_stylebox_override("pressed", Theme2.panel_stylebox(Color(0.18, 0.15, 0.08, 1.0), color))
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_override("font", Theme2.font())
	lbl.add_theme_font_size_override("font_size", 18)
	lbl.add_theme_color_override("font_color", color)
	lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(lbl)
	return b


# ===========================================================================
# MATCH LIFECYCLE
# ===========================================================================
func start_match(overrides: Dictionary = {}) -> void:
	if _match != null:
		_match.queue_free()
		_match = null
	var cfg := _setup.duplicate()
	for k in overrides:
		cfg[k] = overrides[k]
	GameState.last_faction = String(cfg["faction"])
	GameState.last_map = String(cfg["map"])
	GameState.last_difficulty = String(cfg["difficulty"])
	GameState.save()
	var factions := [String(cfg["faction"]), String(cfg["opponent"])]
	# Terrain must be generated to find the plausible player count; 1v1 is the
	# default. The world deals with 2 human/AI slots.
	var match_cfg := {
		"players": 2,
		"human_players": [0],
		"factions": factions,
		"map": String(cfg["map"]),
		"difficulty": String(cfg["difficulty"]),
		"starting_credits": int(cfg["starting_credits"]),
		"seed": int(Time.get_unix_time_from_system()) ^ (randi() & 0xffff),
		"auto_start": true,
		"unit_limit": 48,
	}
	# Multiplayer-ish skirmish: 2v2 when the map has four starts and the player
	# asked for a "large battle" via the setup player count.
	if int(cfg.get("players", 2)) > 2:
		match_cfg["players"] = int(cfg["players"])
		match_cfg["factions"] = factions.duplicate()
		while match_cfg["factions"].size() < int(cfg["players"]):
			match_cfg["factions"].append(["usa", "china", "gla"][int(match_cfg["factions"].size()) % 3])
		match_cfg["human_players"] = [0]
	_clear_menu()
	if _menu_root != null:
		_menu_root = null
	_match = MatchScript.new()
	_match.setup(match_cfg)
	add_child(_match)
	_match.exit_to_menu.connect(_on_exit_to_menu)
	_match.restart_requested.connect(func() -> void: start_match())


func _on_exit_to_menu() -> void:
	if _match != null:
		_match.queue_free()
		_match = null
	show_menu()


# ---------------------------------------------------------------------------
# Procedural menu backdrop
# ---------------------------------------------------------------------------
class SkyBackground:
	extends Control
	var t := 0.0

	func _process(delta: float) -> void:
		t += delta
		queue_redraw()

	func _draw() -> void:
		var size := get_rect().size
		# Sky gradient bands.
		var top := Color(0.16, 0.24, 0.32)
		var mid := Color(0.55, 0.5, 0.42)
		var low := Color(0.86, 0.62, 0.36)
		var bands := 48
		for i in bands:
			var f := float(i) / float(bands)
			var c: Color
			if f < 0.55:
				c = top.lerp(mid, f / 0.55)
			else:
				c = mid.lerp(low, (f - 0.55) / 0.45)
			draw_rect(Rect2(0, size.y * f, size.x, size.y / float(bands) + 1.0), c)
		# Sun.
		var sun := Vector2(size.x * 0.78, size.y * 0.42)
		for i in 8:
			var r := 90.0 - float(i) * 10.0
			draw_circle(sun, r, Color(1.0, 0.85, 0.55, 0.05 + float(i) * 0.012))
		draw_circle(sun, 34.0, Color(1.0, 0.93, 0.75, 0.9))
		# Distant dunes as stacked parabolas.
		var horizon := size.y * 0.62
		for layer in 4:
			var col := Color(0.62, 0.47, 0.33).darkened(0.06 * float(layer))
			var pts := PackedVector2Array()
			pts.append(Vector2(0, size.y))
			for x in range(0, int(size.x) + 16, 16):
				var fx := float(x) / size.x
				var h := sin(fx * (3.0 + float(layer)) + float(layer) * 1.7 + t * 0.02) * 22.0
				h += sin(fx * (7.0 + float(layer) * 2.0)) * 8.0
				pts.append(Vector2(float(x), horizon + float(layer) * 42.0 - h))
			pts.append(Vector2(size.x, size.y))
			draw_colored_polygon(pts, col)
		# A few silhouette structures and palm shapes to sell the war zone.
		_draw_silhouette(Vector2(size.x * 0.12, horizon + 40.0), 1.0, Color(0.09, 0.08, 0.08, 0.85))
		_draw_silhouette(Vector2(size.x * 0.3, horizon + 58.0), 0.75, Color(0.11, 0.09, 0.08, 0.8))
		_draw_palm(Vector2(size.x * 0.88, horizon + 90.0), 1.2, Color(0.06, 0.07, 0.05, 0.9))
		_draw_palm(Vector2(size.x * 0.95, horizon + 110.0), 0.9, Color(0.06, 0.07, 0.05, 0.9))
		# Smoke plumes drifting.
		for i in 3:
			var base := Vector2(size.x * (0.2 + float(i) * 0.25), horizon + 20.0 + float(i) * 8.0)
			for j in 9:
				var p := base + Vector2(sin(t * 0.2 + float(j)) * 8.0 + float(j) * 6.0, -float(j) * 16.0)
				draw_circle(p, 12.0 + float(j) * 3.0, Color(0.3, 0.28, 0.26, 0.06))

	func _draw_silhouette(base: Vector2, scale: float, col: Color) -> void:
		draw_rect(Rect2(base.x - 18.0 * scale, base.y - 40.0 * scale, 36.0 * scale, 40.0 * scale), col)
		draw_rect(Rect2(base.x - 26.0 * scale, base.y - 58.0 * scale, 52.0 * scale, 20.0 * scale), col)
		draw_line(base + Vector2(-30 * scale, -46 * scale), base + Vector2(-30 * scale, -78 * scale), col, 2.0 * scale)
		draw_line(base + Vector2(30 * scale, -46 * scale), base + Vector2(30 * scale, -78 * scale), col, 2.0 * scale)

	func _draw_palm(base: Vector2, scale: float, col: Color) -> void:
		draw_line(base, base + Vector2(2 * scale, -34 * scale), col, 3.0 * scale)
		for i in 5:
			var a := -PI * 0.5 + (float(i) - 2.0) * 0.55
			var tip := base + Vector2(2 * scale, -34 * scale) + Vector2(cos(a), sin(a)) * 20.0 * scale
			draw_line(base + Vector2(2 * scale, -34 * scale), tip, col, 2.0 * scale)
