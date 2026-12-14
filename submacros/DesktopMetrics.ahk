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
    panel.MarginX := 12, panel.MarginY := 8
    panel.SetFont("s11 bold cFFFFFF", "Malgun Gothic")
    heading := panel.AddText("x12 y8 w162 h23")
    panel.SetFont("s9 norm cFFCB45")
    statsNote := panel.AddText("x174 y11 w134 h19 Right")
    task := panel.AddText("x12 y34 w296 h36 +0x80")
    rules := [panel.AddText("x12 y74 w296 h1"), panel.AddText("x12 y135 w296 h1")]
    metrics := []
    for name in ["꿀 순증가","예상 꿀 / 시간"] {
        x := A_Index=1 ? 12 : 164
        label := panel.AddText("x" x " y83 w144 h18")
        valueLabel := panel.AddText("x" x " y101 w144 h24 +0x4000", "—")
        metrics.Push({name:name,label:label,number:valueLabel})
    }
    panel.SetFont("s9 bold")
    logTitle := panel.AddText("x12 y144 w296 h19")
    panel.SetFont("s9 norm")
    recent := []
    Loop 3
        recent.Push(panel.AddText("x12 y" (166+(A_Index-1)*19) " w296 h19 +0x4080"))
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
    muted:=light ? "c555C68" : "cB6BBC6"
    primary:=light ? "c21232B" : "cFFFFFF"
    for rule in rules
        rule.Opt(light ? "+BackgroundE4E5EA" : "+Background36363B")
    for item in metrics {
        item.label.Text:=MonitorLabel(item.name)
        item.label.SetFont(muted)
        item.number.SetFont("s11 bold " primary,"Segoe UI")
    }
    logTitle.SetFont(primary)
    logTitle.Text:=MonitorLabel("최근 기록")
    statsNote.SetFont(muted)
    for line in recent
        line.SetFont(light ? "c505560" : "cDFE6EE")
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

MonitorAmount(value) {
    return RegExReplace(String(Round(value)), "\d(?=(?:\d{3})+$)", "$0,")
}

MonitorSamples(path, pid) {
    static cacheKey:="", cache:=0
    if !FileExist(path)
        return 0
    key:=pid "|" FileGetSize(path) "|" FileGetTime(path,"M")
    if key=cacheKey
        return cache
    ; Same 6,000-line window as DesktopServer. Work backwards to find
    ; the latest session when the macro has returned to the ready screen.
    fileIn:=FileOpen(path,"r","UTF-8")
    try {
        if fileIn.Length>480000 {
            fileIn.Seek(-480000,2)
            fileIn.ReadLine()
        }
        rows:=StrSplit(RTrim(fileIn.Read(),Chr(13) Chr(10)),Chr(10),Chr(13))
    } finally fileIn.Close()
    pair:=0
    loop Min(rows.Length,6000) {
        line:=rows[rows.Length-A_Index+1]
        if !RegExMatch(line,"^\d+,\d+,\d+,\d+,\d+$")
            continue
        row:=StrSplit(line,",")
        if row[5]<10 || row[4]>row[5] || (pid && row[2]!=pid)
            continue
        if !pair
            pair:={first:row,last:row},pid:=row[2]
        else
            pair.first:=row
    }
    cacheKey:=key,cache:=pair
    return pair
}

MonitorStats(engine, path) {
    pair:=MonitorSamples(path,engine["phase"]="ready" ? 0 : engine["pid"])
    values:=["—","—"]
    if pair {
        elapsed:=pair.last[1]-pair.first[1]
        gain:=pair.last[3]-pair.first[3]
        if elapsed>0
            values[1]:=MonitorAmount(gain)
        if elapsed>=60
            values[2]:=MonitorAmount(gain*3600/elapsed)
    }
    note:=engine["phase"]="ready" ? (pair ? "마지막 채집 기록" : "실행 후 측정 시작") : ""
    return {values:values,note:note}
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
        stats:=MonitorStats(engine,folder "\hud.csv")
        for i,item in metrics {
            if item.number.Text!=stats.values[i]
                item.number.Text:=stats.values[i]
        }
        statsNote.Text:=MonitorLabel(stats.note)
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
        lines := []
        if FileExist(folder "\events.log")
            lines := StrSplit(Trim(FileRead(folder "\events.log","UTF-8"),Chr(13) Chr(10)),Chr(10),Chr(13))
        for i,line in recent
            line.Text := i<=lines.Length ? MonitorText(lines[lines.Length-i+1]) : ""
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
