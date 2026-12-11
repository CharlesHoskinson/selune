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
  const [c1, c2, c3] = criteria.checks;
  const cap = sample.arena_capacity_bytes;
  const spans = sample.buffer_spans || [];
  const badSpans = [];

  spans.forEach((s, idx) => {
    const ok =
      Number.isInteger(s.offset) &&
      Number.isInteger(s.byte_count) &&
      Number.isInteger(s.alignment) &&
      s.alignment > 0 &&
      s.offset >= 0 &&
      s.byte_count > 0 &&
      s.offset <= cap &&
      s.byte_count <= cap - s.offset &&
      s.offset % s.alignment === 0 &&
      s.byte_count % s.alignment === 0;
    if (!ok) badSpans.push(idx);
  });
  const spansOk = spans.length > 0 && badSpans.length === 0;

  const activeGen = sample.active_renderer_generation;
  const cmds = sample.draw_commands || [];
  const staleCmds = [];
  cmds.forEach((cmd, idx) => {
    if (cmd.renderer_generation !== activeGen) staleCmds.push(idx);
  });
  const genOk = cmds.length > 0 && staleCmds.length === 0;

  const times = sample.frame_times_ms || [];
  const sorted = [...times].sort((a, b) => a - b);
  const p95 = sorted.length > 0 ? sorted[Math.min(sorted.length - 1, Math.ceil(0.95 * sorted.length) - 1)] : Infinity;
  const slowFrames = [];
  times.forEach((t, idx) => {
    if (t > c3.threshold) slowFrames.push(idx);
  });

  const results = [
    {
      criterion_id: c1.criterion_id,
      input_ref: inputRef,
      metric: c1.metric,
      measured_value: spansOk,
      unit: c1.unit,
      operator: c1.operator,
      threshold: c1.threshold,
      triggering_frames: badSpans,
      verdict: spansOk ? "passed" : "failed",
      detail: spansOk ? `All ${spans.length} buffer spans aligned within ${cap} B capacity.` : `Invalid buffer spans at indices [${badSpans.join(",")}].`
    },
    {
      criterion_id: c2.criterion_id,
      input_ref: inputRef,
      metric: c2.metric,
      measured_value: genOk,
      unit: c2.unit,
      operator: c2.operator,
      threshold: c2.threshold,
      triggering_frames: staleCmds,
      verdict: genOk ? "passed" : "failed",
      detail: genOk ? `All draw handles match renderer generation ${activeGen}.` : `Stale renderer generation handles at indices [${staleCmds.join(",")}].`
    },
    {
      criterion_id: c3.criterion_id,
      input_ref: inputRef,
      metric: c3.metric,
      measured_value: Number(p95.toFixed(4)),
      unit: c3.unit,
      operator: c3.operator,
      threshold: c3.threshold,
      triggering_frames: slowFrames,
      verdict: p95 <= c3.threshold ? "passed" : "failed",
      detail: `p95 frame time ${p95} ms (limit ${c3.threshold} ms).`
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
