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
  const [c1, c2] = criteria.checks;
  const panels = sample.panels || [];
  const rate = sample.sample_rate || { num: 24, den: 1 };

  const parityBadFrames = [];
  const captionBadFrames = [];

  for (const p of panels) {
    const parityOk =
      p.scene_revision === sample.scene_revision &&
      p.artifact_digest === sample.artifact_digest &&
      p.rate_num === rate.num &&
      p.rate_den === rate.den &&
      typeof p.frame_hash_run1 === "string" &&
      p.frame_hash_run1.length > 0 &&
      p.frame_hash_run1 === p.frame_hash_run2;
    if (!parityOk) parityBadFrames.push(p.frame_index);

    const cap = p.caption_fields || {};
    const capOk =
      typeof cap.frame_label === "string" &&
      cap.frame_label.trim().length > 0 &&
      typeof cap.rational_time_label === "string" &&
      cap.rational_time_label.trim().length > 0 &&
      typeof cap.revision_label === "string" &&
      cap.revision_label.trim().length > 0 &&
      typeof cap.backend_label === "string" &&
      cap.backend_label.trim().length > 0;
    if (!capOk) captionBadFrames.push(p.frame_index);
  }

  const allParity = panels.length > 0 && parityBadFrames.length === 0;
  const allCaptions = panels.length > 0 && captionBadFrames.length === 0;

  const results = [
    {
      criterion_id: c1.criterion_id,
      input_ref: inputRef,
      metric: c1.metric,
      measured_value: allParity,
      unit: c1.unit,
      operator: c1.operator,
      threshold: c1.threshold,
      triggering_frames: parityBadFrames,
      verdict: allParity ? "passed" : "failed",
      detail: allParity ? `All ${panels.length} panels deterministic and parity-matched.` : `Parity/determinism mismatch on frames [${parityBadFrames.join(",")}].`
    },
    {
      criterion_id: c2.criterion_id,
      input_ref: inputRef,
      metric: c2.metric,
      measured_value: allCaptions,
      unit: c2.unit,
      operator: c2.operator,
      threshold: c2.threshold,
      triggering_frames: captionBadFrames,
      verdict: allCaptions ? "passed" : "failed",
      detail: allCaptions ? "All contact-sheet panel captions complete." : `Incomplete panel captions on frames [${captionBadFrames.join(",")}].`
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
