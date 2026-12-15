#!/usr/bin/env bash
# 4판 시험 — main 거부(gate/main.js): bash tests/main.sh
. "$(dirname "$0")/lib.sh"

ok fx agent
ok plan '사람 승인: 오늘 네\n'
ok worker w1
# main 은 사람이 합친다. Claude Code(CLAUDECODE=1)의 main 커밋·합치기 커밋은 문서만 바꿔도 커밋 훅이 거부한다
ok git switch -q main
no env CLAUDECODE=1 git merge -q --no-edit cycle-01; git merge --abort 2>/dev/null
echo r > readme.md; ok git add -A
no env CLAUDECODE=1 git commit -qm 메인
git reset -q --hard; git clean -qfd
ok test "$(git rev-parse main)" = "$(git rev-parse cycle-01~1)"

echo "통과 $pass · 실패 $fail"
[ "$fail" -eq 0 ]
