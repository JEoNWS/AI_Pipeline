# 시험 공용 준비. 기능별 시험 파일이 source 한다. 파일마다 자기 임시 폴더를 쓴다.
set -u
# 이 시험을 Claude Code 에서 돌리면 CLAUDECODE=1 을 물려받는다. 에이전트 동작은 명령마다 env CLAUDECODE=1 로만 시험한다.
unset CLAUDECODE
src="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
# 준비(fx)가 실패해도 뒤의 git reset --hard·git clean 이 부른 곳의 저장소를 건드리지 않게 임시 폴더에서 시작한다.
cd "$tmp" || exit 1
pass=0; fail=0
ok()  { if "$@" >/dev/null 2>&1; then pass=$((pass+1)); else fail=$((fail+1)); echo "실패: $*"; fi; }
no()  { if "$@" >/dev/null 2>&1; then fail=$((fail+1)); echo "실패(통과하면 안 됨): $*"; else pass=$((pass+1)); fi; }

verify() { printf '{"last_assistant_message":"%s"}' "$1" | node .claude/hooks/gate.js record; }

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
