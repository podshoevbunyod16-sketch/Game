import { readFileSync, mkdirSync, copyFileSync, writeFileSync, rmSync } from 'node:fs';
import { createHash } from 'node:crypto';
import { fileURLToPath } from 'node:url';
import path from 'node:path';
const root=fileURLToPath(new URL('../',import.meta.url));
const output=path.join(root,'web-dist');
const worker=readFileSync(path.join(root,'sw.js'),'utf8');
const files=[...new Set([...worker.matchAll(/'\.\/([^']+)'/g)].map(m=>m[1]))];
if(!files.includes('index.html')||!files.includes('js/native.js')||!files.includes('js/renderer3d.bundle.js'))throw Error('Incomplete Android runtime manifest');
// Validate the entire explicit allowlist before replacing any previous staging payload.
const entries=files.map(file=>{
  if(file.includes('..')||path.isAbsolute(file))throw Error('Unsafe runtime path');
  const bytes=readFileSync(path.join(root,file));
  return {file,bytes:bytes.length,sha256:createHash('sha256').update(bytes).digest('hex')};
});
rmSync(output,{recursive:true,force:true});mkdirSync(output,{recursive:true});
for(const entry of entries){const target=path.join(output,entry.file);mkdirSync(path.dirname(target),{recursive:true});copyFileSync(path.join(root,entry.file),target);}
writeFileSync(path.join(output,'runtime-manifest.json'),JSON.stringify({version:JSON.parse(readFileSync(path.join(root,'package.json'),'utf8')).version,files:entries},null,2)+'\n');
console.log(`ANDROID ASSETS OK: ${entries.length} local files, ${entries.reduce((n,e)=>n+e.bytes,0)} bytes; no development files`);
