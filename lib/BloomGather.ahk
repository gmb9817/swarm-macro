; Overhead field view. Scan a coarse grid, then check the geometry of
; each patch. A loose petal is solid, while a bloom surrounds a yellow core.
BloomFind(bitmap, cx, cy, tile, color := "Pink") {
	if !(color = "Pink" || color = "Green" || color = "Red" || color = "Blue")
		return []
	frame := GdipSearchFrame(bitmap)
	try {
		if !frame.data || tile < 18
			return []
		if color = "Red"
			return RedBloomTargets(frame,cx,cy,tile)
		step := Max(3,Round(tile/10)), groups := []
		y := step
		while y < frame.height-step {
			x := step, line := frame.scan+y*frame.stride
			while x < frame.width-step {
				pixel := NumGet(line,x*4,"UInt")
				r := (pixel>>16)&255, g := (pixel>>8)&255, b := pixel&255
				if (color = "Pink" && r >= 206 && b >= 148 && r-g > 54 && b-g >= 25 && r-b >= 10 && r-b < 92)
					|| (color = "Green" && g >= 165 && g-r > 95 && g-b > 102 && Abs(r-b)<48)
					|| (color = "Blue" && b >= 98 && b > 2.85*g && b > 3.8*r) {
					group := 0
					for entry in groups {
						if y-entry.last <= tile*0.47 && x >= entry.left-tile*0.52 && x <= entry.right+tile*0.52 {
							group := entry
							break
						}
					}
					if !group {
						group := {left:x,right:x,first:y,last:y,n:0,sx:0,sy:0,bright:0}
						groups.Push(group)
					}
					group.n++, group.sx += x, group.sy += y
					group.left := Min(group.left,x), group.right := Max(group.right,x), group.last := y
					if (color = "Pink" && r >= 238 && b >= 170)
						|| (color = "Green" && g >= 206)
						|| (color = "Blue" && b >= 112 && b > 3.25*g && b > 4.25*r)
						group.bright++
				}
				x += step
			}
			y += step
		}
		hits := []
		for a in groups {
			w := a.right-a.left+step, h := a.last-a.first+step, area := a.n*step*step
			if area < 0.22*tile**2 || a.bright < 0.42*a.n || Min(w,h) < 0.60*tile
				|| Max(w,h) > 2.55*tile || a.left < step*2 || a.first < step*2
				|| a.right >= frame.width-step*2 || a.last >= frame.height-step*2
				continue
			x := Round(a.sx/a.n), y := Round(a.sy/a.n), yellow := 0, white := 0
			for dy in [-0.18,0,0.18] {
				for dx in [-0.18,0,0.18] {
					px := Round(x+dx*tile), py := Round(y+dy*tile)
					if px < 0 || py < 0 || px >= frame.width || py >= frame.height
						continue
					pixel := NumGet(frame.scan,py*frame.stride+px*4,"UInt")
					r := (pixel>>16)&255, g := (pixel>>8)&255, b := pixel&255
					if Min(r,g,b) >= 213 && Max(r,g,b)-Min(r,g,b) < 35
						white++
					if (r >= 215 && g >= 172 && ((r-b >= 72 && g-b >= 45) || (color != "Pink" && g > 229 && r-b >= 24 && g-b >= 22)))
						|| (color = "Blue" && r >= 100 && g >= 78 && r > g && g-b >= 25 && r-b > 45)
						yellow++
				}
			}
			kind := yellow >= 3 ? "bloom" : area >= 0.64*tile**2 && area >= w*h*0.42 ? "petal" : ""
			if !kind || (kind = "petal" && color = "Blue" && white >= 1)
				continue
			if color = "Blue" && !BloomOverGrass(frame,x,y,tile)
				continue
			hits.Push({kind:kind,x:x,y:y,dx:(x-cx)/tile,dy:(cy-y)/tile})
		}
		return hits
	} finally frame.Close()
}

RedBloomTargets(frame,cx,cy,tile) {
	static ring := []
	if !ring.Length {
		loop 16 {
			theta := (A_Index-1)*0.3926990817
			ring.Push([Cos(theta),Sin(theta)])
		}
	}
	hits := [], step := Max(4,Round(tile*0.12)), border := Ceil(tile*0.92)
	y := border
	while y < frame.height-border {
		x := border
		while x < frame.width-border {
			x += step
			pixel := NumGet(frame.scan,y*frame.stride+x*4,"UInt")
			r := (pixel>>16)&255, g := (pixel>>8)&255, b := pixel&255
			core := r >= 208 && g >= 166 && b >= 85 && r-b >= 60 && g-b >= 38
			if !core && !(r > 219 && g < 48 && b < 70)
				continue
			center := 0, petals := 0, sectors := 0
			for i,offset in ring {
				c := NumGet(frame.scan,Round(y+offset[2]*tile*0.18)*frame.stride+Round(x+offset[1]*tile*0.18)*4,"UInt")
				cr := (c>>16)&255, cg := (c>>8)&255, cb := c&255
				if core ? (cr >= 195 && cg >= 150 && cb >= 68 && cr-cb >= 55 && cg-cb >= 33)
					: (cr >= 195 && cg < 100 && cb < 110 && cr-cg >= 130)
					center++
				if center+16-i < 13
					break
			}
			if center < 13
				continue
			for i,offset in ring {
				c := NumGet(frame.scan,Round(y+offset[2]*tile*0.48)*frame.stride+Round(x+offset[1]*tile*0.48)*4,"UInt")
				cr := (c>>16)&255, cg := (c>>8)&255, cb := c&255
				if cr >= 190 && cr-cg >= 105 && cr-cb >= 95 && Abs(cg-cb)<40 {
					petals++
					sectors |= 1 << ((i-1)//4)
				}
			}
			if petals < (core ? 6 : 10) || (sectors & (sectors-1)) = 0 || !BloomOverGrass(frame,x,y,tile)
				continue
			for other in hits {
				if (other.x-x)**2+(other.y-y)**2 < (tile*1.1)**2
					continue 2
			}
			hits.Push({kind:core ? "bloom" : "petal",x:x,y:y,dx:(x-cx)/tile,dy:(cy-y)/tile})
		}
		y += step
	}
	return hits
}

BloomOverGrass(frame,x,y,tile) {
	; A large decorative flower on a wall can have the same solid colors.
	; Require green field samples in at least three surrounding sectors.
	sectors := 0
	for direction in [[1,0],[-1,0],[0,1],[0,-1]] {
		green := 0
		for distance in [1.05,1.30,1.55] {
			for side in [-0.50,0,0.50] {
				px := Round(x+tile*(direction[1]*distance+direction[2]*side))
				py := Round(y+tile*(direction[2]*distance+direction[1]*side))
				if px < 0 || px >= frame.width || py < 0 || py >= frame.height
					continue
				pixel := NumGet(frame.scan,py*frame.stride+px*4,"UInt")
				r := (pixel>>16)&255, g := (pixel>>8)&255, b := pixel&255
				if g > 42 && g-r > 19 && g-b > 13
					green++
			}
		}
		if green >= 2
			sectors++
	}
	return sectors >= 3
}

BloomNearest(hits, position, petalsOnly := false, bloomOnly := false) {
	best := 0, cost := 100
	for hit in hits {
		if (petalsOnly && hit.kind != "petal") || (bloomOnly && hit.kind != "bloom")
			continue
		distance := Sqrt(hit.dx**2+hit.dy**2)
		if distance > (hit.kind = "petal" ? 4.2 : 4.8)
			continue
		if (position[1]+hit.dx)**2+(position[2]+hit.dy)**2 > 5**2
			continue
		score := distance+(hit.kind = "bloom" ? 10 : 0)
		if score < cost
			best := hit, cost := score
	}
	return best
}

BloomNearby(hwnd, position, petalsOnly := false) {
	global BloomTargetColor
	if !WinActive("ahk_id " hwnd) || !GetRobloxClientPos(hwnd) || windowHeight < 600
		return 0
	tile := windowHeight*0.048
	r := Min(Round(tile*6),windowWidth//2-10,windowHeight//2-110)
	if r < 140
		return 0
	bitmap := Gdip_BitmapFromScreen((windowX+windowWidth//2-r) "|" (windowY+windowHeight//2-r) "|" 2*r "|" 2*r)
	if !bitmap
		return 0
	try return BloomNearest(BloomFind(bitmap,r,r,tile,BloomTargetColor),position,petalsOnly,
		!petalsOnly && (BloomTargetColor = "Blue" || BloomTargetColor = "Red"))
	finally Gdip_DisposeImage(bitmap)
}

BloomGo(hwnd, position, dx, dy) {
	global FwdKey, BackKey, LeftKey, RightKey
	leg := FieldDiagonalLeg(dx,dy,5)
	variance := 0
	if Abs(leg[1]) >= 0.22 {
		if !TokenWalkVector(hwnd,leg,position,&variance)
			return false
		dx -= leg[1], dy -= leg[2]
	}
	for axis,d in [dx,dy] {
		if Abs(d) >= 0.22 && !TokenWalkStep(hwnd,axis,d,position,&variance)
			return false
	}
	return true
}

BloomLeg(length) {
	global BloomTargetColor, FwdKey, BackKey, LeftKey, RightKey
	static nextScan := 0
	hwnd := GetRobloxHWND()
	if !hwnd || !WinActive("ahk_id " hwnd)
		ExitApp
	held := []
	for key in [FwdKey,BackKey,LeftKey,RightKey] {
		if GetKeyState(key)
			held.Push(key)
	}
	if !held.Length || held.Length > 2 {
		TokenGatherTrace(BloomTargetColor " scan deferred: direction unavailable.","bloom-keys",15000)
		Walk(length)
		return
	}
	while length > 0 {
		step := Min(length,3.2)
		if !Walk(step)
			ExitApp
		length -= step
		if A_TickCount < nextScan
			continue
		for key in held
			SendInput "{" key " up}"
		if !WinActive("ahk_id " hwnd)
			ExitApp
		if BloomVisit(hwnd)
			nextScan := A_TickCount+700
		if !WinActive("ahk_id " hwnd)
			ExitApp
		for key in held
			SendInput "{" key " down}"
	}
}

BloomVisit(hwnd) {
	global BloomTargetColor
	position := [0,0]
	TokenGatherTrace(BloomTargetColor " bloom scan active.","bloom-scan",30000)
	target := BloomNearby(hwnd,position)
	if target {
		; Recheck from rest so a moving camera cannot carry a stale target forward.
		Sleep 55
		second := BloomNearby(hwnd,position)
		if !second || second.kind != target.kind || (second.dx-target.dx)**2+(second.dy-target.dy)**2 > 1.25**2
			return false
		target := second
	}
	if target {
		TokenGatherTrace(BloomTargetColor " " target.kind " at " Round(target.dx,2) "," Round(target.dy,2), "bloom-target",0)
		if !BloomGo(hwnd,position,target.dx,target.dy)
			ExitApp
		if target.kind = "bloom" {
			started := A_TickCount
			while A_TickCount-started < 3400 && WinActive("ahk_id " hwnd) {
				Sleep 55
				petal := BloomNearby(hwnd,position,true)
				if !petal
					continue
				TokenGatherTrace(BloomTargetColor " petal chase " Round(petal.dx,2) "," Round(petal.dy,2),"bloom-chase",0)
				if !BloomGo(hwnd,position,petal.dx,petal.dy)
					ExitApp
				break
			}
		}
		Sleep 190
		if !BloomGo(hwnd,position,-position[1],-position[2])
			ExitApp
		return true
	}
	return false
}

BloomPatrol() {
	hwnd := GetRobloxHWND()
	started := A_TickCount
	while hwnd && WinActive("ahk_id " hwnd) && A_TickCount-started < 3000 {
		Sleep BloomVisit(hwnd) ? 700 : 180
	}
}
