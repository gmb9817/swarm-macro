#Include "HasteStacks.ahk"
#Include "MovementTiming.ahk"

pToken := Gdip_Startup()

; buff characters for stack detection
buff_characters := Map()
buff_characters[0] := Gdip_BitmapFromBase64("iVBORw0KGgoAAAANSUhEUgAAAAgAAAAKCAAAAACsrEBcAAAAAnRSTlMAAHaTzTgAAAArSURBVHgBY2Rg+MzAwMALxCAaQoDBZyYYmwlMYmXAAFApWPVnBkYIi5cBAJNvCLCTFAy9AAAAAElFTkSuQmCC")
buff_characters[1] := Gdip_BitmapFromBase64("iVBORw0KGgoAAAANSUhEUgAAAAIAAAAMCAAAAABt1zOIAAAAAnRSTlMAAHaTzTgAAAACYktHRAD/h4/MvwAAABZJREFUeAFjYPjM+JmBgeEzEwMDLgQAWo0C7U3u8hAAAAAASUVORK5CYII=")
buff_characters[2] := Gdip_BitmapFromBase64("iVBORw0KGgoAAAANSUhEUgAAAAQAAAALCAAAAAB9zHN3AAAAAnRSTlMAAHaTzTgAAABCSURBVHgBATcAyP8BAPMAAADzAAAAAAAAAAAAAAAAAAAAAAAAAAAAAPMAAADzAAAA8wAAAPMAAAAB8wAAAAIAAAAAtc8GqohTl5oAAAAASUVORK5CYII=")
buff_characters[3] := Gdip_BitmapFromBase64("iVBORw0KGgoAAAANSUhEUgAAAAQAAAAKCAAAAAC2kKDSAAAAAnRSTlMAAHaTzTgAAAA9SURBVHgBATIAzf8BAPMAAAAAAAAAAAAAAAAAAAAAAAAAAADzAAAAAAAAAAAAAAAAAAAAAPMAAAABAPMAAFILA8/B68+8AAAAAElFTkSuQmCC")
buff_characters[4] := Gdip_BitmapFromBase64("iVBORw0KGgoAAAANSUhEUgAAAAQAAAAGCAAAAADBUmCpAAAAAnRSTlMAAHaTzTgAAAApSURBVHgBAR4A4f8AAAAA8wAAAAAAAAAA8wAAAPMAAALzAAAAAfMAAABBtgTDARckPAAAAABJRU5ErkJggg==")
buff_characters[5] := Gdip_BitmapFromBase64("iVBORw0KGgoAAAANSUhEUgAAAAQAAAALCAAAAAB9zHN3AAAAAnRSTlMAAHaTzTgAAABCSURBVHgBATcAyP8B8wAAAAIAAAAAAPMAAAACAAAAAAHzAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAHzAAAAgmID1KbRt+YAAAAASUVORK5CYII=")
buff_characters[6] := Gdip_BitmapFromBase64("iVBORw0KGgoAAAANSUhEUgAAAAQAAAAJCAAAAAAwBNJ8AAAAAnRSTlMAAHaTzTgAAAA4SURBVHgBAS0A0v8AAAAA8wAAAPMAAADzAAACAAAAAAEA8wAAAPPzAAAA8wAAAAAA8wAAAQAA8wC5oAiQ09KYngAAAABJRU5ErkJggg==")
buff_characters[7] := Gdip_BitmapFromBase64("iVBORw0KGgoAAAANSUhEUgAAAAQAAAAMCAAAAABgyUPPAAAAAnRSTlMAAHaTzTgAAABHSURBVHgBATwAw/8B8wAAAAIAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA8wIAAAAAAgAAAABDdgHu70cIeQAAAABJRU5ErkJggg==")
buff_characters[8] := Gdip_BitmapFromBase64("iVBORw0KGgoAAAANSUhEUgAAAAQAAAAKCAAAAAC2kKDSAAAAAnRSTlMAAHaTzTgAAAA9SURBVHgBATIAzf8BAADzAAAA8wAAAgAAAAABAPMAAAEAAPMAAADzAAAAAAAAAADzAAAAAADzAAABAADzALv5B59oKTe0AAAAAElFTkSuQmCC")
buff_characters[9] := Gdip_BitmapFromBase64("iVBORw0KGgoAAAANSUhEUgAAAAQAAAAKCAAAAAC2kKDSAAAAAnRSTlMAAHaTzTgAAAA9SURBVHgBATIAzf8BAADzAAAA8wAAAPMAAAAAAPMAAAEAAPMAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA87TcBbXcfy3eAAAAAElFTkSuQmCC")

; bitmaps for buff identification
(bitmaps := Map()).CaseSense := 0
bitmaps["pBMHaste"] := Gdip_CreateBitmap(10,1)
pGraphics := Gdip_GraphicsFromImage(bitmaps["pBMHaste"]), Gdip_GraphicsClear(pGraphics, 0xfff0f0f0), Gdip_DeleteGraphics(pGraphics)
bitmaps["pBMMelody"] := Gdip_CreateBitmap(3,2)
pGraphics := Gdip_GraphicsFromImage(bitmaps["pBMMelody"]), Gdip_GraphicsClear(pGraphics, 0xff242424), Gdip_DeleteGraphics(pGraphics)
bitmaps["pBMHastePlus"] := Gdip_CreateBitmap(20,1)
pGraphics := Gdip_GraphicsFromImage(bitmaps["pBMHastePlus"]), Gdip_GraphicsClear(pGraphics, 0xffeddb4c), Gdip_DeleteGraphics(pGraphics)
bitmaps["pBMOil"] := Gdip_BitmapFromBase64("iVBORw0KGgoAAAANSUhEUgAAABQAAAABBAMAAAAsvJMWAAAALVBMVEVKRDlNRjlXTTpgVDtwXjhzXzV5ZDaDaziefjutiT3Gm0LWp0XsuEv8xE/+xlCsCySdAAAAFklEQVR4AQELAPT/AO7bl1MQACRorO4cdQTqnFFEXAAAAABJRU5ErkJggg==")
bitmaps["pBMSmoothie"] := Gdip_BitmapFromBase64("iVBORw0KGgoAAAANSUhEUgAAABgAAAABBAMAAAA2gHOYAAAAMFBMVEVKRDlKRTlYTjpjVjtvXjh1YDV2YTV5YzeNcjmkgzywiz3PokTotUr0vk36w0/+xlDRVtQJAAAAGElEQVR4AQENAPL/AP7JcxAAAAACRWir3x4xBISoIvpcAAAAAElFTkSuQmCC")
bitmaps["pBMBearBrown"] := Gdip_BitmapFromBase64("iVBORw0KGgoAAAANSUhEUgAAAAwAAAABBAMAAAAYxVIKAAAAD1BMVEUwLi1STEihfVWzpZbQvKTt7OCuAAAAEklEQVR4AQEHAPj/ACJDEAE0IgLvAM1oKEJeAAAAAElFTkSuQmCC")
bitmaps["pBMBearBlack"] := Gdip_BitmapFromBase64("iVBORw0KGgoAAAANSUhEUgAAAA4AAAABBAMAAAAcMII3AAAAFVBMVEUwLi1TTD9lbHNmbXN5enW5oXHQuYJDhTsuAAAAE0lEQVR4AQEIAPf/ACNGUQAVZDIFbwFmjB55HwAAAABJRU5ErkJggg==")
bitmaps["pBMBearPanda"] := Gdip_BitmapFromBase64("iVBORw0KGgoAAAANSUhEUgAAABAAAAABBAMAAAAlVzNsAAAAGFBMVEUwLi1VU1G9u7m/vLXAvbbPzcXg3dfq6OXkYMPeAAAAFElEQVR4AQEJAPb/AENWchABJ2U0CO4B3TmcTKkAAAAASUVORK5CYII=")
bitmaps["pBMBearPolar"] := Gdip_BitmapFromBase64("iVBORw0KGgoAAAANSUhEUgAAAA4AAAABBAMAAAAcMII3AAAAElBMVEUwLi1JSUqOlZy0vMbY2dnc3NtuftTJAAAAE0lEQVR4AQEIAPf/AFVDIQASNFUFhQFVdZ1AegAAAABJRU5ErkJggg==")
bitmaps["pBMBearGummy"] := Gdip_BitmapFromBase64("iVBORw0KGgoAAAANSUhEUgAAAA4AAAABBAMAAAAcMII3AAAAFVBMVEWYprGDrKWisd+hst+ctNtFyJ4xz5uqDngAAAAAE0lEQVR4AQEIAPf/ACNAFWZRBDIFqwFmOuySwwAAAABJRU5ErkJggg==")
bitmaps["pBMBearScience"] := Gdip_BitmapFromBase64("iVBORw0KGgoAAAANSUhEUgAAAA4AAAABBAMAAAAcMII3AAAAFVBMVEUwLi1TTD+zjUy0jky8l1W5oXHevny+g95vAAAAE0lEQVR4AQEIAPf/ACNGUQAVZDIFbwFmjB55HwAAAABJRU5ErkJggg==")
bitmaps["pBMBearMother"] := Gdip_BitmapFromBase64("iVBORw0KGgoAAAANSUhEUgAAABAAAAABBAMAAAAlVzNsAAAAJFBMVEVBNRlDNxtTRid8b0avoG69r22+sG7Qw4PRw4Te0Jbk153m2Z5VNHxxAAAAFElEQVR4AQEJAPb/AFVouTECSnZVDPsCv+2QpmwAAAAASUVORK5CYII=")

offsetY := 0

Walk(n, hasteCap:=0)
{
	;hasteCap values > 0 will cause all haste values lower than it to be treated as no haste but haste values above it will be treated as the cap value.
	;In otherwords, no haste compensation up to the cap and then 100% compensation after that.
	static freq := 0, init := DllCall("QueryPerformanceFrequency", "Int64*", &freq) ; obtain frequency on first execution
	
	distance := 0, target := n*freq*4 ; 4 studs in a tile
	previous := WalkCounter(), lastSpeed := 0
	while distance < target {
		speed := DetectMovespeed(&s, &f, hasteCap)
		current := WalkCounter()
		if speed <= 0 || speed >= 10000000
			return false
		distance += (lastSpeed ? (lastSpeed+speed)/2 : speed)*Max(0, current-previous)
		lastSpeed := speed, previous := current
	}
	return true
}

DetectMovespeed(&s, &f, hasteCap:=0)
{
	DllCall("QueryPerformanceCounter", "Int64*", &s := 0)
	
	global offsetY
	
	; check roblox window exists
	GetRobloxClientPos()
	if (windowWidth = 0)
		return (DllCall("QueryPerformanceCounter", "Int64*", &f := 0), 10000000) ; large number to break walk loop
	
	static strip := 0
	if !strip || strip.width != windowWidth
		strip := MovespeedCaptureStrip(windowWidth)
	dc := GetDC()
	try copied := dc && BitBlt(strip.dc, 0, 0, strip.width, 30, dc, windowX, windowY+offsetY+48)
	finally {
		if dc
			ReleaseDC(dc)
	}
	if copied {
		DllCall("gdi32\GdiFlush")
		v := ReadMovespeedPixels(strip.bits, strip.width*4, strip.width, 30, hasteCap)
	} else
		v := GetBuffedMovespeed(0, 0, 0, 0, 0, 0, hasteCap)

	return (DllCall("QueryPerformanceCounter", "Int64*", &f := 0), v)
}

class MovespeedCaptureStrip {
	__New(width) {
		this.width := width
		this.dc := CreateCompatibleDC()
		this.bitmap := this.dc ? CreateDIBSection(width, -30, this.dc, 32, &bits := 0) : 0
		this.bits := this.bitmap ? bits : 0
		this.previous := this.bitmap ? SelectObject(this.dc, this.bitmap) : 0
		if !this.previous
			throw Error("Could not allocate movement HUD capture")
	}

	__Delete() {
		if this.previous
			SelectObject(this.dc, this.previous)
		if this.bitmap
			DeleteObject(this.bitmap)
		if this.dc
			DeleteDC(this.dc)
	}
}

ReadMovespeedPixels(scan, stride, width, height, hasteCap)
{
	global buff_characters

	; find haste buffs (haste, coconut haste)
	x := 0
	haste := 0 ; initially haste is number of hastes found (since haste = coconut haste icon)
	Loop 3 ; melody, haste, coconut haste
	{
		if (FindMovespeedBuff(scan, stride, width, height, "Haste", &x, &y, x, 14, , , 0, 6) != 0)
			break ; no possibility of haste
				
		if (FindMovespeedBuff(scan, stride, width, height, "Melody", , , x+2, , x+Max(16, 2*y-24), y, 12) != 0)
		{
			haste++ ; not melody, so haste
			if (haste = 1)
				x1 := x, y1 := y ; normal haste is always leftmost image
		}
		
		x += 2*y-14 ; skip this buff on next search
	}
	
	; analyse haste stacks (haste: 0=none, 1=haste, 2=haste+coconut)
	coconut_haste := (haste = 2) ? 1 : 0
	if haste
		haste := ReadHasteStacksPixels(scan, stride, width, height, x1, y1, buff_characters)
	
	; find other movespeed affecting buffs (haste+, bear, oil, super smoothie)
	haste_plus := (FindMovespeedBuff(scan, stride, width, height, "HastePlus", , , , 25, , 27, 0, 2) = 0) ; SearchDirection 2 is faster for on/off
	oil := (FindMovespeedBuff(scan, stride, width, height, "Oil", , , , 25, , 27, 4, 2) = 0)
	smoothie := (FindMovespeedBuff(scan, stride, width, height, "Smoothie", , , , 25, , 27, 4, 2) = 0)
	bear := 0
	for v in ["Brown","Black","Panda","Polar","Gummy","Science","Mother"]
	{
		if (FindMovespeedBuff(scan, stride, width, height, "Bear" v, , , , 25, , 27, 8, 2) = 0)
		{
			bear := 1
			break
		}
	}
	speed := GetBuffedMovespeed(haste, coconut_haste, bear, haste_plus, oil, smoothie, hasteCap)
	static desktop := EnvGet("SWARM_DESKTOP_DIR"), publishAfter := 0
	if desktop && A_TickCount >= publishAfter {
		publishAfter := A_TickCount + 3000
		try {
			stream := FileOpen(desktop "\speed.txt","w","UTF-8-RAW")
			try stream.Write(haste "," Round(speed,2))
			finally stream.Close()
		}
	}
	return speed
}

GetBuffedMovespeed(haste, coconut_haste, bear, haste_plus, oil, smoothie, hasteCap)
{
	global hasty_guard, gifted_hasty, base_movespeed
	return ((base_movespeed + (coconut_haste ? 10 : 0) + (bear ? 4 : 0)) * (hasty_guard ? 1.1 : 1) * (gifted_hasty ? 1.15 : 1) * (1 + max(0, haste-hasteCap)*0.1) * (haste_plus ? 2 : 1) * (oil ? 1.2 : 1) * (smoothie ? 1.25 : 1))
}

FindMovespeedBuff(scan, stride, width, height, name, &x := 0, &y := 0,
	left := 0, top := 0, right := 0, bottom := 0, variation := 0, direction := 1)
{
	global bitmaps
	static templates := Map()
	if !templates.Has(name)
		templates[name] := CopySearchBitmap(bitmaps["pBM" name])
	template := templates[name]
	right := (right ? right : width) - template.width + 1
	bottom := (bottom ? bottom : height) - template.height + 1
	return Gdip_LockedBitsSearch(stride, scan, width, height, template.width*4, template.pixels.Ptr,
		template.width, template.height, &x, &y, left, top, right, bottom, variation, direction)
}
