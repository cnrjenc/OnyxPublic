@echo off
rem Onyx Launcher - UI only, game is NOT auto-started
set "ROOT=%~dp0"
start "" "%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -STA -ExecutionPolicy Bypass -WindowStyle Hidden -File "%ROOT%Onyx.ps1" -NoAutoLaunch
