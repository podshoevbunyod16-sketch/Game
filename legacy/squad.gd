extends CharacterBody2D

const Art = preload("res://art.gd")
# health, speed, reach, impact, reload, image width, footprint, height ratio
const STATS = {
	"tank":[340,115,294,48,1.65,90,33,0.80],
	"swift":[248,177,252,29,0.88,79,28,0.81],
	"titan":[640,85,317,98,1.93,114,41,0.78],
	"jet":[280,282,338,66,1.28,115,34,0.90],
	"raven":[188,191,428,33,1.00,94,30,0.89],
	"guard":[324,105,242,23,0.64,22,28,1.0],
	"repair":[385,124,0,0,0,92,32,0.84],
	"harvester":[340,92,0,0,0,92,30,0.84],
	"hacker":[95,104,0,0,0,17,24,1.0],
	"nuke":[1600,0,0,0,0,150,70,0.90],
	"power":[900,0,0,0,0,198,80,0.88],
	"barracks":[1150,0,0,0,0,201,84,0.91],
	"arsenal":[1120,0,0,0,0,201,84,0.91],
	"comet":[990,0,0,0,0,117,64,0.95],
	"inf":[145,94,223,12,0.63,17,24,1.0],
	"heli":[224,182,272,22,0.84,150,41,0.90],
	"command":[1850,0,258,16,1.24,256,100,0.90],
	"tower":[1100,0,329,40,1.42,151,65,0.82],
	"plant":[1350,0,0,0,0,198,80,0.88],
	"citadel":[2260,0,345,52,1.54,292,111,0.91],
	"relay":[1,0,0,0,0,103,35,0.95],
	"palms":[1,0,0,0,0,91,10,1.0]
}
const SOLDIERS = [Vector2(-21,2),Vector2(4,-11),Vector2(18,9),Vector2(-4,17)]
var kind: String
var side: int
var hp: float
var maximum: float
var speed: float
var reach: float
var power: float
var reload_time: float
var width_px: float
var radius: float
var squash: float
var mobile: bool
var flying: bool
var armoured: bool
var foot: bool
var orbit_center: Vector2
var circling: bool = false
var healing: float = 0.0
var chosen: bool = false
var guard: bool = false
var objective: bool = false
var face: Vector2 = Vector2(1,-0.57)
var look_left: bool = false
var from_rear: bool = true
var shoot_target = null
var focus = null
var moving: bool = false
var goal: Vector2
var waypoints: Array[Vector2] = []
var next_scan: float = 0.0
var repath: float = 0.0
var cooldown: float = 0.0
var charge: float = -1.0
var recoil: float = 0.0
var flash: float = 0.0
var i_time: float = 0.0
var spawn_time: float = 0.0
var build_left: float = 0.0
var build_time: float = 0.0
var mark_time: float = 0.0
var trail: float = 0.0
var wound: float = 0.0
# Харвестер (Game entities.js): груз, цель-куча, возврат на сдачу.
var carry: float = 0.0
var gather_t: float = 0.0
var pile_ref = null
var returning: bool = false
# Attack-move: останавливаться на цель в радиусе, потом продолжать маршрут.
var attackmove: bool = false
# ЭМИ-оглушение (Game: u.stunned от shock-оружия).
var stunned: float = 0.0
var last_hit_at: float = -100.0
# Хакер (Game operations.js/entities.js updateHacker).
var hacker_level: int = 1
var heist_used: bool = false
var hack_mode: String = "off"
var hack_t: float = 0.0
var hack_acc: float = 0.0
var hack_pulse: float = 0.0
var capture_target = null
var capture_progress: float = 0.0
var capture_by = null
var nuke_cd: float = 0.0
# Очередь производства на здании (Game: building.queue, макс. 5).
var prod_queue: Array = []
var prod_t: float = 0.0
var body: Sprite2D
var shade: Sprite2D
var contact: Sprite2D
var men: Array[Sprite2D] = []
var man_shadows: Array[Sprite2D] = []
var hit_area: Area2D
var tag_height: float = 0.0
var art_key: String
var lift: float = 0.0
var phase: float = 0.0
var step: float = 0.0
var base_mod: Color = Color.WHITE
var show_tag: bool = true
var initial: float = 1.0

func setup(type: String, team: int, where: Vector2, factor: float = 1.0) -> void:
	kind = type
	side = team
	position = where
	goal = where
	phase = randf()*TAU
	var st: Array = STATS[kind]
	maximum = st[0]
	hp = maximum
	speed = st[1]
	reach = st[2]
	power = st[3]
	reload_time = st[4]
	width_px = float(st[5])*factor
	radius = float(st[6])*factor
	squash = st[7]
	mobile = speed > 0
	flying = kind in ["heli","jet","raven"]
	armoured = kind in ["tank","swift","titan"]
	foot = kind in ["inf","guard","hacker"]
	objective = team == 1 and not mobile
	initial = factor
	if side == 1:
		face = Vector2(-1,0.57)
		look_left = true
		from_rear = false
		if mobile:
			power *= 0.81
			speed *= 0.82
			hp *= 0.85
			maximum = hp
	cooldown = randf_range(0.3,1.15)
	if side == 0 and mobile: add_to_group("player")
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	collision_layer = 0 if mobile else 2
	collision_mask = 2 if mobile and not flying else 0
	var shape: CollisionPolygon2D = CollisionPolygon2D.new()
	var points: PackedVector2Array = PackedVector2Array()
	for i in range(12):
		points.append(Vector2.from_angle(i*TAU/12.0)*Vector2(1,0.68)*radius*(0.67 if mobile else 0.92))
	shape.polygon = points
	add_child(shape)
	if kind != "palms":
		hit_area = Area2D.new()
		hit_area.collision_layer = 4
		hit_area.collision_mask = 0
		hit_area.monitoring = false
		var c: CollisionShape2D = CollisionShape2D.new()
		var ring: CircleShape2D = CircleShape2D.new()
		ring.radius = maxf(radius,24.0)
		c.shape = ring
		hit_area.add_child(c)
		add_child(hit_area)
	art_key = kind
	if side == 1 and kind != "citadel": art_key = "foe_"+kind
	if foot:
		for i in range(4):
			var s: Sprite2D = Art.sprite(self,art_key,Vector2.ZERO,width_px*(1.02-0.02*i))
			men.append(s)
			var shadow: Sprite2D = Art.sprite(self,art_key,Vector2.ZERO,width_px,-4)
			shadow.modulate = Color(0.08,0.046,0.02,0.58)
			man_shadows.append(shadow)
		body = men[0]
	else:
		shade = Art.sprite(self,art_key,Vector2.ZERO,width_px,-4)
		shade.modulate = Color(0.075,0.043,0.025,0.50 if not flying else 0.42)
		contact = Art.sprite(self,"light",Vector2.ZERO,width_px*1.40,-5)
		contact.scale.y *= 0.49
		contact.modulate = Color(0.07,0.036,0.013,0.85)
		contact.visible = not flying
		body = Art.sprite(self,art_key,Vector2.ZERO,width_px,6 if flying else 0)
		if kind == "palms":
			base_mod = Color(randf_range(0.79,0.97),randf_range(0.85,1.0),0.84)
			look_left = randf() < 0.5
			contact.scale *= 0.49
		elif kind == "tower": look_left = side == 0
	animate(0.0,0.0)

func aim() -> Vector2:
	if foot: return position + Vector2(0,-9*initial)
	if flying: return position + Vector2(0,-lift)
	if armoured: return position + Vector2(0,-13*initial)
	return position + Vector2(0,-width_px*0.285)

func muzzle(towards: Vector2) -> Vector2:
	if armoured:
		var dir: float = -1.0 if look_left else 1.0
		var tip: Vector2 = Vector2(0.50*dir,-0.48) if from_rear else Vector2(0.55*dir,0.22)
		return position + (tip*width_px).rotated(body.rotation)
	if kind == "tower": return position+Vector2(0.375 if look_left else -0.375,-0.256)*width_px
	if foot: return position+SOLDIERS[randi()%4]*initial + Vector2(8 if not look_left else -8,-13)*initial
	if kind == "jet": return aim()+face.normalized()*width_px*0.36
	if flying: return aim() + Vector2(0.35 if not look_left else -0.35,0.1).rotated(body.rotation)*width_px
	return aim()+aim().direction_to(towards)*width_px*0.20

func top() -> Vector2:
	return position-Vector2(0,tag_height)

func contains(at: Vector2, margin: float) -> bool:
	var b: Vector2 = at-aim()
	if kind == "jet": return b.length()<width_px*0.48+margin
	if flying: return absf(b.x)<0.45*width_px+margin and absf(b.y)<0.21*width_px+margin
	if foot: return absf(b.x)<radius+margin and absf(b.y)<radius+margin
	if mobile: return absf(b.x)<width_px*0.43+margin and absf(b.y)<width_px*0.27+margin
	return absf(b.x)<0.47*width_px+margin and at.y>top().y-margin-22 and at.y<position.y+0.18*width_px+margin

func halt() -> void:
	moving = false
	attackmove = false
	focus = null
	waypoints.clear()
	goal = position
	mark_time = 0
	next_scan = 0

func patrol(dt: float) -> Vector2:
	if not circling:
		circling = true
		orbit_center = position.clamp(Vector2(153,178),Vector2(2155,1340))
		step = face.angle()-0.58
	step += dt*2.53
	var dest: Vector2 = orbit_center + Vector2.from_angle(step)*Vector2(76,49)
	return (dest-position).limit_length(84.0)*3.1

func _soldiers(time: float, dt: float) -> void:
	var rate: float = velocity.length()/maxf(1.0,speed)
	step += dt*15*rate
	for i in range(4):
		var man: Sprite2D = men[i]
		var sm: Sprite2D = man_shadows[i]
		var v: Vector2 = SOLDIERS[i]*initial
		var walk: float = sin(step+float(i)*2.8)
		man.position = v + Vector2(walk*1.1*rate,-11.4+sin(time*2.4+phase+i)*0.58-absf(walk*rate)*2.1)*initial
		man.flip_h = look_left
		man.rotation = walk*0.075*rate
		sm.position = v+Vector2(8,3)*initial
		sm.flip_h = look_left
		sm.skew = 0.91
		sm.scale.y = sm.scale.x*0.74
		man.visible = i == 0 or hp/maximum > 0.18*i
		sm.visible = man.visible
		man.modulate = Color.WHITE.lerp(Color(2.2,1.69,1.2),flash)
	tag_height = 43.0*initial

func animate(time: float, dt: float) -> void:
	flash = maxf(flash - dt*5.9,0.0)
	recoil = maxf(recoil - dt*4.4,0.0)
	if mobile and absf(face.x)>0.03: look_left = face.x<0
	if foot:
		_soldiers(time,dt)
		return
	var pivot: Vector2 = Vector2(0.5,0.73)
	var angle: float = 0.0
	var dir: float = -1.0 if look_left else 1.0
	var mirror: bool = look_left
	if armoured:
		if absf(face.y)>0.12: from_rear = face.y<0
		var tex: Texture2D = Art.pic(art_key if from_rear else art_key+"_back")
		if body.texture != tex:
			body.texture = tex
			shade.texture = tex
		pivot = Vector2(0.46,0.69) if from_rear else Vector2(0.575,0.625)
		mirror = look_left if from_rear else not look_left
		var raw: float = atan2(face.y,absf(face.x))
		angle = clampf(raw-(-0.56 if from_rear else 0.50),-0.78,0.78)*dir
	elif kind == "jet":
		pivot = Vector2(0.50,0.50)
		lift = 90.0+sin(time*3.0+phase)*3.0
		angle = face.angle()+0.686
		mirror = false
	elif flying:
		pivot = Vector2(0.50,0.53)
		lift = (72.0+sin(phase+time*2.7)*3.6)*initial
		angle = clampf(atan2(face.y,absf(face.x))*0.28-0.05,-0.34,0.15)*dir+0.023*sin(time*2.0+phase)
	elif kind == "repair":
		pivot.y = 0.68
		angle = clampf(atan2(face.y,absf(face.x))*0.44-0.24,-0.77,0.2)*dir
	elif kind == "comet": pivot.y = 0.86
	elif kind == "palms":
		pivot.y = 0.945
		angle = 0.019*sin(phase+time*1.52)
	elif kind == "relay": pivot.y = 0.80
	var base: float = width_px/body.texture.get_width()
	var h: float = base*squash*body.texture.get_height()
	var factor: float = 1.0
	if build_left>0: factor = 0.36 + 0.64*(1.0-build_left/build_time)
	var offset: Vector2 = Vector2((0.5-pivot.x)*width_px*(-1 if mirror else 1),(0.5-pivot.y)*h*factor)
	body.position = offset.rotated(angle)-Vector2(0,lift)-face.normalized()*recoil*3.6
	body.flip_h = mirror
	body.rotation = angle
	body.scale = Vector2(base,base*squash*factor)
	body.modulate = base_mod.lerp(Color(2.22,1.68,1.25),flash)
	if build_left>0: body.modulate = Color(0.66,1,1,0.72)
	shade.flip_h = mirror
	if flying:
		shade.position = Vector2(lift*0.51,8)
		shade.rotation = angle
		shade.scale = body.scale*Vector2(0.93,0.79)
	elif armoured:
		shade.position = body.position+Vector2(9,6)
		shade.rotation = angle
		shade.scale = body.scale*Vector2(1,0.82)
	else:
		var shear: float = 0.92 if kind == "palms" else 0.61
		var sy: float = 0.32 if kind == "palms" else 0.55
		var shadow_at: Vector2 = Vector2(width_px*0.055-shear*offset.y,width_px*0.08+sy*offset.y)
		shade.transform = Transform2D(Vector2(base,0),Vector2(-shear,sy)*base*squash*factor,shadow_at)
	tag_height = h*pivot.y*factor + lift + (7.0 if mobile else 3.0)
	if flying: tag_height -= 8.0
	if kind == "jet": tag_height = lift + width_px*0.61
	if hit_area != null and flying: hit_area.position.y = -lift
