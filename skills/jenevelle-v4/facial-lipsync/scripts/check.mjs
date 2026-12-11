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
  const frameMs = (rate.den / rate.num) * 1000;
  const cues = sample.paired_cues || [];
  const [c1, c2] = criteria.checks;

  let maxOffset = 0;
  const offsetFrames = [];
  let validCount = 0;
  const invalidFrames = [];

  for (const cue of cues) {
    const offset = Number((Math.abs(cue.viseme_frame - cue.phoneme_frame) * frameMs).toFixed(4));
    if (offset > maxOffset) maxOffset = offset;
    if (offset > c1.threshold) offsetFrames.push(cue.phoneme_frame);

    const ok =
      typeof cue.viseme === "string" &&
      cue.viseme.trim().length > 0 &&
      Number.isFinite(cue.weight) &&
      cue.weight >= 0 &&
      cue.weight <= 1;
    if (ok) validCount += 1;
    else invalidFrames.push(cue.phoneme_frame);
  }
  const coverage = cues.length > 0 ? Number((validCount / cues.length).toFixed(6)) : 0;

  const results = [
    {
      criterion_id: c1.criterion_id,
      input_ref: inputRef,
      metric: c1.metric,
      measured_value: maxOffset,
      unit: c1.unit,
      operator: c1.operator,
      threshold: c1.threshold,
      triggering_frames: offsetFrames,
      verdict: maxOffset <= c1.threshold ? "passed" : "failed",
      detail: `Peak viseme-phoneme offset ${maxOffset} ms (limit ${c1.threshold} ms).`
    },
    {
      criterion_id: c2.criterion_id,
      input_ref: inputRef,
      metric: c2.metric,
      measured_value: coverage,
      unit: c2.unit,
      operator: c2.operator,
      threshold: c2.threshold,
      triggering_frames: invalidFrames,
      verdict: coverage === c2.threshold ? "passed" : "failed",
      detail: `Valid paired cues ${validCount}/${cues.length}.`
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
