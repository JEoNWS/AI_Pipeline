---
name: arch-setup
description: AI 개발 아키텍쳐를 설치한 뒤 한 번, 저장소를 읽어 .claude/arch.json(기획이 못 고칠 폴더, 게이트 명령, 보안 검사 범위)과 CLAUDE.md 프로젝트 칸을 채우고, 원래 있던 CLAUDE.md 규칙과 공통 규칙이 겹치는 곳을 정리하고, 역할 훅·커밋 훅이 실제로 막는지 확인한다. 모르는 것만 사람에게 묻는다. 사람이 /arch-setup 을 부를 때만 실행한다.
disable-model-invocation: true
---

# arch-setup — 이 프로젝트에 맞추기

설치 스크립트는 프로젝트를 모른다. 이 스킬이 저장소를 읽고 프로젝트마다 다른 값을 채운다. **저장소에서 알 수 있는 것은 묻지 않는다.** 사람에게는 결정만 묻는다 (한 번에 하나, 추천안과 이유).

이 스킬은 설정 파일과 문서만 고친다. 코드·데이터는 고치지 않는다.

## 1. 읽기

- `CLAUDE.md` 전체 (프로젝트 칸, `<!-- arch:common:start -->` 구간, 있으면 `<!-- arch:unity:start -->` 구간)
- `.claude/arch.json`
- 저장소 구조: 최상위 폴더, 솔루션·프로젝트 파일(`*.sln`, `*.csproj`, `package.json`, `Cargo.toml`, `go.mod` 등), 테스트 폴더, 데이터 폴더(`*.json`, ScriptableObject 등), CI 설정, 기존 git 훅(`git config core.hooksPath`, `.githooks/`, `.git/hooks/`), 엔진 표시(`ProjectSettings/ProjectVersion.txt`, `project.godot`, `*.uproject`)
- 있으면 `docs/` 아래 기존 문서(핵심 재미, 결정 로그, 테스트 목록, 컨벤션, 설계 원칙)

## 2. `.claude/arch.json` 채우기

| 키 | 무엇 | 어떻게 정하나 |
| --- | --- | --- |
| `plannerProtected` | 기획 에이전트가 직접 고치면 안 되는 폴더 (게임 코드, 서버 코드, 게임 데이터) | 코드·데이터가 있는 폴더. 문서·설정·`.claude/`는 넣지 않는다 |
| `protectedPaths` | 서브에이전트가 고치지 못하고(⑥), 바꾼 워커 브랜치는 합치지 못하는(⑤) 파이프라인 파일 | 기본 `.claude/`, `.githooks/`, `CLAUDE.md`. 훅 폴더가 다르면(`git config core.hooksPath`) 그 폴더를, 빌드 설정을 워커가 바꾸면 안 되는 파일(솔루션, 공용 빌드 속성, 테스트 실행 설정)이 있으면 더한다 |
| `gate.paths` | 이 아래 파일이 바뀐 커밋만 게이트를 돈다 | `plannerProtected` + 빌드에 영향을 주는 설정(패키지 목록, 프로젝트 설정). **비워 두면 게이트 없이 가는 것**이다 (사람에게 묻는다) |
| `gate.commands` | 커밋 훅이 순서대로 돌리는 명령. 실패하면 커밋 거부. `gate.paths` 아래가 바뀌었는데 비어 있으면 커밋을 막는다 | 빌드 → 단위 테스트. **엔진 에디터가 열려 있으면 실패하는 명령은 넣지 않는다** (커밋할 때마다 막힌다). 그런 게이트는 프로젝트 칸 「게이트」에만 적는다 |
| `review.testPaths` | 기존 테스트로 보는 곳 (glob: `**` 여러 단계, `*` 한 단계, `/`로 끝나면 그 아래 전부). 서브에이전트는 여기 있는 기존 파일을 덧붙이기로만 고치고(⑦), 합치기 전 무결성 검사가 변경을 표시한다 | 테스트 프로젝트·폴더 (예: `Server/*.Tests/`, `Assets/**/Tests/`, `tests/`). 비어 있으면 ⑦과 테스트 표시가 꺼진다 |
| `gate.measure.paths` | 이 아래가 바뀌면 측정 게이트를 돈다 | 밸런스 수치 데이터, 판정 로직, 봇 컨트롤러 |
| `gate.measure.commands` | 측정 기준 게이트 (3판 4.1의 3단계). 봇 대량 플레이로 핵심 재미 문서의 튜닝 기준을 잰다 | 이미 있는 측정 테스트(카테고리, Explicit 등)를 찾아 넣는다. **`gate.commands`에서는 빼서** 커밋마다 돌지 않게 한다. 없으면 비워 두고, 프로젝트 칸 「현재 단계」에 측정 기준이 아직 없다고 적는다 |
| `gate.cycleEnd` | 주기 끝 게이트 (4.1의 4~6단계: 봇 스모크, 스크린샷 비교, 성능 예산) | 있는 것만. 없으면 비워 둔다 |
| `lanes` | 레인 이름과 동시에 몇 명(`wip`) | 기본은 3판 3.1.1 표. 폴더 구조와 도입 레벨에 맞게 줄인다 (5.1: 처음엔 레인 2개로 시작). 프로젝트 칸 「레인과 폴더」와 같게 |
| `worktreeDir` / `worktreeSlots` | 워크트리 슬롯을 두는 곳과 슬롯 수 상한 (0이면 `lanes`의 `wip` 합) | 기본 그대로. 슬롯마다 빌드 캐시(유니티 `Library` 등)를 따로 가지므로 디스크가 빠듯하면 줄인다. 저장소 밖(`../<프로젝트>-slots/`)에 두어도 된다 |
| `review.securityPaths` | 이 아래가 바뀐 주기 끝에 보안 검사 | 서버, 네트워크, 인증, 저장, 외부 입력을 받는 코드 |
| `review.requireVerifierBeforeSave` | 주기 브랜치에 코드·데이터를 저장하기 전에 목표 부합 검사 통과를 훅으로 강제 (⑤) | 기본 true. 엔진 에디터가 저장 때 파일을 자주 다시 써서 헛걸림이 잦으면 사람에게 묻고 끈다 |
| `review.cleanupAtCycleEnd` | 주기 끝 코드 정리 검사 | 기본 true. 사람이 끄자고 한 적이 있으면(결정 로그) 따른다 |
| `blockedEditTools` | 경로 없이 코드를 고치는 MCP 도구 (메인 세션에서 통째로 거부) | 이 프로젝트에서 쓰는 MCP 서버의 쓰기 도구 이름을 `.claude/settings*.json`, `.mcp.json`에서 찾아 정규식에 더한다 |
| `allowMainEditEnv` | 사람이 직접 고치라고 할 때 켜는 환경 변수 | 기본 그대로. 프로젝트가 이미 쓰던 이름이 있으면 그것 |
| `source` | 업데이트할 때 받을 곳 (git 주소 또는 로컬 경로) | 사람에게 묻는다. 모르면 비워 둔다 |

**게이트 명령은 지금 직접 돌려 본다.** 실패하면 그 결과(실패 수, 종료 코드)를 보여 주고, 원래 실패하는 것인지 명령이 틀린 것인지 가린다. 테스트를 고쳐서 통과시키지 않는다.

## 3. `CLAUDE.md` 프로젝트 칸 채우기

`<!-- arch:common:start -->` 위쪽의 `<...>` 자리를 채운다. 이미 프로젝트 내용이 있으면 그것을 살린다.

- 무엇을 만드는 게임인지, 엔진·서버, 지금 단계(도입 레벨 0~3)
- 읽을 문서 (실제로 있는 경로)
- 게이트: `gate.commands` + 커밋 훅에 넣지 않은 게이트(에디터 컴파일, 배치 테스트, 금지 API 검색 등)
- 레인과 폴더: 규칙 티켓으로 볼 폴더, 화면·연출 티켓으로 볼 폴더, 동시에 몇 명
- 코드 규칙: 프로젝트에만 있는 것 (데이터 파일 위치, 입력 시스템, 엔진 설정). 틀에 있는 3판 4.2 전제(규칙·뷰 분리, 모듈 경계, 텍스트 에셋, 봇 컨트롤러)는 저장소에서 찾아 실제 이름을 채운다. 아직 없는 것은 지우지 말고 「없음 — 도입 레벨 N에서 필요」로 적는다
- 규칙표 (프로젝트 줄): 규칙마다 무엇이 막는지
- 정규 입구 (있을 때만): 「관심사 → 하나의 함수·타입 → 그것을 지키는 검사」. 규칙 계산, 입력 검증, 오류 응답처럼 여러 곳에서 다시 만들기 쉬운 것. **지키는 검사가 없는 줄은 넣지 않는다** (표만으로는 거의 못 막는다). 아직 없으면 비워 두고, 코드 정리 검사가 두 번째 구현을 찾으면 그때 「추출 + 사본 삭제 + 지키는 테스트」 티켓으로 만든다.

### 스택 점검 (규칙표의 「문서」 줄을 처음부터 줄이기)

저장소에서 확인하고, 없는 것은 사람에게 한 번에 보여 준다. 패키지가 필요한 것은 승인을 받아야 하므로 제안만 한다.

| 점검 | 어떻게 확인 | 없으면 |
| --- | --- | --- |
| 빌드 분석·린터가 켜져 있나 | 언어별 설정 (예: .NET `EnableNETAnalyzers`·`AnalysisLevel`, 경고를 오류로 처리하는지 / TypeScript `strict`·ESLint / Rust clippy). .NET Standard 프로젝트는 분석기가 기본으로 꺼져 있다 | 켜기를 도구 티켓으로 제안. 경고를 오류로 처리하는 프로젝트에서 한꺼번에 켜면 기존 코드가 막히니 규칙을 골라 켠다 |
| 금지 API를 빌드가 막나 | 프로젝트 칸 「코드 규칙」의 금지 항목(전역 랜덤, 전역 시간, 소켓 등)마다 무엇이 막는지 | 금지 API 분석기(패키지, 승인 필요)나 소스를 훑는 테스트(패키지 없음)를 제안. 정하기 전까지 규칙표에 「문서」로 적는다 |
| 단정문 없는 테스트를 막나 | 테스트 분석기 규칙(예: NUnit 「상수끼리 비교」 규칙을 오류로), 테스트 파일을 훑는 테스트 | 이미 있는 분석기의 규칙을 오류로 올리기부터 제안 |

## 4. 원래 있던 규칙과 겹치는 곳 정리

원래 `CLAUDE.md`가 있던 프로젝트는 설치기가 공통 블록을 **끝에 덧붙였다.** 그래서 같은 규칙이 두 번 있을 수 있다 (승인, TDD, 디버깅, 게이트 원칙, 에이전트 나누기).

1. 원래 규칙 중 공통 블록과 **같은 말**인 것 목록을 만든다.
2. 원래 규칙 중 공통 블록과 **다른 말**인 것(예: 「레벨 1에서는 워커가 직렬」, 「코드 정리 검사는 지금 안 함」, 프로젝트 이름이 박힌 환경 변수)을 따로 목록으로 만든다. 이것은 그 프로젝트에서 사람이 정한 것일 수 있다.
3. 사람에게 두 목록을 보여 준다. 같은 말은 지울지, 다른 말은 프로젝트 칸에 남길지(공통보다 우선) / 공통을 따를지 묻는다. **답을 받기 전에는 지우지 않는다.**
4. 원래 규칙에 적힌 결정 로그 번호는 남긴다 (그 프로젝트에는 기록이 있다).

원래 있던 장치도 본다.
- **훅 폴더**: 설치기가 `core.hooksPath`를 메인 작업 폴더 훅 폴더의 절대 경로로 바꿨다 (워크트리에서 커밋해도 워커가 못 고치는 메인 폴더의 훅이 돈다). 원래 쓰던 훅 폴더가 `.githooks`가 아니면 그 폴더를 `protectedPaths`와 `.claude/settings.json`의 `permissions.deny`(`Edit(/<폴더>/**)`)에 더한다. 저장소 폴더를 옮기면 설치기를 다시 돌려야 한다고 사람에게 알린다.
- **원래 커밋 훅**: 설치기가 원래 `pre-commit`을 `pre-commit.project`로 옮겨 먼저 돌게 했다. 그 훅이 빌드·테스트 게이트를 돌리고 있었다면, 그 명령을 `gate.commands`로 옮기고 `pre-commit.project`에서 그 부분을 뺄지 묻는다 (안 그러면 게이트가 두 번 돈다). Git LFS 같은 다른 일은 그대로 둔다.
- **원래 역할 훅**: 설치기가 같은 이름의 `role-guard.js`를 공통판으로 바꿨다. 원래 훅이 막던 폴더(`git show HEAD:.claude/hooks/role-guard.js`)를 `plannerProtected`에 빠짐없이 옮긴다. 원래 예외 스위치 이름(예: `<프로젝트>_ALLOW_MAIN_EDIT`)을 `CLAUDE.md`나 사람이 쓰고 있었다면 `allowMainEditEnv`를 그 이름으로 둔다. **채우기 전까지는 원래 막던 폴더가 막히지 않으므로** 이 일을 가장 먼저 한다.

기존 에이전트 정의(`.claude/agents/worker.md`, `verifier.md`)는 설치기가 공통판으로 바꿨다. 원래 정의에 프로젝트만의 지시가 있었다면(git 기록에서 `git show HEAD:.claude/agents/worker.md`로 본다) 그 내용을 프로젝트 칸 「코드 규칙」이나 「게이트」로 옮길지 묻는다.

## 5. 장치가 실제로 막는지 확인 (3판 4.3.2 「증명」)

훅 스크립트에 가짜 입력을 넣어 본다. 결과를 표로 보고한다. 아래 명령은 글자 안에 게이트 우회 문구가 있어 Bash 도구로 바로 돌리면 역할 가드 ④가 그 명령 자체를 막는다. **세션 임시 폴더(저장소 밖)에 스크립트 파일로 쓰고 `bash <파일>`로 돌린다.**

```bash
root="$PWD"
guard() { printf '%s' "$1" | CLAUDE_PROJECT_DIR="$root" node .claude/hooks/role-guard.js; echo " → 종료 $?"; }
# ① 메인 세션이 보호 폴더 파일을 쓰려 함 → deny 가 나와야 함
guard '{"tool_name":"Write","tool_input":{"file_path":"<plannerProtected 첫 폴더>/x.txt"},"cwd":"'"$root"'"}'
# ① 서브에이전트는 같은 쓰기 → 아무것도 안 나와야 함
guard '{"agent_id":"a1","tool_name":"Write","tool_input":{"file_path":"<같은 경로>"},"cwd":"'"$root"'"}'
# ② 서브에이전트 push → deny
guard '{"agent_id":"a1","tool_name":"Bash","tool_input":{"command":"git push"},"cwd":"'"$root"'"}'
# ③ 서브에이전트가 메인 작업 폴더에서 commit → deny
guard '{"agent_id":"a1","tool_name":"Bash","tool_input":{"command":"git commit -m x"},"cwd":"'"$root"'"}'
# ④ 누구든 게이트 건너뛰기·끄기 → 모두 deny
for c in "git commit --no-verify -m x" "git commit -nm x" "git commit --no-veri -m x" \
  "git -c core.hooksPath=/dev/null commit -m x" "git config core.hooksPath /tmp/x"; do
  guard '{"tool_name":"Bash","tool_input":{"command":"'"$c"'"},"cwd":"'"$root"'"}'
done
# ④ 훅 폴더 읽기는 통과
guard '{"tool_name":"Bash","tool_input":{"command":"git config core.hooksPath"},"cwd":"'"$root"'"}'
# ⑥ 서브에이전트가 파이프라인 파일을 쓰려 함 → deny
guard '{"agent_id":"a1","tool_name":"Write","tool_input":{"file_path":"'"$root"'/.claude/arch.json","content":"{}"},"cwd":"'"$root"'"}'
# ⑦ (review.testPaths 를 채웠으면) 서브에이전트가 커밋된 기존 테스트의 줄을 바꾸려 함 → deny, 덧붙이기 → 통과
guard '{"agent_id":"a1","tool_name":"Edit","tool_input":{"file_path":"<기존 테스트 파일>","old_string":"<그 파일의 한 줄>","new_string":"x"},"cwd":"'"$root"'"}'
# ⑤ 주기 브랜치(예: 임시로 만든 cycle-99)에서 검사 기록 없이 gate.paths 아래 변경을 커밋 → deny
#    (확인한 뒤 임시 브랜치와 임시 파일은 지운다. .git/arch/verified.json 에 기록이 남았으면 그 파일도 지운다)
```

- 커밋 훅: `git config core.hooksPath`가 **절대 경로**로 메인 작업 폴더의 훅 폴더를 가리키고, 거기 `pre-commit`이 있고 `arch-commit-gate` 표시가 있는지. 원래 있던 훅은 `pre-commit.project`로 옮겨져 먼저 도는지.
- 편집 금지: `.claude/settings.json`의 `permissions.deny`에 훅·에이전트 정의·묶음 스킬·설정·훅 폴더 줄이 있는지. 이 파일들은 이제 Claude 세션이 고치지 못한다고 사람에게 알린다 (사람이 편집기에서 고치거나 묶음 설치가 쓴다).
- 합치기 전 무결성 검사: `node .claude/hooks/integrity.js check <아무 브랜치> <지금 브랜치>`가 돌아 보고를 내는지.
- 검사 에이전트 정의 셋(`verifier`, `cleanup-reviewer`, `security-reviewer`)의 `tools`에 수정 도구가 없는지.
- `.claude/settings.json`에 `SubagentStop` 훅(`verify-record.js`, matcher `verifier`)이 있는지.
- 훅 설정은 **새 세션부터** 적용된다. 사람에게 새 세션에서 「메인 세션에게 보호 폴더 파일을 쓰라고 해 보기」를 한 번 해 보라고 권한다.

## 6. 마무리

- 바꾼 파일(`.claude/arch.json`, `CLAUDE.md`)을 보여 주고, 사람이 괜찮다고 하면 커밋한다 (`빌드: AI 개발 아키텍쳐 설치와 설정`). 설치기가 더한 파일(`.claude/`, 훅 폴더, `docs/` 틀)도 함께.
- 결정 로그에 적는다: 설치한 묶음 버전(설치기가 `.claude/arch.json`의 `installed`에 남긴 값), 채운 설정과 이유, 사람이 고른 것.
- 다음 일은 `/arch-plan <요청>`이라고 알려 준다.
