nm_OpenMenu(tab := "", refresh := 0) {
	global bitmaps
	static positions := Map("itemmenu",30, "questlog",85, "beemenu",140, "badgelist",195, "settingsmenu",250, "shopmenu",305)
	hwnd := GetRobloxHWND()
	if !hwnd
		return false
	ActivateRoblox()
	offsetY := GetYOffset(hwnd)
	target := refresh ? "" : tab
	Loop 4 {
		open := ActiveMenu()
		if open = target
			return true
		if open = -1
			return false
		menu := open != "" ? open : target
		if !positions.Has(menu)
			return false
		if !WinActive("ahk_id " hwnd) || !GetRobloxClientPos(hwnd)
			return false
		SendEvent "{Click " windowX+positions[menu] " " windowY+offsetY+120 " 0}"
		Click
		SendEvent "{Click " windowX+350 " " windowY+offsetY+100 " 0}"

		expected := open = "" ? target : ""
		deadline := A_TickCount + 850
		loop {
			Sleep 50
			visible := ActiveMenu()
			if visible = target
				return true
			if visible = expected
				break
			if visible = -1 || A_TickCount >= deadline
				break
		}
	}
	return false

	ActiveMenu() {
		if !WinActive("ahk_id " hwnd) || !GetRobloxClientPos(hwnd)
			return -1
		bitmap := Gdip_BitmapFromScreen(windowX "|" windowY+offsetY+72 "|350|80")
		if !bitmap
			return -1
		frame := GdipSearchFrame(bitmap)
		try {
			if !frame.data
				return -1
			for name in positions {
				if Gdip_ImageSearch(frame, bitmaps[name], , , , , , 2) = 1
					return name
			}
			return ""
		} finally {
			frame.Close()
			Gdip_DisposeImage(bitmap)
		}
	}
}
