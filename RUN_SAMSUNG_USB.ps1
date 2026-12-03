param([string]$Device, [switch]$Sandbox)
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
$health = Invoke-RestMethod 'http://127.0.0.1:8000/health' -TimeoutSec 5
if ($health.version -ne '1.2.0') { throw 'This is an older backend. Restart START_BACKEND.ps1 after installing the update.' }
if ($health.status -ne 'ok') { throw 'Start the backend in a separate terminal first.' }
$dispatch = Invoke-RestMethod 'http://127.0.0.1:8000/api/sos/config' -TimeoutSec 5
if ($Sandbox -and ($dispatch.mode -ne 'sandbox' -or $dispatch.ambulance_flow -ne 2)) {
    throw 'Port 8000 must serve the current SOS sandbox. Run START_AMBULANCE_SANDBOX.ps1.'
}
$adb = Join-Path $env:LOCALAPPDATA 'Android\Sdk\platform-tools\adb.exe'
if (!(Test-Path $adb)) { $adb = (Get-Command adb -ErrorAction Stop).Source }
if (!$Device) {
    $connected = @(& $adb devices | ForEach-Object {
        if ($_ -match '^([^\s]+)\s+device\s*$') { $Matches[1] }
    })
    if ($connected.Count -ne 1) {
        throw 'Connect and authorize one phone over USB, or provide its serial with -Device.'
    }
    $Device = $connected[0]
}
& $adb -s $Device reverse tcp:18000 tcp:8000
if ($LASTEXITCODE -ne 0) { throw 'USB mapping failed. Reconnect, unlock the phone and allow USB debugging.' }
& flutter run -d $Device --dart-define=API_BASE_URL=http://127.0.0.1:18000
if ($LASTEXITCODE -ne 0) { throw 'Flutter could not launch Med.ai on the phone.' }
