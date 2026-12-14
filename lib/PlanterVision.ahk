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
	if w < 44 || w > maxWidth
		return 0
	while top > 0 && y-top < maxHeight && BarPixel(left,top-1)
		top--
	while bottom+1 < frame.height && bottom-top < maxHeight && BarPixel(left,bottom+1)
		bottom++
	h := bottom-top+1
	if h < 6 || h > maxHeight || w/h < 4.8 || w/h > 10
		return 0
	bounds := {x:left,y:top,w:w,h:h}
	if !boss && (w<55 || h<9) {
		first:=NumGet(frame.scan,top*frame.stride+left*4,"UInt")&0xffffff
		last:=NumGet(frame.scan,top*frame.stride+right*4,"UInt")&0xffffff
		return first=0x86d570 && last=0x567848 ? bounds : 0
	}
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
		prompt := PlanterLabelName(prompt)
		return prompt = "harvestthe" StrLower(RegExReplace(expected,"[^a-zA-Z]",""))
	} finally {
		if big
			Gdip_DisposeImage(big)
		Gdip_DisposeImage(crop)
	}
}

PlanterFillRatio(bitmap,bar) {
	; Partially grown planters use two dedicated greens. Require the
	; same split on both edges and never infer mature from rounded pixels.
	first:=-1
	for y in [bar.y,bar.y+bar.h-1] {
		if first>0 && bar.h<=12 {
			; Tiny text can cover the entire lower row. Require pixels
			; on both sides of the same split in the second row.
			if first<3 || bar.w-first<3
				return 0
			for dx in [-2,-1,0,1] {
				color:=Gdip_GetPixel(bitmap,bar.x+first+dx,bar.y+1)&0xffffff
				if color!=(dx<0 ? 0x86d570 : 0x567848)
					return 0
			}
			return first/bar.w
		}
		fill:=0
		loop bar.w {
			c:=Gdip_GetPixel(bitmap,bar.x+A_Index-1,y)&0xffffff
			if c=0x86d570 && fill=A_Index-1
				fill++
			else if c!=0x567848
				return 0
		}
		if fill<=0 || fill>=bar.w || (first>=0 && Abs(first-fill)>1)
			return 0
		first:=fill
	}
	return first/bar.w
}

PlanterLabelName(text) {
	label:=StrLower(RegExReplace(text,"\s+",""))
	label:=RegExReplace(label,"p[i1]anter","planter")
	return StrReplace(label,"piastic","plastic")
}

PlanterBlueClayShape(bitmap,bar) {
	; Supplemental progress estimate only. Never supplies a harvest prompt.
	cx:=bar.x+bar.w/2,base:=bar.y+bar.h
	if base+1.25*bar.w>=Gdip_GetImageHeight(bitmap)
		return false
	leaf:=0,pot:=0,band:=0
	for dy in [.22,.32,.42,.70,.81,.94,1.06,1.17] {
		for dx in [-.27,-.18,-.09,0,.09,.18,.27] {
			c:=Gdip_GetPixel(bitmap,Round(cx+dx*bar.w),Round(base+dy*bar.w))
			r:=(c>>16)&255,g:=(c>>8)&255,b:=c&255
			if dy<.5
				leaf+=g>65 && g>r*1.3 && g>b*1.15
			else if b>65 && b>g*1.5 && b>r*2 {
				pot++
				band+=b>195
			}
		}
	}
	return leaf>=12 && pot>=19 && band>=2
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
	; Other fields can appear behind the active pot. Pair the harvest
	; prompt only with a unique nearby label. Reject ambiguous overlaps.
	nearby:=[]
	for bar in regions {
		if Abs(bar.x+bar.w/2-frame.width/2)<=frame.height*.19 && bar.y>=frame.height*.20 && bar.y<=frame.height*.66
			nearby.Push(bar)
	}
	if nearby.Length=1 && nearby[1].h<=18 {
		closeBar:=nearby[1]
		if PlanterFullBar(bitmap,closeBar) && PlanterPromptMatches(bitmap,expected,offset)
			return 1
	}
	for bar in regions {
		crop := Gdip_CloneBitmapArea(bitmap,bar.x,bar.y,bar.w,bar.h)
		if !crop
			continue
		try {
			ratio:=PlanterFillRatio(bitmap,bar)
			if ratio && regions.Length=1 {
				if PlanterPromptMatches(bitmap,expected,offset)
					return ratio
				if bar.h<=12 && StrReplace(expected," ")="BlueClayPlanter" && PlanterBlueClayShape(bitmap,bar)
					return ratio
			}
			if bar.h<9
				continue
			; Keep an unmodified reading before thresholding: on small
			; labels the antialiased lettering may be the only readable one.
			for scale in (ratio ? [4,3,4,5] : [4,5]) {
				if ratio && A_Index=2 && !OcrWhiteTextMask(crop,bar.w,bar.h)
					break
				large := Gdip_ResizeBitmap(crop,bar.w*scale,bar.h*scale,7)
				if !large
					continue
				try {
					text:=PlanterLabelName(nm_QuestOcrText(large,true))
					value:=PlanterPercent(text,expected)
					if !value && ratio && StrReplace(expected," ")="CandyPlanter" {
						repaired:=RegExReplace(text,"^can[öå]yplanter","candyplanter")
						value:=PlanterPercent(repaired,expected)
					}
					if value && (!ratio || (value<1 && Abs(value-ratio)<=.015))
						return value
					if ratio && RegExMatch(text,"^" StrLower(RegExReplace(expected,"[^a-zA-Z]","")) "(?:[^a-z]|$)")
						return ratio
				} finally Gdip_DisposeImage(large)
			}
		} finally Gdip_DisposeImage(crop)
	}
	return 0
}

PlanterFullBar(bitmap,bar) {
	for x in [bar.x,bar.x+bar.w-1] {
		for y in [bar.y,bar.y+bar.h//2,bar.y+bar.h-1]
			if (Gdip_GetPixel(bitmap,x,y)&0xffffff)!=0x1fe744
				return false
	}
	loop bar.w
		if (Gdip_GetPixel(bitmap,bar.x+A_Index-1,bar.y)&0xffffff)!=0x1fe744
			return false
	return true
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

BossHealthBars(bitmap,&positions?) {
	positions:=[]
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
				bars.Push(Round(100*green/bar.w,2)),positions.Push([bar.x,bar.y])
		}
		return bars
	} finally frame.Close()
}

; Translucent Coconut health bars shift by several RGB levels across a
; single row. Check both ends and the overlaid HP label at projected scale.
CoconutBarVisible(bitmap) {
	frame:=GdipSearchFrame(bitmap)
	try {
		if !frame.data
			return false
		w:=frame.width,h:=frame.height
		y:=Max(80,Round(h*.08))
		while y<h*.77 {
			x:=0,line:=frame.scan+y*frame.stride
			while x<w-32 {
				if !Green(NumGet(line,x*4,"UInt")) {
					x+=5
					continue
				}
				left:=x
				while left>0 && Green(NumGet(line,(left-1)*4,"UInt"))
					left--
				right:=x
				while right+1<w && Bar(NumGet(line,(right+1)*4,"UInt"))
					right++
				x:=right+1,width:=right-left+1
				if width<36 || width>Min(w*.63,500)
					continue
				height:=0
				while height<Min(h-y,90) && Bar(NumGet(line+height*frame.stride,(left+1)*4,"UInt"))
					height++
				if height<5 || width/height<4.6 || width/height>10
					continue
				text:=0,edges:=0
				loop height {
					row:=line+(A_Index-1)*frame.stride
					if Bar(NumGet(row,(right-1)*4,"UInt"))
						edges++
					loop 12 {
						c:=NumGet(row,4*(left+Round(width*(.16+.05*A_Index))),"UInt")
						r:=(c>>16)&255,g:=(c>>8)&255,b:=c&255
						text+=Min(r,g,b)>110 && Max(r,g,b)-Min(r,g,b)<68
					}
				}
				if edges<height*.75 || text<height*.7 || y<height*2
					continue
				; The brown timer strip is just above the crab's health
				; bar. Ordinary field enemies have no matching strip.
				timerRows:=0
				for dy in [.65,.85,1,1.2,1.4] {
					row:=frame.scan+(y-Round(height*dy))*frame.stride
					hits:=0
					for f in [.03,.06,.09,.12,.88,.91,.94,.97] {
						c:=NumGet(row,4*(left+Round((width-1)*f)),"UInt")
						r:=(c>>16)&255,g:=(c>>8)&255,b:=c&255
						hits+=r>92 && r<210 && g>r*.50 && g<r*.94 && b<g*.9 && b>g*.38
					}
					if hits>=5
						timerRows++
				}
				if timerRows>=2
					return true
			}
			y++
		}
		return false
	} finally frame.Close()

	Green(c) => ((c>>8)&255)>=208 && ((c>>16)&255)<=57 && (c&255)>=48 && (c&255)<=96
	Bar(c) => Green(c) || (((c>>16)&255)>=89 && ((c>>16)&255)<=131 && ((c>>8)&255)<42 && (c&255)<50)
}

CoconutEyesVisible(bitmap) {
	frame:=GdipSearchFrame(bitmap)
	try {
		if !frame.data
			return false
		w:=frame.width,h:=frame.height
		step:=Max(2,Round(h/300)), minW:=Max(6,Round(h*.009)), y:=Round(h*.13)
		while y<h*.65 {
			spans:=[],line:=frame.scan+y*frame.stride,x:=0
			while x<w {
				if !Red(NumGet(line,x*4,"UInt")) {
					x+=step
					continue
				}
				start:=x
				while x<w && Red(NumGet(line,x*4,"UInt"))
					x+=step
				len:=x-start
				if len<minW || len>h*.12
					continue
				mid:=start+len//2,depth:=0
				for sign in [-1,1] {
					py:=y+step*sign
					while py>0 && py<h && Abs(py-y)<len*4 && Red(NumGet(frame.scan+py*frame.stride,mid*4,"UInt"))
						depth+=step,py+=step*sign
				}
				if depth<len*.85 || depth>len*4.6
					continue
				for prev in spans {
					gap:=mid-prev.mid
					if gap>=1.35*Min(len,prev.len) && gap<=3.9*Max(len,prev.len)
						&& Min(prev.depth,depth)>=Max(depth,prev.depth)*.44 && Min(len,prev.len)>=Max(len,prev.len)*.45
						return true
				}
				spans.Push({mid:mid,depth:depth,len:len})
			}
			y+=step*2
		}
		return false
	} finally frame.Close()

	Red(c) => ((c>>16)&255)>225 && ((c>>8)&255)<16 && (c&255)<25
}
