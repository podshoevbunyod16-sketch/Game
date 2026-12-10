'use strict';
/* Original doctrines and technology rules. No proprietary game assets. */
const GENERALS = {
  balanced: {
    name: 'Вектор', role: 'Объединённые силы',
    desc: 'Универсальная армия без штрафов: пехота, танки, авиация и электроника.',
    signature: 'Уникально: «Спектр», перехватчик «Вектор», узел связи, ионная турель',
    portrait: 'assets/generals/vector.svg', color: '#66d9ef'
  },
  armor: {
    name: 'Бастион', role: 'Бронетанковая доктрина',
    desc: 'Наземная техника: +25% прочности. Производство техники на 15% быстрее.',
    signature: 'Уникально: «Колосс», «Таран», бронесклад, бункер «Стена»',
    portrait: 'assets/generals/bastion.svg', color: '#f4bd6a'
  },
  cyber: {
    name: 'Импульс', role: 'Кибервойна',
    desc: 'Хакеры: +25% дохода и +100 к дальности взлома. Электрооружие: +25% урона.',
    signature: 'Уникально: кибер-коммандос, дрон «Разряд», кибер-узел, ЭМИ-матрица',
    portrait: 'assets/generals/impulse.svg', color: '#b3a0ff'
  },
  air: {
    name: 'Стратос', role: 'Господство в воздухе',
    desc: 'Авиация: +20% урона, +15% скорости и +20% прочности.',
    signature: 'Уникально: «Гром», ганшип «Вихрь», аэродром, зенитная батарея',
    portrait: 'assets/generals/stratos.svg', color: '#8fe2c0'
  }
};
const FORMATS = {
  '1v1': { name: '1 на 1', player: 1, enemy: 1, desc: 'Один боевой отряд у каждой стороны. Быстрый дуэльный старт.' },
  '1v2': { name: '1 на 2', player: 1, enemy: 2, desc: 'Вы в меньшинстве: качество против количества.' },
  '2v1': { name: '2 на 1', player: 2, enemy: 1, desc: 'Стартовое преимущество в живой силе.' },
  '2v2': { name: '2 на 2', player: 2, enemy: 2, desc: 'Классический сбалансированный формат.' },
  '3v1': { name: '3 на 1', player: 3, enemy: 1, desc: 'Тройной стартовый отряд против одиночки.' },
  '3v2': { name: '3 на 2', player: 3, enemy: 2, desc: 'Небольшой перевес при активном давлении врага.' },
  '3v3': { name: '3 на 3', player: 3, enemy: 3, desc: 'Полные стартовые отряды: больше целей и огня.' },
  '5v5': { name: '5 на 5', player: 5, enemy: 5, desc: 'Крупная операция: максимум стартовых сил.' }
};
const MAPS = {
  dunes: { name: 'Песчаный рубеж', biome: 'desert', seed: 20250411, rocks: 46, resources: 1, desc: 'Классическая пустыня · сбалансированный фронт' },
  canyon: { name: 'Красный каньон', biome: 'canyon', seed: 20261208, rocks: 88, resources: 0.85, desc: 'Красные обрывы · меньше проходов, больше засад' },
  frontier: { name: 'Зелёная граница', biome: 'frontier', seed: 48271, rocks: 22, resources: 1.65, desc: 'Оазисы и степь · богатые месторождения, открытый фланг' }
};
Object.assign(G, {
  general: 'balanced', enemyGeneral: 'armor', format: '2v2', map: 'dunes', terrainMap: 'dunes',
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
  shock_tank: { ...tankBase, name: '«Разряд» · ЭМИ-танк', cost: 1750, time: 19, hp: 680, speed: 57, range: 290, dmg: 62, rof: 2.8, shock: 1.3, req: 'armory', silhouette: 'shock', desc: 'Электрическая дуга · оглушение цели на 1,3 с' },

  specter: {
    name: '«Спектр» · разведчик-снайпер', cat: 'inf', cost: 620, time: 9.5, hp: 115, speed: 58, radius: 9,
    range: 445, dmg: 82, rof: 2.9, proj: 'bullet', armor: 'inf', sight: 520, req: 'armory',
    icon: 'sniper', sprite: 'specter', visual: 'specter', customVisual: true, general: 'balanced',
    desc: 'Малозаметный стрелок · точный огонь на предельной дистанции'
  },
  vector_jet: {
    name: '«Вектор» · перехватчик', cat: 'air', cost: 1550, time: 16, hp: 320, speed: 235, radius: 18,
    range: 340, dmg: 72, rof: 1.5, proj: 'rocket', armor: 'veh', sight: 560, splash: 24,
    flying: true, alt: 92, barrel: 18, req: 'armory', icon: 'plane', sprite: 'vector_jet', visual: 'vector_jet', customVisual: true, general: 'balanced',
    desc: 'Быстрый перехватчик · ракеты по воздуху и технике'
  },
  juggernaut: {
    ...tankBase, name: '«Колосс» · супертяжёлый танк', cost: 2200, time: 24, hp: 1750, speed: 37, range: 330,
    dmg: 130, rof: 2.6, radius: 26, barrel: 36, req: 'armory', silhouette: 'rail',
    icon: 'heavy_tank', sprite: 'juggernaut', visual: 'juggernaut', customVisual: true, general: 'armor',
    desc: 'Подвижная крепость · выдерживает массированный огонь'
  },
  ram_tank: {
    ...tankBase, name: '«Таран» · штурмовой танк', cost: 1400, time: 16, hp: 1150, speed: 76, range: 205,
    dmg: 78, rof: 1.1, radius: 21, req: 'armory', silhouette: 'flame',
    icon: 'tank', sprite: 'ram_tank', visual: 'ram_tank', customVisual: true, general: 'armor',
    desc: 'Скоростной прорыв · сокрушает оборону в упор'
  },
  cyber_commando: {
    name: 'Кибер-коммандос', cat: 'inf', cost: 780, time: 11, hp: 170, speed: 67, radius: 9,
    range: 230, dmg: 34, rof: 0.35, proj: 'bullet', armor: 'inf', sight: 400, shock: 0.5, req: 'armory',
    icon: 'rpg', sprite: 'cyber_commando', visual: 'cyber_commando', customVisual: true, general: 'cyber',
    desc: 'ЭМИ-винтовка · пробивает броню и оглушает цель'
  },
  emp_drone: {
    name: 'Дрон «Разряд»', cat: 'air', cost: 1150, time: 13, hp: 260, speed: 168, radius: 15,
    range: 280, dmg: 44, rof: 2.2, proj: 'rocket', armor: 'veh', sight: 520, splash: 20, shock: 1.1,
    flying: true, alt: 62, turret: true, barrel: 14, req: 'armory',
    icon: 'heli', sprite: 'emp_drone', visual: 'emp_drone', customVisual: true, general: 'cyber',
    desc: 'Беспилотник · электрический залп с воздуха'
  },
  stratos_bomber: {
    name: 'Бомбардировщик «Гром»', cat: 'air', cost: 2300, time: 24, hp: 420, speed: 170, radius: 24,
    range: 400, dmg: 190, rof: 4.2, proj: 'shell', armor: 'veh', sight: 520, splash: 108,
    flying: true, alt: 110, barrel: 24, req: 'armory',
    icon: 'plane', sprite: 'stratos_bomber', visual: 'stratos_bomber', customVisual: true, general: 'air',
    desc: 'Стратегический бомбардировщик · ковровый удар по площади'
  },
  stratos_gunship: {
    name: 'Ганшип «Вихрь»', cat: 'air', cost: 1450, time: 16, hp: 520, speed: 138, radius: 19,
    range: 330, dmg: 58, rof: 0.75, proj: 'bullet', armor: 'veh', sight: 520, splash: 0,
    flying: true, alt: 70, turret: true, barrel: 20, req: 'armory',
    icon: 'heli', sprite: 'stratos_gunship', visual: 'stratos_gunship', customVisual: true, general: 'air',
    desc: 'Тяжёлый ганшип · непрерывный огонь по земле и воздуху'
  }
});
BUILD_DEFS.relay = {
  name: 'Узел связи', cost: 520, time: 8, hp: 900, size: 2, power: 8,
  icon: 'power', cat: 'struct', sprite: 'relay', visual: 'relay', customVisual: true, general: 'balanced',
  desc: 'Резервная энергия и координация штаба · доктрина «Вектор»'
};
BUILD_DEFS.airbase = {
  name: 'Аэродром', cost: 1250, time: 12, hp: 1500, size: 4, power: -3,
  icon: 'plane', cat: 'struct', produces: 'air', sprite: 'airbase', visual: 'airbase', customVisual: true, general: 'air',
  desc: 'Передовой аэродром · выпускает авиацию · доктрина «Стратос»'
};
BUILD_DEFS.bunker = {
  name: 'Бункер «Стена»', cost: 900, time: 10, hp: 1400, size: 2, power: -2,
  icon: 'turret', cat: 'struct', weapon: { range: 315, dmg: 44, rof: 1.6, proj: 'shell', splash: 20 },
  sprite: 'bunker', visual: 'bunker', customVisual: true, general: 'armor',
  desc: 'Усиленное орудие · переживает артиллерийский обстрел · доктрина «Бастион»'
};
BUILD_DEFS.emp_array = {
  name: 'ЭМИ-матрица', cost: 1150, time: 12, hp: 980, size: 2, power: -4,
  icon: 'turret', cat: 'struct', weapon: { range: 345, dmg: 52, rof: 2.4, proj: 'shell', shock: 1.6 },
  sprite: 'emp_array', visual: 'emp_array', customVisual: true, general: 'cyber',
  desc: 'Электрический шторм · оглушает группы техники · доктрина «Импульс»'
};
BUILD_DEFS.ion_turret = {
  name: 'Ионная турель', cost: 1000, time: 11, hp: 920, size: 2, power: -3,
  icon: 'turret', cat: 'struct', weapon: { range: 360, dmg: 60, rof: 2.7, proj: 'rail' },
  sprite: 'ion_turret', visual: 'ion_turret', customVisual: true, general: 'balanced',
  desc: 'Ионный луч · точный удар по технике · доктрина «Вектор»'
};
BUILD_DEFS.aa_battery = {
  name: 'Зенитная батарея', cost: 950, time: 10, hp: 900, size: 2, power: -3,
  icon: 'turret', cat: 'struct', weapon: { range: 420, dmg: 75, rof: 1.8, proj: 'rocket', splash: 26 },
  sprite: 'aa_battery', visual: 'aa_battery', customVisual: true, general: 'air',
  desc: 'Дальний зенитный залп · прикрывает аэродром · доктрина «Стратос»'
};
BUILD_DEFS.armor_depot = {
  name: 'Бронесклад', cost: 850, time: 9, hp: 1250, size: 3, power: -2,
  icon: 'repair', cat: 'struct', repair: true,
  sprite: 'armor_depot', visual: 'armor_depot', customVisual: true, general: 'armor',
  desc: 'Полевой ремонт бронетехники · доктрина «Бастион»'
};
BUILD_DEFS.cyber_hub = {
  name: 'Кибер-узел', cost: 700, time: 8, hp: 950, size: 2, power: 12,
  icon: 'power', cat: 'struct',
  sprite: 'cyber_hub', visual: 'cyber_hub', customVisual: true, general: 'cyber',
  desc: 'Квантовый генератор энергии · доктрина «Импульс»'
};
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
  networks: { name: 'Квантовая сеть', desc: '+25% дохода всех хакеров', cost: 900, time: 24, icon: 'hacker' },

  network_war: {
    name: 'Сетецентрическая война', desc: '+20% обзора и +10% урона всех юнитов',
    cost: 950, time: 25, icon: 'sniper', general: 'balanced'
  },
  composite_fort: {
    name: 'Композитные укрепления', desc: '+25% прочности строений и +10% прочности техники',
    cost: 1000, time: 27, icon: 'heavy_tank', general: 'armor'
  },
  quantum_net: {
    name: 'Квантовый разум', desc: '+50% дохода хакеров и +20% урона электрооружия',
    cost: 950, time: 25, icon: 'hacker', general: 'cyber'
  },
  air_supremacy: {
    name: 'Авиапревосходство', desc: 'Авиация: +25% урона, +15% скорости, +20% прочности',
    cost: 1000, time: 26, icon: 'plane', general: 'air'
  }
};
const GENERAL_TECH = { balanced: 'network_war', armor: 'composite_fort', cyber: 'quantum_net', air: 'air_supremacy' };
function doctrine(side) { return side === 'player' ? G.general : G.enemyGeneral; }
function generalAvailable(def, side = 'player') { return !def || !def.general || def.general === doctrine(side); }
function generalRoster(side) {
  const g = doctrine(side);
  const out = { inf: [], veh: [], air: [], def: [], struct: [] };
  for (const [key, def] of Object.entries(UNIT_DEFS)) {
    if (def.general !== g) continue;
    if (def.cat === 'inf') out.inf.push(key);
    else if (def.cat === 'air') out.air.push(key);
    else if (def.cat === 'veh') out.veh.push(key);
  }
  for (const [key, def] of Object.entries(BUILD_DEFS)) {
    if (def.general !== g) continue;
    if (def.weapon) out.def.push(key);
    else out.struct.push(key);
  }
  return out;
}
function entityDefinition(type, side, building = false) {
  const base = (building ? BUILD_DEFS : UNIT_DEFS)[type];
  if (!base) return null;
  const d = doctrine(side), t = G.research[side];
  const signature = !!(GENERAL_TECH[d] && t[GENERAL_TECH[d]]);
  if (building) {
    let out = base;
    if (d === 'cyber' && base.weapon?.shock) out = { ...out, weapon: { ...out.weapon, dmg: out.weapon.dmg * 1.25 } };
    if (signature && d === 'armor') out = { ...out, hp: Math.round((out.hp || base.hp) * 1.25) };
    return out;
  }
  if (d === 'balanced' && !Object.keys(t).length) return base;
  let hpFactor = (t.armor ? 1.2 : 1) * (d === 'armor' && base.cat === 'veh' ? 1.25 : d === 'air' && base.flying ? 1.2 : 1);
  let dmgFactor = (t.weapons ? 1.15 : 1) * (d === 'air' && base.flying ? 1.2 : d === 'cyber' && base.shock ? 1.25 : 1);
  let speedFactor = (t.engines ? 1.15 : 1) * (d === 'air' && base.flying ? 1.15 : 1);
  let sightFactor = t.optics ? 1.25 : 1;
  if (signature) {
    if (d === 'balanced') { sightFactor *= 1.2; dmgFactor *= 1.1; }
    if (d === 'armor' && base.cat === 'veh') hpFactor *= 1.1;
    if (d === 'cyber' && base.shock) dmgFactor *= 1.2;
    if (d === 'air' && base.flying) { hpFactor *= 1.2; dmgFactor *= 1.25; speedFactor *= 1.15; }
  }
  return { ...base,
    hp: Math.round(base.hp * hpFactor),
    dmg: base.dmg * dmgFactor,
    speed: base.speed * speedFactor,
    sight: (base.sight || 320) * sightFactor,
    capacity: base.capacity ? base.capacity * (t.mining ? 1.5 : 1) : undefined
  };
}
function beginResearch(key, side = 'player') {
  const t = TECHS[key];
  if (!t || !generalAvailable(t, side) || !hasBuilding(side, 'armory') || G.research[side][key] || G.researchQueue[side] || G.credits[side] < t.cost) return false;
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
    for (const b of buildingsOf(side)) {
      const fraction = b.hp / b.maxHp;
      b.def = entityDefinition(b.type, side, true);
      b.maxHp = b.def.hp; b.hp = Math.max(1, fraction * b.maxHp);
    }
    if (side === 'player') { notify('Исследовано: ' + TECHS[q.key].name, 'good'); Sound.fx('done'); }
  }
}
function hackerLevel(u) { return clamp(u.hackerLevel || 1, 1, 30); }
function hackerUpgradeCost(u) { return 25 + hackerLevel(u) * 5; }
function hackerRange(u) { return 150 + (hackerLevel(u) - 1) * 20 + (doctrine(u.side) === 'cyber' ? 100 : 0); }
function hackerIncome(u) {
  const near = buildingsOf(u.side === 'player' ? 'enemy' : 'player').some(b => rangeTo(u, b) <= hackerRange(u));
  return ((near ? 50 : 25) + (hackerLevel(u) - 1) * 50) * (doctrine(u.side) === 'cyber' ? 1.25 : 1) * (G.research[u.side].networks ? 1.25 : 1) * (G.research[u.side].quantum_net ? 1.5 : 1);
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
function airKind(def, type) {
  const v = def.visual || type;
  return v === 'heli' || v === 'emp_drone' || v === 'stratos_gunship' ? 'heli' : 'plane';
}
function selectCategory(category) {
  const units = unitsOf('player').filter(u => {
    if (category === 'inf') return u.def.cat === 'inf' && u.type !== 'hacker';
    if (category === 'tank') return u.def.tankClass;
    if (category === 'plane') return u.def.cat === 'air' && airKind(u.def, u.type) === 'plane';
    if (category === 'heli') return u.def.cat === 'air' && airKind(u.def, u.type) === 'heli';
    if (category === 'hacker') return u.type === 'hacker';
    return !u.def.harvester && u.type !== 'hacker';
  });
  setSelection(units.map(u => u.id)); G.touchCommand = false;
  notify('Выбрано: ' + units.length, '');
}
function renderResearchGrid() {
  const grid = $('buildGrid'); grid.innerHTML = ''; ui.btns = {}; ui.gridTab = 'tech';
  for (const [key, t] of Object.entries(TECHS)) {
    if (!generalAvailable(t)) continue;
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

const START_ROSTERS = {
  player: ['rifle', 'mg', 'rpg', 'sniper', 'light_tank'],
  enemy: ['rifle', 'rpg', 'mg', 'tank', 'scout']
};
function spawnStartingSquad(side, count) {
  const roster = START_ROSTERS[side] || START_ROSTERS.player;
  const bx = side === 'player' ? 800 : 2050;
  const by = side === 'player' ? 2110 : 980;
  for (let i = 0; i < count; i++) {
    const type = roster[i % roster.length];
    const ox = (i % 3) * 60;
    const oy = Math.floor(i / 3) * 55 + (i % 2) * 18;
    spawnUnit(type, side, bx + ox, by + oy);
  }
}
function scheduleReinforcements() {
  G.reinforce = { player: 70, enemy: 70 };
}
function updateReinforcements(dt) {
  if (!G.reinforce) return;
  const format = FORMATS[G.format] || FORMATS['2v2'];
  for (const side of ['player', 'enemy']) {
    G.reinforce[side] -= dt;
    if (G.reinforce[side] > 0) continue;
    const count = Math.min(4, format[side]);
    if (!hasBuilding(side, 'command')) { G.reinforce[side] = 30; continue; }
    const room = (G.sides[side].cap || MAX_UNITS) - unitsOf(side).length;
    if (room <= 0) { G.reinforce[side] = 30; continue; }
    spawnStartingSquad(side, Math.min(count, room));
    G.reinforce[side] = 75 + count * 15;
    if (side === 'player') {
      pushMessage('Подкрепление прибыло: ' + count + ' отряд(а)', 'good');
      Sound.fx('done');
    }
  }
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
    b.innerHTML = `<span class="general-portrait-wrap"><img class="general-portrait" src="${g.portrait}" alt="Портрет генерала ${g.name}" loading="lazy"><span class="general-emblem">${iconSvg(key === 'armor' ? 'heavy_tank' : key === 'cyber' ? 'hacker' : key === 'air' ? 'plane' : 'command')}</span></span><span class="general-role">${g.role}</span><b>${g.name}</b><span class="general-desc">${g.desc}</span><span class="general-sig">${g.signature}</span><span class="general-mark">ВЫБРАТЬ ДОКТРИНУ</span>`;
    b.addEventListener('click', () => {
      G.general = key;
      for (const el of cards.children) { el.classList.toggle('chosen', el === b); el.setAttribute('aria-pressed', String(el === b)); }
      if (G.buildTab === 'tech') renderResearchGrid();
      else { ui.gridTab = null; rebuildBuildGrid(); }
      updateBuildButtons();
      Sound.fx('ui');
    });
    cards.appendChild(b);
    const option = document.createElement('option'); option.value = key; option.textContent = g.name + ' — ' + g.role;
    $('enemySelect').appendChild(option);
  }
  $('enemySelect').value = G.enemyGeneral;
  $('enemyIntel').textContent = GENERALS[G.enemyGeneral].desc;
  $('enemySelect').addEventListener('change', e => { G.enemyGeneral = e.target.value; $('enemyIntel').textContent = GENERALS[G.enemyGeneral].desc; });
  for (const [key, f] of Object.entries(FORMATS)) {
    const option = document.createElement('option'); option.value = key; option.textContent = f.name;
    $('formatSelect').appendChild(option);
  }
  $('formatSelect').value = G.format;
  $('formatIntel').textContent = FORMATS[G.format].desc;
  $('formatSelect').addEventListener('change', e => {
    G.format = e.target.value;
    $('formatIntel').textContent = FORMATS[G.format].desc;
    Sound.fx('ui');
  });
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
    toggle.textContent = collapsed ? 'ОТРЯДЫ ▴' : 'ОТРЯДЫ ▾';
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
  const wave = G.reinforce ? Math.max(0, Math.ceil(G.reinforce.player)) : 0;
  $('doctrineLabel').textContent = GENERALS[G.general].name.toUpperCase() + ' / ' + (FORMATS[G.format] ? FORMATS[G.format].name.toUpperCase() : '') + ' / ' + MAPS[G.map].name.toUpperCase() + ' / ПОДКР. ' + wave + 'с';
  $('btnSelectMode').classList.toggle('active', G.touchSelect);
  $('btnCommandMode').classList.toggle('active', G.touchCommand);
  $('btnSelectMode').setAttribute('aria-pressed', String(G.touchSelect));
  $('btnCommandMode').setAttribute('aria-pressed', String(G.touchCommand));
  $('gestureHint').textContent = G.touchCommand ? 'Режим приказа: тап по земле/врагу.' : G.touchSelect ? 'Режим рамки: протяните по юнитам.' : 'Тап — выбор/приказ · двойной тап + протяжка — рамка';
  document.querySelectorAll('[data-select]').forEach(b => {
    const cat = b.dataset.select;
    const matches = u => cat === 'tank' ? u.def.tankClass : cat === 'inf' ? u.def.cat === 'inf' && u.type !== 'hacker' : cat === 'plane' || cat === 'heli' ? u.def.cat === 'air' && airKind(u.def, u.type) === cat : u.type === cat;
    const units = unitsOf('player').filter(matches);
    b.querySelector('b').textContent = units.length;
    b.classList.toggle('active', units.length > 0 && units.every(u => G.selection.includes(u.id)));
  });
  if (G.hackerMenu) { const u = byId(G.hackerMenu); if (!u || u.dead) closeHackerMenu(); else refreshHackerMenu(); }
}
