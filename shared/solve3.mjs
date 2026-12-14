// shared/solve3.mjs <pc|android> [crop|face|full] — selective-tombstone patcher.
// Base = patch-output/manifest.ssra (the fresh 2.0 build: swapped-bin checksums intact, all zhs active).
// Tombstone base zhs records whose plain key exists in shadow -> locale filter falls through to shadow.
// keep-always.json (path substrings) are NEVER tombstoned (e.g. resources whose international data
// is absent from local shadow chunks -> keeping CN avoids missing art, like 九/30047 liveevent).
import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { createHash } from 'node:crypto';
import { pdir, platform, config, sha } from '../lib/paths.mjs';
import { initSync, compat_list_zhs, compat_filter } from '../pkg/czn_ssra_wasm.js';
initSync({ module: readFileSync(new URL('../pkg/czn_ssra_wasm_bg.wasm', import.meta.url)) });
const md5 = (b) => createHash('md5').update(b).digest('hex');

const P = platform();
const D = pdir(P);
const mode = process.argv[3] || 'full';

const man = readFileSync(new URL('patch-output/manifest.ssra', D)); // clean 2.0 base
const list = compat_list_zhs(man);
const matched = JSON.parse(readFileSync(new URL('matched-zhs-full.json', D), 'utf8'));
const matchedPath = new Set(matched.map((m) => m.path));
let keepAlways = [];
try { keepAlways = JSON.parse(readFileSync(new URL('keep-always.json', D), 'utf8')); } catch {}
const excluded = (r) => keepAlways.some((s) => r.path.includes(s));
console.log(`base zhs=${list.records.length} matchedPaths=${matchedPath.size} keepAlways=${JSON.stringify(keepAlways)}`);

const inMatch = (r) => matchedPath.has(r.path);
let tombRecs;
if (mode === 'crop') tombRecs = list.records.filter((r) => inMatch(r) && r.path.includes('crop_half'));
else if (mode === 'face') tombRecs = list.records.filter((r) => inMatch(r) && r.top === 'face');
else tombRecs = list.records.filter(inMatch);
tombRecs = tombRecs.filter((r) => !excluded(r));
const tombPath = new Set(tombRecs.map((r) => r.path));
const keep = list.records.filter((r) => !tombPath.has(r.path)).map((r) => r.i);
console.log(`mode=${mode} tombstone=${tombRecs.length} keep=${keep.length}`);

const out = Buffer.from(compat_filter(man, new Uint32Array(keep)));
const after = compat_list_zhs(out);
console.log('size', out.length, 'after total', after.total_records, 'zhs', after.zhs_count, 'tombstoned', after.tombstoned_count, 'layout_ok', after.layout_ok, 'warnings', JSON.stringify(after.warnings));
if (after.tombstoned_count !== tombRecs.length) { console.error('!! tombstone count mismatch'); process.exit(1); }

const OUT = new URL('solve-output/', D);
mkdirSync(OUT, { recursive: true });
writeFileSync(new URL('manifest.ssra', OUT), out);
const h = sha(out);

// Android: the flist records the manifest.ssra md5. apply/build wrote it for the 2.0 manifest;
// tombstoning changes the manifest, so the flist manifest md5 field MUST be updated to the FINAL
// manifest md5, or the game's integrity check fails. flist has no global checksum (fixed header),
// only per-entry 32-char ASCII md5 fields -> safe in-place same-length replacement. Bin md5 fields
// stay as build wrote them (they match the swapped bins).
const cfg = config(P);
let flistSha = null;
if (cfg.usesFlist) {
  const baseMan = readFileSync(new URL('patch-output/manifest.ssra', D));
  const origFl = readFileSync(new URL('patch-output/apollo_reslist.flist', D));
  const fl = Buffer.from(origFl);
  const oldMd5 = md5(baseMan), newMd5 = md5(out);
  const needle = Buffer.from(oldMd5, 'ascii');
  let idx = fl.indexOf(needle), count = 0, first = -1;
  while (idx !== -1) { count++; if (first < 0) first = idx; idx = fl.indexOf(needle, idx + 1); }
  if (count !== 1) throw new Error('expected exactly 1 manifest md5 occurrence in flist, got ' + count);
  fl.write(newMd5, first, 'ascii');
  let diffs = 0; for (let i = 0; i < fl.length; i++) if (fl[i] !== origFl[i]) diffs++;
  if (diffs > 32) throw new Error('flist changed ' + diffs + ' bytes (expected <= 32)');
  writeFileSync(new URL('apollo_reslist.flist', OUT), fl);
  flistSha = sha(fl);
  console.log('flist manifest md5', oldMd5, '->', newMd5, '@', first, '-> solve-output/apollo_reslist.flist sha256', flistSha);
}

writeFileSync(new URL('mode.json', OUT), JSON.stringify({ platform: P, mode, base: 'patch-output/manifest.ssra', tombstone: tombRecs.length, keep: keep.length, sha256: h, flist_sha256: flistSha, tombPaths: tombRecs.map((r) => r.path) }, null, 1));
console.log('sha256', h, '-> ' + P + '/solve-output/manifest.ssra + mode.json');
