@echo off
setlocal
if not exist "%~dp0submacros\AutoHotkey64.exe" exit /b 1
start "" "%~dp0submacros\AutoHotkey64.exe" /script "%~dp0Quest Route Calibration.ahk"
