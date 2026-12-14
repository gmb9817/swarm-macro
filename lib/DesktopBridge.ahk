DesktopDirectory() => EnvGet("SWARM_DESKTOP_DIR")
DesktopStartHotkey(*) => DesktopCommand(1)

BugrunRetry(kind,untilTime?) {
	static pending:=Map()
	if IsSet(untilTime) {
		pending[kind]:=untilTime
		MacroIniWrite untilTime,"settings\bugrun-retries.ini","Retry",kind
	} else if !pending.Has(kind) {
		value:=IniRead(A_WorkingDir "\settings\bugrun-retries.ini","Retry",kind,0)
		pending[kind]:=IsInteger(value) && value<=nowUnix()+120 ? Integer(value) : 0
	}
	return pending[kind]
}

BugrunFinish(kind,confirmed) {
	global
	local stamp:=nowUnix()
	if confirmed {
		LastBugrun%kind%:=stamp
		MacroIniWrite stamp,"settings\nm_config.ini","Collect","LastBugrun" kind
	}
	BugrunRetry(kind,confirmed ? 0 : stamp+120)
}

BugrunSchedule(&timers?) {
	global
	local kind, interval, result := Map(), multiplier := 1 - (MonsterRespawnTime ? MonsterRespawnTime : 0)/100
	timers := Map()
	for kind, interval in Map("Ladybugs",330,"RhinoBeetles",330,"Spider",1830,"Mantis",1230,"Scorpions",1230,"Werewolf",3630) {
		timers[kind] := [LastBugrun%kind%,interval,BugrunRetry(kind)]
		result[kind] := Max(timers[kind][3], LastBugrun%kind% + Floor(interval*multiplier) + 1)
	}
	return result
}

DesktopExportDefaults(config) {
	entries := JSON.parse(FileRead(A_ScriptDir "\DesktopSettings.json","UTF-8"))
	defaults := Map()
	for key, entry in entries {
		section := entry["section"]
		if entry["type"] != "secret" && config.Has(section) && config[section].Has(key)
			defaults[key] := String(config[section][key])
	}
	fileOut := FileOpen(DesktopDirectory() "\defaults.json","w","UTF-8-RAW")
	try fileOut.Write(JSON.stringify(defaults))
	finally fileOut.Close()
}

DesktopSettingsUnchanged(record := false) {
	static loaded := []
	files := ["nm_config.ini", "field_config.ini", "manual_planters.ini"]
	current := []
	for filename in files {
		try current.Push(FileRead(A_WorkingDir "\settings\" filename))
		catch
			return false
	}
	; A ready engine already has its route table and includes in memory.
	; Reuse it only if the runtime still matches the loaded version.
	current.Push(FileGetTime(A_ScriptFullPath,"M") ":" FileGetSize(A_ScriptFullPath))
	for directory in ["lib","paths","patterns"] {
		Loop Files A_WorkingDir "\" directory "\*.ahk", "FR"
			current.Push(A_LoopFileFullPath ":" A_LoopFileTimeModified ":" A_LoopFileSize)
	}
	if record {
		loaded := current
		return true
	}
	if current.Length != loaded.Length
		return false
	for index, contents in current {
		if !loaded.Has(index) || !(contents == loaded[index])
			return false
	}
	return true
}

DesktopTrackingFields(width, height) {
	global StandardFieldDefault
	static stamp := "", validated := []
	file := TokenRoot() "\settings\token_pattern.ini"
	if !FileExist(file) || !IsSet(StandardFieldDefault)
		return []
	key := width "x" height "|" FileGetTime(file,"M") "|" FileGetSize(file)
	if stamp != key {
		fields := []
		for field in StandardFieldDefault {
			try {
				if TokenProfile(field,width,height)
					fields.Push(field)
			}
		}
		validated := fields, stamp := key
	}
	return validated
}

DesktopHuntStatus(pid, field) {
	path := A_WorkingDir "\settings\hunt_live.tsv"
	if !pid || !FileExist(path) || DateDiff(A_Now,FileGetTime(path,"M"),"Seconds") > 5
		return 0
	row := StrSplit(Trim(FileRead(path,"UTF-8")),Chr(9))
	if row.Length < 12 || row[1] != pid || row[2] != field || !ProcessExist(pid)
		return 0
	if !RegExMatch(row[3],"^(visual|estimated|waiting|returning|home|outside|scanning|pursuing|roaming)$")
		return 0
	for col in [8,9,10,11] {
		if !IsInteger(row[col]) || row[col] < 0
			return 0
	}
	return Map("phase",row[3],"verified",Integer(row[8]),"moves",Integer(row[9]),
		"pursuit",Integer(row[10]),"recoveries",Integer(row[11]))
}

DesktopPublish() {
	global MacroState, state, objective, MacroStartTime, SessionRuntime, FieldName, BackpackPercentFiltered
	global SessionGatherTime, SessionConvertTime, SessionQuestsComplete, GatherStartTime, ConvertStartTime, offsetY, currentWalk
	dir := DesktopDirectory()
	if dir = ""
		return
	phase := MacroState = 1 ? "paused" : MacroState = 2 || state = "Begin" ? "running" : "ready"
	data := Map("phase",phase, "state",state, "objective",objective, "window",A_ScriptHwnd,
		"pid",DllCall("GetCurrentProcessId","UInt"), "seconds",SessionRuntime+MacroActivityElapsed(MacroStartTime,nowUnix()),
		"field",IsSet(FieldName) ? FieldName : "", "pack",IsSet(BackpackPercentFiltered) ? BackpackPercentFiltered : 0)
	tmp := dir "\engine.tmp"
	data["offset"] := IsSet(offsetY) ? offsetY : 0
	data["gather"] := SessionGatherTime + MacroActivityElapsed(IsSet(GatherStartTime) ? GatherStartTime : 0,nowUnix())
	data["convert"] := SessionConvertTime + MacroActivityElapsed(IsSet(ConvertStartTime) ? ConvertStartTime : 0,nowUnix())
	data["quests"] := SessionQuestsComplete
	global GoalStatus
	if IsSet(GoalStatus) && IsObject(GoalStatus)
		data["goal"]:=GoalStatus
	data["bugrunReady"] := BugrunSchedule(&timers)
	data["bugrunTimers"] := timers
	global StoryQuestTask, PolarQuest, BrownQuest, BuckoQuest, RileyQuest, QuestGatherFieldSlot, PolarPetals, PolarPetalGoal, BeePetalCounter
	if IsSet(StoryQuestTask) && IsObject(StoryQuestTask)
		data["story"] := StoryQuestTask.name " · " StoryQuestTask.description
	if state = "Gathering" && IsSet(QuestGatherFieldSlot) && QuestGatherFieldSlot {
		if InStr(objective,"Polar Quest") = 1 && IsSet(PolarQuest)
			data["repeatTitle"] := "북극곰 · " PolarQuest
		else if InStr(objective,"Brown Quest") = 1 && IsSet(BrownQuest)
			data["repeatTitle"] := "갈색곰 · " BrownQuest
		if InStr(objective,"Bucko Quest") = 1 && IsSet(BuckoQuest)
			data["repeatTitle"] := "벅코벌 · " BuckoQuest
		else if InStr(objective,"Riley Quest") = 1 && IsSet(RileyQuest)
			data["repeatTitle"] := "라일리벌 · " RileyQuest
		if InStr(objective,"Polar Quest") = 1 && IsSet(PolarPetals) && PolarPetals >= 0 && IsSet(PolarPetalGoal) && PolarPetalGoal {
			data["petals"] := PolarPetals, data["petalGoal"] := PolarPetalGoal
		}
		if IsSet(BeePetalCounter) && BeePetalCounter != "" && RegExMatch(objective,"^(Bucko|Riley) Quest")
			data["beePetals"] := (InStr(objective,"Bucko") = 1 ? "파랑" : "빨강") " 꽃잎 " BeePetalCounter
		if data.Has("repeatTitle")
			data["repeatStep"] := QuestGatherFieldSlot
	}
	try DesktopPlanterProgress(data)
	if phase = "running" && IsSet(currentWalk) && currentWalk.name = "pattern" {
		try {
			if track := DesktopHuntStatus(currentWalk.pid,data["field"])
				data["hunt"] := track
		}
	}
	hwnd := GetRobloxHWND()
	try {
		if hwnd {
			WinGetClientPos , , &w, &h, "ahk_id " hwnd
			data["viewport"] := w " × " h
			if w > 0 && h > 0
				data["trackingFields"] := DesktopTrackingFields(w,h)
		}
	}
	try {
		f := FileOpen(tmp,"w","UTF-8-RAW")
		try f.Write(JSON.stringify(data))
		finally f.Close()
		DllCall("MoveFileExW","Str",tmp,"Str",dir "\engine.json","UInt",1)
	}
}

DesktopPlanterProgress(data) {
	global
	local i, field, planter, remaining
	Loop 3 {
		i := A_Index
		if PlanterField%i% = "None" || PlanterHarvestTime%i% >= 2147483647
			continue
		if !((PlanterMode = 2 && HarvestFullGrown) || (PlanterMode = 1 && PlanterHarvestFull%i% = "Full"))
			continue
		field := StrReplace(PlanterField%i%, " ")
		for planter in %field%Planters {
			if planter[1] = PlanterName%i% && planter[4] > 0 {
				remaining := Max(0, PlanterHarvestTime%i% - nowUnix())
				data["growth" i] := Max(0, Round(100*(1-remaining/(3600*planter[4]))))
				break
			}
		}
	}
}

DesktopRecord(message, failure := false) {
	dir := DesktopDirectory()
	if !dir
		return
	line := FormatTime(,"HH:mm:ss") " " StrReplace(StrReplace(message,Chr(13),""),Chr(10)," · ")
	try FileAppend(RegExReplace(line,"i)https?://\S+","[링크]") Chr(10),dir "\events.log","UTF-8-RAW")
	if !failure
		return
	hwnd := GetRobloxHWND()
	if !hwnd || !WinActive("ahk_id " hwnd)
		return
	WinGetClientPos &x,&y,&w,&h,"ahk_id " hwnd
	bitmap := Gdip_BitmapFromScreen(x "|" y "|" w "|" h)
	if bitmap {
		try Gdip_SaveBitmapToFile(bitmap,dir "\failure.jpg")
		finally Gdip_DisposeImage(bitmap)
	}
}

DesktopCommand(action, *) {
	global MacroState, state
	static startIssued := false, startPending := false
	dir := DesktopDirectory()
	if dir = ""
		return 0
	switch action {
		case 5:
			; Recheck readiness in case F1 was pressed during the update handoff.
			if startPending || MacroState || state = "Begin" || FileExist(dir "\start.pending") || !FileExist(dir "\apply.ready")
				return 0
			startPending := true
			SetTimer (*) => ExitApp(), -100
		case 1, 4:
			if startPending || MacroState || state = "Begin"
				return 0
			if action = 1 && !startIssued && DesktopSettingsUnchanged() {
				startIssued := startPending := true
				SetTimer StartReadyEngine, -1
			} else {
				FileAppend String(action), dir "\start.pending"
				startPending := true
				SetTimer ReloadEngine, -25
			}
		case 2:
			if !MacroState
				return 0
			nm_Pause()
		case 3:
			if !MacroState && state != "Begin"
				return 0
			if MacroState = 1
				Pause false
			SetTimer stop, -25
		default: return 0
	}
	return 1

	StartReadyEngine() {
		startPending := false
		start()
	}

	ReloadEngine() {
		Reload()
		startPending := false
	}
}

DesktopReady() {
	dir := DesktopDirectory()
	if dir = ""
		return
	DesktopSettingsUnchanged(true)
	DesktopPublish()
	SetTimer DesktopPublish, 750
	if FileExist(dir "\start.pending") {
		action := Trim(FileRead(dir "\start.pending"))
		FileDelete dir "\start.pending"
		SetTimer (action = "4" ? start.Bind("BugrunOnce") : start), -1
	}
}
