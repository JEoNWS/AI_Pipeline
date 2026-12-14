#!/usr/bin/env bash
# 4판 대표 시험: bash tests/install.sh
set -u
src="$(cd "$(dirname "$0")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
pass=0; fail=0
ok()  { if "$@" >/dev/null 2>&1; then pass=$((pass+1)); else fail=$((fail+1)); echo "실패: $*"; fi; }
no()  { if "$@" >/dev/null 2>&1; then fail=$((fail+1)); echo "실패(통과하면 안 됨): $*"; else pass=$((pass+1)); fi; }

p="$tmp/p"; mkdir -p "$p/src" "$p/tests" "$p/docs/cycles"
cd "$p"
git init -q -b main
git config user.name t; git config user.email t@t
echo a > src/a.txt; printf 'x\ny\n' > tests/t.txt
git add -A; git commit -qm init
bash "$src/install.sh" "$p" >/dev/null
printf '{ "codePaths": ["src/", "tests/"], "testPaths": ["tests/"], "commands": ["test ! -e src/broken"] }\n' > .claude/arch.json
git add -A; git commit -qm 설치

# 설치
ok grep -q '"agent": "planner"' .claude/settings.json
ok test "$(git config merge.ff)" = false
no grep -Eq '^tools:.*(Edit|Write)' .claude/agents/planner.md
no grep -Eq '^tools:.*(Edit|Write)' .claude/agents/verifier.md

# 주기 브랜치: 문서만은 통과, 코드 직접 커밋은 거부
git switch -qc cycle-01
printf '# 주기 01\n' > docs/cycles/cycle-01.md
git add -A; ok git commit -qm 계획
echo b >> src/a.txt; git add -A
no git commit -qm 직접
git reset -q --hard

# 워커 브랜치: 빌드·테스트만
git switch -qc w1
echo c >> src/a.txt; git add -A; ok git commit -qm 워커
touch src/broken; git add -A; no git commit -qm 깨짐
git reset -q --hard; git clean -qfd

verify() { printf '{"last_assistant_message":"%s"}' "$1" | node .claude/hooks/gate.js record; }

# 합치기: 승인 없음 → 거부, 검증 없음 → 거부, 둘 다 있으면 통과
git switch -q cycle-01
no git merge -q --no-edit w1; git merge --abort 2>/dev/null
printf '# 주기 01\n사람 승인: 오늘 네\n' > docs/cycles/cycle-01.md; git add -A; git commit -qm 승인
no git merge -q --no-edit w1; git merge --abort 2>/dev/null
verify '판정 불통과 · 대상 w1'
no git merge -q --no-edit w1; git merge --abort 2>/dev/null
verify '판정 통과 · 대상 w1'
ok git merge -q --no-edit w1

# 검증 뒤 커밋을 더하면 다시 검증해야
git switch -q w1; echo d >> src/a.txt; git add -A; git commit -qm 더함
git switch -q cycle-01
no git merge -q --no-edit w1; git merge --abort 2>/dev/null

# 기존 테스트 줄을 지우면 거부, 승인 줄이 있으면 통과
git switch -qc w2
printf 'x\n' > tests/t.txt; git add -A; git commit -qm 테스트줄삭제
verify '판정 통과 · 대상 w2'
git switch -q cycle-01
no git merge -q --no-edit w2; git merge --abort 2>/dev/null
printf '테스트 변경 승인: tests/t.txt\n' >> docs/cycles/cycle-01.md; git add -A; git commit -qm 테스트승인
ok git merge -q --no-edit w2

echo "통과 $pass · 실패 $fail"
[ "$fail" -eq 0 ]
