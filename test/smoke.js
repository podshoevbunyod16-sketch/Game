'use strict';
/* Headless smoke test: stubs DOM/Canvas, loads all game scripts, simulates a battle. */
import { readFileSync } from 'fs';
import { fileURLToPath } from 'url';
import { dirname, join } from 'path';

const here = dirname(fileURLToPath(import.meta.url));
const root = join(here, '..');

/* ── Canvas 2D context stub ─────────────────────────────── */
function makeCtx() {
  const grad = { addColorStop() {} };
  return {
    canvas: null,
    fillStyle: '#000', strokeStyle: '#000', lineWidth: 1, globalAlpha: 1,
    globalCompositeOperation: 'source-over', lineCap: 'butt', lineJoin: 'miter',
    font: '10px sans-serif', textAlign: 'left', textBaseline: 'alphabetic',
    imageSmoothingEnabled: true,
    save() {}, restore() {}, translate() {}, rotate() {}, scale() {},
    setTransform() {}, transform() {}, resetTransform() {},
    clearRect() {}, fillRect() {}, strokeRect() {},
    beginPath() {}, moveTo() {}, lineTo() {}, arc() {}, arcTo() {},
    ellipse() {}, quadraticCurveTo() {}, bezierCurveTo() {}, rect() {}, closePath() {},
    fill() {}, stroke() {}, clip() {},
    createLinearGradient() { return grad; },
    createRadialGradient() { return grad; },
    createImageData(w, h) {
      return { data: new Uint8ClampedArray(Math.max(4, Math.floor(w * h) * 4)), width: w, height: h };
    },
    getImageData(x, y, w, h) {
      return { data: new Uint8ClampedArray(Math.max(4, Math.floor(w * h) * 4)), width: w, height: h };
    },
    putImageData() {}, drawImage() {},
    fillText() {}, strokeText() {}, measureText(t) { return { width: (t ? String(t).length : 0) * 6 }; },
    setLineDash() {}, getLineDash() { return []; }
  };
}

/* ── element stub ───────────────────────────────────────── */
function makeClassList() {
  const set = new Set();
  return {
    add(...c) { c.forEach(x => set.add(x)); },
    remove(...c) { c.forEach(x => set.delete(x)); },
    toggle(c, f) { const on = f === undefined ? !set.has(c) : !!f; on ? set.add(c) : set.delete(c); return on; },
    contains(c) { return set.has(c); }
  };
}
function makeEl(tag = 'div') {
  const el = {
    tagName: String(tag).toUpperCase(), id: '', _listeners: {}, children: [],
    style: {}, dataset: {}, classList: makeClassList(),
    innerHTML: '', textContent: '', title: '', className: '', isConnected: true,
    width: 0, height: 0,
    addEventListener(t, fn) { (this._listeners[t] = this._listeners[t] || []).push(fn); },
    removeEventListener() {},
    appendChild(c) { c._parent = this; this.children.push(c); this.lastChild = c; return c; },
    prepend(c) { c._parent = this; this.children.unshift(c); if (!this.lastChild) this.lastChild = c; return c; },
    remove() {
      this.isConnected = false;
      if (this._parent) {
        const i = this._parent.children.indexOf(this);
        if (i >= 0) this._parent.children.splice(i, 1);
        this._parent.lastChild = this._parent.children[this._parent.children.length - 1] || null;
      }
    },
    querySelector() { return makeEl('span'); },
    querySelectorAll() { return []; },
    closest() { return null; },
    setAttribute() {}, getAttribute() { return null; },
    setPointerCapture() {}, releasePointerCapture() {},
    getBoundingClientRect() {
      return { left: 0, top: 0, width: this.width || 800, height: this.height || 600,
        right: this.width || 800, bottom: this.height || 600, x: 0, y: 0 };
    },
    getContext() { return makeCtx(); },
    focus() {},
    click() { (this._listeners.click || []).forEach(f => f({ preventDefault() {}, target: this })); }
  };
  return el;
}
function makeCanvas(w = 300, h = 150) {
  const c = makeEl('canvas');
  c.width = w; c.height = h;
  const ctx = makeCtx(); ctx.canvas = c;
  c.getContext = () => ctx;
  return c;
}

/* ── document / window ──────────────────────────────────── */
const idCache = {};
const documentStub = {
  getElementById(id) {
    if (idCache[id]) return idCache[id];
    const el = (id === 'view') ? makeCanvas(1280, 720)
      : (id === 'minimap') ? makeCanvas(320, 256)
      : makeEl();
    el.id = id;
    idCache[id] = el;
    return el;
  },
  createElement(tag) { return tag === 'canvas' ? makeCanvas() : makeEl(tag); },
  querySelector() { return makeEl(); },
  querySelectorAll() { return []; },
  addEventListener() {},
  body: makeEl('body'),
  documentElement: makeEl('html')
};
const windowStub = {
  innerWidth: 1280, innerHeight: 720, devicePixelRatio: 1,
  AudioContext: undefined, webkitAudioContext: undefined,
  _l: {},
  addEventListener(t, fn) { (this._l[t] = this._l[t] || []).push(fn); },
  removeEventListener() {},
  location: { href: 'file:///game/' }
};

/* ── compile all game scripts in one browser-like scope ─── */
const files = ['core.js', 'operations.js', 'terrain.js', 'entities.js', 'ai.js', 'render.js', 'main.js'];
let code = files.map(f => readFileSync(join(root, 'js', f), 'utf8')).join('\n;\n');

const testCode = `
/* ================= SMOKE TEST ================= */
let __virtualMs = 0;
performance.now = () => __virtualMs;
let __rafCount = 0;

function __step(ms) {
  __virtualMs += ms;
  loop(__virtualMs);
}
function __assert(cond, msg) { if (!cond) throw new Error('ASSERT: ' + msg); }
function __log(tag) {
  const pb = buildingsOf('player').length, eb = buildingsOf('enemy').length;
  const pu = unitsOf('player').length, eu = unitsOf('enemy').length;
  const harv = unitsOf('player').filter(u => u.def.harvester).length;
  console.log('[' + tag + '] t=' + G.time.toFixed(1) +
    ' ent=' + G.entities.length + ' piles=' + G.piles.length +
    ' structures P/E=' + pb + '/' + eb + ' units P/E=' + pu + '/' + eu +
    ' harv=' + harv + ' $=' + Math.floor(G.credits.player) +
    ' power=' + G.sides.player.power + ' over=' + G.over);
}

initGame();
__assert(G.worldReady, 'terrain built');
__assert(!!G.staticBlocks, 'staticBlocks snapshot exists');
__assert(G.staticBlocks.some(v => v === 1), 'static blocks contain obstacles');
__log('boot');

startGame('easy');
__assert(G.running && !G.over, 'game started');
__assert(G.entities.length > 0 && G.piles.length === PILE_SPOTS.length, 'entities and piles spawned');
__log('start');

// Selection + move order
const startUnits = unitsOf('player');
__assert(startUnits.length === 3, 'player starts with 3 units');
setSelection(startUnits.map(u => u.id));
__assert(G.selection.length === 3, 'selection works');
issueMove(startUnits, 1250, 1900, true);
__assert(startUnits.every(u => u.order.kind === 'attackmove'), 'attack-move orders issued');

// Production: build barracks + power plant on open ground near the base
activateBuild('barracks');
__assert(G.placing === 'barracks', 'barracks placement mode armed');
tryPlace(400, 1750);
__assert(buildingsOf('player').some(b => b.type === 'barracks'), 'barracks placed');
activateBuild('power');
tryPlace(420, 2050);
__assert(buildingsOf('player').some(b => b.type === 'power' && b.y > 1900), 'extra power placed');

// Let construction finish
for (let i = 0; i < 460; i++) { __step(50); if (G.over) break; }
const barracks = buildingsOf('player').find(b => b.type === 'barracks');
__assert(barracks && !barracks.constructing, 'barracks construction finished');

// Queue infantry
const enq = enqueueUnit('rifle', 'player');
__assert(enq.ok, 'rifle enqueued: ' + (enq.reason || ''));
const enq2 = enqueueUnit('rpg', 'player');
__assert(enq2.ok, 'rpg enqueued: ' + (enq2.reason || ''));

// simulate 40 more seconds so units pop out
for (let i = 0; i < 800; i++) { __step(50); if (G.over) break; }
__log('t60');

// Harvesters should be gathering / carrying
const harv = unitsOf('player').filter(u => u.def.harvester);
__assert(harv.length >= 1, 'harvester alive');
__assert(harv.some(u => u.order.kind === 'gather' || u.order.kind === 'return' || u.carry > 0), 'harvester working');

// Order a harvester to a pile via commandMove (right-click path)
const pile = G.piles[0];
if (pile) {
  setSelection(harv.map(u => u.id));
  commandMove(pile.x, pile.y, false);
  __assert(harv.some(u => u.order.kind === 'gather' && u.order.pileId === pile.id), 'gather order via commandMove');
}

// Right-click rally on a producer (regression: previously threw ReferenceError)
const producers = buildingsOf('player').filter(b => b.def.produces);
if (producers.length) {
  setSelection([producers[0].id]);
  rightClickOrder(1300, 1900, false);
  __assert(producers[0].rally, 'rally point set');
  // Touch: select factory, tap empty ground -> flag appears there
  producers[0].rally = null;
  tapAction(1400, 1650);
  __assert(producers[0].rally && Math.abs(producers[0].rally.x - 1400) < 1, 'touch tap sets rally flag');
  // Rally mode button -> next tap commits flag
  G.rallyMode = true;
  tapAction(1520, 1720);
  __assert(!G.rallyMode && Math.abs(producers[0].rally.x - 1520) < 1, 'rally mode sets flag and exits');

  // Produced units must move to the rally point, not idle at the factory exit.
  const seen = new Set(unitsOf('player').map(u => u.id));
  const rally = producers[0].rally;
  const rallyEnq = enqueueUnit('rifle', 'player');
  __assert(rallyEnq.ok, 'rally test unit enqueued: ' + (rallyEnq.reason || ''));
  const rallyQueue = producers[0].queue.find(q => q.type === 'rifle');
  __assert(rallyQueue, 'rally test unit queued at producer');
  rallyQueue.t = rallyQueue.total;
  __step(50);
  const fresh = unitsOf('player').find(u => !seen.has(u.id) && u.type === 'rifle');
  __assert(fresh && fresh.order.kind === 'move' && Math.abs(fresh.order.x - rally.x) < 1, 'produced unit receives rally move order');
  const rallyD0 = dist(fresh.x, fresh.y, rally.x, rally.y);
  for (let i = 0; i < 400; i++) __step(50);
  const rallyD1 = dist(fresh.x, fresh.y, rally.x, rally.y);
  __assert(rallyD1 < rallyD0 - 100, 'produced unit exits producer and moves toward rally point');
}

// Local map / HUD / render calls
drawMinimap();
renderFrame();
updateHUD(true);

// simulate to 3 minutes total
for (let i = 0; i < 2400; i++) { __step(50); if (G.over) break; }
__log('t180');

// Economy should have produced income; AI should have units
__assert(G.entities.length > 0, 'world still populated');

// Kill all enemy buildings to test victory path
for (const b of buildingsOf('enemy')) damage(b, 999999, null, 'shell');
for (let i = 0; i < 8; i++) __step(50);
if (!G.over) {
  // finishGame is triggered by checkEndState in loop
}
__assert(G.over === true && G.winner === true, 'victory detected after destroying enemy structures');
__log('victory');

// Restart to ensure cleanup + static blocks restoration
startGame('normal');
__assert(G.running && !G.over, 'restart works');
__assert(G.blocks.some((v, i) => v === 1) && G.staticBlocks.some(v => v === 1), 'obstacles restored on restart');
for (let i = 0; i < 200; i++) __step(50);
__log('restart');

// ── UI / interaction coverage ──
function __key(code, opts) {
  const e = Object.assign({ code, preventDefault() {}, shiftKey: false, ctrlKey: false, metaKey: false }, opts || {});
  for (const fn of (window._l.keydown || [])) fn(e);
  for (const fn of (window._l.keyup || [])) fn(e);
}
__key('KeyP'); __assert(G.paused, 'P pauses');
__key('KeyP'); __assert(!G.paused, 'P unpauses');
__key('KeyM'); __key('KeyM'); // sound toggle (no AudioContext -> no-op safe)
__key('F1'); // help open
showHelp(false);
__key('Escape');
__key('KeyH');
__key('Digit2'); // build hotkey branch

setTab('inf');
__assert(G.buildTab === 'inf', 'infantry tab');
setTab('veh');
__assert(G.buildTab === 'veh', 'vehicle tab');
setTab('def');
__assert(G.buildTab === 'def', 'defense tab');
__assert(TAB_ITEMS.def.includes('gun_tower') && TAB_ITEMS.def.includes('rocket_tower'), 'defense tab has new towers');
for (const tab in TAB_ITEMS) {
  for (const type of TAB_ITEMS[tab]) {
    const def = BUILD_DEFS[type] || UNIT_DEFS[type];
    __assert(def && ICON[def.icon], 'tab item has definition and icon: ' + type);
  }
}
setTab('struct');

zoomAt(400, 300, 1.1);
centerOn(PLAYER_BASE.x, PLAYER_BASE.y);
const vw = screenToWorld(100, 100);
__assert(vw.x >= 0 && vw.y >= 0, 'screenToWorld works');
selectAllArmy();
__assert(G.selection.length >= 1, 'select all army');
stopUnits(playerSelection().filter(e => e.kind === 'unit'));
boxSelect(0, 0, 2000, 2000, false);
tapAction(PLAYER_BASE.x, PLAYER_BASE.y);
updateHover(120, 120);

// place + sell a turret
const creditsBefore = G.credits.player;
activateBuild('turret');
__assert(G.placing === 'turret', 'turret placement armed');
tryPlace(760, 1560);
const turret = buildingsOf('player').find(b => b.type === 'turret');
__assert(!!turret, 'turret placed');
setSelection([turret.id]);
sellSelected();
__assert(!buildingsOf('player').some(b => b.type === 'turret'), 'turret sold');
__assert(G.credits.player > creditsBefore - 550, 'sell refund applied');

// ── new content: armory tech gate, new towers, repair bay ──
__assert(BUILD_DEFS.gun_tower && BUILD_DEFS.rocket_tower && BUILD_DEFS.armory && BUILD_DEFS.repair,
  'new buildings defined');
__assert(UNIT_DEFS.sniper && UNIT_DEFS.rocket_tank && UNIT_DEFS.heavy_tank && UNIT_DEFS.artillery,
  'new units defined');
__assert(BUILD_DEFS.gun_tower.weapon.proj === 'bullet', 'machine-gun tower uses bullets');
__assert(BUILD_DEFS.rocket_tower.weapon.proj === 'rocket', 'rocket tower uses rockets');

const testBarracks = spawnBuilding('barracks', 'player', 1050, 1550);
__assert(testBarracks && testBarracks.def.produces === 'inf', 'test barracks for tech gate');
const noArmory = enqueueUnit('sniper', 'player');
__assert(!noArmory.ok && /Арсенал/i.test(noArmory.reason || ''), 'sniper blocked without armory');

const armory = spawnBuilding('armory', 'player', 1450, 2050, { constructing: true });
armory.progress = 0.99;
for (let i = 0; i < 8; i++) __step(50);
__assert(hasBuilding('player', 'armory'), 'armory construction completes tech gate');
const withArmory = enqueueUnit('sniper', 'player');
__assert(withArmory.ok, 'sniper unlocked by armory: ' + (withArmory.reason || ''));
cancelQueued('sniper');

const repairBay = spawnBuilding('repair', 'player', 600, 250, { constructing: true });
repairBay.progress = 0.99;
for (let i = 0; i < 8; i++) __step(50);
__assert(hasBuilding('player', 'repair'), 'repair bay built');
const damagedTank = spawnUnit('tank', 'player', repairBay.cx, repairBay.cy + repairBay.h / 2 + 40);
damagedTank.hp = damagedTank.maxHp * 0.35;
const hpBeforeRepair = damagedTank.hp;
for (let i = 0; i < 20; i++) __step(50);
__assert(damagedTank.hp > hpBeforeRepair, 'repair bay heals damaged vehicles');
const showcase = ['sniper', 'scout', 'rocket_tank', 'heavy_tank', 'artillery'];
showcase.forEach((type, i) => {
  const u = spawnUnit(type, 'player', repairBay.cx - 120 + i * 48, repairBay.cy + 130);
  __assert(!!u && u.def === UNIT_DEFS[type], 'spawned new unit: ' + type);
});

// ── new mechanics: hacker, air production, nuke, fog ──
const hk = spawnUnit('hacker', 'player', PLAYER_BASE.x + 120, PLAYER_BASE.y - 80);
__assert(!!hk && hk.type === 'hacker', 'hacker spawned');
setHackerMode(hk.id, 'steal');
__assert(hk.hackMode === 'steal', 'hacker steal mode');
const hackCredits0 = G.credits.player;
for (let i = 0; i < 100; i++) __step(50);
__assert(G.credits.player > hackCredits0 + 3, 'hacker steals credits');

const capFoe = spawnBuilding('supply', 'enemy', 2900, 2200);
const hk2 = spawnUnit('hacker', 'player', capFoe.cx, capFoe.cy + 120);
__assert(!!capFoe && !!hk2, 'hacker capture target spawned');
setHackerMode(hk2.id, 'capture');
__assert(G.hackerCapturePick === hk2.id, 'capture pick mode');
hackerCaptureAt(capFoe.cx, capFoe.cy);
__assert(hk2.hackMode === 'capture' && hk2.captureTargetId === capFoe.id, 'capture order issued');
for (let i = 0; i < 260; i++) { __step(50); if (capFoe.side === 'player') break; }
__assert(capFoe.side === 'player', 'hacker captured enemy building');
renderFrame();

const airEnq = enqueueUnit('heli', 'player');
__assert(airEnq.ok, 'heli enqueued at armory: ' + (airEnq.reason || ''));
for (let i = 0; i < 700; i++) { __step(50); if (unitsOf('player').some(u => u.type === 'heli')) break; }
__assert(unitsOf('player').some(u => u.type === 'heli'), 'heli produced by armory');
spawnUnit('plane', 'player', PLAYER_BASE.x + 180, PLAYER_BASE.y - 140);
renderFrame();

const silo = spawnBuilding('nuke', 'player', 2520, 480);
__assert(!!silo && silo.def.nuke, 'nuclear silo spawned');
beginNuke(silo.id);
__assert(G.nukeMode === silo.id, 'nuke targeting mode');
const nukeTarget = spawnBuilding('power', 'enemy', 2660, 860);
const nukeHp0 = nukeTarget.hp;
launchNuke(nukeTarget.cx, nukeTarget.cy);
__assert(silo.nukeCd > 0 && G.nukeStrikes.length === 1, 'nuke launched and silo recharging');
for (let i = 0; i < 80; i++) { __step(50); if (!G.nukeStrikes.length) break; }
__assert(!G.nukeStrikes.length, 'nuke strike resolved');
__assert(nukeTarget.dead || nukeTarget.hp < nukeHp0 - 100, 'nuke damaged target');
__assert(G.nukeClouds.length > 0, 'nuke mushroom cloud spawned');
renderFrame();
for (let i = 0; i < 60; i++) __step(50);
__assert(G.fog.some(v => v === 1) && G.fogSeen.some(v => v === 1), 'fog of war updated');
__log('newtech');
renderFrame();

// minimap pointer jump
const miniEl = document.getElementById('minimap');
const miniDown = (miniEl._listeners.pointerdown || [])[0];
const miniUp = (miniEl._listeners.pointerup || [])[0];
if (miniDown) {
  const ev = { preventDefault() {}, clientX: 100, clientY: 80, pointerId: 1 };
  miniDown(ev);
  if (miniUp) miniUp(ev);
  __assert(G.cam.x >= 0 && G.cam.y >= 0, 'minimap jump keeps camera in bounds');
}

// cancel queue + hud/map render
cancelQueued('rifle');
updateHUD(true);
drawMinimap();
renderFrame();
__log('ui');

// combat pipeline: rifles damage an enemy structure
const foe = spawnBuilding('power', 'enemy', 300, 1900);
__assert(!!foe, 'test enemy building spawned');
const army = unitsOf('player').filter(u => !u.def.harvester);
__assert(army.length >= 1, 'combat units available');
setSelection(army.map(u => u.id));
issueAttack(army, foe);
const foeHp0 = foe.hp;
for (let i = 0; i < 700; i++) { __step(50); if (foe.dead) break; }
__assert(foe.dead || foe.hp < foeHp0 - 20, 'units damaged enemy building via combat');

// resource depletion: a small pile is consumed and removed
const tp = spawnPile(760, 2320, 40);
__assert(G.piles.includes(tp), 'test pile spawned');
const hh = unitsOf('player').find(u => u.def.harvester);
__assert(!!hh, 'harvester available for depletion test');
hh.carry = 0; hh.gatherT = 0;
hh.order = { kind: 'gather', pileId: tp.id };
setUnitPath(hh, tp.x, tp.y, 14);
for (let i = 0; i < 600; i++) { __step(50); if (tp.dead) break; }
__assert(tp.dead && !G.piles.includes(tp), 'depleted pile removed from world');
__log('combat');

${readFileSync(join(here, 'operations.js'), 'utf8')}
console.log('SMOKE OK');
`;

const full = code + '\n;\n' + testCode;

const runner = new Function(
  'window', 'document', 'performance', 'requestAnimationFrame',
  'setTimeout', 'setInterval', 'clearTimeout', 'clearInterval', 'navigator',
  full
);

const rafCb = [];
runner(
  windowStub, documentStub, { now: () => 0 },
  (cb) => { rafCb.push(cb); return rafCb.length; },
  (fn) => { fn(); return 1; },          // synchronous timers
  () => 1, () => {}, () => {},
  { userAgent: 'smoke' }
);
