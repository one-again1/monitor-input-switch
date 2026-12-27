@echo off
rem Same as Start-MonitorHotkey.vbs, but keeps the console visible for troubleshooting.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0MonitorSwitch.ps1" daemon -Config "%~dp0config.json" -LogPath "%~dp0hotkey.log"
if errorlevel 1 pause
