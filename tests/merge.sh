#!/usr/bin/env bash
# 4판 시험 — 합치기 검사(gate/merge.js): bash tests/merge.sh
. "$(dirname "$0")/lib.sh"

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

# 한글 경로 직접 커밋은 거부
ok fx hangul
ok plan '사람 승인: 오늘 네\n'
echo x > src/한글.txt; ok git add -A
no git commit -qm 한글
git reset -q --hard; git clean -qfd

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

echo "통과 $pass · 실패 $fail"
[ "$fail" -eq 0 ]
