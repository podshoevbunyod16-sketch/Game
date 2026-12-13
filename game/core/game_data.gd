extends RefCounted
## Static design data for the whole game. Pure dictionaries, no scene
## dependencies, so the headless tests and the AI can read it cheaply.
##
## Armour model (arcade but readable, Generals-like):
##   small_arms  strong vs infantry, weak vs armour/buildings
##   cannon      good vs vehicles, decent vs buildings, poor vs infantry
##   rocket      anti-vehicle / anti-building burst, cannot hit aircraft
##   aa          anti-aircraft only (air targets only)
##   explosive   splash damage, works on everything
##   flame       short-range splash, burns infantry
##   sniper      precise, long range, devastating vs infantry
##   laser       anti-everything beam (USA advanced)
##   artillery   very long range splash, poor vs air

const ARMOR_TYPES := ["infantry", "vehicle", "building", "air"]

# Damage multiplier: weapon class -> armour type.
const DAMAGE_TABLE := {
	"small_arms": {"infantry": 1.0, "vehicle": 0.25, "building": 0.12, "air": 0.0},
	"cannon": {"infantry": 0.55, "vehicle": 1.0, "building": 0.9, "air": 0.0},
	"rocket": {"infantry": 0.35, "vehicle": 1.35, "building": 1.05, "air": 0.0},
	"aa": {"infantry": 0.0, "vehicle": 0.0, "building": 0.0, "air": 1.6},
	"explosive": {"infantry": 0.8, "vehicle": 0.9, "building": 1.0, "air": 0.9},
	"flame": {"infantry": 1.45, "vehicle": 0.35, "building": 0.6, "air": 0.0},
	"sniper": {"infantry": 1.7, "vehicle": 0.1, "building": 0.05, "air": 0.0},
	"laser": {"infantry": 1.0, "vehicle": 1.0, "building": 1.0, "air": 1.0},
	"artillery": {"infantry": 0.85, "vehicle": 0.8, "building": 1.15, "air": 0.0},
}

# Weapon class -> tracer/projectile flavour used by the view layer.
const WEAPON_FX := {
	"small_arms": "tracer",
	"cannon": "shell",
	"rocket": "rocket",
	"aa": "missile",
	"explosive": "shell",
	"flame": "flame",
	"sniper": "tracer",
	"laser": "laser",
	"artillery": "shell",
}

const PLAYER_COLORS := [
	Color("3fc8ff"), # USA blue
	Color("ffd166"), # China gold
	Color("ff7a3d"), # GLA orange
	Color("9d7bff"), # allied AI violet
	Color("77dca8"), # allied AI green
	Color("ff5d6c"), # enemy red
	Color("c8b25a"),
	Color("7d8fa8"),
]

# ---------------------------------------------------------------------------
# FACTIONS
# ---------------------------------------------------------------------------
# modifiers are multiplicative on the base stats; eco describes the starting
# economy package.  All three factions must feel clearly different.
const FACTIONS := {
	"usa": {
		"name": "United States of America",
		"short": "USA",
		"blurb": "Precision weapons, advanced technology and strong air power. Expensive, self-sufficient vehicles.",
		"doctrine": "TECH",
		"builder": "dozer",
		"harvester": "supply_truck",
		"primary_color": Color("3fc8ff"),
		"accent_color": Color("e8f7ff"),
		"start_credits": 6400,
		"power_bonus": 1.0,
		"build_speed": 1.0,
		"harvest_rate": 1.0,
		"supply_radius": 1.0,
		"unit_hp": 1.0,
		"unit_damage": 1.03,
		"unit_cost": 1.12,
		"unit_build": 1.0,
		"grid_color": Color("59e8ff"),
		"free_units": ["humvee_usa", "rifleman_usa", "rifleman_usa"],
		"free_builders": 1,
	},
	"china": {
		"name": "People's Republic of China",
		"short": "China",
		"blurb": "Heavy armour, mass production and layered defences. Tough, affordable, relentless.",
		"doctrine": "ARMOR",
		"builder": "dozer",
		"harvester": "supply_truck",
		"primary_color": Color("ffd166"),
		"accent_color": Color("fff4d6"),
		"start_credits": 6200,
		"power_bonus": 1.1,
		"build_speed": 1.1,
		"harvest_rate": 1.06,
		"supply_radius": 1.0,
		"unit_hp": 1.12,
		"unit_damage": 0.96,
		"unit_cost": 0.93,
		"unit_build": 0.92,
		"grid_color": Color("ffd166"),
		"free_units": ["dragon_china", "dragon_china", "dragon_china"],
		"free_builders": 1,
	},
	"gla": {
		"name": "Global Liberation Army",
		"short": "GLA",
		"blurb": "Cheap, fast, expendable troops. Tunnels, ambushes and improvised weapons. Strike first, strike hard.",
		"doctrine": "GUERRILLA",
		"builder": "worker",
		"harvester": "worker_truck",
		"primary_color": Color("ff7a3d"),
		"accent_color": Color("ffe0c4"),
		"start_credits": 6600,
		"power_bonus": 0.85,
		"build_speed": 1.25,
		"harvest_rate": 0.92,
		"supply_radius": 1.0,
		"unit_hp": 0.90,
		"unit_damage": 1.05,
		"unit_cost": 0.82,
		"unit_build": 0.85,
		"grid_color": Color("ff9a5c"),
		"free_units": ["rebel_gla", "rebel_gla", "technical_gla"],
		"free_builders": 1,
	},
}

# ---------------------------------------------------------------------------
# UNITS
# ---------------------------------------------------------------------------
# fields: faction, name, kind(infantry/vehicle/air), cost, build seconds,
# hp, armor, speed (m/s), radius, sight, weapon (dict or null),
# requires (building id or ""), icon glyph shaped by the UI,
# air: bool, harvest: capacity (0 = not a harvester), builder: bool,
# tractor: can crush infantry, squad: display count for infantry.
const UNITS := {
	# --- builders ---------------------------------------------------------
	"dozer": {
		"faction": "usa", "name": "Construction Dozer", "kind": "vehicle", "cost": 500, "build": 0.0,
		"hp": 320, "armor": "vehicle", "speed": 4.2, "radius": 1.15, "sight": 14,
		"weapon": null, "requires": "", "builder": true, "icon": "dozer",
		"desc": "Builds every structure. Select it, pick a building, place it.",
	},
	"worker": {
		"faction": "gla", "name": "Worker", "kind": "infantry", "cost": 300, "build": 0.0,
		"hp": 120, "armor": "infantry", "speed": 4.6, "radius": 0.55, "sight": 14,
		"weapon": null, "requires": "", "builder": true, "icon": "worker", "squad": 3,
		"desc": "GLA builder and tunnel digger.",
	},
	# --- USA --------------------------------------------------------------
	"rifleman_usa": {
		"faction": "usa", "name": "Ranger", "kind": "infantry", "cost": 240, "build": 4.0,
		"hp": 165, "armor": "infantry", "speed": 4.0, "radius": 0.55, "sight": 18, "squad": 3,
		"weapon": {"class": "small_arms", "damage": 9, "range": 16.0, "cooldown": 0.55, "turret": 12, "accuracy": 0.90},
		"requires": "barracks", "icon": "infantry",
		"desc": "Cheap, reliable infantry. Good against soldiers, poor against armour.",
	},
	"missile_usa": {
		"faction": "usa", "name": "Missile Defender", "kind": "infantry", "cost": 320, "build": 5.0,
		"hp": 150, "armor": "infantry", "speed": 3.7, "radius": 0.55, "sight": 19, "squad": 3,
		"weapon": {"class": "rocket", "damage": 34, "range": 19.5, "cooldown": 2.1, "turret": 12, "projectile_speed": 26.0},
		"requires": "barracks", "icon": "missile",
		"desc": "Anti-vehicle infantry. Ridiculously good against tanks, weak against soldiers.",
	},
	"humvee_usa": {
		"faction": "usa", "name": "Humvee", "kind": "vehicle", "cost": 620, "build": 7.0,
		"hp": 340, "armor": "vehicle", "speed": 7.6, "radius": 1.2, "sight": 21, "tractor": true,
		"weapon": {"class": "small_arms", "damage": 7, "range": 15.0, "cooldown": 0.18, "turret": 180},
		"requires": "war_factory", "icon": "humvee",
		"desc": "Fast scout with a heavy machine gun. Crushes infantry.",
	},
	"crusader_usa": {
		"faction": "usa", "name": "Crusader Tank", "kind": "vehicle", "cost": 900, "build": 11.0,
		"hp": 700, "armor": "vehicle", "speed": 4.4, "radius": 1.6, "sight": 20, "tractor": true,
		"weapon": {"class": "cannon", "damage": 62, "range": 18.0, "cooldown": 1.8, "turret": 22, "splash": 1.4},
		"requires": "war_factory", "icon": "tank",
		"desc": "Main battle tank. Reliable gun, capable armour.",
	},
	"humvee_mg_usa": {
		"faction": "usa", "name": "Avenger AA", "kind": "vehicle", "cost": 760, "build": 9.0,
		"hp": 380, "armor": "vehicle", "speed": 6.4, "radius": 1.3, "sight": 24,
		"weapon": {"class": "aa", "damage": 30, "range": 22.0, "cooldown": 0.9, "turret": 360, "projectile_speed": 46.0},
		"requires": "war_factory", "icon": "aa",
		"desc": "Mobile surface-to-air platform. Air targets only.",
	},
	"comanche_usa": {
		"faction": "usa", "name": "Comanche", "kind": "air", "cost": 1200, "build": 14.0,
		"hp": 420, "armor": "air", "speed": 10.0, "radius": 1.5, "sight": 24, "air": true, "altitude": 6.0,
		"weapon": {"class": "rocket", "damage": 40, "range": 16.0, "cooldown": 1.4, "turret": 180, "projectile_speed": 30.0},
		"requires": "airfield", "icon": "heli",
		"desc": "Attack helicopter. Hunts vehicles, fears missile troopers.",
	},
	"aurora_usa": {
		"faction": "usa", "name": "Aurora Bomber", "kind": "air", "cost": 1900, "build": 20.0,
		"hp": 300, "armor": "air", "speed": 13.0, "radius": 1.6, "sight": 26, "air": true, "altitude": 9.0,
		"weapon": {"class": "explosive", "damage": 170, "range": 20.0, "cooldown": 5.0, "turret": 160, "splash": 3.4, "projectile_speed": 40.0},
		"requires": "airfield", "icon": "jet",
		"desc": "Supersonic strike aircraft. Devastating splash damage.",
	},
	"supply_truck": {
		"faction": "usa", "name": "Supply Truck", "kind": "vehicle", "cost": 600, "build": 8.0,
		"hp": 380, "armor": "vehicle", "speed": 6.8, "radius": 1.3, "sight": 15,
		"weapon": null, "requires": "supply_center", "harvest": 600, "icon": "harvester",
		"desc": "Hauls supplies from resources to the supply center.",
	},
	# --- CHINA ------------------------------------------------------------
	"dragon_china": {
		"faction": "china", "name": "Red Guard", "kind": "infantry", "cost": 200, "build": 3.4,
		"hp": 175, "armor": "infantry", "speed": 4.0, "radius": 0.55, "sight": 17, "squad": 4,
		"weapon": {"class": "small_arms", "damage": 8, "range": 15.0, "cooldown": 0.5, "turret": 12},
		"requires": "barracks", "icon": "infantry",
		"desc": "Massed infantry. Cheap, stubborn and everywhere.",
	},
	"tank_hunter_china": {
		"faction": "china", "name": "Tank Hunter", "kind": "infantry", "cost": 300, "build": 5.0,
		"hp": 165, "armor": "infantry", "speed": 3.8, "radius": 0.55, "sight": 18, "squad": 3,
		"weapon": {"class": "rocket", "damage": 30, "range": 17.5, "cooldown": 2.3, "turret": 12, "projectile_speed": 24.0},
		"requires": "barracks", "icon": "missile",
		"desc": "Close-range anti-armour infantry.",
	},
	"gatling_china": {
		"faction": "china", "name": "Gatling Tank", "kind": "vehicle", "cost": 600, "build": 7.0,
		"hp": 380, "armor": "vehicle", "speed": 6.2, "radius": 1.25, "sight": 19,
		"weapon": {"class": "small_arms", "damage": 5, "range": 16.0, "cooldown": 0.11, "turret": 180},
		"requires": "war_factory", "icon": "aa",
		"desc": "Spinning gatling. Shreds infantry and light vehicles.",
	},
	"battlemaster_china": {
		"faction": "china", "name": "Battlemaster Tank", "kind": "vehicle", "cost": 800, "build": 10.0,
		"hp": 780, "armor": "vehicle", "speed": 4.1, "radius": 1.65, "sight": 19, "tractor": true,
		"weapon": {"class": "cannon", "damage": 55, "range": 17.0, "cooldown": 1.9, "turret": 22, "splash": 1.3},
		"requires": "war_factory", "icon": "tank",
		"desc": "China's workhorse tank. Heavily armoured, cheap to replace.",
	},
	"overlord_china": {
		"faction": "china", "name": "Overlord Tank", "kind": "vehicle", "cost": 1600, "build": 18.0,
		"hp": 1500, "armor": "vehicle", "speed": 3.0, "radius": 2.2, "sight": 20, "tractor": true,
		"weapon": {"class": "cannon", "damage": 105, "range": 19.0, "cooldown": 2.4, "turret": 18, "splash": 2.0},
		"requires": "propaganda_center", "icon": "tank",
		"desc": "Super-heavy tank. Slow, enormous and very hard to kill.",
	},
	"dragon_tank_china": {
		"faction": "china", "name": "Dragon Tank", "kind": "vehicle", "cost": 720, "build": 9.0,
		"hp": 520, "armor": "vehicle", "speed": 5.2, "radius": 1.5, "sight": 18,
		"weapon": {"class": "flame", "damage": 26, "range": 8.5, "cooldown": 0.4, "turret": 60, "splash": 2.2},
		"requires": "war_factory", "icon": "flame",
		"desc": "Flamethrower tank. Incinerates infantry and garrisons.",
	},
	"supply_truck_china": {
		"faction": "china", "name": "Supply Truck", "kind": "vehicle", "cost": 560, "build": 7.5,
		"hp": 390, "armor": "vehicle", "speed": 6.8, "radius": 1.3, "sight": 15,
		"weapon": null, "requires": "supply_center", "harvest": 560, "icon": "harvester",
		"desc": "Hauls supplies from resources to the supply center.",
	},
	"mig_china": {
		"faction": "china", "name": "MiG Fighter", "kind": "air", "cost": 1200, "build": 13.0,
		"hp": 320, "armor": "air", "speed": 12.0, "radius": 1.5, "sight": 24, "air": true, "altitude": 8.0,
		"weapon": {"class": "rocket", "damage": 55, "range": 17.0, "cooldown": 2.2, "turret": 160, "projectile_speed": 36.0},
		"requires": "airfield", "icon": "jet",
		"desc": "Fast strike fighter.",
	},
	# --- GLA --------------------------------------------------------------
	"rebel_gla": {
		"faction": "gla", "name": "Rebel", "kind": "infantry", "cost": 150, "build": 2.8,
		"hp": 130, "armor": "infantry", "speed": 4.6, "radius": 0.5, "sight": 16, "squad": 4,
		"weapon": {"class": "small_arms", "damage": 7, "range": 14.0, "cooldown": 0.55, "turret": 10},
		"requires": "barracks", "icon": "infantry",
		"desc": "Armed volunteers. Numerous, expendable, dangerous in a crowd.",
	},
	"rpg_gla": {
		"faction": "gla", "name": "RPG Trooper", "kind": "infantry", "cost": 250, "build": 4.5,
		"hp": 130, "armor": "infantry", "speed": 4.2, "radius": 0.5, "sight": 18, "squad": 3,
		"weapon": {"class": "rocket", "damage": 32, "range": 18.0, "cooldown": 2.4, "turret": 12, "projectile_speed": 22.0},
		"requires": "barracks", "icon": "missile",
		"desc": "Improvised anti-tank infantry.",
	},
	"technical_gla": {
		"faction": "gla", "name": "Technical", "kind": "vehicle", "cost": 420, "build": 5.0,
		"hp": 260, "armor": "vehicle", "speed": 9.4, "radius": 1.1, "sight": 20, "tractor": true,
		"weapon": {"class": "small_arms", "damage": 6, "range": 15.0, "cooldown": 0.16, "turret": 150},
		"requires": "war_factory", "icon": "humvee",
		"desc": "Pickup with a machine gun. Cheap, fast, fragile.",
	},
	"scorpion_gla": {
		"faction": "gla", "name": "Scorpion Tank", "kind": "vehicle", "cost": 600, "build": 8.0,
		"hp": 480, "armor": "vehicle", "speed": 5.0, "radius": 1.45, "sight": 19,
		"weapon": {"class": "cannon", "damage": 42, "range": 17.0, "cooldown": 1.7, "turret": 22, "splash": 1.2},
		"requires": "war_factory", "icon": "tank",
		"desc": "Light tank. Fast and cheap; swarm in numbers.",
	},
	"quad_gla": {
		"faction": "gla", "name": "Quad Cannon", "kind": "vehicle", "cost": 500, "build": 6.5,
		"hp": 320, "armor": "vehicle", "speed": 6.8, "radius": 1.2, "sight": 21,
		"weapon": {"class": "aa", "damage": 26, "range": 20.0, "cooldown": 0.5, "turret": 360, "projectile_speed": 45.0},
		"requires": "war_factory", "icon": "aa",
		"desc": "Four-barrel flak truck. Air defence.",
	},
	"marauder_gla": {
		"faction": "gla", "name": "Marauder Tank", "kind": "vehicle", "cost": 900, "build": 12.0,
		"hp": 700, "armor": "vehicle", "speed": 4.6, "radius": 1.6, "sight": 22, "tractor": true,
		"weapon": {"class": "rocket", "damage": 58, "range": 19.0, "cooldown": 2.6, "turret": 30, "splash": 1.1, "projectile_speed": 28.0},
		"requires": "war_factory", "icon": "tank",
		"desc": "Rocket-armed salvager. Built from scrap, hits like a truck.",
	},
	"scud_gla": {
		"faction": "gla", "name": "Scud Launcher", "kind": "vehicle", "cost": 1400, "build": 17.0,
		"hp": 340, "armor": "vehicle", "speed": 3.4, "radius": 1.8, "sight": 23,
		"weapon": {"class": "artillery", "damage": 150, "range": 34.0, "min_range": 10.0, "cooldown": 8.0, "turret": 26, "splash": 4.0, "projectile_speed": 18.0},
		"requires": "war_factory", "icon": "artillery",
		"desc": "Long-range ballistic missile. Outranges every defence.",
	},
	"worker_truck": {
		"faction": "gla", "name": "Supply Worker", "kind": "vehicle", "cost": 450, "build": 6.0,
		"hp": 300, "armor": "vehicle", "speed": 7.4, "radius": 1.2, "sight": 15,
		"weapon": null, "requires": "supply_center", "harvest": 520, "icon": "harvester",
		"desc": "Scavenges supplies for the GLA.",
	},
}

# ---------------------------------------------------------------------------
# BUILDINGS
# ---------------------------------------------------------------------------
# fields: faction, name, cost, build seconds, hp, footprint [w, d] in cells,
# power (+supply / -demand), produces (unit ids), unlocks (building ids),
# weapon (dict or null), radar: provides minimap, requires (building id),
# builder_only: must be placed by a builder, icon.
const BUILDINGS := {
	# --- USA --------------------------------------------------------------
	"command_center": {
		"faction": "usa", "name": "Command Center", "cost": 0, "build": 40.0,
		"hp": 3000, "footprint": [4, 4], "power": 0, "produces": ["dozer"],
		"unlocks": ["power_plant", "supply_center", "barracks", "war_factory"], "requires": "",
		"radar": false, "icon": "command", "desc": "Headquarters. Builds dozers. Losing it ends the game.",
	},
	"power_plant": {
		"faction": "usa", "name": "Cold Fusion Reactor", "cost": 600, "build": 12.0,
		"hp": 800, "footprint": [3, 3], "power": 12, "requires": "command_center", "icon": "power",
		"desc": "Provides power for base structures.",
	},
	"supply_center": {
		"faction": "usa", "name": "Supply Center", "cost": 800, "build": 16.0,
		"hp": 1200, "footprint": [3, 3], "power": -2, "produces": ["supply_truck"],
		"unlocks": ["supply_center", "barracks", "war_factory"], "requires": "command_center", "icon": "supply",
		"desc": "Accepts supplies. Builds supply trucks.",
	},
	"barracks": {
		"faction": "usa", "name": "Barracks", "cost": 700, "build": 15.0,
		"hp": 1000, "footprint": [3, 3], "power": -2, "produces": ["rifleman_usa", "missile_usa"],
		"unlocks": ["war_factory"], "requires": "command_center", "icon": "barracks",
		"desc": "Trains infantry.",
	},
	"war_factory": {
		"faction": "usa", "name": "War Factory", "cost": 1200, "build": 22.0,
		"hp": 1600, "footprint": [4, 3], "power": -4, "produces": ["humvee_usa", "crusader_usa", "humvee_mg_usa"],
		"unlocks": ["airfield", "strategy_center"], "requires": "barracks", "icon": "factory",
		"desc": "Builds vehicles.",
	},
	"airfield": {
		"faction": "usa", "name": "Airfield", "cost": 1500, "build": 26.0,
		"hp": 1400, "footprint": [4, 4], "power": -5, "produces": ["comanche_usa", "aurora_usa"],
		"unlocks": ["strategy_center"], "requires": "war_factory", "icon": "airfield", "radar": true,
		"desc": "Builds aircraft and provides radar.",
	},
	"strategy_center": {
		"faction": "usa", "name": "Strategy Center", "cost": 1600, "build": 24.0,
		"hp": 1300, "footprint": [3, 3], "power": -3, "requires": "war_factory", "icon": "radar", "radar": true,
		"unlocks": ["patriot"], "desc": "Advanced command post. Radar and unlocked defences.",
	},
	"patriot": {
		"faction": "usa", "name": "Patriot Battery", "cost": 900, "build": 16.0,
		"hp": 900, "footprint": [2, 2], "power": -3, "requires": "power_plant", "icon": "turret_aa",
		"weapon": {"class": "aa", "damage": 48, "range": 30.0, "cooldown": 1.6, "projectile_speed": 55.0, "turret": 360},
		"desc": "Automated SAM battery. Engages aircraft at long range.",
	},
	"guard_tower_usa": {
		"faction": "usa", "name": "Guard Tower", "cost": 600, "build": 12.0,
		"hp": 750, "footprint": [2, 2], "power": -2, "requires": "power_plant", "icon": "turret_mg",
		"weapon": {"class": "small_arms", "damage": 11, "range": 21.0, "cooldown": 0.22, "turret": 360},
		"desc": "Machine-gun tower. Prioritises infantry.",
	},
	# --- CHINA ------------------------------------------------------------
	"command_center_china": {
		"faction": "china", "name": "Command Center", "cost": 0, "build": 40.0,
		"hp": 3200, "footprint": [4, 4], "power": 0, "produces": ["dozer"],
		"unlocks": ["power_plant_china", "supply_center_china", "barracks_china", "war_factory_china"], "requires": "",
		"icon": "command", "desc": "Headquarters. Builds dozers. Losing it ends the game.",
	},
	"power_plant_china": {
		"faction": "china", "name": "Nuclear Reactor", "cost": 550, "build": 11.0,
		"hp": 850, "footprint": [3, 3], "power": 13, "requires": "command_center_china", "icon": "power",
		"desc": "Provides power for base structures.",
	},
	"supply_center_china": {
		"faction": "china", "name": "Supply Center", "cost": 750, "build": 15.0,
		"hp": 1250, "footprint": [3, 3], "power": -2, "produces": ["supply_truck_china"],
		"unlocks": ["barracks_china", "war_factory_china"], "requires": "command_center_china", "icon": "supply",
		"desc": "Accepts supplies. Builds supply trucks.",
	},
	"barracks_china": {
		"faction": "china", "name": "Barracks", "cost": 650, "build": 14.0,
		"hp": 1100, "footprint": [3, 3], "power": -2, "produces": ["dragon_china", "tank_hunter_china"],
		"requires": "command_center_china", "icon": "barracks",
		"desc": "Trains infantry.",
	},
	"war_factory_china": {
		"faction": "china", "name": "War Factory", "cost": 1100, "build": 20.0,
		"hp": 1800, "footprint": [4, 3], "power": -4, "produces": ["gatling_china", "battlemaster_china", "dragon_tank_china"],
		"unlocks": ["airfield_china", "propaganda_center"], "requires": "barracks_china", "icon": "factory",
		"desc": "Builds vehicles.",
	},
	"airfield_china": {
		"faction": "china", "name": "Airfield", "cost": 1400, "build": 24.0,
		"hp": 1450, "footprint": [4, 4], "power": -5, "produces": ["mig_china"],
		"requires": "war_factory_china", "icon": "airfield", "radar": true,
		"desc": "Builds aircraft and provides radar.",
	},
	"propaganda_center": {
		"faction": "china", "name": "Propaganda Center", "cost": 1500, "build": 22.0,
		"hp": 1400, "footprint": [3, 3], "power": -3, "requires": "war_factory_china", "icon": "radar", "radar": true,
		"unlocks": ["gattling_cannon", "bunker"], "desc": "Unlocks the Overlord tank and advanced defences.",
	},
	"gattling_cannon": {
		"faction": "china", "name": "Gattling Cannon", "cost": 700, "build": 14.0,
		"hp": 850, "footprint": [2, 2], "power": -2, "requires": "power_plant_china", "icon": "turret_mg",
		"weapon": {"class": "small_arms", "damage": 9, "range": 20.0, "cooldown": 0.13, "turret": 360, "hits_air": true},
		"desc": "Rapid-fire cannon. Hits ground and air.",
	},
	"bunker": {
		"faction": "china", "name": "Bunker", "cost": 850, "build": 15.0,
		"hp": 1500, "footprint": [2, 2], "power": -2, "requires": "barracks_china", "icon": "turret_mg",
		"weapon": {"class": "small_arms", "damage": 13, "range": 18.0, "cooldown": 0.3, "turret": 360},
		"desc": "Reinforced emplacement. Absorbs enormous punishment.",
	},
	# --- GLA --------------------------------------------------------------
	"command_center_gla": {
		"faction": "gla", "name": "Command Center", "cost": 0, "build": 40.0,
		"hp": 2600, "footprint": [4, 4], "power": 0, "produces": ["worker"],
		"unlocks": ["power_plant_gla", "supply_center_gla", "barracks_gla", "war_factory_gla"], "requires": "",
		"icon": "command", "desc": "Headquarters. Builds workers. Losing it ends the game.",
	},
	"power_plant_gla": {
		"faction": "gla", "name": "Generator", "cost": 450, "build": 10.0,
		"hp": 600, "footprint": [3, 3], "power": 10, "requires": "command_center_gla", "icon": "power",
		"desc": "Provides power. Cheap and fragile.",
	},
	"supply_center_gla": {
		"faction": "gla", "name": "Supply Stash", "cost": 600, "build": 13.0,
		"hp": 900, "footprint": [3, 3], "power": -1, "produces": ["worker_truck"],
		"unlocks": ["barracks_gla", "war_factory_gla"], "requires": "command_center_gla", "icon": "supply",
		"desc": "Accepts supplies. Builds supply workers.",
	},
	"barracks_gla": {
		"faction": "gla", "name": "Barracks", "cost": 500, "build": 12.0,
		"hp": 800, "footprint": [3, 3], "power": -1, "produces": ["rebel_gla", "rpg_gla"],
		"requires": "command_center_gla", "icon": "barracks",
		"desc": "Trains infantry.",
	},
	"war_factory_gla": {
		"faction": "gla", "name": "Arms Bazaar", "cost": 900, "build": 18.0,
		"hp": 1300, "footprint": [4, 3], "power": -3, "produces": ["technical_gla", "scorpion_gla", "quad_gla", "marauder_gla", "scud_gla"],
		"unlocks": ["tunnel_network"], "requires": "barracks_gla", "icon": "factory",
		"desc": "Builds vehicles and light armour.",
	},
	"tunnel_network": {
		"faction": "gla", "name": "Tunnel Network", "cost": 700, "build": 14.0,
		"hp": 1000, "footprint": [2, 2], "power": -1, "requires": "war_factory_gla", "icon": "radar", "radar": true,
		"unlocks": ["stinger_site"], "desc": "Hidden tunnels. GLA radar.",
	},
	"stinger_site": {
		"faction": "gla", "name": "Stinger Site", "cost": 500, "build": 11.0,
		"hp": 700, "footprint": [2, 2], "power": -1, "requires": "power_plant_gla", "icon": "turret_aa",
		"weapon": {"class": "rocket", "damage": 38, "range": 24.0, "cooldown": 2.0, "turret": 360, "projectile_speed": 30.0},
		"desc": "Anti-vehicle missile nest.",
	},
	"gla_turret": {
		"faction": "gla", "name": "GLA Turret", "cost": 450, "build": 10.0,
		"hp": 650, "footprint": [2, 2], "power": -1, "requires": "barracks_gla", "icon": "turret_mg",
		"weapon": {"class": "small_arms", "damage": 10, "range": 19.0, "cooldown": 0.24, "turret": 360},
		"desc": "Scrap-built machine-gun tower.",
	},
}

# ---------------------------------------------------------------------------
# MAPS  (cell = 4 m, maps are square-ish, 4 players supported)
# ---------------------------------------------------------------------------
const MAPS := {
	"dunes": {
		"name": "Sandstorm Dunes",
		"size": 72, # cells per side
		"biome": "desert",
		"supplies": 16,
		"desc": "Open desert basin with scattered rock outcrops. Balanced for 1v1 and 2v2.",
		"starts": [[14, 14], [57, 57], [14, 57], [57, 14]],
	},
	"highway": {
		"name": "Highway 9",
		"size": 76,
		"biome": "steppe",
		"supplies": 20,
		"desc": "A broken highway bisects the valley. Long supply routes and tank country.",
		"starts": [[12, 38], [63, 38], [38, 12], [38, 63]],
	},
	"canyon": {
		"name": "Red Canyon",
		"size": 80,
		"biome": "canyon",
		"supplies": 18,
		"desc": "Narrow passes and high walls. Ambush territory — watch your flanks.",
		"starts": [[16, 16], [63, 63], [16, 63], [63, 16]],
	},
}

const DIFFICULTY := {
	"easy": {
		"name": "Easy",
		"income": 0.75, "build_speed": 0.85, "unit_build": 1.1,
		"first_attack": 240.0, "attack_interval": 150.0, "panic": 0.35,
		"start_bonus": 0.7, "max_harvesters": 2,
	},
	"normal": {
		"name": "Normal",
		"income": 1.0, "build_speed": 1.0, "unit_build": 1.0,
		"first_attack": 160.0, "attack_interval": 95.0, "panic": 0.6,
		"start_bonus": 1.0, "max_harvesters": 3,
	},
	"hard": {
		"name": "Hard",
		"income": 1.35, "build_speed": 1.2, "unit_build": 0.82,
		"first_attack": 105.0, "attack_interval": 60.0, "panic": 0.85,
		"start_bonus": 1.4, "max_harvesters": 4,
	},
	"brutal": {
		"name": "Brutal",
		"income": 1.7, "build_speed": 1.4, "unit_build": 0.7,
		"first_attack": 75.0, "attack_interval": 45.0, "panic": 1.0,
		"start_bonus": 2.0, "max_harvesters": 5,
	},
}

const STARTING_RESOURCES := [3000, 5000, 8000, 12000]


static func faction_of_building(bid: String) -> String:
	if not BUILDINGS.has(bid):
		return ""
	return BUILDINGS[bid].get("faction", "")


static func faction_has_building(faction: String, bid: String) -> bool:
	return BUILDINGS.has(bid) and BUILDINGS[bid].get("faction", "") == faction


static func damage_multiplier(weapon_class: String, armor: String) -> float:
	var row: Dictionary = DAMAGE_TABLE.get(weapon_class, {})
	return float(row.get(armor, 0.0))


static func weapon_can_target(weapon: Dictionary, armor: String) -> bool:
	if weapon.is_empty():
		return false
	var wclass := String(weapon.get("class", "small_arms"))
	var mult := damage_multiplier(wclass, armor)
	if armor == "air":
		return mult > 0.0 or bool(weapon.get("hits_air", false))
	return mult > 0.0


static func unit_dps(uid: String) -> float:
	var u: Dictionary = UNITS.get(uid, {})
	var w: Dictionary = u.get("weapon", {})
	if w.is_empty():
		return 0.0
	return float(w.get("damage", 0)) / maxf(0.05, float(w.get("cooldown", 1.0)))


static func power_of(bid: String) -> int:
	return int(BUILDINGS.get(bid, {}).get("power", 0))


static func building_radius(bid: String) -> float:
	var fp: Array = BUILDINGS.get(bid, {}).get("footprint", [2, 2])
	return maxf(float(fp[0]), float(fp[1])) * 0.5
