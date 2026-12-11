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

export function runCheck(sample, criteria, inputRef = { path: "inline" }) {
  const rate = sample.sample_rate || { num: 24, den: 1 };
  const dt = rate.den / rate.num;
  const target = sample.target_value;
  const amp = sample.step_amplitude;
  const vals = sample.samples || [];
  const [c1, c2, c3] = criteria.checks;

  let allFinite = vals.length > 0;
  let maxOvershoot = 0;
  const overshootFrames = [];
  let lastOutside = -1;

  vals.forEach((v, f) => {
    if (!Number.isFinite(v)) {
      allFinite = false;
      return;
    }
    const os = Math.max(0, (v - target) / amp);
    if (os > maxOvershoot) maxOvershoot = os;
    if (os > c1.threshold) overshootFrames.push(f);
    if (Math.abs(v - target) > 0.02 * amp) lastOutside = f;
  });

  maxOvershoot = Number(maxOvershoot.toFixed(6));
  const settlingTime = Number((Math.max(0, lastOutside) * dt).toFixed(6));
  const settleFrames = settlingTime > c2.threshold ? [lastOutside] : [];

  const results = [
    {
      criterion_id: c1.criterion_id,
      input_ref: inputRef,
      metric: c1.metric,
      measured_value: maxOvershoot,
      unit: c1.unit,
      operator: c1.operator,
      threshold: c1.threshold,
      triggering_frames: overshootFrames,
      verdict: maxOvershoot <= c1.threshold ? "passed" : "failed",
      detail: `Overshoot ratio ${maxOvershoot} (limit ${c1.threshold}).`
    },
    {
      criterion_id: c2.criterion_id,
      input_ref: inputRef,
      metric: c2.metric,
      measured_value: settlingTime,
      unit: c2.unit,
      operator: c2.operator,
      threshold: c2.threshold,
      triggering_frames: settleFrames,
      verdict: settlingTime <= c2.threshold ? "passed" : "failed",
      detail: `Settling time ${settlingTime} s (limit ${c2.threshold} s).`
    },
    {
      criterion_id: c3.criterion_id,
      input_ref: inputRef,
      metric: c3.metric,
      measured_value: allFinite,
      unit: c3.unit,
      operator: c3.operator,
      threshold: c3.threshold,
      triggering_frames: allFinite ? [] : [0],
      verdict: allFinite ? "passed" : "failed",
      detail: allFinite ? "All solver samples finite." : "Non-finite sample detected."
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
