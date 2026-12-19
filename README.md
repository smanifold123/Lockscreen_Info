# LockScreenInfo

Generates a Windows 11 lock screen image from the signed-in user's desktop wallpaper, overlaid with a service desk block (phone and portal) and live info cards. A SYSTEM scheduled task refreshes it every 15 minutes.

**Info cards:** computer name (with AD computer description), IP address (LAN, or WLAN with SSID), signed-in user (username only, with the domain as sub-text; sub-text hidden if the PC isn't domain-joined), free disk space, uptime.

**Service desk phone:** 1800 888 888 (set via `$Phone`).

## Contents

| Path | Purpose |
|---|---|
| `Source/Set-LockScreenInfo.ps1` | Main script. `-Install` registers the scheduled task |
| `Source/Uninstall.ps1` | Removes the task, policy/CSP values and files |
| `Intune/Detection-Script.ps1` | Intune custom detection rule (paste into console) |
| `Intune/Requirement-Script.ps1` | Optional Intune requirement rule (paste into console) |

Only the `Source` folder is packaged. The `Intune` scripts are pasted into the Intune console.

## Configure

Edit the top of `Set-LockScreenInfo.ps1`:

```powershell
$Phone  = '1800 888 888'
$Portal = 'help.yourorg.com.au'
```

Layout (positions, sizes, colours) is in the `#region Render` block. The service desk block position is `$ly`, card size is `$cw` / `$ch`.

## How it works

1. Reads data: hostname, AD description (ADSI, no RSAT), user, IP, LAN/WLAN and SSID, disk, uptime.
2. Finds the signed-in user's wallpaper from their registry hive and renders a PNG at screen resolution to `C:\ProgramData\LockInfo\lock_<timestamp>.png`.
3. Applies it via the Personalization policy and PersonalizationCSP registry values.
4. Scheduled task `LockScreenInfo` (SYSTEM) runs at startup, at logon and every 15 minutes.

The lock screen is a static image. Cards are a snapshot from the last run and Windows only reloads the image the next time the screen locks.

## Requirements

- Windows 11 22H2 or later, 64-bit, **Enterprise or Education**. Pro may ignore the lock screen policy; test before relying on it.
- Runs as SYSTEM or elevated admin.
- No Windows Spotlight or conflicting GPO/Intune lock screen policy.

## Manual usage (testing)

From an elevated PowerShell prompt, with the script saved to a file (not an unsaved ISE tab):

```powershell
# One-off render and apply
.\Set-LockScreenInfo.ps1

# Register the scheduled task (copies script to C:\ProgramData\LockInfo)
.\Set-LockScreenInfo.ps1 -Install

# Remove everything
.\Uninstall.ps1
```

Press Win+L to see the result. A reboot or sign-out may be needed the first time.

## Intune Win32 app

### Package

```
IntuneWinAppUtil.exe -c <path>\Source -s Set-LockScreenInfo.ps1 -o <path>\Out
```

### App information
Name: `Lock Screen Info`. Add a description and publisher as required.

### Program

| Setting | Value |
|---|---|
| Install command | `powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Set-LockScreenInfo.ps1 -Install` |
| Uninstall command | `powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Uninstall.ps1` |
| Install behavior | System |
| Device restart behavior | No specific action |
| Return codes | Defaults (0 = success) |

### Requirements

| Rule | Value |
|---|---|
| Operating system architecture | 64-bit |
| Minimum operating system | Windows 11 22H2 |
| Additional rule: script | `Intune/Requirement-Script.ps1` |

Requirement script settings:
- Run script as 32-bit process: **No**
- Run this script using the logged on credentials: **No**
- Enforce script signature check: No (Yes only if signed)
- Output data type: String, Operator: Equals, Value: `Yes`

### Detection rule

- Rules format: Use a custom detection script
- Script file: `Intune/Detection-Script.ps1`
- Run script as 32-bit process: **No**
- Enforce script signature check: No (Yes only if signed)

The 32-bit setting matters. A 32-bit host can't see the 64-bit registry and scheduled task views correctly, so detection can fail.

### Assignment
Assign as **Required** to a device group (this is a device-context app).

## SCCM application

| Setting | Value |
|---|---|
| Source content | The `Source` folder |
| Install program | `powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Set-LockScreenInfo.ps1 -Install` |
| Uninstall program | `powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Uninstall.ps1` |
| Installation behavior | Install for system |
| Logon requirement | Whether or not a user is logged on |
| Run mode | Run with administrative rights |
| Detection method | Script: contents of `Intune/Detection-Script.ps1` (PowerShell) |
| Requirement | Global condition: OS Windows 11 64-bit; optional script condition from `Requirement-Script.ps1` |

## Updating

1. Edit `Set-LockScreenInfo.ps1`.
2. Bump the version line (currently `# ScriptVersion: 1.2`) and `$RequiredVersion` in `Detection-Script.ps1` to match.
3. Re-package and upload the new `.intunewin` (or update SCCM content). Devices fail detection on the old version and reinstall.

## Troubleshooting

| Symptom | Check |
|---|---|
| Default or Spotlight image still shows | Edition (must be Enterprise/Education); Settings > Personalization > Lock screen set to Picture; conflicting GPO/Intune policy; reboot once |
| PNG exists but registry keys missing | The Apply region didn't run. Re-run the whole saved file elevated and check for red errors |
| `-Install` throws "Save the script to a file" | Running from an unsaved ISE tab. Save first |
| Cards show one character each | Old script version; `$cards` must use the leading-comma `,@(...)` form (already fixed here) |
| WLAN shown without SSID | Windows 11 24H2+ hides SSID without Location services as SYSTEM. Enable Location services, or switch to reading the SSID from the WLAN profile |
| AD description blank | PC not domain-joined or DC unreachable at run time. It fills in on the next run |
| Uptime looks wrong | Fast Startup counts from the last full boot. `powercfg /h off` disables it |

Useful checks:

```powershell
Get-ChildItem C:\ProgramData\LockInfo
Get-ItemProperty 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Personalization' | Select LockScreenImage, NoChangingLockScreen
Get-ScheduledTask -TaskName LockScreenInfo | Get-ScheduledTaskInfo
```

## Uninstall behaviour

`Uninstall.ps1` removes the scheduled task, the policy and CSP values, and `C:\ProgramData\LockInfo`. The lock screen reverts on the next lock or reboot.

`NoChangingLockScreen = 1` stops users changing the lock screen while installed. Remove that line from the Apply region if you don't want it.

## Notes

- Test the WLAN path on a physical laptop; VMs are typically wired.
- If you deploy via GPO or SCCM, consider code-signing the scripts so you can use `AllSigned` instead of `Bypass`.
