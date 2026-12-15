#!/usr/bin/env bash
# 4판 시험 — 설치(install.sh): bash tests/install-hooks.sh
. "$(dirname "$0")/lib.sh"

ok fx install
# 설치
ok grep -q '"agent": "planner"' .claude/settings.json
ok test "$(git config merge.ff)" = false
no grep -Eq '^tools:.*(Edit|Write)' .claude/agents/planner.md
no grep -Eq '^tools:.*(Edit|Write)' .claude/agents/verifier.md
ok grep -qF 'Bash(git commit* -n*)' .claude/settings.json
ok grep -qF 'Bash(*--ff-only*)' .claude/settings.json

# 설치: 원래 훅(Git LFS 흉내)은 .githooks 로 옮겨 돈다. 합치기 때 pre-commit.project 는 한 번 더 돌지 않는다
mkdir -p "$tmp/lfs/src" && cd "$tmp/lfs"
ok git init -q -b main; git config user.name t; git config user.email t@t
echo a > src/a.txt; ok git add -A; ok git commit -qm init
printf '#!/bin/sh\necho push\n' > .git/hooks/pre-push
printf '#!/bin/sh\necho c >> "%s"\n' "$tmp/lfs-log" > .git/hooks/pre-commit
printf '#!/bin/sh\necho m >> "%s"\n' "$tmp/lfs-log" > .git/hooks/pre-merge-commit
chmod +x .git/hooks/pre-push .git/hooks/pre-commit .git/hooks/pre-merge-commit
ok bash "$src/install.sh" "$PWD"
ok grep -q 'echo push' .githooks/pre-push
ok test -x .githooks/pre-commit.project
ok grep -q '^# arch-gate' .githooks/pre-commit
ok grep -q '^# arch-gate' .githooks/pre-merge-commit
rm -f "$tmp/lfs-log"; echo r > r.txt; ok git add -A; ok git commit -qm 문서
ok test "$(cat "$tmp/lfs-log")" = c
ok git switch -qc side; echo s > s.txt; ok git add -A; ok git commit -qm side; ok git switch -q main
rm -f "$tmp/lfs-log"; ok git merge -q --no-edit side
ok test "$(cat "$tmp/lfs-log")" = m
# 다시 설치해도 묶음 훅을 원래 훅으로 옮기지 않는다
ok bash "$src/install.sh" "$PWD"
ok grep -q 'echo c' .githooks/pre-commit.project

# 설치 전 훅 폴더가 다른 폴더(core.hooksPath 상대 경로)여도 원래 훅은 .githooks 로 옮긴다.
# 다시 설치해도 묶음 훅(# arch-gate)은 감싸지 않고, 사용자 Claude 훅은 남고 묶음 훅 항목은 하나다
mkdir -p "$tmp/custom/hooks-old" "$tmp/custom/.claude" && cd "$tmp/custom"
ok git init -q -b main
git config core.hooksPath hooks-old
printf '#!/bin/sh\necho old\n' > hooks-old/pre-commit
printf '{"hooks":{"SubagentStop":[{"hooks":[{"type":"command","command":"echo keep"}]}]}}\n' > .claude/settings.json
ok bash "$src/install.sh" "$PWD"; ok bash "$src/install.sh" "$PWD"
ok grep -q 'echo old' .githooks/pre-commit.project
ok test ! -e .githooks/pre-merge-commit.project
ok grep -q 'echo keep' .claude/settings.json
ok test "$(grep -cF 'hooks/gate.js\" record' .claude/settings.json)" -eq 1

# 훅 폴더 설정이 없어도 .githooks 에 있던 원래 pre-commit 은 pre-commit.project 로 옮겨 커밋 때 돈다
mkdir -p "$tmp/gh/.githooks" && cd "$tmp/gh"
ok git init -q -b main; git config user.name t; git config user.email t@t
printf '#!/bin/sh\ntouch "%s"\n' "$tmp/gh-ran" > .githooks/pre-commit; chmod +x .githooks/pre-commit
ok bash "$src/install.sh" "$PWD"
ok grep -qF "$tmp/gh-ran" .githooks/pre-commit.project
ok grep -q '^# arch-gate' .githooks/pre-commit
echo r > r.txt; ok git add -A; ok git commit -qm 문서
ok test -e "$tmp/gh-ran"

# git 2.38 미만이면 설치하지 않는다
mkdir -p "$tmp/oldgit" "$tmp/old" && cd "$tmp/old" && git init -q
printf '#!/bin/sh\n[ "$1" = version ] && { echo "git version 2.30.1"; exit 0; }\nexec "%s" "$@"\n' "$(command -v git)" > "$tmp/oldgit/git"
chmod +x "$tmp/oldgit/git"
no env PATH="$tmp/oldgit:$PATH" bash "$src/install.sh" "$PWD"
env PATH="$tmp/oldgit:$PATH" bash "$src/install.sh" "$PWD" > "$tmp/old-out" 2>&1
ok grep -q 'git 2.38' "$tmp/old-out"
ok test ! -e .claude

echo "통과 $pass · 실패 $fail"
[ "$fail" -eq 0 ]
