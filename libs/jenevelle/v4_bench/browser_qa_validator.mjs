#!/usr/bin/env node
/**
 * Jenevelle v4 Browser QA Receipt Validator for SWB4-064 (CDP trace) and
 * SWB4-068 (Browser Review Matrix D1-D5 / P1-P3 / WEBGPU).
 *
 * Validates N10's canonical schema/2 outputs (`jenevelle-v4-cdp-trace/2` and
 * `jenevelle-v4-browser-matrix/2`), verifies real MoonBit WasmGC instantiation,
 * real GLB decode, WEBGPU + /neg/* mutants, on-disk PNG SHA-256 digests, and
 * enforces positive + independent negative controls for both requirements.
 */

import fs from "node:fs";
import path from "node:path";
import crypto from "node:crypto";
import { fileURLToPath } from "node:url";

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);

function sha256File(p) {
  return crypto.createHash("sha256").update(fs.readFileSync(p)).digest("hex");
}

function isSha256Hex(v) {
  return typeof v === "string" && /^[0-9a-f]{64}$/i.test(v);
}

function validateSwb4064Trace(doc) {
  const errors = [];
  if (!doc || typeof doc !== "object") {
    return { ok: false, errors: ["Trace receipt is null or not an object"] };
  }
  if (doc.schema !== "jenevelle-v4-cdp-trace/2") {
    errors.push(`Unexpected schema (expected jenevelle-v4-cdp-trace/2): ${doc.schema}`);
  }
  if (doc.verdict !== "passed") {
    errors.push(`Top-level trace verdict is not passed: ${doc.verdict}`);
  }
  if (!isSha256Hex(doc.revision_sha256)) {
    errors.push("Missing valid 64-hex revision_sha256");
  }
  if (!isSha256Hex(doc.real_glb_sha256)) {
    errors.push("Missing valid 64-hex real_glb_sha256");
  }
  if (!isSha256Hex(doc.wasm_runtime_sha256)) {
    errors.push("Missing valid 64-hex wasm_runtime_sha256");
  }
  if (!doc.browser || !doc.browser.name || !doc.browser.version) {
    errors.push("Missing browser provenance");
  }
  if (!doc.host || !doc.host.os || !doc.host.cpu) {
    errors.push("Missing host provenance");
  }
  if (doc.negative_control_missing_markers_rejected?.verdict !== "passed") {
    errors.push("Embedded SWB4-064 negative control did not pass");
  }

  const profiles = doc.profiles || {};
  const keys = Object.keys(profiles);
  const desktopKey = keys.find((k) => /desktop/i.test(k));
  const mobileKey = keys.find((k) => /mobile|phone/i.test(k));
  if (!desktopKey) errors.push("Missing cold desktop 1280x720 profile");
  if (!mobileKey) errors.push("Missing throttled mobile 390x844 profile");

  for (const key of [desktopKey, mobileKey].filter(Boolean)) {
    const p = profiles[key];
    if (!p || typeof p !== "object") {
      errors.push(`Profile ${key} invalid`);
      continue;
    }
    if (key === mobileKey && !(p.cpu_throttle_rate >= 2)) {
      errors.push(`${key}: mobile profile must be CPU-throttled (got ${p.cpu_throttle_rate})`);
    }
    if (p.completeness?.ok !== true) {
      errors.push(`${key}: completeness check failed (${JSON.stringify(p.completeness?.missing)})`);
    }
    const s = p.summary || {};
    if (!(typeof s.fcp_ms?.p50 === "number" && s.fcp_ms.p50 > 0)) {
      errors.push(`${key}: missing summary.fcp_ms distribution`);
    }
    if (!(typeof s.lcp_ms?.p50 === "number" && s.lcp_ms.p50 > 0)) {
      errors.push(`${key}: missing summary.lcp_ms distribution`);
    }
    if (s.lab_interaction_latency_scope !== "lab_synthetic_not_field_inp") {
      errors.push(`${key}: lab interaction latency must stay distinct from field INP`);
    }
    if (!(typeof s.lab_interaction_p95_ms?.p95 === "number" && s.lab_interaction_p95_ms.p95 > 0)) {
      errors.push(`${key}: missing summary.lab_interaction_p95_ms distribution`);
    }
    if (!(typeof s.playback_frame_time_ms?.p50 === "number" && s.playback_frame_time_ms.count >= 60)) {
      errors.push(`${key}: missing 60-frame playback_frame_time_ms distribution`);
    }
    if (typeof s.observer_long_tasks_over_50ms_total !== "number") {
      errors.push(`${key}: missing observer_long_tasks_over_50ms_total`);
    }
    if (typeof s.tbt_ms_mean !== "number") {
      errors.push(`${key}: missing tbt_ms_mean`);
    }
    if (s.progressive_order_all_valid !== true) {
      errors.push(`${key}: progressive startup order not valid across all runs`);
    }

    const runs = Array.isArray(p.runs) ? p.runs : [];
    if (runs.length < 1) {
      errors.push(`${key}: zero sample runs recorded`);
      continue;
    }
    for (let idx = 0; idx < runs.length; idx++) {
      const r = runs[idx];
      if (!(typeof r.paint?.fcp_ms === "number" && r.paint.fcp_ms > 0)) {
        errors.push(`${key}.runs[${idx}]: missing paint.fcp_ms marker`);
      }
      if (!(typeof r.paint?.lcp_ms === "number" && r.paint.lcp_ms > 0)) {
        errors.push(`${key}.runs[${idx}]: missing paint.lcp_ms marker`);
      }
      for (const mark of ["first_html_paint", "controls_hydrated", "module_instantiated", "glb_decoded", "scene_activated"]) {
        if (typeof r.startup_marks?.[mark] !== "number") {
          errors.push(`${key}.runs[${idx}]: missing startup_marks.${mark}`);
        }
      }
      // Verify real MoonBit WasmGC runtime instantiation
      if (r.wasm_runtime?.instantiated !== true) {
        errors.push(`${key}.runs[${idx}]: real WasmGC module was not instantiated`);
      }
      if (!(typeof r.wasm_runtime?.slabCapacityBytes === "number" && r.wasm_runtime.slabCapacityBytes >= 4194304)) {
        errors.push(`${key}.runs[${idx}]: invalid WasmGC staging slab capacity (${r.wasm_runtime?.slabCapacityBytes})`);
      }
      // Verify real GLB decode
      if (r.decoded_glb?.ok !== true) {
        errors.push(`${key}.runs[${idx}]: real GLB decode did not succeed`);
      }
      if (r.decoded_glb?.glbSha256 !== doc.real_glb_sha256) {
        errors.push(`${key}.runs[${idx}]: decoded GLB sha256 mismatch (${r.decoded_glb?.glbSha256} != ${doc.real_glb_sha256})`);
      }
      if (!(r.decoded_glb?.vertexCount > 0 && r.decoded_glb?.triangleCount > 0)) {
        errors.push(`${key}.runs[${idx}]: decoded GLB reported zero geometry`);
      }
      if (r.decoded_glb?.singleBatchEnvelopeValid !== true) {
        errors.push(`${key}.runs[${idx}]: decoded GLB singleBatchEnvelopeValid is not true`);
      }
      if (!((r.playback?.frames_captured ?? 0) >= 60)) {
        errors.push(`${key}.runs[${idx}]: fewer than 60 playback frames (${r.playback?.frames_captured})`);
      }
      if (!((r.interactions?.keyframe_seeks_count ?? 0) >= 5)) {
        errors.push(`${key}.runs[${idx}]: fewer than 5 keyframe seeks (${r.interactions?.keyframe_seeks_count})`);
      }
      if (!(typeof r.interactions?.clip_switch_ms === "number" && r.interactions.clip_switch_ms > 0)) {
        errors.push(`${key}.runs[${idx}]: missing clip-switch marker`);
      }
      if (!(typeof r.interactions?.vlist_scroll_ms === "number" && r.interactions.vlist_scroll_ms > 0)) {
        errors.push(`${key}.runs[${idx}]: missing inspector VirtualList activity marker`);
      }
      if (!(typeof r.interactions?.tab_evidence_ms === "number" && r.interactions.tab_evidence_ms > 0)) {
        errors.push(`${key}.runs[${idx}]: missing inspector tab-switch activity marker`);
      }
    }
  }
  return { ok: errors.length === 0, errors };
}

function validateSwb4068Matrix(doc, { verifyScreenshotFiles = true } = {}) {
  const errors = [];
  if (!doc || typeof doc !== "object") {
    return { ok: false, errors: ["Review matrix receipt is null or not an object"] };
  }
  if (doc.schema !== "jenevelle-v4-browser-matrix/2") {
    errors.push(`Unexpected schema (expected jenevelle-v4-browser-matrix/2): ${doc.schema}`);
  }
  if (doc.verdict !== "passed") {
    errors.push(`Top-level matrix verdict is not passed: ${doc.verdict}`);
  }
  if (!isSha256Hex(doc.revision_sha256) || !isSha256Hex(doc.real_glb_sha256) || !isSha256Hex(doc.wasm_runtime_sha256)) {
    errors.push("Missing valid 64-hex revision_sha256 / real_glb_sha256 / wasm_runtime_sha256");
  }
  const totals = doc.totals || {};
  if (!(totals.executed >= 156 && totals.passed === totals.executed && totals.failed === 0)) {
    errors.push(`Invalid totals (expected >=156/156 passed, 0 failed): ${JSON.stringify(totals)}`);
  }
  if (doc.coverage_audit?.positive_all_d1_d5_p1_p3_webgpu?.ok !== true) {
    errors.push("coverage_audit.positive_all_d1_d5_p1_p3_webgpu is not ok");
  }
  if (doc.coverage_audit?.negative_omitted_p2_detected?.verdict !== "passed") {
    errors.push("Embedded SWB4-068 negative control did not pass");
  }

  // Browser coverage: Chromium, Firefox, WebKit, Brave + WEBGPU probe
  const browserEntries = Array.isArray(doc.browsers) ? doc.browsers : [];
  for (const reqB of ["brave", "chromium", "firefox", "webkit"]) {
    const b = browserEntries.find((x) => String(x.browser || "").toLowerCase() === reqB);
    const webgpuProbeOk =
      b?.webgpu_recovery_verified_via_context_locking_probe === true ||
      b?.webgpu_path_verified_via_adapter_probe === true;
    if (!b || b.available !== true || b.verdict !== "passed" || b.failed !== 0 || !(b.passed > 0)) {
      errors.push(`Missing or failing browser coverage for ${reqB}`);
    } else if (!webgpuProbeOk) {
      errors.push(`Browser ${reqB}: missing passing WebGPU recovery probe flag`);
    }
  }

  const cases = Array.isArray(doc.cases) ? doc.cases : [];
  if (cases.length === 0) {
    errors.push("No executed cases recorded");
    return { ok: false, errors };
  }

  // Theme coverage: both Astral Midnight (dark) and Celestial Vellum (light)
  const themes = new Set(cases.map((c) => String(c.theme || "").toLowerCase()));
  const hasDark = themes.has("midnight") || themes.has("dark");
  const hasLight = themes.has("vellum") || themes.has("light");
  if (!hasDark || !hasLight) {
    errors.push(`Both dark (midnight) and light (vellum) themes required; found ${JSON.stringify([...themes])}`);
  }

  // Prescribed cases D1..D5, P1..P3, and WEBGPU across all 4 browsers
  const requiredCases = ["D1", "D2", "D3", "D4", "D5", "P1", "P2", "P3", "WEBGPU"];
  for (const cid of requiredCases) {
    const matching = cases.filter((c) => c.case_id === cid);
    if (matching.length === 0) {
      errors.push(`Unexecuted review case: ${cid}`);
      continue;
    }
    const browsersForCase = new Set(matching.map((c) => String(c.browser || "").toLowerCase()));
    for (const reqB of ["brave", "chromium", "firefox", "webkit"]) {
      if (!browsersForCase.has(reqB)) {
        errors.push(`Case ${cid} missing browser ${reqB}`);
      }
    }
    for (const c of matching) {
      if (c.verdict !== "passed" || (Array.isArray(c.errors) && c.errors.length > 0)) {
        errors.push(`Case ${cid} (${c.browser}/${c.theme}/${c.viewport}) failed`);
      }
      const obs = c.observations;
      const obsKeys = obs && typeof obs === "object" ? Object.keys(obs) : [];
      if (obsKeys.length === 0) {
        errors.push(`Case ${cid} (${c.browser}/${c.theme}/${c.viewport}): screenshot-only review without observable interaction results`);
      }
      if (cid === "WEBGPU") {
        if (obs?.webgpuActive?.backend !== "webgpu" || obs?.webgpuActive?.decodedGlbOk !== true) {
          errors.push(`WEBGPU (${c.browser}): webgpuActive backend/GLB verification failed`);
        }
        if (obs?.afterDeviceLoss?.backend !== "webgl2") {
          errors.push(`WEBGPU (${c.browser}): device-loss fallback to webgl2 not observed`);
        }
      }
      if (cid === "D1") {
        const neg = c.negative_controls?.client_only_shell_rejected;
        if (!neg || neg.verdict !== "passed" || neg.route !== "/neg/client-only") {
          errors.push(`D1 (${c.browser}/${c.theme}): missing real /neg/client-only negative control`);
        }
      }
      if (cid === "D5") {
        const neg =
          c.negative_controls?.r2_h02_h03_and_d5_refusals ||
          c.negative_controls?.stale_ticket_and_real_malformed_glb_refused;
        if (
          !neg ||
          neg.verdict !== "passed" ||
          neg.malformed_refusal_code !== "MALFORMED_REQUIRED_EXT" ||
          neg.stale_ticket_code !== "STALE_HOT_RELOAD_TICKET" ||
          neg.digest_mismatch_code !== "DIGEST_MISMATCH"
        ) {
          errors.push(`D5 (${c.browser}/${c.theme}): missing real malformed GLB / stale ticket / digest mismatch negative controls`);
        }
      }
    }
  }

  // Verify captured PNG artifacts exist and match SHA-256 digests
  const screenshots = Array.isArray(doc.screenshots) ? doc.screenshots : [];
  if (screenshots.length < 39) {
    errors.push(`Expected >= 39 inspected screenshot captures (got ${screenshots.length})`);
  } else if (verifyScreenshotFiles) {
    for (const s of screenshots) {
      if (!s.path || !fs.existsSync(s.path)) {
        errors.push(`Missing screenshot capture on disk: ${s.path}`);
        continue;
      }
      if (s.sha256) {
        const actual = sha256File(s.path);
        if (actual !== s.sha256) {
          errors.push(`Screenshot SHA-256 mismatch for ${s.path}: expected=${s.sha256} actual=${actual}`);
        }
      }
    }
  }

  return { ok: errors.length === 0, errors };
}

function validatePhase0BrowserRefPins(cdpPath, cdpDoc) {
  const actualSha = sha256File(cdpPath);
  const errors = [];
  const checkOne = (label, filePath, overrideDoc = null) => {
    if (!overrideDoc && !fs.existsSync(filePath)) {
      errors.push(`${label}: missing ${filePath}`);
      return null;
    }
    const d = overrideDoc || JSON.parse(fs.readFileSync(filePath, "utf8"));
    const ref = d.browser_gpu_telemetry_ref;
    if (!ref || ref.present !== true) {
      errors.push(`${label}: missing browser_gpu_telemetry_ref`);
      return null;
    }
    const recSha = ref.sha256 || ref.source_sha256;
    if (recSha !== actualSha) {
      errors.push(`${label}: stale browser_gpu_telemetry_ref.sha256 (${recSha} != ${actualSha})`);
    }
    if (ref.source_sha256 && ref.source_sha256 !== actualSha) {
      errors.push(`${label}: stale browser_gpu_telemetry_ref.source_sha256 (${ref.source_sha256} != ${actualSha})`);
    }
    if (cdpDoc.real_glb_sha256 && ref.real_glb_sha256 !== cdpDoc.real_glb_sha256) {
      errors.push(`${label}: real_glb_sha256 mismatch (${ref.real_glb_sha256} != ${cdpDoc.real_glb_sha256})`);
    }
    if (cdpDoc.execution_target && ref.execution_target !== cdpDoc.execution_target) {
      errors.push(`${label}: execution_target mismatch (${ref.execution_target} != ${cdpDoc.execution_target})`);
    }
    return d;
  };

  const decPath = path.join(__dirname, "phase0-decision.json");
  const resPath = path.join(__dirname, "phase0-bench-results.json");
  const decDoc = checkOne("phase0-decision.json", decPath);
  checkOne("phase0-bench-results.json", resPath);

  // Negative control: mismatched/stale browser_gpu_telemetry_ref.sha256 MUST fail
  let staleRefRejected = false;
  if (decDoc) {
    const stale = structuredClone(decDoc);
    stale.browser_gpu_telemetry_ref.sha256 = "0".repeat(64);
    stale.browser_gpu_telemetry_ref.source_sha256 = "0".repeat(64);
    const savedLen = errors.length;
    checkOne("negative_control_stale", decPath, stale);
    staleRefRejected = errors.length > savedLen;
    errors.length = savedLen;
  }
  if (!staleRefRejected) {
    errors.push("Negative control failed: stale browser_gpu_telemetry_ref.sha256 was not rejected");
  }
  return {
    ok: errors.length === 0,
    actual_cdp_trace_sha256: actualSha,
    stale_ref_negative_control_rejected: staleRefRejected,
    errors,
  };
}

function main() {
  const args = process.argv.slice(2);
  const verifyPhase0Refs = args.includes("--verify-phase0-refs");
  const positional = args.filter((a) => !a.startsWith("--"));
  const [req, receiptPath] = positional;
  if (!req || !receiptPath) {
    console.error("Usage: node browser_qa_validator.mjs <SWB4-064|SWB4-068> <receipt.json> [--verify-phase0-refs]");
    process.exit(64);
  }
  if (!fs.existsSync(receiptPath)) {
    console.error(`${req}: missing measured receipt at ${receiptPath}`);
    process.exit(69);
  }
  const doc = JSON.parse(fs.readFileSync(receiptPath, "utf8"));

  if (req === "SWB4-064") {
    const pos = validateSwb4064Trace(doc);
    const phase0PinCheck = verifyPhase0Refs ? validatePhase0BrowserRefPins(receiptPath, doc) : null;

    // Independent negative control 1: strip paint markers (fcp_ms)
    const negNoPaint = structuredClone(doc);
    const dk = Object.keys(negNoPaint.profiles || {})[0];
    if (dk) {
      negNoPaint.profiles[dk].summary.fcp_ms.p50 = 0;
      if (negNoPaint.profiles[dk].runs?.[0]?.paint) {
        negNoPaint.profiles[dk].runs[0].paint.fcp_ms = 0;
      }
    }
    const ncPaint = validateSwb4064Trace(negNoPaint);

    // Independent negative control 2: strip clip-switch marker
    const negNoClip = structuredClone(doc);
    if (dk && negNoClip.profiles[dk].runs?.[0]?.interactions) {
      negNoClip.profiles[dk].runs[0].interactions.clip_switch_ms = 0;
    }
    const ncClip = validateSwb4064Trace(negNoClip);

    // Independent negative control 3: WasmGC not instantiated
    const negNoWasm = structuredClone(doc);
    if (dk && negNoWasm.profiles[dk].runs?.[0]?.wasm_runtime) {
      negNoWasm.profiles[dk].runs[0].wasm_runtime.instantiated = false;
    }
    const ncWasm = validateSwb4064Trace(negNoWasm);

    // Independent negative control 4: GLB decode failed
    const negNoGlb = structuredClone(doc);
    if (dk && negNoGlb.profiles[dk].runs?.[0]?.decoded_glb) {
      negNoGlb.profiles[dk].runs[0].decoded_glb.ok = false;
    }
    const ncGlb = validateSwb4064Trace(negNoGlb);

    const ok =
      pos.ok &&
      (!verifyPhase0Refs || Boolean(phase0PinCheck?.ok)) &&
      !ncPaint.ok &&
      !ncClip.ok &&
      !ncWasm.ok &&
      !ncGlb.ok;
    console.log(
      JSON.stringify(
        {
          requirement: req,
          schema: doc.schema,
          receipt_path: receiptPath,
          receipt_sha256: sha256File(receiptPath),
          verdict: ok ? "passed" : "failed",
          positive: pos,
          phase0_browser_ref_pin_check: phase0PinCheck,
          negative_controls: {
            missing_paint_marker_rejected: !ncPaint.ok,
            missing_clip_switch_rejected: !ncClip.ok,
            uninstantiated_wasm_rejected: !ncWasm.ok,
            failed_glb_decode_rejected: !ncGlb.ok,
            stale_phase0_ref_rejected: phase0PinCheck ? phase0PinCheck.stale_ref_negative_control_rejected : null,
          },
        },
        null,
        2,
      ),
    );
    process.exit(ok ? 0 : 1);
  }

  if (req === "SWB4-068") {
    const pos = validateSwb4068Matrix(doc, { verifyScreenshotFiles: true });

    // Independent negative control 1: screenshot-only (strip observable interaction results)
    const negScreenshotOnly = structuredClone(doc);
    const d1Case = (negScreenshotOnly.cases || []).find((c) => c.case_id === "D1");
    if (d1Case) d1Case.observations = {};
    const ncScreenshotOnly = validateSwb4068Matrix(negScreenshotOnly, { verifyScreenshotFiles: false });

    // Independent negative control 2: omit phone case P1
    const negNoPhone = structuredClone(doc);
    negNoPhone.cases = (negNoPhone.cases || []).filter((c) => c.case_id !== "P1");
    const ncNoPhone = validateSwb4068Matrix(negNoPhone, { verifyScreenshotFiles: false });

    // Independent negative control 3: omit a required browser (Brave)
    const negNoBrave = structuredClone(doc);
    negNoBrave.browsers = (negNoBrave.browsers || []).filter((b) => b.browser !== "brave");
    const ncNoBrave = validateSwb4068Matrix(negNoBrave, { verifyScreenshotFiles: false });

    // Independent negative control 4: omit WEBGPU case
    const negNoWebGpu = structuredClone(doc);
    negNoWebGpu.cases = (negNoWebGpu.cases || []).filter((c) => c.case_id !== "WEBGPU");
    const ncNoWebGpu = validateSwb4068Matrix(negNoWebGpu, { verifyScreenshotFiles: false });

    const ok = pos.ok && !ncScreenshotOnly.ok && !ncNoPhone.ok && !ncNoBrave.ok && !ncNoWebGpu.ok;
    console.log(
      JSON.stringify(
        {
          requirement: req,
          schema: doc.schema,
          receipt_path: receiptPath,
          receipt_sha256: sha256File(receiptPath),
          verdict: ok ? "passed" : "failed",
          totals: doc.totals,
          browsers_verified: (doc.browsers || []).map((b) => `${b.browser}:${b.passed}/${b.passed + b.failed}`),
          screenshots_sha256_verified: (doc.screenshots || []).length,
          positive: pos,
          negative_controls: {
            screenshot_only_rejected: !ncScreenshotOnly.ok,
            omitted_phone_case_rejected: !ncNoPhone.ok,
            omitted_browser_rejected: !ncNoBrave.ok,
            omitted_webgpu_case_rejected: !ncNoWebGpu.ok,
          },
        },
        null,
        2,
      ),
    );
    process.exit(ok ? 0 : 1);
  }

  console.error(`Unsupported browser QA requirement: ${req}`);
  process.exit(64);
}

main();
