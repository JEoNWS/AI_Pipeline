#!/usr/bin/env bash
set -euo pipefail

# AI 개발 아키텍쳐 설치기
# 묶음 파일(스킬, 에이전트 정의, 훅, CLAUDE.md 공통 구간)은 설치할 때마다 다시 쓴다.
# 프로젝트 것(CLAUDE.md 프로젝트 칸, .claude/arch.json 값, docs/ 문서)은 덮어쓰지 않는다.
#
#   bash install.sh                   # 현재 디렉토리에 설치
#   bash install.sh ~/my-project      # 지정한 프로젝트에 설치
#   bash install.sh . --unity         # 유니티 덧붙임을 강제로 넣기 (기본은 ProjectSettings/ProjectVersion.txt 로 알아봄)
#   bash install.sh . --no-unity      # 유니티 덧붙임 빼기

SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DEST_ARG="$PWD"
UNITY="auto"
for a in "$@"; do
  case "$a" in
    --unity) UNITY="yes" ;;
    --no-unity) UNITY="no" ;;
    -*) echo "오류: 모르는 옵션 $a" >&2; exit 1 ;;
    *) DEST_ARG="$a" ;;
  esac
done
DEST="$(cd "$DEST_ARG" && pwd)"
VERSION="$(tr -d ' \r\n' < "$SRC/VERSION")"
HELP="$SRC/lib/install-helpers.js"

if [ ! -d "$SRC/.claude/skills" ] || [ ! -f "$HELP" ]; then
  echo "오류: $SRC 가 AI 개발 아키텍쳐 묶음이 아닙니다 (.claude/skills, lib/ 없음)." >&2
  exit 1
fi
if [ "$SRC" = "$DEST" ]; then
  echo "오류: 묶음 저장소 자신에게는 설치할 수 없습니다. 설치할 프로젝트 루트에서 실행하세요." >&2
  exit 1
fi
if ! command -v node >/dev/null 2>&1; then
  echo "오류: node 가 필요합니다 (훅과 설치 도우미가 node 로 돕니다)." >&2
  exit 1
fi
if [ "$UNITY" = "auto" ]; then
  if [ -f "$DEST/ProjectSettings/ProjectVersion.txt" ]; then UNITY="yes"; else UNITY="no"; fi
fi

echo "AI 개발 아키텍쳐 $VERSION 설치: $DEST (유니티 덧붙임: $UNITY)"

# 1. 스킬 — 묶음 것은 통째로 바꾼다. 프로젝트 고유 스킬은 건드리지 않는다.
mkdir -p "$DEST/.claude/skills"
for skill in "$SRC"/.claude/skills/*/; do
  name="$(basename "$skill")"
  rm -rf "$DEST/.claude/skills/$name"
  cp -R "$skill" "$DEST/.claude/skills/$name"
  echo "  + 스킬    $name"
done

# 2. 에이전트 정의 — 같은 이름이 있으면 공통판으로 바꾼다 (원래 것은 git 기록에 남음).
mkdir -p "$DEST/.claude/agents"
for agent in "$SRC"/.claude/agents/*.md; do
  name="$(basename "$agent")"
  note=""
  if [ -f "$DEST/.claude/agents/$name" ] && ! cmp -s "$agent" "$DEST/.claude/agents/$name"; then
    note=" (바뀜 — 원래 내용에 프로젝트 지시가 있었으면 /arch-setup 이 옮길지 묻습니다)"
  fi
  cp "$agent" "$DEST/.claude/agents/$name"
  echo "  + 에이전트 ${name%.md}$note"
done

# 3. 훅 스크립트
mkdir -p "$DEST/.claude/hooks"
for hook in "$SRC"/.claude/hooks/*.js; do
  cp "$hook" "$DEST/.claude/hooks/"
  echo "  + 훅      .claude/hooks/$(basename "$hook")"
done

# 4. 훅 설정 — hooks 키를 병합하고, 파이프라인 파일 편집 금지(permissions.deny)를 더한다.
if node "$HELP" merge-hooks "$SRC/.claude/settings.json" "$DEST/.claude/settings.json" \
  && node "$HELP" merge-deny "$SRC/templates/permissions.json" "$DEST/.claude/settings.json"; then
  echo "  + 설정    .claude/settings.json (hooks 병합, 파이프라인 파일 편집 금지 더함)"
else
  echo "  ! 설정    .claude/settings.json 병합 실패 — 훅과 permissions.deny 는 수동으로 붙이세요" >&2
fi

# 5. 프로젝트 설정 — 없으면 만들고, 있으면 없는 키만 더한다.
overlays=()
[ "$UNITY" = "yes" ] && overlays+=("$SRC/templates/unity/arch.json")
cfg_state="$(node "$HELP" merge-config "$DEST/.claude/arch.json" "$VERSION" "$SRC/templates/arch.json" "${overlays[@]+"${overlays[@]}"}")"
if [ "$cfg_state" = "created" ]; then
  echo "  + 설정    .claude/arch.json (새로 만듦 — /arch-setup 으로 채우세요)"
else
  echo "  = 설정    .claude/arch.json (프로젝트 값 그대로, 없는 키만 더함)"
fi

# 6. CLAUDE.md — 프로젝트 칸은 없을 때만 만들고, 공통·유니티 구간만 다시 쓴다.
if [ ! -f "$DEST/CLAUDE.md" ]; then
  cp "$SRC/templates/CLAUDE.project.md" "$DEST/CLAUDE.md"
  echo "  + 규칙    CLAUDE.md (프로젝트 칸 틀을 새로 만듦)"
fi
state="$(node "$HELP" block "$DEST/CLAUDE.md" "$SRC/templates/CLAUDE.common.md" "<!-- arch:common:start" "<!-- arch:common:end -->")"
case "$state" in
  replaced) echo "  + 규칙    CLAUDE.md 공통 구간 (다시 씀)" ;;
  *) echo "  + 규칙    CLAUDE.md 공통 구간 (끝에 덧붙임 — 원래 규칙과 겹치는 곳은 /arch-setup 이 정리합니다)" ;;
esac
if [ "$UNITY" = "yes" ]; then
  state="$(node "$HELP" block "$DEST/CLAUDE.md" "$SRC/templates/unity/CLAUDE.unity.md" "<!-- arch:unity:start" "<!-- arch:unity:end -->" "<!-- arch:common:end -->")"
  echo "  + 규칙    CLAUDE.md 유니티 구간 ($state)"
fi

# 7. 프로젝트 문서 틀 — 없을 때만 만든다. 있는 문서는 절대 덮어쓰지 않는다.
(cd "$SRC/templates/docs" && find . -type f) | while read -r rel; do
  rel="${rel#./}"
  if [ -e "$DEST/docs/$rel" ]; then
    echo "  = 문서    docs/$rel (있음, 그대로)"
  else
    mkdir -p "$(dirname "$DEST/docs/$rel")"
    cp "$SRC/templates/docs/$rel" "$DEST/docs/$rel"
    echo "  + 문서    docs/$rel (틀)"
  fi
done

# 8. 커밋 훅 — git 저장소일 때만.
if git -C "$DEST" rev-parse --git-dir >/dev/null 2>&1; then
  abs() { case "$1" in /*|[A-Za-z]:*) printf '%s' "$1" ;; *) printf '%s/%s' "$DEST" "$1" ;; esac; }
  hp="$(git -C "$DEST" config core.hooksPath || true)"
  if [ -z "$hp" ]; then
    hp=".githooks"
    mkdir -p "$DEST/$hp"
    old="$(abs "$(git -C "$DEST" rev-parse --git-path hooks)")"
    # 원래 쓰던 훅(Git LFS 등)이 계속 돌도록 같은 폴더로 옮긴다.
    if [ -d "$old" ]; then
      for h in "$old"/*; do
        [ -f "$h" ] || continue
        case "$h" in *.sample) continue ;; esac
        [ -e "$DEST/$hp/$(basename "$h")" ] || cp "$h" "$DEST/$hp/"
      done
    fi
    git -C "$DEST" config core.hooksPath "$hp"
    echo "  + 훅      git core.hooksPath = $hp (원래 훅은 같은 폴더로 복사)"
    if ! grep -qs "^$hp/\* text eol=lf" "$DEST/.gitattributes"; then
      printf '%s/* text eol=lf\n' "$hp" >> "$DEST/.gitattributes"
    fi
  fi
  hookdir="$(abs "$hp")"
  mkdir -p "$hookdir"
  # 상대 경로는 커밋하는 작업 트리 기준이라, 워크트리에서는 워커가 고칠 수 있는 그 워크트리의 훅이 돈다.
  # 메인 작업 폴더의 훅 폴더를 절대 경로로 가리키게 한다. (저장소 폴더를 옮기면 다시 설치한다)
  case "$hp" in
    /*|[A-Za-z]:*) ;;
    *)
      git -C "$DEST" config core.hooksPath "$hookdir"
      echo "  + 훅      git core.hooksPath = $hookdir (절대 경로: 워크트리에서도 메인 폴더의 훅이 돕니다)"
      ;;
  esac
  if [ -f "$hookdir/pre-commit" ] && ! grep -q "arch-commit-gate" "$hookdir/pre-commit"; then
    if [ -e "$hookdir/pre-commit.project" ]; then
      echo "  ! 훅      $hp/pre-commit 과 pre-commit.project 가 둘 다 있어 커밋 훅을 넣지 않았습니다. 수동으로 합치세요." >&2
    else
      mv "$hookdir/pre-commit" "$hookdir/pre-commit.project"
      echo "  + 훅      원래 pre-commit → $hp/pre-commit.project (먼저 돕니다)"
    fi
  fi
  if [ ! -f "$hookdir/pre-commit" ] || grep -q "arch-commit-gate" "$hookdir/pre-commit"; then
    cp "$SRC/githooks/pre-commit" "$hookdir/pre-commit"
    chmod +x "$hookdir/pre-commit"
    echo "  + 훅      $hp/pre-commit (커밋 게이트)"
  fi
else
  echo "  ! 훅      git 저장소가 아니라 커밋 훅을 넣지 않았습니다. git init 뒤에 다시 설치하세요." >&2
fi

echo "완료. 새 Claude Code 세션에서 /arch-setup 을 한 번 부르세요 (설정 채우기, 겹치는 규칙 정리, 훅 확인)."
