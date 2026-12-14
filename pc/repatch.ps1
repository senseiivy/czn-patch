# pc/repatch.ps1 — FULL PC re-patch after a WeGame update / "repair game" restored STOCK files.
# PRECONDITION: game closed AND gameres manifest+bin are stock (guard-stock enforces).
# Pipeline: guard -> backup new stock -> build swapped bin + 2.0 manifest -> shadow match
#           -> selective tombstone -> install bin + manifest + manual -> verify.
# node writes directly into this toolkit (it lives in the DSH workspace); only the game-dir
# install uses PowerShell (node.exe writes to D:\WeGameApps are EPERM-blocked on this machine).
$ErrorActionPreference = 'Stop'
$P = $PSScriptRoot                 # czn-patch/pc/
$ROOT = Split-Path $P -Parent      # czn-patch/
. "$ROOT\lib\settings.ps1"
$node = $Settings.nodeExe
$PROD = $Settings.pcGameProd
$GAME = "$PROD\gameres"
$binName = 'bin_x86_64_b00_0.ssrc'

$proc = Get-Process | Where-Object { $_.Path -like 'D:\WeGameApps\rail_apps\czn*' }
if ($proc) { throw 'game is running; close it first' }

& $node "$ROOT\shared\guard-stock.mjs" pc
if ($LASTEXITCODE -ne 0) { throw 'guard-stock failed; aborting (do not repatch over an already-patched game)' }

$bak = "$P\backup"
if (Test-Path $bak) { $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'; Rename-Item $bak "backup-$stamp"; "[ok] previous backup preserved as backup-$stamp" }

& $node "$ROOT\shared\apply.mjs" pc;  if ($LASTEXITCODE -ne 0) { throw 'apply.mjs failed' }
& $node "$ROOT\shared\solve2.mjs" pc; if ($LASTEXITCODE -ne 0) { throw 'solve2.mjs failed' }
& $node "$ROOT\shared\solve3.mjs" pc full; if ($LASTEXITCODE -ne 0) { throw 'solve3.mjs failed' }
& $node "$ROOT\shared\verify-fix.mjs" pc

Copy-Item "$P\patch-output\$binName" "$GAME\chunks\$binName" -Force
Copy-Item "$P\solve-output\manifest.ssra" "$GAME\manifest.ssra" -Force
New-Item -ItemType Directory -Force -Path "$PROD\manual" | Out-Null
Set-Content "$PROD\manual\manifest.json" '{"InternationalEdition": true}' -Encoding Ascii -NoNewline

$hm = (Get-FileHash "$P\solve-output\manifest.ssra" -Algorithm SHA256).Hash
$gm = (Get-FileHash "$GAME\manifest.ssra" -Algorithm SHA256).Hash
$hb = (Get-FileHash "$P\patch-output\$binName" -Algorithm SHA256).Hash
$gb = (Get-FileHash "$GAME\chunks\$binName" -Algorithm SHA256).Hash
if ($hm -ne $gm) { throw 'manifest verify failed' }
if ($hb -ne $gb) { throw 'bin verify failed' }
"[ok] manifest sha=$gm"
"[ok] bin sha=$gb"
'[ok] manual/manifest.json written'
'PC REPATCH COMPLETE — launch the game to verify international art.'
