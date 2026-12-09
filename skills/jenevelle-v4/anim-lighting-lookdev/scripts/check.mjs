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
  let minContrast = Infinity;
  const contrastFrames = [];
  let minIou = 1.0;
  const iouFrames = [];

  for (const f of sample.frames || []) {
    const hi = Math.max(f.subject_luminance, f.background_luminance);
    const lo = Math.min(f.subject_luminance, f.background_luminance);
    const contrast = (hi + 0.05) / (lo + 0.05);
    if (contrast < minContrast) minContrast = contrast;
    if (contrast < c1.threshold) contrastFrames.push(f.frame);

    let inter = 0;
    let union = 0;
    const len = Math.min(f.candidate_silhouette.length, f.reference_silhouette.length);
    for (let i = 0; i < len; i++) {
      const a = f.candidate_silhouette[i] ? 1 : 0;
      const b = f.reference_silhouette[i] ? 1 : 0;
      if (a && b) inter += 1;
      if (a || b) union += 1;
    }
    const iou = union > 0 ? inter / union : 0;
    if (iou < minIou) minIou = iou;
    if (iou < c2.threshold) iouFrames.push(f.frame);
  }
  minContrast = Number((Number.isFinite(minContrast) ? minContrast : 0).toFixed(4));
  minIou = Number(minIou.toFixed(6));

  const results = [
    {
      criterion_id: c1.criterion_id,
      input_ref: inputRef,
      metric: c1.metric,
      measured_value: minContrast,
      unit: c1.unit,
      operator: c1.operator,
      threshold: c1.threshold,
      triggering_frames: contrastFrames,
      verdict: minContrast >= c1.threshold ? "passed" : "failed",
      detail: `Minimum luminance contrast ${minContrast}:1 (limit ${c1.threshold}:1).`
    },
    {
      criterion_id: c2.criterion_id,
      input_ref: inputRef,
      metric: c2.metric,
      measured_value: minIou,
      unit: c2.unit,
      operator: c2.operator,
      threshold: c2.threshold,
      triggering_frames: iouFrames,
      verdict: minIou >= c2.threshold ? "passed" : "failed",
      detail: `Minimum binary silhouette IoU ${minIou} (limit ${c2.threshold}).`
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
