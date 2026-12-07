#!/usr/bin/env node
// Wave 3 (`N10-C`) Full 62/62 Executable Acceptance Sweep (`WD-SF-003`).
// Executes `bash checks/requirement <CAPABILITY> <SWB5-NNN>` inside
// `openspec/changes/jenevelle-v5` for ALL 62 requirements in `requirements.json`,
// captures exact raw exit codes, observed verdicts (exact 10-value vocabulary,
// NEVER upgrading non-zero or inconclusive results), and receipt links,
// and writes `receipts/jenevelle-v5/n10/v5-acceptance-sweep.json`.

import { spawnSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import {
  EXACT_EVIDENCE_VERDICTS,
  INTEGRATION_ROOT,
  getGitTreeInfo,
  sha256File,
} from "../browser-harness.mjs";

const CHANGE_DIR = path.join(INTEGRATION_ROOT, "openspec/changes/jenevelle-v5");
const REQ_MANIFEST = path.join(CHANGE_DIR, "requirements.json");

function ownerReceiptFor(cap, reqId) {
  if (cap === "pbr-materials-and-extensions") {
    if (reqId === "SWB5-004") return "receipts/jenevelle-v5/n10/wave3-receipt.json";
    if (["SWB5-009", "SWB5-011", "SWB5-012"].includes(reqId)) return "receipts/jenevelle-v5/n02/wave2b2-receipt.json";
    return "receipts/jenevelle-v5/n01/wave2b2-receipt.json";
  }
  if (cap === "lighting-and-shadow-maps") return "receipts/jenevelle-v5/n03/wave2b2-receipt.json";
  if (cap === "ibl-and-pmrem-environments") return "receipts/jenevelle-v5/n04/wave2b2-receipt.json";
  if (cap === "hdr-post-processing-and-lookdev") {
    if (["SWB5-068", "SWB5-069", "SWB5-070", "SWB5-071"].includes(reqId)) return "receipts/jenevelle-v5/n06/wave3-receipt.json";
    return "receipts/jenevelle-v5/n05/wave2b2-receipt.json";
  }
  if (cap === "native-webgpu-hardware-pipeline") return "receipts/jenevelle-v5/n07/wave3-receipt.json";
  if (cap === "browserstack-cross-os-gpu-matrix") return "receipts/jenevelle-v5/n08/wave3-receipt.json";
  if (cap === "render-contracts-and-release") {
    if (["SWB5-121", "SWB5-122"].includes(reqId)) return "receipts/jenevelle-v5/n02/wave2b2-receipt.json";
    if (reqId === "SWB5-126") return "receipts/jenevelle-v5/n09/wave3-receipt.json";
    return "receipts/jenevelle-v5/n10/wave3-receipt.json";
  }
  return "receipts/jenevelle-v5/n10/wave3-receipt.json";
}

function parseObservedVerdict(exitCode, stdout, stderr) {
  const combined = `${stdout}\n${stderr}`;
  // Look for explicit verdict=<v> or "verdict": "<v>"
  const kvMatch = /\bverdict=([a-z-]+)\b/i.exec(combined);
  const jsonMatch = /"verdict"\s*:\s*"([a-z-]+)"/i.exec(combined);
  const rawToken = (kvMatch?.[1] || jsonMatch?.[1] || "").toLowerCase();

  if (exitCode === 0) {
    if (EXACT_EVIDENCE_VERDICTS.includes(rawToken)) {
      // Never upgrade an inconclusive token even if exitCode === 0
      return rawToken;
    }
    return "passed";
  }
  // Non-zero exit MUST NEVER be reported as passed or proved!
  if (EXACT_EVIDENCE_VERDICTS.includes(rawToken) && rawToken !== "passed" && rawToken !== "proved") {
    return rawToken;
  }
  if (/\bunknown\b/i.test(combined) || exitCode === 69) return "unknown";
  if (/\bunsupported\b/i.test(combined)) return "unsupported";
  if (/\btimeout\b/i.test(combined) || exitCode === 124) return "timeout";
  if (/\bcancelled\b/i.test(combined)) return "cancelled";
  if (/\bcounterexample\b/i.test(combined)) return "counterexample";
  if (/\btool-error\b/i.test(combined)) return "tool-error";
  return "failed";
}

export function runFullAcceptanceSweep(outPath) {
  const manifest = JSON.parse(fs.readFileSync(REQ_MANIFEST, "utf8"));
  const git = getGitTreeInfo(INTEGRATION_ROOT);
  const env = {
    ...process.env,
    PATH: `${process.env.HOME}/.local/bin:${process.env.HOME}/.moon/bin:${process.env.HOME}/.elan/bin:${process.env.HOME}/.cargo/bin:/usr/local/bin:${process.env.PATH || ""}`,
    LC_ALL: "C",
    TZ: "UTC",
    GIT_NO_LAZY_FETCH: "1",
  };

  const rows = [];
  const verdictCounts = {};
  for (const v of EXACT_EVIDENCE_VERDICTS) verdictCounts[v] = 0;

  const tStart = Date.now();
  for (let idx = 0; idx < manifest.requirements.length; idx += 1) {
    const req = manifest.requirements[idx];
    const cap = req.check[2];
    const reqId = req.id;
    const t0 = Date.now();
    const child = spawnSync("bash", ["checks/requirement", cap, reqId], {
      cwd: CHANGE_DIR,
      env,
      encoding: "utf8",
      timeout: Math.min((req.timeout || 360) * 1000, 300000),
      maxBuffer: 8 * 1024 * 1024,
    });
    const elapsedMs = Date.now() - t0;
    const exitCode = child.error && child.error.code === "ETIMEDOUT" ? 124 : (child.status ?? 1);
    const stdout = (child.stdout || "").trim();
    const stderr = (child.stderr || "").trim();
    const verdict = parseObservedVerdict(exitCode, stdout, stderr);
    verdictCounts[verdict] = (verdictCounts[verdict] || 0) + 1;

    const receiptLink = ownerReceiptFor(cap, reqId);
    const firstLine = (stdout.split(/\r?\n/).find((l) => l.trim().length > 0) ||
      stderr.split(/\r?\n/).find((l) => l.trim().length > 0) ||
      "").slice(0, 240);

    rows.push({
      index: idx + 1,
      id: reqId,
      uid: req.uid,
      capability: cap,
      command: `bash openspec/changes/jenevelle-v5/checks/requirement ${cap} ${reqId}`,
      exit_code: exitCode,
      verdict,
      evidence_tier: "L0",
      elapsed_ms: elapsedMs,
      receipt_link: receiptLink,
      receipt_present: fs.existsSync(path.join(INTEGRATION_ROOT, receiptLink)),
      output_summary: firstLine,
    });
    process.stderr.write(`[${idx + 1}/${manifest.requirements.length}] ${reqId} (${cap}) -> exit=${exitCode} verdict=${verdict} (${elapsedMs}ms)\n`);
  }

  const total = rows.length;
  const passed = (verdictCounts.passed || 0) + (verdictCounts.proved || 0);
  const failed = (verdictCounts.failed || 0) + (verdictCounts.disproved || 0) + (verdictCounts.counterexample || 0) + (verdictCounts["tool-error"] || 0);
  const inconclusive = (verdictCounts.unknown || 0) + (verdictCounts.unsupported || 0) + (verdictCounts.timeout || 0) + (verdictCounts.cancelled || 0);

  let overallVerdict = "passed";
  if (failed > 0) overallVerdict = "failed";
  else if (inconclusive > 0) overallVerdict = "unknown";

  const report = {
    schema: "jenevelle-v5-acceptance-sweep/1",
    run_id: "jenevelle-v5-impl-20261206",
    task_id: "N10-C",
    worker: "worker-10",
    wave: 3,
    generated_at: new Date().toISOString(),
    git_head: git.commit,
    git_tree: git.tree,
    working_tree_dirty: git.dirty,
    requirements_manifest_sha256: sha256File(REQ_MANIFEST),
    verdict: overallVerdict,
    evidence_tier: "L0",
    total_requirements: total,
    summary_counts: {
      passed_or_proved: passed,
      failed_or_error: failed,
      inconclusive: inconclusive,
      by_exact_verdict: verdictCounts,
    },
    non_passing_requirements: rows
      .filter((r) => r.verdict !== "passed" && r.verdict !== "proved")
      .map((r) => ({ id: r.id, capability: r.capability, exit_code: r.exit_code, verdict: r.verdict, output_summary: r.output_summary })),
    total_elapsed_ms: Date.now() - tStart,
    requirements: rows,
  };

  if (outPath) {
    fs.mkdirSync(path.dirname(path.resolve(outPath)), { recursive: true });
    fs.writeFileSync(outPath, JSON.stringify(report, null, 2) + "\n", "utf8");
  }
  return report;
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const outIdx = process.argv.indexOf("--out");
  const outPath =
    outIdx >= 0 && process.argv[outIdx + 1]
      ? process.argv[outIdx + 1]
      : path.join(INTEGRATION_ROOT, "receipts/jenevelle-v5/n10/v5-acceptance-sweep.json");
  const rep = runFullAcceptanceSweep(outPath);
  console.log(
    `verdict=${rep.verdict} total=${rep.total_requirements} passed=${rep.summary_counts.passed_or_proved} failed=${rep.summary_counts.failed_or_error} inconclusive=${rep.summary_counts.inconclusive} elapsed_ms=${rep.total_elapsed_ms}`,
  );
  process.exit(rep.summary_counts.failed_or_error === 0 ? 0 : 1);
}
