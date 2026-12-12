#Include "StoryRoutes.ahk"

StoryCatalog() {
	static catalog := 0
	if catalog
		return catalog
	items := JSON.parse(FileRead(A_ScriptDir "\..\lib\data\story-quests.json", "UTF-8"))
	catalog := Map()
	for quest in items {
		key := StoryQuestKey(quest[2])
		if catalog.Has(key)
			catalog[key] := 0
		else
			catalog[key] := quest
	}
	return catalog
}

StoryQuestKey(title) {
	title := RegExReplace(title, "\bAII\b", "All")
	name := nm_NormalizeQuestName(RegExReplace(title,
		"i)^\s*(?:(?:black|mother|panda|science|dapper|spirit)\s+bear|onett)\s*[:–—]\s*"))
	; The catalog suppresses collisions. Only fold glyphs confused by OCR.
	return RegExReplace(StrReplace(name,"0","o"),"[1il]","l")
}

StoryRowState(frame, y) {
	if y < 0 || y+39 >= frame.height || frame.width < 304
		|| (NumGet(frame.scan,y*frame.stride+12,"UInt") & 0xffffff) != 0x96c3de
		|| (NumGet(frame.scan,(y+39)*frame.stride+12,"UInt") & 0xffffff) != 0x96c3de
		return "unknown"
	; The completion tint pulses. Require the same fill at both ends of
	; the bar, away from text, and exclude the active bright green.
	fill := 0
	for dy in [2,37] {
		for x in [17,18,301,302] {
			color := NumGet(frame.scan,(y+dy)*frame.stride+x*4,"UInt") & 0xffffff
			if color = 0xf46c55 || color = 0x6eff60
				return "active"
			r := color>>16, g := (color>>8)&255, b := color&255
			if r < 100 || r > 160 || g < 200 || b < 90 || b > 150 || (fill && color != fill)
				return "unknown"
			fill := color
		}
	}
	return "complete"
}

StoryPanelText(frame) {
	; Compare text outlines, which stay put as completed rows change shade.
	rows := []
	y := 30
	while y < frame.height-100 {
		hash := 0
		loop 70 {
			c := NumGet(frame.scan,y*frame.stride+(20+A_Index*4)*4,"UInt")
			if (c & 0xffffff) = 0x1b2a35
				hash := ((hash*16777619)^A_Index)&0xffffffff
		}
		rows.Push(hash)
		y += 10
	}
	return rows
}

StoryPanelShift(previous, current) {
	if previous.Length != current.Length
		return -1
	for offset in [10,0] {
		same := 0, compared := 0
		loop Max(0,current.Length-offset) {
			if !previous[A_Index+offset] && !current[A_Index]
				continue
			compared++
			if previous[A_Index+offset] = current[A_Index]
				same++
		}
		if compared >= 6 && same >= compared*0.85
			return offset*10
	}
	return -1
}

StoryReadPanel(bitmap, catalog, deadline := 0, scan := 0) {
	headers := nm_ReadQuestHeaders(bitmap,deadline)
	pages := Map()
	frame := GdipSearchFrame(bitmap)
	try {
		if !frame.data || frame.width < 304
			return pages
		if scan {
			rows := StoryPanelText(frame)
			shift := StoryPanelShift(scan.rows,rows)
			scan.rows := rows
			scan.still := shift = 0 ? scan.still+1 : 0
			if shift >= 0 && scan.last {
				y := scan.last.y-shift
				if y < 1 && y+40+scan.last.length*50 > 0
					headers.InsertAt(1,{y:y,text:scan.last.text})
			}
			scan.last := 0
		}
		for index, header in headers {
			key := StoryQuestKey(header.text)
			quest := catalog.Get(key,0)
			if !quest
				continue
			if scan && index = headers.Length
				scan.last := {y:header.y,text:header.text,length:quest[3].Length}
			border := headers.Has(index+1) ? headers[index+1].y : frame.height
			states := [], complete := true
			for step, objective in quest[3] {
				y := header.y+40+(step-1)*50
				state := y+39 < border ? StoryRowState(frame,y) : "unknown"
				states.Push(state)
				complete := complete && state = "complete"
			}
			after := header.y+40+states.Length*50
			; A full strip of panel background ends each objective list.
			ended := after > 0 && after < frame.height
				&& (NumGet(frame.scan,(after-1)*frame.stride+12,"UInt") & 0xffffff) = 0x96c3de
				&& (NumGet(frame.scan,after*frame.stride+12,"UInt") & 0xffffff) != 0x96c3de
				&& (!headers.Has(index+1) || Abs(after+10-border) <= 2)
			pages[key] := {quest:quest, states:states, ended:ended, complete:complete && ended, header:header.y}
		}
		return pages
	} finally frame.Close()
}

StoryMergePages(pages, batch, scroll) {
	for key, page in batch {
		if !pages.Has(key) {
			page.scroll := Map(), page.start := scroll
			pages[key] := page
		}
		item := pages[key]
		for row, state in page.states {
			if state != "unknown" {
				item.states[row] := state
				if !item.scroll.Has(row)
					item.scroll[row] := scroll
			}
		}
		item.ended := item.ended || page.ended
		item.complete := item.ended
		for state in item.states {
			if state != "complete" {
				item.complete := false
				break
			}
		}
	}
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
	static required := Map("Clover",0,"Bamboo",5,"Spider",5,"Strawberry",5,
		"Pineapple",10,"Stump",10,"Cactus",15,"Pumpkin",15,"Rose",15,"Pine Tree",15,
		"Mountain Top",25,"Coconut",35,"Pepper",35)
	return required.Has(field) ? bees >= required[field]
		: field = "Sunflower" || field = "Dandelion" || field = "Mushroom" || field = "Blue Flower"
}

StoryObjectiveAction(objective, bees, configured) {
	static fields := Map("sunflower field","Sunflower","dandelion field","Dandelion","mushroom field","Mushroom",
		"blue flower field","Blue Flower","clover field","Clover","bamboo field","Bamboo","spider field","Spider",
		"strawberry field","Strawberry","pineapple patch","Pineapple","stump field","Stump","cactus field","Cactus",
		"pumpkin patch","Pumpkin","rose field","Rose","pine tree forest","Pine Tree","mountain top field","Mountain Top",
		"coconut field","Coconut","pepper patch","Pepper")
	static bosses := Map("king beetle","KingBeetleCheck", "tunnel bear","TunnelBearCheck",
		"stump snail","StumpSnailCheck", "coconut crab","CocoCrabCheck")
	switch objective[1] {
		case "field": return {field:objective[2], combat:""}
		case "color": return {field:StoryField(objective[2],bees,configured), combat:""}
		case "mob": return {field:"", combat:objective[2]}
	}
	description := StrLower(objective[3])
	; Goo from bees can advance while gathering. Never spend gumdrops here.
	if RegExMatch(description,"^collect goo(?: from (red|white|blue) flowers)?$",&match)
		return {field:StoryField(match[1],bees,configured), combat:"", passive:true}
	if RegExMatch(description,"^collect goo from (?:the )?(.+)$",&match)
		return {field:fields.Get(match[1],""), combat:"", passive:true}
	if RegExMatch(description, "^collect (?:[0-9.,]+ )?(?:(?:red|white|blue) )?pollen from (?:the )?(.+)$", &match) {
		if match[1] = "ant field"
			return {field:"", combat:"QuestAnt"}
		return {field:fields.Get(match[1],""), combat:""}
	}
	if RegExMatch(description, "^collect (?:[0-9,]+ )?(red boost|blue boost|haste|focus|inspire|token link|mark|ability|bomb|red ability|blue ability|melody|rage|boost|baby love) tokens?$", &match) {
		field := match[1] = "red boost" || match[1] = "red ability" ? StoryField("red",bees,configured)
			: (match[1] = "blue boost" || match[1] = "blue ability" ? StoryField("blue",bees,configured)
			: StoryField("pollen",bees,configured))
		return {field:field, combat:"", ability:true}
	}
	if RegExMatch(description, "^defeat (?:[0-9,]+ )?(?:giant |army |fire |flying )?ants?$")
		|| RegExMatch(description, "^get a score of \d+ in the ant challenge$")
		return {field:"", combat:"QuestAnt"}
	if RegExMatch(description, "^defeat (?:[0-9,]+ )?(.+)$", &match)
		return {field:"", combat:bosses.Get(RTrim(match[1], "s"),"")}
	return {field:"", combat:""}
}

StoryPlan(pages, bees, configured, routes?, canCombat?, canVisit?, canPassive?) {
	if !IsSet(routes)
		routes := Map("black-bear",true)
	job := 0, combat := 0, blocked := 0, turnIn := 0
	for key, page in pages {
		info := page.quest
		if page.complete && routes.Has(info[1]) && (!IsSet(canVisit) || canVisit(info[1])) && !turnIn
			turnIn := key
		else if page.complete && !routes.Has(info[1]) && !blocked
			blocked := {name:info[2], description:"turn in at " info[1]}
		for row, objective in info[3] {
			if page.states[row] != "active"
				continue
			action := StoryObjectiveAction(objective,bees,configured)
			passive := action.HasOwnProp("passive") || action.HasOwnProp("ability")
			task := {key:key, name:info[2], step:row, description:objective[3],
				field:action.field, mob:action.combat, passive:passive,
				priority:(info[1] = "black-bear" ? 0 : 2) + (objective[1] = "color" ? 1 : 0) + (passive ? 4 : 0)}
			if passive && IsSet(canPassive) && !canPassive(key ":" row)
				continue
			if task.field && StoryFieldUnlocked(task.field,bees) {
				if !job || task.priority < job.priority
					job := task
			} else if task.mob {
				if (!IsSet(canCombat) || canCombat(task.mob)) && (!combat || task.priority < combat.priority)
					combat := task
			} else if !blocked {
				blocked := task
			}
		}
	}
	return {job:job, combat:combat, blocked:blocked, turnIn:turnIn}
}

nm_StoryCapture(deadline := 0, scan := 0) {
	hwnd := GetRobloxHWND()
	if !hwnd || !WinActive("ahk_id " hwnd) || !GetRobloxClientPos(hwnd) || windowWidth < 310 || windowHeight < 425
		return Map()
	height := windowHeight-180
	bitmap := Gdip_BitmapFromScreen(windowX "|" windowY+150 "|310|" height)
	if !bitmap
		return Map()
	try return StoryReadPanel(bitmap,StoryCatalog(),deadline,scan)
	finally Gdip_DisposeImage(bitmap)
}

nm_StoryQuestVisit() {
	global StoryQuestCheck, StoryQuestTask, StoryQuestComplete, QuestGatherField, RotateQuest, HiveBees, FieldName1
	static nextScan := 0, nextVisit := Map(), nextCombat := 0, pending := Map(), failures := Map(), passiveRetry := Map()
	if !StoryQuestCheck
		return false
	if !StoryQuestComplete && nowUnix() < nextScan {
		if StoryQuestTask {
			QuestGatherField := StoryQuestTask.field, RotateQuest := "Story"
			return true
		}
		return false
	}
	nextScan := nowUnix()+45
	if StoryQuestTask && StoryQuestTask.passive && !StoryQuestComplete
		passiveRetry[StoryQuestTask.key ":" StoryQuestTask.step] := nowUnix()+600
	StoryQuestTask := 0, StoryQuestComplete := false
	if IsSet(RotateQuest) && RotateQuest = "Story"
		QuestGatherField := "None"
	if !nm_OpenMenu("questlog") || !GetRobloxClientPos()
		return false
	hwnd := GetRobloxHWND()
	if !nm_StoryScroll(hwnd,0)
		return false
	MouseMove windowX+110, windowY+215
	pages := Map(), deadline := A_TickCount+16000
	scan := {rows:[],last:0,still:0}
	Loop 60 {
		if A_TickCount >= deadline || !WinActive("ahk_id " hwnd)
			break
		StoryMergePages(pages,nm_StoryCapture(deadline,scan),A_Index-1)
		if scan.still >= 2
			break
		if A_Index < 60 {
			SendInput "{WheelDown}"
			Sleep 180
		}
	}
	if !WinActive("ahk_id " hwnd)
		return false
	MouseMove windowX+350, windowY+100
	routes := nm_StoryAvailableRoutes()
	plan := StoryPlan(pages,HiveBees,FieldName1,routes,nm_StoryCombatReady,
		(id) => nowUnix() >= nextVisit.Get(id,0), (id) => nowUnix() >= passiveRetry.Get(id,0))
	active := Map()
	for key, page in pages {
		giver := page.quest[1]
		active[giver] := key
		if pending.Has(giver) && key != pending[giver] {
			nm_setStatus("Quest", StoryRouteGivers()[giver] " · 새 퀘스트 확인 · " page.quest[2])
			pending.Delete(giver), failures[giver] := 0
		}
	}
	giver := plan.turnIn ? pages[plan.turnIn].quest[1] : ""
	if !giver && scan.still >= 2 {
		for id in routes {
			if !active.Has(id) && nowUnix() >= nextVisit.Get(id,0) {
				giver := id
				break
			}
		}
	}
	if giver {
		failures[giver] := failures.Get(giver,0)+1
		nextVisit[giver] := nowUnix()+Min(900,120*failures[giver])
		nm_setStatus("Traveling", StoryRouteGivers()[giver] " · 정규 퀘스트")
		if nm_StoryFollowRoute(giver, routes[giver])
			pending[giver] := active.Get(giver,"")
		nextScan := nowUnix()
		return false
	}
	if plan.combat && (!plan.job || plan.combat.priority <= plan.job.priority) && nowUnix() >= nextCombat {
		nextCombat := nowUnix()+75
		nm_setStatus("Quest", plan.combat.name " · " plan.combat.description)
		nm_StoryCombat(plan.combat)
		nextScan := nowUnix()
		return false
	}
	if plan.job {
		StoryQuestTask := plan.job
		StoryQuestTask.scroll := pages[plan.job.key].scroll.Get(plan.job.step,0)
		StoryQuestTask.start := pages[plan.job.key].start
		nm_setStatus("Quest", plan.job.name " · " plan.job.field " · 목표 " plan.job.step)
		QuestGatherField := plan.job.field, RotateQuest := "Story"
		return true
	}
	if plan.blocked
		nm_setStatus("Quest", plan.blocked.name " — manual objective: " plan.blocked.description)
	return false
}

nm_StoryScroll(hwnd, clicks) {
	if !hwnd || !WinActive("ahk_id " hwnd) || !GetRobloxClientPos(hwnd)
		return false
	MouseMove windowX+110, windowY+215
	SendInput "{WheelUp 30}"
	Sleep 350
	Loop clicks {
		if !WinActive("ahk_id " hwnd)
			return false
		SendInput "{WheelDown}"
		Sleep 170
	}
	MouseMove windowX+350, windowY+100
	return true
}

nm_StoryAvailableRoutes() {
	global HiveSlot, MoveSpeedNum, HiveBees
	static gates := Map("panda-bear",5, "science-bear",10, "dapper-bear",10, "spirit-bear",35, "onett",30)
	available := Map("black-bear", true)
	if !GetRobloxClientPos()
		return available
	path := "settings\story_routes.ini"
	for id in StoryRouteGivers() {
		if id = "black-bear" || HiveBees < gates.Get(id,0) || IniRead(path,id,"Version","") != "1"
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
	global HiveConfirmed, SC_E, bitmaps, paths, currentWalk
	nm_Reset()
	HiveConfirmed := false
	app := GetRobloxHWND()
	if !app || !WinActive("ahk_id " app)
		return false
	nm_setShiftLock(0)
	if IsObject(route) {
		if !nm_createWalk(StoryRouteScript(route))
			return false
		seconds := route.duration/1000+12
	} else {
		if !nm_createPath(paths["gtq"]["black"])
			return false
		seconds := 120
	}
	try {
		finished := KeyWait("F14", "D T5 L") && KeyWait("F14", "L T" seconds)
			&& currentWalk.pid && ProcessExist(currentWalk.pid)
	} finally {
		nm_endWalk()
		Send "{w up}{a up}{s up}{d up}{Space up}"
	}
	if !finished || !WinActive("ahk_id " app) || !GetRobloxClientPos(app)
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
		nm_setStatus("Quest", giver " - 대화 안내를 확인하지 못했습니다. 이동 경로를 확인하세요.")
		return false
	}

	SendInput "{" SC_E " down}"
	try Sleep 85
	finally SendInput "{" SC_E " up}"
	Sleep 850
	interacted := false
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
		interacted := true
		Sleep 180
	}
	return interacted
}

nm_StoryQuestProg() {
	global StoryQuestTask, QuestGatherField, StoryQuestComplete
	if !StoryQuestTask
		return
	walking := GetKeyState("F14")
	if !walking && !nm_OpenMenu("questlog")
		return
	page := nm_StoryCapture(A_TickCount+1200).Get(StoryQuestTask.key,0)
	if !walking && (!page || page.states[StoryQuestTask.step] = "unknown") {
		hwnd := GetRobloxHWND()
		if !nm_StoryScroll(hwnd,StoryQuestTask.start)
			return
		scan := {rows:[],last:0,still:0}
		page := nm_StoryCapture(A_TickCount+1200,scan).Get(StoryQuestTask.key,0)
		; For a long list, follow the original header through verified overlapping views.
		Loop Max(0,StoryQuestTask.scroll-StoryQuestTask.start) {
			if !page || !WinActive("ahk_id " hwnd)
				break
			MouseMove windowX+110, windowY+215
			SendInput "{WheelDown}"
			Sleep 180
			page := nm_StoryCapture(A_TickCount+1200,scan).Get(StoryQuestTask.key,0)
		}
		if WinActive("ahk_id " hwnd)
			MouseMove windowX+350, windowY+100
	}
	if page && (page.complete || page.states[StoryQuestTask.step] = "complete") {
		StoryQuestTask := 0
		QuestGatherField := "None"
		StoryQuestComplete := true
	}
}

nm_StoryCombatReady(flag) {
	global HiveBees, MonsterRespawnTime, AntPassCheck, LastAntPass
	global LastBugrunLadybugs, LastBugrunRhinoBeetles, LastBugrunSpider, LastBugrunMantis, LastBugrunScorpions, LastBugrunWerewolf
	global LastKingBeetle, LastTunnelBear, LastStumpSnail, LastCocoCrab
	if flag = "QuestAnt"
		return HiveBees >= 20 && AntPassCheck && nowUnix()-LastAntPass >= 7200
	switch flag {
		case "QuestLadybugs": last := LastBugrunLadybugs, cooldown := 330, bees := 0
		case "QuestRhinoBeetles": last := LastBugrunRhinoBeetles, cooldown := 330, bees := 0
		case "QuestSpider": last := LastBugrunSpider, cooldown := 1830, bees := 5
		case "QuestMantis": last := LastBugrunMantis, cooldown := 1230, bees := 10
		case "QuestScorpions": last := LastBugrunScorpions, cooldown := 1230, bees := 15
		case "QuestWerewolf": last := LastBugrunWerewolf, cooldown := 3630, bees := 15
		case "KingBeetleCheck": last := LastKingBeetle, cooldown := 86400, bees := 5
		case "TunnelBearCheck": last := LastTunnelBear, cooldown := 172800, bees := 10
		case "StumpSnailCheck": last := LastStumpSnail, cooldown := 345600, bees := 10
		case "CocoCrabCheck": last := LastCocoCrab, cooldown := 129600, bees := 35
		default: return false
	}
	return HiveBees >= bees && nowUnix()-last > Floor(cooldown*(1-MonsterRespawnTime*0.01))
}

nm_StoryCombat(task) {
	global QuestLadybugs, QuestRhinoBeetles, QuestSpider, QuestMantis, QuestScorpions, QuestWerewolf, QuestAnt
	global KingBeetleCheck, TunnelBearCheck, StumpSnailCheck, CocoCrabCheck
	flag := task.mob
	if !nm_StoryCombatReady(flag)
		return
	previous := IsSet(%flag%) ? %flag% : 0
	%flag% := 1
	try {
		if flag = "QuestAnt"
			nm_Ant()
		else
			nm_Bugrun()
	} finally %flag% := previous
}
