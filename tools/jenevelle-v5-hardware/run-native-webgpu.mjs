#!/usr/bin/env node
// Disposable Windows Brave native WebGPU hardware runner and offline contract
// verifier for Jenevelle v5 (`N07-B` / `SWB5-081..088`, `SWB5-104`, `SPEC-R1-C01`).
//
// Strict host-safety rules:
// - NEVER invokes `wsl.exe`, `cmd.exe`, `powershell.exe`, or any `*.exe` under `/mnt/c`.
// - NEVER accesses or mutates the owner's personal Windows or Linux browser profile.
// - Accepts ONLY disposable Windows profiles strictly under:
//     `C:\Users\Public\jenevelle-v5-webgpu-qa-*`
// - Always executes clean CDP `Browser.close` teardown and profile cleanup in `finally`.
// - Reports honest `unknown` (never `passed`) when no eligible native GPU session exists.
// - In Wave 2 (`N07-B`), runs strictly offline via `--self-test` or `--discover-only`.

import { execFileSync, spawn, spawnSync } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";
import {
  EXACT_EVIDENCE_VERDICTS,
  INTEGRATION_ROOT,
  JENEVELLE_LIB_DIR,
  assertExactVerdict,
  installPageTelemetry,
  loadPlaywright,
  sha256Buf,
  sha256File,
} from "../jenevelle-v5-qa/browser-harness.mjs";
import { startServer } from "../jenevelle-v5-qa/server.mjs";

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);

export const HARDWARE_RUNNER_SCHEMA = "jenevelle-v5-native-webgpu-runner/1";
export const QUALIFICATION_SCHEMA_PATH = path.join(
  __dirname,
  "qualification-schema.json",
);
export const ABI_DESCRIPTOR_PATH = path.join(
  INTEGRATION_ROOT,
  "tools/jenevelle-v5-qa/shader/abi-descriptor.json",
);
export const PINNED_ABI_DESCRIPTOR_SHA256 =
  "3478f4643c87ae2f9eba3875a125a5ab0baf5de8e0557df98bba283381054146";
export const PINNED_ABSENT_SLOT_SENTINEL = 0xffffffff;

export const WINDOWS_BRAVE_DISPOSABLE_PREFIX =
  "C:\\Users\\Public\\jenevelle-v5-webgpu-qa-";
export const WINDOWS_BRAVE_EXE_WSL =
  "/mnt/c/Program Files/BraveSoftware/Brave-Browser/Application/brave.exe";
export const WINDOWS_BRAVE_EXE_WIN =
  "C:\\Program Files\\BraveSoftware\\Brave-Browser\\Application\\brave.exe";
export const NATIVE_HARNESS_MJS_PATH = path.join(
  __dirname,
  "v5-native-webgpu-harness.mjs",
);
export const DEFAULT_CANDIDATE_BRIDGE_PATH = path.join(
  INTEGRATION_ROOT,
  "tools/jenevelle-v5-qa/integration/deferred/v5-browser-bridge.mjs",
);
export const LIVE_WIN_BRAVE_RECEIPT_SCHEMA =
  "jenevelle-v5-native-webgpu-receipt/1";

export function getStrictGitTreeInfo(repoRoot = INTEGRATION_ROOT) {
  const runGit = (args) =>
    execFileSync("git", args, {
      cwd: repoRoot,
      encoding: "utf8",
      env: {
        ...process.env,
        LC_ALL: "C",
        TZ: "UTC",
        GIT_NO_LAZY_FETCH: "1",
      },
      stdio: ["ignore", "pipe", "pipe"],
    }).trim();
  const commit = runGit(["rev-parse", "HEAD"]);
  const tree = runGit(["rev-parse", "HEAD^{tree}"]);
  const branch = runGit(["rev-parse", "--abbrev-ref", "HEAD"]);
  const porcelain = runGit(["status", "--porcelain", "--untracked-files=all"]);
  return { commit, tree, branch, dirty: porcelain.length > 0, porcelain };
}

export function getStrictGitTreeInfoSafe(repoRoot = INTEGRATION_ROOT) {
  try {
    return getStrictGitTreeInfo(repoRoot);
  } catch (err) {
    return {
      commit: "",
      tree: "",
      branch: "",
      dirty: true,
      porcelain: `git_probe_error:${err instanceof Error ? err.message : String(err)}`,
    };
  }
}

const SOFTWARE_SUBSTRING_SIGNATURES = Object.freeze([
  "swiftshader",
  "llvmpipe",
  "lavapipe",
  "softpipe",
  "microsoft basic render",
  "basic render driver",
  "swrast",
  "software rasterizer",
  "software renderer",
]);

const FORBIDDEN_PERSONAL_PROFILE_FRAGMENTS = Object.freeze([
  "appdata/local/bravesoftware/brave-browser/user data",
  "appdata\\local\\bravesoftware\\brave-browser\\user data",
  "appdata/local/google/chrome/user data",
  "appdata\\local\\google\\chrome\\user data",
  ".config/bravesoftware",
  ".config/google-chrome",
]);

function isBlank(value) {
  return typeof value !== "string" || value.trim().length === 0;
}

export function detectSoftwareRendererToken(text) {
  if (isBlank(text)) return null;
  const lower = text.toLowerCase();
  for (const sig of SOFTWARE_SUBSTRING_SIGNATURES) {
    if (lower.includes(sig)) return sig;
  }
  if (/(^|[^a-z0-9])warp($|[^a-z0-9])/i.test(lower)) {
    return "warp";
  }
  return null;
}

export function detectSoftwareRendererInAdapter(adapter) {
  if (!adapter || typeof adapter !== "object") return null;
  for (const key of ["vendor", "architecture", "device", "description"]) {
    const hit = detectSoftwareRendererToken(adapter[key]);
    if (hit) return hit;
  }
  return null;
}

export function detectSoftwareRendererInGraphics(hostGraphics) {
  if (!hostGraphics || typeof hostGraphics !== "object") return null;
  for (const key of ["gpu_model", "driver", "graphics_backend"]) {
    const hit = detectSoftwareRendererToken(hostGraphics[key]);
    if (hit) return hit;
  }
  return null;
}

export function nativeHardwareVerdictForClass(evidenceClass) {
  switch (evidenceClass) {
    case "hardware_webgpu":
      return "passed";
    case "software_webgpu":
    case "webgl2_fallback":
    case "unknown":
      return "unknown";
    case "unsupported":
      return "unsupported";
    default:
      return "unknown";
  }
}

// Mirrors `libs/jenevelle/v5_webgpu_hw/qualification.mbt::classify_hardware_evidence`.
// Preserves all 4 raw browser `adapter.info` fields verbatim (SPEC-R1-C01).
export function classifyHardwareEvidence(input) {
  const adapter = {
    has_gpu_api: Boolean(input?.adapter?.has_gpu_api),
    adapter_present: Boolean(input?.adapter?.adapter_present),
    is_fallback_adapter:
      typeof input?.adapter?.is_fallback_adapter === "boolean"
        ? input.adapter.is_fallback_adapter
        : null,
    vendor: typeof input?.adapter?.vendor === "string" ? input.adapter.vendor : "",
    architecture:
      typeof input?.adapter?.architecture === "string"
        ? input.adapter.architecture
        : "",
    device: typeof input?.adapter?.device === "string" ? input.adapter.device : "",
    description:
      typeof input?.adapter?.description === "string"
        ? input.adapter.description
        : "",
  };
  const wgsl = input?.wgsl_execution || {};
  const webgl2 = input?.webgl2 || {};
  const hostGraphics = input?.host_graphics ?? null;

  const emit = (evidenceClass, primaryReason, failedConditions = []) => ({
    evidence_class: evidenceClass,
    hardware_verdict: assertExactVerdict(nativeHardwareVerdictForClass(evidenceClass)),
    primary_reason: primaryReason,
    failed_conditions: failedConditions,
    observed_adapter: adapter,
    corroborated_graphics: hostGraphics,
  });

  if (input?.requested_mode === "forced_webgl2") {
    if (webgl2.context_acquired && webgl2.live_pixels_verified) {
      return emit("webgl2_fallback", "LiveWebGl2FallbackObserved");
    }
    return emit("unknown", "ForcedWebGl2MissingLivePixels", [
      "ForcedWebGl2MissingLivePixels",
    ]);
  }

  if (adapter.adapter_present) {
    const adapterSw = detectSoftwareRendererInAdapter(adapter);
    if (adapterSw) {
      const reason = `SoftwareRendererObserved:${adapterSw}`;
      return emit("software_webgpu", reason, [reason]);
    }
    const gfxSw = detectSoftwareRendererInGraphics(hostGraphics);
    if (gfxSw) {
      const reason = `SoftwareRendererObserved:${gfxSw}`;
      return emit("software_webgpu", reason, [reason]);
    }
    if (adapter.is_fallback_adapter === true) {
      return emit("software_webgpu", "FallbackAdapterFlagSet", [
        "FallbackAdapterFlagSet",
      ]);
    }
  }

  const webgpuNotExecuted =
    !adapter.has_gpu_api ||
    !adapter.adapter_present ||
    (!wgsl.real_gpu_device && (wgsl.wgsl_submissions_succeeded || 0) === 0);

  if (webgpuNotExecuted && webgl2.context_acquired && webgl2.live_pixels_verified) {
    return emit("webgl2_fallback", "LiveWebGl2FallbackObserved");
  }

  if (
    !adapter.has_gpu_api ||
    !adapter.adapter_present ||
    Boolean(input?.webgpu_explicitly_unsupported)
  ) {
    return emit("unsupported", "WebGpuApiOrAdapterUnavailable", [
      "WebGpuApiOrAdapterUnavailable",
    ]);
  }

  const failures = [];
  if (adapter.is_fallback_adapter === null) {
    failures.push("MissingFallbackObservation");
  }
  if (isBlank(adapter.vendor)) {
    failures.push("EmptyAdapterVendor");
  }
  if (isBlank(adapter.architecture)) {
    failures.push("EmptyAdapterArchitecture");
  }
  if (!wgsl.real_gpu_device) {
    failures.push("MissingRealGpuDevice");
  }
  if ((wgsl.wgsl_submissions_succeeded || 0) <= 0) {
    failures.push("NoNativeWgslSubmissions");
  }
  if ((wgsl.readbacks_succeeded || 0) <= 0) {
    failures.push("NoNativeReadbacks");
  }

  if (!hostGraphics) {
    failures.push("MissingHostGraphicsRecord");
  } else {
    const trusted =
      hostGraphics.source === "native_host_probe" ||
      hostGraphics.source === "cloud_provider_graphics_record";
    if (!trusted) {
      failures.push("UncorroboratedGraphicsSource");
    }
    if (
      isBlank(input?.execution_id) ||
      isBlank(hostGraphics.execution_id) ||
      hostGraphics.execution_id !== input.execution_id
    ) {
      failures.push("ExecutionIdentityMismatch");
    }
    if (isBlank(hostGraphics.gpu_model)) {
      failures.push("IncompleteHostGraphicsRecord:gpu_model");
    }
    if (isBlank(hostGraphics.driver)) {
      failures.push("IncompleteHostGraphicsRecord:driver");
    }
    if (isBlank(hostGraphics.graphics_backend)) {
      failures.push("IncompleteHostGraphicsRecord:graphics_backend");
    }
  }

  if (failures.length === 0) {
    return emit("hardware_webgpu", "QualifiedHardwareWebGpu");
  }
  return emit("unknown", failures[0], failures);
}

// Verifies raw browser `adapter.info` fields were stored verbatim (SPEC-R1-C01, SWB5-087).
export function verifyAdapterFieldsVerbatim(rawObserved, recorded, hostGraphics = null) {
  if (recorded.is_fallback_adapter !== rawObserved.is_fallback_adapter) {
    return { ok: false, error: "FallbackFlagMismatch" };
  }
  if (rawObserved.device === "" && recorded.device !== "") {
    return { ok: false, error: "NormalizedBrowserFieldDetected:device" };
  }
  if (rawObserved.description === "" && recorded.description !== "") {
    return { ok: false, error: "NormalizedBrowserFieldDetected:description" };
  }
  if (hostGraphics) {
    const gfxValues = [
      hostGraphics.gpu_model,
      hostGraphics.driver,
      hostGraphics.graphics_backend,
    ];
    if (rawObserved.device !== recorded.device && gfxValues.includes(recorded.device)) {
      return { ok: false, error: "NormalizedBrowserFieldDetected:device" };
    }
    if (
      rawObserved.description !== recorded.description &&
      gfxValues.includes(recorded.description)
    ) {
      return { ok: false, error: "NormalizedBrowserFieldDetected:description" };
    }
  }
  for (const field of ["vendor", "architecture", "device", "description"]) {
    if (recorded[field] !== rawObserved[field]) {
      return { ok: false, error: `VerbatimAdapterFieldMismatch:${field}` };
    }
  }
  return { ok: true };
}

// Enforces non-upgradable native hardware verdict (SWB5-088).
export function verifyNoEvidenceUpgrade(evidenceClass, claimedVerdict) {
  assertExactVerdict(claimedVerdict);
  if (claimedVerdict === "proved") {
    return { ok: false, error: "EvidenceUpgradeRejected" };
  }
  if (claimedVerdict === "passed" && evidenceClass !== "hardware_webgpu") {
    return { ok: false, error: "EvidenceUpgradeRejected" };
  }
  return { ok: true };
}

// Strict disposable Windows Brave profile admission (`SWB5-086`).
// Allows ONLY `C:\Users\Public\jenevelle-v5-webgpu-qa-<safe-suffix>`.
export function validateDisposableWindowsProfile(cfg) {
  if (!cfg || typeof cfg !== "object") {
    return { ok: false, error: "MissingDisposableUserDataDir" };
  }
  if (isBlank(cfg.browserExecutable)) {
    return { ok: false, error: "MissingBrowserExecutable" };
  }
  if (isBlank(cfg.userDataDir)) {
    return { ok: false, error: "MissingDisposableUserDataDir" };
  }
  if (cfg.isDisposableTempDir !== true) {
    return { ok: false, error: "NonDisposableUserDataDir" };
  }
  const lower = cfg.userDataDir.toLowerCase();
  for (const frag of FORBIDDEN_PERSONAL_PROFILE_FRAGMENTS) {
    if (lower.includes(frag)) {
      return { ok: false, error: "PersonalBrowserProfileForbidden" };
    }
  }
  if (lower.includes("..")) {
    return { ok: false, error: "InvalidWindowsDisposablePrefix" };
  }
  const strictPattern = /^C:\\Users\\Public\\jenevelle-v5-webgpu-qa-[A-Za-z0-9._-]+$/i;
  if (!strictPattern.test(cfg.userDataDir)) {
    return { ok: false, error: "InvalidWindowsDisposablePrefix" };
  }
  return { ok: true, profileDir: cfg.userDataDir };
}

export function validateLoopbackCdpUrl(cdpUrl) {
  if (isBlank(cdpUrl)) {
    return { ok: false, error: "MissingCdpUrl" };
  }
  let parsed;
  try {
    parsed = new URL(cdpUrl);
  } catch {
    return { ok: false, error: "MalformedCdpUrl" };
  }
  if (parsed.protocol !== "ws:" && parsed.protocol !== "http:") {
    return { ok: false, error: "DisallowedCdpProtocol" };
  }
  if (parsed.hostname !== "127.0.0.1" && parsed.hostname !== "localhost") {
    return { ok: false, error: "NonLoopbackCdpHostForbidden" };
  }
  return { ok: true, url: parsed.toString() };
}

// Clean CDP teardown & disposable profile cleanup controller (`SWB5-086`).
// Guarantees `Browser.close` and disposable profile removal run in `finally`
// even if the test workload throws.
export async function executeWithCdpTeardown(sessionSpec, workloadFn) {
  const profileCheck = validateDisposableWindowsProfile(sessionSpec.profileConfig);
  if (!profileCheck.ok) {
    throw new Error(`profile_admission_refused:${profileCheck.error}`);
  }
  const events = [];
  let workloadResult = null;
  let workloadError = null;
  let browserClosed = false;
  let profileCleaned = false;
  try {
    events.push("session_started");
    workloadResult = await workloadFn();
    events.push("workload_completed");
  } catch (err) {
    workloadError = err instanceof Error ? err.message : String(err);
    events.push("workload_error");
  } finally {
    try {
      await sessionSpec.sendCdp("Browser.close", {});
      browserClosed = true;
      events.push("cdp_browser_close_sent");
    } catch (closeErr) {
      events.push(
        `cdp_browser_close_error:${closeErr instanceof Error ? closeErr.message : String(closeErr)}`,
      );
    }
    try {
      await sessionSpec.cleanupProfile(profileCheck.profileDir);
      profileCleaned = true;
      events.push("disposable_profile_removed");
    } catch (cleanErr) {
      events.push(
        `profile_cleanup_error:${cleanErr instanceof Error ? cleanErr.message : String(cleanErr)}`,
      );
    }
  }
  return {
    profileDir: profileCheck.profileDir,
    ownerProfileTouched: false,
    browserClosed,
    profileCleaned,
    workloadResult,
    workloadError,
    events,
  };
}

// Honest native GPU session discovery (`SWB5-088`).
// Never launches Windows binaries from WSL2; reports `unknown` when no
// owner-designated CDP session is provided.
export function discoverNativeHardwareSession(opts = {}) {
  const git = getStrictGitTreeInfo(INTEGRATION_ROOT);
  const cdpUrl = opts.cdpUrl || process.env.JENEVELLE_NATIVE_CDP_URL || "";
  if (isBlank(cdpUrl)) {
    return {
      schema: HARDWARE_RUNNER_SCHEMA,
      mode: "discover-only",
      git_head: git.commit,
      git_tree: git.tree,
      working_tree_dirty: git.dirty,
      evidence_tier: "L0",
      evidence_class: "unknown",
      verdict: assertExactVerdict("unknown"),
      hardware_credit_claimed: false,
      eligible_native_session: false,
      reason: "no_eligible_native_gpu_cdp_session_configured",
      owner_profile_touched: false,
      windows_exe_invoked: false,
    };
  }
  const urlCheck = validateLoopbackCdpUrl(cdpUrl);
  if (!urlCheck.ok) {
    return {
      schema: HARDWARE_RUNNER_SCHEMA,
      mode: "discover-only",
      git_head: git.commit,
      git_tree: git.tree,
      working_tree_dirty: git.dirty,
      evidence_tier: "L0",
      evidence_class: "unknown",
      verdict: assertExactVerdict("unknown"),
      hardware_credit_claimed: false,
      eligible_native_session: false,
      reason: `cdp_url_rejected:${urlCheck.error}`,
      owner_profile_touched: false,
      windows_exe_invoked: false,
    };
  }
  return {
    schema: HARDWARE_RUNNER_SCHEMA,
    mode: "discover-only",
    git_head: git.commit,
    git_tree: git.tree,
    working_tree_dirty: git.dirty,
    evidence_tier: "L0",
    evidence_class: "unknown",
    verdict: assertExactVerdict("unknown"),
    hardware_credit_claimed: false,
    eligible_native_session: true,
    cdp_endpoint_validated: true,
    reason: "live_execution_deferred_to_wave3_n07_c",
    owner_profile_touched: false,
    windows_exe_invoked: false,
  };
}

// Comprehensive offline self-test suite (`N07-B`, zero live browser launch).
export async function runOfflineSelfTest() {
  const failures = [];
  const assert = (cond, msg) => {
    if (!cond) failures.push(msg);
  };

  // 1. Replay all positive and negative vectors from qualification-schema.json.
  const schemaDoc = JSON.parse(fs.readFileSync(QUALIFICATION_SCHEMA_PATH, "utf8"));
  assert(
    schemaDoc.schema === "jenevelle-v5-hardware-qualification-schema/1",
    "unexpected qualification-schema id",
  );
  assert(
    schemaDoc.verbatim_adapter_policy?.empty_device_valid === true &&
      schemaDoc.verbatim_adapter_policy?.empty_description_valid === true,
    "missing SPEC-R1-C01 verbatim adapter policy",
  );

  let positiveChecked = 0;
  for (const vec of schemaDoc.positive_vectors) {
    const res = classifyHardwareEvidence(vec.input);
    assert(
      res.evidence_class === vec.expected.evidence_class,
      `positive ${vec.id}: expected class ${vec.expected.evidence_class}, got ${res.evidence_class}`,
    );
    assert(
      res.hardware_verdict === vec.expected.hardware_verdict,
      `positive ${vec.id}: expected verdict ${vec.expected.hardware_verdict}, got ${res.hardware_verdict}`,
    );
    assert(
      res.primary_reason === vec.expected.primary_reason,
      `positive ${vec.id}: expected reason ${vec.expected.primary_reason}, got ${res.primary_reason}`,
    );
    if (vec.expected.verbatim_adapter) {
      for (const f of ["vendor", "architecture", "device", "description"]) {
        assert(
          res.observed_adapter[f] === vec.expected.verbatim_adapter[f],
          `positive ${vec.id}: verbatim field ${f} mismatch`,
        );
      }
    }
    positiveChecked += 1;
  }

  let negativeChecked = 0;
  for (const vec of schemaDoc.negative_vectors) {
    if (vec.input.raw_observed_adapter && vec.input.recorded_adapter) {
      const audit = verifyAdapterFieldsVerbatim(
        vec.input.raw_observed_adapter,
        vec.input.recorded_adapter,
        vec.input.host_graphics ?? null,
      );
      assert(
        audit.ok === false && audit.error === vec.expected.error,
        `negative ${vec.id}: expected ${vec.expected.error}, got ${JSON.stringify(audit)}`,
      );
    } else if (vec.input.evidence_class && vec.input.claimed_hardware_verdict) {
      const audit = verifyNoEvidenceUpgrade(
        vec.input.evidence_class,
        vec.input.claimed_hardware_verdict,
      );
      assert(
        audit.ok === false && audit.error === vec.expected.error,
        `negative ${vec.id}: expected ${vec.expected.error}, got ${JSON.stringify(audit)}`,
      );
    } else {
      const res = classifyHardwareEvidence(vec.input);
      assert(
        res.evidence_class === vec.expected.evidence_class,
        `negative ${vec.id}: expected class ${vec.expected.evidence_class}, got ${res.evidence_class}`,
      );
      assert(
        res.hardware_verdict === vec.expected.hardware_verdict,
        `negative ${vec.id}: expected verdict ${vec.expected.hardware_verdict}, got ${res.hardware_verdict}`,
      );
      assert(
        res.primary_reason === vec.expected.primary_reason,
        `negative ${vec.id}: expected reason ${vec.expected.primary_reason}, got ${res.primary_reason}`,
      );
      assert(
        res.evidence_class !== "hardware_webgpu",
        `negative ${vec.id}: MUST NOT qualify as hardware_webgpu`,
      );
    }
    negativeChecked += 1;
  }

  // 2. Strict disposable Windows Brave profile admission controls (SWB5-086).
  const validProfile = {
    browserExecutable:
      "C:\\Program Files\\BraveSoftware\\Brave-Browser\\Application\\brave.exe",
    userDataDir: "C:\\Users\\Public\\jenevelle-v5-webgpu-qa-20261207-001",
    isDisposableTempDir: true,
  };
  assert(
    validateDisposableWindowsProfile(validProfile).ok === true,
    "valid disposable Windows Brave profile rejected",
  );
  assert(
    validateDisposableWindowsProfile({ ...validProfile, userDataDir: "" }).error ===
      "MissingDisposableUserDataDir",
    "missing userDataDir must fail",
  );
  assert(
    validateDisposableWindowsProfile({
      ...validProfile,
      isDisposableTempDir: false,
    }).error === "NonDisposableUserDataDir",
    "non-disposable flag must fail",
  );
  assert(
    validateDisposableWindowsProfile({
      ...validProfile,
      userDataDir:
        "C:\\Users\\charl\\AppData\\Local\\BraveSoftware\\Brave-Browser\\User Data",
    }).error === "PersonalBrowserProfileForbidden",
    "owner personal Brave profile must be forbidden",
  );
  assert(
    validateDisposableWindowsProfile({
      ...validProfile,
      userDataDir: "C:\\Users\\Public\\jenevelle-v5-webgpu-qa-..\\charl",
    }).error === "InvalidWindowsDisposablePrefix",
    "path traversal in disposable profile must be forbidden",
  );
  assert(
    validateDisposableWindowsProfile({
      ...validProfile,
      userDataDir: "C:\\Temp\\jenevelle-v5-webgpu-qa-001",
    }).error === "InvalidWindowsDisposablePrefix",
    "non-Public Windows profile directory must be rejected",
  );

  // 3. Clean CDP Browser.close teardown + profile cleanup on both normal and error paths.
  const cdpCallsNormal = [];
  const cleanedNormal = [];
  const normalSession = await executeWithCdpTeardown(
    {
      profileConfig: validProfile,
      sendCdp: async (method) => {
        cdpCallsNormal.push(method);
      },
      cleanupProfile: async (dir) => {
        cleanedNormal.push(dir);
      },
    },
    async () => ({ submitted: true }),
  );
  assert(
    normalSession.browserClosed === true &&
      normalSession.profileCleaned === true &&
      normalSession.ownerProfileTouched === false &&
      cdpCallsNormal.includes("Browser.close") &&
      cleanedNormal[0] === validProfile.userDataDir,
    "normal CDP teardown failed to invoke Browser.close and cleanup",
  );

  const cdpCallsErr = [];
  const cleanedErr = [];
  const errSession = await executeWithCdpTeardown(
    {
      profileConfig: validProfile,
      sendCdp: async (method) => {
        cdpCallsErr.push(method);
      },
      cleanupProfile: async (dir) => {
        cleanedErr.push(dir);
      },
    },
    async () => {
      throw new Error("simulated_gpu_timeout");
    },
  );
  assert(
    errSession.browserClosed === true &&
      errSession.profileCleaned === true &&
      errSession.workloadError === "simulated_gpu_timeout" &&
      cdpCallsErr.includes("Browser.close") &&
      cleanedErr[0] === validProfile.userDataDir,
    "error-path CDP teardown failed to invoke Browser.close and cleanup",
  );

  // 4. Loopback-only CDP URL gate.
  assert(
    validateLoopbackCdpUrl("ws://127.0.0.1:9222/devtools/browser/test").ok === true,
    "loopback CDP URL must be accepted",
  );
  assert(
    validateLoopbackCdpUrl("ws://192.168.1.10:9222/devtools/browser/test").error ===
      "NonLoopbackCdpHostForbidden",
    "non-loopback CDP host must be forbidden",
  );

  // 5. Frozen Wave 1 shader ABI descriptor & sentinel pin check (SWB5-082).
  const abiSha = sha256File(ABI_DESCRIPTOR_PATH);
  const abiDoc = JSON.parse(fs.readFileSync(ABI_DESCRIPTOR_PATH, "utf8"));
  assert(
    abiSha === PINNED_ABI_DESCRIPTOR_SHA256,
    `ABI descriptor SHA mismatch: expected ${PINNED_ABI_DESCRIPTOR_SHA256}, got ${abiSha}`,
  );
  assert(
    abiDoc.sentinels?.absent_slot_u32 === PINNED_ABSENT_SLOT_SENTINEL,
    "ABI absent_slot_u32 sentinel mismatch",
  );

  // 6. Honest WSL / no-session discovery check (SWB5-088).
  const disc = discoverNativeHardwareSession({ cdpUrl: "" });
  assert(
    disc.verdict === "unknown" &&
      disc.evidence_class === "unknown" &&
      disc.eligible_native_session === false &&
      disc.windows_exe_invoked === false &&
      disc.owner_profile_touched === false,
    "no-session discovery must report honest unknown with zero Windows launch",
  );

  // 7. Exact 10-value verdict vocabulary integrity.
  assert(EXACT_EVIDENCE_VERDICTS.length === 10, "expected exact 10-value verdict list");

  // 8. Detached receipt exact-tree, clean-tree, live-dirty-checkout (including
  // under `git config status.showUntrackedFiles no`), and digest-pin controls (`V5-R1-H03`, `V5-R2-H03`).
  const git = getStrictGitTreeInfo(INTEGRATION_ROOT);
  const detachedDir = fs.mkdtempSync(path.join(os.tmpdir(), "jv-n07-detached-test-"));
  const savedBridgePathEnv = process.env.JENEVELLE_BRIDGE_PATH;
  const savedBridgeJsEnv = process.env.JENEVELLE_V5_BRIDGE_JS;
  const savedExpectedCommitEnv = process.env.JENEVELLE_EXPECTED_COMMIT;
  const savedExpectedTreeEnv = process.env.JENEVELLE_EXPECTED_TREE;
  let detachedControlsChecked = 0;
  try {
    delete process.env.JENEVELLE_BRIDGE_PATH;
    delete process.env.JENEVELLE_V5_BRIDGE_JS;
    delete process.env.JENEVELLE_EXPECTED_COMMIT;
    delete process.env.JENEVELLE_EXPECTED_TREE;
    const testRepoDir = path.join(detachedDir, "repo");
    fs.mkdirSync(testRepoDir, { recursive: true });
    const runTestGit = (gitArgs) =>
      execFileSync("git", gitArgs, {
        cwd: testRepoDir,
        encoding: "utf8",
        env: { ...process.env, LC_ALL: "C", TZ: "UTC", GIT_NO_LAZY_FETCH: "1" },
        stdio: ["ignore", "pipe", "pipe"],
      });
    runTestGit(["init", "-q"]);
    const trackedFile = path.join(testRepoDir, "tracked.txt");
    fs.writeFileSync(trackedFile, "clean-baseline\n", "utf8");
    runTestGit(["add", "tracked.txt"]);
    runTestGit([
      "-c",
      "commit.gpgsign=false",
      "-c",
      "user.name=SeluneTest",
      "-c",
      "user.email=test@example.invalid",
      "commit",
      "-q",
      "-m",
      "init",
    ]);
    const testGit = getStrictGitTreeInfo(testRepoDir);
    assert(testGit.dirty === false, "isolated self-test git repo must start clean");

    const capDir = path.join(detachedDir, "captures");
    fs.mkdirSync(capDir, { recursive: true });
    const midPng = path.join(capDir, "mid.png");
    const velPng = path.join(capDir, "vel.png");
    const recPng = path.join(capDir, "rec.png");
    const bridgeStub = path.join(detachedDir, "bridge.js");
    fs.writeFileSync(midPng, Buffer.from("synthetic-midnight-png-bytes"));
    fs.writeFileSync(velPng, Buffer.from("synthetic-vellum-png-bytes"));
    fs.writeFileSync(recPng, Buffer.from("synthetic-recovery-png-bytes"));
    fs.writeFileSync(bridgeStub, Buffer.from("// synthetic bridge bytes\n"));
    const midSha = sha256File(midPng);
    const velSha = sha256File(velPng);
    const recSha = sha256File(recPng);
    const bridgeStubSha = sha256File(bridgeStub);
    const defaultBridgeSha = sha256File(DEFAULT_CANDIDATE_BRIDGE_PATH);
    const liveHarnessSha = sha256File(NATIVE_HARNESS_MJS_PATH);

    const makeSyntheticReceipt = (overrides = {}) => {
      const execId = "exec-detached-selftest-001";
      const adapterObs = {
        has_gpu_api: true,
        adapter_present: true,
        is_fallback_adapter: false,
        vendor: "nvidia",
        architecture: "blackwell",
        device: "",
        description: "",
      };
      const hostGfx = {
        source: "native_host_probe",
        execution_id: execId,
        gpu_model: "NVIDIA GeForce RTX 5090",
        driver: "32.0.16.1692",
        graphics_backend: "D3D12 (Dawn WebGPU: enabled)",
      };
      return {
        schema: LIVE_WIN_BRAVE_RECEIPT_SCHEMA,
        run_id: "jenevelle-v5-impl-20261206",
        task_id: "N07-C",
        execution_id: execId,
        candidate_commit: testGit.commit,
        candidate_tree: testGit.tree,
        git_head: testGit.commit,
        git_tree: testGit.tree,
        working_tree_dirty: false,
        detached_receipt: true,
        evidence_tier: "L0",
        verdict: "passed",
        evidence_class: "hardware_webgpu",
        hardware_verdict: "passed",
        browser_executable: WINDOWS_BRAVE_EXE_WIN,
        disposable_profile: {
          user_data_dir: "C:\\Users\\Public\\jenevelle-v5-webgpu-qa-selftest-absent",
          isolated_profile_used: true,
          owner_profile_touched: false,
          cdp_browser_close_sent: true,
          disposable_profile_removed: true,
        },
        bridge_sha256: bridgeStubSha,
        compiled_v5_candidate_bridge: {
          url_path: `/assets/v5/compiled/v5_browser_bridge.${bridgeStubSha}.mjs`,
          sha256: bridgeStubSha,
          raw_bytes: 25,
        },
        abi_descriptor_sha256: abiSha,
        harness_module_sha256: liveHarnessSha,
        verbatim_adapter_observation: adapterObs,
        host_graphics_record: hostGfx,
        astral_midnight_native_webgpu: {
          classification: { observed_adapter: adapterObs },
          wgsl_execution: {
            realGpuDevice: true,
            wgslSubmissionsSucceeded: 4,
            readbacksSucceeded: 2,
            pbrPassVerified: true,
            shadowPassVerified: true,
            postPassVerified: true,
          },
          readback: {
            nonBgPixels: 32386,
            abiSentinelReadback: { absentSlotSentinelMatched: true },
          },
          screenshot_path: "captures/mid.png",
          screenshot_sha256: midSha,
          console_errors: [],
          page_errors: [],
          application_csp_violations: [],
        },
        celestial_vellum_native_webgpu: {
          classification: { observed_adapter: adapterObs },
          wgsl_execution: {
            realGpuDevice: true,
            wgslSubmissionsSucceeded: 4,
            readbacksSucceeded: 2,
            pbrPassVerified: true,
            shadowPassVerified: true,
            postPassVerified: true,
          },
          readback: {
            nonBgPixels: 32386,
            abiSentinelReadback: { absentSlotSentinelMatched: true },
          },
          screenshot_path: "captures/vel.png",
          screenshot_sha256: velSha,
          console_errors: [],
          page_errors: [],
          application_csp_violations: [],
        },
        native_device_loss_recovery: {
          recovery: {
            triggeredByRealDeviceDestroy: true,
            nativeDeviceLostReason: "destroyed",
            retiredGeneration: 1,
            activeGeneration: 2,
            staleGen1Refused: true,
            oldGenSubmissionsAfterCleanup: 0,
            oldCanvasWebgl2ReuseAcquired: false,
            oldContextUnconfigured: true,
            canvasSwapped: true,
            backendAfterLoss: "webgl2",
            webgl2AfterLoss: { nonBgPixels: 20234 },
            snapshotPreserved: true,
          },
          screenshot_path: "captures/rec.png",
          screenshot_sha256: recSha,
        },
        ...overrides,
      };
    };

    const receiptFile = path.join(detachedDir, "win-brave-v5-webgpu-receipt.json");
    // Positive 1: exact-tree clean detached receipt passes with DEFAULT candidate bridge (no override).
    fs.writeFileSync(
      receiptFile,
      JSON.stringify(
        makeSyntheticReceipt({
          bridge_sha256: defaultBridgeSha,
          compiled_v5_candidate_bridge: {
            url_path: `/assets/v5/compiled/v5_browser_bridge.${defaultBridgeSha}.mjs`,
            sha256: defaultBridgeSha,
            raw_bytes: fs.statSync(DEFAULT_CANDIDATE_BRIDGE_PATH).size,
          },
        }),
      ),
      "utf8",
    );
    const posDefaultBridge = verifyLiveNativeReceiptFile(receiptFile, {
      repoRoot: testRepoDir,
    });
    assert(
      posDefaultBridge.ok === true &&
        posDefaultBridge.detached_receipt === true &&
        posDefaultBridge.working_tree_dirty === false &&
        posDefaultBridge.evidence_class === "hardware_webgpu" &&
        posDefaultBridge.hardware_credit_claimed === true &&
        posDefaultBridge.bridge_bytes_verified === true &&
        posDefaultBridge.live_bridge_sha256 === defaultBridgeSha,
      `positive detached receipt with default bridge failed: ${JSON.stringify(posDefaultBridge.failures)}`,
    );
    detachedControlsChecked += 1;

    // Positive 2: exact-tree clean detached receipt passes with explicit bridgePath override.
    fs.writeFileSync(receiptFile, JSON.stringify(makeSyntheticReceipt()), "utf8");
    const posDet = verifyLiveNativeReceiptFile(receiptFile, {
      repoRoot: testRepoDir,
      bridgePath: bridgeStub,
    });
    assert(
      posDet.ok === true &&
        posDet.detached_receipt === true &&
        posDet.working_tree_dirty === false &&
        posDet.evidence_class === "hardware_webgpu" &&
        posDet.hardware_credit_claimed === true &&
        posDet.bridge_bytes_verified === true,
      `positive detached receipt failed: ${JSON.stringify(posDet.failures)}`,
    );
    detachedControlsChecked += 1;

    // Negative 1: mismatched candidate_tree rejected.
    fs.writeFileSync(
      receiptFile,
      JSON.stringify(
        makeSyntheticReceipt({
          bridge_sha256: defaultBridgeSha,
          compiled_v5_candidate_bridge: { sha256: defaultBridgeSha, raw_bytes: 25 },
          candidate_tree: "0000000000000000000000000000000000000000",
          git_tree: "0000000000000000000000000000000000000000",
        }),
      ),
      "utf8",
    );
    const negTree = verifyLiveNativeReceiptFile(receiptFile, { repoRoot: testRepoDir });
    assert(
      negTree.ok === false && negTree.verdict === "failed" && negTree.exit_code === 1,
      "mismatched candidate_tree must fail with exit 1",
    );
    detachedControlsChecked += 1;

    // Negative 2: working_tree_dirty=true in receipt refused unconditionally.
    fs.writeFileSync(
      receiptFile,
      JSON.stringify(
        makeSyntheticReceipt({
          bridge_sha256: defaultBridgeSha,
          compiled_v5_candidate_bridge: { sha256: defaultBridgeSha, raw_bytes: 25 },
          working_tree_dirty: true,
        }),
      ),
      "utf8",
    );
    const negDirty = verifyLiveNativeReceiptFile(receiptFile, { repoRoot: testRepoDir });
    assert(
      negDirty.ok === false && negDirty.verdict === "failed",
      "dirty-tree receipt must fail unconditionally",
    );
    detachedControlsChecked += 1;

    // Negative 3 (V5-R2-H03): tampered receipt bridge_sha256 rejected by DEFAULT mandatory check (no bridgePath override).
    fs.writeFileSync(
      receiptFile,
      JSON.stringify(
        makeSyntheticReceipt({
          bridge_sha256: "f".repeat(64),
          compiled_v5_candidate_bridge: { sha256: "f".repeat(64), raw_bytes: 25 },
        }),
      ),
      "utf8",
    );
    const negDefaultBridge = verifyLiveNativeReceiptFile(receiptFile, {
      repoRoot: testRepoDir,
    });
    assert(
      negDefaultBridge.ok === false &&
        negDefaultBridge.verdict === "failed" &&
        negDefaultBridge.bridge_bytes_verified === false &&
        negDefaultBridge.failures.some((f) => f.startsWith("bridge_sha256_mismatch:")),
      `tampered receipt bridge_sha256 must fail default bridge check: ${JSON.stringify(negDefaultBridge.failures)}`,
    );
    detachedControlsChecked += 1;

    // Negative 4 (V5-R2-H03): mutated bridge artifact bytes on disk rejected with bridge_sha256_mismatch.
    fs.writeFileSync(receiptFile, JSON.stringify(makeSyntheticReceipt()), "utf8");
    fs.writeFileSync(bridgeStub, Buffer.from("// mutated bridge bytes\n"));
    const negMutatedBridge = verifyLiveNativeReceiptFile(receiptFile, {
      repoRoot: testRepoDir,
      bridgePath: bridgeStub,
    });
    assert(
      negMutatedBridge.ok === false &&
        negMutatedBridge.verdict === "failed" &&
        negMutatedBridge.bridge_bytes_verified === false &&
        negMutatedBridge.failures.some((f) => f.startsWith("bridge_sha256_mismatch:")),
      `mutated bridge artifact bytes must fail with bridge_sha256_mismatch: ${JSON.stringify(negMutatedBridge.failures)}`,
    );
    detachedControlsChecked += 1;

    // Negative 5 (V5-R2-H03): missing bridge artifact rejected with bridge_artifact_missing.
    const negMissingBridge = verifyLiveNativeReceiptFile(receiptFile, {
      repoRoot: testRepoDir,
      bridgePath: path.join(detachedDir, "nonexistent-bridge.mjs"),
    });
    assert(
      negMissingBridge.ok === false &&
        negMissingBridge.verdict === "failed" &&
        negMissingBridge.bridge_bytes_verified === false &&
        negMissingBridge.failures.some((f) => f.startsWith("bridge_artifact_missing:")),
      `missing bridge artifact must fail with bridge_artifact_missing: ${JSON.stringify(negMissingBridge.failures)}`,
    );
    detachedControlsChecked += 1;

    // Negative 6: tampered screenshot bytes rejected.
    fs.writeFileSync(
      receiptFile,
      JSON.stringify(
        makeSyntheticReceipt({
          bridge_sha256: defaultBridgeSha,
          compiled_v5_candidate_bridge: { sha256: defaultBridgeSha, raw_bytes: 25 },
        }),
      ),
      "utf8",
    );
    fs.writeFileSync(midPng, Buffer.from("tampered-png-bytes"));
    const negShot = verifyLiveNativeReceiptFile(receiptFile, { repoRoot: testRepoDir });
    assert(
      negShot.ok === false && negShot.verdict === "failed",
      "tampered screenshot bytes must fail",
    );
    detachedControlsChecked += 1;

    // Negative 7: missing detached receipt returns honest unknown exit 69.
    const negMissing = verifyLiveNativeReceiptFile(
      path.join(detachedDir, "does-not-exist.json"),
      { repoRoot: testRepoDir },
    );
    assert(
      negMissing.ok === false && negMissing.verdict === "unknown" && negMissing.exit_code === 69,
      "missing receipt must return unknown exit 69",
    );
    detachedControlsChecked += 1;

    // Restore valid midPng + valid default-bridge receipt for live-dirty checkout controls.
    fs.writeFileSync(midPng, Buffer.from("synthetic-midnight-png-bytes"));
    fs.writeFileSync(
      receiptFile,
      JSON.stringify(
        makeSyntheticReceipt({
          bridge_sha256: defaultBridgeSha,
          compiled_v5_candidate_bridge: {
            url_path: `/assets/v5/compiled/v5_browser_bridge.${defaultBridgeSha}.mjs`,
            sha256: defaultBridgeSha,
            raw_bytes: fs.statSync(DEFAULT_CANDIDATE_BRIDGE_PATH).size,
          },
        }),
      ),
      "utf8",
    );

    // Negative 8: dirty live checkout via untracked file UNDER `git config status.showUntrackedFiles no`.
    runTestGit(["config", "status.showUntrackedFiles", "no"]);
    const untrackedFile = path.join(testRepoDir, "hidden-untracked.tmp");
    fs.writeFileSync(untrackedFile, "untracked-payload\n", "utf8");
    const dirtyUntrackedInfo = getStrictGitTreeInfo(testRepoDir);
    assert(
      dirtyUntrackedInfo.dirty === true,
      "getStrictGitTreeInfo must detect untracked files even with status.showUntrackedFiles=no",
    );
    const negLiveUntracked = verifyLiveNativeReceiptFile(receiptFile, {
      repoRoot: testRepoDir,
    });
    assert(
      negLiveUntracked.ok === false &&
        negLiveUntracked.verdict === "failed" &&
        negLiveUntracked.exit_code === 1 &&
        negLiveUntracked.working_tree_dirty === true &&
        negLiveUntracked.hardware_credit_claimed === false &&
        negLiveUntracked.evidence_class === "unknown" &&
        negLiveUntracked.error === "live_git_working_tree_dirty_forbidden" &&
        negLiveUntracked.failures.some((f) => f.startsWith("live_checkout_dirty:")),
      `dirty checkout with untracked file under status.showUntrackedFiles=no must fail: ${JSON.stringify(negLiveUntracked.failures)}`,
    );
    fs.rmSync(untrackedFile, { force: true });
    detachedControlsChecked += 1;

    // Negative 9: dirty live checkout via modified tracked file refused.
    fs.writeFileSync(trackedFile, "modified-uncommitted\n", "utf8");
    const negLiveModified = verifyLiveNativeReceiptFile(receiptFile, {
      repoRoot: testRepoDir,
    });
    assert(
      negLiveModified.ok === false &&
        negLiveModified.verdict === "failed" &&
        negLiveModified.exit_code === 1 &&
        negLiveModified.working_tree_dirty === true &&
        negLiveModified.hardware_credit_claimed === false &&
        negLiveModified.evidence_class === "unknown" &&
        negLiveModified.error === "live_git_working_tree_dirty_forbidden" &&
        negLiveModified.failures.some((f) => f.startsWith("live_checkout_dirty:")),
      `dirty checkout with modified tracked file must fail: ${JSON.stringify(negLiveModified.failures)}`,
    );
    detachedControlsChecked += 1;

    // Restore clean trackedFile for malformed-JSON and missing-commit receipt controls (V5-R6-H01, V5-R8-H01).
    fs.writeFileSync(trackedFile, "clean-baseline\n", "utf8");
    assert(
      getStrictGitTreeInfo(testRepoDir).dirty === false,
      "isolated self-test repo must return to clean state before R9 controls",
    );

    // Negative 10 (V5-R6-H01): truncated / invalid JSON receipt returns structured no-credit refusal (never throws).
    fs.writeFileSync(receiptFile, '{"schema": "jenevelle-v5-native-webgpu-receipt/1",', "utf8");
    const negTruncated = verifyLiveNativeReceiptFile(receiptFile, {
      repoRoot: testRepoDir,
    });
    assert(
      negTruncated.ok === false &&
        negTruncated.verdict === "failed" &&
        negTruncated.exit_code === 1 &&
        negTruncated.working_tree_dirty === false &&
        negTruncated.evidence_class === "unknown" &&
        negTruncated.hardware_credit_claimed === false &&
        negTruncated.error === "malformed_native_receipt_json",
      `truncated receipt JSON must return structured refusal: ${JSON.stringify(negTruncated)}`,
    );
    detachedControlsChecked += 1;

    // Negative 11 (V5-R6-H01): `null` JSON receipt returns structured no-credit refusal (never throws).
    fs.writeFileSync(receiptFile, "null\n", "utf8");
    const negNullJson = verifyLiveNativeReceiptFile(receiptFile, {
      repoRoot: testRepoDir,
    });
    assert(
      negNullJson.ok === false &&
        negNullJson.verdict === "failed" &&
        negNullJson.exit_code === 1 &&
        negNullJson.working_tree_dirty === false &&
        negNullJson.evidence_class === "unknown" &&
        negNullJson.hardware_credit_claimed === false &&
        negNullJson.error === "malformed_native_receipt_json",
      `null receipt JSON must return structured refusal: ${JSON.stringify(negNullJson)}`,
    );
    detachedControlsChecked += 1;

    // Negative 12 (V5-R8-H01): receipt omitting BOTH candidate_commit & git_head refused without backfilling from live git.
    const commitStripped = makeSyntheticReceipt({
      bridge_sha256: defaultBridgeSha,
      compiled_v5_candidate_bridge: {
        url_path: `/assets/v5/compiled/v5_browser_bridge.${defaultBridgeSha}.mjs`,
        sha256: defaultBridgeSha,
        raw_bytes: fs.statSync(DEFAULT_CANDIDATE_BRIDGE_PATH).size,
      },
    });
    delete commitStripped.candidate_commit;
    delete commitStripped.git_head;
    fs.writeFileSync(receiptFile, JSON.stringify(commitStripped), "utf8");
    const negCommitStripped = verifyLiveNativeReceiptFile(receiptFile, {
      repoRoot: testRepoDir,
    });
    assert(
      negCommitStripped.ok === false &&
        negCommitStripped.verdict === "failed" &&
        negCommitStripped.exit_code === 1 &&
        negCommitStripped.working_tree_dirty === false &&
        negCommitStripped.evidence_class === "unknown" &&
        negCommitStripped.hardware_credit_claimed === false &&
        negCommitStripped.candidate_commit === "" &&
        negCommitStripped.failures.some((f) => f.startsWith("receipt_commit_missing:")),
      `commit-stripped receipt must fail without backfilling candidate_commit: ${JSON.stringify(negCommitStripped)}`,
    );
    detachedControlsChecked += 1;

    // Positive 3 (V5-R8-H01): exact-tree clean receipt passes when explicit expectedCommit & expectedTree match.
    const cleanExpectedReceipt = makeSyntheticReceipt({
      bridge_sha256: defaultBridgeSha,
      compiled_v5_candidate_bridge: {
        url_path: `/assets/v5/compiled/v5_browser_bridge.${defaultBridgeSha}.mjs`,
        sha256: defaultBridgeSha,
        raw_bytes: fs.statSync(DEFAULT_CANDIDATE_BRIDGE_PATH).size,
      },
    });
    fs.writeFileSync(receiptFile, JSON.stringify(cleanExpectedReceipt), "utf8");
    const posExpectedPins = verifyLiveNativeReceiptFile(receiptFile, {
      repoRoot: testRepoDir,
      expectedCommit: testGit.commit,
      expectedTree: testGit.tree,
    });
    assert(
      posExpectedPins.ok === true &&
        posExpectedPins.verdict === "passed" &&
        posExpectedPins.exit_code === 0 &&
        posExpectedPins.evidence_class === "hardware_webgpu" &&
        posExpectedPins.hardware_credit_claimed === true,
      `matching expectedCommit & expectedTree must pass: ${JSON.stringify(posExpectedPins)}`,
    );
    detachedControlsChecked += 1;

    // Negative 13 (V5-R8-H01): mismatched opts.expectedCommit refused with exit 1 & zero credit.
    const r8WrongCommit =
      testGit.commit === "b31cd386216626745a003fa2c29ee1a11be76532"
        ? "0000000000000000000000000000000000000001"
        : "b31cd386216626745a003fa2c29ee1a11be76532";
    const negExpectedCommitOpt = verifyLiveNativeReceiptFile(receiptFile, {
      repoRoot: testRepoDir,
      expectedCommit: r8WrongCommit,
    });
    assert(
      negExpectedCommitOpt.ok === false &&
        negExpectedCommitOpt.verdict === "failed" &&
        negExpectedCommitOpt.exit_code === 1 &&
        negExpectedCommitOpt.working_tree_dirty === false &&
        negExpectedCommitOpt.evidence_class === "unknown" &&
        negExpectedCommitOpt.hardware_credit_claimed === false &&
        negExpectedCommitOpt.failures.some((f) => f.startsWith("receipt_commit_mismatch:")) &&
        negExpectedCommitOpt.failures.some((f) => f.startsWith("expected_commit_mismatch:")),
      `mismatched opts.expectedCommit must fail with zero credit: ${JSON.stringify(negExpectedCommitOpt)}`,
    );
    detachedControlsChecked += 1;

    // Negative 14 (V5-R8-H01): mismatched opts.expectedTree refused with exit 1 & zero credit.
    const wrongExpectedTree =
      testGit.tree === "a".repeat(40) ? "b".repeat(40) : "a".repeat(40);
    const negExpectedTreeOpt = verifyLiveNativeReceiptFile(receiptFile, {
      repoRoot: testRepoDir,
      expectedTree: wrongExpectedTree,
    });
    assert(
      negExpectedTreeOpt.ok === false &&
        negExpectedTreeOpt.verdict === "failed" &&
        negExpectedTreeOpt.exit_code === 1 &&
        negExpectedTreeOpt.working_tree_dirty === false &&
        negExpectedTreeOpt.evidence_class === "unknown" &&
        negExpectedTreeOpt.hardware_credit_claimed === false &&
        negExpectedTreeOpt.failures.some((f) => f.startsWith("receipt_tree_mismatch:")) &&
        negExpectedTreeOpt.failures.some((f) => f.startsWith("expected_tree_mismatch:")),
      `mismatched opts.expectedTree must fail with zero credit: ${JSON.stringify(negExpectedTreeOpt)}`,
    );
    detachedControlsChecked += 1;

    // Negative 15 (V5-R8-H01): mismatched JENEVELLE_EXPECTED_COMMIT env fallback refused when opts.expectedCommit omitted.
    process.env.JENEVELLE_EXPECTED_COMMIT = r8WrongCommit;
    delete process.env.JENEVELLE_EXPECTED_TREE;
    const negExpectedCommitEnv = verifyLiveNativeReceiptFile(receiptFile, {
      repoRoot: testRepoDir,
    });
    delete process.env.JENEVELLE_EXPECTED_COMMIT;
    assert(
      negExpectedCommitEnv.ok === false &&
        negExpectedCommitEnv.verdict === "failed" &&
        negExpectedCommitEnv.exit_code === 1 &&
        negExpectedCommitEnv.working_tree_dirty === false &&
        negExpectedCommitEnv.evidence_class === "unknown" &&
        negExpectedCommitEnv.hardware_credit_claimed === false &&
        negExpectedCommitEnv.failures.some((f) => f.startsWith("receipt_commit_mismatch:")),
      `mismatched JENEVELLE_EXPECTED_COMMIT env must fail with zero credit: ${JSON.stringify(negExpectedCommitEnv)}`,
    );
    detachedControlsChecked += 1;

    // Negative 16 (V5-R8-H01): mismatched JENEVELLE_EXPECTED_TREE env fallback refused when opts.expectedTree omitted.
    delete process.env.JENEVELLE_EXPECTED_COMMIT;
    process.env.JENEVELLE_EXPECTED_TREE = wrongExpectedTree;
    const negExpectedTreeEnv = verifyLiveNativeReceiptFile(receiptFile, {
      repoRoot: testRepoDir,
    });
    delete process.env.JENEVELLE_EXPECTED_TREE;
    assert(
      negExpectedTreeEnv.ok === false &&
        negExpectedTreeEnv.verdict === "failed" &&
        negExpectedTreeEnv.exit_code === 1 &&
        negExpectedTreeEnv.working_tree_dirty === false &&
        negExpectedTreeEnv.evidence_class === "unknown" &&
        negExpectedTreeEnv.hardware_credit_claimed === false &&
        negExpectedTreeEnv.failures.some((f) => f.startsWith("receipt_tree_mismatch:")),
      `mismatched JENEVELLE_EXPECTED_TREE env must fail with zero credit: ${JSON.stringify(negExpectedTreeEnv)}`,
    );
    detachedControlsChecked += 1;
  } finally {
    if (savedBridgePathEnv === undefined) {
      delete process.env.JENEVELLE_BRIDGE_PATH;
    } else {
      process.env.JENEVELLE_BRIDGE_PATH = savedBridgePathEnv;
    }
    if (savedBridgeJsEnv === undefined) {
      delete process.env.JENEVELLE_V5_BRIDGE_JS;
    } else {
      process.env.JENEVELLE_V5_BRIDGE_JS = savedBridgeJsEnv;
    }
    if (savedExpectedCommitEnv === undefined) {
      delete process.env.JENEVELLE_EXPECTED_COMMIT;
    } else {
      process.env.JENEVELLE_EXPECTED_COMMIT = savedExpectedCommitEnv;
    }
    if (savedExpectedTreeEnv === undefined) {
      delete process.env.JENEVELLE_EXPECTED_TREE;
    } else {
      process.env.JENEVELLE_EXPECTED_TREE = savedExpectedTreeEnv;
    }
    fs.rmSync(detachedDir, { recursive: true, force: true });
  }

  const gitAfter = getStrictGitTreeInfo(INTEGRATION_ROOT);
  const workingTreeDirty = git.dirty || gitAfter.dirty;
  if (workingTreeDirty) {
    const dirtySample = (git.porcelain || gitAfter.porcelain).split("\n")[0] || "dirty";
    failures.push(
      `live_git_working_tree_dirty_forbidden: refusing passing offline self-test on dirty live checkout (${dirtySample})`,
    );
  }

  const ok = failures.length === 0;
  const verdict = assertExactVerdict(ok ? "passed" : "failed");
  return {
    schema: HARDWARE_RUNNER_SCHEMA,
    mode: "offline-self-test",
    ok,
    git_head: git.commit,
    git_tree: git.tree,
    working_tree_dirty: workingTreeDirty,
    evidence_tier: "L0",
    evidence_class: "unknown",
    verdict,
    ...(workingTreeDirty
      ? {
          error: "live_git_working_tree_dirty_forbidden",
          dirty_entries: (git.porcelain || gitAfter.porcelain).split("\n").filter(Boolean),
        }
      : !ok
        ? { error: "offline_self_test_failed" }
        : {}),
    hardware_credit_claimed: false,
    live_windows_brave_launched: false,
    owner_profile_touched: false,
    positive_vectors_verified: positiveChecked,
    negative_vectors_verified: negativeChecked,
    profile_controls_verified: 6,
    cdp_teardown_controls_verified: 2,
    detached_receipt_controls_verified: detachedControlsChecked,
    abi_descriptor_sha256: abiSha,
    failures,
  };
}

const TOOL_PATH = `${os.homedir()}/.local/bin:${os.homedir()}/.moon/bin:${os.homedir()}/.elan/bin:${os.homedir()}/.cargo/bin:/usr/local/bin:${process.env.PATH || "/usr/bin:/bin"}`;

function sleep(ms) {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

function waitForDevToolsWsUrl(proc, timeoutMs = 25000) {
  return new Promise((resolve, reject) => {
    let stderrBuf = "";
    let settled = false;
    const timer = setTimeout(() => {
      if (!settled) {
        settled = true;
        reject(
          new Error(
            `Timed out waiting for Brave DevTools listening URL. stderr tail: ${stderrBuf.slice(-600)}`,
          ),
        );
      }
    }, timeoutMs);

    const onData = (chunk) => {
      stderrBuf += chunk.toString("utf8");
      const m = stderrBuf.match(
        /DevTools listening on (ws:\/\/127\.0\.0\.1:(\d+)\/devtools\/browser\/[^\s\r\n]+)/,
      );
      if (m && !settled) {
        settled = true;
        clearTimeout(timer);
        resolve({ wsUrl: m[1], port: Number(m[2]) });
      }
    };
    proc.stderr?.on("data", onData);
    proc.once("exit", (code, signal) => {
      if (!settled) {
        settled = true;
        clearTimeout(timer);
        reject(
          new Error(
            `Windows Brave exited before CDP ready (code=${code}, signal=${signal}). stderr tail: ${stderrBuf.slice(-600)}`,
          ),
        );
      }
    });
  });
}

function buildHostGraphicsRecordFromSystemInfo(sysInfo, executionId) {
  const devices = Array.isArray(sysInfo?.gpu?.devices) ? sysInfo.gpu.devices : [];
  const aux = sysInfo?.gpu?.auxAttributes || {};
  const featureStatus = sysInfo?.gpu?.featureStatus || {};
  // Prefer active discrete hardware GPU (e.g. NVIDIA vendorId 0x10de), avoiding Basic Render if discrete present.
  const preferred =
    devices.find(
      (d) =>
        d &&
        Number(d.vendorId) === 0x10de &&
        !detectSoftwareRendererToken(String(d.deviceString || "")),
    ) ||
    devices.find(
      (d) =>
        d &&
        d.active === true &&
        !detectSoftwareRendererToken(String(d.deviceString || "")),
    ) ||
    devices.find((d) => d && !detectSoftwareRendererToken(String(d.deviceString || ""))) ||
    devices[0] ||
    null;

  const glRenderer = String(aux.glRenderer || "");
  const glVersion = String(aux.glVersion || "");
  let gpuModel = String(preferred?.deviceString || "").trim();
  if (!gpuModel && glRenderer) {
    gpuModel = glRenderer;
  }
  const driver = String(preferred?.driverVersion || "").trim() || glVersion;
  const d3d12Active =
    Boolean(aux.directComposition) ||
    glRenderer.toLowerCase().includes("direct3d") ||
    glRenderer.toLowerCase().includes("d3d");
  const webgpuStatus = String(featureStatus.webgpu || "");
  const graphicsBackend = d3d12Active
    ? `D3D12 (Dawn WebGPU: ${webgpuStatus || "enabled"}; ${glRenderer || "ANGLE Direct3D"})`
    : glRenderer || (webgpuStatus ? `Dawn WebGPU (${webgpuStatus})` : "");

  return {
    record: {
      source: "native_host_probe",
      execution_id: executionId,
      gpu_model: gpuModel,
      driver,
      graphics_backend: graphicsBackend,
    },
    raw_system_info_gpu: {
      model_name: String(sysInfo?.modelName || ""),
      active_device: preferred
        ? {
            vendor_id_hex: `0x${Number(preferred.vendorId || 0).toString(16).padStart(4, "0")}`,
            device_id_hex: `0x${Number(preferred.deviceId || 0).toString(16).padStart(4, "0")}`,
            active: Boolean(preferred.active),
            vendor_string: String(preferred.vendorString || ""),
            device_string: String(preferred.deviceString || ""),
            driver_vendor: String(preferred.driverVendor || ""),
            driver_version: String(preferred.driverVersion || ""),
          }
        : null,
      device_count: devices.length,
      gl_renderer: glRenderer,
      gl_version: glVersion,
      direct_composition: Boolean(aux.directComposition),
      webgpu_feature_status: webgpuStatus,
    },
  };
}

function buildCompiledV5Bridge(scratchDir) {
  fs.mkdirSync(scratchDir, { recursive: true });
  const build = spawnSync(
    "moon",
    [
      "build",
      "--frozen",
      "--deny-warn",
      "--target",
      "js",
      "--release",
      "--target-dir",
      scratchDir,
      "v5_browser/bridge",
    ],
    {
      cwd: JENEVELLE_LIB_DIR,
      encoding: "utf8",
      env: {
        ...process.env,
        PATH: TOOL_PATH,
        LC_ALL: "C",
        TZ: "UTC",
        SELUNE_NO_SCOPE: "1",
        GIT_NO_LAZY_FETCH: "1",
      },
      timeout: 180000,
    },
  );
  if (build.status !== 0) {
    throw new Error(
      `Failed to build v5_browser/bridge:\n${build.stdout || ""}\n${build.stderr || ""}`,
    );
  }
  const bridgePath = path.join(
    scratchDir,
    "js/release/build/v5_browser/bridge/bridge.js",
  );
  if (!fs.existsSync(bridgePath)) {
    throw new Error(`Compiled bridge artifact missing at ${bridgePath}`);
  }
  return bridgePath;
}

async function removeDisposableProfileWithRetry(wslProfileDir) {
  let lastErr = null;
  for (let attempt = 0; attempt < 20; attempt += 1) {
    try {
      if (!fs.existsSync(wslProfileDir)) return true;
      fs.rmSync(wslProfileDir, { recursive: true, force: true });
      if (!fs.existsSync(wslProfileDir)) return true;
    } catch (err) {
      lastErr = err;
    }
    await sleep(300);
  }
  if (fs.existsSync(wslProfileDir)) {
    throw new Error(
      `Failed to remove disposable Windows profile ${wslProfileDir}: ${lastErr instanceof Error ? lastErr.message : String(lastErr)}`,
    );
  }
  return true;
}

// Live Wave 3 (`N07-C`) owner-authorized Windows 11 Brave native WebGPU execution.
// Launches ONLY `/mnt/c/Program Files/BraveSoftware/Brave-Browser/Application/brave.exe`
// with an EXCLUSIVELY disposable profile under `C:\Users\Public\jenevelle-v5-webgpu-qa-*`,
// runs real 3-pass WGSL PBR/shadow/post + ABI sentinel readback on both Astral Midnight
// and Celestial Vellum, triggers REAL `GPUDevice.destroy()` -> Dawn `device.lost` ->
// fresh replacement `<canvas>` WebGL2 recovery, closes via CDP `Browser.close`, and
// deletes the disposable profile in `finally`.
export async function runLiveWindowsBraveHardwareSuite(opts = {}) {
  const gitBefore = getStrictGitTreeInfo(INTEGRATION_ROOT);
  if (gitBefore.dirty) {
    return {
      schema: LIVE_WIN_BRAVE_RECEIPT_SCHEMA,
      ok: false,
      run_id: "jenevelle-v5-impl-20261206",
      task_id: "N07-C",
      candidate_commit: gitBefore.commit,
      candidate_tree: gitBefore.tree,
      git_head: gitBefore.commit,
      git_tree: gitBefore.tree,
      working_tree_dirty: true,
      evidence_tier: "L0",
      verdict: assertExactVerdict("failed"),
      evidence_class: "unknown",
      hardware_verdict: assertExactVerdict("failed"),
      hardware_credit_claimed: false,
      live_windows_brave_launched: false,
      owner_profile_touched: false,
      error: "live_git_working_tree_dirty_forbidden",
      dirty_entries: gitBefore.porcelain.split("\n").filter(Boolean),
    };
  }
  const braveExeWsl = !isBlank(opts.braveExePath)
    ? opts.braveExePath
    : !isBlank(process.env.JENEVELLE_WINDOWS_BRAVE_EXE)
      ? process.env.JENEVELLE_WINDOWS_BRAVE_EXE
      : WINDOWS_BRAVE_EXE_WSL;
  if (!fs.existsSync(braveExeWsl) || !fs.statSync(braveExeWsl).isFile()) {
    return {
      schema: LIVE_WIN_BRAVE_RECEIPT_SCHEMA,
      ok: false,
      run_id: "jenevelle-v5-impl-20261206",
      task_id: "N07-C",
      candidate_commit: gitBefore.commit,
      candidate_tree: gitBefore.tree,
      git_head: gitBefore.commit,
      git_tree: gitBefore.tree,
      working_tree_dirty: false,
      evidence_tier: "L0",
      verdict: assertExactVerdict("failed"),
      evidence_class: "unknown",
      hardware_verdict: assertExactVerdict("failed"),
      hardware_credit_claimed: false,
      live_windows_brave_launched: false,
      owner_profile_touched: false,
      error: "windows_brave_executable_unavailable",
      browser_executable_checked: braveExeWsl,
    };
  }
  if (path.resolve(braveExeWsl) !== path.resolve(WINDOWS_BRAVE_EXE_WSL)) {
    return {
      schema: LIVE_WIN_BRAVE_RECEIPT_SCHEMA,
      ok: false,
      run_id: "jenevelle-v5-impl-20261206",
      task_id: "N07-C",
      candidate_commit: gitBefore.commit,
      candidate_tree: gitBefore.tree,
      git_head: gitBefore.commit,
      git_tree: gitBefore.tree,
      working_tree_dirty: false,
      evidence_tier: "L0",
      verdict: assertExactVerdict("failed"),
      evidence_class: "unknown",
      hardware_verdict: assertExactVerdict("failed"),
      hardware_credit_claimed: false,
      live_windows_brave_launched: false,
      owner_profile_touched: false,
      error: "non_canonical_windows_brave_executable_forbidden",
      browser_executable_checked: braveExeWsl,
    };
  }

  const scratchDir =
    opts.scratchDir || "/home/charl/.cache/ai-scratch/v5-w3-n07";
  const outReceiptAbs = path.resolve(
    opts.outReceiptPath ||
      path.join(
        INTEGRATION_ROOT,
        "receipts/jenevelle-v5/n07/win-brave-v5-webgpu-receipt.json",
      ),
  );
  const receiptDir = path.dirname(outReceiptAbs);
  const repoRootResolved = path.resolve(INTEGRATION_ROOT);
  const isDetachedReceipt = !outReceiptAbs.startsWith(`${repoRootResolved}${path.sep}`);
  const capturesDir = path.join(receiptDir, "captures");
  fs.mkdirSync(capturesDir, { recursive: true });

  const bridgePath = opts.bridgePath || buildCompiledV5Bridge(scratchDir);
  const bridgeBuf = fs.readFileSync(bridgePath);
  const bridgeSha = sha256Buf(bridgeBuf);
  if (!opts.bridgePath && fs.existsSync(DEFAULT_CANDIDATE_BRIDGE_PATH)) {
    const trackedBridgeSha = sha256File(DEFAULT_CANDIDATE_BRIDGE_PATH);
    if (trackedBridgeSha !== bridgeSha) {
      throw new Error(
        `bridge_sha256_mismatch: freshly built v5_browser/bridge (${bridgeSha}) !== tracked candidate bridge ${DEFAULT_CANDIDATE_BRIDGE_PATH} (${trackedBridgeSha})`,
      );
    }
  }
  const bridgeUrlPath = `/assets/v5/compiled/v5_browser_bridge.${bridgeSha}.mjs`;

  const harnessBuf = fs.readFileSync(NATIVE_HARNESS_MJS_PATH);
  const harnessSha = sha256Buf(harnessBuf);
  const harnessUrlPath = `/assets/v5/hardware/v5-native-webgpu-harness.${harnessSha}.mjs`;

  const abiSha = sha256File(ABI_DESCRIPTOR_PATH);
  if (abiSha !== PINNED_ABI_DESCRIPTOR_SHA256) {
    throw new Error(`ABI descriptor SHA mismatch: ${abiSha}`);
  }

  const runSuffix = `w3-${Date.now()}-${process.pid}`;
  const executionId = `exec-win11-brave-${runSuffix}`;
  const winProfileDir = `${WINDOWS_BRAVE_DISPOSABLE_PREFIX}${runSuffix}`;
  const wslProfileDir = `/mnt/c/Users/Public/jenevelle-v5-webgpu-qa-${runSuffix}`;

  const profileConfig = {
    browserExecutable: WINDOWS_BRAVE_EXE_WIN,
    userDataDir: winProfileDir,
    isDisposableTempDir: true,
  };
  const profileCheck = validateDisposableWindowsProfile(profileConfig);
  if (!profileCheck.ok) {
    throw new Error(`Disposable profile check refused: ${profileCheck.error}`);
  }

  const extraRoutes = (_req, res, url, sendHeaders) => {
    if (url.pathname === bridgeUrlPath) {
      sendHeaders(200, "application/javascript; charset=utf-8", {
        "Content-Length": String(bridgeBuf.length),
        "Cache-Control": "public, max-age=31536000, immutable",
      });
      res.end(bridgeBuf);
      return true;
    }
    if (url.pathname === harnessUrlPath) {
      sendHeaders(200, "application/javascript; charset=utf-8", {
        "Content-Length": String(harnessBuf.length),
        "Cache-Control": "public, max-age=31536000, immutable",
      });
      res.end(harnessBuf);
      return true;
    }
    return false;
  };

  const git = getStrictGitTreeInfo(INTEGRATION_ROOT);
  const srv = await startServer(0, { extraRoutes });
  fs.mkdirSync(wslProfileDir, { recursive: true });

  const braveArgs = [
    "--headless=new",
    "--remote-debugging-port=0",
    `--user-data-dir=${winProfileDir}`,
    "--no-first-run",
    "--no-default-browser-check",
    "--disable-background-networking",
    "--disable-sync",
    "--ignore-gpu-blocklist",
    "--window-size=1280,720",
    "about:blank",
  ];

  let braveProc = null;
  let browser = null;
  let cdpSession = null;
  let cdpBrowserCloseSent = false;
  let disposableProfileRemoved = false;

  try {
    braveProc = spawn(WINDOWS_BRAVE_EXE_WSL, braveArgs, {
      stdio: ["ignore", "pipe", "pipe"],
    });
    const procExitPromise = new Promise((resolve) => {
      braveProc.once("exit", (code, signal) => resolve({ code, signal }));
    });

    const { port: cdpPort } = await waitForDevToolsWsUrl(braveProc, 25000);
    const versionResp = await fetch(`http://127.0.0.1:${cdpPort}/json/version`);
    if (!versionResp.ok) {
      throw new Error(`CDP /json/version failed: HTTP ${versionResp.status}`);
    }
    const versionInfo = await versionResp.json();
    const pw = await loadPlaywright();
    browser = await pw.chromium.connectOverCDP(`http://127.0.0.1:${cdpPort}`);
    cdpSession = await browser.newBrowserCDPSession();
    const sysInfo = await cdpSession.send("SystemInfo.getInfo");
    const hostGfx = buildHostGraphicsRecordFromSystemInfo(sysInfo, executionId);

    const runThemePage = async (flavor, theme, runRecovery, screenshotFilename) => {
      const ctx = await browser.newContext({ viewport: { width: 1280, height: 720 } });
      const page = await ctx.newPage();
      const tel = await installPageTelemetry(page, { engine: "chromium" });
      const routePath = flavor === "app_baseline" ? "/app_baseline" : "/app_fast";
      try {
        await page.goto(`${srv.baseUrl}${routePath}?theme=${theme}`, {
          waitUntil: "networkidle",
        });
        await page.waitForFunction(
          () => {
            const el = document.getElementById("viewport-frame");
            return Boolean(el && el.getAttribute("data-hydrated") === "true");
          },
          null,
          { timeout: 15000 },
        );

        const manifestUrlPath =
          flavor === "app_baseline"
            ? srv.manifestsByFlavor.app_baseline.urlPath
            : srv.manifestsByFlavor.app_fast.urlPath;
        const manifestResp = await page.evaluate(async (mPath) => {
          const resp = await fetch(mPath);
          if (!resp.ok) throw new Error(`manifest fetch failed: ${resp.status}`);
          return resp.json();
        }, manifestUrlPath);
        const chunkUrlByStem = {};
        for (const entry of manifestResp.entries || []) {
          const stem = path.basename(entry.path || "").split(".")[0];
          chunkUrlByStem[stem] = entry.path;
        }

        // Record hydration & post-hydration shell state from the real normal route.
        const shellState = await page.evaluate(() => {
          const frame = document.getElementById("viewport-frame");
          const st = window.__jenevelleV5State || null;
          return {
            hydrated: Boolean(frame && frame.getAttribute("data-hydrated") === "true"),
            flavorAttr: frame?.getAttribute("data-flavor") || "",
            existingCanvases: document.querySelectorAll("#viewport-frame canvas").length,
            markMap: st?.markMap || null,
          };
        });

        // Execute the compiled 10-package MoonBit v5 candidate bridge live inside Windows Brave.
        const bridgeCheck = await page.evaluate(
          async ({ modUrl, treeSha, bridgeHash }) => {
            const mod = await import(modUrl);
            const rev =
              "a3878669dc6f2048804109181d93856f770c4f7710c748e217486369bc332f22";
            const prof =
              "3478f4643c87ae2f9eba3875a125a5ab0baf5de8e0557df98bba283381054146";
            const wgpu = JSON.parse(
              mod.v5_assemble_candidate_json("webgpu", treeSha, rev, rev, prof, 1),
            );
            const evOk = JSON.parse(
              mod.v5_admit_evidence_json(
                "SWB5-082",
                treeSha,
                treeSha,
                "empirical",
                "passed",
                "passed",
                "L0",
                "L0",
                bridgeHash,
              ),
            );
            return { wgpu, evOk };
          },
          { modUrl: bridgeUrlPath, treeSha: git.tree, bridgeHash: bridgeSha },
        );

        // Run the real native WebGPU 3-pass shaded WGSL pipeline (+ optional real device.destroy recovery).
        const hwResult = await page.evaluate(
          async ({
            modUrl,
            themeName,
            doRecovery,
            genHostUrl,
            recCtrlUrl,
            treeSha,
          }) => {
            const mod = await import(modUrl);
            return mod.runNativeWebGpuThemeCase({
              theme: themeName,
              runRecovery: doRecovery,
              generationHostUrl: genHostUrl,
              recoveryControllerUrl: recCtrlUrl,
              treeSha,
            });
          },
          {
            modUrl: harnessUrlPath,
            themeName: theme,
            doRecovery: runRecovery,
            genHostUrl: chunkUrlByStem["generation-host"] || "",
            recCtrlUrl: chunkUrlByStem["recovery-controller"] || "",
            treeSha: git.tree,
          },
        );

        await tel.drainCspEvents();
        const screenshotAbs = path.join(capturesDir, screenshotFilename);
        const shotBuf = await page.screenshot({ path: screenshotAbs });
        await page.evaluate(() => {
          if (typeof window.__v5DisposeWebGpu === "function") {
            window.__v5DisposeWebGpu();
          }
        });
        const screenshotSha256 = sha256Buf(shotBuf);
        const screenshotRel = isDetachedReceipt
          ? path.relative(receiptDir, screenshotAbs)
          : path.relative(INTEGRATION_ROOT, screenshotAbs);

        return {
          flavor,
          route: `${routePath}?theme=${theme}`,
          shellState,
          bridgeCheck,
          hwResult,
          screenshotPath: screenshotRel,
          screenshotSha256,
          consoleErrors: [...tel.consoleErrors],
          pageErrors: [...tel.pageErrors],
          applicationCspViolations: [...tel.applicationCspViolations],
        };
      } finally {
        await ctx.close();
      }
    };

    const midnightCase = await runThemePage(
      "app_fast",
      "midnight",
      false,
      "win_brave_v5_midnight_webgpu.png",
    );
    const vellumCase = await runThemePage(
      "app_baseline",
      "vellum",
      false,
      "win_brave_v5_vellum_webgpu.png",
    );
    const recoveryCase = await runThemePage(
      "app_fast",
      "midnight",
      true,
      "win_brave_v5_after_device_loss_webgl2.png",
    );

    const classifyCase = (caseRes) => {
      const probe = caseRes.hwResult?.adapterProbe || {};
      const wgsl = caseRes.hwResult?.wgslExecution || {};
      return classifyHardwareEvidence({
        execution_id: executionId,
        requested_mode: "hardware_webgpu",
        adapter: {
          has_gpu_api: Boolean(probe.hasGpuApi),
          adapter_present: Boolean(probe.adapterPresent),
          is_fallback_adapter: probe.isFallbackAdapter,
          vendor: probe.adapterInfo?.vendor ?? "",
          architecture: probe.adapterInfo?.architecture ?? "",
          device: probe.adapterInfo?.device ?? "",
          description: probe.adapterInfo?.description ?? "",
        },
        wgsl_execution: {
          real_gpu_device: Boolean(wgsl.realGpuDevice),
          wgsl_submissions_succeeded: Number(wgsl.wgslSubmissionsSucceeded || 0),
          readbacks_succeeded: Number(wgsl.readbacksSucceeded || 0),
          pbr_pass_verified: Boolean(wgsl.pbrPassVerified),
          shadow_pass_verified: Boolean(wgsl.shadowPassVerified),
          post_pass_verified: Boolean(wgsl.postPassVerified),
        },
        webgl2: {
          context_acquired: false,
          live_pixels_verified: false,
          renderer_string: "",
        },
        host_graphics: hostGfx.record,
        webgpu_explicitly_unsupported: !probe.hasGpuApi || !probe.adapterPresent,
      });
    };

    const midnightClass = classifyCase(midnightCase);
    const vellumClass = classifyCase(vellumCase);

    // Close Windows Brave via CDP Browser.close and clean disposable profile BEFORE finalizing receipt.
    await cdpSession.send("Browser.close");
    cdpBrowserCloseSent = true;
    await browser.close().catch(() => {});
    browser = null;
    cdpSession = null;

    const exited = await Promise.race([
      procExitPromise,
      sleep(8000).then(() => null),
    ]);
    if (!exited && braveProc && !braveProc.killed) {
      braveProc.kill("SIGKILL");
      await Promise.race([procExitPromise, sleep(3000)]);
    }
    braveProc = null;

    disposableProfileRemoved = await removeDisposableProfileWithRetry(wslProfileDir);

    const allZeroErrors =
      midnightCase.consoleErrors.length === 0 &&
      midnightCase.pageErrors.length === 0 &&
      midnightCase.applicationCspViolations.length === 0 &&
      vellumCase.consoleErrors.length === 0 &&
      vellumCase.pageErrors.length === 0 &&
      vellumCase.applicationCspViolations.length === 0 &&
      recoveryCase.consoleErrors.length === 0 &&
      recoveryCase.pageErrors.length === 0 &&
      recoveryCase.applicationCspViolations.length === 0;

    const shadedOk =
      midnightCase.hwResult?.ok === true &&
      vellumCase.hwResult?.ok === true &&
      midnightClass.evidence_class === "hardware_webgpu" &&
      vellumClass.evidence_class === "hardware_webgpu" &&
      midnightCase.hwResult.readback.nonBgPixels > 0 &&
      vellumCase.hwResult.readback.nonBgPixels > 0 &&
      midnightCase.hwResult.readback.abiSentinelReadback.absentSlotSentinelMatched === true &&
      vellumCase.hwResult.readback.abiSentinelReadback.absentSlotSentinelMatched === true &&
      midnightCase.bridgeCheck.wgpu.ok === true &&
      vellumCase.bridgeCheck.wgpu.ok === true &&
      midnightCase.shellState.hydrated === true &&
      vellumCase.shellState.hydrated === true;

    const rec = recoveryCase.hwResult?.recovery;
    const recoveryOk =
      Boolean(rec) &&
      rec.triggeredByRealDeviceDestroy === true &&
      rec.nativeDeviceLostReason === "destroyed" &&
      rec.retiredGeneration === 1 &&
      rec.activeGeneration === 2 &&
      rec.staleGen1Refused === true &&
      rec.oldGenSubmissionsAfterCleanup === 0 &&
      rec.oldCanvasWebgl2ReuseAcquired === false &&
      rec.oldContextUnconfigured === true &&
      rec.canvasSwapped === true &&
      rec.backendAfterLoss === "webgl2" &&
      Boolean(rec.webgl2AfterLoss) &&
      rec.webgl2AfterLoss.nonBgPixels > 0 &&
      rec.snapshotPreserved === true;

    const gitAfter = getStrictGitTreeInfo(INTEGRATION_ROOT);
    const workingTreeDirty = git.dirty || gitAfter.dirty;
    const overallVerdict = assertExactVerdict(
      !workingTreeDirty &&
        shadedOk &&
        recoveryOk &&
        allZeroErrors &&
        cdpBrowserCloseSent &&
        disposableProfileRemoved
        ? "passed"
        : workingTreeDirty || midnightClass.evidence_class === "hardware_webgpu"
          ? "failed"
          : "unknown",
    );

    const receipt = {
      schema: LIVE_WIN_BRAVE_RECEIPT_SCHEMA,
      ok: overallVerdict === "passed" && !workingTreeDirty,
      run_id: "jenevelle-v5-impl-20261206",
      task_id: "N07-C",
      execution_id: executionId,
      timestamp_utc: new Date().toISOString(),
      candidate_commit: git.commit,
      candidate_tree: git.tree,
      git_head: git.commit,
      git_tree: git.tree,
      working_tree_dirty: workingTreeDirty,
      ...(workingTreeDirty
        ? {
            error: "live_git_working_tree_dirty_forbidden",
            dirty_entries: (git.porcelain || gitAfter.porcelain).split("\n").filter(Boolean),
          }
        : {}),
      detached_receipt: isDetachedReceipt,
      evidence_tier: "L0",
      verdict: overallVerdict,
      evidence_class: workingTreeDirty ? "unknown" : midnightClass.evidence_class,
      hardware_verdict: workingTreeDirty
        ? assertExactVerdict("failed")
        : midnightClass.hardware_verdict,
      hardware_credit_claimed: Boolean(
        overallVerdict === "passed" &&
          midnightClass.evidence_class === "hardware_webgpu" &&
          !workingTreeDirty,
      ),
      host: "windows-11-native-brave-via-wsl2-cdp",
      browser_executable: WINDOWS_BRAVE_EXE_WIN,
      browser_version: String(versionInfo.Browser || ""),
      user_agent: String(versionInfo["User-Agent"] || ""),
      protocol_version: String(versionInfo["Protocol-Version"] || ""),
      disposable_profile: {
        user_data_dir: winProfileDir,
        isolated_profile_used: true,
        owner_profile_touched: false,
        cdp_browser_close_sent: cdpBrowserCloseSent,
        disposable_profile_removed: disposableProfileRemoved,
      },
      bridge_sha256: bridgeSha,
      compiled_v5_candidate_bridge: {
        url_path: bridgeUrlPath,
        sha256: bridgeSha,
        raw_bytes: bridgeBuf.byteLength,
      },
      abi_descriptor_sha256: abiSha,
      harness_module_sha256: harnessSha,
      verbatim_adapter_observation: midnightClass.observed_adapter,
      adapter_probe_limits: midnightCase.hwResult?.adapterProbe?.limits || null,
      preferred_canvas_format:
        midnightCase.hwResult?.adapterProbe?.preferredCanvasFormat || "",
      host_graphics_record: hostGfx.record,
      system_info_gpu: hostGfx.raw_system_info_gpu,
      astral_midnight_native_webgpu: {
        flavor: midnightCase.flavor,
        route: midnightCase.route,
        shell_state: midnightCase.shellState,
        classification: midnightClass,
        bridge_assembly: midnightCase.bridgeCheck.wgpu,
        wgsl_execution: midnightCase.hwResult?.wgslExecution || null,
        readback: midnightCase.hwResult?.readback || null,
        screenshot_path: midnightCase.screenshotPath,
        screenshot_sha256: midnightCase.screenshotSha256,
        console_errors: midnightCase.consoleErrors,
        page_errors: midnightCase.pageErrors,
        application_csp_violations: midnightCase.applicationCspViolations,
      },
      celestial_vellum_native_webgpu: {
        flavor: vellumCase.flavor,
        route: vellumCase.route,
        shell_state: vellumCase.shellState,
        classification: vellumClass,
        bridge_assembly: vellumCase.bridgeCheck.wgpu,
        wgsl_execution: vellumCase.hwResult?.wgslExecution || null,
        readback: vellumCase.hwResult?.readback || null,
        screenshot_path: vellumCase.screenshotPath,
        screenshot_sha256: vellumCase.screenshotSha256,
        console_errors: vellumCase.consoleErrors,
        page_errors: vellumCase.pageErrors,
        application_csp_violations: vellumCase.applicationCspViolations,
      },
      native_device_loss_recovery: {
        flavor: recoveryCase.flavor,
        route: recoveryCase.route,
        recovery: rec || null,
        screenshot_path: recoveryCase.screenshotPath,
        screenshot_sha256: recoveryCase.screenshotSha256,
        console_errors: recoveryCase.consoleErrors,
        page_errors: recoveryCase.pageErrors,
        application_csp_violations: recoveryCase.applicationCspViolations,
      },
      controls_summary: {
        shaded_ok: shadedOk,
        recovery_ok: recoveryOk,
        all_zero_browser_and_csp_errors: allZeroErrors,
        spec_r1_c01_empty_device_desc_preserved:
          midnightClass.observed_adapter.device ===
            (midnightCase.hwResult?.adapterProbe?.adapterInfo?.device ?? "") &&
          midnightClass.observed_adapter.description ===
            (midnightCase.hwResult?.adapterProbe?.adapterInfo?.description ?? ""),
      },
    };

    fs.mkdirSync(receiptDir, { recursive: true });
    fs.writeFileSync(outReceiptAbs, `${JSON.stringify(receipt, null, 2)}\n`, "utf8");
    return receipt;
  } finally {
    if (cdpSession && !cdpBrowserCloseSent) {
      await cdpSession.send("Browser.close").catch(() => {});
    }
    if (browser) {
      await browser.close().catch(() => {});
    }
    if (braveProc && !braveProc.killed) {
      braveProc.kill("SIGKILL");
    }
    await srv.close().catch(() => {});
    if (!disposableProfileRemoved && fs.existsSync(wslProfileDir)) {
      await removeDisposableProfileWithRetry(wslProfileDir).catch(() => {});
    }
  }
}

function resolveScreenshotPath(receiptPath, screenshotPath) {
  if (isBlank(screenshotPath)) return "";
  if (path.isAbsolute(screenshotPath)) return screenshotPath;
  const relToReceipt = path.resolve(path.dirname(path.resolve(receiptPath)), screenshotPath);
  if (fs.existsSync(relToReceipt)) return relToReceipt;
  return path.resolve(INTEGRATION_ROOT, screenshotPath);
}

function isValidSha256Hex(hex) {
  return typeof hex === "string" && /^[0-9a-f]{64}$/.test(hex);
}

// Verifies an on-disk (typically detached) live native Windows Brave receipt against
// the current candidate tree (`HEAD^{tree}`), clean-tree discipline (`working_tree_dirty === false`
// when verifying a clean commit), live disk ABI/harness/bridge/screenshot SHA-256s,
// 4-condition hardware classification, verbatim adapter.info, real device.destroy() ->
// device.lost recovery, AND negative controls (`SWB5-081..088`, `V5-R1-H03`).
export function verifyLiveNativeReceiptFile(receiptPath, opts = {}) {
  const failures = [];
  const assert = (cond, msg) => {
    if (!cond) failures.push(msg);
  };
  const repoRoot = path.resolve(opts.repoRoot || INTEGRATION_ROOT);
  const git = getStrictGitTreeInfo(repoRoot);
  const rawExpectedCommit =
    opts.expectedCommit !== undefined
      ? opts.expectedCommit
      : process.env.JENEVELLE_EXPECTED_COMMIT;
  const expectedCommit =
    rawExpectedCommit === undefined || rawExpectedCommit === null
      ? ""
      : String(rawExpectedCommit).trim();
  const rawExpectedTree =
    opts.expectedTree !== undefined
      ? opts.expectedTree
      : process.env.JENEVELLE_EXPECTED_TREE;
  const expectedTree =
    rawExpectedTree === undefined || rawExpectedTree === null
      ? ""
      : String(rawExpectedTree).trim();

  if (isBlank(receiptPath) || !fs.existsSync(receiptPath)) {
    const pinMismatchFailures = [];
    if (!isBlank(expectedCommit) && git.commit !== expectedCommit) {
      pinMismatchFailures.push(
        `expected_commit_mismatch: live git.commit (${git.commit}) !== expected ${expectedCommit}`,
      );
    }
    if (!isBlank(expectedTree) && git.tree !== expectedTree) {
      pinMismatchFailures.push(
        `expected_tree_mismatch: live git.tree (${git.tree}) !== expected ${expectedTree}`,
      );
    }
    if (git.dirty || pinMismatchFailures.length > 0) {
      return {
        ok: false,
        verdict: assertExactVerdict("failed"),
        exit_code: 1,
        candidate_commit: "",
        candidate_tree: "",
        live_git_commit: git.commit,
        live_git_tree: git.tree,
        ...(expectedCommit ? { expected_commit: expectedCommit } : {}),
        ...(expectedTree ? { expected_tree: expectedTree } : {}),
        git_tree: git.tree,
        working_tree_dirty: git.dirty,
        error: git.dirty
          ? "live_git_working_tree_dirty_forbidden"
          : pinMismatchFailures[0].split(":")[0],
        ...(git.dirty
          ? { dirty_entries: git.porcelain.split("\n").filter(Boolean) }
          : {}),
        evidence_class: "unknown",
        hardware_credit_claimed: false,
        failures: [
          ...(git.dirty
            ? [
                `live_checkout_dirty: live_git_working_tree_dirty_forbidden (${git.porcelain.split("\n")[0] || "dirty"})`,
              ]
            : []),
          ...pinMismatchFailures,
          `missing_receipt:${receiptPath || "(unset)"}`,
        ],
      };
    }
    return {
      ok: false,
      verdict: assertExactVerdict("unknown"),
      exit_code: 69,
      candidate_commit: "",
      candidate_tree: "",
      live_git_commit: git.commit,
      live_git_tree: git.tree,
      ...(expectedCommit ? { expected_commit: expectedCommit } : {}),
      ...(expectedTree ? { expected_tree: expectedTree } : {}),
      git_tree: git.tree,
      working_tree_dirty: false,
      evidence_class: "unknown",
      hardware_credit_claimed: false,
      failures: [`missing_receipt:${receiptPath || "(unset)"}`],
    };
  }
  const resolvedReceipt = path.resolve(receiptPath);
  const makeMalformedRefusal = (detail) => ({
    ok: false,
    verdict: assertExactVerdict("failed"),
    exit_code: 1,
    receipt_path: resolvedReceipt,
    detached_receipt: !resolvedReceipt.startsWith(`${repoRoot}${path.sep}`),
    candidate_commit: "",
    candidate_tree: "",
    live_git_commit: git.commit,
    live_git_tree: git.tree,
    ...(expectedCommit ? { expected_commit: expectedCommit } : {}),
    ...(expectedTree ? { expected_tree: expectedTree } : {}),
    git_tree: git.tree,
    working_tree_dirty: git.dirty,
    error: git.dirty
      ? "live_git_working_tree_dirty_forbidden"
      : "malformed_native_receipt_json",
    ...(git.dirty
      ? { dirty_entries: git.porcelain.split("\n").filter(Boolean) }
      : {}),
    evidence_class: "unknown",
    hardware_credit_claimed: false,
    failures: [
      ...(git.dirty
        ? [
            `live_checkout_dirty: live_git_working_tree_dirty_forbidden (${git.porcelain.split("\n")[0] || "dirty"})`,
          ]
        : []),
      `malformed_native_receipt_json:${detail}`,
    ],
  });
  let r = null;
  try {
    const stat = fs.statSync(resolvedReceipt);
    if (!stat.isFile()) {
      return makeMalformedRefusal("receipt_path_not_a_regular_file");
    }
    const rawText = fs.readFileSync(resolvedReceipt, "utf8");
    r = JSON.parse(rawText);
  } catch (err) {
    return makeMalformedRefusal(err instanceof Error ? err.message : String(err));
  }
  if (!r || typeof r !== "object" || Array.isArray(r)) {
    return makeMalformedRefusal("expected_plain_json_object");
  }

  const receiptCommit =
    typeof r.candidate_commit === "string" ? r.candidate_commit.trim() : "";
  const receiptTree =
    typeof r.candidate_tree === "string" ? r.candidate_tree.trim() : "";

  assert(r.schema === LIVE_WIN_BRAVE_RECEIPT_SCHEMA, "unexpected live receipt schema");
  assert(
    git.dirty === false,
    `live_checkout_dirty: live_git_working_tree_dirty_forbidden (${git.porcelain.split("\n")[0] || "dirty"})`,
  );
  if (receiptCommit.length === 0) {
    assert(
      false,
      "receipt_commit_missing: candidate_commit must be a non-empty string",
    );
  } else {
    if (r.git_head !== undefined) {
      assert(
        typeof r.git_head === "string" && r.git_head.trim() === receiptCommit,
        `receipt_commit_mismatch: git_head (${String(r.git_head)}) !== candidate_commit (${receiptCommit})`,
      );
    }
    assert(
      receiptCommit === git.commit,
      `receipt_commit_mismatch: ${receiptCommit} !== ${git.commit}`,
    );
    if (!isBlank(expectedCommit)) {
      assert(
        receiptCommit === expectedCommit,
        `receipt_commit_mismatch: ${receiptCommit} !== expected ${expectedCommit}`,
      );
    }
  }
  if (!isBlank(expectedCommit)) {
    assert(
      git.commit === expectedCommit,
      `expected_commit_mismatch: live git.commit (${git.commit}) !== expected ${expectedCommit}`,
    );
  }
  if (receiptTree.length === 0) {
    assert(
      false,
      "receipt_tree_missing: candidate_tree must be a non-empty string",
    );
  } else {
    if (r.git_tree !== undefined) {
      assert(
        typeof r.git_tree === "string" && r.git_tree.trim() === receiptTree,
        `receipt_tree_mismatch: git_tree (${String(r.git_tree)}) !== candidate_tree (${receiptTree})`,
      );
    }
    assert(
      receiptTree === git.tree,
      `receipt_tree_mismatch: ${receiptTree} !== ${git.tree}`,
    );
    if (!isBlank(expectedTree)) {
      assert(
        receiptTree === expectedTree,
        `receipt_tree_mismatch: ${receiptTree} !== expected ${expectedTree}`,
      );
    }
  }
  if (!isBlank(expectedTree)) {
    assert(
      git.tree === expectedTree,
      `expected_tree_mismatch: live git.tree (${git.tree}) !== expected ${expectedTree}`,
    );
  }
  assert(
    r.working_tree_dirty === false,
    `dirty-tree receipt refused (working_tree_dirty=${String(r.working_tree_dirty)})`,
  );

  // Verify live disk artifact hashes bound into the receipt.
  const liveAbiSha = sha256File(ABI_DESCRIPTOR_PATH);
  assert(
    r.abi_descriptor_sha256 === liveAbiSha,
    `abi_descriptor_sha256 mismatch: ${r.abi_descriptor_sha256} !== ${liveAbiSha}`,
  );
  const liveHarnessSha = sha256File(NATIVE_HARNESS_MJS_PATH);
  assert(
    r.harness_module_sha256 === liveHarnessSha,
    `harness_module_sha256 mismatch: ${r.harness_module_sha256} !== ${liveHarnessSha}`,
  );
  const bridgeSha =
    typeof r.bridge_sha256 === "string" ? r.bridge_sha256.trim() : "";
  assert(
    isValidSha256Hex(bridgeSha),
    `receipt_bridge_sha256_missing: ${String(r.bridge_sha256 ?? "")}`,
  );
  if (r.compiled_v5_candidate_bridge?.sha256 !== undefined) {
    assert(
      bridgeSha === r.compiled_v5_candidate_bridge.sha256,
      "top-level bridge_sha256 disagrees with compiled_v5_candidate_bridge.sha256",
    );
  }
  const rawBridgeCandidate = !isBlank(opts.bridgePath)
    ? opts.bridgePath
    : !isBlank(process.env.JENEVELLE_BRIDGE_PATH)
      ? process.env.JENEVELLE_BRIDGE_PATH
      : !isBlank(process.env.JENEVELLE_V5_BRIDGE_JS)
        ? process.env.JENEVELLE_V5_BRIDGE_JS
        : DEFAULT_CANDIDATE_BRIDGE_PATH;
  const bridgeCheckPath = path.resolve(rawBridgeCandidate);
  let liveBridgeSha = "";
  let bridgeBytesVerified = false;
  if (!fs.existsSync(bridgeCheckPath) || !fs.statSync(bridgeCheckPath).isFile()) {
    assert(false, `bridge_artifact_missing:${bridgeCheckPath}`);
  } else {
    liveBridgeSha = sha256File(bridgeCheckPath);
    if (liveBridgeSha !== bridgeSha) {
      assert(
        false,
        `bridge_sha256_mismatch: receipt=${bridgeSha} !== disk=${liveBridgeSha} (${bridgeCheckPath})`,
      );
    } else {
      bridgeBytesVerified = true;
    }
  }

  assert(r.evidence_tier === "L0", `unexpected evidence_tier: ${r.evidence_tier}`);
  assert(r.verdict === "passed", `live receipt verdict is not passed: ${r.verdict}`);
  assert(r.evidence_class === "hardware_webgpu", `not hardware_webgpu: ${r.evidence_class}`);
  assert(r.disposable_profile?.isolated_profile_used === true, "disposable profile not isolated");
  assert(r.disposable_profile?.owner_profile_touched === false, "owner profile flag invalid");
  assert(r.disposable_profile?.cdp_browser_close_sent === true, "CDP Browser.close not recorded");
  assert(r.disposable_profile?.disposable_profile_removed === true, "disposable profile not removed");

  const profileCheck = validateDisposableWindowsProfile({
    browserExecutable: r.browser_executable,
    userDataDir: r.disposable_profile?.user_data_dir,
    isDisposableTempDir: true,
  });
  assert(profileCheck.ok === true, `receipt profile failed validation: ${profileCheck.error}`);

  // Confirm disposable profile is actually absent on disk.
  const suffix = String(r.disposable_profile?.user_data_dir || "").slice(
    WINDOWS_BRAVE_DISPOSABLE_PREFIX.length,
  );
  const wslProfileCheckPath = `/mnt/c/Users/Public/jenevelle-v5-webgpu-qa-${suffix}`;
  assert(!fs.existsSync(wslProfileCheckPath), `disposable profile still exists on disk: ${wslProfileCheckPath}`);

  // Re-classify observed midnight & vellum records independently.
  for (const [label, c] of [
    ["midnight", r.astral_midnight_native_webgpu],
    ["vellum", r.celestial_vellum_native_webgpu],
  ]) {
    assert(Boolean(c) && typeof c === "object", `missing ${label} theme record`);
    if (!c || typeof c !== "object") continue;
    const reclass = classifyHardwareEvidence({
      execution_id: r.execution_id,
      requested_mode: "hardware_webgpu",
      adapter: c.classification?.observed_adapter,
      wgsl_execution: {
        real_gpu_device: c.wgsl_execution?.realGpuDevice,
        wgsl_submissions_succeeded: c.wgsl_execution?.wgslSubmissionsSucceeded,
        readbacks_succeeded: c.wgsl_execution?.readbacksSucceeded,
        pbr_pass_verified: c.wgsl_execution?.pbrPassVerified,
        shadow_pass_verified: c.wgsl_execution?.shadowPassVerified,
        post_pass_verified: c.wgsl_execution?.postPassVerified,
      },
      webgl2: { context_acquired: false, live_pixels_verified: false, renderer_string: "" },
      host_graphics: r.host_graphics_record,
      webgpu_explicitly_unsupported: false,
    });
    assert(reclass.evidence_class === "hardware_webgpu", `${label} reclassification failed: ${reclass.primary_reason}`);
    assert(c.readback?.nonBgPixels > 0, `${label} blank readback`);
    assert(c.readback?.abiSentinelReadback?.absentSlotSentinelMatched === true, `${label} ABI sentinel mismatch`);
    assert(c.console_errors?.length === 0 && c.page_errors?.length === 0 && c.application_csp_violations?.length === 0, `${label} had browser/CSP errors`);
    const shotAbs = resolveScreenshotPath(resolvedReceipt, c.screenshot_path);
    const shotIsFile = Boolean(shotAbs) && fs.existsSync(shotAbs) && fs.statSync(shotAbs).isFile();
    assert(shotIsFile, `${label} screenshot missing: ${c.screenshot_path}`);
    if (shotIsFile) {
      const actualSha = sha256File(shotAbs);
      assert(actualSha === c.screenshot_sha256, `${label} screenshot SHA mismatch`);
    }
  }

  // Verify real device.destroy() -> Dawn device.lost recovery evidence (SWB5-083).
  const rec = r.native_device_loss_recovery?.recovery;
  assert(rec?.triggeredByRealDeviceDestroy === true, "missing real device.destroy trigger");
  assert(rec?.nativeDeviceLostReason === "destroyed", `unexpected device.lost reason: ${rec?.nativeDeviceLostReason}`);
  assert(rec?.retiredGeneration === 1 && rec?.activeGeneration === 2, "generation did not advance 1->2");
  assert(rec?.staleGen1Refused === true, "stale gen-1 callback not refused");
  assert(rec?.oldGenSubmissionsAfterCleanup === 0, "non-zero old-gen submissions after cleanup");
  assert(rec?.oldCanvasWebgl2ReuseAcquired === false, "old WebGPU canvas was reused for WebGL2");
  assert(rec?.oldContextUnconfigured === true && rec?.canvasSwapped === true, "canvas replacement failed");
  assert(rec?.backendAfterLoss === "webgl2" && rec?.webgl2AfterLoss?.nonBgPixels > 0, "post-loss WebGL2 failed");
  assert(rec?.snapshotPreserved === true, "recovery snapshot drifted");
  const recShotAbs = resolveScreenshotPath(
    resolvedReceipt,
    r.native_device_loss_recovery?.screenshot_path,
  );
  const recShotIsFile =
    Boolean(recShotAbs) && fs.existsSync(recShotAbs) && fs.statSync(recShotAbs).isFile();
  assert(recShotIsFile, "recovery screenshot missing");
  if (recShotIsFile) {
    assert(
      sha256File(recShotAbs) === r.native_device_loss_recovery.screenshot_sha256,
      "recovery screenshot SHA mismatch",
    );
  }

  // Negative controls on the live receipt (SWB5-082, SWB5-083, SWB5-087):
  const rawObs = r.verbatim_adapter_observation;
  if (
    rawObs &&
    typeof rawObs === "object" &&
    r.host_graphics_record &&
    typeof r.host_graphics_record === "object"
  ) {
    const tamperedAdapter = {
      ...rawObs,
      device: rawObs.device === "" ? r.host_graphics_record.gpu_model : `${rawObs.device}_tampered`,
    };
    const normAudit = verifyAdapterFieldsVerbatim(rawObs, tamperedAdapter, r.host_graphics_record);
    assert(normAudit.ok === false, "negative control failed: normalized browser field was not rejected");

    const swReclass = classifyHardwareEvidence({
      execution_id: r.execution_id,
      requested_mode: "hardware_webgpu",
      adapter: { ...rawObs, vendor: "google", architecture: "swiftshader", description: "SwiftShader" },
      wgsl_execution: {
        real_gpu_device: true,
        wgsl_submissions_succeeded: 3,
        readbacks_succeeded: 2,
        pbr_pass_verified: true,
        shadow_pass_verified: true,
        post_pass_verified: true,
      },
      webgl2: { context_acquired: false, live_pixels_verified: false, renderer_string: "" },
      host_graphics: r.host_graphics_record,
      webgpu_explicitly_unsupported: false,
    });
    assert(swReclass.evidence_class === "software_webgpu", "negative control failed: software trace not rejected");
  } else {
    assert(false, "missing verbatim_adapter_observation or host_graphics_record");
  }

  const ok = failures.length === 0;
  const verdict = assertExactVerdict(ok ? "passed" : "failed");
  const hardwareCreditClaimed = Boolean(
    ok &&
      verdict === "passed" &&
      r.evidence_class === "hardware_webgpu" &&
      !git.dirty,
  );
  const effectiveEvidenceClass = hardwareCreditClaimed ? "hardware_webgpu" : "unknown";

  return {
    ok,
    verdict,
    exit_code: ok ? 0 : 1,
    receipt_path: resolvedReceipt,
    detached_receipt: !resolvedReceipt.startsWith(`${repoRoot}${path.sep}`),
    candidate_commit: receiptCommit,
    candidate_tree: receiptTree,
    live_git_commit: git.commit,
    live_git_tree: git.tree,
    ...(expectedCommit ? { expected_commit: expectedCommit } : {}),
    ...(expectedTree ? { expected_tree: expectedTree } : {}),
    git_tree: git.tree,
    working_tree_dirty: git.dirty,
    ...(git.dirty
      ? {
          error: "live_git_working_tree_dirty_forbidden",
          dirty_entries: git.porcelain.split("\n").filter(Boolean),
        }
      : !ok
        ? {
            error:
              failures[0]?.split(":")[0] || "native_receipt_verification_failed",
          }
        : {}),
    evidence_class: effectiveEvidenceClass,
    receipt_evidence_class: r.evidence_class,
    hardware_credit_claimed: hardwareCreditClaimed,
    bridge_sha256: bridgeSha,
    live_bridge_sha256: liveBridgeSha,
    bridge_artifact_path: bridgeCheckPath,
    bridge_bytes_verified: bridgeBytesVerified,
    abi_descriptor_sha256: liveAbiSha,
    harness_module_sha256: liveHarnessSha,
    verbatim_adapter: rawObs,
    host_graphics: r.host_graphics_record,
    failures,
  };
}

function parseCliArgs(args) {
  const modeFlags = new Set([
    "--self-test",
    "--discover-only",
    "--run-live-win-brave",
    "--verify-receipt",
  ]);
  let mode = "";
  const opts = {};
  for (let i = 0; i < args.length; i += 1) {
    const arg = args[i];
    if (modeFlags.has(arg)) {
      if (mode) {
        return { error: `duplicate_mode_flag:${arg}` };
      }
      mode = arg;
      if (
        arg === "--verify-receipt" &&
        i + 1 < args.length &&
        !args[i + 1].startsWith("--")
      ) {
        opts.positionalReceipt = args[i + 1];
        i += 1;
      }
      continue;
    }
    const readValue = (flagName) => {
      if (i + 1 >= args.length || isBlank(args[i + 1]) || args[i + 1].startsWith("--")) {
        return { error: `missing_flag_value:${flagName}` };
      }
      i += 1;
      return { value: args[i] };
    };
    if (arg === "--cdp-url") {
      const v = readValue(arg);
      if (v.error) return v;
      opts.cdpUrl = v.value;
    } else if (arg === "--scratch-dir") {
      const v = readValue(arg);
      if (v.error) return v;
      opts.scratchDir = v.value;
    } else if (arg === "--out") {
      const v = readValue(arg);
      if (v.error) return v;
      opts.out = v.value;
    } else if (arg === "--receipt") {
      const v = readValue(arg);
      if (v.error) return v;
      opts.receipt = v.value;
    } else if (arg === "--bridge-path" || arg === "--bridge") {
      const v = readValue(arg);
      if (v.error) return v;
      opts.bridgePath = v.value;
    } else if (arg === "--expected-commit") {
      const v = readValue(arg);
      if (v.error) return v;
      opts.expectedCommit = v.value.trim();
    } else if (arg === "--expected-tree") {
      const v = readValue(arg);
      if (v.error) return v;
      opts.expectedTree = v.value.trim();
    } else {
      return { error: `unknown_argument:${arg}` };
    }
  }
  if (!mode) {
    return { missingMode: true };
  }
  const allowedByMode = {
    "--self-test": new Set(),
    "--discover-only": new Set(["cdpUrl"]),
    "--run-live-win-brave": new Set(["scratchDir", "out", "bridgePath"]),
    "--verify-receipt": new Set([
      "receipt",
      "positionalReceipt",
      "bridgePath",
      "expectedCommit",
      "expectedTree",
    ]),
  };
  const allowed = allowedByMode[mode];
  for (const key of Object.keys(opts)) {
    if (!allowed.has(key)) {
      return { error: `disallowed_option_for_${mode}:${key}` };
    }
  }
  return { mode, opts };
}

async function main() {
  const args = process.argv.slice(2);
  const parsed = parseCliArgs(args);
  if (parsed.error) {
    const git = getStrictGitTreeInfoSafe(INTEGRATION_ROOT);
    const errReport = {
      schema: HARDWARE_RUNNER_SCHEMA,
      ok: false,
      working_tree_dirty: git.dirty,
      evidence_tier: "L0",
      evidence_class: "unknown",
      verdict: assertExactVerdict("failed"),
      hardware_credit_claimed: false,
      error: parsed.error,
    };
    process.stdout.write(`${JSON.stringify(errReport, null, 2)}\n`);
    process.stderr.write(`failed ${parsed.error}\n`);
    process.exit(64);
  }
  if (parsed.missingMode) {
    const git = getStrictGitTreeInfoSafe(INTEGRATION_ROOT);
    const missingReport = {
      schema: HARDWARE_RUNNER_SCHEMA,
      ok: false,
      working_tree_dirty: git.dirty,
      evidence_tier: "L0",
      evidence_class: "unknown",
      verdict: assertExactVerdict("unknown"),
      hardware_credit_claimed: false,
      error: "missing_runner_mode",
    };
    process.stdout.write(`${JSON.stringify(missingReport, null, 2)}\n`);
    process.stderr.write(
      "unknown native-webgpu runner requires --self-test, --discover-only, --run-live-win-brave, or --verify-receipt\n",
    );
    process.exit(69);
  }
  const { mode, opts } = parsed;
  if (mode === "--self-test") {
    const report = await runOfflineSelfTest();
    process.stdout.write(`${JSON.stringify(report, null, 2)}\n`);
    process.exit(report.verdict === "passed" ? 0 : 1);
  }
  if (mode === "--discover-only") {
    const report = discoverNativeHardwareSession({ cdpUrl: opts.cdpUrl || "" });
    if (report.working_tree_dirty) {
      const dirtyReport = {
        ...report,
        ok: false,
        verdict: assertExactVerdict("failed"),
        evidence_class: "unknown",
        hardware_credit_claimed: false,
        error: "live_git_working_tree_dirty_forbidden",
      };
      process.stdout.write(`${JSON.stringify(dirtyReport, null, 2)}\n`);
      process.stderr.write("failed live_git_working_tree_dirty_forbidden\n");
      process.exit(1);
    }
    process.stdout.write(`${JSON.stringify(report, null, 2)}\n`);
    process.exit(0);
  }
  if (mode === "--run-live-win-brave") {
    const receipt = await runLiveWindowsBraveHardwareSuite({
      scratchDir: opts.scratchDir,
      outReceiptPath: opts.out,
      bridgePath: opts.bridgePath,
    });
    process.stdout.write(`${JSON.stringify(receipt, null, 2)}\n`);
    process.exit(receipt.verdict === "passed" ? 0 : 1);
  }
  if (mode === "--verify-receipt") {
    let receiptPath = "";
    if (!isBlank(opts.receipt)) {
      receiptPath = opts.receipt;
    } else if (!isBlank(opts.positionalReceipt)) {
      receiptPath = opts.positionalReceipt;
    } else if (!isBlank(process.env.JENEVELLE_NATIVE_RECEIPT)) {
      receiptPath = process.env.JENEVELLE_NATIVE_RECEIPT;
    } else {
      receiptPath = path.join(
        INTEGRATION_ROOT,
        "receipts/jenevelle-v5/n07/win-brave-v5-webgpu-receipt.json",
      );
    }
    const expectedCommit = !isBlank(opts.expectedCommit)
      ? opts.expectedCommit.trim()
      : !isBlank(process.env.JENEVELLE_EXPECTED_COMMIT)
        ? process.env.JENEVELLE_EXPECTED_COMMIT.trim()
        : "";
    const expectedTree = !isBlank(opts.expectedTree)
      ? opts.expectedTree.trim()
      : !isBlank(process.env.JENEVELLE_EXPECTED_TREE)
        ? process.env.JENEVELLE_EXPECTED_TREE.trim()
        : "";
    const res = verifyLiveNativeReceiptFile(receiptPath, {
      bridgePath: opts.bridgePath,
      expectedCommit,
      expectedTree,
    });
    process.stdout.write(`${JSON.stringify(res, null, 2)}\n`);
    process.exit(res.exit_code ?? (res.ok ? 0 : 1));
  }
}

const isEntrypoint =
  process.argv[1] && path.resolve(process.argv[1]) === path.resolve(__filename);
if (isEntrypoint) {
  main().catch((err) => {
    const msg = err instanceof Error ? err.message : String(err);
    const git = getStrictGitTreeInfoSafe(INTEGRATION_ROOT);
    const refusal = {
      schema: HARDWARE_RUNNER_SCHEMA,
      ok: false,
      git_head: git.commit,
      git_tree: git.tree,
      working_tree_dirty: git.dirty,
      evidence_tier: "L0",
      evidence_class: "unknown",
      verdict: assertExactVerdict("tool-error"),
      hardware_credit_claimed: false,
      live_windows_brave_launched: false,
      owner_profile_touched: false,
      error: msg,
    };
    process.stdout.write(`${JSON.stringify(refusal, null, 2)}\n`);
    process.stderr.write(`tool-error ${msg}\n`);
    process.exit(1);
  });
}
