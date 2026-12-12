ReadActivityHud(hwnd, offsetY, dashboard := false) {
	global windowX, windowY, windowWidth, windowHeight, bitmaps
	if !hwnd || !WinActive("ahk_id " hwnd) || !GetRobloxClientPos(hwnd)
		return 0
	if windowWidth < 600 || offsetY < 0 || offsetY+42 > windowHeight
		return 0
	left := windowX+windowWidth//2-300
	bitmap := Gdip_BitmapFromScreen(left "|" windowY+offsetY "|600|42")
	if !bitmap
		return 0
	enlarged := 0, pollenLabel := 0
	try {
		enlarged := Gdip_ResizeBitmap(bitmap, 1200, 84, 7)
		if !enlarged
			return 0
		words := nm_QuestOcrText(enlarged,true)
		hud := dashboard ? ParseDashboardHud(words) : ParseActivityHud(words)
		if hud.pollen < 0 && IsSet(bitmaps) {
			pollenLabel := Gdip_CloneBitmapArea(bitmap,300,0,60,42)
			if pollenLabel && FindPollenHudY(pollenLabel,bitmaps) >= 0
				return ParseActivityHud(words,true)
		}
		return hud
	} catch {
		return 0
	} finally {
		if pollenLabel
			Gdip_DisposeImage(pollenLabel)
		if enlarged
			Gdip_DisposeImage(enlarged)
		Gdip_DisposeImage(bitmap)
	}
}

ParseDashboardHud(words) {
	; The narrow HUD crop sometimes omits one of the two labels.
	hud := ParseActivityHud(words, RegExMatch(words,"i)\bhoney\b"))
	if hud.honey < 0 && hud.pollen >= 0 && RegExMatch(words, "m)^\s*(\d{1,3}(?:,\d{3})+)\s*$", &amount)
		hud.honey := Integer(StrReplace(amount[1],","))
	return hud
}

ParseActivityHud(text, pollenLabelVerified := false) {
	pollen := -1, honey := -1, capacity := 0
	; Match complete digit groups only. Never read the tail of a damaged
	; pollen fraction as honey when OCR places the label on the prior line.
	number := "(\d{1,3}(?:[,.;][ \t]*\d{3}|[ \t]+\d{3}){1,5}|\d{1,16})"
	clean := RegExReplace(text, "\s*\(\s*\+[^)\r\n]*\)", " ")
	if (pollenLabelVerified || RegExMatch(clean, "i)\bpollen\b"))
		&& RegExMatch(clean, "im)(?:^|\bpollen\s+|[ \t]+(?=\d))" number "\s*/\s*" number "(?=\s*(?:$|pollen\b|honey\b|\())", &bag) {
		capacity := Integer(RegExReplace(bag[2], "[^0-9]", ""))
		pollen := Integer(RegExReplace(bag[1], "[^0-9]", ""))
		if pollen > capacity || capacity < 10
			pollen := -1, capacity := 0
	}
	if RegExMatch(clean, "im)^[ \t]*honey[ \t\r\n]+" number "(?=[ \t]*(?:$|pollen\b|\())", &currency)
		|| RegExMatch(clean, "im)^[ \t]*" number "[ \t]*(?:\R[ \t]*)?honey\b", &currency)
		honey := Integer(RegExReplace(currency[1], "[^0-9]", ""))
	return {pollen:pollen, honey:honey, capacity:capacity}
}

ObserveActivity(tracker, tick, backpack, hud := 0) {
	if (backpack != tracker.backpack) {
		tracker.backpack := backpack
		tracker.previous := 0
		tracker.unchangedSince := 0
	}
	if !hud || hud.pollen < 0 || hud.honey < 0 {
		tracker.previous := 0
		tracker.unchangedSince := 0
		return false
	}
	if !tracker.previous || hud.pollen != tracker.previous.pollen || hud.honey != tracker.previous.honey
		tracker.unchangedSince := tick
	tracker.previous := hud
	return tick-tracker.unchangedSince >= 30000
}

BackpackConversionResult(reason, confirmedEmpty) {
	if confirmedEmpty
		return "Backpack Emptied"
	switch reason {
		case "timeout": return "Backpack conversion timed out"
		case "prompt": return "Hive interaction was lost"
		case "unreadable": return "Backpack HUD could not be read after three checks"
		case "balloon": return "Balloon refreshed before backpack could be confirmed"
	}
	return "Backpack result not confirmed"
}

ConfirmEmptyBackpack(hwnd, offsetY, first) {
	; The hive prompt may vanish before the final pollen update arrives.
	; A single zero, a missing read or a changed capacity cannot certify empty.
	if !first || first.pollen != 0 || first.capacity <= 0
		return false
	for delay in [500,1500] {
		Sleep delay
		sample := ReadActivityHud(hwnd,offsetY)
		if !sample || sample.pollen != 0 || sample.capacity != first.capacity
			return false
	}
	return true
}

IsMakeHoneyPrompt(frame) {
	global bitmaps
	if Gdip_ImageSearch(frame, bitmaps["makehoney"], , , , 400, 120, 2, , 2) = 1
		return true
	return ReadMakeHoneyPromptText(ReadHivePromptText(frame))
}

ReadHivePromptText(frame) {
	prompt := Gdip_CloneBitmapArea(frame,0,0,400,Min(120,Gdip_GetImageHeight(frame)))
	if !prompt
		return ""
	enlarged := 0
	try {
		enlarged := Gdip_ResizeBitmap(prompt,800,240,7)
		return enlarged ? nm_QuestOcrText(enlarged,true) : ""
	} catch {
		return ""
	} finally {
		if enlarged
			Gdip_DisposeImage(enlarged)
		Gdip_DisposeImage(prompt)
	}
}

ReadMakeHoneyPromptText(text) => !!RegExMatch(text,"im)^[ \t]*(?:E[ \t]+)?Make[ \t]+Honey[ \t]*$")

IsEmptyBackpackPrompt(frame) {
	text := Trim(RegExReplace(ReadHivePromptText(frame),"\s+"," "))
	return !!RegExMatch(text,"i)^To Make Honey[,]? Co[lI1]{2}ect Pollen From Flower Fields[.!]?$")
}

MacroActivityElapsed(started, tick) => started > 0 ? Max(0,tick-started) : 0
