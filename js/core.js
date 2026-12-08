'use strict';
/* ═══════════════════════════════════════════════════════════════════
   ПЕСЧАНАЯ БУРЯ — тактическая RTS в одном окне браузера
   Ядро: константы, утилиты, баланс, синтез звука, иконки.
   ═══════════════════════════════════════════════════════════════════ */

const TILE = 64;
const COLS = 50;
const ROWS = 40;
const WORLD_W = COLS * TILE;   // 3200
const WORLD_H = ROWS * TILE;   // 2560
const MAX_UNITS = 70;
const START_CREDITS = 6200;
const PLAYER_BASE = { x: 640, y: 1900 };
const ENEMY_BASE = { x: 2540, y: 760 };

const G = {
  ready: false, running: false, paused: false, over: false, winner: null,
  time: 0, difficulty: 'normal', endTimer: 0,
  credits: { player: START_CREDITS, enemy: 9000 },
  entities: [], projectiles: [], particles: [], smolders: [], floats: [],
  blocks: new Uint8Array(COLS * ROWS),
  fog: new Uint8Array(COLS * ROWS), fogSeen: new Uint8Array(COLS * ROWS),
  selection: [], placing: null, rallyMode: false, buildTab: 'struct',
  hackerMenu: 0, hackerCapturePick: 0, nukeMode: 0, nukeStrikes: [], nukeClouds: [],
  cam: { x: 0, y: 0, zoom: 0.9 },
  view: { w: 1280, h: 720, dpr: 1 },
  mouse: { x: 0, y: 0, wx: 0, wy: 0, inside: false },
  drag: null, pinch: null, hoverId: null,
  stats: { kills: 0, losses: 0, gathered: 0 },
  sides: {
    player: { power: 0, supply: 0, demand: 0, lowPower: true, cap: MAX_UNITS },
    enemy:  { power: 0, supply: 0, demand: 0, lowPower: true, cap: MAX_UNITS }
  },
  ai: null, terrain: null, decals: null, thumb: null, piles: [],
  uid: 1, messages: [], shake: 0, sound: true, timeScale: 1,
  alert: 0, flags: {}, lastUi: 0,
  quality: 1, frameAvg: 16.7, qualityT: 0, dprCap: 2, lowEnd: false
};

/* ── утилиты ─────────────────────────────────────────────── */
const clamp = (v, a, b) => v < a ? a : v > b ? b : v;
const lerp = (a, b, t) => a + (b - a) * t;
const dist2 = (ax, ay, bx, by) => { const dx = ax - bx, dy = ay - by; return dx * dx + dy * dy; };
const dist = (ax, ay, bx, by) => Math.sqrt(dist2(ax, ay, bx, by));
const rand = (a = 0, b = 1) => a + Math.random() * (b - a);
const randInt = (a, b) => Math.floor(rand(a, b + 1));
const pick = arr => arr[(Math.random() * arr.length) | 0];
const TAU = Math.PI * 2;

function angDiff(a, b) { let d = (b - a) % TAU; if (d > Math.PI) d -= TAU; if (d < -Math.PI) d += TAU; return d; }
function angleLerp(a, b, t) { return a + angDiff(a, b) * clamp(t, 0, 1); }
function normAngle(a) { a %= TAU; return a < 0 ? a + TAU : a; }

function mulberry32(seed) {
  return function () {
    seed |= 0; seed = seed + 0x6D2B79F5 | 0;
    let t = Math.imul(seed ^ seed >>> 15, 1 | seed);
    t = t + Math.imul(t ^ t >>> 7, 61 | t) ^ t;
    return ((t ^ t >>> 14) >>> 0) / 4294967296;
  };
}

function fmtTime(t) {
  t = Math.max(0, Math.floor(t));
  const m = Math.floor(t / 60), s = t % 60;
  return String(m).padStart(2, '0') + ':' + String(s).padStart(2, '0');
}
function fmtNum(n) { return Math.round(n).toLocaleString('ru-RU').replace(/,/g, ' '); }

function pointInRect(x, y, rx, ry, rw, rh) { return x >= rx && y >= ry && x <= rx + rw && y <= ry + rh; }

/* ── стороны и палитры ───────────────────────────────────── */
const PAL = {
  player: {
    body: '#6d8ba3', body2: '#9db9cd', dark: '#324656', darker: '#22303c',
    trim: '#a8c9e6', accent: '#ffd97a', metal: '#8b949c', dot: '#7fc4ff',
    glow: 'rgba(127,196,255,', flame: '#9fd6ff'
  },
  enemy: {
    body: '#9b7c4f', body2: '#c6a778', dark: '#59422b', darker: '#3c2c1c',
    trim: '#e6bd83', accent: '#ff7a55', metal: '#9a8f7a', dot: '#ff6a4d',
    glow: 'rgba(255,106,77,', flame: '#ffb066'
  },
  neutral: {
    body: '#b09a63', body2: '#d3c08c', dark: '#6d5c36', darker: '#4a3d22',
    trim: '#ffe0a0', accent: '#ffd166', metal: '#a89a78', dot: '#ffd166',
    glow: 'rgba(255,209,102,', flame: '#ffd166'
  }
};

/* ── боевой баланс ───────────────────────────────────────── */
const UNIT_DEFS = {
  rifle: {
    name: 'Стрелок', cat: 'inf', cost: 200, time: 5, hp: 130, speed: 60, radius: 9,
    range: 176, dmg: 12, rof: 0.42, proj: 'bullet', armor: 'inf', sight: 300,
    icon: 'rifle', desc: 'Автоматчик · эффективен против пехоты'
  },
  mg: {
    name: 'Пулемётчик', cat: 'inf', cost: 320, time: 6.5, hp: 145, speed: 56, radius: 9,
    range: 215, dmg: 7, rof: 0.13, proj: 'bullet', armor: 'inf', sight: 330,
    icon: 'mg', desc: 'Пулемёт · плотный огонь по пехоте'
  },
  rpg: {
    name: 'Гранатомётчик', cat: 'inf', cost: 350, time: 7.5, hp: 120, speed: 53, radius: 9,
    range: 245, dmg: 52, rof: 2.4, proj: 'rocket', armor: 'inf', sight: 330, splash: 38,
    icon: 'rpg', desc: 'РПГ · пробивает технику и строения'
  },
  sniper: {
    name: 'Снайпер', cat: 'inf', cost: 520, time: 9, hp: 105, speed: 49, radius: 9,
    range: 430, dmg: 95, rof: 3.4, proj: 'bullet', armor: 'inf', sight: 480,
    req: 'armory', icon: 'sniper', desc: 'Дальний точный выстрел · нужен арсенал'
  },
  tank: {
    name: 'Танк «Ястреб»', cat: 'veh', cost: 800, time: 11, hp: 580, speed: 64, radius: 20,
    range: 285, dmg: 62, rof: 1.7, proj: 'shell', armor: 'veh', sight: 380, splash: 30,
    icon: 'tank', desc: 'ОБТ · тяжёлая броня и мощная пушка', turret: true, barrel: 30
  },
  scout: {
    name: 'Разведчик', cat: 'veh', cost: 520, time: 6.5, hp: 220, speed: 108, radius: 13,
    range: 210, dmg: 8, rof: 0.2, proj: 'bullet', armor: 'veh', sight: 470,
    icon: 'scout', desc: 'Быстрый багги · разведка и рейды'
  },
  rocket_tank: {
    name: 'Ракетный танк', cat: 'veh', cost: 1100, time: 14, hp: 520, speed: 54, radius: 20,
    range: 365, dmg: 85, rof: 3.1, proj: 'rocket', armor: 'veh', sight: 400, splash: 40,
    req: 'armory', icon: 'rocket_tank', turret: true, barrel: 26,
    desc: 'Ракетный залп · пробивает броню · нужен арсенал'
  },
  heavy_tank: {
    name: 'Тяжёлый танк', cat: 'veh', cost: 1500, time: 17, hp: 1050, speed: 43, radius: 23,
    range: 300, dmg: 95, rof: 2.2, proj: 'shell', armor: 'veh', sight: 390, splash: 38,
    req: 'armory', icon: 'heavy_tank', turret: true, barrel: 32,
    desc: 'Толстая броня и тяжёлое орудие · нужен арсенал'
  },
  artillery: {
    name: 'САУ «Молот»', cat: 'veh', cost: 1300, time: 17, hp: 400, speed: 46, radius: 19,
    range: 540, dmg: 115, rof: 5.6, proj: 'shell', armor: 'veh', sight: 440, splash: 76,
    req: 'armory', icon: 'artillery', turret: true, barrel: 40,
    desc: 'Дальний залп по площади · нужен арсенал'
  },
  harvester: {
    name: 'Харвестер', cat: 'veh', cost: 600, time: 9, hp: 340, speed: 56, radius: 19,
    armor: 'veh', capacity: 300, gatherTime: 2.1, icon: 'harvester',
    desc: 'Сборщик ресурсов · 300 за рейс', harvester: true
  },
  hacker: {
    name: 'Хакер', cat: 'inf', cost: 450, time: 7, hp: 95, speed: 66, radius: 9,
    armor: 'inf', sight: 360, icon: 'hacker',
    desc: 'Двойной клик — меню: красть деньги или захватить здание'
  },
  heli: {
    name: 'Вертолёт «Оса»', cat: 'air', cost: 1200, time: 14, hp: 380, speed: 126, radius: 17,
    range: 300, dmg: 45, rof: 1.5, proj: 'rocket', armor: 'veh', sight: 490, splash: 22,
    flying: true, alt: 54, turret: true, barrel: 16, req: 'armory', icon: 'heli',
    desc: 'Боевой вертолёт · ракеты по технике · нужен арсенал'
  },
  plane: {
    name: 'Штурмовик «Клинок»', cat: 'air', cost: 1700, time: 18, hp: 300, speed: 205, radius: 19,
    range: 360, dmg: 110, rof: 2.8, proj: 'shell', armor: 'veh', sight: 540, splash: 56,
    flying: true, alt: 86, barrel: 22, req: 'armory', icon: 'plane',
    desc: 'Реактивный штурмовик · мощный удар по площади · нужен арсенал'
  }
};

const BUILD_DEFS = {
  command: {
    name: 'Командный центр', cost: 0, time: 0, hp: 2600, size: 4, power: -2,
    icon: 'command', cat: 'struct', dropoff: true,
    desc: 'Сердце базы. Принимает ресурсы.'
  },
  power: {
    name: 'Электростанция', cost: 400, time: 7, hp: 900, size: 3, power: 10,
    icon: 'power', cat: 'struct',
    desc: 'Даёт +10 энергии для производства'
  },
  barracks: {
    name: 'Казармы', cost: 700, time: 8, hp: 1150, size: 3, power: -2,
    icon: 'barracks', cat: 'struct', produces: 'inf',
    desc: 'Готовит стрелков, пулемётчиков, гранатомётчиков и снайперов'
  },
  factory: {
    name: 'Военный завод', cost: 1200, time: 11, hp: 1500, size: 4, power: -3,
    icon: 'factory', cat: 'struct', produces: 'veh',
    desc: 'Выпускает танки, разведчиков, САУ и харвестеры'
  },
  supply: {
    name: 'Центр снабжения', cost: 900, time: 9, hp: 1250, size: 3, power: -2,
    icon: 'supply', cat: 'struct', dropoff: true,
    desc: 'Принимает ресурсы от харвестеров'
  },
  turret: {
    name: 'Турель', cost: 550, time: 8, hp: 780, size: 2, power: -2,
    icon: 'turret', cat: 'struct', weapon: { range: 310, dmg: 38, rof: 2.0, proj: 'shell', splash: 24 },
    desc: 'Автоматическое орудие против танков и пехоты'
  },
  gun_tower: {
    name: 'Пулемётная вышка', cost: 450, time: 6, hp: 700, size: 2, power: -1,
    icon: 'gun_tower', cat: 'struct', weapon: { range: 295, dmg: 7, rof: 0.14, proj: 'bullet' },
    desc: 'Дёшево · косит пехоту'
  },
  rocket_tower: {
    name: 'Ракетная башня', cost: 850, time: 10, hp: 880, size: 2, power: -3,
    icon: 'rocket_tower', cat: 'struct', weapon: { range: 395, dmg: 78, rof: 3.0, proj: 'rocket', splash: 34 },
    desc: 'Дальняя оборона · против техники'
  },
  armory: {
    name: 'Арсенал', cost: 1000, time: 10, hp: 1300, size: 3, power: -3,
    icon: 'armory', cat: 'struct', produces: 'air',
    desc: 'Открывает продвинутую технику, вертолёты и самолёты'
  },
  nuke: {
    name: 'Ядерная шахта', cost: 2000, time: 22, hp: 1600, size: 3, power: -6,
    icon: 'nuke', cat: 'struct', nuke: true,
    desc: 'Готовит ядерный удар по выбранной точке · перезарядка 90 с'
  },
  repair: {
    name: 'Ремонтный цех', cost: 800, time: 9, hp: 1150, size: 3, power: -2,
    icon: 'repair', cat: 'struct', repair: true,
    desc: 'Ремонтирует технику в радиусе действия'
  }
};

const ARMOR_MOD = {
  bullet:  { inf: 1.0, veh: 0.30, building: 0.16 },
  rocket:  { inf: 0.42, veh: 1.30, building: 1.05 },
  shell:   { inf: 0.55, veh: 1.00, building: 0.95 },
  turret:  { inf: 0.62, veh: 0.95, building: 0.80 }
};

const DIFF = {
  easy:   { name: 'ЛЕГКО',  income: 4,  waveGap: 165, waveSize: 4,  buildThink: 3.2, startCredits: 6500,  cap: 26 },
  normal: { name: 'НОРМА',  income: 8,  waveGap: 125, waveSize: 6,  buildThink: 2.6, startCredits: 9000,  cap: 40 },
  hard:   { name: 'СЛОЖНО', income: 15, waveGap: 92,  waveSize: 9,  buildThink: 2.0, startCredits: 12000, cap: 55 }
};

/* ── иконки (inline SVG) ─────────────────────────────────── */
const ICON = {
  bolt: `<svg viewBox="0 0 24 24" fill="currentColor"><path d="M13.2 1.8 4.6 13.4h5.2L9 22.2l9.8-13.1h-5.6l1.2-7.3z"/></svg>`,
  command: `<svg viewBox="0 0 24 24" fill="currentColor"><path d="M12 2 3 7v13h18V7l-9-5zm0 3.1L18 8.4V18h-4v-4h-4v4H6V8.4l6-3.3z"/><path d="M12 3.6V1.9M10 1.9h4" stroke="currentColor" stroke-width="1.4"/><circle cx="12" cy="9" r="1.4"/></svg>`,
  power: `<svg viewBox="0 0 24 24" fill="currentColor"><path d="M13 1.5 5 14h5l-1 8.5L18 10h-5l1-8.5z"/><path d="M3 21h18" stroke="currentColor" stroke-width="1.6" stroke-linecap="round"/></svg>`,
  barracks: `<svg viewBox="0 0 24 24" fill="currentColor"><path d="M2 21V11l5-3 5 3v10H2zM13 21V8l4-2.4L21 8v13h-8z"/><path d="M5 14h4v4H5zM15.5 11H18v2.5h-2.5z" fill="#10130c" opacity=".55"/><path d="M12.5 2v7M12.5 2h5l-1.4 1.6L17.5 5h-5" stroke="currentColor" stroke-width="1.3"/></svg>`,
  factory: `<svg viewBox="0 0 24 24" fill="currentColor"><path d="M2 21V9.5l5.4 3.1V9.5l5.3 3.1V7l8.3 4.2V21H2z"/><rect x="17" y="2" width="2.8" height="9" rx=".6"/><path d="M6 15h3v6H6zM11 15h3v6h-3zM16 15h3v6h-3z" fill="#10130c" opacity=".5"/></svg>`,
  supply: `<svg viewBox="0 0 24 24" fill="currentColor"><path d="M3 8h18v13H3z"/><path d="M3 11h18M8.5 8v13M15.5 8v13" stroke="#10130c" stroke-width="1.5" opacity=".6"/><path d="M5.5 5.5 8 2h8l2.5 3.5" stroke="currentColor" stroke-width="1.8" fill="none"/><path d="M9 14h6v4H9z" fill="#10130c" opacity=".5"/></svg>`,
  turret: `<svg viewBox="0 0 24 24" fill="currentColor"><circle cx="12" cy="14" r="7.3"/><path d="M11 11h2.4v3.6H11z"/><rect x="11.2" y="1.6" width="1.9" height="11" rx=".6"/><circle cx="12.2" cy="12.3" r="3.4" fill="#10130c" opacity=".55"/><path d="M6 3.6h3M15 3.6h3" stroke="currentColor" stroke-width="1.2"/></svg>`,
  rifle: `<svg viewBox="0 0 24 24" fill="currentColor"><circle cx="12" cy="5.4" r="3.1"/><path d="M8.8 9h6.4l1.4 7H7.4z"/><path d="M9.3 16h1.9v6H9.3zM12.8 16H15v6h-2.2z"/><path d="M14.5 10.5 21 9.4M14.8 11.6l5.6 1.3M13.2 12.4h7.3" stroke="currentColor" stroke-width="1.5"/><path d="M7.2 6.9h2v2.6h-2z" opacity=".5"/></svg>`,
  rpg: `<svg viewBox="0 0 24 24" fill="currentColor"><circle cx="10" cy="6" r="2.9"/><path d="M7 10h6l1.5 6.6H5.6z"/><path d="M7.6 16.6h2v5.6h-2zM11 16.6h2v5.6h-2z"/><path d="M3 13.6 22 8.5" stroke="currentColor" stroke-width="2.4" stroke-linecap="round"/><path d="M21 7.8 23.5 8l-2 2.4z"/><path d="M8 9.5 3.5 15" stroke="currentColor" stroke-width="1.4"/></svg>`,
  tank: `<svg viewBox="0 0 24 24" fill="currentColor"><rect x="2.5" y="6" width="4.2" height="12" rx="1.4"/><rect x="17.3" y="6" width="4.2" height="12" rx="1.4"/><path d="M4 9h16v8H4z"/><circle cx="12" cy="12" r="3.6" fill="#10130c" opacity=".5"/><rect x="11.1" y="3.2" width="1.8" height="10" rx=".5"/><path d="M13 4.4h8.4" stroke="currentColor" stroke-width="1.7" stroke-linecap="round"/><path d="M6 9h1.4v7H6zM16.6 9H18v7h-1.4z" opacity=".45"/></svg>`,
  harvester: `<svg viewBox="0 0 24 24" fill="currentColor"><path d="M2 7h14v10H2z"/><path d="M16 10h4.6l2 3v4H16z"/><path d="M3.5 5.6h8l1.8 2.2H3.5z"/><circle cx="6.3" cy="18" r="2"/><circle cx="17.6" cy="18" r="2"/><path d="M4.5 9.5h9v5h-9z" fill="#10130c" opacity=".45"/></svg>`,
  mg: `<svg viewBox="0 0 24 24" fill="currentColor"><circle cx="8.4" cy="5.2" r="2.8"/><path d="M5.6 9h5.6l1.2 6.2H4.8z"/><path d="M5.8 15.2H7.6V22H5.8zM9.5 15.2h1.8V22H9.5z"/><path d="M2 14.5 21.5 11" stroke="currentColor" stroke-width="1.9" stroke-linecap="round"/><path d="M12.6 9.6 19 8.8M14.8 7.8l.8 3.2M3.6 20.5 6 16M8.6 20.5 7 16" stroke="currentColor" stroke-width="1.4"/><rect x="17.8" y="12.4" width="3.4" height="3" rx=".5"/></svg>`,
  sniper: `<svg viewBox="0 0 24 24" fill="currentColor"><circle cx="8.6" cy="5.4" r="2.8"/><path d="M5.8 9.4h5.4l1 5.8H4.9z"/><path d="M6 15.2h1.7V22H6zM9.4 15.2h1.7V22H9.4z"/><path d="M3 12.2 22.5 9.2" stroke="currentColor" stroke-width="1.6"/><path d="M16 8.6l4 .6" stroke="currentColor" stroke-width="1.4"/><circle cx="14.2" cy="10.2" r="1.7" fill="#10130c" opacity=".55"/><path d="M19.8 9.4 23 8.2" stroke="currentColor" stroke-width="1.3"/></svg>`,
  scout: `<svg viewBox="0 0 24 24" fill="currentColor"><path d="M2.5 14.5h19v4.2h-19z"/><path d="M5 14.5 7.2 9h7.6l3.2 5.5"/><circle cx="6.8" cy="19.8" r="2.4"/><circle cx="17.2" cy="19.8" r="2.4"/><path d="M12.2 9V5.5h4.6" stroke="currentColor" stroke-width="1.5" fill="none"/><path d="M8 12h6M3 17.3h18" stroke="currentColor" stroke-width="1.2" opacity=".5"/></svg>`,
  rocket_tank: `<svg viewBox="0 0 24 24" fill="currentColor"><rect x="2.4" y="8" width="4.2" height="10" rx="1.4"/><rect x="17.4" y="8" width="4.2" height="10" rx="1.4"/><path d="M4 11h16v6H4z"/><rect x="8" y="3.6" width="9" height="5.6" rx="1.2"/><path d="M9.5 5.2h2M12.5 5.2h2M15.5 5.2h2" stroke="#10130c" stroke-width="1.1"/><path d="M17.5 4v4.6" stroke="currentColor" stroke-width="1.2"/><path d="M5 12h2.5M16.5 12H19" stroke="currentColor" stroke-width="1.2" opacity=".4"/></svg>`,
  heavy_tank: `<svg viewBox="0 0 24 24" fill="currentColor"><rect x="1.6" y="5.4" width="4.6" height="13.2" rx="1.6"/><rect x="17.8" y="5.4" width="4.6" height="13.2" rx="1.6"/><path d="M3.5 8.5h17v7h-17z"/><path d="M6 9h2v7H6zM16 9h2v7h-2z" opacity=".4"/><path d="M8.5 4h7l2 4.5h-11z"/><rect x="10.6" y=".8" width="1.8" height="7" rx=".5"/><path d="M12.4 2h9.4" stroke="currentColor" stroke-width="1.9" stroke-linecap="round"/><path d="M18.6 2.2h2.6v2.2h-2.6z"/></svg>`,
  artillery: `<svg viewBox="0 0 24 24" fill="currentColor"><rect x="2.2" y="9" width="4" height="10" rx="1.4"/><rect x="15.8" y="9" width="4" height="10" rx="1.4"/><path d="M4 12h15.5v6H4z"/><path d="M11 14h5.5l3-3.4-2-1.8H11z"/><path d="M16 10.6 23 4.4" stroke="currentColor" stroke-width="1.7" stroke-linecap="round"/><path d="M21.4 2.8l2.2 2.1" stroke="currentColor" stroke-width="1.5"/><path d="M6 12h2M8 15h2" opacity=".35"/></svg>`,
  gun_tower: `<svg viewBox="0 0 24 24" fill="currentColor"><path d="M7 22h10l-1.6-8.5H8.6z"/><circle cx="12" cy="10" r="4.2"/><path d="M11.2 10h1.6v3h-1.6z"/><rect x="11.1" y="1.6" width="1.8" height="9" rx=".6"/><path d="M4 6.5h5M15 6.5h5" stroke="currentColor" stroke-width="1.3"/><path d="M4.5 19.5h15" stroke="currentColor" stroke-width="1.2" opacity=".5"/><circle cx="12.2" cy="10.2" r="2.2" fill="#10130c" opacity=".55"/></svg>`,
  rocket_tower: `<svg viewBox="0 0 24 24" fill="currentColor"><path d="M7 22h10l-1.6-8.5H8.6z"/><rect x="7.4" y="3.2" width="9.2" height="6.4" rx="1.2"/><path d="M8.8 4.9h2M11.7 4.9h2M14.6 4.9h1.4" stroke="#10130c" stroke-width="1.2"/><path d="M8 3.2V1M12 3.2V1M16 3.2V1" stroke="currentColor" stroke-width="1.4"/><path d="M8.6 9.6 12 11l3.4-1.4" stroke="currentColor" stroke-width="1.4" fill="none"/><path d="M4.5 19.5h15" stroke="currentColor" stroke-width="1.2" opacity=".5"/></svg>`,
  armory: `<svg viewBox="0 0 24 24" fill="currentColor"><path d="M12 1.8 20.5 5v6.2c0 5.2-3.5 9-8.5 11.2C7 20.2 3.5 16.4 3.5 11.2V5z"/><path d="M12 5.2l1.4 2.9 3.2.5-2.3 2.2.5 3.2-2.8-1.5-2.8 1.5.5-3.2-2.3-2.2 3.2-.5z" fill="#10130c" opacity=".6"/><path d="M5 19.7h14" stroke="currentColor" stroke-width="1.2" opacity=".5"/></svg>`,
  repair: `<svg viewBox="0 0 24 24" fill="currentColor"><path d="M14.7 3.4a5.2 5.2 0 0 0-6.6 6.6L2.6 15.5a2 2 0 0 0 2.8 2.8l5.5-5.5a5.2 5.2 0 0 0 6.6-6.6l-3.2 3.2-2.4-.6-.6-2.4z"/><circle cx="18.5" cy="18.5" r="3.2"/><path d="M18.5 16.4v4.2M16.4 18.5h4.2" stroke="#10130c" stroke-width="1.1"/></svg>`,
  hacker: `<svg viewBox="0 0 24 24" fill="currentColor"><circle cx="9" cy="5" r="2.8"/><path d="M6.2 9h5.6l1.2 6.2H5.2z"/><path d="M7.4 15.4h1.7V22H7.4zM10.6 15.4h1.7V22h-1.7z"/><rect x="12" y="9" width="10" height="7" rx="1"/><path d="M13.2 10.2h7.6v4.6h-7.6z" fill="#10130c" opacity=".55"/><path d="M12 17.4h10" stroke="currentColor" stroke-width="1.6"/><path d="M15 6.4h7" stroke="currentColor" stroke-width="1.4"/></svg>`,
  heli: `<svg viewBox="0 0 24 24" fill="currentColor"><path d="M2 8.5h20" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/><path d="M12 8.5V6M8 6h8" stroke="currentColor" stroke-width="1.4"/><path d="M5 12h12.5l3 3.2v3H8.2L5 15.5z"/><path d="M7 10.5h5.5l1.6 2.1H6z"/><path d="M2.5 14.2h2.8M15.2 10.4l1.5-2.2" stroke="currentColor" stroke-width="1.5"/><circle cx="19.2" cy="16" r="2"/><path d="M6 18.4v2M14 18.4v2M6 20.4h8" stroke="currentColor" stroke-width="1.4"/><path d="M18.2 3.4h1.6l-2 3.4" stroke="currentColor" stroke-width="1.2"/></svg>`,
  plane: `<svg viewBox="0 0 24 24" fill="currentColor"><path d="M12 1.6 14.2 8l7.8 3.2v2.2l-7.6-1.2-1.2 5 3 2.2v1.4L12 19l-4.2 1.8v-1.4l3-2.2-1.2-5-7.6 1.2v-2.2L9.8 8z"/><path d="M12 5.4v6.2" stroke="#10130c" stroke-width="1.1" opacity=".5"/><path d="M4.5 11.2 3 10.4M19.5 11.2 21 10.4" stroke="currentColor" stroke-width="1.2"/></svg>`,
  nuke: `<svg viewBox="0 0 24 24" fill="currentColor"><path d="M12 1.8 21 6v6.2c0 5-3.7 8.7-9 10-5.3-1.3-9-5-9-10V6z"/><circle cx="12" cy="10" r="2.2" fill="#10130c" opacity=".6"/><path d="M12 3.6v3.2M12 13.6v2.6M8.4 6.4l2 2M15.6 6.4l-2 2M8.4 13.6l2-2M15.6 13.6l-2-2" stroke="#10130c" stroke-width="1.2" opacity=".6"/><path d="M5 19.7h14" stroke="currentColor" stroke-width="1.2" opacity=".5"/></svg>`,
  sell: `<svg viewBox="0 0 24 24" fill="currentColor"><path d="M12 2a10 10 0 1 0 0 20 10 10 0 0 0 0-20zm.8 15.6v1.3h-1.5v-1.3c-1.7-.2-2.9-1.1-3.2-2.8l1.9-.5c.2 1 .9 1.6 2 1.6 1 0 1.7-.5 1.7-1.3 0-.8-.6-1.1-1.9-1.5-2-.5-3.4-1.2-3.4-3.1 0-1.7 1.2-2.7 2.9-3V6h1.5v1.2c1.6.2 2.6 1.1 2.9 2.5l-1.9.5c-.2-.8-.8-1.3-1.8-1.3s-1.6.4-1.6 1.1c0 .7.6 1 1.9 1.4 1.9.5 3.4 1.2 3.4 3.2 0 1.8-1.2 2.8-3 3z"/></svg>`,
  flag: `<svg viewBox="0 0 24 24" fill="currentColor"><path d="M5 22V2h2v20z"/><path d="M7 3h12l-2.6 4L19 11H7z"/></svg>`,
  stop: `<svg viewBox="0 0 24 24" fill="currentColor"><rect x="5" y="5" width="14" height="14" rx="2"/></svg>`,
  sound: `<svg viewBox="0 0 24 24" fill="currentColor"><path d="M3 9h4l5-4v14l-5-4H3z"/><path d="M15 8.5a5 5 0 0 1 0 7M17.8 6a9 9 0 0 1 0 12" stroke="currentColor" stroke-width="1.8" fill="none" stroke-linecap="round"/></svg>`
};

function iconSvg(name) { return ICON[name] || ICON.stop; }

/* ── звук (WebAudio, полный синтез) ─────────────────────── */
const Sound = {
  ctx: null, master: null, noiseBuf: null, windGain: null, muted: false,
  last: {}, startWind: false, ambStarted: false, ambTimer: null, gustTimer: null,
  init() {
    if (this.ctx) return;
    const AC = window.AudioContext || window.webkitAudioContext;
    if (!AC) return;
    try { this.ctx = new AC(); } catch (e) { return; }
    this.master = this.ctx.createGain();
    this.master.gain.value = this.muted ? 0 : 0.55;
    this.master.connect(this.ctx.destination);
    const len = this.ctx.sampleRate * 1.2;
    const buf = this.ctx.createBuffer(1, len, this.ctx.sampleRate);
    const d = buf.getChannelData(0);
    for (let i = 0; i < len; i++) d[i] = Math.random() * 2 - 1;
    this.noiseBuf = buf;
    this.wind();
    this.ambience();
  },
  resume() { if (this.ctx && this.ctx.state === 'suspended') this.ctx.resume(); },
  setMuted(m) {
    this.muted = m;
    if (this.master) this.master.gain.setTargetAtTime(m ? 0 : 0.55, this.ctx.currentTime, 0.05);
  },
  ok(name, gap = 0.045) {
    if (!this.ctx || this.muted) return false;
    const now = performance.now() / 1000;
    if (this.last[name] && now - this.last[name] < gap) return false;
    this.last[name] = now;
    return true;
  },
  panner(pan = 0) {
    if (!this.ctx.createStereoPanner) return this.master;
    const p = this.ctx.createStereoPanner();
    p.pan.value = clamp(pan, -0.8, 0.8);
    p.connect(this.master);
    return p;
  },
  noise(dur, { type = 'lowpass', freq = 800, q = 0.7, vol = 0.2, pan = 0, slideTo = null, delay = 0 } = {}) {
    if (!this.ctx) return;
    vol *= this.g || 1;
    const t = this.ctx.currentTime + delay;
    const src = this.ctx.createBufferSource();
    src.buffer = this.noiseBuf;
    src.loop = true;
    src.playbackRate.value = rand(0.85, 1.15);
    const f = this.ctx.createBiquadFilter();
    f.type = type; f.frequency.setValueAtTime(freq, t); f.Q.value = q;
    if (slideTo) f.frequency.exponentialRampToValueAtTime(Math.max(40, slideTo), t + dur);
    const g = this.ctx.createGain();
    g.gain.setValueAtTime(0.0001, t);
    g.gain.exponentialRampToValueAtTime(Math.max(0.0002, vol), t + Math.min(0.02, dur * 0.25));
    g.gain.exponentialRampToValueAtTime(0.0001, t + dur);
    src.connect(f); f.connect(g); g.connect(this.panner(pan));
    src.start(t, rand(0, 0.5)); src.stop(t + dur + 0.02);
  },
  tone(freq, dur, { type = 'sine', vol = 0.16, pan = 0, slideTo = null, delay = 0, attack = 0.008 } = {}) {
    if (!this.ctx) return;
    vol *= this.g || 1;
    const t = this.ctx.currentTime + delay;
    const o = this.ctx.createOscillator();
    o.type = type; o.frequency.setValueAtTime(freq, t);
    if (slideTo) o.frequency.exponentialRampToValueAtTime(Math.max(20, slideTo), t + dur);
    const g = this.ctx.createGain();
    g.gain.setValueAtTime(0.0001, t);
    g.gain.exponentialRampToValueAtTime(Math.max(0.0002, vol), t + attack);
    g.gain.exponentialRampToValueAtTime(0.0001, t + dur);
    o.connect(g); g.connect(this.panner(pan));
    o.start(t); o.stop(t + dur + 0.03);
  },
  wind() {
    if (!this.ctx || this.startWind) return;
    this.startWind = true;
    const src = this.ctx.createBufferSource();
    src.buffer = this.noiseBuf; src.loop = true;
    const f = this.ctx.createBiquadFilter(); f.type = 'lowpass'; f.frequency.value = 320; f.Q.value = 0.6;
    const g = this.ctx.createGain(); g.gain.value = 0.035;
    const lfo = this.ctx.createOscillator(); lfo.frequency.value = 0.08;
    const lg = this.ctx.createGain(); lg.gain.value = 0.018;
    lfo.connect(lg); lg.connect(g.gain);
    src.connect(f); f.connect(g); g.connect(this.master);
    src.start(); lfo.start();
    this.windGain = g;
  },
  ambience() {
    if (!this.ctx || this.ambStarted) return;
    this.ambStarted = true;
    // низкий гул далёкой войны
    const src = this.ctx.createBufferSource();
    src.buffer = this.noiseBuf; src.loop = true;
    const f = this.ctx.createBiquadFilter(); f.type = 'lowpass'; f.frequency.value = 110; f.Q.value = 0.8;
    const g = this.ctx.createGain(); g.gain.value = 0.02;
    const lfo = this.ctx.createOscillator(); lfo.frequency.value = 0.05;
    const lg = this.ctx.createGain(); lg.gain.value = 0.008;
    lfo.connect(lg); lg.connect(g.gain);
    src.connect(f); f.connect(g); g.connect(this.master);
    src.start(); lfo.start();
    // редкие далёкие разрывы, чтобы мир не был стерильным
    const tick = () => {
      if (!this.ctx) return;
      this.ambTimer = setTimeout(tick, rand(5200, 14000));
      if (this.muted) return;
      const pan = rand(-0.75, 0.75);
      this.g = 1;
      this.noise(rand(0.9, 1.7), { type: 'lowpass', freq: rand(150, 250), slideTo: 55, vol: rand(0.045, 0.11), pan, delay: rand(0, 0.35) });
      this.tone(rand(36, 54), rand(0.8, 1.4), { type: 'sine', vol: rand(0.035, 0.08), pan, slideTo: 22 });
    };
    this.ambTimer = setTimeout(tick, rand(4200, 9000));
  },
  fx(name, pan = 0, gain = 1) {
    this.g = clamp(gain, 0.05, 1);
    if (!this.ctx || this.muted) return;
    switch (name) {
      case 'rifle':
        if (!this.ok('rifle', 0.035)) return;
        this.noise(0.075, { type: 'bandpass', freq: rand(1200, 1900), q: 0.8, vol: 0.13, pan });
        this.tone(rand(150, 220), 0.05, { type: 'square', vol: 0.035, pan, slideTo: 80 });
        break;
      case 'cannon':
        if (!this.ok('cannon', 0.06)) return;
        this.noise(0.5, { type: 'lowpass', freq: 900, slideTo: 90, vol: 0.34, pan });
        this.tone(120, 0.42, { type: 'sine', vol: 0.28, pan, slideTo: 42 });
        break;
      case 'rocket':
        if (!this.ok('rocket', 0.1)) return;
        this.noise(0.55, { type: 'bandpass', freq: 500, slideTo: 2600, q: 1.4, vol: 0.18, pan });
        this.noise(0.3, { type: 'highpass', freq: 1400, vol: 0.08, pan });
        break;
      case 'explode':
        if (!this.ok('explode', 0.05)) return;
        this.noise(0.85, { type: 'lowpass', freq: 1100, slideTo: 60, vol: 0.42, pan });
        this.tone(rand(55, 75), 0.65, { type: 'sine', vol: 0.34, pan, slideTo: 26 });
        break;
      case 'bigexplode':
        if (!this.ok('bigexplode', 0.12)) return;
        this.noise(1.4, { type: 'lowpass', freq: 1500, slideTo: 45, vol: 0.55, pan });
        this.tone(58, 1.1, { type: 'sine', vol: 0.45, pan, slideTo: 22 });
        this.tone(90, 0.5, { type: 'triangle', vol: 0.2, pan, slideTo: 30 });
        break;
      case 'build':
        this.tone(620, 0.1, { type: 'triangle', vol: 0.1, pan });
        this.tone(930, 0.16, { type: 'triangle', vol: 0.1, pan, delay: 0.09 });
        break;
      case 'done':
        this.tone(523, 0.1, { type: 'square', vol: 0.055, pan });
        this.tone(784, 0.18, { type: 'square', vol: 0.055, pan, delay: 0.09 });
        break;
      case 'deposit':
        this.tone(1180, 0.07, { type: 'triangle', vol: 0.07, pan });
        this.tone(1560, 0.1, { type: 'triangle', vol: 0.06, pan, delay: 0.06 });
        break;
      case 'ui':
        this.tone(760, 0.04, { type: 'square', vol: 0.03 });
        break;
      case 'deny':
        this.tone(150, 0.16, { type: 'sawtooth', vol: 0.06, slideTo: 90 });
        break;
      case 'alarm':
        this.tone(440, 0.22, { type: 'square', vol: 0.08 });
        this.tone(330, 0.28, { type: 'square', vol: 0.08, delay: 0.24 });
        break;
      case 'select':
        this.tone(900, 0.03, { type: 'triangle', vol: 0.025 });
        break;
      case 'hit':
        if (!this.ok('hit', 0.05)) return;
        this.noise(0.07, { type: 'highpass', freq: 2000, vol: 0.06, pan });
        break;
    }
  }
};
