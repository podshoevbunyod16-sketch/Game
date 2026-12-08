'use strict';
const assert=require('node:assert/strict');
const {chromium}=require('playwright');
(async()=>{
  const browser=await chromium.launch({headless:true,...(process.env.CHROMIUM_EXECUTABLE_PATH?{executablePath:process.env.CHROMIUM_EXECUTABLE_PATH,args:['--no-sandbox','--disable-dev-shm-usage','--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader']}:{})});
  const errors=[];
  try{
    const context=await browser.newContext({viewport:{width:844,height:390},hasTouch:true,isMobile:true});
    const page=await context.newPage();page.setDefaultTimeout(60000);page.on('pageerror',e=>errors.push(String(e)));
    await page.goto(process.env.RTS_URL||'http://localhost:8000');await page.waitForFunction(()=>G.ready);
    await page.selectOption('#graphicsMode','balanced');await page.click('#startBtn');await page.waitForFunction(()=>RTS3D.active&&RTS3D.assetsReady);
    const points=await page.evaluate(()=>{
      G.sandbox=true;G.ai=null;stopUnits(unitsOf('player'));G.cam.zoom=1;centerOn(1200,1400);
      const units=unitsOf('player').filter(u=>!u.def.harvester);units[0].x=1200;units[0].y=1400;units[1].x=1250;units[1].y=1440;updateFog();RTS3D.render();
      return units.map(u=>({...RTS3D.project(u.x,u.y,20),id:u.id}));
    });
    await page.touchscreen.tap(points[0].x,points[0].y);
    assert(await page.evaluate(id=>G.selection.includes(id),points[0].id),'mobile tap hits 3D infantry');
    await page.evaluate(()=>{setSelection([]);ui.lastTouchDown=null;});
    const x=Math.min(...points.map(p=>p.x))-22,y=Math.min(...points.map(p=>p.y))-22;
    const x2=Math.max(...points.map(p=>p.x))+22,y2=Math.max(...points.map(p=>p.y))+22;
    const cdp=await context.newCDPSession(page);
    let inputTime=Date.now()/1000;
    const touch=(type,px,py)=>cdp.send('Input.dispatchTouchEvent',{type,timestamp:inputTime+=.045,touchPoints:type==='touchEnd'?[]:[{x:px,y:py,id:7}]});
    await touch('touchStart',x,y);await touch('touchEnd',x,y);await touch('touchStart',x,y);await touch('touchMove',x2,y2);await touch('touchEnd',x2,y2);
    assert.equal(await page.evaluate(()=>G.selection.length),2,'mobile double-tap frame selects projected 3D soldiers');
    await page.locator('#view').tap({position:{x:650,y:180}});
    assert.equal(await page.evaluate(()=>G.touchCommand),false,'ordinary touch commits without command-mode button');
    assert(await page.evaluate(()=>playerSelection().filter(e=>e.kind==='unit').every(u=>u.order.kind==='move')), 'selected units receive normal ground-tap movement');
    const lost=await page.evaluate(()=>{const gl=document.getElementById('world3d').getContext('webgl2');const ext=gl.getExtension('WEBGL_lose_context');if(!ext)return false;ext.loseContext();return true;});
    if(lost){await page.waitForFunction(()=>!RTS3D.active&&RTS3D.contextLost);assert.equal(await page.locator('#world3d').evaluate(el=>el.style.display),'none','context loss falls back without losing the simulation');}
    await context.close();
    const local=await browser.newPage({viewport:{width:900,height:700}});local.setDefaultTimeout(60000);local.on('pageerror',e=>errors.push(String(e)));
    await local.goto(new URL('../index.html',`file://${__filename}`).href);await local.waitForFunction(()=>G.ready);
    await local.selectOption('#graphicsMode','balanced');await local.click('#startBtn');await local.waitForFunction(()=>RTS3D.active&&RTS3D.assetsReady);
    assert.equal(await local.evaluate(()=>RTS3D.active),true,'file:// loads 3D engine and embedded models without a server');
    assert.deepEqual(errors,[]);
    console.log('MOBILE 3D OK: touch picking, double-tap selection, commands, context-loss fallback; FILE OK: self-contained WebGL and GLB loading');
  }finally{await browser.close();}
})().catch(e=>{console.error(e);process.exitCode=1});
