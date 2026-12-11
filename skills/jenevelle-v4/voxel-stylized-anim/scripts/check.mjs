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

function samePos(a, b) {
  return Math.abs(a[0] - b[0]) < 1e-7 && Math.abs(a[1] - b[1]) < 1e-7 && Math.abs(a[2] - b[2]) < 1e-7;
}

export function runCheck(sample, criteria, inputRef = { path: "inline" }) {
  const step = sample.hold_step_frames || 2;
  const unit = sample.voxel_unit_m || 0.0625;
  const pts = sample.frame_positions_m || [];
  const [c1, c2] = criteria.checks;

  const badHoldFrames = [];
  let i = 0;
  while (i < pts.length) {
    let j = i + 1;
    while (j < pts.length && samePos(pts[i], pts[j])) j++;
    const runLen = j - i;
    if (runLen % step !== 0) {
      for (let f = i; f < j; f++) badHoldFrames.push(f);
    }
    i = j;
  }
  const holdsOk = pts.length > 0 && badHoldFrames.length === 0;

  let maxSnapErr = 0;
  const badSnapFrames = [];
  pts.forEach((p, f) => {
    let frameErr = 0;
    for (const coord of p) {
      const snapped = Math.round(coord / unit) * unit;
      const err = Math.abs(coord - snapped);
      if (err > frameErr) frameErr = err;
    }
    if (frameErr > maxSnapErr) maxSnapErr = frameErr;
    if (frameErr > c2.threshold) badSnapFrames.push(f);
  });
  maxSnapErr = Number(maxSnapErr.toFixed(6));

  const results = [
    {
      criterion_id: c1.criterion_id,
      input_ref: inputRef,
      metric: c1.metric,
      measured_value: holdsOk,
      unit: c1.unit,
      operator: c1.operator,
      threshold: c1.threshold,
      triggering_frames: badHoldFrames,
      verdict: holdsOk ? "passed" : "failed",
      detail: holdsOk ? `All pose holds align with step=${step} frames.` : `Stepped hold violations at frames [${badHoldFrames.join(",")}].`
    },
    {
      criterion_id: c2.criterion_id,
      input_ref: inputRef,
      metric: c2.metric,
      measured_value: maxSnapErr,
      unit: c2.unit,
      operator: c2.operator,
      threshold: c2.threshold,
      triggering_frames: badSnapFrames,
      verdict: maxSnapErr <= c2.threshold ? "passed" : "failed",
      detail: `Max voxel grid snap error ${maxSnapErr} m (limit ${c2.threshold} m).`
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
