// AI 개발 아키텍쳐 4판의 장치. 두 곳에서 부른다. 이 파일은 입구이고, 기능은 gate/ 아래 모듈에 있다.
//
//   node gate.js record   Claude Code SubagentStop 훅 (verifier).            → gate/record.js
//                         보고 첫 줄이 「판정 통과 · 대상 <브랜치>」면 그 브랜치 끝 커밋의 트리를 기록한다.
//   node gate.js conflict Claude Code PostToolUse 훅 (Bash).                 → gate/conflict.js
//                         주기 브랜치의 합치기가 충돌로 멈춰 있으면 git merge --abort 하고 종료 코드 2.
//   node gate.js        git pre-commit · pre-merge-commit 훅.
//                         설정이 잘못되면 문서 커밋까지 막는다.                  → gate/common.js
//                         Claude Code 가 실행한 커밋(CLAUDECODE=1)이면 main·master 에서는 모두 막는다. → gate/main.js
//                         주기 브랜치에서는 보호 경로(codePaths ∪ testPaths) 직접 커밋을 막고, 합치기를 검사한다. → gate/merge.js
//                         Claude Code 가 실행한 커밋이면, 다른 브랜치의 보호 경로 커밋은 가장 가까운 주기 브랜치에서 그 승인 뒤에 갈라졌어야 한다. → gate/worker.js
//                         보호 경로가 바뀐 커밋이면 마지막에 commands(빌드·테스트)를 돌린다.
'use strict';

const { spawnSync } = require('child_process');
const { raw, fail, under, top, config, branch } = require('./gate/common');

if (process.argv[2] === 'record') require('./gate/record').record();
if (process.argv[2] === 'conflict') require('./gate/conflict').conflict();

const cfg = config();
require('./gate/main').checkMain();
// 보호 경로(codePaths ∪ testPaths) 가운데 이번 커밋에서 바뀐 것.
const staged = raw(['diff', '--cached', '--name-only', '-z', '--no-renames'], top)
  .split('\0').filter((f) => f && (under(f, cfg.codePaths) || under(f, cfg.testPaths)));
if (!staged.length) process.exit(0);
if (/^cycle-\d+$/.test(branch)) require('./gate/merge').checkMerge(cfg, staged);
else require('./gate/worker').checkWorker();
if (!cfg.commands.length) fail('.claude/arch.json 의 commands(빌드·테스트)가 비어 있어 코드 커밋을 막았습니다.');

for (const c of cfg.commands) {
  process.stderr.write(`[게이트] $ ${c}\n`);
  const res = spawnSync(c, { cwd: top, shell: true, stdio: ['ignore', process.stderr, process.stderr] });
  if (res.status !== 0) fail(`실패 (종료 코드 ${res.status}). 테스트를 약하게 고쳐 통과시키지 말고 원인을 고치세요.`);
}
process.exit(0);
