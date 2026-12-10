#Requires AutoHotkey v2.0
#SingleInstance Off
#NoTrayIcon
#Include "lib\StoryRoutes.ahk"
SetWorkingDir A_ScriptDir

labels := [], names := []
for id,label in StoryRouteGivers() {
	if id != "black-bear" {
		labels.Push(label), names.Push(id)
	}
}
routeGui := Gui(, "퀘스트 NPC 경로 기록")
routeGui.Add("Text","w325","매크로를 정지하고 벌집 앞에서 시작하세요. 카메라를 고정한 채 WASD와 점프로 NPC 앞까지 이동하세요.")
choice := routeGui.Add("DropDownList","w325 Choose1",labels)
routeGui.Add("Button","y+10 Default","기록 준비").OnEvent("Click",Prepare)
routeGui.OnEvent("Close",(*) => ExitApp())
routeGui.Show()
recording := false, segments := [], lastMask := 0, lastChange := 0, started := 0
hiveSlot := "", baseSpeed := "", viewport := "", selected := "", owner := 0
keys := ["w","a","s","d","Space"]

#HotIf WinActive("Roblox ahk_exe RobloxPlayerBeta.exe")
F8::StartRoute()
F9::FinishRoute()
#HotIf
F10::ExitApp()

Prepare(*) {
	global selected, hiveSlot, baseSpeed
	selected := names[choice.Value]
	hiveSlot := IniRead("settings\nm_config.ini","Settings","HiveSlot","")
	baseSpeed := IniRead("settings\nm_config.ini","Settings","MoveSpeedNum","")
	if !IsNumber(hiveSlot) || !IsNumber(baseSpeed) || baseSpeed <= 0 {
		MsgBox "먼저 매크로에 벌집 번호와 기본 이동속도를 저장하세요."
		return
	}
	routeGui.Hide()
	ToolTip "벌집 앞에서 F8 시작 · NPC에게 말 걸기 표시가 보이면 F9 저장 · F10 취소"
}

StartRoute() {
	global recording, segments, lastMask, lastChange, started, viewport, owner
	if recording || !selected
		return
	owner := WinActive("Roblox ahk_exe RobloxPlayerBeta.exe")
	if !owner
		return
	WinGetClientPos ,, &width, &height, "ahk_id " owner
	viewport := width "x" height
	segments := [], lastMask := 0
	started := lastChange := A_TickCount
	recording := true
	ToolTip "경로 기록 중 · NPC 앞에서 F9 저장"
	SetTimer RecordKeys, 20
}

RecordKeys() {
	global recording, lastMask, lastChange
	if !recording
		return
	if !WinActive("ahk_id " owner) || A_TickCount-started > 180000 || segments.Length > 449 {
		SetTimer RecordKeys, 0
		recording := false
		ToolTip "기록을 중단했어요. Roblox 화면에서 벌집으로 돌아온 뒤 F8을 눌러 다시 시작하세요."
		return
	}
	mask := 0
	for index,key in keys {
		if GetKeyState(key,"P")
			mask |= 1 << (index-1)
	}
	if mask != lastMask || A_TickCount-lastChange >= 29000 {
		segments.Push(lastMask ":" Max(1,A_TickCount-lastChange))
		lastMask := mask, lastChange := A_TickCount
	}
}

FinishRoute() {
	global recording
	if !recording
		return
	RecordKeys()
	if !recording
		return
	SetTimer RecordKeys,0
	recording := false
	segments.Push(lastMask ":" Max(1,A_TickCount-lastChange))
	encoded := ""
	for segment in segments
		encoded .= segment ";"
	encoded := RTrim(encoded,";")
	if !StoryRouteSteps(encoded) {
		ToolTip "경로를 저장하지 못했어요. F8로 다시 시도하세요."
		return
	}
	DirCreate "settings"
	IniWrite "1", "settings\story_routes.ini", selected, "Version"
	IniWrite hiveSlot, "settings\story_routes.ini", selected, "Hive"
	IniWrite baseSpeed, "settings\story_routes.ini", selected, "Speed"
	IniWrite viewport, "settings\story_routes.ini", selected, "Viewport"
	IniWrite encoded, "settings\story_routes.ini", selected, "Steps"
	ToolTip "NPC 경로를 저장했어요."
	SetTimer (() => ExitApp()), -1500
}
