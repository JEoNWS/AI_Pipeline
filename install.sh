#!/usr/bin/env bash
# AI 개발 아키텍쳐 4판 설치·업데이트: bash install.sh <프로젝트 폴더>
# 에이전트 셋, 게이트, git 훅을 복사하고 settings.json 에 묶음 설정을 합친다.
# 프로젝트 설정(.claude/arch.json)은 없을 때만 틀을 놓는다.
set -euo pipefail
src="$(cd "$(dirname "$0")" && pwd)"
dst="$(cd "${1:-.}" && pwd)"
git -C "$dst" rev-parse --git-dir >/dev/null

mkdir -p "$dst/.claude/agents" "$dst/.claude/hooks" "$dst/.githooks"
cp "$src"/.claude/agents/*.md "$dst/.claude/agents/"
cp "$src/.claude/hooks/gate.js" "$dst/.claude/hooks/"
cp "$src"/githooks/* "$dst/.githooks/"
chmod +x "$dst"/.githooks/*
[ -f "$dst/.claude/arch.json" ] || cp "$src/templates/arch.json" "$dst/.claude/arch.json"

# settings.json: agent·worktree·hooks.SubagentStop 은 묶음 것으로, permissions.deny 는 더한다. 다른 키는 그대로.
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
b.hooks = Object.assign(b.hooks || {}, a.hooks);
fs.writeFileSync(to, JSON.stringify(b, null, 2) + "\n");
' "$src/.claude/settings.json" "$dst/.claude/settings.json"

# 워크트리에서도 메인 폴더의 훅을 쓰게 절대 경로로. 합치기는 늘 합치기 커밋을 만들어 pre-merge-commit 을 거치게.
git -C "$dst" config core.hooksPath "$dst/.githooks"
git -C "$dst" config merge.ff false

echo "AI 개발 아키텍쳐 $(cat "$src/VERSION") 설치: $dst"
echo "- .claude/arch.json 의 codePaths·testPaths·commands 를 이 프로젝트에 맞게 채우세요."
echo "- 코드 스타일은 포니테일 플러그인: /plugin marketplace add DietrichGebert/ponytail → /plugin install ponytail@ponytail"
echo "- 새 Claude Code 세션부터 메인 세션이 기획(planner)으로 뜹니다."
