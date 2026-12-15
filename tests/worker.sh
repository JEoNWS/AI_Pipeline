#!/usr/bin/env bash
# 4판 시험 — 승인 전 작업 금지(gate/worker.js): bash tests/worker.sh
. "$(dirname "$0")/lib.sh"

# 승인 전 작업 금지: 승인 안 된 주기에서 갈라진 워커, main 에서 바로 갈라진 워커, 자기 브랜치에 쓴 승인 줄
ok fx early
ok plan '# 주기 01\n사람 승인:\n'
ok git switch -qc w1
echo w1 >> src/a.txt; ok git add -A
no env CLAUDECODE=1 git commit -qm 승인전
git reset -q --hard
printf '# 주기 01\n사람 승인: 워커가 씀\n' > docs/cycles/cycle-01.md; ok git add -A
ok env CLAUDECODE=1 git commit -qm 승인줄
echo w1 >> src/a.txt; ok git add -A
no env CLAUDECODE=1 git commit -qm 자기승인
git reset -q --hard
ok git switch -q cycle-01
printf '# 주기 01\n사람 승인: 오늘 네\n' > docs/cycles/cycle-01.md; ok git add -A; ok git commit -qm 승인
ok git switch -qc wm main
echo wm >> src/a.txt; ok git add -A
no env CLAUDECODE=1 git commit -qm main에서
git reset -q --hard
# 같은 일을 승인된 주기에서 갈라진 워커가 하면 통과
ok git switch -qc w2 cycle-01
echo w2 >> src/a.txt; ok git add -A
ok env CLAUDECODE=1 git commit -qm 승인뒤

# 겹친 주기: 승인된 cycle-01 위에 쌓은 승인 안 된 cycle-02 에서 갈라진 워커는 코드를 커밋하지 못한다. 가장 가까운 주기의 승인만 본다
ok fx stacked
ok plan '# 주기 01\n사람 승인: 오늘 네\n'
ok git switch -qc cycle-02
printf '# 주기 02\n사람 승인:\n' > docs/cycles/cycle-02.md; ok git add -A; ok git commit -qm 계획2
ok git switch -qc w1
echo w1 >> src/a.txt; ok git add -A
no env CLAUDECODE=1 git commit -qm 승인전
git reset -q --hard
# cycle-02 를 승인한 뒤 갈라진 워커는 같은 커밋을 한다
ok git switch -q cycle-02
printf '# 주기 02\n사람 승인: 오늘 네\n' > docs/cycles/cycle-02.md; ok git add -A; ok git commit -qm 승인2
ok git switch -qc w2 cycle-02
echo w1 >> src/a.txt; ok git add -A
ok env CLAUDECODE=1 git commit -qm 승인뒤

echo "통과 $pass · 실패 $fail"
[ "$fail" -eq 0 ]
