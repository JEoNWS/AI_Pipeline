// main 거부. Claude Code 가 실행한 커밋(CLAUDECODE=1)이면 main·master 에서는 문서 커밋·합치기 커밋까지 모두 막는다.
'use strict';

const { fail, agent, branch } = require('./common');

exports.checkMain = () => {
  if (agent && /^(main|master)$/.test(branch)) fail('main 은 사람이 합칩니다. 보고하고 사람에게 맡기세요.');
};
