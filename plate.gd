extends PanelContainer

const Art = preload("res://art.gd")
var profile: String = "plain"
var accent: Color = Art.BLUE

func setup(type: String, pad_x: int, pad_y: int, edge: Color=Art.BLUE) -> void:
	profile=type
	accent=edge
	var space: StyleBoxEmpty = StyleBoxEmpty.new()
	space.set_content_margin(SIDE_LEFT,pad_x)
	space.set_content_margin(SIDE_RIGHT,pad_x)
	space.set_content_margin(SIDE_TOP,pad_y)
	space.set_content_margin(SIDE_BOTTOM,pad_y)
	add_theme_stylebox_override("panel",space)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _draw() -> void:
	var w: float=size.x
	var h: float=size.y
	var a: float=11 if profile!="deck" else 0
	var b: float=3 if profile!="deck" else 0
	var path: PackedVector2Array=PackedVector2Array([Vector2(a,0),Vector2(w-b,0),Vector2(w,b),Vector2(w,h-a),Vector2(w-a,h),Vector2(b,h),Vector2(0,h-b),Vector2(0,a)])
	var c1: Color=Color("122636ef")
	var c2: Color=Color("040d16f2")
	var edge: Color=Color(accent,0.60)
	match profile:
		"modal":
			c1=Color("122a3afb")
			c2=Color("07131cfe")
		"deck":
			c1=Color("132531f2")
			c2=Color("050e16fc")
		"radio":
			c1=Color("07111acf")
			c2=Color("06101add")
			edge=Color(accent,0.25)
		"keycap":
			a=4
			c1=Color("3a4c56bd")
			c2=Color("162431ca")
			edge=Color("95aebf9a")
	if profile=="deck":
		draw_polygon(PackedVector2Array([Vector2.ZERO,Vector2(w,0),size,Vector2(0,h)]),PackedColorArray([c1,c1,c2,c2]))
	else:
		var shadow: PackedVector2Array=PackedVector2Array()
		for point in path: shadow.append(point+Vector2(1.5,3.5))
		draw_colored_polygon(shadow,Color(0.01,0.02,0.035,0.28))
		draw_polygon(path,PackedColorArray([c1,c1,c1,c2,c2,c2,c2,c1]))
	path.append(path[0])
	draw_polyline(path,edge,1.35,true)
	if profile=="mission" or profile=="radio":
		draw_line(Vector2(2,11),Vector2(2,h-4),accent,4.0)
	if profile=="mission" or profile=="modal" or profile=="deck":
		draw_line(Vector2(a,1),Vector2(w-4,1),Color(accent,0.34),1.7)
		draw_line(Vector2(a,1),Vector2(minf(w*0.33,130),1),Color(accent,0.96),2.3)
		if profile!="deck":
			for i in range(4):
				var foot: Vector2 = Vector2(w-16-6*i,h-4)
				draw_line(foot,foot+Vector2(4,-6),Color(accent,0.58),2,true)
