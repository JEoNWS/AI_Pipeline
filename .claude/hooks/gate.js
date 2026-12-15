// AI 개발 아키텍쳐 4판의 장치. 두 곳에서 부른다.
//
//   node gate.js record   Claude Code SubagentStop 훅 (verifier).
//                         보고 첫 줄이 「판정 통과 · 대상 <브랜치>」면 그 브랜치 끝 커밋의 트리를 기록한다.
//   node gate.js          git pre-commit · pre-merge-commit 훅.
//                         설정이 잘못되면 문서 커밋까지 막는다.
//                         Claude Code 가 실행한 커밋(CLAUDECODE=1)이면 main·master 에서는 모두 막는다.
//                         주기 브랜치에서는 보호 경로(codePaths ∪ testPaths) 직접 커밋을 막고, 합치기를 검사한다.
//                         Claude Code 가 실행한 커밋이면, 다른 브랜치의 보호 경로 커밋은 가장 가까운 주기 브랜치에서 그 승인 뒤에 갈라졌어야 한다.
//                         보호 경로가 바뀐 커밋이면 마지막에 commands(빌드·테스트)를 돌린다.
//
// 설정과 기록은 메인 작업 폴더 것을 쓴다. 워크트리 안의 사본은 그 워크트리의 워커가 고칠 수 있어서다.
// 경로는 모두 -z 로 받는다. 기본 출력은 한글 경로를 따옴표로 싸서 경로 비교가 빗나간다.
'use strict';

const fs = require('fs');
const path = require('path');
const { execFileSync, spawnSync } = require('child_process');

const raw = (args, cwd) => {
  try { return execFileSync('git', args, { cwd, encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'], maxBuffer: 1 << 30 }); } catch { return ''; }
};
const git = (args, cwd) => raw(args, cwd).trim();
const succeeds = (args, cwd) => spawnSync('git', args, { cwd, stdio: 'ignore' }).status === 0;
const readJSON = (file, dflt) => { try { return JSON.parse(fs.readFileSync(file, 'utf8')); } catch { return dflt; } };
// 합치기를 거부하면 git 은 MERGE_HEAD 를 남긴 채 멈춘다. 그때는 모든 거부 메시지 앞에 abort 를 붙인다.
let abortFirst = '';
const fail = (msg) => { process.stderr.write(`[게이트] ${abortFirst}${msg}\n`); process.exit(1); };
const esc = (s) => s.replace(/[.+?^${}()|[\]\\]/g, '\\$&');
// 경로 앞부분이 같으면 그 아래. * 는 / 를 뺀 아무 글자.
const under = (file, pats) => (pats || []).some((p) => new RegExp('^' + esc(p).replace(/\*/g, '[^/]*')).test(file));

const top = git(['rev-parse', '--show-toplevel']) || process.cwd();
const common = path.resolve(top, git(['rev-parse', '--git-common-dir'], top));
const main = path.dirname(common);
// 통과한 트리마다 빈 파일 하나. 동시에 끝난 verifier 들이 서로의 기록을 덮어쓰지 않는다.
const recordDir = path.join(common, 'arch-verified');

if (process.argv[2] === 'record') {
  let input = {};
  try { input = JSON.parse(fs.readFileSync(0, 'utf8')); } catch { /* 입력이 없으면 기록할 것도 없다 */ }
  const text = String(input.last_assistant_message || '').trim() || lastReport(input.agent_transcript_path);
  // 브랜치 이름은 고치지 않는다. 줄 앞의 #·>·공백과, 표지 둘레의 ** 나 백틱만 허용한다.
  const line = (text.split(/\r?\n/).find((l) => l.trim()) || '').replace(/^[#>\s]+/, '');
  const d = '(?:\\*\\*|`)?';
  const m = new RegExp(`^${d}판정${d}\\s*${d}통과${d}\\s*·\\s*${d}대상${d}\\s+${d}([^\\s\`*]+)(.*)$`).exec(line);
  if (!m || /(불통과|못|실패|지적|보류)/.test(m[2])) process.exit(0);
  const tree = git(['rev-parse', '-q', '--verify', `${m[1]}^{tree}`], main);
  if (!tree) process.exit(0);
  fs.mkdirSync(recordDir, { recursive: true });
  fs.writeFileSync(path.join(recordDir, tree), '');
  process.exit(0);
}

const cfgFile = path.join(main, '.claude', 'arch.json');
const cfg = readJSON(cfgFile, null);
if (!cfg || !['codePaths', 'testPaths', 'commands'].every((k) => Array.isArray(cfg[k])) || !cfg.codePaths.length) {
  fail(`${cfgFile} 의 codePaths·testPaths·commands 가 배열이 아니거나 codePaths 가 비어 있어 막았습니다.`);
}
const isAncestor = (a, b) => !!a && !!b && succeeds(['merge-base', '--is-ancestor', a, b], top);
const planOf = (rev, branch) => git(['show', `${rev}:docs/cycles/${branch}.md`], top);
// 승인 내용은 같은 줄에 있어야 한다. 틀의 빈 「사람 승인:」 칸은 승인이 아니다.
const approved = (plan) => /^사람 승인:[ \t]*\S/m.test(plan);

const agent = process.env.CLAUDECODE === '1';
const branch = git(['symbolic-ref', '--short', '-q', 'HEAD'], top);
if (agent && /^(main|master)$/.test(branch)) fail('main 은 사람이 합칩니다. 보고하고 사람에게 맡기세요.');
// 보호 경로(codePaths ∪ testPaths) 가운데 이번 커밋에서 바뀐 것.
const staged = raw(['diff', '--cached', '--name-only', '-z', '--no-renames'], top)
  .split('\0').filter((f) => f && (under(f, cfg.codePaths) || under(f, cfg.testPaths)));
if (!staged.length) process.exit(0);
if (/^cycle-\d+$/.test(branch)) checkMerge();
else if (agent && !fromApprovedCycle()) {
  fail('구조가 사람에게 승인된 주기 브랜치에서 갈라진 워커만 코드를 커밋할 수 있습니다. '
    + '사람 승인 줄을 주기 브랜치에 커밋한 뒤 그 브랜치에서 워커를 다시 시작하세요.');
}
if (!cfg.commands.length) fail('.claude/arch.json 의 commands(빌드·테스트)가 비어 있어 코드 커밋을 막았습니다.');

for (const c of cfg.commands) {
  process.stderr.write(`[게이트] $ ${c}\n`);
  const res = spawnSync(c, { cwd: top, shell: true, stdio: ['ignore', process.stderr, process.stderr] });
  if (res.status !== 0) fail(`실패 (종료 코드 ${res.status}). 테스트를 약하게 고쳐 통과시키지 말고 원인을 고치세요.`);
}
process.exit(0);

// 주기 브랜치에 보호 경로를 바꾸는 커밋. 검사를 통과한 합치기만 된다.
function checkMerge() {
  // 충돌을 풀고 git commit 으로 끝내는 합치기는 MERGE_HEAD 가 있다. git merge 가 바로 부르는 pre-merge-commit 에서는
  // MERGE_HEAD 가 아직 없어서 GIT_REFLOG_ACTION(「merge <브랜치>」)으로 찾는다. 여러 브랜치를 한 번에 합치면 못 찾아 거부된다.
  const named = /^merge (\S+)$/.exec(process.env.GIT_REFLOG_ACTION || '');
  const theirs = git(['rev-parse', '-q', '--verify', 'MERGE_HEAD'], top)
    || (named ? git(['rev-parse', '-q', '--verify', `${named[1]}^{commit}`], top) : '');
  if (!theirs) fail(`주기 브랜치 ${branch} 에 코드(${staged[0]} 등)를 직접 커밋할 수 없습니다. 워커 브랜치를 git merge 로 합치세요.`);
  abortFirst = '먼저 git merge --abort 하고, ';
  const oldTip = git(['rev-parse', 'HEAD'], top);
  const planFile = `docs/cycles/${branch}.md`;
  // 승인은 합치기 전 주기 브랜치에 커밋된 계획에서만 읽는다. 워커가 합치기와 함께 써 넣은 줄은 무효다.
  const plan = planOf(oldTip, branch);
  if (!approved(plan)) {
    fail(`주기 브랜치에 커밋된 ${planFile} 에 「사람 승인: <내용>」 줄이 없습니다. 구조를 사람에게 승인받고 그 줄을 커밋한 뒤 합치세요.`);
  }
  // 커밋되는 트리가 git 이 자동으로 합친 결과와 같아야 한다.
  // 충돌을 손으로 푼 합치기, --no-commit 뒤에 고친 것, GIT_REFLOG_ACTION 흉내가 여기서 걸린다.
  const auto = spawnSync('git', ['merge-tree', '--write-tree', oldTip, theirs], { cwd: top, encoding: 'utf8' });
  if (auto.status !== 0 && auto.status !== 1) fail(`git merge-tree 가 실패했습니다: ${String(auto.stderr || '').trim().split(/\r?\n/)[0]}`);
  if (auto.status === 1 || auto.stdout.split('\n')[0] !== git(['write-tree'], top)) {
    fail('합치기 결과가 git 의 자동 합치기와 다릅니다. 같은 워커에게 주기 브랜치를 '
      + '자기 브랜치에 합쳐 충돌을 풀게 한 뒤 다시 검증받으세요.');
  }
  if (!fs.existsSync(path.join(recordDir, git(['rev-parse', `${theirs}^{tree}`], top)))) {
    fail('합치려는 워커 브랜치의 지금 내용은 검증을 통과한 기록이 없습니다. verifier 에게 맡기고, 통과한 뒤 커밋을 더했으면 다시 맡기세요.');
  }
  const base = git(['merge-base', oldTip, theirs], top);
  const exists = (rev, file) => succeeds(['cat-file', '-e', `${rev}:${file}`], top);
  for (const row of raw(['diff', '--numstat', '-z', '--no-renames', base, theirs], top).split('\0')) {
    const m = /^(\S+)\t(\S+)\t([\s\S]+)$/.exec(row);
    if (!m) continue;
    const [, , del, file] = m;
    if (del === '0' || !under(file, cfg.testPaths) || !exists(base, file)) continue;
    // 이진 파일은 지금도 있으면 건너뛴다.
    if (del === '-' && exists(theirs, file)) continue;
    // 경로는 정확히 그 토큰이어야 한다. 앞뒤는 줄 끝·공백·쉼표·백틱.
    if (!new RegExp(`^테스트 변경 승인:.*[ \\t,\`]${esc(file)}(?=[ \\t,\`]|$)`, 'm').test(plan)) {
      fail(`워커 브랜치가 기존 테스트 ${file} 의 줄을 지웠습니다. 사람이 승인하면 ${planFile} 에 「테스트 변경 승인: ${file}」 줄을 커밋하세요.`);
    }
  }
}

// 지금 브랜치가 가장 가까운 진행 중인 주기에서, 그 주기의 사람 승인이 커밋된 뒤에 갈라졌는가.
// 진행 중인 주기: 끝이 main 의 조상이 아닌 cycle-NN. 가장 가까운 주기: 갈라진 곳(merge-base)이 다른 주기들의
// 갈라진 곳을 모두 조상으로 가지는 것. 승인된 주기 위에 쌓은 승인 안 된 주기에서 갈라진 워커가 여기서 걸린다.
// 그 갈라진 곳은 main 의 조상이 아니어야 하고, 그 커밋의 계획에 승인 줄이 있어야 한다.
// 워커가 자기 브랜치에 쓴 승인 줄은 여기서 읽히지 않는다.
function fromApprovedCycle() {
  const mt = git(['rev-parse', '-q', '--verify', 'refs/heads/main'], top) || git(['rev-parse', '-q', '--verify', 'refs/heads/master'], top);
  const forks = raw(['for-each-ref', '--format=%(objectname) %(refname:lstrip=2)', 'refs/heads/'], top).split('\n')
    .map((row) => row.split(' ')).filter(([, name]) => /^cycle-\d+$/.test(name || '')).map(([tip, name]) => (
      { name, mb: isAncestor(tip, mt) ? '' : git(['merge-base', 'HEAD', tip], top) }
    )).filter((c) => c.mb);
  return forks.filter((c) => forks.every((o) => isAncestor(o.mb, c.mb)))
    .some((c) => !isAncestor(c.mb, mt) && approved(planOf(c.mb, c.name)));
}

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
