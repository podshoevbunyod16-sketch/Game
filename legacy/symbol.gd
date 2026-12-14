extends Control

const Art = preload("res://art.gd")
const PRESS = preload("res://letterpress.gdshader")
var glyph: String
var tint: Color
var g
var dragging: bool=false
var level: float=1.0

func setup(key: String, color: Color, wide: float, high: float) -> void:
	glyph=key
	tint=color
	custom_minimum_size=Vector2(wide,high)
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	if key=="map":
		mouse_filter=Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape=Control.CURSOR_CROSS
	elif key=="logo":
		var matt: ShaderMaterial=ShaderMaterial.new()
		matt.shader=PRESS
		matt.set_shader_parameter("sand",Art.TERRAIN)
		material=matt

func _gui_input(e: InputEvent) -> void:
	if glyph!="map": return
	if e is InputEventMouseButton:
		if e.button_index==MOUSE_BUTTON_WHEEL_UP and e.pressed:
			g._zoom_at(1.12,g.view/2)
		elif e.button_index==MOUSE_BUTTON_WHEEL_DOWN and e.pressed:
			g._zoom_at(0.89,g.view/2)
		elif e.button_index==MOUSE_BUTTON_LEFT:
			dragging=e.pressed
			if dragging:
				g.sound("tap")
				_map_move(e.position)
		elif e.button_index==MOUSE_BUTTON_RIGHT and e.pressed:
			var pt: Vector2 = (e.position/size).clamp(Vector2.ZERO,Vector2.ONE)*g.MAP
			g._order(pt,g._pick(pt,true))
		accept_event()
	elif e is InputEventMouseMotion and dragging:
		if (e.button_mask&MOUSE_BUTTON_MASK_LEFT)>0: _map_move(e.position)
		else: dragging=false
	elif e is InputEventScreenTouch and e.pressed:
		_map_move(e.position)
		accept_event()
	elif e is InputEventScreenDrag:
		_map_move(e.position)
		accept_event()

func _map_move(p: Vector2) -> void:
	g.center_map((p/size).clamp(Vector2.ZERO,Vector2.ONE)*g.MAP)

func stroke(points: Array, weight: float=2.35, color: Color=Color.TRANSPARENT) -> void:
	var poly: PackedVector2Array=PackedVector2Array()
	for p in points: poly.append(Vector2(p[0],p[1]))
	draw_polyline(poly,tint if color.a==0 else color,weight,true)

func solid(points: Array, color: Color=Color.TRANSPARENT) -> void:
	var poly: PackedVector2Array=PackedVector2Array()
	for p in points: poly.append(Vector2(p[0],p[1]))
	draw_colored_polygon(poly,tint if color.a==0 else color)

func _star(at: Vector2,rad: float) -> void:
	var pts: PackedVector2Array=PackedVector2Array()
	for j in range(10): pts.append(at+Vector2.from_angle(-PI/2+j*PI/5)*rad*(0.48 if j%2 else 1.0))
	draw_colored_polygon(pts,tint)

func _map() -> void:
	var box: Rect2=Rect2(Vector2.ZERO,size)
	draw_texture_rect(Art.TERRAIN,box,false,Color(0.68,0.75,0.75))
	draw_rect(box,Color(0.035,0.11,0.17,0.38))
	for i in range(1,6):
		var a: float=size.x*i/6.0
		draw_line(Vector2(a,0),Vector2(a,size.y),Color(0.7,0.94,1,0.19),1)
	for i in range(1,4):
		var a: float=size.y*i/4.0
		draw_line(Vector2(0,a),Vector2(size.x,a),Color(0.7,0.94,1,0.19),1)
	var k: Vector2 = size/g.MAP
	for unit in g.units:
		var at: Vector2=unit.position*k
		var color: Color=Art.ICE if unit.side==0 else Art.RED
		if unit.kind=="relay": color=Art.GOLD if g.relay_owner<0 else (Art.ICE if g.relay_owner==0 else Art.RED)
		if not unit.mobile:
			var shape: PackedVector2Array=PackedVector2Array([at+Vector2(-6,0),at+Vector2(0,-6),at+Vector2(6,0),at+Vector2(0,6),at+Vector2(-6,0)])
			draw_colored_polygon(shape.slice(0,4),Art.INK)
			draw_polyline(shape,color,2.0,true)
			draw_circle(at,2,color)
		else:
			draw_circle(at,3.2,Art.INK)
			draw_circle(at,2.15,color)
	var field: Rect2=Rect2(g.screen_point(Vector2.ZERO)*k,(g.view-Vector2(0,g.ui.deck_height))/g.cam.zoom.x*k)
	field=box.intersection(field)
	draw_rect(field,Color(0.68,0.92,1,0.081))
	draw_rect(field,Color("f6f5eeca"),false,1.35)
	draw_rect(box,Color("6095a6"),false,1.35)
	for sx in [0,1]:
		for sy in [0,1]:
			var pt: Vector2=Vector2(sx,sy)*size
			draw_polyline(PackedVector2Array([pt+Vector2(11-22*sx,0),pt,pt+Vector2(0,11-22*sy)]),Art.ICE,2.15)

func _logo() -> void:
	var s: float=minf(size.x/522.0,size.y/173.0)
	draw_set_transform_matrix(Transform2D(Vector2(s,0),Vector2(-0.079*s,s),Vector2(11*s,0)))
	var font: Font=Art.bold
	for row in [0,1]:
		var strg: String="ПЕСЧАНАЯ" if row==0 else "БУРЯ"
		var sz: int=90 if row==0 else 108
		var at: Vector2=Vector2(-3,72) if row==0 else Vector2(3,165)
		draw_string_outline(font,at+Vector2(2,5),strg,HORIZONTAL_ALIGNMENT_LEFT,-1,sz,6,Color(0.004,0.009,0.013,0.48))
		draw_string(font,at+Vector2(1,3),strg,HORIZONTAL_ALIGNMENT_LEFT,-1,sz,Color("817b6d"))
		draw_string(font,at,strg,HORIZONTAL_ALIGNMENT_LEFT,-1,sz,Color("fff9e9"))
	for i in range(3):
		var x: float=322+52*i
		solid([[x,166],[x+35,89],[x+72,89],[x+37,166]],Color("33e7ff").lerp(Color("067386"),0.28*i))

func _draw() -> void:
	if glyph=="logo":
		_logo()
		return
	if glyph=="map":
		_map()
		return
	if glyph=="drag":
		if g.drag_kind==1 and g.drag_touch<0 and g.drag_far:
			var box: Rect2=Rect2(g.down,g.pointer-g.down).abs()
			draw_rect(box,Color(0.14,0.87,1,0.11))
			draw_rect(box,Art.ICE,false,1.8)
		return
	if glyph=="divider":
		draw_line(Vector2(0,size.y*0.5),Vector2(size.x,size.y*0.5),tint,1.5)
		return
	if glyph=="progress":
		draw_rect(Rect2(Vector2.ZERO,size),Color("142934"))
		draw_rect(Rect2(Vector2.ZERO,Vector2(size.x*level,size.y)),tint)
		return
	if glyph=="wings":
		var s: float = minf(size.x/90.0,size.y/48.0)
		draw_set_transform((size-Vector2(90,48)*s)*0.5,0,Vector2.ONE*s)
		_star(Vector2(45,16),16)
		for flip in [0,1]:
			draw_set_transform((size-Vector2(90,48)*s)*0.5+Vector2(90*s*flip,0),0,Vector2(s*(1-2*flip),s))
			solid([[0,10],[24,10],[33,21],[7,17]])
			solid([[10,21],[33,25],[37,31],[16,28]])
			solid([[20,32],[45,36],[45,45],[27,38]])
		return
	var k: float = minf(size.x,size.y)/36.0
	draw_set_transform((size-Vector2(36,36)*k)*0.5,0,Vector2.ONE*k)
	match glyph:
		"sound","mute":
			solid([[3,14],[9,14],[18,6],[18,30],[9,22],[3,22]])
			if glyph=="sound":
				draw_arc(Vector2(16,18),9,-0.86,0.86,16,tint,2.6,true)
				draw_arc(Vector2(16,18),15,-0.85,0.85,20,tint,2.6,true)
			else:
				stroke([[23,13],[33,23]],2.7)
				stroke([[33,13],[23,23]],2.7)
		"pause":
			solid([[8,6],[15,6],[15,30],[8,30]])
			solid([[21,6],[28,6],[28,30],[21,30]])
		"book":
			stroke([[2,5],[12,5],[18,9],[24,5],[34,5],[34,27],[24,27],[18,31],[12,27],[2,27],[2,5]])
			stroke([[18,9],[18,30]])
			stroke([[6,12],[13,12]],2)
			stroke([[6,17],[13,17]],2)
			stroke([[23,12],[30,12]],2)
			stroke([[23,17],[30,17]],2)
		"forward":
			for i in [0,1]:
				var x: int=2+14*i
				solid([[x,5],[x+8,5],[x+18,18],[x+8,31],[x,31],[x+10,18]])
		"objective":
			draw_arc(Vector2(18,18),12,0,TAU,42,tint,2.3,true)
			draw_circle(Vector2(18,18),3.4,tint)
			for i in range(4):
				var v: Vector2=Vector2.from_angle(i*PI/2)
				draw_line(Vector2(18,18)+v*8,Vector2(18,18)+v*17,tint,2.8,true)
		"time":
			draw_arc(Vector2(18,18),14,0,TAU,38,tint,2.8,true)
			stroke([[18,8],[18,18],[25,22]],2.65)
		"signal":
			for i in range(3):
				var x: float=5+i*10
				solid([[x,29],[x,20-i*7],[x+6,20-i*7],[x+6,29]])
		"dot":
			draw_texture_rect(Art.pic("light"),Rect2(-10,-10,56,56),false,Color(tint,0.79))
			draw_circle(Vector2(18,18),10,tint,true,-1,true)
		"cash":
			solid([[1,11],[18,3],[35,11],[18,19]])
			stroke([[2,17],[18,25],[34,17]],3.1)
			stroke([[2,24],[18,32],[34,24]],3.1)
		"group":
			for i in [7,29]:
				draw_circle(Vector2(i,13),4.45,tint,true,-1,true)
				solid([[i-5,26],[i-4,20],[i,18],[i+4,20],[i+5,26]])
			draw_circle(Vector2(18,10),5.9,tint,true,-1,true)
			solid([[8,30],[9,22],[14,18],[22,18],[27,22],[28,30]])
		"all":
			stroke([[4,14],[4,4],[14,4]],2.8)
			stroke([[22,4],[32,4],[32,14]],2.8)
			stroke([[4,22],[4,32],[14,32]],2.8)
			stroke([[22,32],[32,32],[32,22]],2.8)
			for i in [11,20]:
				for j in [11,20]: solid([[i,j],[i+6,j],[i+6,j+6],[i,j+6]])
		"stop":
			stroke([[4,13],[13,4],[23,4],[32,13],[32,23],[23,32],[13,32],[4,23],[4,13]])
			solid([[11,15],[25,15],[25,21],[11,21]])
		"base":
			stroke([[3,31],[3,16],[18,9],[33,16],[33,31],[3,31]])
			stroke([[18,10],[18,2],[28,2],[28,6],[18,6]])
			solid([[12,31],[12,19],[24,19],[24,31]])
		"lock":
			draw_arc(Vector2(18,14),8,PI,TAU,20,tint,3.6,true)
			solid([[5,14],[31,14],[31,32],[5,32]])
			draw_circle(Vector2(18,21),3.0,Art.INK)
			draw_line(Vector2(18,21),Vector2(18,27),Art.INK,3.2)
		"arsenal":
			draw_texture_rect(Art.pic("arsenal"),Rect2(-4,1,44,34),false,Color(1.36,1.43,1.45))
		"build":
			solid([[3,29],[23,8],[27,12],[7,33]])
			solid([[8,7],[14,2],[21,2],[33,14],[27,20],[17,10],[13,7]])
			stroke([[15,32],[33,32],[33,25],[22,25]],2.5)
		"air":
			solid([[4,26],[10,27],[15,20],[3,11],[6,8],[21,13],[28,6],[34,3],[32,9],[25,16],[29,30],[26,33],[18,22],[12,29],[12,34],[9,34],[7,30],[3,29]])
		"cross":
			stroke([[7,7],[29,29]],3.2)
			stroke([[7,29],[29,7]],3.2)
