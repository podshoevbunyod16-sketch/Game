extends Node2D

const Art = preload("res://art.gd")
var game
var front: bool = false

func _draw() -> void:
	if game == null: return
	var demo: bool = game.is_title()
	var inv: float = 1.0/game.cam.zoom.x
	var unit_scale: float = clampf(inv,0.73,1.42)
	var visible_area: Rect2 = Rect2(game.screen_point(Vector2.ZERO),game.view*inv).grow(255)
	if front and not demo:
		_draw_piles()
		_draw_fog(visible_area)
	for u in game.units:
		if u.hp<=0 or not visible_area.has_point(u.position): continue
		if front:
			if not demo and u.side==1 and not game._fog_at(u.position): continue
			if u.kind=="heli": _rotor(u)
			if not u.show_tag: continue
			if u.kind == "relay":
				if not demo: _relay_tag(u,unit_scale)
				continue
			if u.kind == "palms": continue
			_tag(u,unit_scale,demo)
		elif not demo:
			if u.chosen or u == game.hover_unit:
				var col: Color = Art.ICE if u.side==0 else Art.RED
				if u.side<0: col = Art.GOLD
				if u.kind=="repair": Art.poly(self,u.position,224.0,0.68,Color(0.26,1,0.63,0.62),1.7*unit_scale)
				var rad: float = u.radius+10 if not u.flying else 45.0
				Art.poly(self,u.position,rad,0.62,Color(0,0,0,0.54),3.8*unit_scale)
				Art.poly(self,u.position,rad,0.62,Color(col,0.92),1.7*unit_scale)
				for j in [0,1,2,3]:
					Art.poly(self,u.position,rad+3.2,0.62,col,2.3*unit_scale,j*PI/2-0.17,j*PI/2+0.17)
			if u.mark_time>0.0 and u.chosen and u.moving:
				var line: Color = Art.ICE
				line.a = minf(1,u.mark_time)*0.46
				draw_dashed_line(u.position,u.goal,line,1.3*unit_scale,9*unit_scale,true,true)
				Art.poly(self,u.goal,9,0.63,line,2.1*unit_scale)
			if u.kind == "relay":
				var cc: Color = Art.GOLD if game.relay_owner<0 else (Art.BLUE if game.relay_owner==0 else Art.RED)
				for arc in range(8):
					Art.poly(self,u.position,151.0,0.68,Color(cc,0.64),2.1*unit_scale,arc*PI/4+0.075,(arc+1)*PI/4-0.075)
	if demo: return
	if not front:
		if game.mode in game.Ops.BUILDINGS:
			for site in game.ops.suggested:
				if not visible_area.has_point(site) or not game.can_build(site,game.mode): continue
				draw_circle(site,23.0*inv,Color("062130cb"))
				draw_arc(site,(21.0+sin(game.now*3))*inv,0,TAU,30,Art.ICE,1.8*inv,true)
				for v in [Vector2.UP,Vector2.RIGHT]: draw_line(site+v*10*inv,site-v*10*inv,Art.ICE,3.7*inv,true)
			if game.ui.is_blocking(game.pointer): return
			var spot: Vector2 = game.ops.snap(game.pointer_world())
			var ok: bool = game.can_build(spot,game.mode)
			var c: Color = Art.ICE if ok else Art.RED
			var img: Texture2D = Art.pic(game.mode)
			var spec: Array=game.Squad.STATS[game.mode]
			var wid: float = spec[5]
			var sz: Vector2 = img.get_size()*wid/img.get_width()*Vector2(1,spec[7])
			draw_texture_rect(img,Rect2(spot-sz*Vector2(0.5,0.86 if game.mode=="comet" else 0.73),sz),false,Color(c,0.72))
			Art.poly(self,spot,wid*0.47,0.68,c,2.1*unit_scale)
			if game.mode=="tower": Art.poly(self,spot,329.0,0.68,Color(c,0.5),1.9*unit_scale)
		return
	if game.indicator>0:
		var tint: Color = Art.RED if game.indicator_enemy else Art.ICE
		tint.a = minf(1.0,game.indicator*2.0)
		var r: float = 17.0+27.0*game.indicator
		Art.poly(self,game.indicator_at,r,0.69,tint,2.2*unit_scale)
		for q in range(4):
			var aa: float = q*PI/2
			var vv: Vector2 = Vector2.from_angle(aa)*Vector2(1,0.69)
			draw_line(game.indicator_at+vv*(r+8),game.indicator_at+vv*(r-6),tint,3.0*unit_scale,true)
	if game.ops.wave>0:
		var fade: float = game.ops.wave/0.76
		Art.poly(self,game.ops.rocket_at,340*(1.0-fade*fade),0.68,Color(1,0.88,0.55,fade),12.0*fade+0.5)
	if game.mode=="rocket" or game.ops.rocket_time>0:
		var at: Vector2=game.pointer_world() if game.mode=="rocket" else game.ops.rocket_at
		var col: Color=Art.GOLD if game.mode=="rocket" else Art.RED
		Art.poly(self,at,game.Ops.COMET_RADIUS,0.68,col,2*unit_scale)
		var r: float=game.Ops.COMET_RADIUS*(game.ops.rocket_time/game.Ops.FLIGHT) if game.ops.rocket_time>0 else 48
		for j in range(4):
			var a: float=game.now*1.8+PI*0.5*j
			Art.poly(self,at,r,0.68,col,4*unit_scale,a,a+1.1)
		draw_circle(at,5*unit_scale,col)
	if game.mode == "air" or game.sortie>0:
		var point: Vector2 = game.pointer_world() if game.mode=="air" else game.air_at
		var color: Color = Art.GOLD if game.mode=="air" else Art.RED
		for i in range(4):
			var a: float = i*PI*0.5+game.now
			Art.poly(self,point,182,0.68,color,3.0*unit_scale,a,a+1.38)
		Art.poly(self,point,157,0.68,Color(color,0.64),1.3*unit_scale)
		draw_line(point-Vector2(22,0),point+Vector2(22,0),color,2,true)
		draw_line(point-Vector2(0,15),point+Vector2(0,15),color,2,true)
	for s in game.nuke_strikes:
		var frac: float = clampf(1.0-float(s["t"])/2.6,0.0,1.0)
		var rr: float = game.Ops.NUKE_RADIUS*(0.25+0.75*frac)
		Art.poly(self,s["pos"],rr,0.68,Art.RED,3.0*unit_scale)
		draw_circle(s["pos"],5*unit_scale,Art.RED)

# Кучи ресурсов: золотая горка, размер зависит от оставшегося количества.
# Рисуется до тумана, поэтому в непросмотренной зоне её перекрывает туман.
func _draw_piles() -> void:
	for p in game.piles:
		var pos: Vector2 = p["pos"]
		var frac: float = clampf(float(p["amount"])/maxf(1.0,float(p["max"])),0.0,1.0)
		var r: float = 16.0+16.0*frac
		draw_circle(pos+Vector2(0,4),r,Color(0.72,0.53,0.25,0.95))
		draw_circle(pos+Vector2(-r*0.45,0),r*0.62,Color(0.82,0.62,0.30,0.95))
		draw_circle(pos+Vector2(r*0.45,1),r*0.55,Color(0.86,0.66,0.32,0.95))
		draw_circle(pos+Vector2(0,-r*0.35),r*0.45,Color(0.95,0.78,0.42,0.95))

# Туман войны поверх спрайтов, под тегами: непросмотренное почти чёрное,
# виденное ранее - полупрозрачное, видимое сейчас не рисуем (Game drawFog).
func _draw_fog(area: Rect2) -> void:
	if game.fog_visible.size()!=game.FOG_COLS*game.FOG_ROWS: return
	var cell: float = game.FOG_CELL
	var c0: int = clampi(int(area.position.x/cell),0,game.FOG_COLS-1)
	var c1: int = clampi(int(area.end.x/cell),0,game.FOG_COLS-1)
	var r0: int = clampi(int(area.position.y/cell),0,game.FOG_ROWS-1)
	var r1: int = clampi(int(area.end.y/cell),0,game.FOG_ROWS-1)
	for r in range(r0,r1+1):
		for c in range(c0,c1+1):
			var idx: int = r*game.FOG_COLS+c
			if game.fog_visible[idx]==1: continue
			var col: Color = Color(0.02,0.04,0.07,0.42) if game.fog_seen[idx]==1 else Color(0.01,0.02,0.04,0.88)
			draw_rect(Rect2(Vector2(float(c)*cell,float(r)*cell),Vector2(cell+1.0,cell+1.0)),col)

func _rotor(u) -> void:
	var at: Vector2 = u.aim()+Vector2(u.width_px*(-0.091 if u.look_left else 0.091),-u.width_px*0.123)
	var r: float = u.width_px*0.416
	for j in range(4):
		var a: float = game.now*30+u.phase+j*PI*0.5
		var v: Vector2 = Vector2.from_angle(a)*Vector2(1,0.16)*r
		draw_line(at+v*0.09,at+v,Color(0.05,0.035,0.02,0.2),2.4,true)
		Art.poly(self,at,r*0.92,0.16,Color(0.83,0.84,0.8,0.15),1.35,a-0.62,a)

func _tag(u, k: float, demo: bool) -> void:
	if demo and not u.mobile: return
	var pos: Vector2 = u.top()
	var big: bool = not u.mobile
	var w: float = 90 if big else (36 if u.foot else 51)
	if demo: w *= u.initial*0.97
	var h: float = 6.0 if big else 4.2
	var frac: float = u.hp/u.maximum
	var fill: Color = Art.RED if u.side == 1 else Art.BLUE
	if u.side==0 and game.ops.buff>0 and game.ops.general=="armor": fill=Art.GOLD
	if u.healing>0:
		var plus: Vector2=pos+Vector2((w*0.5+11)*k,0)
		for axis in [Vector2.UP,Vector2.RIGHT]:
			draw_line(plus-axis*6*k,plus+axis*6*k,Art.INK,5*k)
			draw_line(plus-axis*5*k,plus+axis*5*k,Color("5dfd89"),3*k)
	if u.build_left>0:
		frac = 1.0-u.build_left/u.build_time
		fill = Art.GOLD
	if not demo and big and u.objective:
		var center: Vector2 = pos - Vector2(0,(22+sin(game.now*2.5)*2)*k)
		var pts: PackedVector2Array = PackedVector2Array([center+Vector2.UP*12*k,center+Vector2.RIGHT*12*k,center+Vector2.DOWN*12*k,center+Vector2.LEFT*12*k,center+Vector2.UP*12*k])
		draw_colored_polygon(pts.slice(0,4),Color("531515df"))
		draw_polyline(pts,Color("ff6045"),2.3*k,true)
		draw_circle(center,3.6*k,Color("ffefe1"))
	if not demo and u.charge>=0 and u.side==1:
		draw_circle(u.aim(),4.6*k,Color(1,0.5,0.11,0.85))
	var size: Vector2 = Vector2(w,h)*k
	var top: Vector2 = pos-size*0.5
	draw_rect(Rect2(top-Vector2.ONE*1.9*k,size+Vector2.ONE*3.8*k),Color("081119e9"))
	draw_rect(Rect2(top,Vector2(size.x*frac,size.y)),fill)
	if u.capture_progress>0:
		draw_rect(Rect2(top-Vector2(0,7*k),Vector2(size.x*u.capture_progress,3*k)),Color(0.62,0.95,1.0,0.95))
	draw_line(top+Vector2(0,0.65*k),top+Vector2(size.x*frac,0.65*k),Color(1,1,1,0.6),1.1*k)
	if big:
		for i in range(1,8):
			var a: Vector2 = top+Vector2(size.x*i/8.0,0)
			draw_line(a,a+Vector2(0,size.y),Color(0,0,0,0.47),k)

func _relay_tag(u,k: float) -> void:
	var c: Color = Art.GOLD if game.relay_owner<0 else (Art.ICE if game.relay_owner==0 else Art.RED)
	var at: Vector2 = u.top()-Vector2(0,17*k)
	var pts: PackedVector2Array = PackedVector2Array()
	for i in range(7): pts.append(at+Vector2.from_angle(PI*i/3+PI/2)*17*k)
	draw_colored_polygon(pts.slice(0,6),Color("101b22df"))
	draw_polyline(pts,c,1.7*k,true)
	draw_string(Art.bold,at+Vector2(-12,6)*k,"$",HORIZONTAL_ALIGNMENT_CENTER,24*k,roundi(17*k),c)
	if game.capture>0:
		Art.poly(self,at,22*k,1,Art.ICE if game.capturing==0 else Art.RED,3*k,-PI/2,-PI/2+TAU*game.capture)
