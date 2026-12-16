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

## 구조
| 기능 | 어디에 | 어떻게 | 테스트 (작동하는지 하나) |
| --- | --- | --- | --- |

사람 승인:

## 보고
| 기능 | 결과 | 확인한 것 (명령과 실패 수) | 사람이 볼 것 |
| --- | --- | --- | --- |
