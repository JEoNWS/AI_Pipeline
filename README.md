# AI 개발 아키텍쳐

AI 코딩 에이전트로 게임을 만들 때 쓰는 개발 구조를 프로젝트에 한 번에 설치하는 묶음이다. Notion 「AI 개발 아키텍쳐 (3판)」을 Claude Code에서 돌아가는 파일로 옮겼다. 다른 묶음 없이 혼자 설치된다.

> 사람은 앞(무엇을 왜 만들지)과 뒤(재미있는지)를 맡고, 가운데(구현과 검증)는 AI가 자동 게이트 아래에서 돌린다. 사람에게 묻는 것은 앞과 뒤에 모으고, 가운데에서는 답을 기다리며 멈추지 않는다.

```bash
# 설치할 프로젝트 루트에서
rm -rf /tmp/ai-arch && git clone --depth 1 https://github.com/JEoNWS/AI_Pipeline.git /tmp/ai-arch && bash /tmp/ai-arch/install.sh && rm -rf /tmp/ai-arch
# 또는 로컬 사본에서
bash <이 저장소 경로>/install.sh <프로젝트 경로>
```

설치한 뒤 **새 Claude Code 세션**에서 `/arch-setup`을 한 번 부른다. 저장소를 읽고 프로젝트마다 다른 값을 채우고, 모르는 것만 묻는다.

## 요약

| | |
| --- | --- |
| **무엇이 설치되나** | 스킬 5개, 에이전트 정의 4개, 역할 훅과 검사 기록 훅, 합치기 전 무결성 검사, 커밋 훅, 파이프라인 파일 편집 금지, `CLAUDE.md` 공통 규칙, 문서 틀 |
| **어디에** | `.claude/skills`, `.claude/agents`, `.claude/hooks`, `.claude/settings.json`(hooks 병합, `permissions.deny` 줄 더함), `.claude/arch.json`, `CLAUDE.md`, `docs/`, git 훅 폴더 |
| **덮어쓰지 않는 것** | `CLAUDE.md` 프로젝트 칸, `.claude/arch.json`의 값, `docs/` 아래 있던 문서, 프로젝트 고유 스킬, 원래 git 훅 |
| **업데이트** | 같은 명령을 다시 실행하거나, Claude Code 안에서 `/arch-update` |
| **필요한 것** | bash(Windows는 Git Bash), git, node |
| **적용 시점** | 새 Claude Code 세션부터 |

## 한 주기

```text
/arch-plan <요청>
   ├─ 시작 전 확인 (작업 폴더 깨끗? 진행 중인 주기 없음? 게이트 명령 있음?)
   ├─ 캐묻기 ─────────────── 여기서만 묻는다
   ├─ 크면 → 정할 것 목록 (docs/decide/) 만들고 멈춤
   └─ 마지막 질문: 티켓 묶음 표 → 이대로 / 조정  = 시작 승인
                                   │
/arch-cycle  (승인 뒤 그대로 이어서) ──── 여기서부터는 기다리지 않는다
   ├─ cycle-NN 브랜치 (main, 또는 합치기 대기 중인 앞 주기 위에)
   ├─ 티켓마다: 워커 → 목표 부합 검사 → 기획이 게이트 → 저장
   │     (워크트리 티켓은 고정 슬롯에서 동시에: 앞 티켓이 합쳐지는 대로 띄우고,
   │      끝난 것부터 검사도 동시에, 통과한 순서대로 하나씩 합침)
   ├─ 막힌 티켓만 미뤄 둠, 질문은 모음
   │     (주기를 멈추는 것은 둘뿐: main·되돌릴 수 없는 일·유료 의존성이 필요할 때,
   │      저장 없이 티켓이 2번 연속 미뤄졌을 때 → 바로 보고)
   ├─ 주기 끝: 코드 정리 검사, (서버·네트워크가 바뀌었으면) 보안 검사, 게이트, 빌드
   └─ 주기 끝 보고를 cycle-NN.md에 커밋 = 합치기 대기
         → 사람: 플레이테스트, 질문에 답, main에 합침
         → 그동안 다음 /arch-plan 은 이 주기 위에 쌓아서 돈다 (합치기 대기는 한 번에 하나)
```

「진행 중」과 「합치기 대기」는 상태 파일 없이 git으로만 가른다: main에 안 합친 `cycle-NN` 브랜치의 `docs/tickets/cycle-NN.md`에 `## 주기 끝 보고`가 있으면 합치기 대기, 없으면 진행 중.

## 스킬

| 스킬 | 언제 | 하는 일 |
| --- | --- | --- |
| `/arch-plan <요청>` | 새 기능, 플레이 피드백 | 캐물어 결정을 잠그고, 티켓 묶음을 승인받고, 티켓 파일을 쓰고, `arch-cycle`로 이어 간다 |
| `/arch-plan docs/decide/<이름>.md` | 정할 것 목록을 풀 때 | 풀 수 있는 항목 하나를 맡아 종류(조사 / 시제품 / 캐묻기 / 작업)대로 풀고, 다 풀리면 티켓 묶음으로 이어 간다 |
| `/arch-correct [실수]` | 같은 지적이 두 번 나왔을 때 | 반복 실수를 분류하고, 고른 하나를 구조 → 타입 → 검사 → 테스트 중 가장 높은 단계에서 막는 티켓 묶음을 만든다. 예전 실수 코드로 잡히는지 증명이 완료 조건 |
| `/arch-cycle [cycle-NN]` | 승인된 묶음을 돌릴 때, 끊긴 주기를 이어 갈 때 | 주기 브랜치에서 티켓을 끝까지 돌리고 주기 끝 보고를 한다 |
| `/arch-setup` | 설치 직후 한 번 | `.claude/arch.json`과 `CLAUDE.md` 프로젝트 칸을 채우고, 원래 규칙과 겹치는 곳을 정리하고, 훅이 막는지 확인한다 |
| `/arch-update` | 묶음이 바뀌었을 때 | 최신판을 다시 설치한다 |

모두 사람이 부를 때만 돈다 (`disable-model-invocation: true`).

## 에이전트

| 에이전트 | 역할 | 고칠 수 있나 |
| --- | --- | --- |
| 기획 (메인 세션) | 캐묻기, 티켓 배분, 게이트 직접 실행, 저장·합치기, 결정 로그, 보고 | 문서만. 코드·데이터는 훅이 막음 |
| `worker` | 티켓 하나를 TDD로 | 예. 커밋은 워크트리 안에서만, push 금지 |
| `verifier` | 목표 부합 검사, 티켓마다. 규칙 티켓은 깊게(변이까지), 화면·연출 티켓은 버그·규칙 위반·범위 밖만 | 아니요 (수정 도구 없음) |
| `cleanup-reviewer` | 코드 정리 검사, 주기 끝. 정해진 예/아니오 질문으로 찾고(찾기 모드), 새 눈으로 확인해 걸러 낸다(반박 모드). 지적은 고침/메모/버림 | 아니요 |
| `security-reviewer` | 보안 검사, 서버·네트워크가 바뀐 주기 끝 | 아니요 |

## 장치로 막는 것

| 규칙 | 무엇이 막나 |
| --- | --- |
| ① 기획은 `plannerProtected` 폴더를 직접 고치지 않는다 (경로 없는 편집 MCP 도구도) | `.claude/hooks/role-guard.js` (PreToolUse 훅) |
| ② 서브에이전트는 push하지 않는다 | `role-guard.js` |
| ③ 서브에이전트는 워크트리 밖에서 커밋하지 않는다 | `role-guard.js` (명령의 `cd <경로> &&`·`git -C <경로>`로 실제 커밋하는 폴더를 정하고, 그 폴더가 연결된 워크트리인지 `git rev-parse`로 봄) |
| ④ 누구도 게이트를 건너뛰거나 끄지 않는다 (`--no-verify`, `-n`, 줄여 쓴 `--no-veri`, 묶은 `-nm`·`-an`, `git -c core.hooksPath=…`, `git config core.hooksPath …`) | `role-guard.js` (명령을 git 호출로 나눠 인자를 본다) |
| ⑤ 기획은 목표 부합 검사 통과 없이 주기 브랜치에 코드·데이터를 저장(커밋·워커 브랜치 합치기)하지 않는다 | `.claude/hooks/verify-record.js` (SubagentStop 훅, `verifier` 보고 첫 줄을 브랜치마다 기록) + `role-guard.js` (커밋: 통과 뒤에 바뀐 파일이 있으면 거부. 합치기: 워커 브랜치의 `gate.paths` 내용이 통과 때 기록한 내용 지문(트리)과 다르면 거부) |
| ⑤ 파이프라인 파일(`protectedPaths`)을 바꾼 워커 브랜치는 합치지 않는다 | `role-guard.js` (갈라진 곳과 워커 브랜치의 diff. 검사 통과와 상관없이, 끌 수 없다) |
| ⑥ 서브에이전트는 파이프라인 파일과 git 폴더 안 파일(검사 기록)을 고치지 않는다 | `role-guard.js` (파일이 속한 작업 트리 기준 경로로 판단) + `permissions.deny` |
| ⑦ 서브에이전트는 기존 테스트(`review.testPaths`, 기준 커밋에 있던 파일)를 덧붙이기로만 고친다 | `role-guard.js`. 사람이 판정한 파일만 허가 목록(`integrity.js allow-test`)으로 풀린다 |
| 훅·에이전트 정의·묶음 스킬·설정·훅 폴더는 누구도 편집 도구로 고치지 않는다 | `.claude/settings.json` `permissions.deny` (사람이 편집기에서, 또는 설치기가 쓴다) |
| 게이트가 실패한 코드는 커밋하지 않는다. 게이트 장치·설정·명령이 없으면 막힌다 | git `pre-commit` → `.claude/hooks/commit-gate.js`. `core.hooksPath`는 메인 작업 폴더 훅 폴더의 절대 경로이고, 게이트와 설정도 메인 작업 폴더 것을 먼저 읽는다 (워크트리 사본은 워커가 고칠 수 있다). 커밋에 안 들어가는 코드·데이터 변경이 작업 폴더에 있으면 경고 |
| 사람에게 올릴 것을 기획이 빠뜨리지 않는다 | `.claude/hooks/judgment-sources.js`: 검사 보고 전문(`verify-record.js`가 verifier·cleanup-reviewer·security-reviewer 보고를 `<git 공통 폴더>/arch/reports.jsonl`에 남김), 이번 주기 결정 로그의 「사람 판정 필요」, 두 번 이상 나온 교훈, 주기 전체 무결성 검사를 모아 주기 끝 보고에 붙인다. 커밋 훅이 원본이 없거나 고쳐졌으면 그 보고 커밋을 막는다 |
| 합치기 전에 기존 테스트 약화·테스트 수 감소를 사람에게 올린다 | `.claude/hooks/integrity.js check <워커 브랜치>` (기획이 돌림. 막지 않고 「판정할 것」으로 표시. 셸로 고친 것도 diff에 남는다) |
| 검사 에이전트는 고치지 않는다 | 에이전트 정의의 `tools` |

- 메인 세션과 서브에이전트는 훅 입력의 `agent_id`로 가른다.
- 사람이 기획에게 직접 고치라고 하면 `ARCH_ALLOW_MAIN_EDIT=1`(이름은 `allowMainEditEnv`)로 세션을 다시 띄운다.
- 셸 명령·스크립트로 파일을 쓰는 것은 ①⑥⑦이 도구 시점에 못 막는다. 그 결과는 diff에 남으므로 합칠 때 ⑤와 `integrity.js`가 다시 본다. Windows에는 OS 샌드박스가 없어 이 자리가 마지막 방어선이다. 실수를 막는 장치이지 보안 경계가 아니다.
- 막지 못하는 것: 정당한 테스트 수정과 약화의 구분(그래서 사람이 판정), 덧붙이기로 하는 약화의 일부, 티켓에 적힌 기대값 자체가 틀린 경우.

## 설정 (`.claude/arch.json`)

프로젝트마다 다른 값은 여기에만 둔다. 설치기는 없는 키만 더하고 값은 바꾸지 않는다.

| 키 | 뜻 |
| --- | --- |
| `plannerProtected` | 기획이 직접 고치면 안 되는 폴더 (예: `["Assets/_Project/", "Server/", "GameData/"]`) |
| `protectedPaths` | 파이프라인 파일 (기본 `.claude/`, `.githooks/`, `CLAUDE.md`). 서브에이전트가 못 고치고(⑥), 바꾼 워커 브랜치는 못 합친다(⑤) |
| `gate.paths` | 이 아래가 바뀐 커밋만 게이트를 돈다. 비우면 게이트 없이 간다 |
| `gate.commands` | 커밋 훅이 순서대로 돌리는 명령 (컴파일, 단위 테스트처럼 빠른 것). `gate.paths` 아래가 바뀌었는데 비어 있으면 커밋을 막는다 |
| `gate.measure.paths` / `gate.measure.commands` | 측정 기준 게이트. 이 아래가 바뀐 티켓(밸런스·측정)과 주기 끝에 기획이 돌린다. 커밋마다 돌지 않는다 |
| `gate.cycleEnd` | 주기 끝 게이트 (봇 스모크, 스크린샷 비교, 성능 예산) |
| `lanes` | 레인 이름과 동시에 몇 명(`wip`). 배열이라 재설치가 기본값으로 늘리지 않는다 |
| `review.cleanupAtCycleEnd` | 주기 끝 코드 정리 검사 (기본 true) |
| `review.securityPaths` | 이 아래가 바뀐 주기 끝에 보안 검사 |
| `review.requireVerifierBeforeSave` | ⑤의 검사 통과 확인을 켜고 끈다 (기본 true. 파이프라인 파일 확인은 꺼지지 않는다) |
| `review.testPaths` | 기존 테스트로 보는 곳 (glob). ⑦과 무결성 검사의 테스트 표시. 비어 있으면 둘 다 꺼진다 |
| `blockedEditTools` | 메인 세션에서 통째로 막는 MCP 도구 이름 (정규식) |
| `allowMainEditEnv` | ①을 끄는 환경 변수 이름 |
| `worktreeDir` | 워커 워크트리 슬롯(`slot-1`, `slot-2`, …)을 두는 곳. 슬롯은 티켓마다 지우지 않고 다시 써서 빌드 캐시가 남는다 |
| `worktreeSlots` | 슬롯 수 상한. 0이면 `lanes`의 `wip` 합 |
| `cycleBranchPrefix` | 주기 브랜치 이름 앞부분 |
| `source` | `/arch-update`가 받을 곳 (git 주소 또는 로컬 경로). 이 묶음: `https://github.com/JEoNWS/AI_Pipeline.git` |
| `installed.version` | 설치기가 적는 묶음 버전 |

## `CLAUDE.md`는 세 칸

```text
# <프로젝트> — 에이전트 규칙        ← 프로젝트 칸: /arch-setup 이 채움, 설치기가 건드리지 않음
  무엇을 만드나 · 현재 단계 · 읽을 문서 · 게이트 명령 · 레인과 폴더 · 코드 규칙 · 규칙표
<!-- arch:common:start -->          ← 공통 구간: 설치할 때마다 다시 씀
  사람의 자리 · 주기 · 에이전트 나누기 · TDD · 디버깅 · 게이트 원칙 · 문서 · 규칙표(공통)
<!-- arch:common:end -->
<!-- arch:unity:start -->           ← 유니티 덧붙임: ProjectSettings/ProjectVersion.txt 가 있으면
  에디터와 레인 · 공용 설정 · 엔진 코드 규칙 · 배치 모드 게이트 예
<!-- arch:unity:end -->
```

이미 `CLAUDE.md`가 있는 프로젝트는 공통 구간이 **끝에 덧붙는다.** 원래 규칙과 같은 말은 `/arch-setup`이 찾아서 지울지 묻는다.

## 이미 쓰던 프로젝트에 설치할 때 (OpenSea, Boxing처럼)

- 같은 이름의 에이전트 정의(`worker`, `verifier`)와 역할 훅은 공통판으로 바뀐다. 원래 내용은 git 기록에 남는다.
- **`/arch-setup` 전까지는 원래 역할 훅이 막던 폴더가 막히지 않는다** (유니티 프로젝트는 `Assets/_Project/`만 기본으로 막는다). 설치하고 바로 `/arch-setup`을 부른다.
- 원래 `pre-commit`은 `pre-commit.project`로 옮겨져 먼저 돈다. 원래 훅이 빌드·테스트를 돌리고 있었다면 `/arch-setup`이 `gate.commands`로 옮길지 묻는다.
- `core.hooksPath`가 없던 저장소는 `.githooks`로 정하고, `.git/hooks`에 있던 훅(Git LFS 등)을 그 폴더로 복사한다.

## 문서 틀 (없을 때만 만든다)

| 파일 | 내용 |
| --- | --- |
| `docs/core-fun.md` | 한 줄 재미, 결정 사항, 튜닝 기준, 아직 정하지 않은 것, 안 할 것. 사람만 고친다 |
| `docs/decision-log.md` | 결정과 미뤄 둔 티켓, 사람 판정 필요(큰 구조), 교훈 표(반복 실수 횟수). 결정은 여기 한 곳에만 |
| `docs/tests.md` | 테스트가 무엇을 지키는지 |
| `docs/tickets/README.md`, `TEMPLATE.md` | 티켓 목록과 양식 (종류: 규칙 / 화면·연출 / 섞임 / 정리. 규칙 티켓은 「입력 → 기대값」 예시) |
| `docs/data-map.md` | 같이 쓰는·저장되는·보이는 값마다 주인, 쓰는 곳, 계산 위치, 확정 시점, 확정 전에 보여 주는 것. 기획이 티켓 묶음 때 쓰고 사람이 승인한다. 코드는 이 지도를 따르고, 다르면 주기 끝 「판정할 것」에 오른다 |
| `docs/review-examples.md` | (첫 주기 끝에 기획이 만든다) 판정마다 사람이 고른 방식과 이유. 검사 에이전트가 읽는다 |

사람에게 판단을 묻는 것(주기 끝 「판정할 것」, 모아 둔 질문, 보안 지적)은 모두 **판단 형식**으로 온다: 표 한 장에 한 줄씩 번호 · 문제 · 원인 · 방식(A·B·C, 「그대로 둔다」 포함, 방식마다 대가) · 추천. 「J2 B」처럼 번호와 글자로 답한다.

## 개발

```bash
bash tests/install.sh   # 임시 저장소에 설치·재설치하고, 훅이 막고 통과시키는지 확인
```

- 버전은 `VERSION` (3판 = 3.x).
- 첫 판은 Claude Code만 지원한다. Codex 같은 다른 도구는 「도구 호출 직전 훅 + 호출한 쪽 구분 + 역할별 도구 제한」이 있으면 같은 구조로 더할 수 있다.
- 아직 없는 것: 재미 기준을 측정 테스트로 만드는 일을 돕는 스킬 (지금은 `arch-plan`이 측정 게이트가 비어 있으면 그 테스트를 만드는 티켓을 먼저 넣는 데까지), 테스트 목록(`docs/tests.md`)이 실제 테스트와 맞는지 확인하는 검사.
