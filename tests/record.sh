#!/usr/bin/env bash
# 4판 시험 — 판정 기록(gate/record.js): bash tests/record.sh
. "$(dirname "$0")/lib.sh"

# w_a 통과 기록으로 wa 를 합치지 못한다. w_a 자신은 합친다
ok fx underscore
ok plan '사람 승인: 오늘 네\n'
ok git switch -qc w_a cycle-01; echo reviewed > src/a.txt; ok git add -A; ok git commit -qm reviewed
ok git switch -qc wa cycle-01; echo not-reviewed > src/a.txt; ok git add -A; ok git commit -qm not-reviewed
ok git switch -q cycle-01
ok verify '**판정 통과** · 대상 `w_a`'
no git merge -q --no-edit wa; git merge --abort 2>/dev/null
ok git merge -q --no-edit w_a

# verifier 여럿이 동시에 끝나도 검증 기록을 잃지 않는다 (12개를 동시에 기록하고 모두 합친다)
ok fx parallel
ok plan '사람 승인: 오늘 네\n'
for i in $(seq 1 12); do ok git switch -qc "p$i" cycle-01; echo "$i" > "src/p$i.txt"; ok git add -A; ok git commit -qm "p$i"; done
ok git switch -q cycle-01
for i in $(seq 1 12); do verify "판정 통과 · 대상 p$i" & done; wait
for i in $(seq 1 12); do ok git merge -q --no-edit "p$i"; done

# 꼬리의 「지적 없음」은 통과다. 꼬리의 「불통과」만 기록하지 않는다
ok fx tail
ok plan '사람 승인: 오늘 네\n'
ok worker w3; ok worker w4
ok verify '판정 통과 · 대상 w3 · 지적 없음'
ok verify '판정 통과 · 대상 w4 · 불통과'
no git merge -q --no-edit w4; git merge --abort 2>/dev/null
ok git merge -q --no-edit w3

# 기획의 판단 확인 결과(「근거 확인: …」)는 브랜치 검증이 아니다. 기록을 남기지 않는다
ok fx evidence
ok plan '사람 승인: 오늘 네\n'
ok worker w5
ok verify '근거 확인: 맞음 2 · 틀림 0'
no git merge -q --no-edit w5; git merge --abort 2>/dev/null

echo "통과 $pass · 실패 $fail"
[ "$fail" -eq 0 ]
