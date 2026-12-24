#Requires -Version 5.1
# ScriptVersion: 1.2.1
<#
 Set-LockScreenInfo.ps1
 Builds a lock screen image from the logged-in user's desktop wallpaper plus a service desk
 block and info cards, then applies it via policy + PersonalizationCSP. Run as SYSTEM/admin.
 Run with -Install once (from a saved file) to register a SYSTEM scheduled task.
#>
param([switch]$Install)

# ---- Set these ----
$Phone  = '1800 888 888'
$Portal = 'help.yourorg.com.au'   # <-- your portal URL

# One switch per line on the lock screen. $false hides that line. IP address and SSID are off by default.
$Show = @{
    # Left side
    DeskLabel     = $true   # "IT SERVICE DESK"
    Heading       = $true   # "Need help?"
    Phone         = $true   # "Call <phone>"
    Portal        = $true   # "Portal <url>"
    # Cards ($false removes the whole card, including its sub-text)
    ComputerName  = $true
    IPAddress     = $false  # off by default: visible to anyone at the locked PC
    SignedInAs    = $true
    FreeDisk      = $true
    Uptime        = $true
    # Sub-text lines ($false keeps the card and hides only its small line)
    ADDescription = $true   # under Computer Name
    NetworkType   = $true   # under IP Address: LAN / WLAN
    SSID          = $false  # off by default: Wi-Fi name after "WLAN - " (needs IPAddress and NetworkType)
    Domain        = $true   # under Signed In As
    DiskDetail    = $true   # under Free Disk Space: "of X GB (Y% free)"
    BootTime      = $true   # under Uptime: "Since ..."
}
# -------------------

$OutDir = 'C:\ProgramData\LockInfo'
$null = New-Item $OutDir -ItemType Directory -Force

#region Install
if ($Install) {
    $self = if ($PSCommandPath) { $PSCommandPath } else { $MyInvocation.MyCommand.Path }
    if (-not $self) { throw 'Save the script to a file before using -Install.' }
    Copy-Item $self "$OutDir\Set-LockScreenInfo.ps1" -Force
    $action = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$OutDir\Set-LockScreenInfo.ps1`""
    $triggers = @(
        New-ScheduledTaskTrigger -AtStartup
        New-ScheduledTaskTrigger -AtLogOn
        New-ScheduledTaskTrigger -Once -At (Get-Date) -RepetitionInterval (New-TimeSpan -Minutes 15)
    )
    $principal = New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest
    Register-ScheduledTask -TaskName 'LockScreenInfo' -Action $action -Trigger $triggers -Principal $principal -Force | Out-Null
    Start-ScheduledTask -TaskName 'LockScreenInfo'
    return
}
#endregion

#region Data
function Get-NetworkInfo {
    # Returns IP, connection type (LAN/WLAN) and SSID for the adapter holding the default gateway
    $cfg = Get-NetIPConfiguration | Where-Object { $_.IPv4DefaultGateway -and $_.NetAdapter.Status -eq 'Up' } |
           Select-Object -First 1
    $info = [pscustomobject]@{ IP = $null; Type = ''; SSID = '' }
    if (-not $cfg) { return $info }

    $info.IP = $cfg.IPv4Address.IPAddress
    $na = $cfg.NetAdapter
    $isWifi = ($na.NdisPhysicalMedium -eq 9) -or
              ($na.PhysicalMediaType -match '802\.11') -or
              ($na.InterfaceDescription -match 'Wi-?Fi|Wireless|802\.11')
    if ($isWifi) {
        $info.Type = 'WLAN'
        if ($Show.NetworkType -and $Show.SSID) { try {
            $blocks = (netsh wlan show interfaces) -join "`n" -split "(?m)^\s*$" | Where-Object { $_ -match 'SSID' }
            foreach ($b in $blocks) {
                $name = if ($b -match '(?m)^\s*Name\s*:\s*(.+?)\s*$') { $Matches[1] } else { '' }
                $ssid = if ($b -match '(?m)^\s*SSID\s*:\s*(.+?)\s*$') { $Matches[1] } else { '' }
                if ($ssid -and ($name -eq $cfg.InterfaceAlias -or -not $info.SSID)) { $info.SSID = $ssid }
            }
        } catch {} }
    } else {
        $info.Type = 'LAN'
    }
    $info
}

function Get-LockFacts {
    $os   = Get-CimInstance Win32_OperatingSystem
    $cs   = Get-CimInstance Win32_ComputerSystem
    $disk = Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='$env:SystemDrive'"
    $up   = (Get-Date) - $os.LastBootUpTime

    # AD computer object description (ADSI - no RSAT needed). Empty if not on domain/unreachable
    $location = ''
    if ($Show.ComputerName -and $Show.ADDescription -and $cs.PartOfDomain) {
        try {
            $f = [adsisearcher]"(&(objectCategory=computer)(sAMAccountName=$env:COMPUTERNAME`$))"
            $f.PropertiesToLoad.Add('description') | Out-Null
            $r = $f.FindOne()
            if ($r -and $r.Properties['description'].Count) {
                $t = ([string]$r.Properties['description'][0]).Trim()
                if ($t) { $location = $t }
            }
        } catch {}
    }

    $net = if ($Show.IPAddress) { Get-NetworkInfo } else { [pscustomobject]@{ IP = $null; Type = ''; SSID = '' } }
    $netText = switch ($net.Type) {
        'WLAN'  { if ($net.SSID) { "WLAN - $($net.SSID)" } else { 'WLAN' } }
        'LAN'   { 'LAN' }
        default { '' }
    }

    [pscustomobject]@{
        ComputerName = $env:COMPUTERNAME
        Location     = $location
        SignedInAs   = if ($cs.UserName) { ($cs.UserName -split '\\')[-1] } else { 'No user' }   # username only, no DOMAIN\ prefix
        Domain       = if ($cs.PartOfDomain) { $cs.Domain } else { '' }   # blank (card sub-text hidden) if not domain-joined
        IPAddress    = if ($net.IP) { $net.IP } else { 'Unknown' }
        NetworkType  = $netText
        FreeDisk     = '{0:N1} GB' -f ($disk.FreeSpace/1GB)
        DiskSub      = 'of {0:N0} GB ({1:P0} free)' -f ($disk.Size/1GB), ($disk.FreeSpace/$disk.Size)
        Uptime       = '{0}d {1}h {2}m' -f $up.Days, $up.Hours, $up.Minutes
        BootTime     = $os.LastBootUpTime.ToString('ddd d MMM, HH:mm')
        UserName     = $cs.UserName
    }
}
$facts = Get-LockFacts
#endregion

#region Wallpaper of logged-in user
function Get-UserWallpaper($userName) {
    if (-not $userName) { return $null }
    try {
        $sid  = (New-Object Security.Principal.NTAccount $userName).Translate([Security.Principal.SecurityIdentifier]).Value
        $wp   = (Get-ItemProperty "Registry::HKEY_USERS\$sid\Control Panel\Desktop" -ErrorAction Stop).WallPaper
        if ($wp -and (Test-Path $wp)) { return $wp }
        $prof = (Get-ItemProperty "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList\$sid").ProfileImagePath
        $t    = "$prof\AppData\Roaming\Microsoft\Windows\Themes\TranscodedWallpaper"
        if (Test-Path $t) { return $t }
    } catch {}
    $null
}
$wallpaper = Get-UserWallpaper $facts.UserName
if (-not $wallpaper) { $wallpaper = "$env:windir\Web\Wallpaper\Windows\img0.jpg" }
#endregion

#region Render
Add-Type -AssemblyName System.Drawing
$vc = Get-CimInstance Win32_VideoController | Where-Object CurrentHorizontalResolution | Select-Object -First 1
$W = if ($vc) { [int]$vc.CurrentHorizontalResolution } else { 1920 }
$H = if ($vc) { [int]$vc.CurrentVerticalResolution }   else { 1080 }
$s = [Math]::Min($H / 1080, 1.0 * $W / 1440)   # scale by height, but never wider than the screen allows

$ms  = New-Object IO.MemoryStream (,[IO.File]::ReadAllBytes($wallpaper))
$src = [Drawing.Image]::FromStream($ms)
$bmp = New-Object Drawing.Bitmap $W, $H
$g   = [Drawing.Graphics]::FromImage($bmp)
$g.SmoothingMode = 'AntiAlias'; $g.InterpolationMode = 'HighQualityBicubic'; $g.TextRenderingHint = 'ClearTypeGridFit'

# Cover-fit wallpaper
$scale = [Math]::Max($W / $src.Width, $H / $src.Height)
$dw = $src.Width * $scale; $dh = $src.Height * $scale
$g.DrawImage($src, ($W - $dw)/2, ($H - $dh)/2, $dw, $dh)

# Darken left side for readability
$rect = New-Object Drawing.Rectangle 0, 0, ([int]($W*0.6)), $H
$grad = New-Object Drawing.Drawing2D.LinearGradientBrush $rect, ([Drawing.Color]::FromArgb(200,10,12,20)), ([Drawing.Color]::FromArgb(0,10,12,20)), ([Drawing.Drawing2D.LinearGradientMode]::Horizontal)
$g.FillRectangle($grad, $rect)

function New-Font($name, $size, $style = 'Regular') {
    New-Object Drawing.Font $name, ([single]($size * $s)), ([Drawing.FontStyle]$style), ([Drawing.GraphicsUnit]::Pixel)
}
function New-Rect($x,$y,$w,$h) { New-Object Drawing.RectangleF ([single]$x),([single]$y),([single]$w),([single]$h) }
$bWhite = [Drawing.Brushes]::White
$bGrey  = New-Object Drawing.SolidBrush ([Drawing.Color]::FromArgb(255,170,180,200))
$bAcc   = New-Object Drawing.SolidBrush ([Drawing.Color]::FromArgb(255,150,120,255))
$sf = New-Object Drawing.StringFormat
$sf.Trimming = 'EllipsisCharacter'; $sf.FormatFlags = 'NoWrap'

# ---- Left: service desk ----
$lx = 60 * $s; $ly = 280 * $s   # $ly moves down only for lines that are shown, so there are no gaps
if ($Show.DeskLabel) { $g.DrawString('IT SERVICE DESK', (New-Font 'Segoe UI Semibold' 18), $bAcc,   $lx, $ly);       $ly += 28*$s }
if ($Show.Heading)   { $g.DrawString('Need help?',      (New-Font 'Segoe UI Semibold' 80), $bWhite, $lx - 4*$s, $ly); $ly += 112*$s }
if ($Show.Phone)     { $g.DrawString("Call $Phone",     (New-Font 'Segoe UI Semibold' 36), $bAcc,   $lx, $ly);       $ly += 60*$s }
if ($Show.Portal) {
    $g.DrawString('Portal', (New-Font 'Segoe UI' 20),          $bGrey,  $lx, $ly)
    $g.DrawString($Portal,  (New-Font 'Segoe UI Semibold' 22), $bWhite, $lx + 80*$s, $ly - 3*$s)
}

# ---- Right: info cards ----
function New-RoundRect($x,$y,$w,$h,$r) {
    $p = New-Object Drawing.Drawing2D.GraphicsPath; $d = $r*2
    $p.AddArc($x,$y,$d,$d,180,90); $p.AddArc($x+$w-$d,$y,$d,$d,270,90)
    $p.AddArc($x+$w-$d,$y+$h-$d,$d,$d,0,90); $p.AddArc($x,$y+$h-$d,$d,$d,90,90)
    $p.CloseFigure(); $p
}
# Label, value, sub-text. A List keeps each card as its own array (prevents flattening)
$cards = [System.Collections.Generic.List[object]]::new()
if ($Show.ComputerName) { $cards.Add(@('COMPUTER NAME',   $facts.ComputerName, $(if ($Show.ADDescription) { $facts.Location }))) }
if ($Show.IPAddress)    { $cards.Add(@('IP ADDRESS',      $facts.IPAddress,    $(if ($Show.NetworkType)   { $facts.NetworkType }))) }
if ($Show.SignedInAs)   { $cards.Add(@('SIGNED IN AS',    $facts.SignedInAs,   $(if ($Show.Domain)        { $facts.Domain }))) }
if ($Show.FreeDisk)     { $cards.Add(@('FREE DISK SPACE', $facts.FreeDisk,     $(if ($Show.DiskDetail)    { $facts.DiskSub }))) }
if ($Show.Uptime)       { $cards.Add(@('UPTIME',          $facts.Uptime,       $(if ($Show.BootTime)      { "Since $($facts.BootTime)" }))) }
$cw = [Math]::Min(340*$s, $W*0.26); $ch = 84*$s; $gap = 14*$s
$cx = $W - $cw - [Math]::Max(30*$s, $W*0.02)
$cy = ($H - ($cards.Count*$ch + ($cards.Count-1)*$gap)) / 2
$fLab = New-Font 'Segoe UI Semibold' 13
$fVal = New-Font 'Segoe UI Semibold' 26
$fSub = New-Font 'Segoe UI' 13
$fill = New-Object Drawing.SolidBrush ([Drawing.Color]::FromArgb(185,18,22,34))
$pen  = New-Object Drawing.Pen ([Drawing.Color]::FromArgb(200,140,110,240)), ([single](2*$s))
$tx = $cx + 18*$s; $tw = $cw - 36*$s
foreach ($c in $cards) {
    $p = New-RoundRect $cx $cy $cw $ch (14*$s)
    $g.FillPath($fill, $p); $g.DrawPath($pen, $p)
    $g.DrawString([string]$c[0], $fLab, $bGrey,  (New-Rect $tx ($cy + 8*$s)  $tw (18*$s)), $sf)
    $g.DrawString([string]$c[1], $fVal, $bWhite, (New-Rect $tx ($cy + 24*$s) $tw (34*$s)), $sf)
    if ($c[2]) { $g.DrawString([string]$c[2], $fSub, $bGrey, (New-Rect $tx ($cy + 60*$s) $tw (18*$s)), $sf) }
    $cy += $ch + $gap
}
$g.Dispose()

# Unique filename so Windows doesn't serve a cached image
Get-ChildItem $OutDir -Filter 'lock_*.png' -ErrorAction SilentlyContinue | Remove-Item -Force
$img = Join-Path $OutDir ("lock_{0:yyyyMMddHHmmss}.png" -f (Get-Date))
$bmp.Save($img, [Drawing.Imaging.ImageFormat]::Png)
$bmp.Dispose(); $src.Dispose(); $ms.Dispose()
#endregion

#region Apply
# Policy method (honoured on Enterprise/Education, overrides Spotlight)
$pol = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Personalization'
if (-not (Test-Path $pol)) { New-Item $pol -Force | Out-Null }
Set-ItemProperty $pol -Name LockScreenImage      -Value $img -Type String
Set-ItemProperty $pol -Name NoChangingLockScreen -Value 1    -Type DWord

# PersonalizationCSP as a secondary method
$csp = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\PersonalizationCSP'
if (-not (Test-Path $csp)) { New-Item $csp -Force | Out-Null }
Set-ItemProperty $csp -Name LockScreenImagePath   -Value $img -Type String
Set-ItemProperty $csp -Name LockScreenImageUrl    -Value $img -Type String
Set-ItemProperty $csp -Name LockScreenImageStatus -Value 1    -Type DWord
#endregion
