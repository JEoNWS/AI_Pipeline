// AI 개발 아키텍쳐 4판의 장치. 두 곳에서 부른다.
//
//   node gate.js record   Claude Code SubagentStop 훅 (verifier).
//                         보고 첫 줄이 「판정 통과 · 대상 <브랜치>」면 그 브랜치 끝 커밋의 트리를 기록한다.
//   node gate.js          git pre-commit · pre-merge-commit 훅.
//                         코드(codePaths)가 바뀐 커밋만 본다. 문서만 바뀌면 그냥 통과.
//                         주기 브랜치(cycle-NN)에서는
//                           - 직접 커밋은 거부한다. 코드는 워커 브랜치를 git merge 로 합쳐서만 들어온다.
//                           - 합치기는 docs/cycles/cycle-NN.md 의 「사람 승인:」 줄, 워커 브랜치 내용의 검증 기록,
//                             기존 테스트 줄을 지우지 않았는지(지웠으면 「테스트 변경 승인: <파일>」 줄)를 본다.
//                         어느 브랜치든 마지막에 commands(빌드·테스트)를 돌린다.
//
// 설정과 기록은 메인 작업 폴더 것을 쓴다. 워크트리 안의 사본은 그 워크트리의 워커가 고칠 수 있어서다.
// shortcut: 실수를 막는 장치다. cherry-pick·rebase·reset 은 커밋 훅을 돌지 않아 못 막는다. 실제로 일어나면 reference-transaction 훅으로.
'use strict';

const fs = require('fs');
const path = require('path');
const { execFileSync, spawnSync } = require('child_process');

const git = (args, cwd) => {
  try { return execFileSync('git', args, { cwd, encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'] }).trim(); } catch { return ''; }
};
const readJSON = (file, dflt) => { try { return JSON.parse(fs.readFileSync(file, 'utf8')); } catch { return dflt; } };
const fail = (msg) => { process.stderr.write(`[게이트] ${msg}\n`); process.exit(1); };
const esc = (s) => s.replace(/[.+?^${}()|[\]\\]/g, '\\$&');
// 경로 앞부분이 같으면 그 아래. * 는 / 를 뺀 아무 글자.
const under = (file, pats) => (pats || []).some((p) => new RegExp('^' + esc(p).replace(/\*/g, '[^/]*')).test(file));

const top = git(['rev-parse', '--show-toplevel']) || process.cwd();
const common = path.resolve(top, git(['rev-parse', '--git-common-dir'], top));
const main = path.dirname(common);
const recordFile = path.join(common, 'arch-verified.json');

if (process.argv[2] === 'record') {
  let input = {};
  try { input = JSON.parse(fs.readFileSync(0, 'utf8')); } catch { /* 입력이 없으면 기록할 것도 없다 */ }
  const text = String(input.last_assistant_message || '').trim() || lastReport(input.agent_transcript_path);
  const line = (text.split(/\r?\n/).find((l) => l.trim()) || '').replace(/[*#_`>]/g, '').trim();
  const m = /^판정\s*통과\s*·\s*대상\s+(\S+)/.exec(line);
  if (!m || /(불통과|못|실패|지적|보류)/.test(line)) process.exit(0);
  const tree = git(['rev-parse', '-q', '--verify', `${m[1]}^{tree}`], main);
  if (!tree) process.exit(0);
  const rec = readJSON(recordFile, []);
  if (!rec.includes(tree)) fs.writeFileSync(recordFile, JSON.stringify([...rec, tree]) + '\n');
  process.exit(0);
}

const cfg = readJSON(path.join(main, '.claude', 'arch.json'), null);
if (!cfg || !Array.isArray(cfg.commands)) fail(`${path.join(main, '.claude', 'arch.json')} 을 읽지 못해 커밋을 막았습니다.`);

const code = git(['diff', '--cached', '--name-only'], top).split('\n').filter((f) => f && under(f, cfg.codePaths));
if (!code.length) process.exit(0);
if (!cfg.commands.length) fail('.claude/arch.json 의 commands(빌드·테스트)가 비어 있어 코드 커밋을 막았습니다.');

const branch = git(['symbolic-ref', '--short', '-q', 'HEAD'], top);
if (/^cycle-\d+$/.test(branch)) {
  // 충돌을 풀고 git commit 으로 끝내는 합치기는 MERGE_HEAD 가 있다. git merge 가 바로 부르는 pre-merge-commit 에서는
  // MERGE_HEAD 가 아직 없어서 GIT_REFLOG_ACTION(「merge <브랜치>」)으로 찾는다. 여러 브랜치를 한 번에 합치면 못 찾아 거부된다.
  const named = /^merge (\S+)$/.exec(process.env.GIT_REFLOG_ACTION || '');
  const theirs = git(['rev-parse', '-q', '--verify', 'MERGE_HEAD'], top)
    || (named ? git(['rev-parse', '-q', '--verify', `${named[1]}^{commit}`], top) : '');
  if (!theirs) fail(`주기 브랜치 ${branch} 에 코드(${code[0]} 등)를 직접 커밋할 수 없습니다. 워커 브랜치를 git merge 로 합치세요.`);
  const planFile = `docs/cycles/${branch}.md`;
  const plan = git(['show', `:${planFile}`], top);
  if (!/^사람 승인:\s*\S/m.test(plan)) fail(`${planFile} 에 「사람 승인:」 줄이 없습니다. 구조를 사람에게 승인받고 그 줄을 커밋한 뒤 합치세요.`);
  if (!readJSON(recordFile, []).includes(git(['rev-parse', `${theirs}^{tree}`], top))) {
    fail('합치려는 워커 브랜치의 지금 내용은 검증을 통과한 기록이 없습니다. verifier 에게 맡기고, 통과한 뒤 커밋을 더했으면 다시 맡기세요.');
  }
  const base = git(['merge-base', 'HEAD', theirs], top);
  for (const row of git(['diff', '--numstat', '--no-renames', base, theirs], top).split('\n')) {
    const [, del, file] = row.split('\t');
    if (!file || del === '0' || !under(file, cfg.testPaths) || !git(['ls-tree', base, '--', file], top)) continue;
    if (!new RegExp(`^테스트 변경 승인:.*${esc(file)}`, 'm').test(plan)) {
      fail(`워커 브랜치가 기존 테스트 ${file} 의 줄을 지웠습니다. 사람이 승인하면 ${planFile} 에 「테스트 변경 승인: ${file}」 줄을 적으세요.`);
    }
  }
}

for (const c of cfg.commands) {
  process.stderr.write(`[게이트] $ ${c}\n`);
  const res = spawnSync(c, { cwd: top, shell: true, stdio: ['ignore', process.stderr, process.stderr] });
  if (res.status !== 0) fail(`실패 (종료 코드 ${res.status}). 테스트를 약하게 고쳐 통과시키지 말고 원인을 고치세요.`);
}
process.exit(0);

// 보고가 SubagentHandback 도구로 오면 last_assistant_message 가 비어 있다. 그때는 서브에이전트 기록에서 마지막 보고를 찾는다.
function lastReport(file) {
  let found = '';
  let text = '';
  try { text = fs.readFileSync(file, 'utf8'); } catch { return ''; }
  for (const row of text.split('\n')) {
    let entry;
    try { entry = JSON.parse(row); } catch { continue; }
    const content = entry && entry.type === 'assistant' && entry.message && entry.message.content;
    for (const b of Array.isArray(content) ? content : []) {
      if (b.type === 'tool_use' && b.name === 'SubagentHandback' && b.input && b.input.message) found = b.input.message;
      else if (b.type === 'text' && b.text && b.text.trim()) found = b.text;
    }
  }
  return String(found).trim();
}
