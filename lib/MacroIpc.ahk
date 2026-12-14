class MacroIpc {
	static callbacks := Map()
	static pending := []
	static maxPayload := 1048576
	static envName := "SWARM_MACRO_SESSION"
	static drain := ObjBindMethod(MacroIpc, "DrainOne")

	static Start() {
		if !EnvGet("SWARM_IPC_CHANNEL")
			EnvSet "SWARM_IPC_CHANNEL", SubStr(this.RandomHex(), 1, 32)
		if StrLen(EnvGet(this.envName)) != 64
			EnvSet this.envName, this.RandomHex()
	}

	static RandomHex() {
		random := Buffer(32)
		if DllCall("bcrypt\BCryptGenRandom", "Ptr", 0, "Ptr", random, "UInt", random.Size, "UInt", 2)
			throw Error("Could not initialize macro communication")
		value := ""
		Loop random.Size
			value .= Format("{:02x}", NumGet(random, A_Index-1, "UChar"))
		return value
	}

	; A separate, non-secret window property routes messages only to this run.
	static Channel() {
		id := EnvGet("SWARM_IPC_CHANNEL")
		return StrLen(id) = 32 ? "Swarm.IPC.v2." id : ""
	}

	static Owns(hwnd) {
		return hwnd && (name := this.Channel()) && DllCall("GetPropW", "Ptr", hwnd, "Str", name, "Ptr")
	}

	static Find(title) {
		for hwnd in WinGetList(title)
			if this.Owns(hwnd)
				return hwnd
		return 0
	}

	static PostTo(title, id, first := 0, second := 0) {
		previous := A_DetectHiddenWindows
		DetectHiddenWindows true
		try return this.Send(id, 1, first, second, "", this.Find(title), 500)
		catch
			return 0
		finally DetectHiddenWindows previous
	}

	static On(id, callback, *) {
		if !this.callbacks.Count {
			name := this.Channel()
			if !name || !DllCall("SetPropW", "Ptr", A_ScriptHwnd, "Str", name, "Ptr", 1)
				throw Error("Could not register Swarm communication channel")
			OnMessage(0x4A, ObjBindMethod(this, "Receive"))
			OnExit((*) => (DllCall("RemovePropW", "Ptr", A_ScriptHwnd, "Str", name, "Ptr"), 0))
		}
		this.callbacks[id] := callback
	}

	static Dispatch(id, first, second, payload, deferred) {
		if !this.callbacks.Has(id)
			return 0
		callback := this.callbacks[id]
		if !deferred
			return callback.Call(first, second)
		if this.pending.Length >= 256
			return 0
		this.pending.Push([callback, first, payload = "" ? second : payload])
		SetTimer this.drain, -1
		return 1
	}

	static DrainOne() {
		if !this.pending.Length
			return
		job := this.pending.RemoveAt(1)
		try job[1].Call(job[2], job[3])
		finally {
			if this.pending.Length
				SetTimer this.drain, -1
		}
	}

	static Receive(senderHwnd, data, *) {
		session := EnvGet(this.envName)
		if !data || StrLen(session) != 64
			return 0
		size := NumGet(data, A_PtrSize, "UInt"), ptr := NumGet(data, A_PtrSize*2, "Ptr")
		if !ptr || size < 156 || size > this.maxPayload || Mod(size, 2)
			return 0
		if NumGet(ptr, 0, "UInt") != 0x53570000
			return 0
		ptr += 4, size -= 4
		if StrGet(ptr, 64, "UTF-16") !== session
			return 0
		if !senderHwnd || !DllCall("IsWindow", "Ptr", senderHwnd)
			return 0
		id := NumGet(ptr, 128, "UInt"), mode := NumGet(ptr, 132, "UInt")
		first := NumGet(ptr, 136, "Int64"), second := NumGet(ptr, 144, "Int64")
		switch mode {
			case 0, 1:
				if size = 152
					return this.Dispatch(id, first, second, "", mode = 1)
			case 2:
				if size >= 154 && NumGet(ptr, size-2, "UShort") = 0
					return this.Dispatch(id, first, 0, StrGet(ptr+152, "UTF-16"), true)
		}
		return 0
	}

	static Send(id, mode, first, second, payload, target, timeout) {
		session := EnvGet(this.envName)
		if StrLen(session) != 64 || !this.Owns(target)
			return 0
		size := 156 + (mode = 2 ? StrPut(payload, "UTF-16") : 0)
		if size > this.maxPayload
			throw Error("Macro message is too large")
		data := Buffer(size)
		; Legacy WM_COPYDATA text readers must see an empty string.
		NumPut("UInt", 0x53570000, data)
		StrPut(session, data.Ptr+4, 65, "UTF-16")
		NumPut("UInt", id, "UInt", mode, "Int64", first, "Int64", second, data, 132)
		if mode = 2
			StrPut(payload, data.Ptr+156, (size-156)//2, "UTF-16")
		copy := Buffer(A_PtrSize*3, 0)
		NumPut("UInt", size, copy, A_PtrSize)
		NumPut("Ptr", data.Ptr, copy, A_PtrSize*2)
		return SendMessage(0x4A, A_ScriptHwnd, copy, , "ahk_id " target,,,,timeout)
	}

	static Resolve(control?, title?, text?, excludeTitle?, excludeText?) {
		if IsSet(control) && control
			return ControlGetHwnd(control, title?, text?, excludeTitle?, excludeText?)
		return WinExist(title?, text?, excludeTitle?, excludeText?)
	}
}

MacroPost(id, first := 0, second := 0, control?, title?, text?, excludeTitle?, excludeText?) {
	try return MacroIpc.Send(id, 1, first, second, "", MacroIpc.Resolve(control?, title?, text?, excludeTitle?, excludeText?), 500)
	return 0
}

MacroSend(id, first := 0, second := 0, control?, title?, text?, excludeTitle?, excludeText?, timeout := 2000) {
	return MacroIpc.Send(id, 0, first, second, "", MacroIpc.Resolve(control?, title?, text?, excludeTitle?, excludeText?), timeout)
}

MacroIpcText(id, payload, title, first := 0) {
	try return MacroIpc.Send(id, 2, first, 0, payload, MacroIpc.Find(title), 500)
	return 0
}
