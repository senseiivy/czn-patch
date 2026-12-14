# android/push-tomb-only.ps1 — install the TOMBSTONE-ONLY patch (manifest + corrected flist).
# Bins are LEFT STOCK (MTP refuses to overwrite them; tombstone manifest keeps stock bin references,
# and the flist bin md5 already match stock bins -> integrity-consistent). manual override ensured.
# PRECONDITION: phone unlocked + MTP + game closed. Pull-back SHA256 verifies each written file.
$ErrorActionPreference = 'Stop'
$P = $PSScriptRoot
$R = Split-Path $P -Parent
. "$R\lib\mtp.ps1"
. "$R\lib\settings.ps1"
$cfg = Get-Content "$P\config.json" -Raw -Encoding UTF8 | ConvertFrom-Json
$meta = Get-Content "$P\tomb-output\info.json" -Raw -Encoding UTF8 | ConvertFrom-Json
$vb = "$P\tomb-verify"
New-Item -ItemType Directory -Force -Path $vb | Out-Null

function GF {
  $f = Connect-Mtp -DeviceMatch $Settings.androidMtpDeviceMatch -Segments $Settings.androidMtpFiles
  $g = Get-MtpSubfolder -Folder $f -Segments @('gameres')
  return @{ files = $f; gameres = $g }
}
function Replace-Verify {
  param($Folder, [string]$LocalDir, [string]$Name, [string]$WantSha)
  $it = $Folder.ParseName($Name)
  if ($it) {
    $it.InvokeVerb('delete')
    $dl = (Get-Date).AddSeconds(90)
    while ((Get-Date) -lt $dl) { if (-not (GF).gameres.ParseName($Name)) { break }; Start-Sleep -Milliseconds 600 }
    if ((GF).gameres.ParseName($Name)) { throw "[$Name] delete did not take effect" }
  }
  $lf = $script:Shell.NameSpace($LocalDir)
  (GF).gameres.CopyHere($lf.ParseName($Name), 0x14)
  $dl = (Get-Date).AddSeconds(120)
  while ((Get-Date) -lt $dl) { if ((GF).gameres.ParseName($Name)) { break }; Start-Sleep -Milliseconds 500 }
  Copy-MtpToLocal -MtpFolder (GF).gameres -Name $Name -LocalDir $vb | Out-Null
  $h = (Get-FileHash "$vb\$Name" -Algorithm SHA256).Hash.ToLower()
  if ($h -ne $WantSha.ToLower()) { throw "[$Name] VERIFY FAILED phone=$h want=$WantSha" }
  "[$Name] MATCH sha=$h"
}

Replace-Verify -Folder (GF).gameres -LocalDir "$P\tomb-output" -Name 'manifest.ssra' -WantSha $meta.manifest.sha256
Replace-Verify -Folder (GF).gameres -LocalDir "$P\tomb-output" -Name 'apollo_reslist.flist' -WantSha $meta.flist.sha256

# ensure manual override present
$files = (GF).files
if (-not $files.ParseName('manual')) {
  $manualDir = "$P\manual"; New-Item -ItemType Directory -Force -Path $manualDir | Out-Null
  Set-Content "$manualDir\manifest.json" '{"InternationalEdition": true}' -Encoding Ascii -NoNewline
  $files.CopyHere($script:Shell.NameSpace($P).ParseName('manual'), 0x14)
  $dl = (Get-Date).AddSeconds(60); while ((Get-Date) -lt $dl) { if ((GF).files.ParseName('manual')) { break }; Start-Sleep -Milliseconds 500 }
}
'[ok] manual present'
'TOMB-ONLY PUSH COMPLETE — manifest + flist pull-back verified; bins left stock. Launch the game to test.'
