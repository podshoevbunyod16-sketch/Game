'use strict';
/* ═══════════════════════════════════════════════════════════════════
   СУЩНОСТИ: юниты, строения, снаряды, частицы, бой, экономика
   ═══════════════════════════════════════════════════════════════════ */

function byId(id) { return G.entities.find(e => e.id === id) || null; }
function unitsOf(side) { return G.entities.filter(e => e.kind === 'unit' && e.side === side && !e.dead); }
function buildingsOf(side) { return G.entities.filter(e => e.kind === 'building' && e.side === side && !e.dead); }
function hasBuilding(side, type) {
  return G.entities.some(e => e.kind === 'building' && e.side === side && e.type === type && !e.dead && !e.constructing);
}
function combatOf(side) { return unitsOf(side).filter(u => !u.def.harvester && u.type !== 'hacker'); }
function entCX(e) { return e.kind === 'building' ? e.x + e.w / 2 : e.x; }
function entCY(e) { return e.kind === 'building' ? e.y + e.h / 2 : e.y; }
function entRadius(e) { return e.kind === 'building' ? Math.max(e.w, e.h) * 0.5 : (e.r || 8); }

function rangeTo(a, b) {
  if (b.kind === 'building') {
    const nx = clamp(a.x, b.x, b.x + b.w), ny = clamp(a.y, b.y, b.y + b.h);
    return Math.max(0, dist(a.x, a.y, nx, ny) - (a.r || 0));
  }
  return Math.max(0, dist(a.x, a.y, b.x, b.y) - (a.r || 0) - (b.r || 0));
}

function sfxAt(name, x, y) {
  const sx = (x - G.cam.x) * G.cam.zoom;
  const pan = clamp(((sx / Math.max(1, G.view.w)) * 2 - 1) * 0.8, -1, 1);
  const cx = G.cam.x + (G.view.w / G.cam.zoom) * 0.5;
  const cy = G.cam.y + (G.view.h / G.cam.zoom) * 0.5;
  const d = dist(x, y, cx, cy);
  const gain = clamp(1 - d / 1900, 0.28, 1);
  Sound.fx(name, pan, gain);
}

/* ── сообщения ───────────────────────────────────────────── */
function notify(text, cls = '') {
  if (typeof pushMessage === 'function') pushMessage(text, cls);
}

/* ── частицы и декали ────────────────────────────────────── */
function addParticle(p) {
  const cap = Math.round(900 * (0.5 + 0.5 * (G.quality || 1)));
  if (G.particles.length >= cap) {
    if ((G.quality || 1) < 0.55) return; // на слабом устройстве новые частицы просто не создаём
    G.particles.shift();
  }
  G.particles.push(p);
}
function dust(x, y, size = 1, color = 'rgba(196,170,124,') {
  addParticle({
    type: 'dust', x: x + rand(-4, 4), y: y + rand(-4, 4),
    vx: rand(-12, 12), vy: rand(-14, -2), size: rand(4, 11) * size,
    grow: rand(10, 22) * size, life: rand(0.5, 1.1), maxLife: 1.1, color
  });
}
function smokePuff(x, y, size = 1, dark = false) {
  addParticle({
    type: 'smoke', x: x + rand(-5, 5), y: y + rand(-5, 5),
    vx: rand(-10, 10), vy: rand(-24, -8), size: rand(7, 16) * size,
    grow: rand(14, 30) * size, life: rand(1.1, 2.2), maxLife: 2.2,
    color: dark ? 'rgba(40,38,32,' : 'rgba(120,112,96,'
  });
}
function sparks(x, y, n = 6, color = '#ffd98a') {
  for (let i = 0; i < n; i++) {
    const a = rand(0, TAU), sp = rand(40, 260);
    addParticle({
      type: 'spark', x, y, vx: Math.cos(a) * sp, vy: Math.sin(a) * sp - 40,
      size: rand(1, 2.4), life: rand(0.15, 0.4), maxLife: 0.4, color, grav: 320
    });
  }
}
function addFloat(x, y, text, color = '#e7f3c9') {
  G.floats.push({ x, y, text, color, life: 1.3, maxLife: 1.3 });
}
function scorchDecal(x, y, r, strength = 1) {
  if (!G.decals) return;
  const ctx = G.decals.getContext('2d');
  const g = ctx.createRadialGradient(x, y, 0, x, y, r);
  g.addColorStop(0, `rgba(26,22,16,${0.5 * strength})`);
  g.addColorStop(0.55, `rgba(44,36,26,${0.3 * strength})`);
  g.addColorStop(1, 'rgba(44,36,26,0)');
  ctx.fillStyle = g;
  ctx.beginPath(); ctx.arc(x, y, r, 0, TAU); ctx.fill();
  ctx.fillStyle = `rgba(20,17,12,${0.35 * strength})`;
  for (let i = 0; i < 7; i++) {
    ctx.beginPath();
    ctx.ellipse(x + rand(-r * 0.6, r * 0.6), y + rand(-r * 0.6, r * 0.6), rand(1, 4), rand(1, 3), rand(0, 3), 0, TAU);
    ctx.fill();
  }
}
function corpseDecal(x, y, side) {
  const ctx = G.decals.getContext('2d');
  const pal = PAL[side] || PAL.neutral;
  ctx.save();
  ctx.translate(x, y);
  ctx.rotate(rand(0, TAU));
  ctx.fillStyle = 'rgba(40,30,20,.30)';
  ctx.beginPath(); ctx.ellipse(2, 4, 15, 9, 0, 0, TAU); ctx.fill();
  ctx.fillStyle = 'rgba(58,52,40,.85)';
  ctx.beginPath(); ctx.ellipse(0, 0, 7, 4, 0, 0, TAU); ctx.fill();
  ctx.strokeStyle = pal.dark; ctx.lineWidth = 3;
  ctx.beginPath(); ctx.moveTo(-9, -2); ctx.lineTo(7, 3); ctx.stroke();
  ctx.fillStyle = pal.dark;
  ctx.beginPath(); ctx.arc(9, 4, 3.2, 0, TAU); ctx.fill();
  ctx.fillStyle = 'rgba(30,26,20,.5)';
  ctx.beginPath(); ctx.ellipse(-13, 3, 5, 2.4, 0.3, 0, TAU); ctx.fill();
  ctx.restore();
}
function wreckDecal(x, y, side, angle) {
  const ctx = G.decals.getContext('2d');
  const pal = PAL[side] || PAL.neutral;
  scorchDecal(x, y, 52, 0.9);
  ctx.save();
  ctx.translate(x, y); ctx.rotate(angle || 0);
  ctx.fillStyle = 'rgba(30,26,20,.55)';
  roundRect(ctx, -30, -18, 60, 36, 6); ctx.fill();
  ctx.fillStyle = '#3b3831';
  roundRect(ctx, -24, -14, 48, 28, 5); ctx.fill();
  ctx.fillStyle = pal.darker;
  roundRect(ctx, -16, -10, 24, 20, 4); ctx.fill();
  ctx.strokeStyle = 'rgba(20,18,14,.7)'; ctx.lineWidth = 2;
  ctx.beginPath(); ctx.moveTo(-24, -8); ctx.lineTo(24, 6); ctx.stroke();
  ctx.fillStyle = '#2b2924';
  ctx.beginPath(); ctx.arc(2, 2, 8, 0.4, 2.6); ctx.fill();
  ctx.restore();
}
function rubbleDecal(b) {
  const ctx = G.decals.getContext('2d');
  const cx = b.x + b.w / 2, cy = b.y + b.h / 2;
  scorchDecal(cx, cy, Math.max(b.w, b.h) * 0.7, 1.1);
  for (let i = 0; i < 26; i++) {
    const x = rand(b.x, b.x + b.w), y = rand(b.y, b.y + b.h);
    ctx.fillStyle = pick(['rgba(92,84,70,.7)', 'rgba(120,110,92,.65)', 'rgba(58,52,42,.7)']);
    ctx.beginPath();
    ctx.ellipse(x, y, rand(3, 12), rand(2, 7), rand(0, 3), 0, TAU);
    ctx.fill();
  }
  ctx.strokeStyle = 'rgba(44,38,30,.65)'; ctx.lineWidth = 3;
  for (let i = 0; i < 4; i++) {
    const x = rand(b.x + 10, b.x + b.w - 10), y = rand(b.y + 10, b.y + b.h - 10);
    ctx.beginPath(); ctx.moveTo(x, y); ctx.lineTo(x + rand(-30, 30), y + rand(-30, 30)); ctx.stroke();
  }
}

function trackDecal(u) {
  if (!G.decals) return;
  if ((G.quality || 1) < 0.5) return;
  if (u.lastDecal && G.time - u.lastDecal < 0.24) return;
  u.lastDecal = G.time;
  const ctx = G.decals.getContext('2d');
  const heavy = u.type === 'heavy_tank';
  const wide = u.def.harvester ? 13 : heavy ? 13 : u.type === 'artillery' ? 11.5 : 12.5;
  const len = u.def.harvester ? 12 : 10;
  ctx.save();
  ctx.translate(u.x, u.y);
  ctx.rotate(u.facing);
  // пыль, выдавленная из-под гусениц
  ctx.fillStyle = 'rgba(92,74,48,.09)';
  ctx.fillRect(-len, -wide - 4, len * 2, 9);
  ctx.fillRect(-len, wide - 5, len * 2, 9);
  // следы гусениц
  ctx.fillStyle = 'rgba(34,28,19,.16)';
  ctx.fillRect(-len, -wide - 2, len * 2, 4);
  ctx.fillRect(-len, wide - 2, len * 2, 4);
  ctx.restore();
}

/* ── создание сущностей ──────────────────────────────────── */
function spawnBuilding(type, side, x, y, opts = {}) {
  const def = entityDefinition(type, side, true);
  if (!def) return null;
  const s = def.size * TILE;
  x = clamp(x, 8, WORLD_W - s - 8); y = clamp(y, 8, WORLD_H - s - 8);
  const b = {
    id: G.uid++, kind: 'building', type, side, def,
    x, y, w: s, h: s, cx: x + s / 2, cy: y + s / 2,
    hp: def.hp, maxHp: def.hp,
    constructing: !!opts.constructing, progress: opts.constructing ? (opts.progress || 0) : 1,
    queue: [], rally: null, turret: rand(0, TAU), cooldown: 0,
    hitFlash: 0, fx: rand(0, 1), radar: rand(0, TAU), dead: false,
    sellValue: Math.floor(def.cost * 0.5), aimId: 0, spawnBlink: 0,
    nukeCd: 0, captureProgress: 0, captureBy: 0
  };
  markWorldRect(x + 5, y + 5, s - 10, s - 10, 1);
  G.entities.push(b);
  return b;
}

function spawnUnit(type, side, x, y, opts = {}) {
  const def = entityDefinition(type, side);
  if (!def) return null;
  if (unitsOf(side).length >= G.sides[side].cap) return null;
  const u = {
    id: G.uid++, kind: 'unit', type, side, def,
    x, y, r: def.radius, hp: def.hp, maxHp: def.hp,
    facing: opts.facing != null ? opts.facing : rand(0, TAU),
    turret: 0, speed: def.speed, cooldown: 0, think: rand(0, 0.3),
    order: { kind: 'idle' }, targetId: 0, path: null, pathI: 0, pad: def.radius > 14 ? 14 : 9,
    walk: rand(0, 6), moving: false, muzzle: 0, hitFlash: 0, recoil: 0,
    carry: 0, gatherT: 0, dustT: 0, exhaustT: rand(0.2, 0.8), stuck: 0, lastX: x, lastY: y,
    repath: 0, dead: false, selected: false, gate: 0, deadBy: 0,
    damageZones: { tracks: def.armor === 'veh' ? def.hp * 0.28 : 0, turret: def.armor === 'veh' && def.turret ? def.hp * 0.3 : 0 },
    hackerLevel: 1, heistUsed: false, stunned: 0, lastHit: -100, hackMode: 'off', hackT: 0, hackAcc: 0, captureTargetId: 0, captureProgress: 0, hackPulse: 0
  };
  u.turret = u.facing;
  if (type === 'hacker' && side === 'enemy') u.hackMode = 'steal';
  // безопасная точка появления
  if (!def.flying && isBlockedWorld(x, y)) {
    const nf = nearestFreeCell(cellCol(x), cellRow(y));
    if (nf) { u.x = nf.c * TILE + TILE / 2; u.y = nf.r * TILE + TILE / 2; }
  }
  G.entities.push(u);
  if (opts.moveTo) setUnitPath(u, opts.moveTo.x, opts.moveTo.y, u.pad);
  return u;
}

function spawnPile(x, y, amount) {
  const p = {
    id: G.uid++, kind: 'pile', side: 'neutral', x, y, r: 30,
    amount, maxAmount: amount, dead: false, glow: rand(0, TAU)
  };
  G.entities.push(p);
  G.piles.push(p);
  return p;
}

/* ── урон и смерть ───────────────────────────────────────── */
function damage(target, amount, attacker, weapon = 'bullet') {
  if (!target || target.dead || target.kind === 'pile') return;
  target.lastHit = G.time;
  const armor = target.kind === 'building' ? 'building' : (target.def.armor || 'inf');
  const mult = (ARMOR_MOD[weapon] && ARMOR_MOD[weapon][armor]) || 1;
  const applied = amount * mult;
  target.hp -= applied;
  target.hitFlash = 0.13;
  // Directional subsystem damage is part of the real hit pipeline, not an HP-only visual.
  if (target.kind === 'unit' && target.def.armor === 'veh' && (target.def.turret || target.def.speed > 0)) {
    if (!target.damageZones) target.damageZones = { tracks: target.maxHp * 0.28, turret: target.def.turret ? target.maxHp * 0.3 : 0 };
    if (attacker && Number.isFinite(attacker.x) && Number.isFinite(attacker.y)) {
      const incoming = Math.atan2(attacker.y - target.y, attacker.x - target.x);
      const relative = Math.atan2(Math.sin(incoming - (target.facing || 0)), Math.cos(incoming - (target.facing || 0)));
      const zone = Math.abs(Math.sin(relative)) > 0.72 ? 'tracks' : (target.def.turret ? 'turret' : 'tracks');
      if (target.damageZones[zone] > 0) target.damageZones[zone] = Math.max(0, target.damageZones[zone] - applied);
      target.tracksDisabled = target.damageZones.tracks <= 0;
      target.turretDisabled = !!target.def.turret && target.damageZones.turret <= 0;
      target.mobilityFactor = target.tracksDisabled ? 0 : target.damageZones.tracks < target.maxHp * 0.14 ? 0.55 : 1;
      target.weaponFactor = target.turretDisabled ? 0 : target.damageZones.turret < target.maxHp * 0.15 ? 2.2 : target.damageZones.turret < target.maxHp * 0.24 ? 1.45 : 1;
    }
  }
  if (target.kind === 'building' && !target.constructing && target.hp < target.maxHp * 0.5 && Math.random() < 0.35) {
    smokePuff(target.cx + rand(-target.w * 0.3, target.w * 0.3), target.cy + rand(-target.h * 0.3, target.h * 0.3), 1, true);
  }
  if (target.hp <= 0) {
    killEntity(target, attacker);
    return;
  }
  // ответный огонь для юнитов
  if (target.kind === 'unit' && attacker && attacker.hp > 0 && target.def.range &&
      target.order.kind === 'idle' && target.side !== 'player' && rangeTo(target, attacker) < target.def.sight * 1.1) {
    target.targetId = attacker.id;
    target.order = { kind: 'attack', targetId: attacker.id };
    target.path = null;
  }
}

function killEntity(e, attacker) {
  if (e.dead) return;
  e.dead = true;
  if (e.kind === 'unit') {
    const pal = PAL[e.side];
    if (e.def.harvester) {
      wreckDecal(e.x, e.y, e.side, e.facing);
      boom(e.x, e.y, 0.8, 'shell');
      smokePuff(e.x, e.y, 1.4, true);
    } else if (e.def.armor === 'veh') {
      wreckDecal(e.x, e.y, e.side, e.facing);
      boom(e.x, e.y, e.r > 21 ? 1.5 : 1.2, 'shell');
      G.smolders.push({ x: e.x, y: e.y, t: rand(4, 8), timer: 0, dark: true, size: 1.2 });
    } else {
      corpseDecal(e.x, e.y, e.side);
      sparks(e.x, e.y, 4, '#c9b48a');
      smokePuff(e.x, e.y, 0.5);
    }
    sfxAt('explode', e.x, e.y);
    if (e.side === 'player') G.stats.losses++;
    else G.stats.kills++;
    if (e.side === 'player') notify(`Потерян: ${e.def.name}`, 'warn');
  } else if (e.kind === 'building') {
    rubbleDecal(e);
    boom(e.cx, e.cy, 2.4, 'big');
    G.smolders.push({ x: e.cx, y: e.cy, t: rand(8, 14), timer: 0, dark: true, size: 2.2 });
    markWorldRect(e.x + 5, e.y + 5, e.w - 10, e.h - 10, 0);
    sfxAt('bigexplode', e.cx, e.cy);
    G.shake = Math.max(G.shake, 10);
    if (e.side === 'player') { notify(`Уничтожено: ${e.def.name}!`, 'warn'); G.stats.losses++; }
    else { notify(`База противника: ${e.def.name} уничтожен`, 'good'); G.stats.kills++; }
  }
  if (G.selection.includes(e.id)) G.selection = G.selection.filter(id => id !== e.id);
}

/* ── взрывы и снаряды ────────────────────────────────────── */
function boom(x, y, scale = 1, kind = 'shell') {
  const big = kind === 'big' || scale > 1.8;
  const q = 0.5 + 0.5 * (G.quality || 1);
  addParticle({ type: 'flash', x, y, size: 18 * scale, grow: 34 * scale, life: 0.16, maxLife: 0.16 });
  const fireN = Math.max(3, Math.round((9 + 8 * scale) * q));
  for (let i = 0; i < fireN; i++) {
    const a = rand(0, TAU), sp = rand(18, 120) * scale;
    addParticle({
      type: 'fire', x: x + rand(-6, 6), y: y + rand(-6, 6),
      vx: Math.cos(a) * sp * 0.35, vy: Math.sin(a) * sp * 0.35 - rand(0, 26),
      size: rand(5, 15) * Math.min(scale, 2.2), grow: rand(10, 34),
      life: rand(0.25, 0.65), maxLife: 0.65
    });
  }
  // тёмное ядро и светлая шапка дыма
  for (let i = 0; i < Math.max(2, Math.round((4 + 3 * scale) * q)); i++) smokePuff(x + rand(-8, 8), y + rand(-8, 8), 1.05 + scale * 0.5, true);
  for (let i = 0; i < Math.max(2, Math.round((5 + 4 * scale) * q)); i++) smokePuff(x, y, 0.8 + scale * 0.45, false);
  // пылевое облако, расползающееся по земле
  const dustN = Math.max(3, Math.round((10 + 8 * scale) * q));
  for (let i = 0; i < dustN; i++) {
    const a = rand(0, TAU), sp = rand(20, 95) * Math.min(scale, 2);
    addParticle({
      type: 'dust', x: x + rand(-9, 9), y: y + rand(-6, 6),
      vx: Math.cos(a) * sp, vy: Math.sin(a) * sp * 0.5 - rand(2, 10),
      size: rand(7, 16) * Math.min(scale, 1.8), grow: rand(20, 46) * Math.min(scale, 1.6),
      life: rand(0.8, 1.7), maxLife: 1.7, color: 'rgba(178,150,108,'
    });
  }
  // искры и угольки
  sparks(x, y, Math.max(2, Math.round((5 + 6 * scale) * q)), '#ffb45a');
  for (let i = 0; i < Math.max(1, Math.round((3 + 4 * scale) * q)); i++) {
    const a = rand(0, TAU), sp = rand(50, 190) * scale;
    addParticle({
      type: 'spark', x, y, vx: Math.cos(a) * sp, vy: Math.sin(a) * sp - rand(40, 120),
      size: rand(1.2, 2.6), life: rand(0.3, 0.7), maxLife: 0.7, color: '#ff8a3c', grav: 260
    });
  }
  for (let i = 0; i < Math.max(1, Math.round((3 + 4 * scale) * q)); i++) {
    const a = rand(0, TAU), sp = rand(60, 220) * scale;
    addParticle({
      type: 'debris', x, y, vx: Math.cos(a) * sp, vy: Math.sin(a) * sp - rand(40, 140),
      size: rand(1.5, 4) * Math.min(scale, 2), life: rand(0.4, 0.9), maxLife: 0.9,
      grav: 420, rot: rand(0, TAU), spin: rand(-12, 12)
    });
  }
  // двойная ударная волна
  addParticle({ type: 'ring', x, y, size: 6, grow: 90 * scale, life: 0.42, maxLife: 0.42, lineWidth: 3 * Math.min(scale, 2) });
  if ((G.quality || 1) > 0.62) addParticle({ type: 'ring', x, y, size: 10, grow: 150 * scale, life: 0.68, maxLife: 0.68, lineWidth: 1.6 * Math.min(scale, 2) });
  if (kind !== 'bullet') scorchDecal(x, y, 28 * scale, Math.min(1, 0.5 + scale * 0.2));
  if (big) G.smolders.push({ x, y, t: rand(6, 12), timer: 0, dark: true, size: 1.6 });
  G.shake = Math.max(G.shake, Math.min(14, 3.4 * scale));
  sfxAt(kind === 'big' ? 'bigexplode' : 'explode', x, y);
}

function spawnProjectile(shooter, target, wx, wy, weaponType) {
  let kind = 'bullet';
  if (shooter.kind === 'building') kind = shooter.def.weapon.proj || 'shell';
  else if (shooter.def.proj) kind = shooter.def.proj;
  const speed = kind === 'bullet' ? 2100 : kind === 'rocket' ? 420 : kind === 'flame' ? 360 : 760;
  const defDmg = shooter.kind === 'building' ? shooter.def.weapon.dmg : shooter.def.dmg;
  const splash = shooter.kind === 'building' ? (shooter.def.weapon.splash || 0) : (shooter.def.splash || 0);
  const armorType = shooter.kind === 'building'
    ? (kind === 'bullet' ? 'bullet' : kind === 'rocket' ? 'rocket' : 'turret')
    : (kind === 'flame' ? 'shell' : kind);
  const origin3d = { x: wx, y: wy, z: shooter.kind === 'building' ? 38 : (shooter.def.alt || 0) + 24 };
  if (shooter.kind === 'unit' && shooter.def.flying) wy -= shooter.def.alt || 0;
  const tLift = target.kind === 'unit' && target.def.flying ? (target.def.alt || 0) : 0;
  const accuracyPenalty = shooter.kind === 'unit' && shooter.def.turret && shooter.damageZones && shooter.damageZones.turret < shooter.maxHp * 0.24 ? 34 : 0;
  const aimX = entCX(target) + (accuracyPenalty ? rand(-accuracyPenalty, accuracyPenalty) : 0);
  const aimY = entCY(target) - tLift + (accuracyPenalty ? rand(-accuracyPenalty, accuracyPenalty) : 0);
  G.projectiles.push({
    origin3d, distance3d: Math.max(1, dist(wx, wy, entCX(target), entCY(target) - tLift)),
    visual: (shooter.def.visual || shooter.type) === 'artillery' ? 'artillery' : ((shooter.def.visual || shooter.type) === 'plane' || (shooter.def.visual || shooter.type) === 'stratos_bomber') ? 'bomb' : kind,
    kind, side: shooter.side, x: wx, y: wy, px: wx, py: wy,
    tx: aimX, ty: aimY, targetId: target.id,
    speed, dmg: defDmg, splash, life: 3,
    weapon: armorType,
    angle: 0, trail: 0, shooter: shooter.id
  });
}

function impactProjectile(p) {
  const target = byId(p.targetId);
  if (p.kind === 'bullet') {
    if (target && !target.dead) {
      damage(target, p.dmg, byId(p.shooter), 'bullet');
      sparks(p.x, p.y, 3, '#ffe6a8');
      sfxAt('hit', p.x, p.y);
    }
  } else {
    const big = p.kind === 'rocket' ? 1.15 : 0.8;
    if (p.kind === 'flame') sparks(p.x, p.y, 14, '#ff8b32');
    boom(p.x, p.y, big * (p.splash ? 1.1 : 0.8), 'shell');
    if (target && !target.dead) damage(target, p.dmg, byId(p.shooter), p.weapon);
    if (p.splash) {
      for (const e of G.entities) {
        if (e.dead || e.side === p.side || e.side === 'neutral' || e.kind === 'pile') continue;
        if (dist(p.x, p.y, entCX(e), entCY(e)) < p.splash + entRadius(e) * 0.4) {
          damage(e, p.dmg * 0.5, byId(p.shooter), p.weapon);
        }
      }
    }
  }
}

/* ── пути и приказы ──────────────────────────────────────── */
function setUnitPath(u, x, y, pad) {
  u.stuck = 0; u.lastX = u.x; u.lastY = u.y;
  if (u.def.flying) {
    u.path = [{ x: clamp(x, 20, WORLD_W - 20), y: clamp(y, 20, WORLD_H - 20) }];
    u.pathI = 0;
    u.stuck = 0;
    return;
  }
  u.path = findPath(u.x, u.y, x, y, pad != null ? pad : u.pad);
  u.pathI = 0;
  u.stuck = 0;
}

function followPath(u, dt) {
  if (!u.path || u.pathI >= u.path.length) { u.moving = false; return false; }
  let p = u.path[u.pathI];
  let d = dist(u.x, u.y, p.x, p.y);
  const last = u.pathI === u.path.length - 1;
  if (d < (last ? 7 : 15)) {
    u.pathI++;
    if (u.pathI >= u.path.length) { u.path = null; u.moving = false; return false; }
    p = u.path[u.pathI]; d = dist(u.x, u.y, p.x, p.y);
  }
  if (d > 0.01) {
    const ang = Math.atan2(p.y - u.y, p.x - u.x);
    const step = Math.min(u.speed * (u.mobilityFactor == null ? 1 : u.mobilityFactor) * dt, d);
    u.x += Math.cos(ang) * step;
    u.y += Math.sin(ang) * step;
    u.facing = angleLerp(u.facing, ang, clamp(dt * 9, 0, 1));
    u.walk += step * (u.def.harvester ? 0.1 : 0.16);
    u.moving = true;
    if (u.def.flying) {
      u.dustT -= dt;
      if (u.dustT <= 0) {
        u.dustT = 0.09;
        const ex = u.x - Math.cos(u.facing) * 16;
        const ey = u.y - Math.sin(u.facing) * 16;
        smokePuff(ex, ey, 0.2, true);
      }
    } else if (u.def.harvester || u.def.armor === 'veh') {
      u.dustT -= dt;
      if (u.dustT <= 0) {
        u.dustT = u.def.harvester ? 0.08 : u.r > 21 ? 0.11 : 0.15;
        dust(u.x - Math.cos(u.facing) * 12, u.y - Math.sin(u.facing) * 12, u.def.harvester ? 1.2 : u.r > 21 ? 0.95 : 0.68);
        trackDecal(u);
        // выхлоп двигателя
        u.exhaustT -= dt;
        if (u.exhaustT <= 0) {
          u.exhaustT = rand(0.35, 0.8);
          const ex = u.x - Math.cos(u.facing) * (u.def.harvester ? 16 : 20);
          const ey = u.y - Math.sin(u.facing) * (u.def.harvester ? 16 : 20);
          smokePuff(ex, ey, 0.24, true);
        }
      }
    } else {
      // пыль из-под шагов пехоты
      u.dustT -= dt;
      if (u.dustT <= 0) {
        u.dustT = 0.34;
        dust(u.x - Math.cos(u.facing) * 5, u.y - Math.sin(u.facing) * 5, 0.24);
      }
    }
  }
  // застревание
  u.stuck += dt;
  if (u.stuck > 1.4) {
    const moved = dist(u.x, u.y, u.lastX, u.lastY);
    if (moved < 8) {
      u.path = null; u.moving = false;
      if (u.order.kind === 'move' || u.order.kind === 'attackmove' || u.order.kind === 'attack') {
        u.order = { kind: 'idle' };
      }
    }
    u.stuck = 0; u.lastX = u.x; u.lastY = u.y;
  }
  return true;
}

function acquireTarget(u, range, preferUnits = true) {
  if (u.def.antiAir) {
    const air = G.entities.filter(e => !e.dead && e.side !== u.side && e.kind === 'unit' && e.def.flying && rangeTo(u, e) <= range);
    if (air.length) return air.sort((a, b) => rangeTo(u, a) - rangeTo(u, b))[0];
  }
  let best = null, bestScore = Infinity;
  for (const e of G.entities) {
    if (e.dead || e.side === u.side || e.side === 'neutral' || e.kind === 'pile') continue;
    const d = rangeTo(u, e);
    if (d > range) continue;
    let score = d;
    if (preferUnits && e.kind === 'unit') score -= 55;
    if (e.kind === 'building') score += 40;
    if (score < bestScore) { bestScore = score; best = e; }
  }
  return best;
}

function fireWeapon(u, target) {
  if (u.cooldown > 0 || u.stunned > 0 || u.turretDisabled) return;
  const range = u.kind === 'building' ? u.def.weapon.range : u.def.range;
  if (!range) return;
  const d = rangeTo(u, target);
  if (d > range) return;
  const cx = entCX(target), cy = entCY(target);
  const ang = Math.atan2(cy - entCY(u), cx - entCX(u));
  if (u.kind === 'building') {
    u.turret = angleLerp(u.turret, ang, 0.4);
    u.cooldown = u.def.weapon.rof * (G.sides[u.side].lowPower ? 1.7 : 1);
  } else {
    u.turret = angleLerp(u.turret, ang, 0.55);
    u.facing = u.def.turret ? u.facing : angleLerp(u.facing, ang, 0.5);
    u.cooldown = u.def.rof * (u.weaponFactor || 1);
  }
  let mx = u.x, my = u.y;
  if (u.kind === 'building') {
    mx = u.cx + Math.cos(u.turret) * (u.w * 0.32);
    my = u.cy + Math.sin(u.turret) * (u.w * 0.32);
  } else if (u.def.turret) {
    const len = u.def.barrel || 30;
    mx = u.x + Math.cos(u.turret) * len; my = u.y + Math.sin(u.turret) * len;
  } else if (u.def.barrel) {
    mx = u.x + Math.cos(u.facing) * u.def.barrel; my = u.y + Math.sin(u.facing) * u.def.barrel;
  } else if (u.type === 'scout') {
    mx = u.x + Math.cos(u.turret) * 26; my = u.y + Math.sin(u.turret) * 26;
  } else if (u.type === 'rpg') {
    mx = u.x + Math.cos(u.facing) * 14; my = u.y + Math.sin(u.facing) * 14;
  } else {
    mx = u.x + Math.cos(u.facing) * 15; my = u.y + Math.sin(u.facing) * 15;
  }
  u.muzzle = 0.075;
  u.recoil = 0.14;
  const weapon = u.kind === 'building' ? u.def.weapon : u.def;
  if (weapon.shock) {
    damage(target, weapon.dmg, u, 'turret');
    if (target.kind === 'unit' && !target.dead) target.stunned = Math.max(target.stunned || 0, weapon.shock);
    G.shockArcs.push({ x: mx, y: my, tx: entCX(target), ty: entCY(target) - (target.def.flying ? target.def.alt : 0), worldTY: entCY(target), sourceZ: u.kind === 'building' ? 75 : 28, targetZ: (target.def.alt || 0) + 16, life: 0.22 });
    sparks(entCX(target), entCY(target), 8, '#91eeff');
    sfxAt('hit', mx, my);
    return;
  }
  if (weapon.proj === 'rail') {
    damage(target, weapon.dmg, u, 'shell');
    G.shockArcs.push({ kind: 'rail', x: mx, y: my, tx: entCX(target), ty: entCY(target)-(target.def.alt||0), worldTY: entCY(target), sourceZ: 29, targetZ: (target.def.alt||0)+16, life: .16 });
    sparks(entCX(target), entCY(target), 10, '#ddbbff');
    sfxAt('cannon', mx, my); return;
  }
  spawnProjectile(u, target, mx, my);
  const projType = u.kind === 'building' ? (u.def.weapon.proj || 'shell') : (u.def.proj || 'shell');
  if (projType === 'bullet') {
    sfxAt('rifle', u.x, u.y);
    // выброс стреляной гильзы
    const ej = ang + Math.PI / 2 + rand(-0.5, 0.5);
    addParticle({
      type: 'casing', x: mx, y: my,
      vx: Math.cos(ej) * rand(30, 70) - Math.cos(ang) * rand(0, 18),
      vy: Math.sin(ej) * rand(30, 70) - Math.sin(ang) * rand(0, 18) - rand(10, 40),
      size: rand(1.6, 2.4), life: rand(0.5, 0.9), maxLife: 0.9,
      grav: 460, rot: rand(0, TAU), spin: rand(-20, 20)
    });
  }
  else if (projType === 'rocket') sfxAt('rocket', u.x, u.y);
  else sfxAt('cannon', u.x, u.y);
  // пороховой дым из ствола
  if (projType !== 'bullet') {
    smokePuff(mx + Math.cos(ang) * 6, my + Math.sin(ang) * 6, projType === 'rocket' ? 0.5 : 0.38, projType === 'rocket');
  }
  // отдача
  if (u.kind !== 'building') {
    u.x -= Math.cos(u.facing) * 1.6; u.y -= Math.sin(u.facing) * 1.6;
  }
}

function stopUnits(list) {
  for (const u of list) {
    if (u.kind !== 'unit') continue;
    u.order = { kind: 'idle' };
    u.path = null; u.pathI = 0; u.targetId = 0; u.moving = false; u.stuck = 0; u.lastX = u.x; u.lastY = u.y;
  }
  Sound.fx('ui');
}

function formationOffsets(n, spacing = 32) {
  const cols = Math.max(1, Math.ceil(Math.sqrt(n)));
  const rows = Math.ceil(n / cols);
  const out = [];
  for (let i = 0; i < n; i++) {
    const c = i % cols, r = (i / cols) | 0;
    out.push({ x: (c - (cols - 1) / 2) * spacing, y: (r - (rows - 1) / 2) * spacing });
  }
  return out;
}

function issueMove(list, wx, wy, attackMove = false) {
  const units = list.filter(u => u.kind === 'unit');
  if (!units.length) return;
  const offs = formationOffsets(units.length, units.length > 20 ? 34 : 30);
  units.forEach((u, i) => {
    let tx = clamp(wx + offs[i].x, 30, WORLD_W - 30);
    let ty = clamp(wy + offs[i].y, 30, WORLD_H - 30);
    if (isBlockedWorld(tx, ty)) {
      const nf = nearestFreeCell(cellCol(tx), cellRow(ty));
      if (nf) { tx = nf.c * TILE + TILE / 2; ty = nf.r * TILE + TILE / 2; }
    }
    u.order = { kind: attackMove ? 'attackmove' : 'move', x: tx, y: ty };
    u.targetId = 0;
    setUnitPath(u, tx, ty, u.pad);
  });
  G.markers.push({ x: wx, y: wy, t: 0.6, type: attackMove ? 'attack' : 'move' });
}

function issueAttack(list, target) {
  if (!target) return;
  for (const u of list) {
    if (u.kind !== 'unit' || u.def.harvester) continue;
    u.order = { kind: 'attack', targetId: target.id };
    u.targetId = target.id;
    u.path = null;
  }
  G.markers.push({ x: entCX(target), y: entCY(target), t: 0.6, type: 'attack' });
}

function issueGather(list, pile) {
  for (const u of list) {
    if (u.kind !== 'unit' || !u.def.harvester) continue;
    u.order = { kind: 'gather', pileId: pile.id };
    u.targetId = 0;
    u.gatherT = 0;
    setUnitPath(u, pile.x, pile.y, 14);
  }
}

function commandMove(wx, wy, attackMove) {
  const sel = G.selection.map(byId).filter(e => e && e.kind === 'unit' && !e.dead);
  if (!sel.length) return;
  const target = entityAt(wx, wy, null);
  const enemies = target && target.side !== sel[0].side && target.side !== 'neutral' ? target : null;
  let pile = null, pileD = Infinity;
  for (const p of G.piles) {
    if (p.dead || p.amount <= 0) continue;
    const d = dist(wx, wy, p.x, p.y);
    if (d < p.r + 14 && d < pileD) { pileD = d; pile = p; }
  }
  if (enemies && !attackMove) {
    issueAttack(sel, enemies);
    return;
  }
  if (pile && sel.some(u => u.def.harvester)) {
    const hs = sel.filter(u => u.def.harvester);
    issueGather(hs, pile);
    const others = sel.filter(u => !u.def.harvester);
    if (others.length) issueMove(others, wx, wy, attackMove);
    return;
  }
  issueMove(sel, wx, wy, attackMove);
}

function entityAt(wx, wy, filter) {
  if (window.RTS3D && window.RTS3D.active) return window.RTS3D.entityAt(wx, wy, filter);
  let best = null, bestD = Infinity;
  for (const e of G.entities) {
    if (e.dead || e.kind === 'pile') continue;
    if (filter && !filter(e)) continue;
    let d;
    if (e.kind === 'building') {
      if (pointInRect(wx, wy, e.x, e.y, e.w, e.h)) d = 0;
      else {
        const nx = clamp(wx, e.x, e.x + e.w), ny = clamp(wy, e.y, e.y + e.h);
        d = dist(wx, wy, nx, ny);
      }
      if (d > 6) continue;
    } else {
      const ey = e.def.flying ? e.y - (e.def.alt || 0) : e.y;
      d = dist(wx, wy, e.x, ey);
      if (d > Math.max(14, e.r + 6)) continue;
    }
    if (d < bestD) { bestD = d; best = e; }
  }
  return best;
}

/* ── производство ────────────────────────────────────────── */
function prodFactor(side) { return (G.sides[side].lowPower ? 0.45 : 1) * (G.research[side].logistics ? 1.2 : 1); }

function findProducer(side, cat) {
  let best = null, bestScore = Infinity;
  for (const b of G.entities) {
    if (b.kind !== 'building' || b.side !== side || b.constructing || b.dead) continue;
    if (b.def.produces !== cat) continue;
    const score = b.queue.length * 1000 + (b.queue[0] ? b.queue[0].t : 0);
    if (score < bestScore) { bestScore = score; best = b; }
  }
  return best;
}

function enqueueUnit(type, side) {
  const def = UNIT_DEFS[type];
  if (!def) return { ok: false, reason: 'Неизвестный юнит' };
  if (def.tech && !G.research[side][def.tech]) return { ok: false, reason: 'Нужно исследование: ' + TECHS[def.tech].name };
  if (G.credits[side] < def.cost) return { ok: false, reason: 'Мало средств' };
  if (unitsOf(side).length >= G.sides[side].cap) return { ok: false, reason: 'Лимит войск' };
  const producer = findProducer(side, def.cat);
  if (!producer) return { ok: false, reason: def.cat === 'inf' ? 'Нужны казармы' : def.cat === 'air' ? 'Нужен арсенал' : 'Нужен завод' };
  if (def.req && !hasBuilding(side, def.req)) {
    return { ok: false, reason: `Нужен: ${(BUILD_DEFS[def.req] && BUILD_DEFS[def.req].name) || def.req}` };
  }
  if (producer.queue.length >= 5) return { ok: false, reason: 'Очередь заполнена' };
  G.credits[side] -= def.cost;
  producer.queue.push({ type, t: 0, total: def.time, cost: def.cost });
  if (side === 'player') Sound.fx('build');
  return { ok: true, producer };
}

function queueInfo(side, type) {
  let count = 0, prog = 0, active = false;
  for (const b of G.entities) {
    if (b.kind !== 'building' || b.side !== side || b.constructing) continue;
    for (let i = 0; i < b.queue.length; i++) {
      if (b.queue[i].type !== type) continue;
      count++;
      if (i === 0) { prog = b.queue[i].t / b.queue[i].total; active = true; }
    }
  }
  return { count, prog, active };
}

function spawnPointFor(b) {
  const baseX = b.x + b.w / 2, baseY = b.y + b.h + 22;
  let x = baseX, y = baseY;
  for (let i = 0; i < 24; i++) {
    const a = (i / 24) * TAU;
    const rad = i === 0 ? 0 : 24 + i * 3.2;
    x = baseX + Math.cos(a) * rad;
    y = baseY + Math.sin(a) * rad * 0.7;
    if (!isBlockedWorld(x, y) && !G.entities.some(e => e.kind === 'unit' && dist2(e.x, e.y, x, y) < 24 * 24)) break;
  }
  return { x: clamp(x, 24, WORLD_W - 24), y: clamp(y, 24, WORLD_H - 24) };
}

/* ── обновление ──────────────────────────────────────────── */
function updateBuildings(dt) {
  for (const b of G.entities) {
    if (b.kind !== 'building' || b.dead) continue;
    b.hitFlash = Math.max(0, b.hitFlash - dt);
    b.radar += dt * 0.8;
    if (b.constructing) {
      b.progress += (dt / Math.max(0.5, b.def.time)) * prodFactor(b.side);
      b.spawnBlink -= dt;
      if (b.spawnBlink <= 0) {
        b.spawnBlink = 0.35;
        sparks(b.x + rand(10, b.w - 10), b.y + rand(10, b.h - 10), 2, '#ffd88a');
        dust(b.cx + rand(-b.w * 0.3, b.w * 0.3), b.cy + rand(-b.h * 0.3, b.h * 0.3), 0.6);
      }
      if (b.progress >= 1) {
        b.progress = 1; b.constructing = false;
        boom(b.cx, b.cy, 0.55, 'bullet');
        sfxAt('done', b.cx, b.cy);
        if (b.side === 'player') notify(`Построено: ${b.def.name}`, 'good');
        recalcPower();
      }
      continue;
    }
    if (b.def.produces && b.queue.length) {
      const q = b.queue[0];
      q.t += dt * prodFactor(b.side) * (doctrine(b.side) === 'armor' && b.def.produces === 'veh' ? 1 / 0.85 : 1);
      if (q.t >= q.total) {
        const sp = spawnPointFor(b);
        const u = spawnUnit(q.type, b.side, sp.x, sp.y, { facing: Math.PI / 2 });
        if (u) {
          if (b.rally) {
            u.order = { kind: 'move', x: b.rally.x, y: b.rally.y };
            u.targetId = 0;
            setUnitPath(u, b.rally.x, b.rally.y, u.pad);
          }
          if (b.side === 'player') {
            Sound.fx('done');
            if (u.def.harvester) notify('Харвестер готов к работе', 'good');
          }
        } else if (b.side === 'player') {
          notify('Лимит войск: юнит не размещён', 'warn');
        }
        b.queue.shift();
      }
    }
    if (b.def.weapon) {
      b.cooldown -= dt;
      let target = b.aimId ? byId(b.aimId) : null;
      if (!target || target.dead || rangeTo(b, target) > b.def.weapon.range) {
        target = null;
        let best = Infinity;
        for (const e of G.entities) {
          if (e.dead || e.side === b.side || e.side === 'neutral') continue;
          const d = Math.hypot(entCX(e) - b.cx, entCY(e) - b.cy);
          if (d < b.def.weapon.range && d < best) { best = d; target = e; }
        }
        b.aimId = target ? target.id : 0;
      }
      if (target) {
        const ang = Math.atan2(entCY(target) - b.cy, entCX(target) - b.cx);
        b.turret = angleLerp(b.turret, ang, clamp(dt * 4, 0, 1));
        if (Math.abs(angDiff(b.turret, ang)) < 0.3 && b.cooldown <= 0) {
          fireWeapon(b, target);
        }
      }
      if (b.muzzle) b.muzzle = Math.max(0, b.muzzle - dt);
    }
    if (b.def.repair) updateRepairBay(b, dt);
    // дым от повреждений
    if (b.hp < b.maxHp * 0.55) {
      b.fx -= dt;
      if (b.fx <= 0) {
        b.fx = b.hp < b.maxHp * 0.25 ? 0.12 : 0.3;
        const px = b.cx + rand(-b.w * 0.28, b.w * 0.28);
        const py = b.cy + rand(-b.h * 0.28, b.h * 0.28);
        if (b.hp < b.maxHp * 0.25 && Math.random() < 0.5) {
          addParticle({
            type: 'fire', x: px, y: py, vx: rand(-6, 6), vy: rand(-22, -8),
            size: rand(3, 8), grow: 5, life: rand(0.3, 0.7), maxLife: 0.7
          });
          if (Math.random() < 0.3) smokePuff(px, py, 0.8, true);
        } else smokePuff(px, py, 1.2, true);
      }
    }
  }
}

function updateUnit(u, dt) {
  u.hitFlash = Math.max(0, u.hitFlash - dt);
  u.muzzle = Math.max(0, u.muzzle - dt);
  u.recoil = Math.max(0, u.recoil - dt);
  u.cooldown = Math.max(0, u.cooldown - dt);
  u.think -= dt;
  if (u.think <= 0) u.think = rand(0.15, 0.35);

  if (u.stunned > 0) { u.stunned = Math.max(0, u.stunned - dt); u.moving = false; return; }
  if (G.research[u.side].nanites && G.time - u.lastHit > 8) u.hp = Math.min(u.maxHp, u.hp + u.maxHp * 0.01 * dt);
  if (u.type === 'hacker') { updateHacker(u, dt); return; }

  const isHarv = !!u.def.harvester;
  const target = u.targetId ? byId(u.targetId) : null;

  /* цель по приказу */
  if (u.order.kind === 'attack') {
    let t = u.order.targetId ? byId(u.order.targetId) : null;
    if (!t || t.dead) { u.order = { kind: 'idle' }; u.targetId = 0; u.path = null; }
    else {
      u.targetId = t.id;
      const d = rangeTo(u, t);
      if (d <= u.def.range * 0.98) {
        u.path = null; u.moving = false;
        if (!u.turretDisabled) u.turret = angleLerp(u.turret, Math.atan2(entCY(t) - u.y, entCX(t) - u.x), clamp(dt * 5, 0, 1));
        fireWeapon(u, t);
      } else {
        u.repath -= dt;
        if (u.repath <= 0 || !u.path) {
          u.repath = 1.1;
          const off = u.def.range * 0.82;
          const ang = Math.atan2(u.y - entCY(t), u.x - entCX(t));
          let tx = entCX(t) + Math.cos(ang) * off;
          let ty = entCY(t) + Math.sin(ang) * off;
          if (t.kind === 'building') {
            tx = clamp(entCX(t) + Math.cos(ang) * (Math.max(t.w, t.h) * 0.5 + u.def.range * 0.7), 20, WORLD_W - 20);
            ty = clamp(entCY(t) + Math.sin(ang) * (Math.max(t.w, t.h) * 0.5 + u.def.range * 0.7), 20, WORLD_H - 20);
          }
          setUnitPath(u, tx, ty, u.pad);
        }
        followPath(u, dt);
      }
    }
  }

  /* приказы движения */
  else if (u.order.kind === 'move' || u.order.kind === 'attackmove') {
    const arrive = !followPath(u, dt);
    if (arrive) { u.order = { kind: 'idle' }; }
    else if (u.order.kind === 'attackmove' && u.think <= 0.02) {
      const t = acquireTarget(u, Math.min(u.def.sight || 300, u.def.range + 90), true);
      if (t && rangeTo(u, t) <= u.def.range) {
        u.order = { kind: 'attack', targetId: t.id };
        u.targetId = t.id;
      }
    }
  }

  /* харвестер */
  else if (u.order.kind === 'gather') {
    const pile = u.order.pileId ? byId(u.order.pileId) : null;
    if (!pile || pile.dead || pile.amount <= 0) {
      if (u.carry > 0) { startReturn(u); }
      else u.order = { kind: 'idle' };
    } else {
      const d = Math.hypot(u.x - pile.x, u.y - pile.y);
      if (u.carry >= u.def.capacity) { startReturn(u); }
      else if (d < pile.r + 30) {
        u.path = null; u.moving = false;
        u.facing = angleLerp(u.facing, Math.atan2(pile.y - u.y, pile.x - u.x), clamp(dt * 6, 0, 1));
        u.gatherT += dt;
        u.dustT -= dt;
        if (u.dustT <= 0) { u.dustT = 0.11; dust(pile.x + rand(-18, 18), pile.y + rand(-14, 14), 0.7); }
        if (u.gatherT >= u.def.gatherTime) {
          const take = Math.min(u.def.capacity - u.carry, pile.amount);
          u.carry += take;
          pile.amount -= take;
          u.gatherT = 0;
          sfxAt('deposit', u.x, u.y);
          if (pile.amount <= 0) {
            pile.dead = true;
            G.piles = G.piles.filter(p => p !== pile);
            G.entities = G.entities.filter(p => p !== pile);
            notify('Месторождение истощено', 'warn');
          }
          if (u.carry >= u.def.capacity || pile.amount <= 0) startReturn(u);
          else { u.order = { kind: 'gather', pileId: pile.id }; }
        }
      } else {
        if (!u.path) setUnitPath(u, pile.x, pile.y, 14);
        followPath(u, dt);
      }
    }
  }

  else if (u.order.kind === 'return') {
    const drop = u.order.dropId ? byId(u.order.dropId) : findDropoff(u.side, u.x, u.y);
    if (!drop || drop.dead) {
      const other = findDropoff(u.side, u.x, u.y);
      if (other) { u.order.dropId = other.id; setDropPath(u, other); }
      else { u.order = { kind: 'idle' }; u.path = null; }
    } else {
      const d = rangeTo(u, drop);
      if (d < 26) {
        if (u.carry > 0) {
          const amount = u.carry;
          G.credits[u.side] += amount;
          u.carry = 0;
          if (u.side === 'player') {
            G.stats.gathered += amount;
            addFloat(u.x, u.y - 18, '+' + fmtNum(amount), '#d9f3a2');
          }
          sfxAt('deposit', u.x, u.y);
          dust(u.x, u.y, 1);
        }
        const next = nearestPile(u.x, u.y, u.side);
        if (next) {
          u.order = { kind: 'gather', pileId: next.id };
          u.gatherT = 0;
          setUnitPath(u, next.x, next.y, 14);
        } else {
          u.order = { kind: 'idle' };
          u.path = null;
        }
      } else {
        if (!u.path || u.order.repath == null) { /* keep */ }
        u.repath -= dt;
        if (!u.path || u.repath <= 0) { u.repath = 1.3; setDropPath(u, drop); }
        followPath(u, dt);
      }
    }
  }

  /* бездействие */
  if (u.order.kind === 'idle') {
    if (isHarv) {
      if (u.carry > 0) startReturn(u);
      else {
        const p = nearestPile(u.x, u.y, u.side);
        if (p) { u.order = { kind: 'gather', pileId: p.id }; setUnitPath(u, p.x, p.y, 14); }
      }
    } else {
      // автоатака в радиусе
      const t = acquireTarget(u, u.def.range + 24, true);
      if (t) {
        u.targetId = t.id;
        if (rangeTo(u, t) <= u.def.range) {
          if (!u.turretDisabled) u.turret = angleLerp(u.turret, Math.atan2(entCY(t) - u.y, entCX(t) - u.x), clamp(dt * 5, 0, 1));
          if (!u.def.turret) u.facing = angleLerp(u.facing, Math.atan2(entCY(t) - u.y, entCX(t) - u.x), clamp(dt * 5, 0, 1));
          fireWeapon(u, t);
        } else if (u.side !== 'player' && u.def.range > 200) {
          // танк/РПГ преследуют в пределах видимости
          u.order = { kind: 'attack', targetId: t.id };
        }
      }
    }
  } else if (!isHarv) {
    // стрельба по цели в движении (для танков и пехоты)
    const t = u.targetId ? byId(u.targetId) : null;
    if (t && !t.dead && u.order.kind === 'move' && rangeTo(u, t) <= u.def.range) {
      fireWeapon(u, t);
    }
  }
  if (u.moving && u.order.kind === 'attack' && target && !target.dead) {
    // башня смотрит на цель
    if (u.def.turret && !u.turretDisabled) u.turret = angleLerp(u.turret, Math.atan2(entCY(target) - u.y, entCX(target) - u.x), clamp(dt * 4, 0, 1));
  }
  if (u.def.turret && !u.turretDisabled && !u.moving && !target) {
    u.turret = angleLerp(u.turret, u.facing, dt * 1.2);
  }
  if (u.type === 'scout' && !target) {
    u.turret = angleLerp(u.turret, u.facing, dt * 3);
  }
}

function updateHacker(u, dt) {
  if (u.order.kind === 'move' || u.order.kind === 'attackmove') {
    if (!followPath(u, dt)) u.order = { kind: 'idle' };
  } else if (u.order.kind === 'attack') {
    u.order = { kind: 'idle' };
    u.path = null;
  }

  if (u.hackMode === 'steal') {
    u.hackT += dt;
    const income = hackerIncome(u) / 5; // payout displayed per five-second cycle
    G.credits[u.side] += income * dt;
    u.hackAcc += income * dt;
    u.hackPulse -= dt;
    if (u.hackPulse <= 0) {
      u.hackPulse = 0.7;
      sparks(u.x + Math.cos(u.facing) * 10, u.y + Math.sin(u.facing) * 6 - 4, 1, '#9ff0ff');
    }
    if (u.hackT >= 1.6) {
      u.hackT = 0;
      const got = Math.max(1, Math.round(u.hackAcc));
      u.hackAcc = 0;
      if (u.side === 'player') addFloat(u.x, u.y - 20, '+$' + fmtNum(got), '#a9f0c0');
    }
  } else if (u.hackMode === 'capture') {
    const t = byId(u.captureTargetId);
    if (!t || t.dead || t.kind !== 'building' || t.side === u.side || t.constructing) {
      if (t && t.captureBy === u.id) { t.captureProgress = 0; t.captureBy = 0; }
      u.hackMode = 'off'; u.captureTargetId = 0; u.captureProgress = 0; u.path = null;
      if (u.side === 'player') { notify('Захват прерван', 'warn'); Sound.fx('deny'); }
      return;
    }
    const d = rangeTo(u, t);
    if (d > hackerRange(u) * 0.49) {
      u.repath -= dt;
      if (!u.path || u.repath <= 0) {
        u.repath = 1.0;
        const ang = Math.atan2(u.y - t.cy, u.x - t.cx);
        const rad = Math.max(t.w, t.h) * 0.5 + 54;
        setUnitPath(u,
          clamp(t.cx + Math.cos(ang) * rad, 20, WORLD_W - 20),
          clamp(t.cy + Math.sin(ang) * rad, 20, WORLD_H - 20), 10);
      }
      followPath(u, dt);
      u.captureProgress = 0;
    } else {
      u.path = null; u.moving = false;
      u.facing = angleLerp(u.facing, Math.atan2(t.cy - u.y, t.cx - u.x), clamp(dt * 5, 0, 1));
      t.captureBy = u.id;
      t.captureProgress = (t.captureProgress || 0) + dt / 7;
      u.captureProgress = t.captureProgress;
      u.hackPulse -= dt;
      if (u.hackPulse <= 0) {
        u.hackPulse = 0.35;
        sparks(t.cx + rand(-t.w * 0.3, t.w * 0.3), t.cy + rand(-t.h * 0.3, t.h * 0.3), 2, '#9ff0ff');
      }
      if (t.captureProgress >= 1) captureBuilding(t, u);
    }
  }
}

function captureBuilding(b, u) {
  if (!b || b.dead) return;
  b.side = u ? u.side : 'player';
  b.def = entityDefinition(b.type, b.side, true);
  b.hp = Math.max(1, Math.round(b.maxHp * 0.4));
  b.maxHp = Math.max(b.maxHp, b.hp);
  b.constructing = false;
  b.progress = 1;
  b.queue = [];
  b.rally = null;
  b.aimId = 0;
  b.captureProgress = 0;
  b.captureBy = 0;
  b.hitFlash = 0;
  recalcPower();
  if (u) {
    u.hackMode = 'off'; u.captureTargetId = 0; u.captureProgress = 0;
    u.path = null; u.order = { kind: 'idle' };
  }
  boom(b.cx, b.cy, 0.75, 'bullet');
  sparks(b.cx, b.cy, 18, '#9ff0ff');
  addFloat(b.cx, b.cy - b.h * 0.35, 'ЗАХВАЧЕНО', '#9ff0ff');
  notify(`Здание захвачено: ${b.def.name}`, 'good');
  Sound.fx('bigexplode');
  Sound.fx('done');
  for (const x of G.entities) {
    if (x.kind === 'unit' && x.side === 'player' && x.hackMode === 'capture' && x.captureTargetId === b.id) {
      x.hackMode = 'off'; x.captureTargetId = 0; x.captureProgress = 0;
    }
  }
}

function startReturn(u) {
  const drop = findDropoff(u.side, u.x, u.y);
  if (!drop) { u.order = { kind: 'idle' }; return; }
  u.order = { kind: 'return', dropId: drop.id };
  u.path = null; u.repath = 0;
  setDropPath(u, drop);
}

function setDropPath(u, drop) {
  const cx = drop.x + drop.w / 2, cy = drop.y + drop.h / 2;
  const ang = Math.atan2(u.y - cy, u.x - cx);
  const rad = Math.max(drop.w, drop.h) * 0.5 + 34;
  let tx = cx + Math.cos(ang) * rad, ty = cy + Math.sin(ang) * rad;
  const nf = nearestFreeCell(cellCol(tx), cellRow(ty));
  if (nf) { tx = nf.c * TILE + TILE / 2; ty = nf.r * TILE + TILE / 2; }
  setUnitPath(u, tx, ty, 14);
}

function findDropoff(side, x, y) {
  let best = null, bd = Infinity;
  for (const b of G.entities) {
    if (b.kind !== 'building' || b.side !== side || b.constructing || b.dead || !b.def.dropoff) continue;
    const d = dist(x, y, b.x + b.w / 2, b.y + b.h / 2);
    if (d < bd) { bd = d; best = b; }
  }
  return best;
}

function nearestPile(x, y, side) {
  let best = null, bd = Infinity;
  for (const p of G.piles) {
    if (p.dead || p.amount <= 0) continue;
    const d = dist(x, y, p.x, p.y);
    if (d < bd) { bd = d; best = p; }
  }
  return best;
}

const NUKE_CD = 90;
const NUKE_RADIUS = 300;
const NUKE_DMG = 950;

function updateNukes(dt) {
  for (const b of G.entities) {
    if (b.kind === 'building' && b.def.nuke && b.nukeCd > 0) b.nukeCd = Math.max(0, b.nukeCd - dt);
  }
  for (const s of G.nukeStrikes) {
    s.t -= dt;
    if (s.t <= 0) { nukeExplode(s.x, s.y, s.side); s.dead = true; }
  }
  G.nukeStrikes = G.nukeStrikes.filter(s => !s.dead);
  for (const c of G.nukeClouds) {
    c.t -= dt;
    if (c.t <= 0) { c.dead = true; continue; }
    c.emit = (c.emit || 0) - dt;
    if (c.emit <= 0) {
      c.emit = 0.16;
      smokePuff(c.x + rand(-26, 26) * c.size, c.y + rand(-20, 10) * c.size, rand(1.2, 2.2) * c.size, true);
      if (Math.random() < 0.3) {
        addParticle({
          type: 'fire', x: c.x + rand(-18, 18) * c.size, y: c.y + rand(-14, 14) * c.size,
          vx: rand(-10, 10), vy: rand(-34, -12), size: rand(4, 10) * c.size,
          grow: 8, life: rand(0.4, 0.9), maxLife: 0.9
        });
      }
    }
  }
  G.nukeClouds = G.nukeClouds.filter(c => !c.dead);
}

function nukeExplode(x, y, side) {
  G.shake = Math.max(G.shake, 28);
  addParticle({ type: 'flash', x, y, size: 180, grow: 520, life: 0.5, maxLife: 0.5 });
  addParticle({ type: 'ring', x, y, size: 24, grow: 520, lineWidth: 10, life: 0.9, maxLife: 0.9 });
  addParticle({ type: 'ring', x, y, size: 10, grow: 300, lineWidth: 6, life: 1.2, maxLife: 1.2 });
  boom(x, y, 3.8, 'big');
  for (let i = 0; i < 26; i++) {
    const a = rand(0, TAU), sp = rand(40, 220);
    addParticle({
      type: 'fire', x: x + rand(-30, 30), y: y + rand(-30, 30),
      vx: Math.cos(a) * sp, vy: Math.sin(a) * sp - rand(10, 60),
      size: rand(8, 26), grow: rand(14, 40), life: rand(0.5, 1.4), maxLife: 1.4
    });
  }
  for (let i = 0; i < 18; i++) {
    addParticle({
      type: 'debris', x, y, vx: rand(-180, 180), vy: rand(-220, 40),
      size: rand(3, 9), grav: 260, rot: rand(0, TAU), spin: rand(-12, 12),
      life: rand(0.6, 1.4), maxLife: 1.4
    });
  }
  G.nukeClouds.push({ x, y, t: 10, max: 10, size: 1.4, emit: 0, seed: Math.random() * TAU });
  G.smolders.push({ x, y, t: 20, timer: 0, dark: true, size: 3.4 });
  G.smolders.push({ x: x + rand(-60, 60), y: y + rand(-50, 50), t: 15, timer: 0, dark: true, size: 2.2 });

  for (const e of G.entities) {
    if (e.dead || e.kind === 'pile' || e.side === side) continue;
    const d = dist(x, y, entCX(e), entCY(e));
    if (d > NUKE_RADIUS + entRadius(e) * 0.4) continue;
    const falloff = 1 - clamp((d - NUKE_RADIUS * 0.4) / (NUKE_RADIUS * 0.6), 0, 0.75);
    damage(e, NUKE_DMG * falloff, null, 'shell');
  }
  Sound.fx('bigexplode');
  Sound.fx('explode');
  if (side === 'player') notify('Ядерный удар нанесён', 'good');
  else notify('ВНИМАНИЕ: ядерный удар противника!', 'warn');
}

function updateProjectiles(dt) {
  for (const p of G.projectiles) {
    p.px = p.x; p.py = p.y;
    const t = byId(p.targetId);
    if (t && !t.dead) {
      p.tx = t.kind === 'building' ? t.x + t.w / 2 : t.x;
      p.ty = t.kind === 'building' ? t.y + t.h / 2 : t.y - (t.def.flying ? (t.def.alt || 0) : 0);
    }
    const d = dist(p.x, p.y, p.tx, p.ty);
    const step = p.speed * dt;
    if (d <= step + 4) {
      p.x = p.tx; p.y = p.ty;
      impactProjectile(p);
      p.dead = true;
    } else {
      const a = Math.atan2(p.ty - p.y, p.tx - p.x);
      p.angle = a;
      p.x += Math.cos(a) * step;
      p.y += Math.sin(a) * step;
      if (p.kind === 'rocket') {
        p.trail -= dt;
        if (p.trail <= 0) {
          p.trail = 0.028;
          p.trailAcc = (p.trailAcc || 0) + 1;
          if (p.trailAcc % 2 === 0) smokePuff(p.x, p.y, 0.42);
          addParticle({ type: 'fire', x: p.x, y: p.y, vx: 0, vy: 0, size: 2.6, grow: -3, life: 0.08, maxLife: 0.08 });
        }
      }
    }
    p.life -= dt;
    if (p.life <= 0) p.dead = true;
  }
  G.projectiles = G.projectiles.filter(p => !p.dead);
}

function updateParticles(dt) {
  for (const p of G.particles) {
    p.life -= dt;
    if (p.life <= 0) continue;
    if (p.vx) p.x += p.vx * dt;
    if (p.vy) p.y += p.vy * dt;
    if (p.grav) p.vy += p.grav * dt;
    if (p.grow) p.size += p.grow * dt;
    if (p.spin) p.rot += p.spin * dt;
    if (p.type === 'smoke' || p.type === 'dust') {
      p.vx *= 0.985; p.vy *= 0.99;
    }
  }
  G.particles = G.particles.filter(p => p.life > 0);

  for (const s of G.smolders) {
    s.t -= dt; s.timer -= dt;
    if (s.timer <= 0) {
      s.timer = rand(0.18, 0.4);
      smokePuff(s.x + rand(-14, 14) * s.size, s.y + rand(-10, 10) * s.size, s.size * 0.7, s.dark);
      if (Math.random() < 0.22) {
        addParticle({ type: 'fire', x: s.x + rand(-10, 10), y: s.y + rand(-8, 8), vx: rand(-4, 4), vy: rand(-16, -6), size: rand(2, 6), grow: 4, life: 0.3, maxLife: 0.3 });
      }
    }
  }
  G.smolders = G.smolders.filter(s => s.t > 0);

  for (const f of G.floats) { f.life -= dt; f.y -= 18 * dt; }
  G.floats = G.floats.filter(f => f.life > 0);

  for (const m of G.markers) m.t -= dt;
  G.markers = G.markers.filter(m => m.t > 0);
  G.shake = Math.max(0, G.shake - dt * 22);
}

function separateUnits() {
  const units = G.entities.filter(e => e.kind === 'unit' && !e.dead);
  if (window.RTSNative && window.RTSNative.separate(units)) return;
  for (let i = 0; i < units.length; i++) {
    const a = units[i];
    for (let j = i + 1; j < units.length; j++) {
      const b = units[j];
      if (!!a.def.flying !== !!b.def.flying) continue;
      const min = a.r + b.r - 2;
      const dx = b.x - a.x, dy = b.y - a.y;
      const d2v = dx * dx + dy * dy;
      if (d2v > min * min || d2v < 0.0001) continue;
      const d = Math.sqrt(d2v);
      const push = (min - d) * 0.5;
      const nx = dx / d, ny = dy / d;
      a.x -= nx * push; a.y -= ny * push;
      b.x += nx * push; b.y += ny * push;
    }
  }
  for (const u of units) {
    u.x = clamp(u.x, 16, WORLD_W - 16);
    u.y = clamp(u.y, 16, WORLD_H - 16);
  }
}

/* ── ремонтный цех ───────────────────────────────────────── */
function updateRepairBay(b, dt) {
  b.healT = (b.healT || 0) - dt;
  if (b.healT > 0) return;
  b.healT = 0.6;
  const range = 190;
  for (const u of G.entities) {
    if (u.kind !== 'unit' || u.side !== b.side || u.dead) continue;
    const subsystemsDamaged = u.damageZones && (u.damageZones.tracks < u.maxHp * 0.28 || (u.def.turret && u.damageZones.turret < u.maxHp * 0.3));
    if (u.def.armor !== 'veh' || (u.hp >= u.maxHp && !subsystemsDamaged)) continue;
    if (dist(u.x, u.y, b.cx, b.cy) > range) continue;
    u.hp = Math.min(u.maxHp, u.hp + 10);
    if (u.damageZones) {
      u.damageZones.tracks = Math.min(u.maxHp * 0.28, u.damageZones.tracks + 10);
      if (u.def.turret) u.damageZones.turret = Math.min(u.maxHp * 0.3, u.damageZones.turret + 10);
      u.tracksDisabled = u.damageZones.tracks <= 0;
      u.turretDisabled = !!u.def.turret && u.damageZones.turret <= 0;
      u.mobilityFactor = u.tracksDisabled ? 0 : u.damageZones.tracks < u.maxHp * 0.14 ? 0.55 : 1;
      u.weaponFactor = u.turretDisabled ? 0 : u.damageZones.turret < u.maxHp * 0.15 ? 2.2 : u.damageZones.turret < u.maxHp * 0.24 ? 1.45 : 1;
    }
    if (u.side === 'player') sparks(u.x, u.y - 4, 2, '#a8e06f');
  }
}

function recalcPower() {
  for (const side of ['player', 'enemy']) {
    let supply = 0, demand = 0;
    for (const b of G.entities) {
      if (b.kind !== 'building' || b.side !== side || b.dead || b.constructing) continue;
      const p = b.def.power || 0;
      if (p > 0) supply += p; else demand += -p;
    }
    const s = G.sides[side];
    s.supply = supply; s.demand = demand;
    s.power = supply - demand;
    s.lowPower = supply < demand;
  }
}

function updateWorld(dt) {
  updateResearch(dt);
  updateReinforcements(dt);
  for (const arc of G.shockArcs) arc.life -= dt;
  G.shockArcs = G.shockArcs.filter(a => a.life > 0);
  updateBuildings(dt);
  for (const e of G.entities) {
    if (e.kind === 'unit' && !e.dead) updateUnit(e, dt);
  }
  updateProjectiles(dt);
  updateParticles(dt);
  updateNukes(dt);
  separateUnits();
  G.entities = G.entities.filter(e => !e.dead);
  G.time += dt;
  updateWorld._fogT = (updateWorld._fogT || 0) - dt;
  if (updateWorld._fogT <= 0) { updateWorld._fogT = 0.18; updateFog(); }
  if (!updateWorld._powerT || updateWorld._powerT <= 0) {
    recalcPower();
    updateWorld._powerT = 0.5;
  }
  updateWorld._powerT -= dt;
}
