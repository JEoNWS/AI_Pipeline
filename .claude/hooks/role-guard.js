// 역할 가드 — Claude Code PreToolUse 훅 (AI 개발 아키텍쳐 3판 4.3.4, 부록 F)
//
// ① 기획 에이전트(메인 세션)는 설정의 plannerProtected 폴더를 직접 고치지 않는다 → 워커에게 넘긴다.
//    파일 경로 없이 코드를 고치는 MCP 도구(blockedEditTools)도 메인 세션에는 통째로 막는다.
// ② 서브에이전트(워커·검사)는 push하지 않는다.
// ③ 서브에이전트는 워크트리 밖에서 커밋하지 않는다 (한 명씩 일할 때 커밋은 기획 에이전트가).
// ④ 누구도 git commit --no-verify 로 커밋 게이트를 건너뛰지 않는다.
//
// 메인 세션 구분: 훅 입력에 agent_id 가 있으면 서브에이전트, 없으면 메인 세션.
// 설정: .claude/arch.json (없으면 아무것도 막지 않는다).
// 예외: 사람이 세션을 <allowMainEditEnv>=1 로 띄우면 ①을 끈다.
// 한계: 셸 명령으로 파일을 쓰는 것은 ①이 막지 못한다. 실수를 막는 장치이지 보안 경계가 아니다.
'use strict';

const fs = require('fs');
const path = require('path');
const { execFileSync } = require('child_process');

const EDIT_TOOLS = new Set(['Edit', 'Write', 'MultiEdit', 'NotebookEdit']);
const GIT_PUSH = /\bgit\b[^|;&\n]*\spush\b/;
const GIT_COMMIT = /\bgit\b[^|;&\n]*\scommit\b/;
const GIT_COMMIT_NO_VERIFY = /\bgit\b[^|;&\n]*\scommit\b[^|;&\n]*\s(--no-verify|-n)\b/;

function deny(reason) {
  process.stdout.write(JSON.stringify({
    hookSpecificOutput: {
      hookEventName: 'PreToolUse',
      permissionDecision: 'deny',
      permissionDecisionReason: reason,
    },
  }));
  process.exit(0);
}

// Git Bash 형식(/d/Work/...)을 Windows 형식(D:/Work/...)으로 바꾼다.
function normalize(p) {
  if (process.platform !== 'win32' || !p) return p;
  const m = /^\/([a-zA-Z])(\/|$)(.*)$/.exec(p);
  return m ? `${m[1]}:/${m[3]}` : p;
}

function toRepoPath(filePath, root) {
  if (!filePath) return null;
  const r = normalize(root);
  const abs = path.resolve(r, normalize(filePath));
  const rel = path.relative(r, abs).split(path.sep).join('/');
  if (rel.startsWith('..') || path.isAbsolute(rel)) return null; // 저장소 밖
  return rel;
}

function readConfig(root) {
  try {
    return JSON.parse(fs.readFileSync(path.join(normalize(root), '.claude', 'arch.json'), 'utf8'));
  } catch {
    return null;
  }
}

// cwd 가 git 의 연결된 워크트리(git worktree add 로 만든 것) 안이면 true.
function isLinkedWorktree(cwd) {
  try {
    const out = execFileSync('git', ['rev-parse', '--git-dir', '--git-common-dir'], {
      cwd: normalize(cwd), encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'], timeout: 5000,
    }).trim().split(/\r?\n/);
    if (out.length < 2) return false;
    const base = normalize(cwd);
    return path.resolve(base, out[0]) !== path.resolve(base, out[1]);
  } catch {
    return false;
  }
}

let raw = '';
process.stdin.on('data', (c) => { raw += c; });
process.stdin.on('end', () => {
  let input;
  try { input = JSON.parse(raw); } catch { process.exit(0); }

  const tool = input.tool_name || '';
  const args = input.tool_input || {};
  const cmd = typeof args.command === 'string' ? args.command : '';
  const isMain = !input.agent_id;
  const root = process.env.CLAUDE_PROJECT_DIR || input.cwd || process.cwd();
  const cfg = readConfig(root);
  if (!cfg) process.exit(0);

  const allowEnv = cfg.allowMainEditEnv || 'ARCH_ALLOW_MAIN_EDIT';
  const protectedDirs = Array.isArray(cfg.plannerProtected) ? cfg.plannerProtected : [];
  const worktreeDir = cfg.worktreeDir || '.claude/worktrees/';

  // ①
  if (isMain && process.env[allowEnv] !== '1') {
    if (EDIT_TOOLS.has(tool)) {
      const rel = toRepoPath(args.file_path || args.notebook_path, root);
      if (rel && protectedDirs.some((d) => rel === d.replace(/\/$/, '') || rel.startsWith(d.endsWith('/') ? d : `${d}/`))) {
        deny(`[역할 가드 ①] 기획 에이전트(메인 세션)는 ${rel} 을(를) 직접 고치지 않습니다. `
          + '워커 에이전트(subagent_type: worker)에게 티켓 전문·읽을 문서·관련 코드 위치를 넘겨 맡기세요. '
          + `사람이 직접 고치라고 했다면 사람에게 ${allowEnv}=1 로 세션을 다시 띄워 달라고 하세요.`);
      }
    }
    if (cfg.blockedEditTools) {
      let re = null;
      try { re = new RegExp(cfg.blockedEditTools); } catch { re = null; }
      if (re && re.test(tool)) {
        deny(`[역할 가드 ①] 기획 에이전트(메인 세션)는 ${tool} 로 코드를 고치지 않습니다. 워커 에이전트에게 맡기세요.`);
      }
    }
  }

  if (tool !== 'Bash') process.exit(0);

  // ④
  if (GIT_COMMIT_NO_VERIFY.test(cmd)) {
    deny('[역할 가드 ④] git commit --no-verify 로 커밋 게이트를 건너뛰지 않습니다. '
      + '게이트가 실패하면 원인을 고치거나, 그 티켓을 미뤄 두고 보고하세요.');
  }

  if (!isMain) {
    // ②
    if (GIT_PUSH.test(cmd)) {
      deny('[역할 가드 ②] 서브에이전트는 push하지 않습니다. 바뀐 파일과 게이트 결과를 기획 에이전트에게 보고하세요.');
    }
    // ③
    if (GIT_COMMIT.test(cmd)) {
      const cwd = input.cwd || root;
      const inWorktree = isLinkedWorktree(cwd) || cmd.includes(worktreeDir);
      if (!inWorktree) {
        deny('[역할 가드 ③] 한 명씩 일할 때 워커는 커밋하지 않습니다. '
          + '바뀐 파일과 게이트 결과를 기획 에이전트에게 보고하세요. 커밋은 기획 에이전트가 합니다.');
      }
    }
  }

  process.exit(0);
});
