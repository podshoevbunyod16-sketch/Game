extends Node2D

const Art = preload("res://art.gd")
const Squad = preload("res://squad.gd")
const MAP = Vector2(2304,1536)
const CELL = Vector2(36,24)
const HOME = Vector2(431,858)
const FRONT = Vector2(851,848)
const GOAL = Vector2(1988,429)
const MAX_POP = 24
const LENGTH = 400.0
const AIR_RELOAD = 34.0
const SAVE = "user://sandstorm_record.cfg"
const Ops = preload("res://operations.gd")
const PRICE = {"inf":180,"tank":450,"heli":680,"tower":400,"plant":600,"arsenal":450,"comet":780,
	"swift":290,"titan":640,"jet":720,"raven":520,"guard":380,"repair":350,"harvester":600,"hacker":450,"nuke":2000,"power":400,"barracks":700}
const DELAY = {"inf":2.2,"tank":3.8,"heli":5.2,"tower":4.0,"plant":5.0,"arsenal":4.5,"comet":6.0,
	"swift":2.7,"titan":5.0,"jet":4.4,"raven":3.7,"guard":3.5,"repair":3.1,"harvester":9.0,"hacker":7.0,"nuke":22.0,"power":7.0,"barracks":8.0}
const NAMES = {"inf":"Пехота","tank":"Танк","heli":"Вертолёт","tower":"Турель","plant":"Завод","command":"Штаб","citadel":"Цитадель",
	"arsenal":"Арсенал","comet":"Ракетная башня","swift":"Лёгкий танк","titan":"Тяжёлый танк","jet":"Самолёт","raven":"Ворон","guard":"Гвардия","repair":"Рембат","harvester":"Харвестер","hacker":"Хакер","nuke":"Ядерная шахта","power":"Электростанция","barracks":"Казармы"}
var ops: Ops = Ops.new()
var solid_buildings: Array[Squad] = []
var mobile_cells: Dictionary = {}
var next_foliage: float = 0
# Туман войны (Game terrain.js updateFog): клетка 64, виденное сохраняется.
const FOG_CELL = 64.0
const FOG_COLS = 36
const FOG_ROWS = 24
var fog_visible: PackedByteArray = PackedByteArray()
var fog_seen: PackedByteArray = PackedByteArray()
var fog_t: float = 0.0
# Энергия: Game recalcPower/prodFactor. POWER_MAP - адаптация старых видов
# downloads на BUILD_DEFS Game: command/citadel -2, tower(турель) -2,
# arsenal(арсенал) -3, comet(ракетная башня) -3, relay владельцу +8.
# Этап 9a: plant снова фабрика -3, энергию даёт отдельное здание power +10,
# казармы -2. На старте только командный центр (-2) - первая электростанция
# строится на 0.45 скорости (prodFactor), пока не даст +10.
const POWER_MAP = {"command":-2,"citadel":-2,"plant":-3,"power":10,"barracks":-2,"tower":-2,"arsenal":-3,"comet":-3,"nuke":-6}
var power_supply: Array[int] = [0,0]
var power_demand: Array[int] = [0,0]
var low_power: Array[bool] = [false,false]
var was_low_power: bool = false
var power_t: float = 0.0
# Кучи ресурсов (Game PILE_SPOTS, terrain.js): {"pos":Vector2,"amount":float,"max":float}
var piles: Array = []
var gathered: int = 0
var stats_kills: int = 0
var stats_losses: int = 0
# Подкрепления: Game scheduleReinforcements/updateReinforcements (operations.js).
var reinforce: Array[float] = [70.0,70.0]
# Сенсорный режим attack-move (Game touchCommand): следующий тап по земле.
var touch_attackmove: bool = false
var hacker_menu_open: bool = false
var hacker_pick = null
var nuke_strikes: Array = []
var nuke_mine = null
# ИИ врага (Game/js/ai.js): средства, таймеры волн/обороны, база у цитадели.
# Сложность пока НОРМА из DIFF - выбор сложности появится в меню этапа 7.
var enemy_credits: float = 9000.0
var ai_think: float = 2.2
var ai_defense: float = 2.0
var ai_next_wave: float = 68.0
var ai_wave: int = 0
var ai_alert: float = 0.0
var ai_base: Vector2 = Vector2(1988,429)
# Исследования (Game operations.js): готово/очередь по сторонам 0/1.
var research_done: Array = [{},{}]
var research_queue: Array = [null,null]
var research_mode: bool = false
var enemy_doctrine: String = "armor"
# Меню партии (этап 8): сложность/формат/карта, выбор на титульном экране.
var difficulty: String = "normal"
var format_id: String = "2v2"
var map_id: String = "dunes"
const SOUND = {"button":preload("res://assets/radio.wav"),"tap":preload("res://assets/tap.wav"),"switch":preload("res://assets/switch.wav"),"gain":preload("res://assets/gain.ogg"),"win":preload("res://assets/boom.ogg"),"hit":preload("res://assets/shot.ogg"),"boom":preload("res://assets/crumble.ogg"),"fall":preload("res://assets/drop.ogg")}

enum State { TITLE, PLAYING, PAUSED, OVER }
var state: State = State.TITLE
@onready var cam: Camera2D = $Camera
@onready var forces: Node2D = $Field/Forces
@onready var fx = $Field/Effects
@onready var ui = $Interface
@onready var terrain: Sprite2D = $Field/Terrain
var view: Vector2
var aim_cam: Vector2
var zoom_wanted: float = 1.0
var units: Array = []
var props: Array = []
var selected: Array = []
var bullets: Array = []
var decorations: Array = []
var blockers: Array = []
var nav: AStarGrid2D
var hq = null
var relay = null
var capture: float = 0.0
var capturing: int = -1
var relay_owner: int = -1
var building: bool = false
var mode: String = ""
var credits: int = 2000
var income: int = 0
var pop: int = 0
var finance_tick: float = 1.0
var air_wait: float = 0.0
var sortie: float = 0.0
var air_at: Vector2
var air_step: int = 0
var wave_tick: float = 68.0
var warned: bool = false
var cleared: int = 0
var elapsed: float = 0.0
var now: float = 0.0
var score: int = 0
var high: int = 0
var won: bool = false
var ending: float = -1.0
var demo_time: float = 0.0
var demo_step: int = 0
var hover_unit = null
var indicator_at: Vector2
var indicator: float = 0.0
var indicator_enemy: bool = false
var pointer: Vector2
var down: Vector2
var drag_last: Vector2
var drag_kind: int = 0
var drag_touch: int = -1
var drag_far: bool = false
var multi: bool = false
var touch: Dictionary = {}
var last_tap: float = -1
var last_unit = null
var hint: String = ""
var hint_time: float = 0.0
var hint_color: Color = Art.ICE
var radio: String = ""
var radio_time: float = 0.0
var radio_color: Color = Art.ICE
var muted: bool = false
var audio_guard: float = 0.0
var shake_guard: float = 0.0
var start_lock: float = 0.0
var audio_pool: Array[AudioStreamPlayer] = []
var audio_i: int = 0

func _ready() -> void:
	Art.init()
	ops.game=self
	for pair in [["general_skill",KEY_E],["missile",KEY_R],["tech_menu",KEY_V],["pace",KEY_T],["group_all",KEY_F],["group_tanks",KEY_1],["group_foot",KEY_2],["group_air",KEY_3],["group_plane",KEY_4],["group_hacker",KEY_5],["focus_home",KEY_H],["orders_stop",KEY_X],["const_menu",KEY_B],["support",KEY_Q],["shift_add",KEY_SHIFT],["map_focus",KEY_SPACE],["confirm",KEY_ENTER],["hint_help",KEY_F1]]:
		if not InputMap.has_action(pair[0]):
			InputMap.add_action(pair[0])
			var k: InputEventKey = InputEventKey.new()
			k.physical_keycode = pair[1]
			InputMap.action_add_event(pair[0],k)
	for i in range(12):
		var voice: AudioStreamPlayer = AudioStreamPlayer.new()
		add_child(voice)
		audio_pool.append(voice)
	var c: ConfigFile = ConfigFile.new()
	if c.load(SAVE)==OK: high = int(c.get_value("record","score",0))
	$Field/Orders.game = self
	$Field/Transponders.game = self
	$Field/Transponders.front = true
	# The web splash accepts a general while the map streams. A confirmed
	# choice skips the title diorama entirely, without a second Start click.
	var quick_start: bool = false
	if OS.has_feature("web") and Engine.has_singleton("JavaScriptBridge"):
		var js = Engine.get_singleton("JavaScriptBridge")
		var choice: int = int(js.eval("Number(window.sandstormOfficer || 0)",true))
		ops.choose(choice % 3)
		quick_start = choice>=3
	view = get_viewport_rect().size
	ui.build(self)
	get_viewport().size_changed.connect(_resize)
	if quick_start: _start()
	else: _title()

func is_title() -> bool:
	return state == State.TITLE

func _resize() -> void:
	view = get_viewport_rect().size
	ui.build(self)
	if state == State.TITLE: _title_cam()
	else:
		zoom_wanted = _default_zoom()
		_center(aim_cam,true)
	ui.screen()

func sound(key: String, pitch: float = 1.0, gain: float = -10.0) -> void:
	if muted: return
	if key == "tap":
		GameAudio.play(SOUND[key])
		return
	var node: AudioStreamPlayer = audio_pool[audio_i]
	audio_i = (audio_i+1)%audio_pool.size()
	node.stream = SOUND[key]
	node.pitch_scale = pitch
	node.volume_db = gain
	node.play()

func _spawn(type: String, team: int, at: Vector2, scale_by: float=1.0) -> Squad:
	var u: Squad = Squad.new()
	forces.add_child(u)
	u.setup(type,team,at,scale_by)
	if team==0 or team==1:
		var rd: Dictionary = research_done[team]
		var doc: String = _doctrine_of(team)
		if doc=="armor" and u.mobile and not u.foot: u.maximum *= 1.25; u.hp = u.maximum
		if doc=="air" and u.flying: u.maximum *= 1.2; u.hp = u.maximum; u.power *= 1.25; u.speed *= 1.15
		if doc=="cyber" and u.kind=="raven": u.power *= 1.25
		if type=="hacker" and team==1: u.hack_mode = "steal"
		if u.mobile:
			if rd.has("armor"): u.maximum *= 1.2; u.hp = u.maximum
			if rd.has("weapons"): u.power *= 1.15
			if rd.has("engines"): u.speed *= 1.15
			if rd.has("network_war"): u.power *= 1.1
			if rd.has("composite_fort") and not u.foot: u.maximum *= 1.1; u.hp = u.maximum
			if rd.has("quantum_net") and u.kind=="raven": u.power *= 1.2
			if rd.has("air_supremacy") and u.flying: u.maximum *= 1.2; u.hp = u.maximum; u.power *= 1.25; u.speed *= 1.15
		elif rd.has("composite_fort"):
			u.maximum *= 1.25
			u.hp = u.maximum
	if type=="palms": props.append(u)
	else: units.append(u)
	return u

func _fresh() -> void:
	get_tree().paused = false
	for n in forces.get_children():
		n.hide()
		n.queue_free()
	fx.clean()
	ops.reset()
	solid_buildings.clear()
	mobile_cells.clear()
	next_foliage=0.0
	_fog_reset()
	piles.clear()
	gathered = 0
	stats_kills = 0
	stats_losses = 0
	reinforce = [70.0,70.0]
	touch_attackmove = false
	hacker_menu_open = false
	hacker_pick = null
	nuke_strikes.clear()
	nuke_mine = null
	enemy_credits = float(Ops.DIFF[difficulty]["startCredits"])
	ai_think = 2.2
	ai_defense = 2.0
	ai_next_wave = maxf(52.0,float(Ops.DIFF[difficulty]["waveGap"])*0.55)
	ai_wave = 0
	ai_alert = 0.0
	ai_base = GOAL
	research_done = [{},{}]
	research_queue = [null,null]
	research_mode = false
	units.clear()
	props.clear()
	blockers.clear()
	selected.clear()
	bullets.clear()
	decorations.clear()
	touch.clear()
	hover_unit = null
	last_unit = null
	last_tap = -2
	hq = null
	relay = null
	cam.offset = Vector2.ZERO
	terrain.modulate = Color.WHITE
	mode = ""
	building = false
	wave_tick = 68.0
	warned = false
	finance_tick = 1.0
	power_supply = [0,0]
	power_demand = [0,0]
	low_power = [false,false]
	was_low_power = false
	power_t = 0.0
	cleared = 0
	credits = 2000
	income = 10
	pop = 0
	score = 0
	capture = 0
	relay_owner = -1
	capturing = -1
	air_wait = 0
	sortie = 0
	air_step = 0
	elapsed = 0
	now = 0
	ending = -1
	won = false
	indicator = 0
	radio_time = 0
	hint_time = 0
	shake_guard = 0
	audio_guard = 0
	drag_kind = 0
	drag_touch = -1
	multi = false
	ui.helping = false
	start_lock = 0.17

# The live briefing is choreographed using the exact same actors and effects as play.
func _intro(x: float, y: float) -> Vector2:
	return Vector2(1140,685)+(Vector2(x,y)-Vector2(858,394))/1.28

func _title_cam() -> void:
	var narrow: bool = view.x/view.y < 1.20
	var anchor: Vector2 = view*Vector2(0.684,0.547)
	var z: float = clampf(view.x/1280.0,0.93,1.28)
	if narrow:
		z = clampf(view.x/840.0,0.82,1.11)
		anchor = view*Vector2(0.5,0.366)
	zoom_wanted = maxf(z*1.28,_min_zoom())
	_center(Vector2(1140,685)-(anchor-view*0.5)/zoom_wanted,true)

func _title() -> void:
	_fresh()
	state = State.TITLE
	demo_step = 0
	demo_time = 0.02
	_title_cam()
	for data in [["command",0,463,453,1.03],["plant",0,1235,660,1.26],["citadel",1,943,176,0.83],["tower",1,1375,338,1.0],["relay",-1,303,666,1.1],["command",0,71,235,1.1]]:
		var st: Squad = _spawn(data[0],data[1],_intro(data[2],data[3]),data[4])
		st.show_tag = false
	for coords in [[625,341,1.04],[745,280,0.57],[1086,594,0.83],[1320,434,0.92],[538,739,1.23],[877,821,1.1],[362,217,0.7],[827,11,0.67],[88,725,0.85],[1010,776,0.6],[1453,61,0.78],[1112,92,0.54],[838,285,0.54]]:
		_spawn("palms",-1,_intro(coords[0],coords[1]),coords[2])
	for data in [["tank",0,673,539,1.48,0.93],["tank",0,819,410,1.09,0.81],["heli",0,662,251,1.35,1.0],["tank",1,1065,255,1.14,0.74],["tank",1,1190,175,0.91,0.92],["inf",0,841,601,1.05,1.0],["inf",1,1119,380,0.81,0.84],["inf",0,955,541,0.84,0.89],["tank",0,460,646,1.07,0.94],["inf",1,767,314,0.71,0.86],["tank",1,1319,198,1.0,0.75],["inf",0,660,401,0.83,0.97]]:
		var boy: Squad = _spawn(data[0],data[1],_intro(data[2],data[3]),data[4])
		boy.hp = boy.maximum*float(data[5])
		boy.show_tag = boy.kind=="tank" or boy.flying
		decorations.append(boy)
	fx.burn(_intro(958,373),101,100000)
	fx.scar(_intro(958,373),142)
	fx.burn(_intro(1221,286),69,100000)
	fx.scar(_intro(1221,286),116)
	fx.burn(_intro(364,320),54,100000)
	fx.dust(_intro(553,575),2.9)
	ui.screen()
	_redraw()

func _diorama(dt: float) -> void:
	demo_time -= dt
	if demo_time<=0:
		var script_hit: Array = [[0,3],[3,1],[6,7],[2,3],[1,6],[4,0],[7,6],[3,1],[0,4],[5,9],[8,3],[1,3]]
		var pair: Array = script_hit[demo_step%script_hit.size()]
		var source: Squad = decorations[pair[0]]
		var target: Squad = decorations[pair[1]]
		_launch(source,target,true)
		if demo_step%3==0: fx.dust(source.position+Vector2(-48,8),1.56)
		demo_step += 1
		demo_time = 0.39 if demo_step%4 else 0.74
	var chopper: Squad = decorations[2]
	chopper.position = _intro(659+sin(now*0.77)*26,249+cos(now*0.91)*9)
	for u in decorations: u.animate(now,dt)
	_flight(dt,true)

func _start() -> void:
	GameAudio.unlock()
	_fresh()
	state = State.PLAYING
	Engine.time_scale = Ops.SPEEDS[ops.speed_index]
	sound("switch",0.92,-8)
	# RTS-старт (этап 9a): у каждой стороны только командный центр,
	# дальше игрок/ИИ строят цепочку power -> barracks -> plant -> arsenal.
	hq = _spawn("command",0,HOME)
	relay = _spawn("relay",-1,Vector2(941,637))
	_spawn("citadel",1,GOAL)
	for info in [[864,838,"tank"],[754,892,"tank"],[626,962,"tank"],[805,989,"inf"],[669,819,"inf"],[702,732,"heli"]]:
		var unit: Squad = _spawn(info[2],0,Vector2(info[0],info[1]))
		unit.i_time = 2.4
	for info in [[1084,710,"tank",false],[1105,819,"inf",false],[1189,665,"inf",false],[1453,693,"tank",true],[1485,581,"inf",true],[1359,436,"tank",true],[1548,462,"heli",true],[1276,368,"inf",true],[1760,394,"tank",true],[1879,253,"tank",true],[1831,545,"inf",true],[2144,307,"inf",true]]:
		var enemy: Squad = _spawn(info[2],1,Vector2(info[0],info[1]))
		enemy.guard = info[3]
	for coord in [[190,917,0.9],[290,1041,0.79],[596,796,0.8],[470,1209,1.15],[849,1123,0.74],[1133,1028,1.24],[1253,966,0.82],[1456,868,0.92],[1576,1065,1.0],[934,508,0.82],[805,620,0.76],[1152,466,0.96],[686,482,1.13],[324,528,0.96],[1636,251,0.84],[1676,710,1.02],[2000,649,1.12],[2195,493,0.77],[1880,682,0.58],[1019,224,0.71],[590,300,1.21],[1719,913,0.81],[1279,1256,1.0],[82,598,1.03],[986,1330,1.13]]:
		_spawn("palms",-1,Vector2(coord[0],coord[1]),coord[2])
	_spawn_piles()
	var starter_harvester: Squad = _spawn("harvester",0,Vector2(560,1010))
	starter_harvester.i_time = 2.3
	_rebuild_nav()
	var fmt0: Dictionary = Ops.FORMATS[format_id]
	_spawn_squad_at(0,int(fmt0["player"]))
	_spawn_squad_at(1,int(fmt0["enemy"]))
	_select_group("all")
	_recount()
	_update_fog()
	_recalc_power()
	zoom_wanted = _default_zoom()
	_center(FRONT,true)
	_banner("Нажмите на дорогу для движения или на врага для атаки",Art.ICE,6.4)
	fx.scar(Vector2(998,801),72)
	fx.burn(Vector2(1029,774),47,7)
	fx.dust(Vector2(652,971),1.4)
	ui.screen()
	_redraw()

func _pause() -> void:
	state = State.PAUSED
	get_tree().paused = true
	_stop_drag()
	sound("button")
	ui.screen()

func _resume() -> void:
	state = State.PLAYING
	get_tree().paused = false
	start_lock = 0.15
	sound("button")
	ui.screen()

func _building_count(side: int) -> int:
	var n: int = 0
	for u in units:
		if u.side==side and not u.mobile and u.hp>0: n += 1
	return n

# Game main.js checkEndState: каждый кадр после updateAI; песочницы здесь нет.
func _check_end_state() -> void:
	if ending>=0: return
	if _building_count(0)==0:
		won = false
		ending = 1.0
		_message("База пала. Противник захватил сектор.",Art.RED,3.5)
	elif _building_count(1)==0:
		won = true
		ending = 1.1
		_message("Все постройки противника уничтожены. Сектор под контролем.",Art.GOLD,3.5)

func _finish() -> void:
	state = State.OVER
	if won: score += 600+maxi(0,int((LENGTH-elapsed)*3))
	if score>high:
		high = score
		var config: ConfigFile = ConfigFile.new()
		config.set_value("record","score",high)
		config.save(SAVE)
	_stop_drag()
	start_lock = 0.51
	sound("win" if won else "fall",1.14 if won else 0.39,-7)
	get_tree().paused = true
	ui.screen()

func _min_zoom() -> float:
	return maxf(view.x/MAP.x,view.y/MAP.y)+0.012

func _default_zoom() -> float:
	return maxf(_min_zoom(),clampf(view.x/1475.0,0.73,1.01))

func _cam_bound(at: Vector2, zoom_level: float) -> Vector2:
	var half: Vector2 = (view/zoom_level)*0.5+Vector2(2,2)
	half = half.min(MAP*0.5)
	return at.clamp(half,MAP-half)

func _center(at: Vector2, instant: bool=false) -> void:
	aim_cam = _cam_bound(at, zoom_wanted)
	if instant:
		cam.zoom = Vector2.ONE*zoom_wanted
		cam.position = aim_cam
		cam.reset_smoothing()
		cam.force_update_scroll()

func center_map(at: Vector2) -> void:
	_center(at+Vector2(0,ui.deck_height*0.39/cam.zoom.x))

func _zoom_at(ratio: float, point: Vector2) -> void:
	var previous: float = zoom_wanted
	zoom_wanted = clampf(zoom_wanted*ratio,_min_zoom(),maxf(1.82,_min_zoom()*1.54))
	_center(aim_cam+(point-view*0.5)*(1/previous-1/zoom_wanted))

func _pan(dt: float) -> void:
	var dir: Vector2 = Vector2(Input.get_axis("move_left","move_right"),Input.get_axis("move_up","move_down"))
	if dir.length()>0.05: _center(aim_cam+dir.normalized()*dt*619/zoom_wanted)
	var z: float = lerpf(cam.zoom.x,zoom_wanted,1.0-exp(-13.5*dt))
	cam.zoom = Vector2.ONE*z
	cam.position = _cam_bound(aim_cam,z)
	if cam.get_screen_center_position().distance_to(_cam_bound(cam.get_screen_center_position(),z))>3.0: cam.reset_smoothing()

func screen_point(p: Vector2) -> Vector2:
	return get_canvas_transform().affine_inverse()*p

func pointer_world() -> Vector2:
	return screen_point(pointer)

func _redraw() -> void:
	$Field/Orders.queue_redraw()
	$Field/Transponders.queue_redraw()

func _process(dt: float) -> void:
	var real_dt: float = dt/Engine.time_scale
	start_lock = maxf(0.0,start_lock-real_dt)
	if state == State.PLAYING:
		_pan(real_dt)
		hover_unit = _pick(pointer_world(),false) if not ui.is_blocking(pointer) else null
		ui.refresh()
		_redraw()
	elif state == State.TITLE:
		_redraw()

func _physics_process(dt: float) -> void:
	if state!=State.PLAYING and state!=State.TITLE: return
	# Game main.js loop: dt = min(rawDt, 0.05) - защита от телепортации при лагах.
	dt = minf(dt,0.05)
	now += dt
	# Частицы/эффекты: fx.cycle нужен и на TITLE, поэтому до симуляции;
	# в Game updateParticles идёт шагом 7 после снарядов (entities.js updateWorld).
	fx.cycle(dt,now,1.0+cleared*0.5,cam.position)
	if now>=next_foliage:
		next_foliage=now+0.085
		for p in props:
			if _visible(p.position): p.animate(now,dt)
	if state == State.TITLE:
		_diorama(dt)
		return
	if ending>=0:
		ending -= dt
		if ending<=0: _finish()
		return
	indicator -= dt
	radio_time -= dt
	hint_time -= dt
	audio_guard -= dt
	shake_guard -= dt
	air_wait = maxf(0,air_wait-dt)
	# Порядок мира - Game/js/entities.js updateWorld, раздел 13 задания:
	# 1. Исследования (updateResearch).
	_update_research(dt)
	# 2. Подкрепления (updateReinforcements).
	_update_reinforcements(dt)
	# 3. Шоковые дуги - этап 7, вызова пока нет.
	# 4. Здания: производство/стройка/финансы/захват relay.
	_economy(dt)
	# 5. Юниты: индекс нужен _separation внутри _motion.
	_index_mobiles()
	for u in units:
		_step_unit(u,dt)
	# 6. Снаряды.
	_flight(dt,false)
	# 7. Частицы - fx.cycle выше (нужен и на TITLE).
	# 8. Ядерные/спец-удары: ракета Ops и авиаудар.
	ops.update(dt)
	_update_nukes(dt)
	if sortie>0: _strike(dt)
	# 9. Разделение юнитов интегрировано в _motion/_separation шага 5.
	# 10. Погибшие удаляются сразу в _damage (units.erase там же).
	# 11. Время мира.
	elapsed += dt
	# 12. Туман каждые 0.18 с; энергия каждые 0.5 с.
	fog_t -= dt
	if fog_t<=0:
		fog_t = 0.18
		_update_fog()
	power_t -= dt
	if power_t<=0:
		power_t = 0.5
		_recalc_power()
	# Отдельно за кадр в Game: updateAI, затем checkEndState; камера/UI - в _process.
	_update_ai(dt)
	_check_end_state()

func _rebuild_nav() -> void:
	nav = AStarGrid2D.new()
	nav.region = Rect2i(0,0,64,64)
	nav.cell_size = CELL
	nav.offset = CELL*0.5
	nav.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	nav.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	nav.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	nav.update()
	blockers.clear()
	solid_buildings.clear()
	for ob in units+props:
		if not ob.mobile and ob.hp>0:
			blockers.append(ob)
			if ob.kind!="palms": solid_buildings.append(ob)
	for j in range(64):
		for i in range(64):
			var cell: Vector2i = Vector2i(i,j)
			var p: Vector2 = (Vector2(cell)+Vector2.ONE*0.5)*CELL
			if _edge(p): nav.set_point_solid(cell)
	for b in blockers:
		var c: Vector2i = _id(b.position)
		var rad: float = b.radius+35.0
		for ix in range(maxi(0,c.x-5),mini(64,c.x+6)):
			for iy in range(maxi(0,c.y-5),mini(64,c.y+6)):
				var cell: Vector2i = Vector2i(ix,iy)
				if Art.dist(b.position,nav.get_point_position(cell)) < rad: nav.set_point_solid(cell)

func _edge(p: Vector2) -> bool:
	return p.x<66 or p.x>2240 or p.y<115 or p.y>1400 or (p.x<585 and p.y<396-p.x*0.19) or (p.x>1760 and p.y>1970-p.x*0.47)

func _id(p: Vector2) -> Vector2i:
	return Vector2i((p/CELL).floor().clamp(Vector2.ZERO,Vector2(63,63)))

func _free_cell(p: Vector2) -> Vector2i:
	var c: Vector2i = _id(p)
	if not nav.is_point_solid(c): return c
	for r in range(1,20):
		var lowest: float = INF
		var best: Vector2i = c
		for x in range(maxi(0,c.x-r),mini(64,c.x+r+1)):
			for y in range(maxi(0,c.y-r),mini(64,c.y+r+1)):
				var trial: Vector2i = Vector2i(x,y)
				if nav.is_point_solid(trial): continue
				var d: float = Art.dist(p,nav.get_point_position(trial))
				if d < lowest:
					best = trial
					lowest = d
		if lowest<INF: return best
	return Vector2i(24,35)

func _clear_line(a: Vector2, b: Vector2) -> bool:
	var count: int = ceili(Art.dist(a,b)/15.0)
	for i in range(1,count+1):
		if nav.is_point_solid(_id(a.lerp(b,float(i)/count))): return false
	return true

func _route(u: Squad, point: Vector2) -> void:
	u.waypoints.clear()
	var dest: Vector2 = point.clamp(Vector2(85,133),Vector2(2215,1390))
	if not u.flying:
		var a: Vector2i = _free_cell(u.position)
		var b: Vector2i = _free_cell(dest)
		if b!=_id(dest): dest = nav.get_point_position(b)
		if not _clear_line(u.position,dest):
			var path: Array[Vector2i] = nav.get_id_path(a,b)
			var from: Vector2 = u.position
			var last: Vector2 = nav.get_point_position(a)
			for step in path:
				var next: Vector2 = nav.get_point_position(step)
				if not _clear_line(from,next):
					u.waypoints.append(last)
					from = last
				last = next
	u.waypoints.append(dest)
	u.circling = false
	u.goal = dest
	u.moving = true

func _direct(a: Squad,b: Squad) -> bool:
	if a.flying or b.flying: return true
	var from: Vector2 = a.position*Vector2(1,1.47)
	var to: Vector2 = b.position*Vector2(1,1.47)
	for ob in solid_buildings:
		if ob == a or ob == b: continue
		var center: Vector2 = ob.position*Vector2(1,1.47)
		if center.distance_to(Geometry2D.get_closest_point_to_segment(center,from,to)) < ob.radius*0.87: return false
	return true

func _in_range(a: Squad,b: Squad) -> bool:
	return Art.dist(a.position,b.position) <= a.reach+b.radius*0.48 and _direct(a,b)

func _alive(obj) -> bool:
	return is_instance_valid(obj) and obj.hp>0

func _find_target(u: Squad) -> void:
	var locked: bool = _alive(u.focus)
	if locked and _in_range(u,u.focus):
		u.shoot_target = u.focus
		u.moving = false
		u.waypoints.clear()
		return
	u.shoot_target = null
	var best: float = INF
	var approach = null
	var near: float = u.reach+164 if u.guard else u.reach+215
	for other in units:
		if other.side<0 or other.side==u.side or other.hp<=0: continue
		var d: float = Art.dist(u.position,other.position)-other.radius*0.48
		if u.side==1 and d<near:
			near = d
			approach = other
		# Приоритет Game acquireTarget: юниты ближе на 55, здания дальше на 40.
		var score: float = d+(40.0 if not other.mobile else -55.0)
		if d>u.reach or score>=best: continue
		if u.moving and u.side==0 and u.armoured and u.velocity.length()>15 and u.velocity.normalized().dot(u.position.direction_to(other.position))<0.51: continue
		if _direct(u,other):
			best = score
			u.shoot_target = other
	if not u.mobile: return
	if u.side==1:
		if _alive(u.shoot_target):
			u.moving = false
			if not u.attackmove: u.waypoints.clear()
			return
		if approach != null:
			u.guard = false
			u.focus = approach
		elif not u.guard: u.focus = hq
	if u.attackmove and !_alive(u.focus):
		# Attack-move: стоять и бить цель в радиусе, потом идти дальше
		# по сохранённым waypoints (focus у маршрута нет, halt их не чистит).
		if _alive(u.shoot_target): u.moving = false
		elif not u.waypoints.is_empty(): u.moving = true
		return
	if _alive(u.focus) and u.repath<=0:
		u.repath = 0.74+randf()*0.26
		var target: Vector2 = u.focus.position
		if not u.focus.mobile:
			target += Art.heading(u.position-target)*(u.focus.radius+60.0)
		if not u.moving or Art.dist(target,u.goal)>55: _route(u,target)

# Only neighbours in the nine nearby cells can push a moving unit.
func _index_mobiles() -> void:
	mobile_cells.clear()
	for u in units:
		if not u.mobile: continue
		var cell: Vector2i = Vector2i(u.position/Vector2(112,80))
		if not mobile_cells.has(cell): mobile_cells[cell]=[]
		mobile_cells[cell].append(u)

func _separation(u: Squad) -> Vector2:
	var push: Vector2=Vector2.ZERO
	var cell: Vector2i=Vector2i(u.position/Vector2(112,80))
	for x in range(cell.x-1,cell.x+2):
		for y in range(cell.y-1,cell.y+2):
			var bucket: Vector2i=Vector2i(x,y)
			if not mobile_cells.has(bucket): continue
			for other in mobile_cells[bucket]:
				if other==u or other.flying!=u.flying: continue
				var r: float = u.radius+other.radius+8
				var diff: Vector2=(u.position-other.position)*Vector2(1,1.47)
				if diff.length_squared()>=r*r: continue
				var spacing: float=diff.length()
				if spacing<0.1: diff=Vector2.from_angle(u.phase)
				push += diff.normalized()*Vector2(1,0.68)*(r-spacing)*1.85
	return push

func _motion(u: Squad,dt: float) -> void:
	var desired: Vector2 = Vector2.ZERO
	if u.moving and not u.waypoints.is_empty():
		var dest: Vector2 = u.waypoints[0]
		var d: float = Art.dist(dest,u.position)
		if d<21.0:
			u.waypoints.remove_at(0)
			if u.waypoints.is_empty(): u.moving = false
		else:
			var pace: float = u.speed
			if u.side==0 and ops.speed_buff>0: pace *= 1.25
			if not u.flying and absf(u.position.y-road(u.position.x))<63: pace*=1.16
			if u.waypoints.size()==1: pace *= clampf(d/55,0.53,1.0)
			desired = Art.heading(dest-u.position)*pace
	if u.kind=="jet" and not u.moving: desired=u.patrol(dt)
	var wish: Vector2 = desired+_separation(u).limit_length(u.speed*0.83)
	if u.position.x<=72 and wish.x<0: wish.x = 0
	if u.position.x>=2230 and wish.x>0: wish.x = 0
	if u.position.y<=120 and wish.y<0: wish.y = 0
	if u.position.y>=1400 and wish.y>0: wish.y = 0
	u.velocity = u.velocity.lerp(wish,1.0-exp(-dt*(8.0 if u.armoured else 12.0)))
	if u.velocity.length()>0.9:
		u.move_and_slide()
		if (u.moving or u.kind=="jet") and u.velocity.length()>14:
			u.face = u.velocity.normalized()
			u.trail -= dt
			if u.trail<0 and not u.flying:
				u.trail = 0.26 if u.armoured else 0.48
				var ground: Vector2 = u.position-u.face*23
				if _visible(ground):
					if u.armoured: fx.tread(ground,u.face)
					fx.dust(ground,0.9 if u.armoured else 0.43)
	else: u.velocity = Vector2.ZERO

func _step_unit(u: Squad,dt: float) -> void:
	u.i_time = maxf(u.i_time-dt,0)
	u.mark_time -= dt
	u.healing = maxf(u.healing-dt,0)
	u.cooldown -= dt*(2.0 if u.side==0 and ops.general=="armor" and ops.buff>0 else 1.0)
	u.next_scan -= dt
	u.repath -= dt
	if u.stunned>0:
		u.stunned = maxf(0,u.stunned-dt)
		if u.mobile or u.flash>0 or u.recoil>0: u.animate(now,dt)
		return
	if u.mobile and (u.side==0 or u.side==1) and research_done[u.side].has("nanites") and now-u.last_hit_at>8:
		u.hp = minf(u.maximum,u.hp+u.maximum*0.01*dt)
	if u.build_left>0:
		var pf: float = _prod_factor(u.side) if u.side==0 or u.side==1 else 1.0
		u.build_left = maxf(0,u.build_left-dt*pf)
		u.hp = minf(u.maximum,u.hp+dt*pf*u.maximum*0.66/u.build_time)
		if u.build_left==0:
			ops.built(u)
			fx.floating(u.top(),"Готово",Art.ICE)
			sound("gain",1.19,-13)
		u.animate(now,dt)
		return
	if u.kind=="harvester":
		_step_harvester(u,dt)
		u.animate(now,dt)
		return
	if u.kind=="hacker":
		_step_hacker(u,dt)
		u.animate(now,dt)
		return
	if not u.mobile and PRODUCER_OF.has(u.kind) and not u.prod_queue.is_empty():
		var pf: float = _prod_factor(u.side) if u.side==0 or u.side==1 else 1.0
		if (u.side==0 or u.side==1) and _doctrine_of(u.side)=="armor" and PRODUCER_OF.get(u.kind)=="veh": pf /= 0.85
		u.prod_t -= dt*pf
		if u.prod_t<=0: _spawn_from_queue(u)
	if u.reach>0 and u.next_scan<=0:
		u.next_scan = randf_range(0.13,0.19)
		_find_target(u)
	if u.mobile: _motion(u,dt)
	if _alive(u.shoot_target):
		if not u.moving and u.mobile and u.kind!="jet": u.face = u.position.direction_to(u.shoot_target.position)
		if u.kind == "tower": u.look_left = u.shoot_target.position.x>u.position.x
		if u.cooldown<=0:
			if u.charge<0:
				u.charge = 0.30 if u.side==1 else 0.08
			else:
				u.charge -= dt
				if u.charge<=0:
					u.charge = -1
					if _in_range(u,u.shoot_target):
						_launch(u,u.shoot_target,false)
						u.cooldown = u.reload_time*randf_range(0.94,1.06)
	else: u.charge = -1
	if u.hp < u.maximum*0.46 and not u.foot:
		u.wound -= dt
		if u.wound<0 and _visible(u.position):
			u.wound = 0.39
			fx.cloud(u.aim(),maxf(29,u.width_px*0.39),Vector2(22,-54),Color(0.33,0.32,0.30,0.64),1.46)
	if u.mobile or u.flash>0 or u.recoil>0: u.animate(now,dt)

# --- Туман войны: Game/js/terrain.js updateFog (каждые 0.18 с в цикле) ---
# Юнит видит на sight из UNIT_DEFS (фолбэк 320, как || 320 в Game),
# здание игрока - на 540. Старые виды downloads мапятся на новые из Game.
# Энергия: Game/js/entities.js recalcPower (каждые 0.5 с, без строящихся)
# и prodFactor: lowPower -> 0.45; logistics x1.2 подключится в этапе 7
# вместе с исследованиями (в Game: entities.js:689).
func _recalc_power() -> void:
	for side in [0,1]:
		var supply: int = 0
		var demand: int = 0
		for u in units:
			if u.side!=side or u.hp<=0 or u.build_left>0 or u.mobile: continue
			var p: int = int(POWER_MAP.get(u.kind,0))
			if p>0: supply += p
			else: demand += -p
		if relay_owner==side: supply += 8
		power_supply[side] = supply
		power_demand[side] = demand
		low_power[side] = supply<demand
	if low_power[0] and not was_low_power:
		_message("Нехватка энергии! Производство замедлено.",Art.RED,3.5)
	was_low_power = low_power[0]

func _prod_factor(side: int) -> float:
	var f: float = 0.45 if low_power[side] else 1.0
	if research_done[side].has("logistics"): f *= 1.2
	return f

# Исследования: Game/js/operations.js beginResearch/updateResearch.
# Доктрина стороны: игрок - выбор на титульном экране (ops.general),
# враг - enemy_doctrine (выбор в UI - следующим подшагом после 7b).
func _doctrine_of(side: int) -> String:
	if side==1: return enemy_doctrine
	return ops.general if Ops.GAME_GENERALS.has(ops.general) else "air"

func _has_building(side: int,kind: String) -> bool:
	for u in units:
		if u.side==side and not u.mobile and u.hp>0 and u.build_left<=0 and u.kind==kind: return true
	return false

func _has_armory(side: int) -> bool:
	return _has_building(side,"arsenal")

func _research_available_keys(side: int) -> Array:
	var out: Array = []
	var doc: String = _doctrine_of(side)
	for key in Ops.TECHS:
		var t: Dictionary = Ops.TECHS[key]
		if not t.has("general") or str(t["general"])==doc: out.append(key)
	return out

func _begin_research(key: String,side: int=0) -> bool:
	if not Ops.TECHS.has(key): return false
	var tech: Dictionary = Ops.TECHS[key]
	var deny: String = ""
	if tech.has("general") and str(tech["general"])!=_doctrine_of(side): deny = "Недоступно для выбранной доктрины"
	elif research_done[side].has(key): deny = "Уже исследовано"
	elif research_queue[side]!=null: deny = "Лаборатория занята"
	elif not _has_armory(side): deny = "Нужен арсенал"
	if deny!="":
		if side==0: _banner(deny,Art.GOLD,2.4)
		return false
	var cost: float = float(tech["cost"])
	if side==0:
		if credits<int(cost):
			_banner("Не хватает средств: нужно %d" % int(cost),Art.RED,2.2)
			return false
		credits -= int(cost)
	else:
		if enemy_credits<cost: return false
		enemy_credits -= cost
	research_queue[side] = {"key":key,"progress":0.0}
	return true

func _apply_research(side: int,key: String) -> void:
	for u in units:
		if u.side!=side or u.hp<=0: continue
		match key:
			"armor":
				if u.mobile: u.maximum *= 1.2; u.hp *= 1.2
			"weapons":
				if u.mobile: u.power *= 1.15
			"engines":
				if u.mobile: u.speed *= 1.15
			"network_war":
				if u.mobile: u.power *= 1.1
			"composite_fort":
				if not u.mobile: u.maximum *= 1.25; u.hp *= 1.25
				elif not u.foot: u.maximum *= 1.1; u.hp *= 1.1
			"quantum_net":
				if u.kind=="raven": u.power *= 1.2
			"air_supremacy":
				if u.flying: u.maximum *= 1.2; u.hp *= 1.2; u.power *= 1.25; u.speed *= 1.15

func _update_research(dt: float) -> void:
	for side in [0,1]:
		var q = research_queue[side]
		if q==null or not _has_armory(side): continue
		q["progress"] = float(q["progress"])+dt*_prod_factor(side)/float(Ops.TECHS[q["key"]]["time"])
		if float(q["progress"])<1.0: continue
		var key: String = str(q["key"])
		research_done[side][key] = true
		research_queue[side] = null
		_apply_research(side,key)
		if side==0:
			_message("Исследовано: "+str(Ops.TECHS[key]["name"]),Art.ICE,4.0)
			sound("gain",1.19,-13)

func _fog_reset() -> void:
	fog_visible.resize(FOG_COLS*FOG_ROWS)
	fog_seen.resize(FOG_COLS*FOG_ROWS)
	fog_visible.fill(0)
	fog_seen.fill(0)
	fog_t = 0.0

func _fog_at(p: Vector2) -> bool:
	if fog_visible.size()!=FOG_COLS*FOG_ROWS: return true
	var c: int = clampi(int(p.x/FOG_CELL),0,FOG_COLS-1)
	var r: int = clampi(int(p.y/FOG_CELL),0,FOG_ROWS-1)
	return fog_visible[r*FOG_COLS+c]==1

func _sight_of(u: Squad) -> float:
	if not u.mobile: return 540.0
	var legacy: Dictionary = {"inf":"rifle","swift":"light_tank","titan":"heavy_tank","jet":"plane","raven":"emp_drone","guard":"rpg"}
	var key: String = legacy.get(u.kind,u.kind)
	var base: float = float(Ops.UNIT_DEFS[key].get("sight",320)) if Ops.UNIT_DEFS.has(key) else 320.0
	if u.side==0 or u.side==1:
		if research_done[u.side].has("optics"): base *= 1.25
		if research_done[u.side].has("network_war"): base *= 1.2
	return base

func _update_fog() -> void:
	if fog_seen.size()!=FOG_COLS*FOG_ROWS: _fog_reset()
	fog_visible = fog_seen.duplicate()
	for u in units:
		if u.side!=0 or u.hp<=0: continue
		var rad: float = _sight_of(u)
		var c0: int = clampi(int((u.position.x-rad)/FOG_CELL),0,FOG_COLS-1)
		var c1: int = clampi(int((u.position.x+rad)/FOG_CELL),0,FOG_COLS-1)
		var r0: int = clampi(int((u.position.y-rad/1.47)/FOG_CELL),0,FOG_ROWS-1)
		var r1: int = clampi(int((u.position.y+rad/1.47)/FOG_CELL),0,FOG_ROWS-1)
		for r in range(r0,r1+1):
			for c in range(c0,c1+1):
				var center: Vector2 = Vector2((float(c)+0.5)*FOG_CELL,(float(r)+0.5)*FOG_CELL)
				if Art.dist(center,u.position)<=rad:
					var idx: int = r*FOG_COLS+c
					fog_visible[idx] = 1
					fog_seen[idx] = 1

func _visible(p: Vector2) -> bool:
	return Rect2(Vector2.ZERO,view).has_point(get_canvas_transform()*p)

# Бой по Game entities.js (spawnProjectile/impactProjectile/damage):
# тип снаряда, splash и shock берутся из таблиц этапа 1, старые виды
# downloads мапятся на Game-ключи (как _sight_of в тумане).
func _game_def(kind: String) -> Dictionary:
	var legacy: Dictionary = {"inf":"rifle","guard":"rpg","swift":"light_tank","titan":"heavy_tank","jet":"plane","raven":"emp_drone","tower":"turret","arsenal":"armory","comet":"rocket_tower","citadel":"command"}
	var key: String = legacy.get(kind,kind)
	if Ops.UNIT_DEFS.has(key): return Ops.UNIT_DEFS[key]
	if Ops.BUILD_DEFS.has(key): return Ops.BUILD_DEFS[key]
	if Ops.BUILD_DEFS.has(kind): return Ops.BUILD_DEFS[kind]
	return {}

func _armor_cat(u: Squad) -> String:
	if u.foot: return "inf"
	return "veh" if u.mobile else "building"

func _impact_damage(b: Dictionary,at: Vector2) -> void:
	var target = b["target"]
	if _alive(target):
		_damage(target,float(b["power"]),str(b.get("proj","shell")))
		if float(b.get("shock",0.0))>0 and _alive(target) and target.mobile:
			target.stunned = maxf(target.stunned,float(b["shock"]))
	var splash: float = float(b.get("splash",0.0))
	if splash<=0: return
	for e in units.duplicate():
		if e==target or e.side==int(b.get("side",0)) or e.side<0 or e.hp<=0: continue
		if Art.dist(at,e.position)<=splash+e.radius*0.48:
			_damage(e,float(b["power"])*0.5,str(b.get("proj","shell")))

func _launch(u: Squad, victim: Squad, demo: bool) -> void:
	var at: Vector2 = u.muzzle(victim.aim())
	var dst: Vector2 = victim.aim()
	var size: float = 0.44 if u.foot else (0.70 if u.flying else 1.0)
	var power: float = u.power*2.0 if u.kind=="guard" and not victim.mobile else u.power
	var gdef: Dictionary = _game_def(u.kind)
	var proj: String = str(gdef.get("proj","shell"))
	var splash: float = float(gdef.get("splash",0.0))
	if not u.mobile and gdef.has("weapon"):
		proj = str(gdef["weapon"].get("proj","shell"))
		splash = float(gdef["weapon"].get("splash",0.0))
	var shock: float = float(gdef.get("shock",0.0))
	var sec: float = clampf(dst.distance_to(at)/(730.0 if demo else 825.0),0.13,0.58)
	if not demo and not _visible(at) and not _visible(dst):
		bullets.append({"body":null,"start":at,"end":dst,"target":victim,"progress":0.0,"scale":size,"sec":sec,"power":power,"proj":proj,"splash":splash,"side":u.side,"shock":shock})
		return
	if demo: size *= 1.28
	u.recoil = 1.0
	fx.flash(at,dst,size)
	if size>0.8: fx.cloud(at,32*size,Vector2(19,-13),Color(2,1.8,1.5,0.44),0.63)
	var bolt: Area2D = Area2D.new()
	bolt.collision_layer=0
	bolt.collision_mask=0
	bolt.monitoring=false
	bolt.position = at
	fx.add_child(bolt)
	var core: Sprite2D = Art.sprite(bolt,"spark",Vector2.ZERO,7.2*size,8)
	core.scale.y *= 1.44
	core.material = Art.add
	core.modulate = Color(1,0.88,0.53)
	var halo: Sprite2D = Art.sprite(bolt,"light",Vector2.ZERO,17*size,8)
	halo.scale.y *= 3.0
	halo.modulate = Color(1,0.27,0.048,0.88)
	halo.material = Art.add
	var tail: Line2D = Line2D.new()
	tail.points = PackedVector2Array([Vector2(0,4),Vector2(0,74*size)])
	tail.width = 2*size
	tail.z_index = 7
	tail.gradient = Gradient.new()
	tail.gradient.colors = PackedColorArray([Color(1,0.66,0.16,0.96),Color(1,0.1,0,0.0)])
	tail.material = Art.add
	bolt.add_child(tail)
	bullets.append({"body":bolt,"start":at,"end":dst,"target":victim,"progress":0.0,"scale":size,"sec":sec,"power":power,"proj":proj,"splash":splash,"side":u.side,"shock":shock})
	if not demo and audio_guard<=0 and _visible(at):
		audio_guard = 0.065
		sound("hit",randf_range(0.51,0.68) if size>0.8 else randf_range(1.04,1.39),-7 if size>0.8 else -15)

func _flight(dt: float, demo: bool) -> void:
	for i in range(bullets.size()-1,-1,-1):
		var b: Dictionary = bullets[i]
		b.progress += dt/b.sec
		var item: Area2D = b.body
		if _alive(b.target): b.end = b.target.aim()
		var a: Vector2 = b.start
		var v: Vector2 = b.end
		if item!=null:
			item.position = a.lerp(v,minf(b.progress,1.0))
			item.rotation = a.angle_to_point(v)+PI/2
		if b.progress<1.0: continue
		if item!=null: item.queue_free()
		bullets.remove_at(i)
		if not _visible(v):
			if not demo: _impact_damage(b,v)
			continue
		var p: Vector2 = v+Vector2(randf_range(-14,14),randf_range(-5,9))
		if b.scale>0.61:
			fx.blast(p,randf_range(32,48)*b.scale)
			if not demo and _visible(p): sound("boom",randf_range(0.62,0.94),-16)
		else:
			fx.glow(p,42,Color(1,0.64,0.24),0.17)
			fx.debris(p,0.34)
		if not demo: _impact_damage(b,v)

func _damage(u: Squad, points: float, proj: String="shell") -> void:
	if u.i_time>0 or u.hp<=0 or ending>=0: return
	u.last_hit_at = now
	var mult: float = float(Ops.ARMOR_MOD.get(proj,Ops.ARMOR_MOD["shell"]).get(_armor_cat(u),1.0))
	u.hp -= points*mult
	u.flash = 1
	if u==hq and radio_time<=0: _message("Штаб под атакой! Верните отряд на базу.",Art.RED,3.3)
	if u.hp>0: return
	u.hp = 0
	if u.side==1: stats_kills += 1
	elif u.side==0: stats_losses += 1
	var big: bool = not u.mobile
	if not u.foot: fx.rubble(u)
	if big or _visible(u.position): fx.blast(u.position,164.0 if big else (33.0 if u.foot else 89.0),not u.foot)
	if _visible(u.position):
		sound("boom",0.31 if big else 0.46,-5)
		sound("fall",0.37,-7)
		if (u.kind!="inf" or big) and shake_guard<=0:
			shake_guard = 0.28
			Juice.shake(cam,6.2 if big else 2.6)
	if u.side==1:
		var prize: int = 320 if big else (48 if u.kind=="inf" else 90)
		credits += prize
		score += 600 if big else prize+20
		fx.floating(u.aim(),"+%d" % prize,Art.GOLD)
		if big:
			cleared += 1
			ai_next_wave = minf(7.0,ai_next_wave)
			warned = false
			if cleared==1:
				_message("ПЕРЕХВАТ   /   Враг вызывает авиацию",Art.GOLD,4.6)
				terrain.modulate = Color(1.04,0.98,0.90)
			elif cleared==2:
				_message("ПОСЛЕДНИЙ РУБЕЖ   /   Осталась одна цель",Art.RED,4.6)
				terrain.modulate = Color(1.10,0.92,0.80)
			elif cleared==3:
				_message("Все постройки противника уничтожены",Art.GOLD,4.6)
	# Победа/поражение теперь только в _check_end_state по числу зданий.
	if big and u.side==0: ops.lost(u)
	if u==hq: hq = null
	if u==nuke_mine: nuke_mine = null
	units.erase(u)
	selected.erase(u)
	if hover_unit==u: hover_unit = null
	if last_unit==u: last_unit = null
	u.queue_free()
	if big: _rebuild_nav()
	_recount()

func _recount() -> void:
	pop = 0
	income = 4 + (10 if relay_owner==0 else 0)
	for u in units:
		if u.side==0:
			if u.mobile: pop+=1
			if u.kind=="plant" and u.build_left<=0: income+=6

# Кучи и харвестер: Game/js/entities.js (spawnPile, findDropoff, gather/return
# в updateUnit). Координаты PILE_SPOTS из мира 3200x2560 пересчитаны под
# нынешнее поле 2304x1536; количество - из UNIT_DEFS.harvester (300, 2.1 с).
func _spawn_piles() -> void:
	piles.clear()
	var kb: Vector2 = Vector2(MAP.x/float(Ops.WORLD_W),MAP.y/float(Ops.WORLD_H))
	for i in range(Ops.PILE_SPOTS.size()):
		var amount: float = float(Ops.PILE_AMOUNTS[i])*float(Ops.MAPS[map_id]["resources"])
		piles.append({"pos":Vector2(Ops.PILE_SPOTS[i].x*kb.x,Ops.PILE_SPOTS[i].y*kb.y),"amount":amount,"max":amount})

func _nearest_pile(from: Vector2) -> Dictionary:
	var best: Dictionary = {}
	var bd: float = INF
	for p in piles:
		if float(p["amount"])<=0: continue
		var d: float = Art.dist(from,p["pos"])
		if d<bd:
			bd = d
			best = p
	return best

func _find_dropoff(from: Vector2,side: int=0):
	var best = null
	var bd: float = INF
	for u in units:
		if u.side!=side or u.hp<=0 or u.build_left>0 or u.mobile: continue
		if u.kind not in ["command","plant"]: continue
		var d: float = Art.dist(from,u.position)
		if d<bd:
			bd = d
			best = u
	return best

# Хакер: Game/js/operations.js (hackerLevel/hackerRange/hackerIncome/
# upgradeHacker/hackerHeist) и entities.js updateHacker/captureBuilding.
func _hacker_level(u: Squad) -> int:
	return clampi(u.hacker_level,1,30)

func _hacker_range(u: Squad) -> float:
	var r: float = 150.0+float(_hacker_level(u)-1)*20.0
	if _doctrine_of(u.side)=="cyber": r += 100.0
	return r

func _hacker_near_enemy_building(u: Squad) -> bool:
	var foe: int = 1-u.side
	var rng: float = _hacker_range(u)
	for b in units:
		if b.side==foe and not b.mobile and b.hp>0 and Art.dist(u.position,b.position)<=rng+b.radius*0.48: return true
	return false

func _hacker_income(u: Squad) -> float:
	var base: float = (50.0 if _hacker_near_enemy_building(u) else 25.0)+float(_hacker_level(u)-1)*50.0
	if _doctrine_of(u.side)=="cyber": base *= 1.25
	if research_done[u.side].has("networks"): base *= 1.25
	if research_done[u.side].has("quantum_net"): base *= 1.5
	return base

func _selected_hacker():
	for u in selected:
		if u.kind=="hacker" and u.hp>0: return u
	return null

func _upgrade_hacker(u: Squad) -> bool:
	if u==null or u.kind!="hacker" or _hacker_level(u)>=30: return false
	var cost: int = 25+_hacker_level(u)*5
	if credits<cost:
		_banner("Не хватает средств: нужно %d" % cost,Art.RED,2.2)
		return false
	credits -= cost
	u.hacker_level = _hacker_level(u)+1
	fx.floating(u.top(),"УРОВЕНЬ %d" % u.hacker_level,Art.ICE)
	sound("gain",1.19,-13)
	return true

func _hacker_heist(u: Squad) -> bool:
	if u==null or u.kind!="hacker" or _hacker_level(u)<5 or u.heist_used: return false
	if not _hacker_near_enemy_building(u):
		_banner("Подойдите к вражескому зданию на дистанцию взлома",Art.GOLD,2.4)
		return false
	var balance: int = maxi(0,int(enemy_credits))
	if balance<=0:
		_banner("Счёт противника пуст",Art.GOLD,2.4)
		return false
	var amount: int = balance if balance<=5000 else randi_range(5000,balance)
	enemy_credits -= float(amount)
	credits += amount
	u.heist_used = true
	_message("Сеть взломана: +$%d" % amount,Art.GOLD,4.0)
	sound("gain",1.3,-9)
	return true

func _set_hacker_mode(u: Squad,mode: String) -> void:
	if u==null: return
	if u.capture_target!=null and is_instance_valid(u.capture_target) and u.capture_target.capture_by==u:
		u.capture_target.capture_progress = 0.0
		u.capture_target.capture_by = null
	u.capture_target = null
	u.capture_progress = 0.0
	if hacker_pick==u:
		hacker_pick = null
		if self.mode=="hackercapture": self.mode = ""
	if mode=="steal":
		u.hack_mode = "steal"
		u.hack_t = 0.0
		u.hack_acc = 0.0
		u.halt()
		_banner("Хакер: кража денег включена",Art.ICE,2.0)
	elif mode=="capture":
		u.hack_mode = "capture_pick"
		hacker_pick = u
		self.mode = "hackercapture"
		_banner("Тапните вражеское здание для захвата",Art.GOLD,45.0)
	else:
		u.hack_mode = "off"
		u.halt()

func _hacker_capture_at(at: Vector2) -> void:
	var u = hacker_pick
	if u==null or not is_instance_valid(u) or u.hp<=0:
		hacker_pick = null
		self.mode = ""
		return
	var obj = _pick(at,true)
	if obj==null or obj.side!=1 or obj.mobile or obj.build_left>0:
		_banner("Нужно тапнуть по вражескому зданию",Art.RED,2.4)
		sound("button",0.48,-8)
		return
	u.capture_target = obj
	u.capture_progress = 0.0
	obj.capture_progress = 0.0
	obj.capture_by = u
	u.hack_mode = "capture"
	hacker_pick = null
	self.mode = ""
	hint_time = 0
	_banner("Цель захвата: "+NAMES[obj.kind],Art.ICE,3.0)

func _capture_building(b: Squad,u: Squad) -> void:
	b.side = u.side
	b.prod_queue.clear()
	b.build_left = 0.0
	b.capture_progress = 0.0
	b.capture_by = null
	b.hp = maxf(1.0,b.maximum*0.4)
	u.hack_mode = "off"
	u.capture_target = null
	u.capture_progress = 0.0
	u.halt()
	fx.dust(b.position,1.8)
	fx.floating(b.top(),"ЗАХВАЧЕНО",Art.ICE)
	sound("gain",1.2,-9)
	_message("Здание захвачено: "+NAMES[b.kind],Art.ICE,3.5)
	if b.kind=="arsenal" and u.side==0: ops.arsenal = b
	if b.kind=="comet" and u.side==0: ops.silo = b
	_rebuild_nav()
	_recount()
	_recalc_power()
	ui.reinforcements()

# Ядерный удар: Game/js/entities.js updateNukes/nukeExplode
# (NUKE_CD=90 с, NUKE_RADIUS=300, NUKE_DMG=950, упреждение 2.6 с).
func _selected_nuke():
	for u in selected:
		if u.kind=="nuke" and u.side==0 and u.hp>0: return u
	return null

func _begin_nuke() -> void:
	var b = _selected_nuke()
	if b==null:
		_banner("Выберите ядерную шахту",Art.GOLD,2.2)
		return
	if b.build_left>0:
		_banner("Шахта ещё строится",Art.GOLD,2.4)
		return
	if b.nuke_cd>0:
		_banner("Ядерная бомба не готова: %d с" % ceili(b.nuke_cd),Art.RED,2.4)
		return
	nuke_mine = b
	mode = "nuke"
	hint_time = 0
	_banner("Тапните точку ядерного удара",Art.RED,45.0)

func _launch_nuke(at: Vector2) -> void:
	var b = nuke_mine
	mode = ""
	hint_time = 0
	nuke_mine = null
	if b==null or not is_instance_valid(b) or b.hp<=0 or b.build_left>0 or b.nuke_cd>0: return
	b.nuke_cd = Ops.NUKE_CD
	nuke_strikes.append({"pos":at.clamp(Vector2(40,40),MAP-Vector2(40,40)),"t":2.6,"side":0})
	_message("Ядерный удар запущен",Art.RED,3.5)
	sound("switch",0.5,-6)

func _nuke_explode(pos: Vector2,side: int) -> void:
	fx.blast(pos,340,true)
	fx.glow(pos,620,Color(1,0.77,0.35,0.82),0.55,8)
	for i in range(5):
		var edge: Vector2 = pos+Vector2.from_angle(TAU*float(i)/5.0)*Vector2(190,118)
		fx.dust(edge,2.2)
		fx.scar(edge,110)
	sound("boom",0.27,-3)
	sound("fall",0.34,-3)
	if _visible(pos) and shake_guard<=0:
		shake_guard = 0.4
		Juice.shake(cam,13.0,0.35)
	for e in units.duplicate():
		if e.side==side or e.side<0 or e.hp<=0: continue
		var d: float = Art.dist(pos,e.position)
		if d>Ops.NUKE_RADIUS+e.radius*0.4: continue
		var falloff: float = 1.0-clampf((d-Ops.NUKE_RADIUS*0.4)/(Ops.NUKE_RADIUS*0.6),0.0,0.75)
		_damage(e,Ops.NUKE_DMG*falloff,"shell")

func _update_nukes(dt: float) -> void:
	for u in units:
		if u.kind=="nuke" and u.nuke_cd>0: u.nuke_cd = maxf(0.0,u.nuke_cd-dt)
	for i in range(nuke_strikes.size()-1,-1,-1):
		var s: Dictionary = nuke_strikes[i]
		s["t"] = float(s["t"])-dt
		if float(s["t"])<=0:
			_nuke_explode(s["pos"],int(s["side"]))
			nuke_strikes.remove_at(i)

func _step_hacker(u: Squad,dt: float) -> void:
	if u.hack_mode=="steal":
		u.hack_t += dt
		var per_sec: float = _hacker_income(u)/5.0
		u.hack_acc += per_sec*dt
		if u.side==1: enemy_credits += per_sec*dt
		u.hack_pulse -= dt
		if u.hack_pulse<=0:
			u.hack_pulse = 0.7
			if _visible(u.position): fx.glow(u.aim(),26,Color(0.62,0.95,1.0,0.8),0.25)
		if u.hack_t>=1.6:
			u.hack_t = 0.0
			var got: int = maxi(1,int(round(u.hack_acc)))
			u.hack_acc = 0.0
			if u.side==0:
				credits += got
				fx.floating(u.top(),"+$%d" % got,Color(0.66,0.94,0.75))
	elif u.hack_mode=="capture":
		var t = u.capture_target
		if t==null or not is_instance_valid(t) or t.hp<=0 or t.side==u.side or t.mobile or t.build_left>0:
			if t!=null and is_instance_valid(t) and t.capture_by==u:
				t.capture_progress = 0.0
				t.capture_by = null
			u.capture_target = null
			u.capture_progress = 0.0
			u.hack_mode = "off"
			if u.side==0: _banner("Захват прерван",Art.RED,2.4)
		else:
			var d: float = Art.dist(u.position,t.position)-t.radius*0.48
			if d>_hacker_range(u)*0.49:
				u.capture_progress = 0.0
				t.capture_progress = 0.0
				if not u.moving or u.repath<=0:
					u.repath = 1.0
					_route(u,t.position+Art.heading(u.position-t.position)*(t.radius+55.0))
			else:
				u.waypoints.clear()
				u.moving = false
				u.face = u.position.direction_to(t.position)
				t.capture_by = u
				t.capture_progress += dt/7.0
				u.capture_progress = t.capture_progress
				u.hack_pulse -= dt
				if u.hack_pulse<=0:
					u.hack_pulse = 0.35
					if _visible(t.position): fx.glow(t.top(),42,Color(0.62,0.95,1.0,0.8),0.3)
				if t.capture_progress>=1.0: _capture_building(t,u)
	if u.moving: _motion(u,dt)

func _step_harvester(u: Squad,dt: float) -> void:
	var capacity: float = 300.0*(1.5 if research_done[u.side].has("mining") else 1.0)
	if u.carry>=capacity: u.returning = true
	if not u.returning:
		var pile: Dictionary = u.pile_ref if u.pile_ref!=null and float(u.pile_ref.get("amount",0))>0 else _nearest_pile(u.position)
		u.pile_ref = pile if not pile.is_empty() else null
		if pile.is_empty():
			if u.carry>0: u.returning = true
			else:
				u.halt()
				_motion(u,dt)
				return
		elif Art.dist(u.position,pile["pos"])<70.0:
			u.waypoints.clear()
			u.moving = false
			u.face = u.position.direction_to(pile["pos"])
			u.gather_t += dt
			if u.gather_t>=2.1:
				var take: float = minf(capacity-u.carry,float(pile["amount"]))
				u.carry += take
				pile["amount"] = float(pile["amount"])-take
				u.gather_t = 0.0
				fx.dust(pile["pos"],0.9)
				if float(pile["amount"])<=0:
					piles.erase(pile)
					u.pile_ref = null
					_message("Месторождение истощено",Art.GOLD,3.0)
				if u.carry>=capacity: u.returning = true
		elif not u.moving or u.repath<=0:
			u.repath = 1.0
			_route(u,pile["pos"])
	else:
		var drop = _find_dropoff(u.position,u.side)
		if drop==null:
			u.halt()
		elif Art.dist(u.position,drop.position)<=drop.radius+70.0:
			if u.carry>0:
				var amt: int = int(u.carry)
				if u.side==0:
					credits += amt
					gathered += amt
					fx.floating(u.top(),"+%d" % amt,Art.GOLD)
					sound("gain",1.05,-7)
				else: enemy_credits += float(amt)
			u.carry = 0.0
			u.returning = false
			u.pile_ref = null
			u.gather_t = 0.0
		elif not u.moving or u.repath<=0:
			u.repath = 1.1
			var to_drop: Vector2 = drop.position+Art.heading(u.position-drop.position)*(drop.radius+48.0)
			_route(u,to_drop)
	_motion(u,dt)

# Очереди на зданиях (Game entities.js findProducer/enqueueUnit, макс. 5).
# barracks - пехота, plant(завод) - техника, arsenal - авиация.
# Требование арсенала для ADVANCED осталось в _buy.
const PRODUCER_OF = {"barracks":"inf","plant":"veh","arsenal":"air"}

func _unit_cat(kind: String) -> String:
	match kind:
		"inf","guard","hacker": return "inf"
		"heli","jet","raven": return "air"
		_: return "veh"

func _queued_count() -> int:
	var n: int = 0
	for u in units:
		if u.side==0 and not u.mobile: n += u.prod_queue.size()
	return n

func _find_producer(cat: String,side: int=0):
	var best = null
	var best_score: float = INF
	for u in units:
		if u.side!=side or u.mobile or u.hp<=0 or u.build_left>0: continue
		if PRODUCER_OF.get(u.kind,"")!=cat or u.prod_queue.size()>=5: continue
		var score: float = float(u.prod_queue.size())*1000.0+(u.prod_t if not u.prod_queue.is_empty() else 0.0)
		if score<best_score:
			best_score = score
			best = u
	return best

func _has_producer(cat: String,side: int=0) -> bool:
	for u in units:
		if u.side==side and not u.mobile and u.hp>0 and u.build_left<=0 and PRODUCER_OF.get(u.kind,"")==cat: return true
	return false

func _active_queue_info() -> Dictionary:
	var best = null
	for u in units:
		if u.side!=0 or u.mobile or u.hp<=0 or u.prod_queue.is_empty(): continue
		if best==null or u.prod_t<float(best.prod_t): best = u
	if best==null: return {}
	return {"kind":best.prod_queue[0],"t":best.prod_t,"count":best.prod_queue.size(),"building":best.kind}

func _spawn_from_queue(b: Squad) -> void:
	var type: String = b.prod_queue.pop_front()
	var placed: Vector2
	if type in Ops.ADVANCED and b==ops.arsenal: placed = ops.spawn_point()
	else: placed = nav.get_point_position(_free_cell(b.position+Vector2(0,b.radius+55.0)))
	var recruit: Squad = _spawn(type,b.side,placed)
	recruit.i_time = 2.3
	fx.dust(placed,1.5)
	if b.side==0:
		fx.floating(placed,"+ "+NAMES[type],Art.ICE)
		var dest: Vector2 = HOME+Vector2(216,155)
		if not selected.is_empty(): dest = selection_center()
		_add(recruit)
		_route(recruit,dest+Vector2(randf_range(-45,45),randf_range(-25,25)))
		sound("gain",1.44,-16)
	_recount()
	if not b.prod_queue.is_empty(): b.prod_t = DELAY[b.prod_queue[0]]

# Подкрепления: Game/js/operations.js updateReinforcements.
# Формат пока по умолчанию 2v2 (меню формата - этап 7), составы Game
# смаплены на нынешние виды downloads, точки - START_POINT_* под поле.
func _mobile_count(side: int) -> int:
	var n: int = 0
	for u in units:
		if u.side==side and u.mobile and u.hp>0: n += 1
	return n

func _has_command(side: int) -> bool:
	for u in units:
		if u.side==side and not u.mobile and u.hp>0 and u.kind in ["command","citadel"]: return true
	return false

func _spawn_squad_at(side: int,count: int) -> int:
	var rosters: Array = [
		["inf","inf","guard","guard","swift"],
		["inf","guard","inf","tank","swift"]
	]
	var points: Array[Vector2] = [Vector2(576,1266),Vector2(1476,588)]
	var spawned: int = 0
	for i in range(count):
		var at: Vector2 = points[side]+Vector2(float(i%3)*43.0,float(i/3)*33.0+float(i%2)*11.0)
		var placed: Vector2 = nav.get_point_position(_free_cell(at))
		var recruit: Squad = _spawn(rosters[side][i%rosters[side].size()],side,placed)
		recruit.i_time = 2.3
		fx.dust(placed,1.2)
		spawned += 1
	return spawned

func _update_reinforcements(dt: float) -> void:
	var fmt: Dictionary = Ops.FORMATS[format_id]
	for side in [0,1]:
		reinforce[side] -= dt
		if reinforce[side]>0: continue
		var count: int = mini(4,int(fmt["player" if side==0 else "enemy"]))
		var cap: int = MAX_POP if side==0 else int(Ops.DIFF[difficulty]["cap"])
		var room: int = cap-_mobile_count(side)
		if not _has_command(side) or room<=0:
			reinforce[side] = 30.0
			continue
		var spawned: int = _spawn_squad_at(side,mini(count,room))
		reinforce[side] = 75.0+float(count)*15.0
		if side==0 and spawned>0:
			_message("Подкрепление прибыло: %d отряд(а)" % spawned,Art.ICE,3.5)
			sound("gain",1.1,-9)
	_recount()

func _economy(dt: float) -> void:
	finance_tick -= dt
	if finance_tick<=0:
		finance_tick += 1.0
		_recount()
		credits += income
		ops.service()
	# Производство единиц - в _step_unit зданий (prod_queue), не здесь.
	var inside: Array = [0,0]
	for u in units:
		if u.mobile and Art.dist(u.position,relay.position)<152: inside[u.side]+=1
	var team: int = -1
	if inside[0]>0 and inside[1]==0: team = 0
	if inside[1]>0 and inside[0]==0: team = 1
	if team!=capturing: capture=0
	capturing = team
	if team>=0 and relay_owner!=team:
		capture += dt/2.85
		if capture>=1:
			capture=0
			relay_owner=team
			_recount()
			if team==0:
				credits+=140
				fx.floating(relay.top(),"+10 / с",Art.GOLD)
				sound("gain",1.05,-7)
				_message("Узел снабжения захвачен. Доход вырос.",Art.ICE,3.5)
			else: _message("Враг занял узел снабжения",Art.RED,3.5)

func road(x: float) -> float:
	return 1327.0-x*0.566

# ИИ противника: Game/js/ai.js updateAI/aiDefend/aiAttackWave.
# Радиусы Game (мир 3200x2560) масштабированы x0.65 под нынешнее поле.
# Доход: DIFF.income x (0.85 + format.enemy x 0.15).
func _update_ai(dt: float) -> void:
	var diff: Dictionary = Ops.DIFF[difficulty]
	enemy_credits += float(diff["income"])*dt*(0.85+float(Ops.FORMATS[format_id]["enemy"])*0.15)
	ai_alert = maxf(0.0,ai_alert-dt)
	ai_think -= dt
	if ai_think<=0:
		ai_think = float(diff["buildThink"])
		_ai_economy()
	ai_defense -= dt
	if ai_defense<=0:
		ai_defense = 1.6
		_ai_defend()
	ai_next_wave -= dt
	wave_tick = ai_next_wave
	if ai_next_wave<=4 and not warned:
		warned = true
		_message("РЛС   /   Колонна врага движется к штабу!",Art.RED,4.2)
		sound("switch",0.64,-9)
	if ai_next_wave<=0: _ai_attack_wave()

# Экономика врага: Game/js/ai.js aiEconomy/aiBuild/aiQueue, виды и цены -
# нынешние legacy (PRICE/DELAY), площадки AI_SLOTS масштабированы x0.72/x0.6.
func _ai_count(kind: String) -> int:
	var n: int = 0
	for u in units:
		if u.side==1 and not u.mobile and u.hp>0 and u.kind==kind: n += 1
	return n

func _ai_has(kind: String) -> bool:
	return _ai_count(kind)>0

func _ai_find_spot(kind: String) -> Vector2:
	var slots: Array[Vector2] = [Vector2(1359,269),Vector2(1359,461),Vector2(1958,422),Vector2(1958,576),Vector2(1359,653),Vector2(1659,691),Vector2(1475,269),Vector2(1935,768),Vector2(1359,499),Vector2(1958,269),Vector2(1659,269),Vector2(1521,691)]
	var best: Vector2 = Vector2.ZERO
	var bs: float = INF
	for slot in slots:
		if not can_build(slot,kind,1): continue
		var d: float = Art.dist(slot,ai_base)+randf_range(0,26)
		if d<bs:
			bs = d
			best = slot
	if best!=Vector2.ZERO: return best
	for i in range(40):
		var at: Vector2 = ai_base+Vector2.from_angle(randf()*TAU)*Vector2(randf_range(190,640),randf_range(120,420))
		if can_build(at,kind,1): return at
	return Vector2.ZERO

func _ai_build(kind: String) -> bool:
	var cost: int = int(PRICE[kind])
	if enemy_credits<float(cost): return false
	var spot: Vector2 = _ai_find_spot(kind)
	if spot==Vector2.ZERO: return false
	enemy_credits -= float(cost)
	var b: Squad = _spawn(kind,1,spot)
	b.build_time = float(DELAY[kind])
	b.build_left = b.build_time
	b.hp = b.maximum*0.34
	b.animate(now,0)
	_rebuild_nav()
	return true

func _ai_enqueue(kind: String) -> bool:
	var producer = _find_producer(_unit_cat(kind),1)
	if producer==null: return false
	var cost: int = int(PRICE[kind])
	if enemy_credits<float(cost): return false
	enemy_credits -= float(cost)
	if producer.prod_queue.is_empty(): producer.prod_t = float(DELAY[kind])
	producer.prod_queue.append(kind)
	return true

func _ai_queue(types: Array,min_credits: float) -> bool:
	if enemy_credits<min_credits: return false
	var order: Array = types.duplicate()
	order.shuffle()
	for t in order:
		if _ai_enqueue(str(t)): return true
	return false

func _ai_economy() -> void:
	var cap: int = int(Ops.DIFF[difficulty]["cap"])
	var need: Array = []
	if not _ai_has("power"): need.append("power")
	if not _ai_has("barracks"): need.append("barracks")
	if not _ai_has("plant"): need.append("plant")
	var defenses: int = _ai_count("tower")
	var def_cap: int = mini(8,int(1.0+float(ai_wave)*1.1))
	if _ai_has("barracks") and defenses<def_cap: need.append("tower")
	if (elapsed>80 or ai_wave>=1) and not _ai_has("arsenal"): need.append("arsenal")
	if ai_wave>=2 and _ai_count("plant")<2: need.append("plant")
	for kind in need:
		if enemy_credits>=float(int(PRICE[kind])+260):
			_ai_build(str(kind))
			break
	if _has_armory(1) and research_queue[1]==null and enemy_credits>2200:
		var prefs: Dictionary = {"balanced":["network_war","weapons","armor","optics"],"armor":["composite_fort","armor","weapons","logistics","engines"],"cyber":["quantum_net","networks","weapons","armor"],"air":["air_supremacy","weapons","engines","armor","optics"]}
		for key in prefs.get(enemy_doctrine,["armor","weapons"]):
			if not research_done[1].has(key):
				_begin_research(key,1)
				break
	var mobile_n: int = _mobile_count(1)
	var harvesters: int = 0
	for u in units:
		if u.side==1 and u.kind=="harvester": harvesters += 1
	var plant_p = _find_producer("veh",1)
	if plant_p!=null and harvesters<3 and mobile_n<cap and enemy_credits>=800:
		_ai_enqueue("harvester")
	var inf_p = _find_producer("inf",1)
	if inf_p!=null and inf_p.prod_queue.size()<2 and mobile_n<cap:
		var inf_types: Array = ["inf","inf","guard"] if _ai_has("arsenal") else ["inf","inf"]
		var enemy_hackers: int = 0
		for u in units:
			if u.side==1 and u.kind=="hacker": enemy_hackers += 1
		if enemy_doctrine=="cyber" and enemy_hackers<3: inf_types.append("hacker")
		_ai_queue(inf_types,430.0)
	if plant_p!=null and plant_p.prod_queue.size()<2 and mobile_n<cap:
		_ai_queue(["tank","tank","swift","titan"] if _ai_has("arsenal") else ["tank","swift","tank"],630.0)
	var air_p = _find_producer("air",1)
	if air_p!=null and air_p.prod_queue.size()<2 and mobile_n<cap and randf()<0.4:
		_ai_queue(["heli","jet"],1100.0)

func _ai_defend() -> void:
	var intruders: Array = []
	for u in units:
		if u.side==0 and u.mobile and u.hp>0 and Art.dist(u.position,ai_base)<620:
			intruders.append(u)
	if intruders.is_empty(): return
	for u in units:
		if u.side!=1 or not u.mobile or u.hp<=0 or u.kind=="harvester": continue
		if _alive(u.focus) and u.focus.side==0: continue
		var near = null
		var nd: float = INF
		for t in intruders:
			var d: float = Art.dist(u.position,t.position)
			if d<nd:
				nd = d
				near = t
		if near==null or nd>620: continue
		u.focus = near
		u.guard = false
		u.attackmove = false
		u.shoot_target = null
		u.moving = false
		u.repath = 0.0

func _ai_attack_wave() -> void:
	var diff: Dictionary = Ops.DIFF[difficulty]
	var army: Array = []
	for u in units:
		if u.side!=1 or not u.mobile or u.hp<=0 or u.kind=="harvester" or u.attackmove: continue
		if Art.dist(u.position,ai_base)<850: army.append(u)
	var want: int = mini(army.size(),int(diff["waveSize"])+ai_wave*2)
	if want<3 and elapsed<220:
		ai_next_wave = 14.0
		return
	if army.is_empty():
		ai_next_wave = 25.0
		return
	var target = null
	var bd: float = INF
	for u in units:
		if u.side!=0 or u.mobile or u.hp<=0: continue
		var d: float = Art.dist(ai_base,u.position)
		if d<bd:
			bd = d
			target = u
	var dest: Vector2 = target.position if target!=null else HOME
	for i in range(want):
		var u: Squad = army[i]
		u.halt()
		_route(u,dest+_form(i,want)+Vector2(randf_range(-40,40),randf_range(-25,25)))
		u.attackmove = true
	ai_wave += 1
	ai_next_wave = maxf(48.0,float(diff["waveGap"])-float(ai_wave)*8.0)
	wave_tick = ai_next_wave
	warned = false
	ai_alert = 8.0
	_message("РЛС: наступление противника — %d ед. техники и пехоты!" % want,Art.RED,4.2)
	sound("switch",0.64,-9)

func _air_support(at: Vector2) -> void:
	mode = ""
	air_wait = AIR_RELOAD
	air_at = at
	sortie = 1.88
	air_step = 0
	fx.flyover(at)
	sound("switch",0.68,-6)
	sound("boom",0.37,-8)
	_banner("Авиация на подходе",Art.GOLD,1.6)

func _strike(dt: float) -> void:
	sortie -= dt
	if air_step<5 and sortie <= 1.02-air_step*0.13:
		var p: Vector2 = air_at+Vector2(1,-0.47)*(air_step-2)*62
		fx.blast(p,121,true)
		if _visible(p):
			sound("boom",randf_range(0.29,0.49),-4)
			sound("fall",randf_range(0.33,0.74),-5)
			if air_step==2: Juice.shake(cam,7.5)
		if air_step==2:
			for enemy in units.duplicate():
				if enemy.side!=1: continue
				var d: float = Art.dist(air_at,enemy.aim())
				if d<=184+enemy.radius*0.44: _damage(enemy,288.0 if enemy.mobile else 410.0,"shell")
		air_step+=1

func _pick(at: Vector2, fat: bool):
	var best = null
	var near: float = INF
	for u in units:
		if not u.contains(at,(13.0 if fat else 5.0)/cam.zoom.x): continue
		var d: float = at.distance_to(u.aim())+(0.0 if u.mobile else 19.0)
		if d<near:
			best=u
			near=d
	return best

func _deselect() -> void:
	for u in selected: u.chosen=false
	selected.clear()
	hacker_menu_open = false

func _add(u: Squad) -> void:
	if not u.chosen:
		u.chosen = true
		selected.append(u)

func _select_group(kind: String) -> void:
	_deselect()
	for u in units:
		if u.side!=0 or not u.mobile: continue
		if kind=="all" and u.kind in ["harvester","hacker"]: continue
		if kind=="all" or u.kind==kind or (kind=="ground" and (u.armoured or u.kind=="repair")) or (kind=="foot" and u.foot) or (kind=="flight" and u.flying): _add(u)

# Выбор по типам (Game selectCategory): пехота без хакеров, танки,
# вертолёты и самолёты разделены, хакер - отдельный тип (этап 7).
func _select_category(cat: String) -> void:
	_deselect()
	for u in units:
		if u.side!=0 or not u.mobile: continue
		var ok: bool = false
		match cat:
			"inf": ok = u.foot and u.kind!="hacker"
			"tank": ok = u.armoured
			"heli": ok = u.flying and u.kind in ["heli","raven"]
			"plane": ok = u.flying and u.kind=="jet"
			"hacker": ok = u.kind=="hacker"
		if ok: _add(u)
	touch_attackmove = false
	if not selected.is_empty(): _banner("Выбрано: %d" % selected.size(),Art.ICE,1.2)

func selection_center() -> Vector2:
	var total: Vector2 = Vector2.ZERO
	var n: int = 0
	for u in selected:
		if not u.mobile: continue
		total+=u.position
		n += 1
	return HOME if n==0 else total/float(n)

func _form(i: int, n: int) -> Vector2:
	if n==1: return Vector2.ZERO
	var rows: int = ceili(sqrt(n))
	var row: int = i/rows
	var cols: int = mini(n-row*rows,rows)
	var across: float = (float(i%rows)-(cols-1)*0.5)*84.0
	var depth: float = (row-(ceili(float(n)/rows)-1)*0.5)*79.0
	return Vector2(across*0.84+depth*0.54,(across*0.54-depth*0.84)*0.68)

func _order(at: Vector2,target=null,attackmove: bool=false) -> void:
	var has_mobile: bool = false
	for u in selected:
		if u.mobile: has_mobile = true
	if not has_mobile: _select_group("all")
	if selected.is_empty():
		_banner("Вызовите подкрепление на панели внизу",Art.GOLD)
		return
	var attack: bool = target!=null and target.side==1
	var take: bool = target!=null and target.kind=="relay"
	if take: at=target.position
	for i in range(selected.size()):
		var u: Squad=selected[i]
		if not u.mobile: continue
		u.halt()
		u.attackmove = attackmove and not attack and u.kind!="harvester"
		u.shoot_target = null
		u.charge = -1
		u.repath = 0.0
		if attack and u.kind=="repair":
			_route(u,target.position+Art.heading(u.position-target.position)*345.0)
		elif attack:
			u.focus = target
			u.goal = target.position
			_find_target(u)
		else:
			var dst: Vector2 = at+_form(i,selected.size())
			if take:
				var r: float = 101 if i<8 else 135
				dst = at+Vector2.from_angle(i*TAU/mini(8,selected.size()))*Vector2(r,r*0.68)
			_route(u,dst)
		u.mark_time=1.55
	indicator=0.96
	indicator_enemy=attack or attackmove
	indicator_at=target.aim() if attack else at
	sound("button",1.12 if attack else 0.92,-8)
	hint_time = 0
	if take: _banner("Удерживайте зону антенны 3 секунды: +10 в секунду",Art.GOLD,4.0)

func _map_tap(p: Vector2,right: bool,fat: bool) -> void:
	var at: Vector2 = screen_point(p)
	if mode!="":
		if right:
			if mode=="hackercapture" and hacker_pick!=null and is_instance_valid(hacker_pick):
				hacker_pick.hack_mode = "off"
				hacker_pick = null
			mode=""
			hint_time=0
			sound("tap")
		elif mode=="air": _air_support(at)
		elif mode=="rocket": ops.launch(at)
		elif mode=="hackercapture": _hacker_capture_at(at)
		elif mode=="nuke": _launch_nuke(at)
		else: _place(ops.snap(at))
		return
	var obj = _pick(at,fat)
	if obj!=null and obj.side==0 and not right:
		if obj.mobile:
			if obj.kind=="hacker" and last_unit==obj and elapsed-last_tap<0.36*Engine.time_scale:
				_deselect()
				_add(obj)
				hacker_menu_open = true
				ui.reinforcements()
			elif last_unit==obj and elapsed-last_tap<0.36*Engine.time_scale: _select_group(obj.kind)
			elif Input.is_action_pressed("shift_add"):
				if obj.chosen:
					selected.erase(obj)
					obj.chosen = false
				else: _add(obj)
			else:
				_deselect()
				_add(obj)
			last_tap=elapsed
			last_unit=obj
			hint_time=0
			fx.glow(obj.aim(),64,Color(0.14,0.71,1.0,0.48),0.3)
		else:
			if Input.is_action_pressed("shift_add"):
				if obj.chosen:
					selected.erase(obj)
					obj.chosen = false
				else: _add(obj)
			else:
				_deselect()
				_add(obj)
			if obj.build_left>0:
				_banner("%s: ещё %d с" % [NAMES[obj.kind],ceili(obj.build_left)],Art.ICE)
			elif obj.kind=="arsenal":
				building=false
				ops.advanced=true
			elif obj.kind=="comet": ops.aim_rocket()
			elif obj.kind=="command":
				ops.advanced=false
				building = false
				_banner("Штаб ремонтирует отряды рядом с базой",Art.ICE)
			elif obj.kind=="nuke":
				if obj.nuke_cd>0: _banner("Ядерная бомба не готова: %d с" % ceili(obj.nuke_cd),Art.RED)
				else: _banner("Ядерная шахта готова. Кнопка «Ядерка» — выбрать цель.",Art.RED)
			elif obj.kind=="plant": _banner("Завод снабжения: +6 в секунду",Art.GOLD)
			else: _banner("Турель защищает территорию автоматически",Art.ICE)
			ui.reinforcements()
		sound("tap")
	else:
		_order(at,obj,right or touch_attackmove)
		touch_attackmove = false

func _box_select(p: Vector2) -> void:
	var rect: Rect2 = Rect2(down,p-down).abs()
	var found: Array = []
	for u in units:
		if not u.mobile or u.side!=0: continue
		if rect.has_point(get_canvas_transform()*u.aim()) or rect.has_point(get_canvas_transform()*u.position): found.append(u)
	if not Input.is_action_pressed("shift_add"): _deselect()
	for u in found: _add(u)
	sound("tap")
	hint_time=0

func can_build(at: Vector2,kind: String,side: int=0) -> bool:
	# Свободное размещение по всему полю: без требования близости к своим
	# войскам. Запреты только террейн/шоссе, занятое место и противник ближе 360.
	if _edge(at) or absf(at.y-road(at.x))<126 or at.y>1320 or at.y<206: return false
	var r: float = float(Squad.STATS[kind][6])+7
	for p in props:
		if Art.dist(at,p.position)<r+12: return false
	for u in units:
		var d: float = Art.dist(at,u.position)
		if d < r+u.radius+12.0 and not u.flying: return false
		if u.side==1-side and d<360: return false
	return true

func _place(at: Vector2) -> void:
	if not can_build(at,mode):
		_banner("Нужно свободное место вне шоссе и подальше от врага",Art.RED,3.0)
		sound("button",0.46,-8)
		return
	if mode not in Ops.BUILDINGS or credits<PRICE[mode]: return
	credits-=PRICE[mode]
	var unit: Squad = _spawn(mode,0,at)
	if mode=="arsenal": ops.arsenal=unit
	elif mode=="comet": ops.silo=unit
	elif mode=="nuke": nuke_mine=unit
	unit.build_time=DELAY[mode]
	unit.build_left=unit.build_time
	unit.hp=unit.maximum*0.34
	unit.animate(now,0)
	fx.dust(at,2)
	fx.debris(at,0.96,false)
	mode=""
	hint_time=0
	_rebuild_nav()
	for u in units:
		if u.mobile and u.moving: _route(u,u.goal)
	sound("fall",0.87,-7)

func _buy(kind: String) -> void:
	if kind in Ops.ADVANCED and (not ops.available(ops.arsenal) or (kind in ["raven","guard","repair"] and kind!=ops.profile.elite)):
		_banner("Нужен действующий арсенал вашего генерала",Art.GOLD)
		return
	if (kind=="arsenal" and ops.arsenal!=null) or (kind=="comet" and ops.silo!=null):
		var current: Squad = ops.silo if kind=="comet" else ops.arsenal
		if current.build_left>0: _banner("%s: ещё %d с" % [NAMES[kind],ceili(current.build_left)],Art.ICE)
		elif kind=="comet": ops.aim_rocket()
		else:
			mode=""
			building=false
			ops.advanced=true
			ui.reinforcements()
		return
	if credits<ops.price(kind):
		_banner("Не хватает средств: нужно %d" % ops.price(kind),Art.RED,2.2)
		sound("button",0.48)
		return
	if kind in Ops.BUILDINGS:
		if mode==kind:
			mode=""
			hint_time=0
			return
		var build_req: Dictionary = {"barracks":"power","plant":"power","arsenal":"plant","nuke":"arsenal","tower":"power","comet":"plant"}
		if build_req.has(kind) and not _has_building(0,str(build_req[kind])):
			_banner("Сначала постройте: "+NAMES[str(build_req[kind])],Art.GOLD,2.6)
			sound("button",0.48,-8)
			return
		mode=kind
		ops.suggest(kind)
		_banner("%s за %d: выберите свободное место на поле" % [NAMES[kind],PRICE[kind]],Art.ICE,45)
		sound("tap")
		return
	mode=""
	if pop+_queued_count()>=MAX_POP:
		_banner("Достигнут лимит отрядов",Art.GOLD)
		return
	var cat: String = _unit_cat(kind)
	var producer = _find_producer(cat)
	if producer==null:
		if _has_producer(cat): _banner("Очередь заполнена",Art.GOLD)
		else: _banner("Нужны "+("казармы" if cat=="inf" else ("завод" if cat=="veh" else "арсенал")),Art.GOLD)
		return
	credits-=ops.price(kind)
	if producer.prod_queue.is_empty(): producer.prod_t = DELAY[kind]
	producer.prod_queue.append(kind)
	sound("switch",1.36,-12)
	_banner(NAMES[kind]+"   /   В очереди: "+str(producer.prod_queue.size()),Art.ICE,1.6)

# Продажа выбранных зданий (Game sellSelected): floor(cost*0.5) за здание
# плюс floor(цена*0.5) за каждый заказ в его очереди. Штаб не продаётся.
func _sell_selected() -> void:
	var targets: Array = []
	var has_hq: bool = false
	for u in selected:
		if u.side!=0 or u.mobile: continue
		if u.kind=="command": has_hq = true
		else: targets.append(u)
	if targets.is_empty():
		_banner("Командный центр продать нельзя" if has_hq else "Выберите своё здание для продажи",Art.GOLD,2.2)
		return
	var refund: int = 0
	for u in targets:
		var back: int = int(float(PRICE.get(u.kind,0))*0.5)
		for kind in u.prod_queue: back += int(float(ops.price(kind))*0.5)
		u.prod_queue.clear()
		refund += back
		if u==ops.arsenal:
			ops.arsenal = null
			ops.advanced = false
		if u==ops.silo:
			ops.silo = null
			if mode=="rocket": mode = ""
		fx.dust(u.position,1.8)
		fx.floating(u.top(),"+%d" % back,Art.GOLD)
		u.chosen = false
		units.erase(u)
		selected.erase(u)
		if hover_unit==u: hover_unit = null
		if last_unit==u: last_unit = null
		u.queue_free()
	credits += refund
	_message("Продано строений: %d. Возврат: +%d" % [targets.size(),refund],Art.GOLD,3.5)
	sound("gain",1.05,-7)
	_rebuild_nav()
	_recount()
	_recalc_power()
	ui.reinforcements()

func _message(text: String,color: Color,secs: float) -> void:
	radio=text
	radio_time=secs
	radio_color=color

func _banner(text: String,color: Color,secs: float=2.6) -> void:
	hint=text
	hint_time=secs
	hint_color=color

func command(key: String) -> void:
	GameAudio.unlock()
	if state==State.TITLE and key.begins_with("choose_"):
		ops.choose(key.right(1).to_int())
		sound("button",1.07,-9)
		ui.highlight_general()
		return
	match key:
		"sound":
			muted=not muted
			AudioServer.set_bus_mute(0,muted)
			sound("tap")
			ui.screen()
			return
		"help":
			ui.helping=not ui.helping
			sound("tap")
			ui.screen()
			return
		"start","retry":
			_start()
			return
		"quit":
			_title()
			return
		"resume":
			_resume()
			return
		"enemy_cycle":
			var nxt: int = (Ops.DOCTRINE_ORDER.find(enemy_doctrine)+1)%Ops.DOCTRINE_ORDER.size()
			enemy_doctrine = Ops.DOCTRINE_ORDER[nxt]
			sound("tap")
			ui.highlight_general()
			return
		"enemy_random":
			enemy_doctrine = Ops.DOCTRINE_ORDER[randi()%Ops.DOCTRINE_ORDER.size()]
			sound("tap")
			ui.highlight_general()
			return
		"diff_cycle":
			var dorder: Array = ["easy","normal","hard"]
			difficulty = dorder[(dorder.find(difficulty)+1)%dorder.size()]
			sound("tap")
			ui.highlight_settings()
			return
		"format_cycle":
			var forder: Array = ["1v1","1v2","2v1","2v2","3v1","3v2","3v3","5v5"]
			format_id = forder[(forder.find(format_id)+1)%forder.size()]
			sound("tap")
			ui.highlight_settings()
			return
		"map_cycle":
			var morder: Array = ["dunes","canyon","frontier"]
			map_id = morder[(morder.find(map_id)+1)%morder.size()]
			sound("tap")
			ui.highlight_settings()
			return
	if state!=State.PLAYING or ending>=0: return
	if key.begins_with("hack_"):
		var h = _selected_hacker()
		if h==null:
			_banner("Сначала выберите хакера",Art.GOLD,2.2)
			return
		match key:
			"hack_upgrade": _upgrade_hacker(h)
			"hack_heist": _hacker_heist(h)
			"hack_steal": _set_hacker_mode(h,"steal")
			"hack_capture": _set_hacker_mode(h,"capture")
			"hack_off": _set_hacker_mode(h,"off")
		return
	if Ops.TECHS.has(key):
		if _begin_research(key,0): sound("switch",1.36,-12)
		return
	if PRICE.has(key):
		_buy(key)
		return
	hint_time=0
	if key not in ["air","rocket","speed"]: mode=""
	match key:
		"pause":
			_pause()
			return
		"all": _select_group("all")
		"stop":
			touch_attackmove = false
			for u in selected: u.halt()
			_banner("Отряды удерживают позицию",Art.ICE,1.4)
		"attackmove":
			touch_attackmove = not touch_attackmove
			if touch_attackmove: _banner("Атака в движении: тап по земле для приказа",Art.RED,3.0)
		"hacker_menu":
			hacker_menu_open = not hacker_menu_open
			if hacker_menu_open:
				research_mode = false
				building = false
				ops.advanced = false
			ui.reinforcements()
		"home": center_map(HOME)
		"sell": _sell_selected()
		"research":
			research_mode = not research_mode
			if research_mode:
				hacker_menu_open = false
				building = false
				ops.advanced = false
			ui.reinforcements()
		"build":
			hacker_menu_open = false
			research_mode = false
			building=not building
			ops.advanced=false
			ui.reinforcements()
		"technology":
			hacker_menu_open = false
			research_mode = false
			if not ops.available(ops.arsenal):
				building=true
				ui.reinforcements()
				_buy("arsenal")
				return
			building=false
			ops.advanced=not ops.advanced
			ui.reinforcements()
		"power": ops.use_skill()
		"rocket": ops.aim_rocket()
		"speed":
			ops.speed_index=(ops.speed_index+1)%Ops.SPEEDS.size()
			Engine.time_scale=Ops.SPEEDS[ops.speed_index]
			ui.last_draw=-1.0
		"nuke": _begin_nuke()
		"air":
			if mode=="air": mode=""
			elif air_wait<=0:
				mode="air"
				_banner("Укажите цель авиаудара",Art.GOLD,60)
			else: _banner("Авиация готовится к вылету: %d с" % ceili(air_wait),Art.GOLD,1.8)
		"group_tanks": _select_category("tank")
		"group_foot": _select_category("inf")
		"group_air": _select_category("heli")
		"sel_plane": _select_category("plane")
		"sel_hacker": _select_category("hacker")
		"focus":
			if selected.is_empty(): _select_group("all")
			center_map(selection_center())
	sound("tap")

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		GameAudio.unlock()
		var start: bool = event.is_action_pressed("confirm") or event.is_action_pressed("map_focus") or event.is_action_pressed("action") or event.is_action_pressed("jump")
		if ui.helping:
			if event.is_action_pressed("pause") or start or event.is_action_pressed("hint_help"): command("help")
		elif state==State.TITLE:
			if start: _start()
			elif event.is_action_pressed("group_tanks"): command("choose_0")
			elif event.is_action_pressed("group_foot"): command("choose_1")
			elif event.is_action_pressed("group_air"): command("choose_2")
			elif event.is_action_pressed("group_plane"): command("choose_3")
			elif event.is_action_pressed("hint_help"): command("help")
		elif state==State.OVER:
			if start and start_lock<=0: _start()
		elif state==State.PAUSED:
			if event.is_action_pressed("pause") or start: _resume()
		elif state==State.PLAYING:
			if event.is_action_pressed("pause"): command("pause")
			elif event.is_action_pressed("hint_help"):
				_pause()
				command("help")
			else:
				var keys: Dictionary = {"general_skill":"power","missile":"rocket","tech_menu":"technology","pace":"speed","group_all":"all","focus_home":"home","map_focus":"focus","orders_stop":"stop","support":"air","const_menu":"build","group_air":"group_air","group_foot":"group_foot","group_tanks":"group_tanks","group_plane":"sel_plane","group_hacker":"sel_hacker"}
				for name_key in keys:
					if event.is_action_pressed(name_key): command(keys[name_key])
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseMotion:
		pointer=event.position
	if state!=State.PLAYING or ending>=0: return
	if event is InputEventMouseMotion and drag_kind>0 and drag_touch<0:
		_drag(event.position)
	elif event is InputEventMouseButton and not event.pressed and drag_kind>0 and drag_touch<0:
		if event.button_index==drag_kind:
			_release(event.position,false)
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag and touch.has(event.index):
		if touch.size()>=2:
			var pair: Array = touch.keys()
			var first: Vector2 = touch[pair[0]]
			var second: Vector2 = touch[pair[1]]
			var old: float = maxf(1,first.distance_to(second))
			touch[event.index]=event.position
			first=touch[pair[0]]
			second=touch[pair[1]]
			_zoom_at(first.distance_to(second)/old,(first+second)/2.0)
		elif event.index==drag_touch and not multi: _drag(event.position)
		touch[event.index]=event.position
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenTouch and not event.pressed and touch.has(event.index):
		touch.erase(event.index)
		if not multi and event.index==drag_touch: _release(event.position,true)
		if touch.is_empty(): _stop_drag()
		get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	var mouse: bool = event is InputEventMouseButton
	var tap: bool = event is InputEventScreenTouch
	if not (mouse or tap) or not event.pressed: return
	if mouse and event.device==InputEvent.DEVICE_ID_EMULATION: return
	if ui.helping: return
	if state==State.TITLE:
		if tap or event.button_index==MOUSE_BUTTON_LEFT:
			_start()
			get_viewport().set_input_as_handled()
		return
	if state!=State.PLAYING or start_lock>0 or ending>=0: return
	if ui.is_blocking(event.position): return
	pointer=event.position
	if mouse:
		if event.button_index==MOUSE_BUTTON_WHEEL_UP: _zoom_at(1.13,pointer)
		elif event.button_index==MOUSE_BUTTON_WHEEL_DOWN: _zoom_at(1.0/1.13,pointer)
		else:
			drag_kind=event.button_index
			drag_touch=-1
	elif tap:
		touch[event.index]=pointer
		if touch.size()>1:
			multi=true
			return
		drag_touch=event.index
		drag_kind=1
	down=pointer
	drag_last=pointer
	drag_far=false
	get_viewport().set_input_as_handled()

func _drag(at: Vector2) -> void:
	pointer=at
	if at.distance_to(down)>(13 if drag_touch>=0 else 7): drag_far=true
	if drag_far and (drag_touch>=0 or drag_kind!=1):
		_center(aim_cam-(at-drag_last)/cam.zoom.x,true)
	drag_last=at

func _release(at: Vector2,fat: bool) -> void:
	if drag_far:
		if not fat and drag_kind==1: _box_select(at)
	elif not ui.is_blocking(at): _map_tap(at,drag_kind!=1,fat)
	_stop_drag()

func _stop_drag() -> void:
	drag_kind=0
	drag_touch=-1
	drag_far=false
	multi=false
	touch.clear()
