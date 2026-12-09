#!/usr/bin/env node
// Coverage check for openspec/changes/hearth-ecs-exec (W2-02-ECS-EXEC).
// Usage: node checks/coverage_check.mjs <coverage.tsv> <coverage-source-dir> <change-dir> <wave1-requirements.json>
// Compares coverage.tsv with the generated source TSVs as a multiset of (crate, kind, name, source) rows,
// restricted to the owned crates (bevy_ecs only under the owned paths), and checks every mapped_to target.
// Exit 0 only when unmapped = 0, extra = 0 and unknown = 0.
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
const [covPath, srcDir, changeDir, hrtPath] = process.argv.slice(2);
if (!hrtPath) { console.error('usage: coverage_check.mjs <coverage.tsv> <source-dir> <change-dir> <wave1-requirements.json>'); process.exit(2); }
const CRATES = ['bevy_ecs', 'bevy_app', 'bevy_state', 'bevy_time', 'bevy_tasks'];
const ECS_OWNED = ['src/query', 'src/system', 'src/schedule', 'src/change_detection', 'src/observer', 'src/event', 'src/message', 'src/intern.rs', 'src/label.rs', 'src/error', 'src/batching.rs', 'src/never.rs', 'src/world/command_queue.rs', 'src/world/deferred_world.rs'].map((p) => 'crates/bevy_ecs/' + p);
const owned = (crate, source) => crate !== 'bevy_ecs' || ECS_OWNED.some((p) => source.startsWith(p + '/') || source.startsWith(p + ':'));
const lines = (p) => readFileSync(p, 'utf8').split('\n').filter((l) => l.length > 0);
const want = new Map();
let sourceRows = 0;
for (const crate of CRATES) {
  for (const l of lines(join(srcDir, crate + '.tsv')).slice(1)) {
    const [kind, name, source] = l.split('\t');
    if (!owned(crate, source)) continue;
    const key = [crate, kind, name, source].join('\t');
    want.set(key, (want.get(key) || 0) + 1);
    sourceRows++;
  }
}
const heb = new Set(JSON.parse(readFileSync(join(changeDir, 'requirements.json'), 'utf8')).requirements.map((r) => r.id));
const hrt = new Set(JSON.parse(readFileSync(hrtPath, 'utf8')).requirements.map((r) => r.id));
const exc = new Set([...readFileSync(join(changeDir, 'proposal.md'), 'utf8').matchAll(/^\| (EXC-HEB-\d{3}) \|/gm)].map((m) => m[1]));
const have = new Map();
const byKind = { HEB: 0, HRT: 0, 'NOT-API': 0, EXC: 0 };
const unknown = [];
const blank = [];
const cov = lines(covPath);
if (cov[0] !== 'crate\tkind\tname\tsource\tmapped_to') { console.error('bad header'); process.exit(2); }
for (const l of cov.slice(1)) {
  const [crate, kind, name, source, mapped] = l.split('\t');
  const key = [crate, kind, name, source].join('\t');
  if (!mapped) { blank.push(key); continue; }
  have.set(key, (have.get(key) || 0) + 1);
  if (/^HEB-\d{3}$/.test(mapped)) { byKind.HEB++; if (!heb.has(mapped)) unknown.push(mapped + ' ' + key); }
  else if (/^HRT-\d{3}$/.test(mapped)) { byKind.HRT++; if (!hrt.has(mapped)) unknown.push(mapped + ' ' + key); }
  else if (/^NOT-API:\S/.test(mapped)) { byKind['NOT-API']++; }
  else if (/^EXC-HEB-\d{3}$/.test(mapped)) { byKind.EXC++; if (!exc.has(mapped)) unknown.push(mapped + ' ' + key); }
  else unknown.push(mapped + ' ' + key);
}
let unmapped = blank.length; const missing = [];
for (const [k, n] of want) { const d = n - (have.get(k) || 0); if (d > 0) { unmapped += d; missing.push(k); } }
let extra = 0; const extras = [];
for (const [k, n] of have) { const d = n - (want.get(k) || 0); if (d > 0) { extra += d; extras.push(k); } }
const result = { source_rows: sourceRows, coverage_rows: cov.length - 1, unmapped, extra, unknown: unknown.length, by_kind: byKind, missing: missing.slice(0, 10), extras: extras.slice(0, 10), unknown_ids: unknown.slice(0, 10) };
console.log(JSON.stringify(result));
process.exit(unmapped === 0 && extra === 0 && unknown.length === 0 ? 0 : 1);
