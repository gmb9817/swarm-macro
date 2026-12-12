; Current English planter labels and enemy health bars share the same fill.
PlanterBarShape(frame, x, y, &bounds?, boss := false) {
	bounds := 0
	if !frame.data || x < 0 || y < 0 || x >= frame.width || y >= frame.height
		return 0
	; A close Commando Chick can fill a third of the viewport.
	maxWidth := boss ? Max(480,frame.width//2) : 320
	maxHeight := boss ? Max(80,frame.height//6) : 45
	left := x, right := x, top := y, bottom := y
	while left > 0 && x-left < maxWidth && BarPixel(left-1,y)
		left--
	while right+1 < frame.width && right-left < maxWidth && BarPixel(right+1,y)
		right++
	w := right-left+1
	if w < (boss ? 44 : 55) || w > maxWidth
		return 0
	while top > 0 && y-top < maxHeight && BarPixel(left,top-1)
		top--
	while bottom+1 < frame.height && bottom-top < maxHeight && BarPixel(left,bottom+1)
		bottom++
	h := bottom-top+1
	if h < (boss ? 6 : 9) || h > maxHeight || w/h < 4.8 || w/h > 10
		return 0
	bounds := {x:left,y:top,w:w,h:h}
	; HP numbers occupy the middle of a bar. A planter name spans both sides.
	start := right, finish := left, white := 0
	loop w {
		px := left+A_Index-1
		loop h-2 {
			c := NumGet(frame.scan,(top+A_Index)*frame.stride+px*4,"UInt")
			r := (c>>16)&255, g := (c>>8)&255, b := c&255
			if Min(r,g,b) >= 140 && Max(r,g,b)-Min(r,g,b) < 55 {
				white++, start := Min(start,px), finish := px
				break
			}
		}
	}
	return white >= w*0.15 && finish-start >= w*0.49 ? bounds : 0

	BarPixel(px,py) {
		color := NumGet(frame.scan,py*frame.stride+px*4,"UInt") & 0xffffff
		return color = 0x1fe744 || color = 0x6b131a || color = 0x86d570 || color = 0x567848
	}
}

PlanterPercent(text, expected) {
	name := StrLower(RegExReplace(expected,"[^a-zA-Z]",""))
	label := StrLower(RegExReplace(text,"\s+",""))
	label := RegExReplace(label,"p[i1]anter","planter")
	if !name || !RegExMatch(label,"^" name "\(?([0-9]{1,3}(?:[.,][0-9]{1,2})?)%\)?$",&m)
		return 0
	value := Number(StrReplace(m[1],",","."))
	return value > 0 && value <= 100 ? value/100 : 0
}

PlanterPromptMatches(bitmap, expected, offset := 22) {
	w := Gdip_GetImageWidth(bitmap), h := Gdip_GetImageHeight(bitmap)
	if w < 400 || h < offset+104
		return false
	crop := Gdip_CloneBitmapArea(bitmap,w//2-105,offset+36,283,65)
	if !crop
		return false
	big := 0
	try {
		big := Gdip_ResizeBitmap(crop,566,130,7)
		if !big
			return false
		prompt := StrLower(RegExReplace(nm_QuestOcrText(big,true),"[^a-zA-Z1]",""))
		prompt := RegExReplace(prompt,"p[i1]anter","planter")
		return prompt = "harvestthe" StrLower(RegExReplace(expected,"[^a-zA-Z]",""))
	} finally {
		if big
			Gdip_DisposeImage(big)
		Gdip_DisposeImage(crop)
	}
}

PlanterReadFrame(bitmap, expected, offset := 22) {
	static needles := []
	if !needles.Length {
		for color in [0xff1fe744,0xff6b131a,0xff86d570,0xff567848] {
			mask := Gdip_CreateBitmap(5,2), g := Gdip_GraphicsFromImage(mask)
			Gdip_GraphicsClear(g,color)
			Gdip_DeleteGraphics(g)
			needles.Push(mask)
		}
	}
	frame := GdipSearchFrame(bitmap), regions := [], seen := Map()
	try {
		if !frame.data
			return 0
		for needle in needles {
			pending := [[0,0,frame.width,frame.height]]
			loop 24 {
				if !pending.Length
					break
				box := pending.Pop()
				if Gdip_ImageSearch(frame,needle,&pos,box[1],box[2],box[3],box[4]) <= 0
					continue
				xy := StrSplit(pos,","), x := Number(xy[1]), y := Number(xy[2])
				bar := PlanterBarShape(frame,x,y,&bounds)
				; Exclude a whole HP bar while keeping other labels on that same row searchable.
				nextY := bounds ? bounds.y+bounds.h : y+2
				if nextY < box[4]
					pending.Push([box[1],nextY,box[3],box[4]])
				if bounds && bounds.x+bounds.w < box[3]
					pending.Push([bounds.x+bounds.w,y,box[3],Min(nextY,box[4])])
				if !bar
					continue
				key := bar.x "|" bar.y
				if !seen.Has(key)
					regions.Push(bar), seen[key] := true
			}
		}
	} finally frame.Close()
	for bar in regions {
		crop := Gdip_CloneBitmapArea(bitmap,bar.x,bar.y,bar.w,bar.h)
		if !crop
			continue
		try {
			for scale in [4,5] {
				large := Gdip_ResizeBitmap(crop,bar.w*scale,bar.h*scale,7)
				if !large
					continue
				try {
					value := PlanterPercent(nm_QuestOcrText(large,true),expected)
					if value
						return value
				} finally Gdip_DisposeImage(large)
			}
		} finally Gdip_DisposeImage(crop)
	}
	; Small labels can become illegible at an oblique angle. Only infer a
	; full bar with one candidate and a matching, independent harvest prompt.
	if regions.Length = 1 && regions[1].h <= 18 {
		bar := regions[1], x := bar.x+bar.w-1
		for y in [bar.y,bar.y+bar.h//2,bar.y+bar.h-1] {
			if (Gdip_GetPixel(bitmap,x,y) & 0xffffff) != 0x1fe744
				return 0
		}
		if PlanterPromptMatches(bitmap,expected,offset)
			return 1
	}
	return 0
}

; HP and planter labels use the same red/green fill. Look for a separate
; outlined enemy name above long labels, which may contain eight HP digits.
BossNameAbove(frame, bar) {
	if bar.y < bar.h
		return false
	hits := 0
	loop bar.w {
		x := bar.x+A_Index-1, dark := false, bright := false
		loop bar.h {
			c := NumGet(frame.scan,(bar.y-A_Index)*frame.stride+x*4,"UInt")
			r := (c>>16)&255, g := (c>>8)&255, b := c&255
			if Max(r,g,b) < 102
				dark := true
			if Min(r,g,b) > 125 && Max(r,g,b)-Min(r,g,b) < 60
				bright := true
		}
		if dark && bright && ++hits >= bar.w*0.12
			return true
	}
	return false
}

BossHealthBars(bitmap) {
	static masks := []
	if !masks.Length {
		for color in [0xff1fe744,0xff6b131a] {
			mask := Gdip_CreateBitmap(16,1), g := Gdip_GraphicsFromImage(mask)
			Gdip_GraphicsClear(g,color), Gdip_DeleteGraphics(g)
			masks.Push(mask)
		}
	}
	bars := [], frame := GdipSearchFrame(bitmap)
	try {
		if !frame.data
			return bars
		pending := [[0,0,frame.width,frame.height]]
		loop 48 {
			if !pending.Length
				break
			box := pending.Pop(), left := box[1], top := box[2], right := box[3], bottom := box[4]
			first := 0
			for mask in masks {
				if Gdip_ImageSearch(frame,mask,&pos,left,top,right,bottom) <= 0
					continue
				xy := StrSplit(pos,",")
				if !first || Number(xy[2]) < first.y
					first := {x:Number(xy[1]),y:Number(xy[2])}
			}
			if !first
				continue
			x := first.x, y := first.y
			longText := PlanterBarShape(frame,x,y,&bar,true)
			next := bar ? Max(y+1,bar.y+bar.h) : y+1
			if next < bottom
				pending.Push([left,next,right,bottom])
			if !bar
				continue
			if bar.x-left >= 44
				pending.Push([left,y,bar.x,Min(next,bottom)])
			if right-bar.x-bar.w >= 44
				pending.Push([bar.x+bar.w,y,right,Min(next,bottom)])
			if bar.x <= 0 || bar.x+bar.w >= frame.width || bar.y <= 0 || bar.y+bar.h >= frame.height
				continue
			if longText && !BossNameAbove(frame,bar)
				continue
			green := 0, red := 0
			loop bar.w {
				c := NumGet(frame.scan,bar.y*frame.stride+(bar.x+A_Index-1)*4,"UInt") & 0xffffff
				if c = 0x1fe744 && !red
					green++
				else if c = 0x6b131a
					red++
				else
					break
			}
			if green+red = bar.w
				bars.Push(Round(100*green/bar.w,2))
		}
		return bars
	} finally frame.Close()
}
