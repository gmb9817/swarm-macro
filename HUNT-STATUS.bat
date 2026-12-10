@echo off
setlocal
chcp 65001 > nul
"%~dp0submacros\AutoHotkey64.exe" "%~dp0submacros\HuntStatus.ahk"
