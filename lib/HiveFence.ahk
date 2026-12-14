; A close picket fence has repeated vertical boards separated by gaps
; with a continuous rail directly below them. Only check after a missed hive.
HiveFenceVisible(bitmap) {
	frame := GdipSearchFrame(bitmap)
	try {
		if !frame.data || frame.width < 600 || frame.height < 400
			return false
		scale := frame.height/1009
		step := Max(2,Round(4*scale))
		y := Round(frame.height*0.22)
		while y < frame.height*0.52 {
			bars := [], start := -1
			x := Round(frame.width*0.08)
			while x < frame.width*0.94 {
				if LightBoard(x,y) {
					if start < 0
						start := x
				} else if start >= 0 {
					if x-start >= 25*scale && x-start <= 93*scale
						bars.Push((x+start)//2)
					start := -1
				}
				x += step
			}
			for index, first in bars {
				if !bars.Has(index+3)
					break
				gap := (bars[index+3]-first)/3
				if gap < 68*scale || gap > 145*scale
					continue
				ok := true
				loop 3 {
					if Abs(bars[index+A_Index]-first-A_Index*gap) > gap*0.15
						ok := false
				}
				if !ok
					continue
				for dy in [0.35,0.5,0.65,0.80] {
					rail := Round(y+dy*gap), hits := 0
					loop 13 {
						if LightBoard(Round(first+gap*(A_Index-1)/4),rail)
							hits++
					}
					if hits < 12
						continue
					; Test the second rail as well, excluding round white field effects.
					lower := Round(rail+0.97*gap), lowerHits := 0, gaps := 0
					if lower >= frame.height
						continue
					loop 13 {
						px := Round(first+gap*(A_Index-1)/4)
						if LightBoard(px,lower)
							lowerHits++
						if Mod(A_Index-1,4) = 2 && !LightBoard(px,(rail+lower)//2)
							gaps++
					}
					if lowerHits >= 11 && gaps >= 2
						return true
				}
			}
			y += step*2
		}
		return false
	} finally frame.Close()

	LightBoard(px,py) {
		c := NumGet(frame.scan,py*frame.stride+px*4,"UInt")
		r := (c>>16)&255, g := (c>>8)&255, b := c&255
		return r >= 105 && Max(r,g,b)-Min(r,g,b) <= 12
	}
}

; Past the starter shop the cyan portal is almost edge-on, with the green
; wall to its right and wooden floor in front. A front-on entrance is unsafe.
HivePortalSideView(bitmap) {
	frame:=GdipSearchFrame(bitmap)
	try {
		if !frame.data
			return false
		cx:=frame.width/2,h:=frame.height
		if h<540 || frame.width<.85*h
			return false
		green:=0,wood:=0
		loop 9 {
			y:=Round(h*(.29+.026*A_Index))
			loop 8 {
				c:=pixel(Round(cx+h*(.115+.01*A_Index)),y)
				r:=(c>>16)&255,g:=(c>>8)&255,b:=c&255
				green+=g>=39 && g>r*1.55 && r>b*1.7 && b<40
			}
			y:=Round(h*(.596+.009*A_Index))
			loop 8 {
				c:=pixel(Round(cx-h*(.08+.012*A_Index)),y)
				r:=(c>>16)&255,g:=(c>>8)&255,b:=c&255
				wood+=r>=49 && r>g*1.15 && g>b*1.18 && g>r*.55
			}
		}
		if green<51 || wood<35
			return false
		rows:=0,lo:=frame.width,hi:=0
		loop 36 {
			y:=Round(h*(.12+.007*A_Index)),seen:=false
			loop 100 {
				x:=Round(cx+h*(A_Index-50)*.003)
				c:=pixel(x,y)
				r:=(c>>16)&255,g:=(c>>8)&255,b:=c&255
				if r<65 && g>155 && b>160 && Abs(b-g)<50
					lo:=Min(lo,x),hi:=Max(hi,x),seen:=true
			}
			rows+=seen
		}
		return rows>=7 && hi-lo<h*.115
	} finally frame.Close()
	pixel(x,y) => NumGet(frame.scan,y*frame.stride+4*x,"UInt")
}

; At the inner corner of the ramp a leftward hive search presses against
; the first hive. Check for wood in front, the pad below and the shop sign
; on the right before backing out of this specific corner.
HiveRampCorner(bitmap) {
	frame:=GdipSearchFrame(bitmap)
	try {
		if !frame.data || frame.height<540 || frame.width<frame.height*1.25
			return false
		if count(.07,.65,.26,.81,"wood")<68 || count(-.33,.805,-.18,.91,"pad")<35
			return false
		if count(.28,.325,.37,.392,"sign")<33 || count(.26,.412,.35,.464,"pad")<28
			return false
		return count(.415,.61,.495,.74,"dark")>=45
	} finally frame.Close()

	count(x1,y1,x2,y2,kind) {
		n:=0
		loop 10 {
			y:=Round(frame.height*(y1+(y2-y1)*A_Index/10))
			loop 10 {
				x:=Round(frame.width/2+frame.height*(x1+(x2-x1)*A_Index/10))
				c:=NumGet(frame.scan,y*frame.stride+x*4,"UInt")
				r:=(c>>16)&255,g:=(c>>8)&255,b:=c&255
				switch kind {
					case "wood": n+=r>46 && g<r*.89 && g>r*.56 && b<g*.9 && b>g*.40
					case "pad": n+=Min(r,g,b)>175 && Max(r,g,b)-Min(r,g,b)<40
					case "sign": n+=r>140 && g>r*.43 && g<r*.88 && b<r*.4
					case "dark": n+=Max(r,g,b)<70
				}
			}
		}
		return n
	}
}

; A row of white activation pads sits below the yellow honeycombs. Read
; both sides of the player so bees crossing the center cannot steer us.
HivePadCenter(bitmap) {
	frame:=GdipSearchFrame(bitmap)
	try {
		w:=frame.width,h:=frame.height
		if !frame.data || w<1.23*h || h>750
			return 0
		rows:=[],best:=0
		loop 55 {
			y:=Round(h*(.404+A_Index*.005))
			white:=0
			loop 120 {
				x:=Round(w/2+h*(A_Index-60)*.01)
				if Abs(x-w/2)<.10*h
					continue
				c:=NumGet(frame.scan,y*frame.stride+x*4,"UInt")
				r:=(c>>16)&255,g:=(c>>8)&255,b:=c&255
				if Min(r,g,b)>188 && Max(r,g,b)-Min(r,g,b)<28
					white++
			}
			rows.Push(white)
			best:=Max(best,white)
		}
		if best<17
			return 0
		count:=0,total:=0,first:=0,last:=0
		for i,n in rows {
			if n<best*.52
				continue
			first:=first ? first : i,last:=i
			total+=n*i,count+=n
		}
		if first=1 || last=55 || last-first<8 || last-first>27 || count<best*7
			return 0
		center:=.404+.005*total/count
		; Also require a comb wall above the disks.
		hits:=0
		for dy in [.12,.16,.20] {
			y:=Round(h*(center-dy))
			loop 60 {
				x:=Round(w/2+h*(A_Index-30)*.02)
				c:=NumGet(frame.scan,y*frame.stride+x*4,"UInt")
				r:=(c>>16)&255,g:=(c>>8)&255,b:=c&255
				hits+=r>118 && g>r*.51 && b<r*.55
			}
		}
		return hits>=41 && center>=.465 && center<=.61 ? center : 0
	} finally frame.Close()
}
