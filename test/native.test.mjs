import assert from 'node:assert/strict';
import { mkdtempSync, rmSync, readFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import path from 'node:path';
import { spawnSync } from 'node:child_process';
import vm from 'node:vm';
const dir=mkdtempSync(path.join(tmpdir(),'sandstorm-cpp-'));
try{
  const output=path.join(dir,'collision');
  const build=spawnSync(process.env.CXX||'g++',['-std=c++17','-O2','-ffp-contract=off','-Wall','-Wextra','-Werror','-Wpedantic','native/collision.cpp','native/protocol.cpp','native/cli.cpp','-o',output],{encoding:'utf8'});
  assert.equal(build.status,0,build.stderr);
  const reference=input=>{
    const a=structuredClone(input);
    for(let i=0;i<a.length;i++)for(let j=i+1;j<a.length;j++){
      const x=a[i],y=a[j];if(x.air!==y.air)continue;
      const min=x.r+y.r-2,dx=y.x-x.x,dy=y.y-x.y,d2=dx*dx+dy*dy;
      if(d2>min*min||d2<.0001)continue;
      const d=Math.sqrt(d2),push=(min-d)*.5,nx=dx/d,ny=dy/d;
      x.x-=nx*push;x.y-=ny*push;y.x+=nx*push;y.y+=ny*push;
    }
    return a.map(u=>[Math.max(16,Math.min(3184,u.x)),Math.max(16,Math.min(2544,u.y))]);
  };
  let seed=1729;const random=()=>{seed=(Math.imul(seed,1664525)+1013904223)>>>0;return seed/4294967296;};
  const cases=[[],[{x:-10,y:3000,r:9,air:0}], [{x:100,y:100,r:20,air:0},{x:110,y:100,r:20,air:1}], [{x:100,y:100,r:20,air:0},{x:101,y:101,r:20,air:0}]];
  for(const n of [1,2,31,32,70,140,256])for(let run=0;run<8;run++)cases.push(Array.from({length:n},()=>({x:1500+random()*150,y:1300+random()*150,r:9+Math.floor(random()*15),air:random()>.8?1:0})));
  const lines=cases.map(a=>a.map(u=>[u.x,u.y,u.r,u.air].join(',')).join(';'));
  const bad=['nan,10,9,0','1,2,3','1,2,3,0;','1,2,0,0','1,2,129,0','1,2,3,2','1e999,2,3,0','1,2,3,0 garbage',Array(257).fill('100,100,20,0').join(';'),'a'.repeat(65537)];
  const run=spawnSync(output,[],{input:[...lines,...bad].join('\n')+'\n',encoding:'utf8',maxBuffer:8*1024*1024});
  assert.equal(run.status,0,run.stderr);
  const result=run.stdout.trimEnd().split('\n');
  cases.forEach((a,i)=>{const actual=JSON.parse(result[i]),expected=reference(a);assert.equal(actual.length,expected.length);actual.forEach((p,j)=>p.forEach((v,k)=>assert(Math.abs(v-expected[j][k])<1e-9,`C++/JS parity case ${i}, unit ${j}, coordinate ${k}: delta=${Math.abs(v-expected[j][k])}, C++=${v}, JS=${expected[j][k]}`)));});
  for(let i=0;i<bad.length;i++)assert.equal(result[cases.length+i]||'','','malformed native input rejected');
  const source=readFileSync('js/native.js','utf8');
  const units=()=>Array.from({length:32},(_,i)=>({x:100+i,y:100,r:10,def:{flying:false}}));
  const context=bridge=>{const window={AndroidRTS:bridge};vm.runInNewContext(source,{window,performance:{now:()=>0}});return window.RTSNative;};
  assert(!context(undefined).separate(units()),'browser JS fallback');
  const native=context({isAvailable:()=>true,separate:packed=>JSON.stringify(reference(packed.split(';').map(p=>{const[x,y,r,air]=p.split(',').map(Number);return{x,y,r,air};})))});
  assert(!native.separate(units()) && native.calls===0, 'JNI is opt-in, avoiding synchronous WebView overhead by default');
  native.setEnabled(true);
  assert(native.separate(units())&&native.calls===1,'actual bridge commits a complete valid result');
  const invalid=context({isAvailable:()=>true,separate:()=>JSON.stringify([...Array(31).fill([200,200]),[NaN,200]])});
  invalid.setEnabled(true);
  const snapshot=units(),before=JSON.stringify(snapshot);assert(!invalid.separate(snapshot));assert.equal(JSON.stringify(snapshot),before,'no partial updates on invalid bridge response');assert(!invalid.available);
  console.log(`NATIVE OK: C++17 compiled, ${cases.length} deterministic parity cases, malformed-input rejection and atomic Android bridge fallback`);
}finally{rmSync(dir,{recursive:true,force:true});}
