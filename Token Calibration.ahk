#Requires AutoHotkey v2.0
#SingleInstance Off
#NoTrayIcon
#Include "lib\GroundProjection.ahk"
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
projectionPoints := [], projectionMode := false, readyForProjection := false
projectionLabels := ["left 2, back 2", "right 2, back 2", "right 2, forward 2", "left 2, forward 2"]
TipNextPoint()

#HotIf WinActive("Roblox ahk_exe RobloxPlayerBeta.exe")
F8::RecordCalibrationPoint()
F7::StartProjectionCalibration()
#HotIf
F9::ExitApp()

TipNextPoint() {
	global points, stages
	ToolTip "Point to " stages[points.Length+1] " and press F8. F9 cancels."
}

RecordTokenPoint() {
	global points, width, height, hwnd, field, readyForProjection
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
	IniWrite "", path, field, "GroundViewport"
	readyForProjection := true
	ToolTip "Profile saved. F7 for optional perspective calibration, F9 to close."
}

RecordCalibrationPoint() {
	global readyForProjection, projectionMode
	if projectionMode
		RecordProjectionCorner()
	else if !readyForProjection
		RecordTokenPoint()
}

StartProjectionCalibration() {
	global readyForProjection, projectionMode, projectionPoints
	if !readyForProjection
		return
	projectionMode := true, projectionPoints := []
	ToolTip "From your feet mark tiles at left 2, back 2. Keep the camera fixed. Press F8."
}

RecordProjectionCorner() {
	global projectionPoints, projectionLabels, projectionMode, points, width, height, hwnd, field
	if !WinActive("ahk_id " hwnd)
		return
	WinGetClientPos &left, &top, &w, &h, "ahk_id " hwnd
	if w != width || h != height {
		ToolTip "Viewport changed. Reopen calibration for this window size."
		projectionMode := false
		return
	}
	MouseGetPos &x, &y
	x -= left, y -= top
	if x < 0 || y < 0 || x >= w || y >= h
		return
	projectionPoints.Push([x,y])
	if projectionPoints.Length < 4 {
		ToolTip "From your feet mark " projectionLabels[projectionPoints.Length+1] ". Press F8."
		return
	}
	reference := [], encoded := ""
	for i, tile in [[-2,-2],[2,-2],[2,2],[-2,2]] {
		pixel := projectionPoints[i]
		reference.Push([pixel[1],pixel[2],tile[1],tile[2]])
		encoded .= pixel[1] "," pixel[2] ","
	}
	map := BuildGroundProjection(reference,width,height)
	origin := map ? ProjectGroundPixel(map,points[1][1],points[1][2]) : 0
	right := map ? ProjectGroundPixel(map,points[2][1],points[2][2]) : 0
	forward := map ? ProjectGroundPixel(map,points[3][1],points[3][2]) : 0
	if !origin || !right || !forward || Abs(origin.x)+Abs(origin.y) > 0.65
		|| Abs(right.x-origin.x-1)+Abs(right.y-origin.y) > 0.65
		|| Abs(forward.y-origin.y-1)+Abs(forward.x-origin.x) > 0.65 {
		ToolTip "Ground points do not agree with the first calibration. F7 to retry."
		projectionMode := false
		return
	}
	path := A_ScriptDir "\settings\token_pattern.ini"
	IniWrite RTrim(encoded,","), path, field, "GroundPoints"
	IniWrite width "x" height, path, field, "GroundViewport"
	ToolTip "Perspective calibration saved for " field "."
	SetTimer(() => ExitApp(), -1600)
}
