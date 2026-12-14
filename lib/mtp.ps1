# lib/mtp.ps1 — shared MTP (Windows Portable Devices via Shell COM) helpers for the Android side.
# Dot-source from android/*.ps1:  . "$ROOT\lib\mtp.ps1"
# The phone is exposed as a portable device under "This PC" (Shell NameSpace 17). We navigate by
# name segments (no drive letter). Read / write / delete were all verified working on this machine.
# NOTE: MTP CopyHere is asynchronous; every transfer is followed by a size-verified poll.

$script:Shell = New-Object -ComObject Shell.Application

function Connect-Mtp {
  param([string]$DeviceMatch, [string[]]$Segments)
  $computer = $script:Shell.NameSpace(17)            # ssfDRIVES = This PC
  if (-not $computer) { throw 'cannot open This PC namespace' }
  $device = $computer.Items() | Where-Object { $_.Name -match $DeviceMatch } | Select-Object -First 1
  if (-not $device) {
    # Fallback: the phone is the portable device whose storage contains an 'Android' folder.
    # Robust against a garbled / changed decorative device name.
    foreach ($it in $computer.Items()) {
      if ($it.IsFolder) {
        $f = $it.GetFolder
        foreach ($sub in $f.Items()) {
          if ($sub.IsFolder -and $sub.GetFolder.ParseName('Android')) { $device = $it; break }
        }
      }
      if ($device) { break }
    }
  }
  if (-not $device) { throw "MTP device not found (match '$DeviceMatch'). Connect the phone, unlock it, and choose File Transfer (MTP) mode." }
  $folder = $device.GetFolder
  foreach ($seg in $Segments) {
    $item = $folder.ParseName($seg)
    if (-not $item) { throw "MTP path segment not found: '$seg' (is the game installed / phone unlocked?)" }
    $folder = $item.GetFolder
  }
  return $folder
}

# Find the device's internal-storage root WITHOUT a localized folder name literal
# (e.g. '内部存储'): it is the top-level folder that contains an 'Android' subfolder.
# Avoids PowerShell 5.1 ANSI/UTF-8 script-encoding issues with non-ASCII literals.
function Get-MtpStorageRoot {
  param($Device)
  foreach ($it in $Device.Items()) {
    if ($it.IsFolder) {
      $f = $it.GetFolder
      if ($f.ParseName('Android')) { return $f }
    }
  }
  throw 'internal storage root (top-level folder containing Android) not found on device'
}

function Get-MtpSubfolder {
  param($Folder, [string[]]$Segments)
  $f = $Folder
  foreach ($seg in $Segments) {
    $item = $f.ParseName($seg)
    if (-not $item) { throw "MTP subfolder not found: '$seg'" }
    $f = $item.GetFolder
  }
  return $f
}

function Wait-MtpItem {
  param($Folder, [string]$Name, [long]$ExpectedSize = -1, [int]$TimeoutSec = 120, [switch]$WantGone)
  $deadline = (Get-Date).AddSeconds($TimeoutSec)
  $zeroSeen = 0
  while ((Get-Date) -lt $deadline) {
    $item = $Folder.ParseName($Name)
    if ($WantGone) { if (-not $item) { return $true } }
    elseif ($item) {
      if ($ExpectedSize -lt 0) { return $item }
      if ($item.Size -eq $ExpectedSize) { return $item }
      # MTP sometimes reports Size=0 for a present file; accept existence after it persists ~2s.
      if ($item.Size -eq 0) { $zeroSeen++; if ($zeroSeen -ge 5) { return $item } } else { $zeroSeen = 0 }
    }
    Start-Sleep -Milliseconds 400
  }
  if ($WantGone) { throw "MTP item still present after delete: $Name" }
  throw "MTP transfer timeout / size mismatch: $Name (expected $ExpectedSize)"
}

function Copy-MtpToLocal {
  param($MtpFolder, [string]$Name, [string]$LocalDir)
  $item = $MtpFolder.ParseName($Name)
  if (-not $item) { throw "MTP source missing: $Name" }
  New-Item -ItemType Directory -Force -Path $LocalDir | Out-Null
  $localPath = Join-Path $LocalDir $Name
  if (Test-Path $localPath) { Remove-Item $localPath -Force }
  $localFolder = $script:Shell.NameSpace($LocalDir)
  $localFolder.CopyHere($item, 0x14)
  # MTP FolderItem.Size is unreliable on this device (reports 0 for every file), so we
  # detect completion by LOCAL file size stability instead of comparing to the MTP size.
  $deadline = (Get-Date).AddSeconds(300)
  $lastLen = -1; $stable = 0
  while ((Get-Date) -lt $deadline) {
    if (Test-Path $localPath) {
      $len = (Get-Item $localPath).Length
      if ($len -gt 0 -and $len -eq $lastLen) { $stable++; if ($stable -ge 3) { return $localPath } }
      else { $stable = 0 }
      $lastLen = $len
    }
    Start-Sleep -Milliseconds 500
  }
  throw "MTP pull timeout: $Name"
}

function Copy-LocalToMtp {
  param([string]$LocalDir, [string]$Name, $MtpFolder, [switch]$Overwrite)
  $localPath = Join-Path $LocalDir $Name
  if (-not (Test-Path $localPath)) { throw "local source missing: $localPath" }
  $size = (Get-Item $localPath).Length
  if ($Overwrite) {
    $existing = $MtpFolder.ParseName($Name)
    if ($existing) { $existing.InvokeVerb('delete'); Wait-MtpItem -Folder $MtpFolder -Name $Name -WantGone | Out-Null }
  }
  $localFolder = $script:Shell.NameSpace($LocalDir)
  $localItem = $localFolder.ParseName($Name)
  $MtpFolder.CopyHere($localItem, 0x14)
  Wait-MtpItem -Folder $MtpFolder -Name $Name -ExpectedSize $size | Out-Null
  return $size
}

function Remove-MtpFile {
  param($MtpFolder, [string]$Name)
  $item = $MtpFolder.ParseName($Name)
  if ($item) { $item.InvokeVerb('delete'); Wait-MtpItem -Folder $MtpFolder -Name $Name -WantGone | Out-Null }
}
