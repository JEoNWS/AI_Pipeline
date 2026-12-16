// AI 개발 아키텍쳐 5판의 git pre-commit · pre-merge-commit 훅. 이 파일은 입구이고, 하는 일은 둘이다.
//
//   설정이 잘못되면 문서 커밋까지 막는다.                                          → gate/common.js
//   Claude Code 가 실행한 커밋(CLAUDECODE=1)이면 main·master 에서는 커밋·합치기를 모두 막는다. → gate/main.js
//   보호 경로(codePaths ∪ testPaths)가 바뀐 커밋이면 commands(빌드·테스트)를 돌린다.
'use strict';

const { spawnSync } = require('child_process');
const { raw, fail, under, top, config } = require('./gate/common');

const cfg = config();
require('./gate/main').checkMain();
// 보호 경로(codePaths ∪ testPaths) 가운데 이번 커밋에서 바뀐 것.
const staged = raw(['diff', '--cached', '--name-only', '-z', '--no-renames'], top)
  .split('\0').filter((f) => f && (under(f, cfg.codePaths) || under(f, cfg.testPaths)));
if (!staged.length) process.exit(0);
if (!cfg.commands.length) fail('.claude/arch.json 의 commands(빌드·테스트)가 비어 있어 코드 커밋을 막았습니다.');

for (const c of cfg.commands) {
  process.stderr.write(`[게이트] $ ${c}\n`);
  const res = spawnSync(c, { cwd: top, shell: true, stdio: ['ignore', process.stderr, process.stderr] });
  if (res.status !== 0) fail(`실패 (종료 코드 ${res.status}). 테스트를 약하게 고쳐 통과시키지 말고 원인을 고치세요.`);
}
process.exit(0);
