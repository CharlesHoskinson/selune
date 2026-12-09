// Coverage check for openspec/changes/hearth-render-core.
// Usage: node checks/coverage_check.mjs <coverage.tsv> <source-tsv-dir> <requirements.json> <wave1 requirements.json> <proposal.md>
// Compares coverage.tsv with the source coverage TSVs of the owned crates as multisets of (crate, kind, name, source),
// and checks that every mapped_to value is an HRN id in requirements.json, an HRT id in the Wave 1 manifest,
// an EXC-HRN id in the proposal "Parity exceptions" table, or NOT-API:<reason>. Exit 0 only with no unmapped,
// no extra and no unknown rows.
import fs from 'node:fs';
import path from 'node:path';
const [covPath, srcDir, reqPath, hrtPath, propPath] = process.argv.slice(2);
const CRATES = ['bevy_render','bevy_extract','bevy_camera','bevy_window','bevy_core_pipeline','bevy_mesh','bevy_material','bevy_encase_derive','bevy_winit'];
const lines = p => fs.readFileSync(p, 'utf8').split('\n').filter(l => l.length > 0);
const src = new Map();
let srcRows = 0;
for (const c of CRATES) {
  const L = lines(path.join(srcDir, c + '.tsv'));
  if (L[0] !== 'kind\tname\tsource') throw new Error('unexpected header in ' + c + '.tsv');
  for (const l of L.slice(1)) { const k = c + '\t' + l; src.set(k, (src.get(k) || 0) + 1); srcRows++; }
}
const cov = lines(covPath);
if (cov[0] !== 'crate\tkind\tname\tsource\tmapped_to') throw new Error('unexpected coverage.tsv header');
const hrn = new Set(JSON.parse(fs.readFileSync(reqPath, 'utf8')).requirements.map(r => r.id));
const hrt = new Set(JSON.parse(fs.readFileSync(hrtPath, 'utf8')).requirements.map(r => r.id));
const prop = fs.readFileSync(propPath, 'utf8');
const exc = new Set([...prop.matchAll(/^\| (EXC-HRN-\d{3}) \|/gm)].map(m => m[1]));
const byKind = {}; const unknown = []; const extra = []; const empty = [];
const seen = new Map(src);
for (const l of cov.slice(1)) {
  const f = l.split('\t');
  if (f.length !== 5) { extra.push('bad column count: ' + l); continue; }
  const key = f.slice(0, 4).join('\t');
  const n = seen.get(key) || 0;
  if (n === 0) extra.push(key); else seen.set(key, n - 1);
  const m = f[4];
  let kind;
  if (!m) { empty.push(key); continue; }
  if (m.startsWith('NOT-API:')) kind = m.length > 8 ? 'NOT-API' : null;
  else if (/^HRN-\d{3}$/.test(m)) kind = hrn.has(m) ? 'HRN' : null;
  else if (/^HRT-\d{3}$/.test(m)) kind = hrt.has(m) ? 'HRT' : null;
  else if (/^EXC-HRN-\d{3}$/.test(m)) kind = exc.has(m) ? 'EXC-HRN' : null;
  if (!kind) { unknown.push(key + '\t' + m); continue; }
  byKind[kind] = (byKind[kind] || 0) + 1;
}
const unmapped = [];
for (const [k, n] of seen) for (let i = 0; i < n; i++) unmapped.push(k);
const out = { source_rows: srcRows, coverage_rows: cov.length - 1, unmapped: unmapped.length + empty.length, extra: extra.length, unknown_ids: unknown.length, by_kind: byKind, exception_ids: exc.size, requirement_ids: hrn.size,
  samples: { unmapped: unmapped.concat(empty).slice(0, 5), extra: extra.slice(0, 5), unknown: unknown.slice(0, 5) } };
console.log(JSON.stringify(out));
process.exit(out.unmapped === 0 && out.extra === 0 && out.unknown_ids === 0 ? 0 : 1);
