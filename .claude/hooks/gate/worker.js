// 승인 전 작업 금지. Claude Code 가 실행한 커밋이면, 주기 브랜치가 아닌 브랜치의 보호 경로 커밋은
// 가장 가까운 주기 브랜치에서 그 승인 뒤에 갈라졌어야 한다.
'use strict';

const { raw, git, succeeds, fail, top, planOf, approved, agent } = require('./common');

const isAncestor = (a, b) => !!a && !!b && succeeds(['merge-base', '--is-ancestor', a, b], top);

exports.checkWorker = () => {
  if (agent && !fromApprovedCycle()) {
    fail('구조가 사람에게 승인된 주기 브랜치에서 갈라진 워커만 코드를 커밋할 수 있습니다. '
      + '사람 승인 줄을 주기 브랜치에 커밋한 뒤 그 브랜치에서 워커를 다시 시작하세요.');
  }
};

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
