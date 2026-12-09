#!/usr/bin/env node
// Coverage check for openspec/changes/hearth-tooling.
// Usage: node checks/coverage_check.mjs <coverage.tsv> <change-dir> <source-tsv-dir> <hrt-requirements.json> <crate>...
// Reports source rows with no mapping, mapping rows with no source row, mapped ids that resolve to nothing,
// and the count per mapped_to kind. Exit 0 only when every count of problems is 0.
import { readFileSync } from 'node:fs';
const [covPath, changeDir, srcDir, hrtPath, ...crates] = process.argv.slice(2);
const parse = (p) => readFileSync(p, 'utf8').split('\n').filter((l) => l.trim() !== '').slice(1).map((l) => l.split('\t'));
const key = (crate, kind, name, source) => [crate, kind, name, source].join('\t');
const src = new Map();
for (const c of crates) for (const [kind, name, source] of parse(srcDir + '/' + c + '.tsv')) { const k = key(c, kind, name, source); src.set(k, (src.get(k) || 0) + 1); }
const cov = parse(covPath);
const reqIds = new Set(JSON.parse(readFileSync(changeDir + '/requirements.json', 'utf8')).requirements.map((r) => r.id));
const hrtIds = new Set(JSON.parse(readFileSync(hrtPath, 'utf8')).requirements.map((r) => r.id));
const proposal = readFileSync(changeDir + '/proposal.md', 'utf8');
const excIds = new Set([...proposal.matchAll(/^\| (EXC-HXT-\d{3}) \|/gm)].map((m) => m[1]));
const seen = new Map();
let extra = 0, unknown = 0, empty = 0;
const byKind = { requirement: 0, hrt: 0, not_api: 0, exception: 0 };
const problems = [];
for (const [crate, kind, name, source, mapped] of cov) {
  const k = key(crate, kind, name, source);
  seen.set(k, (seen.get(k) || 0) + 1);
  if (!src.has(k) || seen.get(k) > src.get(k)) { extra++; problems.push('extra ' + k); }
  if (!mapped) { empty++; problems.push('empty ' + k); continue; }
  if (mapped.startsWith('NOT-API:')) { if (mapped.length > 8) byKind.not_api++; else { unknown++; problems.push('not-api without reason ' + k); } }
  else if (/^HXT-\d{3}$/.test(mapped)) { if (reqIds.has(mapped)) byKind.requirement++; else { unknown++; problems.push('unknown ' + mapped); } }
  else if (/^HRT-\d{3}$/.test(mapped)) { if (hrtIds.has(mapped)) byKind.hrt++; else { unknown++; problems.push('unknown ' + mapped); } }
  else if (/^EXC-HXT-\d{3}$/.test(mapped)) { if (excIds.has(mapped)) byKind.exception++; else { unknown++; problems.push('unknown ' + mapped); } }
  else { unknown++; problems.push('bad id ' + mapped); }
}
let unmapped = 0;
for (const [k, n] of src) { const m = seen.get(k) || 0; if (m < n) { unmapped += n - m; problems.push('unmapped ' + k); } }
const sourceRows = [...src.values()].reduce((a, b) => a + b, 0);
console.log(JSON.stringify({ source_rows: sourceRows, coverage_rows: cov.length, unmapped: unmapped + empty, extra, unknown_ids: unknown, by_kind: byKind, exceptions_in_table: excIds.size }));
for (const p of problems.slice(0, 20)) console.log('PROBLEM ' + p);
process.exit(unmapped + empty + extra + unknown === 0 ? 0 : 1);
