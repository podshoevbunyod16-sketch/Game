extends RefCounted
## Shared visual language for the interface: brushed-metal plates, thin gold
## and cyan edging, stencilled type. Built entirely from StyleBoxFlat / shaders
## so there are no bitmap UI assets to ship or scale badly on phones.
##
## Palette:
##   steel deep   #0d1518   panels       #16232a
##   steel light  #22343d   gold         #ffcb68
##   cyan         #59e8ff   hostile      #ff5d6c  friendly #77e0a8

const STEEL_DEEP := Color("0b1114")
const STEEL := Color("141f25")
const STEEL_LIGHT := Color("22343d")
const STEEL_EDGE := Color("3c5560")
const GOLD := Color("ffcb68")
const GOLD_DIM := Color("a98338")
const CYAN := Color("59e8ff")
const CYAN_DIM := Color("2f7c8d")
const HOSTILE := Color("ff5d6c")
const FRIENDLY := Color("77e0a8")
const TEXT := Color("e8eef0")
const TEXT_DIM := Color("9fb4bd")
const TEXT_MUTED := Color("6f8791")

static var _theme: Theme
static var _font: Font
static var _font_bold: Font


static func font() -> Font:
	if _font != null:
		return _font
	var f := FontFile.new()
	if ResourceLoader.exists("res://assets/fonts/russo.ttf"):
		_font = load("res://assets/fonts/russo.ttf")
	else:
		_font = ThemeDB.fallback_font
	return _font


static func body_font() -> Font:
	if _font_bold != null:
		return _font_bold
	if ResourceLoader.exists("res://assets/fonts/NotoSans-Regular.ttf"):
		_font_bold = load("res://assets/fonts/NotoSans-Regular.ttf")
	else:
		_font_bold = ThemeDB.fallback_font
	return _font_bold


static func get_theme() -> Theme:
	if _theme != null:
		return _theme
	var t := Theme.new()
	t.default_font = body_font()
	t.default_font_size = 15

	var panel := StyleBoxFlat.new()
	panel.bg_color = Color(STEEL.r, STEEL.g, STEEL.b, 0.94)
	panel.border_color = STEEL_EDGE
	panel.set_border_width_all(1)
	panel.corner_radius_top_left = 2
	panel.corner_radius_top_right = 2
	panel.corner_radius_bottom_left = 2
	panel.corner_radius_bottom_right = 2
	panel.shadow_color = Color(0, 0, 0, 0.45)
	panel.shadow_size = 6
	t.set_stylebox("panel", "PanelContainer", panel)
	t.set_stylebox("panel", "Panel", panel)

	var panel_deep := panel.duplicate() as StyleBoxFlat
	panel_deep.bg_color = Color(STEEL_DEEP.r, STEEL_DEEP.g, STEEL_DEEP.b, 0.96)
	t.set_stylebox("panel", "PanelContainer", panel)

	# Buttons: dark steel with a gold-accented hover and pressed states.
	var bn := StyleBoxFlat.new()
	bn.bg_color = Color(STEEL_LIGHT.r, STEEL_LIGHT.g, STEEL_LIGHT.b, 0.92)
	bn.border_color = Color(STEEL_EDGE.r, STEEL_EDGE.g, STEEL_EDGE.b, 1.0)
	bn.set_border_width_all(1)
	bn.corner_radius_top_left = 2
	bn.corner_radius_top_right = 2
	bn.corner_radius_bottom_left = 2
	bn.corner_radius_bottom_right = 2
	bn.content_margin_left = 8
	bn.content_margin_right = 8
	bn.content_margin_top = 6
	bn.content_margin_bottom = 6
	t.set_stylebox("normal", "Button", bn)
	var bh := bn.duplicate() as StyleBoxFlat
	bh.bg_color = Color(0.22, 0.34, 0.4, 0.98)
	bh.border_color = GOLD
	t.set_stylebox("hover", "Button", bh)
	var bp := bn.duplicate() as StyleBoxFlat
	bp.bg_color = Color(0.32, 0.26, 0.13, 1.0)
	bp.border_color = GOLD
	t.set_stylebox("pressed", "Button", bp)
	var bd := bn.duplicate() as StyleBoxFlat
	bd.bg_color = Color(0.07, 0.1, 0.11, 0.8)
	bd.border_color = Color(0.3, 0.36, 0.38, 0.6)
	t.set_stylebox("disabled", "Button", bd)
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_hover_color", "Button", Color("fff6dd"))
	t.set_color("font_pressed_color", "Button", GOLD)
	t.set_color("font_disabled_color", "Button", TEXT_MUTED)
	t.set_font("font", "Button", body_font())
	t.set_font_size("font_size", "Button", 15)

	# Labels.
	t.set_color("font_color", "Label", TEXT)
	t.set_color("font_shadow_color", "Label", Color(0, 0, 0, 0.65))
	t.set_constant("shadow_offset_x", "Label", 1)
	t.set_constant("shadow_offset_y", "Label", 1)
	t.set_font("font", "Label", body_font())
	t.set_font_size("font_size", "Label", 15)

	# Progress bars (build / production progress).
	var pbg := StyleBoxFlat.new()
	pbg.bg_color = Color(0.03, 0.06, 0.07, 0.9)
	pbg.border_color = Color(0.2, 0.3, 0.34, 1.0)
	pbg.set_border_width_all(1)
	pbg.content_margin_top = 0
	pbg.content_margin_bottom = 0
	t.set_stylebox("background", "ProgressBar", pbg)
	var pfg := StyleBoxFlat.new()
	pfg.bg_color = CYAN
	pfg.border_color = CYAN.lightened(0.2)
	pfg.set_border_width_all(0)
	t.set_stylebox("fill", "ProgressBar", pfg)
	t.set_color("font_color", "ProgressBar", TEXT)
	t.set_font_size("font_size", "ProgressBar", 11)

	# Scroll containers.
	var grabber := StyleBoxFlat.new()
	grabber.bg_color = Color(CYAN_DIM.r, CYAN_DIM.g, CYAN_DIM.b, 0.7)
	grabber.corner_radius_top_left = 2
	grabber.corner_radius_top_right = 2
	grabber.corner_radius_bottom_left = 2
	grabber.corner_radius_bottom_right = 2
	t.set_stylebox("grabber", "VScrollBar", grabber)
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.04, 0.07, 0.08, 0.7)
	t.set_stylebox("scroll", "VScrollBar", track)
	t.set_stylebox("grabber", "HScrollBar", grabber)
	t.set_stylebox("scroll", "HScrollBar", track)

	# OptionButton / popups.
	var popup := StyleBoxFlat.new()
	popup.bg_color = Color(0.05, 0.09, 0.1, 0.98)
	popup.border_color = STEEL_EDGE
	popup.set_border_width_all(1)
	t.set_stylebox("panel", "PopupMenu", popup)
	t.set_stylebox("panel", "OptionButton", bn)
	t.set_color("font_color", "OptionButton", TEXT)

	# Tooltips.
	var tip := StyleBoxFlat.new()
	tip.bg_color = Color(0.02, 0.05, 0.06, 0.97)
	tip.border_color = GOLD_DIM
	tip.set_border_width_all(1)
	tip.content_margin_left = 8
	tip.content_margin_right = 8
	tip.content_margin_top = 6
	tip.content_margin_bottom = 6
	t.set_stylebox("panel", "TooltipPanel", tip)
	t.set_color("font_color", "TooltipLabel", TEXT)

	_theme = t
	return t


static func accent_stylebox(color: Color, thickness: int = 2) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0)
	sb.border_color = color
	sb.set_border_width_all(thickness)
	sb.corner_radius_top_left = 2
	sb.corner_radius_top_right = 2
	sb.corner_radius_bottom_left = 2
	sb.corner_radius_bottom_right = 2
	return sb


static func panel_stylebox(bg: Color, edge: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = edge
	sb.set_border_width_all(1)
	sb.corner_radius_top_left = 2
	sb.corner_radius_top_right = 2
	sb.corner_radius_bottom_left = 2
	sb.corner_radius_bottom_right = 2
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	return sb


static func style_label(l: Label, size: int, color: Color = TEXT, use_title_font: bool = false) -> Label:
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if use_title_font:
		l.add_theme_font_override("font", font())
	return l


static func grid_background() -> Control:
	# A subtle tactical grid drawn with a shader-free 1px repeat is overkill;
	# instead a ColorRect with a lightweight grid shader keeps base panels
	# from reading as flat blocks.
	var rect := ColorRect.new()
	rect.color = Color(0.03, 0.06, 0.07, 0.9)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect
