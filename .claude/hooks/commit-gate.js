// 커밋 게이트 — git pre-commit 훅이 부른다 (AI 개발 아키텍쳐 3판 4.3.4, 부록 F)
//
// 스테이지한 파일 중 하나라도 설정의 gate.paths 아래에 있으면 gate.commands 를 순서대로 돌린다.
// 하나라도 실패하면 커밋하지 않는다. 문서만 바뀐 커밋은 건너뛴다.
// 설정: 메인 작업 폴더의 .claude/arch.json (워크트리의 사본은 워커가 고칠 수 있어 뒤로 미룬다).
// 장치가 사라지면 막는다: 설정을 못 읽거나, 코드·데이터가 바뀌었는데 gate.commands 가 비었으면 커밋하지 않는다.
// 게이트 없이 가기로 했으면 gate.paths 를 비운다 (그러면 어떤 커밋도 게이트를 돌지 않는다).
// 주기 끝 보고(docs/tickets/cycle-NN.md)를 처음 더하는 커밋은 judgment-sources.js 로 원본 블록을 확인한다 (게이트 경로와 상관없이).
// 한계: 스테이지한 내용이 아니라 작업 폴더 전체를 빌드·테스트한다. 커밋에 안 들어가는 코드·데이터 변경이 있으면 경고한다.
'use strict';

const fs = require('fs');
const path = require('path');
const { execFileSync, spawnSync } = require('child_process');

function git(args) {
  return execFileSync('git', args, { encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'] }).trim();
}

const top = git(['rev-parse', '--show-toplevel']);
const commonRoot = path.resolve(top, git(['rev-parse', '--git-common-dir']), '..');

function readConfig() {
  for (const root of [commonRoot, top]) {
    try {
      return JSON.parse(fs.readFileSync(path.join(root, '.claude', 'arch.json'), 'utf8'));
    } catch { /* 다음 후보 */ }
  }
  return null;
}

const cfg = readConfig();
if (!cfg || !cfg.gate) {
  process.stderr.write('[커밋 게이트] .claude/arch.json 의 gate 를 읽지 못해 커밋을 막았습니다. '
    + '설정 파일이 지워졌거나 깨졌습니다. 묶음을 다시 설치하거나(install.sh) /arch-setup 으로 채우세요.\n');
  process.exit(1);
}

const paths = Array.isArray(cfg.gate.paths) ? cfg.gate.paths : [];
const commands = Array.isArray(cfg.gate.commands) ? cfg.gate.commands : [];

const staged = git(['diff', '--cached', '--name-only', '--diff-filter=ACMRD']).split(/\r?\n/).filter(Boolean);

if (staged.some((f) => /^docs\/tickets\/cycle-[^/]+\.md$/.test(f))) {
  const sources = [commonRoot, top].map((r) => path.join(r, '.claude', 'hooks', 'judgment-sources.js')).find((f) => fs.existsSync(f));
  if (!sources) {
    process.stderr.write('[커밋 게이트] .claude/hooks/judgment-sources.js 가 없어 주기 보고 커밋을 막았습니다. 묶음을 다시 설치하세요(install.sh).\n');
    process.exit(1);
  }
  const r = spawnSync(process.execPath, [sources, 'check-staged'], { cwd: top, stdio: ['ignore', process.stderr, process.stderr] });
  if (r.status !== 0) process.exit(1);
}
const hit = staged.find((f) => paths.some((p) => f === p.replace(/\/$/, '') || f.startsWith(p.endsWith('/') ? p : `${p}/`)));
if (!hit) process.exit(0);

if (commands.length === 0) {
  process.stderr.write(`[커밋 게이트] ${hit} 등 코드·데이터가 바뀌었는데 gate.commands 가 비어 있어 커밋을 막았습니다. `
    + '/arch-setup 으로 .claude/arch.json 을 채우세요. 게이트 없이 가기로 했으면 gate.paths 를 비우세요.\n');
  process.exit(1);
}

process.stderr.write(`[커밋 게이트] ${hit} 등 코드·데이터 변경 → 게이트 ${commands.length}개 실행\n`);

// 게이트는 작업 폴더 전체로 돈다. 이 커밋에 안 들어가는 변경이 있으면 결과가 커밋과 다를 수 있으니 알린다.
const loose = git(['status', '--porcelain', '--untracked-files=all']).split(/\r?\n/)
  .filter((l) => l.length > 3 && l[1] !== ' ')
  .map((l) => l.slice(3))
  .filter((f) => paths.some((p) => f === p.replace(/\/$/, '') || f.startsWith(p.endsWith('/') ? p : `${p}/`)));
if (loose.length) {
  process.stderr.write(`[커밋 게이트] 주의: 이 커밋에 안 들어가는 코드·데이터 변경 ${loose.length}개가 작업 폴더에 있어 게이트 결과에 섞입니다 `
    + `(${loose.slice(0, 5).join(', ')}${loose.length > 5 ? ', …' : ''}). 다른 티켓의 변경이면 치운 뒤 다시 커밋하세요.\n`);
}
for (const c of commands) {
  process.stderr.write(`[커밋 게이트] $ ${c}\n`);
  const r = spawnSync(c, { cwd: top, shell: true, stdio: ['ignore', process.stderr, process.stderr] });
  if (r.status !== 0) {
    process.stderr.write(`[커밋 게이트] 실패 (종료 코드 ${r.status}) → 커밋하지 않았습니다. `
      + '테스트나 기준을 약하게 고쳐 통과시키지 말고, 원인을 고치거나 그 티켓을 미뤄 두고 보고하세요.\n');
    process.exit(1);
  }
}
process.stderr.write('[커밋 게이트] 통과\n');
process.exit(0);
