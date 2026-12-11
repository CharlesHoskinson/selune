import fs from "node:fs";
import path from "node:path";
import crypto from "node:crypto";
import { fileURLToPath } from "node:url";

const PKG_DIR = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");

export function loadCriteria() {
  return JSON.parse(fs.readFileSync(path.join(PKG_DIR, "references", "criteria.json"), "utf8"));
}

export function loadFixture() {
  const fixturePath = path.join(PKG_DIR, "assets", "fixture.json");
  const raw = fs.readFileSync(fixturePath, "utf8");
  const digest = crypto.createHash("sha256").update(raw).digest("hex");
  return {
    fixturePath: "assets/fixture.json",
    digest: `sha256:${digest}`,
    data: JSON.parse(raw)
  };
}

function makeReport(criteria, inputRef, sampleData, results) {
  const allPassed = results.every((r) => r.verdict === "passed");
  const trace = results
    .filter((r) => r.verdict !== "passed")
    .map((r) => ({
      criterion_id: r.criterion_id,
      metric: r.metric,
      measured_value: r.measured_value,
      threshold: r.threshold,
      unit: r.unit,
      triggering_frames: r.triggering_frames,
      detail: r.detail
    }));
  return {
    schema_version: "jenevelle-v4-check-report/1.0.0",
    skill_name: criteria.skill_name,
    criteria_version: criteria.criteria_version,
    shot_id: sampleData.shot_id || "shot-brief-01",
    scene_revision: sampleData.scene_revision || "rev-0001",
    clip_id: sampleData.clip_id || "walk_cycle_01",
    sample_interval: sampleData.sample_interval || criteria.sample_interval,
    input_ref: inputRef,
    review_artifact: criteria.outputs[0] || "metric-report",
    verdict: allPassed ? "passed" : "failed",
    results,
    trace
  };
}

const TWELVE_PRINCIPLES = [
  "squash-and-stretch",
  "anticipation",
  "staging",
  "straight-ahead-pose-to-pose",
  "follow-through",
  "slow-in-slow-out",
  "arcs",
  "secondary-action",
  "timing",
  "exaggeration",
  "solid-drawing",
  "appeal"
];

export function runCheck(sample, criteria, inputRef = { path: "inline" }) {
  const present = new Set(
    (sample.principles_checklist || [])
      .filter((p) => p && p.reviewed === true && p.note && p.note.trim().length > 0)
      .map((p) => p.principle)
  );
  const missing = TWELVE_PRINCIPLES.filter((p) => !present.has(p));
  const ratio = Number(((TWELVE_PRINCIPLES.length - missing.length) / TWELVE_PRINCIPLES.length).toFixed(6));
  const c1 = criteria.checks[0];

  let maxDev = 0;
  const arcFrames = [];
  const c2 = criteria.checks[1];
  for (const s of sample.arc_samples_m || []) {
    const dx = s.actual[0] - s.ref[0];
    const dy = s.actual[1] - s.ref[1];
    const dz = s.actual[2] - s.ref[2];
    const dist = Math.hypot(dx, dy, dz);
    if (dist > maxDev) maxDev = dist;
    if (dist > c2.threshold) arcFrames.push(s.frame);
  }
  maxDev = Number(maxDev.toFixed(6));

  const c3 = criteria.checks[2];
  let minSil = 1.0;
  const silFrames = [];
  for (const k of sample.silhouette_scores || []) {
    if (k.score < minSil) minSil = k.score;
    if (k.score < c3.threshold) silFrames.push(k.frame);
  }
  minSil = Number(minSil.toFixed(6));

  const results = [
    {
      criterion_id: c1.criterion_id,
      input_ref: inputRef,
      metric: c1.metric,
      measured_value: ratio,
      unit: c1.unit,
      operator: c1.operator,
      threshold: c1.threshold,
      triggering_frames: missing.length ? [0] : [],
      verdict: ratio === c1.threshold ? "passed" : "failed",
      detail: missing.length ? `Missing principles: ${missing.join(", ")}` : "All 12 principles audited."
    },
    {
      criterion_id: c2.criterion_id,
      input_ref: inputRef,
      metric: c2.metric,
      measured_value: maxDev,
      unit: c2.unit,
      operator: c2.operator,
      threshold: c2.threshold,
      triggering_frames: arcFrames,
      verdict: maxDev <= c2.threshold ? "passed" : "failed",
      detail: `Peak arc deviation ${maxDev} m (limit ${c2.threshold} m).`
    },
    {
      criterion_id: c3.criterion_id,
      input_ref: inputRef,
      metric: c3.metric,
      measured_value: minSil,
      unit: c3.unit,
      operator: c3.operator,
      threshold: c3.threshold,
      triggering_frames: silFrames,
      verdict: minSil >= c3.threshold ? "passed" : "failed",
      detail: `Minimum silhouette readability ${minSil} (limit ${c3.threshold}).`
    }
  ];
  return makeReport(criteria, inputRef, sample, results);
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const mode = process.argv[2] === "--negative" ? "negative_control" : "positive";
  const criteria = loadCriteria();
  const loaded = loadFixture();
  const report = runCheck(loaded.data[mode], criteria, {
    path: loaded.fixturePath,
    digest: loaded.digest,
    case: mode
  });
  process.stdout.write(JSON.stringify(report, null, 2) + "\n");
  process.exit(report.verdict === "passed" ? 0 : 1);
}
