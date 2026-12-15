#!/usr/bin/env bash
# 4판 대표 시험: bash tests/install.sh
set -u
# 이 시험을 Claude Code 에서 돌리면 CLAUDECODE=1 을 물려받는다. 에이전트 동작은 명령마다 env CLAUDECODE=1 로만 시험한다.
unset CLAUDECODE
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
printf 'a\0b' > tests/b.bin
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

# 충돌을 손으로 푼 합치기는 거부 (검증받은 두 브랜치가 같은 줄을 고침)
git switch -qc w3; printf 'a\nw3\n' > src/a.txt; git add -A; git commit -qm w3
git switch -qc w4 cycle-01; printf 'a\nw4\n' > src/a.txt; git add -A; git commit -qm w4
verify '판정 통과 · 대상 w3'; verify '판정 통과 · 대상 w4'
git switch -q cycle-01
ok git merge -q --no-edit w3
no git merge -q --no-edit w4
printf 'a\nw3\nw4\n' > src/a.txt; echo n > src/new.txt; git add -A
no git commit -q --no-edit
git reset -q --hard; git clean -qfd

# --no-commit 뒤에 고친 합치기는 거부
git switch -qc w5; echo d > src/d.txt; git add -A; git commit -qm w5
verify '판정 통과 · 대상 w5'
git switch -q cycle-01
ok git merge -q --no-commit --no-edit w5
echo x >> src/d.txt; git add -A
no git commit -q --no-edit
git reset -q --hard; git clean -qfd

# GIT_REFLOG_ACTION 으로 합치기 흉내를 낸 직접 커밋은 거부
echo z > src/e.txt; git add -A
no env GIT_REFLOG_ACTION="merge w5" git commit -qm 흉내
git reset -q --hard; git clean -qfd

# 서로 다른 파일을 고친 워커 둘은 재검증 없이 차례로 합친다
git switch -qc w6; echo f > src/f.txt; git add -A; git commit -qm w6
git switch -qc w7 cycle-01; echo g > src/g.txt; git add -A; git commit -qm w7
verify '판정 통과 · 대상 w6'; verify '판정 통과 · 대상 w7'
git switch -q cycle-01
ok git merge -q --no-edit w6
ok git merge -q --no-edit w7

# 이름에 「실패」가 든 브랜치도 통과 판정이면 기록된다
git switch -qc w실패수정; echo h > src/h.txt; git add -A; git commit -qm 실패수정
verify '판정 통과 · 대상 w실패수정'
git switch -q cycle-01
ok git merge -q --no-edit w실패수정

# 이진 테스트 파일은 내용만 바꾸면 승인 줄 없이 합친다
git switch -qc w8; printf 'c\0d' > tests/b.bin; git add -A; git commit -qm 이진
verify '판정 통과 · 대상 w8'
git switch -q cycle-01
ok git merge -q --no-edit w8

ok grep -qF 'Bash(git commit* -n*)' .claude/settings.json
ok grep -qF 'Bash(*--ff-only*)' .claude/settings.json

# ---- 두 검토(Claude 검증, Codex 목적 검토)의 경우 ----
# 준비 단계는 ok 로 감싼다. 준비가 실패하면 그 자리에서 실패로 세어, 뒤의 no 가 엉뚱하게 통과하지 않는다.
cfg_default='{ "codePaths": ["src/"], "testPaths": ["tests/"], "commands": ["test ! -e src/broken"] }'
# 설치한 새 저장소 하나로 옮겨 간다. $1 = 폴더 이름, $2 = arch.json (없으면 기본)
fx() {
  mkdir -p "$tmp/$1/src" "$tmp/$1/tests" "$tmp/$1/docs/cycles" && cd "$tmp/$1" &&
  git init -q -b main && git config user.name t && git config user.email t@t &&
  echo a > src/a.txt && printf 'x\ny\n' > tests/t.txt && git add -A && git commit -qm init &&
  bash "$src/install.sh" "$PWD" >/dev/null &&
  printf '%s\n' "${2:-$cfg_default}" > .claude/arch.json && git add -A && git commit -qm 설치
}
# main 에서 cycle-01 을 만들고 계획을 커밋한다. $1 = 계획 내용
plan() { git switch -qc cycle-01 main && printf '%b' "$1" > docs/cycles/cycle-01.md && git add -A && git commit -qm 계획; }
# cycle-01 에서 워커 브랜치 $1 을 만들어 코드를 커밋하고 cycle-01 로 돌아온다.
worker() { git switch -qc "$1" cycle-01 && echo "$1" >> src/a.txt && git add -A && git commit -qm "$1" && git switch -q cycle-01; }

# 빈 승인 칸(틀 그대로)은 승인이 아니다
ok fx blank
ok plan '# 주기 01\n사람 승인:\n\n## 보고\n'
ok worker w1; ok verify '판정 통과 · 대상 w1'
no git merge -q --no-edit w1; git merge --abort 2>/dev/null

# 워커가 합치기와 함께 써 넣은 승인 줄은 무효 (주기 브랜치에 커밋된 계획만 본다)
ok fx selfapprove
ok plan '# 주기 01\n사람 승인:\n'
ok git switch -qc w1
echo w1 >> src/a.txt; printf '# 주기 01\n사람 승인: 워커가 씀\n' > docs/cycles/cycle-01.md
ok git add -A; ok git commit -qm w1
ok verify '판정 통과 · 대상 w1'; ok git switch -q cycle-01
no git merge -q --no-edit w1; git merge --abort 2>/dev/null

# w_a 통과 기록으로 wa 를 합치지 못한다. w_a 자신은 합친다
ok fx underscore
ok plan '사람 승인: 오늘 네\n'
ok git switch -qc w_a cycle-01; echo reviewed > src/a.txt; ok git add -A; ok git commit -qm reviewed
ok git switch -qc wa cycle-01; echo not-reviewed > src/a.txt; ok git add -A; ok git commit -qm not-reviewed
ok git switch -q cycle-01
ok verify '**판정 통과** · 대상 `w_a`'
no git merge -q --no-edit wa; git merge --abort 2>/dev/null
ok git merge -q --no-edit w_a

# 한글 경로 직접 커밋은 거부
ok fx hangul
ok plan '사람 승인: 오늘 네\n'
echo x > src/한글.txt; ok git add -A
no git commit -qm 한글
git reset -q --hard; git clean -qfd

# 기본 설정(codePaths 와 testPaths 가 다름)에서 테스트만 지운 직접 커밋은 거부
ok fx testonly '{ "codePaths": ["src/"], "testPaths": ["tests/"], "commands": ["false"] }'
ok plan '사람 승인: 오늘 네\n'
printf 'x\n' > tests/t.txt; ok git add -A
no git commit -qm 테스트만
git reset -q --hard
# 워커 브랜치에서도 테스트만 바꾼 커밋에 commands 가 돈다
ok git switch -qc w1; printf 'x\nz\n' >> tests/t.txt; ok git add -A
no git commit -qm 테스트만
git reset -q --hard; git switch -q cycle-01

# codePaths 가 없는 설정은 문서 커밋까지 거부
ok fx nocode
printf '{ "testPaths": ["tests/"], "commands": [] }\n' > .claude/arch.json
echo d > docs/d.md; ok git add docs
no git commit -qm 문서
echo b >> src/a.txt; ok git add src
no git commit -qm 코드
git reset -q --hard; git clean -qfd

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

# 테스트 변경 승인 줄의 경로는 정확히 그 토큰이어야 한다 (tests/t.txt.bak 은 tests/t.txt 승인이 아니다)
ok fx approvetoken
ok plan '사람 승인: 오늘 네\n테스트 변경 승인: tests/t.txt.bak\n'
ok git switch -qc w1; printf 'x\n' > tests/t.txt; ok git add -A; ok git commit -qm 테스트줄삭제
ok verify '판정 통과 · 대상 w1'; ok git switch -q cycle-01
no git merge -q --no-edit w1; git merge --abort 2>/dev/null
printf '테스트 변경 승인: `tests/t.txt`, tests/u.txt\n' >> docs/cycles/cycle-01.md; ok git add -A; ok git commit -qm 테스트승인
ok git merge -q --no-edit w1

# 관계없는 역사를 합치면 merge-tree 가 실패한 이유를 보이고 거부한다. git 버전 탓으로 돌리지 않는다
ok fx unrelated
ok plan '사람 승인: 오늘 네\n'
mkdir -p "$tmp/lone/src" && git -C "$tmp/lone" init -q -b main && echo z > "$tmp/lone/src/z.txt"
ok git -C "$tmp/lone" add -A; ok git -C "$tmp/lone" -c user.name=t -c user.email=t@t commit -qm lone
ok git fetch -q "$tmp/lone" main:lone
no git merge -q --no-edit --allow-unrelated-histories lone; git merge --abort 2>/dev/null
git merge -q --no-edit --allow-unrelated-histories lone 2> "$tmp/unrelated-out"; git merge --abort 2>/dev/null
ok grep -q 'merge-tree 가 실패했습니다: ' "$tmp/unrelated-out"
no grep -q '2\.38' "$tmp/unrelated-out"

# verifier 여럿이 동시에 끝나도 검증 기록을 잃지 않는다 (12개를 동시에 기록하고 모두 합친다)
ok fx parallel
ok plan '사람 승인: 오늘 네\n'
for i in $(seq 1 12); do ok git switch -qc "p$i" cycle-01; echo "$i" > "src/p$i.txt"; ok git add -A; ok git commit -qm "p$i"; done
ok git switch -q cycle-01
for i in $(seq 1 12); do verify "판정 통과 · 대상 p$i" & done; wait
for i in $(seq 1 12); do ok git merge -q --no-edit "p$i"; done

# 거부된 합치기(테스트 줄 삭제)는 멈춘 채 남으므로, 거부 메시지가 먼저 git merge --abort 하라고 알린다
ok fx abortmsg
ok plan '사람 승인: 오늘 네\n'
ok git switch -qc w1; printf 'x\n' > tests/t.txt; ok git add -A; ok git commit -qm 테스트줄삭제
ok verify '판정 통과 · 대상 w1'; ok git switch -q cycle-01
git merge -q --no-edit w1 2> "$tmp/abort-out"
ok grep -qF 'git merge --abort' "$tmp/abort-out"
git merge --abort 2>/dev/null

# 사용자 merge driver(Unity 의 merge=unityyamlmerge 같은)가 있어도 merge-tree 가 git merge 와 같은 결과를 내어 합친다
ok fx driver
printf '#!/bin/sh\n{ cat "$1"; grep -vxFf "$1" "$2"; } > "$1.m"; mv "$1.m" "$1"\n' > "$tmp/union.sh"
git config merge.both.driver "sh '$tmp/union.sh' %A %B"
echo '*.unity merge=both' > .gitattributes; printf 'a\nb\nc\n' > src/s.unity; ok git add -A; ok git commit -qm 드라이버
ok plan '사람 승인: 오늘 네\n'
ok git switch -qc w1 cycle-01; printf 'a\nX\nc\n' > src/s.unity; ok git add -A; ok git commit -qm w1
ok git switch -qc w2 cycle-01; printf 'a\nY\nc\n' > src/s.unity; ok git add -A; ok git commit -qm w2
ok verify '판정 통과 · 대상 w1'; ok verify '판정 통과 · 대상 w2'; ok git switch -q cycle-01
ok git merge -q --no-edit w1
ok git merge -q --no-edit w2
ok grep -qx X src/s.unity; ok grep -qx Y src/s.unity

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
ok test "$(grep -c 'hooks/gate.js' .claude/settings.json)" -eq 1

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
