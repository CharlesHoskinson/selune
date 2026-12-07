#!/usr/bin/env node
// Wave 3 (`N10-C`) Pre-Cut Production-Path Bug-Hunt Probes (`WD-SF-016`).
// Exercises every production entry point and changed boundary across all 10 v5
// packages + host-agnostic BrowserStack runner + strict-CSP browser shell with
// adversarial edge inputs (NaN/Inf, zero-stride, INT32 overflow, >16 fragment
// units, stale generation, double-destroy, missing env credentials, CSP
// injection, tampered deferred manifest, verdict/tier inflation) and writes
// structured candidate-tree evidence to `receipts/jenevelle-v5/n10/pre-cut-bughunt-probes.json`
// ready for independent cross-family verifier classification.

import { execFileSync, spawnSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
import {
  INTEGRATION_ROOT,
  JENEVELLE_LIB_DIR,
  getGitTreeInfo,
  installPageTelemetry,
  launchBrowser,
  sha256File,
} from "../browser-harness.mjs";
import { runDeterministicNegativeControls } from "../loader-budget.mjs";
import { startServer } from "../server.mjs";

const ALLOWED_CROSS_FAMILY_CLASSES = Object.freeze([
  "REAL-ON-PATH",
  "OFF-PATH",
  "MITIGATED",
  "FALSE",
  "UNVERIFIABLE",
]);

function runBrowserStackMissingEnvProbe() {
  const runnerPath = path.join(INTEGRATION_ROOT, "tools/jenevelle-v5-browserstack/run-cloud-matrix.mjs");
  const entryWrapperPath = path.join(INTEGRATION_ROOT, "tools/jenevelle-v5-browserstack/run.mjs");
  if (!fs.existsSync(runnerPath)) {
    return {
      probe_id: "BH-008-cloud-missing-env",
      boundary: "browserstack_credential_boundary",
      entry_point: "tools/jenevelle-v5-browserstack/run-cloud-matrix.mjs --live-matrix",
      adversarial_input: "Empty/absent BROWSERSTACK_USERNAME and BROWSERSTACK_ACCESS_KEY with closed stdin in --live-matrix mode",
      expected_behavior: "Exit 1, emit unknown + blocked=true + reason=credential_environment_missing with 8 blocked rows and 0 session/retry/prompt counters",
      observed_behavior: "runner_file_missing",
      raw_verdict: "failed",
      defect_detected_by_probe: true,
      verifier_classification: "PENDING_CROSS_FAMILY_CLASSIFICATION",
    };
  }
  const cleanEnv = { ...process.env };
  delete cleanEnv.BROWSERSTACK_USERNAME;
  delete cleanEnv.BROWSERSTACK_ACCESS_KEY;
  const scratchOut = `/home/charl/.cache/ai-scratch/v5-bughunt-bs-${process.pid}.json`;
  fs.mkdirSync(path.dirname(scratchOut), { recursive: true });
  const child = spawnSync("node", [runnerPath, "--live-matrix", "--out", scratchOut], {
    cwd: INTEGRATION_ROOT,
    env: cleanEnv,
    stdio: ["ignore", "pipe", "pipe"],
    encoding: "utf8",
    timeout: 30000,
  });
  let parsed = null;
  if (fs.existsSync(scratchOut)) {
    try {
      parsed = JSON.parse(fs.readFileSync(scratchOut, "utf8"));
    } catch {
      parsed = null;
    }
    fs.rmSync(scratchOut, { force: true });
  }
  if (!parsed && child.stdout) {
    try {
      parsed = JSON.parse(child.stdout.trim());
    } catch {
      parsed = null;
    }
  }
  const runnerSrc =
    fs.readFileSync(runnerPath, "utf8") +
    (fs.existsSync(entryWrapperPath) ? fs.readFileSync(entryWrapperPath, "utf8") : "");
  const zeroKeyringCoupling = !/gnome-keyring|secret-tool|secret-form-keyring|\bodin\b/i.test(runnerSrc);
  const rows = Array.isArray(parsed?.rows) ? parsed.rows : [];
  const allEightBlocked =
    rows.length === 8 &&
    rows.every(
      (r) =>
        r.verdict === "unknown" &&
        r.blocked === true &&
        r.started === false &&
        r.reason === "credential_environment_missing",
    );
  const zeroCounters =
    parsed?.counters?.session_requests === 0 &&
    parsed?.counters?.launcher_retries === 0 &&
    parsed?.counters?.secret_prompts === 0 &&
    parsed?.runner_result?.session_requests === 0 &&
    parsed?.runner_result?.retries === 0 &&
    parsed?.runner_result?.secret_prompts === 0 &&
    parsed?.live_sessions_started === 0;
  const handledSafely =
    zeroKeyringCoupling &&
    child.status === 1 &&
    parsed?.verdict === "unknown" &&
    parsed?.blocked === true &&
    parsed?.reason === "credential_environment_missing" &&
    allEightBlocked &&
    zeroCounters;

  return {
    probe_id: "BH-008-cloud-missing-env",
    boundary: "browserstack_credential_boundary",
    entry_point: "tools/jenevelle-v5-browserstack/run-cloud-matrix.mjs --live-matrix",
    adversarial_input: "Absent BROWSERSTACK_USERNAME & BROWSERSTACK_ACCESS_KEY with closed stdin in --live-matrix mode",
    expected_behavior: "Exit 1, record unknown + blocked=true + reason=credential_environment_missing, 8 blocked rows, 0 session_requests/retries/secret_prompts, zero host/keyring coupling",
    observed_behavior: JSON.stringify({
      exit_code: child.status,
      verdict: parsed?.verdict || null,
      blocked: parsed?.blocked ?? null,
      reason: parsed?.reason || null,
      blocked_rows_count: rows.length,
      all_eight_blocked: allEightBlocked,
      counters: parsed?.counters || null,
      live_sessions_started: parsed?.live_sessions_started ?? null,
      zero_host_keyring_coupling: zeroKeyringCoupling,
    }),
    raw_verdict: handledSafely ? "passed" : "failed",
    defect_detected_by_probe: !handledSafely,
    verifier_classification: "PENDING_CROSS_FAMILY_CLASSIFICATION",
  };
}

function runMoonPackageAdversarialProbe(probeId, boundary, pkg, desc, inputDesc) {
  const scratch = `/home/charl/.cache/ai-scratch/v5-bughunt-${probeId}-${process.pid}`;
  fs.mkdirSync(scratch, { recursive: true });
  try {
    const out = execFileSync(
      "moon",
      ["test", "--frozen", "--deny-warn", "--target", "js", "--target-dir", scratch, "-p", pkg],
      { cwd: JENEVELLE_LIB_DIR, encoding: "utf8", stdio: ["ignore", "pipe", "pipe"] },
    ).trim();
    const m = /Total tests:\s*(\d+),\s*passed:\s*(\d+),\s*failed:\s*(\d+)/.exec(out);
    const total = m ? Number(m[1]) : 0;
    const passed = m ? Number(m[2]) : 0;
    const failed = m ? Number(m[3]) : 1;
    const ok = total > 0 && failed === 0 && passed === total;
    return {
      probe_id: probeId,
      boundary,
      entry_point: pkg,
      adversarial_input: inputDesc,
      expected_behavior: desc,
      observed_behavior: out.split(/\r?\n/).pop() || out,
      raw_verdict: ok ? "passed" : "failed",
      defect_detected_by_probe: !ok,
      verifier_classification: "PENDING_CROSS_FAMILY_CLASSIFICATION",
    };
  } catch (err) {
    return {
      probe_id: probeId,
      boundary,
      entry_point: pkg,
      adversarial_input: inputDesc,
      expected_behavior: desc,
      observed_behavior: String(err?.message || err).slice(0, 200),
      raw_verdict: "failed",
      defect_detected_by_probe: true,
      verifier_classification: "PENDING_CROSS_FAMILY_CLASSIFICATION",
    };
  } finally {
    fs.rmSync(scratch, { recursive: true, force: true });
  }
}

async function runCompiledBridgeAndBrowserProbes(bridgeJsPath) {
  const probes = [];
  const git = getGitTreeInfo(INTEGRATION_ROOT);
  const h = "a".repeat(64);

  // Probe BH-009: Compiled 10-package MoonBit JS bridge adversarial edge inputs (`V5-R1-C01`, `V5-R1-H02`, `V5-R2-C01`)
  const mod = await import(pathToFileURL(bridgeJsPath).href);
  const h2 = "b".repeat(64);
  const rPath = "pre-cut-bughunt-probes.json";
  const pureWebgl2 = JSON.parse(mod.v5_assemble_candidate_json("webgl2", git.tree, h, h, h, 1));
  const badGen = JSON.parse(mod.v5_assemble_candidate_json("webgpu", git.tree, h, h, h, 0));
  const negGen = JSON.parse(mod.v5_assemble_candidate_json("webgpu", git.tree, h, h, h, -5));
  const badTree = JSON.parse(mod.v5_assemble_candidate_json("webgpu", "not-a-git-tree", h, h, h, 1));
  const badDigest = JSON.parse(mod.v5_assemble_candidate_json("webgpu", git.tree, "ZZZZ", h, h, 1));
  const evInflate = JSON.parse(mod.v5_admit_evidence_json("SWB5-081", "SWB5-081", git.tree, git.tree, "implementation", "implementation", "unknown", "passed", "L0", "L0", rPath, rPath, h, h));
  const evProvedL1 = JSON.parse(mod.v5_admit_evidence_json("SWB5-011", "SWB5-011", git.tree, git.tree, "implementation", "implementation", "proved", "proved", "L1", "L1", rPath, rPath, h, h));
  const evStaleTree = JSON.parse(mod.v5_admit_evidence_json("SWB5-124", "SWB5-124", git.tree, "0".repeat(40), "implementation", "implementation", "passed", "passed", "L0", "L0", rPath, rPath, h, h));
  const evTierUpgrade = JSON.parse(mod.v5_admit_evidence_json("SWB5-124", "SWB5-124", git.tree, git.tree, "implementation", "implementation", "passed", "passed", "L0", "L2", rPath, rPath, h, h));
  const evScopeMismatch = JSON.parse(mod.v5_admit_evidence_json("SWB5-127", "SWB5-127", git.tree, git.tree, "implementation", "model", "passed", "passed", "L0", "L0", rPath, rPath, h, h));
  const evPathMismatch = JSON.parse(mod.v5_admit_evidence_json("SWB5-127", "SWB5-127", git.tree, git.tree, "implementation", "implementation", "passed", "passed", "L0", "L0", rPath, "other.json", h, h));
  const evDigestMismatch = JSON.parse(mod.v5_admit_evidence_json("SWB5-127", "SWB5-127", git.tree, git.tree, "implementation", "implementation", "passed", "passed", "L0", "L0", rPath, rPath, h, h2));
  const evReqSub = JSON.parse(mod.v5_admit_evidence_json("SWB5-127", "SWB5-001", git.tree, git.tree, "implementation", "implementation", "passed", "passed", "L0", "L0", rPath, rPath, h, h));
  const sampleItem = {
    requirement_id: "SWB5-127",
    observed_requirement_id: "SWB5-127",
    receipt_tree: git.tree,
    expected_scope: "implementation",
    observed_scope: "implementation",
    observed_verdict: "passed",
    claimed_verdict: "passed",
    observed_tier: "L0",
    claimed_tier: "L0",
    expected_receipt_path: rPath,
    receipt_path: rPath,
    declared_receipt_sha256: h,
    rehashed_receipt_sha256: h,
  };
  const evDup = JSON.parse(mod.v5_assemble_release_evidence_json(git.tree, JSON.stringify(["SWB5-127"]), JSON.stringify([sampleItem, sampleItem])));
  const evMissing = JSON.parse(mod.v5_assemble_release_evidence_json(git.tree, JSON.stringify(["SWB5-126", "SWB5-127"]), JSON.stringify([sampleItem])));

  const bridgeAllRefused =
    pureWebgl2.ok === true &&
    pureWebgl2.hardware_evidence_class === "unknown" &&
    badGen.ok === false &&
    negGen.ok === false &&
    badTree.ok === false &&
    badDigest.ok === false &&
    evInflate.ok === false &&
    evProvedL1.ok === false &&
    evStaleTree.ok === false &&
    evTierUpgrade.ok === false &&
    evScopeMismatch.ok === false &&
    evScopeMismatch.reason === "scope_mismatch" &&
    evPathMismatch.ok === false &&
    evPathMismatch.reason === "receipt_path_mismatch" &&
    evDigestMismatch.ok === false &&
    evDigestMismatch.reason === "receipt_digest_mismatch" &&
    evReqSub.ok === false &&
    evReqSub.reason === "requirement_id_mismatch" &&
    evDup.ok === false &&
    evDup.reason === "duplicate_requirement_id" &&
    evMissing.ok === false &&
    evMissing.reason === "missing_ledger_requirement";

  probes.push({
    probe_id: "BH-009-compiled-bridge-boundaries",
    boundary: "v5_browser_bridge_and_evidence_gate",
    entry_point: "hoskinson/jenevelle/v5_browser/bridge (v5_assemble_candidate_json, v5_admit_evidence_json, v5_assemble_release_evidence_json)",
    adversarial_input: "Unobserved webgl2 pure plan, generation=0/-5, invalid tree hex, non-hex SHA-256, unknown->passed inflation, proved@L1, stale tree, L0->L2 tier upgrade, scope/path/digest/requirement_id mismatch, duplicate & missing ledger rows",
    expected_behavior: "Pure unobserved plan stays unknown; all 14 adversarial calls return typed ok=false refusals via v5_render and v5_proofs::can_attach_evidence",
    observed_behavior: JSON.stringify({
      pureWebgl2Class: pureWebgl2.hardware_evidence_class,
      badGen: badGen.error,
      negGen: negGen.error,
      badTree: badTree.error,
      badDigest: badDigest.error,
      evInflate: evInflate.reason,
      evProvedL1: evProvedL1.reason,
      evStaleTree: evStaleTree.reason,
      evTierUpgrade: evTierUpgrade.reason,
      evScopeMismatch: evScopeMismatch.reason,
      evPathMismatch: evPathMismatch.reason,
      evDigestMismatch: evDigestMismatch.reason,
      evReqSub: evReqSub.reason,
      evDup: evDup.reason,
      evMissing: evMissing.reason,
    }),
    raw_verdict: bridgeAllRefused ? "passed" : "failed",
    defect_detected_by_probe: !bridgeAllRefused,
    verifier_classification: "PENDING_CROSS_FAMILY_CLASSIFICATION",
  });

  // Probe BH-010: Deterministic eager-edge, over-cap, over-delta, omitted-worker controls
  const ncDet = runDeterministicNegativeControls();
  probes.push({
    probe_id: "BH-010-loader-closure-negative-controls",
    boundary: "deferred_loader_closure_and_16384_cap",
    entry_point: "tools/jenevelle-v5-qa/loader-budget.mjs",
    adversarial_input: "Deferred shader/recovery static & dynamic eager import under cap, >16384 B PRNG payload, >147 B delta under cap, omitted worker bootstrap",
    expected_behavior: "All 5 closure fault controls rejected cleanly",
    observed_behavior: JSON.stringify({
      ok: ncDet.ok,
      shader_edge: ncDet.eager_edge_shader_under_cap.rejected,
      recovery_edge: ncDet.eager_edge_recovery_under_cap.rejected,
      over_cap: ncDet.oversized_over_16384.rejected,
      over_delta: ncDet.over_delta_147_under_cap.rejected,
      omitted_worker: ncDet.omitted_worker_bootstrap.rejected,
    }),
    raw_verdict: ncDet.ok ? "passed" : "failed",
    defect_detected_by_probe: !ncDet.ok,
    verifier_classification: "PENDING_CROSS_FAMILY_CLASSIFICATION",
  });

  // Probe BH-011: Live browser CSP inline-style injection + tampered manifest root digest
  const srv = await startServer(0);
  const launched = await launchBrowser("chromium");
  try {
    // 11a. Inline style injection under strict CSP MUST trigger securitypolicyviolation
    const ctxCsp = await launched.browser.newContext();
    const pageCsp = await ctxCsp.newPage();
    const telCsp = await installPageTelemetry(pageCsp, { engine: launched.engine });
    await pageCsp.goto(`${srv.baseUrl}/neg/csp-inline-style`, { waitUntil: "load" });
    await telCsp.drainCspEvents();
    const cspCaught = telCsp.applicationCspViolations.length >= 1;
    await ctxCsp.close();

    // 11b. Tampered deferred manifest MUST be refused by SubtleCrypto root digest check
    const ctxTamper = await launched.browser.newContext();
    const pageTamper = await ctxTamper.newPage();
    await pageTamper.goto(`${srv.baseUrl}/app_fast?tamperManifest=1`, { waitUntil: "load" });
    await pageTamper.waitForFunction(() => Boolean(window.__jenevelleV5State?.refusal), { timeout: 10000 });
    const tamperState = await pageTamper.evaluate(() => window.__jenevelleV5State);
    const tamperRefused =
      !tamperState.manifestVerified &&
      tamperState.admittedDeferred.length === 0 &&
      String(tamperState.refusal || "").includes("manifest_root_digest_mismatch");
    await ctxTamper.close();

    const ok = cspCaught && tamperRefused;
    probes.push({
      probe_id: "BH-011-browser-csp-and-manifest-tamper",
      boundary: "browser_strict_csp_and_deferred_manifest_root",
      entry_point: "tools/jenevelle-v5-qa/server.mjs + integration/stub/v5-shell-core.mjs",
      adversarial_input: "Application inline <style> injection (/neg/csp-inline-style) and mutated deferred manifest JSON (?tamperManifest=1)",
      expected_behavior: "Strict CSP blocks inline style with application securitypolicyviolation; SubtleCrypto refuses tampered manifest with 0 deferred chunks admitted",
      observed_behavior: JSON.stringify({
        csp_violations_detected: telCsp.applicationCspViolations.length,
        tamper_manifest_verified: tamperState.manifestVerified,
        tamper_admitted_deferred: tamperState.admittedDeferred.length,
        tamper_refusal: tamperState.refusal,
      }),
      raw_verdict: ok ? "passed" : "failed",
      defect_detected_by_probe: !ok,
      verifier_classification: "PENDING_CROSS_FAMILY_CLASSIFICATION",
    });
  } finally {
    await launched.browser.close();
    await srv.close();
  }

  return probes;
}

export async function runPreCutBugHuntProbes(bridgeJsPath, outPath) {
  const git = getGitTreeInfo(INTEGRATION_ROOT);
  const probes = [
    runMoonPackageAdversarialProbe(
      "BH-001-material-nan-ext-refusal",
      "material_decode_and_extension_refusal",
      "hoskinson/jenevelle/v5_material",
      "Refuse NaN/Inf factors, invalid ranges, unsupported extensionsRequired, malformed textures while preserving active material",
      "NaN/Inf material factors, out-of-range alphaCutoff/roughness, unsupported extensionsRequired, malformed slot ordinals",
    ),
    runMoonPackageAdversarialProbe(
      "BH-002-shader-abi-zero-stride-max-units",
      "shader_abi_packing_and_unit_budget",
      "hoskinson/jenevelle/v5_shader",
      "Refuse align=0, stride<record_len, INT32 overflow, >16 fragment units, duplicate samplers, non-zero reserved padding, wrong clip-Z / extra GL V-flip",
      "zero-stride, INT32_MAX offset overflow, 17-unit over-budget variant, duplicated sampler index, wrong WebGPU clip-Z, extra WebGL2 V-flip",
    ),
    runMoonPackageAdversarialProbe(
      "BH-003-lighting-csm-shadow-overflow",
      "lighting_culling_csm_and_shadow_bias",
      "hoskinson/jenevelle/v5_lighting",
      "Enforce bounded light priority/ID tie-break, refuse >max_shadow_layers, detect acne/peter-panning under forced-zero/excess bias, enforce generation ownership",
      "oversized light list with tied priorities, shadow slice count over cap, stale generation claim, forced-zero and forced-excess bias",
    ),
    runMoonPackageAdversarialProbe(
      "BH-004-ibl-rgbe-clamp-and-budget",
      "ibl_rgbe_decode_pmrem_and_half_float_clamp",
      "hoskinson/jenevelle/v5_ibl",
      "Refuse truncated/malformed RGBE and over-budget bakes, clamp finite >65504 components with exact count, reject stale generation, keep analytic non-blank fallback",
      "truncated RGBE scanlines, byte-budget overflow (+1 B), finite >65504 sun impulse, stale environment generation, blank environment mutant",
    ),
    runMoonPackageAdversarialProbe(
      "BH-005-postfx-graph-feedback-and-srgb",
      "hdr_post_graph_msaa_ssao_bloom_tonemap",
      "hoskinson/jenevelle/v5_postfx",
      "Refuse cyclic graph, R/W attachment feedback, post before final resolve, unsupported HDR renderability, stale target generation, double-sRGB mutant",
      "cyclic pass edge, read/write attachment feedback, opaque resolve used as final, incomplete FBO probe, double-sRGB encoding fault",
    ),
    runMoonPackageAdversarialProbe(
      "BH-006-lookdev-identity-and-envelope",
      "lookdev_capture_pairing_and_calibration",
      "hoskinson/jenevelle/v5_lookdev",
      "Reject mismatched capture identity, missing cross-renderer pairs, overlapping P>=N envelope (returns unknown), and verify 4 single-fault controls + RC4 carry-forward",
      "omitted color profile, missing T0/B0 cross pair, overlapping P>=N scores, +1/3 stop exposure, double sRGB, sheen removal, +2 texel shadow shift",
    ),
    runMoonPackageAdversarialProbe(
      "BH-007-webgpu-hw-double-destroy-and-spoof",
      "native_webgpu_qualification_and_loss_recovery",
      "hoskinson/jenevelle/v5_webgpu_hw",
      "Classify software renderer as software_webgpu even when isFallbackAdapter=false, reject missing fallback flag or uncorroborated graphics, refuse retired/double-destroyed handles",
      "software renderer token with isFallbackAdapter=false, null isFallbackAdapter, retired/stale generation submission, unreplaced canvas after startup loss",
    ),
    runBrowserStackMissingEnvProbe(),
    ...(await runCompiledBridgeAndBrowserProbes(bridgeJsPath)),
    runMoonPackageAdversarialProbe(
      "BH-012-proof-kernels-overflow-boundaries",
      "proved_policy_kernels_v5_proofs",
      "hoskinson/jenevelle/v5_proofs",
      "Verify all 8 dual-prelude proved kernels refuse negative/zero/INT32_MAX overflow inputs, overlapping slices, and verdict/tier inflation",
      "INT32_MAX alignment/offset wraparound, zero alignment, overlapping slice intervals, proved@L1, tree/scope mismatch",
    ),
  ];

  const defectsFound = probes.filter((p) => p.defect_detected_by_probe);
  const verdict = defectsFound.length === 0 ? "passed" : "failed";

  const passedCount = probes.filter((p) => p.raw_verdict === "passed").length;
  const report = {
    schema: "jenevelle-v5-precut-bughunt-probes/2",
    gate: "WD-SF-016",
    run_id: "jenevelle-v5-impl-20261206",
    task_id: "N10-C",
    worker: "worker-10",
    wave: 3,
    generated_at: new Date().toISOString(),
    candidate_commit: git.commit,
    candidate_tree: git.tree,
    git_head: git.commit,
    git_tree: git.tree,
    working_tree_dirty: git.dirty,
    verdict,
    evidence_tier: "L0",
    cross_family_classification_status: "ready_for_independent_verifier",
    allowed_verifier_classifications: ALLOWED_CROSS_FAMILY_CLASSES,
    total_probes: probes.length,
    probes_passed: passedCount,
    probes_with_defect_detected: defectsFound.length,
    // Explicit per-requirement record consumed by SWB5-127 (`V5-R2-C01`)
    requirement_records: [
      {
        requirement_id: "SWB5-127",
        capability: "render-contracts-and-release",
        scope: "implementation",
        verdict: defectsFound.length === 0 && passedCount === probes.length ? "passed" : "failed",
        evidence_tier: "L0",
        probes_total: probes.length,
        probes_passed: passedCount,
        defects_detected: defectsFound.length,
      },
    ],
    production_entry_points_exercised: probes.map((p) => p.entry_point),
    probes,
  };

  if (outPath) {
    fs.mkdirSync(path.dirname(path.resolve(outPath)), { recursive: true });
    fs.writeFileSync(outPath, JSON.stringify(report, null, 2) + "\n", "utf8");
  }
  return report;
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const args = process.argv.slice(2);
  let bridgePath = path.join(INTEGRATION_ROOT, "tools/jenevelle-v5-qa/integration/deferred/v5-browser-bridge.mjs");
  let outPath = path.join(INTEGRATION_ROOT, "receipts/jenevelle-v5/n10/pre-cut-bughunt-probes.json");
  for (let i = 0; i < args.length; i += 1) {
    if (args[i] === "--bridge" && args[i + 1]) bridgePath = args[++i];
    else if (args[i] === "--out" && args[i + 1]) outPath = args[++i];
  }
  const rep = await runPreCutBugHuntProbes(bridgePath, outPath);
  console.log(
    `verdict=${rep.verdict} gate=WD-SF-016 probes=${rep.total_probes} passed=${rep.probes_passed} defects=${rep.probes_with_defect_detected}`,
  );
  process.exit(rep.verdict === "passed" ? 0 : 1);
}
