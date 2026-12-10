; A homography maps viewport pixels to calibrated flower tiles on the ground.
BuildGroundProjection(points, width, height) {
	if points.Length != 4 || width <= 0 || height <= 0
		return 0
	rows := []
	for point in points {
		u := point[1]/width, v := point[2]/height
		x := point[3], y := point[4]
		rows.Push([u,v,1,0,0,0,-x*u,-x*v,x])
		rows.Push([0,0,0,u,v,1,-y*u,-y*v,y])
	}
	Loop 8 {
		column := A_Index, pivot := column
		Loop 8-column {
			i := column+A_Index
			if Abs(rows[i][column]) > Abs(rows[pivot][column])
				pivot := i
		}
		if Abs(rows[pivot][column]) < 0.0000001
			return 0
		current := rows[pivot], rows[pivot] := rows[column], rows[column] := current
		divisor := current[column]
		Loop 10-column
			current[column+A_Index-1] /= divisor
		for index,row in rows {
			if index = column
				continue
			factor := row[column]
			Loop 10-column {
				j := column+A_Index-1
				row[j] -= factor*current[j]
			}
		}
	}
	h := []
	for row in rows
		h.Push(row[9])
	map := {h:h,width:width,height:height}
	for point in points {
		ground := ProjectGroundPixel(map, point[1], point[2])
		if !ground || Abs(ground.x-point[3])+Abs(ground.y-point[4]) > 0.001
			return 0
	}
	return map
}

ProjectGroundPixel(map, pixelX, pixelY) {
	if !map || pixelX < 0 || pixelY < 0 || pixelX >= map.width || pixelY >= map.height
		return 0
	u := pixelX/map.width, v := pixelY/map.height, h := map.h
	divisor := h[7]*u+h[8]*v+1
	if divisor < 0.03
		return 0
	return {x:(h[1]*u+h[2]*v+h[3])/divisor, y:(h[4]*u+h[5]*v+h[6])/divisor, z:0}
}

ReadGroundProjection(path, field, width, height) {
	if IniRead(path,field,"GroundViewport","") != width "x" height
		return 0
	values := StrSplit(IniRead(path,field,"GroundPoints",""),",")
	if values.Length != 8
		return 0
	points := [], corners := [[-2,-2],[2,-2],[2,2],[-2,2]]
	for index, corner in corners {
		x := values[index*2-1], y := values[index*2]
		if !IsNumber(x) || !IsNumber(y)
			return 0
		points.Push([Number(x),Number(y),corner[1],corner[2]])
	}
	return BuildGroundProjection(points,width,height)
}
