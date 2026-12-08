'use strict';
const CACHE = 'sandstorm-ops-v4.0.1-touch-weapons-r2';
const FILES = ['./', './index.html', './style.css', './manifest.webmanifest', './icon.svg', './js/core.js', './js/operations.js', './js/terrain.js', './js/entities.js', './js/ai.js', './js/render.js', './js/main.js', './js/offline.js', './js/native.js', './js/renderer3d.bundle.js', './js/renderer3d.bundle.js.LEGAL.txt', './licenses/Three-MIT.txt', './licenses/Kenney-CC0.txt', './assets/models/sources.json', './assets/materials/sources.json', './licenses/ambientCG-CC0.txt'];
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
