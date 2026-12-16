# 주기 03 — 새 판 설계: 목표 둘을 바탕으로 네 원천에서 장점만 가져와 새로 짠다

## 정한 것
- 목표 1 (Lauren Tan, "All Code Is Slop", AI Engineer 2026-11, 00:48): 생산성은 크게 올리고, 코드 품질은 지키거나 더 좋게 한다. 실수 교정은 글이 아니라 구조·린트·테스트로.
- 목표 2 (Addy Osmani, "Your Ambition is your Agent's Bottleneck", X 2026-12-02, https://x.com/addyosmani/status/2128026328871952420): 사람의 야망만 병목이어야 한다. 크게 맡기고, 검사가 따라오는 만큼만 배수를 올린다. 지표: 되돌린 비율, 근거→결정 시간, 제때 접은 실험 비율. 못 한 일은 IMPOSSIBLE.md.
- 출발점은 없다(새로 짠다). 가져올 곳 넷: AI Pipeline 3.5.0(`claude/human-judgment-gate` 67b313c), 4.0(main db54017), pstack 포크(JEoNWS/pstack origin/main 02df251), superpowers(obra/superpowers 522986d), NEX-AI-SKILLS(NEXELON-DEV-KIT/NEX-AI-SKILLS 4d54e31).
- 캐묻기: 에이전트가 목표와 자기 설계안을 한 번에 내놓고, 사람만 정할 것(재미·범위)은 추천을 붙여 한 번에 묻고 첫 답에서 끝낸다. 나머지는 에이전트가 정하고 끝에 「내가 내린 판정」으로 올려 사람은 틀린 것만 되돌린다 (superpowers brainstorming + pstack poteto-mode).
- 계획: 코드 없이 결정만 적는다. 모든 일에 넘길 전역 제약과 인터페이스도 함께 적는다 (superpowers writing-plans).
- 계획: 일마다 반증할 수 있는 완료 조건을 둔다. 그 일이 다 됐는지 판정할 명령이 0으로 끝나는지로 본다 (3.5.0 arch-plan, pstack figure-it-out).
- 계획: 쪼개기는 워커가 알아서 한다.
- 구현: 워커는 묻지 않고, 결정마다 「판정: 무엇 — 왜 — 틀리면 대가」 한 줄을 남기고 계속한다 (superpowers executing-plans).
- 구현: 멈추는 곳은 다섯이다: 배포, 데이터 삭제, 공유 브랜치 force-push, 바깥 사람에게 보내는 메시지 (pstack worker.md), 유료 의존성 (3.5.0).
- 구현: 완료 조건 명령이 0으로 끝나야만 「완료」로 적힌다. 말이 아니라 스크립트가 적는다 (superpowers task-done).
- 검증: 일마다 완료 조건 명령이 0으로 끝나야 완료. 3번 실패하면 접고 IMPOSSIBLE.md에 적는다 (superpowers task-done, NEX full-loop 2-2).
- 검증: 합칠 때마다 검증 명령을 다시 돌린다. 3번 안에 못 고치면 그 합치기를 되돌린다 (NEX tree-loop 4-4).
- 검증: 주기 끝에 한 번, 완료 조건마다 읽기 전용 반박 에이전트와 빠진 요구 스위퍼를 자동으로, 관점별 리뷰(정확성·성능·단순화·유니티, 재현 시나리오 없는 지적은 버림). 심각한 지적이 남으면 한 웨이브 더 (NEX nex-goal-check·nex-code-review, superpowers).
- 검증: 일마다 검증 에이전트, 변이 확인, 내용 지문 훅, 기획이 중계하는 검증 왕복은 두지 않는다.
- 충돌: 첫 웨이브 전에 파일·인터페이스를 같이 쓰는 일의 쌍을 표로 점검하고 (superpowers preflight), 같은 파일을 쓰는 일은 한 워커로 묶는다 (NEX tree-loop 2-2).
- 충돌: 나면 그 일의 워커가 주기 브랜치를 자기 브랜치에 합쳐 푼다 (4.0 conflict, pstack autopilot-full). 합치기 직전에는 영향이 있나를 판정해 필요할 때만 다시 맞춘다 (pstack autopilot-full.md:19). 세 번째 충돌이면 멈추고 기획이 부딪히는 일들의 순서를 다시 짠다.
- 검증: 게임 동작이 바뀐 주기에만, 주기 끝 반박 에이전트가 프로젝트의 `verify-<앱>` 스킬로 실제 게임을 띄워 완료 조건을 확인한다. `verify-<앱>`은 설치 뒤 한 번 만든다 (pstack create-verification-skill, references/unity.md). 규칙 계산만 바뀐 주기는 건너뛴다. Unity 에디터는 하나씩.
- 검증: 주기 끝 반박 중 하나를 다른 회사 모델로 돌린다. 그때그때 `codex`(`codex exec`) → `gemini`(`gemini -p`) 순으로 찾는다. 없거나 로그인 안 됨·오류·시간 초과면 없음과 같이 치고 멈추지 않는다. 없으면 쓴 모델과 다른 Claude 모델로 새 맥락에서 대신 돌리고, 보고에 「다른 회사 모델 없음 — <모델>로 대신함, 같은 회사 모델의 맹점은 걸러지지 않았을 수 있음」 한 줄을 남긴다 (pstack opening-a-pr.md:11, interrogate는 없으면 안 도는 것을 바꿈).
- 설치: 프로젝트마다 `install.sh`로 복사한다. 다시 설치해도 같은 결과, 원래 git 훅·Claude 훅은 남긴다 (4.0 install.sh).
- 합치기: 끝나는 순서대로 주기 브랜치에 `--no-ff`. 에이전트의 main 커밋·합치기는 git 훅이 막는다 (NEX tree-loop 4-4, 4.0 gate/main.js).
- 보고: 「내가 내린 판정」 원문 그대로 + 사람이 판단할 것은 판단 형식 표(번호·문제·원인·방식 A·B·C·추천, 「J2 B」로 답) + 주장마다 측정함/추론함/추측 (superpowers finishing, 3.5.0, pstack poteto-mode).
- 실수 교정: 사람이 바로잡거나 같은 실수가 두 번 나면 에이전트가 스스로 `correct`. 구조 → 타입·고칠 길을 말하는 린트 → 테스트 → 문서 순으로 가장 위에서 막고, 새 검사가 실제 과거 실수에서 실패함을 증명한다. 규칙표에 규칙마다 강제 장치를 짝짓는다. 예외는 그 줄에 이유·만료일·사람 승인 (pstack correct, 3.5.0 arch-correct).
- 병렬: 웨이브 병렬. 워크트리 슬롯을 다시 써서 Unity `Library` 캐시를 남긴다. 합친 것 0인 웨이브가 2번 이어지면 멈추고 보고 (NEX tree-loop, 3.5.0).
- 배수: 동시 워커 수·일 크기는 되돌린 비율이 낮을 때만 올린다 (Osmani, pstack 07-overnight).
- 측정: 일마다 한 줄 기록(완료/접음, 합침/되돌림, 근거 시각, 결정 시각). 주기 끝 보고에 되돌린 비율, 근거→결정 시간, 제때 접은 비율 (새로).
- IMPOSSIBLE.md: 접은 일의 맡긴 프롬프트·준 재료·실패한 검사. 모델이 바뀌면 다시 시도. 「시험해 보고 기각함」은 다시 제안하지 않을 조건과 함께 (Osmani, superpowers).
- 강제 장치는 넷만: main 보호 git 훅, 완료 스크립트, `permissions.deny`(`--no-verify`·`-n`·`core.hooksPath`), 빌드·테스트 커밋 훅. 나머지는 글로 두고, 반복되면 실수 교정이 장치로 바꾼다.
- 이름: 5판(`VERSION` 5.0.0). 지금 4.0은 git 기록에 4판으로 남는다. README 3번 줄 「새 4판은 pstack」도 고친다.
- main 보호 넓히기 (2026-12-16 사람 답 「① `reference-transaction` git 훅」): 에이전트(`CLAUDECODE=1`)가 main·master 브랜치를 옮기는 모든 git 명령을 `reference-transaction` 훅으로 막는다. 같은 main 보호 장치를 넓히는 것이라 장치는 넷 그대로. git 2.28 이상을 요구한다.
- 완전히 막지 못하는 것은 막는 방식은 단순하게, 뚫렸을 때는 크게 보이게 (사람 2026-12-16 「완전히 막지 못하는건 막는방식은 단순하게 뚫렸을떄는 크게 보이게」). main: 막기는 지금의 커밋 훅(에이전트의 main 커밋·합치기)만. 보이기는 명령이 아니라 결과로 — 주기 시작 때 main 값과 보고 때 값이 다르면 보고 맨 위에 경고. 위 줄의 `reference-transaction` 훅(기능 8)은 버린다.

## 구조

전역 인터페이스 (모든 워커에게 그대로 넘긴다):
- 장부: `<git common dir>/arch/ledger.tsv`, 한 줄 = `시각(ISO)\t일\t사건\t시도 수`. 일 이름은 `cycle-NN/<짧은 이름>`(탭·줄바꿈 없음, 한글 가능). 사건은 `done`·`fail`·`fold`·`merged`·`reverted`.
- `node .claude/arch/ledger.js done <일> -- <명령…>` / `merged <일>` / `reverted <일>` / `metrics [cycle-NN]`
- `node .claude/arch/cross.js <프롬프트 파일>` → 종료 0이면 첫 줄 `모델: <이름>` 뒤에 답. 다른 회사 모델이 없거나 실패·시간 초과면 종료 3.
- `node .claude/arch/slot.js <번호> <새 브랜치> <기준>` → 슬롯 경로 한 줄. 슬롯은 `.claude/worktrees/slot-<번호>`.
- git 훅은 `.claude/hooks/gate.js`(이름 유지, 설치기가 이 이름으로 옛 훅 줄을 걸러 낸다).
- 틀: 묶음 `templates/cycle.md` → 프로젝트 `.claude/arch/cycle.md`(설치할 때마다 덮어씀), 묶음 `templates/IMPOSSIBLE.md` → 프로젝트 `docs/IMPOSSIBLE.md`(없을 때만). 기획 지시문은 이 프로젝트 쪽 경로를 쓴다.
- 완료 조건 명령은 `bash -c '…'`로 감싼다 (Windows에서 `.cmd` 명령이 셸 없이 안 돌아 `fail`로 적히는 것을 막는다).
- 시험은 4.0 방식: `tests/<기능>.sh`가 `tests/lib.sh`를 source하고 마지막 줄 `통과 N · 실패 M`.

| 기능 | 어디에 | 어떻게 | 테스트 (작동하는지 하나) |
| --- | --- | --- | --- |
| 1. 장치 줄이기 (웨이브 1) | `.claude/hooks/gate.js`, `gate/common.js`, `gate/main.js`, `.claude/settings.json`, `tests/install.sh`(목록), `tests/lib.sh`. 지움: `gate/merge.js`·`worker.js`·`record.js`·`conflict.js`, `tests/merge.sh`·`record.sh`·`conflict.sh`·`worker.sh`·`flow.sh` | git 훅은 둘만 한다: Claude Code가 실행한 커밋이면 main·master 커밋·합치기 거부, `codePaths`∪`testPaths`가 바뀐 커밋이면 `commands`. 승인 줄·검증 기록·합치기 검사·충돌 훅을 없앤다. settings.json은 `agent`·`worktree`·`permissions.deny`만 남기고 `hooks`를 지운다 | `bash tests/install.sh` 통과, 실패 0 (gate·main·install-hooks). `rg "arch-verified\|사람 승인\|merge-tree" .claude/hooks .claude/settings.json` 0건 (planner.md는 기능 5가 고친다) |
| 2. 장부와 지표 (웨이브 1) | 새 `.claude/arch/ledger.js`, `tests/ledger.sh` | `done`: 명령을 돌려 0이면 `done`, 아니면 `fail`을 적고 명령의 종료 코드로 끝낸다. 같은 일의 세 번째 `fail`이면 `fold`도 적고 「접음」을 출력. `metrics`: 되돌린 비율(`reverted`/`merged`), 근거→결정 시간(주기 「## 보고」 커밋 시각 → 그 커밋을 처음 담은 main 커밋 시각, git log로), 제때 접은 비율(`fold` 가운데 시도 3 이하) | `bash tests/ledger.sh`: 실패하는 명령은 `done` 줄이 없고 세 번째에 `fold`; 고정 장부로 `metrics` 세 숫자가 맞음 |
| 3. 다른 회사 모델 (웨이브 1) | 새 `.claude/arch/cross.js`, `tests/cross.sh` | PATH에서 `codex`(`codex exec`) → `gemini`(`gemini -p`) 순으로 찾아 프롬프트를 넘긴다. 없음·0이 아님·시간 초과(기본 600초, `ARCH_CROSS_TIMEOUT`)는 모두 종료 3 | `bash tests/cross.sh`: 가짜 `codex`를 PATH에 두면 `모델: codex`와 그 답; 둘 다 없으면 3; 멈추는 가짜는 시간 초과로 3 |
| 4. 워크트리 슬롯 (웨이브 1) | 새 `.claude/arch/slot.js`, `tests/slot.sh` | 슬롯이 없으면 `git worktree add`, 있으면 그 안에서 `<기준>`으로부터 새 브랜치로 바꾼다. 무시된 파일(Unity `Library/`)은 남긴다. 커밋 안 된 변경이 있으면 거부. `.claude/worktrees/`를 `.git/info/exclude`에 넣는다 | `bash tests/slot.sh`: 다시 쓸 때 무시된 `Library/x`가 남음; 더러운 슬롯은 거부, 종료 0이 아님 |
| 5. 에이전트·스킬·틀 (웨이브 2) | `.claude/agents/planner.md`·`worker.md`·`verifier.md`, 새 `.claude/skills/correct/SKILL.md`, `.claude/skills/verify-setup/SKILL.md`·`references/unity.md`, 새 `templates/cycle.md`·`templates/IMPOSSIBLE.md`, 새 `THIRD-PARTY-NOTICES.md`, 새 `tests/docs.sh` | 「정한 것」 전부를 글로: planner = 캐묻기 한 번·계획 틀·첫 웨이브 전 일 쌍 점검표·웨이브와 슬롯·합치기 직전 영향 판정·주기 끝 검증(반박·스위퍼·관점 리뷰·cross.js·게임 동작이 바뀌면 verify)·보고 틀·멈춤 규칙·배수. worker = 묻지 않음, 판정 한 줄, 멈춤 다섯, 슬롯에서 일함, 완료는 `ledger.js done`으로만, 충돌은 주기 브랜치를 자기 브랜치에 합쳐 푼다. verifier = 읽기 전용, 받은 모드 하나, 증거·재현 없는 지적은 버림. correct·verify-setup은 pstack 원문을 옮기고(MIT 고지), correct는 모델이 부를 수 있게 | `bash tests/docs.sh`: 에이전트·스킬마다 머리말 `name`·`description`, 본문의 `.claude/arch/*.js` 경로가 모두 있음, `correct`에 `disable-model-invocation` 없음, `rg "arch-verified\|사람 승인\|merge-tree" .claude` 0건 |
| 6. 설치 (웨이브 2) | `install.sh`, `tests/install-hooks.sh`, `tests/install.sh`(목록에 새 시험 더함) | 새 폴더(`.claude/arch/`, `.claude/skills/`, `templates/`의 틀)를 복사. 4.0에서 올라오면 옛 모듈(`gate/merge.js`·`worker.js`·`record.js`·`conflict.js`)과 settings의 옛 훅 줄을 지운다. settings에 `hooks`가 없어도 합치기가 깨지지 않게. git 2.38 요구는 merge-tree를 안 쓰면 뺀다 | `bash tests/install-hooks.sh`: 4.0을 깐 저장소에 다시 깔면 옛 모듈·훅 줄이 없고 원래 `pre-push`는 남음 |
| 7. README·VERSION (웨이브 3) | `README.md`, `VERSION` | 5판으로 다시 쓴다: 목표 둘, 흐름, 장치 넷과 한계, 설치, 시험, 원천 다섯. 3번 줄 「새 4판은 pstack」을 지운다. `VERSION` 5.0.0 | `rg "새 4판은" README.md` 0건, `cat VERSION` = `5.0.0`, README에 적힌 경로가 모두 있음 |
| 8. main 보호 넓히기 (웨이브 4) | 새 `githooks/reference-transaction`, `install.sh`(git 2.28 검사), `tests/main.sh`·`tests/install-hooks.sh`(덧붙이기만), `README.md`(장치 표·한계·요구 사항) | 상태가 `prepared`일 때 표준 입력의 줄에 `refs/heads/main`·`refs/heads/master`가 있고 `CLAUDECODE=1`이면 실패로 끝내 이동을 취소한다(메시지는 지금의 main 거부와 같게, `rebase`가 멈췄으면 `git rebase --abort`를 알림). 판정은 sh 훅 안에서 끝내고 node를 띄우지 않는다(커밋·가져오기마다 여러 번 불리므로). main·master 이름은 `gate/main.js`와 같게. 원래 `reference-transaction`이 있으면 설치기가 `.project`로 옮기고, 묶음 훅이 같은 입력으로 그것을 먼저 돌린다. git 2.28 미만이면 설치하지 않는다. README는 막는 것과 남는 한계(`.git/refs` 파일 직접 쓰기, `CLAUDECODE` 바꾸기, 훅 고치기)로 고친다 | `bash tests/main.sh`: 설치한 임시 저장소의 main에서 `CLAUDECODE=1`로 `merge --ff`·`rebase`·`cherry-pick`·`revert --no-edit`·`reset --hard`·`update-ref`·`am` 일곱이 모두 실패하고 main이 그대로다. 같은 명령을 사람(`CLAUDECODE` 없음)이 하면 되고, 에이전트가 main이 아닌 브랜치에서 `reset --hard`·`rebase`를 하면 된다 |
| 9. main 바뀜 보이기 (웨이브 5) | `.claude/arch/ledger.js`, `tests/ledger.sh`(덧붙이기만), `.claude/agents/planner.md`, `templates/cycle.md`, `README.md`(장치 표·한계) | 새 `node .claude/arch/ledger.js start <cycle-NN>`: 사건 `start`, 넷째 칸에 그때 main 값(main이 없으면 master). `metrics <cycle-NN>`의 첫 줄: 값이 같으면 `main: 그대로 (<값>)`, 다르면 `⚠ 주기 동안 main 이 바뀜: <시작 값> → <지금 값>`, `start`가 없으면 `main: 시작 값 없음`. 기획은 주기 브랜치를 만들 때 `start`를 적고, 보고 틀은 맨 위에 그 첫 줄을 옮긴다. README는 main 보호를 「막기: 에이전트의 main 커밋·합치기 / 나머지 길은 보고 맨 위에 뜬다」로 적고, 누가 옮겼는지는 모른다(사람이 주기 중에 합쳐도 뜬다)를 한계에 | `bash tests/ledger.sh`: `start` 뒤 main이 그대로면 경고가 없고, 사람이 main을 옮기면 `metrics` 첫 줄이 두 값과 함께 경고를 낸다 |

웨이브 1의 넷은 엔진 없이 동시에. 같은 파일을 두 기능이 건드리지 않는다(`tests/install.sh`는 1이 줄이고 6이 더한다 — 6이 1 위에서 돈다).

구조 고침 (2026-12-16, 승인 뒤): 기능 1의 rg 범위를 `.claude/hooks`·`settings.json`으로 좁히고, `.claude` 전체 0건은 기능 5의 완료 조건으로 옮겼다. `planner.md`가 기능 5의 파일이라 기능 1이 채울 수 없었다.

구조 고침 (2026-12-16): 일 이름을 「짧은 영문」에서 「짧은 이름(탭·줄바꿈 없음, 한글 가능)」으로. 한글 경로·이름을 시험하는 구현을 그대로 받는다.

구조 고침 (2026-12-16): 웨이브 2 전에 틀의 설치 경로와 완료 조건 명령 감싸기를 전역 인터페이스에 더했다. `tests/install.sh` 목록에는 기능 6이 `ledger cross slot docs`를 더한다(`docs.sh`는 기능 5가 만든다 — 둘을 합친 뒤에 전체가 돈다).

구조 고침 (2026-12-16): 기능 5가 `install.sh`에 한 줄을 더한다 — `THIRD-PARTY-NOTICES.md`를 프로젝트 `.claude/arch/THIRD-PARTY-NOTICES.md`로 복사(MIT는 사본마다 고지를 함께 두라고 한다). 기능 5는 먼저 cycle-03을 자기 브랜치에 합친다.

웨이브 4는 기능 8 하나. 기능 7이 쓴 README를 다시 고치므로 합친 cycle-03(b0287a6) 위에서 돈다. 기존 시험 줄은 고치지 않는다.

구조 고침 (2026-12-16, 사람 「4판도 고쳐」): 기능 8이 머리 주석의 낡은 「4판」을 「5판」으로 고친다 — `githooks/pre-commit:3`, `tests/main.sh:2`, `tests/gate.sh:2`, `tests/install-hooks.sh:2`. 4판에서 올라오는 일을 말하는 줄(`README.md:3·92`, `install.sh:5·51`)은 그대로 둔다.

구조 고침 (2026-12-16, 기능 8 검증): Windows·macOS처럼 대소문자를 가리지 않는 파일 시스템에서는 `refs/heads/MAIN`이 main과 같은 브랜치라, 이름 비교는 대소문자를 가리지 않는다 — `githooks/reference-transaction`과 `.claude/hooks/gate/main.js` 둘 다. 기능 8이 `gate/main.js`도 고친다. README 한계는 실제 동작에 맞춘다.

웨이브 5는 기능 9 하나. 기능 8은 버린다(브랜치 `worktree-agent-a9d6f1b4e98a1306f`는 합치지 않는다).

구조 고침 (2026-12-16, 사람 「이거 리드미에 적고 8지우고」): 기능 9가 README 한계에 「주기를 main에 합친 뒤 `metrics cycle-NN`을 다시 돌리면 늘 `⚠`가 뜬다(사람이 합친 것도 main이 바뀐 것)」를 더한다. 기능 8 브랜치·워크트리는 지웠다(8293a70).

테스트 변경 승인 (주석 줄만): tests/main.sh tests/gate.sh tests/install-hooks.sh

테스트 변경 승인: tests/merge.sh tests/record.sh tests/conflict.sh tests/worker.sh tests/flow.sh tests/install.sh tests/lib.sh tests/install-hooks.sh

사람 승인: 2026-12-16 「ㅇㅋ 시험 지우는 것까지 승인 ㄱㄱ」

사람 승인 (기능 8): 2026-12-16 「ㅇㅇ」

사람 승인 (기능 9): 2026-12-16 「ㅇㅇ」

## 보고
main: 시작 값 없음 (이번 주기는 `start`가 생기기 전에 시작함)
| 기능 | 결과 | 확인한 것 (명령과 실패 수) | 사람이 볼 것 |
| --- | --- | --- | --- |
| 1. 장치 줄이기 | 합침 d2c2a87 | `bash tests/gate.sh` 실패 0, `bash tests/main.sh` 실패 0 (cycle-03 끝) | 4판 게이트 모듈 넷과 시험 다섯이 지워짐. settings에 훅 없음 |
| 2. 장부와 지표 | 합침 9e59509 (불통과 1번: 첫·마지막 main 커밋을 시험이 못 가림 → 고침) | `bash tests/ledger.sh` 통과 49 · 실패 0 | `node .claude/arch/ledger.js metrics cycle-03`이 이번 주기는 0/0·「보고 없음」 — 이번 주기는 4판 기획 규칙으로 돌아 장부에 `merged`를 적지 않았다 |
| 3. 다른 회사 모델 | 합침 4e2971f (불통과 1번: codex→gemini 순서·0 아닌 종료 미시험 → 고침) | `bash tests/cross.sh` 통과 34 · 실패 0 | 이 PC에는 codex·gemini가 없어 실제로는 종료 3(대신할 Claude 모델로) |
| 4. 워크트리 슬롯 | 합침 f440e13 | `bash tests/slot.sh` 통과 26 · 실패 0 | Unity `Library`가 슬롯을 다시 쓸 때 남는지는 실제 Unity 프로젝트에서 안 봄 |
| 5. 에이전트·스킬·틀 | 합침 e89e6af (불통과 1번: IMPOSSIBLE 규칙을 실행할 말이 기획 글에 없음 → 고침; MIT 고지를 설치에도) | `bash tests/docs.sh` 통과 29 · 실패 0 | 새 세션에서 기획·워커·검증 글이 실제로 그대로 도는지는 안 돌려 봄 |
| 6. 설치 | 합침 dad9f23 | `bash tests/install-hooks.sh` 통과 76 · 실패 0 | 4판 업그레이드 시험은 커밋 db54017이 있어야 돌아 얕은 클론에서 실패 |
| 7. README·VERSION | 합침 b0287a6 (불통과 1번: main 보호 한계를 좁게 적음 → 고침) | `bash tests/install.sh` 통과 235 · 실패 0, `cat VERSION` = 5.0.0 | README 한계 절이 main 보호의 빈틈(`merge --ff`·`rebase`·`cherry-pick`·`revert`·`reset`·`update-ref`)을 그대로 적음 — 기능 9로 뚫리면 보고 맨 위에 뜬다 |
| 8. main 보호 넓히기 | 버림 (불통과 3번 뒤, 사람 「완전히 막지 못하는건 막는방식은 단순하게 뚫렸을떄는 크게 보이게」로 기능 9로 바꿈). 브랜치 `worktree-agent-a9d6f1b4e98a1306f`(8293a70)는 합치지 않고 남겨 둠 | — | 브랜치를 지워도 되는지 |
| 9. main 바뀜 보이기 | 합침 c88ca7b | `bash tests/ledger.sh` 통과 72 · 실패 0, `bash tests/install.sh` 통과 258 · 실패 0. 검증이 `merge --ff`·`reset --hard`·`update-ref`·`branch -C x main`·`reflog delete --updateref`·`.git/refs` 직접 쓰기·`MAIN`(Windows)·`rebase`·`cherry-pick`·`revert`로 main을 옮겨 모두 `⚠` 확인 | 주기를 main에 합친 뒤 `metrics cycle-NN`을 다시 돌리면 늘 `⚠`가 뜬다(README에 아직 없음). 이번 주기는 `start` 전에 시작해 첫 줄이 `main: 시작 값 없음` |
