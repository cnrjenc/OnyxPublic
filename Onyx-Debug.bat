@echo off
rem Onyx Launcher - debug start, console stays open
set "ROOT=%~dp0"
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -STA -ExecutionPolicy Bypass -File "%ROOT%Onyx.ps1"
pause
