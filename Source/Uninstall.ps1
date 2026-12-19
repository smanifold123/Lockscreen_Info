#Requires -Version 5.1
# Removes the LockInfo scheduled task, lock screen policy/CSP values and generated files.
$ErrorActionPreference = 'SilentlyContinue'

# 1. Scheduled task
Stop-ScheduledTask       -TaskName 'LockScreenInfo'
Unregister-ScheduledTask -TaskName 'LockScreenInfo' -Confirm:$false

# 2. Policy values (this is what reverts the lock screen)
$pol = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Personalization'
Remove-ItemProperty $pol -Name LockScreenImage, NoChangingLockScreen -Force
if (Test-Path $pol) {
    $p = Get-Item $pol
    if (-not $p.Property -and -not (Get-ChildItem $pol)) { Remove-Item $pol -Force }  # remove key only if empty
}

# 3. PersonalizationCSP values
$csp = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\PersonalizationCSP'
Remove-ItemProperty $csp -Name LockScreenImagePath, LockScreenImageUrl, LockScreenImageStatus -Force

# 4. Files
Remove-Item 'C:\ProgramData\LockInfo' -Recurse -Force

exit 0
