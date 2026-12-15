# AI 개발 아키텍쳐 (4.0)

새 4판은 <https://github.com/JEoNWS/pstack> 이다. 이 저장소는 이전 방식으로 남긴다.

AI 코딩 에이전트와 사람이 함께 게임을 만드는 흐름을 프로젝트에 까는 묶음이다. 사람은 무엇을 만들지, 재미, 범위, main 합치기를 맡고, 에이전트는 그 사이를 맡는다. 약속 대신 장치로, 장치를 못 만드는 곳은 사람 자리로 둔다.

## pstack 포크와 다른 점

| | 이 저장소 (4.0) | pstack 포크 (JEoNWS/pstack) |
| --- | --- | --- |
| 바탕 | 직접 만든 Claude Code 묶음: 에이전트 셋(`planner`·`worker`·`verifier`), Claude Code 훅, git 훅 | poteto의 pstack(cursor/plugins/pstack)을 옮긴 backnotprop/pstack의 포크. Agent Skills(`skills/<이름>/SKILL.md`) 모음 |
| 사람이 정하는 곳 | 캐묻기에서 무엇을 만들지, 구조 승인(`cycle-NN.md`의 `사람 승인:` 줄), 재미, 범위, main 합치기 | 맡길 일(`/poteto-mode`)과 main 합치기. 워커는 묻지 않고, 되돌릴 수 있는 것은 골라서 한 뒤 이유를 말한다(`worker.md`). 멈추는 곳은 배포, 데이터 삭제, 공유 브랜치 force-push, 바깥 사람에게 보내는 메시지 |
| 작업 단위 | 주기(`cycle-NN` 브랜치) 하나에 기능 여럿, 기능 하나에 워커 하나 | 플레이북 하나(Feature, Bug fix 등). 모든 플레이북은 PR 열기(Opening a PR)로 끝나고, 후속은 PR을 쌓는다 |
| 구현 | 워커 서브에이전트가 자기 워크트리에서 테스트 하나 → 실패 확인 → 구현 → 통과. 코드는 포니테일 | `poteto-agent`(기본 Opus 5.5 xhigh)가 자기 워크트리에서 원칙 스킬(`principle-*`)을 따라 쓴다. Orca 안에서는 Orca 워커로, 동시에 2개까지 |
| 검증 | 기능마다 검증 에이전트(편집 도구 없음)가 구조대로인지, 테스트가 진짜 잡는지 본다. 통과한 것만 합친다 | 이끄는 에이전트가 맞는 화면에서 직접 확인한다(Feature 5단계). PR이 열리면 모든 PR에 코드를 안 쓴 검증 에이전트 하나가 붙어, 사용자처럼 부모 대 헤드로 돌려 보고 `PASS`·`PASS+NOTES`·`FAIL`을 PR 댓글로 단다. `FAIL`이면 고치고 새 검증을 띄운다. 자동 시험 초록불과 마지막 판정 `PASS`·`PASS+NOTES`에서 멈춘다(Opening a PR). 검증은 `swarm workers` 모델(기본 Opus 5.5 high)로 돈다. Autopilot-full·Autopilot-stack은 코드가 준비된 헤드에 검증 무리(swarm)를 한 번 더 돌린다 |
| 강제 장치 | git 훅(`pre-commit`·`pre-merge-commit`), Claude Code 훅(`SubagentStop`·`PostToolUse`·`PostToolUseFailure`), `permissions.deny`, 에이전트별 도구 제한 | 훅은 없다. pstack 저장소는 GitHub Actions(`.github/workflows/ci.yml`)가 PR과 main push마다 `watch-pr` 테스트·타입 검사와 Codex `openai.yaml` 정책 검사를 돌린다. 쓰는 프로젝트는 `create-unity-ci` 스킬이 만드는 워크플로가 PR마다 `dotnet build`·`dotnet test`와 PR 형식 검사(`check_pr_format.py`: 제목 `type(scope): subject`, `##` 제목의 목록과 순서, 본문 언어)를 돌려 실패 검사를 띄운다. 나머지는 지시문 |
| 반복 실수 처리 | 따로 없다. 위 「무엇이 막나」의 장치뿐 | `correct` 스킬: 두 번 나온 실수를 구조 → 타입(안 되면 고칠 곳을 말하는 린트·CI) → 테스트 → 문서 순으로 막고, 규칙마다 무엇이 강제하는지 표로 둔다. 사람이 바로잡으면 에이전트가 그 수정 PR에서 스스로 `correct`를 돌린다(poteto-mode). `/correct`로도 부른다 |
| main 합치기 | 사람. 에이전트의 main 커밋과 합치기 커밋은 커밋 훅이 막는다 | 사람. 쓰는 프로젝트는 무료라 보호 브랜치를 켜지 않고 약속으로 지킨다. 에이전트는 PR을 열고 검증까지 하고 합치지 않는다(Opening a PR, `worker.md`). Babysit도 합치지 않는다. Shipping과 Autopilot-full 플레이북에서는 에이전트가 합친다(Autopilot-stack은 검증에서 멈춘다) |
| 설치 | 프로젝트마다 `bash install.sh <프로젝트 폴더>`. 파일이 프로젝트에 복사된다 | PC마다 한 번 `npx -y skills add JEoNWS/pstack -g -a claude-code --skill '*' --copy -y`(사용자 폴더). 이 명령은 포크 README 「Install this fork」에 있다(pstack `cycle-03` 브랜치, main에는 아직 없다). 프로젝트에는 pstack 파일이 없다 |
| 보고 | 기획이 `cycle-NN.md` 「보고」에 표 한 장 | PR 본문(사람의 언어, 40줄 이하, `Why`·`What changed`·`Scope`·`Tradeoffs`·`Blast Radius`·`Verification`)과 플레이북마다 정한 답. 커밋 메시지·PR 제목은 영어 `type(scope): subject`. 검증 판정은 PR 댓글 |
| 보이는 곳 | Claude Code 세션 하나(기획). 워커·검증은 그 세션의 서브에이전트 | Orca에서 워커마다(PR 검증 포함) 탭과 워크트리. 결과는 GitHub PR |

이 저장소의 주기:

```mermaid
flowchart LR
  A["캐묻기<br/>기획 ↔ 사람"] --> B["구조 승인<br/>cycle-NN.md 사람 승인 줄"]
  B --> C["워커<br/>기능마다 워크트리"]
  C --> D["검증<br/>검증 에이전트"]
  D -->|"불통과"| C
  D -->|"통과"| E["주기 브랜치 합치기<br/>커밋 훅이 검사"]
  E --> F["보고<br/>cycle-NN.md 표 한 장"]
  F --> G["사람이 main에 합친다"]
```

pstack:

```mermaid
flowchart LR
  A["/poteto-mode"] --> B["플레이북<br/>Feature, Bug fix 등"]
  B --> C["Orca 워커<br/>탭마다 워크트리"]
  C --> D["PR<br/>Opening a PR"]
  D --> E["GitHub 자동 시험<br/>프로젝트의 Actions"]
  D --> V["PR 검증<br/>코드를 안 쓴 에이전트"]
  V -->|"FAIL"| C
  E -->|"초록불"| F["사람이 main에 합친다"]
  V -->|"PASS·PASS+NOTES"| F
```

## 흐름

| 단계 | 누가 | 무엇 |
| --- | --- | --- |
| 1. 캐묻기 | 기획 ↔ 사람 | 뭘 만들지 정한다 |
| 2. 구조 | 기획 → 사람 승인 | 어디에 어떻게 넣을지 `docs/cycles/cycle-NN.md`에 적고 승인받아 승인 줄을 커밋한다 |
| 3. 구현 | 워커 (기능마다, 워크트리에서) | 작동하는지 보는 테스트 하나 → 구현. 코드는 포니테일 |
| 4. 검증 | 검증 에이전트 | 구조대로인지, 테스트가 진짜 잡는지 본다 |
| 5. 합치기·보고 | 기획 → 사람 | 주기 브랜치 `cycle-NN`에 합치고 표 한 장. main은 사람이 합친다 |

## 무엇이 막나

| 규칙 | 장치 |
| --- | --- |
| 기획은 코드를 쓰지 않는다 | 메인 세션이 기획 에이전트로 뜨고(`settings.json` `agent`), 편집 도구가 없다 |
| 검증은 코드를 고치지 않는다 | 검증 에이전트에 편집 도구가 없다 |
| 코드는 워커 브랜치 합치기로만 주기 브랜치에 들어온다 | 커밋 훅이 주기 브랜치의 보호 경로(`codePaths` ∪ `testPaths`) 직접 커밋을 막는다 |
| 구조를 사람이 승인한 뒤에 작업한다 | 커밋 훅: 에이전트가 워커 브랜치에 보호 경로를 커밋하려면, 가장 가까운 진행 중인 주기 브랜치에서 그 `사람 승인:` 줄이 커밋된 뒤에 갈라졌어야 한다 |
| 구조를 사람이 승인한 뒤에 합친다 | 합치기 검사가 합치기 전 주기 브랜치에 커밋된 `cycle-NN.md`의 `사람 승인: <내용>` 줄(같은 줄에 내용)을 본다 |
| 검증을 통과한 내용만 합친다 | 검증 통과 때 브랜치 내용 지문을 기록(`SubagentStop` 훅), 합치기 검사가 대조. 합치기 결과가 git 자동 합치기와 같은지도 본다(손으로 푼 충돌이 여기서 걸린다) |
| 기획은 합치기 충돌을 손으로 풀지 않는다 | `PostToolUse` 훅(Bash 뒤): 주기 브랜치의 합치기가 충돌로 멈춰 있으면 `git merge --abort` 하고 같은 워커에게 풀게 하라고 알린다 |
| 기존 테스트 줄을 지우지 않는다 | 합치기 검사. 사람이 허락하면 `테스트 변경 승인: <파일>` 줄(경로가 정확히 맞아야 한다. 여럿이면 쉼표나 공백으로 나눈다) |
| 빌드·테스트가 실패하면 커밋하지 않는다 | 커밋 훅 (`arch.json` `commands`). 보호 경로가 바뀐 커밋마다 |
| main은 사람이 합친다 | 커밋 훅이 에이전트의 main·master 커밋과 합치기 커밋을 모두 막는다. `merge.ff=false`라 `git merge`도 커밋 훅을 거치고, `--ff-only`는 `permissions.deny`가 막는다 |
| 설정이 잘못되면 열리지 않는다 | `codePaths`·`testPaths`·`commands`가 배열이 아니거나 `codePaths`가 비면 문서 커밋까지 막는다 |
| 게이트를 끄지 않는다 | `permissions.deny` (`--no-verify`, `-n`, `core.hooksPath`) |
| 재미, 범위, main 합치기 | 사람 |

에이전트는 `CLAUDECODE=1`(Claude Code가 실행한 명령)로 알아본다. 경로는 모두 `git -z`로 받아 한글 경로도 똑같이 본다.

### 한계

- 이 장치는 **실수를 막는다.** 작정한 우회는 막지 않는다: cherry-pick·rebase·reset·`update-ref`로 브랜치 옮기기, `GIT_*` 환경 변수나 `CLAUDECODE`를 바꾼 명령, 훅(`.githooks/`, `.claude/hooks/gate.js`·`gate/`)이나 기록(`.git/arch-verified/`) 고치기.
- 기획이 승인된 주기에서 자기 브랜치를 만들어 Bash로 코드를 쓰면 워커로 통과한다(합칠 때 검증은 거친다).
- `CLAUDECODE=1`에 기대는 검사(승인 전 작업, main)는 Codex 등 다른 에이전트나 사람의 터미널에는 적용되지 않는다.
- 충돌 자동 되돌리기는 Bash 호출이 끝난 뒤에 돈다. 그래서 한 명령 안에서 `git merge …; …; git commit`처럼 이어 쓰면 못 잡는다.
- 원격 main은 GitHub 브랜치 보호가 맡는다.
- 최종 보고와 캐묻기는 지시문(`planner.md`)으로 지킨다.

## 설치·업데이트

```bash
bash install.sh <프로젝트 폴더>
```

- 설치 커밋은 사람이 터미널에서 한다. Claude Code 안에서는 main 커밋이 막힌다.
- 요구 사항: git 2.38 이상(합치기 검사가 `git merge-tree --write-tree`를 쓴다. 낮으면 설치하지 않는다), Node.js.
- 에이전트 셋, 게이트(입구 `gate.js`와 기능별 모듈 `gate/`), git 훅 둘(`pre-commit`, `pre-merge-commit`)을 복사하고 `settings.json`에 묶음 설정을 합친다(묶음 훅 항목만 갈아 끼우고 다른 훅은 그대로). `core.hooksPath`를 절대 경로로, `merge.ff`를 `false`로 둔다.
- 원래 훅(설치 전 훅 폴더 `core.hooksPath`, 없으면 `.git/hooks`의 것과 `.githooks`에 이미 있던 것)은 `.githooks`에 남긴다. 묶음 훅과 이름이 같으면 `<이름>.project`가 되어 묶음 훅보다 먼저 돌고, 다른 이름(Git LFS의 `pre-push` 등)은 그대로 복사한다. 묶음 훅(`# arch-gate` 표지)은 다시 설치할 때 옮기지 않는다.
- `.claude/arch.json`은 없을 때만 틀을 놓는다. `codePaths`(코드·데이터 폴더), `testPaths`(테스트 폴더, `*` 가능), `commands`(빌드·테스트)를 채운다.
- 코드 스타일은 포니테일 플러그인: `/plugin marketplace add DietrichGebert/ponytail` → `/plugin install ponytail@ponytail`.
- 기획의 도구 목록(`planner.md` `tools`)에 없는 MCP 도구는 기획이 못 쓴다. 필요한 읽기 도구는 거기 더한다. `mcp__plannotator__*`는 Plannotator 플러그인의 Inbox 도구(사람에게 묻고 보고하는 창)이고, 플러그인이 없으면 쓰이지 않는다.

## 시험

```bash
bash tests/install.sh
```

기능별 시험 파일을 차례로 돌려 합친다. 파일마다 자기 임시 저장소를 만들어 하나씩도 돈다(`bash tests/merge.sh`): `gate.sh`(입구·설정·commands), `record.sh`(판정 기록), `merge.sh`(합치기 검사), `conflict.sh`(충돌 자동 되돌리기), `worker.sh`(승인 전 작업 금지), `main.sh`(main 거부), `flow.sh`(주기 하나 전체), `install-hooks.sh`(설치). 공용 준비는 `tests/lib.sh`.
