class HuntTelemetry {
	__New(root, field) {
		this.field := field
		this.path := root "\settings\hunt_live.tsv"
		this.pid := DllCall("GetCurrentProcessId","UInt")
		this.started := A_TickCount
		this.lastPublish := 0
		this.raw := 0
		this.verified := 0
		this.moves := 0
		this.pursuitMoves := 0
		this.recovered := 0
		this.waits := 0
		this.phase := "starting"
		this.position := [0,0]
		this.target := 0
		this.targetAt := 0
		OnExit(ObjBindMethod(this,"Finish"))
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
		this.Publish(true)
	}
}
