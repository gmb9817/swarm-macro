; Cover the marked rectangle in alternating lanes, with bounded movement legs.
FieldCoverageStep(position, profile, margin, spacing, &route, stride := 1.85) {
	; Keep lane coordinates stable as the position estimate fluctuates.
	pad := 0.35 + Max(margin, 0.55) + 0.20
	bounds := [[profile.left+pad, profile.right-pad], [profile.back+pad, profile.front-pad]]
	if bounds[1][2]-bounds[1][1] < 0.35 || bounds[2][2]-bounds[2][1] < 0.35
		return 0
	if !route
		route := {axis:(profile.right-profile.left >= profile.front-profile.back ? 1 : 2), direction:1, lane:0, laneDirection:1}
	axis := route.axis, cross := 3-axis
	low := bounds[cross][1], high := bounds[cross][2]
	lanes := Max(1, Ceil((high-low)/spacing))
	; A local recovery can clip one end of the field. Preserve the
	; direction and nearest physical lane instead of restarting at lane 1.
	if !route.lane || !route.HasOwnProp("targetCross") || (route.lanes!=lanes
		|| Abs(low-route.low)>.3 || Abs(high-route.high)>.3) {
		previous:=route.lane && route.HasOwnProp("targetCross") ? route.targetCross : position[cross]
		route.lane := 1 + Round(lanes*(Min(high, Max(low, previous))-low)/(high-low))
		route.low:=low,route.high:=high,route.lanes:=lanes
	}
	route.lane := Min(lanes+1, Max(1, route.lane))
	targetCross := low + (high-low)*(route.lane-1)/lanes
	route.targetCross:=targetCross
	if Abs(targetCross-position[cross]) > 0.16
		return [cross, FieldBoundedLeg(targetCross-position[cross], stride)]

	end := bounds[axis][route.direction > 0 ? 2 : 1]
	if Abs(end-position[axis]) > 0.16
		return [axis, FieldBoundedLeg(end-position[axis], stride)]

	if route.lane + route.laneDirection < 1 || route.lane + route.laneDirection > lanes+1
		route.laneDirection *= -1
	route.lane += route.laneDirection
	route.direction *= -1
	targetCross := low + (high-low)*(route.lane-1)/lanes
	route.targetCross:=targetCross
	return [cross, FieldBoundedLeg(targetCross-position[cross], stride)]
}

FieldBoundedLeg(distance, limit := 1.85) => Max(-limit, Min(limit, distance))

FieldDiagonalLeg(dx, dy, limit := 1.85) {
	component := Min(Abs(dx), Abs(dy), limit/Sqrt(2))
	return [dx>0 ? component : -component, dy>0 ? component : -component]
}

; A token spins around its own center. Bees and effects can have similar colors and outlines.
FieldTrackTokens(candidates, position, profile, &tracks, tick, frameNumber, &nearUnverified := false, poseTrusted := false, &audit?) {
	audit:={masked:0,outside:0,interior:0,paired:0,faces:0,eligible:0}
	nearUnverified := false
	index := tracks.Length
	while index {
		if tick-tracks[index].last > 900
			tracks.RemoveAt(index)
		index--
	}
	verified := []
	camera := poseTrusted && profile.HasOwnProp("camera") ? profile.camera : 0
	for candidate in candidates {
		delta := TokenTargetDelta(profile, candidate.x, candidate.ground)
		if !delta || !candidate.HasOwnProp("width") || !candidate.HasOwnProp("height") || candidate.height <= 0
			|| TokenAvatarOverlap(profile,candidate) {
			audit.masked++
			continue
		}
		aspect := candidate.width/candidate.height
		x := position[1]+delta[1], y := position[2]+delta[2]
		; Track discs right up to the measured edge. Routing enforces the
		; full safety margin even when the token center is closer to it.
		if !TokenInsideField(x, y, profile,profile.HasOwnProp("automatic") ? -.35 : 0) {
			audit.outside++
			continue
		}
		audit.interior++
		near := delta[1]**2+delta[2]**2 <= (profile.HasOwnProp("automatic") ? 4.4 : 3.25)**2
		color := candidate.HasOwnProp("color") ? candidate.color : 0
		goldFace := candidate.HasOwnProp("goldFace") && candidate.goldFace
		edgeOn := candidate.HasOwnProp("edgeOn") && candidate.edgeOn
		glyph:=candidate.HasOwnProp("glyphFace") && candidate.glyphFace
		if goldFace || glyph
			audit.faces++
		view := camera ? TokenDepthView(candidate,position,profile,tick) : 0
		best := 0, closest := 0.36**2
		for track in tracks {
			distance := (track.x-x)**2+(track.y-y)**2
			gap := track.edgeSeen && goldFace || edgeOn && track.goldFaces ? 600 : 420
			if track.frame != frameNumber && track.color = color && tick-track.last <= gap
				&& (track.originX-x)**2+(track.originY-y)**2 <= 0.39**2 && distance <= closest
				best := track, closest := distance
		}
		if !best {
			tracks.Push({x:x,y:y,originX:x,originY:y,color:color,last:tick,frame:frameNumber,first:tick,
				minAspect:aspect,maxAspect:aspect,height:candidate.height,sightings:1,goldFaces:(goldFace ? 1 : 0),
				edgeSeen:edgeOn,glyph:glyph, verifiedUntil:0, depthView:view, depth:0, depthTick:0})
			nearUnverified := nearUnverified || near
			continue
		}
		audit.paired++
		best.x := x, best.y := y, best.last := tick, best.frame := frameNumber
		heightRatio := Max(candidate.height,best.height)/Min(candidate.height,best.height)
		if tick-best.first > 650 || heightRatio > 1.25 {
			best.first := tick, best.minAspect := aspect, best.maxAspect := aspect
			best.height := candidate.height, best.sightings := 1, best.verifiedUntil := 0
			best.depth := 0, best.depthView := view
			best.goldFaces := goldFace ? 1 : 0
			best.edgeSeen := edgeOn,best.glyph:=glyph
			best.originX := x, best.originY := y
		} else {
			best.sightings++
			best.goldFaces += goldFace ? 1 : 0
			best.edgeSeen := best.edgeSeen || edgeOn
			best.minAspect := Min(best.minAspect,aspect), best.maxAspect := Max(best.maxAspect,aspect)
			strongSpin := best.sightings = 2 && best.maxAspect<=1.25 && candidate.height >= (profile.HasOwnProp("xx") ? Max(19,Abs(profile.xx)*.54) : 28) && heightRatio <= 1.16
				&& (best.originX-x)**2+(best.originY-y)**2 <= 0.14**2
				&& best.maxAspect >= 1.30*best.minAspect
			; For discs with a clear glyph, require two consistent faces
			; and a stable ground point even when the spin is nearly frontal.
			facePair:=glyph && best.glyph && heightRatio<=1.18
				&& (best.originX-x)**2+(best.originY-y)**2<=.23**2
			best.glyph:=glyph
			canConfirm := !best.edgeSeen || best.goldFaces >= 1
			if canConfirm && (((best.goldFaces >= 2 || strongSpin || facePair) && tick-best.first >= 70)
				|| (best.sightings >= 3 && tick-best.first >= 110 && best.maxAspect >= 1.23*best.minAspect))
				best.verifiedUntil := tick+380
		}
		if view {
			previous := best.depthView
			if !previous || tick-previous.tick > 950 {
				best.depthView := view
			} else if best.verifiedUntil > tick {
				location := GroundTriangulate(camera,previous,view)
				; The 3D point should still agree with the disc's apparent foot on the field.
				if location && (location.x-x)**2+(location.y-y)**2 <= 0.60**2
					best.depth := location, best.depthTick := tick
			}
		}
		if best.verifiedUntil > tick {
			if best.depth && tick-best.depthTick <= 420 && (best.depth.x-x)**2+(best.depth.y-y)**2 <= 0.45**2
				candidate.location3d := best.depth
			candidate.tracked := true
			audit.eligible++
			verified.Push(candidate)
		}
		else if best.sightings < 3
			nearUnverified := nearUnverified || near
	}
	return verified
}

TokenDepthView(candidate, position, profile, tick) {
	floor := ProjectGroundPixel(profile.projection,candidate.x,candidate.y)
	if !floor
		return 0
	origin := profile.groundOrigin, camera := profile.camera
	return {floorX:floor.x+position[1]-origin.x, floorY:floor.y+position[2]-origin.y,
		cameraX:camera.x+position[1]-origin.x, cameraY:camera.y+position[2]-origin.y, tick:tick}
}
