#Include "data\TrustedMovement.ahk"

ReadTrustedMovement(relativePath) {
	static approved := TrustedMovementFiles()
	if !approved.Has(relativePath)
		throw Error("Unapproved movement script", -1, relativePath)

	text := FileRead(relativePath, "UTF-8")
	text := StrReplace(text, "`r`n", "`n")
	if (MovementScriptHash(text) != approved[relativePath])
		throw Error("Movement script differs from the bundled version", -1, relativePath)
	return text
}

MovementScriptHash(text) {
	static provider := 0
	if !provider && DllCall("bcrypt\BCryptOpenAlgorithmProvider", "Ptr*", &provider, "Str", "SHA256", "Ptr", 0, "UInt", 0)
		throw Error("Could not open SHA-256 provider")

	input := Buffer(StrPut(text, "UTF-8")), digest := Buffer(32)
	length := StrPut(text, input, "UTF-8") - 1
	if DllCall("bcrypt\BCryptHash", "Ptr", provider, "Ptr", 0, "UInt", 0, "Ptr", input,
		"UInt", length, "Ptr", digest, "UInt", digest.Size)
		throw Error("Could not verify movement script")

	hash := ""
	Loop digest.Size
		hash .= Format("{:02X}", NumGet(digest, A_Index-1, "UChar"))
	return hash
}
