class MacroIpc {
	static callbacks := Map()
	static pending := []
	static maxPayload := 1048576
	static envName := "SWARM_MACRO_SESSION"
	static drain := ObjBindMethod(MacroIpc, "DrainOne")

	static Start() {
		if EnvGet(this.envName) != ""
			return
		random := Buffer(32)
		if DllCall("bcrypt\BCryptGenRandom", "Ptr", 0, "Ptr", random, "UInt", random.Size, "UInt", 2)
			throw Error("Could not initialize macro communication")
		value := ""
		Loop random.Size
			value .= Format("{:02x}", NumGet(random, A_Index-1, "UChar"))
		EnvSet this.envName, value
	}

	static On(id, callback, *) {
		if !this.callbacks.Count
			OnMessage(0x4A, ObjBindMethod(this, "Receive"))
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
		if !ptr || size < 152 || size > this.maxPayload || Mod(size, 2)
			return 0
		if StrGet(ptr, 64, "UTF-16") != session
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
		if StrLen(session) != 64 || !target
			return 0
		size := 152 + (mode = 2 ? StrPut(payload, "UTF-16") : 0)
		if size > this.maxPayload
			throw Error("Macro message is too large")
		data := Buffer(size)
		StrPut(session, data, "UTF-16")
		NumPut("UInt", id, "UInt", mode, "Int64", first, "Int64", second, data, 128)
		if mode = 2
			StrPut(payload, data.Ptr+152, (size-152)//2, "UTF-16")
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
	try return MacroIpc.Send(id, 2, first, 0, payload, WinExist(title), 500)
	return 0
}
