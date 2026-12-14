// shared/guard-stock.mjs <pc|android> — confirm the stock manifest has NO tombstones before re-patch.
// PC reads the live game manifest; Android reads the pulled stock/manifest.ssra.
import { readFileSync } from 'node:fs';
import { config, resolve, platform } from '../lib/paths.mjs';
import { initSync, compat_list_zhs } from '../pkg/czn_ssra_wasm.js';
initSync({ module: readFileSync(new URL('../pkg/czn_ssra_wasm_bg.wasm', import.meta.url)) });
const P = platform();
const cfg = config(P);
const l = compat_list_zhs(readFileSync(resolve(P, cfg.stockManifest)));
console.log(JSON.stringify({ platform: P, tombstoned: l.tombstoned_count, zhs: l.zhs_count, total: l.total_records, layout_ok: l.layout_ok }));
if (l.tombstoned_count !== 0) { console.error('NOT STOCK: manifest already tombstoned — re-patch only after an update/repair restored stock files'); process.exit(2); }
console.log('STOCK OK (' + P + ')');
