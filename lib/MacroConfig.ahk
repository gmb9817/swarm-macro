MacroConfigIsSecret(key) {
	static keys := Map("webhook", true, "bottoken", true, "nightannouncementwebhook", true,
		"privserver", true, "fallbackserver1", true, "fallbackserver2", true, "fallbackserver3", true)
	return keys.Has(StrLower(key))
}

MacroConfigEncode(key, value) {
	if (!MacroConfigIsSecret(key) || value = "")
		return value
	return "dpapi:" MacroConfigCrypt(value, true)
}

MacroConfigDecode(key, value) {
	if MacroConfigIsSecret(key) && SubStr(value, 1, 6) = "dpapi:"
		return MacroConfigCrypt(SubStr(value, 7), false)
	return value
}

MacroConfigCrypt(value, protect) {
	if protect {
		source := Buffer(StrPut(value, "UTF-16"))
		StrPut(value, source, "UTF-16")
	} else {
		if !DllCall("Crypt32\CryptStringToBinaryW", "Str", value, "UInt", 0, "UInt", 1,
			"Ptr", 0, "UInt*", &size := 0, "Ptr", 0, "Ptr", 0)
			throw Error("Invalid protected setting")
		source := Buffer(size)
		if !DllCall("Crypt32\CryptStringToBinaryW", "Str", value, "UInt", 0, "UInt", 1,
			"Ptr", source, "UInt*", &size, "Ptr", 0, "Ptr", 0)
			throw Error("Invalid protected setting")
	}
	input := Buffer(A_PtrSize*2, 0), output := Buffer(A_PtrSize*2, 0)
	NumPut("UInt", source.Size, input, 0), NumPut("Ptr", source.Ptr, input, A_PtrSize)
	api := protect ? "Crypt32\CryptProtectData" : "Crypt32\CryptUnprotectData"
	if !DllCall(api, "Ptr", input, "Ptr", 0, "Ptr", 0, "Ptr", 0, "Ptr", 0, "UInt", 1, "Ptr", output)
		throw OSError()
	decoded := NumGet(output, A_PtrSize, "Ptr"), bytes := NumGet(output, 0, "UInt")
	try {
		if !protect
			return StrGet(decoded, bytes//2, "UTF-16")
		flags := 0x40000001
		if !DllCall("Crypt32\CryptBinaryToStringW", "Ptr", decoded, "UInt", bytes, "UInt", flags, "Ptr", 0, "UInt*", &chars := 0)
			throw OSError()
		encoded := Buffer(chars*2)
		if !DllCall("Crypt32\CryptBinaryToStringW", "Ptr", decoded, "UInt", bytes, "UInt", flags, "Ptr", encoded, "UInt*", &chars)
			throw OSError()
		return StrGet(encoded, "UTF-16")
	} finally DllCall("LocalFree", "Ptr", decoded, "Ptr")
}

MacroIniRead(path, section, key, default := "") {
	value := IniRead(path, section, key, default)
	try return MacroConfigDecode(key, value)
	catch {
		; A Windows account cannot decrypt another account's protected values.
		return default
	}
}

MacroConfigLock() {
	handle := DllCall("CreateMutexW", "Ptr", 0, "Int", false, "Str", "Local\SwarmMacroConfigWrite", "Ptr")
	if !handle
		throw OSError()
	result := DllCall("WaitForSingleObject", "Ptr", handle, "UInt", 3000, "UInt")
	if (result != 0 && result != 0x80) {
		DllCall("CloseHandle", "Ptr", handle)
		throw Error("Timed out waiting to save settings")
	}
	return handle
}

MacroConfigUnlock(handle) {
	DllCall("ReleaseMutex", "Ptr", handle)
	DllCall("CloseHandle", "Ptr", handle)
}

MacroIniWrite(value, path, section, key?) {
	lock := MacroConfigLock()
	try {
		if IsSet(key)
			IniWrite MacroConfigEncode(key, value), path, section, key
		else
			IniWrite value, path, section
	} finally MacroConfigUnlock(lock)
}

MacroIniUpdate(path, section, values) {
	lock := MacroConfigLock()
	try {
		settings := Map()
		settings.CaseSense := "Off"
		for line in StrSplit(IniRead(path, section, , ""), "`n", "`r") {
			if separator := InStr(line, "=")
				settings[SubStr(line, 1, separator-1)] := SubStr(line, separator+1)
		}
		for key, value in values
			settings[key] := MacroConfigEncode(key, value)
		serialized := ""
		for key, value in settings
			serialized .= key "=" value "`n"
		IniWrite RTrim(serialized, "`n"), path, section
	} finally MacroConfigUnlock(lock)
}
