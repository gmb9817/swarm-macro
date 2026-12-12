#Requires AutoHotkey v2.0
#SingleInstance Ignore
#NoTrayIcon
#Include "lib\GroundProjection.ahk"
CoordMode "Mouse", "Screen"

fieldNames := ["Pine Tree","Stump","Sunflower","Dandelion","Mushroom","Blue Flower","Clover","Bamboo",
	"Spider","Strawberry","Pineapple","Cactus","Pumpkin","Rose","Mountain Top","Coconut","Pepper"]
fieldLabels := ["소나무숲","그루터기밭","해바라기밭","민들레밭","버섯밭","파란 꽃밭","클로버밭","대나무밭",
	"거미밭","딸기밭","파인애플밭","선인장밭","호박밭","장미밭","산꼭대기","코코넛밭","고추밭"]
picker := Gui(, "Swarm Macro · 밭 화면 보정")
picker.SetFont("s10", "Malgun Gothic")
picker.AddText("w360","매크로를 멈추고 밭 중앙에 서세요. 채집할 때와 같은 줌과 카메라 각도를 유지하세요.")
selection := picker.AddDropDownList("w360 Choose1 r10",fieldLabels)
picker.AddText("w360","게임에서 마우스를 옮겨 F8로 다섯 지점을 표시하면 해당 밭의 보정값이 저장됩니다.")
picker.AddButton("w175 Default","보정 시작").OnEvent("Click", (*) => picker.Hide())
picker.AddButton("x+10 w175","취소").OnEvent("Click", (*) => ExitApp())
picker.OnEvent("Close", (*) => ExitApp())
picker.OnEvent("Escape", (*) => ExitApp())
picker.Show()
WinWaitClose("ahk_id " picker.Hwnd)
field := fieldNames[selection.Value], displayField := fieldLabels[selection.Value]
picker.Destroy()
DirCreate(A_ScriptDir "\settings")
stages := ["밭 중앙에 선 캐릭터의 발밑", "발밑에서 오른쪽 한 칸", "발밑에서 앞쪽 한 칸",
	"안전하게 이동할 영역의 왼쪽 위 모서리", "안전하게 이동할 영역의 오른쪽 아래 모서리"]
points := [], width := 0, height := 0, hwnd := 0
projectionPoints := [], projectionMode := false, readyForProjection := false
projectionLabels := ["왼쪽 2칸, 뒤 2칸", "오른쪽 2칸, 뒤 2칸", "오른쪽 2칸, 앞 2칸", "왼쪽 2칸, 앞 2칸"]
TipNextPoint()

#HotIf IsSet(points) && WinActive("Roblox ahk_exe RobloxPlayerBeta.exe")
F8::RecordCalibrationPoint()
F7::StartProjectionCalibration()
#HotIf
F9::ExitApp()

TipNextPoint() {
	global points, stages
	ToolTip displayField "  " (points.Length+1) "/5  ·  " stages[points.Length+1] "`nF8 지정    F9 종료"
}

RecordTokenPoint() {
	global points, width, height, hwnd, field, readyForProjection
	active := WinActive("Roblox ahk_exe RobloxPlayerBeta.exe")
	if !active {
		ToolTip "로블록스 창을 선택하세요. F9 종료"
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
	if xx < 10 || yy > -10 || Abs(xy) > xx*0.4 || Abs(yx) > -yy*0.4 || xx/(-yy) > 2.5 || xx/(-yy) < 0.5 || Abs(det) < 75 {
		ToolTip "위에서 내려다보는 각도에서 발밑부터 다시 지정하세요. F8 시작"
		points := []
		return
	}
	leftBound := (yy*(ul[1]-f[1])-yx*(ul[2]-f[2]))/det
	frontBound := (xx*(ul[2]-f[2])-xy*(ul[1]-f[1]))/det
	rightBound := (yy*(lr[1]-f[1])-yx*(lr[2]-f[2]))/det
	backBound := (xx*(lr[2]-f[2])-xy*(lr[1]-f[1]))/det
	if leftBound > -1 || backBound > -1 || rightBound < 1 || frontBound < 1 {
		ToolTip "발밑을 포함하는 사각형을 지정하세요. F8로 발밑부터 다시 시작"
		points := []
		return
	}
	path := A_ScriptDir "\settings\token_pattern.ini"
	geometry := f[1] "," f[2] "," xx "," xy "," yx "," yy "," Round(leftBound, 3) "," Round(rightBound, 3) "," Round(backBound, 3) "," Round(frontBound, 3)
	IniWrite geometry, path, field, "Geometry"
	IniWrite width "x" height, path, field, "Viewport"
	IniWrite "", path, field, "GroundViewport"
	readyForProjection := true
	ToolTip "기본 보정 저장 완료 · F7 원근 보정 추가    F9 종료"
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
	ToolTip "카메라를 고정하고 발밑에서 왼쪽 2칸, 뒤 2칸을 F8로 지정하세요."
}

RecordProjectionCorner() {
	global projectionPoints, projectionLabels, projectionMode, points, width, height, hwnd, field
	if !WinActive("ahk_id " hwnd)
		return
	WinGetClientPos &left, &top, &w, &h, "ahk_id " hwnd
	if w != width || h != height {
		ToolTip "창 크기가 달라졌어요. F9로 닫고 보정을 다시 시작하세요."
		projectionMode := false
		return
	}
	MouseGetPos &x, &y
	x -= left, y -= top
	if x < 0 || y < 0 || x >= w || y >= h
		return
	projectionPoints.Push([x,y])
	if projectionPoints.Length < 4 {
		ToolTip "발밑에서 " projectionLabels[projectionPoints.Length+1] " · F8 지정"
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
		ToolTip "기본 보정과 지점이 일치하지 않아요. F7로 다시 시도하세요."
		projectionMode := false
		return
	}
	path := A_ScriptDir "\settings\token_pattern.ini"
	IniWrite RTrim(encoded,","), path, field, "GroundPoints"
	IniWrite width "x" height, path, field, "GroundViewport"
	ToolTip displayField " 원근 보정을 저장했어요."
	SetTimer(() => ExitApp(), -1600)
}
