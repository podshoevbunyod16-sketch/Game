extends RefCounted

const FONT = preload("res://assets/russo.ttf")
const BODY = preload("res://emoji_fallback/emoji_fallback_font.tres")
const TERRAIN = preload("res://assets/wadi.png")
const ATLAS = preload("res://assets/armor.png")
const RAW = {
	"reed":preload("res://assets/reed.png"), "lin":preload("res://assets/lin.png"), "volkova":preload("res://assets/volkova.png"),
	"arsenal":preload("res://assets/arsenal.png"), "comet":preload("res://assets/comet.png"),
	"swift":preload("res://assets/swift.png"), "swift_back":preload("res://assets/swift_back.png"),
	"titan":preload("res://assets/titan.png"), "titan_back":preload("res://assets/titan_back.png"),
	"raven":preload("res://assets/raven.png"), "guard":preload("res://assets/guard.png"), "repair":preload("res://assets/repair.png"),
	"harvester":preload("res://assets/repair.png"), "foe_harvester":preload("res://assets/repair.png"),
	"hacker":preload("res://assets/inf.png"), "foe_hacker":preload("res://assets/inf_alt.png"),
	"nuke":preload("res://assets/comet.png"), "foe_nuke":preload("res://assets/comet.png"),
	"power":preload("res://assets/plant.png"), "foe_power":preload("res://assets/plant_alt.png"),
	"barracks":preload("res://assets/arsenal.png"), "foe_barracks":preload("res://assets/arsenal.png"),
	"tank":preload("res://assets/tank_ne.png"), "tank_back":preload("res://assets/tank_sw_alt.png"),
	"foe_tank":preload("res://assets/tank_ne_alt.png"), "foe_tank_back":preload("res://assets/tank_sw.png"),
	"inf":preload("res://assets/inf.png"), "foe_inf":preload("res://assets/inf_alt.png"),
	"heli":preload("res://assets/heli.png"), "foe_heli":preload("res://assets/heli_alt.png"),
	"plant":preload("res://assets/plant.png"), "foe_plant":preload("res://assets/plant_alt.png"),
	"tower":preload("res://assets/tower_alt.png"), "foe_tower":preload("res://assets/tower.png"),
	"command":preload("res://assets/command.png"), "citadel":preload("res://assets/citadel.png"),
	"palms":preload("res://assets/palms.png"), "relay":preload("res://assets/relay.png"),
	"jet":preload("res://assets/jet.png"), "fire":preload("res://assets/flare.png"),
	"blast":preload("res://assets/blast.png"), "cloud":preload("res://assets/cloud.png")
}
const ICE = Color("59e8ff")
const BLUE = Color("21d8fa")
const RED = Color("ff5546")
const GOLD = Color("ffcb68")
const WHITE = Color("f3f7f8")
const MUTED = Color("a7becb")
const INK = Color("060f17")
static var cache: Dictionary = {}
static var add: CanvasItemMaterial
static var bold: FontVariation

static func init() -> void:
	if not cache.is_empty(): return
	bold = FontVariation.new()
	bold.base_font = FONT
	var fonts: Array[Font] = [BODY]
	bold.fallbacks = fonts
	for key in RAW:
		cache[key] = RAW[key]
	for item in [["spark",Rect2(546,160,8,26)],["treads",Rect2(438,403,41,52)],["shot",Rect2(514,289,16,28)],["oil",Rect2(262,512,50,50)]]:
		var reg: AtlasTexture = AtlasTexture.new()
		reg.atlas = ATLAS
		reg.region = item[1]
		reg.filter_clip = true
		cache[item[0]] = reg
	var radial: GradientTexture2D = GradientTexture2D.new()
	radial.width = 128
	radial.height = 128
	radial.fill = GradientTexture2D.FILL_RADIAL
	radial.fill_from = Vector2(0.5,0.5)
	radial.fill_to = Vector2(1,0.5)
	radial.gradient = Gradient.new()
	radial.gradient.offsets = PackedFloat32Array([0.0,0.22,0.55,1.0])
	radial.gradient.colors = PackedColorArray([Color.WHITE,Color(1,1,1,0.7),Color(1,1,1,0.24),Color(1,1,1,0)])
	cache["light"] = radial
	add = CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD

static func pic(key: String) -> Texture2D:
	return cache[key]

static func sprite(p: Node, key: String, at: Vector2, wide: float, depth: int = 0) -> Sprite2D:
	var s: Sprite2D = Sprite2D.new()
	s.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	s.texture = pic(key)
	s.scale = Vector2.ONE * wide / s.texture.get_width()
	s.position = at
	s.z_index = depth
	p.add_child(s)
	return s

static func poly(c: CanvasItem, at: Vector2, radius: float, y_ratio: float, col: Color, weight: float, start: float = 0.0, finish: float = TAU) -> void:
	var pts: PackedVector2Array = PackedVector2Array()
	var n: int = maxi(5,int((10 if radius>120 else 5)*(finish-start)))
	for i in range(n+1):
		var a: float = lerpf(start,finish,float(i)/n)
		pts.append(at + Vector2(cos(a),sin(a)*y_ratio)*radius)
	c.draw_polyline(pts,col,weight,true)

static func dist(a: Vector2,b: Vector2) -> float:
	return ((a-b)*Vector2(1,1.47)).length()

static func heading(v: Vector2) -> Vector2:
	return (v*Vector2(1,1.47)).normalized()*Vector2(1,0.68)

static func clock(t: float) -> String:
	var s: int = maxi(0,ceili(t))
	return "%02d:%02d" % [s/60,s%60]

static func money(n: int) -> String:
	if n < 1000: return str(n)
	return "%d %03d" % [n/1000,n%1000]
