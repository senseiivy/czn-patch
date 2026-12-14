# android/repatch.ps1 — Android re-patch (TOMBSTONE-ONLY, the currently viable approach).
# Use after a game update / hot-update. Phone: unlocked + USB File-Transfer (MTP) + GAME FULLY CLOSED.
# Flow: pull fresh stock -> backup -> guard -> match -> tombstone-only manifest+flist -> push (bins stay stock).
# NOTE: the full bin path-swap patch (push-full.ps1) is SHELVED — MTP refuses to delete/overwrite the
#       bin chunks on this phone. See PLAN.md 七.4. When bin writing is solved, switch to push-full.ps1.
# Usage: powershell -ExecutionPolicy Bypass -File android\repatch.ps1
$ErrorActionPreference = 'Stop'
$P = $PSScriptRoot
$ROOT = Split-Path $P -Parent
. "$ROOT\lib\settings.ps1"
$node = $Settings.nodeExe
$cfg = Get-Content "$P\config.json" -Raw -Encoding UTF8 | ConvertFrom-Json

'[step 1] pull current stock from phone'
& "$P\pull-stock.ps1"

'[step 2] backup fresh stock'
$bak = "$P\backup"
if (Test-Path $bak) { $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'; Rename-Item $bak "backup-$stamp"; "[ok] previous backup preserved as backup-$stamp" }
New-Item -ItemType Directory -Force -Path $bak | Out-Null
Copy-Item "$P\stock\manifest.ssra" "$bak\manifest.ssra" -Force
Copy-Item "$P\stock\apollo_reslist.flist" "$bak\apollo_reslist.flist" -Force
$binInfos = @()
foreach ($bn in $cfg.binNames) {
  Copy-Item "$P\stock\$bn" "$bak\$bn" -Force
  $binInfos += @{ name = $bn; bytes = (Get-Item "$bak\$bn").Length; sha256 = (Get-FileHash "$bak\$bn" -Algorithm SHA256).Hash.ToLower() }
}
$info = @{
  backed_up_at = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
  platform = 'android'
  manifest = @{ bytes = (Get-Item "$bak\manifest.ssra").Length; sha256 = (Get-FileHash "$bak\manifest.ssra" -Algorithm SHA256).Hash.ToLower() }
  bins = $binInfos
  flist = @{ bytes = (Get-Item "$bak\apollo_reslist.flist").Length; sha256 = (Get-FileHash "$bak\apollo_reslist.flist" -Algorithm SHA256).Hash.ToLower() }
}
$info | ConvertTo-Json -Depth 6 | Set-Content "$bak\backup-info.json" -Encoding UTF8
'[ok] backup written'

'[step 3] guard + match + tombstone-only generate (node, writes only inside the toolkit)'
& $node "$ROOT\shared\guard-stock.mjs" android; if ($LASTEXITCODE -ne 0) { throw 'guard-stock failed (phone manifest not stock?)' }
& $node "$ROOT\shared\solve2.mjs" android;      if ($LASTEXITCODE -ne 0) { throw 'solve2 failed' }
& $node "$P\solve-tomb-only.mjs";               if ($LASTEXITCODE -ne 0) { throw 'solve-tomb-only failed' }

'[step 4] push tombstone-only manifest + flist to phone (bins left stock)'
& "$P\push-tomb-only.ps1"
'ANDROID REPATCH COMPLETE (tombstone-only) — launch the game to verify international art.'
