'use strict';
// Exercises the packaged HTTPS origin and Android bridge defaults in Chromium.
// This is NOT an Android emulator or physical-device FPS benchmark.
const assert=require('node:assert/strict');
const fs=require('node:fs/promises');
const path=require('node:path');
const {chromium}=require('playwright');
(async()=>{
  const browser=await chromium.launch({headless:true,...(process.env.CHROMIUM_EXECUTABLE_PATH?{executablePath:process.env.CHROMIUM_EXECUTABLE_PATH,args:['--no-sandbox','--disable-dev-shm-usage']}:{} )});
  const errors=[];
  try{
    for(const viewport of [{width:760,height:360},{width:844,height:390},{width:1520,height:720}]){
      const context=await browser.newContext({viewport,deviceScaleFactor:2,hasTouch:true,isMobile:true,serviceWorkers:'block'});
      await context.addInitScript(()=>{window.nativeCallCount=0;window.AndroidRTS={isAvailable:()=>true,separate:()=>{window.nativeCallCount++;throw Error('Unexpected synchronous JNI call');}};});
      const root=path.resolve(__dirname,'..');
      await context.route('**/*',async route=>{
        const url=new URL(route.request().url());
        if(url.origin!=='https://appassets.androidplatform.net'||!url.pathname.startsWith('/assets/game/')){await route.abort();return;}
        const file=path.resolve(root,decodeURIComponent(url.pathname.slice('/assets/game/'.length)));
        if(!file.startsWith(root+path.sep)){await route.abort();return;}
        try{
          const ext=path.extname(file),types={'.html':'text/html','.js':'application/javascript','.css':'text/css','.svg':'image/svg+xml','.png':'image/png','.json':'application/json','.webmanifest':'application/manifest+json'};
          await route.fulfill({status:200,body:await fs.readFile(file),contentType:types[ext]||'text/plain'});
        }catch{await route.fulfill({status:404,body:'Not found'});}
      });
      const page=await context.newPage();page.setDefaultTimeout(60000);page.on('pageerror',e=>errors.push(String(e)));
      await page.goto('https://appassets.androidplatform.net/assets/game/index.html');await page.waitForFunction(()=>G.ready);
      assert.deepEqual(await page.evaluate(()=>[G.androidHost,G.frameLimit,G.maxDpr,RTSNative.enabled]),[true,30,1.5,false]);
      await page.click('#startBtn');await page.waitForFunction(()=>RTSRenderStats.modelDraws>0);
      assert.equal(await page.locator('#tacticalDock').boundingBox(),null,'no horizontal panel, no hit-test rectangle');
      assert.equal(await page.evaluate(()=>document.elementFromPoint(innerWidth*.7,innerHeight*.77)?.id),'view','former bar does not block orders');
      assert(await page.evaluate(()=>RTSModelCache.bytes<=32*1024*1024),'default decoded-model budget is bounded');
      await page.click('#tbSelectAll');
      const dock=await page.locator('#tacticalDock').boundingBox();assert(dock.width<=480&&dock.x>=0&&dock.x+dock.width<=viewport.width,'ВСЕ opens a bounded panel');
      assert(await page.locator('[data-select="tank"]').isVisible());
      await page.click('#tbSelectAll');assert.equal(await page.locator('#tacticalDock').boundingBox(),null,'ВСЕ closes the panel too');
      const cached=await page.evaluate(()=>{
        G.running=false;G.paused=false;renderFrame();const before=RTSRenderStats.fogBuilds;
        for(let i=0;i<6;i++)renderFrame();
        const unchanged=before===RTSRenderStats.fogBuilds;G.fogSeenVersion++;renderFrame();
        return {unchanged,changed:RTSRenderStats.fogBuilds===before+1,decals:G.decals.width*G.decals.height*4,webgl:!!document.getElementById('world3d')};
      });
      assert(cached.unchanged&&cached.changed,'fog is cached, invalidated by exploration only');
      assert.equal(cached.decals,3200*2560,'decal bitmap uses one quarter of previous pixel memory');assert(!cached.webgl,'no runtime WebGL context');
      await page.evaluate(()=>{G.running=true;G.paused=true;});
      await page.waitForFunction(()=>!document.getElementById('resumeGame').hidden);await page.click('#resumeGame');
      assert.equal(await page.evaluate(()=>G.paused),false,'phone can resume without a hardware keyboard');
      const pick=await page.evaluate(()=>{
        G.running=false;G.paused=false;stopUnits(unitsOf('player'));setSelection([]);
        const u=unitsOf('player').find(e=>e.type==='rifle');u.x=1200;u.y=1500;G.cam.zoom=1.4;centerOn(u.x,u.y);renderFrame();
        const bounds=bakedModelBounds(u);return {id:u.id,x:(u.x-G.cam.x)*G.cam.zoom,y:((bounds?bounds.y+bounds.h*.3:u.y)-G.cam.y)*G.cam.zoom};
      });
      await page.evaluate(()=>{G.running=true;});await page.touchscreen.tap(pick.x,pick.y);
      assert(await page.evaluate(id=>G.selection.includes(id),pick.id),'tap on the displayed upper body selects the baked soldier');
      await page.evaluate(()=>{G.credits.player=100000;for(let i=0;i<40;i++)spawnUnit('tank','player',1500+i,1500);});
      await page.waitForFunction(()=>G.time>.2);assert.equal(await page.evaluate(()=>window.nativeCallCount),0,'JNI never blocks frames by default');
      if(process.env.RTS_SCREENSHOT&&viewport.width===844){
        await page.evaluate(()=>{G.running=false;G.paused=false;G.fogSeen.fill(1);G.fogSeenVersion++;G.cam.zoom=1.5;const tank=spawnUnit('tank','player',1100,1900);spawnUnit('heavy_tank','player',1190,1900);spawnUnit('shock_tank','player',1280,1900);centerOn(1190,1880);renderFrame();});
        await page.waitForFunction(()=>[...MODEL_IMAGES.values()].every(i=>i._ok||i._bad));await page.evaluate(()=>renderFrame());
        await page.screenshot({path:process.env.RTS_SCREENSHOT});
      }
      await context.close();
    }
    assert.deepEqual(errors,[]);console.log('ANDROID HOST OK: 3 touch sizes/DPR2, truly hidden HUD, ВСЕ toggle, model atlases, cached fog, 4x smaller decals, pause recovery, JNI opt-in');
  }finally{await browser.close();}
})().catch(e=>{console.error(e);process.exitCode=1;});
