#!/usr/bin/env bash
# 4판 시험 — 충돌 자동 되돌리기(gate/conflict.js): bash tests/conflict.sh
. "$(dirname "$0")/lib.sh"

# Claude Code 처럼 훅 JSON 의 cwd 로 부른다. node 가 읽는 경로여야 해서 Git Bash 에서는 pwd -W.
here() { pwd -W 2>/dev/null || pwd; }
hook() { (cd "$tmp" && printf '%s' "$1" | node "$tmp/conflict/.claude/hooks/gate.js" conflict); }
merging() { git rev-parse -q --verify MERGE_HEAD; }

ok fx conflict
ok plan '사람 승인: 오늘 네\n'
ok git switch -qc w1 cycle-01; printf 'a\nw1\n' > src/a.txt; ok git add -A; ok git commit -qm w1
ok git switch -qc w2 cycle-01; printf 'a\nw2\n' > src/a.txt; ok git add -A; ok git commit -qm w2
ok verify '판정 통과 · 대상 w1'; ok git switch -q cycle-01
ok git merge -q --no-edit w1

# 충돌 없는 상태는 0
hook "{\"cwd\":\"$(here)\"}"; ok test $? -eq 0

# 주기 브랜치의 충돌은 되돌리고 2, 메시지를 보인다
no git merge -q --no-edit w2
ok merging
hook "{\"cwd\":\"$(here)\"}" 2> "$tmp/conflict-out"; ok test $? -eq 2
no merging
ok test -z "$(git status --porcelain)"
ok grep -qF '충돌이 나서 합치기를 되돌렸습니다' "$tmp/conflict-out"

# 워커 브랜치의 충돌은 그대로 (워커가 푼다)
ok git switch -q w2
no git merge -q --no-edit cycle-01
hook "{\"cwd\":\"$(here)\"}"; ok test $? -eq 0
ok merging
git merge --abort 2>/dev/null

# 깨진 JSON, 저장소가 아닌 폴더는 0
hook 'not json'; ok test $? -eq 0
mkdir -p "$tmp/plain"; hook "{\"cwd\":\"$(cd "$tmp/plain" && here)\"}"; ok test $? -eq 0

# 설치하면 PostToolUse(Bash) 에 gate.js conflict 항목이 하나, 다시 설치해도 하나
ok bash "$src/install.sh" "$PWD"
count() { node -e 'const s=require(process.argv[1]);console.log((s.hooks.PostToolUse||[]).filter((e)=>e.matcher==="Bash"&&e.hooks.some((h)=>/gate\.js" conflict$/.test(h.command))).length)' "$(here)/.claude/settings.json"; }
ok test "$(count)" = 1

# 충돌난 git merge 는 실패(종료 1)여서 PostToolUse 가 아니라 PostToolUseFailure 로 온다. 거기도 하나, 다시 설치해도 하나
countf() { node -e 'const s=require(process.argv[1]);console.log((s.hooks.PostToolUseFailure||[]).filter((e)=>e.matcher==="Bash"&&e.hooks.some((h)=>/gate\.js" conflict$/.test(h.command))).length)' "$(here)/.claude/settings.json"; }
ok test "$(countf)" = 1
ok bash "$src/install.sh" "$PWD"
ok test "$(count)" = 1
ok test "$(countf)" = 1

echo "통과 $pass · 실패 $fail"
[ "$fail" -eq 0 ]
