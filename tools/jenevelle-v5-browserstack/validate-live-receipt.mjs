#!/usr/bin/env node
/**
 * Jenevelle v5 Live BrowserStack Matrix Receipt Validator (`SWB5-104..106`)
 *
 * Strictly host-agnostic (OR-05). Validates that a live BrowserStack matrix
 * receipt satisfies observed renderer classification (`SWB5-104`), pixel +
 * timing + SPEC-R2-L02 CSP capture (`SWB5-105`), and terminal matrix + session
 * teardown completeness (`SWB5-106`) without ever forging hardware passes.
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

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const INTEGRATION_ROOT = path.resolve(__dirname, "../..");
const DEFAULT_LIVE_RECEIPT = path.join(
  INTEGRATION_ROOT,
  "receipts/jenevelle-v5/n08/browserstack-v5-matrix-receipt.json"
);

const SHA256_RE = /^[0-9a-f]{64}$/;

export function validateLiveMatrixReceipt(receipt, reqId) {
  const plan = loadMatrixPlan();
  const cspContract = loadCspCaptureContract();
  const errors = [];

  if (!receipt || receipt.schema !== "jenevelle-v5-browserstack-matrix-run/1") {
    return { ok: false, errors: ["invalid_receipt_schema"] };
  }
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

  // Secret hygiene check on serialized receipt.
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

  const byId = new Map((receipt.rows || []).map((r) => [r.row_id, r]));

  if (!reqId || reqId === "SWB5-104") {
    for (const row of receipt.rows || []) {
      if (!L0_ALLOWED_VERDICTS.includes(row.verdict)) {
        errors.push(`swb5_104_invalid_verdict:${row.row_id}:${row.verdict}`);
      }
      // Recompute observed classification from recorded telemetry to verify zero forgery.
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
      // Uncorroborated cloud hardware row must NEVER be labeled hardware_webgpu.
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
    // Verify Safari WebDriver rows map to SPEC-R2-L02 profile in contract.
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
    live_sessions_started: receipt.live_sessions_started,
    rows_verified: (receipt.rows || []).length,
    comparison_rows_verified: (receipt.comparison_control_rows || []).length,
    errors,
  };
}

if (process.argv[1] && path.resolve(process.argv[1]) === path.resolve(__filename)) {
  const args = process.argv.slice(2);
  const reqIdx = args.indexOf("--check-requirement");
  const reqId = reqIdx >= 0 ? args[reqIdx + 1] : null;
  const fileIdx = args.indexOf("--receipt");
  const receiptPath = fileIdx >= 0 ? args[fileIdx + 1] : DEFAULT_LIVE_RECEIPT;

  if (!fs.existsSync(receiptPath)) {
    process.stdout.write(
      `${JSON.stringify({ ok: false, verdict: "unknown", reason: "live_receipt_missing" })}\n`
    );
    process.exit(69);
  }
  const receipt = JSON.parse(fs.readFileSync(receiptPath, "utf8"));
  const res = validateLiveMatrixReceipt(receipt, reqId);
  process.stdout.write(
    `${JSON.stringify({ ...res, verdict: res.ok ? "passed" : "failed", evidence_tier: "L0" })}\n`
  );
  process.exit(res.ok ? 0 : 1);
}
