'use strict';
const CACHE = 'sandstorm-ops-v4.2.0-generals-r1';
const FILES = ['./', './index.html', './style.css', './manifest.webmanifest', './icon.svg',
  './js/core.js', './js/operations.js', './js/terrain.js', './js/entities.js', './js/ai.js', './js/render.js', './js/main.js', './js/offline.js', './js/renderer3d.bundle.js',
  './assets/sprites/tank.svg','./assets/sprites/heavy_tank.svg','./assets/sprites/light_tank.svg','./assets/sprites/artillery.svg','./assets/sprites/rocket_tank.svg','./assets/sprites/scout.svg','./assets/sprites/harvester.svg','./assets/sprites/flame_tank.svg','./assets/sprites/shock_tank.svg','./assets/sprites/rail_tank.svg','./assets/sprites/siege_tank.svg','./assets/sprites/aa_tank.svg',
  './assets/sprites/infantry.svg','./assets/sprites/mg.svg','./assets/sprites/rpg.svg','./assets/sprites/sniper.svg','./assets/sprites/hacker.svg','./assets/sprites/heli.svg','./assets/sprites/plane.svg',
  './assets/sprites/command.svg','./assets/sprites/power.svg','./assets/sprites/barracks.svg','./assets/sprites/factory.svg','./assets/sprites/turret.svg','./assets/sprites/supply.svg','./assets/sprites/armory.svg','./assets/sprites/nuke.svg','./assets/sprites/repair.svg','./assets/sprites/gun_tower.svg','./assets/sprites/rocket_tower.svg','./assets/sprites/shock_tower.svg',
  './assets/sprites/ore.svg','./assets/sprites/rock.svg',
  './assets/generals/vector.svg','./assets/generals/bastion.svg','./assets/generals/impulse.svg','./assets/generals/stratos.svg'
];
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
