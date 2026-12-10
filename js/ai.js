'use strict';
/* ═══════════════════════════════════════════════════════════════════
   ИИ ПРОТИВНИКА: экономика, строительство, волны атак, оборона
   ═══════════════════════════════════════════════════════════════════ */

const AI_SLOTS = [
  // приоритетные площадки вокруг базы (пиксели, верхний левый угол)
  { x: 1888, y: 448 }, { x: 1888, y: 768 }, { x: 2720, y: 704 },
  { x: 2720, y: 960 }, { x: 1888, y: 1088 }, { x: 2304, y: 1152 },
  { x: 2048, y: 448 }, { x: 2688, y: 1280 }, { x: 1888, y: 832 },
  { x: 2720, y: 448 }, { x: 2304, y: 320 }, { x: 2112, y: 1152 }
];

function initAI() {
  const d = DIFF[G.difficulty];
  G.credits.enemy = d.startCredits;
  G.ai = {
    think: 2.2,
    nextWave: Math.max(52, d.waveGap * 0.55),
    wave: 0,
    defense: 2,
    spotTries: 0,
    lastBuild: '',
    baseX: ENEMY_BASE.x,
    baseY: ENEMY_BASE.y
  };
}

function aiCount(type) {
  return G.entities.filter(e => e.kind === 'building' && e.side === 'enemy' && e.type === type && !e.dead).length;
}
function aiHas(type) { return aiCount(type) > 0; }

function aiFindSpot(type) {
  const def = BUILD_DEFS[type];
  if (!def) return null;
  const s = def.size * TILE;
  let best = null, bestScore = Infinity;
  // площадки на базе
  for (const slot of AI_SLOTS) {
    if (slot.x + s > 2880 || slot.y + s > 1480) continue;
    if (!canPlace(type, slot.x, slot.y)) continue;
    const d = dist(slot.x, slot.y, G.ai.baseX, G.ai.baseY) + rand(0, 40);
    if (d < bestScore) { bestScore = d; best = slot; }
  }
  if (best) return best;
  // поиск свободного места вокруг базы
  for (let tries = 0; tries < 340; tries++) {
    const ang = rand(0, TAU);
    const rad = rand(260, 980);
    let x = Math.round((G.ai.baseX + Math.cos(ang) * rad) / 32) * 32;
    let y = Math.round((G.ai.baseY + Math.sin(ang) * rad * 0.8) / 32) * 32;
    x = clamp(x, 40, WORLD_W - s - 40);
    y = clamp(y, 40, WORLD_H - s - 40);
    if (!canPlace(type, x, y)) continue;
    const d = dist(x, y, G.ai.baseX, G.ai.baseY);
    if (d < bestScore) { bestScore = d; best = { x, y }; }
  }
  return best;
}

function aiBuild(type) {
  const def = BUILD_DEFS[type];
  if (!def || G.credits.enemy < def.cost) return false;
  const spot = aiFindSpot(type);
  if (!spot) return false;
  G.credits.enemy -= def.cost;
  const b = spawnBuilding(type, 'enemy', spot.x, spot.y, { constructing: true });
  if (b) {
    b.progress = 0.05;
    G.ai.lastBuild = type;
  }
  return !!b;
}

function aiQueue(types, minCredits) {
  if (G.credits.enemy < minCredits) return false;
  const order = types.slice().sort(() => Math.random() - 0.5);
  for (const t of order) {
    const def = UNIT_DEFS[t];
    if (!def || G.credits.enemy < def.cost) continue;
    if (enqueueUnit(t, 'enemy').ok) return true;
  }
  return false;
}

function aiEconomy() {
  const ai = G.ai;
  if (!ai) return;
  const d = DIFF[G.difficulty];
  const power = G.sides.enemy.power;
  const need = [];
  const hasArmory = hasBuilding('enemy', 'armory');
  const strategy = doctrine('enemy');
  const roster = generalRoster('enemy');

  if (!aiHas('power') || power < 1) need.push('power');
  if (!aiHas('barracks')) need.push('barracks');
  if (!aiHas('factory')) need.push('factory');
  if (aiHas('barracks') && !aiHas('supply') && G.time > 20) need.push('supply');
  if ((G.time > 80 || ai.wave >= 1) && !hasArmory) need.push('armory');
  for (const type of roster.struct) {
    if (!aiHas(type) && G.time > 45) need.push(type);
  }

  const defenses = aiCount('turret') + aiCount('gun_tower') + aiCount('rocket_tower') + aiCount('shock_tower');
  const defCap = Math.min(8, 1 + Math.floor(ai.wave * 1.1));
  if (aiHas('barracks') && defenses < defCap) {
    if (ai.wave < 1) need.push('gun_tower');
    else if (ai.wave < 3) need.push(pick(['gun_tower', 'turret']));
    else need.push(strategy === 'cyber' ? 'shock_tower' : pick(['turret', 'gun_tower', 'rocket_tower']));
  }
  if (roster.def.length && aiHas('barracks') && ai.wave >= 2) {
    const type = roster.def[0];
    if (aiCount(type) < 2) need.push(type);
  }
  if (power < 4 && aiCount('power') < 4) need.push('power');
  if (ai.wave >= 2 && aiCount('factory') < 2) need.push('factory');
  if (ai.wave >= 3 && !aiHas('repair')) need.push('repair');
  if (G.time > 150 && aiCount('supply') < 2) need.push('supply');

  for (const type of need) {
    const def = BUILD_DEFS[type];
    if (G.credits.enemy >= def.cost + 260) { aiBuild(type); break; }
  }

  // производство
  const units = unitsOf('enemy');
  const harvesters = units.filter(u => u.def.harvester).length;
  const infP = findProducer('enemy', 'inf');
  const vehP = findProducer('enemy', 'veh');
  const airP = findProducer('enemy', 'air');
  const cap = G.sides.enemy.cap;

  if (vehP && harvesters < 3 && units.length < cap && G.credits.enemy >= 800) {
    enqueueUnit('harvester', 'enemy');
  }
  const infTypes = hasArmory ? ['rifle', 'mg', 'rpg', 'sniper', ...roster.inf] : ['rifle', 'mg', 'rpg'];
  if (strategy === 'cyber' && units.filter(u => u.type === 'hacker').length < 3) infTypes.push('hacker');
  if (hasArmory && G.credits.enemy > 2200 && !G.researchQueue.enemy) {
    const preferences = strategy === 'armor' ? ['armor', 'weapons', 'logistics', 'engines'] : strategy === 'air' ? ['weapons', 'engines', 'armor', 'optics'] : strategy === 'cyber' ? ['networks', 'weapons', 'armor'] : ['weapons', 'armor', 'optics'];
    preferences.unshift(GENERAL_TECH[strategy]);
    const key = preferences.find(k => k && TECHS[k] && !G.research.enemy[k]);
    if (key) beginResearch(key, 'enemy');
  }
  if (infP && infP.queue.length < 2 && units.length < cap) aiQueue(infTypes, 430);
  const vehTypes = hasArmory
    ? (strategy === 'cyber' ? ['shock_tank', 'rocket_tank', 'aa_tank'] : ['tank', 'rocket_tank', 'heavy_tank', 'siege_tank'])
    : ['tank', 'scout', 'light_tank', 'aa_tank', 'flame_tank'];
  if (hasArmory) vehTypes.push(...roster.veh);
  if (hasArmory && G.research.enemy.weapons) vehTypes.push('rail_tank');
  if (vehP && vehP.queue.length < 2 && units.length < cap) aiQueue(vehTypes, 630);
  if (hasArmory && vehP && vehP.queue.length < 1 && units.length < cap && Math.random() < 0.3) {
    aiQueue(['artillery'], 1300);
  }
  if (hasArmory && airP && airP.queue.length < 2 && units.length < cap && Math.random() < (strategy === 'air' ? 0.85 : 0.4)) {
    aiQueue(strategy === 'air' ? ['plane', 'heli', ...roster.air, 'plane'] : ['heli', 'plane', ...roster.air], 1100);
  }
  // лёгкое подкрепление на высокой сложности
  if (d === DIFF.hard && Math.random() < 0.15 && units.length < cap) {
    aiQueue(hasArmory
      ? ['rifle', 'mg', 'rpg', 'sniper', 'tank', 'scout', 'rocket_tank']
      : ['rifle', 'mg', 'rpg', 'tank', 'scout'], 300);
  }
}

function aiAttackWave() {
  const ai = G.ai;
  const d = DIFF[G.difficulty];
  const army = combatOf('enemy').filter(u => {
    if (u.order.kind === 'attack' || u.order.kind === 'attackmove') return false;
    return dist(u.x, u.y, ai.baseX, ai.baseY) < 1300;
  });
  const want = Math.min(army.length, d.waveSize + ai.wave * 2);
  if (want < 3 && G.time < 220) {
    ai.nextWave = 14;
    return;
  }
  if (!army.length) { ai.nextWave = 25; return; }

  const targets = buildingsOf('player');
  let target = null;
  if (targets.length) {
    target = targets.reduce((a, b) => {
      const da = dist(a.x, a.y, ai.baseX, ai.baseY);
      const db = dist(b.x, b.y, ai.baseX, ai.baseY);
      return da < db ? a : b;
    });
  }
  const tx = target ? target.x + target.w * 0.5 : PLAYER_BASE.x;
  const ty = target ? target.y + target.h * 0.5 : PLAYER_BASE.y;
  const send = army.slice(0, want);
  issueMove(send, tx + rand(-60, 60), ty + rand(-60, 60), true);
  for (const u of send) {
    u.order.kind = 'attackmove';
  }
  ai.wave++;
  ai.nextWave = Math.max(48, d.waveGap - ai.wave * 8);
  notify(`РЛС: наступление противника — ${send.length} ед. техники и пехоты!`, 'warn');
  Sound.fx('alarm');
  G.alert = 8;
}

function aiDefend() {
  const ai = G.ai;
  const intruders = unitsOf('player').filter(u =>
    dist(u.x, u.y, ai.baseX, ai.baseY) < 920);
  if (!intruders.length) return;
  const defenders = combatOf('enemy').filter(u => {
    if (u.order.kind === 'attack') {
      const t = byId(u.order.targetId);
      return !t || t.dead;
    }
    return true;
  });
  for (const u of defenders) {
    const near = intruders.reduce((a, b) =>
      dist(u.x, u.y, a.x, a.y) < dist(u.x, u.y, b.x, b.y) ? a : b);
    const dd = rangeTo(u, near);
    if (dd > 900) continue;
    u.order = { kind: 'attack', targetId: near.id };
    u.targetId = near.id;
    u.repath = 0;
    u.path = null;
  }
}

function updateAI(dt) {
  if (G.over || !G.ai) return;
  const d = DIFF[G.difficulty];
  const format = FORMATS[G.format] || FORMATS['2v2'];
  G.credits.enemy += d.income * dt * (0.85 + format.enemy * 0.15);
  const ai = G.ai;
  ai.think -= dt;
  if (ai.think <= 0) {
    ai.think = d.buildThink;
    aiEconomy();
  }
  ai.defense -= dt;
  if (ai.defense <= 0) {
    ai.defense = 1.6;
    aiDefend();
  }
  ai.nextWave -= dt;
  if (ai.nextWave <= 0) aiAttackWave();
}
