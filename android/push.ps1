# android/push.ps1 — write the GENERATED patch to the phone over MTP. (The "write to phone" step.)
# PRECONDITION: phone unlocked + USB File-Transfer (MTP) mode + GAME FULLY CLOSED.
# Pushes: solve-output/manifest.ssra -> gameres/manifest.ssra
#         patch-output/<bins>        -> gameres/chunks/<bins>
#         patch-output/apollo_reslist.flist -> gameres/apollo_reslist.flist
#         manual/manifest.json       -> files/manual/manifest.json  (cloud-control override)
# Every file is size-verified after landing. Backups must exist (android/backup) before pushing.
$ErrorActionPreference = 'Stop'
$P = $PSScriptRoot
$ROOT = Split-Path $P -Parent
. "$ROOT\lib\mtp.ps1"
$cfg = Get-Content "$P\config.json" -Raw -Encoding UTF8 | ConvertFrom-Json

if (-not (Test-Path "$P\backup\manifest.ssra")) { throw 'android/backup missing — run pull-stock + apply first (need a rollback point)' }
if (-not (Test-Path "$P\solve-output\manifest.ssra")) { throw 'solve-output/manifest.ssra missing — run: node shared/solve3.mjs android full' }

$files = Connect-Mtp -DeviceMatch $cfg.mtpDeviceMatch -Segments $cfg.mtpFiles
$gameres = Get-MtpSubfolder -Folder $files -Segments @('gameres')
$chunks = Get-MtpSubfolder -Folder $gameres -Segments @('chunks')

'[push] manifest.ssra (selective-tombstone)'
Copy-LocalToMtp -LocalDir "$P\solve-output" -Name 'manifest.ssra' -MtpFolder $gameres -Overwrite | Out-Null
foreach ($b in $cfg.binNames) {
  "[push] chunks/$b"
  Copy-LocalToMtp -LocalDir "$P\patch-output" -Name $b -MtpFolder $chunks -Overwrite | Out-Null
}
'[push] apollo_reslist.flist'
Copy-LocalToMtp -LocalDir "$P\patch-output" -Name 'apollo_reslist.flist' -MtpFolder $gameres -Overwrite | Out-Null

# manual override: create files/manual/ if absent, then ensure manifest.json inside.
'[push] manual/manifest.json'
$manualDir = "$P\manual"
New-Item -ItemType Directory -Force -Path $manualDir | Out-Null
Set-Content "$manualDir\manifest.json" '{"InternationalEdition": true}' -Encoding Ascii -NoNewline
$manualItem = $files.ParseName('manual')
if ($manualItem) {
  $manualFolder = $manualItem.GetFolder
  Copy-LocalToMtp -LocalDir $manualDir -Name 'manifest.json' -MtpFolder $manualFolder -Overwrite | Out-Null
} else {
  $parentLocal = $script:Shell.NameSpace($P)
  $manualFolderItem = $parentLocal.ParseName('manual')
  $files.CopyHere($manualFolderItem, 0x14)
  $deadline = (Get-Date).AddSeconds(60)
  while ((Get-Date) -lt $deadline) {
    $mi = $files.ParseName('manual'); if ($mi -and $mi.GetFolder.ParseName('manifest.json')) { break }
    Start-Sleep -Milliseconds 400
  }
  if (-not ($files.ParseName('manual') -and $files.ParseName('manual').GetFolder.ParseName('manifest.json'))) { throw 'manual/manifest.json push failed' }
}

# read-back size verification against local generated files
$expMan = (Get-Item "$P\solve-output\manifest.ssra").Length
$gotMan = $gameres.ParseName('manifest.ssra').Size
if ($expMan -ne $gotMan) { throw "manifest size mismatch on phone: $gotMan != $expMan" }
foreach ($b in $cfg.binNames) {
  $e = (Get-Item "$P\patch-output\$b").Length; $g = $chunks.ParseName($b).Size
  if ($e -ne $g) { throw "bin size mismatch on phone: $b $g != $e" }
}
$ef = (Get-Item "$P\patch-output\apollo_reslist.flist").Length; $gf = $gameres.ParseName('apollo_reslist.flist').Size
if ($ef -ne $gf) { throw "flist size mismatch on phone: $gf != $ef" }
'[verify] all pushed files size-match on phone'
'ANDROID PUSH COMPLETE — launch the game on the phone to verify international art.'
