#!/usr/bin/env node
// Bridge gap map check for openspec/changes/hearth-bridge-ops.
// Usage: node gap_map_check.mjs <gap-map.tsv> <repo root>
// Parses every "Bridge gap" table in openspec/changes/hearth-*/design.md, then checks that each
// row has exactly one map row whose target is HBR ids from requirements.json or a ruled disposition.
import fs from "node:fs";
import path from "node:path";

const [mapPath, root] = process.argv.slice(2);
if (!mapPath || !root) { console.error("usage: gap_map_check.mjs <gap-map.tsv> <repo root>"); process.exit(2); }
const changesDir = path.join(root, "openspec/changes");
const DISPOSITIONS = new Set(["native-host", "webgpu-deferred", "canvas2d-dropped", "host-free", "v3-covered", "no-dependency", "bevy-parity-no-op", "by-design-exception", "exceeds-parity", "caller-owned"]);
const problems = [];
const cells = (line) => line.split("|").slice(1, -1).map((c) => c.trim());

// 1. Design rows, and "bridge gap" mentions outside those tables that name requirement ids.
const designRows = new Map();
const mentions = new Map();
const idRe = /(?<![A-Z-])(H[A-Z]{2})-(\d{3})(?:\.\.(H[A-Z]{2})-(\d{3}))?/g;
const expand = (text) => { const out = []; for (const m of text.matchAll(idRe)) { const hi = m[3] ? Number(m[4]) : Number(m[2]); for (let n = Number(m[2]); n <= hi; n++) out.push(`${m[1]}-${String(n).padStart(3, "0")}`); } return out; };
const hearthChanges = fs.readdirSync(changesDir).filter((d) => d.startsWith("hearth-") && d !== "hearth-bridge-ops").sort();
const hearthIds = {};
for (const ch of hearthChanges) {
  const req = JSON.parse(fs.readFileSync(path.join(changesDir, ch, "requirements.json"), "utf8"));
  hearthIds[ch] = new Set(req.requirements.map((r) => r.id));
  const designPath = path.join(changesDir, ch, "design.md");
  if (!fs.existsSync(designPath)) continue;
  const lines = fs.readFileSync(designPath, "utf8").split("\n");
  let inSection = false, level = 0, header = null;
  lines.forEach((line, i) => {
    const h = line.match(/^(#+) /);
    if (h) { if (/bridge gap/i.test(line)) { inSection = true; level = h[1].length; } else if (inSection && h[1].length <= level) inSection = false; header = null; return; }
    if (!inSection) {
      if (/bridge gap/i.test(line)) for (const id of expand(line)) if (hearthIds[ch].has(id)) mentions.set(ch + "\t" + id, i + 1);
      return;
    }
    if (!line.startsWith("|")) { header = null; return; }
    if (/^\|\s*-{3}/.test(line)) return;
    const c = cells(line);
    if (!header) { header = c; return; }
    if (c.length !== header.length) problems.push(`cells ${ch}/design.md:${i + 1} has ${c.length} cells, header has ${header.length}`);
    const key = ch + "\t" + c[0];
    if (designRows.has(key)) problems.push(`duplicate-key ${ch} ${c[0]}`);
    designRows.set(key, { ch, key: c[0], line: i + 1 });
  });
}

// 2. Manifest of this change and its spec Needed-by lines.
const hbrDir = path.join(changesDir, "hearth-bridge-ops");
const hbr = JSON.parse(fs.readFileSync(path.join(hbrDir, "requirements.json"), "utf8")).requirements;
const hbrIds = new Set(hbr.map((r) => r.id));
const neededBy = {};
for (const cap of fs.readdirSync(path.join(hbrDir, "specs"))) {
  const text = fs.readFileSync(path.join(hbrDir, "specs", cap, "spec.md"), "utf8");
  for (const m of text.matchAll(/^### Requirement: (HBR-\d{3}) [^\n]*\n[\s\S]*?^Needed by: ([^\n]*)$/gm)) {
    const ids = new Set();
    for (const part of m[2].replace(/\.$/, "").split(/,\s*/)) {
      const r = part.match(/^([A-Z]{3})-(\d{3})(?:\.\.[A-Z]{3}-(\d{3}))?$/);
      if (!r) problems.push(`bad-needed-by-entry ${m[1]} ${part}`);
      if (!r) continue;
      const hi = r[3] ? Number(r[3]) : Number(r[2]);
      for (let n = Number(r[2]); n <= hi; n++) ids.add(`${r[1]}-${String(n).padStart(3, "0")}`);
    }
    neededBy[m[1]] = ids;
  }
}

// 3. Map rows.
const mapLines = fs.readFileSync(mapPath, "utf8").split("\n").filter((l) => l.length > 0);
const head = mapLines.shift();
if (head !== "change\tkey\ttarget\thearth_ids\treason") problems.push("bad map header");
const seen = new Set();
const byKind = {};
const targeted = new Set();
let mapped = 0, extra = 0;
const coveredIds = new Set();
for (const line of mapLines) {
  const [ch, key, target, ids, reason] = line.split("\t");
  const k = ch + "\t" + key;
  if (seen.has(k)) problems.push(`duplicate-map ${ch} ${key}`);
  seen.add(k);
  const isMention = key.startsWith("mention:");
  if (isMention ? !mentions.has(ch + "\t" + key.slice(8)) : !designRows.has(k)) { extra++; problems.push(`extra ${ch} ${key}`); continue; }
  const idList = ids === "-" ? [] : ids.split(" ");
  for (const id of idList) if (!hearthIds[ch].has(id)) problems.push(`unknown-hearth-id ${ch} ${id}`);
  if (target.startsWith("HBR-")) {
    const ts = target.split(",");
    for (const t of ts) { if (!hbrIds.has(t)) problems.push(`unknown-hbr ${t} (${ch} ${key})`); targeted.add(t); }
    for (const id of idList) if (!ts.some((t) => neededBy[t] && neededBy[t].has(id))) problems.push(`needed-by-missing ${id} not in Needed by of ${target}`);
    byKind.hbr = (byKind.hbr || 0) + 1;
  } else if (DISPOSITIONS.has(target)) {
    if (!reason || reason === "-") problems.push(`disposition-without-reason ${ch} ${key}`);
    byKind[target] = (byKind[target] || 0) + 1;
  } else problems.push(`bad-target ${target} (${ch} ${key})`);
  if (!isMention) mapped++;
  for (const id of idList) coveredIds.add(ch + "\t" + id);
}
const unmappedMentions = [...mentions.keys()].filter((k) => !coveredIds.has(k));
for (const k of unmappedMentions) problems.push(`unmapped-mention ${k.replace("\t", " ")} (design.md:${mentions.get(k)})`);
const allHearth = new Set(Object.values(hearthIds).flatMap((s) => [...s]));
for (const [hid, ids] of Object.entries(neededBy)) for (const id of ids) if (!allHearth.has(id)) problems.push(`unknown-needed-by ${hid} ${id}`);
for (const id of hbrIds) if (!neededBy[id] || neededBy[id].size === 0) problems.push(`empty-needed-by ${id}`);
const unmapped = [...designRows.keys()].filter((k) => !seen.has(k));
for (const k of unmapped) problems.push(`unmapped ${k.replace("\t", " ")}`);
const untargeted = [...hbrIds].filter((id) => !targeted.has(id));
for (const id of untargeted) problems.push(`hbr-without-gap-row ${id}`);

// 4. Op names of the design op table must not reuse an ABI v3 name.
const v3 = JSON.parse(fs.readFileSync(path.join(root, "libs/jenevelle/wasm_bridge/glue/abi_v3_manifest.json"), "utf8"));
const v3Names = new Set(v3.operations.map((o) => o.name));
const design = fs.readFileSync(path.join(hbrDir, "design.md"), "utf8");
const opNames = [...design.matchAll(/^\| \`([a-z0-9_]+)\` \|.*\| HBR-\d{3} \|$/gm)].map((m) => m[1]);
const collisions = opNames.filter((n) => v3Names.has(n));
for (const n of collisions) problems.push(`v3-name-collision ${n}`);

console.log(JSON.stringify({ design_rows: designRows.size, map_rows: mapLines.length, mapped, unmapped: unmapped.length, extra, mention_ids: mentions.size, unmapped_mentions: unmappedMentions.length, by_kind: byKind, hbr_ids: hbrIds.size, hbr_without_gap_row: untargeted.length, op_rows: opNames.length, v3_collisions: collisions.length, problems: problems.length }));
for (const p of problems) console.log("PROBLEM " + p);
process.exit(problems.length ? 1 : 0);
