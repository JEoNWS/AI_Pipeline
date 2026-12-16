#!/usr/bin/env bash
# AI 개발 아키텍쳐 5판 설치·업데이트: bash install.sh <프로젝트 폴더>
# 에이전트 셋, 게이트, git 훅, .claude/arch 스크립트, 스킬을 복사하고 settings.json 에 묶음 설정을 합친다.
# 프로젝트 설정(.claude/arch.json)과 docs/IMPOSSIBLE.md 는 없을 때만 틀을 놓고, .claude/arch/cycle.md 는 늘 덮어쓴다.
# 4판에서 올라오면 옛 게이트 모듈과 settings.json 의 옛 훅 줄(gate.js)을 지운다.
# 설치 전 훅 폴더의 원래 훅(Git LFS 등)은 .githooks 로 옮겨 계속 돌게 한다.
set -euo pipefail
src="$(cd "$(dirname "$0")" && pwd)"
dst="$(cd "${1:-.}" && pwd)"
git -C "$dst" rev-parse --git-dir >/dev/null

mkdir -p "$dst/.claude/agents" "$dst/.claude/hooks" "$dst/.claude/arch" "$dst/.githooks"

# 원래 훅을 .githooks 로 옮긴다. 묶음이 주는 이름이면 <이름>.project 로 (묶음 훅이 먼저 돌린다).
# .githooks 에 이미 있던 것도, 설치 전 훅 폴더(core.hooksPath, 없으면 .git/hooks)의 것도. 묶음 훅(표지 # arch-gate)은 옮기지 않는다.
# 묶음이 주지 않는 이름(pre-push 등)은 .githooks 에 없을 때만 복사한다.
new="$(cd "$dst/.githooks" && pwd)"
old="$(cd "$dst" && cd "$(git rev-parse --git-path hooks)" 2>/dev/null && pwd || true)"
ours() { grep -q '^# arch-gate' "$1"; }
keep() { # $1 = mv 또는 cp, $2 = 원래 훅
  if [ -e "$new/$(basename "$2").project" ]; then echo "! 원래 $(basename "$2") 을 옮기지 못했습니다. .githooks/$(basename "$2").project 가 이미 있어 그것을 씁니다." >&2
  else "$1" "$2" "$new/$(basename "$2").project"; fi
}
for f in "$src"/githooks/*; do
  f="$new/$(basename "$f")"
  if [ -f "$f" ] && ! ours "$f"; then keep mv "$f"; fi
done
if [ -n "$old" ] && [ "$old" != "$new" ]; then
  for f in "$old"/*; do
    n="$(basename "$f")"
    [ -f "$f" ] || continue
    case "$n" in *.sample) continue ;; esac
    if [ -e "$src/githooks/$n" ]; then ours "$f" || keep cp "$f"
    elif [ ! -e "$new/$n" ]; then cp "$f" "$new/$n"; fi
  done
fi
cp "$src"/.claude/agents/*.md "$dst/.claude/agents/"
rm -f "$dst"/.claude/hooks/gate/{merge,worker,record,conflict}.js
cp -R "$src/.claude/hooks/gate.js" "$src/.claude/hooks/gate" "$dst/.claude/hooks/"
cp -R "$src/.claude/arch" "$dst/.claude/"
# 스킬·틀은 묶음에 있을 때만 (없어도 설치는 계속한다)
[ ! -d "$src/.claude/skills" ] || cp -R "$src/.claude/skills" "$dst/.claude/"
[ ! -f "$src/THIRD-PARTY-NOTICES.md" ] || cp "$src/THIRD-PARTY-NOTICES.md" "$dst/.claude/arch/" # MIT: 사본마다 고지를 함께 둔다
[ ! -f "$src/templates/cycle.md" ] || cp "$src/templates/cycle.md" "$dst/.claude/arch/cycle.md"
[ ! -f "$src/templates/IMPOSSIBLE.md" ] || [ -f "$dst/docs/IMPOSSIBLE.md" ] || { mkdir -p "$dst/docs" && cp "$src/templates/IMPOSSIBLE.md" "$dst/docs/IMPOSSIBLE.md"; }
cp "$src"/githooks/* "$dst/.githooks/"
chmod +x "$dst"/.githooks/*
[ -f "$dst/.claude/arch.json" ] || cp "$src/templates/arch.json" "$dst/.claude/arch.json"

# settings.json: agent·worktree 는 묶음 것으로, permissions.deny 는 더한다.
# 훅은 묶음 훅(gate.js, 4판의 옛 줄 포함)을 빼고 묶음 항목을 뒤에 더한다. 다른 훅과 키는 그대로. 남는 훅이 없으면 hooks 키를 지운다.
node -e '
const fs = require("fs");
const [from, to] = process.argv.slice(1);
const a = JSON.parse(fs.readFileSync(from, "utf8"));
let b = {};
try { b = JSON.parse(fs.readFileSync(to, "utf8")); } catch {}
b.agent = a.agent;
b.worktree = Object.assign(b.worktree || {}, a.worktree);
b.permissions = b.permissions || {};
b.permissions.deny = [...new Set([...(b.permissions.deny || []), ...a.permissions.deny])];
const hooks = b.hooks || {};
for (const ev of Object.keys(hooks)) {
  hooks[ev] = hooks[ev]
    .map((e) => Object.assign({}, e, { hooks: (e.hooks || []).filter((h) => !/\.claude\/hooks\/gate\.js/.test(h.command || "")) }))
    .filter((e) => e.hooks.length);
  if (!hooks[ev].length) delete hooks[ev];
}
for (const ev of Object.keys(a.hooks || {})) hooks[ev] = [...(hooks[ev] || []), ...a.hooks[ev]];
if (Object.keys(hooks).length) b.hooks = hooks; else delete b.hooks;
fs.writeFileSync(to, JSON.stringify(b, null, 2) + "\n");
' "$src/.claude/settings.json" "$dst/.claude/settings.json"

# 워크트리에서도 메인 폴더의 훅을 쓰게 절대 경로로. 합치기는 늘 합치기 커밋을 만들어 pre-merge-commit 을 거치게.
git -C "$dst" config core.hooksPath "$dst/.githooks"
git -C "$dst" config merge.ff false

echo "AI 개발 아키텍쳐 $(cat "$src/VERSION") 설치: $dst"
echo "- .claude/arch.json 의 codePaths·testPaths·commands 를 이 프로젝트에 맞게 채우세요."
echo "- 코드 스타일은 포니테일 플러그인: /plugin marketplace add DietrichGebert/ponytail → /plugin install ponytail@ponytail"
echo "- 새 Claude Code 세션부터 메인 세션이 기획(planner)으로 뜹니다."
