ReadActivityHud(hwnd, offsetY) {
	global windowX, windowY, windowWidth, windowHeight
	if !hwnd || !WinActive("ahk_id " hwnd) || !GetRobloxClientPos(hwnd)
		return 0
	if windowWidth < 600 || offsetY < 0 || offsetY+42 > windowHeight
		return 0
	left := windowX+windowWidth//2-300
	bitmap := Gdip_BitmapFromScreen(left "|" windowY+offsetY "|600|42")
	if !bitmap
		return 0
	enlarged := 0
	try {
		enlarged := Gdip_ResizeBitmap(bitmap, 1200, 84, 7)
		return enlarged ? ParseActivityHud(nm_QuestOcrText(enlarged, true)) : 0
	} catch {
		return 0
	} finally {
		if enlarged
			Gdip_DisposeImage(enlarged)
		Gdip_DisposeImage(bitmap)
	}
}

ParseActivityHud(text) {
	pollen := -1, honey := -1
	number := "([0-9][0-9,. \t]*[0-9]|[0-9])"
	if RegExMatch(text, "i)\bpollen\b") && RegExMatch(text, number "\s*/\s*" number, &bag) {
		capacity := Integer(RegExReplace(bag[2], "[^0-9]", ""))
		if capacity > 0
			pollen := Integer(RegExReplace(bag[1], "[^0-9]", ""))
	}
	; Windows OCR can produce the total and its label in either order.
	if RegExMatch(text, "im)^[ \t]*honey[ \t\r\n]+" number "(?![0-9,./])", &currency)
		|| RegExMatch(text, "im)^[ \t]*" number "[ \t]*(?:\R[ \t]*)?honey\b", &currency)
		honey := Integer(RegExReplace(currency[1], "[^0-9]", ""))
	return {pollen:pollen, honey:honey}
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
	switch reason {
		case "timeout": return "Backpack conversion timed out"
		case "prompt": return "Hive interaction was lost"
		case "unreadable": return "Backpack HUD could not be read after three checks"
		case "balloon": return confirmedEmpty ? "Backpack Emptied" : "Balloon refreshed before backpack could be confirmed"
	}
	return confirmedEmpty ? "Backpack Emptied" : "Backpack result not confirmed"
}

MacroActivityElapsed(started, tick) => started > 0 ? Max(0,tick-started) : 0
