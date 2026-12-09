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
  const frameCount = sample.frame_count;
  const counts = new Array(frameCount).fill(0);
  const badIntentBeats = [];
  for (const b of sample.beats || []) {
    if (!b.staged_intent || String(b.staged_intent).trim().length === 0) {
      badIntentBeats.push(b.beat_id);
    }
    for (let f = b.start_frame; f <= b.end_frame; f++) {
      if (f >= 0 && f < frameCount) counts[f] += 1;
    }
  }
  const badFrames = [];
  let exactOnce = 0;
  for (let f = 0; f < frameCount; f++) {
    if (counts[f] === 1) exactOnce += 1;
    else badFrames.push(f);
  }
  const coverageRatio = frameCount > 0 ? Number((exactOnce / frameCount).toFixed(6)) : 0;
  const c1 = criteria.checks[0];
  const r1Pass = coverageRatio === c1.threshold && badFrames.length === 0 && badIntentBeats.length === 0;

  const appr = sample.human_criteria_approval || {};
  const isHuman = typeof appr.actor_id === "string" && /^human:[a-z0-9._-]+$/.test(appr.actor_id);
  const revMatch = appr.scene_revision === sample.scene_revision && appr.criteria_version === criteria.criteria_version;
  const approvalOk = Boolean(appr.approved === true && isHuman && revMatch);
  const c2 = criteria.checks[1];

  const results = [
    {
      criterion_id: c1.criterion_id,
      input_ref: inputRef,
      metric: c1.metric,
      measured_value: coverageRatio,
      unit: c1.unit,
      operator: c1.operator,
      threshold: c1.threshold,
      triggering_frames: badFrames,
      verdict: r1Pass ? "passed" : "failed",
      detail: r1Pass
        ? "All frames covered exactly once with staged intent."
        : `Coverage ratio ${coverageRatio}; gap/overlap frames=[${badFrames.join(",")}], empty_intent=[${badIntentBeats.join(",")}]`
    },
    {
      criterion_id: c2.criterion_id,
      input_ref: inputRef,
      metric: c2.metric,
      measured_value: approvalOk,
      unit: c2.unit,
      operator: c2.operator,
      threshold: c2.threshold,
      triggering_frames: approvalOk ? [] : [0],
      verdict: approvalOk ? "passed" : "failed",
      detail: approvalOk
        ? `Criteria approved by ${appr.actor_id} for ${appr.scene_revision}.`
        : `Invalid human approval: actor=${appr.actor_id || "missing"}, approved=${appr.approved}, rev=${appr.scene_revision || "missing"}`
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
