#Requires AutoHotkey v2.0
#NoTrayIcon
#Include "..\lib\MacroIpc.ahk"
DetectHiddenWindows true
try accepted := MacroIpc.Send(0x5562,0,Integer(A_Args[1]),0,"",Integer(A_Args[2]),1500)
catch
	ExitApp 2
ExitApp accepted = 1 ? 0 : 1
