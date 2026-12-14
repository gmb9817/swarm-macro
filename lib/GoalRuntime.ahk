#Include "GatherGoals.ahk"
#Include "GoalInventory.ahk"

GoalRestoreViewport() {
	global GoalMaximizedWindow
	if !IsSet(GoalMaximizedWindow) || !GoalMaximizedWindow
		return
	hwnd:=GoalMaximizedWindow
	if WinExist("ahk_id " hwnd) && WinGetMinMax("ahk_id " hwnd)=1 {
		WinRestore("ahk_id " hwnd)
		Sleep 600
		GetRobloxClientPos(hwnd)
	}
	GoalMaximizedWindow:=0
}

GoalReadHoney(&empty) {
	global windowWidth,GoalMaximizedWindow
	empty:=false
	hwnd:=GetRobloxHWND()
	if !hwnd || !WinActive("ahk_id " hwnd) || !GetRobloxClientPos(hwnd)
		return -1
	; Roblox's top-left controls obscure the leading digits in narrow windows.
	; Only change the viewport between trips, before a tracking worker starts.
	restore:=windowWidth<1040 && WinGetMinMax("ahk_id " hwnd)=0
	try {
		if restore {
			GoalMaximizedWindow:=hwnd
			WinMaximize("ahk_id " hwnd)
			Sleep 800
		}
		if !GetRobloxClientPos(hwnd) || windowWidth<1040
			return -1
		return GoalReadVisibleHoney(&empty,restore)
	} finally {
		if restore
			GoalRestoreViewport()
	}
}

GoalReadVisibleHoney(&empty,narrow) {
	empty:=false, prior:=-1
	hwnd:=GetRobloxHWND()
	if !hwnd || !WinActive("ahk_id " hwnd)
		return -1
	offset:=GetYOffset(hwnd)
	loop 4 {
		hud:=ReadActivityHud(hwnd,offset,true)
		if hud && hud.honey>=0 && hud.pollen>=0 {
			if prior>=0 && Abs(hud.honey-prior)<=Max(10,prior*.0005) {
				empty:=hud.pollen=0
				amount:=Min(hud.honey,prior)
				if narrow && DesktopDirectory()!="" {
					line:=nowUnix() "," DllCall("GetCurrentProcessId","UInt") "," amount "," hud.pollen "," hud.capacity
					try FileAppend(line Chr(10),DesktopDirectory() "\hud.csv","UTF-8-RAW")
				}
				return amount
			}
			prior:=hud.honey
		}
		Sleep 180
	}
	return -1
}

GoalRunSummary(plan) {
	lines:=[]
	for name,amount in plan.sources
		lines.Push(name " +" amount)
	for name,amount in plan.craft
		lines.Push("제작 " name " ×" amount)
	for name,amount in plan.manual
		lines.Push("별도 준비 " name " ×" amount)
	for name in plan.unknown
		lines.Push(name " 미확인")
	text:=""
	for line in lines
		text.=(text="" ? "" : " · ") line
	return text
}

; One handoff from a verified return to an immediately following trip.
; Never infer a new balance from an old route or an incomplete inventory.
GoalCarryOver(name,hwnd,count?,tick:=A_TickCount) {
	static last:=0
	previous:=last,last:=0
	if IsSet(count) {
		if count>=0 && hwnd && GoalFields().Has(name)
			last:={name:name,hwnd:hwnd,count:count,tick:tick}
		return -1
	}
	if previous && previous.hwnd=hwnd && previous.name=name && tick>=previous.tick && tick-previous.tick<=3000
		return previous.count
	return -1
}

GoalMeasure(name,amount) {
	global HiveBees,GoalStatus
	data:=GoalCatalog()
	need:=GoalRequirements(name,amount,data)
	if !need.Count {
		nm_setStatus("Warning","목표 설정을 확인하세요")
		stop()
		return 0
	}
	recent:=GoalCarryOver(name,GetRobloxHWND())
	if recent>=0
		stock:=Map(name,recent)
	else {
		if name!="Honey"
			nm_setStatus("Gather","목표 재료 확인 중")
		stock:=GoalScanInventory(GoalScanList(need,data))
	}
	empty:=true
	honey:=need.Has("Honey") ? GoalReadHoney(&empty) : -1
	if honey>=0
		stock["Honey"]:=honey
	plan:=GoalPlan(need,stock,data,HiveBees)
	plan.stock:=stock,plan.empty:=empty
	GoalStatus:=Map("goal",name,"item",plan.target,"field",plan.field,"amount",plan.amount,"owned",plan.owned,
		"detail",GoalRunSummary(plan),"complete",plan.complete)
	if !plan.target {
		msg:=plan.complete ? "목표 달성" : "직접 채집 가능한 목표 없음"
		nm_setStatus("Goal",name " · " msg " " GoalStatus["detail"])
		stop()
		return 0
	}
	return plan
}

GoalStartRound() {
	global GatherGoal,GoalAmount,OptimizeGather,GoalStatus,GoalTrials,GoalRoundCount,GoalFailures
	global FieldName1,FieldName2,FieldName3,FieldPattern1,FieldPattern2,FieldPattern3
	global FieldPatternSize1,FieldPatternSize2,FieldPatternSize3,CurrentFieldNum
	global FieldDefault,HiveBees,NewWalk,windowWidth,windowHeight
	static restored:=false
	if OptimizeGather && !restored {
		restored:=true
		GoalRoundCount:=GoalRestoreTrials(A_WorkingDir "\settings\goal-trials.tsv",GoalTrials,nowUnix())
	}
	if GatherGoal="Off" && !OptimizeGather
		return 0
	hwnd:=GetRobloxHWND()
	if !hwnd || !WinActive("ahk_id " hwnd) || !GetRobloxClientPos(hwnd) {
		nm_setStatus("Warning","목표 확인 실패 · Roblox 화면을 확인할 수 없습니다")
		stop()
		return 0
	}
	if GatherGoal="Off" {
		honey:=GoalReadHoney(&empty)
		if honey<0 {
			nm_setStatus("Goal","sample excluded: starting honey unreadable")
			GoalStatus:=0
			return 0
		}
		plan:={field:"",target:"Honey",amount:0,owned:honey,empty:empty}
		GoalStatus:=Map("goal","Off","item","Honey","amount",0,"owned",honey,"detail","","complete",false)
	} else {
		plan:=GoalMeasure(GatherGoal,GoalAmount)
		if !plan
			return 0
	}
	choices:=[],seen:=Map()
	loop 3 {
		slot:=A_Index, name:=FieldName%slot%
		if name="None" || !name || (plan.field && name!=plan.field) || !StoryFieldUnlocked(name,HiveBees)
			continue
		if !plan.field && !OptimizeGather && slot!=CurrentFieldNum
			continue
		if name="Mountain Top" && Integer(FormatTime(A_NowUTC,"m"))<15 && CurrentFieldNum!=slot
			continue
		Add(name,slot,FieldPattern%slot%,FieldPatternSize%slot%)
	}
	if !choices.Length && plan.field
		Add(plan.field,0,FieldDefault[plan.field]["pattern"],FieldDefault[plan.field]["size"])
	if !choices.Length {
		nm_setStatus("Warning","목표에 맞는 채집 경로가 없습니다")
		stop()
		return 0
	}
	choice:=OptimizeGather ? GoalChoose(GoalTrials,choices,GoalRoundCount+1) : choices[1]
	choice.item:=plan.target,choice.before:=plan.owned,choice.started:=nowUnix()
	choice.clean:=plan.empty || plan.target!="Honey"
	GoalStatus["field"]:=choice.field,GoalStatus["pattern"]:=choice.pattern
	GoalStatus["trials"]:=GoalTrials.Get(choice.key,[]).Length
	GoalStatus["rate"]:=Round(GoalRate(GoalTrials.Get(choice.key,[])))
	nm_setStatus("Goal",choice.item " " plan.owned (plan.amount ? "/" plan.amount : "") " · " choice.field " · " choice.pattern)
	return choice

	Add(field,index,pattern,size) {
		alternatives:=[pattern]
		if OptimizeGather && NewWalk && AutoFieldSupported(field,windowWidth,windowHeight)
			alternatives.Push(pattern="Hunt" ? "Roam" : "Hunt")
		for variant in alternatives {
			key:=GoalTrialKey(plan.target,field,index,variant,variant!=pattern)
			if seen.Has(key) || GoalFailures.Get(key,0)>=2
				continue
			seen[key]:=true
			choices.Push({field:field,slot:index,pattern:variant,key:key,alternate:variant!=pattern,walk:OptimizeGather && GoalRouteHint(field)})
		}
	}
}

GoalSetField(choice) {
	global
	local slot:=choice.slot,defaults:=FieldDefault[choice.field]
	FieldName:=choice.field,FieldPattern:=choice.pattern
	FieldPatternSize:=slot ? FieldPatternSize%slot% : defaults["size"]
	FieldPatternReps:=slot ? FieldPatternReps%slot% : defaults["width"]
	FieldPatternShift:=slot ? FieldPatternShift%slot% : defaults["shiftlock"]
	FieldPatternInvertFB:=slot ? FieldPatternInvertFB%slot% : defaults["invertFB"]
	FieldPatternInvertLR:=slot ? FieldPatternInvertLR%slot% : defaults["invertLR"]
	FieldUntilMins:=slot ? FieldUntilMins%slot% : defaults["gathertime"]
	FieldUntilPack:=slot ? FieldUntilPack%slot% : defaults["percent"]
	FieldReturnType:="Walk"
	FieldSprinklerLoc:=slot ? FieldSprinklerLoc%slot% : defaults["sprinkler"]
	FieldSprinklerDist:=slot ? FieldSprinklerDist%slot% : defaults["distance"]
	FieldRotateDirection:=slot ? FieldRotateDirection%slot% : defaults["camera"]
	FieldRotateTimes:=slot ? FieldRotateTimes%slot% : defaults["turns"]
	FieldDriftCheck:=slot ? FieldDriftCheck%slot% : defaults["drift"]
	if choice.alternate {
		FieldSprinklerLoc:="Center",FieldRotateDirection:="None",FieldDriftCheck:=0
		FieldPatternShift:=0,FieldPatternInvertFB:=0,FieldPatternInvertLR:=0,FieldPatternSize:="M"
	}
}


; Only the optimizer may reuse a verified walking recovery. Keep it
; scoped to this field and this run, then retry the configured route.
GoalRouteHint(field,remember?,tick:=A_TickCount) {
	static untilTick:=Map()
	if IsSet(remember)
		untilTick[field]:=remember ? tick+600000 : 0
	return tick<untilTick.Get(field,0)
}

GoalTrialKey(item,field,slot,pattern,alternate) {
	global
	local defaults:=FieldDefault[field],key:=item "|" field "|" pattern "|" windowWidth "x" windowHeight
	local route:=OptimizeGather && MoveMethod="Cannon" && GoalRouteHint(field) ? "Walk" : MoveMethod
	key.="|" MoveSpeedNum "|" HiveBees "|" SprinklerType "|" route "|" NewWalk "|" DisableToolUse
	key.="|" (slot ? FieldUntilMins%slot% : defaults["gathertime"]) "|" (slot ? FieldUntilPack%slot% : defaults["percent"])
	if alternate
		return key "|M|Center|0|None"
	if !slot
		return key "|default|" defaults["size"] "|" defaults["width"] "|" defaults["sprinkler"] "|" defaults["distance"]
			. "|" defaults["camera"] "|" defaults["turns"] "|" defaults["invertFB"] "|" defaults["invertLR"] "|" defaults["shiftlock"] "|" defaults["drift"]
	return key "|" FieldPatternSize%slot% "|" FieldPatternReps%slot% "|" FieldSprinklerLoc%slot% "|" FieldSprinklerDist%slot%
		. "|" FieldRotateDirection%slot% "|" FieldRotateTimes%slot% "|" FieldPatternInvertFB%slot% "|" FieldPatternInvertLR%slot% "|" FieldPatternShift%slot% "|" FieldDriftCheck%slot%
}

GoalFinishRound(choice,returned,skip:="") {
	global GatherGoal,GoalAmount,OptimizeGather,GoalTrials,GoalStatus,GoalRoundCount,GoalFailures
	if !choice
		return
	after:=-1,empty:=false
	if returned && choice.item="Honey" {
		; The result banner can appear before the HUD has updated. Keep
		; the trip alive through a second read instead of silently dropping it.
		after:=GoalReadHoney(&empty)
		if after<0 || !empty || after<choice.before {
			Sleep 550
			after:=GoalReadHoney(&empty)
		}
	} else if returned {
		readings:=GoalScanInventory(Map(choice.item,1))
		after:=readings.Get(choice.item,-1)
		hwnd:=GetRobloxHWND()
		hud:=hwnd ? ReadActivityHud(hwnd,GetYOffset(hwnd)) : 0
		empty:=hud && hud.pollen=0
		if empty && GatherGoal=choice.item && after>=choice.before
			GoalCarryOver(choice.item,hwnd,after)
	}
	if after>=0
		GoalStatus["owned"]:=after
	elapsed:=nowUnix()-choice.started
	reason:=GoalSkipReason(returned,choice.clean,empty,choice.before,after,elapsed,skip)
	; An unverified route and a forced stationary fallback must not
	; monopolize exploration simply because they never produce samples.
	if skip="boss active"
		GoalFailures[choice.key]:=2
	else if !returned || (OptimizeGather && skip="pattern changed")
		GoalFailures[choice.key]:=GoalFailures.Get(choice.key,0)+1
	else if GoalFailures.Has(choice.key)
		GoalFailures.Delete(choice.key)
	if OptimizeGather {
		if choice.walk && (!returned || !empty)
			GoalRouteHint(choice.field,false)
		if choice.HasOwnProp("retried") && choice.retried && reason=""
			GoalRouteHint(choice.field,true)
		if reason!="" {
			nm_setStatus("Goal",choice.field " · " choice.pattern " · sample excluded: " reason)
		} else if GoalSample(GoalTrials,choice.key,choice.before,after,elapsed,true,false) {
			GoalRoundCount++
			if !GoalAppendTrial(A_WorkingDir "\settings\goal-trials.tsv",choice.key,after-choice.before,elapsed,nowUnix())
				nm_setStatus("Warning","Could not save local gather history")
			GoalStatus["rate"]:=Round(GoalRate(GoalTrials[choice.key]))
			GoalStatus["trials"]:=GoalTrials[choice.key].Length
			nm_setStatus("Goal",choice.field " · " choice.pattern " · " choice.item " +" (after-choice.before) " · " elapsed "s · " GoalStatus["rate"] "/h")
		}
	}
	if GatherGoal!="Off" && after>=0 && after>=GoalStatus["amount"] {
		if GatherGoal=choice.item {
			GoalStatus["complete"]:=true
			nm_setStatus("Goal",choice.item " " after "/" GoalAmount " · 목표 달성")
			stop()
			return
		}
		GoalMeasure(GatherGoal,GoalAmount)
	}
}
