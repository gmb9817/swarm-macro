; A click-through, non-activating view of the gather worker's actual decisions.
class FieldOverlay {
	__New(hwnd,profile) {
		this.game:=hwnd, this.profile:=profile
		this.layer:=Gui("-Caption +AlwaysOnTop +ToolWindow -DPIScale +E0x08080020","Swarm · Tracking")
		this.dc:=CreateCompatibleDC()
		this.bitmap:=CreateDIBSection(profile.width,-profile.height,this.dc)
		this.original:=SelectObject(this.dc,this.bitmap)
		this.g:=Gdip_GraphicsFromHDC(this.dc)
		Gdip_SetSmoothingMode(this.g,4)
		this.border:=Gdip_CreatePen(0xad61dfc9,2)
		this.seen:=Gdip_CreatePen(0xbd83d1ff,1.5)
		this.focus:=Gdip_CreatePen(0xffffcb45,3)
		this.shadow:=Gdip_CreatePen(0x96252015,5)
		this.visible:=false,this.last:=0
		this.watcher:=ObjBindMethod(this,"CheckVisibility")
		SetTimer this.watcher,150
		OnExit(ObjBindMethod(this,"Finish"),-1)
	}
	CheckVisibility() {
		if this.visible && (!WinActive("ahk_id " this.game) || A_TickCount-this.last>850) {
			this.layer.Hide()
			this.visible:=false
		}
	}
	Pixel(x,y) {
		p:=this.profile
		if p.groundOrigin
			return GroundTileToPixel(p.projection,p.groundOrigin.x+x,p.groundOrigin.y+y)
		return {x:p.footX+p.xx*x+p.yx*y,y:p.footY+p.xy*x+p.yy*y}
	}
	Draw(position,candidates,selected:=0,margin:=0,home:=false) {
		global windowX,windowY,windowWidth,windowHeight
		p:=this.profile
		if !WinActive("ahk_id " this.game) || !GetRobloxClientPos(this.game) || p.width!=windowWidth || p.height!=windowHeight
			return
		this.last:=A_TickCount
		Gdip_GraphicsClear(this.g,0)
		inset:=margin+.35
		left:=p.left+inset-position[1],right:=p.right-inset-position[1]
		back:=p.back+inset-position[2],front:=p.front-inset-position[2]
		previous:=0
		for pt in [[left,back],[right,back],[right,front],[left,front],[left,back]] {
			point:=this.Pixel(pt*)
			if previous && point
				Gdip_DrawLine(this.g,this.border,previous.x,previous.y,point.x,point.y)
			previous:=point
		}
		for disc in candidates {
			r:=disc.HasOwnProp("height") ? Max(8,disc.height*.55) : 12
			Gdip_DrawEllipse(this.g,this.seen,disc.x-r,disc.y-r,r*2,r*2)
		}
		if selected || home {
			t:=home ? this.Pixel(-position[1],-position[2]) : selected.token
			if t {
				r:=home ? 9 : (t.HasOwnProp("height") ? Max(10,t.height*.6) : 14)
				for pen in [this.shadow,this.focus] {
					Gdip_DrawLine(this.g,pen,p.footX,p.footY,t.x,t.y)
					Gdip_DrawEllipse(this.g,pen,t.x-r,t.y-r,r*2,r*2)
				}
			}
		}
		if !this.visible {
			this.layer.Show("NA x" windowX " y" windowY " w" p.width " h" p.height)
			this.visible:=true
		}
		if !UpdateLayeredWindow(this.layer.Hwnd,this.dc,windowX,windowY,p.width,p.height)
			this.layer.Hide(),this.visible:=false
	}
	Finish(*) {
		SetTimer this.watcher,0
		this.layer.Destroy()
		for pen in [this.border,this.seen,this.focus,this.shadow]
			Gdip_DeletePen(pen)
		Gdip_DeleteGraphics(this.g)
		SelectObject(this.dc,this.original)
		DeleteObject(this.bitmap)
		DeleteDC(this.dc)
	}
}
