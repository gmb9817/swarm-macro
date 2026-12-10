; Cover the marked rectangle in alternating lanes, with bounded movement legs.
FieldCoverageStep(position, profile, margin, spacing, &route, stride := 1.85) {
	pad := 0.35 + margin + 0.20
	bounds := [[profile.left+pad, profile.right-pad], [profile.back+pad, profile.front-pad]]
	if bounds[1][2]-bounds[1][1] < 0.35 || bounds[2][2]-bounds[2][1] < 0.35
		return 0
	if !route
		route := {axis:(profile.right-profile.left >= profile.front-profile.back ? 1 : 2), direction:1, lane:0, laneDirection:1}
	axis := route.axis, cross := 3-axis
	low := bounds[cross][1], high := bounds[cross][2]
	lanes := Max(1, Ceil((high-low)/spacing))
	if !route.lane
		route.lane := 1 + Round(lanes*(Min(high, Max(low, position[cross]))-low)/(high-low))
	route.lane := Min(lanes+1, Max(1, route.lane))
	targetCross := low + (high-low)*(route.lane-1)/lanes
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
	return [cross, FieldBoundedLeg(targetCross-position[cross], stride)]
}

FieldBoundedLeg(distance, limit := 1.85) => Max(-limit, Min(limit, distance))

FieldDiagonalLeg(dx, dy) {
	component := Min(Abs(dx), Abs(dy), 1.85/Sqrt(2))
	return [dx>0 ? component : -component, dy>0 ? component : -component]
}

; Persistent flowers are round too. An unclassified disc must rotate before it becomes a target.
FieldTrackTokens(candidates, position, profile, &tracks, tick, frameNumber, &nearUnverified := false) {
	nearUnverified := false
	index := tracks.Length
	while index {
		if tick-tracks[index].last > 900
			tracks.RemoveAt(index)
		index--
	}
	verified := []
	for candidate in candidates {
		delta := TokenTargetDelta(profile, candidate.x, candidate.ground)
		if !delta || !candidate.HasOwnProp("width") || !candidate.HasOwnProp("height") || candidate.height <= 0
			continue
		aspect := candidate.width/candidate.height
		x := position[1]+delta[1], y := position[2]+delta[2]
		if !TokenInsideField(x, y, profile)
			continue
		near := delta[1]**2+delta[2]**2 <= 3.25**2
		best := 0, closest := 0.42**2
		for track in tracks {
			distance := (track.x-x)**2+(track.y-y)**2
			if track.frame != frameNumber && distance <= closest
				best := track, closest := distance
		}
		if !best {
			tracks.Push({x:x,y:y,last:tick,frame:frameNumber,first:tick,aspect:aspect,height:candidate.height,verifiedUntil:0})
			nearUnverified := nearUnverified || near
			continue
		}
		best.x := x, best.y := y, best.last := tick, best.frame := frameNumber
		aspectRatio := Max(aspect,best.aspect)/Max(0.01,Min(aspect,best.aspect))
		heightRatio := Max(candidate.height,best.height)/Min(candidate.height,best.height)
		if tick-best.first <= 700 && aspectRatio >= 1.18 && heightRatio <= 1.32 {
			best.verifiedUntil := tick+450
			best.first := tick, best.aspect := aspect, best.height := candidate.height
		} else if tick-best.first > 700 {
			best.first := tick, best.aspect := aspect, best.height := candidate.height
		}
		if best.verifiedUntil > tick
			verified.Push(candidate)
	}
	return verified
}
