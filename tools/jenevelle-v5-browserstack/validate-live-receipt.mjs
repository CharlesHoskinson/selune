#!/usr/bin/env node
/**
 * Jenevelle v5 Live BrowserStack Matrix Receipt Validator (`SWB5-104..106`, `V5-R1-C02`)
 *
 * Strictly host-agnostic (OR-05). Enforces candidate-tree, clean-working-tree,
 * compiled bridge, contract, and fixture SHA-256 binding before granting
 * candidate credit to any live BrowserStack receipt (`WD-SF-004`, `WD-SF-015`).
 * Supports detached receipts via `--receipt PATH` or `JENEVELLE_CLOUD_RECEIPT`.
 */

import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

import {
  L0_ALLOWED_VERDICTS,
  classifyObservedRenderer,
  loadCspCaptureContract,
  loadMatrixPlan,
  validateMatrixCompleteness,
} from "./launcher-seam.mjs";
import {
  MATRIX_RUN_SCHEMA_V2,
  buildOrResolveCompiledV5Bridge,
  computeCanonicalCloudPins,
  getCandidateGitIdentity,
} from "./run-cloud-matrix.mjs";

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const INTEGRATION_ROOT = path.resolve(__dirname, "../..");
const DEFAULT_LIVE_RECEIPT = path.join(
  INTEGRATION_ROOT,
  "receipts/jenevelle-v5/n08/browserstack-v5-matrix-receipt.json"
);

const SHA1_40_RE = /^[0-9a-f]{40}$/;
const SHA256_RE = /^[0-9a-f]{64}$/;

export function validateLiveMatrixReceipt(receipt, reqId, opts = {}) {
  const plan = loadMatrixPlan();
  const cspContract = loadCspCaptureContract();
  const liveGit = opts.liveGit || getCandidateGitIdentity(INTEGRATION_ROOT);
  const expectedCommit = opts.expectedCommit || liveGit.candidate_commit;
  const expectedTree = opts.expectedTree || liveGit.candidate_tree;
  const livePins = opts.livePins || computeCanonicalCloudPins();
  const expectedBridgeSha256 = opts.expectedBridgeSha256 || null;
  const errors = [];

  if (!receipt || typeof receipt !== "object") {
    return { ok: false, errors: ["invalid_receipt_object"] };
  }

  // 1. Strict v2 schema, candidate-commit, candidate-tree & clean-tree binding (V5-R1-C02, V5-R2-M02, WD-SF-004).
  if (receipt.schema !== MATRIX_RUN_SCHEMA_V2) {
    errors.push(`invalid_receipt_schema:${receipt.schema || "missing"}:expected_${MATRIX_RUN_SCHEMA_V2}`);
  }
  if (!SHA1_40_RE.test(String(expectedCommit || ""))) {
    errors.push("invalid_expected_candidate_commit");
  }
  if (!SHA1_40_RE.test(String(expectedTree || ""))) {
    errors.push("invalid_expected_candidate_tree");
  }
  if (!SHA1_40_RE.test(String(receipt.candidate_commit || ""))) {
    errors.push("missing_or_invalid_candidate_commit");
  } else if (receipt.candidate_commit !== expectedCommit) {
    errors.push(
      `candidate_commit_mismatch:receipt=${receipt.candidate_commit}:expected=${expectedCommit}`
    );
  }
  if (!SHA1_40_RE.test(String(receipt.candidate_tree || ""))) {
    errors.push("missing_candidate_tree");
  } else if (receipt.candidate_tree !== expectedTree) {
    errors.push(
      `candidate_tree_mismatch:receipt=${receipt.candidate_tree}:live=${expectedTree}`
    );
  }

  if (receipt.working_tree_dirty !== false) {
    errors.push(`receipt_from_dirty_working_tree:${String(receipt.working_tree_dirty)}`);
  }
  if (opts.requireCleanCheckout !== false && liveGit.working_tree_dirty === true) {
    errors.push("live_checkout_dirty_cannot_grant_clean_candidate_credit");
  }

  // 2. Exact contract, build, and fixture SHA-256 digest binding.
  if (receipt.matrix_plan_sha256 !== livePins.matrix_plan_sha256) {
    errors.push(
      `matrix_plan_sha256_mismatch:receipt=${receipt.matrix_plan_sha256}:live=${livePins.matrix_plan_sha256}`
    );
  }
  if (receipt.abi_descriptor_sha256 !== livePins.abi_descriptor_sha256) {
    errors.push(
      `abi_descriptor_sha256_mismatch:receipt=${receipt.abi_descriptor_sha256}:live=${livePins.abi_descriptor_sha256}`
    );
  }
  if (receipt.csp_capture_contract_sha256 !== livePins.csp_capture_contract_sha256) {
    errors.push(
      `csp_capture_contract_sha256_mismatch:receipt=${receipt.csp_capture_contract_sha256}:live=${livePins.csp_capture_contract_sha256}`
    );
  }

  if (!SHA256_RE.test(String(receipt.bridge_sha256 || ""))) {
    errors.push("missing_or_invalid_bridge_sha256");
  } else if (expectedBridgeSha256 && receipt.bridge_sha256 !== expectedBridgeSha256) {
    errors.push(
      `bridge_sha256_mismatch:receipt=${receipt.bridge_sha256}:live=${expectedBridgeSha256}`
    );
  }

  const fd = receipt.fixture_digests || null;
  if (!fd || typeof fd !== "object") {
    errors.push("missing_fixture_digests");
  } else {
    for (const key of [
      "bootstrap_script_sha256",
      "viewport_script_sha256",
      "asymmetric_rig_glb_sha256",
      "asymmetric_rig_meta_sha256",
      "server_mjs_sha256",
      "browser_harness_mjs_sha256",
    ]) {
      const expected = livePins.fixture_digests[key];
      if (!expected || fd[key] !== expected) {
        errors.push(`fixture_digest_mismatch:${key}:receipt=${fd[key]}:live=${expected}`);
      }
    }
    if (!SHA256_RE.test(String(fd.cloud_candidate_html_sha256 || ""))) {
      errors.push("missing_or_invalid_cloud_candidate_html_sha256");
    }
  }

  // 3. Structural L0, sequential concurrency, live session count, and tunnel teardown checks.
  if (receipt.evidence_tier !== "L0") {
    errors.push(`invalid_evidence_tier:${receipt.evidence_tier}`);
  }
  if (receipt.concurrency !== 1 || receipt.max_concurrent_sessions !== 1) {
    errors.push(`invalid_concurrency:${receipt.concurrency}/${receipt.max_concurrent_sessions}`);
  }
  if (typeof receipt.live_sessions_started !== "number" || receipt.live_sessions_started < 8) {
    errors.push(`insufficient_live_sessions:${receipt.live_sessions_started}`);
  }
  if (receipt.blocked !== false) {
    errors.push("live_matrix_was_blocked");
  }
  if (!receipt.tunnel_status || receipt.tunnel_status.teardown_status !== "closed") {
    errors.push("tunnel_not_cleanly_closed");
  }

  // 4. Secret hygiene check on serialized receipt.
  const serialized = JSON.stringify(receipt);
  if (/\bBasic\s+(?!\[REDACTED\])[A-Za-z0-9+/=_-]{8,}\b/.test(serialized)) {
    errors.push("unredacted_basic_auth_token_in_receipt");
  }
  if (/(https?:\/\/|wss?:\/\/)(?!\[REDACTED\]:\[REDACTED\]@)[^:@/\s]+:[^@/\s]+@/i.test(serialized)) {
    errors.push("url_embedded_userinfo_in_receipt");
  }

  const completeness = validateMatrixCompleteness(plan, receipt.rows);
  if (!completeness.ok) {
    errors.push(...completeness.errors);
  }

  // 5. Verify assembled v5 candidate (real compiled bridge + real asymmetric_rig.glb) executed on every row.
  for (const row of receipt.rows || []) {
    const ac = row.assembled_candidate || null;
    if (
      !ac ||
      ac.bridge_loaded !== true ||
      ac.bridge_sha256 !== receipt.bridge_sha256 ||
      ac.glb_loaded !== true ||
      typeof ac.glb_triangle_count !== "number" ||
      ac.glb_triangle_count <= 0
    ) {
      errors.push(`assembled_candidate_missing_or_mismatched:${row.row_id}`);
    }
  }

  const byId = new Map((receipt.rows || []).map((r) => [r.row_id, r]));

  if (!reqId || reqId === "SWB5-104") {
    for (const row of receipt.rows || []) {
      if (!L0_ALLOWED_VERDICTS.includes(row.verdict)) {
        errors.push(`swb5_104_invalid_verdict:${row.row_id}:${row.verdict}`);
      }
      const recomputed = classifyObservedRenderer({
        active_backend:
          row.native_wgsl_execution && row.native_wgsl_execution.real_gpu_device
            ? "webgpu"
            : row.webgl2_info && row.webgl2_info.available
              ? "webgl2"
              : "none",
        webgl2_pixels_ok:
          Boolean(row.webgl2_info && row.webgl2_info.available) &&
          Boolean(row.pixel_evidence && row.pixel_evidence.animation_or_skinned_change),
        adapter_observation: row.adapter_observation,
        native_wgsl_execution: row.native_wgsl_execution,
        provider_graphics_corroboration: row.provider_graphics_corroboration,
      });
      if (row.observed_renderer_class !== recomputed.observed_renderer_class) {
        errors.push(
          `swb5_104_classification_mismatch:${row.row_id}:recorded=${row.observed_renderer_class}:recomputed=${recomputed.observed_renderer_class}`
        );
      }
      const corr = row.provider_graphics_corroboration || {};
      if (!corr.available && row.observed_renderer_class === "hardware_webgpu") {
        errors.push(`swb5_104_uncorroborated_hardware_claim:${row.row_id}`);
      }
    }
    for (const glId of ["win11-chrome-gl", "win11-edge-gl"]) {
      const glRow = byId.get(glId);
      if (!glRow || glRow.observed_renderer_class !== "webgl2_fallback" || glRow.verdict !== "passed") {
        errors.push(`swb5_104_forced_webgl2_invalid:${glId}`);
      }
    }
    const macChrome = byId.get("macos-chrome-wgpu");
    if (
      !macChrome ||
      !macChrome.adapter_observation ||
      macChrome.adapter_observation.vendor !== "apple" ||
      macChrome.adapter_observation.architecture !== "metal-3" ||
      macChrome.adapter_observation.is_fallback_adapter !== false ||
      macChrome.adapter_observation.device !== "" ||
      macChrome.adapter_observation.description !== "" ||
      !macChrome.native_wgsl_execution ||
      macChrome.native_wgsl_execution.readbacks_ok !== true
    ) {
      errors.push("swb5_104_macos_chrome_metal3_observation_incomplete");
    }
  }

  if (!reqId || reqId === "SWB5-105") {
    for (const row of receipt.rows || []) {
      const diag = row.csp_and_diagnostics;
      if (!diag) {
        errors.push(`swb5_105_missing_diagnostics:${row.row_id}`);
        continue;
      }
      if (diag.strict_csp_verified !== true || diag.application_verdict !== "passed") {
        errors.push(`swb5_105_csp_failed:${row.row_id}`);
      }
      if (row.client === "webdriver" && diag.console_text !== "unavailable_webdriver") {
        errors.push(`swb5_105_missing_unavailable_webdriver:${row.row_id}`);
      }
      if (
        typeof diag.pre_screenshot_drain_ms !== "number" ||
        typeof diag.screenshot_start_ms !== "number" ||
        diag.pre_screenshot_drain_ms > diag.screenshot_start_ms
      ) {
        errors.push(`swb5_105_late_pre_screenshot_drain:${row.row_id}`);
      }
      const px = row.pixel_evidence;
      if (
        !px ||
        !SHA256_RE.test(String(px.screenshot_sha256 || "")) ||
        !Array.isArray(px.sampled_regions) ||
        px.sampled_regions.length === 0 ||
        px.animation_or_skinned_change !== true
      ) {
        errors.push(`swb5_105_pixel_evidence_incomplete:${row.row_id}`);
      }
      const tm = row.timing_evidence;
      if (
        !tm ||
        typeof tm.sample_count !== "number" ||
        tm.sample_count < 1 ||
        tm.frame_interval_is_not_gpu_timestamp !== true
      ) {
        errors.push(`swb5_105_timing_evidence_incomplete:${row.row_id}`);
      }
    }
    const ctrlRows = Array.isArray(receipt.comparison_control_rows)
      ? receipt.comparison_control_rows
      : [];
    const wkCtrl = ctrlRows.find((r) => r.row_id === "macos-webkit-csp-control");
    if (
      !wkCtrl ||
      wkCtrl.client !== "playwright" ||
      wkCtrl.verdict !== "passed" ||
      !wkCtrl.csp_and_diagnostics ||
      wkCtrl.csp_and_diagnostics.application_verdict !== "passed" ||
      !Array.isArray(wkCtrl.csp_and_diagnostics.post_screenshot_tool_diagnostics) ||
      wkCtrl.csp_and_diagnostics.post_screenshot_tool_diagnostics.length < 1 ||
      wkCtrl.csp_and_diagnostics.post_screenshot_tool_diagnostics[0].classification !==
        "tool_injected_style"
    ) {
      errors.push("swb5_105_playwright_webkit_csp_comparison_control_missing_or_invalid");
    }
    if (!cspContract.profiles || !cspContract.profiles.safari_webdriver_spec_r2_l02) {
      errors.push("swb5_105_missing_spec_r2_l02_contract_profile");
    }
  }

  if (!reqId || reqId === "SWB5-106") {
    for (const row of receipt.rows || []) {
      if (row.verdict === "failed" || row.verdict === "tool-error") {
        errors.push(`swb5_106_row_failed:${row.row_id}:${row.verdict}`);
      }
      if (!row.teardown || row.teardown.status !== "closed" || row.teardown.tunnel_closed !== true) {
        errors.push(`swb5_106_teardown_not_closed:${row.row_id}`);
      }
      if (!row.session_id_sanitized || typeof row.session_id_sanitized !== "string") {
        errors.push(`swb5_106_missing_session_id:${row.row_id}`);
      }
    }
  }

  return {
    ok: errors.length === 0,
    requirement: reqId || "ALL",
    candidate_commit_verified: receipt.candidate_commit === expectedCommit,
    candidate_tree_verified: receipt.candidate_tree === expectedTree,
    working_tree_dirty_receipt: receipt.working_tree_dirty,
    working_tree_dirty_live: liveGit.working_tree_dirty,
    live_sessions_started: receipt.live_sessions_started,
    rows_verified: (receipt.rows || []).length,
    comparison_rows_verified: (receipt.comparison_control_rows || []).length,
    errors,
  };
}

/**
 * Self-test suite verifying V5-R1-C02 positive & negative binding controls
 * (unbound v1 receipt, missing candidate_tree, wrong candidate_tree, dirty
 * working tree, mismatched contract/bridge/fixture digests, missing assembled candidate).
 */
export function runValidatorSelfTest() {
  const plan = loadMatrixPlan();
  const liveGitClean = {
    candidate_commit: "a".repeat(40),
    candidate_tree: "b".repeat(40),
    working_tree_dirty: false,
  };
  const livePins = computeCanonicalCloudPins();
  const fakeBridgeSha = "c".repeat(64);

  const makeValidRow = (row) => {
    const isMacChrome = row.row_id === "macos-chrome-wgpu";
    const isForcedGl = row.requested_rendering_mode === "forced_webgl2";
    const isMobile = row.real_device === true;
    return {
      row_id: row.row_id,
      client: "webdriver",
      verdict: isForcedGl || isMobile ? "passed" : "unknown",
      evidence_tier: "L0",
      blocked: false,
      started: true,
      session_id_sanitized: `sess-${row.row_id}`,
      observed_renderer_class: isMacChrome ? "unknown" : "webgl2_fallback",
      adapter_observation: isMacChrome
        ? {
            adapter_present: true,
            is_fallback_adapter: false,
            vendor: "apple",
            architecture: "metal-3",
            device: "",
            description: "",
          }
        : { adapter_present: false, is_fallback_adapter: null, vendor: "", architecture: "", device: "", description: "" },
      native_wgsl_execution: isMacChrome
        ? { real_gpu_device: true, wgsl_submissions: 12, readbacks_ok: true }
        : { real_gpu_device: false, wgsl_submissions: 0, readbacks_ok: false },
      webgl2_info: isMacChrome ? { available: false } : { available: true },
      provider_graphics_corroboration: { available: false, gpu_model: null, driver: null, graphics_backend: null },
      assembled_candidate: {
        bridge_loaded: true,
        bridge_sha256: fakeBridgeSha,
        glb_loaded: true,
        glb_triangle_count: 60,
      },
      csp_and_diagnostics: {
        strict_csp_verified: true,
        application_verdict: "passed",
        console_text: "unavailable_webdriver",
        pre_screenshot_drain_ms: 100,
        screenshot_start_ms: 105,
        screenshot_end_ms: 140,
      },
      pixel_evidence: {
        screenshot_sha256: "d".repeat(64),
        sampled_regions: [{ name: "rig", non_bg: 1024 }],
        animation_or_skinned_change: true,
      },
      timing_evidence: {
        sample_count: 10,
        p50_ms: 16.0,
        p95_ms: 16.5,
        p99_ms: 16.7,
        frame_interval_is_not_gpu_timestamp: true,
      },
      teardown: { required: true, session_closed: true, tunnel_closed: true, status: "closed", error: null },
    };
  };

  const validReceipt = {
    schema: MATRIX_RUN_SCHEMA_V2,
    run_id: "jenevelle-v5-impl-20261206",
    candidate_commit: liveGitClean.candidate_commit,
    candidate_tree: liveGitClean.candidate_tree,
    working_tree_dirty: false,
    bridge_sha256: fakeBridgeSha,
    matrix_plan_sha256: livePins.matrix_plan_sha256,
    abi_descriptor_sha256: livePins.abi_descriptor_sha256,
    csp_capture_contract_sha256: livePins.csp_capture_contract_sha256,
    fixture_digests: {
      ...livePins.fixture_digests,
      cloud_candidate_html_sha256: "e".repeat(64),
    },
    verdict: "unknown",
    evidence_tier: "L0",
    blocked: false,
    concurrency: 1,
    max_concurrent_sessions: 1,
    live_sessions_started: 8,
    tunnel_status: { teardown_status: "closed" },
    rows: plan.rows.map(makeValidRow),
    comparison_control_rows: [
      {
        row_id: "macos-webkit-csp-control",
        client: "playwright",
        verdict: "passed",
        csp_and_diagnostics: {
          application_verdict: "passed",
          post_screenshot_tool_diagnostics: [{ classification: "tool_injected_style" }],
        },
      },
    ],
  };

  const opts = { liveGit: liveGitClean, livePins, expectedBridgeSha256: fakeBridgeSha };
  const clone = (o) => JSON.parse(JSON.stringify(o));
  const cases = [];
  const check = (id, kind, pass, detail) =>
    cases.push({ id, kind, verdict: pass ? "passed" : "failed", detail });

  // Positive control
  const pos = validateLiveMatrixReceipt(validReceipt, null, opts);
  check("V2-POS-bound-clean-receipt", "positive", pos.ok === true, { errors: pos.errors });

  // NC-01: Unbound historical v1 receipt (if present on disk, test it directly!)
  const histReceipt = fs.existsSync(DEFAULT_LIVE_RECEIPT)
    ? JSON.parse(fs.readFileSync(DEFAULT_LIVE_RECEIPT, "utf8"))
    : { ...clone(validReceipt), schema: "jenevelle-v5-browserstack-matrix-run/1", candidate_tree: undefined };
  const nc01 = validateLiveMatrixReceipt(histReceipt, "SWB5-104", opts);
  check(
    "NC-C02-01-reject-historical-unbound-v1",
    "negative",
    nc01.ok === false && nc01.errors.some((e) => e.includes("missing_candidate_tree")),
    { errors: nc01.errors.slice(0, 4) }
  );

  // NC-02: Missing candidate_tree on v2 receipt
  const missingTree = clone(validReceipt);
  delete missingTree.candidate_tree;
  const nc02 = validateLiveMatrixReceipt(missingTree, "SWB5-104", opts);
  check(
    "NC-C02-02-reject-missing-candidate-tree",
    "negative",
    nc02.ok === false && nc02.errors.includes("missing_candidate_tree"),
    { errors: nc02.errors }
  );

  // NC-03: Wrong candidate_tree
  const wrongTree = clone(validReceipt);
  wrongTree.candidate_tree = "9".repeat(40);
  const nc03 = validateLiveMatrixReceipt(wrongTree, "SWB5-105", opts);
  check(
    "NC-C02-03-reject-wrong-candidate-tree",
    "negative",
    nc03.ok === false && nc03.errors.some((e) => e.startsWith("candidate_tree_mismatch:")),
    { errors: nc03.errors }
  );

  // NC-04: Dirty receipt working_tree_dirty: true
  const dirtyReceipt = clone(validReceipt);
  dirtyReceipt.working_tree_dirty = true;
  const nc04 = validateLiveMatrixReceipt(dirtyReceipt, "SWB5-106", opts);
  check(
    "NC-C02-04-reject-dirty-working-tree-receipt",
    "negative",
    nc04.ok === false && nc04.errors.some((e) => e.startsWith("receipt_from_dirty_working_tree:")),
    { errors: nc04.errors }
  );

  // NC-05: Mismatched matrix_plan / abi_descriptor / csp_capture_contract SHA-256
  const badPlan = clone(validReceipt);
  badPlan.matrix_plan_sha256 = "0".repeat(64);
  badPlan.abi_descriptor_sha256 = "0".repeat(64);
  badPlan.csp_capture_contract_sha256 = "0".repeat(64);
  const nc05 = validateLiveMatrixReceipt(badPlan, "SWB5-104", opts);
  check(
    "NC-C02-05-reject-contract-digest-mismatch",
    "negative",
    nc05.ok === false &&
      nc05.errors.some((e) => e.startsWith("matrix_plan_sha256_mismatch:")) &&
      nc05.errors.some((e) => e.startsWith("abi_descriptor_sha256_mismatch:")) &&
      nc05.errors.some((e) => e.startsWith("csp_capture_contract_sha256_mismatch:")),
    { errors: nc05.errors }
  );

  // NC-06: Mismatched bridge_sha256
  const badBridge = clone(validReceipt);
  badBridge.bridge_sha256 = "f".repeat(64);
  const nc06 = validateLiveMatrixReceipt(badBridge, "SWB5-104", opts);
  check(
    "NC-C02-06-reject-bridge-digest-mismatch",
    "negative",
    nc06.ok === false && nc06.errors.some((e) => e.startsWith("bridge_sha256_mismatch:")),
    { errors: nc06.errors }
  );

  // NC-07: Mismatched fixture digest & missing assembled candidate
  const badFixture = clone(validReceipt);
  badFixture.fixture_digests.asymmetric_rig_glb_sha256 = "1".repeat(64);
  badFixture.rows[0].assembled_candidate.glb_loaded = false;
  const nc07 = validateLiveMatrixReceipt(badFixture, "SWB5-105", opts);
  check(
    "NC-C02-07-reject-fixture-or-assembled-candidate-mismatch",
    "negative",
    nc07.ok === false &&
      nc07.errors.some((e) => e.startsWith("fixture_digest_mismatch:asymmetric_rig_glb_sha256")) &&
      nc07.errors.some((e) => e.startsWith("assembled_candidate_missing_or_mismatched:")),
    { errors: nc07.errors }
  );

  // NC-08 (#9 total): Valid 40-hex candidate_commit != live HEAD while candidate_tree & all digests match (V5-R2-M02)
  const wrongCommit = clone(validReceipt);
  wrongCommit.candidate_commit = "f".repeat(40);
  const nc08 = validateLiveMatrixReceipt(wrongCommit, "SWB5-104", opts);
  const nc08Override = validateLiveMatrixReceipt(validReceipt, "SWB5-106", {
    ...opts,
    expectedCommit: "e".repeat(40),
  });
  check(
    "NC-M02-08-reject-wrong-candidate-commit-with-matching-tree",
    "negative",
    nc08.ok === false &&
      nc08.candidate_tree_verified === true &&
      nc08.candidate_commit_verified === false &&
      nc08.errors.length === 1 &&
      nc08.errors[0].startsWith("candidate_commit_mismatch:") &&
      nc08Override.ok === false &&
      nc08Override.errors.some((e) => e.startsWith("candidate_commit_mismatch:")),
    {
      receipt_mismatch_errors: nc08.errors,
      override_mismatch_errors: nc08Override.errors,
    }
  );

  const passed = cases.filter((c) => c.verdict === "passed").length;
  return {
    schema: "jenevelle-v5-browserstack-live-validator-selftest/1",
    total_tests: cases.length,
    passed_tests: passed,
    failed_tests: cases.length - passed,
    verdict: passed === cases.length ? "passed" : "failed",
    evidence_tier: "L0",
    cases,
  };
}

if (process.argv[1] && path.resolve(process.argv[1]) === path.resolve(__filename)) {
  const args = process.argv.slice(2);
  if (args.includes("--self-test")) {
    const rep = runValidatorSelfTest();
    process.stdout.write(`${JSON.stringify(rep, null, 2)}\n`);
    process.exit(rep.verdict === "passed" ? 0 : 1);
  }

  const reqIdx = args.indexOf("--check-requirement");
  const reqId = reqIdx >= 0 ? args[reqIdx + 1] : null;
  const fileIdx = args.indexOf("--receipt");
  const receiptPath =
    (fileIdx >= 0 ? args[fileIdx + 1] : null) ||
    process.env.JENEVELLE_CLOUD_RECEIPT ||
    DEFAULT_LIVE_RECEIPT;
  const bridgeIdx = args.indexOf("--bridge");
  const bridgePath = (bridgeIdx >= 0 ? args[bridgeIdx + 1] : null) || process.env.JENEVELLE_V5_BRIDGE_JS || null;
  const commitIdx = args.indexOf("--expected-commit");
  const expectedCommit =
    (commitIdx >= 0 ? args[commitIdx + 1] : null) || process.env.JENEVELLE_EXPECTED_COMMIT || null;
  const treeIdx = args.indexOf("--expected-tree");
  const expectedTree =
    (treeIdx >= 0 ? args[treeIdx + 1] : null) || process.env.JENEVELLE_EXPECTED_TREE || null;
  const scratchIdx = args.indexOf("--scratch-dir");
  const scratchDir = scratchIdx >= 0 ? args[scratchIdx + 1] : null;

  if (!fs.existsSync(receiptPath)) {
    process.stdout.write(
      `${JSON.stringify({ ok: false, verdict: "unknown", reason: "live_receipt_missing", receipt_path: receiptPath })}\n`
    );
    process.exit(69);
  }

  const receipt = JSON.parse(fs.readFileSync(receiptPath, "utf8"));
  // Run fast structural/commit/tree/contract validation before invoking `moon build` for bridge_sha256.
  const preCheck = validateLiveMatrixReceipt(receipt, reqId, {
    expectedCommit,
    expectedTree,
    expectedBridgeSha256: null,
  });
  if (!preCheck.ok) {
    process.stdout.write(
      `${JSON.stringify({ ...preCheck, receipt_path: receiptPath, verdict: "failed", evidence_tier: "L0" })}\n`
    );
    process.exit(1);
  }

  let expectedBridgeSha256 = null;
  let builtBridge = null;
  try {
    builtBridge = buildOrResolveCompiledV5Bridge({ bridgePath, scratchDir });
    expectedBridgeSha256 = builtBridge.bridgeSha256;
    const res = validateLiveMatrixReceipt(receipt, reqId, {
      expectedCommit,
      expectedTree,
      expectedBridgeSha256,
    });
    process.stdout.write(
      `${JSON.stringify({ ...res, receipt_path: receiptPath, verdict: res.ok ? "passed" : "failed", evidence_tier: "L0" })}\n`
    );
    process.exit(res.ok ? 0 : 1);
  } catch (err) {
    process.stdout.write(
      `${JSON.stringify({
        ok: false,
        requirement: reqId || "ALL",
        receipt_path: receiptPath,
        verdict: "tool-error",
        evidence_tier: "L0",
        errors: [String((err && err.message) || err)],
      })}\n`
    );
    process.exit(1);
  } finally {
    if (builtBridge && builtBridge.cleanupDir) {
      fs.rmSync(builtBridge.cleanupDir, { recursive: true, force: true });
    }
  }
}
