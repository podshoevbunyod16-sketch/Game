'use strict';
/* Original doctrines and technology rules. No proprietary game assets. */
const GENERALS = {
  balanced: { name: 'Вектор', role: 'Объединённые силы', desc: 'Универсальная армия без штрафов. Все классы вооружения.', color: '#66d9ef' },
  armor: { name: 'Бастион', role: 'Бронетанковая доктрина', desc: 'Наземная техника: +25% прочности. Производство техники на 15% быстрее.', color: '#f4bd6a' },
  cyber: { name: 'Импульс', role: 'Кибервойна', desc: 'Хакеры: +25% дохода и +100 к дальности взлома. Электрооружие: +25% урона.', color: '#b3a0ff' },
  air: { name: 'Стратос', role: 'Господство в воздухе', desc: 'Авиация: +20% урона, +15% скорости и +20% прочности.', color: '#8fe2c0' }
};
const MAPS = {
  dunes: { name: 'Песчаный рубеж', seed: 20250411, rocks: 46, resources: 1, desc: 'Классическая пустыня · сбалансированный фронт' },
  canyon: { name: 'Каменный коридор', seed: 20261208, rocks: 88, resources: 0.85, desc: 'Больше скал · обходы и дальнобойная артиллерия' },
  frontier: { name: 'Богатая граница', seed: 48271, rocks: 22, resources: 1.65, desc: 'Открытые пространства · богатые месторождения' }
};
Object.assign(G, {
  general: 'balanced', enemyGeneral: 'armor', map: 'dunes', terrainMap: 'dunes',
  touchCommand: false, touchSelect: false, shockArcs: [],
  research: { player: {}, enemy: {} }, researchQueue: { player: null, enemy: null }
});

const tankBase = UNIT_DEFS.tank;
for (const type of ['tank', 'rocket_tank', 'heavy_tank']) UNIT_DEFS[type].tankClass = true;
Object.assign(UNIT_DEFS, {
  light_tank: { ...tankBase, name: '«Рысь» · лёгкий танк', cost: 580, time: 8, hp: 350, speed: 94, range: 240, dmg: 38, rof: 1.25, radius: 17, silhouette: 'light', desc: 'Быстрые фланговые атаки · лёгкая броня' },
  siege_tank: { ...tankBase, name: '«Копьё» · осадный танк', cost: 1050, time: 14, hp: 460, speed: 45, range: 410, dmg: 90, rof: 3.4, barrel: 42, silhouette: 'siege', desc: 'Дальняя пушка · уязвим в ближнем бою' },
  aa_tank: { ...tankBase, name: '«Страж» · зенитный танк', cost: 850, time: 11, hp: 500, speed: 69, range: 350, dmg: 18, rof: 0.28, proj: 'bullet', splash: 0, antiAir: true, silhouette: 'aa', desc: 'Скорострельная спарка · приоритет авиации' },
  flame_tank: { ...tankBase, name: '«Вулкан» · штурмовой танк', cost: 950, time: 13, hp: 800, speed: 49, range: 175, dmg: 42, rof: 0.8, splash: 68, proj: 'flame', silhouette: 'flame', desc: 'Ближний бой · термобарический урон по площади' },
  rail_tank: { ...tankBase, name: '«Горизонт» · рельсотрон', cost: 2100, time: 22, hp: 780, speed: 51, range: 470, dmg: 160, rof: 3.8, req: 'armory', tech: 'weapons', barrel: 46, proj: 'rail', silhouette: 'rail', desc: 'Прототип · арсенал + исследование «Умные боеприпасы»' },
  shock_tank: { ...tankBase, name: '«Разряд» · ЭМИ-танк', cost: 1750, time: 19, hp: 680, speed: 57, range: 290, dmg: 62, rof: 2.8, shock: 1.3, req: 'armory', silhouette: 'shock', desc: 'Электрическая дуга · оглушение цели на 1,3 с' }
});
BUILD_DEFS.shock_tower = {
  name: 'Башня «Тесла»', cost: 1050, time: 12, hp: 950, size: 2, power: -4,
  icon: 'turret', cat: 'struct', weapon: { range: 330, dmg: 58, rof: 2.6, proj: 'shell', shock: 1.5 },
  desc: 'Электрический разряд · урон и остановка врага на 1,5 с'
};
const TECHS = {
  armor: { name: 'Композитная броня', desc: '+20% прочности всех юнитов', cost: 700, time: 18, icon: 'heavy_tank' },
  weapons: { name: 'Умные боеприпасы', desc: '+15% урона · открывает рельсотрон', cost: 850, time: 22, icon: 'rpg' },
  engines: { name: 'Гибридные двигатели', desc: '+15% скорости всех юнитов', cost: 600, time: 16, icon: 'scout' },
  optics: { name: 'Спутниковая оптика', desc: '+25% обзора всех юнитов', cost: 500, time: 15, icon: 'sniper' },
  logistics: { name: 'Роботизированный конвейер', desc: '+20% скорости производства и стройки', cost: 800, time: 20, icon: 'factory' },
  mining: { name: 'Умная добыча', desc: '+50% вместимости харвестеров', cost: 600, time: 16, icon: 'harvester' },
  nanites: { name: 'Ремонтные наниты', desc: 'Все юниты восстанавливают 1% HP в секунду вне боя', cost: 1000, time: 26, icon: 'repair' },
  networks: { name: 'Квантовая сеть', desc: '+25% дохода всех хакеров', cost: 900, time: 24, icon: 'hacker' }
};
function doctrine(side) { return side === 'player' ? G.general : G.enemyGeneral; }
function entityDefinition(type, side, building = false) {
  const base = (building ? BUILD_DEFS : UNIT_DEFS)[type];
  const d = doctrine(side), t = G.research[side];
  if (building) {
    if (d !== 'cyber' || !base.weapon?.shock) return base;
    return { ...base, weapon: { ...base.weapon, dmg: base.weapon.dmg * 1.25 } };
  }
  if (d === 'balanced' && !Object.keys(t).length) return base;
  const hpFactor = (t.armor ? 1.2 : 1) * (d === 'armor' && base.cat === 'veh' ? 1.25 : d === 'air' && base.flying ? 1.2 : 1);
  return { ...base,
    hp: Math.round(base.hp * hpFactor),
    dmg: base.dmg * (t.weapons ? 1.15 : 1) * (d === 'air' && base.flying ? 1.2 : d === 'cyber' && base.shock ? 1.25 : 1),
    speed: base.speed * (t.engines ? 1.15 : 1) * (d === 'air' && base.flying ? 1.15 : 1),
    sight: (base.sight || 320) * (t.optics ? 1.25 : 1),
    capacity: base.capacity ? base.capacity * (t.mining ? 1.5 : 1) : undefined
  };
}
function beginResearch(key, side = 'player') {
  const t = TECHS[key];
  if (!t || !hasBuilding(side, 'armory') || G.research[side][key] || G.researchQueue[side] || G.credits[side] < t.cost) return false;
  G.credits[side] -= t.cost;
  G.researchQueue[side] = { key, progress: 0 };
  return true;
}
function updateResearch(dt) {
  for (const side of ['player', 'enemy']) {
    const q = G.researchQueue[side];
    if (!q || !hasBuilding(side, 'armory')) continue;
    q.progress += dt * prodFactor(side) / TECHS[q.key].time;
    if (q.progress < 1) continue;
    G.research[side][q.key] = true;
    G.researchQueue[side] = null;
    for (const u of unitsOf(side)) {
      const fraction = u.hp / u.maxHp;
      u.def = entityDefinition(u.type, side);
      u.maxHp = u.def.hp; u.hp = Math.max(1, fraction * u.maxHp); u.speed = u.def.speed;
    }
    if (side === 'player') { notify('Исследовано: ' + TECHS[q.key].name, 'good'); Sound.fx('done'); }
  }
}
function hackerLevel(u) { return clamp(u.hackerLevel || 1, 1, 30); }
function hackerUpgradeCost(u) { return 25 + hackerLevel(u) * 5; }
function hackerRange(u) { return 150 + (hackerLevel(u) - 1) * 20 + (doctrine(u.side) === 'cyber' ? 100 : 0); }
function hackerIncome(u) {
  const near = buildingsOf(u.side === 'player' ? 'enemy' : 'player').some(b => rangeTo(u, b) <= hackerRange(u));
  return ((near ? 50 : 25) + (hackerLevel(u) - 1) * 50) * (doctrine(u.side) === 'cyber' ? 1.25 : 1) * (G.research[u.side].networks ? 1.25 : 1);
}
function upgradeHacker(id) {
  const u = byId(id);
  if (!u || u.dead || u.type !== 'hacker' || u.side !== 'player' || hackerLevel(u) >= 30) return false;
  const cost = hackerUpgradeCost(u);
  if (G.credits[u.side] < cost) return false;
  G.credits[u.side] -= cost; u.hackerLevel = hackerLevel(u) + 1;
  addFloat(u.x, u.y - 22, 'УРОВЕНЬ ' + u.hackerLevel, '#8ef1dc');
  return true;
}
function hackerHeist(id) {
  const u = byId(id);
  if (!u || u.dead || u.side !== 'player' || u.type !== 'hacker' || hackerLevel(u) < 5 || u.heistUsed) return false;
  const enemy = u.side === 'player' ? 'enemy' : 'player';
  if (!buildingsOf(enemy).some(b => rangeTo(u, b) <= hackerRange(u))) { notify('Подойдите к вражескому зданию на дистанцию взлома', 'warn'); return false; }
  // A single, irreversible transfer: an account below $5000 cannot be overdrawn.
  const balance = Math.max(0, Math.floor(G.credits[enemy]));
  if (!balance) { notify('Счёт противника пуст', 'warn'); return false; }
  const amount = balance <= 5000 ? balance : randInt(5000, balance);
  G.credits[enemy] -= amount; G.credits[u.side] += amount; u.heistUsed = true;
  notify('Сеть взломана: +$' + fmtNum(amount), 'good');
  return amount;
}
function selectCategory(category) {
  const units = unitsOf('player').filter(u => {
    if (category === 'inf') return u.def.cat === 'inf' && u.type !== 'hacker';
    if (category === 'tank') return u.def.tankClass;
    if (category === 'plane') return u.type === 'plane';
    if (category === 'heli') return u.type === 'heli';
    if (category === 'hacker') return u.type === 'hacker';
    return !u.def.harvester && u.type !== 'hacker';
  });
  setSelection(units.map(u => u.id)); G.touchCommand = false;
  notify('Выбрано: ' + units.length, '');
}
function renderResearchGrid() {
  const grid = $('buildGrid'); grid.innerHTML = ''; ui.btns = {}; ui.gridTab = 'tech';
  for (const [key, t] of Object.entries(TECHS)) {
    const button = document.createElement('button'); button.className = 'bbtn research-card';
    button.innerHTML = `<span class="ic">${iconSvg(t.icon)}</span><span class="nm">${t.name}</span><span class="cost">$${t.cost} · ${t.time} с</span><span class="tech-desc">${t.desc}</span><span class="tech-status"></span>`;
    button.addEventListener('click', () => { if (!beginResearch(key)) Sound.fx('deny'); updateResearchButtons(); });
    button.dataset.tech = key; grid.appendChild(button);
  }
  updateResearchButtons();
}
function updateResearchButtons() {
  document.querySelectorAll('[data-tech]').forEach(b => {
    const key = b.dataset.tech, q = G.researchQueue.player, done = G.research.player[key];
    const status = done ? 'ИССЛЕДОВАНО' : q?.key === key ? `${Math.floor(q.progress * 100)}% · В РАЗРАБОТКЕ` : !hasBuilding('player', 'armory') ? 'НУЖЕН АРСЕНАЛ' : q ? 'ЛАБОРАТОРИЯ ЗАНЯТА' : 'ДОСТУПНО';
    b.querySelector('.tech-status').textContent = status;
    b.disabled = !!done || !!q || !hasBuilding('player', 'armory') || G.credits.player < TECHS[key].cost;
    b.classList.toggle('researched', !!done);
  });
}

function refreshHackerMenu() {
  const u = byId(G.hackerMenu);
  if (!u || u.dead) return;
  $('hackerMenuSub').textContent = hackerModeText(u);
  const upgrade = $('hackerUpgrade'), heist = $('hackerHeist');
  upgrade.querySelector('b').textContent = hackerLevel(u) >= 30 ? 'МАКСИМАЛЬНЫЙ УРОВЕНЬ · 30' : `УРОВЕНЬ ${hackerLevel(u)} → ${hackerLevel(u) + 1} · $${hackerUpgradeCost(u)}`;
  upgrade.disabled = hackerLevel(u) >= 30 || G.credits.player < hackerUpgradeCost(u);
  heist.querySelector('b').textContent = u.heistUsed ? 'ВЗЛОМ УЖЕ ИСПОЛЬЗОВАН' : hackerLevel(u) < 5 ? 'ВЗЛОМ СЧЁТА · С 5 УРОВНЯ' : 'ВЗЛОМ СЧЁТА · $5000—БАЛАНС ВРАГА';
  heist.disabled = u.heistUsed || hackerLevel(u) < 5;
}
function bindOperationsUI() {
  const cards = $('generalCards');
  for (const [key, g] of Object.entries(GENERALS)) {
    const b = document.createElement('button'); b.className = 'general-card' + (G.general === key ? ' chosen' : '');
    b.style.setProperty?.('--doctrine', g.color);
    b.setAttribute('aria-pressed', String(G.general === key));
    b.innerHTML = `<span class="general-emblem">${iconSvg(key === 'armor' ? 'heavy_tank' : key === 'cyber' ? 'hacker' : key === 'air' ? 'plane' : 'command')}</span><span class="general-role">${g.role}</span><b>${g.name}</b><span class="general-desc">${g.desc}</span><span class="general-mark">ВЫБРАТЬ ДОКТРИНУ</span>`;
    b.addEventListener('click', () => {
      G.general = key;
      for (const el of cards.children) { el.classList.toggle('chosen', el === b); el.setAttribute('aria-pressed', String(el === b)); }
      Sound.fx('ui');
    });
    cards.appendChild(b);
    const option = document.createElement('option'); option.value = key; option.textContent = g.name + ' — ' + g.role;
    $('enemySelect').appendChild(option);
  }
  $('enemySelect').value = G.enemyGeneral;
  $('enemyIntel').textContent = GENERALS[G.enemyGeneral].desc;
  $('enemySelect').addEventListener('change', e => { G.enemyGeneral = e.target.value; $('enemyIntel').textContent = GENERALS[G.enemyGeneral].desc; });
  for (const [key, m] of Object.entries(MAPS)) {
    const option = document.createElement('option'); option.value = key; option.textContent = m.name; $('mapSelect').appendChild(option);
  }
  $('mapSelect').value = G.map; $('mapIntel').textContent = MAPS[G.map].desc;
  $('mapSelect').addEventListener('change', e => { G.map = e.target.value; $('mapIntel').textContent = MAPS[G.map].desc; });
  document.querySelectorAll('[data-select]').forEach(b => b.addEventListener('click', () => selectCategory(b.dataset.select)));
  const dock = $('tacticalDock'), toggle = $('btnDockToggle');
  const setDockCollapsed = collapsed => {
    dock.classList.toggle('dock-collapsed', collapsed);
    toggle.setAttribute('aria-expanded', String(!collapsed));
    toggle.textContent = collapsed ? 'ОТРЯДЫ ▴' : 'СВЕРНУТЬ ▾';
  };
  setDockCollapsed(!!window.matchMedia?.('(pointer: coarse), (max-height: 560px)').matches);
  toggle.addEventListener('click', () => setDockCollapsed(!dock.classList.contains('dock-collapsed')));
  $('btnSelectMode').addEventListener('click', () => { G.touchSelect = !G.touchSelect; G.touchCommand = false; updateTacticalHUD(); });
  $('btnCommandMode').addEventListener('click', () => {
    if (!playerSelection().some(e => e.kind === 'unit')) { notify('Сначала выберите отряд', 'warn'); return; }
    G.touchCommand = !G.touchCommand; G.touchSelect = false; updateTacticalHUD();
  });
  $('btnArmyStop').addEventListener('click', () => { stopUnits(playerSelection()); G.touchCommand = false; });
  $('btnClearSelection').addEventListener('click', () => { setSelection([]); G.touchCommand = false; G.touchSelect = false; });
}
function updateTacticalHUD() {
  $('armyCount').textContent = unitsOf('player').length + ' / ' + MAX_UNITS;
  $('doctrineLabel').textContent = GENERALS[G.general].name.toUpperCase() + ' / ' + MAPS[G.map].name.toUpperCase();
  $('btnSelectMode').classList.toggle('active', G.touchSelect);
  $('btnCommandMode').classList.toggle('active', G.touchCommand);
  $('btnSelectMode').setAttribute('aria-pressed', String(G.touchSelect));
  $('btnCommandMode').setAttribute('aria-pressed', String(G.touchCommand));
  $('gestureHint').textContent = G.touchCommand ? 'ПРИКАЗ АКТИВЕН · тапните точку или врага · двигается только выделенный отряд' : G.touchSelect ? 'РАМКА АКТИВНА · протяните пальцем вокруг нужных юнитов' : 'Тап по своему — выбор · по земле/врагу — приказ · двойной тап с протяжкой — рамка';
  document.querySelectorAll('[data-select]').forEach(b => {
    const cat = b.dataset.select;
    const matches = u => cat === 'tank' ? u.def.tankClass : cat === 'inf' ? u.def.cat === 'inf' && u.type !== 'hacker' : u.type === cat;
    const units = unitsOf('player').filter(matches);
    b.querySelector('b').textContent = units.length;
    b.classList.toggle('active', units.length > 0 && units.every(u => G.selection.includes(u.id)));
  });
  if (G.hackerMenu) { const u = byId(G.hackerMenu); if (!u || u.dead) closeHackerMenu(); else refreshHackerMenu(); }
}
