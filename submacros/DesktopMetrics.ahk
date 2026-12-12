#Requires AutoHotkey v2
#NoTrayIcon
#SingleInstance Off
#Include "..\lib\Gdip_All.ahk"
#Include "..\lib\Gdip_ImageSearch.ahk"
#Include "..\lib\JSON.ahk"
#Include "..\lib\Roblox.ahk"
#Include "..\lib\PolarQuestTitle.ahk"
#Include "..\lib\ActivityProgress.ahk"
#Include "..\lib\nowUnix.ahk"

folder := EnvGet("SWARM_DESKTOP_DIR")
if !folder || !A_Args.Length
    ExitApp
owner := Integer(A_Args[1])
bitmaps := Map()
token := Gdip_Startup()
OnExit((*) => Gdip_Shutdown(token))
if A_Args.Length > 1 {
    monitorPrefs := "", monitorEnglish := false
    japaneseLabels := JSON.parse(FileRead(A_ScriptDir "\..\ui\japanese.json","UTF-8"))
    monitorJapanese := false
    monitorLabels := JSON.parse(FileRead(A_ScriptDir "\..\ui\english.json","UTF-8"))
    panel := Gui("+AlwaysOnTop +ToolWindow", "Swarm Macro · 실행 상태")
    panel.BackColor := "1E1E21"
    panel.SetFont("s10 cFFFFFF", "Malgun Gothic")
    heading := panel.AddText("w302 h24", "기록 불러오는 중")
    panel.SetFont("s9 cFFCB45")
    task := panel.AddText("w302 h36")
    panel.SetFont("s9 cDFE6EE")
    recent := panel.AddText("w302 h68")
    panel.OnEvent("Close", (*) => ExitApp())
    MonitorAppearance()
    panel.Show("NoActivate x20 y170")
    SetTimer RefreshMonitor, 1000
    RefreshMonitor()
    return
}

lastSample := 0
lastState := ""
while ProcessExist(owner) {
    try {
        engine := JSON.parse(FileRead(folder "\engine.json", "UTF-8"))
        if engine["phase"] = "running" && ProcessExist(engine["pid"]) {
            hwnd := GetRobloxHWND()
            if hwnd && WinActive("ahk_id " hwnd) && GetRobloxClientPos(hwnd) {
                interval := engine["state"] = "Converting" ? 2000 : 15000
                if A_TickCount-lastSample >= interval || lastState != engine["state"] {
                    lastState := engine["state"]
                    lastSample := A_TickCount
                    hud := ReadActivityHud(hwnd, Max(0,engine.Get("offset",0)),true)
                    if hud && hud.honey >= 0 && hud.pollen >= 0 {
                        line := nowUnix() "," engine["pid"] "," hud.honey "," hud.pollen "," hud.capacity
                        FileAppend(line Chr(10), folder "\hud.csv","UTF-8-RAW")
                    }
                }
            }
        }
    }
    Sleep 1500
}
ExitApp

MonitorAppearance() {
    global panel, heading, task, recent, monitorPrefs, monitorEnglish, monitorJapanese
    value := "ko dark"
    try value := Trim(FileRead(A_ScriptDir "\..\settings\appearance.txt","UTF-8"))
    if value = monitorPrefs
        return
    monitorPrefs := value
    monitorEnglish := SubStr(value,1,2) = "en"
    monitorJapanese := SubStr(value,1,2) = "ja"
    light := InStr(value,"light")
    panel.Title := monitorJapanese ? "Swarm Macro · 実行状態" : monitorEnglish ? "Swarm Macro · Status" : "Swarm Macro · 실행 상태"
    panel.BackColor := light ? "FFFFFF" : "1E1E21"
    heading.SetFont(light ? "c21232B" : "cFFFFFF")
    task.SetFont(light ? "c795000" : "cFFCB45")
    recent.SetFont(light ? "c505560" : "cDFE6EE")
    heading.Text := monitorJapanese ? "履歴を読込中" : monitorEnglish ? "Loading history" : "기록 불러오는 중"
    if WinExist("ahk_id " panel.Hwnd)
        WinRedraw("ahk_id " panel.Hwnd)
}

MonitorLabel(value) {
    global monitorEnglish, monitorJapanese, monitorLabels, japaneseLabels
    if !(monitorEnglish || monitorJapanese) || !RegExMatch(value,"[가-힣]")
        return value
    value := RegExReplace(value,"(\d+)회",monitorJapanese ? "$1回" : "×$1")
    for k,v in (monitorJapanese ? japaneseLabels : monitorLabels)
        value := StrReplace(value,k,v,true)
    return value
}

RefreshMonitor() {
    global heading, task, recent, folder, owner, monitorEnglish
    MonitorAppearance()
    if !ProcessExist(owner)
        ExitApp
    try {
        engine := JSON.parse(FileRead(folder "\engine.json","UTF-8"))
        seconds := engine["phase"] = "ready" ? 0 : engine["seconds"]
        phase := Map("ready","대기 중","paused","일시정지","running","실행 중")
        heading.Text := MonitorLabel(phase.Get(engine["phase"],"준비 중")) "    " Format("{:02}:{:02}:{:02}",seconds//3600,Mod(seconds//60,60),Mod(seconds,60))
        if engine.Has("hunt") {
            hunt := engine["hunt"]
            status := Map("home","시작점 복귀 중","outside","반경 안의 토큰 대기","scanning","토큰 탐색 중","pursuing","토큰으로 이동 중","visual","위치 확인","estimated","이동 거리로 추정","waiting","위치 재확인 중","returning","제자리 채집으로 전환")
            task.Text := MonitorLabel(MonitorText(engine["field"]) " · " status.Get(hunt["phase"],"채집 중")
                . "`n토큰 추적 시도 " hunt["pursuit"] "회 · 위치 복구 " hunt["recoveries"] "회")
        } else if engine.Has("repeatTitle") {
            step := engine.Has("beePetals") ? engine["beePetals"] : engine.Has("petals") ? (engine["petalGoal"]=50 ? "초록" : "분홍") " 꽃잎 " engine["petals"] "/" engine["petalGoal"] : "목표 " engine["repeatStep"]
            task.Text := MonitorLabel(engine["repeatTitle"] "`n" step " · " MonitorText(engine["field"]) " 채집 중")
        } else
            task.Text := MonitorText(engine["state"] ": " engine["objective"])
        lines := StrSplit(Trim(FileRead(folder "\events.log","UTF-8"),Chr(10)),Chr(10))
        output := ""
        Loop Min(3,lines.Length)
            output .= SubStr(MonitorText(lines[lines.Length-A_Index+1]),1,38) Chr(10)
        recent.Text := output
    }
}

MonitorText(value) {
    global monitorEnglish, monitorJapanese
    if monitorEnglish
        return MonitorLabel(value)
    static labels := Map("Startup: UI","실행 준비 완료","Begin: Macro","매크로 시작","Begin: Main Loop","자동 진행 시작",
        "Gathering:","채집 ·","Traveling:","이동 ·","Converting:","변환 ·","Backpack Emptied","가방 변환 완료",
        "Backpack","가방","Bugrun:","버그런 ·","Attacking:","전투 ·","Looting:","보상 수집 ·",
        "Rhino Beetles","코뿔소딱정벌레","Mantis","사마귀","Ladybugs","무당벌레","Werewolf","늑대인간","Scorpions","전갈",
        "Blue Flower","파란 꽃밭","Pineapple","파인애플밭","Pumpkin","호박밭","Spider","거미","Bamboo","대나무밭",
        "Rose","장미밭","Clover","클로버밭","Mushroom","버섯밭","Strawberry","딸기밭","Pine Tree","소나무숲","Stump","그루터기밭","Hive","벌집","Resetting: Character","캐릭터 재설정")
    for word, label in labels
        value := StrReplace(value,word,label)
    return monitorJapanese ? MonitorLabel(value) : value
}
