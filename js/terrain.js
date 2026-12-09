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

function drawRoad(ctx) {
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
  trace(); ctx.strokeStyle = 'rgba(146,121,82,.55)'; ctx.lineWidth = 132; ctx.stroke();
  trace(); ctx.strokeStyle = 'rgba(168,145,105,.5)'; ctx.lineWidth = 112; ctx.stroke();
  // гравий
  trace(); ctx.strokeStyle = '#8b7b60'; ctx.lineWidth = 92; ctx.stroke();
  trace(); ctx.strokeStyle = '#7d6f57'; ctx.lineWidth = 86; ctx.stroke();
  // асфальт
  trace(); ctx.strokeStyle = '#514e46'; ctx.lineWidth = 74; ctx.stroke();
  trace(); ctx.strokeStyle = '#5a574e'; ctx.lineWidth = 68; ctx.stroke();
  trace(); ctx.strokeStyle = '#615d53'; ctx.lineWidth = 30; ctx.stroke();
  // вытертые колеи
  ctx.globalAlpha = 0.35;
  for (const off of [-15, 15]) {
    ctx.save();
    ctx.translate(off, 0);
    trace(); ctx.strokeStyle = '#3f3d37'; ctx.lineWidth = 9; ctx.setLineDash([26, 34]); ctx.stroke();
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

function drawPad(ctx, x, y, w, h, seed) {
  const rng = mulberry32(seed);
  ctx.save();
  ctx.translate(x, y);
  ctx.fillStyle = 'rgba(0,0,0,.22)';
  roundRect(ctx, 6, 8, w, h, 18); ctx.fill();
  ctx.fillStyle = '#8f8a78';
  roundRect(ctx, 0, 0, w, h, 16); ctx.fill();
  ctx.fillStyle = '#989280';
  roundRect(ctx, 5, 5, w - 10, h - 10, 12); ctx.fill();
  // плиты
  ctx.strokeStyle = 'rgba(60,58,48,.5)'; ctx.lineWidth = 1.4;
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

function drawRockCluster(ctx, x, y, rad, rng) {
  if (G.rocks3d) G.rocks3d.push({x,y,rad});
  ctx.save();
  ctx.translate(x, y);
  // тень
  ctx.fillStyle = 'rgba(38,30,18,.32)';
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
    g.addColorStop(0, '#b3a184'); g.addColorStop(0.45, '#8c7a60'); g.addColorStop(1, '#5f5240');
    ctx.fillStyle = g; ctx.fill();
    ctx.strokeStyle = 'rgba(45,36,24,.45)'; ctx.lineWidth = 1.2; ctx.stroke();
    // верхний блик
    ctx.beginPath();
    ctx.ellipse(ox - rr * 0.22, oy - rr * 0.3, rr * 0.5, rr * 0.28, -0.4, 0, TAU);
    ctx.fillStyle = 'rgba(226,208,172,.28)'; ctx.fill();
  }
  // трещины
  ctx.strokeStyle = 'rgba(48,38,26,.5)'; ctx.lineWidth = 1;
  ctx.beginPath();
  ctx.moveTo(-rad * 0.3, -rad * 0.2); ctx.lineTo(-rad * 0.05, rad * 0.1); ctx.lineTo(rad * 0.2, rad * 0.05);
  ctx.stroke();
  // песок у основания
  ctx.fillStyle = 'rgba(190,164,118,.4)';
  ctx.beginPath(); ctx.ellipse(rad * 0.2, rad * 0.55, rad * 1.2, rad * 0.5, 0, 0, TAU); ctx.fill();
  ctx.restore();
}

function drawRuins(ctx, rng) {
  for (const ruin of RUINS) {
    for (const w of ruin.walls) {
      const x = ruin.x + w.x, y = ruin.y + w.y;
      ctx.save();
      ctx.fillStyle = 'rgba(40,32,20,.28)';
      roundRect(ctx, x + 7, y + 8, w.w, w.h, 3); ctx.fill();
      const g = ctx.createLinearGradient(x, y, x + w.w, y + w.h);
      g.addColorStop(0, '#a89a80'); g.addColorStop(0.5, '#8a7c64'); g.addColorStop(1, '#6c604c');
      ctx.fillStyle = g;
      roundRect(ctx, x, y, w.w, w.h, 3); ctx.fill();
      ctx.strokeStyle = 'rgba(56,47,34,.6)'; ctx.lineWidth = 1.4;
      roundRect(ctx, x, y, w.w, w.h, 3); ctx.stroke();
      // кирпичная расшивка
      ctx.strokeStyle = 'rgba(60,50,36,.28)'; ctx.lineWidth = 1;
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
      ctx.fillStyle = '#c4b291';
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
  G.blocks.fill(0);

  // 1. базовый градиент
  const bg = ctx.createLinearGradient(0, 0, WORLD_W, WORLD_H);
  bg.addColorStop(0, '#b79a6b'); bg.addColorStop(0.5, '#ab8f62'); bg.addColorStop(1, '#9d8358');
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
      if (m > 0.56) {
        // сухие травянистые пятна
        const t = (m - 0.56) / 0.44;
        r = lerp(156, 138, t); g = lerp(138, 138, t); b = lerp(96, 82, t);
      } else {
        const t = clamp((n - 0.32) / 0.5, 0, 1);
        r = lerp(146, 219, t); g = lerp(126, 195, t); b = lerp(90, 144, t);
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
  for (let i = 0; i < 26; i++) {
    const x = rng() * WORLD_W, y = rng() * WORLD_H;
    const rx = 180 + rng() * 520, ry = 60 + rng() * 150;
    const g = ctx.createRadialGradient(x, y, 0, x, y, rx);
    g.addColorStop(0, 'rgba(230,209,168,.18)');
    g.addColorStop(0.55, 'rgba(214,192,150,.09)');
    g.addColorStop(1, 'rgba(214,192,150,0)');
    ctx.save();
    ctx.translate(x, y); ctx.rotate(-0.5 + rng() * 0.35);
    ctx.fillStyle = g;
    ctx.beginPath(); ctx.ellipse(0, 0, rx, ry, 0, 0, TAU); ctx.fill();
    ctx.restore();
    // тень дюны
    ctx.save();
    ctx.translate(x + rx * 0.35, y + ry * 0.7); ctx.rotate(-0.5 + rng() * 0.35);
    ctx.fillStyle = 'rgba(108,86,54,.055)';
    ctx.beginPath(); ctx.ellipse(0, 0, rx * 0.8, ry * 0.55, 0, 0, TAU); ctx.fill();
    ctx.restore();
  }

  // 4. песчаная рябь
  ctx.save();
  ctx.lineWidth = 1;
  for (let i = 0; i < 2100; i++) {
    const x = rng() * WORLD_W, y = rng() * WORLD_H;
    const len = 6 + rng() * 26, a = -0.35 + rng() * 0.2;
    ctx.strokeStyle = rng() > 0.5 ? 'rgba(238,218,178,.09)' : 'rgba(92,73,46,.07)';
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

  // 6. дорога и площадки
  drawPad(ctx, 430, 1600, 780, 740, 77);
  drawPad(ctx, 1950, 380, 880, 1060, 91);
  drawRoad(ctx);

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
    g.addColorStop(0, 'rgba(52,42,28,.55)'); g.addColorStop(0.7, 'rgba(74,60,40,.32)'); g.addColorStop(1, 'rgba(150,124,84,0)');
    ctx.fillStyle = g; ctx.beginPath(); ctx.arc(x, y, r, 0, TAU); ctx.fill();
    ctx.fillStyle = 'rgba(210,188,146,.14)';
    ctx.beginPath(); ctx.ellipse(x + r * 0.25, y - r * 0.3, r * 1.1, r * 0.55, 0.4, Math.PI, TAU); ctx.fill();
  }

  // 8. руины
  drawRuins(ctx, rng);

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
    drawRockCluster(ctx, x, y, rad, rng);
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
    drawRockCluster(ctx, x, y, 24 + rng() * 26, rng);
  }

  // 10. растительность и мусор
  for (let i = 0; i < 620; i++) {
    const x = 40 + rng() * (WORLD_W - 80), y = 40 + rng() * (WORLD_H - 80);
    if (roadDistance(x, y) < 60) continue;
    const kind = rng();
    if (kind < 0.52) {
      // сухая трава
      const n = 3 + (rng() * 5) | 0;
      ctx.strokeStyle = `rgba(${120 + rng() * 30 | 0},${118 + rng() * 24 | 0},${62 + rng() * 24 | 0},${0.35 + rng() * 0.35})`;
      ctx.lineWidth = 1.1;
      for (let k = 0; k < n; k++) {
        ctx.beginPath();
        ctx.moveTo(x, y);
        ctx.quadraticCurveTo(x + rand(-7, 7), y - rand(4, 12), x + rand(-12, 12), y - rand(8, 20));
        ctx.stroke();
      }
    } else if (kind < 0.86) {
      ctx.fillStyle = rng() > 0.5 ? 'rgba(70,60,42,.5)' : 'rgba(200,182,144,.35)';
      ctx.beginPath(); ctx.ellipse(x, y, 1 + rng() * 3, 1 + rng() * 2, rng() * 3, 0, TAU); ctx.fill();
    } else {
      // кустик
      ctx.fillStyle = 'rgba(104,104,58,.32)';
      for (let k = 0; k < 5; k++) {
        ctx.beginPath();
        ctx.ellipse(x + rand(-7, 7), y + rand(-5, 5), rand(3, 8), rand(2, 5), rng() * 3, 0, TAU);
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
  warm.addColorStop(0, 'rgba(255,224,170,.06)');
  warm.addColorStop(0.6, 'rgba(255,214,150,0)');
  warm.addColorStop(1, 'rgba(92,64,30,.08)');
  ctx.fillStyle = warm; ctx.fillRect(0, 0, WORLD_W, WORLD_H);

  const edge = ctx.createRadialGradient(WORLD_W / 2, WORLD_H / 2, Math.min(WORLD_W, WORLD_H) * 0.35, WORLD_W / 2, WORLD_H / 2, Math.max(WORLD_W, WORLD_H) * 0.72);
  edge.addColorStop(0, 'rgba(40,30,16,0)'); edge.addColorStop(1, 'rgba(40,30,16,.28)');
  ctx.fillStyle = edge; ctx.fillRect(0, 0, WORLD_W, WORLD_H);

  // 12. превью для миникарты
  const thumb = document.createElement('canvas');
  thumb.width = 320; thumb.height = 256;
  const tctx = thumb.getContext('2d');
  tctx.drawImage(canvas, 0, 0, 320, 256);
  tctx.fillStyle = 'rgba(12,16,8,.18)'; tctx.fillRect(0, 0, 320, 256);

  const decals = document.createElement('canvas');
  decals.width = WORLD_W / 2; decals.height = WORLD_H / 2;
  decals.getContext('2d').scale(.5,.5);

  G.terrain = canvas; G.thumb = thumb; G.decals = decals;
  G.terrainCanvas = canvas;
  G.staticBlocks = G.blocks.slice();   // снимок статических препятствий
  G.worldReady = true;
  G.terrainMap = G.map;
  return canvas;
}
