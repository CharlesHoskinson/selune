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

const STAGE_ORDER = ["Draft", "BlockingApproved", "SplineApproved", "PolishApproved"];

export function runCheck(sample, criteria, inputRef = { path: "inline" }) {
  const cps = sample.checkpoints || [];
  let currentIdx = 0;
  const badTransitions = [];
  const staleCheckpoints = [];

  cps.forEach((cp, i) => {
    const fromIdx = STAGE_ORDER.indexOf(cp.from_stage);
    const toIdx = STAGE_ORDER.indexOf(cp.to_stage);
    if (fromIdx !== currentIdx || toIdx < 0 || toIdx > currentIdx + 1 || toIdx === fromIdx) {
      badTransitions.push(`step[${i}]:${cp.from_stage}->${cp.to_stage}`);
    } else {
      currentIdx = toIdx;
    }
    const humanOk = typeof cp.actor_id === "string" && /^human:[a-z0-9._-]+$/.test(cp.actor_id);
    const evOk = typeof cp.evidence_ref === "string" && cp.evidence_ref.trim().length > 0;
    if (cp.scene_revision !== sample.scene_revision || !humanOk || !evOk) {
      staleCheckpoints.push(`step[${i}](rev=${cp.scene_revision},actor=${cp.actor_id})`);
    }
  });

  const orderedComplete = badTransitions.length === 0 && currentIdx === STAGE_ORDER.length - 1;
  const revMatch = staleCheckpoints.length === 0 && cps.length > 0;

  const c1 = criteria.checks[0];
  const c2 = criteria.checks[1];
  const results = [
    {
      criterion_id: c1.criterion_id,
      input_ref: inputRef,
      metric: c1.metric,
      measured_value: orderedComplete,
      unit: c1.unit,
      operator: c1.operator,
      threshold: c1.threshold,
      triggering_frames: orderedComplete ? [] : [0],
      verdict: orderedComplete ? "passed" : "failed",
      detail: orderedComplete
        ? "Completed Draft -> BlockingApproved -> SplineApproved -> PolishApproved in order."
        : `Invalid stage sequence: final_stage=${STAGE_ORDER[currentIdx]}, violations=[${badTransitions.join("; ")}]`
    },
    {
      criterion_id: c2.criterion_id,
      input_ref: inputRef,
      metric: c2.metric,
      measured_value: revMatch,
      unit: c2.unit,
      operator: c2.operator,
      threshold: c2.threshold,
      triggering_frames: revMatch ? [] : [0],
      verdict: revMatch ? "passed" : "failed",
      detail: revMatch
        ? `All ${cps.length} checkpoints match ${sample.scene_revision} with human gate evidence.`
        : `Revision/actor/evidence mismatch: ${staleCheckpoints.join("; ")}`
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
