#!/usr/bin/env bash
# 4판 시험 — 입구·공용: 설정 검사, 보호 경로, commands(gate.js, gate/common.js): bash tests/gate.sh
. "$(dirname "$0")/lib.sh"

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

echo "통과 $pass · 실패 $fail"
[ "$fail" -eq 0 ]
