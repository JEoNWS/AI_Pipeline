// 게이트 공용: git 호출, 경로, 설정 읽기·검사, fail.
//
// 설정은 메인 작업 폴더 것을 쓴다. 워크트리 안의 사본은 그 워크트리의 워커가 고칠 수 있어서다.
// 경로는 모두 -z 로 받는다. 기본 출력은 한글 경로를 따옴표로 싸서 경로 비교가 빗나간다.
'use strict';

const fs = require('fs');
const path = require('path');
const { execFileSync } = require('child_process');

const raw = (args, cwd) => {
  try { return execFileSync('git', args, { cwd, encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'], maxBuffer: 1 << 30 }); } catch { return ''; }
};
const git = (args, cwd) => raw(args, cwd).trim();
const readJSON = (file, dflt) => { try { return JSON.parse(fs.readFileSync(file, 'utf8')); } catch { return dflt; } };
const fail = (msg) => { process.stderr.write(`[게이트] ${msg}\n`); process.exit(1); };
const esc = (s) => s.replace(/[.+?^${}()|[\]\\]/g, '\\$&');
// 경로 앞부분이 같으면 그 아래. * 는 / 를 뺀 아무 글자.
const under = (file, pats) => (pats || []).some((p) => new RegExp('^' + esc(p).replace(/\*/g, '[^/]*')).test(file));

const top = git(['rev-parse', '--show-toplevel']) || process.cwd();
const main = path.dirname(path.resolve(top, git(['rev-parse', '--git-common-dir'], top)));

// 설정을 읽고 검사한다. 잘못되면 막는다.
function config() {
  const cfgFile = path.join(main, '.claude', 'arch.json');
  const cfg = readJSON(cfgFile, null);
  if (!cfg || !['codePaths', 'testPaths', 'commands'].every((k) => Array.isArray(cfg[k])) || !cfg.codePaths.length) {
    fail(`${cfgFile} 의 codePaths·testPaths·commands 가 배열이 아니거나 codePaths 가 비어 있어 막았습니다.`);
  }
  return cfg;
}

const agent = process.env.CLAUDECODE === '1';
const branch = git(['symbolic-ref', '--short', '-q', 'HEAD'], top);

Object.assign(exports, { raw, fail, under, top, config, agent, branch });
