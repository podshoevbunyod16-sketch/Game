import { readFileSync, existsSync } from 'node:fs';
import { createHash } from 'node:crypto';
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

const hullPath = new URL('../assets/models/mbt-hull.glb', import.meta.url);
const hull = readFileSync(hullPath);
assert.equal(hull.toString('ascii', 0, 4), 'glTF', 'MBT hull must be a GLB container');
assert.equal(hull.readUInt32LE(4), 2, 'MBT hull must use GLB version 2');
assert.equal(hull.readUInt32LE(8), hull.length, 'MBT hull length header must match file');
const jsonLength = hull.readUInt32LE(12);
assert.equal(hull.toString('ascii', 16, 20), 'JSON', 'GLB JSON chunk must be first');
const gltf = JSON.parse(hull.toString('utf8', 20, 20 + jsonLength).trim());
const binOffset = 20 + jsonLength;
assert.equal(hull.readUInt32LE(binOffset + 4), 0x004e4942, 'GLB BIN chunk marker must be valid');
assert.equal(binOffset + 8 + hull.readUInt32LE(binOffset), hull.length, 'GLB binary chunk length must match file');
assert(gltf.asset?.version === '2.0', 'MBT hull must be glTF 2.0');
assert(gltf.meshes?.some(mesh => mesh.name === 'Original MBT hull'), 'MBT hull mesh must be present');
assert(gltf.materials?.length >= 3, 'MBT hull must include multiple PBR materials');
const manifest = JSON.parse(readFileSync(new URL('../assets/models/sources.json', import.meta.url), 'utf8'));
const hullEntry = manifest.find(entry => entry.file === 'mbt-hull.glb');
assert(hullEntry, 'MBT hull source/license manifest entry must exist');
assert.equal(createHash('sha256').update(hull).digest('hex'), hullEntry.sha256, 'MBT hull SHA-256 must match manifest');
assert(existsSync(new URL('./generate-mbt-hull.py', import.meta.url)), 'reproducible MBT hull generator must be included');
console.log('MBT HULL OK: GLB v2, PBR materials, manifest and SHA-256 verified');
