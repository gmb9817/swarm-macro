; Planning is independent from input. Costs are reference data, not purchase instructions.
GoalCatalog() {
	static data:=0
	if !data
		data:=JSON.parse(FileRead(A_ScriptDir "\..\lib\data\gather-goals.json","UTF-8"))
	return data
}

GoalFields() {
	static sources:=Map("Sunflower Seed","Sunflower","Blueberry","Blue Flower","Strawberry","Strawberry","Pineapple","Pineapple")
	return sources
}

GoalRecipes() => ["Blue Extract","Red Extract","Enzymes","Oil","Glue","Gumdrops"]

GoalRequirements(name,amount,data) {
	if name="Honey" || GoalFields().Has(name) || data["recipes"].Has(name)
		return Map(name,amount)
	return data["gear"].Has(name) ? data["gear"][name].Clone() : Map()
}

GoalScanList(required,data) {
	items:=required.Clone()
	for craft in GoalRecipes() {
		if items.Has(craft)
			for ingredient in data["recipes"][craft]
				items[ingredient]:=1
	}
	return items
}

GoalPlan(required,stock,data,bees) {
	needs:=required.Clone(), result:={target:"",field:"",amount:0,owned:0,craft:Map(),manual:Map(),unknown:[],sources:Map()}
	; Expand after subtracting inventory. Glue comes before Gumdrops so a
	; single fruit balance covers direct and indirect costs without double use.
	for item in GoalRecipes() {
		if !needs.Has(item)
			continue
		cost:=needs.Delete(item)
		if !stock.Has(item) {
			result.unknown.Push(item)
			continue
		}
		missing:=Max(0,cost-stock[item])
		if !missing
			continue
		result.craft[item]:=missing
		for ingredient,quantity in data["recipes"][item]
			needs[ingredient]:=needs.Get(ingredient,0)+quantity*missing
	}
	weight:=0
	for item,cost in needs {
		if !stock.Has(item) {
			result.unknown.Push(item)
			continue
		}
		missing:=cost-stock[item]
		if missing<=0
			continue
		if !GoalFields().Has(item) {
			if item!="Honey"
				result.manual[item]:=missing
			continue
		}
		field:=GoalFields()[item]
		if !StoryFieldUnlocked(field,bees) {
			result.manual[item]:=missing
			continue
		}
		result.sources[item]:=missing
		if missing/cost>weight {
			weight:=missing/cost,result.target:=item,result.field:=field,result.amount:=cost,result.owned:=stock[item]
		}
	}
	if !result.target && needs.Has("Honey") && stock.Has("Honey") && needs["Honey"]>stock["Honey"]
		result.target:="Honey",result.amount:=needs["Honey"],result.owned:=stock["Honey"]
	result.complete:=!result.target && !result.manual.Count && !result.craft.Count && !result.unknown.Length
	return result
}

; Estimate the net gain per wall-clock hour, including travel and conversion.
; Keep measurements for different resources, fields and settings independent.
GoalSample(stats,key,before,after,seconds,converted,interrupted) {
	if !converted || interrupted || seconds<30 || before<0 || after<before
		return false
	if !stats.Has(key)
		stats[key]:=[]
	rows:=stats[key]
	rows.Push([(after-before),seconds])
	if rows.Length>6
		rows.RemoveAt(1)
	return true
}

GoalRate(rows) {
	gain:=0,elapsed:=0
	for row in rows
		gain+=row[1],elapsed+=row[2]
	return elapsed>0 ? 3600*gain/elapsed : 0
}

GoalChoose(stats,candidates,roundNumber) {
	; Two full trips per candidate. Revisit alternatives periodically to
	; avoid locking in an early boost or an unusually lucky drop.
	choice:=0,minimum:=999,best:=-1
	for c in candidates {
		rows:=stats.Get(c.key,[])
		if rows.Length<minimum
			minimum:=rows.Length,choice:=c
	}
	if minimum<2
		return choice
	if Mod(roundNumber,6)=0
		return candidates[1+Mod(roundNumber//6,candidates.Length)]
	for c in candidates {
		rate:=GoalRate(stats[c.key])
		if rate>best
			best:=rate,choice:=c
	}
	return choice
}

; Keep the most recent six verified trips per route. Discard older sessions
; after a day so yesterday's buffs or equipment do not dominate today's choice.
GoalRestoreTrials(filePath,stats,now) {
	count:=0
	if !FileExist(filePath) || FileGetSize(filePath)>4194304
		return count
	loop read filePath {
		p:=StrSplit(A_LoopReadLine,Chr(9))
		if p.Length!=4 || !IsInteger(p[1]) || p[1]>now || now-p[1]>86400
			|| !IsInteger(p[2]) || p[2]<0 || !IsInteger(p[3]) || p[3]<30 || p[3]>21600
			|| !RegExMatch(p[4],"^[A-Za-z0-9 _|.-]{1,320}$")
			continue
		if GoalSample(stats,p[4],0,Integer(p[2]),Integer(p[3]),true,false)
			count++
	}
	return count
}

GoalAppendTrial(filePath,key,gain,elapsed,now) {
	if !RegExMatch(key,"^[A-Za-z0-9 _|.-]{1,320}$")
		return false
	try {
		if FileExist(filePath) && FileGetSize(filePath)>2097152
			FileMove(filePath,filePath ".old",1)
		FileAppend(now Chr(9) gain Chr(9) elapsed Chr(9) key Chr(10),filePath,"UTF-8-RAW")
		return true
	}
	return false
}

GoalSkipReason(returned,clean,empty,before,after,elapsed,skip) {
	if !returned
		return "return not confirmed"
	if !clean
		return "backpack not empty at start"
	if skip!=""
		return skip
	if after<0
		return "balance unreadable"
	if !empty
		return "conversion unconfirmed"
	if elapsed<30 || elapsed>21600
		return "invalid trip duration"
	if before<0 || after<before
		return "invalid balance change"
	return ""
}
