#!/usr/bin/env node
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import crypto from "node:crypto";
import { fileURLToPath, pathToFileURL } from "node:url";

const SKILLS_ROOT = path.dirname(fileURLToPath(import.meta.url));

export const EVIDENCE_VOCABULARY = new Set([
  "proved",
  "passed",
  "failed",
  "disproved",
  "counterexample",
  "timeout",
  "unknown",
  "unsupported",
  "cancelled",
  "tool-error"
]);

export const EXPECTED_16_SKILLS = [
  "anim-director",
  "anim-principles",
  "anim-spacing-curves",
  "anim-blocking-to-polish",
  "anim-locomotion",
  "anim-secondary-physics",
  "anim-camera-cinematography",
  "anim-lighting-lookdev",
  "rig-and-skin",
  "mocap-cleanup-retarget",
  "facial-lipsync",
  "voxel-stylized-anim",
  "vfx-particles-tsl",
  "blender-pipeline",
  "web-runtime-capture",
  "moonbit-webgpu-engine"
];

const REVIEW_STAGES = ["BlockingApproved", "SplineApproved", "PolishApproved"];
const DISALLOWED_ATTRIBUTION_RE = new RegExp(
  "\\bCo-Authored-" + "By:\\s*(" + ["Cla" + "ude", "G" + "PT", "Gem" + "ini", "Anthr" + "opic", "Open" + "AI", "Cop" + "ilot"].join("|") + ")",
  "i",
);

function sha256File(absPath) {
  return crypto.createHash("sha256").update(fs.readFileSync(absPath)).digest("hex");
}

function listFilesRec(dir, base = dir) {
  const out = [];
  if (!fs.existsSync(dir)) return out;
  for (const ent of fs.readdirSync(dir, { withFileTypes: true })) {
    const full = path.join(dir, ent.name);
    if (ent.isDirectory()) out.push(...listFilesRec(full, base));
    else out.push(path.relative(base, full).replaceAll("\\", "/"));
  }
  return out.sort();
}

export function parseFrontmatter(markdown) {
  const match = markdown.match(/^---\r?\n([\s\S]*?)\r?\n---\r?\n?/);
  if (!match) {
    return { ok: false, error: { field: "frontmatter", message: "Missing YAML frontmatter delimited by ---" } };
  }
  const block = match[1];
  const fields = {};
  let currentKey = null;
  for (const rawLine of block.split(/\r?\n/)) {
    if (!rawLine.trim() || rawLine.trim().startsWith("#")) continue;
    const kv = rawLine.match(/^([A-Za-z0-9_-]+)\s*:\s*(.*)$/);
    if (kv) {
      currentKey = kv[1];
      let val = kv[2].trim();
      if ((val.startsWith('"') && val.endsWith('"')) || (val.startsWith("'") && val.endsWith("'"))) {
        val = val.slice(1, -1);
      }
      fields[currentKey] = val;
    } else if (currentKey && /^\s+/.test(rawLine)) {
      fields[currentKey] = `${fields[currentKey]} ${rawLine.trim()}`.trim();
    } else {
      return { ok: false, error: { field: "frontmatter", message: `Malformed YAML frontmatter line: ${rawLine}` } };
    }
  }
  return { ok: true, fields, body: markdown.slice(match[0].length) };
}

function extractRelativeMarkdownLinks(markdown) {
  const links = [];
  const re = /\[[^\]]*\]\(([^)\s]+)(?:\s+"[^"]*")?\)/g;
  let m;
  while ((m = re.exec(markdown)) !== null) {
    const rawTarget = m[1];
    if (/^(https?:|mailto:|#)/i.test(rawTarget)) continue;
    const cleanTarget = rawTarget.split("#")[0].split("?")[0];
    if (cleanTarget.length > 0) links.push(cleanTarget);
  }
  return links;
}

export function validatePackageDir(pkgDir, expectedDirName, catalogEntry = null) {
  const errors = [];
  const resolvedPkgRoot = path.resolve(pkgDir);

  if (!fs.existsSync(resolvedPkgRoot) || !fs.statSync(resolvedPkgRoot).isDirectory()) {
    return {
      verdict: "failed",
      skill_name: expectedDirName,
      errors: [{ field: "package_dir", path: expectedDirName, message: "Package directory does not exist" }]
    };
  }

  const allFiles = listFilesRec(resolvedPkgRoot);
  for (const rel of allFiles) {
    if (rel.endsWith(".py")) {
      errors.push({
        field: "files",
        path: rel,
        code: "WD-PY-001",
        message: `Disallowed Python file inside skill package: ${rel}`
      });
    }
    const content = fs.readFileSync(path.join(resolvedPkgRoot, rel), "utf8");
    if (DISALLOWED_ATTRIBUTION_RE.test(content)) {
      errors.push({
        field: "attribution",
        path: rel,
        message: `Disallowed AI attribution token found in ${rel}`
      });
    }
  }

  const skillMdPath = path.join(resolvedPkgRoot, "SKILL.md");
  if (!fs.existsSync(skillMdPath)) {
    errors.push({ field: "SKILL.md", path: "SKILL.md", message: "Missing required SKILL.md entry file" });
    return { verdict: "failed", skill_name: expectedDirName, errors };
  }

  const skillMdRaw = fs.readFileSync(skillMdPath, "utf8");
  const fm = parseFrontmatter(skillMdRaw);
  if (!fm.ok) {
    errors.push({ field: fm.error.field, path: "SKILL.md", message: fm.error.message });
  } else {
    const name = fm.fields.name;
    const desc = fm.fields.description;
    if (!name || typeof name !== "string") {
      errors.push({ field: "frontmatter.name", path: "SKILL.md", message: "Missing frontmatter.name" });
    } else {
      if (!/^[a-z0-9]+(-[a-z0-9]+)*$/.test(name)) {
        errors.push({ field: "frontmatter.name", path: "SKILL.md", message: `Invalid kebab-case skill name: ${name}` });
      }
      if (name !== expectedDirName) {
        errors.push({
          field: "frontmatter.name",
          path: "SKILL.md",
          message: `Mismatched folder (${expectedDirName}) and frontmatter.name (${name})`
        });
      }
    }
    if (!desc || typeof desc !== "string" || desc.trim().length < 16) {
      errors.push({
        field: "frontmatter.description",
        path: "SKILL.md",
        message: "Missing or overly short frontmatter.description"
      });
    }
  }

  // Validate all Markdown links stay inside package root and resolve to real files
  const mdFiles = allFiles.filter((f) => f.endsWith(".md"));
  const referencedInSkillMd = new Set();

  for (const mdRel of mdFiles) {
    const mdAbs = path.join(resolvedPkgRoot, mdRel);
    const mdDir = path.dirname(mdAbs);
    const links = extractRelativeMarkdownLinks(fs.readFileSync(mdAbs, "utf8"));
    for (const target of links) {
      const resolvedTarget = path.resolve(mdDir, target);
      const relFromPkg = path.relative(resolvedPkgRoot, resolvedTarget).replaceAll("\\", "/");
      if (relFromPkg.startsWith("..") || path.isAbsolute(relFromPkg)) {
        errors.push({
          field: "local_reference",
          path: target,
          source: mdRel,
          message: `Reference escapes package root boundary: ${target}`
        });
        continue;
      }
      if (!fs.existsSync(resolvedTarget) || !fs.statSync(resolvedTarget).isFile()) {
        errors.push({
          field: "local_reference",
          path: target,
          source: mdRel,
          message: `Broken local reference target: ${target}`
        });
        continue;
      }
      if (mdRel === "SKILL.md") referencedInSkillMd.add(relFromPkg);
    }
  }

  // Check criteria.json, declared script, declared fixture, and zero orphan files
  const criteriaRel = "references/criteria.json";
  const criteriaAbs = path.join(resolvedPkgRoot, criteriaRel);
  if (!fs.existsSync(criteriaAbs)) {
    errors.push({ field: "references.criteria", path: criteriaRel, message: "Missing references/criteria.json" });
  } else {
    try {
      const crit = JSON.parse(fs.readFileSync(criteriaAbs, "utf8"));
      if (crit.skill_name !== expectedDirName) {
        errors.push({
          field: "criteria.skill_name",
          path: criteriaRel,
          message: `criteria.skill_name (${crit.skill_name}) != folder (${expectedDirName})`
        });
      }
      if (!crit.script || !fs.existsSync(path.join(resolvedPkgRoot, crit.script))) {
        errors.push({
          field: "criteria.script",
          path: crit.script || "scripts/check.mjs",
          message: `Missing declared check script: ${crit.script || "unset"}`
        });
      }
      if (!crit.fixture || !fs.existsSync(path.join(resolvedPkgRoot, crit.fixture))) {
        errors.push({
          field: "criteria.fixture",
          path: crit.fixture || "assets/fixture.json",
          message: `Missing declared fixture file: ${crit.fixture || "unset"}`
        });
      }
      if (!Array.isArray(crit.checks) || crit.checks.length === 0) {
        errors.push({ field: "criteria.checks", path: criteriaRel, message: "No technique checks declared" });
      } else {
        for (const chk of crit.checks) {
          if (!chk.criterion_id || !chk.metric || !chk.unit || !chk.operator || chk.threshold === undefined) {
            errors.push({
              field: "criteria.checks",
              path: criteriaRel,
              message: `Incomplete criterion record: ${JSON.stringify(chk)}`
            });
          }
        }
      }
    } catch (err) {
      errors.push({ field: "references.criteria", path: criteriaRel, message: `Invalid JSON: ${err.message}` });
    }
  }

  for (const rel of allFiles) {
    if (rel === "SKILL.md" || rel.endsWith(".py")) continue;
    if (!referencedInSkillMd.has(rel)) {
      errors.push({
        field: "orphan_file",
        path: rel,
        message: `Unreferenced package file not linked from SKILL.md: ${rel}`
      });
    }
  }

  // Verify pinned digests if catalogEntry is provided
  if (catalogEntry && catalogEntry.files) {
    for (const [rel, expectedPin] of Object.entries(catalogEntry.files)) {
      const abs = path.join(resolvedPkgRoot, rel);
      if (!fs.existsSync(abs)) {
        errors.push({ field: "catalog.files", path: rel, message: `Pinned file missing: ${rel}` });
        continue;
      }
      const actualPin = `sha256:${sha256File(abs)}`;
      if (actualPin !== expectedPin) {
        errors.push({
          field: "catalog.digest",
          path: rel,
          message: `Digest mismatch for ${rel}: expected ${expectedPin}, got ${actualPin}`
        });
      }
    }
  }

  return {
    verdict: errors.length === 0 ? "passed" : "failed",
    skill_name: expectedDirName,
    file_count: allFiles.length,
    errors
  };
}

export function resolveShotRoute(shotBrief, catalog) {
  const decl = shotBrief?.task_declaration;
  if (!decl || typeof decl.primary_goal !== "string" || decl.primary_goal.trim().length === 0) {
    return {
      verdict: "failed",
      refusal_code: "MISSING_TASK_DECLARATION",
      message: "Shot brief lacks task_declaration.primary_goal"
    };
  }

  const routeTable = catalog.route_table;
  const goal = decl.primary_goal;
  let primarySkill = null;
  const supporting = [];

  if (Object.prototype.hasOwnProperty.call(routeTable.primary_routes, goal)) {
    const entry = routeTable.primary_routes[goal];
    primarySkill = entry.primary_skill;
    for (const s of entry.default_supporting || []) {
      if (s !== primarySkill && !supporting.includes(s)) supporting.push(s);
    }
  } else {
    // Fallback lookup across intent tags; refuse if 0 matches or multiple unranked/tied candidates
    const candidateMap = new Map();
    for (const tag of decl.intent_tags || []) {
      const hits = routeTable.tag_routes[tag] || [];
      for (const h of hits) {
        if (!candidateMap.has(h.skill)) candidateMap.set(h.skill, h.rank);
      }
    }
    const candidates = [...candidateMap.entries()].sort((a, b) => a[1] - b[1]);
    if (candidates.length === 0) {
      return {
        verdict: "failed",
        refusal_code: "UNKNOWN_ROUTE_TRIGGER",
        trigger: goal,
        message: `Unknown route trigger "${goal}" with no matching primary or tag route.`
      };
    }
    const bestRank = candidates[0][1];
    const tiedTop = candidates.filter((c) => c[1] === bestRank).map((c) => c[0]).sort();
    if (tiedTop.length > 1) {
      return {
        verdict: "failed",
        refusal_code: "AMBIGUOUS_PRIMARY_ROUTE",
        trigger: goal,
        ambiguous_candidates: tiedTop,
        message: `Trigger "${goal}" resolves ambiguously to multiple unranked primary skills: ${tiedTop.join(", ")}`
      };
    }
    primarySkill = tiedTop[0];
  }

  for (const constraint of decl.constraints || []) {
    const mapped = routeTable.constraint_routes[constraint];
    if (!mapped) {
      return {
        verdict: "failed",
        refusal_code: "UNKNOWN_CONSTRAINT_ROUTE",
        constraint,
        message: `Unknown constraint route: ${constraint}`
      };
    }
    if (mapped !== primarySkill && !supporting.includes(mapped)) {
      supporting.push(mapped);
    }
  }

  return {
    verdict: "passed",
    shot_id: shotBrief.shot_id,
    scene_revision: shotBrief.scene_revision,
    clip_id: shotBrief.clip_id,
    primary_skill: primarySkill,
    supporting_skills: supporting,
    skill_chain: [primarySkill, ...supporting]
  };
}

export function resolveOptionalProvider(providerId, catalog) {
  const profiles = catalog.optional_providers?.profiles || {};
  const profile = profiles[providerId];

  if (!profile) {
    return {
      verdict: "unsupported",
      provider_id: providerId,
      provider_status: "unavailable",
      refused: true,
      refusal_code: "PROVIDER_NOT_CONFIGURED",
      local_workflow_available: true,
      local_fallback_skill: "rig-and-skin",
      message: `Optional provider "${providerId}" has no configured profile; refusing route while keeping local workflow available.`
    };
  }

  if (!profile.enabled || !profile.adapter_profile) {
    return {
      verdict: "unsupported",
      provider_id: providerId,
      provider_status: "unavailable",
      refused: true,
      refusal_code: "PROVIDER_ADAPTER_UNAVAILABLE",
      local_workflow_available: true,
      local_fallback_skill: profile.local_fallback_skill,
      message: profile.unavailable_reason || `Optional provider "${providerId}" lacks an enabled adapter profile.`
    };
  }

  const fixtureAbs = path.join(SKILLS_ROOT, profile.fixture_path);
  if (!fs.existsSync(fixtureAbs)) {
    return {
      verdict: "failed",
      provider_id: providerId,
      provider_status: "error",
      refused: true,
      refusal_code: "PROVIDER_FIXTURE_MISSING",
      message: `Enabled provider fixture missing at ${profile.fixture_path}`
    };
  }

  const fixture = JSON.parse(fs.readFileSync(fixtureAbs, "utf8"));
  const schemaOk =
    fixture.schema_version === catalog.optional_providers.interchange_schema &&
    fixture.source_provider_id === providerId &&
    fixture.coordinate_system === "gltf-y-up-meters" &&
    fixture.sample_rate &&
    Number.isInteger(fixture.sample_rate.num) &&
    Number.isInteger(fixture.sample_rate.den) &&
    fixture.sample_rate.den > 0 &&
    Array.isArray(fixture.joints) &&
    Array.isArray(fixture.tracks) &&
    fixture.normalization_checks?.finite_values_only === true &&
    fixture.normalization_checks?.quaternions_unit_length === true &&
    fixture.normalization_checks?.root_motion_extracted_once === true;

  if (!schemaOk) {
    return {
      verdict: "failed",
      provider_id: providerId,
      provider_status: "invalid-interchange",
      refused: true,
      refusal_code: "INTERCHANGE_SCHEMA_VIOLATION",
      message: `Provider fixture failed normalized interchange schema validation.`
    };
  }

  return {
    verdict: "passed",
    provider_id: providerId,
    provider_status: "available",
    refused: false,
    adapter_profile: profile.adapter_profile,
    schema: fixture.schema_version,
    fixture_id: fixture.fixture_id,
    provenance_tag: fixture.provenance_tag,
    local_workflow_available: true,
    fixture
  };
}

export function auditWorkflowEvidence(workflowDoc) {
  const violations = [];
  const rate = workflowDoc?.sample_rate;
  const durationSec = rate && rate.den > 0 ? (workflowDoc.frame_count * rate.den) / rate.num : 0;
  if (Math.abs(durationSec - 10.0) > 1e-9) {
    violations.push({
      refusal_code: "INVALID_SHOT_DURATION",
      message: `Expected pinned 10-second shot duration, measured ${durationSec} s.`
    });
  }

  const receipt = workflowDoc?.workflow_receipt;
  if (!receipt) {
    return { verdict: "failed", violations: [{ refusal_code: "MISSING_RECEIPT", message: "Missing workflow_receipt" }] };
  }

  if (!EVIDENCE_VOCABULARY.has(receipt.verdict)) {
    violations.push({
      refusal_code: "INVALID_VERDICT_VOCABULARY",
      message: `Receipt verdict "${receipt.verdict}" is outside the exact 10-value vocabulary.`
    });
  }

  if (typeof receipt.fixture_scope !== "string" || receipt.fixture_scope.trim().length === 0) {
    violations.push({
      refusal_code: "MISSING_FIXTURE_SCOPE",
      message: "Workflow receipt must carry an explicit non-empty fixture_scope."
    });
  }

  // Empirical L0 workflow evidence MUST NOT claim proved or ungrounded proof credits
  const hasExternalProofClaims = Array.isArray(receipt.proof_claims) && receipt.proof_claims.length > 0;
  if (
    receipt.verdict === "proved" ||
    receipt.evidence_tier === "L3" ||
    hasExternalProofClaims
  ) {
    violations.push({
      refusal_code: "UNGROUNDED_PROOF_CLAIM",
      message: "Empirical animation workflow evidence cannot claim 'proved', L3 tier, or unrun MARS/Lean proof credit."
    });
  }

  for (const tc of workflowDoc.technical_checks || []) {
    if (!EVIDENCE_VOCABULARY.has(tc.verdict)) {
      violations.push({
        refusal_code: "INVALID_VERDICT_VOCABULARY",
        message: `Technical check ${tc.check_id} has invalid verdict "${tc.verdict}".`
      });
    }
  }

  const trace = workflowDoc.stage_trace || [];
  const expectedTraceDigest = `sha256:${crypto.createHash("sha256").update(JSON.stringify(trace)).digest("hex")}`;
  if (receipt.trace_digest !== expectedTraceDigest) {
    violations.push({
      refusal_code: "TRACE_DIGEST_MISMATCH",
      message: `Receipt trace_digest (${receipt.trace_digest}) != actual trace digest (${expectedTraceDigest}).`
    });
  }

  const traceInterventions = [];
  const traceApprovals = [];
  const humanActorRe = /^human:[a-z0-9._-]+$/;

  for (const ev of trace) {
    if (!REVIEW_STAGES.includes(ev.stage) || !humanActorRe.test(ev.actor_id || "")) {
      violations.push({
        refusal_code: "UNATTRIBUTED_INTERVENTION",
        event_id: ev.event_id,
        message: `Event ${ev.event_id} lacks valid stage (${ev.stage}) or human actor (${ev.actor_id}).`
      });
    }
    if (ev.kind === "human-approval") {
      traceApprovals.push(ev);
    } else if (ev.kind === "authored-correction" || ev.kind === "manual-repair") {
      traceInterventions.push(ev);
    }
  }

  const recIntIds = new Set((receipt.recorded_interventions || []).map((x) => x.event_id));
  for (const ev of traceInterventions) {
    if (!recIntIds.has(ev.event_id)) {
      violations.push({
        refusal_code: "OMITTED_INTERVENTION",
        event_id: ev.event_id,
        stage: ev.stage,
        kind: ev.kind,
        message: `Trace ${ev.kind} event ${ev.event_id} at stage ${ev.stage} was omitted from workflow_receipt.`
      });
    }
  }

  const recApprIds = new Set((receipt.recorded_approvals || []).map((x) => x.event_id));
  for (const ev of traceApprovals) {
    if (!recApprIds.has(ev.event_id)) {
      violations.push({
        refusal_code: "OMITTED_APPROVAL",
        event_id: ev.event_id,
        stage: ev.stage,
        message: `Trace human approval ${ev.event_id} at stage ${ev.stage} was omitted from workflow_receipt.`
      });
    }
  }

  for (const stage of REVIEW_STAGES) {
    if (!traceApprovals.some((a) => a.stage === stage)) {
      violations.push({
        refusal_code: "MISSING_STAGE_APPROVAL",
        stage,
        message: `Required stage approval missing for ${stage}.`
      });
    }
  }

  if (receipt.intervention_count !== traceInterventions.length) {
    violations.push({
      refusal_code: "INTERVENTION_COUNT_MISMATCH",
      message: `Receipt intervention_count (${receipt.intervention_count}) != trace interventions (${traceInterventions.length}).`
    });
  }

  return {
    verdict: violations.length === 0 ? "passed" : "failed",
    shot_id: workflowDoc.shot_id,
    fixture_scope: receipt.fixture_scope,
    evidence_tier: receipt.evidence_tier,
    approvals_verified: traceApprovals.length,
    interventions_verified: traceInterventions.length,
    intervention_ceiling_candidate: receipt.intervention_ceiling_candidate,
    violations
  };
}

function loadCatalog() {
  return JSON.parse(fs.readFileSync(path.join(SKILLS_ROOT, "catalog.json"), "utf8"));
}

function copyDirSync(src, dst) {
  fs.mkdirSync(dst, { recursive: true });
  for (const ent of fs.readdirSync(src, { withFileTypes: true })) {
    const s = path.join(src, ent.name);
    const d = path.join(dst, ent.name);
    if (ent.isDirectory()) copyDirSync(s, d);
    else fs.copyFileSync(s, d);
  }
}

async function runSWB4101(catalog) {
  const allRootFiles = listFilesRec(SKILLS_ROOT);
  const pyFiles = allRootFiles.filter((f) => f.endsWith(".py"));
  const catalogNames = catalog.skills.map((s) => s.name);
  const exactSetMatch =
    catalogNames.length === 16 &&
    EXPECTED_16_SKILLS.every((n) => catalogNames.includes(n));

  const packageResults = [];
  for (const entry of catalog.skills) {
    packageResults.push(validatePackageDir(path.join(SKILLS_ROOT, entry.name), entry.name, entry));
  }
  const all16Pass = pyFiles.length === 0 && exactSetMatch && packageResults.every((r) => r.verdict === "passed");

  // Negative controls in isolated temp directory (cleaned up unconditionally)
  const negControls = [];
  const tmpBase = fs.mkdtempSync(path.join(os.tmpdir(), "jenevelle-v4-swb4-101-"));
  try {
    const srcPkg = path.join(SKILLS_ROOT, "anim-locomotion");

    // Neg 1: mismatched folder and frontmatter name
    {
      const d = path.join(tmpBase, "neg-mismatch");
      copyDirSync(srcPkg, d);
      const mdPath = path.join(d, "SKILL.md");
      fs.writeFileSync(mdPath, fs.readFileSync(mdPath, "utf8").replace("name: anim-locomotion", "name: wrong-skill-name"), "utf8");
      const res = validatePackageDir(d, "anim-locomotion");
      const caught = res.verdict === "failed" && res.errors.some((e) => e.field === "frontmatter.name");
      negControls.push({ id: "neg-mismatched-name", verdict: caught ? "passed" : "failed", rejected_errors: res.errors });
    }

    // Neg 2: missing frontmatter
    {
      const d = path.join(tmpBase, "neg-no-fm");
      copyDirSync(srcPkg, d);
      fs.writeFileSync(path.join(d, "SKILL.md"), "# No Frontmatter\nBody text.\n", "utf8");
      const res = validatePackageDir(d, "anim-locomotion");
      const caught = res.verdict === "failed" && res.errors.some((e) => e.field === "frontmatter");
      negControls.push({ id: "neg-missing-frontmatter", verdict: caught ? "passed" : "failed", rejected_errors: res.errors });
    }

    // Neg 3: missing declared script
    {
      const d = path.join(tmpBase, "neg-missing-script");
      copyDirSync(srcPkg, d);
      fs.unlinkSync(path.join(d, "scripts", "check.mjs"));
      const res = validatePackageDir(d, "anim-locomotion");
      const caught =
        res.verdict === "failed" &&
        res.errors.some((e) => e.path === "scripts/check.mjs" && (e.field === "criteria.script" || e.field === "local_reference"));
      negControls.push({ id: "neg-missing-script", verdict: caught ? "passed" : "failed", rejected_errors: res.errors });
    }

    // Neg 4: broken local reference
    {
      const d = path.join(tmpBase, "neg-broken-ref");
      copyDirSync(srcPkg, d);
      const mdPath = path.join(d, "SKILL.md");
      fs.appendFileSync(mdPath, "\n- [broken](references/nonexistent.md)\n", "utf8");
      const res = validatePackageDir(d, "anim-locomotion");
      const caught = res.verdict === "failed" && res.errors.some((e) => e.field === "local_reference" && e.path === "references/nonexistent.md");
      negControls.push({ id: "neg-broken-local-ref", verdict: caught ? "passed" : "failed", rejected_errors: res.errors });
    }

    // Neg 5: boundary escape reference
    {
      const d = path.join(tmpBase, "neg-escape-ref");
      copyDirSync(srcPkg, d);
      const mdPath = path.join(d, "SKILL.md");
      fs.appendFileSync(mdPath, "\n- [escape](../catalog.json)\n", "utf8");
      const res = validatePackageDir(d, "anim-locomotion");
      const caught = res.verdict === "failed" && res.errors.some((e) => e.field === "local_reference" && e.path === "../catalog.json");
      negControls.push({ id: "neg-path-escape-ref", verdict: caught ? "passed" : "failed", rejected_errors: res.errors });
    }

    // Neg 6: disallowed Python file
    {
      const d = path.join(tmpBase, "neg-python");
      copyDirSync(srcPkg, d);
      fs.writeFileSync(path.join(d, "scripts", "illegal_helper.py"), "print('disallowed')\n", "utf8");
      const res = validatePackageDir(d, "anim-locomotion");
      const caught = res.verdict === "failed" && res.errors.some((e) => e.code === "WD-PY-001" && e.path === "scripts/illegal_helper.py");
      negControls.push({ id: "neg-disallowed-python", verdict: caught ? "passed" : "failed", rejected_errors: res.errors });
    }
  } finally {
    fs.rmSync(tmpBase, { recursive: true, force: true });
  }

  const allNegPass = negControls.every((n) => n.verdict === "passed");
  return {
    requirement: "SWB4-101",
    verdict: all16Pass && allNegPass ? "passed" : "failed",
    positive: {
      verdict: all16Pass ? "passed" : "failed",
      python_files_found: pyFiles.length,
      exact_16_skills: exactSetMatch,
      packages_passed: packageResults.filter((r) => r.verdict === "passed").length,
      packages_total: packageResults.length,
      failing_packages: packageResults.filter((r) => r.verdict !== "passed")
    },
    negative_controls: negControls
  };
}

async function runSWB4102(catalog) {
  const briefPath = path.join(SKILLS_ROOT, "fixtures", "shot-brief-01.json");
  const briefSha = sha256File(briefPath);
  const pinnedSha = catalog.fixtures["shot-brief-01"]?.sha256;
  const brief = JSON.parse(fs.readFileSync(briefPath, "utf8"));

  const resolved = resolveShotRoute(brief, catalog);
  const expectedPrimary = "anim-locomotion";
  const expectedSupporting = [
    "anim-director",
    "anim-camera-cinematography",
    "anim-spacing-curves",
    "anim-blocking-to-polish",
    "blender-pipeline",
    "web-runtime-capture"
  ];
  const exactRouteMatch =
    resolved.verdict === "passed" &&
    briefSha === pinnedSha &&
    resolved.primary_skill === expectedPrimary &&
    JSON.stringify(resolved.supporting_skills) === JSON.stringify(expectedSupporting);

  // Also verify every one of the 16 primary triggers routes uniquely to its skill
  let all16PrimaryTriggersOk = true;
  for (const s of catalog.skills) {
    const trig = s.routing.primary_triggers[0];
    const r = resolveShotRoute(
      { shot_id: `probe-${s.name}`, scene_revision: "rev-0001", clip_id: "walk_cycle_01", task_declaration: { primary_goal: trig, constraints: [], intent_tags: [] } },
      catalog
    );
    if (r.verdict !== "passed" || r.primary_skill !== s.name) all16PrimaryTriggersOk = false;
  }

  const negDoc = JSON.parse(fs.readFileSync(path.join(SKILLS_ROOT, "fixtures", "route-negative-controls.json"), "utf8"));
  const negControls = [];
  for (const tc of negDoc.cases) {
    const r = resolveShotRoute(tc.shot_brief, catalog);
    let caught = r.verdict === "failed" && r.refusal_code === tc.expected_refusal_code;
    if (tc.expected_candidates) {
      caught = caught && JSON.stringify(r.ambiguous_candidates) === JSON.stringify(tc.expected_candidates);
    }
    negControls.push({
      id: tc.case_id,
      verdict: caught ? "passed" : "failed",
      router_response: r
    });
  }

  const posOk = exactRouteMatch && all16PrimaryTriggersOk;
  const negOk = negControls.every((n) => n.verdict === "passed");
  return {
    requirement: "SWB4-102",
    verdict: posOk && negOk ? "passed" : "failed",
    positive: {
      verdict: posOk ? "passed" : "failed",
      shot_brief_sha256: briefSha,
      shot_brief_pin_match: briefSha === pinnedSha,
      all_16_primary_triggers_unique: all16PrimaryTriggersOk,
      resolved_route: resolved
    },
    negative_controls: negControls
  };
}

async function runSWB4103(catalog) {
  const positiveReports = [];
  const negativeReports = [];

  for (const s of catalog.skills) {
    const scriptUrl = pathToFileURL(path.join(SKILLS_ROOT, s.script_path)).href;
    const mod = await import(scriptUrl);
    const criteria = mod.loadCriteria();
    const loaded = mod.loadFixture();

    const posRep = mod.runCheck(loaded.data.positive, criteria, {
      path: `${s.name}/${loaded.fixturePath}`,
      digest: loaded.digest,
      case: "positive"
    });
    const posShapeOk =
      posRep.verdict === "passed" &&
      EVIDENCE_VOCABULARY.has(posRep.verdict) &&
      typeof posRep.review_artifact === "string" &&
      Array.isArray(posRep.results) &&
      posRep.results.length > 0 &&
      posRep.results.every(
        (r) =>
          typeof r.criterion_id === "string" &&
          r.input_ref &&
          typeof r.metric === "string" &&
          typeof r.unit === "string" &&
          r.verdict === "passed"
      );
    positiveReports.push({
      skill: s.name,
      verdict: posShapeOk ? "passed" : "failed",
      criteria_checked: posRep.results.length,
      review_artifact: posRep.review_artifact
    });

    const negRep = mod.runCheck(loaded.data.negative_control, criteria, {
      path: `${s.name}/${loaded.fixturePath}`,
      digest: loaded.digest,
      case: "negative_control"
    });
    let negCaught =
      negRep.verdict === "failed" &&
      Array.isArray(negRep.trace) &&
      negRep.trace.length > 0 &&
      negRep.results.some((r) => r.verdict === "failed");

    // Explicit spec.md SWB4-103 negative control check for anim-spacing-curves pose reduction tolerance
    if (s.name === "anim-spacing-curves") {
      const c2 = negRep.results.find((r) => r.criterion_id === "CRIT-SPACE-02");
      negCaught =
        negCaught &&
        Boolean(c2 && c2.verdict === "failed" && c2.measured_value > c2.threshold && c2.triggering_frames.length > 0);
    }

    negativeReports.push({
      skill: s.name,
      id: `neg-${s.name}`,
      verdict: negCaught ? "passed" : "failed",
      detected_failures: negRep.trace.map((t) => ({
        criterion_id: t.criterion_id,
        metric: t.metric,
        measured_value: t.measured_value,
        threshold: t.threshold,
        triggering_frames: t.triggering_frames
      }))
    });
  }

  const allPos = positiveReports.length === 16 && positiveReports.every((r) => r.verdict === "passed");
  const allNeg = negativeReports.length === 16 && negativeReports.every((r) => r.verdict === "passed");

  return {
    requirement: "SWB4-103",
    verdict: allPos && allNeg ? "passed" : "failed",
    positive: {
      verdict: allPos ? "passed" : "failed",
      skills_checked: positiveReports.length,
      reports: positiveReports
    },
    negative_controls: negativeReports
  };
}

async function runSWB4104(catalog) {
  // Positive control: enabled provider stub with normalized interchange fixture
  const posRes = resolveOptionalProvider("local-normalized-mocap-stub", catalog);
  const posOk =
    posRes.verdict === "passed" &&
    posRes.provider_status === "available" &&
    posRes.schema === "jenevelle-v4-interchange-clip/1.0.0" &&
    posRes.refused === false;

  // Negative control 1: rigging service cited without configured adapter profile
  const neg1 = resolveOptionalProvider("external-cloud-autorig-v1", catalog);
  // Confirm local fallback skill still runs cleanly!
  const rigMod = await import(pathToFileURL(path.join(SKILLS_ROOT, "rig-and-skin", "scripts", "check.mjs")).href);
  const localRigReport = rigMod.runCheck(rigMod.loadFixture().data.positive, rigMod.loadCriteria(), {
    path: "rig-and-skin/assets/fixture.json",
    case: "local-fallback-verification"
  });
  const neg1Ok =
    neg1.verdict === "unsupported" &&
    neg1.provider_status === "unavailable" &&
    neg1.refused === true &&
    neg1.refusal_code === "PROVIDER_ADAPTER_UNAVAILABLE" &&
    neg1.local_workflow_available === true &&
    neg1.local_fallback_skill === "rig-and-skin" &&
    localRigReport.verdict === "passed";

  // Negative control 2: unregistered external provider
  const neg2 = resolveOptionalProvider("unregistered-rigging-cloud", catalog);
  const neg2Ok =
    neg2.verdict === "unsupported" &&
    neg2.provider_status === "unavailable" &&
    neg2.refused === true &&
    neg2.refusal_code === "PROVIDER_NOT_CONFIGURED" &&
    neg2.local_workflow_available === true;

  const negControls = [
    {
      id: "neg-unconfigured-rigging-service",
      verdict: neg1Ok ? "passed" : "failed",
      provider_response: neg1,
      local_fallback_verdict: localRigReport.verdict
    },
    {
      id: "neg-unregistered-provider",
      verdict: neg2Ok ? "passed" : "failed",
      provider_response: neg2
    }
  ];

  return {
    requirement: "SWB4-104",
    verdict: posOk && neg1Ok && neg2Ok ? "passed" : "failed",
    positive: {
      verdict: posOk ? "passed" : "failed",
      provider_id: posRes.provider_id,
      adapter_profile: posRes.adapter_profile,
      schema: posRes.schema,
      provenance_tag: posRes.provenance_tag
    },
    negative_controls: negControls
  };
}

async function runSWB4105() {
  const wfPath = path.join(SKILLS_ROOT, "fixtures", "ten-second-review-01.json");
  const baseDoc = JSON.parse(fs.readFileSync(wfPath, "utf8"));
  const posAudit = auditWorkflowEvidence(baseDoc);

  const negControls = [];

  // Neg 1 (spec.md): missing manual repair event in receipt
  {
    const mutant = structuredClone(baseDoc);
    mutant.workflow_receipt.recorded_interventions = mutant.workflow_receipt.recorded_interventions.filter(
      (i) => i.event_id !== "EVT-004"
    );
    mutant.workflow_receipt.intervention_count = 1;
    const res = auditWorkflowEvidence(mutant);
    const caught =
      res.verdict === "failed" &&
      res.violations.some((v) => v.refusal_code === "OMITTED_INTERVENTION" && v.event_id === "EVT-004");
    negControls.push({ id: "neg-missing-manual-repair", verdict: caught ? "passed" : "failed", violations: res.violations });
  }

  // Neg 2 (N06-BRIEF): ungrounded proof credit claim
  {
    const mutant = structuredClone(baseDoc);
    mutant.workflow_receipt.verdict = "proved";
    mutant.workflow_receipt.proof_claims = ["SWB4-105:external-unrun-proof"];
    const res = auditWorkflowEvidence(mutant);
    const caught = res.verdict === "failed" && res.violations.some((v) => v.refusal_code === "UNGROUNDED_PROOF_CLAIM");
    negControls.push({ id: "neg-ungrounded-proof-claim", verdict: caught ? "passed" : "failed", violations: res.violations });
  }

  // Neg 3: invalid verdict outside 10-value vocabulary
  {
    const mutant = structuredClone(baseDoc);
    mutant.workflow_receipt.verdict = "green-ok";
    const res = auditWorkflowEvidence(mutant);
    const caught = res.verdict === "failed" && res.violations.some((v) => v.refusal_code === "INVALID_VERDICT_VOCABULARY");
    negControls.push({ id: "neg-invalid-verdict-vocabulary", verdict: caught ? "passed" : "failed", violations: res.violations });
  }

  // Neg 4: missing fixture scope
  {
    const mutant = structuredClone(baseDoc);
    mutant.workflow_receipt.fixture_scope = "";
    const res = auditWorkflowEvidence(mutant);
    const caught = res.verdict === "failed" && res.violations.some((v) => v.refusal_code === "MISSING_FIXTURE_SCOPE");
    negControls.push({ id: "neg-missing-fixture-scope", verdict: caught ? "passed" : "failed", violations: res.violations });
  }

  // Neg 5: unattributed intervention (missing stage)
  {
    const mutant = structuredClone(baseDoc);
    mutant.stage_trace[1].stage = "";
    mutant.workflow_receipt.trace_digest = `sha256:${crypto.createHash("sha256").update(JSON.stringify(mutant.stage_trace)).digest("hex")}`;
    const res = auditWorkflowEvidence(mutant);
    const caught = res.verdict === "failed" && res.violations.some((v) => v.refusal_code === "UNATTRIBUTED_INTERVENTION");
    negControls.push({ id: "neg-unattributed-intervention", verdict: caught ? "passed" : "failed", violations: res.violations });
  }

  const allNeg = negControls.every((n) => n.verdict === "passed");
  return {
    requirement: "SWB4-105",
    verdict: posAudit.verdict === "passed" && allNeg ? "passed" : "failed",
    positive: posAudit,
    negative_controls: negControls
  };
}

async function main() {
  const args = process.argv.slice(2);
  let target = "--all";
  if (args[0] === "--req" && args[1]) {
    target = args[1];
  } else if (args[0] && /^SWB4-10[1-5]$/.test(args[0])) {
    target = args[0];
  } else if (args.length > 0 && args[0] !== "--all") {
    process.stderr.write(`Usage: node validate_skills.mjs [--all | --req SWB4-101..SWB4-105]\n`);
    process.exit(64);
  }

  const catalog = loadCatalog();
  const runners = {
    "SWB4-101": () => runSWB4101(catalog),
    "SWB4-102": () => runSWB4102(catalog),
    "SWB4-103": () => runSWB4103(catalog),
    "SWB4-104": () => runSWB4104(catalog),
    "SWB4-105": () => runSWB4105()
  };

  if (target === "--all") {
    const results = {};
    let allPass = true;
    for (const [reqId, fn] of Object.entries(runners)) {
      const r = await fn();
      results[reqId] = r;
      if (r.verdict !== "passed") allPass = false;
    }
    const summary = {
      schema_version: "jenevelle-v4-skill-validation/1.0.0",
      verdict: allPass ? "passed" : "failed",
      results
    };
    process.stdout.write(JSON.stringify(summary, null, 2) + "\n");
    process.exit(allPass ? 0 : 1);
  }

  if (!Object.prototype.hasOwnProperty.call(runners, target)) {
    process.stderr.write(`Unknown requirement ID for animator-skill-library: ${target}\n`);
    process.exit(64);
  }

  const res = await runners[target]();
  process.stdout.write(JSON.stringify(res, null, 2) + "\n");
  process.exit(res.verdict === "passed" ? 0 : 1);
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  main().catch((err) => {
    process.stderr.write(`Validator internal error: ${err.stack || err.message}\n`);
    process.exit(1);
  });
}
