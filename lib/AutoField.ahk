; Local field geometry from the visible, repeating flower carpet. Never persist
; estimated boundaries: the next landing can be in another part of the field.
AutoFieldSupported(field,w,h) {
	static fields := "|Sunflower|Dandelion|Mushroom|Blue Flower|Clover|Bamboo|Spider|Strawberry|Pineapple|Stump|Cactus|Pumpkin|Rose|Pine Tree|Mountain Top|Pepper|Coconut|"
	return w>=760 && h>=550 && field!="" && InStr(fields,"|" field "|")
}

AutoFieldMeasure(bitmap,field,&detail?,reference:=0) {
	detail := "no field image"
	frame := GdipSearchFrame(bitmap)
	try {
		w:=frame.width,h:=frame.height
		if !frame.data || !AutoFieldSupported(field,w,h)
			return 0
		; Default zoom and pitch are set at the hive. Rectify the ground plane
		; before comparing flower spacing, so distant rows have equal weight.
		fx:=w/2, fy:=h*.548, sx:=h*.052, sy:=h*.024, q:=.064
		N:=144, samples:=Buffer(N*N,0), tone:=Buffer(N*N,0)
		loop N {
			j:=A_Index-1, row:=(j-N/2)/8, denom:=1+q*row
			y:=Round(fy-sy*row/denom)
			if y<145 || y>h-108
				continue
			loop N {
				i:=A_Index-1,x:=Round(fx+sx*(i-N/2)/8/denom)
				if x<3 || x>=w-3
					continue
				c:=NumGet(frame.scan,y*frame.stride+4*x,"UInt")
				r:=(c>>16)&255,g:=(c>>8)&255,b:=c&255
				; Distinguish the flower texture from soil, paths and plain grass.
				t := g>31 && g>r*1.16 && g>b*1.12 ? 1
					: g>100 && b>85 && g>r*1.2 && b>r*1.15 ? 2
					: r>48 && r>g*1.7 && r>b*1.45 ? 3
					: b>48 && b>r*1.45 && b>g*1.18 ? 4
					: Min(r,g,b)>58 && Max(r,g,b)-Min(r,g,b)<Min(60,Min(r,g,b)*.32) ? 5
					: b>145 && r>100 && b>g*1.10 && r>g*1.05 ? 6 : 0
				NumPut("UChar",t,samples,j*N+i)
				NumPut("UChar",(r+2*g+b)//4,tone,j*N+i)
			}
		}
		; Require texture and repeated foreground/background transitions in
		; each tile. Color alone cannot tell grass or a wall from flowers.
		tiles:=Map(), total:=0, sides:=[0,0,0,0]
		loop 17 {
			ty:=A_Index-9
			loop 17 {
				tx:=A_Index-9, ground:=0, bloom:=0, edges:=0, goo:=0
				loop 8 {
					idx:=(ty*8+67+A_Index)*N+tx*8+67
					loop 8 {
						k:=idx+A_Index, t:=NumGet(samples,k,"UChar")
						if !t
							continue
						if t<=2
							ground++
						else
							bloom++
						if t=2 || t=6
							goo++
						if t!=NumGet(samples,k-1,"UChar")
							edges++
						if t!=NumGet(samples,k-N,"UChar")
							edges++
					}
				}
				onField:=(ground>=9 && bloom>=3 && ground+bloom>=40 && edges>=8) || goo>=42
				if onField {
					tiles[ty*32+tx]:=true,total++
					if Abs(tx)>1 && Abs(ty)>1
						sides[1+(tx>0)+2*(ty>0)]++
				}
			}
		}
		detail:="tiles " total " q " sides[1] "/" sides[2] "/" sides[3] "/" sides[4]
		if total<36
			return 0
		blind:=0
		if Min(sides*)<3 {
			; Only while reacquiring a known field. A tree or large rose
			; may occlude a single quadrant. Do not use it for landing.
			if !reference || reference.weak || total<120
				return 0
			for index,hits in sides {
				if hits>=16
					continue
				if blind || hits>=3
					return 0
				blind:=index
			}
		}
		limits:=[]
		for direction in [-1,1,-32,32] {
			across:=Abs(direction)=1 ? 32 : 1
			last:=0,misses:=0
			loop 8 {
				dist:=A_Index, supported:=0
				loop 7
					supported+=tiles.Has(direction*dist+across*(A_Index-4))
				if supported>=3 || (supported>=2 && dist<=3)
					last:=dist,misses:=0
				else if ++misses>=2 && dist>=3
					break
			}
			limits.Push(last)
		}
		detail.=" edges " limits[1] "/" limits[2] "/" limits[3] "/" limits[4]
		if Min(limits*)<2
			return 0
		; Infer scale from the phase of repeated petal edges over visible
		; strips. Weak correlations are never used to enlarge the footprint.
		periods:=[], strength:=0,contrast:=0
		for stride in [1,N] {
			best:=0,peak:=0,trough:=1
			for lag in [4,7,8,9] {
				hit:=0,pairs:=0
				loop 62 {
					j:=10+2*A_Index
					loop 62 {
						i:=10+2*A_Index
						if Abs(i-72)<15 && Abs(j-72)<22
							continue
						idx:=j*N+i, a:=NumGet(samples,idx,"UChar"), b:=NumGet(samples,idx+stride*lag,"UChar")
						if !a || !b
							continue
						k:=idx+stride*lag
						d1:=NumGet(tone,idx,"UChar")-NumGet(tone,idx-2,"UChar")
						d2:=NumGet(tone,k,"UChar")-NumGet(tone,k-2,"UChar")
						if Abs(d1)<13 || !NumGet(samples,idx-2,"UChar") || !NumGet(samples,k-2,"UChar")
							continue
						pairs++,hit+=(d1*d2>0 && Abs(d2)>=10)
					}
				}
				score:=pairs>80 ? hit/pairs : 0
				if lag=4
					trough:=score
				else if score>peak
					peak:=score,best:=lag
			}
			detail.=" " Round(peak,2) "/" Round(trough,2) ":" best
			contrast:=Min(contrast,peak-trough)
			valid:=peak-trough>=0.035 && peak>=0.19
			if valid
				strength:=Max(strength,peak-trough)
			periods.Push(valid ? best : 0)
		}
		detail.=" pitch " periods[1] "/" periods[2]
		; Strong anti-correlation on the other axis is typical of
		; enlarged foreground objects rather than the flower grid.
		if (!periods[1] && !periods[2]) || (contrast<-.10 && strength<.10)
			return 0
		sx*=(periods[1] ? periods[1] : 8)/8,sy*=(periods[2] ? periods[2] : 8)/8
		points:=[]
		for xy in [[-2,-2],[2,-2],[2,2],[-2,2]] {
			denom:=1+q*xy[2]
			points.Push([fx+sx*xy[1]/denom,fy-sy*xy[2]/denom,xy[1],xy[2]])
		}
		projection:=BuildGroundProjection(points,w,h)
		if !projection
			return 0
		maxRange:=strength<.07 ? 2.5 : field="Stump" ? 3.35 : 6
		if blind {
			if strength<.09 || contrast<-.05 || Abs(reference.xx/sx-1)>.15 || Abs(reference.yy/sy+1)>.15
				return 0
			; Keep movement on the visible portion of the carpet.
			horizontal:=Mod(blind-1,2)+1,vertical:=blind<=2 ? 3 : 4
			limits[horizontal]:=Min(limits[horizontal],2)
			limits[vertical]:=Min(limits[vertical],2)
		}
		reuse:=strength<.07 && reference && !reference.weak && reference.width=w && reference.height=h
			&& Abs(reference.xx/sx-1)<.06 && Abs(reference.yy/sy+1)<.06
		for i,d in limits {
			cap:=maxRange
			if reuse
				cap:=Max(cap,AutoFieldStrip(tiles,[-1,1,-32,32][i]))
			limits[i]:=Min(cap,d*.84)
		}
		return {width:w,height:h,footX:fx,footY:fy,xx:sx,xy:0,yx:0,yy:-sy,det:-sx*sy,
			left:-limits[1],right:limits[2],back:-limits[3],front:limits[4],automatic:true,weak:strength<.07,tiles:tiles,
			projection:projection,groundOrigin:ProjectGroundPixel(projection,fx,fy),camera:GroundCameraPose(projection)}
	} finally frame.Close()
}

AutoFieldIntersect(a,b) {
	if !a || !b || a.width!=b.width || a.height!=b.height
		return 0
	if Abs(a.xx/b.xx-1)>.15 || Abs(a.yy/b.yy-1)>.15
		return 0
	result:=a.Clone()
	result.weak:=(a.HasOwnProp("weak") && a.weak) || (b.HasOwnProp("weak") && b.weak)
	result.left:=Max(a.left,b.left),result.right:=Min(a.right,b.right)
	result.front:=Min(a.front,b.front),result.back:=Max(a.back,b.back)
	if a.HasOwnProp("tiles") && b.HasOwnProp("tiles")
		AutoFieldClipCorners(result,a.tiles,b.tiles)
	return result
}

; Cardinal distances alone can include a diagonal drop or a large
; obstacle. Remove a corner only when neither view shows a single
; flower tile in its 3x3 neighborhood. Keep the larger remaining area.
AutoFieldClipCorners(box,first,second) {
	for sx in [-1,1] {
		for sy in [-1,1] {
			hor:=sx<0 ? "left" : "right",vert:=sy<0 ? "back" : "front"
			loop 5 {
				dx:=A_Index+1
				if dx>Abs(box.%hor%)
					break
				loop 5 {
					dy:=A_Index+1
					if dy>Abs(box.%vert%)
						break
					if dx+dy<6
						continue
					idx:=sy*dy*32+sx*dx,visible:=false
					for delta in [-33,-32,-31,-1,0,1,31,32,33] {
						if first.Has(idx+delta) || second.Has(idx+delta) {
							visible:=true
							break
						}
					}
					if visible
						continue
					lossX:=(Abs(box.%hor%)-dx+.25)*(box.front-box.back)
					lossY:=(Abs(box.%vert%)-dy+.25)*(box.right-box.left)
					if lossX<=lossY {
						box.%hor%:=sx*(dx-.25)
						break 2
					}
					box.%vert%:=sy*(dy-.25)
					break
				}
			}
		}
	}
}

AutoFieldStrip(tiles,direction) {
	; Only reuse a known scale across a continuous carpet. Missing rows
	; near the player or a corridor only one tile wide cannot extend a leg.
	across:=Abs(direction)=1 ? 32 : 1
	length:=0
	loop 5 {
		distance:=A_Index, support:=0,center:=0
		loop 7 {
			k:=A_Index-4
			if tiles.Has(direction*distance+across*k)
				support++,center+=Abs(k)<=1
		}
		if support<3 || !center
			break
		length:=distance
	}
	return .84*length
}

AutoFieldArea(box) => (box.right-box.left)*(box.front-box.back)

AutoFieldRecoveryBounds(p,fresh,pos) {
	if !fresh || p.width!=fresh.width || p.height!=fresh.height || Abs(p.xx/fresh.xx-1)>.15 || Abs(p.yy/fresh.yy-1)>.15
		return 0
	x:=pos[1],y:=pos[2]
	b:={left:Max(p.left,x+fresh.left),right:Min(p.right,x+fresh.right),
		back:Max(p.back,y+fresh.back),front:Min(p.front,y+fresh.front)}
	if Min(x-b.left,b.right-x,y-b.back,b.front-y)<.85 || b.right-b.left<3 || b.front-b.back<3
		return 0
	return b
}

AutoFieldAcquire(hwnd,field,&detail?,reference:=0) {
	global windowWidth,windowHeight,windowX,windowY
	detail:="awaiting field"
	prior:=0,backup:=0
	loop 4 {
		if !WinActive("ahk_id " hwnd) || !GetRobloxClientPos(hwnd)
			return 0
		img:=Gdip_BitmapFromScreen(windowX "|" windowY "|" windowWidth "|" windowHeight)
		if !img
			return 0
		try current:=AutoFieldMeasure(img,field,&detail,reference)
		finally Gdip_DisposeImage(img)
		if result:=AutoFieldIntersect(prior,current) {
			if !result.weak
				return result
			backup:=result
		}
		prior:=current
		if A_Index<4
			Sleep 125
	}
	return AutoFieldIntersect(backup,current)
}

; Delay movement during brief spawn effects. A dense carpet with no
; reliable pitch gets extra time, never a lower acceptance threshold.
AutoFieldLanding(hwnd,field,&detail) {
	detail:="no active game"
	deadline:=A_TickCount+8500
	loop 7 {
		if !hwnd || !WinActive("ahk_id " hwnd)
			return 0
		if ready:=AutoFieldAcquire(hwnd,field,&detail)
			return ready
		if A_TickCount>=deadline || A_Index=7
			break
		if A_Index>=2 && (!RegExMatch(detail,"^tiles (\d+)",&m) || Integer(m[1])<55)
			break
		Sleep 650
	}
	return 0
}
