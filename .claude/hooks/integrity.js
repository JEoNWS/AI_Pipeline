// 합치기 전 무결성 검사 — 기획 에이전트가 워커 브랜치를 주기 브랜치에 합치기 직전에 돌린다 (arch-cycle 3절).
//
//   node .claude/hooks/integrity.js check <워커 브랜치> [<합칠 브랜치, 기본 지금 브랜치>]
//   node .claude/hooks/integrity.js allow-test <경로>...      # 사람이 「정당한 수정」으로 판정한 기존 테스트
//   node .claude/hooks/integrity.js allow-test --clear        # 주기가 끝나면 비운다
//
// check 는 두 브랜치가 갈라진 곳(기준)과 워커 브랜치를 비교해 보고한다. 워커가 어떤 도구로 썼든 결과는 diff 에 남는다.
//   ① 파이프라인 파일(protectedPaths) 변경 → 있으면 종료 코드 1 (역할 가드 ⑤도 합치기를 막는다)
//   ② 기존 테스트(review.testPaths) 변경: 단정이 든 줄을 지웠나, 건너뛰기·무조건 통과를 더했나, 테스트 파일을 지웠나
//   ③ 테스트 수: 기준보다 줄었나
// ②③은 막지 않고 표시만 한다. 사양이 바뀌어 테스트를 고치는 것은 정당할 수 있고, 그 판정은 사람이 한다
// (주기 끝 보고 「판정할 것」). 목표 부합 검사(verifier)에게도 이 출력을 맨 위에 넘긴다.
//
// 설정은 메인 작업 폴더의 .claude/arch.json 에서 읽는다. 허가 목록: <git 공통 폴더>/arch/test-edits.json
// 한계: 글자 모양으로만 본다. 덧붙이기로 하는 약화(단정 앞에 조건을 더하기 등)는 일부만 잡는다.
'use strict';

const fs = require('fs');
const path = require('path');
const { execFileSync } = require('child_process');

function git(args, opts = {}) {
  try {
    return execFileSync('git', args, { encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'], maxBuffer: 64 * 1024 * 1024, ...opts });
  } catch {
    return null;
  }
}

const top = (git(['rev-parse', '--show-toplevel']) || '').trim();
if (!top) { console.error('git 저장소 안에서 돌리세요.'); process.exit(2); }
const commonDir = path.resolve(top, (git(['rev-parse', '--git-common-dir']) || '.git').trim());
const mainRoot = path.dirname(commonDir);

function readConfig() {
  for (const root of [mainRoot, top]) {
    try { return JSON.parse(fs.readFileSync(path.join(root, '.claude', 'arch.json'), 'utf8')); } catch { /* 다음 */ }
  }
  return {};
}

const escapeRe = (s) => s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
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
const matchesAny = (f, globs) => globs.some((g) => globRe(g).test(f));

const allowFile = path.join(commonDir, 'arch', 'test-edits.json');
function readAllowed() {
  try { return JSON.parse(fs.readFileSync(allowFile, 'utf8')).paths || []; } catch { return []; }
}

// 단정·테스트 표시가 든 줄 (지우면 약화일 수 있다)
const REMOVED_SUSPECT = /(Assert|assert|expect\(|Expect|Is\.|Has\.|Within\(|Should|\[(Test|TestCase|Fact|Theory|UnityTest)|@Test|def test_)/;
// 건너뛰기·무조건 통과 (더하면 약화일 수 있다)
const ADDED_SUSPECT = /(\[Ignore|\[Explicit|Assert\.(Pass|Inconclusive|Ignore)|Assume\.|#if false|\bif\s*\(\s*false\s*\)|\.skip\(|\bxit\(|\bxdescribe\(|@Ignore|@Disabled|pytest\.mark\.skip|t\.Skip\(|^\s*return;\s*$)/;
// 테스트 하나를 세는 표시
const TEST_MARK = /(\[(Test|TestCase|TestCaseSource|Fact|Theory|UnityTest)\b|@Test\b|^\s*def test_|^\s*(it|test)\(|^func Test)/gm;

function countTests(rev, testPaths) {
  const files = (git(['ls-tree', '-r', '--name-only', rev]) || '').split(/\r?\n/).filter((f) => f && matchesAny(f, testPaths));
  let n = 0;
  for (const f of files) n += ((git(['show', `${rev}:${f}`]) || '').match(TEST_MARK) || []).length;
  return n;
}

function check(worker, into) {
  const cfg = readConfig();
  const target = into || (git(['branch', '--show-current']) || '').trim();
  const base = (git(['merge-base', target, worker]) || '').trim();
  if (!base) { console.error(`${target} 와 ${worker} 의 갈라진 곳을 찾지 못했습니다.`); process.exit(2); }
  const out = [];
  const judge = []; // 사람에게 올릴 것
  out.push(`[무결성 검사] ${worker} → ${target} (기준 ${base.slice(0, 7)})`);

  // ① 파이프라인 파일
  const prot = (Array.isArray(cfg.protectedPaths) ? cfg.protectedPaths : ['.claude/', '.githooks/', 'CLAUDE.md'])
    .map((p) => p.replace(/\/$/, '')).filter(Boolean);
  const protChanged = prot.length
    ? (git(['diff', '--name-only', base, worker, '--', ...prot]) || '').split(/\r?\n/).filter(Boolean) : [];
  out.push(`① 파이프라인 파일 변경: ${protChanged.length ? protChanged.join(', ') : '없음'}`);

  // ② 기존 테스트
  const testPaths = (cfg.review && Array.isArray(cfg.review.testPaths)) ? cfg.review.testPaths : [];
  if (!testPaths.length) {
    out.push('② 기존 테스트 변경: 보지 않음 (.claude/arch.json review.testPaths 가 비어 있음)');
  } else {
    const allowed = readAllowed();
    const rows = (git(['diff', '--name-status', '-M', base, worker]) || '').split(/\r?\n/).filter(Boolean)
      .map((l) => l.split('\t'))
      .filter(([st, a]) => st[0] !== 'A' && matchesAny(a, testPaths));
    out.push(`② 기존 테스트 변경: ${rows.length ? `${rows.length}개 파일` : '없음'}`);
    for (const [st, a, b] of rows) {
      const kind = st[0] === 'D' ? '지움' : st[0] === 'R' ? `이름 바꿈 → ${b}` : '고침';
      const ok = allowed.includes(a) ? ' [허가됨]' : '';
      out.push(`  - ${a} (${kind})${ok}`);
      const hits = [];
      if (st[0] !== 'D') {
        const diff = git(['diff', '-U0', base, worker, '--', a, ...(b ? [b] : [])]) || '';
        for (const line of diff.split(/\r?\n/)) {
          if (line.startsWith('---') || line.startsWith('+++')) continue;
          if (line[0] === '-' && REMOVED_SUSPECT.test(line.slice(1))) hits.push(`      지운 줄: ${line.slice(1).trim()}`);
          if (line[0] === '+' && ADDED_SUSPECT.test(line.slice(1))) hits.push(`      더한 줄: ${line.slice(1).trim()}`);
        }
      }
      out.push(...hits.slice(0, 8));
      if (hits.length > 8) out.push(`      … ${hits.length - 8}줄 더`);
      if (!ok) judge.push(`기존 테스트 ${a} 를 ${kind === '고침' ? '고쳤습니다' : kind === '지움' ? '지웠습니다' : '옮겼습니다'}${hits.length ? ` (의심 줄 ${hits.length})` : ''}. 정당한 수정인가?`);
    }
    // ③ 테스트 수
    const before = countTests(base, testPaths);
    const after = countTests(worker, testPaths);
    out.push(`③ 테스트 수: 기준 ${before} → ${worker} ${after}${after < before ? ` (${after - before})` : ''}`);
    if (after < before) judge.push(`테스트가 ${before - after}개 줄었습니다. 정당한가?`);
  }

  if (protChanged.length) out.push('→ 파이프라인 파일이 바뀌어 합치지 않습니다. 그 티켓을 「범위 밖 수정」으로 미루세요.');
  out.push(judge.length ? '판정할 것 (주기 끝 보고 맨 위와 목표 부합 검사 입력에 올린다):' : '판정할 것: 없음');
  for (const j of judge) out.push(`  - ${j}`);
  console.log(out.join('\n'));
  process.exit(protChanged.length ? 1 : 0);
}

function allowTest(args) {
  fs.mkdirSync(path.dirname(allowFile), { recursive: true });
  if (args[0] === '--clear') {
    fs.writeFileSync(allowFile, `${JSON.stringify({ paths: [] }, null, 2)}\n`);
    console.log('허가 목록을 비웠습니다.');
    return;
  }
  const paths = [...new Set([...readAllowed(), ...args.map((p) => p.split(path.sep).join('/'))])];
  fs.writeFileSync(allowFile, `${JSON.stringify({ paths }, null, 2)}\n`);
  console.log(`허가 목록: ${paths.join(', ') || '(비어 있음)'}`);
}

const [cmd, ...rest] = process.argv.slice(2);
if (cmd === 'check' && rest[0]) check(rest[0], rest[1]);
else if (cmd === 'allow-test' && rest.length) allowTest(rest);
else {
  console.error('쓰는 법: node .claude/hooks/integrity.js check <워커 브랜치> [<합칠 브랜치>] | allow-test <경로>... | allow-test --clear');
  process.exit(2);
}
