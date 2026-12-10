DesktopDirectory() => EnvGet("SWARM_DESKTOP_DIR")
DesktopStartHotkey(*) => DesktopCommand(1)

DesktopPublish() {
	global MacroState, state, objective, MacroStartTime, SessionRuntime, FieldName, BackpackPercentFiltered
	dir := DesktopDirectory()
	if dir = ""
		return
	phase := MacroState = 1 ? "paused" : MacroState = 2 || state = "Begin" ? "running" : "ready"
	data := Map("phase",phase, "state",state, "objective",objective, "window",A_ScriptHwnd,
		"pid",DllCall("GetCurrentProcessId","UInt"), "seconds",SessionRuntime+MacroActivityElapsed(MacroStartTime,nowUnix()),
		"field",IsSet(FieldName) ? FieldName : "", "pack",IsSet(BackpackPercentFiltered) ? BackpackPercentFiltered : 0)
	tmp := dir "\engine.tmp"
	try {
		f := FileOpen(tmp,"w","UTF-8-RAW")
		try f.Write(JSON.stringify(data))
		finally f.Close()
		DllCall("MoveFileExW","Str",tmp,"Str",dir "\engine.json","UInt",1)
	}
}

DesktopCommand(action, *) {
	global MacroState, state
	dir := DesktopDirectory()
	if dir = ""
		return 0
	switch action {
		case 1:
			if MacroState || state = "Begin"
				return 0
			FileAppend "1", dir "\start.pending"
			SetTimer () => Reload(), -25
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
}

DesktopReady() {
	dir := DesktopDirectory()
	if dir = ""
		return
	DesktopPublish()
	SetTimer DesktopPublish, 750
	if FileExist(dir "\start.pending") {
		FileDelete dir "\start.pending"
		SetTimer start, -100
	}
}
