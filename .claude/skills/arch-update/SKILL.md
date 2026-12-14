---
name: arch-update
description: AI 개발 아키텍쳐 묶음의 최신판을 현재 프로젝트에 다시 설치한다. 스킬·에이전트 정의·훅·CLAUDE.md 공통 구간만 바뀌고, 프로젝트 칸과 .claude/arch.json 값과 프로젝트 문서(핵심 재미, 결정 로그, 테스트 목록, 티켓)는 그대로 둔다. 사람이 /arch-update 를 부를 때만 실행한다.
disable-model-invocation: true
---

# arch-update — 묶음 최신화

설치와 업데이트는 같은 동작이다. 설치 스크립트가 묶음 파일을 다시 쓰고, 프로젝트 것은 건드리지 않는다.

1. 받을 곳을 정한다: `.claude/arch.json`의 `source` (git 주소 또는 로컬 경로). 비어 있으면 사람에게 묻고, 답을 `source`에 적는다.
2. Bash로 실행한다.

   ```bash
   src="<source>"
   if [ -d "$src" ]; then
     bash "$src/install.sh" "$PWD"
   else
     tmp_dir="$(mktemp -d "${TMPDIR:-/tmp}/ai-arch.XXXXXX")"
     git clone --depth 1 "$src" "$tmp_dir/repo" && bash "$tmp_dir/repo/install.sh" "$PWD"
     rm -rf "$tmp_dir"
   fi
   ```

3. 설치 스크립트가 출력한 목록을 사람에게 그대로 보여 준다.
4. `git diff --stat`으로 바뀐 파일을 보여 준다. 프로젝트 칸이나 프로젝트 문서가 바뀌었으면 설치기 문제이니 멈추고 알린다.
5. 새 판에서 `.claude/arch.json`에 새 키가 생겼으면(설치기가 기본값으로 더한다) 무엇인지 알리고, 값을 정해야 하면 `/arch-setup`을 권한다. 3.4.0부터: `protectedPaths`(기본값 그대로 써도 된다), `review.testPaths`(비어 있으면 기존 테스트 보호가 꺼져 있으니 `/arch-setup`으로 채운다).
6. 프로젝트 문서 틀은 있으면 덮어쓰지 않는다. 결정 로그에 「교훈」 표, 「사람 판정 필요」·「검사 지적 무시」 양식이 없으면 묶음의 `templates/docs/decision-log.md`에서 그 구간을 옮겨 적는다 (기록은 건드리지 않는다). 3.4.0에서 생긴 `docs/data-map.md`는 없으면 설치기가 빈 틀로 만든다. 지도는 거슬러 채우지 않는다. 다음 티켓이 값을 건드릴 때부터 채운다.
7. 바뀐 스킬·훅은 **새 Claude Code 세션부터** 확실히 적용된다고 알린다.
8. 커밋은 사람이 괜찮다고 할 때 한다 (`빌드: AI 개발 아키텍쳐 업데이트 <설치기가 남긴 버전>`).

주의:
- 묶음 저장소 자신 안에서 실행하면 설치 스크립트가 거부한다 (정상).
- 묶음에서 지운 스킬은 자동으로 지워지지 않는다. 지울 것이 있으면 사람에게 알린다.
- 훅·에이전트 정의·묶음 스킬·`.claude/settings.json`은 `permissions.deny`로 편집 도구가 막혀 있다. 업데이트는 설치 스크립트가 쓰므로 막히지 않는다. 이 파일들을 손으로 고쳐 달라는 요청은 사람이 편집기에서 하도록 안내한다.
