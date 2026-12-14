# Swarm Macro

- Windows에서 `START.bat`를 실행하면 실제 엔진에 연결된 한국어 Swarm Macro 창이 열립니다.
- `index.html`을 파일로 직접 열면 미리보기를 사용할 수 있습니다. 실제 설정을 저장하거나 매크로를 실행할 때는 `START.bat`로 연 창을 사용하세요.
- 엔진에서 Token 채집을 사용하려면 `TOKEN-CALIBRATE.bat`를 실행합니다. 보정 순서는 [Token 패턴 설명서](TOKEN-PATTERN.md)를 참고하세요.
- `Gather → Pattern Shape`에서 `Roam`(밭 전체 순회) 또는 `Hunt`(밭 순회와 토큰 추적)를 선택할 수 있습니다. 두 방식 모두 밭 보정이 필요합니다.
- `Quests → 정규 퀘스트`를 켜면 퀘스트 창을 영어 OCR로 읽고 꽃가루와 지원하는 일반 몹 목표를 진행합니다. 검은곰은 기본 경로를 사용합니다.
- 엄마곰·판다곰·과학자곰·대퍼곰·스피릿곰·오넷의 경로는 `QUEST-ROUTE.bat`로 녹화할 수 있습니다. 매크로를 정지한 뒤 벌집 앞에서 F8, NPC에게 말을 걸 수 있는 위치에서 F9를 누릅니다. 같은 벌집·이동속도·창 크기를 사용하며, NPC 이름을 확인한 뒤에만 상호작용합니다. 전용 동작이 없는 목표는 수동 작업으로 표시합니다.
- 매크로는 배포본에 포함된 경로와 패턴만 사용합니다. 기존에 따로 넣은 AutoHotkey 패턴이나 개인 명령은 불러오지 않습니다.
- Discord 원격 명령은 허용할 사용자나 역할을 설정한 경우에만 동작합니다. 파일 전송·임의 키 입력과 원격 진단 로그 명령은 비활성화했습니다.
- 기존 설정의 Discord 인증 정보와 비공개 서버 링크는 첫 실행 때 현재 Windows 사용자 계정으로 암호화됩니다. 다른 Windows 계정에서 그 설정을 사용하려면 해당 값을 다시 입력해야 합니다.
- EXE와 ZIP 배포본은 Git 설치 없이 공식 GitHub main 브랜치의 새 버전을 확인합니다. 매크로를 정지하고 업데이트 버튼을 누르면 파일을 검증한 뒤 개인 설정을 유지하고 재시작합니다. Git으로 복제한 개발용 저장소는 Git으로 업데이트합니다.

## 원본 및 변경 사항

Natro Macro v1.1.2 기반의 비공식 수정판입니다. Copyright © Natro Team. [원본 저장소](https://github.com/NatroTeam/NatroMacro/tree/v1.1.2) · [GPLv3](LICENSE.md)

2026-12-10 기준 Token 채집과 화면 보정을 추가했습니다. 이동속도 버프, HUD, 북극곰 퀘스트, 디스펜서 쿨다운 감지도 수정했습니다.

동봉한 [AutoHotkey v2.0.12 소스 및 라이선스](https://github.com/AutoHotkey/AutoHotkey/tree/v2.0.12).
