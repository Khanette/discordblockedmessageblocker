@echo off
chcp 65001 >nul
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0hide-blocked.ps1" -Action Uninstall -RestartDiscord
echo.
pause
