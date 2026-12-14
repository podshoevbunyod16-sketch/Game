extends RefCounted
## The authoritative game simulation. Everything gameplay-relevant lives here:
## players, units, buildings, projectiles, economy, construction, production,
## combat, fog of war and match state.
##
## Deliberately independent of the scene tree: no nodes, no signals, no physics.
## The view layer reads this state each frame and draws it; the input layer and
## the AI only call public methods. That keeps the simulation deterministic,
## cheap on mobile and directly testable in headless CI.

const GameData := preload("res://game/core/game_data.gd")
const TerrainGen := preload("res://game/core/terrain_gen.gd")
const NavGrid := preload("res://game/core/nav_grid.gd")
const Rng := preload("res://game/core/rng.gd")

const MAX_UNITS_PER_PLAYER := 48
const MAX_BUILDINGS_PER_PLAYER := 22
const RETRY_INTERVAL := 0.65
const SUPPLY_DOCK_RADIUS := 11.0
const SUPPLY_FIELD_RADIUS := 9.5
const REPAIR_RATE := 0.055      # fraction of max HP per second
const CONSTRUCTION_MARGIN := 2   # cells around a new building kept free
const VISION_FAILSAFE := Vector3(99999, 0, 99999)

# Order constants
const ORD_IDLE := 0
const ORD_MOVE := 1
const ORD_ATTACK := 2
const ORD_ATTACK_MOVE := 3
const ORD_HARVEST := 4
const ORD_BUILD := 5
const ORD_GUARD := 6
const ORD_PATROL := 7
const ORD_STOP := 8
const ORD_REPAIR := 9

# Fog
const FOG_HIDDEN := 0
const FOG_SEEN := 1
const FOG_VISIBLE := 2

enum MatchState { SETUP, PLAYING, WON, LOST }

var terrain: TerrainGen = TerrainGen.new()
var rng: Rng = Rng.new(1)
var nav: NavGrid
var players: Array = []
var units: Dictionary = {}       # handle -> unit Dictionary
var buildings: Dictionary = {}   # handle -> building Dictionary
var projectiles: Array = []      # ephemeral dictionaries
var next_handle: int = 1
var time: float = 0.0
var state: int = MatchState.SETUP
var winner: int = -1
var match_time: float = 0.0
var speed: float = 1.0
var map_id: String = "dunes"
var difficulty: String = "normal"
var unit_limit: int = MAX_UNITS_PER_PLAYER
var elapsed_ticks: int = 0

# Fog of war, per player index. Stored as bytes at FOG_STEP cell resolution so
# memory stays tiny on phones (72x72 -> 24x24 per player, 3 arrays).
const FOG_STEP := 3
var fog_visible: Array = []
var fog_seen: Array = []
var fog_grid: int = 24
var _fog_accum: Array = []
var _fog_tick: int = 0

# Transient events for the view layer: "unit_died", "building_died",
# "projectile_fired", "damage", "build_complete", "unit_ready", "alert".
var events: Array = []
# Callback list for the AI (one controller object per AI player).
var ai_controllers: Array = []


func _init() -> void:
	pass


# ===========================================================================
# SETUP
# ===========================================================================
func setup(p_map: String, p_seed: int, p_difficulty: String, total_players: int, human_players: Array, factions: Array, starting_credits: int = 0) -> void:
	map_id = p_map
	difficulty = p_difficulty
	rng = Rng.new(p_seed)
	terrain.generate(p_map, p_seed, rng)
	nav = terrain.nav
	fog_grid = int(ceil(float(nav.size) / float(FOG_STEP)))
	players = []
	units.clear()
	buildings.clear()
	projectiles.clear()
	events.clear()
	next_handle = 1
	time = 0.0
	match_time = 0.0
	state = MatchState.PLAYING
	winner = -1
	var diff: Dictionary = GameData.DIFFICULTY.get(p_difficulty, GameData.DIFFICULTY["normal"])
	var start_credits := starting_credits
	if start_credits <= 0:
		start_credits = 6000
	for i in total_players:
		var slot := i % maxi(1, terrain.starts.size())
		var faction := "usa"
		if i < factions.size():
			faction = String(factions[i])
		var is_human := human_players.has(i)
		var p := {
			"index": i,
			"faction": faction,
			"team": i, # free-for-all: one team per player
			"human": is_human,
			"color": GameData.PLAYER_COLORS[i % GameData.PLAYER_COLORS.size()],
			"credits": float(start_credits) * (diff["start_bonus"] if not is_human else 1.0),
			"power_supply": 0,
			"power_demand": 0,
			"low_power": false,
			"power_ratio": 1.0,
			"start_cell": terrain.start_position(slot),
			"alive": true,
			"defeated": false,
			"units_built": 0,
			"units_lost": 0,
			"kills": 0,
			"buildings_lost": 0,
			"supply_delivered": 0.0,
			"income_rate": 0.0,
			"income_accum": 0.0,
			"income_timer": 0.0,
			"reserved_credits": 0.0,
			"ai": not is_human,
			"ai_state": "opening",
			"ai_attack_time": diff["first_attack"],
			"ai_attack_interval": diff["attack_interval"],
			"ai_rally": Vector3.ZERO,
			"ai_workers_requested": 0,
			"last_attack_time": -999.0,
			"attack_wave": 0,
			"alert_cell": Vector2i(-1, -1),
			"alert_time": -999.0,
			"harvesters_wanted": 2,
			"techs": {},
			"command_center": 0,
		}
		p["income_timer"] = 0.0
		players.append(p)
		fog_visible.append(_make_fog_grid(FOG_HIDDEN))
		fog_seen.append(_make_fog_grid(FOG_HIDDEN))
		_fog_accum.append(_make_fog_grid(0))
	# Spawn starting bases.
	for i in players.size():
		_spawn_start_base(players[i])
	# Give each AI a controller.
	ai_controllers.clear()
	for i in players.size():
		if players[i]["ai"]:
			ai_controllers.append({"player": i, "think_timer": 2.0 + rng.next_float() * 2.0})
	_recompute_power()
	fog_refresh(0)
	_push_event({"type": "match_start", "map": map_id})


func _make_fog_grid(value: int) -> PackedByteArray:
	var arr := PackedByteArray()
	arr.resize(fog_grid * fog_grid)
	for i in arr.size():
		arr[i] = value
	return arr


func _spawn_start_base(p: Dictionary) -> void:
	var faction := String(p["faction"])
	var cell: Vector2i = p["start_cell"]
	var cc_id := _command_center_id(faction)
	var cc := _create_building(p["index"], cc_id, cell, true)
	if cc.is_empty():
		return
	p["command_center"] = cc["handle"]
	# Every start base opens with a Supply Center: the harvester needs a dock to
	# deliver to, exactly like C&C. Without it the opening economy is dead.
	var sc_cell := _find_footprint_near(cc, Vector2i(3, 3), 9)
	if sc_cell != Vector2i(-1, -1):
		_create_building(p["index"], _supply_center_id(faction), sc_cell, true)
	# Two supply fields already exist near every start; give the player one
	# harvester and the faction's free army so a match starts alive.
	var harv_id := _harvester_id(faction)
	_spawn_unit(p["index"], harv_id, _spawn_point_near(cc, 5.5))
	for b in int(GameData.FACTIONS[faction].get("free_builders", 1)):
		_spawn_unit(p["index"], GameData.FACTIONS[faction]["builder"], _spawn_point_near(cc, 4.0 + float(b)))
	for uid in GameData.FACTIONS[faction].get("free_units", []):
		_spawn_unit(p["index"], String(uid), _spawn_point_near(cc, 6.5 + rng.next_float() * 2.0))


func _command_center_id(faction: String) -> String:
	match faction:
		"china":
			return "command_center_china"
		"gla":
			return "command_center_gla"
	return "command_center"


func _supply_center_id(faction: String) -> String:
	match faction:
		"china":
			return "supply_center_china"
		"gla":
			return "supply_center_gla"
	return "supply_center"


func _find_footprint_near(around: Dictionary, fp: Vector2i, radius: int) -> Vector2i:
	var origin: Vector2i = around["cell"]
	for r in range(1, radius + 1):
		for dz in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if absi(dx) != r and absi(dz) != r:
					continue
				var c := Vector2i(origin.x + dx, origin.y + dz)
				# _create_building re-centres a centre cell onto a footprint
				# origin, so test exactly the cells it will claim.
				if nav.area_walkable(nav.footprint_origin(c, fp), fp):
					return c
	return Vector2i(-1, -1)


func _harvester_id(faction: String) -> String:
	match faction:
		"china":
			return "supply_truck_china"
		"gla":
			return "worker_truck"
	return "supply_truck"


func _spawn_point_near(b: Dictionary, radius: float) -> Vector3:
	var p: Vector3 = b["pos"]
	var angle := rng.next_float() * TAU
	for attempt in 12:
		var a := angle + float(attempt) * 0.7
		var candidate := Vector3(p.x + sin(a) * radius, 0.0, p.z + cos(a) * radius)
		candidate = nav.nearest_walkable(candidate, 4)
		if nav.world_position_clear(candidate):
			return candidate
	return nav.nearest_walkable(Vector3(p.x + radius, 0, p.z))


# ===========================================================================
# ENTITY CREATION
# ===========================================================================
func _create_building(owner: int, bid: String, cell: Vector2i, instant: bool) -> Dictionary:
	var def: Dictionary = GameData.BUILDINGS.get(bid, {})
	if def.is_empty():
		return {}
	var fp: Array = def.get("footprint", [2, 2])
	var fpv := Vector2i(int(fp[0]), int(fp[1]))
	var origin := nav.footprint_origin(cell, fpv)
	if not nav.area_walkable(origin, fpv):
		return {}
	var handle := next_handle
	next_handle += 1
	var hp := float(def.get("hp", 500))
	var pos := _footprint_center(origin, fpv)
	var b := {
		"handle": handle,
		"owner": owner,
		"id": bid,
		"name": def.get("name", bid),
		"pos": pos,
		"cell": origin,
		"footprint": fpv,
		"faction": def.get("faction", "usa"),
		"hp": hp,
		"max_hp": hp,
		"built": 100.0 if instant else 0.0,
		"complete": instant,
		"power": int(def.get("power", 0)),
		"radar": bool(def.get("radar", false)),
		"armor": "building",
		"radius": GameData.building_radius(bid),
		"weapon": _weapon_copy(def.get("weapon", {})),
		"cooldown": 0.0,
		"turret_yaw": 0.0,
		"target": 0,
		"producing": [],      # [{id:String, progress:float, cost:int, time:float}]
		"rally": pos + Vector3(0, 0, 10),
		"builder": 0,          # unit handle assigned to construct (0 = none)
		"under_construction": not instant,
		"repairing": false,
		"last_damage_time": -999.0,
		"smoke_timer": 0.0,
		"provides": bool(def.get("radar", false)),
		"death_time": -1.0,
	}
	b["turret_yaw"] = _yaw_toward(pos, pos + Vector3(0, 0, 1))
	buildings[handle] = b
	nav.set_area_blocked(origin, fpv, true, handle)
	# Power/total bookkeeping.
	if instant:
		_apply_power(owner, b)
	return b


func _footprint_center(origin: Vector2i, fp: Vector2i) -> Vector3:
	var x := (float(origin.x) + float(fp.x) * 0.5) * NavGrid.CELL
	var z := (float(origin.y) + float(fp.y) * 0.5) * NavGrid.CELL
	return Vector3(x, nav.height_at(x, z), z)


func _spawn_unit(owner: int, uid: String, pos: Vector3) -> Dictionary:
	var def: Dictionary = GameData.UNITS.get(uid, {})
	if def.is_empty():
		return {}
	var handle := next_handle
	next_handle += 1
	var faction: String = String(players[owner]["faction"])
	var hp_mult := float(GameData.FACTIONS[faction].get("unit_hp", 1.0))
	var hp := float(def.get("hp", 100)) * hp_mult
	var is_air := bool(def.get("air", false))
	var y := nav.height_at(pos.x, pos.z)
	if is_air:
		y += float(def.get("altitude", 6.0))
	var u := {
		"handle": handle,
		"owner": owner,
		"id": uid,
		"name": def.get("name", uid),
		"kind": def.get("kind", "infantry"),
		"pos": Vector3(pos.x, y, pos.z),
		"yaw": rng.next_float() * TAU,
		"hp": hp,
		"max_hp": hp,
		"armor": def.get("armor", "infantry"),
		"speed": float(def.get("speed", 4.0)),
		"radius": float(def.get("radius", 0.6)),
		"sight": float(def.get("sight", 16.0)),
		"weapon": _weapon_copy(def.get("weapon", {})),
		"air": is_air,
		"altitude": float(def.get("altitude", 0.0)),
		"tractor": bool(def.get("tractor", false)),
		"harvest_capacity": int(def.get("harvest", 0)),
		"builder": bool(def.get("builder", false)),
		"squad": int(def.get("squad", 1)),
		"squad_hp": _squad_hp_array(int(def.get("squad", 1)), hp),
		"order": ORD_IDLE,
		"path": PackedVector3Array(),
		"path_index": 0,
		"target_pos": Vector3.ZERO,
		"target": 0,          # enemy unit or building handle
		"target_kind": "",    # "unit" | "building"
		"cooldown": 0.0,
		"turret_yaw": rng.next_float() * TAU,
		"veteran": 0,
		"experience": 0.0,
		"guard_pos": Vector3(pos.x, y, pos.z),
		"patrol_origin": Vector3(pos.x, y, pos.z),
		"patrol_target": Vector3.ZERO,
		"patrol_outbound": true,
		"guard_yaw": rng.next_float() * TAU,
		"harvest_state": "idle",   # idle -> to_field -> harvesting -> to_base -> unloading
		"harvest_load": 0,
		"harvest_timer": 0.0,
		"home_building": 0,
		"build_target": 0,
		"build_timer": 0.0,
		"retarget_timer": rng.next_float() * 0.4,
		"moving": false,
		"stuck_timer": 0.0,
		"last_pos": Vector3(pos.x, y, pos.z),
		"fire_flash": 0.0,
		"death_time": -1.0,
		"selected": false,
		"crush_timer": 0.0,
		"attack_move_origin": Vector3.ZERO,
		"atk_goal": Vector3(99999, 0, 99999),
		"atk_repath": 0.0,
		"build_repath": 0.0,
		"spawn_time": time,
	}
	units[handle] = u
	var pl: Dictionary = players[owner]
	pl["units_built"] = int(pl["units_built"]) + 1
	_push_event({"type": "unit_spawned", "handle": handle, "owner": owner, "id": uid})
	return u


func _weapon_copy(src) -> Dictionary:
	# Static weapon definitions live in GameData; instantiate a typed copy per
	# unit/structure so the interface never sees a raw Variant lookup.
	var out: Dictionary = {}
	if src == null or not (src is Dictionary):
		return out
	out = (src as Dictionary).duplicate(true)
	return out


func _squad_hp_array(count: int, hp: float) -> Array:
	var out := []
	var per := hp / float(maxi(1, count))
	for i in count:
		out.append(per)
	return out


# ===========================================================================
# UNIT STATS (faction modifiers, veterancy)
# ===========================================================================
func unit_damage(u: Dictionary) -> float:
	var w: Dictionary = u.get("weapon", {})
	if w.is_empty():
		return 0.0
	var faction: String = players[u["owner"]]["faction"]
	var mult := float(GameData.FACTIONS[faction].get("unit_damage", 1.0))
	var vet := 1.0 + 0.12 * float(u.get("veteran", 0))
	return float(w.get("damage", 0)) * mult * vet


func unit_range(u: Dictionary) -> float:
	var w: Dictionary = u.get("weapon", {})
	return float(w.get("range", 12.0))


func unit_cooldown(u: Dictionary) -> float:
	var w: Dictionary = u.get("weapon", {})
	var base := float(w.get("cooldown", 1.0))
	var vet := 1.0 - 0.08 * float(u.get("veteran", 0))
	return base * vet


func building_distance(b: Dictionary, p: Vector3) -> float:
	return Vector2(b["pos"].x - p.x, b["pos"].z - p.z).length()


# ===========================================================================
# COMMANDS (player input and AI both use these)
# ===========================================================================
func issue_move(handles: Array, dest: Vector3, attack_move: bool = false, formation: String = "") -> void:
	dest = nav.nearest_walkable(dest)
	if formation == "":
		formation = current_formation
	var slots: Array[Vector3] = _formation_slots(dest, handles.size(), formation)
	var i := 0
	for h in handles:
		var u = units.get(h, null)
		if u == null:
			continue
		if u["builder"] and u["order"] == ORD_BUILD:
			# Recall a builder from an unfinished building.
			var bt = buildings.get(u["build_target"], null)
			if bt != null and not bt["complete"]:
				bt["builder"] = 0
				_push_event({"type": "build_cancelled", "handle": bt["handle"]})
			u["build_target"] = 0
		u["order"] = ORD_ATTACK_MOVE if attack_move else ORD_MOVE
		u["target"] = 0
		u["target_kind"] = ""
		u["harvest_state"] = "idle"
		u["target_pos"] = slots[i] if i < slots.size() else dest
		u["attack_move_origin"] = dest
		u["path"] = nav.find_path(u["pos"], u["target_pos"])
		u["path_index"] = 0
		u["stuck_timer"] = 0.0
		u["guard_pos"] = u["target_pos"]
		i += 1
	_push_event({"type": "order_move", "dest": dest, "count": i, "attack": attack_move})


func issue_attack(handles: Array, target_handle: int, target_kind: String) -> void:
	for h in handles:
		var u = units.get(h, null)
		if u == null:
			continue
		u["order"] = ORD_ATTACK
		u["target"] = target_handle
		u["target_kind"] = target_kind
		u["harvest_state"] = "idle"
		u["path"] = PackedVector3Array()
		u["path_index"] = 0
		if u["builder"] and u["order"] == ORD_BUILD:
			u["build_target"] = 0
	_push_event({"type": "order_attack", "target": target_handle, "kind": target_kind})


func issue_guard(handles: Array) -> void:
	for h in handles:
		var u = units.get(h, null)
		if u == null:
			continue
		u["order"] = ORD_GUARD
		u["target"] = 0
		u["target_kind"] = ""
		u["guard_pos"] = u["pos"]
		u["guard_yaw"] = u["yaw"]
		u["path"] = PackedVector3Array()
		u["path_index"] = 0


## Patrol: walk to the patrol point, then walk back to the post the unit was
## standing on when the order was given, forever, engaging anything on the way.
func _do_patrol(u: Dictionary, dt: float) -> void:
	if u["target"] != 0:
		_do_attack_unit(u, dt)
		return
	var patrol_dest: Vector3 = u.get("patrol_target", Vector3.ZERO)
	var home: Vector3 = u.get("patrol_origin", u["pos"])
	if patrol_dest == Vector3.ZERO:
		u["order"] = ORD_IDLE
		return
	var upos: Vector3 = u["pos"]
	var heading_out: bool = bool(u.get("patrol_outbound", true))
	var dest := patrol_dest if heading_out else home
	var d := Vector2(upos.x - dest.x, upos.z - dest.z).length()
	if d <= 3.0:
		# Reached this end: turn around and head for the other one.
		u["patrol_outbound"] = not heading_out
		u["path"] = PackedVector3Array()
		u["path_index"] = 0
		return
	if u["path"].is_empty():
		u["path"] = nav.find_path(upos, dest)
		u["path_index"] = 0
	_follow_path(u, dt)


func issue_patrol(handles: Array, point: Vector3) -> void:
	for h in handles:
		var u = units.get(h, null)
		if u == null or u["harvest_capacity"] > 0 or u["builder"]:
			continue
		u["order"] = ORD_PATROL
		u["patrol_origin"] = u["pos"]
		u["patrol_target"] = point
		u["patrol_outbound"] = true
		u["target"] = 0
		u["target_kind"] = ""
		u["path"] = nav.find_path(u["pos"], point)
		u["path_index"] = 0
	_push_event({"type": "order_patrol", "count": handles.size(), "pos": point})


func issue_stop(handles: Array) -> void:
	for h in handles:
		var u = units.get(h, null)
		if u == null:
			continue
		if u["builder"] and u["order"] == ORD_BUILD:
			var bt = buildings.get(u["build_target"], null)
			if bt != null and not bt["complete"]:
				bt["builder"] = 0
				_push_event({"type": "build_cancelled", "handle": bt["handle"]})
			u["build_target"] = 0
		u["order"] = ORD_IDLE
		u["target"] = 0
		u["target_kind"] = ""
		u["path"] = PackedVector3Array()
		u["path_index"] = 0
		u["moving"] = false
		u["harvest_state"] = "idle"


func issue_harvest(handles: Array, field_cell: Vector2i = Vector2i(-1, -1), dock_handle: int = 0) -> void:
	for h in handles:
		var u = units.get(h, null)
		if u == null:
			continue
		if u["harvest_capacity"] <= 0:
			continue
		u["order"] = ORD_HARVEST
		u["harvest_state"] = "to_field"
		u["home_building"] = dock_handle
		u["harvest_load"] = 0
		u["target"] = 0
		u["target_kind"] = ""
		u["field_cell"] = field_cell
		u["path"] = PackedVector3Array()
		u["path_index"] = 0
	_push_event({"type": "order_harvest", "count": handles.size()})


func issue_repair(handles: Array, building_handle: int) -> void:
	var b = buildings.get(building_handle, null)
	if b == null:
		return
	for h in handles:
		var u = units.get(h, null)
		if u == null or not u["builder"]:
			continue
		if u["order"] == ORD_BUILD:
			var old = buildings.get(u["build_target"], null)
			if old != null and not old["complete"]:
				old["builder"] = 0
		u["order"] = ORD_REPAIR
		u["target"] = building_handle
		u["target_kind"] = "building"
		b["repairing"] = true
		b["repairer"] = u["handle"]


func issue_build(handle: int, bid: String) -> bool:
	var u = units.get(handle, null)
	if u == null or not u["builder"]:
		return false
	var def: Dictionary = GameData.BUILDINGS.get(bid, {})
	if def.is_empty():
		return false
	if not can_produce_building(u["owner"], bid):
		return false
	var cost := int(def.get("cost", 0))
	var pl: Dictionary = players[u["owner"]]
	if int(pl["credits"]) < cost:
		_push_event({"type": "alert", "owner": u["owner"], "text": "Insufficient funds"})
		return false
	# Return true; the caller then calls place_building which performs placement.
	return true


func can_produce_building(owner: int, bid: String) -> bool:
	var def: Dictionary = GameData.BUILDINGS.get(bid, {})
	if def.is_empty():
		return false
	if String(def.get("faction", "")) != String(players[owner]["faction"]):
		return false
	var req := String(def.get("requires", ""))
	var has := _has_completed_building(owner, req) if req != "" else true
	if bid == _command_center_id(players[owner]["faction"]):
		return false # only one CC, and it starts the game
	if _count_buildings(owner) >= MAX_BUILDINGS_PER_PLAYER:
		return false
	return has


## Why a structure cannot be built right now, in the player's words. The vague
## "Requirement missing" alert told the player nothing about what to build first.
func build_requirement_text(owner: int, bid: String) -> String:
	var def: Dictionary = GameData.BUILDINGS.get(bid, {})
	if def.is_empty():
		return "Unknown structure"
	var pl: Dictionary = players[owner]
	if String(def.get("faction", "")) != String(pl["faction"]):
		return "%s cannot build that" % String(GameData.FACTIONS[pl["faction"]]["short"])
	if bid == _command_center_id(pl["faction"]):
		return "Only one command center per base"
	if _count_buildings(owner) >= MAX_BUILDINGS_PER_PLAYER:
		return "Structure limit reached (%d)" % MAX_BUILDINGS_PER_PLAYER
	var req := String(def.get("requires", ""))
	if req != "" and not _has_completed_building(owner, req):
		var req_name := String(GameData.BUILDINGS.get(req, {}).get("name", req))
		return "Requires %s" % req_name
	return "Cannot build that"


func _has_completed_building(owner: int, bid: String) -> bool:
	if bid == "":
		return true
	for b in buildings.values():
		if b["owner"] == owner and b["id"] == bid and b["complete"]:
			return true
	return false


func _count_buildings(owner: int) -> int:
	var n := 0
	for b in buildings.values():
		if b["owner"] == owner:
			n += 1
	return n


func _count_units(owner: int) -> int:
	var n := 0
	for u in units.values():
		if u["owner"] == owner:
			n += 1
	return n


func can_place_building(owner: int, bid: String, cell: Vector2i) -> Dictionary:
	var def: Dictionary = GameData.BUILDINGS.get(bid, {})
	if def.is_empty():
		return {"ok": false, "reason": "unknown"}
	var fp: Array = def.get("footprint", [2, 2])
	var fpv := Vector2i(int(fp[0]), int(fp[1]))
	var origin := nav.footprint_origin(cell, fpv)
	var reason := "ok"
	for dz in range(-CONSTRUCTION_MARGIN, fpv.y + CONSTRUCTION_MARGIN):
		for dx in range(-CONSTRUCTION_MARGIN, fpv.x + CONSTRUCTION_MARGIN):
			var c := Vector2i(origin.x + dx, origin.y + dz)
			if not nav.in_bounds(c):
				return {"ok": false, "reason": "edge", "origin": origin}
	for c in nav.cells_for_footprint(origin, fpv):
		if not nav.is_walkable_layer(c):
			reason = "terrain"
			break
		if nav.blocked[nav.idx(c)] == 1:
			reason = "occupied"
			break
		# Reject very uneven ground.
		var h := nav.height_at_cell(c)
		for cc in [Vector2i(c.x + 1, c.y), Vector2i(c.x, c.y + 1)]:
			if nav.in_bounds(cc) and nav.walkable[nav.idx(cc)] == 0:
				if absf(nav.height_at_cell(cc) - h) > 2.5:
					reason = "terrain"
	# Keep a small buffer from other structures for readability.
	for dz2 in range(-CONSTRUCTION_MARGIN, fpv.y + CONSTRUCTION_MARGIN):
		for dx2 in range(-CONSTRUCTION_MARGIN, fpv.x + CONSTRUCTION_MARGIN):
			var c2 := Vector2i(origin.x + dx2, origin.y + dz2)
			if not nav.in_bounds(c2):
				continue
			var bi := nav.idx(c2)
			if nav.blocked[bi] == 1 and reason == "ok":
				reason = "occupied"
	return {"ok": reason == "ok", "reason": reason, "origin": origin}


func place_building(owner: int, builder_handle: int, bid: String, cell: Vector2i) -> Dictionary:
	var def: Dictionary = GameData.BUILDINGS.get(bid, {})
	var u = units.get(builder_handle, null)
	if def.is_empty() or u == null or not u["builder"] or u["owner"] != owner:
		return {}
	if not can_produce_building(owner, bid):
		_push_event({"type": "alert", "owner": owner, "text": build_requirement_text(owner, bid)})
		return {}
	var check := can_place_building(owner, bid, cell)
	if not check["ok"]:
		_push_event({"type": "alert", "owner": owner, "text": "Cannot build here"})
		return {}
	var cost := int(def.get("cost", 0))
	var pl: Dictionary = players[owner]
	if int(pl["credits"]) < cost:
		_push_event({"type": "alert", "owner": owner, "text": "Insufficient funds"})
		return {}
	pl["credits"] = float(pl["credits"]) - float(cost)
	pl["reserved_credits"] = float(pl["reserved_credits"]) - float(cost)
	var b := _create_building(owner, bid, cell, false)
	if b.is_empty():
		pl["credits"] += float(cost)
		return {}
	b["builder"] = builder_handle
	b["build_cost"] = cost
	u["order"] = ORD_BUILD
	u["build_target"] = b["handle"]
	u["target"] = 0
	u["target_kind"] = ""
	u["path"] = nav.find_path(u["pos"], b["pos"])
	u["path_index"] = 0
	_push_event({"type": "build_placed", "handle": b["handle"], "owner": owner, "id": bid})
	return b


func cancel_build(handle: int) -> void:
	var b = buildings.get(handle, null)
	if b == null or b["complete"]:
		return
	var cost := int(b.get("build_cost", 0))
	var refund := int(float(cost) * 0.75)
	var pl: Dictionary = players[b["owner"]]
	pl["credits"] = float(pl["credits"]) + float(refund)
	var u = units.get(b["builder"], null)
	if u != null:
		u["order"] = ORD_IDLE
		u["build_target"] = 0
	destroy_building(handle, true)
	_push_event({"type": "alert", "owner": b["owner"], "text": "Construction cancelled"})


func destroy_building(handle: int, silent: bool = false) -> void:
	var b = buildings.get(handle, null)
	if b == null:
		return
	var owner := int(b["owner"])
	var bpos: Vector3 = b["pos"]
	var bid: String = b["id"]
	_remove_building_from_power(b)
	_release_blocking(b)
	buildings.erase(handle)
	# Recall any builder.
	var u = units.get(b.get("builder", 0), null)
	if u != null and u["build_target"] == handle:
		u["build_target"] = 0
		if u["order"] == ORD_BUILD:
			u["order"] = ORD_IDLE
	# Units that were producing from this building stop.
	for uu in units.values():
		if uu.get("home_building", 0) == handle:
			uu["home_building"] = 0
			if uu["order"] == ORD_HARVEST:
				uu["harvest_state"] = "idle"
	if not silent:
		_push_event({"type": "building_died", "handle": handle, "pos": bpos, "owner": owner, "id": bid})
	players[owner]["buildings_lost"] = int(players[owner]["buildings_lost"]) + 1
	if bid == _command_center_id(players[owner]["faction"]):
		_defeat_player(owner)
	_check_victory()


func destroy_unit(handle: int, silent: bool = false) -> void:
	var u = units.get(handle, null)
	if u == null:
		return
	var owner := int(u["owner"])
	units.erase(handle)
	players[owner]["units_lost"] = int(players[owner]["units_lost"]) + 1
	if not silent:
		_push_event({"type": "unit_died", "handle": handle, "pos": u["pos"], "owner": owner, "id": u["id"], "air": u["air"]})
	if u["order"] == ORD_BUILD:
		var bt = buildings.get(u.get("build_target", 0), null)
		if bt != null and not bt["complete"]:
			bt["builder"] = 0


func _release_blocking(b: Dictionary) -> void:
	var origin: Vector2i = b["cell"]
	var fp: Vector2i = b["footprint"]
	for dz in fp.y:
		for dx in fp.x:
			var c := Vector2i(origin.x + dx, origin.y + dz)
			if nav.in_bounds(c):
				var i := nav.idx(c)
				if nav.occupied_by[i] == b["handle"]:
					nav.blocked[i] = 0
					nav.occupied_by[i] = 0


# ===========================================================================
# PRODUCTION
# ===========================================================================
func get_production_options(owner: int, building_handle: int) -> Array:
	var b = buildings.get(building_handle, null)
	if b == null or not b["complete"] or b["owner"] != owner:
		return []
	var def: Dictionary = GameData.BUILDINGS.get(b["id"], {})
	var out := []
	for uid in def.get("produces", []):
		var udef: Dictionary = GameData.UNITS.get(String(uid), {})
		if udef.is_empty():
			continue
		var faction_mult: float = float(GameData.FACTIONS[String(udef.get("faction", "usa"))].get("unit_cost", 1.0))
		if b["owner"] >= 0:
			faction_mult = float(GameData.FACTIONS[players[b["owner"]]["faction"]].get("unit_cost", 1.0))
		var cost := int(round(float(udef.get("cost", 0)) * faction_mult))
		var time_mult: float = float(GameData.FACTIONS[players[b["owner"]]["faction"]].get("unit_build", 1.0))
		if players[b["owner"]]["ai"]:
			time_mult *= float(GameData.DIFFICULTY[difficulty]["unit_build"])
		out.append({
			"id": String(uid),
			"name": udef.get("name", uid),
			"cost": cost,
			"build_time": float(udef.get("build", 5.0)) * time_mult,
			"icon": udef.get("icon", "infantry"),
			"desc": udef.get("desc", ""),
			"def": udef,
		})
	return out


func queue_unit(building_handle: int, uid: String) -> bool:
	var b = buildings.get(building_handle, null)
	if b == null or not b["complete"]:
		return false
	var options := get_production_options(b["owner"], building_handle)
	var found := {}
	for o in options:
		if o["id"] == uid:
			found = o
			break
	if found.is_empty():
		return false
	if b["producing"].size() >= 5:
		return false
	var pl: Dictionary = players[b["owner"]]
	var cost: int = found["cost"]
	if int(pl["credits"]) < cost:
		_push_event({"type": "alert", "owner": b["owner"], "text": "Insufficient funds"})
		return false
	if _count_units(b["owner"]) + _queued_units(b["owner"]) >= unit_limit:
		_push_event({"type": "alert", "owner": b["owner"], "text": "Unit limit reached"})
		return false
	pl["credits"] = float(pl["credits"]) - float(cost)
	b["producing"].append({"id": uid, "progress": 0.0, "cost": cost, "time": float(found["build_time"])})
	_push_event({"type": "production_queued", "handle": building_handle, "id": uid, "owner": b["owner"]})
	return true


func _queued_units(owner: int) -> int:
	var n := 0
	for b in buildings.values():
		if b["owner"] == owner:
			n += b["producing"].size()
	return n


func cancel_queue(building_handle: int, index: int) -> void:
	var b = buildings.get(building_handle, null)
	if b == null:
		return
	if index < 0 or index >= b["producing"].size():
		return
	var item: Dictionary = b["producing"][index]
	var refund := int(float(item.get("cost", 0)) * 0.8)
	players[b["owner"]]["credits"] = float(players[b["owner"]]["credits"]) + float(refund)
	b["producing"].remove_at(index)


func set_rally(building_handle: int, pos: Vector3) -> void:
	var b = buildings.get(building_handle, null)
	if b == null:
		return
	b["rally"] = nav.nearest_walkable(pos)
	_push_event({"type": "rally_set", "handle": building_handle, "pos": b["rally"]})


# ===========================================================================
# MAIN TICK
# ===========================================================================
func tick(delta: float) -> void:
	if state != MatchState.PLAYING:
		return
	var dt := delta * speed
	time += dt
	match_time += dt
	elapsed_ticks += 1
	_update_buildings(dt)
	_update_units(dt)
	_update_projectiles(dt)
	_recompute_power()
	_fog_tick = int(_fog_tick) + 1
	if _fog_tick % 3 == 0:
		for i in players.size():
			fog_refresh(i)
	_update_ai(dt)
	_check_victory()


func _update_buildings(dt: float) -> void:
	var to_remove: Array = []
	for b in buildings.values():
		var owner := int(b["owner"])
		if not b["complete"]:
			if b["builder"] == 0:
				# No builder assigned: decay slowly so abandoned sites don't
				# linger forever.
				b["built"] = maxf(0.0, float(b["built"]) - dt * 1.5)
			else:
				var builder = units.get(b["builder"], null)
				if builder == null:
					b["builder"] = 0
				else:
					var speed_mult := float(GameData.FACTIONS[b["faction"]].get("build_speed", 1.0))
					if players[owner]["low_power"]:
						speed_mult *= 0.55
					b["built"] = minf(100.0, float(b["built"]) + dt * (100.0 / maxf(4.0, _build_time(b))) * speed_mult)
					if b["built"] >= 100.0:
						b["complete"] = true
						b["under_construction"] = false
						b["builder"] = 0
						if builder != null:
							builder["order"] = ORD_IDLE
							builder["build_target"] = 0
						_apply_power(owner, b)
						_push_event({"type": "build_complete", "handle": b["handle"], "owner": owner, "pos": b["pos"], "id": b["id"]})
		else:
			# Defence turrets acquire and fire automatically.
			if not b["weapon"].is_empty():
				_update_building_weapon(b, dt)
			# Self repair when no builder nearby.
			if b["repairing"] and b["hp"] < b["max_hp"]:
				var repairer = units.get(b.get("repairer", 0), null)
				if repairer != null and repairer["order"] == ORD_REPAIR:
					var rate: float = float(b["max_hp"]) * REPAIR_RATE
					var cost_per_sec: float = float(b["max_hp"]) * REPAIR_RATE * 0.08
					if int(players[owner]["credits"]) > 0:
						b["hp"] = minf(b["max_hp"], b["hp"] + rate * dt)
						players[owner]["credits"] = maxf(0.0, float(players[owner]["credits"]) - cost_per_sec * dt)
						b["last_damage_time"] = time
				else:
					b["repairing"] = false
					b["repairer"] = 0
			# Production queues.
			if not b["producing"].is_empty():
				var item: Dictionary = b["producing"][0]
				var prod_speed := 1.0
				if players[owner]["low_power"]:
					prod_speed *= 0.6
				item["progress"] = float(item["progress"]) + dt * prod_speed
				if float(item["progress"]) >= float(item["time"]):
					_complete_production(b, item)
		# Death / smoke handling
		if b.has("death_time") and float(b["death_time"]) >= 0.0:
			to_remove.append(b["handle"])
	for h in to_remove:
		if buildings.has(h):
			buildings.erase(h)


func _build_time(b: Dictionary) -> float:
	var def: Dictionary = GameData.BUILDINGS.get(b["id"], {})
	return float(def.get("build", 12.0))


func _complete_production(b: Dictionary, item: Dictionary) -> void:
	b["producing"].remove_at(0)
	var owner := int(b["owner"])
	var uid := String(item["id"])
	if _count_units(owner) >= unit_limit:
		_push_event({"type": "alert", "owner": owner, "text": "Unit limit reached"})
		return
	var spawn := _spawn_point_near(b, b["radius"] + 2.4)
	var u := _spawn_unit(owner, uid, spawn)
	if u.is_empty():
		print("DBG complete_production: spawn failed uid=", uid, " spawn=", spawn, " known=", GameData.UNITS.has(uid))
		return

	var rally: Vector3 = b["rally"]
	u["order"] = ORD_MOVE if not u["air"] else ORD_MOVE
	u["target_pos"] = rally
	u["path"] = nav.find_path(u["pos"], rally)
	u["guard_pos"] = rally
	_push_event({"type": "unit_ready", "handle": u["handle"], "owner": owner, "id": uid, "pos": spawn})


func _update_building_weapon(b: Dictionary, dt: float) -> void:
	if b["cooldown"] > 0.0:
		b["cooldown"] = maxf(0.0, float(b["cooldown"]) - dt)
	var w: Dictionary = b["weapon"]
	var range_m := float(w.get("range", 18.0))
	var pos: Vector3 = b["pos"]
	pos.y += 2.5
	var target = null
	var target_kind := ""
	var own := int(b["owner"])
	if b["target"] != 0:
		target = _lookup_target(int(b["target"]), String(b["target_kind"]))
		if target != null:
			var d := _dist3(pos, target["pos"])
			if d > range_m + 1.0:
				target = null
			elif not GameData.weapon_can_target(w, String(target["armor"])):
				target = null
	if target == null:
		var found: Dictionary = _acquire_target(pos, range_m, String(w.get("class", "small_arms")), 2.5, true, own)
		b["target"] = found["handle"]
		b["target_kind"] = found["kind"]
		target = found["object"]
	if target == null:
		return
	# Rotate turret toward target.
	var desired_yaw := _yaw_toward(pos, target["pos"])
	b["turret_yaw"] = _rotate_toward(float(b["turret_yaw"]), desired_yaw, dt * 3.2)
	var facing := absf(_angle_diff(float(b["turret_yaw"]), desired_yaw))
	var uses_turret := float(w.get("turret", 360.0)) < 120.0
	if uses_turret and facing > 0.5:
		return
	if b["cooldown"] <= 0.0:
		b["cooldown"] = float(w.get("cooldown", 1.0))
		_fire_weapon(pos, target, w, int(b["owner"]), true)
		_push_event({"type": "building_fire", "handle": b["handle"], "target": target.get("handle", 0), "class": w.get("class", "small_arms")})


# ===========================================================================
# UNITS
# ===========================================================================
func _update_units(dt: float) -> void:
	var dead: Array = []
	for u in units.values():
		if u["fire_flash"] > 0.0:
			u["fire_flash"] = maxf(0.0, float(u["fire_flash"]) - dt)
		if u["cooldown"] > 0.0:
			u["cooldown"] = maxf(0.0, float(u["cooldown"]) - dt)
		if u["stuck_timer"] > 0.0:
			u["stuck_timer"] = maxf(0.0, float(u["stuck_timer"]) - dt)
		if u["retarget_timer"] > 0.0:
			u["retarget_timer"] = maxf(0.0, float(u["retarget_timer"]) - dt)
		if u["crush_timer"] > 0.0:
			u["crush_timer"] = maxf(0.0, float(u["crush_timer"]) - dt)
		match int(u["order"]):
			ORD_MOVE:
				_do_move(u, dt)
				_auto_engage(u, dt)
			ORD_ATTACK_MOVE:
				_auto_engage(u, dt)
				if u["target"] == 0:
					_do_move(u, dt)
				elif _unit_can_attack(u):
					_do_attack_unit(u, dt)
			ORD_ATTACK:
				_do_attack_unit(u, dt)
			ORD_GUARD:
				_do_guard(u, dt)
				_auto_engage(u, dt)
			ORD_HARVEST:
				_do_harvest(u, dt)
			ORD_BUILD:
				_do_build(u, dt)
			ORD_PATROL:
				_do_patrol(u, dt)
				_auto_engage(u, dt)
			ORD_REPAIR:
				_do_repair(u, dt)
			_:
				_do_idle(u, dt)
				_auto_engage(u, dt)
		# Ground units sit on the terrain; aircraft hover.
		var upos: Vector3 = u["pos"]
		if not u["air"]:
			upos.y = nav.height_at(upos.x, upos.z)
		# Keep units inside the map.
		var limit := float(nav.size) * NavGrid.CELL - 1.0
		upos.x = clampf(upos.x, 1.0, limit)
		upos.z = clampf(upos.z, 1.0, limit)
		u["pos"] = upos
		if u["hp"] <= 0.0:
			dead.append(u["handle"])
	for h in dead:
		var u2 = units.get(h, null)
		if u2 != null:
			_push_event({"type": "unit_died", "handle": h, "pos": u2["pos"], "owner": u2["owner"], "id": u2["id"], "air": u2["air"]})
			# Award kill experience.
			units.erase(h)
			players[u2["owner"]]["units_lost"] = int(players[u2["owner"]]["units_lost"]) + 1


func _unit_can_attack(u: Dictionary) -> bool:
	return not u["weapon"].is_empty()


func _do_move(u: Dictionary, dt: float) -> void:
	if u["target"] != 0:
		return
	if _follow_path(u, dt):
		u["order"] = ORD_IDLE
		u["moving"] = false
		u["guard_pos"] = u["pos"]
	else:
		u["moving"] = true


func _do_guard(u: Dictionary, dt: float) -> void:
	var gp: Vector3 = u["guard_pos"]
	var d := Vector2(u["pos"].x - gp.x, u["pos"].z - gp.z).length()
	if d > 3.0 and u["target"] == 0:
		if u["path"].is_empty():
			u["path"] = nav.find_path(u["pos"], gp)
			u["path_index"] = 0
		_follow_path(u, dt)
	else:
		u["moving"] = false
		u["yaw"] = _rotate_toward(float(u["yaw"]), float(u["guard_yaw"]), dt * 2.0)


func _do_attack_unit(u: Dictionary, dt: float) -> void:
	var target = _lookup_target(int(u["target"]), String(u["target_kind"]))
	if target == null:
		# Target gone: look for another close enemy, else idle.
		var upos0: Vector3 = u["pos"]
		var found: Dictionary = _acquire_target(upos0, float(u["sight"]), String(u["weapon"].get("class", "small_arms")), 0.0, false, int(u["owner"]))
		if found["object"] == null:
			u["target"] = 0
			u["target_kind"] = ""
			u["order"] = ORD_IDLE
			return
		u["target"] = found["handle"]
		u["target_kind"] = found["kind"]
		target = found["object"]
	var tpos: Vector3 = target["pos"]
	var w: Dictionary = u["weapon"]
	var rng_m := unit_range(u)
	var stop_dist := rng_m * 0.86 + float(target.get("radius", 0.6)) + (float(target.get("radius", 2.0)) if u["target_kind"] == "building" else 0.0)
	var min_range := float(w.get("min_range", 0.0))
	var d := _dist2(u["pos"], tpos)
	if d > stop_dist and u["target_kind"] == "unit":
		# Close in on mobile targets.
		u["atk_repath"] = float(u.get("atk_repath", 0.0)) - dt
		var goal: Vector3 = u.get("atk_goal", Vector3(99999, 0, 99999))
		if u["path"].is_empty() or float(u["atk_repath"]) <= 0.0 or _dist2(goal, tpos) > 2.5:
			u["path"] = nav.find_path(u["pos"], tpos)
			u["path_index"] = 0
			u["atk_goal"] = tpos
			u["atk_repath"] = 0.9
		u["moving"] = true
		_follow_path(u, dt)
		d = _dist2(u["pos"], tpos)
		if d > rng_m * 1.02:
			return
	elif d > stop_dist and u["target_kind"] == "building":
		# Structures block the grid: walk to the nearest reachable edge and fire
		# as soon as the weapon bears, even if the path is exhausted.
		u["atk_repath"] = float(u.get("atk_repath", 0.0)) - dt
		if u["path"].is_empty() and float(u["atk_repath"]) <= 0.0:
			u["path"] = nav.find_path(u["pos"], tpos)
			u["path_index"] = 0
			u["atk_repath"] = 1.4
		if not u["path"].is_empty():
			u["moving"] = true
			_follow_path(u, dt)
		d = _dist2(u["pos"], tpos)
		if d > rng_m * 1.02:
			return
	u["moving"] = false
	if d < min_range and d > 0.1:
		# Too close for artillery: back away slightly.
		var upos1: Vector3 = u["pos"]
		var away: Vector3 = upos1 + (upos1 - tpos).normalized() * 3.0
		u["path"] = nav.find_path(u["pos"], away)
		u["path_index"] = 0
		_follow_path(u, dt)
		return
	u["path"] = PackedVector3Array()
	u["path_index"] = 0
	var desired_yaw := _yaw_toward(u["pos"], tpos)
	u["yaw"] = _rotate_toward(float(u["yaw"]), desired_yaw, dt * 2.6)
	if not u["weapon"].is_empty():
		u["turret_yaw"] = _rotate_toward(float(u["turret_yaw"]), desired_yaw, dt * 3.4)
	if u["cooldown"] <= 0.0:
		u["cooldown"] = unit_cooldown(u)
		u["fire_flash"] = 0.09
		_fire_weapon(u["pos"], target, u["weapon"], int(u["owner"]), false, u)


func _do_idle(u: Dictionary, dt: float) -> void:
	u["moving"] = false
	if u["harvest_capacity"] > 0 and u["harvest_state"] == "idle" and u["home_building"] != 0:
		return
	if u["path"].size() > 0:
		_do_move(u, dt)


func _do_harvest(u: Dictionary, dt: float) -> void:
	var owner := int(u["owner"])
	# Auto-assign the nearest supply center if no dock.
	if u["home_building"] == 0 or not buildings.has(u["home_building"]):
		var upos2: Vector3 = u["pos"]
		var dock = _nearest_dock(owner, upos2)
		if dock == null:
			u["order"] = ORD_IDLE
			return
		u["home_building"] = dock["handle"]
	var state: String = u["harvest_state"]
	if state == "idle":
		u["harvest_state"] = "to_field"
		state = "to_field"
	if state == "to_field":
		var upos3: Vector3 = u["pos"]
		# Sticky field choice: keep the assigned field unless it was lost.
		var field = _find_supply_field(int(u.get("field_cell_index", -1)))
		if field == null:
			field = _best_supply_field(upos3)
			if field != null:
				u["field_cell_index"] = _supply_index(field)
		if field == null:
			u["order"] = ORD_IDLE
			return
		var field_pos: Vector3 = nav.cell_to_world(field["cell"])
		var d := Vector2(u["pos"].x - field_pos.x, u["pos"].z - field_pos.z).length()
		if d <= SUPPLY_FIELD_RADIUS:
			u["harvest_state"] = "harvesting"
			u["harvest_timer"] = 2.0 + rng.next_float() * 0.8
			u["harvest_load"] = 0
			u["path"] = PackedVector3Array()
			return
		if u["path"].is_empty():
			u["path"] = nav.find_path(u["pos"], field_pos)
			u["path_index"] = 0
		_follow_path(u, dt)
		return
	if state == "harvesting":
		u["harvest_timer"] = maxf(0.0, float(u["harvest_timer"]) - dt)
		u["harvest_load"] = int(minf(float(u["harvest_capacity"]), float(u["harvest_capacity"]) * (1.0 - float(u["harvest_timer"]) / 2.8)))
		if u["harvest_timer"] <= 0.0:
			u["harvest_load"] = u["harvest_capacity"]
			u["harvest_state"] = "to_base"
		return
	if state == "to_base":
		var dock = buildings.get(u["home_building"], null)
		if dock == null:
			u["harvest_state"] = "idle"
			return
		var dock_pos: Vector3 = dock["pos"]
		var dd := Vector2(u["pos"].x - dock_pos.x, u["pos"].z - dock_pos.z).length()
		if dd <= SUPPLY_DOCK_RADIUS:
			players[owner]["credits"] = float(players[owner]["credits"]) + float(u["harvest_load"])
			players[owner]["supply_delivered"] = float(players[owner]["supply_delivered"]) + float(u["harvest_load"])
			_push_event({"type": "supply_delivered", "owner": owner, "amount": u["harvest_load"], "pos": dock_pos})
			u["harvest_load"] = 0
			u["harvest_state"] = "to_field"
			u["path"] = PackedVector3Array()
			return
		if u["path"].is_empty():
			u["path"] = nav.find_path(u["pos"], dock_pos)
			u["path_index"] = 0
		_follow_path(u, dt)


func _do_build(u: Dictionary, dt: float) -> void:
	var b = buildings.get(u.get("build_target", 0), null)
	if b == null:
		u["order"] = ORD_IDLE
		u["build_target"] = 0
		return
	if b["complete"]:
		u["order"] = ORD_IDLE
		u["build_target"] = 0
		return
	var bp: Vector3 = b["pos"]
	var d := Vector2(u["pos"].x - bp.x, u["pos"].z - bp.z).length()
	var reach: float = float(b["radius"]) + 3.0
	if d > reach:
		u["build_repath"] = float(u.get("build_repath", 0.0)) - dt
		if u["path"].is_empty() and float(u["build_repath"]) <= 0.0:
			u["path"] = nav.find_path(u["pos"], bp)
			u["path_index"] = 0
			u["build_repath"] = 1.2
		_follow_path(u, dt)
	else:
		u["moving"] = false
		u["path"] = PackedVector3Array()
		u["yaw"] = _rotate_toward(float(u["yaw"]), _yaw_toward(u["pos"], bp), dt * 2.0)
		b["builder"] = u["handle"]


func _do_repair(u: Dictionary, dt: float) -> void:
	var b = buildings.get(u["target"], null)
	if b == null or b["owner"] != u["owner"]:
		u["order"] = ORD_IDLE
		return
	var bp: Vector3 = b["pos"]
	var d := Vector2(u["pos"].x - bp.x, u["pos"].z - bp.z).length()
	if d > b["radius"] + 3.0:
		if u["path"].is_empty():
			u["path"] = nav.find_path(u["pos"], bp)
			u["path_index"] = 0
		_follow_path(u, dt)
	else:
		u["moving"] = false
		b["repairing"] = true
		b["repairer"] = u["handle"]
		if b["hp"] >= b["max_hp"]:
			b["repairing"] = false


func _auto_engage(u: Dictionary, dt: float) -> void:
	if u["weapon"].is_empty():
		return
	if u["target"] != 0:
		var t = _lookup_target(int(u["target"]), String(u["target_kind"]))
		if t == null or _dist2(u["pos"], t["pos"]) > unit_range(u) * 1.3:
			u["target"] = 0
			u["target_kind"] = ""
		else:
			_do_attack_unit(u, dt)
			return
	if u["retarget_timer"] > 0.0:
		return
	u["retarget_timer"] = 0.35 + rng.next_float() * 0.25
	var upos4: Vector3 = u["pos"]
	var found: Dictionary = _acquire_target(upos4, unit_range(u) + 2.0, String(u["weapon"].get("class", "small_arms")), 0.0, false, int(u["owner"]))
	if found["object"] != null:
		u["target"] = found["handle"]
		u["target_kind"] = found["kind"]
		var clamp_pos: Vector3 = u["pos"]
		u["path"] = PackedVector3Array()
		_do_attack_unit(u, dt)


func _follow_path(u: Dictionary, dt: float, force_target: Variant = null) -> bool:
	var path: PackedVector3Array = u["path"]
	if path.is_empty() or u["path_index"] >= path.size():
		u["moving"] = false
		u["path"] = PackedVector3Array()
		u["path_index"] = 0
		return true
	var goal: Vector3 = path[path.size() - 1]
	# If something blocks the path mid-way (new building), repath.
	var here := Vector2(u["pos"].x, u["pos"].z)
	var next_wp: Vector3 = path[u["path_index"]]
	var dir := Vector2(next_wp.x - u["pos"].x, next_wp.z - u["pos"].z)
	var dist := dir.length()
	if dist < 1.1:
		u["path_index"] = int(u["path_index"]) + 1
		if u["path_index"] >= path.size():
			u["moving"] = false
			u["path"] = PackedVector3Array()
			u["path_index"] = 0
			return true
		next_wp = path[u["path_index"]]
		dir = Vector2(next_wp.x - u["pos"].x, next_wp.z - u["pos"].z)
		dist = dir.length()
	# Blocked by an enemy structure? Stop and let combat handle it.
	if dir.length_squared() > 0.0001:
		var upos5: Vector3 = u["pos"]
		var probe: Vector3 = upos5 + Vector3(dir.x, 0, dir.y).normalized() * minf(dist, float(u["radius"]) + 1.4)
		var pc := nav.world_to_cell(probe)
		if nav.in_bounds(pc) and nav.blocked[nav.idx(pc)] == 1 and not u["air"]:
			var blocker_handle := nav.occupied_by[nav.idx(pc)]
			var blocker = buildings.get(blocker_handle, null)
			if blocker != null and blocker["owner"] != u["owner"] and not u["weapon"].is_empty():
				u["order"] = ORD_ATTACK
				u["target"] = blocker_handle
				u["target_kind"] = "building"
				u["path"] = PackedVector3Array()
				u["path_index"] = 0
				return false
	var step := float(u["speed"]) * dt
	var vdir := Vector3(dir.x, 0, dir.y).normalized()
	u["pos"] += vdir * minf(step, dist)
	u["pos"].y = nav.height_at(u["pos"].x, u["pos"].z) + (u["altitude"] if u["air"] else 0.0)
	u["yaw"] = _rotate_toward(float(u["yaw"]), _yaw_from_dir(vdir), dt * 4.5)
	# Destination reached?
	var to_goal := Vector2(goal.x - u["pos"].x, goal.z - u["pos"].z).length()
	if to_goal < 1.4 and u["path_index"] >= path.size() - 1:
		u["moving"] = false
		u["path"] = PackedVector3Array()
		u["path_index"] = 0
		return true
	return false


func _do_attack_building(u: Dictionary, dt: float) -> void:
	pass


# ===========================================================================
# TARGETING
# ===========================================================================
func _lookup_target(handle: int, kind: String):
	if kind == "building":
		return buildings.get(handle, null)
	return units.get(handle, null)


func _acquire_target(pos: Vector3, range_m: float, wclass: String, radius_pad: float = 0.0, defensive: bool = false, owner: int = -1):
	# Score by: can target, distance, and target class priority.
	var best = null
	var best_kind := ""
	var best_score := 1e20
	var weapon := {"class": wclass, "hits_air": wclass == "aa"}
	for u in units.values():
		if owner >= 0 and u["owner"] == owner:
			continue
		if owner < 0 and defensive:
			pass
		var d := _dist2(pos, u["pos"])
		if d > range_m + radius_pad + float(u["radius"]):
			continue
		if u["air"] and not (wclass == "aa" or wclass == "laser" or wclass == "explosive" or wclass == "rocket"):
			# Only dedicated AA and some rockets hit air.
			continue
		if not u["air"] and wclass == "aa":
			continue
		var armor: String = u["armor"]
		var mult := GameData.damage_multiplier(wclass, armor)
		if mult <= 0.0:
			continue
		var score := d - mult * 6.0
		if u["air"] and wclass == "aa":
			score -= 25.0
		if score < best_score:
			best_score = score
			best = u
			best_kind = "unit"
	# Structures (defensive weapons prefer units, but will hit buildings).
	for b in buildings.values():
		if owner >= 0 and b["owner"] == owner:
			continue
		var d2 := _dist2(pos, b["pos"])
		if d2 > range_m + radius_pad + float(b["radius"]):
			continue
		var mult2 := GameData.damage_multiplier(wclass, "building")
		if mult2 <= 0.0:
			continue
		var score2 := d2 + 14.0 - mult2 * 4.0
		if score2 < best_score:
			best_score = score2
			best = b
			best_kind = "building"
	return {"object": best, "kind": best_kind, "handle": (best["handle"] if best != null else 0)}


func _nearest_dock(owner: int, pos: Vector3):
	var best = null
	var best_d := 1e20
	for b in buildings.values():
		if b["owner"] != owner or not b["complete"]:
			continue
		var def: Dictionary = GameData.BUILDINGS.get(b["id"], {})
		var is_dock := false
		for prod in def.get("produces", []):
			if GameData.UNITS.get(String(prod), {}).get("harvest", 0) > 0:
				is_dock = true
				break
		if not is_dock:
			continue
		var d := _dist2(pos, b["pos"])
		if d < best_d:
			best_d = d
			best = b
	return best


func _supply_index(field: Dictionary) -> int:
	for i in terrain.supplies.size():
		if terrain.supplies[i] == field:
			return i
	return -1


func _find_supply_field(index: int):
	if index < 0 or index >= terrain.supplies.size():
		return null
	return terrain.supplies[index]


func _best_supply_field(pos: Vector3):
	var best = null
	var best_d := 1e20
	for s in terrain.supplies:
		var p: Vector3 = nav.cell_to_world(s["cell"])
		var d := Vector2(p.x - pos.x, p.z - pos.z).length()
		if d < best_d:
			best_d = d
			best = s
	return best


# ===========================================================================
# COMBAT
# ===========================================================================
func _fire_weapon(from_pos: Vector3, target: Dictionary, w: Dictionary, owner: int, from_building: bool, shooter: Variant = null) -> void:
	var wclass := String(w.get("class", "small_arms"))
	var damage := float(w.get("damage", 10.0))
	if shooter != null:
		damage = unit_damage(shooter)
	var faction_dmg := float(GameData.FACTIONS[players[owner]["faction"]].get("unit_damage", 1.0))
	damage *= faction_dmg if shooter != null else 1.0
	var turret := 0.0
	if shooter != null:
		turret = float(shooter["turret_yaw"])
	elif from_building:
		turret = 0.0
	var muzzle := from_pos
	muzzle.y += 0.4
	var fx := String(GameData.WEAPON_FX.get(wclass, "tracer"))
	var speed := float(w.get("projectile_speed", 0.0))
	var splash := float(w.get("splash", 0.0))
	var target_pos: Vector3 = target["pos"]
	target_pos.y += 0.6
	match fx:
		"laser", "tracer":
			# Instant hitscan with a visual beam segment.
			apply_damage(target, damage, wclass, owner)
			_push_event({"type": "beam", "from": muzzle, "to": target_pos, "class": wclass})
		"flame":
			apply_damage(target, damage, wclass, owner)
			if splash > 0.0:
				_splash_damage(target_pos, splash, damage * 0.55, wclass, owner, target)
			_push_event({"type": "flame", "from": muzzle, "to": target_pos})
		_:
			if speed <= 0.0:
				speed = 42.0
			projectiles.append({
				"from": muzzle,
				"pos": muzzle,
				"target_handle": target["handle"],
				"target_kind": "building" if target.has("footprint") else "unit",
				"target_pos": target_pos,
				"speed": speed,
				"damage": damage,
				"class": wclass,
				"owner": owner,
				"fx": fx,
				"splash": splash,
				"life": 5.0,
				"shooter": shooter["handle"] if shooter != null else 0,
			})
	_push_event({"type": "weapon_fired", "class": wclass, "owner": owner, "pos": muzzle, "fx": fx})


func apply_damage(target: Dictionary, damage: float, wclass: String, attacker_owner: int) -> void:
	var armor := String(target.get("armor", "infantry"))
	var mult := GameData.damage_multiplier(wclass, armor)
	var dmg := damage * mult
	if dmg <= 0.0:
		return
	target["hp"] = float(target["hp"]) - dmg
	if target.has("footprint"):
		target["last_damage_time"] = time
		if not target["under_construction"]:
			players[target["owner"]]["alert_cell"] = nav.world_to_cell(target["pos"])
			players[target["owner"]]["alert_time"] = time
	else:
		# Squad health: distribute across visible squad members.
		_update_squad_health(target)
	if attacker_owner >= 0 and attacker_owner != target["owner"]:
		players[attacker_owner]["kills"] = int(players[attacker_owner]["kills"]) + (1 if float(target["hp"]) <= 0.0 else 0)
	_push_event({"type": "damage", "target": target.get("handle", 0), "amount": dmg, "pos": target["pos"]})
	if float(target["hp"]) <= 0.0:
		if target.has("footprint"):
			_destroy_building_effects(target)
			destroy_building(target["handle"])
		else:
			_credit_kill(target, attacker_owner)


func _update_squad_health(u: Dictionary) -> void:
	var squad: Array = u.get("squad_hp", [])
	if squad.is_empty():
		return
	var share := float(u["hp"]) / float(u["max_hp"])
	var per := float(u["max_hp"]) / float(squad.size())
	var rem := float(u["hp"])
	for i in squad.size():
		squad[i] = clampf(rem, 0.0, per)
		rem -= per
	if rem < 0.0:
		rem = 0.0


func _credit_kill(victim: Dictionary, killer_owner: int) -> void:
	# Kill credit is bookkept in apply_damage when the fatal hit lands.
	pass


func _splash_damage(center: Vector3, radius: float, damage: float, wclass: String, owner: int, exclude: Variant = null) -> void:
	for u in units.values():
		if u == exclude or u["owner"] == owner:
			continue
		var d := _dist2(center, u["pos"])
		if d <= radius:
			var falloff := 1.0 - clampf(d / maxf(radius, 0.01), 0.0, 1.0) * 0.6
			apply_damage(u, damage * falloff, wclass, owner)
	for b in buildings.values():
		if b == exclude or b["owner"] == owner:
			continue
		var d2 := _dist2(center, b["pos"])
		if d2 <= radius + float(b["radius"]):
			var falloff2 := 1.0 - clampf(d2 / maxf(radius + b["radius"], 0.01), 0.0, 1.0) * 0.6
			apply_damage(b, damage * falloff2, wclass, owner)


func _update_projectiles(dt: float) -> void:
	var dtc := minf(dt, 0.12)
	var keep: Array = []
	for pr in projectiles:
		var target = _lookup_target(int(pr["target_handle"]), String(pr["target_kind"]))
		var aim: Vector3 = pr["target_pos"]
		if target != null:
			aim = target["pos"]
			aim.y += 0.6
			pr["target_pos"] = aim
		var ppos: Vector3 = pr["pos"]
		var to: Vector3 = aim - ppos
		var d: float = to.length()
		var step := float(pr["speed"]) * dtc
		pr["life"] = float(pr["life"]) - dt
		if d <= step or float(pr["life"]) <= 0.0:
			# Impact.
			if target != null:
				apply_damage(target, float(pr["damage"]), String(pr["class"]), int(pr["owner"]))
			if float(pr["splash"]) > 0.0:
				_splash_damage(aim, float(pr["splash"]), float(pr["damage"]) * 0.6, String(pr["class"]), int(pr["owner"]))
			_push_event({"type": "impact", "pos": aim, "class": pr["class"], "fx": pr["fx"]})
			continue
		pr["pos"] = pr["pos"] + to / d * step
		if float(pr["life"]) > 0.0:
			keep.append(pr)
	projectiles = keep


func _destroy_building_effects(b: Dictionary) -> void:
	_push_event({"type": "explosion_big", "pos": b["pos"], "owner": b["owner"], "id": b["id"]})


# ===========================================================================
# POWER / ECONOMY
# ===========================================================================
func _apply_power(owner: int, b: Dictionary) -> void:
	_recompute_power()


func _remove_building_from_power(b: Dictionary) -> void:
	# Power is recomputed from scratch each tick; nothing to do here.
	pass


func _recompute_power() -> void:
	for p in players:
		p["power_supply"] = 5
		p["power_demand"] = 2
	for b in buildings.values():
		if not b["complete"]:
			continue
		var owner := int(b["owner"])
		var power := int(b["power"])
		if power > 0:
			players[owner]["power_supply"] = int(players[owner]["power_supply"]) + power
		else:
			players[owner]["power_demand"] = int(players[owner]["power_demand"]) - power
	for p in players:
		var supply := int(p["power_supply"])
		var demand := int(p["power_demand"])
		var ratio := 1.0
		if demand > 0:
			ratio = clampf(float(supply) / float(demand), 0.0, 1.0)
		p["power_ratio"] = ratio
		p["low_power"] = ratio < 0.75


func _update_income_estimate(p: Dictionary) -> void:
	# Used by the UI to display income per minute from deliveries.
	p["income_timer"] = float(p["income_timer"]) + 1.0
	if float(p["income_timer"]) >= 5.0:
		var rate := float(p["income_accum"]) * 12.0
		p["income_rate"] = lerpf(float(p["income_rate"]), rate, 0.4)
		p["income_accum"] = 0.0
		p["income_timer"] = 0.0


# ===========================================================================
# FOG OF WAR
# ===========================================================================
func fog_refresh(player_index: int) -> void:
	var vis: PackedByteArray = fog_visible[player_index]
	var seen: PackedByteArray = fog_seen[player_index]
	for i in vis.size():
		if vis[i] == FOG_VISIBLE:
			vis[i] = FOG_SEEN
	for u in units.values():
		if u["owner"] != player_index:
			continue
		_stamp_circle(player_index, u["pos"], u["sight"])
	for b in buildings.values():
		if b["owner"] != player_index:
			continue
		_stamp_circle(player_index, b["pos"], float(b.get("sight", 18.0)))
	fog_visible[player_index] = vis
	fog_seen[player_index] = seen


func _stamp_circle(player_index: int, pos: Vector3, radius_m: float) -> void:
	var vis: PackedByteArray = fog_visible[player_index]
	var seen: PackedByteArray = fog_seen[player_index]
	var r := radius_m / (NavGrid.CELL * FOG_STEP)
	var cx := int(pos.x / (NavGrid.CELL * FOG_STEP))
	var cz := int(pos.z / (NavGrid.CELL * FOG_STEP))
	var ri := int(ceil(r))
	for dz in range(-ri, ri + 1):
		for dx in range(-ri, ri + 1):
			if float(dx * dx + dz * dz) > r * r + 0.0001:
				continue
			var x := cx + dx
			var z := cz + dz
			if x < 0 or z < 0 or x >= fog_grid or z >= fog_grid:
				continue
			var i := z * fog_grid + x
			vis[i] = FOG_VISIBLE
			seen[i] = FOG_VISIBLE
	fog_visible[player_index] = vis
	fog_seen[player_index] = seen


func fog_state(player_index: int, pos: Vector3) -> int:
	var x := int(pos.x / (NavGrid.CELL * FOG_STEP))
	var z := int(pos.z / (NavGrid.CELL * FOG_STEP))
	if x < 0 or z < 0 or x >= fog_grid or z >= fog_grid:
		return FOG_HIDDEN
	return fog_visible[player_index][z * fog_grid + x]


func is_visible_to(player_index: int, pos: Vector3) -> bool:
	return fog_state(player_index, pos) == FOG_VISIBLE


func get_fog_visible(player_index: int) -> PackedByteArray:
	return fog_visible[player_index]


func get_fog_seen(player_index: int) -> PackedByteArray:
	return fog_seen[player_index]


# ===========================================================================
# MATCH STATE
# ===========================================================================
func _defeat_player(index: int) -> void:
	if not players[index]["alive"]:
		return
	players[index]["alive"] = false
	players[index]["defeated"] = true
	_push_event({"type": "player_defeated", "player": index})
	# Destroy remaining structures slowly (Generals-style liquidation).
	var enemies := _enemy_players(index)
	for p in enemies:
		pass


func _enemy_players(owner: int) -> Array:
	var out := []
	for p in players:
		if int(p["index"]) != owner:
			out.append(int(p["index"]))
	return out


func _check_victory() -> void:
	if state != MatchState.PLAYING:
		return
	var humans_alive := 0
	var total_alive := 0
	var last_alive := -1
	for p in players:
		if p["alive"]:
			total_alive += 1
			last_alive = int(p["index"])
			if p["human"]:
				humans_alive += 1
	if humans_alive == 0:
		state = MatchState.LOST
		winner = -1
		_push_event({"type": "match_over", "victory": false})
	elif total_alive <= 1:
		state = MatchState.WON
		winner = last_alive
		_push_event({"type": "match_over", "victory": true})


# ===========================================================================
# FACTION HELPERS FOR UI / AI
# ===========================================================================
func buildable_list(owner: int) -> Array:
	var faction: String = String(players[owner]["faction"])
	var out := []
	for bid in GameData.BUILDINGS:
		var def: Dictionary = GameData.BUILDINGS[bid]
		if String(def.get("faction", "")) != faction:
			continue
		if bid == _command_center_id(faction):
			continue
		var entry := {
			"id": bid,
			"name": def.get("name", bid),
			"cost": int(def.get("cost", 0)),
			"icon": def.get("icon", "power"),
			"footprint": def.get("footprint", [2, 2]),
			"desc": def.get("desc", ""),
			"unlocked": can_produce_building(owner, bid),
			"requires": def.get("requires", ""),
		}
		out.append(entry)
	return out


# ===========================================================================
# AI
# ===========================================================================
func _update_ai(dt: float) -> void:
	for c in ai_controllers:
		var idx := int(c["player"])
		if not players[idx]["alive"]:
			continue
		c["think_timer"] = float(c["think_timer"]) - dt * float(GameData.DIFFICULTY[difficulty]["income"]) 
		if float(c["think_timer"]) > 0.0:
			continue
		c["think_timer"] = 1.6 + rng.next_float() * 0.9
		_ai_think(idx)


func _ai_think(idx: int) -> void:
	var p: Dictionary = players[idx]
	var faction: String = p["faction"]
	var diff: Dictionary = GameData.DIFFICULTY[difficulty]
	var my_units: Array = []
	var builders: Array = []
	var harvesters: Array = []
	var army: Array = []
	for u in units.values():
		if u["owner"] != idx:
			continue
		my_units.append(u)
		if u["builder"]:
			builders.append(u)
		elif u["harvest_capacity"] > 0:
			harvesters.append(u)
		else:
			army.append(u)
	var my_buildings: Array = []
	for b in buildings.values():
		if b["owner"] == idx:
			my_buildings.append(b)
	if builders.is_empty():
		# Rebuild a builder from the command center if we lost them.
		var cc = buildings.get(p["command_center"], null)
		if cc != null and cc["complete"]:
			queue_unit(cc["handle"], GameData.FACTIONS[faction]["builder"])
		return
	# 1. Economy: keep the harvester count up.
	var wanted_harvesters := int(diff.get("max_harvesters", 3))
	if harvesters.size() < wanted_harvesters:
		var dock = _nearest_dock(idx, _base_center(idx))
		if dock != null:
			for b in my_buildings:
				if b["handle"] == dock["handle"] and b["producing"].is_empty():
					var harv_id: String = GameData.FACTIONS[faction]["harvester"]
					queue_unit(b["handle"], harv_id)
					break
	for h in harvesters:
		if h["order"] != ORD_HARVEST and h["order"] != ORD_BUILD:
			issue_harvest([h["handle"]], Vector2i(-1, -1), 0)
	# 2. Construction: follow a priority list of building ids.
	var want := _ai_wanted_building(idx)
	if not want.is_empty() and builders.size() > 0:
		if p["credits"] >= float(GameData.BUILDINGS[want]["cost"]) * 1.05:
			var cell := _ai_find_build_cell(idx, want)
			if cell.x >= 0:
				place_building(idx, builders[0]["handle"], want, cell)
	# 3. Production: queue units in every idle production building.
	for b in my_buildings:
		if not b["complete"] or b["producing"].size() >= 1:
			continue
		var options := get_production_options(idx, b["handle"])
		if options.is_empty():
			continue
		var choice := _ai_pick_unit(options, faction, army)
		if not choice.is_empty() and p["credits"] >= float(choice["cost"]) * 1.1:
			queue_unit(b["handle"], choice["id"])
	# 4. Military: attack when the army is big enough.
	if float(time) >= float(p["ai_attack_time"]) and army.size() >= _ai_min_army(faction):
		_ai_launch_attack(idx, army)
		p["ai_attack_time"] = float(time) + float(p["ai_attack_interval"]) * rng.rand_float(0.8, 1.25)
		p["attack_wave"] = int(p["attack_wave"]) + 1
	# 5. Defence: react to attacks on the base.
	if float(p["alert_time"]) > 0.0 and float(time) - float(p["alert_time"]) < 10.0:
		var threat: Vector3 = nav.cell_to_world(p["alert_cell"])
		var defenders := 0
		for u in army:
			var d := _dist2(u["pos"], threat)
			if d < 40.0:
				defenders += 1
		if defenders < 4:
			var close_army: Array = []
			for u in army:
				if _dist2(u["pos"], threat) < 70.0:
					close_army.append(u["handle"])
			if not close_army.is_empty():
				issue_move(close_army, threat, true)
	# 6. Repair damaged buildings with a spare builder.
	for b in my_buildings:
		if b["complete"] and float(b["hp"]) < float(b["max_hp"]) * 0.6:
			var idle = _idle_builder(builders)
			if idle != null:
				issue_repair([idle["handle"]], b["handle"])
				break


func _ai_pick_unit(options: Array, faction: String, army: Array) -> Dictionary:
	if options.is_empty():
		return {}
	# Composition: roughly 40% infantry, 55% vehicles, 5% misc, with variety.
	var infantry := []
	var vehicles := []
	var air := []
	var harvesters := []
	for o in options:
		var kind := String(o["def"].get("kind", "infantry"))
		if int(o["def"].get("harvest", 0)) > 0:
			harvesters.append(o)
		elif kind == "air":
			air.append(o)
		elif kind == "vehicle":
			vehicles.append(o)
		else:
			infantry.append(o)
	var want_air := rng.chance(0.12)
	if want_air and not air.is_empty():
		return rng.pick(air)
	if not vehicles.is_empty() and (rng.chance(0.55) or infantry.is_empty()):
		return rng.pick(vehicles)
	if not infantry.is_empty():
		return rng.pick(infantry)
	return rng.pick(options)


func _ai_min_army(faction: String) -> int:
	match difficulty:
		"easy":
			return 6
		"hard":
			return 4
		"brutal":
			return 3
	return 5


func _ai_wanted_building(idx: int) -> String:
	var p: Dictionary = players[idx]
	var faction: String = p["faction"]
	var cc := _command_center_id(faction)
	var has := func(bid: String) -> bool: return _has_completed_building(idx, bid)
	var pending := false
	for b in buildings.values():
		if b["owner"] == idx and not b["complete"]:
			pending = true
	var chain := []
	var ids := {}
	for bid in GameData.BUILDINGS:
		if String(GameData.BUILDINGS[bid].get("faction", "")) != faction:
			continue
		var def: Dictionary = GameData.BUILDINGS[bid]
		if int(def.get("cost", 0)) <= 0:
			continue
		ids[bid] = def
	# Build order per faction (roughly: power -> supply -> barracks -> factory
	# -> defence -> airfield/tech -> more economy).
	match faction:
		"usa":
			chain = ["power_plant", "supply_center", "barracks", "power_plant", "war_factory", "guard_tower_usa", "supply_center", "war_factory", "strategy_center", "patriot", "airfield"]
		"china":
			chain = ["power_plant_china", "supply_center_china", "barracks_china", "power_plant_china", "war_factory_china", "gattling_cannon", "supply_center_china", "war_factory_china", "propaganda_center", "bunker", "airfield_china"]
		"gla":
			chain = ["power_plant_gla", "supply_center_gla", "barracks_gla", "power_plant_gla", "war_factory_gla", "gla_turret", "supply_center_gla", "war_factory_gla", "tunnel_network", "stinger_site", "war_factory_gla"]
	if pending:
		# Allow a second builder to work on something else only once the base
		# is established; otherwise avoid double-committing money.
		var in_progress := 0
		for b in buildings.values():
			if b["owner"] == idx and not b["complete"]:
				in_progress += 1
		if in_progress >= 2:
			return ""
	for bid in chain:
		if not ids.has(bid):
			continue
		if _has_completed_building(idx, bid):
			continue
		if can_produce_building(idx, bid):
			return bid
	return ""


func _idle_builder(builders: Array):
	for b in builders:
		if b["order"] == ORD_IDLE or b["order"] == ORD_MOVE:
			return b
	return null


func _ai_find_build_cell(idx: int, bid: String) -> Vector2i:
	var base := _base_center(idx)
	var def: Dictionary = GameData.BUILDINGS[bid]
	var fp: Array = def.get("footprint", [2, 2])
	var fpv := Vector2i(int(fp[0]), int(fp[1]))
	var base_cell := nav.world_to_cell(base)
	var best := Vector2i(-1, -1)
	var best_score := -1e9
	var rng_tries := 120
	for i in rng_tries:
		var radius := rng.rand_int(3, 12)
		var angle := rng.next_float() * TAU
		var c := base_cell + Vector2i(int(cos(angle) * float(radius)), int(sin(angle) * float(radius)))
		var check := can_place_building(idx, bid, c)
		if not check["ok"]:
			continue
		var score := 0.0
		# Prefer placing toward the middle of the map for war factories and
		# defences, and near the CC for economy.
		var mid := Vector2i(nav.size / 2, nav.size / 2)
		match bid:
			"barracks", "war_factory", "airfield", "strategy_center", "propaganda_center", "tunnel_network", "barracks_china", "war_factory_china", "airfield_china", "war_factory_gla", "barracks_gla":
				score = -float((c - mid).length_squared()) * 0.01
			_:
				score = -float((c - base_cell).length_squared()) * 0.05
		if score > best_score:
			best_score = score
			best = c
		if i > 30 and best.x >= 0:
			break
	return best


func _ai_launch_attack(idx: int, army: Array) -> void:
	if army.is_empty():
		return
	var target_pos := _ai_pick_target(idx)
	var handles: Array = []
	for u in army:
		handles.append(u["handle"])
	issue_move(handles, target_pos, true)
	_push_event({"type": "ai_attack", "player": idx, "count": handles.size(), "target": target_pos})


func _ai_pick_target(idx: int) -> Vector3:
	# Prefer the closest enemy command center, otherwise any structure.
	var best: Vector3 = Vector3.ZERO
	var best_d := 1e20
	var base := _base_center(idx)
	for p in players:
		if int(p["index"]) == idx or not p["alive"]:
			continue
		var cc = buildings.get(p["command_center"], null)
		var pos: Vector3 = cc["pos"] if cc != null else nav.cell_to_world(p["start_cell"])
		var d := _dist2(base, pos)
		if d < best_d:
			best_d = d
			best = pos
	return best


func _base_center(idx: int) -> Vector3:
	var cc = buildings.get(players[idx]["command_center"], null)
	if cc != null:
		return cc["pos"]
	return nav.cell_to_world(players[idx]["start_cell"])


# ===========================================================================
# HELPERS
# ===========================================================================
func _dist2(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _dist3(a: Vector3, b: Vector3) -> float:
	return a.distance_to(b)


func _yaw_from_dir(dir: Vector3) -> float:
	return atan2(dir.x, dir.z)


func _yaw_toward(a: Vector3, b: Vector3) -> float:
	return atan2(b.x - a.x, b.z - a.z)


func _angle_diff(a: float, b: float) -> float:
	var d := fmod(b - a + PI, TAU)
	if d < 0.0:
		d += TAU
	return d - PI


func _rotate_toward(current: float, target: float, max_step: float) -> float:
	var diff := _angle_diff(current, target)
	if absf(diff) <= max_step:
		return target
	return current + signf(diff) * max_step


func _push_event(e: Dictionary) -> void:
	events.append(e)


## Formation presets (C&C-style): a tight blob, a wide line and a hollow box.
var current_formation: String = "wedge"


func set_formation(name: String) -> void:
	if name in ["wedge", "line", "box"]:
		current_formation = name


## Place each formation slot on its own walkable cell: `nearest_walkable` snaps
## nearby points onto the same cell, which collapses a formation into a pile.
func _unique_slot(target: Vector3, used: Dictionary) -> Vector3:
	var cell := nav.world_to_cell(target)
	if nav.is_walkable(cell) and not used.has(cell):
		used[cell] = true
		return nav.cell_to_world(cell)
	for ring in range(1, 5):
		for dz in range(-ring, ring + 1):
			for dx in range(-ring, ring + 1):
				if absi(dx) != ring and absi(dz) != ring:
					continue
				var c := Vector2i(cell.x + dx, cell.y + dz)
				if nav.is_walkable(c) and not used.has(c):
					used[c] = true
					return nav.cell_to_world(c)
	# Fully boxed in: fall back to the raw point so the order still completes.
	return target


func _formation_slots(dest: Vector3, count: int, formation: String = "wedge") -> Array[Vector3]:
	var out: Array[Vector3] = []
	if count <= 1:
		out.append(dest)
		return out
	var used := {}
	if formation == "line":
		# Wide firing line facing the destination, so units do not block each
		# other's line of fire.
		var spacing_line := 2.9
		var half := float(count - 1) * 0.5
		for i in count:
			var p := Vector3(dest.x + (float(i) - half) * spacing_line, 0.0, dest.z)
			out.append(_unique_slot(p, used))
		return out
	if formation == "box":
		# Hollow rectangle, corners filled first.
		var cols := int(ceil(sqrt(float(count))))
		var rows := int(ceil(float(count) / float(cols)))
		var spacing_box := 3.4
		var ox := dest.x - float(cols - 1) * spacing_box * 0.5
		var oz := dest.z - float(rows - 1) * spacing_box * 0.5
		for r in rows:
			for c in cols:
				if out.size() >= count:
					break
				var p := Vector3(ox + float(c) * spacing_box, 0.0, oz + float(r) * spacing_box)
				out.append(_unique_slot(p, used))
		return out
	var spacing := 2.6
	var rings := 1
	while rings * rings < count:
		rings += 1
	out.append(_unique_slot(dest, used))
	var placed := 1
	var ring := 1
	while placed < count:
		var per_ring := ring * 6
		for i in per_ring:
			if placed >= count:
				break
			var angle := TAU * float(i) / float(per_ring) + float(ring) * 0.4
			var r := float(ring) * spacing
			var p := Vector3(dest.x + cos(angle) * r, 0.0, dest.z + sin(angle) * r)
			out.append(_unique_slot(p, used))
			placed += 1
		ring += 1
	return out


func player_unit_count(owner: int) -> int:
	return _count_units(owner)


## How many more units this player may queue right now (C&C-style unit cap:
## the cap counts live units plus everything already in production queues).
func available_unit_room(owner: int) -> int:
	return unit_limit - _count_units(owner) - _queued_units(owner)


func player_buildings(owner: int) -> Array:
	var out := []
	for b in buildings.values():
		if b["owner"] == owner:
			out.append(b)
	return out


func player_units(owner: int) -> Array:
	var out := []
	for u in units.values():
		if u["owner"] == owner:
			out.append(u)
	return out


func visible_enemy_at(player_index: int, handle: int, kind: String) -> bool:
	var obj = _lookup_target(handle, kind)
	if obj == null:
		return false
	return is_visible_to(player_index, obj["pos"])


func selection_info(handles: Array) -> Dictionary:
	# Aggregated info for the command panel.
	var info := {"count": 0, "hp": 0.0, "max_hp": 0.0, "names": {}, "kinds": {}, "units": [], "single": null}
	for h in handles:
		var u = units.get(h, null)
		if u == null:
			continue
		info["count"] = int(info["count"]) + 1
		info["hp"] = float(info["hp"]) + float(u["hp"])
		info["max_hp"] = float(info["max_hp"]) + float(u["max_hp"])
		info["units"].append(u)
		var nm := String(u["name"])
		info["names"][nm] = int(info["names"].get(nm, 0)) + 1
		info["kinds"][String(u["kind"])] = true
		if info["single"] == null:
			info["single"] = u
	return info
