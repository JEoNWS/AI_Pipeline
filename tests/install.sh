#!/usr/bin/env bash
# AI 개발 아키텍쳐 설치기와 훅을 검증한다.
#   bash tests/install.sh
# 확인하는 것:
#   - 설치·재설치가 프로젝트 것(CLAUDE.md 프로젝트 칸, arch.json 값, docs 문서, 기존 설정·훅)을 지키는가
#   - 역할 훅이 ①~④를 막고, 막지 말아야 할 것은 통과시키는가
#   - 커밋 훅이 게이트 실패를 막고, 문서만 바뀐 커밋은 통과시키며, 원래 훅을 먼저 돌리는가
#   - 유니티 프로젝트에 유니티 덧붙임이 들어가는가

set -uo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
# Windows(Git Bash)에서는 node 가 읽는 JSON 안의 경로를 D:/... 형식으로 넣어야 한다.
winpath() { (cd "$1" && (pwd -W 2>/dev/null || pwd)); }

pass=0
fail=0
ok() { pass=$((pass + 1)); echo "  ok   $1"; }
no() { fail=$((fail + 1)); echo "  FAIL $1" >&2; }
check() { if eval "$2"; then ok "$1"; else no "$1"; fi; }

export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.invalid
export GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.invalid

# ---------------------------------------------------------------- 준비: 이미 쓰던 프로젝트
dest="$work/project"
mkdir -p "$dest/.claude" "$dest/docs" "$dest/src" "$dest/.claude/skills/local-skill"
git -C "$dest" init -q -b main
cat > "$dest/CLAUDE.md" <<'EOF'
# 내 게임 — 에이전트 규칙

프로젝트 고유 규칙 한 줄.
EOF
printf '# 결정 로그\n\n### [1] 지우면 안 되는 결정\n' > "$dest/docs/decision-log.md"
printf '{"permissions":{"allow":["Bash(git status:*)"]},"hooks":{"Stop":[{"hooks":[{"type":"command","command":"echo keep"}]}]}}' > "$dest/.claude/settings.json"
printf -- '---\nname: local-skill\ndescription: keep\n---\n' > "$dest/.claude/skills/local-skill/SKILL.md"
# Git LFS 같은 원래 훅
printf '#!/bin/sh\necho ran > "$(git rev-parse --show-toplevel)/.old-hook-ran"\n' > "$dest/.git/hooks/pre-commit"
chmod +x "$dest/.git/hooks/pre-commit"
echo 'int x = 1;' > "$dest/src/a.c"
git -C "$dest" add -A && git -C "$dest" commit -q -m init

echo "설치 (두 번)"
bash "$repo_root/install.sh" "$dest" > "$work/install1.log" 2>&1 || { cat "$work/install1.log"; no "첫 설치 종료 코드 0"; }
bash "$repo_root/install.sh" "$dest" > "$work/install2.log" 2>&1 || { cat "$work/install2.log"; no "재설치 종료 코드 0"; }

for s in "$repo_root"/.claude/skills/*/; do
  n="$(basename "$s")"
  check "스킬 $n 설치본이 원본과 같음" "diff -rq '$s' '$dest/.claude/skills/$n' >/dev/null"
done
check "프로젝트 고유 스킬이 남음" "[ -f '$dest/.claude/skills/local-skill/SKILL.md' ]"
for a in worker verifier cleanup-reviewer security-reviewer; do
  check "에이전트 $a 설치" "[ -f '$dest/.claude/agents/$a.md' ]"
done
for a in verifier cleanup-reviewer security-reviewer; do
  check "검사 에이전트 $a 에 수정 도구 없음" "grep -q '^tools: Read, Grep, Glob, Bash$' '$dest/.claude/agents/$a.md'"
done
check "settings.json 의 permissions 가 남음" "grep -q 'Bash(git status:\*)' '$dest/.claude/settings.json'"
check "settings.json 의 원래 훅이 남음" "grep -q 'echo keep' '$dest/.claude/settings.json'"
check "역할 훅이 한 번만 들어감" "[ \$(grep -c 'role-guard.js' '$dest/.claude/settings.json') -eq 1 ]"
check "arch.json 에 설치 버전" "grep -q \"\\\"version\\\": \\\"\$(cat '$repo_root/VERSION')\\\"\" '$dest/.claude/arch.json'"
check "CLAUDE.md 원래 내용이 남음" "grep -q '프로젝트 고유 규칙 한 줄' '$dest/CLAUDE.md'"
check "CLAUDE.md 공통 구간이 한 번만" "[ \$(grep -c 'arch:common:start' '$dest/CLAUDE.md') -eq 1 ]"
check "유니티가 아니면 유니티 구간 없음" "! grep -q 'arch:unity:start' '$dest/CLAUDE.md'"
check "있던 결정 로그를 덮어쓰지 않음" "grep -q '지우면 안 되는 결정' '$dest/docs/decision-log.md'"
for d in core-fun.md tests.md data-map.md tickets/README.md tickets/TEMPLATE.md; do
  check "문서 틀 docs/$d 생김" "[ -f '$dest/docs/$d' ]"
done
check "core.hooksPath 가 메인 폴더 .githooks 의 절대 경로" "[ \"\$(cd \"\$(git -C '$dest' config core.hooksPath)\" && pwd)\" = \"\$(cd '$dest/.githooks' && pwd)\" ]"
check "settings.json 에 파이프라인 파일 편집 금지(permissions.deny)" "grep -q 'Edit(/.claude/hooks/\*\*)' '$dest/.claude/settings.json' && grep -q 'Edit(/.githooks/\*\*)' '$dest/.claude/settings.json'"
check "편집 금지 줄이 재설치에도 한 번만" "[ \$(grep -c 'Edit(/.claude/hooks/' '$dest/.claude/settings.json') -eq 1 ]"
check "arch.json 에 protectedPaths 기본값" "grep -q '\"protectedPaths\"' '$dest/.claude/arch.json'"
check "원래 훅이 pre-commit.project 로" "grep -q 'old-hook-ran' '$dest/.githooks/pre-commit.project'"
check "커밋 게이트 훅 설치" "grep -q 'arch-commit-gate' '$dest/.githooks/pre-commit'"

echo "재설치가 프로젝트 값을 지키는가"
node -e "
const fs=require('fs');const p=process.argv[1];const c=JSON.parse(fs.readFileSync(p,'utf8'));
c.plannerProtected=['src/'];c.gate.paths=['src/'];c.gate.commands=['node -e \"process.exit(1)\"'];c.source='keep-me';
fs.writeFileSync(p,JSON.stringify(c,null,2));" "$(winpath "$dest")/.claude/arch.json"
# 옛 판 공통 구간을 흉내 낸다
node -e "
const fs=require('fs');const p=process.argv[1];let t=fs.readFileSync(p,'utf8');
t=t.replace('## 공통 규칙 (AI 개발 아키텍쳐)','## 옛 공통 규칙');fs.writeFileSync(p,t);" "$(winpath "$dest")/CLAUDE.md"
echo '프로젝트 칸에 더한 줄' >> "$dest/CLAUDE.md.tmp" && rm -f "$dest/CLAUDE.md.tmp"
bash "$repo_root/install.sh" "$dest" > "$work/install3.log" 2>&1 || no "세 번째 설치 종료 코드 0"
check "plannerProtected 가 남음" "grep -q '\"src/\"' '$dest/.claude/arch.json'"
check "source 가 남음" "grep -q 'keep-me' '$dest/.claude/arch.json'"
check "옛 공통 구간이 새 판으로 바뀜" "! grep -q '옛 공통 규칙' '$dest/CLAUDE.md' && grep -q '## 공통 규칙 (AI 개발 아키텍쳐)' '$dest/CLAUDE.md'"
check "그래도 원래 내용은 남음" "grep -q '프로젝트 고유 규칙 한 줄' '$dest/CLAUDE.md'"
check "새 키(gate.measure, gate.cycleEnd, lanes, worktreeSlots)가 더해짐" "node -e \"const c=require(process.argv[1]);process.exit(c.gate.measure&&Array.isArray(c.gate.cycleEnd)&&c.lanes.length&&c.review.requireVerifierBeforeSave===true&&c.worktreeSlots===0?0:1)\" '$(winpath "$dest")/.claude/arch.json'"
check "검사 기록 훅(SubagentStop)이 한 번만 들어감" "[ \$(grep -c 'verify-record.js' '$dest/.claude/settings.json') -eq 1 ]"
node -e "
const fs=require('fs');const p=process.argv[1];const c=JSON.parse(fs.readFileSync(p,'utf8'));
c.lanes=[{name:'규칙',wip:3}];fs.writeFileSync(p,JSON.stringify(c,null,2));" "$(winpath "$dest")/.claude/arch.json"
bash "$repo_root/install.sh" "$dest" > /dev/null 2>&1
check "재설치가 프로젝트의 lanes 를 기본값으로 늘리지 않음" "node -e \"const c=require(process.argv[1]);process.exit(c.lanes.length===1&&c.lanes[0].wip===3?0:1)\" '$(winpath "$dest")/.claude/arch.json'"

# ---------------------------------------------------------------- 역할 훅
echo "역할 훅"
root="$(winpath "$dest")"
guard() { printf '%s' "$1" | CLAUDE_PROJECT_DIR="$root" node "$dest/.claude/hooks/role-guard.js"; }
denied() { guard "$1" | grep -q '"permissionDecision":"deny"'; }
check "① 메인 세션의 보호 폴더 쓰기 거부" "denied '{\"tool_name\":\"Write\",\"tool_input\":{\"file_path\":\"$root/src/b.c\"},\"cwd\":\"$root\"}'"
check "① 상대 경로도 거부" "denied '{\"tool_name\":\"Edit\",\"tool_input\":{\"file_path\":\"src/b.c\"},\"cwd\":\"$root\"}'"
check "① 메인 세션의 문서 쓰기는 통과" "! denied '{\"tool_name\":\"Write\",\"tool_input\":{\"file_path\":\"$root/docs/x.md\"},\"cwd\":\"$root\"}'"
check "① 이름만 비슷한 폴더(srcx/)는 통과" "! denied '{\"tool_name\":\"Write\",\"tool_input\":{\"file_path\":\"$root/srcx/b.c\"},\"cwd\":\"$root\"}'"
check "① 서브에이전트의 보호 폴더 쓰기는 통과" "! denied '{\"agent_id\":\"a1\",\"tool_name\":\"Write\",\"tool_input\":{\"file_path\":\"$root/src/b.c\"},\"cwd\":\"$root\"}'"
check "① 예외 스위치를 켜면 통과" "! (printf '%s' '{\"tool_name\":\"Write\",\"tool_input\":{\"file_path\":\"$root/src/b.c\"},\"cwd\":\"$root\"}' | ARCH_ALLOW_MAIN_EDIT=1 CLAUDE_PROJECT_DIR=\"$root\" node '$dest/.claude/hooks/role-guard.js' | grep -q deny)"
check "① 메인 세션의 경로 없는 편집 MCP 도구 거부" "denied '{\"tool_name\":\"mcp__serena__replace_symbol_body\",\"tool_input\":{},\"cwd\":\"$root\"}'"
check "① 읽기 MCP 도구는 통과" "! denied '{\"tool_name\":\"mcp__serena__find_symbol\",\"tool_input\":{},\"cwd\":\"$root\"}'"
if [ "$(uname -s | cut -c1-5)" = "MINGW" ] || [ "$(uname -s | cut -c1-4)" = "MSYS" ]; then
  # D:/a/b → /d/a/b (mktemp 의 /tmp/... 는 드라이브 형식이 아니라서 직접 만든다)
  gb="/$(printf '%s' "${root%%:*}" | tr 'A-Z' 'a-z')${root#*:}"
  check "① Git Bash 형식 경로(/d/...)도 거부" "denied '{\"tool_name\":\"Write\",\"tool_input\":{\"file_path\":\"$gb/src/b.c\"},\"cwd\":\"$root\"}'"
fi
check "② 서브에이전트 push 거부" "denied '{\"agent_id\":\"a1\",\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"git push origin cycle-01\"},\"cwd\":\"$root\"}'"
check "③ 서브에이전트가 메인 작업 폴더에서 commit 거부" "denied '{\"agent_id\":\"a1\",\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"git commit -m x\"},\"cwd\":\"$root\"}'"
git -C "$dest" worktree add -q "$dest/.claude/worktrees/t1" -b cycle-01-T01 >/dev/null 2>&1
wt="$(winpath "$dest/.claude/worktrees/t1")"
check "③ 서브에이전트가 워크트리 안에서 commit 은 통과" "! denied '{\"agent_id\":\"a1\",\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"git commit -m x\"},\"cwd\":\"$wt\"}'"
check "③ 메인 세션 commit 은 통과" "! denied '{\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"git commit -m x\"},\"cwd\":\"$root\"}'"
# 세션은 메인 폴더에서 시작했고, 명령이 워크트리 경로를 적어 그 폴더에서 일하는 경우 (cwd 는 늘 메인 폴더)
bj() { printf '{%s"tool_name":"Bash","tool_input":{"command":"%s"},"cwd":"%s"}' "$1" "$2" "$3"; }
sub='"agent_id":"a1",'
c="$(bj "$sub" "git -C $wt commit -m x" "$root")"
check "③ 세션은 메인 폴더, git -C <워크트리 절대 경로> commit 은 통과" "! denied '$c'"
c="$(bj "$sub" "cd $wt && git add -A && git commit -m x" "$root")"
check "③ cd <워크트리> && git commit 은 통과" "! denied '$c'"
c="$(bj "$sub" "git -C .claude/worktrees/t1 commit -m x" "$root")"
check "③ 상대 경로 -C 도 실제 폴더로 판단 (통과)" "! denied '$c'"
c="$(bj "$sub" "git commit -m .claude/worktrees/t1" "$root")"
check "③ 명령에 워크트리 경로 글자만 있고 메인 폴더에 커밋하면 거부" "denied '$c'"
c="$(bj "$sub" "git -C $root commit -m x" "$wt")"
check "③ 세션이 워크트리여도 git -C <메인 폴더> commit 은 거부" "denied '$c'"
c="$(bj "$sub" "cd $wt && cd $root && git commit -m x" "$root")"
check "③ 마지막 cd 가 메인 폴더면 거부" "denied '$c'"
c="$(bj "$sub" "git -C \$SLOT commit -m x" "$root")"
check "③ 경로에 변수가 있어 폴더를 정할 수 없으면 거부" "denied '$c'"
c="$(bj "$sub" "SLOT=$wt; git -C \$SLOT commit -m x" "$root")"
check "③ 같은 명령에서 정한 변수 경로는 풀어서 판단 (워크트리면 통과)" "! denied '$c'"
c="$(bj "$sub" "S=$root; cd \$S && git commit -m x" "$root")"
check "③ 변수가 메인 폴더를 가리키면 거부" "denied '$c'"
tmpw="$(winpath "$work")"
c="$(bj "$sub" "S=$tmpw/mut; rm -rf \$S; mkdir -p \$S; cd \$S && git init -q && git add -A && git commit -qm base" "$root")"
check "③ 검사가 저장소 밖 임시 사본에 만든 저장소에서 커밋하는 것은 통과" "! denied '$c'"
c="$(bj "$sub" "git -C $root/new-dir commit -m x" "$root")"
check "③ 아직 없는 폴더라도 프로젝트 안이면 거부" "denied '$c'"
check "④ --no-verify 거부 (메인)" "denied '{\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"git commit --no-verify -m x\"},\"cwd\":\"$root\"}'"
check "④ -n 거부 (서브에이전트, 워크트리 안이어도)" "denied '{\"agent_id\":\"a1\",\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"git commit -n -m x\"},\"cwd\":\"$wt\"}'"
for c4 in "git commit -nm x" "git commit -an -m x" "git commit --no-veri -m x" "git -C $wt commit -qnm x" \
  "git -c core.hooksPath=/dev/null commit -m x" "git config core.hooksPath /tmp/x" "git config --unset core.hooksPath" \
  "HOOKS=/x; git -c core.hooksPath=\$HOOKS commit -m x" "(git commit -nm x)"; do
  check "④ 거부: $c4" "denied '$(bj '"agent_id":"a1",' "$c4" "$root")'"
done
for c4 in "git commit -m nothing -- src/n.c" "git commit -uno -m x" "git commit -m -n" "git config core.hooksPath" "git commit --amend --no-edit"; do
  check "④ 통과: $c4" "! denied '$(bj '' "$c4" "$root")'"
done
check "git status 같은 명령은 통과" "! denied '{\"agent_id\":\"a1\",\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"git status\"},\"cwd\":\"$root\"}'"
check "깨진 입력이면 아무것도 안 막음" "[ -z \"\$(printf 'not json' | node '$dest/.claude/hooks/role-guard.js')\" ]"
git -C "$dest" worktree remove --force "$dest/.claude/worktrees/t1" >/dev/null 2>&1

# ---------------------------------------------------------------- 커밋 훅
echo "커밋 훅"
git -C "$dest" add -A >/dev/null 2>&1 && git -C "$dest" -c core.hooksPath=/dev/null commit -q -m "설치" >/dev/null 2>&1
rm -f "$dest/.old-hook-ran"
echo 'int y = 2;' > "$dest/src/b.c"
git -C "$dest" add src/b.c
check "게이트가 실패하면 코드 커밋 거부" "! git -C '$dest' commit -q -m code >/dev/null 2>&1"
check "원래 훅이 먼저 돌았음" "[ -f '$dest/.old-hook-ran' ]"
git -C "$dest" reset -q
echo '메모' > "$dest/docs/note.md"
git -C "$dest" add docs/note.md
check "문서만 바뀐 커밋은 통과" "git -C '$dest' commit -q -m docs >/dev/null 2>&1"
node -e "
const fs=require('fs');const p=process.argv[1];const c=JSON.parse(fs.readFileSync(p,'utf8'));
c.gate.commands=['node -e \"process.exit(0)\"'];fs.writeFileSync(p,JSON.stringify(c,null,2));" "$root/.claude/arch.json"
git -C "$dest" add src/b.c .claude/arch.json
echo 'int z = 9;' > "$dest/src/loose.c"
git -C "$dest" commit -q -m code > "$work/commit.log" 2>&1
check "게이트가 통과하면 코드 커밋 통과" "git -C '$dest' log -1 --format=%s | grep -q '^code$'"
check "커밋에 안 들어가는 코드 변경이 있으면 경고" "grep -q 'src/loose.c' '$work/commit.log'"
rm -f "$dest/src/loose.c"
setcfg() { node -e "const fs=require('fs');const p=process.argv[1];const c=JSON.parse(fs.readFileSync(p,'utf8'));$1;fs.writeFileSync(p,JSON.stringify(c,null,2));" "$root/.claude/arch.json"; }
nocommit() { git -C "$dest" reset -q; git -C "$dest" checkout -q -- . 2>/dev/null; }
setcfg "c.gate.commands=[]"
echo 'int h = 8;' > "$dest/src/h.c"
git -C "$dest" add src/h.c
check "코드가 바뀌었는데 gate.commands 가 비면 커밋 거부 (장치가 없으면 막힘)" "! git -C '$dest' commit -q -m h >/dev/null 2>&1"
setcfg "c.gate.commands=['node -e \"process.exit(0)\"']"
mv "$dest/.claude/hooks/commit-gate.js" "$work/commit-gate.js.bak"
check "commit-gate.js 가 없으면 커밋 거부" "! git -C '$dest' commit -q -m h >/dev/null 2>&1"
mv "$work/commit-gate.js.bak" "$dest/.claude/hooks/commit-gate.js"
git -C "$dest" reset -q; rm -f "$dest/src/h.c"
# 워커가 자기 워크트리의 arch.json 을 비워도 메인 폴더의 설정으로 게이트가 돈다
git -C "$dest" worktree add -q -b gate-wt "$work/gate-wt" >/dev/null 2>&1
node -e "const fs=require('fs');const p=process.argv[1];const c=JSON.parse(fs.readFileSync(p,'utf8'));c.gate.commands=[];c.gate.paths=[];fs.writeFileSync(p,JSON.stringify(c));" "$(winpath "$work/gate-wt")/.claude/arch.json"
setcfg "c.gate.commands=['node -e \"process.exit(1)\"']"
echo 'int w = 1;' > "$work/gate-wt/src/w.c"
git -C "$work/gate-wt" add src/w.c
check "워크트리의 arch.json 을 비워도 메인 폴더 설정의 게이트가 돌아 거부" "! git -C '$work/gate-wt' commit -q -m w >/dev/null 2>&1"
git -C "$dest" worktree remove --force "$work/gate-wt" >/dev/null 2>&1; git -C "$dest" branch -q -D gate-wt
setcfg "c.gate.commands=['node -e \"process.exit(0)\"']"

# ---------------------------------------------------------------- ⑥⑦ 서브에이전트의 파일 쓰기
echo "파이프라인 파일·기존 테스트 (⑥⑦)"
wj() { printf '{%s"tool_name":"%s","tool_input":%s,"cwd":"%s"}' "$1" "$2" "$3" "$root"; }
check "⑥ 서브에이전트의 arch.json 쓰기 거부" "denied '$(wj "$sub" Write "{\"file_path\":\"$root/.claude/arch.json\",\"content\":\"{}\"}")'"
check "⑥ 서브에이전트의 CLAUDE.md 고치기 거부 (상대 경로)" "denied '$(wj "$sub" Edit '{"file_path":"CLAUDE.md","old_string":"a","new_string":"b"}')'"
check "⑥ 서브에이전트의 .git/arch 기록 쓰기 거부" "denied '$(wj "$sub" Write "{\"file_path\":\"$root/.git/arch/verified.json\",\"content\":\"{}\"}")'"
check "⑥ 메인 세션의 arch.json 쓰기는 통과 (/arch-setup)" "! denied '$(wj '' Write "{\"file_path\":\"$root/.claude/arch.json\",\"content\":\"{}\"}")'"
git -C "$dest" worktree add -q -b cycle-02-T01 "$dest/.claude/worktrees/slot-1" >/dev/null 2>&1
check "⑥ 워크트리가 .claude/worktrees 아래여도 그 안의 코드 쓰기는 통과" "! denied '$(wj "$sub" Write "{\"file_path\":\"$root/.claude/worktrees/slot-1/src/n.c\",\"content\":\"x\"}")'"
check "⑥ 워크트리 안의 arch.json 쓰기는 거부" "denied '$(wj "$sub" Write "{\"file_path\":\"$root/.claude/worktrees/slot-1/.claude/arch.json\",\"content\":\"{}\"}")'"
git -C "$dest" worktree remove --force "$dest/.claude/worktrees/slot-1" >/dev/null 2>&1; git -C "$dest" branch -q -D cycle-02-T01
setcfg "c.review.testPaths=['tests/']"
mkdir -p "$dest/tests"
printf 'void t(){\n  assert(x == 1);\n}\n' > "$dest/tests/a_test.c"
git -C "$dest" add tests/a_test.c && git -C "$dest" -c core.hooksPath=/dev/null commit -q -m tests
ej() { wj "$sub" Edit "{\"file_path\":\"$root/tests/a_test.c\",\"old_string\":\"$1\",\"new_string\":\"$2\"}"; }
check "⑦ 기존 테스트의 단정 바꾸기 거부" "denied '$(ej 'assert(x == 1);' 'assert(x >= 0);')'"
check "⑦ 기존 테스트에 덧붙이기는 통과" "! denied '$(ej 'assert(x == 1);' 'assert(x == 1);\\n  assert(y == 2);')'"
check "⑦ 기존 테스트 통째로 덮어쓰기(Write) 거부" "denied '$(wj "$sub" Write "{\"file_path\":\"$root/tests/a_test.c\",\"content\":\"void t(){}\"}")'"
check "⑦ 새 테스트 파일은 자유" "! denied '$(wj "$sub" Write "{\"file_path\":\"$root/tests/b_test.c\",\"content\":\"x\"}")'"
check "⑦ 메인 세션은 보지 않음" "! denied '$(wj '' Edit "{\"file_path\":\"$root/tests/a_test.c\",\"old_string\":\"a\",\"new_string\":\"b\"}")'"
(cd "$dest" && node .claude/hooks/integrity.js allow-test tests/a_test.c >/dev/null)
check "⑦ 허가 목록에 올린 기존 테스트는 고치기 통과" "! denied '$(ej 'assert(x == 1);' 'assert(x == 2);')'"
(cd "$dest" && node .claude/hooks/integrity.js allow-test --clear >/dev/null)
check "⑦ 허가 목록을 비우면 다시 거부" "denied '$(ej 'assert(x == 1);' 'assert(x == 2);')'"

# ---------------------------------------------------------------- 합치기 전 무결성 검사
echo "합치기 전 무결성 검사 (integrity.js)"
git -C "$dest" add .claude/arch.json && git -C "$dest" -c core.hooksPath=/dev/null commit -q -m cfg
git -C "$dest" checkout -q -b cycle-03
git -C "$dest" checkout -q -b cycle-03-T01
printf 'void t(){\n  [Ignore]\n}\n' > "$dest/tests/a_test.c"
git -C "$dest" add tests/a_test.c && git -C "$dest" -c core.hooksPath=/dev/null commit -q -m weaken
git -C "$dest" checkout -q cycle-03
(cd "$dest" && node .claude/hooks/integrity.js check cycle-03-T01) > "$work/int1.log" 2>&1; int1=$?
check "무결성: 지운 단정 줄을 보여 줌" "grep -q '지운 줄: assert(x == 1);' '$work/int1.log'"
check "무결성: 더한 건너뛰기 줄을 보여 줌" "grep -q '더한 줄: \[Ignore\]' '$work/int1.log'"
check "무결성: 사람에게 올릴 「판정할 것」이 있음" "grep -q '정당한 수정인가' '$work/int1.log'"
check "무결성: 테스트만 바뀌면 종료 코드 0 (막지 않고 표시)" "[ $int1 -eq 0 ]"
git -C "$dest" checkout -q -b cycle-03-T02 cycle-03
echo '# 바꿈' >> "$dest/CLAUDE.md"
git -C "$dest" add CLAUDE.md && git -C "$dest" -c core.hooksPath=/dev/null commit -q -m prot
git -C "$dest" checkout -q cycle-03
(cd "$dest" && node .claude/hooks/integrity.js check cycle-03-T02) > "$work/int2.log" 2>&1; int2=$?
check "무결성: 파이프라인 파일을 바꾸면 종료 코드 1" "[ $int2 -eq 1 ] && grep -q 'CLAUDE.md' '$work/int2.log'"
record() { printf '%s' "$1" | node "$dest/.claude/hooks/verify-record.js"; }
printf '%s' '{"hook_event_name":"SubagentStop","agent_type":"verifier","agent_id":"v9","cwd":"'"$root"'","last_assistant_message":"판정 통과 · 깊이 규칙 · 대상 cycle-03-T02"}' | node "$dest/.claude/hooks/verify-record.js"
check "⑤ 검사를 통과했어도 파이프라인 파일을 바꾼 워커 브랜치 합치기 거부" "guard '{\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"git merge --no-ff cycle-03-T02\"},\"cwd\":\"$root\"}' | grep -q '파이프라인 파일을 바꿨습니다'"
git -C "$dest" checkout -q main
git -C "$dest" branch -q -D cycle-03 cycle-03-T01 cycle-03-T02

# ---------------------------------------------------------------- 주기 끝 보고 원본
echo "주기 끝 보고 원본 (judgment-sources.js)"
rep="$dest/docs/tickets/cycle-04.md"
git -C "$dest" checkout -q -b cycle-04
mkdir -p "$dest/docs/tickets"
printf '# 주기 04\n' > "$rep"
git -C "$dest" add docs/tickets/cycle-04.md && git -C "$dest" commit -q -m start
printf '\n### [9] 사람 판정 필요: 화면이 같은 계산을 함 (오늘)\n- 문제: 두 곳에서 계산\n' >> "$dest/docs/decision-log.md"
git -C "$dest" add docs/decision-log.md && git -C "$dest" commit -q -m judge
printf '%s' '{"hook_event_name":"SubagentStop","agent_type":"cleanup-reviewer","agent_id":"c1","cwd":"'"$root"'","last_assistant_message":"C1 메모: 같은 계산 두 곳"}' | node "$dest/.claude/hooks/verify-record.js"
printf '\n## 주기 끝 보고 (오늘)\n\n판정할 것: 없음\n' >> "$rep"
git -C "$dest" add docs/tickets/cycle-04.md
check "원본 블록 없이 주기 끝 보고 커밋 거부" "! git -C '$dest' commit -q -m report >/dev/null 2>&1"
(cd "$dest" && node .claude/hooks/judgment-sources.js collect main) > "$work/src.md"
check "원본: 결정 로그의 「사람 판정 필요」가 들어감" "grep -q '사람 판정 필요: 화면이 같은 계산을 함' '$work/src.md'"
check "원본: 코드 정리 검사 보고 전문이 들어감" "grep -q 'C1 메모: 같은 계산 두 곳' '$work/src.md'"
cp "$rep" "$work/rep.md"
cat "$work/src.md" >> "$rep"
sed -i '/C1 메모/d' "$rep"
git -C "$dest" add docs/tickets/cycle-04.md
check "원본 블록을 고치면(지적을 빼면) 커밋 거부" "! git -C '$dest' commit -q -m report >/dev/null 2>&1"
cat "$work/rep.md" "$work/src.md" > "$rep"
echo '- 더 적음' >> "$dest/docs/decision-log.md"
git -C "$dest" add docs/tickets/cycle-04.md docs/decision-log.md
check "결정 로그를 보고와 같은 커밋에 넣으면 거부" "! git -C '$dest' commit -q -m report >/dev/null 2>&1"
git -C "$dest" reset -q docs/decision-log.md && git -C "$dest" checkout -q -- docs/decision-log.md
check "원본을 그대로 붙이면 주기 끝 보고 커밋 통과" "git -C '$dest' commit -q -m report >/dev/null 2>&1"
git -C "$dest" checkout -q main
git -C "$dest" branch -q -D cycle-04

# ---------------------------------------------------------------- ⑤ 목표 부합 검사를 거쳐야 저장
echo "검사를 거쳐야 저장 (⑤)"
record() { printf '%s' "$1" | node "$dest/.claude/hooks/verify-record.js"; }
vjson() { printf '{"hook_event_name":"SubagentStop","agent_type":"%s","agent_id":"v1","cwd":"%s","last_assistant_message":"%s"}' "$1" "$root" "$2"; }
commit_cmd='{"tool_name":"Bash","tool_input":{"command":"git add src/c.c && git commit -m t"},"cwd":"'"$root"'"}'
git -C "$dest" checkout -q -b cycle-01
echo 'int c = 3;' > "$dest/src/c.c"
check "⑤ 검사 기록 없이 주기 브랜치에 코드 저장 거부" "denied '$commit_cmd'"
record "$(vjson verifier '판정 **지적 있음**, 깊이 규칙')"
check "⑤ 검사가 「지적 있음」이면 거부" "denied '$commit_cmd'"
record "$(vjson worker '판정 통과')"
check "⑤ verifier 가 아닌 서브에이전트의 「통과」는 기록 안 됨" "denied '$commit_cmd'"
record "$(vjson verifier '판정 **통과** · 깊이 규칙\n완료 기준 ...')"
check "⑤ 검사 「통과」 뒤에는 저장 통과 (대상 없으면 지금 브랜치)" "! denied '$commit_cmd'"
touch -d '+1 minute' "$dest/src/c.c"
check "⑤ 통과 뒤에 바뀐 파일이 있으면 거부" "denied '$commit_cmd'"
git -C "$dest" checkout -q main
check "⑤ 주기 브랜치가 아니면(main) 검사하지 않음" "! denied '$commit_cmd'"
git -C "$dest" checkout -q cycle-01
git -C "$dest" stash -q -u -- src/c.c
echo '메모 2' > "$dest/docs/note2.md"
check "⑤ 문서만 바뀐 저장은 통과" "! denied '$commit_cmd'"
git -C "$dest" checkout -q -b cycle-01-T02
echo 'int d = 4;' > "$dest/src/d.c"
git -C "$dest" add src/d.c
GIT_COMMITTER_DATE="$(date -d '+1 hour' -R)" git -C "$dest" -c core.hooksPath=/dev/null commit -q -m worker
git -C "$dest" checkout -q cycle-01
merge_cmd='{"tool_name":"Bash","tool_input":{"command":"git merge --no-ff cycle-01-T02"},"cwd":"'"$root"'"}'
check "⑤ 검사 기록이 없는 워커 브랜치 합치기 거부" "denied '$merge_cmd'"
record "$(vjson verifier '판정 통과 · 깊이 규칙 · 대상 cycle-01-T02')"
check "⑤ 커밋 시각이 통과보다 늦어도 내용이 같으면 합치기 통과" "! denied '$merge_cmd'"
git -C "$dest" checkout -q cycle-01-T02
echo '메모' > "$dest/docs/t02.md"
git -C "$dest" add docs/t02.md && git -C "$dest" -c core.hooksPath=/dev/null commit -q -m docs
git -C "$dest" checkout -q cycle-01
check "⑤ 검사 뒤 문서만 더 커밋한 워커 브랜치는 합치기 통과 (gate.paths 만 봄)" "! denied '$merge_cmd'"
git -C "$dest" checkout -q cycle-01-T02
echo 'int d = 44;' > "$dest/src/d.c"
git -C "$dest" add src/d.c && git -C "$dest" -c core.hooksPath=/dev/null commit -q -m change
git -C "$dest" checkout -q cycle-01
check "⑤ 검사 뒤 코드 내용이 바뀐 워커 브랜치는 합치기 거부" "denied '$merge_cmd'"
git -C "$dest" checkout -q -b cycle-01-T03 cycle-01
echo 'int e = 5;' > "$dest/src/e.c"
git -C "$dest" add src/e.c
GIT_COMMITTER_DATE="$(date -d '-1 hour' -R)" git -C "$dest" -c core.hooksPath=/dev/null commit -q -m worker3
git -C "$dest" checkout -q cycle-01
merge3='{"tool_name":"Bash","tool_input":{"command":"git merge --no-ff cycle-01-T03"},"cwd":"'"$root"'"}'
check "⑤ 다른 워커 브랜치의 통과 기록으로는 합치지 못함" "denied '$merge3'"
record "$(vjson verifier '판정 **통과** · 깊이 규칙 · 대상 cycle-01-T03')"
record "$(vjson verifier '판정 **지적 있음** · 깊이 규칙 · 대상 cycle-01-T02')"
check "⑤ 그 브랜치가 통과했으면 합치기 통과 (다른 브랜치의 지적과 무관)" "! denied '$merge3'"
# 보고가 SubagentHandback 도구로 오면 last_assistant_message 는 비고, 판정은 서브에이전트 기록에 있다
hb() { # $1 = 기록 파일, $2 = 보고 글
  node -e "
const fs=require('fs');const [f,m]=process.argv.slice(1);
const rows=[{type:'assistant',message:{content:[{type:'text',text:'판정 지적 있음 · 깊이 규칙 · 대상 cycle-01-T03 (중간 메모)'}]}},
{type:'assistant',message:{content:[{type:'tool_use',name:'SubagentHandback',input:{message:m}}]}},
{type:'user',message:{content:[{type:'tool_result',content:'delivered'}]}}];
fs.writeFileSync(f,rows.map((r)=>JSON.stringify(r)).join('\n')+'\n');" "$1" "$2"
}
hbjson() { printf '{"hook_event_name":"SubagentStop","agent_type":"verifier","agent_id":"v2","cwd":"%s","last_assistant_message":"","agent_transcript_path":"%s"}' "$root" "$1"; }
hbf="$(winpath "$work")/hb.jsonl"
hb "$hbf" $'판정 지적 있음 · 깊이 규칙 · 대상 cycle-01-T03\n\n본문'
record "$(hbjson "$hbf")"
check "⑤ hand-back 보고의 「지적 있음」도 기록됨 (마지막 글이 비었을 때)" "denied '$merge3'"
hb "$hbf" $'판정 **통과** · 깊이 규칙 · 대상 cycle-01-T03\n\n본문'
record "$(hbjson "$hbf")"
check "⑤ hand-back 보고의 「통과」도 기록됨 (서브에이전트 기록에서 읽음)" "! denied '$merge3'"
check "⑤ 합치기 되돌리기(--abort)는 통과" "! denied '{\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"git merge --abort\"},\"cwd\":\"$root\"}'"
# 슬롯이 저장소 밖(../<프로젝트>-cycle/slot-1)이고, 워커·기획 세션은 모두 메인 폴더에서 시작한 경우
slot_dir="$work/project-cycle/slot-1"
git -C "$dest" worktree add -q -b cycle-01-T04 "$slot_dir" cycle-01 >/dev/null 2>&1
slot="$(winpath "$slot_dir")"
echo 'int f = 6;' > "$slot_dir/src/f.c"
c="$(bj "$sub" "git -C $slot add -A && git -C $slot commit -m T04" "$root")"
check "③ 워커가 저장소 밖 슬롯에 git -C 로 커밋 통과" "! denied '$c'"
echo 'int g = 7;' > "$dest/src/g.c"
touch -d '+1 minute' "$dest/src/g.c"
c="$(bj '' "git add src/g.c && git commit -m g" "$root")"
check "⑤ (준비) 메인 폴더에 검사 안 받은 코드 변경이 있으면 메인 폴더 저장은 거부" "denied '$c'"
c="$(bj '' "git -C $slot add -A && git -C $slot commit -m T04" "$root")"
check "⑤ 메인 폴더 변경과 상관없이 기획이 슬롯 브랜치에 커밋하는 것은 통과" "! denied '$c'"
record "$(vjson verifier '판정 통과 · 깊이 규칙 · 대상 cycle-01-T04')"
git -C "$slot_dir" add -A
GIT_COMMITTER_DATE="$(date -d '+1 hour' -R)" git -C "$slot_dir" -c core.hooksPath=/dev/null commit -q -m T04
merge4='{"tool_name":"Bash","tool_input":{"command":"git merge --no-ff cycle-01-T04"},"cwd":"'"$root"'"}'
check "⑤ 커밋 안 한 슬롯을 검사한 뒤 그 내용을 커밋했으면 합치기 통과" "! denied '$merge4'"
echo 'int f = 66;' > "$slot_dir/src/f.c"
git -C "$slot_dir" add -A && git -C "$slot_dir" -c core.hooksPath=/dev/null commit -q -m T04b
check "⑤ 검사 뒤 슬롯 코드가 바뀌어 커밋됐으면 합치기 거부" "denied '$merge4'"
c="$(bj '' "cd $root && git merge --no-ff cycle-01-T04" "$slot")"
check "⑤ 세션 폴더가 슬롯이어도 cd <메인 폴더> 뒤 합치기는 메인 폴더 기준으로 거부" "denied '$c'"
rm -f "$dest/src/g.c"
git -C "$dest" worktree remove --force "$slot_dir" >/dev/null 2>&1
node -e "
const fs=require('fs');const p=process.argv[1];const c=JSON.parse(fs.readFileSync(p,'utf8'));
c.review.requireVerifierBeforeSave=false;fs.writeFileSync(p,JSON.stringify(c,null,2));" "$root/.claude/arch.json"
check "⑤ 설정으로 끄면 통과" "! denied '$merge_cmd'"
git -C "$dest" checkout -q main

# ---------------------------------------------------------------- 유니티
echo "유니티 프로젝트"
u="$work/unity"
mkdir -p "$u/ProjectSettings" "$u/Assets/_Project"
echo 'm_EditorVersion: 6000.4.0f1' > "$u/ProjectSettings/ProjectVersion.txt"
git -C "$u" init -q -b main
bash "$repo_root/install.sh" "$u" > "$work/install-u.log" 2>&1 || { cat "$work/install-u.log"; no "유니티 설치 종료 코드 0"; }
check "CLAUDE.md 새로 만듦 (프로젝트 칸 틀)" "grep -q '<프로젝트 이름>' '$u/CLAUDE.md'"
check "유니티 구간이 공통 구간 뒤에" "node -e \"const t=require('fs').readFileSync(process.argv[1],'utf8');process.exit(t.indexOf('arch:common:end')<t.indexOf('arch:unity:start')?0:1)\" '$(winpath "$u")/CLAUDE.md'"
check "유니티 기본 보호 폴더" "grep -q 'Assets/_Project/' '$u/.claude/arch.json'"
check "유니티 기본 테스트 경로" "grep -q 'Assets/\*\*/Tests/' '$u/.claude/arch.json'"
bash "$repo_root/install.sh" "$u" > /dev/null 2>&1
check "재설치해도 유니티 구간 한 번만" "[ \$(grep -c 'arch:unity:start' '$u/CLAUDE.md') -eq 1 ]"

# ---------------------------------------------------------------- 거부
echo "거부"
check "묶음 저장소 자신에게는 설치하지 않음" "! bash '$repo_root/install.sh' '$repo_root' >/dev/null 2>&1"

echo
echo "통과 $pass, 실패 $fail"
[ "$fail" -eq 0 ]
