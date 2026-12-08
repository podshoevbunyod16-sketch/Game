// Runs inside smoke.js's browser-like scope. No external dependencies.
G.general = 'balanced'; G.enemyGeneral = 'balanced'; G.map = 'dunes';
startGame('normal');
G.credits.player = 200000;

// Precisely five tank classes available before the armory, not five copies of one role.
const baseTanks = Object.entries(UNIT_DEFS).filter(([key, d]) => d.tankClass && !d.req);
__assert(baseTanks.length === 5, 'exactly five baseline tank types');
__assert(new Set(baseTanks.map(([key, d]) => d.range + ':' + d.speed)).size === 5, 'baseline tanks have distinct combat roles');
for (const [key] of baseTanks) __assert(spawnUnit(key, 'player', 1200, 2100), 'new tank spawns: ' + key);

// Individually levelled hackers: cheap upgrades, exact incremental income/range and hard cap.
const cyber = spawnUnit('hacker', 'player', 300, 300);
const partner = spawnUnit('hacker', 'player', 360, 300);
const initialIncome = hackerIncome(cyber), initialRange = hackerRange(cyber);
__assert(!hackerHeist(cyber.id), 'heist locked before level five');
for (let i = 0; i < 4; i++) __assert(upgradeHacker(cyber.id), 'hacker upgrade succeeds');
__assert(hackerLevel(cyber) === 5 && hackerLevel(partner) === 1, 'hacker levels are individual');
__assert(hackerIncome(cyber) === initialIncome + 200, 'four upgrades add $200 per payout cycle');
__assert(hackerRange(cyber) === initialRange + 80, 'four upgrades add eighty range');
__assert(!hackerHeist(cyber.id), 'heist needs enemy building in range');
const bank = spawnBuilding('power', 'enemy', 300, 450);
G.credits.enemy = 12000;
const beforeHeist = G.credits.player;
const stolen = hackerHeist(cyber.id);
__assert(stolen >= 5000 && stolen <= 12000, 'heist in requested range');
__assert(G.credits.enemy === 12000 - stolen && G.credits.player === beforeHeist + stolen, 'heist conserves money');
__assert(!hackerHeist(cyber.id), 'heist cannot be repeated');
for (let i = 0; i < 40; i++) upgradeHacker(cyber.id);
__assert(hackerLevel(cyber) === 30 && !upgradeHacker(cyber.id), 'level thirty is a hard cap');
const lowBankHacker = spawnUnit('hacker', 'player', bank.cx, bank.cy + 130);
lowBankHacker.hackerLevel = 5; G.credits.enemy = 1200;
__assert(hackerHeist(lowBankHacker.id) === 1200 && G.credits.enemy === 0, 'poor enemy cannot be overdrawn');
const broke = spawnUnit('hacker', 'player', 340, 300); G.credits.player = 0;
__assert(!upgradeHacker(broke.id) && hackerLevel(broke) === 1, 'upgrades require funds');
G.credits.player = 200000;

// Research: construction gate, single queue, one-time payment, existing and future units.
__assert(!beginResearch('armor'), 'research requires completed armory');
const lab = spawnBuilding('armory', 'player', 50, 750, { constructing: true });
__assert(!beginResearch('armor'), 'unfinished armory does not unlock research');
lab.constructing = false;
spawnBuilding('factory', 'player', 750, 650);
__assert(!enqueueUnit('rail_tank', 'player').ok, 'rail tank gated by technology');
const existing = unitsOf('player').find(u => u.type === 'tank');
existing.hp = existing.maxHp / 2;
const baseHP = existing.maxHp;
const balance = G.credits.player;
__assert(beginResearch('armor'), 'armor research starts');
__assert(!beginResearch('engines') && !beginResearch('armor'), 'only one research at a time');
__assert(G.credits.player === balance - TECHS.armor.cost, 'charged once for research');
lab.constructing = true; updateResearch(1000);
__assert(!G.research.player.armor, 'research pauses without functional lab');
lab.constructing = false; updateResearch(1000);
__assert(G.research.player.armor && existing.maxHp === Math.round(baseHP * 1.2), 'existing units get new armor');
__assert(Math.abs(existing.hp / existing.maxHp - 0.5) < 0.001, 'research preserves health percentage');
__assert(!beginResearch('armor'), 'completed research cannot be bought twice');
const future = spawnUnit('tank', 'player', 650, 500);
__assert(future.maxHp === existing.maxHp, 'future units get researched armor');
__assert(beginResearch('weapons'), 'second research starts'); updateResearch(1000);
__assert(enqueueUnit('rail_tank', 'player').ok, 'research unlocks rail tank production');
__assert(beginResearch('engines'), 'engine research starts'); updateResearch(1000);
__assert(future.speed === UNIT_DEFS.tank.speed * 1.15, 'engines affect existing movement speed');
__assert(beginResearch('optics'), 'optics research starts'); updateResearch(1000);
__assert(future.def.sight === UNIT_DEFS.tank.sight * 1.25, 'optics boosts vision');
__assert(beginResearch('logistics'), 'logistics research starts'); updateResearch(1000);
__assert(prodFactor('player') === (G.sides.player.lowPower ? 0.45 : 1) * 1.2, 'logistics affects production');
__assert(beginResearch('mining'), 'mining research starts'); updateResearch(1000);
__assert(unitsOf('player').find(u => u.def.harvester).def.capacity === 450, 'mining increases cargo');
__assert(beginResearch('nanites'), 'nanite research starts'); updateResearch(1000);
future.hp = 100; future.lastHit = G.time - 20; updateUnit(future, 0.1);
__assert(future.hp > 100, 'nanites heal out of combat');
const beforeNetwork = hackerIncome(partner);
__assert(beginResearch('networks'), 'network research starts'); updateResearch(1000);
__assert(hackerIncome(partner) === beforeNetwork * 1.25, 'network boosts hacker income');
__assert(Object.keys(G.research.player).length === 8, 'all eight bonus technologies function');

// Electric tower and mobile shock weapon apply damage and timed movement/fire suppression.
const tesla = spawnBuilding('shock_tower', 'player', 1200, 300);
const victim = spawnUnit('heavy_tank', 'enemy', 1410, 360);
issueMove([victim], 1650, 360);
const hp0 = victim.hp;
fireWeapon(tesla, victim);
__assert(victim.hp < hp0 && victim.stunned > 0 && G.shockArcs.length > 0, 'electric tower damages and stuns');
// Exercise the REAL automatic-building path, not only a direct fireWeapon call.
tesla.cooldown = 0; tesla.aimId = victim.id;
tesla.turret = Math.atan2(victim.y-tesla.cy,victim.x-tesla.cx);
const automaticHP = victim.hp, automaticArcs = G.shockArcs.length;
updateBuildings(.01);
__assert(victim.hp < automaticHP && G.shockArcs.length > automaticArcs, 'automatic Tesla fire uses damage and electric arc');
__assert(!G.projectiles.some(p => p.shooter === tesla.id), 'Tesla never emits a ballistic projectile');
const rail = spawnUnit('rail_tank','player',victim.x-130,victim.y);
const railHP=victim.hp;fireWeapon(rail,victim);
__assert(victim.hp < railHP && G.shockArcs.some(a=>a.kind==='rail'), 'railgun has an instant dedicated beam');
const flame=spawnUnit('flame_tank','player',victim.x-100,victim.y);
fireWeapon(flame,victim);
__assert(G.projectiles.some(p=>p.shooter===flame.id&&p.kind==='flame'&&p.weapon==='shell'), 'flame tank has a dedicated flame projectile and valid armor damage');

const vx = victim.x, vy = victim.y;
updateUnit(victim, 0.1);
__assert(victim.x === vx && victim.y === vy, 'stun freezes movement');
updateUnit(victim, 2); updateUnit(victim, 0.1);
__assert(victim.stunned === 0 && (victim.x !== vx || victim.y !== vy), 'movement resumes after stun');
const emp = spawnUnit('shock_tank', 'player', victim.x - 100, victim.y);
fireWeapon(emp, victim); __assert(victim.stunned > 0, 'mobile shock tank also stuns');

// Permanent visibility, not just terrain memory. Reset only on a new match.
const observed = cellIdx(cellCol(300), cellRow(300)); updateFog();
__assert(G.fog[observed], 'cell explored by hacker');
for (const u of unitsOf('player')) { u.x = 3000; u.y = 2400; }
updateFog(); __assert(G.fog[observed] && G.fogSeen[observed], 'explored cell stays visible after scout leaves');

// Doctrine changes apply to both sides and do not mutate global definitions.
G.general = 'armor'; G.enemyGeneral = 'air';
const doctrineTank = spawnUnit('tank', 'player', 900, 300);
__assert(doctrineTank.maxHp === Math.round(UNIT_DEFS.tank.hp * 1.2 * 1.25), 'armor general stacks with research');
const doctrinePlane = spawnUnit('plane', 'enemy', 1400, 1700);
__assert(doctrinePlane.maxHp === Math.round(UNIT_DEFS.plane.hp * 1.2), 'enemy uses selected doctrine');
__assert(UNIT_DEFS.tank.hp === 580, 'global definitions are not mutated');

// Fresh match clears researches, arcs, groups, individual levels and fog.
G.general = 'balanced'; G.enemyGeneral = 'balanced'; startGame('normal');
__assert(!Object.keys(G.research.player).length && !G.researchQueue.player && !G.shockArcs.length, 'restart clears tech and transient effects');
__assert(!G.fog[observed], 'restart clears exploration');
const rifle = unitsOf('player').find(u => u.type === 'rifle');
const mgUnit = unitsOf('player').find(u => u.type === 'mg');
const worker = unitsOf('player').find(u => u.def.harvester);
const helper = spawnUnit('hacker', 'player', 1100, 2100);
const helicopter = spawnUnit('heli', 'player', 1000, 2050);
const airplane = spawnUnit('plane', 'player', 1050, 2000);
selectAllArmy();
__assert(!G.selection.includes(worker.id) && !G.selection.includes(helper.id), 'all-army excludes economy units');
selectCategory('inf'); __assert(G.selection.includes(rifle.id) && !G.selection.includes(helper.id), 'infantry filter excludes hackers');
selectCategory('heli'); __assert(G.selection.length === 1 && G.selection[0] === helicopter.id, 'heli filter excludes planes');
selectCategory('plane'); __assert(G.selection.length === 1 && G.selection[0] === airplane.id, 'plane filter excludes helicopters');
setSelection([rifle.id]); const oldOrder = rifle.order;
tapAction(1600, 2200); __assert(rifle.order !== oldOrder && rifle.order.kind === 'move' && G.selection.includes(rifle.id), 'ordinary ground tap orders movement and preserves selection');
stopUnits([rifle]);
setSelection([rifle.id]); G.touchCommand = true; const otherOrder = mgUnit.order;
tapAction(1600, 2200);
__assert(rifle.order.kind === 'move' && mgUnit.order === otherOrder && !G.touchCommand, 'explicit command moves only selected unit and exits mode');
stopUnits([rifle]);
// No spontaneous pursuit by stationary player soldiers.
const target = spawnUnit('rifle', 'enemy', rifle.x + UNIT_DEFS.rifle.range + 25, rifle.y);
updateUnit(rifle, 0.1); __assert(rifle.order.kind === 'idle', 'idle player unit does not auto-chase');
tapAction(target.x,target.y);
__assert(rifle.order.kind==='attack' && rifle.order.targetId===target.id, 'tap on enemy attacks without command-mode button');
tapAction(mgUnit.x,mgUnit.y);
__assert(G.selection.includes(mgUnit.id) && !G.selection.includes(rifle.id), 'tap own unit switches selection instead of ordering');
stopUnits([rifle,mgUnit]);setSelection([]);


// Real pointer handlers: double-tap-drag selects, slow swipe pans, pinch never moves troops.
const cv = G.canvas;
function pointer(type, x, y, id = 77) {
  const ev = { clientX: x, clientY: y, pointerType: 'touch', button: 0, pointerId: id, preventDefault() {}, shiftKey: false, ctrlKey: false };
  for (const fn of (cv._listeners[type] || [])) fn(ev);
}
G.cam = { x: 0, y: 1500, zoom: 0.8 }; G.touchCommand = false; G.touchSelect = false;
ui.lastTouchDown = null;
pointer('pointerdown', 550, 300); pointer('pointerup', 550, 300);
__virtualMs += 100;
pointer('pointerdown', 550, 300); pointer('pointermove', 740, 600);
__assert(G.dragBox && G.drag.mode === 'select', 'second tap with drag opens selection frame');
const camBefore = G.cam.x; pointer('pointerup', 740, 600);
__assert(G.selection.includes(rifle.id) && G.selection.includes(mgUnit.id), 'touch rectangle selects enclosed troops');
__assert(G.cam.x === camBefore && rifle.order.kind === 'idle', 'selection does not pan camera or move army');
__virtualMs += 500;
G.cam.x = 500;
pointer('pointerdown', 300, 300);
pointer('pointermove',303,302);
__assert(G.cam.x === 500 && !G.drag.moved, 'tap jitter does not drag camera');
for (let i = 1; i <= 15; i++) pointer('pointermove', 300 + i * 2, 300);
__assert(G.drag.moved && G.cam.x < 500, 'slow swipe accumulates distance and pans camera');
pointer('pointerup', 330, 300);
__virtualMs += 500;
setSelection([rifle.id]); G.touchCommand = true;
pointer('pointerdown', 300, 300, 81); pointer('pointerdown', 400, 300, 82);
pointer('pointermove', 450, 300, 82); pointer('pointerup', 450, 300, 82); pointer('pointerup', 300, 300, 81);
__assert(rifle.order.kind === 'idle', 'pinch never issues command on release');
G.touchCommand = false;
pointer('pointerdown',300,300); pointer('lostpointercapture',300,300);
__assert(!G.drag && !G.dragBox && !G.pinch && !ui.ptrs.size, 'lost pointer capture clears sticky gesture state');
renderFrame(); updateHUD(true);

// Actual terrain variants change obstacles/resources, not just labels.
const obstacleCounts = [];
for (const key of Object.keys(MAPS)) {
  G.map = key; buildTerrain();
  obstacleCounts.push(G.staticBlocks.reduce((n, v) => n + v, 0));
  startGame('normal');
  __assert(G.piles[0].maxAmount === Math.round(PILE_SPOTS[0].amount * MAPS[key].resources), 'map resource multiplier: ' + key);
}
__assert(new Set(obstacleCounts).size === 3, 'three maps have different obstacle layouts');
G.map = 'dunes'; startGame('normal');
console.log('OPERATIONS OK: doctrines, 5 tanks, 8 technologies, hackers, shock, persistent fog, selection gestures, 3 maps');
