#Include "GroundProjection.ahk"

IsStumpHomePattern(pattern, field) => pattern = "Token" && field = "Stump"

TokenProfile(field, width, height) {
	path := TokenRoot() "\settings\token_pattern.ini"
	if !FileExist(path)
		return 0
	if IniRead(path, field, "Viewport", "") != width "x" height
		return 0
	values := StrSplit(IniRead(path, field, "Geometry", ""), ",")
	if values.Length != 10
		return 0
	for i, value in values {
		if !IsNumber(value)
			return 0
		values[i] := Number(value)
	}
	det := values[3]*values[6] - values[4]*values[5]
	if Abs(det) < 50 || values[1] < 1 || values[1] >= width || values[2] < 1 || values[2] >= height
		return 0
	if values[7] >= 0 || values[8] <= 0 || values[9] >= 0 || values[10] <= 0
		return 0
	projection := ReadGroundProjection(path,field,width,height)
	origin := projection ? ProjectGroundPixel(projection,values[1],values[2]) : 0
	return {width:width, height:height, footX:values[1], footY:values[2], xx:values[3], xy:values[4], yx:values[5], yy:values[6],
		det:det, left:values[7], right:values[8], back:values[9], front:values[10],
		projection:projection, groundOrigin:origin, camera:origin ? GroundCameraPose(projection) : 0}
}

TokenRoot() {
	static root := ""
	if !root {
		SplitPath A_LineFile, , &lib
		SplitPath lib, , &root
	}
	return root
}
