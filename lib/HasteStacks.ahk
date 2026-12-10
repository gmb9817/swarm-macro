ReadHasteStacks(pBitmap, iconX, iconY, digits, stripOffset := 0)
{
	Gdip_GetImageDimensions(pBitmap, &width, &height)
	if (!width || !height || Gdip_LockBits(pBitmap, 0, 0, width, height, &stride := 0, &scan := 0, &data := 0, 1))
		return 1
	try return ReadHasteStacksPixels(scan, stride, width, height, iconX, iconY, digits, stripOffset)
	finally Gdip_UnlockBits(pBitmap, &data)
}

ReadHasteStacksPixels(scan, stride, frameWidth, frameHeight, iconX, iconY, digits, stripOffset := 0)
{
	static glyphs := BuildHasteGlyphs(digits)

	; Stat Monitor captures 18 more rows above the movement HUD strip.
	iconRight := iconX + 2*(iconY - stripOffset)
	left := Max(0, iconRight - 44), top := Max(stripOffset, iconY - 18)
	width := Min(frameWidth, iconRight - 11) - left
	height := Min(frameHeight, iconY + 1) - top
	if (width < 1 || height < 1)
		return 1
	scan += top*stride + left*4

	Loop 9 {
		digit := 10 - A_Index
		glyph := glyphs[digit]
		lastX := Min(width, iconRight - 14 - left) - glyph.width + 1
		lastY := Min(height, iconY - 1 - top) - glyph.height + 1
		if (lastX > 0 && lastY > 0 && Gdip_LockedBitsSearch(stride, scan, width, height,
			glyph.width*4, glyph.exact.Ptr, glyph.width, glyph.height,
			, , 0, 0, lastX, lastY, 0, 1) = 0)
			return digit = 1 ? 10 : digit
	}

	; Search the area to the right of the multiplier sign for antialiased strokes.
	firstX := Max(0, iconRight - 30 - left), firstY := Max(0, iconY - 16 - top)
	bestDigit := 1, bestError := 25
	Loop 8 {
		digit := A_Index + 1
		glyph := glyphs[digit]
		lastX := width - glyph.width + 1
		lastY := Min(firstY + 6, height - glyph.height + 1)
		if (lastX <= firstX || lastY <= firstY)
			continue
		if !Gdip_MultiLockedBitsSearch(stride, scan, width, height,
			glyph.width*4, glyph.white.Ptr, glyph.width, glyph.height,
			&hits := "", firstX, firstY, lastX, lastY, 24)
			continue
		for hit in StrSplit(hits, "`n") {
			coords := StrSplit(hit, ",")
			start := scan + coords[2]*stride + coords[1]*4
			error := 0, solid := 0
			for pixel in glyph.pixels {
				color := NumGet(start, pixel[2]*stride + pixel[1]*4, "UInt")
				deviation := Max(Abs(((color >> 16) & 255) - 243), Abs(((color >> 8) & 255) - 243), Abs((color & 255) - 243))
				error += deviation
				solid += deviation <= 1
			}
			; A pale part of the icon should not count as a digit.
			if (solid*2 >= glyph.pixels.Length && error/glyph.pixels.Length < bestError)
				bestDigit := digit, bestError := error/glyph.pixels.Length
		}
	}
	return bestDigit
}

BuildHasteGlyphs(digits)
{
	glyphs := Map()
	Loop 9 {
		digit := A_Index
		bitmap := digits[digit]
		glyph := CopySearchBitmap(bitmap)
		width := glyph.width, height := glyph.height
		white := Buffer(width*height*4, 0), pixels := []
		Loop height {
			row := A_Index - 1
			Loop width {
				column := A_Index - 1
				index := (row*width + column)*4
				color := NumGet(glyph.pixels, index, "UInt")
				if (color >> 24) {
					NumPut("UInt", 0xfff3f3f3, white, index)
					pixels.Push([column, row])
				}
			}
		}
		glyphs[digit] := {width: width, height: height, exact: glyph.pixels, white: white, pixels: pixels}
	}
	return glyphs
}


CopySearchBitmap(bitmap)
{
	Gdip_GetImageDimensions(bitmap, &width, &height)
	if (!width || !height || Gdip_LockBits(bitmap, 0, 0, width, height, &stride := 0, &scan := 0, &data := 0, 1))
		throw Error("Could not read HUD search template")
	rowSize := width*4
	pixels := Buffer(rowSize*height)
	try {
		Loop height {
			row := A_Index - 1
			DllCall("ntdll\RtlMoveMemory", "Ptr", pixels.Ptr + row*rowSize, "Ptr", scan + row*stride, "UPtr", rowSize)
		}
	} finally Gdip_UnlockBits(bitmap, &data)
	return {width: width, height: height, pixels: pixels}
}
