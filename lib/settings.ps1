# lib/settings.ps1 — load machine-specific settings from the toolkit root settings.json.
# Dot-source from any .ps1:  . "$ROOT\lib\settings.ps1"
# Exposes $Settings.nodeExe / .pcGameProd / .androidMtpDeviceMatch / .androidMtpFiles.
# settings.json is user-specific (gitignored); copy settings.example.json to create it.
$ErrorActionPreference = 'Stop'
$script:SettingsRoot = Split-Path $PSScriptRoot -Parent
$settingsPath = Join-Path $script:SettingsRoot 'settings.json'
if (-not (Test-Path $settingsPath)) {
  throw "settings.json not found at $settingsPath. Copy settings.example.json to settings.json and fill in your paths."
}
$script:Settings = Get-Content $settingsPath -Raw -Encoding UTF8 | ConvertFrom-Json
if (-not $script:Settings.nodeExe) { throw 'settings.json: nodeExe is required' }
