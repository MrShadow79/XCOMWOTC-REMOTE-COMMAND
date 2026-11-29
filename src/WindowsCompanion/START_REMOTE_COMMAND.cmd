@echo off
setlocal
cd /d "%~dp0"
REM Uses the Windows PowerShell that is already included with Windows.
REM ExecutionPolicy Bypass applies only to this launched PowerShell process.
if not exist "%~dp0RemoteCommand.ps1" (
  echo RemoteCommand.ps1 was not found next to this file.
  pause
  exit /b 1
)
powershell.exe -NoLogo -NoProfile -STA -ExecutionPolicy Bypass -File "%~dp0RemoteCommand.ps1"
if errorlevel 1 (
  echo.
  echo Remote Command did not start. Check that you are using Windows 10 or 11.
  pause
)
endlocal
