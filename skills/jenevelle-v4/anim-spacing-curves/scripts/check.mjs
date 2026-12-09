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

function sub3(a, b) {
  return [a[0] - b[0], a[1] - b[1], a[2] - b[2]];
}
function scale3(v, s) {
  return [v[0] * s, v[1] * s, v[2] * s];
}
function norm3(v) {
  return Math.hypot(v[0], v[1], v[2]);
}

export function runCheck(sample, criteria, inputRef = { path: "inline" }) {
  const rate = sample.sample_rate || { num: 24, den: 1 };
  const dt = rate.den / rate.num;
  const dense = sample.dense_positions_m || [];
  const reduced = sample.reduced_positions_m || [];

  const vel = [];
  for (let i = 0; i + 1 < dense.length; i++) vel.push(scale3(sub3(dense[i + 1], dense[i]), 1 / dt));
  const acc = [];
  for (let i = 0; i + 1 < vel.length; i++) acc.push(scale3(sub3(vel[i + 1], vel[i]), 1 / dt));
  let maxJerk = 0;
  const jerkFrames = [];
  const c1 = criteria.checks[0];
  for (let i = 0; i + 1 < acc.length; i++) {
    const j = norm3(scale3(sub3(acc[i + 1], acc[i]), 1 / dt));
    if (j > maxJerk) maxJerk = j;
    if (j > c1.threshold) jerkFrames.push(i + 2);
  }
  maxJerk = Number(maxJerk.toFixed(4));

  const c2 = criteria.checks[1];
  let maxErrMm = 0;
  const errFrames = [];
  const frameErrors = [];
  const len = Math.min(dense.length, reduced.length);
  for (let i = 0; i < len; i++) {
    const errMm = Number((norm3(sub3(dense[i], reduced[i])) * 1000).toFixed(4));
    if (errMm > maxErrMm) maxErrMm = errMm;
    if (errMm > c2.threshold) {
      errFrames.push(i);
      frameErrors.push({ frame: i, error_mm: errMm });
    }
  }

  const results = [
    {
      criterion_id: c1.criterion_id,
      input_ref: inputRef,
      metric: c1.metric,
      measured_value: maxJerk,
      unit: c1.unit,
      operator: c1.operator,
      threshold: c1.threshold,
      triggering_frames: jerkFrames,
      verdict: maxJerk <= c1.threshold ? "passed" : "failed",
      detail: `Peak jerk ${maxJerk} m/s^3 (limit ${c1.threshold} m/s^3).`
    },
    {
      criterion_id: c2.criterion_id,
      input_ref: inputRef,
      metric: c2.metric,
      measured_value: maxErrMm,
      unit: c2.unit,
      operator: c2.operator,
      threshold: c2.threshold,
      triggering_frames: errFrames,
      verdict: maxErrMm <= c2.threshold ? "passed" : "failed",
      detail:
        errFrames.length === 0
          ? `Peak pose reduction error ${maxErrMm} mm within ${c2.threshold} mm bound.`
          : `Key reduction exceeded tolerance (${maxErrMm} mm > ${c2.threshold} mm) at frames [${errFrames.join(",")}]: ${JSON.stringify(frameErrors)}`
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
