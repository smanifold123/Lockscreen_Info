# Intune custom detection script. Detected = exit 0 AND something written to STDOUT.
# Paste into the app's detection rule (not packaged in the .intunewin).
$RequiredVersion = '1.2.1'   # must match "# ScriptVersion: 1.2.1" in Set-LockScreenInfo.ps1; bump to push updates
$file = 'C:\ProgramData\LockInfo\Set-LockScreenInfo.ps1'

try {
    if (-not (Test-Path $file)) { exit 1 }
    if (-not (Get-ScheduledTask -TaskName 'LockScreenInfo' -ErrorAction SilentlyContinue)) { exit 1 }
    if (-not (Select-String -Path $file -Pattern "^# ScriptVersion: $([regex]::Escape($RequiredVersion))\s*$" -Quiet)) { exit 1 }
    Write-Output "LockScreenInfo $RequiredVersion detected"
    exit 0
} catch { exit 1 }
