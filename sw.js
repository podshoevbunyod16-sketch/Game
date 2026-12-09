'use strict';
const CACHE = 'sandstorm-ops-v4.2.0-model-atlas-r1';
const FILES = ['./', './index.html', './style.css', './manifest.webmanifest', './icon.svg',
  './js/core.js', './js/operations.js', './js/terrain.js', './js/entities.js', './js/ai.js', './js/render.js', './js/main.js', './js/offline.js', './js/native.js',
  './assets/sprites/tank.svg','./assets/sprites/heavy_tank.svg','./assets/sprites/light_tank.svg','./assets/sprites/artillery.svg','./assets/sprites/rocket_tank.svg','./assets/sprites/scout.svg','./assets/sprites/harvester.svg','./assets/sprites/flame_tank.svg','./assets/sprites/shock_tank.svg','./assets/sprites/rail_tank.svg','./assets/sprites/siege_tank.svg','./assets/sprites/aa_tank.svg',
  './assets/sprites/infantry.svg','./assets/sprites/mg.svg','./assets/sprites/rpg.svg','./assets/sprites/sniper.svg','./assets/sprites/hacker.svg','./assets/sprites/heli.svg','./assets/sprites/plane.svg',
  './assets/sprites/command.svg','./assets/sprites/power.svg','./assets/sprites/barracks.svg','./assets/sprites/factory.svg','./assets/sprites/turret.svg','./assets/sprites/supply.svg','./assets/sprites/armory.svg','./assets/sprites/nuke.svg','./assets/sprites/repair.svg','./assets/sprites/gun_tower.svg','./assets/sprites/rocket_tower.svg','./assets/sprites/shock_tower.svg',
  './assets/sprites/ore.svg','./assets/sprites/rock.svg'
,
  './js/hd-catalog.js','./assets/hd/catalog.json','./assets/models/sources.json','./assets/materials/sources.json','./licenses/Kenney-CC0.txt','./licenses/ambientCG-CC0.txt','./licenses/Three-MIT.txt','./assets/hd/aa_tank-enemy.png','./assets/hd/aa_tank-player.png','./assets/hd/armory-enemy.png','./assets/hd/armory-player.png','./assets/hd/artillery-enemy.png','./assets/hd/artillery-player.png','./assets/hd/barracks-enemy.png','./assets/hd/barracks-player.png','./assets/hd/command-enemy.png','./assets/hd/command-player.png','./assets/hd/factory-enemy.png','./assets/hd/factory-player.png','./assets/hd/flame_tank-enemy.png','./assets/hd/flame_tank-player.png','./assets/hd/gun_tower-enemy.png','./assets/hd/gun_tower-player.png','./assets/hd/hacker-enemy.png','./assets/hd/hacker-player.png','./assets/hd/harvester-enemy.png','./assets/hd/harvester-player.png','./assets/hd/heavy_tank-enemy.png','./assets/hd/heavy_tank-player.png','./assets/hd/heli-enemy.png','./assets/hd/heli-player.png','./assets/hd/light_tank-enemy.png','./assets/hd/light_tank-player.png','./assets/hd/mg-enemy.png','./assets/hd/mg-player.png','./assets/hd/nuke-enemy.png','./assets/hd/nuke-player.png','./assets/hd/plane-enemy.png','./assets/hd/plane-player.png','./assets/hd/power-enemy.png','./assets/hd/power-player.png','./assets/hd/rail_tank-enemy.png','./assets/hd/rail_tank-player.png','./assets/hd/repair-enemy.png','./assets/hd/repair-player.png','./assets/hd/rifle-enemy.png','./assets/hd/rifle-player.png','./assets/hd/rocket_tank-enemy.png','./assets/hd/rocket_tank-player.png','./assets/hd/rocket_tower-enemy.png','./assets/hd/rocket_tower-player.png','./assets/hd/rpg-enemy.png','./assets/hd/rpg-player.png','./assets/hd/scout-enemy.png','./assets/hd/scout-player.png','./assets/hd/shock_tank-enemy.png','./assets/hd/shock_tank-player.png','./assets/hd/shock_tower-enemy.png','./assets/hd/shock_tower-player.png','./assets/hd/siege_tank-enemy.png','./assets/hd/siege_tank-player.png','./assets/hd/sniper-enemy.png','./assets/hd/sniper-player.png','./assets/hd/supply-enemy.png','./assets/hd/supply-player.png','./assets/hd/tank-enemy.png','./assets/hd/tank-player.png','./assets/hd/turret-enemy.png','./assets/hd/turret-player.png'];
self.addEventListener('install', event => {
  event.waitUntil(caches.open(CACHE).then(cache => cache.addAll(FILES)).then(() => self.skipWaiting()));
});
self.addEventListener('activate', event => {
  event.waitUntil(caches.keys().then(keys => Promise.all(keys.filter(key => key.startsWith('sandstorm-ops-') && key !== CACHE).map(key => caches.delete(key)))).then(() => self.clients.claim()));
});
self.addEventListener('message', event => {
  if (event.data !== 'check-offline' || !event.ports[0]) return;
  event.waitUntil(caches.open(CACHE).then(async cache => {
    const entries = await Promise.all(FILES.map(file => cache.match(file)));
    event.ports[0].postMessage(entries.every(Boolean) ? 'offline-ready' : 'incomplete');
  }));
});
self.addEventListener('fetch', event => {
  if (event.request.method !== 'GET' || new URL(event.request.url).origin !== self.location.origin) return;
  event.respondWith(caches.open(CACHE).then(async cache => (await cache.match(event.request, { ignoreSearch: true })) || fetch(event.request)));
});
