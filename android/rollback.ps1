# android/rollback.ps1 — restore the phone's stock files from android/backup/ and remove manual.
# Phone: unlocked + MTP + game closed. Usage: powershell -ExecutionPolicy Bypass -File android\rollback.ps1
$ErrorActionPreference = 'Stop'
$P = $PSScriptRoot
$ROOT = Split-Path $P -Parent
. "$ROOT\lib\mtp.ps1"
. "$ROOT\lib\settings.ps1"
$cfg = Get-Content "$P\config.json" -Raw -Encoding UTF8 | ConvertFrom-Json
$bak = "$P\backup"
$info = Get-Content "$bak\backup-info.json" -Raw | ConvertFrom-Json

# verify backup integrity
$hMan = (Get-FileHash "$bak\manifest.ssra" -Algorithm SHA256).Hash.ToLower()
if ($hMan -ne $info.manifest.sha256) { throw 'backup manifest corrupted' }
foreach ($b in $info.bins) {
  $hb = (Get-FileHash "$bak\$($b.name)" -Algorithm SHA256).Hash.ToLower()
  if ($hb -ne $b.sha256) { throw "backup bin corrupted: $($b.name)" }
}
if ($info.flist) {
  $hf = (Get-FileHash "$bak\apollo_reslist.flist" -Algorithm SHA256).Hash.ToLower()
  if ($hf -ne $info.flist.sha256) { throw 'backup flist corrupted' }
}
'[guard] backup integrity OK'

$files = Connect-Mtp -DeviceMatch $Settings.androidMtpDeviceMatch -Segments $Settings.androidMtpFiles
$gameres = Get-MtpSubfolder -Folder $files -Segments @('gameres')
$chunks = Get-MtpSubfolder -Folder $gameres -Segments @('chunks')

'[restore] manifest.ssra'
Copy-LocalToMtp -LocalDir $bak -Name 'manifest.ssra' -MtpFolder $gameres -Overwrite | Out-Null
foreach ($b in $info.bins) {
  "[restore] chunks/$($b.name)"
  Copy-LocalToMtp -LocalDir $bak -Name $b.name -MtpFolder $chunks -Overwrite | Out-Null
}
if ($info.flist) {
  '[restore] apollo_reslist.flist'
  Copy-LocalToMtp -LocalDir $bak -Name 'apollo_reslist.flist' -MtpFolder $gameres -Overwrite | Out-Null
}

$manualItem = $files.ParseName('manual')
if ($manualItem) {
  $mf = $manualItem.GetFolder
  Remove-MtpFile -MtpFolder $mf -Name 'manifest.json'
  '[clean] removed manual/manifest.json'
}
'[verify] stock restored (size-verified by Copy-LocalToMtp)'
'ANDROID ROLLBACK COMPLETE'
