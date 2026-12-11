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

function isShaPin(v) {
  return typeof v === "string" && /^sha256:[0-9a-f]{64}$/.test(v);
}

export function runCheck(sample, criteria, inputRef = { path: "inline" }) {
  const [c1, c2, c3] = criteria.checks;
  const p = sample.tool_profile || {};
  const pinned =
    isShaPin(p.blender_digest) &&
    isShaPin(p.script_digest) &&
    isShaPin(p.validator_digest) &&
    typeof p.exporter_preset === "string" &&
    p.exporter_preset.trim().length > 0;

  const exp = sample.exported_joints_m || [];
  const reimp = sample.reimported_joints_m || [];
  let maxErr = 0;
  const badJoints = [];
  const len = Math.max(exp.length, reimp.length);
  for (let i = 0; i < len; i++) {
    if (!exp[i] || !reimp[i]) {
      maxErr = Infinity;
      badJoints.push(i);
      continue;
    }
    const err = Math.hypot(exp[i][0] - reimp[i][0], exp[i][1] - reimp[i][1], exp[i][2] - reimp[i][2]);
    if (err > maxErr) maxErr = err;
    if (err > c2.threshold) badJoints.push(i);
  }
  const errRounded = Number.isFinite(maxErr) ? Number(maxErr.toFixed(6)) : 999.0;
  const valErrors = sample.khronos_error_count ?? 1;

  const results = [
    {
      criterion_id: c1.criterion_id,
      input_ref: inputRef,
      metric: c1.metric,
      measured_value: pinned,
      unit: c1.unit,
      operator: c1.operator,
      threshold: c1.threshold,
      triggering_frames: pinned ? [] : [0],
      verdict: pinned ? "passed" : "failed",
      detail: pinned ? "All tool profile digests pinned." : "Missing or malformed sha256 pin in tool_profile."
    },
    {
      criterion_id: c2.criterion_id,
      input_ref: inputRef,
      metric: c2.metric,
      measured_value: errRounded,
      unit: c2.unit,
      operator: c2.operator,
      threshold: c2.threshold,
      triggering_frames: badJoints,
      verdict: errRounded <= c2.threshold ? "passed" : "failed",
      detail: `Max re-import joint error ${errRounded} m (limit ${c2.threshold} m).`
    },
    {
      criterion_id: c3.criterion_id,
      input_ref: inputRef,
      metric: c3.metric,
      measured_value: valErrors,
      unit: c3.unit,
      operator: c3.operator,
      threshold: c3.threshold,
      triggering_frames: valErrors === 0 ? [] : [0],
      verdict: valErrors === c3.threshold ? "passed" : "failed",
      detail: `Khronos glTF validator reported ${valErrors} errors.`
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
