// install.sh 가 쓰는 도우미. JSON 병합과 CLAUDE.md 구간 바꾸기를 한다.
//
//   node install-helpers.js merge-hooks <묶음 settings.json> <대상 settings.json>
//   node install-helpers.js merge-deny <묶음 permissions.json> <대상 settings.json>
//   node install-helpers.js merge-config <대상 arch.json> <버전> <기본 arch.json> [덧붙일 arch.json ...]
//   node install-helpers.js block <대상 CLAUDE.md> <구간 파일> <시작 표시> <끝 표시> [이 표시 뒤에 넣기]
'use strict';

const fs = require('fs');

function readJson(p, fallback) {
  if (!fs.existsSync(p)) return fallback;
  const text = fs.readFileSync(p, 'utf8').replace(/^﻿/, '');
  try {
    return JSON.parse(text);
  } catch (e) {
    console.error(`  ! ${p} 가 올바른 JSON이 아닙니다 (${e.message}). 건너뜁니다.`);
    process.exit(2);
  }
}

function writeJson(p, obj) {
  fs.writeFileSync(p, `${JSON.stringify(obj, null, 2)}\n`);
}

const isObj = (v) => v && typeof v === 'object' && !Array.isArray(v);

// 대상에 없는 키만 더한다 (프로젝트가 정한 값은 그대로).
function addMissing(dest, src) {
  for (const [k, v] of Object.entries(src)) {
    if (!(k in dest)) dest[k] = JSON.parse(JSON.stringify(v));
    else if (isObj(dest[k]) && isObj(v)) addMissing(dest[k], v);
  }
  return dest;
}

// 덧붙임 값으로 덮는다 (새로 만들 때만 쓴다).
function overlay(dest, src) {
  for (const [k, v] of Object.entries(src)) {
    if (isObj(dest[k]) && isObj(v)) overlay(dest[k], v);
    else dest[k] = JSON.parse(JSON.stringify(v));
  }
  return dest;
}

function mergeHooks(srcPath, destPath) {
  const src = readJson(srcPath, {});
  const dest = readJson(destPath, {});
  dest.hooks = dest.hooks || {};
  for (const [event, entries] of Object.entries(src.hooks || {})) {
    const existing = (dest.hooks[event] = dest.hooks[event] || []);
    for (const entry of entries) {
      const cmds = new Set((entry.hooks || []).map((h) => h.command).filter(Boolean));
      const same = existing.find((e) => (e.hooks || []).some((h) => cmds.has(h.command)));
      if (same) {
        same.matcher = entry.matcher; // 같은 훅이면 묶음의 matcher 로 맞춘다
      } else {
        existing.push(entry);
      }
    }
  }
  writeJson(destPath, dest);
}

// permissions.deny 에 묶음의 줄을 더한다 (프로젝트가 넣은 줄과 다른 permissions 키는 그대로).
function mergeDeny(srcPath, destPath) {
  const src = readJson(srcPath, {});
  const dest = readJson(destPath, {});
  const want = (src.permissions && src.permissions.deny) || [];
  dest.permissions = dest.permissions || {};
  const deny = Array.isArray(dest.permissions.deny) ? dest.permissions.deny : [];
  for (const rule of want) if (!deny.includes(rule)) deny.push(rule);
  dest.permissions.deny = deny;
  writeJson(destPath, dest);
}

function mergeConfig(destPath, version, basePath, ...overlays) {
  const isNew = !fs.existsSync(destPath);
  let cfg;
  if (isNew) {
    cfg = readJson(basePath, {});
    for (const o of overlays) overlay(cfg, readJson(o, {}));
  } else {
    cfg = readJson(destPath, {});
    const defaults = readJson(basePath, {});
    for (const o of overlays) overlay(defaults, readJson(o, {}));
    addMissing(cfg, defaults);
  }
  cfg.installed = { version };
  writeJson(destPath, cfg);
  console.log(isNew ? 'created' : 'merged');
}

function block(destPath, blockPath, start, end, after) {
  const body = fs.readFileSync(blockPath, 'utf8').replace(/\s+$/, '');
  let text = fs.existsSync(destPath) ? fs.readFileSync(destPath, 'utf8') : '';
  const s = text.indexOf(start);
  const e = text.indexOf(end);
  if (s !== -1 && e !== -1 && e > s) {
    const lineStart = text.lastIndexOf('\n', s) + 1;
    const lineEnd = text.indexOf('\n', e);
    text = text.slice(0, lineStart) + body + (lineEnd === -1 ? '\n' : text.slice(lineEnd));
    fs.writeFileSync(destPath, text);
    console.log('replaced');
    return;
  }
  if (after) {
    const a = text.indexOf(after);
    if (a !== -1) {
      const lineEnd = text.indexOf('\n', a);
      const at = lineEnd === -1 ? text.length : lineEnd + 1;
      text = `${text.slice(0, at)}\n${body}\n${text.slice(at)}`;
      fs.writeFileSync(destPath, text);
      console.log('inserted');
      return;
    }
  }
  text = `${text.replace(/\s+$/, '')}${text.trim() ? '\n\n' : ''}${body}\n`;
  fs.writeFileSync(destPath, text);
  console.log('appended');
}

const [cmd, ...args] = process.argv.slice(2);
if (cmd === 'merge-hooks') mergeHooks(...args);
else if (cmd === 'merge-deny') mergeDeny(...args);
else if (cmd === 'merge-config') mergeConfig(...args);
else if (cmd === 'block') block(...args);
else {
  console.error(`알 수 없는 명령: ${cmd}`);
  process.exit(1);
}
