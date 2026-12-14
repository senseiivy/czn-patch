// shared/solve2.mjs <pc|android> — compute which base zhs records the shadow can serve.
// Reads shadow manifest (all arena strings) + the platform STOCK backup manifest, intersects
// base zhs paths (with /zhs/ removed) against shadow plain keys. Writes matched-zhs-full.json.
import { readFileSync, writeFileSync } from 'node:fs';
import { pdir, config, resolve, platform } from '../lib/paths.mjs';
import { initSync, compat_list_zhs } from '../pkg/czn_ssra_wasm.js';
initSync({ module: readFileSync(new URL('../pkg/czn_ssra_wasm_bg.wasm', import.meta.url)) });

const P = platform();
const cfg = config(P);
const D = pdir(P);

const s = readFileSync(resolve(P, cfg.shadowManifest));
const sRecBytes = s.readUInt32LE(24), sArenaBytes = s.readUInt32LE(32);
const sArena = 64 + sRecBytes;
const all = new Set();
let p = sArena, end = sArena + sArenaBytes;
while (p < end) { let e = p; while (e < end && s[e] !== 0) e++; if (e > p) all.add(s.subarray(p, e).toString('utf8')); p = e + 1; }
console.log('shadow arena strings:', all.size);

const base = readFileSync(new URL('backup/manifest.ssra', D));
const list = compat_list_zhs(base);
const matched = [], matchByTop = {};
for (const rec of list.records) {
  const plain = rec.path.replace('/zhs/', '/');
  if (all.has(plain)) { matchByTop[rec.top] = (matchByTop[rec.top] || 0) + 1; matched.push({ i: rec.i, top: rec.top, path: rec.path, plain }); }
}
console.log('base zhs:', list.records.length, 'matched:', matched.length, 'byTop:', JSON.stringify(matchByTop));
writeFileSync(new URL('matched-zhs-full.json', D), JSON.stringify(matched, null, 1));
console.log('wrote ' + P + '/matched-zhs-full.json');
