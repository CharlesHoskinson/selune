#!/usr/bin/env node
/**
 * Jenevelle v5 BrowserStack Host-Agnostic Credential Launcher Seam & Contract Verifier
 *
 * Strictly host-agnostic (OR-05): reads BROWSERSTACK_USERNAME and
 * BROWSERSTACK_ACCESS_KEY exclusively from the injected process environment.
 * Zero credential files, zero argv credential flags, zero repository configs,
 * zero built-in credential daemons, zero live BrowserStack sessions in Wave 1.
 *
 * Resolves Wave 1 N08-A + SPEC-R2-L02 (Safari W3C WebDriver diagnostic
 * bootstrap capture & Playwright WebKit tool_injected_style separation).
 */

import { spawn } from "node:child_process";
import crypto from "node:crypto";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import vm from "node:vm";
import { fileURLToPath } from "node:url";

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);

export const VERDICT_VOCABULARY = Object.freeze([
  "proved",
  "passed",
  "failed",
  "disproved",
  "counterexample",
  "timeout",
  "unknown",
  "unsupported",
  "cancelled",
  "tool-error",
]);

export const L0_ALLOWED_VERDICTS = Object.freeze([
  "passed",
  "failed",
  "timeout",
  "unknown",
  "unsupported",
  "cancelled",
  "tool-error",
]);

export const CREDENTIAL_ENV_VARS = Object.freeze([
  "BROWSERSTACK_USERNAME",
  "BROWSERSTACK_ACCESS_KEY",
]);

export const START_ACK_EVENT = "runner_start_ack";
export const ENV_CHECK_EVENT = "runner_env_check";
export const CHILD_ENV_MISSING_EXIT_CODE = 78;
export const CHILD_FORBIDDEN_SOURCE_EXIT_CODE = 79;
export const LAUNCHER_LOCKED_EXIT_CODE = 75;

export const FORBIDDEN_ARGV_PREFIXES = Object.freeze([
  "--username",
  "--access-key",
  "--access_key",
  "--browserstack-username",
  "--browserstack-access-key",
  "--credential-file",
  "--credentials-file",
  "--credentials",
  "--auth",
  "BROWSERSTACK_USERNAME=",
  "BROWSERSTACK_ACCESS_KEY=",
]);

const KNOWN_SOFTWARE_RENDERER_PATTERNS = Object.freeze([
  /swiftshader/i,
  /llvmpipe/i,
  /softpipe/i,
  /microsoft basic render/i,
  /\bwarp\b/i,
  /apple software/i,
  /google swiftshader/i,
  /angle.*swiftshader/i,
  /mesa.*llvmpipe/i,
]);

/**
 * Early same-origin bootstrap script served as an external script at
 * /__jenevelle_diag_bootstrap.js under strict CSP (no 'unsafe-inline').
 * Buffers securitypolicyviolation, error, and unhandledrejection in page
 * memory for W3C WebDriver Execute Script draining prior to any screenshot.
 */
export const BOOTSTRAP_LISTENER_SOURCE = `(function () {
  "use strict";
  if (window.__JENEVELLE_DIAG_BUFFER__) {
    return;
  }
  var state = {
    schema: "jenevelle-v5-diag-buffer/1",
    phase: "pre_screenshot",
    seq: 0,
    preScreenshotDrainMs: null,
    events: []
  };
  function nowMs() {
    return typeof performance !== "undefined" && typeof performance.now === "function"
      ? performance.now()
      : Date.now();
  }
  function pushEvent(record) {
    state.seq += 1;
    record.seq = state.seq;
    record.phase = state.phase;
    record.perf_now_ms = nowMs();
    state.events.push(record);
  }
  document.addEventListener("securitypolicyviolation", function (ev) {
    pushEvent({
      event_type: "securitypolicyviolation",
      effective_directive: String(ev.effectiveDirective || ""),
      violated_directive: String(ev.violatedDirective || ""),
      blocked_uri: String(ev.blockedURI || ""),
      document_uri: String(ev.documentURI || ""),
      source_file: String(ev.sourceFile || ""),
      line_number: Number(ev.lineNumber || 0),
      column_number: Number(ev.columnNumber || 0),
      sample: String(ev.sample || ""),
      disposition: String(ev.disposition || ""),
      status_code: Number(ev.statusCode || 0),
      message: "",
      stack: ""
    });
  }, true);
  window.addEventListener("error", function (ev) {
    pushEvent({
      event_type: "error",
      effective_directive: "",
      violated_directive: "",
      blocked_uri: "",
      document_uri: String(document.location && document.location.href || ""),
      source_file: String(ev.filename || ""),
      line_number: Number(ev.lineno || 0),
      column_number: Number(ev.colno || 0),
      sample: "",
      disposition: "",
      status_code: 0,
      message: String(ev.message || ""),
      stack: ev.error && ev.error.stack ? String(ev.error.stack) : ""
    });
  }, true);
  window.addEventListener("unhandledrejection", function (ev) {
    var reason = ev && ev.reason;
    pushEvent({
      event_type: "unhandledrejection",
      effective_directive: "",
      violated_directive: "",
      blocked_uri: "",
      document_uri: String(document.location && document.location.href || ""),
      source_file: "",
      line_number: 0,
      column_number: 0,
      sample: "",
      disposition: "",
      status_code: 0,
      message: reason && reason.message ? String(reason.message) : String(reason || ""),
      stack: reason && reason.stack ? String(reason.stack) : ""
    });
  }, true);
  window.__JENEVELLE_DIAG_BUFFER__ = {
    drainPreScreenshot: function () {
      var drainedAt = nowMs();
      var pre = state.events.filter(function (e) { return e.phase === "pre_screenshot"; });
      state.preScreenshotDrainMs = drainedAt;
      state.phase = "post_screenshot";
      return {
        phase: "pre_screenshot",
        drained_at_ms: drainedAt,
        next_phase: state.phase,
        events: pre
      };
    },
    drainPostScreenshot: function () {
      var drainedAt = nowMs();
      var post = state.events.filter(function (e) { return e.phase === "post_screenshot"; });
      return {
        phase: "post_screenshot",
        drained_at_ms: drainedAt,
        pre_screenshot_drain_ms: state.preScreenshotDrainMs,
        events: post
      };
    }
  };
})();
`;

export function loadMatrixPlan(planPath = path.join(__dirname, "matrix-plan.json")) {
  return JSON.parse(fs.readFileSync(planPath, "utf8"));
}

export function loadCspCaptureContract(
  contractPath = path.join(__dirname, "csp-capture-contract.json")
) {
  return JSON.parse(fs.readFileSync(contractPath, "utf8"));
}

function escapeRegExp(literal) {
  return literal.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
}

function toBase64Url(b64) {
  return b64.replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/g, "");
}

/**
 * Builds a strict secret redactor covering raw credential values and all
 * derived auth forms (user:key, URL-escaped, HTTP Basic base64, base64url).
 */
export function createRedactor(secrets = {}) {
  const rawTokens = new Set();
  const user = typeof secrets.username === "string" ? secrets.username : "";
  const key = typeof secrets.accessKey === "string" ? secrets.accessKey : "";
  const extra = Array.isArray(secrets.extra) ? secrets.extra : [];

  const addToken = (tok) => {
    if (typeof tok === "string" && tok.length >= 3) {
      rawTokens.add(tok);
    }
  };

  if (user) {
    addToken(user);
    addToken(encodeURIComponent(user));
    const userB64 = Buffer.from(user, "utf8").toString("base64");
    addToken(userB64);
    addToken(toBase64Url(userB64));
  }
  if (key) {
    addToken(key);
    addToken(encodeURIComponent(key));
    const keyB64 = Buffer.from(key, "utf8").toString("base64");
    addToken(keyB64);
    addToken(toBase64Url(keyB64));
  }
  if (user && key) {
    const pair = `${user}:${key}`;
    addToken(pair);
    addToken(encodeURIComponent(pair));
    const basicB64 = Buffer.from(pair, "utf8").toString("base64");
    addToken(basicB64);
    addToken(toBase64Url(basicB64));
    addToken(`Basic ${basicB64}`);
  }
  for (const item of extra) {
    addToken(item);
  }

  // Sort longest-first so compound tokens (Basic ..., user:key) redact cleanly.
  const sortedTokens = Array.from(rawTokens).sort((a, b) => b.length - a.length);
  const literalRegexes = sortedTokens.map((t) => new RegExp(escapeRegExp(t), "g"));

  const redactString = (input) => {
    if (typeof input !== "string") {
      return input;
    }
    let out = input;
    for (const rx of literalRegexes) {
      out = out.replace(rx, "[REDACTED]");
    }
    out = out.replace(/\bBasic\s+[A-Za-z0-9+/=_-]{8,}\b/g, "Basic [REDACTED]");
    out = out.replace(/(https?:\/\/|wss?:\/\/)([^:@/\s]+):([^@/\s]+)@/gi, "$1[REDACTED]:[REDACTED]@");
    return out;
  };

  const redactValue = (val) => {
    if (typeof val === "string") {
      return redactString(val);
    }
    if (Array.isArray(val)) {
      return val.map((v) => redactValue(v));
    }
    if (val && typeof val === "object") {
      const out = {};
      for (const [k, v] of Object.entries(val)) {
        const lower = k.toLowerCase();
        if (
          lower === "authorization" ||
          lower === "browserstack_access_key" ||
          lower === "browserstack_username" ||
          lower === "access_key" ||
          lower === "accesskey"
        ) {
          out[k] = "[REDACTED]";
        } else {
          out[k] = redactValue(v);
        }
      }
      return out;
    }
    return val;
  };

  const findLeaks = (payload) => {
    const text = typeof payload === "string" ? payload : JSON.stringify(payload);
    const hits = [];
    for (let i = 0; i < sortedTokens.length; i += 1) {
      if (text.includes(sortedTokens[i])) {
        hits.push(`secret_token_${i}`);
      }
    }
    if (/\bBasic\s+(?!\[REDACTED\])[A-Za-z0-9+/=_-]{8,}\b/.test(text)) {
      hits.push("raw_basic_auth_header");
    }
    if (/(https?:\/\/|wss?:\/\/)(?!\[REDACTED\]:\[REDACTED\]@)[^:@/\s]+:[^@/\s]+@/i.test(text)) {
      hits.push("url_embedded_userinfo");
    }
    return hits;
  };

  return {
    redactString,
    redactValue,
    findLeaks,
    assertNoSecretLeak(payload) {
      const leaks = findLeaks(payload);
      if (leaks.length > 0) {
        return { ok: false, leak_categories: leaks };
      }
      return { ok: true, leak_categories: [] };
    },
  };
}

/**
 * Checks process argv for forbidden credential CLI flags.
 */
export function detectForbiddenArgvCredentials(argv = []) {
  const flagged = [];
  for (const raw of argv) {
    if (typeof raw !== "string") continue;
    const lower = raw.toLowerCase();
    for (const prefix of FORBIDDEN_ARGV_PREFIXES) {
      const pLower = prefix.toLowerCase();
      if (lower === pLower || lower.startsWith(`${pLower}=`) || lower.startsWith(pLower)) {
        // Record only the sanitized flag prefix, never the argument value!
        flagged.push(prefix);
        break;
      }
    }
  }
  return flagged;
}

/**
 * Strictly host-agnostic, environment-only credential reader (SWB5-101, OR-05).
 * Reads BROWSERSTACK_USERNAME and BROWSERSTACK_ACCESS_KEY exclusively from env.
 * Refuses argv credential flags and any explicit credential file/config option.
 */
export function readInjectedCredentials(env = process.env, options = {}) {
  const argv = Array.isArray(options.argv) ? options.argv : [];
  const forbiddenArgv = detectForbiddenArgvCredentials(argv);
  if (forbiddenArgv.length > 0) {
    return {
      ok: false,
      reason: "credential_source_forbidden_argv",
      forbidden_flags: forbiddenArgv,
      source: "rejected",
      credentials: null,
    };
  }

  if (options.credentialFile || options.configFile || options.credentialsPath) {
    return {
      ok: false,
      reason: "credential_source_forbidden_file",
      source: "rejected",
      credentials: null,
    };
  }

  const missingVars = [];
  const rawUser = env && Object.prototype.hasOwnProperty.call(env, "BROWSERSTACK_USERNAME")
    ? env.BROWSERSTACK_USERNAME
    : undefined;
  const rawKey = env && Object.prototype.hasOwnProperty.call(env, "BROWSERSTACK_ACCESS_KEY")
    ? env.BROWSERSTACK_ACCESS_KEY
    : undefined;

  if (typeof rawUser !== "string" || rawUser.trim().length === 0) {
    missingVars.push("BROWSERSTACK_USERNAME");
  }
  if (typeof rawKey !== "string" || rawKey.trim().length === 0) {
    missingVars.push("BROWSERSTACK_ACCESS_KEY");
  }

  if (missingVars.length > 0) {
    return {
      ok: false,
      reason: "credential_environment_missing",
      missing_vars: missingVars,
      source: "process_env",
      credentials: null,
    };
  }

  return {
    ok: true,
    reason: "credentials_present_in_env",
    missing_vars: [],
    source: "process_env",
    credentials: Object.freeze({
      username: rawUser,
      accessKey: rawKey,
    }),
  };
}

/**
 * Constructs an HTTPS-only Authorization: Basic header without ever embedding
 * credentials in URLs. Refuses non-HTTPS transport.
 */
export function buildHttpsAuthContext(credentials, targetUrl) {
  let parsed;
  try {
    parsed = new URL(targetUrl);
  } catch {
    return { ok: false, reason: "invalid_provider_url" };
  }
  if (parsed.protocol !== "https:") {
    return { ok: false, reason: "insecure_provider_transport" };
  }
  if (parsed.username || parsed.password) {
    return { ok: false, reason: "url_embedded_credentials_forbidden" };
  }
  if (
    !credentials ||
    typeof credentials.username !== "string" ||
    typeof credentials.accessKey !== "string" ||
    !credentials.username.trim() ||
    !credentials.accessKey.trim()
  ) {
    return { ok: false, reason: "credential_environment_missing" };
  }

  const basicEncoded = Buffer.from(
    `${credentials.username}:${credentials.accessKey}`,
    "utf8"
  ).toString("base64");

  return {
    ok: true,
    url: `${parsed.origin}${parsed.pathname}`,
    headers: {
      Authorization: `Basic ${basicEncoded}`,
      "Content-Type": "application/json; charset=utf-8",
    },
    sanitized_metadata: buildSanitizedRequestMetadata(targetUrl, "POST"),
  };
}

export function buildSanitizedRequestMetadata(targetUrl, method = "POST") {
  const parsed = new URL(targetUrl);
  return {
    method: String(method).toUpperCase(),
    protocol: parsed.protocol,
    host: parsed.host,
    pathname: parsed.pathname,
    auth_scheme: "https_basic_redacted",
    url_contains_userinfo: false,
  };
}

/**
 * Settles every planned row in matrixPlan as unknown + blocked with zero
 * BrowserStack session requests, zero retries, and zero secret prompts.
 */
export function settleBlockedMatrix(matrixPlan, details) {
  const reason = details.reason;
  const launcherExitCode =
    details.launcherExitCode === undefined ? null : details.launcherExitCode;
  const spawnErrorCode = details.spawnErrorCode || null;
  const rows = matrixPlan.rows.map((row) => ({
    row_id: row.row_id,
    client: row.client,
    verdict: "unknown",
    evidence_tier: "L0",
    blocked: true,
    started: false,
    reason,
    launcher_exit_code: launcherExitCode,
    spawn_error_code: spawnErrorCode,
    session_id_sanitized: null,
    requested_rendering_mode: row.requested_rendering_mode,
    observed_renderer_class: null,
    adapter_observation: null,
    provider_graphics_corroboration: null,
    native_wgsl_execution: null,
    unit_allocation_limits: null,
    csp_and_diagnostics: null,
    pixel_evidence: null,
    timing_evidence: null,
    teardown: {
      required: false,
      session_closed: false,
      tunnel_closed: false,
      status: "skipped_unstarted",
      error: null,
    },
    provenance: {
      git_commit: matrixPlan.base_commit,
      git_tree: null,
      artifact_sha256: null,
      fixture_sha256: null,
      profile_sha256: null,
    },
  }));

  return {
    schema: "jenevelle-v5-browserstack-batch-settlement/1",
    verdict: "unknown",
    evidence_tier: "L0",
    blocked: true,
    reason,
    launch_result: details.launchResult,
    runner_result: details.runnerResult || null,
    provider_result: null,
    counters: {
      planned_rows: matrixPlan.rows.length,
      settled_rows: rows.length,
      session_requests: 0,
      launcher_attempts: 1,
      launcher_retries: 0,
      secret_prompts: 0,
    },
    stderr_withheld_from_evidence: true,
    rows,
  };
}

/**
 * Matrix supervisor launcher seam (design.md:203, SWB5-102).
 * Spawns the external noninteractive credential launcher with closed stdin,
 * distinguishes pre-start-ack launcher failures from post-start-ack runner/env
 * failures, withholds launcher stderr from evidence, never retries, and emits
 * zero session requests and zero secret prompts on any failure path.
 */
export function superviseLauncher({
  launcherCmd,
  launcherArgs = [],
  matrixPlan,
  env = process.env,
  cwd = process.cwd(),
  timeoutMs = 15000,
}) {
  return new Promise((resolve) => {
    const stdoutChunks = [];
    let settled = false;
    let timer = null;

    const finish = (result) => {
      if (settled) return;
      settled = true;
      if (timer) clearTimeout(timer);
      resolve(result);
    };

    let child;
    try {
      child = spawn(launcherCmd, launcherArgs, {
        cwd,
        env,
        // Strictly noninteractive: closed stdin; stdout/stderr piped, stderr withheld from evidence.
        stdio: ["ignore", "pipe", "pipe"],
      });
    } catch (err) {
      const code = err && err.code ? String(err.code) : "SPAWN_SYNC_ERROR";
      const launchResult = {
        ok: false,
        started: false,
        start_ack_received: false,
        launcher_exit_code: null,
        spawn_error_code: code,
        reason: "credential_launcher_error",
      };
      finish(
        settleBlockedMatrix(matrixPlan, {
          reason: "credential_launcher_error",
          launcherExitCode: null,
          spawnErrorCode: code,
          launchResult,
          runnerResult: null,
        })
      );
      return;
    }

    timer = setTimeout(() => {
      try {
        child.kill("SIGKILL");
      } catch {
        // Ignore kill error after exit.
      }
      const launchResult = {
        ok: false,
        started: false,
        start_ack_received: false,
        launcher_exit_code: null,
        spawn_error_code: "ETIMEDOUT",
        reason: "credential_launcher_error",
      };
      finish(
        settleBlockedMatrix(matrixPlan, {
          reason: "credential_launcher_error",
          launcherExitCode: null,
          spawnErrorCode: "ETIMEDOUT",
          launchResult,
          runnerResult: null,
        })
      );
    }, timeoutMs);

    child.stdout.on("data", (chunk) => {
      stdoutChunks.push(Buffer.isBuffer(chunk) ? chunk : Buffer.from(String(chunk), "utf8"));
    });

    // Drain stderr silently so child never blocks on pipe buffer, while keeping stderr strictly out of evidence.
    child.stderr.on("data", () => {});

    child.on("error", (err) => {
      const code = err && err.code ? String(err.code) : "SPAWN_ERROR";
      const launchResult = {
        ok: false,
        started: false,
        start_ack_received: false,
        launcher_exit_code: null,
        spawn_error_code: code,
        reason: "credential_launcher_error",
      };
      finish(
        settleBlockedMatrix(matrixPlan, {
          reason: "credential_launcher_error",
          launcherExitCode: null,
          spawnErrorCode: code,
          launchResult,
          runnerResult: null,
        })
      );
    });

    child.on("close", (exitCode, signal) => {
      const stdoutBuf = Buffer.concat(stdoutChunks).toString("utf8");
      const lines = stdoutBuf
        .split(/\r?\n/)
        .map((l) => l.trim())
        .filter(Boolean);

      let startAck = null;
      let envCheck = null;
      for (const line of lines) {
        if (!line.startsWith("{")) continue;
        try {
          const parsed = JSON.parse(line);
          if (parsed && parsed.event === START_ACK_EVENT && !startAck) {
            startAck = parsed;
          } else if (parsed && parsed.event === ENV_CHECK_EVENT) {
            envCheck = parsed;
          }
        } catch {
          // Ignore non-JSON stdout lines.
        }
      }

      if (!startAck) {
        const isLocked = exitCode === LAUNCHER_LOCKED_EXIT_CODE;
        const reason = isLocked ? "credential_launcher_locked" : "credential_launcher_error";
        const launchResult = {
          ok: false,
          started: false,
          start_ack_received: false,
          launcher_exit_code: typeof exitCode === "number" ? exitCode : null,
          signal: signal || null,
          spawn_error_code: null,
          reason,
        };
        finish(
          settleBlockedMatrix(matrixPlan, {
            reason,
            launcherExitCode: typeof exitCode === "number" ? exitCode : null,
            spawnErrorCode: null,
            launchResult,
            runnerResult: null,
          })
        );
        return;
      }

      // Child emitted sanitized start acknowledgement before env check!
      const launchResult = {
        ok: true,
        started: true,
        start_ack_received: true,
        start_ack_schema: startAck.schema || null,
        launcher_exit_code: 0,
        spawn_error_code: null,
        reason: "launcher_started_child",
      };

      if (envCheck && envCheck.ok === false) {
        const runnerReason = envCheck.reason || "credential_environment_missing";
        const runnerResult = {
          ok: false,
          exit_code: typeof exitCode === "number" ? exitCode : null,
          reason: runnerReason,
          missing_vars: Array.isArray(envCheck.missing_vars) ? envCheck.missing_vars : [],
          session_requests: 0,
          retries: 0,
          secret_prompts: 0,
        };
        finish(
          settleBlockedMatrix(matrixPlan, {
            reason: runnerReason,
            launcherExitCode: 0,
            spawnErrorCode: null,
            launchResult,
            runnerResult,
          })
        );
        return;
      }

      if (exitCode !== 0) {
        const runnerResult = {
          ok: false,
          exit_code: typeof exitCode === "number" ? exitCode : null,
          signal: signal || null,
          reason: "runner_nonzero_exit_after_start_ack",
          session_requests: 0,
          retries: 0,
          secret_prompts: 0,
        };
        finish(
          settleBlockedMatrix(matrixPlan, {
            reason: "runner_nonzero_exit_after_start_ack",
            launcherExitCode: 0,
            spawnErrorCode: null,
            launchResult,
            runnerResult,
          })
        );
        return;
      }

      finish({
        schema: "jenevelle-v5-browserstack-batch-settlement/1",
        verdict: "passed",
        evidence_tier: "L0",
        blocked: false,
        reason: "child_env_seam_verified_offline",
        launch_result: launchResult,
        runner_result: {
          ok: true,
          exit_code: 0,
          env_injected: true,
          auth_metadata: envCheck ? envCheck.auth_metadata || null : null,
          session_requests: 0,
          retries: 0,
          secret_prompts: 0,
        },
        provider_result: null,
        counters: {
          planned_rows: matrixPlan.rows.length,
          settled_rows: 0,
          session_requests: 0,
          launcher_attempts: 1,
          launcher_retries: 0,
          secret_prompts: 0,
        },
        stderr_withheld_from_evidence: true,
        rows: [],
      });
    });
  });
}

/**
 * Validates matrix-plan.json completeness and device/client constraints (SWB5-103).
 */
export function validateMatrixPlan(plan) {
  const errors = [];
  const requiredIds = [
    "win11-chrome-wgpu",
    "win11-chrome-gl",
    "win11-edge-wgpu",
    "win11-edge-gl",
    "macos-safari-wgpu",
    "macos-chrome-wgpu",
    "ios-safari-real",
    "android-chrome-real",
  ];

  if (!plan || !Array.isArray(plan.rows)) {
    return { ok: false, errors: ["matrix_plan_missing_rows"] };
  }

  const byId = new Map();
  for (const row of plan.rows) {
    if (!row || typeof row.row_id !== "string") {
      errors.push("row_missing_row_id");
      continue;
    }
    if (byId.has(row.row_id)) {
      errors.push(`duplicate_row_id:${row.row_id}`);
    }
    byId.set(row.row_id, row);
  }

  for (const reqId of requiredIds) {
    if (!byId.has(reqId)) {
      errors.push(`missing_required_row:${reqId}`);
    }
  }

  // Safari rows MUST use W3C WebDriver, never Playwright WebKit.
  for (const safariId of ["macos-safari-wgpu", "ios-safari-real"]) {
    const row = byId.get(safariId);
    if (row) {
      if (row.client !== "webdriver") {
        errors.push(`safari_row_must_use_webdriver:${safariId}:${row.client}`);
      }
      if (row.browser !== "safari") {
        errors.push(`safari_row_invalid_browser:${safariId}:${row.browser}`);
      }
      if (row.csp_capture_profile !== "safari_webdriver_spec_r2_l02") {
        errors.push(`safari_row_missing_spec_r2_l02_profile:${safariId}`);
      }
    }
  }

  // Real mobile rows MUST be real devices, never emulated Chromium mobile.
  for (const mobileSpec of [
    { id: "ios-safari-real", os: "ios", browser: "safari" },
    { id: "android-chrome-real", os: "android", browser: "chrome" },
  ]) {
    const row = byId.get(mobileSpec.id);
    if (row) {
      if (row.real_device !== true || row.emulated_mobile !== false) {
        errors.push(`real_mobile_row_must_not_be_emulated:${mobileSpec.id}`);
      }
      if (!row.device_name || typeof row.device_name !== "string") {
        errors.push(`real_mobile_row_missing_device_name:${mobileSpec.id}`);
      }
      if (row.os !== mobileSpec.os || row.browser !== mobileSpec.browser) {
        errors.push(`real_mobile_row_os_browser_mismatch:${mobileSpec.id}`);
      }
      const bstackOpts = row.requested_capabilities && row.requested_capabilities["bstack:options"];
      if (!bstackOpts || bstackOpts.realMobile !== true) {
        errors.push(`real_mobile_row_missing_bstack_realMobile_true:${mobileSpec.id}`);
      }
    }
  }

  // Forced WebGL2 fallback rows MUST be explicit and cannot settle hardware rows.
  for (const glId of ["win11-chrome-gl", "win11-edge-gl"]) {
    const row = byId.get(glId);
    if (row) {
      if (row.fallback_mode !== true || row.can_settle_hardware_row !== false) {
        errors.push(`forced_webgl2_row_invalid_flags:${glId}`);
      }
    }
  }

  // Desktop Chromium rows MUST explicitly specify playwright client.
  for (const chrId of [
    "win11-chrome-wgpu",
    "win11-chrome-gl",
    "win11-edge-wgpu",
    "win11-edge-gl",
    "macos-chrome-wgpu",
  ]) {
    const row = byId.get(chrId);
    if (row && row.client !== "playwright") {
      errors.push(`desktop_chromium_row_expected_playwright:${chrId}:${row.client}`);
    }
  }

  // Separate CSP comparison control row must not replace primary Safari rows.
  const controls = Array.isArray(plan.comparison_control_rows) ? plan.comparison_control_rows : [];
  const webkitCtrl = controls.find((r) => r.row_id === "macos-webkit-csp-control");
  if (!webkitCtrl) {
    errors.push("missing_playwright_webkit_csp_comparison_control_row");
  } else if (
    webkitCtrl.client !== "playwright" ||
    webkitCtrl.replaces_primary_safari_rows !== false ||
    webkitCtrl.csp_capture_profile !== "playwright_webkit_csp_comparison"
  ) {
    errors.push("invalid_playwright_webkit_csp_comparison_control_row");
  }

  return { ok: errors.length === 0, errors };
}

/**
 * Validates terminal completeness of a settled matrix receipt (SWB5-106).
 */
export function validateMatrixCompleteness(plan, settledRows) {
  const errors = [];
  if (!Array.isArray(settledRows)) {
    return { ok: false, errors: ["settled_rows_not_array"] };
  }
  const byId = new Map();
  for (const row of settledRows) {
    if (!row || typeof row.row_id !== "string") {
      errors.push("settled_row_missing_row_id");
      continue;
    }
    if (byId.has(row.row_id)) {
      errors.push(`duplicate_settled_row:${row.row_id}`);
    }
    byId.set(row.row_id, row);

    if (!L0_ALLOWED_VERDICTS.includes(row.verdict)) {
      errors.push(`invalid_l0_verdict:${row.row_id}:${row.verdict}`);
    }
    if (row.evidence_tier !== "L0") {
      errors.push(`invalid_evidence_tier:${row.row_id}:${row.evidence_tier}`);
    }
    if (row.started === true) {
      if (
        !row.teardown ||
        (row.teardown.status !== "closed" && row.teardown.status !== "close_failed")
      ) {
        errors.push(`started_session_missing_teardown_outcome:${row.row_id}`);
      }
    }
  }

  for (const planned of plan.rows) {
    if (!byId.has(planned.row_id)) {
      errors.push(`omitted_planned_row:${planned.row_id}`);
    }
  }

  return { ok: errors.length === 0, errors };
}

/**
 * Observed renderer evidence classifier (SWB5-081 / SWB5-104).
 * Ignores requested GPU flags completely; preserves empty browser device and
 * description strings verbatim.
 */
export function classifyObservedRenderer(obs) {
  if (!obs || typeof obs !== "object") {
    return { observed_renderer_class: "unknown", reason: "missing_observation" };
  }

  if (obs.active_backend === "webgl2" && obs.webgl2_pixels_ok === true) {
    return { observed_renderer_class: "webgl2_fallback", reason: "live_webgl2_observed" };
  }

  const adapter = obs.adapter_observation || null;
  if (!adapter || adapter.adapter_present !== true) {
    return {
      observed_renderer_class: obs.unsupported_reason ? "unsupported" : "unknown",
      reason: obs.unsupported_reason || "no_webgpu_adapter",
    };
  }

  const vendor = typeof adapter.vendor === "string" ? adapter.vendor : "";
  const architecture = typeof adapter.architecture === "string" ? adapter.architecture : "";
  const device = typeof adapter.device === "string" ? adapter.device : "";
  const description = typeof adapter.description === "string" ? adapter.description : "";

  const probeStrings = [
    vendor,
    architecture,
    device,
    description,
    obs.provider_graphics_corroboration && obs.provider_graphics_corroboration.gpu_model
      ? String(obs.provider_graphics_corroboration.gpu_model)
      : "",
  ];
  const isKnownSoftware = probeStrings.some((s) =>
    KNOWN_SOFTWARE_RENDERER_PATTERNS.some((rx) => rx.test(s))
  );
  if (isKnownSoftware || adapter.is_fallback_adapter === true) {
    return {
      observed_renderer_class: "software_webgpu",
      reason: isKnownSoftware ? "known_software_renderer_observed" : "fallback_adapter_true",
      verbatim_adapter_fields: { vendor, architecture, device, description },
    };
  }

  // Condition 1: exact boolean false fallback observation.
  if (adapter.is_fallback_adapter !== false) {
    return {
      observed_renderer_class: "unknown",
      reason: "missing_false_fallback_observation",
      verbatim_adapter_fields: { vendor, architecture, device, description },
    };
  }

  // Condition 2: nonempty vendor and architecture (device/description may be "").
  if (vendor.trim().length === 0 || architecture.trim().length === 0) {
    return {
      observed_renderer_class: "unknown",
      reason: "missing_vendor_or_architecture",
      verbatim_adapter_fields: { vendor, architecture, device, description },
    };
  }

  // Condition 3: real GPUDevice with successful native WGSL submissions and readbacks.
  const wgsl = obs.native_wgsl_execution || {};
  if (
    wgsl.real_gpu_device !== true ||
    typeof wgsl.wgsl_submissions !== "number" ||
    wgsl.wgsl_submissions <= 0 ||
    wgsl.readbacks_ok !== true
  ) {
    return {
      observed_renderer_class: "unknown",
      reason: "missing_native_wgsl_execution_or_readback",
      verbatim_adapter_fields: { vendor, architecture, device, description },
    };
  }

  // Condition 4: trusted host/provider graphics corroboration of GPU model, driver, and backend.
  const corr = obs.provider_graphics_corroboration || {};
  const hasCorroboration =
    corr.available === true &&
    typeof corr.gpu_model === "string" &&
    corr.gpu_model.trim().length > 0 &&
    typeof corr.driver === "string" &&
    corr.driver.trim().length > 0 &&
    typeof corr.graphics_backend === "string" &&
    corr.graphics_backend.trim().length > 0;

  if (!hasCorroboration) {
    return {
      observed_renderer_class: "unknown",
      reason: "missing_provider_graphics_corroboration",
      verbatim_adapter_fields: { vendor, architecture, device, description },
    };
  }

  return {
    observed_renderer_class: "hardware_webgpu",
    reason: "corroborated_native_hardware_webgpu",
    verbatim_adapter_fields: { vendor, architecture, device, description },
  };
}

function isApplicationScriptSource(sourceFile) {
  if (typeof sourceFile !== "string" || sourceFile.trim().length === 0) {
    return false;
  }
  return /^https?:\/\//i.test(sourceFile) || sourceFile.startsWith("/");
}

/**
 * Evaluates CSP and diagnostic capture records against csp-capture-contract.json
 * (SPEC-R2-L02 and SWB5-105).
 */
export function evaluateCspDiagnostics(contract, record) {
  const failures = [];
  const profile = contract && contract.profiles && contract.profiles[record.profile_id];
  if (!profile) {
    return {
      verdict: "failed",
      application_verdict: "failed",
      pixel_verdict: "failed",
      post_screenshot_tool_diagnostics: [],
      failures: [`unknown_csp_profile:${record.profile_id}`],
    };
  }

  // 1. Strict CSP header verification (never allow weakened policy).
  const header = typeof record.strict_csp_header === "string" ? record.strict_csp_header : "";
  if (!header) {
    failures.push("missing_strict_csp_header");
  }
  for (const forbidden of contract.strict_csp_policy.forbidden_policy_tokens) {
    if (header.toLowerCase().includes(forbidden.toLowerCase())) {
      failures.push(`weakened_csp_forbidden_token:${forbidden}`);
    }
  }
  if (!/style-src\s+'self'/i.test(header)) {
    failures.push("missing_strict_style_src_self");
  }

  // 2. Safari / W3C WebDriver console_text sentinel & pre-screenshot Execute Script drain order.
  if (profile.client === "webdriver") {
    if (profile.forbid_empty_console_fabrication && record.console_text !== "unavailable_webdriver") {
      failures.push(`webdriver_console_text_must_be_unavailable_webdriver:${record.console_text}`);
    }
  }

  if (
    typeof record.pre_screenshot_drain_ms !== "number" ||
    typeof record.screenshot_start_ms !== "number" ||
    record.pre_screenshot_drain_ms > record.screenshot_start_ms
  ) {
    failures.push("pre_screenshot_drain_must_precede_screenshot_call");
  }

  // 3. Pre-screenshot application records (bootstrap buffer + optional /csp-report).
  const preEvents = Array.isArray(record.pre_screenshot_events) ? record.pre_screenshot_events : [];
  const serverPre = Array.isArray(record.server_csp_reports_pre_screenshot)
    ? record.server_csp_reports_pre_screenshot
    : [];

  if (preEvents.length > 0) {
    failures.push(`pre_screenshot_application_events:${preEvents.length}`);
  }
  if (serverPre.length > 0) {
    failures.push(`pre_screenshot_server_csp_reports:${serverPre.length}`);
  }

  // 4. Post-screenshot diagnostics: strict attribution for tool_injected_style ONLY on Playwright WebKit.
  const postEvents = Array.isArray(record.post_screenshot_events) ? record.post_screenshot_events : [];
  const postToolDiagnostics = [];
  const postUnattributed = [];

  for (const ev of postEvents) {
    const isStyleDirective =
      ev.effective_directive === "style-src" || ev.effective_directive === "style-src-elem";
    const isInlineBlocked = ev.blocked_uri === "inline" || ev.blocked_uri === "";
    const inScreenshotWindow =
      typeof ev.perf_now_ms === "number" &&
      typeof record.screenshot_start_ms === "number" &&
      typeof record.screenshot_end_ms === "number" &&
      ev.perf_now_ms >= record.screenshot_start_ms &&
      ev.perf_now_ms <= record.screenshot_end_ms;
    const isToolAttributed =
      profile.allow_tool_injected_style_exemption === true &&
      record.client === "playwright" &&
      record.browser_engine === "webkit" &&
      ev.event_type === "securitypolicyviolation" &&
      ev.phase === "post_screenshot" &&
      inScreenshotWindow &&
      isStyleDirective &&
      isInlineBlocked &&
      ev.source_attribution === "playwright_webkit_screenshot_helper" &&
      !isApplicationScriptSource(ev.source_file) &&
      failures.every((f) => !f.startsWith("weakened_csp_"));

    if (isToolAttributed) {
      postToolDiagnostics.push({
        classification: "tool_injected_style",
        raw_diagnostic: ev,
      });
    } else {
      postUnattributed.push(ev);
      failures.push(`unattributed_or_app_post_screenshot_event:${ev.event_type || "unknown"}`);
    }
  }

  const applicationVerdict = failures.length === 0 ? "passed" : "failed";

  // 5. Independent image / in-page pixel & animation verification (decoupled from screenshot CSP handling).
  const pixelFailures = [];
  const px = record.pixel_evidence || null;
  if (!px || !px.screenshot_sha256) {
    pixelFailures.push("missing_screenshot_sha256");
  }
  if (!px || !Array.isArray(px.sampled_regions) || px.sampled_regions.length === 0) {
    pixelFailures.push("missing_sampled_pixel_regions");
  }
  if (!px || px.animation_or_skinned_change !== true) {
    pixelFailures.push("static_screenshot_without_animated_pixels");
  }
  const pixelVerdict = pixelFailures.length === 0 ? "passed" : "failed";

  return {
    verdict: applicationVerdict === "passed" && pixelVerdict === "passed" ? "passed" : "failed",
    application_verdict: applicationVerdict,
    pixel_verdict: pixelVerdict,
    post_screenshot_tool_diagnostics: postToolDiagnostics,
    post_screenshot_unattributed_or_app_events: postUnattributed,
    failures: [...failures, ...pixelFailures],
  };
}

/**
 * Child mode (--child-check): emits sanitized start acknowledgement BEFORE
 * inspecting environment variables, rejects forbidden argv flags, validates
 * env-only credentials, and performs zero live provider calls.
 */
function runChildCheck(argv) {
  // 1. Emit sanitized start acknowledgement BEFORE environment check.
  process.stdout.write(
    `${JSON.stringify({
      event: START_ACK_EVENT,
      schema: "jenevelle-v5-browserstack-start-ack/1",
      pid: process.pid,
      host_agnostic: true,
    })}\n`
  );

  // 2. Validate credentials strictly from process.env (refusing argv/file sources).
  const res = readInjectedCredentials(process.env, { argv });
  if (!res.ok) {
    process.stdout.write(
      `${JSON.stringify({
        event: ENV_CHECK_EVENT,
        ok: false,
        reason: res.reason,
        missing_vars: res.missing_vars || [],
        forbidden_flags: res.forbidden_flags || [],
        session_requests: 0,
        retries: 0,
        secret_prompts: 0,
      })}\n`
    );
    process.exit(
      res.reason === "credential_environment_missing"
        ? CHILD_ENV_MISSING_EXIT_CODE
        : CHILD_FORBIDDEN_SOURCE_EXIT_CODE
    );
  }

  // 3. Construct HTTPS auth context in memory and emit ONLY sanitized metadata.
  const hubUrl = "https://hub-cloud.browserstack.com/wd/hub/session";
  const authCtx = buildHttpsAuthContext(res.credentials, hubUrl);
  const redactor = createRedactor(res.credentials);
  const payload = redactor.redactValue({
    event: ENV_CHECK_EVENT,
    ok: authCtx.ok,
    reason: authCtx.ok ? "credentials_present_in_env" : authCtx.reason,
    auth_metadata: authCtx.ok ? authCtx.sanitized_metadata : null,
    session_requests: 0,
    retries: 0,
    secret_prompts: 0,
  });

  const leakCheck = redactor.assertNoSecretLeak(payload);
  if (!leakCheck.ok) {
    process.stdout.write(
      `${JSON.stringify({
        event: ENV_CHECK_EVENT,
        ok: false,
        reason: "redaction_guard_triggered",
        session_requests: 0,
        retries: 0,
        secret_prompts: 0,
      })}\n`
    );
    process.exit(1);
  }

  process.stdout.write(`${JSON.stringify(payload)}\n`);
  process.exit(0);
}

/**
 * Offline self-test suite (--self-test). Makes ZERO live BrowserStack requests.
 */
export async function runSelfTest(options = {}) {
  const plan = loadMatrixPlan();
  const cspContract = loadCspCaptureContract();
  const reqFilter = options.requirement || null;
  const scratchBase =
    options.scratchDir || path.join(os.tmpdir(), `jenevelle-v5-n08-selftest-${process.pid}`);
  const scratchDir = path.join(scratchBase, `run-${crypto.randomBytes(4).toString("hex")}`);
  fs.mkdirSync(scratchDir, { recursive: true });

  const results = [];
  const recordCase = (id, req, kind, passed, detail) => {
    results.push({
      id,
      requirement: req,
      kind,
      verdict: passed ? "passed" : "failed",
      detail,
    });
  };

  const shouldRun = (req) => !reqFilter || reqFilter === req;

  try {
    // Write synthetic launcher helper scripts inside scratchDir only.
    const launcherOkPath = path.join(scratchDir, "launcher-ok.mjs");
    const launcherLockedPath = path.join(scratchDir, "launcher-exit75.mjs");
    const launcherErrPath = path.join(scratchDir, "launcher-exit2.mjs");
    const launcherEmptyEnvPath = path.join(scratchDir, "launcher-passthrough.mjs");

    fs.writeFileSync(
      launcherOkPath,
      `import { spawnSync } from "node:child_process";
const r = spawnSync(process.execPath, process.argv.slice(2), {
  stdio: ["ignore", "inherit", "inherit"],
  env: {
    ...process.env,
    BROWSERSTACK_USERNAME: "SYNTH_USER_N08A_POSITIVE",
    BROWSERSTACK_ACCESS_KEY: "SYNTH_KEY_N08A_POSITIVE_987654"
  }
});
process.exit(r.status === null ? 1 : r.status);
`,
      "utf8"
    );

    fs.writeFileSync(
      launcherLockedPath,
      `import fs from "node:fs";
// Verify stdin is closed (noninteractive): reading fd 0 must immediately return empty EOF.
const stdinBytes = fs.readFileSync(0, "utf8");
if (stdinBytes.length !== 0) {
  process.exit(99);
}
process.stderr.write("DECOY_LAUNCHER_STDERR_LOCKED_MUST_NOT_APPEAR\\n");
process.exit(75);
`,
      "utf8"
    );

    fs.writeFileSync(
      launcherErrPath,
      `process.stderr.write("DECOY_LAUNCHER_STDERR_EXIT2_MUST_NOT_APPEAR\\n");
process.exit(2);
`,
      "utf8"
    );

    fs.writeFileSync(
      launcherEmptyEnvPath,
      `import { spawnSync } from "node:child_process";
const r = spawnSync(process.execPath, process.argv.slice(2), {
  stdio: ["ignore", "inherit", "inherit"],
  env: process.env
});
process.exit(r.status === null ? 1 : r.status);
`,
      "utf8"
    );

    // Poisoned credential files in scratchDir (must never be read!).
    const poisonDir = path.join(scratchDir, "poisoned-cwd");
    fs.mkdirSync(poisonDir, { recursive: true });
    fs.writeFileSync(
      path.join(poisonDir, ".env"),
      "BROWSERSTACK_USERNAME=POISONED_FILE_USER\nBROWSERSTACK_ACCESS_KEY=POISONED_FILE_KEY\n",
      "utf8"
    );
    fs.writeFileSync(
      path.join(poisonDir, "browserstack.json"),
      JSON.stringify({ username: "POISONED_JSON_USER", accessKey: "POISONED_JSON_KEY" }),
      "utf8"
    );
    fs.writeFileSync(
      path.join(poisonDir, "credentials.json"),
      JSON.stringify({
        BROWSERSTACK_USERNAME: "POISONED_CRED_USER",
        BROWSERSTACK_ACCESS_KEY: "POISONED_CRED_KEY",
      }),
      "utf8"
    );

    const cleanEnv = { PATH: process.env.PATH || "/usr/bin:/bin" };

    // --- SWB5-101: Positive env injection, poisoned-source refusal, redaction controls ---
    if (shouldRun("SWB5-101")) {
      const pos = await superviseLauncher({
        launcherCmd: process.execPath,
        launcherArgs: [launcherOkPath, __filename, "--child-check"],
        matrixPlan: plan,
        env: cleanEnv,
        cwd: poisonDir,
      });
      const posRedactor = createRedactor({
        username: "SYNTH_USER_N08A_POSITIVE",
        accessKey: "SYNTH_KEY_N08A_POSITIVE_987654",
        extra: ["POISONED_FILE_USER", "POISONED_JSON_USER", "POISONED_CRED_USER"],
      });
      const posLeak = posRedactor.assertNoSecretLeak(pos);
      recordCase(
        "T01-positive-env-injection",
        "SWB5-101",
        "positive",
        pos.verdict === "passed" &&
          pos.launch_result.start_ack_received === true &&
          pos.runner_result.ok === true &&
          pos.counters.session_requests === 0 &&
          pos.counters.launcher_retries === 0 &&
          pos.counters.secret_prompts === 0 &&
          posLeak.ok === true,
        { verdict: pos.verdict, start_ack: pos.launch_result.start_ack_received, leaks: posLeak.leak_categories }
      );

      // Poisoned argv refusal & poisoned file option refusal & non-HTTPS refusal.
      const argvPoison = readInjectedCredentials(
        { BROWSERSTACK_USERNAME: "SYNTH_U", BROWSERSTACK_ACCESS_KEY: "SYNTH_K" },
        { argv: ["--username=POISONED_ARGV_USER", "--access-key=POISONED_ARGV_KEY"] }
      );
      const fileOptionPoison = readInjectedCredentials(
        { BROWSERSTACK_USERNAME: "SYNTH_U", BROWSERSTACK_ACCESS_KEY: "SYNTH_K" },
        { credentialFile: path.join(poisonDir, "credentials.json") }
      );
      const insecureUrl = buildHttpsAuthContext(
        { username: "SYNTH_U", accessKey: "SYNTH_K" },
        "http://hub-cloud.browserstack.com/wd/hub/session"
      );
      const urlUserInfo = buildHttpsAuthContext(
        { username: "SYNTH_U", accessKey: "SYNTH_K" },
        "https://SYNTH_U:SYNTH_K@hub-cloud.browserstack.com/wd/hub/session"
      );
      const poisonedFileIgnored = await superviseLauncher({
        launcherCmd: process.execPath,
        launcherArgs: [launcherEmptyEnvPath, __filename, "--child-check"],
        matrixPlan: plan,
        env: cleanEnv,
        cwd: poisonDir,
      });
      const childArgvPoison = await superviseLauncher({
        launcherCmd: process.execPath,
        launcherArgs: [
          launcherOkPath,
          __filename,
          "--child-check",
          "--username=POISONED_SUBPROC_USER",
        ],
        matrixPlan: plan,
        env: cleanEnv,
        cwd: poisonDir,
      });
      const childArgvPoisonLeak = !JSON.stringify(childArgvPoison).includes(
        "POISONED_SUBPROC_USER"
      );
      recordCase(
        "T05-poisoned-source-refusal",
        "SWB5-101",
        "negative",
        argvPoison.ok === false &&
          argvPoison.reason === "credential_source_forbidden_argv" &&
          fileOptionPoison.ok === false &&
          fileOptionPoison.reason === "credential_source_forbidden_file" &&
          insecureUrl.ok === false &&
          insecureUrl.reason === "insecure_provider_transport" &&
          urlUserInfo.ok === false &&
          urlUserInfo.reason === "url_embedded_credentials_forbidden" &&
          poisonedFileIgnored.reason === "credential_environment_missing" &&
          poisonedFileIgnored.blocked === true &&
          childArgvPoison.blocked === true &&
          childArgvPoison.reason === "credential_source_forbidden_argv" &&
          childArgvPoisonLeak,
        {
          argv_reason: argvPoison.reason,
          file_reason: fileOptionPoison.reason,
          insecure_reason: insecureUrl.reason,
          userinfo_reason: urlUserInfo.reason,
          poisoned_cwd_reason: poisonedFileIgnored.reason,
          child_subproc_argv_reason: childArgvPoison.reason,
          child_subproc_argv_no_leak: childArgvPoisonLeak,
        }
      );

      // Strict redaction of raw sentinels + derived HTTP Basic auth tokens + leaking mutant catch.
      const sUser = "SENTINEL_USER_42";
      const sKey = "SENTINEL_KEY_99_XYZ";
      const derivedBasic = Buffer.from(`${sUser}:${sKey}`, "utf8").toString("base64");
      const redactor = createRedactor({ username: sUser, accessKey: sKey });
      const dirtyObj = {
        error: `Failed calling https://${sUser}:${sKey}@hub-cloud.browserstack.com with Authorization: Basic ${derivedBasic}`,
        Authorization: `Basic ${derivedBasic}`,
        raw: `${sUser}:${sKey}`,
        encoded: encodeURIComponent(sKey),
      };
      const cleaned = redactor.redactValue(dirtyObj);
      const cleanCheck = redactor.assertNoSecretLeak(cleaned);
      const mutantLeakCatch = redactor.assertNoSecretLeak({
        leaked_basic: `Basic ${derivedBasic}`,
      });
      recordCase(
        "T06-redaction-and-mutant-catch",
        "SWB5-101",
        "negative",
        cleanCheck.ok === true && mutantLeakCatch.ok === false,
        {
          clean_leaks: cleanCheck.leak_categories,
          mutant_caught: !mutantLeakCatch.ok,
          mutant_categories: mutantLeakCatch.leak_categories,
        }
      );
    }

    // --- SWB5-102: Exit 75, ENOENT, Exit 2, and all 4 missing/empty env combinations ---
    if (shouldRun("SWB5-102")) {
      const locked = await superviseLauncher({
        launcherCmd: process.execPath,
        launcherArgs: [launcherLockedPath],
        matrixPlan: plan,
        env: cleanEnv,
        cwd: poisonDir,
      });
      const lockedJson = JSON.stringify(locked);
      const lockedAllRows =
        locked.rows.length === 8 &&
        locked.rows.every(
          (r) =>
            r.verdict === "unknown" &&
            r.blocked === true &&
            r.reason === "credential_launcher_locked" &&
            r.launcher_exit_code === 75 &&
            r.teardown.status === "skipped_unstarted"
        );
      recordCase(
        "T02-launcher-exit-75-locked",
        "SWB5-102",
        "negative",
        locked.verdict === "unknown" &&
          locked.blocked === true &&
          locked.reason === "credential_launcher_locked" &&
          locked.launch_result.start_ack_received === false &&
          locked.launch_result.launcher_exit_code === 75 &&
          locked.counters.session_requests === 0 &&
          locked.counters.launcher_retries === 0 &&
          locked.counters.secret_prompts === 0 &&
          !lockedJson.includes("DECOY_LAUNCHER_STDERR_LOCKED") &&
          lockedAllRows,
        {
          reason: locked.reason,
          rows_settled: locked.rows.length,
          stderr_leaked: lockedJson.includes("DECOY_LAUNCHER_STDERR_LOCKED"),
        }
      );

      const enoent = await superviseLauncher({
        launcherCmd: path.join(scratchDir, "nonexistent-launcher-binary-xyz"),
        launcherArgs: [],
        matrixPlan: plan,
        env: cleanEnv,
        cwd: poisonDir,
      });
      const exit2 = await superviseLauncher({
        launcherCmd: process.execPath,
        launcherArgs: [launcherErrPath],
        matrixPlan: plan,
        env: cleanEnv,
        cwd: poisonDir,
      });
      const exit2Json = JSON.stringify(exit2);
      const enoentOk =
        enoent.verdict === "unknown" &&
        enoent.blocked === true &&
        enoent.reason === "credential_launcher_error" &&
        enoent.launch_result.spawn_error_code === "ENOENT" &&
        enoent.rows.length === 8 &&
        enoent.counters.session_requests === 0 &&
        enoent.counters.launcher_retries === 0 &&
        enoent.counters.secret_prompts === 0;
      const exit2Ok =
        exit2.verdict === "unknown" &&
        exit2.blocked === true &&
        exit2.reason === "credential_launcher_error" &&
        exit2.launch_result.launcher_exit_code === 2 &&
        exit2.rows.length === 8 &&
        exit2.counters.session_requests === 0 &&
        exit2.counters.launcher_retries === 0 &&
        exit2.counters.secret_prompts === 0 &&
        !exit2Json.includes("DECOY_LAUNCHER_STDERR_EXIT2");
      recordCase(
        "T03-launcher-enoent-and-exit2",
        "SWB5-102",
        "negative",
        enoentOk && exit2Ok,
        {
          enoent_code: enoent.launch_result.spawn_error_code,
          exit2_code: exit2.launch_result.launcher_exit_code,
          exit2_stderr_leaked: exit2Json.includes("DECOY_LAUNCHER_STDERR_EXIT2"),
        }
      );

      const envCases = [
        { name: "missing_user", env: { ...cleanEnv, BROWSERSTACK_ACCESS_KEY: "SYNTH_K" } },
        {
          name: "empty_user",
          env: { ...cleanEnv, BROWSERSTACK_USERNAME: "", BROWSERSTACK_ACCESS_KEY: "SYNTH_K" },
        },
        { name: "missing_key", env: { ...cleanEnv, BROWSERSTACK_USERNAME: "SYNTH_U" } },
        {
          name: "empty_key",
          env: { ...cleanEnv, BROWSERSTACK_USERNAME: "SYNTH_U", BROWSERSTACK_ACCESS_KEY: "   " },
        },
      ];
      let allEnvCasesOk = true;
      const envSummary = {};
      for (const tc of envCases) {
        const res = await superviseLauncher({
          launcherCmd: process.execPath,
          launcherArgs: [launcherEmptyEnvPath, __filename, "--child-check"],
          matrixPlan: plan,
          env: tc.env,
          cwd: poisonDir,
        });
        const ok =
          res.verdict === "unknown" &&
          res.blocked === true &&
          res.reason === "credential_environment_missing" &&
          res.launch_result.start_ack_received === true &&
          res.runner_result.ok === false &&
          res.rows.length === 8 &&
          res.rows.every((r) => r.verdict === "unknown" && r.blocked === true && r.reason === "credential_environment_missing") &&
          res.counters.session_requests === 0 &&
          res.counters.launcher_retries === 0 &&
          res.counters.secret_prompts === 0;
        envSummary[tc.name] = ok;
        if (!ok) allEnvCasesOk = false;
      }
      recordCase(
        "T04-missing-and-empty-env-vars",
        "SWB5-102",
        "negative",
        allEnvCasesOk,
        envSummary
      );
    }

    // --- SWB5-103: Matrix plan validation & emulated mobile negative control ---
    if (shouldRun("SWB5-103")) {
      const validPlan = validateMatrixPlan(plan);
      const mutatedPlan = JSON.parse(JSON.stringify(plan));
      const iosIdx = mutatedPlan.rows.findIndex((r) => r.row_id === "ios-safari-real");
      mutatedPlan.rows[iosIdx] = {
        ...mutatedPlan.rows[iosIdx],
        real_device: false,
        emulated_mobile: true,
        browser: "chrome",
        client: "playwright",
        requested_capabilities: {
          browserName: "Chrome",
          "bstack:options": { realMobile: false },
        },
      };
      const rejectedMutant = validateMatrixPlan(mutatedPlan);
      recordCase(
        "T07a-matrix-plan-and-emulated-ios-rejection",
        "SWB5-103",
        "positive_and_negative",
        validPlan.ok === true && rejectedMutant.ok === false && rejectedMutant.errors.length >= 2,
        { valid_ok: validPlan.ok, mutant_rejected: !rejectedMutant.ok, mutant_errors: rejectedMutant.errors }
      );
    }

    // --- SWB5-104: Observed renderer evidence classifier (SWB5-081 / SWB5-104) ---
    if (shouldRun("SWB5-104")) {
      const hwBlankFields = classifyObservedRenderer({
        active_backend: "webgpu",
        adapter_observation: {
          adapter_present: true,
          is_fallback_adapter: false,
          vendor: "apple",
          architecture: "metal-3",
          device: "",
          description: "",
        },
        native_wgsl_execution: {
          real_gpu_device: true,
          wgsl_submissions: 4,
          readbacks_ok: true,
        },
        provider_graphics_corroboration: {
          available: true,
          gpu_model: "Apple M3 Pro",
          driver: "Metal 3.2",
          graphics_backend: "Metal",
        },
      });
      const softwareDisguised = classifyObservedRenderer({
        active_backend: "webgpu",
        adapter_observation: {
          adapter_present: true,
          is_fallback_adapter: false,
          vendor: "google",
          architecture: "swiftshader",
          device: "SwiftShader",
          description: "Google SwiftShader",
        },
        native_wgsl_execution: { real_gpu_device: true, wgsl_submissions: 2, readbacks_ok: true },
        provider_graphics_corroboration: {
          available: true,
          gpu_model: "SwiftShader",
          driver: "vk",
          graphics_backend: "Vulkan",
        },
      });
      const uncorroborated = classifyObservedRenderer({
        active_backend: "webgpu",
        requested_rendering_mode: "hardware_webgpu",
        adapter_observation: {
          adapter_present: true,
          is_fallback_adapter: false,
          vendor: "nvidia",
          architecture: "blackwell",
          device: "",
          description: "",
        },
        native_wgsl_execution: { real_gpu_device: true, wgsl_submissions: 4, readbacks_ok: true },
        provider_graphics_corroboration: {
          available: true,
          gpu_model: "RTX",
          driver: "",
          graphics_backend: "D3D12",
        },
      });
      const forcedGl = classifyObservedRenderer({
        active_backend: "webgl2",
        webgl2_pixels_ok: true,
      });

      recordCase(
        "T09-observed-renderer-classification",
        "SWB5-104",
        "positive_and_negative",
        hwBlankFields.observed_renderer_class === "hardware_webgpu" &&
          hwBlankFields.verbatim_adapter_fields.device === "" &&
          hwBlankFields.verbatim_adapter_fields.description === "" &&
          softwareDisguised.observed_renderer_class === "software_webgpu" &&
          uncorroborated.observed_renderer_class === "unknown" &&
          forcedGl.observed_renderer_class === "webgl2_fallback",
        {
          hw: hwBlankFields.observed_renderer_class,
          software: softwareDisguised.observed_renderer_class,
          uncorroborated: uncorroborated.observed_renderer_class,
          webgl2: forcedGl.observed_renderer_class,
        }
      );
    }

    // --- SWB5-105 & SPEC-R2-L02: Safari WebDriver CSP capture & Playwright WebKit separation ---
    if (shouldRun("SWB5-105")) {
      const strictHeader =
        "default-src 'self'; script-src 'self' 'wasm-unsafe-eval'; style-src 'self'; img-src 'self' data: blob:; connect-src 'self'; object-src 'none'; base-uri 'self'; frame-ancestors 'none'";

      // Positive Safari W3C WebDriver (SPEC-R2-L02): unavailable_webdriver + pre-screenshot drain.
      const safariOk = evaluateCspDiagnostics(cspContract, {
        profile_id: "safari_webdriver_spec_r2_l02",
        client: "webdriver",
        browser_engine: "webkit_safari",
        strict_csp_header: strictHeader,
        console_text: "unavailable_webdriver",
        pre_screenshot_drain_ms: 120,
        screenshot_start_ms: 125,
        screenshot_end_ms: 210,
        pre_screenshot_events: [],
        server_csp_reports_pre_screenshot: [],
        post_screenshot_events: [],
        pixel_evidence: {
          screenshot_sha256: "a".repeat(64),
          sampled_regions: [{ name: "center", non_bg: 1200 }],
          animation_or_skinned_change: true,
        },
      });

      // Negative Safari WebDriver: missing unavailable_webdriver sentinel or late drain.
      const safariBadSentinel = evaluateCspDiagnostics(cspContract, {
        profile_id: "safari_webdriver_spec_r2_l02",
        client: "webdriver",
        browser_engine: "webkit_safari",
        strict_csp_header: strictHeader,
        console_text: "",
        pre_screenshot_drain_ms: 220,
        screenshot_start_ms: 125,
        screenshot_end_ms: 210,
        pre_screenshot_events: [],
        server_csp_reports_pre_screenshot: [],
        post_screenshot_events: [],
        pixel_evidence: {
          screenshot_sha256: "a".repeat(64),
          sampled_regions: [{ name: "center", non_bg: 1200 }],
          animation_or_skinned_change: true,
        },
      });

      // Positive Playwright WebKit comparison row: attributable post-screenshot tool_injected_style.
      const webkitToolStyle = evaluateCspDiagnostics(cspContract, {
        profile_id: "playwright_webkit_csp_comparison",
        client: "playwright",
        browser_engine: "webkit",
        strict_csp_header: strictHeader,
        console_text: "",
        pre_screenshot_drain_ms: 100,
        screenshot_start_ms: 110,
        screenshot_end_ms: 180,
        pre_screenshot_events: [],
        server_csp_reports_pre_screenshot: [],
        post_screenshot_events: [
          {
            event_type: "securitypolicyviolation",
            phase: "post_screenshot",
            perf_now_ms: 145,
            effective_directive: "style-src",
            blocked_uri: "inline",
            source_file: "",
            source_attribution: "playwright_webkit_screenshot_helper",
          },
        ],
        pixel_evidence: {
          screenshot_sha256: "b".repeat(64),
          sampled_regions: [{ name: "center", non_bg: 2400 }],
          animation_or_skinned_change: true,
        },
      });

      // Negative controls: unattributed app violation, weakened unsafe-inline CSP, static frame.
      const webkitAppViolation = evaluateCspDiagnostics(cspContract, {
        profile_id: "playwright_webkit_csp_comparison",
        client: "playwright",
        browser_engine: "webkit",
        strict_csp_header: strictHeader,
        console_text: "",
        pre_screenshot_drain_ms: 100,
        screenshot_start_ms: 110,
        screenshot_end_ms: 180,
        pre_screenshot_events: [],
        server_csp_reports_pre_screenshot: [],
        post_screenshot_events: [
          {
            event_type: "securitypolicyviolation",
            phase: "post_screenshot",
            perf_now_ms: 145,
            effective_directive: "style-src",
            blocked_uri: "inline",
            source_file: "https://127.0.0.1/app/main.js",
            source_attribution: "application_script",
          },
        ],
        pixel_evidence: {
          screenshot_sha256: "b".repeat(64),
          sampled_regions: [{ name: "center", non_bg: 2400 }],
          animation_or_skinned_change: true,
        },
      });

      const weakenedCsp = evaluateCspDiagnostics(cspContract, {
        profile_id: "playwright_webkit_csp_comparison",
        client: "playwright",
        browser_engine: "webkit",
        strict_csp_header: "default-src 'self'; style-src 'self' 'unsafe-inline'",
        console_text: "",
        pre_screenshot_drain_ms: 100,
        screenshot_start_ms: 110,
        screenshot_end_ms: 180,
        pre_screenshot_events: [],
        server_csp_reports_pre_screenshot: [],
        post_screenshot_events: [],
        pixel_evidence: {
          screenshot_sha256: "b".repeat(64),
          sampled_regions: [{ name: "center", non_bg: 2400 }],
          animation_or_skinned_change: true,
        },
      });

      const staticPixels = evaluateCspDiagnostics(cspContract, {
        profile_id: "safari_webdriver_spec_r2_l02",
        client: "webdriver",
        browser_engine: "webkit_safari",
        strict_csp_header: strictHeader,
        console_text: "unavailable_webdriver",
        pre_screenshot_drain_ms: 120,
        screenshot_start_ms: 125,
        screenshot_end_ms: 210,
        pre_screenshot_events: [],
        server_csp_reports_pre_screenshot: [],
        post_screenshot_events: [],
        pixel_evidence: {
          screenshot_sha256: "c".repeat(64),
          sampled_regions: [{ name: "center", non_bg: 1200 }],
          animation_or_skinned_change: false,
        },
      });

      // Executable verification of BOOTSTRAP_LISTENER_SOURCE (SPEC-R2-L02):
      // runs early same-origin bootstrap listener in a sandboxed VM, buffers
      // securitypolicyviolation + error + unhandledrejection, drains pre-screenshot,
      // advances phase to post_screenshot, and separates post-screenshot events.
      const docListeners = new Map();
      const winListeners = new Map();
      let fakeClockMs = 50;
      const sandboxWindow = {
        addEventListener(type, fn) {
          winListeners.set(type, fn);
        },
      };
      const sandbox = {
        window: sandboxWindow,
        document: {
          location: { href: "https://127.0.0.1:8443/fixture" },
          addEventListener(type, fn) {
            docListeners.set(type, fn);
          },
        },
        performance: { now: () => fakeClockMs },
      };
      vm.runInNewContext(BOOTSTRAP_LISTENER_SOURCE, sandbox);
      fakeClockMs = 60;
      docListeners.get("securitypolicyviolation")({
        effectiveDirective: "style-src",
        violatedDirective: "style-src 'self'",
        blockedURI: "inline",
        documentURI: "https://127.0.0.1:8443/fixture",
        sourceFile: "https://127.0.0.1:8443/app/bad.js",
        lineNumber: 12,
        columnNumber: 4,
        sample: "",
        disposition: "enforce",
        statusCode: 200,
      });
      fakeClockMs = 70;
      winListeners.get("error")({
        message: "Synthetic page error",
        filename: "https://127.0.0.1:8443/app/bad.js",
        lineno: 20,
        colno: 1,
        error: { stack: "Error: Synthetic page error" },
      });
      fakeClockMs = 80;
      winListeners.get("unhandledrejection")({
        reason: { message: "Synthetic rejection", stack: "Error: Synthetic rejection" },
      });
      fakeClockMs = 90;
      const preDrain = sandboxWindow.__JENEVELLE_DIAG_BUFFER__.drainPreScreenshot();
      fakeClockMs = 140;
      docListeners.get("securitypolicyviolation")({
        effectiveDirective: "style-src",
        violatedDirective: "style-src 'self'",
        blockedURI: "inline",
        documentURI: "https://127.0.0.1:8443/fixture",
        sourceFile: "",
        lineNumber: 0,
        columnNumber: 0,
        sample: "",
        disposition: "enforce",
        statusCode: 200,
      });
      fakeClockMs = 160;
      const postDrain = sandboxWindow.__JENEVELLE_DIAG_BUFFER__.drainPostScreenshot();
      const bootstrapVmOk =
        preDrain.phase === "pre_screenshot" &&
        preDrain.next_phase === "post_screenshot" &&
        preDrain.events.length === 3 &&
        preDrain.events.map((e) => e.event_type).join(",") ===
          "securitypolicyviolation,error,unhandledrejection" &&
        postDrain.phase === "post_screenshot" &&
        postDrain.events.length === 1 &&
        postDrain.events[0].phase === "post_screenshot";

      recordCase(
        "T08-spec-r2-l02-csp-and-pixel-controls",
        "SWB5-105",
        "positive_and_negative",
        bootstrapVmOk &&
          safariOk.verdict === "passed" &&
          safariBadSentinel.verdict === "failed" &&
          webkitToolStyle.verdict === "passed" &&
          webkitToolStyle.application_verdict === "passed" &&
          webkitToolStyle.post_screenshot_tool_diagnostics.length === 1 &&
          webkitToolStyle.post_screenshot_tool_diagnostics[0].classification === "tool_injected_style" &&
          webkitAppViolation.verdict === "failed" &&
          weakenedCsp.verdict === "failed" &&
          staticPixels.application_verdict === "passed" &&
          staticPixels.pixel_verdict === "failed" &&
          staticPixels.verdict === "failed",
        {
          bootstrap_vm_ok: bootstrapVmOk,
          safari_ok: safariOk.verdict,
          safari_bad_sentinel: safariBadSentinel.verdict,
          webkit_tool_style_verdict: webkitToolStyle.verdict,
          webkit_tool_style_count: webkitToolStyle.post_screenshot_tool_diagnostics.length,
          webkit_app_violation: webkitAppViolation.verdict,
          weakened_csp: weakenedCsp.verdict,
          static_pixels_verdict: staticPixels.verdict,
        }
      );
    }

    // --- SWB5-106: Matrix completeness & teardown enforcement ---
    if (shouldRun("SWB5-106")) {
      const completeRows = plan.rows.map((r, i) => ({
        row_id: r.row_id,
        verdict: i === 0 ? "timeout" : i === 1 ? "unsupported" : "passed",
        evidence_tier: "L0",
        started: i !== 1,
        teardown: {
          status: i === 1 ? "skipped_unstarted" : "closed",
        },
      }));
      const okComplete = validateMatrixCompleteness(plan, completeRows);
      const droppedOne = validateMatrixCompleteness(plan, completeRows.slice(1));
      const missingTeardown = validateMatrixCompleteness(
        plan,
        completeRows.map((r, i) => (i === 0 ? { ...r, teardown: null } : r))
      );

      recordCase(
        "T07b-matrix-completeness-and-teardown",
        "SWB5-106",
        "positive_and_negative",
        okComplete.ok === true && droppedOne.ok === false && missingTeardown.ok === false,
        {
          complete_ok: okComplete.ok,
          dropped_row_rejected: !droppedOne.ok,
          missing_teardown_rejected: !missingTeardown.ok,
        }
      );
    }
  } finally {
    fs.rmSync(scratchDir, { recursive: true, force: true });
  }

  const passedCount = results.filter((r) => r.verdict === "passed").length;
  const failedCount = results.length - passedCount;
  return {
    schema: "jenevelle-v5-browserstack-selftest/1",
    offline_only: true,
    live_browserstack_sessions: 0,
    requirement_filter: reqFilter,
    total_tests: results.length,
    passed_tests: passedCount,
    failed_tests: failedCount,
    verdict: failedCount === 0 && results.length > 0 ? "passed" : "failed",
    evidence_tier: "L0",
    cases: results,
  };
}

// CLI entry point
if (process.argv[1] && path.resolve(process.argv[1]) === path.resolve(__filename)) {
  const args = process.argv.slice(2);
  if (args.includes("--child-check")) {
    runChildCheck(args.filter((a) => a !== "--child-check"));
  } else if (args.includes("--self-test") || args.includes("--check-requirement")) {
    const reqIdx = args.indexOf("--check-requirement");
    const reqId = reqIdx >= 0 ? args[reqIdx + 1] : null;
    const scratchIdx = args.indexOf("--scratch-dir");
    const scratchDir = scratchIdx >= 0 ? args[scratchIdx + 1] : undefined;
    const summary = await runSelfTest({ requirement: reqId, scratchDir });
    process.stdout.write(`${JSON.stringify(summary, null, 2)}\n`);
    process.exit(summary.verdict === "passed" ? 0 : 1);
  } else {
    process.stderr.write(
      "Usage: node tools/jenevelle-v5-browserstack/launcher-seam.mjs [--self-test | --check-requirement SWB5-10N | --child-check] [--scratch-dir DIR]\n"
    );
    process.exit(64);
  }
}
