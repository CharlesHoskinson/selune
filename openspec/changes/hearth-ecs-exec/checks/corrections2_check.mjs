#!/usr/bin/env node
// Row check for openspec/changes/hearth-ecs-exec/corrections2.tsv (W4-HEB-PASS2).
// Usage: node checks/corrections2_check.mjs <change-dir> [corrections2.tsv]
// Requires exactly one row per requirements.json id, valid enum values, and notes of 1..200 characters.
// Exit 0 only when short = 0, extra = 0, duplicate = 0 and bad = 0.
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
const [changeDir, tsvArg] = process.argv.slice(2);
if (!changeDir) { console.error('usage: corrections2_check.mjs <change-dir> [corrections2.tsv]'); process.exit(2); }
const tsv = tsvArg || join(changeDir, 'corrections2.tsv');
const ids = JSON.parse(readFileSync(join(changeDir, 'requirements.json'), 'utf8')).requirements.map((r) => r.id);
const want = new Set(ids);
const lines = readFileSync(tsv, 'utf8').split('\n').filter((l) => l.length > 0);
if (lines[0] !== 'id\tbefore\tchange\truling\tnote') { console.error('bad header'); process.exit(2); }
const BEFORE = new Set(['correct', 'partial', 'wrong', 'new']);
const CHANGE = new Set(['statement', 'scenario', 'citation', 'split', 'new', 'ruling']);
const RULING = /^(-|Q\d+[a-z]?(-rule)?(\/[A-Z0-9-]+)?)$/;
const seen = new Map();
const bad = [];
let extra = 0; const extras = [];
const counts = { correct: 0, partial: 0, wrong: 0, new: 0 };
for (const l of lines.slice(1)) {
  const f = l.split('\t');
  const [id, before, change, ruling, note] = f;
  if (f.length !== 5) { bad.push(id + ' columns=' + f.length); continue; }
  if (!want.has(id)) { extra++; extras.push(id); continue; }
  seen.set(id, (seen.get(id) || 0) + 1);
  if (!BEFORE.has(before)) bad.push(id + ' before=' + before); else counts[before]++;
  const parts = change.split(',');
  if (!(change === 'none' || parts.every((p) => CHANGE.has(p)))) bad.push(id + ' change=' + change);
  if (new Set(parts).size !== parts.length) bad.push(id + ' change repeats');
  if ((before === 'new') !== parts.includes('new')) bad.push(id + ' new mismatch');
  if (!RULING.test(ruling)) bad.push(id + ' ruling=' + ruling);
  if ([...note].length > 200 || note.length === 0) bad.push(id + ' note length=' + [...note].length);
}
const missing = ids.filter((i) => !seen.has(i));
const duplicate = [...seen].filter(([, n]) => n > 1).map(([i]) => i);
console.log('requirements=' + ids.length + ' rows=' + (lines.length - 1) + ' short=' + missing.length + ' extra=' + extra + ' duplicate=' + duplicate.length + ' bad=' + bad.length + ' before_correct=' + counts.correct + ' before_partial=' + counts.partial + ' before_wrong=' + counts.wrong + ' new=' + counts.new);
if (missing.length) console.log('missing: ' + missing.slice(0, 10).join(' '));
if (extras.length) console.log('extra: ' + extras.slice(0, 10).join(' '));
if (duplicate.length) console.log('duplicate: ' + duplicate.slice(0, 10).join(' '));
if (bad.length) console.log('bad: ' + bad.slice(0, 10).join('; '));
process.exit(missing.length === 0 && extra === 0 && duplicate.length === 0 && bad.length === 0 ? 0 : 1);
