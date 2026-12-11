@echo off
rem Onyx Launcher - silent start (WPF, STA)
set "ROOT=%~dp0"
start "" "%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -STA -ExecutionPolicy Bypass -WindowStyle Hidden -File "%ROOT%Onyx.ps1"
