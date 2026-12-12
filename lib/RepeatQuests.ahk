RepeatQuestRows(panel, headerY, required := 0) {
	frame := GdipSearchFrame(panel), rows := []
	try {
		if !frame.data || frame.width < 304
			return 0
		y := headerY+40
		loop 9 {
			if y >= frame.height || y < 1
				return 0
			if (NumGet(frame.scan,y*frame.stride+12,"UInt") & 0xffffff) != 0x96c3de {
				if !rows.Length || (required && required != rows.Length)
					return 0
				if (NumGet(frame.scan,(y-1)*frame.stride+12,"UInt") & 0xffffff) != 0x96c3de
					return 0
				return rows
			}
			state := StoryRowState(frame,y)
			if state = "unknown"
				return 0
			rows.Push(state)
			y += 50
		}
		return 0
	} finally frame.Close()
}

RepeatBrownObjective(text) {
	static names := Map("dandelion","Dandelion","sunflower","Sunflower","mushroom","Mushroom",
		"blueflower","Blue Flower","clover","Clover","strawberry","Strawberry","spider","Spider",
		"bamboo","Bamboo","pineapple","Pineapple","stump","Stump","cactus","Cactus",
		"pumpkin","Pumpkin","pinetree","Pine Tree","rose","Rose","mountaintop","Mountain Top",
		"pepper","Pepper","coconut","Coconut")
	words := RegExReplace(StrLower(text),"[^a-z]","")
	words := StrReplace(words,"i","l")
	if !InStr(words,"pollen")
		return ""
	if InStr(words,"from") {
		for name, field in names {
			if InStr(words,"fromthe" StrReplace(name,"i","l")) || InStr(words,"from" StrReplace(name,"i","l"))
				return field
		}
		return ""
	}
	for color in ["red","blue","white"] {
		if InStr(words,StrReplace(color,"i","l") "pollen")
			return color
	}
	return ""
}

RepeatBrownRead(panel,y) {
	global bitmaps
	crop := Gdip_CloneBitmapArea(panel,16,y,288,40)
	if !crop
		return ""
	try {
		large := Gdip_ResizeBitmap(crop,864,120,7)
		if large {
			try {
				objective := RepeatBrownObjective(nm_QuestOcrText(large,true))
				if objective
					return objective
			} finally Gdip_DisposeImage(large)
		}
		if !IsSet(bitmaps)
			return ""
		for size in [16,15,14,18,17] {
			for field in ["Dandelion","Sunflower","Mushroom","Blue Flower","Clover","Strawberry","Spider",
				"Bamboo","Pineapple","Stump","Cactus","Pumpkin","Pine Tree","Rose","Mountain Top",
				"Pepper","Coconut","red","blue","white"] {
				key := "s" size StrLower(StrReplace(field," ","")) (field ~= "^(red|blue|white)$" ? "pollen" : "")
				if bitmaps.Has(key) && Gdip_ImageSearch(crop,bitmaps[key],,,,,,30) = 1
					return field
			}
		}
		return ""
	} finally Gdip_DisposeImage(crop)
}

RepeatPetalCount(panel, top, state, total := 10) {
	if state = "complete"
		return total
	frame := GdipSearchFrame(panel)
	try {
		if !frame.data || frame.width < 304 || top < 0 || top+39 >= frame.height
			return -1
		count := -1
		; Validate the complete 288 px fill in two strips clear of the label.
		for dy in [1,38] {
			length := 0
			loop 288 {
				color := NumGet(frame.scan,(top+dy)*frame.stride+(15+A_Index)*4,"UInt") & 0xffffff
				if color = 0x6eff60 && length = A_Index-1
					length++
				else if color != 0xf46c55
					return -1
			}
			value := Round(length*total/288)
			if value >= total || Abs(length-value*288/total)>1 || (count >= 0 && count != value)
				return -1
			count := value
		}
		return count
	} finally frame.Close()
}

RepeatQuestPlan(panel, giver, title, headerY, polar, bees, configured) {
	steps := giver = "Polar" ? polar.Get(title,0) : 0
	if giver = "Polar" && !steps
		return 0
	rows := RepeatQuestRows(panel,headerY,steps ? steps.Length : 0)
	if !rows
		return 0
	job := {name:title,field:"None",slot:0,mobs:Map(),complete:true,summary:title,states:rows,petals:-1,petalGoal:0}
	colorTarget := false
	for index, state in rows {
		if steps {
			step := 0
			for item in steps {
				if item[1] = index {
					step := item
					break
				}
			}
			if !step
				return 0
			action := step[2], target := step[3]
		} else {
			action := "Collect"
			target := RepeatBrownRead(panel,headerY+40+(index-1)*50)
			if !target && state = "active"
				return 0
		}
		if giver = "Polar" && title = "Petal Tabbouleh" && index <= 2 {
			total := index = 1 ? 50 : 10
			count := RepeatPetalCount(panel,headerY+40+(index-1)*50,state,total)
			if state = "active" && !job.slot
				job.petals := count, job.petalGoal := total
			job.summary .= "|" index ". " (index=1 ? "초록" : "분홍") " 꽃잎 · " (count >= 0 ? count "/" total : "진행 중")
		} else
			job.summary .= "|" index ". " target " · " (state = "active" ? "진행 중" : "완료")
		if state != "active"
			continue
		job.complete := false
		if action = "Kill" {
			job.mobs[target] := true
			continue
		}
		color := target ~= "^(red|blue|white)$"
		if !job.slot || (colorTarget && !color) {
			job.field := color ? StoryField(target,bees,configured) : target
			job.slot := index
			colorTarget := color
		}
	}
	return job
}

RepeatBeeHeader(panel,giver,quests,deadline) {
	pattern := giver = "Bucko" ? "i)^(?:gifted\s+)?buck[o0]\s+bee(?:\s*[:;]\s*|\s+)(.+)$"
		: "i)^(?:gifted\s+)?r[i1][li1]ey\s+bee(?:\s*[:;]\s*|\s+)(.+)$"
	for row in nm_ReadQuestHeaders(panel,deadline,pattern) {
		if !RegExMatch(row.text,pattern,&m)
			continue
		title := StoryQuestKey(m[1])
		for name in quests {
			if StoryQuestKey(name) = title
				return {key:name,y:row.y}
		}
		return {key:"",y:row.y}
	}
	return 0
}

RepeatBeePlan(title,steps,states,bees,configured) {
	if !steps || !states || states.Length != steps.Length
		return 0
	job := {name:title,slot:0,field:"None",mobs:Map(),feed:"None",ant:false,boost:false,
		complete:true,summary:title}
	priority := 99
	for step in steps {
		row := step[1], action := step[2], target := step[3]
		if !states.Has(row) || states[row] = "unknown"
			return 0
		job.summary .= "|" row ". " target " · " (states[row]="complete" ? "완료" : "진행 중")
		if states[row]="complete"
			continue
		job.complete := false
		switch action {
			case "Kill": job.mobs[target] := true
			case "Get":
				if target = "Ant"
					job.ant := true
				else if target = "BlueBoost" || target = "RedBoost"
					job.boost := true
			case "Feed": job.feed := target
			case "Collect":
				; Field-restricted petals also count toward the general color total.
				color := target ~= "i)^(red|blue|white|any)$"
				rank := (title = "Petals" && row = 1) || target = "Any" ? 2 : color ? 1 : 0
				field := color ? StoryField(StrLower(target),bees,configured) : target
				if rank < priority && StoryFieldUnlocked(field,bees)
					job.field := field, job.slot := row, priority := rank
		}
	}
	return job
}

RepeatObjectiveCounter(img,top) {
	; Read only the active objective; multiple completed rows may share its field.
	crop := Gdip_CloneBitmapArea(img,16,top,288,40)
	if !crop
		return ""
	large := 0
	try {
		large := Gdip_ResizeBitmap(crop,864,120,7)
		if !large
			return ""
		words := nm_QuestOcrText(large,true)
		if !RegExMatch(words,"(?:^|\s)(\d+(?:[,.]\d{3})*)\s*/\s*(\d+(?:[,.]\d{3})*)\s*$",&m)
			return ""
		value := Integer(RegExReplace(m[1],"[,.]","")), total := Integer(RegExReplace(m[2],"[,.]",""))
		if total <= 0 || value >= total
			return ""
		; Reject OCR that disagrees with the colored bar at either edge.
		x := Round(288*value/total)
		for dy in [1,38] {
			if x >= 2 && (Gdip_GetPixel(crop,x-2,dy)&0xffffff) != 0x6eff60
				return ""
			if x < 287 && (Gdip_GetPixel(crop,x+1,dy)&0xffffff) != 0xf46c55
				return ""
		}
		return value "/" total
	} catch {
		return ""
	} finally {
		if large
			Gdip_DisposeImage(large)
		Gdip_DisposeImage(crop)
	}
}

RepeatQuestFind(giver, polar, bees, configured) {
	hwnd := GetRobloxHWND()
	if !hwnd || !WinActive("ahk_id " hwnd) || !GetRobloxClientPos(hwnd)
		return "Unreadable"
	limit := A_TickCount+18000
	previous := [], still := 0, found := false, readable := false
	try {
		Loop 72 {
			if !WinActive("ahk_id " hwnd) || A_TickCount >= limit || !GetRobloxClientPos(hwnd)
				return "Unreadable"
			img := Gdip_BitmapFromScreen(windowX "|" windowY+150 "|310|" windowHeight-180)
			if !img
				return "Unreadable"
			try {
				bee := giver = "Bucko" || giver = "Riley"
				heading := bee ? RepeatBeeHeader(img,giver,polar,limit)
					: giver = "Polar" ? nm_PolarQuestTitle(img,polar,limit) : nm_BrownQuestTitle(img,limit)
				if !heading
					heading := RepeatQuestTemplate(img,giver,polar)
				if heading {
					found := true
					title := giver = "Brown" ? heading.title : heading.key
					if !title
						return "Unreadable"
					job := bee ? RepeatBeePlan(title,polar[title],RepeatQuestRows(img,heading.y,polar[title].Length),bees,configured)
						: RepeatQuestPlan(img,giver,title,heading.y,polar,bees,configured)
					if job {
						if bee && job.slot && job.name = "Petals"
							job.counter := RepeatObjectiveCounter(img,heading.y+40+(job.slot-1)*50)
						return job
					}
				}
				frame := GdipSearchFrame(img)
				try {
					if !frame.data
						return "Unreadable"
					outline := StoryPanelText(frame)
				} finally frame.Close()
				if A_Index > 1 {
					shift := StoryPanelShift(previous,outline)
					readable := readable || shift >= 0
					still := shift = 0 ? still+1 : 0
					if still >= 2
						return !found && readable ? "Missing" : "Unreadable"
				}
				previous := outline
			} finally Gdip_DisposeImage(img)
			MouseMove windowX+110, windowY+215
			if A_Index = 1 {
				SendInput "{WheelUp 80}"
				Sleep 350
			} else {
				SendInput "{WheelDown}"
				Sleep 180
			}
		}
		return "Unreadable"
	} finally {
		if WinActive("ahk_id " hwnd)
			MouseMove windowX+350,windowY+100
	}
}

RepeatQuestTemplate(img,giver,polar) {
	frame := GdipSearchFrame(img)
	try {
		if !frame.data
			return 0
		assets := (giver = "Riley" || giver = "Bucko") ? [StrLower(giver) ".png",StrLower(giver) "2.png"]
			: giver = "Polar" ? ["polar_bear.png","polar_bear2.png","polar_bear3.png","polar_bear_current.png"]
			: ["brown_bear1.png","brown_bear2.png","brown_bear3.png","brown_bear4.png","brown_bear5.png"]
		for asset in assets {
			if !FileExist(A_WorkingDir "\nm_image_assets\" asset)
				continue
			hit := nm_FindAssetInFrame(frame,asset,asset="polar_bear_current.png" ? 25 : 50)
			if hit[1]
				continue
			y := hit[3]
			while y > 0 && (NumGet(frame.scan,(y-1)*frame.stride+12,"UInt") & 0xffffff) = 0xe5f0f7
				y--
			if y < 1 || y+30 >= frame.height || (NumGet(frame.scan,(y+29)*frame.stride+12,"UInt") & 0xffffff) != 0xe5f0f7
				continue
			if giver = "Brown"
				return {title:"Brown Bear",y:y}
			for name in polar {
				assetName := name ".png"
				if !FileExist(A_WorkingDir "\nm_image_assets\" assetName)
					continue
				titleHit := nm_FindAssetInFrame(frame,assetName,10)
				if !titleHit[1] && titleHit[3] >= y && titleHit[3] < y+30
					return {key:name,y:y}
			}
			return {key:"",y:y}
		}
		return 0
	} finally frame.Close()
}

nm_RepeatQuestProgress(giver) {
	global
	local result, mob, key, progress
	if !%giver%QuestCheck
		return "Disabled"
	nm_setShiftLock(0)
	if !nm_OpenMenu("questlog")
		return "Unreadable"
	result := RepeatQuestFind(giver,PolarBear,HiveBees,FieldName1)
	if !IsObject(result) {
		if result = "Unreadable"
			return result
		%giver%QuestComplete := 0
		QuestGatherField := "None", QuestGatherFieldSlot := 0
		if giver = "Polar"
			QuestLadybugs := QuestRhinoBeetles := QuestSpider := QuestMantis := QuestScorpions := QuestWerewolf := 0
		return "Missing"
	}
	if giver = "Polar" {
		PolarPetals := result.petals, PolarPetalGoal := result.petalGoal
		for mob in ["Ladybugs","RhinoBeetles","Spider","Mantis","Scorpions","Werewolf"]
			Quest%mob% := result.mobs.Has(mob)
	}
	%giver%Quest := result.name
	%giver%QuestComplete := result.complete
	QuestGatherField := result.field, QuestGatherFieldSlot := result.slot
	key := giver "QuestProgress", progress := result.summary
	if !IsSet(%key%) || %key% != progress {
		%key% := progress
		MacroIniWrite progress, "settings\nm_config.ini", "Quests", key
		MainGui[key].Text := StrReplace(progress,"|",Chr(10))
	}
	return result.complete ? "Complete" : "Active"
}

nm_RunRepeatQuest(giver) {
	global
	local status, mob, ready, schedule, prior
	static nextVisit := Map()
	if !%giver%QuestCheck
		return
	RotateQuest := giver, QuestGatherField := "None"
	status := nm_RepeatQuestProgress(giver)
	if status = "Unreadable" {
		nm_setStatus("Warning", giver " Bear - 퀘스트를 확인하지 못했습니다")
		return
	}
	if giver = "Polar" && status = "Active" {
		schedule := BugrunSchedule(), ready := false
		for mob in ["Ladybugs","RhinoBeetles","Spider","Mantis","Scorpions","Werewolf"] {
			if Quest%mob% && nowUnix() >= schedule[mob] && nm_StoryCombatReady("Quest" mob) {
				ready := true
				break
			}
		}
		if ready {
			nm_Bugrun()
			if nm_NightInterrupt()
				return
			status := nm_RepeatQuestProgress(giver)
		}
	}
	if status = "Active" {
		if QuestGatherField != "None"
			nm_setStatus("Quest", %giver%Quest " · " QuestGatherField " · 목표 " QuestGatherFieldSlot)
		return
	}
	if (status != "Missing" && status != "Complete") || nowUnix() < nextVisit.Get(giver,0)
		return
	if giver = "Brown" && nowUnix()-LastBrownQuest < 3600
		return
	nextVisit[giver] := nowUnix()+120
	nm_updateAction("Quest")
	nm_gotoQuestgiver(giver)
	prior := status
	status := nm_RepeatQuestProgress(giver)
	if status != "Active"
		return
	if giver = "Brown" {
		LastBrownQuest := nowUnix()
		MacroIniWrite LastBrownQuest, "settings\nm_config.ini", "Quests", "LastBrownQuest"
	}
	nm_setStatus("Starting", giver " Bear · " %giver%Quest)
	if prior = "Complete" {
		TotalQuestsComplete++, SessionQuestsComplete++
		PostSubmacroMessage("StatMonitor",0x5555,5,1)
		MacroIniUpdate("settings\nm_config.ini","Status",Map("TotalQuestsComplete",TotalQuestsComplete,"SessionQuestsComplete",SessionQuestsComplete))
	}
}

nm_BeeProgress(giver) {
	global
	global BuckoQuest, RileyQuest, BuckoQuestComplete, RileyQuestComplete, BuckoQuestProgress, RileyQuestProgress
	local job, progressKey
	if !%giver%QuestCheck
		return "Disabled"
	nm_setShiftLock(0)
	if !nm_OpenMenu("questlog")
		return "Unreadable"
	job := RepeatQuestFind(giver,%giver%Bee,HiveBees,FieldName1)
	if !IsObject(job) && job != "Missing"
		return "Unreadable"
	QuestGatherField := "None", QuestGatherFieldSlot := 0
	QuestAnt := 0, QuestFeed := "None"
	if giver = "Riley" {
		RileyLadybugs := RileyScorpions := RileyAll := QuestRedBoost := 0
	} else {
		BuckoRhinoBeetles := BuckoMantis := QuestBlueBoost := 0
	}
	if !IsObject(job) {
		%giver%QuestComplete := 2
		return "Missing"
	}
	%giver%Quest := job.name
	BeePetalCounter := job.HasOwnProp("counter") ? job.counter : ""
	if giver = "Riley" {
		RileyLadybugs := job.mobs.Has("Ladybugs")
		RileyScorpions := job.mobs.Has("Scorpions")
		RileyAll := job.mobs.Has("All")
		QuestRedBoost := job.boost
	} else {
		BuckoRhinoBeetles := job.mobs.Has("RhinoBeetles")
		BuckoMantis := job.mobs.Has("Mantis")
		QuestBlueBoost := job.boost
	}
	QuestAnt := job.ant, QuestFeed := job.feed
	QuestGatherField := job.field, QuestGatherFieldSlot := job.slot
	%giver%QuestComplete := job.complete ? 1 : (job.slot ? 0 : 2)
	progressKey := giver "QuestProgress"
	if !IsSet(%progressKey%) || %progressKey% != job.summary {
		%progressKey% := job.summary
		MacroIniWrite job.summary, "settings\nm_config.ini", "Quests", progressKey
		MainGui[progressKey].Text := StrReplace(job.summary,"|",Chr(10))
	}
	return job.complete ? "Complete" : "Active"
}

nm_RunBeeQuest(giver) {
	global
	local status, visited, due, kind, before
	static retry := Map()
	if !%giver%QuestCheck
		return
	RotateQuest := giver, QuestGatherField := "None"
	status := nm_BeeProgress(giver)
	if status = "Unreadable" {
		%giver%QuestComplete := 2
		nm_setStatus("Warning", giver " Bee - 퀘스트 미확인")
		return
	}
	if status = "Active" {
		visited := false
		if QuestFeed != "None" {
			nm_updateAction("Quest")
			nm_feed(QuestFeed)
			visited := true
		}
		if QuestAnt && nowUnix()-LastAntPass >= 7200 {
			nm_Collect()
			visited := true
		}
		if (giver="Bucko" ? QuestBlueBoost : QuestRedBoost) {
			nm_ToAnyBooster()
			visited := true
		}
		due := BugrunSchedule()
		for kind in (giver = "Bucko" ? ["RhinoBeetles","Mantis"] : ["Ladybugs","Scorpions","Spider","RhinoBeetles","Mantis","Werewolf"]) {
			if (giver = "Riley" ? (RileyAll || (kind = "Ladybugs" && RileyLadybugs) || (kind = "Scorpions" && RileyScorpions))
				: (kind = "Mantis" ? BuckoMantis : BuckoRhinoBeetles))
				&& nowUnix() >= due[kind] && nm_StoryCombatReady("Quest" kind) {
				nm_Bugrun()
				visited := true
				break
			}
		}
		if nm_NightInterrupt()
			return
		if visited
			status := nm_BeeProgress(giver)
	}
	if status = "Active" && QuestGatherField != "None"
		nm_setStatus("Quest", giver " Bee · " %giver%Quest " · " QuestGatherField)
	if (status != "Complete" && status != "Missing") || nowUnix() < retry.Get(giver,0)
		return
	retry[giver] := nowUnix()+120
	before := status
	nm_updateAction("Quest")
	if !nm_gotoQuestgiver(giver)
		return
	if nm_BeeProgress(giver) != "Active"
		return
	nm_setStatus("Starting",giver " Bee · " %giver%Quest)
	if before = "Complete" {
		TotalQuestsComplete++, SessionQuestsComplete++
		PostSubmacroMessage("StatMonitor",0x5555,5,1)
		MacroIniUpdate("settings\nm_config.ini","Status",Map("TotalQuestsComplete",TotalQuestsComplete,"SessionQuestsComplete",SessionQuestsComplete))
	}
}
