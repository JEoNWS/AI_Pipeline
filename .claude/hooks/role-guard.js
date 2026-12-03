// 역할 가드 — Claude Code PreToolUse 훅 (AI 개발 아키텍쳐 3판 4.3.4, 부록 F)
//
// ① 기획 에이전트(메인 세션)는 설정의 plannerProtected 폴더를 직접 고치지 않는다 → 워커에게 넘긴다.
//    파일 경로 없이 코드를 고치는 MCP 도구(blockedEditTools)도 메인 세션에는 통째로 막는다.
// ② 서브에이전트(워커·검사)는 push하지 않는다.
// ③ 서브에이전트는 워크트리 밖에서 커밋하지 않는다 (한 명씩 일할 때 커밋은 기획 에이전트가).
// ④ 누구도 git commit --no-verify 로 커밋 게이트를 건너뛰지 않는다.
// ⑤ 기획 에이전트는 주기 브랜치에 코드·데이터(gate.paths)를 저장하기 전에 목표 부합 검사(verifier) 통과를 거친다.
//    통과 기록(verify-record.js 가 브랜치마다 남김)이 없거나, 그 뒤에 바뀐 파일이 있거나,
//    합치려는 워커 브랜치가 그 뒤에 커밋됐으면 막는다.
//    끄기: .claude/arch.json review.requireVerifierBeforeSave = false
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

function gitOut(args, cwd) {
  try {
    return execFileSync('git', args, {
      cwd: normalize(cwd), encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'], timeout: 5000,
    });
  } catch {
    return null;
  }
}

const underAny = (f, dirs) => dirs.some((d) => f === d.replace(/\/$/, '') || f.startsWith(d.endsWith('/') ? d : `${d}/`));
const escapeRe = (s) => s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');

function lastPass(cwd, target) {
  const common = gitOut(['rev-parse', '--git-common-dir'], cwd);
  if (!common) return 0;
  try {
    const rec = JSON.parse(fs.readFileSync(path.join(path.resolve(normalize(cwd), common.trim()), 'arch', 'verified.json'), 'utf8'));
    return Number(rec.targets && rec.targets[target] && rec.targets[target].pass) || 0;
  } catch {
    return 0;
  }
}

// ⑤ 주기 브랜치에 저장하려는데 목표 부합 검사 통과 뒤에 바뀐 것이 있으면 이유를, 없으면 null.
function unverifiedReason(cmd, cwd, cfg) {
  if (!cfg.review || cfg.review.requireVerifierBeforeSave === false) return null;
  const prefix = escapeRe(cfg.cycleBranchPrefix || 'cycle-');
  const branch = (gitOut(['branch', '--show-current'], cwd) || '').trim();
  if (!new RegExp(`^${prefix}\\d+$`).test(branch)) return null;
  const paths = (cfg.gate && Array.isArray(cfg.gate.paths)) ? cfg.gate.paths : [];
  const merge = new RegExp(`\\bgit\\b[^|;&\\n]*\\smerge\\b[^|;&\\n]*\\s(${prefix}\\d+-[^\\s;&|]+)`).exec(cmd);
  if (merge && !/\s--(abort|quit|continue)\b/.test(cmd)) {
    const pass = lastPass(cwd, merge[1]);
    const t = Number((gitOut(['log', '-1', '--format=%ct', merge[1]], cwd) || '').trim()) * 1000;
    if (!pass) return `워커 브랜치 ${merge[1]} 의 목표 부합 검사 통과 기록이 없습니다`;
    if (t && t > pass) return `워커 브랜치 ${merge[1]} 의 마지막 커밋이 그 브랜치의 마지막 목표 부합 검사 통과보다 나중입니다`;
    return null;
  }

  if (!GIT_COMMIT.test(cmd) || paths.length === 0) return null;
  const pass = lastPass(cwd, branch);
  // 같은 명령 안에서 git add 를 할 수 있으므로 스테이지한 것 + 아직 안 한 변경을 모두 본다.
  const entries = (gitOut(['status', '--porcelain', '--untracked-files=all', '-z'], cwd) || '').split('\0');
  const files = [];
  for (let i = 0; i < entries.length; i++) {
    const e = entries[i];
    if (e.length < 4) continue;
    files.push(e.slice(3));
    if (e[0] === 'R' || e[0] === 'C') i++; // -z 에서 이름 바꾸기는 원래 이름이 다음 칸에 온다
  }
  const changed = files.filter((f) => underAny(f, paths));
  const root = (gitOut(['rev-parse', '--show-toplevel'], cwd) || cwd).trim();
  for (const f of changed) {
    let m = 0;
    try { m = fs.statSync(path.join(normalize(root), f)).mtimeMs; } catch { continue; } // 지운 파일
    if (m > pass) return `${f} 가 마지막 목표 부합 검사 통과${pass ? '' : '(기록 없음)'}보다 나중에 바뀌었습니다`;
  }
  return null;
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

  // ⑤
  if (isMain) {
    const why = unverifiedReason(cmd, input.cwd || root, cfg);
    if (why) {
      deny(`[역할 가드 ⑤] ${why}. 주기 브랜치에 코드·데이터를 저장하기 전에 목표 부합 검사(subagent_type: verifier)를 `
        + '다시 부르고(보고 첫 줄에 「대상 <검사한 브랜치>」를 적게 한다), 첫 줄이 「통과」인지 확인한 뒤 저장하세요. 사람이 찾은 손맛 값만 바꾼 것이면 화면·연출 깊이로 부르면 됩니다.');
    }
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
