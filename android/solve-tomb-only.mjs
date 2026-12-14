// android/solve-tomb-only.mjs — TOMBSTONE-ONLY patch for Android (no bin path-swap needed).
// Why: MTP on this phone refuses to delete/overwrite the large bin chunks, but manifest + flist
// (small files) delete+copy fine. The selective-tombstone manifest is the core mechanism that
// redirects art to the international shadow; the bin path-swap is supplementary. So we install:
//   - tombstoned manifest (compat_filter on STOCK manifest -> keeps STOCK bin pack references)
//   - stock flist with ONLY the manifest.ssra md5 field updated to md5(tombstoned manifest)
//   - bins left STOCK (flist bin md5 already matches them)  => fully integrity-consistent.
// flist has NO global content checksum (header is fixed); only per-entry 32-char ASCII md5 fields
// change, so an in-place same-length md5 replacement is safe.
import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { createRequire } from 'node:module';
import { fileURLToPath } from 'node:url';
import { createHash } from 'node:crypto';
const require = createRequire(import.meta.url);
const R = fileURLToPath(new URL('../', import.meta.url)); // czn-patch/ (derived, not hardcoded)
const wasm = require(R + 'pkg/czn_ssra_wasm.js');
wasm.initSync({ module: readFileSync(R + 'pkg/czn_ssra_wasm_bg.wasm') });
const md5 = b => createHash('md5').update(b).digest('hex');
const sha = b => createHash('sha256').update(b).digest('hex');

const stockMan = readFileSync(R + 'android/stock/manifest.ssra');
const stockFlist = readFileSync(R + 'android/stock/apollo_reslist.flist');
const matched = JSON.parse(readFileSync(R + 'android/matched-zhs-full.json', 'utf8'));
const keepAlways = JSON.parse(readFileSync(R + 'android/keep-always.json', 'utf8'));

const info = wasm.compat_list_zhs(stockMan);
if (info.tombstoned_count !== 0) throw new Error('stock manifest already tombstoned; need fresh stock');
const mp = new Map(matched.map(m => [m.path, m]));
const tombSet = new Set();
for (const r of info.records) {
  if (mp.has(r.path) && !keepAlways.some(k => r.path.includes(k))) tombSet.add(r.path);
}
const keep = info.records.filter(r => !tombSet.has(r.path)).map(r => r.i);
const tomb = Buffer.from(wasm.compat_filter(stockMan, new Uint32Array(keep)));
const ti = wasm.compat_list_zhs(tomb);
console.log('tombstone', tombSet.size, 'keep', keep.length, 'layout_ok', ti.layout_ok, 'tombstoned', ti.tombstoned_count);
if (!ti.layout_ok || ti.tombstoned_count !== tombSet.size) throw new Error('tombstone verification failed');
if (tomb.length !== stockMan.length) throw new Error('manifest size changed');

// Update flist manifest.ssra md5 field in place (stock bins' md5 stay untouched).
const oldMd5 = md5(stockMan), newMd5 = md5(tomb);
const fl = Buffer.from(stockFlist);
const needle = Buffer.from(oldMd5, 'ascii');
let idx = fl.indexOf(needle), count = 0, first = -1;
while (idx !== -1) { count++; if (first < 0) first = idx; idx = fl.indexOf(needle, idx + 1); }
if (count !== 1) throw new Error('expected exactly 1 manifest md5 occurrence in flist, got ' + count);
fl.write(newMd5, first, 'ascii');
// confirm only that 32-byte region changed (some chars may coincidentally match)
let diffs = 0; for (let i = 0; i < fl.length; i++) if (fl[i] !== stockFlist[i]) diffs++;
if (diffs > 32) throw new Error('flist changed ' + diffs + ' bytes (expected <= 32)');
if (fl.subarray(first, first + 32).toString('ascii') !== newMd5) throw new Error('manifest md5 field not written correctly');
console.log('flist manifest md5', oldMd5, '->', newMd5, '@', first, '(32 bytes, header/bin md5 untouched)');

const outDir = R + 'android/tomb-output';
mkdirSync(outDir, { recursive: true });
writeFileSync(outDir + '/manifest.ssra', tomb);
writeFileSync(outDir + '/apollo_reslist.flist', fl);
const meta = {
  generated_at: new Date().toISOString(),
  mode: 'tombstone-only (stock bins)',
  tombstone: tombSet.size, keep: keep.length,
  manifest: { bytes: tomb.length, md5: newMd5, sha256: sha(tomb) },
  flist: { bytes: fl.length, md5: md5(fl), sha256: sha(fl), manifest_md5_field_offset: first },
  stock_manifest_sha256: sha(stockMan), stock_flist_sha256: sha(stockFlist),
  bins: 'LEFT STOCK (not written)',
};
writeFileSync(outDir + '/info.json', JSON.stringify(meta, null, 2));
console.log('manifest sha256', sha(tomb));
console.log('flist sha256', sha(fl));
console.log('WROTE android/tomb-output/{manifest.ssra, apollo_reslist.flist, info.json}');
