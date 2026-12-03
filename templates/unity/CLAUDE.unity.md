<!-- arch:unity:start — AI 개발 아키텍쳐 유니티 덧붙임. 설치·업데이트할 때 이 구간만 다시 씁니다. -->
## 유니티 덧붙임 (AI 개발 아키텍쳐)

### 에디터와 레인
- 에디터 하나를 여러 에이전트가 같이 쓸 수 없다. 열린 에디터(또는 에디터 MCP)에 붙어야 하는 티켓은 **메인 작업 폴더에서 워커 하나씩**만 한다.
- 엔진 없이 확인되는 티켓(규칙·데이터·AI, `dotnet test` 등)은 워크트리에서 동시에 해도 된다. 워크트리에서 유니티 배치 테스트를 돌리면 첫 임포트(Library)가 오래 걸리니, 도입 전에 시간을 재고 티켓 묶음 표에 「어디서」와 이유를 적는다.
- 화면 확인이 필요 없는 티켓은 에디터가 꺼져 있으면 띄우지 않고 배치 모드로 게이트를 돌린다. 화면 확인(플레이 모드, 스크린샷)이 완료 기준인 티켓만 에디터를 쓴다.
- 배치 모드는 에디터가 그 프로젝트를 열고 있으면 실패한다. 그때는 에디터 MCP로 돌리거나 저장소 밖 사본에서 돌리고, 어느 쪽으로 돌렸는지 보고에 적는다.
- 에디터 자동 새로고침이 꺼져 있으면 파일을 바꾼 뒤 꼭 다시 컴파일을 부른다. 사람에게 창 클릭을 부탁하지 않는다.

### 미뤄 두는 것에 더함
- `ProjectSettings/`, `Packages/manifest.json`, Unity 패키지 추가, 프로젝트 설정 변경은 공용 설정이다. 티켓 안에서 하지 않고 그 티켓을 미뤄 두고 묻는다.

### 코드 규칙에 더함
- 규칙 코드는 `UnityEngine`을 참조하지 않는다 (asmdef `noEngineReferences`, 또는 엔진 없이 컴파일되는 테스트 프로젝트로 막는다). `UnityEngine.Random`, 규칙 코드의 `Time.deltaTime` 직접 사용 금지.
- 도메인 리로드를 끈 프로젝트(Enter Play Mode Options)는 static 값이 플레이 사이에 남는다. 꼭 필요하면 `[RuntimeInitializeOnLoadMethod(RuntimeInitializeLoadType.SubsystemRegistration)]`로 초기화한다.
- 씬·프리팹 YAML을 직접 고치는 것은 최소화한다. 가능하면 코드나 데이터로 조립한다. 씬·프리팹은 동시에 한 레인만.
- 에셋 직렬화는 Force Text, 바이너리 에셋(텍스처, 사운드, 모델, 폰트)은 Git LFS.

### 게이트 예 (프로젝트 칸 「게이트」에 맞게 고쳐 쓴다)
- EditMode 배치 테스트: `"<Unity.exe 경로>" -batchmode -projectPath . -runTests -testPlatform EditMode -testResults Logs/editmode.xml -logFile Logs/test.log` 실패 0
- 컴파일만: `"<Unity.exe 경로>" -batchmode -nographics -quit -projectPath . -logFile Logs/compile.log` 종료 코드 0
<!-- arch:unity:end -->
