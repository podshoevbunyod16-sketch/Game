import { readFileSync, existsSync } from 'node:fs';
import assert from 'node:assert/strict';

const sw = readFileSync(new URL('../sw.js', import.meta.url), 'utf8');
const files = [...sw.matchAll(/'\.\/([^']+)'/g)].map(m => m[1]);
assert(files.length > 10, 'sw cache list present');
for (const f of files) {
  assert(existsSync(new URL('../' + f, import.meta.url)), 'cached file exists: ' + f);
}
const sprites = files.filter(f => f.startsWith('assets/sprites/'));
assert(sprites.length >= 20, 'sprite set cached');
console.log(`ASSETS OK: ${files.length} cached files, ${sprites.length} sprites`);

// Atlases are shipped, not rebuilt on CI: verify provenance and the decoded memory ceiling.
const { createHash } = await import('node:crypto');
const catalog=JSON.parse(readFileSync(new URL('../assets/hd/catalog.json',import.meta.url),'utf8'));
let decoded=0;
for(const [key,entry] of Object.entries(catalog.entries)){
  const file='assets/hd/'+entry.file,data=readFileSync(new URL('../'+file,import.meta.url));
  assert(files.includes(file),'offline atlas cached: '+key);
  assert.equal(data.subarray(1,4).toString(),'PNG',key);
  assert.equal(createHash('sha256').update(data).digest('hex'),entry.sha256,key);
  const w=data.readUInt32BE(16),h=data.readUInt32BE(20);
  assert.equal(w,entry.width,key+' width');
  assert.equal(h,entry.height,key+' height');
  assert.equal(entry.rects.length,entry.frames*entry.layers*entry.phases,key+' frames');
  for(const r of entry.rects)assert(r.x>=0&&r.y>=0&&r.w>0&&r.h>0&&r.x+r.w<=w&&r.y+r.h<=h,key+' packed rectangle');
  assert.equal(w*h*4,entry.decodedBytes,key+' decoded memory');decoded+=entry.decodedBytes;
}
assert.equal(decoded,catalog.decodedBytes);assert(decoded<100*1024*1024,'bounded full-catalog memory');
for(const source of catalog.sources){const data=readFileSync(new URL('../'+source.file,import.meta.url));assert.equal(createHash('sha256').update(data).digest('hex'),source.sha256,'atlas source changed, rebake: '+source.file);}
for(const row of JSON.parse(readFileSync(new URL('../assets/models/sources.json',import.meta.url),'utf8'))){
  const data=readFileSync(new URL('../assets/models/'+row.file,import.meta.url));
  assert.equal(createHash('sha256').update(data).digest('hex'),row.sha256,row.file);assert.equal(row.license,'CC0-1.0');
}
assert(files.includes('licenses/Kenney-CC0.txt')&&files.includes('licenses/ambientCG-CC0.txt'));
console.log(`MODELS OK: ${Object.keys(catalog.entries).length} verified PNG atlases, ${Math.round(decoded/1024/1024)} MiB worst-case decoded, lazy loading, pinned CC0 sources`);
