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
ok test -e .claude/arch/ledger.js
ok test -e .claude/arch/cross.js
ok test -e .claude/arch/slot.js
# 묶음에 Claude 훅이 없으면 빈 hooks 키도 남기지 않는다
no grep -q '"hooks"' .claude/settings.json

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
# 다시 설치해도 묶음 훅(# arch-gate)은 감싸지 않고, 사용자 Claude 훅은 남고 묶음 훅 항목은 없다
mkdir -p "$tmp/custom/hooks-old" "$tmp/custom/.claude" && cd "$tmp/custom"
ok git init -q -b main
git config core.hooksPath hooks-old
printf '#!/bin/sh\necho old\n' > hooks-old/pre-commit
printf '{"hooks":{"SubagentStop":[{"hooks":[{"type":"command","command":"echo keep"}]}]}}\n' > .claude/settings.json
ok bash "$src/install.sh" "$PWD"; ok bash "$src/install.sh" "$PWD"
ok grep -q 'echo old' .githooks/pre-commit.project
ok test ! -e .githooks/pre-merge-commit.project
ok grep -q 'echo keep' .claude/settings.json
ok test "$(grep -cF 'hooks/gate.js' .claude/settings.json)" -eq 0

# 훅 폴더 설정이 없어도 .githooks 에 있던 원래 pre-commit 은 pre-commit.project 로 옮겨 커밋 때 돈다
mkdir -p "$tmp/gh/.githooks" && cd "$tmp/gh"
ok git init -q -b main; git config user.name t; git config user.email t@t
printf '#!/bin/sh\ntouch "%s"\n' "$tmp/gh-ran" > .githooks/pre-commit; chmod +x .githooks/pre-commit
ok bash "$src/install.sh" "$PWD"
ok grep -qF "$tmp/gh-ran" .githooks/pre-commit.project
ok grep -q '^# arch-gate' .githooks/pre-commit
echo r > r.txt; ok git add -A; ok git commit -qm 문서
ok test -e "$tmp/gh-ran"

# 4.0을 깐 저장소에 다시 깔면 옛 모듈·옛 훅 줄이 없고, 원래 pre-push 와 사용자 Claude 훅은 남는다. 또 깔아도 같은 결과
mkdir -p "$tmp/v4" "$tmp/up/.claude" && cd "$tmp/up"
ok eval 'git -C "$src" archive db54017 | tar -x -C "$tmp/v4"'
ok git init -q -b main
printf '#!/bin/sh\necho push\n' > .git/hooks/pre-push; chmod +x .git/hooks/pre-push
printf '{"hooks":{"Stop":[{"hooks":[{"type":"command","command":"echo keep"}]}]}}\n' > .claude/settings.json
ok bash "$tmp/v4/install.sh" "$PWD"
ok test -e .claude/hooks/gate/merge.js
ok grep -qF 'gate.js\" record' .claude/settings.json
ok bash "$src/install.sh" "$PWD"
for m in merge worker record conflict; do ok test ! -e ".claude/hooks/gate/$m.js"; done
ok test -e .claude/hooks/gate/main.js
ok test "$(grep -cF 'hooks/gate.js' .claude/settings.json)" -eq 0
ok grep -q 'echo keep' .claude/settings.json
ok grep -q 'echo push' .githooks/pre-push
ok test -e .claude/arch/ledger.js
cp .claude/settings.json "$tmp/up-settings"
ok bash "$src/install.sh" "$PWD"
ok cmp .claude/settings.json "$tmp/up-settings"

# 묶음의 스킬과 틀을 복사한다: cycle.md 는 설치할 때마다 덮어쓰고, IMPOSSIBLE.md 는 없을 때만
mkdir -p "$tmp/b/.claude/skills/fake" "$tmp/b/templates" "$tmp/tpl" && cd "$tmp/tpl"
ok cp -R "$src/install.sh" "$src/VERSION" "$src/githooks" "$tmp/b/"
ok cp -R "$src/.claude/agents" "$src/.claude/arch" "$src/.claude/hooks" "$src/.claude/settings.json" "$tmp/b/.claude/"
ok cp "$src/templates/arch.json" "$tmp/b/templates/"
echo 스킬 > "$tmp/b/.claude/skills/fake/SKILL.md"; echo 틀1 > "$tmp/b/templates/cycle.md"; echo 불가1 > "$tmp/b/templates/IMPOSSIBLE.md"
ok git init -q -b main
ok bash "$tmp/b/install.sh" "$PWD"
ok grep -q 스킬 .claude/skills/fake/SKILL.md
ok grep -q 틀1 .claude/arch/cycle.md
ok grep -q 불가1 docs/IMPOSSIBLE.md
echo 틀2 > "$tmp/b/templates/cycle.md"; echo 불가2 > "$tmp/b/templates/IMPOSSIBLE.md"
ok bash "$tmp/b/install.sh" "$PWD"
ok grep -q 틀2 .claude/arch/cycle.md
ok grep -q 불가1 docs/IMPOSSIBLE.md

# 합치기 검사(merge-tree)를 없앴으니 git 2.38 미만이어도 설치한다
mkdir -p "$tmp/oldgit" "$tmp/old" && cd "$tmp/old" && git init -q
printf '#!/bin/sh\n[ "$1" = version ] && { echo "git version 2.30.1"; exit 0; }\nexec "%s" "$@"\n' "$(command -v git)" > "$tmp/oldgit/git"
chmod +x "$tmp/oldgit/git"
ok env PATH="$tmp/oldgit:$PATH" bash "$src/install.sh" "$PWD"
ok test -e .claude/settings.json

# 설치하면 MIT 고지가 프로젝트에도 있다 (사본마다 고지를 함께 둔다)
mkdir -p "$tmp/mit" && cd "$tmp/mit" && git init -q
ok bash "$src/install.sh" "$PWD"
ok test -s .claude/arch/THIRD-PARTY-NOTICES.md

echo "통과 $pass · 실패 $fail"
[ "$fail" -eq 0 ]
