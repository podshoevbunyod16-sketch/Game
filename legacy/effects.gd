extends Node2D

const Art = preload("res://art.gd")
var fires: Array = []
var scars: Array[Sprite2D] = []
var breeze: float = 0.0

func clean() -> void:
	fires.clear()
	scars.clear()
	for n in get_children():
		n.hide()
		n.queue_free()

func glow(at: Vector2, width: float, tint: Color, period: float, depth: int=4) -> void:
	var p: Sprite2D = Art.sprite(self,"light",at,width,depth)
	p.material = Art.add
	p.modulate = tint
	var t: Tween = p.create_tween()
	t.tween_property(p,"modulate:a",0.0,period).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.parallel().tween_property(p,"scale",p.scale*1.4,period)
	t.tween_callback(p.queue_free)

func flash(at: Vector2, to: Vector2, value: float) -> void:
	var p: Sprite2D = Art.sprite(self,"shot",at,17*value,7)
	p.material = Art.add
	p.rotation = at.angle_to_point(to)+PI/2
	p.scale.y *= 1.45
	p.modulate = Color(1,0.78,0.32)
	var t: Tween = p.create_tween()
	t.tween_property(p,"scale",p.scale*0.28,0.12)
	t.tween_callback(p.queue_free)
	glow(at,82.0*value,Color(1.0,0.43,0.12,0.94),0.17,7)
	glow(at,24.0*value,Color(1.0,0.96,0.84),0.13,7)

func debris(at: Vector2, strength: float, sparks: bool=true) -> void:
	var ps: CPUParticles2D = CPUParticles2D.new()
	ps.one_shot = true
	ps.explosiveness = 0.97
	ps.amount = maxi(5, int(15*strength))
	ps.lifetime = 0.58 + strength*0.16
	ps.position = at
	ps.direction = Vector2.UP
	ps.spread = 79
	ps.gravity = Vector2(28,366)
	ps.initial_velocity_min = 40+32*strength
	ps.initial_velocity_max = 102+100*strength
	ps.scale_amount_min = 0.09
	ps.scale_amount_max = 0.34*strength
	ps.angle_min = -62
	ps.angle_max = 62
	ps.texture = Art.pic("spark")
	ps.z_index = 7
	var grad: Gradient = Gradient.new()
	grad.colors = PackedColorArray([Color(1,1,0.68),Color(1,0.26,0.016,0.0)])
	if sparks: ps.material = Art.add
	else: grad.colors = PackedColorArray([Color(0.115,0.07,0.037),Color(0.18,0.09,0.025,0)])
	ps.color_ramp = grad
	add_child(ps)
	ps.finished.connect(ps.queue_free)
	ps.emitting = true

func cloud(at: Vector2, w: float, travel: Vector2, col: Color, sec: float, depth: int=3) -> void:
	var s: Sprite2D = Art.sprite(self,"cloud",at,w*0.55,depth)
	s.modulate = col
	s.rotation = randf()*TAU
	var t: Tween = s.create_tween()
	t.set_parallel(true)
	t.tween_property(s,"position",at+travel,sec)
	t.tween_property(s,"scale",s.scale*2.2,sec)
	t.tween_property(s,"rotation",s.rotation+randf_range(-0.65,0.65),sec)
	t.tween_property(s,"modulate:a",0.0,sec).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	t.chain().tween_callback(s.queue_free)

func dust(at: Vector2, n: float=1.0) -> void:
	cloud(at,52*n,Vector2(20,-17)*n,Color(2.16,1.74,1.12,0.38),0.96,-3)

func tread(at: Vector2, dir: Vector2) -> void:
	var s: Sprite2D = Art.sprite(self,"treads",at,29,-8)
	s.rotation = dir.angle()+PI/2
	s.scale.y *= 0.72
	s.modulate = Color(0.24,0.14,0.095,0.35)
	var t: Tween = s.create_tween()
	t.tween_property(s,"modulate:a",0.0,6.5)
	t.tween_callback(s.queue_free)

func scar(at: Vector2, w: float) -> void:
	var spot: Sprite2D = Art.sprite(self,"cloud",at,w*1.37,-7)
	spot.scale.y *= 0.55
	spot.modulate = Color(0.25,0.17,0.095,0.83)
	spot.flip_h = randf()<0.5
	scars.append(spot)
	if scars.size()>64:
		var first: Sprite2D = scars.pop_front()
		first.queue_free()

func blast(at: Vector2, w: float, ruin: bool=false) -> void:
	var period: float = clampf(w/134.0,0.29,0.95)
	glow(at,w*2.34,Color(1.0,0.42,0.08,1.0),period*0.76,5)
	glow(at-Vector2(0,w*0.27),w*0.86,Color(1.0,0.94,0.64),period*0.5,6)
	var f: Sprite2D = Art.sprite(self,"blast",at,w*0.38,4)
	f.flip_h = randf()<0.5
	f.offset.y = -f.texture.get_height()*0.39
	f.rotation = randf_range(-0.19,0.27)
	var t: Tween = f.create_tween()
	t.tween_property(f,"scale",f.scale*2.5,period*0.33).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	t.tween_property(f,"modulate:a",0.0,period*0.80).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.parallel().tween_property(f,"position",at+Vector2(12,-w*0.55),period*0.80)
	t.tween_callback(f.queue_free)
	if w>31:
		debris(at,w/107.0)
		cloud(at-Vector2(0,w*0.52),w*1.26,Vector2(44,-w),Color(0.45,0.39,0.36,0.64),1.67,3)
	if ruin:
		scar(at,w*1.66)
		debris(at,w/93.0,false)
		burn(at,w*0.65,6.0 if w<110 else 19.0)

func burn(at: Vector2, w: float, life: float) -> void:
	var p: Sprite2D = Art.sprite(self,"blast",at,w,3)
	p.offset.y = -p.texture.get_height()*0.46
	var hot: Sprite2D = Art.sprite(self,"fire",at,w*0.92,4)
	hot.offset.y = -hot.texture.get_height()*0.43
	hot.material = Art.add
	var halo: Sprite2D = Art.sprite(self,"light",at-Vector2(0,w*0.20),w*1.8,3)
	halo.material = Art.add
	halo.modulate = Color(1,0.33,0.07,0.6)
	fires.append({"p":p,"hot":hot,"halo":halo,"w":w,"life":life,"tick":0.0,"seed":randf()*4.0})

func cycle(dt: float, now: float, wind: float, center: Vector2) -> void:
	breeze -= dt
	if breeze<0:
		breeze = randf_range(1.1,2.3)/wind
		var base: Vector2 = center+Vector2(randf_range(-780,480),randf_range(-370,470))
		cloud(base,300*wind,Vector2(275,-95),Color(2.4,1.9,1.28,0.116),4.3,5)
	for f in fires.duplicate():
		var p: Sprite2D = f.p
		var hot: Sprite2D = f.hot
		var halo: Sprite2D = f.halo
		var w: float = f.w
		f.life -= dt
		f.tick -= dt
		if f.life < 0:
			p.queue_free()
			hot.queue_free()
			halo.queue_free()
			fires.erase(f)
			continue
		var t: float = now+f.seed
		var fade: float = minf(1.0,f.life*0.54)
		var wave: float = sin(23*t)*0.12+cos(35*t)*0.08
		p.rotation = 0.1+sin(t*2.7)*0.046
		p.scale = Vector2(1+wave*0.3,1+wave*0.23)*w/p.texture.get_width()*fade
		hot.scale = Vector2(0.9+wave,1+wave)*w/hot.texture.get_width()*fade
		hot.rotation = sin(t*3)*0.2
		hot.flip_h = sin(t*17)>0
		hot.modulate.a = 0.68+wave
		halo.modulate.a = (0.52+wave)*fade
		if f.tick<0:
			f.tick = 0.23
			cloud(p.position+Vector2(0,-w*1.02),w*1.42,Vector2(1.12,-1.42)*w,Color(0.4,0.35,0.32,0.70*fade),2.24,2)

func floating(where: Vector2, text: String, tint: Color) -> void:
	var l: Label = Label.new()
	l.text = text
	l.add_theme_font_override("font",Art.bold)
	l.add_theme_font_size_override("font_size",21)
	l.add_theme_color_override("font_color",tint)
	l.add_theme_color_override("font_outline_color",Color("06131b"))
	l.add_theme_constant_override("outline_size",6)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.size = Vector2(224,38)
	l.position = where - Vector2(112,48)
	l.z_index = 13
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	var t: Tween = l.create_tween()
	t.tween_property(l,"position:y",l.position.y-45,1.24)
	t.parallel().tween_property(l,"modulate:a",0.0,0.51).set_delay(0.73)
	t.tween_callback(l.queue_free)

func rubble(unit) -> void:
	var husk: Sprite2D = Sprite2D.new()
	husk.texture = unit.body.texture
	husk.scale = unit.body.scale*Vector2(0.96,0.41)
	husk.position = unit.position+Vector2(0,-unit.width_px*0.075)
	husk.modulate = Color(0.31,0.29,0.27)
	husk.flip_h = unit.body.flip_h
	husk.skew = -0.20
	husk.z_index = -5
	husk.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(husk)
	if unit.mobile:
		var t: Tween = husk.create_tween()
		t.tween_property(husk,"modulate:a",0.0,4.0).set_delay(5.0)
		t.tween_callback(husk.queue_free)

func flyover(point: Vector2) -> void:
	for i in range(2):
		var base: Vector2 = point+Vector2(-1050,602)+Vector2(-77,-44)*i
		var s: Sprite2D = Art.sprite(self,"jet",base-Vector2(0,91),215,9)
		s.rotation = 0.18
		var sh: Sprite2D = Art.sprite(self,"jet",base+Vector2(60,22),199,-3)
		sh.modulate = Color(0.09,0.045,0.03,0.49)
		sh.rotation = s.rotation
		for item in [s,sh]:
			var t: Tween = item.create_tween()
			t.tween_property(item,"position",item.position+Vector2(2300,-1318),2.22)
			t.tween_callback(item.queue_free)
