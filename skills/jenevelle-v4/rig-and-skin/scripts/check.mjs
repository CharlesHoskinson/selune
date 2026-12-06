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
  const joints = sample.joints || [];
  const seen = new Set();
  const badJoints = [];
  joints.forEach((j, idx) => {
    const nameOk = typeof j.name === "string" && /^[A-Za-z][A-Za-z0-9_.-]*$/.test(j.name) && !seen.has(j.name);
    seen.add(j.name);
    const parentOk = j.parent_index === -1 || (Number.isInteger(j.parent_index) && j.parent_index >= 0 && j.parent_index < idx);
    if (!nameOk || !parentOk) badJoints.push(idx);
  });
  const topoOk = joints.length > 0 && badJoints.length === 0;

  let maxInf = 0;
  const infBadVerts = [];
  let maxWeightErr = 0;
  const weightBadVerts = [];
  const [c1, c2, c3, c4] = criteria.checks;

  (sample.vertex_weights || []).forEach((vw, vIdx) => {
    const inf = vw.length;
    if (inf > maxInf) maxInf = inf;
    if (inf > c2.threshold) infBadVerts.push(vIdx);

    let sum = 0;
    let validWeights = inf > 0;
    for (const entry of vw) {
      if (
        !Number.isFinite(entry.weight) ||
        entry.weight < 0 ||
        !Number.isInteger(entry.joint_index) ||
        entry.joint_index < 0 ||
        entry.joint_index >= joints.length
      ) {
        validWeights = false;
      } else {
        sum += entry.weight;
      }
    }
    const err = validWeights ? Math.abs(sum - 1.0) : 1.0;
    if (err > maxWeightErr) maxWeightErr = err;
    if (err > c3.threshold) weightBadVerts.push(vIdx);
  });
  maxWeightErr = Number(maxWeightErr.toFixed(6));

  let maxRestErr = 0;
  const restBad = [];
  (sample.rest_pose_deltas_m || []).forEach((d, idx) => {
    if (d > maxRestErr) maxRestErr = d;
    if (d > c4.threshold) restBad.push(idx);
  });
  maxRestErr = Number(maxRestErr.toFixed(6));

  const results = [
    {
      criterion_id: c1.criterion_id,
      input_ref: inputRef,
      metric: c1.metric,
      measured_value: topoOk,
      unit: c1.unit,
      operator: c1.operator,
      threshold: c1.threshold,
      triggering_frames: badJoints,
      verdict: topoOk ? "passed" : "failed",
      detail: topoOk ? `${joints.length} joints validated in topological order.` : `Invalid joints at indices [${badJoints.join(",")}].`
    },
    {
      criterion_id: c2.criterion_id,
      input_ref: inputRef,
      metric: c2.metric,
      measured_value: maxInf,
      unit: c2.unit,
      operator: c2.operator,
      threshold: c2.threshold,
      triggering_frames: infBadVerts,
      verdict: maxInf <= c2.threshold ? "passed" : "failed",
      detail: `Max influences per vertex = ${maxInf} (limit ${c2.threshold}).`
    },
    {
      criterion_id: c3.criterion_id,
      input_ref: inputRef,
      metric: c3.metric,
      measured_value: maxWeightErr,
      unit: c3.unit,
      operator: c3.operator,
      threshold: c3.threshold,
      triggering_frames: weightBadVerts,
      verdict: maxWeightErr <= c3.threshold ? "passed" : "failed",
      detail: `Max weight sum error = ${maxWeightErr} (limit ${c3.threshold}).`
    },
    {
      criterion_id: c4.criterion_id,
      input_ref: inputRef,
      metric: c4.metric,
      measured_value: maxRestErr,
      unit: c4.unit,
      operator: c4.operator,
      threshold: c4.threshold,
      triggering_frames: restBad,
      verdict: maxRestErr <= c4.threshold ? "passed" : "failed",
      detail: `Max rest pose error = ${maxRestErr} m (limit ${c4.threshold} m).`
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
