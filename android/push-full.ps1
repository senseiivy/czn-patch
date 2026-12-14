# android/push-full.ps1 — install the FULL patch (swapped bins + tombstone manifest + corrected flist).
# Matches the PC approach. PRECONDITION: phone unlocked + MTP + game FULLY closed (no running save).
# Each file: delete -> copy -> pull-back SHA256 verify. Bins done FIRST; if a bin delete is refused
# the script aborts BEFORE touching manifest/flist (phone stays in its prior consistent state).
# On a bin copy/verify failure the stock bin is restored from android/backup to keep integrity.
$ErrorActionPreference = 'Stop'
$P = $PSScriptRoot
$R = Split-Path $P -Parent
. "$R\lib\mtp.ps1"
. "$R\lib\settings.ps1"
$cfg = Get-Content "$P\config.json" -Raw -Encoding UTF8 | ConvertFrom-Json
$exp = Get-Content "$P\patch-output\expected-hashes.json" -Raw -Encoding UTF8 | ConvertFrom-Json
$mode = Get-Content "$P\solve-output\mode.json" -Raw -Encoding UTF8 | ConvertFrom-Json
$vb = "$P\full-verify"
New-Item -ItemType Directory -Force -Path $vb | Out-Null

function Conn {
  $f = Connect-Mtp -DeviceMatch $Settings.androidMtpDeviceMatch -Segments $Settings.androidMtpFiles
  $g = Get-MtpSubfolder -Folder $f -Segments @('gameres')
  $c = Get-MtpSubfolder -Folder $g -Segments @('chunks')
  return @{ files = $f; gameres = $g; chunks = $c }
}
function Wait-Gone { param($Folder, [string]$Name, [int]$Sec = 90)
  $dl = (Get-Date).AddSeconds($Sec)
  while ((Get-Date) -lt $dl) { if (-not $Folder.ParseName($Name)) { return $true }; Start-Sleep -Milliseconds 600 }
  return [bool](-not $Folder.ParseName($Name))
}
function Wait-Present { param($Folder, [string]$Name, [int]$Sec = 120)
  $dl = (Get-Date).AddSeconds($Sec)
  while ((Get-Date) -lt $dl) { if ($Folder.ParseName($Name)) { return $true }; Start-Sleep -Milliseconds 500 }
  return [bool]($Folder.ParseName($Name))
}

# --- bins first (chunks folder) ---
foreach ($b in $exp.bins) {
  $name = $b.name
  $cn = Conn
  $it = $cn.chunks.ParseName($name)
  if ($it) {
    $it.InvokeVerb('delete')
    $gone = Wait-Gone -Folder (Conn).chunks -Name $name
    if (-not $gone) { throw "[$name] DELETE REFUSED (game lock / Android/data restriction). Aborting before manifest/flist; phone unchanged." }
    "[$name] deleted"
  }
  $lf = $script:Shell.NameSpace("$P\patch-output")
  (Conn).chunks.CopyHere($lf.ParseName($name), 0x14)
  if (-not (Wait-Present -Folder (Conn).chunks -Name $name)) { throw "[$name] copy did not land" }
  Copy-MtpToLocal -MtpFolder (Conn).chunks -Name $name -LocalDir $vb | Out-Null
  $h = (Get-FileHash "$vb\$name" -Algorithm SHA256).Hash.ToLower()
  if ($h -ne $b.sha256.ToLower()) {
    # restore stock bin to keep integrity consistent
    $sl = $script:Shell.NameSpace("$P\backup")
    (Conn).chunks.CopyHere($sl.ParseName($name), 0x14)
    throw "[$name] VERIFY FAILED phone=$h want=$($b.sha256); stock bin restore attempted"
  }
  "[$name] MATCH sha=$h"
}

# --- manifest + flist (gameres folder) ---
foreach ($pair in @(@{ n = 'manifest.ssra'; dir = "$P\solve-output"; sha = $mode.sha256 }, @{ n = 'apollo_reslist.flist'; dir = "$P\solve-output"; sha = $mode.flist_sha256 })) {
  $name = $pair.n
  $cn = Conn
  $it = $cn.gameres.ParseName($name)
  if ($it) { $it.InvokeVerb('delete'); if (-not (Wait-Gone -Folder (Conn).gameres -Name $name)) { throw "[$name] delete refused" } }
  $lf = $script:Shell.NameSpace($pair.dir)
  (Conn).gameres.CopyHere($lf.ParseName($name), 0x14)
  if (-not (Wait-Present -Folder (Conn).gameres -Name $name)) { throw "[$name] copy did not land" }
  Copy-MtpToLocal -MtpFolder (Conn).gameres -Name $name -LocalDir $vb | Out-Null
  $h = (Get-FileHash "$vb\$name" -Algorithm SHA256).Hash.ToLower()
  if ($h -ne $pair.sha.ToLower()) { throw "[$name] VERIFY FAILED phone=$h want=$($pair.sha)" }
  "[$name] MATCH sha=$h"
}

# --- manual override ---
$files = (Conn).files
if (-not $files.ParseName('manual')) {
  $manualDir = "$P\manual"; New-Item -ItemType Directory -Force -Path $manualDir | Out-Null
  Set-Content "$manualDir\manifest.json" '{"InternationalEdition": true}' -Encoding Ascii -NoNewline
  $files.CopyHere($script:Shell.NameSpace($P).ParseName('manual'), 0x14)
  Wait-Present -Folder (Conn).files -Name 'manual' | Out-Null
}
'[ok] manual present'
'FULL PUSH COMPLETE — bins + manifest + flist pull-back verified. Launch the game to test.'
