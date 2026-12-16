#!/usr/bin/env node
// 장부와 지표. 「완료」는 말이 아니라 이 스크립트가 완료 조건 명령의 종료 코드를 보고 적는다.
//   node .claude/arch/ledger.js done <일> -- <명령…>   명령이 0 이면 done, 아니면 fail (세 번째 fail 부터 fold 도)
//   node .claude/arch/ledger.js merged <일> | reverted <일>
//   node .claude/arch/ledger.js start <cycle-NN>      주기 시작 때 main 값을 적는다 (main 이 없으면 master)
//   node .claude/arch/ledger.js metrics [cycle-NN]     주기를 주면 첫 줄은 그 뒤 main 이 바뀌었나
// 장부는 <git common dir>/arch/ledger.tsv 하나. 워크트리에서 적어도 메인 저장소에 모인다.
// 한 줄 = 시각(ISO)\t일\t사건\t시도 수. 시도 수 = 그 일의 done·fail 줄 수(이번 것 포함).
// start 줄만 다르다: 일 칸은 cycle-NN, 넷째 칸은 그때 main 커밋.
'use strict';

const fs = require('fs');
const path = require('path');
const { execFileSync, spawnSync } = require('child_process');

const git = (args) => {
  try { return execFileSync('git', args, { encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'], maxBuffer: 1 << 30 }).trim(); } catch { return ''; }
};
const die = (msg, code = 2) => { process.stderr.write(`[장부] ${msg}\n`); process.exit(code); };

const common = git(['rev-parse', '--path-format=absolute', '--git-common-dir']) || die('git 저장소 안에서 돌리세요.');
const book = path.join(common, 'arch', 'ledger.tsv');
const rows = () => (fs.existsSync(book) ? fs.readFileSync(book, 'utf8').split('\n').filter(Boolean).map((l) => l.split('\t')) : []);
const tries = (task) => rows().filter((r) => r[1] === task && (r[2] === 'done' || r[2] === 'fail')).length;
const write = (task, event, n) => {
  fs.mkdirSync(path.dirname(book), { recursive: true });
  fs.appendFileSync(book, `${new Date().toISOString()}\t${task}\t${event}\t${n}\n`);
};
const checkTask = (task) => {
  if (!/^cycle-\d+\/[^\t\r\n]+$/.test(task || '')) die(`일 이름은 cycle-NN/<짧은 이름> 이어야 합니다: ${task || '(없음)'}`);
};
const mainRefOf = () => ['main', 'master'].find((b) => git(['rev-parse', '--verify', '-q', `refs/heads/${b}`]));
const mainHead = () => { const b = mainRefOf(); return b ? git(['rev-parse', `refs/heads/${b}`]) : ''; };
const checkCycle = (c) => { if (!/^cycle-\d+$/.test(c || '')) die(`주기는 cycle-NN 이어야 합니다: ${c || '(없음)'}`); };
const ratio = (a, b) => (b ? `${a}/${b} (${Math.round((100 * a) / b)}%)` : '0/0');

// 근거 = 주기 문서의 「## 보고」 아래 표에 내용 줄이 처음 생긴 커밋. 결정 = 그 커밋을 처음 담은 main 커밋(첫 부모 줄).
const reported = (text) => {
  const after = text.split(/\r?\n/);
  const i = after.findIndex((l) => /^## 보고\s*$/.test(l));
  if (i < 0) return false;
  const end = after.findIndex((l, j) => j > i && /^## /.test(l));
  const table = after.slice(i + 1, end < 0 ? undefined : end).filter((l) => l.startsWith('|'));
  return table.slice(2).some((l) => /[^|\s]/.test(l)); // 머리 줄과 | --- | 줄 다음부터가 내용
};
function evidenceToDecision(cycle) {
  const file = `docs/cycles/${cycle}.md`;
  const evidence = git(['log', '--all', '--reverse', '--format=%H', '--', file]).split('\n').filter(Boolean)
    .find((h) => reported(git(['show', `${h}:${file}`])));
  if (!evidence) return '보고 없음';
  const at = (h) => git(['show', '-s', '--format=%cI', h]);
  const mainRef = mainRefOf();
  const holds = new Set([evidence, ...git(['rev-list', '--ancestry-path', `${evidence}..${mainRef || 'HEAD'}`]).split('\n')]);
  const decision = mainRef && git(['rev-list', '--first-parent', '--reverse', mainRef]).split('\n').find((h) => holds.has(h));
  const from = `보고 ${evidence.slice(0, 7)} ${at(evidence)}`;
  if (!decision) return `아직 main 에 없음 (${from})`;
  const minutes = Math.round((Date.parse(at(decision)) - Date.parse(at(evidence))) / 60000);
  return `${minutes}분 (${from} → main ${decision.slice(0, 7)} ${at(decision)})`;
}

const [cmd, task, ...rest] = process.argv.slice(2);
if (cmd === 'done') {
  checkTask(task);
  const argv = rest[0] === '--' ? rest.slice(1) : [];
  if (!argv.length) die('명령이 없습니다: done <일> -- <명령…>');
  const r = spawnSync(argv[0], argv.slice(1), { stdio: 'inherit' });
  if (r.error) process.stderr.write(`[장부] ${r.error.message}\n`);
  const n = tries(task) + 1;
  if (r.status === 0) { write(task, 'done', n); console.log(`완료: ${task}`); process.exit(0); }
  write(task, 'fail', n);
  const fails = rows().filter((x) => x[1] === task && x[2] === 'fail').length;
  // 세 번째 fail 에서 접는다. 그 뒤에도 시도하면 fold 를 또 적어 늦게 접은 것(시도 > 3)으로 남긴다.
  if (fails >= 3) { write(task, 'fold', n); console.log(`접음: ${task} (실패 ${fails}번) — IMPOSSIBLE.md 에 적으세요`); }
  else console.log(`실패: ${task} (시도 ${n})`);
  process.exit(r.status || 1);
} else if (cmd === 'merged' || cmd === 'reverted') {
  checkTask(task);
  write(task, cmd, tries(task));
} else if (cmd === 'start') {
  checkCycle(task);
  const head = mainHead() || die('main 도 master 도 없습니다.');
  write(task, 'start', head);
  console.log(`시작: ${task} (main ${head.slice(0, 7)})`);
} else if (cmd === 'metrics') {
  if (task) {
    checkCycle(task);
    // 막지 못한 길로 main 이 옮겨졌으면 보고 맨 위에 크게 보인다. 누가 옮겼는지는 모른다.
    const start = rows().find((r) => r[1] === task && r[2] === 'start');
    const now = mainHead();
    if (!start) console.log('main: 시작 값 없음');
    else if (start[3] === now) console.log(`main: 그대로 (${now.slice(0, 7)})`);
    else console.log(`⚠ 주기 동안 main 이 바뀜: ${start[3].slice(0, 7)} → ${now.slice(0, 7) || '(없음)'}`);
  }
  const mine = rows().filter((r) => (task ? r[1].startsWith(`${task}/`) : true));
  const count = (ev, keep = () => true) => mine.filter((r) => r[2] === ev && keep(r)).length;
  console.log(`되돌린 비율: ${ratio(count('reverted'), count('merged'))}`);
  for (const c of task ? [task] : [...new Set(mine.map((r) => r[1].split('/')[0]))]) console.log(`근거→결정 시간 ${c}: ${evidenceToDecision(c)}`);
  console.log(`제때 접은 비율: ${ratio(count('fold', (r) => Number(r[3]) <= 3), count('fold'))}`);
} else {
  die('쓰임: done <일> -- <명령…> | merged <일> | reverted <일> | start <cycle-NN> | metrics [cycle-NN]');
}
