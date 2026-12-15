#!/usr/bin/env bash
# 4판 시험 전체: bash tests/install.sh
# 기능별 시험 파일을 차례로 돌리고 통과·실패 수를 합친다. 하나만 돌리려면 bash tests/merge.sh 처럼.
set -u
dir="$(cd "$(dirname "$0")" && pwd)"
pass=0; fail=0
for t in gate record merge conflict worker main flow install-hooks; do
  out="$(bash "$dir/$t.sh")"
  last="${out##*$'\n'}"
  [ -n "${out%"$last"}" ] && printf '%s' "${out%"$last"}" | sed "s|^|$t.sh: |"
  if [[ "$last" =~ ^통과\ ([0-9]+)\ ·\ 실패\ ([0-9]+)$ ]]; then
    pass=$((pass+BASH_REMATCH[1])); fail=$((fail+BASH_REMATCH[2]))
  else fail=$((fail+1)); echo "실패: $t.sh 가 결과 줄을 내지 않았습니다"; fi
done
echo "통과 $pass · 실패 $fail"
[ "$fail" -eq 0 ]
