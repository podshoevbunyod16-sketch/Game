'use strict';
/* ═══════════════════════════════════════════════════════════════════
   МИР: процедурная пустыня, дорога, база, руины, камни + навигация
   ═══════════════════════════════════════════════════════════════════ */

const PILE_SPOTS = [
  { x: 1310, y: 2030, amount: 6500 },
  { x: 1300, y: 1450, amount: 6000 },
  { x: 1600, y: 1660, amount: 8000 },
  { x: 1520, y: 1020, amount: 7000 },
  { x: 1770, y: 760, amount: 6500 },
  { x: 2010, y: 1600, amount: 5500 },
  { x: 2420, y: 2010, amount: 4500 }
];

const ROAD_PTS = [
  { x: 1000, y: 2130 }, { x: 1210, y: 1850 }, { x: 1420, y: 1650 },
  { x: 1650, y: 1480 }, { x: 1840, y: 1260 }, { x: 2050, y: 1030 },
  { x: 2270, y: 880 }, { x: 2470, y: 790 }
];

const RUINS = [
  { x: 1370, y: 850, walls: [
    { x: -92, y: -60, w: 128, h: 18 }, { x: -92, y: -60, w: 18, h: 104 },
    { x: 36, y: 32, w: 74, h: 18 }, { x: 76, y: -10, w: 18, h: 60 }
  ]},
  { x: 1010, y: 1280, walls: [
    { x: -64, y: -54, w: 120, h: 16 }, { x: 44, y: -54, w: 16, h: 92 },
    { x: -64, y: 38, w: 78, h: 16 }
  ]},
  { x: 1910, y: 1970, walls: [
    { x: -86, y: -46, w: 16, h: 100 }, { x: -86, y: -46, w: 96, h: 16 },
    { x: 34, y: -10, w: 68, h: 16 }, { x: 34, y: 24, w: 16, h: 58 }
  ]}
];

const BIOMES = {
  desert: {
    base: ['#b79a6b', '#ab8f62', '#9d8358'],
    groundLow: [146, 126, 90], groundHigh: [219, 195, 144],
    patchLow: [156, 138, 96], patchHigh: [138, 138, 82], patchAt: 0.56,
    duneLight: 'rgba(230,209,168,.18)', duneMid: 'rgba(214,192,150,.09)',
    duneShadow: 'rgba(108,86,54,.055)',
    rippleLight: 'rgba(238,218,178,.09)', rippleDark: 'rgba(92,73,46,.07)',
    road: ['rgba(146,121,82,.55)', 'rgba(168,145,105,.5)', '#8b7b60', '#7d6f57', '#514e46', '#5a574e', '#615d53', '#3f3d37'],
    pad: ['#8f8a78', '#989280', 'rgba(60,58,48,.5)'],
    crater: ['rgba(52,42,28,.55)', 'rgba(74,60,40,.32)', 'rgba(150,124,84,0)', 'rgba(210,188,146,.14)'],
    rock: ['#b3a184', '#8c7a60', '#5f5240'], rockHigh: 'rgba(226,208,172,.28)',
    rockShadow: 'rgba(38,30,18,.32)', rockBase: 'rgba(190,164,118,.4)',
    ruin: ['#a89a80', '#8a7c64', '#6c604c'], ruinShadow: 'rgba(40,32,20,.28)',
    ruinTop: '#c4b291', ruinMortar: 'rgba(60,50,36,.28)',
    vegetation: 'dry', warm: 'rgba(255,224,170,.06)', edge: 'rgba(40,30,16,.28)',
    dunes: true, cracks: false, ponds: 0
  },
  canyon: {
    base: ['#944f38', '#81422f', '#6b3527'],
    groundLow: [120, 70, 54], groundHigh: [196, 126, 88],
    patchLow: [112, 78, 58], patchHigh: [88, 56, 44], patchAt: 0.62,
    duneLight: 'rgba(240,168,116,.15)', duneMid: 'rgba(220,140,96,.08)',
    duneShadow: 'rgba(70,34,22,.09)',
    rippleLight: 'rgba(255,196,140,.08)', rippleDark: 'rgba(70,32,20,.1)',
    road: ['rgba(112,72,52,.6)', 'rgba(136,88,64,.55)', '#795440', '#6e4b39', '#4b3228', '#553a2d', '#5d4032', '#37241c'],
    pad: ['#8a7464', '#967e6c', 'rgba(56,38,30,.5)'],
    crater: ['rgba(44,24,18,.6)', 'rgba(70,38,26,.34)', 'rgba(150,84,58,0)', 'rgba(220,150,110,.14)'],
    rock: ['#d0986e', '#a86141', '#663423'], rockHigh: 'rgba(255,206,158,.26)',
    rockShadow: 'rgba(42,20,14,.38)', rockBase: 'rgba(150,88,62,.4)',
    ruin: ['#b7826a', '#96634f', '#6e4434'], ruinShadow: 'rgba(44,22,16,.32)',
    ruinTop: '#d6a07e', ruinMortar: 'rgba(70,40,28,.34)',
    vegetation: 'scrub', warm: 'rgba(255,140,80,.07)', edge: 'rgba(44,18,10,.34)',
    dunes: false, cracks: true, ponds: 0
  },
  frontier: {
    base: ['#7c8660', '#6b7653', '#596443'],
    groundLow: [100, 114, 70], groundHigh: [162, 176, 108],
    patchLow: [82, 108, 56], patchHigh: [64, 88, 46], patchAt: 0.5,
    duneLight: 'rgba(206,224,150,.14)', duneMid: 'rgba(178,198,126,.08)',
    duneShadow: 'rgba(46,60,30,.06)',
    rippleLight: 'rgba(218,232,166,.09)', rippleDark: 'rgba(58,72,36,.08)',
    road: ['rgba(112,104,74,.55)', 'rgba(132,124,90,.5)', '#84795c', '#766c52', '#4f4a3c', '#575244', '#5e5949', '#3c382d'],
    pad: ['#858a72', '#8f947c', 'rgba(48,54,38,.5)'],
    crater: ['rgba(38,44,26,.55)', 'rgba(58,66,40,.32)', 'rgba(126,144,84,0)', 'rgba(196,208,148,.14)'],
    rock: ['#b0af94', '#83846c', '#585a44'], rockHigh: 'rgba(226,228,198,.26)',
    rockShadow: 'rgba(30,36,22,.34)', rockBase: 'rgba(160,168,120,.4)',
    ruin: ['#a9ab8a', '#878a6c', '#62654c'], ruinShadow: 'rgba(32,38,24,.3)',
    ruinTop: '#c8cab0', ruinMortar: 'rgba(54,60,38,.3)',
    vegetation: 'lush', warm: 'rgba(206,230,150,.06)', edge: 'rgba(24,36,18,.3)',
    dunes: false, cracks: false, ponds: 4
  }
};

/* ── блокировка сетки ────────────────────────────────────── */
function cellCol(wx) { return clamp(Math.floor(wx / TILE), 0, COLS - 1); }
function cellRow(wy) { return clamp(Math.floor(wy / TILE), 0, ROWS - 1); }
function cellIdx(c, r) { return r * COLS + c; }
function isBlockedCell(c, r) {
  if (c < 0 || r < 0 || c >= COLS || r >= ROWS) return true;
  return G.blocks[r * COLS + c] === 1;
}
function isBlockedWorld(x, y) {
  if (x < 8 || y < 8 || x > WORLD_W - 8 || y > WORLD_H - 8) return true;
  return isBlockedCell(cellCol(x), cellRow(y));
}
function markWorldRect(x, y, w, h, val) {
  const c0 = clamp(Math.floor(x / TILE), 0, COLS - 1), c1 = clamp(Math.floor((x + w - 1) / TILE), 0, COLS - 1);
  const r0 = clamp(Math.floor(y / TILE), 0, ROWS - 1), r1 = clamp(Math.floor((y + h - 1) / TILE), 0, ROWS - 1);
  for (let r = r0; r <= r1; r++) for (let c = c0; c <= c1; c++) G.blocks[r * COLS + c] = val;
}
function markWorldCircle(x, y, rad, val) {
  const c0 = clamp(Math.floor((x - rad) / TILE), 0, COLS - 1), c1 = clamp(Math.floor((x + rad) / TILE), 0, COLS - 1);
  const r0 = clamp(Math.floor((y - rad) / TILE), 0, ROWS - 1), r1 = clamp(Math.floor((y + rad) / TILE), 0, ROWS - 1);
  for (let r = r0; r <= r1; r++) for (let c = c0; c <= c1; c++) {
    const cx = c * TILE + TILE / 2, cy = r * TILE + TILE / 2;
    if (dist2(cx, cy, x, y) < (rad + TILE * 0.42) * (rad + TILE * 0.42)) G.blocks[r * COLS + c] = val;
  }
}
function isAreaFree(x, y, w, h) {
  if (x < 16 || y < 16 || x + w > WORLD_W - 16 || y + h > WORLD_H - 16) return false;
  const c0 = Math.floor(x / TILE), c1 = Math.floor((x + w - 1) / TILE);
  const r0 = Math.floor(y / TILE), r1 = Math.floor((y + h - 1) / TILE);
  for (let r = r0; r <= r1; r++) for (let c = c0; c <= c1; c++) {
    if (isBlockedCell(c, r)) return false;
  }
  return true;
}
function nearBuilding(type, side, x, y, gap = 0) {
  const s = BUILD_DEFS[type].size * TILE;
  for (const e of G.entities) {
    if (e.kind !== 'building' || e.side !== side) continue;
    if (x + s + gap > e.x && x - gap < e.x + e.w && y + s + gap > e.y && y - gap < e.y + e.h) return e;
  }
  return null;
}
function canPlace(type, x, y) {
  const def = BUILD_DEFS[type];
  if (!def) return false;
  const s = def.size * TILE;
  if (!isAreaFree(x, y, s, s)) return false;
  if (G.entities.some(e => e.kind === 'building' && e.hp > 0 &&
      x + s + 6 > e.x + 6 && x < e.x + e.w - 6 && y + s + 6 > e.y + 6 && y < e.y + e.h - 6)) return false;
  return true;
}

/* ── туман войны ─────────────────────────────────────────── */
function updateFog() {
  let changed = false;
  G.fog.set(G.fogSeen); // разведка сохраняется до конца партии
  for (const e of G.entities) {
    if (e.dead || e.side !== 'player') continue;
    const isB = e.kind === 'building';
    const cx = isB ? e.cx : e.x;
    const cy = isB ? e.cy : e.y;
    const rad = isB ? 540 : (e.def.sight || 320);
    const c0 = clamp(Math.floor((cx - rad) / TILE), 0, COLS - 1);
    const c1 = clamp(Math.floor((cx + rad) / TILE), 0, COLS - 1);
    const r0 = clamp(Math.floor((cy - rad) / TILE), 0, ROWS - 1);
    const r1 = clamp(Math.floor((cy + rad) / TILE), 0, ROWS - 1);
    for (let r = r0; r <= r1; r++) {
      const wy = r * TILE + TILE / 2;
      for (let c = c0; c <= c1; c++) {
        const wx = c * TILE + TILE / 2;
        if (dist2(wx, wy, cx, cy) <= rad * rad) {
          const i = r * COLS + c;
          if (!G.fogSeen[i]) changed = true;
          G.fog[i] = 1; G.fogSeen[i] = 1;
        }
      }
    }
  }
  if (changed) G.fogSeenVersion = (G.fogSeenVersion || 0) + 1;
}

/* ── A* ──────────────────────────────────────────────────── */
function clearLine(x1, y1, x2, y2, pad = 8) {
  const d = dist(x1, y1, x2, y2);
  if (d < 1) return !isBlockedWorld(x2, y2);
  const steps = Math.max(1, Math.ceil(d / 13));
  const nx = -(y2 - y1) / d * pad, ny = (x2 - x1) / d * pad;
  for (let i = 1; i <= steps; i++) {
    const t = i / steps;
    const x = lerp(x1, x2, t), y = lerp(y1, y2, t);
    if (isBlockedWorld(x, y)) return false;
    if (pad > 0) {
      if (isBlockedWorld(x + nx, y + ny)) return false;
      if (isBlockedWorld(x - nx, y - ny)) return false;
    }
  }
  return true;
}

function nearestFreeCell(c, r) {
  if (!isBlockedCell(c, r)) return { c, r };
  for (let rad = 1; rad < 14; rad++) {
    for (let dr = -rad; dr <= rad; dr++) {
      for (let dc = -rad; dc <= rad; dc++) {
        if (Math.abs(dr) !== rad && Math.abs(dc) !== rad) continue;
        const nc = c + dc, nr = r + dr;
        if (nc >= 0 && nr >= 0 && nc < COLS && nr < ROWS && !isBlockedCell(nc, nr)) return { c: nc, r: nr };
      }
    }
  }
  return null;
}

const PF = { g: null, f: null, came: null, closed: null, heap: [], hn: 0, stamp: 0, seen: null };

function findPath(sx, sy, tx, ty, pad = 9) {
  const N = COLS * ROWS;
  if (!PF.g) {
    PF.g = new Float32Array(N); PF.f = new Float32Array(N);
    PF.came = new Int32Array(N); PF.closed = new Uint8Array(N); PF.seen = new Uint32Array(N);
    PF.heap = new Int32Array(N * 2);
  }
  if (isBlockedWorld(tx, ty)) {
    const nf = nearestFreeCell(cellCol(tx), cellRow(ty));
    if (nf) { tx = nf.c * TILE + TILE / 2; ty = nf.r * TILE + TILE / 2; }
  }
  let sc = cellCol(sx), sr = cellRow(sy);
  if (isBlockedCell(sc, sr)) {
    const nf = nearestFreeCell(sc, sr);
    if (nf) { sc = nf.c; sr = nf.r; }
  }
  if (clearLine(sx, sy, tx, ty, pad)) return [{ x: tx, y: ty }];

  const g = PF.g, f = PF.f, came = PF.came, closed = PF.closed, seen = PF.seen;
  const stamp = ++PF.stamp;
  const heap = PF.heap; let hn = 0;
  const gc = cellCol(tx), gr = cellRow(ty);
  const start = sr * COLS + sc, goal = gr * COLS + gc;
  if (start === goal) return [{ x: tx, y: ty }];

  const hCost = i => {
    const c = i % COLS, r = (i / COLS) | 0;
    const dx = Math.abs(c - gc), dy = Math.abs(r - gr);
    return (dx + dy) + (Math.SQRT2 - 2) * Math.min(dx, dy);
  };
  const push = (idx, pri) => {
    let i = hn++;
    heap[i] = idx;
    f[idx] = pri;
    while (i > 0) {
      const p = (i - 1) >> 1;
      if (f[heap[p]] <= f[heap[i]]) break;
      const t = heap[p]; heap[p] = heap[i]; heap[i] = t;
      i = p;
    }
  };
  const pop = () => {
    const top = heap[0];
    hn--;
    if (hn > 0) {
      heap[0] = heap[hn];
      let i = 0;
      for (;;) {
        const l = i * 2 + 1, r = l + 1;
        let m = i;
        if (l < hn && f[heap[l]] < f[heap[m]]) m = l;
        if (r < hn && f[heap[r]] < f[heap[m]]) m = r;
        if (m === i) break;
        const t = heap[m]; heap[m] = heap[i]; heap[i] = t;
        i = m;
      }
    }
    return top;
  };

  g[start] = 0; seen[start] = stamp; came[start] = -1; closed[start] = 0;
  push(start, hCost(start));
  let found = false, guard = 0;
  const dirs = [[1,0,1],[-1,0,1],[0,1,1],[0,-1,1],[1,1,1.4142],[1,-1,1.4142],[-1,1,1.4142],[-1,-1,1.4142]];

  while (hn > 0 && guard++ < 6000) {
    const cur = pop();
    if (closed[cur] === 1 && seen[cur] === stamp) continue;
    closed[cur] = 1;
    if (cur === goal) { found = true; break; }
    const cc = cur % COLS, cr = (cur / COLS) | 0;
    for (let k = 0; k < 8; k++) {
      const dc = dirs[k][0], dr = dirs[k][1], cost = dirs[k][2];
      const nc = cc + dc, nr = cr + dr;
      if (nc < 0 || nr < 0 || nc >= COLS || nr >= ROWS) continue;
      if (isBlockedCell(nc, nr)) continue;
      if (dc && dr) {
        if (isBlockedCell(cc + dc, cr) || isBlockedCell(cc, cr + dr)) continue;
      }
      const ni = nr * COLS + nc;
      if (seen[ni] !== stamp) { seen[ni] = stamp; g[ni] = Infinity; closed[ni] = 0; came[ni] = -1; }
      if (closed[ni] === 1) continue;
      const ng = g[cur] + cost;
      if (ng + 1e-4 < g[ni]) {
        g[ni] = ng; came[ni] = cur;
        push(ni, ng + hCost(ni));
      }
    }
  }
  if (!found) {
    // лучший достигнутый узел
    let best = -1, bestH = Infinity;
    for (let i = 0; i < N; i++) {
      if (seen[i] === stamp && closed[i] === 1) {
        const h = hCost(i);
        if (h < bestH) { bestH = h; best = i; }
      }
    }
    if (best < 0) return [{ x: tx, y: ty }];
    return buildPath(best, start, { x: sx, y: sy }, { x: tx, y: ty }, pad);
  }
  return buildPath(goal, start, { x: sx, y: sy }, { x: tx, y: ty }, pad);
}

function buildPath(idx, startIdx, s, target, pad) {
  const cells = [];
  let cur = idx, guard = 0;
  while (cur !== -1 && guard++ < 5000) { cells.push(cur); cur = PF.came[cur]; }
  cells.reverse();
  const pts = cells.map(i => ({ x: (i % COLS) * TILE + TILE / 2, y: ((i / COLS) | 0) * TILE + TILE / 2 }));
  if (pts.length > 0) { pts[0] = { x: s.x, y: s.y }; }
  if (target && !isBlockedWorld(target.x, target.y) && clearLine(pts[pts.length - 1].x, pts[pts.length - 1].y, target.x, target.y, pad)) {
    pts.push({ x: target.x, y: target.y });
  } else if (pts.length) {
    pts[pts.length - 1] = { x: pts[pts.length - 1].x, y: pts[pts.length - 1].y };
  }
  // сглаживание
  const out = [];
  let i = 0;
  while (i < pts.length - 1) {
    let j = pts.length - 1;
    for (; j > i + 1; j--) {
      if (clearLine(pts[i].x, pts[i].y, pts[j].x, pts[j].y, pad)) break;
    }
    out.push(pts[j]);
    i = j;
  }
  if (!out.length) out.push({ x: target.x, y: target.y });
  return out;
}

/* ── шум ─────────────────────────────────────────────────── */
const PERM = new Uint8Array(512);
(function initPerm() {
  const rng = mulberry32(9137);
  const p = new Uint8Array(256);
  for (let i = 0; i < 256; i++) p[i] = i;
  for (let i = 255; i > 0; i--) { const j = (rng() * (i + 1)) | 0; const t = p[i]; p[i] = p[j]; p[j] = t; }
  for (let i = 0; i < 512; i++) PERM[i] = p[i & 255];
})();
function vnoise(x, y) {
  const xi = Math.floor(x), yi = Math.floor(y);
  const xf = x - xi, yf = y - yi;
  const u = xf * xf * (3 - 2 * xf), v = yf * yf * (3 - 2 * yf);
  const a = PERM[(PERM[xi & 255] + (yi & 255)) & 255] / 255;
  const b = PERM[(PERM[(xi + 1) & 255] + (yi & 255)) & 255] / 255;
  const c = PERM[(PERM[xi & 255] + ((yi + 1) & 255)) & 255] / 255;
  const d = PERM[(PERM[(xi + 1) & 255] + ((yi + 1) & 255)) & 255] / 255;
  return lerp(lerp(a, b, u), lerp(c, d, u), v);
}
function fbm(x, y, oct = 4) {
  let v = 0, amp = 0.5, f = 1;
  for (let i = 0; i < oct; i++) { v += vnoise(x * f, y * f) * amp; amp *= 0.5; f *= 2.03; }
  return v;
}

/* ── рисование мира ──────────────────────────────────────── */
function roadDistance(x, y) {
  let best = Infinity;
  for (let i = 0; i < ROAD_PTS.length - 1; i++) {
    const a = ROAD_PTS[i], b = ROAD_PTS[i + 1];
    const dx = b.x - a.x, dy = b.y - a.y;
    const len2 = dx * dx + dy * dy;
    let t = len2 ? ((x - a.x) * dx + (y - a.y) * dy) / len2 : 0;
    t = clamp(t, 0, 1);
    const px = a.x + dx * t, py = a.y + dy * t;
    const d = dist(x, y, px, py);
    if (d < best) best = d;
  }
  return best;
}

function drawRoad(ctx, biome = BIOMES.desert) {
  ctx.save();
  ctx.lineCap = 'round'; ctx.lineJoin = 'round';
  const trace = () => {
    ctx.beginPath();
    ctx.moveTo(ROAD_PTS[0].x, ROAD_PTS[0].y);
    for (let i = 1; i < ROAD_PTS.length - 1; i++) {
      const xc = (ROAD_PTS[i].x + ROAD_PTS[i + 1].x) / 2;
      const yc = (ROAD_PTS[i].y + ROAD_PTS[i + 1].y) / 2;
      ctx.quadraticCurveTo(ROAD_PTS[i].x, ROAD_PTS[i].y, xc, yc);
    }
    ctx.lineTo(ROAD_PTS[ROAD_PTS.length - 1].x, ROAD_PTS[ROAD_PTS.length - 1].y);
  };
  // песчаная обочина
  trace(); ctx.strokeStyle = biome.road[0]; ctx.lineWidth = 132; ctx.stroke();
  trace(); ctx.strokeStyle = biome.road[1]; ctx.lineWidth = 112; ctx.stroke();
  // гравий
  trace(); ctx.strokeStyle = biome.road[2]; ctx.lineWidth = 92; ctx.stroke();
  trace(); ctx.strokeStyle = biome.road[3]; ctx.lineWidth = 86; ctx.stroke();
  // асфальт
  trace(); ctx.strokeStyle = biome.road[4]; ctx.lineWidth = 74; ctx.stroke();
  trace(); ctx.strokeStyle = biome.road[5]; ctx.lineWidth = 68; ctx.stroke();
  trace(); ctx.strokeStyle = biome.road[6]; ctx.lineWidth = 30; ctx.stroke();
  // вытертые колеи
  ctx.globalAlpha = 0.35;
  for (const off of [-15, 15]) {
    ctx.save();
    ctx.translate(off, 0);
    trace(); ctx.strokeStyle = biome.road[7]; ctx.lineWidth = 9; ctx.setLineDash([26, 34]); ctx.stroke();
    ctx.restore();
  }
  ctx.setLineDash([]);
  // трещины
  ctx.globalAlpha = 0.5;
  for (let i = 0; i < 240; i++) {
    const seg = randInt(0, ROAD_PTS.length - 2);
    const t = Math.random();
    const a = ROAD_PTS[seg], b = ROAD_PTS[seg + 1];
    const px = lerp(a.x, b.x, t) + rand(-26, 26), py = lerp(a.y, b.y, t) + rand(-26, 26);
    ctx.strokeStyle = 'rgba(30,28,24,.5)'; ctx.lineWidth = rand(0.6, 1.6);
    ctx.beginPath(); ctx.moveTo(px, py);
    ctx.lineTo(px + rand(-10, 10), py + rand(-10, 10));
    ctx.stroke();
  }
  ctx.restore();
}

function drawPad(ctx, x, y, w, h, seed, biome = BIOMES.desert) {
  const rng = mulberry32(seed);
  ctx.save();
  ctx.translate(x, y);
  ctx.fillStyle = 'rgba(0,0,0,.22)';
  roundRect(ctx, 6, 8, w, h, 18); ctx.fill();
  ctx.fillStyle = biome.pad[0];
  roundRect(ctx, 0, 0, w, h, 16); ctx.fill();
  ctx.fillStyle = biome.pad[1];
  roundRect(ctx, 5, 5, w - 10, h - 10, 12); ctx.fill();
  // плиты
  ctx.strokeStyle = biome.pad[2]; ctx.lineWidth = 1.4;
  for (let gx = 64; gx < w; gx += 128) { ctx.beginPath(); ctx.moveTo(gx, 8); ctx.lineTo(gx, h - 8); ctx.stroke(); }
  for (let gy = 64; gy < h; gy += 128) { ctx.beginPath(); ctx.moveTo(8, gy); ctx.lineTo(w - 8, gy); ctx.stroke(); }
  // пятна и потёртости
  for (let i = 0; i < 46; i++) {
    ctx.globalAlpha = rng() * 0.14 + 0.04;
    ctx.fillStyle = rng() > 0.5 ? '#5f5b4c' : '#b0a992';
    ctx.beginPath();
    ctx.ellipse(rng() * w, rng() * h, rng() * 34 + 6, rng() * 24 + 4, rng() * 3, 0, TAU);
    ctx.fill();
  }
  ctx.globalAlpha = 1;
  // масляные лужи
  for (let i = 0; i < 6; i++) {
    const ox = 60 + rng() * (w - 120), oy = 60 + rng() * (h - 120);
    const g = ctx.createRadialGradient(ox, oy, 2, ox, oy, 26 + rng() * 22);
    g.addColorStop(0, 'rgba(28,26,22,.5)'); g.addColorStop(1, 'rgba(28,26,22,0)');
    ctx.fillStyle = g; ctx.beginPath(); ctx.arc(ox, oy, 46, 0, TAU); ctx.fill();
  }
  // предупреждающая окантовка
  ctx.strokeStyle = 'rgba(196,148,68,.35)'; ctx.lineWidth = 3;
  ctx.setLineDash([22, 16]);
  roundRect(ctx, 10, 10, w - 20, h - 20, 8); ctx.stroke();
  ctx.setLineDash([]);
  ctx.restore();
}

function roundRect(ctx, x, y, w, h, r) {
  if (w < 2 * r) r = w / 2;
  if (h < 2 * r) r = h / 2;
  ctx.beginPath();
  ctx.moveTo(x + r, y);
  ctx.arcTo(x + w, y, x + w, y + h, r);
  ctx.arcTo(x + w, y + h, x, y + h, r);
  ctx.arcTo(x, y + h, x, y, r);
  ctx.arcTo(x, y, x + w, y, r);
  ctx.closePath();
}

function drawCanyonCracks(ctx, rng, biome) {
  ctx.save();
  for (let i = 0; i < 26; i++) {
    let x = 160 + rng() * (WORLD_W - 320), y = 160 + rng() * (WORLD_H - 320);
    if (roadDistance(x, y) < 150) continue;
    let a = -0.4 + rng() * 0.8;
    const segs = 5 + (rng() * 7 | 0);
    ctx.beginPath(); ctx.moveTo(x, y);
    for (let k = 0; k < segs; k++) {
      a += rand(-0.55, 0.55);
      x += Math.cos(a) * rand(24, 64); y += Math.sin(a) * rand(18, 52);
      ctx.lineTo(x, y);
    }
    ctx.strokeStyle = 'rgba(48,20,12,.34)'; ctx.lineWidth = 2.4 + rng() * 2.6; ctx.stroke();
    ctx.strokeStyle = 'rgba(232,160,116,.16)'; ctx.lineWidth = 1.2; ctx.stroke();
    // осыпь по краям разлома
    for (let k = 0; k < 5; k++) {
      const px = x + rand(-26, 26), py = y + rand(-22, 22);
      ctx.fillStyle = rng() > 0.5 ? 'rgba(184,104,70,.32)' : 'rgba(72,34,22,.3)';
      ctx.beginPath(); ctx.ellipse(px, py, rand(2, 7), rand(1, 4), rng() * 3, 0, TAU); ctx.fill();
    }
  }
  // слоистые плато
  for (let i = 0; i < 9; i++) {
    const x = 220 + rng() * (WORLD_W - 440), y = 220 + rng() * (WORLD_H - 440);
    if (roadDistance(x, y) < 190) continue;
    const rx = 90 + rng() * 150, ry = 26 + rng() * 40;
    ctx.save(); ctx.translate(x, y); ctx.rotate(-0.3 + rng() * 0.6);
    ctx.strokeStyle = 'rgba(84,38,24,.24)'; ctx.lineWidth = 7;
    ctx.beginPath(); ctx.ellipse(0, 0, rx, ry, 0, 0, TAU); ctx.stroke();
    ctx.strokeStyle = 'rgba(238,164,118,.15)'; ctx.lineWidth = 2;
    ctx.beginPath(); ctx.ellipse(0, -4, rx * 0.96, ry * 0.9, 0, 0, TAU); ctx.stroke();
    ctx.restore();
  }
  ctx.restore();
}

function drawOasisPonds(ctx, rng, biome) {
  const ponds = [];
  let guard = 0;
  while (ponds.length < biome.ponds && guard++ < 120) {
    const x = 230 + rng() * (WORLD_W - 460), y = 230 + rng() * (WORLD_H - 460);
    const rad = 52 + rng() * 46;
    if (roadDistance(x, y) < 190 + rad) continue;
    if (dist(x, y, PLAYER_BASE.x, PLAYER_BASE.y) < 520 + rad) continue;
    if (dist(x, y, ENEMY_BASE.x, ENEMY_BASE.y) < 600 + rad) continue;
    if (PILE_SPOTS.some(p => dist(x, y, p.x, p.y) < 150 + rad)) continue;
    if (RUINS.some(r => dist(x, y, r.x, r.y) < 220 + rad)) continue;
    if (ponds.some(p => dist(x, y, p.x, p.y) < rad + p.rad + 120)) continue;
    ponds.push({ x, y, rad });
    // влажный берег
    const bank = ctx.createRadialGradient(x, y, rad * 0.6, x, y, rad * 1.5);
    bank.addColorStop(0, 'rgba(44,72,52,.38)');
    bank.addColorStop(0.65, 'rgba(64,96,54,.18)');
    bank.addColorStop(1, 'rgba(64,96,54,0)');
    ctx.fillStyle = bank;
    ctx.beginPath(); ctx.ellipse(x, y, rad * 1.5, rad * 1.15, 0, 0, TAU); ctx.fill();
    // вода
    const water = ctx.createRadialGradient(x - rad * 0.3, y - rad * 0.3, 4, x, y, rad);
    water.addColorStop(0, '#79b8a4'); water.addColorStop(0.55, '#3d7e78'); water.addColorStop(1, '#224c4c');
    ctx.fillStyle = water;
    ctx.beginPath(); ctx.ellipse(x, y, rad, rad * 0.7, 0.2, 0, TAU); ctx.fill();
    ctx.strokeStyle = 'rgba(170,224,196,.42)'; ctx.lineWidth = 1.6;
    ctx.beginPath(); ctx.ellipse(x, y, rad, rad * 0.7, 0.2, 0, TAU); ctx.stroke();
    // блики
    ctx.strokeStyle = 'rgba(218,244,226,.36)'; ctx.lineWidth = 1.2;
    for (let k = 0; k < 5; k++) {
      const yy = y - rad * 0.3 + k * rad * 0.12;
      ctx.beginPath();
      ctx.moveTo(x - rad * 0.5 + rand(-6, 6), yy);
      ctx.quadraticCurveTo(x, yy + rand(-2, 2), x + rad * 0.45, yy);
      ctx.stroke();
    }
    // камыш по берегу
    for (let k = 0; k < 18; k++) {
      const a = rng() * TAU;
      const px = x + Math.cos(a) * rad * rand(0.72, 1.08);
      const py = y + Math.sin(a) * rad * 0.72 * rand(0.72, 1.08);
      ctx.strokeStyle = `rgba(${64 + rng() * 34 | 0},${118 + rng() * 40 | 0},${64 + rng() * 26 | 0},${0.45 + rng() * 0.3})`;
      ctx.lineWidth = 1.1;
      ctx.beginPath(); ctx.moveTo(px, py);
      ctx.quadraticCurveTo(px + rand(-3, 3), py - rand(5, 12), px + rand(-6, 6), py - rand(10, 22));
      ctx.stroke();
    }
    markWorldCircle(x, y, rad * 0.7, 1);
  }
}

function drawRockCluster(ctx, x, y, rad, rng, biome = BIOMES.desert) {
  if (G.rocks3d) G.rocks3d.push({x,y,rad});
  ctx.save();
  ctx.translate(x, y);
  // тень
  ctx.fillStyle = biome.rockShadow;
  ctx.beginPath(); ctx.ellipse(rad * 0.4, rad * 0.5, rad * 1.25, rad * 0.72, 0.25, 0, TAU); ctx.fill();
  const n = randInt(1, 3);
  for (let i = 0; i < n; i++) {
    const ox = i === 0 ? 0 : rand(-rad * 0.7, rad * 0.7);
    const oy = i === 0 ? 0 : rand(-rad * 0.6, rad * 0.6);
    const rr = i === 0 ? rad : rad * rand(0.35, 0.6);
    ctx.beginPath();
    const verts = randInt(6, 8);
    for (let k = 0; k < verts; k++) {
      const a = (k / verts) * TAU + rng() * 0.3;
      const d = rr * (0.78 + rng() * 0.3);
      const px = ox + Math.cos(a) * d, py = oy + Math.sin(a) * d * 0.82;
      k ? ctx.lineTo(px, py) : ctx.moveTo(px, py);
    }
    ctx.closePath();
    const g = ctx.createLinearGradient(ox - rr, oy - rr, ox + rr, oy + rr);
    g.addColorStop(0, biome.rock[0]); g.addColorStop(0.45, biome.rock[1]); g.addColorStop(1, biome.rock[2]);
    ctx.fillStyle = g; ctx.fill();
    ctx.strokeStyle = 'rgba(45,36,24,.45)'; ctx.lineWidth = 1.2; ctx.stroke();
    // верхний блик
    ctx.beginPath();
    ctx.ellipse(ox - rr * 0.22, oy - rr * 0.3, rr * 0.5, rr * 0.28, -0.4, 0, TAU);
    ctx.fillStyle = biome.rockHigh; ctx.fill();
  }
  // трещины
  ctx.strokeStyle = 'rgba(48,38,26,.5)'; ctx.lineWidth = 1;
  ctx.beginPath();
  ctx.moveTo(-rad * 0.3, -rad * 0.2); ctx.lineTo(-rad * 0.05, rad * 0.1); ctx.lineTo(rad * 0.2, rad * 0.05);
  ctx.stroke();
  // песок у основания
  ctx.fillStyle = biome.rockBase;
  ctx.beginPath(); ctx.ellipse(rad * 0.2, rad * 0.55, rad * 1.2, rad * 0.5, 0, 0, TAU); ctx.fill();
  ctx.restore();
}

function drawRuins(ctx, rng, biome = BIOMES.desert) {
  for (const ruin of RUINS) {
    for (const w of ruin.walls) {
      const x = ruin.x + w.x, y = ruin.y + w.y;
      ctx.save();
      ctx.fillStyle = biome.ruinShadow;
      roundRect(ctx, x + 7, y + 8, w.w, w.h, 3); ctx.fill();
      const g = ctx.createLinearGradient(x, y, x + w.w, y + w.h);
      g.addColorStop(0, biome.ruin[0]); g.addColorStop(0.5, biome.ruin[1]); g.addColorStop(1, biome.ruin[2]);
      ctx.fillStyle = g;
      roundRect(ctx, x, y, w.w, w.h, 3); ctx.fill();
      ctx.strokeStyle = 'rgba(56,47,34,.6)'; ctx.lineWidth = 1.4;
      roundRect(ctx, x, y, w.w, w.h, 3); ctx.stroke();
      // кирпичная расшивка
      ctx.strokeStyle = biome.ruinMortar; ctx.lineWidth = 1;
      if (w.w > w.h) {
        for (let bx = x + 12; bx < x + w.w; bx += 26) {
          const bh = w.h * (0.4 + rng() * 0.5);
          ctx.beginPath(); ctx.moveTo(bx, y + w.h - bh); ctx.lineTo(bx, y + w.h); ctx.stroke();
        }
        ctx.beginPath(); ctx.moveTo(x + 4, y + w.h * 0.45); ctx.lineTo(x + w.w - 4, y + w.h * 0.45); ctx.stroke();
      } else {
        for (let by = y + 12; by < y + w.h; by += 26) {
          const bw = w.w * (0.4 + rng() * 0.5);
          ctx.beginPath(); ctx.moveTo(x + w.w - bw, by); ctx.lineTo(x + w.w, by); ctx.stroke();
        }
        ctx.beginPath(); ctx.moveTo(x + w.w * 0.45, y + 4); ctx.lineTo(x + w.w * 0.45, y + w.h - 4); ctx.stroke();
      }
      // обрушенный верх
      ctx.fillStyle = biome.ruinTop;
      for (let k = 0; k < 4; k++) {
        const px = x + rng() * w.w, py = y + rng() * 4;
        ctx.fillRect(px, py, rng() * 7 + 2, 2);
      }
      ctx.restore();
      markWorldRect(x - 4, y - 4, w.w + 8, w.h + 8, 1);
      // обломки
      for (let k = 0; k < 7; k++) {
        const px = x + rand(-20, w.w + 20), py = y + rand(-20, w.h + 20);
        ctx.fillStyle = rng() > 0.5 ? 'rgba(120,108,86,.7)' : 'rgba(88,78,60,.7)';
        ctx.beginPath();
        ctx.ellipse(px, py, rand(3, 9), rand(2, 5), rng() * 3, 0, TAU);
        ctx.fill();
      }
    }
  }
}

function buildTerrain() {
  G.rocks3d = [];
  const canvas = document.createElement('canvas');
  canvas.width = WORLD_W; canvas.height = WORLD_H;
  const ctx = canvas.getContext('2d');
  const rng = mulberry32(MAPS[G.map].seed);
  const biome = BIOMES[MAPS[G.map].biome] || BIOMES.desert;
  G.blocks.fill(0);

  // 1. базовый градиент
  const bg = ctx.createLinearGradient(0, 0, WORLD_W, WORLD_H);
  bg.addColorStop(0, biome.base[0]); bg.addColorStop(0.5, biome.base[1]); bg.addColorStop(1, biome.base[2]);
  ctx.fillStyle = bg; ctx.fillRect(0, 0, WORLD_W, WORLD_H);

  // 2. крупный процедурный шум
  const nw = 480, nh = 384;
  const nc = document.createElement('canvas'); nc.width = nw; nc.height = nh;
  const nctx = nc.getContext('2d');
  const img = nctx.createImageData(nw, nh);
  for (let py = 0; py < nh; py++) {
    for (let px = 0; px < nw; px++) {
      const x = px * 6.667, y = py * 6.667;
      const n = fbm(x / 260, y / 260, 5);
      const m = fbm(x / 90 + 50, y / 90 + 20, 3);
      let r, g, b;
      if (m > biome.patchAt) {
        const t = (m - biome.patchAt) / (1 - biome.patchAt);
        r = lerp(biome.patchLow[0], biome.patchHigh[0], t);
        g = lerp(biome.patchLow[1], biome.patchHigh[1], t);
        b = lerp(biome.patchLow[2], biome.patchHigh[2], t);
      } else {
        const t = clamp((n - 0.32) / 0.5, 0, 1);
        r = lerp(biome.groundLow[0], biome.groundHigh[0], t);
        g = lerp(biome.groundLow[1], biome.groundHigh[1], t);
        b = lerp(biome.groundLow[2], biome.groundHigh[2], t);
      }
      const i = (py * nw + px) * 4;
      img.data[i] = r; img.data[i + 1] = g; img.data[i + 2] = b; img.data[i + 3] = 255;
    }
  }
  nctx.putImageData(img, 0, 0);
  ctx.imageSmoothingEnabled = true;
  ctx.globalAlpha = 0.92;
  ctx.drawImage(nc, 0, 0, WORLD_W, WORLD_H);
  ctx.globalAlpha = 1;

  // 3. дюны
  if (biome.dunes) for (let i = 0; i < 26; i++) {
    const x = rng() * WORLD_W, y = rng() * WORLD_H;
    const rx = 180 + rng() * 520, ry = 60 + rng() * 150;
    const g = ctx.createRadialGradient(x, y, 0, x, y, rx);
    g.addColorStop(0, biome.duneLight);
    g.addColorStop(0.55, biome.duneMid);
    g.addColorStop(1, 'rgba(214,192,150,0)');
    ctx.save();
    ctx.translate(x, y); ctx.rotate(-0.5 + rng() * 0.35);
    ctx.fillStyle = g;
    ctx.beginPath(); ctx.ellipse(0, 0, rx, ry, 0, 0, TAU); ctx.fill();
    ctx.restore();
    // тень дюны
    ctx.save();
    ctx.translate(x + rx * 0.35, y + ry * 0.7); ctx.rotate(-0.5 + rng() * 0.35);
    ctx.fillStyle = biome.duneShadow;
    ctx.beginPath(); ctx.ellipse(0, 0, rx * 0.8, ry * 0.55, 0, 0, TAU); ctx.fill();
    ctx.restore();
  }

  // 4. песчаная рябь
  ctx.save();
  ctx.lineWidth = 1;
  for (let i = 0; i < 2100; i++) {
    const x = rng() * WORLD_W, y = rng() * WORLD_H;
    const len = 6 + rng() * 26, a = -0.35 + rng() * 0.2;
    ctx.strokeStyle = rng() > 0.5 ? biome.rippleLight : biome.rippleDark;
    ctx.beginPath();
    ctx.moveTo(x, y);
    ctx.quadraticCurveTo(x + Math.cos(a) * len * 0.5, y + Math.sin(a) * len * 0.5 - 3, x + Math.cos(a) * len, y + Math.sin(a) * len);
    ctx.stroke();
  }
  ctx.restore();

  // 5. мелкое зерно
  const gc = document.createElement('canvas'); gc.width = 800; gc.height = 640;
  const gctx = gc.getContext('2d');
  const gimg = gctx.createImageData(800, 640);
  for (let i = 0; i < gimg.data.length; i += 4) {
    const v = rng() > 0.5 ? 255 : 0;
    gimg.data[i] = v; gimg.data[i + 1] = v; gimg.data[i + 2] = v;
    gimg.data[i + 3] = Math.floor(rng() * 34);
  }
  gctx.putImageData(gimg, 0, 0);
  ctx.drawImage(gc, 0, 0, WORLD_W, WORLD_H);

  // 6. биомные детали, дорога и площадки
  if (biome.cracks) drawCanyonCracks(ctx, rng, biome);
  if (biome.ponds) drawOasisPonds(ctx, rng, biome);
  drawPad(ctx, 430, 1600, 780, 740, 77, biome);
  drawPad(ctx, 1950, 380, 880, 1060, 91, biome);
  drawRoad(ctx, biome);

  // 7. кратеры
  for (let i = 0; i < 16; i++) {
    let x, y, tries = 0;
    do {
      x = 260 + rng() * (WORLD_W - 520); y = 260 + rng() * (WORLD_H - 520); tries++;
    } while (tries < 30 && (roadDistance(x, y) < 130 ||
      dist(x, y, PLAYER_BASE.x, PLAYER_BASE.y) < 420 || dist(x, y, ENEMY_BASE.x, ENEMY_BASE.y) < 420 ||
      PILE_SPOTS.some(p => dist(x, y, p.x, p.y) < 90)));
    const r = 14 + rng() * 34;
    const g = ctx.createRadialGradient(x, y, 0, x, y, r);
    g.addColorStop(0, biome.crater[0]); g.addColorStop(0.7, biome.crater[1]); g.addColorStop(1, biome.crater[2]);
    ctx.fillStyle = g; ctx.beginPath(); ctx.arc(x, y, r, 0, TAU); ctx.fill();
    ctx.fillStyle = biome.crater[3];
    ctx.beginPath(); ctx.ellipse(x + r * 0.25, y - r * 0.3, r * 1.1, r * 0.55, 0.4, Math.PI, TAU); ctx.fill();
  }

  // 8. руины
  drawRuins(ctx, rng, biome);

  // 9. камни
  const rocks = [];
  let guard = 0;
  while (rocks.length < MAPS[G.map].rocks && guard++ < 400) {
    const x = 90 + rng() * (WORLD_W - 180), y = 90 + rng() * (WORLD_H - 180);
    const rad = 16 + rng() * 30;
    if (roadDistance(x, y) < 130 + rad) continue;
    if (dist(x, y, PLAYER_BASE.x, PLAYER_BASE.y) < 500 + rad) continue;
    if (dist(x, y, ENEMY_BASE.x, ENEMY_BASE.y) < 580 + rad) continue;
    if (PILE_SPOTS.some(p => dist(x, y, p.x, p.y) < 120 + rad)) continue;
    if (RUINS.some(r => dist(x, y, r.x, r.y) < 200 + rad)) continue;
    if (rocks.some(r => dist(x, y, r.x, r.y) < rad + r.rad + 40)) continue;
    rocks.push({ x, y, rad });
    drawRockCluster(ctx, x, y, rad, rng, biome);
    markWorldCircle(x, y, rad * 0.82, 1);
  }
  // валуны по краям карты
  for (let i = 0; i < 24; i++) {
    const side = i % 4;
    let x = 40, y = 40;
    if (side === 0) { x = 30 + rng() * 40; y = 100 + rng() * (WORLD_H - 200); }
    if (side === 1) { x = WORLD_W - 30 - rng() * 40; y = 100 + rng() * (WORLD_H - 200); }
    if (side === 2) { x = 100 + rng() * (WORLD_W - 200); y = 30 + rng() * 40; }
    if (side === 3) { x = 100 + rng() * (WORLD_W - 200); y = WORLD_H - 30 - rng() * 40; }
    drawRockCluster(ctx, x, y, 24 + rng() * 26, rng, biome);
  }

  // 10. растительность и мусор
  const lush = biome.vegetation === 'lush';
  const scrub = biome.vegetation === 'scrub';
  const vegCount = lush ? 980 : scrub ? 430 : 620;
  for (let i = 0; i < vegCount; i++) {
    const x = 40 + rng() * (WORLD_W - 80), y = 40 + rng() * (WORLD_H - 80);
    if (roadDistance(x, y) < 60) continue;
    const kind = rng();
    if (kind < (lush ? 0.66 : 0.52)) {
      // трава
      const n = 3 + (rng() * (lush ? 8 : 5)) | 0;
      const cr = lush ? 82 + rng() * 46 : scrub ? 96 + rng() * 30 : 120 + rng() * 30;
      const cg = lush ? 116 + rng() * 56 : scrub ? 86 + rng() * 24 : 118 + rng() * 24;
      const cb = lush ? 54 + rng() * 30 : scrub ? 62 + rng() * 22 : 62 + rng() * 24;
      ctx.strokeStyle = `rgba(${cr | 0},${cg | 0},${cb | 0},${0.35 + rng() * 0.35})`;
      ctx.lineWidth = 1.1;
      for (let k = 0; k < n; k++) {
        ctx.beginPath();
        ctx.moveTo(x, y);
        ctx.quadraticCurveTo(x + rand(-7, 7), y - rand(4, 12), x + rand(-12, 12), y - rand(8, lush ? 28 : 20));
        ctx.stroke();
      }
    } else if (kind < 0.86) {
      const tone = lush ? (rng() > 0.5 ? 'rgba(54,70,34,.5)' : 'rgba(206,218,158,.28)') : scrub ? (rng() > 0.5 ? 'rgba(74,44,30,.45)' : 'rgba(184,126,88,.32)') : (rng() > 0.5 ? 'rgba(70,60,42,.5)' : 'rgba(200,182,144,.35)');
      ctx.fillStyle = tone;
      ctx.beginPath(); ctx.ellipse(x, y, 1 + rng() * 3, 1 + rng() * 2, rng() * 3, 0, TAU); ctx.fill();
    } else {
      // кустик
      ctx.fillStyle = lush ? 'rgba(52,96,44,.42)' : scrub ? 'rgba(92,74,44,.32)' : 'rgba(104,104,58,.32)';
      for (let k = 0; k < (lush ? 7 : 5); k++) {
        ctx.beginPath();
        ctx.ellipse(x + rand(-7, 7), y + rand(-5, 5), rand(3, lush ? 11 : 8), rand(2, lush ? 7 : 5), rng() * 3, 0, TAU);
        ctx.fill();
      }
    }
  }
  // следы гусениц у дороги
  ctx.save();
  ctx.globalAlpha = 0.16;
  for (let i = 0; i < 22; i++) {
    const seg = randInt(0, ROAD_PTS.length - 2);
    const t = Math.random();
    const a = ROAD_PTS[seg], b = ROAD_PTS[seg + 1];
    const px = lerp(a.x, b.x, t) + rand(-130, 130), py = lerp(a.y, b.y, t) + rand(-130, 130);
    const ang = Math.atan2(b.y - a.y, b.x - a.x) + rand(-0.6, 0.6);
    ctx.save(); ctx.translate(px, py); ctx.rotate(ang);
    ctx.strokeStyle = '#4c4434'; ctx.lineWidth = 7;
    for (let k = 0; k < 2; k++) {
      ctx.setLineDash([10, 9]);
      ctx.beginPath(); ctx.moveTo(-40, k * 11 - 5); ctx.lineTo(40, k * 11 - 5); ctx.stroke();
    }
    ctx.restore();
  }
  ctx.setLineDash([]);
  ctx.restore();

  // 11. тёплая цветокоррекция и затемнение краёв
  const warm = ctx.createLinearGradient(0, 0, WORLD_W, WORLD_H);
  warm.addColorStop(0, biome.warm);
  warm.addColorStop(0.6, 'rgba(255,214,150,0)');
  warm.addColorStop(1, 'rgba(20,24,12,.07)');
  ctx.fillStyle = warm; ctx.fillRect(0, 0, WORLD_W, WORLD_H);

  const edge = ctx.createRadialGradient(WORLD_W / 2, WORLD_H / 2, Math.min(WORLD_W, WORLD_H) * 0.35, WORLD_W / 2, WORLD_H / 2, Math.max(WORLD_W, WORLD_H) * 0.72);
  edge.addColorStop(0, 'rgba(40,30,16,0)'); edge.addColorStop(1, biome.edge);
  ctx.fillStyle = edge; ctx.fillRect(0, 0, WORLD_W, WORLD_H);

  // 12. превью для миникарты
  const thumb = document.createElement('canvas');
  thumb.width = 320; thumb.height = 256;
  const tctx = thumb.getContext('2d');
  tctx.drawImage(canvas, 0, 0, 320, 256);
  tctx.fillStyle = 'rgba(12,16,8,.18)'; tctx.fillRect(0, 0, 320, 256);

  const decals = document.createElement('canvas');
  decals.width = WORLD_W; decals.height = WORLD_H;

  G.terrain = canvas; G.thumb = thumb; G.decals = decals;
  G.terrainCanvas = canvas;
  G.staticBlocks = G.blocks.slice();   // снимок статических препятствий
  G.worldReady = true;
  G.terrainMap = G.map;
  return canvas;
}
