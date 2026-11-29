# Remote Command opt-in local tray helper. No network access or auto-invites.
# Receives only fixed commands via XComRemoteCommandBridge.ini.
#Requires -Version 5.1
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

$appDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$guiPath = Join-Path $appDir 'RemoteCommand.ps1'
$dataDir = Join-Path $env:LOCALAPPDATA 'XCOM2RemoteCommand'
$pageFile = Join-Path $dataDir 'release-page.txt'
$script:agentMutex = $null
$script:agentOwned = $false
$mutexNew = $false
$script:agentMutex = [System.Threading.Mutex]::new($true, 'Local\XCOM2RemoteCommand-Agent', [ref]$mutexNew)
$script:agentOwned = $mutexNew
if (-not $mutexNew) { exit 0 }

function Get-BridgePaths {
    $docs = [Environment]::GetFolderPath([Environment+SpecialFolder]::MyDocuments)
    if ([string]::IsNullOrWhiteSpace($docs)) { return @() }
    return @(
        (Join-Path $docs 'My Games\XCOM2 War of the Chosen\XComGame\Config\XComRemoteCommandBridge.ini'),
        (Join-Path $docs 'My Games\XCOM 2 War of the Chosen\XComGame\Config\XComRemoteCommandBridge.ini')
    )
}
function Read-Bridge([string]$path) {
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return $null }
    try {
        $raw = [System.IO.File]::ReadAllText($path)
        $seq = [regex]::Match($raw, '(?im)^\s*RequestNumber\s*=\s*(\d+)\s*$')
        $cmd = [regex]::Match($raw, '(?im)^\s*Command\s*=\s*"?([A-Za-z_]+)"?\s*$')
        if (-not $seq.Success -or -not $cmd.Success) { return $null }
        return @{ Number = [long]::Parse($seq.Groups[1].Value); Command = $cmd.Groups[1].Value.ToUpperInvariant() }
    } catch { return $null }
}
function Gui-Running {
    try {
        $lock = [System.Threading.Mutex]::OpenExisting('Local\XCOM2RemoteCommand-GUI')
        try { return $true } finally { $lock.Dispose() }
    } catch [System.Threading.WaitHandleCannotBeOpenedException] { return $false }
    catch { return $true }  # Error accessing mutex: never spawn a duplicate
}
function Launch-GUI([bool]$invites) {
    if (Gui-Running) { return }
    if (-not (Test-Path -LiteralPath $guiPath -PathType Leaf)) { return }
    $args = '-NoLogo -NoProfile -STA -WindowStyle Hidden -ExecutionPolicy Bypass -File "' + $guiPath + '"'
    if ($invites) { $args += ' -OpenInvites' }
    Start-Process -FilePath 'powershell.exe' -ArgumentList $args -WorkingDirectory $appDir -ErrorAction Stop
}
# The publisher-supplied HTTPS page is shipped with Remote Command. A previous
# per-user release-page.txt is accepted only as a backward-compatible fallback.
# This request ONLY opens a website; it never downloads or runs programs.
function Get-ReleasePageUrl {
    $locations = @(
        (Join-Path $appDir 'PUBLIC_RELEASE_URL.txt'),
        $pageFile
    )
    foreach ($candidate in $locations) {
        if (-not (Test-Path -LiteralPath $candidate -PathType Leaf)) { continue }
        try {
            $url = [System.IO.File]::ReadAllText($candidate).Trim().Trim([char]0xFEFF)
            if ($url.Length -lt 1 -or $url.Length -gt 2048) { continue }
            $uri = $null
            if (-not [uri]::TryCreate($url, [UriKind]::Absolute, [ref]$uri)) { continue }
            if ($uri.Scheme -ne 'https' -or [string]::IsNullOrWhiteSpace($uri.Host) -or
                -not [string]::IsNullOrEmpty($uri.UserInfo)) { continue }
            return $uri.AbsoluteUri
        } catch { continue }
    }
    return $null
}
function Open-ReleasePage {
    $url = Get-ReleasePageUrl
    if (-not $url) {
        [System.Windows.Forms.MessageBox]::Show(
            'The public companion download has not been published yet. Please use the official link in the Remote Command Steam Workshop description.',
            'Remote Command download', 'OK', 'Information') | Out-Null
        return
    }
    try {
        Start-Process -FilePath $url -ErrorAction Stop
    } catch {
        [System.Windows.Forms.MessageBox]::Show(
            ('Cannot open the release page: ' + $_.Exception.Message),
            'Remote Command download', 'OK', 'Warning') | Out-Null
    }
}

$script:seen = @{}
foreach ($path in @(Get-BridgePaths)) {
    $record = Read-Bridge $path
    $script:seen[$path] = $(if ($record) { [long]$record.Number } else { [long]0 })
}
$tray = New-Object System.Windows.Forms.NotifyIcon
$tray.Icon = [System.Drawing.SystemIcons]::Application
$tray.Text = 'XCOM 2 Remote Command Agent'
$menu = New-Object System.Windows.Forms.ContextMenuStrip
$menuOpen = $menu.Items.Add('Open Remote Command')
$menuRelease = $menu.Items.Add('Open configured download page')
$menu.Items.Add('-') | Out-Null
$menuExit = $menu.Items.Add('Exit Remote Command Agent')
$tray.ContextMenuStrip = $menu
$tray.Visible = $true
$context = New-Object System.Windows.Forms.ApplicationContext
$timer = New-Object System.Windows.Forms.Timer
$timer.Interval = 700
$timer.Add_Tick({
    foreach ($path in @(Get-BridgePaths)) {
        $record = Read-Bridge $path
        if (-not $record) { continue }
        $prior = [long]0
        if ($script:seen.ContainsKey($path)) { $prior = [long]$script:seen[$path] }
        if ($record.Number -le $prior) { continue }
        $script:seen[$path] = [long]$record.Number
        switch ($record.Command) {
            'OPEN_INVITES' { Launch-GUI $true; break }
            'OPEN_DOWNLOAD_PAGE' { Open-ReleasePage; break }
        }
    }
})
$menuOpen.add_Click({ Launch-GUI $false })
$menuRelease.add_Click({ Open-ReleasePage })
$menuExit.add_Click({ $context.ExitThread() })
try {
    $timer.Start()
    [System.Windows.Forms.Application]::Run($context)
} finally {
    $timer.Stop(); $timer.Dispose()
    $tray.Visible = $false
    $tray.Dispose(); $menu.Dispose(); $context.Dispose()
    if ($script:agentMutex) {
        if ($script:agentOwned) { try { $script:agentMutex.ReleaseMutex() } catch { } }
        $script:agentMutex.Dispose()
    }
}
