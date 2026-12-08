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
