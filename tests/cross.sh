#!/usr/bin/env bash
# 5판 시험 — 다른 회사 모델(.claude/arch/cross.js): bash tests/cross.sh
# 실제 codex·gemini 는 부르지 않는다. 가짜를 PATH 맨 앞에 두고, 가짜 gemini 는 기본으로 실패한다.
. "$(dirname "$0")/lib.sh"
node="$(command -v node)"
cross() { "$node" "$src/.claude/arch/cross.js" "$tmp/p.txt" > "$tmp/out"; echo $? > "$tmp/code"; }
code() { [ "$(cat "$tmp/code")" = "$1" ]; }
line1() { [ "$(head -n 1 "$tmp/out")" = "$1" ]; }
has() { grep -qF -- "$1" "$tmp/out"; }
# 가짜 명령 $1 을 $tmp/bin 에 만든다. 내용 $2 는 bash. Windows 에서는 cmd 가 찾도록 .cmd 를 곁에 둔다.
fake() {
  mkdir -p "$tmp/bin" && printf '#!/usr/bin/env bash\n%s\n' "$2" > "$tmp/bin/$1" && chmod +x "$tmp/bin/$1" &&
  if command -v cygpath >/dev/null; then printf '@"%s" "%%~dp0%s" %%*\r\n' "$(cygpath -w "$(command -v bash)")" "$1" > "$tmp/bin/$1.cmd"; fi
}
printf '반박하라: 프롬프트-본문-123\n' > "$tmp/p.txt"
export PATH="$tmp/bin:$PATH"

# 가짜 codex 가 있으면 「모델: codex」 뒤에 그 답. 프롬프트는 stdin 으로, 읽기 전용 샌드박스로
ok fake gemini 'exit 1'
ok fake codex 'echo "args: $*"; cat'
cross
ok code 0
ok line1 '모델: codex'
ok has '프롬프트-본문-123'
ok has 'args: exec -s read-only -'

# codex 가 실패(로그인 안 됨 등)하면 gemini 로 넘어간다
ok fake codex 'echo 로그인 필요 >&2; exit 1'
ok fake gemini 'echo "args: $*"; cat'
cross
ok code 0
ok line1 '모델: gemini'
ok has '프롬프트-본문-123'
ok has 'args: -p'

# 0으로 끝나도 답이 비면 없음과 같다
ok fake codex 'exit 0'
ok fake gemini 'exit 0'
cross
ok code 3

# 둘 다 없으면 3 (PATH 에 빈 폴더만)
mkdir -p "$tmp/empty"
PATH="$tmp/empty" cross
ok code 3

# 멈추는 가짜는 시간 초과로 3, 그 아래 프로세스도 남기지 않는다
ok fake gemini 'exit 1'
ok fake codex "echo \$\$ > '$tmp/pid'; exec sleep 30"
start=$SECONDS
ARCH_CROSS_TIMEOUT=2 cross
ok code 3
ok test $((SECONDS - start)) -lt 20
sleep 1 # 죽인 프로세스가 거둬질 틈
ok test -s "$tmp/pid"
no kill -0 "$(cat "$tmp/pid")"

# 둘 다 답하면 codex 가 먼저다
ok fake codex 'echo codex-답'
ok fake gemini 'echo gemini-답'
cross
ok code 0
ok line1 '모델: codex'
ok has 'codex-답'
no has 'gemini-답'

# 0이 아니면 stdout 에 쓴 것이 있어도 실패: gemini 로 넘어가고, gemini 도 없으면 3
ok fake codex 'echo 부분답; exit 1'
cross
ok code 0
ok line1 '모델: gemini'
no has '부분답'
ok fake gemini 'exit 1'
cross
ok code 3

echo "통과 $pass · 실패 $fail"
[ "$fail" -eq 0 ]
