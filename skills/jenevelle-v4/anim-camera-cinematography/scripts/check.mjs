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
  const safe = sample.camera_bookmark.subject_bounds_ndc;
  const dir = sample.camera_bookmark.screen_direction || "left-to-right";
  const frames = sample.projected_frames || [];
  const [c1, c2, c3] = criteria.checks;

  const boundsFrames = [];
  let minHeadroom = 1.0;
  const headroomFrames = [];
  const dirFrames = [];

  for (let i = 0; i < frames.length; i++) {
    const f = frames[i];
    if (f.min_x < safe.min_x || f.max_x > safe.max_x || f.min_y < safe.min_y || f.max_y > safe.max_y) {
      boundsFrames.push(f.frame);
    }
    const hr = (1.0 - f.max_y) / 2.0;
    if (hr < minHeadroom) minHeadroom = hr;
    if (hr < c2.threshold) headroomFrames.push(f.frame);

    if (i > 0) {
      const dx = f.centroid_x - frames[i - 1].centroid_x;
      const flipped = dir === "left-to-right" ? dx < -1e-4 : dx > 1e-4;
      if (flipped) dirFrames.push(f.frame);
    }
  }
  minHeadroom = Number(minHeadroom.toFixed(6));
  const contained = boundsFrames.length === 0 && frames.length > 0;
  const dirOk = dirFrames.length === 0 && frames.length > 0;

  const results = [
    {
      criterion_id: c1.criterion_id,
      input_ref: inputRef,
      metric: c1.metric,
      measured_value: contained,
      unit: c1.unit,
      operator: c1.operator,
      threshold: c1.threshold,
      triggering_frames: boundsFrames,
      verdict: contained ? "passed" : "failed",
      detail: contained ? "Subject stays inside safe NDC bounds." : `NDC bounds clipped on frames [${boundsFrames.join(",")}].`
    },
    {
      criterion_id: c2.criterion_id,
      input_ref: inputRef,
      metric: c2.metric,
      measured_value: minHeadroom,
      unit: c2.unit,
      operator: c2.operator,
      threshold: c2.threshold,
      triggering_frames: headroomFrames,
      verdict: minHeadroom >= c2.threshold ? "passed" : "failed",
      detail: `Minimum headroom ratio ${minHeadroom} (limit ${c2.threshold}).`
    },
    {
      criterion_id: c3.criterion_id,
      input_ref: inputRef,
      metric: c3.metric,
      measured_value: dirOk,
      unit: c3.unit,
      operator: c3.operator,
      threshold: c3.threshold,
      triggering_frames: dirFrames,
      verdict: dirOk ? "passed" : "failed",
      detail: dirOk ? `Screen direction ${dir} preserved.` : `Screen direction flip at frames [${dirFrames.join(",")}].`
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
