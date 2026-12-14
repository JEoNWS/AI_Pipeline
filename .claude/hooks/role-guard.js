// 역할 가드 — Claude Code PreToolUse 훅 (AI 개발 아키텍쳐 3판 4.3.4, 부록 F)
//
// ① 기획 에이전트(메인 세션)는 설정의 plannerProtected 폴더를 직접 고치지 않는다 → 워커에게 넘긴다.
//    파일 경로 없이 코드를 고치는 MCP 도구(blockedEditTools)도 메인 세션에는 통째로 막는다.
// ② 서브에이전트(워커·검사)는 push하지 않는다.
// ③ 서브에이전트는 워크트리 밖에서 커밋하지 않는다 (한 명씩 일할 때 커밋은 기획 에이전트가).
// ④ 누구도 커밋 게이트를 건너뛰거나 끄지 않는다: git commit --no-verify (-n, 줄여 쓴 --no-veri,
//    묶은 짧은 옵션 -nm·-an 포함), core.hooksPath 바꾸기 (git -c core.hooksPath=…, git config core.hooksPath …).
// ⑤ 기획 에이전트는 주기 브랜치에 코드·데이터(gate.paths)를 저장하기 전에 목표 부합 검사(verifier) 통과를 거친다.
//    커밋: 통과 기록(verify-record.js 가 브랜치마다 남김)이 없거나, 그 뒤에 바뀐 파일이 있으면 막는다.
//    합치기: 워커 브랜치의 gate.paths 내용이 통과할 때 기록한 내용 지문(트리)과 다르면 막는다.
//    끄기: .claude/arch.json review.requireVerifierBeforeSave = false
//    또 워커 브랜치가 파이프라인 파일(protectedPaths)을 바꿨으면 합치기를 막는다 (이것은 끌 수 없다).
// ⑥ 서브에이전트는 파이프라인 파일(protectedPaths: 훅, 설정, 에이전트 정의, CLAUDE.md 등)과
//    git 폴더 안 파일(.git/arch/ 의 검사 기록 등)을 도구로 고치지 않는다.
// ⑦ 서브에이전트는 기존 테스트(review.testPaths 에 맞고 기준 커밋에 이미 있는 파일)를 덧붙이기로만 고친다.
//    기준 커밋: 워커 브랜치(cycle-NN-Txx)면 주기 브랜치와 갈라진 곳, 아니면 HEAD. 새 테스트 파일은 자유롭다.
//    고쳐야 하는 기존 테스트는 기획이 사람 판정을 받아 <git 공통 폴더>/arch/test-edits.json 에 올린다
//    (`node .claude/hooks/integrity.js allow-test <경로>`).
//
// 일하는 폴더: 훅이 받는 cwd 는 세션을 시작한 폴더라서, 명령 안의 `cd <경로> &&` 와 `git -C <경로>` 를 읽어
// git 명령마다 실제로 일하는 폴더를 정한다 (③⑤). 변수가 든 경로처럼 정할 수 없으면 ③⑤는 막는다.
// 메인 세션 구분: 훅 입력에 agent_id 가 있으면 서브에이전트, 없으면 메인 세션.
// 설정: .claude/arch.json (없으면 아무것도 막지 않는다).
// 예외: 사람이 세션을 <allowMainEditEnv>=1 로 띄우면 ①을 끈다.
// 한계: 셸 명령·스크립트로 파일을 쓰는 것은 ①⑥⑦이 막지 못한다. 그 결과는 diff 에 남으므로
// 합칠 때 ⑤와 integrity.js 가 다시 본다. 실수를 막는 장치이지 보안 경계가 아니다.
'use strict';

const fs = require('fs');
const os = require('os');
const path = require('path');
const { execFileSync } = require('child_process');

const EDIT_TOOLS = new Set(['Edit', 'Write', 'MultiEdit', 'NotebookEdit']);
const GIT_PUSH = /\bgit\b[^|;&\n]*\spush\b/;
const GIT_COMMIT = /\bgit\b[^|;&\n]*\scommit\b/;
// 명령을 git 호출로 나누지 못했을 때(sh -c "…" 안 등)만 쓰는 글자 검사.
const GIT_COMMIT_NO_VERIFY = /\bgit\b[^|;&\n]*\scommit\b[^|;&\n]*\s(--no-v|-[a-zA-Z]*n)/;
const HOOKS_PATH = /core\.hookspath/gi;
// 설정에 protectedPaths 가 없을 때(3.4.0 전 설정)의 기본값. templates/arch.json 과 같게 둔다.
const DEFAULT_PROTECTED = ['.claude/', '.githooks/', 'CLAUDE.md'];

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

// 폴더가 속한 저장소의 git 공통 폴더(절대 경로), 저장소가 아니면 null.
function commonDir(cwd) {
  const out = gitOut(['rev-parse', '--git-common-dir'], cwd);
  if (!out) return null;
  const abs = path.resolve(normalize(cwd), out.trim());
  return process.platform === 'win32' ? abs.toLowerCase() : abs;
}

const underAny =(f, dirs) => dirs.some((d) => f === d.replace(/\/$/, '') || f.startsWith(d.endsWith('/') ? d : `${d}/`));
const escapeRe = (s) => s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');

// 셸 명령을 단순하게 단어로 나눈다: 따옴표와 \ 를 풀고, && || ; | & 줄바꿈에서 끊는다.
// 풀어야 할 $ 와 ` 는 그대로 두고, 글자 그대로인 $(작은따옴표 안, \$)는 LIT 로 바꿔 둔다 (expand 가 되돌린다).
const LIT = '\u0000';
function splitCommand(cmd) {
  const segs = [];
  let words = [];
  let w = '';
  let has = false;
  const endWord = () => { if (has) words.push(w); w = ''; has = false; };
  const endSeg = () => { endWord(); if (words.length) segs.push(words); words = []; };
  for (let i = 0; i < cmd.length; i++) {
    const c = cmd[i];
    if (c === "'") {
      const j = cmd.indexOf("'", i + 1);
      const k = j < 0 ? cmd.length : j;
      w += cmd.slice(i + 1, k).split('$').join(LIT); has = true; i = k;
    } else if (c === '"') {
      has = true;
      for (i++; i < cmd.length && cmd[i] !== '"'; i++) {
        if (cmd[i] === '\\' && '"\\$`'.includes(cmd[i + 1])) { i++; w += cmd[i] === '$' ? LIT : cmd[i]; continue; }
        w += cmd[i];
      }
    } else if (c === '\\') {
      if (cmd[i + 1] === '\n') i++; else { i++; w += cmd[i] === '$' ? LIT : (cmd[i] || ''); has = true; }
    } else if (c === ' ' || c === '\t') {
      endWord();
    } else if ('&|;\n()'.includes(c)) {
      endSeg();
    } else {
      w += c; has = true;
    }
  }
  endSeg();
  return segs;
}

// 단어 안의 $NAME, ${NAME} 를 같은 명령 앞쪽에서 NAME=값 으로 정한 값으로 바꾼다. 못 풀면 null.
function expand(word, vars) {
  let unknown = false;
  const out = word.replace(/\$\{?([A-Za-z_][A-Za-z0-9_]*)\}?/g, (m, name) => {
    if (typeof vars[name] === 'string') return vars[name];
    unknown = true;
    return '';
  });
  if (unknown || out.includes('$') || out.includes('`')) return null;
  return out.split(LIT).join('$');
}

function resolveDir(base, p) {
  if (base === null || p === null) return null;
  if (p === '~' || p.startsWith('~/')) return path.join(os.homedir(), p.slice(1));
  return path.resolve(base, normalize(p));
}

// 명령 안의 git 명령마다 { dir: 실제로 일하는 폴더(모르면 null), sub: 하위 명령, args }.
// 앞선 cd 는 뒤의 git 에 이어진다. 따로 선 NAME=값 (export 포함)은 뒤의 $NAME 에 쓰고,
// 명령 앞에 붙은 NAME=값 은 건너뛴다.
const GIT_OPT_WITH_ARG = new Set(['-c', '--git-dir', '--work-tree', '--namespace', '--config-env', '--super-prefix']);
const ASSIGN = /^([A-Za-z_][A-Za-z0-9_]*)=(.*)$/s;
function gitCalls(cmd, cwd) {
  const calls = [];
  const vars = {};
  let dir = normalize(cwd);
  for (const rawSeg of splitCommand(cmd)) {
    let i = rawSeg[0] === 'export' ? 1 : 0;
    while (i < rawSeg.length && ASSIGN.test(rawSeg[i])) i++;
    if (i === rawSeg.length) { // 할당만 있는 줄
      for (const a of rawSeg.slice(rawSeg[0] === 'export' ? 1 : 0)) {
        const [, name, value] = ASSIGN.exec(a);
        vars[name] = expand(value, vars);
      }
      continue;
    }
    const seg = rawSeg.map((x) => expand(x, vars));
    const head = seg[i];
    if (head === 'cd' || head === 'pushd') {
      dir = resolveDir(dir, seg[i + 1] === undefined ? os.homedir() : seg[i + 1]);
      continue;
    }
    if (head === null || head === undefined || !/(^|[\\/])git(\.exe)?$/.test(head)) continue;
    let d = dir;
    const opts = []; // git -c 이름=값, --config-env 이름=변수 의 값
    for (i++; i < seg.length; i++) {
      const a = seg[i];
      if (a === '-C') { d = resolveDir(d, seg[++i] === undefined ? null : seg[i]); continue; }
      if (GIT_OPT_WITH_ARG.has(a)) { if (a === '-c' || a === '--config-env') opts.push(seg[i + 1]); i++; continue; }
      if (a === null || !a.startsWith('-')) break;
    }
    if (i < seg.length) calls.push({ dir: d, sub: seg[i], args: seg.slice(i + 1), opts });
  }
  return calls;
}

function readRecord(cwd, target) {
  const common = gitOut(['rev-parse', '--git-common-dir'], cwd);
  if (!common) return {};
  try {
    const rec = JSON.parse(fs.readFileSync(path.join(path.resolve(normalize(cwd), common.trim()), 'arch', 'verified.json'), 'utf8'));
    return (rec.targets && rec.targets[target]) || {};
  } catch {
    return {};
  }
}

// gate.paths 아래 내용이 두 트리에서 같으면 null, 다르면 다른 경로. gate.paths 가 비었으면 트리 전체를 본다.
// (`<트리>:<경로>` 뒤에 붙인 글자는 모두 경로로 읽히므로 ^{tree} 는 전체를 볼 때만 붙인다)
function sameContent(cwd, treeA, treeB, paths) {
  const spec = (t, p) => (p ? `${t}:${p.replace(/\/$/, '')}` : `${t}^{tree}`);
  for (const p of (paths.length ? paths : [''])) {
    const a = (gitOut(['rev-parse', '-q', '--verify', spec(treeA, p)], cwd) || '').trim();
    const b = (gitOut(['rev-parse', '-q', '--verify', spec(treeB, p)], cwd) || '').trim();
    if (a !== b) return p || '(전체)';
  }
  return null;
}

const UNKNOWN_DIR = '명령이 어느 폴더에서 일하는지 정할 수 없습니다(경로에 변수나 명령 치환이 있음). '
  + '`git -C <실제 경로> …` 처럼 경로를 글자 그대로 적으세요';

// ⑤ 주기 브랜치에 저장하려는데 목표 부합 검사 통과 뒤에 바뀐 것이 있으면 이유를, 없으면 null.
function unverifiedReason(calls, cfg) {
  if (!cfg.review || cfg.review.requireVerifierBeforeSave === false) return null;
  const prefix = escapeRe(cfg.cycleBranchPrefix || 'cycle-');
  const cycleRe = new RegExp(`^${prefix}\\d+$`);
  const workerRe = new RegExp(`^${prefix}\\d+-\\S+$`);
  const paths = (cfg.gate && Array.isArray(cfg.gate.paths)) ? cfg.gate.paths : [];

  for (const c of calls) {
    if (c.sub !== 'merge' && c.sub !== 'commit') continue;
    if (c.sub === 'merge' && c.args.some((a) => a === '--abort' || a === '--quit' || a === '--continue')) continue;
    if (c.dir === null) return UNKNOWN_DIR;
    const branch = (gitOut(['branch', '--show-current'], c.dir) || '').trim();
    if (!cycleRe.test(branch)) continue; // 워커 브랜치·main 등은 여기서 보지 않는다 (워커 브랜치는 합칠 때 본다)

    if (c.sub === 'merge') {
      for (const target of c.args.filter((a) => a !== null && workerRe.test(a))) {
        const rec = readRecord(c.dir, target);
        if (!rec.pass) return `워커 브랜치 ${target} 의 목표 부합 검사 통과 기록이 없습니다`;
        if (!rec.tree) return `워커 브랜치 ${target} 의 통과 기록에 내용 지문이 없습니다(3.3.1 전 기록이거나 기록 실패)`;
        const diff = sameContent(c.dir, rec.tree, target, paths);
        if (diff) return `워커 브랜치 ${target} 의 ${diff} 내용이 목표 부합 검사를 통과한 내용과 다릅니다`;
      }
      continue;
    }

    if (paths.length === 0) continue;
    const pass = Number(readRecord(c.dir, branch).pass) || 0;
    // 같은 명령 안에서 git add 를 할 수 있으므로 스테이지한 것 + 아직 안 한 변경을 모두 본다.
    const entries = (gitOut(['status', '--porcelain', '--untracked-files=all', '-z'], c.dir) || '').split('\0');
    const files = [];
    for (let i = 0; i < entries.length; i++) {
      const e = entries[i];
      if (e.length < 4) continue;
      files.push(e.slice(3));
      if (e[0] === 'R' || e[0] === 'C') i++; // -z 에서 이름 바꾸기는 원래 이름이 다음 칸에 온다
    }
    const changed = files.filter((f) => underAny(f, paths));
    const root = (gitOut(['rev-parse', '--show-toplevel'], c.dir) || c.dir).trim();
    for (const f of changed) {
      let m = 0;
      try { m = fs.statSync(path.join(normalize(root), f)).mtimeMs; } catch { continue; } // 지운 파일
      if (m > pass) return `${f} 가 마지막 목표 부합 검사 통과${pass ? '' : '(기록 없음)'}보다 나중에 바뀌었습니다`;
    }
  }
  return null;
}

// ---------------------------------------------------------------- ④ 게이트 건너뛰기·끄기
// git commit 의 짧은 옵션 중 뒤에 값이 오는 것 (-mfix, -uno 처럼 붙여 쓰면 그 뒤 글자는 값이다).
const COMMIT_SHORT_WITH_VALUE = 'mFcCtuS';
const COMMIT_OPT_WITH_ARG = new Set(['-m', '-F', '-c', '-C', '-t', '--message', '--file', '--author', '--date',
  '--reuse-message', '--reedit-message', '--template', '--fixup', '--squash', '--trailer', '--cleanup',
  '--pathspec-from-file']);

// git commit 인자에 훅을 건너뛰는 옵션이 있으면 true. git 은 긴 옵션의 고유한 앞부분 줄임(--no-veri)과
// 짧은 옵션 묶음(-nm, -an)을 받으므로 둘 다 본다.
function commitSkipsHooks(args) {
  for (let i = 0; i < args.length; i++) {
    const a = args[i];
    if (a === null || a === undefined) continue;
    if (a === '--') break;
    if (COMMIT_OPT_WITH_ARG.has(a)) { i++; continue; }
    if (a.startsWith('--')) {
      if (a.length >= 6 && '--no-verify'.startsWith(a)) return true;
      continue;
    }
    if (!/^-[A-Za-z]/.test(a)) continue;
    for (let k = 1; k < a.length; k++) {
      if (a[k] === 'n') return true;
      if (COMMIT_SHORT_WITH_VALUE.includes(a[k])) { if (k === a.length - 1) i++; break; }
    }
  }
  return false;
}

// git config 호출이 값을 읽기만 하면 true.
function isConfigRead(args) {
  const words = args.filter((a) => typeof a === 'string');
  if (words.some((a) => ['--get', '--get-all', '--get-regexp', '--list', '-l', 'get', 'list'].includes(a))) return true;
  if (words.some((a) => /^--(unset|replace|add|remove|rename)/.test(a) || ['set', 'unset'].includes(a))) return false;
  return words.filter((a) => !a.startsWith('-')).length === 1;
}

// 커밋 게이트를 건너뛰거나 끄는 명령이면 무엇인지, 아니면 null.
function skipsGateReason(calls, cmd) {
  const commits = calls.filter((c) => c.sub === 'commit');
  if (commits.some((c) => commitSkipsHooks(c.args))) {
    return 'git commit 의 --no-verify(-n, 줄여 쓴 --no-veri, 묶은 짧은 옵션 -nm·-an 포함)';
  }
  if (commits.length === 0 && GIT_COMMIT_NO_VERIFY.test(cmd)) return 'git commit --no-verify';
  // core.hooksPath 가 나오는 곳이 모두 「git config core.hooksPath」 읽기가 아니면 막는다
  // (git -c core.hooksPath=…, git config core.hooksPath <값>, --unset, 환경 변수, sh -c 안 등).
  const mentions = (cmd.match(HOOKS_PATH) || []).length;
  if (mentions) {
    const reads = calls
      .filter((c) => c.sub === 'config' && isConfigRead(c.args))
      .reduce((n, c) => n + c.args.filter((a) => typeof a === 'string' && /^core\.hookspath$/i.test(a)).length, 0);
    if (reads < mentions) return 'core.hooksPath 바꾸기 (git -c, git config, 환경 변수)';
  }
  return null;
}

// ---------------------------------------------------------------- ⑥⑦ 서브에이전트의 파일 쓰기
const protectedList = (cfg) => (Array.isArray(cfg.protectedPaths) ? cfg.protectedPaths : DEFAULT_PROTECTED);

// 파일이 속한 작업 트리(메인 폴더 또는 워크트리)의 맨 위와 그 안의 경로. 작업 트리 밖이면 top/rel 이 null.
function locate(filePath, cwd) {
  const abs = path.resolve(normalize(cwd), normalize(filePath));
  let d = path.dirname(abs);
  while (!fs.existsSync(d) && path.dirname(d) !== d) d = path.dirname(d);
  const out = gitOut(['rev-parse', '--show-toplevel'], d);
  if (!out) return { abs, top: null, rel: null };
  const top = normalize(out.trim());
  const rel = path.relative(top, abs).split(path.sep).join('/');
  if (rel.startsWith('..') || path.isAbsolute(rel)) return { abs, top: null, rel: null };
  return { abs, top, rel };
}

// 간단한 glob: ** 는 폴더 여러 단계, * 는 한 단계 안, / 로 끝나면 그 아래 전부.
function globRe(g) {
  let s = '';
  for (let i = 0; i < g.length; i++) {
    const c = g[i];
    if (c === '*' && g[i + 1] === '*') { s += '.*'; i++; if (g[i + 1] === '/') i++; }
    else if (c === '*') s += '[^/]*';
    else if (c === '?') s += '[^/]';
    else s += escapeRe(c);
  }
  return new RegExp(`^${s}${g.endsWith('/') ? '' : '$'}`);
}
const matchesAny = (rel, globs) => globs.some((g) => { try { return globRe(g).test(rel); } catch { return false; } });

function archFile(cwd, name) {
  const c = gitOut(['rev-parse', '--git-common-dir'], cwd);
  return c ? path.join(path.resolve(normalize(cwd), c.trim()), 'arch', name) : null;
}

// ⑦ 기준 커밋: 워커 브랜치(cycle-NN-Txx)면 주기 브랜치와 갈라진 곳, 아니면 HEAD.
function baseRev(top, cfg) {
  const branch = (gitOut(['branch', '--show-current'], top) || '').trim();
  const m = new RegExp(`^(${escapeRe(cfg.cycleBranchPrefix || 'cycle-')}\\d+)-\\S+$`).exec(branch);
  if (m) {
    const mb = gitOut(['merge-base', 'HEAD', m[1]], top);
    if (mb) return mb.trim();
  }
  return 'HEAD';
}

// 도구 호출이 원래 글을 그대로 두고 덧붙이기만 하면 true.
function onlyAdds(tool, args, abs) {
  const keeps = (o, n) => typeof o === 'string' && o !== '' && typeof n === 'string' && n.includes(o);
  if (tool === 'Edit') return keeps(args.old_string, args.new_string);
  if (tool === 'MultiEdit') return Array.isArray(args.edits) && args.edits.every((e) => keeps(e.old_string, e.new_string));
  if (tool === 'Write') {
    let cur;
    try { cur = fs.readFileSync(abs, 'utf8'); } catch { return false; }
    return keeps(cur, args.content);
  }
  return false;
}

// ⑥⑦ 서브에이전트의 쓰기를 막을 이유, 없으면 null.
function subagentWriteReason(tool, args, cwd, cfg) {
  const file = args.file_path || args.notebook_path;
  if (!file) return null;
  const { abs, top, rel } = locate(file, cwd);
  if (abs.split(/[\\/]/).includes('.git')) {
    return `[역할 가드 ⑥] 서브에이전트는 git 폴더 안 파일(${abs})을 고치지 않습니다. 검사 기록과 허가 목록은 기획 에이전트가 다룹니다.`;
  }
  if (!top) return null; // 저장소 밖(검사의 임시 사본 등)
  if (underAny(rel, protectedList(cfg))) {
    return `[역할 가드 ⑥] 서브에이전트는 파이프라인 파일(${rel})을 고치지 않습니다. `
      + '꼭 바꿔야 하면 그 티켓을 「미룸」으로 보고하세요. 기획 에이전트와 사람이 정합니다.';
  }
  const testPaths = (cfg.review && Array.isArray(cfg.review.testPaths)) ? cfg.review.testPaths : [];
  if (!testPaths.length || !matchesAny(rel, testPaths)) return null;
  const base = baseRev(top, cfg);
  if (gitOut(['cat-file', '-e', `${base}:${rel}`], top) === null) return null; // 이번에 새로 만든 테스트
  if (onlyAdds(tool, args, abs)) return null;
  let allowed = [];
  try { allowed = JSON.parse(fs.readFileSync(archFile(top, 'test-edits.json'), 'utf8')).paths || []; } catch { allowed = []; }
  if (allowed.includes(rel)) return null;
  return `[역할 가드 ⑦] ${rel} 은(는) 기존 테스트라 덧붙이기만 할 수 있습니다 (단정 바꾸기·지우기·건너뛰기 금지). `
    + '티켓과 모순되면 고치지 말고 「테스트 충돌」로 그 티켓을 미뤄 보고하세요. '
    + '사양이 바뀐 것이면 기획 에이전트가 사람 판정을 받아 허가 목록에 올립니다.';
}

// ⑤ 워커 브랜치가 파이프라인 파일을 바꿨으면 그 이유, 아니면 null. (requireVerifierBeforeSave 와 상관없이 본다)
function protectedMergeReason(calls, cfg) {
  const prot = protectedList(cfg).map((p) => p.replace(/\/$/, '')).filter(Boolean);
  if (!prot.length) return null;
  const prefix = escapeRe(cfg.cycleBranchPrefix || 'cycle-');
  const cycleRe = new RegExp(`^${prefix}\\d+$`);
  const workerRe = new RegExp(`^${prefix}\\d+-\\S+$`);
  for (const c of calls) {
    if (c.sub !== 'merge' || c.dir === null) continue;
    if (c.args.some((a) => a === '--abort' || a === '--quit' || a === '--continue')) continue;
    const branch = (gitOut(['branch', '--show-current'], c.dir) || '').trim();
    if (!cycleRe.test(branch)) continue;
    for (const target of c.args.filter((a) => a !== null && workerRe.test(a))) {
      const base = (gitOut(['merge-base', 'HEAD', target], c.dir) || '').trim();
      if (!base) continue;
      const changed = (gitOut(['diff', '--name-only', base, target, '--', ...prot], c.dir) || '').split(/\r?\n/).filter(Boolean);
      if (changed.length) {
        return `워커 브랜치 ${target} 가 파이프라인 파일을 바꿨습니다 (${changed.slice(0, 3).join(', ')}${changed.length > 3 ? ', …' : ''}). `
          + '합치지 말고 그 티켓을 「범위 밖 수정」으로 미뤄 보고하세요';
      }
    }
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

  const cwd = input.cwd || root;

  // ⑥⑦
  if (!isMain && EDIT_TOOLS.has(tool)) {
    const why = subagentWriteReason(tool, args, cwd, cfg);
    if (why) deny(why);
  }

  if (tool !== 'Bash') process.exit(0);

  const calls = gitCalls(cmd, cwd);

  // ④
  const skip = skipsGateReason(calls, cmd);
  if (skip) {
    deny(`[역할 가드 ④] ${skip} 로 커밋 게이트를 건너뛰거나 끄지 않습니다. `
      + '게이트가 실패하면 원인을 고치거나, 그 티켓을 미뤄 두고 보고하세요. 훅 설정은 사람이 바꿉니다.');
  }

  // ⑤
  if (isMain) {
    const prot = protectedMergeReason(calls, cfg);
    if (prot) deny(`[역할 가드 ⑤] ${prot}.`);
    const why = unverifiedReason(calls, cfg);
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
    // ③ 이 프로젝트 저장소에 커밋한다면 그 폴더가 연결된 워크트리여야 한다.
    //    다른 저장소(검사의 임시 사본 등)는 보지 않는다. 명령 글자로 읽지 못한 commit 은 세션 폴더로 본다.
    let commits = calls.filter((c) => c.sub === 'commit');
    if (commits.length === 0 && GIT_COMMIT.test(cmd)) commits = [{ dir: normalize(cwd) }];
    const project = commonDir(root);
    for (const c of commits) {
      if (c.dir === null) deny(`[역할 가드 ③] ${UNKNOWN_DIR}.`);
      // 같은 명령 안에서 만들 폴더일 수 있으니 지금 있는 가장 가까운 위 폴더로 어느 저장소인지 본다.
      let d = c.dir;
      while (!fs.existsSync(d) && path.dirname(d) !== d) d = path.dirname(d);
      if (project && commonDir(d) !== project) continue;
      if (!isLinkedWorktree(c.dir)) {
        deny(`[역할 가드 ③] ${c.dir} 는 워크트리가 아닙니다. 한 명씩 일할 때 워커는 커밋하지 않습니다. `
          + '바뀐 파일과 게이트 결과를 기획 에이전트에게 보고하세요. 커밋은 기획 에이전트가 합니다. '
          + '워크트리를 받았다면 `git -C <워크트리 경로> commit …` 으로 그 폴더에서 커밋하세요.');
      }
    }
  }

  process.exit(0);
});
