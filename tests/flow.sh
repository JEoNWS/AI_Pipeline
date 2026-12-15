#!/usr/bin/env bash
# 4판 시험 — 주기 하나 전체 흐름: bash tests/flow.sh
. "$(dirname "$0")/lib.sh"

# 정상: CLAUDECODE=1 로 주기 하나 전체, 되돌리기, 사람의 main 합치기
ok fx flow
ok env CLAUDECODE=1 git switch -qc cycle-01
printf '# 주기 01\n사람 승인:\n' > docs/cycles/cycle-01.md; ok git add -A
ok env CLAUDECODE=1 git commit -qm 계획
printf '# 주기 01\n사람 승인: 오늘 네\n' > docs/cycles/cycle-01.md; ok git add -A
ok env CLAUDECODE=1 git commit -qm 승인
ok env CLAUDECODE=1 git worktree add -q -b w1 "$tmp/flow-w1"
echo w1 >> "$tmp/flow-w1/src/a.txt"; ok git -C "$tmp/flow-w1" add -A
ok env CLAUDECODE=1 git -C "$tmp/flow-w1" commit -qm w1
ok verify '판정 통과 · 대상 w1'
ok env CLAUDECODE=1 git merge -q --no-edit w1
printf '## 보고\n| w1 | 통과 |\n' >> docs/cycles/cycle-01.md; ok git add -A
ok env CLAUDECODE=1 git commit -qm 보고
ok env CLAUDECODE=1 git worktree add -q -b w2 "$tmp/flow-w2"
echo w2 > "$tmp/flow-w2/src/b.txt"; ok git -C "$tmp/flow-w2" add -A
ok env CLAUDECODE=1 git -C "$tmp/flow-w2" commit -qm w2
ok verify '판정 통과 · 대상 w2'
before="$(git rev-parse cycle-01)"
ok env CLAUDECODE=1 git merge -q --no-edit w2
ok env CLAUDECODE=1 git reset -q --hard ORIG_HEAD
ok test "$(git rev-parse cycle-01)" = "$before"
ok git switch -q main
ok git merge -q --no-edit cycle-01
ok grep -q w1 src/a.txt

echo "통과 $pass · 실패 $fail"
[ "$fail" -eq 0 ]
