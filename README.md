# AI 개발 아키텍쳐 (5판)

4판(4.0, `db54017`)은 git 기록에 남는다. 5판은 다섯 원천에서 장점만 가져와 새로 짰다.

AI 코딩 에이전트와 사람이 함께 게임을 만드는 흐름을 프로젝트에 까는 묶음이다. 사람은 무엇을 만들지, 재미, 범위, main 합치기를 맡고, 에이전트는 그 사이를 맡는다. 캐묻기 한 번 뒤로 에이전트는 사람을 기다리지 않는다.

## 목표 둘

- **생산성은 크게, 품질은 지키거나 더 좋게** (Lauren Tan, "All Code Is Slop", AI Engineer 2026-11, 00:48). 실수 교정은 글이 아니라 구조·린트·테스트로.
- **사람의 야망만 병목** (Addy Osmani, "Your Ambition is your Agent's Bottleneck", X 2026-12-02, <https://x.com/addyosmani/status/2128026328871952420>). 크게 맡기고, 검사가 따라오는 만큼만 배수를 올린다. 지표는 되돌린 비율, 근거→결정 시간, 제때 접은 실험 비율. 못 한 일은 `docs/IMPOSSIBLE.md`에.

## 한 주기의 흐름

```mermaid
flowchart LR
  A["캐묻기 한 번<br/>기획 ↔ 사람"] --> B["계획<br/>cycle-NN.md, 일 쌍 점검표"]
  B --> C["웨이브<br/>워커들이 슬롯에서 동시에"]
  C --> D["검증 세 겹"]
  D --> E["합치기<br/>끝나는 순서대로 --no-ff"]
  E --> F["보고<br/>판정·판단할 것·지표"]
  F --> G["사람이 main에 합친다"]
```

| 단계 | 누가 | 무엇 |
| --- | --- | --- |
| 1. 캐묻기 | 기획 ↔ 사람, 한 번 | 기획이 `docs/IMPOSSIBLE.md`를 읽고 목표·설계안·완료 조건을 한 번에 내놓는다. 사람만 정할 것(재미·범위)은 추천을 붙여 같은 메시지에서 묻고 첫 답에서 끝낸다. 나머지는 에이전트가 정해 「내가 내린 판정」으로 올리고, 사람은 틀린 것만 되돌린다 |
| 2. 계획 | 기획 | 주기 브랜치 `cycle-NN`(만들 때 `ledger.js start cycle-NN`으로 main 값을 적는다)과 `docs/cycles/cycle-NN.md`(틀 `.claude/arch/cycle.md`). 코드 없이 결정, 전역 제약과 인터페이스, 일마다 반증할 수 있는 완료 조건 명령(`bash -c '…'`, 0이면 완료). 쪼개기는 워커가 한다. 같은 파일을 쓰는 일은 한 워커로 묶고, 의존은 웨이브로 푼다. 첫 웨이브 전에 일 쌍 점검표를 커밋한다 |
| 3. 웨이브 | 워커들 | 한 웨이브의 일을 동시에. 워커마다 워크트리 슬롯(`.claude/arch/slot.js`). 묻지 않고 결정마다 `판정: 무엇 — 왜 — 틀리면 대가` 한 줄. 테스트 하나 → 실패 확인 → 구현 → 통과 |
| 4. 검증 세 겹 | 스크립트, 기획, 검증 에이전트 | 일마다: 완료 조건 명령이 0이어야 `.claude/arch/ledger.js`가 완료로 적는다. 3번 실패하면 접고 `docs/IMPOSSIBLE.md`에. 합칠 때마다: 검증 명령(`.claude/arch.json` `commands`)을 다시 돌리고, 3번 안에 못 고치면 그 합치기를 되돌린다. 주기 끝 한 번: 완료 조건마다 읽기 전용 반박, 빠진 요구 스위퍼, 관점 리뷰(정확성·성능·단순화, `.cs`가 바뀌면 유니티). 반박 하나는 다른 회사 모델로(`.claude/arch/cross.js`). 게임 동작이 바뀐 주기에만 `verify-<앱>`으로 실제 게임을 띄운다. 증거·재현 없는 지적은 버리고, 심각한 지적이 남으면 한 웨이브 더 |
| 5. 합치기 | 기획 | 끝나는 순서대로 주기 브랜치에 `git merge --no-ff`. 직전에 영향이 있나를 판정해 필요할 때만 워커가 주기 브랜치를 자기 브랜치에 합쳐 다시 맞춘다. 충돌도 워커가 푼다. 같은 일의 세 번째 충돌이면 기획이 순서를 다시 짠다 |
| 6. 보고 | 기획 → 사람 | `cycle-NN.md`의 「보고」: 맨 위 main 줄(주기 동안 main이 바뀌었으면 경고), 결과 표, 「내가 내린 판정」 원문 그대로, 판단 형식 표(J1·J2…, 「J2 B」로 답), 주장마다 측정함/추론함/추측, 주기 끝 검증 결과, 지표, 접은 일 |
| 7. main | 사람 | 틀린 판정만 되돌리고, 플레이하고, main에 `git merge`로 합친다. 설치가 `merge.ff=false`를 걸어 두어 `git merge`가 합치기 커밋을 만든다(지표 근거→결정 시간이 이걸로 잰다) |

멈추고 보고하는 곳은 다섯이다: 배포, 데이터 삭제, 공유 브랜치 force-push, 바깥 사람에게 보내는 메시지, 유료 의존성. 기획은 합친 것이 0인 웨이브가 2번 이어져도 멈춘다. 동시 워커 수와 일 크기(배수)는 되돌린 비율이 낮을 때만 올린다.

사람이 바로잡거나 같은 실수가 두 번 나면 에이전트가 스스로 `correct` 스킬(`.claude/skills/correct/SKILL.md`)을 부른다. 구조 → 타입·고칠 길을 말하는 린트 → 테스트 → 문서 순으로 가장 위에서 막고, 새 검사가 실제 과거 실수에서 실패함을 증명한다.

| 에이전트·스킬 | 파일 | 하는 일 |
| --- | --- | --- |
| 기획 | `.claude/agents/planner.md` | 메인 세션으로 뜬다. 캐묻기·계획·웨이브·합치기·주기 끝 검증·보고. 코드를 쓰지 않는다 |
| 워커 | `.claude/agents/worker.md` | 일 하나를 슬롯에서 구현하고 자기 브랜치에 커밋. 완료는 `ledger.js done`으로만 |
| 검증 | `.claude/agents/verifier.md` | 주기 끝에 모드 하나(반박·스위퍼·관점 리뷰). 읽기 전용 |
| `correct` | `.claude/skills/correct/SKILL.md` | 거듭하는 실수를 장치로 막는다. 모델이 스스로 부른다 |
| `verify-setup` | `.claude/skills/verify-setup/SKILL.md` | 실제 앱을 모는 프로젝트 스킬 `verify-<앱>`을 설치 뒤 한 번 만든다. Unity는 `.claude/skills/verify-setup/references/unity.md`. `/verify-setup`으로 부른다 |

## 장치 넷

| 장치 | 막는 것 | 어디 |
| --- | --- | --- |
| main 보호 git 훅 | 막기: 에이전트의 main 커밋·합치기 / 나머지 길은 보고 맨 위에 뜬다. 막기는 Claude Code가 실행한(`CLAUDECODE=1`) main·master의 `git commit`과 합치기 커밋(pre-commit·pre-merge-commit)이다. 문서만 바꿔도 막는다. `merge.ff=false`라 옵션 없는 `git merge`도 훅을 거친다. 이 두 훅을 부르지 않고 main을 옮기는 명령은 막지 않고(한계), 기획이 주기를 시작할 때 `ledger.js start`로 적은 main 값과 보고 때 값이 다르면 `ledger.js metrics` 첫 줄이 `⚠ 주기 동안 main 이 바뀜: <시작 값> → <지금 값>`을 내고 기획이 그것을 보고 맨 위에 옮긴다 | `.claude/hooks/gate/main.js` (`.githooks/pre-commit`·`pre-merge-commit`이 부른다), `.claude/arch/ledger.js start`·`metrics` |
| 완료 스크립트 | 완료 조건 명령이 0이 아닌데 「완료」로 적기. 같은 일의 세 번째 실패면 「접음」 | `.claude/arch/ledger.js done` |
| `permissions.deny` | `--no-verify`, `git commit -n`, `core.hooksPath`, `--ff-only` | `.claude/settings.json` |
| 빌드·테스트 커밋 훅 | `codePaths` ∪ `testPaths`가 바뀐 커밋에서 `commands`가 실패한 것. `commands`가 비면 코드 커밋을 막고, 설정이 잘못되면(배열이 아니거나 `codePaths`가 빔) 문서 커밋까지 막는다 | `.claude/hooks/gate.js`, `.claude/hooks/gate/common.js` |

나머지(캐묻기 한 번, 일 쌍 점검표, 기존 테스트 줄을 지우지 않기, `--no-ff`로만 합치기, 주기 끝 검증, 보고 틀, push 안 하기)는 글(에이전트 지시문)이다. 어긴 것이 반복되면 실수 교정이 장치로 바꾼다.

경로는 모두 `git -z`로 받아 한글 경로도 똑같이 본다.

### 한계

- main 보호는 pre-commit·pre-merge-commit 훅이라 `git commit`과 합치기 커밋만 막는다. 이 두 훅을 부르지 않는 다음 명령은 Claude Code 안에서도(`CLAUDECODE=1`) main을 훅 없이 옮기고 종료 0으로 끝난다: `git merge --ff <브랜치>`(설정 `merge.ff=false`를 명령 줄이 이긴다), `git rebase <브랜치>`, `git cherry-pick <브랜치>`, `git revert --no-edit HEAD`, `git reset`·`git update-ref`. 이 가운데 `permissions.deny`에 든 것은 없다(main을 옮기는 것으로는 `--ff-only`만 들어 있다). 이것들은 막지 않고, 주기 동안 main이 바뀌었으면 보고 맨 위의 경고로 뜬다(뚫린 뒤에 보인다).
- 그 경고는 main 값이 바뀌었는지만 본다. 누가 옮겼는지는 모른다: 사람이 주기 중에 main에 합쳐도 뜬다. 기획이 `start`를 적지 않았으면 `main: 시작 값 없음`으로 나오고 바뀜을 못 본다. 주기 중에 main을 옮겼다가 시작 값으로 되돌려 놓으면 뜨지 않는다.
- 사람이 주기를 main에 합친 뒤 `metrics cycle-NN`을 다시 돌리면 늘 `⚠`가 뜬다(사람이 합친 것도 main이 바뀐 것). 근거→결정 시간을 보려고 다시 돌릴 때도 이 경고가 같이 나온다. 그래서 경고는 보고 때(main에 합치기 전) 읽는다.
- 이 장치는 **실수를 막는다.** 작정한 우회는 막지 않는다: `GIT_*` 환경 변수나 `CLAUDECODE`를 바꾼 명령, 훅(`.githooks/`, `.claude/hooks/`) 고치기, 장부 파일 직접 고치기.
- `CLAUDECODE=1`에 기대는 main 보호는 Codex 등 다른 에이전트나 사람의 터미널에는 적용되지 않는다.
- 완료 스크립트는 완료 조건 명령의 종료 코드만 본다. 명령이 약하면 약한 대로 통과한다. 그래서 주기 끝 반박이 있다.
- 기획과 검증에는 편집 도구가 없지만 Bash가 있다. 기획이 Bash로 코드를 쓰는 것을 막는 장치는 없다(커밋 훅의 빌드·테스트만 거친다).
- 원격 main은 GitHub 브랜치 보호가 맡는다.

## 지표

```bash
node .claude/arch/ledger.js metrics [cycle-NN]
```

주기를 주면 첫 줄이 main 줄이다: `main: 그대로 (<값>)`, `⚠ 주기 동안 main 이 바뀜: <시작 값> → <지금 값>`, `start`가 없으면 `main: 시작 값 없음`. 값은 커밋의 앞 일곱 자다.

장부는 `<git common dir>/arch/ledger.tsv` 하나다(워크트리에서 적어도 메인 저장소에 모인다). 한 줄 = `시각(ISO)\t일\t사건\t시도 수`, 일 이름은 `cycle-NN/<짧은 이름>`, 사건은 `done`·`fail`·`fold`·`merged`·`reverted`·`start`. `start` 줄만 일 칸이 `cycle-NN`이고 넷째 칸이 그때 main 커밋(main이 없으면 master)이다. 워커가 `ledger.js done <일> -- <명령…>`, 기획이 `start <cycle-NN>`·`merged <일>`·`reverted <일>`을 적는다.

| 지표 | 셈 |
| --- | --- |
| 되돌린 비율 | `reverted` / `merged` |
| 근거→결정 시간 | 주기 문서 「## 보고」 표에 내용 줄이 처음 생긴 커밋 시각 → 그 커밋을 처음 담은 main 커밋(첫 부모 줄) 시각. 아직 main에 없으면 「아직 main 에 없음」 |
| 제때 접은 비율 | `fold` 가운데 시도 3 이하 |

근거→결정 시간은 사람이 main에 `--no-ff`로 합쳐야 뜻을 가진다. fast-forward로 합치면 보고 커밋이 그대로 main의 첫 부모 줄에 들어가 0분으로 나온다.

## 설치·업데이트

```bash
bash install.sh <프로젝트 폴더>
```

- 요구 사항: bash, git, Node.js. 주기 끝의 다른 회사 모델은 PATH에 `codex`나 `gemini`가 있을 때만 쓴다(없으면 다른 Claude 모델로 대신한다).
- 설치 커밋은 사람이 터미널에서 한다. Claude Code 안에서는 main 커밋이 막힌다.
- 다시 설치해도 같은 결과다. 4.0을 깐 프로젝트에도 그대로 다시 깔면 올라간다: 4판의 옛 게이트 모듈과 `settings.json`의 옛 훅 줄을 지운다.

| 묶음 | 프로젝트 | 언제 |
| --- | --- | --- |
| `.claude/agents/` (에이전트 셋) | `.claude/agents/` | 늘 덮어씀 |
| `.claude/hooks/gate.js`, `.claude/hooks/gate/` | 같은 자리 | 늘 덮어씀 |
| `.claude/arch/` (`ledger.js`·`cross.js`·`slot.js`) | `.claude/arch/` | 늘 덮어씀 |
| `.claude/skills/` | `.claude/skills/` | 늘 덮어씀 |
| `THIRD-PARTY-NOTICES.md` | `.claude/arch/THIRD-PARTY-NOTICES.md` | 늘 (MIT 고지는 사본마다) |
| `templates/cycle.md` | `.claude/arch/cycle.md` | 늘 덮어씀 |
| `templates/IMPOSSIBLE.md` | `docs/IMPOSSIBLE.md` | 없을 때만 |
| `templates/arch.json` | `.claude/arch.json` | 없을 때만 |
| `githooks/pre-commit`, `githooks/pre-merge-commit` | `.githooks/` | 늘 덮어씀 |
| `.claude/settings.json` | `.claude/settings.json`에 합침 | `agent`·`worktree`는 묶음 것으로, `permissions.deny`는 더한다. 묶음 훅 줄만 빼고 다른 훅과 키는 그대로. 남는 훅이 없으면 `hooks` 키를 지운다 |

- git 설정: `core.hooksPath`를 `.githooks`의 절대 경로로(워크트리에서도 메인 폴더의 훅을 쓰게), `merge.ff`를 `false`로. 그래서 `git merge --squash <브랜치>`는 `fatal: options '--squash' and '--no-ff.' cannot be used together`로 멈춘다. 사람은 `git merge --squash --ff <브랜치>` 뒤 `git commit`으로 한다(Claude Code 안에서는 그 `git commit`이 막힌다).
- 원래 훅(설치 전 훅 폴더 `core.hooksPath`, 없으면 `.git/hooks`의 것과 `.githooks`에 이미 있던 것)은 `.githooks`에 남긴다. 묶음 훅과 이름이 같으면 `<이름>.project`가 되어 묶음 훅보다 먼저 돌고, 다른 이름(Git LFS의 `pre-push` 등)은 그대로 복사한다. 묶음 훅(`# arch-gate` 표지)은 다시 설치할 때 옮기지 않는다.
- `.claude/arch.json`을 채운다: `codePaths`(코드·데이터 폴더, 비면 안 된다), `testPaths`(테스트 폴더, `*` 가능), `commands`(빌드·테스트 명령).
- 코드 스타일은 포니테일 플러그인: `/plugin marketplace add DietrichGebert/ponytail` → `/plugin install ponytail@ponytail`.
- 기획의 도구 목록(`planner.md` `tools`)에 없는 MCP 도구는 기획이 못 쓴다. 필요한 읽기 도구는 거기 더한다. `mcp__plannotator__*`는 Plannotator 플러그인의 Inbox 도구이고, 플러그인이 없으면 쓰이지 않는다.
- 새 Claude Code 세션부터 메인 세션이 기획으로 뜬다.

## 시험

```bash
bash tests/install.sh
```

기능별 시험 파일을 차례로 돌려 합치고, 마지막 줄에 `통과 N · 실패 M`을 낸다. 없앤 장치가 게이트나 `settings.json`에 남지 않았는지도 본다. 파일마다 자기 임시 저장소를 만들어 하나씩도 돈다(`bash tests/ledger.sh`). 공용 준비는 `tests/lib.sh`.

| 파일 | 보는 것 |
| --- | --- |
| `tests/gate.sh` | 커밋 훅: 설정 검사, 보호 경로, `commands` |
| `tests/main.sh` | main 거부 |
| `tests/install-hooks.sh` | 설치, 다시 설치, 원래 훅 보존, 4.0에서 올리기, 스킬·틀 복사, 낮은 git, MIT 고지 |
| `tests/ledger.sh` | 장부와 지표 |
| `tests/cross.sh` | 다른 회사 모델 (가짜 `codex`·`gemini`) |
| `tests/slot.sh` | 워크트리 슬롯 |
| `tests/docs.sh` | 에이전트·스킬·틀의 글 |

4.0에서 올리기 시험은 이 저장소의 4.0 커밋 `db54017`을 꺼내 깐다. 그 커밋이 없는 얕은 클론에서는 실패한다.

## 원천 다섯

| 원천 | 커밋 | 가져온 것 |
| --- | --- | --- |
| AI Pipeline 3.5.0 (이 저장소 `claude/human-judgment-gate`) | `67b313c` | 반증할 수 있는 완료 조건(arch-plan), 유료 의존성에서 멈춤, 판단 형식 보고, 실수 교정(arch-correct), 워크트리 슬롯 |
| 4.0 (이 저장소 main) | `db54017` | `install.sh`, main 보호 git 훅, `permissions.deny`, 빌드·테스트 커밋 훅, 충돌은 워커가 주기 브랜치를 합쳐 푼다, 시험 방식 |
| pstack 포크 (JEoNWS/pstack origin/main) | `02df251` | `correct`, `verify-setup`(create-verification-skill), 멈추는 곳 넷(worker.md), 판정과 측정함/추론함/추측(poteto-mode), 반증할 수 있는 완료 조건(figure-it-out), 합치기 직전 영향 판정(autopilot-full), 다른 회사 모델(opening-a-pr), 배수(07-overnight) |
| superpowers (obra/superpowers) | `522986d` | 캐묻기(brainstorming), 계획(writing-plans), 판정 한 줄(executing-plans), 완료 스크립트(task-done), 일 쌍 점검표(preflight), 보고(finishing), IMPOSSIBLE |
| NEX-AI-SKILLS (NEXELON-DEV-KIT/NEX-AI-SKILLS) | `4d54e31` | 같은 파일은 한 워커·웨이브 병렬·합칠 때마다 검증하고 3번이면 되돌림·합친 것 0 웨이브 2번이면 멈춤(tree-loop), 3번 실패면 접음(full-loop), 주기 끝 반박·관점 리뷰(nex-goal-check·nex-code-review) |

옮긴 글의 라이선스 고지는 `THIRD-PARTY-NOTICES.md`에 있다. 설계와 결정은 `docs/cycles/cycle-03.md`, `docs/cycles/cycle-03-design.md`.
