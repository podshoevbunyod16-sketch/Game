'use strict';
// Reproduces the phone HUD/weapon/fog issues reported in the 4.0.0 APK.
const assert = require('node:assert/strict');
const {chromium} = require('playwright');
(async () => {
  const browser = await chromium.launch({headless:true, ...(process.env.CHROMIUM_EXECUTABLE_PATH ? {
    executablePath:process.env.CHROMIUM_EXECUTABLE_PATH,
    args:['--no-sandbox','--disable-dev-shm-usage','--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader']
  } : {})});
  const errors=[];
  try {
    for (const viewport of [{width:844,height:390},{width:1520,height:720}]) {
      const context=await browser.newContext({viewport,hasTouch:true,isMobile:true});
      const page=await context.newPage();page.setDefaultTimeout(60000);
      page.on('pageerror',e=>errors.push(String(e)));
      await page.goto(process.env.RTS_URL||'http://localhost:8000');await page.waitForFunction(()=>G.ready);
      assert.equal(await page.inputValue('#graphicsMode'),'balanced','phone defaults to shadow-free rendering');
      await page.click('#startBtn');await page.waitForFunction(()=>RTS3D.active&&RTS3D.assetsReady);
      const dock=await page.locator('#tacticalDock').boundingBox();
      assert(dock.height<=42&&dock.width<240,'collapsed phone dock does not obscure the battlefield');
      const hit=await page.evaluate(()=>document.elementFromPoint(innerWidth*.5,innerHeight*.65).id);
      assert.equal(hit,'view','former black-panel region receives gameplay input');
      await page.click('#btnDockToggle');
      assert.equal(await page.getAttribute('#btnDockToggle','aria-expanded'),'true');
      assert(await page.locator('[data-select="tank"]').isVisible(),'category controls remain available on demand');
      await page.click('#btnDockToggle');
      assert.equal(await page.getAttribute('#btnDockToggle','aria-expanded'),'false');
      const results=await page.evaluate(()=>{
        G.running=false;G.paused=false;G.sandbox=true;G.ai=null;G.particles=[];G.projectiles=[];G.shockArcs=[];
        G.fogSeen.fill(1);G.fogSeenVersion++;G.cam.zoom=1;centerOn(1400,1500);
        const target=spawnUnit('heavy_tank','enemy',1550,1500);target.hp=10000;target.maxHp=10000;
        for(const [i,type]of ['rifle','tank','rocket_tank','plane','flame_tank','artillery'].entries()){
          const shooter=spawnUnit(type,'player',1250,1400+i*35);
          spawnProjectile(shooter,target,shooter.x,shooter.y);
        }
        updateProjectiles(.05);RTS3D.render();
        const kinds=[...RTS3D.metrics.projectileKinds];
        const tower=spawnBuilding('shock_tower','player',1350,1600);tower.aimId=target.id;
        tower.turret=Math.atan2(target.y-tower.cy,target.x-tower.cx);tower.cooldown=0;
        const hp=target.hp;updateBuildings(.01);RTS3D.render();
        const automaticShock=target.hp<hp&&G.shockArcs.length>0&&!G.projectiles.some(p=>p.shooter===tower.id);
        const geometryCount=RTS3D.metrics.geometries;
        for(let i=0;i<12;i++)RTS3D.render();
        const stableBuffers=geometryCount===RTS3D.metrics.geometries;
        const uploads=RTS3D.metrics.fogUploads;RTS3D.render();RTS3D.render();
        const noRedundantFog=uploads===RTS3D.metrics.fogUploads;
        G.fogSeen[0]=0;G.fogSeenVersion++;RTS3D.render();
        return {kinds,automaticShock,stableBuffers,noRedundantFog,smooth:RTS3D.fogSmooth,updatedFog:RTS3D.metrics.fogUploads===uploads+1,reason:RTS3D.failedReason};
      });
      for(const kind of ['bullet','shell','rocket','bomb','flame','exhaust'])assert(results.kinds.includes(kind),`dedicated 3D ${kind} representation`);
      assert(results.automaticShock,'actual automatic Tesla path produces lightning, not shells');
      assert(results.stableBuffers,'active lightning reuses geometry rather than allocating every frame');
      assert(results.smooth&&results.noRedundantFog&&results.updatedFog,'smooth persistent fog uploads only when exploration changes');
      assert.equal(results.reason,'');
      if(process.env.RTS_SCREENSHOT&&viewport.width===844){
        await page.evaluate(()=>{G.running=false;G.paused=false;G.fogSeen.fill(0);G.fogSeenVersion++;updateFog();RTS3D.render();});
        await page.screenshot({path:process.env.RTS_SCREENSHOT,timeout:60000});
      }
      await context.close();
    }
    assert.deepEqual(errors,[]);
    console.log('REGRESSIONS OK: compact touch HUD at 2 sizes, no input shield, distinct weapons, automatic Tesla arcs, stable beam buffers, cached smooth fog');
  } finally {await browser.close();}
})().catch(error=>{console.error(error);process.exitCode=1;});
