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

function peakJerk(pts, dt) {
  let maxJ = 0;
  let worstFrame = 0;
  const invDt3 = 1 / (dt * dt * dt);
  for (let i = 0; i + 3 < pts.length; i++) {
    const jx = (pts[i + 3][0] - 3 * pts[i + 2][0] + 3 * pts[i + 1][0] - pts[i][0]) * invDt3;
    const jy = (pts[i + 3][1] - 3 * pts[i + 2][1] + 3 * pts[i + 1][1] - pts[i][1]) * invDt3;
    const jz = (pts[i + 3][2] - 3 * pts[i + 2][2] + 3 * pts[i + 1][2] - pts[i][2]) * invDt3;
    const mag = Math.hypot(jx, jy, jz);
    if (mag > maxJ) {
      maxJ = mag;
      worstFrame = i + 2;
    }
  }
  return { maxJ, worstFrame };
}

export function runCheck(sample, criteria, inputRef = { path: "inline" }) {
  const rate = sample.sample_rate || { num: 24, den: 1 };
  const dt = rate.den / rate.num;
  const [c1, c2, c3] = criteria.checks;

  const req = sample.required_target_bones || [];
  const map = sample.bone_map || {};
  const missingBones = req.filter((b) => typeof map[b] !== "string" || map[b].trim().length === 0);
  const coverage = req.length > 0 ? Number(((req.length - missingBones.length) / req.length).toFixed(6)) : 0;

  const rawJ = peakJerk(sample.raw_positions_m || [], dt);
  const filtJ = peakJerk(sample.filtered_positions_m || [], dt);
  const reduction = rawJ.maxJ > 0 ? Number(((rawJ.maxJ - filtJ.maxJ) / rawJ.maxJ).toFixed(6)) : 0;

  const a = sample.root_end_actual_m || [0, 0, 0];
  const e = sample.root_end_expected_m || [0, 0, 0];
  const drift = Number(Math.hypot(a[0] - e[0], a[1] - e[1], a[2] - e[2]).toFixed(6));

  const results = [
    {
      criterion_id: c1.criterion_id,
      input_ref: inputRef,
      metric: c1.metric,
      measured_value: coverage,
      unit: c1.unit,
      operator: c1.operator,
      threshold: c1.threshold,
      triggering_frames: missingBones.length ? [0] : [],
      verdict: coverage === c1.threshold ? "passed" : "failed",
      detail: missingBones.length ? `Unmapped target bones: ${missingBones.join(", ")}` : "All target bones mapped."
    },
    {
      criterion_id: c2.criterion_id,
      input_ref: inputRef,
      metric: c2.metric,
      measured_value: reduction,
      unit: c2.unit,
      operator: c2.operator,
      threshold: c2.threshold,
      triggering_frames: reduction < c2.threshold ? [filtJ.worstFrame] : [],
      verdict: reduction >= c2.threshold ? "passed" : "failed",
      detail: `Jerk reduced by ${(reduction * 100).toFixed(1)}% (raw=${rawJ.maxJ.toFixed(1)}, filtered=${filtJ.maxJ.toFixed(1)} m/s^3).`
    },
    {
      criterion_id: c3.criterion_id,
      input_ref: inputRef,
      metric: c3.metric,
      measured_value: drift,
      unit: c3.unit,
      operator: c3.operator,
      threshold: c3.threshold,
      triggering_frames: drift > c3.threshold ? [(sample.filtered_positions_m || []).length - 1] : [],
      verdict: drift <= c3.threshold ? "passed" : "failed",
      detail: `Post-filter root drift ${drift} m (limit ${c3.threshold} m).`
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
