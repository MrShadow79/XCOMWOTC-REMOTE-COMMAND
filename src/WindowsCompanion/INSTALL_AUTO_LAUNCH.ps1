# One-time, opt-in installation of Remote Command and its visible tray agent.
# No elevation needed. All changes are under the current Windows user.
#Requires -Version 5.1
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
$source = Split-Path -Parent $MyInvocation.MyCommand.Path
$destination = Join-Path $env:LOCALAPPDATA 'XCOM2RemoteCommand\app'
$startup = [Environment]::GetFolderPath([Environment+SpecialFolder]::Startup)
$linkPath = Join-Path $startup 'XCOM2 Remote Command Agent.lnk'
$answer = [System.Windows.Forms.MessageBox]::Show(
   "Install Remote Command under:`r`n$destination`r`n`r`nEnable a tray helper that runs automatically at Windows sign-in? You can close it from the tray or uninstall later.",
   'Remote Command — optional agent installation', 'YesNo','Question')
if ($answer -ne [System.Windows.Forms.DialogResult]::Yes) { exit 0 }
New-Item -ItemType Directory -Path $destination -Force | Out-Null
$files = @('RemoteCommand.ps1','RemoteCommandAgent.ps1','START_REMOTE_COMMAND.cmd','PUBLIC_RELEASE_URL.txt')
foreach ($file in $files) {
    $src = Join-Path $source $file
    if (-not (Test-Path -LiteralPath $src -PathType Leaf)) { throw "Missing file: $src" }
    Copy-Item -LiteralPath $src -Destination (Join-Path $destination $file) -Force
}
# Copy the original, bundled theme artwork as part of the installed companion.
# Without this folder the application simply falls back to a minimal dark UI.
$themeSource = Join-Path $source 'Themes'
if (Test-Path -LiteralPath $themeSource -PathType Container) {
    $themeDestination = Join-Path $destination 'Themes'
    New-Item -ItemType Directory -Path $themeDestination -Force | Out-Null
    Get-ChildItem -LiteralPath $themeSource -Filter '*.png' -File | ForEach-Object {
        Copy-Item -LiteralPath $_.FullName -Destination (Join-Path $themeDestination $_.Name) -Force
    }
}
# A Startup-folder shortcut is user-visible and removable without admin rights.
$shell = New-Object -ComObject WScript.Shell
$shortcut = $shell.CreateShortcut($linkPath)
$shortcut.TargetPath = (Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe')
$shortcut.Arguments = '-NoLogo -NoProfile -STA -WindowStyle Hidden -ExecutionPolicy Bypass -File "' + (Join-Path $destination 'RemoteCommandAgent.ps1') + '"'
$shortcut.WorkingDirectory = $destination
$shortcut.Description = 'Remote Command tray agent: opens the launcher on WOTC menu requests'
$shortcut.Save()
Start-Process -FilePath $shortcut.TargetPath -ArgumentList $shortcut.Arguments -WorkingDirectory $destination
[System.Windows.Forms.MessageBox]::Show(
    'Installed. Look for the Remote Command tray icon. The game menu now can request the invite window without first opening the launcher. The DOWNLOAD button will use the public HTTPS release link bundled by the publisher, when published.',
    'Remote Command installation','OK','Information') | Out-Null
