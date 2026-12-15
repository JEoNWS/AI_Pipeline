// 게이트 공용: git 호출, 경로, 설정 읽기·검사, fail.
//
// 설정과 기록은 메인 작업 폴더 것을 쓴다. 워크트리 안의 사본은 그 워크트리의 워커가 고칠 수 있어서다.
// 경로는 모두 -z 로 받는다. 기본 출력은 한글 경로를 따옴표로 싸서 경로 비교가 빗나간다.
'use strict';

const fs = require('fs');
const path = require('path');
const { execFileSync, spawnSync } = require('child_process');

const raw = (args, cwd) => {
  try { return execFileSync('git', args, { cwd, encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'], maxBuffer: 1 << 30 }); } catch { return ''; }
};
const git = (args, cwd) => raw(args, cwd).trim();
const succeeds = (args, cwd) => spawnSync('git', args, { cwd, stdio: 'ignore' }).status === 0;
const readJSON = (file, dflt) => { try { return JSON.parse(fs.readFileSync(file, 'utf8')); } catch { return dflt; } };
// 합치기를 거부하면 git 은 MERGE_HEAD 를 남긴 채 멈춘다. 그때는(exports.abortFirst 를 채우면) 모든 거부 메시지 앞에 abort 를 붙인다.
const fail = (msg) => { process.stderr.write(`[게이트] ${exports.abortFirst}${msg}\n`); process.exit(1); };
const esc = (s) => s.replace(/[.+?^${}()|[\]\\]/g, '\\$&');
// 경로 앞부분이 같으면 그 아래. * 는 / 를 뺀 아무 글자.
const under = (file, pats) => (pats || []).some((p) => new RegExp('^' + esc(p).replace(/\*/g, '[^/]*')).test(file));

const top = git(['rev-parse', '--show-toplevel']) || process.cwd();
const common = path.resolve(top, git(['rev-parse', '--git-common-dir'], top));
const main = path.dirname(common);
// 통과한 트리마다 빈 파일 하나. 동시에 끝난 verifier 들이 서로의 기록을 덮어쓰지 않는다.
const recordDir = path.join(common, 'arch-verified');

// 설정을 읽고 검사한다. 잘못되면 막는다.
function config() {
  const cfgFile = path.join(main, '.claude', 'arch.json');
  const cfg = readJSON(cfgFile, null);
  if (!cfg || !['codePaths', 'testPaths', 'commands'].every((k) => Array.isArray(cfg[k])) || !cfg.codePaths.length) {
    fail(`${cfgFile} 의 codePaths·testPaths·commands 가 배열이 아니거나 codePaths 가 비어 있어 막았습니다.`);
  }
  return cfg;
}

const planOf = (rev, branch) => git(['show', `${rev}:docs/cycles/${branch}.md`], top);
// 승인 내용은 같은 줄에 있어야 한다. 틀의 빈 「사람 승인:」 칸은 승인이 아니다.
const approved = (plan) => /^사람 승인:[ \t]*\S/m.test(plan);

const agent = process.env.CLAUDECODE === '1';
const branch = git(['symbolic-ref', '--short', '-q', 'HEAD'], top);

Object.assign(exports, {
  abortFirst: '', raw, git, succeeds, fail, esc, under, top, main, recordDir, config, planOf, approved, agent, branch,
});
