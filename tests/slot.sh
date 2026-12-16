#!/usr/bin/env bash
# 5판 시험 — 워크트리 슬롯(.claude/arch/slot.js): bash tests/slot.sh
. "$(dirname "$0")/lib.sh"

slot() { node "$src/.claude/arch/slot.js" "$@"; }
same() { [ "$1" = "$2" ]; }
on() { [ "$(git -C "$1" branch --show-current)" = "$2" ]; }

# 한글·공백 경로의 저장소. Library/ 는 무시된다 (Unity 캐시).
r="$tmp/한 글 저장소"; mkdir -p "$r" && cd "$r" || exit 1
ok git init -q -b main
git config user.name t; git config user.email t@t
printf 'Library/\n' > .gitignore; echo a > a.txt
ok git add -A; ok git commit -qm init

# 처음: 슬롯을 만들고 경로 한 줄을 낸다
p="$(slot 1 w1 main)"
# 경로가 비면 아래 줄들이 / 에 쓰게 되므로 여기서 멈춘다.
[ -n "$p" ] && test -d "$p" || { echo "실패: 슬롯 경로를 받지 못함"; echo "통과 $pass · 실패 $((fail+1))"; exit 1; }
ok test -d "$p"
ok same "$(basename "$p")" slot-1
ok on "$p" w1
ok grep -qx '/.claude/worktrees/' .git/info/exclude
ok test -z "$(git status --porcelain)"

# 다시 쓰기: 무시된 Library/x 는 남고, 새 브랜치로 바뀌고, 이전 브랜치는 남는다
mkdir -p "$p/Library"; echo cache > "$p/Library/x"
echo w1 >> "$p/a.txt"; git -C "$p" commit -qam w1
ok same "$(slot 1 w2 main)" "$p"
ok test -f "$p/Library/x"
ok on "$p" w2
ok same "$(cat "$p/a.txt")" a
ok git rev-parse -q --verify refs/heads/w1
ok same "$(grep -c worktrees .git/info/exclude)" 1

# 더러운 슬롯은 거부: 추적 파일 수정, 추적 안 되는 새 파일 모두. 브랜치는 그대로
echo dirty >> "$p/a.txt"
no slot 1 w3 main
ok on "$p" w2
git -C "$p" checkout -q -- a.txt
touch "$p/new.txt"
no slot 1 w3 main
ok on "$p" w2
no git rev-parse -q --verify refs/heads/w3
rm "$p/new.txt"

# 워크트리 안에서 불러도 메인 작업 폴더 기준의 같은 자리
q="$(cd "$p" && slot 2 w4 main)"
ok same "$q" "$(dirname "$p")/slot-2"
ok on "$q" w4

# 슬롯 자리에 워크트리가 아닌 폴더가 있으면 거부 (메인 폴더 브랜치를 바꾸지 않게)
mkdir -p "$(dirname "$p")/slot-3"
no slot 3 w5 main
ok on "$r" main

# 잘못된 인자
no slot x w6 main
no slot 4 w6
no slot 4 -w6 main

echo "통과 $pass · 실패 $fail"
[ "$fail" -eq 0 ]
