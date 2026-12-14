// shared/apply.mjs <pc|android> — generation step (2.0 path-swap build).
// Reads platform stock (manifest + bin(s) [+ flist]), backs them up, runs WASM build(),
// asserts version-agnostic invariants, writes patch-output/. DOES NOT touch the game/phone.
// Installation is done by the platform PowerShell script (node writes to game dir are EPERM;
// phone writes go over MTP via PowerShell).
import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { pdir, config, resolve, platform, sha } from '../lib/paths.mjs';
import { initSync, build, compat_list_zhs } from '../pkg/czn_ssra_wasm.js';

initSync({ module: readFileSync(new URL('../pkg/czn_ssra_wasm_bg.wasm', import.meta.url)) });

const P = platform();
const cfg = config(P);
const D = pdir(P);
const binNames = cfg.binNames;

const manPath = resolve(P, cfg.stockManifest);
const man = new Uint8Array(readFileSync(manPath));
const bins = binNames.map((n) => ({ name: n, data: new Uint8Array(readFileSync(resolve(P, cfg.stockBinDir + '/' + n))) }));
const flist = cfg.flist ? new Uint8Array(readFileSync(resolve(P, cfg.flist))) : undefined;

const manHash = sha(man);
console.log('[1] stock manifest:', man.length, 'B sha256:', manHash);
for (const b of bins) console.log('[1] stock bin:', b.name, b.data.length, 'B sha256:', sha(b.data));
if (flist) console.log('[1] stock flist:', flist.length, 'B sha256:', sha(flist));

// ---- backup ----
const BACKUP = new URL('backup/', D);
mkdirSync(BACKUP, { recursive: true });
writeFileSync(new URL('manifest.ssra', BACKUP), man);
for (const b of bins) writeFileSync(new URL(b.name, BACKUP), b.data);
if (flist) writeFileSync(new URL('apollo_reslist.flist', BACKUP), flist);
const info = {
  backed_up_at: new Date().toISOString(),
  platform: P,
  manifest: { path: manPath.href, bytes: man.length, sha256: manHash },
  bins: bins.map((b) => ({ name: b.name, bytes: b.data.length, sha256: sha(b.data) })),
  flist: flist ? { bytes: flist.length, sha256: sha(flist) } : null,
};
writeFileSync(new URL('backup-info.json', BACKUP), JSON.stringify(info, null, 2));
if (sha(new Uint8Array(readFileSync(new URL('manifest.ssra', BACKUP)))) !== manHash) throw new Error('backup manifest hash mismatch');
for (const b of bins) if (sha(new Uint8Array(readFileSync(new URL(b.name, BACKUP)))) !== sha(b.data)) throw new Error('backup bin hash mismatch: ' + b.name);
console.log('[1] backup OK -> ' + P + '/backup/');

// ---- build ----
const out = build(man, binNames, bins.map((b) => b.data), flist ?? null);
if (out.chunks.length !== binNames.length) throw new Error('unexpected build chunk count');
const before = compat_list_zhs(man);
let pathSwapTotal = 0;
const outBins = [];
for (const c of out.chunks) {
  const orig = bins.find((b) => b.name === c.name);
  if (!orig) throw new Error('build returned unknown chunk ' + c.name);
  if (c.data.length !== orig.data.length) {
    // Android bins legitimately change size (ssrc_pad adjustment); the flist records the new
    // size+hash, which is exactly why android requires flist. PC must stay equal-size (no flist).
    if (!cfg.usesFlist) throw new Error('patched bin size changed without flist support: ' + c.name);
    console.log('[2] note: bin size changed', c.name, orig.data.length, '->', c.data.length, '(flist tracks new size/hash)');
  }
  pathSwapTotal += (c.stats.path_swap || 0);
  console.log('[2] build', c.name, 'stats:', JSON.stringify(c.stats), 'secondary_updates:', c.secondary_updates, 'new_xxh64:', c.new_xxh64);
  outBins.push({ name: c.name, data: c.data, stats: c.stats, new_xxh64: c.new_xxh64 });
}
if (pathSwapTotal < 1) throw new Error('no path_swap in any bin');
if (out.manifest.length !== man.length) throw new Error('patched manifest size changed');
if (cfg.usesFlist && !out.flist) throw new Error('expected flist output for ' + P);
if (!cfg.usesFlist && out.flist) throw new Error('unexpected flist output for ' + P);
const after = compat_list_zhs(out.manifest);
if (!after.layout_ok || after.total_records !== before.total_records || after.zhs_count !== before.zhs_count)
  throw new Error('patched manifest parse check failed: ' + JSON.stringify({ layout_ok: after.layout_ok, total: after.total_records, zhs: after.zhs_count, expectedTotal: before.total_records, expectedZhs: before.zhs_count }));
console.log('[2] patched manifest re-parse OK: total =', after.total_records, 'zhs =', after.zhs_count, 'layout_ok =', after.layout_ok);

// ---- save outputs ----
const OUT = new URL('patch-output/', D);
mkdirSync(OUT, { recursive: true });
writeFileSync(new URL('manifest.ssra', OUT), out.manifest);
for (const b of outBins) writeFileSync(new URL(b.name, OUT), b.data);
if (out.flist) writeFileSync(new URL('apollo_reslist.flist', OUT), out.flist);
const outManHash = sha(out.manifest);
console.log('[2] patched manifest:', out.manifest.length, 'B sha256:', outManHash);
for (const b of outBins) console.log('[2] patched bin:', b.name, b.data.length, 'B sha256:', sha(b.data));
if (out.flist) console.log('[2] patched flist:', out.flist.length, 'B sha256:', sha(out.flist));

writeFileSync(new URL('expected-hashes.json', OUT), JSON.stringify({
  generated_at: new Date().toISOString(),
  platform: P,
  bin_names: binNames,
  original_manifest_sha256: manHash,
  original_bins: bins.map((b) => ({ name: b.name, sha256: sha(b.data) })),
  original_flist_sha256: flist ? sha(flist) : null,
  manifest_sha256: outManHash,
  bins: outBins.map((b) => ({ name: b.name, sha256: sha(b.data), new_xxh64: b.new_xxh64, stats: b.stats })),
  flist_sha256: out.flist ? sha(out.flist) : null,
}, null, 2));
console.log('[3] expected-hashes.json written -> ' + P + '/patch-output/');
console.log('GENERATION COMPLETE (' + P + ') — game/phone NOT touched.');
