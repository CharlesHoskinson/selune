#!/usr/bin/env node
// Canonical 62/62 Jenevelle v5 Acceptance Sweep + Detached Exact-Tree Manifest Builder
// (`V5-R2-C01`, `V5-R3-H03`).
// Runs all 62 requirements from `openspec/changes/jenevelle-v5/requirements.json`, emits explicit
// per-requirement records (`requirement_id`, `capability`, `scope: "implementation"`, `exit_code`,
// `verdict`, `evidence_tier: "L0"`, plus `backing_receipt_path` & `backing_receipt_sha256` for
// `SWB5-068..071` lookdev, `SWB5-081..088` native WebGPU, `SWB5-101..106` BrowserStack, and
// `SWB5-127` bughunt), writes `v5-acceptance-sweep.json` + byte-identical
// `candidate-receipts-manifest.json` & `release-evidence-manifest.json` strictly into `--out-dir`
// (leaving the git working tree 100% read-only / clean!), and verifies `SWB5-127` directly against
// the final sealed detached exact-tree manifest bound to ONE clean live Git snapshot.

import { execFileSync, spawnSync } from "node:child_process";
import crypto from "node:crypto";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { INTEGRATION_ROOT, sha256File } from "../browser-harness.mjs";

const LOOKDEV_REQS = new Set(["SWB5-068", "SWB5-069", "SWB5-070", "SWB5-071"]);

function loadRequirementsLedger() {
  const reqPath = path.join(INTEGRATION_ROOT, "openspec/changes/jenevelle-v5/requirements.json");
  const parsed = JSON.parse(fs.readFileSync(reqPath, "utf8"));
  return (parsed.requirements || []).map((r) => ({
    id: r.id,
    capability: Array.isArray(r.check) && r.check.length >= 3 ? r.check[2] : "",
  }));
}

function buildSweepReport(
  results,
  byCap,
  byExactVerdict,
  gitHead,
  gitTree,
  dirty,
  env,
  backingInfo,
  runId,
  manifestMeta = {},
) {
  const nonPassing = results.filter((r) => r.verdict !== "passed");
  const report = {
    schema: "jenevelle-v5-acceptance-sweep/3",
    run_id: runId || "jenevelle-v5-detached",
    worker: "worker-10",
    generated_at: new Date().toISOString(),
    candidate_commit: gitHead,
    candidate_tree: gitTree,
    git_head: gitHead,
    git_tree: gitTree,
    working_tree_dirty: Boolean(dirty),
    verdict: nonPassing.length === 0 && !dirty ? "passed" : "failed",
    evidence_tier: "L0",
    manifests_withheld: Boolean(manifestMeta.manifestsWithheld),
    ...(manifestMeta.manifestsWithheldReason
      ? { manifests_withheld_reason: manifestMeta.manifestsWithheldReason }
      : {}),
    external_env_bindings: {
      JENEVELLE_LOOKDEV_EVAL: backingInfo.lookdev,
      JENEVELLE_NATIVE_RECEIPT: backingInfo.native,
      JENEVELLE_CLOUD_RECEIPT: backingInfo.cloud,
      JENEVELLE_EXTERNAL_RECEIPTS_DIR: env.JENEVELLE_EXTERNAL_RECEIPTS_DIR,
      JENEVELLE_EXPECTED_TREE: env.JENEVELLE_EXPECTED_TREE,
      JENEVELLE_EXPECTED_COMMIT: env.JENEVELLE_EXPECTED_COMMIT,
    },
    total_requirements: results.length,
    summary_counts: {
      passed_or_proved: byExactVerdict.passed + byExactVerdict.proved,
      failed_or_error:
        byExactVerdict.failed +
        byExactVerdict.disproved +
        byExactVerdict.counterexample +
        byExactVerdict["tool-error"],
      inconclusive:
        byExactVerdict.timeout +
        byExactVerdict.unknown +
        byExactVerdict.unsupported +
        byExactVerdict.cancelled,
      by_exact_verdict: byExactVerdict,
    },
    by_capability: byCap,
    non_passing_requirements: nonPassing.map((r) => ({
      capability: r.capability,
      requirement_id: r.requirement_id,
      exit_code: r.exit_code,
      verdict: r.verdict,
      stderr_tail: r.stderr_tail,
      stdout_tail: r.stdout_tail,
    })),
    results,
  };
  return report;
}

function inspectJsonObjectFile(absPath) {
  if (!fs.existsSync(absPath)) {
    return { ok: false, reason: `missing_backing_receipt:${path.basename(absPath)}` };
  }
  try {
    const raw = fs.readFileSync(absPath);
    const sha256 = crypto.createHash("sha256").update(raw).digest("hex");
    const parsed = JSON.parse(raw.toString("utf8"));
    if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) {
      return { ok: false, reason: `non_object_backing_receipt:${path.basename(absPath)}` };
    }
    return { ok: true, sha256, parsed };
  } catch (err) {
    return {
      ok: false,
      reason: `malformed_backing_receipt:${path.basename(absPath)}:${String(err?.message || err)}`,
    };
  }
}

function inspectReceiptDigest(outDir, rel) {
  const abs = path.join(outDir, rel);
  const res = inspectJsonObjectFile(abs);
  if (!res.ok) {
    throw new Error(res.reason);
  }
  const { sha256, parsed } = res;
  const verdict = String(parsed.verdict || parsed.overall_verdict || "unknown");
  const evidence_tier = String(parsed.evidence_tier || parsed.tier || "L0");
  const working_tree_dirty =
    typeof parsed.working_tree_dirty === "boolean"
      ? parsed.working_tree_dirty
      : typeof parsed.git?.dirty === "boolean"
        ? parsed.git.dirty
        : true;
  return { sha256, verdict, evidence_tier, working_tree_dirty, parsed };
}

export function removeReleaseManifestAliases(outDir) {
  for (const rel of ["candidate-receipts-manifest.json", "release-evidence-manifest.json"]) {
    fs.rmSync(path.join(outDir, rel), { force: true });
  }
}

export function writeSweepReportUnsealed(outDir, sweepPath, reportObj) {
  // `V5-R6-M01`: Unconditionally remove BOTH release manifest aliases BEFORE replacing sweep bytes
  // so stale manifest digests can NEVER coexist on disk with replaced sweep report bytes.
  removeReleaseManifestAliases(outDir);
  fs.writeFileSync(sweepPath, JSON.stringify(reportObj, null, 2) + "\n", "utf8");
}

export function writeDetachedManifests(
  outDir,
  commit,
  tree,
  ledgerIds,
  sweepFilename = "v5-acceptance-sweep.json",
  dirty = false,
  results = null,
) {
  removeReleaseManifestAliases(outDir);
  const win = inspectReceiptDigest(outDir, "win-brave-v5-webgpu-receipt.json");
  const bs = inspectReceiptDigest(outDir, "browserstack-v5-matrix-receipt.json");
  const bh = inspectReceiptDigest(outDir, "pre-cut-bughunt-probes.json");
  const sw = inspectReceiptDigest(outDir, sweepFilename);
  const lookdevRel = "lookdev-candidate-evaluation.json";
  const hasLookdev = fs.existsSync(path.join(outDir, lookdevRel));
  const lookdev = hasLookdev ? inspectReceiptDigest(outDir, lookdevRel) : null;

  const sweepRows = Array.isArray(results) ? results : Array.isArray(sw.parsed?.results) ? sw.parsed.results : [];
  const resultsByReq = new Map(sweepRows.map((r) => [String(r.requirement_id), r]));

  const bhRecords = Array.isArray(bh.parsed?.requirement_records) ? bh.parsed.requirement_records : [];
  const bhRow127 = bhRecords.find((r) => r && String(r.requirement_id) === "SWB5-127");
  const bh127Verdict =
    bh.verdict === "passed" && bhRow127 && String(bhRow127.verdict || "") === "passed"
      ? "passed"
      : String(bhRow127?.verdict || (bh.verdict !== "passed" ? bh.verdict : "failed"));
  const bh127Tier = String(bhRow127?.evidence_tier || bh.evidence_tier || "L0");

  const entries = ledgerIds.map((reqId) => {
    const is127 = reqId === "SWB5-127";
    const rPath = is127 ? "pre-cut-bughunt-probes.json" : sweepFilename;
    const rSha = is127 ? bh.sha256 : sw.sha256;
    const recorded = resultsByReq.get(reqId);
    let claimedVerdict;
    let claimedTier;
    if (is127) {
      // Intersect recorded SWB5-127 sweep verdict (when present) with pre-cut-bughunt-probes.json's real verdict!
      if (recorded) {
        claimedVerdict =
          recorded.verdict === "passed" && bh127Verdict === "passed"
            ? "passed"
            : recorded.verdict !== "passed"
              ? String(recorded.verdict)
              : bh127Verdict;
        claimedTier = String(recorded.evidence_tier || bh127Tier);
      } else {
        claimedVerdict = bh127Verdict;
        claimedTier = bh127Tier;
      }
    } else {
      claimedVerdict = recorded ? String(recorded.verdict || "failed") : "failed";
      claimedTier = recorded ? String(recorded.evidence_tier || "L0") : "L0";
    }
    return {
      requirement_id: reqId,
      receipt_path: rPath,
      declared_receipt_sha256: rSha,
      claimed_verdict: claimedVerdict,
      claimed_tier: claimedTier,
    };
  });

  const digestMeta = (d) => ({
    sha256: d.sha256,
    verdict: d.verdict,
    evidence_tier: d.evidence_tier,
    working_tree_dirty: d.working_tree_dirty,
  });

  const detachedDigests = {
    "win-brave-v5-webgpu-receipt.json": digestMeta(win),
    "browserstack-v5-matrix-receipt.json": digestMeta(bs),
    "pre-cut-bughunt-probes.json": digestMeta(bh),
    [sweepFilename]: digestMeta(sw),
  };
  if (hasLookdev && lookdev) {
    detachedDigests[lookdevRel] = digestMeta(lookdev);
  }

  const manifest = {
    schema: "jenevelle-v5-release-evidence-manifest/2",
    generated_at: new Date().toISOString(),
    candidate_commit: commit,
    candidate_tree: tree,
    working_tree_dirty: Boolean(dirty),
    detached_receipt_digests: detachedDigests,
    entries,
  };

  const body = JSON.stringify(manifest, null, 2) + "\n";
  fs.writeFileSync(path.join(outDir, "candidate-receipts-manifest.json"), body, "utf8");
  fs.writeFileSync(path.join(outDir, "release-evidence-manifest.json"), body, "utf8");
  return {
    manifestSha256: crypto.createHash("sha256").update(body, "utf8").digest("hex"),
    entriesCount: entries.length,
  };
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const args = process.argv.slice(2);
  let outDir = process.env.JENEVELLE_EXTERNAL_RECEIPTS_DIR || null;
  let sweepFilename = "v5-acceptance-sweep.json";
  let runId = process.env.JENEVELLE_RUN_ID || "jenevelle-v5-detached";
  for (let i = 0; i < args.length; i += 1) {
    if (args[i] === "--out-dir" && args[i + 1]) outDir = args[++i];
    else if (args[i] === "--sweep-file" && args[i + 1]) sweepFilename = args[++i];
    else if (args[i] === "--run-id" && args[i + 1]) runId = args[++i];
    else {
      console.error(`Unsupported or disallowed argument: ${args[i]}`);
      process.exit(64);
    }
  }
  if (!outDir) {
    console.error("Usage: node run-acceptance-sweep.mjs --out-dir <detached-receipts-dir> [--sweep-file v5-acceptance-sweep.json] [--run-id <id>]");
    process.exit(64);
  }
  outDir = path.resolve(outDir);
  fs.mkdirSync(outDir, { recursive: true });
  const sweepPath = path.join(outDir, sweepFilename);
  const gitHead = execFileSync("git", ["-C", INTEGRATION_ROOT, "rev-parse", "HEAD"], { encoding: "utf8" }).trim();
  const gitTree = execFileSync("git", ["-C", INTEGRATION_ROOT, "rev-parse", "HEAD^{tree}"], { encoding: "utf8" }).trim();
  const dirty = execFileSync("git", ["-C", INTEGRATION_ROOT, "status", "--porcelain", "--untracked-files=all"], { encoding: "utf8" }).trim().length > 0;

  const nativePath = process.env.JENEVELLE_NATIVE_RECEIPT || path.join(outDir, "win-brave-v5-webgpu-receipt.json");
  const cloudPath = process.env.JENEVELLE_CLOUD_RECEIPT || path.join(outDir, "browserstack-v5-matrix-receipt.json");
  const lookdevPath = process.env.JENEVELLE_LOOKDEV_EVAL || path.join(outDir, "lookdev-candidate-evaluation.json");
  const bughuntPath = path.join(outDir, "pre-cut-bughunt-probes.json");

  const results = [];
  const byCap = {};
  const byExactVerdict = {
    proved: 0, passed: 0, failed: 0, disproved: 0, counterexample: 0,
    timeout: 0, unknown: 0, unsupported: 0, cancelled: 0, "tool-error": 0,
  };
  let backingInfo = {
    lookdev: { path: lookdevPath, rel: "lookdev-candidate-evaluation.json", sha256: null },
    native: { path: nativePath, rel: "win-brave-v5-webgpu-receipt.json", sha256: null },
    cloud: { path: cloudPath, rel: "browserstack-v5-matrix-receipt.json", sha256: null },
    bughunt: { path: bughuntPath, rel: "pre-cut-bughunt-probes.json", sha256: null },
  };
  const env = {
    ...process.env,
    JENEVELLE_LOOKDEV_EVAL: lookdevPath,
    JENEVELLE_NATIVE_RECEIPT: nativePath,
    JENEVELLE_CLOUD_RECEIPT: cloudPath,
    JENEVELLE_EXTERNAL_RECEIPTS_DIR: outDir,
    JENEVELLE_EXPECTED_TREE: gitTree,
    JENEVELLE_EXPECTED_COMMIT: gitHead,
    SELUNE_NO_SCOPE: "1",
    GIT_NO_LAZY_FETCH: "1",
  };

  // `V5-R6-M01`: Universal withholding policy — ANY preflight, backing-receipt, check, or sealing failure
  // unconditionally removes BOTH release manifest aliases and writes a truthful failed sweep report.
  const failAndWithhold = (reason, detail = "", final127Exit = 1) => {
    removeReleaseManifestAliases(outDir);
    const failedReport = buildSweepReport(
      results,
      byCap,
      byExactVerdict,
      gitHead,
      gitTree,
      dirty,
      env,
      backingInfo,
      runId,
      { manifestsWithheld: true, manifestsWithheldReason: reason },
    );
    failedReport.verdict = "failed";
    if (detail) failedReport.withheld_detail = detail;
    writeSweepReportUnsealed(outDir, sweepPath, failedReport);
    if (detail) console.error(detail);
    console.log(
      `SWEEP_DONE verdict=failed total=${results.length} passed=${byExactVerdict.passed} failed=${failedReport.non_passing_requirements.length} dirty=${dirty} manifests_withheld=true sweep_sha256=${sha256File(sweepPath)} manifest_sha256=none final_swb5_127_exit=${final127Exit}`,
    );
    process.exit(1);
  };

  try {
    if (process.env.JENEVELLE_EXPECTED_TREE && process.env.JENEVELLE_EXPECTED_TREE !== gitTree) {
      failAndWithhold(
        "expected_tree_differs_from_live_git",
        `expected_tree_differs_from_live_git: ${process.env.JENEVELLE_EXPECTED_TREE} != ${gitTree}`,
      );
    }
    if (process.env.JENEVELLE_EXPECTED_COMMIT && process.env.JENEVELLE_EXPECTED_COMMIT !== gitHead) {
      failAndWithhold(
        "expected_commit_differs_from_live_git",
        `expected_commit_differs_from_live_git: ${process.env.JENEVELLE_EXPECTED_COMMIT} != ${gitHead}`,
      );
    }

    // Validate ALL required backing receipts upfront BEFORE writing or replacing any sweep output!
    const nativeCheck = inspectJsonObjectFile(nativePath);
    const cloudCheck = inspectJsonObjectFile(cloudPath);
    const bughuntCheck = inspectJsonObjectFile(bughuntPath);
    const lookdevRequired = Boolean(process.env.JENEVELLE_LOOKDEV_EVAL) || fs.existsSync(lookdevPath);
    const lookdevCheck = lookdevRequired ? inspectJsonObjectFile(lookdevPath) : { ok: true, sha256: null };

    backingInfo = {
      lookdev: { path: lookdevPath, rel: "lookdev-candidate-evaluation.json", sha256: lookdevCheck.ok ? lookdevCheck.sha256 : null },
      native: { path: nativePath, rel: "win-brave-v5-webgpu-receipt.json", sha256: nativeCheck.ok ? nativeCheck.sha256 : null },
      cloud: { path: cloudPath, rel: "browserstack-v5-matrix-receipt.json", sha256: cloudCheck.ok ? cloudCheck.sha256 : null },
      bughunt: { path: bughuntPath, rel: "pre-cut-bughunt-probes.json", sha256: bughuntCheck.ok ? bughuntCheck.sha256 : null },
    };

    const badBacking = [nativeCheck, cloudCheck, bughuntCheck, lookdevCheck].find((c) => !c.ok);
    if (badBacking) {
      failAndWithhold("backing_receipt_malformed_or_missing", badBacking.reason);
    }

    const ledger = loadRequirementsLedger();
    const ledgerIds = ledger.map((r) => r.id).sort();

    const runOne = (cap, req) => {
      const t0 = Date.now();
      const child = spawnSync(
        "bash",
        ["openspec/changes/jenevelle-v5/checks/requirement", cap, req],
        { cwd: INTEGRATION_ROOT, env, encoding: "utf8", stdio: ["ignore", "pipe", "pipe"], timeout: 180000 },
      );
      const elapsedMs = Date.now() - t0;
      const stdout = (child.stdout || "").trim();
      const stderr = (child.stderr || "").trim();
      const exitCode = child.status ?? -1;
      let verdict = exitCode === 0 ? "passed" : exitCode === 69 ? "unknown" : "failed";
      if (child.signal === "SIGTERM" || child.error?.code === "ETIMEDOUT") verdict = "timeout";
      const row = {
        requirement_id: req,
        capability: cap,
        scope: "implementation",
        exit_code: exitCode,
        verdict,
        evidence_tier: "L0",
        elapsed_ms: elapsedMs,
        stdout_tail: stdout.split(/\r?\n/).slice(-3).join(" | ").slice(0, 320),
        stderr_tail: stderr.split(/\r?\n/).slice(-3).join(" | ").slice(0, 320),
      };
      if (LOOKDEV_REQS.has(req) && backingInfo.lookdev.sha256) {
        row.backing_receipt_path = backingInfo.lookdev.rel;
        row.backing_receipt_sha256 = backingInfo.lookdev.sha256;
      } else if (cap === "native-webgpu-hardware-pipeline") {
        row.backing_receipt_path = backingInfo.native.rel;
        row.backing_receipt_sha256 = backingInfo.native.sha256;
      } else if (cap === "browserstack-cross-os-gpu-matrix") {
        row.backing_receipt_path = backingInfo.cloud.rel;
        row.backing_receipt_sha256 = backingInfo.cloud.sha256;
      } else if (req === "SWB5-127") {
        row.backing_receipt_path = backingInfo.bughunt.rel;
        row.backing_receipt_sha256 = backingInfo.bughunt.sha256;
      }
      return row;
    };

    const first61 = ledger.filter((r) => r.id !== "SWB5-127");
    const req127 = ledger.find((r) => r.id === "SWB5-127");

    for (const item of first61) {
      const row = runOne(item.capability, item.id);
      results.push(row);
      byExactVerdict[row.verdict] = (byExactVerdict[row.verdict] || 0) + 1;
      if (!byCap[item.capability]) byCap[item.capability] = { total: 0, passed: 0, failed: 0, unknown: 0 };
      byCap[item.capability].total += 1;
      if (row.verdict === "passed") byCap[item.capability].passed += 1;
      else if (row.verdict === "unknown") byCap[item.capability].unknown += 1;
      else byCap[item.capability].failed += 1;
      console.log(`[${results.length}/${ledger.length}] ${item.capability} ${item.id} -> exit=${row.exit_code} verdict=${row.verdict} (${row.elapsed_ms}ms)`);
    }

    const record127Row = (row) => {
      results.push(row);
      byExactVerdict[row.verdict] = (byExactVerdict[row.verdict] || 0) + 1;
      if (!byCap[req127.capability]) byCap[req127.capability] = { total: 0, passed: 0, failed: 0, unknown: 0 };
      byCap[req127.capability].total += 1;
      if (row.verdict === "passed") byCap[req127.capability].passed += 1;
      else if (row.verdict === "unknown") byCap[req127.capability].unknown += 1;
      else byCap[req127.capability].failed += 1;
      console.log(`[${results.length}/${ledger.length}] ${req127.capability} ${req127.id} -> exit=${row.exit_code} verdict=${row.verdict} (${row.elapsed_ms}ms)`);
    };

    const first61AllPassed = results.length === first61.length && results.every((r) => r.verdict === "passed");

    if (dirty || !first61AllPassed) {
      const withheldReason = dirty
        ? "live_git_working_tree_dirty_forbidden"
        : "sweep_has_non_passing_requirements";
      writeSweepReportUnsealed(
        outDir,
        sweepPath,
        buildSweepReport(results, byCap, byExactVerdict, gitHead, gitTree, dirty, env, backingInfo, runId, {
          manifestsWithheld: true,
          manifestsWithheldReason: withheldReason,
        }),
      );
      const row127 = runOne(req127.capability, req127.id);
      record127Row(row127);
      failAndWithhold(withheldReason, "", row127.exit_code);
    }

    // Clean checkout + 61/61 passed: remove prior manifest aliases BEFORE writing intermediate sweep,
    // then publish matching manifests so SWB5-127 can verify live bytes with zero stale-alias window (`V5-R6-M01`).
    writeSweepReportUnsealed(
      outDir,
      sweepPath,
      buildSweepReport(results, byCap, byExactVerdict, gitHead, gitTree, false, env, backingInfo, runId, {
        manifestsWithheld: false,
      }),
    );
    writeDetachedManifests(outDir, gitHead, gitTree, ledgerIds, sweepFilename, false, results);

    const row127 = runOne(req127.capability, req127.id);
    record127Row(row127);

    if (row127.verdict !== "passed") {
      failAndWithhold("swb5_127_failed", "", row127.exit_code);
    }

    // Remove intermediate manifest aliases BEFORE overwriting sweepPath with final 62/62 sweep,
    // then re-seal manifests to exact final SHA-256s (`V5-R6-M01`).
    const finalReport = buildSweepReport(
      results,
      byCap,
      byExactVerdict,
      gitHead,
      gitTree,
      false,
      env,
      backingInfo,
      runId,
      { manifestsWithheld: false },
    );
    writeSweepReportUnsealed(outDir, sweepPath, finalReport);
    const sealed = writeDetachedManifests(outDir, gitHead, gitTree, ledgerIds, sweepFilename, false, results);

    // Re-verify SWB5-127 directly against the FINAL sealed 62/62 sweep + manifest
    const finalCheck127 = runOne(req127.capability, req127.id);
    const overallOk = finalReport.verdict === "passed" && finalCheck127.exit_code === 0;
    if (!overallOk) {
      failAndWithhold("final_swb5_127_replay_failed", "", finalCheck127.exit_code);
    }
    console.log(
      `SWEEP_DONE verdict=passed total=${results.length} passed=${byExactVerdict.passed} failed=0 dirty=false sweep_sha256=${sha256File(sweepPath)} manifest_sha256=${sealed.manifestSha256} final_swb5_127_exit=${finalCheck127.exit_code}`,
    );
    process.exit(0);
  } catch (err) {
    const msg = String(err?.message || err);
    const reason = /backing_receipt/i.test(msg)
      ? "backing_receipt_malformed_or_missing"
      : "sweep_sealing_exception";
    failAndWithhold(reason, msg, 1);
  }
}
