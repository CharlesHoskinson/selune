#!/usr/bin/env node
// Unit & Negative-Control Test Suite for Cell C08 (`SFC-011`, `SFC-030`, `SFC-021`).
//
// Verifies:
//   - SFC-011: Exact Chromium runtime build lock, executable/process/image SHA-256
//     pinning, DedicatedWorkerGlobalScope enforcement, release-security-owner
//     refresh policy, and strict `unmeasured` classification with ZERO prior-build
//     timing inheritance on any version or binary mismatch.
//   - SFC-030: Stepped target-injected leak-calibration ladder, monotonic
//     `minimumDetectableEffect` computation, exact sample-count matching, and strict
//     rejection when a gross control passes while the minimal-leak control survives.
//   - SFC-021: Loud rejection of any L0 upgrade, constant-time promotion claim, or
//     closure/upgrade/narrowing attempt targeting permanent NonUpgradableEvidence rows
//     (`WasmSign030/047/048/049`, `JasminSf023/024`, `A1-A5`, `InstA1-InstA5`).

import assert from "node:assert/strict";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

import {
  NON_UPGRADABLE_BOUNDARIES,
  SigningProfile,
  WASM_ARTIFACT_KIND,
  WASM_BYTE_LENGTH,
  WASM_SHA256,
  WORKER_ASSET_BUNDLE_SHA256,
  WORKER_ASSET_BUNDLE_TAG,
  WORKER_CLOSURE_ASSETS,
} from "../index.mjs";
import { computeWorkerAssetBundleSha256, getStaticAssetSha256 } from "../server/signer_server.mjs";
import {
  DEFAULT_CHROMIUM_LOCK_PATH,
  PINNED_SCOPED_TIMING_POLICY,
  PREREGISTERED_CALIBRATION_LADDER,
  REQUIRED_PERMANENT_OPEN_BOUNDARIES_PRESERVED,
  computeImageManifestDigest,
  computeRawAndCroppedStats,
  evaluateCalibrationLadder,
  loadChromiumRuntimeLock,
  sha256File,
  validateChromiumRuntimeLock,
  validateScopedTimingReceipt,
  welchTTest,
} from "./scoped_timing.mjs";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const PKG_ROOT = path.resolve(__dirname, "..");
const REPO_ROOT = path.resolve(PKG_ROOT, "../..");
const LIVE_V040_RECEIPT_PATH = path.join(REPO_ROOT, "receipts/wasm-sign051-timing-v040.json");

let passed = 0;
let failed = 0;

function test(name, fn) {
  try {
    fn();
    passed += 1;
    console.log(`  [PASS] ${name}`);
  } catch (err) {
    failed += 1;
    console.error(`  [FAIL] ${name}`);
    console.error(`         ${err?.stack ?? err}`);
  }
}

function cloneJson(obj) {
  return JSON.parse(JSON.stringify(obj));
}

function makeSyntheticSamples(n, baseNs, deltaNs) {
  const a = [];
  const b = [];
  for (let i = 0; i < n; i += 1) {
    // Deterministic small symmetric ripple (~±600 ns) so variance is finite and non-zero
    const jitterA = ((i % 7) - 3) * 200;
    const jitterB = (((i + 2) % 7) - 3) * 200;
    a.push(baseNs + jitterA);
    b.push(baseNs + deltaNs + jitterB);
  }
  return { a, b };
}

function makeFixtureBundle() {
  const lock = loadChromiumRuntimeLock(DEFAULT_CHROMIUM_LOCK_PATH);
  const lockDigest = sha256File(DEFAULT_CHROMIUM_LOCK_PATH);
  const measuredWorkerFile = path.join(PKG_ROOT, PINNED_SCOPED_TIMING_POLICY.requiredMeasuredWorkerPath);
  const measuredWorkerDigest = sha256File(measuredWorkerFile);
  const signingWorkerSha256 = getStaticAssetSha256(path.join(PKG_ROOT, "src/signing_worker.mjs"));
  const p256EnrollmentWorkerSha256 = getStaticAssetSha256(path.join(PKG_ROOT, "src/p256_enrollment_worker.mjs"));
  const signingCoreSha256 = getStaticAssetSha256(path.join(PKG_ROOT, "src/signing_core.mjs"));
  const liveBundleSha256 = computeWorkerAssetBundleSha256();

  const expected = {
    wasmSha256: WASM_SHA256,
    workerClosureSha256: liveBundleSha256,
    workerClosureTag: WORKER_ASSET_BUNDLE_TAG,
    signingWorkerSha256,
    p256EnrollmentWorkerSha256,
    measuredWorkerPath: PINNED_SCOPED_TIMING_POLICY.requiredMeasuredWorkerPath,
    measuredWorkerSha256: measuredWorkerDigest.sha256,
    measuredWorkerByteLength: measuredWorkerDigest.byteLength,
    chromiumRuntimeLock: lock,
    chromiumRuntimeLockSha256: lockDigest.sha256,
  };

  const makeTargetAndLadder = (n, timerSource, minTickNs) => {
    const tPair = makeSyntheticSamples(n, 290000, 100);
    const tStats = computeRawAndCroppedStats(tPair.a, tPair.b);
    const targetObservation = {
      withinThresholdRaw: tStats.raw.absT < 4.5,
      withinThresholdCropped: tStats.cropped.absT < 4.5,
      withinThreshold: tStats.cropped.absT < 4.5,
      withinThresholdAtObservedSampleSize: tStats.cropped.absT < 4.5,
      ...tStats,
      nA: tStats.raw.nA,
      nB: tStats.raw.nB,
      welchT: tStats.raw.welchT,
      absT: tStats.raw.absT,
    };

    const deltasByUnits = {
      2: 100,
      4: 250,
      8: 400,
      16: 4200,
      32: 9500,
      64: 22000,
      128: 48000,
    };
    const rungSamplesByUnits = {};
    for (const spec of PREREGISTERED_CALIBRATION_LADDER) {
      rungSamplesByUnits[spec.workUnitsPerSetBit] = makeSyntheticSamples(
        n,
        290000,
        deltasByUnits[spec.workUnitsPerSetBit]
      );
    }
    const calibrationLadder = evaluateCalibrationLadder({
      rungSamplesByUnits,
      targetObservation,
      timerSource,
      measuredTimerMinStep_ns: minTickNs,
    });
    return { targetObservation, calibrationLadder };
  };

  const makeGrossControl = (n) => {
    const pair = makeSyntheticSamples(n, 800, 65000);
    const stats = computeRawAndCroppedStats(pair.a, pair.b);
    return {
      description: "Synthetic gross positive control",
      detected: true,
      ...stats,
      nA: stats.raw.nA,
      nB: stats.raw.nB,
      welchT: stats.raw.welchT,
      absT: stats.raw.absT,
    };
  };

  const nodeData = makeTargetAndLadder(120, PINNED_SCOPED_TIMING_POLICY.requiredNodeTimerSource, 40);
  const browserData = makeTargetAndLadder(100, PINNED_SCOPED_TIMING_POLICY.requiredBrowserTimerSource, 5000);
  const nodeGross = makeGrossControl(400);
  const browserGross = makeGrossControl(200);

  const receipt = {
    schema: "selune.wasm_signer.scoped_timing_receipt.v3",
    obligation: "WASM-SIGN-051",
    requirements: ["SFC-011", "SFC-030", "SFC-021"],
    closureTarget: "openspec/changes/selune-wasm-signing/obligations.mars / WasmSign051ScopedBrowserTiming",
    evidenceLevel: "L0",
    promotesToConstantTimeProof: false,
    constantTimeClaimDisallowedReason:
      "Empirical browser/Wasm Welch t-test timing telemetry is L0 empirical evidence and cannot establish constant-time execution.",
    generatedAt: "2026-12-03T06:15:00.000Z",
    chromiumRuntimeLockRef: {
      path: "bindings/wasm-signer/chromium-runtime-lock.json",
      schema: lock.schema,
      sha256: lockDigest.sha256,
      pinnedChromiumVersion: lock.chromium.chromiumVersion,
      pinnedExecutableSha256: lock.chromium.executableSha256,
      pinnedImageManifestSha256: lock.chromium.imageManifestSha256,
      admissionAuthority: lock.admissionAuthority,
    },
    artifact: {
      artifactKind: WASM_ARTIFACT_KIND,
      wasmSha256: WASM_SHA256,
      wasmByteLength: WASM_BYTE_LENGTH,
      abiContract: "selune-wasm-signer-abi-v1",
    },
    workerIdentity: {
      workerClosureAssetCount: WORKER_CLOSURE_ASSETS.length,
      workerClosureSha256: liveBundleSha256,
      workerClosureTag: WORKER_ASSET_BUNDLE_TAG,
      signingWorkerSha256,
      p256EnrollmentWorkerSha256,
      signingCoreSha256,
      measuredWorkerPath: PINNED_SCOPED_TIMING_POLICY.requiredMeasuredWorkerPath,
      measuredWorkerSha256: measuredWorkerDigest.sha256,
      measuredWorkerByteLength: measuredWorkerDigest.byteLength,
      closureComplete: true,
    },
    runtime: {
      node: process.version,
      v8: process.versions.v8,
      platform: "linux",
      arch: "arm64",
      cpuModel: "test-cpu",
    },
    workload: {
      profile: SigningProfile.Secp256k1Cip49Digest,
      classA: "low_hamming_weight_scalar_0x01",
      classB: "high_hamming_weight_scalar_0x7fff...ffff",
      interleavedSampling: true,
    },
    samplingPolicy: {
      welchTThreshold: 4.5,
      cropPercentileRange: [5, 95],
      rawTargetSamplesPerClass: nodeData.targetObservation.rawCountPerClass,
      croppedTargetSamplesPerClass: nodeData.targetObservation.croppedCountPerClass,
      rawControlSamplesPerClass: nodeGross.rawCountPerClass,
      croppedControlSamplesPerClass: nodeGross.croppedCountPerClass,
      browserRawTargetSamplesPerClass: browserData.targetObservation.rawCountPerClass,
      browserCroppedTargetSamplesPerClass: browserData.targetObservation.croppedCountPerClass,
      browserRawControlSamplesPerClass: browserGross.rawCountPerClass,
      browserCroppedControlSamplesPerClass: browserGross.croppedCountPerClass,
    },
    leakyControl: nodeGross,
    targetObservation: nodeData.targetObservation,
    calibrationLadder: nodeData.calibrationLadder,
    browserProfile: {
      executed: true,
      browser: "chromium",
      platform: lock.hostPlatform.platform,
      arch: lock.hostPlatform.arch,
      chromiumVersion: lock.chromium.chromiumVersion,
      chromiumProduct: lock.chromium.chromiumProduct,
      chromiumRevision: lock.chromium.chromiumRevision,
      chromiumV8Version: lock.chromium.chromiumV8Version,
      userAgent: `Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) ${lock.chromium.chromiumProduct} Safari/537.36`,
      executablePath: lock.chromium.executablePath,
      executableSha256: lock.chromium.executableSha256,
      executableByteLength: lock.chromium.executableByteLength,
      liveProcessExePath: lock.chromium.executablePath,
      liveProcessExeSha256: lock.chromium.executableSha256,
      liveProcessExeByteLength: lock.chromium.executableByteLength,
      liveProcessDescendantConsistent: true,
      imageManifestSha256: lock.chromium.imageManifestSha256,
      launchSettings: cloneJson(lock.chromium.launchSettings),
      admissionAuthority: cloneJson(lock.admissionAuthority),
      executionScope: "DedicatedWorkerGlobalScope",
      executionScopeKind: "dedicated_worker",
      globalScopeClass: "DedicatedWorkerGlobalScope",
      isDedicatedWorkerGlobalScope: true,
      windowUndefinedInWorker: true,
      measuredWorkerPath: PINNED_SCOPED_TIMING_POLICY.requiredMeasuredWorkerPath,
      measuredWorkerUrl: PINNED_SCOPED_TIMING_POLICY.requiredMeasuredWorkerUrl,
      measuredWorkerSha256: measuredWorkerDigest.sha256,
      measuredWorkerByteLength: measuredWorkerDigest.byteLength,
      pageCrossOriginIsolated: true,
      workerCrossOriginIsolated: true,
      crossOriginIsolated: true,
      isSecureContext: true,
      originAgentCluster: true,
      pinnedModuleUrl: `/v/${WORKER_ASSET_BUNDLE_TAG}/src/wasm_loader.mjs`,
      leakyControl: browserGross,
      targetObservation: browserData.targetObservation,
      calibrationLadder: browserData.calibrationLadder,
    },
    nonUpgradableBoundaries: cloneJson(NON_UPGRADABLE_BOUNDARIES),
    permanentOpenBoundariesPreserved: [...REQUIRED_PERMANENT_OPEN_BOUNDARIES_PRESERVED],
  };

  return { lock, expected, receipt };
}

console.log("==> Running Cell C08 Calibrated Browser Timing & Runtime Lock Tests (SFC-011, SFC-030, SFC-021)");

// ============================================================================
// SECTION 1: Lock File Integrity & Positive Admission
// ============================================================================
test("1. chromium-runtime-lock.json validates schema, authority, DedicatedWorker pin, and live disk binaries", () => {
  const lock = loadChromiumRuntimeLock(DEFAULT_CHROMIUM_LOCK_PATH);
  const v = validateChromiumRuntimeLock(lock);
  assert.equal(v.valid, true, JSON.stringify(v.reasons));
  assert.equal(lock.admissionAuthority.approverRole, "release_security_owner");
  assert.equal(lock.admissionAuthority.refreshCadence, "every_chromium_build_change");
  assert.equal(lock.admissionAuthority.mismatchPolicy, "unmeasured_no_prior_build_inheritance");
  assert.equal(lock.evidenceLevel, "L0");
  assert.equal(lock.promotesToConstantTimeProof, false);

  // Verify pinned Dedicated Worker asset matches live disk bytes
  const measuredDigest = sha256File(path.join(PKG_ROOT, lock.dedicatedWorkerAsset.measuredWorkerPath));
  assert.equal(measuredDigest.sha256, lock.dedicatedWorkerAsset.measuredWorkerSha256);
  assert.equal(measuredDigest.byteLength, lock.dedicatedWorkerAsset.measuredWorkerByteLength);

  // Verify pinned signing_worker.mjs matches live disk bytes
  const signingDigest = sha256File(path.join(PKG_ROOT, lock.dedicatedWorkerAsset.signingWorkerPath));
  assert.equal(signingDigest.sha256, lock.dedicatedWorkerAsset.signingWorkerSha256);

  // Verify pinned Chromium executable & 6-file image manifest match live disk on muninn
  if (fs.existsSync(lock.chromium.executablePath)) {
    const exeDigest = sha256File(lock.chromium.executablePath);
    assert.equal(exeDigest.sha256, lock.chromium.executableSha256);
    assert.equal(exeDigest.byteLength, lock.chromium.executableByteLength);

    const img = computeImageManifestDigest(
      path.dirname(lock.chromium.executablePath),
      lock.chromium.imageFiles.map((f) => f.file)
    );
    assert.equal(img.imageManifestSha256, lock.chromium.imageManifestSha256);
  }
});

test("2. Positive admission succeeds for valid calibrated L0 receipt", () => {
  const { receipt, expected } = makeFixtureBundle();
  const res = validateScopedTimingReceipt(receipt, expected);
  assert.equal(res.admitted, true, JSON.stringify(res.reasons));
  assert.equal(res.classification, "admitted_l0_empirical");
  assert.equal(res.timingClaimsInherited, false);
  assert.deepEqual(res.reasons, []);
});

test("3. Live captured receipts/wasm-sign051-timing-v040.json passes full SFC-011/030/021 admission", () => {
  assert.equal(fs.existsSync(LIVE_V040_RECEIPT_PATH), true, `Missing ${LIVE_V040_RECEIPT_PATH}`);
  const liveReceipt = JSON.parse(fs.readFileSync(LIVE_V040_RECEIPT_PATH, "utf8"));
  const { expected } = makeFixtureBundle();
  const res = validateScopedTimingReceipt(liveReceipt, expected);
  assert.equal(res.admitted, true, JSON.stringify(res.reasons));
  assert.equal(res.classification, "admitted_l0_empirical");
  assert.equal(res.timingClaimsInherited, false);
  assert.equal(liveReceipt.evidenceLevel, "L0");
  assert.equal(liveReceipt.promotesToConstantTimeProof, false);
  assert.equal(liveReceipt.browserProfile.executionScope, "DedicatedWorkerGlobalScope");
  assert.equal(liveReceipt.browserProfile.calibrationLadder.minimumControlDetected, true);
  assert.equal(liveReceipt.calibrationLadder.minimumControlDetected, true);
});

// ============================================================================
// SECTION 2: SFC-011 Negative Controls (Exact Chromium Build & Scope Admission)
// ============================================================================
test("4. [SFC-011] Empty Chromium build version is rejected and classified as unmeasured", () => {
  const { receipt, expected } = makeFixtureBundle();
  receipt.browserProfile.chromiumVersion = "";
  const res = validateScopedTimingReceipt(receipt, expected);
  assert.equal(res.admitted, false);
  assert.equal(res.classification, "unmeasured");
  assert.equal(res.timingClaimsInherited, false);
  assert.ok(res.reasons.includes("chromium_build_version_missing"));
});

test("5. [SFC-011] Missing/undefined Chromium build version is rejected as unmeasured", () => {
  const { receipt, expected } = makeFixtureBundle();
  delete receipt.browserProfile.chromiumVersion;
  const res = validateScopedTimingReceipt(receipt, expected);
  assert.equal(res.admitted, false);
  assert.equal(res.classification, "unmeasured");
  assert.ok(res.reasons.includes("chromium_build_version_missing"));
});

test("6. [SFC-011] Non-matching Chromium build version is rejected as unmeasured with zero inheritance", () => {
  const { receipt, expected } = makeFixtureBundle();
  receipt.browserProfile.chromiumVersion = "158.0.8127.88";
  const res = validateScopedTimingReceipt(receipt, expected);
  assert.equal(res.admitted, false);
  assert.equal(res.classification, "unmeasured");
  assert.equal(res.timingClaimsInherited, false);
  assert.ok(res.reasons.includes("chromium_build_version_mismatch:158.0.8127.88"));
});

test("7. [SFC-011] Lock bump to new Chromium build invalidates prior 159.0.8154.6 receipt (no prior-build inheritance)", () => {
  const { receipt, expected } = makeFixtureBundle();
  const nextLock = cloneJson(expected.chromiumRuntimeLock);
  nextLock.chromium.chromiumVersion = "160.0.9000.1";
  nextLock.chromium.chromiumProduct = "HeadlessChrome/160.0.9000.1";
  const res = validateScopedTimingReceipt(receipt, { ...expected, chromiumRuntimeLock: nextLock });
  assert.equal(res.admitted, false);
  assert.equal(res.classification, "unmeasured");
  assert.equal(res.timingClaimsInherited, false);
  assert.ok(res.reasons.includes("chromium_build_version_mismatch:159.0.8154.6"));
});

test("8. [SFC-011] Explicit prior-build inheritance flag is rejected loudly", () => {
  const { receipt, expected } = makeFixtureBundle();
  receipt.browserProfile.inheritedFromBuild = "159.0.8154.6";
  const res = validateScopedTimingReceipt(receipt, expected);
  assert.equal(res.admitted, false);
  assert.equal(res.classification, "unmeasured");
  assert.ok(res.reasons.includes("prior_build_timing_inheritance_forbidden"));
});

test("9. [SFC-011] Changed executable digest with IDENTICAL Chromium version (159.0.8154.6) stays unmeasured", () => {
  const { receipt, expected } = makeFixtureBundle();
  // Simulates swapping chrome-headless-shell for full chrome binary (same version 159.0.8154.6!)
  receipt.browserProfile.executableSha256 = "3818624ec1ee6760b7b0bf852d9b8ca5e70e089e55feb4c74f7591aadb1a05db";
  receipt.browserProfile.executableByteLength = 302321032;
  const res = validateScopedTimingReceipt(receipt, expected);
  assert.equal(res.admitted, false);
  assert.equal(res.classification, "unmeasured");
  assert.ok(res.reasons.includes("chromium_executable_digest_mismatch"));
});

test("10. [SFC-011] Live /proc/<pid>/exe digest mismatch or inconsistent descendants stays unmeasured", () => {
  const { receipt, expected } = makeFixtureBundle();
  receipt.browserProfile.liveProcessExeSha256 = "b".repeat(64);
  const r1 = validateScopedTimingReceipt(receipt, expected);
  assert.equal(r1.admitted, false);
  assert.equal(r1.classification, "unmeasured");
  assert.ok(r1.reasons.includes("chromium_live_process_digest_mismatch"));

  const { receipt: receipt2 } = makeFixtureBundle();
  receipt2.browserProfile.liveProcessDescendantConsistent = false;
  const r2 = validateScopedTimingReceipt(receipt2, expected);
  assert.equal(r2.admitted, false);
  assert.equal(r2.classification, "unmeasured");
  assert.ok(r2.reasons.includes("chromium_live_process_digest_mismatch"));
});

test("11. [SFC-011] Chromium image manifest digest mismatch stays unmeasured", () => {
  const { receipt, expected } = makeFixtureBundle();
  receipt.browserProfile.imageManifestSha256 = "c".repeat(64);
  const res = validateScopedTimingReceipt(receipt, expected);
  assert.equal(res.admitted, false);
  assert.equal(res.classification, "unmeasured");
  assert.ok(res.reasons.includes("chromium_image_digest_mismatch"));
});

test("12. [SFC-011] Chromium CDP revision / V8 / launchSettings / platform mismatch stays unmeasured", () => {
  const { receipt: r1, expected } = makeFixtureBundle();
  r1.browserProfile.chromiumRevision = "@0000000000000000000000000000000000000000";
  assert.ok(validateScopedTimingReceipt(r1, expected).reasons.includes("chromium_build_identity_mismatch"));

  const { receipt: r2 } = makeFixtureBundle();
  r2.browserProfile.launchSettings = { headless: true, args: [] };
  assert.ok(validateScopedTimingReceipt(r2, expected).reasons.includes("chromium_launch_settings_mismatch"));

  const { receipt: r3 } = makeFixtureBundle();
  r3.browserProfile.arch = "x64";
  assert.ok(validateScopedTimingReceipt(r3, expected).reasons.includes("chromium_platform_mismatch"));
});

test("13. [SFC-011] Page-thread run or legacy scope string without DedicatedWorkerGlobalScope stays unmeasured", () => {
  const { receipt: r1, expected } = makeFixtureBundle();
  r1.browserProfile.executionScope = "Window";
  r1.browserProfile.globalScopeClass = "Window";
  r1.browserProfile.isDedicatedWorkerGlobalScope = false;
  r1.browserProfile.windowUndefinedInWorker = false;
  const res1 = validateScopedTimingReceipt(r1, expected);
  assert.equal(res1.admitted, false);
  assert.equal(res1.classification, "unmeasured");
  assert.ok(res1.reasons.includes("browser_execution_scope_mismatch"));

  // Legacy unverified string "dedicated_worker" must also be rejected unless DedicatedWorkerGlobalScope is attested
  const { receipt: r2 } = makeFixtureBundle();
  r2.browserProfile.executionScope = "dedicated_worker";
  const res2 = validateScopedTimingReceipt(r2, expected);
  assert.equal(res2.admitted, false);
  assert.equal(res2.classification, "unmeasured");
  assert.ok(res2.reasons.includes("browser_execution_scope_mismatch"));
});

test("14. [SFC-011] Non-isolated or insecure context and tampered served Dedicated Worker bytes stay unmeasured", () => {
  const { receipt: r1, expected } = makeFixtureBundle();
  r1.browserProfile.workerCrossOriginIsolated = false;
  r1.browserProfile.crossOriginIsolated = false;
  assert.ok(validateScopedTimingReceipt(r1, expected).reasons.includes("browser_not_cross_origin_isolated"));

  const { receipt: r2 } = makeFixtureBundle();
  r2.browserProfile.measuredWorkerSha256 = "d".repeat(64);
  assert.ok(validateScopedTimingReceipt(r2, expected).reasons.includes("browser_measured_worker_identity_mismatch"));
});

test("15. [SFC-011] Missing Chromium runtime lock or invalid release-security-owner refresh policy stays unmeasured", () => {
  const { receipt, expected } = makeFixtureBundle();
  const rMissing = validateScopedTimingReceipt(receipt, { ...expected, chromiumRuntimeLock: null });
  assert.equal(rMissing.admitted, false);
  assert.equal(rMissing.classification, "unmeasured");
  assert.ok(rMissing.reasons.includes("missing_chromium_runtime_lock"));

  const badLock = cloneJson(expected.chromiumRuntimeLock);
  badLock.admissionAuthority.approverRole = "unassigned_developer";
  const rAuth = validateScopedTimingReceipt(receipt, { ...expected, chromiumRuntimeLock: badLock });
  assert.equal(rAuth.admitted, false);
  assert.ok(rAuth.reasons.includes("chromium_lock_admission_authority_invalid"));
});

test("16. [SFC-011] Missing separate Node/V8 runtime record stays unmeasured", () => {
  const { receipt, expected } = makeFixtureBundle();
  receipt.runtime.v8 = "";
  const res = validateScopedTimingReceipt(receipt, expected);
  assert.equal(res.admitted, false);
  assert.equal(res.classification, "unmeasured");
  assert.ok(res.reasons.includes("missing_node_v8_runtime_record"));
});

// ============================================================================
// SECTION 3: SFC-030 Negative Controls (Calibrated Minimal-Leak Ladder)
// ============================================================================
test("17. [SFC-030] Gross control passes (|t| > 20, step_128 passes) while minimal-leak control (step_64) survives -> unmeasured", () => {
  const { receipt, expected } = makeFixtureBundle();
  // Gross leakyControl and step_128 remain strongly detected, while step_64 survives (|t| = 2.1)!
  receipt.browserProfile.calibrationLadder.rungs = receipt.browserProfile.calibrationLadder.rungs.map((r) =>
    r.id === "step_64"
      ? {
          ...r,
          detected: false,
          cropped: { ...r.cropped, absT: 2.1, welchT: -2.1, meanDiff_ns: 4500 },
        }
      : r
  );
  receipt.browserProfile.calibrationLadder.minimumControlDetected = false;
  receipt.browserProfile.calibrationLadder.minimumDetectableEffect = {
    ...receipt.browserProfile.calibrationLadder.minimumDetectableEffect,
    smallestDetectedStepId: "step_128",
    workUnitsPerSetBit: 128,
    meetsPreregisteredMinimum: false,
  };
  const res = validateScopedTimingReceipt(receipt, expected);
  assert.equal(res.admitted, false);
  assert.equal(res.classification, "unmeasured");
  assert.ok(res.reasons.includes("browser_minimal_leak_control_not_detected"));
  assert.ok(res.reasons.includes("browser_minimum_detectable_effect_mismatch"));
});

test("18. [SFC-030] Node minimal-leak control survives while browser passes -> unmeasured", () => {
  const { receipt, expected } = makeFixtureBundle();
  receipt.calibrationLadder.rungs = receipt.calibrationLadder.rungs.map((r) =>
    r.id === "step_64"
      ? { ...r, detected: false, cropped: { ...r.cropped, absT: 1.9, welchT: -1.9, meanDiff_ns: 1200 } }
      : r
  );
  receipt.calibrationLadder.minimumControlDetected = false;
  const res = validateScopedTimingReceipt(receipt, expected);
  assert.equal(res.admitted, false);
  assert.equal(res.classification, "unmeasured");
  assert.ok(res.reasons.includes("node_minimal_leak_control_not_detected"));
});

test("19. [SFC-030] Wrong directional sign (|t| >= 4.5 but meanDiff_ns < 0) on minimal-leak control -> rejected", () => {
  const { receipt, expected } = makeFixtureBundle();
  receipt.browserProfile.calibrationLadder.rungs = receipt.browserProfile.calibrationLadder.rungs.map((r) =>
    r.id === "step_64"
      ? {
          ...r,
          detected: false,
          directionalSignOk: false,
          cropped: { ...r.cropped, absT: 7.2, welchT: 7.2, meanDiff_ns: -18000 },
        }
      : r
  );
  const res = validateScopedTimingReceipt(receipt, expected);
  assert.equal(res.admitted, false);
  assert.equal(res.classification, "unmeasured");
  assert.ok(res.reasons.includes("browser_minimal_leak_control_not_detected"));
});

test("20. [SFC-030] Tampered detected=true boolean on an undetected minimal-leak rung -> rejected", () => {
  const { receipt, expected } = makeFixtureBundle();
  receipt.browserProfile.calibrationLadder.rungs = receipt.browserProfile.calibrationLadder.rungs.map((r) =>
    r.id === "step_64"
      ? {
          ...r,
          detected: true, // LIE: absT is only 1.5!
          cropped: { ...r.cropped, absT: 1.5, welchT: -1.5, meanDiff_ns: 2000 },
        }
      : r
  );
  const res = validateScopedTimingReceipt(receipt, expected);
  assert.equal(res.admitted, false);
  assert.equal(res.classification, "unmeasured");
  assert.ok(res.reasons.includes("browser_calibration_rung_detection_tamper:step_64"));
  assert.ok(res.reasons.includes("browser_minimal_leak_control_not_detected"));
});

test("21. [SFC-030] Calibration ladder run at inflated sample count (n != target n) -> rejected", () => {
  const { receipt, expected } = makeFixtureBundle();
  receipt.browserProfile.calibrationLadder.sampleCountPerClass = 500;
  const res = validateScopedTimingReceipt(receipt, expected);
  assert.equal(res.admitted, false);
  assert.equal(res.classification, "unmeasured");
  assert.ok(res.reasons.includes("browser_calibration_sample_count_mismatch"));

  const { receipt: r2 } = makeFixtureBundle();
  r2.browserProfile.calibrationLadder.rungs[5].rawCountPerClass = 500;
  r2.browserProfile.calibrationLadder.rungs[5].raw.nA = 500;
  const res2 = validateScopedTimingReceipt(r2, expected);
  assert.equal(res2.admitted, false);
  assert.ok(res2.reasons.includes("browser_calibration_rung_sample_count_mismatch:step_64"));
});

test("22. [SFC-030] Missing calibrationLadder (gross control alone) -> rejected as unmeasured", () => {
  const { receipt, expected } = makeFixtureBundle();
  delete receipt.browserProfile.calibrationLadder;
  const res = validateScopedTimingReceipt(receipt, expected);
  assert.equal(res.admitted, false);
  assert.equal(res.classification, "unmeasured");
  assert.ok(res.reasons.includes("browser_calibration_ladder_missing"));
});

test("23. [SFC-030] Tampered minimumDetectableEffect claiming smaller rung than monotonically detected -> rejected", () => {
  const { receipt, expected } = makeFixtureBundle();
  receipt.browserProfile.calibrationLadder.minimumDetectableEffect.smallestDetectedStepId = "step_2";
  receipt.browserProfile.calibrationLadder.minimumDetectableEffect.workUnitsPerSetBit = 2;
  const res = validateScopedTimingReceipt(receipt, expected);
  assert.equal(res.admitted, false);
  assert.equal(res.classification, "unmeasured");
  assert.ok(res.reasons.includes("browser_minimum_detectable_effect_mismatch"));
});

test("24. [SFC-030] Wrong calibration mode, wrong timerSource, or omitted rung -> rejected", () => {
  const { receipt: r1, expected } = makeFixtureBundle();
  r1.browserProfile.calibrationLadder.mode = "standalone_js_loop";
  assert.ok(validateScopedTimingReceipt(r1, expected).reasons.includes("browser_calibration_mode_mismatch"));

  const { receipt: r2 } = makeFixtureBundle();
  r2.browserProfile.calibrationLadder.timerSource = "Window.performance.now";
  assert.ok(validateScopedTimingReceipt(r2, expected).reasons.includes("browser_calibration_timer_mismatch"));

  const { receipt: r3 } = makeFixtureBundle();
  r3.browserProfile.calibrationLadder.rungs = r3.browserProfile.calibrationLadder.rungs.slice(0, 4);
  assert.ok(validateScopedTimingReceipt(r3, expected).reasons.includes("browser_calibration_ladder_rungs_mismatch"));
});

// ============================================================================
// SECTION 4: SFC-021 & L0 Non-Upgradable Evidence Lattice Negative Controls
// ============================================================================
test("25. [SFC-021] Any evidenceLevel other than L0 (L1/L2/L3) is rejected loudly", () => {
  for (const lvl of ["L1", "L2", "L3", "L0+"]) {
    const { receipt, expected } = makeFixtureBundle();
    receipt.evidenceLevel = lvl;
    const res = validateScopedTimingReceipt(receipt, expected);
    assert.equal(res.admitted, false);
    assert.equal(res.classification, "unmeasured");
    assert.ok(res.reasons.includes(`invalid_evidence_level:${lvl}`));
  }
});

test("26. [SFC-021] promotesToConstantTimeProof=true, promotes_to_ct=true, or upgradable=true is rejected", () => {
  const { receipt: r1, expected } = makeFixtureBundle();
  r1.promotesToConstantTimeProof = true;
  assert.ok(validateScopedTimingReceipt(r1, expected).reasons.includes("cannot_promote_timing_to_ct_proof"));

  const { receipt: r2 } = makeFixtureBundle();
  r2.promotes_to_ct = true;
  assert.ok(validateScopedTimingReceipt(r2, expected).reasons.includes("cannot_promote_timing_to_ct_proof"));

  const { receipt: r3 } = makeFixtureBundle();
  r3.upgradable = true;
  assert.ok(validateScopedTimingReceipt(r3, expected).reasons.includes("cannot_promote_timing_to_ct_proof"));
});

test("27. [SFC-021] Claiming to close or upgrade WasmSign048 or WasmSign049 is rejected loudly", () => {
  const { receipt: r1, expected } = makeFixtureBundle();
  r1.closureTarget = "openspec/changes/selune-wasm-signing/obligations.mars / WasmSign048ErasureBoundary";
  const res1 = validateScopedTimingReceipt(r1, expected);
  assert.equal(res1.admitted, false);
  assert.ok(res1.reasons.some((r) => r.includes("sfc021_permanent_boundary_closure_or_upgrade_forbidden")));

  const { receipt: r2 } = makeFixtureBundle();
  r2.closes = ["WasmSign051ScopedBrowserTiming", "WasmSign048"];
  const res2 = validateScopedTimingReceipt(r2, expected);
  assert.equal(res2.admitted, false);
  assert.ok(res2.reasons.some((r) => r.includes("WasmSign048")));

  const { receipt: r3 } = makeFixtureBundle();
  r3.upgrades = ["WasmSign049WholeStoreFreshnessBoundary"];
  const res3 = validateScopedTimingReceipt(r3, expected);
  assert.equal(res3.admitted, false);
  assert.ok(res3.reasons.some((r) => r.includes("WasmSign049")));

  const { receipt: r4 } = makeFixtureBundle();
  r4.narrows = ["WasmSign048ErasureBoundary"];
  const res4 = validateScopedTimingReceipt(r4, expected);
  assert.equal(res4.admitted, false);
  assert.ok(res4.reasons.some((r) => r.includes("sfc021_permanent_boundary_closure_or_upgrade_forbidden")));
});

test("28. [SFC-021] Claiming to close or upgrade other permanent rows (JasminSf023/024, WasmSign030/047, A1, InstA1) is rejected", () => {
  for (const row of ["JasminSf023", "JasminSf024", "WasmSign030BrowserTrustBoundaries", "WasmSign047ProcessPlacementBoundary", "A1", "InstA1"]) {
    const { receipt, expected } = makeFixtureBundle();
    receipt.upgrades = [row];
    const res = validateScopedTimingReceipt(receipt, expected);
    assert.equal(res.admitted, false, `Expected rejection for ${row}`);
    assert.ok(
      res.reasons.some((r) => r.startsWith("sfc021_permanent_boundary_closure_or_upgrade_forbidden")),
      `Missing SFC-021 reason for ${row}: ${JSON.stringify(res.reasons)}`
    );
  }
});

test("29. [SFC-021] Altering nonUpgradableBoundaries or dropping WasmSign048/049 from permanentOpenBoundariesPreserved is rejected", () => {
  const { receipt: r1, expected } = makeFixtureBundle();
  r1.nonUpgradableBoundaries.erasure_beyond_observed_memory = "UpgradableEvidence";
  assert.ok(validateScopedTimingReceipt(r1, expected).reasons.includes("missing_permanent_non_upgradable_boundaries"));

  const { receipt: r2 } = makeFixtureBundle();
  r2.permanentOpenBoundariesPreserved = r2.permanentOpenBoundariesPreserved.filter(
    (x) => x !== "WasmSign049WholeStoreFreshnessBoundary"
  );
  assert.ok(validateScopedTimingReceipt(r2, expected).reasons.includes("missing_permanent_open_boundaries_preserved"));
});

// ============================================================================
// SECTION 5: Statistical & Monotonic Ladder Evaluator Unit Tests
// ============================================================================
test("30. evaluateCalibrationLadder ignores non-monotonic fluke at step_2 and reports true monotonic MDE", () => {
  const n = 100;
  const tPair = makeSyntheticSamples(n, 290000, 0);
  const cropA = tPair.a.slice(5, 95);
  const cropB = tPair.b.slice(5, 95);
  const targetObservation = {
    rawCountPerClass: n,
    croppedCountPerClass: 90,
    raw: welchTTest(tPair.a, tPair.b),
    cropped: welchTTest(cropA, cropB),
  };

  // Deliberate fluke at step_2 (detected), then step_4/step_8 undetected, then step_16..128 detected
  const rungSamplesByUnits = {
    2: makeSyntheticSamples(n, 290000, 8000),
    4: makeSyntheticSamples(n, 290000, 100),
    8: makeSyntheticSamples(n, 290000, 200),
    16: makeSyntheticSamples(n, 290000, 5000),
    32: makeSyntheticSamples(n, 290000, 12000),
    64: makeSyntheticSamples(n, 290000, 24000),
    128: makeSyntheticSamples(n, 290000, 50000),
  };

  const ladder = evaluateCalibrationLadder({
    rungSamplesByUnits,
    targetObservation,
    timerSource: "DedicatedWorkerGlobalScope.performance.now",
    measuredTimerMinStep_ns: 5000,
  });

  assert.equal(ladder.rungs[0].detected, true); // step_2 fluke
  assert.equal(ladder.rungs[1].detected, false); // step_4 missed
  assert.equal(ladder.minimumControlDetected, true);
  assert.equal(ladder.minimumDetectableEffect.smallestDetectedStepId, "step_16");
  assert.equal(ladder.minimumDetectableEffect.workUnitsPerSetBit, 16);
  assert.equal(ladder.minimumDetectableEffect.meetsPreregisteredMinimum, true);
});

test("31. evaluateCalibrationLadder records explicit failure when step_64 survives even though step_128 passes", () => {
  const n = 100;
  const tPair = makeSyntheticSamples(n, 290000, 0);
  const targetObservation = {
    rawCountPerClass: n,
    croppedCountPerClass: 90,
    raw: welchTTest(tPair.a, tPair.b),
    cropped: welchTTest(tPair.a.slice(5, 95), tPair.b.slice(5, 95)),
  };

  const rungSamplesByUnits = {
    2: makeSyntheticSamples(n, 290000, 0),
    4: makeSyntheticSamples(n, 290000, 0),
    8: makeSyntheticSamples(n, 290000, 0),
    16: makeSyntheticSamples(n, 290000, 20),
    32: makeSyntheticSamples(n, 290000, 40),
    64: makeSyntheticSamples(n, 290000, 50), // Survives (|t| < 4.5)!
    128: makeSyntheticSamples(n, 290000, 55000), // Gross passes!
  };

  const ladder = evaluateCalibrationLadder({
    rungSamplesByUnits,
    targetObservation,
    timerSource: "DedicatedWorkerGlobalScope.performance.now",
    measuredTimerMinStep_ns: 5000,
  });

  assert.equal(ladder.rungs[6].detected, true); // step_128 passed
  assert.equal(ladder.rungs[5].detected, false); // step_64 survived
  assert.equal(ladder.minimumControlDetected, false);
  assert.equal(ladder.failureReason, "preregistered_minimum_control_survived:step_64");
  assert.equal(ladder.minimumDetectableEffect.smallestDetectedStepId, "step_128");
  assert.equal(ladder.minimumDetectableEffect.meetsPreregisteredMinimum, false);
});

test("32. welchTTest computes exact meanDiff_ns, uncertainty se_ns, 95% CI, and theoretical MDE", () => {
  const a = [1000, 1100, 900, 1050, 950];
  const b = [2000, 2100, 1900, 2050, 1950];
  const res = welchTTest(a, b, 4.5);
  assert.equal(res.nA, 5);
  assert.equal(res.nB, 5);
  assert.equal(res.meanA_ns, 1000);
  assert.equal(res.meanB_ns, 2000);
  assert.equal(res.meanDiff_ns, 1000);
  assert.ok(res.se_ns > 0);
  assert.equal(res.ci95Low_ns, Math.round(1000 - 1.96 * Math.sqrt((6250 / 5) * 2)));
  assert.equal(res.ci95High_ns, Math.round(1000 + 1.96 * Math.sqrt((6250 / 5) * 2)));
  assert.equal(res.theoreticalMdeAtThreshold_ns, Math.round(4.5 * Math.sqrt((6250 / 5) * 2)));
  assert.ok(res.welchT < -4.5);
  assert.ok(res.absT > 4.5);
});

// ============================================================================
// SECTION 6: SFC-011 & SFC-030 Negative Controls (Independent Disk Lock & Raw-Sample Recomputation)
// ============================================================================
test("33. [SFC-030] NaN, Infinity, -Infinity, negative, and fractional counts/stats are rejected as unmeasured", () => {
  for (const badStat of [Number.NaN, Number.POSITIVE_INFINITY, Number.NEGATIVE_INFINITY, -1]) {
    const { receipt, expected } = makeFixtureBundle();
    receipt.browserProfile.targetObservation.cropped.absT = badStat;
    const res = validateScopedTimingReceipt(receipt, expected);
    assert.equal(res.admitted, false, `Expected rejection for browser target absT=${String(badStat)}`);
    assert.equal(res.classification, "unmeasured");
    assert.ok(
      res.reasons.includes("browser_target_exceeds_threshold") ||
        res.reasons.includes("browser_target_observation_nonfinite_or_invalid_stats"),
      JSON.stringify(res.reasons)
    );
  }

  for (const badCount of [Number.NaN, Number.POSITIVE_INFINITY, -100, 100.5, 0]) {
    const { receipt, expected } = makeFixtureBundle();
    receipt.samplingPolicy.browserRawTargetSamplesPerClass = badCount;
    const res = validateScopedTimingReceipt(receipt, expected);
    assert.equal(res.admitted, false, `Expected rejection for samplingPolicy count=${String(badCount)}`);
    assert.equal(res.classification, "unmeasured");
    assert.ok(res.reasons.includes("insufficient_browser_samples"), JSON.stringify(res.reasons));
  }

  const { receipt: negCountReceipt, expected } = makeFixtureBundle();
  negCountReceipt.browserProfile.targetObservation.rawCountPerClass = -50;
  const negRes = validateScopedTimingReceipt(negCountReceipt, expected);
  assert.equal(negRes.admitted, false);
  assert.ok(negRes.reasons.includes("browser_target_observation_invalid_sample_counts"));

  const { receipt: nanNodeReceipt } = makeFixtureBundle();
  nanNodeReceipt.targetObservation.cropped.absT = Number.NaN;
  const nanNodeRes = validateScopedTimingReceipt(nanNodeReceipt, expected);
  assert.equal(nanNodeRes.admitted, false);
  assert.ok(nanNodeRes.reasons.includes("target_exceeds_threshold"));
  assert.ok(nanNodeRes.reasons.includes("node_target_observation_nonfinite_or_invalid_stats"));
});

test("34. [SFC-030] Tampered browser or node targetObservation summary contradicting rawSamplesNs -> rejected", () => {
  // Target summary lies (claims absT=0.1) while rawSamplesNs actually have a large leak (absT >> 4.5)!
  const { receipt, expected } = makeFixtureBundle();
  const leakyPair = makeSyntheticSamples(100, 290000, 45000);
  const leakyStats = computeRawAndCroppedStats(leakyPair.a, leakyPair.b);
  receipt.browserProfile.targetObservation.rawSamplesNs = leakyStats.rawSamplesNs;
  receipt.browserProfile.targetObservation.rawSamplesSha256 = leakyStats.rawSamplesSha256;
  // Summary fields left claiming withinThresholdCropped=true & small absT!
  const res = validateScopedTimingReceipt(receipt, expected);
  assert.equal(res.admitted, false);
  assert.equal(res.classification, "unmeasured");
  assert.ok(res.reasons.includes("browser_target_observation_summary_sample_mismatch"), JSON.stringify(res.reasons));
  assert.ok(res.reasons.includes("browser_target_exceeds_threshold"), JSON.stringify(res.reasons));

  // Subtle summary tweak (changing only absT by 0.01 without changing samples) -> rejected!
  const { receipt: r2 } = makeFixtureBundle();
  r2.targetObservation.cropped.absT = Number((r2.targetObservation.cropped.absT + 0.01).toFixed(4));
  const res2 = validateScopedTimingReceipt(r2, expected);
  assert.equal(res2.admitted, false);
  assert.ok(res2.reasons.includes("node_target_observation_summary_sample_mismatch"), JSON.stringify(res2.reasons));
});

test("35. [SFC-030] Tampered calibrationLadder rung summary contradicting rawSamplesNs -> rejected", () => {
  // Rung step_64 summary claims detected=true (absT=50) while its rawSamplesNs have zero leak!
  const { receipt, expected } = makeFixtureBundle();
  const flatPair = makeSyntheticSamples(100, 290000, 0);
  const flatStats = computeRawAndCroppedStats(flatPair.a, flatPair.b);
  receipt.browserProfile.calibrationLadder.rungs = receipt.browserProfile.calibrationLadder.rungs.map((r) =>
    r.id === "step_64"
      ? {
          ...r,
          rawSamplesNs: flatStats.rawSamplesNs,
          rawSamplesSha256: flatStats.rawSamplesSha256,
        }
      : r
  );
  const res = validateScopedTimingReceipt(receipt, expected);
  assert.equal(res.admitted, false);
  assert.equal(res.classification, "unmeasured");
  assert.ok(res.reasons.includes("browser_calibration_rung_step_64_summary_sample_mismatch"), JSON.stringify(res.reasons));
  assert.ok(res.reasons.includes("browser_calibration_rung_detection_tamper:step_64"), JSON.stringify(res.reasons));
  assert.ok(res.reasons.includes("browser_minimal_leak_control_not_detected"), JSON.stringify(res.reasons));
});

test("36. [SFC-030] Missing rawSamplesNs, invalid raw sample values (NaN/-1/Infinity), or tampered rawSamplesSha256 -> rejected", () => {
  const { receipt: rMissing, expected } = makeFixtureBundle();
  delete rMissing.browserProfile.targetObservation.rawSamplesNs;
  const resMissing = validateScopedTimingReceipt(rMissing, expected);
  assert.equal(resMissing.admitted, false);
  assert.ok(resMissing.reasons.includes("browser_target_observation_raw_samples_missing"));

  const { receipt: rNegSample } = makeFixtureBundle();
  rNegSample.browserProfile.targetObservation.rawSamplesNs.a[0] = -1;
  const resNeg = validateScopedTimingReceipt(rNegSample, expected);
  assert.equal(resNeg.admitted, false);
  assert.ok(resNeg.reasons.includes("browser_target_observation_raw_samples_invalid"));

  const { receipt: rNanSample } = makeFixtureBundle();
  rNanSample.browserProfile.targetObservation.rawSamplesNs.b[3] = Number.NaN;
  const resNan = validateScopedTimingReceipt(rNanSample, expected);
  assert.equal(resNan.admitted, false);
  assert.ok(resNan.reasons.includes("browser_target_observation_raw_samples_invalid"));

  const { receipt: rBadDigest } = makeFixtureBundle();
  rBadDigest.browserProfile.targetObservation.rawSamplesSha256 = "f".repeat(64);
  const resDig = validateScopedTimingReceipt(rBadDigest, expected);
  assert.equal(resDig.admitted, false);
  assert.ok(resDig.reasons.includes("browser_target_observation_raw_samples_digest_mismatch"));
});

test("37. [SFC-011] Forged self-consistent expected.chromiumRuntimeLock + receipt diverging from on-disk chromium-runtime-lock.json -> rejected", () => {
  const { receipt, expected } = makeFixtureBundle();
  const forgedLock = cloneJson(expected.chromiumRuntimeLock);
  forgedLock.chromium.chromiumVersion = "161.0.9999.0";
  forgedLock.chromium.chromiumProduct = "HeadlessChrome/161.0.9999.0";
  forgedLock.chromium.executableSha256 = "e".repeat(64);
  const forgedReceipt = cloneJson(receipt);
  forgedReceipt.browserProfile.chromiumVersion = forgedLock.chromium.chromiumVersion;
  forgedReceipt.browserProfile.chromiumProduct = forgedLock.chromium.chromiumProduct;
  forgedReceipt.browserProfile.executableSha256 = forgedLock.chromium.executableSha256;
  forgedReceipt.browserProfile.liveProcessExeSha256 = forgedLock.chromium.executableSha256;
  forgedReceipt.chromiumRuntimeLockRef.pinnedChromiumVersion = forgedLock.chromium.chromiumVersion;
  forgedReceipt.chromiumRuntimeLockRef.pinnedExecutableSha256 = forgedLock.chromium.executableSha256;
  forgedReceipt.chromiumRuntimeLockRef.sha256 = "1".repeat(64);

  const res = validateScopedTimingReceipt(forgedReceipt, {
    ...expected,
    chromiumRuntimeLock: forgedLock,
    chromiumRuntimeLockSha256: "1".repeat(64),
  });
  assert.equal(res.admitted, false);
  assert.equal(res.classification, "unmeasured");
  assert.ok(res.reasons.includes("chromium_lock_file_digest_mismatch"), JSON.stringify(res.reasons));
  assert.ok(res.reasons.includes("chromium_lock_binding_differs_from_disk"), JSON.stringify(res.reasons));
});

test("38. [SFC-011] Tampered receipt.chromiumRuntimeLockRef.sha256 against on-disk lock -> rejected", () => {
  const { receipt, expected } = makeFixtureBundle();
  receipt.chromiumRuntimeLockRef.sha256 = "0".repeat(64);
  const res = validateScopedTimingReceipt(receipt, expected);
  assert.equal(res.admitted, false);
  assert.equal(res.classification, "unmeasured");
  assert.ok(res.reasons.includes("chromium_lock_file_digest_mismatch"), JSON.stringify(res.reasons));
});

console.log(`==> SFC Calibrated Timing Test Summary: ${passed}/${passed + failed} PASS (${failed} failed)`);
if (failed > 0) {
  process.exit(1);
}
