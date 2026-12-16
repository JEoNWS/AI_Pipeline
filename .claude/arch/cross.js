#!/usr/bin/env node
// 주기 끝 반박 하나를 다른 회사 모델로 돌린다: node .claude/arch/cross.js <프롬프트 파일>
// 종료 0 = 첫 줄 「모델: <이름>」 뒤에 답. 없음·로그인 안 됨·오류·빈 답·시간 초과는 다음 모델로, 다 그러면 종료 3.
'use strict';
const { spawn, spawnSync } = require('child_process');
const fs = require('fs');

if (!process.argv[2]) { console.error('사용: node .claude/arch/cross.js <프롬프트 파일>'); process.exit(2); }
const prompt = fs.readFileSync(process.argv[2]);
const ms = (Number(process.env.ARCH_CROSS_TIMEOUT) || 600) * 1000;
const win = process.platform === 'win32';

// 프롬프트는 stdin 으로 넘겨 인자 따옴표·길이 한도를 피한다. 답은 stdout 만 (codex exec 는 진행 기록을 stderr 로 낸다).
// 셸을 거쳐야 Windows 의 .cmd(npm 설치 gemini)도 찾는다. 명령 줄은 고정 문자열이라 셸에 남의 입력이 들어가지 않는다.
const models = [
  ['codex', 'codex exec -s read-only -'], // 반박은 읽기 전용: 쓰기 금지 샌드박스
  ['gemini', 'gemini -p "Answer the input above."'], // -p 비대화 모드는 쓰기 도구를 승인 없이 못 쓴다. stdin 이 -p 앞에 붙는다
];

function run(cmd) {
  return new Promise(resolve => {
    // Windows 밖에서는 새 프로세스 그룹으로 띄워 셸 아래 손자까지 한 번에 끈다
    const child = spawn(cmd, { shell: true, detached: !win, windowsHide: true, stdio: ['pipe', 'pipe', 'ignore'] });
    const out = [];
    const timer = setTimeout(() => {
      if (win) spawnSync('taskkill', ['/pid', String(child.pid), '/T', '/F'], { stdio: 'ignore' });
      else try { process.kill(-child.pid, 'SIGKILL'); } catch {}
      resolve(null);
    }, ms);
    child.stdout.on('data', d => out.push(d));
    child.stdin.on('error', () => {}); // 바로 끝난 자식에 쓰다 난 EPIPE 는 그 자식의 실패로 본다
    child.on('error', () => { clearTimeout(timer); resolve(null); });
    child.on('close', code => { clearTimeout(timer); resolve(code === 0 ? Buffer.concat(out).toString() : null); });
    child.stdin.end(prompt);
  });
}

(async () => {
  for (const [name, cmd] of models) {
    const answer = await run(cmd);
    if (answer && answer.trim()) { process.stdout.write(`모델: ${name}\n${answer}`); return; }
    console.error(`cross: ${name} 없음·실패·시간 초과`);
  }
  process.exitCode = 3;
})();
