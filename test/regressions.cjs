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
    assert.equal(await page.locator('#tacticalDock').boundingBox(),null,'closed army panel has no box');
    const hit=await page.evaluate(()=>document.elementFromPoint(innerWidth*.5,innerHeight*.72)?.id);
    assert.equal(hit,'view','former horizontal panel area receives gameplay input');
    await page.click('#tbSelectAll');
    assert(await page.locator('[data-select="tank"]').isVisible(),'ВСЕ opens category controls');
    await page.click('#btnDockToggle');
    assert.equal(await page.locator('#tacticalDock').boundingBox(),null,'closing removes all panel hit testing');
    const state = await page.evaluate(()=>{
      G.running=false;G.paused=false;G.ai=null;G.particles=[];G.projectiles=[];G.shockArcs=[];
      const target=spawnUnit('heavy_tank','enemy',1550,1500);target.hp=10000;target.maxHp=10000;
      const shooters=['rifle','tank','rocket_tank','plane','flame_tank','artillery'].map((type,i)=>{
        const shooter=spawnUnit(type,'player',1250,1400+i*35);
        spawnProjectile(shooter,target,shooter.x,shooter.y);
        return {type,id:shooter.id};
      });
      updateProjectiles(.05);
      const projectiles=shooters.map(shooter=>{
        const shots=G.projectiles.filter(p=>p.shooter===shooter.id);
        return {type:shooter.type,count:shots.length,kind:shots[0]?.kind,visual:shots[0]?.visual,weapon:shots[0]?.weapon};
      });
      const tower=spawnBuilding('shock_tower','player',1350,1600);tower.aimId=target.id;
      tower.turret=Math.atan2(target.y-tower.cy,target.x-tower.cx);tower.cooldown=0;
      const hp=target.hp;updateBuildings(.01);
      return {projectiles,shock:target.hp<hp,arcs:G.shockArcs.length};
    });
    // `kind` drives flight/impact; `visual` identifies the presentation. Aircraft
    // use shell damage with a bomb visual, not a separate ballistic kind "bomb".
    const expected=[
      {type:'rifle',count:1,kind:'bullet',visual:'bullet',weapon:'bullet'},
      {type:'tank',count:1,kind:'shell',visual:'shell',weapon:'shell'},
      {type:'rocket_tank',count:1,kind:'rocket',visual:'rocket',weapon:'rocket'},
      {type:'plane',count:1,kind:'shell',visual:'bomb',weapon:'shell'},
      {type:'flame_tank',count:1,kind:'flame',visual:'flame',weapon:'shell'},
      {type:'artillery',count:1,kind:'shell',visual:'artillery',weapon:'shell'}
    ];
    assert.deepEqual(state.projectiles,expected,'each unit preserves its flight, visual and damage types after updating');
    assert(state.shock && state.arcs>0,'shock tower works');
    await context.close();
    assert.deepEqual(errors,[]);
    console.log('REGRESSIONS OK: compact HUD, no 3D UI, battlefield input, weapon projectiles, shock tower');
  } finally {await browser.close();}
})().catch(error=>{console.error(error);process.exitCode=1;});
