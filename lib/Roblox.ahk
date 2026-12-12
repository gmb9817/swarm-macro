/***********************************************************
* @description: Functions for automating the Roblox window
* @author SP
***********************************************************/

; Updates global variables windowX, windowY, windowWidth, windowHeight
; Optionally takes a known window handle to skip GetRobloxHWND call
; Returns: 1 = successful; 0 = TargetError
GetRobloxClientPos(hwnd?)
{
    global windowX, windowY, windowWidth, windowHeight
    if !IsSet(hwnd)
        hwnd := GetRobloxHWND()

    try
        WinGetClientPos &windowX, &windowY, &windowWidth, &windowHeight, "ahk_id " hwnd
    catch TargetError
        return windowX := windowY := windowWidth := windowHeight := 0
    else
        return 1
}

; Returns: hWnd = successful; 0 = window not found
GetRobloxHWND()
{
	static cached := 0, cacheUntil := 0
	if cached && A_TickCount < cacheUntil && WinExist("ahk_id " cached)
		return cached
	cached := WinExist("Roblox ahk_exe RobloxPlayerBeta.exe")
	if !cached && WinExist("Roblox ahk_exe ApplicationFrameHost.exe") {
		try cached := ControlGetHwnd("ApplicationFrameInputSinkWindow1")
		catch TargetError
			cached := 0
	}
	cacheUntil := A_TickCount + 250
	return cached
}

; Finds the y-offset of GUI elements in the current Roblox window
; Image is specific to BSS but can be altered for use in other games
; Optionally takes a known window handle to skip GetRobloxHWND call
; Returns: offset (integer), defaults to 0 on fail (ByRef param fail is then set to 1, else 0)
GetYOffset(hwnd?, &fail?)
{
	global bitmaps
	static hRoblox := 0, offset := 0
    if !IsSet(hwnd)
        hwnd := GetRobloxHWND()

	if (hwnd && hwnd = hRoblox)
	{
		fail := 0
		return offset
	}
	else if WinExist("ahk_id " hwnd)
	{
		try WinActivate "ahk_id " hwnd
		GetRobloxClientPos(hwnd)
		Loop 20 ; for red vignette effect
		{ 
			pBMScreen := Gdip_BitmapFromScreen(windowX+windowWidth//2 "|" windowY "|60|100")
			if pBMScreen {
				y := FindPollenHudY(pBMScreen, bitmaps)
				Gdip_DisposeImage(pBMScreen)
				if y >= 0 {
					hRoblox := hwnd, fail := 0
					return offset := y-14
				}				
			}
			if A_Index < 20
				Sleep 50
		}
		fail := 1
		return 0
	}
	else
		return (fail := 1, 0)
}

FindPollenHudY(bitmap, templates)
{
	; Dark text masks can match a solid dark scene. Check every candidate
	; for the light label panel around the glyphs before accepting it.
	width := Gdip_GetImageWidth(bitmap)
	for name in ["toppollen", "toppollenAlternate"] {
		if !templates.Has(name) || Gdip_ImageSearch(bitmap, templates[name], &positions := "", , , , , 32, , , 0) <= 0
			continue
		for hit in StrSplit(positions, "`n", "`r") {
			point := StrSplit(hit, ",")
			x := Number(point[1]), y := Number(point[2])
			if x < 3 || x+43 >= width || y < 3
				continue
			if IsPollenHudPanelPixel(bitmap, x-3, y+3) && IsPollenHudPanelPixel(bitmap, x+43, y+3)
				&& IsPollenHudPanelPixel(bitmap, x+12, y-3)
				return y
		}
	}
	return -1
}

IsPollenHudPanelPixel(bitmap, x, y)
{
	pixel := Gdip_GetPixel(bitmap, x, y)
	r := (pixel >> 16) & 255, g := (pixel >> 8) & 255, b := pixel & 255
	; The translucent label takes on the hive color, especially over cyan cells.
	return Min(r,g,b) >= 135 && (Max(r,g,b)-Min(r,g,b) <= 48 || Min(r,g,b) >= 170)
}

; Returns: 1 = successful; 0 = TargetError
ActivateRoblox()
{
	try
		WinActivate "Roblox"
	catch
		return 0
	else
		return 1
}
