# Stop the tray helper via its Exit menu before running this.
# Does not delete user preferences, compiled Steam integration, or saves.
#Requires -Version 5.1
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
$linkPath = Join-Path ([Environment]::GetFolderPath([Environment+SpecialFolder]::Startup)) 'XCOM2 Remote Command Agent.lnk'
if (Test-Path -LiteralPath $linkPath -PathType Leaf) {
    Remove-Item -LiteralPath $linkPath -Force
}
[System.Windows.Forms.MessageBox]::Show(
  'Automatic startup disabled. Exit the Remote Command tray agent if it is currently running. Your launcher and settings remain installed.',
  'Remote Command','OK','Information') | Out-Null
