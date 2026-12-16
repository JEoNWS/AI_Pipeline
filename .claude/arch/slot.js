// AI 개발 아키텍쳐 5판: 워크트리 슬롯.
//
//   node .claude/arch/slot.js <번호> <새 브랜치> <기준>   → 슬롯 경로 한 줄.
//
// 슬롯은 메인 작업 폴더의 .claude/worktrees/slot-<번호>. 워크트리 안에서 불러도 같은 자리다.
// 없으면 git worktree add, 있으면 그 안에서 <기준>으로부터 <새 브랜치>로 바꾼다.
// 무시된 파일(Unity Library/ 등 빌드 캐시)은 그대로 남긴다. 이전 브랜치는 지우지 않는다.
// 커밋 안 된 변경(추적 안 되는 새 파일 포함, 무시된 파일 제외)이 있으면 거부한다.
'use strict';

const { execFileSync } = require('child_process');
const fs = require('fs');
const path = require('path');

const [n, branch, base] = process.argv.slice(2);
const fail = (msg, code = 1) => { process.stderr.write(`slot: ${msg}\n`); process.exit(code); };
if (!/^\d+$/.test(n || '') || !branch || !base || branch[0] === '-' || base[0] === '-') {
  fail('쓰는 법: node .claude/arch/slot.js <번호> <새 브랜치> <기준>', 2);
}
const git = (args, cwd) => execFileSync('git', args, { cwd, encoding: 'utf8', stdio: ['ignore', 'pipe', 'inherit'] }).trim();

// 공용 .git 의 부모 = 메인 작업 폴더.
const common = git(['rev-parse', '--path-format=absolute', '--git-common-dir']);
const main = path.dirname(common);
const slot = `${main}/.claude/worktrees/slot-${n}`;

// 메인 폴더 git status 에 슬롯이 보이지 않게.
const exclude = path.join(common, 'info', 'exclude');
const lines = fs.existsSync(exclude) ? fs.readFileSync(exclude, 'utf8') : '';
if (!lines.split(/\r?\n/).includes('/.claude/worktrees/')) {
  fs.mkdirSync(path.dirname(exclude), { recursive: true });
  fs.appendFileSync(exclude, `${lines && !lines.endsWith('\n') ? '\n' : ''}/.claude/worktrees/\n`);
}

try {
  if (!fs.existsSync(slot)) {
    git(['worktree', 'add', '-q', '-b', branch, slot, base], main);
  } else {
    // .git 이 없는 폴더에서 git 을 부르면 메인 폴더 저장소를 건드리게 된다.
    if (!fs.existsSync(path.join(slot, '.git'))) fail(`${slot} 은 워크트리가 아닙니다.`);
    if (git(['status', '--porcelain'], slot)) fail(`${slot} 에 커밋 안 된 변경이 있어 다시 쓰지 않습니다.`);
    git(['switch', '-q', '-c', branch, base], slot);
  }
} catch (e) {
  fail(`git 이 실패했습니다 (${e.status}).`);
}
process.stdout.write(`${slot}\n`);
