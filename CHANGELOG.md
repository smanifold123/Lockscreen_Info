# Changelog

Latest release first. Version numbers match `# ScriptVersion` in `Set-LockScreenInfo.ps1` and `$RequiredVersion` in `Intune/Detection-Script.ps1`.

## 1.2.1 - 2026-12-24

Built on 1.2.

### Added
- `$Show` block at the top of the script: one switch for each line on the lock screen (service desk label, heading, phone, portal, each card and each sub-text). Hidden IP address, SSID and AD description are not looked up.

### Changed
- **IP Address** card and Wi-Fi **SSID** are hidden by default. Set `IPAddress` and `SSID` to `$true` to show them.
- Left-side lines move up when a line above them is hidden. Cards re-centre when a card is hidden.
- `ScriptVersion` and `$RequiredVersion` bumped to 1.2.1, so Intune detection fails on other versions and reinstalls.
- README updated for the new switches.

## 1.2 - 2026-12-18

### Added
- Domain shown as sub-text on the **Signed In As** card. It uses the domain the computer is joined to (DNS form, e.g. `lab.local`) and is hidden when the PC isn't domain-joined.

### Changed
- `ScriptVersion` and `$RequiredVersion` bumped to 1.2, so Intune detection fails on 1.1 and reinstalls.
- README updated to describe the new sub-text.

## 1.1 - 2026-12-18

### Changed
- **Signed In As** shows the username only, without the `DOMAIN\` or `COMPUTER\` prefix. This fixes truncation (`DESKTOP-6OPB0M9\T…`) seen on a physical laptop. The full account name is still used internally for the wallpaper lookup.
- Service desk phone number set to `1800 888 888` in the script and README.
- `ScriptVersion` and `$RequiredVersion` bumped to 1.1.

## 1.0 - 2026-12-18

First packaged release (`LockScreenInfo.zip`).

### Added
- `Source/Uninstall.ps1`: removes the scheduled task, policy and PersonalizationCSP values, and `C:\ProgramData\LockInfo`.
- `Intune/Detection-Script.ps1`: custom detection rule (checks the deployed script, the scheduled task and the script version).
- `Intune/Requirement-Script.ps1`: optional requirement rule limiting the app to Enterprise/Education editions.
- `README.md`: configuration, manual usage, Intune Win32 and SCCM settings, requirement and detection rules, update process and troubleshooting.
- `# ScriptVersion` marker in the script, used by detection to push updates.

### Changed
- `-Install` now works from a saved file and throws a clear error if the script is unsaved (for example an ISE tab).

## 0.x (pre-release) - 2026-12-11 to 2026-12-18

Development iterations tested on lab VMs and a physical laptop. Not packaged or deployed.

### Added
- Initial script modelled on the PowerBGInfo lock screen idea: renders the signed-in user's desktop wallpaper with an info panel and applies it as the lock screen. Runs as SYSTEM via a scheduled task (startup, logon, periodic).
- Data: computer name (hostname), signed-in user, IP address, free disk space, uptime, and the AD computer object description (read through ADSI, no RSAT needed).
- Service desk block on the left: "Need help?", phone number and portal URL.
- Info cards on the right, replacing the single panel, pinned to the right edge.
- Description shown as sub-text on the **Computer Name** card, hidden when the PC isn't domain-joined or AD is unreachable.
- **IP Address** card sub-text showing `LAN`, or `WLAN - <SSID>` on Wi-Fi. Verified on a physical laptop (`WLAN - UniFi`).
- Apply region writes both the Personalization policy (`LockScreenImage`, `NoChangingLockScreen`) and PersonalizationCSP values.

### Changed
- Removed from the original design: asset tag, Windows build version and the monitoring/service status feed.
- Scheduled task refresh interval reduced from hourly to every 15 minutes.
- Layout: service desk block moved up and reduced in size; cards narrowed and scaled to the screen width so they aren't hidden behind the sign-in box; long values truncate with an ellipsis.

### Fixed
- Cards rendering one character each, caused by PowerShell flattening the `$cards` array. Each card is now kept as its own array using the leading comma.
- Lock screen not applying after a partial ISE run (registry keys never written). Apply now writes the policy and CSP keys in the same run.

## Known issues
- The lock screen is a static image, so cards are a snapshot from the last run (up to 15 minutes old) and refresh the next time the screen locks.
- Windows Spotlight captions (search icons, "Like what you see?") can still show over the image on some devices. Not addressed in the script; a Group Policy to disable Spotlight features is expected to cover it in the corporate environment.
- Fast Startup makes uptime count from the last full boot, not the last shutdown.
