// verify-all.mjs — full integrity verification of the toolkit's backups + generated products,
// plus an investigation of why 九(30047)'s special hall shows uncensored international art.
import { readFileSync, existsSync } from 'node:fs';
import { createHash } from 'node:crypto';
import { fileURLToPath } from 'node:url';
const R = fileURLToPath(new URL('./', import.meta.url));
const sha = b => createHash('sha256').update(b).digest('hex');
const md5 = b => createHash('md5').update(b).digest('hex');
const J = p => JSON.parse(readFileSync(R + p, 'utf8'));
let fail = 0;
const chk = (label, got, want) => {
  const ok = got === want; if (!ok) fail++;
  console.log((ok ? 'OK  ' : 'FAIL') + ' ' + label + (ok ? '' : `\n     got=${got}\n     want=${want}`));
};

console.log('=== backups ===');
for (const plat of ['pc', 'android']) {
  const bi = J(`${plat}/backup/backup-info.json`);
  chk(`${plat} backup manifest`, sha(readFileSync(R + `${plat}/backup/manifest.ssra`)), bi.manifest.sha256);
  for (const b of bi.bins) chk(`${plat} backup ${b.name}`, sha(readFileSync(R + `${plat}/backup/${b.name}`)), b.sha256);
  if (bi.flist) chk(`${plat} backup flist`, sha(readFileSync(R + `${plat}/backup/apollo_reslist.flist`)), bi.flist.sha256);
}

console.log('=== pc products ===');
const pcm = J('pc/solve-output/mode.json');
chk('pc solve-output manifest', sha(readFileSync(R + 'pc/solve-output/manifest.ssra')), pcm.sha256);

console.log('=== android products ===');
const am = J('android/solve-output/mode.json');
chk('android solve-output manifest (full)', sha(readFileSync(R + 'android/solve-output/manifest.ssra')), am.sha256);
chk('android solve-output flist (full)', sha(readFileSync(R + 'android/solve-output/apollo_reslist.flist')), am.flist_sha256);
const ti = J('android/tomb-output/info.json');
chk('android tomb-output manifest', sha(readFileSync(R + 'android/tomb-output/manifest.ssra')), ti.manifest.sha256);
chk('android tomb-output flist', sha(readFileSync(R + 'android/tomb-output/apollo_reslist.flist')), ti.flist.sha256);
const eh = J('android/patch-output/expected-hashes.json');
for (const b of eh.bins) chk(`android patch-output ${b.name}`, sha(readFileSync(R + `android/patch-output/${b.name}`)), b.sha256);

console.log('=== flist <-> manifest md5 consistency ===');
// tomb-output flist manifest md5 field must equal md5(tomb-output manifest)
const tfl = readFileSync(R + 'android/tomb-output/apollo_reslist.flist');
const tman = readFileSync(R + 'android/tomb-output/manifest.ssra');
chk('tomb flist records tomb manifest md5', tfl.includes(Buffer.from(md5(tman), 'ascii')), true);
const ffl = readFileSync(R + 'android/solve-output/apollo_reslist.flist');
const fman = readFileSync(R + 'android/solve-output/manifest.ssra');
chk('full flist records full manifest md5', ffl.includes(Buffer.from(md5(fman), 'ascii')), true);

console.log('=== 九(30047) investigation: shadow plain liveevent_30047 strings ===');
const shadow = readFileSync(R + 'android/stock/shadow-manifest.ssra');
// extract printable ASCII runs >= 6 chars
const strs = [];
let cur = '';
for (let i = 0; i < shadow.length; i++) {
  const c = shadow[i];
  if (c >= 0x20 && c <= 0x7e) { cur += String.fromCharCode(c); }
  else { if (cur.length >= 6) strs.push(cur); cur = ''; }
}
if (cur.length >= 6) strs.push(cur);
const le = strs.filter(s => s.includes('liveevent_30047'));
const plain = le.filter(s => !s.includes('/zhs/'));
const zhs = le.filter(s => s.includes('/zhs/'));
console.log('shadow liveevent_30047 strings total:', le.length, '| plain(no zhs):', plain.length, '| zhs:', zhs.length);
console.log('plain samples:', plain.slice(0, 12));
console.log('has plain liveevent_30047.scsp:', plain.some(s => s.endsWith('liveevent_30047.scsp')));
console.log('has plain liveevent_30047.sct:', plain.some(s => s.endsWith('liveevent_30047.sct')));

console.log(fail === 0 ? '\nALL VERIFICATIONS PASSED' : `\n${fail} VERIFICATION(S) FAILED`);
process.exit(fail === 0 ? 0 : 1);
