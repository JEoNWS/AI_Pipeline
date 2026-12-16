#!/usr/bin/env bash
# 5판 시험 전체: bash tests/install.sh
# 기능별 시험 파일을 차례로 돌리고 통과·실패 수를 합친다. 하나만 돌리려면 bash tests/gate.sh 처럼.
set -u
dir="$(cd "$(dirname "$0")" && pwd)"
pass=0; fail=0
for t in gate main install-hooks ledger cross slot docs; do
  out="$(bash "$dir/$t.sh")"
  last="${out##*$'\n'}"
  [ -n "${out%"$last"}" ] && printf '%s' "${out%"$last"}" | sed "s|^|$t.sh: |"
  if [[ "$last" =~ ^통과\ ([0-9]+)\ ·\ 실패\ ([0-9]+)$ ]]; then
    pass=$((pass+BASH_REMATCH[1])); fail=$((fail+BASH_REMATCH[2]))
  else fail=$((fail+1)); echo "실패: $t.sh 가 결과 줄을 내지 않았습니다"; fi
done
# 장치는 넷만: 승인 줄·검증 기록·합치기 검사가 게이트에 없고, settings.json 에 Claude Code 훅이 없다
if grep -rqE 'arch-verified|사람 승인|merge-tree' "$dir/../.claude/hooks" || grep -q '"hooks"' "$dir/../.claude/settings.json"; then
  fail=$((fail+1)); echo "실패: 게이트나 settings.json 에 없앤 장치가 남았습니다"
else pass=$((pass+1)); fi
echo "통과 $pass · 실패 $fail"
[ "$fail" -eq 0 ]
