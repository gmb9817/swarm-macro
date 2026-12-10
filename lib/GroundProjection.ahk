; A homography maps viewport pixels to calibrated flower tiles on the ground.
BuildGroundProjection(points, width, height) {
	if points.Length != 4 || width <= 0 || height <= 0
		return 0
	centerX := 0.0, centerY := 0.0
	for point in points
		centerX += point[1]/4, centerY += point[2]/4
	rows := []
	for point in points {
		u := (point[1]-centerX)/width, v := (point[2]-centerY)/height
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
	map := {h:h,width:width,height:height,centerX:centerX,centerY:centerY}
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
	u := (pixelX-map.centerX)/map.width, v := (pixelY-map.centerY)/map.height, h := map.h
	divisor := h[7]*u+h[8]*v+1
	if divisor < 0.03
		return 0
	return {x:(h[1]*u+h[2]*v+h[3])/divisor, y:(h[4]*u+h[5]*v+h[6])/divisor, z:0}
}

GroundTileToPixel(map, x, y) {
	h := map.h
	a := h[1]-x*h[7], b := h[2]-x*h[8], c := x-h[3]
	d := h[4]-y*h[7], e := h[5]-y*h[8], f := y-h[6]
	det := a*e-b*d
	if Abs(det) < 0.0000001
		return 0
	u := (c*e-b*f)/det, v := (a*f-c*d)/det
	pixelX := u*map.width+map.centerX, pixelY := v*map.height+map.centerY
	if h[7]*u+h[8]*v+1 < 0.03 || pixelX < 0 || pixelX >= map.width || pixelY < 0 || pixelY >= map.height
		return 0
	return {x:pixelX, y:pixelY}
}

; Recover the pose for a centered pinhole camera with square pixels and zero skew.
GroundCameraPose(map) {
	h := map.h
	columns := [[h[5]-h[6]*h[8], h[6]*h[7]-h[4], h[4]*h[8]-h[5]*h[7]],
		[h[3]*h[8]-h[2], h[1]-h[3]*h[7], h[2]*h[7]-h[1]*h[8]],
		[h[2]*h[6]-h[3]*h[5], h[3]*h[4]-h[1]*h[6], h[1]*h[5]-h[2]*h[4]]]
	for column in columns {
		column[1] := map.width*column[1]+(map.centerX-map.width/2)*column[3]
		column[2] := map.height*column[2]+(map.centerY-map.height/2)*column[3]
	}
	u := columns[1], v := columns[2], t := columns[3]
	crossDepth := 2*u[3]*v[3], depthDifference := u[3]**2-v[3]**2
	depthStrength := crossDepth**2+depthDifference**2
	if depthStrength < 0.000000000000001 || Abs(t[3]) < 0.0000001
		return 0
	crossPixel := 2*(u[1]*v[1]+u[2]*v[2])
	pixelDifference := u[1]**2+u[2]**2-v[1]**2-v[2]**2
	focalSquared := -(crossDepth*crossPixel+depthDifference*pixelDifference)/depthStrength
	if focalSquared < (map.height*0.35)**2 || focalSquared > (map.width*2.5)**2
		return 0
	focal := Sqrt(focalSquared)
	for column in columns {
		column[1] /= focal, column[2] /= focal
	}
	normU := GroundDot(u,u), normV := GroundDot(v,v)
	scaleSquared := (normU+normV)/2
	if scaleSquared <= 0 || Abs(normU-normV) > scaleSquared*0.12 || Abs(GroundDot(u,v)) > scaleSquared*0.06
		return 0
	up := [u[2]*v[3]-u[3]*v[2], u[3]*v[1]-u[1]*v[3], u[1]*v[2]-u[2]*v[1]]
	z := (t[3] > 0 ? -1 : 1)*GroundDot(up,t)/(scaleSquared*Sqrt(scaleSquared))
	return z >= 1 && z <= 80 ? {x:-GroundDot(u,t)/scaleSquared, y:-GroundDot(v,t)/scaleSquared, z:z, focal:focal} : 0
}

GroundDot(a,b) => a[1]*b[1]+a[2]*b[2]+a[3]*b[3]

; The views share orientation and height, but the camera has translated with the player.
GroundTriangulate(camera, a, b) {
	cameraDx := b.cameraX-a.cameraX, cameraDy := b.cameraY-a.cameraY
	baselineSquared := cameraDx**2+cameraDy**2
	if baselineSquared < 1.10**2
		return 0
	floorDx := b.floorX-a.floorX, floorDy := b.floorY-a.floorY
	denomX := floorDx-cameraDx, denomY := floorDy-cameraDy
	denom := denomX**2+denomY**2
	if denom < baselineSquared*0.65
		return 0
	fraction := (floorDx*denomX+floorDy*denomY)/denom
	error := Sqrt((floorDx-fraction*denomX)**2+(floorDy-fraction*denomY)**2)
	z := camera.z*fraction
	; With independent viewport rounding either ray can land slightly above or below the ground.
	if z < -0.12 || z > Min(1.65,camera.z*0.45) || error > 0.16
		return 0
	fraction := Max(0,fraction)
	return {x:(a.floorX+b.floorX)*(1-fraction)/2+(a.cameraX+b.cameraX)*fraction/2,
		y:(a.floorY+b.floorY)*(1-fraction)/2+(a.cameraY+b.cameraY)*fraction/2,
		z:Max(0,z), error:error, baseline:Sqrt(baselineSquared)}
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
