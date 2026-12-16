#!/usr/bin/env bash
# 5판 시험 — 에이전트·스킬·틀(글): bash tests/docs.sh
. "$(dirname "$0")/lib.sh"
c="$src/.claude"

# 있어야 할 글. 에이전트·스킬은 머리말에 name·description 이 있어야 등록된다
for f in agents/planner.md agents/worker.md agents/verifier.md skills/correct/SKILL.md skills/verify-setup/SKILL.md; do
  ok test -f "$c/$f"
  awk 'NR==1{if($0!="---")exit;next} /^---$/{exit} {print}' "$c/$f" > fm 2>/dev/null
  ok grep -qE '^name: [^ ]' fm
  ok grep -qE '^description: [^ ]' fm
done
for f in .claude/skills/verify-setup/references/unity.md templates/cycle.md templates/IMPOSSIBLE.md THIRD-PARTY-NOTICES.md; do
  ok test -s "$src/$f"
done

# 글에 적힌 .claude/arch/*.js 가 모두 있다. 셋 다 쓰인다
docs=("$c"/agents/*.md "$c"/skills/*/SKILL.md "$src"/templates/*.md)
grep -ohE '\.claude/arch/[A-Za-z0-9_-]+\.js' "${docs[@]}" | sort -u > used
for j in ledger cross slot; do ok grep -qx ".claude/arch/$j.js" used; done
while read -r p; do ok test -f "$src/$p"; done < used

# correct 는 모델이 스스로 부를 수 있다
no grep -q 'disable-model-invocation' "$c/skills/correct/SKILL.md"

# 없앤 장치(승인 줄·검증 기록·합치기 검사)를 말하는 글이 .claude 에 없다. 메인 폴더의 워크트리 사본은 뺀다
no grep -rqE --exclude-dir=worktrees 'arch-verified|사람 승인|merge-tree' "$c"

# 기획은 주기 시작에 IMPOSSIBLE.md 를 읽고, 모델이 바뀌면 접은 일을 다시 올리고, 기각한 것은 조건과 함께 적는다
ok grep -q '모델이 바뀌' "$c/agents/planner.md"
ok grep -q '시험해 보고 기각함' "$c/agents/planner.md"

echo "통과 $pass · 실패 $fail"
[ "$fail" -eq 0 ]
