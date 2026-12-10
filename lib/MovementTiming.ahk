ResolveMovementSpeed(value, guardSetting := -1, giftedSetting := -1) {
	autoBoth := Mod(value*1000, 1265) = 0 || Mod(Round((value+0.005)*1000), 1265) = 0
	guard := guardSetting = -1 ? autoBoth || Mod(value*1000, 1100) < 0.00001 : guardSetting = 1
	gifted := giftedSetting = -1 ? autoBoth || Mod(value*1000, 1150) < 0.00001 : giftedSetting = 1
	return {unbuffed:value / (guard ? 1.1 : 1) / (gifted ? 1.15 : 1), guard:guard, gifted:gifted}
}

WalkCounter() {
	global WalkPausedAt, WalkPausedTicks
	DllCall("QueryPerformanceCounter", "Int64*", &ticks := 0)
	if IsSet(WalkPausedAt) && WalkPausedAt
		ticks := WalkPausedAt
	return ticks - (IsSet(WalkPausedTicks) ? WalkPausedTicks : 0)
}

SetWalkClockPaused(paused) {
	global WalkPausedAt, WalkPausedTicks
	if !IsSet(WalkPausedTicks)
		WalkPausedTicks := 0, WalkPausedAt := 0
	DllCall("QueryPerformanceCounter", "Int64*", &ticks := 0)
	if paused {
		if !WalkPausedAt
			WalkPausedAt := ticks
	} else if WalkPausedAt {
		WalkPausedTicks += ticks-WalkPausedAt
		WalkPausedAt := 0
	}
}
