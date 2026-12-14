// 판정할 것의 원본 — 주기 끝 보고에 기계가 모은 원본을 붙이고, 커밋 때 그 원본이 고쳐지지 않았는지 본다.
//
//   node .claude/hooks/judgment-sources.js collect <기준 브랜치> [<주기 브랜치, 기본 HEAD>]
//   node .claude/hooks/judgment-sources.js check-staged      # 커밋 게이트(commit-gate.js)가 부른다
//
// 기획 에이전트가 「판정할 것」을 모아 쓰면 빠뜨려도 사람은 알 수 없다. 그래서 원본은 기계가 모은다:
//   ① 무결성 검사 (기준…주기 브랜치 전체): 파이프라인 파일, 기존 테스트 변경, 테스트 수
//   ② 결정 로그: 이번 주기에 더한 「사람 판정 필요」, 횟수 2 이상인 「교훈」 줄
//   ③ 검사 보고: 이번 주기에 끝난 목표 부합 검사(첫 줄과 「사람 판정 필요」), 코드 정리·보안 검사(전문).
//      verify-record.js 가 SubagentStop 때 <git 공통 폴더>/arch/reports.jsonl 에 남긴 것.
// collect 의 출력을 docs/tickets/cycle-NN.md 의 주기 끝 보고 끝에 그대로 붙인다. 기획은 「판정할 것」 표에
// 문제 · 원인 · 방식을 쓰되, 원본에 있는 것을 빼지 않는다.
// check-staged: 주기 끝 보고를 처음 더하는 커밋에서 원본 블록이 있는지, 지금 HEAD 로 만든 것인지,
// 다시 모은 것과 글자가 같은지 본다. 하나라도 아니면 커밋을 막는다.
// 한계: 검사 에이전트가 애초에 못 본 것은 원본에도 없다.
'use strict';

const fs = require('fs');
const path = require('path');
const { execFileSync, spawnSync } = require('child_process');

const DECISION_LOG = 'docs/decision-log.md';
const REPORT_FILE = /^docs\/tickets\/cycle-[^/]+\.md$/;
const REPORT_HEADING = '## 주기 끝 보고';
const START = /<!-- arch:sources base=([0-9a-f]{7,40}) head=([0-9a-f]{7,40}) -->/;
const END = '<!-- arch:sources:end -->';

function git(args) {
  try {
    return execFileSync('git', args, { encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'], maxBuffer: 64 * 1024 * 1024 });
  } catch {
    return null;
  }
}

const top = (git(['rev-parse', '--show-toplevel']) || '').trim();
if (!top) { console.error('git 저장소 안에서 돌리세요.'); process.exit(2); }
const commonDir = path.resolve(top, (git(['rev-parse', '--git-common-dir']) || '.git').trim());
const mainRoot = path.dirname(commonDir);
const norm = (s) => String(s).replace(/\r\n?/g, '\n').split('\n').map((l) => l.replace(/\s+$/, '')).join('\n').trim();

function integrity(base, head) {
  const script = [path.join(mainRoot, '.claude', 'hooks', 'integrity.js'), path.join(top, '.claude', 'hooks', 'integrity.js')]
    .find((f) => fs.existsSync(f));
  if (!script) return '(integrity.js 가 없습니다)';
  const r = spawnSync(process.execPath, [script, 'check', head.slice(0, 7), base.slice(0, 7)], { cwd: top, encoding: 'utf8' });
  return norm(`${r.stdout || ''}${r.stderr || ''}`) || '(출력 없음)';
}

// 이번 주기에 결정 로그에 더한 「사람 판정 필요」 항목 (제목과 그 아래 더한 줄)
function addedJudgments(base, head) {
  const diff = git(['diff', '-U0', base, head, '--', DECISION_LOG]) || '';
  const out = [];
  let cur = null;
  for (const line of diff.split(/\r?\n/)) {
    if (line.startsWith('+++') || line.startsWith('---')) continue;
    if (!line.startsWith('+')) { cur = null; continue; }
    const body = line.slice(1);
    if (/^#{2,4} /.test(body)) {
      cur = /사람 판정 필요/.test(body) ? [] : null;
      if (cur) { cur.push(body.replace(/^#+\s*/, '')); out.push(cur); }
    } else if (cur && body.trim()) {
      cur.push(body);
    }
  }
  return out;
}

// 결정 로그 「교훈」 표에서 횟수가 2 이상인 줄
function repeatedLessons(head) {
  const text = git(['show', `${head}:${DECISION_LOG}`]) || '';
  const sec = text.split(/^## /m).find((s) => s.startsWith('교훈'));
  if (!sec) return [];
  const rows = sec.split(/\r?\n/).filter((l) => /^\|/.test(l));
  const hit = rows.filter((l) => !/^\|\s*-/.test(l)).slice(1)
    .filter((l) => {
      const cells = l.split('|').map((c) => c.trim()).filter((c, i, a) => i > 0 && i < a.length - 1);
      return Number(cells[cells.length - 1]) >= 2;
    });
  return hit.length ? [rows[0], rows[1], ...hit] : [];
}

function reports(base, head) {
  const first = (git(['log', '--reverse', '--format=%ct', `${base}..${head}`]) || '').split(/\r?\n/).find(Boolean);
  if (!first) return [];
  const since = Number(first) * 1000;
  let text = '';
  try { text = fs.readFileSync(path.join(commonDir, 'arch', 'reports.jsonl'), 'utf8'); } catch { return []; }
  return text.split(/\r?\n/).filter(Boolean).map((l) => { try { return JSON.parse(l); } catch { return null; } })
    .filter((r) => r && r.at >= since && typeof r.text === 'string');
}

function collect(baseRef, headRef = 'HEAD') {
  const base = (git(['rev-parse', '--verify', `${baseRef}^{commit}`]) || '').trim();
  const head = (git(['rev-parse', '--verify', `${headRef}^{commit}`]) || '').trim();
  if (!base || !head) { console.error(`브랜치를 찾지 못했습니다: ${!base ? baseRef : headRef}`); process.exit(2); }
  return build(base, head);
}

function build(base, head) {
  const out = [];
  out.push(`<!-- arch:sources base=${base} head=${head} -->`);
  out.push('### 원본 (기계가 모음. 고치지 않는다. 「판정할 것」의 줄은 모두 여기서 나온다)');
  out.push('', '#### 무결성 검사 (주기 전체)', '', '```text', integrity(base, head), '```');

  out.push('', '#### 결정 로그: 이번 주기에 더한 「사람 판정 필요」', '');
  const js = addedJudgments(base, head);
  if (!js.length) out.push('없음');
  for (const j of js) { out.push(`- ${j[0]}`); for (const l of j.slice(1)) out.push(`  ${l.replace(/^- /, '· ')}`); }

  out.push('', '#### 결정 로그: 두 번 이상 나온 교훈', '');
  const ls = repeatedLessons(head);
  out.push(...(ls.length ? ls : ['없음']));

  out.push('', '#### 검사 보고', '');
  const rs = reports(base, head);
  const verifiers = rs.filter((r) => r.agent === 'verifier');
  if (!rs.length) out.push('없음');
  if (verifiers.length) {
    out.push(`목표 부합 검사 ${verifiers.length}번:`);
    for (const r of verifiers) {
      const lines = norm(r.text).split('\n');
      const first = (lines.find((l) => l.trim()) || '').replace(/[*#_`>]/g, '').trim();
      out.push(`- ${first}`);
      for (const l of lines) {
        if (/사람 판정 필요/.test(l) && !/없음/.test(l)) out.push(`  ${l.trim()}`);
      }
    }
  }
  for (const r of rs.filter((x) => x.agent !== 'verifier')) {
    const name = r.agent === 'cleanup-reviewer' ? '코드 정리 검사' : r.agent === 'security-reviewer' ? '보안 검사' : r.agent;
    out.push('', `<details><summary>${name} (${new Date(r.at).toISOString().slice(0, 16).replace('T', ' ')} UTC)</summary>`, '', norm(r.text), '', '</details>');
  }
  out.push('', END);
  return out.join('\n');
}

function fail(msg) {
  process.stderr.write(`[원본 확인] ${msg}\n`);
  process.exit(1);
}

function checkStaged() {
  const staged = (git(['diff', '--cached', '--name-only', '--diff-filter=ACM']) || '').split(/\r?\n/).filter((f) => REPORT_FILE.test(f));
  const head = (git(['rev-parse', '-q', '--verify', 'HEAD']) || '').trim();
  const all = (git(['diff', '--cached', '--name-only']) || '').split(/\r?\n/);
  for (const f of staged) {
    const now = git(['show', `:${f}`]) || '';
    if (!now.includes(REPORT_HEADING)) continue;
    const before = head ? (git(['show', `HEAD:${f}`]) || '') : '';
    if (before.includes(REPORT_HEADING)) continue; // 보고를 처음 더하는 커밋만 본다
    if (all.includes(DECISION_LOG)) {
      fail(`${DECISION_LOG} 가 보고와 같은 커밋에 있어 원본에 빠집니다. 결정 로그를 먼저 커밋한 뒤 원본을 다시 모아 보고를 커밋하세요.`);
    }
    const m = START.exec(now);
    const endAt = now.indexOf(END);
    if (!m || endAt < 0) {
      fail(`${f} 의 주기 끝 보고에 원본 블록이 없어 커밋을 막았습니다. `
        + '`node .claude/hooks/judgment-sources.js collect <기준 브랜치>` 출력을 보고 끝에 그대로 붙이세요.');
    }
    const [, base, blockHead] = m;
    if (!head || !head.startsWith(blockHead) && !blockHead.startsWith(head)) {
      fail(`${f} 의 원본은 ${blockHead.slice(0, 7)} 로 모은 것인데 지금 브랜치 끝은 ${head.slice(0, 7)} 입니다. 다시 모아 붙이세요.`);
    }
    const written = norm(now.slice(m.index, endAt + END.length));
    const fresh = norm(build(base, head));
    if (written !== fresh) {
      fail(`${f} 의 원본 블록이 다시 모은 것과 다릅니다 (고쳤거나, 모은 뒤 검사 보고가 더 생김). `
        + '원본은 고치지 말고 다시 모아 붙이세요. 설명은 원본 밖 「판정할 것」에 씁니다.');
    }
  }
  process.exit(0);
}

const [cmd, ...rest] = process.argv.slice(2);
if (cmd === 'collect' && rest[0]) console.log(collect(rest[0], rest[1]));
else if (cmd === 'check-staged') checkStaged();
else {
  console.error('쓰는 법: node .claude/hooks/judgment-sources.js collect <기준 브랜치> [<주기 브랜치>] | check-staged');
  process.exit(2);
}
