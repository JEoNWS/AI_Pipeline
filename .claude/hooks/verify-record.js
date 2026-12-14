// 목표 부합 검사 기록 — Claude Code SubagentStop 훅 (AI 개발 아키텍쳐 3판 4.4, 4.3.4)
//
// verifier 서브에이전트가 끝날 때 보고 첫 줄(「판정 통과 · 깊이 규칙 · 대상 cycle-05-T03」)을 읽어
// (마지막 글에 없으면 서브에이전트 기록의 SubagentHandback 보고에서),
// 검사한 브랜치(대상)마다 「통과」면 그 시각과 내용 지문(트리)을 남기고 「지적 있음」이면 지운다.
// 대상이 없으면 메인 세션의 지금 브랜치(한 명씩 일할 때의 cycle-NN)로 본다.
// 내용 지문: 대상 브랜치가 꺼내져 있는 폴더(슬롯)가 있으면 그 폴더의 지금 내용(커밋 안 한 변경 포함,
// .gitignore 제외)으로 만든 트리, 없으면 브랜치 끝 커밋의 트리. 검사 뒤에 그 내용을 커밋해도 지문은 같다.
// role-guard.js ⑤ 가 주기 브랜치에 저장할 때 이 기록을 본다: 커밋은 시각, 워커 브랜치 합치기는 내용 지문.
//
// 기록: <git 공통 폴더>/arch/verified.json
//   { "targets": { "<브랜치>": { "pass": 밀리초, "tree": 트리 해시, "line": 첫 줄 } } }
// 검사 보고 전문: verifier, cleanup-reviewer, security-reviewer 가 끝날 때마다 보고 전문을
//   <git 공통 폴더>/arch/reports.jsonl 에 한 줄씩 남긴다 ({ at, agent, text }). judgment-sources.js 가
//   주기 끝 보고의 원본으로 모은다 (기획이 사람에게 올릴 것을 빠뜨리지 못하게).
// 한계: 실수를 막는 장치이지 보안 경계가 아니다.
'use strict';

const fs = require('fs');
const os = require('os');
const path = require('path');
const { execFileSync } = require('child_process');

function firstLine(text) {
  const line = String(text || '').split(/\r?\n/).find((l) => l.trim()) || '';
  return line.replace(/[*#_`>]/g, '').trim();
}

// 보고가 SubagentHandback 도구로 오면 last_assistant_message 는 빈 글이다 (마지막 메시지가 도구 호출뿐).
// 그때는 서브에이전트 기록(agent_transcript_path, jsonl)을 처음부터 읽어,
// SubagentHandback 의 input.message 와 assistant 글 가운데 첫 줄에 「판정」이 있는 마지막 것을 쓴다.
function verdictFromTranscript(file) {
  let text;
  try { text = fs.readFileSync(file, 'utf8'); } catch { return ''; }
  let found = '';
  for (const row of text.split(/\r?\n/)) {
    if (!row.includes('판정')) continue;
    let entry;
    try { entry = JSON.parse(row); } catch { continue; }
    const content = entry && entry.type === 'assistant' && entry.message && entry.message.content;
    if (!Array.isArray(content)) continue;
    for (const block of content) {
      let body = '';
      if (block && block.type === 'tool_use' && block.name === 'SubagentHandback') body = block.input && block.input.message;
      else if (block && block.type === 'text') body = block.text;
      const line = firstLine(body);
      if (/판정/.test(line)) found = line;
    }
  }
  return found;
}

// 보고 전문: 마지막 글, 비어 있으면 서브에이전트 기록의 마지막 SubagentHandback 보고나 마지막 assistant 글.
function reportText(input) {
  const last = String(input.last_assistant_message || '').trim();
  if (last || !input.agent_transcript_path) return last;
  let text;
  try { text = fs.readFileSync(input.agent_transcript_path, 'utf8'); } catch { return ''; }
  let found = '';
  for (const row of text.split(/\r?\n/)) {
    let entry;
    try { entry = JSON.parse(row); } catch { continue; }
    const content = entry && entry.type === 'assistant' && entry.message && entry.message.content;
    if (!Array.isArray(content)) continue;
    for (const block of content) {
      if (block && block.type === 'tool_use' && block.name === 'SubagentHandback' && block.input && block.input.message) found = block.input.message;
      else if (block && block.type === 'text' && block.text && block.text.trim()) found = block.text;
    }
  }
  return String(found).trim();
}

const REPORT_AGENTS = ['verifier', 'cleanup-reviewer', 'security-reviewer'];

function git(args, cwd, env) {
  try {
    return execFileSync('git', args, {
      cwd, env: env ? { ...process.env, ...env } : process.env,
      encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'], timeout: 60000,
    }).trim();
  } catch {
    return '';
  }
}

// 브랜치가 꺼내져 있는 워크트리 폴더, 없으면 null.
function worktreeOf(cwd, branch) {
  let dir = null;
  for (const l of git(['worktree', 'list', '--porcelain'], cwd).split('\n').map((x) => x.trim())) {
    if (l.startsWith('worktree ')) dir = l.slice('worktree '.length);
    else if (l === `branch refs/heads/${branch}`) return dir;
  }
  return null;
}

// 내용 지문. 실제 인덱스를 임시 파일로 복사해 거기에 add -A 하므로 실제 인덱스는 건드리지 않고,
// 바뀐 파일만 다시 읽는다.
function contentTree(cwd, branch) {
  const wt = worktreeOf(cwd, branch);
  if (!wt) return git(['rev-parse', '-q', '--verify', `${branch}^{tree}`], cwd);
  const tmp = path.join(os.tmpdir(), `arch-verify-${process.pid}-${Date.now()}.index`);
  try {
    const index = path.resolve(wt, git(['rev-parse', '--git-path', 'index'], wt));
    const env = { GIT_INDEX_FILE: tmp };
    try { fs.copyFileSync(index, tmp); } catch { git(['read-tree', 'HEAD'], wt, env); }
    git(['add', '-A'], wt, env);
    return git(['write-tree'], wt, env);
  } finally {
    try { fs.unlinkSync(tmp); } catch { /* 없으면 그만 */ }
  }
}

let raw = '';
process.stdin.on('data', (c) => { raw += c; });
process.stdin.on('end', () => {
  let input;
  try { input = JSON.parse(raw); } catch { process.exit(0); }
  if (!REPORT_AGENTS.includes(input.agent_type)) process.exit(0);

  const cwd = input.cwd || process.env.CLAUDE_PROJECT_DIR || process.cwd();
  let common;
  try {
    common = execFileSync('git', ['rev-parse', '--git-common-dir'], {
      cwd, encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'], timeout: 5000,
    }).trim();
  } catch {
    process.exit(0);
  }
  const dir = path.join(path.resolve(cwd, common), 'arch');
  const text = reportText(input);
  if (text) {
    try {
      fs.mkdirSync(dir, { recursive: true });
      fs.appendFileSync(path.join(dir, 'reports.jsonl'), `${JSON.stringify({ at: Date.now(), agent: input.agent_type, text })}\n`);
    } catch { /* 못 남기면 원본에서 빠질 뿐 */ }
  }
  if (input.agent_type !== 'verifier') process.exit(0);
  const file = path.join(dir, 'verified.json');
  let line = firstLine(input.last_assistant_message);
  if (!/판정/.test(line) && input.agent_transcript_path) {
    line = verdictFromTranscript(input.agent_transcript_path) || line;
  }
  const passed = /통과/.test(line) && !/지적/.test(line);
  let target = (/대상[:\s]*([^\s,·|()]+)/.exec(line) || [])[1];
  if (!target) {
    try {
      target = execFileSync('git', ['branch', '--show-current'], {
        cwd, encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'], timeout: 5000,
      }).trim();
    } catch { target = ''; }
  }
  if (!target) process.exit(0);
  let rec = {};
  try { rec = JSON.parse(fs.readFileSync(file, 'utf8')); } catch { rec = {}; }
  rec.targets = rec.targets && typeof rec.targets === 'object' ? rec.targets : {};
  rec.targets[target] = passed ? { pass: Date.now(), tree: contentTree(cwd, target), line } : { pass: 0, line };
  try {
    fs.mkdirSync(dir, { recursive: true });
    fs.writeFileSync(file, `${JSON.stringify(rec, null, 2)}\n`);
  } catch { /* 기록 못 하면 저장 때 다시 검사하게 될 뿐 */ }
  process.exit(0);
});
