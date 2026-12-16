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

## 구조
| 기능 | 어디에 | 어떻게 | 테스트 (작동하는지 하나) |
| --- | --- | --- | --- |

사람 승인:

## 보고
| 기능 | 결과 | 확인한 것 (명령과 실패 수) | 사람이 볼 것 |
| --- | --- | --- | --- |
