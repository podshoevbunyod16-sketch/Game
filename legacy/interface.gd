extends Node

const Art = preload("res://art.gd")
const Glyph = preload("res://symbol.gd")
const OfficerCard = preload("res://officer_card.gd")
const Plate = preload("res://plate.gd")
const VIGNETTE = preload("res://vignette.gdshader")
var g
var hud: CanvasLayer
var overlay: CanvasLayer
var face: Control
var menu: Control
var portrait: bool=false
var small: bool=false
var short_bar: bool=false
var helping: bool=false
var deck_height: float=132
var left_width: float
var top_left: Control
var top_right: Control
var radio_panel: Control
var radio: Label
var orders: Label
var clock: Label
var threat: Label
var tier
var funds: Label
var rate: Label
var supply: Label
var group_title: Label
var last_draw: float = -1.0
var shop: Label
var queue: Label
var progress
var hint_box: Control
var hint_label: Label
var draw_box
var radar
var command_buttons: Dictionary={}
var captions: Dictionary={}
var icons: Dictionary={}
var buy_row: Control
var build_row: Control
var tech_row: Control
var research_row: Control
var research_status: Dictionary = {}
var hacker_row: Control
var hacker_status: Dictionary = {}
var skill_face: TextureRect
var skill_name: Label
var skill_status: Label
var speed_label: Label
var rocket_button: Button
var rocket_status: Label
var officers: Array[Button] = []
var enemy_caption: Label
var settings_captions: Dictionary = {}
var profile_art: TextureRect
var profile_title: Label
var trait_line: Label
var ability_line: Label
var unit_line: Label
var strike_bar
var full: Vector2

func _add(parent: Node,obj, block: bool=false):
	if obj is Control and not block: obj.mouse_filter=Control.MOUSE_FILTER_IGNORE
	parent.add_child(obj)
	return obj

func _fill(parent: Node) -> Control:
	var c: Control=_add(parent,Control.new())
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return c

func _pad(parent: Node, left: int,top: int,right: int,bottom: int) -> MarginContainer:
	var m: MarginContainer=_add(parent,MarginContainer.new())
	m.add_theme_constant_override("margin_left",left)
	m.add_theme_constant_override("margin_top",top)
	m.add_theme_constant_override("margin_right",right)
	m.add_theme_constant_override("margin_bottom",bottom)
	return m

func _v(parent: Node,gap: int=0) -> VBoxContainer:
	var v: VBoxContainer=_add(parent,VBoxContainer.new())
	v.add_theme_constant_override("separation",gap)
	return v

func _h(parent: Node,gap: int=0) -> HBoxContainer:
	var h: HBoxContainer=_add(parent,HBoxContainer.new())
	h.add_theme_constant_override("separation",gap)
	h.alignment=BoxContainer.ALIGNMENT_CENTER
	return h

func _flex(p: Node) -> Control:
	var f: Control=_add(p,Control.new())
	f.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	f.size_flags_vertical=Control.SIZE_EXPAND_FILL
	return f

func _gap(p: Node,x: float,y: float) -> void:
	var f: Control=_add(p,Control.new())
	f.custom_minimum_size=Vector2(x,y)

func _plate(p: Node,style: String,x: int,y: int,accent: Color=Art.BLUE) -> PanelContainer:
	var plate=Plate.new()
	plate.setup(style,x,y,accent)
	_add(p,plate)
	return plate

func _text(p: Node,t: String,px: int,col: Color=Art.WHITE,header: bool=true,align: HorizontalAlignment=HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l: Label=_add(p,Label.new())
	l.text=t
	l.add_theme_font_override("font",Art.bold if header else Art.BODY)
	l.add_theme_font_size_override("font_size",px)
	l.add_theme_color_override("font_color",col)
	l.add_theme_constant_override("line_spacing",1)
	l.horizontal_alignment=align
	l.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	return l

func _wrap(p: Node,caption: String,px: int,col: Color,width: float,align: HorizontalAlignment=HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var label: Label=_text(p,caption,px,col,false,align)
	label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x=width
	return label

func _icon(p: Node,what: String,dim: float,color: Color=Art.ICE,high: float=-1):
	var i=Glyph.new()
	i.g=g
	i.setup(what,color,dim,dim if high<0 else high)
	_add(p,i,what=="map")
	return i

func _style(bg: Color,edge: Color,corners: int,margin: float,depth: int) -> StyleBoxFlat:
	var st: StyleBoxFlat=StyleBoxFlat.new()
	st.bg_color=bg
	st.border_color=edge
	st.set_border_width_all(1)
	st.border_width_bottom=depth
	st.set_corner_radius_all(corners)
	st.set_content_margin_all(margin)
	st.anti_aliasing=true
	return st

func _base_button(p: Node,action: String,w: float,h: float,style: String="iron") -> Button:
	var b: Button=_add(p,Button.new(),true)
	b.custom_minimum_size=Vector2(w,h)
	b.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	b.focus_mode=Control.FOCUS_NONE
	var prim: bool=style=="primary"
	var steel: Color=Color("142935ed")
	var line: Color=Color("3e6575")
	if style=="title":
		steel=Color("07151ee6")
		line=Color("80b7c8ad")
	elif style=="action":
		steel=Color("0d3544f5")
		line=Color("258caa")
	elif style=="air":
		steel=Color("2b2d28f5")
		line=Color("ac8c50")
	elif style=="shop":
		steel=Color("11232e")
		line=Color("345363")
	var edge: Color=Art.GOLD if style=="air" else Art.ICE
	var rest: StyleBoxFlat=_style(Color("40ddf6") if prim else steel,Color("94f6ff") if prim else line,4,3,3 if prim else 2)
	var over: StyleBoxFlat=_style(Color("84efff") if prim else steel.lightened(0.115),Color.WHITE if prim else edge,4,3,3)
	var press: StyleBoxFlat=_style(Color("1da9bf") if prim else Color("061119"),edge,4,4,1)
	var off: StyleBoxFlat=_style(Color("0f1c25ac"),Color("233744"),4,3,1)
	rest.shadow_size=7 if prim else 2
	rest.shadow_color=Color(0.016,0.68,0.9,0.18) if prim else Color(0.0,0.01,0.023,0.39)
	over.shadow_size=6
	over.shadow_color=Color(edge,0.18)
	if prim:
		for sb in [rest,over,press,off]:
			sb.corner_radius_top_left=15
			sb.corner_radius_bottom_right=15
			sb.corner_detail=1
	b.add_theme_stylebox_override("normal",rest)
	b.add_theme_stylebox_override("hover",over)
	b.add_theme_stylebox_override("pressed",press)
	b.add_theme_stylebox_override("disabled",off)
	b.add_theme_stylebox_override("focus",press)
	b.pressed.connect(g.command.bind(action))
	return b

func _button(p: Node,action: String,caption: String,w: float,h: float,style: String="iron",symbol: String="",px: int=19) -> Button:
	var b: Button=_base_button(p,action,w,h,style)
	var main: bool=style=="primary"
	var row: HBoxContainer=_h(b,17 if main else 11)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if symbol!="" and not main: _icon(row,symbol,30 if caption=="" else 27,Art.WHITE if style=="title" else Art.ICE)
	if caption!="": _text(row,caption,px,Color("031821") if main else Art.WHITE)
	if symbol!="" and main: _icon(row,symbol,32,Color("03202b"))
	return b

func _shade(parent: Node,kind: int) -> void:
	var fog: ColorRect=_add(parent,ColorRect.new())
	fog.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var mat: ShaderMaterial=ShaderMaterial.new()
	mat.shader=VIGNETTE
	mat.set_shader_parameter("screen_kind",kind)
	fog.material=mat

func build(app) -> void:
	g=app
	if is_instance_valid(hud):
		hud.visible=false
		overlay.visible=false
		hud.queue_free()
		overlay.queue_free()
	full=g.view
	portrait=full.x/full.y<1.20
	small=full.x<1140
	short_bar=full.x<1040
	deck_height=211 if short_bar else 132
	hud=CanvasLayer.new()
	hud.layer=4
	add_child(hud)
	face=_fill(hud)
	overlay=CanvasLayer.new()
	overlay.layer=6
	add_child(overlay)
	menu=_fill(overlay)
	command_buttons.clear()
	captions.clear()
	icons.clear()
	_shade(face,0)
	draw_box=_icon(face,"drag",0)
	draw_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_mission()
	_resources()
	_deck()
	_hints()

func is_blocking(at: Vector2) -> bool:
	return at.y>full.y-deck_height or top_left.get_global_rect().has_point(at) or top_right.get_global_rect().has_point(at)

func _mission() -> void:
	var edge: int=14 if short_bar else 20
	left_width=350 if short_bar else 393
	var place: MarginContainer=_pad(face,edge,edge,0,0)
	place.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	var col: VBoxContainer=_v(place,11)
	top_left=_plate(col,"mission",17,11)
	top_left.custom_minimum_size.x=left_width
	top_left.mouse_filter=Control.MOUSE_FILTER_STOP
	var rows: VBoxContainer=_v(top_left,4)
	var mission: HBoxContainer=_h(rows,8)
	mission.alignment=BoxContainer.ALIGNMENT_BEGIN
	_icon(mission,"dot",20)
	_text(mission,"ОПЕРАЦИЯ  «ПЕСЧАНАЯ БУРЯ»",16 if short_bar else 18,Art.ICE)
	orders=_text(rows,"",17 if short_bar else 19,Art.WHITE,false)
	var bottom: HBoxContainer=_h(rows,7)
	_icon(bottom,"time",19)
	clock=_text(bottom,"06:40",19,Art.ICE)
	_flex(bottom)
	tier=_icon(bottom,"signal",19,Art.RED)
	threat=_text(bottom,"",15)
	_gap(bottom,5,0)
	radio_panel=_plate(col,"radio",15,10)
	radio=_wrap(radio_panel,"",16,Art.WHITE,left_width-33)

func _resources() -> void:
	var edge: int=14 if short_bar else 20
	var place: MarginContainer=_pad(face,0,edge,edge,0)
	place.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	place.grow_horizontal=Control.GROW_DIRECTION_BEGIN
	top_right=_v(place,8)
	var stats: HBoxContainer=_h(top_right,9)
	stats.alignment=BoxContainer.ALIGNMENT_END
	var plate: PanelContainer=_plate(stats,"plain",14 if short_bar else 18,6,Color("67acc1"))
	plate.custom_minimum_size=Vector2(218 if short_bar else 272,64)
	plate.mouse_filter=Control.MOUSE_FILTER_STOP
	var row: HBoxContainer=_h(plate,9)
	_icon(row,"cash",26 if short_bar else 31,Art.GOLD)
	var funds_box: VBoxContainer=_v(row,-2)
	funds_box.alignment=BoxContainer.ALIGNMENT_CENTER
	funds=_text(funds_box,"1 500",20 if short_bar else 23,Color("ffdc85"))
	rate=_text(funds_box,"+10 / с",14,Color("afdec4"),false)
	_flex(row)
	_icon(row,"group",26 if short_bar else 31)
	supply=_text(row,"6 / 24",17 if short_bar else 19)
	_button(stats,"pause","",64,64,"title","pause")
	var abilities: HBoxContainer=_h(top_right,7)
	abilities.alignment=BoxContainer.ALIGNMENT_END
	var skill: Button=_base_button(abilities,"power",143 if short_bar else 165,64,"action")
	var skill_row: HBoxContainer=_h(skill,6)
	skill_row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	skill_face=_picture(skill_row,g.ops.profile.portrait,46 if short_bar else 53,52)
	var details: VBoxContainer=_v(skill_row,1)
	details.alignment=BoxContainer.ALIGNMENT_CENTER
	skill_name=_text(details,"",16,Art.ICE)
	skill_status=_text(details,"",13,Art.WHITE)
	rocket_button=_base_button(abilities,"rocket",78 if short_bar else 94,64,"air")
	var rocket_col: VBoxContainer=_v(rocket_button,1)
	rocket_col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rocket_col.alignment=BoxContainer.ALIGNMENT_CENTER
	_picture(rocket_col,"comet",51,34)
	rocket_status=_text(rocket_col,"Ракета",14,Art.GOLD,true,HORIZONTAL_ALIGNMENT_CENTER)
	var speed: Button=_base_button(abilities,"speed",64,64,"title")
	var rate_box: VBoxContainer=_v(speed,0)
	rate_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rate_box.alignment=BoxContainer.ALIGNMENT_CENTER
	_icon(rate_box,"forward",21)
	speed_label=_text(rate_box,"",18,Art.WHITE,true,HORIZONTAL_ALIGNMENT_CENTER)

func _picture(parent: Node,key: String,w: float,h: float) -> TextureRect:
	var pic: TextureRect=_add(parent,TextureRect.new())
	pic.texture=Art.pic(key)
	pic.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	pic.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.custom_minimum_size=Vector2(w,h)
	pic.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	return pic

func _small_button(p: Node,key: String,caption: String,sign_name: String,color: Color=Art.ICE,style: String="iron") -> void:
	var large: bool=style!="iron" and not short_bar
	var b: Button=_base_button(p,key,(75 if small else 84) if large else 66,70 if short_bar else 75,style)
	b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var place: VBoxContainer=_v(b,4 if large else 3)
	place.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	place.alignment=BoxContainer.ALIGNMENT_CENTER
	var ic=_icon(place,sign_name,39 if large else 29,color)
	ic.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	var text: Label=_text(place,caption,14 if large and not small else 12,color if style!="iron" else Art.WHITE,true,HORIZONTAL_ALIGNMENT_CENTER)
	if key=="air":
		var margin: MarginContainer=_pad(b,12,0,12,5)
		margin.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		margin.grow_vertical=Control.GROW_DIRECTION_BEGIN
		strike_bar=_icon(margin,"progress",0,Art.GOLD,3)
	command_buttons[key]=b
	captions[key]=text
	icons[key]=ic

func _upgrade(p: Node,key: String) -> void:
	var compact: bool=not short_bar and full.x<1240
	var b: Button=_base_button(p,key,64 if g.Ops.BUILDINGS.size()>5 else 79,73,"shop")
	b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var pack: VBoxContainer=_v(b,1)
	pack.alignment=BoxContainer.ALIGNMENT_CENTER
	pack.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var line: HBoxContainer=_h(pack,4)
	var sprite: TextureRect=_picture(line,key,40 if compact else 54,45 if short_bar else 46)
	sprite.modulate=Color(1.21,1.24,1.29)
	var cost: VBoxContainer=_v(line,2)
	cost.alignment=BoxContainer.ALIGNMENT_CENTER
	_icon(cost,"cash",15,Art.GOLD)
	captions[key]=_text(cost,"",14,Art.GOLD,true,HORIZONTAL_ALIGNMENT_CENTER)
	var title: String = g.NAMES[key]
	if key=="comet": title="Рак. башня" if compact or short_bar else "Ракетная башня"
	_text(pack,title,12 if compact else 13,Art.WHITE,true,HORIZONTAL_ALIGNMENT_CENTER)
	command_buttons[key]=b

func _card(p: Node,key: String) -> void:
	var tiny: bool=small and not short_bar
	var b: Button=_base_button(p,key,94 if tiny else 124,73,"shop")
	b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var place: HBoxContainer=_h(b,5 if tiny else 7)
	place.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var icon: TextureRect=_add(place,TextureRect.new())
	icon.texture=Art.pic(key)
	icon.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	icon.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size=Vector2((34 if tiny else 47) if key=="inf" else (37 if tiny else 58),52)
	icon.modulate=Color(1.25,1.3,1.29)
	var labels: VBoxContainer=_v(place,4)
	labels.alignment=BoxContainer.ALIGNMENT_CENTER
	_text(labels,g.NAMES[key],12 if tiny else 14,Art.WHITE)
	var cost: HBoxContainer=_h(labels,4)
	cost.alignment=BoxContainer.ALIGNMENT_BEGIN
	_icon(cost,"cash",14,Art.GOLD)
	var l: Label=_text(cost,str(g.PRICE[key]),13 if tiny else 15,Art.GOLD)
	command_buttons[key]=b
	captions[key]=l

func _research_card(p: Node,key: String) -> void:
	var tech: Dictionary = g.Ops.TECHS[key]
	var b: Button = _base_button(p,key,112,73,"shop")
	var pack: VBoxContainer = _v(b,1)
	pack.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_text(pack,str(tech["name"]),11,Art.WHITE,true,HORIZONTAL_ALIGNMENT_CENTER)
	_text(pack,"$%d · %d с" % [int(tech["cost"]),int(tech["time"])],11,Art.GOLD,true,HORIZONTAL_ALIGNMENT_CENTER)
	var st: Label = _text(pack,"",11,Art.ICE,true,HORIZONTAL_ALIGNMENT_CENTER)
	research_status[key] = st
	command_buttons[key] = b

func _hacker_card(p: Node,key: String,title: String) -> void:
	var b: Button = _base_button(p,key,102,73,"shop")
	var pack: VBoxContainer = _v(b,1)
	pack.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_text(pack,title,11,Art.WHITE,true,HORIZONTAL_ALIGNMENT_CENTER)
	var st: Label = _text(pack,"",11,Art.GOLD,true,HORIZONTAL_ALIGNMENT_CENTER)
	hacker_status[key] = st
	command_buttons[key] = b

func _deck() -> void:
	var deck: PanelContainer=_plate(face,"deck",14 if small else 20,12)
	deck.mouse_filter=Control.MOUSE_FILTER_STOP
	deck.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	deck.grow_vertical=Control.GROW_DIRECTION_BEGIN
	deck.offset_top=-deck_height
	var row: HBoxContainer=_h(deck,13 if small else 16)
	var map_col: VBoxContainer=_v(row,7)
	map_col.alignment=BoxContainer.ALIGNMENT_CENTER
	radar=_icon(map_col,"map",154 if small else 174,Art.ICE,112 if short_bar else 106)
	if short_bar:
		group_title=_text(map_col,"",14,Art.ICE,true,HORIZONTAL_ALIGNMENT_CENTER)
	var commands: HBoxContainer
	var action_row: HBoxContainer
	var shop_col: VBoxContainer
	if short_bar:
		var two: VBoxContainer=_v(row,9)
		two.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		commands=_h(two,6)
		action_row=commands
		shop_col=_v(two,5)
	else:
		var col: VBoxContainer=_v(row,7)
		col.custom_minimum_size.x=213 if small else 223
		var info: HBoxContainer=_h(col,8)
		group_title=_text(info,"",15,Art.ICE)
		var ruleline=_icon(info,"divider",15,Color("3b5966"),2)
		ruleline.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		commands=_h(col,7)
		commands.size_flags_vertical=Control.SIZE_EXPAND_FILL
		shop_col=_v(row,7)
		action_row=_h(row,6)
		action_row.custom_minimum_size.x=238 if small else 270
	shop_col.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_small_button(commands,"all","ВСЕ","all")
	_small_button(commands,"stop","СТОП","stop")
	_small_button(commands,"home","БАЗА","base")
	_small_button(commands,"sell","ПРОДАТЬ","cash",Art.GOLD)
	_small_button(commands,"attackmove","АТАКА","forward",Art.RED)
	_small_button(commands,"hacker_menu","ХАКЕР","cash",Art.ICE)
	_small_button(commands,"nuke","ЯДЕРКА","forward",Art.RED)
	var head: HBoxContainer=_h(shop_col,9)
	shop=_text(head,"ПОДКРЕПЛЕНИЯ",14 if small else 15,Art.MUTED)
	progress=_icon(head,"progress",10,Art.BLUE,4)
	progress.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	progress.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	queue=_text(head,"",14,Art.ICE)
	buy_row=_h(shop_col,6 if small else 8)
	buy_row.size_flags_vertical=Control.SIZE_EXPAND_FILL
	build_row=_h(shop_col,6)
	build_row.size_flags_vertical=Control.SIZE_EXPAND_FILL
	tech_row=_h(shop_col,6)
	tech_row.size_flags_vertical=Control.SIZE_EXPAND_FILL
	research_row=ScrollContainer.new()
	_add(shop_col,research_row,true)
	research_row.custom_minimum_size.y=73
	research_row.size_flags_vertical=Control.SIZE_EXPAND_FILL
	var research_cards: HBoxContainer = _h(research_row,6)
	for key in g._research_available_keys(0): _research_card(research_cards,str(key))
	hacker_row=_h(shop_col,6)
	hacker_row.size_flags_vertical=Control.SIZE_EXPAND_FILL
	_hacker_card(hacker_row,"hack_upgrade","УЛУЧШИТЬ")
	_hacker_card(hacker_row,"hack_heist","ВЗЛОМ СЧЁТА")
	_hacker_card(hacker_row,"hack_steal","КРАЖА")
	_hacker_card(hacker_row,"hack_capture","ЗАХВАТ")
	_hacker_card(hacker_row,"hack_off","ВЫКЛ")
	for key in ["inf","tank","heli","harvester","hacker"]: _card(buy_row,key)
	for key in g.Ops.BUILDINGS: _upgrade(build_row,key)
	for key in g.Ops.ADVANCED: _upgrade(tech_row,key)
	_small_button(action_row,"build","СТРОИТЬ","build",Art.ICE,"action")
	_small_button(action_row,"technology","АРСЕНАЛ","lock",Art.ICE,"action")
	_small_button(action_row,"research","НИОКР","lock",Art.ICE,"action")
	_small_button(action_row,"air","АВИАУДАР","air",Art.GOLD,"air")
	reinforcements()

func reinforcements() -> void:
	research_row.visible=g.research_mode and not g.hacker_menu_open
	hacker_row.visible=g.hacker_menu_open
	build_row.visible=g.building and not g.research_mode and not g.hacker_menu_open
	buy_row.visible=not g.building and not g.ops.advanced and not g.research_mode and not g.hacker_menu_open
	tech_row.visible=g.ops.advanced and not g.research_mode and not g.hacker_menu_open
	for special in ["raven","guard","repair"]: command_buttons[special].visible=special==g.ops.profile.elite
	for key in g.PRICE: captions[key].text=str(g.ops.price(key))
	shop.text="ХАКЕР" if g.hacker_menu_open else ("ИССЛЕДОВАНИЯ" if g.research_mode else ("АРСЕНАЛ" if g.ops.advanced else ("СТРОИТЕЛЬСТВО" if g.building else "ПОДКРЕПЛЕНИЯ")))
	skill_face.texture=Art.pic(g.ops.profile.portrait)
	skill_name.text=g.ops.profile.ability.to_upper()
	captions.technology.text="ВОЙСКА" if g.ops.advanced else "АРСЕНАЛ"
	icons.technology.glyph="group" if g.ops.advanced else ("arsenal" if g.ops.available(g.ops.arsenal) else "lock")
	icons.technology.queue_redraw()
	captions.build.text="ВОЙСКА" if g.building else "СТРОИТЬ"
	icons.build.glyph="group" if g.building else "build"
	icons.build.queue_redraw()

func _hints() -> void:
	var dock: CenterContainer=_add(face,CenterContainer.new())
	dock.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	dock.grow_vertical=Control.GROW_DIRECTION_BEGIN
	dock.offset_top=-deck_height-14
	dock.offset_bottom=-deck_height-14
	hint_box=_plate(dock,"plain",18,8,Color("6d929d"))
	hint_label=_text(hint_box,"",17,Art.WHITE,false,HORIZONTAL_ALIGNMENT_CENTER)

func refresh() -> void:
	draw_box.queue_redraw()
	if absf(g.now-last_draw)<0.075*Engine.time_scale and g.drag_kind==0: return
	last_draw=g.now
	orders.text="Уничтожьте постройки противника: осталось %d" % g._building_count(1)
	clock.text=Art.clock(g.elapsed)
	var alert: bool = g.cleared>0 or g.wave_tick<=8 or g.elapsed>21
	threat.text="УГРОЗА: ВЫСОКАЯ" if alert else "УГРОЗА: СРЕДНЯЯ"
	var color: Color = Art.RED if alert else Art.GOLD
	threat.add_theme_color_override("font_color",color)
	tier.tint=color
	tier.queue_redraw()
	funds.text=Art.money(g.credits)
	rate.text="+%d / с" % g.income
	supply.text="%d / %d" % [g.pop,g.MAX_POP]
	group_title.text="ВЫБРАНО:  %d" % g.selected.size()
	if g.selected.size()==1: group_title.text=g.NAMES[g.selected[0].kind].to_upper()+"   /   1"
	var sellable: bool = false
	for u in g.selected:
		if u.side==0 and not u.mobile and u.kind!="command": sellable = true
	if command_buttons.has("sell"): command_buttons["sell"].visible = sellable
	var sel_hacker = null
	for u in g.selected:
		if u.kind=="hacker" and u.hp>0: sel_hacker = u
	command_buttons["hacker_menu"].visible = sel_hacker!=null
	var sel_nuke = null
	for u in g.selected:
		if u.kind=="nuke" and u.side==0 and u.hp>0: sel_nuke = u
	command_buttons["nuke"].visible = sel_nuke!=null
	if sel_nuke!=null:
		captions["nuke"].text = "СТРОЙКА" if sel_nuke.build_left>0 else ("ГОТОВО" if sel_nuke.nuke_cd<=0 else "%d с" % ceili(sel_nuke.nuke_cd))
		command_buttons["nuke"].disabled = sel_nuke.build_left>0 or sel_nuke.nuke_cd>0
		command_buttons["nuke"].self_modulate=Color(1.8,0.7,0.6) if sel_nuke.nuke_cd<=0 and sel_nuke.build_left<=0 else Color.WHITE
	hacker_row.visible = g.hacker_menu_open and sel_hacker!=null
	if sel_hacker!=null:
		var hlvl: int = g._hacker_level(sel_hacker)
		var hcost: int = 25+hlvl*5
		hacker_status["hack_upgrade"].text = "МАКС · 30" if hlvl>=30 else "УР.%d→%d · $%d" % [hlvl,hlvl+1,hcost]
		command_buttons["hack_upgrade"].disabled = hlvl>=30 or g.credits<hcost
		hacker_status["hack_heist"].text = "ИСПОЛЬЗОВАН" if sel_hacker.heist_used else ("С %d УРОВНЯ" % 5 if hlvl<5 else "СЧЁТ ВРАГА")
		command_buttons["hack_heist"].disabled = sel_hacker.heist_used or hlvl<5
		hacker_status["hack_steal"].text = "ВКЛ · +$%d/5с" % int(g._hacker_income(sel_hacker)) if sel_hacker.hack_mode=="steal" else "+$%d/5с" % int(g._hacker_income(sel_hacker))
		hacker_status["hack_capture"].text = "ВЫБЕРИТЕ ЦЕЛЬ" if sel_hacker.hack_mode=="capture_pick" else ("%d%%" % int(sel_hacker.capture_progress*100.0) if sel_hacker.hack_mode=="capture" else "ЗАХВАТ ЗДАНИЯ")
		hacker_status["hack_off"].text = "ОТКЛЮЧИТЬ"
		command_buttons["hacker_menu"].self_modulate=Color(1.35,1.85,2) if g.hacker_menu_open else Color.WHITE
	var qi: Dictionary = g._active_queue_info()
	if not qi.is_empty():
		queue.text="%s (%s)   %d с   ×%d" % [g.NAMES[qi["kind"]],g.NAMES[qi["building"]],ceili(float(qi["t"])),int(qi["count"])]
		progress.level=1.0-float(qi["t"])/float(g.DELAY[qi["kind"]])
	else:
		queue.text=""
		progress.level=0.0
	progress.queue_redraw()
	for key in g.PRICE:
		if not command_buttons[key].is_visible_in_tree(): continue
		var able: bool=g.credits>=g.ops.price(key)
		command_buttons[key].modulate=Color.WHITE if able else Color(0.84,0.79,0.79)
		captions[key].add_theme_color_override("font_color",Art.GOLD if able else Art.RED)
		command_buttons[key].self_modulate=Color(1.35,1.85,2) if g.mode==key else Color.WHITE
	captions.air.text="ОТМЕНА" if g.mode=="air" else ("%d с" % ceili(g.air_wait) if g.air_wait>0 else "АВИАУДАР")
	command_buttons.air.self_modulate=Color(1.55,1.5,1.24) if g.mode=="air" else Color.WHITE
	command_buttons["attackmove"].self_modulate=Color(1.8,0.7,0.6) if g.touch_attackmove else Color.WHITE
	command_buttons["research"].self_modulate=Color(1.35,1.85,2) if g.research_mode else Color.WHITE
	for key in research_status:
		var tech: Dictionary = g.Ops.TECHS[key]
		var done: bool = g.research_done[0].has(key)
		var q = g.research_queue[0]
		var st: String = "ДОСТУПНО"
		var off: bool = false
		if tech.has("general") and str(tech["general"])!=g._doctrine_of(0):
			st = "НЕДОСТУПНО"
			off = true
		elif done: st = "ИССЛЕДОВАНО"
		elif q!=null and str(q["key"])==key: st = "%d%% · В РАЗРАБОТКЕ" % int(float(q["progress"])*100.0)
		elif not g._has_armory(0):
			st = "НУЖЕН АРСЕНАЛ"
			off = true
		elif q!=null:
			st = "ЛАБОРАТОРИЯ ЗАНЯТА"
			off = true
		elif g.credits<int(tech["cost"]):
			st = "МАЛО СРЕДСТВ"
			off = true
		research_status[key].text = st
		command_buttons[key].disabled = off or done
	strike_bar.level=1.0-g.air_wait/g.AIR_RELOAD
	strike_bar.queue_redraw()
	speed_label.text=g.Ops.SPEED_LABELS[g.ops.speed_index]
	var left: int=ceili(g.ops.skill_wait)
	skill_status.text="Готово" if left<=0 else ("Ещё %d с" % ceili(g.ops.buff) if g.ops.buff>0 else "%d с" % left)
	skill_status.add_theme_color_override("font_color",Art.GOLD if g.ops.buff>0 else (Art.WHITE if left<=0 else Art.MUTED))
	rocket_button.visible=g.ops.available(g.ops.silo)
	rocket_status.text="Отмена" if g.mode=="rocket" else ("%d с" % ceili(g.ops.rocket_wait) if g.ops.rocket_wait>0 else "Ракета")
	if g.ops.arsenal!=null and not g.ops.advanced:
		captions.technology.text="%d с" % ceili(g.ops.arsenal.build_left) if g.ops.arsenal.build_left>0 else "АРСЕНАЛ"
	for key in ["arsenal","comet"]:
		var target = g.ops.arsenal if key=="arsenal" else g.ops.silo
		if target==null: captions[key].text=str(g.PRICE[key])
		else:
			captions[key].text="%d с" % ceili(target.build_left) if target.build_left>0 else "Есть"
			captions[key].add_theme_color_override("font_color",Art.ICE)
	hint_box.visible=g.hint_time>0 or g.mode!=""
	if hint_box.visible:
		hint_label.text=g.hint if g.hint_time>0 else ("Выберите цель" if g.mode in ["air","rocket"] else "Укажите место строительства")
		hint_label.add_theme_color_override("font_color",g.hint_color if g.hint_time>0 else Art.ICE)
		hint_box.modulate.a=clampf(g.hint_time*4,0,1) if g.mode=="" else 1.0
	radio_panel.visible=g.radio_time>0
	if radio_panel.visible:
		radio.text=g.radio
		radio_panel.modulate.a=clampf(g.radio_time*3,0,1)
		radio_panel.accent=g.radio_color
		radio_panel.queue_redraw()
	radar.queue_redraw()

func screen() -> void:
	for old in menu.get_children():
		old.hide()
		old.queue_free()
	hud.visible=g.state==g.State.PLAYING
	overlay.visible=not hud.visible
	if hud.visible:
		last_draw=-1.0
		reinforcements()
		refresh()
		return
	if g.state==g.State.TITLE and not helping:
		_title()
		return
	_shade(menu,3)
	var center: CenterContainer=_add(menu,CenterContainer.new())
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel: PanelContainer=_plate(center,"modal",34,29)
	panel.mouse_filter=Control.MOUSE_FILTER_STOP
	var v: VBoxContainer=_v(panel,9 if helping else 13)
	if helping:
		_how(v)
	elif g.state==g.State.PAUSED:
		_icon(v,"wings",80,Art.ICE,41)
		_text(v,"ПАУЗА",48,Art.WHITE,true,HORIZONTAL_ALIGNMENT_CENTER)
		_gap(v,0,5)
		_button(v,"resume","ПРОДОЛЖИТЬ",342,68,"primary","forward",21)
		_button(v,"retry","НАЧАТЬ ЗАНОВО",342,64)
		var sub: HBoxContainer=_h(v,10)
		_button(sub,"help","УПРАВЛЕНИЕ",268,64,"iron","book",17)
		_button(sub,"sound","",64,64,"iron","mute" if g.muted else "sound")
		_button(v,"quit","СМЕНИТЬ ГЕНЕРАЛА",342,64)
	else: _results(v)

func _how(v: VBoxContainer) -> void:
	_text(v,"УПРАВЛЕНИЕ",34,Art.ICE,true,HORIZONTAL_ALIGNMENT_CENTER)
	var data: Array=[
		["ОТРЯДЫ","Выберите союзника или обведите бойцов рамкой. Двойное нажатие выбирает весь тип. F — все, 1 — танки, 2 — пехота, 3 — вертолёты, 4 — самолёты. Кнопка «Атака» или правый клик — приказ в движении."],
		["ПРИКАЗ","Нажмите на землю для движения, на врага для атаки. Можно правой кнопкой мыши. X — стоп. Q — авиаудар."],
		["КАМЕРА","WASD, стрелки, мини-карта или перетаскивание пальцем и правой кнопкой. Масштаб — колесо или два пальца. Пробел — к отряду, H — к штабу."],
		["СНАБЖЕНИЕ","Займите антенну на 3 секунды для дохода. B — стройки. V — арсенал: выберите место, затем закажите новые отряды."],
		["ГЕНЕРАЛ","E — особый навык, R — ракетный удар после постройки башни. T — скорость боя. Стройте на свободном месте поля, подальше от врага."]]
	for row in data:
		var group: VBoxContainer=_v(v,2)
		_text(group,row[0],16,Art.GOLD)
		_wrap(group,row[1],16,Art.WHITE,572)
	_button(v,"help","ПОНЯТНО",290,65,"primary","forward",19)

func _results(v: VBoxContainer) -> void:
	var accent: Color=Art.ICE if g.won else Art.RED
	_icon(v,"wings",92,accent,48)
	_text(v,"ПОБЕДА" if g.won else "ПОРАЖЕНИЕ",45,accent,true,HORIZONTAL_ALIGNMENT_CENTER)
	var reason: String="Все постройки противника уничтожены. Сектор под контролем."
	if not g.won: reason="Все ваши постройки уничтожены. База пала."
	_text(v,reason,18,Art.WHITE,false,HORIZONTAL_ALIGNMENT_CENTER)
	_gap(v,0,5)
	for line in [["Время операции",Art.clock(g.elapsed)],["Уничтожено",str(g.stats_kills)],["Потеряно",str(g.stats_losses)],["Собрано ресурсов",Art.money(g.gathered)],["Оставшиеся средства",Art.money(g.credits)],["Очки",str(g.score)]]:
		var row: HBoxContainer=_h(v,12)
		_text(row,line[0],18,Art.MUTED,false)
		_flex(row)
		_text(row,line[1],21,Art.GOLD)
	_gap(v,0,5)
	_button(v,"retry","СЫГРАТЬ ЕЩЁ",400,68,"primary","forward",20)
	_button(v,"quit","СМЕНИТЬ ГЕНЕРАЛА",400,64)

func _title() -> void:
	_shade(menu,2 if portrait else 1)
	officers.clear()
	var spacious: bool=portrait and full.y>=915
	var margin: int=roundi(full.x*(0.047 if portrait else 0.052))
	var logo_w: float=385 if not spacious else 441
	var panel_w: float=full.x-margin*2 if portrait else clampf(full.x*0.435,470,559)
	var v_pad: int=roundi(full.y*0.034) if portrait else 0
	var content: MarginContainer=_pad(menu,margin,v_pad,margin,v_pad)
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var left: VBoxContainer=_v(content)
	left.alignment=BoxContainer.ALIGNMENT_CENTER
	left.size_flags_horizontal=Control.SIZE_SHRINK_BEGIN
	left.custom_minimum_size.x=panel_w
	var brand: HBoxContainer=_h(left,14)
	brand.alignment=BoxContainer.ALIGNMENT_BEGIN
	_icon(brand,"wings",73,Art.ICE,36)
	_text(brand,"О П Е Р А Ц И Я",20,Art.ICE)
	var line=_icon(brand,"divider",79,Color("47defac4"),2)
	line.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	_gap(left,0,6)
	var logo=_icon(left,"logo",logo_w,Art.WHITE,logo_w*173.0/522.0)
	logo.size_flags_horizontal=Control.SIZE_SHRINK_BEGIN
	_gap(left,0,12)
	var objective: HBoxContainer=_h(left,10)
	objective.alignment=BoxContainer.ALIGNMENT_BEGIN
	_icon(objective,"objective",25,Art.ICE)
	var order: Label=_text(objective,"Уничтожьте все постройки врага.",21 if spacious else 18,Art.WHITE,false)
	order.add_theme_constant_override("shadow_offset_y",2)
	order.add_theme_color_override("font_shadow_color",Color(0,0,0,0.90))
	if portrait: _flex(left)
	else: _gap(left,0,25)
	var head: HBoxContainer=_h(left,13)
	var choose: Label=_text(head,"ВЫБЕРИТЕ ГЕНЕРАЛА",24 if spacious else 19)
	choose.add_theme_constant_override("outline_size",5)
	choose.add_theme_color_override("font_outline_color",Color("04101c99"))
	var rule=_icon(head,"divider",24,Color("62d5eda6"),2)
	rule.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	rule.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	_gap(left,0,10)
	var roster: HBoxContainer=_h(left,12)
	for i in range(4):
		var option: Button=_base_button(roster,"choose_"+str(i),120,198 if spacious else 149,"title")
		option.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var card: Control=_add(option,OfficerCard.new())
		card.setup(i,g.Ops.GAME_GENERALS[g.Ops.DOCTRINE_ORDER[i]],g.Ops.DOCTRINE_ORDER[i]==g.ops.general,spacious)
		officers.append(option)
	_gap(left,0,10)
	var box: PanelContainer=_plate(left,"mission",13,10,Art.ICE)
	box.mouse_filter=Control.MOUSE_FILTER_STOP
	var description: HBoxContainer=_h(box,11)
	description.alignment=BoxContainer.ALIGNMENT_BEGIN
	profile_art=_picture(description,"raven",91 if spacious else 69,83 if spacious else 68)
	profile_art.modulate=Color(1.24,1.26,1.3)
	var specs: VBoxContainer=_v(description,2)
	profile_title=_text(specs,"",21 if spacious else 17,Art.ICE)
	trait_line=_text(specs,"",19 if spacious else 16,Art.WHITE,false)
	ability_line=_text(specs,"",19 if spacious else 16,Art.WHITE,false)
	unit_line=_text(specs,"",19 if spacious else 16,Art.GOLD,false)
	highlight_general()
	_gap(left,0,8)
	var settings_row: HBoxContainer=_h(left,8)
	var diff_btn: Button=_button(settings_row,"diff_cycle",str(g.Ops.DIFF[g.difficulty]["name"]),150,44,"title","forward",14)
	settings_captions["diff"] = diff_btn.get_child(0).get_child(1) as Label
	var fmt_btn: Button=_button(settings_row,"format_cycle",str(g.Ops.FORMATS[g.format_id]["name"]),150,44,"title","forward",14)
	settings_captions["format"] = fmt_btn.get_child(0).get_child(1) as Label
	var map_btn: Button=_button(settings_row,"map_cycle",str(g.Ops.MAPS[g.map_id]["name"]),150,44,"title","forward",14)
	settings_captions["map"] = map_btn.get_child(0).get_child(1) as Label
	_gap(left,0,18 if spacious else 14)
	var start_row: HBoxContainer=_h(left,15)
	var btn: Button=_button(start_row,"start","НАЧАТЬ БОЙ",286,80 if spacious else 67,"primary","forward",26 if spacious else 23)
	btn.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	if not portrait:
		var shortcut: VBoxContainer=_v(start_row,3)
		shortcut.alignment=BoxContainer.ALIGNMENT_CENTER
		var k: PanelContainer=_plate(shortcut,"keycap",12,5)
		_text(k,"ПРОБЕЛ",14,Color("dce7eb"),true,HORIZONTAL_ALIGNMENT_CENTER)
		_text(shortcut,"или клик по карте",14,Art.WHITE,false)
	var top: MarginContainer=_pad(menu,0,22,24,0)
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	top.grow_horizontal=Control.GROW_DIRECTION_BEGIN
	var actions: HBoxContainer=_h(top,11)
	var enemy_btn: Button = _button(actions,"enemy_cycle","ВРАГ: ЛИНЬ",132 if small else 168,64,"title","forward",16)
	enemy_caption = enemy_btn.get_child(0).get_child(1) as Label
	enemy_caption.text="ВРАГ: "+str(g.Ops.GAME_GENERALS[g.enemy_doctrine]["name"]).to_upper()
	_button(actions,"enemy_random","СЛУЧ.",88,64,"title","",16)
	_button(actions,"help","" if small else "УПРАВЛЕНИЕ",64 if small else 190,64,"title","book",16)
	_button(actions,"sound","",64,64,"title","mute" if g.muted else "sound")

func highlight_settings() -> void:
	if settings_captions.has("diff") and is_instance_valid(settings_captions["diff"]):
		settings_captions["diff"].text = str(g.Ops.DIFF[g.difficulty]["name"])
		settings_captions["format"].text = str(g.Ops.FORMATS[g.format_id]["name"])
		settings_captions["map"].text = str(g.Ops.MAPS[g.map_id]["name"])

func highlight_general() -> void:
	var profile: Dictionary=g.ops.profile
	for i in range(officers.size()):
		var b: Button=officers[i]
		var card=b.get_child(0)
		var selected: bool=g.Ops.DOCTRINE_ORDER[i]==g.ops.general
		card.active=selected
		card.queue_redraw()
		var style: StyleBoxFlat=_style(Color("0b3346fa") if selected else Color("0a1620ee"),Art.ICE if selected else Color("537180"),4,3,3)
		if selected:
			style.set_border_width_all(3)
			style.shadow_size=8
			style.shadow_color=Color(Art.BLUE,0.27)
		b.add_theme_stylebox_override("normal",style)
	profile_art.texture=Art.pic(profile.elite)
	profile_title.text="ГЕНЕРАЛ %s   /   %s" % [str(profile["name"]).to_upper(),str(profile["role"]).to_upper()]
	trait_line.text=str(profile["desc"])
	ability_line.text=str(profile["ability"])+": "+str(profile["effect"])
	unit_line.text=str(profile["signature"])
	if is_instance_valid(enemy_caption):
		enemy_caption.text="ВРАГ: "+str(g.Ops.GAME_GENERALS[g.enemy_doctrine]["name"]).to_upper()
