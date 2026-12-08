import { build } from 'esbuild';
import { readFileSync } from 'node:fs';
const license=readFileSync(new URL('../licenses/Three-MIT.txt',import.meta.url),'utf8');
await build({
  absWorkingDir: new URL('../',import.meta.url).pathname,
  entryPoints:['src/renderer3d.js'],
  bundle:true,minify:true,format:'iife',target:'es2020',
  loader:{'.glb':'binary','.png':'dataurl','.jpg':'dataurl'},
  legalComments:'linked',outfile:'js/renderer3d.bundle.js',
  banner:{js:'/*!\n'+license+'\nScenery: Kenney, CC0-1.0. PBR surface maps: ambientCG via itz019/tls-textures, CC0-1.0. See assets/models/sources.json and assets/materials/sources.json.\n*/'},
  logLevel:'info'
});
