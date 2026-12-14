; Goal measurements use read-only crops of the inventory. A missing row is
; unknown, not a zero balance. Never click an item to learn its quantity.
GoalCropText(img,x,y,w,h,scale,quantity:=false) {
	crop:=Gdip_CloneBitmapArea(img,x,y,w,h)
	if !crop
		return ""
	big:=0
	try {
		if quantity {
			if Gdip_LockBits(crop,0,0,w,h,&stride:=0,&scan:=0,&data:=0,3)
				return ""
			try {
				loop h {
					row:=(A_Index-1)*stride
					loop w {
						k:=row+(A_Index-1)*4,c:=NumGet(scan,k,"UInt")
						r:=(c>>16)&255,g:=(c>>8)&255,b:=c&255
						NumPut("UInt",Min(r,g,b)>164 && Abs(r-g)<8 && b>g+2 ? 0xff000000 : 0xffffffff,scan,k)
					}
				}
			} finally Gdip_UnlockBits(crop,&data)
		}
		big:=Gdip_ResizeBitmap(crop,w*scale,h*scale,7)
		return big ? Trim(nm_QuestOcrText(big,true)) : ""
	} finally {
		if big
			Gdip_DisposeImage(big)
		Gdip_DisposeImage(crop)
	}
}

GoalItemKey(text) {
	text:=StrLower(RegExReplace(text,"\s+",""))
	return StrReplace(StrReplace(StrReplace(text,"i","l"),"0","o"),"e99","egg")
}

GoalQuantity(text) {
	if !RegExMatch(Trim(text),"i)^[x×]\s*([0-9IlO]{1,8})$",&m)
		return -1
	value:=RegExReplace(RegExReplace(m[1],"[Il]","1"),"[Oo]","0")
	return Integer(value)
}

GoalInventoryRows(img) {
	frame:=GdipSearchFrame(img),rows:=[]
	try {
		if !frame.data || frame.width<306
			return rows
		start:=-1
		loop frame.height {
			y:=A_Index-1,hits:=0
			loop 21 {
				c:=NumGet(frame.scan,frame.stride*y+(98+A_Index*9)*4,"UInt")
				r:=(c>>16)&255,g:=(c>>8)&255,b:=c&255
				hits+=r>=241 && g>=244 && b>=243 && Abs(g-b)<12
			}
			if hits>=7 {
				if start<0
					start:=y
			} else if start>=0 {
				if y-start>=25 && y-start<=34 && start+80<=frame.height
					rows.Push(start)
				start:=-1
			}
		}
		return rows
	} finally frame.Close()
}

GoalReadPage(img,wanted) {
	page:=Map()
	for y in GoalInventoryRows(img) {
		name:=GoalItemKey(GoalCropText(img,96,y,210,32,2))
		if !name && wanted.Has("oll") {
			desc:=GoalItemKey(GoalCropText(img,96,y+32,210,44,2))
			if InStr(desc,"beeandplayermovespeed")
				name:="oll"
		}
		if !wanted.Has(name)
			continue
		n:=GoalQuantity(GoalCropText(img,35,y+48,61,32,5,true))
		if n>=0
			page[wanted[name]]:=n
	}
	return page
}

; Remember only a scroll position. Quantities always come from two
; fresh matching reads. A shifted row falls back to the ordinary full scan.
GoalInventoryStops(wanted,hints,viewport) {
	stops:=[]
	for key,item in wanted {
		index:=hints.Get(viewport "|" key,-1)
		if index<0 || index>=32 {
			stops:=[]
			break
		}
		stops.Push(index)
	}
	plan:=[]
	loop 32 {
		index:=A_Index-1
		for stopAt in stops {
			if stopAt=index {
				plan.Push(index)
				break
			}
		}
	}
	loop 32
		plan.Push(A_Index-1)
	return plan
}

GoalScanInventory(items) {
	global GoalInventoryWindow
	static hints:=Map()
	global windowX,windowY,windowWidth,windowHeight
	wanted:=Map(), result:=Map()
	for item in items
		if item!="Honey"
			wanted[GoalItemKey(item)]:=item
	if !wanted.Count
		return result
	hwnd:=GetRobloxHWND()
	if !hwnd || !WinActive("ahk_id " hwnd) || !nm_OpenMenu("itemmenu")
		return result
	GoalInventoryWindow:=hwnd
	try {
		offset:=GetYOffset(hwnd)
		if !GetRobloxClientPos(hwnd)
			return result
		; Wait for the inventory panel to finish sliding over the world.
		Sleep 240
		if !WinActive("ahk_id " hwnd)
			return result
		MouseMove windowX+55,windowY+offset+205
		viewport:=windowWidth "x" windowHeight
		current:=-1
		for index in GoalInventoryStops(wanted,hints,viewport) {
			if !WinActive("ahk_id " hwnd) || !GetRobloxClientPos(hwnd) || viewport!=(windowWidth "x" windowHeight)
				break
			if current<0 || index<=current {
				SendEvent "{WheelUp 65}"
				current:=0
				if index
					Sleep 180
			}
			if !WinActive("ahk_id " hwnd)
				break
			if index>current
				SendEvent "{WheelDown " (2*(index-current)) "}"
			current:=index
			Sleep 380
			first:=Capture()
			if !first
				break
			try page:=GoalReadPage(first,wanted)
			finally Gdip_DisposeImage(first)
			if page.Count {
				Sleep 110
				second:=Capture()
				if !second
					break
				try again:=GoalReadPage(second,wanted)
				finally Gdip_DisposeImage(second)
				for item,count in page {
					if again.Get(item,-1)=count {
						result[item]:=count
						key:=GoalItemKey(item)
						hints[viewport "|" key]:=index
						wanted.Delete(key)
					}
				}
			}
			if !wanted.Count || !WinActive("ahk_id " hwnd)
				break
		}
	} finally {
		GoalInventoryWindow:=0
		if WinActive("ahk_id " hwnd)
			nm_OpenMenu()
	}
	return result

	Capture(){
		if !WinActive("ahk_id " hwnd) || !GetRobloxClientPos(hwnd) || windowHeight<510 || windowWidth<600
			return 0
		return Gdip_BitmapFromScreen(windowX "|" windowY+offset+150 "|306|" windowHeight-offset-150)
	}
}
