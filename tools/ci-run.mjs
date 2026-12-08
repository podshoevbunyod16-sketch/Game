// Keep a short failure diagnostic in the check annotation as well as the full CI log.
import { spawnSync } from 'node:child_process';
const args=process.argv.slice(2);
if(!args.length)throw Error('Expected command');
const result=spawnSync(args[0],args.slice(1),{encoding:'utf8',maxBuffer:32*1024*1024});
if(result.stdout)process.stdout.write(result.stdout);
if(result.stderr)process.stderr.write(result.stderr);
const status=result.status??1;
if(status!==0){
  const message=(result.error?String(result.error)+'\n':'')+(result.stdout||'')+(result.stderr||'');
  const escaped=message.slice(-7000).replaceAll('%','%25').replaceAll('\r','%0D').replaceAll('\n','%0A');
  console.error(`::error title=Build or test failure::${escaped}`);
}
process.exitCode=status;
