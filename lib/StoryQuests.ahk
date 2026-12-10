#Include "StoryRoutes.ahk"

StoryCatalog() {
	static catalog := 0
	if catalog
		return catalog
	items := JSON.parse(FileRead(A_ScriptDir "\..\lib\data\story-quests.json", "UTF-8"))
	catalog := Map()
	for quest in items {
		key := nm_NormalizeQuestName(quest[2])
		if catalog.Has(key)
			catalog[key] := 0
		else
			catalog[key] := quest
	}
	return catalog
}

StoryQuestKey(title) {
	title := RegExReplace(title, "\bAII\b", "All")
	return nm_NormalizeQuestName(RegExReplace(title,
		"i)^\s*(?:(?:black|mother|panda|science|dapper|spirit)\s+bear|onett)\s*[:–—]\s*"))
}

; Only the known progress bars map to an action. Other paint is unreadable.
StoryRowState(frame, y) {
	if y < 0 || y+36 >= frame.height || frame.width < 304
		return "unknown"
	rows := [6,34]
	full := true, active := false
	for dy in rows {
		for x in [22,290,297] {
			color := NumGet(frame.scan,(y+dy)*frame.stride+x*4,"UInt") & 0xffffff
			switch color {
				case 0x89e871:
					continue
				case 0xf46c55,0x6eff60:
					active := true, full := false
				default:
					full := false
			}
		}
	}
	return full ? "complete" : active ? "active" : "unknown"
}

StoryReadPanel(bitmap, catalog, deadline := 0) {
	headers := nm_ReadQuestHeaders(bitmap,deadline)
	pages := Map()
	if !headers.Length
		return pages
	frame := GdipSearchFrame(bitmap)
	try {
		if !frame.data
			return pages
		for index, header in headers {
			key := StoryQuestKey(header.text)
			quest := catalog.Get(key,0)
			if !quest
				continue
			border := headers.Has(index+1) ? headers[index+1].y : frame.height
			states := [], complete := true
			for step, objective in quest[3] {
				y := header.y+40+(step-1)*50
				state := y+36 < border ? StoryRowState(frame,y) : "unknown"
				states.Push(state)
				complete := complete && state = "complete"
			}
			after := header.y+40+states.Length*50
			; Unknown or hidden rows can direct gathering but cannot authorize a turn-in.
			complete := complete && (headers.Has(index+1) && Abs(after-border) <= 16
				|| after+36 < border && StoryRowState(frame,after) = "unknown")
			pages[key] := {quest:quest, states:states, complete:complete}
		}
		return pages
	} finally frame.Close()
}

StoryField(color, bees, configured) {
	switch color {
		case "red": return bees >= 35 ? "Pepper" : (bees >= 15 ? "Rose" : (bees >= 5 ? "Strawberry" : "Mushroom"))
		case "blue": return bees >= 15 ? "Pine Tree" : (bees >= 5 ? "Bamboo" : "Blue Flower")
		case "white": return bees >= 10 ? "Pineapple" : (bees >= 5 ? "Spider" : "Sunflower")
		default: return StoryFieldUnlocked(configured,bees) ? configured : "Sunflower"
	}
}

StoryFieldUnlocked(field, bees) {
	static required := Map("Clover",5,"Bamboo",5,"Spider",5,"Strawberry",5,
		"Pineapple",10,"Stump",10,"Cactus",15,"Pumpkin",15,"Rose",15,"Pine Tree",15,
		"Mountain Top",25,"Coconut",35,"Pepper",35)
	return field != "" && field != "None" && bees >= required.Get(field,0)
}

StoryPlan(pages, bees, configured, routes?) {
	if !IsSet(routes)
		routes := Map("black-bear",true)
	job := 0, combat := 0, blocked := 0, turnIn := 0
	for key, page in pages {
		info := page.quest
		if page.complete && routes.Has(info[1])
			turnIn := key
		else if page.complete && !blocked
			blocked := {name:info[2], description:"turn in at " info[1]}
		for row, objective in info[3] {
			if page.states[row] != "active"
				continue
			task := {key:key, name:info[2], step:row, description:objective[3],
				field:"", mob:"", priority:(info[1] = "black-bear" ? 0 : 1)}
			switch objective[1] {
				case "field": task.field := objective[2]
				case "color": task.field := StoryField(objective[2],bees,configured)
				case "mob": task.mob := objective[2]
			}
			if task.field && StoryFieldUnlocked(task.field,bees) {
				if !job || task.priority < job.priority
					job := task
			} else if task.mob {
				if !combat || task.priority < combat.priority
					combat := task
			} else if !blocked {
				blocked := task
			}
		}
	}
	return {job:job, combat:combat, blocked:blocked, turnIn:turnIn}
}

nm_StoryCapture(deadline := 0) {
	hwnd := GetRobloxHWND()
	if !hwnd || !WinActive("ahk_id " hwnd) || !GetRobloxClientPos(hwnd) || windowWidth < 310 || windowHeight < 425
		return Map()
	height := windowHeight-180
	bitmap := Gdip_BitmapFromScreen(windowX "|" windowY+150 "|310|" height)
	if !bitmap
		return Map()
	try return StoryReadPanel(bitmap,StoryCatalog(),deadline)
	finally Gdip_DisposeImage(bitmap)
}

nm_StoryQuestVisit() {
	global StoryQuestCheck, StoryQuestTask, QuestGatherField, RotateQuest, HiveBees, FieldName1
	static nextScan := 0, nextVisit := Map(), nextCombat := 0, pending := Map(), failures := Map()
	if !StoryQuestCheck
		return false
	if nowUnix() < nextScan {
		if StoryQuestTask {
			QuestGatherField := StoryQuestTask.field, RotateQuest := "Story"
			return true
		}
		return false
	}
	nextScan := nowUnix()+45
	StoryQuestTask := 0
	if IsSet(RotateQuest) && RotateQuest = "Story"
		QuestGatherField := "None"
	if !nm_OpenMenu("questlog") || !GetRobloxClientPos()
		return false
	MouseMove windowX+110, windowY+215
	SendInput "{WheelUp 22}"
	Sleep 350
	pages := Map(), deadline := A_TickCount+10000
	Loop 18 {
		if A_TickCount >= deadline
			break
		for key, page in nm_StoryCapture(deadline) {
			if !pages.Has(key) {
				pages[key] := page
			} else {
				for row, state in page.states {
					if state != "unknown"
						pages[key].states[row] := state
				}
				pages[key].complete := pages[key].complete || page.complete
			}
		}
		if A_Index < 18 {
			SendInput "{WheelDown}"
			Sleep 300
		}
	}
	routes := nm_StoryAvailableRoutes()
	plan := StoryPlan(pages,HiveBees,FieldName1,routes)
	active := Map()
	for key, page in pages {
		giver := page.quest[1]
		active[giver] := key
		if pending.Has(giver) && key != pending[giver] {
			nm_setStatus("Quest", StoryRouteGivers()[giver] " quest confirmed: " page.quest[2])
			pending.Delete(giver), failures[giver] := 0
		}
	}
	giver := plan.turnIn ? pages[plan.turnIn].quest[1] : ""
	if giver && nowUnix() < nextVisit.Get(giver,0)
		giver := ""
	if !giver {
		for id in routes {
			if !active.Has(id) && nowUnix() >= nextVisit.Get(id,0) {
				giver := id
				break
			}
		}
	}
	if giver {
		if pending.Has(giver)
			failures[giver] := failures.Get(giver,0)+1
		pending[giver] := active.Get(giver,"")
		nextVisit[giver] := nowUnix()+Min(900,120*(failures.Get(giver,0)+1))
		nm_setStatus("Traveling", StoryRouteGivers()[giver] " story quest")
		nm_StoryFollowRoute(giver, routes[giver])
		nextScan := nowUnix()
		return false
	}
	if plan.job {
		StoryQuestTask := plan.job
		QuestGatherField := plan.job.field, RotateQuest := "Story"
		return true
	}
	if plan.combat && nowUnix() >= nextCombat {
		nextCombat := nowUnix()+75
		nm_StoryCombat(plan.combat)
		return false
	}
	if plan.blocked
		nm_setStatus("Quest", plan.blocked.name " — manual objective: " plan.blocked.description)
	return false
}

nm_StoryAvailableRoutes() {
	global HiveSlot, MoveSpeedNum
	available := Map("black-bear", true)
	if !GetRobloxClientPos()
		return available
	path := "settingsstory_routes.ini"
	for id in StoryRouteGivers() {
		if id = "black-bear" || IniRead(path,id,"Version","") != "1"
			|| IniRead(path,id,"Hive","") != HiveSlot || IniRead(path,id,"Viewport","") != windowWidth "x" windowHeight
			continue
		speed := IniRead(path,id,"Speed","")
		if !IsNumber(speed) || Abs(speed-MoveSpeedNum) > 0.01
			continue
		route := StoryRouteSteps(IniRead(path,id,"Steps",""))
		if route
			available[id] := route
	}
	return available
}

nm_StoryFollowRoute(id, route) {
	global HiveConfirmed, SC_E, bitmaps, paths
	nm_Reset()
	HiveConfirmed := false
	app := GetRobloxHWND()
	if !app || !WinActive("ahk_id " app)
		return false
	nm_setShiftLock(0)
	if IsObject(route) {
		nm_createWalk(StoryRouteScript(route))
		seconds := route.duration/1000+12
	} else {
		nm_createPath(paths["gtq"]["black"])
		seconds := 120
	}
	try {
		KeyWait "F14", "D T5 L"
		KeyWait "F14", "L T" seconds
	} finally {
		nm_endWalk()
		Send "{w up}{a up}{s up}{d up}{Space up}"
	}
	if !WinActive("ahk_id " app) || !GetRobloxClientPos(app)
		return false

	; Confirm the giver by text before sending the interaction key.
	giver := StoryRouteGivers()[id], offset := GetYOffset(app)
	top := Max(0,offset+18), width := Min(680,windowWidth), height := Min(185,windowHeight-top)
	if height < 35
		return false
	hud := Gdip_BitmapFromScreen((windowX+(windowWidth-width)//2) "|" (windowY+top) "|" width "|" height)
	if !hud
		return false
	enlarged := 0, matched := false
	try {
		enlarged := Gdip_ResizeBitmap(hud,width*2,height*2,7)
		matched := enlarged && StoryRoutePromptMatches(nm_QuestOcrText(enlarged,true),giver)
	} catch {
		matched := false
	} finally {
		if enlarged
			Gdip_DisposeImage(enlarged)
		Gdip_DisposeImage(hud)
	}
	if !matched || !WinActive("ahk_id " app) {
		nm_setStatus("Quest", giver " interaction not verified. Check the recorded route.")
		return false
	}

	SendInput "{" SC_E " down}"
	try Sleep 85
	finally SendInput "{" SC_E " up}"
	Sleep 850
	Loop 42 {
		if !WinActive("ahk_id " app) || !GetRobloxClientPos(app)
			return false
		x := windowX+windowWidth//2-50, y := windowY+2*windowHeight//3
		panel := Gdip_BitmapFromScreen(x "|" y "|100|" windowHeight//3)
		if !panel
			return false
		try found := Gdip_ImageSearch(panel,bitmaps["dialog"],&position := "",,,,,10,,3) = 1
		finally Gdip_DisposeImage(panel)
		if !found
			break
		point := StrSplit(position,",")
		MouseMove x+50, y+point[2]-15
		Click
		Sleep 180
	}
	return true
}

nm_StoryQuestProg() {
	global StoryQuestTask, QuestGatherField, StoryQuestComplete
	StoryQuestComplete := false
	if !StoryQuestTask
		return
	if !GetKeyState("F14") && !nm_OpenMenu("questlog")
		return
	page := nm_StoryCapture(A_TickCount+1200).Get(StoryQuestTask.key,0)
	if page && (page.complete || page.states[StoryQuestTask.step] = "complete") {
		StoryQuestTask := 0
		QuestGatherField := "None"
		StoryQuestComplete := true
	}
}

nm_StoryCombat(task) {
	global QuestLadybugs, QuestRhinoBeetles, QuestSpider, QuestMantis, QuestScorpions, QuestWerewolf
	flag := task.mob
	switch flag {
		case "QuestLadybugs","QuestRhinoBeetles","QuestSpider","QuestMantis","QuestScorpions","QuestWerewolf":
			previous := IsSet(%flag%) ? %flag% : 0
			%flag% := 1
			try nm_Bugrun()
			finally %flag% := previous
	}
}
