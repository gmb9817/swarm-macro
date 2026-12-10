@echo off
setlocal
chcp 65001 > nul
cd /d "%~dp0"

if not exist "submacros\AutoHotkey32.exe" goto missing
if not exist "submacros\natro_macro.ahk" goto missing
if not exist "lib\TrustedMovement.ahk" goto missing

if not "%~3"=="" (
    echo Starting Swarm Macro after the configured delay.
    timeout /t "%~3" >nul 2>nul
)
start "" "%~dp0submacros\AutoHotkey32.exe" "%~dp0submacros\natro_macro.ahk" %*
exit /b 0

:missing
echo Swarm Macro files are missing. Extract the complete release ZIP and run START.bat from that folder.
pause >nul
exit /b 1
