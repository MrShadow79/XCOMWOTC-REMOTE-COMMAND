# XCOM 2: Remote Command -- portable Windows PowerShell launcher
# Version 0.7.1 expanded themes. Based on v0.7.0; Steam engine, AML, cursor and mod bridge unchanged.
# Invites are hosted directly by the bundled first-run Steam integration helper.
# Helper source is downloaded from an immutable MIT-licensed upstream revision
# and compiled using the compiler included with Windows .NET Framework 4.x.
# Does not invoke or require a RemotePlayForever installation.

#Requires -Version 5.1
param([switch]$OpenInvites)
$ErrorActionPreference = 'Stop'

try {
    Add-Type -AssemblyName System.Windows.Forms
    Add-Type -AssemblyName System.Drawing
} catch {
    Write-Host "Windows Forms could not be loaded. Remote Command requires Windows desktop." -ForegroundColor Red
    exit 1
}
[System.Windows.Forms.Application]::EnableVisualStyles()
# Do not open a second host GUI if the user already has one running.
# Both normal desktop use and the opt-in background agent honor this lock.
$script:uiMutex = $null
$script:uiMutexOwned = $false
try {
    $newMutex = $false
    $script:uiMutex = [System.Threading.Mutex]::new($true, 'Local\XCOM2RemoteCommand-GUI', [ref]$newMutex)
    $script:uiMutexOwned = $newMutex
    if (-not $newMutex) { exit 0 }
} catch {
    Write-Host ('Cannot establish GUI single-instance lock: ' + $_.Exception.Message)
    exit 1
}


$script:appDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$script:dataDir = Join-Path $env:LOCALAPPDATA 'XCOM2RemoteCommand'
$script:configPath = Join-Path $script:dataDir 'settings.json'
$script:state = [ordered]@{
    gamePath   = ''
    amlPath    = ''
    launchMode = 'standard'
    theme = 'Command Center'
}

function Save-State {
    try {
        if (-not (Test-Path -LiteralPath $script:dataDir)) {
            [void](New-Item -ItemType Directory -Path $script:dataDir -Force)
        }
        # Keep deprecated roster fields in settings.json solely so someone
        # returning to an older build doesn't lose saved data. They are not
        # loaded or used by this shared-control version.
        $combined = [ordered]@{}
        if (Test-Path -LiteralPath $script:configPath -PathType Leaf) {
            try {
                $existing = Get-Content -LiteralPath $script:configPath -Raw -Encoding UTF8 | ConvertFrom-Json
                if ($null -ne $existing) {
                    foreach ($prop in $existing.PSObject.Properties) {
                        $combined[$prop.Name] = $prop.Value
                    }
                }
            } catch { }
        }
        foreach ($key in @('gamePath', 'amlPath', 'launchMode', 'theme')) {
            $combined[$key] = $script:state[$key]
        }
        $json = ConvertTo-Json -InputObject $combined -Depth 6
        [System.IO.File]::WriteAllText(
            $script:configPath,
            $json,
            ([System.Text.UTF8Encoding]::new($false))
        )
    } catch {
        [System.Windows.Forms.MessageBox]::Show(
            "Could not save settings: $($_.Exception.Message)",
            'Remote Command', 'OK', 'Warning'
        ) | Out-Null
    }
}

function Load-State {
    if (-not (Test-Path -LiteralPath $script:configPath)) { return }
    try {
        $loaded = Get-Content -LiteralPath $script:configPath -Raw -Encoding UTF8 | ConvertFrom-Json
        foreach ($key in @('gamePath', 'amlPath', 'launchMode', 'theme')) {
            if ($null -ne $loaded.$key) { $script:state[$key] = [string]$loaded.$key }
        }
    } catch {
        # A malformed settings file must not prevent the UI from opening.
    }
}

function Find-Wotc {
    $roots = New-Object 'System.Collections.Generic.List[string]'
    try {
        $steamReg = (Get-ItemProperty 'HKCU:\Software\Valve\Steam' -ErrorAction Stop).SteamPath
        if ($steamReg) { $roots.Add(([string]$steamReg).Replace('/', '\')) }
    } catch { }
    if (${env:ProgramFiles(x86)}) {
        $roots.Add((Join-Path ${env:ProgramFiles(x86)} 'Steam'))
    }
    if (${env:ProgramFiles}) {
        $roots.Add((Join-Path ${env:ProgramFiles} 'Steam'))
    }
    # Steam's libraryfolders.vdf lists additional drives where XCOM may be installed.
    $allRoots = @($roots.ToArray())
    foreach ($root in $allRoots) {
        $vdf = Join-Path $root 'steamapps\libraryfolders.vdf'
        if (-not (Test-Path -LiteralPath $vdf -PathType Leaf)) { continue }
        try {
            foreach ($line in (Get-Content -LiteralPath $vdf -ErrorAction Stop)) {
                if ($line -match '"path"\s+"([^"]+)"') {
                    $libraryRoot = $Matches[1].Replace('\\', '\')
                    if ($libraryRoot) { $roots.Add($libraryRoot) }
                }
            }
        } catch { }
    }
    foreach ($root in ($roots.ToArray() | Select-Object -Unique)) {
        $exe = Join-Path $root 'steamapps\common\XCOM 2\XCom2-WarOfTheChosen\Binaries\Win64\XCom2.exe'
        if (Test-Path -LiteralPath $exe -PathType Leaf) { return $exe }
    }
    return ''
}

function Resolve-AmlPath([string]$rawPath) {
    # Accept an exe path, a Windows shortcut, or a quoted path pasted from Explorer.
    if ([string]::IsNullOrWhiteSpace($rawPath)) { return '' }
    $path = [Environment]::ExpandEnvironmentVariables($rawPath.Trim().Trim('"').Trim("'"))
    if ($path -match '(?i)\.lnk$' -and (Test-Path -LiteralPath $path -PathType Leaf)) {
        try {
            $shell = New-Object -ComObject WScript.Shell
            $shortcut = $shell.CreateShortcut($path)
            $path = [Environment]::ExpandEnvironmentVariables([string]$shortcut.TargetPath)
            [System.Runtime.InteropServices.Marshal]::ReleaseComObject($shortcut) | Out-Null
            [System.Runtime.InteropServices.Marshal]::ReleaseComObject($shell) | Out-Null
        } catch { return '' }
    }
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return '' }
    if ([System.IO.Path]::GetExtension($path) -ine '.exe') { return '' }
    try { $path = [System.IO.Path]::GetFullPath($path) } catch { return '' }
    $name = [System.IO.Path]::GetFileName($path)
    if ($name -match '(?i)^(XCOM2_AlternativeModLauncher|AlternativeModLauncher|AML|AAML)\.exe$') { return $path }
    # Support renamed AML executables, but only if Windows reports an AML identity.
    try {
        $info = [System.Diagnostics.FileVersionInfo]::GetVersionInfo($path)
        $metadata = ([string]$info.ProductName + ' ' + [string]$info.FileDescription)
        if ($metadata -match '(?i)(alternative\s+mod\s+launcher|xcom\s*2.*mod\s*launcher)') { return $path }
    } catch { }
    return ''
}

function Find-RunningAml {
    # Avoid matching one exact process name: builds, shortcuts and forks vary.
    try {
        foreach ($process in @(Get-Process -ErrorAction SilentlyContinue)) {
            if (($process.ProcessName -notmatch '(?i)(AlternativeModLauncher|^AML$|^AAML$|XCOM2.*Launcher)') -and
                ($process.MainWindowTitle -notmatch '(?i)(Alternative Mod Launcher|XCOM 2.*Mod Launcher)')) { continue }
            # Read these separately: MainModule can throw access denied, even
            # when the ordinary Path property is available.
            try {
                $resolved = Resolve-AmlPath ([string]$process.Path)
                if ($resolved) { return $resolved }
            } catch { }
            try {
                $resolved = Resolve-AmlPath ([string]$process.MainModule.FileName)
                if ($resolved) { return $resolved }
            } catch { }
        }
    } catch { }
    try {
        # Process path can be unavailable without elevation; CIM is a fallback.
        foreach ($proc in @(Get-CimInstance -ClassName Win32_Process -ErrorAction SilentlyContinue)) {
            if ([string]$proc.Name -notmatch '(?i)(AlternativeModLauncher|^AML\.exe$|^AAML\.exe$|XCOM2.*Launcher)') { continue }
            $resolved = Resolve-AmlPath ([string]$proc.ExecutablePath)
            if ($resolved) { return $resolved }
        }
    } catch { }
    return ''
}

function Find-AmlFromShortcuts {
    # Resolve desktop and Start Menu shortcuts; no scan of the entire PC.
    $folders = @(
        [Environment]::GetFolderPath('Desktop'),
        [Environment]::GetFolderPath('CommonDesktopDirectory'),
        [Environment]::GetFolderPath('StartMenu'),
        [Environment]::GetFolderPath('CommonStartMenu')
    ) | Where-Object { $_ -and (Test-Path -LiteralPath $_ -PathType Container) } | Select-Object -Unique
    foreach ($folder in $folders) {
        try {
            foreach ($link in @(Get-ChildItem -LiteralPath $folder -Filter '*.lnk' -Recurse -File -ErrorAction SilentlyContinue)) {
                if ($link.BaseName -notmatch '(?i)(Alternative.*Mod.*Launcher|XCOM.*Launcher|^AML$|^AAML$)') { continue }
                $resolved = Resolve-AmlPath $link.FullName
                if ($resolved) { return $resolved }
            }
        } catch { }
    }
    return ''
}

function Find-Aml([string]$wotcPath) {
    $running = Find-RunningAml
    if ($running) { return $running }
    $shortcut = Find-AmlFromShortcuts
    if ($shortcut) { return $shortcut }
    $folders = New-Object 'System.Collections.Generic.List[string]'
    foreach ($folder in @($script:appDir, $env:USERPROFILE, $env:LOCALAPPDATA)) {
        if ($folder) { $folders.Add([string]$folder) }
    }
    foreach ($folder in @('Desktop','Downloads','Documents','Games','AML','XCOM2_AlternativeModLauncher','AlternativeModLauncher')) {
        if ($env:USERPROFILE) { $folders.Add((Join-Path $env:USERPROFILE $folder)) }
    }
    if ($env:OneDrive) { $folders.Add((Join-Path $env:OneDrive 'Desktop')) }
    if ($wotcPath -and $wotcPath -match '(?i)^(.*?)[\\/]XCom2-WarOfTheChosen[\\/]') {
        $gameRoot = $Matches[1]
        $folders.Add($gameRoot)
        $folders.Add((Join-Path $gameRoot 'AML'))
    }
    foreach ($rootFolder in ($folders.ToArray() | Select-Object -Unique)) {
        # Common subfolders only. Never recursively scan all user data or drives.
        if (-not (Test-Path -LiteralPath $rootFolder -PathType Container)) { continue }
        $dirs = New-Object 'System.Collections.Generic.List[string]'
        $dirs.Add($rootFolder)
        foreach ($sub in @('AML', 'AlternativeModLauncher', 'XCOM2_AlternativeModLauncher')) {
            $dirs.Add((Join-Path $rootFolder $sub))
        }
        # Versioned extracted folders, e.g. XCOM2_AlternativeModLauncher_1.5.1.
        # Only enumerate the immediate subfolders, not the whole drive.
        if ($rootFolder -match '(?i)(Downloads|Documents|Desktop)$') {
            try {
                foreach ($subdir in @(Get-ChildItem -LiteralPath $rootFolder -Directory -ErrorAction SilentlyContinue)) {
                    if ($subdir.Name -match '(?i)(AlternativeModLauncher|^AML|^AAML|XCOM2.*Launcher)') {
                        $dirs.Add($subdir.FullName)
                    }
                }
            } catch { }
        }
        foreach ($dir in ($dirs.ToArray() | Select-Object -Unique)) {
            foreach ($name in @('XCOM2_AlternativeModLauncher.exe', 'AlternativeModLauncher.exe', 'AML.exe', 'AAML.exe')) {
                $resolved = Resolve-AmlPath (Join-Path $dir $name)
                if ($resolved) { return $resolved }
            }
        }
    }
    return ''
}

Load-State
if (-not $script:state.gamePath -or -not (Test-Path -LiteralPath $script:state.gamePath -PathType Leaf)) {
    $script:state.gamePath = Find-Wotc
}
$script:state.amlPath = Resolve-AmlPath ([string]$script:state.amlPath)
if (-not $script:state.amlPath) {
    $script:state.amlPath = Find-Aml $script:state.gamePath
}
if ($script:state.launchMode -notin @('standard', 'aml')) {
    $script:state.launchMode = 'standard'
}
if ($script:state.theme -notin @('Command Center','Alien Storm','Resistance Outpost','ADVENT Command Center','Alien UFO Interior','Elder Underwater Base','Minimal')) {
    $script:state.theme = 'Command Center'
}

# Six original tactical sci-fi backgrounds (plus a no-art fallback). These
# are artwork created for Remote Command, not extracted game textures/logos.
$script:themeDir = Join-Path $script:appDir 'Themes'
$script:themeFiles = @{
    'Command Center'     = 'CommandCenter'
    'Alien Storm'        = 'AlienStorm'
    'Resistance Outpost' = 'ResistanceOutpost'
    'ADVENT Command Center' = 'ADVENTCommandCenter'
    'Alien UFO Interior' = 'AlienUFOInterior'
    'Elder Underwater Base' = 'ElderUnderwaterBase'
}
$script:primaryBg = [System.Drawing.Color]::FromArgb(15,83,99)
$script:buttonRegister = New-Object 'System.Collections.Generic.List[System.Windows.Forms.Button]'
$script:labelRegister = New-Object 'System.Collections.Generic.List[System.Windows.Forms.Label]'
$script:inputRegister = New-Object 'System.Collections.Generic.List[System.Windows.Forms.TextBox]'
$script:comboRegister = New-Object 'System.Collections.Generic.List[System.Windows.Forms.ComboBox]'

function Set-ThemePalette([string]$theme) {
    switch ($theme) {
        'Alien Storm' {
            $script:bg = [System.Drawing.Color]::FromArgb(28,16,39)
            $script:panelBg = [System.Drawing.Color]::FromArgb(51,31,65)
            $script:inputBg = [System.Drawing.Color]::FromArgb(30,19,42)
            $script:accent = [System.Drawing.Color]::FromArgb(204,120,242)
            $script:primaryBg = [System.Drawing.Color]::FromArgb(90,43,113)
            $script:fg = [System.Drawing.Color]::FromArgb(252,245,255)
            $script:muted = [System.Drawing.Color]::FromArgb(192,163,207)
        }
        'Resistance Outpost' {
            $script:bg = [System.Drawing.Color]::FromArgb(35,23,23)
            $script:panelBg = [System.Drawing.Color]::FromArgb(61,42,36)
            $script:inputBg = [System.Drawing.Color]::FromArgb(41,28,27)
            $script:accent = [System.Drawing.Color]::FromArgb(244,170,87)
            $script:primaryBg = [System.Drawing.Color]::FromArgb(117,62,41)
            $script:fg = [System.Drawing.Color]::FromArgb(255,248,239)
            $script:muted = [System.Drawing.Color]::FromArgb(214,183,158)
        }
        'ADVENT Command Center' {
            $script:bg = [System.Drawing.Color]::FromArgb(25,12,20)
            $script:panelBg = [System.Drawing.Color]::FromArgb(54,29,39)
            $script:inputBg = [System.Drawing.Color]::FromArgb(32,16,26)
            $script:accent = [System.Drawing.Color]::FromArgb(248,72,88)
            $script:primaryBg = [System.Drawing.Color]::FromArgb(113,38,49)
            $script:fg = [System.Drawing.Color]::FromArgb(255,242,242)
            $script:muted = [System.Drawing.Color]::FromArgb(208,164,174)
        }
        'Alien UFO Interior' {
            $script:bg = [System.Drawing.Color]::FromArgb(13,18,39)
            $script:panelBg = [System.Drawing.Color]::FromArgb(37,42,68)
            $script:inputBg = [System.Drawing.Color]::FromArgb(19,25,48)
            $script:accent = [System.Drawing.Color]::FromArgb(115,220,240)
            $script:primaryBg = [System.Drawing.Color]::FromArgb(55,69,113)
            $script:fg = [System.Drawing.Color]::FromArgb(242,249,255)
            $script:muted = [System.Drawing.Color]::FromArgb(166,180,214)
        }
        'Elder Underwater Base' {
            $script:bg = [System.Drawing.Color]::FromArgb(9,25,35)
            $script:panelBg = [System.Drawing.Color]::FromArgb(19,49,59)
            $script:inputBg = [System.Drawing.Color]::FromArgb(12,34,45)
            $script:accent = [System.Drawing.Color]::FromArgb(116,224,225)
            $script:primaryBg = [System.Drawing.Color]::FromArgb(31,96,106)
            $script:fg = [System.Drawing.Color]::FromArgb(237,255,254)
            $script:muted = [System.Drawing.Color]::FromArgb(157,211,217)
        }
        'Minimal' {
            $script:bg = [System.Drawing.Color]::FromArgb(17,24,39)
            $script:panelBg = [System.Drawing.Color]::FromArgb(30,41,59)
            $script:inputBg = [System.Drawing.Color]::FromArgb(15,23,42)
            $script:accent = [System.Drawing.Color]::FromArgb(73,169,242)
            $script:primaryBg = [System.Drawing.Color]::FromArgb(35,89,144)
            $script:fg = [System.Drawing.Color]::FromArgb(241,245,249)
            $script:muted = [System.Drawing.Color]::FromArgb(148,163,184)
        }
        default {
            $script:bg = [System.Drawing.Color]::FromArgb(8,23,36)
            $script:panelBg = [System.Drawing.Color]::FromArgb(23,44,59)
            $script:inputBg = [System.Drawing.Color]::FromArgb(11,29,43)
            $script:accent = [System.Drawing.Color]::FromArgb(57,215,234)
            $script:primaryBg = [System.Drawing.Color]::FromArgb(13,83,101)
            $script:fg = [System.Drawing.Color]::FromArgb(237,252,254)
            $script:muted = [System.Drawing.Color]::FromArgb(157,191,203)
        }
    }
    $script:success = [System.Drawing.Color]::FromArgb(132,235,171)
    $script:warning = [System.Drawing.Color]::FromArgb(255,208,117)
}
Set-ThemePalette ([string]$script:state.theme)

function Set-ThemedBackground([System.Windows.Forms.Form]$target, [string]$theme, [bool]$invite=$false) {
    if ($null -eq $target -or $target.IsDisposed) { return }
    $oldImage = $target.BackgroundImage
    $target.BackgroundImage = $null
    if ($oldImage) { try { $oldImage.Dispose() } catch { } }
    $target.BackColor = $script:bg
    if (-not $script:themeFiles.ContainsKey($theme)) { return }
    $suffix = $(if ($invite) { '_Invites' } else { '' })
    $file = Join-Path $script:themeDir ($script:themeFiles[$theme] + $suffix + '.png')
    if (-not (Test-Path -LiteralPath $file -PathType Leaf)) { return }
    try {
        # Clone into memory so themes may be replaced without a permanent file lock.
        $stream = [System.IO.File]::OpenRead($file)
        try {
            $srcImage = [System.Drawing.Image]::FromStream($stream)
            try { $cloned = [System.Drawing.Bitmap]::new($srcImage) }
            finally { $srcImage.Dispose() }
        } finally { $stream.Dispose() }
        $target.BackgroundImage = $cloned
        $target.BackgroundImageLayout = [System.Windows.Forms.ImageLayout]::Stretch
    } catch {
        # Missing/corrupt artwork must never prevent a Steam session or UI.
        $target.BackgroundImage = $null
    }
}

function Apply-VisualTheme {
    $theme = [string]$script:state.theme
    Set-ThemePalette $theme
    if ($script:mainForm -and -not $script:mainForm.IsDisposed) { Set-ThemedBackground $script:mainForm $theme }
    if ($script:inviteForm -and -not $script:inviteForm.IsDisposed) {
        Set-ThemedBackground $script:inviteForm $theme $true
    }
    foreach ($button in @($script:buttonRegister.ToArray())) {
        if ($button.IsDisposed) { continue }
        $button.ForeColor = $script:fg
        $button.BackColor = $(if ([string]$button.Tag -eq 'primary') { $script:primaryBg } else { $script:panelBg })
        $button.FlatAppearance.BorderColor = $script:accent
        $button.FlatAppearance.BorderSize = 1
    }
    foreach ($label in @($script:labelRegister.ToArray())) {
        if ($label.IsDisposed) { continue }
        switch ([string]$label.Tag) {
            'muted' {$label.ForeColor = $script:muted}
            'success' {$label.ForeColor = $script:success}
            'warning' {$label.ForeColor = $script:warning}
            default {$label.ForeColor = $script:fg}
        }
    }
    foreach ($input in @($script:inputRegister.ToArray())) {
        if ($input.IsDisposed) { continue }
        $input.BackColor = $script:inputBg
        $input.ForeColor = $script:fg
    }
    foreach ($combo in @($script:comboRegister.ToArray())) {
        if ($combo.IsDisposed) { continue }
        $combo.BackColor = $script:inputBg
        $combo.ForeColor = $script:fg
    }
    Update-HostCursorButtons
    if ($script:mainForm -and -not $script:mainForm.IsDisposed -and $script:statusLabel) { Update-Status }
}

function Make-Label([string]$caption, [int]$x, [int]$y, [int]$w, [int]$h, [float]$size = 9, [bool]$bold = $false) {
    $label = New-Object System.Windows.Forms.Label
    $label.Text = $caption
    $label.Location = [System.Drawing.Point]::new($x, $y)
    $label.Size = [System.Drawing.Size]::new($w, $h)
    $label.ForeColor = $fg
    $label.BackColor = [System.Drawing.Color]::Transparent
    $label.Tag = 'normal'
    $style = [System.Drawing.FontStyle]::Regular
    if ($bold) { $style = [System.Drawing.FontStyle]::Bold }
    $label.Font = [System.Drawing.Font]::new('Segoe UI', $size, $style)
    $label.AutoEllipsis = $true
    [void]$script:labelRegister.Add($label)
    return $label
}
function Make-Button([string]$caption, [int]$x, [int]$y, [int]$w, [int]$h, [bool]$primary = $false) {
    $button = New-Object System.Windows.Forms.Button
    $button.Text = $caption
    $button.Location = [System.Drawing.Point]::new($x, $y)
    $button.Size = [System.Drawing.Size]::new($w, $h)
    $button.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
    $button.FlatAppearance.BorderSize = 1
    $button.FlatAppearance.BorderColor = $accent
    $button.Tag = $(if ($primary) { 'primary' } else { 'secondary' })
    $button.BackColor = $panelBg
    if ($primary) { $button.BackColor = $primaryBg }
    $button.ForeColor = $fg
    $button.Font = [System.Drawing.Font]::new('Segoe UI', 9, [System.Drawing.FontStyle]::Bold)
    $button.Cursor = [System.Windows.Forms.Cursors]::Hand
    $button.UseVisualStyleBackColor = $false
    [void]$script:buttonRegister.Add($button)
    return $button
}
function Make-TextBox([int]$x, [int]$y, [int]$w, [string]$value = '') {
    $input = New-Object System.Windows.Forms.TextBox
    $input.Location = [System.Drawing.Point]::new($x, $y)
    $input.Size = [System.Drawing.Size]::new($w, 29)
    $input.Text = $value
    $input.ForeColor = $fg
    $input.BackColor = $inputBg
    $input.Font = [System.Drawing.Font]::new('Segoe UI', 10)
    $input.BorderStyle = [System.Windows.Forms.BorderStyle]::FixedSingle
    [void]$script:inputRegister.Add($input)
    return $input
}
function Show-Message([string]$message, [string]$title = 'Remote Command') {
    [void][System.Windows.Forms.MessageBox]::Show($message, $title, 'OK', 'Information')
}


# Optional shared cursor illustration. This is a visual overlay, not input injection.
# Based on the separately verified HOST_CURSOR_TEST.ps1 proof of concept.
$script:cursorOverlay = $null
$script:cursorHotkey = $null
$script:cursorEnabled = $false
$script:cursorReady = $false
$script:cursorButton = $null
$script:inviteCursorButton = $null
$script:cursorHint = $null
try {
    $cursorCode = @'
using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Runtime.InteropServices;
using System.Windows.Forms;

public sealed class RemoteCommandHostCursor : Form {
    [StructLayout(LayoutKind.Sequential)]
    private struct POINT { public int X, Y; }
    [DllImport("user32.dll")]
    private static extern bool GetCursorPos(out POINT p);
    private readonly Timer followTimer;
    protected override bool ShowWithoutActivation { get { return true; } }
    protected override CreateParams CreateParams {
        get {
            CreateParams cp = base.CreateParams;
            // Click-through, no activation, no taskbar entry.
            cp.ExStyle |= 0x00000020 | 0x08000000 | 0x00000080;
            return cp;
        }
    }
    public RemoteCommandHostCursor() {
        Text = "Remote Command Host Cursor";
        FormBorderStyle = FormBorderStyle.None;
        StartPosition = FormStartPosition.Manual;
        ShowInTaskbar = false;
        TopMost = true;
        Width = 31;
        Height = 36;
        BackColor = Color.Magenta;
        TransparencyKey = Color.Magenta;
        Location = new Point(-1000,-1000);
        followTimer = new Timer();
        followTimer.Interval = 33;
        followTimer.Tick += (s,e) => UpdatePosition();
    }
    private void UpdatePosition() {
        POINT p;
        if (GetCursorPos(out p)) {
            Point next = new Point(p.X + 7, p.Y + 5);
            if (Location != next) Location = next;
        }
    }
    protected override void OnVisibleChanged(EventArgs e) {
        base.OnVisibleChanged(e);
        if (followTimer == null) return;
        if (Visible) { UpdatePosition(); followTimer.Start(); }
        else followTimer.Stop();
    }
    protected override void OnPaint(PaintEventArgs e) {
        e.Graphics.SmoothingMode = SmoothingMode.AntiAlias;
        Point[] arrow = new Point[] {
            new Point(2,2), new Point(2,27), new Point(9,21),
            new Point(15,32), new Point(21,29), new Point(15,19),
            new Point(26,19)
        };
        using (Brush fill = new SolidBrush(Color.White))
        using (Pen edge = new Pen(Color.Black, 2.4f)) {
            e.Graphics.FillPolygon(fill, arrow);
            e.Graphics.DrawPolygon(edge, arrow);
        }
    }
    protected override void OnFormClosed(FormClosedEventArgs e) {
        followTimer.Stop();
        followTimer.Dispose();
        base.OnFormClosed(e);
    }
}

public sealed class RemoteCommandCursorHotkey : NativeWindow, IDisposable {
    private const int WM_HOTKEY = 0x0312;
    private const int HOTKEY_ID = 0x4C32;
    private const int MOD_ALT = 0x0001;
    private const int MOD_CONTROL = 0x0002;
    private const int MOD_NOREPEAT = 0x4000;
    private const int VK_F10 = 0x79;
    [DllImport("user32.dll", SetLastError=true)]
    private static extern bool RegisterHotKey(IntPtr window, int id, int modifiers, int key);
    [DllImport("user32.dll", SetLastError=true)]
    private static extern bool UnregisterHotKey(IntPtr window, int id);
    public bool Registered { get; private set; }
    public event EventHandler Pressed;
    public RemoteCommandCursorHotkey() {
        CreateParams parameters = new CreateParams();
        parameters.Caption = "Remote Command Cursor Shortcut";
        CreateHandle(parameters);
        Registered = RegisterHotKey(Handle, HOTKEY_ID, MOD_CONTROL | MOD_ALT | MOD_NOREPEAT, VK_F10);
    }
    protected override void WndProc(ref Message msg) {
        if (msg.Msg == WM_HOTKEY && msg.WParam.ToInt32() == HOTKEY_ID) {
            if (Pressed != null) Pressed(this, EventArgs.Empty);
            return;
        }
        base.WndProc(ref msg);
    }
    public void Dispose() {
        if (Registered) { UnregisterHotKey(Handle,HOTKEY_ID); Registered = false; }
        DestroyHandle();
    }
}
'@
    Add-Type -TypeDefinition $cursorCode -ReferencedAssemblies @('System.dll','System.Drawing.dll','System.Windows.Forms.dll') -ErrorAction Stop
    $script:cursorOverlay = New-Object RemoteCommandHostCursor
    $script:cursorHotkey = New-Object RemoteCommandCursorHotkey
    $script:cursorReady = $true
} catch {
    # Steam/AML/invites must still work if an optional cursor component fails.
    $script:cursorReady = $false
}

function Update-HostCursorButtons {
    $text = if ($script:cursorEnabled) { 'HIDE HOST CURSOR (ON)' } else { 'SHOW HOST CURSOR (OFF)' }
    foreach ($button in @($script:cursorButton, $script:inviteCursorButton)) {
        if ($null -ne $button -and -not $button.IsDisposed) {
            $button.Text = $text
            $button.Enabled = $script:cursorReady
            $button.BackColor = $(if ($script:cursorEnabled) { $primaryBg } else { $panelBg })
        }
    }
    if ($script:cursorHint -and -not $script:cursorHint.IsDisposed) {
        if (-not $script:cursorReady) {
            $script:cursorHint.Text = 'Optional cursor feature is unavailable. Normal remote play still works.'
        } elseif ($script:cursorHotkey -and $script:cursorHotkey.Registered) {
            $script:cursorHint.Text = 'Quick toggle during gameplay: Ctrl + Alt + F10'
        } else {
            $script:cursorHint.Text = 'Shortcut in use by another app. Use the Show/Hide button.'
        }
    }
}
function Set-HostCursor([bool]$show) {
    if (-not $script:cursorReady) {
        Show-Message 'The optional cursor component could not initialize. Steam invites and guest controls are unaffected.'
        return
    }
    try {
        if ($show) { $script:cursorOverlay.Show() }
        else { $script:cursorOverlay.Hide() }
        $script:cursorEnabled = $show
        Update-HostCursorButtons
    } catch {
        $script:cursorEnabled = $false
        Update-HostCursorButtons
        Show-Message ('The optional host cursor could not be toggled: ' + $_.Exception.Message)
    }
}
function Toggle-HostCursor { Set-HostCursor (-not $script:cursorEnabled) }
if ($script:cursorHotkey -and $script:cursorHotkey.Registered) {
    $script:cursorHotkey.add_Pressed([System.EventHandler]{ Toggle-HostCursor })
}

# Source provenance: https://github.com/okabeeer/RemotePlayForge (MIT, copyright 2026 okabeeer)
# At first use, fetch the helper source at an immutable Git commit and compile locally.
# This integrates direct Steam session hosting without an installed RemotePlayForever app.
$script:engineDir = Join-Path $script:dataDir 'SteamEngine'
$script:helperExe = Join-Path $script:engineDir 'RemoteCommandSteamSession.exe'
$script:engineSource = Join-Path $script:engineDir 'RPForgeSession.cs'
$script:engineCommit = 'ced1e4c53df8bbe6e3dcc393f3fc4b73ae981163'
$script:bridge = $null
$script:inviteForm = $null
$script:inviteUrl = ''
$script:inviteTimer = $null
$script:inviteStatus = $null
$script:inviteLog = $null
$script:inviteText = $null
$script:engineReady = $false

function Ensure-InviteEngine {
    if ((Test-Path -LiteralPath $script:helperExe -PathType Leaf) -and
        (Test-Path -LiteralPath $script:engineSource -PathType Leaf)) { return $true }

    $prompt = 'One-time Steam invite engine setup.' + [Environment]::NewLine + [Environment]::NewLine +
      'Remote Command will download MIT-licensed RemotePlayForge session-helper SOURCE CODE from a fixed GitHub revision and compile it with the Microsoft .NET compiler already on Windows.' +
      [Environment]::NewLine + [Environment]::NewLine +
      'No account, RemotePlayForever installation or additional development software is required. Internet is needed for this one-time step. Continue?'
    if ([System.Windows.Forms.MessageBox]::Show($prompt,'Steam invite engine setup','YesNo','Question') -ne
       [System.Windows.Forms.DialogResult]::Yes) { return $false }
    try {
        if (-not (Test-Path -LiteralPath $script:engineDir)) {
            [void](New-Item -ItemType Directory -Path $script:engineDir -Force)
        }
        $csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
        if (-not (Test-Path -LiteralPath $csc -PathType Leaf)) {
            throw '.NET Framework x64 C# compiler is not present on this Windows installation.'
        }
        $uri = 'https://raw.githubusercontent.com/okabeeer/RemotePlayForge/' + $script:engineCommit + '/helper/RPForgeSession.cs'
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        $download = Join-Path $script:engineDir 'RPForgeSession.cs.download'
        $wc = New-Object System.Net.WebClient
        $wc.Headers.Add('User-Agent','RemoteCommand/0.5.0 (XCOM 2)')
        try { $wc.DownloadFile($uri,$download) } finally { $wc.Dispose() }
        $source = [System.IO.File]::ReadAllText($download)
        if ($source.Length -lt 10000 -or -not $source.Contains('class RPForgeSession') -or
            -not $source.Contains('BCreateRemotePlayInviteAndSession')) {
            throw 'Downloaded helper source failed its basic structural checks. No code was executed.'
        }
        [System.IO.File]::Copy($download,$script:engineSource,$true)
        Remove-Item -LiteralPath $download -Force -ErrorAction SilentlyContinue
        $compileArgs = @('/nologo','/target:exe','/platform:x64','/optimize+',
             ('/out:' + $script:helperExe), '/r:System.dll',
             '/r:System.Windows.Forms.dll', '/r:System.Core.dll', $script:engineSource)
        $output = & $csc @compileArgs 2>&1 | Out-String
        if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $script:helperExe -PathType Leaf)) {
            throw ('Windows failed to compile the Steam helper: ' + $output)
        }
        return $true
    } catch {
        Show-Message ('Steam invite engine setup failed. Keep your previous working build available while this is diagnosed.' +
            [Environment]::NewLine + $_.Exception.Message)
        return $false
    }
}

# Managed bridge keeps Steam stdout handling off the PowerShell UI thread.
# The Steam helper MUST be a separate x64 process (the upstream group-creation requirement).
try {
$bridgeCode = @'
using System;
using System.Diagnostics;
using System.Collections.Concurrent;
using System.Collections.Generic;
public sealed class RemoteCommandSteamBridge : IDisposable {
    readonly ConcurrentQueue<string> lines = new ConcurrentQueue<string>();
    Process proc;
    public bool Running { get { try { return proc != null && !proc.HasExited; } catch { return false; } } }
    public void Start(string exe, string arguments) {
        if (Running) throw new InvalidOperationException("Steam session already running");
        var pi = new ProcessStartInfo(exe, arguments);
        pi.UseShellExecute = false; pi.CreateNoWindow = true;
        pi.RedirectStandardInput = true; pi.RedirectStandardOutput = true; pi.RedirectStandardError = true;
        pi.WorkingDirectory = System.IO.Path.GetDirectoryName(exe);
        proc = new Process(); proc.StartInfo = pi; proc.EnableRaisingEvents = true;
        proc.OutputDataReceived += (s,e) => { if (e.Data != null) lines.Enqueue(e.Data); };
        proc.ErrorDataReceived += (s,e) => { if (e.Data != null) lines.Enqueue("ERROR: " + e.Data); };
        proc.Exited += (s,e) => lines.Enqueue("[Steam session helper exited]");
        if (!proc.Start()) throw new InvalidOperationException("Could not launch Steam session engine");
        proc.BeginOutputReadLine(); proc.BeginErrorReadLine();
    }
    public string[] Drain(int max) {
        var result = new List<string>(); string line;
        while (result.Count < max && lines.TryDequeue(out line)) result.Add(line);
        return result.ToArray();
    }
    public void Send(string command) {
        if (!Running) throw new InvalidOperationException("No active Steam helper session");
        proc.StandardInput.WriteLine(command); proc.StandardInput.Flush();
    }
    public void Stop() {
        if (proc == null) return;
        if (Running) {
            try { Send("STOP"); } catch { }
            try { if (!proc.WaitForExit(2000)) proc.Kill(); } catch { }
        }
        try { proc.Dispose(); } catch { }
        proc = null;
    }
    public void Dispose() { Stop(); }
}
'@
    Add-Type -TypeDefinition $bridgeCode -ReferencedAssemblies @('System.dll','System.Core.dll') -ErrorAction Stop
    $script:engineReady = $true
} catch {
    $script:engineReady = $false
}

function Append-InviteLog([string]$message) {
    if (-not $script:inviteLog -or $script:inviteLog.IsDisposed) { return }
    # Do not put private guest URLs in diagnostic output; links appear only in the link box.
    if ($message -match '(?i)(s\.team/p/|https?://|steam://)') { $message = '[Steam link generated; use Copy Invite Link]' }
    $script:inviteLog.AppendText(($message + [Environment]::NewLine))
    if ($script:inviteLog.TextLength -gt 12000) {
        $script:inviteLog.Text = $script:inviteLog.Text.Substring($script:inviteLog.TextLength - 8000)
    }
}

function Read-InviteEvents {
    if (-not $script:bridge) { return }
    foreach ($line in @($script:bridge.Drain(150))) {
        if ($line -match '^(?:GUEST LINK|JOIN URL)\s*=\s*(\S+)') {
            $script:inviteUrl = $Matches[1]
            if ($script:inviteText -and -not $script:inviteText.IsDisposed) { $script:inviteText.Text = $script:inviteUrl }
            if ($script:inviteStatus) { $script:inviteStatus.Text = 'Invite link ready. Copy and send it to one guest.' }
            Append-InviteLog 'Invite link generated (not saved to disk).'
        } elseif ($line -match 'GUEST CONNECTED|PLAYER JOINED') {
            if ($script:inviteStatus) { $script:inviteStatus.Text = 'Guest connected. Use input controls if needed.' }
            Append-InviteLog $line
        } elseif ($line -match 'Could not create a host group|No game running|No join URL arrived|steamclient64.dll not found|SESSION LIVE|BCreateRemotePlayInviteAndSession=') {
            Append-InviteLog $line
            if ($line -match 'Could not create a host group|No game running|No join URL arrived|steamclient64.dll not found|BCreateRemotePlayInviteAndSession=False') {
                if ($script:inviteStatus) { $script:inviteStatus.Text = 'Steam could not create a usable invite. See diagnostic message below.' }
            }
        } elseif ($line -match '^ERROR:|^AppID\s*=|^READY|^STOPPING|^\[Steam') {
            Append-InviteLog $line
        }
    }
    if (-not $script:bridge.Running -and $script:inviteStatus) {
        $script:inviteStatus.Text = 'Session engine stopped. Restart after verifying Steam is running.'
    }
}

function Open-InviteWindow {
    if ($script:inviteForm -and -not $script:inviteForm.IsDisposed) {
        $script:inviteForm.Show(); $script:inviteForm.Activate(); return
    }
    $sf = New-Object System.Windows.Forms.Form
    $sf.Text = 'Remote Command | Shared-Control Steam Invites'
    $sf.ClientSize = [System.Drawing.Size]::new(680, 600)
    $sf.StartPosition = [System.Windows.Forms.FormStartPosition]::CenterParent
    $sf.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::FixedDialog
    $sf.MaximizeBox = $false
    $sf.BackColor = $bg
    $sf.ForeColor = $fg
    $script:inviteForm = $sf
    $sf.Controls.Add((Make-Label 'STEAM REMOTE PLAY INVITES' 20 16 640 35 16 $true))
    $explain = Make-Label 'Any guest with input enabled can operate any soldier. Players coordinate who acts; there are no assigned turns.' 20 56 635 37 9
    $explain.ForeColor = $muted; $explain.Tag = 'muted'; $sf.Controls.Add($explain)
    $bStart = Make-Button 'CREATE INVITE / START' 20 104 222 40 $true
    $bAnother = Make-Button '+ ANOTHER GUEST' 251 104 198 40
    $bEnd = Make-Button 'END SESSION' 459 104 197 40
    foreach ($b in @($bStart,$bAnother,$bEnd)) { $sf.Controls.Add($b) }
    $sf.Controls.Add((Make-Label 'Guest invite link (one link per guest)' 20 160 600 22))
    $script:inviteText = Make-TextBox 20 184 495
    $script:inviteText.ReadOnly = $true
    $sf.Controls.Add($script:inviteText)
    $bCopy = Make-Button 'COPY LINK' 525 181 131 34
    $sf.Controls.Add($bCopy)
    $sf.Controls.Add((Make-Label 'Invite directly via Steam friend ID (optional)' 20 233 480 23))
    $txtFriendSteamId = Make-TextBox 20 260 410
    $sf.Controls.Add($txtFriendSteamId)
    $bFriend = Make-Button 'SEND STEAM INVITE' 440 257 216 35
    $sf.Controls.Add($bFriend)
    $bGrant = Make-Button 'ENABLE INPUT FOR ALL GUESTS' 20 309 310 38
    $bRevoke = Make-Button 'PAUSE INPUT FOR ALL GUESTS' 341 309 315 38
    $sf.Controls.Add($bGrant); $sf.Controls.Add($bRevoke)
    $script:inviteCursorButton = Make-Button 'SHOW HOST CURSOR (OFF)' 20 360 304 37
    $sf.Controls.Add($script:inviteCursorButton)
    $cursorInviteLabel = Make-Label 'Visible to guests in tested capture mode. Optional; does not affect input.' 336 360 323 38 8
    $cursorInviteLabel.ForeColor = $muted
    $cursorInviteLabel.Tag = 'muted'
    $sf.Controls.Add($cursorInviteLabel)
    $script:inviteCursorButton.Add_Click({ Toggle-HostCursor })
    Update-HostCursorButtons
    $script:inviteStatus = Make-Label 'No active session. Launch WOTC before creating an invite.' 20 411 635 42 9
    $script:inviteStatus.ForeColor = $warning
    $script:inviteStatus.Tag = 'warning'
    $sf.Controls.Add($script:inviteStatus)
    $script:inviteLog = New-Object System.Windows.Forms.TextBox
    $script:inviteLog.Location = [System.Drawing.Point]::new(20, 467)
    $script:inviteLog.Size = [System.Drawing.Size]::new(636, 106)
    $script:inviteLog.Multiline = $true
    $script:inviteLog.ScrollBars = [System.Windows.Forms.ScrollBars]::Vertical
    $script:inviteLog.ReadOnly = $true
    $script:inviteLog.BackColor = $inputBg
    $script:inviteLog.ForeColor = $fg
    $sf.Controls.Add($script:inviteLog)
    [void]$script:inputRegister.Add($script:inviteLog)
    Apply-VisualTheme
    $script:inviteTimer = New-Object System.Windows.Forms.Timer
    $script:inviteTimer.Interval = 250
    $script:inviteTimer.Add_Tick({ Read-InviteEvents })
    $script:inviteTimer.Start()

    $bStart.Add_Click({
        if ($script:bridge -and $script:bridge.Running) {
            Show-Message 'There is already an active session. Use Another Guest to create a fresh link.'; return
        }
        if (-not (Get-Process -Name 'XCom2' -ErrorAction SilentlyContinue)) {
            Show-Message 'First launch War of the Chosen through Steam or AML, then return here to create the invitation.'; return
        }
        if (-not (Get-Process -Name 'steam' -ErrorAction SilentlyContinue)) {
            Show-Message 'Steam must be running and signed in.'; return
        }
        if (-not $script:engineReady) { Show-Message 'Steam session bridge could not load on this Windows installation.'; return }
        if (-not (Ensure-InviteEngine)) { return }
        try {
            # Bind to the real Steam AppID where available; otherwise request XCOM 2.
            # The helper enables desktop streaming when Steam is not tracking the requested game.
            $appId = [uint32]268500
            try {
                $raw = (Get-ItemProperty -Path 'HKCU:\Software\Valve\Steam' -ErrorAction Stop).RunningAppID
                $v = [uint32]$raw
                if ($v -gt 0) { $appId = $v }
            } catch { }
            if ($appId -ne 268500 -and $appId -ne 593380) {
                $res = [System.Windows.Forms.MessageBox]::Show(
                 ('Steam currently reports AppID ' + $appId + '. Continue with that game ID? Cancel if a different game is active.'),
                 'Confirm Steam game', 'YesNo', 'Warning')
                if ($res -ne [System.Windows.Forms.DialogResult]::Yes) { return }
            }
            if ($script:bridge) { $script:bridge.Dispose() }
            $script:bridge = New-Object RemoteCommandSteamBridge
            $script:inviteUrl = ''
            $script:inviteText.Clear()
            $script:bridge.Start($script:helperExe,('LINK ' + $appId))
            $script:inviteStatus.Text = 'Creating a Steam session. Watch the status below.'
            Append-InviteLog ('Engine started for AppID ' + $appId + '.')
        } catch { Show-Message ('Could not create a Steam session: ' + $_.Exception.Message) }
    })
    $bAnother.Add_Click({
        if (-not $script:bridge -or -not $script:bridge.Running) {
            Show-Message 'Start a session first.'; return
        }
        try {
            $script:inviteUrl = ''
            $script:inviteText.Clear()
            $script:bridge.Send('ADD LINK')
            $script:inviteStatus.Text = 'Creating another guest invite. Existing guests stay connected.'
        } catch { Show-Message ('Unable to add guest: ' + $_.Exception.Message) }
    })
    $bCopy.Add_Click({
        if (-not $script:inviteUrl) { Show-Message 'No guest link yet. Click CREATE INVITE first.'; return }
        try { [System.Windows.Forms.Clipboard]::SetText($script:inviteUrl) }
        catch { Show-Message ('Could not copy the link: ' + $_.Exception.Message) }
    })
    $bFriend.Add_Click({
        if (-not $script:bridge -or -not $script:bridge.Running) {
            Show-Message 'Start a session first.'; return
        }
        $id = $txtFriendSteamId.Text.Trim()
        if ($id -notmatch '^7656119[0-9]{10}$') {
            Show-Message 'Enter the friend SteamID64 (a 17-digit ID beginning 7656119). Or use Copy Link instead.'; return
        }
        try { $script:bridge.Send('ADD ' + $id); $script:inviteStatus.Text = 'Steam friend invitation requested.' }
        catch { Show-Message ('Could not request friend invite: ' + $_.Exception.Message) }
    })
    $bGrant.Add_Click({
        if ($script:bridge -and $script:bridge.Running) {
            try { $script:bridge.Send('ALL 1'); $script:inviteStatus.Text='All guests may use keyboard, mouse and controller. Agree among yourselves who moves next.' }
            catch { Show-Message $_.Exception.Message }
        }
    })
    $bRevoke.Add_Click({
        if ($script:bridge -and $script:bridge.Running) {
            try { $script:bridge.Send('ALL 0'); $script:inviteStatus.Text='Guest input paused for everyone. Host retains control.' }
            catch { Show-Message $_.Exception.Message }
        }
    })
    $bEnd.Add_Click({
        if ($script:bridge) { $script:bridge.Stop() }
        $script:inviteUrl = ''
        $script:inviteText.Clear()
        $script:inviteStatus.Text = 'Session ended. Guests disconnected.'
    })
    $sf.Add_FormClosing({
        param($sender, $eventArgs)
        if ($script:bridge -and $script:bridge.Running) {
            $res = [System.Windows.Forms.MessageBox]::Show(
              'Closing Steam Invites will end the remote session and disconnect your guests. Continue?',
              'End remote session?', 'YesNo', 'Warning')
            if ($res -ne [System.Windows.Forms.DialogResult]::Yes) { $eventArgs.Cancel = $true; return }
            $script:bridge.Stop()
        }
        if ($script:inviteTimer) { $script:inviteTimer.Stop(); $script:inviteTimer.Dispose(); $script:inviteTimer=$null }
        $script:inviteCursorButton = $null
    })
    $sf.Show($form)
}

$form = New-Object System.Windows.Forms.Form
$form.Text = 'XCOM 2: Remote Command  |  v0.7.0 Tactical Themes Preview'
$form.ClientSize = [System.Drawing.Size]::new(940, 658)
$form.StartPosition = [System.Windows.Forms.FormStartPosition]::CenterScreen
$form.BackColor = $bg
$form.ForeColor = $fg
$form.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::FixedSingle
$form.MaximizeBox = $false
$script:mainForm = $form
$form.Font = [System.Drawing.Font]::new('Segoe UI', 9)

$header = Make-Label 'REMOTE COMMAND  //  WOTC' 24 18 720 37 21 $true
$form.Controls.Add($header)
$subtitle = Make-Label 'TACTICAL LINK  /  DIRECT STEAM INVITES  /  SHARED CONTROL' 26 57 868 24 9
$subtitle.ForeColor = $muted
$subtitle.Tag = 'muted'
$form.Controls.Add($subtitle)

$form.Controls.Add((Make-Label 'MISSION CONTROL' 26 101 520 27 12 $true))
$themeCaption = Make-Label 'BACKGROUND' 571 104 108 21 8 $true
$themeCaption.Tag = 'muted'
$form.Controls.Add($themeCaption)
$ddlTheme = New-Object System.Windows.Forms.ComboBox
$ddlTheme.Location = [System.Drawing.Point]::new(685,99)
$ddlTheme.Size = [System.Drawing.Size]::new(227,30)
$ddlTheme.DropDownStyle = [System.Windows.Forms.ComboBoxStyle]::DropDownList
$ddlTheme.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
$ddlTheme.Font = [System.Drawing.Font]::new('Segoe UI', 9)
foreach ($name in @('Command Center','Alien Storm','Resistance Outpost','ADVENT Command Center','Alien UFO Interior','Elder Underwater Base','Minimal')) { [void]$ddlTheme.Items.Add($name) }
$ddlTheme.SelectedItem = [string]$script:state.theme
[void]$script:comboRegister.Add($ddlTheme)
$form.Controls.Add($ddlTheme)

$form.Controls.Add((Make-Label 'Launch method' 28 132 260 20))
$ddlMode = New-Object System.Windows.Forms.ComboBox
$ddlMode.Location = [System.Drawing.Point]::new(28, 155)
$ddlMode.Size = [System.Drawing.Size]::new(884, 29)
$ddlMode.DropDownStyle = [System.Windows.Forms.ComboBoxStyle]::DropDownList
$ddlMode.BackColor = $inputBg
$ddlMode.ForeColor = $fg
$ddlMode.Font = [System.Drawing.Font]::new('Segoe UI', 10)
[void]$ddlMode.Items.Add('Standard Steam launcher (existing setup)')
[void]$ddlMode.Items.Add('XCOM2 Alternative Mod Launcher (AML)')
$ddlMode.SelectedIndex = $(if ($script:state.launchMode -eq 'aml') { 1 } else { 0 })
[void]$script:comboRegister.Add($ddlMode)
$form.Controls.Add($ddlMode)

$form.Controls.Add((Make-Label 'War of the Chosen executable (for detecting your installation)' 28 194 730 21))
$txtGame = Make-TextBox 28 217 760 $script:state.gamePath
$form.Controls.Add($txtGame)
$browseGame = Make-Button 'Browse...' 799 215 113 33
$form.Controls.Add($browseGame)
$form.Controls.Add((Make-Label 'AML executable (optional, for your existing mod profiles)' 28 257 650 21))
$btnFindAml = Make-Button 'Verify / Find AML' 694 251 218 27
$form.Controls.Add($btnFindAml)
$txtAml = Make-TextBox 28 280 760 $script:state.amlPath
$form.Controls.Add($txtAml)
$browseAml = Make-Button 'Browse...' 799 278 113 33
$form.Controls.Add($browseAml)
$launchInfo = Make-Label 'Launch WOTC first; then use Steam Invites to create an invite link inside Remote Command.' 28 328 874 31 9
$launchInfo.ForeColor = $muted
$launchInfo.Tag = 'muted'
$form.Controls.Add($launchInfo)

$btnLaunch = Make-Button 'LAUNCH GAME / AML' 28 385 251 44 $true
$form.Controls.Add($btnLaunch)
$btnOpenAml = Make-Button 'Open AML' 289 385 144 44
$form.Controls.Add($btnOpenAml)
$btnInvites = Make-Button 'STEAM INVITES / GUEST CONTROL' 443 385 469 44 $true
$form.Controls.Add($btnInvites)

$status = Make-Label '' 28 438 870 31 9
$status.ForeColor = $muted
$status.Tag = 'muted'
$script:statusLabel = $status
$form.Controls.Add($status)
$note = Make-Label '' 28 468 882 51 9
$note.ForeColor = $warning
$note.Tag = 'warning'
$form.Controls.Add($note)

$line = New-Object System.Windows.Forms.Panel
$line.Location = [System.Drawing.Point]::new(27, 531)
$line.Size = [System.Drawing.Size]::new(886, 1)
$line.BackColor = $panelBg
$form.Controls.Add($line)
$script:cursorButton = Make-Button 'SHOW HOST CURSOR (OFF)' 28 552 269 41
$form.Controls.Add($script:cursorButton)
$script:cursorButton.Add_Click({ Toggle-HostCursor })
$script:cursorHint = Make-Label 'Quick toggle during gameplay: Ctrl + Alt + F10' 313 559 594 28 9
$script:cursorHint.ForeColor = $muted
$script:cursorHint.Tag = 'muted'
$form.Controls.Add($script:cursorHint)
Update-HostCursorButtons
$sharedControl = Make-Label 'SHARED CONTROL: Guests can control any soldier when their input is enabled. Players decide who acts; there is no turn cycling or Host HUD.' 28 604 876 38 9
$sharedControl.ForeColor = $success
$sharedControl.Tag = 'success'
$form.Controls.Add($sharedControl)

# Theme selector changes only appearance and the persisted setting.
# It never restarts the game, Steam, the session helper, or the mod bridge.
$ddlTheme.Add_SelectedIndexChanged({
    if (-not $ddlTheme.SelectedItem) { return }
    $script:state.theme = [string]$ddlTheme.SelectedItem
    Save-State
    Apply-VisualTheme
})

function Update-Status {
    $isAml = ($ddlMode.SelectedIndex -eq 1)
    if ($isAml) {
        $validAml = [bool](Resolve-AmlPath $txtAml.Text.Trim())
        if ($validAml) { $status.Text = 'AML selected. Open it, launch WOTC with your mods, then click STEAM INVITES.'; $status.ForeColor = $success }
        else { $status.Text = 'Choose your Alternative Mod Launcher executable or shortcut.'; $status.ForeColor = $warning }
        $note.Text = 'AML: Direct Steam invites attach AFTER XCOM launches. Desktop streaming may be needed; close private windows before inviting. If Steam does not capture AML-launched games, return to your last working build.'
    } else {
        $status.Text = 'Standard Steam mode. Launch War of the Chosen, then create Steam invites.'
        $status.ForeColor = $success
        $note.Text = 'STANDARD: Configure Steam XCOM 2 launch option for War of the Chosen before launch. Direct invite backend uses undocumented Steam client interfaces.'
    }
}
Apply-VisualTheme
$browseGame.Add_Click({
    $dlg = New-Object System.Windows.Forms.OpenFileDialog
    $dlg.Title = 'Locate XCom2.exe in XCom2-WarOfTheChosen\Binaries\Win64'
    $dlg.Filter = 'XCOM 2 executable (XCom2.exe)|XCom2.exe|Applications (*.exe)|*.exe'
    if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
        $txtGame.Text = $dlg.FileName
        $script:state.gamePath = $txtGame.Text
        Save-State; Update-Status
    }
    $dlg.Dispose()
})
$browseAml.Add_Click({
    $dlg = New-Object System.Windows.Forms.OpenFileDialog
    $dlg.Title = 'Choose your AML application OR an AML desktop shortcut'
    $dlg.Filter = 'Programs and shortcuts (*.exe;*.lnk)|*.exe;*.lnk|All files (*.*)|*.*'
    $dlg.FilterIndex = 1
    # Open at the desktop by default; the old dialog opened in the RPF folder.
    $dlg.InitialDirectory = [Environment]::GetFolderPath('Desktop')
    if ($txtAml.Text.Trim() -and (Test-Path -LiteralPath $txtAml.Text.Trim() -PathType Leaf)) {
        $dlg.InitialDirectory = Split-Path -Parent $txtAml.Text.Trim()
    }
    try {
        if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
            $resolved = Resolve-AmlPath $dlg.FileName
            if ($resolved) {
                $txtAml.Text = $resolved
                $script:state.amlPath = $resolved
                Save-State; Update-Status
            } else {
                Show-Message 'That file is not a recognized AML application or shortcut. Select your existing AML shortcut or AML executable; this does not install or change AML.'
            }
        }
    } finally { $dlg.Dispose() }
})
$btnFindAml.Add_Click({
    # First trust the already-verified path from Browse or a prior session.
    # Previous versions ignored this value and re-scanned Windows, incorrectly
    # reporting "not found" for legitimate AML installations in custom folders.
    $configured = Resolve-AmlPath $txtAml.Text.Trim()
    if (-not $configured) {
        $configured = Resolve-AmlPath ([string]$script:state.amlPath)
    }
    if ($configured) {
        $txtAml.Text = $configured
        $script:state.amlPath = $configured
        Save-State; Update-Status
        Show-Message ('AML verified using your saved selection:' + [Environment]::NewLine + $configured + [Environment]::NewLine + [Environment]::NewLine + 'No automatic folder search is needed. Launch WOTC through AML, then open STEAM INVITES.')
        return
    }

    # Only search when no valid path was supplied by the user previously.
    $found = Find-Aml $script:state.gamePath
    if (-not $found) {
        Show-Message 'Automatic discovery could not locate AML in the common folders or shortcuts. This is not a failure of AML. Click Browse, select the AML executable that you use successfully, and Remote Command will save that exact path for future launches.'
        return
    }
    $txtAml.Text = $found
    $script:state.amlPath = $found
    Save-State; Update-Status
    Show-Message ('AML discovered automatically and saved:' + [Environment]::NewLine + $found + [Environment]::NewLine + [Environment]::NewLine + 'AML can remain open while you prepare a game.')
})
$ddlMode.Add_SelectedIndexChanged({
    $script:state.launchMode = $(if ($ddlMode.SelectedIndex -eq 1) { 'aml' } else { 'standard' })
    Save-State; Update-Status
})
$txtAml.Add_Leave({
    $resolved = Resolve-AmlPath $txtAml.Text
    if ($resolved) { $txtAml.Text = $resolved }
    $script:state.amlPath = $txtAml.Text.Trim()
    Save-State; Update-Status
})
$txtGame.Add_Leave({ $script:state.gamePath = $txtGame.Text.Trim(); Save-State; Update-Status })
$btnLaunch.Add_Click({
    $mode = $(if ($ddlMode.SelectedIndex -eq 1) { 'aml' } else { 'standard' })
    $script:state.launchMode = $mode
    $script:state.amlPath = $txtAml.Text.Trim()
    $script:state.gamePath = $txtGame.Text.Trim()
    Save-State
    try {
        if ($mode -eq 'aml') {
            $aml = Resolve-AmlPath $txtAml.Text.Trim()
            if (-not $aml) { Show-Message 'Select your existing AML executable first.'; return }
            if (-not (Find-RunningAml)) {
                Start-Process -FilePath $aml -WorkingDirectory (Split-Path -Parent $aml) -ErrorAction Stop
            }
            $status.Text = 'AML ready: select your mods and launch War of the Chosen. Then click STEAM INVITES.'
        } else {
            Start-Process -FilePath 'steam://rungameid/268500' -ErrorAction Stop
            $status.Text = 'Steam launch requested. Wait for War of the Chosen, then click STEAM INVITES.'
        }
        $status.ForeColor = $success
    } catch { Show-Message ('Could not launch the game: ' + $_.Exception.Message) }
})
$btnOpenAml.Add_Click({
    $aml = Resolve-AmlPath $txtAml.Text.Trim()
    if (-not $aml) { Show-Message 'Select your AML executable using Browse.'; return }
    try {
        Start-Process -FilePath $aml -WorkingDirectory (Split-Path -Parent $aml) -ErrorAction Stop
        $status.Text = 'AML is open. Launch WOTC inside AML, then click STEAM INVITES.'
    } catch { Show-Message ('AML could not be opened: ' + $_.Exception.Message) }
})

# A publisher-stamped HTTPS release page makes Download work without individual
# host configuration. Legacy %LOCALAPPDATA%\XCOM2RemoteCommand\release-page.txt
# is only a fallback for older/pre-release installations.
function Get-RemoteCommandDownloadUrl {
    foreach ($path in @(
        (Join-Path $script:appDir 'PUBLIC_RELEASE_URL.txt'),
        (Join-Path $script:dataDir 'release-page.txt')
    )) {
        if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { continue }
        try {
            $link = [System.IO.File]::ReadAllText($path).Trim().Trim([char]0xFEFF)
            if ($link.Length -lt 1 -or $link.Length -gt 2048) { continue }
            $uri = $null
            if (-not [uri]::TryCreate($link, [UriKind]::Absolute, [ref]$uri)) { continue }
            if ($uri.Scheme -ne 'https' -or [string]::IsNullOrWhiteSpace($uri.Host) -or
                -not [string]::IsNullOrEmpty($uri.UserInfo)) { continue }
            return $uri.AbsoluteUri
        } catch { continue }
    }
    return $null
}
function Open-RemoteCommandDownloadPage {
    $url = Get-RemoteCommandDownloadUrl
    if (-not $url) {
        Show-Message 'The official companion release link has not been published yet. Use the link in the Remote Command Steam Workshop description.'
        return
    }
    try {
        Start-Process -FilePath $url -ErrorAction Stop
    } catch {
        Show-Message ('The official release page could not be opened: ' + $_.Exception.Message)
    }
}

# -----------------------------------------------------------------------------
# Optional WOTC native mod bridge (v0.6 preview).
# An in-game pause-menu button may write XComRemoteCommandBridge.ini through
# UnrealScript StaticSaveConfig. The companion only opens its LOCAL invite panel.
# It does NOT create/send invitations or change guest permissions automatically.
# Steam integration and AML launching remain unchanged from tested v0.5.2.
# -----------------------------------------------------------------------------
function Get-RemoteCommandModBridgePaths {
    $docs = [Environment]::GetFolderPath([Environment+SpecialFolder]::MyDocuments)
    if ([string]::IsNullOrWhiteSpace($docs)) { return @() }
    $result = New-Object 'System.Collections.Generic.List[string]'
    foreach ($gameDir in @('XCOM2 War of the Chosen', 'XCOM 2 War of the Chosen')) {
        $result.Add((Join-Path $docs ('My Games\' + $gameDir + '\XComGame\Config\XComRemoteCommandBridge.ini')))
    }
    return @($result.ToArray())
}

function Read-RemoteCommandModBridge([string]$path) {
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return $null }
    try {
        $raw = [System.IO.File]::ReadAllText($path)
        # Strictly accept a sequence number and one fixed command, never an
        # arbitrary executable, filepath, Steam ID or external URL.
        $seq = [regex]::Match($raw, '(?im)^\s*RequestNumber\s*=\s*(\d+)\s*$')
        $cmd = [regex]::Match($raw, '(?im)^\s*Command\s*=\s*"?([A-Za-z_]+)"?\s*$')
        if (-not $seq.Success -or -not $cmd.Success) { return $null }
        $number = [long]::Parse($seq.Groups[1].Value)
        return @{ RequestNumber=$number; Command=$cmd.Groups[1].Value.ToUpperInvariant() }
    } catch { return $null } # A mid-write or locked file will be retried on next poll.
}

# Establish a baseline so stale clicks from a previous gaming session are
# never replayed when starting Remote Command.
$script:modBridgeSeen = @{}
foreach ($path in @(Get-RemoteCommandModBridgePaths)) {
    $record = Read-RemoteCommandModBridge $path
    $script:modBridgeSeen[$path] = $(if ($record) { [long]$record.RequestNumber } else { [long]0 })
}

function Read-RemoteCommandModRequests {
    foreach ($path in @(Get-RemoteCommandModBridgePaths)) {
        $record = Read-RemoteCommandModBridge $path
        if (-not $record) { continue }
        $last = [long]0
        if ($script:modBridgeSeen.ContainsKey($path)) { $last = [long]$script:modBridgeSeen[$path] }
        if ([long]$record.RequestNumber -le $last) { continue }
        $script:modBridgeSeen[$path] = [long]$record.RequestNumber
        if ($record.Command -eq 'OPEN_INVITES') {
            # If another user can control XCOM, they can click the game menu.
            # Opening the host's local panel is safe; only a host action in the
            # companion generates or shares a Steam invitation.
            Open-InviteWindow
            if ($script:inviteStatus -and -not $script:inviteStatus.IsDisposed) {
                $script:inviteStatus.Text = 'WOTC requested the invite panel. Click CREATE INVITE or ANOTHER GUEST here.'
            }
        } elseif ($record.Command -eq 'OPEN_DOWNLOAD_PAGE') {
            Open-RemoteCommandDownloadPage
        }
    }
}

$script:modBridgeTimer = New-Object System.Windows.Forms.Timer
$script:modBridgeTimer.Interval = 800
$script:modBridgeTimer.Add_Tick({ Read-RemoteCommandModRequests })
$script:modBridgeTimer.Start()

$btnInvites.Add_Click({ Open-InviteWindow })
$form.Add_FormClosing({
    if ($script:modBridgeTimer) { try { $script:modBridgeTimer.Stop(); $script:modBridgeTimer.Dispose() } catch { } }
    if ($script:bridge) { try { $script:bridge.Stop() } catch { } }
    if ($script:cursorHotkey) { try { $script:cursorHotkey.Dispose() } catch { } }
    if ($script:cursorOverlay) {
        try { $script:cursorOverlay.Close(); $script:cursorOverlay.Dispose() } catch { }
    }
    $script:state.gamePath = $txtGame.Text.Trim()
    $script:state.amlPath = $txtAml.Text.Trim()
    $script:state.launchMode = $(if ($ddlMode.SelectedIndex -eq 1) { 'aml' } else { 'standard' })
    Save-State
})
Update-Status
if ($OpenInvites) {
    # Agent-launched GUI: display invitations immediately, without requiring a
    # manual launcher start. The host still explicitly creates/shares invites.
    $form.Add_Shown({ Open-InviteWindow })
}
try {
    [void][System.Windows.Forms.Application]::Run($form)
} finally {
    $form.Dispose()
    if ($script:uiMutex) {
        if ($script:uiMutexOwned) { try { $script:uiMutex.ReleaseMutex() } catch { } }
        $script:uiMutex.Dispose()
    }
}
