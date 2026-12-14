# pc/install-full.ps1 — (re)install the CURRENT selective-tombstone manifest + manual override.
# Game must be closed. The swapped bin must already be in place (from repatch.ps1).
$ErrorActionPreference = 'Stop'
$P = $PSScriptRoot
$ROOT = Split-Path $P -Parent
. "$ROOT\lib\settings.ps1"
$PROD = $Settings.pcGameProd
$GAME = "$PROD\gameres"
$src = "$P\solve-output\manifest.ssra"
if (-not (Test-Path $src)) { throw 'solve-output/manifest.ssra missing; run: node shared/solve3.mjs pc full' }
$proc = Get-Process | Where-Object { $_.Path -like 'D:\WeGameApps\rail_apps\czn*' }
if ($proc) { throw 'game is running; close it first' }

Copy-Item $src "$GAME\manifest.ssra" -Force
$h1 = (Get-FileHash $src -Algorithm SHA256).Hash
$h2 = (Get-FileHash "$GAME\manifest.ssra" -Algorithm SHA256).Hash
if ($h1 -ne $h2) { throw 'manifest write verify failed' }
"[ok] tombstone manifest installed sha=$h2"

$mf = "$PROD\manual\manifest.json"
if (-not (Test-Path $mf)) {
  New-Item -ItemType Directory -Force -Path "$PROD\manual" | Out-Null
  Set-Content $mf '{"InternationalEdition": true}' -Encoding Ascii -NoNewline
  '[ok] manual/manifest.json created'
} else { '[ok] manual/manifest.json present' }

$expPath = "$P\patch-output\expected-hashes.json"
if (Test-Path $expPath) {
  $exp = Get-Content $expPath -Raw | ConvertFrom-Json
  $bin = (Get-FileHash "$GAME\chunks\bin_x86_64_b00_0.ssrc" -Algorithm SHA256).Hash
  "[info] bin sha=$bin"
  if ($bin -ne $exp.bins[0].sha256.ToUpper()) { '[warn] bin is NOT the expected swapped version — if the game updated, run repatch.ps1 instead' }
} else { '[info] patch-output/expected-hashes.json absent (run repatch.ps1 to regenerate); skipping bin cross-check' }
'INSTALL COMPLETE'
