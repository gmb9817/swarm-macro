class HuntTelemetry {
	__New(root, field) {
		this.field := field
		this.directory := root "\settings"
		this.path := this.directory "\hunt_live.tsv"
		this.captureLoss := IniRead(this.directory "\nm_config.ini","Status","DebugLogEnabled","0") = "1"
		this.trustedFrame := 0
		this.failedFrame := 0
		this.pid := DllCall("GetCurrentProcessId","UInt")
		this.started := A_TickCount
		this.lastPublish := 0
		this.raw := 0
		this.debugScans:=this.captureLoss
		this.lastAudit:=0,this.samples:=0,this.counters:=Map(),this.previousFrame:=0
		this.verified := 0
		this.moves := 0
		this.pursuitMoves := 0
		this.recovered := 0
		this.waits := 0
		this.phase := "starting"
		this.position := [0,0]
		this.target := 0
		this.targetAt := 0
		; The walk worker shuts GDI+ down in its own exit handler.
		OnExit(ObjBindMethod(this,"Finish"), -1)
	}

	KeepFrame(bitmap, trusted, position) {
		if trusted {
			if this.trustedFrame
				Gdip_DisposeImage(this.trustedFrame)
			this.trustedFrame := bitmap
			this.trustedPosition := position.Clone()
		} else {
			if this.failedFrame
				Gdip_DisposeImage(this.failedFrame)
			this.failedFrame := bitmap
			this.failedPosition := position.Clone()
		}
	}

	SavePositionLoss() {
		if !this.captureLoss || !this.trustedFrame || !this.failedFrame
			return
		this.captureLoss := false
		width := Gdip_GetImageWidth(this.trustedFrame), height := Gdip_GetImageHeight(this.trustedFrame)
		if width != Gdip_GetImageWidth(this.failedFrame) || height != Gdip_GetImageHeight(this.failedFrame)
			return
		bundle := Gdip_CreateBitmap(width*2,height)
		if !bundle
			return
		graphics := 0
		try {
			graphics := Gdip_GraphicsFromImage(bundle)
			if !graphics
				return
			Gdip_DrawImage(graphics,this.trustedFrame,0,0,width,height)
			Gdip_DrawImage(graphics,this.failedFrame,width,0,width,height)
			if Gdip_SaveBitmapToFile(bundle,this.directory "\hunt-position-loss.png") != 0
				return ""
			return Format("Saved hunt-position-loss.png: verified ({:.2f}, {:.2f}), estimated ({:.2f}, {:.2f}).",
				this.trustedPosition[1],this.trustedPosition[2],this.failedPosition[1],this.failedPosition[2])
		} finally {
			if graphics
				Gdip_DeleteGraphics(graphics)
			Gdip_DisposeImage(bundle)
		}
	}

	Observe(audit,tick) {
		if !this.debugScans
			return
		this.samples++
		for key,value in audit.OwnProps()
			this.counters[key]:=this.counters.Get(key,0)+value
		if this.previousFrame && tick-this.previousFrame<=200
			this.counters["quick"]:=this.counters.Get("quick",0)+1
		this.previousFrame:=tick
		if tick-this.lastAudit<5000
			return
		this.lastAudit:=tick
		this.ReportScans()
	}

	ReportScans() {
		if !this.samples
			return
		line:=this.field " scans=" this.samples
		for key,value in this.counters
			line.=" " key "=" value
		TokenGatherTrace(line,"scan-audit",0)
	}

	Scan(raw, verified) {
		this.raw += raw
		this.verified += verified
	}

	Update(phase, position, target := 0, force := false) {
		if phase = "waiting" && this.phase != "waiting"
			this.waits++
		this.position := position.Clone()
		this.phase := phase
		if target {
			this.target := target
			this.targetAt := A_TickCount
		}
		this.Publish(force)
	}

	Publish(force := false) {
		if !force && A_TickCount-this.lastPublish < 450
			return
		this.lastPublish := A_TickCount
		values := [this.pid, this.field, this.phase, Round((A_TickCount-this.started)/1000),
			Round(this.position[1],2), Round(this.position[2],2), this.raw, this.verified, this.moves,
			this.pursuitMoves, this.recovered, this.waits]
		point := this.target
		if point
			values.Push(Round(point.x,2),Round(point.y,2),Round(point.z,2),Round((A_TickCount-this.targetAt)/1000,1))
		line := ""
		for value in values
			line .= (A_Index = 1 ? "" : Chr(9)) value
		temp := this.path "." this.pid ".tmp"
		try {
			file := FileOpen(temp,"w","UTF-8-RAW")
			try file.Write(line)
			finally file.Close()
			if !DllCall("MoveFileExW","Str",temp,"Str",this.path,"UInt",1)
				FileDelete(temp)
		}
	}

	Finish(*) {
		this.phase := "stopped"
		this.ReportScans()
		this.Publish(true)
		if this.trustedFrame
			Gdip_DisposeImage(this.trustedFrame)
		if this.failedFrame
			Gdip_DisposeImage(this.failedFrame)
		this.trustedFrame := this.failedFrame := 0
	}
}
