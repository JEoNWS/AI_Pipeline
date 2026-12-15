# 주기 02 — README 설치 칸의 낡은 한 구절

## 정한 것
- pstack `cycle-03`이 main에 합쳐져(bc99ee0) 「Install this fork」가 pstack main README에 있다. AI Pipeline README 표의 설치 칸에서 "(pstack `cycle-03` 브랜치, main에는 아직 없다)"는 틀린 말이 되었다.

## 구조
| 기능 | 어디에 | 어떻게 | 테스트 (작동하는지 하나) |
| --- | --- | --- | --- |
| 1. 설치 칸 고치기 | `README.md` 19줄 「설치」 행의 pstack 칸 | "이 명령은 포크 README 「Install this fork」에 있다(pstack `cycle-03` 브랜치, main에는 아직 없다)."에서 괄호를 지워 "이 명령은 포크 README 「Install this fork」에 있다."로. 다른 줄은 건드리지 않는다 | `rg "main에는 아직 없다" README.md` 0건, `git -C D:/Work/WSPlayGround/pstack show origin/main:README.md`에 그 명령과 「Install this fork」가 있음, `git diff main`이 그 한 줄만 바꿈 |

사람 승인: 2026-12-15 「ㅇㅇ 진행해」

## 보고
| 기능 | 결과 | 확인한 것 (명령과 실패 수) | 사람이 볼 것 |
| --- | --- | --- | --- |
| 1. 설치 칸 고치기 | 통과, 합침 (검증 1회) | `rg "main에는 아직 없다" README.md`: 고치기 전 1건 → 0건. pstack origin/main(bc99ee0) README 5줄 「Install this fork」, 8줄 명령이 우리 README와 글자까지 같음. 바뀐 줄은 README 19줄 하나 | 없음 |
