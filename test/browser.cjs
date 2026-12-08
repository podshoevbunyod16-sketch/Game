'use strict';
// Optional integration suite: start the static server before running.
const assert = require('node:assert/strict');
const { chromium } = require('playwright');
const baseURL = process.env.RTS_URL || 'http://localhost:8000';
(async () => {
  const browser = await chromium.launch({
    headless: true,
    ...(process.env.CHROMIUM_EXECUTABLE_PATH ? { executablePath: process.env.CHROMIUM_EXECUTABLE_PATH, args: ['--no-sandbox', '--disable-dev-shm-usage', '--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader'] } : {})
  });
  const errors = [];
  function observe(page) { page.on('pageerror', error => errors.push(String(error))); page.setDefaultTimeout(15000); }
  try {
    const context = await browser.newContext({ viewport: { width: 1440, height: 1000 } });
    const page = await context.newPage(); observe(page);
    await page.goto(baseURL); await page.waitForFunction(() => G.ready);
    assert.equal(await page.locator('#generalCards button').count(), 4);
    await page.locator('#generalCards button').nth(2).click();
    await page.selectOption('#enemySelect', 'air'); await page.selectOption('#mapSelect', 'frontier');
    await page.selectOption('#graphicsMode', 'classic');
    await page.click('#startBtn');
    assert.deepEqual(await page.evaluate(() => [G.running, G.general, G.enemyGeneral, G.map]), [true, 'cyber', 'air', 'frontier']);
    await page.click('[data-tab="tech"]');
    assert.equal(await page.locator('[data-tech]').count(), 8);
    await page.evaluate(() => { G.credits.player = 100000; spawnBuilding('armory', 'player', 64, 700); updateResearchButtons(); });
    await page.click('[data-tech="armor"]');
    assert.equal(await page.evaluate(() => G.researchQueue.player.key), 'armor');
    await page.evaluate(() => { const u = spawnUnit('hacker', 'player', 1000, 1800); openHackerMenu(u); });
    await page.click('#hackerUpgrade');
    assert.match(await page.locator('#hackerMenuSub').innerText(), /Ур\. 2\/30/);
    await page.click('#hackerClose');
    await page.waitForFunction(() => document.getElementById('offlineStatus').textContent.includes('готова'));
    await context.setOffline(true);
    await page.reload(); await page.waitForFunction(() => G.ready);
    assert.equal(await page.locator('#generalCards button').count(), 4, 'full app loads without network');
    await context.close();

    const mobile = await browser.newContext({ viewport: { width: 844, height: 390 }, hasTouch: true, isMobile: true });
    const phone = await mobile.newPage(); observe(phone);
    await phone.goto(baseURL); await phone.waitForFunction(() => G.ready);
    await phone.selectOption('#graphicsMode', 'classic');
    await phone.locator('#startBtn').scrollIntoViewIfNeeded(); await phone.click('#startBtn');
    await phone.waitForFunction(() => G.running);
    const dock = await phone.locator('#tacticalDock').boundingBox();
    assert(dock.x >= 0 && dock.y >= 0 && dock.x + dock.width <= 844 && dock.y + dock.height <= 390, 'mobile dock fits viewport');
    assert(dock.height < 45 && dock.width < 240, 'mobile dock starts compact, not a battlefield-blocking panel');
    await phone.click('#btnDockToggle');
    await phone.click('[data-select="inf"]'); await phone.click('#btnCommandMode');
    // Explicitly choose clear ground, not an own building under the camera centre.
    const clickPoint = await phone.evaluate(() => {
      for (let y = 110; y <= 210; y += 20) for (let x = 60; x < 800; x += 20) {
        const w = screenToWorld(x, y);
        if (!entityAt(w.x, w.y, null) && !isBlockedWorld(w.x, w.y)) return { x, y };
      }
      throw Error('No free point');
    });
    await phone.locator('#view').tap({ position: clickPoint });
    assert.equal(await phone.evaluate(() => G.touchCommand), false, 'one-shot command exits after tap');
    // Test real touch pointer handlers using deterministic troop placement.
    await phone.evaluate(() => {
      stopUnits(unitsOf('player')); G.cam = { x: 0, y: 1500, zoom: 0.8 };
      const u = unitsOf('player').find(u => u.type === 'rifle'); u.x = 500; u.y = 1700;
      const m = unitsOf('player').find(u => u.type === 'mg'); m.x = 560; m.y = 1740;
      setSelection([]); ui.lastTouchDown = null;
    });
    const cdp = await mobile.newCDPSession(phone);
    // Test gesture timing, not host-runner speed between CDP requests.
    let inputTime = Date.now() / 1000;
    const touch = (type, x, y) => cdp.send('Input.dispatchTouchEvent', { type, timestamp: inputTime += .045, touchPoints: type === 'touchEnd' ? [] : [{ x, y, id: 99 }] });
    await touch('touchStart', 350, 100); await touch('touchEnd', 350, 100);
    await touch('touchStart', 350, 100); await touch('touchMove', 480, 220);
    await touch('touchEnd', 480, 220);
    assert.equal(await phone.evaluate(() => G.selection.length), 2, 'double-tap drag selects two enclosed units');
    await mobile.close();
    assert.deepEqual(errors, [], 'no uncaught browser exceptions');
    console.log('BROWSER OK: desktop menu, doctrines/maps, research UI, hacker upgrades, offline reload, mobile commands and double-tap selection');
  } finally { await browser.close(); }
})().catch(error => { console.error(error); process.exitCode = 1; });
