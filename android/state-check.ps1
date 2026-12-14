# android/state-check.ps1 — pull current phone files and REPORT hashes (no pass/fail), to confirm
# the phone is in a consistent state after an interrupted push.
$ErrorActionPreference = 'Stop'
$P = $PSScriptRoot
$R = Split-Path $P -Parent
. "$R\lib\mtp.ps1"
. "$R\lib\settings.ps1"
$cfg = Get-Content "$P\config.json" -Raw -Encoding UTF8 | ConvertFrom-Json
$vb = "$P\state-check"
New-Item -ItemType Directory -Force -Path $vb | Out-Null
$f = Connect-Mtp -DeviceMatch $Settings.androidMtpDeviceMatch -Segments $Settings.androidMtpFiles
$g = Get-MtpSubfolder -Folder $f -Segments @('gameres')
$c = Get-MtpSubfolder -Folder $g -Segments @('chunks')
foreach ($n in @('manifest.ssra', 'apollo_reslist.flist')) {
  if ($g.ParseName($n)) { Copy-MtpToLocal -MtpFolder $g -Name $n -LocalDir $vb | Out-Null; Write-Output ($n + ' = ' + (Get-FileHash "$vb\$n" -Algorithm SHA256).Hash.ToLower()) }
  else { Write-Output ($n + ' MISSING') }
}
foreach ($n in @('bin_arm64_b01_0.ssrc', 'bin_arm64l_b02_0.ssrc')) {
  if ($c.ParseName($n)) { Copy-MtpToLocal -MtpFolder $c -Name $n -LocalDir $vb | Out-Null; Write-Output ($n + ' = ' + (Get-FileHash "$vb\$n" -Algorithm SHA256).Hash.ToLower()) }
  else { Write-Output ($n + ' MISSING') }
}
if ($f.ParseName('manual')) {
  $m = Get-MtpSubfolder -Folder $f -Segments @('manual')
  Copy-MtpToLocal -MtpFolder $m -Name 'manifest.json' -LocalDir $vb | Out-Null
  Write-Output ('manual/manifest.json = ' + (Get-Content "$vb\manifest.json" -Raw).Trim())
} else { Write-Output 'manual MISSING' }
'STATE CHECK DONE'
