// Generate a new cache name whenever a release asset changes.
import {createHash} from 'node:crypto';
import {readdirSync,readFileSync,writeFileSync} from 'node:fs';
process.chdir('build/web');
const assets = readdirSync('.', {recursive:true,withFileTypes:true})
  .filter(entry=>entry.isFile())
  .map(entry=>'/'+(entry.parentPath==='.'?'':entry.parentPath+'/')+entry.name)
  .filter(path=>!path.endsWith('.symbols')&&!path.endsWith('.map')&&!path.endsWith('/offline.js')&&!path.includes('/.'))
  .sort();
const hash=createHash('sha256');
for(const path of assets) hash.update(path).update(readFileSync('.'+path));
const worker=readFileSync('../../tool/worker.js','utf8');
const version=hash.update(worker).digest('hex').slice(0,16);
writeFileSync('offline.js', 'const CACHE="fieldly-'+version+'";\nconst FILES='+JSON.stringify(assets)+';\n'+worker);
