#!/usr/bin/env node
/**
 * Jenevelle v4 Browser QA Receipt Validator for SWB4-064 (CDP trace) and
 * SWB4-068 (Browser Review Matrix D1-D5 / P1-P3).
 *
 * Validates N10's canonical schemas (`jenevelle-v4-cdp-trace/1` and
 * `jenevelle-v4-browser-matrix/1`), verifies on-disk capture SHA-256 digests,
 * and enforces positive + independent negative controls for both requirements.
 */

import fs from "node:fs";
import crypto from "node:crypto";

function sha256File(p) {
  return crypto.createHash("sha256").update(fs.readFileSync(p)).digest("hex");
}

function validateSwb4064Trace(doc) {
  const errors = [];
  if (!doc || typeof doc !== "object") {
    return { ok: false, errors: ["Trace receipt is null or not an object"] };
  }
  if (doc.schema !== "jenevelle-v4-cdp-trace/1") {
    errors.push(`Unexpected schema: ${doc.schema}`);
  }
  if (doc.verdict !== "passed") {
    errors.push(`Top-level trace verdict is not passed: ${doc.verdict}`);
  }
  if (!doc.revision_sha256 || !/^[0-9a-f]{64}$/i.test(String(doc.revision_sha256))) {
    errors.push("Missing valid 64-hex revision_sha256");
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
      for (const mark of ["first_html_paint", "controls_hydrated", "glb_decoded", "scene_activated"]) {
        if (typeof r.startup_marks?.[mark] !== "number") {
          errors.push(`${key}.runs[${idx}]: missing startup_marks.${mark}`);
        }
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
  if (doc.schema !== "jenevelle-v4-browser-matrix/1") {
    errors.push(`Unexpected schema: ${doc.schema}`);
  }
  if (doc.verdict !== "passed") {
    errors.push(`Top-level matrix verdict is not passed: ${doc.verdict}`);
  }
  const totals = doc.totals || {};
  if (!(totals.executed > 0 && totals.passed === totals.executed && totals.failed === 0)) {
    errors.push(`Invalid totals: ${JSON.stringify(totals)}`);
  }
  if (doc.coverage_audit?.positive_all_d1_d5_p1_p3?.ok !== true) {
    errors.push("coverage_audit.positive_all_d1_d5_p1_p3 is not ok");
  }
  if (doc.coverage_audit?.negative_omitted_p2_detected?.verdict !== "passed") {
    errors.push("Embedded SWB4-068 negative control did not pass");
  }

  // Browser coverage: Chromium, Firefox, WebKit, Brave
  const browserEntries = Array.isArray(doc.browsers) ? doc.browsers : [];
  for (const reqB of ["brave", "chromium", "firefox", "webkit"]) {
    const b = browserEntries.find((x) => String(x.browser || "").toLowerCase() === reqB);
    if (!b || b.available !== true || b.verdict !== "passed" || b.failed !== 0 || !(b.passed > 0)) {
      errors.push(`Missing or failing browser coverage for ${reqB}`);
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

  // Prescribed cases D1..D5 and P1..P3 across all 4 browsers
  const requiredCases = ["D1", "D2", "D3", "D4", "D5", "P1", "P2", "P3"];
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
    }
  }

  // Verify captured PNG artifacts exist and match SHA-256 digests
  const screenshots = Array.isArray(doc.screenshots) ? doc.screenshots : [];
  if (screenshots.length === 0) {
    errors.push("No inspected screenshot captures cited");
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

function main() {
  const [req, receiptPath] = process.argv.slice(2);
  if (!req || !receiptPath) {
    console.error("Usage: node browser_qa_validator.mjs <SWB4-064|SWB4-068> <receipt.json>");
    process.exit(64);
  }
  if (!fs.existsSync(receiptPath)) {
    console.error(`${req}: missing measured receipt at ${receiptPath}`);
    process.exit(69);
  }
  const doc = JSON.parse(fs.readFileSync(receiptPath, "utf8"));

  if (req === "SWB4-064") {
    const pos = validateSwb4064Trace(doc);

    // Independent negative control 1: strip paint markers (fcp_ms / lcp_ms)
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

    const ok = pos.ok && !ncPaint.ok && !ncClip.ok;
    console.log(
      JSON.stringify(
        {
          requirement: req,
          receipt_path: receiptPath,
          receipt_sha256: sha256File(receiptPath),
          verdict: ok ? "passed" : "failed",
          positive: pos,
          negative_controls: {
            missing_paint_marker_rejected: !ncPaint.ok,
            missing_paint_errors: ncPaint.errors,
            missing_clip_switch_rejected: !ncClip.ok,
            missing_clip_switch_errors: ncClip.errors,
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

    const ok = pos.ok && !ncScreenshotOnly.ok && !ncNoPhone.ok && !ncNoBrave.ok;
    console.log(
      JSON.stringify(
        {
          requirement: req,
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
