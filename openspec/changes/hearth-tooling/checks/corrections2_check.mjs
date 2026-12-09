#!/usr/bin/env node
// Checks corrections2.tsv of openspec/changes/hearth-tooling against requirements.json.
// Usage: node checks/corrections2_check.mjs <corrections2.tsv> <requirements.json>
// Reports rows missing (short), extra, duplicate and malformed rows. Exit 0 only when every count is 0.
import { readFileSync } from 'node:fs';
const [tsvPath, reqPath] = process.argv.slice(2);
const ids = JSON.parse(readFileSync(reqPath, 'utf8')).requirements.map((r) => r.id);
const lines = readFileSync(tsvPath, 'utf8').split('\n').filter((l) => l.trim() !== '');
const header = lines[0];
const problems = [];
if (header !== 'id\tbefore\tchange\truling\tnote') problems.push('bad header');
const seen = new Map();
let bad = 0;
const changes = new Set(['none', 'statement', 'scenario', 'citation', 'split', 'new', 'ruling']);
for (const l of lines.slice(1)) {
  const f = l.split('\t');
  if (f.length !== 5) { bad++; problems.push('columns ' + f[0]); continue; }
  const [id, before, change, ruling, note] = f;
  seen.set(id, (seen.get(id) || 0) + 1);
  if (!['correct', 'partial', 'wrong', 'new'].includes(before)) { bad++; problems.push('before ' + id); }
  const cs = change.split(',');
  if (!cs.every((c) => changes.has(c)) || (cs.includes('none') && cs.length > 1)) { bad++; problems.push('change ' + id); }
  if (!/^(-|Q[0-9][A-Za-z0-9/-]*)$/.test(ruling)) { bad++; problems.push('ruling ' + id); }
  if (note.length === 0 || note.length > 200) { bad++; problems.push('note length ' + id + ' ' + note.length); }
}
const idSet = new Set(ids);
const short = ids.filter((i) => !seen.has(i)).length;
const extra = [...seen.keys()].filter((i) => !idSet.has(i)).length;
const dup = [...seen.values()].filter((n) => n > 1).length;
for (const i of ids) if (!seen.has(i)) problems.push('missing ' + i);
console.log(JSON.stringify({ requirements: ids.length, rows: lines.length - 1, short, extra, duplicate: dup, malformed: bad + (header.startsWith('id\t') ? 0 : 1) }));
for (const p of problems.slice(0, 20)) console.log('PROBLEM ' + p);
process.exit(short + extra + dup + bad + problems.filter((p) => p === 'bad header').length === 0 ? 0 : 1);
