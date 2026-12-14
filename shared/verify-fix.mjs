// shared/verify-fix.mjs <pc|android> — verify the generated final manifest keeps 九/30047 liveevent active.
// Reads solve-output/manifest.ssra (the generated patch, platform-agnostic; no MTP read needed).
import { readFileSync } from 'node:fs';
import { pdir, platform } from '../lib/paths.mjs';
import { initSync, compat_list_zhs } from '../pkg/czn_ssra_wasm.js';
initSync({ module: readFileSync(new URL('../pkg/czn_ssra_wasm_bg.wasm', import.meta.url)) });
const P = platform();
const man = readFileSync(new URL('solve-output/manifest.ssra', pdir(P)));
const l = compat_list_zhs(man);
const active = new Set(l.records.map((r) => r.path));
const need = ['model/zhs/liveevent_30047.scsp', 'model/zhs/liveevent_30047.sct', 'model/zhs/liveevent_30047.atlas', 'model/zhs/liveevent_30047_bg_b_01.sct', 'model/zhs/liveevent_30047_fade.scsp'];
console.log('platform', P, 'total', l.total_records, 'active zhs', l.zhs_count, 'tombstoned', l.tombstoned_count, 'layout_ok', l.layout_ok);
for (const p of need) console.log((active.has(p) ? 'ACTIVE  ' : 'MISSING ') + p);
console.log('all 30047 liveevent active:', l.records.filter((r) => r.path.includes('liveevent_30047')).map((r) => r.path));
