import { readFileSync, statSync } from 'node:fs';
import { createHash } from 'node:crypto';
import assert from 'node:assert/strict';
const rows=JSON.parse(readFileSync(new URL('../assets/models/sources.json', import.meta.url)));
for(const row of rows){
  const file=readFileSync(new URL('../assets/models/'+row.file, import.meta.url));
  assert.equal(createHash('sha256').update(file).digest('hex'),row.sha256,'asset integrity: '+row.file);
  assert.equal(row.license,'CC0-1.0');assert(row.source.startsWith('https://github.com/shorepine/kenney/blob/3694c6879e487c108f55677be7dd2ca75b07cc3b/'));
  if(row.file.endsWith('.glb')){assert.equal(file.readUInt32LE(0),0x46546c67,'valid GLB');assert.equal(file.readUInt32LE(4),2,'GLB v2');}
}
assert(readFileSync(new URL('../licenses/Kenney-CC0.txt',import.meta.url),'utf8').includes('CC0'));
assert(readFileSync(new URL('../licenses/Three-MIT.txt',import.meta.url),'utf8').includes('MIT'));
const surfaces=JSON.parse(readFileSync(new URL('../assets/materials/sources.json',import.meta.url)));
for(const row of surfaces){
  const file=readFileSync(new URL('../assets/materials/'+row.file,import.meta.url));
  assert.equal(createHash('sha256').update(file).digest('hex'),row.sha256);
  assert.equal(row.license,'CC0-1.0');assert(row.source.includes('/a6be37350995fe094b3ee94baffba8154fd86040/'));
}
assert(readFileSync(new URL('../licenses/ambientCG-CC0.txt',import.meta.url),'utf8').includes('CC0'));
const size=statSync(new URL('../js/renderer3d.bundle.js',import.meta.url)).size;
assert(size>100000&&size<2000000,'bounded local bundle size');
const worker=readFileSync(new URL('../sw.js',import.meta.url),'utf8');
assert(worker.includes('./js/renderer3d.bundle.js'),'3D is part of complete offline cache');
console.log(`ASSETS OK: ${rows.length+surfaces.length} pinned CC0 files, licenses, SHA-256 and ${(size/1024).toFixed(0)} KiB self-contained 3D bundle`);
