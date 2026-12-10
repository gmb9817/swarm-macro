#Requires AutoHotkey v2.0
#NoTrayIcon

path := A_ScriptDir "\..\settings\hunt_live.tsv"
single := A_Args.Has(1) && A_Args[1] = "--once"
phases := Map("starting","시작 중", "visual","화면 확인", "estimated","이동 추정",
	"waiting","위치 재확인 중", "returning","벌집 복귀 중", "stopped","정지")
previous := ""
Loop {
	try {
		line := FileRead(path,"UTF-8")
		updated := FileGetTime(path,"M")
	} catch {
		if previous != "waiting" {
			FileAppend("Hunt 시작을 기다리는 중입니다. Roblox 창을 활성 상태로 유지하세요." Chr(10),"*","UTF-8-RAW")
			previous := "waiting"
		}
		if single
			break
		Sleep 1000
		continue
	}
	fields := StrSplit(line,Chr(9))
	if fields.Length < 12 || !RegExMatch(fields[1],"^\d+$") || !phases.Has(fields[3]) {
		FileAppend("Hunt 기록을 읽을 수 없습니다." Chr(10),"*","UTF-8-RAW")
		break
	}
	finished := fields[3] = "stopped" || !ProcessExist(Integer(fields[1]))
	sampleAge := Max(0,DateDiff(A_Now,updated,"Seconds"))
	stale := !finished && sampleAge >= 5
	key := line ":" finished ":" stale
	if key != previous {
		state := finished ? "정지" : stale ? "새 기록 대기 중" : phases[fields[3]]
		target := fields.Length >= 16 && IsNumber(fields[16])
			? " · 최근 3D 토큰 X " fields[13] " Y " fields[14] " Z " fields[15]
				. " (" Round(fields[16]+sampleAge,1) "초 전)"
			: ""
		FileAppend(fields[2] " · " fields[4] "초 · " state " · 위치 X " fields[5] " Y " fields[6] "칸"
			. " · 후보 " fields[7] " / 검증 관측 " fields[8] " · 추적 이동 " fields[10] "/" fields[9]
			. " · 복구 " fields[11] " · 대기 " fields[12] target Chr(10),"*","UTF-8-RAW")
		previous := key
	}
	if single
		break
	Sleep 1000
}
