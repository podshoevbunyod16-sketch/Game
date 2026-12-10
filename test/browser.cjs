'use strict';
const assert = require('node:assert/strict');
const { chromium } = require('playwright');
const baseURL = process.env.RTS_URL || 'http://localhost:8000';
(async () => {
  const browser = await chromium.launch({
    headless: true,
    ...(process.env.CHROMIUM_EXECUTABLE_PATH ? { executablePath: process.env.CHROMIUM_EXECUTABLE_PATH, args: ['--no-sandbox', '--disable-dev-shm-usage'] } : {})
  });
  const errors = [];
  function observe(page) { page.on('pageerror', error => errors.push(String(error))); page.setDefaultTimeout(20000); }
  try {
    const context = await browser.newContext({ viewport: { width: 1440, height: 1000 } });
    const page = await context.newPage(); observe(page);
    await page.goto(baseURL); await page.waitForFunction(() => G.ready);
    assert.equal(await page.locator('#generalCards button').count(), 4);
    assert.equal(await page.locator('#generalCards img.general-portrait').count(), 4, 'general portraits render');
    await page.locator('#generalCards button').nth(2).click();
    await page.selectOption('#enemySelect', 'air'); await page.selectOption('#formatSelect', '3v2'); await page.selectOption('#mapSelect', 'frontier');
    await page.click('#startBtn');
    assert.deepEqual(await page.evaluate(() => [G.running, G.general, G.enemyGeneral, G.format, G.map]), [true, 'cyber', 'air', '3v2', 'frontier']);
    assert.equal(await page.evaluate(() => MAPS[G.map].biome), 'frontier', 'map has its own biome');
    assert.equal(await page.evaluate(() => G.reinforce.player > 0), true, 'format schedules reinforcement waves');
    await page.click('[data-tab="tech"]');
    assert.equal(await page.locator('[data-tech]').count(), 9, 'eight shared plus one signature technology');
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
    await phone.locator('#startBtn').scrollIntoViewIfNeeded(); await phone.click('#startBtn');
    await phone.waitForFunction(() => G.running);
    const dock = await phone.locator('#tacticalDock').boundingBox();
    assert(dock && dock.x >= 0 && dock.y >= 0 && dock.x + dock.width <= 844 && dock.y + dock.height <= 390, 'mobile dock fits viewport');
    await phone.click('#btnDockToggle');
    await phone.click('[data-select="inf"]'); await phone.click('#btnCommandMode');
    const clickPoint = await phone.evaluate(() => {
      for (let y = 110; y <= 210; y += 20) for (let x = 60; x < 800; x += 20) {
        const w = screenToWorld(x, y);
        if (!entityAt(w.x, w.y, null) && !isBlockedWorld(w.x, w.y)) return { x, y };
      }
      return { x: 700, y: 180 };
    });
    await phone.locator('#view').tap({ position: clickPoint });
    assert.equal(await phone.evaluate(() => G.touchCommand), false, 'one-shot command exits after tap');
    await mobile.close();
    assert.deepEqual(errors, [], 'no uncaught browser exceptions');
    console.log('BROWSER OK');
  } finally { await browser.close(); }
})().catch(error => { console.error(error); process.exitCode = 1; });
