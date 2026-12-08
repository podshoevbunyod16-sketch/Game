'use strict';
const assert = require('node:assert/strict');
const {chromium} = require('playwright');
(async () => {
  const browser = await chromium.launch({headless:true, ...(process.env.CHROMIUM_EXECUTABLE_PATH ? {
    executablePath:process.env.CHROMIUM_EXECUTABLE_PATH,
    args:['--no-sandbox','--disable-dev-shm-usage']
  } : {})});
  const errors=[];
  try {
    const context=await browser.newContext({viewport:{width:844,height:390},hasTouch:true,isMobile:true});
    const page=await context.newPage();page.setDefaultTimeout(60000);
    page.on('pageerror',e=>errors.push(String(e)));
    await page.goto(process.env.RTS_URL||'http://localhost:8000');await page.waitForFunction(()=>G.ready);
    assert.equal(await page.locator('#graphicsMode').count(),0,'no 3d graphics selector');
    await page.click('#startBtn');await page.waitForFunction(()=>G.running);
    const dock=await page.locator('#tacticalDock').boundingBox();
    assert(dock && dock.height <= 70 && dock.width < 500,'compact dock');
    const hit=await page.evaluate(()=>{const el=document.elementFromPoint(innerWidth*.5,innerHeight*.58); return el ? el.id : '';});
    assert.equal(hit,'view','battlefield receives input');
    await page.click('#btnDockToggle');
    assert(await page.locator('[data-select="tank"]').isVisible(),'category controls available');
    const state = await page.evaluate(()=>{
      G.running=false;G.paused=false;G.ai=null;G.particles=[];G.projectiles=[];G.shockArcs=[];
      const target=spawnUnit('heavy_tank','enemy',1550,1500);target.hp=10000;target.maxHp=10000;
      for(const [i,type] of ['rifle','tank','rocket_tank','plane','flame_tank','artillery'].entries()){
        const shooter=spawnUnit(type,'player',1250,1400+i*35);
        spawnProjectile(shooter,target,shooter.x,shooter.y);
      }
      updateProjectiles(.05);
      const kinds=[...new Set(G.projectiles.map(p=>p.kind))];
      const tower=spawnBuilding('shock_tower','player',1350,1600);tower.aimId=target.id;
      tower.turret=Math.atan2(target.y-tower.cy,target.x-tower.cx);tower.cooldown=0;
      const hp=target.hp;updateBuildings(.01);
      return {kinds,shock:target.hp<hp,arcs:G.shockArcs.length};
    });
    for(const kind of ['bullet','shell','rocket','bomb','flame']) assert(state.kinds.includes(kind), 'projectile kind '+kind);
    assert(state.shock && state.arcs>0,'shock tower works');
    await context.close();
    assert.deepEqual(errors,[]);
    console.log('REGRESSIONS OK: compact HUD, no 3D UI, battlefield input, weapon projectiles, shock tower');
  } finally {await browser.close();}
})().catch(error=>{console.error(error);process.exitCode=1;});
