# pc/rollback.ps1 — restore PC stock files from pc/backup/ and remove the manual override.
# Game must be closed. Usage: powershell -ExecutionPolicy Bypass -File pc\rollback.ps1
$ErrorActionPreference = 'Stop'
$P = $PSScriptRoot
$ROOT = Split-Path $P -Parent
. "$ROOT\lib\settings.ps1"
$PROD = $Settings.pcGameProd
$GAME = "$PROD\gameres"
$bak = "$P\backup"
$info = Get-Content "$bak\backup-info.json" -Raw | ConvertFrom-Json

$hMan = (Get-FileHash "$bak\manifest.ssra" -Algorithm SHA256).Hash
if ($hMan -ne $info.manifest.sha256.ToUpper()) { throw 'backup manifest corrupted' }
foreach ($b in $info.bins) {
  $hb = (Get-FileHash "$bak\$($b.name)" -Algorithm SHA256).Hash
  if ($hb -ne $b.sha256.ToUpper()) { throw "backup bin corrupted: $($b.name)" }
}
'[guard] backup integrity OK'

Copy-Item "$bak\manifest.ssra" "$GAME\manifest.ssra" -Force
foreach ($b in $info.bins) { Copy-Item "$bak\$($b.name)" "$GAME\chunks\$($b.name)" -Force }

$rMan = (Get-FileHash "$GAME\manifest.ssra" -Algorithm SHA256).Hash
if ($rMan -ne $info.manifest.sha256.ToUpper()) { throw 'restore manifest verify failed' }
foreach ($b in $info.bins) {
  $rb = (Get-FileHash "$GAME\chunks\$($b.name)" -Algorithm SHA256).Hash
  if ($rb -ne $b.sha256.ToUpper()) { throw "restore bin verify failed: $($b.name)" }
}
'[verify] originals restored (hash-verified)'

$mf = "$PROD\manual\manifest.json"
if (Test-Path $mf) { Remove-Item $mf -Force; '[clean] removed manual/manifest.json' }
$md = "$PROD\manual"
if ((Test-Path $md) -and ((Get-ChildItem $md -Force | Measure-Object).Count -eq 0)) { Remove-Item $md -Force; '[clean] removed empty manual dir' }
'PC ROLLBACK COMPLETE'
