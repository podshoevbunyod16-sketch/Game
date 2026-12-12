'use strict';
/* ═══════════════════════════════════════════════════════════════════
   РЕНДЕР: пустыня, техника, пехота, строения, эффекты, миникарта
   ═══════════════════════════════════════════════════════════════════ */

let CTX = null;
const DOCTRINE_PAL = {
  balanced: { ...PAL.player },
  armor: {
    ...PAL.player, body: '#a07e4f', body2: '#d2b07a', dark: '#59422b', darker: '#3c2c1c',
    trim: '#e6c489', accent: '#ffd97a', metal: '#a89a78', dot: '#ffd27a',
    glow: 'rgba(255,210,122,', flame: '#ffb066'
  },
  cyber: {
    ...PAL.player, body: '#7568a8', body2: '#b3a0ff', dark: '#3c3260', darker: '#241d3c',
    trim: '#d8c8ff', accent: '#9b7bff', metal: '#948bac', dot: '#c9b3ff',
    glow: 'rgba(179,160,255,', flame: '#c6a8ff'
  },
  air: {
    ...PAL.player, body: '#5e9a86', body2: '#9fe0c4', dark: '#315c50', darker: '#1e3a33',
    trim: '#c8f3dd', accent: '#8fe2c0', metal: '#91a89c', dot: '#9ff0cf',
    glow: 'rgba(143,226,192,', flame: '#b4f5d8'
  }
};
const ENEMY_DOCTRINE_PAL = {
  balanced: { ...PAL.enemy },
  armor: {
    ...PAL.enemy, body: '#8a6036', body2: '#b98a58', dark: '#4d3019', darker: '#321d0f',
    trim: '#e0b075', accent: '#ff7a55', metal: '#94866c', dot: '#ff8b5e',
    glow: 'rgba(255,122,85,', flame: '#ffb066'
  },
  cyber: {
    ...PAL.enemy, body: '#6b4d78', body2: '#a87ab3', dark: '#3e2748', darker: '#28172f',
    trim: '#e0a8e8', accent: '#d86bff', metal: '#9c889f', dot: '#e58bff',
    glow: 'rgba(216,107,255,', flame: '#e0a0ff'
  },
  air: {
    ...PAL.enemy, body: '#6b7345', body2: '#a3ab6e', dark: '#414528', darker: '#292c18',
    trim: '#d8df9a', accent: '#c6e06a', metal: '#9aa079', dot: '#d6f07a',
    glow: 'rgba(198,224,106,', flame: '#e0f08a'
  }
};
function palFor(side) {
  if (side === 'player' && DOCTRINE_PAL[G.general]) return DOCTRINE_PAL[G.general];
  if (side === 'enemy' && ENEMY_DOCTRINE_PAL[G.enemyGeneral]) return ENEMY_DOCTRINE_PAL[G.enemyGeneral];
  return PAL[side] || PAL.neutral;
}
const SPRITES = { ready:false, map:{}, jobs:[] };
function spriteForType(type, kind, def){
  if (SPRITES.map[type]) return SPRITES.map[type];
  if (kind === 'building') return SPRITES.map[type] || null;
  if (def && def.tankClass) return SPRITES.map.tank || null;
  if (def && def.cat === 'inf') return SPRITES.map.infantry || null;
  return null;
}
function initSprites(){
  if (SPRITES.ready) return;
  SPRITES.ready = true;
  const names = ['tank','heavy_tank','light_tank','artillery','rocket_tank','scout','harvester','flame_tank','shock_tank','rail_tank','siege_tank','aa_tank','infantry','mg','rpg','sniper','hacker','heli','plane','command','power','barracks','factory','turret','supply','armory','nuke','repair','gun_tower','rocket_tower','shock_tower','ore','rock'];
  for (const name of names){
    const img = new Image();
    img.decoding = 'async';
    img.onload = () => { img._ok = true; };
    img.onerror = () => { img._bad = true; };
    img.src = 'assets/sprites/' + name + '.svg';
    SPRITES.map[name] = img;
  }
}
function drawSprite(img, x, y, w, h, alpha=1, rot=0){
  if (!img || !img._ok) return false;
  CTX.save();
  CTX.globalAlpha *= alpha;
  CTX.translate(x, y);
  if (rot) CTX.rotate(rot);
  CTX.drawImage(img, -w/2, -h/2, w, h);
  CTX.restore();
  return true;
}

const WIND = {
  parts: [], inited: false, gust: 0, gustT: 7,
  init() {
    if (this.inited) return;
    this.inited = true;
    for (let i = 0; i < 60; i++) {
      this.parts.push({
        x: Math.random() * 2000, y: Math.random() * 1200,
        len: rand(20, 90), sp: rand(60, 170), a: rand(0.03, 0.1), w: rand(0.6, 1.6)
      });
    }
  },
  update(dt) {
    const vw = G.view.w, vh = G.view.h;
    this.gustT -= dt;
    if (this.gustT <= 0) { this.gustT = rand(7, 16); this.gust = 1; }
    this.gust = Math.max(0, this.gust - dt * 0.55);
    const k = 1 + this.gust * 1.8;
    for (const p of this.parts) {
      p.x += p.sp * dt * 2.2 * k;
      p.y += p.sp * dt * 0.45 * k;
      if (p.x > vw + 120 || p.y > vh + 60) {
        p.x = -rand(20, 200); p.y = rand(-40, vh * 0.9);
        p.len = rand(20, 90); p.sp = rand(60, 170); p.a = rand(0.03, 0.1);
      }
    }
  },
  draw(ctx, w, h) {
    ctx.save();
    ctx.lineCap = 'round';
    for (const p of this.parts) {
      ctx.strokeStyle = `rgba(235,216,178,${p.a * (1 + this.gust * 0.9)})`;
      ctx.lineWidth = p.w;
      ctx.beginPath();
      ctx.moveTo(p.x, p.y);
      ctx.quadraticCurveTo(p.x - p.len * 0.5, p.y + 6, p.x - p.len, p.y + 2);
      ctx.stroke();
    }
    ctx.restore();
  }
};

/* ── солнце и мягкие тени ───────────────────────────────── */
const SUN = { dx: 0.62, dy: 0.5 };
let SHADOW_SPRITE = null, GRAIN_TILE = null, GRAIN_PATTERN = null;
let GLOW_CACHE = null, POST_CACHE = null;
let FOG_CV = null, FOG_CTX = null;

function getGlow(kind) {
  if (!GLOW_CACHE) GLOW_CACHE = {};
  if (GLOW_CACHE[kind] !== undefined) return GLOW_CACHE[kind];
  const c = document.createElement('canvas');
  c.width = 64; c.height = 64;
  const g = c.getContext('2d');
  if (!g || !g.createRadialGradient) { GLOW_CACHE[kind] = false; return false; }
  const grd = g.createRadialGradient(32, 32, 0, 32, 32, 32);
  if (kind === 'flash') {
    grd.addColorStop(0, 'rgba(255,255,238,1)');
    grd.addColorStop(0.42, 'rgba(255,216,132,.72)');
    grd.addColorStop(1, 'rgba(255,150,40,0)');
  } else if (kind === 'fire') {
    grd.addColorStop(0, 'rgba(255,242,196,.96)');
    grd.addColorStop(0.44, 'rgba(255,168,54,.72)');
    grd.addColorStop(1, 'rgba(150,40,0,0)');
  } else {
    grd.addColorStop(0, 'rgba(255,226,160,.92)');
    grd.addColorStop(1, 'rgba(255,120,30,0)');
  }
  g.fillStyle = grd;
  g.fillRect(0, 0, 64, 64);
  GLOW_CACHE[kind] = c;
  return c;
}

function getShadowSprite() {
  if (SHADOW_SPRITE) return SHADOW_SPRITE;
  const c = document.createElement('canvas');
  c.width = 64; c.height = 64;
  const g = c.getContext('2d');
  if (!g) return null;
  const grd = g.createRadialGradient(32, 32, 3, 32, 32, 31);
  grd.addColorStop(0, 'rgba(28,20,10,.62)');
  grd.addColorStop(0.52, 'rgba(28,20,10,.32)');
  grd.addColorStop(1, 'rgba(28,20,10,0)');
  g.fillStyle = grd;
  g.fillRect(0, 0, 64, 64);
  SHADOW_SPRITE = c;
  return c;
}

function getGrainTile() {
  if (GRAIN_TILE !== null) return GRAIN_TILE;
  const c = document.createElement('canvas');
  c.width = 128; c.height = 128;
  const g = c.getContext('2d');
  if (!g || !g.createImageData || !g.putImageData) { GRAIN_TILE = false; return false; }
  try {
    const img = g.createImageData(128, 128);
    const d = img.data;
    for (let i = 0; i < d.length; i += 4) {
      const v = 128 + (Math.random() * 2 - 1) * 24;
      d[i] = d[i + 1] = d[i + 2] = v; d[i + 3] = 255;
    }
    g.putImageData(img, 0, 0);
  } catch (e) { GRAIN_TILE = false; return false; }
  GRAIN_TILE = c;
  return c;
}

/* ── вспомогательное ─────────────────────────────────────── */
function shadowEllipse(x, y, rx, ry, a = 0.32, lift = 14) {
  if (!CTX) return;
  const sp = getShadowSprite();
  if (!sp) return;
  CTX.save();
  // контактная тень — тёмное ядро у земли
  CTX.globalAlpha = Math.min(0.85, a * 1.5);
  CTX.drawImage(sp, x - rx, y - ry, rx * 2, ry * 2);
  // отбрасываемая тень — смещена по единому направлению солнца
  if ((G.quality || 1) > 0.5) {
    const ox = SUN.dx * lift, oy = SUN.dy * lift;
    CTX.globalAlpha = Math.min(0.6, a * 0.85);
    CTX.drawImage(sp, x + ox - rx * 1.16, y + oy - ry * 1.16, rx * 2.32, ry * 2.32);
  }
  CTX.restore();
}

function bracket(x, y, r, color, width = 2, pulse = 1) {
  const ctx = CTX;
  const l = r * 0.55;
  ctx.save();
  ctx.strokeStyle = color;
  ctx.globalAlpha = 0.55 + 0.35 * pulse;
  ctx.lineWidth = width;
  ctx.lineCap = 'square';
  ctx.beginPath();
  ctx.moveTo(x - r, y - r + l); ctx.lineTo(x - r, y - r); ctx.lineTo(x - r + l, y - r);
  ctx.moveTo(x + r - l, y - r); ctx.lineTo(x + r, y - r); ctx.lineTo(x + r, y - r + l);
  ctx.moveTo(x + r, y + r - l); ctx.lineTo(x + r, y + r); ctx.lineTo(x + r - l, y + r);
  ctx.moveTo(x - r + l, y + r); ctx.lineTo(x - r, y + r); ctx.lineTo(x - r, y + r - l);
  ctx.stroke();
  ctx.restore();
}

function healthBar(x, y, w, ratio, h = 4, team = null, color = null) {
  const ctx = CTX;
  ctx.save();
  ctx.fillStyle = 'rgba(8,10,6,.82)';
  ctx.fillRect(x - w / 2, y, w, h);
  ctx.strokeStyle = team || 'rgba(0,0,0,.7)';
  ctx.lineWidth = 1;
  ctx.strokeRect(x - w / 2 - 0.5, y - 0.5, w + 1, h + 1);
  const col = color || (ratio > 0.55 ? '#9fd45c' : ratio > 0.28 ? '#ffc35c' : '#ff6a4d');
  ctx.fillStyle = col;
  ctx.fillRect(x - w / 2 + 0.5, y + 0.5, (w - 1) * clamp(ratio, 0, 1), h - 1);
  ctx.restore();
}

/* ── строения ────────────────────────────────────────────── */
function drawDoctrineStructure(ctx, b, bx, by, bw, bh, pal, t) {
  const v = b.def.visual;
  const cx = bx + bw / 2, cy = by + bh / 2;
  if (v === 'relay') {
    ctx.fillStyle = pal.dark;
    roundRect(ctx, bx + 8, by + bh * 0.6, bw - 16, bh * 0.3, 4); ctx.fill();
    ctx.fillStyle = pal.body;
    roundRect(ctx, bx + 12, by + bh * 0.63, bw - 24, bh * 0.22, 3); ctx.fill();
    ctx.strokeStyle = pal.trim; ctx.lineWidth = 2;
    ctx.beginPath(); ctx.moveTo(cx, by + bh * 0.62); ctx.lineTo(cx, by + 8); ctx.stroke();
    for (const [off, rad] of [[-1, 12], [1, 9]]) {
      ctx.save(); ctx.translate(cx + off * 9, by + bh * 0.32); ctx.rotate(off * 0.5);
      ctx.strokeStyle = pal.body2; ctx.lineWidth = 2;
      ctx.beginPath(); ctx.arc(0, 0, rad, -1.1, 1.1); ctx.stroke();
      ctx.restore();
    }
    ctx.fillStyle = pal.accent;
    ctx.beginPath(); ctx.arc(cx, by + 7, 3, 0, TAU); ctx.fill();
  } else if (v === 'airbase') {
    ctx.fillStyle = '#3c3f38';
    roundRect(ctx, bx + 6, by + bh * 0.52, bw - 12, bh * 0.4, 4); ctx.fill();
    ctx.strokeStyle = 'rgba(225,230,210,.5)'; ctx.lineWidth = 2;
    ctx.setLineDash([12, 10]);
    ctx.beginPath(); ctx.moveTo(bx + 14, cy + bh * 0.16); ctx.lineTo(bx + bw - 14, cy + bh * 0.16); ctx.stroke();
    ctx.setLineDash([]);
    ctx.fillStyle = pal.dark;
    roundRect(ctx, bx + 10, by + bh * 0.18, bw * 0.44, bh * 0.36, 7); ctx.fill();
    ctx.fillStyle = pal.body;
    roundRect(ctx, bx + 14, by + bh * 0.22, bw * 0.4, bh * 0.28, 5); ctx.fill();
    ctx.fillStyle = '#242a27';
    ctx.fillRect(bx + 18, by + bh * 0.35, bw * 0.32, bh * 0.14);
    ctx.fillStyle = pal.accent;
    ctx.fillRect(bx + bw * 0.68, by + bh * 0.2, 4, bh * 0.26);
    ctx.beginPath(); ctx.moveTo(bx + bw * 0.69, by + bh * 0.2);
    ctx.lineTo(bx + bw * 0.82, by + bh * 0.26); ctx.lineTo(bx + bw * 0.69, by + bh * 0.3);
    ctx.closePath(); ctx.fill();
    ctx.fillStyle = pal.trim;
    ctx.font = '700 9px ui-monospace,monospace';
    ctx.textAlign = 'center';
    ctx.fillText('AIR', cx, by + bh * 0.86);
  } else if (v === 'bunker') {
    ctx.fillStyle = pal.darker;
    ctx.beginPath();
    ctx.moveTo(bx + 7, by + bh * 0.78); ctx.lineTo(bx + 15, by + bh * 0.3);
    ctx.lineTo(bx + bw - 15, by + bh * 0.3); ctx.lineTo(bx + bw - 7, by + bh * 0.78);
    ctx.closePath(); ctx.fill();
    ctx.fillStyle = pal.body;
    ctx.beginPath();
    ctx.moveTo(bx + 13, by + bh * 0.74); ctx.lineTo(bx + 19, by + bh * 0.36);
    ctx.lineTo(bx + bw - 19, by + bh * 0.36); ctx.lineTo(bx + bw - 13, by + bh * 0.74);
    ctx.closePath(); ctx.fill();
    ctx.strokeStyle = 'rgba(18,22,18,.55)'; ctx.lineWidth = 1.4; ctx.stroke();
    ctx.fillStyle = '#161a17';
    ctx.fillRect(bx + bw * 0.24, by + bh * 0.43, bw * 0.52, bh * 0.14);
    ctx.fillStyle = pal.accent;
    ctx.fillRect(bx + bw * 0.28, by + bh * 0.46, bw * 0.44, 2);
    drawSandbags(ctx, bx + 6, by + bh - 8, 4, pal);
    drawSandbags(ctx, bx + bw - 42, by + bh - 8, 4, pal);
  } else if (v === 'emp_array') {
    ctx.fillStyle = pal.dark;
    ctx.beginPath(); ctx.arc(cx, cy, bw * 0.36, 0, TAU); ctx.fill();
    ctx.fillStyle = pal.body;
    ctx.beginPath(); ctx.arc(cx, cy, bw * 0.28, 0, TAU); ctx.fill();
    ctx.strokeStyle = pal.accent; ctx.lineWidth = 1.8;
    for (let i = 1; i <= 3; i++) { ctx.beginPath(); ctx.arc(cx, cy, bw * (0.12 + i * 0.07), 0, TAU); ctx.stroke(); }
    ctx.fillStyle = '#1a1830';
    ctx.beginPath(); ctx.arc(cx, cy, bw * 0.1, 0, TAU); ctx.fill();
    ctx.fillStyle = `rgba(179,160,255,${0.5 + 0.4 * Math.sin(t * 5)})`;
    ctx.beginPath(); ctx.arc(cx, cy, bw * 0.06, 0, TAU); ctx.fill();
  } else if (v === 'ion_turret' || v === 'aa_battery') {
    ctx.fillStyle = pal.dark;
    ctx.beginPath(); ctx.arc(cx, cy, bw * 0.36, 0, TAU); ctx.fill();
    ctx.fillStyle = pal.body;
    ctx.beginPath(); ctx.arc(cx, cy, bw * 0.3, 0, TAU); ctx.fill();
    ctx.strokeStyle = 'rgba(20,24,26,.45)'; ctx.lineWidth = 1.5; ctx.stroke();
    const ring = 8;
    for (let i = 0; i < ring; i++) {
      const a = i / ring * TAU;
      ctx.save(); ctx.translate(cx + Math.cos(a) * bw * 0.3, cy + Math.sin(a) * bw * 0.3); ctx.rotate(a);
      ctx.fillStyle = i % 2 ? pal.darker : pal.body2;
      roundRect(ctx, -5, -2, 10, 4, 1.5); ctx.fill();
      ctx.restore();
    }
    ctx.fillStyle = v === 'ion_turret' ? pal.accent : pal.dark;
    ctx.beginPath(); ctx.arc(cx, cy, bw * 0.12, 0, TAU); ctx.fill();
  } else if (v === 'armor_depot') {
    ctx.fillStyle = pal.dark;
    roundRect(ctx, bx + 8, by + bh * 0.25, bw - 16, bh * 0.58, 4); ctx.fill();
    ctx.fillStyle = pal.body;
    roundRect(ctx, bx + 12, by + bh * 0.29, bw - 24, bh * 0.5, 3); ctx.fill();
    ctx.fillStyle = '#2e3128';
    ctx.fillRect(bx + bw * 0.3, by + bh * 0.55, bw * 0.4, bh * 0.3);
    ctx.strokeStyle = pal.trim; ctx.lineWidth = 2;
    ctx.beginPath(); ctx.moveTo(bx + bw * 0.7, by + bh * 0.3); ctx.lineTo(bx + bw * 0.7, by + bh * 0.08);
    ctx.lineTo(bx + bw * 0.88, by + bh * 0.08); ctx.stroke();
    ctx.fillStyle = pal.accent;
    ctx.fillRect(bx + bw * 0.15, by + bh * 0.36, 4, 4);
    drawSandbags(ctx, bx + 6, by + bh - 8, 4, pal);
  } else if (v === 'cyber_hub') {
    ctx.fillStyle = pal.dark;
    ctx.beginPath();
    for (let i = 0; i < 6; i++) {
      const a = i / 6 * TAU;
      const px = cx + Math.cos(a) * bw * 0.34, py = cy + Math.sin(a) * bh * 0.34;
      i ? ctx.lineTo(px, py) : ctx.moveTo(px, py);
    }
    ctx.closePath(); ctx.fill();
    ctx.fillStyle = pal.body;
    ctx.beginPath();
    for (let i = 0; i < 6; i++) {
      const a = i / 6 * TAU;
      const px = cx + Math.cos(a) * bw * 0.26, py = cy + Math.sin(a) * bh * 0.26;
      i ? ctx.lineTo(px, py) : ctx.moveTo(px, py);
    }
    ctx.closePath(); ctx.fill();
    ctx.fillStyle = '#171528';
    ctx.beginPath(); ctx.arc(cx, cy, bw * 0.15, 0, TAU); ctx.fill();
    ctx.fillStyle = `rgba(201,179,255,${0.55 + 0.35 * Math.sin(t * 4)})`;
    ctx.beginPath(); ctx.arc(cx, cy, bw * 0.09, 0, TAU); ctx.fill();
    ctx.strokeStyle = pal.accent; ctx.lineWidth = 1.4;
    for (let i = 0; i < 3; i++) { ctx.beginPath(); ctx.arc(cx, cy, bw * (0.17 + i * 0.05), t * 0.8 + i, t * 0.8 + i + 2); ctx.stroke(); }
  }
}

function drawBuilding(b) {
  if (!b) return;
  const ctx = CTX;
  const x = b.x, y = b.y, w = b.w, h = b.h;
  const pal = palFor(b.side);
  const t = G.time;
  const bimg = b.def.customVisual ? null : SPRITES.map[b.def.sprite || b.type];
  if (bimg && bimg._ok) {
    if (b.selected) {
      ctx.save();
      ctx.strokeStyle = 'rgba(178,240,110,.55)';
      ctx.lineWidth = 2;
      ctx.setLineDash([8, 5]);
      ctx.strokeRect(x - 3, y - 3, w + 6, h + 6);
      ctx.setLineDash([]);
      ctx.restore();
    }
    shadowEllipse(b.cx, b.y + b.h - 8, b.w * 0.42, b.h * 0.18, 0.22, 12);
    const bob = b.constructing ? 0 : Math.sin(t * 0.8 + b.id) * 0.6;
    drawSprite(bimg, b.cx, b.cy + 4 + bob, b.w * 1.05, b.h * 1.05, 1, 0);
    // side tint for ownership
    ctx.save();
    ctx.globalAlpha = 0.18;
    ctx.fillStyle = pal.body;
    roundRect(ctx, x + b.w*0.18, y + b.h*0.62, b.w*0.64, b.h*0.18, 6); ctx.fill();
    ctx.restore();
    if (b.constructing) {
      const p = clamp(b.progress, 0, 1);
      ctx.save();
      ctx.fillStyle = 'rgba(20,24,18,.45)';
      roundRect(ctx, x + 6, y + h - 18, w - 12, 8, 4); ctx.fill();
      ctx.fillStyle = '#9be070';
      roundRect(ctx, x + 6, y + h - 18, (w - 12) * p, 8, 4); ctx.fill();
      ctx.restore();
    }
    if (b.def.weapon) {
      // small turret indicator
      ctx.save(); ctx.translate(b.cx, b.cy - b.h*0.12); ctx.rotate(b.turret || 0);
      ctx.fillStyle = '#3a3d33'; ctx.fillRect(0, -3, Math.min(28,b.w*0.28), 6);
      ctx.restore();
    }
    if (b.hp < b.maxHp) { const bw = b.w - 18; healthBar(b.x + 9, b.y - 8, bw, b.hp / b.maxHp, 5, 'rgba(0,0,0,.6)'); }
    return;
  }

  if (b.selected) {
    ctx.save();
    ctx.strokeStyle = 'rgba(178,240,110,.55)';
    ctx.lineWidth = 2;
    ctx.setLineDash([8, 5]);
    ctx.strokeRect(x - 3, y - 3, w + 6, h + 6);
    ctx.setLineDash([]);
    ctx.restore();
  }

  // контактная тень + мягкая отбрасываемая по солнцу
  ctx.save();
  ctx.fillStyle = 'rgba(30,23,12,.24)';
  roundRect(ctx, x + 3, y + 5, w, h, 12); ctx.fill();
  ctx.fillStyle = 'rgba(30,23,12,.18)';
  roundRect(ctx, x + 14, y + 18, w, h, 17); ctx.fill();
  ctx.fillStyle = 'rgba(30,23,12,.09)';
  roundRect(ctx, x + 27, y + 33, w, h, 22); ctx.fill();
  // затемнение у основания (ambient occlusion)
  ctx.fillStyle = 'rgba(24,18,10,.20)';
  roundRect(ctx, x + 6, y + h - 6, w - 12, 11, 5); ctx.fill();
  ctx.restore();

  // бетонная плита
  ctx.save();
  const pg = ctx.createLinearGradient(x, y, x + w, y + h);
  pg.addColorStop(0, '#918a76'); pg.addColorStop(1, '#76705f');
  ctx.fillStyle = pg;
  roundRect(ctx, x + 2, y + 4, w - 4, h - 6, 10); ctx.fill();
  ctx.strokeStyle = 'rgba(36,32,24,.6)'; ctx.lineWidth = 2;
  roundRect(ctx, x + 2, y + 4, w - 4, h - 6, 10); ctx.stroke();
  // стыки плит
  ctx.strokeStyle = 'rgba(50,46,36,.28)'; ctx.lineWidth = 1;
  ctx.beginPath(); ctx.moveTo(x + w * 0.5, y + 8); ctx.lineTo(x + w * 0.5, y + h - 4); ctx.stroke();
  ctx.restore();

  // предупреждающие углы
  ctx.save();
  ctx.strokeStyle = 'rgba(206,164,78,.5)';
  ctx.lineWidth = 3;
  const c = 14;
  ctx.beginPath();
  ctx.moveTo(x + 8, y + 8 + c); ctx.lineTo(x + 8, y + 8); ctx.lineTo(x + 8 + c, y + 8);
  ctx.moveTo(x + w - 8 - c, y + 8); ctx.lineTo(x + w - 8, y + 8); ctx.lineTo(x + w - 8, y + 8 + c);
  ctx.moveTo(x + w - 8, y + h - 8 - c); ctx.lineTo(x + w - 8, y + h - 8); ctx.lineTo(x + w - 8 - c, y + h - 8);
  ctx.moveTo(x + 8 + c, y + h - 8); ctx.lineTo(x + 8, y + h - 8); ctx.lineTo(x + 8, y + h - 8 - c);
  ctx.stroke();
  ctx.restore();

  // корпус
  const inset = Math.round(w * 0.075);
  const bx = x + inset, by = y + inset + 4, bw = w - inset * 2, bh = h - inset * 2 - 4;
  ctx.save();
  roundRect(ctx, bx, by, bw, bh, 8);
  ctx.clip();
  const bg = ctx.createLinearGradient(bx, by, bx + bw * 0.7, by + bh);
  bg.addColorStop(0, pal.body2);
  bg.addColorStop(0.5, pal.body);
  bg.addColorStop(1, pal.dark);
  ctx.fillStyle = bg;
  ctx.fillRect(bx, by, bw, bh);

  const drawDetailed = () => {
    switch (b.def.visual || b.type) {
      case 'command': {
        // боковые крылья
        ctx.fillStyle = pal.dark;
        ctx.fillRect(bx + 6, by + bh * 0.42, bw * 0.32, bh * 0.42);
        ctx.fillRect(bx + bw * 0.62, by + bh * 0.42, bw * 0.32, bh * 0.42);
        ctx.fillStyle = pal.body;
        ctx.fillRect(bx + 12, by + bh * 0.4, bw * 0.3, bh * 0.38);
        ctx.fillRect(bx + bw * 0.64, by + bh * 0.4, bw * 0.28, bh * 0.38);
        // окна
        ctx.fillStyle = 'rgba(157,205,236,.55)';
        for (let i = 0; i < 3; i++) {
          ctx.fillRect(bx + 18 + i * 22, by + bh * 0.46, 12, 7);
          ctx.fillRect(bx + bw * 0.66 + i * 20, by + bh * 0.46, 10, 7);
        }
        // центральная башня
        const tx = bx + bw * 0.32, ty = by + bh * 0.1, tw = bw * 0.36, th = bh * 0.36;
        ctx.fillStyle = pal.light || pal.body2;
        roundRect(ctx, tx, ty, tw, th, 4); ctx.fill();
        ctx.strokeStyle = 'rgba(20,26,30,.35)'; ctx.lineWidth = 1.5; ctx.stroke();
        // радар
        const rcx = tx + tw * 0.5, rcy = ty + th * 0.52;
        ctx.save();
        ctx.fillStyle = '#2a333a';
        ctx.beginPath(); ctx.arc(rcx, rcy, bw * 0.12, 0, TAU); ctx.fill();
        const rg = ctx.createRadialGradient(rcx, rcy, 2, rcx, rcy, bw * 0.12);
        rg.addColorStop(0, 'rgba(150,220,255,.55)'); rg.addColorStop(1, 'rgba(80,150,190,.05)');
        ctx.fillStyle = rg;
        ctx.beginPath(); ctx.arc(rcx, rcy, bw * 0.115, 0, TAU); ctx.fill();
        ctx.strokeStyle = 'rgba(180,235,255,.7)'; ctx.lineWidth = 1.6;
        ctx.beginPath(); ctx.moveTo(rcx, rcy);
        ctx.lineTo(rcx + Math.cos(b.radar) * bw * 0.11, rcy + Math.sin(b.radar) * bw * 0.11);
        ctx.stroke();
        ctx.strokeStyle = 'rgba(180,235,255,.25)';
        ctx.beginPath(); ctx.arc(rcx, rcy, bw * 0.065, b.radar - 0.5, b.radar); ctx.stroke();
        ctx.restore();
        // антенна
        ctx.strokeStyle = '#3a4146'; ctx.lineWidth = 2;
        ctx.beginPath();
        ctx.moveTo(bx + bw * 0.16, by + bh * 0.4);
        ctx.lineTo(bx + bw * 0.13, by + bh * 0.02);
        ctx.stroke();
        if (Math.sin(t * 3) > 0.4) {
          ctx.fillStyle = '#ff7a55';
          ctx.beginPath(); ctx.arc(bx + bw * 0.13, by + bh * 0.02, 3, 0, TAU); ctx.fill();
        }
        // вход
        ctx.fillStyle = '#22282c';
        ctx.fillRect(bx + bw * 0.44, by + bh * 0.46, bw * 0.12, bh * 0.2);
        ctx.fillStyle = 'rgba(255,216,140,.3)';
        ctx.fillRect(bx + bw * 0.445, by + bh * 0.47, bw * 0.11, 3);
        // песочные мешки
        drawSandbags(ctx, bx + 4, by + bh - 8, 4, pal);
        drawSandbags(ctx, bx + bw - 42, by + bh - 8, 4, pal);
        break;
      }
      case 'power': {
        // корпуса генераторов
        for (let k = 0; k < 2; k++) {
          const gx = bx + 10 + k * (bw * 0.48), gy = by + bh * 0.28;
          ctx.fillStyle = pal.dark;
          roundRect(ctx, gx, gy, bw * 0.4, bh * 0.52, 4); ctx.fill();
          ctx.fillStyle = pal.body;
          roundRect(ctx, gx + 3, gy + 3, bw * 0.4 - 6, bh * 0.46, 3); ctx.fill();
          // вентиляция
          ctx.strokeStyle = 'rgba(24,28,22,.5)'; ctx.lineWidth = 1.4;
          for (let i = 0; i < 5; i++) {
            ctx.beginPath();
            ctx.moveTo(gx + 7, gy + 10 + i * 7);
            ctx.lineTo(gx + bw * 0.4 - 7, gy + 10 + i * 7);
            ctx.stroke();
          }
          // вентилятор
          const fx = gx + bw * 0.2, fy = gy + bh * 0.22;
          ctx.save();
          ctx.translate(fx, fy);
          ctx.rotate(b.radar * (k ? -2 : 2));
          ctx.strokeStyle = 'rgba(230,230,215,.5)'; ctx.lineWidth = 2;
          for (let i = 0; i < 4; i++) {
            ctx.beginPath();
            ctx.moveTo(0, 0);
            ctx.lineTo(Math.cos(i * TAU / 4) * 9, Math.sin(i * TAU / 4) * 9);
            ctx.stroke();
          }
          ctx.restore();
        }
        // кабели
        ctx.strokeStyle = '#2e2c26'; ctx.lineWidth = 2.4;
        ctx.beginPath(); ctx.moveTo(bx + bw * 0.5, by + bh * 0.8); ctx.lineTo(bx + bw * 0.5, by + bh * 0.98); ctx.stroke();
        // молния
        ctx.fillStyle = pal.accent;
        ctx.beginPath();
        ctx.moveTo(bx + bw * 0.47, by + 6); ctx.lineTo(bx + bw * 0.38, by + 18); ctx.lineTo(bx + bw * 0.45, by + 18);
        ctx.lineTo(bx + bw * 0.41, by + 30); ctx.lineTo(bx + bw * 0.53, by + 15); ctx.lineTo(bx + bw * 0.46, by + 15);
        ctx.closePath(); ctx.fill();
        // мигающий маяк
        if (Math.sin(t * 4) > 0) {
          ctx.fillStyle = '#ff5a3c';
          ctx.beginPath(); ctx.arc(bx + bw - 12, by + 12, 3, 0, TAU); ctx.fill();
        }
        drawSandbags(ctx, bx + 4, by + bh - 8, 3, pal);
        break;
      }
      case 'barracks': {
        // длинный барак
        ctx.fillStyle = pal.dark;
        roundRect(ctx, bx + 8, by + bh * 0.2, bw - 16, bh * 0.55, 5); ctx.fill();
        ctx.fillStyle = pal.body;
        roundRect(ctx, bx + 11, by + bh * 0.23, bw - 22, bh * 0.47, 4); ctx.fill();
        // гофра крыши
        ctx.strokeStyle = 'rgba(30,34,26,.32)'; ctx.lineWidth = 1.6;
        for (let i = 0; i < 7; i++) {
          const yy = by + bh * 0.25 + i * (bh * 0.4 / 6);
          ctx.beginPath(); ctx.moveTo(bx + 13, yy); ctx.lineTo(bx + bw - 13, yy); ctx.stroke();
        }
        // дверь и окна
        ctx.fillStyle = '#23261d';
        ctx.fillRect(bx + bw * 0.47, by + bh * 0.5, bw * 0.14, bh * 0.25);
        ctx.fillStyle = 'rgba(255,205,120,.28)';
        ctx.fillRect(bx + bw * 0.49, by + bh * 0.52, bw * 0.1, 3);
        ctx.fillStyle = 'rgba(150,190,210,.35)';
        for (let i = 0; i < 2; i++) ctx.fillRect(bx + bw * 0.3 + i * 28, by + bh * 0.38, 9, 6);
        // флаг
        ctx.strokeStyle = '#333'; ctx.lineWidth = 1.6;
        ctx.beginPath(); ctx.moveTo(bx + bw - 18, by + bh * 0.24); ctx.lineTo(bx + bw - 18, by + 2); ctx.stroke();
        ctx.fillStyle = pal.accent;
        ctx.beginPath();
        ctx.moveTo(bx + bw - 18, by + 2);
        const fw = 16 + Math.sin(t * 3) * 2;
        ctx.lineTo(bx + bw - 18 + fw, by + 6);
        ctx.lineTo(bx + bw - 18, by + 12);
        ctx.closePath(); ctx.fill();
        drawSandbags(ctx, bx + bw * 0.18, by + bh - 7, 5, pal);
        drawSandbags(ctx, bx + bw * 0.7, by + bh - 5, 3, pal);
        // ящики
        ctx.fillStyle = '#6d5c3c';
        ctx.fillRect(bx + 6, by + bh * 0.68, 16, 13);
        ctx.strokeStyle = '#40341f'; ctx.lineWidth = 1;
        ctx.strokeRect(bx + 6, by + bh * 0.68, 16, 13);
        break;
      }
      case 'factory': {
        // ангар с арочной крышей
        ctx.fillStyle = pal.dark;
        roundRect(ctx, bx + 6, by + bh * 0.16, bw - 12, bh * 0.67, 6); ctx.fill();
        ctx.fillStyle = pal.body;
        roundRect(ctx, bx + 9, by + bh * 0.19, bw - 18, bh * 0.61, 5); ctx.fill();
        // арочные полосы
        ctx.strokeStyle = 'rgba(28,32,26,.3)'; ctx.lineWidth = 2;
        for (let i = 0; i < 8; i++) {
          const xx = bx + 14 + i * ((bw - 28) / 7);
          ctx.beginPath(); ctx.moveTo(xx, by + bh * 0.2); ctx.lineTo(xx, by + bh * 0.6); ctx.stroke();
        }
        // ворота
        ctx.fillStyle = '#2a2d24';
        ctx.fillRect(bx + bw * 0.28, by + bh * 0.55, bw * 0.44, bh * 0.32);
        ctx.strokeStyle = 'rgba(160,155,130,.35)'; ctx.lineWidth = 1.5;
        for (let i = 0; i < 7; i++) {
          ctx.beginPath();
          ctx.moveTo(bx + bw * 0.29 + i * (bw * 0.4 / 7), by + bh * 0.56);
          ctx.lineTo(bx + bw * 0.29 + i * (bw * 0.4 / 7), by + bh * 0.86);
          ctx.stroke();
        }
        // кран
        ctx.strokeStyle = '#4b4d40'; ctx.lineWidth = 3;
        ctx.beginPath(); ctx.moveTo(bx + bw * 0.82, by + bh * 0.2); ctx.lineTo(bx + bw * 0.82, by + bh * 0.05); ctx.stroke();
        ctx.beginPath(); ctx.moveTo(bx + bw * 0.7, by + bh * 0.06); ctx.lineTo(bx + bw * 0.95, by + bh * 0.06); ctx.stroke();
        // труба с дымом
        ctx.fillStyle = '#5c584c';
        ctx.fillRect(bx + bw * 0.9, by + bh * 0.1, 10, 20);
        // предупреждающие полосы
        ctx.save();
        ctx.globalAlpha = 0.5;
        for (let i = 0; i < 6; i++) {
          ctx.fillStyle = i % 2 ? '#d9b25e' : '#2b2b22';
          ctx.fillRect(bx + 8, by + bh - 14 + (i % 2) * 0, 0, 0);
        }
        ctx.restore();
        // маркировка
        ctx.fillStyle = pal.accent;
        ctx.globalAlpha = 0.75;
        ctx.fillRect(bx + bw * 0.44, by + bh * 0.12, bw * 0.12, 4);
        ctx.globalAlpha = 1;
        break;
      }
      case 'supply': {
        // склад
        ctx.fillStyle = pal.dark;
        roundRect(ctx, bx + 8, by + bh * 0.22, bw * 0.62, bh * 0.54, 5); ctx.fill();
        ctx.fillStyle = pal.body;
        roundRect(ctx, bx + 11, by + bh * 0.25, bw * 0.56, bh * 0.47, 4); ctx.fill();
        ctx.strokeStyle = 'rgba(28,32,24,.3)'; ctx.lineWidth = 1.4;
        for (let i = 0; i < 4; i++) {
          ctx.beginPath();
          ctx.moveTo(bx + 13 + i * 20, by + bh * 0.27);
          ctx.lineTo(bx + 13 + i * 20, by + bh * 0.7);
          ctx.stroke();
        }
        // ворота склада
        ctx.fillStyle = '#33352a';
        ctx.fillRect(bx + bw * 0.18, by + bh * 0.4, bw * 0.2, bh * 0.3);
        // ящики
        const boxes = [[0.68, 0.32], [0.78, 0.3], [0.72, 0.45], [0.84, 0.44]];
        for (let i = 0; i < boxes.length; i++) {
          const px = bx + bw * boxes[i][0], py = by + bh * boxes[i][1];
          ctx.fillStyle = i % 2 ? '#8a7448' : '#77633d';
          ctx.fillRect(px, py, 21, 18);
          ctx.strokeStyle = 'rgba(35,28,16,.6)'; ctx.lineWidth = 1;
          ctx.strokeRect(px, py, 21, 18);
          ctx.beginPath(); ctx.moveTo(px, py + 9); ctx.lineTo(px + 21, py + 9); ctx.stroke();
        }
        // штабель под навесом
        ctx.fillStyle = 'rgba(40,34,22,.35)';
        ctx.fillRect(bx + bw * 0.66, by + bh * 0.55, bw * 0.3, bh * 0.25);
        drawSandbags(ctx, bx + 6, by + bh - 7, 4, pal);
        break;
      }
      case 'turret':
      case 'gun_tower':
      case 'shock_tower':
      case 'rocket_tower': {
        const ccx = bx + bw / 2, ccy = by + bh / 2;
        const isGun = b.type === 'gun_tower';
        const isRocket = b.type === 'rocket_tower';
        // бетонный круг
        ctx.fillStyle = isGun ? '#847d68' : isRocket ? '#77766a' : '#7e7867';
        ctx.beginPath(); ctx.arc(ccx, ccy, bw * 0.4, 0, TAU); ctx.fill();
        ctx.strokeStyle = 'rgba(40,36,28,.55)'; ctx.lineWidth = 2;
        ctx.beginPath(); ctx.arc(ccx, ccy, bw * 0.4, 0, TAU); ctx.stroke();
        // мешки по кругу (у ракетной — бетонные блоки)
        const ring = isRocket ? 8 : 12;
        for (let i = 0; i < ring; i++) {
          const a = (i / ring) * TAU;
          const rr = bw * (isRocket ? 0.39 : 0.35);
          ctx.save();
          ctx.translate(ccx + Math.cos(a) * rr, ccy + Math.sin(a) * rr);
          ctx.rotate(a + Math.PI / 2);
          if (isRocket) {
            ctx.fillStyle = i % 2 ? '#8b897a' : '#757466';
            roundRect(ctx, -7, -4, 14, 8, 2); ctx.fill();
            ctx.strokeStyle = 'rgba(38,36,30,.5)'; ctx.lineWidth = 1; ctx.stroke();
          } else {
            ctx.fillStyle = i % 2 ? '#9d8e63' : '#8b7c53';
            roundRect(ctx, -5, -2.5, 10, 5, 2.5); ctx.fill();
          }
          ctx.restore();
        }
        // силовой блок / боеукладка
        ctx.fillStyle = pal.dark;
        roundRect(ctx, bx + bw * 0.12, by + bh * 0.68, bw * 0.26, bh * 0.2, 3); ctx.fill();
        if (isRocket) {
          // предупреждающие полосы
          ctx.save();
          ctx.globalAlpha = 0.55;
          for (let i = 0; i < 5; i++) {
            ctx.fillStyle = i % 2 ? '#d9b25e' : '#2b2b22';
            ctx.fillRect(bx + bw * 0.66 + i * 5, by + bh * 0.78, 4, 8);
          }
          ctx.restore();
          // выхлопной дефлектор
          ctx.fillStyle = '#4e5046';
          roundRect(ctx, bx + bw * 0.6, by + bh * 0.16, bw * 0.28, bh * 0.13, 3); ctx.fill();
        } else if (isGun) {
          // ящики с патронами
          ctx.fillStyle = '#6d5c3c';
          ctx.fillRect(bx + bw * 0.68, by + bh * 0.72, 15, 11);
          ctx.strokeStyle = '#40341f'; ctx.lineWidth = 1;
          ctx.strokeRect(bx + bw * 0.68, by + bh * 0.72, 15, 11);
        }
        break;
      }
      case 'armory': {
        // усиленный бункер
        ctx.fillStyle = pal.dark;
        roundRect(ctx, bx + 8, by + bh * 0.16, bw - 16, bh * 0.68, 6); ctx.fill();
        ctx.fillStyle = pal.body;
        roundRect(ctx, bx + 11, by + bh * 0.19, bw - 22, bh * 0.62, 5); ctx.fill();
        // бронеплиты на фасаде
        ctx.save();
        ctx.globalAlpha = 0.42;
        ctx.fillStyle = pal.darker;
        ctx.fillRect(bx + 11, by + bh * 0.19, bw - 22, 7);
        ctx.fillRect(bx + 11, by + bh * 0.77, bw - 22, 5);
        ctx.restore();
        ctx.strokeStyle = 'rgba(28,32,24,.35)'; ctx.lineWidth = 1.4;
        for (let i = 0; i < 4; i++) {
          const yy = by + bh * 0.3 + i * (bh * 0.11);
          ctx.beginPath(); ctx.moveTo(bx + 14, yy); ctx.lineTo(bx + bw - 14, yy); ctx.stroke();
        }
        // герб-щит
        const sx = bx + bw * 0.5, sy = by + bh * 0.44, sw = bw * 0.15;
        ctx.fillStyle = pal.trim;
        ctx.beginPath();
        ctx.moveTo(sx, sy - sw);
        ctx.lineTo(sx + sw, sy - sw * 0.55);
        ctx.lineTo(sx + sw * 0.85, sy + sw * 0.5);
        ctx.lineTo(sx, sy + sw);
        ctx.lineTo(sx - sw * 0.85, sy + sw * 0.5);
        ctx.lineTo(sx - sw, sy - sw * 0.55);
        ctx.closePath(); ctx.fill();
        ctx.strokeStyle = pal.darker; ctx.lineWidth = 1.4; ctx.stroke();
        ctx.fillStyle = pal.darker;
        ctx.beginPath();
        for (let i = 0; i < 5; i++) {
          const a = -Math.PI / 2 + i * TAU / 5;
          const ex = sx + Math.cos(a) * sw * 0.55;
          const ey = sy + Math.sin(a) * sw * 0.55;
          if (i === 0) ctx.moveTo(ex, ey); else ctx.lineTo(ex, ey);
          const a2 = a + Math.PI / 5;
          ctx.lineTo(sx + Math.cos(a2) * sw * 0.24, sy + Math.sin(a2) * sw * 0.24);
        }
        ctx.closePath(); ctx.fill();
        // ворота
        ctx.fillStyle = '#23261d';
        ctx.fillRect(bx + bw * 0.42, by + bh * 0.7, bw * 0.16, bh * 0.16);
        // ящики с боеприпасами
        ctx.fillStyle = '#6d5c3c';
        ctx.fillRect(bx + 7, by + bh * 0.72, 17, 13);
        ctx.strokeStyle = '#40341f'; ctx.lineWidth = 1;
        ctx.strokeRect(bx + 7, by + bh * 0.72, 17, 13);
        drawSandbags(ctx, bx + bw * 0.66, by + bh - 8, 4, pal);
        break;
      }
      case 'nuke': {
        const ccx = bx + bw * 0.5, ccy = by + bh * 0.56;
        // бетонный колодец шахты
        const rg = ctx.createRadialGradient(ccx, ccy, 4, ccx, ccy, bw * 0.32);
        rg.addColorStop(0, '#2b2e26'); rg.addColorStop(0.72, '#494b3e'); rg.addColorStop(1, '#6f6a58');
        ctx.fillStyle = rg;
        ctx.beginPath(); ctx.arc(ccx, ccy, bw * 0.31, 0, TAU); ctx.fill();
        ctx.strokeStyle = 'rgba(22,24,18,.7)'; ctx.lineWidth = 2;
        ctx.beginPath(); ctx.arc(ccx, ccy, bw * 0.31, 0, TAU); ctx.stroke();
        // створки
        ctx.fillStyle = '#76705c';
        roundRect(ctx, ccx - bw * 0.27, ccy - bw * 0.24, bw * 0.26, bw * 0.48, 3); ctx.fill();
        roundRect(ctx, ccx + bw * 0.01, ccy - bw * 0.24, bw * 0.26, bw * 0.48, 3); ctx.fill();
        ctx.strokeStyle = 'rgba(36,34,26,.65)'; ctx.lineWidth = 1.4;
        roundRect(ctx, ccx - bw * 0.27, ccy - bw * 0.24, bw * 0.26, bw * 0.48, 3); ctx.stroke();
        roundRect(ctx, ccx + bw * 0.01, ccy - bw * 0.24, bw * 0.26, bw * 0.48, 3); ctx.stroke();
        ctx.beginPath(); ctx.moveTo(ccx, ccy - bw * 0.24); ctx.lineTo(ccx, ccy + bw * 0.24); ctx.stroke();
        // предупреждающие полосы вокруг
        ctx.save();
        ctx.translate(ccx, ccy);
        for (let i = 0; i < 12; i++) {
          const a = (i / 12) * TAU;
          ctx.fillStyle = i % 2 ? '#d9b25e' : '#2b2b22';
          ctx.save();
          ctx.rotate(a);
          ctx.fillRect(bw * 0.33, -3, bw * 0.06, 6);
          ctx.restore();
        }
        ctx.restore();
        // головная часть ракеты в шахте
        ctx.fillStyle = '#d6d0ba';
        ctx.beginPath();
        ctx.moveTo(ccx, ccy - bw * 0.19);
        ctx.quadraticCurveTo(ccx + bw * 0.07, ccy - bw * 0.03, ccx + bw * 0.05, ccy + bh * 0.18);
        ctx.lineTo(ccx - bw * 0.05, ccy + bh * 0.18);
        ctx.quadraticCurveTo(ccx - bw * 0.07, ccy - bw * 0.03, ccx, ccy - bw * 0.19);
        ctx.closePath(); ctx.fill();
        ctx.fillStyle = '#b4482f';
        ctx.beginPath(); ctx.arc(ccx, ccy - bw * 0.13, bw * 0.045, 0, TAU); ctx.fill();
        ctx.strokeStyle = 'rgba(80,78,64,.5)'; ctx.lineWidth = 1;
        ctx.beginPath(); ctx.moveTo(ccx - bw * 0.06, ccy + bh * 0.08); ctx.lineTo(ccx + bw * 0.06, ccy + bh * 0.08); ctx.stroke();
        // радиационный знак
        const rx = bx + bw * 0.14, ry = by + bh * 0.18, rr = bw * 0.07;
        ctx.fillStyle = '#d9c257';
        ctx.beginPath(); ctx.arc(rx, ry, rr, 0, TAU); ctx.fill();
        ctx.fillStyle = '#22251d';
        ctx.beginPath(); ctx.arc(rx, ry, rr * 0.28, 0, TAU); ctx.fill();
        for (let i = 0; i < 3; i++) {
          const a = -Math.PI / 2 + i * TAU / 3;
          ctx.beginPath();
          ctx.moveTo(rx + Math.cos(a - 0.5) * rr * 0.28, ry + Math.sin(a - 0.5) * rr * 0.28);
          ctx.arc(rx, ry, rr * 0.86, a - 0.5, a + 0.5);
          ctx.lineTo(rx + Math.cos(a + 0.5) * rr * 0.28, ry + Math.sin(a + 0.5) * rr * 0.28);
          ctx.closePath(); ctx.fill();
        }
        // статус
        const ready = !(b.nukeCd > 0);
        ctx.fillStyle = ready ? '#9ff09a' : '#ff6a4a';
        ctx.beginPath(); ctx.arc(bx + bw * 0.86, by + bh * 0.16, 3.2, 0, TAU); ctx.fill();
        if (ready && Math.sin(t * 5) > 0.4) {
          ctx.strokeStyle = 'rgba(159,240,154,.5)'; ctx.lineWidth = 1.5;
          ctx.beginPath(); ctx.arc(bx + bw * 0.86, by + bh * 0.16, 6, 0, TAU); ctx.stroke();
        }
        // трубы охлаждения
        ctx.strokeStyle = '#5b5849'; ctx.lineWidth = 2.4;
        ctx.beginPath(); ctx.moveTo(bx + bw * 0.76, by + bh * 0.6); ctx.lineTo(bx + bw * 0.92, by + bh * 0.6); ctx.stroke();
        ctx.beginPath(); ctx.moveTo(bx + bw * 0.92, by + bh * 0.6); ctx.lineTo(bx + bw * 0.92, by + bh * 0.86); ctx.stroke();
        drawSandbags(ctx, bx + 4, by + bh - 8, 3, pal);
        drawSandbags(ctx, bx + bw - 34, by + bh - 8, 3, pal);
        break;
      }
      case 'repair': {
        // ремонтный ангар
        ctx.fillStyle = pal.dark;
        roundRect(ctx, bx + 6, by + bh * 0.2, bw - 12, bh * 0.63, 5); ctx.fill();
        ctx.fillStyle = pal.body;
        roundRect(ctx, bx + 9, by + bh * 0.23, bw - 18, bh * 0.57, 4); ctx.fill();
        // секционные ворота
        ctx.fillStyle = '#2c2f26';
        ctx.fillRect(bx + bw * 0.24, by + bh * 0.46, bw * 0.52, bh * 0.34);
        ctx.strokeStyle = 'rgba(150,145,120,.4)'; ctx.lineWidth = 1.4;
        for (let i = 0; i < 4; i++) {
          const yy = by + bh * 0.5 + i * (bh * 0.075);
          ctx.beginPath(); ctx.moveTo(bx + bw * 0.25, yy); ctx.lineTo(bx + bw * 0.75, yy); ctx.stroke();
        }
        // кран-балка
        ctx.strokeStyle = '#4b4d40'; ctx.lineWidth = 3;
        ctx.beginPath(); ctx.moveTo(bx + bw * 0.2, by + bh * 0.24); ctx.lineTo(bx + bw * 0.2, by + bh * 0.06); ctx.stroke();
        ctx.beginPath(); ctx.moveTo(bx + bw * 0.2, by + bh * 0.07); ctx.lineTo(bx + bw * 0.82, by + bh * 0.07); ctx.stroke();
        ctx.strokeStyle = '#8a7a4c'; ctx.lineWidth = 1.2;
        ctx.beginPath(); ctx.moveTo(bx + bw * 0.72, by + bh * 0.08); ctx.lineTo(bx + bw * 0.72, by + bh * 0.28); ctx.stroke();
        // ремзнак: зелёный крест
        ctx.fillStyle = 'rgba(18,26,16,.55)';
        ctx.beginPath(); ctx.arc(bx + bw * 0.14, by + bh * 0.42, bw * 0.075, 0, TAU); ctx.fill();
        ctx.fillStyle = '#a8e06f';
        ctx.fillRect(bx + bw * 0.132, by + bh * 0.37, bw * 0.016, bh * 0.1);
        ctx.fillRect(bx + bw * 0.108, by + bh * 0.402, bw * 0.064, bh * 0.025);
        // бочки и инструмент
        ctx.fillStyle = '#7c6a3f';
        ctx.fillRect(bx + bw * 0.83, by + bh * 0.62, 11, 22);
        ctx.strokeStyle = 'rgba(35,28,16,.6)'; ctx.lineWidth = 1;
        ctx.strokeRect(bx + bw * 0.83, by + bh * 0.62, 11, 22);
        ctx.beginPath(); ctx.moveTo(bx + bw * 0.83, by + bh * 0.69); ctx.lineTo(bx + bw * 0.83 + 11, by + bh * 0.69); ctx.stroke();
        drawSandbags(ctx, bx + 6, by + bh - 8, 4, pal);
        break;
      }
      case 'relay':
      case 'airbase':
      case 'bunker':
      case 'emp_array':
      case 'ion_turret':
      case 'aa_battery':
      case 'armor_depot':
      case 'cyber_hub':
        drawDoctrineStructure(ctx, b, bx, by, bw, bh, pal, t);
        break;
    }
  };
  drawDetailed();
  // объёмное освещение поверх деталей: верхний свет, нижняя тень, боковой блик
  const rib = ctx.createLinearGradient(bx, by, bx, by + bh);
  rib.addColorStop(0, 'rgba(255,246,220,.17)');
  rib.addColorStop(0.32, 'rgba(255,246,220,.02)');
  rib.addColorStop(0.72, 'rgba(0,0,0,0)');
  rib.addColorStop(1, 'rgba(8,10,6,.30)');
  ctx.fillStyle = rib;
  ctx.fillRect(bx, by, bw, bh);
  const sideG = ctx.createLinearGradient(bx, by, bx + bw, by);
  sideG.addColorStop(0, 'rgba(255,240,200,.10)');
  sideG.addColorStop(0.5, 'rgba(255,240,200,0)');
  sideG.addColorStop(1, 'rgba(18,22,16,.20)');
  ctx.fillStyle = sideG;
  ctx.fillRect(bx, by, bw, bh);
  // светлая кромка крыши
  ctx.strokeStyle = 'rgba(255,242,214,.22)';
  ctx.lineWidth = 1.2;
  ctx.beginPath(); ctx.moveTo(bx + 4, by + 1); ctx.lineTo(bx + bw - 4, by + 1); ctx.stroke();
  ctx.restore();

  // оборонительная установка поверх
  if (b.def.weapon) {
    const ccx = b.x + b.w / 2, ccy = b.y + b.h / 2;
    ctx.save();
    ctx.translate(ccx, ccy);
    ctx.rotate(b.turret);
    const rec = b.muzzle ? 4 : 0;
    const bt = b.def.visual || b.type;
    if (bt === 'shock_tower') {
      ctx.fillStyle = pal.dark; roundRect(ctx, -22, -18, 44, 36, 8); ctx.fill();
      for (const x of [-12, 12]) {
        ctx.fillStyle = '#567286'; ctx.fillRect(x - 5, -21, 10, 42);
        ctx.strokeStyle = '#93ebff'; ctx.lineWidth = 3;
        for (let i = -16; i <= 16; i += 8) { ctx.beginPath(); ctx.moveTo(x - 7, i); ctx.lineTo(x + 7, i); ctx.stroke(); }
      }
      ctx.shadowColor = '#70dfff'; ctx.shadowBlur = 15; ctx.fillStyle = '#bdffff';
      ctx.beginPath(); ctx.arc(22, 0, 8, 0, TAU); ctx.fill(); ctx.shadowBlur = 0;
    } else if (bt === 'gun_tower') {
      // тумба и бронещиток
      ctx.fillStyle = '#5a5c4d';
      ctx.beginPath(); ctx.arc(0, 0, 13, 0, TAU); ctx.fill();
      ctx.fillStyle = pal.dark;
      ctx.beginPath(); ctx.arc(0, 0, 9, 0, TAU); ctx.fill();
      ctx.fillStyle = pal.body;
      ctx.beginPath();
      ctx.moveTo(-7, -8); ctx.lineTo(5, -6); ctx.lineTo(6, 6); ctx.lineTo(-7, 8);
      ctx.closePath(); ctx.fill();
      ctx.strokeStyle = 'rgba(30,32,26,.5)'; ctx.lineWidth = 1.2; ctx.stroke();
      // пулемёт с коробом
      ctx.fillStyle = '#3a3d33';
      ctx.fillRect(4 - rec, -2.4, 21, 3.4);
      ctx.fillStyle = '#22251d';
      ctx.fillRect(21 - rec, -3.2, 6, 5);
      ctx.fillStyle = '#5c5f4e';
      ctx.fillRect(8 - rec, 1.4, 7, 4.2);
      ctx.fillStyle = '#c9a34c';
      for (let i = 0; i < 3; i++) ctx.fillRect(9 + i * 1.7, 2.6, 1, 1.7);
    } else if (bt === 'rocket_tower') {
      // пусковая шахта
      ctx.fillStyle = '#4e5046';
      ctx.beginPath(); ctx.arc(0, 0, 15, 0, TAU); ctx.fill();
      ctx.fillStyle = pal.dark;
      roundRect(ctx, -13, -11, 26, 22, 4); ctx.fill();
      ctx.strokeStyle = 'rgba(15,18,14,.7)'; ctx.lineWidth = 1.4; ctx.stroke();
      // направляющие и ракеты
      ctx.fillStyle = '#20231c';
      for (let row = 0; row < 2; row++) {
        for (let col = 0; col < 2; col++) {
          roundRect(ctx, -6 + col * 8, -8 + row * 8, 7, 6, 1.5); ctx.fill();
        }
      }
      ctx.fillStyle = pal.accent;
      ctx.fillRect(-5, -7, 2, 4);
      ctx.fillRect(-5, 1, 2, 4);
      ctx.fillStyle = '#2b2e25';
      ctx.fillRect(8 - rec, -7, 9, 14);
      ctx.strokeStyle = 'rgba(160,155,130,.4)'; ctx.lineWidth = 1.2;
      for (let i = 0; i < 3; i++) {
        ctx.beginPath(); ctx.moveTo(9 - rec, -5 + i * 4.4); ctx.lineTo(16 - rec, -5 + i * 4.4); ctx.stroke();
      }
    } else if (bt === 'ion_turret') {
      ctx.fillStyle = '#4e5046';
      ctx.beginPath(); ctx.arc(0, 0, 16, 0, TAU); ctx.fill();
      ctx.fillStyle = pal.dark;
      roundRect(ctx, -12, -10, 24, 20, 5); ctx.fill();
      ctx.strokeStyle = 'rgba(16,20,22,.7)'; ctx.lineWidth = 1.2; ctx.stroke();
      ctx.fillStyle = '#3b3f45';
      ctx.fillRect(5 - rec, -3.4, 34, 6.8);
      ctx.fillStyle = pal.accent;
      ctx.fillRect(36 - rec, -4.2, 5, 8.4);
      ctx.fillStyle = '#1b2a38';
      ctx.beginPath(); ctx.arc(0, 0, 7, 0, TAU); ctx.fill();
      ctx.fillStyle = `rgba(120,245,255,${0.6 + 0.35 * Math.sin(t * 6)})`;
      ctx.beginPath(); ctx.arc(0, 0, 4.2, 0, TAU); ctx.fill();
      ctx.strokeStyle = 'rgba(150,245,255,.4)'; ctx.lineWidth = 1.2;
      ctx.beginPath(); ctx.arc(0, 0, 10, 0, TAU); ctx.stroke();
    } else if (bt === 'aa_battery') {
      ctx.fillStyle = '#4e5046';
      ctx.beginPath(); ctx.arc(0, 0, 15, 0, TAU); ctx.fill();
      ctx.fillStyle = pal.dark;
      roundRect(ctx, -13, -12, 26, 24, 4); ctx.fill();
      ctx.strokeStyle = 'rgba(14,18,16,.7)'; ctx.lineWidth = 1.2; ctx.stroke();
      for (let row = 0; row < 2; row++) {
        for (let col = 0; col < 2; col++) {
          ctx.fillStyle = '#20231c';
          roundRect(ctx, -7 + col * 8, -9 + row * 9, 6, 7, 1.4); ctx.fill();
          ctx.fillStyle = pal.accent;
          ctx.fillRect(-6 + col * 8, -8 + row * 9, 4, 2);
        }
      }
      ctx.fillStyle = pal.trim;
      ctx.fillRect(-12, 10, 24, 2.4);
    } else if (bt === 'bunker') {
      ctx.fillStyle = '#4e5046';
      ctx.beginPath(); ctx.arc(0, 0, 16, 0, TAU); ctx.fill();
      ctx.fillStyle = pal.dark;
      ctx.beginPath();
      ctx.moveTo(-12, -11); ctx.lineTo(10, -9); ctx.lineTo(14, 0); ctx.lineTo(10, 9); ctx.lineTo(-12, 11);
      ctx.closePath(); ctx.fill();
      ctx.strokeStyle = 'rgba(18,22,18,.65)'; ctx.lineWidth = 1.4; ctx.stroke();
      ctx.fillStyle = '#33362e';
      ctx.fillRect(8 - rec, -5.6, 24, 4.2);
      ctx.fillRect(8 - rec, 1.4, 24, 4.2);
      ctx.fillStyle = pal.accent;
      ctx.fillRect(-8, -2, 10, 4);
    } else if (bt === 'emp_array') {
      ctx.fillStyle = '#3b344f';
      ctx.beginPath(); ctx.arc(0, 0, 15, 0, TAU); ctx.fill();
      ctx.strokeStyle = pal.accent; ctx.lineWidth = 2;
      for (let i = 0; i < 3; i++) {
        ctx.beginPath(); ctx.arc(0, 0, 5 + i * 4.2, t * 1.6 + i, t * 1.6 + i + 4.4); ctx.stroke();
      }
      ctx.fillStyle = '#1a1730';
      ctx.beginPath(); ctx.arc(0, 0, 5, 0, TAU); ctx.fill();
      ctx.fillStyle = `rgba(201,179,255,${0.6 + 0.35 * Math.sin(t * 8)})`;
      ctx.beginPath(); ctx.arc(0, 0, 3, 0, TAU); ctx.fill();
      ctx.fillStyle = pal.dark;
      ctx.fillRect(10 - rec, -3, 18, 6);
      ctx.fillStyle = pal.trim;
      ctx.fillRect(25 - rec, -4, 4, 8);
    } else {
      // основа
      ctx.fillStyle = '#5a5c4d';
      ctx.beginPath(); ctx.arc(0, 0, 17, 0, TAU); ctx.fill();
      ctx.fillStyle = pal.dark;
      ctx.beginPath(); ctx.arc(0, 0, 13, 0, TAU); ctx.fill();
      // стволы
      ctx.fillStyle = '#3a3d33';
      ctx.fillRect(6 - rec, -4.5, 27, 3.4);
      ctx.fillRect(6 - rec, 1.1, 27, 3.4);
      ctx.fillStyle = '#22251d';
      ctx.fillRect(30 - rec, -5.2, 5, 4.8);
      ctx.fillRect(30 - rec, 0.4, 5, 4.8);
      // броня
      ctx.fillStyle = pal.body;
      ctx.beginPath();
      ctx.moveTo(-10, -11); ctx.lineTo(7, -9); ctx.lineTo(11, 0); ctx.lineTo(7, 9); ctx.lineTo(-10, 11); ctx.lineTo(-14, 0);
      ctx.closePath(); ctx.fill();
      ctx.strokeStyle = 'rgba(30,32,26,.5)'; ctx.lineWidth = 1.5; ctx.stroke();
      ctx.fillStyle = pal.trim;
      ctx.fillRect(-8, -2, 10, 4);
    }
    ctx.restore();
    if (b.muzzle > 0) {
      const len = bt === 'gun_tower' ? 28 : bt === 'rocket_tower' ? 18 : bt === 'ion_turret' ? 40 : bt === 'bunker' ? 30 : bt === 'emp_array' ? 28 : bt === 'aa_battery' ? 16 : 34;
      const mx = ccx + Math.cos(b.turret) * len, my = ccy + Math.sin(b.turret) * len;
      const scale = bt === 'gun_tower' ? 0.8 : bt === 'rocket_tower' ? 1.25 : bt === 'ion_turret' ? 1.3 : bt === 'emp_array' ? 1.2 : 1.1;
      drawMuzzleFlash(mx, my, b.turret, scale);
    }
  }

  // командный флаг
  if (b.type === 'command') {
    ctx.save();
    ctx.strokeStyle = '#2c2f28'; ctx.lineWidth = 2;
    ctx.beginPath(); ctx.moveTo(b.x + b.w - 26, b.y + 28); ctx.lineTo(b.x + b.w - 26, b.y + b.h - 20); ctx.stroke();
    ctx.fillStyle = pal.trim;
    ctx.beginPath();
    ctx.moveTo(b.x + b.w - 26, b.y + 30);
    const fw = 22 + Math.sin(t * 2.6) * 3;
    ctx.lineTo(b.x + b.w - 26 + fw, b.y + 36);
    ctx.lineTo(b.x + b.w - 26, b.y + 44);
    ctx.closePath(); ctx.fill();
    ctx.restore();
  }

  // радиус ремонта
  if (b.def.repair && b.selected) {
    ctx.save();
    ctx.strokeStyle = 'rgba(168,224,111,.42)';
    ctx.lineWidth = 1.6;
    ctx.setLineDash([7, 6]);
    ctx.beginPath(); ctx.arc(b.cx, b.cy, 190, 0, TAU); ctx.stroke();
    ctx.setLineDash([]);
    ctx.restore();
  }

  // попадание
  if (b.hitFlash > 0) {
    ctx.save();
    ctx.globalAlpha = b.hitFlash * 3;
    ctx.fillStyle = 'rgba(255,235,200,.4)';
    roundRect(ctx, b.x, b.y, b.w, b.h, 8); ctx.fill();
    ctx.restore();
  }

  // строительство
  if (b.constructing) {
    ctx.save();
    ctx.globalAlpha = 0.45;
    ctx.fillStyle = 'rgba(30,32,24,.65)';
    roundRect(ctx, b.x + 8, b.y + 10, b.w - 16, b.h - 16, 6); ctx.fill();
    ctx.globalAlpha = 0.75;
    ctx.strokeStyle = '#d9b25e'; ctx.lineWidth = 2;
    ctx.setLineDash([6, 5]);
    ctx.strokeRect(b.x + 5, b.y + 5, b.w - 10, b.h - 10);
    ctx.setLineDash([]);
    // леса
    ctx.strokeStyle = 'rgba(220,180,105,.65)'; ctx.lineWidth = 1.6;
    for (let i = 0; i < 3; i++) {
      ctx.beginPath();
      ctx.moveTo(b.x + 8 + i * (b.w - 16) / 2, b.y + 8);
      ctx.lineTo(b.x + 8 + i * (b.w - 16) / 2, b.y + b.h - 8);
      ctx.stroke();
    }
    ctx.globalAlpha = 1;
    // прогресс
    healthBar(b.cx, b.y - 12, Math.max(46, b.w * 0.6), b.progress, 5, 'rgba(255,200,97,.5)');
    ctx.restore();
  } else {
    const ratio = b.hp / b.maxHp;
    if (ratio < 0.99 || b.selected) {
      const wbar = Math.max(46, b.w * 0.55);
      healthBar(b.cx, b.y - 10, wbar, ratio, 5, 'rgba(0,0,0,.6)');
    }
    if (b.captureProgress > 0) {
      healthBar(b.cx, b.y + b.h + 8, Math.max(50, b.w * 0.6), clamp(b.captureProgress, 0, 1), 5, 'rgba(0,0,0,.55)', '#7fe8df');
      ctx.save();
      ctx.fillStyle = '#9ff0ff';
      ctx.font = 'bold 9px system-ui,sans-serif';
      ctx.textAlign = 'center';
      ctx.fillText('ВЗЛОМ ' + Math.round(b.captureProgress * 100) + '%', b.cx, b.y + b.h + 24);
      ctx.restore();
    }
    if (b.hp < b.maxHp * 0.5) {
      // копоть
      ctx.save();
      ctx.globalAlpha = 0.2;
      ctx.fillStyle = '#1c1913';
      const n = Math.floor((1 - ratio) * 8);
      for (let i = 0; i < n; i++) {
        const px = b.x + ((i * 97) % Math.floor(b.w));
        const py = b.y + ((i * 53) % Math.floor(b.h));
        ctx.beginPath(); ctx.ellipse(px, py, 12, 7, i, 0, TAU); ctx.fill();
      }
      ctx.restore();
    }
  }

  if (b.selected) bracket(b.cx, b.cy, Math.max(b.w, b.h) * 0.55, '#b8ef7c', 2, 0.6 + Math.sin(t * 5) * 0.25);
}

function drawSandbags(ctx, x, y, n, pal) {
  for (let i = 0; i < n; i++) {
    ctx.fillStyle = i % 2 ? '#9a8b60' : '#887a50';
    roundRect(ctx, x + i * 9, y + (i % 2) * 2, 11, 5, 2.5);
    ctx.fill();
    ctx.strokeStyle = 'rgba(40,34,20,.35)'; ctx.lineWidth = 0.8;
    ctx.stroke();
  }
}

/* ── юниты ───────────────────────────────────────────────── */
function drawUnit(u) {
  const ctx = CTX;
  const lift = u.def.flying ? (u.def.alt || 0) : 0;
  const vy = u.y - lift;
  const spriteType = u.def.sprite || u.type;
  const visual = u.def.visual || u.type;
  const img = u.def.customVisual ? null : (SPRITES.map[spriteType] || spriteForType(spriteType, 'unit', u.def));
  const size = u.def.flying ? Math.max(56, u.r * 3.2) : Math.max(44, u.r * 2.8);
  const drew = drawSprite(img, u.x, vy, size, size, 1, u.def.flying ? u.facing + Math.PI/2 : 0);
  if (!drew) {
    if (visual === 'rifle' || visual === 'mg' || visual === 'rpg' || visual === 'sniper' || visual === 'hacker' || visual === 'specter' || visual === 'cyber_commando') drawInfantry(u);
    else if (visual === 'scout') drawScout(u);
    else if (visual === 'artillery') drawArtillery(u);
    else if (visual === 'harvester') drawHarvester(u);
    else if (u.def.tankClass || visual === 'juggernaut' || visual === 'ram_tank') {
      drawTank(u);
      if (u.def.silhouette) {
        ctx.save(); ctx.translate(u.x, u.y); ctx.rotate(u.turret);
        const colors = { light: '#8ee5c0', siege: '#e5bd7e', aa: '#95ceff', flame: '#ff7f4f', rail: '#ceafff', shock: '#80f5ff' };
        ctx.fillStyle = colors[u.def.silhouette]; ctx.fillRect(-10, -10, 13, 3);
        ctx.strokeStyle = colors[u.def.silhouette]; ctx.lineWidth = 2;
        if (u.def.silhouette === 'aa') { for (const y of [-6, 6]) { ctx.beginPath(); ctx.moveTo(4, y); ctx.lineTo(35, y); ctx.stroke(); } }
        if (u.def.silhouette === 'shock' || u.def.silhouette === 'rail') { ctx.beginPath(); ctx.arc(13, 0, 9, 0, TAU); ctx.stroke(); }
        ctx.restore();
      }
    }
    else if (visual === 'heli' || visual === 'emp_drone' || visual === 'stratos_gunship') drawHeli(u);
    else if (visual === 'plane' || visual === 'vector_jet' || visual === 'stratos_bomber') drawPlane(u);
  }
  if (u.def.tankClass && u.damageZones) {
    const trackRatio = clamp(u.damageZones.tracks / Math.max(1, u.maxHp * .28), 0, 1);
    const turretRatio = clamp(u.damageZones.turret / Math.max(1, u.maxHp * .3), 0, 1);
    if (trackRatio < .82 || u.tracksDisabled) {
      ctx.save(); ctx.translate(u.x, u.y); ctx.rotate(u.facing);
      ctx.strokeStyle = u.tracksDisabled ? '#e56d69' : '#d6a36b'; ctx.lineWidth = 2.2;
      for (const side of [-1, 1]) {
        ctx.beginPath(); ctx.moveTo(-17, side * (u.r * .55));
        ctx.lineTo(-8, side * (u.r * .55) - 2); ctx.lineTo(1, side * (u.r * .55) + 2);
        ctx.lineTo(11, side * (u.r * .55) - 1); ctx.stroke();
      }
      if (u.tracksDisabled) {
        ctx.fillStyle = '#ff8a78'; ctx.font = 'bold 8px monospace'; ctx.textAlign = 'center';
        ctx.fillText('ГУСЕНИЦЫ', 0, u.r + 13);
      }
      ctx.restore();
    }
    if (u.turretDisabled || turretRatio < .82) {
      ctx.save(); ctx.translate(u.x, u.y); ctx.rotate(u.turret || u.facing);
      ctx.fillStyle = u.turretDisabled ? '#ff5549' : '#e7b66d';
      ctx.shadowColor = ctx.fillStyle; ctx.shadowBlur = u.turretDisabled ? 10 : 4;
      ctx.beginPath(); ctx.arc(-7, -8, u.turretDisabled ? 3.1 : 2.2, 0, TAU); ctx.fill();
      if (u.turretDisabled) { ctx.strokeStyle = '#ff9a83'; ctx.lineWidth = 1.6; ctx.beginPath(); ctx.moveTo(-11,-12); ctx.lineTo(-3,-4); ctx.moveTo(-3,-12); ctx.lineTo(-11,-4); ctx.stroke(); }
      ctx.restore();
    }
  }
  if (u.stunned > 0) {
    ctx.save(); ctx.strokeStyle = '#93ebff'; ctx.lineWidth = 2; ctx.setLineDash([4, 4]);
    ctx.beginPath(); ctx.ellipse(u.x, vy, u.r + 8, u.r + 5, G.time * 3, 0, TAU); ctx.stroke(); ctx.setLineDash([]);
    ctx.fillStyle = '#c7faff'; ctx.font = 'bold 10px monospace'; ctx.textAlign = 'center'; ctx.fillText('ЭМИ ' + u.stunned.toFixed(1), u.x, vy - u.r - 20); ctx.restore();
  }
  if (u.type === 'hacker' && u.selected) {
    ctx.save(); ctx.strokeStyle = 'rgba(134,229,255,.3)'; ctx.lineWidth = 1; ctx.setLineDash([8, 9]);
    ctx.beginPath(); ctx.arc(u.x, u.y, hackerRange(u), 0, TAU); ctx.stroke(); ctx.setLineDash([]);
    ctx.fillStyle = '#b8f8ea'; ctx.font = 'bold 10px monospace'; ctx.textAlign = 'center'; ctx.fillText('LV.' + hackerLevel(u), u.x, vy - 26); ctx.restore();
  }
  if (u.selected) {
    const rr = Math.max(14, u.r + 5);
    bracket(u.x, vy, rr, '#b8ef7c', 1.8, 0.6 + Math.sin(G.time * 5 + u.id) * 0.25);
  }
  if (u.hp < u.maxHp && !u.dead) {
    const wbar = Math.max(26, u.r * 2 + 6);
    healthBar(u.x, vy - u.r - 12, wbar, u.hp / u.maxHp, 4, 'rgba(0,0,0,.65)');
  }
  if (u.hitFlash > 0) {
    ctx.save();
    ctx.globalAlpha = u.hitFlash * 4;
    ctx.fillStyle = '#ffe9c2';
    ctx.beginPath(); ctx.arc(u.x, vy, u.r + 4, 0, TAU); ctx.fill();
    ctx.restore();
  }
}

function drawInfantry(u) {
  const ctx = CTX;
  const pal = palFor(u.side);
  const vt = u.def.visual || u.type;
  const bob = u.moving ? Math.sin(u.walk) * 0.9 : Math.sin(G.time * 1.7 + u.id) * 0.25;
  shadowEllipse(u.x, u.y + 2, 11, 6, 0.34, 7);
  ctx.save();
  ctx.translate(u.x, u.y + bob);
  ctx.rotate(u.facing);
  const stride = u.moving ? Math.sin(u.walk) * 4.5 : Math.sin(G.time * 1.5 + u.id) * 0.5;

  // ноги
  ctx.strokeStyle = pal.darker; ctx.lineWidth = 3.4; ctx.lineCap = 'round';
  ctx.beginPath(); ctx.moveTo(-1, -2.4); ctx.lineTo(-8 + stride * 0.6, -4.2); ctx.stroke();
  ctx.beginPath(); ctx.moveTo(-1, 2.4); ctx.lineTo(-8 - stride * 0.6, 4.2); ctx.stroke();
  // ботинки
  ctx.fillStyle = '#2b261b';
  ctx.beginPath(); ctx.arc(-8 + stride * 0.6, -4.4, 2.1, 0, TAU); ctx.fill();
  ctx.beginPath(); ctx.arc(-8 - stride * 0.6, 4.4, 2.1, 0, TAU); ctx.fill();

  // рюкзак
  ctx.fillStyle = pal.dark;
  roundRect(ctx, -10, -4.2, 5, 8.4, 2); ctx.fill();
  // торс
  const tg = ctx.createLinearGradient(-4, -6, 7, 6);
  tg.addColorStop(0, pal.body2); tg.addColorStop(0.55, pal.body); tg.addColorStop(1, pal.dark);
  ctx.fillStyle = tg;
  ctx.beginPath(); ctx.ellipse(0, 0, 7.6, 5.6, 0, 0, TAU); ctx.fill();
  ctx.strokeStyle = 'rgba(20,22,16,.45)'; ctx.lineWidth = 1; ctx.stroke();
  // разгрузка
  ctx.fillStyle = 'rgba(40,42,30,.75)';
  ctx.fillRect(-1, -3.6, 4.5, 7.2);
  ctx.fillStyle = pal.accent;
  ctx.fillRect(-3.4, -5.2, 2.2, 2.2);
  // руки
  ctx.strokeStyle = pal.body2; ctx.lineWidth = 2.8; ctx.lineCap = 'round';
  ctx.beginPath(); ctx.moveTo(2, -4.6); ctx.lineTo(8.4, -2.6); ctx.stroke();
  ctx.beginPath(); ctx.moveTo(2, 4.4); ctx.lineTo(9.6, 1.4); ctx.stroke();
  // оружие / снаряжение
  if (vt === 'hacker') {
    // ноутбук с мерцающим экраном
    ctx.fillStyle = '#272b23';
    roundRect(ctx, 3.5, 1.2, 10.5, 5.4, 1.4); ctx.fill();
    ctx.strokeStyle = 'rgba(12,16,12,.6)'; ctx.lineWidth = 0.8; ctx.stroke();
    ctx.fillStyle = '#12302c';
    roundRect(ctx, 5, -3.8, 8.6, 5.4, 1.1); ctx.fill();
    ctx.fillStyle = `rgba(130,255,225,${0.62 + 0.22 * Math.sin(G.time * 9 + u.id)})`;
    roundRect(ctx, 5.8, -3.1, 7, 4, 0.6); ctx.fill();
    ctx.strokeStyle = 'rgba(30,90,80,.8)'; ctx.lineWidth = 0.6;
    for (let i = 0; i < 3; i++) {
      ctx.beginPath(); ctx.moveTo(6.3, -2.4 + i * 1.1); ctx.lineTo(12.2, -2.4 + i * 1.1); ctx.stroke();
    }
    // антенна на рюкзаке
    ctx.strokeStyle = '#777c66'; ctx.lineWidth = 1.1;
    ctx.beginPath(); ctx.moveTo(-9.5, -5); ctx.lineTo(-12, -14.5); ctx.stroke();
    ctx.fillStyle = Math.sin(G.time * 7 + u.id) > 0.3 ? '#9ff0ff' : 'rgba(120,220,210,.25)';
    ctx.beginPath(); ctx.arc(-12, -14.8, 1.6, 0, TAU); ctx.fill();
  } else if (vt === 'rpg') {
    ctx.fillStyle = '#43483a';
    ctx.fillRect(-3, -4.6, 18, 3.2);
    ctx.fillStyle = '#2a2d24';
    ctx.fillRect(13, -5, 5, 4);
    ctx.fillStyle = '#b4482f';
    ctx.beginPath();
    ctx.moveTo(17, -5.6); ctx.lineTo(21.5, -3.4); ctx.lineTo(17, -1.2);
    ctx.closePath(); ctx.fill();
    ctx.strokeStyle = 'rgba(200,200,170,.35)'; ctx.lineWidth = 1;
    ctx.beginPath(); ctx.moveTo(-2, -3.1); ctx.lineTo(14, -3.1); ctx.stroke();
  } else if (vt === 'mg') {
    // сошки
    ctx.strokeStyle = '#2a2d24'; ctx.lineWidth = 1.3;
    ctx.beginPath(); ctx.moveTo(8, 0); ctx.lineTo(13, 5.2); ctx.stroke();
    ctx.beginPath(); ctx.moveTo(8, 0); ctx.lineTo(13, -5.2); ctx.stroke();
    // корпус пулемёта и ствол
    ctx.fillStyle = '#3a3d33';
    ctx.fillRect(1, -2.3, 17, 3.2);
    ctx.fillStyle = '#24271f';
    ctx.fillRect(16.5, -3, 4.6, 4.6);
    ctx.fillStyle = '#5c5f4e';
    ctx.fillRect(6, 1.8, 8, 4.6);
    // лента с патронами
    ctx.fillStyle = '#c9a34c';
    for (let i = 0; i < 4; i++) ctx.fillRect(7 + i * 1.7, 3.1, 1, 1.8);
    // дымок при стрельбе
    if (u.muzzle > 0) {
      ctx.fillStyle = 'rgba(230,220,190,.5)';
      ctx.beginPath(); ctx.arc(22, 0, 2.2, 0, TAU); ctx.fill();
    }
  } else if (vt === 'specter') {
    ctx.save();
    ctx.globalAlpha = 0.28;
    ctx.fillStyle = pal.trim;
    ctx.beginPath(); ctx.ellipse(-2, 0, 12, 9, 0, 0, TAU); ctx.fill();
    ctx.restore();
    ctx.fillStyle = '#23261f';
    ctx.fillRect(1, -1.2, 24, 1.8);
    ctx.fillStyle = '#171a15';
    ctx.fillRect(24, -1.7, 5, 2.8);
    ctx.fillStyle = pal.accent;
    ctx.fillRect(10, -3.7, 5, 2.3);
    ctx.fillStyle = 'rgba(120,245,255,.85)';
    if (Math.sin(G.time * 4 + u.id) > 0.55) { ctx.beginPath(); ctx.arc(11.5, -2.5, 1.3, 0, TAU); ctx.fill(); }
  } else if (vt === 'cyber_commando') {
    ctx.fillStyle = '#2e2744';
    ctx.fillRect(1, -2.2, 19, 4.4);
    ctx.fillStyle = '#6c58b8';
    ctx.fillRect(18, -2.8, 6, 5.4);
    ctx.fillStyle = '#c9b3ff';
    ctx.fillRect(4, -4.8, 6, 2.2);
    ctx.strokeStyle = '#9b7bff'; ctx.lineWidth = 1.3;
    for (let i = 0; i < 3; i++) {
      ctx.beginPath(); ctx.arc(10 + i * 3, 0, 2.4 + Math.sin(G.time * 8 + u.id + i) * 0.4, 0, TAU); ctx.stroke();
    }
    ctx.fillStyle = 'rgba(200,175,255,.75)';
    ctx.beginPath(); ctx.arc(22, 0, 1.4, 0, TAU); ctx.fill();
  } else if (vt === 'sniper') {
    // длинная винтовка с оптикой
    ctx.fillStyle = '#2c2f26';
    ctx.fillRect(1, -1.1, 19, 1.9);
    ctx.fillStyle = '#20231c';
    ctx.fillRect(19.5, -1.6, 4.6, 3);
    ctx.fillStyle = '#4b4f41';
    ctx.fillRect(9, -3.3, 5, 2.1);
    ctx.fillStyle = '#20231c';
    ctx.fillRect(10.2, -3.8, 2.6, 1);
    ctx.fillStyle = '#d8b878';
    ctx.fillRect(14, -2.7, 1.6, 1.1);
    if (Math.sin(G.time * 4 + u.id) > 0.88) {
      ctx.fillStyle = 'rgba(200,245,255,.85)';
      ctx.beginPath(); ctx.arc(14, -2.2, 1.5, 0, TAU); ctx.fill();
    }
  } else {
    ctx.fillStyle = '#2c2f26';
    ctx.fillRect(3, -1.5, 14, 2.4);
    ctx.fillRect(8, 0.8, 3.2, 3.6);
    ctx.fillStyle = '#4b4f41';
    ctx.fillRect(5, -2.6, 4, 1.2);
    ctx.fillStyle = '#d8b878';
    ctx.fillRect(15.4, -1.2, 3.4, 1.6);
  }
  // вспышка выстрела у пехоты
  if (u.muzzle > 0 && u.type !== 'hacker') {
    const tip = vt === 'rpg' ? 21 : (vt === 'sniper' || vt === 'specter') ? 24 : vt === 'cyber_commando' ? 23 : vt === 'mg' ? 21 : 18.5;
    const sc = vt === 'rpg' ? 0.6 : (vt === 'sniper' || vt === 'specter') ? 0.5 : vt === 'cyber_commando' ? 0.7 : vt === 'mg' ? 0.5 : 0.55;
    drawMuzzleFlash(tip, 0, 0, sc);
  }
  // голова/шлем
  ctx.fillStyle = pal.dark;
  ctx.beginPath(); ctx.arc(2.4, 0, 4.6, 0, TAU); ctx.fill();
  const hg = ctx.createRadialGradient(1, -1.6, 0.5, 2.4, 0, 4.6);
  hg.addColorStop(0, pal.body2); hg.addColorStop(0.7, pal.body); hg.addColorStop(1, pal.dark);
  ctx.fillStyle = hg;
  ctx.beginPath(); ctx.arc(2.1, 0, 3.8, 0, TAU); ctx.fill();
  ctx.strokeStyle = 'rgba(20,24,18,.5)'; ctx.lineWidth = 0.9; ctx.stroke();
  ctx.fillStyle = 'rgba(255,255,255,.16)';
  ctx.beginPath(); ctx.arc(1.2, -1.4, 1.5, 0, TAU); ctx.fill();
  ctx.restore();
}

function drawTank(u) {
  const ctx = CTX;
  const pal = palFor(u.side);
  const vt = u.def.visual || u.type;
  const heavy = u.type === 'heavy_tank' || vt === 'juggernaut';
  const rocket = u.type === 'rocket_tank';
  shadowEllipse(u.x, u.y + 4, heavy ? 35 : 31, heavy ? 21 : 19, 0.4, heavy ? 24 : 20);
  ctx.save();
  ctx.translate(u.x, u.y + (u.moving ? Math.sin(u.walk * 2.2) * 0.9 : 0));
  ctx.rotate(u.facing);
  if (heavy) ctx.scale(1.12, 1.12);
  if (u.def.silhouette === 'light') ctx.scale(0.82, 0.82);
  if (u.def.silhouette === 'siege' || u.def.silhouette === 'rail') ctx.scale(1.12, 0.94);
  // надгусеничные полки
  for (const side of [-1, 1]) {
    const yy = side * (heavy ? 13.5 : 13);
    const fg = ctx.createLinearGradient(0, yy - 8, 0, yy + 8);
    fg.addColorStop(0, pal.dark);
    fg.addColorStop(0.5, pal.body);
    fg.addColorStop(1, pal.darker);
    ctx.fillStyle = fg;
    roundRect(ctx, heavy ? -28 : -26, yy - 7.4, heavy ? 57 : 53, 14.8, 3.5); ctx.fill();
    ctx.strokeStyle = 'rgba(16,20,16,.5)'; ctx.lineWidth = 1; ctx.stroke();
  }
  // гусеницы
  for (const side of [-1, 1]) {
    const yy = side * (heavy ? 13 : 12.5);
    ctx.fillStyle = '#1d1f1a';
    roundRect(ctx, heavy ? -27 : -25, yy - 6, heavy ? 55 : 51, 12, 4); ctx.fill();
    ctx.strokeStyle = '#3c3f34'; ctx.lineWidth = 1;
    ctx.stroke();
    // грунтозацепы
    ctx.strokeStyle = 'rgba(140,136,112,.45)'; ctx.lineWidth = 1.3;
    const n = heavy ? 9 : 8;
    for (let i = 0; i < n; i++) {
      const tx = (heavy ? -23 : -21) + i * 6.6 + ((u.walk * 3) % 6.6);
      ctx.beginPath(); ctx.moveTo(tx, yy - 4.8); ctx.lineTo(tx, yy + 4.8); ctx.stroke();
    }
    // катки с бликом
    const rollers = heavy ? 5 : 4;
    for (let i = 0; i < rollers; i++) {
      const cx = (heavy ? -20 : -18) + i * 12, cy = yy;
      ctx.fillStyle = 'rgba(95,92,74,.55)';
      ctx.beginPath(); ctx.arc(cx, cy, 3.6, 0, TAU); ctx.fill();
      ctx.fillStyle = 'rgba(190,185,155,.5)';
      ctx.beginPath(); ctx.arc(cx - 0.8, cy - 0.9, 1.2, 0, TAU); ctx.fill();
    }
    // верхний блик гусеницы
    ctx.strokeStyle = 'rgba(215,210,180,.18)'; ctx.lineWidth = 1;
    ctx.beginPath(); ctx.moveTo(heavy ? -25 : -23, yy - 5.4); ctx.lineTo(heavy ? 26 : 24, yy - 5.4); ctx.stroke();
  }
  // корпус
  const hull = heavy
    ? [[28, -10], [21, -15], [-24, -15], [-28, -9], [-28, 9], [-24, 15], [21, 15], [28, 10]]
    : [[26, -9], [20, -13], [-22, -13], [-26, -8], [-26, 8], [-22, 13], [20, 13], [26, 9]];
  const hg = ctx.createLinearGradient(0, -16, 0, 16);
  hg.addColorStop(0, pal.body2); hg.addColorStop(0.42, pal.body); hg.addColorStop(1, pal.dark);
  ctx.fillStyle = hg;
  ctx.beginPath();
  ctx.moveTo(hull[0][0], hull[0][1]);
  for (let i = 1; i < hull.length; i++) ctx.lineTo(hull[i][0], hull[i][1]);
  ctx.closePath(); ctx.fill();
  ctx.strokeStyle = 'rgba(18,22,18,.65)'; ctx.lineWidth = 1.5; ctx.stroke();
  // камуфляж и потёртости под обрезкой корпуса
  ctx.save();
  ctx.clip();
  ctx.globalAlpha = 0.26;
  ctx.fillStyle = pal.dark;
  ctx.beginPath(); ctx.ellipse(-12, -6, 11, 5, 0.4, 0, TAU); ctx.fill();
  ctx.beginPath(); ctx.ellipse(8, 7, 9, 4, -0.3, 0, TAU); ctx.fill();
  ctx.beginPath(); ctx.ellipse(-2, -10, 7, 3, 0.2, 0, TAU); ctx.fill();
  ctx.globalAlpha = 0.3;
  ctx.fillStyle = pal.darker;
  ctx.fillRect(-28, 9, 58, 5);
  // расшивка бронелистов
  ctx.globalAlpha = 0.35;
  ctx.strokeStyle = 'rgba(20,26,22,.9)'; ctx.lineWidth = 0.8;
  ctx.beginPath();
  ctx.moveTo(18, -11); ctx.lineTo(18, 11);
  ctx.moveTo(-16, -13); ctx.lineTo(-16, 13);
  ctx.stroke();
  // заклёпки
  ctx.globalAlpha = 0.5;
  ctx.fillStyle = 'rgba(220,222,200,.55)';
  for (let i = 0; i < 4; i++) {
    ctx.beginPath(); ctx.arc(12 - i * 7, -11.6, 0.9, 0, TAU); ctx.fill();
    ctx.beginPath(); ctx.arc(12 - i * 7, 11.6, 0.9, 0, TAU); ctx.fill();
  }
  ctx.restore();
  // тяжёлые бронеплиты и экраны
  if (heavy) {
    ctx.save();
    ctx.globalAlpha = 0.5;
    ctx.fillStyle = pal.darker;
    ctx.fillRect(-24, -15, 6, 30);
    ctx.fillRect(17, -15, 6, 30);
    ctx.strokeStyle = pal.trim; ctx.lineWidth = 1;
    ctx.strokeRect(-24, -15, 6, 30);
    ctx.strokeRect(17, -15, 6, 30);
    ctx.restore();
  }
  // моторный отсек с решёткой
  ctx.save();
  ctx.strokeStyle = 'rgba(20,24,18,.5)'; ctx.lineWidth = 1;
  for (let i = 0; i < 4; i++) {
    ctx.beginPath();
    ctx.moveTo(-23 + i * 2.6, -9);
    ctx.lineTo(-23 + i * 2.6, 9);
    ctx.stroke();
  }
  ctx.restore();
  // ящик ЗИП и инструмент
  ctx.fillStyle = '#4d4c3d';
  roundRect(ctx, -21, 7.2, 9, 4.6, 1.4); ctx.fill();
  ctx.strokeStyle = 'rgba(22,24,18,.55)'; ctx.lineWidth = 0.8; ctx.stroke();
  // фары и габариты
  ctx.fillStyle = 'rgba(255,236,170,.9)';
  ctx.beginPath(); ctx.ellipse(21.5, -8, 2.1, 1.4, 0, 0, TAU); ctx.fill();
  ctx.beginPath(); ctx.ellipse(21.5, 8, 2.1, 1.4, 0, 0, TAU); ctx.fill();
  ctx.fillStyle = 'rgba(255,90,60,.7)';
  ctx.fillRect(-24.5, -9.6, 1.8, 1.8);
  ctx.fillRect(-24.5, 7.8, 1.8, 1.8);
  // блики и люки
  ctx.strokeStyle = 'rgba(255,255,255,.2)'; ctx.lineWidth = 1.4;
  ctx.beginPath(); ctx.moveTo(19, -9.6); ctx.lineTo(-20, -9.6); ctx.stroke();
  ctx.fillStyle = 'rgba(20,24,20,.55)';
  ctx.fillRect(-17, 7, 8, 3.2);
  // маркировка
  ctx.fillStyle = pal.trim;
  ctx.fillRect(-18, -12, 6, 2);
  ctx.fillStyle = pal.accent;
  ctx.fillRect(-9, -12, 3, 2);
  // штурмовой отвал
  if (vt === 'ram_tank') {
    ctx.fillStyle = pal.dark;
    ctx.beginPath();
    ctx.moveTo(24, -14); ctx.lineTo(34, -9); ctx.lineTo(38, 0); ctx.lineTo(34, 9); ctx.lineTo(24, 14);
    ctx.closePath(); ctx.fill();
    ctx.strokeStyle = pal.trim; ctx.lineWidth = 1.4; ctx.stroke();
    ctx.fillStyle = pal.body2;
    for (let i = -2; i <= 2; i++) ctx.fillRect(31, i * 5 - 0.8, 5, 1.6);
  }
  // башня
  ctx.save();
  ctx.rotate(u.turret - u.facing);
  const rec = u.recoil ? u.recoil * 9 : 0;
  // вооружение башни
  if (rocket) {
    // поворотная пусковая установка
    ctx.fillStyle = '#34382c';
    roundRect(ctx, 4 - rec * 0.4, -9, 19, 18, 3); ctx.fill();
    ctx.strokeStyle = 'rgba(15,18,14,.7)'; ctx.lineWidth = 1.2; ctx.stroke();
    // пакет направляющих с ракетами
    for (let row = 0; row < 3; row++) {
      for (let col = 0; col < 2; col++) {
        const rx = 12 - rec * 0.4, ry = -7.8 + row * 5.2 + col * 2.3;
        ctx.fillStyle = '#20231c';
        roundRect(ctx, rx, ry, 7, 2.4, 1); ctx.fill();
        ctx.fillStyle = '#cfc7ab';
        roundRect(ctx, rx + 4.4, ry + 0.25, 2.4, 1.9, 0.7); ctx.fill();
        ctx.fillStyle = '#b4482f';
        roundRect(ctx, rx + 6.6, ry + 0.4, 0.9, 1.6, 0.4); ctx.fill();
      }
    }
    ctx.fillStyle = pal.accent;
    ctx.fillRect(23 - rec * 0.4, -8, 1.6, 2);
    ctx.fillRect(23 - rec * 0.4, 6, 1.6, 2);
  } else {
    // ствол с термокожухом и дульным тормозом
    const bl = heavy ? 30 : 26;
    ctx.fillStyle = '#4a4d40';
    ctx.fillRect(8 - rec, -2.4, bl, heavy ? 5.6 : 4.8);
    ctx.fillStyle = 'rgba(255,255,255,.12)';
    ctx.fillRect(8 - rec, -2.4, bl, 1.2);
    ctx.fillStyle = '#2b2e25';
    ctx.fillRect((heavy ? 34 : 30) - rec, -3.8, 6, heavy ? 7.6 : 6.4);
    ctx.fillStyle = 'rgba(150,148,120,.45)';
    ctx.fillRect((heavy ? 35 : 31) - rec, -3.8, 1.4, heavy ? 7.6 : 6.4);
    ctx.fillStyle = '#61644f';
    ctx.fillRect(10 - rec, -3.6, 6, heavy ? 7.2 : 6.4);
    ctx.fillStyle = 'rgba(20,24,18,.5)';
    ctx.fillRect(13 - rec, -3.6, 1.2, heavy ? 7.2 : 6.4);
    if (vt === 'juggernaut') {
      ctx.fillStyle = '#4a4d40';
      ctx.fillRect(8 - rec, 3.2, bl + 2, 3.4);
      ctx.fillStyle = '#2b2e25';
      ctx.fillRect((heavy ? 34 : 30) - rec, 3, 6, 4);
      ctx.fillStyle = pal.accent;
      ctx.fillRect(7 - rec, -8.4, 4, 1.4);
    }
  }
  // кожух башни
  ctx.fillStyle = pal.dark;
  ctx.beginPath(); ctx.arc(0, 0, 12.5, 0, TAU); ctx.fill();
  const tg = ctx.createRadialGradient(-4, -4, 2, 0, 0, 13);
  tg.addColorStop(0, pal.body2); tg.addColorStop(0.6, pal.body); tg.addColorStop(1, pal.dark);
  ctx.fillStyle = tg;
  ctx.beginPath();
  ctx.moveTo(-10, -8); ctx.lineTo(7, -9); ctx.lineTo(11, -2); ctx.lineTo(11, 2);
  ctx.lineTo(7, 9); ctx.lineTo(-10, 8); ctx.lineTo(-13, 0);
  ctx.closePath(); ctx.fill();
  ctx.strokeStyle = 'rgba(20,24,18,.55)'; ctx.lineWidth = 1.2; ctx.stroke();
  // верхний блик башни
  ctx.strokeStyle = 'rgba(255,255,255,.22)'; ctx.lineWidth = 1.1;
  ctx.beginPath(); ctx.moveTo(-8, -7.4); ctx.lineTo(6, -8.2); ctx.stroke();
  // командирский люк и приборы
  ctx.fillStyle = 'rgba(25,30,26,.6)';
  ctx.beginPath(); ctx.arc(-2, 0, 4.2, 0, TAU); ctx.fill();
  ctx.strokeStyle = pal.trim; ctx.lineWidth = 1;
  ctx.beginPath(); ctx.arc(-2, 0, 4.2, 0, TAU); ctx.stroke();
  ctx.fillStyle = 'rgba(140,200,230,.35)';
  ctx.beginPath(); ctx.arc(2, -4.6, 1.4, 0, TAU); ctx.fill();
  // пулемёт на турели
  ctx.strokeStyle = '#3a3d31'; ctx.lineWidth = 1.8;
  ctx.beginPath(); ctx.moveTo(2, -8); ctx.lineTo(14, -11); ctx.stroke();
  ctx.fillStyle = '#2a2d24';
  ctx.fillRect(13, -12, 4, 2);
  // дымовые гранатомёты
  ctx.fillStyle = '#4a4d3f';
  for (let i = 0; i < 2; i++) {
    ctx.fillRect(-9 + i * 3, 6.5, 2.2, 4);
  }
  // антенна
  ctx.strokeStyle = '#2c2f25'; ctx.lineWidth = 1;
  ctx.beginPath(); ctx.moveTo(-9, -7); ctx.lineTo(-14, -13); ctx.stroke();
  // маркировка башни
  ctx.fillStyle = pal.accent;
  ctx.fillRect(-8, 5, 5, 1.8);
  ctx.restore();
  if (u.muzzle > 0) {
    const len = rocket ? 28 : heavy ? 42 : 38;
    const mx = Math.cos(u.turret) * len, my = Math.sin(u.turret) * len;
    ctx.save(); ctx.translate(mx, my); ctx.rotate(u.turret);
    drawMuzzleFlash(0, 0, 0, rocket ? 1.15 : heavy ? 1.7 : 1.5);
    ctx.restore();
  }
  ctx.restore();
}

function drawScout(u) {
  const ctx = CTX;
  const pal = palFor(u.side);
  shadowEllipse(u.x, u.y + 3, 21, 13, 0.32, 12);
  ctx.save();
  ctx.translate(u.x, u.y + (u.moving ? Math.sin(u.walk * 3) * 0.7 : 0));
  ctx.rotate(u.facing);
  // колёса
  ctx.fillStyle = '#24251e';
  for (const wx of [-13, 12]) {
    for (const sy of [-9, 9]) {
      roundRect(ctx, wx - 5, sy - 4, 10, 8, 3); ctx.fill();
      ctx.strokeStyle = 'rgba(120,116,92,.35)'; ctx.lineWidth = 1; ctx.stroke();
    }
  }
  // рама
  const g = ctx.createLinearGradient(0, -10, 0, 10);
  g.addColorStop(0, pal.body2); g.addColorStop(0.5, pal.body); g.addColorStop(1, pal.dark);
  ctx.fillStyle = g;
  ctx.beginPath();
  ctx.moveTo(20, -6); ctx.lineTo(14, -9); ctx.lineTo(-16, -9);
  ctx.lineTo(-20, -5); ctx.lineTo(-20, 5); ctx.lineTo(-16, 9);
  ctx.lineTo(14, 9); ctx.lineTo(20, 6);
  ctx.closePath(); ctx.fill();
  ctx.strokeStyle = 'rgba(18,22,18,.55)'; ctx.lineWidth = 1.3; ctx.stroke();
  // каркас безопасности
  ctx.strokeStyle = pal.darker; ctx.lineWidth = 2;
  ctx.beginPath(); ctx.moveTo(-6, -9); ctx.lineTo(-6, 9); ctx.stroke();
  ctx.beginPath(); ctx.moveTo(-6, -8); ctx.lineTo(7, -8); ctx.stroke();
  ctx.beginPath(); ctx.moveTo(-6, 8); ctx.lineTo(7, 8); ctx.stroke();
  // сиденье и водитель
  ctx.fillStyle = '#2d3026';
  ctx.beginPath(); ctx.ellipse(1, 0, 5, 3.6, 0, 0, TAU); ctx.fill();
  ctx.fillStyle = pal.dark;
  ctx.beginPath(); ctx.arc(3, 0, 2.5, 0, TAU); ctx.fill();
  // турель с пулемётом
  ctx.save();
  ctx.rotate(u.turret - u.facing);
  ctx.fillStyle = '#3a3d33';
  ctx.fillRect(3, -1.5, 21, 3);
  ctx.fillStyle = '#22251d';
  ctx.fillRect(22, -2.1, 4, 4.2);
  ctx.fillStyle = pal.dark;
  ctx.beginPath(); ctx.arc(0, 0, 5.2, 0, TAU); ctx.fill();
  ctx.strokeStyle = pal.trim; ctx.lineWidth = 1;
  ctx.beginPath(); ctx.arc(0, 0, 3.4, 0, TAU); ctx.stroke();
  ctx.restore();
  // маркировка
  ctx.fillStyle = pal.trim;
  ctx.fillRect(-17, -7, 6, 1.6);
  ctx.fillStyle = pal.accent;
  ctx.fillRect(-10, 7, 3, 1.4);
  // вспышка
  if (u.muzzle > 0) {
    ctx.save();
    ctx.rotate(u.turret - u.facing);
    ctx.translate(26, 0);
    drawMuzzleFlash(0, 0, 0, 0.85);
    ctx.restore();
  }
  ctx.restore();
}

function drawArtillery(u) {
  const ctx = CTX;
  const pal = palFor(u.side);
  shadowEllipse(u.x, u.y + 4, 32, 18, 0.34, 20);
  ctx.save();
  ctx.translate(u.x, u.y + (u.moving ? Math.sin(u.walk * 1.9) * 1.1 : 0));
  ctx.rotate(u.facing);
  // гусеницы
  for (const side of [-1, 1]) {
    const yy = side * 11.5;
    ctx.fillStyle = '#23251f';
    roundRect(ctx, -28, yy - 6, 58, 12, 4); ctx.fill();
    ctx.strokeStyle = '#3c3f34'; ctx.lineWidth = 1; ctx.stroke();
    ctx.strokeStyle = 'rgba(120,118,98,.45)'; ctx.lineWidth = 1.1;
    for (let i = 0; i < 9; i++) {
      const tx = -24 + i * 6.5 + ((u.walk * 3) % 6.5);
      ctx.beginPath(); ctx.moveTo(tx, yy - 4.6); ctx.lineTo(tx, yy + 4.6); ctx.stroke();
    }
  }
  // корпус
  const hg = ctx.createLinearGradient(0, -14, 0, 14);
  hg.addColorStop(0, pal.body2); hg.addColorStop(0.5, pal.body); hg.addColorStop(1, pal.dark);
  ctx.fillStyle = hg;
  ctx.beginPath();
  ctx.moveTo(30, -7); ctx.lineTo(22, -11); ctx.lineTo(-24, -11);
  ctx.lineTo(-29, -6); ctx.lineTo(-29, 6); ctx.lineTo(-24, 11);
  ctx.lineTo(22, 11); ctx.lineTo(30, 7);
  ctx.closePath(); ctx.fill();
  ctx.strokeStyle = 'rgba(18,22,18,.55)'; ctx.lineWidth = 1.4; ctx.stroke();
  // кабина
  ctx.fillStyle = pal.dark;
  roundRect(ctx, 18, -7, 10, 14, 2); ctx.fill();
  ctx.fillStyle = 'rgba(120,170,190,.4)';
  ctx.fillRect(23, -5, 4, 10);
  // маркировка
  ctx.fillStyle = pal.trim;
  ctx.fillRect(-22, -9, 7, 1.8);
  // опорные сошники сзади
  ctx.strokeStyle = '#3d4035'; ctx.lineWidth = 2.4;
  ctx.beginPath(); ctx.moveTo(-27, -8); ctx.lineTo(-36, -13); ctx.stroke();
  ctx.beginPath(); ctx.moveTo(-27, 8); ctx.lineTo(-36, 13); ctx.stroke();
  // башня-орудие
  ctx.save();
  ctx.rotate(u.turret - u.facing);
  const rec = u.recoil ? u.recoil * 10 : 0;
  // длинный ствол с дульным тормозом
  ctx.fillStyle = '#474b3d';
  ctx.fillRect(6 - rec, -2.6, 38, 5.2);
  ctx.fillStyle = '#2b2e25';
  ctx.fillRect(42 - rec, -4, 7, 8);
  ctx.fillStyle = '#5d604c';
  ctx.fillRect(9 - rec, -4, 7, 8);
  // противооткатные цилиндры
  ctx.fillStyle = '#3c3f33';
  ctx.fillRect(10 - rec, -5.4, 12, 3);
  ctx.fillRect(10 - rec, 2.4, 12, 3);
  // основание
  ctx.fillStyle = pal.dark;
  ctx.beginPath(); ctx.arc(0, 0, 12, 0, TAU); ctx.fill();
  const tg = ctx.createRadialGradient(-4, -4, 2, 0, 0, 12);
  tg.addColorStop(0, pal.body2); tg.addColorStop(0.6, pal.body); tg.addColorStop(1, pal.dark);
  ctx.fillStyle = tg;
  ctx.beginPath();
  ctx.moveTo(-10, -7); ctx.lineTo(6, -8); ctx.lineTo(10, -2); ctx.lineTo(10, 2);
  ctx.lineTo(6, 8); ctx.lineTo(-10, 7); ctx.lineTo(-13, 0);
  ctx.closePath(); ctx.fill();
  ctx.strokeStyle = 'rgba(20,24,18,.5)'; ctx.lineWidth = 1.1; ctx.stroke();
  ctx.fillStyle = 'rgba(25,30,26,.5)';
  ctx.beginPath(); ctx.arc(-3, 0, 3.6, 0, TAU); ctx.fill();
  ctx.restore();
  if (u.muzzle > 0) {
    ctx.save();
    ctx.rotate(u.turret - u.facing);
    ctx.translate(48, 0);
    drawMuzzleFlash(0, 0, 0, 1.9);
    ctx.restore();
  }
  ctx.restore();
}

function drawEmpDrone(u) {
  const ctx = CTX;
  const pal = palFor(u.side);
  const y = u.y - (u.def.alt || 62) + Math.sin(G.time * 3.1 + u.id) * 2.2;
  shadowEllipse(u.x + 6, u.y + 7, 20, 8, 0.2, 10);
  ctx.save();
  ctx.translate(u.x, y);
  ctx.rotate(u.facing);
  // четыре луча и винты
  for (const [ox, oy] of [[-13, -11], [13, -11], [-13, 11], [13, 11]]) {
    ctx.strokeStyle = pal.dark; ctx.lineWidth = 3;
    ctx.beginPath(); ctx.moveTo(0, 0); ctx.lineTo(ox, oy); ctx.stroke();
    ctx.save();
    ctx.translate(ox, oy); ctx.rotate(G.time * 18 + u.id);
    ctx.strokeStyle = 'rgba(214,236,255,.55)'; ctx.lineWidth = 1.6;
    ctx.beginPath(); ctx.ellipse(0, 0, 10, 3, 0, 0, TAU); ctx.stroke();
    ctx.beginPath(); ctx.ellipse(0, 0, 3, 10, 0, 0, TAU); ctx.stroke();
    ctx.restore();
  }
  // корпус
  const g = ctx.createLinearGradient(0, -10, 0, 10);
  g.addColorStop(0, pal.body2); g.addColorStop(0.55, pal.body); g.addColorStop(1, pal.darker);
  ctx.fillStyle = g;
  ctx.beginPath(); ctx.ellipse(0, 0, 15, 9, 0, 0, TAU); ctx.fill();
  ctx.strokeStyle = 'rgba(18,16,28,.65)'; ctx.lineWidth = 1.4; ctx.stroke();
  // сенсор и ЭМИ-катушка
  ctx.fillStyle = '#1e1830';
  ctx.beginPath(); ctx.arc(8, 0, 4.4, 0, TAU); ctx.fill();
  ctx.fillStyle = `rgba(195,170,255,${0.55 + 0.35 * Math.sin(G.time * 8 + u.id)})`;
  ctx.beginPath(); ctx.arc(9, 0, 2.2, 0, TAU); ctx.fill();
  ctx.strokeStyle = pal.accent; ctx.lineWidth = 1.2;
  for (let i = 0; i < 3; i++) {
    ctx.beginPath(); ctx.arc(-1, 0, 5 + i * 3, 0.5, TAU - 0.5); ctx.stroke();
  }
  ctx.fillStyle = pal.trim;
  ctx.fillRect(-12, -2, 5, 4);
  if (u.muzzle > 0) drawMuzzleFlash(16, 0, 0, 0.8);
  ctx.restore();
}

function drawHarvester(u) {
  const ctx = CTX;
  const pal = palFor(u.side);
  shadowEllipse(u.x, u.y + 4, 28, 17, 0.34, 20);
  ctx.save();
  ctx.translate(u.x, u.y + (u.moving ? Math.sin(u.walk * 2.1) * 0.8 : 0));
  ctx.rotate(u.facing);
  // колёса
  ctx.fillStyle = '#25261f';
  for (const side of [-1, 1]) {
    for (const wx of [-16, 6, 18]) {
      roundRect(ctx, wx - 5, side * 12 - 4, 11, 8, 3); ctx.fill();
    }
  }
  // рама
  ctx.fillStyle = pal.darker;
  roundRect(ctx, -28, -12, 56, 24, 5); ctx.fill();
  // кузов-бункер
  const bg = ctx.createLinearGradient(0, -12, 0, 12);
  bg.addColorStop(0, pal.body2); bg.addColorStop(0.5, pal.body); bg.addColorStop(1, pal.dark);
  ctx.fillStyle = bg;
  roundRect(ctx, -26, -10, 34, 20, 3); ctx.fill();
  ctx.strokeStyle = 'rgba(20,24,18,.6)'; ctx.lineWidth = 1.2; ctx.stroke();
  // рёбра бункера
  ctx.strokeStyle = 'rgba(25,30,22,.35)'; ctx.lineWidth = 1.4;
  for (let i = 0; i < 4; i++) {
    ctx.beginPath(); ctx.moveTo(-22 + i * 8, -9); ctx.lineTo(-22 + i * 8, 9); ctx.stroke();
  }
  // руда в бункере
  if (u.carry > 0) {
    const fill = clamp(u.carry / u.def.capacity, 0, 1);
    ctx.fillStyle = '#c9a34c';
    ctx.beginPath();
    ctx.ellipse(-9, 0, 15 * fill + 2, 8 * fill + 1, 0, 0, TAU);
    ctx.fill();
    ctx.fillStyle = 'rgba(255,220,130,.55)';
    for (let i = 0; i < 8; i++) {
      const a = i * 2.1;
      ctx.beginPath();
      ctx.arc(-9 + Math.cos(a) * 10 * fill, Math.sin(a) * 6 * fill, 1.2, 0, TAU);
      ctx.fill();
    }
  }
  // кабина
  ctx.fillStyle = pal.dark;
  roundRect(ctx, 10, -9, 15, 18, 3); ctx.fill();
  ctx.fillStyle = 'rgba(120,170,190,.5)';
  ctx.fillRect(17, -6, 6, 12);
  ctx.strokeStyle = 'rgba(20,24,20,.5)'; ctx.lineWidth = 1;
  ctx.strokeRect(17, -6, 6, 12);
  // кузов сзади
  ctx.fillStyle = '#5b563f';
  ctx.fillRect(-29, -8, 4, 16);
  // выхлопная труба
  ctx.fillStyle = '#3b3c31';
  ctx.fillRect(11, -14, 3.5, 5);
  // маркировка
  ctx.fillStyle = pal.trim;
  ctx.fillRect(-24, -9, 8, 1.8);
  ctx.fillStyle = pal.accent;
  ctx.fillRect(-13, 8, 4, 1.6);
  ctx.restore();
}

function drawMuzzleFlash(x, y, ang, scale = 1) {
  const ctx = CTX;
  ctx.save();
  ctx.translate(x, y);
  ctx.rotate(ang);
  ctx.globalCompositeOperation = 'lighter';
  const g = ctx.createRadialGradient(0, 0, 0, 0, 0, 16 * scale);
  g.addColorStop(0, 'rgba(255,255,220,.95)');
  g.addColorStop(0.4, 'rgba(255,200,90,.7)');
  g.addColorStop(1, 'rgba(255,140,40,0)');
  ctx.fillStyle = g;
  ctx.beginPath(); ctx.arc(0, 0, 16 * scale, 0, TAU); ctx.fill();
  ctx.fillStyle = '#fff6c8';
  ctx.beginPath();
  ctx.moveTo(0, -3 * scale);
  ctx.lineTo(19 * scale, 0);
  ctx.lineTo(0, 3 * scale);
  ctx.closePath(); ctx.fill();
  ctx.restore();
}

/* ── ресурсы ─────────────────────────────────────────────── */
function drawPile(p) {
  const ctx = CTX;
  const ratio = clamp(p.amount / p.maxAmount, 0, 1);
  const glow = ctx.createRadialGradient(p.x, p.y, 4, p.x, p.y, 46);
  glow.addColorStop(0, `rgba(255,208,100,${0.12 + Math.sin(G.time * 2 + p.glow) * 0.04})`);
  glow.addColorStop(1, 'rgba(255,208,100,0)');
  ctx.fillStyle = glow;
  ctx.beginPath(); ctx.arc(p.x, p.y, 46, 0, TAU); ctx.fill();
  shadowEllipse(p.x, p.y + 2, 34, 20, 0.3, 10);
  ctx.save();
  ctx.translate(p.x, p.y);
  const crates = 2 + Math.ceil(ratio * 3);
  for (let i = 0; i < crates; i++) {
    const a = i * 2.4 + p.glow;
    const ox = Math.cos(a) * (10 + i * 2), oy = Math.sin(a) * 7 + i * 2;
    const s = 14 - (i % 2) * 2;
    ctx.save();
    ctx.translate(ox, oy);
    ctx.rotate((i * 0.3) - 0.4);
    // ящик
    ctx.fillStyle = i % 2 ? '#8d7141' : '#7c6238';
    ctx.fillRect(-s / 2, -s / 2, s, s);
    ctx.strokeStyle = 'rgba(45,32,16,.6)'; ctx.lineWidth = 1.2;
    ctx.strokeRect(-s / 2, -s / 2, s, s);
    ctx.strokeStyle = 'rgba(210,178,110,.4)';
    ctx.beginPath();
    ctx.moveTo(-s / 2 + 2, -s / 2 + 2); ctx.lineTo(s / 2 - 2, s / 2 - 2);
    ctx.stroke();
    // руда
    ctx.fillStyle = '#d3ad57';
    ctx.beginPath(); ctx.arc(-2, -2, 3.2, 0, TAU); ctx.fill();
    ctx.fillStyle = 'rgba(255,235,170,.7)';
    ctx.beginPath(); ctx.arc(-2.8, -2.8, 1.2, 0, TAU); ctx.fill();
    ctx.restore();
  }
  // маркер ресурсов
  ctx.fillStyle = 'rgba(28,22,12,.7)';
  roundRect(ctx, -18, 20, 36, 10, 3); ctx.fill();
  ctx.fillStyle = '#ffd166';
  ctx.font = '700 8px ui-monospace,monospace';
  ctx.textAlign = 'center';
  ctx.fillText('РЕСУРС', 0, 27.5);
  ctx.restore();
}

/* ── снаряды и частицы ───────────────────────────────────── */
function drawHeli(u) {
  const ctx = CTX;
  const pal = palFor(u.side);
  const vt = u.def.visual || u.type;
  if (vt === 'emp_drone') return drawEmpDrone(u);
  const alt = u.def.alt || 58;
  const y = u.y - alt + Math.sin(G.time * 2.1 + u.id) * 1.8;
  shadowEllipse(u.x + 8, u.y + 8, 26, 12, 0.24, 18);
  ctx.save();
  ctx.translate(u.x, y);
  ctx.rotate(u.facing);
  if (vt === 'stratos_gunship') ctx.scale(1.24, 1.08);
  // хвостовая балка
  const tg = ctx.createLinearGradient(-38, 0, 14, 0);
  tg.addColorStop(0, pal.dark); tg.addColorStop(0.6, pal.body); tg.addColorStop(1, pal.body2);
  ctx.fillStyle = tg;
  ctx.beginPath();
  ctx.moveTo(-38, -2.6); ctx.lineTo(-8, -5.2); ctx.lineTo(-8, 5.2); ctx.lineTo(-38, 2.6);
  ctx.closePath(); ctx.fill();
  ctx.strokeStyle = 'rgba(16,20,16,.55)'; ctx.lineWidth = 1; ctx.stroke();
  // стабилизатор и киль
  ctx.fillStyle = pal.dark;
  ctx.beginPath();
  ctx.moveTo(-38, 0); ctx.lineTo(-46, -7); ctx.lineTo(-31, -2.4); ctx.closePath(); ctx.fill();
  ctx.beginPath();
  ctx.moveTo(-34, 0); ctx.lineTo(-42, 8); ctx.lineTo(-28, 2.4); ctx.closePath(); ctx.fill();
  // хвостовой винт
  ctx.save();
  ctx.translate(-40, 0);
  ctx.globalAlpha = 0.28;
  ctx.fillStyle = '#c9cfb5';
  ctx.beginPath(); ctx.arc(0, 0, 11, 0, TAU); ctx.fill();
  ctx.globalAlpha = 0.8;
  ctx.strokeStyle = '#d8ddc4'; ctx.lineWidth = 1.6;
  const ta = G.time * 42 + u.id;
  for (let i = 0; i < 2; i++) {
    ctx.beginPath(); ctx.moveTo(0, 0);
    ctx.lineTo(Math.cos(ta + i * Math.PI) * 9, Math.sin(ta + i * Math.PI) * 9);
    ctx.stroke();
  }
  ctx.restore();
  // фюзеляж
  const bg = ctx.createLinearGradient(0, -12, 0, 12);
  bg.addColorStop(0, pal.body2); bg.addColorStop(0.45, pal.body); bg.addColorStop(1, pal.darker);
  ctx.fillStyle = bg;
  ctx.beginPath();
  ctx.ellipse(-1, 0, 19, 10.5, 0, 0, TAU);
  ctx.fill();
  ctx.strokeStyle = 'rgba(14,18,14,.6)'; ctx.lineWidth = 1.3; ctx.stroke();
  // кабина
  const cg = ctx.createLinearGradient(7, -6, 18, 6);
  cg.addColorStop(0, 'rgba(170,225,230,.8)'); cg.addColorStop(1, 'rgba(40,86,92,.7)');
  ctx.fillStyle = cg;
  ctx.beginPath(); ctx.ellipse(12, 0, 8, 6.4, 0, -1.2, 1.2); ctx.fill();
  ctx.strokeStyle = 'rgba(220,245,240,.45)'; ctx.lineWidth = 1; ctx.stroke();
  // пилоты
  ctx.fillStyle = 'rgba(30,36,30,.75)';
  ctx.beginPath(); ctx.arc(10, -2.4, 2, 0, TAU); ctx.fill();
  ctx.beginPath(); ctx.arc(10, 2.4, 2, 0, TAU); ctx.fill();
  // боковые пилоны
  for (const side of [-1, 1]) {
    ctx.fillStyle = pal.darker;
    roundRect(ctx, -8, side * 10 - 2.5, 15, 5, 2); ctx.fill();
    ctx.fillStyle = '#3a3d33';
    ctx.beginPath(); ctx.arc(5, side * 10, 2.2, 0, TAU); ctx.fill();
    ctx.fillStyle = pal.accent;
    ctx.fillRect(0, side * 10 - 0.8, 4.5, 1.6);
  }
  // несущий винт
  ctx.save();
  ctx.globalAlpha = 0.16;
  ctx.fillStyle = '#cfd6bc';
  ctx.beginPath(); ctx.arc(1, 0, 33, 0, TAU); ctx.fill();
  ctx.restore();
  const ra = G.time * 26 + u.id;
  ctx.strokeStyle = 'rgba(44,48,40,.82)'; ctx.lineWidth = 3; ctx.lineCap = 'round';
  for (let i = 0; i < 4; i++) {
    const a = ra + i * Math.PI / 2;
    ctx.beginPath(); ctx.moveTo(1 - Math.cos(a) * 4, -Math.sin(a) * 4);
    ctx.lineTo(1 + Math.cos(a) * 32, Math.sin(a) * 32); ctx.stroke();
  }
  ctx.fillStyle = '#2a2e25';
  ctx.beginPath(); ctx.arc(1, 0, 4.2, 0, TAU); ctx.fill();
  ctx.fillStyle = 'rgba(220,230,200,.35)';
  ctx.beginPath(); ctx.arc(0.2, -0.8, 1.5, 0, TAU); ctx.fill();
  if (vt === 'stratos_gunship') {
    ctx.fillStyle = pal.dark;
    for (const side of [-1, 1]) {
      roundRect(ctx, -8, side * 18 - 4, 26, 8, 3); ctx.fill();
      ctx.strokeStyle = pal.trim; ctx.lineWidth = 1; ctx.stroke();
      for (let i = 0; i < 3; i++) {
        ctx.fillStyle = i % 2 ? pal.accent : '#2b2e25';
        ctx.beginPath(); ctx.arc(2 + i * 6, side * 18, 2.2, 0, TAU); ctx.fill();
      }
    }
  }
  // вспышка
  if (u.muzzle > 0) drawMuzzleFlash(13, 0, 0, 0.8);
  ctx.restore();
}

function drawPlane(u) {
  const ctx = CTX;
  const pal = palFor(u.side);
  const vt = u.def.visual || u.type;
  const alt = u.def.alt || 96;
  const y = u.y - alt;
  shadowEllipse(u.x + 14, u.y + 10, 22, 9, 0.2, 16);
  ctx.save();
  ctx.translate(u.x, y);
  ctx.rotate(u.facing);
  if (vt === 'vector_jet') ctx.scale(0.88, 0.72);
  else if (vt === 'stratos_bomber') ctx.scale(1.3, 1.12);
  // фюзеляж
  const bg = ctx.createLinearGradient(0, -9, 0, 9);
  bg.addColorStop(0, pal.body2); bg.addColorStop(0.5, pal.body); bg.addColorStop(1, pal.darker);
  ctx.fillStyle = bg;
  ctx.beginPath();
  ctx.moveTo(30, 0); ctx.lineTo(15, -6); ctx.lineTo(-22, -5); ctx.lineTo(-29, 0);
  ctx.lineTo(-22, 5); ctx.lineTo(15, 6); ctx.closePath(); ctx.fill();
  ctx.strokeStyle = 'rgba(14,18,14,.6)'; ctx.lineWidth = 1.1; ctx.stroke();
  // дельта-крылья
  ctx.fillStyle = pal.dark;
  ctx.beginPath();
  ctx.moveTo(11, -4); ctx.lineTo(-8, -25); ctx.lineTo(-19, -24); ctx.lineTo(-15, -3); ctx.closePath(); ctx.fill();
  ctx.beginPath();
  ctx.moveTo(11, 4); ctx.lineTo(-8, 25); ctx.lineTo(-19, 24); ctx.lineTo(-15, 3); ctx.closePath(); ctx.fill();
  ctx.strokeStyle = 'rgba(18,22,18,.55)'; ctx.lineWidth = 1; ctx.stroke();
  // законцовки
  ctx.fillStyle = pal.accent;
  ctx.fillRect(-15, -26, 8, 2.2);
  ctx.fillRect(-15, 23.8, 8, 2.2);
  // хвостовое оперение
  ctx.fillStyle = pal.body;
  ctx.beginPath();
  ctx.moveTo(-20, -3); ctx.lineTo(-31, -12); ctx.lineTo(-34, -10); ctx.lineTo(-27, -2); ctx.closePath(); ctx.fill();
  ctx.beginPath();
  ctx.moveTo(-20, 3); ctx.lineTo(-31, 12); ctx.lineTo(-34, 10); ctx.lineTo(-27, 2); ctx.closePath(); ctx.fill();
  // кабина
  const cg = ctx.createLinearGradient(10, -4, 22, 4);
  cg.addColorStop(0, 'rgba(170,225,235,.85)'); cg.addColorStop(1, 'rgba(36,74,84,.7)');
  ctx.fillStyle = cg;
  ctx.beginPath(); ctx.ellipse(16, 0, 7, 4.2, 0, 0, TAU); ctx.fill();
  ctx.strokeStyle = 'rgba(220,245,245,.4)'; ctx.lineWidth = 0.9; ctx.stroke();
  // сопла и форсаж
  ctx.fillStyle = '#2b2f27';
  ctx.fillRect(-31, -3.4, 4, 2.4);
  ctx.fillRect(-31, 1, 4, 2.4);
  const flick = 0.55 + 0.45 * Math.sin(G.time * 24 + u.id);
  ctx.fillStyle = `rgba(140,220,255,${0.55 * flick})`;
  ctx.beginPath(); ctx.moveTo(-31, -2.2); ctx.lineTo(-41 - flick * 7, 0); ctx.lineTo(-31, 2.2); ctx.closePath(); ctx.fill();
  ctx.fillStyle = `rgba(255,210,120,${0.45 * flick})`;
  ctx.beginPath(); ctx.arc(-34, 0, 3 + flick * 2, 0, TAU); ctx.fill();
  // полосы
  ctx.strokeStyle = 'rgba(230,240,215,.35)'; ctx.lineWidth = 1;
  ctx.beginPath(); ctx.moveTo(8, -4.6); ctx.lineTo(-18, -4.2); ctx.stroke();
  ctx.beginPath(); ctx.moveTo(8, 4.6); ctx.lineTo(-18, 4.2); ctx.stroke();
  if (vt === 'vector_jet') {
    ctx.strokeStyle = 'rgba(130,245,255,.8)'; ctx.lineWidth = 1.4;
    ctx.beginPath(); ctx.moveTo(2, -12); ctx.lineTo(15, -4); ctx.stroke();
    ctx.beginPath(); ctx.moveTo(2, 12); ctx.lineTo(15, 4); ctx.stroke();
    ctx.fillStyle = pal.accent;
    ctx.beginPath(); ctx.arc(9, 0, 2.2, 0, TAU); ctx.fill();
  } else if (vt === 'stratos_bomber') {
    ctx.fillStyle = pal.darker;
    for (const side of [-1, 1]) {
      for (let i = 0; i < 2; i++) {
        const ex = -10 + i * 14, ey = side * 15;
        roundRect(ctx, ex - 5, ey - 3, 14, 6, 2.5); ctx.fill();
        ctx.fillStyle = pal.trim;
        ctx.fillRect(ex + 7, ey - 1.5, 2.4, 3);
        ctx.fillStyle = pal.darker;
      }
    }
    ctx.fillStyle = pal.accent;
    ctx.fillRect(-14, -3, 3, 6);
  }
  if (u.muzzle > 0) drawMuzzleFlash(23, 0, 0, 0.65);
  ctx.restore();
}

function drawProjectiles() {
  for (const a of G.shockArcs) {
    const ctx = CTX; ctx.save(); ctx.globalAlpha = Math.min(1, a.life / 0.08);
    ctx.shadowColor = a.kind === 'rail' ? '#d6a0ff' : '#68dcff'; ctx.shadowBlur = G.quality > 0.6 ? 14 : 0;
    for (const [width, color] of [[5, 'rgba(57,158,255,.5)'], [2, '#d5ffff']]) {
      ctx.lineWidth = width; ctx.strokeStyle = color; ctx.beginPath(); ctx.moveTo(a.x, a.y);
      for (let i = 1; i < 8; i++) { const t = i / 8; ctx.lineTo(lerp(a.x, a.tx, t) + Math.sin(i * 9 + G.time * 40) * (a.kind === 'rail' ? 0 : 9), lerp(a.y, a.ty, t) + Math.cos(i * 7 + G.time * 30) * (a.kind === 'rail' ? 0 : 9)); }
      ctx.lineTo(a.tx, a.ty); ctx.stroke();
    }
    ctx.restore();
  }
  const ctx = CTX;
  for (const p of G.projectiles) {
    if (p.kind === 'flame') {
      ctx.save();ctx.globalCompositeOperation='lighter';
      const radius=8+Math.sin(G.time*40+p.x)*2;
      const flame=ctx.createRadialGradient(p.x,p.y,0,p.x,p.y,radius);
      flame.addColorStop(0,'#fff2a0');flame.addColorStop(.4,'#ff9c25');flame.addColorStop(1,'rgba(255,65,10,0)');
      ctx.fillStyle=flame;ctx.beginPath();ctx.arc(p.x,p.y,radius,0,TAU);ctx.fill();ctx.restore();
    } else if (p.kind === 'bullet') {
      // трассер: яркое ядро + тёплый ореол + светящийся носик
      const len = clamp(10 + (p.speed || 2100) * 0.012, 16, 40);
      const cos = Math.cos(p.angle), sin = Math.sin(p.angle);
      const tx = p.x - cos * len, ty = p.y - sin * len;
      ctx.save();
      ctx.globalCompositeOperation = 'lighter';
      ctx.lineCap = 'round';
      const tg = ctx.createLinearGradient(tx, ty, p.x, p.y);
      tg.addColorStop(0, 'rgba(255,120,30,0)');
      tg.addColorStop(0.55, 'rgba(255,180,70,.4)');
      tg.addColorStop(1, 'rgba(255,240,190,.95)');
      ctx.strokeStyle = tg;
      ctx.lineWidth = 4.5;
      ctx.beginPath(); ctx.moveTo(tx, ty); ctx.lineTo(p.x, p.y); ctx.stroke();
      ctx.strokeStyle = 'rgba(255,248,214,.95)';
      ctx.lineWidth = 1.1;
      ctx.beginPath(); ctx.moveTo(p.x - cos * len * 0.45, p.y - sin * len * 0.45); ctx.lineTo(p.x, p.y); ctx.stroke();
      const hg = ctx.createRadialGradient(p.x, p.y, 0, p.x, p.y, 5.5);
      hg.addColorStop(0, 'rgba(255,255,235,1)');
      hg.addColorStop(0.5, 'rgba(255,205,110,.55)');
      hg.addColorStop(1, 'rgba(255,140,40,0)');
      ctx.fillStyle = hg;
      ctx.beginPath(); ctx.arc(p.x, p.y, 5.5, 0, TAU); ctx.fill();
      ctx.restore();
    } else if (p.kind === 'rocket') {
      // ракета: корпус, головная часть, стабилизаторы, реактивная струя
      ctx.save();
      ctx.translate(p.x, p.y);
      ctx.rotate(p.angle);
      const flick = 0.72 + Math.abs(Math.sin(G.time * 42 + p.x * 0.05)) * 0.5;
      // реактивная струя
      ctx.save();
      ctx.globalCompositeOperation = 'lighter';
      const fg = ctx.createRadialGradient(-11, 0, 0, -11, 0, 16 * flick);
      fg.addColorStop(0, 'rgba(255,255,224,.95)');
      fg.addColorStop(0.35, 'rgba(255,196,90,.85)');
      fg.addColorStop(0.7, 'rgba(255,110,40,.45)');
      fg.addColorStop(1, 'rgba(255,80,20,0)');
      ctx.fillStyle = fg;
      ctx.beginPath(); ctx.arc(-11, 0, 16 * flick, 0, TAU); ctx.fill();
      ctx.fillStyle = 'rgba(255,236,170,.9)';
      ctx.beginPath();
      ctx.moveTo(-7, -2.6); ctx.lineTo(-22 - 5 * flick, 0); ctx.lineTo(-7, 2.6);
      ctx.closePath(); ctx.fill();
      ctx.restore();
      // стабилизаторы
      ctx.fillStyle = '#7d7866';
      ctx.beginPath();
      ctx.moveTo(-7, -2.6); ctx.lineTo(-13, -6.4); ctx.lineTo(-10, -2.6);
      ctx.moveTo(-7, 2.6); ctx.lineTo(-13, 6.4); ctx.lineTo(-10, 2.6);
      ctx.closePath(); ctx.fill();
      // корпус с бликом
      const bg = ctx.createLinearGradient(0, -3.2, 0, 3.2);
      bg.addColorStop(0, '#eee7cf');
      bg.addColorStop(0.45, '#cfc7ab');
      bg.addColorStop(1, '#8f8874');
      ctx.fillStyle = bg;
      roundRect(ctx, -9, -2.8, 16, 5.6, 2.2); ctx.fill();
      ctx.strokeStyle = 'rgba(40,36,28,.55)'; ctx.lineWidth = 0.8; ctx.stroke();
      // боевая часть и полоса
      ctx.fillStyle = '#b4482f';
      ctx.fillRect(2, -2.9, 3, 5.8);
      ctx.fillStyle = '#b9b199';
      ctx.beginPath();
      ctx.moveTo(7, -2.8); ctx.lineTo(13, 0); ctx.lineTo(7, 2.8);
      ctx.closePath(); ctx.fill();
      ctx.strokeStyle = 'rgba(40,36,28,.5)'; ctx.lineWidth = 0.7; ctx.stroke();
      ctx.fillStyle = 'rgba(255,255,255,.45)';
      ctx.fillRect(-7, -2.1, 12, 0.9);
      ctx.restore();
    } else {
      // снаряд: металлическое тело с трассером
      ctx.save();
      ctx.translate(p.x, p.y);
      ctx.rotate(p.angle);
      ctx.save();
      ctx.globalCompositeOperation = 'lighter';
      const tg = ctx.createLinearGradient(-22, 0, 0, 0);
      tg.addColorStop(0, 'rgba(255,120,30,0)');
      tg.addColorStop(0.6, 'rgba(255,170,70,.35)');
      tg.addColorStop(1, 'rgba(255,225,150,.8)');
      ctx.strokeStyle = tg;
      ctx.lineWidth = 3.2;
      ctx.beginPath(); ctx.moveTo(-22, 0); ctx.lineTo(0, 0); ctx.stroke();
      ctx.restore();
      const sg = ctx.createLinearGradient(0, -2.6, 0, 2.6);
      sg.addColorStop(0, '#e6dcc0');
      sg.addColorStop(0.5, '#a9a087');
      sg.addColorStop(1, '#5c5848');
      ctx.fillStyle = sg;
      roundRect(ctx, -6, -2.4, 10, 4.8, 1.8); ctx.fill();
      ctx.strokeStyle = 'rgba(30,28,22,.6)'; ctx.lineWidth = 0.7; ctx.stroke();
      ctx.fillStyle = '#b98a3e';
      ctx.fillRect(-4.5, -2.5, 1.6, 5);
      ctx.fillStyle = '#d8cfb2';
      ctx.beginPath();
      ctx.moveTo(4, -2.3); ctx.lineTo(8, 0); ctx.lineTo(4, 2.3);
      ctx.closePath(); ctx.fill();
      ctx.restore();
    }
  }
}

function drawParticles() {
  const ctx = CTX;
  for (const p of G.particles) {
    const t = clamp(p.life / p.maxLife, 0, 1);
    if (p.type === 'smoke') {
      ctx.fillStyle = p.color + (0.23 * t).toFixed(3) + ')';
      ctx.beginPath(); ctx.arc(p.x, p.y, Math.max(1, p.size), 0, TAU); ctx.fill();
    } else if (p.type === 'dust') {
      ctx.fillStyle = p.color + (0.2 * t).toFixed(3) + ')';
      ctx.beginPath(); ctx.arc(p.x, p.y, Math.max(1, p.size), 0, TAU); ctx.fill();
    }
  }
  ctx.save();
  ctx.globalCompositeOperation = 'lighter';
  const fireSpr = getGlow('fire');
  const flashSpr = getGlow('flash');
  for (const p of G.particles) {
    const t = clamp(p.life / p.maxLife, 0, 1);
    if (p.type === 'fire') {
      const r = Math.max(1, p.size);
      if (fireSpr) {
        ctx.globalAlpha = 0.9 * t;
        ctx.drawImage(fireSpr, p.x - r, p.y - r, r * 2, r * 2);
      } else {
        const g = ctx.createRadialGradient(p.x, p.y, 0, p.x, p.y, r);
        g.addColorStop(0, `rgba(255,${(210 * t + 60) | 0},${(120 * t) | 0},${0.9 * t})`);
        g.addColorStop(1, 'rgba(120,30,0,0)');
        ctx.fillStyle = g;
        ctx.beginPath(); ctx.arc(p.x, p.y, r, 0, TAU); ctx.fill();
      }
    } else if (p.type === 'flash') {
      const r = Math.max(1, p.size);
      if (flashSpr) {
        ctx.globalAlpha = t;
        ctx.drawImage(flashSpr, p.x - r, p.y - r, r * 2, r * 2);
      } else {
        const g = ctx.createRadialGradient(p.x, p.y, 0, p.x, p.y, r);
        g.addColorStop(0, `rgba(255,255,225,${0.92 * t})`);
        g.addColorStop(1, 'rgba(255,150,40,0)');
        ctx.fillStyle = g;
        ctx.beginPath(); ctx.arc(p.x, p.y, r, 0, TAU); ctx.fill();
      }
    } else if (p.type === 'spark') {
      ctx.globalAlpha = t;
      ctx.strokeStyle = p.color;
      ctx.lineWidth = p.size;
      ctx.beginPath();
      ctx.moveTo(p.x, p.y);
      ctx.lineTo(p.x - p.vx * 0.03, p.y - p.vy * 0.03);
      ctx.stroke();
    } else if (p.type === 'ring') {
      ctx.globalAlpha = 1;
      ctx.strokeStyle = `rgba(255,205,120,${0.5 * t})`;
      ctx.lineWidth = p.lineWidth * t;
      ctx.beginPath(); ctx.arc(p.x, p.y, p.size, 0, TAU); ctx.stroke();
    }
  }
  ctx.globalAlpha = 1;
  ctx.restore();
  // обломки
  for (const p of G.particles) {
    if (p.type !== 'debris') continue;
    const t = clamp(p.life / p.maxLife, 0, 1);
    ctx.save();
    ctx.translate(p.x, p.y);
    ctx.rotate(p.rot || 0);
    ctx.globalAlpha = t;
    ctx.fillStyle = '#3d3427';
    ctx.fillRect(-p.size / 2, -p.size / 2, p.size, p.size * 0.7);
    ctx.restore();
  }
  // стреляные гильзы
  for (const p of G.particles) {
    if (p.type !== 'casing') continue;
    const t = clamp(p.life / p.maxLife, 0, 1);
    ctx.save();
    ctx.translate(p.x, p.y);
    ctx.rotate(p.rot || 0);
    ctx.globalAlpha = 0.35 + 0.65 * t;
    ctx.fillStyle = '#d9ac55';
    ctx.fillRect(-p.size, -p.size * 0.45, p.size * 2, p.size * 0.9);
    ctx.fillStyle = 'rgba(255,240,190,.8)';
    ctx.fillRect(-p.size, -p.size * 0.45, p.size * 2, p.size * 0.3);
    ctx.restore();
  }
  ctx.globalAlpha = 1;
  // всплывающий текст
  for (const f of G.floats) {
    const a = clamp(f.life / f.maxLife, 0, 1);
    ctx.save();
    ctx.globalAlpha = a;
    ctx.font = '700 12px ui-monospace,monospace';
    ctx.textAlign = 'center';
    ctx.lineWidth = 3;
    ctx.strokeStyle = 'rgba(10,14,8,.65)';
    ctx.strokeText(f.text, f.x, f.y);
    ctx.fillStyle = f.color;
    ctx.fillText(f.text, f.x, f.y);
    ctx.restore();
  }
}

/* ── маркеры, выделение, размещение ─────────────────────── */
function drawMarkers() {
  const ctx = CTX;
  for (const m of G.markers) {
    if (m.type === 'nuke') {
      const k = clamp(m.t / 0.6, 0, 1);
      ctx.save();
      ctx.strokeStyle = `rgba(255,80,50,${0.7 * k})`;
      ctx.lineWidth = 3;
      ctx.beginPath(); ctx.arc(m.x, m.y, 30 + (1 - k) * 8, 0, TAU); ctx.stroke();
      ctx.strokeStyle = `rgba(255,210,130,${0.6 * k})`;
      ctx.lineWidth = 1.5;
      ctx.beginPath(); ctx.arc(m.x, m.y, 18, 0, TAU); ctx.stroke();
      ctx.beginPath();
      ctx.moveTo(m.x - 42, m.y); ctx.lineTo(m.x - 24, m.y);
      ctx.moveTo(m.x + 24, m.y); ctx.lineTo(m.x + 42, m.y);
      ctx.moveTo(m.x, m.y - 42); ctx.lineTo(m.x, m.y - 24);
      ctx.moveTo(m.x, m.y + 24); ctx.lineTo(m.x, m.y + 42);
      ctx.stroke();
      ctx.restore();
      continue;
    }
    const t = m.t / 0.6;
    if (m.type === 'attack') {
      ctx.strokeStyle = `rgba(255,90,60,${0.8 * t})`;
      ctx.lineWidth = 2.5;
      ctx.beginPath(); ctx.arc(m.x, m.y, (1 - t) * 34 + 6, 0, TAU); ctx.stroke();
      ctx.beginPath();
      ctx.moveTo(m.x - 8, m.y - 8); ctx.lineTo(m.x + 8, m.y + 8);
      ctx.moveTo(m.x + 8, m.y - 8); ctx.lineTo(m.x - 8, m.y + 8);
      ctx.stroke();
    } else {
      ctx.strokeStyle = `rgba(180,240,120,${0.8 * t})`;
      ctx.lineWidth = 2;
      ctx.beginPath(); ctx.arc(m.x, m.y, (1 - t) * 26 + 4, 0, TAU); ctx.stroke();
      ctx.beginPath(); ctx.arc(m.x, m.y, 3, 0, TAU); ctx.stroke();
    }
  }
  // точки сбора
  for (const b of G.entities) {
    if (b.kind !== 'building' || !b.rally || b.side !== 'player') continue;
    const sel = b.selected;
    ctx.save();
    if (sel) {
      ctx.strokeStyle = 'rgba(200,240,150,.32)';
      ctx.lineWidth = 1.4;
      ctx.setLineDash([5, 6]);
      ctx.beginPath(); ctx.moveTo(b.cx, b.cy); ctx.lineTo(b.rally.x, b.rally.y); ctx.stroke();
      ctx.setLineDash([]);
    }
    ctx.translate(b.rally.x, b.rally.y);
    const t = G.time;
    // основание флага
    ctx.fillStyle = 'rgba(22,18,10,.32)';
    ctx.beginPath(); ctx.ellipse(2, 1, 11, 5.5, 0, 0, TAU); ctx.fill();
    ctx.fillStyle = 'rgba(30,34,24,.55)';
    ctx.beginPath(); ctx.ellipse(0, 0, 7, 3.4, 0, 0, TAU); ctx.fill();
    if (sel) {
      ctx.strokeStyle = `rgba(180,240,120,${0.35 + 0.18 * Math.sin(t * 4)})`;
      ctx.lineWidth = 1.5;
      ctx.beginPath(); ctx.arc(0, 0, 9, 0, TAU); ctx.stroke();
    }
    // древко с бликом
    const poleG = ctx.createLinearGradient(-1.4, 0, 1.4, 0);
    poleG.addColorStop(0, '#23271e');
    poleG.addColorStop(0.5, '#6a705c');
    poleG.addColorStop(1, '#2a2e24');
    ctx.strokeStyle = poleG; ctx.lineWidth = 2.6; ctx.lineCap = 'round';
    ctx.beginPath(); ctx.moveTo(0, 0); ctx.lineTo(0, -30); ctx.stroke();
    ctx.fillStyle = '#c9b273';
    ctx.beginPath(); ctx.arc(0, -30.5, 2.2, 0, TAU); ctx.fill();
    // полотнище с волной
    const sway = Math.sin(t * 3.2) * 2.6;
    const flap = Math.sin(t * 5.1) * 1.6;
    const fg = ctx.createLinearGradient(0, -29, 20, -17);
    fg.addColorStop(0, '#c6ee8e');
    fg.addColorStop(0.6, '#94cf63');
    fg.addColorStop(1, '#5f9a3d');
    ctx.fillStyle = fg;
    ctx.beginPath();
    ctx.moveTo(1, -29);
    ctx.quadraticCurveTo(11 + sway * 0.5, -28 + flap, 19 + sway, -24.5);
    ctx.quadraticCurveTo(11 + sway * 0.5, -21 - flap, 1, -19);
    ctx.closePath(); ctx.fill();
    ctx.strokeStyle = 'rgba(30,50,20,.55)'; ctx.lineWidth = 0.9; ctx.stroke();
    // эмблема на флаге
    ctx.fillStyle = 'rgba(30,52,22,.55)';
    ctx.beginPath(); ctx.arc(7 + sway * 0.3, -24, 2.4, 0, TAU); ctx.fill();
    ctx.restore();
  }
}

function drawSelectionLinks() {
  const ctx = CTX;
  for (const id of G.selection) {
    const u = byId(id);
    if (!u || u.kind !== 'unit' || u.dead) continue;
    let target = null;
    if (u.order.kind === 'attack') target = byId(u.order.targetId);
    else if (u.targetId) target = byId(u.targetId);
    if (!target || target.dead) continue;
    ctx.save();
    ctx.strokeStyle = 'rgba(255,110,70,.18)';
    ctx.lineWidth = 1.2;
    ctx.setLineDash([4, 6]);
    ctx.beginPath(); ctx.moveTo(u.x, u.y); ctx.lineTo(entCX(target), entCY(target)); ctx.stroke();
    ctx.restore();
  }
}

function drawPlacement() {
  if (!G.placing) return;
  const ctx = CTX;
  const def = BUILD_DEFS[G.placing];
  const s = def.size * TILE;
  const x = clamp(Math.round((G.mouse.wx - s / 2) / 32) * 32, 8, WORLD_W - s - 8);
  const y = clamp(Math.round((G.mouse.wy - s / 2) / 32) * 32, 8, WORLD_H - s - 8);
  G.placeX = x; G.placeY = y;
  const valid = canPlace(G.placing, x, y) && G.credits.player >= def.cost;
  ctx.save();
  ctx.fillStyle = valid ? 'rgba(150,235,90,.16)' : 'rgba(255,80,50,.2)';
  ctx.strokeStyle = valid ? 'rgba(180,255,110,.9)' : 'rgba(255,100,70,.9)';
  ctx.lineWidth = 2;
  roundRect(ctx, x, y, s, s, 5); ctx.fill(); ctx.stroke();
  // сетка
  ctx.strokeStyle = valid ? 'rgba(180,255,110,.25)' : 'rgba(255,100,70,.25)';
  ctx.lineWidth = 1;
  for (let i = 1; i < def.size; i++) {
    ctx.beginPath(); ctx.moveTo(x + i * TILE, y); ctx.lineTo(x + i * TILE, y + s); ctx.stroke();
    ctx.beginPath(); ctx.moveTo(x, y + i * TILE); ctx.lineTo(x + s, y + i * TILE); ctx.stroke();
  }
  // радиус стрельбы
  if (def.weapon) {
    ctx.strokeStyle = 'rgba(255,210,120,.3)';
    ctx.setLineDash([6, 6]);
    ctx.beginPath(); ctx.arc(x + s / 2, y + s / 2, def.weapon.range, 0, TAU); ctx.stroke();
    ctx.setLineDash([]);
  }
  ctx.fillStyle = valid ? '#d9ffa8' : '#ffb0a0';
  ctx.font = '700 10px ui-monospace,monospace';
  ctx.textAlign = 'center';
  ctx.fillText(def.name.toUpperCase(), x + s / 2, y - 8);
  ctx.restore();
}

/* ── фон и экранные эффекты ─────────────────────────────── */
function getPostCache(w, h) {
  if (POST_CACHE && POST_CACHE.w === w && POST_CACHE.h === h) return POST_CACHE;
  const ctx = CTX;
  const lg = ctx.createRadialGradient(w * 0.2, h * 0.08, 40, w * 0.2, h * 0.08, Math.max(w, h) * 0.95);
  lg.addColorStop(0, 'rgba(255,226,170,.14)');
  lg.addColorStop(0.45, 'rgba(255,214,150,.045)');
  lg.addColorStop(1, 'rgba(255,200,120,0)');
  const cool = ctx.createLinearGradient(0, h * 0.55, 0, h);
  cool.addColorStop(0, 'rgba(42,54,64,0)');
  cool.addColorStop(1, 'rgba(42,54,64,.10)');
  const vg = ctx.createRadialGradient(w / 2, h / 2, Math.min(w, h) * 0.32, w / 2, h / 2, Math.max(w, h) * 0.78);
  vg.addColorStop(0, 'rgba(8,10,6,0)');
  vg.addColorStop(1, 'rgba(8,10,6,.44)');
  POST_CACHE = { w, h, lg, cool, vg };
  return POST_CACHE;
}

function drawFog() {
  const ctx = CTX;
  const w = G.view.w, h = G.view.h;
  if (!ctx || !w || !h) return;
  if (!FOG_CV) {
    FOG_CV = document.createElement('canvas');
    FOG_CTX = FOG_CV.getContext('2d');
  }
  if (!FOG_CTX) return;
  const fw = Math.max(1, Math.floor(w)), fh = Math.max(1, Math.floor(h));
  if (FOG_CV.width !== fw || FOG_CV.height !== fh) { FOG_CV.width = fw; FOG_CV.height = fh; }
  const g = FOG_CTX;
  g.setTransform(1, 0, 0, 1, 0, 0);
  g.globalCompositeOperation = 'source-over';
  g.clearRect(0, 0, fw, fh);
  g.fillStyle = 'rgba(10,14,9,.76)';
  g.fillRect(0, 0, fw, fh);
  g.globalCompositeOperation = 'destination-out';
  const punch = (ex, ey, rad) => {
    const sx = (ex - G.cam.x) * G.cam.zoom;
    const sy = (ey - G.cam.y) * G.cam.zoom;
    const rr = rad * G.cam.zoom;
    if (sx + rr < 0 || sy + rr < 0 || sx - rr > fw || sy - rr > fh) return;
    const grd = g.createRadialGradient(sx, sy, rr * 0.32, sx, sy, rr);
    grd.addColorStop(0, 'rgba(0,0,0,1)');
    grd.addColorStop(0.68, 'rgba(0,0,0,.94)');
    grd.addColorStop(1, 'rgba(0,0,0,0)');
    g.fillStyle = grd;
    g.beginPath(); g.arc(sx, sy, rr, 0, TAU); g.fill();
  };
  for (let row = 0; row < ROWS; row++) {
    for (let col = 0; col < COLS; col++) {
      if (!G.fogSeen[row * COLS + col]) continue;
      g.clearRect((col * TILE - G.cam.x) * G.cam.zoom, (row * TILE - G.cam.y) * G.cam.zoom, TILE * G.cam.zoom + 0.5, TILE * G.cam.zoom + 0.5);
    }
  }
  // ядерные вспышки и грибовидные облака пробивают туман
  for (const s of G.nukeStrikes) punch(s.x, s.y, 220);
  for (const c of G.nukeClouds) punch(c.x, c.y - 70, 260 * c.size);
  g.globalCompositeOperation = 'source-over';
  ctx.save();
  ctx.drawImage(FOG_CV, 0, 0, w, h);
  ctx.restore();
}

function drawNukeEffects() {
  const ctx = CTX;
  for (const s of G.nukeStrikes) {
    const k = clamp(s.t / s.max, 0, 1);
    const alt = 760 * k;
    // прицел на земле
    ctx.save();
    ctx.strokeStyle = `rgba(255,74,48,${0.55 + 0.35 * Math.sin(G.time * 14)})`;
    ctx.lineWidth = 2.4;
    ctx.beginPath(); ctx.arc(s.x, s.y, 58, 0, TAU); ctx.stroke();
    ctx.lineWidth = 1.2;
    ctx.beginPath(); ctx.arc(s.x, s.y, 34, G.time * 2, G.time * 2 + 4.2); ctx.stroke();
    ctx.beginPath();
    ctx.moveTo(s.x - 74, s.y); ctx.lineTo(s.x - 44, s.y);
    ctx.moveTo(s.x + 44, s.y); ctx.lineTo(s.x + 74, s.y);
    ctx.moveTo(s.x, s.y - 74); ctx.lineTo(s.x, s.y - 44);
    ctx.moveTo(s.x, s.y + 44); ctx.lineTo(s.x, s.y + 74);
    ctx.stroke();
    ctx.fillStyle = 'rgba(255,74,48,.18)';
    ctx.beginPath(); ctx.arc(s.x, s.y, 58, 0, TAU); ctx.fill();
    ctx.restore();
    // падающая бомба
    const bx = s.x, by = s.y - alt;
    ctx.save();
    ctx.globalAlpha = 0.28;
    ctx.fillStyle = '#1b1a12';
    ctx.beginPath(); ctx.ellipse(s.x + 12, s.y + 4, 9 * (1 - k) + 3, 5 * (1 - k) + 2, 0, 0, TAU); ctx.fill();
    ctx.restore();
    ctx.save();
    ctx.translate(bx, by);
    ctx.rotate(1.15);
    ctx.fillStyle = '#d8d2bc';
    roundRect(ctx, -8, -4, 18, 8, 3); ctx.fill();
    ctx.fillStyle = '#b4482f';
    ctx.fillRect(4, -4, 5, 8);
    ctx.fillStyle = '#7d7866';
    ctx.beginPath();
    ctx.moveTo(-8, -4); ctx.lineTo(-14, -8); ctx.lineTo(-10, -4);
    ctx.moveTo(-8, 4); ctx.lineTo(-14, 8); ctx.lineTo(-10, 4);
    ctx.closePath(); ctx.fill();
    ctx.fillStyle = 'rgba(255,240,190,.55)';
    ctx.fillRect(-6, -3, 10, 1.2);
    ctx.restore();
  }
  for (const c of G.nukeClouds) {
    const a = clamp(c.t / c.max, 0, 1);
    const age = 1 - a;
    const seed = c.seed || 0;
    const hgt = 70 + (1 - a) * 180;
    const capY = c.y - hgt;
    const x = c.x;
    ctx.save();
    // раннее огненное свечение
    if (age < 0.42) {
      const glow = ctx.createRadialGradient(x, c.y - 20, 0, x, c.y - 20, (90 + age * 260) * c.size);
      const ga = (0.42 - age) / 0.42;
      glow.addColorStop(0, `rgba(255,232,170,${0.65 * ga})`);
      glow.addColorStop(0.4, `rgba(255,150,50,${0.45 * ga})`);
      glow.addColorStop(1, 'rgba(120,40,10,0)');
      ctx.fillStyle = glow;
      ctx.beginPath(); ctx.arc(x, c.y - 20, (90 + age * 260) * c.size, 0, TAU); ctx.fill();
    }
    const alpha = 0.2 + 0.5 * a;
    ctx.globalAlpha = alpha;
    // ножка гриба
    const stem = ctx.createLinearGradient(x - 20, c.y, x + 20, c.y);
    stem.addColorStop(0, 'rgba(38,34,26,1)');
    stem.addColorStop(0.5, 'rgba(74,66,50,1)');
    stem.addColorStop(1, 'rgba(36,32,24,1)');
    ctx.fillStyle = stem;
    ctx.beginPath();
    ctx.moveTo(x - 16 * c.size, c.y);
    ctx.quadraticCurveTo(x - 20 * c.size, c.y - hgt * 0.6, x - 30 * c.size, capY + 8);
    ctx.lineTo(x + 30 * c.size, capY + 8);
    ctx.quadraticCurveTo(x + 20 * c.size, c.y - hgt * 0.6, x + 16 * c.size, c.y);
    ctx.closePath(); ctx.fill();
    // шапка
    for (let i = 0; i < 7; i++) {
      const ang = (i / 7) * TAU + seed;
      const ox = Math.cos(ang) * (26 + (i % 3) * 12) * c.size;
      const oy = Math.sin(ang) * 12 * c.size;
      const rr = (26 + (i % 4) * 9) * c.size * (0.8 + age * 0.5);
      const grd = ctx.createRadialGradient(x + ox - rr * 0.3, capY + oy - rr * 0.3, 2, x + ox, capY + oy, rr);
      grd.addColorStop(0, 'rgba(128,114,88,1)');
      grd.addColorStop(0.55, 'rgba(80,70,54,1)');
      grd.addColorStop(1, 'rgba(44,38,30,0.15)');
      ctx.fillStyle = grd;
      ctx.beginPath(); ctx.arc(x + ox, capY + oy, rr, 0, TAU); ctx.fill();
    }
    ctx.restore();
  }
}

function drawScreenFX(w, h) {
  const ctx = CTX;
  const pc = getPostCache(w, h);
  // тёплый солнечный свет с северо-запада
  ctx.fillStyle = pc.lg;
  ctx.fillRect(0, 0, w, h);
  // прохладная дымка внизу — воздушная перспектива
  ctx.fillStyle = pc.cool;
  ctx.fillRect(0, h * 0.55, w, h * 0.45);
  // пыльная взвесь, слегка пульсирует с ветром
  ctx.fillStyle = `rgba(214,186,140,${(0.026 + 0.01 * Math.sin(G.time * 0.35)).toFixed(3)})`;
  ctx.fillRect(0, 0, w, h);
  // виньетка
  ctx.fillStyle = pc.vg;
  ctx.fillRect(0, 0, w, h);
  // кинематографическое зерно (кэшированный тайл) — только при запасе производительности
  if ((G.quality || 1) > 0.55) {
    const tile = getGrainTile();
    if (tile) {
      if (GRAIN_PATTERN === null && ctx.createPattern) {
        try { GRAIN_PATTERN = ctx.createPattern(tile, 'repeat') || false; }
        catch (e) { GRAIN_PATTERN = false; }
      }
      if (GRAIN_PATTERN) {
        ctx.save();
        ctx.globalAlpha = 0.038;
        ctx.translate(rand(-128, 0), rand(-128, 0));
        ctx.fillStyle = GRAIN_PATTERN;
        ctx.fillRect(0, 0, w + 128, h + 128);
        ctx.restore();
      }
    }
  }
  WIND.draw(ctx, w, h);
}

/* ── миникарта ───────────────────────────────────────────── */
function drawMinimap() {
  const cv = document.getElementById('minimap');
  if (!cv) return;
  const ctx = cv.getContext('2d');
  const w = cv.width, h = cv.height;
  ctx.clearRect(0, 0, w, h);
  if (G.thumb) {
    ctx.drawImage(G.thumb, 0, 0, w, h);
  } else {
    ctx.fillStyle = '#151810'; ctx.fillRect(0, 0, w, h);
  }
  const sx = w / WORLD_W, sy = h / WORLD_H;
  // ресурсы
  for (const p of G.piles) {
    if (p.dead) continue;
    if (G.fogSeen && !G.fogSeen[cellIdx(cellCol(p.x), cellRow(p.y))]) continue;
    ctx.fillStyle = '#ffd166';
    ctx.beginPath(); ctx.arc(p.x * sx, p.y * sy, 2.2, 0, TAU); ctx.fill();
  }
  // сущности
  for (const e of G.entities) {
    if (e.dead) continue;
    if (e.side === 'enemy' && G.fog) {
      const ex = e.kind === 'building' ? e.cx : e.x;
      const ey = e.kind === 'building' ? e.cy : e.y;
      if (!G.fog[cellIdx(cellCol(ex), cellRow(ey))]) continue;
    }
    if (e.kind === 'building') {
      ctx.fillStyle = e.side === 'player' ? '#8fd6ff' : '#ff8a6a';
      ctx.fillRect(e.x * sx, e.y * sy, Math.max(3, e.w * sx), Math.max(3, e.h * sy));
      ctx.fillStyle = 'rgba(255,255,255,.35)';
      ctx.fillRect(e.x * sx, e.y * sy, 2, 2);
    } else if (e.kind === 'unit') {
      ctx.fillStyle = e.side === 'player' ? '#bfeaff' : '#ff9a7a';
      ctx.beginPath(); ctx.arc(e.x * sx, e.y * sy, e.def.harvester ? 2.2 : 1.7, 0, TAU); ctx.fill();
    }
  }
  // выделение
  for (const id of G.selection) {
    const e = byId(id);
    if (!e) continue;
    ctx.strokeStyle = '#d4ff9a';
    ctx.lineWidth = 1.5;
    const x = (e.kind === 'building' ? e.x : e.x - 4) * sx;
    const y = (e.kind === 'building' ? e.y : e.y - 4) * sy;
    const ww = Math.max(6, (e.kind === 'building' ? e.w : 8) * sx);
    const hh = Math.max(6, (e.kind === 'building' ? e.h : 8) * sy);
    ctx.strokeRect(x, y, ww, hh);
  }
  // камера
  ctx.strokeStyle = 'rgba(255,255,255,.85)';
  ctx.lineWidth = 1.5;
  const cornerA = screenToWorld(0, 0), cornerB = screenToWorld(G.view.w, G.view.h);
  ctx.strokeRect(cornerA.x * sx, cornerA.y * sy, (cornerB.x - cornerA.x) * sx, (cornerB.y - cornerA.y) * sy);
}

/* ── главный кадр ────────────────────────────────────────── */
function renderFrame() {
  if (window.RTS3D && window.RTS3D.render()) return;
  const ctx = G.ctx;
  if (!ctx) return;
  CTX = ctx;
  const { w, h } = G.view;
  ctx.setTransform(G.view.dpr, 0, 0, G.view.dpr, 0, 0);
  ctx.clearRect(0, 0, w, h);
  if (!G.worldReady) {
    ctx.fillStyle = '#1a1c13';
    ctx.fillRect(0, 0, w, h);
    return;
  }

  const cam = G.cam;
  const shakeScale = G.view.w < 820 ? 0.55 : 1;
  const shake = G.shake > 0.2 ? G.shake * shakeScale : 0;
  ctx.save();
  ctx.translate(rand(-shake, shake), rand(-shake, shake));
  ctx.scale(cam.zoom, cam.zoom);
  ctx.translate(-cam.x, -cam.y);

  const vw = w / cam.zoom, vh = h / cam.zoom;
  const sx = clamp(cam.x - 20, 0, WORLD_W), sy = clamp(cam.y - 20, 0, WORLD_H);
  const sw = clamp(vw + 40, 1, WORLD_W - sx), sh = clamp(vh + 40, 1, WORLD_H - sy);

  ctx.imageSmoothingEnabled = true;
  ctx.drawImage(G.terrain, sx, sy, sw, sh, sx, sy, sw, sh);
  if (G.decals) ctx.drawImage(G.decals, sx, sy, sw, sh, sx, sy, sw, sh);

  // ресурсы
  for (const p of G.piles) {
    if (p.dead) continue;
    if (p.x < cam.x - 80 || p.x > cam.x + vw + 80 || p.y < cam.y - 80 || p.y > cam.y + vh + 80) continue;
    if (G.fogSeen && !G.fogSeen[cellIdx(cellCol(p.x), cellRow(p.y))]) continue;
    drawPile(p);
  }

  // сущности
  const visible = [];
  for (const e of G.entities) {
    if (e.dead || e.kind === 'pile') continue;
    if (e.kind === 'unit') {
      if (e.x < cam.x - 80 || e.x > cam.x + vw + 80 || e.y < cam.y - 80 || e.y > cam.y + vh + 80) continue;
    } else {
      if (e.x + e.w < cam.x - 40 || e.x > cam.x + vw + 40 || e.y + e.h < cam.y - 40 || e.y > cam.y + vh + 40) continue;
    }
    if (e.side === 'enemy' && G.fog) {
      const ex = e.kind === 'building' ? e.cx : e.x;
      const ey = e.kind === 'building' ? e.cy : e.y;
      if (!G.fog[cellIdx(cellCol(ex), cellRow(ey))]) continue;
    }
    visible.push(e);
  }
  visible.sort((a, b) => {
    const ay = a.kind === 'building' ? a.y + a.h * 0.75 : a.y - (a.def.flying ? (a.def.alt || 0) : 0);
    const by = b.kind === 'building' ? b.y + b.h * 0.75 : b.y - (b.def.flying ? (b.def.alt || 0) : 0);
    return ay - by;
  });
  for (const e of visible) {
    if (e.kind === 'building') drawBuilding(e);
    else drawUnit(e);
  }

  drawSelectionLinks();
  drawProjectiles();
  drawParticles();
  drawNukeEffects();
  drawMarkers();
  drawPlacement();

  // наведение
  if (G.hoverId && !G.placing) {
    const e = byId(G.hoverId);
    if (e && !G.selection.includes(e.id)) {
      const rr = e.kind === 'building' ? Math.max(e.w, e.h) * 0.55 : (e.r || 14) + 4;
      ctx.save();
      ctx.strokeStyle = 'rgba(255,255,255,.4)';
      ctx.lineWidth = 1.2;
      ctx.setLineDash([4, 4]);
      ctx.beginPath(); ctx.arc(entCX(e), entCY(e), rr, 0, TAU); ctx.stroke();
      ctx.restore();
    }
  }

  ctx.restore();

  drawFog();
  drawScreenFX(w, h);

  if (G.paused && !G.over) {
    ctx.fillStyle = 'rgba(8,10,6,.5)';
    ctx.fillRect(0, 0, w, h);
    ctx.fillStyle = 'rgba(255,216,140,.9)';
    ctx.font = '900 38px "Arial Black",Impact,sans-serif';
    ctx.textAlign = 'center';
    ctx.fillText('ПАУЗА', w / 2, h / 2 - 6);
    ctx.font = '700 12px ui-monospace,monospace';
    ctx.fillStyle = 'rgba(220,226,200,.6)';
    ctx.fillText('P — ПРОДОЛЖИТЬ', w / 2, h / 2 + 22);
  }
}
