; Uses the built-in Windows OCR API, as Natro's StatMonitor does.
nm_PolarQuestTitle(pPanel, questNames, deadline := 0) {
	for row in nm_ReadQuestHeaders(pPanel, deadline, "i)^p[o0][li1]ar\s+bear\s*[:;]?\s*(.+)$") {
		if RegExMatch(row.text, "i)^p[o0][li1]ar\s+bear\s*[:;]?\s*(.+)$", &match) {
			name := nm_NormalizeQuestName(match[1])
			for key in questNames {
				canonical := nm_NormalizeQuestName(key)
				if name = canonical || InStr(name, canonical " ") = 1
					return {key:key, y:row.y}
			}
			return {key:"", y:row.y, text:row.text}
		}
	}
	return 0
}

nm_BrownQuestTitle(pPanel, deadline := 0) {
	static headingPattern := "i)^br[o0]wn\s+bea(?:r(?:\s*[:;.]\s*|\s+)|\x{300C}\s*)([a-z0-9].*)$"
	for row in nm_ReadQuestHeaders(pPanel, deadline, headingPattern) {
		if RegExMatch(row.text, headingPattern, &match)
			return {title: Trim(match[1]), y: row.y}
	}
	return 0
}

nm_ReadQuestHeaders(pPanel, deadline := 0, stopAt := "") {
	static known := Map()
	width := Gdip_GetImageWidth(pPanel)
	height := Gdip_GetImageHeight(pPanel)
	headingHeight := 30, headingColor := 0xe5f0f7, headers := []
	if width < 10 || height <= headingHeight
		return headers
	if Gdip_LockBits(pPanel, 0, 0, width, height, &stride := 0, &scan := 0, &data := 0, 1)
		return headers
	candidates := []
	try {
		y := 1
		while y + headingHeight < height {
			x := 3*4
			if (NumGet(scan, y*stride+x, "UInt") & 0xffffff) != headingColor
				|| (NumGet(scan, (y-1)*stride+x, "UInt") & 0xffffff) = headingColor
				|| (NumGet(scan, (y+headingHeight-1)*stride+x, "UInt") & 0xffffff) != headingColor {
				y++
				continue
			}
			hash := 2166136261
			Loop 7 {
				row := (y + A_Index*4)*stride
				Loop (width-10)//3 {
					color := NumGet(scan, row+A_Index*12, "UInt")
					hash := ((hash ^ color)*16777619) & 0xffffffff
				}
			}
			candidates.Push({y:y, key:width ":" hash})
			y += headingHeight
		}
	} finally Gdip_UnlockBits(pPanel, &data)

	for row in candidates {
		if deadline && A_TickCount >= deadline
			return headers
		if known.Has(row.key) {
			title := known[row.key]
		} else {
			heading := Gdip_CloneBitmapArea(pPanel, 0, row.y, width, headingHeight)
			larger := Gdip_ResizeBitmap(heading, width*3, headingHeight*3, 7)
			try title := nm_QuestOcrText(larger)
			catch {
				continue
			} finally {
				Gdip_DisposeImage(larger)
				Gdip_DisposeImage(heading)
			}
			if known.Count >= 256
				known.Clear()
			known[row.key] := title
		}
		headers.Push({y:row.y, text:title})
		if stopAt != "" && RegExMatch(title, stopAt)
			break
	}
	return headers
}

nm_NormalizeQuestName(name) {
	; The installed OCR language can read a lowercase l as uppercase I inside a word.
	name := RegExReplace(name, "(?<=[a-z])I(?=[a-z])", "l")
	return Trim(RegExReplace(StrLower(name), "[^a-z0-9]+", " "))
}

OcrWhiteTextMask(crop,w,h,threshold:=135) {
	if Gdip_LockBits(crop,0,0,w,h,&stride:=0,&scan:=0,&data:=0,3)
		return false
	try {
		loop h {
			row:=(A_Index-1)*stride
			loop w {
				k:=row+4*(A_Index-1),c:=NumGet(scan,k,"UInt")
				r:=(c>>16)&255,g:=(c>>8)&255,b:=c&255
				isText:=Min(r,g,b)>=threshold && Max(r,g,b)-Min(r,g,b)<65
				NumPut("UInt",isText ? 0xff000000 : 0xffffffff,scan,k)
			}
		}
	} finally Gdip_UnlockBits(crop,&data)
	return true
}

nm_QuestOcrText(bitmap, allLines := false) {
	static engine := 0, decoderFactory := 0, unavailable := false
	if unavailable
		return ""
	if !engine {
		ocrFactory := 0
		try {
			ocrFactory := nm_QuestOcrFactory("Windows.Media.Ocr.OcrEngine", "{5BFFA85A-3384-3540-9940-699120D428A8}")
			decoderFactory := nm_QuestOcrFactory("Windows.Graphics.Imaging.BitmapDecoder", "{438CCB26-BCEF-4E95-BAD6-23A822E58D01}")
			ComCall(10, ocrFactory, "ptr*", &engine)
			if !engine
				throw Error("Windows OCR has no available language")
		} catch {
			unavailable := true
			if decoderFactory
				ObjRelease(decoderFactory), decoderFactory := 0
			return ""
		} finally {
			if ocrFactory
				ObjRelease(ocrFactory)
		}
	}

	hBitmap := Gdip_CreateHBITMAPFromBitmap(bitmap)
	stream := decoder := software := result := lines := line := 0
	try {
		stream := nm_QuestOcrStream(hBitmap)
		ComCall(14, decoderFactory, "ptr", stream, "ptr*", &decoder)
		nm_QuestOcrWait(&decoder)
		frame := ComObjQuery(decoder, "{FE287C9A-420C-4963-87AD-691436E08383}")
		ComCall(6, frame, "ptr*", &software)
		nm_QuestOcrWait(&software)
		ComCall(6, engine, "ptr", software, "ptr*", &result)
		nm_QuestOcrWait(&result)
		ComCall(6, result, "ptr*", &lines)
		ComCall(7, lines, "uint*", &count := 0)
		if !count
			return ""
		text := ""
		Loop (allLines ? count : 1) {
			ComCall(6, lines, "int", A_Index-1, "ptr*", &line)
			ComCall(7, line, "ptr*", &hText := 0)
			buffer := DllCall("combase\WindowsGetStringRawBuffer", "ptr", hText, "uint*", &length := 0, "ptr")
			try text .= (A_Index > 1 ? "`n" : "") StrGet(buffer, length, "UTF-16")
			finally DllCall("combase\WindowsDeleteString", "ptr", hText)
			ObjRelease(line), line := 0
		}
		return text
	} finally {
		for pointer in [line, lines, result, software, decoder, stream]
			if pointer
				ObjRelease(pointer)
		DeleteObject(hBitmap)
	}
}

nm_QuestOcrGuid(value) {
	guid := Buffer(16)
	if DllCall("ole32\CLSIDFromString", "wstr", value, "ptr", guid, "int")
		throw Error("Invalid Windows OCR interface identifier")
	return guid
}

nm_QuestOcrFactory(name, interface) {
	if DllCall("combase\WindowsCreateString", "wstr", name, "uint", StrLen(name), "ptr*", &hString := 0, "int")
		throw Error("Could not initialize Windows OCR")
	try {
		guid := nm_QuestOcrGuid(interface)
		if DllCall("combase\RoGetActivationFactory", "ptr", hString, "ptr", guid, "ptr*", &factory := 0, "int")
			throw Error("Could not initialize Windows OCR")
		return factory
	} finally DllCall("combase\WindowsDeleteString", "ptr", hString)
}

nm_QuestOcrStream(hBitmap) {
	picture := stream := 0
	try {
		if DllCall("ole32\CreateStreamOnHGlobal", "ptr", 0, "int", true, "ptr*", &stream, "int")
			throw Error("Could not open a Windows OCR image stream")
		description := Buffer(8 + A_PtrSize * 2, 0)
		NumPut("uint", description.Size, "uint", 1, "ptr", hBitmap, description)
		iid := nm_QuestOcrGuid("{7BF80980-BF32-101A-8BBB-00AA00300CAB}")
		if DllCall("oleaut32\OleCreatePictureIndirect", "ptr", description, "ptr", iid, "int", false, "ptr*", &picture, "int")
			throw Error("Could not open a Windows OCR image")
		ComCall(15, picture, "ptr", stream, "int", true, "uint*", &size := 0)
		iid := nm_QuestOcrGuid("{905A0FE1-BC53-11DF-8C49-001E4FC686DA}")
		if DllCall("shcore\CreateRandomAccessStreamOverStream", "ptr", stream, "uint", 0, "ptr", iid, "ptr*", &access := 0, "int")
			throw Error("Could not open a Windows OCR image stream")
		return access
	} finally {
		if picture
			ObjRelease(picture)
		if stream
			ObjRelease(stream)
	}
}

nm_QuestOcrWait(&operation) {
	info := ComObjQuery(operation, "{00000036-0000-0000-C000-000000000046}")
	deadline := A_TickCount + 2000
	loop {
		ComCall(7, info, "uint*", &status := 0)
		if status
			break
		if A_TickCount >= deadline
			throw Error("Windows OCR timed out")
		Sleep 10
	}
	if status != 1
		throw Error("Windows OCR failed")
	ComCall(8, operation, "ptr*", &value := 0)
	ObjRelease(operation)
	operation := value
}
