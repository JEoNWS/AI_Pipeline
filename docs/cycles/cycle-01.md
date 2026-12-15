# 주기 01 — README에 pstack 포크와의 차이(표·플로차트)

## 정한 것
- 새 4판은 JEoNWS/pstack 포크다. 이 저장소(AI Pipeline 4.0.0)는 이전 방식으로 남긴다.
- README에 pstack 포크와의 차이를 표 한 장과 플로차트로 보인다.
- README는 지금처럼 한국어. 기존 내용(흐름, 무엇이 막나, 한계, 설치·업데이트, 시험)은 그대로 둔다.

## 구조
| 기능 | 어디에 | 어떻게 | 테스트 (작동하는지 하나) |
| --- | --- | --- | --- |
| 1. pstack과의 차이 | `README.md` 맨 위(제목 바로 아래) | 제목의 "(4판)"을 "(4.0)"으로 바꾸고, 바로 아래 안내 한 줄: 새 4판은 https://github.com/JEoNWS/pstack, 이 저장소는 이전 방식. 그 아래 절 「pstack 포크와 다른 점」: 표 한 장(바탕, 사람이 정하는 곳, 작업 단위, 구현, 검증, 강제 장치, 반복 실수 처리, main 합치기, 설치, 보고, 보이는 곳)과 mermaid 플로차트 두 개(이 저장소의 주기 흐름: 캐묻기→구조 승인→워커→검증→주기 브랜치 합치기→보고→사람이 main / pstack: `/poteto-mode`→플레이북→Orca 워커→PR→GitHub 자동 시험→사람이 main). pstack 쪽은 지금 JEoNWS/pstack main에 실제로 있는 것만 쓰고, 정했지만 아직 안 넣은 것(모든 PR 독립 검증, PR 형식 검사, 사람이 바로잡으면 `correct` 자동)은 표에 "예정"으로 표시. 사실마다 이 저장소 파일이나 pstack 파일에서 확인 | 표의 사실이 두 저장소 파일과 맞고(이 저장소 `README.md`·`.claude/`·`githooks/`, pstack `skills/poteto-mode/SKILL.md`·`worker.md`·`playbooks/`·`harness/orca.md`), mermaid 블록이 문법 오류 없이 그려진다(`npx -y @mermaid-js/mermaid-cli`로 렌더 성공 또는 그에 준하는 검사). 기존 README 줄은 제목 줄 말고 지워지지 않는다 |

사람 승인: 2026-12-15 「ㅇㅇ」
구조 변경: 주기 중 pstack main이 95e5f13(PR #1~#4)으로 바뀌어, 예정으로 적던 셋(모든 PR 독립 검증, PR 형식 검사, `correct` 자동)이 들어감. 표는 pstack main 95e5f13 기준으로 쓰고 "예정" 표시는 뺀다. 포크 자동 시험(pstack `.github/workflows/ci.yml`)도 반영. 설치 명령은 pstack `cycle-03`의 README 포크 소개 기준. 사람 승인: 2026-12-15 「A 로」

## 보고
| 기능 | 결과 | 확인한 것 (명령과 실패 수) | 사람이 볼 것 |
| --- | --- | --- | --- |
| 1. pstack과의 차이 | 통과, 합침 (검증 2회, 1회 불통과 후 고침, 주기 중 구조 변경 1회) | 첫 검증이 pstack 쪽 세 칸(Shipping만 합친다, 독립 검증은 Shipping에만, 설치 명령 근거)을 잡음. 그사이 pstack main이 95e5f13이 되어 "예정" 셋을 실제 내용으로 바꿈. 재검증이 표 22칸을 두 저장소 파일과 줄 단위로 대조, `npx -y @mermaid-js/mermaid-cli`로 두 그림 렌더 성공, `git diff`에서 지운 줄은 옛 제목 하나 | 설치 명령의 근거가 pstack `cycle-03`의 README라서, pstack `cycle-03`이 main에 합쳐져야 표의 "main에는 아직 없다"가 사실과 다시 맞지 않게 됨(그때 한 구절 손볼 것). pstack 그림에 PR 검증 단계와 FAIL 되돌림 추가 |
