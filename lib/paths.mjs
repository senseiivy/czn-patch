// lib/paths.mjs — shared path/config resolver for the dual-platform CZN patch toolkit.
// ROOT = czn-patch/ (this file lives in czn-patch/lib/). The toolkit lives inside the DSH
// workspace, so node.exe can read AND write here directly (no scratch indirection needed).
// Per-platform config: <platform>/config.json. Relative paths in config resolve under
// <platform>/; absolute Windows paths (D:/... C:/...) are used as-is.
import { pathToFileURL } from 'node:url';
import { readFileSync } from 'node:fs';
import { createHash } from 'node:crypto';

export const ROOT = new URL('../', import.meta.url).href; // file:///.../czn-patch/
export const pdir = (platform) => new URL(platform + '/', ROOT);
export const config = (platform) =>
  JSON.parse(readFileSync(new URL(platform + '/config.json', ROOT), 'utf8'));

// Machine-specific settings live in the toolkit root settings.json (gitignored).
// Copy settings.example.json -> settings.json and fill in your paths.
export const settings = () =>
  JSON.parse(readFileSync(new URL('settings.json', ROOT), 'utf8'));

// Expand ${pcGameProd} (from settings.json) in pc config paths, then resolve.
export function resolve(platform, p) {
  if (p == null) return null;
  if (typeof p === 'string' && p.includes('${pcGameProd}')) {
    p = p.replace(/\$\{pcGameProd\}/g, settings().pcGameProd);
  }
  if (/^[A-Za-z]:[\\/]/.test(p)) return pathToFileURL(p);
  return new URL(p, pdir(platform));
}

// platform = first CLI arg, must be pc|android
export function platform() {
  const p = process.argv[2];
  if (p !== 'pc' && p !== 'android') {
    console.error('usage: node <script>.mjs <pc|android> [mode]');
    process.exit(1);
  }
  return p;
}

export const sha = (buf) => createHash('sha256').update(buf).digest('hex');
