extends Control

const Art = preload("res://art.gd")
var data: Dictionary
var slot: int
var active: bool
var large: bool

func setup(idx: int, profile: Dictionary, selected: bool, big: bool) -> void:
	slot=idx
	data=profile
	active=selected
	large=big
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _star(at: Vector2, radius: float) -> void:
	var path: PackedVector2Array=PackedVector2Array()
	for i in range(10): path.append(at+Vector2.from_angle(-PI/2+i*PI/5.0)*radius*(0.42 if i%2 else 1))
	draw_colored_polygon(path,Art.GOLD)

func _flag(x: float,y: float,k: float) -> void:
	var corner: Vector2=Vector2(x,y)
	draw_rect(Rect2(corner-Vector2.ONE,Vector2(30,18)*k+Vector2.ONE*2),Color("07141f"))
	draw_rect(Rect2(corner,Vector2(30,18)*k),Color.WHITE)
	match slot:
		0:
			for stripe in range(7): draw_rect(Rect2(corner+Vector2(0,36.0*stripe/13)*k,Vector2(30,18.0/13)*k),Color("cb3441"))
			draw_rect(Rect2(corner,Vector2(14,10)*k),Color("254c8d"))
			for dot in range(12): draw_circle(corner+Vector2(2+(dot%4)*3.3,2+(dot/4)*3.0)*k,k*0.75,Color.WHITE)
		1:
			draw_rect(Rect2(corner,Vector2(30,18)*k),Color("e3372c"))
			_star(corner+Vector2(6,6)*k,4*k)
			for p in [Vector2(11,2),Vector2(14,5),Vector2(14,8),Vector2(11,11)]: _star(corner+p*k,1.36*k)
		2:
			draw_rect(Rect2(corner+Vector2(0,6)*k,Vector2(30,6)*k),Color("2863c0"))
			draw_rect(Rect2(corner+Vector2(0,12)*k,Vector2(30,6)*k),Color("de3a48"))
		3:
			draw_rect(Rect2(corner+Vector2(0,7)*k,Vector2(30,4)*k),Color("66d9ef"))
			_star(corner+Vector2(15,9)*k,6*k)

func _draw() -> void:
	var w: float=size.x
	var h: float=size.y
	var k: float=1.19 if large else 1.0
	var tab: float=31*k
	var blue: Color=Art.ICE if active else Art.WHITE
	var halo: Color=Color(0.1,0.66,0.89,0.59) if active else Color(0.6,0.71,0.73,0.27)
	draw_texture_rect(Art.pic("light"),Rect2(2,2,w-4,h-4),false,halo)
	var image: Texture2D = Art.pic(data.portrait)
	var extent: Vector2=image.get_size()*minf((h-tab+5)/image.get_height(),(w-5)/image.get_width())
	draw_texture_rect(image,Rect2(Vector2((w-extent.x)*0.5,h-tab-extent.y+9),extent),false,Color.WHITE if active else Color(0.9,0.93,0.96))
	var tint: Color=Color("0c3448") if active else Color("071521")
	draw_rect(Rect2(3,h-tab,w-6,tab-3),tint)
	draw_line(Vector2(3,h-tab),Vector2(w-3,h-tab),Color(blue,0.52),1.1)
	var px: int = roundi(16*k)
	var country: String = data.country.to_upper()
	var total: float=39*k+Art.bold.get_string_size(country,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
	var x: float=(w-total)*0.5
	_flag(x,h-tab*0.5-10*k,k)
	draw_string(Art.bold,Vector2(x+39*k,h-tab*0.5+4.6*k),country,HORIZONTAL_ALIGNMENT_LEFT,-1,px,blue)
	if active:
		draw_colored_polygon(PackedVector2Array([Vector2(w-33*k,2),Vector2(w-2,2),Vector2(w-2,33*k)]),Art.ICE)
		draw_polyline(PackedVector2Array([Vector2(w-18*k,11*k),Vector2(w-14*k,15*k),Vector2(w-7*k,7*k)]),Art.INK,2.3*k,true)
