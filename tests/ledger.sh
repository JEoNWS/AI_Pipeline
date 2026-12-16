#!/usr/bin/env bash
# 5판 시험 — 장부와 지표(.claude/arch/ledger.js): bash tests/ledger.sh
. "$(dirname "$0")/lib.sh"
L="$src/.claude/arch/ledger.js"
at() { local d="$1"; shift; env GIT_AUTHOR_DATE="$d" GIT_COMMITTER_DATE="$d" "$@"; }

# 워크트리에서 적어도 장부는 메인 저장소 하나(<git common dir>/arch/ledger.tsv)에 모인다
ok git init -q -b main r; cd r && git config user.name t && git config user.email t@t
ok git commit -q --allow-empty -m init
ok git worktree add -q ../w -b w; cd ../w
book="$tmp/r/.git/arch/ledger.tsv"

# 0 으로 끝나면 done, 한글 일 이름도 그대로
ok node "$L" done cycle-01/장부 -- bash -c 'exit 0'
ok grep -qP '^\d{4}-\d\d-\d\dT[^\t]+\tcycle-01/장부\tdone\t1$' "$book"
ok test ! -e "$tmp/w/.git/arch"

# 실패하는 명령: 명령의 종료 코드로 끝나고, done 줄은 없고, 세 번째 fail 에 fold 와 「접음」
for i in 1 2 3; do node "$L" done cycle-01/bad -- bash -c 'exit 3' > "out$i"; echo $? > "code$i"; done
ok grep -qx 3 code1; ok grep -qx 3 code3
no grep -q 'cycle-01/bad	done' "$book"
ok grep -q 'cycle-01/bad	fail	2$' "$book"
no grep -q '접음' out2
ok grep -q '접음' out3
ok grep -q 'cycle-01/bad	fold	3$' "$book"
no grep -q 'cycle-01/bad	fold	2$' "$book"
# 접은 뒤에도 계속 시도하면 그 fold 는 늦은 것(시도 4)으로 남는다
no node "$L" done cycle-01/bad -- bash -c 'exit 1'
ok grep -q 'cycle-01/bad	fold	4$' "$book"

# 합침·되돌림, 잘못된 일 이름은 거부하고 적지 않는다
ok node "$L" merged cycle-01/장부
ok node "$L" reverted cycle-01/장부
ok grep -q 'cycle-01/장부	reverted	1$' "$book"
no node "$L" merged 장부
no node "$L" done 장부 -- true
no grep -qP '\t장부\t' "$book"

# metrics: 고정 장부와 고정 시각의 주기 문서로 세 숫자를 맞춘다
cd "$tmp"; ok git init -q -b main m; cd m && git config user.name t && git config user.email t@t
mkdir -p docs/cycles
printf '# 주기 02\n## 보고\n| 기능 | 결과 |\n| --- | --- |\n' > docs/cycles/cycle-02.md
ok git add -A; ok at 2026-12-01T09:00:00+09:00 git commit -qm 계획
ok git switch -qc cycle-02
printf '| 1. 장부 | 통과 |\n' >> docs/cycles/cycle-02.md; ok git add -A
ok at 2026-12-01T10:00:00+09:00 git commit -qm 보고
echo x > x.txt; ok git add -A; ok at 2026-12-01T10:30:00+09:00 git commit -qm 덧붙임
# 보고 표를 다시 고친 뒤 커밋: 근거는 「처음」 채운 커밋(10:00)이지 마지막(10:45)이 아니다
printf '| 2. 지표 | 통과 |\n' >> docs/cycles/cycle-02.md; ok git add -A
ok at 2026-12-01T10:45:00+09:00 git commit -qm 보고고침
ok git switch -q main; ok at 2026-12-01T11:30:00+09:00 git merge -q --no-ff -m 합침 cycle-02
# 결정 커밋의 작성자 시각(11:00)과 커미터 시각(11:30)을 다르게: 커미터 시각으로 잰다
ok env GIT_COMMITTER_DATE=2026-12-01T11:30:00+09:00 git commit -q --amend --no-edit --date=2026-12-01T11:00:00+09:00
ok test "$(git show -s --format=%aI HEAD)" != "$(git show -s --format=%cI HEAD)"
# 합친 뒤의 더 늦은 main 커밋: 결정은 「처음」 담은 main 커밋(11:30)이지 마지막(12:30)이 아니다
echo y > y.txt; ok git add -A; ok at 2026-12-01T12:30:00+09:00 git commit -qm 뒤
ok git switch -qc cycle-03
printf '## 보고\n| a | b |\n| --- | --- |\n| 1 | 2 |\n' > docs/cycles/cycle-03.md; ok git add -A
ok at 2026-12-02T10:00:00+09:00 git commit -qm 보고3
mkdir -p .git/arch
printf '%s\n' \
  $'2026-12-01T01:00:00.000Z\tcycle-02/a\tmerged\t1' $'2026-12-01T01:00:00.000Z\tcycle-02/b\tmerged\t1' \
  $'2026-12-01T01:00:00.000Z\tcycle-02/c\tmerged\t2' $'2026-12-01T01:00:00.000Z\tcycle-02/d\tmerged\t1' \
  $'2026-12-01T01:00:00.000Z\tcycle-02/b\treverted\t1' \
  $'2026-12-01T01:00:00.000Z\tcycle-02/x\tfold\t3' $'2026-12-01T01:00:00.000Z\tcycle-02/y\tfold\t3' \
  $'2026-12-01T01:00:00.000Z\tcycle-02/z\tfold\t4' \
  $'2026-12-02T01:00:00.000Z\tcycle-03/q\tmerged\t1' $'2026-12-02T01:00:00.000Z\tcycle-03/q\treverted\t1' \
  $'2026-12-02T01:00:00.000Z\tcycle-03/w\tfold\t5' > .git/arch/ledger.tsv
ok node "$L" metrics cycle-02; node "$L" metrics cycle-02 > m2
ok grep -qx '되돌린 비율: 1/4 (25%)' m2
ok grep -qx '제때 접은 비율: 2/3 (67%)' m2
ok grep -q '^근거→결정 시간 cycle-02: 90분 ' m2
no grep -q 'cycle-03' m2
# main 에 아직 없는 보고, 주기를 안 주면 장부의 주기 모두
node "$L" metrics > all
ok grep -qx '되돌린 비율: 2/5 (40%)' all
ok grep -q '^근거→결정 시간 cycle-02: 90분 ' all
ok grep -q '^근거→결정 시간 cycle-03: 아직 main 에 없음' all

# start: 주기 시작 때 main 값을 적는다. metrics 첫 줄은 main 이 그대로인지 보인다
node "$L" metrics cycle-02 | head -1 > f0
ok grep -qx 'main: 시작 값 없음' f0
s="$(git rev-parse main)"
ok node "$L" start cycle-04
ok grep -qP "^\d{4}-[^\t]+\tcycle-04\tstart\t$s\$" .git/arch/ledger.tsv
no node "$L" start cycle-04/x
no node "$L" start
node "$L" metrics cycle-04 > f1
ok test "$(head -1 f1)" = "main: 그대로 (${s:0:7})"
no grep -q '⚠' f1
# start 줄은 다른 지표를 흐리지 않는다
ok grep -qx '되돌린 비율: 0/0' f1
node "$L" metrics > all2
ok grep -qx '되돌린 비율: 2/5 (40%)' all2
ok grep -qx '제때 접은 비율: 2/4 (50%)' all2
# 사람이 주기 중에 main 을 옮기면 첫 줄이 두 값과 함께 경고한다
ok git switch -q main; echo z > z.txt; ok git add -A; ok git commit -qm 사람; t="$(git rev-parse main)"
node "$L" metrics cycle-04 > f2
ok test "$(head -1 f2)" = "⚠ 주기 동안 main 이 바뀜: ${s:0:7} → ${t:0:7}"
# main 이 없으면 master, 둘 다 없으면 적지 않는다
cd "$tmp"; ok git init -q -b master ms; cd ms && git config user.name t && git config user.email t@t
ok git commit -q --allow-empty -m init; u="$(git rev-parse master)"
ok node "$L" start cycle-05
ok grep -qP "\tcycle-05\tstart\t$u\$" .git/arch/ledger.tsv
node "$L" metrics cycle-05 > f3
ok test "$(head -1 f3)" = "main: 그대로 (${u:0:7})"
cd "$tmp"; ok git init -q -b dev nd; cd nd && git config user.name t && git config user.email t@t
ok git commit -q --allow-empty -m init
no node "$L" start cycle-06
ok test ! -e .git/arch/ledger.tsv

echo "통과 $pass · 실패 $fail"
[ "$fail" -eq 0 ]
