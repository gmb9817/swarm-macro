#Include "FieldCoverage.ahk"
#Include "TokenProfile.ahk"
#Include "HuntTelemetry.ahk"
#Include "AutoField.ahk"
#Include "FieldOverlay.ahk"

; Keep the tracking worker alive between visual scans. F14 denotes
; the whole tracking session, not a single short frame.
TokenGatherLoop(mode) {
	Loop
		TokenGatherCycle(mode)
}

TokenGatherCycle(mode := "Token") {
	global FieldName, FieldSprinklerLoc, FieldRotateDirection, FieldPatternShift, TokenCorrectionEnabled
	global size, TokenOwnerHwnd
	static movementUncertain := false, anchor := 0, anchorOrigin := [], anchorVariance := 0.0
	static startAnchor := 0, anchorHistory := [], poseTrusted := false, visualMovementSeen := false
	static position := [0.0, 0.0], variance := 0.0
	static nextReferenceCheck := 0, referenceVisible := false, nextFocusCheck := 0, movementEnded := 0
	static referenceFailure := ""
	static latestGroundView := 0, savedMovementAt := 0, lastRevisitMove := 0
	static recentAttempts := [], blockedSince := 0, returnRequested := false, returnAttempt := 0, retryAt := 0
	static coverage := 0, tracks := [], sightings := 0, nextVerify := 0
	static profile := 0, profileField := ""
	static telemetry := 0, overlay:=0, overlayChecked:=false
	static captureNoRoute := IniRead(TokenRoot() "\settings\nm_config.ini", "Status", "DebugLogEnabled", "0") = "1"
	static noRouteSince := 0
	static returningHome := false, stumpPendingReference := 0
	static lastHomeCheck := 0
	static sampleTarget := 0
	static pendingSample := 0
	static pickupCheck := 0
	static recentFloor := 0, potReference := 0, potPending := 0
	static returnWaitStart := 0
	static lastFix:=0, nextRecovery:=0, backedOff:=false, initialLimits:=0, nextWiden:=0
	wholeField := mode != "Token"
	stumpHome := IsStumpHomePattern(mode, FieldName)
	if !telemetry
		telemetry := HuntTelemetry(TokenRoot(),FieldName)
	if returnRequested {
		Sleep 350
		return
	}
	hwnd := GetRobloxHWND()
	if !hwnd || !WinActive("ahk_id " hwnd) || !TokenCorrectionEnabled || FieldSprinklerLoc != "Center" || FieldRotateDirection != "None" || FieldPatternShift {
		TokenGatherNote("Use Center, MoveSpeed Correction, no camera rotation, and Gather w/Shift-Lock off.")
		if wholeField
			ExitApp
		return
	}
	GetRobloxClientPos(hwnd)
	if profile && (profileField != FieldName || profile.width != windowWidth || profile.height != windowHeight) {
		TokenGatherNote("Viewport or field changed. Releasing tracking worker.")
		ExitApp
	}
	if !profile {
		profileField:=FieldName
		profile:=TokenProfile(FieldName, windowWidth, windowHeight)
		if !profile {
			profile:=AutoFieldAcquire(hwnd,FieldName,&details)
			if !profile {
				if telemetry
					telemetry.Update("waiting",position)
				TokenGatherTrace(FieldName " auto calibration pending: " details,"auto-wait",3000)
				Sleep 450
				return
			}
			TokenGatherTrace(Format("{} auto calibrated: {:d}x{:d} bounds {:.2f}/{:.2f}/{:.2f}/{:.2f} · {}",FieldName,windowWidth,windowHeight,
				profile.left,profile.right,profile.back,profile.front,details),"auto-ready",0)
		}
	}
	if !overlayChecked {
		overlayChecked:=true
		if IniRead(TokenRoot() "\settings\nm_config.ini","Settings","TokenOverlay","0")="1" {
			try overlay:=FieldOverlay(hwnd,profile)
			catch
				TokenGatherTrace("Overlay unavailable","overlay-error",0)
		}
	}
	radius := wholeField ? Sqrt(Max(Abs(profile.left),Abs(profile.right))**2+Max(Abs(profile.back),Abs(profile.front))**2)+1 : Min(3.75, size*2.75)
	if stumpHome
		radius := Min(radius, 2.50, 2.25*size + 0.20)
	if A_TickCount >= nextReferenceCheck {
		referenceVisible := false
		poseTrusted := false
		referenceFailure := ""
		grid := 0
		keepFrame := wholeField && telemetry && telemetry.captureLoss
		if !anchor && !movementUncertain {
			anchor := TokenCreateAnchor(hwnd, profile, position, stumpHome)
			if wholeField && anchor && anchor.HasOwnProp("ground") {
				Sleep 85
				grid := TokenSceneGrid(hwnd,profile,keepFrame)
				initial := grid ? TokenGroundOffset(grid,anchor.ground,profile.projection,0,0,0.02) : 0
				if !initial || initial.delta[1]**2+initial.delta[2]**2 > 0.25**2 {
					anchor := 0
					referenceFailure := "waiting for a stable starting view"
				}
			}
			if anchor {
				anchorOrigin := position.Clone(), anchorVariance := variance
				if wholeField && anchor.HasOwnProp("ground") {
					startAnchor := anchor
					TokenStoreGroundReference(anchorHistory,anchor,anchorOrigin,anchorVariance)
				}
				poseTrusted := anchor.HasOwnProp("ground")
				referenceVisible := true
			}
		} else if anchor {
			dx := anchorOrigin[1]-position[1], dy := anchorOrigin[2]-position[2]
			predictedX := dx*profile.xx+dy*profile.yx, predictedY := dx*profile.xy+dy*profile.yy
			if movementEnded && A_TickCount-movementEnded < 80
				Sleep Max(1,80-(A_TickCount-movementEnded))
			grid := TokenSceneGrid(hwnd, profile, keepFrame)
			measured := 0, recovered := ""
			; Reuse the first image near the start to remove drift from rolled anchors.
			if grid && startAnchor && startAnchor != anchor && position[1]**2+position[2]**2 <= 1.5**2 {
				shift := TokenGroundOffset(grid, startAnchor.ground, profile.projection, -position[1], -position[2], variance)
				measured := TokenAnchorPosition(shift, [0,0], position, profile, radius, variance)
				if measured
					anchor := startAnchor, anchorOrigin := [0,0], anchorVariance := 0.0
			}
			; Revisit a less noisy reference on the way back through a known area.
			; Otherwise every new anchor carries the entire preceding route's error.
			if wholeField && grid && !measured && anchorVariance >= 0.10 && movementEnded != lastRevisitMove {
				lastRevisitMove := movementEnded
				prior := TokenRevisitSample(anchorHistory, anchor, startAnchor, position, anchorVariance)
				if prior {
					patches := prior.anchor.ground
					candidate := TokenGroundOffset(grid, patches, profile.projection,
						prior.origin[1]-position[1], prior.origin[2]-position[2], Min(variance,0.09))
					if candidate && candidate.matches >= Max(6,Ceil(patches.Length*0.55)) && candidate.score >= 0.68*candidate.matches {
						fix := TokenAnchorPosition(candidate, prior.origin, position, profile, radius, variance)
						if fix && (fix[1]-position[1])**2+(fix[2]-position[2])**2 <= 0.48**2 {
							measured := fix, shift := candidate, recovered := "a revisited field position"
							anchor := prior.anchor, anchorOrigin := prior.origin, anchorVariance := prior.variance
							if telemetry
								telemetry.recovered++
						}
					}
				}
			}
			if grid && !measured {
				shift := anchor.HasOwnProp("ground")
					? TokenGroundOffset(grid, anchor.ground, profile.projection, dx, dy, variance, &referenceFailure)
					: TokenSceneOffset(grid, anchor, predictedX, predictedY, variance)
				measured := TokenAnchorPosition(shift, anchorOrigin, position, profile, radius, variance)
				if shift && !measured
					referenceFailure := "visual shift outside the plausible movement or field bounds"
			}
			if grid && !measured && anchor.HasOwnProp("ground") && (anchorHistory.Length > 1 || latestGroundView) {
				recovery := TokenRecoverGroundReference(grid, profile, anchorHistory, anchor, startAnchor,
					position, radius, variance, latestGroundView)
				if recovery {
					measured := recovery.position, shift := recovery.shift
					recovered := recovery.sample = latestGroundView ? "the latest verified view" : "an earlier view"
					if telemetry
						telemetry.recovered++
					anchor := recovery.sample.anchor, anchorOrigin := recovery.sample.origin, anchorVariance := recovery.sample.variance
				}
			}
			if stumpHome && grid && !measured && !movementUncertain && TokenAtStumpHome(position)
				&& anchor.HasOwnProp("floor") {
				floorShift := TokenStumpFloorShift(grid, anchor.floor)
				floorOrigin := anchorOrigin
				if !floorShift && (returningHome || movementEnded > lastHomeCheck) && recentFloor && A_TickCount-recentFloor.tick < 10000 {
					floorShift := TokenStumpFloorShift(grid, recentFloor.patches)
					floorOrigin := recentFloor.origin
				}
				if floorShift {
					measured := TokenAnchorPosition(floorShift, floorOrigin, position, profile, radius, variance)
					if measured {
						shift := floorShift
						recovered := floorOrigin = anchorOrigin ? "the starting floor" : "the last confirmed floor"
					}
				}
			}
			if stumpHome && grid && !measured && !movementUncertain && TokenAtStumpHome(position)
				&& anchor.HasOwnProp("far") && anchor.far.Length >= 4 {
				; The snail can cover the entire rim. Only confirm a stationary
				; estimate here, never infer a new destination from the distant wall.
				wall := TokenSceneMatch(grid, anchor.far, 0, 0, 2, 2, 0.60)
				if wall && Abs(wall.x*grid.pixelX) <= Abs(profile.xx)*0.18
					&& Abs(wall.y*grid.pixelY) <= Abs(profile.yy)*0.22 {
					measured := position.Clone()
					shift := {matches:wall.matches,background:true}
					recovered := "the fixed background"
				}
			}
			if stumpHome {
				; After an estimated return the snail can hide the original rim for
				; several seconds. Keep accepting two consistent corrections once
				; it clears, without letting an idle camera move a verified anchor.
				lateFix := !returningHome && movementEnded > lastHomeCheck && lastHomeCheck
				measured := TokenStumpReference(measured, position, returningHome || lateFix, movementUncertain, &stumpPendingReference)
				if lateFix && measured && !TokenAtStumpHome(measured) {
					returningHome := true
					returnWaitStart := 0
					TokenGatherTrace("Stump: correcting residual drift after estimated return.", "late-fix", 0)
				}
			}
			if measured {
				position := measured
				variance := anchorVariance+(shift.HasOwnProp("delta") ? 0.14 : 0.1)**2
				movementUncertain := false
				referenceVisible := true
				visualMovementSeen := visualMovementSeen || movementEnded != 0
				poseTrusted := shift.HasOwnProp("delta") && variance <= 0.12
				patchCount := recovered = "the last confirmed floor" ? recentFloor.patches.Length
					: recovered = "the starting floor" ? anchor.floor.Length
					: recovered = "the fixed background" ? anchor.far.Length
					: shift.HasOwnProp("delta") ? anchor.ground.Length : anchor.near.Length
				canRoll := shift.HasOwnProp("delta") ? shift.matches >= Max(5, Ceil(patchCount*0.40)) && shift.score >= 0.64*shift.matches
					: shift.background || shift.matches*4 >= patchCount*3
				; Only refresh from the original anchor. Chaining relative matches
				; would accumulate drift on consecutive outings.
				if stumpHome && !returningHome && grid && recovered = "" && TokenAtStumpHome(position)
					&& (!recentFloor || A_TickCount-recentFloor.tick > 2500) {
					recentFloor := {patches:TokenStumpFloorPatches(grid), origin:position.Clone(), tick:A_TickCount}
				}
				storeKeyView := wholeField && canRoll
					&& (position[1]-anchorOrigin[1])**2+(position[2]-anchorOrigin[2])**2 >= 0.90**2
				storeLatest := wholeField && canRoll && shift.HasOwnProp("delta") && movementEnded != savedMovementAt
				if storeKeyView || storeLatest {
					replacement := TokenSceneReference(grid, profile, position)
					if replacement {
						if storeLatest {
							savedMovementAt := movementEnded
							latestGroundView := {anchor:replacement, origin:position.Clone(), variance:variance+0.08**2}
						}
						if storeKeyView {
							anchor := replacement, anchorOrigin := position.Clone()
							anchorVariance := variance + 0.08**2
							if replacement.HasOwnProp("ground") {
								TokenStoreGroundReference(anchorHistory,anchor,anchorOrigin,anchorVariance)
								TokenGatherTrace("Stored field view (" anchorHistory.Length " viewpoints available).", "store-reference", 3000)
							}
						}
					}
				}
				TokenGatherTrace((recovered != "" ? "Position recovered from " recovered " using " : "Position checked against ")
					shift.matches "/" patchCount
					(recovered = "the starting floor" ? " floor patches" : shift.HasOwnProp("delta") ? " projected ground patches" : " field-edge patches")
					(shift.background ? ", with background agreement: " : ": ")
					Round(position[1],2) " tiles right, " Round(position[2],2) " tiles forward from start.",
					recovered != "" ? "recovered-reference" : "reference")
			}
		}
		if wholeField && grid && grid.HasOwnProp("pot") && grid.pot && anchor {
			if referenceVisible && poseTrusted && !potReference {
				potReference := {x:grid.pot.x+position[1],y:grid.pot.y+position[2],variance:variance}
				TokenGatherTrace("Stored stationary planter base.", "pot-acquired")
			} else if potReference && (!referenceVisible || variance > 0.22) {
				fix := TokenPotPosition(grid.pot,potReference,position,profile,radius,variance,&potPending,!!blockedSince)
				if fix {
					position := fix
					variance := potReference.variance+0.25**2
					referenceVisible := true, movementUncertain := false
					visualMovementSeen := visualMovementSeen || movementEnded != 0
					poseTrusted := false
					if telemetry
						telemetry.recovered++
					replacement := TokenSceneReference(grid,profile,position)
					if replacement && replacement.HasOwnProp("ground") {
						anchor := replacement, anchorOrigin := position.Clone(), anchorVariance := variance
						TokenStoreGroundReference(anchorHistory,anchor,anchorOrigin,anchorVariance)
					}
					TokenGatherTrace("Position recovered from planter base: " Round(position[1],2) ", " Round(position[2],2), "pot-fix", 1200)
				}
			}
		} else
			potPending := 0
		if grid && grid.HasOwnProp("bitmap")
			telemetry.KeepFrame(grid.bitmap,referenceVisible,position)
		if stumpHome && referenceVisible && TokenAtStumpHome(position)
			lastHomeCheck := A_TickCount
		nextReferenceCheck := A_TickCount+(stumpHome && returningHome ? 180 : referenceVisible ? (wholeField ? 350 : 700) : 450)
	}
	margin := 0.12 + Sqrt(variance)
	if wholeField && !stumpHome && profile.HasOwnProp("automatic") && anchor && !movementUncertain {
		if !initialLimits
			initialLimits:=profile.Clone()
		if referenceVisible && poseTrusted
			lastFix:=position.Clone(),backedOff:=false
		narrow:=A_TickCount>=nextWiden && AutoFieldArea(profile)<.55*AutoFieldArea(initialLimits)
		lost:=!referenceVisible && lastFix && (margin>=.78 || (position[1]-lastFix[1])**2+(position[2]-lastFix[2])**2>=3.1**2)
		if lastFix && A_TickCount>=nextRecovery && (lost || narrow) {
			if A_TickCount-movementEnded<100
				Sleep Max(1,100-(A_TickCount-movementEnded))
			nextRecovery:=A_TickCount+1800
			nextWiden:=A_TickCount+4800
			fresh:=AutoFieldAcquire(hwnd,FieldName,&why,initialLimits)
			; Intersect with the original landing, not the previous clipped
			; view. Otherwise successive camera occlusions collapse the route.
			bounds:=AutoFieldRecoveryBounds(initialLimits,fresh,position)
			if !lost && (!bounds || AutoFieldArea(bounds)<1.25*AutoFieldArea(profile))
				return
			if bounds {
				; A local view proves usable floor, not the absolute coordinates.
				; Keep the original coordinate system and stay within the initial bounds.
				replacement:=TokenCreateAnchor(hwnd,profile,position)
				if replacement && replacement.HasOwnProp("ground") {
					Sleep 100
					check:=TokenSceneGrid(hwnd,profile)
					offset:=check ? TokenGroundOffset(check,replacement.ground,profile.projection,0,0,.02) : 0
					if offset && offset.matches>=6 && offset.delta[1]**2+offset.delta[2]**2<=.20**2 {
						profile.left:=bounds.left, profile.right:=bounds.right
						profile.front:=bounds.front, profile.back:=bounds.back
						anchor:=replacement,anchorOrigin:=position.Clone(),anchorVariance:=.04,variance:=.04
						startAnchor:=0,latestGroundView:=0,anchorHistory:=[],tracks:=[]
						TokenStoreGroundReference(anchorHistory,anchor,anchorOrigin,anchorVariance)
						lastFix:=position.Clone(),blockedSince:=0,backedOff:=false,nextReferenceCheck:=0
						if telemetry
							telemetry.recovered++
						TokenGatherTrace(Format("Local field confirmed with {} patches; bounds {:.2f}/{:.2f}/{:.2f}/{:.2f}.",
							offset.matches,profile.left,profile.right,profile.back,profile.front),"local-confirm",0)
						return
					}
				}
			} else if !fresh && !backedOff && WinActive("ahk_id " hwnd) {
				step:=AutoFieldRetreat(profile,position,lastFix,margin)
				if step {
					backedOff:=true
					if !TokenWalkStep(hwnd,step[1],step[2],position,&variance)
						movementUncertain:=true
					movementEnded:=A_TickCount,nextReferenceCheck:=0
					TokenGatherTrace("Ground obscured; single step toward the last confirmed location.","local-back",0)
					return
				}
			}
		}
	}
	if stumpHome && (!anchor || movementUncertain || margin > 0.55 || !TokenInsideField(position[1], position[2], profile, margin)) {
		telemetry.Update("waiting", position)
		TokenGatherTrace("Stump: gathering in place while verifying the starting position.", "stump-wait")
		Sleep 200
		return
	}
	if stumpHome && returningHome {
		telemetry.Update("home",position)
		if overlay
			try overlay.Draw(position,[],0,margin,true)
		if TokenAtStumpHome(position) {
			if !returnWaitStart
				returnWaitStart := A_TickCount
			if referenceVisible {
				returningHome := false
				returnWaitStart := 0
				pendingSample := 0
				tracks := []
				stumpPendingReference := 0
				TokenGatherTrace("Stump: returned to the gathering spot.", "stump-home", 0)
			} else if A_TickCount-returnWaitStart > 2500 && margin < 0.40 && lastHomeCheck && A_TickCount-lastHomeCheck < 12000 {
				; A measured round trip can finish inside the error budget even
				; when the snail obscures the view. Retain the accumulated variance.
				returningHome := false
				returnWaitStart := 0
				pickupCheck := 0
				tracks := []
				TokenGatherTrace("Stump: estimated return only; keeping short-range scans active.", "stump-estimated", 0)
			} else
				TokenGatherTrace(Format("Stump: checking return at ({:.2f}, {:.2f}), uncertainty {:.2f}.", position[1],position[2],margin), "stump-confirm", 3000)
			if returningHome {
				Sleep 105
				return
			}
			; Start the next scan on the same verified home frame.
		} else {
			returnWaitStart := 0
			vector := TokenStumpHomeVector(position, profile, margin, referenceVisible && !movementUncertain)
			step := vector ? 0 : TokenStumpReturnStep(position, profile, margin)
			if vector || step {
				stumpPendingReference := 0
				ok := vector ? TokenWalkVector(hwnd, vector, position, &variance)
					: TokenWalkStep(hwnd, step[1], step[2], position, &variance)
				if ok {
					telemetry.moves++
					movementEnded := A_TickCount
					if vector
						TokenGatherTrace("Stump: diagonal return toward the gathering spot.", "stump-diagonal", 0)
				} else
					movementUncertain := true
				nextReferenceCheck := 0
			}
			Sleep 70
			return
		}
	}
	if stumpHome && (!TokenAtStumpHome(position) || !referenceVisible && !lastHomeCheck) {
		telemetry.Update("waiting", position)
		TokenGatherTrace("Stump: waiting for a matching view of the gathering spot.", "stump-view")
		Sleep 140
		return
	}
	; No input since the last verified return. Keep looking locally during
	; occlusion, then require another verified return before any new outing.
	if stumpHome && !referenceVisible {
		if movementEnded > lastHomeCheck
			radius := Min(radius, 1.25)
		else if A_TickCount-lastHomeCheck > 3500
			radius := Min(radius, 1.5)
	}
	if !referenceVisible
		TokenGatherTrace("Using movement speed and key directions while the field view is unavailable"
			(referenceFailure != "" ? " (" referenceFailure ")." : "."), "estimate")
	if movementUncertain || (wholeField && !anchor) || margin >= (wholeField ? 0.82 : radius*0.75) || !TokenInsideField(position[1], position[2], profile) {
		if telemetry
			telemetry.Update("waiting",position)
		if !blockedSince
			blockedSince := A_TickCount
		if telemetry {
			try {
				saved := telemetry.SavePositionLoss()
				if saved
					TokenGatherTrace(saved, "loss-capture")
			}
		}
		TokenGatherTrace("Position uncertain; movement is on hold.", "uncertain")
		; Keep gathering in place while reacquiring, provided the estimated footprint fits inside the field.
		settleTimeout := wholeField && anchor && !movementUncertain
			&& TokenInsideField(position[1], position[2], profile, margin) ? 25000 : 7000
		if A_TickCount-blockedSince >= settleTimeout && A_TickCount >= retryAt {
			owner := IsSet(TokenOwnerHwnd) ? TokenOwnerHwnd : 0
			returnRequested := TokenRequestReturn(owner)
			if returnRequested {
				if telemetry
					telemetry.Update("returning",position,0,true)
				TokenGatherNote("Position recovery timed out. Request handed to gather supervisor.")
			} else {
				returnAttempt++
				retryAt := A_TickCount + 750
				if returnAttempt >= 4 {
					TokenGatherNote("Return could not be acknowledged; ending this gather worker.")
					ExitApp
				}
			}
		}
		Sleep 350
		return
	}
	blockedSince := 0, returnAttempt := 0, retryAt := 0
	motionVerified := referenceVisible && (!wholeField || visualMovementSeen)
	moved := false
	deadline := A_TickCount + 1600
	verifyFrames := 0
	Loop (stumpHome ? 1 : (mode = "Hunt" ? 3 : 2)) {
		if A_TickCount >= deadline || !WinActive("ahk_id " hwnd)
			break
		margin := 0.12 + Sqrt(variance)
		scanStart := A_TickCount
		if margin >= (wholeField ? 0.82 : radius*0.75) || !TokenInsideField(position[1], position[2], profile)
			break
		if !stumpHome && !TokenPointSafe(position[1], position[2], profile, radius, margin) {
			; A clipped local view may no longer contain the original landing.
			center:=wholeField ? [(profile.left+profile.right)/2,(profile.front+profile.back)/2] : [0,0]
			target := TokenCenterPath([position[1]-center[1],position[2]-center[2]])
			action := "return"
			TokenGatherTrace("Returning to center after reaching the safe movement limit.", "recenter")
		} else if mode = "Roam" {
			leg := FieldCoverageStep(position, profile, margin, 1.35, &coverage, motionVerified ? 3.65 : 1.55)
			if !leg
				break
			if overlay {
				point:=overlay.Pixel(leg[1]=1 ? leg[2] : 0,leg[1]=2 ? leg[2] : 0)
				try overlay.Draw(position,[],point ? {token:point} : 0,margin)
			}
			target := [leg], action := "sweep"
		} else {
			; The camera is centered on the player. From one side of the
			; field, a reachable token can be farther than the start radius.
			scanRadius := mode = "Hunt" ? 4 : radius + Sqrt(position[1]**2+position[2]**2)
			if stumpHome
				scanRadius += 0.9 ; include the full rim of discs near the movement limit
			frame := TokenCaptureFrame(hwnd, profile, scanRadius)
			target := 0, scanCount := 0, verifiedCount := 0, nearUnverified := false, decision := 0
			if frame {
				capturedAt := A_TickCount
				try {
					candidates := TokenDetectDiscs(frame.bitmap, frame.left, frame.top)
					scanCount := candidates.Length
					if stumpHome && pickupCheck {
						result := TokenCheckAfterReturn(pickupCheck, candidates, profile, position, capturedAt, frame)
						if result != "" {
							if pickupCheck.sample
								try Gdip_SaveBitmapToFile(frame.bitmap, TokenRoot() "\settings\stump-return-" pickupCheck.sample ".png")
							if pickupCheck.HasOwnProp("retained") && pickupCheck.retained && recentAttempts.Length
								recentAttempts[-1].retryColor:=pickupCheck.target.token.color
							TokenGatherTrace("Stump: " result, "stump-result", 0)
							pickupCheck := 0
						}
						; Track new candidates during the remaining verification frames.
					}
					if stumpHome {
						; Tokens near the player span roughly a tile. Tiny moving
						; badges and equipment otherwise look like spinning discs.
						index := candidates.Length
						while index > 0 {
							if candidates[index].height < Abs(profile.xx)*0.60
								candidates.RemoveAt(index)
							index--
						}
					}
					if mode = "Hunt" || stumpHome {
						candidates := FieldTrackTokens(candidates, position, profile, &tracks, capturedAt, ++sightings,
							&nearUnverified, poseTrusted,&audit)
						telemetry.Observe(audit,capturedAt)
					}
					verifiedCount := candidates.Length
					target := TokenChoose(candidates, position, profile, radius, margin, recentAttempts, 0.28, &decision, stumpHome && referenceVisible)
					if !target && A_TickCount >= nextFocusCheck && A_TickCount+150 < deadline {
						nextFocusCheck := A_TickCount + (mode = "Hunt" || stumpHome ? 750 : 1700)
						icons := mode = "Hunt" ? TokenDetectFocus(frame.bitmap, frame.left, frame.top, profile.footX, profile.footY)
							: TokenDetectFocus(frame.bitmap, frame.left, frame.top)
						scanCount += icons.Length
						if icons.Length {
							verifiedCount += icons.Length
							target := TokenChoose(icons, position, profile, radius, margin, recentAttempts, 0.28, &iconDecision, stumpHome && referenceVisible)
							if target
								decision := iconDecision
							else {
								for key in ["avatar","projection","close","boundary","radius","recent","route"]
									decision.%key% += iconDecision.%key%
								decision.closestOutside := Min(decision.closestOutside,iconDecision.closestOutside)
							}
						}
					}
					if stumpHome && target && (decision.target.x != decision.target.discX || decision.target.y != decision.target.discY)
						TokenGatherTrace(Format("Stump: rim approach {:.2f} tiles for disc at {:.2f}.", Sqrt(decision.target.x**2+decision.target.y**2), Sqrt(decision.target.discX**2+decision.target.discY**2)), "rim-approach", 0)
					if overlay
						try overlay.Draw(position,candidates,target ? decision.target : 0,margin)
					if stumpHome && target && pickupCheck {
						TokenGatherTrace("Stump: pickup unconfirmed; following the next token.", "stump-result", 0)
						pickupCheck := 0
					}
					if stumpHome && target && sampleTarget < 6 && IniRead(TokenRoot() "\settings\nm_config.ini", "Status", "DebugLogEnabled", "0") = "1" {
						sampleTarget++
						fileName := "stump-target-" sampleTarget ".png"
						if Gdip_SaveBitmapToFile(frame.bitmap, TokenRoot() "\settings\" fileName) = 0 {
							pendingSample := sampleTarget
							candidate := decision.target.token
							TokenGatherTrace(fileName " center " Round(candidate.x-frame.left) "," Round(candidate.y-frame.top)
								" destination " decision.target.x "," decision.target.y, "stump-sample", 0)
						}
					}
					if target
						noRouteSince := 0
					else if captureNoRoute {
						if !noRouteSince
							noRouteSince := A_TickCount
						else if A_TickCount-noRouteSince >= 2000 {
							captureNoRoute := false
							path := TokenRoot() "\settings\token-no-route.png"
							if Gdip_SaveBitmapToFile(frame.bitmap, path) = 0
								TokenGatherTrace("Saved token-no-route.png for " FieldName " (origin " frame.left ", " frame.top
									", estimated position " Round(position[1],2) ", " Round(position[2],2) ").", "no-route-capture", 0)
						}
					}
				} finally Gdip_DisposeImage(frame.bitmap)
			}
			if telemetry
				telemetry.Scan(scanCount,verifiedCount)
			action := "target"
			if !target {
				if mode = "Token"
					telemetry.Update(verifiedCount && decision.radius ? "outside" : "scanning",position)
				reason := verifiedCount ? TokenDecisionSummary(decision) : scanCount ? "outline not verified" : "no token outline"
				TokenGatherTrace("No target: " reason " (" scanCount " detections, " verifiedCount " candidates before routing, "
					(A_TickCount-scanStart) " ms).", "no-target", 1000)
				if moved || stumpHome
					break
				if mode = "Hunt" {
					if nearUnverified && A_Index < 3 && (verifyFrames || audit.faces || A_TickCount >= nextVerify) {
						nextVerify := A_TickCount+(profile.HasOwnProp("automatic") ? 260 : 650)
						verifyFrames++
						; Space captures, not sleeps. OCR and rendering time already
						; elapsed since the last image count towards the spin interval.
						Sleep Max(1,95-(A_TickCount-capturedAt))
						continue
					}
					leg := FieldCoverageStep(position, profile, margin, 1.55, &coverage, motionVerified ? 1.85 : 1.20)
					target := leg ? [leg] : 0
				} else {
					leg := TokenSweepStep(position, profile, radius, margin, &coverage)
					target := leg ? [leg] : 0
				}
				if !target
					break
				action := "sweep"
				TokenGatherTrace("Sweeping " Round(Abs(target[1][2]),2) " tiles" (wholeField ? " inside the marked field." : " inside the " radius "-tile radius."), "sweep")
			}
		}
		point := action = "target" && decision && decision.target && decision.target.spatial ? decision.target.token.location3d : 0
		if telemetry
			telemetry.Update(mode="Roam" ? "roaming" : action = "target" ? "pursuing" : poseTrusted ? "visual" : "estimated",position,point)
		if point {
			TokenGatherTrace("Routing to token pose (tiles): x=" Round(point.x,2) ", y=" Round(point.y,2) ", z=" Round(point.z,2)
				", baseline=" Round(point.baseline,2) ", ray mismatch=" Round(point.error,2) ".", "token-depth", 1250)
		}
		; A diagonal and its final straight leg belong to a single approach.
		pursuitStarted := false
		if action = "target" && target.Length = 2 {
			xStep := target[1][1] = 1 ? target[1][2] : target[2][2]
			yStep := target[1][1] = 2 ? target[1][2] : target[2][2]
			diagonal := FieldDiagonalLeg(xStep, yStep, motionVerified ? 1.85 : 1.10)
			if (mode = "Hunt" || Abs(diagonal[1]) >= 0.30)
				&& TokenPointSafe(position[1]+diagonal[1], position[2]+diagonal[2], profile, radius, margin) {
				if stumpHome {
					returningHome := true
					stumpPendingReference := 0
					TokenGatherTrace("Stump: leaving the gathering spot for a nearby token.", "stump-pursuit", 0)
				}
				poseTrusted := false
				if !TokenWalkVector(hwnd, diagonal, position, &variance) {
					movementUncertain := true, blockedSince := A_TickCount, nextReferenceCheck := 0
					variance := Max(variance, 0.36)
					TokenGatherNote("Diagonal token movement could not be measured; reacquiring position.")
					break
				}
				moved := true
				movementEnded := A_TickCount
				if stumpHome
					nextReferenceCheck := 0
				if telemetry
					telemetry.moves++, telemetry.pursuitMoves++, pursuitStarted := true
				TokenGatherTrace("Following token diagonally.", "target-moved", 750)
				target := TokenRemainingPath(target, decision.target, position)
				if mode = "Hunt" {
					; Reaching a target is independent of whether the last frame had a visual fix.
					if TokenRememberApproach(decision.target, position, recentAttempts) {
						nextReferenceCheck := 0
						break
					}
					; Finish a short off-axis approach before the next scan. A longer
					; move still needs a new observation and an updated safety margin.
					if !TokenCanFinishDiagonal(target,diagonal,motionVerified) {
						nextReferenceCheck := 0
						break
					}
				}
			}
		}
		partial := false
		travelStart := position.Clone()
		for leg, step in target {
			if A_TickCount >= deadline || !WinActive("ahk_id " hwnd) {
				if action = "target"
					TokenGatherTrace("Candidate selected but input was deferred: scan deadline or window focus.", "target-deferred", 1000)
				break 2
			}
			axis := step[1]
			amount := wholeField && action = "target" ? FieldBoundedLeg(step[2],motionVerified ? 1.85 : 1.20) : step[2]
			if stumpHome {
				; A diagonal leg increases uncertainty. Trim the last few pixels
				; instead of cancelling the entire approach near the radius.
				amount := TokenStumpLeg(position, axis, amount, radius, 0.12 + Sqrt(variance))
				if Abs(amount) < 0.06
					continue
			}
			prior := position[axis]
			partial := partial || Abs(amount-step[2]) > 0.01
			x := position[1] + (axis = 1 ? amount : 0)
			y := position[2] + (axis = 2 ? amount : 0)
			safe := action = "return" ? TokenInsideField(x, y, profile)
				: TokenPointSafe(x, y, profile, radius, 0.12 + Sqrt(variance))
			if !safe {
				if action = "target"
					TokenGatherTrace("Candidate selected but the next step failed the boundary check.", "target-deferred", 1000)
				break 2
			}
			inputDelay := A_TickCount-scanStart
			if stumpHome && !returningHome {
				returningHome := true
				stumpPendingReference := 0
				TokenGatherTrace("Stump: leaving the gathering spot for a nearby token.", "stump-pursuit", 0)
			}
			poseTrusted := false
			if !TokenWalkStep(hwnd, axis, amount, position, &variance) {
				movementUncertain := true, blockedSince := A_TickCount
				variance := Max(variance, 0.36)
				nextReferenceCheck := 0
				TokenGatherNote("Token movement could not be measured; reacquiring position.")
				break 2
			}
			moved := true
			movementEnded := A_TickCount
			if stumpHome
				nextReferenceCheck := 0
			if telemetry {
				telemetry.moves++
				if action = "target" && !pursuitStarted
					telemetry.pursuitMoves++, pursuitStarted := true
			}
			if action = "target" && leg = 1
				TokenGatherTrace("Following token from current position (started after " inputDelay
					" ms, estimated " Round(Abs(position[axis]-prior),2) " tiles).", "target-moved", 750)
		}
		if stumpHome && action = "target" {
			if TokenRememberApproach(decision.target, position, recentAttempts) {
				pickupCheck := {target:decision.target, reached:A_TickCount, samples:0, sample:pendingSample}
				TokenGatherTrace("Stump: reached estimated token point. Checking return path.", "stump-arrival", 0)
				Sleep 120
				if pendingSample {
					arrival := TokenCaptureFrame(hwnd, profile, scanRadius)
					if arrival {
						try Gdip_SaveBitmapToFile(arrival.bitmap, TokenRoot() "\settings\stump-arrival-" pendingSample ".png")
						finally Gdip_DisposeImage(arrival.bitmap)
					}
					pendingSample := 0
				}
			}
			nextReferenceCheck := 0
			break
		}
		if action = "target" && !partial {
			if TokenRememberApproach(decision.target, position, recentAttempts) && mode = "Hunt" {
				nextReferenceCheck := 0
				break
			}
		} else if action = "return"
			break
		if (mode = "Roam" && Abs(target[1][2]) > 1.85)
			|| (wholeField && !motionVerified)
			|| (mode = "Hunt" && profile.camera && (position[1]-travelStart[1])**2+(position[2]-travelStart[2])**2 >= 1.10**2) {
			nextReferenceCheck := 0
			break
		}
	}
	Sleep (moved ? (wholeField ? 10 : 45) : 110)
}

TokenRequestReturn(owner) {
	if !owner
		return false
	hidden := A_DetectHiddenWindows
	DetectHiddenWindows true
	try return MacroIpc.Send(0x5561, 0, DllCall("GetCurrentProcessId"), 0, "", owner, 500) = 1
	catch
		return false
	finally DetectHiddenWindows hidden
}

TokenWorkerError(error, mode) {
	SplitPath error.File, &filename
	TokenGatherTrace("Tracking worker error (" mode "): " error.Message " at " filename ":" error.Line, "worker-error", 0)
	ExitApp 1
}

TokenWorkerExit(reason, code) {
	TokenGatherTrace("Tracking worker ended (" reason ", code " code ").", "worker-exit", 0)
}

TokenGatherTrace(message, event := "anchor", interval := 5000) {
	static last := Map()
	if A_TickCount-last.Get(event, 0) < interval
		return
	last[event] := A_TickCount
	try FileAppend FormatTime(, "yyyy-MM-dd HH:mm:ss") " " message "`n", TokenRoot() "\settings\token_pattern.log"
}

TokenGatherNote(message) {
	static last := ""
	if message != last {
		last := message
		try FileAppend FormatTime(, "yyyy-MM-dd HH:mm:ss") " " message "`n", TokenRoot() "\settings\token_pattern.log"
	}
	Sleep 450
}

TokenScreenToTiles(profile, x, y) {
	x -= profile.footX, y -= profile.footY
	return [(profile.yy*x - profile.yx*y)/profile.det, (profile.xx*y - profile.xy*x)/profile.det]
}

TokenTargetDelta(profile, x, y) {
	if !profile.HasOwnProp("groundOrigin") || !profile.groundOrigin
		return TokenScreenToTiles(profile,x,y)
	point := ProjectGroundPixel(profile.projection,x,y)
	return point ? [point.x-profile.groundOrigin.x,point.y-profile.groundOrigin.y] : 0
}

TokenPointSafe(x, y, profile, radius, margin := 0) {
	remaining := radius-margin
	return remaining > 0 && x*x+y*y <= remaining*remaining && TokenInsideField(x, y, profile, margin)
}

TokenInsideField(x, y, profile, margin := 0) {
	edge := 0.35+margin
	return x >= profile.left+edge && x <= profile.right-edge && y >= profile.back+edge && y <= profile.front-edge
}

AutoFieldRetreat(p,pos,fix,margin) {
	if margin>.93 || !TokenInsideField(pos[1],pos[2],p,margin)
		return 0
	first:=Abs(pos[1]-fix[1])>=Abs(pos[2]-fix[2]) ? 1 : 2
	for axis in [first,3-first] {
		d:=fix[axis]-pos[axis]
		if Abs(d)<.45
			continue
		dest:=pos.Clone(),step:=Max(-1.1,Min(1.1,d))
		dest[axis]+=step
		if TokenInsideField(dest[1],dest[2],p,margin+.06)
			return [axis,step]
	}
	return 0
}

TokenCenterPath(position) {
	first := Abs(position[1]) >= Abs(position[2]) ? 1 : 2
	steps := []
	for axis in [first, 3-first] {
		if Abs(position[axis]) >= 0.06
			steps.Push([axis, -position[axis]])
	}
	return steps
}

; At 1920px a single 6px matching cell spans 0.26 tiles on the depth axis.
TokenAtStumpHome(position) => Max(Abs(position[1]), Abs(position[2])) <= 0.30

TokenCheckAfterReturn(check, candidates, profile, position, tick, frame) {
	if tick-check.reached > 3000
		return "Return took too long to check the token."
	target := check.target
	discX := target.HasOwnProp("discX") ? target.discX : target.x
	discY := target.HasOwnProp("discY") ? target.discY : target.y
	if !target.token.HasOwnProp("color")
		return "Icon pickup not verified."
	for disc in candidates {
		if disc.color != target.token.color || Abs(disc.height-target.token.height) > target.token.height*0.30
			continue
		delta := TokenTargetDelta(profile,disc.x,disc.ground)
		if delta && (position[1]+delta[1]-discX)**2 + (position[2]+delta[2]-discY)**2 <= 0.40**2 {
			check.retained:=true
			return "Matching disc still visible after return."
		}
	}
	if !TokenFloorVisible(frame, target.token) {
		check.samples := 0
		return tick-check.reached >= 2100 ? "Token area occluded after return." : ""
	}
	check.samples++
	return check.samples >= 3 ? "Disc not seen in three return scans." : ""
}

TokenFloorVisible(frame, token) {
	; The snail shell and white collection flashes can hide every token
	; in the crop. Look for exposed blue or green field pixels at the target.
	count := 0
	width := Gdip_GetImageWidth(frame.bitmap), height := Gdip_GetImageHeight(frame.bitmap)
	for dy in [-0.4,-0.15,0.1,0.35,0.6] {
		y := Round(token.y-frame.top+dy*token.height)
		for dx in [-0.5,-0.25,0,0.25,0.5] {
			x := Round(token.x-frame.left+dx*token.height)
			if x < 0 || x >= width || y < 0 || y >= height
				continue
			pixel := Gdip_GetPixel(frame.bitmap,x,y)
			r := (pixel >> 16) & 255, g := (pixel >> 8) & 255, b := pixel & 255
			if (g > r+24 && g > b+16 || b > r+45 && b > g+24) && ++count >= 5
				return true
		}
	}
	return false
}

TokenStumpFloorShift(grid, patches) {
	; Require matching ground on both sides, outside the avatar and the hotbar.
	best := 0, second := 0
	Loop 9 {
		dy := A_Index-5
		Loop 15 {
			dx := A_Index-8, offset := dy*grid.columns+dx
			left := 0, right := 0, score := 0
			for patch in patches {
				agreement := TokenToneAgreement(grid,patch.tone,offset)
				if agreement < 0.76
					continue
				if patch.x < grid.columns*grid.pixelX/2
					left++
				else
					right++
				score += agreement
			}
			if left < 2 || right < 2 || left+right < 5
				continue
			if !best || score > best.score {
				second := best ? best.score : 0
				best := {x:dx*grid.pixelX, y:dy*grid.pixelY, matches:left+right, score:score, background:false}
			} else
				second := Max(second,score)
		}
	}
	return best && second < best.score*0.92 ? best : 0
}

TokenStumpLeg(position, axis, amount, radius, margin) {
	usable := Max(0, radius - margin)
	limit := Max(0, Sqrt(Max(0, usable**2 - position[3-axis]**2)) - 0.001)
	end := FieldBoundedLeg(position[axis]+amount, limit)
	return (end-position[axis])*amount > 0 ? end-position[axis] : 0
}

TokenStumpReference(measured, estimate, returningHome, movementUncertain, &pending) {
	if !measured {
		pending := 0
		return 0
	}
	; While collecting in place, matching the start view can validate it but cannot move it.
	if !returningHome
		return TokenAtStumpHome(measured) ? estimate : 0

	; Require two consecutive views before overriding the movement estimate substantially.
	if !movementUncertain && TokenAtStumpHome(estimate) = TokenAtStumpHome(measured)
		&& Max(Abs(measured[1]-estimate[1]), Abs(measured[2]-estimate[2])) <= 0.22 {
		pending := 0
		return measured
	}
	if pending && Max(Abs(measured[1]-pending[1]), Abs(measured[2]-pending[2])) <= 0.16 {
		pending := 0
		return measured
	}
	pending := measured
	return 0
}

TokenStumpHomeVector(position, profile, margin, verified) {
	; Both coordinates must approach zero. Preserve the short single-axis
	; return when the snail obscures the anchor or one component is small.
	if Min(Abs(position[1]),Abs(position[2])) < 0.30
		return 0
	leg := FieldDiagonalLeg(-position[1],-position[2],verified ? 1.85 : 1.10)
	return TokenInsideField(position[1]+leg[1],position[2]+leg[2],profile,margin) ? leg : 0
}

TokenStumpReturnStep(position, profile, margin) {
	axis := Abs(position[1]) >= Abs(position[2]) ? 1 : 2
	distance := FieldBoundedLeg(-position[axis], 1.10)
	x := position[1] + (axis = 1 ? distance : 0)
	y := position[2] + (axis = 2 ? distance : 0)
	return TokenInsideField(x, y, profile, margin) ? [axis, distance] : 0
}

TokenSweepStep(position, profile, radius, margin, &route) {
	; Sweep a rectangle inscribed in the allowed circle while preserving the field edges.
	sweepMargin := Max(margin, 0.55)
	half := (radius-sweepMargin-0.12)/Sqrt(2)
	if half < 0.18
		return 0
	pad := 0.35 + sweepMargin + 0.20
	sweep := {left:Max(profile.left, -half-pad), right:Min(profile.right, half+pad),
		back:Max(profile.back, -half-pad), front:Min(profile.front, half+pad)}
	for axis in [1, 2] {
		if Abs(position[axis]) > half + 0.14
			return [axis, FieldBoundedLeg((position[axis] > 0 ? half : -half)-position[axis], 1.85)]
	}
	return FieldCoverageStep(position, sweep, sweepMargin, 1.05, &route, 1.85)
}

TokenCanFinishDiagonal(remaining, diagonal, verified) {
	if remaining.Length != 1
		return false
	tail := Abs(remaining[1][2])
	return tail <= 0.85 && tail+Abs(diagonal[1])*Sqrt(2) <= (verified ? 1.85 : 1.10)
}

TokenRemainingPath(path, target, position) {
	remaining := []
	for step in path {
		axis := step[1]
		distance := (axis = 1 ? target.x : target.y)-position[axis]
		if Abs(distance) >= 0.22
			remaining.Push([axis, distance])
	}
	return remaining
}

TokenChoose(candidates, position, profile, radius, margin := 0, recentAttempts?, minDistance := 0.45, &decision?, approachRim := false) {
	best := 0, nearest := 999
	componentFloor := minDistance < 0.4 ? 0.16 : 0.24
	report := {avatar:0, projection:0, close:0, boundary:0, radius:0, closestOutside:1e6, allowed:Max(0,radius-margin), recent:0, route:0, target:0}
	decision := report
	if IsSet(recentAttempts) {
		while recentAttempts.Length && A_TickCount-recentAttempts[1].tick > 1400
			recentAttempts.RemoveAt(1)
	}
	for token in candidates {
		if token.HasOwnProp("edgeOn") && token.edgeOn && !token.HasOwnProp("tracked")
			continue
		if TokenAvatarOverlap(profile,token) {
			if report
				report.avatar++
			continue
		}
		delta := TokenTargetDelta(profile, token.x, token.ground)
		if !delta {
			if report
				report.projection++
			continue
		}
		spatial := token.HasOwnProp("location3d")
		if spatial {
			point := token.location3d
			spatial := (point.x-position[1]-delta[1])**2+(point.y-position[2]-delta[2])**2 <= 0.45**2
		}
		dx := Round(spatial ? point.x-position[1] : delta[1], 2)
		dy := Round(spatial ? point.y-position[2] : delta[2], 2)
		if Abs(dx) < componentFloor
			dx := 0
		if Abs(dy) < componentFloor
			dy := 0
		distance := dx*dx + dy*dy
		if distance < minDistance**2 {
			if report
				report.close++
			continue
		}
		if distance >= nearest
			continue
		x := position[1]+dx, y := position[2]+dy
		discX:=x,discY:=y
		if profile.HasOwnProp("automatic") && token.HasOwnProp("tracked") && token.tracked
			&& !TokenInsideField(x,y,profile,margin) && TokenInsideField(x,y,profile,-.35) {
			edge:=.40+margin
			px:=Max(profile.left+edge,Min(profile.right-edge,x))
			py:=Max(profile.back+edge,Min(profile.front-edge,y))
			if (px-x)**2+(py-y)**2<=.50**2 {
				x:=px,y:=py,dx:=px-position[1],dy:=py-position[2]
				if dx*dx+dy*dy<minDistance**2
					continue
			}
		}
		if !TokenInsideField(x, y, profile, margin) {
			if report
				report.boundary++
			continue
		}
		; If the disc is inside the configured circle but overlaps the
		; uncertainty margin, approach only its near side. Never expand
		; either the movement circle or the field boundary.
		if approachRim && margin <= 0.30 && x*x+y*y <= radius**2 {
			r := Sqrt(x*x+y*y), stopAt := radius-margin-0.025
			if stopAt > 0 && r > radius-margin && r-stopAt <= 0.25 {
				x *= stopAt/r, y *= stopAt/r
				dx := x-position[1], dy := y-position[2]
				if dx*dx+dy*dy < minDistance**2
					continue
			}
		}
		if !TokenPointSafe(x, y, profile, radius, margin) {
			if report {
				report.radius++
				report.closestOutside := Min(report.closestOutside,Sqrt(x*x+y*y))
			}
			continue
		}
		if IsSet(recentAttempts) && TokenRecentlyApproached(x, y, recentAttempts, token) {
			if report
				report.recent++
			continue
		}
		if TokenPointSafe(x, position[2], profile, radius, margin)
			path := [[1, dx], [2, dy]]
		else if TokenPointSafe(position[1], y, profile, radius, margin)
			path := [[2, dy], [1, dx]]
		else {
			if report
				report.route++
			continue
		}
		steps := []
		for step in path {
			if step[2]
				steps.Push(step)
		}
		if steps.Length {
			best := steps, nearest := distance
			if report
				report.target := {token:token, x:x, y:y, spatial:spatial, discX:discX, discY:discY}
		}
	}
	return best
}

TokenAvatarOverlap(profile, token) {
	; Ignore shapes over the character and their equipment near the projected foot.
	if !token.HasOwnProp("disc")
		return false
	scale := profile.HasOwnProp("xx") ? Max(.55,Min(1.8,Abs(profile.xx)/52)) : 1
	dx := (token.x-profile.footX)/scale, dy := (token.y-profile.footY)/scale
	return (dx/60)**2+((dy+32)/48)**2 <= 1
		&& token.ground >= profile.footY-46*scale && token.ground <= profile.footY+20*scale
}

TokenDecisionSummary(decision) {
	return "avatar overlap " decision.avatar ", too close " decision.close
		. ", field boundary " decision.boundary ", radius " decision.radius
		. (decision.radius ? Format(" (nearest {:.2f}, allowed {:.2f} tiles)",decision.closestOutside,decision.allowed) : "")
		. ", recently approached " decision.recent
		. ", projection " decision.projection ", route " decision.route
}

TokenRecentlyApproached(x, y, attempts, token:=0) {
	for attempt in attempts {
		if (x-attempt.x)**2 + (y-attempt.y)**2 > 0.55**2
			continue
		if token && token.HasOwnProp("tracked") && token.tracked && token.HasOwnProp("color")
			&& attempt.HasOwnProp("retryColor") && attempt.retryColor=token.color
			&& !attempt.HasOwnProp("retried") {
			token.retry:=true
			continue
		}
		return true
	}
	return false
}

TokenRememberApproach(target, position, attempts) {
	if !target || (target.x-position[1])**2+(target.y-position[2])**2 > 0.30**2
		return false
	attempt:={x:target.x,y:target.y,tick:A_TickCount}
	if target.HasOwnProp("token") && target.token.HasOwnProp("retry")
		attempt.retried:=true
	attempts.Push(attempt)
	return true
}

TokenWalkStep(hwnd, axis, amount, position, &variance) {
	global FwdKey, BackKey, LeftKey, RightKey
	key := (axis = 1) ? (amount > 0 ? RightKey : LeftKey) : (amount > 0 ? FwdKey : BackKey)
	distance := TokenMove(hwnd, Abs(amount), key)
	if !distance
		return false
	position[axis] += amount > 0 ? distance : -distance
	; Allow for input timing and speed-estimation error between visual checks.
	variance += (0.075 + 0.02*distance)**2
	return true
}

TokenWalkVector(hwnd, delta, position, &variance) {
	global FwdKey, BackKey, LeftKey, RightKey
	distance := TokenMove(hwnd, Abs(delta[1])*Sqrt(2),
		delta[1]>0 ? RightKey : LeftKey, delta[2]>0 ? FwdKey : BackKey)
	if !distance
		return false
	component := distance/Sqrt(2)
	position[1] += delta[1]>0 ? component : -component
	position[2] += delta[2]>0 ? component : -component
	variance += (0.10+0.03*distance)**2
	return true
}

TokenMove(hwnd, distance, key, secondKey := "") {
	if !WinActive("ahk_id " hwnd)
		return 0
	static frequency := 0, init := DllCall("QueryPerformanceFrequency", "Int64*", &frequency)
	travelled := 0.0, goal := distance*4, lastSpeed := 0.0, deadline := A_TickCount + 3000
	previous := WalkCounter()
	try {
		SendInput "{Blind}{" key " down}" (secondKey != "" ? "{" secondKey " down}" : "")
		while travelled < goal {
			if !WinActive("ahk_id " hwnd) || A_TickCount >= deadline
				return 0
			speed := DetectMovespeed(&started := 0, &finished := 0)
			current := WalkCounter()
			seconds := (current-previous)/frequency
			; A long gap may include a pause with the movement key released.
			if speed <= 0 || speed >= 10000000 || seconds > 0.2 || seconds < 0
				return 0
			travelled += (lastSpeed ? (lastSpeed+speed)/2 : speed)*seconds
			previous := current
			lastSpeed := speed
			if goal-travelled > speed*0.016
				Sleep 5
		}
	} finally {
		released := WalkCounter()
		SendInput "{Blind}{" key " up}" (secondKey != "" ? "{" secondKey " up}" : "")
	}
	tail := (released-previous)/frequency
	return WinActive("ahk_id " hwnd) && tail >= 0 && tail <= 0.2 ? (travelled+tail*lastSpeed)/4 : 0
}

TokenCapture(hwnd, profile, radius, focusOnly := false) {
	frame := TokenCaptureFrame(hwnd, profile, radius)
	if !frame
		return []
	try return focusOnly ? TokenDetectFocus(frame.bitmap, frame.left, frame.top) : TokenDetectDiscs(frame.bitmap, frame.left, frame.top)
	finally Gdip_DisposeImage(frame.bitmap)
}

TokenCaptureFrame(hwnd, profile, radius) {
	if !WinActive("ahk_id " hwnd) || !GetRobloxClientPos(hwnd) || windowWidth != profile.width || windowHeight != profile.height
		return 0
	; At 800px a four-tile search needs the whole disc plus the
	; projected ground displacement. Avoid cutting off the outer rim.
	horizontal := Min(windowWidth*(profile.HasOwnProp("automatic") ? .21 : .16), radius*(Abs(profile.xx)+Abs(profile.yx))+35)
	vertical := Min(windowHeight*0.19, radius*(Abs(profile.xy)+Abs(profile.yy))+45)
	left := Max(0, Round(profile.footX-horizontal))
	top := Max(105, Round(profile.footY-vertical))
	right := Min(windowWidth, Round(profile.footX+horizontal))
	bottom := Min(Floor(windowHeight*0.86), Round(profile.footY+vertical))
	if (right-left < 40 || bottom-top < 40)
		return 0
	bitmap := Gdip_BitmapFromScreen((windowX+left) "|" (windowY+top) "|" (right-left) "|" (bottom-top))
	if !bitmap
		return 0
	return {bitmap:bitmap, left:left, top:top}
}

TokenDetectDiscs(bitmap, left := 0, top := 0) {
	static grid := Buffer(0), visited := Buffer(0)
	step := 3
	bitmapWidth := Gdip_GetImageWidth(bitmap), bitmapHeight := Gdip_GetImageHeight(bitmap)
	columns := bitmapWidth // step, rows := bitmapHeight // step
	if columns < 6 || rows < 6 || Gdip_LockBits(bitmap, 0, 0, bitmapWidth, bitmapHeight, &stride := 0, &scan := 0, &data := 0, 1)
		return []
	if grid.Size != columns*rows {
		grid := Buffer(columns*rows)
		visited := Buffer(columns*rows, 0)
	} else
		DllCall("ntdll\RtlZeroMemory", "Ptr", visited.Ptr, "UPtr", visited.Size)
	try {
		Loop rows {
			y := A_Index-1
			Loop columns {
				x := A_Index-1
				pixel := NumGet(scan, (1+y*step)*stride+(1+x*step)*4, "UInt")
				NumPut("UChar", TokenDiscColor(pixel), grid, y*columns+x)
			}
		}
	} finally Gdip_UnlockBits(bitmap, &data)

	results := []
	faces := []
	Loop grid.Size {
		index := A_Index-1, color := NumGet(grid, index, "UChar")
		if !color || NumGet(visited, index, "UChar")
			continue
		queue := [index], cursor := 1
		NumPut("UChar", 1, visited, index)
		xLow := columns, yLow := rows, xHigh := 0, yHigh := 0
		while cursor <= queue.Length {
			cell := queue[cursor++], x := Mod(cell, columns), y := cell // columns
			xLow := Min(xLow, x), yLow := Min(yLow, y), xHigh := Max(xHigh, x), yHigh := Max(yHigh, y)
			if x > 0
				TokenDiscEnqueue(queue, grid, visited, cell-1, color)
			if x+1 < columns
				TokenDiscEnqueue(queue, grid, visited, cell+1, color)
			if y > 0
				TokenDiscEnqueue(queue, grid, visited, cell-columns, color)
			if y+1 < rows
				TokenDiscEnqueue(queue, grid, visited, cell+columns, color)
		}
		if queue.Length < 18 || xHigh-xLow > 37 || yHigh-yLow > 45
			continue
		blockWidth := xHigh-xLow+1, blockHeight := yHigh-yLow+1
		if color = 3 && blockHeight >= 12 && blockHeight <= 30
			&& blockWidth >= 3 && blockWidth <= blockHeight*0.52
			&& queue.Length >= 0.44*blockWidth*blockHeight {
			x := left+(xLow+xHigh)*step/2+1, y := top+(yLow+yHigh)*step/2+1
			edge := {x:x, y:y, ground:y+blockHeight*step/2, width:blockWidth*step, height:blockHeight*step,
				disc:true, color:color, edgeOn:true}
			faces.Push(edge)
			continue
		}
		for trim in [1, 0.81, 0.65] {
			bottom := yLow+(yHigh-yLow)*trim
			count := 0, lo := columns, hi := 0, last := yLow
			for cell in queue {
				y := cell // columns
				if y <= bottom {
					x := Mod(cell, columns), lo := Min(lo, x), hi := Max(hi, x), last := Max(last, y), count++
				}
			}
			width := hi-lo+1, height := last-yLow+1
			if width < 6 || width > 34 || height < 6 || height > 32 || Max(width,height) > 2.15*Min(width,height)
				continue
			fill := count/(width*height)
			if fill < 0.25 || fill > 0.88
				continue
			cx := (lo+hi)/2, cy := (yLow+last)/2
			if !TokenDiscRim(grid, columns, rows, cx, cy, width/2, height/2, color)
				continue
			x := left+cx*step+1, y := top+cy*step+1
			disc := {x:x, y:y, ground:y+height*step*0.5, width:width*step, height:height*step,
				disc:true, color:color}
			results.Push(disc)
			if color=8 || ((color = 3 || color = 6) && disc.height >= 26) || ((color=11 || color=5) && disc.height>=24 && disc.width<=disc.height*1.18)
				faces.Push(disc)
			break
		}
	}
	if faces.Length {
		TokenInspectFaces(bitmap,faces,left,top)
		i:=results.Length
		while i>0 {
			if results[i].HasOwnProp("grass") && results[i].grass
				results.RemoveAt(i)
			i--
		}
		for disc in faces {
			if disc.HasOwnProp("edgeOn") && disc.HasOwnProp("goldRim") && disc.goldRim
				results.Push(disc)
		}
	}
	return results
}

TokenInspectFaces(bitmap, discs, left, top) {
	width := Gdip_GetImageWidth(bitmap), height := Gdip_GetImageHeight(bitmap)
	if Gdip_LockBits(bitmap,0,0,width,height,&stride:=0,&scan:=0,&data:=0,1)
		return
	try {
		for disc in discs {
			bright := 0, dark := 0, dimBright := 0, dimDark := 0, olive:=0, saturated:=0, glyph:=0, grass:=0
			for dy in [-0.34,-0.25,-0.15,0,0.15,0.25,0.34] {
				y := Round(disc.y-top+dy*disc.height)
				for dx in [-0.34,-0.25,-0.15,0,0.15,0.25,0.34] {
					x := Round(disc.x-left+dx*disc.width)
					if x < 0 || x >= width || y < 0 || y >= height
						continue
					pixel := NumGet(scan,y*stride+x*4,"UInt")
					r := (pixel >> 16)&255, g := (pixel >> 8)&255, b := pixel&255
					if disc.color=8 {
						grass+=g>r*1.20 && g>b*1.20 && g<185 && Min(r,b)>20
						continue
					}
					if disc.color=11 || disc.color=5 {
						primary:=disc.color=11 ? b : r
						secondary:=disc.color=11 ? r : b
						if primary>=112 && secondary<=primary*.30 && g<=primary*.43
							saturated++
						if Min(r,g,b)>=98 && Max(r,g,b)-Min(r,g,b)<=38
							glyph++
						continue
					}
					; A dim honey disc has a yellow-green rim around an amber icon.
					if g>=90 && g>=r && g<=1.22*r && b<=.45*g
						olive++
					if r >= 175 && g >= 125 && g <= 235 && r-g >= 10 && g-b >= 85
						bright++
					else if r >= 65 && r <= 185 && g >= 45 && g <= 135 && r-g >= 10 && g-b >= 35
						dark++
					if r >= 110 && r < 175 && g >= 0.50*r && g <= 0.91*r && b < 0.31*g
						dimBright++
					else if r >= 43 && r < 110 && g >= 0.48*r && g <= 0.86*r && b < 0.65*g
						dimDark++
				}
			}
			if disc.color=8 {
				; A depleted tile can be outlined by nearby moving bees.
				; Keep green discs with a distinct glyph or a saturated face.
				disc.grass:=grass>=42
				continue
			}
			if disc.color=11 || disc.color=5 {
				disc.glyphFace:=saturated>=19 && glyph>=5 && glyph<=25
				continue
			}
			disc.goldFace := disc.color=6 ? (olive>=9 && dimBright>=10 && disc.width<=disc.height*1.23)
				: (bright >= 7 && dark >= 8) || (dimBright >= 8 && dimDark >= 9)
			if disc.HasOwnProp("edgeOn") {
				disc.goldRim := (bright+dark >= 18 && bright >= 5) || (dimBright+dimDark >= 20 && dimBright >= 6)
				disc.goldFace := false
			}
		}
	} finally Gdip_UnlockBits(bitmap,&data)
}

TokenDiscEnqueue(queue, grid, visited, index, color) {
	if !NumGet(visited, index, "UChar") && NumGet(grid, index, "UChar") = color {
		NumPut("UChar", 1, visited, index)
		queue.Push(index)
	}
}

TokenDiscColor(pixel) {
	r := (pixel >> 16) & 255, g := (pixel >> 8) & 255, b := pixel & 255
	bright := Max(r,g,b), dark := Min(r,g,b)
	if bright <= 59
		return 1
	if dark >= 169 && bright-dark <= 55
		return 2
	if bright < 100 || bright-dark < 55
		return 0
	if r >= g && r >= b
		return g-b >= 35 ? 3 : b-g >= 35 ? 4 : 5
	if g >= b
		return r-b >= 35 ? 6 : b-r >= 35 ? 7 : 8
	return g-r >= 35 ? 9 : r-g >= 35 ? 10 : 11
}

TokenDiscSample(grid, columns, rows, x, y) {
	x := Round(x), y := Round(y)
	return (x >= 0 && x < columns && y >= 0 && y < rows) ? NumGet(grid, y*columns+x, "UChar") : 0
}

TokenDiscRim(grid, columns, rows, cx, cy, rx, ry, color) {
	static spokes := [[1,0],[.924,.383],[.707,.707],[.383,.924],[0,1],[-.383,.924],[-.707,.707],[-.924,.383],
		[-1,0],[-.924,-.383],[-.707,-.707],[-.383,-.924],[0,-1],[.383,-.924],[.707,-.707],[.924,-.383]]
	inner := 0, edges := 0, corners := 0
	for spoke in spokes {
		x := spoke[1]*rx, y := spoke[2]*ry
		if TokenDiscSample(grid, columns, rows, cx+x*.8, cy+y*.8) = color {
			inner++
			if TokenDiscSample(grid, columns, rows, cx+x*1.2, cy+y*1.2) != color
				edges++
		}
	}
	if inner < 10 || edges < 9
		return false
	for x in [-.88,.88] {
		for y in [-.88,.88] {
			if TokenDiscSample(grid, columns, rows, cx+x*rx, cy+y*ry) = color
				corners++
		}
	}
	return corners <= 1
}

TokenCreateAnchor(hwnd, profile, position?, includeFloor:=false) {
	grid := TokenSceneGrid(hwnd, profile)
	if !grid
		return 0
	anchor := TokenSceneReference(grid, profile, position?)
	; A projected Stump anchor needs the same independent side patches
	; as a manually calibrated one when the snail covers the center.
	if anchor && (includeFloor || !anchor.HasOwnProp("ground"))
		anchor.floor := TokenStumpFloorPatches(grid)
	return anchor
}

TokenStumpFloorPatches(grid) {
	return TokenScenePatches(grid, [0.20,0.29,0.38,0.62,0.71,0.80], [0.66,0.76,0.85])
}

TokenAnchorOffset(hwnd, profile, reference, predictedX, predictedY, variance) {
	grid := TokenSceneGrid(hwnd, profile)
	return grid ? TokenSceneOffset(grid, reference, predictedX, predictedY, variance) : 0
}

TokenPotPosition(base, reference, estimate, profile, radius, variance, &pending, stopped := false) {
	x := reference.x-base.x, y := reference.y-base.y
	dx := x-estimate[1], dy := y-estimate[2]
	limit := Min(1.20,0.55+Sqrt(variance))
	; Only a stationary character can use the wider recovery window.
	wide := stopped && dx**2+dy**2 > limit**2
	if wide
		limit := Min(2.10,0.65+2*Sqrt(variance))
	if dx**2+dy**2 > limit**2 || !TokenPointSafe(x,y,profile,radius,0.35) {
		pending := 0
		return 0
	}
	prior := pending, now := A_TickCount
	pending := {dx:dx,dy:dy,tick:now,wide:wide,count:1}
	if !prior || prior.wide != wide || now-prior.tick > 1800
		return 0
	if (prior.dx-dx)**2+(prior.dy-dy)**2 > (wide ? 0.18 : 0.36)**2
		return 0
	pending.count := prior.count+1
	if wide && pending.count < 3
		return 0
	return [x+(prior.dx-dx)/2, y+(prior.dy-dy)/2]
}

; Locate a stationary blue pot by its green crown and tapered base.
; The projected base, not the moving leaves, provides a ground coordinate.
TokenPotBase(bitmap, profile) {
	if !profile.groundOrigin
		return 0
	frame := GdipSearchFrame(bitmap)
	try {
		if !frame.data
			return 0
		step := Max(3,Round(profile.width/320))
		minWidth := Max(7,Round(0.95*Abs(profile.xx)/step))
		maxWidth := Max(minWidth+2,Round(3.8*Abs(profile.xx)/step))
		crowns := []
		y := Round(frame.height*0.26)
		while y < frame.height*0.70 {
			x := Round(frame.width*0.08), run := 0
			line := frame.scan+y*frame.stride
			while x < frame.width*0.92 {
				c := NumGet(line,x*4,"UInt")
				g := (c>>8)&255
				if g >= 90 && g > 2.8*((c>>16)&255) && g > 2.8*(c&255)
					run++
				else {
					if run >= minWidth && run <= maxWidth {
						cx := x-(run+1)*step/2, cluster := 0
						for group in crowns {
							if Abs(group.x-cx) <= group.w*0.55 && y-group.last <= 4*step {
								cluster := group
								break
							}
						}
						if !cluster {
							cluster := {x:cx,y:y,w:run*step,last:y,rows:0}
							crowns.Push(cluster)
						}
						if y > cluster.last
							cluster.rows++, cluster.last := y
						if run*step > cluster.w
							cluster.x := cx, cluster.w := run*step, cluster.y := y
					}
					run := 0
				}
				x += step
			}
			y += step
		}
		base := 0
		for crown in crowns {
			if crown.rows < 3 || crown.rows*step < crown.w*0.20
				continue
			y := crown.last+step, count := 0, bottom := 0, sumX := 0
			while y < Min(frame.height*0.88,crown.last+crown.w*1.28) {
				x := Round(crown.x-0.38*crown.w), blue := 0, total := 0
				while x <= crown.x+0.38*crown.w && x < frame.width {
					c := NumGet(frame.scan,y*frame.stride+x*4,"UInt")
					r := (c>>16)&255, g := (c>>8)&255, b := c&255
					if b > 75 && b > 1.52*g && b < 2.35*g && b > 2.32*r && g > 1.25*r && r < 90
						blue++, total += x
					x += step
				}
				if blue*step >= 0.26*crown.w {
					count++, sumX += total/blue, bottom := y
				} else if bottom && y-bottom >= 3*step
					break
				y += step
			}
			if count < 4 || count*step < crown.w*0.30 || bottom-crown.last < 0.45*crown.w
				continue
			if base
				return 0
			base := ProjectGroundPixel(profile.projection,sumX/count,bottom+step/2)
		}
		return base
	} finally frame.Close()
}

TokenSceneGrid(hwnd, profile, keepFrame := false) {
	if !WinActive("ahk_id " hwnd) || !GetRobloxClientPos(hwnd) || windowWidth != profile.width || windowHeight != profile.height
		return 0
	bitmap := Gdip_BitmapFromScreen(windowX "|" windowY "|" windowWidth "|" windowHeight)
	if !bitmap
		return 0
	grid := 0
	try {
		grid := TokenSceneEdges(bitmap)
		if grid && profile.groundOrigin
			grid.pot := TokenPotBase(bitmap,profile)
		if grid && keepFrame
			grid.bitmap := bitmap
		return grid
	} finally {
		if !grid || !keepFrame
			Gdip_DisposeImage(bitmap)
	}
}

TokenSceneEdges(bitmap) {
	width := Gdip_GetImageWidth(bitmap), height := Gdip_GetImageHeight(bitmap)
	scale := Max(4, Ceil(width/320))
	columns := width//scale, rows := height//scale
	if columns < 100 || rows < 65
		return 0
	small := Gdip_CreateBitmap(columns, rows), graphics := Gdip_GraphicsFromImage(small)
	Gdip_SetInterpolationMode(graphics, 6)
	Gdip_DrawImage(graphics, bitmap, 0, 0, columns, rows, 0, 0, width, height)
	Gdip_DeleteGraphics(graphics)
	light := Buffer(columns*rows, 0)
	try {
		if Gdip_LockBits(small, 0, 0, columns, rows, &stride := 0, &scan := 0, &data := 0, 1)
			return 0
		try {
			Loop rows {
				y := A_Index-1
				Loop columns {
					x := A_Index-1
					pixel := NumGet(scan, y*stride+x*4, "UInt")
					r := (pixel >> 16) & 255, g := (pixel >> 8) & 255, b := pixel & 255
					NumPut("UChar", (54*r+183*g+19*b)//256, light, y*columns+x)
				}
			}
		} finally Gdip_UnlockBits(small, &data)
	} finally Gdip_DisposeImage(small)

	; Night lighting reduces gradient strength without changing the terrain outlines.
	groundLight := 0, samples := 0
	y := Floor(rows*0.54)
	while y < rows*0.81 {
		x := Floor(columns*0.10)
		while x < columns*0.90 {
			groundLight += NumGet(light,y*columns+x,"UChar")
			samples++
			x += 4
		}
		y += 4
	}
	contrastFloor := Min(32,Max(18,Round((groundLight/Max(1,samples))*0.34)))
	edges := Buffer(columns*rows, 0)
	Loop rows-2 {
		y := A_Index
		Loop columns-2 {
			index := y*columns+A_Index
			dx := NumGet(light, index+1, "UChar")-NumGet(light, index-1, "UChar")
			dy := NumGet(light, index+columns, "UChar")-NumGet(light, index-columns, "UChar")
			ax := Abs(dx), ay := Abs(dy)
			if ax+ay < contrastFloor
				continue
			orientation := ax > ay*2 ? (dx > 0 ? 1 : 5)
				: (ay > ax*2 ? (dy > 0 ? 3 : 7) : (dy > 0 ? (dx > 0 ? 2 : 4) : (dx > 0 ? 8 : 6)))
			NumPut("UChar", orientation, edges, index)
		}
	}
	return {edges:edges, light:light, columns:columns, rows:rows, pixelX:width/columns, pixelY:height/rows}
}

TokenSceneReference(grid, profile?, position?) {
	if IsSet(profile) && IsSet(position) && profile.HasOwnProp("groundOrigin") && profile.groundOrigin {
		patches := TokenScenePatches(grid, [0.14,0.22,0.30,0.37,0.43,0.57,0.63,0.70,0.78,0.86],
			[0.53,0.62,0.71,0.80])
		ground := []
		for patch in patches {
			point := ProjectGroundPixel(profile.projection, patch.x, patch.y)
			if !point
				continue
			x := position[1]+point.x-profile.groundOrigin.x, y := position[2]+point.y-profile.groundOrigin.y
			; Ground just beyond the marked area can locate the player without permitting travel there.
			if x < profile.left-1.5 || x > profile.right+1.5 || y < profile.back-1.5 || y > profile.front+1.5
				continue
			patch.tile := point
			ground.Push(patch)
		}
		return ground.Length >= 5 ? {ground:ground} : 0
	}
	; Side strips span the field rim and nearby terrain. Upper strips view
	; walls and other distant features, whose parallax differs from the rim.
	near := TokenScenePatches(grid, [0.11,0.19,0.27,0.73,0.81,0.89], [0.44,0.54,0.63,0.71])
	far := TokenScenePatches(grid, [0.16,0.30,0.37,0.44,0.56,0.63,0.70,0.84], [0.20,0.30,0.38])
	return near.Length >= 4 ? {near:near, far:far} : 0
}

TokenRevisitSample(history, current, start, position, variance) {
	best := 0, rank := 0
	for sample in history {
		if sample.anchor = current || sample.variance+0.05 > variance || !sample.anchor.HasOwnProp("ground")
			continue
		distance := (sample.origin[1]-position[1])**2+(sample.origin[2]-position[2])**2
		if distance > 2.20**2 || (sample.anchor = start && distance <= 1.50**2)
			continue
		score := distance + 4*sample.variance
		if !best || score < rank
			best := sample, rank := score
	}
	return best
}

TokenStoreGroundReference(history, anchor, origin, variance) {
	; Retain the calibrated starting image while rotating out older observations.
	if history.Length >= 7
		history.RemoveAt(2)
	history.Push({anchor:anchor, origin:origin, variance:variance})
}

TokenRecoverGroundReference(grid, profile, history, current, startAnchor, position, radius, variance, latest := 0) {
	nearby := []
	samples := history
	if latest {
		samples := history.Clone()
		samples.Push(latest)
	}
	seen := Map()
	for sample in samples {
		if seen.Has(sample.anchor)
			continue
		seen[sample.anchor] := true
		dx := sample.origin[1]-position[1], dy := sample.origin[2]-position[2]
		distance := dx*dx+dy*dy
		if sample.anchor = current || (sample.anchor = startAnchor && distance <= 1.5**2) || distance > 2.6**2
			continue
		nearby.Push({sample:sample, dx:dx, dy:dy, rank:distance+2*sample.variance})
	}
	Loop Min(2, nearby.Length) {
		index := 1
		for i, option in nearby {
			if option.rank < nearby[index].rank
				index := i
		}
		option := nearby.RemoveAt(index)
		patches := option.sample.anchor.ground
		shift := TokenGroundOffset(grid, patches, profile.projection, option.dx, option.dy, variance)
		if !shift || shift.matches < Max(5,Ceil(patches.Length*0.48)) || shift.score < 0.64*shift.matches
			continue
		measured := TokenAnchorPosition(shift, option.sample.origin, position, profile, radius, variance)
		limit := Min(1.0, 0.45+1.40*Sqrt(variance))
		if measured && (measured[1]-position[1])**2+(measured[2]-position[2])**2 <= limit**2
			return {position:measured, shift:shift, sample:option.sample}
	}
	return 0
}

TokenScenePatches(grid, columns, rows) {
	patches := []
	for row in rows {
		for column in columns {
			x := Round(column*(grid.columns-1)), y := Round(row*(grid.rows-1))
			edges := [], quiet := []
			Loop 13 {
				py := y+A_Index-7
				Loop 17 {
					index := py*grid.columns+x+A_Index-9
					code := NumGet(grid.edges, index, "UChar")
					if code {
						; Isolated pixels are weaker landmarks than connected outlines.
						if NumGet(grid.edges, index-1, "UChar") = code || NumGet(grid.edges, index+1, "UChar") = code
							|| NumGet(grid.edges, index-grid.columns, "UChar") = code || NumGet(grid.edges, index+grid.columns, "UChar") = code
							edges.Push([index,code])
					} else if !NumGet(grid.edges, index-1, "UChar") && !NumGet(grid.edges, index+1, "UChar")
						quiet.Push([index,0])
				}
			}
			if edges.Length >= 13 && quiet.Length >= 26
				patches.Push({edges:TokenSceneSample(edges,18), quiet:TokenSceneSample(quiet,10),
					tone:TokenGroundTone(grid,x,y), x:(x+0.5)*grid.pixelX,y:(y+0.5)*grid.pixelY})
		}
	}
	return patches
}

TokenGroundTone(grid, x, y) {
	points := [], sum := 0
	for dy in [-5,-2,1,4] {
		for dx in [-7,-4,-1,2,5] {
			index := (y+dy)*grid.columns+x+dx
			value := NumGet(grid.light,index,"UChar")
			points.Push([index,value])
			sum += value
		}
	}
	mean := sum/points.Length, power := 0
	for point in points {
		point[2] -= mean
		power += point[2]**2
	}
	return power >= points.Length*6**2 ? {points:points, power:power} : 0
}

TokenToneAgreement(grid, tone, offset) {
	if !tone
		return 0
	sum := 0, squares := 0, product := 0
	for point in tone.points {
		value := NumGet(grid.light,point[1]+offset,"UChar")
		sum += value, squares += value**2, product += point[2]*value
	}
	power := squares-sum**2/tone.points.Length
	return power >= tone.points.Length*4**2 ? product/Sqrt(tone.power*power) : 0
}

TokenSceneSample(points, limit) {
	if points.Length <= limit
		return points
	sample := []
	Loop limit
		sample.Push(points[Floor((A_Index-0.5)*points.Length/limit)+1])
	return sample
}

TokenGroundOffset(grid, patches, projection, predictedX, predictedY, variance, &reject := "") {
	started := A_TickCount
	match := TokenGroundSearch(grid,patches,projection,predictedX,predictedY,variance,false,&reject)
	if !match && reject = "insufficient agreement between ground patches"
		match := TokenGroundSearch(grid,patches,projection,predictedX,predictedY,Min(variance,0.20),true,&reject)
	TokenGatherTrace("Ground position match took " (A_TickCount-started) " ms.", "ground-time", 15000)
	return match
}

TokenGroundSearch(grid, patches, projection, predictedX, predictedY, variance, allowTone, &reject) {
	step := 0.10
	reach := Min(9, Ceil((0.20+Sqrt(variance))/step))
	centerX := Round(predictedX/step)*step, centerY := Round(predictedY/step)*step
	minimum := Max(5, Ceil(patches.Length*0.40))
	best := 0, candidates := []
	reject := "insufficient agreement between ground patches"
	Loop 2*reach+1 {
		dy := centerY+(A_Index-reach-1)*step
		Loop 2*reach+1 {
			dx := centerX+(A_Index-reach-1)*step
			match := TokenGroundScore(grid, patches, projection, dx, dy, minimum, allowTone)
			if !match
				continue
			candidates.Push(match)
			if !best || match.score > best.score
				best := match
		}
	}
	if best {
		center := best.delta
		for dy in [-0.05,0,0.05] {
			for dx in [-0.05,0,0.05] {
				match := TokenGroundScore(grid, patches, projection, center[1]+dx, center[2]+dy, minimum, allowTone)
				if match && match.score > best.score
					best := match
			}
		}
		for match in candidates {
			if (match.delta[1]-best.delta[1])**2+(match.delta[2]-best.delta[2])**2 >= 0.48**2
				&& match.score >= best.score*0.92 {
				best := 0
				reject := "several possible positions have similar support"
				break
			}
		}
	}
	if best
		reject := ""
	return best
}

TokenGroundScore(grid, patches, projection, dx, dy, minimum, allowTone := false) {
	votes := 0, edgeVotes := 0, score := 0
	left := projection.width, right := 0, top := projection.height, bottom := 0
	for patch in patches {
		pixel := GroundTileToPixel(projection, patch.tile.x+dx, patch.tile.y+dy)
		if !pixel || pixel.x < 9*grid.pixelX || pixel.x >= (grid.columns-9)*grid.pixelX
			|| pixel.y < 7*grid.pixelY || pixel.y >= (grid.rows-7)*grid.pixelY
			continue
		x := Round((pixel.x-patch.x)/grid.pixelX), y := Round((pixel.y-patch.y)/grid.pixelY)
		offset := y*grid.columns+x
		edges := TokenSceneHits(grid.edges, patch.edges, offset)/patch.edges.Length
		if edges < 0.52 && edges >= 0.35
			edges := TokenNearbyGroundEdges(grid,patch.edges,offset)/patch.edges.Length
		quiet := TokenSceneHits(grid.edges, patch.quiet, offset)/patch.quiet.Length
		if edges >= 0.52 && quiet >= 0.50 {
			edgeVotes++
			quality := edges*0.8+quiet*0.2
		} else if allowTone && edges >= 0.24 && quiet >= 0.35 && TokenToneAgreement(grid,patch.tone,offset) >= 0.86 {
			quality := 0.65+0.12*edges
		} else
			continue
		votes++, score += quality
		left := Min(left,patch.x), right := Max(right,patch.x)
		top := Min(top,patch.y), bottom := Max(bottom,patch.y)
	}
	spread := right-left >= projection.width*0.16 && bottom-top >= projection.height*0.075
	return votes >= minimum && spread && (!allowTone || edgeVotes >= 2)
		? {delta:[dx,dy], matches:votes, score:score, background:false, toneAssisted:allowTone && edgeVotes < votes} : 0
}

TokenNearbyGroundEdges(grid, points, offset) {
	hits := 0
	for point in points {
		index := point[1]+offset, expected := point[2]
		actual := NumGet(grid.edges,index,"UChar")
		if actual = expected {
			hits++
		} else if actual && (Abs(actual-expected) = 1 || Abs(actual-expected) = 7) {
			hits += 0.6
		} else {
			normal := expected = 1 || expected = 5 ? 1 : grid.columns
			if NumGet(grid.edges,index-normal,"UChar") = expected || NumGet(grid.edges,index+normal,"UChar") = expected
				hits += 0.52
		}
	}
	return hits
}

TokenSceneOffset(grid, reference, predictedX, predictedY, variance) {
	expectedX := Round(predictedX/grid.pixelX), expectedY := Round(predictedY/grid.pixelY)
	reachX := Min(12, 4+Ceil(5*Sqrt(variance))), reachY := Min(8, 3+Ceil(3*Sqrt(variance)))
	started := A_TickCount
	near := 0
	if variance < 0.25
		near := TokenSceneMatch(grid, reference.near, expectedX, expectedY, 2, 2, 0.85)
	if !near
		near := TokenSceneMatch(grid, reference.near, expectedX, expectedY, reachX, reachY, 0.4)
	TokenGatherTrace("Scene match took " (A_TickCount-started) " ms.", "scene-time", 15000)
	if !near
		return 0
	far := 0
	if reference.far.Length >= 4 {
		far := TokenSceneMatch(grid, reference.far, Round(near.x*0.60), Round(near.y*0.60), 5, 4)
		; A distant landmark often moves less. Reject disagreement that is
		; too large for parallax, and use the rim alone if distance is occluded.
		if far && (Abs(near.x-far.x) > 2+0.75*Abs(near.x) || Abs(near.y-far.y) > 2+0.75*Abs(near.y))
			return 0
	}
	if !far && near.matches*2 < reference.near.Length
		return 0
	return {x:near.x*grid.pixelX, y:near.y*grid.pixelY, matches:near.matches, background:!!far}
}

TokenSceneMatch(grid, patches, expectedX, expectedY, reachX, reachY, coverage := 0.5) {
	maxX := Max(0, Floor(grid.columns*0.11)-11), maxY := Max(0, Floor(grid.rows*0.19)-9)
	left := Max(-maxX, expectedX-reachX), right := Min(maxX, expectedX+reachX)
	top := Max(-maxY, expectedY-reachY), bottom := Min(maxY, expectedY+reachY)
	minimum := Max(4, Ceil(patches.Length*coverage))
	best := 0, options := []
	Loop bottom-top+1 {
		dy := top+A_Index-1
		Loop right-left+1 {
			dx := left+A_Index-1, votes := 0, score := 0
			offset := dy*grid.columns+dx
			for patch in patches {
				edgeHits := TokenSceneHits(grid.edges, patch.edges, offset)
				if edgeHits*2 < patch.edges.Length
					continue
				quietHits := TokenSceneHits(grid.edges, patch.quiet, offset)
				if quietHits*2 < patch.quiet.Length
					continue
				votes++
				score += edgeHits/patch.edges.Length*0.8 + quietHits/patch.quiet.Length*0.2
			}
			if votes < minimum
				continue
			candidate := {x:dx, y:dy, matches:votes, score:score}
			options.Push(candidate)
			if !best || score > best.score
				best := candidate
		}
	}
	if !best
		return 0
	for option in options {
		if (Abs(best.x-option.x) > 1 || Abs(best.y-option.y) > 1) && option.score >= best.score*0.93
			return 0
	}
	return best
}

TokenSceneHits(edges, points, offset) {
	hits := 0
	for point in points {
		actual := NumGet(edges, point[1]+offset, "UChar"), expected := point[2]
		if actual = expected
			hits++
		else if actual && expected && (Abs(actual-expected) = 1 || Abs(actual-expected) = 7)
			hits += 0.6
	}
	return hits
}

TokenAnchorPosition(shift, origin, estimate, profile, radius, variance) {
	if !shift
		return 0
	offset := shift.HasOwnProp("delta") ? shift.delta
		: TokenScreenToTiles(profile, profile.footX+shift.x, profile.footY+shift.y)
	if shift.matches < 3 && (Abs(offset[1]) > 0.22 || Abs(offset[2]) > 0.22)
		return 0
	x := origin[1]-offset[1], y := origin[2]-offset[2]
	plausible := 0.45 + 3*Sqrt(variance)
	return TokenPointSafe(x, y, profile, radius) && (x-estimate[1])**2+(y-estimate[2])**2 <= plausible**2 ? [x, y] : 0
}

TokenDetectFocus(bitmap, left := 0, top := 0, footX?, footY?) {
	static needles := TokenFocusNeedles()
	results := []
	frame := GdipSearchFrame(bitmap)
	try {
		if !frame.data
			return results
		x1 := IsSet(footX) ? Max(0,Floor(footX-left-155)) : 0
		y1 := IsSet(footY) ? Max(0,Floor(footY-top-105)) : 0
		x2 := IsSet(footX) ? Min(frame.width,Ceil(footX-left+155)) : frame.width
		y2 := IsSet(footY) ? Min(frame.height,Ceil(footY-top+100)) : frame.height
		return TokenFindFocus(frame, needles, left, top, x1, y1, x2, y2)
	} finally frame.Close()
}

TokenFindFocus(frame, needles, left, top, x1, y1, x2, y2) {
	static greenPixel := 0
	results := []
	; Every focus mask contains this color. A single negative scan rules
	; out all scales without repeating the transparent template searches.
	if !greenPixel {
		greenPixel := Gdip_CreateBitmap(1,1)
		if greenPixel
			Gdip_SetPixel(greenPixel,0,0,0xff08df08)
	}
	count := greenPixel ? Gdip_ImageSearch(frame,greenPixel,&locations,x1,y1,x2,y2,44,,1,384) : -1
	if count = 0
		return results
	greens := 0
	if count > 0 && count < 384 {
		greens := Map()
		for hit in StrSplit(locations,"`n","`r") {
			xy := StrSplit(hit,",")
			greens[Integer(xy[2])*frame.width+Integer(xy[1])] := true
		}
	}
	for needle in needles {
		; A complete match needs both green samples at their exact spacing.
		if greens && needle.Length >= 5 && needle[5].Length > 1 {
			first := needle[5][1], last := needle[5][-1]
			offset := (last[2]-first[2])*frame.width+last[1]-first[1]
			possible := false
			for pixel in greens {
				if greens.Has(pixel+offset) {
					possible := true
					break
				}
			}
			if !possible
				continue
		}
		if Gdip_ImageSearch(frame, needle[1], &hits := "", x1, y1, x2, y2, 44, , 1, 4) <= 0
			continue
		for point in StrSplit(hits, "`n", "`r") {
			coords := StrSplit(point, ",")
			if coords.Length != 2
				continue
			x := left+Number(coords[1])+needle[2]/2, y := top+Number(coords[2])+needle[3]/2
			duplicate := false
			for hit in results {
				if Abs(hit.x-x) <= hit.height*0.45 && Abs(hit.y-y) <= hit.height*0.45 {
					duplicate := true
					break
				}
			}
			if !duplicate
				results.Push({x:x, y:y, ground:y+needle[3]*0.5, height:needle[3], icon:needle[4]})
		}
	}
	return results
}

TokenFocusNeedles() {
	path := TokenRoot() "\nm_image_assets\statmonitor\bitmaps.ahk"
	if !FileExist(path) || !RegExMatch(FileRead(path), 'i)bitmaps\["pBMfocus"\]\s*:=\s*Gdip_BitmapFromBase64\("([^"]+)"\)', &encoded)
		return []
	source := Gdip_BitmapFromBase64(encoded[1])
	if !source
		return []
	needles := []
	for height in [55, 44, 34, 25, 18] {
		for ratio in [1.0, 0.76, 0.56] {
			width := Round(height*ratio)
			mask := Gdip_CreateBitmap(width, height), samples := []
			Loop 8 {
				y := A_Index / 9.0
				Loop 8 {
					x := A_Index / 9.0
					if ((x-0.5)**2+(y-0.5)**2 > 0.16)
						continue
					sx := Round(x*119), sy := Round(y*119)
					green := TokenTemplateGreen(source, sx, sy)
					if (green != TokenTemplateGreen(source, sx-4, sy-4) || green != TokenTemplateGreen(source, sx+4, sy-4)
						|| green != TokenTemplateGreen(source, sx-4, sy+4) || green != TokenTemplateGreen(source, sx+4, sy+4))
						continue
					color := green ? 0xff08df08 : 0xff101010
					px := Round(x*(width-1)), py := Round(y*(height-1))
					Gdip_SetPixel(mask, px, py, color)
					if green
						samples.Push([px,py])
				}
			}
			needles.Push([mask, width, height, "focus", samples])
		}
	}
	Gdip_DisposeImage(source)
	return needles
}

TokenTemplateGreen(bitmap, x, y) => ((Gdip_GetPixel(bitmap, x, y) >> 8) & 255) >= 180
