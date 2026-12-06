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
  const groundY = sample.ground_y_m ?? 0.0;
  const feet = sample.foot_samples || [];

  const [c1, c2, c3, c4] = criteria.checks;
  let maxSlide = 0;
  const slideFrames = [];
  let maxPen = 0;
  const penFrames = [];

  for (let i = 0; i < feet.length; i++) {
    const cur = feet[i];
    const pen = Math.max(0, groundY - cur.foot_pos_m[1]);
    if (pen > maxPen) maxPen = pen;
    if (pen > c2.threshold) penFrames.push(cur.frame);

    if (i > 0 && cur.in_contact && feet[i - 1].in_contact) {
      const prev = feet[i - 1];
      const slide = Math.hypot(cur.foot_pos_m[0] - prev.foot_pos_m[0], cur.foot_pos_m[2] - prev.foot_pos_m[2]) / dt;
      if (slide > maxSlide) maxSlide = slide;
      if (slide > c1.threshold) slideFrames.push(cur.frame);
    }
  }
  maxSlide = Number(maxSlide.toFixed(6));
  maxPen = Number(maxPen.toFixed(6));

  let maxDrift = 0;
  const driftFrames = [];
  for (const r of sample.root_samples_m || []) {
    const drift = Math.abs(r.pos[0]);
    if (drift > maxDrift) maxDrift = drift;
    if (drift > c3.threshold) driftFrames.push(r.frame);
  }
  maxDrift = Number(maxDrift.toFixed(6));

  const lc = sample.loop_closure || { end_m: [0, 0, 0], start_m: [0, 0, 0], end_frame: 23 };
  const loopDisc = Number(
    Math.hypot(lc.end_m[0] - lc.start_m[0], lc.end_m[1] - lc.start_m[1], lc.end_m[2] - lc.start_m[2]).toFixed(6)
  );
  const loopFrames = loopDisc > c4.threshold ? [lc.end_frame ?? 23] : [];

  const results = [
    {
      criterion_id: c1.criterion_id,
      input_ref: inputRef,
      metric: c1.metric,
      measured_value: maxSlide,
      unit: c1.unit,
      operator: c1.operator,
      threshold: c1.threshold,
      triggering_frames: slideFrames,
      verdict: maxSlide <= c1.threshold ? "passed" : "failed",
      detail: `Peak stance foot slide ${maxSlide} m/s (limit ${c1.threshold} m/s).`
    },
    {
      criterion_id: c2.criterion_id,
      input_ref: inputRef,
      metric: c2.metric,
      measured_value: maxPen,
      unit: c2.unit,
      operator: c2.operator,
      threshold: c2.threshold,
      triggering_frames: penFrames,
      verdict: maxPen <= c2.threshold ? "passed" : "failed",
      detail: `Peak ground penetration ${maxPen} m (limit ${c2.threshold} m).`
    },
    {
      criterion_id: c3.criterion_id,
      input_ref: inputRef,
      metric: c3.metric,
      measured_value: maxDrift,
      unit: c3.unit,
      operator: c3.operator,
      threshold: c3.threshold,
      triggering_frames: driftFrames,
      verdict: maxDrift <= c3.threshold ? "passed" : "failed",
      detail: `Peak root lateral drift ${maxDrift} m (limit ${c3.threshold} m).`
    },
    {
      criterion_id: c4.criterion_id,
      input_ref: inputRef,
      metric: c4.metric,
      measured_value: loopDisc,
      unit: c4.unit,
      operator: c4.operator,
      threshold: c4.threshold,
      triggering_frames: loopFrames,
      verdict: loopDisc <= c4.threshold ? "passed" : "failed",
      detail: `Loop wrap discontinuity ${loopDisc} m (limit ${c4.threshold} m).`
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
