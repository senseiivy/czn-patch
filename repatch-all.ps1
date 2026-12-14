# repatch-all.ps1 — ONE-STEP dual-platform re-patch (PC + Android).
# Run from the toolkit root after BOTH games updated. Preconditions:
#   PC:     WeGame game closed, gameres files restored to stock (use WeGame "repair" if needed).
#   Android: phone unlocked, USB File-Transfer (MTP) mode, game closed.
# Usage:
#   powershell -ExecutionPolicy Bypass -File repatch-all.ps1            # both
#   powershell -ExecutionPolicy Bypass -File repatch-all.ps1 -PcOnly
#   powershell -ExecutionPolicy Bypass -File repatch-all.ps1 -AndroidOnly
param([switch]$PcOnly, [switch]$AndroidOnly)
$ErrorActionPreference = 'Stop'
$ROOT = $PSScriptRoot
$doPc = -not $AndroidOnly
$doAndroid = -not $PcOnly

if ($doPc) {
  '==================== PC ===================='
  & "$ROOT\pc\repatch.ps1"
}
if ($doAndroid) {
  '================== ANDROID =================='
  & "$ROOT\android\repatch.ps1"
}
'REPATCH-ALL COMPLETE — launch both games to verify international art.'
