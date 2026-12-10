#Requires AutoHotkey v2.0
#SingleInstance Off
#NoTrayIcon
CoordMode "Mouse", "Screen"

choice := InputBox("Use the same zoom and overhead camera for Natro's Token pattern. Start from the field center.", "Token pattern calibration", "w480", "Pine Tree")
if choice.Result != "OK"
	ExitApp
field := Trim(choice.Value)
if !RegExMatch(field, "^[a-zA-Z ]{2,20}$")
	ExitApp

stages := ["your character's feet at the field center", "the point one flower tile to the right", "the point one flower tile straight ahead",
	"the upper left corner of the safe part of the field", "the lower right corner of the safe part of the field"]
points := [], width := 0, height := 0, hwnd := 0
TipNextPoint()

#HotIf WinActive("Roblox ahk_exe RobloxPlayerBeta.exe")
F8::RecordTokenPoint()
#HotIf
F9::ExitApp()

TipNextPoint() {
	global points, stages
	ToolTip "Point to " stages[points.Length+1] " and press F8. F9 cancels."
}

RecordTokenPoint() {
	global points, width, height, hwnd, field
	active := WinActive("Roblox ahk_exe RobloxPlayerBeta.exe")
	if !active {
		ToolTip "Switch to Roblox to mark a point. F9 cancels."
		return
	}
	WinGetClientPos &left, &top, &w, &h, "ahk_id " active
	if !points.Length {
		width := w, height := h, hwnd := active
	} else if active != hwnd || w != width || h != height {
		points := []
		TipNextPoint()
		return
	}
	MouseGetPos &x, &y
	x -= left, y -= top
	if x < 0 || y < 0 || x >= w || y >= h
		return
	points.Push([x, y])
	if points.Length < 5 {
		TipNextPoint()
		return
	}

	f := points[1], r := points[2], n := points[3], ul := points[4], lr := points[5]
	xx := r[1]-f[1], xy := r[2]-f[2], yx := n[1]-f[1], yy := n[2]-f[2]
	det := xx*yy - xy*yx
	if xx < 10 || yy > -10 || Abs(xy) > xx*0.4 || Abs(yx) > -yy*0.4 || xx/(-yy) > 2 || xx/(-yy) < 0.5 || Abs(det) < 75 {
		ToolTip "Use an overhead view and mark the two adjacent tiles. Press F8 to start again."
		points := []
		return
	}
	leftBound := (yy*(ul[1]-f[1])-yx*(ul[2]-f[2]))/det
	frontBound := (xx*(ul[2]-f[2])-xy*(ul[1]-f[1]))/det
	rightBound := (yy*(lr[1]-f[1])-yx*(lr[2]-f[2]))/det
	backBound := (xx*(lr[2]-f[2])-xy*(lr[1]-f[1]))/det
	if leftBound > -1 || backBound > -1 || rightBound < 1 || frontBound < 1 {
		ToolTip "Mark a safe rectangle surrounding the starting point. Press F8 to start again."
		points := []
		return
	}
	path := A_ScriptDir "\settings\token_pattern.ini"
	geometry := f[1] "," f[2] "," xx "," xy "," yx "," yy "," Round(leftBound, 3) "," Round(rightBound, 3) "," Round(backBound, 3) "," Round(frontBound, 3)
	IniWrite geometry, path, field, "Geometry"
	IniWrite width "x" height, path, field, "Viewport"
	ToolTip "Token profile saved for " field "."
	SetTimer(() => ExitApp(), -1600)
}
