'use strict';
/* ═══════════════════════════════════════════════════════════════════
   ЗАПУСК, ИНТЕРФЕЙС, УПРАВЛЕНИЕ, ИГРОВОЙ ЦИКЛ
   ═══════════════════════════════════════════════════════════════════ */

const $ = id => document.getElementById(id);

const ui = {
  difficulty: 'normal',
  btns: {},
  selSig: '',
  actSig: '',
  lastClick: null,
  hudT: 0, miniT: 0,
  wasLowPower: false,
  helpPaused: false,
  gridTab: null,
  ptrs: new Map(),
  keys: {},
  groups: {},
  hint: false
};

const TAB_ITEMS = {
  struct: ['power', 'barracks', 'factory', 'supply', 'armory', 'nuke', 'repair'],
  def: ['turret', 'gun_tower', 'rocket_tower', 'shock_tower'],
  inf: ['rifle', 'mg', 'rpg', 'sniper', 'hacker'],
  veh: ['tank', 'light_tank', 'siege_tank', 'aa_tank', 'flame_tank', 'scout', 'harvester', 'rocket_tank', 'artillery', 'heavy_tank', 'shock_tank', 'rail_tank'],
  air: ['heli', 'plane']
};

/* ── сообщения ───────────────────────────────────────────── */
function pushMessage(text, cls = '') {
  const wrap = $('messages');
  if (!wrap) return;
  const div = document.createElement('div');
  div.className = 'msg ' + cls;
  div.textContent = text;
  wrap.prepend(div);
  while (wrap.children.length > 6) wrap.lastChild.remove();
  setTimeout(() => {
    if (!div.isConnected) return;
    div.classList.add('fade');
    setTimeout(() => div.remove(), 520);
  }, 5600);
}
function clearMessages() { const w = $('messages'); if (w) w.innerHTML = ''; }

/* ── камера и координаты ─────────────────────────────────── */
function clampCamera() {
  const zoom = G.cam.zoom;
  const vw = G.view.w / zoom, vh = G.view.h / zoom;
  if (vw >= WORLD_W) G.cam.x = (WORLD_W - vw) / 2;
  else G.cam.x = clamp(G.cam.x, 0, WORLD_W - vw);
  const effectiveH = vh / verticalCameraScale(), inset = (effectiveH - vh) / 2;
  if (effectiveH >= WORLD_H) G.cam.y = (WORLD_H - vh) / 2;
  else G.cam.y = clamp(G.cam.y, inset, WORLD_H - vh - inset);
}
function screenToWorld(x, y) {
  return { x: G.cam.x + x / G.cam.zoom, y: G.cam.y + y / G.cam.zoom };
}
function centerOn(wx, wy) {
  G.cam.x = wx - G.view.w / (2 * G.cam.zoom);
  G.cam.y = wy - G.view.h / (2 * G.cam.zoom);
  clampCamera();
}
function zoomAt(x, y, factor) {
  const before = screenToWorld(x, y);
  G.cam.zoom = clamp(G.cam.zoom * factor, 0.42, 2.8);
  const after = screenToWorld(x, y);
  G.cam.x += before.x - after.x;
  G.cam.y += before.y - after.y;
  clampCamera();
}
function verticalCameraScale() { return 1; }

/* ── горизонтальный режим на телефоне ───────────────────── */
function enterLandscape() {
  const el = document.documentElement;
  const rq = el.requestFullscreen || el.webkitRequestFullscreen || el.msRequestFullscreen;
  if (rq) {
    try {
      const p = rq.call(el, { navigationUI: 'hide' });
      if (p && p.catch) p.catch(() => {});
    } catch (e) { /* fullscreen может быть запрещён */ }
  }
  const scr = window.screen;
  if (scr && scr.orientation && typeof scr.orientation.lock === 'function') {
    try {
      const p = scr.orientation.lock('landscape');
      if (p && p.catch) p.catch(() => {});
    } catch (e) { /* блокировка ориентации не поддерживается */ }
  }
  setTimeout(() => { if (G.resize) G.resize(); }, 260);
}

/* ── инициализация ───────────────────────────────────────── */
function initGame() {
  const canvas = $('view');
  G.canvas = canvas;
  G.ctx = canvas.getContext('2d', { alpha: false, desynchronized: true });

  function resize() {
    const w = window.innerWidth, h = window.innerHeight;
    const dpr = Math.min(G.dprCap || 2, window.devicePixelRatio || 1);
    canvas.width = Math.floor(w * dpr);
    canvas.height = Math.floor(h * dpr);
    canvas.style.width = w + 'px';
    canvas.style.height = h + 'px';
    G.view = { w, h, dpr };
    G.ctx = canvas.getContext('2d', { alpha: false, desynchronized: true });
    if (G.running || G.ready) clampCamera();
  }
  G.resize = resize;
  window.addEventListener('resize', resize);
  window.addEventListener('orientationchange', () => setTimeout(() => { G.frameAvg = 16.7; resize(); }, 200));
  document.addEventListener('fullscreenchange', () => setTimeout(() => { G.frameAvg = 16.7; resize(); }, 220));
  document.addEventListener('webkitfullscreenchange', () => setTimeout(() => { G.frameAvg = 16.7; resize(); }, 220));
  resize();

  applyPerformanceMode('auto');
  bindInputs();
  bindUI();
  initMinimap();

  // на узких экранах сразу освобождаем место под карту
  if (isSmallScreen()) setSidebarHidden(true);

  // генерация карты — после первой отрисовки меню
  $('startBtn').querySelector('span').textContent = 'ГЕНЕРАЦИЯ КАРТЫ…';
  $('startBtn').style.filter = 'grayscale(.4)';
  setTimeout(() => {
    buildTerrain();
    G.ready = true;
    $('startBtn').querySelector('span').textContent = 'НАЧАТЬ ОПЕРАЦИЮ';
    $('startBtn').style.filter = '';
    drawMinimap();
    WIND.init();
  }, 80);

  requestAnimationFrame(loop);
  // Minimap scheduling lives only in loop(); no duplicate hidden-panel timer.
}

/* ── новая партия ────────────────────────────────────────── */
function startGame(diff) {
  window.RTSModelCache?.reset();
  setArmyPanelOpen(false);
  if (!G.ready) return;
  if (G.map !== G.terrainMap) buildTerrain();
  G.research = { player: {}, enemy: {} }; G.researchQueue = { player: null, enemy: null };
  G.shockArcs = []; G.touchCommand = false; G.touchSelect = false;
  G.drag = null; G.dragBox = null; G.pinch = null; ui.ptrs.clear(); ui.lastTouchDown = null;
  ui.groups = {};
  G.sandbox = false;
  G.difficulty = diff;
  G.running = true; G.paused = false; G.over = false; G.winner = null;
  G.time = 0; G.endTimer = 0; G.alert = 0;
  G.credits.player = START_CREDITS;
  G.stats = { kills: 0, losses: 0, gathered: 0 };
  G.entities = []; G.projectiles = []; G.particles = []; G.smolders = [];
  G.floats = []; G.markers = []; G.piles = [];
  G.selection = []; G.placing = null; G.rallyMode = false; G.buildTab = 'struct';
  G.hackerMenu = 0; G.hackerCapturePick = 0; G.nukeMode = 0;
  G.nukeStrikes = []; G.nukeClouds = [];
  if (G.fog) G.fog.fill(0);
  if (G.fogSeen) G.fogSeen.fill(0);
  G.fogSeenVersion = (G.fogSeenVersion || 0) + 1;
  G.uid = 1; G.shake = 0;
  G.sides.player = { power: 0, supply: 0, demand: 0, lowPower: false, cap: MAX_UNITS };
  G.sides.enemy = { power: 0, supply: 0, demand: 0, lowPower: false, cap: (DIFF[diff] && DIFF[diff].cap) || MAX_UNITS };
  if (G.staticBlocks) G.blocks.set(G.staticBlocks); else G.blocks.fill(0);
  if (G.decals) G.decals.getContext('2d').clearRect(0, 0, WORLD_W, WORLD_H);

  clearMessages();
  $('endScreen').classList.add('hidden');
  $('menu').classList.add('hidden');
  $('help').classList.add('hidden');
  $('hackerMenu').classList.add('hidden');
  $('rotateHint').classList.add('hidden');
  ui.helpPaused = false;
  ui.selSig = ''; ui.actSig = ''; ui.lastClick = null;
  ui.wasLowPower = false;
  setTab('struct');
  if (isSmallScreen()) setSidebarHidden(true);

  /* ── стартовая база игрока ── */
  spawnBuilding('command', 'player', 512, 1728);
  spawnBuilding('power', 'player', 832, 1856);
  spawnBuilding('supply', 'player', 512, 2048);
  spawnUnit('harvester', 'player', 920, 2140);
  spawnUnit('rifle', 'player', 800, 2110);
  spawnUnit('mg', 'player', 860, 2060);

  /* ── база противника ── */
  spawnBuilding('command', 'enemy', 2432, 448);
  spawnBuilding('power', 'enemy', 2112, 512);
  spawnBuilding('power', 'enemy', 1856, 512);
  spawnBuilding('supply', 'enemy', 2432, 768);
  spawnBuilding('barracks', 'enemy', 2112, 768);
  spawnBuilding('factory', 'enemy', 2432, 1024);
  spawnBuilding('gun_tower', 'enemy', 2688, 960);
  spawnBuilding('rocket_tower', 'enemy', 2016, 1120);
  spawnUnit('harvester', 'enemy', 2260, 1150);
  spawnUnit('harvester', 'enemy', 2160, 1225);
  spawnUnit('rifle', 'enemy', 2060, 990);
  spawnUnit('rifle', 'enemy', 2140, 950);
  spawnUnit('rpg', 'enemy', 2230, 1010);
  spawnUnit('tank', 'enemy', 2140, 1120);
  spawnUnit('scout', 'enemy', 2300, 1180);

  for (const p of PILE_SPOTS) spawnPile(p.x, p.y, Math.round(p.amount * MAPS[G.map].resources));

  updateFog();
  initAI();
  recalcPower();
  setSelection([]);
  G.cam.zoom = window.innerWidth < 700 ? 0.85 : 0.95;
  centerOn(PLAYER_BASE.x, PLAYER_BASE.y);
  WIND.init();

  pushMessage('Связь установлена. База развёрнута.', 'good');
  setTimeout(() => pushMessage('Задача: уничтожить все постройки противника.', ''), 700);
  setTimeout(() => pushMessage('Постройте казармы, военный завод и арсенал.', ''), 1700);
  if (isSmallScreen()) {
    setTimeout(() => pushMessage('Панель строительства: кнопка «СТРОИТЬ» внизу.', 'good'), 2700);
  }
  $('btnPause').classList.remove('off');
  $('btnPause').textContent = '❚❚';
  updateHUD(true);
  updateBuildButtons();
  drawMinimap();
}

/* ── завершение ──────────────────────────────────────────── */
function finishGame(win) {
  if (G.over) return;
  G.over = true; G.winner = win;
  G.selection = []; G.placing = null;
  syncSelectedFlags();
  Sound.fx(win ? 'done' : 'bigexplode');
  $('endTitle').textContent = win ? 'ПОБЕДА' : 'ПОРАЖЕНИЕ';
  $('endStamp').textContent = win ? 'ОПЕРАЦИЯ ЗАВЕРШЕНА' : 'СВЯЗЬ ПОТЕРЯНА';
  $('endText').textContent = win
    ? 'Все постройки противника уничтожены. Сектор под контролем.'
    : 'База пала. Противник захватил сектор.';
  const modal = document.querySelector('#endScreen .modal');
  modal.classList.toggle('win', win);
  modal.classList.toggle('lose', !win);
  $('endStats').innerHTML = `
    <div><b>${fmtTime(G.time)}</b>ВРЕМЯ</div>
    <div><b>${G.stats.kills}</b>УНИЧТОЖЕНО</div>
    <div><b>${G.stats.losses}</b>ПОТЕРЯНО</div>
    <div><b>${fmtNum(G.stats.gathered)}</b>СОБРАНО</div>
    <div><b>${G.stats.kills}</b>ЕДИНИЦ ВРАГА</div>
    <div><b>${Math.round(G.credits.player)}</b>СРЕДСТВ</div>`;
  setTimeout(() => {
    if (G.over) $('endScreen').classList.remove('hidden');
  }, 1400);
}

function checkEndState() {
  if (G.over || !G.running || G.sandbox) return;
  const pb = buildingsOf('player').length;
  const eb = buildingsOf('enemy').length;
  if (!pb) finishGame(false);
  else if (!eb) finishGame(true);
}

/* ── выбор ───────────────────────────────────────────────── */
function syncSelectedFlags() {
  for (const e of G.entities) e.selected = G.selection.includes(e.id);
}
function setSelection(ids, additive = false) {
  const uniq = [];
  for (const id of ids) {
    if (!uniq.includes(id)) uniq.push(id);
  }
  if (additive) {
    for (const id of uniq) if (!G.selection.includes(id)) G.selection.push(id);
  } else {
    G.selection = uniq;
  }
  syncSelectedFlags();
  ui.selSig = '';
  updateSelPanel();
}
function pruneSelection() {
  const before = G.selection.length;
  G.selection = G.selection.filter(id => {
    const e = byId(id);
    return e && !e.dead;
  });
  if (G.selection.length !== before) {
    syncSelectedFlags(); ui.selSig = ''; updateSelPanel();
  }
}
function playerSelection() {
  return G.selection.map(byId).filter(e => e && !e.dead && e.side === 'player');
}
function selectAt(wx, wy, additive) {
  const e = entityAt(wx, wy, null);
  if (!e) {
    if (!additive) { setSelection([]); }
    return;
  }
  if (e.side !== 'player') {
    setSelection([e.id]);
    Sound.fx('select');
    return;
  }
  const now = performance.now();
  const same = ui.lastClick && now - ui.lastClick.t < 340 && ui.lastClick.id === e.id;
  if (same && e.kind === 'unit' && e.type === 'hacker') {
    ui.lastClick = { t: now, id: e.id };
    setSelection([e.id], additive);
    Sound.fx('select');
    openHackerMenu(e);
    return;
  }
  if (same && e.kind === 'unit') {
    const vw = G.view.w / G.cam.zoom, vh = G.view.h / G.cam.zoom;
    const others = unitsOf('player').filter(u => u.type === e.type &&
      u.x > G.cam.x - 40 && u.x < G.cam.x + vw + 40 && u.y > G.cam.y - 40 && u.y < G.cam.y + vh + 40);
    setSelection(others.map(u => u.id), additive);
  } else {
    setSelection([e.id], additive);
  }
  ui.lastClick = { t: now, id: e.id };
  Sound.fx('select');
}
function boxSelect(x1, y1, x2, y2, additive) {
  const ax = Math.min(x1, x2), bx = Math.max(x1, x2);
  const ay = Math.min(y1, y2), by = Math.max(y1, y2);
  const units = unitsOf('player').filter(u => {
    const uy = window.RTSModelSelectionY ? window.RTSModelSelectionY(u) : u.y - (u.def.alt || 0);
    return u.x > ax && u.x < bx && uy > ay && uy < by;
  });
  if (!units.length && !additive) { setSelection([]); return; }
  setSelection(units.map(u => u.id), additive);
  if (units.length) Sound.fx('select');
}
function selectAllArmy() {
  const units = unitsOf('player').filter(u => !u.def.harvester && u.type !== 'hacker');
  setSelection(units.map(u => u.id));
  pushMessage(`Выделено войск: ${units.length}`, '');
}

/* ── размещение и производство ───────────────────────────── */
function activateBuild(type) {
  if (!G.running || G.over) return;
  G.rallyMode = false;
  if (BUILD_DEFS[type]) {
    const def = BUILD_DEFS[type];
    if (G.credits.player < def.cost) {
      pushMessage('Недостаточно средств для строительства', 'warn');
      Sound.fx('deny');
      return;
    }
    G.placing = G.placing === type ? null : type;
    if (G.placing) {
      pushMessage(`Размещение: ${def.name}. ЛКМ — поставить, ПКМ — отмена.`, '');
      Sound.fx('ui');
      if (isSmallScreen()) setSidebarHidden(true);
    }
    updateBuildButtons();
  } else if (UNIT_DEFS[type]) {
    const res = enqueueUnit(type, 'player');
    if (!res.ok) {
      pushMessage(res.reason, 'warn');
      Sound.fx('deny');
    } else {
      Sound.fx('ui');
    }
    updateBuildButtons();
  }
}

function cancelQueued(type) {
  let found = null, idx = -1;
  for (const b of G.entities) {
    if (b.kind !== 'building' || b.side !== 'player') continue;
    for (let i = b.queue.length - 1; i >= 0; i--) {
      if (b.queue[i].type === type) { found = b; idx = i; break; }
    }
    if (found) break;
  }
  if (found) {
    const q = found.queue.splice(idx, 1)[0];
    G.credits.player += q.cost;
    pushMessage('Заказ отменён, средства возвращены', '');
    Sound.fx('ui');
    updateBuildButtons();
  } else if (G.placing === type) {
    G.placing = null;
    updateBuildButtons();
  }
}

function tryPlace(wx, wy) {
  if (!G.placing) return;
  const type = G.placing;
  const def = BUILD_DEFS[type];
  const s = def.size * TILE;
  const px = clamp(Math.round((wx - s / 2) / 32) * 32, 8, WORLD_W - s - 8);
  const py = clamp(Math.round((wy - s / 2) / 32) * 32, 8, WORLD_H - s - 8);
  if (!canPlace(type, px, py)) {
    pushMessage('Здесь нельзя строить: площадка занята', 'warn');
    Sound.fx('deny');
    return;
  }
  if (G.credits.player < def.cost) {
    pushMessage('Недостаточно средств', 'warn');
    Sound.fx('deny');
    return;
  }
  G.credits.player -= def.cost;
  const b = spawnBuilding(type, 'player', px, py, { constructing: true });
  if (b) {
    G.placing = null;
    Sound.fx('build');
    pushMessage(`Строится: ${def.name}`, '');
    dust(b.cx, b.cy, 1.6);
    recalcPower();
  }
  updateBuildButtons();
}

function sellSelected() {
  const bs = playerSelection().filter(e => e.kind === 'building');
  if (!bs.length) return;
  let refund = 0, count = 0;
  for (const b of bs) {
    refund += b.sellValue;
    for (const q of b.queue) refund += Math.floor(q.cost * 0.5);
    b.dead = true;
    markWorldRect(b.x + 5, b.y + 5, b.w - 10, b.h - 10, 0);
    b.hp = 0;
    dust(b.cx, b.cy, 1.8);
    count++;
  }
  G.entities = G.entities.filter(e => !e.dead);
  G.credits.player += refund;
  recalcPower();
  setSelection([]);
  Sound.fx('deposit');
  pushMessage(`Продано строений: ${count}. Возврат: $${fmtNum(refund)}`, '');
  updateBuildButtons();
}

function findPlayerProducer() {
  let best = null, bestScore = Infinity;
  for (const b of G.entities) {
    if (b.kind !== 'building' || b.side !== 'player' || b.constructing || b.dead) continue;
    if (!b.def.produces) continue;
    const n = b.queue.length;
    if (n < 5 && n < bestScore) { bestScore = n; best = b; }
  }
  return best;
}

/* ── UI: панель, кнопки ──────────────────────────────────── */
function setTab(tab) {
  if (G.buildTab === tab && ui.gridTab === tab) {
    document.querySelectorAll('#tabs .tab').forEach(b => b.classList.toggle('active', b.dataset.tab === tab));
    return;
  }
  G.buildTab = tab;
  document.querySelectorAll('#tabs .tab').forEach(b => b.classList.toggle('active', b.dataset.tab === tab));
  rebuildBuildGrid();
}
function rebuildBuildGrid() {
  if (G.buildTab === 'tech') { renderResearchGrid(); return; }
  const grid = $('buildGrid');
  const frag = document.createDocumentFragment ? document.createDocumentFragment() : document.createElement('div');
  ui.btns = {};
  const items = TAB_ITEMS[G.buildTab] || [];
  items.forEach((type, i) => {
    const def = BUILD_DEFS[type] || UNIT_DEFS[type];
    if (!def) return;
    const btn = document.createElement('button');
    btn.className = 'bbtn';
    btn.dataset.type = type;
    btn.innerHTML = `
      <span class="key">${i + 1}</span>
      <span class="ic">${iconSvg(def.icon)}</span>
      <span class="nm">${def.name}</span>
      <span class="cost">${def.cost}</span>
      <span class="qbadge" style="display:none">0</span>
      <div class="prog"><i></i></div>`;
    btn.addEventListener('click', () => activateBuild(type));
    btn.addEventListener('contextmenu', e => {
      e.preventDefault();
      cancelQueued(type);
    });
    frag.appendChild(btn);
    ui.btns[type] = btn;
  });
  if (frag.nodeType === 11) grid.replaceChildren(frag); else { grid.innerHTML=''; while (frag.firstChild) grid.appendChild(frag.firstChild); }
  ui.gridTab = G.buildTab;
  updateBuildButtons();
}

function updateBuildButtons() {
  if (G.buildTab === 'tech') { updateResearchButtons(); return; }
  if (ui.gridTab !== G.buildTab) rebuildBuildGrid();
  const cap = unitsOf('player').length >= MAX_UNITS;
  for (const type in ui.btns) {
    const btn = ui.btns[type];
    const struct = BUILD_DEFS[type];
    const def = struct || UNIT_DEFS[type];
    if (!def || !btn) continue;
    let disabled = false, why = '';
    if (struct) {
      if (G.credits.player < struct.cost) { disabled = true; why = 'мало средств'; }
    } else {
      const cat = def.cat;
      const prod = findProducer('player', cat);
      if (def.req && !hasBuilding('player', def.req)) {
        disabled = true;
        why = 'нужен ' + (((BUILD_DEFS[def.req] || {}).name) || def.req).toLowerCase();
      }
      else if (!prod) { disabled = true; why = cat === 'inf' ? 'нужны казармы' : cat === 'air' ? 'нужен арсенал' : 'нужен завод'; }
      else if (G.credits.player < def.cost) { disabled = true; why = 'мало средств'; }
      else if (cap) { disabled = true; why = 'лимит войск'; }
      else {
        let qfull = true;
        for (const b of buildingsOf('player')) {
          if (b.def.produces === cat && !b.constructing && b.queue.length < 5) { qfull = false; break; }
        }
        if (qfull) { disabled = true; why = 'очередь полна'; }
      }
    }
    if (!struct && def.tech && !G.research.player[def.tech]) { disabled = true; why = 'нужно исследование'; }
    const title = def.desc + (disabled ? `\n${why}` : '');
    if (btn.dataset.dis !== String(disabled)) { btn.classList.toggle('disabled', disabled); btn.dataset.dis = String(disabled); }
    const active = G.placing === type;
    if (btn.dataset.act !== String(active)) { btn.classList.toggle('active', active); btn.dataset.act = String(active); }
    if (btn.title !== title) btn.title = title;

    let old = btn.querySelector('.why');
    if (disabled && why) {
      if (!old) { old = document.createElement('span'); old.className = 'why'; btn.appendChild(old); }
      if (old.textContent !== why) old.textContent = why;
    } else if (old) old.remove();

    const badge = btn.querySelector('.qbadge');
    const prog = btn.querySelector('.prog');
    const fill = prog ? prog.querySelector('i') : null;
    if (struct) {
      if (badge && badge.style.display !== 'none') badge.style.display = 'none';
      if (prog && prog.style.display !== 'none') prog.style.display = 'none';
    } else {
      const info = queueInfo('player', type);
      if (badge) {
        const show = info.count ? 'block' : 'none';
        if (badge.style.display !== show) badge.style.display = show;
        const txt = String(info.count);
        if (badge.textContent !== txt) badge.textContent = txt;
      }
      if (prog) {
        const show = info.count ? 'block' : 'none';
        if (prog.style.display !== show) prog.style.display = show;
        if (fill && info.count) {
          const w = (Math.round(info.prog * 100)) + '%';
          if (fill.style.width !== w) fill.style.width = w;
        }
      }
    }
  }
}

function nukeButtonLabel(btn, b) {
  if (!btn || !b) return;
  if (b.nukeCd > 0) {
    btn.textContent = `ЯДЕРНЫЙ УДАР · ${Math.ceil(b.nukeCd)} с`;
    btn.classList.add('disabled');
    btn.title = 'Идёт перезарядка шахты';
  } else {
    btn.textContent = 'ЯДЕРНЫЙ УДАР';
    btn.classList.remove('disabled');
    btn.title = 'Выбрать точку удара';
  }
}

function refreshActions(ents) {
  const box = $('selActions');
  const p = ents.filter(e => e.kind === 'unit' && e.side === 'player');
  const b = ents.filter(e => e.kind === 'building' && e.side === 'player');
  const hacker = p.find(x => x.type === 'hacker');
  const nukeB = b.find(x => x.def.nuke);
  const sig = (p.length ? 'u' + p.length : '') + (b.length ? 'b' + b.map(x => x.id).join('_') : '') + ents.length +
    (hacker ? 'h' + hacker.id : '') + (nukeB ? 'n' + nukeB.id + '_' + Math.ceil(nukeB.nukeCd) : '');
  if (sig === ui.actSig) {
    const sell = box.querySelector('[data-act="sell"]');
    if (sell) sell.textContent = `ПРОДАТЬ +$${fmtNum(b.reduce((s, x) => s + x.sellValue, 0))}`;
    if (nukeB) nukeButtonLabel(box.querySelector('[data-act="nuke"]'), nukeB);
    return;
  }
  ui.actSig = sig;
  box.innerHTML = '';
  if (p.length) {
    const btn = document.createElement('button');
    btn.dataset.act = 'stop';
    btn.textContent = 'СТОП';
    box.appendChild(btn);
  }
  if (hacker) {
    const btn = document.createElement('button');
    btn.dataset.act = 'hack';
    btn.dataset.id = hacker.id;
    btn.textContent = 'МЕНЮ ХАКЕРА';
    box.appendChild(btn);
  }
  if (nukeB) {
    const btn = document.createElement('button');
    btn.dataset.act = 'nuke';
    btn.dataset.id = nukeB.id;
    btn.className = 'nuke';
    nukeButtonLabel(btn, nukeB);
    box.appendChild(btn);
  }
  if (b.some(x => x.def.produces)) {
    const btn = document.createElement('button');
    btn.dataset.act = 'rally';
    btn.textContent = 'ТОЧКА СБОРА';
    box.appendChild(btn);
  }
  if (b.length) {
    const btn = document.createElement('button');
    btn.dataset.act = 'sell';
    btn.className = 'danger';
    btn.textContent = `ПРОДАТЬ +$${fmtNum(b.reduce((s, x) => s + x.sellValue, 0))}`;
    box.appendChild(btn);
  }
}

function updateSelPanel() {
  const ents = G.selection.map(byId).filter(e => e && !e.dead);
  const nameEl = $('selName'), subEl = $('selSub'), iconEl = $('selIcon'), hp = $('selHp');
  if (!ents.length) {
    if (ui.selSig !== 'empty') {
      ui.selSig = 'empty';
      iconEl.innerHTML = iconSvg('command');
      iconEl.style.opacity = '0.35';
      nameEl.textContent = 'НЕТ ВЫБОРА';
      subEl.textContent = 'ЛКМ — выбрать отряд';
      refreshActions([]);
      $('selActions').innerHTML = '';
      ui.actSig = '';
    }
    hp.style.width = '0%';
    hp.className = '';
    return;
  }
  iconEl.style.opacity = '1';
  const first = ents[0];
  const sig = ents.map(e => e.id + ':' + e.type).join(',') + '|' + ents.length;
  if (sig !== ui.selSig) {
    ui.selSig = sig;
    const sameType = ents.every(e => e.type === first.type);
    iconEl.innerHTML = iconSvg(first.def.icon);
    if (ents.length > 1) {
      nameEl.textContent = sameType ? `${first.def.name.toUpperCase()} ×${ents.length}` : 'СМЕШАННЫЙ ОТРЯД';
      const total = ents.length;
      subEl.textContent = `${total} ед. · ПКМ — приказ`;
    } else if (first.kind === 'unit') {
      nameEl.textContent = first.def.name.toUpperCase();
      if (first.def.harvester) {
        subEl.textContent = first.carry > 0 ? `ГРУЗ: ${Math.floor(first.carry)} / ${first.def.capacity}` : 'СБОР РЕСУРСОВ';
      } else if (first.type === 'hacker') {
        subEl.textContent = hackerModeText(first);
      } else {
        subEl.textContent = `${first.def.desc}`;
      }
    } else {
      nameEl.textContent = first.def.name.toUpperCase();
      if (first.constructing) subEl.textContent = `СТРОИТСЯ: ${Math.round(first.progress * 100)}%`;
      else if (first.queue && first.queue.length) subEl.textContent = `ОЧЕРЕДЬ: ${first.queue.length} · ${Math.round((first.queue[0].t / first.queue[0].total) * 100)}%`;
      else if (first.def.nuke) subEl.textContent = first.nukeCd > 0 ? `ЗАРЯДКА: ${Math.ceil(first.nukeCd)} с` : 'ЯДЕРНЫЙ УДАР ГОТОВ';
      else if (first.def.produces) subEl.textContent = 'ПКМ — точка сбора';
      else subEl.textContent = first.def.desc;
    }
    refreshActions(ents);
  } else {
    // динамические подписи
    if (first.kind === 'unit' && first.def.harvester && ents.length === 1) {
      subEl.textContent = first.carry > 0 ? `ГРУЗ: ${Math.floor(first.carry)} / ${first.def.capacity}` : 'СБОР РЕСУРСОВ';
    } else if (first.kind === 'unit' && first.type === 'hacker' && ents.length === 1) {
      subEl.textContent = hackerModeText(first);
    } else if (first.kind === 'building' && ents.length === 1) {
      if (first.constructing) subEl.textContent = `СТРОИТСЯ: ${Math.round(first.progress * 100)}%`;
      else if (first.queue && first.queue.length) subEl.textContent = `ОЧЕРЕДЬ: ${first.queue.length} · ${Math.round((first.queue[0].t / first.queue[0].total) * 100)}%`;
      else if (first.def.nuke) subEl.textContent = first.nukeCd > 0 ? `ЗАРЯДКА: ${Math.ceil(first.nukeCd)} с` : 'ЯДЕРНЫЙ УДАР ГОТОВ';
    }
  }
  const avg = ents.reduce((s, e) => s + e.hp / e.maxHp, 0) / ents.length;
  hp.style.width = Math.max(0, avg * 100).toFixed(1) + '%';
  hp.className = avg < 0.28 ? 'low' : avg < 0.6 ? 'mid' : '';
}

function updateHUD(force) {
  const now = performance.now() / 1000;
  if (!force && now - ui.hudT < 0.1) return;
  ui.hudT = now;

  const credits = Math.max(0, Math.floor(G.credits.player));
  const cv = $('creditsVal');
  if (cv._last !== credits) { cv.textContent = fmtNum(credits); cv._last = credits; }

  const s = G.sides.player;
  const coverage = s.demand <= 0 ? 1 : clamp(s.supply / s.demand, 0, 1);
  const fill = $('powerFill');
  fill.style.width = Math.round(coverage * 100) + '%';
  fill.className = s.lowPower ? 'bad' : coverage < 0.75 ? 'low' : '';
  $('powerVal').textContent = (s.power >= 0 ? '+' : '') + s.power;
  $('powerVal').style.color = s.lowPower ? '#ff8a6f' : '';

  if (s.lowPower && !ui.wasLowPower) {
    pushMessage('Нехватка энергии! Производство замедлено.', 'warn');
    Sound.fx('deny');
  } else if (!s.lowPower && ui.wasLowPower) {
    pushMessage('Энергоснабжение восстановлено', 'good');
  }
  ui.wasLowPower = s.lowPower;

  $('clock').textContent = fmtTime(G.time);
  const eb = buildingsOf('enemy').length;
  $('missionTask').textContent = G.sandbox ? 'Полигон · стройте и изучайте технику без волн врага' : eb ? `Уничтожить постройки противника · целей: ${eb}` : 'Сектор зачищен';
  const near = unitsOf('enemy').filter(u => dist(u.x, u.y, PLAYER_BASE.x, PLAYER_BASE.y) < 900).length;
  const th = $('threat');
  let level = 'low', label = 'УГРОЗА: НИЗКАЯ';
  if (near >= 6 || G.alert > 0) { level = 'high'; label = 'УГРОЗА: ВЫСОКАЯ'; }
  else if (near > 0) { level = 'mid'; label = 'УГРОЗА: СРЕДНЯЯ'; }
  th.className = level;
  th.textContent = label;

  updateSelPanel();
  if (G.buildTab === 'tech') updateResearchButtons();
  updateTacticalHUD();
}

/* ── помощь / звук / пауза ───────────────────────────────── */
function togglePause() {
  if (!G.running || G.over) return;
  G.paused = !G.paused;
  $('btnPause').classList.toggle('off', G.paused);
  $('btnPause').textContent = G.paused ? '▶' : '❚❚';
}
function toggleSound() {
  Sound.init();
  Sound.setMuted(!Sound.muted);
  G.sound = !Sound.muted;
  $('btnSound').classList.toggle('off', Sound.muted);
  $('btnSound').textContent = Sound.muted ? 'ВЫКЛ' : 'SFX';
  if (!Sound.muted) Sound.fx('ui');
}
function showHelp(show) {
  const h = $('help');
  if (show) {
    ui.helpPaused = G.paused;
    if (G.running && !G.over) G.paused = true;
    h.classList.remove('hidden');
  } else {
    h.classList.add('hidden');
    if (G.running && !G.over) G.paused = ui.helpPaused;
  }
}

/* ── миникарта ───────────────────────────────────────────── */
function initMinimap() {
  const cv = $('minimap');
  let dragging = false;
  const jump = e => {
    const r = cv.getBoundingClientRect();
    const x = clamp((e.clientX - r.left) / r.width, 0, 1) * WORLD_W;
    const y = clamp((e.clientY - r.top) / r.height, 0, 1) * WORLD_H;
    centerOn(x, y);
  };
  cv.addEventListener('pointerdown', e => {
    e.preventDefault();
    dragging = true;
    Sound.resume();
    jump(e);
    cv.setPointerCapture(e.pointerId);
  });
  cv.addEventListener('pointermove', e => { if (dragging) jump(e); });
  cv.addEventListener('pointerup', () => { dragging = false; });
  cv.addEventListener('pointercancel', () => { dragging = false; });
}

/* ── управление ──────────────────────────────────────────── */
function isSmallScreen() {
  return window.innerWidth < 820 || window.innerHeight < 560;
}
function setSidebarHidden(hidden) {
  $('app').classList.toggle('sidebar-hidden', hidden);
  const t = $('sideToggle');
  if (t) {
    t.textContent = hidden ? '◀' : '▶';
    t.title = hidden ? 'Открыть панель строительства' : 'Свернуть панель';
  }
}
function bindUI() {
  $('startBtn').addEventListener('click', () => {
    if (!G.ready) return;
    Sound.init(); Sound.resume();
    enterLandscape();
    startGame(ui.difficulty);
  });
  $('rotGo').addEventListener('click', enterLandscape);
  $('rotSkip').addEventListener('click', () => {
    $('rotateHint').classList.add('hidden');
    setTimeout(() => { if (G.resize) G.resize(); }, 60);
  });
  $('hackerMenu').addEventListener('click', e => {
    if (e.target.id === 'hackerMenu') { closeHackerMenu(); return; }
    const opt = e.target.closest('[data-hack]');
    if (!opt || !G.hackerMenu) return;
    if (opt.dataset.hack === 'upgrade') { upgradeHacker(G.hackerMenu); refreshHackerMenu(); return; }
    if (opt.dataset.hack === 'heist') { hackerHeist(G.hackerMenu); refreshHackerMenu(); return; }
    setHackerMode(G.hackerMenu, opt.dataset.hack);
  });
  $('hackerClose').addEventListener('click', closeHackerMenu);
  document.querySelectorAll('.diff button').forEach(b => {
    b.addEventListener('click', () => {
      ui.difficulty = b.dataset.diff;
      document.querySelectorAll('.diff button').forEach(x => x.classList.toggle('on', x === b));
      Sound.init(); Sound.fx('ui');
    });
  });
  document.querySelectorAll('#tabs .tab').forEach(t => {
    t.addEventListener('click', () => { setTab(t.dataset.tab); Sound.fx('ui'); });
  });
  $('selActions').addEventListener('click', e => {
    const btn = e.target.closest('button');
    if (!btn) return;
    const act = btn.dataset.act;
    if (act === 'stop') {
      stopUnits(playerSelection().filter(x => x.kind === 'unit'));
    } else if (act === 'hack') {
      const u = byId(+btn.dataset.id);
      if (u) openHackerMenu(u);
    } else if (act === 'nuke') {
      beginNuke(+btn.dataset.id);
    } else if (act === 'rally') {
      beginRally();
    } else if (act === 'sell') {
      sellSelected();
    }
  });
  $('btnPause').addEventListener('click', togglePause);
  $('btnSound').addEventListener('click', toggleSound);
  $('btnHelp').addEventListener('click', () => showHelp(true));
  $('helpClose').addEventListener('click', () => showHelp(false));
  $('help').addEventListener('click', e => { if (e.target.id === 'help') showHelp(false); });
  $('sideToggle').addEventListener('click', () => {
    setSidebarHidden(!$('app').classList.contains('sidebar-hidden'));
    setTimeout(clampCamera, 300);
  });
  $('tbBuild').addEventListener('click', () => {
    setSidebarHidden(false);
    $('buildGrid').scrollTop = 0;
  });
  $('againBtn').addEventListener('click', () => {
    $('endScreen').classList.add('hidden'); G.running = false;
    $('menu').classList.remove('hidden');
  });
  bindOperationsUI();
  $('resumeGame').addEventListener('click', () => { if(G.paused){ G.paused=false; $('btnPause').textContent='❚❚'; $('btnPause').classList.remove('off'); $('resumeGame').hidden=true; } });
  $('performanceMode').addEventListener('change', e => applyPerformanceMode(e.target.value));
  $('btnPerformance').addEventListener('click', () => { $('performanceInfo').hidden = !$('performanceInfo').hidden; });
  document.addEventListener('visibilitychange', () => { if (document.hidden && G.running) G.paused = true; lastFrame = 0; });
  $('tbSelectAll').addEventListener('click', () => { const open = $('tacticalDock').hidden; selectAllArmy(); setArmyPanelOpen(open); });
  $('tbStop').addEventListener('click', () => { stopUnits(playerSelection().filter(x => x.kind === 'unit')); });
  $('tbBase').addEventListener('click', () => {
    const c = buildingsOf('player').find(b => b.type === 'command') || buildingsOf('player')[0];
    centerOn(c ? c.cx : PLAYER_BASE.x, c ? c.cy : PLAYER_BASE.y);
  });
}

function bindInputs() {
  const canvas = G.canvas;

  canvas.addEventListener('contextmenu', e => e.preventDefault());

  canvas.addEventListener('pointerdown', e => {
    if (!G.running || G.paused || G.over) return;
    Sound.resume();
    const pointerTime = Number.isFinite(e.timeStamp) ? e.timeStamp : performance.now();
    const rect = canvas.getBoundingClientRect();
    const sx = e.clientX - rect.left, sy = e.clientY - rect.top;
    const w0 = screenToWorld(sx, sy);
    G.mouse.x = sx; G.mouse.y = sy; G.mouse.wx = w0.x; G.mouse.wy = w0.y; G.mouse.inside = true;
    const ptr = { x: sx, y: sy, px: sx, py: sy, type: e.pointerType, button: e.button };
    ui.ptrs.set(e.pointerId, ptr);
    canvas.setPointerCapture(e.pointerId);

    if (ui.ptrs.size === 2) {
      const arr = [...ui.ptrs.values()];
      const mx = (arr[0].x + arr[1].x) / 2, my = (arr[0].y + arr[1].y) / 2;
      G.pinch = {
        dist: Math.max(10, dist(arr[0].x, arr[0].y, arr[1].x, arr[1].y)),
        zoom: G.cam.zoom,
        wx: screenToWorld(mx, my).x,
        wy: screenToWorld(mx, my).y
      };
      G.drag = null; G.dragBox = null;
      return;
    }
    if (ui.ptrs.size > 2) return;

    if (e.pointerType === 'mouse' && e.button === 2) {
      const w = screenToWorld(sx, sy);
      if (G.nukeMode) { G.nukeMode = false; pushMessage('Ядерный удар отменён', ''); return; }
      if (G.hackerCapturePick) { G.hackerCapturePick = 0; pushMessage('Захват отменён', ''); return; }
      if (G.rallyMode) { G.rallyMode = false; return; }
      if (G.placing) { G.placing = null; updateBuildButtons(); return; }
      rightClickOrder(w.x, w.y, e.shiftKey);
      return;
    }
    if (e.pointerType === 'mouse' && e.button === 1) {
      e.preventDefault();
      G.drag = { mode: 'pan', sx, sy, camX: G.cam.x, camY: G.cam.y };
      return;
    }
    if (e.button !== 0) return;
    G.drag = {
      mode: e.pointerType === 'touch' && !G.touchSelect && !(ui.lastTouchDown && pointerTime - ui.lastTouchDown.t >= 0 && pointerTime - ui.lastTouchDown.t < 340 && dist(sx, sy, ui.lastTouchDown.x, ui.lastTouchDown.y) < 36) ? 'pan' : 'select',
      sx, sy, lx: sx, ly: sy,
      camX: G.cam.x, camY: G.cam.y,
      moved: false, touch: e.pointerType === 'touch',
      shift: e.shiftKey || e.ctrlKey
    };
    if (e.pointerType === 'touch') ui.lastTouchDown = { t: pointerTime, x: sx, y: sy };
    G.dragBox = null;
  });

  canvas.addEventListener('pointermove', e => {
    const rect = canvas.getBoundingClientRect();
    const sx = e.clientX - rect.left, sy = e.clientY - rect.top;
    const w = screenToWorld(sx, sy);
    G.mouse.x = sx; G.mouse.y = sy; G.mouse.wx = w.x; G.mouse.wy = w.y;
    G.mouse.inside = true;
    const ptr = ui.ptrs.get(e.pointerId);
    if (ptr) { ptr.px = ptr.x; ptr.py = ptr.y; ptr.x = sx; ptr.y = sy; }

    if (G.pinch && ui.ptrs.size >= 2) {
      const arr = [...ui.ptrs.values()];
      const d = Math.max(10, dist(arr[0].x, arr[0].y, arr[1].x, arr[1].y));
      const mx = (arr[0].x + arr[1].x) / 2, my = (arr[0].y + arr[1].y) / 2;
      const z = clamp(G.pinch.zoom * (d / G.pinch.dist), 0.42, 2.8);
      G.cam.zoom = z;
      const anchor = screenToWorld(mx, my);
      G.cam.x += G.pinch.wx - anchor.x;
      G.cam.y += G.pinch.wy - anchor.y;
      clampCamera();
      return;
    }

    if (!G.drag) {
      if (e.pointerType === 'mouse') updateHover(sx, sy);
      return;
    }

    if (G.drag.touch && G.drag.mode === 'pan') {
      // Finger jitter during a tap must not nudge the camera before issuing an order.
      if (!G.drag.moved && dist(sx, sy, G.drag.sx, G.drag.sy) <= 8) return;
      const dx = sx - (G.drag.moved ? G.drag.lx : G.drag.sx);
      const dy = sy - (G.drag.moved ? G.drag.ly : G.drag.sy);
      G.drag.moved = true;
      G.cam.x -= dx / G.cam.zoom;
      G.cam.y -= dy / (G.cam.zoom * verticalCameraScale());
      G.drag.lx = sx; G.drag.ly = sy;
      clampCamera();
      return;
    }

    if (G.drag.mode === 'pan') {
      G.cam.x = G.drag.camX - (sx - G.drag.sx) / G.cam.zoom;
      G.cam.y = G.drag.camY - (sy - G.drag.sy) / (G.cam.zoom * verticalCameraScale());
      clampCamera();
      G.drag.moved = true;
      return;
    }

    if (G.drag.mode === 'select') {
      if (!G.drag.moved && dist(sx, sy, G.drag.sx, G.drag.sy) > 6) G.drag.moved = true;
      if (G.drag.moved) {
        G.dragBox = { x1: G.drag.sx, y1: G.drag.sy, x2: sx, y2: sy };
      }
    }
  });

  canvas.addEventListener('pointerup', e => {
    const rect = canvas.getBoundingClientRect();
    const sx = e.clientX - rect.left, sy = e.clientY - rect.top;
    const w = screenToWorld(sx, sy);
    const wasPinch = !!G.pinch;
    ui.ptrs.delete(e.pointerId);
    if (ui.ptrs.size < 2) G.pinch = null;
    if (wasPinch) { G.drag = null; G.dragBox = null; return; }
    const drag = G.drag;
    G.drag = null;
    if (!drag) return;
    if (drag.touch && drag.mode === 'pan') {
      G.dragBox = null;
      if (!drag.moved) tapAction(w.x, w.y);
      return;
    }
    if (drag.mode === 'pan') return;
    if (drag.moved) {
      const box = G.dragBox;
      G.dragBox = null;
      if (box) {
        G.touchCommand = false;
        const a = screenToWorld(box.x1, box.y1), b = screenToWorld(box.x2, box.y2);
        boxSelect(a.x, a.y, b.x, b.y, drag.shift);
      }
    } else {
      if (drag.touch) tapAction(w.x, w.y);
      else if (G.nukeMode || G.hackerCapturePick) tapAction(w.x, w.y);
      else if (G.rallyMode) tapAction(w.x, w.y);
      else if (G.placing) tryPlace(w.x, w.y);
      else selectAt(w.x, w.y, drag.shift);
    }
  });

  const cancelPointer = e => {
    ui.ptrs.delete(e.pointerId);
    if (ui.ptrs.size < 2) G.pinch = null;
    G.drag = null; G.dragBox = null;
  };
  canvas.addEventListener('pointercancel', cancelPointer);
  canvas.addEventListener('lostpointercapture', cancelPointer);
  canvas.addEventListener('pointerleave', () => { G.mouse.inside = false; G.hoverId = 0; });

  canvas.addEventListener('wheel', e => {
    if (!G.running) return;
    e.preventDefault();
    const rect = canvas.getBoundingClientRect();
    zoomAt(e.clientX - rect.left, e.clientY - rect.top, e.deltaY > 0 ? 0.88 : 1.14);
  }, { passive: false });

  window.addEventListener('keydown', e => {
    ui.keys[e.code] = true;
    if (e.code === 'F1') { e.preventDefault(); showHelp($('help').classList.contains('hidden')); return; }
    if (!G.running) return;
    if (e.target && /INPUT|SELECT|TEXTAREA/.test(e.target.tagName)) return;
    if (/^Digit[0-9]$/.test(e.code) && (e.ctrlKey || e.metaKey)) {
      e.preventDefault(); ui.groups[e.code] = playerSelection().filter(u => u.kind === 'unit').map(u => u.id); return;
    }
    if (/^Digit[0-9]$/.test(e.code) && e.altKey) {
      e.preventDefault(); setSelection((ui.groups[e.code] || []).filter(id => byId(id) && !byId(id).dead)); return;
    }
    if (e.code === 'Escape') {
      if (!$('help').classList.contains('hidden')) { showHelp(false); return; }
      if (!$('hackerMenu').classList.contains('hidden')) { closeHackerMenu(); return; }
      if (G.nukeMode) { G.nukeMode = false; pushMessage('Ядерный удар отменён', ''); return; }
      if (G.hackerCapturePick) { G.hackerCapturePick = 0; pushMessage('Захват отменён', ''); return; }
      if (G.rallyMode) { G.rallyMode = false; return; }
      if (G.placing) { G.placing = null; updateBuildButtons(); return; }
      if (G.selection.length) setSelection([]);
      return;
    }
    if (e.code === 'KeyP') { e.preventDefault(); togglePause(); return; }
    if (e.code === 'KeyM') { toggleSound(); return; }
    if (e.code === 'KeyA' && (e.ctrlKey || e.metaKey)) {
      e.preventDefault(); selectAllArmy(); return;
    }
    if (e.code === 'KeyH') {
      const c = buildingsOf('player').find(b => b.type === 'command') || buildingsOf('player')[0];
      centerOn(c ? c.cx : PLAYER_BASE.x, c ? c.cy : PLAYER_BASE.y);
      return;
    }
    if (/^Digit[1-6]$/.test(e.code)) {
      const idx = parseInt(e.code.slice(5), 10) - 1;
      const items = TAB_ITEMS[G.buildTab] || [];
      if (items[idx]) activateBuild(items[idx]);
      return;
    }
    if (['ArrowUp', 'ArrowDown', 'ArrowLeft', 'ArrowRight', 'Space'].includes(e.code)) e.preventDefault();
  });
  window.addEventListener('keyup', e => { ui.keys[e.code] = false; });
  window.addEventListener('blur', () => { ui.keys = {}; });
}

function updateHover(sx, sy) {
  if (!G.running || G.over) return;
  const w = screenToWorld(sx, sy);
  const e = entityAt(w.x, w.y, null);
  G.hoverId = e ? e.id : 0;
  const cls = G.placing ? '' : (e && e.side === 'enemy' && G.selection.length ? 'attack' : G.selection.length ? 'move' : '');
  const c = G.canvas;
  c.classList.toggle('attack', cls === 'attack');
  c.classList.toggle('move', cls === 'move');
  const hint = $('cursorHint');
  let text = '';
  if (G.placing) {
    const def = BUILD_DEFS[G.placing];
    text = `${def.name} · $${def.cost} — ЛКМ поставить`;
  } else if (e) {
    text = `${e.def.name} · ${Math.max(0, Math.round(e.hp / e.maxHp * 100))}%`;
    if (e.kind === 'unit' && e.def.harvester && e.carry > 0) text += ` · груз ${Math.round(e.carry)}`;
  }
  if (text && sx < G.view.w - 200) {
    hint.style.display = 'block';
    hint.textContent = text;
    hint.style.left = (sx + 18) + 'px';
    hint.style.top = (sy + 18) + 'px';
    hint.style.transform = '';
  } else {
    hint.style.display = 'none';
  }
}

function tapAction(wx, wy) {
  if (G.paused || G.over) return;
  if (G.placing) { tryPlace(wx, wy); return; }
  if (G.nukeMode) { launchNuke(wx, wy); return; }
  if (G.hackerCapturePick) { hackerCaptureAt(wx, wy); return; }
  const enemy = entityAt(wx, wy, e => e.side === 'enemy');
  const own = entityAt(wx, wy, e => e.side === 'player');
  const pile = G.entities.find(p => p.kind === 'pile' && !p.dead && dist(wx, wy, p.x, p.y) < p.r + 8);
  const sel = playerSelection();
  const producers = sel.filter(e => e.kind === 'building' && e.def.produces && !e.constructing);

  // Режим установки точки сбора: следующий тап ставит флаг
  if (G.rallyMode) {
    G.rallyMode = false;
    if (!own && !enemy && !pile) { setRallyFor(producers, wx, wy); return; }
    pushMessage('Флаг ставится только на свободном месте', 'warn');
    Sound.fx('deny');
    return;
  }

  // Выбраны только завод/казармы и тап по пустому месту — флаг точки сбора
  if (producers.length && sel.every(e => e.kind === 'building') && !own && !enemy && !pile) {
    setRallyFor(producers, wx, wy);
    return;
  }

  const units = sel.filter(e => e.kind === 'unit');
  if (units.length) {
    if (enemy || pile || (!own)) {
      commandMove(wx, wy, false);
      G.touchCommand = false;
      return;
    }
  }
  if (own) { G.touchCommand = false; selectAt(wx, wy, false); return; }
  if (enemy) { setSelection([enemy.id]); return; }
  if (!own && !enemy) setSelection([]);
}

function setRallyFor(buildings, wx, wy) {
  const x = clamp(wx, 20, WORLD_W - 20), y = clamp(wy, 20, WORLD_H - 20);
  for (const b of buildings) {
    if (b.kind !== 'building' || !b.def.produces) continue;
    b.rally = { x, y };
  }
  G.markers.push({ x, y, t: 0.85, type: 'move' });
  Sound.fx('ui');
  const count = buildings.filter(b => b.kind === 'building' && b.def.produces).length;
  if (count) pushMessage(`Точка сбора установлена${count > 1 ? ` (${count})` : ''}`, 'good');
}

function beginRally() {
  const producers = playerSelection().filter(e => e.kind === 'building' && e.def.produces && !e.constructing);
  if (!producers.length) {
    pushMessage('Выберите казармы или военный завод', 'warn');
    Sound.fx('deny');
    return;
  }
  G.placing = null;
  G.rallyMode = true;
  pushMessage('Тапните по пустому месту — там появится флаг сбора', '');
  Sound.fx('ui');
  if (isSmallScreen()) setSidebarHidden(true);
  updateBuildButtons();
}

function hackerModeText(u) {
  if (G.hackerCapturePick === u.id) return 'Выберите вражеское здание на карте.';
  if (u.hackMode === 'steal') return `Ур. ${hackerLevel(u)}/30 · +$${Math.round(hackerIncome(u))}/5 с · взлом ${hackerRange(u)} м`;
  if (u.hackMode === 'capture') {
    const t = u.captureTargetId ? byId(u.captureTargetId) : null;
    return t ? `Захват: ${t.def.name} · ${Math.round((u.captureProgress || 0) * 100)}%` : 'Захват: цель потеряна.';
  }
  return `Ур. ${hackerLevel(u)}/30 · +$${Math.round(hackerIncome(u))}/5 с · взлом ${hackerRange(u)} м`;
}

function openHackerMenu(u) {
  if (!u || u.dead || u.side !== 'player') return;
  G.hackerMenu = u.id;
  const sub = $('hackerMenuSub');
  if (sub) sub.textContent = hackerModeText(u);
  refreshHackerMenu();
  $('hackerMenu').classList.remove('hidden');
  Sound.fx('ui');
}

function closeHackerMenu() {
  G.hackerMenu = 0;
  const el = $('hackerMenu');
  if (el) el.classList.add('hidden');
}

function setHackerMode(id, mode) {
  const u = byId(id);
  if (!u || u.dead || u.side !== 'player') { closeHackerMenu(); return; }
  const old = u.captureTargetId ? byId(u.captureTargetId) : null;
  if (old && old.captureBy === u.id) { old.captureProgress = 0; old.captureBy = 0; }
  u.captureTargetId = 0;
  u.captureProgress = 0;
  if (mode === 'steal') {
    u.hackMode = 'steal';
    u.hackT = 0; u.hackAcc = 0;
    u.path = null; u.order = { kind: 'idle' };
    pushMessage('Хакер: кража денег включена', 'good');
  } else if (mode === 'capture') {
    u.hackMode = 'off';
    G.hackerCapturePick = u.id;
    G.rallyMode = false;
    G.placing = null;
    pushMessage('Тапните вражеское здание для захвата', '');
    if (isSmallScreen()) setSidebarHidden(true);
  } else {
    u.hackMode = 'off';
    u.path = null;
    pushMessage('Режим хакера отключён', '');
  }
  closeHackerMenu();
  Sound.fx('ui');
  ui.selSig = '';
  updateSelPanel();
}

function hackerCaptureAt(wx, wy) {
  const u = byId(G.hackerCapturePick);
  if (!u || u.dead || u.side !== 'player') { G.hackerCapturePick = 0; return; }
  const b = entityAt(wx, wy, e => e.kind === 'building' && e.side === 'enemy');
  if (!b) {
    pushMessage('Нужно тапнуть по вражескому зданию', 'warn');
    Sound.fx('deny');
    return;
  }
  if (b.constructing) {
    pushMessage('Нельзя захватить недостроенное здание', 'warn');
    Sound.fx('deny');
    return;
  }
  G.hackerCapturePick = 0;
  u.hackMode = 'capture';
  u.captureTargetId = b.id;
  u.captureProgress = 0;
  u.hackT = 0;
  u.path = null;
  u.repath = 0;
  u.order = { kind: 'idle' };
  b.captureBy = u.id;
  b.captureProgress = 0;
  pushMessage(`Цель захвата: ${b.def.name}`, 'good');
  Sound.fx('ui');
  ui.selSig = '';
  updateSelPanel();
}

function beginNuke(id) {
  const b = byId(id);
  if (!b || b.dead || !b.def.nuke) return;
  if (b.constructing) { pushMessage('Шахта ещё строится', 'warn'); Sound.fx('deny'); return; }
  if (b.nukeCd > 0) {
    pushMessage(`Ядерная бомба не готова: ${Math.ceil(b.nukeCd)} с`, 'warn');
    Sound.fx('deny');
    return;
  }
  G.nukeMode = b.id;
  G.placing = null;
  G.rallyMode = false;
  G.hackerCapturePick = 0;
  pushMessage('Тапните точку ядерного удара', 'warn');
  Sound.fx('alarm');
  updateBuildButtons();
}

function launchNuke(wx, wy) {
  const b = byId(G.nukeMode);
  G.nukeMode = 0;
  if (!b || b.dead || b.nukeCd > 0) return;
  const x = clamp(wx, 40, WORLD_W - 40);
  const y = clamp(wy, 40, WORLD_H - 40);
  b.nukeCd = NUKE_CD;
  G.nukeStrikes.push({ x, y, t: 2.6, max: 2.6, side: 'player' });
  G.markers.push({ x, y, t: 2.6, type: 'nuke' });
  pushMessage('Ядерный удар запущен', 'warn');
  notify('РЛС: пуск ядерной ракеты', 'warn');
  Sound.fx('alarm');
  Sound.fx('rocket');
  ui.selSig = '';
  updateSelPanel();
}

function rightClickOrder(wx, wy, attackMove) {
  if (G.rallyMode) { G.rallyMode = false; }
  const sel = playerSelection();
  if (!sel.length) return;
  const producers = sel.filter(e => e.kind === 'building' && e.def.produces);
  if (producers.length) {
    setRallyFor(producers, wx, wy);
    return;
  }
  const units = sel.filter(e => e.kind === 'unit');
  if (!units.length) return;
  commandMove(wx, wy, attackMove);
}

/* ── отрисовка рамки выделения ───────────────────────────── */
function drawSelectionBox() {
  if (!G.dragBox || !G.ctx) return;
  const ctx = G.ctx;
  const b = G.dragBox;
  ctx.setTransform(G.view.dpr, 0, 0, G.view.dpr, 0, 0);
  ctx.save();
  ctx.fillStyle = 'rgba(170,240,110,.10)';
  ctx.strokeStyle = 'rgba(200,255,150,.8)';
  ctx.lineWidth = 1;
  ctx.setLineDash([5, 4]);
  ctx.fillRect(b.x1, b.y1, b.x2 - b.x1, b.y2 - b.y1);
  ctx.strokeRect(b.x1, b.y1, b.x2 - b.x1, b.y2 - b.y1);
  ctx.setLineDash([]);
  ctx.restore();
}

/* ── камера с клавиатуры ─────────────────────────────────── */
function updateCamera(dt) {
  const k = ui.keys;
  let dx = 0, dy = 0;
  if (k['KeyW'] || k['ArrowUp']) dy -= 1;
  if (k['KeyS'] || k['ArrowDown']) dy += 1;
  if (k['KeyA'] || k['ArrowLeft']) dx -= 1;
  if (k['KeyD'] || k['ArrowRight']) dx += 1;
  if (!dx && !dy) return;
  const len = Math.hypot(dx, dy) || 1;
  const speed = 760 / G.cam.zoom;
  G.cam.x += (dx / len) * speed * dt;
  G.cam.y += (dy / len) * speed * dt;
  clampCamera();
}

/* ── цикл ────────────────────────────────────────────────── */
let lastFrame = 0;
function updateQuality(frameMs, now) {
  G.frameAvg = G.frameAvg * 0.9 + Math.min(frameMs, 90) * 0.1;
  if (now - G.qualityT < 1500) return;
  G.qualityT = now;
  const avg = G.frameAvg;
  let q = G.quality;
  if (avg > 27) q = Math.max(0.35, q - 0.14);
  else if (avg > 22) q = Math.max(0.35, q - 0.06);
  else if (avg < 15.5 && q < 1) q = Math.min(1, q + 0.05);
  if (q === G.quality) return;
  G.quality = q;
  const wantCap = Math.min(G.maxDpr || 2, q < 0.5 ? 1 : q < 0.75 ? 1.25 : 2);
  const cap = Math.round(900 * (0.5 + 0.5 * q));
  if (G.particles.length > cap) G.particles.length = cap;
  if (wantCap !== G.dprCap) {
    G.dprCap = wantCap;
    if (G.resize) G.resize();
  }
}
function loop(now) {
  requestAnimationFrame(loop);
  if (document.hidden) { lastFrame = 0; return; }
  if (!lastFrame) lastFrame = now;
  if (now - lastFrame < 1000 / (G.frameLimit || 60) - .7) return;
  const rawDt = (now - lastFrame) / 1000;
  lastFrame = now;
  if (G.running && rawDt > 0 && rawDt < 0.3) updateQuality(rawDt * 1000 * (G.frameLimit || 60) / 60, now);
  const dt = Math.min(rawDt, 0.05);

  $('resumeGame').hidden = !(G.running && G.paused && !G.over);
  if (G.running) {
    updateCamera(dt);
    if (!G.paused && !G.over) {
      const simulationStart = performance.now();
      updateWorld(dt);
      updateAI(dt);
      WIND.update(dt);
      G.alert = Math.max(0, G.alert - dt);
      pruneSelection();
      checkEndState();
      G.simulationMs = performance.now() - simulationStart;
    }
    const renderStart = performance.now();
    renderFrame();
    G.renderMs = performance.now() - renderStart;
    drawSelectionBox();
    if (now - ui.miniT > 120) { ui.miniT = now; if (!$('app').classList.contains('sidebar-hidden')) drawMinimap(); }
    if (now - ui.hudT * 1000 > 100) updateHUD();
    if (now - (ui.perfT || 0) > 1000) { ui.perfT = now; updatePerformanceInfo(rawDt); }
    if (now - (ui.buildT || 0) > 250) { ui.buildT = now; updateBuildButtons(); }
  }
}

/* ── старт ───────────────────────────────────────────────── */
window.addEventListener('load', initGame);

function applyPerformanceMode(mode) {
  window.RTSModelCache?.reset();
  G.performanceMode = mode;
  G.androidHost = window.location?.hostname === 'appassets.androidplatform.net';
  const constrained = mode === 'economy' || (mode === 'auto' && G.androidHost);
  G.frameLimit = constrained ? 30 : 60;
  G.maxDpr = mode === 'quality' ? 2 : mode === 'economy' ? 1 : 1.5;
  G.dprCap = G.maxDpr;
  G.simpleFX = mode !== 'quality';
  G.frameAvg = 16.7; G.quality = 1;
  if (G.resize) G.resize();
}
function updatePerformanceInfo(dt) {
  const out = $('performanceInfo');
  if (out.hidden) return;
  const native = window.RTSNative;
  out.textContent = (G.androidHost ? 'Android WebView' : 'Браузер') + ' · ' + Math.round(1 / Math.max(.001,dt)) + '/' + G.frameLimit + ' FPS · DPR ' + G.view.dpr.toFixed(2) + ' · ' + G.performanceMode + '\n' +
    'Модели ' + Math.round((window.RTSModelCache?.bytes||0)/1048576) + ' МиБ · рендер ' + Math.round(G.renderMs || 0) + ' мс · симуляция ' + Math.round(G.simulationMs || 0) + ' мс · JNI ' + (native?.enabled ? 'вкл' : 'выкл') + '\n' + navigator.userAgent;
}
