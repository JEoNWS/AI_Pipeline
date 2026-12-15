// 판정 기록. Claude Code SubagentStop 훅 (verifier) 이 node gate.js record 로 부른다.
// 보고 첫 줄이 「판정 통과 · 대상 <브랜치>」면 그 브랜치 끝 커밋의 트리를 기록한다.
'use strict';

const fs = require('fs');
const path = require('path');
const { git, main, recordDir } = require('./common');

exports.record = () => {
  let input = {};
  try { input = JSON.parse(fs.readFileSync(0, 'utf8')); } catch { /* 입력이 없으면 기록할 것도 없다 */ }
  const text = String(input.last_assistant_message || '').trim() || lastReport(input.agent_transcript_path);
  // 브랜치 이름은 고치지 않는다. 줄 앞의 #·>·공백과, 표지 둘레의 ** 나 백틱만 허용한다.
  const line = (text.split(/\r?\n/).find((l) => l.trim()) || '').replace(/^[#>\s]+/, '');
  const d = '(?:\\*\\*|`)?';
  const m = new RegExp(`^${d}판정${d}\\s*${d}통과${d}\\s*·\\s*${d}대상${d}\\s+${d}([^\\s\`*]+)(.*)$`).exec(line);
  if (!m || /(불통과|못|실패|지적|보류)/.test(m[2])) process.exit(0);
  const tree = git(['rev-parse', '-q', '--verify', `${m[1]}^{tree}`], main);
  if (!tree) process.exit(0);
  fs.mkdirSync(recordDir, { recursive: true });
  fs.writeFileSync(path.join(recordDir, tree), '');
  process.exit(0);
};

// 보고가 SubagentHandback 도구로 오면 last_assistant_message 가 비어 있다. 그때는 서브에이전트 기록에서 마지막 보고를 찾는다.
function lastReport(file) {
  let found = '';
  let text = '';
  try { text = fs.readFileSync(file, 'utf8'); } catch { return ''; }
  for (const row of text.split('\n')) {
    let entry;
    try { entry = JSON.parse(row); } catch { continue; }
    const content = entry && entry.type === 'assistant' && entry.message && entry.message.content;
    for (const b of Array.isArray(content) ? content : []) {
      if (b.type === 'tool_use' && b.name === 'SubagentHandback' && b.input && b.input.message) found = b.input.message;
      else if (b.type === 'text' && b.text && b.text.trim()) found = b.text;
    }
  }
  return String(found).trim();
}
