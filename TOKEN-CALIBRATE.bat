@echo off
setlocal
set "AHK=%~dp0submacros\AutoHotkey64.exe"
if not exist "%AHK%" set "AHK=%~dp0submacros\AutoHotkey32.exe"
start "" "%AHK%" /script "%~dp0Token Calibration.ahk"
