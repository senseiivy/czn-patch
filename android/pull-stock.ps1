# android/pull-stock.ps1 — pull the phone's CURRENT stock files into android/stock/ over MTP.
# Run after a game update (or first setup). Phone: unlocked, USB File-Transfer (MTP) mode, game closed.
# Pulls: gameres/manifest.ssra, gameres/shadow/manifest.ssra, gameres/apollo_reslist.flist,
#        gameres/chunks/<binNames>. (bin_arm_b03_0 is an orphan not in the manifest -> not pulled.)
$ErrorActionPreference = 'Stop'
$P = $PSScriptRoot
$ROOT = Split-Path $P -Parent
. "$ROOT\lib\mtp.ps1"
. "$ROOT\lib\settings.ps1"
$cfg = Get-Content "$P\config.json" -Raw -Encoding UTF8 | ConvertFrom-Json
$stock = "$P\stock"
New-Item -ItemType Directory -Force -Path $stock | Out-Null

$files = Connect-Mtp -DeviceMatch $Settings.androidMtpDeviceMatch -Segments $Settings.androidMtpFiles
$gameres = Get-MtpSubfolder -Folder $files -Segments @('gameres')
$chunks = Get-MtpSubfolder -Folder $gameres -Segments @('chunks')
$shadow = Get-MtpSubfolder -Folder $gameres -Segments @('shadow')

'[pull] manifest.ssra'
Copy-MtpToLocal -MtpFolder $gameres -Name 'manifest.ssra' -LocalDir $stock | Out-Null
'[pull] shadow/manifest.ssra -> shadow-manifest.ssra'
$tmpShadow = "$P\_shadowtmp"; New-Item -ItemType Directory -Force -Path $tmpShadow | Out-Null
Copy-MtpToLocal -MtpFolder $shadow -Name 'manifest.ssra' -LocalDir $tmpShadow | Out-Null
Move-Item "$tmpShadow\manifest.ssra" "$stock\shadow-manifest.ssra" -Force
Remove-Item $tmpShadow -Recurse -Force
'[pull] apollo_reslist.flist'
Copy-MtpToLocal -MtpFolder $gameres -Name 'apollo_reslist.flist' -LocalDir $stock | Out-Null
foreach ($b in $cfg.binNames) {
  "[pull] chunks/$b"
  Copy-MtpToLocal -MtpFolder $chunks -Name $b -LocalDir $stock | Out-Null
}

$info = @{ pulled_at = (Get-Date).ToString('o'); files = @{} }
foreach ($f in @('manifest.ssra','shadow-manifest.ssra','apollo_reslist.flist') + $cfg.binNames) {
  $fp = Join-Path $stock $f
  $info.files[$f] = @{ bytes = (Get-Item $fp).Length; sha256 = (Get-FileHash $fp -Algorithm SHA256).Hash.ToLower() }
}
$info | ConvertTo-Json -Depth 6 | Set-Content "$stock\stock-info.json" -Encoding UTF8
'[ok] stock pulled + hashed -> android/stock/'
'PULL-STOCK COMPLETE'
