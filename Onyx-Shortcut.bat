@echo off
rem Creates Onyx.lnk inside the launcher folder. Add -Desktop to also place one on the Desktop.
set "ROOT=%~dp0"
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File "%ROOT%tools\Make-Shortcut.ps1" %*
pause
