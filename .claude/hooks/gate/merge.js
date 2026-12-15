// 합치기 검사. 주기 브랜치에 보호 경로를 바꾸는 커밋은 검사를 통과한 합치기만 된다.
'use strict';

const fs = require('fs');
const path = require('path');
const { spawnSync } = require('child_process');
const c = require('./common');
const { raw, git, succeeds, fail, esc, under, top, recordDir, planOf, approved, branch } = c;

exports.checkMerge = (cfg, staged) => {
  // 충돌을 풀고 git commit 으로 끝내는 합치기는 MERGE_HEAD 가 있다. git merge 가 바로 부르는 pre-merge-commit 에서는
  // MERGE_HEAD 가 아직 없어서 GIT_REFLOG_ACTION(「merge <브랜치>」)으로 찾는다. 여러 브랜치를 한 번에 합치면 못 찾아 거부된다.
  const named = /^merge (\S+)$/.exec(process.env.GIT_REFLOG_ACTION || '');
  const theirs = git(['rev-parse', '-q', '--verify', 'MERGE_HEAD'], top)
    || (named ? git(['rev-parse', '-q', '--verify', `${named[1]}^{commit}`], top) : '');
  if (!theirs) fail(`주기 브랜치 ${branch} 에 코드(${staged[0]} 등)를 직접 커밋할 수 없습니다. 워커 브랜치를 git merge 로 합치세요.`);
  c.abortFirst = '먼저 git merge --abort 하고, ';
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
};
