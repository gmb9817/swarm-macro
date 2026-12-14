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
		; The Roblox menu can cover the first few digits even though Pollen
		; remains visible. Do not accept a trailing fragment as the honey total.
		hud := dashboard && windowWidth>=1040 ? ParseDashboardHud(words) : ParseActivityHud(words)
		if windowWidth<1040
			hud.honey:=-1
		if hud.pollen < 0 && IsSet(bitmaps) {
			pollenLabel := Gdip_CloneBitmapArea(bitmap,300,0,60,42)
			if pollenLabel && FindPollenHudY(pollenLabel,bitmaps) >= 0 {
				bag:=ParseActivityHud(words,true)
				hud.pollen:=bag.pollen,hud.capacity:=bag.capacity
			}
		}
		if hud.pollen<0 && InStr(words,"/") {
			; OCR can drop both captions on a bright hive. Require the
			; same complete fraction in the full HUD and the bag-only crop.
			bag:=ParseActivityHud(words,true)
			if bag.pollen>=0 && bag.capacity>=1000 && VerifyBagColumn(bitmap,bag)
				hud.pollen:=bag.pollen,hud.capacity:=bag.capacity
		}
		if dashboard && windowWidth>=1040 && hud.pollen>=0 && hud.honey<0
			hud.honey:=ReadHoneyAmount(bitmap)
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

VerifyBagColumn(bitmap,bag) {
	crop:=Gdip_CloneBitmapArea(bitmap,360,0,240,42)
	if !crop
		return false
	big:=0
	try {
		big:=Gdip_ResizeBitmap(crop,480,84,7)
		if !big
			return false
		value:=Trim(nm_QuestOcrText(big,true))
		if !RegExMatch(value,"^([0-9]{1,3}(?:[,.;][0-9]{3})*)\s*/\s*([0-9]{1,3}(?:[,.;][0-9]{3})+)(?:\s*\(\+[^()]*\))?$",&m)
			return false
		return Integer(RegExReplace(m[1],"[^0-9]",""))=bag.pollen && Integer(RegExReplace(m[2],"[^0-9]",""))=bag.capacity
	} finally {
		if big
			Gdip_DisposeImage(big)
		Gdip_DisposeImage(crop)
	}
}

; The amount and the rate can swap lines as the balance updates.
; Isolate the value column, never the rate or the pollen fraction.
ReadHoneyAmount(bitmap) {
	crop:=Gdip_CloneBitmapArea(bitmap,58,0,221,42)
	if !crop
		return -1
	big:=0
	try {
		big:=Gdip_ResizeBitmap(crop,442,84,7)
		if !big
			return -1
		text:=Trim(nm_QuestOcrText(big,true))
		if RegExMatch(text,"^(\d{1,3}(?:[,.;]\d{3}){1,5})(?:\s*\(\+[^()]*\))?$",&m)
			return Integer(RegExReplace(m[1],"[^0-9]",""))
		return -1
	} finally {
		if big
			Gdip_DisposeImage(big)
		Gdip_DisposeImage(crop)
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
	return ReadMakeHoneyPromptText(ReadHivePromptText(frame)) || IsMakeHoneyLabel(frame)
}

; Some translucent prompts lose the final letter in whole-banner OCR.
; Isolate the action beside E and require the complete single-line title.
IsMakeHoneyLabel(frame) {
	if Gdip_GetImageWidth(frame)<380 || Gdip_GetImageHeight(frame)<66
		return false
	crop:=Gdip_CloneBitmapArea(frame,96,2,280,64)
	if !crop
		return false
	big:=0
	try {
		if !OcrWhiteTextMask(crop,280,64,210)
			return false
		big:=Gdip_ResizeBitmap(crop,560,128,7)
		return big && !!RegExMatch(Trim(nm_QuestOcrText(big,true)),"i)^Make[ ]+Honey$")
	} catch {
		return false
	} finally {
		if big
			Gdip_DisposeImage(big)
		Gdip_DisposeImage(crop)
	}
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
	return ReadEmptyHiveText(ReadHivePromptText(frame))
}

ReadEmptyHiveText(value) {
	; The translucent banner can admit fragments of hive labels above and
	; below the two lines. Require both distinctive phrases in order.
	text := RegExReplace(StrLower(value),"[^a-z1!0]","")
	text := RegExReplace(StrReplace(text,"0","o"),"[i1!]","l")
	return !!RegExMatch(text,"makehoneycollectp?ollen[a-z]{0,3}fromflowerflelds")
}

MacroActivityElapsed(started, tick) => started > 0 ? Max(0,tick-started) : 0

; When a small viewport crops off the base of the hive, the hotbar covers
; most of the old color samples. Check the central span of two horizontal rows.
HiveBaseAligned(img) {
	frame := GdipSearchFrame(img)
	try {
		if !frame.data
			return false
		streak:=0, shadowRows:=0
		loop 18 {
			y:=Floor((A_Index-1)*frame.height/18), hits:=0, shadow:=0
			loop 25 {
				x:=Floor(frame.width*(0.14+(A_Index-1)*0.03))
				c:=NumGet(frame.scan,y*frame.stride+4*x,"UInt")
				r:=(c>>16)&255,g:=(c>>8)&255,b:=c&255
				if r>=8 && r<=55 && g>r*.50 && g<r*.85 && b<r*.26
					shadow++
				if r>=85 && g>=r*.54 && g<=r*.80 && b<=r*.31
					hits++
			}
			shadowRows += shadow>=24
			streak:=hits>=21 ? streak+1 : 0
			if streak>=2
				return true
		}
		; At maximum zoom the rear face can occlude the whole scene.
		return shadowRows>=14
	} finally frame.Close()
}

; A centered view shows the two adjacent landing pads on the same scanline.
; Only use this positive shortcut after confirming the hive prompt.
HiveFrontAligned(bitmap) {
	frame:=GdipSearchFrame(bitmap)
	try {
		if !frame.data || frame.width<frame.height*1.23
			return false
		h:=frame.height,cx:=frame.width//2
		for sign in [-1,1] {
			hits:=0
			for dy in [.53,.55,.57] {
				y:=Round(h*dy)
				loop 16 {
					x:=Round(cx+sign*h*(.35+.01*A_Index))
					c:=NumGet(frame.scan,y*frame.stride+x*4,"UInt")
					r:=(c>>16)&255,g:=(c>>8)&255,b:=c&255
					if Min(r,g,b)>=167 && Max(r,g,b)-Min(r,g,b)<32
						hits++
				}
			}
			if hits<15
				return false
		}
		; Check the comb above the avatar, away from the HUD and the pad.
		honey:=0
		loop 12 {
			y:=Round(h*(.245+.014*A_Index))
			loop 21 {
				x:=Round(cx+h*(A_Index-11)*.010)
				c:=NumGet(frame.scan,y*frame.stride+x*4,"UInt")
				r:=(c>>16)&255,g:=(c>>8)&255,b:=c&255
				honey+=r>140 && g>r*.50 && b<r*.52
			}
		}
		return honey>=50
	} finally frame.Close()
}
