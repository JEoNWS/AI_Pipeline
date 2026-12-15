// 충돌 자동 되돌리기. Claude Code PostToolUse·PostToolUseFailure(Bash) 훅이 (충돌난 git merge 는 종료 1이라 Failure 쪽) node gate.js conflict 로 부른다.
// 주기 브랜치의 합치기가 충돌로 멈춰 있으면 되돌린다. 기획이 손으로 푼 결과는 검증되지 않은 코드여서다.
// 그 밖에는(저장소가 아니거나 JSON 이 깨져도) 일반 Bash 명령을 방해하지 않게 아무것도 하지 않는다.
'use strict';

const fs = require('fs');
const { git, succeeds } = require('./common');

exports.conflict = () => {
  let cwd;
  try { cwd = JSON.parse(fs.readFileSync(0, 'utf8')).cwd; } catch { process.exit(0); }
  if (typeof cwd !== 'string' || !cwd) process.exit(0);
  if (!/^cycle-\d+$/.test(git(['symbolic-ref', '--short', '-q', 'HEAD'], cwd))) process.exit(0);
  if (!succeeds(['rev-parse', '-q', '--verify', 'MERGE_HEAD'], cwd) || !git(['ls-files', '-u'], cwd)) process.exit(0);
  process.stderr.write(succeeds(['merge', '--abort'], cwd)
    ? '충돌이 나서 합치기를 되돌렸습니다. 직접 풀지 말고, 같은 워커에게 주기 브랜치를 자기 브랜치에 합쳐 충돌을 풀게 한 뒤 다시 검증받으세요.\n'
    : '충돌이 났는데 합치기를 되돌리지 못했습니다. git merge --abort 하고, 같은 워커에게 주기 브랜치를 자기 브랜치에 합쳐 충돌을 풀게 한 뒤 다시 검증받으세요.\n');
  process.exit(2);
};
