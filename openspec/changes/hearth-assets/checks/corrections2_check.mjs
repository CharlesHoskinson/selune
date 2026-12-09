#!/usr/bin/env node
// Row check for openspec/changes/hearth-assets/corrections2.tsv (second correction pass).
// Usage: node checks/corrections2_check.mjs <corrections2.tsv> <change-dir>
// Compares the ids in corrections2.tsv with the requirement headings of every specs/*/spec.md.
// Reports missing, extra and duplicate ids, bad column values, and the short count. Exit 0 only when all are 0.
import { readFileSync, readdirSync } from 'node:fs';
const [tsvPath, changeDir] = process.argv.slice(2);
const HEADER = 'id\tbefore\tchange\truling\tnote';
const heads = new Set();
for (const cap of readdirSync(changeDir + '/specs')) {
  for (const m of readFileSync(changeDir + '/specs/' + cap + '/spec.md', 'utf8').matchAll(/^### Requirement: (HAS-\d{3}) /gm)) heads.add(m[1]);
}
const lines = readFileSync(tsvPath, 'utf8').split('\n').filter((l) => l.trim() !== '');
const header = lines.shift();
const verdict = new Set(['correct', 'partial', 'wrong', 'new']);
const changeKinds = new Set(['none', 'statement', 'scenario', 'citation', 'split', 'new', 'ruling']);
const seen = new Map();
const bad = [];
for (const l of lines) {
  const c = l.split('\t');
  if (c.length !== 5) { bad.push('columns ' + c[0]); continue; }
  const [id, before, change, ruling, note] = c;
  seen.set(id, (seen.get(id) || 0) + 1);
  if (!verdict.has(before)) bad.push('before ' + id);
  const kinds = change.split(',');
  if (!kinds.every((k) => changeKinds.has(k)) || (kinds.includes('none') && kinds.length > 1)) bad.push('change ' + id);
  if ((before === 'new') !== kinds.includes('new')) bad.push('new-mismatch ' + id);
  if (!/^(-|Q[0-9][A-Za-z0-9/-]*)$/.test(ruling)) bad.push('ruling ' + id);
  if (note.length > 200) bad.push('note-length ' + id);
}
const missing = [...heads].filter((id) => !seen.has(id));
const extra = [...seen.keys()].filter((id) => !heads.has(id));
const dup = [...seen].filter(([, n]) => n > 1).map(([id]) => id);
const short = heads.size - (lines.length - extra.length - dup.reduce((a, id) => a + seen.get(id) - 1, 0));
console.log(JSON.stringify({ header_ok: header === HEADER, headings: heads.size, rows: lines.length, missing: missing.length, extra: extra.length, duplicate: dup.length, bad: bad.length, short }));
for (const p of [...missing.map((x) => 'missing ' + x), ...extra.map((x) => 'extra ' + x), ...dup.map((x) => 'duplicate ' + x), ...bad].slice(0, 20)) console.log('PROBLEM ' + p);
process.exit(header === HEADER && missing.length + extra.length + dup.length + bad.length === 0 ? 0 : 1);
