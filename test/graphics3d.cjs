'use strict';
const assert = require('node:assert/strict');
const { chromium } = require('playwright');
(async () => {
  const browser = await chromium.launch({ headless: true, ...(process.env.CHROMIUM_EXECUTABLE_PATH ? { executablePath: process.env.CHROMIUM_EXECUTABLE_PATH, args: ['--no-sandbox', '--disable-dev-shm-usage', '--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader'] } : {}) });
  const errors = [], consoleErrors = [], external = [];
  try {
    const context = await browser.newContext({ viewport: { width: 1440, height: 1000 } });
    const page = await context.newPage(); page.setDefaultTimeout(60000);
    page.on('pageerror', error => errors.push(String(error)));
    page.on('console', message => { if (message.type() === 'error') consoleErrors.push(message.text() + ' @ ' + message.location().url); });
    const url = process.env.RTS_URL || 'http://localhost:8000';
    page.on('request', request => { if (/^https?:/.test(request.url()) && new URL(request.url()).origin !== new URL(url).origin) external.push(request.url()); });
    await page.goto(url); await page.waitForFunction(() => G.ready);
    await page.click('#showroomBtn');
    await page.waitForFunction(() => RTS3D.active && RTS3D.assetsReady);
    assert.equal(await page.locator('#world3d').count(), 1);
    assert(await page.evaluate(() => RTS3D.materialMapsReady && RTS3D.environmentReady), 'local PBR maps and reflection environment ready');
    for (const key of ['overcast','sunset','day']) { await page.evaluate(key => { RTS3D.setLighting(key);RTS3D.render(); },key);assert.equal(await page.evaluate(() => RTS3D.lighting),key); }
    assert(await page.evaluate(() => RTS3D.metrics.triangles > 1000));
    const point = await page.evaluate(() => { const u = unitsOf('player').find(e => e.type === 'tank'); return { ...RTS3D.project(u.x, u.y, 25), id: u.id }; });
    await page.mouse.click(point.x, point.y);
    assert(await page.evaluate(id => G.selection.includes(id), point.id), 'ray picking selects actual tank mesh');
    assert(await page.evaluate(() => RTS3D.inspectSelection()), 'selected 3D model can be inspected');
    await page.evaluate(() => { G.cam.zoom=1.35;centerOn(1200,1830); });
    const projection = await page.evaluate(() => {
      const results = [];
      for (const angle of [38, 58, 78]) {
        RTS3D.angle = angle; RTS3D.render();
        const p = RTS3D.project(1200, 1800, 0), w = screenToWorld(p.x, p.y);
        results.push(Math.hypot(w.x - 1200, w.y - 1800));
      }
      RTS3D.angle = 58;
      const before = screenToWorld(650, 400); zoomAt(650, 400, 1.2); const after = screenToWorld(650, 400);
      results.push(Math.hypot(before.x - after.x, before.y - after.y));
      return results;
    });
    assert(projection.every(error => error < 0.01), 'projection, ground ray and cursor-anchored zoom agree');
    const plane = await page.evaluate(() => { const u = unitsOf('player').find(e => e.type === 'plane'); centerOn(u.x, u.y); RTS3D.render(); return {...RTS3D.project(u.x, u.y, u.def.alt), id:u.id}; });
    await page.mouse.click(plane.x, plane.y);
    assert(await page.evaluate(id => G.selection.includes(id), plane.id), 'aircraft can be selected at its rendered altitude');
    await page.evaluate(() => {
      G.credits.player = 100000;
      Object.keys(BUILD_DEFS).forEach((type, i) => spawnBuilding(type, 'player', 100 + (i % 6) * 480, 100 + Math.floor(i / 6) * 450));
      Object.keys(UNIT_DEFS).forEach((type, i) => spawnUnit(type, 'player', 200 + i * 75, 1450));
      updateFog(); RTS3D.render();
      G.placing='turret';G.mouse.wx=1600;G.mouse.wy=1500;RTS3D.render();G.placing=null;
      G.nukeClouds.push({x:1600,y:1500,t:8,max:10,size:1.4});RTS3D.render();
    });
    assert.equal(await page.evaluate(() => RTS3D.failedReason), '', 'all unit/building types, placement and nuke effects render');
    await page.click('#btnGraphics');
    assert.equal(await page.evaluate(() => RTS3D.active), false, 'classic fallback can be chosen during game');
    await page.click('#btnGraphics'); await page.waitForFunction(() => RTS3D.active);
    for (let i = 0; i < 2; i++) {
      await page.evaluate(() => { startGame('normal'); G.sandbox=true; RTS3D.render(); });
      assert.equal(await page.evaluate(() => RTS3D.metrics.models), 21, 'restart removes old GPU entity records');
    }
    await page.waitForFunction(() => document.getElementById('offlineStatus').textContent.includes('готова'));
    await context.setOffline(true); await page.reload(); await page.waitForFunction(() => G.ready);
    await page.click('#showroomBtn'); await page.waitForFunction(() => RTS3D.active && RTS3D.assetsReady);
    assert(await page.evaluate(() => RTS3D.metrics.triangles > 1000), '3D and embedded GLBs work after offline reload');
    if (process.env.RTS_SCREENSHOT) { await page.evaluate(() => { G.running=false; RTS3D.render(); }); await page.screenshot({ path: process.env.RTS_SCREENSHOT, timeout: 60000 }); }
    assert.deepEqual(external, [], 'no CDN or remote model dependencies');
    assert.deepEqual(consoleErrors, [], 'no WebGL/shader/geometry errors');
    assert.deepEqual(errors, [], 'no browser exceptions');
    console.log('3D OK: local CC0 GLBs, all models, ray picking, airborne picking, zoom/angle projection, fallback, restart cleanup and offline WebGL');
  } finally { await browser.close(); }
})().catch(error => { console.error(error); process.exitCode = 1; });
