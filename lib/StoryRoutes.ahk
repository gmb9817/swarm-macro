StoryRouteGivers() => Map(
	"black-bear", "Black Bear", "mother-bear", "Mother Bear", "panda-bear", "Panda Bear",
	"science-bear", "Science Bear", "dapper-bear", "Dapper Bear",
	"spirit-bear", "Spirit Bear", "onett", "Onett")

StoryRouteSteps(value) {
	if value = "" || StrLen(value) > 4800
		return 0
	steps := [], duration := 0
	for segment in StrSplit(value, ";") {
		if !RegExMatch(segment, "^(\d{1,2}):(\d{1,5})$", &match)
			return 0
		keys := Integer(match[1]), milliseconds := Integer(match[2])
		if keys > 31 || milliseconds < 1 || milliseconds > 30000
			return 0
		steps.Push([keys, milliseconds])
		duration += milliseconds
	}
	if steps.Length > 450 || duration > 180000
		return 0
	return {steps:steps, duration:duration}
}

StoryRouteScript(route) {
	keys := ["w", "a", "s", "d", "Space"], before := 0
	script := 'routeWindow := GetRobloxHWND()' Chr(10)
	for step in route.steps {
		script .= 'if !routeWindow || !WinActive("ahk_id " routeWindow)' Chr(10) '    ExitApp' Chr(10)
		mask := step[1]
		for index, key in keys {
			flag := 1 << (index-1)
			if (mask & flag) != (before & flag)
				script .= 'Send "{' key (mask & flag ? " down" : " up") '}"' Chr(10)
		}
		script .= "routeDeadline := A_TickCount + " step[2] Chr(10)
			. 'while A_TickCount < routeDeadline {' Chr(10)
			. '    if !routeWindow || !WinActive("ahk_id " routeWindow)' Chr(10)
			. '        ExitApp' Chr(10)
			. '    Sleep Min(30, Max(1, routeDeadline-A_TickCount))' Chr(10)
			. '}' Chr(10)
		before := mask
	}
	for index,key in keys {
		if before & (1 << (index-1))
			script .= 'Send "{' key ' up}"' Chr(10)
	}
	return script
}

StoryRoutePromptMatches(text, giver) {
	; Windows OCR can read the lowercase L in both Talk and Polar as uppercase I.
	text := RegExReplace(text,"(?<=[a-z])[I1](?=[a-z])","l")
	prompt := Trim(RegExReplace(StrLower(text), "[^a-z0-9]+", " "))
	return InStr(" " prompt " ", " talk to " StrLower(giver) " ")
}

RepeatPromptMatches(text,giver) {
	label := (giver = "Polar" || giver = "Brown" || giver = "Black") ? giver " Bear" : giver " Bee"
	return StoryRoutePromptMatches(text,label)
		|| ((giver = "Riley" || giver = "Bucko") && StoryRoutePromptMatches(text,"Gifted " label))
}
